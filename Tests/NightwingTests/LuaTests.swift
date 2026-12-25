import CLua
import Foundation
import Testing

@testable import Nightwing

@Test func `runs a line of Lua`() throws {
    // Raises an error unless Lua did the sum.
    try Lua().run("if 1 + 1 ~= 2 then local x = nil + 1 end", name: "sum")
}

@Test func `an empty script does nothing`() throws {
    try Lua().run("", name: "empty")
}

@Test func `a script that isn't Lua is refused with its name and line`() throws {
    let lua = try Lua()
    #expect(throws: LuaError.syntax("relief-fund:2: unexpected symbol near '='")) {
        try lua.run("\n= 1", name: "relief-fund")
    }
}

@Test func `a script that fails throws, and the next one runs`() throws {
    let lua = try Lua()
    #expect(throws: LuaError.script("relief-fund:1: attempt to perform arithmetic on a nil value")) {
        try lua.run("local x = nil + 1", name: "relief-fund")
    }
    try lua.run("local x = 1", name: "next")
}

@Test func `compiled Lua is refused`() throws {
    let lua = try Lua()
    #expect(throws: LuaError.self) { try lua.run("\u{1B}Lua", name: "compiled") }
}

@Test func `each Lua has its own globals`() throws {
    let first = try Lua()
    try first.run("shared = 1", name: "first")
    try first.run("local x = shared + 1", name: "first")
    #expect(throws: LuaError.self) { try Lua().run("local x = shared + 1", name: "second") }
}

@Test func `LUA_VERSION names the vendored Lua`() throws {
    let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../LUA_VERSION")
    let version = try String(contentsOf: file, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
    #expect("\(LUA_VERSION_MAJOR_N).\(LUA_VERSION_MINOR_N).\(LUA_VERSION_RELEASE_N)" == version)
}
