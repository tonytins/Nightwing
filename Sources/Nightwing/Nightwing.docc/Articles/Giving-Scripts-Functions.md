# Giving Scripts Functions

Let scripts call your Swift code, with their arguments checked first.

## Overview

A script can only do what you give it. Register a closure, and its types say what a script may pass and what it gets
back:

@Snippet(path: "Functions", slice: "types")

That prints `Otterville` and `The Town of Otterville`, then `3.0` and `nil`.

| Swift | Lua |
| --- | --- |
| `Bool` | A boolean |
| `Int` | An integer, or a number with nothing after the point |
| `Double` | Any number |
| `String` | A string, which has to be valid UTF-8 |
| An array | A table with keys from 1, and none missing |
| A dictionary with `String` keys | A table whose keys are all strings |
| An optional | `nil`, or an argument that was left out |
| ``LuaValue`` | Anything that can be copied |

A wrong argument is an error in the script, and your closure isn't called. The message is one a script's author can use:
`bad argument #1 to 'town.set_funds' (integer expected, got string)`. Arguments left over are ignored, as Lua does.

### Refuse what can't be done

Throw an error, and the script gets its description. It can catch the error with `pcall`, or let it stop the script:

@Snippet(path: "Functions", slice: "refuse")

Make your errors `CustomStringConvertible`. Without that, a script's author reads the name of a Swift type.

### Use your own types

Conform a type to ``LuaConvertible`` to take it as an argument, or return it:

@Snippet(path: "Functions", slice: "own")

### Wait until it's safe

A script's call arrives in the middle of whatever you were doing when you called it. If a change there could upset
something, such as a simulation partway through its step, write it down and carry it out after:

@Snippet(path: "Functions", slice: "queue")

A list of orders has another use. When computers have to agree, it's what to send the others, and to keep for a replay.

### Mind what a closure holds

A ``Lua`` keeps its functions for as long as it lasts. If a closure captures something that owns the `Lua`, neither is
ever freed, so capture that one weakly.
