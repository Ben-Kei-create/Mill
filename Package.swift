// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MillCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "MillCore", targets: ["MillCore"])],
    targets: [
        .target(name: "MillCore", path: "MillCore"),
        .testTarget(name: "MillCoreTests", dependencies: ["MillCore"], path: "Tests/MillCoreTests")
    ]
)
