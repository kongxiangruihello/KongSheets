import AppKit
import Core

final class PlotView:NSView,NSTextFieldDelegate {
    weak var editor:Editor?
    var plot:Plot
    private var data:PlotData?
    private var errorText=""
    private var active=false
    private var origin:NSPoint?,initial=NSRect.zero,resizing=false
    private var titleField:NSTextField?
    override var isFlipped:Bool{true}
    override var acceptsFirstResponder:Bool{true}
    init(_ p:Plot,_ e:Editor){
        plot=p;editor=e;super.init(frame:.zero)
        toolTip="双击标题改名，双击主体编辑图表，拖动图表或右下角调整尺寸，右键导出"
        sync(p)
    }
    required init?(coder:NSCoder){fatalError()}
    func sync(_ p:Plot){
        guard let e=editor else{return}
        plot=p
        frame=NSRect(x:p.x,y:p.y,width:p.width,height:p.height)
        do{data=try p.data(e.calc);errorText=""}catch{data=nil;errorText=error.localizedDescription}
        active=e.selectedPlot==p.id;needsDisplay=true
    }
    func select(_ on:Bool){active=on;needsDisplay=true}
    private func artwork(){
        if let d=data{
            let art=PlotArt(plot,d)
            NSGraphicsContext.saveGraphicsState()
            let transform=NSAffineTransform()
            transform.scaleX(by:bounds.width/art.w,yBy:bounds.height/art.h);transform.concat()
            _=art.render()
            NSGraphicsContext.restoreGraphicsState()
        }else{
            NSColor.white.setFill();bounds.fill()
            (errorText as NSString).draw(in:bounds.insetBy(dx:24,dy:40),withAttributes:[.font:NSFont.systemFont(ofSize:15),.foregroundColor:NSColor.systemRed])
        }
    }
    private var exporting=false
    override func draw(_ dirtyRect:NSRect){
        artwork()
        if exporting{return}
        (active ? green:NSColor.separatorColor).setStroke()
        let outline=NSBezierPath(rect:bounds.insetBy(dx:1,dy:1))
        outline.lineWidth=active ? 2:1;outline.stroke()
        if active{green.setFill();NSRect(x:bounds.width-12,y:bounds.height-12,width:12,height:12).fill()}
    }
    func output(_ ext:String)throws->Data{
        guard let d=data else{throw Failure(errorText)}
        if ext=="svg"{return Data(PlotArt(plot,d,svg:true).render().utf8)}
        if ext=="pdf"{exporting=true;defer{exporting=false};return dataWithPDF(inside:bounds)}
        let scale=ext=="png4" ? 4.0:2.0
        let width=Int(bounds.width*scale),height=Int(bounds.height*scale)
        guard let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:width,pixelsHigh:height,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0),
              let context=NSGraphicsContext(bitmapImageRep:bitmap) else{throw Failure("无法创建位图")}
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=context
        context.cgContext.translateBy(x:0,y:CGFloat(height))
        context.cgContext.scaleBy(x:scale,y:-scale)
        NSGraphicsContext.current=NSGraphicsContext(cgContext:context.cgContext,flipped:true)
        artwork()
        NSGraphicsContext.restoreGraphicsState()
        guard let png=bitmap.representation(using:.png,properties:[:]) else{throw Failure("图像编码失败")}
        if ext=="docx" || ext=="pptx"{return try ChartDocument.make(plot,png,presentation:ext=="pptx")}
        return png
    }
    func copyGraphic()throws{
        let png=try output("png"),pdf=try output("pdf")
        let paste=NSPasteboard.general
        paste.clearContents();paste.setData(png,forType:.png);paste.setData(pdf,forType:.pdf)
        if let image=NSImage(data:png),let tiff=image.tiffRepresentation{paste.setData(tiff,forType:.tiff)}
    }
    @objc func copy(_ sender:Any?){do{try copyGraphic()}catch{_=alert(error.localizedDescription)}}
    func copyData(){if let d=data{NSPasteboard.general.clearContents();NSPasteboard.general.setString(d.tsv,forType:.string)}}
    func save(_ format:String){
        let ext=format=="png4" ? "png":format
        let p=NSSavePanel();p.nameFieldStringValue=plot.title.replacingOccurrences(of:"/",with:"-")+"."+ext
        guard p.runModal() == .OK,let url=p.url,url.pathExtension.lowercased()==ext else{return}
        do{try output(format).write(to:url,options:.atomic)}catch{_=alert("导出失败",error.localizedDescription)}
    }
    func titleEdit(){
        guard titleField==nil else{return}
        let f=NSTextField(frame:NSRect(x:15,y:10,width:bounds.width-30,height:32))
        f.stringValue=plot.title;f.font = .boldSystemFont(ofSize:17)
        titleField=f;addSubview(f)
        window?.makeFirstResponder(f);f.delegate=self;f.currentEditor()?.selectAll(nil)
    }
    func control(_ control:NSControl,textView:NSTextView,doCommandBy command:Selector)->Bool{
        if command == #selector(NSResponder.cancelOperation(_:)){
            titleField?.delegate=nil;titleField?.removeFromSuperview();titleField=nil
            window?.makeFirstResponder(self);return true
        }
        return false
    }
    func controlTextDidEndEditing(_ obj:Notification){
        guard let field=titleField else{return}
        let name=field.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
        field.delegate=nil;titleField=nil;field.removeFromSuperview()
        if !name.isEmpty && name != plot.title{
            var p=plot;p.title=String(name.prefix(200));editor?.putPlot(p)
        }
    }
    private func focus(){
        window?.makeFirstResponder(self);editor?.focusPlot(plot.id)
        if let parent=superview{parent.addSubview(self,positioned:.above,relativeTo:nil)}
    }
    override func mouseDown(with e:NSEvent){
        focus()
        if e.clickCount==2{
            if convert(e.locationInWindow,from:nil).y<48{titleEdit()}else{editor?.configure(plot)}
            return
        }
        origin=e.locationInWindow;initial=frame
        let point=convert(e.locationInWindow,from:nil)
        resizing=point.x>bounds.width-22 && point.y>bounds.height-22
    }
    override func mouseDragged(with e:NSEvent){
        guard let a=origin else{return}
        let dx=e.locationInWindow.x-a.x,dy=a.y-e.locationInWindow.y
        if resizing{
            setFrameSize(NSSize(width:min(1800,max(360,initial.width+dx)),height:min(1200,max(260,initial.height+dy))))
        }else{
            let size=superview?.bounds.size ?? .zero
            setFrameOrigin(NSPoint(x:max(52,min(size.width-frame.width,initial.minX+dx)),y:max(28,min(size.height-frame.height,initial.minY+dy))))
        }
        needsDisplay=true
    }
    override func mouseUp(with e:NSEvent){
        guard origin != nil else{return};origin=nil
        if frame==initial{return}
        var p=plot;p.x=frame.minX;p.y=frame.minY;p.width=frame.width;p.height=frame.height
        editor?.putPlot(p)
    }
    override func keyDown(with e:NSEvent){
        switch e.keyCode{
        case 51,117:editor?.deletePlot()
        case 36,76:titleEdit()
        case 53:editor?.focusPlot(nil);window?.makeFirstResponder(editor?.grid)
        default:super.keyDown(with:e)
        }
    }
    override func rightMouseDown(with e:NSEvent){
        focus();let menu=NSMenu()
        for (i,s) in Editor.plotCommands.enumerated(){
            let item=NSMenuItem(title:s,action:#selector(command(_:)),keyEquivalent:"")
            item.target=self;item.tag=i;menu.addItem(item)
        }
        NSMenu.popUpContextMenu(menu,with:e,for:self)
    }
    @objc func command(_ sender:NSMenuItem){editor?.plotAction(sender.tag)}
}

