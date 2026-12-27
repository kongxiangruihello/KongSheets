import Foundation
extension PrintLayout{
    func names(_ sheet:String,_ i:Int)->String{
        let prefix=xml("'"+sheet.replacingOccurrences(of:"'",with:"''")+"'!")
        var result=""
        if let a=area{
            result+="<definedName name='_xlnm.Print_Area' localSheetId='\(i)'>\(prefix)$\(col(a.left))$\(a.top+1):$\(col(a.right))$\(a.bottom+1)</definedName>"
        }
        if repeatTop{
            let n=(area?.top ?? 0)+1
            result+="<definedName name='_xlnm.Print_Titles' localSheetId='\(i)'>\(prefix)$\(n):$\(n)</definedName>"
        }
        return result
    }
    var property:String{"<sheetPr><pageSetUpPr fitToPage='\(fit==0 ? 0:1)'/></sheetPr>"}
    var pageXML:String{
        func inches(_ n:Int)->Double{Double(n)/25.4}
        var s="<printOptions gridLines='\(lines ? 1:0)'/><pageMargins left='\(inches(left))' right='\(inches(right))' top='\(inches(top))' bottom='\(inches(bottom))' header='\(inches(top)/2)' footer='\(inches(bottom)/2)'/>"
        let sizing=fit==0 ? "scale='100'":"fitToWidth='1' fitToHeight='\(fit==2 ? 1:0)'"
        s+="<pageSetup paperSize='\(Self.codes[paper])' orientation='\(landscape ? "landscape":"portrait")' \(sizing)/>"
        s+="<headerFooter><oddHeader>&amp;C\(xml(header))</oddHeader><oddFooter>&amp;C\(xml(footer))</oddFooter></headerFooter>"
        for (tag,ids,end) in [("rowBreaks",rowBreaks,16383),("colBreaks",columnBreaks,1048575)] where !ids.isEmpty{
            s+="<\(tag) count='\(ids.count)' manualBreakCount='\(ids.count)'>"
            for n in ids.sorted(){s+="<brk id='\(n)' min='0' max='\(end)' man='1'/>"}
            s+="</\(tag)>"
        }
        return s
    }
    static func load(_ root:XMLNode,_ names:[XMLNode],_ i:Int)->PrintLayout?{
        let setup=children(root,"pageSetup").first,margin=children(root,"pageMargins").first
        let hf=children(root,"headerFooter").first,options=children(root,"printOptions").first
        let mine=names.filter{Int(attribute($0,"localSheetId"))==i}
        guard setup != nil || margin != nil || hf != nil || !mine.isEmpty || !children(root,"rowBreaks").isEmpty || !children(root,"colBreaks").isEmpty else{return nil}
        var p=PrintLayout()
        p.landscape=attribute(setup,"orientation")=="landscape"
        p.paper=codes.firstIndex(of:Int(attribute(setup,"paperSize")) ?? 9) ?? 0
        p.lines = !["0","false"].contains(attribute(options,"gridLines"))
        if attribute(setup,"fitToWidth")=="1"{p.fit=attribute(setup,"fitToHeight")=="1" ? 2:1}
        else if !attribute(setup,"scale").isEmpty{p.fit=0}
        func mm(_ k:String,_ fallback:Int)->Int{
            guard let n=Double(attribute(margin,k)),n.isFinite else{return fallback}
            return Int(max(5,min(100,n*25.4)).rounded())
        }
        p.left=mm("left",15);p.right=mm("right",15);p.top=mm("top",20);p.bottom=mm("bottom",20)
        func line(_ tag:String,_ fallback:String)->String{
            guard let n=children(hf,tag).first else{return fallback}
            let s=n.stringValue ?? ""
            return s.hasPrefix("&C") ? String(s.dropFirst(2)):s
        }
        p.header=line("oddHeader",p.header);p.footer=line("oddFooter",p.footer)
        for n in mine{
            let ref=String((n.stringValue ?? "").split(separator:"!").last ?? "").replacingOccurrences(of:"$",with:"")
            let parts=ref.components(separatedBy:":")
            if attribute(n,"name")=="_xlnm.Print_Titles"{p.repeatTop=true}
            if attribute(n,"name")=="_xlnm.Print_Area",parts.count<=2,let (r,c)=pos(parts[0]),let (y,x)=pos(parts.last!),max(r,y)<100000,max(c,x)<256{p.area=Span(r,c,y,x)}
        }
        func cuts(_ tag:String,_ limit:Int)->Set<Int>{
            Set(children(children(root,tag).first,"brk").compactMap{Int(attribute($0,"id"))}.filter{$0>0 && $0<limit})
        }
        p.rowBreaks=cuts("rowBreaks",100000);p.columnBreaks=cuts("colBreaks",256)
        return p
    }
}
