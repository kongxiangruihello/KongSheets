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
