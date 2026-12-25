import Foundation
import Nightwing

/// What each mod remembers, by its name, in a file.
struct Memories {
    private static let file = URL(filePath: "memories.json")

    var byMod: [String: LuaValue] = [:]

    init() throws {
        guard FileManager.default.fileExists(atPath: Self.file.path) else { return }
        byMod = try JSONDecoder().decode([String: LuaValue].self, from: Data(contentsOf: Self.file))
    }

    func save() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(byMod).write(to: Self.file, options: .atomic)
    }
}
