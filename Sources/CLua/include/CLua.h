// Lua's C API, as Lua ships it. Calls made through it are outside Nightwing's protection: an error
// raised without lua_pcall ends the program, and one raised across Swift code is undefined behavior.
#ifndef CLUA_H
#define CLUA_H

#include "../lua/lua.h"
#include "../lua/lauxlib.h"
#include "../lua/lualib.h"

#endif
