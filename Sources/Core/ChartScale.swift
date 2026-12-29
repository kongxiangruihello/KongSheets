import Foundation

public struct ChartScale:Codable,Equatable {
    public let lower:Double,upper:Double,interval:Double
    public init(_ lo:Double,_ hi:Double,_ step:Double)throws{
        lower=lo;upper=hi;interval=step
        try validate()
    }
    public func validate()throws{
        let n=(upper-lower)/interval
        guard lower.isFinite,upper.isFinite,abs(lower)<=1e101,abs(upper)<=1e101,
              lower<upper,interval>0,interval.isFinite,n.isFinite,(1...12).contains(n.rounded()),
              abs(n-n.rounded())<1e-8,lower+interval>lower else{
            throw Failure("上限须大于下限。主刻度应将数值范围等分为 1 至 12 段。")
        }
    }
    public var divisions:Int { (try? validate()) != nil ? Int(((upper-lower)/interval).rounded()):4 }
}

public extension Plot {
    var colors:[String]{
        var result=theme.colors
        for (i,color) in (customColors ?? [:]) where result.indices.contains(i) && color.utf8.count==6 && color.utf8.allSatisfy({(48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)}){
            result[i]=color
        }
        return result
    }
    func validateScale(_ data:PlotData)throws{
        guard let scale=valueScale else{return}
        var values=data.values.flatMap{$0}
        if kind.stackedBars{
            for i in data.keys.indices{
                values.append(data.values.reduce(0.0){$0+max(0,$1[i])})
                values.append(data.values.reduce(0.0){$0+min(0,$1[i])})
            }
        }
        if kind != .line && kind != .scatter{values.append(0)}
        if trend==true,let fit=data.fit(kind){
            values += [fit.prediction(fit.low),fit.prediction(fit.high)]
        }
        guard values.allSatisfy({$0>=scale.lower && $0<=scale.upper}) else{
            throw Failure("刻度范围未覆盖数据、趋势线或柱形基线。请扩大范围或恢复自动刻度。")
        }
    }
}

public extension Records {
    func statisticalChart(_ column:Int,cumulative:Bool,hidden:Set<Int>=[])throws->Sheet{
        guard (0...right).contains(column),last>0 else{throw Failure("请先选择含表头的数据列。")}
        let name=String(heading(column).prefix(80))
        var out=Sheet(cumulative ? "经验累积分布":"帕累托分析")
        var skipped=0,total=0
        func percent(_ n:Int)->String{
            String(format:"%.12g",100*Double(n)/Double(total))
        }
        if cumulative {
            var counts=[Double:Int]()
            for r in 1...last where !hidden.contains(r){
                let s=value(r,column).trimmingCharacters(in:.whitespacesAndNewlines)
                guard let x=Double(s),x.isFinite,abs(x)<1e100 else{skipped+=1;continue}
                counts[x,default:0]+=1;total+=1
            }
            guard counts.count>=2,counts.count<=1000 else{throw Failure("经验累积分布需要 2 至 1,000 个不同的有效数值。")}
            out.reportRow(0,[name,"累计比例（%）"])
            var row=1,n=0
            for x in counts.keys.sorted(){
                let label=String(x)
                out.reportRow(row,[label,percent(n)])
                n+=counts[x]!
                out.reportRow(row+1,[label,percent(n)])
                row+=2
            }
            var p=Plot(Span(0,0,row-1,1),.scatter,name+" · 经验累积分布")
            p.connectScatter=true;p.xTitle=name;p.yTitle="累计比例（%）";p.legend=false
            p.valueScale=try ChartScale(0,100,20);p.x=390
            out.charts=[p]
        }else{
            var counts=[String:Int]()
            for r in 1...last where !hidden.contains(r){
                let s=value(r,column).trimmingCharacters(in:.whitespacesAndNewlines)
                guard !s.isEmpty else{skipped+=1;continue}
                counts[s,default:0]+=1;total+=1
            }
            guard !counts.isEmpty,counts.count<=150 else{throw Failure("帕累托图需要 1 至 150 个非空类别。")}
            out.reportRow(0,[name,"占比（%）","累计占比（%）","频数"])
            let rows=counts.sorted{$0.value==$1.value ? $0.key<$1.key:$0.value>$1.value}
            var n=0
            for (i,item) in rows.enumerated(){
                n+=item.value
                out.reportRow(i+1,[item.key,percent(item.value),percent(n),String(item.value)])
            }
            var p=Plot(Span(0,0,rows.count,2),.combo,name+" · 帕累托图")
            p.valueScale=try ChartScale(0,100,20);p.yTitle="比例（%）";p.x=600
            out.charts=[p]
        }
        out.cells["A1"]?.note="\(sheet.name) · 有效记录 \(total)，排除 \(skipped) 条。"+(cumulative ? "同值合并，每个值的两行表示跃升前后。":"按频数降序，柱形表示各类占比，折线表示累计占比。")
        return out
    }
}
