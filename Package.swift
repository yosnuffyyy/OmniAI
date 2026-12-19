// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OmniAI",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "OmniCore", targets: ["OmniCore"])],
    targets: [
        .target(name: "OmniCore", path: "Core"),
        .testTarget(name: "OmniCoreTests", dependencies: ["OmniCore"], path: "Tests")
    ]
)
