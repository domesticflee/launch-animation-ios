#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/ios/LaunchAnimationDemo"
OUT="$ROOT/build"
mkdir -p "$OUT"
LOG="$OUT/sim.log"
: > "$LOG"

say() { echo "$@" | tee -a "$LOG"; }

# 1. Export silky-smooth 60fps H.264 MP4s directly from LaunchAnimationRenderer.draw(...)
say "==== Exporting 60fps exact-frame MP4 from Swift LaunchAnimationRenderer ===="
swiftc -O -DHEADLESS_VIDEO_RENDER \
  "$SRC/LaunchAnimationView.swift" \
  "$SRC/LaunchAnimationData.swift" \
  "$ROOT/ci/render_video.swift" \
  -framework CoreGraphics \
  -framework AVFoundation \
  -framework Foundation \
  -o "$OUT/render_video" 2>&1 | tee -a "$LOG"

"$OUT/render_video" "$OUT" 2>&1 | tee -a "$LOG"

# 2. Also compile & launch on iOS Simulator to verify real iOS UIKit/SwiftUI runtime & capture screenshots
UDID="$(python3 - <<'PY'
import json, subprocess, re
data = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))
candidates = []
for runtime, devs in data.get("devices", {}).items():
    if "SimRuntime.iOS-" not in runtime:
        continue
    is_standard_rt = bool(re.search(r"SimRuntime\.iOS-\d+-\d+$", runtime))
    for d in devs:
        name = d.get("name", "")
        if not d.get("isAvailable") or "iPhone" not in name or "Duo" in name or "Fold" in name:
            continue
        score = (1 if is_standard_rt else 0, runtime, 1 if ("Pro" in name and "Max" not in name) else 0, name)
        candidates.append((score, runtime, name, d["udid"]))
if not candidates:
    raise SystemExit("No available iPhone simulator found")
candidates.sort(reverse=True)
_, runtime, name, udid = candidates[0]
print(f"{udid}|{name}|{runtime}", end="")
PY
)"

SIM_UDID="${UDID%%|*}"
REST="${UDID#*|}"
SIM_NAME="${REST%%|*}"
say "Selected Simulator: $SIM_NAME ($SIM_UDID)"

SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
SIM_APP="$OUT/LaunchAnimationDemo-Sim.app"
rm -rf "$SIM_APP"
mkdir -p "$SIM_APP"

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
  -framework QuartzCore \
  -framework Foundation 2>&1 | tee -a "$LOG"

cp "$SRC/Info.plist" "$SIM_APP/"
cp "$SRC/Assets/AppIcon60x60@2x.png" "$SIM_APP/"
cp "$SRC/Assets/AppIcon60x60@3x.png" "$SIM_APP/"
printf 'APPL????' > "$SIM_APP/PkgInfo"

PB=/usr/libexec/PlistBuddy
"$PB" -c "Set :CFBundleSupportedPlatforms:0 iPhoneSimulator" "$SIM_APP/Info.plist"
"$PB" -c "Set :MinimumOSVersion 16.0" "$SIM_APP/Info.plist"

xcrun ibtool --compile "$SIM_APP/LaunchScreen.storyboardc" "$SRC/LaunchScreen.storyboard" >> "$LOG" 2>&1 || true
/usr/bin/codesign --force --deep --sign - --timestamp=none "$SIM_APP" 2>&1 | tee -a "$LOG"

xcrun simctl boot "$SIM_UDID" 2>>"$LOG" || true
xcrun simctl bootstatus "$SIM_UDID" -b 2>&1 | tee -a "$LOG"
xcrun simctl install "$SIM_UDID" "$SIM_APP"

xcrun simctl launch --console "$SIM_UDID" ai.wabi.launchdemo > "$OUT/app_console.log" 2>&1 &
APP_LAUNCH_PID=$!

sleep 1.8
xcrun simctl io "$SIM_UDID" screenshot "$OUT/sim_part1_dots.png" 2>>"$LOG" || true
sleep 2.8
xcrun simctl io "$SIM_UDID" screenshot "$OUT/sim_part2_rings.png" 2>>"$LOG" || true
sleep 3.0
xcrun simctl io "$SIM_UDID" screenshot "$OUT/sim_end.png" 2>>"$LOG" || true
sleep 1.8
xcrun simctl io "$SIM_UDID" screenshot "$OUT/sim_outro.png" 2>>"$LOG" || true

kill "$APP_LAUNCH_PID" 2>/dev/null || true
xcrun simctl shutdown "$SIM_UDID" 2>/dev/null || true

ls -lh "$OUT"/*.mp4 "$OUT"/sim_*.png 2>&1 | tee -a "$LOG"
say "RENDER & SIMULATOR VERIFICATION DONE"
