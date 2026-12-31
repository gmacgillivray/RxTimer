#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Prefer an existing booted iPad, otherwise use the newest installed iOS runtime.
device=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
pads = []
for runtime, devices in json.load(sys.stdin)["devices"].items():
    if ".iOS-" not in runtime:
        continue
    version = tuple(int(x) for x in runtime.split(".iOS-")[-1].split("-") if x.isdigit())
    for d in devices:
        if d["name"].startswith("iPad"):
            pads.append((d["state"] == "Booted", version, "Air" in d["name"], d["udid"]))
if not pads:
    sys.exit("Install an iOS simulator runtime with an iPad device.")
print(max(pads)[-1])')
echo "Testing on iPad simulator $device"
run_tests() {
    xcodebuild -project WorkoutTimer.xcodeproj -scheme "$1" \
        -destination "platform=iOS Simulator,id=$device" \
        -parallel-testing-enabled NO test "${@:2}"
}
run_tests WorkoutTimer -only-testing:WorkoutTimerTests/StateRestorationTests
run_tests WorkoutTimer
run_tests WorkoutTimerSmoke -only-testing:WorkoutTimerSmokeTests/WorkoutRepeatUITests/testHomeToolbarDestinations
