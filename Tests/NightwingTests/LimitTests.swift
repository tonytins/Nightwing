import Foundation
import Testing

import Nightwing

/// A script that would run for minutes, or forever, if nothing stopped it.
struct Hostile: CustomTestStringConvertible, Sendable {
    let name: String
    let source: String
    var testDescription: String { name }

    init(_ name: String, _ source: String) { (self.name, self.source) = (name, source) }
}

private let endless = [
    Hostile("loop", "while true do end"),
    Hostile("caught loop", "while true do pcall(function() while true do end end) end"),
    Hostile("closing loop", "local x <close> = setmetatable({}, {__close = function() while true do end end}) while true do end"),
    Hostile("loop in an error's text", "error(setmetatable({}, {__tostring = function() while true do end end}))"),
    Hostile("loop in a sort", "table.sort({3, 1, 2}, function() while true do end end)"),
    Hostile("loaded loop", "load('while true do end')()"),
    Hostile("endless reader", "load(function() return ' ' end)"),
    Hostile("pattern", "(('a'):rep(60)):find(('a-'):rep(12) .. 'b')"),
    Hostile("gmatch pattern", "for _ in (('a'):rep(60)):gmatch(('a-'):rep(12) .. 'b') do end"),
    Hostile("pattern with a long set", "(('a'):rep(1e6)):find('[' .. ('b'):rep(1e6) .. ']')"),
    Hostile("balanced pattern", "(('('):rep(1e6)):find('%b()')"),
    Hostile("plain search", "(('a'):rep(2e6)):find(('a'):rep(1e6) .. 'b', 1, true)"),
    Hostile("big move", "table.move({}, 1, math.maxinteger - 1, 2)"),
    Hostile("work on big text", "local s = ('x'):rep(4e6) while true do s:upper() end"),
    Hostile("reading big text", "local s = ('x'):rep(4e6) while true do utf8.len(s) end"),
    Hostile("comparing big text", "local s, t = ('x'):rep(3e6), ('x'):rep(3e6) while true do local _ = s == t end"),
    Hostile("ordering big text", "local s, t = ('x'):rep(3e6), ('x'):rep(3e6) while true do local _ = s < t end"),
    Hostile("big text as a number", "local s = (' '):rep(3e6) .. '1' while true do local _ = s + 1 end"),
    Hostile("many arguments", "local function f(...) while true do local function g(...) end g(...) end end f(table.unpack({}, 1, 2e5))"),
    Hostile("inserting at the start", "local t = {} while true do table.insert(t, 1, 0) end"),
    Hostile("sorting again and again", "local t = {} for i = 1, 1e5 do t[i] = i end while true do table.sort(t) end"),
    Hostile("caught lack of memory", "local t = {} for i = 1, 2e4 do t[i] = {} end while true do pcall(string.rep, 'x', 1e8) end"),
]

private let refused = [
    Hostile("made-up length, insert", "table.insert(setmetatable({}, {__len = function() return math.maxinteger - 1 end}), 1, 1)"),
    Hostile("made-up length, remove", "table.remove(setmetatable({}, {__len = function() return math.maxinteger - 1 end}), 1)"),
    Hostile("made-up length, sort", "table.sort(setmetatable({}, {__len = function() return 2^31 - 2 end, __index = type}))"),
    Hostile("finalizer", "setmetatable({}, {__gc = function() while true do end end})"),
    Hostile("compiled Lua", "assert(load('\\27Lua'))"),
    Hostile("compiled Lua, asked for", "assert(load('\\27Lua', 'x', 'b'))"),
    Hostile("endless calls through C", "local function f() return (('x'):gsub('x', f)) end f()"),
    Hostile("deep nesting", "assert(load(('('):rep(1e5)))"),
]

private let recursions = [
    Hostile("gsub", "local function f() return (('x'):gsub('x', f)) end f()"),
    Hostile("gsub in a deep pattern", "local function f() (('a'):rep(180)):find(('a?'):rep(180)) return (('x'):gsub('x', f)) end f()"),
    Hostile("format", "local t t = setmetatable({}, {__tostring = function() return ('%s'):format(t) end}) tostring(t)"),
    Hostile("sort", "local function f() table.sort({2, 1}, f) end f()"),
    Hostile("concat", "local function f() table.concat(setmetatable({}, {__index = f}), '', 1, 1) end f()"),
    Hostile("pcall", "local function f() assert(pcall(f)) end f()"),
    Hostile("load", "local function f() load(f) end f() error('no')"),
    Hostile("nesting", "assert(load(('('):rep(1e4)))"),
    Hostile("metamethod", "local t t = setmetatable({}, {__add = function() return t + t end}) return t + t"),
    Hostile("print", "print()"),
    Hostile("the program and back", "function f() again() end f()"),
    Hostile("the program and back, then gsub", "local function g() return (('x'):gsub('x', g)) end function f() pcall(again) g() end f()"),
    Hostile("the program and back, in gsub", "function f() return (('x'):gsub('x', function() again() end)) end f()"),
]

