import AppKit
import Core
import UniformTypeIdentifiers
let defaults=UserDefaults.standard
final class App:NSObject,NSApplicationDelegate,NSWindowDelegate {
    var editor:Editor?,source:URL?
    let w=NSWindow(contentRect:NSRect(x:0,y:0,width:1140,height:730),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
    func applicationDidFinishLaunching(_ notification:Notification){
        w.minSize=NSSize(width:920,height:500);w.center();w.delegate=self;w.isReleasedWhenClosed=false
        let main=NSMenu()
        func menu(_ title:String,_ entries:[(String,String,String)]){
            let m=NSMenu(title:title);let root=NSMenuItem();main.addItem(root);root.submenu=m
            for (t,a,k) in entries{
                let item=m.addItem(withTitle:t,action:NSSelectorFromString(a+":"),keyEquivalent:k)
                if a=="redoAction"{item.keyEquivalentModifierMask=[.command,.shift]}
                if self.responds(to:item.action){item.target=self}
            }
        }
        menu("KongSheets",[("关于 KongSheets","orderFrontStandardAboutPanel",""),("检查更新…","updates",""),("设置…","settings",","),("退出 KongSheets","terminate","q")])
        menu("文件",[("新建","newBook","n"),("打开…","choose","o"),("保存","saveBook","s"),("返回首页","back","w")])
        menu("编辑",[("撤销","undoAction","z"),("重做","redoAction","z"),("剪切","cut","x"),("复制","copy","c"),("粘贴","paste","v"),("全选","selectAll","a"),("查找与替换…","findCells","f")])
        NSApp.mainMenu=main
        if CommandLine.arguments.contains("--smoke-test"){
            home()
            var sample=Book()
            sample.sheets[0].set("A1",Cell("75"))
            sample.sheets[0].set("B1",Cell("=A1+10"))
            let e=Editor(w,sample,"Smoke")
            w.contentView?.layoutSubtreeIfNeeded()
            precondition(e.calc.display("B1")=="85")
            e.grid.select(0,1)
            precondition(e.formula.stringValue=="=A1+10")
            e.formula.stringValue="=A1+20";e.commit()
            precondition(e.calc.display("B1")=="95")
            e.undo.undo()
            precondition(e.calc.display("B1")=="85")
            print("KongSheets smoke passed")
            exit(0)
        }
        if editor==nil{home()}
        w.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
        if defaults.object(forKey:"auto") as? Bool ?? true {Updater.check(false)}
    }
    @objc func findCells(_ s:Any?){editor?.toggleFind()}
    @objc func updates(_ s:Any?){Updater.check(true)}
    @objc func settings(_ s:Any?){
        let flag=defaults.object(forKey:"auto") as? Bool ?? true
        if alert("软件更新","启动时自动检查更新已"+(flag ? "开启":"关闭"),[flag ? "关闭自动检查":"开启自动检查","取消"])==0{defaults.set(!flag,forKey:"auto")}
    }
    @objc func newBook(_ s:Any?){start(Book(),"未命名")}
    @objc func choose(_ s:Any?){openFile()}
    @objc func back(_ s:Any?){home()}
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
        guard editor?.leave() != false else{return}
        editor=nil;source=nil;w.title="KongOffice   ·   KongSheets"
        let title=label("KongSheets",40);title.textColor=green
        let new=Button("＋  空白工作簿"){self.newBook(nil)};new.bezelColor=green
        let actions=stack([new,Button("打开表格…"){self.openFile()},Button("检查更新"){Updater.check(true)}])
        let body=stack([label("K O N G   /   O F F I C E",12),title,actions],true);body.spacing=16
        if FileManager.default.fileExists(atPath:Editor.recovery.path){
            body.addArrangedSubview(Button("恢复上次未保存的工作簿"){
                do{let b=try JSONDecoder().decode(Book.self,from:Data(contentsOf:Editor.recovery));self.start(b,"恢复副本",recover:true)}
                catch{_=alert(error.localizedDescription)}
            })
        }
        for (key,name) in [("fav","收藏"),("recent","最近打开")] {
            body.addArrangedSubview(label(name,18))
            let paths=list(key)
            if paths.isEmpty{body.addArrangedSubview(label("暂无文档",12))}
            for path in paths.prefix(5){
                let u=URL(fileURLWithPath:path)
                let link=Button(u.lastPathComponent){self.open(u)};link.toolTip=path
                body.addArrangedSubview(stack([Button(list("fav").contains(path) ? "★":"☆"){self.favorite(u)},link,label(String(u.deletingLastPathComponent().path.suffix(46)),11)]))
            }
        }
        let sc=NSScrollView();sc.hasVerticalScroller=true
        let content=NSView(frame:NSRect(x:0,y:0,width:840,height:max(460,body.fittingSize.height+70)))
        body.frame=NSRect(origin:NSPoint(x:36,y:35),size:body.fittingSize);content.addSubview(body);sc.documentView=content
        display(sc,in:w);sc.contentView.scroll(to:NSPoint(x:0,y:max(0,content.frame.height-sc.contentSize.height)))
    }
    func start(_ b:Book,_ name:String,_ url:URL?=nil,recover:Bool=false){
        guard editor?.leave() != false else{return}
        if !recover && FileManager.default.fileExists(atPath:Editor.recovery.path){
            guard alert("仍有未恢复的草稿","继续将丢弃上一份草稿。",["取消","丢弃并继续"])==1 else{return}
            try? FileManager.default.removeItem(at:Editor.recovery)
        }
        source=url;editor=Editor(w,b,name);if recover{editor?.mark()}
        if let u=url{recent(u)}
    }
    func openFile(){
        let p=NSOpenPanel();p.allowedContentTypes=[UTType(filenameExtension:"xlsx")!, .commaSeparatedText]
        if p.runModal() == .OK,let u=p.url{open(u)}
    }
    func open(_ u:URL){
        do{let b=try Book.read(u)
            if alert("以副本编辑", "原件将保留。仅导入单元格与基础公式，外部样式、日期格式、图表、合并区域等可能丢失。以 = 开头的内容按公式处理。",["继续","取消"])==0{start(b,u.deletingPathExtension().lastPathComponent,u)}
        }catch{_=alert("无法打开",error.localizedDescription)}
    }
    func application(_ sender:NSApplication,open urls:[URL]){if let u=urls.first{open(u)}}
    func windowShouldClose(_ sender:NSWindow)->Bool{if editor?.leave()==false{return false};editor=nil;return true}
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply{editor?.leave()==false ? .terminateCancel:.terminateNow}
}
let application=NSApplication.shared
let app=App()
application.setActivationPolicy(.regular)
application.delegate=app
application.run()
