import XCTest
@testable import Core
final class PrintTests:XCTestCase{
    func testPagePlan()throws{
        var s=Sheet("成绩 & 统计")
        s.set("A1",Cell("学号"));s.set("L100",Cell("总评"))
        var p=PrintLayout();p.repeatTop=true;p.rowBreaks=[12];p.columnBreaks=[3];p.fit=0
        let plan=try PagePlan(s,p)
        XCTAssertEqual(plan.pages.first?.rows,Array(0..<12))
        XCTAssertEqual(plan.pages.first?.columns,[0,1,2])
        XCTAssertTrue(plan.pages.allSatisfy{$0.rows.first==0})
        p.fit=2;XCTAssertEqual(try PagePlan(s,p).pages.count,1)
        p.fit=1;p.area=Span(1,1,49,8);p.paper=1;p.landscape=true;p.left=19;p.header="教学 · &A";s.printing=p
        var b=Book();b.sheets=[s]
        let u=FileManager.default.temporaryDirectory.appendingPathComponent("page-test.xlsx")
        try b.write(u)
        XCTAssertEqual(try Book.read(u).sheets[0].printing,p)
        try s.shift(rows:true,at:0,delta:1)
        XCTAssertEqual(s.printing?.area?.top,2)
        XCTAssertEqual(s.printing?.rowBreaks,[13])
        p.paper=2;p.left=100;p.right=100;p.landscape=false
        XCTAssertThrowsError(try PagePlan(s,p))
    }
    func testLargeWorkbook()throws{
        var b=Book()
        for r in 0..<10000{for c in 0..<10{b.sheets[0].set(address(r,c),Cell(String(r*10+c)))}}
        b.sheets[0].set("B5",Cell("合计 < & > 中英文",1))
        b.sheets[0].set("A6",Cell("=A1+B1"))
        b.sheets[0].geometry.heights[4]=56
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("large-check.xlsx")
        let start=Date()
        try b.write(url)
        let saved=Date(),read=try Book.read(url)
        XCTAssertEqual(read.sheets[0].cells,b.sheets[0].cells)
        print("large workbook 100000 cells, save with verification \(saved.timeIntervalSince(start)), open \(Date().timeIntervalSince(saved))")
    }
}
