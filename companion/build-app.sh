#!/bin/bash
# Builds build/KBStatus.app (a menu bar app, no Dock icon). A bundle is required for notifications.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release --product KBStatusBar
BIN="$(swift build -c release --product KBStatusBar --show-bin-path)/KBStatusBar"

APP=build/KBStatus.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/KBStatus"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>KBStatus</string>
  <key>CFBundleIdentifier</key><string>dev.local.kbstatus</string>
  <key>CFBundleExecutable</key><string>KBStatus</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>KBStatus reads the current Spotify track to show it on your keyboard's display.</string>
</dict>
</plist>
PLIST

# Ad-hoc signature: enough for local use and for macOS to track the app's permissions.
codesign --force --sign - "$APP"
echo "Built $PWD/$APP"
