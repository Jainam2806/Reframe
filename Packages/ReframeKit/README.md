# ReframeKit

All of Reframe's real code, split into small modules. The app target only wires them together.

| Module | What it holds | May import |
| --- | --- | --- |
| `ReframeCore` | Rules, state and value types | Swift only, no Apple UI or media frameworks |
| `CaptureKit` | The real camera and its live picture | `ReframeCore`, AVFoundation |
| `MotionKit` | Which way the phone is held | `ReframeCore`, Core Motion |
| `PhotoLibrary` | Adding shots to the photo library, and keeping them safe until then | `ReframeCore`, Photos |
| `SceneAnalysis` | Finding people and things in the picture | `ReframeCore`, `CaptureKit`, Vision |
| `CameraFeature` | The camera screen, its model, and a stand-in camera for the simulator | `ReframeCore`, SwiftUI |

Test the core on Windows or Linux:

```sh
swift test --package-path Packages/ReframeKit
```

On a Mac the package also holds iPhone-only modules, so test it there through the `Reframe` scheme and a simulator.
