/// A type that scripts can give to a function of the program's, and be given.
public protocol LuaConvertible {
    /// Makes one from a script's value.
    ///
    /// - Parameter luaValue: The value, which is `nil` for an argument that was left out.
    /// - Throws: An error when the value isn't one of these. Its description is what the script is told,
    ///   after which argument it was.
    init(luaValue: LuaValue) throws
    /// The value a script is given.
    var luaValue: LuaValue { get }
}

private func mismatch(_ expected: String, _ value: LuaValue) -> LuaError {
    .badValue("\(expected) expected, got \(value.typeName)")
}

extension LuaValue: LuaConvertible {
    public init(luaValue: LuaValue) { self = luaValue }
    public var luaValue: LuaValue { self }
}

extension Bool: LuaConvertible {
    public init(luaValue: LuaValue) throws {
        guard case .boolean(let value) = luaValue else { throw mismatch("boolean", luaValue) }
        self = value
    }

    public var luaValue: LuaValue { .boolean(self) }
}

extension Int: LuaConvertible {
    /// Takes a number with nothing after the point too, as Lua does.
    public init(luaValue: LuaValue) throws {
        switch luaValue {
        case .integer(let value): self = value
        case .number(let number):
            guard let value = Int(exactly: number) else {
                throw LuaError.badValue("integer expected, got \(number)")
            }
            self = value
        default: throw mismatch("integer", luaValue)
        }
    }

    public var luaValue: LuaValue { .integer(self) }
}

extension Double: LuaConvertible {
    public init(luaValue: LuaValue) throws {
        switch luaValue {
        case .integer(let value): self = Double(value)
        case .number(let value): self = value
        default: throw mismatch("number", luaValue)
        }
    }

    public var luaValue: LuaValue { .number(self) }
}

extension String: LuaConvertible {
    public init(luaValue: LuaValue) throws {
        guard case .string(let value) = luaValue else { throw mismatch("string", luaValue) }
        self = value
    }

    public var luaValue: LuaValue { .string(self) }
}

/// An argument that can be left out.
extension Optional: LuaConvertible where Wrapped: LuaConvertible {
    public init(luaValue: LuaValue) throws {
        self = luaValue == .nil ? .none : .some(try Wrapped(luaValue: luaValue))
    }

    public var luaValue: LuaValue { self?.luaValue ?? .nil }
}

/// A table whose keys are the integers from 1, with none missing.
extension Array: LuaConvertible where Element: LuaConvertible {
    public init(luaValue: LuaValue) throws {
        guard case .table(let entries) = luaValue else { throw mismatch("list", luaValue) }
        self = try (0..<entries.count).map { index in
            guard let value = entries[.integer(index + 1)] else {
                throw LuaError.badValue("list expected, got a table with other keys")
            }
            return try Element(luaValue: value)
        }
    }

    public var luaValue: LuaValue { .list(map(\.luaValue)) }
}

/// A table whose keys are all strings.
extension Dictionary: LuaConvertible where Key == String, Value: LuaConvertible {
    public init(luaValue: LuaValue) throws {
        guard case .table(let entries) = luaValue else { throw mismatch("table", luaValue) }
        self.init(minimumCapacity: entries.count)
        for (key, value) in entries {
            guard case .string(let name) = key else {
                throw LuaError.badValue("table expected with names for keys, got one with integers")
            }
            self[name] = try Value(luaValue: value)
        }
    }

    public var luaValue: LuaValue {
        .table([LuaValue.Key: LuaValue](uniqueKeysWithValues: map { (.string($0), $1.luaValue) }))
    }
}
