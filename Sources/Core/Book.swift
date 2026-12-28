import Foundation
public struct Cell: Codable, Equatable {
    public var raw:String
    public var note:String?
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
    let a=s.prefix(while:{$0.isASCII && $0.isUppercase})
    guard !a.isEmpty,a.count<=3,let r=Int(s.dropFirst(a.count)),(1...1048576).contains(r) else{return nil}
    let c=a.utf8.reduce(0){$0*26+Int($1)-64}
    return c<=16384 ? (r-1,c-1):nil
}
public struct Sheet:Codable {
    public var name:String
    public var pivotSource:PivotSource?
    public var tabColor:String?
    public var layout:Layout?
    public var rules:[DataRule]?
    public var charts:[Plot]?
    public var printing:PrintLayout?
    public var cells=[String:Cell]()
    public init(_ name:String){self.name=name}
    public mutating func set(_ k:String,_ value:Cell){cells[k]=value == Cell() ? nil:value}
    public mutating func shift(rows:Bool,at i:Int,delta d:Int) throws {
        if !(rules ?? []).isEmpty{throw Failure("请先清除本表的验证和条件格式规则，避免插删后范围错位。")}
        // Block structural edits if a formula cannot be safely rewritten.
        let re=try NSRegularExpression(pattern:#"(?i)(?<![A-Z0-9_])(\$?)([A-Z]+)(\$?)([0-9]+)(?![A-Z0-9_(])"#)
        var out=[String:Cell]()
        func moved(_ s:String)throws->String? {
            guard var (r,c)=pos(s.uppercased()) else{throw Failure("引用无效")}
            let x=rows ? r:c
            if x==i && d<0{return nil}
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
        if var l=layout {try l.shift(rows,i,d);layout=l}
        if var plots=charts{for j in plots.indices{try plots[j].shift(rows,i,d)};charts=plots}
        if var settings=printing{try settings.shift(rows,i,d);printing=settings}
        cells=out
    }
}
public struct Book:Codable {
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
