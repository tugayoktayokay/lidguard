// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LidGuard",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "LidGuardCore", targets: ["LidGuardCore"]),
        .executable(name: "LidGuard", targets: ["LidGuardApp"])
    ],
    targets: [
        .target(
            name: "LidGuardCore",
            path: "Sources/LidGuardCore"
        ),
        .executableTarget(
            name: "LidGuardApp",
            dependencies: ["LidGuardCore"],
            path: "Sources/LidGuardApp"
        ),
        .testTarget(
            name: "LidGuardCoreTests",
            dependencies: ["LidGuardCore"],
            path: "Tests/LidGuardCoreTests"
        )
    ]
)
