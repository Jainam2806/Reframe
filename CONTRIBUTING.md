# How changes are made

Every feature, fix and upgrade reaches `main` through a pull request with green checks.

1. Open an issue that says what done looks like.
2. Branch from `main`. Keep the branch short-lived and the pull request under about 400 changed lines.
3. Write commits and pull request titles as [Conventional Commits](https://www.conventionalcommits.org), such as `feat(camera): add lens switching`. The title becomes the commit on `main`.
4. Add or update tests. A bug fix starts with a test that fails.
5. Record lasting decisions in `docs/adr/`. Old records are replaced by new ones, not rewritten.
6. Merge with **Squash and merge** once all three checks pass, then delete the branch.

## Working on Windows

Install [Swift for Windows](https://www.swift.org/install/windows/) and the Swift extension for VS Code. Then:

```sh
swift test --package-path Packages/ReframeKit
swift format lint --strict --recursive App AppUITests Packages
```

Everything else builds on GitHub. Each run has a `screenshots` file from the simulator and an `.ipa` for the phone.

## Rules that keep the project healthy

- **Private:** no network requests. A check fails the build if networking code appears.
- **Public repository:** no secrets, personal details or private photos, in code or in pull requests.
- **Original:** no design, preset or code taken from another camera app.
- **Licences:** MIT, Apache and BSD code may be copied with its notice kept in `THIRD_PARTY_NOTICES.md`. GPL and AGPL code may not.
