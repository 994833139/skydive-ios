#!/usr/bin/env bash
# Pin universal XcodeGen and the upstream Darwin Intel binary of ripgrep.
# Neither Homebrew nor an unpinned user toolchain is needed on Intel.
set -euo pipefail
prefix="$(mktemp -d "$RUNNER_TEMP/skyphone-tools.XXXXXX")"
cd "$prefix"
curl -fsSL --retry 3 --max-time 120 -o xcodegen.zip https://github.com/yonaskolb/XcodeGen/releases/download/2.49.1/xcodegen.zip
echo '85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b  xcodegen.zip' | shasum -a 256 -c -
unzip -qo xcodegen.zip -d extracted
xg="$(find extracted -type f -path '*/bin/xcodegen' -print -quit)"
test -n "$xg"
root="$(cd "$(dirname "$xg")/.." && pwd)"
mkdir -p bin
cp "$xg" bin/xcodegen
cp -R "$root/share" ./share
curl -fsSL --retry 3 --max-time 120 -o rg.tar.gz https://github.com/BurntSushi/ripgrep/releases/download/16.0.0/ripgrep-16.0.0-x86_64-apple-darwin.tar.gz
echo 'aa9183b0e0bfac03c5818895ad18b75001c402d230063898abfe5a58cd413caa  rg.tar.gz' | shasum -a 256 -c -
tar xzf rg.tar.gz
cp ripgrep-16.0.0-x86_64-apple-darwin/rg bin/rg
chmod +x bin/rg bin/xcodegen
bin/rg --version
bin/xcodegen --version
export PATH="$prefix/bin:$HOME/.cargo/bin:$PATH"
rustup --version
echo "$prefix/bin" >> "$GITHUB_PATH"
echo "$HOME/.cargo/bin" >> "$GITHUB_PATH"
