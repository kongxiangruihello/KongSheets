import Foundation

struct Format:Hashable {
    var bits:Int
    var alignment:String?,wrap:Bool?
    var face:String?,size:Int?,ink:String?,fill:String?,border:Bool?,kind:Int?
    init(_ c:Cell=Cell()){
        alignment=c.alignment;wrap=c.wrap
        bits=c.style & 3;face=c.face;size=c.size;ink=c.ink;fill=c.fill ?? (c.style&4==4 ? "D5F2E4":nil);border=c.border;kind=c.kind
    }
    func cell(_ text:String)->Cell{
        var c=Cell(text,bits+(fill=="D5F2E4" ? 4:0))
        c.alignment=alignment;c.wrap=wrap
        c.face=face;c.size=size;c.ink=ink;c.fill=fill=="D5F2E4" ? nil:fill;c.border=border;c.kind=kind
        return c
    }
}
struct Styles {
    var items=[Format()]
    var indexes=[Format():0]
    mutating func index(_ value:Cell)->Int{
        let fmt=Format(value)
        if let n=indexes[fmt]{return n}
        let n=items.count;items.append(fmt);indexes[fmt]=n;return n
    }
    func xmlText()->String{
        var fonts="",fills="<fill><patternFill patternType='none'/></fill><fill><patternFill patternType='gray125'/></fill>",xfs=""
        var count=2
        for (i,f) in items.enumerated(){
            let bold=f.bits&1==1 ? "<b/>":"",italic=f.bits&2==2 ? "<i/>":""
            let color=f.ink.map{"<color rgb='FF\($0)'/>"} ?? ""
            let face=xml(f.face ?? "Arial")
            fonts+="<font>\(bold)\(italic)\(color)<sz val='\(f.size ?? 12)'/><name val=\"\(face)\"/></font>"
            var fill=0
            if let hex=f.fill{fill=count;count+=1;fills+="<fill><patternFill patternType='solid'><fgColor rgb='FF\(hex)'/></patternFill></fill>"}
            let alignment=f.alignment ?? "general"
            let wrapped=f.wrap==true ? 1:0
            xfs+="<xf numFmtId='\(f.kind ?? 0)' fontId='\(i)' fillId='\(fill)' borderId='\(f.border==true ? 1:0)' xfId='0' applyNumberFormat='1' applyFont='1' applyFill='1' applyBorder='1' applyAlignment='1'><alignment horizontal='\(alignment)' wrapText='\(wrapped)'/></xf>"
        }
        let edge=["left","right","top","bottom"].map{"<\($0) style='thin'><color rgb='FF54756B'/></\($0)>"}.joined()
        return """
        <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><fonts count="\(items.count)">\(fonts)</fonts><fills count="\(count)">\(fills)</fills><borders count="2"><border/><border>\(edge)</border></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="\(items.count)">\(xfs)</cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>\(DataRule.differential)</styleSheet>
        """
    }
}
func children(_ n:XMLNode?,_ tag:String)->[XMLNode]{(n?.children ?? []).filter{$0.kind == .element && $0.localName==tag}}
func attribute(_ n:XMLNode?,_ k:String)->String{(n as? XMLElement)?.attribute(forName:k)?.stringValue ?? ""}
func readStyles(_ root:XMLNode)->[Format]{
    func list(_ name:String,_ tag:String)->[XMLNode]{children(children(root,name).first,tag)}
    let fonts=list("fonts","font"),fills=list("fills","fill"),borders=list("borders","border")
    func rgb(_ n:XMLNode?)->String?{
        let v=String(attribute(n,"rgb").suffix(6)).uppercased()
        return v.count==6 && v.allSatisfy{$0.isHexDigit} ? v:nil
    }
    var dates=Set([14,15,16,17,22])
    for num in list("numFmts","numFmt"){
        if let i=Int(attribute(num,"numFmtId")),attribute(num,"formatCode").lowercased().contains("yy"){dates.insert(i)}
    }
    return list("cellXfs","xf").map{xf in
        func node(_ a:[XMLNode],_ k:String)->XMLNode?{
            let i=Int(attribute(xf,k)) ?? 0;return a.indices.contains(i) ? a[i]:nil
        }
        var f=Format()
        let align=children(xf,"alignment").first
        let direction=attribute(align,"horizontal")
        if ["left","right","center"].contains(direction){f.alignment=direction}
        if ["1","true"].contains(attribute(align,"wrapText")){f.wrap=true}
        let font=node(fonts,"fontId")
        func enabled(_ k:String)->Bool{guard let flag=children(font,k).first else{return false};return !["0","false"].contains(attribute(flag,"val"))}
        f.bits=(enabled("b") ? 1:0)+(enabled("i") ? 2:0)
        let name=attribute(children(font,"name").first,"val")
        if !name.isEmpty && name != "Arial"{f.face=name}
        if let pt=Int(attribute(children(font,"sz").first,"val")),(6...96).contains(pt),pt != 12{f.size=pt}
        f.ink=rgb(children(font,"color").first)
        f.fill=rgb(children(children(node(fills,"fillId"),"patternFill").first,"fgColor").first)
        if (node(borders,"borderId")?.children ?? []).contains(where:{!attribute($0,"style").isEmpty}){f.border=true}
        let id=Int(attribute(xf,"numFmtId")) ?? 0
        if dates.contains(id){f.kind=14}else if [9,10].contains(id){f.kind=10}else if [2,4].contains(id){f.kind=2}
        return f
    }
}
extension Layout {
    var headings:String {
        var out=""
        if freezeCol || freezeRow{
            let x=freezeCol ? 1:0,y=freezeRow ? 1:0
            let pane=x==0 ? "bottomLeft":y==0 ? "topRight":"bottomRight"
            out+="<sheetViews><sheetView workbookViewId='0'><pane xSplit='\(x)' ySplit='\(y)' topLeftCell='\(address(y,x))' activePane='\(pane)' state='frozen'/></sheetView></sheetViews>"
        }
        if !widths.isEmpty{
            out+="<cols>"
            for i in widths.keys.sorted(){out+="<col min='\(i+1)' max='\(i+1)' width='\(Double(widths[i]!)/7)' customWidth='1'/>"}
            out+="</cols>"
        }
        return out
    }
    var trailing:String {
        if merges.isEmpty{return ""}
        return "<mergeCells count='\(merges.count)'>"+merges.map{"<mergeCell ref='\($0.ref)'/>"}.joined()+"</mergeCells>"
    }
    static func read(_ root:XMLNode)throws->Layout{
        var l=Layout()
        let view=children(children(root,"sheetViews").first,"sheetView").first
        if let p=children(view,"pane").first,attribute(p,"state").hasPrefix("frozen"){
            l.freezeRow=(Double(attribute(p,"ySplit")) ?? 0)>0;l.freezeCol=(Double(attribute(p,"xSplit")) ?? 0)>0
        }
        for item in children(children(root,"cols").first,"col"){
            guard let a=Int(attribute(item,"min")),let b=Int(attribute(item,"max")),a>=1,a<=b,a<=256,let w=Double(attribute(item,"width")),w.isFinite else{continue}
            for i in a...min(b,256){l.widths[i-1]=Int(max(38,min(700,w*7)).rounded())}
        }
        for row in children(children(root,"sheetData").first,"row"){
            if let i=Int(attribute(row,"r")),(1...100000).contains(i),let h=Double(attribute(row,"ht")),h.isFinite{l.heights[i-1]=Int(max(20,min(400,h/0.75)).rounded())}
        }
        for item in children(children(root,"mergeCells").first,"mergeCell"){
            let parts=attribute(item,"ref").split(separator:":")
            guard parts.count==2,let (r,c)=pos(String(parts[0])),let (y,x)=pos(String(parts[1])),max(r,y)<100000,max(c,x)<256 else{throw Failure("合并范围无效")}
            l.merges.append(Span(r,c,y,x))
        }
        return l
    }
}
