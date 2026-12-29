import Foundation

enum Value {
    case blank, num(Double), text(String), flag(Bool), range([Value],Int)
    var string:String {
        switch self {
        case .blank:return ""
        case .num(let n):return number(n)
        case .text(let t):return t
        case .flag(let b):return b ? "TRUE":"FALSE"
        case .range:return "#VALUE!"
        }
    }
    var items:[Value]{if case .range(let a,_)=self{return a};return [self]}
    var numeric:Double?{if case .num(let n)=self{return n};return nil}
    var isBlank:Bool{if case .blank=self{return true};return false}
    func double()throws->Double {
        switch self {
        case .blank:return 0
        case .flag(let b):return b ? 1:0
        case .num(let n):guard n.isFinite else{throw Failure("#NUM!")};return n
        default:guard let n=Double(string),n.isFinite else{throw Failure("#VALUE!")};return n
        }
    }
    func int()throws->Int{
        let x=try double();guard abs(x)<=1e9 else{throw Failure("#NUM!")};return Int(x)
    }
    func bool()throws->Bool {
        if string.uppercased()=="TRUE"{return true}
        if string.uppercased()=="FALSE"{return false}
        return try double() != 0
    }
    func compare(_ op:String,_ other:Value)->Bool {
        let order:Int
        if let a=numeric ?? (isBlank ? 0:nil),let b=other.numeric ?? (other.isBlank ? 0:nil) {
            order=a==b ? 0:(a<b ? -1:1)
        }else{order=string.caseInsensitiveCompare(other.string).rawValue}
        switch op {
        case "=":return order==0
        case "<>":return order != 0
        case ">":return order>0
        case "<":return order<0
        case ">=":return order>=0
        default:return order<=0
        }
    }
}
private indirect enum Expr {
    case value(Value),ref(String?,Span),call(String,[Expr]),op(String,Expr,Expr)
}
private final class Parser {
    let chars:[Character]
    var i=0,depth=0,nodes=0
    init(_ formula:String){chars=Array(formula.dropFirst())}
    var peek:Character?{while i<chars.count && chars[i].isWhitespace{i+=1};return i<chars.count ? chars[i]:nil}
    func eat(_ ch:Character)->Bool{if peek==ch{i+=1;return true};return false}
    func token(_ f:(Character)->Bool)->String{
        _=peek;let start=i
        while i<chars.count && f(chars[i]){i+=1}
        return String(chars[start..<i])
    }
    func word()->String{token{$0.isLetter || $0.isNumber || "_.$".contains($0)}}
    func quoted(_ q:Character)throws->String{
        i+=1;var t=""
        while i<chars.count{
            let a=chars[i];i+=1
            if a==q{
                if i==chars.count || chars[i] != q{return t}
                i+=1
            }
            t.append(a)
        }
        throw Failure("#VALUE!")
    }
    func parse()throws->Expr{
        let e=try expr();guard peek==nil else{throw Failure("#VALUE!")};return e
    }
    func expr(_ minimum:Int=0)throws->Expr{
        depth+=1;nodes+=1;defer{depth-=1}
        guard depth<48,nodes<=256 else{throw Failure("#LIMIT!")}
        var a=try primary()
        while let c=peek{
            let prec:Int
            switch c{
            case "=","<",">":prec=1
            case "&":prec=2
            case "+","-":prec=3
            case "*","/":prec=4
            case "^":prec=5
            default:return a
            }
            if prec<minimum{return a}
            i+=1;var op=String(c)
            if c=="<" || c==">"{
                if eat("="){op+="="}else if c=="<" && eat(">"){op+=">"}
            }
            a = .op(op,a,try expr(prec+1))
        }
        return a
    }
    func primary()throws->Expr{
        let a=try atom()
        return eat("%") ? .op("/",a,.value(.num(100))):a
    }
    func atom()throws->Expr{
        guard let c=peek else{throw Failure("#VALUE!")}
        if eat("-"){return .op("-",.value(.num(0)),try expr(6))}
        if eat("+"){return try expr(6)}
        if eat("("){let a=try expr();guard eat(")") else{throw Failure("#VALUE!")};return a}
        if c=="\""{return .value(.text(try quoted(c)))}
        var sheet:String?
        var name=c=="'" ? try quoted(c):word()
        if eat("!"){sheet=name;name=word()}
        else if c=="'"{throw Failure("#REF!")}
        name=name.uppercased()
        if sheet==nil{
            if let n=Double(name),n.isFinite{return .value(.num(n))}
            if eat("("){
                var args=[Expr]()
                if !eat(")"){
                    repeat{args.append(try expr())}while eat(",")
                    guard eat(")") else{throw Failure("#VALUE!")}
                }
                return .call(name=="_XLFN.XLOOKUP" ? "XLOOKUP":name,args)
            }
            if name=="TRUE" || name=="FALSE"{return .value(.flag(name=="TRUE"))}
        }
        guard let (r,c1)=pos(name.replacingOccurrences(of:"$",with:"")) else{throw Failure("#NAME?")}
        if eat(":"){
            guard let (y,x)=pos(word().uppercased().replacingOccurrences(of:"$",with:"")) else{throw Failure("#REF!")}
            return .ref(sheet,Span(r,c1,y,x))
        }
        return .ref(sheet,Span(r,c1,r,c1))
    }
}

