# ReframeKit

All of Reframe's real code, split into small modules. The app target only wires them together.

| Module | What it holds | May import |
| --- | --- | --- |
| `ReframeCore` | Rules, state and value types | Swift only, no Apple UI or media frameworks |

Test the core on any computer with Swift installed:

```sh
swift test --package-path Packages/ReframeKit
```
