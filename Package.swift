// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Nightbar",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.0")
    ],
    targets: [
        .target(name: "NightbarCore", dependencies: [.product(name: "Sparkle", package: "Sparkle")]),
        .executableTarget(name: "Nightbar", dependencies: ["NightbarCore"]),
        .testTarget(name: "NightbarCoreTests", dependencies: ["NightbarCore"]),
    ],
    swiftLanguageModes: [.v6]
)
