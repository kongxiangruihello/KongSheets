import XCTest
@testable import Core
final class SmartTests:XCTestCase{
    func testTranslation()throws{
        let v=Cell(#"=IF(A1="B2",'Test 1'!$B3+C$1,$D$4)"#)
        XCTAssertEqual(try v.translated(2,3).raw,#"=IF(D3="B2",'Test 1'!$B5+F$1,$D$4)"#)
        XCTAssertThrowsError(try v.translated(-1,0))
        XCTAssertEqual(try Cell("=S1!A1").translated(1,0).raw,"=S1!A2")
    }
    func testDrag()throws{
        var s=Sheet("数据")
        s.set("A1",Cell("001"));s.set("B1",Cell("2028-02-28"));s.set("C1",Cell("=A1+$A$1"))
        try s.extendSelection(Span(0,0,0,2),to:2,across:false)
        XCTAssertEqual(s.cells["A3"]?.raw,"003")
        XCTAssertEqual(s.cells["B2"]?.raw,"2028-02-29")
        XCTAssertEqual(s.cells["C3"]?.raw,"=A3+$A$1")
        s.set("A1",Cell("4"));s.set("B1",Cell("7"))
        try s.extendSelection(Span(0,0,0,1),to:4,across:true)
        XCTAssertEqual(s.cells["E1"]?.raw,"16")
    }
    func testNotesAndCopies()throws{
        var b=Book(),s=Sheet("班级")
        var v=Cell();v.note="复核 & 订正\n第二行"
        s.set("B2",v);s.tabColor="176A51";s.printing=PrintLayout()
        s.set("A2",Cell("='班级'!B2"));b.sheets=[s];b.duplicate(0)
        XCTAssertEqual(b.sheets[1].cells["A2"]?.raw,"='班级 副本1'!B2")
        let u=FileManager.default.temporaryDirectory.appendingPathComponent("notes-check.xlsx")
        try b.write(u)
        XCTAssertEqual(try Book.read(u).sheets[1].cells["B2"]?.note,v.note)
    }
}
