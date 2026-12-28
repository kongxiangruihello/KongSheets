import AppKit
import Core

extension Editor{
    func testEditing()throws{
        var b=Book()
        var v=Cell("=A1+1",1);v.note="确认 & 复核"
        b.sheets[0].set("A1",Cell("40"));b.sheets[0].set("B1",v)
        b.sheets[0].tabColor="176A51"
        b.sheets.append(Sheet("班级二"));b.sheets[1].set("D5",Cell("期末成绩"))
        change(b,0)
        grid.select(0,0)
        grid.select(0,1,true)
        grid.scrollToVisible(grid.box(Span(0,0,3,1)))
        func mouse(_ type:NSEvent.EventType,_ point:NSPoint,_ clicks:Int=1)throws->NSEvent{
            guard let event=NSEvent.mouseEvent(with:type,location:grid.convert(point,to:nil),modifierFlags:[],timestamp:0,windowNumber:window.windowNumber,context:nil,eventNumber:1,clickCount:clicks,pressure:1) else{throw Failure("mouse event")}
            return event
        }
        undo.removeAllActions()
        let frame=grid.box(grid.area),drop=grid.box(Span(2,3,2,3))
        let end=NSPoint(x:drop.midX,y:drop.midY)
        grid.mouseDown(with:try mouse(.leftMouseDown,NSPoint(x:frame.minX+2,y:frame.midY)))
        grid.mouseDragged(with:try mouse(.leftMouseDragged,end))
        grid.mouseUp(with:try mouse(.leftMouseUp,end))
        guard grid.area==Span(2,3,2,4),sheet.cells["A1"]==nil,calc.display("E3")=="41" else{throw Failure("mouse range move")}
        undo.undo()
        guard sheet.cells["D3"]==nil,calc.display("B1")=="41" else{throw Failure("undo range move")}
        grid.select(0,0);grid.select(0,1,true)
        let handle=grid.handle,destination=grid.box(Span(3,1,3,1))
        let finish=NSPoint(x:destination.midX,y:destination.midY)
        grid.mouseDown(with:try mouse(.leftMouseDown,NSPoint(x:handle.midX,y:handle.midY)))
        grid.mouseDragged(with:try mouse(.leftMouseDragged,finish))
        grid.mouseUp(with:try mouse(.leftMouseUp,finish))
        guard calc.display("B4")=="44" else{throw Failure("drag recalc")}
        let board=NSPasteboard.withUniqueName()
        defer{board.releaseGlobally()}
        grid.select(0,1)
        guard copyCells(board:board) else{throw Failure("clipboard")}
        grid.select(2,2);pasteCells(board:board)
        guard sheet.cells["C3"]?.raw=="=B3+1",calc.display("C3")=="44" else{throw Failure("relative paste")}
        grid.select(3,2);pasteCells(1,board:board)
        guard sheet.cells["C4"]==Cell("41") else{throw Failure("values only")}
        pasteCells(3,board:board)
        guard sheet.cells["C4"]==Cell("41",1) else{throw Failure("formats only")}
        pasteCells(2,board:board)
        guard sheet.cells["C4"]==Cell("=B4+1",1) else{throw Failure("formulas only")}
        paintStyle();grid.select(0,0);finishPaint()
        guard sheet.cells["A1"]==Cell("40",1) else{throw Failure("style brush")}
        paintStyle(true)
        grid.select(1,4);finishPaint();grid.select(2,4);finishPaint()
        guard brush != nil,sheet.cells["E2"]?.style==1,sheet.cells["E3"]?.style==1 else{throw Failure("repeat painter")}
        paintStyle()
        togglePages()
        guard !grid.sheetPages.isEmpty else{throw Failure("missing page overlay")}
        togglePages()
        guard grid.sheetPages.isEmpty else{throw Failure("page mode off")}
        print("Grid checks passed: mouse move, undo, persistent painter and page layout")
        fit(false,0...1);fit(true,0...1)
        guard sheet.geometry.widths[1] != nil,sheet.geometry.heights[1] != nil else{throw Failure("auto size")}
        findScope.selectItem(at:1);query.stringValue="期末";find(1)
        guard index==1,grid.key=="D5" else{throw Failure("workbook search")}
        replacement.stringValue="课程";replace(false)
        sheetCommand(0);sheetCommand(1)
        guard index==1,sheet.name.contains("副本"),sheet.cells["D5"]?.raw=="课程成绩" else{throw Failure("sheet edits")}
        let path=ProcessInfo.processInfo.environment["RUNNER_TEMP"] ?? FileManager.default.temporaryDirectory.path
        let url=URL(fileURLWithPath:path).appendingPathComponent("KongSheets-smoke/edit.xlsx")
        try book.write(url)
        var sample=Book()
        let lines="第一行\n第二行\t\"引文\""
        sample.sheets[0].set("A1",Cell(lines))
        sample.sheets[0].set("B1",Cell("=2+3"))
        sample.sheets[0].set("D1",Cell("原文"))
        change(sample,0)
        grid.select(0,0);grid.select(1,1,true)
        guard copyCells(board:board),let plain=board.string(forType:.string),
              try Book.delimited(plain,tab:true,maxCells:4)==[[lines,"5"],["",""]] else{throw Failure("clipboard values")}
        grid.select(0,2)
        pasteCells(4,board:board,confirm:{_ in .alertSecondButtonReturn})
        guard sheet.cells["C1"]==nil else{throw Failure("cancel preview")}
        undo.removeAllActions()
        pasteCells(5,board:board,confirm:{_ in .alertFirstButtonReturn})
        guard sheet.cells["C1"]?.raw==lines,sheet.cells["C2"]?.raw=="5",sheet.cells["D1"]?.raw=="原文" else{throw Failure("transpose")}
        undo.undo()
        guard sheet.cells["C1"]==nil,sheet.cells["C2"]==nil else{throw Failure("undo paste")}
        board.clearContents();board.setString(plain,forType:.string)
        grid.select(2,0);pasteCells(board:board)
        guard sheet.cells["A3"]?.raw==lines,sheet.cells["B3"]?.raw=="5" else{throw Failure("external paste")}
        toggleFind()
        findField.selectItem(at:3);searchFieldChanged()
        query.stringValue="5";exactMatch.state = .on
        guard !replacement.isEnabled,hits().map({$0.key})==["B1","B3"] else{throw Failure("value search")}
        let results=SearchResults(hits(),book,searchRequest,nil)
        results.table.reloadData()
        guard results.table.numberOfRows==2 else{throw Failure("result table")}
        locate(hits(),0)
        guard grid.key=="B1",sheet.cells["B1"]?.raw=="=2+3" else{throw Failure("result navigation")}
        findField.selectItem(at:1);searchFieldChanged()
        guard replacement.isEnabled,hits().map({$0.key})==["B3"] else{throw Failure("constant search")}
        undo.removeAllActions()
        grid.select(2,1);replacement.stringValue="6";replace(false)
        guard hits().isEmpty,sheet.cells["B3"]?.raw=="6" else{throw Failure("search cache after replace")}
        undo.undo()
        guard hits().count==1 else{throw Failure("search cache after undo")}
        toggleFind(false)
        var scores=Book()
        scores.sheets[0].cells=["A1":Cell("20"),"A2":Cell("25"),"A3":Cell("30"),"B1":Cell("=A1*2")]
        change(scores,0)
        grid.select(0,1)
        grid.scrollToVisible(grid.box(Span(0,0,4,3)))
        let point=NSPoint(x:grid.handle.midX,y:grid.handle.midY)
        grid.mouseDown(with:try mouse(.leftMouseDown,point,2))
        grid.mouseUp(with:try mouse(.leftMouseUp,point,2))
        guard calc.display("B3")=="60" else{throw Failure("double-click fill")}
        grid.select(0,0);grid.select(2,1,true)
        quickStats(.sum,byColumn:true)
        guard calc.display("A4")=="75",calc.display("B4")=="150" else{throw Failure("column stats")}
        quickStyle(.total)
        guard sheet.cells["B4"]?.fill=="D9EDE5" else{throw Failure("quick format")}
        grid.select(0,0);grid.select(1,0,true)
        undo.removeAllActions()
        shiftSelection(rows:true,delete:false)
        guard calc.display("B6")=="150",sheet.cells["A1"]==nil else{throw Failure("insert rows")}
        undo.undo()
        guard calc.display("B4")=="150",sheet.cells["A1"]?.raw=="20" else{throw Failure("undo rows")}
        print("Verified double-click fill, quick statistics, format, row insertion and undo")
        print("Verified search navigation, result table, formula protection and undo")
        print("Multiline verified: clipboard, cancel, transpose, skip blanks and undo")
        print("editing checks passed: series, paste, brush, fit, search, sheet copy, move and notes")
    }
}
