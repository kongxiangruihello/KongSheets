import Foundation

private struct GradeSummary {
    var n=0,pass=0,excellent=0,blank=0,invalid=0,sum=0.0
    mutating func add(_ text:String,_ p:Double,_ e:Double){
        let raw=text.trimmingCharacters(in:.whitespacesAndNewlines)
        if raw.isEmpty{blank+=1;return}
        guard let x=Double(raw),(0...100).contains(x) else{invalid+=1;return}
        n+=1;sum+=x
        if x>=p{pass+=1}
        if x>=e{excellent+=1}
    }
    func row(_ name:String)->[String]{
        func ratio(_ x:Double)->String{n>0 ? number(x/Double(n)):"—"}
        return [name,String(n),ratio(sum),String(pass),ratio(Double(pass)),String(excellent),ratio(Double(excellent)),String(blank),String(invalid)]
    }
}
public extension Records {
    func gradeComparison(score:Int,group:Int?,pass:Double,excellent:Double,hidden:Set<Int>=[])throws->Sheet{
        guard (0...right).contains(score),group.map({(0...right).contains($0) && $0 != score}) ?? true,
              (0...100).contains(pass),(0...100).contains(excellent),pass<excellent else{
            throw Failure("成绩列与分组列须不同，且 0 ≤ 及格线 < 优秀线 ≤ 100。")
        }
        var groups=[String:GradeSummary](),total=GradeSummary()
        for r in 1..<(last+1) where !hidden.contains(r){
            let scoreText=value(r,score)
            if scoreText.isEmpty && !(0...right).contains(where:{!value(r,$0).isEmpty}){continue}
            let name=group.map{value(r,$0).trimmingCharacters(in:.whitespacesAndNewlines)} ?? ""
            if group != nil{groups[name,default:GradeSummary()].add(scoreText,pass,excellent)}
            total.add(scoreText,pass,excellent)
        }
        guard total.n>0,groups.count<=10000 else{throw Failure("请检查有效成绩和分组数量，最多支持 1 万组。")}
        var result=Sheet("成绩对比")
        result.reportRow(0,[group.map{heading($0)} ?? heading(score),"有效人数","平均分","及格人数","及格率","优秀人数","优秀率","缺分","异常"])
        let keys=groups.keys.sorted{$0.localizedStandardCompare($1) == .orderedAscending}
        for (i,key) in keys.enumerated(){
            result.reportRow(i+1,groups[key]!.row(key.isEmpty ? "（未分组）":key))
        }
        result.reportRow(keys.count+1,total.row("总体"),accent:true)
        for r in 1...keys.count+1{
            for c in [2,4,6]{result.cells[address(r,c)]?.kind=c==2 ? 2:10}
        }
        result.cells["A1"]?.note="源表 \(sheet.name) · \(heading(score)) · 及格 ≥ \(number(pass))，优秀 ≥ \(number(excellent))。比例分母为有效成绩数，缺分、非数字及超出 0 至 100 的值不计。"
        result.reportRow(keys.count+3,["及格线",number(pass),"优秀线",number(excellent),"满分","100"])
        return result
    }

    func outlierBounds(_ area:Span)throws->(Double,Double){
        guard area.left==area.right else{throw Failure("请只选一列数据进行异常值分析。")}
        let xs=(area.top...area.bottom).compactMap{Double(value($0,area.left))}.filter{$0.isFinite}.sorted()
        guard xs.count>=4 else{throw Failure("四分位距法至少需要 4 个有效数字。")}
        func q(_ f:Double)->Double{
            let t=Double(xs.count-1)*f,i=Int(t)
            return xs[i]+(xs[i+1]-xs[i])*(t-Double(i))
        }
        let a=q(0.25),b=q(0.75),d=1.5*(b-a)
        guard (a-d).isFinite,(b+d).isFinite else{throw Failure("数值范围过大。")}
        return (a-d,b+d)
    }
}
