import AppKit
import Core
import UniformTypeIdentifiers
let defaults=UserDefaults.standard
final class App:NSObject,NSApplicationDelegate,NSWindowDelegate {
    var editor:Editor?,documents=[Editor](),focus=false
    let w=NSWindow(contentRect:NSRect(x:0,y:0,width:1140,height:730),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
    func applicationDidFinishLaunching(_ notification:Notification){
        theme(nil)
        w.minSize=NSSize(width:920,height:500);w.center();w.delegate=self;w.isReleasedWhenClosed=false
        let main=NSMenu()
        func menu(_ title:String,_ entries:[(String,String,String)]){
            let m=NSMenu(title:title);let root=NSMenuItem();main.addItem(root);root.submenu=m
            for (t,a,k) in entries{
                let item=m.addItem(withTitle:t,action:NSSelectorFromString(a+":"),keyEquivalent:k)
                if ["redoAction","pasteValues","editNote","saveAll","priorDocument","nextDocument","focusMode"].contains(a){item.keyEquivalentModifierMask=[.command,.shift]}
                if a=="pasteFormats"{item.keyEquivalentModifierMask=[.command,.option]}
                if self.responds(to:item.action){item.target=self}
            }
        }
        menu("KongSheets",[("关于 KongSheets","orderFrontStandardAboutPanel",""),("检查更新…","updates",""),("回退至 1.0.1…","rollback",""),("设置…","settings",","),("退出 KongSheets","terminate","q")])
        menu("文件",[("新建","newBook","n"),("打开…","choose","o"),("保存","saveBook","s"),("打印预览与导出 PDF…","printBook","p"),("全部保存","saveAll","s"),("历史版本…","history",""),("关闭标签页","back","w")])
        menu("编辑",[("撤销","undoAction","z"),("重做","redoAction","z"),("剪切","cut","x"),("复制","copy","c"),("粘贴","paste","v"),("全选","selectAll","a"),("查找与替换…","findCells","f")])
        menu("单元格",[("设置单元格格式…","formatCells","1"),("连续格式刷","repeatPainter",""),("仅粘贴数值","pasteValues","v"),("仅粘贴格式","pasteFormats","v"),("向下填充","fillDown","d"),("向右填充","fillRight","r"),("粗体","boldCell","b"),("斜体","italicCell","i"),("编辑批注","editNote","m")])
        menu("视图",[("显示或隐藏分页线","pageLayout",""),("上一个工作簿","priorDocument","["),("下一个工作簿","nextDocument","]"),("沉浸式编辑","focusMode","f"),("自定义工具栏…","customTools",""),("放大","zoomIn","="),("缩小","zoomOut","-"),("实际大小","zoomReset","0"),("跟随系统","theme",""),("浅色模式","theme",""),("深色模式","theme","")])
        for (i,item) in (main.items.last?.submenu?.items.suffix(3) ?? []).enumerated(){item.tag=i}
        NSApp.mainMenu=main
        if CommandLine.arguments.contains("--smoke-test"){
            func trace(_ msg:String){FileHandle.standardError.write(Data((msg+"\n").utf8))}
            func check(_ ok:Bool,_ label:String){
                if !ok{trace("FAILED: "+label);exit(1)}
                trace("OK: "+label)
            }
            trace("Opening home")
            home()
            trace("Building editor")
            var sample=Book()
            sample.sheets[0].set("A1",Cell("75"))
            sample.sheets[0].set("B1",Cell("=A1+10"))
            let e=Editor(w,sample,"Smoke")
            editor=e
            w.makeKeyAndOrderFront(nil)
            w.contentView?.layoutSubtreeIfNeeded()
            trace("Editor ready")
            check(e.calc.display("B1")=="85",#"e.calc.display("B1")=="85""#)
            e.grid.select(0,1)
            check(e.formula.stringValue=="=A1+10",#"e.formula.stringValue=="=A1+10""#)
            e.formula.stringValue="=A1+20";e.commit()
            check(e.calc.display("B1")=="95",#"e.calc.display("B1")=="95""#)
            e.undo.undo()
            check(e.calc.display("B1")=="85",#"e.calc.display("B1")=="85""#)
            e.grid.select(0,0)
            e.edit(nil)
            check(e.grid.inline.superview === e.grid,#"e.grid.inline.superview === e.grid"#)
            guard let field=e.grid.inline.currentEditor() as? NSTextView else{trace("No field editor");exit(1)}
            field.selectAll(nil)
            field.insertText("80",replacementRange:field.selectedRange())
            w.makeFirstResponder(e.grid)
            trace("After inline commit: A1="+e.calc.display("A1")+" B1="+e.calc.display("B1"))
            check(e.calc.display("B1")=="90",#"e.calc.display("B1")=="90""#)
            e.query.stringValue="80";e.replacement.stringValue="76";e.replace(false)
            check(e.calc.display("B1")=="86",#"e.calc.display("B1")=="86""#)
            e.grid.select(0,0);e.style{$0.kind=10}
            check(e.sheet.cells["A1"]?.kind==10,#"e.sheet.cells["A1"]?.kind==10"#)
            e.modify{$0.geometry.freezeRow=true}
            check(e.sheet.geometry.freezeRow,#"e.sheet.geometry.freezeRow"#)
            print("Inline editing, replacement, formatting and freezing passed")
            e.grid.select(0,0);e.grid.select(0,1,true)
            e.autoSum()
            check(e.calc.display("C1")=="162","automatic sum")
            e.grid.select(1,0)
            e.expandFormula()
            guard let fx=e.field else{trace("No formula editor");exit(1)}
            fx.insertText("=SUM",replacementRange:NSRange(location:0,length:fx.string.utf16.count))
            check(e.complete(fx),"function completion")
            check(e.beginPick(0,0),"begin reference")
            e.movePick(0,1);e.assistant.picking=nil
            check(fx.string=="=SUM(A1:B1","drag range")
            fx.insertText(")",replacementRange:fx.selectedRange())
            w.makeFirstResponder(e.grid)
            check(e.calc.display("A2")=="162","commit and recalculate")
            check(e.assistant.highlight.count==1,"reference highlight")
            do{
                e.grid.select(2,0);e.formula.stringValue="40";e.commit()
                e.applyFilters([try RowFilter(0,4,"60")])
                check(e.state.hidden==Set([2]),"filter hides low score")
                check(e.state.summary.stringValue.contains("162"),"visible statistics")
                e.applyFilters([],enabled:false)
                check(e.state.hidden.isEmpty,"clear filter")
                e.modify{$0.rules=[DataRule(Span(2,1,4,1),options:["出勤","迟到"])]}
                e.grid.select(2,1);e.chooseList(NSMenuItem(title:"出勤",action:nil,keyEquivalent:""))
                check(e.calc.display("B3")=="出勤","validation dropdown")
                try Updater.testProgress()
                try e.testCharts()
                try e.testPrinting()
                try e.testEditing()
                try e.testAnalysis()
                try e.testFidelity()
                try testSessions()
                trace("OK: update progress and asset validation")
            }catch{trace(error.localizedDescription);exit(1)}
            print("KongSheets smoke passed")
            exit(0)
        }
        if editor==nil{home()}
        w.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
        if defaults.object(forKey:"auto") as? Bool ?? true {Updater.check(false)}
    }
    @objc func findCells(_ s:Any?){editor?.toggleFind()}
    @objc func rollback(_ s:Any?){Updater.check(true,rollback:true)}
    @objc func updates(_ s:Any?){Updater.check(true)}
    @objc func settings(_ s:Any?){
        let flag=defaults.object(forKey:"auto") as? Bool ?? true
        if alert("软件更新","启动时自动检查更新已"+(flag ? "开启":"关闭"),[flag ? "关闭自动检查":"开启自动检查","取消"])==0{defaults.set(!flag,forKey:"auto")}
    }
    @objc func newBook(_ s:Any?){start(Book(),"未命名")}
    @objc func choose(_ s:Any?){openFile()}
    @objc func back(_ s:Any?){if let d=editor{closeTab(d)}else{w.performClose(nil)}}
    @objc func printBook(_ s:Any?){editor?.openPrint()}
    @objc func saveBook(_ s:Any?){_=editor?.save()}
    @objc func undoAction(_ s:Any?){editor?.commit();editor?.undo.undo()}
    @objc func redoAction(_ s:Any?){editor?.undo.redo()}
    func list(_ k:String)->[String]{defaults.stringArray(forKey:k) ?? []}
    func recent(_ u:URL){defaults.set(Array(([u.path]+list("recent").filter{$0 != u.path}).prefix(24)),forKey:"recent")}
    func favorite(_ u:URL){
        var a=list("fav")
        if a.contains(u.path){a.removeAll{$0==u.path}}else{a.insert(u.path,at:0)}
        defaults.set(a,forKey:"fav")
        if editor==nil{home()}else{_=alert(a.contains(u.path) ? "已收藏":"已取消收藏")}
    }
    func home(){
        suspend();editor=nil;w.isDocumentEdited=false;w.title="KongOffice   ·   KongSheets"

        let new=Button("＋  空白工作簿"){self.newBook(nil)};new.bezelColor=green
        let actions=stack([new,Button("打开工作簿…"){self.openFile()},Button("图表示例"){self.chartExample()},Button("检查更新"){Updater.check(true)}])
        let heading=label("教学与研究",18);heading.textColor = .labelColor
        let templates=stack(Templates.names.indices.map{TemplateCard($0)});templates.spacing=12
        let body=stack([Welcome(),actions],true);body.spacing=15
        historyButtons(body)
        body.addArrangedSubview(heading);body.addArrangedSubview(templates)
        for (key,name) in [("fav","收藏"),("recent","最近打开")] {
            let header=label(name,18);header.textColor=green
            let count=label(String(list(key).count),12);count.textColor = .secondaryLabelColor
            let rule=NSBox();rule.boxType = .separator;rule.widthAnchor.constraint(equalToConstant:625).isActive=true
            body.addArrangedSubview(stack([header,count,rule]))
            let paths=list(key)
            if paths.isEmpty{body.addArrangedSubview(label(key=="fav" ? "点击最近文档旁的星标，即可将它加入收藏。":"打开 XLSX 或 CSV 后，文档会出现在这里。",13))}
            for path in paths.prefix(5){
                let u=URL(fileURLWithPath:path)
                let link=Button(u.lastPathComponent){self.open(u)};link.toolTip=path;link.isBordered=false;link.font = .systemFont(ofSize:14,weight:.medium)
                link.alignment = .left;link.lineBreakMode = .byTruncatingMiddle
                link.widthAnchor.constraint(equalToConstant:345).isActive=true
                body.addArrangedSubview(stack([Button(list("fav").contains(path) ? "★":"☆"){self.favorite(u)},link,label(String(u.deletingLastPathComponent().path.suffix(46)),11)]))
            }
        }
        let sc=NSScrollView();sc.hasVerticalScroller=true
        let content=LibraryPage(frame:NSRect(x:0,y:0,width:840,height:max(460,body.fittingSize.height+70)))
        body.frame=NSRect(origin:NSPoint(x:36,y:35),size:body.fittingSize);content.addSubview(body);sc.documentView=content
        sc.drawsBackground=false;display(sc,in:w)
        content.autoresizingMask=[.width]
        body.autoresizingMask=[.minXMargin,.maxXMargin]
        content.setFrameSize(NSSize(width:max(840,w.contentLayoutRect.width-30),height:content.frame.height))
        body.setFrameOrigin(NSPoint(x:max(24,(content.frame.width-760)/2),y:32))
    }
    func start(_ b:Book,_ name:String,_ url:URL?=nil,recover:Bool=false,draft:URL?=nil){
        suspend();editor=nil
        var title=name,n=1
        while documents.contains(where:{$0.title==title}){n+=1;title=name+" "+String(n)}
        let d=Editor(w,b,title);d.original=url
        if let u=draft,u.deletingLastPathComponent().path==Storage.drafts.path{d.draftURL=u}
        documents.append(d);activate(d)
        if recover{d.mark()}
        if let u=url{recent(u)}
    }
    func openFile(){
        let p=NSOpenPanel();p.allowsMultipleSelection=true;p.allowedContentTypes=[UTType(filenameExtension:"xlsx")!, .commaSeparatedText]
        if p.runModal() == .OK{for u in p.urls{open(u)}}
    }
    func open(_ u:URL){
        if let d=documents.first(where:{Storage.same($0.original,u) || Storage.same($0.destination,u)}){activate(d);return}
        do{let b=try workbookTask("正在读取工作簿和格式…"){try Book.read(u)}
            if alert("以副本编辑", "原件将保留。可在「排版 → 兼容性检查」查看可能简化的内容。以 = 开头的内容按公式处理。",["继续","取消"])==0{start(b,u.deletingPathExtension().lastPathComponent,u)}
        }catch{_=alert("无法打开",error.localizedDescription)}
    }
    func application(_ sender:NSApplication,open urls:[URL]){for u in urls{open(u)}}
    func applicationDidResignActive(_ notification:Notification){
        if !CommandLine.arguments.contains("--smoke-test"),let current=editor,current.dirty{current.pending?.cancel();current.backup()}
    }
    func windowShouldClose(_ sender:NSWindow)->Bool{closeAll()}
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply{closeAll() ? .terminateNow:.terminateCancel}
}
let application=NSApplication.shared
let app=App()
application.setActivationPolicy(.regular)
application.delegate=app
application.run()
