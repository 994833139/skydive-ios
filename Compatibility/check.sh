#!/usr/bin/env bash
# Early diagnostics for public hosted runners when Xcode is backlogged.
# No SDK stubs. Only portable logic runs here. Mac CI builds the whole app.
set -euo pipefail
here="$GITHUB_WORKSPACE/LowLatency"
src="$(mktemp -d "$RUNNER_TEMP/portable.XXXXXX")"
cd "$src"
commit=6252409cb4b5ccce0ada4a98ac5240e727b9bcf5
git init --quiet
git fetch -q --depth=1 --no-tags https://github.com/yzc090718-eng/SkyPhone-CN.git "$commit"
git checkout --quiet --detach "$commit"
git apply "$here/iphone.patch"
app=Examples/CellUseDemo
swiftc --version
swift test --package-path Runtime --filter phoneControlUsesEveryNewServicePortAndKeepsTheVPNPeer
swiftc -frontend -parse "$app"/*.swift Examples/SkyPhoneKeyboard/*.swift "$here/AdaptiveLink.swift"
# Extract only the platform-independent pacing struct from the CoreVideo file.
{ echo 'import Foundation'; sed -n '/^struct ScreenPacing {/,/^}/p' "$app/SkydiveRenderer.swift"; } > Pacing.swift
swiftc -swift-version 6 -parse-as-library "$app/AudioHealth.swift" Pacing.swift "$here/AdaptiveLink.swift" "$here/AdaptiveLinkCheck.swift" -o adaptive
./adaptive
swiftc -swift-version 6 -parse-as-library "$app"/{WeChatUtterance,WeChatVision}.swift "$here/ComposerCheck.swift" -o composer
./composer
swiftc -swift-version 6 -parse-as-library "$app/WeChatUtterance.swift" Tests/UtteranceCheck.swift -o speech
./speech
python3 Scripts/test-skyphone.py
python3 Scripts/test-public-release.py
python3 Scripts/test-local-loop.py
bash Scripts/test-reconnect.sh
