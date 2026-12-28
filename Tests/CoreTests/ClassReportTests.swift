import XCTest
@testable import Core

final class ClassReportTests:XCTestCase {
    func sample()->Records {
        var s=Sheet("成绩")
        let lines=[["班级","学号","成绩"],["A","甲","65"],["A","乙","85"],["B","丙","55"],["B","丁","=45+50"],["A","戊",""],["B","己","101"],["B","庚","缺考"]]
        for (r,items) in lines.enumerated(){for (c,v) in items.enumerated(){s.set(address(r,c),Cell(v))}}
        return Records(s,Calculator(s))
    }
    func testFilter(){
        let t=sample()
        do{
            let interval=try [RowFilter(2,4,"65"),RowFilter(2,5,"90")]
            XCTAssertEqual(t.filtered(interval),[3,4,5,6,7])
            XCTAssertEqual(t.filtered(interval,search:"乙"),[1,3,4,5,6,7])
            XCTAssertEqual(t.filtered(try [RowFilter(1,1,"甲"),RowFilter(1,1,"丁")],any:true),[2,3,5,6,7])
            XCTAssertEqual(t.filtered([],search:"缺考"),[1,2,3,4,5,6])
        }catch{XCTFail(error.localizedDescription)}
    }
    func testGrades()throws{
        let t=sample()
        let s=try t.gradeComparison(score:2,group:0,pass:65,excellent:85)
        XCTAssertEqual(s.cells["B4"]?.raw,"4")
        XCTAssertEqual(s.cells["C4"]?.raw,"75")
        XCTAssertEqual(s.cells["E4"]?.raw,"0.75")
        XCTAssertEqual(s.cells["G4"]?.raw,"0.5")
        XCTAssertEqual(s.cells["H4"]?.raw,"1")
        XCTAssertEqual(s.cells["I4"]?.raw,"2")
        XCTAssertThrowsError(try t.gradeComparison(score:2,group:0,pass:90,excellent:80))
        let visible=try t.gradeComparison(score:2,group:nil,pass:60,excellent:90,hidden:[3])
        XCTAssertEqual(visible.cells["B2"]?.raw,"3")
        XCTAssertEqual(visible.cells["E2"]?.raw,"1")
        var b=Book();b.sheets=[s]
        let u=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".xlsx")
        defer{try? FileManager.default.removeItem(at:u)}
        try b.write(u)
        XCTAssertEqual(try Book.read(u).sheets[0].cells["E4"]?.kind,10)
    }
    func testOutliersAndPivotSwap()throws{
        var s=Sheet("测试")
        for (i,v) in ["1","2","3","4","100"].enumerated(){s.set(address(i,0),Cell(v))}
        let bounds=try Records(s,Calculator(s)).outlierBounds(Span(0,0,4,0))
        XCTAssertEqual(bounds.0,-1);XCTAssertEqual(bounds.1,7)
        let t=sample()
        let original=try t.pivot([0],column:1,measure:2,mode:1)
        var source=try XCTUnwrap(original.pivotSource)
        source.groups=[1];source.column=0
        var b=Book();b.sheets=[t.sheet]
        XCTAssertEqual(try source.refresh(b).cells["A1"]?.raw,"学号 / 班级")
    }
}
