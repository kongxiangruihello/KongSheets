import XCTest
@testable import Core

final class DataManagementTests:XCTestCase{
    func testProtectedWorkbook()throws{
        var b=Book(),open=Cell()
        open.unlocked=true
        b.sheets[0].set("A2",open)
        b.sheets[0].set("B2",Cell("=A2+1"))
        try b.sheets[0].setProtection(true)
        var edit=b
        edit.sheets[0].set("A2",Cell("80"))
        XCTAssertNoThrow(try b.checkProtection(edit))
        XCTAssertEqual(Calculator(edit,0).display("B2"),"81")
        edit.sheets[0].set("B2",Cell())
        XCTAssertThrowsError(try b.checkProtection(edit))
        edit=b;edit.sheets[0].set("C1",Cell("unexpected"))
        XCTAssertThrowsError(try b.checkProtection(edit,key:"C1"))
        let u=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".xlsx")
        defer{try? FileManager.default.removeItem(at:u)}
        try b.write(u)
        var copy=try Book.read(u)
        XCTAssertTrue(copy.sheets[0].locked("B2"))
        XCTAssertFalse(copy.sheets[0].locked("A2"))
        try copy.sheets[0].setProtection(false)
        XCTAssertFalse(copy.sheets[0].locked("B2"))
    }
    func testNumberedLabels()throws{
        var s=Sheet("学生")
        s.set("A1",Cell("第001组"));s.set("A2",Cell("第003组"))
        try s.extendSelection(Span(0,0,1,0),to:6,across:false)
        XCTAssertEqual(s.cells["A7"]?.raw,"第013组")
        s.set("B1",Cell("2026班-009"))
        try s.extendSelection(Span(0,1,0,1),to:3,across:true)
        XCTAssertEqual(s.cells["D1"]?.raw,"2026班-011")
    }
    func testPivotAndOptions()throws{
        var b=Book()
        for (r,row) in [["班级","科目","成绩"],["甲","史","70"],["甲","史","90"],["乙","史","88"]].enumerated(){
            for (c,v) in row.enumerated(){b.sheets[0].set(address(r,c),Cell(v))}
        }
        let t=Records(b.sheets[0],Calculator(b,0))
        XCTAssertEqual(try t.listOptions(Span(1,0,3,0)),["甲","乙"])
        let totals=try t.pivot([0],column:1,measure:2,mode:0)
        var source=try XCTUnwrap(totals.pivotSource)
        source.mode=3
        let means=try source.refresh(b)
        XCTAssertEqual(totals.cells["B4"]?.raw,"248")
        XCTAssertEqual(means.cells["B4"]?.raw,number(248.0/3))
    }
}
