import XCTest
@testable import Core

final class SearchTests:XCTestCase {
    func fixture()->Book{
        var b=Book()
        var v=Cell("Abc")
        v.note="上课\n请假"
        b.sheets[0].cells=["A1":v,"A2":Cell("abc123"),"B1":Cell("=40+50"),"C2":Cell("abc")]
        b.sheets.append(Sheet("其他班"))
        b.sheets[1].set("D4",Cell("ABC"))
        return b
    }
    func testFieldsAndOrdering()throws{
        let b=fixture()
        XCTAssertEqual(WorkbookSearch("abc",field:.original).matches(in:b).map{$0.key},["A1","A2","C2","D4"])
        XCTAssertEqual(WorkbookSearch("abc",field:.constants,exact:true,caseSensitive:true).matches(in:b).map{$0.key},["C2"])
        XCTAssertEqual(WorkbookSearch("abc",field:.constants).matches(in:b,sheet:0,excluding:[1]).map{$0.key},["A1"])
        XCTAssertEqual(WorkbookSearch("40",field:.formulas).matches(in:b).map{$0.key},["B1"])
        XCTAssertTrue(WorkbookSearch("40",field:.constants).matches(in:b).isEmpty)
        let q=WorkbookSearch("90",field:.values,exact:true)
        XCTAssertEqual(q.matches(in:b).map{$0.key},["B1"])
        XCTAssertThrowsError(try q.applying(q.matches(in:b),to:b,with:"99"))
    }
    func testNotes()throws{
        let b=fixture(),q=WorkbookSearch("请假",field:.notes)
        let result=try q.applying(q.matches(in:b),to:b,with:"补课")
        XCTAssertEqual(result.sheets[0].cells["A1"]?.note,"上课\n补课")
        XCTAssertEqual(result.sheets[0].cells["A1"]?.raw,"Abc")
        XCTAssertEqual(b.sheets[0].cells["A1"]?.note,"上课\n请假")
    }
    func testProtectedReplacement()throws{
        var b=fixture()
        let q=WorkbookSearch("abc",field:.constants)
        let changed=try q.applying(q.matches(in:b),to:b,with:"课程")
        XCTAssertEqual(changed.sheets[0].cells["A2"]?.raw,"课程123")
        XCTAssertEqual(changed.sheets[1].cells["D4"]?.raw,"课程")
        XCTAssertThrowsError(try q.applying(q.matches(in:b),to:b,with:"=2"))
        try b.sheets[1].setProtection(true)
        XCTAssertThrowsError(try q.applying(q.matches(in:b),to:b,with:"课程"))
        XCTAssertEqual(b.sheets[0].cells["A1"]?.raw,"Abc")
    }
}
