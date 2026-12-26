# 2. Layered modules in one Swift package

Date: 2026-12-26. Status: accepted.

## Context

The app will grow from a camera preview to guidance, tracking, looks and learned models. Logic tied to camera frameworks can only be tested on a Mac or a phone, which is slow here.

## Decision

Keep the app target tiny and put everything else in `Packages/ReframeKit`, split into modules whose dependencies only point inward:

1. **App**: the entry point. It creates real services and hands them to features.
2. **Features**, such as `CameraFeature`: SwiftUI views with one observable model each.
3. **Adapters**, such as `CaptureKit`: thin wrappers around one Apple framework each.
4. **Core**, `ReframeCore`: rules, state and protocols in plain Swift.

`Package.swift` adds the Apple-only modules only when the host is a Mac, so `swift test` runs the core on Windows and Linux. The models behind the screens are plain Swift as well: away from a Mac, `CameraFeature` is built without its views, and its tests run too.

A module is created when it has code to hold. The planned ones are `SceneAnalysis`, `GuidanceOverlay`, `PhotoLibrary`, `RenderKit`, `LookEditor`, `ShareFeature`, `Settings` and `OnDeviceLLM`.

## Consequences

- The compiler rejects a core that reaches for camera or UI code.
- Features are tested with fakes, and the simulator can run the whole app without a camera.
- Each new module needs a few lines in `Package.swift`.
