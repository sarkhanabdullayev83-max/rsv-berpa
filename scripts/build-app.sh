#!/bin/bash
# "RSV Bərpa.app" yığır: untrunc + kitabxanaları + pəncərə. Nəticə: dist/
# Heç nə silmir: əvvəlki versiya .build/kohne-<vaxt>.app adı ilə saxlanır.
set -euo pipefail
cd "$(dirname "$0")/.."
COMMIT=80844ce
BREW=$(brew --prefix)
WORK=.build/engine
APP="dist/RSV Bərpa.app"
STAMP=$(date +%Y%m%d-%H%M%S)
STAGE=.build/yeni-$STAMP.app

# 1. Mühərrik (rəsmi mənbə + bizim sürətləndirmə düzəlişi)
if [ ! -x "$WORK/untrunc" ]; then
  [ -d "$WORK" ] || git clone -q https://github.com/anthwlock/untrunc "$WORK"
  git -C "$WORK" checkout -q "$COMMIT"
  if git -C "$WORK" diff --quiet; then git -C "$WORK" apply "$PWD/engine/rsv-suretlendirme.patch"; fi
  CPPFLAGS="-O2 -I$BREW/include" LDFLAGS="-L$BREW/lib -Wl,-headerpad_max_install_names" \
    make -C "$WORK" -j"$(sysctl -n hw.ncpu)" >/dev/null 2>&1
fi

# 2. Pəncərə
swift build -c release 2>&1 | tail -1
mkdir -p "$STAGE/Contents/"{MacOS,Helpers,Frameworks,Resources}
cp .build/release/RSVBerpa "$STAGE/Contents/MacOS/"
cp "$WORK/untrunc" "$STAGE/Contents/Helpers/"
# Debug məlumatını çıxar: içində bu Mac-ın qovluq yolları olur
strip -S -x "$STAGE/Contents/MacOS/RSVBerpa" "$STAGE/Contents/Helpers/untrunc" 2>/dev/null
cp engine/COPYING-untrunc engine/rsv-suretlendirme.patch "$STAGE/Contents/Resources/"

# 3. Kitabxanaları proqramın içinə qoy ki, Homebrew yenilənəndə xarab olmasın
bundle_libs() {
  local file=$1 dep name source
  while read -r dep; do
    name=$(basename "$dep")
    case $dep in
      "$BREW"/*) source=$dep ;;
      @rpath/*|@loader_path/*) source=$BREW/lib/$name ;;
      *) continue ;;
    esac
    [ "$name" = "$(basename "$file")" ] && continue
    install_name_tool -change "$dep" "@executable_path/../Frameworks/$name" "$file" 2>/dev/null
    if [ ! -e "$STAGE/Contents/Frameworks/$name" ]; then
      cp -L "$source" "$STAGE/Contents/Frameworks/$name"
      chmod u+w "$STAGE/Contents/Frameworks/$name"
      install_name_tool -id "@rpath/$name" "$STAGE/Contents/Frameworks/$name" 2>/dev/null
      bundle_libs "$STAGE/Contents/Frameworks/$name"
    fi
  done < <(otool -L "$file" | tail -n +2 | awk '{print $1}')
}
bundle_libs "$STAGE/Contents/Helpers/untrunc"

# Ən yeni tələb edən hissəyə görə minimum macOS
MIN_OS=$(for f in "$STAGE"/Contents/{MacOS,Helpers,Frameworks}/*; do
  vtool -show-build "$f" | awk '/minos/{print $2; exit}'; done | sort -V | tail -1)

# 4. İkon və Info.plist
swift scripts/icon.swift .build/icon.png
ICONSET=.build/AppIcon.iconset
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s .build/icon.png --out "$ICONSET/icon_${s}x$s.png" >/dev/null
  sips -z $((s*2)) $((s*2)) .build/icon.png --out "$ICONSET/icon_${s}x$s@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$STAGE/Contents/Resources/AppIcon.icns"
cat > "$STAGE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>RSV Bərpa</string>
<key>CFBundleDisplayName</key><string>RSV Bərpa</string>
<key>CFBundleIdentifier</key><string>local.rsv-berpa</string>
<key>CFBundleExecutable</key><string>RSVBerpa</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleDevelopmentRegion</key><string>az</string>
<key>LSMinimumSystemVersion</key><string>$MIN_OS</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSRemovableVolumesUsageDescription</key><string>Kartdakı yarımçıq RSV fayllarını tapmaq və oxumaq üçün.</string>
</dict></plist>
PLIST

# 5. İmza və yerinə qoymaq
codesign -f -s - "$STAGE"/Contents/Frameworks/*.dylib "$STAGE/Contents/Helpers/untrunc" 2>/dev/null
codesign -f -s - "$STAGE" 2>/dev/null
codesign --verify --deep --strict "$STAGE"
mkdir -p dist
if [ -e "$APP" ]; then mv "$APP" ".build/kohne-$STAMP.app"; fi
mv "$STAGE" "$APP"
if grep -rqa "/Users/$USER" "$APP"; then echo "XƏBƏRDARLIQ: proqramın içində şəxsi qovluq yolu qalıb"; exit 1; fi
echo "Hazırdır: $APP (macOS $MIN_OS və yuxarı)"
