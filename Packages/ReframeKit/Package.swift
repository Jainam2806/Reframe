// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "ReframeKit",
    defaultLocalization: "en",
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

// ReframeCore is plain Swift, so its tests run on Windows and Linux.
// Modules that wrap Apple frameworks only exist when the host is a Mac (see docs/adr/0002).
#if canImport(Darwin)
    package.products += [
        .library(name: "CaptureKit", targets: ["CaptureKit"]),
        .library(name: "CameraFeature", targets: ["CameraFeature"]),
    ]
    package.targets += [
        .target(name: "CaptureKit", dependencies: ["ReframeCore"]),
        .target(name: "CameraFeature", dependencies: ["ReframeCore"]),
        .testTarget(name: "CameraFeatureTests", dependencies: ["CameraFeature"]),
    ]
#endif
