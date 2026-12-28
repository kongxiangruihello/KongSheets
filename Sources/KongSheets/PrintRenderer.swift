import AppKit
import PDFKit
import Core

struct PrintResult{
    let data:Data
    let document:PDFDocument
    let descriptions:[String]
    let smallestScale:Double
}
enum PrintRenderer{
    private struct Batch{
        let index:Int,plan:PagePlan,charts:[Plot],pictures:[SheetPicture]
    }
    static func make(_ source:Book,_ indices:[Int],charts:Bool=true)throws->PrintResult{
        var book=source
        var items=[Batch](),total=0,smallest=1.0
        for i in indices where book.sheets[i].visibility==nil{
            var rows=TextRows()
            let layout=rows.layout(book.sheets[i],Calculator(book,i),printing:true)
            book.sheets[i].geometry=layout
            let sheet=book.sheets[i],p=sheet.printing ?? PrintLayout()
            let plan=try PagePlan(sheet,p)
            let plots=charts ? (sheet.charts ?? []).filter{plot in
                guard let a=p.area else{return true}
                return a.contains(plot.source.top,plot.source.left) && a.contains(plot.source.bottom,plot.source.right)
            }:[]
            let pics=charts && p.area==nil ? (sheet.pictures ?? []):[]
            items.append(Batch(index:i,plan:plan,charts:plots,pictures:pics))
            total+=plan.pages.count+plots.count+pics.count
            smallest=min(smallest,plan.scale)
        }
        guard total>0,total<=3000 else{throw Failure("请选择 1 至 3,000 页的打印范围。")}
        let bytes=NSMutableData()
        var box=CGRect(origin:.zero,size:items[0].plan.settings.size)
        guard let consumer=CGDataConsumer(data:bytes as CFMutableData),let cg=CGContext(consumer:consumer,mediaBox:&box,nil) else{throw Failure("无法创建 PDF。")}
        var pages=[String]()
        let calc=Calculator(book,indices[0])
        for item in items{
            calc.select(item.index)
            let s=book.sheets[item.index],p=item.plan.settings,frame=p.content
            for page in 0..<(item.plan.pages.count+item.charts.count+item.pictures.count){
                try autoreleasepool{
                    var media=CGRect(origin:CGPoint.zero,size:p.size)
                    let bounds=Data(bytes:&media,count:MemoryLayout<CGRect>.size)
                    cg.beginPDFPage([kCGPDFContextMediaBox as String:bounds] as CFDictionary)
                    cg.saveGState()
                    cg.translateBy(x:0,y:p.size.height);cg.scaleBy(x:1,y:-1)
                    NSGraphicsContext.saveGraphicsState()
                    NSGraphicsContext.current=NSGraphicsContext(cgContext:cg,flipped:true)
                    defer{NSGraphicsContext.restoreGraphicsState();cg.restoreGState();cg.endPDFPage()}
                    func running(_ value:String,_ y:CGFloat){
                        let line=value.replacingOccurrences(of:"&P",with:String(pages.count+1)).replacingOccurrences(of:"&N",with:String(total)).replacingOccurrences(of:"&A",with:s.name)
                        let style=NSMutableParagraphStyle();style.alignment = .center;style.lineBreakMode = .byTruncatingTail
                        (line as NSString).draw(in:NSRect(x:frame.minX,y:y-6,width:frame.width,height:13),withAttributes:[.font:NSFont.systemFont(ofSize:9),.foregroundColor:NSColor.darkGray,.paragraphStyle:style])
                    }
                    running(p.header,frame.minY/2);running(p.footer,(frame.maxY+p.size.height)/2)
                    cg.clip(to:frame)
                    cg.translateBy(x:frame.minX,y:frame.minY)
                    if page<item.plan.pages.count{
                        let block=item.plan.pages[page]
                        let r=block.rows,c=block.columns
                        let first=p.repeatTop && r.count>1 && r[1]>r[0]+1 ? r[1]:r[0]
                        pages.append(s.name+"  ·  "+address(first,c[0])+":"+address(r.last!,c.last!))
                        cg.scaleBy(x:item.plan.scale,y:item.plan.scale)
                        table(s,block,p,calc)
                    }else if page>=item.plan.pages.count+item.charts.count{
                        let i=page-item.plan.pages.count-item.charts.count
                        guard let image=NSImage(data:item.pictures[i].data),image.size.width>0,image.size.height>0 else{throw Failure("无法读取图片")}
                        let scale=min(frame.width/image.size.width,frame.height/image.size.height)
                        let w=image.size.width*scale,h=image.size.height*scale
                        image.draw(in:NSRect(x:(frame.width-w)/2,y:(frame.height-h)/2,width:w,height:h),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
                        pages.append(s.name+" · 图片 "+String(i+1))
                    }else{
                        let plot=item.charts[page-item.plan.pages.count]
                        pages.append(s.name+"  ·  "+plot.title)
                        let art=PlotArt(plot,try plot.data(calc))
                        let scale=min(frame.width/art.w,frame.height/art.h)
                        cg.translateBy(x:(frame.width-art.w*scale)/2,y:(frame.height-art.h*scale)/2)
                        cg.scaleBy(x:scale,y:scale);_=art.render()
                    }
                }
            }
        }
        cg.closePDF()
        let data=bytes as Data
        guard let pdf=PDFDocument(data:data),pdf.pageCount==total else{throw Failure("PDF 回读失败，请缩小范围重试。")}
        return PrintResult(data:data,document:pdf,descriptions:pages,smallestScale:smallest)
    }
    private static func table(_ sheet:Sheet,_ page:PrintPage,_ p:PrintLayout,_ calc:Calculator){
        let l=sheet.geometry
        let rows=page.rows,cols=page.columns
        let rowHeight=rows.map{PagePlan.row($0,l)},colWidth=cols.map{PagePlan.column($0,l)}
        var y=0.0,seen=Set<String>()
        for (i,r) in rows.enumerated(){
            var x=0.0
            for (j,c) in cols.enumerated(){
                defer{x+=colWidth[j]}
                var w=colWidth[j],h=rowHeight[i],key=address(r,c)
                if let m=l.merges.first(where:{$0.contains(r,c)}){
                    guard seen.insert(m.first).inserted else{continue}
                    if m.contains(rows[0],cols[0]) || (rows.contains(m.top) && cols.contains(m.left)){key=m.first}
                    for q in (j+1)..<cols.count{if cols[q]>m.right{break};w+=colWidth[q]}
                    for q in (i+1)..<rows.count{if rows[q]>m.bottom{break};h+=rowHeight[q]}
                }
                let cell=sheet.cells[key] ?? Cell(),raw=calc.display(key)
                let rect=CGRect(x:x,y:y,width:w,height:h)
                let conditional=sheet.rules?.first{$0.color != nil && $0.area.contains(r,c) && $0.matches(raw)}
                if let bg=tint(conditional?.color ?? cell.fill ?? (cell.style&4==4 ? "D5F2E4":nil)){
                    bg.setFill();rect.fill()
                }
                let inset=Indicator(sheet,calc,r,c,raw)?.draw(rect) ?? 0
                if p.lines || cell.border==true{
                    (cell.border==true ? NSColor.darkGray:NSColor(white:0.76,alpha:1)).setStroke()
                    let border=NSBezierPath(rect:rect);border.lineWidth=cell.border==true ? 0.7:0.35;border.stroke()
                }
                cell.drawEdges(rect)
                if raw.isEmpty{sheet.sparks?[key]?.draw(rect,calc);continue}
                let size=min(Double(cell.size ?? 12)*0.8,h*0.68)
                var font=cell.face.flatMap{NSFont(name:$0,size:size)} ?? NSFont.systemFont(ofSize:size)
                if cell.style&1==1{font=NSFontManager.shared.convert(font,toHaveTrait:.boldFontMask)}
                if cell.style&2==2{font=NSFontManager.shared.convert(font,toHaveTrait:.italicFontMask)}
                let para=NSMutableParagraphStyle()
                para.alignment=cell.alignment=="center" ? .center:cell.alignment=="right" || (cell.alignment==nil && Double(raw) != nil) ? .right:.left
                para.lineBreakMode=cell.multiline(raw) ? .byCharWrapping:.byTruncatingTail
                let value=cell.attributed(cell.formatted(raw),font,tint(cell.ink) ?? NSColor.black,para)
                let limit=NSSize(width:max(1,w-6-inset),height:CGFloat.greatestFiniteMagnitude)
                let measured=ceil(value.boundingRect(with:limit,options:[.usesLineFragmentOrigin,.usesFontLeading]).height)
                let gap=max(0,h-measured-1)
                let top:CGFloat
                switch cell.vertical{
                case "top":top=0
                case "center":top=gap/2
                case "bottom":top=gap
                default:top=cell.multiline(raw) ? 1:gap/2
                }
                value.draw(in:NSRect(x:x+3+inset,y:y+top,width:w-6-inset,height:h-top))
            }
            y+=rowHeight[i]
        }
    }
}
