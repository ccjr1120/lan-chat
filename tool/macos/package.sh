#!/bin/bash
set -euo pipefail

app=${1:?Expected the path to LAN Chat.app}
output=${2:?Expected the output DMG path}
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
bundle="$stage/LAN Chat.app"

# Thin every universal binary, including embedded Flutter and plugin frameworks.
ditto --arch arm64 "$app" "$bundle"
while IFS= read -r -d '' binary; do
  if [[ $(file -b "$binary") == *Mach-O* ]]; then
    archs=$(lipo -archs "$binary")
    echo "$archs  ${binary#"$stage"/}"
    [[ "$archs" == arm64 ]] || exit 1
  fi
done < <(find "$bundle" -type f -print0)
codesign --verify --deep --strict "$bundle"
ln -s /Applications "$stage/Applications"
hdiutil create -volname "LAN Chat" -srcfolder "$stage" -format UDZO "$output"
hdiutil verify "$output"
