import XCTest
@testable import Core

final class StatisticalLinkTests:XCTestCase {
    func sample(_ cumulative:Bool=false)throws->Book{
        var s=Sheet("原始表")
        for (i,v) in ["成绩","80","90","80"].enumerated(){s.set(address(i,1),Cell(v))}
        var b=Book()
        b.sheets=[s,try Records(s,Calculator(s)).linkedChart(1,cumulative:cumulative)]
        return b
    }
    func testRenameRefreshAndReopen()throws{
        var b=try sample()
        let id=try XCTUnwrap(b.sheets[1].charts?.first?.id)
        b.sheets[1].charts?[0].title="期末分析"
        b.sheets[1].charts?[0].customColors=[0:"176856"]
        b.sheets[1].set("F2",Cell("保留"))
        b.rename(0,to:"期末")
        b.sheets[0].set("B5",Cell("95"))
        let plan=try b.refreshingChart(on:1,id:id)
        XCTAssertEqual(plan.oldRows,2)
        XCTAssertEqual(plan.newRows,3)
        XCTAssertEqual(plan.book.sheets[1].cells["D2"]?.raw,"2")
        XCTAssertEqual(plan.book.sheets[1].cells["C4"]?.raw,"100")
        XCTAssertNil(b.sheets[1].cells["C4"])
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".xlsx")
        defer{try? FileManager.default.removeItem(at:url)}
        try plan.book.write(url)
        var next=try Book.read(url)
        next.sheets[0].cells["B5"]=nil
        let report=try next.refreshingChart(on:1,id:id).book.sheets[1]
        XCTAssertNil(report.cells["D4"])
        XCTAssertEqual(report.cells["F2"]?.raw,"保留")
        XCTAssertEqual(report.charts?.first?.customColors,[0:"176856"])
        XCTAssertEqual(report.charts?.first?.title,"期末分析")
        XCTAssertEqual(report.charts?.first?.statisticalLink?.sheetName,"期末")
    }
    func testSnapshotAndReconnection()throws{
        var b=try sample(true)
        let t=Records(b.sheets[0],Calculator(b,0))
        XCTAssertNil(try t.linkedChart(1,cumulative:true,filtered:true).charts?.first?.statisticalLink)
        XCTAssertNil(try t.linkedChart(1,cumulative:true,hidden:[3]).charts?.first?.statisticalLink)
        b.sheets[1]=try t.statisticalChart(1,cumulative:true)
        let id=try XCTUnwrap(b.sheets[1].charts?.first?.id)
        let next=try b.linkingChart(on:1,id:id,source:0,column:1,cumulative:true)
        XCTAssertEqual(try next.refreshingChart(on:1,id:id).changed,0)
        b.sheets[0].set("B5",Cell("92"))
        XCTAssertThrowsError(try b.linkingChart(on:1,id:id,source:0,column:1,cumulative:true))
    }
    func testConflicts()throws{
        var b=try sample()
        let id=try XCTUnwrap(b.sheets[1].charts?.first?.id)
        b.sheets[0].set("B5",Cell("92"))
        b.sheets[1].set("D4",Cell("备注"))
        XCTAssertThrowsError(try b.refreshingChart(on:1,id:id))
        b.sheets[1].cells["D4"]=nil
        b.sheets[0].set("C1",Cell("成绩"))
        XCTAssertThrowsError(try b.refreshingChart(on:1,id:id))
        b.sheets[0].cells["C1"]=nil
        b.sheets[1].set("D2",Cell("99"))
        XCTAssertThrowsError(try b.refreshingChart(on:1,id:id))
    }
}
