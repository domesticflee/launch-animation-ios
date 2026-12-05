#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/ios/LaunchAnimationDemo"
OUT="$ROOT/build"

APP_NAME="${APP_NAME:-LaunchAnimationDemo}"
BUNDLE_ID="${BUNDLE_ID:-ai.wabi.launchdemo}"
APP_VERSION="${APP_VERSION:-1.0.0}"
APP_BUILD="${APP_BUILD:-1}"

rm -rf "$OUT"
mkdir -p "$OUT"
LOG="$OUT/build.log"
: > "$LOG"

say() { echo "$@" | tee -a "$LOG"; }

say "==== Toolchain ===="
xcodebuild -version | tee -a "$LOG"
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
say "SDK: $SDK"
say "SDK version: $(xcrun --sdk iphoneos --show-sdk-version)"

BIN="$OUT/$APP_NAME"
TARGET_OS=""

CANDIDATES="${MIN_IOS:-16.0 17.0 18.0}"
for MIN in $CANDIDATES; do
  say "---- Trying iOS $MIN ----"
  rm -f "$BIN"
  if xcrun --sdk iphoneos swiftc \
        -target "arm64-apple-ios${MIN}" \
        -sdk "$SDK" \
        -swift-version 5 \
        -module-name "$APP_NAME" \
        -O -whole-module-optimization \
        -Xlinker -rpath -Xlinker /usr/lib/swift \
        -Xlinker -headerpad_max_install_names \
        -Xlinker -fixup_chains \
        -Xlinker -dead_strip \
        -o "$BIN" \
        "$SRC"/*.swift \
        -framework UIKit \
        -framework SwiftUI \
        -framework QuartzCore \
        -framework ImageIO \
        -framework Foundation >> "$LOG" 2>&1; then
    TARGET_OS="$MIN"
    say "✅ Compiled successfully with min iOS $MIN"
    break
  else
    say "❌ Failed for iOS $MIN:"
    tail -12 "$LOG" | sed 's/^/    /'
  fi
done

if [ -z "$TARGET_OS" ]; then
  say "Build failed. Full log tail:"
  tail -60 "$LOG" >&2
  exit 1
fi

file "$BIN" | tee -a "$LOG"
otool -l "$BIN" | grep -E "LC_DYLD_CHAINED_FIXUPS|LC_DYLD_INFO_ONLY|LC_DYLD_EXPORTS_TRIE" | tee -a "$LOG" || true

RPATH_LIBS="$(otool -L "$BIN" | grep -oE '@rpath/libswift[A-Za-z0-9_]*\.dylib' | sort -u || true)"
if [ -n "$RPATH_LIBS" ]; then
  while IFS= read -r lib; do
    [ -z "$lib" ] && continue
    base="$(basename "$lib")"
    /usr/bin/install_name_tool -change "$lib" "/usr/lib/swift/$base" "$BIN" 2>>"$LOG" || true
  done <<< "$RPATH_LIBS"
fi

PAYLOAD="$OUT/Payload"
APP="$PAYLOAD/$APP_NAME.app"
mkdir -p "$APP"

cp "$BIN" "$APP/"
cp "$SRC/Info.plist" "$APP/"
cp "$SRC/Assets/AppIcon60x60@2x.png" "$APP/"
cp "$SRC/Assets/AppIcon60x60@3x.png" "$APP/"
# Brand-logo badges for the dark grid cells (100 transparent 256x256 PNGs).
cp -R "$SRC/Logos" "$APP/"
printf 'APPL????' > "$APP/PkgInfo"

PB=/usr/libexec/PlistBuddy
"$PB" -c "Set :CFBundleIdentifier $BUNDLE_ID" "$APP/Info.plist"
"$PB" -c "Set :CFBundleShortVersionString $APP_VERSION" "$APP/Info.plist"
"$PB" -c "Set :CFBundleVersion $APP_BUILD" "$APP/Info.plist"
"$PB" -c "Set :MinimumOSVersion $TARGET_OS" "$APP/Info.plist"

if xcrun ibtool --compile "$APP/LaunchScreen.storyboardc" "$SRC/LaunchScreen.storyboard" >> "$LOG" 2>&1; then
  say "LaunchScreen compiled"
else
  say "⚠️ LaunchScreen compilation skipped"
fi

rm -rf "$APP/_CodeSignature"
/usr/bin/codesign --force --sign - --timestamp=none "$APP/$APP_NAME" >> "$LOG" 2>&1

IPA_A="$OUT/${APP_NAME}-${APP_VERSION}-A-iconly.ipa"
(cd "$OUT" && /usr/bin/zip -qry "$IPA_A" Payload)

/usr/bin/codesign --force --deep --sign - --timestamp=none "$APP" >> "$LOG" 2>&1 || true
IPA_B="$OUT/${APP_NAME}-${APP_VERSION}-B-fullbundle.ipa"
(cd "$OUT" && /usr/bin/zip -qry "$IPA_B" Payload)

IPA="$OUT/${APP_NAME}-${APP_VERSION}-unsigned.ipa"
cp -f "$IPA_A" "$IPA"

ls -lh "$OUT"/*.ipa | tee -a "$LOG"
say "DONE"
