#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
swift build --disable-automatic-resolution
app="build/TK Terminal Grid.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
iconset="build/AppIcon.iconset"
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" Assets/AppIcon.png --out "$iconset/icon_${size}x${size}.png" >/dev/null
    sips -z "$((size * 2))" "$((size * 2))" Assets/AppIcon.png --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$app/Resources/AppIcon.icns"
# Replace the executable by rename so existing panes keep their mapped binary.
cp -f .build/debug/Grid "$app/MacOS/Grid.new"
mv -f "$app/MacOS/Grid.new" "$app/MacOS/Grid"
cp -f ".build/checkouts/SwiftTerm/LICENSE" "$app/Resources/SwiftTerm-LICENSE.txt"
for dependency in swift-png h swift-argument-parser; do
    for file in .build/checkouts/"$dependency"/{LICENSE,LICENSE.txt,NOTICE}; do
        if [[ -f "$file" ]]; then
            cp -f "$file" "$app/Resources/$dependency-${file##*/}"
        fi
    done
done
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>TK Terminal Grid</string>
<key>CFBundleIdentifier</key><string>com.tksoftworks.terminalgrid.proof</string>
<key>CFBundleExecutable</key><string>Grid</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>2</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "build/TK Terminal Grid.app"
