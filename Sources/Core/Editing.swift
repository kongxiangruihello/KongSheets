import Foundation

public struct Span: Codable,Equatable {
    public var top:Int,left:Int,bottom:Int,right:Int
    public init(_ r:Int,_ c:Int,_ y:Int,_ x:Int){top=min(r,y);left=min(c,x);bottom=max(r,y);right=max(c,x)}
    public var first:String{address(top,left)}
    public var ref:String{first+":"+address(bottom,right)}
    public func contains(_ r:Int,_ c:Int)->Bool{(top...bottom).contains(r) && (left...right).contains(c)}
    public func overlaps(_ m:Span)->Bool{top<=m.bottom && bottom>=m.top && left<=m.right && right>=m.left}
}
public struct Layout:Codable,Equatable {
    public var widths=[Int:Int](),heights=[Int:Int]()
    public var merges=[Span]()
    public var freezeRow=false,freezeCol=false
    public init(){}
    mutating func shift(_ rows:Bool,_ i:Int,_ d:Int)throws {
        var sizes=[Int:Int]()
        for (key,size) in (rows ? heights:widths) where !(key==i && d<0){
            let n=key>=i ? key+d:key
            guard n<(rows ? 100000:256) else{throw Failure("行列尺寸超出编辑范围")}
            sizes[n]=size
        }
        for j in merges.indices {
            var m=merges[j]
            let a=rows ? m.top:m.left,b=rows ? m.bottom:m.right
            if i>b{continue}
            guard i<a || (i==a && d>0) else{throw Failure("请先拆分与操作位置相交的合并区域。")}
            if rows{m.top+=d;m.bottom+=d}else{m.left+=d;m.right+=d}
            guard m.bottom<100000,m.right<256 else{throw Failure("合并区域超出编辑范围")}
            merges[j]=m
        }
        if rows{heights=sizes}else{widths=sizes}
    }
}
extension Cell {
    public func formatted(_ text:String)->String {
        guard let n=Double(text),n.isFinite else{return text}
        switch kind {
        case 2:return String(format:"%.2f",n)
        case 10:return String(format:"%.2f%%",n*100)
        case 14:
            guard n>=1,n<2958466 else{return text}
            if Int(n)==60{return "1900-02-29"}
            let f=DateFormatter();f.locale=Locale(identifier:"en_US_POSIX");f.timeZone=TimeZone(secondsFromGMT:0);f.dateFormat="yyyy-MM-dd"
            return f.string(from:Date(timeIntervalSince1970:Double(Int(n)+(n<60 ? 1:0)-25569)*86400))
        default:return text
        }
    }
}
extension Sheet {
    public var geometry:Layout {get{layout ?? Layout()}set{layout=newValue==Layout() ? nil:newValue}}
    public mutating func merge(_ a:Span)throws {
        guard a.top != a.bottom || a.left != a.right else{throw Failure("请先选择多个单元格。")}
        var l=geometry
        guard !l.merges.contains(where:{$0.overlaps(a)}) else{throw Failure("请先拆分已有的合并区域。")}
        for (k,v) in cells where k != a.first && !v.raw.isEmpty {
            if let (r,c)=pos(k),a.contains(r,c){throw Failure("除左上角外，选区内还有数据。请先移动这些内容。")}
        }
        l.merges.append(a);geometry=l
    }
    public mutating func fill(_ area:Span,across:Bool,series:Bool)throws {
        guard !geometry.merges.contains(where:{$0.overlaps(area)}), (area.bottom-area.top+1)*(area.right-area.left+1)<=100000 else{throw Failure("请避开合并区域，每次填充不超过 10 万格。")}
        let length=across ? area.right-area.left:area.bottom-area.top
        guard length>0 else{throw Failure("请选中起始值及待填充区域。")}
        let re=try NSRegularExpression(pattern:#"(?i)(?<![A-Z0-9_])(\$?)([A-Z]+)(\$?)([0-9]+)(?![A-Z0-9_(])"#)
        for line in 0...(across ? area.bottom-area.top:area.right-area.left){
            func key(_ j:Int)->String{address(area.top+(across ? line:j),area.left+(across ? j:line))}
            guard let base=cells[key(0)],!base.raw.isEmpty else{throw Failure("起始单元格为空。")}
            let start=Double(base.raw),next=Double(cells[key(1)]?.raw ?? "")
            for j in 1...length {
                var v=base
                if series {
                    guard let n=start else{throw Failure("序列填充需要数字起点。")}
                    if j==1 && next != nil{continue}
                    v.raw=number(n+Double(j)*(next.map{$0-n} ?? 1))
                }else if v.raw.hasPrefix("="){
                    guard !v.raw.contains("\""),!v.raw.contains("!"),!v.raw.contains("[") else{throw Failure("暂不支持该复杂公式的引用调整。")}
                    let s=NSMutableString(string:v.raw)
                    for m in re.matches(in:v.raw,range:NSRange(location:0,length:s.length)).reversed(){
                        func part(_ i:Int)->String{s.substring(with:m.range(at:i))}
                        guard let (r,c)=pos(part(2).uppercased()+part(4)) else{throw Failure("无效引用")}
                        let y=r+(!across && part(3).isEmpty ? j:0),x=c+(across && part(1).isEmpty ? j:0)
                        guard y<1048576,x<16384 else{throw Failure("引用越界")}
                        let new=part(1)+col(x)+part(3)+String(y+1)
                        s.replaceCharacters(in:m.range,with:new)
                    }
                    v.raw=s as String
                }
                set(key(j),v)
            }
        }
    }
    public func matches(_ query:String)->[String] {
        guard !query.isEmpty else{return []}
        return cells.keys.filter{cells[$0]!.raw.localizedCaseInsensitiveContains(query)}.sorted{pos($0)! < pos($1)!}
    }
}
