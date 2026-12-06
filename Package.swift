// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CopyShot",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "CopyShot", targets: ["CopyShot"])
    ],
    targets: [
        .target(name: "CopyShotCore"),
        .executableTarget(name: "CopyShot", dependencies: ["CopyShotCore"]),
        .testTarget(name: "CopyShotCoreTests", dependencies: ["CopyShotCore"]),
        .testTarget(name: "CopyShotTests", dependencies: ["CopyShot", "CopyShotCore"]),
    ]
)
