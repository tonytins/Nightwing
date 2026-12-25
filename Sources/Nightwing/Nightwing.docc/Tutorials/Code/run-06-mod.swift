import Foundation
import Nightwing

/// A script that lives beside the town.
final class Mod {
    let name: String
    private let lua: Lua

    init(contentsOf file: URL) throws {
        let name = file.deletingPathExtension().lastPathComponent
        self.name = name
        lua = try Lua()
        lua.onPrint = { print("[\(name)] \($0)") }
        try lua.run(String(contentsOf: file, encoding: .utf8), name: file.lastPathComponent)
    }
}