extension Editor {
    static let plotCommands=["编辑标题","类型、范围与配色…","复制图表","复制图表数据","导出 PNG…","导出 SVG…","导出 PDF…","导出 PPTX 课件页…","导出 DOCX 文稿…","删除图表","导出四倍高清 PNG…","线性回归报告…","在 KongWriter 中打开","在 KongSlides 中打开"]
    func plotMenu()->Choices{
        let kinds=PlotKind.allCases
        return Choices("图表",kinds.map{$0.rawValue}+["插入迷你图…","删除选区迷你图","定位下一张图表","隐藏或显示图表"]+Self.plotCommands){[weak self] i in
            guard let e=self else{return}
            e.window.makeFirstResponder(e.grid);e.commit()
            if i<kinds.count{e.insertPlot(kinds[i])}
            else if i==kinds.count{e.sparkline(false)}
            else if i==kinds.count+1{e.sparkline(true)}
            else if i==kinds.count+2{e.nextPlot()}
            else if i==kinds.count+3{e.hidePlots.toggle();e.syncPlots()}
            else{e.plotAction(i-kinds.count-4)}
        }
    }
    func focusPlot(_ id:UUID?){
        selectedPlot=id
        for (key,v) in plotViews{v.select(key==id)}
        if let id=id,let v=plotViews[id]{status.stringValue="\(v.plot.kind.rawValue)    \(v.plot.source.ref)    双击主体编辑 · 右键导出"}
    }
    func syncPlots(){
        let items=sheet.charts ?? [],ids=Set(items.map{$0.id})
        for id in Array(plotViews.keys) where !ids.contains(id){plotViews.removeValue(forKey:id)?.removeFromSuperview()}
        if let s=selectedPlot,!ids.contains(s){selectedPlot=nil}
        for p in items{
            if let v=plotViews[p.id]{v.sync(p)}
            else{let v=PlotView(p,self);plotViews[p.id]=v;grid.addSubview(v)}
            plotViews[p.id]?.isHidden=hidePlots
        }
    }
    func nextPlot(){
        guard let items=sheet.charts,!items.isEmpty else{_=alert("当前工作表没有图表");return}
        let current=items.firstIndex{$0.id==selectedPlot} ?? -1
        hidePlots=false;syncPlots()
        let item=items[(current+1)%items.count]
        focusPlot(item.id)
        if let v=plotViews[item.id]{grid.scrollToVisible(v.frame);window.makeFirstResponder(v)}
    }
    func putPlot(_ p:Plot){
        var b=book,items=sheet.charts ?? []
        if let i=items.firstIndex(where:{$0.id==p.id}){items[i]=p}
        else{items.append(p)}
        b.sheets[index].charts=items;change(b,index);focusPlot(p.id)
    }
    func insertPlot(_ kind:PlotKind){
        let a=grid.area
        guard a.bottom>a.top else{_=alert("请先选中至少两行数据","通常首行为系列名，第一列为分类，其余列为数值。单列也可制图。");return}
        guard (sheet.charts?.count ?? 0)<100 else{_=alert("每张工作表最多 100 张图表");return}
        let c=a.left+(a.right>a.left ? 1:0)
        let header=Double(calc.display(address(a.top,c)))==nil
        let name=header && c==a.right ? calc.display(address(a.top,c)):""
        var p=Plot(a,kind,name.isEmpty ? kind.rawValue:name)
        p.header=header
        let v=grid.visibleRect,cell=grid.box(a)
        let offset=Double((sheet.charts?.count ?? 0)%5)*18
        p.x=max(55,min(grid.frame.width-p.width,max(v.minX+65,min(cell.maxX+22,v.maxX-p.width-25))+offset))
        p.y=max(33,min(grid.frame.height-p.height,v.minY+48+offset))
        if state.hidden.contains(where:{a.top...a.bottom ~= $0}) && alert("图表会包含筛选隐藏的行","要仅绘制可见数据，请先复制到空白区域。",["包含全部","取消"]) != 0{return}
        do{_=try p.data(calc);hidePlots=false;putPlot(p);if let view=plotViews[p.id]{grid.scrollToVisible(view.frame);window.makeFirstResponder(view)}}
        catch{_=alert("无法制图",error.localizedDescription)}
    }
    func deletePlot(){
        guard let id=selectedPlot else{return}
        var b=book
        let remaining=(sheet.charts ?? []).filter{$0.id != id}
        b.sheets[index].charts=remaining.isEmpty ? nil:remaining
        window.makeFirstResponder(grid);change(b,index)
    }
    func plotAction(_ n:Int){
        guard let id=selectedPlot,let v=plotViews[id],!hidePlots else{_=alert("请先单击图表，或用「定位下一张图表」选择。");return}
        switch n{
        case 0:v.titleEdit()
        case 1:configure(v.plot)
        case 2:v.copy(nil)
        case 3:v.copyData()
        case 4...8:v.save(["png","svg","pdf","pptx","docx"][n-4])
        case 9:deletePlot()
        case 10:v.save("png4")
        case 11:
            do{appendReport(try v.plot.regressionReport(calc))}catch{_=alert(error.localizedDescription)}
        case 12,13:v.sendSnapshot(n==13)
        default:break
        }
    }
    func configure(_ original:Plot){
        var p=original
        let kind=popup(PlotKind.allCases.map{$0.rawValue},PlotKind.allCases.firstIndex(of:p.kind)!)
        let colors=popup(Palette.allCases.map{$0.rawValue},Palette.allCases.firstIndex(of:p.theme)!)
        let name=entry("标题"),range=entry("例如 A1:C8")
        name.stringValue=p.title;range.stringValue=p.source.ref
        func toggle(_ t:String,_ enabled:Bool)->NSButton{
            let b=NSButton(checkboxWithTitle:t,target:nil,action:nil);b.state=enabled ? .on:.off;return b
        }
        let header=toggle("首行为系列名称",p.header),legend=toggle("显示图例",p.legend),labels=toggle("标注数值",p.labels)
        let xTitle=entry("横轴名称"),yTitle=entry("纵轴名称")
        xTitle.stringValue=p.xTitle ?? "";yTitle.stringValue=p.yTitle ?? ""
        let trend=toggle("首系列线性趋势线及 R²",p.trend==true)
        let grid=toggle("显示网格线",p.hideGrid != true),above=toggle("图例置顶",p.legendTop==true)
        let controls=[stack([label("标题"),name]),stack([label("范围"),range]),stack([label("图形"),kind]),stack([label("配色"),colors]),stack([label("横轴"),xTitle]),stack([label("纵轴"),yTitle]),header,stack([legend,labels]),stack([above,grid]),trend]
        guard dialog("编辑图表","趋势线适用于散点图和折线图。散点图首列为 X，折线图以序号为 X。组合图最后一列用折线。",controls,"应用")==0 else{return}
        let pair=range.stringValue.uppercased().replacingOccurrences(of:"$",with:"").components(separatedBy:":")
        guard pair.count==2,let (r,c)=pos(pair[0]),let (y,x)=pos(pair[1]) else{_=alert("数据范围无效");return}
        p.source=Span(r,c,y,x);p.kind=PlotKind.allCases[kind.indexOfSelectedItem];p.theme=Palette.allCases[colors.indexOfSelectedItem]
        p.title=String(name.stringValue.prefix(200));p.header=header.state == .on;p.legend=legend.state == .on;p.labels=labels.state == .on
        let axes = !p.kind.round && p.kind != .radar
        p.xTitle=axes && !xTitle.stringValue.isEmpty ? String(xTitle.stringValue.prefix(60)):nil
        p.yTitle=axes && !yTitle.stringValue.isEmpty ? String(yTitle.stringValue.prefix(60)):nil
        p.trend=p.kind.supportsTrend && trend.state == .on ? true:nil
        p.hideGrid=axes && grid.state == .off ? true:nil
        p.legendTop=axes && above.state == .on ? true:nil
        do{_=try p.data(calc);putPlot(p)}catch{_=alert(error.localizedDescription)}
    }
}

