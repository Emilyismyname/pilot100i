// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PerformanceCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "PerformanceCore", targets: ["PerformanceCore"])],
    targets: [
        .target(name: "PerformanceCore", path: "Sources", resources: [.copy("Resources/pa28-181-vb2960r1.json"), .copy("Resources/ou-fleet.json"), .copy("Resources/ou-policy.json")]),
        .testTarget(name: "PerformanceCoreTests", dependencies: ["PerformanceCore"], path: "Tests"),
    ]
)
