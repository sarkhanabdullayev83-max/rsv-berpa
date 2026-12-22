#!/bin/bash
# dist/ içindəki proqramdan yükləmə faylı (.dmg) yaradır. Köhnə .dmg silinmir, .build içinə keçir.
set -euo pipefail
cd "$(dirname "$0")/.."
APP="dist/RSV Bərpa.app"
VERSION=$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")
DMG="dist/RSV-Berpa-$VERSION.dmg"
STAMP=$(date +%Y%m%d-%H%M%S)
ROOT=.build/dmg-$STAMP
mkdir -p "$ROOT"
ditto "$APP" "$ROOT/RSV Bərpa.app"
ln -s /Applications "$ROOT/Applications"
cp engine/OXU-MENI.txt "$ROOT/OXU MƏNİ.txt"
if [ -e "$DMG" ]; then mv "$DMG" ".build/kohne-$STAMP.dmg"; fi
hdiutil create -quiet -srcfolder "$ROOT" -volname "RSV Bərpa" -fs HFS+ -format UDZO "$DMG"
echo "Hazırdır: $DMG"
