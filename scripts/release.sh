set -euo pipefail
tag=v1.10.0
file=KongSheets-1.10.0.dmg
pkg=KongSheets-1.10.0.pkg
if gh release view "$tag" > /dev/null 2>&1; then echo "Version already published"; exit 0; fi
gh release create "$tag" "$file" "$pkg" SHA256SUMS.txt --target "$GITHUB_SHA" --title "KongSheets 1.10.0" --notes-file RELEASE.md --latest
gh release view "$tag" --json url,assets,isDraft,isPrerelease
mkdir verify
gh release download "$tag" --dir verify --pattern "$file" --pattern "$pkg"
(cd verify && shasum -a 256 -c ../SHA256SUMS.txt)
gh api "repos/$GITHUB_REPOSITORY/releases/latest" > latest.json
python3 - <<'PY'
import json,hashlib
r=json.load(open('latest.json'))
assert r['tag_name']=='v1.10.0'
for f in ['KongSheets-1.10.0.dmg','KongSheets-1.10.0.pkg']:
    a=next(a for a in r['assets'] if a['name']==f)
    assert a['digest']=='sha256:'+hashlib.sha256(open(f,'rb').read()).hexdigest()
    print(a['browser_download_url'],a['digest'])
PY
