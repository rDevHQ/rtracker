// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "rTracker",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "TrackerCore", targets: ["TrackerCore"]),
        .executable(name: "rTracker", targets: ["rTracker"])
    ],
    targets: [
        .target(
            name: "TrackerCore",
            path: "Sources/TrackerCore"
        ),
        .executableTarget(
            name: "rTracker",
            dependencies: ["TrackerCore"],
            path: "Sources/rTracker"
        ),
        .testTarget(
            name: "TrackerCoreTests",
            dependencies: ["TrackerCore"],
            path: "Tests/TrackerCoreTests"
        )
    ]
)
