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
    var concealedRows:Set<Int>?,concealedCols:Set<Int>?,rowCount:Int?,colCount:Int?
    public var freezeRow=false,freezeCol=false
    public init(){}
    mutating func shift(_ rows:Bool,_ i:Int,_ d:Int)throws {
        let moved=Set((rows ? hiddenRows:hiddenCols).compactMap{v -> Int? in
            if v==i && d<0{return nil};return v>=i ? v+d:v
        })
        guard (moved.max() ?? 0)<(rows ? 100000:256) else{throw Failure("隐藏范围超出工作表")}
        if rows{hiddenRows=moved;if i<fixedRows{fixedRows+=d}}else{hiddenCols=moved;if i<fixedCols{fixedCols+=d}}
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
        if let v=customDisplay(n){return v}
        switch kind {
        case 1:return String(format:"%.0f",n)
        case 3,4:var c=Cell();c.formatCode=kind==3 ? "#,##0":"#,##0.00";return c.customDisplay(n) ?? text
        case 9:return String(format:"%.0f%%",n*100)
        case 2:return String(format:"%.2f",n)
        case 10:return String(format:"%.2f%%",n*100)
        case 14,15,16,17,22:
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
                }else{v=try v.translated(across ? 0:j,across ? j:0)}
                v.note=cells[key(j)]?.note
                set(key(j),v)
            }
        }
    }
    public func matches(_ query:String)->[String] {
        guard !query.isEmpty else{return []}
        return cells.keys.filter{cells[$0]!.raw.localizedCaseInsensitiveContains(query)}.sorted{pos($0)! < pos($1)!}
    }
}

extension Sheet{
    public mutating func mergeAligned(_ area:Span,mode:Int)throws{
        if mode==0{try merge(area);return}
        guard mode==2 || mode==3 || mode==4 else{throw Failure("无效的合并方式。")}
        guard (mode==3 ? area.right>area.left:mode==4 ? area.bottom>area.top:area.left != area.right || area.top != area.bottom) else{throw Failure("请扩大选区后合并。")}
        guard !geometry.merges.contains(where:{$0.overlaps(area)}) else{throw Failure("请先拆分原合并区域。")}
        for (k,v) in cells where !v.raw.isEmpty || v.note != nil || v.link != nil{
            guard let (r,c)=pos(k),area.contains(r,c) else{continue}
            let anchor=(mode==3 || r==area.top) && (mode==4 || c==area.left)
            if !anchor{throw Failure(k+" 含有数据、批注或链接，请先移走再合并。")}
        }
        let rows=area.top...(mode==3 ? area.bottom:area.top)
        let cols=area.left...(mode==4 ? area.right:area.left)
        guard rows.count*cols.count<=2000 else{throw Failure("一次最多生成 2,000 个合并区域。")}
        var layout=geometry
        for r in rows{for c in cols{
            let m=Span(r,c,mode==3 ? r:area.bottom,mode==4 ? c:area.right)
            layout.merges.append(m)
            var cell=cells[m.first] ?? Cell()
            cell.alignment="center";cell.vertical="center";set(m.first,cell)
        }}
        geometry=layout
    }
}
