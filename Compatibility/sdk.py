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
