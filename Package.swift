// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "tidy",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "TidyCore"),
        .executableTarget(name: "tidy", dependencies: ["TidyCore"]),
        .executableTarget(name: "TidySettings", dependencies: ["TidyCore"]),
        .testTarget(name: "TidyCoreTests", dependencies: ["TidyCore"]),
    ]
)
