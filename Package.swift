// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CommandTab",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "CommandTab"),
        .testTarget(name: "CommandTabTests", dependencies: ["CommandTab"]),
    ],
    swiftLanguageModes: [.v5]
)
