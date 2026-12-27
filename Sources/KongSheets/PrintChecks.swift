import AppKit
import PDFKit
import Core

extension Editor{
    func testPrinting()throws{
        let path=ProcessInfo.processInfo.environment["RUNNER_TEMP"] ?? FileManager.default.temporaryDirectory.path
        let folder=URL(fileURLWithPath:path).appendingPathComponent("KongSheets-smoke")
        var sheet=Sheet("Grades"),summary=Sheet("Summary")
        var name=Cell("Student");name.wrap=true;name.alignment="center"
        sheet.set("A1",name);sheet.set("B1",Cell("Score"))
        for i in 1...70{
            sheet.set(address(i,0),Cell(String(format:"ID%03d",i)))
            sheet.set(address(i,1),Cell(String(60+i%40)))
        }
        var p=PrintLayout()
        p.rowBreaks=[15];p.repeatTop=true;p.header="Course &A";p.footer="Page &P / &N";p.area=Span(0,0,70,1)
        sheet.printing=p
        for i in 0...3{for j in 0...1{let a=address(i,j);summary.set(a,sheet.cells[a]!)}}
        p.paper=1;p.landscape=true;p.fit=2;p.area=nil;p.rowBreaks=[]
        summary.printing=p;summary.charts=[Plot(Span(0,0,3,1),.column,"Grades")]
        var b=Book();b.sheets=[sheet,summary]
        let result=try PrintRenderer.make(b,[0,1])
        let count=result.document.pageCount
        guard count>=5,result.document.page(at:0)!.bounds(for:.mediaBox).width<600,
              result.document.page(at:count-1)!.bounds(for:.mediaBox).width>1180,
              try PrintRenderer.make(b,[1],charts:false).document.pageCount==1 else{throw Failure("PDF page sizes or count")}
        try result.data.write(to:folder.appendingPathComponent("print.pdf"))
        try b.write(folder.appendingPathComponent("print.xlsx"))
        change(b,0)
        let studio=PrintStudio(self)
        guard studio.update(),studio.result?.document.pageCount==count-2 else{throw Failure("Preview check")}
        let source=folder.appendingPathComponent("external.xlsx")
        if FileManager.default.fileExists(atPath:source.path){
            let s=try Book.read(source).sheets[0]
            guard s.charts?.first?.source==Span(0,0,3,1),s.cells["A1"]?.alignment=="center",s.cells["A1"]?.wrap==true,
                  s.printing?.area==Span(0,0,3,1),s.printing?.landscape==true,s.printing?.paper==1 else{
                throw Failure("external import \(String(describing:s.charts)) \(String(describing:s.printing)) \(String(describing:s.cells["A1"]))")
            }
            print("external Excel chart and formatting verified")
        }
        print("print checks: \(count) pages including A4, A3 landscape, chart and preview")
    }
}
