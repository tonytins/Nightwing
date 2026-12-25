import CNightwing

/// A Lua world of its own, which shares nothing with any other. It stays internal until scripts have
/// limits.
final class Lua {
    private let state: OpaquePointer

    init() throws {
        guard let state = nw_open() else { throw LuaError.outOfMemory }
        self.state = state
    }

    deinit { nw_close(state) }

    /// Runs a script. Errors call it by `name`.
    func run(_ source: String, name: String) throws {
        var source = source
        // Lua takes a name after "=" as it is, where it would quote any other.
        let status = source.withUTF8 { bytes in
            bytes.withMemoryRebound(to: CChar.self) { text in
                nw_run(state, text.baseAddress, text.count, "=" + name)
            }
        }
        switch status {
        case .OK: return
        case .syntax: throw LuaError.syntax(message)
        case .script: throw LuaError.script(message)
        case .memory: throw LuaError.outOfMemory
        }
    }

    private var message: String {
        var length = 0
        let text = UnsafeRawBufferPointer(start: nw_message(state, &length), count: length)
        return String(decoding: text, as: UTF8.self)
    }
}
