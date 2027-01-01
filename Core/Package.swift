// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "PrismCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "PrismCore", targets: ["PrismCore"])],
    targets: [
        .target(name: "PrismCore", resources: [.process("Resources")]),
        .testTarget(name: "PrismCoreTests", dependencies: ["PrismCore"], resources: [.copy("Fixtures")]),
    ]
)
