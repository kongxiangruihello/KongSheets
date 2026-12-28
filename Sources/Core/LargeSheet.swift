import Foundation

// Stream the rows so a large worksheet does not need a DOM node per cell.
final class LargeSheet:NSObject,XMLParserDelegate{
    let formats:[Format],shared:[String]
    var hidden=Set<Int>()
    var sheet:Sheet,heights=[Int:Int]()
    private var failure:Failure?
    private var path=[String]()
    private var key="",kind="",value="",expr:String?,inline="",style=0
    init(_ name:String,_ formats:[Format],_ shared:[String]){
        self.formats=formats;self.shared=shared;sheet=Sheet(name)
    }
    func parse(_ bytes:Data)throws{
        let parser=XMLParser(data:bytes)
        parser.shouldResolveExternalEntities=false
        parser.shouldProcessNamespaces=true
        parser.delegate=self
        guard parser.parse(),failure==nil else{throw failure ?? Failure("无法读取工作表数据")}
    }
    func parser(_ parser:XMLParser,didStartElement tag:String,namespaceURI:String?,qualifiedName:String?,attributes a:[String:String]){
        path.append(tag)
        guard path.count>=3,path[1]=="sheetData",path[2]=="row" else{return}
        if path.count==3,["1","true"].contains(a["hidden"] ?? ""),let i=Int(a["r"] ?? ""),(1...100000).contains(i){hidden.insert(i-1)}
        if path.count==3,let i=Int(a["r"] ?? ""),(1...100000).contains(i),let h=Double(a["ht"] ?? ""),h.isFinite{
            heights[i-1]=Int(max(20,min(400,h/0.75)).rounded())
        }
        if path.count==4,tag=="c"{
            key=a["r"] ?? "";kind=a["t"] ?? "";style=Int(a["s"] ?? "") ?? 0
            value="";expr=nil;inline=""
            guard let (r,c)=pos(key),r<100000,c<256 else{failure=Failure("文件超出编辑限制");parser.abortParsing();return}
        }
        if path.count==5,tag=="f"{expr=""}
    }
    func parser(_ parser:XMLParser,foundCharacters text:String){
        guard path.count>=5,path[1]=="sheetData",path[2]=="row",path[3]=="c" else{return}
        if path.count==5{
            if path[4]=="v"{value+=text}
            if path[4]=="f"{expr?.append(text)}
        }else if path[4]=="is",path.last=="t",path.count==6 || (path.count==7 && path[5]=="r"){inline+=text}
    }
    func parser(_ parser:XMLParser,foundCDATA bytes:Data){self.parser(parser,foundCharacters:String(decoding:bytes,as:UTF8.self))}
    func parser(_ parser:XMLParser,didEndElement tag:String,namespaceURI:String?,qualifiedName:String?){
        defer{path.removeLast()}
        guard path.count==4,path[1]=="sheetData",path[2]=="row",tag=="c" else{return}
        if let f=expr{
            guard !f.isEmpty else{failure=Failure("暂不支持共享公式，请在 Excel 中转换后再打开。");parser.abortParsing();return}
            value="="+lookupXML(f,writing:false)
        }else if kind=="s"{
            guard let i=Int(value),shared.indices.contains(i) else{failure=Failure("共享字符串索引错误");parser.abortParsing();return}
            value=shared[i]
        }else if kind=="inlineStr"{value=inline}
        sheet.set(key,formats.indices.contains(style) ? formats[style].cell(value):Cell(value))
    }
}

// A narrow path for the flat worksheet grammar emitted by our XLSX writer.
// Consume every token, never interpolate entities or guess unfamiliar markup.
// External dialects, rich text, dates with other syntax etc. use XMLParser.
private let simpleRows=try! NSRegularExpression(pattern:#"<row(?: ht='([0-9.]+)' customHeight='1')?( hidden='1')? r='([0-9]+)'>|(</row>)|<c r='([A-Z]{1,2}[0-9]+)' s='([0-9]+)'(?:><v>(-?[0-9]+(?:\.[0-9]+)?)</v>|><f>([^<>&\r]+)</f>| t='inlineStr'><is><t xml:space='preserve'>([^<>]*+)</t></is>)</c>"#)
extension LargeSheet{
    func fastRows(_ bytes:Data,_ range:Range<Int>)->Bool{
        guard range.count>524288,bytes[range].starts(with:Data("<row".utf8)),
              let source=String(data:bytes[range],encoding:.utf8) else{return false}
        let text=source as NSString,full=NSRange(location:0,length:text.length)
        var cursor=0,inside=false,row=0
        var cells=[String:Cell](minimumCapacity:min(250000,range.count/42))
        var heights=[Int:Int](),hidden=Set<Int>()
        let plain=formats.first==Format()
        simpleRows.enumerateMatches(in:source,range:full){match,_,stop in
            guard let m=match,m.range.location==cursor else{stop.pointee=true;return}
            func has(_ i:Int)->Bool{m.range(at:i).location != NSNotFound}
            func field(_ i:Int)->String{text.substring(with:m.range(at:i))}
            if has(3){
                guard !inside,let n=Int(field(3)),n>row,n<=100000 else{stop.pointee=true;return}
                row=n;inside=true
                if has(1){
                    guard let h=Double(field(1)),h.isFinite else{stop.pointee=true;return}
                    heights[row-1]=Int(min(400,max(20,h/0.75)).rounded())
                }
                if has(2){hidden.insert(row-1)}
            }else if has(4){
                guard inside else{stop.pointee=true;return};inside=false
            }else{
                let k=field(5)
                guard inside,let (y,x)=pos(k),x<256,y==row-1,let style=Int(field(6)),self.formats.indices.contains(style) else{stop.pointee=true;return}
                let raw:String
                if has(7){raw=field(7)}
                else if has(8){raw="="+lookupXML(field(8),writing:false)}
                else{
                    var value=field(9)
                    if value.contains("&"){
                        for (key,s) in [("&lt;","<"),("&gt;",">"),("&quot;","\""),("&#13;","\r")]{value=value.replacingOccurrences(of:key,with:s)}
                        if value.replacingOccurrences(of:"&amp;",with:"").contains("&"){stop.pointee=true;return}
                        value=value.replacingOccurrences(of:"&amp;",with:"&")
                    }
                    raw=value
                }
                if style==0 && plain && !raw.isEmpty{cells[k]=Cell(raw)}
                else{let cell=self.formats[style].cell(raw);cells[k]=cell == Cell() ? nil:cell}
            }
            cursor=NSMaxRange(m.range)
        }
        guard !inside,cursor==full.length else{return false}
        sheet.cells=cells;self.heights=heights;self.hidden=hidden
        return true
    }
}
