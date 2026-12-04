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
import json, subprocess, re
data = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))
candidates = []
for runtime, devs in data.get("devices", {}).items():
    if "SimRuntime.iOS-" not in runtime:
        continue
    # Prefer standard iOS runtimes (e.g. SimRuntime.iOS-27-2) over device-specific ones (iOS-27-2-iPhone19-4)
    is_standard_rt = bool(re.search(r"SimRuntime\.iOS-\d+-\d+$", runtime))
    for d in devs:
        name = d.get("name", "")
        if not d.get("isAvailable") or "iPhone" not in name:
            continue
        if "Duo" in name or "Fold" in name:
            continue
        score = (
            1 if is_standard_rt else 0,
            runtime,
            1 if ("Pro" in name and "Max" not in name) else 0,
            name,
        )
        candidates.append((score, runtime, name, d["udid"]))
if not candidates:
    raise SystemExit("No available standard iPhone simulator found")
candidates.sort(reverse=True)
_, runtime, name, udid = candidates[0]
print(f"{udid}|{name}|{runtime}", end="")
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
  -Xlinker -rpath -Xlinker /usr/lib/swift \
  -o "$SIM_APP/LaunchAnimationDemo" \
  "$SRC"/*.swift \
  -framework UIKit \
  -framework SwiftUI \
  -framework Foundation 2>&1 | tee -a "$LOG"

otool -L "$SIM_APP/LaunchAnimationDemo" | tee -a "$LOG"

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

/usr/bin/codesign --force --deep --sign - --timestamp=none "$SIM_APP" 2>&1 | tee -a "$LOG"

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
xcrun simctl launch --console "$SIM_UDID" ai.wabi.launchdemo > "$OUT/app_console.log" 2>&1 &
APP_LAUNCH_PID=$!

sleep 2.2
xcrun simctl io "$SIM_UDID" screenshot "$OUT/sim_part1_dots.png" 2>>"$LOG" || true

sleep 3.6
xcrun simctl io "$SIM_UDID" screenshot "$OUT/sim_part2_rings.png" 2>>"$LOG" || true

sleep 3.8
xcrun simctl io "$SIM_UDID" screenshot "$OUT/sim_end.png" 2>>"$LOG" || true

kill -INT "$REC_PID" 2>/dev/null || true
wait "$REC_PID" 2>/dev/null || true
kill "$APP_LAUNCH_PID" 2>/dev/null || true

say "---- app_console.log ----"
cat "$OUT/app_console.log" | tee -a "$LOG" || true
say "---- Recent DiagnosticReports ----"
ls -lt ~/Library/Logs/DiagnosticReports/ 2>/dev/null | head -10 | tee -a "$LOG" || true
LATEST_CRASH="$(ls -t ~/Library/Logs/DiagnosticReports/LaunchAnimationDemo* 2>/dev/null | head -1 || true)"
if [ -n "$LATEST_CRASH" ]; then
  say "CRASH REPORT: $LATEST_CRASH"
  head -80 "$LATEST_CRASH" | tee -a "$LOG" || true
fi

xcrun simctl shutdown "$SIM_UDID" 2>/dev/null || true

ls -lh "$OUT"/LaunchAnimationDemo-sim.mp4 "$OUT"/sim_*.png 2>&1 | tee -a "$LOG"
say "SIMULATOR RECORDING DONE"
