#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-}" in
  "") data_only=false ;;
  --data-only) data_only=true ;;
  *) echo "Usage: $0 [--data-only]" >&2; exit 2 ;;
esac
mkdir -p .build-rime
fetch() {
  local file=".build-rime/$1"
  if [[ ! -f "$file" ]]; then
    curl -fLsS --retry 3 "$2" -o "$file.part"
    mv "$file.part" "$file"
  fi
  echo "$3  $file" | shasum -a 256 -c - || { echo "Checksum failed for $1" >&2; exit 1; }
}
while read -r repo version sha; do
  if $data_only; then
    case "$repo" in
      rime/rime-*|BYVoid/OpenCC) ;;
      *) continue ;;
    esac
  fi
  name=${repo##*/}
  fetch "$name.tar.gz" "https://codeload.github.com/$repo/tar.gz/$version" "$sha"
  dir=".build-rime/$name"
  if [[ ! -f "$dir/.$sha" ]]; then
    mkdir -p "$dir"
    tar xf "$dir.tar.gz" -C "$dir" --strip-components=1
    touch "$dir/.$sha"
  fi
done < Scripts/sources.lock
if ! $data_only; then
  fetch boost.tar.bz2 https://archives.boost.io/release/1.88.0/source/boost_1_88_0.tar.bz2 46d9d2c06637b219270877c9e16155cbd015b6dc84349af064c088e9b5b12f7b
  if [[ ! -f .build-rime/boost_1_88_0/.ready ]]; then
    tar xf .build-rime/boost.tar.bz2 -C .build-rime boost_1_88_0/boost boost_1_88_0/LICENSE_1_0.txt
    touch .build-rime/boost_1_88_0/.ready
  fi
fi

data=Tests/SwiftRimeTests/Resources/Data
mkdir -p "$data/opencc"
cp .build-rime/rime-prelude/*.yaml .build-rime/rime-bopomofo/{bopomofo.schema,zhuyin}.yaml \
  .build-rime/rime-terra-pinyin/terra_pinyin.{schema,dict}.yaml \
  .build-rime/rime-essay/essay.txt .build-rime/rime-stroke/stroke.dict.yaml "$data/"
sed 's/luna_pinyin/terra_pinyin/g' .build-rime/rime-stroke/stroke.schema.yaml > "$data/stroke.schema.yaml"
cc=.build-rime/OpenCC/data
for config in t2s t2tw t2hk; do
  sed 's/ocd2/text/g;s/\.text"/.txt"/g' "$cc/config/$config.json" > "$data/opencc/$config.json"
done
cp "$cc"/dictionary/{CJK_Compatibility_Ideographs,TSPhrases,TSCharacters,TWVariants,TWVariantsPhrases,HKVariants,HKVariantsPhrases}.txt "$data/opencc/"
python3 "$cc/scripts/extract_tofu_risk.py" "$cc/dictionary/TSCharacters.txt" "$data/opencc/TSCharactersExt.txt"
