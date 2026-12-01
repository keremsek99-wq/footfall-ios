// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UprightCore",
    products: [
        .library(name: "UprightCore", targets: ["UprightCore"])
    ],
    targets: [
        .target(name: "UprightCore"),
        .testTarget(name: "UprightCoreTests", dependencies: ["UprightCore"])
    ]
)
