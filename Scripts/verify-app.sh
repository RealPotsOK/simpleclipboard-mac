#!/bin/bash

set -euo pipefail

APP_PATH="${1:-build/Clipboard.app}"
EXPECTED_BUNDLE_ID="${BUNDLE_ID:-com.kevin.clipboard}"
EXPECTED_VERSION="${VERSION:-1.0.0}"
INFO_PLIST="$APP_PATH/Contents/Info.plist"
EXECUTABLE="$APP_PATH/Contents/MacOS/Clipboard"

fail() {
    echo "verify-app: $1" >&2
    exit 1
}

[[ -d "$APP_PATH" ]] || fail "missing app bundle at $APP_PATH"
[[ -x "$EXECUTABLE" ]] || fail "missing executable at $EXECUTABLE"
[[ -f "$APP_PATH/Contents/Resources/AppIcon.icns" ]] || fail "missing AppIcon.icns"

plutil -lint "$INFO_PLIST" >/dev/null

bundle_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$INFO_PLIST")"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$INFO_PLIST")"
minimum_system="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$INFO_PLIST")"

[[ "$bundle_id" == "$EXPECTED_BUNDLE_ID" ]] || fail "bundle id is $bundle_id, expected $EXPECTED_BUNDLE_ID"
[[ "$version" == "$EXPECTED_VERSION" ]] || fail "version is $version, expected $EXPECTED_VERSION"
[[ "$minimum_system" == "13.0" ]] || fail "minimum macOS version is $minimum_system, expected 13.0"

codesign --verify --deep --strict --verbose=2 "$APP_PATH"
lipo "$EXECUTABLE" -verify_arch arm64 x86_64

echo "Verified $APP_PATH ($bundle_id $version, universal arm64/x86_64)."
