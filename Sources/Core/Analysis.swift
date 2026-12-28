import Foundation

private struct Aggregate{
    var count=0,total=0.0,minValue=Double.infinity,maxValue = -Double.infinity,rows=0
    mutating func add(_ value:String){
        rows+=1
        guard let x=Double(value),x.isFinite else{return}
        total+=x;count+=1;minValue=min(minValue,x);maxValue=max(maxValue,x)
    }
    func result(_ mode:Int)->String{
        if mode==1{return String(rows)}
        if mode==2{return String(count)}
        guard count>0 else{return ""}
        switch mode{
        case 3:return number(total/Double(count))
        case 4:return number(minValue)
        case 5:return number(maxValue)
        default:return number(total)
        }
    }
}
extension Sheet{
    mutating func reportRow(_ row:Int,_ values:[String],accent:Bool=false){
        for (c,v) in values.enumerated(){
            var cell=Cell(v.hasPrefix("=") ? "'"+v:v)
            if row==0{cell.style=1;cell.fill="175947";cell.ink="FFFFFF"}
            else if accent{cell.style=5}
            else if row%2==0 && !v.isEmpty{cell.fill="EEF6F4"}
            set(address(row,c),cell)
        }
        if row==0{
            geometry.freezeRow=true;geometry.heights[0]=36
            geometry.widths[0]=190
            var p=PrintLayout();p.repeatTop=true;printing=p
        }
    }
}
public extension Records{
    static let measures=["合计","记录数","数值数","平均值","最小值","最大值"]
    func heading(_ c:Int)->String{let v=value(0,c);return v.isEmpty ? col(c):v}
    func pivot(_ groups:[Int],column:Int?,measure:Int,mode:Int,hidden:Set<Int> = [])throws->Sheet{
        guard !groups.isEmpty,groups.count<=3,Set(groups).count==groups.count,Self.measures.indices.contains(mode),
              (groups+[measure]+[column].compactMap{$0}).allSatisfy({(0...right).contains($0)}),
              column.map({!groups.contains($0)}) ?? true else{throw Failure("请选择有效且不重复的分组字段。")}
        var matrix=[[String]:[String:Aggregate]](),rows=[[String]:Aggregate](),cols=[String:Aggregate](),grand=Aggregate()
        for r in 1..<(last+1) where !hidden.contains(r){
            let key=groups.map{value(r,$0)},field=column.map{value(r,$0)} ?? "",v=value(r,measure)
            if key.allSatisfy({$0.isEmpty}) && field.isEmpty && v.isEmpty{continue}
            if column != nil{matrix[key,default:[:]][field,default:Aggregate()].add(v);cols[field,default:Aggregate()].add(v)}
            rows[key,default:Aggregate()].add(v);grand.add(v)
            guard cols.count+groups.count+1<=256 else{throw Failure("列分类过多，请调整透视字段。")}
        }
        guard !rows.isEmpty else{throw Failure("没有可汇总的记录。")}
        let metrics=column==nil ? [1,2,0,3,4,5]:[mode]
        guard rows.count<=99998,(rows.count+2)*(groups.count+cols.count+metrics.count)<=500000 else{throw Failure("结果过大，请先筛选数据。")}
        var out=Sheet(column==nil ? "多条件汇总":"数据透视")
        func title(_ s:String)->String{s.isEmpty ? "（空白）":s}
        let fields=cols.keys.sorted()
        var header=groups.map{heading($0)}
        if let c=column{header[0]+=" / "+heading(c)}
        header+=fields.map(title)
        header+=metrics.map{(column==nil ? "":"总计 · ")+Self.measures[$0]}
        out.reportRow(0,header)
        let keys=rows.keys.sorted{$0.lexicographicallyPrecedes($1)}
        for (i,k) in keys.enumerated(){
            var line=k.map(title)
            line+=fields.map{matrix[k]?[$0]?.result(mode) ?? ""}
            line+=metrics.map{rows[k]!.result($0)}
            out.reportRow(i+1,line)
        }
        var bottom=["总计"]+Array(repeating:"",count:groups.count-1)
        bottom+=fields.map{cols[$0]!.result(mode)}
        bottom+=metrics.map{grand.result($0)}
        out.reportRow(keys.count+1,bottom,accent:true)
        if hidden.isEmpty{out.pivotSource=PivotSource(name:sheet.name,fields:(0...right).map{heading($0)},groups:groups,column:column,measure:measure,mode:mode)}
        out.geometry.freezeCol=true
        out.geometry.widths[header.count-1]=168
        out.cells["A1"]?.note="源表 "+sheet.name+" · 统计列 "+heading(measure)+" · 总计按原始记录计算"
        return out
    }
    func distribution(_ c:Int,kind:Int,bins:Int=10,hidden:Set<Int> = [])throws->Sheet{
        guard (0...right).contains(c),(1...30).contains(bins),(0...2).contains(kind) else{throw Failure("请检查统计列和分组数（1–30）。")}
        var a=[Double](),blank=0,invalid=0,outside=0
        for r in 1..<(last+1) where !hidden.contains(r){
            let s=value(r,c).trimmingCharacters(in:.whitespacesAndNewlines)
            if s.isEmpty{
                if sheet.cells[address(r,c)]?.raw.hasPrefix("=")==true,
                   !(0...right).contains(where:{!value(r,$0).isEmpty}){continue}
                blank+=1;continue
            }
            guard let x=Double(s),x.isFinite else{invalid+=1;continue}
            if kind==1 && !(0...100).contains(x){outside+=1;continue}
            a.append(x)
        }
        guard let lo=a.min(),let hi=a.max(),(hi-lo).isFinite else{throw Failure("没有有效数值，或数据范围过大。成绩应在 0 至 100 之间。")}
        var out=Sheet(["描述统计","成绩分析","直方图"][kind])
        let n=Double(a.count)
        let quality=[["空白",String(blank)],["非数字及错误",String(invalid)],["超出分数范围",String(outside)]]
        if kind==0{
            a.sort()
            func q(_ p:Double)->String{
                let x=p*(n-1),i=Int(x)
                return number(a[i]+(a[min(i+1,a.count-1)]-a[i])*(x-Double(i)))
            }
            var mean=0.0,m2=0.0
            for (i,x) in a.enumerated(){let delta=x-mean;mean+=delta/Double(i+1);m2+=delta*(x-mean)}
            let variance=n>1 ? m2/(n-1):0
            let stats=[[heading(c),"统计值"],["有效数",String(a.count)],["合计",number(a.reduce(0,+))],["平均值",number(mean)],["最小值",number(lo)],["第一四分位数",q(0.25)],["中位数",q(0.5)],["第三四分位数",q(0.75)],["最大值",number(hi)],["极差",number(hi-lo)],["样本方差",n>1 ? number(variance):"—"],["样本标准差",n>1 ? number(sqrt(variance)):"—"]]
            for (i,row) in (stats+Array(quality.prefix(2))).enumerated(){out.reportRow(i,row)}
            out.geometry.widths[1]=190
            return out
        }
        let grade=kind==1
        let k=grade ? 5:(lo==hi ? 1:bins)
        let step=(hi-lo)/Double(k)
        guard grade || k==1 || step>0 else{throw Failure("数值间距过小。")}
        var counts=Array(repeating:0,count:k)
        for x in a{
            let j=grade ? (x<60 ? 0:x<70 ? 1:x<80 ? 2:x<90 ? 3:4):(k==1 ? 0:min(k-1,Int((x-lo)/step)))
            counts[j]+=1
        }
        out.reportRow(0,[heading(c),grade ? "人数":"频数","占比"])
        for i in 0..<k{
            let start=number(lo+step*Double(i)),end=number(i==k-1 ? hi:lo+step*Double(i+1))
            let band=grade ? ["[0, 60)","[60, 70)","[70, 80)","[80, 90)","[90, 100]"][i]:"["+start+", "+end+(i==k-1 ? "]":")")
            out.reportRow(i+1,[band,String(counts[i]),number(Double(counts[i])/n)])
            out.cells[address(i+1,2)]?.kind=10
        }
        out.reportRow(k+1,["有效合计",String(a.count),"1"],accent:true);out.cells[address(k+1,2)]?.kind=10
        for (i,row) in quality.prefix(grade ? 3:2).enumerated(){out.reportRow(k+i+2,row)}
        if grade{
            out.reportRow(k+5,["及格率（≥60）",number(1-Double(counts[0])/n)])
            out.reportRow(k+6,["优秀率（≥90）",number(Double(counts[4])/n)])
            out.cells[address(k+5,1)]?.kind=10;out.cells[address(k+6,1)]?.kind=10
        }
        var p=Plot(Span(0,0,k,1),.column,String((heading(c)+(grade ? " · 成绩分布":" · 频数直方图")).prefix(200)))
        p.legend=false;p.labels=k<=15;p.x=504;p.y=45;p.histogram=grade ? nil:true
        out.charts=[p]
        return out
    }
}

