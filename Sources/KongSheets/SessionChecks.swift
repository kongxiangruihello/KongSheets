import AppKit
import Core

extension App{
    func testSessions()throws{
        editor?.clean();editor=nil
        start(Book(),"甲班")
        guard let first=editor else{throw Failure("first document")}
        first.formula.stringValue="甲";first.commit()
        start(Book(),"乙班")
        guard let second=editor else{throw Failure("second document")}
        second.formula.stringValue="乙";second.commit()
        guard documents.count==2,first !== second,first.draftURL != second.draftURL else{throw Failure("document IDs")}
        cycle(-1)
        guard editor===first,editor?.formula.stringValue=="甲",second.sheet.cells["A1"]?.raw=="乙" else{throw Failure("cross-document write")}
        Storage.queue.sync{}
        for d in documents{
            let record=try JSONDecoder().decode(Draft.self,from:Data(contentsOf:d.draftURL))
            guard record.title==d.title,record.book.sheets[0].cells==d.sheet.cells else{throw Failure("draft contents")}
        }
        let url=Storage.root.appendingPathComponent("version-test.xlsx")
        try Storage.write(first.book,to:url);first.destination=url
        guard owns(url,except:second),!owns(url,except:first) else{throw Failure("document path protection")}
        try Storage.write(second.book,to:url)
        let versions=Storage.files(Storage.versions(url),"xlsx")
        guard versions.count==1,try Book.read(versions[0]).sheets[0].cells["A1"]?.raw=="甲",try Book.read(url).sheets[0].cells["A1"]?.raw=="乙" else{throw Failure("version recovery")}
        home()
        guard editor==nil,documents.count==2 else{throw Failure("home cleared workbooks")}
        activate(second);focusMode(nil)
        guard second.toolRows.allSatisfy({$0.isHidden}) else{throw Failure("focus mode")}
        focusMode(nil);second.zoom(0.1)
        guard second.viewport.magnification>1 else{throw Failure("zoom")}
        second.clean();closeTab(second)
        Storage.queue.sync{}
        guard editor===first,first.dirty,FileManager.default.fileExists(atPath:first.draftURL.path),!FileManager.default.fileExists(atPath:second.draftURL.path) else{throw Failure("closing tab removed another draft")}
        first.pending?.cancel();first.backup();Storage.queue.sync{}
        documents=[];editor=nil
        try restoreDraft(first.draftURL)
        guard let recovered=editor,recovered.dirty,recovered.destination==nil,recovered.original==url,recovered.sheet.cells["A1"]?.raw=="甲",owns(url,except:recovered) else{throw Failure("draft restoration")}
        try recovered.testMultiline()
        recovered.clean()
        print("Session checks passed: independent documents, recovery, history, save conflicts, home, focus, zoom and close")
    }
}

extension Editor{
    func testMultiline()throws{
        change(Book(),0);grid.select(0,0)
        let area=Span(0,0,0,0)
        let initial=grid.box(area).height
        edit(nil)
        guard let field=grid.inline.currentEditor() as? NSTextView else{throw Failure("multiline editor")}
        field.insertText("第一行",replacementRange:field.selectedRange())
        _=control(grid.inline,textView:field,doCommandBy:#selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)))
        field.insertText("第二行\nEND987",replacementRange:field.selectedRange())
        guard grid.inline.frame.height>initial else{throw Failure("live multiline height")}
        window.makeFirstResponder(grid);commit()
        let raw="第一行\n第二行\nEND987"
        guard sheet.cells["A1"]?.raw==raw,sheet.cells["A1"]?.wrap==true,grid.box(area).height>initial,
              grid.box(Span(1,0,1,0)).minY==grid.box(area).maxY else{throw Failure("multiline grid")}
        let u=Storage.root.appendingPathComponent("lines.xlsx")
        try book.write(u)
        let reopened=try Book.read(u)
        change(reopened,0)
        guard sheet.cells["A1"]?.raw==raw,grid.box(area).height>initial else{throw Failure("XLSX multiline round trip")}
        let pdf=try PrintRenderer.make(book,[0])
        guard pdf.document.string?.contains("END987")==true else{throw Failure("PDF lost last line")}
        modify{$0.set("A1",Cell("one\ntwo\nthree"));$0.geometry.heights[0]=21}
        guard grid.box(area).height>initial,sheet.geometry.heights[0]==21 else{throw Failure("legacy hard breaks")}
        var wrapped=Cell("自动换行之后仍应完整显示最后一行内容");wrapped.wrap=true;wrapped.size=16
        modify{$0.set("A1",wrapped);$0.geometry.widths[0]=60}
        let narrow=grid.box(area).height
        modify{$0.geometry.widths[0]=480}
        guard narrow>grid.box(area).height else{throw Failure("width reflow")}
        formula.stringValue="1";commit()
        guard grid.box(area).height<narrow else{throw Failure("shortened text")}
        print("Multiline verified: inline entry, last line in PDF, XLSX reopen, legacy breaks and column reflow")
    }
}
