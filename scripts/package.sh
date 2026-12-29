set -euo pipefail
version=1.10.0
app=stage/KongSheets.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" AppIcon.iconset
swift scripts/icon.swift
for n in 16 32 128 256 512; do
  file="AppIcon.iconset/icon_$n"x"$n"
  sips -z "$n" "$n" icon.png --out "$file.png"
  sips -z "$((n*2))" "$((n*2))" icon.png --out "$file@2x.png"
done
iconutil -c icns AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
iconutil -c iconset "$app/Contents/Resources/AppIcon.icns" -o checked.iconset
for n in 16 32 128 256 512; do
  test -s "checked.iconset/icon_${n}x${n}.png"
  test -s "checked.iconset/icon_${n}x${n}@2x.png"
done
echo "Verified ten AppIcon sizes"
for cpu in arm64 x86_64; do
  swift build -c release --arch "$cpu" --product KongSheets
  swift build -c release --arch "$cpu" --product KongSheetsUpdater
  cp "$(swift build -c release --arch "$cpu" --show-bin-path)/KongSheetsUpdater" "helper-$cpu"
  cp "$(swift build -c release --arch "$cpu" --show-bin-path)/KongSheets" "$cpu"
done
mkdir -p "$app/Contents/Helpers"
helper="$app/Contents/Helpers/KongSheetsUpdater"
lipo -create helper-arm64 helper-x86_64 -output "$helper"
lipo "$helper" -verify_arch arm64 x86_64
chmod +x "$helper"
codesign --force -s - "$helper"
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
<key>CFBundleVersion</key><string>24</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>CFBundleDocumentTypes</key><array><dict>
<key>CFBundleTypeName</key><string>Spreadsheet</string>
<key>CFBundleTypeRole</key><string>Editor</string>
<key>LSHandlerRank</key><string>Alternate</string>
<key>CFBundleTypeExtensions</key><array><string>xlsx</string><string>csv</string><string>tsv</string></array>
</dict></array>
</dict></plist>
PLIST
plutil -lint "$app/Contents/Info.plist"
find .build/checkouts/ZIPFoundation -maxdepth 1 -iname 'license*' -exec cp {} "$app/Contents/Resources/ZIPFoundation-LICENSE" \;
codesign --force -s - "$app"
codesign --verify --deep --strict --verbose "$app"
echo "Running packaged application smoke on $(uname -m)"
"$bin" --smoke-test
pkg="KongSheets-$version.pkg"
mkdir payload
ditto "$app" payload/KongSheets.app
pkgbuild --analyze --root payload components.plist
/usr/libexec/PlistBuddy -c 'Set :0:BundleIsRelocatable false' components.plist
pkgbuild --root payload --component-plist components.plist --identifier com.kongoffice.KongSheets.pkg --version "$version" --install-location /Applications "$pkg"
pkgutil --expand-full "$pkg" expanded
installed="$(find expanded -type d -name KongSheets.app -print -quit)"
test -n "$installed"
codesign --verify --strict --verbose "$installed"
cmp "$bin" "$installed/Contents/MacOS/KongSheets"
cmp "$app/Contents/Resources/AppIcon.icns" "$installed/Contents/Resources/AppIcon.icns"
test "$(plutil -extract CFBundleShortVersionString raw "$installed/Contents/Info.plist")" = "$version"
if [[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]]; then
  test ! -e /Applications/KongSheets.app
  sudo /usr/sbin/installer -verboseR -pkg "$PWD/$pkg" -target / | tee install.log
  grep -E 'installer:%|installer:PHASE:' install.log
  cmp "$bin" /Applications/KongSheets.app/Contents/MacOS/KongSheets
  /Applications/KongSheets.app/Contents/MacOS/KongSheets --smoke-test
fi
cp "$pkg" stage/
ln -s /Applications stage/Applications
dmg="KongSheets-$version.dmg"
hdiutil create -volname "KongSheets $version" -srcfolder stage -format UDZO "$dmg"
hdiutil verify "$dmg"
shasum -a 256 "$dmg" "$pkg" | tee SHA256SUMS.txt
if [[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]]; then
  qa="$(mktemp -d "$RUNNER_TEMP/KongSheetsQA.XXXXXX")"
  cp "$dmg" "$qa/test.dmg"
  curl -fsSL --retry 3 https://github.com/kongxiangruihello/KongSheets/releases/download/v1.9.0/KongSheets-1.9.0.dmg -o "$qa/previous.dmg"
  echo "111dfcca8b6a6cec9f00bfaa14e58a28e2f60872a1571974bd66c04b2da06741  $qa/previous.dmg" | shasum -a 256 -c -
  mkdir "$qa/mount"
  hdiutil attach -readonly -nobrowse -mountpoint "$qa/mount" "$qa/previous.dmg"
  ditto "$qa/mount/KongSheets.app" "$qa/KongSheets.app"
  hdiutil detach "$qa/mount"
  swiftc -parse-as-library Sources/KongSheetsUpdateKit/UpdateInstallCore.swift Sources/KongSheets/AppUpdate.swift Sources/KongSheets/AppUpdateInstaller.swift scripts/UpgradeCheck.swift -o "$qa/check"
  "$qa/check" "$qa" "$version"
  result="$qa/Updates/last-install.json"
  for i in {1..150}; do
    if [[ -s "$result" ]]; then break; fi
    sleep 1
  done
  python3 - "$result" "$version" <<'PY'
import sys,json
from pathlib import Path
from urllib.parse import urlsplit,unquote
r=json.load(open(sys.argv[1]))
print(r['message'])
assert r['status']=='installed' and r['version']==sys.argv[2] and r['previousVersion']=='1.9.0'
assert Path(unquote(urlsplit(r['backup']).path)).is_dir()
print('Isolated DMG upgrade, helper relaunch and retained backup verified')
PY
  bash scripts/check-button.sh "$qa" "$version"
fi
