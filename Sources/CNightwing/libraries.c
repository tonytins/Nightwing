#include "libraries.h"

#include <string.h>

#include "limits.h"

// Each function below is a closure over the one of Lua's it stands in for, and calls it directly, on
// the same arguments, so Lua's own messages about them stay right.
static int call_original(lua_State *L) {
    return lua_tocfunction(L, lua_upvalueindex(1))(L);
}

static void charge_text(lua_State *L) {
    size_t length = 0;
    for (int index = lua_gettop(L); index > 0; index--) {
        if (lua_type(L, index) == LUA_TSTRING) length += lua_rawlen(L, index);
    }
    nw_charge(L, length / NW_BYTES_PER_STEP);
}

static int reads_text(lua_State *L) {
    charge_text(L);
    return call_original(L);
}

// Reading a set such as [abc] takes its whole length for each character, and %b() looks to the end
// of the text from each place in it, neither of which strings.c can count.
static int searches_text(lua_State *L) {
    size_t text_length, pattern_length;
    luaL_checklstring(L, 1, &text_length);
    const char *pattern = luaL_checklstring(L, 2, &pattern_length);
    double steps = (double)text_length * (double)pattern_length / NW_BYTES_PER_STEP;
    for (size_t i = 0; i + 1 < pattern_length; i++) {
        if (pattern[i] == '%' && pattern[i + 1] == 'b') {
            steps += (double)text_length * (double)text_length / NW_BYTES_PER_STEP;
            break;
        }
    }
    nw_charge(L, steps < 1e18 ? (uint64_t)steps : UINT64_MAX);
    return call_original(L);
}

// A length of a script's own making could be one no loop in C would reach the end of.
static void refuse_length(lua_State *L) {
    if (lua_istable(L, 1) && luaL_getmetafield(L, 1, "__len") != LUA_TNIL) {
        luaL_argerror(L, 1, "a table with __len isn't supported");
    }
}

static int reads_table(lua_State *L) {
    refuse_length(L);
    if (lua_istable(L, 1)) nw_charge(L, lua_rawlen(L, 1));
    return call_original(L);
}

// Sorting goes through a table about as many times as its length has bits.
static int sorts_table(lua_State *L) {
    refuse_length(L);
    if (lua_istable(L, 1)) {
        lua_Unsigned length = lua_rawlen(L, 1);
        lua_Unsigned passes = 0;
        for (lua_Unsigned rest = length; rest > 1; rest >>= 1) passes++;
        nw_charge(L, length * passes);
    }
    return call_original(L);
}

// Inserting and removing move what's after the place, and nothing when it's the end.
static int shifts_table(lua_State *L) {
    refuse_length(L);
    if (lua_istable(L, 1) && lua_isinteger(L, 2) && lua_gettop(L) != 1) {
        lua_Unsigned length = lua_rawlen(L, 1);
        lua_Integer place = lua_tointeger(L, 2);
        bool is_value = lua_gettop(L) == 2 && lua_toboolean(L, lua_upvalueindex(2));
        if (!is_value && place > 0 && (lua_Unsigned)place < length) nw_charge(L, length - (lua_Unsigned)place);
    }
    return call_original(L);
}

static int moves_table(lua_State *L) {
    lua_Integer first = luaL_checkinteger(L, 2);
    lua_Integer last = luaL_checkinteger(L, 3);
    if (last >= first) nw_charge(L, (lua_Unsigned)last - (lua_Unsigned)first);
    return call_original(L);
}

// Lua runs a __gc function with its hook off, so nothing would stop one.
static int sets_metatable(lua_State *L) {
    if (lua_istable(L, 2)) {
        lua_pushliteral(L, "__gc");
        if (lua_rawget(L, 2) != LUA_TNIL) return luaL_argerror(L, 2, "__gc isn't supported");
        lua_pop(L, 1);
    }
    return call_original(L);
}

