#!/bin/bash
# From the repository root, render the catalog and encode the WebP preview sheets.
set -euo pipefail
cd "$(dirname "$0")/.."
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
HOLDQUIT_COMMUNITY_PREVIEWS="$stage" swift run HoldQuit
for file in "$stage"/*.png; do
  cwebp -quiet -q 90 "$file" -o "${file%.png}.webp"
done
mv "$stage"/*.webp docs/community/
