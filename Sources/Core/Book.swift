import Foundation
public struct Cell: Codable, Equatable {
    public var unlocked:Bool?
    public var raw:String{didSet{if raw != oldValue{runs=nil}}}
    public var runs:[TextRun]?,link:String?,formatCode:String?,edges:[String:Edge]?
    public var note:String?
    public var vertical:String?,underline:String?,strike:Bool?,rotation:Int?,indent:Int?,shrink:Bool?
    public var style:Int
    public var alignment:String?,wrap:Bool?
    public var face:String?, size:Int?, ink:String?, fill:String?, border:Bool?, kind:Int?
    public init(_ text:String = "", _ style:Int = 0){raw=text; self.style=style}
}
public func col(_ n:Int)->String {
    (n >= 26 ? col(n/26-1) : "") + String(UnicodeScalar(65+n%26)!)
}
public func address(_ r:Int,_ c:Int)->String {col(c)+String(r+1)}
public func pos(_ s:String)->(Int,Int)? {
    var c=0,r=0,digits=false
    for u in s.utf8{
        if !digits,u>=65,u<=90{c=c*26+Int(u)-64;if c>16384{return nil}}
        else if u>=48,u<=57{digits=true;r=r*10+Int(u)-48;if r>1048576{return nil}}
        else{return nil}
    }
    return r>0 && c>0 ? (r-1,c-1):nil
}
public struct Sheet:Codable {
    public var name:String
    public var protection:[String:String]?
    public var pictures:[SheetPicture]?
    public var visibility:String?
    public var pivotSource:PivotSource?
    public var tabColor:String?
    public var layout:Layout?
    public var rules:[DataRule]?
    public var charts:[Plot]?
    public var sparks:[String:Sparkline]?
    public var printing:PrintLayout?
    public var cells=[String:Cell]()
    public init(_ name:String){self.name=name}
    public mutating func set(_ k:String,_ value:Cell){
        var next=value
        if protected{next.unlocked=cells[k]?.unlocked}
        cells[k]=next == Cell() ? nil:next
    }
    public mutating func shift(rows:Bool,at i:Int,delta d:Int) throws {
        let limit=rows ? 100000:256
        guard (0..<limit).contains(i),(-256...256).contains(d),d != 0,i+abs(d)<=limit else{throw Failure("行列操作超出范围。")}
        if sparks != nil{throw Failure("请先移除迷你图再插删行列，避免引用错位。")}
        if !(rules ?? []).isEmpty{throw Failure("请先清除本表的验证和条件格式规则，避免插删后范围错位。")}
        // Block structural edits if a formula cannot be safely rewritten.
        let re=try NSRegularExpression(pattern:#"(?i)(?<![A-Z0-9_])(\$?)([A-Z]+)(\$?)([0-9]+)(?![A-Z0-9_(])"#)
        var out=[String:Cell]()
        func moved(_ s:String)throws->String? {
            guard var (r,c)=pos(s.uppercased()) else{throw Failure("引用无效")}
            let x=rows ? r:c
            if d<0 && x>=i && x<i-d{return nil}
            if x>=i {if rows{r+=d}else{c+=d}}
            guard r<100000,c<256 else{throw Failure("操作超出编辑范围")}
            return address(r,c)
        }
        for (k,var v) in cells {
            guard let key=try moved(k) else{continue}
            if v.raw.hasPrefix("=") {
                guard !v.raw.contains("!"),!v.raw.contains("\""),!v.raw.contains("[") else{throw Failure("为避免引用错位，请先处理跨表或复杂公式。")}
                let m=NSMutableString(string:v.raw)
                for h in re.matches(in:v.raw,range:NSRange(location:0,length:m.length)).reversed(){
                    func part(_ i:Int)->String{m.substring(with:h.range(at:i))}
                    guard let new=try moved(part(2)+part(4)),let (y,x)=pos(new) else{throw Failure("有公式引用这一行或列，请先调整公式。")}
                    m.replaceCharacters(in:h.range,with:part(1)+col(x)+part(3)+String(y+1))
                }
                v.raw=m as String
            }
            out[key]=v
        }
        var nextLayout=layout,nextCharts=charts,nextPrint=printing
        let step=d>0 ? 1:-1
        for _ in 0..<abs(d){
            try nextLayout?.shift(rows,i,step)
            if let indices=nextCharts?.indices{for j in indices{try nextCharts?[j].shift(rows,i,step)}}
            try nextPrint?.shift(rows,i,step)
        }
        layout=nextLayout;charts=nextCharts;printing=nextPrint
        cells=out
    }
}
public struct Book:Codable {
    public var compatibility:[String]?
    public var sheets=[Sheet("工作表1")]
    public init(){}
}
public struct Failure:LocalizedError {
    public var errorDescription:String?
    public init(_ s:String){errorDescription=s}
}
public func number(_ x:Double)->String {
    guard x.isFinite else{return "#NUM!"}
    return String(format:"%.15g",x)
}
