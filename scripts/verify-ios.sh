#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/../apps/ios"
build_dir=$(mktemp -d)
trap 'rm -rf "$build_dir"' EXIT

xcrun swiftc Ritual/Domain.swift Ritual/ShoppingCore.swift Ritual/ChatLogic.swift Tests/main.swift -o "$build_dir/domain"
"$build_dir/domain"
"$build_dir/domain" ../../contracts/example.json
xcrun swiftc -parse-as-library Ritual/Domain.swift Ritual/ShoppingCore.swift Ritual/ChatLogic.swift Tests/SocialCheck.swift -o "$build_dir/social"
"$build_dir/social"
xcrun swiftc -parse-as-library Ritual/Domain.swift Ritual/ShoppingCore.swift Ritual/ChatLogic.swift Ritual/TransferCore.swift Tests/ContinuityCheck.swift -o "$build_dir/continuity"
"$build_dir/continuity"

if [[ -n "${RITUAL_SIMULATOR_ID:-}" ]]; then
  xcodebuild -scheme Ritual -destination "platform=iOS Simulator,id=$RITUAL_SIMULATOR_ID" -parallel-testing-enabled NO test
fi
