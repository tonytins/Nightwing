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
    targets: [
        // Lua itself, vendored unmodified in lua/ by scripts/update-lua.sh.
        .target(
            name: "CLua",
            cSettings: [
                // Lua's ISO C fallback for temporary files is tmpnam, which Linux's linker warns about.
                .define("LUA_USE_POSIX", .when(platforms: [.macOS, .linux])),
                // How deep calls through C may go. Lua's own 200 overflows the 512 KB stack that
                // Swift's concurrency threads have on macOS.
                .define("LUAI_MAXCCALLS", to: "50"),
            ]
        ),
        // The C layer that keeps Lua's errors from jumping over Swift code.
        .target(name: "CNightwing", dependencies: ["CLua"]),
        .target(name: "Nightwing", dependencies: ["CNightwing"]),
        .testTarget(name: "NightwingTests", dependencies: ["Nightwing", "CLua"]),
    ]
)
