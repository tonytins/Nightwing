// The layer between Swift and Lua. Every Lua call here that can raise an error is protected, so no
// error jumps over the Swift code that called it.
#ifndef CNIGHTWING_H
#define CNIGHTWING_H

#include <stddef.h>

typedef struct lua_State lua_State;

typedef enum __attribute__((enum_extensibility(closed))) {
    NWStatusOK,
    NWStatusSyntax,
    NWStatusScript,
    NWStatusMemory,
} NWStatus;

// A new Lua with no libraries, or NULL when there's no memory for one. Close it with nw_close.
lua_State *_Nullable nw_open(void);
void nw_close(lua_State *_Nonnull L);

// Runs source, which must be text, or NULL when it's empty. The name is what errors call it. After anything but NWStatusOK,
// nw_message says what went wrong.
NWStatus nw_run(lua_State *_Nonnull L, const char *_Nullable source, size_t length, const char *_Nonnull name);

// What the last failure said, not always valid UTF-8, until the next call on L.
const char *_Nonnull nw_message(lua_State *_Nonnull L, size_t *_Nonnull length);

#endif
