import AppKit
import Core
extension Editor{
    func testAnalysis()throws{
        var b=Book(),s=Sheet("课程")
        let rows=[["班级","类别","成绩"],["甲","期中","50"],["甲","期末","80"],["乙","期中","90"],["乙","期末","100"]]
        for (r,line) in rows.enumerated(){for (c,value) in line.enumerated(){s.set(address(r,c),Cell(value))}}
        for r in 1...4{
            s.set(address(r,3),Cell("=C\(r+1)"))
            s.set(address(r,4),Cell("=C\(r+1)"))
        }
        s.set("D1",Cell("数据条"));s.set("E1",Cell("图标"))
        s.set("F2",Cell("=XLOOKUP(80,C2:C5,A2:A5)"))
        b.sheets=[s];change(b,0)
        for i in 0...2{
            grid.select(1,i+2);grid.select(4,i+2,true)
            try analyze(8+i)
        }
        guard calc.display("F2")=="甲",sheet.rules?.count==3 else{throw Failure("lookup or conditional formatting")}
        let data=records
        appendReport(try data.pivot([0],column:1,measure:2,mode:3))
        appendReport(try data.distribution(2,kind:1))
        appendReport(try data.distribution(2,kind:2,bins:5))
        let folder=ProcessInfo.processInfo.environment["RUNNER_TEMP"] ?? FileManager.default.temporaryDirectory.path
        let file=URL(fileURLWithPath:folder).appendingPathComponent("KongSheets-smoke/analysis.xlsx")
        try book.write(file)
        let read=try Book.read(file)
        guard read.sheets[1].cells["D4"]?.raw=="80",try PrintRenderer.make(read,[0,1,2,3]).document.pageCount==6 else{throw Failure("analysis export")}
        change(b,0)
        state.search="期末"
        applyFilters([try RowFilter(2,4,"80"),try RowFilter(2,6,"90")])
        guard state.hidden==[1,3,4] else{throw Failure("compound search filter")}
        state.reset();applyFilters([],enabled:false)
        grid.select(1,0)
        try advancedData(21)
        guard book.sheets.count==2,sheet.cells["C2"]?.raw=="甲",sheet.cells["C3"]?.raw=="乙",book.sheets[0].cells["C5"]?.raw=="100" else{throw Failure("dedup copy")}
        print("Verified combination search and non-destructive deduplication")
        print("Analysis checks passed: pivot, grade chart, histogram, lookup, indicators and six PDF pages")
    }
}
