// What a script can be given, for Giving Scripts Functions.

// snippet.hide
import Nightwing

let lua = try Lua()
lua.onPrint = { print($0) }
// snippet.show
// snippet.types
try lua.register("town.rename") { (name: String, isFormal: Bool?) in
    isFormal == true ? "The Town of \(name)" : name
}
try lua.register("town.average") { (values: [Double]) in
    values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
}
try lua.run("""
    print(town.rename("Otterville"), town.rename("Otterville", true))
    print(town.average({ 1, 2, 6 }), town.average({}))
    """, name: "types")
// snippet.refuse
struct FundsOutOfRange: Error, CustomStringConvertible {
    let description = "funds go from 0 to 10000"
}

try lua.register("town.set_funds") { (amount: Int) in
    guard (0...10_000).contains(amount) else { throw FundsOutOfRange() }
}
try lua.run("""
    local given, reason = pcall(town.set_funds, 50000)
    print(given, reason)
    """, name: "refuse")
// snippet.own
enum Disaster: String, LuaConvertible {
    case fire, flood

    init(luaValue: LuaValue) throws {
        let name = try String(luaValue: luaValue)
        guard let disaster = Disaster(rawValue: name) else {
            throw LuaError.badValue("there's no disaster called '\(name)'")
        }
        self = disaster
    }

    var luaValue: LuaValue { .string(rawValue) }
}

try lua.register("town.strike") { (disaster: Disaster) in print("\(disaster)!") }
try lua.run("town.strike('flood')", name: "own")
// snippet.queue
/// What scripts asked for, until the town is ready for it.
var orders: [Int] = []

try lua.register("town.ask_for_funds") { (amount: Int) in orders.append(amount) }
try lua.run("town.ask_for_funds(5000)", name: "queue")

for amount in orders { print("Carrying out an order of \(amount)") }
orders = []
// snippet.end
