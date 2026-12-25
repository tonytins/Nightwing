// Lua's own string library, unmodified, compiled again with its searches charged for. They run in C,
// where a bad pattern can take hours without Lua's hook ever being called.
//
// Lua marks its unlikely branches with a macro, and the matcher has one each time it's entered, so
// the macro counts. A plain search compares with memcmp. An update of Lua could lose either without
// failing to build: the tests that search badly are what notice.
#include <string.h>

#include "libraries.h"
#include "limits.h"

#undef luai_unlikely
#define luai_unlikely(x) (nw_charge_running(1), (x))
#define memcmp(a, b, n) (nw_charge_running(1 + (n) / NW_BYTES_PER_STEP), memcmp(a, b, n))
#define luaopen_string nw_open_string

#include "../CLua/lua/lstrlib.c"
