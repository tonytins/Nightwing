// Saving what a script remembers, for Keeping a Script's Memory.

// snippet.hide
import Foundation
import Nightwing

let script = """
    memory = memory or { grants = 0 }
    function on_disaster() memory.grants = memory.grants + 1 end
    """
// snippet.show
// snippet.save
let first = try Lua()
try first.run(script, name: "relief-fund")
try first.call("on_disaster")

let saved = try JSONEncoder().encode(first.value(of: "memory"))
// snippet.restore
let second = try Lua()
try second.set("memory", to: JSONDecoder().decode(LuaValue.self, from: saved))
try second.run(script, name: "relief-fund")

let memory = try second.value(of: "memory")
print(memory["grants"])
// snippet.build
let start: LuaValue = [
    "grants": 0,
    "towns": ["Otterville", "Foxton"],
    "isOpen": true,
]
try second.set("memory", to: start)
// snippet.end
print(try second.value(of: "memory"))
