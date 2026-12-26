// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HoldQuit",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.1"),
    ],
    targets: [
        .target(name: "HoldQuitCore"),
        .executableTarget(name: "HoldQuit", dependencies: [
            "HoldQuitCore",
            .product(name: "Sparkle", package: "Sparkle"),
        ]),
        .testTarget(name: "HoldQuitCoreTests", dependencies: ["HoldQuitCore"]),
    ]
)
