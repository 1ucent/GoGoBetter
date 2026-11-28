// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "GogoKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v13)
    ],
    products: [
        .library(name: "GogoKit", targets: ["GogoKit"])
    ],
    targets: [
        .target(name: "GogoKit"),
        .testTarget(name: "GogoKitTests", dependencies: ["GogoKit"])
    ]
)
