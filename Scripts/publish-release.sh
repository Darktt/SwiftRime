#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${GH_TOKEN:?}" "${VERSION:?}" "${CHECKSUM:?}" "${GITHUB_SHA:?}"
[[ "$GITHUB_REPOSITORY" == Darktt/SwiftRime && "$GITHUB_REF" == refs/heads/main ]]
asset=Artifacts/CRime.xcframework.zip
repo="repos/$GITHUB_REPOSITORY"

python3 Scripts/release-manifest.py "$VERSION" --checksum "$CHECKSUM"
echo "$CHECKSUM  $asset" | shasum -a 256 -c -
[[ "$(git rev-parse HEAD)" == "$GITHUB_SHA" ]]
[[ "$(gh api "$repo/git/ref/heads/main" --jq .object.sha)" == "$GITHUB_SHA" ]] || {
  echo "::error::main changed during the build. Run Release again."
  exit 1
}
tags=$(git ls-remote --tags origin "refs/tags/$VERSION")
[[ -z "$tags" ]] || { echo "::error::Tag already exists"; exit 1; }
git config user.name 'github-actions[bot]'
git config user.email '41898282+github-actions[bot]@users.noreply.github.com'
git commit -m "Release SwiftRime $VERSION" -- Package.swift
git tag "$VERSION"

# Stage the asset before moving main. Never overwrite a previous release.
body="SwiftPM package $VERSION for arm64 iOS, iOS Simulator and macOS.

Add https://github.com/$GITHUB_REPOSITORY.git and select SwiftRime. Provide dictionaries separately.

SHA-256 $CHECKSUM"
id=$(gh api "$repo/releases" -f tag_name="$VERSION" -f target_commitish="$GITHUB_SHA" \
  -f name="SwiftRime $VERSION" -f body="$body" -F draft=true --jq .id)
echo "Created draft $id. If publication fails, inspect this draft and tag $VERSION before retrying."
digest=$(gh api "https://uploads.github.com/$repo/releases/$id/assets?name=CRime.xcframework.zip" \
  -H 'Content-Type: application/zip' --input "$asset" --method POST --jq .digest)
[[ "$digest" == "sha256:$CHECKSUM" ]] || { echo "::error::Uploaded checksum mismatch"; exit 1; }

git -c credential.helper= -c 'credential.helper=!gh auth git-credential' \
  push --atomic origin HEAD:refs/heads/main "refs/tags/$VERSION"
gh api "$repo/releases/$id" --method PATCH -f target_commitish="$(git rev-parse HEAD)" \
  -F draft=false --jq .html_url
