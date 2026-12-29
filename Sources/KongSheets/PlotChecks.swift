import AppKit
import Core

extension Editor{
    func testCharts()throws{
        var s=Sheet("教学 统计")
        let rows=[["年","选课人数","到课人数"],["2022","45","41"],["2023","57","=B3-2"],["2024","68","65"],["2025","52","50"]]
        for (i,row) in rows.enumerated(){for (j,value) in row.enumerated(){s.set(address(i,j),Cell(value))}}
        var b=Book();b.sheets=[s];change(b,0)
        grid.select(0,0);grid.select(4,2,true)
        insertPlot(.combo)
        guard let id=selectedPlot,let view=plotViews[id] else{throw Failure("create plot")}
        let form=ChartEditor(view.plot,calc)
        let body=form.panel.contentView!
        body.layoutSubtreeIfNeeded()
        guard body.subviews.count>=30,body.subviews.allSatisfy({body.bounds.insetBy(dx:14,dy:12).contains($0.frame)}),
              !form.trend.isEnabled else{throw Failure("Chart editor bounds")}
        for control in body.subviews.compactMap({$0 as? NSButton}) where !(control is NSPopUpButton){
            guard control.frame.width>=control.intrinsicContentSize.width else{throw Failure("Clipped button "+control.title)}
        }
        form.lo.stringValue="0";form.hi.stringValue="100";form.step.stringValue="20"
        form.hex.stringValue="#8E295C"
        form.controlTextDidChange(Notification(name:NSControl.textDidChangeNotification,object:form.hex))
        guard let (draft,preview)=form.preview.artwork,draft.colors[0]=="8E295C",draft.valueScale?.divisions==5,
              view.plot.customColors==nil,PlotArt(draft,preview,svg:true).render().contains("#8E295C") else{throw Failure("live preview")}
        form.hi.stringValue="20";form.sync()
        guard !form.apply.isEnabled,form.preview.artwork==nil else{throw Failure("bad axis accepted")}
        form.hi.stringValue="100";form.sync()
        guard form.apply.isEnabled else{throw Failure("valid axis rejected")}
        print("Verified preview isolation, custom series colors, scale and validation")
        form.kind.selectItem(withTitle:PlotKind.scatter.rawValue);form.sync()
        guard form.trend.isEnabled,form.x.isEnabled else{throw Failure("scatter chart controls")}
        form.kind.selectItem(withTitle:PlotKind.pie.rawValue);form.sync()
        form.range.stringValue="A1:B5";form.sync()
        guard form.apply.isEnabled,!form.lo.isEnabled,form.preview.artwork?.0.valueScale==nil,!form.trend.isEnabled,!form.y.isEnabled else{throw Failure("pie chart controls")}
        print("Verified chart editor margins, checkbox widths and chart type controls")
        let path=ProcessInfo.processInfo.environment["RUNNER_TEMP"] ?? FileManager.default.temporaryDirectory.path
        let folder=URL(fileURLWithPath:path).appendingPathComponent("KongSheets-smoke")
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let before=try view.output("svg")
        grid.select(2,1);formula.stringValue="77";commit()
        let after=try view.output("svg")
        guard before != after,calc.display("C3")=="75" else{throw Failure("chart did not follow updated formula")}
        let basePlot=view.plot
        var plots=[Plot]()
        for (i,kind) in PlotKind.allCases.enumerated(){
            var p=basePlot;p.kind=kind;p.theme=Palette.allCases[i%Palette.allCases.count]
            p.title=kind.rawValue+" · 教学统计";p.labels=true
            p.source=Span(0,0,4,kind.round ? 1:2)
            if kind == .column{p.valueScale=try ChartScale(0,100,20);p.customColors=[0:"8E295C",1:"156288"]}
            if kind == .scatter{p.trend=true;p.xTitle="年份";p.yTitle="人数";p.legendTop=true}
            p.x=120;p.y=50+Double(i)*400
            var copy=p;copy.id=UUID();plots.append(copy)
            view.sync(p)
            for ext in ["png","pdf","svg"]{
                let bytes=try view.output(ext)
                if ext=="svg"{_=try XMLDocument(data:bytes,options:[.nodeLoadExternalEntitiesNever])}
                if ext=="png" && NSImage(data:bytes)==nil{throw Failure("PNG unreadable")}
                if ext=="pdf" && NSPDFImageRep(data:bytes)==nil{throw Failure("PDF unreadable")}
                try bytes.write(to:folder.appendingPathComponent("plot\(i)."+ext))
            }
        }
        let big=try view.output("png4")
        try big.write(to:folder.appendingPathComponent("large.png"))
        for ext in ["docx","pptx"]{try view.output(ext).write(to:folder.appendingPathComponent("plot."+ext))}
        b=book;b.sheets[0].charts=plots
        try b.sheets[0].addSparks(Span(1,1,4,2),at:1,4,byRow:true,bars:false,calc)
        try b.sheets[0].addSparks(Span(1,1,4,2),at:6,0,byRow:false,bars:true,calc)
        let url=folder.appendingPathComponent("plots.xlsx")
        try b.write(url)
        guard try Book.read(url).sheets[0].charts==plots else{throw Failure("chart persistence")}
        var reports=Book()
        let source=Records(book.sheets[0],calc)
        reports.sheets=[try source.statisticalChart(0,cumulative:false),try source.statisticalChart(1,cumulative:true)]
        var types=Sheet("数值类型")
        for (i,v) in ["100","2026","00123","0.25","-105","10.01"].enumerated(){types.set(address(i,0),Cell(v))}
        reports.sheets.append(types)
        try reports.write(folder.appendingPathComponent("academic.xlsx"))
        var demo=Book()
        demo.sheets=[s,try Records(s,Calculator(s)).linkedChart(1,cumulative:true)]
        demo.sheets[0].set("B6",Cell("98"))
        change(demo,1);undo.removeAllActions()
        guard let linked=sheet.charts?.first else{throw Failure("missing linked plot")}
        let plan=try book.refreshingChart(on:1,id:linked.id)
        change(plan.book,1)
        guard sheet.charts?.first?.source.bottom==10 else{throw Failure("refresh range")}
        try plan.book.write(folder.appendingPathComponent("linked.xlsx"))
        undo.undo()
        guard sheet.charts?.first?.source.bottom==8 else{throw Failure("undo refresh")}
        try statisticalAction(15,linked)
        guard index==0,grid.key=="B1" else{throw Failure("jump to source")}
        print("Verified linked chart refresh, undo and source navigation")
        print("Chart checks: 11 types, trendline, sparklines, automatic recalculation, 33 graphics, DOCX/PPTX snapshots, XLSX round trip")
    }
}
