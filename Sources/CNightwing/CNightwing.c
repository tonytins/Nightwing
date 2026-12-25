#include "CNightwing.h"

#include <stdlib.h>
#include <string.h>

#include "libraries.h"
#include "limits.h"

NWLua *nw_open(uint64_t steps, size_t memory) {
    NWLua *lua = calloc(1, sizeof *lua);
    if (lua == NULL) return NULL;
    lua->step_limit = steps;
    lua->memory_limit = memory;
    lua->L = lua_newstate(nw_allocate, lua, luaL_makeseed(NULL));
    if (lua->L == NULL) {
        free(lua);
        return NULL;
    }
    *(NWLua **)lua_getextraspace(lua->L) = lua;
    lua_pushcfunction(lua->L, nw_open_libraries);
    if (lua_pcall(lua->L, 0, 0, 0) != LUA_OK) {
        nw_close(lua);
        return NULL;
    }
    return lua;
}

void nw_close(NWLua *lua) {
    lua_close(lua->L);
    free(lua);
}

void nw_set_print(NWLua *lua, NWPrint print, void *context) {
    lua->print = print;
    lua->print_context = context;
}

// Adds a traceback to an error, while what led to it is still on the stack.
static int describe(lua_State *L) {
    if (lua_type(L, 1) != LUA_TSTRING) {
        if (luaL_callmeta(L, 1, "__tostring") && lua_type(L, -1) == LUA_TSTRING) {
            lua_replace(L, 1);
        } else {
            lua_pushfstring(L, "the error is a %s", luaL_typename(L, 1));
            lua_replace(L, 1);
        }
    }
    luaL_traceback(L, L, lua_tostring(L, 1), 1);
    return 1;
}

static NWStatus status_of(const NWLua *lua, int result) {
    if (lua->is_spent) return NWStatusSteps;
    switch (result) {
    case LUA_OK: return NWStatusOK;
    case LUA_ERRSYNTAX: return NWStatusSyntax;
    case LUA_ERRMEM: return NWStatusMemory;
    default: return NWStatusScript;
    }
}

NWStatus nw_run(NWLua *lua, const char *source, size_t length, const char *name) {
    lua_State *L = lua->L;
    // Inside another run, this is only the part of the stack that belongs to the function calling.
    lua_settop(L, 0);
    lua_pushcfunction(L, describe);
    NWLua *previous = nw_set_running(lua);
    if (lua->depth == 0) lua->is_spent = false;
    // "t" refuses compiled Lua, which can crash the interpreter when it's malformed.
    int result = luaL_loadbufferx(L, source, length, name, "t");
    if (result == LUA_OK) {
        if (lua->depth == 0) nw_start_steps(lua);
        lua->depth++;
        result = lua_pcall(L, 0, 0, 1);
        lua->depth--;
        if (lua->depth == 0) nw_stop_steps(lua);
    }
    nw_set_running(previous);
    return status_of(lua, result);
}

const char *nw_message(NWLua *lua, size_t *length) {
    const char *message = "the error isn't text";
    if (lua->is_spent) {
        message = lua->spent_message;
    } else if (lua_type(lua->L, -1) == LUA_TSTRING) {
        return lua_tolstring(lua->L, -1, length);
    }
    *length = strlen(message);
    return message;
}
