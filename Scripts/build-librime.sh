#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
for sdk in macosx iphonesimulator iphoneos; do
  dir="$PWD/.build-rime/build-$sdk"
  options=(-DCMAKE_OSX_DEPLOYMENT_TARGET=13.0)
  if [[ "$sdk" != macosx ]]; then
    options=(-DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_DEPLOYMENT_TARGET=18.0)
  fi
  cmake -S Scripts -B "$dir" -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_SYSROOT="$(xcrun --sdk "$sdk" --show-sdk-path)" "${options[@]}"
  cmake --build "$dir" --target rime-static -j "${JOBS:-8}"
  xcrun libtool -static -o "$dir/libCRime.a" "$dir"/lib/*.a
done

headers="$PWD/.build-rime/Headers"
mkdir -p "$headers" Artifacts
cp .build-rime/librime/src/rime_api.h Scripts/{bridge.h,module.modulemap} "$headers"
args=()
for sdk in macosx iphonesimulator iphoneos; do
  args+=(-library "$PWD/.build-rime/build-$sdk/libCRime.a" -headers "$headers")
done
out=Artifacts/CRime.xcframework
stage=$(mktemp -d "$PWD/.build-rime/package.XXXXXX")
xcodebuild -create-xcframework "${args[@]}" -output "$stage/CRime.xcframework"
if [[ -d "$out" ]]; then mv "$out" "$stage/previous"; fi
mv "$stage/CRime.xcframework" "$out"
if [[ -d "$stage/previous" ]]; then rm -rf "$stage/previous"; fi
rmdir "$stage"
find "$out" -type f | sort | while read -r file; do shasum -a 256 "$file"; done > Artifacts/SHA256SUMS
