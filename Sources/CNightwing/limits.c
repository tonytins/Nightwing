#include "limits.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

// The most instructions between two looks at the count.
enum { MAX_INTERVAL = 1000 };

static _Thread_local NWLua *running = NULL;

NWLua *nw_of(lua_State *L) {
    return *(NWLua **)lua_getextraspace(L);
}

NWLua *nw_set_running(NWLua *lua) {
    NWLua *previous = running;
    running = lua;
    return previous;
}

static void on_count(lua_State *L, lua_Debug *activation);

// Unlike a clock's, a thread's time doesn't pass while the computer sleeps or does something else.
static uint64_t thread_time(void) {
    struct timespec time;
    if (clock_gettime(CLOCK_THREAD_CPUTIME_ID, &time) != 0) return 0;
    return (uint64_t)time.tv_sec * 1000000000 + (uint64_t)time.tv_nsec;
}

void nw_skip_time(NWLua *lua) {
    lua->counted_at = thread_time();
}

static int interval(const NWLua *lua) {
    if (lua->is_spent) return 1;
    return lua->steps_left < MAX_INTERVAL ? (int)lua->steps_left : MAX_INTERVAL;
}

static void watch(NWLua *lua) {
    lua_sethook(lua->L, on_count, LUA_MASKCOUNT, interval(lua));
}

// Once spent, every instruction raises the error again, so a script can't catch it and go on.
static void spend_all(NWLua *lua) {
    lua->steps_left = 0;
    lua->is_spent = true;
    watch(lua);
}

static bool take(NWLua *lua, uint64_t steps) {
    if (lua->is_spent) return false;
    if (steps < lua->steps_left) {
        lua->steps_left -= steps;
        return true;
    }
    spend_all(lua);
    return false;
}

static void raise_spent(lua_State *L) {
    NWLua *lua = nw_of(L);
    if (lua->spent_message[0] == '\0') {
        lua_Debug activation;
        const char *format = "too many steps";
        // The nearest function written in Lua, past any in C.
        for (int level = 0; lua_getstack(L, level, &activation); level++) {
            lua_getinfo(L, "Sl", &activation);
            if (activation.currentline > 0) {
                snprintf(lua->spent_message, sizeof lua->spent_message, "%s:%d: %s", activation.short_src,
                         activation.currentline, format);
                break;
            }
        }
        if (lua->spent_message[0] == '\0') snprintf(lua->spent_message, sizeof lua->spent_message, "%s", format);
    }
    lua_pushstring(L, lua->spent_message);
    lua_error(L);
}

static void on_count(lua_State *L, lua_Debug *activation) {
    (void)activation;
    NWLua *lua = nw_of(L);
    // Comparing two long texts is one instruction, however long they are, so time counts as well.
    uint64_t now = thread_time();
    uint64_t passed = now > lua->counted_at ? now - lua->counted_at : 0;
    lua->counted_at = now;
    if (passed < lua->time_left) {
        lua->time_left -= passed;
    } else {
        spend_all(lua);
    }
    if (!take(lua, (uint64_t)interval(lua))) raise_spent(L);
    watch(lua);
}

void nw_start_steps(NWLua *lua) {
    lua->steps_left = lua->step_limit;
    lua->time_left = NW_LEAST_NANOSECONDS;
    if (lua->step_limit > NW_LEAST_NANOSECONDS / NW_NANOSECONDS_PER_STEP) {
        bool fits = lua->step_limit < UINT64_MAX / NW_NANOSECONDS_PER_STEP;
        lua->time_left = fits ? lua->step_limit * NW_NANOSECONDS_PER_STEP : UINT64_MAX;
    }
    lua->is_spent = false;
    lua->spent_message[0] = '\0';
    nw_skip_time(lua);
    watch(lua);
}

void nw_stop_steps(NWLua *lua) {
    lua_sethook(lua->L, NULL, 0, 0);
}

bool nw_spend(NWLua *lua, size_t bytes) {
    return lua->depth == 0 || take(lua, bytes / NW_BYTES_PER_STEP);
}

void nw_charge(lua_State *L, uint64_t steps) {
    if (!take(nw_of(L), steps)) raise_spent(L);
}

void nw_charge_running(uint64_t steps) {
    if (running != NULL && !take(running, steps)) raise_spent(running->L);
}

void *nw_allocate(void *context, void *block, size_t old_size, size_t new_size) {
    NWLua *lua = context;
    // For a new block, the old size is Lua's name for what goes in it.
    if (block == NULL) old_size = 0;
    if (new_size == 0) {
        free(block);
        lua->memory_used -= old_size;
        return NULL;
    }
    if (new_size > old_size) {
        // An error can't be raised from here. Spending the last step has the next instruction do it.
        if (lua->depth > 0) take(lua, (new_size - old_size) / NW_BYTES_PER_STEP);
        if (new_size - old_size > lua->memory_limit - lua->memory_used) {
            // Lua looks through all its memory for some to free, then asks once more.
            if (lua->depth > 0) take(lua, lua->memory_used / (4 * NW_BYTES_PER_STEP));
            return NULL;
        }
    }
    void *moved = realloc(block, new_size);
    // Lua relies on a block that shrinks never failing to.
    if (moved == NULL) return new_size <= old_size ? block : NULL;
    lua->memory_used = lua->memory_used - old_size + new_size;
    return moved;
}
