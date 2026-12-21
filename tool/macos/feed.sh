#!/bin/bash
# The signing key is only available to the signing step.
set -euo pipefail
bin=${1:?Sparkle bin directory required}
tag=${2:?Release tag required}
repo=${GITHUB_REPOSITORY:-ccjr1120/lan-chat}
archive="lan-chat-$tag-macos-arm64"
version=$(awk '/^version:/ { print $2 }' pubspec.yaml)
[[ "v${version%+*}" == "$tag" && "${version#*+}" =~ ^[0-9]+$ ]]
[[ -s "updates/$archive.dmg" ]]
mkdir -p site
if [[ -f releases/$tag.md ]]; then
  cp "releases/$tag.md" "updates/$archive.md"
fi
sign() {
  printf '%s\n' "$SPARKLE_PRIVATE_KEY" | "$bin/$1" --ed-key-file - "${@:2}"
}
sign generate_appcast --maximum-deltas 0 --embed-release-notes \
  --download-url-prefix "https://github.com/$repo/releases/download/$tag/" updates
mv updates/appcast.xml site/
sign sign_update --verify site/appcast.xml
xml=site/appcast.xml
field() { xmllint --xpath "string($1)" "$xml"; }
[[ "$(field '/rss/channel/*[local-name()="bundleIdentifier"]')" == com.lanchat.lanChat ]]
[[ "$(field '/rss/channel/item[1]/*[local-name()="version"]')" == "${version#*+}" ]]
[[ "$(field '/rss/channel/item[1]/enclosure/@url')" == "https://github.com/$repo/releases/download/$tag/$archive.dmg" ]]
signature=$(field '/rss/channel/item[1]/enclosure/@*[local-name()="edSignature"]')
sign sign_update --verify "updates/$archive.dmg" "$signature"
(cd updates && shasum -a 256 "$archive.dmg" > SHA256SUMS.txt)
