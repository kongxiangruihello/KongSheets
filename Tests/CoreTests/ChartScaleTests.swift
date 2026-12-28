import XCTest
@testable import Core

final class ChartScaleTests:XCTestCase {
    func testScaleAndColors()throws{
        XCTAssertThrowsError(try ChartScale(0,100,0))
        XCTAssertThrowsError(try ChartScale(0,100,30))
        XCTAssertThrowsError(try ChartScale(0,100,1))
        let scale=try ChartScale(0,1,0.1)
        XCTAssertEqual(scale.divisions,10)
        var p=Plot(Span(0,0,2,0),.line,"温度")
        var s=Sheet("样例")
        s.cells=["A1":Cell("温度"),"A2":Cell("65"),"A3":Cell("91")]
        p.valueScale=try ChartScale(60,100,10)
        XCTAssertNoThrow(try p.data(Calculator(s)))
        p.kind = .column
        XCTAssertThrowsError(try p.data(Calculator(s)))
        p.valueScale=nil;p.customColors=[0:"red"]
        XCTAssertThrowsError(try p.validate())
        p.customColors=[0:"881144"]
        XCTAssertEqual(p.colors[0],"881144")
        XCTAssertEqual(p.colors[1],p.theme.colors[1])
    }
    func testDistribution()throws{
        var sheet=Sheet("分数")
        for (i,v) in ["成绩","80","50","80","90","缺考","30"].enumerated(){sheet.set(address(i,0),Cell(v))}
        let t=Records(sheet,Calculator(sheet))
        let empirical=try t.statisticalChart(0,cumulative:true,hidden:[6])
        let values=try XCTUnwrap(empirical.charts?.first).data(Calculator(empirical))
        XCTAssertEqual(values.values[0],[0,25,25,75,75,100])
        let pareto=try t.statisticalChart(0,cumulative:false,hidden:[5,6])
        XCTAssertEqual(pareto.cells["A2"]?.raw,"80")
        XCTAssertEqual(pareto.cells["B2"]?.raw,"50")
        XCTAssertEqual(pareto.cells["C4"]?.raw,"100")
        XCTAssertEqual(pareto.cells["D2"]?.raw,"2")
        XCTAssertThrowsError(try t.statisticalChart(0,cumulative:true,hidden:[2,4,6]))
    }
}
