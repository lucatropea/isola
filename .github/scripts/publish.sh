#!/bin/bash
# Adds one file, with its checksum, to the release of the current tag.
# Usage: publish.sh Isola-Windows.zip (needs GH_TOKEN; run by GitHub Actions)
set -euo pipefail
file="$1"
tag="$GITHUB_REF_NAME"
version="${tag#v}"

(cd files && sha256sum "$file" > "$file.sha256")
# Notes: this version's section of the changelog.
awk -v version="$version" '/^## /{on = index($0, "[" version "]")} on' CHANGELOG.md | tail -n +2 > notes.md

# The release already exists when the tag was created from the GitHub website,
# or when the other platform got here first.
if ! gh release view "$tag" >/dev/null 2>&1; then
  gh release create "$tag" --title "Isola $version" --notes-file notes.md || gh release view "$tag" >/dev/null
fi
gh release upload "$tag" "files/$file" "files/$file.sha256" --clobber
gh release edit "$tag" --title "Isola $version" --notes-file notes.md
