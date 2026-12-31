#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
shasum -a 256 -c Artifacts/SHA256SUMS
stage=$(mktemp -d "$PWD/.build-rime/archive.XXXXXX")
trap 'rm -rf "$stage"' EXIT
cp -R Artifacts/CRime.xcframework "$stage/"
notices="$stage/CRime.xcframework/THIRD_PARTY_NOTICES.txt"
(
  cd .build-rime
  for file in librime/LICENSE boost_1_88_0/LICENSE_1_0.txt leveldb/LICENSE \
    yaml-cpp/LICENSE marisa-trie/COPYING.md OpenCC/LICENSE librime/include/COPYING.darts-clone \
    OpenCC/deps/darts-clone-0.32h/COPYING.md; do
    printf '\n=== %s ===\n' "$file"
    cat "$file"
  done
  printf '\n=== UTF8-CPP ===\n'
  head -25 librime/include/utf8.h
  printf '\n=== X11 ===\n'
  head -46 librime/include/X11/keysym.h
  head -47 librime/include/X11/keysymdef.h
  printf '\n=== RapidJSON ===\n'
  head -13 OpenCC/deps/rapidjson-1.1.0/rapidjson/rapidjson.h
  sed -n '/^Permission is hereby granted/,$p' yaml-cpp/LICENSE
) > "$notices"
(
  cd "$stage"
  find CRime.xcframework -type f ! -name '.DS_Store' | LC_ALL=C sort | zip -q -X CRime.xcframework.zip -@
  unzip -tq CRime.xcframework.zip
)
mv "$stage/CRime.xcframework.zip" Artifacts/
swift package compute-checksum Artifacts/CRime.xcframework.zip
