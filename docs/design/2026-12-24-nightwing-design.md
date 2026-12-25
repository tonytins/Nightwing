# Nightwing design

Status: approved by Tony Bark on 2026-12-24. All four phases are built. The [documentation](../../Sources/Nightwing/Nightwing.docc) says how it works now; this is why.

Nightwing runs Lua inside Swift programs. A program gives a script some functions, keeps the script loaded, and calls it when something happens. A script that fails, loops forever, or uses too much memory gives a Swift error, and the program goes on.

## Why

CityLimits' roadmap has scripting waiting for a library and a language that suit it. Its mods are XML today, which can change the rules but can't react to a city. The first use is a mod that lives beside a city, hears what happens, and answers with the commands the developer console has, cheats included.

Nightwing knows nothing about cities, so other programs can use it too.

## Goals

- Scripts that stay loaded, with their own memory between calls.
- Swift functions that Lua can call, with arguments checked and converted.
- Limits on work and memory. A script's mistake never crashes or freezes the program.
- No files, system access, or native code for scripts, unless the program gives them some.
- Lua vendored as source, so there's nothing to install. Linux and macOS 15 or later.

## Not goals

- Exact repeats of a run on two machines. Scripts run in one place (see [CityLimits](#citylimits)).
- Coroutines, a debugger, binary modules, `require`, or Swift classes shown as Lua objects.
- Reading compiled Lua, which can crash the interpreter when it's malformed.
- A copy of Lua's C API in Swift, or a generator to make one.

## Approaches

### Where a script runs

| | Beside the program's state (chosen) | Inside the simulation |
|---|---|---|
| Runs | Once, in the session or on the region's host | In every player's copy of the city |
| Changes a city | Through commands, which are logged and sent out | Directly, in the middle of a step |
| Costs | Can only do what a command exists for | Players run the host's code, and any difference between machines makes copies drift |

Tony Bark chose beside the city.

### What the library looks like

- **A small Swift API over a guarded C layer (recommended).** Less of Lua shows, and what does is safe to call from Swift.
- **A one-to-one copy, as raylib-swift is.** Many everyday calls are C macros that Swift can't import. Lua also raises errors with `longjmp`, which mustn't jump over Swift code, so most of the copy would be unsafe to call.
- **An existing Swift wrapper.** Less to write, but its safety and Lua updates would be someone else's. None were evaluated in depth.

## The API

```swift
import Nightwing

let lua = try Lua(limits: .init(steps: 1_000_000, memory: 8 << 20))
lua.onPrint = { line in console.say(line) }

try lua.register("city.funds") { city.treasury.funds }
try lua.register("city.set_funds") { (amount: Int) in
    try orders.queue(.setFunds(amount))
}

try lua.set("memory", to: saved)
try lua.run(source, name: "relief-fund")
if try lua.hasFunction("on_disaster") {
    try lua.call("on_disaster", "Fire")
}

let memory = try lua.value(of: "memory")
```

```lua
memory = memory or { bailouts = 0 }

function on_disaster(name)
  if name == "Fire" and city.funds() < 1000 then
    city.set_funds(5000)
    memory.bailouts = memory.bailouts + 1
  end
end
```

- **`Lua`** is one separate script world. A program makes one for each mod, so mods can't touch each other. It isn't `Sendable`: it belongs to whichever actor made it.
- **`register`** takes a Swift closure. A dotted name puts it in a table. Wrong arguments give the script an error naming the function and the argument. An error the closure throws becomes a Lua error, which a script can catch with `pcall`. Arguments left over are ignored, and one left out is `nil`, which an optional takes.
- **`call`** returns the first value the function does. **`value(of:)`** and **`set`** copy values out and in, by the same dotted names, and pass by any metatables a script made.
- **`LuaValue`** is `nil`, a Boolean, an integer, a number, a string, or a table of those. It's a copy, and it's `Codable`, so a program can save it. Functions, tables that contain themselves, keys that aren't strings or integers, tables more than 50 deep, and copies bigger than the memory limit are refused with an error saying where they are. Each value is saved under the name of its type, such as `{"integer": 5}`, so whole numbers come back as they were. A test holds the format still.
- **`LuaError`** says what went wrong: a syntax error, a script error, too many steps, out of memory, a function that isn't there, or a name or value that can't be used. Script errors carry the mod's name, the line, and a traceback.
- **Strings** are bytes in Lua. Text that isn't valid UTF-8 is refused, never quietly repaired.
- **Raw access** is a separate `CLua` product, for whoever needs all of Lua. Nightwing's promises don't cover calls made through it.

## Staying safe

**Errors.** Every Lua call that can raise an error runs inside a protected call in C. A Swift function called from Lua returns its error to C, which raises it only after the Swift code has finished. No error ever jumps over Swift code.

**Limits.** Each call from Swift gets a fresh step limit, and calls nested inside it share it. Memory is counted for the whole `Lua`. After a limit is hit the `Lua` still works, but the script's own tables may be half changed, so the program decides whether to go on with it.

**What scripts get.** The base, `table`, `string`, `math`, and `utf8` libraries, with these changes:

| Change | Why |
|---|---|
| `io`, `os`, `package`, `debug`, `dofile`, `loadfile` left out | They reach files, the system, or Lua's insides |
| `print` goes to the program | A library shouldn't write to standard output |
| `load` takes text only, and `string.dump` is left out | Malformed compiled code can crash Lua |
| `coroutine`, `xpcall`, and `collectgarbage` left out | `xpcall`'s handler isn't counted by the step limit. The others aren't needed yet |
| `warn` left out | It writes to standard error |
| `setmetatable` refuses `__gc` | Its functions aren't counted either |
| `table.concat`, `insert`, `remove`, `sort`, and `unpack` refuse tables with `__len` | A made-up length can keep a loop in C going almost forever |
| Table and text functions, and searches, count toward the limit by the size of what they work on | They run in C, where a bad pattern can take hours |

The step limit counts work: Lua's instructions, and the memory, text, and tables that C code goes through. Some single instructions can be slow too, such as comparing two huge strings, so a run also has a limit on processor time: a microsecond for each step it's allowed, and at least a quarter of a second. A run of a million steps is usually some milliseconds, and about a second at the most. The program's own Swift functions aren't counted.

Calls through C can go 50 deep, where Lua allows 200. Swift's concurrency threads have a 512 KB stack on macOS, and 200 overflows it, which is a crash. It limits functions called back from C, such as `gsub`'s and `pcall`'s, and how deeply a script's code can be nested, including `..` in one expression. Lua functions calling each other aren't affected. The program and its scripts can call each other 10 deep, as each time through Swift takes more of the stack.

### What was tried

A throwaway C program ran Lua 5.5.1 on an Apple silicon Mac on 2026-12-24. With plain limits, five of thirteen hostile scripts ran until they were killed: `xpcall`, `__gc`, a pattern, `table.move`, and `table.insert`. With the changes above, all of them stopped, the slowest in 182 ms, as did three more written against the changes, and an ordinary script still gave the right answer.

A trial against `citylimits-core` on 2026-12-24 ran a script beside a city for three years. It read the city, used the `funds` cheat, and was told of refusals, and a second city given the same commands, with no Lua, matched in money, rating, and taxes. That was a scratch program, and isn't part of CityLimits.

Not tried yet: real mods. The list covers the ways found so far, and isn't a proof that no others exist.

Phase 2 turned up more, all now tests:

- Work on huge strings, `%b()` patterns, long plain searches, and running at the edge of the memory limit got around the step count. Comparing 3 MB strings held a run for 40 seconds, and is now stopped within about one.
- Endless recursion through C crashed on a small stack. The deepest calls now fit in 352 KB in a debug build on an Apple silicon Mac.

Counting pattern steps works by compiling Lua's `lstrlib.c`, unmodified, with one of its macros redefined. A Lua update could break that without a compiler error, so a test has to run a bad pattern and see it stopped.

## The package

- `CLua`: Lua 5.5.1, unmodified, in a folder of its own, without `lua.c` and `luac.c`.
- `CNightwing`: the protected calls, limits, and library changes above.
- `Nightwing`: the Swift API.
- `Example`: the town that the tutorials make, with two mods.
- `LUA_VERSION` and `scripts/update-lua.sh`: fetch a release, check it against a SHA-256, and replace the folder. Lua releases rarely, so it's run by hand.

Updates within 5.5 are routine. A move to 5.6 could break mods, so it's a release of its own.

Lua is under the MIT license, and its notice ships with the source. The only package dependency is swift-docc-plugin, which builds the documentation and is no part of the library.

## CityLimits

This is work for CityLimits' own roadmap. It's here to show Nightwing is enough for it.

- Scripts run in the session, or on the region's host. Joining players and replays only see commands.
- Events arrive in the middle of a step, so commands from scripts wait until the step ends, then go through `perform`. A script hears a refusal later, not as the function's result.
- A mod that fails is reported by name. Whether it's then switched off is a CityLimits decision.
- `run` is a console command rather than a `CityCommand`, so scripts don't get it.
- In a region each cheat is announced in the chat, so a busy script would fill it.

Still to decide there: whether a mod that cheats needs `testingcheats true`, which events scripts hear, and where a mod's memory goes in a save.

## Phases

1. **Scaffolding:** the targets, vendored Lua, the update script, and a test that runs one line of Lua.
2. **Running scripts:** protected calls, errors, limits, and the library changes, with every hostile script above as a test.
3. **Swift and Lua together:** `register`, `call`, `LuaValue`, and saving and loading it.
4. **Example and docs:** the example program, the README, CI on Linux and macOS, and a trial against CityLimits' core.

## Calls made without asking

- **Lua 5.5.1**, over 5.4: it's the newest, and there are no old mods to keep working.
- **Swift tools 6.3.** The package says 6.4 now, but CityLimits' CI builds with Swift 6.3, which would refuse it.
- **MIT license**, the same as Lua's.
- **Windows isn't promised**, as nothing has been tried there.
