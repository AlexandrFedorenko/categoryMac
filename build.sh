#!/bin/bash
# Собирает build/CategoryMac.app. С аргументом "install" — копирует в /Applications.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP=build/CategoryMac.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/CategoryMac "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"

# Иконка (генерируется один раз).
if [ ! -f Resources/AppIcon.icns ] || [ scripts/make_icon.swift -nt Resources/AppIcon.icns ]; then
  TMP=$(mktemp -d)
  swift scripts/make_icon.swift "$TMP/AppIcon.iconset" Resources/icon-preview.png
  iconutil -c icns "$TMP/AppIcon.iconset" -o Resources/AppIcon.icns
  rm -rf "$TMP"
fi
cp Resources/AppIcon.icns "$APP/Contents/Resources/"

codesign --force --sign - "$APP"
echo "Готово: $APP"

if [ "${1:-}" = "install" ]; then
  pkill -x CategoryMac 2>/dev/null || true
  rm -rf /Applications/CategoryMac.app
  cp -R "$APP" /Applications/
  open /Applications/CategoryMac.app
  echo "Установлено в /Applications"
fi
