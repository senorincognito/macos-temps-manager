// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "TempMonitor",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "SMC",
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        .executableTarget(
            name: "TempMonitor",
            dependencies: ["SMC"]
        ),
    ]
)
