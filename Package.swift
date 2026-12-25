// swift-tools-version: 6.3

import PackageDescription

let package = Package(
    name: "Nightwing",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "Nightwing", targets: ["Nightwing"]),
        // All of Lua's C API, without Nightwing's protection.
        .library(name: "CLua", targets: ["CLua"]),
    ],
    dependencies: [
        // Builds the documentation, and is no part of the library.
        .package(url: "https://github.com/swiftlang/swift-docc-plugin", from: "1.5.0"),
    ],
    targets: [
        // Lua itself, vendored unmodified in lua/ by scripts/update-lua.sh.
        .target(
            name: "CLua",
            // Part of a function in lvm.c, which includes it. Building the documentation reads every
            // header listed, and can't make sense of this one alone.
            exclude: ["lua/ljumptab.h"],
            cSettings: [
                // Lua's ISO C fallback for temporary files is tmpnam, which Linux's linker warns about.
                .define("LUA_USE_POSIX", .when(platforms: [.macOS, .linux])),
                // How deep calls through C may go. Lua's own 200 overflows the 512 KB stack that
                // Swift's concurrency threads have on macOS.
                .define("LUAI_MAXCCALLS", to: "50"),
            ],
            linkerSettings: [
                .linkedLibrary("m", .when(platforms: [.linux])),
            ]
        ),
        // The C layer that keeps Lua's errors from jumping over Swift code.
        .target(name: "CNightwing", dependencies: ["CLua"]),
        .target(name: "Nightwing", dependencies: ["CNightwing"]),
        .testTarget(name: "NightwingTests", dependencies: ["Nightwing", "CLua"]),
    ]
)