private let smallStack = 384 << 10

@Suite(.timeLimit(.minutes(1)))
struct LimitTests {
    @Test(arguments: endless)
    func `is stopped when it runs out of steps`(script: Hostile) throws {
        let lua = try Lua()
        let clock = ContinuousClock()
        let start = clock.now
        let error = #expect(throws: LuaError.self) { try lua.run(script.source, name: "test") }
        #expect(clock.now - start < .seconds(10))
        guard case .tooManySteps(let message) = error else {
            return #expect(Bool(false), "\(error as Any)")
        }
        #expect(message.hasSuffix("too many steps"))
        try lua.run("assert(1 + 1 == 2)", name: "after")
    }

    @Test(arguments: refused)
    func `is refused`(script: Hostile) throws {
        let lua = try Lua()
        let error = #expect(throws: LuaError.self) { try lua.run(script.source, name: "test") }
        guard case .script = error else { return #expect(Bool(false), "\(error as Any)") }
        try lua.run("assert(1 + 1 == 2)", name: "after")
    }

    @Test func `says where the steps ran out`() throws {
        #expect(throws: LuaError.tooManySteps("test:2: too many steps")) {
            try Lua().run("local x = 0\nwhile true do x = x + 1 end", name: "test")
        }
        #expect(throws: LuaError.tooManySteps("test:2: too many steps")) {
            try Lua().run("\ntable.move({}, 1, 1e9, 2)", name: "test")
        }
    }

    @Test(arguments: ["local t = {} while true do t[#t + 1] = {} end", "return ('x'):rep(1e8)", "local function f() return 1 + f() end f()"])
    func `is stopped when it runs out of memory`(source: String) throws {
        let lua = try Lua(limits: .init(steps: 100_000_000, memory: 1 << 20))
        #expect(throws: LuaError.outOfMemory) { try lua.run(source, name: "test") }
        try lua.run("assert(1 + 1 == 2)", name: "after")
    }

    @Test func `every run gets all its steps`() throws {
        let lua = try Lua(limits: .init(steps: 20_000))
        for _ in 1...50 { try lua.run("for i = 1, 10000 do end", name: "test") }
    }

    @Test func `the program's own code takes no steps`() throws {
        let lua = try Lua(limits: .init(steps: 20_000))
        lua.onPrint = { _ in
            let end = ContinuousClock.now + .milliseconds(100)
            while ContinuousClock.now < end {}
        }
        try lua.run("print() for i = 1, 10000 do end", name: "test")
    }

    @Test func `a run inside another shares its steps`() throws {
        let lua = try Lua(limits: .init(steps: 20_000))
        lua.onPrint = { _ in try? lua.run("for i = 1, 10000 do end", name: "inner") }
        #expect(throws: LuaError.self) { try lua.run("while true do print() end", name: "outer") }
    }

    @Test func `limits have to be above zero, and leave room for the libraries`() {
        #expect(throws: LuaError.badLimits(.init(steps: 0))) { try Lua(limits: .init(steps: 0)) }
        #expect(throws: LuaError.badLimits(.init(memory: -1))) { try Lua(limits: .init(memory: -1)) }
        // Memory can run out at any point while it opens.
        for memory in stride(from: 1, to: 8_000, by: 100) {
            #expect(throws: LuaError.outOfMemory) { try Lua(limits: .init(memory: memory)) }
        }
    }

    // Threads other than the main one have far less of the stack that Lua's calls through C use.
    // Swift's own have 512 KB on macOS, so this leaves room for whatever called Lua.
    @Test(arguments: recursions)
    func `endless calls through C fit a small stack`(script: Hostile) async {
        let error: LuaError? = await withCheckedContinuation { continuation in
            let thread = Thread {
                do {
                    let lua = try Lua()
                    lua.onPrint = { _ in try? lua.run("print()", name: "inner") }
                    try lua.register("again") { try lua.call("f") }
                    defer { lua.onPrint = nil }
                    try lua.run(script.source, name: "test")
                    continuation.resume(returning: nil)
                } catch { continuation.resume(returning: error as? LuaError) }
            }
            thread.stackSize = smallStack
            thread.start()
        }
        // Printing is caught on the Swift side, so only that one ends well.
        if script.name == "print" { return #expect(error == nil) }
        switch error {
        case .script, .tooManySteps: break
        default: #expect(Bool(false), "\(error as Any)")
        }
    }
}
