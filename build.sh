#!/bin/zsh
# Build Tonkotsu.app from the Swift package.
# SIGN_IDENTITY="Developer ID Application: …" signs for distribution
# (hardened runtime); without it the app is signed ad hoc.
set -euo pipefail

ROOT="${0:A:h}"
cd "$ROOT"

CONFIG="${CONFIG:-release}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
APP="$ROOT/build/Tonkotsu.app"

echo "==> swift build -c $CONFIG"
swift build -c "$CONFIG"

echo "==> assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ".build/$CONFIG/Tonkotsu" "$APP/Contents/MacOS/Tonkotsu"
cp "Resources/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> compiling the icon"
xcrun actool --compile "$APP/Contents/Resources" --platform macosx \
  --minimum-deployment-target 26.0 --app-icon Tonkotsu \
  --output-partial-info-plist "$ROOT/build/icon.plist" \
  assets/icon/Tonkotsu.icon >/dev/null
[[ -f "$APP/Contents/Resources/Tonkotsu.icns" && -f "$APP/Contents/Resources/Assets.car" ]] || {
  echo "error: actool produced no icon (Xcode 26 or later is required)" >&2
  exit 1
}

echo "==> codesigning ($SIGN_IDENTITY)"
sign_args=(--force --sign "$SIGN_IDENTITY" --identifier ai.reyz.tonkotsu
  --entitlements Resources/Tonkotsu.entitlements)
[[ "$SIGN_IDENTITY" == "-" ]] || sign_args+=(--options runtime --timestamp)
codesign "${sign_args[@]}" "$APP"

echo "==> done: $APP"
echo "Run:  open \"$APP\""
echo "Demo: open \"$APP\" --args --demo --show-panel"
