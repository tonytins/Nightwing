# Nightwing

[Lua](https://www.lua.org) scripts for Swift programs, such as mods for a game. Lua is the moon, and a swift is a bird.

You give a script some Swift functions, call the script's own when something happens, and save what it remembers. A
script that fails, never ends, or takes too much memory gives you a Swift error, and your program goes on.

```swift
import Nightwing

var funds = 600

let lua = try Lua()
lua.onPrint = { print($0) }
try lua.register("town.funds") { funds }
try lua.register("town.set_funds") { (amount: Int) in funds = amount }

try lua.run("""
    function on_disaster(name)
      if town.funds() < 1000 then
        town.set_funds(5000)
        print("A grant, for the " .. name .. ".")
      end
    end
    """, name: "relief-fund")

try lua.call("on_disaster", "Fire")
```

- **Checked arguments.** The closure's types say what a script may pass. A wrong one is an error in the script, with a
  message its author can use.
- **Limits.** Each call has a limit on its work, and each `Lua` on its memory.
- **Nothing it isn't given.** Scripts have no files, no system, and no compiled code.
- **Memory that lasts.** Copy a script's values out as a `Codable` value, and set them again next time.
- **Nothing to install.** Lua 5.5 is vendored as source, unmodified, and built by SwiftPM. Its version is in
  [`LUA_VERSION`](LUA_VERSION).

Nightwing is new, and its API may still change.

## Using it

You need Swift 6.3 or later, on macOS 15 or later, or on Linux. Windows hasn't been tried.

```swift
// Package.swift
dependencies: [
    .package(url: "https://github.com/tonytins/Nightwing", branch: "main"),
],
targets: [
    .executableTarget(
        name: "Town",
        dependencies: [.product(name: "Nightwing", package: "Nightwing")]
    ),
]
```

## Documentation

- [Getting started](Sources/Nightwing/Nightwing.docc/Articles/Getting-Started.md)
- [Giving scripts functions](Sources/Nightwing/Nightwing.docc/Articles/Giving-Scripts-Functions.md)
- [Keeping a script's memory](Sources/Nightwing/Nightwing.docc/Articles/Keeping-a-Scripts-Memory.md)
- [When a script fails](Sources/Nightwing/Nightwing.docc/Articles/When-a-Script-Fails.md)
- [What scripts can use](Sources/Nightwing/Nightwing.docc/Articles/What-Scripts-Can-Use.md), for whoever writes them

They read best built, with the tutorials, the code samples, and every type. This serves them at
`http://localhost:8000/documentation/nightwing`:

```sh
swift package --disable-sandbox preview-documentation --target Nightwing
```

The tutorials make a small town with two mods. It's finished in [`Example`](Example):

```sh
cd Example
swift run
```

## How safe is it?

The limits are for mistakes, and for keeping a script to what it's given. They've been tested against scripts written to
get around them, and that isn't proof there's no way. Lua runs inside your program, so don't rely on Nightwing alone to
hold back code from people who mean harm.

The package also has a `CLua` product, which is all of Lua's C API for whoever needs it. Nothing here protects calls made
through that.

## Working on it

```sh
swift build                 # the library, and the documentation's snippets
swift test
scripts/check-docs.sh       # runs the snippets, builds every step of the tutorials, and runs the example
swift package generate-documentation --target Nightwing --warnings-as-errors
```

[AGENTS.md](AGENTS.md) has the project's layout and rules, for people as much as agents, and
[the design](docs/design/2026-12-24-nightwing-design.md) has the reasons.

`scripts/update-lua.sh <version> <sha256>` vendors a release of Lua, with the checksum listed on
[lua.org](https://www.lua.org/ftp/). Run the tests after: some of the limits depend on how Lua is written inside, and they
notice when that changes.

## License

[MIT](LICENSE). Lua is also under the MIT license, copyright Lua.org, PUC-Rio, with its notice in
[`lua.h`](Sources/CLua/lua/lua.h).
