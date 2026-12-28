import Foundation

public struct Edge:Codable,Hashable{
    public var style:String,color:String
    public init(_ style:String,_ color:String){self.style=style;self.color=color}
    static let basic=Edge("thin","54756B")
}
public struct TextRun:Codable,Equatable{
    public var face:String?,points:Double?,underline:Bool?,strike:Bool?
    public var text:String,bold:Bool,italic:Bool,color:String?
    public init(_ text:String,_ bold:Bool=false,_ italic:Bool=false,_ color:String?=nil){
        self.text=text;self.bold=bold;self.italic=italic;self.color=color
    }
    var xmlText:String{
        let colorTag=color.map{"<color rgb='FF\(xml($0))'/>"} ?? ""
        var more=face.map{"<rFont val=\"\(xml($0))\"/>"} ?? ""
        if let n=points{more+="<sz val='\(n)'/>"}
        if underline==true{more+="<u/>"}
        if strike==true{more+="<strike/>"}
        return "<r><rPr>"+more+(bold ? "<b/>":"")+(italic ? "<i/>":"")+colorTag+"</rPr><t xml:space='preserve'>"+xml(text)+"</t></r>"
    }
    static func read(_ node:XMLNode?)->[TextRun]?{
        let runs=children(node,"r").compactMap{r -> TextRun? in
            let p=children(r,"rPr").first
            func on(_ k:String)->Bool{guard let n=children(p,k).first else{return false};return !["false","0"].contains(attribute(n,"val"))}
            let text=children(r,"t").compactMap{$0.stringValue}.joined()
            guard !text.isEmpty else{return nil}
            let hex=String(attribute(children(p,"color").first,"rgb").suffix(6))
            var item=TextRun(text,on("b"),on("i"),hex.count==6 && hex.allSatisfy{$0.isHexDigit} ? hex:nil)
            let face=attribute(children(p,"rFont").first,"val")
            if !face.isEmpty{item.face=face}
            if let z=Double(attribute(children(p,"sz").first,"val")),z>=1,z<=409{item.points=z}
            if on("u"){item.underline=true}
            if on("strike"){item.strike=true}
            return item
        }
        return runs.isEmpty ? nil:runs
    }
}
public extension Layout{
    var hiddenRows:Set<Int>{get{concealedRows ?? []}set{concealedRows=newValue.isEmpty ? nil:newValue}}
    var hiddenCols:Set<Int>{get{concealedCols ?? []}set{concealedCols=newValue.isEmpty ? nil:newValue}}
    var fixedRows:Int{get{rowCount ?? (freezeRow ? 1:0)}set{freezeRow=newValue>0;rowCount=newValue>1 ? newValue:nil}}
    var fixedCols:Int{get{colCount ?? (freezeCol ? 1:0)}set{freezeCol=newValue>0;colCount=newValue>1 ? newValue:nil}}
}
public extension Cell{
    var borderLines:[String:Edge]{
        if let edges=edges{return edges}
        return border==true ? Dictionary(uniqueKeysWithValues:["left","right","top","bottom"].map{($0,Edge.basic)}):[:]
    }
    func customDisplay(_ n:Double)->String?{
        guard let code=formatCode else{return nil}
        if ["yyyy-mm-dd","yyyy/mm/dd","yyyy年mm月dd日","mm/dd/yyyy","dd/mm/yyyy","yyyy-mm"].contains(code.lowercased()){
            var d=Cell();d.kind=14
            let parts=d.formatted(number(n)).split(separator:"-").map(String.init)
            guard parts.count==3 else{return number(n)}
            return code.lowercased().replacingOccurrences(of:"yyyy",with:parts[0]).replacingOccurrences(of:"mm",with:parts[1]).replacingOccurrences(of:"dd",with:parts[2])
        }
        let first=String(code.prefix(while:{$0 != ";"})).replacingOccurrences(of:"\"",with:"")
        let symbol=first.prefix(while:{"¥￥$€£ ".contains($0)})
        let pattern=first.dropFirst(symbol.count)
        guard pattern.contains("0"),pattern.allSatisfy({"#,0.%".contains($0)}) else{return nil}
        let digits=min(12,pattern.split(separator:".").dropFirst().first?.filter{$0=="0"}.count ?? 0)
        let x=pattern.contains("%") ? n*100:n
        guard x.isFinite else{return nil}
        var value=String(format:"%.*f",digits,abs(x))
        let length=value.prefix(while:{$0 != "."}).count
        if pattern.contains(","){
            for i in stride(from:length-3,through:1,by:-3){value.insert(",",at:value.index(value.startIndex,offsetBy:i))}
        }else{
            let width=pattern.prefix(while:{$0=="0"}).count
            value=String(repeating:"0",count:max(0,width-length))+value
        }
        return (n<0 ? "-":"")+String(symbol)+value+(pattern.contains("%") ? "%":"")
    }
}
