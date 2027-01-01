#!/bin/bash
# Run after scripts/package.sh on the release Mac. Only the new DMG is staged.
set -euo pipefail
cd "$(dirname "$0")/.."
tools=.build/artifacts/sparkle/Sparkle/bin
plist=Resources/Info.plist
version=$(plutil -extract CFBundleShortVersionString raw "$plist")
build=$(plutil -extract CFBundleVersion raw "$plist")
account=$(plutil -extract CFBundleIdentifier raw "$plist")
file="HoldQuit-$version.dmg"
prefix="https://github.com/zccxl/HoldQuit-macOS/releases/download/v$version/"
key=$("$tools/generate_keys" --account "$account" -p)
if [[ "$key" != "$(plutil -extract SUPublicEDKey raw "$plist")" ]]; then
  echo "The release key does not match SUPublicEDKey." >&2
  exit 1
fi
stage=$(mktemp -d dist/.appcast.XXXXXXXX)
trap 'rm -rf "$stage"' EXIT
cp "dist/$file" "$stage/"
"$tools/generate_appcast" --account "$account" --download-url-prefix "$prefix" --maximum-deltas 0 "$stage"
feed="$stage/appcast.xml"
"$tools/sign_update" --account "$account" --verify "$feed"
read_xml() { xmllint --xpath "string($1)" "$feed"; }
check_xml() {
  local actual
  actual=$(read_xml "$1")
  if [[ "$actual" != "$2" ]]; then
    echo "Appcast mismatch at $1: expected $2, got $actual" >&2
    exit 1
  fi
}
item=/rss/channel/item
check_xml '/rss/channel/*[local-name()="bundleIdentifier"]' "$account"
check_xml "$item/*[local-name()='shortVersionString']" "$version"
check_xml "$item/*[local-name()='version']" "$build"
check_xml "$item/enclosure/@url" "$prefix$file"
check_xml "$item/enclosure/@length" "$(stat -f %z "dist/$file")"
signature=$(read_xml "$item/enclosure/@*[local-name()='edSignature']")
"$tools/sign_update" --account "$account" --verify "dist/$file" "$signature"
mv "$feed" docs/appcast.xml
echo "Verified docs/appcast.xml and $file ($build)"
