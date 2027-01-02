#!/bin/bash

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-$ROOT/build}"
DIST_DIR="${DIST_DIR:-$ROOT/dist}"
APP_NAME="Force Quit"
APP="$BUILD_DIR/${APP_NAME}.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$DIST_DIR"

echo "Compiling ${APP_NAME}…"
xcrun swiftc \
    -O \
    -swift-version 5 \
    -parse-as-library \
    "$ROOT/Sources/SharedCore.swift" \
    "$ROOT/Sources/SystemMetrics.swift" \
    "$ROOT/Sources/NativeDarkView.swift" \
    -o "$APP/Contents/MacOS/ForceQuit"

chmod 755 "$APP/Contents/MacOS/ForceQuit"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
plutil -lint "$APP/Contents/Info.plist" >/dev/null

echo "Signing (ad-hoc)…"
# Sign in a clean temporary directory. This also works in cloud-synchronized
# folders that continuously attach Finder metadata to bundles in the workspace.
STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/force-quit-sign.XXXXXX")"
trap 'rm -rf "$STAGE_DIR"' EXIT
SIGN_APP="$STAGE_DIR/${APP_NAME}.app"
ditto "$APP" "$SIGN_APP"
xattr -cr "$SIGN_APP" 2>/dev/null || true
codesign --force --deep --sign - --timestamp=none "$SIGN_APP" >/dev/null
xattr -cr "$SIGN_APP" 2>/dev/null || true
codesign --verify --deep --strict "$SIGN_APP"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$SIGN_APP/Contents/Info.plist")"
ARCHIVE="$DIST_DIR/ForceQuit-$VERSION-macOS-arm64.zip"
rm -f "$ARCHIVE"
ditto -c -k --keepParent "$SIGN_APP" "$ARCHIVE"

rm -rf "$APP"
ditto "$SIGN_APP" "$APP"

echo "Built:   $APP"
echo "Archive: $ARCHIVE"
