/// What went wrong with a script, or with a value. A script's messages start with its name and the line.
public enum LuaError: Error, Hashable, Sendable {
    /// It isn't Lua.
    case syntax(String)
    /// It failed while running. The traceback has a line for each call that led there.
    case script(String, traceback: String)
    /// It did more work than ``Lua/Limits/steps`` allows, and was stopped.
    case tooManySteps(String)
    /// It needed more than ``Lua/Limits/memory``, or the system had no more.
    case outOfMemory
    /// A script has no function by this name.
    case noFunction(String)
    /// A value can't be copied, or isn't of the type that was asked for.
    case badValue(String)
    /// A name can't be used, because a part of it is empty, or is something other than a table.
    case badName(String)
    /// A limit has to be above zero.
    case badLimits(Lua.Limits)
}

extension LuaError: CustomStringConvertible {
    public var description: String {
        switch self {
        case .syntax(let message), .script(let message, _), .tooManySteps(let message),
            .badValue(let message), .badName(let message):
            message
        case .noFunction(let name): "there's no function '\(name)'"
        case .outOfMemory: "not enough memory"
        case .badLimits(let limits): "limits have to be above zero: \(limits.steps) steps, \(limits.memory) bytes"
        }
    }
}
