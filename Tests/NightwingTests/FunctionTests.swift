import Foundation
import Testing

import Nightwing

private struct Refusal: Error, CustomStringConvertible {
    var description: String { "fundsOutOfRange" }
}

/// What a program such as a game would have scripts work on.
@MainActor private final class City {
    var funds = 500
    func setFunds(_ value: Int) throws {
        guard value >= 0 else { throw Refusal() }
        funds = value
    }
}

@MainActor @Test func `a script answers what happens, and remembers`() throws {
    let source = """
        memory = memory or { bailouts = 0 }

        function on_disaster(name)
          if name == "Fire" and city.funds() < 1000 then
            city.set_funds(5000)
            memory.bailouts = memory.bailouts + 1
          end
          return memory.bailouts
        end
        """
    let city = City()
    func start(with memory: LuaValue) throws -> Lua {
        let lua = try Lua()
        try lua.register("city.funds") { city.funds }
        try lua.register("city.set_funds") { (amount: Int) in try city.setFunds(amount) }
        try lua.set("memory", to: memory)
        try lua.run(source, name: "relief-fund")
        return lua
    }

    let first = try start(with: .nil)
    #expect(try first.call("on_disaster", "Flood") == 0)
    #expect(city.funds == 500)
    #expect(try first.call("on_disaster", "Fire") == 1)
    #expect(city.funds == 5000)

    let saved = try JSONEncoder().encode(try first.value(of: "memory"))
    let second = try start(with: try JSONDecoder().decode(LuaValue.self, from: saved))
    city.funds = 0
    #expect(try second.call("on_disaster", "Fire") == 2)
}

/// Runs a script that can call `f`, and returns the first line it printed.
private func line(from source: String, _ register: (Lua) throws -> Void) throws -> String? {
    let lua = try Lua()
    var lines: [String] = []
    lua.onPrint = { lines.append($0) }
    try register(lua)
    try lua.run(source, name: "test")
    return lines.first
}

@Test func `arguments and results have types`() throws {
    #expect(try line(from: "print(f())") { try $0.register("f") { 5 } } == "5")
    #expect(try line(from: "print(f())") { try $0.register("f") {} } == "nil")
    #expect(try line(from: "print(f(2.0, 3, 'x', true))") {
        try $0.register("f") { (a: Int, b: Double, c: String, d: Bool) in "\(a) \(b) \(c) \(d)" }
    } == "2 3.0 x true")
    #expect(try line(from: "print(f({3, 4})[2], f({}))") {
        try $0.register("f") { (list: [Int]) in list.isEmpty ? nil : list.map { $0 * 2 } }
    } == "8\tnil")
    #expect(try line(from: "print(f({a = 1, b = 2}).b)") {
        try $0.register("f") { (table: [String: Double]) in table.mapValues { $0 / 4 } }
    } == "0.5")
    #expect(try line(from: "print(f(), f(1), f(1, 2, 3))") {
        try $0.register("f") { (a: Int?, b: Int?) in (a ?? 0) + (b ?? 0) }
    } == "0\t1\t3")
}

@Test(arguments: [
    ("f('5')", "test:1: bad argument #1 to 'city.f' (integer expected, got string)"),
    ("f()", "test:1: bad argument #1 to 'city.f' (integer expected, got nil)"),
    ("f(1.5)", "test:1: bad argument #1 to 'city.f' (integer expected, got 1.5)"),
    ("f(1e300)", "test:1: bad argument #1 to 'city.f' (integer expected, got 1e+300)"),
    ("f(1, {1, 'x'})", "test:1: bad argument #2 to 'city.f' (integer expected, got string)"),
    ("f(1, {a = 1})", "test:1: bad argument #2 to 'city.f' (list expected, got a table with other keys)"),
    ("f(1, {print})", "test:1: argument #2[1] is a function, which can't be copied"),
    ("f(-1, {})", "test:1: fundsOutOfRange"),
])
func `a wrong argument, or an error of the program's, is one in the script`(call: String, expected: String) throws {
    let lua = try Lua()
    var line: String?
    lua.onPrint = { line = $0 }
    try lua.register("city.f") { (a: Int, b: [Int]) in if a < 0 { throw Refusal() } }
    let error = #expect(throws: LuaError.self) { try lua.run("city.\(call)", name: "test") }
    #expect(error?.description == expected)
    try lua.run("local _, message = pcall(function() city.\(call) end) print(message)", name: "test")
    #expect(line == expected)
}

