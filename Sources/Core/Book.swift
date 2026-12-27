import Foundation
public struct Cell: Codable, Equatable {
    public var raw:String
    public var style:Int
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
    public var layout:Layout?
    public var cells=[String:Cell]()
    public init(_ name:String){self.name=name}
    public mutating func set(_ k:String,_ value:Cell){cells[k]=value == Cell() ? nil:value}
    public mutating func shift(rows:Bool,at i:Int,delta d:Int) throws {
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
public final class Calculator {
    let sheet:Sheet
    var active=Set<String>(), cache=[String:String]()
    public init(_ s:Sheet){sheet=s}
    public func display(_ key:String)->String {
        if let x=cache[key]{return x}
        let raw=sheet.cells[key]?.raw ?? ""
        guard raw.first=="=" else{return raw}
        if active.count>=64 || !active.insert(key).inserted{return "#CYCLE!"}
        defer{active.remove(key)}
        do {
            guard raw.count<4096 else{throw Failure("#VALUE!")}
            var p=Parser(chars:Array(raw.dropFirst().uppercased().replacingOccurrences(of:"$",with:"")),calc:self)
            let x=try p.expr()
            guard p.peek==nil else{throw Failure("#VALUE!")}
            let v=number(x);cache[key]=v;return v
        }catch{cache[key]=error.localizedDescription;return error.localizedDescription}
    }
}
private struct Parser {
    let chars:[Character],calc:Calculator
    var i=0,depth=0
    var peek:Character? {mutating get{while i<chars.count && chars[i].isWhitespace{i+=1};return i<chars.count ? chars[i]:nil}}
    mutating func eat(_ c:Character)->Bool {if peek==c{i+=1;return true};return false}
    mutating func token(_ f:(Character)->Bool)->String {
        _=peek;let start=i
        while i<chars.count && f(chars[i]){i+=1}
        return String(chars[start..<i])
    }
    mutating func expr()throws->Double {
        var x=try term()
        while true{if eat("+"){x+=try term()}else if eat("-"){x-=try term()}else{return x}}
    }
    mutating func term()throws->Double {
        var x=try atom()
        while true{if eat("*"){x*=try atom()}else if eat("/"){let y=try atom();if y==0{throw Failure("#DIV/0!")};x/=y}else{return x}}
    }
    mutating func atom()throws->Double {
        depth+=1;defer{depth-=1}
        guard depth<48 else{throw Failure("#VALUE!")}
        if eat("-"){return try -atom()}
        if eat("+"){return try atom()}
        if eat("("){let x=try expr();guard eat(")") else{throw Failure("#VALUE!")};return x}
        if let x=Double(token({$0.isNumber || $0=="."})){return x}
        let name=token{$0.isLetter || $0.isNumber}
        if pos(name) != nil{
            let v=calc.display(name)
            if v.isEmpty{return 0}
            guard let x=Double(v) else{throw Failure(v.hasPrefix("#") ? v:"#VALUE!")};return x
        }
        guard eat("(") else{throw Failure("#NAME?")}
        var values=[Double]()
        repeat {
            let start=i
            let k=token{$0.isLetter || $0.isNumber}
            if let (r,c)=pos(k),eat(":"){
                guard let (y,x)=pos(token({$0.isLetter || $0.isNumber})),(abs(y-r)+1)*(abs(x-c)+1)<=500000 else{throw Failure("#REF!")}
                for row in min(r,y)...max(r,y){for column in min(c,x)...max(c,x){
                    let key=address(row,column),v=calc.display(key)
                    if v.hasPrefix("#"),calc.sheet.cells[key]?.raw.first=="="{throw Failure(v)}
                    if let n=Double(v){values.append(n)}
                }}
            }else if pos(k) != nil && (peek=="," || peek==")") {
                let v=calc.display(k)
                if let n=Double(v){values.append(n)}else if v.hasPrefix("#"){throw Failure(v)}
            }else{i=start;values.append(try expr())}
        }while eat(",")
        guard eat(")") else{throw Failure("#VALUE!")}
        switch name {
        case "SUM":return values.reduce(0,+)
        case "COUNT":return Double(values.count)
        case "AVERAGE":guard !values.isEmpty else{throw Failure("#DIV/0!")};return values.reduce(0,+)/Double(values.count)
        case "MIN":return values.min() ?? 0
        case "MAX":return values.max() ?? 0
        default:throw Failure("#NAME?")
        }
    }
}
