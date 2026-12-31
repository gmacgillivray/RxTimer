#!/bin/bash
# Build locally. Export is opt-in, and this script never uploads or provisions.
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-archive}" in archive|export) ;; *) echo "Usage: $0 [archive|export]" >&2; exit 2;; esac
if [[ -z "${BUILD_NUMBER:-}" ]]; then
    if [[ $(git rev-parse --is-shallow-repository) == true ]]; then
        echo "Fetch full history or set BUILD_NUMBER." >&2
        exit 2
    fi
    BUILD_NUMBER=$(git rev-list --first-parent --count HEAD)
fi
[[ $BUILD_NUMBER =~ ^[1-9][0-9]*$ ]] || { echo "Expected a positive integer BUILD_NUMBER" >&2; exit 2; }
out=$(mktemp -d "${TMPDIR:-/tmp}/RxTimer-release.XXXXXX")
archive="$out/RxTimer.xcarchive"
echo "Release output: $out"
args=(-project WorkoutTimer.xcodeproj -scheme WorkoutTimer -configuration Release
      -destination generic/platform=iOS "CURRENT_PROJECT_VERSION=$BUILD_NUMBER")
if [[ -n "${RELEASE_VERSION:-}" ]]; then
    [[ $RELEASE_VERSION =~ ^[0-9]+(\.[0-9]+){1,2}$ ]] || exit 2
    args+=("MARKETING_VERSION=$RELEASE_VERSION")
fi
xcodebuild "${args[@]}" -archivePath "$archive" archive
app="$archive/Products/Applications/WorkoutTimer.app"
codesign --verify --strict "$app"
plutil -lint "$app/PrivacyInfo.xcprivacy"
python3 - "$app" "$BUILD_NUMBER" "${RELEASE_VERSION:-}" <<'PY'
import plistlib, sys
from pathlib import Path
app = Path(sys.argv[1])
info = plistlib.loads((app / "Info.plist").read_bytes())
version = info["CFBundleShortVersionString"]
checks = {
    "bundle identifier": info["CFBundleIdentifier"] == "com.foursummits.RxTimer",
    "build": info["CFBundleVersion"] == sys.argv[2],
    "version": version and "$" not in version and (not sys.argv[3] or version == sys.argv[3]),
    "device families": set(info["UIDeviceFamily"]) == {1, 2},
    "icon": bool(info.get("CFBundleIcons", {}).get("CFBundlePrimaryIcon")),
    "data model": (app / "WorkoutTimer.momd").is_dir(),
}
for name, valid in checks.items():
    if not valid:
        sys.exit("Invalid release " + name)
print(f"Local archive verified: RxTimer {version} ({sys.argv[2]}), {info['DTSDKName']}")
PY
if [[ ${1:-archive} == export ]]; then
    xcodebuild -exportArchive -archivePath "$archive" -exportPath "$out/export" \
        -exportOptionsPlist Scripts/ExportOptions.plist
    ls "$out/export/"*.ipa
fi
