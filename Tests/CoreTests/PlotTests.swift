import XCTest
@testable import Core
final class PlotTests:XCTestCase{
    func testWorkbookCharts()throws{
        var b=Book(),s=Sheet("甲 & 乙")
        for (r,row) in [["年","人数","总计"],["1","10","=B2*2"],["2","25","=B3*2"],["3","5","=B4*2"]].enumerated(){
            for (c,v) in row.enumerated(){s.set(address(r,c),Cell(v))}
        }
        var list=[Plot]()
        for kind in PlotKind.allCases{
            let p=Plot(Span(0,0,3,kind.round ? 1:2),kind,"甲 & 乙 <样本>")
            let d=try p.data(Calculator(s))
            XCTAssertEqual(d.keys,["1","2","3"])
            XCTAssertEqual(d.values[0],[10,25,5])
            let body=p.chartXML(s.name,d)
            _=try XMLDocument(xmlString:body,options:[])
            XCTAssertTrue(body.contains("$B$2:$B$4"))
            list.append(p)
        }
        s.charts=list;b.sheets=[s]
        let u=FileManager.default.temporaryDirectory.appendingPathComponent("charts.xlsx")
        try b.write(u)
        var read=try Book.read(u).sheets[0]
        XCTAssertEqual(read.charts,list)
        read.set("B3",Cell("99"))
        XCTAssertEqual(try list[0].data(Calculator(read)).values[1][1],198)
        try read.shift(rows:true,at:0,delta:1)
        XCTAssertEqual(read.charts?.first?.source.top,1)
    }
    func testRejectedData(){
        var s=Sheet("表")
        let p=Plot(Span(0,0,1,1),.pie,"占比")
        XCTAssertThrowsError(try p.data(Calculator(s)))
        s.set("B2",Cell("-2"))
        XCTAssertThrowsError(try p.data(Calculator(s)))
        s.set("B2",Cell("0"))
        XCTAssertThrowsError(try p.data(Calculator(s)))
    }
}
