import CNightwing

/// A Lua world of its own, which shares nothing with any other. Give each script one, and it can't
/// touch the rest.
///
/// Scripts have Lua's base, `table`, `string`, `math`, and `utf8` libraries, without what reaches
/// files or gets around the limits, and the functions the program gives them with `register`. It
/// belongs to whichever actor made it.
///
/// A name can be a global's, such as `on_disaster`, or have dots, such as `city.funds`, for a value
/// in a table.
public final class Lua {
    /// How much a script may do before it's stopped.
    public struct Limits: Hashable, Sendable {
        /// The work one run or call may do. A step is about one of Lua's instructions, and searching
        /// text or using memory takes some too. A million is usually some milliseconds, and about a
        /// second at the most. The program's own code, such as `onPrint`, isn't counted.
        public var steps: Int
        /// The most memory, in bytes, that everything in this Lua may take. Its libraries use some.
        public var memory: Int

        /// Makes limits, which have to be above zero.
        ///
        /// - Parameters:
        ///   - steps: The work one run or call may do.
        ///   - memory: The most memory, in bytes.
        public init(steps: Int = 1_000_000, memory: Int = 8 << 20) {
            (self.steps, self.memory) = (steps, memory)
        }
    }

    /// Takes each line a script prints, without a line break. With none, what's printed is dropped.
    public var onPrint: ((String) -> Void)?

    /// How deep the program and its scripts may call each other. Each time takes a good part of the
    /// stack, which is small on threads other than the main one.
    private static let maxDepth: Int32 = 10

    private let state: OpaquePointer
    private let stack: Stack
    // By the id that Lua has for each. A script can keep one that's been replaced, so none is removed.
    private var functions: [([LuaValue]) throws -> LuaValue] = []

    /// Makes a Lua with its libraries, ready to run a script.
    ///
    /// - Parameter limits: How much a script may do.
    /// - Throws: ``LuaError/badLimits(_:)`` when a limit isn't above zero, or ``LuaError/outOfMemory``
    ///   when the memory isn't enough for the libraries.
    public init(limits: Limits = Limits()) throws {
        guard limits.steps > 0, limits.memory > 0 else { throw LuaError.badLimits(limits) }
        guard let state = nw_open(UInt64(limits.steps), limits.memory) else { throw LuaError.outOfMemory }
        self.state = state
        stack = Stack(state: state, maxBytes: limits.memory)

        let print: NWPrint = { context, text, length in
            guard let context else { return }
            let lua = Unmanaged<Lua>.fromOpaque(context).takeUnretainedValue()
            lua.onPrint?(String(decoding: UnsafeRawBufferPointer(start: text, count: length), as: UTF8.self))
        }
        let call: NWCall = { context, id in
            guard let context else { return -1 }
            return Unmanaged<Lua>.fromOpaque(context).takeUnretainedValue().answer(id)
        }
        nw_set_program(state, print, call, Unmanaged.passUnretained(self).toOpaque())
    }

    deinit { nw_close(state) }

    // MARK: Running

    /// Runs a script, and keeps what it set up.
    ///
    /// Afterwards this can still be used, but a script that was stopped may have left its own values
    /// half changed. One run or call inside another, from the program's own functions, shares its steps,
    /// and they can go 10 deep.
    ///
    /// - Parameters:
    ///   - source: The script, as text.
    ///   - name: What errors call it, such as its file's name.
    /// - Throws: A ``LuaError`` when the script isn't Lua, fails, or goes over a limit.
    public func run(_ source: String, name: String) throws {
        var source = source
        // Lua takes a name after "=" as it is, where it would quote any other.
        let chunkName = "=" + name
        try keepingAlive {
            try checkDepth()
            try stack.check(source.withUTF8 { bytes in
                bytes.withMemoryRebound(to: CChar.self) { nw_run(state, $0.baseAddress, $0.count, chunkName) }
            })
        }
    }

    /// Whether a script has a function by this name, such as one for something that happened.
    ///
    /// - Parameter name: The function's name.
    /// - Returns: Whether ``call(_:_:)`` would find it.
    /// - Throws: ``LuaError/badName(_:)`` when a part of the name is empty.
    public func hasFunction(_ name: String) throws -> Bool {
        try keepingAlive {
            try find(name)
            return nw_type(state, -1) == .function
        }
    }

    /// Calls a script's function.
    ///
    /// - Parameters:
    ///   - name: The function's name.
    ///   - arguments: What to give it.
    /// - Returns: The first value the function returns, or `nil` when it returns none.
    /// - Throws: ``LuaError/noFunction(_:)`` when there's none by that name, or another ``LuaError`` when
    ///   it fails, goes over a limit, or returns something that can't be copied.
    @discardableResult
    public func call(_ name: String, _ arguments: any LuaConvertible...) throws -> LuaValue {
        let values = arguments.map(\.luaValue)
        return try keepingAlive {
            try checkDepth()
            try find(name)
            guard nw_type(state, -1) == .function else { throw LuaError.noFunction(name) }
            for value in values { try stack.push(value) }
            try stack.check(nw_call(state, Int32(clamping: values.count)))
            return try stack.read(at: nw_count(state), as: "what \(name) returned")
        }
    }

    // MARK: Values

    /// Copies a script's value.
    ///
    /// - Parameter name: The value's name.
    /// - Returns: A copy, or `nil` when there's no such value.
    /// - Throws: ``LuaError/badValue(_:)`` when something in it can't be copied, such as a function.
    public func value(of name: String) throws -> LuaValue {
        try keepingAlive {
            try find(name)
            return try stack.read(at: nw_count(state), as: name)
        }
    }

