# 1. Native Swift, built without a Mac

Date: 2026-12-26. Status: accepted.

## Context

Reframe needs low-level camera control, on-device vision and live rendering on iOS 27. There is no Mac for development, and iOS apps only compile on macOS.

## Decision

Write the app in Swift and SwiftUI. GitHub Actions compiles it on a hosted Mac and produces an unsigned `.ipa`. A Windows tool signs it with a free Apple ID and installs it. XcodeGen creates the Xcode project from `project.yml`, so nobody edits a project file by hand.

## Consequences

- Full access to AVFoundation, Vision, Core Image and Apple's on-device models, with no bridge in between.
- No breakpoints on the phone. Unit tests, simulator runs in CI and exportable logs have to do that job. While the measurements are on, the app also writes down what the guidance saw, as boxes and numbers. `GuidanceDiary.replay` plays that to the rules on any computer.
- Installs expire after 7 days and must be signed again. The App Store and TestFlight need the paid program.
- React Native and Flutter were rejected because most of this app would still be native code behind a bridge.
