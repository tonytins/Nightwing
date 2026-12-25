import Foundation
import Nightwing

/// A script that lives beside the town.
final class Mod {
    let name: String
    private let lua: Lua

    init(contentsOf file: URL, town: Town, memory: LuaValue = .nil) throws {
        let name = file.deletingPathExtension().lastPathComponent
        self.name = name
        lua = try Lua()
        lua.onPrint = { print("[\(name)] \($0)") }
        try lua.register("town.funds") { town.funds }
        try lua.register("town.set_funds") { (amount: Int) in try town.setFunds(amount) }
        try lua.set("memory", to: memory)
        try lua.run(String(contentsOf: file, encoding: .utf8), name: file.lastPathComponent)
    }

    func disasterStruck(_ disaster: String) throws {
        guard try lua.hasFunction("on_disaster") else { return }
        try lua.call("on_disaster", disaster)
    }

    func memory() throws -> LuaValue {
        try lua.value(of: "memory")
    }
}
