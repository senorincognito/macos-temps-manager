#!/bin/zsh
# Builds TempMonitor.app in this directory.
# Usage: ./build-app.sh [--install]   (--install also copies it to /Applications and launches it)
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP=TempMonitor.app
rm -rf $APP
mkdir -p $APP/Contents/MacOS $APP/Contents/Resources
[ -f AppIcon.icns ] || ./tools/make-icns.sh
cp AppIcon.icns $APP/Contents/Resources/
cp .build/release/TempMonitor $APP/Contents/MacOS/
cat > $APP/Contents/Info.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Temp Monitor</string>
  <key>CFBundleIdentifier</key><string>net.senorincognito.macmon</string>
  <key>CFBundleExecutable</key><string>TempMonitor</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - $APP
echo "Built $(pwd)/$APP"

if [[ "${1:-}" == "--install" ]]; then
  pkill -f "$APP/Contents/MacOS" 2>/dev/null || true
  sleep 0.5
  rm -rf "/Applications/$APP"
  cp -R "$APP" /Applications/
  echo "Installed /Applications/$APP"
  open "/Applications/$APP"
fi
