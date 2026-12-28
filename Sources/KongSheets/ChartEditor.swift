import AppKit
import Core

final class ChartEditor:NSObject {
    let panel=NSPanel(contentRect:NSRect(x:0,y:0,width:496,height:490),styleMask:[.titled],backing:.buffered,defer:false)
    let title=NSTextField(),range=NSTextField(),kind=NSPopUpButton(),palette=NSPopUpButton()
    let x=NSTextField(),y=NSTextField()
    let header=NSButton(checkboxWithTitle:"首行为系列名称",target:nil,action:nil)
    let legend=NSButton(checkboxWithTitle:"显示图例",target:nil,action:nil)
    let labels=NSButton(checkboxWithTitle:"标注数值",target:nil,action:nil)
    let grid=NSButton(checkboxWithTitle:"显示网格线",target:nil,action:nil)
    let above=NSButton(checkboxWithTitle:"图例置顶",target:nil,action:nil)
    let trend=NSButton(checkboxWithTitle:"首系列线性趋势线及 R²",target:nil,action:nil)
    let hint=NSTextField(wrappingLabelWithString:"")
    var chartKind:PlotKind{PlotKind.allCases[kind.indexOfSelectedItem]}
    init(_ plot:Plot){
        super.init()
        panel.title="编辑图表";panel.isReleasedWhenClosed=false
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
            let top=440-37*i
            let caption=label(name)
            caption.alignment = .right
            place(caption,22,top+2,78,21)
            place(fields[i],114,top,356,26)
        }
        for (control,on) in [(header,plot.header),(legend,plot.legend),(labels,plot.labels),(above,plot.legendTop==true),(grid,plot.hideGrid != true),(trend,plot.trend==true)]{
            control.state=on ? .on:.off
        }
        place(header,30,213,215,24);place(labels,252,213,216,24)
        place(legend,30,181,215,24);place(above,252,181,216,24)
        place(grid,30,149,215,24);place(trend,252,149,216,24)
        hint.font = .systemFont(ofSize:12);hint.textColor = .secondaryLabelColor
        place(hint,30,79,436,52)
        let cancel=Button("取消"){NSApp.stopModal(withCode:.cancel)}
        let apply=Button("应用"){NSApp.stopModal(withCode:.OK)}
        cancel.keyEquivalent="\u{1b}";apply.keyEquivalent="\r"
        place(cancel,254,19,100,34);place(apply,366,19,106,34)
        kind.target=self;kind.action=#selector(sync)
        legend.target=self;legend.action=#selector(sync)
        panel.initialFirstResponder=title
        sync()
    }
    @objc func sync(){
        let axes = !chartKind.round && chartKind != .radar
        x.isEnabled=axes;y.isEnabled=axes;grid.isEnabled=axes
        above.isEnabled=axes && legend.state == .on
        trend.isEnabled=chartKind.supportsTrend
        switch chartKind{
        case .scatter:hint.stringValue="首列为 X 值，其余列为数据系列。可显示首系列的线性趋势线与 R²。"
        case .line:hint.stringValue="折线图按数据点序号计算趋势线。若要使用实际 X 值，请选择散点图。"
        case .combo:hint.stringValue="最后一个数据系列显示为折线，其他系列显示为柱形。"
        default:hint.stringValue=chartKind.round ? "请选择分类和一列数值。饼图和环形图不使用坐标轴。":"数据范围示例为 A1:C6。趋势线仅适用于散点图和折线图。"
        }
    }
    func run()->Bool{
        panel.center()
        defer{panel.orderOut(nil)}
        return NSApp.runModal(for:panel) == .OK
    }
}
