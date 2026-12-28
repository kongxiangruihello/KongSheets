set -euo pipefail
base="$RUNNER_TEMP/legacy"
mkdir -p "$base/Sources/KongSheets" "$base/Tests/CoreTests"
git archive v1.8.0 Package.swift Sources/Core Sources/KongSheetsUpdateKit Sources/KongSheetsUpdater Tests/CoreTests | tar -x -C "$base"
cat > "$base/Sources/KongSheets/main.swift" <<'SWIFT'
import Core
import Foundation
var b=Book()
b.sheets[0].set("A1",Cell("00123",7))
b.sheets[0].set("B1",Cell("87"))
b.sheets[0].set("C1",Cell("=B1+3"))
b.sheets.append(Sheet("第二张表"))
try b.write(URL(fileURLWithPath:CommandLine.arguments[1]))
SWIFT
swift run --package-path "$base" KongSheets "$RUNNER_TEMP/legacy.xlsx"
echo "Baseline v1.8.0 on this runner"
swift test --package-path "$base" --filter PrintTests.testLargeWorkbook
echo "LEGACY_PATH=$RUNNER_TEMP/legacy.xlsx" >> "$GITHUB_ENV"
python3 - "$RUNNER_TEMP/numeric.xlsx" <<'PY'
from zipfile import ZipFile,ZIP_DEFLATED
import sys
ns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"
rel="http://schemas.openxmlformats.org/officeDocument/2006/relationships"
pkg="http://schemas.openxmlformats.org/package/2006/relationships"
with ZipFile(sys.argv[1],'w',ZIP_DEFLATED) as z:
    z.writestr('[Content_Types].xml','<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>')
    z.writestr('_rels/.rels',f'<Relationships xmlns="{pkg}"><Relationship Id="rId1" Type="{rel}/officeDocument" Target="xl/workbook.xml"/></Relationships>')
    z.writestr('xl/workbook.xml',f'<workbook xmlns="{ns}" xmlns:r="{rel}"><sheets><sheet name="数字" sheetId="1" r:id="rId1"/></sheets></workbook>')
    z.writestr('xl/_rels/workbook.xml.rels',f'<Relationships xmlns="{pkg}"><Relationship Id="rId1" Type="{rel}/worksheet" Target="worksheets/sheet1.xml"/></Relationships>')
    rows=[]
    for r in range(10000):
        cells=''.join(f'<c r="{chr(65+c)}{r+1}" t="n"><v>{10*r+c}</v></c>' for c in range(10))
        rows.append(f'<row r="{r+1}">{cells}</row>')
    z.writestr('xl/worksheets/sheet1.xml',f'<worksheet xmlns="{ns}"><sheetData>{"".join(rows)}</sheetData></worksheet>')
PY
cp Tests/CoreTests/ExternalSpeedTests.swift "$base/Tests/CoreTests/"
swift test --package-path "$base" --filter ExternalSpeedTests
