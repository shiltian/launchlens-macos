// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "LaunchLens",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .executable(name: "LaunchLens", targets: ["LaunchLens"]),
        .executable(name: "LaunchLensHelper", targets: ["LaunchLensHelper"]),
    ],
    targets: [
        .executableTarget(
            name: "LaunchLens",
            path: "LaunchLens"
        ),
        .executableTarget(
            name: "LaunchLensHelper",
            path: "LaunchLensHelper"
        ),
        .testTarget(
            name: "LaunchLensTests",
            dependencies: ["LaunchLens"],
            path: "LaunchLensTests"
        ),
    ]
)
