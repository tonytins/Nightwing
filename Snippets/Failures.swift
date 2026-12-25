// Telling one failure from another, for When a Script Fails.

// snippet.hide
import Nightwing

// snippet.show
// snippet.limits
let lua = try Lua(limits: Lua.Limits(steps: 200_000, memory: 2 << 20))
// snippet.hide
try lua.run("function on_disaster() while true do end end", name: "gossip")
// snippet.show
// snippet.errors
do {
    try lua.call("on_disaster", "Fire")
} catch let error as LuaError {
    switch error {
    case .script(let message, let traceback):
        print(message)
        print(traceback)
    case .tooManySteps, .outOfMemory:
        print("Stopped: \(error)")
    default:
        print(error)
    }
}
// snippet.end
