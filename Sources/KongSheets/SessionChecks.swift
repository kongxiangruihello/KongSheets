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
        recovered.clean()
        print("Session checks passed: independent documents, recovery, history, save conflicts, home, focus, zoom and close")
    }
}
