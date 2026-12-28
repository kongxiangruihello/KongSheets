import AppKit
import Core
extension Editor{
    func testFidelity()throws{
        let root=ProcessInfo.processInfo.environment["RUNNER_TEMP"] ?? FileManager.default.temporaryDirectory.path
        let base=URL(fileURLWithPath:root).appendingPathComponent("KongSheets-smoke")
        let board=NSPasteboard.withUniqueName()
        defer{board.releaseGlobally()}
        var sample=Book()
        sample.sheets[0].set("A1",Cell("一"));sample.sheets[0].set("C3",Cell("三"))
        change(sample,0);grid.select(0,0);grid.select(2,2,false,true)
        guard copyCells(board:board),board.string(forType:.string)=="一\n三" else{throw Failure("multiple selection")}
        grid.select(2,3);layoutAction(6)
        guard sheet.geometry.fixedCols==3,sheet.geometry.fixedRows==2 else{throw Failure("freeze selection")}
        grid.select(2,2);layoutAction(8)
        guard sheet.geometry.hiddenRows.contains(2),grid.r != 2 else{throw Failure("hide selection")}
        layoutAction(10)
        var merged=Book()
        merged.sheets[0].geometry.merges=(0..<1000).map{Span($0*3,1,$0*3+1,2)}+[Span(4000,3,7000,4)]
        change(merged,0)
        guard grid.span(2998,2)==Span(2997,1,2998,2), grid.span(6100,4)==Span(4000,3,7000,4) else{throw Failure("merge block index")}
        change(sample,0)
        guard grid.span(2998,2)==Span(2998,2,2998,2) else{throw Failure("stale merge index")}
        print("Verified merge index with 1001 ranges and sheet replacement")
        let source=base.appendingPathComponent("external-style.xlsx")
        guard FileManager.default.fileExists(atPath:source.path) else{return}
        let b=try workbookTask("正在测试读取…"){try Book.read(source)}
        change(b,0);grid.select(0,0)
        guard pictureViews.count==1,plotViews.count==1,sheet.cells["F2"]?.runs?.count==2,
              sheet.geometry.fixedCols==2,sheet.geometry.hiddenCols==[3],sheet.geometry.hiddenRows==[2],
              tabs.item(at:1)?.isHidden==true,b.compatibility?.isEmpty==false else{throw Failure("layout and compatibility check")}
        var updated=b
        updated.sheets[0].printing?.area=nil
        updated.sheets[0].pictures?[0].x+=11
        let snapshot=updated
        let pdf=try PrintRenderer.make(snapshot,[0,1])
        guard pdf.document.pageCount>=3 else{throw Failure("picture and chart in PDF")}
        try workbookTask("正在测试保存…"){try snapshot.write(base.appendingPathComponent("roundtrip-style.xlsx"))}
        print("Fidelity checks passed: multiple regions, visibility, workbook task, chart, image, PDF and rich text")
    }
}
