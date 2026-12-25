import CNightwing

/// A Lua world of its own, which shares nothing with any other. Give each script one, and it can't
/// touch the rest.
///
/// Scripts have Lua's base, `table`, `string`, `math`, and `utf8` libraries, without what reaches
/// files or gets around the limits. It belongs to whichever actor made it.
public final class Lua {
    /// How much a script may do before it's stopped.
    public struct Limits: Hashable, Sendable {
        /// The work one run may do. A step is about one of Lua's instructions, and searching text or
        /// using memory takes some too. A million is usually some milliseconds, and about a second at
        /// the most. The program's own code, such as `onPrint`, isn't counted.
        public var steps: Int
        /// The most memory, in bytes, that everything in this Lua may take. Its libraries use some.
        public var memory: Int

        public init(steps: Int = 1_000_000, memory: Int = 8 << 20) {
            (self.steps, self.memory) = (steps, memory)
        }
    }

    /// Takes each line a script prints, without a line break. With none, what's printed is dropped.
    public var onPrint: ((String) -> Void)?

    private let state: OpaquePointer

    /// Throws ``LuaError/badLimits(_:)`` when a limit isn't above zero, and
    /// ``LuaError/outOfMemory`` when the memory isn't enough for the libraries.
    public init(limits: Limits = Limits()) throws {
        guard limits.steps > 0, limits.memory > 0 else { throw LuaError.badLimits(limits) }
        guard let state = nw_open(UInt64(limits.steps), limits.memory) else { throw LuaError.outOfMemory }
        self.state = state
        let print: NWPrint = { context, text, length in
            guard let context else { return }
            let lua = Unmanaged<Lua>.fromOpaque(context).takeUnretainedValue()
            lua.onPrint?(String(decoding: UnsafeRawBufferPointer(start: text, count: length), as: UTF8.self))
        }
        nw_set_print(state, print, Unmanaged.passUnretained(self).toOpaque())
    }

    deinit { nw_close(state) }

    /// Runs a script, and throws a ``LuaError`` when it fails. Errors call it by `name`.
    ///
    /// Afterwards this can still be used, but a script that was stopped may have left its own values
    /// half changed. One run inside another, from `onPrint`, shares its steps.
    public func run(_ source: String, name: String) throws {
        var source = source
        // Lua takes a name after "=" as it is, where it would quote any other.
        let chunkName = "=" + name
        // What a script prints to could let go of this while the script still runs.
        try withExtendedLifetime(self) {
            let status = source.withUTF8 { bytes in
                bytes.withMemoryRebound(to: CChar.self) { nw_run(state, $0.baseAddress, $0.count, chunkName) }
            }
            switch status {
            case .OK: return
            case .syntax: throw LuaError.syntax(message)
            case .script: throw scriptError
            case .steps: throw LuaError.tooManySteps(message)
            case .memory: throw LuaError.outOfMemory
            }
        }
    }

    private var message: String {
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

@available(*, unavailable)
extension Lua: Sendable {}
