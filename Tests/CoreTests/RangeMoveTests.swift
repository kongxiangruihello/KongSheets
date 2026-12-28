import XCTest
@testable import Core
final class RangeMoveTests:XCTestCase{
    func testReferences()throws{
        var b=Book()
        b.sheets[0].name="甲 班"
        var a=Cell("40",1);a.note="保留批注";b.sheets[0].set("A1",a)
        b.sheets[0].set("B1",Cell("=$A$1+2"))
        b.sheets.append(Sheet("汇总"))
        b.sheets[1].set("A1",Cell("=SUM('甲 班'!A1:B1)"))
        b.sheets[1].set("A2",Cell("=\"A1\""))
        let moved=try b.moving(Span(0,0,0,1),in:0,to:Span(0,1,0,2))
        XCTAssertNil(moved.sheets[0].cells["A1"])
        XCTAssertEqual(moved.sheets[0].cells["B1"],a)
        XCTAssertEqual(moved.sheets[0].cells["C1"]?.raw,"=$B$1+2")
        XCTAssertEqual(moved.sheets[1].cells["A1"]?.raw,"=SUM('甲 班'!B1:C1)")
        XCTAssertEqual(Calculator(moved,1).display("A1"),"82")
        XCTAssertEqual(Calculator(moved,1).display("A2"),"A1")
        XCTAssertThrowsError(try b.moving(Span(0,0,0,0),in:0,to:Span(3,0,3,0)))
    }
    func testCopyAndConstraints()throws{
        var b=Book()
        b.sheets[0].set("B1",Cell("=A1+1"))
        let src=Span(0,1,0,1),dst=Span(1,1,1,1)
        let copy=try b.moving(src,in:0,to:dst,copy:true)
        XCTAssertEqual(copy.sheets[0].cells["B2"]?.raw,"=A2+1")
        XCTAssertEqual(copy.sheets[0].cells["B1"]?.raw,"=A1+1")
        b.sheets[0].rules=[DataRule(dst,options:["甲","乙"])]
        XCTAssertThrowsError(try b.moving(src,in:0,to:dst))
        b.sheets[0].rules=nil
        try b.sheets[0].setProtection(true)
        XCTAssertThrowsError(try b.moving(src,in:0,to:dst))
    }
}
