/// Why a script didn't run, or didn't finish. The messages are Lua's, and start with the script's
/// name and the line.
public enum LuaError: Error, Hashable, Sendable {
    /// It isn't Lua.
    case syntax(String)
    /// It failed while running. The traceback has a line for each call that led there.
    case script(String, traceback: String)
    /// It did more work than ``Lua/Limits/steps`` allows, and was stopped.
    case tooManySteps(String)
    /// It needed more than ``Lua/Limits/memory``, or the system had no more.
    case outOfMemory
    /// A limit has to be above zero.
    case badLimits(Lua.Limits)
}

extension LuaError: CustomStringConvertible {
    public var description: String {
        switch self {
        case .syntax(let message), .script(let message, _), .tooManySteps(let message): message
        case .outOfMemory: "not enough memory"
        case .badLimits(let limits): "limits have to be above zero: \(limits.steps) steps, \(limits.memory) bytes"
        }
    }
}
