import CLua
import Foundation
import Testing

import Nightwing

/// Runs a script in a Lua of its own, and returns what it printed.
func output(of source: String, limits: Lua.Limits = .init()) throws -> [String] {
    let lua = try Lua(limits: limits)
    var lines: [String] = []
    lua.onPrint = { lines.append($0) }
    try lua.run(source, name: "test")
    return lines
}

@Test func `prints what Lua worked out`() throws {
    #expect(try output(of: "print(1 + 1, 'two', nil, 0.5)\nprint()") == ["2\ttwo\tnil\t0.5", ""])
}

@Test func `an empty script does nothing`() throws {
    #expect(try output(of: "") == [])
}

@Test func `a script that isn't Lua is refused with its name and line`() throws {
    let lua = try Lua()
    #expect(throws: LuaError.syntax("relief-fund:2: unexpected symbol near '='")) {
        try lua.run("\n= 1", name: "relief-fund")
    }
}

@Test func `a script that fails says where, and the next one runs`() throws {
    let lua = try Lua()
    let error = #expect(throws: LuaError.self) {
        try lua.run("function pay()\n  return nil + 1\nend\npay()", name: "relief-fund")
    }
    guard case .script(let message, let traceback) = error else { return #expect(Bool(false), "\(error as Any)") }
    #expect(message == "relief-fund:2: attempt to perform arithmetic on a nil value")
    #expect(traceback.contains("relief-fund:4: in main chunk"))
    try lua.run("local x = 1", name: "next")
}

@Test(arguments: [
    ("error('no', 0)", "no"), ("error({})", "the error is a table"), ("error()", "the error is a nil"),
    ("error(setmetatable({}, {__tostring = function() return 'mine' end}))", "mine"),
])
func `any value can be an error`(source: String, expected: String) throws {
    let error = #expect(throws: LuaError.self) { try Lua().run(source, name: "test") }
    #expect(error?.description == expected)
}

@Test func `a script can catch its own errors`() throws {
    #expect(try output(of: "print(pcall(error, 'no', 0))") == ["false\tno"])
}

@Test func `each Lua has its own globals`() throws {
    let first = try Lua()
    try first.run("shared = 1", name: "first")
    try first.run("local x = shared + 1", name: "first")
    #expect(throws: LuaError.self) { try Lua().run("local x = shared + 1", name: "second") }
}

@Test func `a script run while another prints leaves it alone`() throws {
    let lua = try Lua()
    var lines: [String] = []
    lua.onPrint = { line in
        lines.append(line)
        guard line == "outer" else { return }
        #expect(throws: LuaError.self) { try lua.run("print('inner') error('no')", name: "inner") }
    }
    try lua.run("local kept = 5 print('outer') print(kept)", name: "outer")
    #expect(lines == ["outer", "inner", "5"])
}

@Test func `a Lua can be let go of while it runs`() throws {
    var lua: Lua? = try Lua()
    weak let held = lua
    lua?.onPrint = { _ in lua = nil }
    try lua?.run("print('bye') local t = {1, 2, 3} assert(#t == 3)", name: "test")
    #expect(held == nil)
}

@Test func `LUA_VERSION names the vendored Lua`() throws {
    let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../LUA_VERSION")
    let version = try String(contentsOf: file, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
    #expect("\(LUA_VERSION_MAJOR_N).\(LUA_VERSION_MINOR_N).\(LUA_VERSION_RELEASE_N)" == version)
}
