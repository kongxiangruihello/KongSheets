import Foundation

struct Format:Hashable {
    var formatCode:String?,edges:[String:Edge]?
    var vertical:String?,underline:String?,strike:Bool?,rotation:Int?,indent:Int?,shrink:Bool?
    var unlocked:Bool?
    var bits:Int
    var alignment:String?,wrap:Bool?
    var face:String?,size:Int?,ink:String?,fill:String?,border:Bool?,kind:Int?
    init(_ c:Cell=Cell()){
        unlocked=c.unlocked
        vertical=c.vertical;underline=c.underline;strike=c.strike;rotation=c.rotation;indent=c.indent;shrink=c.shrink
        formatCode=c.formatCode;edges=c.edges
        alignment=c.alignment;wrap=c.wrap
        bits=c.style & 3;face=c.face;size=c.size;ink=c.ink;fill=c.fill ?? (c.style&4==4 ? "D5F2E4":nil);border=c.border;kind=c.kind
    }
    func cell(_ text:String)->Cell{
        var c=Cell(text,bits+(fill=="D5F2E4" ? 4:0))
        c.unlocked=unlocked
        c.vertical=vertical;c.underline=underline;c.strike=strike;c.rotation=rotation;c.indent=indent;c.shrink=shrink
        c.formatCode=formatCode;c.edges=edges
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
        if fmt==items[0]{return 0}
        if let n=indexes[fmt]{return n}
        let n=items.count;items.append(fmt);indexes[fmt]=n;return n
    }
    func xmlText()->String{
        var fonts="",fills="<fill><patternFill patternType='none'/></fill><fill><patternFill patternType='gray125'/></fill>",xfs=""
        var borders="",codes=[String:Int](),numbers=""
        var count=2
        for (i,f) in items.enumerated(){
            let bold=f.bits&1==1 ? "<b/>":"",italic=f.bits&2==2 ? "<i/>":""
            let color=f.ink.map{"<color rgb='FF\($0)'/>"} ?? ""
            let face=xml(f.face ?? "Arial")
            let underline=f.underline.map{"<u val=\"\(xml($0))\"/>"} ?? ""
            let strike=f.strike==true ? "<strike/>":""
            fonts+="<font>\(underline)\(strike)\(bold)\(italic)\(color)<sz val='\(f.size ?? 12)'/><name val=\"\(face)\"/></font>"
            var fill=0
            if let hex=f.fill{fill=count;count+=1;fills+="<fill><patternFill patternType='solid'><fgColor rgb='FF\(hex)'/></patternFill></fill>"}
            let alignment=f.alignment ?? "general"
            let wrapped=f.wrap==true ? 1:0
            var fmt=f.kind ?? 0
            if let code=f.formatCode{
                if codes[code]==nil{
                    let id=164+codes.count;codes[code]=id
                    numbers+="<numFmt numFmtId='\(id)' formatCode=\"\(xml(code))\"/>"
                }
                fmt=codes[code]!
            }
            let sides=f.cell("").borderLines
            borders+="<border>"
            for side in ["left","right","top","bottom"]{
                if let e=sides[side]{borders+="<\(side) style=\"\(xml(e.style))\"><color rgb=\"FF\(xml(e.color))\"/></\(side)>"}
            }
            borders+="</border>"
            var extra=f.vertical.map{" vertical=\"\(xml($0))\""} ?? ""
            if let n=f.rotation{extra+=" textRotation='\(n)'"}
            if let n=f.indent{extra+=" indent='\(n)'"}
            if f.shrink==true{extra+=" shrinkToFit='1'"}
            let protect=f.unlocked==true ? "<protection locked='0'/>":""
            let apply=f.unlocked==true ? " applyProtection='1'":""
            xfs+="<xf numFmtId='\(fmt)' fontId='\(i)' fillId='\(fill)' borderId='\(i)' xfId='0' applyNumberFormat='1' applyFont='1' applyFill='1' applyBorder='1' applyAlignment='1'\(apply)><alignment horizontal='\(alignment)' wrapText='\(wrapped)'\(extra)/>\(protect)</xf>"
        }
        return """
        <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><numFmts count="\(codes.count)">\(numbers)</numFmts><fonts count="\(items.count)">\(fonts)</fonts><fills count="\(count)">\(fills)</fills><borders count="\(items.count)">\(borders)</borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="\(items.count)">\(xfs)</cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>\(DataRule.differential)</styleSheet>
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
    var custom=[Int:String]()
    for n in list("numFmts","numFmt"){
        if let i=Int(attribute(n,"numFmtId")){custom[i]=attribute(n,"formatCode")}
    }
    return list("cellXfs","xf").map{xf in
        func node(_ a:[XMLNode],_ k:String)->XMLNode?{
            let i=Int(attribute(xf,k)) ?? 0;return a.indices.contains(i) ? a[i]:nil
        }
        var f=Format()
        if ["false","0"].contains(attribute(children(xf,"protection").first,"locked")){f.unlocked=true}
        let align=children(xf,"alignment").first
        let vertical=attribute(align,"vertical")
        if ["top","bottom","center","justify","distributed"].contains(vertical){f.vertical=vertical}
        if let n=Int(attribute(align,"textRotation")),(0...180).contains(n) || n==255{f.rotation=n}
        if let n=Int(attribute(align,"indent")),(0...250).contains(n){f.indent=n}
        if ["1","true"].contains(attribute(align,"shrinkToFit")){f.shrink=true}
        let direction=attribute(align,"horizontal")
        if ["left","right","center"].contains(direction){f.alignment=direction}
        if ["1","true"].contains(attribute(align,"wrapText")){f.wrap=true}
        let font=node(fonts,"fontId")
        func enabled(_ k:String)->Bool{guard let flag=children(font,k).first else{return false};return !["0","false"].contains(attribute(flag,"val"))}
        if enabled("strike"){f.strike=true}
        if let u=children(font,"u").first{
            let kind=attribute(u,"val")
            if kind != "none"{f.underline=kind.isEmpty ? "single":kind}
        }
        f.bits=(enabled("b") ? 1:0)+(enabled("i") ? 2:0)
        let name=attribute(children(font,"name").first,"val")
        if !name.isEmpty && name != "Arial"{f.face=name}
        if let pt=Int(attribute(children(font,"sz").first,"val")),(6...96).contains(pt),pt != 12{f.size=pt}
        f.ink=rgb(children(font,"color").first)
        f.fill=rgb(children(children(node(fills,"fillId"),"patternFill").first,"fgColor").first)
        let border=node(borders,"borderId")
        var sides=[String:Edge]()
        for side in ["left","right","top","bottom"]{
            let line=children(border,side).first,style=attribute(line,"style")
            if !style.isEmpty && style != "none"{sides[side]=Edge(style,rgb(children(line,"color").first) ?? "000000")}
        }
        if sides.count==4 && sides.values.allSatisfy({$0 == Edge.basic}){f.border=true}
        else if !sides.isEmpty{f.edges=sides}
        let id=Int(attribute(xf,"numFmtId")) ?? 0
        if let code=custom[id]{f.formatCode=code}
        else if (1...163).contains(id){f.kind=id}
        return f
    }
}
extension Layout {
    var headings:String {
        var out=""
        if fixedCols>0 || fixedRows>0{
            let x=fixedCols,y=fixedRows
            let pane=x==0 ? "bottomLeft":y==0 ? "topRight":"bottomRight"
            out+="<sheetViews><sheetView workbookViewId='0'><pane xSplit='\(x)' ySplit='\(y)' topLeftCell='\(address(y,x))' activePane='\(pane)' state='frozen'/></sheetView></sheetViews>"
        }
        if !widths.isEmpty || !hiddenCols.isEmpty{
            out+="<cols>"
            for i in Set(widths.keys).union(hiddenCols).sorted(){
                let w=widths[i].map{" width='\(Double($0)/7)' customWidth='1'"} ?? ""
                out+="<col min='\(i+1)' max='\(i+1)'\(w) hidden='\(hiddenCols.contains(i) ? 1:0)'/>"
            }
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
            func split(_ key:String,_ limit:Int)->Int{
                guard let n=Double(attribute(p,key)),n.isFinite,n>0 else{return 0}
                return Int(min(n,Double(limit)))
            }
            l.fixedRows=split("ySplit",99999);l.fixedCols=split("xSplit",255)
        }
        var hc=Set<Int>(),hr=Set<Int>()
        for item in children(children(root,"cols").first,"col"){
            guard let a=Int(attribute(item,"min")),let b=Int(attribute(item,"max")),a>=1,a<=b,a<=256 else{continue}
            for i in a...min(b,256){
                if ["true","1"].contains(attribute(item,"hidden")){hc.insert(i-1)}
                if let w=Double(attribute(item,"width")),w.isFinite{l.widths[i-1]=Int(max(38,min(700,w*7)).rounded())}
            }
        }
        for row in children(children(root,"sheetData").first,"row"){
            guard let i=Int(attribute(row,"r")),(1...100000).contains(i) else{continue}
            if ["true","1"].contains(attribute(row,"hidden")){hr.insert(i-1)}
            if let h=Double(attribute(row,"ht")),h.isFinite{l.heights[i-1]=Int(max(20,min(400,h/0.75)).rounded())}
        }
        l.hiddenRows=hr;l.hiddenCols=hc
        for item in children(children(root,"mergeCells").first,"mergeCell"){
            let parts=attribute(item,"ref").split(separator:":")
            guard parts.count==2,let (r,c)=pos(String(parts[0])),let (y,x)=pos(String(parts[1])),max(r,y)<100000,max(c,x)<256 else{throw Failure("合并范围无效")}
            l.merges.append(Span(r,c,y,x))
        }
        return l
    }
}
