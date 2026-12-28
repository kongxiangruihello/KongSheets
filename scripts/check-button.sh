set -euo pipefail
qa="$1"
version="$2"
mkdir -p "$qa/src" "$qa/ui"
cp -R Package.swift Sources Tests "$qa/src/"
cat scripts/UpdateButtonCheck.swift >> "$qa/src/Sources/KongSheets/AppUpdateView.swift"
python3 - "$qa/src/Sources/KongSheets" <<'PY'
import sys,pathlib
folder=pathlib.Path(sys.argv[1])
p=folder/'main.swift'
p.write_text(p.read_text().replace('        AppUpdateInstaller.acknowledgeLaunch()', '''        Task { @MainActor in
            do { try await AppUpdateWindow.shared.testInstallClick() }
            catch { fatalError(error.localizedDescription) }
        }'''))
p=folder/'AppUpdateView.swift'
p.write_text(p.read_text().replace('Storage.root.appendingPathComponent("Updates/last-install.json")','URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true).appendingPathComponent("ui/Updates/last-install.json")'))
PY
swift build --package-path "$qa/src" --product KongSheets
target="$qa/ui/KongSheets.app"
ditto stage/KongSheets.app "$target"
cp "$qa/src/.build/debug/KongSheets" "$target/Contents/MacOS/KongSheets"
plutil -replace CFBundleShortVersionString -string 1.4.1 "$target/Contents/Info.plist"
codesign --force -s - "$target"
chmod 555 "$target"
"$target/Contents/MacOS/KongSheets" "$qa" "$version" &
pid=$!
result="$qa/ui/Updates/last-install.json"
for i in {1..180}; do
  if [[ -s "$result" ]]; then break; fi
  sleep 1
done
test -s "$result"
wait "$pid"
python3 - "$result" "$version" "$qa/saved.xlsx" <<'PY'
import sys,json,zipfile
r=json.load(open(sys.argv[1]))
assert r['status']=='installed' and r['version']==sys.argv[2],r
with zipfile.ZipFile(sys.argv[3]) as f:
    assert any('升级前的内容'.encode() in f.read(n) for n in f.namelist())
print('Verified button to save, exit, helper install and relaunch')
PY