public extension Book{
    func combined(_ indices:[Int])throws->Sheet{
        guard indices.count>=2,Set(indices).count==indices.count,indices.allSatisfy({sheets.indices.contains($0)}) else{throw Failure("请至少选择两张不同的工作表。")}
        var out=Sheet("合并数据"),header=[String](),row=1
        let calc=Calculator(self,indices[0])
        for i in indices{
            calc.select(i)
            let t=Records(sheets[i],calc)
            let fields=(0...t.right).map{t.value(0,$0).trimmingCharacters(in:.whitespacesAndNewlines)}
            guard fields.count<256,!fields.contains(""),Set(fields).count==fields.count,sheets[i].geometry.merges.isEmpty else{throw Failure(sheets[i].name+" 需要唯一、非空的表头，最多 255 列且不能有合并区域。")}
            if header.isEmpty{header=fields;out.reportRow(0,["来源工作表"]+fields)}
            guard Set(header)==Set(fields) else{throw Failure(sheets[i].name+" 的表头不一致，请检查列名。")}
            let mapping=header.compactMap{fields.firstIndex(of:$0)}
            for r in 1..<(t.last+1){
                let values=mapping.map{t.value(r,$0)}
                if values.allSatisfy({$0.isEmpty}){continue}
                guard row<100000,(row+1)*(header.count+1)<=500000 else{throw Failure("合并结果超过 10 万行或 50 万格。")}
                out.reportRow(row,[sheets[i].name]+values)
                for (j,c) in mapping.enumerated(){out.cells[address(row,j+1)]?.kind=sheets[i].cells[address(r,c)]?.kind}
                row+=1
            }
        }
        guard row>1 else{throw Failure("没有可合并的数据。")}
        return out
    }
}
public extension Records{
    func reviewed(_ keys:[Int],clean:Bool,keepLast:Bool)throws->Sheet{
        guard !keys.isEmpty,last>0,right<254,(last+1)*(right+3)<=500000 else{throw Failure("请检查关键列和数据范围（最多 253 列、50 万格）。")}
        var first=[[String]:Int](),groups=[Int:Int](),repeated=Set<Int>()
        for offset in 1...last{
            let r=keepLast ? last+1-offset:offset
            let key=keys.map{value(r,$0).trimmingCharacters(in:.whitespacesAndNewlines).lowercased()}
            if key.allSatisfy({$0.isEmpty}){continue}
            if let base=first[key]{groups[r]=base;repeated.insert(base)}else{first[key]=r}
        }
        guard !groups.isEmpty else{throw Failure("未发现重复记录。")}
        var out=Sheet(clean ? "清理副本":"重复核对"),row=1
        out.reportRow(0,["原行号","核对结果"]+(0...right).map{heading($0)})
        for r in 1...last{
            if clean ? groups[r] != nil:(groups[r]==nil && !repeated.contains(r)){continue}
            let info=groups[r].map{"同第 \($0+1) 行"} ?? "保留"
            out.reportRow(row,[String(r+1),info]+(0...right).map{value(r,$0)})
            for c in 0...right{out.cells[address(row,c+2)]?.kind=sheet.cells[address(r,c)]?.kind}
            row+=1
        }
        return out
    }
}

