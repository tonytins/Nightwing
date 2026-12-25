import Testing

import Nightwing

// A Lua update that adds a function fails this, so someone decides whether scripts may have it.
@Test func `scripts have these functions and no others`() throws {
    let source = """
        for _, library in ipairs({'_G', 'math', 'string', 'table', 'utf8'}) do
          local names = {}
          for name in pairs(library == '_G' and _G or _G[library]) do names[#names + 1] = name end
          table.sort(names)
          print(library .. ': ' .. table.concat(names, ' '))
        end
        """
    #expect(try output(of: source) == [
        "_G: _G _VERSION assert error getmetatable ipairs load math next pairs pcall print rawequal rawget rawlen rawset select setmetatable string table tonumber tostring type utf8",
        "math: abs acos asin atan ceil cos deg exp floor fmod frexp huge ldexp log max maxinteger min mininteger modf pi rad random randomseed sin sqrt tan tointeger type ult",
        "string: byte char find format gmatch gsub len lower match pack packsize rep reverse sub unpack upper",
        "table: concat create insert move pack remove sort unpack",
        "utf8: char charpattern codepoint codes len offset",
    ])
}

@Test(arguments: [
    ("local t = {3, 1, 2} table.sort(t) table.insert(t, 4) table.insert(t, 1, 0) print(table.concat(t, ','))", "0,1,2,3,4"),
    ("local t = {1, 2, 3} print(table.remove(t, 1), table.remove(t), #t, table.unpack(t))", "1\t3\t1\t2"),
    ("print(table.concat(table.move({1, 2, 3}, 2, 3, 1), ','))", "2,3,3"),
    ("print(('a b'):gsub('%w', 'x'))", "x x\t2"),
    ("print(('f(a(b)c) d'):match('%b()'), ('one two'):find('two', 1, true))", "(a(b)c)\t5\t7"),
    ("for k, v in ('a=1, b=2'):gmatch('(%w+)=(%w+)') do print(k .. v) break end", "a1"),
    ("print(load('return ...', 'x', 't', {})(7), load('return y', 'x', 't', {y = 8})(), load('return type(1)')())", "7\t8\tnumber"),
    ("print(load('x ='))", "nil\t[string \"x =\"]:1: unexpected symbol near <eof>"),
    ("print(tonumber('0x10'), tonumber('z', 36), ('%5.1f'):format(2.25), utf8.len('héllo'))", "16\t35\t  2.2\t5"),
    ("print(getmetatable(setmetatable({}, {__metatable = 'mine'})), pcall(setmetatable, 1, {}))", "mine\tfalse\tbad argument #1 to 'setmetatable' (table expected, got number)"),
    ("print(pcall(table.insert, {1}, 5, 1))", "false\tbad argument #2 to 'table.insert' (position out of bounds)"),
])
func `the changed functions work as Lua's do`(source: String, expected: String) throws {
    let line = try #require(try output(of: source).first)
    #expect(line == expected)
}
