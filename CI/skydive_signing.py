"""Validate Skydive's three device profiles and check the final exported IPA.
Run from the repository root. Never log keys, account IDs or device IDs.
"""
import datetime
import os
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import tempfile

TARGETS = {
    "HOST": ("", ""),
    "TUNNEL": (".tunnel", "PlugIns/GlideTunnel.appex"),
    "ACTIVITY": (".activity", "PlugIns/SkydiveActivity.appex"),
}
NE = "com.apple.developer.networking.networkextension"


def require(ok, message):
    if not ok:
        raise SystemExit(message)


def read_profile(path):
    return plistlib.loads(subprocess.check_output(
        ["security", "cms", "-D", "-i", str(path)]))


def identifier(p):
    return p["Entitlements"]["application-identifier"]


def check(profiles):
    base = identifier(profiles["HOST"]).split(".", 1)[1]
    require(re.fullmatch(r"[a-zA-Z0-9-]+(?:\.[a-zA-Z0-9-]+)+", base),
            "Host needs an explicit bundle ID")
    host = profiles["HOST"]
    team = host["TeamIdentifier"][0]
    require(re.fullmatch("[A-Z0-9]+", team), "Invalid team")
    devices = set(host.get("ProvisionedDevices", []))
    certs = set(host["DeveloperCertificates"])
    for key, (suffix, _) in TARGETS.items():
        p = profiles[key]
        ent = p["Entitlements"]
        require(identifier(p) == identifier(host) + suffix,
                key + ": incorrect App ID (expected host ID + " + suffix + ")")
        require(p["TeamIdentifier"] == [team] and ent["com.apple.developer.team-identifier"] == team,
                key + ": wrong team")
        require(p["ExpirationDate"] > datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None),
                key + ": expired profile")
        require(ent.get("get-task-allow") is False and p.get("ProvisionedDevices"),
                key + ": need an Ad Hoc profile with registered devices")
        devices.intersection_update(p["ProvisionedDevices"])
        certs.intersection_update(p["DeveloperCertificates"])
        if key != "ACTIVITY":
            require("packet-tunnel-provider" in ent.get(NE, []), key + ": missing Packet Tunnel")
    require(devices, "No common registered device")
    require(certs, "No common signing certificate")
    return base, team


def verify(app, profiles, base, team):
    for key, (suffix, path) in TARGETS.items():
        target = app / path
        info = plistlib.loads((target / "Info.plist").read_bytes())
        require(info["CFBundleIdentifier"] == base + suffix, key + ": bundle mismatch")
        if key == "TUNNEL":
            require(info["NSExtension"]["NSExtensionPointIdentifier"] ==
                    "com.apple.networkextension.packet-tunnel", "Invalid tunnel extension point")
        actual = read_profile(target / "embedded.mobileprovision")
        require(actual["UUID"] == profiles[key]["UUID"], key + ": unexpected profile")
        subprocess.run(["codesign", "--verify", "--strict", str(target)], check=True)
        ent = plistlib.loads(subprocess.check_output(
            ["codesign", "-d", "--entitlements", ":-", str(target)], stderr=subprocess.DEVNULL))
        require(ent.get("application-identifier") == identifier(actual) and
                ent.get("com.apple.developer.team-identifier") == team, key + ": signed identity mismatch")
        if key != "ACTIVITY":
            require("packet-tunnel-provider" in ent.get(NE, []), key + ": missing signed Packet Tunnel")
        print(key + ": profile and signature match")


def main(mode):
    profiles = {key: read_profile(os.environ["SKY_" + key]) for key in TARGETS}
    base, team = check(profiles)
    if mode == "prepare":
        # The checkout is ephemeral. Expand IDs before Codemagic matches profiles.
        path = Path("project.yml")
        spec = path.read_text()
        require(spec.count("$(PROBE_BUNDLE_ID)") == 3 and spec.count("$(PROBE_TEAM)") == 3,
                "Unexpected project template")
        path.write_text(spec.replace("$(PROBE_BUNDLE_ID)", base).replace("$(PROBE_TEAM)", team))
        print("Three compatible Ad Hoc profiles found")
    elif mode == "verify":
        packages = list(Path("build/ios/ipa").glob("*.ipa"))
        require(len(packages) == 1, "Expected one exported IPA")
        with tempfile.TemporaryDirectory() as temp:
            subprocess.run(["ditto", "-x", "-k", str(packages[0]), temp], check=True)
            apps = list((Path(temp) / "Payload").glob("*.app"))
            require(len(apps) == 1, "Expected one host app")
            verify(apps[0], profiles, base, team)
        dest = Path(".build/verified/Skydive-Xray-AdHoc.ipa")
        dest.parent.mkdir(parents=True, exist_ok=True)
        packages[0].replace(dest)
    else:
        raise SystemExit("Expected prepare or verify")


if __name__ == "__main__":
    main(sys.argv[1])
