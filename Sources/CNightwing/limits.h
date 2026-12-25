// How a script's work is counted. Lua's hook counts instructions, but it can't see inside a function
// written in C, so what those do is charged for here.
#ifndef NW_LIMITS_H
#define NW_LIMITS_H

#include <stdbool.h>

#include "CLua.h"
#include "CNightwing.h"

struct NWLua {
    lua_State *L;
    size_t memory_used;
    size_t memory_limit;
    uint64_t step_limit;
    uint64_t steps_left;
    // Processor time, in nanoseconds: what's left of the run's, and the thread's when last counted.
    uint64_t time_left;
    uint64_t counted_at;
    // How many runs are under way, one inside another.
    int depth;
    bool is_spent;
    // Where the steps ran out, kept here because there may be no memory for a string.
    char spent_message[LUA_IDSIZE + 64];
    NWPrint print;
    NWCall call;
    void *context;
};

// The processor time a run may take: this much for each step it has, where most take a few
// nanoseconds, and never less than the least, so a computer's hiccup doesn't stop a good script.
enum { NW_NANOSECONDS_PER_STEP = 1000, NW_LEAST_NANOSECONDS = 250000000 };

// Text and memory are cheaper to go through than instructions are to run: this many bytes a step.
enum { NW_BYTES_PER_STEP = 16 };

NWLua *nw_of(lua_State *L);

// Lua's allocator, which refuses what's over the memory limit. Its context is the NWLua.
void *nw_allocate(void *context, void *block, size_t old_size, size_t new_size);

// Gives a run its steps, and starts counting them.
void nw_start_steps(NWLua *lua);
void nw_stop_steps(NWLua *lua);

// Leaves out the time since steps were last counted, as it went to the program's own code.
void nw_skip_time(NWLua *lua);

// Takes steps for work in C, and raises an error when there aren't enough.
void nw_charge(lua_State *L, uint64_t steps);
// The same for the script running on this thread, for code that has no lua_State to hand.
void nw_charge_running(uint64_t steps);
// Makes a Lua the one running on this thread, and returns the one that was.
NWLua *nw_set_running(NWLua *lua);

#endif
