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
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".xlsx")
        defer{try? FileManager.default.removeItem(at:url)}
        try b.write(url)
        try b.write(url)
        XCTAssertEqual(try Book.read(url).sheets.count,2)
        XCTAssertEqual(Book.table("a,\"b,c\"\r\n\"d\"\"e\",f"),[["a","b,c"],["d\"e","f"]])
    }
}
