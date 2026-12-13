// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "HammerBrawlCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "HammerBrawlCore", targets: ["HammerBrawlCore"]),
    ],
    targets: [
        .target(
            name: "HammerBrawlCore",
            path: "HammerBrawl/Core"
        ),
        .testTarget(
            name: "HammerBrawlCoreTests",
            dependencies: ["HammerBrawlCore"],
            path: "Tests/HammerBrawlCoreTests"
        ),
    ]
)