// Compiled Lua can crash the interpreter when it's malformed.
static int loads_text(lua_State *L) {
    charge_text(L);
    if (lua_gettop(L) < 3) lua_settop(L, 3);
    lua_pushliteral(L, "t");
    lua_replace(L, 3);
    return call_original(L);
}

static int prints(lua_State *L) {
    NWLua *lua = nw_of(L);
    int count = lua_gettop(L);
    luaL_Buffer line;
    luaL_buffinit(L, &line);
    for (int index = 1; index <= count; index++) {
        if (index > 1) luaL_addchar(&line, '\t');
        luaL_tolstring(L, index, NULL);
        luaL_addvalue(&line);
    }
    luaL_pushresult(&line);
    size_t length;
    const char *text = lua_tolstring(L, -1, &length);
    if (lua->print != NULL) {
        lua->print(lua->print_context, text, length);
        nw_skip_time(lua);
    }
    return 0;
}

typedef struct {
    const char *library;
    const char *name;
    // NULL takes the function away.
    lua_CFunction replacement;
} Change;

static const Change changes[] = {
    // They reach files or standard error.
    {LUA_GNAME, "dofile", NULL},
    {LUA_GNAME, "loadfile", NULL},
    {LUA_GNAME, "warn", NULL},
    // Its handler runs with Lua's hook off when it handles the hook's own error.
    {LUA_GNAME, "xpcall", NULL},
    {LUA_GNAME, "collectgarbage", NULL},
    {LUA_STRLIBNAME, "dump", NULL},
    {LUA_GNAME, "load", loads_text},
    {LUA_GNAME, "print", prints},
    {LUA_GNAME, "setmetatable", sets_metatable},
    {LUA_GNAME, "tonumber", reads_text},
    {LUA_STRLIBNAME, "find", searches_text},
    {LUA_STRLIBNAME, "gmatch", searches_text},
    {LUA_STRLIBNAME, "gsub", searches_text},
    {LUA_STRLIBNAME, "match", searches_text},
    {LUA_STRLIBNAME, "format", reads_text},
    {LUA_STRLIBNAME, "lower", reads_text},
    {LUA_STRLIBNAME, "pack", reads_text},
    {LUA_STRLIBNAME, "rep", reads_text},
    {LUA_STRLIBNAME, "reverse", reads_text},
    {LUA_STRLIBNAME, "unpack", reads_text},
    {LUA_STRLIBNAME, "upper", reads_text},
    {LUA_TABLIBNAME, "concat", reads_table},
    {LUA_TABLIBNAME, "sort", sorts_table},
    {LUA_TABLIBNAME, "unpack", reads_table},
    {LUA_TABLIBNAME, "insert", shifts_table},
    {LUA_TABLIBNAME, "remove", shifts_table},
    {LUA_TABLIBNAME, "move", moves_table},
    {LUA_UTF8LIBNAME, "codepoint", reads_text},
    {LUA_UTF8LIBNAME, "len", reads_text},
    {LUA_UTF8LIBNAME, "offset", reads_text},
};

int nw_open_libraries(lua_State *L) {
    luaL_openselectedlibs(L, LUA_GLIBK | LUA_TABLIBK | LUA_MATHLIBK | LUA_UTF8LIBK, 0);
    luaL_requiref(L, LUA_STRLIBNAME, nw_open_string, 1);
    lua_pop(L, 1);
    for (size_t i = 0; i < sizeof changes / sizeof changes[0]; i++) {
        const Change *change = &changes[i];
        lua_getglobal(L, change->library);
        if (change->replacement == NULL) {
            lua_pushnil(L);
        } else {
            if (lua_getfield(L, -1, change->name) != LUA_TFUNCTION) {
                return luaL_error(L, "Lua has no %s.%s", change->library, change->name);
            }
            // shifts_table has to know which of the two it is, as they read two arguments differently.
            lua_pushboolean(L, strcmp(change->name, "insert") == 0);
            lua_pushcclosure(L, change->replacement, 2);
        }
        lua_setfield(L, -2, change->name);
        lua_pop(L, 1);
    }
    return 0;
}