    /// Gives scripts a copy of a value, in place of what was there.
    ///
    /// To bring back what a script had saved, set it before running the script, and have the script
    /// begin with `memory = memory or {}`.
    ///
    /// - Parameters:
    ///   - name: The value's name. Tables it goes through are made when they aren't there.
    ///   - value: The value to copy.
    /// - Throws: ``LuaError/badName(_:)`` when the name goes through something that isn't a table, or
    ///   ``LuaError/outOfMemory`` when the copy doesn't fit.
    public func set(_ name: String, to value: LuaValue) throws {
        try keepingAlive {
            try check(name: name)
            try stack.push(value)
            try store(name)
        }
    }

    /// Gives scripts a copy of a value of the program's own type.
    ///
    /// - Parameters:
    ///   - name: The value's name, as for ``set(_:to:)-(_,LuaValue)``.
    ///   - value: The value to copy.
    /// - Throws: The same errors as ``set(_:to:)-(_,LuaValue)``.
    public func set(_ name: String, to value: some LuaConvertible) throws {
        try set(name, to: value.luaValue)
    }

    // MARK: Functions

    /// Gives scripts a function of the program's, which returns a value.
    ///
    /// Arguments are checked before it's called. One that's missing is `nil`, which only an optional
    /// takes, and any left over are ignored, as Lua does. What it throws becomes an error in the
    /// script, which can catch it. This keeps the function for good, so capture weakly what owns this.
    ///
    /// - Parameters:
    ///   - name: What scripts call it.
    ///   - function: What it does.
    /// - Throws: ``LuaError/badName(_:)`` when the name goes through something that isn't a table.
    public func register<each Argument: LuaConvertible, Result: LuaConvertible>(
        _ name: String, _ function: @escaping (repeat each Argument) throws -> Result
    ) throws {
        try add(name) { values in
            var arguments = Arguments(values: values, function: name)
            return try function(repeat try arguments.next((each Argument).self)).luaValue
        }
    }

    /// Gives scripts a function of the program's, which returns nothing.
    ///
    /// Otherwise it's the same as ``register(_:_:)-(_,(Argument)->Result)``.
    ///
    /// - Parameters:
    ///   - name: What scripts call it.
    ///   - function: What it does.
    /// - Throws: ``LuaError/badName(_:)`` when the name goes through something that isn't a table.
    public func register<each Argument: LuaConvertible>(
        _ name: String, _ function: @escaping (repeat each Argument) throws -> Void
    ) throws {
        try add(name) { values in
            var arguments = Arguments(values: values, function: name)
            try function(repeat try arguments.next((each Argument).self))
            return .nil
        }
    }

    private struct Arguments {
        let values: [LuaValue]
        let function: String
        var count = 0

        mutating func next<Argument: LuaConvertible>(_ type: Argument.Type) throws -> Argument {
            let value = count < values.count ? values[count] : .nil
            count += 1
            do { return try Argument(luaValue: value) } catch {
                throw LuaError.badValue("bad argument #\(count) to '\(function)' (\(error))")
            }
        }
    }

    private func add(_ name: String, _ function: @escaping ([LuaValue]) throws -> LuaValue) throws {
        try keepingAlive {
            try check(name: name)
            try stack.check(nw_push_function(state, Int64(functions.count)))
            try store(name)
            functions.append(function)
        }
    }

    /// Carries out a script's call to a function of the program's. Returns how many results it pushed,
    /// or -1 with an error on the stack.
    private func answer(_ id: Int64) -> Int32 {
        do {
            // Copied before the function runs, as it may run something in Lua, which clears the stack.
            let count = nw_count(state)
            let arguments = try (0..<count).map { try stack.read(at: $0 + 1, as: "argument #\($0 + 1)") }
            let result = try functions[Int(id)](arguments)
            nw_clear(state)
            try stack.push(result)
            return 1
        } catch {
            nw_clear(state)
            // When there's no memory for the message, that's the error it leaves instead.
            try? stack.push("\(error)")
            return -1
        }
    }

    private func checkDepth() throws {
        guard nw_depth(state) < Self.maxDepth else {
            throw LuaError.script("the program and its scripts call each other more than \(Self.maxDepth) deep", traceback: "")
        }
    }

    // MARK: Names

    private func check(name: String) throws {
        guard !name.split(separator: ".", omittingEmptySubsequences: false).contains("") else {
            throw LuaError.badName("'\(name)' has a part with no name")
        }
    }

    /// Pushes the value by a name.
    private func find(_ name: String) throws {
        try check(name: name)
        try stack.check(nw_find(state, name, name.utf8.count))
    }

    /// Puts the value on top of the stack under a name.
    private func store(_ name: String) throws {
        let status = nw_store(state, name, name.utf8.count)
        guard status != .script else { throw LuaError.badName(stack.message) }
        try stack.check(status)
    }

    /// Starts from an empty stack. A function of the program's could let go of this while a script is
    /// still running, so it's kept until the end.
    private func keepingAlive<Result>(_ body: () throws -> Result) rethrows -> Result {
        try withExtendedLifetime(self) {
            nw_clear(state)
            defer { nw_clear(state) }
            return try body()
        }
    }
}

@available(*, unavailable)
extension Lua: Sendable {}
