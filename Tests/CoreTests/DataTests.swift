import XCTest
@testable import Core
final class DataTests:XCTestCase{
    func testRecords()throws{
        var s=Sheet("成绩")
        let rows=[["组","分数","编号","计算"],["甲","70","01","=B2*2"],["乙","90","02","=B3*2"],["甲","85","01","=B4*2"]]
        for (r,row) in rows.enumerated(){for (c,x) in row.enumerated(){s.set(address(r,c),Cell(x))}}
        let data=Records(s,Calculator(s))
        let order=data.order([SortField(0),SortField(1,false)])
        XCTAssertTrue(order.firstIndex(of:3)! < order.firstIndex(of:1)!)
        let sorted=try data.reordered(data.order([SortField(1,false)]))
        XCTAssertEqual(sorted.cells["C2"]?.raw,"02")
        XCTAssertEqual(sorted.cells["D2"]?.raw,"=B2*2")
        XCTAssertEqual(Calculator(sorted).display("D2"),"180")
        XCTAssertEqual(data.duplicates([2]),[3])
        XCTAssertNil(try data.reordered([1,2]).cells["B4"])
        let hidden=try data.filtered([RowFilter(0,1,"甲"),RowFilter(1,4,"80")])
        XCTAssertEqual(hidden,Set([1,2]))
        XCTAssertEqual(data.summary(group:0,measure:1,hidden:hidden).cells["D2"]?.raw,"85")
        XCTAssertTrue(try RowFilter(0,8,"2025-01-01").includes("2024/02/29"))
        XCTAssertThrowsError(try RowFilter(0,8,"2025-02-29"))
    }
    func testRules()throws{
        var b=Book(),s=Sheet("成绩")
        let list=DataRule(Span(1,0,10,0),options:["请假","出勤"])
        let range=DataRule(Span(1,1,10,1),low:0,high:100)
        let color=DataRule(Span(1,1,10,1),low:60,color:"FFDAD6",op:"lessThan")
        XCTAssertTrue(color.matches("55"));XCTAssertFalse(color.matches("60"))
        XCTAssertFalse(range.accepts("102"));XCTAssertTrue(list.accepts("出勤"))
        s.rules=[list,range,color];s.set("A2",Cell("错误"))
        XCTAssertThrowsError(try s.validChanges(from:Sheet("原表")))
        s.set("A2",Cell("请假"));b.sheets=[s]
        let u=FileManager.default.temporaryDirectory.appendingPathComponent("DataRules.xlsx")
        try b.write(u);XCTAssertEqual(try Book.read(u).sheets[0].orderedRules,[color,list,range])
    }
    func testSplit()throws{
        var s=Sheet("表")
        s.set("A1",Cell("\"甲,乙\",001"));s.set("B1",Cell("原件"))
        XCTAssertThrowsError(try s.split(Span(0,0,0,0),by:","))
        s.set("B1",Cell())
        try s.split(Span(0,0,0,0),by:",")
        XCTAssertEqual(s.cells["A1"]?.raw,"甲,乙");XCTAssertEqual(s.cells["B1"]?.raw,"001")
    }
}
