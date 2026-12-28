import XCTest
@testable import Core

final class ExternalSpeedTests:XCTestCase {
    func testNumericWorkbook()throws{
        guard let temp=ProcessInfo.processInfo.environment["RUNNER_TEMP"] else{throw XCTSkip("CI fixture")}
        let path=URL(fileURLWithPath:temp).appendingPathComponent("numeric.xlsx")
        guard FileManager.default.fileExists(atPath:path.path) else{throw XCTSkip("Run scripts/legacy.sh")}
        var elapsed=[Double]()
        for _ in 0..<3{
            let start=ProcessInfo.processInfo.systemUptime
            let b=try Book.read(path)
            elapsed.append(ProcessInfo.processInfo.systemUptime-start)
            XCTAssertEqual(b.sheets[0].cells.count,100000)
            for r in 0..<10000{for c in 0..<10{
                guard b.sheets[0].cells[address(r,c)]?.raw==String(r*10+c) else{return XCTFail("Data mismatch")}
            }}
        }
        print("Numeric XLSX 100000 cells open median seconds \(elapsed.sorted()[1]) samples \(elapsed)")
    }
}
