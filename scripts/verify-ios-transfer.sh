#!/bin/bash
# Exercise the native Files picker and the real encrypted store on two disposable simulators.
set -euo pipefail
shopt -s nullglob
cd "$(dirname "$0")/../apps/ios"
work=$(mktemp -d)
a=''
b=''
cleanup_transfer() {
  for device in "$a" "$b"; do
    if [[ -n "$device" ]]; then
      xcrun simctl shutdown "$device" >/dev/null 2>&1 || true
      xcrun simctl delete "$device" || true
    fi
  done
  rm -rf "$work"
}
new_simulator() {
  xcrun simctl create "Ritual-Pruebas-$1" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro "${RITUAL_RUNTIME:-com.apple.CoreSimulator.SimRuntime.iOS-26-5}"
}
local_files() {
  local base
  base=$(xcrun simctl get_app_container "$1" com.apple.DocumentsApp groups | awk -F '\t' '$1=="group.com.apple.FileProvider.LocalStorage"{print $2}')
  [[ "$base" == *"/$1/data/Containers/Shared/AppGroup/"* && -d "$base" ]] || return 1
  printf '%s/File Provider Storage' "$base"
}
relay_copy() {
  local src dst
  src=$(local_files "$1")
  dst=$(local_files "$2")
  local files=("$src"/Ritual-*.ritual)
  [[ ${#files[@]} == 1 && $(head -c 8 "${files[0]}") == RITUAL01 ]] || return 1
  mkdir -p "$dst"
  cp "${files[0]}" "$dst/Entrega.ritual"
  cmp "${files[0]}" "$dst/Entrega.ritual"
}
run_case() {
  xcodebuild -scheme Ritual -destination "platform=iOS Simulator,id=$1" -derivedDataPath "$work/products" \
    -parallel-testing-enabled NO test-without-building "-only-testing:RitualUITests/Continuity/test$2" | tee "$work/$2.log"
  grep -F "test$2]' passed" "$work/$2.log" >/dev/null
}
trap cleanup_transfer EXIT
a=$(new_simulator A)
b=$(new_simulator B)
xcrun simctl boot "$a"
xcrun simctl boot "$b"
xcodebuild -scheme Ritual -destination "platform=iOS Simulator,id=$a" -derivedDataPath "$work/products" build-for-testing
xcrun simctl bootstatus "$a"
xcrun simctl bootstatus "$b"
run_case "$a" Send
relay_copy "$a" "$b"
run_case "$b" Reply
relay_copy "$b" "$a"
run_case "$a" Return
