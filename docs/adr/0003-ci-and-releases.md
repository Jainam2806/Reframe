# 3. CI on the Xcode 27 runner, releases from tags

Date: 2026-12-26. Status: accepted.

## Context

The build plan named the `macos-26` runner and release-please. Two facts got in the way:

- `macos-26` ships Xcode 26 only. The app targets iOS 27, which needs Xcode 27. GitHub provides that on the `xcode-27` runner, also free for public repositories.
- release-please opens its release pull request with the built-in workflow token. GitHub does not start other workflows for pull requests made that way, so the required checks would never run and the pull request could never merge. The way around it is a stored personal access token.

## Decision

- Build and test on `xcode-27` with Xcode 27.2 selected by path.
- Three checks gate every pull request: format and lint, core tests with 80% coverage, and one job on a Mac that builds the `.ipa` for a real iPhone and runs the tests on a simulated one. They were two jobs at first. GitHub drops a job when no Mac is free for 15 minutes, which [others see too](https://github.com/orgs/community/discussions/215053) on this runner, and two jobs met that twice as often.
- Start the simulator before the app is built. One that has just started is busy with itself for minutes, and then a different screen test failed each time because an app could not be opened or closed.
- Do not test the same files twice. After a merge, main runs the iPhone job only when its files differ from what passed in the pull request, or when nobody can tell. Before, that second run often took the only free Mac from the next pull request. The `.ipa` from the pull request is then copied to the run on main, so the newest one there can always be installed.
- Run the tests on the release build. The debug build is never the one on a phone.
- Start a job again when it never got a Mac, with twenty tries in all (`no-mac.yml`). Five were not enough on a busy evening. A test that began is never repeated, so a real failure still needs somebody to look.
- Release by hand: a normal pull request raises `MARKETING_VERSION`, then a tag such as `v0.1.0` builds the `.ipa` and publishes it with generated notes.
- Pin actions to commits and downloaded tools to checksums. Dependabot proposes updates to the actions.

## Consequences

- No long-lived token is stored in a public repository.
- Someone has to raise the version, and the release workflow refuses a tag that does not match it.
- When GitHub removes Xcode 27.2 from the image, the path must be raised in a pull request.
