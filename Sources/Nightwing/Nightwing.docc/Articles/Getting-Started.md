# Getting Started

Add Nightwing to a package, and run a script that answers what happens.

## Overview

You need Swift 6.3 or later, on macOS 15 or later, or on Linux.

### Add the package

Add Nightwing to your dependencies, and its product to your target, in `Package.swift`:

```swift
// swift-tools-version: 6.3
import PackageDescription

let package = Package(
    name: "Town",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(url: "https://github.com/tonytins/Nightwing", branch: "main"),
    ],
    targets: [
        .executableTarget(
            name: "Town",
            dependencies: [.product(name: "Nightwing", package: "Nightwing")]
        ),
    ]
)
```

### Run a script

This is a whole program. It gives a script two functions, runs it, and tells it about a fire:

@Snippet(path: "GettingStarted", slice: "whole")

It prints `A grant, for the Fire.` and then `5000`.

- ``Lua/register(_:_:)-(_,(Argument)->Result)`` gives the script a function. A name with a dot goes in a table, so
  `town.funds` is `funds` in `town`.
- ``Lua/run(_:name:)`` runs the script, which only sets up `on_disaster`. The script stays loaded.
- ``Lua/call(_:_:)`` calls what it set up, as often as you like.

### Where to go next

- <doc:Giving-Scripts-Functions> has the types you can use, and how to refuse a script.
- <doc:Keeping-a-Scripts-Memory> saves what a script knows.
- <doc:When-a-Script-Fails> has the errors, and what to do about each.
