// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "HKBusTracker",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "HKBusCore",
            targets: ["HKBusCore"]
        ),
        .executable(
            name: "HKBusTrackerApp",
            targets: ["HKBusTrackerApp"]
        )
    ],
    targets: [
        .target(
            name: "HKBusCore",
            path: "Sources/HKBusCore",
            resources: [
                .process("Resources")
            ]
        ),
        .executableTarget(
            name: "HKBusTrackerApp",
            dependencies: ["HKBusCore"],
            path: "HKBusTracker/App"
        ),
        .testTarget(
            name: "HKBusCoreTests",
            dependencies: ["HKBusCore"],
            path: "Tests/HKBusCoreTests"
        )
    ]
)
