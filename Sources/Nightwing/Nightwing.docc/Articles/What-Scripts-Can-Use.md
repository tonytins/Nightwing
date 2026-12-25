# What Scripts Can Use

What's there for a script's author, and what's different from Lua elsewhere.

## Overview

Scripts are written in Lua 5.5. Its [reference manual](https://www.lua.org/manual/5.5/) covers the language, and
everything here works as it says unless this page says otherwise. The program adds functions of its own, which its own
documentation should list.

| Library | Functions |
| --- | --- |
| The basics | `assert`, `error`, `getmetatable`, `ipairs`, `load`, `next`, `pairs`, `pcall`, `print`, `rawequal`, `rawget`, `rawlen`, `rawset`, `select`, `setmetatable`, `tonumber`, `tostring`, `type` |
| `math` | All of them |
| `string` | All but `dump` |
| `table` | All of them |
| `utf8` | All of them |

### What's missing

- `io`, `os`, `require`, `dofile`, and `loadfile`. A script has no files or system, and is one file itself.
- `coroutine`. Rather than wait, have the program call a function when it's time.
- `xpcall`. Use `pcall`, and the program gets a traceback of what isn't caught.
- `debug`, `collectgarbage`, and `warn`.

### What's different

- `print` goes to the program, which decides where to show it.
- `load` takes Lua as text, and not compiled.
- `setmetatable` refuses `__gc`.
- `table.concat`, `insert`, `remove`, `sort`, and `unpack` refuse a table with `__len`.
- An expression can only have about 50 parts nested in each other or joined with `..`. Use `table.concat` for a long
  text.

### Limits

A script is stopped when it does too much at once, or takes too much memory. Both are far more than answering an event
needs. If yours is stopped, look for a loop that never ends, or a table that only grows. Catching the error with `pcall`
doesn't let a script go on once it's out of steps.
