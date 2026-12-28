import AppKit
import Core
import CryptoKit

enum Storage{
    static let root:URL={
        if CommandLine.arguments.contains("--smoke-test"){return FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)}
        return FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("KongSheets")
    }()
    static let drafts=root.appendingPathComponent("Drafts")
    static let queue=DispatchQueue(label:"org.kongoffice.autosave",qos:.utility)
    static func ensure(_ folder:URL)throws{
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
    }
    static func files(_ folder:URL,_ ext:String)->[URL]{
        ((try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:[.contentModificationDateKey])) ?? []).filter{$0.pathExtension==ext}.sorted{date($0)>date($1)}
    }
    static func date(_ url:URL)->Date{(try? url.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate) ?? .distantPast}
    static func versions(_ url:URL)->URL{
        let key=SHA256.hash(data:Data(url.standardizedFileURL.path.utf8)).map{String(format:"%02x",$0)}.joined()
        return root.appendingPathComponent("Versions").appendingPathComponent(key)
    }
    static func write(_ snapshot:Book,to url:URL)throws{
        let folder=versions(url)
        if FileManager.default.fileExists(atPath:url.path){
            try ensure(folder)
            let prior=folder.appendingPathComponent(UUID().uuidString+".xlsx")
            try FileManager.default.copyItem(at:url,to:prior)
            try FileManager.default.setAttributes([.modificationDate:Date()],ofItemAtPath:prior.path)
        }
        try snapshot.write(url)
        for file in files(folder,"xlsx").dropFirst(10){try? FileManager.default.removeItem(at:file)}
    }
    static func same(_ a:URL?,_ b:URL)->Bool{
        guard let a=a else{return false}
        if a.standardizedFileURL.resolvingSymlinksInPath().path==b.standardizedFileURL.resolvingSymlinksInPath().path{return true}
        if let x=try? a.resourceValues(forKeys:[.fileResourceIdentifierKey]).fileResourceIdentifier,
           let y=try? b.resourceValues(forKeys:[.fileResourceIdentifierKey]).fileResourceIdentifier{return x.isEqual(y)}
        return false
    }
}
struct Draft:Codable{
    let title:String,book:Book,source:URL?,destination:URL?
}
extension Editor{
    func backup(){
        guard dirty else{return}
        let data=Draft(title:title,book:book,source:original,destination:destination),url=draftURL
        Storage.queue.async{[weak self] in
            do{
                try Storage.ensure(Storage.drafts)
                try JSONEncoder().encode(data).write(to:url,options:.atomic)
            }catch{DispatchQueue.main.async{[weak self] in self?.status.stringValue="草稿写入失败，请立即另存为"}}
        }
    }
    func clean(){
        dirty=false;pending?.cancel()
        if app.editor===self{window.isDocumentEdited=false}
        let paths=[draftURL,legacyDraft].compactMap{$0}
        Storage.queue.sync{for path in paths{try? FileManager.default.removeItem(at:path)}}
        legacyDraft=nil
        app.refreshTabs()
    }
    func restoreVersion(){
        guard let url=destination ?? original else{_=alert("请先保存工作簿");return}
        let entries=Storage.files(Storage.versions(url),"xlsx")
        guard !entries.isEmpty else{_=alert("尚无历史版本","覆盖保存前会保留原内容，最多保留最近 10 份。");return}
        let picker=popup(entries.enumerated().map{String($0.offset+1)+"  "+Storage.date($0.element).formatted(date:.numeric,time:.standard)})
        guard dialog("历史版本 · "+title,"旧版本将在新标签页中打开，当前工作簿保持不变。",[picker],"打开副本")==0 else{return}
        let file=entries[picker.indexOfSelectedItem]
        do{app.start(try workbookTask("正在恢复历史版本…"){try Book.read(file)},title+" · 历史副本",recover:true)}
        catch{_=alert("无法恢复版本",error.localizedDescription)}
    }
}
extension App{
    func suspend(){
        guard let current=editor else{return}
        w.makeFirstResponder(current.grid);current.commit()
        if current.dirty{current.pending?.cancel();current.backup()}
    }
    func activate(_ e:Editor){
        if editor !== e{suspend()}
        editor=e;if w.contentView !== e.page{w.contentView=e.page};w.title=e.title;w.isDocumentEdited=e.dirty
        refreshTabs();e.setFocusMode(focus);w.makeFirstResponder(e.grid)
        w.makeKeyAndOrderFront(nil)
    }
    func refreshTabs(){
        guard let e=editor else{return}
        let bar=e.documentTabs
        for v in bar.arrangedSubviews{bar.removeArrangedSubview(v);v.removeFromSuperview()}
        let maxTabs=max(2,Int((w.contentLayoutRect.width-245)/163))
        let selected=documents.firstIndex{$0===e} ?? 0
        let start=max(0,min(selected-maxTabs+1,documents.count-maxTabs))
        for d in documents.dropFirst(start).prefix(maxTabs){
            let b=Button((d.dirty ? "●  ":"")+d.title){[weak self,weak d] in if let d=d{self?.activate(d)}}
            b.font = .systemFont(ofSize:12,weight:d===e ? .semibold:.regular)
            b.lineBreakMode = .byTruncatingMiddle;b.widthAnchor.constraint(equalToConstant:127).isActive=true
            b.toolTip=(d.destination ?? d.original)?.path ?? d.title
            if d===e{b.bezelColor=green}
            let x=Button("×"){[weak self,weak d] in if let d=d{self?.closeTab(d)}}
            x.isBordered=false;x.toolTip="关闭工作簿"
            bar.addArrangedSubview(b);bar.addArrangedSubview(x)
        }
        if documents.count>maxTabs{
            let all=Choices("全部",documents.enumerated().map{String($0.offset+1)+"  "+$0.element.title}){[weak self] n in
                guard let self=self,self.documents.indices.contains(n) else{return};self.activate(self.documents[n])
            }
            bar.addArrangedSubview(all)
        }
        bar.addArrangedSubview(Button("＋"){[weak self] in self?.newBook(nil)})
    }
    func closeTab(_ e:Editor){
        guard let i=documents.firstIndex(where:{$0===e}) else{return}
        activate(e);suspend()
        guard e.leave() else{return}
        documents.remove(at:i);editor=nil
        if documents.isEmpty{home()}else{activate(documents[min(i,documents.count-1)])}
    }
    func closeAll(_ saving:Bool=false)->Bool{
        suspend()
        var discard=[Editor]()
        for d in documents where d.dirty{
            activate(d)
            if saving{if !d.save(){return false}}
            else{
                switch alert("保存工作簿「"+d.title+"」？","未保存的更改将在退出后丢失。",["保存","取消","不保存"]){
                case 0:if !d.save(){return false}
                case 2:discard.append(d)
                default:return false
                }
            }
        }
        for d in discard{d.clean()}
        return true
    }
    func owns(_ path:URL,except e:Editor?=nil)->Bool{
        documents.contains{Storage.same($0.original,path) || ($0 !== e && Storage.same($0.destination,path))}
    }
    func restoreDraft(_ u:URL)throws{
        let data=try Data(contentsOf:u)
        if u==Storage.root.appendingPathComponent("draft.json"){
            start(try JSONDecoder().decode(Book.self,from:data),"旧版草稿 · 恢复副本",recover:true)
            editor?.legacyDraft=u
        }else{
            let record=try JSONDecoder().decode(Draft.self,from:data)
            let title=record.title.hasSuffix(" · 恢复副本") ? record.title:record.title+" · 恢复副本"
            start(record.book,title,recover:true,draft:u)
            editor?.original=record.source ?? record.destination
        }
    }
    func historyButtons(_ body:NSStackView){
        if !documents.isEmpty{
            body.addArrangedSubview(label("正在编辑 · \(documents.count)",15))
            for d in documents{
                let b=Button((d.dirty ? "●  ":"")+d.title){[weak self,weak d] in if let d=d{self?.activate(d)}}
                b.toolTip=(d.destination ?? d.original)?.path;body.addArrangedSubview(b)
            }
        }
        var entries=Storage.files(Storage.drafts,"json")
        let legacy=Storage.root.appendingPathComponent("draft.json")
        if FileManager.default.fileExists(atPath:legacy.path){entries.append(legacy)}
        for u in entries where !documents.contains(where:{$0.draftURL==u || $0.legacyDraft==u}){
            let name=u==legacy ? "旧版草稿":String(u.deletingPathExtension().lastPathComponent.dropFirst(37))
            let b=Button("恢复 · "+name+"   "+Storage.date(u).formatted(date:.numeric,time:.shortened)){[weak self] in
                do{try self?.restoreDraft(u)}catch{_=alert("无法恢复，原草稿仍然保留",error.localizedDescription)}
            }
            body.addArrangedSubview(b)
        }
    }
    @objc func history(_ sender:Any?){editor?.restoreVersion()}
    @objc func nextDocument(_ sender:Any?){cycle(1)}
    @objc func priorDocument(_ sender:Any?){cycle(-1)}
    func cycle(_ step:Int){
        guard !documents.isEmpty else{return}
        let i=documents.firstIndex{$0===editor} ?? (step==1 ? -1:0)
        activate(documents[(i+step+documents.count)%documents.count])
    }
    @objc func focusMode(_ sender:Any?){focus.toggle();editor?.setFocusMode(focus)}
    @objc func saveAll(_ sender:Any?){_=closeAll(true)}
    @objc func theme(_ sender:Any?){
        if let item=sender as? NSMenuItem{defaults.set(item.tag,forKey:"interfaceStyle")}
        let n=defaults.integer(forKey:"interfaceStyle")
        NSApp.appearance=n==0 ? nil:NSAppearance(named:n==1 ? .aqua:.darkAqua)
    }
    func windowDidResize(_ notification:Notification){refreshTabs();editor?.arrangeTools()}
}
