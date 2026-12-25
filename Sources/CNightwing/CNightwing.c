#include "CNightwing.h"

#include <string.h>

#include "CLua.h"

lua_State *nw_open(void) {
    return luaL_newstate();
}

void nw_close(lua_State *L) {
    lua_close(L);
}

static NWStatus status_of(int result) {
    switch (result) {
    case LUA_OK: return NWStatusOK;
    case LUA_ERRSYNTAX: return NWStatusSyntax;
    case LUA_ERRMEM: return NWStatusMemory;
    default: return NWStatusScript;
    }
}

NWStatus nw_run(lua_State *L, const char *source, size_t length, const char *name) {
    lua_settop(L, 0);
    // "t" refuses compiled Lua, which can crash the interpreter when it's malformed.
    int result = luaL_loadbufferx(L, source, length, name, "t");
    if (result == LUA_OK) result = lua_pcall(L, 0, 0, 0);
    return status_of(result);
}

const char *nw_message(lua_State *L, size_t *length) {
    // A script can raise any value. Only a string is read, as converting others can raise an error.
    if (lua_type(L, -1) == LUA_TSTRING) return lua_tolstring(L, -1, length);
    static const char unknown[] = "The error isn't text.";
    *length = strlen(unknown);
    return unknown;
}
