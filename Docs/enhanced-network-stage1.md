# Enhanced network — stage 1 (experimental, not an IPA)

Target: 994833139/skydive-ios, original v0.30.0 source. Keep the main branch and release unchanged.

This patch adds an isolated, offline subscription parser with synthetic unit tests. It recognizes common SS (including SIP002 and legacy), Trojan and VLESS share links and Base64-wrapped lists. It preserves query options for the future engine; parsing a link does not mean the protocol/transport is usable. It does not fetch subscriptions, store credentials, enable a route, or change the original tunnel. YAML and other formats are unsupported.

## Next implementation gates
1. Evaluate a maintained, license-compatible TCP/UDP userspace network engine with an iOS packet-flow adapter. Decide license and distribution obligations before linking it.
2. Preserve the existing LocalPacketRoute reflection for the developer peer (10.7.0.1/32); dispatch other packets to the engine only after user opt-in. One packet-flow reader, coordinated stop/restart, DNS and IPv6 behavior, and no routing loop.
3. Add a private subscription download/selection UI, keep credentials in device Keychain with suitable app/extension access, and never write URLs or credentials into logs, Git or CI.
4. Integrate into the existing GlideTunnel extension and XcodeGen build, preserve original bundle/pairing compatibility, build an unsigned IPA on Xcode 27 and test real iPhone signing.
5. Validate local touch, screen capture, TCP, UDP, WebRTC Listening state and harmless calculator control. A successful build alone is not the acceptance criterion.

## Apply from repository root
Use a separate branch. Apply the patch with `git apply Skydive-Enhanced-stage1.patch`, then review and run `swift test --filter ProxySubscriptionTests` with Swift 6.0 or newer. This environment has no Swift or Xcode, so the tests are supplied but were not executed.
