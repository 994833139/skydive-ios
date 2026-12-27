# SkyPhone LL for iPhone

This branch contains a reproducible personal iOS 27 build. Start with [LowLatency/build.sh](LowLatency/build.sh). The inherited project at the repository root is retained for history. The script checks out [SkyPhone CN 113](https://github.com/yzc090718-eng/SkyPhone-CN/tree/6252409cb4b5ccce0ada4a98ac5240e727b9bcf5) at an exact revision, applies the patch and adds AdaptiveLink.swift. Dependencies, attribution and artwork terms are inherited from the upstream project. Keep the unsigned IPA for personal use.

## Build

Use Xcode 27, Git, XcodeGen, Python 3, ripgrep, Rustup and Cargo on a Mac. The [device workflow](.github/workflows/skyphone-low-latency.yml) runs automatically on pushes to LowLatency/ on this branch. For a local build from the repository root run

```sh
RUNNER_TEMP="$(mktemp -d)" bash LowLatency/build.sh
```

The output is `.build/SkyPhone-LowLatency-unsigned.ipa` with a SHA-256 file. A separate portable workflow tests the streaming policy, local command grammar and simulated OCR. Device packaging always requires Xcode 27. Build 113.2 uses the RemotePairing port resolved by Bonjour for both verification and control. Every new service announcement supplies its own port. The private VPN peer stays at `10.7.0.1`. Device authentication and the loopback check are unchanged. The loopback check uses a separate temporary listener and does not select the port for phone control. The previous [113.1 build](https://github.com/994833139/skydive-ios/actions/runs/51888401310) used a fixed service port.

Open 网络与 VPN and check that 配对端口 shows 自动识别（Bonjour）. For a saved pairing, choose 重新连接. On a verification failure, the setup page shows the port used by the last verification attempt for that device. The port is kept out of exported diagnostic snapshots.

## Phone setup

Use your own signing identity and preserve the keyboard and Live Activity extensions. The main app and keyboard both require the same App Group derived from the final main bundle identifier. See [upstream setup](https://github.com/yzc090718-eng/SkyPhone-CN/blob/6252409cb4b5ccce0ada4a98ac5240e727b9bcf5/Docs/external-only-zh.md). Only the external VPN build is packaged.

Low-latency video is enabled by default. The optional ultra-fast model is off by default and may consume up to 10 times the quota. Voice composition is a separate opt-in under 语音与键盘输入. Use an empty field with the SkyPhone keyboard and say 输入 followed by short text. Check the destination and draft yourself before saying 确认发送 for a message or 确认评论 for a comment. 取消发送 cancels pending automatic submission. Support varies by host, title and button layout. Never rely on visual text recognition as proof of identity or delivery. Live sessions share the microphone and screen with OpenAI.
