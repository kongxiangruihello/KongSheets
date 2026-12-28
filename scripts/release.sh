set -euo pipefail
tag=v1.4.1
file=KongSheets-1.4.1.dmg
pkg=KongSheets-1.4.1.pkg
if gh release view "$tag" > /dev/null 2>&1; then echo "Version already published"; exit 0; fi
# The preceding release may still be running when this patch is built.
if [[ -n "${GITHUB_ACTIONS:-}" ]]; then
  for i in {1..60}; do
    state=$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/52297988890" --jq .status)
    if [[ "$state" == completed ]]; then break; fi
    sleep 20
  done
  [[ "$state" == completed ]] || exit 1
fi
gh release create "$tag" "$file" "$pkg" SHA256SUMS.txt --target "$GITHUB_SHA" --title "KongSheets 1.4.1" --notes-file RELEASE.md --latest
gh release view "$tag" --json url,assets,isDraft,isPrerelease
mkdir verify
gh release download "$tag" --dir verify --pattern "$file" --pattern "$pkg"
(cd verify && shasum -a 256 -c ../SHA256SUMS.txt)
gh api "repos/$GITHUB_REPOSITORY/releases/latest" > latest.json
python3 - <<'PY'
import json,hashlib
r=json.load(open('latest.json'))
assert r['tag_name']=='v1.4.1'
for f in ['KongSheets-1.4.1.dmg','KongSheets-1.4.1.pkg']:
    a=next(a for a in r['assets'] if a['name']==f)
    assert a['digest']=='sha256:'+hashlib.sha256(open(f,'rb').read()).hexdigest()
    print(a['browser_download_url'],a['digest'])
PY
