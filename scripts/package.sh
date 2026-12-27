set -euo pipefail
version=0.1.0
app=stage/KongSheets.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" AppIcon.iconset
swift scripts/icon.swift
for n in 16 32 128 256 512; do
  file="AppIcon.iconset/icon_$n"x"$n"
  sips -z "$n" "$n" icon.png --out "$file.png"
  sips -z "$((n*2))" "$((n*2))" icon.png --out "$file@2x.png"
done
iconutil -c icns AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
for cpu in arm64 x86_64; do
  swift build -c release --arch "$cpu" --product KongSheets
  cp "$(swift build -c release --arch "$cpu" --show-bin-path)/KongSheets" "$cpu"
done
bin="$app/Contents/MacOS/KongSheets"
lipo -create arm64 x86_64 -output "$bin"
lipo "$bin" -verify_arch arm64 x86_64
chmod +x "$bin"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.kongoffice.KongSheets</string>
<key>CFBundleName</key><string>KongSheets</string>
<key>CFBundleExecutable</key><string>KongSheets</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>CFBundleDocumentTypes</key><array><dict>
<key>CFBundleTypeName</key><string>Spreadsheet</string>
<key>CFBundleTypeRole</key><string>Editor</string>
<key>LSHandlerRank</key><string>Alternate</string>
<key>CFBundleTypeExtensions</key><array><string>xlsx</string><string>csv</string></array>
</dict></array>
</dict></plist>
PLIST
plutil -lint "$app/Contents/Info.plist"
find .build/checkouts/ZIPFoundation -maxdepth 1 -iname 'license*' -exec cp {} "$app/Contents/Resources/ZIPFoundation-LICENSE" \;
codesign --force -s - "$app"
codesign --verify --strict --verbose "$app"
echo "Running packaged application smoke on $(uname -m)"
"$bin" --smoke-test
ln -s /Applications stage/Applications
dmg="KongSheets-$version.dmg"
hdiutil create -volname "KongSheets $version" -srcfolder stage -format UDZO "$dmg"
hdiutil verify "$dmg"
shasum -a 256 "$dmg" | tee SHA256SUMS.txt
