set -euo pipefail
base="$RUNNER_TEMP/legacy"
mkdir -p "$base/Sources/KongSheets" "$base/Tests/CoreTests"
git archive v1.4.2 Package.swift Sources/Core Sources/KongSheetsUpdateKit Sources/KongSheetsUpdater Tests/CoreTests | tar -x -C "$base"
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
echo "Baseline v1.4.2 on this runner"
swift test --package-path "$base" --filter PrintTests.testLargeWorkbook
echo "LEGACY_PATH=$RUNNER_TEMP/legacy.xlsx" >> "$GITHUB_ENV"
