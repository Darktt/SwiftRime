#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
sdk=${1:-macosx}
case "$sdk" in
  macosx) target=arm64-apple-macosx13.0; slice=macos-arm64 ;;
  iphoneos) target=arm64-apple-ios18.0; slice=ios-arm64 ;;
  iphonesimulator) target=arm64-apple-ios18.0-simulator; slice=ios-arm64-simulator ;;
  *) exit 2 ;;
esac
dir="$PWD/.build-rime/smoke-$sdk"
lib="$PWD/Artifacts/CRime.xcframework/$slice"
mkdir -p "$dir"
flags=(-swift-version 6 -application-extension -sdk "$(xcrun --sdk "$sdk" --show-sdk-path)" -target "$target" -I "$lib/Headers")
xcrun --sdk "$sdk" swiftc "${flags[@]}" -parse-as-library -module-name SwiftRime -emit-module \
  -emit-module-path "$dir/SwiftRime.swiftmodule" -emit-library -static Sources/SwiftRime/*.swift -o "$dir/libSwiftRime.a"
xcrun --sdk "$sdk" swiftc "${flags[@]}" -parse-as-library -I "$dir" Examples/Smoke.swift \
  "$dir/libSwiftRime.a" "$lib/libCRime.a" -lc++ -o "$dir/Smoke"
args=("$dir/Smoke" "$PWD/Tests/SwiftRimeTests/Resources/Data" "$PWD/Fixtures/default.custom.yaml")
case "$sdk" in
  macosx) "${args[@]}" ;;
  iphonesimulator) xcrun simctl spawn "${SIMULATOR_UDID:-booted}" "${args[@]}" ;;
esac
