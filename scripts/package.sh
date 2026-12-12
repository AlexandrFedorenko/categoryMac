#!/bin/bash
# Packages build/CategoryMac.app into dist/ as a .dmg and a .zip, with SHA-256 checksums.
#
#   scripts/package.sh 1.2.0
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:?usage: scripts/package.sh <version>}"
APP=build/CategoryMac.app
NAME="CategoryMac-$VERSION"

[ -d "$APP" ] || { echo "Missing $APP — run ./build.sh first" >&2; exit 1; }

rm -rf dist
mkdir -p dist/dmg

# Zip with ditto so the code signature and extended attributes survive.
ditto -c -k --sequesterRsrc --keepParent "$APP" "dist/$NAME.zip"

# Disk image with a shortcut to /Applications for drag-to-install.
cp -R "$APP" dist/dmg/
ln -s /Applications dist/dmg/Applications
hdiutil create -volname "CategoryMac" -srcfolder dist/dmg -ov -format UDZO "dist/$NAME.dmg" >/dev/null
rm -rf dist/dmg

(cd dist && shasum -a 256 "$NAME.dmg" "$NAME.zip" > SHA256SUMS.txt)
echo "Packaged:"
ls -lh dist
