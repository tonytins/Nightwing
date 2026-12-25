#ifndef NW_LIBRARIES_H
#define NW_LIBRARIES_H

#include "CLua.h"

// Opens the libraries scripts may use, changed so none can get around the limits. It can raise an
// error, so call it protected.
int nw_open_libraries(lua_State *L);

// Lua's string library, whose searches are charged for. See strings.c.
int nw_open_string(lua_State *L);

#endif