@Test func `calling a script's function`() throws {
    let lua = try Lua()
    try lua.run("function add(a, b) return a + b, 'more' end handlers = {fire = function() end} five = 5", name: "test")
    #expect(try lua.call("add", 1, 2.5) == 3.5)
    #expect(try lua.call("handlers.fire") == .nil)
    #expect(try lua.hasFunction("add") && lua.hasFunction("handlers.fire") && lua.hasFunction("print"))
    #expect(try !lua.hasFunction("five") && !lua.hasFunction("none") && !lua.hasFunction("five.none"))
    #expect(throws: LuaError.noFunction("on_fire")) { try lua.call("on_fire") }
    #expect(throws: LuaError.noFunction("five")) { try lua.call("five") }
    let error = #expect(throws: LuaError.self) { try lua.call("add", "x", 1) }
    guard case .script(let message, let traceback) = error else { return #expect(Bool(false), "\(error as Any)") }
    #expect(message.hasPrefix("test:1: attempt to add a 'string' with a 'number'"))
    #expect(traceback.contains("add"))
}

@Test func `a function can use the Lua that called it`() throws {
    let lua = try Lua()
    try lua.register("f") { (text: String, count: Int) in
        try lua.set("seen", to: text)
        try lua.run("inner = seen .. '!'", name: "inner")
        try lua.register("g") { count + 1 }
        return try lua.value(of: "inner")
    }
    try lua.run("local kept = {1, 2} result = {f('hi', 5), g(), kept[2]}", name: "outer")
    #expect(try lua.value(of: "result") == ["hi!", 6, 2])
}

@Test func `a function can be replaced, and a script can keep the old one`() throws {
    let lua = try Lua()
    try lua.register("f") { 1 }
    try lua.run("old = f", name: "test")
    try lua.register("f") { 2 }
    #expect(try lua.call("f") == 2)
    #expect(try lua.call("old") == 1)
}

@Test func `a function can let go of the Lua that called it`() throws {
    var lua: Lua? = try Lua()
    weak let held = lua
    try lua?.register("f") { lua = nil }
    try lua?.run("f() local t = {1, 2, 3} assert(#t == 3)", name: "test")
    #expect(held == nil)
}

@Suite(.timeLimit(.minutes(1)))
struct FunctionLimitTests {
    @Test(arguments: [
        "while true do f('x') end", "while true do pcall(f, 'x') end",
        "local s = ('x'):rep(1e6) while true do f(s) end",
        "local t = {} for i = 1, 1e4 do t[i] = i end while true do f(t) end",
        "while true do big() end",
    ])
    func `calling the program for ever is stopped`(source: String) throws {
        let lua = try Lua()
        try lua.register("f") { (value: LuaValue) in }
        try lua.register("big") { String(repeating: "x", count: 1_000_000) }
        let start = ContinuousClock.now
        let error = #expect(throws: LuaError.self) { try lua.run(source, name: "test") }
        #expect(ContinuousClock.now - start < .seconds(20))
        guard case .tooManySteps = error else { return #expect(Bool(false), "\(error as Any)") }
        try lua.run("f(1)", name: "after")
    }

    @Test func `every call gets all its steps`() throws {
        let lua = try Lua(limits: .init(steps: 20_000))
        try lua.run("function f() for i = 1, 10000 do end end", name: "test")
        for _ in 1...50 { try lua.call("f") }
    }

    // Memory can run out at any point, and each is an error, never a crash.
    @Test func `running out of memory anywhere is an error`() throws {
        var succeeded = 0
        for memory in stride(from: 12_000, to: 60_000, by: 97) {
            do {
                let lua = try Lua(limits: .init(memory: memory))
                try lua.register("city.echo") { (value: LuaValue) in value }
                try lua.set("memory", to: ["list": .list((1...100).map { .string("text \($0)") })])
                try lua.run("function f(x) copy = city.echo(memory) return city.echo({x, x .. '!'}) end", name: "test")
                #expect(try lua.call("f", "hello") == ["hello", "hello!"])
                #expect(try lua.value(of: "copy") == lua.value(of: "memory"))
                succeeded += 1
            } catch LuaError.outOfMemory {
            } catch LuaError.badValue(let message) {
                #expect(message.hasSuffix("is too big to copy"))
            } catch LuaError.script(let message, _) {
                #expect(message.contains("not enough memory") || message.hasSuffix("is too big to copy"))
            }
        }
        #expect(succeeded > 0)
    }
}
