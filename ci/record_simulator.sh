#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/ios/LaunchAnimationDemo"
OUT="$ROOT/build"
mkdir -p "$OUT"
LOG="$OUT/sim.log"
: > "$LOG"

say() { echo "$@" | tee -a "$LOG"; }

say "==== Simulator Runtimes & Devices ===="
xcrun simctl list runtimes | tee -a "$LOG"

UDID="$(python3 - <<'PY'
import json, subprocess
data = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))
best = None
for runtime, devs in sorted(data.get("devices", {}).items(), reverse=True):
    if "iOS" not in runtime:
        continue
    for d in devs:
        if d.get("isAvailable") and "iPhone" in d.get("name", ""):
            best = (runtime, d["name"], d["udid"])
            break
    if best:
        break
if not best:
    raise SystemExit("No available iPhone simulator found")
print(f"{best[2]}|{best[1]}|{best[0]}", end="")
PY
)"

SIM_UDID="${UDID%%|*}"
REST="${UDID#*|}"
SIM_NAME="${REST%%|*}"
SIM_RUNTIME="${REST#*|}"
say "Selected Simulator: $SIM_NAME ($SIM_UDID) [$SIM_RUNTIME]"

SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
SIM_APP="$OUT/LaunchAnimationDemo-Sim.app"
rm -rf "$SIM_APP"
mkdir -p "$SIM_APP"

say "==== Compiling for arm64-apple-ios16.0-simulator ===="
xcrun --sdk iphonesimulator swiftc \
  -target "arm64-apple-ios16.0-simulator" \
  -sdk "$SDK" \
  -swift-version 5 \
  -module-name "LaunchAnimationDemo" \
  -O \
  -o "$SIM_APP/LaunchAnimationDemo" \
  "$SRC"/*.swift \
  -framework UIKit \
  -framework SwiftUI \
  -framework Foundation 2>&1 | tee -a "$LOG"

cp "$SRC/Info.plist" "$SIM_APP/"
cp "$SRC/Assets/AppIcon60x60@2x.png" "$SIM_APP/"
cp "$SRC/Assets/AppIcon60x60@3x.png" "$SIM_APP/"
printf 'APPL????' > "$SIM_APP/PkgInfo"

PB=/usr/libexec/PlistBuddy
"$PB" -c "Set :CFBundleSupportedPlatforms:0 iPhoneSimulator" "$SIM_APP/Info.plist"
"$PB" -c "Set :MinimumOSVersion 16.0" "$SIM_APP/Info.plist"

if xcrun ibtool --compile "$SIM_APP/LaunchScreen.storyboardc" "$SRC/LaunchScreen.storyboard" >> "$LOG" 2>&1; then
  say "LaunchScreen compiled for simulator"
fi

/usr/bin/codesign --force --sign - --timestamp=none "$SIM_APP" 2>&1 | tee -a "$LOG"

say "==== Booting Simulator ===="
xcrun simctl boot "$SIM_UDID" 2>>"$LOG" || true
xcrun simctl bootstatus "$SIM_UDID" -b 2>&1 | tee -a "$LOG"

xcrun simctl install "$SIM_UDID" "$SIM_APP"

VIDEO_PATH="$OUT/LaunchAnimationDemo-sim.mp4"
rm -f "$VIDEO_PATH"

say "==== Recording Simulator Video ===="
xcrun simctl io "$SIM_UDID" recordVideo "$VIDEO_PATH" &
REC_PID=$!

sleep 1.0
xcrun simctl launch "$SIM_UDID" ai.wabi.launchdemo 2>&1 | tee -a "$LOG"

sleep 2.1
xcrun simctl io "$SIM_UDID" screenshot "$OUT/sim_part1_dots.png" 2>>"$LOG" || true

sleep 3.6
xcrun simctl io "$SIM_UDID" screenshot "$OUT/sim_part2_rings.png" 2>>"$LOG" || true

sleep 3.8
xcrun simctl io "$SIM_UDID" screenshot "$OUT/sim_end.png" 2>>"$LOG" || true

kill -INT "$REC_PID" 2>/dev/null || true
wait "$REC_PID" 2>/dev/null || true

xcrun simctl shutdown "$SIM_UDID" 2>/dev/null || true

ls -lh "$OUT"/LaunchAnimationDemo-sim.mp4 "$OUT"/sim_*.png 2>&1 | tee -a "$LOG"
say "SIMULATOR RECORDING DONE"
