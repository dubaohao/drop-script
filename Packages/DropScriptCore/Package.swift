// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DropScriptCore",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .library(name: "DropScriptCore", targets: ["DropScriptCore"])
    ],
    targets: [
        .target(name: "DropScriptCore"),
        .testTarget(name: "DropScriptCoreTests", dependencies: ["DropScriptCore"])
    ]
)
