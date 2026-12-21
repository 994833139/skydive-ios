#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=v26.11.9
work=.build/xray
mkdir -p "$work/XrayLicenses"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
url="https://github.com/XTLS/libXray/releases/download/$version/libxray-apple-cgo.zip"
digest="7c58346709f1856782a48d8f9926fb815c8ad1bbaf9e5d9dec4ee0cd1f41ed6f"
curl --fail --silent --show-error --location --proto '=https' "$url" -o "$tmp/core.zip"
printf '%s  %s\n' "$digest" "$tmp/core.zip" | shasum -a 256 -c -
unzip -q "$tmp/core.zip" -d "$tmp/unpacked"
framework="$(find "$tmp/unpacked" -type d -name LibXray.xcframework -print -quit)"
test -n "$framework"
rm -rf "$work/LibXray.xcframework"
cp -R "$framework" "$work/LibXray.xcframework"
test -f "$work/LibXray.xcframework/Info.plist"
for name in libXray Xray-core; do
  curl --fail --silent --show-error --location --proto '=https' \
    "https://raw.githubusercontent.com/XTLS/$name/$version/LICENSE" -o "$work/XrayLicenses/$name.txt"
done
printf 'Official upstream release: https://github.com/XTLS/libXray/releases/tag/%s\nCore source: https://github.com/XTLS/Xray-core/tree/%s\nSHA256: %s\n' \
  "$version" "$version" "$digest" > "$work/XrayLicenses/Xray-source.txt"
