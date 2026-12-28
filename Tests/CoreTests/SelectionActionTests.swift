import XCTest
@testable import Core

final class SelectionActionTests:XCTestCase {
    func testFillStopsAtExistingData()throws{
        var sheet=Sheet("出勤")
        sheet.cells=["A1":Cell("甲"),"A2":Cell("乙"),"A3":Cell("丙"),"A4":Cell("丁"),"B1":Cell("学号009"),"B4":Cell("保留")]
        let seed=Span(0,1,0,1)
        let end=try sheet.adjacentFillEnd(seed)
        XCTAssertEqual(end,2)
        try sheet.extendSelection(seed,to:end,across:false)
        XCTAssertEqual(sheet.cells["B3"]?.raw,"学号011")
        XCTAssertEqual(sheet.cells["B4"]?.raw,"保留")
        XCTAssertThrowsError(try sheet.adjacentFillEnd(seed))
    }
    func testStatsAndRoundTrip()throws{
        var book=Book()
        book.sheets[0].cells=["A1":Cell("3"),"B1":Cell("9"),"A2":Cell("5"),"B2":Cell("7")]
        let area=Span(0,0,1,1)
        for (stat,want) in zip(QuickStatistic.allCases,["12","6","2","9","3"]){
            var s=book.sheets[0]
            _=try s.summarize(area,byColumn:false,using:stat)
            XCTAssertEqual(Calculator(s).display("C1"),want)
        }
        _=try book.sheets[0].summarize(area,byColumn:true,using:.sum)
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".xlsx")
        defer{try? FileManager.default.removeItem(at:url)}
        try book.write(url)
        let reopened=try Book.read(url)
        XCTAssertEqual(Calculator(reopened,0).display("B3"),"16")
    }
    func testNoPartialOverwrite()throws{
        var sheet=Sheet("成绩")
        sheet.cells=["A1":Cell("3"),"B1":Cell("4"),"B2":Cell("原文")]
        let prior=sheet.cells
        XCTAssertThrowsError(try sheet.summarize(Span(0,0,0,1),byColumn:true,using:.average))
        XCTAssertEqual(sheet.cells,prior)
        var v=Cell("=A1+B1");v.note="核对";v.link="https://example.org"
        let styled=QuickFormat.total.apply(v)
        XCTAssertEqual(styled.raw,v.raw)
        XCTAssertEqual(styled.link,v.link)
        XCTAssertEqual(styled.note,v.note)
    }
    func testShiftBlock()throws{
        var sheet=Sheet("成绩")
        sheet.cells=["A1":Cell("=$D$1"),"B1":Cell("4"),"C1":Cell("5"),"D1":Cell("6")]
        sheet.geometry.widths[3]=133
        try sheet.shift(rows:false,at:1,delta:-2)
        XCTAssertEqual(sheet.cells["A1"]?.raw,"=$B$1")
        XCTAssertEqual(sheet.cells["B1"]?.raw,"6")
        XCTAssertEqual(sheet.geometry.widths[1],133)
        let prior=sheet.cells
        XCTAssertThrowsError(try sheet.shift(rows:false,at:1,delta:-2))
        XCTAssertEqual(sheet.cells,prior)
    }
}
