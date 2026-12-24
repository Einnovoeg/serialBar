#!/usr/bin/env bash
# Builds serialBar.app from the Swift package. Requires macOS 14+ and Xcode
# command line tools. serialBar uses only Apple frameworks, so there is
# nothing else to install.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

CONFIG="${1:-release}"
echo "Building serialBar ($CONFIG)…"
swift build -c "$CONFIG" --product serialBar

BIN_PATH="$(swift build -c "$CONFIG" --show-bin-path)/serialBar"
APP="$ROOT/build/serialBar.app"

# Make the app icon when it is missing or older than the icon script.
ICNS="$ROOT/Resources/AppIcon.icns"
if [ ! -f "$ICNS" ] || [ "$ROOT/scripts/make-icon.swift" -nt "$ICNS" ]; then
    echo "Drawing the app icon…"
    TMP_ICONSET="$(mktemp -d)/AppIcon.iconset"
    mkdir -p "$TMP_ICONSET"
    MASTER="$(mktemp -d)/icon.png"
    swift "$ROOT/scripts/make-icon.swift" "$MASTER" 1024
    for pair in "16 16x16" "32 16x16@2x" "32 32x32" "64 32x32@2x" \
                "128 128x128" "256 128x128@2x" "256 256x256" \
                "512 256x256@2x" "512 512x512" "1024 512x512@2x"; do
        pixels="${pair%% *}"
        name="${pair##* }"
        sips -z "$pixels" "$pixels" "$MASTER" --out "$TMP_ICONSET/icon_$name.png" >/dev/null
    done
    iconutil -c icns "$TMP_ICONSET" -o "$ICNS"
    rm -rf "$(dirname "$TMP_ICONSET")"
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_PATH" "$APP/Contents/MacOS/serialBar"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ICNS" "$APP/Contents/Resources/AppIcon.icns"

# Ad-hoc signature so macOS is willing to launch a locally built bundle.
# Verify it: an unverifiable signature makes dyld hang before main() on macOS.
if command -v codesign >/dev/null 2>&1; then
    codesign --force --sign - "$APP"
    codesign --verify --strict "$APP"
fi

echo "Built $APP"
echo "Open it with: open \"$APP\""
