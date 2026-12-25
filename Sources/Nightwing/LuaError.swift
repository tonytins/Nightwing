/// Why a script didn't run, or didn't finish.
enum LuaError: Error, Equatable {
    /// It isn't Lua, as the message explains.
    case syntax(String)
    /// It failed while running, as the message explains.
    case script(String)
    case outOfMemory
}
