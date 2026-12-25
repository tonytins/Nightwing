// The layer between Swift and Lua. Every Lua call here that can raise an error is protected, so no
// error jumps over the Swift code that called it.
#ifndef CNIGHTWING_H
#define CNIGHTWING_H

#include <stddef.h>
#include <stdint.h>

// A Lua, with its limits and what's left of them.
typedef struct NWLua NWLua;

typedef enum __attribute__((enum_extensibility(closed))) {
    NWStatusOK,
    NWStatusSyntax,
    NWStatusScript,
    NWStatusSteps,
    NWStatusMemory,
} NWStatus;

// Takes a line a script printed. The text lasts until it returns, or until it runs something.
typedef void (*NWPrint)(void *_Nullable context, const char *_Nonnull text, size_t length);

// A new Lua with the libraries scripts may use, or NULL when there's no memory for one, or it
// doesn't fit in the limit. Close it with nw_close, though not from inside a call to it.
NWLua *_Nullable nw_open(uint64_t steps, size_t memory);
void nw_close(NWLua *_Nonnull lua);

// Where print goes. With no function, it goes nowhere.
void nw_set_print(NWLua *_Nonnull lua, NWPrint _Nullable print, void *_Nullable context);

// Runs source, which must be text, or NULL when it's empty. The name is what errors call it. A run
// gets all its steps, unless it's inside another, which it then shares them with. After anything
// but NWStatusOK, nw_message says what went wrong.
NWStatus nw_run(NWLua *_Nonnull lua, const char *_Nullable source, size_t length, const char *_Nonnull name);

// What the last failure said, not always valid UTF-8, until the next run. A script's error has a
// traceback after it, from the last NW_TRACEBACK on.
const char *_Nonnull nw_message(NWLua *_Nonnull lua, size_t *_Nonnull length);

#define NW_TRACEBACK "\nstack traceback:\n"

#endif
