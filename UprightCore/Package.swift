// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UprightCore",
    // String(localized:) needs iOS 15 / macOS 12. The app targets iOS 26.
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "UprightCore", targets: ["UprightCore"])
    ],
    targets: [
        .target(name: "UprightCore"),
        .testTarget(name: "UprightCoreTests", dependencies: ["UprightCore"])
    ]
)
