#!/usr/bin/env bash
# Turn a built .app into an unsigned .ipa, after checking it is really an iPhone build.
set -euo pipefail

app="${1:?usage: package-ipa.sh path/to/Reframe.app}"
plist="$app/Info.plist"
read_plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$plist"; }

version="$(read_plist CFBundleShortVersionString)"
build="$(read_plist CFBundleVersion)"
platform="$(read_plist CFBundleSupportedPlatforms:0)"
archs="$(lipo -archs "$app/$(read_plist CFBundleExecutable)")"

[[ "$platform" == iPhoneOS ]] || { echo "::error::Built for $platform, not iPhoneOS"; exit 1; }
[[ "$archs" == arm64 ]] || { echo "::error::Expected arm64, found $archs"; exit 1; }
# Without its colour the launch screen is white, which blinds people in the dark.
[[ "$(read_plist UILaunchScreen:UIColorName)" == Body ]] || { echo "::error::The launch screen has no colour"; exit 1; }
# The Action button and Siri read what the app can do from here.
[[ -d "$app/Metadata.appintents" ]] || { echo "::error::The actions for the Action button are missing"; exit 1; }

out="$PWD/build/ipa"
ipa="$out/Reframe-$version-$build.ipa"
rm -rf "$out"
mkdir -p "$out/Payload"
cp -R "$app" "$out/Payload/"
(cd "$out" && zip -qry "$ipa" Payload)

size="$(du -h "$ipa" | cut -f1 | tr -d ' ')"
echo "Built $(basename "$ipa"), $size, $platform $archs"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  echo "ipa=$ipa" >> "$GITHUB_OUTPUT"
  echo "**$(basename "$ipa")**: $size, for iPhone, unsigned" >> "$GITHUB_STEP_SUMMARY"
fi
