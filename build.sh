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
if [ ! -f Resources/AppIcon.icns ]; then
  TMP=$(mktemp -d)
  swift scripts/make_icon.swift "$TMP/icon.png"
  SET="$TMP/AppIcon.iconset"; mkdir "$SET"
  for s in 16 32 128 256 512; do
    sips -z $s $s "$TMP/icon.png" --out "$SET/icon_${s}x${s}.png" >/dev/null
    sips -z $((s*2)) $((s*2)) "$TMP/icon.png" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$SET" -o Resources/AppIcon.icns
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
