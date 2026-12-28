import XCTest
@testable import Core
final class AnalysisTests:XCTestCase{
    func sample()->Sheet{
        var s=Sheet("示例")
        for (r,a) in [["班级","组","成绩"],["甲","一","60"],["甲","二","90"],["乙","一","100"],["甲","一","50"],["乙","二","101"],["乙","二","缺考"],["乙","二",""]].enumerated(){s.reportRow(r,a)}
        return s
    }
    func testTables()throws{
        let s=sample(),t=Records(s,Calculator(s))
        let p=try t.pivot([0],column:1,measure:2,mode:3,hidden:[5])
        XCTAssertEqual(p.cells["D4"]?.raw,"75")
        let m=try t.pivot([0,1],column:nil,measure:2,mode:0)
        XCTAssertEqual(["C1","D1","E1"].map{m.cells[$0]?.raw ?? ""},["记录数","数值数","合计"])
        XCTAssertEqual(m.cells["C6"]?.raw,"7")
        XCTAssertEqual(m.cells["D6"]?.raw,"5")
        XCTAssertEqual(m.cells["E6"]?.raw,"401")
        XCTAssertThrowsError(try t.pivot([0],column:0,measure:2,mode:0))
    }
    func testGrades()throws{
        let s=sample(),t=Records(s,Calculator(s))
        let g=try t.distribution(2,kind:1)
        XCTAssertEqual(g.cells["B2"]?.raw,"1")
        XCTAssertEqual(g.cells["B6"]?.raw,"2")
        XCTAssertEqual(g.cells["B7"]?.raw,"4")
        XCTAssertEqual(g.cells["B11"]?.raw,"0.75")
        XCTAssertEqual(g.cells["B12"]?.raw,"0.5")
        XCTAssertEqual(try t.distribution(2,kind:0).cells["B7"]?.raw,"90")
        XCTAssertEqual(try t.distribution(2,kind:2,bins:2).cells["B3"]?.raw,"3")
        XCTAssertEqual(try t.distribution(2,kind:2,bins:1).cells["B2"]?.raw,"5")
    }
    func testCombineAndReview()throws{
        var b=Book(),other=Sheet("新班")
        other.reportRow(0,["成绩","班级","组"]);other.reportRow(1,["80","丙","一"])
        let s=sample(),t=Records(s,Calculator(s))
        b.sheets=[s,other]
        XCTAssertEqual(try b.combined([0,1]).cells["D9"]?.raw,"80")
        XCTAssertEqual(try t.reviewed([0],clean:true,keepLast:false).cells["E2"]?.raw,"60")
        XCTAssertEqual(try t.reviewed([0],clean:true,keepLast:true).cells["E2"]?.raw,"50")
        b.sheets[1].set("A1",Cell("分数"))
        XCTAssertThrowsError(try b.combined([0,1]))
    }
    func testLookup(){
        var s=Sheet("查找")
        for (r,k) in ["10","20","20","30"].enumerated(){s.set(address(r,0),Cell(k));s.set(address(r,1),Cell(String(r+1)))}
        for (f,y) in ["XLOOKUP(20,A1:A4,B1:B4,1/0)":"2","VLOOKUP(22,A1:B4,2,TRUE)":"3","XLOOKUP(20,A1:A4,B1:B4,0,0,-1)":"3","XLOOKUP(15,A1:A4,B1:B4,0,1)":"2","XLOOKUP(99,A1:A4,B1:B4,99)":"99","XLOOKUP(9,A1:A4,B1:B3)":"#VALUE!"]{
            s.set("D1",Cell("="+f));XCTAssertEqual(Calculator(s).display("D1"),y,f)
        }
    }
}
extension AnalysisTests{
    func testTemplates()throws{
        var grade=Templates.make(0),attendance=Templates.make(1),grant=Templates.make(2)
        grade.sheets[0].set("D2",Cell("80"));grade.sheets[0].set("E2",Cell("90"))
        XCTAssertEqual(Calculator(grade,0).display("F2"),"86")
        XCTAssertEqual(Calculator(grade,0).display("G3"),"")
        attendance.sheets[0].set("C2",Cell("迟到"));attendance.sheets[0].set("D2",Cell("请假"))
        XCTAssertEqual(Calculator(attendance,0).display("W2"),"0.5")
        grant.sheets[0].set("E2",Cell("5000"));grant.sheets[0].set("F3",Cell("600"))
        XCTAssertEqual(Calculator(grant,0).display("G3"),"4400")
        var b=Book();b.sheets=[grade,attendance,grant,Templates.make(3)].map{$0.sheets[0]}
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("templates.xlsx")
        try b.write(url)
    }
    func testRefresh()throws{
        let s=sample(),t=Records(s,Calculator(s))
        var b=Book()
        b.sheets=[s,try t.pivot([0],column:1,measure:2,mode:0)]
        b.rename(0,to:"二班")
        b.sheets[0].set("C2",Cell("65"))
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("refresh.xlsx")
        try b.write(url)
        let file=try Book.read(url)
        XCTAssertEqual(try file.sheets[1].pivotSource?.refresh(file).cells["D4"]?.raw,"406")
        b.sheets[0].set("C1",Cell("更名"))
        XCTAssertThrowsError(try b.sheets[1].pivotSource?.refresh(b))
    }
}
