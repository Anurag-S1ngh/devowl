// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DevOwl",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "DevOwl", targets: ["DevOwl"]),
        .executable(name: "devowl-scan", targets: ["DevOwlCLI"]),
        .library(name: "DevOwlCore", targets: ["DevOwlCore"]),
    ],
    targets: [
        .target(name: "DevOwlCore"),
        .executableTarget(name: "DevOwl", dependencies: ["DevOwlCore"]),
        .executableTarget(name: "DevOwlCLI", dependencies: ["DevOwlCore"]),
        .testTarget(name: "DevOwlCoreTests", dependencies: ["DevOwlCore"]),
    ]
)
