import AppKit
import Core

final class ChartPreview:NSView {
    override var isFlipped:Bool{true}
    var artwork:(Plot,PlotData)?{didSet{needsDisplay=true}}
    override func draw(_ dirtyRect:NSRect){
        NSColor.white.setFill();bounds.fill()
        guard let (p,d)=artwork else{return}
        let art=PlotArt(p,d),factor=min(bounds.width/art.w,bounds.height/art.h)
        NSGraphicsContext.saveGraphicsState()
        let t=NSAffineTransform()
        t.translateX(by:(bounds.width-art.w*factor)/2,yBy:(bounds.height-art.h*factor)/2)
        t.scale(by:factor);t.concat()
        _=art.render()
        NSGraphicsContext.restoreGraphicsState()
    }
}

final class ChartEditor:NSObject,NSTextFieldDelegate {
    let panel=NSPanel(contentRect:NSRect(x:0,y:0,width:888,height:528),styleMask:[.titled],backing:.buffered,defer:false)
    let title=NSTextField(),range=NSTextField(),kind=NSPopUpButton(),palette=NSPopUpButton()
    let x=NSTextField(),y=NSTextField(),lo=NSTextField(),hi=NSTextField(),step=NSTextField()
    let header=NSButton(checkboxWithTitle:"首行为系列名称",target:nil,action:nil)
    let legend=NSButton(checkboxWithTitle:"显示图例",target:nil,action:nil)
    let labels=NSButton(checkboxWithTitle:"标注数值",target:nil,action:nil)
    let grid=NSButton(checkboxWithTitle:"显示网格线",target:nil,action:nil)
    let above=NSButton(checkboxWithTitle:"图例置顶",target:nil,action:nil)
    let trend=NSButton(checkboxWithTitle:"线性趋势线及 R²",target:nil,action:nil)
    let connected=NSButton(checkboxWithTitle:"按行连接散点",target:nil,action:nil)
    let hint=NSTextField(wrappingLabelWithString:"")
    let preview=ChartPreview(),series=NSPopUpButton(),hex=NSTextField(),chip=NSView()
    let apply=Button("应用"){NSApp.stopModal(withCode:.OK)}
    let original:Plot,calc:Calculator
    var overrides:[Int:String]
    var chartKind:PlotKind{PlotKind.allCases[kind.indexOfSelectedItem]}
    init(_ plot:Plot,_ calculator:Calculator){
        original=plot;calc=calculator;overrides=plot.customColors ?? [:]
        super.init()
        panel.title="图表属性";panel.isReleasedWhenClosed=false
        let body=panel.contentView!
        func place(_ v:NSView,_ a:Int,_ b:Int,_ w:Int,_ h:Int){
            v.frame=NSRect(x:CGFloat(a),y:CGFloat(b),width:CGFloat(w),height:CGFloat(h))
            body.addSubview(v)
        }
        title.stringValue=plot.title;range.stringValue=plot.source.ref
        x.placeholderString="横轴名称";y.placeholderString="纵轴名称"
        x.stringValue=plot.xTitle ?? "";y.stringValue=plot.yTitle ?? ""
        kind.addItems(withTitles:PlotKind.allCases.map{$0.rawValue});kind.selectItem(withTitle:plot.kind.rawValue)
        palette.addItems(withTitles:Palette.allCases.map{$0.rawValue});palette.selectItem(withTitle:plot.theme.rawValue)
        let fields:[NSView]=[title,range,kind,palette,x,y]
        for (i,name) in ["图表标题","数据范围","图表类型","图表配色","横轴标题","纵轴标题"].enumerated(){
            let top=480-34*i
            let caption=label(name)
            caption.alignment = .right
            place(caption,16,top+2,72,21)
            place(fields[i],100,top,268,26)
        }
        for (control,on) in [(header,plot.header),(legend,plot.legend),(labels,plot.labels),(above,plot.legendTop==true),(grid,plot.hideGrid != true),(trend,plot.trend==true),(connected,plot.connectScatter==true)]{
            control.state=on ? .on:.off
            control.target=self;control.action=#selector(sync)
        }
        place(header,29,270,170,24);place(labels,205,270,162,24)
        place(legend,29,240,170,24);place(above,205,240,162,24)
        place(grid,29,210,170,24);place(trend,205,210,162,24)
        place(connected,29,180,178,24)
        place(label("数值轴刻度",14),29,141,145,22)
        place(Button("恢复自动"){[weak self] in
            guard let self else{return}
            for f in [self.lo,self.hi,self.step]{f.stringValue=""}
            self.sync()
        },240,138,125,30)
        let nums=[lo,hi,step]
        for (i,name) in ["下限","上限","主刻度间隔"].enumerated(){
            place(label(name),30+116*i,110,106,19)
            nums[i].placeholderString="自动"
            place(nums[i],30+116*i,80,104,25)
        }
        if let scale=plot.valueScale{
            lo.stringValue=String(scale.lower);hi.stringValue=String(scale.upper);step.stringValue=String(scale.interval)
        }
        place(label("实时预览",14),394,482,180,22)
        place(preview,394,187,466,284)
        place(label("系列颜色",13),394,145,75,22)
        place(series,466,143,176,26)
        chip.wantsLayer=true;chip.layer?.cornerRadius=5
        place(chip,654,146,20,20)
        hex.placeholderString="#RRGGBB"
        place(hex,683,144,103,25)
        place(Button("重置"){[weak self] in
            guard let self else{return}
            self.overrides[self.series.indexOfSelectedItem]=nil
            self.updateColor();self.sync()
        },788,140,79,32)
        hint.font = .systemFont(ofSize:12)
        place(hint,395,76,466,52)
        let cancel=Button("取消"){NSApp.stopModal(withCode:.cancel)}
        cancel.keyEquivalent="\u{1b}";apply.keyEquivalent="\r"
        place(cancel,650,18,100,34);place(apply,758,18,106,34)
        for f in [title,range,x,y,lo,hi,step,hex]{f.delegate=self}
        kind.target=self;kind.action=#selector(sync)
        palette.target=self;palette.action=#selector(paletteChanged)
        series.target=self;series.action=#selector(updateColor)
        panel.initialFirstResponder=title
        sync()
    }
    @objc func paletteChanged(){updateColor();sync()}
    @objc func updateColor(){
        let i=series.indexOfSelectedItem
        guard (0..<8).contains(i) else{return}
        let color=overrides[i] ?? Palette.allCases[palette.indexOfSelectedItem].colors[i]
        hex.stringValue="#"+color
        chip.layer?.backgroundColor=tint(color)?.cgColor
    }
    func controlTextDidChange(_ obj:Notification){
        if (obj.object as? NSTextField) === hex,series.indexOfSelectedItem>=0{
            var color=hex.stringValue.uppercased()
            if color.hasPrefix("#"){color.removeFirst()}
            overrides[series.indexOfSelectedItem]=color
            chip.layer?.backgroundColor=color.count==6 ? tint(color)?.cgColor:nil
        }
        sync()
    }
    func draft()throws->Plot{
        var p=original
        let pair=range.stringValue.uppercased().replacingOccurrences(of:"$",with:"").components(separatedBy:":").map{$0.trimmingCharacters(in:.whitespaces)}
        guard pair.count==2,let (r,c)=pos(pair[0]),let (last,col)=pos(pair[1]) else{throw Failure("请填写有效范围，例如 A1:C6。")}
        p.source=Span(r,c,last,col);p.kind=chartKind;p.theme=Palette.allCases[palette.indexOfSelectedItem]
        p.title=String(title.stringValue.prefix(200));p.header=header.state == .on;p.legend=legend.state == .on;p.labels=labels.state == .on
        p.xTitle=x.isEnabled && !x.stringValue.isEmpty ? String(x.stringValue.prefix(60)):nil
        p.yTitle=y.isEnabled && !y.stringValue.isEmpty ? String(y.stringValue.prefix(60)):nil
        p.trend=trend.isEnabled && trend.state == .on ? true:nil
        p.hideGrid=grid.isEnabled && grid.state == .off ? true:nil
        p.legendTop=above.isEnabled && above.state == .on ? true:nil
        p.connectScatter=connected.isEnabled && connected.state == .on ? true:nil
        p.customColors=overrides.isEmpty ? nil:overrides
        p.valueScale=nil
        if lo.isEnabled && [lo,hi,step].contains(where:{!$0.stringValue.isEmpty}){
            guard let a=Double(lo.stringValue),let b=Double(hi.stringValue),let d=Double(step.stringValue) else{throw Failure("请完整填写下限、上限和主刻度间隔，或选择「恢复自动」。")}
            p.valueScale=try ChartScale(a,b,d)
        }
        return p
    }
    @objc func sync(){
        let axes = !chartKind.round && chartKind != .radar
        x.isEnabled=axes;y.isEnabled=axes;grid.isEnabled=axes
        above.isEnabled=axes && legend.state == .on
        trend.isEnabled=chartKind.supportsTrend
        connected.isEnabled=chartKind == .scatter
        for f in [lo,hi,step]{f.isEnabled=axes && chartKind != .percent}
        do{
            let p=try draft(),d=try p.data(calc)
            let names=(p.kind.round ? Array(d.keys.prefix(8)):d.series).enumerated().map{String($0.offset+1)+" · "+String($0.element.prefix(18))}
            if names != series.itemTitles{
                let current=max(0,series.indexOfSelectedItem)
                series.removeAllItems();series.addItems(withTitles:names)
                series.selectItem(at:min(current,names.count-1));updateColor()
            }
            preview.artwork=(p,d);apply.isEnabled=true
            hint.textColor = .secondaryLabelColor
            hint.stringValue=p.kind.round ? "按分类调整颜色，超过 8 项时循环使用。":"可输入六位颜色代码覆盖当前系列。数值轴可自动缩放，或填写上下限和间隔，最多 12 段。"
        }catch{
            preview.artwork=nil;apply.isEnabled=false
            hint.textColor = .systemRed;hint.stringValue=error.localizedDescription
        }
    }
    func run()->Plot?{
        panel.center()
        defer{panel.orderOut(nil)}
        guard NSApp.runModal(for:panel) == .OK else{return nil}
        return preview.artwork?.0
    }
}
