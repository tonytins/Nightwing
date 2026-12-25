import Foundation
import Testing

import Nightwing

private let everything: LuaValue = [
    "nothing": .table([:]), "yes": true, "count": 5, "share": 0.5, "whole": .number(1), "name": "héllo \0 wörld",
    "list": [1, "two", [3]], 7: "seven", -1: .integer(.min), "far": .number(.infinity),
]

@Test func `a value comes back from Lua as it went in`() throws {
    let lua = try Lua()
    try lua.set("memory", to: everything)
    #expect(try lua.value(of: "memory") == everything)
}

@Test func `reads what a script made`() throws {
    let lua = try Lua()
    try lua.run("memory = {bailouts = 2, share = 1.0, names = {'a', 'b'}, [2.0] = false} x = {y = {z = 9}}", name: "test")
    #expect(try lua.value(of: "memory") == ["bailouts": 2, "share": 1.0, "names": ["a", "b"], 2: false])
    #expect(try lua.value(of: "x.y.z") == 9)
    #expect(try lua.value(of: "x.none.z") == .nil)
    #expect(try lua.value(of: "x.y.z.further") == .nil)
    #expect(try lua.value(of: "memory")["names"][2] == "b")
}

@Test(arguments: [
    ("memory = print", "memory is a function, which can't be copied"),
    ("memory = {list = {1, 2, print}}", "memory.list[3] is a function, which can't be copied"),
    ("memory = {} memory.inside = {memory}", "memory.inside[1] contains itself"),
    ("memory = {[1.5] = 1}", "memory has a key that isn't a string or an integer"),
    ("memory = {a = {[true] = 1}}", "memory.a has a key that isn't a string or an integer"),
    ("memory = {name = '\\xff'}", "memory.name has text that isn't valid UTF-8"),
    ("memory = {} local t = memory for i = 1, 60 do t.t = {} t = t.t end", "memory has tables more than 50 deep"),
    // Forty tables, and a trillion once copied.
    ("memory = {} for i = 1, 40 do memory = {memory, memory} end", "memory is too big to copy"),
])
func `what can't be copied is refused, and says where it is`(source: String, expected: String) throws {
    let lua = try Lua()
    try lua.run(source, name: "test")
    #expect(throws: LuaError.badValue(expected)) { try lua.value(of: "memory") }
    #expect(try lua.value(of: "none") == .nil)
}

@Test func `prints as a script would write it`() {
    let value: LuaValue = ["bailouts": 1, 2: "two \"2\"", "list": [0.5, .nil], "on": true]
    #expect("\(value)" == #"{[2] = "two \"2\"", bailouts = 1, list = {[1] = 0.5, [2] = nil}, on = true}"#)
}

@Test func `tables may be as deep one way as the other`() throws {
    var value: LuaValue = 1
    for _ in 1...LuaValue.maxDepth { value = [value] }
    let lua = try Lua()
    try lua.set("deep", to: value)
    #expect(try lua.value(of: "deep") == value)
    #expect(try JSONDecoder().decode(LuaValue.self, from: JSONEncoder().encode(value)) == value)

    let deeper: LuaValue = [value]
    #expect(throws: LuaError.badValue("the value has tables more than 50 deep")) { try lua.set("deep", to: deeper) }
    #expect(try lua.value(of: "deep") == value)
    #expect(throws: DecodingError.self) { try JSONDecoder().decode(LuaValue.self, from: JSONEncoder().encode(deeper)) }
}

@Test func `names have to lead somewhere`() throws {
    let lua = try Lua()
    for name in ["", ".", "city.", ".funds", "city..funds"] {
        #expect(throws: LuaError.badName("'\(name)' has a part with no name")) { try lua.set(name, to: 1) }
        #expect(throws: LuaError.self) { try lua.value(of: name) }
    }
    try lua.set("city.funds", to: 5)
    #expect(throws: LuaError.badName("'city.funds' is a number, not a table")) { try lua.set("city.funds.more", to: 1) }
    #expect(try lua.value(of: "city") == ["funds": 5])
}

@Test func `names pass by what a script does to its globals`() throws {
    let lua = try Lua()
    try lua.run("setmetatable(_G, {__index = function() error('no') end, __newindex = function() error('no') end})", name: "strict")
    try lua.set("memory", to: 1)
    #expect(try lua.value(of: "memory") == 1)
    #expect(try !lua.hasFunction("on_fire"))
}

@Test func `running out of memory leaves a Lua that works`() throws {
    let lua = try Lua(limits: .init(memory: 100_000))
    try lua.set("memory", to: "kept")
    #expect(throws: LuaError.outOfMemory) { try lua.set("memory", to: String(repeating: "x", count: 200_000)) }
    #expect(throws: LuaError.outOfMemory) { try lua.set("memory", to: Array(1...20_000)) }
    #expect(try lua.value(of: "memory") == "kept")
}

@Suite struct SavingTests {
    private func json(_ value: LuaValue) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    // What's in saves already, so a change here breaks them.
    @Test(arguments: [
        (.nil, #"{"nil":true}"#), (true, #"{"boolean":true}"#), (5, #"{"integer":5}"#), (0.5, #"{"number":0.5}"#),
        (.number(-.infinity), #"{"number":"-inf"}"#), ("two", #"{"string":"two"}"#), ([:], #"{"table":[]}"#),
        (["b": 1, "a": [0.5]],
         #"{"table":[{"name":"a","value":{"table":[{"index":1,"value":{"number":0.5}}]}},{"name":"b","value":{"integer":1}}]}"#),
    ] as [(LuaValue, String)])
    func `is written this way`(value: LuaValue, expected: String) throws {
        #expect(try json(value) == expected)
        #expect(try JSONDecoder().decode(LuaValue.self, from: Data(expected.utf8)) == value)
    }

    @Test func `comes back whole, integers and numbers apart`() throws {
        let data = try PropertyListEncoder().encode(everything)
        #expect(try PropertyListDecoder().decode(LuaValue.self, from: data) == everything)
        #expect(try JSONDecoder().decode(LuaValue.self, from: Data(try json(everything).utf8)) == everything)
        #expect(try JSONDecoder().decode(LuaValue.self, from: Data(try json(.number(1)).utf8)) == .number(1))
    }

    @Test(arguments: [
        "{}", "5", #"{"date":1}"#, #"{"integer":1,"string":"x"}"#, #"{"integer":"1"}"#, #"{"number":"many"}"#,
        #"{"table":[{"value":{"integer":1}}]}"#, #"{"table":[{"index":1}]}"#,
        #"{"table":[{"index":1,"name":"a","value":{"integer":1}}]}"#,
        #"{"table":[{"index":1,"value":{"integer":1}},{"index":1,"value":{"integer":2}}]}"#,
    ])
    func `anything else is refused`(json: String) {
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(LuaValue.self, from: Data(json.utf8)) }
    }
}
