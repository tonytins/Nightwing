/// A copy of a value from a script, or one to give it. Changing it changes nothing in Lua.
///
/// It's `Codable`, so a program can save it. See ``LuaValue/encode(to:)`` for how it's written.
public enum LuaValue: Hashable, Sendable {
    case `nil`
    case boolean(Bool)
    /// Lua keeps whole numbers apart from the rest, so `1` and `1.0` are written differently, though a
    /// script takes them as equal.
    case integer(Int)
    case number(Double)
    case string(String)
    case table([Key: LuaValue])

    /// What a value in a table is under. A list's are the integers from 1.
    public enum Key: Hashable, Sendable {
        case integer(Int)
        case string(String)
    }

    /// How deep tables may be inside each other, on the way in and out.
    public static let maxDepth = 50

    /// The value in a table, or `nil` when there's none or this isn't a table.
    public subscript(key: Key) -> LuaValue {
        guard case .table(let entries) = self else { return .nil }
        return entries[key] ?? .nil
    }

    /// What Lua calls its type, with integers told apart.
    public var typeName: String {
        switch self {
        case .nil: "nil"
        case .boolean: "boolean"
        case .integer: "integer"
        case .number: "number"
        case .string: "string"
        case .table: "table"
        }
    }

    /// A table with these values under the integers from 1.
    public static func list(_ values: some Sequence<LuaValue>) -> LuaValue {
        .table(Dictionary(uniqueKeysWithValues: zip(1..., values).map { (.integer($0), $1) }))
    }
}

// MARK: - Literals

extension LuaValue: ExpressibleByNilLiteral, ExpressibleByBooleanLiteral, ExpressibleByIntegerLiteral,
    ExpressibleByFloatLiteral, ExpressibleByStringLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral
{
    public init(nilLiteral: ()) { self = .nil }
    public init(booleanLiteral value: Bool) { self = .boolean(value) }
    public init(integerLiteral value: Int) { self = .integer(value) }
    public init(floatLiteral value: Double) { self = .number(value) }
    public init(stringLiteral value: String) { self = .string(value) }
    public init(arrayLiteral elements: LuaValue...) { self = .list(elements) }
    /// A key written twice has its last value, as in Lua.
    public init(dictionaryLiteral elements: (Key, LuaValue)...) {
        self = .table(Dictionary(elements) { $1 })
    }
}

extension LuaValue.Key: ExpressibleByIntegerLiteral, ExpressibleByStringLiteral {
    public init(integerLiteral value: Int) { self = .integer(value) }
    public init(stringLiteral value: String) { self = .string(value) }
}

extension LuaValue.Key: Comparable {
    /// Integers come before strings.
    public static func < (left: Self, right: Self) -> Bool {
        switch (left, right) {
        case (.integer(let left), .integer(let right)): left < right
        case (.string(let left), .string(let right)): left < right
        case (.integer, .string): true
        case (.string, .integer): false
        }
    }
}

// MARK: - Saving

extension LuaValue: Codable {
    private enum CodingKeys: String, CodingKey, CaseIterable {
        case `nil`, boolean, integer, number, string, table
    }

    /// Writes the value under the name of its type, such as `{"integer": 5}`, so an integer and a
    /// number stay apart. `nil` is `{"nil": true}`. A number JSON has no way to write is the string
    /// `inf`, `-inf`, or `nan`.
    ///
    /// A table is a list of entries in order of key, each with a `value`, and its key as `index` or
    /// `name`: `{"table": [{"name": "bailouts", "value": {"integer": 1}}]}`.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .nil: try container.encode(true, forKey: .nil)
        case .boolean(let value): try container.encode(value, forKey: .boolean)
        case .integer(let value): try container.encode(value, forKey: .integer)
        case .number(let value) where value.isFinite: try container.encode(value, forKey: .number)
        case .number(let value): try container.encode(value.isNaN ? "nan" : "\(value)", forKey: .number)
        case .string(let value): try container.encode(value, forKey: .string)
        case .table(let entries):
            try container.encode(entries.sorted { $0.key < $1.key }.map { Entry(key: $0, value: $1) }, forKey: .table)
        }
    }

    /// Reads what ``encode(to:)`` writes. Anything else is an error, a type it doesn't know included.
    public init(from decoder: any Decoder) throws {
        // Each table's key is in the path to what's inside it.
        guard decoder.codingPath.count(where: { $0.stringValue == CodingKeys.table.rawValue }) <= Self.maxDepth else {
            throw DecodingError.dataCorrupted(.init(
                codingPath: decoder.codingPath, debugDescription: "There are tables more than \(Self.maxDepth) deep."))
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard container.allKeys.count == 1, let type = container.allKeys.first else {
            throw DecodingError.dataCorrupted(.init(
                codingPath: decoder.codingPath,
                debugDescription: "A value needs one type, out of \(CodingKeys.allCases.map(\.rawValue).joined(separator: ", "))."))
        }
        switch type {
        case .nil: self = .nil
        case .boolean: self = .boolean(try container.decode(Bool.self, forKey: type))
        case .integer: self = .integer(try container.decode(Int.self, forKey: type))
        case .number: self = .number(try Self.number(in: container))
        case .string: self = .string(try container.decode(String.self, forKey: type))
        case .table:
            var entries: [Key: LuaValue] = [:]
            for entry in try container.decode([Entry].self, forKey: type) {
                guard entries.updateValue(entry.value, forKey: entry.key) == nil else {
                    throw DecodingError.dataCorruptedError(
                        forKey: type, in: container, debugDescription: "Two entries have the key \(entry.key).")
                }
            }
            self = .table(entries)
        }
    }

    private static func number(in container: KeyedDecodingContainer<CodingKeys>) throws -> Double {
        if let value = try? container.decode(Double.self, forKey: .number) { return value }
        switch try container.decode(String.self, forKey: .number) {
        case "inf": return .infinity
        case "-inf": return -.infinity
        case "nan": return .nan
        case let other:
            throw DecodingError.dataCorruptedError(
                forKey: .number, in: container, debugDescription: "'\(other)' isn't a number.")
        }
    }

    private struct Entry: Codable {
        let key: Key
        let value: LuaValue

        enum CodingKeys: String, CodingKey { case index, name, value }

        init(key: Key, value: LuaValue) { (self.key, self.value) = (key, value) }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            let index = try container.decodeIfPresent(Int.self, forKey: .index)
            let name = try container.decodeIfPresent(String.self, forKey: .name)
            switch (index, name) {
            case (let index?, nil): key = .integer(index)
            case (nil, let name?): key = .string(name)
            default:
                throw DecodingError.dataCorrupted(.init(
                    codingPath: decoder.codingPath, debugDescription: "An entry needs an index or a name, and not both."))
            }
            value = try container.decode(LuaValue.self, forKey: .value)
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            switch key {
            case .integer(let index): try container.encode(index, forKey: .index)
            case .string(let name): try container.encode(name, forKey: .name)
            }
            try container.encode(value, forKey: .value)
        }
    }
}
