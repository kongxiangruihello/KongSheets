import XCTest
@testable import Core

final class PerformanceTests:XCTestCase {
    func testBatchDependencies(){
        var b=Book()
        for i in 1...1000 {
            b.sheets[0].set("A\(i)",Cell("1"))
            b.sheets[0].set("B\(i)",Cell("=A\(i)*2"))
        }
        b.sheets[0].set("C1",Cell("=SUM(B1:B1000)"))
        let calc=Calculator(b,0)
        XCTAssertEqual(calc.display("C1"),"2000")
        let before=calc.evaluations
        b.sheets[0].set("A4",Cell("5"))
        b.sheets[0].set("A701",Cell("3"))
        calc.update(b,sheet:0,keys:["A4","A701","A4"])
        XCTAssertEqual(calc.display("C1"),"2012")
        XCTAssertEqual(calc.evaluations-before,3)
        print("Batch recompute verified: 3 of 1001 formulas")
    }
    func testExternalRowsAndFallback()throws{
        var xml=""
        for i in 1...10000 {
            xml+="<row r=\"\(i)\"><c r=\"A\(i)\" t=\"s\"><v>0</v></c><c r=\"B\(i)\"><f>A\(i)+1</f><v>3</v></c></row>"
        }
        let reader=LargeSheet("数据",[Format()],["2"])
        let bytes=Data(xml.utf8)
        XCTAssertTrue(reader.fastRows(bytes,0..<bytes.count))
        XCTAssertEqual(reader.sheet.cells["A3"]?.raw,"2")
        XCTAssertEqual(reader.sheet.cells["B500"]?.raw,"=A500+1")
        let other=LargeSheet("数据",[Format()],["2"])
        let extra=Data((xml+"<row r=\"10001\" hidden=\"1\"><c r=\"A10001\"><v>9</v></c></row>").utf8)
        XCTAssertFalse(other.fastRows(extra,0..<extra.count))
        XCTAssertTrue(other.sheet.cells.isEmpty)
        try other.parse(Data("<worksheet><sheetData>".utf8)+extra+Data("</sheetData></worksheet>".utf8))
        XCTAssertTrue(other.hidden.contains(10000))
        XCTAssertEqual(other.sheet.cells["A10001"]?.raw,"9")
    }
}
