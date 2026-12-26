// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HoldQuit",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "HoldQuitCore"),
        .executableTarget(name: "HoldQuit", dependencies: ["HoldQuitCore"]),
        .testTarget(name: "HoldQuitCoreTests", dependencies: ["HoldQuitCore"]),
    ]
)
