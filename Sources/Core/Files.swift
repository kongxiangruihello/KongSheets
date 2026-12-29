import Foundation
import Darwin
import ZIPFoundation

func xml(_ s:String)->String {
    if !s.utf8.contains(where:{$0==38 || $0==60 || $0==62 || $0==34 || $0==13}){return s}
    return s.replacingOccurrences(of:"&",with:"&amp;").replacingOccurrences(of:"<",with:"&lt;").replacingOccurrences(of:">",with:"&gt;").replacingOccurrences(of:"\"",with:"&quot;").replacingOccurrences(of:"\r",with:"&#13;")
}
private let ns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"
private let rel="http://schemas.openxmlformats.org/officeDocument/2006/relationships"
private let pkg="http://schemas.openxmlformats.org/package/2006/relationships"
private let mime="application/vnd.openxmlformats-officedocument.spreadsheetml"
extension Book {
    public func csv(_ i:Int,separator:String=",")->String {
        let s=sheets[i],keys=s.cells.keys.compactMap(pos),calc=Calculator(self,i)
        let last=keys.map{$0.1}.max() ?? 0
        return "\u{feff}"+(0...(keys.map{$0.0}.max() ?? 0)).map{r in
            (0...last).map{c in
                "\""+calc.display(address(r,c)).replacingOccurrences(of:"\"",with:"\"\"")+"\""
            }.joined(separator:separator)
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
        let limit=Failure("文件超过编辑限制（10 万行、256 列或解压后 64 MB）。")
        let ext=url.pathExtension.lowercased()
        if ext=="csv" || ext=="tsv" {
            guard (try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0)<=64*1024*1024 else{throw limit}
            let data=try Data(contentsOf:url,options:.mappedIfSafe)
            let utf16=data.starts(with:[0xff,0xfe]) || data.starts(with:[0xfe,0xff])
            guard let text=String(data:data,encoding:utf16 ? .utf16 : .utf8) else{throw Failure("请使用 UTF-8 或带 BOM 的 UTF-16 文件。")}
            let rows=try delimited(text,tab:ext=="tsv",maxCells:2000000)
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
        var warnings=Set<String>()
        for entry in zip{
            let path=entry.path
            if path.hasPrefix("xl/pivot"){warnings.insert("Excel 原生透视缓存")}
            if path.hasPrefix("xl/tables/"){warnings.insert("结构化表格")}
            if path.hasPrefix("xl/externalLinks/"){warnings.insert("外部数据连接")}
            if path.hasPrefix("xl/threadedComments/"){warnings.insert("讨论串批注")}
            if path.hasSuffix("vbaProject.bin"){warnings.insert("宏")}
        }
        func part(_ path:String)throws->Data {
            guard let e=zip[path],e.uncompressedSize<=UInt64(budget) else{throw Failure("工作簿部件缺失或过大 \(path)")}
            var data=Data();data.reserveCapacity(Int(e.uncompressedSize))
            _=try zip.extract(e){chunk in
                budget-=chunk.count;guard budget>=0 else{throw limit};data.append(chunk)
            }
            return data
        }
        func document(_ data:Data)throws->XMLDocument{
            let root=try XMLDocument(data:data,options:[.nodeLoadExternalEntitiesNever,.nodePreserveWhitespace]);guard root.rootElement() != nil else{throw Failure("无效的 XML")}
            return root
        }
        func doc(_ path:String)throws->XMLDocument{try document(part(path))}
        func attr(_ n:XMLNode,_ k:String)->String{(n as? XMLElement)?.attribute(forName:k)?.stringValue ?? ""}
        func kids(_ n:XMLNode,_ tag:String)->[XMLNode]{
            (n.children ?? []).filter{$0.kind == .element && $0.localName==tag}
        }
        func txt(_ n:XMLNode)->String{
            let runs=kids(n,"r").flatMap{kids($0,"t")}
            return (kids(n,"t")+runs).compactMap{$0.stringValue}.joined()
        }
        var shared=[String](),rich=[Int:[TextRun]]()
        if zip["xl/sharedStrings.xml"] != nil{
            let strings=try doc("xl/sharedStrings.xml")
            for n in kids(strings.rootElement()!,"si"){
                if let runs=TextRun.read(n){rich[shared.count]=runs}
                shared.append(txt(n))
            }
        }
        let relations=try doc("xl/_rels/workbook.xml.rels")
        let links=kids(relations.rootElement()!,"Relationship")
        let wb=try doc("xl/workbook.xml")
        var palette=WorkbookColors()
        if zip["xl/theme/theme1.xml"] != nil{
            let theme=try doc("xl/theme/theme1.xml")
            palette=WorkbookColors(theme.rootElement())
        }
        var formats=[Format](),colors=[String]()
        if zip["xl/styles.xml"] != nil{
            let styles=try doc("xl/styles.xml")
            formats=readStyles(styles.rootElement()!,palette:palette)
            colors=DataRule.colors(styles.rootElement()!)
        }
        var pivots=[String:PivotSource]()
        var charts=[String:[Plot]]()
        if zip["xl/kongsheets.xml"] != nil{
            let metadata=try doc("xl/kongsheets.xml")
            for item in kids(metadata.rootElement()!,"pivot"){
                if let d=Data(base64Encoded:item.stringValue ?? ""){pivots[attr(item,"sheet")]=try JSONDecoder().decode(PivotSource.self,from:d)}
            }
            for item in kids(metadata.rootElement()!,"plots"){
                guard let data=Data(base64Encoded:item.stringValue ?? "") else{throw Failure("图表信息损坏")}
                let list=try JSONDecoder().decode([Plot].self,from:data)
                guard list.count<=100,Set(list.map{$0.id}).count==list.count else{throw Failure("图表数量或标识异常")}
                for p in list{try p.validate()}
                charts[attr(item,"sheet")]=list
            }
        }
        let printNames=kids(wb.rootElement()!,"definedNames").flatMap{kids($0,"definedName")}
        if printNames.contains(where:{!attribute($0,"name").hasPrefix("_xlnm.Print_")}){warnings.insert("自定义名称或筛选定义")}
        if zip["xl/kongsheets.xml"]==nil{warnings.insert("外部工作簿的主题色、复杂格式、图形效果和高级公式可能简化")}
        b.sheets=[]
        for node in kids(wb.rootElement()!,"sheets").flatMap({kids($0,"sheet")}) {
            let id=attr(node,"r:id")
            guard !id.isEmpty,let link=links.first(where:{attr($0,"Id")==id}) else{throw Failure("工作表引用缺失")}
            let target=attr(link,"Target")
            let path=target.hasPrefix("/") ? String(target.dropFirst()):"xl/"+target
            var bytes=try part(path)
            var s=Sheet(attr(node,"name"))
            var heights=[Int:Int](),hidden=Set<Int>()
            if bytes.count>524288,rich.isEmpty,bytes.range(of:Data("<r>".utf8))==nil,bytes.range(of:Data("<r ".utf8))==nil,let start=bytes.range(of:Data("<sheetData>".utf8)),
               let end=bytes.range(of:Data("</sheetData>".utf8)),start.upperBound<=end.lowerBound,
               bytes.range(of:Data("<!".utf8))==nil{
                let reader=LargeSheet(s.name,formats,shared)
                if !reader.fastRows(bytes,start.upperBound..<end.lowerBound){try reader.parse(bytes)}
                s=reader.sheet;heights=reader.heights;hidden=reader.hidden
                bytes=bytes[..<start.upperBound]+bytes[end.lowerBound...]
            }
            let root=try document(bytes)
            if ["hidden","veryHidden"].contains(attr(node,"state")){s.visibility=attr(node,"state")}
            var protection:[String:String]?
            if let p=kids(root.rootElement()!,"sheetProtection").first as? XMLElement{
                var attrs=[String:String]()
                for item in p.attributes ?? []{if let name=item.name,let value=item.stringValue{attrs[name]=value}}
                protection=attrs
                if attrs["password"] != nil || attrs["hashValue"] != nil{warnings.insert(s.name+" · 密码保护的工作表请在原软件中管理")}
            }
            for (key,title) in [("autoFilter","自动筛选条件"),("oleObjects","嵌入对象"),("controls","表单控件")] where !kids(root.rootElement()!,key).isEmpty{warnings.insert(s.name+" · "+title)}
            s.printing=PrintLayout.load(root.rootElement()!,printNames,b.sheets.count)
            s.pivotSource=pivots[s.name]
            s.charts=charts[s.name]
            s.rules=DataRule.decode(root.rootElement()!,colors)
            s.geometry=try Layout.read(root.rootElement()!)
            if !hidden.isEmpty{s.geometry.hiddenRows=hidden}
            if !heights.isEmpty{s.geometry.heights=heights}
            let rows=kids(root.rootElement()!,"sheetData").flatMap{kids($0,"row")}
            for row in rows{for n in kids(row,"c"){
                let k=attr(n,"r")
                guard let (y,x)=pos(k),y<100000,x<256 else{throw limit}
                var runs:[TextRun]?
                var v=kids(n,"v").first?.stringValue ?? ""
                if let f=kids(n,"f").first {
                    guard let expr=f.stringValue,!expr.isEmpty else{throw Failure("暂不支持共享公式，请在 Excel 中转换后再打开。")}
                    v="="+lookupXML(expr,writing:false)
                }else if attr(n,"t")=="s" {
                    guard let i=Int(v),shared.indices.contains(i) else{throw Failure("共享字符串索引错误")};v=shared[i];runs=rich[i]
                }else if attr(n,"t")=="inlineStr"{v=kids(n,"is").map(txt).joined();runs=TextRun.read(kids(n,"is").first)}
                let style=Int(attr(n,"s")) ?? 0
                var cell=formats.indices.contains(style) ? formats[style].cell(v):Cell(v)
                cell.runs=runs;s.set(k,cell)
            }}
            s.tabColor=palette.resolve(children(children(root.rootElement(),"sheetPr").first,"tabColor").first)
            let resolver=ExcelCharts(doc:doc)
            if let notes=try? resolver.related(path,"comments"),let target=notes.values.first{
                let part=try doc(target)
                for n in kids(part.rootElement()!,"commentList").flatMap({kids($0,"comment")}){
                    let key=attr(n,"ref")
                    guard let (r,c)=pos(key),r<100000,c<256 else{throw limit}
                    var cell=s.cells[key] ?? Cell()
                    cell.note=kids(n,"text").map(txt).joined()
                    s.set(key,cell)
                }
            }
            if s.charts==nil{s.charts=ExcelCharts(doc:doc).load(path,root.rootElement()!,s)}
            try resolver.media(path,root.rootElement()!,&s,part,&warnings)
            s.readSparks(root.rootElement()!)
            if kids(root.rootElement()!,"extLst").contains(where:{kids($0,"ext").contains(where:{attr($0,"uri") != "{05C60535-1F16-4fd2-B633-F4F36F0B64E0}"})}){warnings.insert(s.name+" · 扩展功能")}
            s.protection=protection
            b.sheets.append(s)
        }
        b.compatibility=warnings.isEmpty ? nil:warnings.sorted()
        guard b.sheets.contains(where:{$0.visibility==nil}) else{throw Failure("未找到工作表")}
        return b
    }
    public func write(_ url:URL)throws {
        let data=try pack()
        let check=try Book.decode(Archive(data:data,accessMode:.read))
        guard sheets.count==check.sheets.count,zip(sheets,check.sheets).allSatisfy({
            guard $0.sparks==$1.sparks,$0.protection==$1.protection,$0.visibility==$1.visibility,$0.pictures==$1.pictures,$0.name==$1.name else{return false}
            return  $0.tabColor==$1.tabColor && $0.pivotSource==$1.pivotSource && $0.cells==$1.cells && $0.geometry==$1.geometry && $0.orderedRules==$1.orderedRules && $0.charts==$1.charts && $0.printing==$1.printing}) else{throw Failure("回读校验失败，未覆盖文件。")}
        let staging=url.deletingLastPathComponent().appendingPathComponent(".kongsheets-"+UUID().uuidString)
        try data.write(to:staging,options:.withoutOverwriting)
        guard Darwin.rename(staging.path,url.path)==0 else{
            let code=errno
            unlink(staging.path)
            throw NSError(domain:NSPOSIXErrorDomain,code:Int(code))
        }
    }
    private func pack()throws->Data {
        let z=try Archive(accessMode:.create)
        func add(_ path:String,_ body:String)throws {
            try binary(path,Data(body.utf8))
        }
        func binary(_ path:String,_ d:Data)throws{
            try z.addEntry(with:path,type:.file,uncompressedSize:Int64(d.count),compressionMethod:path.hasPrefix("xl/media/") ? .none:.deflate){p,n in d.subdata(in:Int(p)..<min(d.count,Int(p)+n))}
        }
        try add("_rels/.rels","<Relationships xmlns='\(pkg)'><Relationship Id='rId1' Type='\(rel)/officeDocument' Target='xl/workbook.xml'/></Relationships>")
        var types="<Types xmlns='http://schemas.openxmlformats.org/package/2006/content-types'><Default Extension='rels' ContentType='application/vnd.openxmlformats-package.relationships+xml'/><Default Extension='xml' ContentType='application/xml'/><Override PartName='/xl/workbook.xml' ContentType='\(mime).sheet.main+xml'/><Override PartName='/xl/styles.xml' ContentType='\(mime).styles+xml'/>"
        var wb="<workbook xmlns='\(ns)' xmlns:r='\(rel)'><sheets>"
        var links="<Relationships xmlns='\(pkg)'><Relationship Id='style' Type='\(rel)/styles' Target='styles.xml'/>"
        var table=Styles(),metadata="<KongSheets>"
        var names=""
        // Excel numeric cells accept plain decimal literals up to 15 bytes.
        // Preserve identifiers such as 00123 and exponent-like text verbatim.
        func numeric(_ text:String)->Bool{
            let bytes=text.utf8
            guard !bytes.isEmpty,bytes.count<=15 else{return false}
            var digits=0,leadingZero=false,dot=false,first=true
            for byte in bytes{
                if first && byte==45{first=false;continue}
                first=false
                if byte==46 && !dot && digits>0{dot=true;digits=0;continue}
                guard byte>=48,byte<=57 else{return false}
                if !dot{
                    if digits>0 && leadingZero{return false}
                    if digits==0{leadingZero=byte==48}
                }
                digits+=1
            }
            return digits>0
        }
        for (i,s) in sheets.enumerated(){
            if let p=s.printing{try p.validate();names+=p.names(s.name,i)}
            let path="worksheets/sheet\(i+1).xml"
            types+="<Override PartName='/xl/\(path)' ContentType='\(mime).worksheet+xml'/>"
            let state=s.visibility.map{" state='\($0)'"} ?? ""
            wb+="<sheet\(state) name=\"\(xml(s.name))\" sheetId='\(i+1)' r:id='rId\(i+1)'/>"
            links+="<Relationship Id='rId\(i+1)' Type='\(rel)/worksheet' Target='\(path)'/>"
            var body="<worksheet xmlns='\(ns)'>\(s.properties)\(s.geometry.headings)<sheetData>"
            body.reserveCapacity(min(64*1024*1024,s.cells.count*44))
            var groups=[Int:[(Int,String)]]()
            for k in s.cells.keys{
                guard let (r,c)=pos(k) else{throw Failure("无效的单元格地址")}
                groups[r,default:[]].append((c,k))
            }
            for r in Set(groups.keys).union(s.geometry.heights.keys).union(s.geometry.hiddenRows).sorted(){
                let h=s.geometry.heights[r].map{" ht='\(Double($0)*0.75)' customHeight='1'"} ?? ""
                let hidden=s.geometry.hiddenRows.contains(r) ? " hidden='1'":""
                body+="<row\(hidden)\(h) r='\(r+1)'>"
                for (_,k) in (groups[r] ?? []).sorted(by:{$0.0<$1.0}){
                    let cell=s.cells[k]!,v=cell.raw
                    body+="<c r='\(k)' s='\(table.index(cell))'"
                    if let runs=cell.runs,runs.map({$0.text}).joined()==v{body+=" t='inlineStr'><is>"+runs.map{$0.xmlText}.joined()+"</is></c>"}
                    else if v.first=="="{body+="><f>\(xml(lookupXML(String(v.dropFirst()),writing:true)))</f></c>"}
                    else if numeric(v){body+="><v>\(v)</v></c>"}
                    else{body+=" t='inlineStr'><is><t xml:space='preserve'>\(xml(v))</t></is></c>"}
                }
                body+="</row>"
            }
            if let pivot=s.pivotSource{
                let data=try JSONEncoder().encode(pivot).base64EncodedString()
                metadata+="<pivot sheet=\"\(xml(s.name))\">\(data)</pivot>"
            }
            if let plots=s.charts{
                let data=try JSONEncoder().encode(plots).base64EncodedString()
                metadata+="<plots sheet=\"\(xml(s.name))\">\(data)</plots>"
            }
            var drawing=try saveDrawings(i,&types,binary,add)
            drawing += try s.writeNotes(i+1,&types,drawing,add)
            try add("xl/"+path,body+"</sheetData>\(s.protectionXML)\(s.geometry.trailing)\(DataRule.encode(s.orderedRules))\(s.hyperlinkXML)\(s.printing?.pageXML ?? "")\(drawing)\(s.sparkXML)</worksheet>")
        }
        try add("xl/kongsheets.xml",metadata+"</KongSheets>")
        try add("[Content_Types].xml",types+"</Types>")
        let defined=names.isEmpty ? "":"<definedNames>"+names+"</definedNames>"
        try add("xl/workbook.xml",wb+"</sheets>"+defined+"<calcPr fullCalcOnLoad='1'/></workbook>")
        try add("xl/_rels/workbook.xml.rels",links+"</Relationships>")
        try add("xl/styles.xml",table.xmlText())
        guard let data=z.data else{throw Failure("工作簿打包失败")};return data
    }
}
