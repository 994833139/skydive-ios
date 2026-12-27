#!/usr/bin/env bash
# Personal iOS 27 build. Fetch only the pinned, public upstream tree.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="$(cd "$here/.." && pwd)/.build"
tmp="$(mktemp -d "$RUNNER_TEMP/skyphone.XXXXXX")"
src="$tmp/source"
target="$tmp/iphone"
commit=6252409cb4b5ccce0ada4a98ac5240e727b9bcf5
mkdir -p "$src"
cd "$src"
git init --quiet
git remote add origin https://github.com/yzc090718-eng/SkyPhone-CN.git
for attempt in 1 2 3; do
  if git fetch --depth=1 --no-tags origin "$commit"; then break; fi
  sleep 5
done
git checkout --quiet --detach "$commit"
test "$(git rev-parse HEAD)" = "$commit"
git apply --check "$here/iphone.patch"
git apply "$here/iphone.patch"
app=Examples/CellUseDemo
cp "$here/AdaptiveLink.swift" "$app/"
swiftc -swift-version 6 -parse-as-library "$app"/{AudioHealth,SkydiveRenderer,AdaptiveLink}.swift "$here/AdaptiveLinkCheck.swift" -o "$tmp/adaptive"
"$tmp/adaptive"
swiftc -swift-version 6 -parse-as-library "$app/AudioHealth.swift" Tests/TransportCheck.swift -o "$tmp/transport"
"$tmp/transport"
swiftc -swift-version 6 -parse-as-library "$app"/{WeChatUtterance,WeChatVision}.swift "$here/ComposerCheck.swift" -o "$tmp/composer"
"$tmp/composer"
swiftc -swift-version 6 -parse-as-library -D SKY_KEYBOARD_TEST Examples/KeyboardShared/KeyboardBridge.swift Examples/SharedBrand/SessionNote.swift Tests/KeyboardCheck.swift -o "$tmp/keyboard"
"$tmp/keyboard"
swiftc -swift-version 6 -parse-as-library "$app/WeChatUtterance.swift" Tests/UtteranceCheck.swift -o "$tmp/utterance"
"$tmp/utterance"
swiftc -swift-version 6 -parse-as-library "$app/WeChatVision.swift" Tests/WeChatVisionCheck.swift -o "$tmp/vision"
"$tmp/vision"
bash Scripts/test-audio.sh
bash Scripts/test-diagnostics.sh
bash Scripts/test-renderer.sh
bash Scripts/test-live.sh
python3 Scripts/test-public-release.py
python3 Scripts/test-skyphone.py
python3 Scripts/test-local-loop.py
python3 Scripts/prepare-external.py --output "$target" --build
mkdir -p "$out"
ipa=SkyPhone-LowLatency-unsigned.ipa
cp "$target/SkyPhone-External-unsigned.ipa" "$out/$ipa"
python3 - "$out/$ipa" <<'PY'
import runpy,sys,zipfile
with zipfile.ZipFile(sys.argv[1]) as archive:
    info=runpy.run_path('Scripts/verify-release.py')['verify'](archive)
    assert info["MinimumOSVersion"]=="27.0" and info["CFBundleVersion"]=="113.3" and info["CFBundleShortVersionString"]=="0.32.1"
    assert b"skyphone.automaticPairingPort" in archive.read("Payload/CellUseDemo.app/CellUseDemo")
    assert b"skyphone.freshPairingCode" in archive.read("Payload/CellUseDemo.app/CellUseDemo")
    print(info["CFBundleIdentifier"],info["CFBundleVersion"],info["MinimumOSVersion"])
PY
cd "$out"
shasum -a 256 "$ipa" | tee SHA256SUMS
shasum -a 256 -c SHA256SUMS
