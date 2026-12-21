# Experimental embedded Xray

The enhanced build uses one iOS packet tunnel. The existing two-address developer-service IP reflector handles local TCP/UDP; the remaining IPv4/IPv6 traffic is handed to the official Xray TUN stack via a datagram socket pair with Darwin's four-byte address-family prefix. The app uses an ephemeral HTTPS session to import a subscription, then stores only the selected URI in its private Keychain. The selected node is sent as a transient VPN start option, not saved in the VPN profile. If it is absent on an automatic restart the proxy-enabled profile fails instead of silently using direct traffic.

The fixed official libXray v26.11.9 Apple cgo release is linked only into the extension. Build with `bash Scripts/build-macos.sh` (requires Xcode 27). The preparation script verifies the pinned SHA-256 digest from official release metadata and preserves upstream source and license locations. No credentials or signing secrets are needed to build an unsigned IPA.

## First device test

1. Sign the unsigned app and VPN extension with a signing method that preserves required Network Extension entitlements.
2. Open Settings > Built-in proxy. Import HTTPS subscription or paste a share link/list. Select one node.
3. Stop any other VPN, reconnect Skydive, test screen and touch, then test live voice. Check both IPv4 and IPv6/DNS connectivity, UDP media, network switches, stop/restart and memory pressure. Compare against the original local-only mode.
4. Disable built-in proxy to return to the original local route. No explicit connection is made to any node until tunnel startup.

Limitations: Clash YAML and legacy VMess QR format are not supported. Node validity depends on the pinned core; some share-link options or provider formats are unsupported. The proxy mode routes general device traffic, not just Skydive; it is not an always-on kill switch. This implementation requires iOS device testing, including Xray socket-pair compatibility, provider-originated DNS routing and extension memory limits. No claim of successful real-time voice or release readiness is made until tested.
