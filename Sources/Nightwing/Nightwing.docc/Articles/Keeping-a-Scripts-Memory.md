# Keeping a Script's Memory

Save what a script knows, and give it back the next time it runs.

## Overview

A script's values last as long as its ``Lua``. Agree on the name of a global for what should last longer, and tell the
people who write scripts about it. Here it's `memory`.

Copy it out, and encode it with whatever else you save:

@Snippet(path: "Memory", slice: "save")

The next time, set it before the script runs:

@Snippet(path: "Memory", slice: "restore")

The script has to begin with `memory = memory or { grants = 0 }`, so it uses what's there and only starts afresh when
nothing is.

### Make a value yourself

``LuaValue`` can be written as Swift literals:

@Snippet(path: "Memory", slice: "build")

A subscript reads a table's value by name, or by place from 1. Turn one into a Swift type with that type's
``LuaConvertible/init(luaValue:)``, which throws when it's something else.

### What can't be saved

``Lua/value(of:)`` throws ``LuaError/badValue(_:)``, and says where in the value the trouble is, for:

- a function
- a table that contains itself
- a table with a key that isn't a string or an integer
- text that isn't valid UTF-8
- tables more than 50 deep, or a copy larger than the memory limit

A table that's in two places is copied twice, and comes back as two tables.

### What it looks like in a file

Each value is under the name of its type, so `1` and `1.0` come back as they were:

```json
{"table": [{"name": "grants", "value": {"integer": 1}}]}
```

A table is a list of entries in order, each with its key as a `name` or an `index`. ``LuaValue/encode(to:)`` has the
rest.
