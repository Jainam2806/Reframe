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
// The screens do too, but the models behind them are plain Swift and get tested everywhere.
#if canImport(Darwin)
    package.products += [
        .library(name: "CaptureKit", targets: ["CaptureKit"]),
        .library(name: "CameraFeature", targets: ["CameraFeature"]),
        .library(name: "MotionKit", targets: ["MotionKit"]),
        .library(name: "PhotoLibrary", targets: ["PhotoLibrary"]),
        .library(name: "PhotoTips", targets: ["PhotoTips"]),
        .library(name: "RenderKit", targets: ["RenderKit"]),
        .library(name: "SceneAnalysis", targets: ["SceneAnalysis"]),
    ]
    package.targets += [
        .target(name: "CaptureKit", dependencies: ["ReframeCore"]),
        .target(name: "CameraFeature", dependencies: ["ReframeCore"]),
        .target(name: "MotionKit", dependencies: ["ReframeCore"]),
        .target(name: "PhotoLibrary", dependencies: ["ReframeCore"]),
        .target(name: "PhotoTips", dependencies: ["ReframeCore", "CaptureKit", "SceneAnalysis"]),
        .target(name: "RenderKit", dependencies: ["ReframeCore", "CaptureKit"]),
        .testTarget(name: "RenderKitTests", dependencies: ["RenderKit", "SceneAnalysis"]),
        .target(name: "SceneAnalysis", dependencies: ["ReframeCore", "CaptureKit"]),
        .testTarget(name: "CameraFeatureTests", dependencies: ["CameraFeature"]),
    ]
#else
    package.targets += [
        .target(
            name: "CameraFeature",
            dependencies: ["ReframeCore"],
            exclude: [
                "CameraScreen.swift", "Controls", "Look", "MessageView.swift", "Overlays", "Settings",
                "SimulatedScene.swift", "Welcome",
            ]
        ),
        .testTarget(name: "CameraFeatureTests", dependencies: ["CameraFeature"]),
    ]
#endif

// Swift says "warning" about things that turn into crashes or errors later.
for target in package.targets {
    target.swiftSettings = [.treatAllWarnings(as: .error)]
}
