// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Owl",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Owl", targets: ["Owl"]),
        .executable(name: "owlscan", targets: ["OwlCLI"]),
        .library(name: "OwlCore", targets: ["OwlCore"]),
    ],
    targets: [
        .target(name: "OwlCore"),
        .executableTarget(name: "Owl", dependencies: ["OwlCore"]),
        .executableTarget(name: "OwlCLI", dependencies: ["OwlCore"]),
        .testTarget(name: "OwlCoreTests", dependencies: ["OwlCore"]),
    ]
)
