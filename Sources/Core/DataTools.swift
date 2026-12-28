import Foundation

public struct DataRule:Codable,Equatable {
    public let area:Span,options:[String],low:Double?,high:Double?,color:String?,op:String
    public init(_ area:Span,options:[String]=[],low:Double?=nil,high:Double?=nil,color:String?=nil,op:String=""){
        self.area=area;self.options=options;self.low=low;self.high=high;self.color=color;self.op=op
    }
    public func accepts(_ raw:String)->Bool{
        if raw.isEmpty || color != nil{return true}
        if !options.isEmpty{return options.contains(raw)}
        guard let n=Double(raw),n.isFinite else{return false}
        return n >= (low ?? -Double.infinity) && n <= (high ?? Double.infinity)
    }
    public func matches(_ text:String)->Bool{
        guard let n=Double(text),let x=low else{return false}
        switch op{case "lessThan":return n<x;case "greaterThan":return n>x;case "equal":return n==x;case "lessThanOrEqual":return n<=x;default:return n>=x}
    }
}
public struct SortField {
    public let column:Int,ascending:Bool
    public init(_ c:Int,_ up:Bool=true){column=c;ascending=up}
}
public struct RowFilter {
    public static let names=["文本包含","文本等于","文本不含","数字大于","数字至少","数字小于","数字至多","数字等于","日期早于","日期等于","日期晚于","空白","非空白"]
    public let column:Int,mode:Int,term:String
    public init(_ c:Int,_ m:Int,_ t:String)throws{
        column=c;mode=m;term=t
        guard Self.names.indices.contains(m),m>=11 || !t.isEmpty else{throw Failure("请输入筛选条件")}
        if (3...7).contains(m) && Double(t)?.isFinite != true{throw Failure("请输入有效数字")}
        if (8...10).contains(m) && Self.day(t)==nil{throw Failure("日期格式为 yyyy-MM-dd")}
    }
    static func day(_ s:String)->Int?{
        let parts=s.replacingOccurrences(of:"/",with:"-").split(separator:"-").compactMap{Int($0)}
        guard parts.count==3,(1...9999).contains(parts[0]),(1...12).contains(parts[1]) else{return nil}
        let y=parts[0],m=parts[1],d=parts[2]
        let leap=y%4==0 && (y%100 != 0 || y%400==0)
        guard d>=1,d<=[31,leap ? 29:28,31,30,31,30,31,31,30,31,30,31][m-1] else{return nil}
        return y*10000+m*100+d
    }
    public func includes(_ raw:String)->Bool{
        switch mode{
        case 0:return raw.localizedCaseInsensitiveContains(term)
        case 1:return raw.caseInsensitiveCompare(term) == .orderedSame
        case 2:return !raw.localizedCaseInsensitiveContains(term)
        case 3...7:
            guard let x=Double(raw),let y=Double(term) else{return false}
            return [x>y,x>=y,x<y,x<=y,x==y][mode-3]
        case 8...10:
            guard let x=Self.day(raw),let y=Self.day(term) else{return false}
            return [x<y,x==y,x>y][mode-8]
        case 11:return raw.isEmpty
        default:return !raw.isEmpty
        }
    }
}
public struct Stats {
    public var rows=0,count=0,sum=0.0
    public var average:String{count==0 ? "—":number(sum/Double(count))}
    public init(){}
    public mutating func add(_ s:String){
        rows+=1
        if let n=Double(s),n.isFinite{sum+=n;count+=1}
    }
}
public struct Records {
    public let sheet:Sheet,calc:Calculator
    public var last=0,right=0
    public init(_ s:Sheet,_ c:Calculator){
        sheet=s;calc=c
        for (key,v) in s.cells where !v.raw.isEmpty{
            if let (r,x)=pos(key){last=max(last,r);right=max(right,x)}
        }
    }
    public func value(_ r:Int,_ c:Int)->String{calc.display(address(r,c))}
    public func filtered(_ filters:[RowFilter],any:Bool=false,search:String="")->Set<Int>{
        var hidden=Set<Int>()
        let term=search.trimmingCharacters(in:.whitespacesAndNewlines)
        guard (!filters.isEmpty || !term.isEmpty),last>0 else{return hidden}
        for row in 1...last{
            func accepts(_ f:RowFilter)->Bool{
                var v=value(row,f.column)
                if (8...10).contains(f.mode),Double(v) != nil{
                    var date=Cell();date.kind=14;v=date.formatted(v)
                }
                return f.includes(v)
            }
            let matches=filters.isEmpty || (any ? filters.contains(where:accepts):filters.allSatisfy(accepts))
            if !matches || (!term.isEmpty && !(0...right).contains(where:{value(row,$0).localizedCaseInsensitiveContains(term)})){hidden.insert(row)}
        }
        return hidden
    }
    public func duplicates(_ columns:[Int])->[Int]{
        var seen=Set<[String]>(),result=[Int]()
        for r in 1..<(last+1){
            let key=columns.map{value(r,$0).trimmingCharacters(in:.whitespacesAndNewlines).lowercased()}
            if key.contains(where:{!$0.isEmpty}) && !seen.insert(key).inserted{result.append(r)}
        }
        return result
    }
    public func order(_ fields:[SortField])->[Int]{
        let keys=fields.map{f in (0...last).map{value($0,f.column)}}
        return (1..<(last+1)).sorted{a,b in
            for (j,f) in fields.enumerated(){
                let x=keys[j][a],y=keys[j][b]
                if x.isEmpty != y.isEmpty{return !x.isEmpty}
                let cmp:ComparisonResult
                if let n=Double(x),let m=Double(y),n.isFinite,m.isFinite{
                    cmp=n==m ? .orderedSame:(n<m ? .orderedAscending:.orderedDescending)
                }else if (Double(x) != nil) != (Double(y) != nil){cmp=Double(x) != nil ? .orderedAscending:.orderedDescending}
                else{cmp=x.localizedStandardCompare(y)}
                if cmp != .orderedSame{return f.ascending ? cmp == .orderedAscending:cmp == .orderedDescending}
            }
            return a<b
        }
    }
    // Preserve whole records and translate only row-local formulas.
    public func reordered(_ order:[Int])throws->Sheet{
        guard sheet.geometry.merges.allSatisfy({$0.bottom==0}) else{throw Failure("请先拆分数据行中的合并单元格。")}
        var dest=[Int:Int]()
        for (i,r) in order.enumerated(){dest[r]=i+1}
        var result=sheet
        let re=try NSRegularExpression(pattern:#"(?i)"(?:[^"]|"")*"|(?<![A-Z0-9_])(\$?[A-Z]+)(\$?)([0-9]+)(?![A-Z0-9_(])"#)
        var cells=[String:Cell]()
        for (k,var v) in sheet.cells{
            guard let (r,c)=pos(k),r>0,r<=last else{cells[k]=v;continue}
            guard let row=dest[r] else{continue}
            if v.raw.hasPrefix("="),row != r{
                guard !v.raw.contains("!"),!v.raw.contains("[") else{throw Failure("移动的数据行中有跨表公式，已取消操作。")}
                let t=NSMutableString(string:v.raw)
                for match in re.matches(in:v.raw,range:NSRange(location:0,length:t.length)).reversed() where match.range(at:1).location != NSNotFound{
                    guard t.substring(with:match.range(at:2)).isEmpty,Int(t.substring(with:match.range(at:3)))==r+1 else{throw Failure("移动的数据行中有跨行或绝对行引用，已取消操作。")}
                    t.replaceCharacters(in:match.range(at:3),with:String(row+1))
                }
                v.raw=t as String
            }
            cells[address(row,c)]=v
        }
        result.cells=cells
        var heights=sheet.geometry.heights.filter{$0.key==0 || $0.key>last}
        for (from,to) in dest{heights[to]=sheet.geometry.heights[from]}
        result.geometry.heights=heights
        return result
    }
    public func summary(group:Int,measure:Int,hidden:Set<Int>)->Sheet{
        var stats=[String:Stats]()
        for row in 1..<(last+1) where !hidden.contains(row){
            let name=value(row,group)
            stats[name,default:Stats()].add(value(row,measure))
        }
        var out=Sheet("分类汇总")
        for (i,s) in ["分组","记录数","数值数","合计","平均值"].enumerated(){out.set(address(0,i),Cell(s,5))}
        for (i,k) in stats.keys.sorted().enumerated(){
            let t=stats[k]!
            let title=k.isEmpty ? "（空白）":(k.hasPrefix("=") ? "'"+k:k)
            for (j,s) in [title,String(t.rows),String(t.count),number(t.sum),t.average].enumerated(){out.set(address(i+1,j),Cell(s))}
        }
        out.geometry.freezeRow=true;return out
    }
}
extension Sheet {
    public func validation(_ r:Int,_ c:Int)->DataRule?{rules?.first{$0.color==nil && $0.area.contains(r,c)}}
    public func validChanges(from old:Sheet)throws{
        guard let rules=rules,rules.contains(where:{$0.color==nil}) else{return}
        for (k,v) in cells where v.raw != old.cells[k]?.raw{
            if let (r,c)=pos(k),let rule=validation(r,c),!rule.accepts(v.raw){throw Failure("\(k) 不符合数据验证要求。请选择列表中的值或输入允许范围内的数字。")}
        }
    }
    public mutating func split(_ area:Span,by separator:Character)throws{
        guard area.left==area.right else{throw Failure("请选择单列数据")}
        var changes=[String:Cell]()
        for r in area.top...area.bottom{
            let key=address(r,area.left)
            guard let cell=cells[key],!cell.raw.isEmpty else{continue}
            guard !cell.raw.hasPrefix("=") else{throw Failure("不能对公式分列。")}
            let parts=Book.table(cell.raw,separator:separator)
            guard parts.count==1,area.left+parts[0].count<=256 else{throw Failure("分列超出范围或含未引用换行。")}
            for (i,s) in parts[0].enumerated(){
                let k=address(r,area.left+i)
                guard !s.hasPrefix("="),!geometry.merges.contains(where:{$0.contains(r,area.left+i)}),i==0 || (cells[k]?.raw ?? "").isEmpty else{throw Failure("无法写入 \(k)，请检查已有内容、合并区域和公式。")}
                var v=cells[k] ?? Cell();v.raw=s;changes[k]=v
            }
        }
        for (k,v) in changes{set(k,v)}
    }
}

extension Records{
    public func listOptions(_ area:Span)throws->[String]{
        guard area.left==area.right else{throw Failure("请选中一列作为下拉列表来源。")}
        var seen=Set<String>(),result=[String](),length=0
        for row in area.top...area.bottom{
            let text=value(row,area.left).trimmingCharacters(in:.whitespacesAndNewlines)
            if text.isEmpty || !seen.insert(text).inserted{continue}
            length+=text.utf16.count+1
            guard length<=254,!text.hasPrefix("="),text.rangeOfCharacter(from:CharacterSet(charactersIn:",\"").union(.newlines))==nil else{throw Failure("列表过长或含逗号、引号、换行或公式，请调整源数据。")}
            result.append(text)
        }
        guard !result.isEmpty else{throw Failure("没有可用选项。")}
        return result
    }
}
