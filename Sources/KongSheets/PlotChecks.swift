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
        let path=ProcessInfo.processInfo.environment["RUNNER_TEMP"] ?? FileManager.default.temporaryDirectory.path
        let folder=URL(fileURLWithPath:path).appendingPathComponent("KongSheets-smoke")
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let before=try view.output("svg")
        grid.select(2,1);formula.stringValue="77";commit()
        let after=try view.output("svg")
        guard before != after,calc.display("C3")=="75" else{throw Failure("chart did not follow updated formula")}
        var plots=[Plot]()
        for (i,kind) in PlotKind.allCases.enumerated(){
            var p=view.plot;p.kind=kind;p.theme=Palette.allCases[i%4]
            p.title=kind.rawValue+" · 教学统计";p.labels=true
            p.source=Span(0,0,4,kind.round ? 1:2)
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
        for ext in ["docx","pptx"]{try view.output(ext).write(to:folder.appendingPathComponent("plot."+ext))}
        b=book;b.sheets[0].charts=plots
        let url=folder.appendingPathComponent("plots.xlsx")
        try b.write(url)
        guard try Book.read(url).sheets[0].charts==plots else{throw Failure("chart persistence")}
        print("Chart checks: 9 types, automatic recalculation, 27 graphics, DOCX/PPTX snapshots, XLSX round trip")
    }
}
