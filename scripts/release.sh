#!/bin/bash
# Build a distributable release: signed, notarized and stapled app and DMG.
#   SIGN_IDENTITY="Developer ID Application: …" NOTARY_PROFILE=… scripts/release.sh
#   → build/Tonkotsu-<version>-arm64.dmg
# NOTARY_PROFILE is a keychain profile made by `xcrun notarytool store-credentials`.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${SIGN_IDENTITY:?set it to your Developer ID Application identity}"
: "${NOTARY_PROFILE:?set it to your notarytool keychain profile}"
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)
app="build/Tonkotsu.app"
dmg="build/Tonkotsu-${version}-arm64.dmg"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# notarize <file to submit> <file to staple the ticket to>
notarize() {
  xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait --timeout 30m
  xcrun stapler staple "$2"
}

SIGN_IDENTITY="$SIGN_IDENTITY" ./build.sh
codesign --verify --deep --strict "$app"

# Notarize the app first, so a copy taken out of the DMG keeps its ticket.
ditto -c -k --keepParent "$app" "$tmp/Tonkotsu.zip"
notarize "$tmp/Tonkotsu.zip" "$app"

mkdir "$tmp/dmg"
ditto "$app" "$tmp/dmg/Tonkotsu.app"
ln -s /Applications "$tmp/dmg/Applications"
hdiutil create -volname "Tonkotsu ${version}" -srcfolder "$tmp/dmg" -ov -format UDZO "$dmg" >/dev/null
codesign --force --timestamp --sign "$SIGN_IDENTITY" "$dmg"
notarize "$dmg" "$dmg"

# What a user's Gatekeeper will say.
spctl -a -vv -t exec "$app"
spctl -a -vv -t open --context context:primary-signature "$dmg"
shasum -a 256 "$dmg"