public struct PivotSource:Codable,Equatable{
    public var name:String,fields:[String],groups:[Int],column:Int?,measure:Int,mode:Int
    public func refresh(_ book:Book)throws->Sheet{
        guard let i=book.sheets.firstIndex(where:{$0.name==name}) else{throw Failure("找不到源表，请重新创建透视表。")}
        let t=Records(book.sheets[i],Calculator(book,i))
        guard (0...t.right).map({t.heading($0)})==fields else{throw Failure("源表字段已改变，请重新指定分组和统计列。")}
        return try t.pivot(groups,column:column,measure:measure,mode:mode)
    }
}

private let lookupToken=try! NSRegularExpression(pattern:#"(?i)"(?:[^"]|"")*"|'(?:[^']|'')*'|(?<![\p{L}\d_.])(_xlfn\.)?(XLOOKUP|ACOT|ACOTH|COT|COTH|SEC|SECH|CSC|CSCH|COMBINA|PERMUTATIONA|RANK\.AVG)(?=\s*\()"#)
func lookupXML(_ formula:String,writing:Bool)->String{
    guard formula.contains("(") else{return formula}
    let s=NSMutableString(string:formula)
    for m in lookupToken.matches(in:formula,range:NSRange(location:0,length:s.length)).reversed() where m.range(at:2).location != NSNotFound{
        if writing && m.range(at:1).location==NSNotFound{s.insert("_xlfn.",at:m.range.location)}
        else if !writing && m.range(at:1).location != NSNotFound{s.deleteCharacters(in:m.range(at:1))}
    }
    return s as String
}
