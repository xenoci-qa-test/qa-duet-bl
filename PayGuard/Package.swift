// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "PayGuard",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "PayGuardCore", targets: ["PayGuardCore"]),
        .library(name: "PayGuardUI", targets: ["PayGuardUI"])
    ],
    targets: [
        .target(name: "PayGuardCore"),
        .target(name: "PayGuardUI", dependencies: ["PayGuardCore"]),
        .testTarget(name: "PayGuardTests", dependencies: ["PayGuardCore", "PayGuardUI"])
    ]
)
