import Foundation
import Darwin
import ZIPFoundation

private func xml(_ s:String)->String {
    s.replacingOccurrences(of:"&",with:"&amp;").replacingOccurrences(of:"<",with:"&lt;").replacingOccurrences(of:">",with:"&gt;").replacingOccurrences(of:"\"",with:"&quot;").replacingOccurrences(of:"\r",with:"&#13;")
}
private let ns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"
private let rel="http://schemas.openxmlformats.org/officeDocument/2006/relationships"
private let pkg="http://schemas.openxmlformats.org/package/2006/relationships"
private let mime="application/vnd.openxmlformats-officedocument.spreadsheetml"
extension Book {
    public func csv(_ i:Int)->String {
        let s=sheets[i],keys=s.cells.keys.compactMap(pos),calc=Calculator(s)
        let last=keys.map{$0.1}.max() ?? 0
        return "\u{feff}"+(0...(keys.map{$0.0}.max() ?? 0)).map{r in
            (0...last).map{c in
                "\""+calc.display(address(r,c)).replacingOccurrences(of:"\"",with:"\"\"")+"\""
            }.joined(separator:",")
        }.joined(separator:"\r\n")
    }
    public static func table(_ text:String,separator:Character=",")->[[String]] {
        var rows=[[String]](),row=[String](),v="",quoted=false
        var it=text.drop(while:{$0=="\u{feff}"}).makeIterator()
        var ch=it.next()
        while let c=ch {
            ch=it.next()
            if c=="\"" && (quoted || v.isEmpty){
                if quoted && ch=="\""{v.append(c);ch=it.next()}else{quoted.toggle()}
            }else if !quoted && c==separator{row.append(v);v=""}
            else if !quoted && c.isNewline{row.append(v);rows.append(row);row=[];v=""}
            else{v.append(c)}
        }
        if !row.isEmpty || !v.isEmpty || rows.isEmpty || text.last?.isNewline != true{row.append(v);rows.append(row)}
        return rows
    }
    public static func read(_ url:URL)throws->Book {
        var b=Book()
        let limit=Failure("文件超过首版限制（10 万行、256 列或解压后 64 MB）。")
        if url.pathExtension.lowercased()=="csv" {
            let rows=table(try String(contentsOf:url,encoding:.utf8))
            guard rows.count<=100000 else{throw limit}
            for (r,row) in rows.enumerated(){
                guard row.count<=256 else{throw limit}
                for (c,v) in row.enumerated() where !v.isEmpty{b.sheets[0].set(address(r,c),Cell(v))}
            }
            return b
        }
        return try decode(Archive(url:url,accessMode:.read))
    }
    private static func decode(_ zip:Archive)throws->Book {
        var b=Book()
        let limit=Failure("文件超出编辑限制")
        var budget=64*1024*1024
        func doc(_ path:String)throws->XMLDocument {
            guard let e=zip[path],e.uncompressedSize<=UInt64(budget) else{throw Failure("工作簿部件缺失或过大 \(path)")}
            var data=Data()
            _=try zip.extract(e){chunk in
                budget-=chunk.count;guard budget>=0 else{throw limit};data.append(chunk)
            }
            let root=try XMLDocument(data:data,options:[.nodeLoadExternalEntitiesNever,.nodePreserveWhitespace]);guard root.rootElement() != nil else{throw Failure("无效的 XML")}
            return root
        }
        func attr(_ n:XMLNode,_ k:String)->String{(n as? XMLElement)?.attribute(forName:k)?.stringValue ?? ""}
        func kids(_ n:XMLNode,_ tag:String)->[XMLNode]{
            (n.children ?? []).filter{$0.kind == .element && $0.localName==tag}
        }
        func txt(_ n:XMLNode)->String{
            let runs=kids(n,"r").flatMap{kids($0,"t")}
            return (kids(n,"t")+runs).compactMap{$0.stringValue}.joined()
        }
        var shared=[String]()
        if zip["xl/sharedStrings.xml"] != nil{
            let strings=try doc("xl/sharedStrings.xml")
            shared=kids(strings.rootElement()!,"si").map(txt)
        }
        let relations=try doc("xl/_rels/workbook.xml.rels")
        let links=kids(relations.rootElement()!,"Relationship")
        let wb=try doc("xl/workbook.xml")
        let own=zip["xl/kongsheets.xml"] != nil
        b.sheets=[]
        for node in kids(wb.rootElement()!,"sheets").flatMap({kids($0,"sheet")}) {
            let id=attr(node,"r:id")
            guard !id.isEmpty,let link=links.first(where:{attr($0,"Id")==id}) else{throw Failure("工作表引用缺失")}
            let target=attr(link,"Target")
            let root=try doc(target.hasPrefix("/") ? String(target.dropFirst()):"xl/"+target)
            var s=Sheet(attr(node,"name"))
            let rows=kids(root.rootElement()!,"sheetData").flatMap{kids($0,"row")}
            for n in rows.flatMap({kids($0,"c")}){
                let k=attr(n,"r")
                guard let (y,x)=pos(k),y<100000,x<256 else{throw limit}
                var v=kids(n,"v").first?.stringValue ?? ""
                if let f=kids(n,"f").first {
                    guard let expr=f.stringValue,!expr.isEmpty else{throw Failure("暂不支持共享公式，请在 Excel 中转换后再打开。")}
                    v="="+expr
                }else if attr(n,"t")=="s" {
                    guard let i=Int(v),shared.indices.contains(i) else{throw Failure("共享字符串索引错误")};v=shared[i]
                }else if attr(n,"t")=="inlineStr"{v=kids(n,"is").map(txt).joined()}
                let style=Int(attr(n,"s")) ?? 0
                s.set(k,Cell(v,own && (0...7).contains(style) ? style:0))
            }
            b.sheets.append(s)
        }
        guard !b.sheets.isEmpty else{throw Failure("未找到工作表")}
        return b
    }
    public func write(_ url:URL)throws {
        let data=try pack()
        let check=try Book.decode(Archive(data:data,accessMode:.read))
        guard sheets.count==check.sheets.count,zip(sheets,check.sheets).allSatisfy({$0.name==$1.name && $0.cells==$1.cells}) else{throw Failure("回读校验失败，未覆盖文件。")}
        let staging=url.deletingLastPathComponent().appendingPathComponent(".kongsheets-"+UUID().uuidString)
        try data.write(to:staging,options:.withoutOverwriting)
        guard rename(staging.path,url.path)==0 else{
            let code=errno
            unlink(staging.path)
            throw NSError(domain:NSPOSIXErrorDomain,code:Int(code))
        }
    }
    private func pack()throws->Data {
        let z=try Archive(accessMode:.create)
        func add(_ path:String,_ body:String)throws {
            let d=Data(body.utf8)
            try z.addEntry(with:path,type:.file,uncompressedSize:Int64(d.count),compressionMethod:.deflate){p,n in d.subdata(in:Int(p)..<min(d.count,Int(p)+n))}
        }
        try add("_rels/.rels","<Relationships xmlns='\(pkg)'><Relationship Id='rId1' Type='\(rel)/officeDocument' Target='xl/workbook.xml'/></Relationships>")
        var types="<Types xmlns='http://schemas.openxmlformats.org/package/2006/content-types'><Default Extension='rels' ContentType='application/vnd.openxmlformats-package.relationships+xml'/><Default Extension='xml' ContentType='application/xml'/><Override PartName='/xl/workbook.xml' ContentType='\(mime).sheet.main+xml'/><Override PartName='/xl/styles.xml' ContentType='\(mime).styles+xml'/>"
        var wb="<workbook xmlns='\(ns)' xmlns:r='\(rel)'><sheets>"
        var links="<Relationships xmlns='\(pkg)'><Relationship Id='style' Type='\(rel)/styles' Target='styles.xml'/>"
        for (i,s) in sheets.enumerated(){
            let path="worksheets/sheet\(i+1).xml"
            types+="<Override PartName='/xl/\(path)' ContentType='\(mime).worksheet+xml'/>"
            wb+="<sheet name=\"\(xml(s.name))\" sheetId='\(i+1)' r:id='rId\(i+1)'/>"
            links+="<Relationship Id='rId\(i+1)' Type='\(rel)/worksheet' Target='\(path)'/>"
            var body="<worksheet xmlns='\(ns)'><sheetData>"
            let groups=Dictionary(grouping:s.cells.keys){pos($0)!.0}
            for r in groups.keys.sorted(){
                body+="<row r='\(r+1)'>"
                for k in groups[r]!.sorted(by:{pos($0)!.1<pos($1)!.1}){
                    let cell=s.cells[k]!,v=cell.raw
                    body+="<c r='\(k)' s='\(cell.style)'"
                    if v.first=="="{body+="><f>\(xml(String(v.dropFirst())))</f></c>"}
                    else if Double(v)?.isFinite==true,v.count<=15,v.range(of:"^-?(0|[1-9][0-9]*)([.][0-9]+)?$",options:.regularExpression) != nil{body+="><v>\(v)</v></c>"}
                    else{body+=" t='inlineStr'><is><t xml:space='preserve'>\(xml(v))</t></is></c>"}
                }
                body+="</row>"
            }
            try add("xl/"+path,body+"</sheetData></worksheet>")
        }
        try add("xl/kongsheets.xml","<KongSheets/>")
        try add("[Content_Types].xml",types+"</Types>")
        try add("xl/workbook.xml",wb+"</sheets><calcPr fullCalcOnLoad='1'/></workbook>")
        try add("xl/_rels/workbook.xml.rels",links+"</Relationships>")
        var styles="<styleSheet xmlns='\(ns)'><fonts count='4'>"
        for i in 0..<4 {styles+="<font>"+(i&1==1 ? "<b/>":"")+(i&2==2 ? "<i/>":"")+"<sz val='12'/><name val='Arial'/></font>"}
        styles+="<"+"/fonts><fills count='3'><fill><patternFill patternType='none'/></fill><fill><patternFill patternType='gray125'/></fill><fill><patternFill patternType='solid'><fgColor rgb='FFD5F2E4'/></patternFill></fill></fills><borders count='1'><border/></borders><cellStyleXfs count='1'><xf numFmtId='0' fontId='0' fillId='0' borderId='0'/></cellStyleXfs><cellXfs count='8'>"
        for i in 0..<8 {styles+="<xf numFmtId='0' fontId='\(i%4)' fillId='\(i>=4 ? 2:0)' borderId='0' xfId='0' applyFont='1' applyFill='1'/>"}
        try add("xl/styles.xml",styles+"</cellXfs><cellStyles count='1'><cellStyle name='Normal' xfId='0' builtinId='0'/></cellStyles></styleSheet>")
        guard let data=z.data else{throw Failure("工作簿打包失败")};return data
    }
}
