import Foundation
import Darwin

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
private struct RowScanner{
    let data:UnsafeRawBufferPointer
    var i=0
    @inline(__always) mutating func take(_ token:StaticString)->Bool{
        let n=token.utf8CodeUnitCount
        guard n<=data.count-i,memcmp(data.baseAddress!.advanced(by:i),token.utf8Start,n)==0 else{return false}
        i+=n;return true
    }
    @inline(__always) mutating func until(_ delimiter:UInt8)->String?{
        let start=i
        guard let end=memchr(data.baseAddress!.advanced(by:i),Int32(delimiter),data.count-i) else{return nil}
        i=data.baseAddress!.distance(to:UnsafeRawPointer(end))
        return String(bytes:data[start..<i],encoding:.utf8)
    }
    // Verify the row suffix and column bounds directly in the XML buffer.
    mutating func addressKey(_ row:Int,quote:UInt8=39)->String?{
        let start=i
        var column=0,number=0
        while i<data.count,data[i]>=65,data[i]<=90{
            column=column*26+Int(data[i])-64
            guard column<=256 else{return nil}
            i+=1
        }
        guard column>0,i<data.count,data[i] != 48 else{return nil}
        while i<data.count,data[i]>=48,data[i]<=57{
            number=number*10+Int(data[i])-48
            guard number<=100000 else{return nil}
            i+=1
        }
        guard number==row,i<data.count,data[i]==quote else{return nil}
        let key=String(decoding:data[start..<i],as:UTF8.self)
        i+=1
        return key
    }
    mutating func quotedNumber()->Int?{
        guard let token=until(34),take("\""),let n=Int(token) else{return nil}
        return n
    }
    mutating func attribute()->String?{
        guard let v=until(39),take("'") else{return nil}
        return v
    }
    mutating func text()->String?{
        guard var v=until(60) else{return nil}
        if v.contains("&"){
            let initial=v
            for (a,b) in [("&lt;","<"),("&gt;",">"),("&quot;","\""),("&#13;","\r"),("&amp;","&")]{v=v.replacingOccurrences(of:a,with:b)}
            if xml(v) != initial{return nil}
        }
        return v
    }
}
extension LargeSheet{
    func fastRows(_ bytes:Data,_ range:Range<Int>)->Bool{
        guard range.count>524288 else{return false}
        return bytes.withUnsafeBytes{(all:UnsafeRawBufferPointer)->Bool in
            var input=RowScanner(data:UnsafeRawBufferPointer(rebasing:all[range]))
            var cells=[String:Cell](minimumCapacity:min(250000,range.count/39))
            var heights=[Int:Int](),hidden=Set<Int>(),last=0
            let plain=formats.first==Format()
            while input.i<range.count{
                // Common external XLSX rows. Any unrecognised attribute or value
                // abandons the local buffers and replays the complete XML parser.
                if input.take("<row r=\""){
                    guard let row=input.quotedNumber(),row>last,row<=100000,input.take(">") else{return false}
                    last=row
                    while !input.take("</row>"){
                        guard input.take("<c r=\""),let key=input.addressKey(row,quote:34) else{return false}
                        var style=0
                        if input.take(" s=\""){
                            guard let n=input.quotedNumber(),formats.indices.contains(n) else{return false}
                            style=n
                        }
                        let raw:String
                        if input.take(" t=\"n\"><v>") || input.take("><v>"){
                            guard let text=input.until(60),!text.utf8.contains(38),!text.utf8.contains(13),input.take("</v></c>") else{return false}
                            raw=text
                        }else if input.take(" t=\"s\"><v>"){
                            guard let token=input.until(60),let n=Int(token),shared.indices.contains(n),input.take("</v></c>") else{return false}
                            raw=shared[n]
                        }else if input.take(" t=\"inlineStr\"><is><t>"){
                            guard let text=input.text(),!text.utf8.contains(13),input.take("</t></is></c>") else{return false}
                            raw=text
                        }else if input.take("><f>"){
                            guard let f=input.text(),!f.isEmpty,!f.utf8.contains(13),input.take("</f>") else{return false}
                            if input.take("<v>"){
                                guard let cached=input.until(60),!cached.utf8.contains(38),input.take("</v>") else{return false}
                            }
                            guard input.take("</c>") else{return false}
                            raw="="+lookupXML(f,writing:false)
                        }else{return false}
                        if style==0 && (plain || formats.isEmpty) && !raw.isEmpty{cells[key]=Cell(raw)}
                        else{
                            let cell=formats.indices.contains(style) ? formats[style].cell(raw):Cell(raw)
                            cells[key]=cell == Cell() ? nil:cell
                        }
                    }
                    continue
                }
                guard input.take("<row") else{return false}
                var height:Int?
                if input.take(" ht='"){
                    guard let v=input.attribute(),let n=Double(v),n.isFinite,input.take(" customHeight='1'") else{return false}
                    height=Int(min(400,max(20,n/0.75)).rounded())
                }
                let hide=input.take(" hidden='1'")
                guard input.take(" r='"),let label=input.attribute(),let row=Int(label),row>last,row<=100000,input.take(">") else{return false}
                last=row
                if hide{hidden.insert(row-1)}
                if let h=height{heights[row-1]=h}
                while !input.take("</row>"){
                    guard input.take("<c r='"),let key=input.addressKey(row),input.take(" s='") else{return false}
                    let style:Int
                    if input.take("0'"){style=0}
                    else{guard let token=input.attribute(),let n=Int(token) else{return false};style=n}
                    guard formats.indices.contains(style) else{return false}
                    let raw:String
                    if input.take("><v>"){
                        guard let n=input.until(60),!n.utf8.contains(38),input.take("</v></c>") else{return false}
                        raw=n
                    }else if input.take("><f>"){
                        guard let f=input.text(),!f.isEmpty,input.take("</f></c>") else{return false}
                        raw="="+lookupXML(f,writing:false)
                    }else if input.take(" t='inlineStr'><is><t xml:space='preserve'>"){
                        guard let v=input.text(),input.take("</t></is></c>") else{return false}
                        raw=v
                    }else{return false}
                    if style==0 && plain && !raw.isEmpty{cells[key]=Cell(raw)}
                    else{let cell=formats[style].cell(raw);cells[key]=cell == Cell() ? nil:cell}
                }
            }
            sheet.cells=cells;self.heights=heights;self.hidden=hidden
            return true
        }
    }
}
