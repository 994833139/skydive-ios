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
# Xcode flattens static XCFramework headers into Products/include. DeviceHub
# already uses that directory; link the verified iOS library directly instead.
python3 - "$work" <<'PY'
import pathlib, plistlib, shutil, sys
root = pathlib.Path(sys.argv[1])
framework = root / "LibXray.xcframework"
with (framework / "Info.plist").open("rb") as f:
    info = plistlib.load(f)
matches = [x for x in info["AvailableLibraries"] if x["SupportedPlatform"] == "ios"
           and not x.get("SupportedPlatformVariant") and "arm64" in x["SupportedArchitectures"]]
assert len(matches) == 1, "No unique iOS arm64 libXray slice"
item = matches[0]
slice_dir = framework / item["LibraryIdentifier"]
device = root / "device"
if device.exists():
    shutil.rmtree(device)
device.mkdir()
shutil.copy2(slice_dir / item["LibraryPath"], device / "libXray.a")
shutil.copytree(slice_dir / item["HeadersPath"], device / "include")
assert (device / "include" / "module.modulemap").is_file()
PY
for name in libXray Xray-core; do
  curl --fail --silent --show-error --location --proto '=https' \
    "https://raw.githubusercontent.com/XTLS/$name/$version/LICENSE" -o "$work/XrayLicenses/$name.txt"
done
printf 'Official upstream release: https://github.com/XTLS/libXray/releases/tag/%s\nCore source: https://github.com/XTLS/Xray-core/tree/%s\nSHA256: %s\n' \
  "$version" "$version" "$digest" > "$work/XrayLicenses/Xray-source.txt"
