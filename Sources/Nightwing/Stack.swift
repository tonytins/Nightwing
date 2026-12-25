import CNightwing

/// Copies values between Swift and Lua's stack. Nothing of the program's own runs in between, as that
/// could run something in Lua, which clears it.
struct Stack {
    let state: OpaquePointer
    /// The most a copy may take. One table can be in another many times, and each is copied.
    let maxBytes: Int

    // MARK: Out of Lua

    /// Copies the value at a place on the stack. Errors call it by `name`.
    func read(at index: Int32, as name: String) throws -> LuaValue {
        var copy = Copy(name: name)
        return try read(at: index, into: &copy)
    }

    private struct Copy {
        let name: String
        var path: [LuaValue.Key] = []
        /// The tables the value is inside.
        var parents: [UnsafeRawPointer] = []
        var bytes = 0

        /// Where the value is, as a script would write it.
        var place: String {
            path.reduce(into: name) { place, key in
                switch key {
                case .integer(let index): place += "[\(index)]"
                case .string(let name): place += ".\(name)"
                }
            }
        }
    }

    private func read(at index: Int32, into copy: inout Copy) throws -> LuaValue {
        try count(MemoryLayout<LuaValue>.stride, in: &copy)
        switch nw_type(state, index) {
        case .nil: return .nil
        case .boolean: return .boolean(nw_boolean(state, index))
        case .integer: return .integer(Int(nw_integer(state, index)))
        case .number: return .number(nw_number(state, index))
        case .string: return .string(try text(at: index, into: &copy))
        case .table: return try table(at: index, into: &copy)
        case .function: throw LuaError.badValue("\(copy.place) is a function, which can't be copied")
        case .other: throw LuaError.badValue("\(copy.place) can't be copied")
        }
    }

    private func table(at index: Int32, into copy: inout Copy) throws -> LuaValue {
        let identity = nw_identity(state, index)
        guard !copy.parents.contains(identity) else { throw LuaError.badValue("\(copy.place) contains itself") }
        guard copy.parents.count < LuaValue.maxDepth else {
            throw LuaError.badValue("\(copy.name) has tables more than \(LuaValue.maxDepth) deep")
        }
        guard nw_reserve(state, 2) else { throw LuaError.outOfMemory }
        copy.parents.append(identity)
        defer { copy.parents.removeLast() }

        var entries: [LuaValue.Key: LuaValue] = [:]
        nw_push_nil(state)
        while nw_next(state, index) {
            let value = nw_count(state)
            let key: LuaValue.Key
            switch nw_type(state, value - 1) {
            case .integer: key = .integer(Int(nw_integer(state, value - 1)))
            case .string: key = .string(try text(at: value - 1, into: &copy))
            default: throw LuaError.badValue("\(copy.place) has a key that isn't a string or an integer")
            }
            copy.path.append(key)
            entries[key] = try read(at: value, into: &copy)
            copy.path.removeLast()
            nw_pop(state)
        }
        return .table(entries)
    }

    private func text(at index: Int32, into copy: inout Copy) throws -> String {
        var length = 0
        let start = nw_string(state, index, &length)
        try count(length, in: &copy)
        let bytes = UnsafeRawBufferPointer(start: start, count: length)
        guard let text = String(validating: bytes, as: UTF8.self) else {
            throw LuaError.badValue("\(copy.place) has text that isn't valid UTF-8")
        }
        return text
    }

    private func count(_ bytes: Int, in copy: inout Copy) throws {
        copy.bytes += bytes
        guard copy.bytes <= maxBytes else { throw LuaError.badValue("\(copy.name) is too big to copy") }
        guard nw_spend(state, bytes) else { throw LuaError.tooManySteps("too many steps") }
    }

    // MARK: Into Lua

    /// Pushes a copy of a value.
    func push(_ value: LuaValue) throws { try push(value, depth: 0) }

    private func push(_ value: LuaValue, depth: Int) throws {
        guard nw_reserve(state, 3) else { throw LuaError.outOfMemory }
        switch value {
        case .nil: nw_push_nil(state)
        case .boolean(let value): nw_push_boolean(state, value)
        case .integer(let value): nw_push_integer(state, Int64(value))
        case .number(let value): nw_push_number(state, value)
        case .string(let value): try push(value)
        case .table(let entries):
            guard depth < LuaValue.maxDepth else {
                throw LuaError.badValue("the value has tables more than \(LuaValue.maxDepth) deep")
            }
            try check(nw_push_table(state, Int32(clamping: entries.count)))
            for (key, value) in entries {
                switch key {
                case .integer(let index): nw_push_integer(state, Int64(index))
                case .string(let name): try push(name)
                }
                try push(value, depth: depth + 1)
                try check(nw_set_entry(state))
            }
        }
    }

    func push(_ text: String) throws {
        var text = text
        try check(text.withUTF8 { bytes in
            bytes.withMemoryRebound(to: CChar.self) { nw_push_string(state, $0.baseAddress, $0.count) }
        })
    }

    // MARK: Failures

    /// Throws what went wrong, unless nothing did.
    func check(_ status: NWStatus) throws {
        switch status {
        case .OK: return
        case .syntax: throw LuaError.syntax(message)
        case .script: throw scriptError
        case .steps: throw LuaError.tooManySteps(message)
        case .memory: throw LuaError.outOfMemory
        }
    }

    var message: String {
        var length = 0
        let text = UnsafeRawBufferPointer(start: nw_message(state, &length), count: length)
        return String(decoding: text, as: UTF8.self)
    }

    private var scriptError: LuaError {
        let message = message
        guard let heading = message.ranges(of: NW_TRACEBACK).last else { return .script(message, traceback: "") }
        return .script(String(message[..<heading.lowerBound]), traceback: String(message[heading.upperBound...]))
    }
}
