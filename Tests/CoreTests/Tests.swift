import XCTest
@testable import Core
final class Tests:XCTestCase {
    func testMath() throws {
        var s=Sheet("成绩")
        s.cells=["A1":Cell("3"),"A2":Cell("5"),"B1":Cell("=SUM(A1:A2)*2+1"),"C1":Cell("=C1"),"D1":Cell("=1/0")]
        let c=Calculator(s)
        XCTAssertEqual(c.display("B1"),"17")
        XCTAssertEqual(c.display("C1"),"#CYCLE!")
        XCTAssertEqual(c.display("D1"),"#DIV/0!")
        try s.shift(rows:true,at:0,delta:1)
        XCTAssertEqual(Calculator(s).display("B2"),"17")
    }
    func testFiles() throws {
        var b=Book()
        b.sheets[0].cells=["A1":Cell("00123",7),"Z5":Cell(" 孔 & <文> "),"AB2":Cell("=SUM(A1:A5)")]
        b.sheets.append(Sheet("考勤"))
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent("KongSheetsTests-"+UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let url=folder.appendingPathComponent("roundtrip.xlsx")
        defer{try? FileManager.default.removeItem(at:folder)}
        XCTAssertNoThrow(try b.write(url),"initial save")
        XCTAssertEqual(try Book.read(url).sheets[0].cells,b.sheets[0].cells)
        b.sheets[1].set("C3",Cell("第二次写入"))
        XCTAssertNoThrow(try b.write(url),"replace existing workbook")
        XCTAssertEqual(try Book.read(url).sheets[1].cells,b.sheets[1].cells)
        XCTAssertEqual(try Book.read(url).sheets.count,2)
        XCTAssertEqual(Book.table("a,\"b,c\"\r\n\"d\"\"e\",f"),[["a","b,c"],["d\"e","f"]])
    }
    func testEditing()throws{
        var s=Sheet("教学")
        s.set("A1",Cell("2"));s.set("A2",Cell("4"));s.set("B1",Cell("=A1+$A$1"))
        try s.fill(Span(0,0,2,0),across:false,series:true)
        try s.fill(Span(0,1,2,1),across:false,series:false)
        XCTAssertEqual(s.cells["B3"]?.raw,"=A3+$A$1")
        XCTAssertEqual(Calculator(s).display("B3"),"8")
        XCTAssertThrowsError(try s.merge(Span(0,0,1,1)))
        try s.merge(Span(4,0,4,2))
        s.geometry.widths[0]=154;s.geometry.heights[4]=42;s.geometry.freezeRow=true;s.geometry.freezeCol=true
        var v=Cell("0.875",3);v.face="Songti SC";v.ink="336699";v.size=18;v.kind=10;v.border=true;v.fill="FFEEEE"
        XCTAssertEqual(v.formatted(v.raw),"87.50%")
        s.set("C6",v);v.kind=14;XCTAssertEqual(v.formatted("25569"),"1970-01-01")
        var b=Book();b.sheets=[s]
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("styles-roundtrip.xlsx")
        try b.write(url)
        let a=try Book.read(url).sheets[0]
        XCTAssertEqual(a.geometry,s.geometry);XCTAssertEqual(a.cells,s.cells)
    }
    func testLegacyFile()throws{
        guard let path=ProcessInfo.processInfo.environment["LEGACY_PATH"] else{throw XCTSkip("Run scripts/legacy.sh for 0.1.0 integration")}
        let b=try Book.read(URL(fileURLWithPath:path))
        XCTAssertEqual(b.sheets[0].cells["A1"],Cell("00123",7))
        XCTAssertEqual(Calculator(b.sheets[0]).display("C1"),"90")
        XCTAssertEqual(b.sheets.last?.name,"第二张表")
        try b.write(URL(fileURLWithPath:path+".new.xlsx"))
    }
}
