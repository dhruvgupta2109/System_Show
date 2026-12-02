// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PokeShow",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "PokeShow", targets: ["PokeShow"])],
    targets: [
        .target(name: "PokeShowCore"),
        .executableTarget(name: "PokeShow", dependencies: ["PokeShowCore"],
                          resources: [.process("Resources")]),
        .testTarget(name: "PokeShowCoreTests", dependencies: ["PokeShowCore"])
    ],
    swiftLanguageModes: [.v5]
)
