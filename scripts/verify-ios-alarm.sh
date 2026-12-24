#!/bin/bash
# Xcode signs simulator builds ad hoc. linkd needs a team signature for the arrow.
set -euo pipefail
cd "$(dirname "$0")/../apps/ios"
: "${RITUAL_SIMULATOR_ID:?Use a dedicated iOS 26 simulator named Ritual-Alarma-...}"
: "${RITUAL_SIGNING_IDENTITY:?Choose your Apple Development identity}"
xcrun simctl list devices available | grep -F 'Ritual-Alarma-' | grep -F "($RITUAL_SIMULATOR_ID)" >/dev/null
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
build=(xcodebuild -scheme Ritual -destination "platform=iOS Simulator,id=$RITUAL_SIMULATOR_ID"
       -derivedDataPath "$work" -parallel-testing-enabled NO)
"${build[@]}" build-for-testing
app="$work/Build/Products/Debug-iphonesimulator/Ritual.app"
codesign --force --sign "$RITUAL_SIGNING_IDENTITY" --preserve-metadata=entitlements,identifier,flags --timestamp=none "$app"
codesign --verify --strict "$app"
codesign -dv "$app" 2>&1 | grep -E '^TeamIdentifier=[A-Z0-9]+$'
"${build[@]}" test-without-building -only-testing:RitualUITests/Journey/testReturnFromAlarm "$@" | tee "$work/arrow.log"
grep -F "testReturnFromAlarm]' passed" "$work/arrow.log" >/dev/null
