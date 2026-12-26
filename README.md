# Reframe

A free iPhone camera that shows you how to frame the shot before you take it. Everything runs on the phone, and nothing is sent anywhere.

**Status:** early foundations. The camera guidance arrives in v0.1.

## How it is built

- Swift and SwiftUI, for iOS 27
- One Swift package, `Packages/ReframeKit`, holds the real code. The app target only starts it.
- GitHub Actions compiles and tests every change, so no Mac is needed

| Path | What is there |
| --- | --- |
| `App/` | App entry point, icon and privacy manifest |
| `AppUITests/` | Tests that open the app on a simulator |
| `Packages/ReframeKit/` | All features and logic |
| `docs/adr/` | Why the big decisions were made |
| `project.yml` | Describes the Xcode project, which XcodeGen creates |

See [CONTRIBUTING.md](CONTRIBUTING.md) for how changes are made.
