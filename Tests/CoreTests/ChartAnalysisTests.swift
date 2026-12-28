import XCTest
@testable import Core

final class ChartAnalysisTests:XCTestCase{
    func testTrend()throws{
        var sheet=Sheet("回归")
        for (r,x) in [2,4,8,9].enumerated(){
            sheet.set(address(r,0),Cell(String(x)));sheet.set(address(r,1),Cell(String(x*3-5)))
        }
        var plot=Plot(Span(0,0,3,1),.scatter,"趋势")
        plot.header=false;plot.trend=true
        let calc=Calculator(sheet)
        let data=try plot.data(calc)
        let fit=try XCTUnwrap(data.fit(.scatter))
        XCTAssertEqual(fit.slope,3,accuracy:1e-10);XCTAssertEqual(fit.intercept,-5,accuracy:1e-10)
        XCTAssertEqual(try XCTUnwrap(fit.r2),1,accuracy:1e-10)
        XCTAssertEqual(try plot.regressionReport(calc).cells["A5"]?.raw,"2")
        for r in 0...3{sheet.set(address(r,0),Cell("1"))}
        XCTAssertThrowsError(try plot.data(Calculator(sheet)))
    }
    func testMiniCharts()throws{
        var b=Book(),s=Sheet("甲 ' 班")
        s.set("A1",Cell("10"));s.set("B1",Cell("=A1*3"))
        let area=Span(0,0,0,1),calc=Calculator(s)
        try s.addSparks(area,at:0,2,byRow:true,bars:false,calc)
        XCTAssertThrowsError(try s.addSparks(area,at:0,0,byRow:true,bars:true,calc))
        b.sheets=[s]
        let u=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".xlsx")
        defer{try? FileManager.default.removeItem(at:u)}
        try b.write(u)
        var reopened=try Book.read(u).sheets[0]
        reopened.set("A1",Cell("20"))
        XCTAssertEqual(reopened.sparks?["C1"]?.values(Calculator(reopened)),[20,60])
        let data=PlotData(keys:["a","b"],series:["x","y"],values:[[2,0],[6,0]])
        XCTAssertEqual(data.stack(true),[[25,0],[75,0]])
    }
}