private struct Key:Hashable {let sheet:Int;let address:String}
public final class Calculator {
    private var book:Book
    private var index:Int
    private var active=Set<Key>(),cache=[Key:Value]()
    private var links=[Key:Set<Key>](),sources=[Key:Set<Key>]()
    private var regions=[Key:[(Int,Span)]]()
    private struct Bucket:Hashable {let sheet:Int;let block:Int}
    private var buckets=[Bucket:Set<Key>]()
    private func blocks(_ sheet:Int,_ span:Span)->[Bucket]{
        (span.top/256...span.bottom/256).map{Bucket(sheet:sheet,block:$0)}
    }
    private var bounds=[String:(Double,Double)]()
    public func fraction(_ x:Double,in a:Span)->Double{
        let key=a.ref
        if bounds[key]==nil{
            var lo=x,hi=x
            let cells=book.sheets[index].cells
            func include(_ k:String){
                if let n=Double(display(k)),n.isFinite{lo=min(lo,n);hi=max(hi,n)}
            }
            if (a.bottom-a.top+1)*(a.right-a.left+1)<cells.count{
                for r in a.top...a.bottom{for c in a.left...a.right{
                    let key=address(r,c)
                    if cells[key] != nil{include(key)}
                }}
            }else{
                for k in cells.keys{if let (r,c)=pos(k),a.contains(r,c){include(k)}}
            }
            bounds[key]=(lo,hi)
        }
        let (lo,hi)=bounds[key]!
        guard hi>lo else{return 0.5}
        let t=(x-lo)/(hi-lo)
        return t.isFinite ? max(0,min(1,t)):0.5
    }
    private var budget=0
    public private(set) var evaluations=0
    public convenience init(_ s:Sheet){var b=Book();b.sheets=[s];self.init(b,0)}
    public init(_ b:Book,_ i:Int){book=b;index=i}
    public func select(_ i:Int){bounds.removeAll();index=i}
    private func unlink(_ k:Key){
        for src in sources.removeValue(forKey:k) ?? []{
            links[src]?.remove(k)
            if links[src]?.isEmpty==true{links[src]=nil}
        }
        for (sheet,span) in regions.removeValue(forKey:k) ?? []{
            for bucket in blocks(sheet,span){
                buckets[bucket]?.remove(k)
                if buckets[bucket]?.isEmpty==true{buckets[bucket]=nil}
            }
        }
        cache[k]=nil
    }
    public func update(_ b:Book,sheet:Int,key:String){
        update(b,sheet:sheet,keys:[key])
    }
    // Only use for edits confined to the supplied cells on one sheet.
    public func update(_ b:Book,sheet:Int,keys:[String]){
        bounds.removeAll();book=b;index=sheet
        var queue=keys.map{Key(sheet:sheet,address:$0)},seen=Set<Key>()
        while let k=queue.popLast(){
            if !seen.insert(k).inserted{continue}
            if let users=links[k]{queue.append(contentsOf:users)}
            if let (r,c)=pos(k.address){
                let bucket=Bucket(sheet:k.sheet,block:r/256)
                for dst in buckets[bucket] ?? []{
                    if regions[dst]?.contains(where:{$0.0==k.sheet && $0.1.contains(r,c)})==true{queue.append(dst)}
                }
            }
            unlink(k)
        }
    }
    public func display(_ key:String)->String{
        if let raw=book.sheets[index].cells[key]?.raw,!raw.hasPrefix("="){return raw}
        budget=1000000
        do{return try read(Key(sheet:index,address:key)).string}
        catch{return error.localizedDescription}
    }
    private func read(_ k:Key)throws->Value{
        if let v=cache[k]{return v}
        guard let raw=book.sheets[k.sheet].cells[k.address]?.raw,!raw.isEmpty else{return .blank}
        if !raw.hasPrefix("="){
            if let n=Double(raw),n.isFinite,raw.count<=15,!(raw.hasPrefix("0") && raw.count>1 && !raw.hasPrefix("0.")){return .num(n)}
            return .text(raw)
        }
        guard !active.contains(k) else{throw Failure("#CYCLE!")}
        guard active.count<48,raw.count<=4096 else{throw Failure("#LIMIT!")}
        active.insert(k);defer{active.remove(k)}
        unlink(k);evaluations+=1
        let tree=try Parser(raw).parse()
        var value=try eval(tree,k)
        if case .range=value{throw Failure("#VALUE!")}
        if value.isBlank{value = .num(0)}
        if let n=value.numeric,!n.isFinite{throw Failure("#NUM!")}
        cache[k]=value
        return value
    }
    private func eval(_ e:Expr,_ k:Key)throws->Value{
        budget-=1;guard budget>=0 else{throw Failure("#LIMIT!")}
        switch e{
        case .value(let value):return value
        case .ref(let name,let s):
            var i=k.sheet
            if let sheet=name{
                guard let j=book.sheets.firstIndex(where:{$0.name.caseInsensitiveCompare(sheet) == .orderedSame}) else{throw Failure("#REF!")}
                i=j
            }
            let width=s.right-s.left+1,count=width*(s.bottom-s.top+1)
            if count==1{
                let src=Key(sheet:i,address:s.first)
                links[src,default:[]].insert(k);sources[k,default:[]].insert(src)
                return try read(src)
            }
            budget-=count
            guard count<=500000,budget>=0 else{throw Failure("#LIMIT!")}
            regions[k,default:[]].append((i,s))
            for bucket in blocks(i,s){buckets[bucket,default:[]].insert(k)}
            var values=[Value]();values.reserveCapacity(count)
            for r in s.top...s.bottom{for c in s.left...s.right{values.append(try read(Key(sheet:i,address:address(r,c))))}}
            return .range(values,width)
        case .op(let op,let lhs,let rhs):
            let a=try eval(lhs,k),b=try eval(rhs,k)
            if op=="&"{guard a.string.utf8.count+b.string.utf8.count<=131072 else{throw Failure("#LIMIT!")};return .text(a.string+b.string)}
            if ["=","<>",">","<",">=","<="].contains(op){return .flag(a.compare(op,b))}
            let x=try a.double(),y=try b.double()
            let n:Double
            switch op{
            case "+":n=x+y
            case "-":n=x-y
            case "*":n=x*y
            case "^":n=pow(x,y)
            default:guard y != 0 else{throw Failure("#DIV/0!")};n=x/y
            }
            guard n.isFinite else{throw Failure("#NUM!")}
            return .num(n)
        case .call(let name,let args):
            if name=="IF"{
                guard (2...3).contains(args.count) else{throw Failure("#VALUE!")}
                if try eval(args[0],k).bool(){return try eval(args[1],k)}
                return args.count==3 ? try eval(args[2],k):.flag(false)
            }
            if name=="XLOOKUP",(4...6).contains(args.count){
                var values=[Value]()
                for (i,arg) in args.enumerated(){
                    if i==3{values.append(.blank)}else{values.append(try eval(arg,k))}
                }
                do{return try Functions.run(name,values)}
                catch let error as Failure where error.localizedDescription=="#N/A"{return try eval(args[3],k)}
            }
            if name=="IFERROR"{
                guard args.count==2 else{throw Failure("#VALUE!")}
                do{return try eval(args[0],k)}catch let f as Failure{
                    if ["#CYCLE!","#LIMIT!"].contains(f.localizedDescription){throw f}
                    return try eval(args[1],k)
                }
            }
            return try Functions.run(name,try args.map{try eval($0,k)})
        }
    }
}

