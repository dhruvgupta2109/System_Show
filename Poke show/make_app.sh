#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
POKE_VERSION="${1:-1.2.3}"
if [[ ! "$POKE_VERSION" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]]; then
  print -u2 'Use a version such as 1.0.0.'
  exit 1
fi
zsh build.sh --build-only
POKE_BIN="$(swift build -c release --show-bin-path)"
POKE_APP="$PWD/dist/PokeShow.app"
rm -rf "$POKE_APP"
mkdir -p "$POKE_APP/Contents/MacOS" "$POKE_APP/Contents/Resources" dist/icon/AppIcon.iconset
cp "$POKE_BIN/PokeShow" "$POKE_APP/Contents/MacOS/PokeShow"
ditto "$POKE_BIN/PokeShow_PokeShow.bundle" "$POKE_APP/Contents/Resources/PokeShow_PokeShow.bundle"
cp LICENSE ASSETS.md "$POKE_APP/Contents/Resources/"
swift scripts/make_icon.swift "$PWD/dist/icon/AppIcon.png"
for POKE_SIZE in 16 32 128 256 512; do
  sips -z "$POKE_SIZE" "$POKE_SIZE" dist/icon/AppIcon.png --out "dist/icon/AppIcon.iconset/icon_${POKE_SIZE}x${POKE_SIZE}.png" >/dev/null
  POKE_DOUBLE=$((POKE_SIZE * 2))
  sips -z "$POKE_DOUBLE" "$POKE_DOUBLE" dist/icon/AppIcon.png --out "dist/icon/AppIcon.iconset/icon_${POKE_SIZE}x${POKE_SIZE}@2x.png" >/dev/null
done
iconutil -c icns dist/icon/AppIcon.iconset -o "$POKE_APP/Contents/Resources/AppIcon.icns"
cat > "$POKE_APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>PokeShow</string>
<key>CFBundleDisplayName</key><string>Poke Show</string>
<key>CFBundleIdentifier</key><string>io.github.dhruvgupta2109.pokeshow</string>
<key>CFBundleExecutable</key><string>PokeShow</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$POKE_VERSION</string>
<key>CFBundleVersion</key><string>$POKE_VERSION</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
<key>CFBundleIconFile</key><string>AppIcon</string>
</dict></plist>
EOF
codesign --force --deep --sign - "$POKE_APP"
ditto -c -k --keepParent "$POKE_APP" "$PWD/dist/PokeShow-mac-v$POKE_VERSION.zip"
print "Packaged: $POKE_APP"
