#include <string.h>

#include "limits.h"

void nw_clear(NWLua *lua) {
    lua_settop(lua->L, 0);
    // What the last run did has been told by now.
    if (lua->depth == 0) lua->is_spent = false;
}

int nw_count(NWLua *lua) {
    return lua_gettop(lua->L);
}

void nw_pop(NWLua *lua) {
    lua_pop(lua->L, 1);
}

bool nw_reserve(NWLua *lua, int count) {
    // Some of it is for what the functions here push along the way.
    return lua_checkstack(lua->L, count + LUA_MINSTACK) != 0;
}

typedef struct {
    const char *start;
    size_t length;
} Text;

// Calls a function with something of C's as its first argument, and the top of the stack as the
// rest. Anything that takes memory can raise an error, so it's done in one of these.
static NWStatus protect(NWLua *lua, lua_CFunction function, void *subject, int arguments, int results) {
    lua_State *L = lua->L;
    int first = lua_gettop(L) - arguments + 1;
    lua_pushcfunction(L, function);
    lua_insert(L, first);
    lua_pushlightuserdata(L, subject);
    lua_insert(L, first + 1);
    switch (lua_pcall(L, arguments + 1, results, 0)) {
    case LUA_OK: return NWStatusOK;
    case LUA_ERRMEM: return NWStatusMemory;
    default: return NWStatusScript;
    }
}

void nw_push_nil(NWLua *lua) {
    lua_pushnil(lua->L);
}

void nw_push_boolean(NWLua *lua, bool value) {
    lua_pushboolean(lua->L, value);
}

void nw_push_integer(NWLua *lua, int64_t value) {
    lua_pushinteger(lua->L, value);
}

void nw_push_number(NWLua *lua, double value) {
    lua_pushnumber(lua->L, value);
}

static int makes_string(lua_State *L) {
    const Text *text = lua_touserdata(L, 1);
    lua_pushlstring(L, text->start, text->length);
    return 1;
}

NWStatus nw_push_string(NWLua *lua, const char *start, size_t length) {
    Text text = {start != NULL ? start : "", length};
    return protect(lua, makes_string, &text, 0, 1);
}

static int makes_table(lua_State *L) {
    lua_createtable(L, 0, *(int *)lua_touserdata(L, 1));
    return 1;
}

NWStatus nw_push_table(NWLua *lua, int count) {
    return protect(lua, makes_table, &count, 0, 1);
}

static int calls_program(lua_State *L) {
    NWLua *lua = nw_of(L);
    int results = lua->call(lua->context, lua_tointeger(L, lua_upvalueindex(1)));
    nw_skip_time(lua);
    if (results >= 0) return results;
    // The program's functions have all returned by now, so this jumps over none of them.
    if (lua_type(L, -1) == LUA_TSTRING) {
        luaL_where(L, 1);
        lua_insert(L, -2);
        lua_concat(L, 2);
    }
    return lua_error(L);
}

static int makes_function(lua_State *L) {
    lua_pushinteger(L, *(int64_t *)lua_touserdata(L, 1));
    lua_pushcclosure(L, calls_program, 1);
    return 1;
}

NWStatus nw_push_function(NWLua *lua, int64_t id) {
    return protect(lua, makes_function, &id, 0, 1);
}

static int sets_entry(lua_State *L) {
    lua_rawset(L, 2);
    return 0;
}

NWStatus nw_set_entry(NWLua *lua) {
    lua_pushvalue(lua->L, -3);
    lua_insert(lua->L, -3);
    return protect(lua, sets_entry, NULL, 3, 0);
}

// Pushes the next part of a name, and returns whether another comes after it.
static bool push_part(lua_State *L, Text *rest) {
    const char *dot = memchr(rest->start, '.', rest->length);
    size_t length = dot != NULL ? (size_t)(dot - rest->start) : rest->length;
    lua_pushlstring(L, rest->start, length);
    if (dot == NULL) return false;
    rest->start += length + 1;
    rest->length -= length + 1;
    return true;
}

// Tables are read as they are, without a script's metatables, which could do anything.
static int finds(lua_State *L) {
    Text rest = *(const Text *)lua_touserdata(L, 1);
    lua_pushglobaltable(L);
    bool has_more = true;
    while (has_more) {
        if (!lua_istable(L, -1)) {
            lua_pushnil(L);
            return 1;
        }
        has_more = push_part(L, &rest);
        lua_rawget(L, -2);
        lua_remove(L, -2);
    }
    return 1;
}

NWStatus nw_find(NWLua *lua, const char *name, size_t length) {
    Text text = {name, length};
    return protect(lua, finds, &text, 0, 1);
}

static int stores(lua_State *L) {
    const Text *name = lua_touserdata(L, 1);
    Text rest = *name;
    lua_pushglobaltable(L);
    while (push_part(L, &rest)) {
        lua_pushvalue(L, -1);
        if (lua_rawget(L, -3) == LUA_TNIL) {
            lua_pop(L, 1);
            lua_newtable(L);
            lua_pushvalue(L, -2);
            lua_pushvalue(L, -2);
            lua_rawset(L, -5);
        } else if (!lua_istable(L, -1)) {
            lua_pushlstring(L, name->start, (size_t)(rest.start - name->start) - 1);
            return luaL_error(L, "'%s' is a %s, not a table", lua_tostring(L, -1), luaL_typename(L, -2));
        }
        lua_remove(L, -2);
        lua_remove(L, -2);
    }
    lua_pushvalue(L, 2);
    lua_rawset(L, -3);
    return 0;
}

NWStatus nw_store(NWLua *lua, const char *name, size_t length) {
    Text text = {name, length};
    return protect(lua, stores, &text, 1, 0);
}

NWType nw_type(NWLua *lua, int index) {
    switch (lua_type(lua->L, index)) {
    case LUA_TNIL: return NWTypeNil;
    case LUA_TBOOLEAN: return NWTypeBoolean;
    case LUA_TNUMBER: return lua_isinteger(lua->L, index) ? NWTypeInteger : NWTypeNumber;
    case LUA_TSTRING: return NWTypeString;
    case LUA_TTABLE: return NWTypeTable;
    case LUA_TFUNCTION: return NWTypeFunction;
    default: return NWTypeOther;
    }
}

bool nw_boolean(NWLua *lua, int index) {
    return lua_toboolean(lua->L, index) != 0;
}

int64_t nw_integer(NWLua *lua, int index) {
    return lua_tointeger(lua->L, index);
}

double nw_number(NWLua *lua, int index) {
    return lua_tonumber(lua->L, index);
}

const char *nw_string(NWLua *lua, int index, size_t *length) {
    return lua_tolstring(lua->L, index, length);
}

const void *nw_identity(NWLua *lua, int index) {
    return lua_topointer(lua->L, index);
}

bool nw_next(NWLua *lua, int table) {
    return lua_next(lua->L, table) != 0;
}
