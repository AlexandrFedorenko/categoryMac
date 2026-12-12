#!/bin/bash
# Builds build/CategoryMac.app from the Swift package.
#
#   ./build.sh            build the app bundle
#   ./build.sh install    build, then install to /Applications and launch
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME=CategoryMac
APP="build/$APP_NAME.app"

swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/$APP_NAME"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
cp -R Resources/Localization/*.lproj "$APP/Contents/Resources/"

# Regenerate the icon when the drawing script changes.
if [ ! -f Resources/AppIcon.icns ] || [ scripts/make_icon.swift -nt Resources/AppIcon.icns ]; then
  TMP="$(mktemp -d)"
  trap 'rm -rf "$TMP"' EXIT
  swift scripts/make_icon.swift "$TMP/AppIcon.iconset" Resources/icon-preview.png
  iconutil -c icns "$TMP/AppIcon.iconset" -o Resources/AppIcon.icns
fi
cp Resources/AppIcon.icns "$APP/Contents/Resources/"

# Ad-hoc signature: enough to run locally; not notarized.
codesign --force --sign - "$APP"
echo "Built $APP"

if [ "${1:-}" = "install" ]; then
  pkill -x "$APP_NAME" 2>/dev/null || true
  rm -rf "/Applications/$APP_NAME.app"
  cp -R "$APP" /Applications/
  open "/Applications/$APP_NAME.app"
  echo "Installed to /Applications/$APP_NAME.app"
fi
