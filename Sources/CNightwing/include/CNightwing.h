// The layer between Swift and Lua. Every Lua call here that can raise an error is protected, so no
// error jumps over the Swift code that called it.
#ifndef CNIGHTWING_H
#define CNIGHTWING_H

#include <stdbool.h>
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

// Calls the program's function with this id. Its arguments are the only values on the stack. Returns
// how many results it pushed, or -1 with an error on top.
typedef int (*NWCall)(void *_Nullable context, int64_t id);

// A new Lua with the libraries scripts may use, or NULL when there's no memory for one, or it
// doesn't fit in the limit. Close it with nw_close, though not from inside a call to it.
NWLua *_Nullable nw_open(uint64_t steps, size_t memory);
void nw_close(NWLua *_Nonnull lua);

// What scripts reach the program by. Set it before running anything.
void nw_set_program(NWLua *_Nonnull lua, NWPrint _Nonnull print, NWCall _Nonnull call, void *_Nullable context);

// Runs source, which must be text, or NULL when it's empty. The name is what errors call it. A run
// gets all its steps, unless it's inside another, which it then shares them with. After anything
// but NWStatusOK, nw_message says what went wrong.
NWStatus nw_run(NWLua *_Nonnull lua, const char *_Nullable source, size_t length, const char *_Nonnull name);

// Calls the function under this many arguments, with steps as nw_run has them. Its first result
// takes their place.
NWStatus nw_call(NWLua *_Nonnull lua, int arguments);

// How many runs and calls are under way, one inside another.
int nw_depth(NWLua *_Nonnull lua);

// What the last failure said, not always valid UTF-8, until the stack next changes. A script's error has a
// traceback after it, from the last NW_TRACEBACK on.
const char *_Nonnull nw_message(NWLua *_Nonnull lua, size_t *_Nonnull length);

#define NW_TRACEBACK "\nstack traceback:\n"

// The stack, which values pass between Swift and Lua on. Inside a call from a script, it's only the
// part that belongs to that call. Running anything clears it.

void nw_clear(NWLua *_Nonnull lua);
int nw_count(NWLua *_Nonnull lua);
void nw_pop(NWLua *_Nonnull lua);
// Makes room to push this many, or returns false when there's none.
bool nw_reserve(NWLua *_Nonnull lua, int count);

// Pushing. One that returns a status leaves an error on top when it isn't NWStatusOK.
void nw_push_nil(NWLua *_Nonnull lua);
void nw_push_boolean(NWLua *_Nonnull lua, bool value);
void nw_push_integer(NWLua *_Nonnull lua, int64_t value);
void nw_push_number(NWLua *_Nonnull lua, double value);
NWStatus nw_push_string(NWLua *_Nonnull lua, const char *_Nullable text, size_t length);
NWStatus nw_push_table(NWLua *_Nonnull lua, int count);
NWStatus nw_push_function(NWLua *_Nonnull lua, int64_t id);
// Takes a key and the value over it off the stack, and puts them in the table under them.
NWStatus nw_set_entry(NWLua *_Nonnull lua);

// A name such as city.funds is a value in a table that's a global. Finding pushes nil when there's
// none. Storing takes the value off the stack, and makes the tables that aren't there.
NWStatus nw_find(NWLua *_Nonnull lua, const char *_Nonnull name, size_t length);
NWStatus nw_store(NWLua *_Nonnull lua, const char *_Nonnull name, size_t length);

typedef enum __attribute__((enum_extensibility(closed))) {
    NWTypeNil,
    NWTypeBoolean,
    NWTypeInteger,
    NWTypeNumber,
    NWTypeString,
    NWTypeTable,
    NWTypeFunction,
    // What only a C library makes.
    NWTypeOther,
} NWType;

// Reading, which raises nothing. Ask for a value only as the type it is.
NWType nw_type(NWLua *_Nonnull lua, int index);
bool nw_boolean(NWLua *_Nonnull lua, int index);
int64_t nw_integer(NWLua *_Nonnull lua, int index);
double nw_number(NWLua *_Nonnull lua, int index);
const char *_Nonnull nw_string(NWLua *_Nonnull lua, int index, size_t *_Nonnull length);
// What tells a table from any other.
const void *_Nonnull nw_identity(NWLua *_Nonnull lua, int index);
// Takes a key off the stack, and pushes the next one in the table and its value. Starts from nil,
// and pushes nothing at the end.
bool nw_next(NWLua *_Nonnull lua, int table);

// Takes steps for work on this many bytes, when a script is running. Returns false when it's out of
// them, and its next instruction raises the error.
bool nw_spend(NWLua *_Nonnull lua, size_t bytes);

#endif
