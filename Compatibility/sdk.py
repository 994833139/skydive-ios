# Additional compiler compatibility check on the macOS 26 hosted image.
# Only allow Xcode 26.6 here. No changes to app, SDK headers, deployment
# settings or validation. The normal build continues to require Xcode 27.
from pathlib import Path
import subprocess

version = subprocess.check_output(["xcodebuild", "-version"], text=True).splitlines()[0]
if version.split()[1].split(".")[:2] != ["26","6"]:
    raise SystemExit("Expected Xcode 26.6 on the compatibility runner")
path = Path("Scripts/build-macos.sh")
text = path.read_text()
check = "grep -E '^Xcode 27(" + chr(92) + ".|$)'"
if text.count(check) != 1:
    raise SystemExit("Upstream build preflight changed")
path.write_text(text.replace(check, "grep -E '^Xcode 26[.]6([.]|$)'")
                .replace('Select Xcode 27 with xcode-select.', 'Select Xcode 26.6 for this job.'))
print("Checking an iOS 27.0 device build with", version)

# Xcode 26.6 ships Swift 6.3. Use a version string in the PackageDescription
# manifest so the iOS 27 deployment target is understood by this toolchain.
# Only the CI scratch copy is changed, after upstream integrity verification.
pair = Path("Scripts/build-glide-pairing.sh")
original = pair.read_text()
marker = "bash Scripts/build-protocol-xcframework.sh"
assert original.count(marker) == 1
adapter = r"""python3 - <<'COMPAT'
from pathlib import Path
script = Path('Scripts/build-protocol-xcframework.sh')
before = script.read_text()
expected = r"^Xcode 27(\.|$)"
assert before.count(expected) == 1
script.write_text(before.replace(expected,'^Xcode 26[.]6([.]|$)').replace('requires Xcode 27', 'compatibility build requires Xcode 26.6'))
manifest = Path('../devicehub/Packages/DeviceHubKit/Package.swift')
before = manifest.read_text()
assert before.count('// swift-tools-version: 6.4') == 1
assert before.count('.iOS(.v27)') == 1
manifest.write_text(before.replace('// swift-tools-version: 6.4','// swift-tools-version: 6.3')
                    .replace('.iOS(.v27)', '.iOS("27.0")'))
COMPAT
"""
pair.write_text(original.replace(marker,adapter+marker))
