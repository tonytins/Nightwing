# When a Script Fails

Tell what went wrong with a script, and decide whether to go on with it.

## Overview

Everything that can go wrong is thrown as a ``LuaError``. Its description is fit to show to whoever wrote the script,
and starts with the script's name and the line:

@Snippet(path: "Failures", slice: "errors")

| Error | What happened |
| --- | --- |
| ``LuaError/syntax(_:)`` | The script isn't Lua, and none of it ran |
| ``LuaError/script(_:traceback:)`` | It failed while running, or let one of your own errors through |
| ``LuaError/tooManySteps(_:)`` | It did more work than its limit |
| ``LuaError/outOfMemory`` | It needed more memory than its limit |
| ``LuaError/noFunction(_:)`` | You called a function it doesn't have |
| ``LuaError/badValue(_:)`` | A value can't be copied, or isn't the type you asked for |
| ``LuaError/badName(_:)`` | A name has an empty part, or goes through something that isn't a table |
| ``LuaError/badLimits(_:)`` | A limit wasn't above zero |

### After a failure

The ``Lua`` still works, but the script may have stopped halfway through changing its own values. For most programs it's
best to say which script failed, stop calling it, and keep what it had saved before.

### Set the limits

``Lua/Limits`` holds two, and the defaults suit a script that answers events:

@Snippet(path: "Failures", slice: "limits")

- **Steps** are the work that one ``Lua/run(_:name:)`` or ``Lua/call(_:_:)`` may do. A step is about one of Lua's
  instructions, and going through text, tables, and memory takes some too. Each run and call starts with all of them.
- **Memory** is for everything in the `Lua`, for as long as it lasts.

There's also a limit on processor time, for the few things that are one step and still slow: a microsecond for each step
allowed, and at least a quarter of a second. The default million steps usually take some milliseconds, and about a second
at worst. A game that can't wait that long should have fewer.

Your own functions don't count, so a slow one is yours to look after.

### How deep calls can go

Your program and a script can call each other 10 deep. Lua's own functions that call back, such as `string.gsub` and
`pcall`, can go 50 deep, where Lua elsewhere allows 200. Going over either is an error in the script. Lua functions that
call themselves are only limited by memory.
