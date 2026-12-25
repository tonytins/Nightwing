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