extension Book {
    // Match sheet qualifiers while ignoring string literals, including escaped quotes.
    private static let qualifier=try! NSRegularExpression(pattern:#""(?:[^"]|"")*"|('(?:[^']|'')+'|[\p{L}\p{N}_.]+)!"#)
    private func sheetLinks(_ target:Int,_ visit:(Int,String,String,[NSRange])->Void){
        let name=sheets[target].name
        for (i,s) in sheets.enumerated(){
            for (k,c) in s.cells where c.raw.hasPrefix("=") && c.raw.contains("!"){
                let t=c.raw as NSString
                let ranges=Self.qualifier.matches(in:c.raw,range:NSRange(location:0,length:t.length)).compactMap{match -> NSRange? in
                    let range=match.range(at:1)
                    guard range.location != NSNotFound else{return nil}
                    var token=t.substring(with:range)
                    if token.first=="'"{token=String(token.dropFirst().dropLast()).replacingOccurrences(of:"''",with:"'")}
                    return token.caseInsensitiveCompare(name) == .orderedSame ? range:nil
                }
                if !ranges.isEmpty{visit(i,k,c.raw,ranges)}
            }
        }
    }
    public func referenced(_ target:Int)->Bool{
        var found=false
        sheetLinks(target){i,_,_,_ in if i != target{found=true}}
        return found
    }
    public mutating func rename(_ target:Int,to name:String){
        var changes=[(Int,String,String)]()
        let escaped="'"+name.replacingOccurrences(of:"'",with:"''")+"'"
        sheetLinks(target){i,k,raw,ranges in
            let t=NSMutableString(string:raw)
            for range in ranges.reversed(){t.replaceCharacters(in:range,with:escaped)}
            changes.append((i,k,t as String))
        }
        for (i,k,new) in changes{sheets[i].cells[k]?.raw=new}
        let old=sheets[target].name
        for i in sheets.indices where sheets[i].pivotSource?.name==old{sheets[i].pivotSource?.name=name}
        for i in sheets.indices{
            guard var charts=sheets[i].charts else{continue}
            for j in charts.indices where charts[j].statisticalLink?.sheetName==old{
                charts[j].statisticalLink?.sheetName=name
            }
            sheets[i].charts=charts
        }
        sheets[target].name=name
    }
}