extension PlotView{
    func sendSnapshot(_ slides:Bool){
        let name=slides ? "KongSlides":"KongWriter",ext=slides ? "pptx":"docx"
        let applications=FileManager.default.urls(for:.applicationDirectory,in:[.localDomainMask,.userDomainMask])
        let paths=[Bundle.main.bundleURL.deletingLastPathComponent()]+applications
        guard let appURL=paths.map({$0.appendingPathComponent(name+".app")}).first(where:{FileManager.default.fileExists(atPath:$0.path)}) else{
            _=alert("未在应用程序目录找到 "+name,"可用导出功能保存 "+ext.uppercased()+"，再从目标应用打开。");return
        }
        let panel=NSSavePanel()
        panel.nameFieldStringValue=plot.title.replacingOccurrences(of:"/",with:"-")+"."+ext
        panel.message="保存图表快照后在 "+name+" 中打开，不附带源工作簿。"
        guard panel.runModal() == .OK,let file=panel.url,file.pathExtension.lowercased()==ext else{return}
        do{
            try output(ext).write(to:file,options:.atomic)
            NSWorkspace.shared.open([file],withApplicationAt:appURL,configuration:NSWorkspace.OpenConfiguration()){_,error in
                if let error=error{DispatchQueue.main.async{_=alert("文件已保存，打开失败",error.localizedDescription)}}
            }
        }catch{_=alert("无法保存图表",error.localizedDescription)}
    }
}
