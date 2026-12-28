import AppKit
import UniformTypeIdentifiers
import PDFKit
import Core

final class PrintStudio:NSObject,NSWindowDelegate {
    let editor:Editor,preview=PDFView()
    let panel=NSWindow(contentRect:NSRect(x:0,y:0,width:1050,height:750),styleMask:[.titled,.closable,.resizable],backing:.buffered,defer:false)
    let paper=NSPopUpButton(),orientation=NSPopUpButton(),fit=NSPopUpButton(),scope=NSPopUpButton()
    let margins=(0..<4).map{_ in NSTextField()}
    let area=NSTextField(),head=NSTextField(),foot=NSTextField(),rows=NSTextField(),columns=NSTextField()
    let repeatRow=NSButton(checkboxWithTitle:"每页重复区域首行",target:nil,action:nil)
    let lines=NSButton(checkboxWithTitle:"打印网格线",target:nil,action:nil)
    let charts=NSButton(checkboxWithTitle:"图表与图片单独排页",target:nil,action:nil)
    let all=NSButton(checkboxWithTitle:"整本采用此页设置（保留各表区域与分页）",target:nil,action:nil)
    let status=label("",12),pages=NSPopUpButton()
    var result:PrintResult?
    init(_ e:Editor){
        editor=e;super.init()
        panel.title="打印预览   ·   "+e.sheet.name
        panel.delegate=self;panel.isReleasedWhenClosed=false
        panel.minSize=NSSize(width:840,height:680)
        panel.center();panel.setFrame(panel.frame.constrained(to:NSScreen.main?.visibleFrame),display:false)
        let p=e.sheet.printing ?? PrintLayout()
        func setup(_ button:NSPopUpButton,_ options:[String],_ index:Int){
            button.addItems(withTitles:options);button.selectItem(at:index)
        }
        setup(paper,PrintLayout.papers,p.paper)
        setup(orientation,["纵向","横向"],p.landscape ? 1:0)
        setup(fit,["按实际尺寸分页","缩放至一页宽","整张表缩放到一页"],p.fit)
        setup(scope,["当前工作表","整个工作簿"],0)
        repeatRow.state=p.repeatTop ? .on:.off;lines.state=p.lines ? .on:.off;charts.state = .on
        head.stringValue=p.header;foot.stringValue=p.footer
        area.stringValue=p.area?.ref ?? "";area.placeholderString="留空使用全部内容"
        rows.stringValue=p.rowBreaks.sorted().map{String($0)}.joined(separator:",")
        columns.stringValue=p.columnBreaks.sorted().map{col($0-1)}.joined(separator:",")
        rows.placeholderString="例 25,50";columns.placeholderString="例 D,H"
        for (i,n) in [p.left,p.right,p.top,p.bottom].enumerated(){
            margins[i].stringValue=String(n);margins[i].widthAnchor.constraint(equalToConstant:46).isActive=true
        }
        func btn(_ name:String,_ f:@escaping(PrintStudio)->Void)->Button{Button(name){[weak self] in if let s=self{f(s)}}}
        for f in [area,head,foot,rows,columns]{
            f.widthAnchor.constraint(equalToConstant:198).isActive=true
            f.lineBreakMode = .byTruncatingTail
        }
        let title=label("页面设置",19);title.textColor=green
        let use=btn("取当前选区"){$0.area.stringValue=$0.editor.grid.area.ref;_=$0.update()}
        let clear=btn("清除区域"){$0.area.stringValue="";_=$0.update()}
        let save=btn("导出 PDF…"){$0.exportPDF()};save.bezelColor=green
        let apply=btn("保存设置"){$0.apply()}
        let settings:[NSView]=[
            title,stack([scope,paper,orientation]),fit,all,NSBox.separator(),
            stack([label("区域"),area]),stack([use,clear]),stack([repeatRow,lines]),charts,
            label("页边距（毫米）"),stack([label("左"),margins[0],label("右"),margins[1],label("上"),margins[2],label("下"),margins[3]]),
            stack([label("页眉"),head]),stack([label("页脚"),foot]),label("&A 表名     &P 页码     &N 总页数",11),
            label("手动分页 · 在指定行或列后分页"),stack([label("行号"),rows]),stack([label("列名"),columns]),
            label("一页宽忽略列分页，整表一页忽略手动分页。",11),
            label("含筛选行与图表数据。指定区域时不含图片。",11),
            stack([btn("刷新预览"){_=$0.update()},apply]),
            stack([save,btn("打印…"){$0.printNow()},btn("关闭"){$0.panel.performClose(nil)}])
        ]
        let sidebar=stack(settings,true);sidebar.spacing=9
        sidebar.widthAnchor.constraint(equalToConstant:315).isActive=true
        let holder=NSView();panel.contentView=holder
        preview.autoScales=true;preview.displayMode = .singlePageContinuous;preview.displaysPageBreaks=true
        pages.target=self;pages.action=#selector(goToPage)
        pages.widthAnchor.constraint(equalToConstant:190).isActive=true
        let nav=stack([pages,btn("上一页"){$0.preview.goToPreviousPage(nil)},btn("下一页"){$0.preview.goToNextPage(nil)},btn("单双页") { studio in
            let view=studio.preview
            view.displayMode=view.displayMode == .twoUpContinuous ? .singlePageContinuous:.twoUpContinuous
            view.displaysAsBook=false;view.autoScales=true
        }])
        for v in [sidebar,preview,nav,status] as [NSView]{holder.addSubview(v);v.translatesAutoresizingMaskIntoConstraints=false}
        NSLayoutConstraint.activate([
            sidebar.topAnchor.constraint(equalTo:holder.topAnchor,constant:18),sidebar.leadingAnchor.constraint(equalTo:holder.leadingAnchor,constant:16),
            nav.leadingAnchor.constraint(equalTo:sidebar.trailingAnchor,constant:6),nav.topAnchor.constraint(equalTo:holder.topAnchor,constant:12),
            preview.leadingAnchor.constraint(equalTo:nav.leadingAnchor),preview.topAnchor.constraint(equalTo:nav.bottomAnchor,constant:8),
            preview.trailingAnchor.constraint(equalTo:holder.trailingAnchor,constant:-12),preview.bottomAnchor.constraint(equalTo:holder.bottomAnchor,constant:-36),
            status.leadingAnchor.constraint(equalTo:preview.leadingAnchor),status.topAnchor.constraint(equalTo:preview.bottomAnchor,constant:9)
        ])
        NotificationCenter.default.addObserver(self,selector:#selector(syncPage),name:.PDFViewPageChanged,object:preview)
    }
    @objc private func syncPage(){
        if let d=preview.document,let p=preview.currentPage{
            let i=d.index(for:p)
            if i<pages.numberOfItems{pages.selectItem(at:i)}
        }
    }
    @objc private func goToPage(){
        if pages.indexOfSelectedItem>=0,let p=preview.document?.page(at:pages.indexOfSelectedItem){preview.go(to:p)}
    }
    func run(){
        panel.makeKeyAndOrderFront(nil);_=update();NSApp.runModal(for:panel)
    }
    func windowWillClose(_ notification:Notification){NSApp.stopModal()}
    func layout()throws->PrintLayout{
        var p=PrintLayout()
        p.paper=paper.indexOfSelectedItem;p.landscape=orientation.indexOfSelectedItem==1;p.fit=fit.indexOfSelectedItem
        let n=margins.compactMap{Int($0.stringValue)}
        guard n.count==4 else{throw Failure("请填写整数页边距。")}
        p.left=n[0];p.right=n[1];p.top=n[2];p.bottom=n[3]
        p.header=head.stringValue;p.footer=foot.stringValue
        p.repeatTop=repeatRow.state == .on;p.lines=lines.state == .on
        let ref=area.stringValue.uppercased().replacingOccurrences(of:"$",with:"").replacingOccurrences(of:" ",with:"")
        if !ref.isEmpty{
            let pair=ref.components(separatedBy:":")
            guard pair.count<=2,let (r,c)=pos(pair[0]),let (y,x)=pos(pair.last!) else{throw Failure("打印区域格式示例 A1:F50")}
            p.area=Span(r,c,y,x)
        }
        for field in [rows,columns]{
            for part in field.stringValue.uppercased().split(whereSeparator:{$0=="," || $0=="，" || $0.isWhitespace}){
                if field===rows{
                    guard let n=Int(part),n>0,n<100000 else{throw Failure("分页行号应在 1 到 99999 之间。")}
                    p.rowBreaks.insert(n)
                }else{
                    guard part.allSatisfy({$0.isLetter}),let (_,c)=pos(String(part)+"1"),c<255 else{throw Failure("请填写有效列名，例如 D,H。")}
                    p.columnBreaks.insert(c+1)
                }
            }
        }
        try p.validate();return p
    }
    func prepared()throws->Book{
        let p=try layout()
        var b=editor.book
        if scope.indexOfSelectedItem==1 && all.state == .on{
            for i in b.sheets.indices{
                let old=b.sheets[i].printing ?? PrintLayout()
                var shared=p;shared.area=old.area;shared.rowBreaks=old.rowBreaks;shared.columnBreaks=old.columnBreaks
                b.sheets[i].printing=shared
            }
        }
        b.sheets[editor.index].printing=p;return b
    }
    func update()->Bool{
        do{
            let b=try prepared(),ids=scope.indexOfSelectedItem==0 ? [editor.index]:Array(b.sheets.indices)
            let r=try PrintRenderer.make(b,ids,charts:charts.state == .on)
            result=r;pages.removeAllItems()
            for (i,t) in r.descriptions.enumerated(){pages.addItem(withTitle:"\(i+1)  "+t)}
            preview.document=r.document;preview.autoScales=true
            status.stringValue="共 \(r.document.pageCount) 页    最小缩放 \(Int(r.smallestScale*100))%"+(r.smallestScale<0.45 ? "    文字较小，建议改为一页宽":"")
            return true
        }catch{
            result=nil;preview.document=nil;pages.removeAllItems();status.stringValue="请调整设置";_=alert("无法生成预览",error.localizedDescription);return false
        }
    }
    private func apply(){
        guard update(),let b=try? prepared() else{return}
        editor.change(b,editor.index);status.stringValue="设置已应用到工作簿，请保存 XLSX。"
    }
    private func exportPDF(){
        guard update(),let r=result else{return}
        let save=NSSavePanel();save.allowedContentTypes=[.pdf]
        save.nameFieldStringValue=(scope.indexOfSelectedItem==0 ? editor.sheet.name:editor.window.title)+".pdf"
        if save.runModal() == .OK,let u=save.url{
            do{try r.data.write(to:u,options:.atomic);status.stringValue="已导出 "+u.lastPathComponent}
            catch{_=alert("导出失败",error.localizedDescription)}
        }
    }
    private func printNow(){
        guard update(),let result=result,let first=result.document.page(at:0) else{return}
        let info=NSPrintInfo.shared.copy() as! NSPrintInfo
        info.paperSize=first.bounds(for:.mediaBox).size
        guard let op=result.document.printOperation(for:info,scalingMode:.pageScaleDownToFit,autoRotate:true) else{_=alert("无法创建打印任务");return}
        op.showsPrintPanel=true;op.showsProgressPanel=true
        op.run()
    }
}
extension NSBox{
    static func separator()->NSBox{let b=NSBox();b.boxType = .separator;b.widthAnchor.constraint(equalToConstant:280).isActive=true;return b}
}
private extension NSRect{
    func constrained(to screen:NSRect?)->NSRect{
        guard let s=screen else{return self}
        let w=min(width,s.width),h=min(height,s.height)
        return NSRect(x:s.midX-w/2,y:s.midY-h/2,width:w,height:h)
    }
}
extension Editor{
    func openPrint(){
        window.makeFirstResponder(grid);commit()
        PrintStudio(self).run()
    }
}
