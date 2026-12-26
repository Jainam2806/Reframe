// swift-tools-version: 6.2

import PackageDescription

// ReframeCore is plain Swift and builds anywhere, so its tests run on Windows and Linux.
// Modules that wrap Apple frameworks are added only when the host is a Mac (see docs/adr/0002).
let package = Package(
    name: "ReframeKit",
    platforms: [.iOS("27.0")],
    products: [
        .library(name: "ReframeCore", targets: ["ReframeCore"])
    ],
    targets: [
        .target(name: "ReframeCore"),
        .testTarget(name: "ReframeCoreTests", dependencies: ["ReframeCore"]),
    ],
    swiftLanguageModes: [.v6]
)
