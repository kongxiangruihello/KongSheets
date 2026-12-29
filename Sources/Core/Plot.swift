import Foundation

public enum PlotKind:String, Codable,CaseIterable {
    case column="柱状图",bar="条形图",line="折线图",pie="饼图",ring="环形图",area="面积图",scatter="散点图",radar="雷达图",combo="柱线组合图",stacked="堆积柱状图",percent="百分比堆积柱状图"
    public var stackedBars:Bool{self == .stacked || self == .percent}
    public var supportsTrend:Bool{self == .scatter || self == .line}
    public var round:Bool{self == .pie || self == .ring}
}
public enum Palette:String,Codable,CaseIterable {
    case jade="青绿山水",blue="学术蓝",earth="敦煌",ink="期刊灰阶",printBlue="靛蓝与赭石",contrast="高辨识配色"
    public var colors:[String]{
        switch self{
        case .printBlue:return ["193959","B45D36","407D79","74527B","AD9243","446FA2","8F4347","537042"]
        case .contrast:return ["0072B2","D55E00","009E73","CC79A7","E69F00","56B4E9","282828","8A6324"]
        case .jade:return ["176856","DA8544","4274AC","A84A58","6D9E77","786099","C4A236","268E9E"]
        case .blue:return ["234D83","2E95AF","DA7737","8A5195","47815C","AD4C64","6969C5","8E7924"]
        case .earth:return ["9F3F28","1C716F","DEA439","3D5D84","AD6687","977147","739058","BC6C34"]
        case .ink:return ["212121","868686","494949","BABABA","646464","A6A6A6","363636","D5D5D5"]
        }
    }
}
public struct Plot:Codable,Equatable {
    public var id=UUID(),title:String,kind:PlotKind,source:Span
    public var statisticalLink:StatisticalLink?
    public var histogram:Bool?
    public var valueScale:ChartScale?
    public var customColors:[Int:String]?
    public var connectScatter:Bool?
    public var xTitle:String?,yTitle:String?,trend:Bool?,hideGrid:Bool?
    public var legendTop:Bool?
    public var theme=Palette.jade,legend=true,labels=false,header=true
    public var x=100.0,y=100.0,width=600.0,height=370.0
    public init(_ source:Span,_ kind:PlotKind,_ title:String){
        self.source=source;self.kind=kind;self.title=title
    }
    public func validate()throws{
        try valueScale?.validate()
        if valueScale != nil && (kind.round || kind == .radar || kind == .percent){throw Failure("此图表类型使用自动刻度。")}
        if let customColors{
            let valid=colors
            guard customColors.allSatisfy({valid.indices.contains($0.key) && valid[$0.key]==$0.value}) else{throw Failure("请输入六位十六进制颜色。")}
        }
        let a=source
        guard a.top>=0,a.bottom>=a.top,a.bottom<100000,a.left>=0,a.right>=a.left,a.right<256,
              a.bottom-a.top<2001,a.right-a.left<=8,(360...1800).contains(width),(260...1200).contains(height),
              (0...200000).contains(x),(0...40000000).contains(y),title.count<=200 else{throw Failure("图表范围或尺寸无效，每张图表最多 2,000 个数据行、8 个数值系列。")}
    }
    mutating func shift(_ rows:Bool,_ i:Int,_ d:Int)throws{
        var lo=rows ? source.top:source.left,hi=rows ? source.bottom:source.right
        if i>hi{return}
        if i<lo || (i==lo && d>0){lo+=d}
        else if d<0 && (i==lo || lo==hi){throw Failure("请先调整图表数据源，避免删除表头或分类列。")}
        hi+=d
        if rows{source.top=lo;source.bottom=hi}else{source.left=lo;source.right=hi}
        try validate()
    }
    public func data(_ calc:Calculator)throws->PlotData{
        try validate()
        let a=source,start=a.top+(header ? 1:0),hasKeys=a.right>a.left
        let first=a.left+(hasKeys ? 1:0)
        guard start<=a.bottom,a.bottom-start<2000 else{throw Failure("请检查首行标题设置和数据行数。")}
        if kind == .scatter && !hasKeys{throw Failure("散点图需要第一列为 X 数值，其余列为 Y 数值。")}
        if kind == .combo && first==a.right{throw Failure("组合图需要分类列及至少两个数值系列。")}
        if kind.round && first != a.right{throw Failure("饼图和环形图请只选择一组数值及其分类。")}
        let n=a.bottom-start+1
        if (kind.round && n>16) || (kind == .radar && !(3...20).contains(n)){throw Failure("饼图和环形图最多 16 项，雷达图需要 3 至 20 项。")}
        if [.bar,.column,.combo,.stacked,.percent].contains(kind) && n>150{throw Failure("柱形图最多 150 个分类，请缩小范围或使用折线图。")}
        var keys=[String](),series=[String](),values=[[Double]]()
        for row in start...a.bottom{
            let label=hasKeys ? calc.display(address(row,a.left)):String(row-start+1)
            if kind == .scatter && (Double(label)?.isFinite != true || abs(Double(label) ?? 0)>1e100){throw Failure("\(address(row,a.left)) 需要有效的 X 数值。")}
            keys.append(label.isEmpty ? String(row-start+1):label)
        }
        for c in first...a.right{
            let label=header ? calc.display(address(a.top,c)):""
            series.append(label.isEmpty ? col(c)+" 列":label)
            var nums=[Double]()
            for row in start...a.bottom{
                let k=address(row,c)
                guard let x=Double(calc.display(k)),x.isFinite,abs(x)<1e100 else{throw Failure("\(k) 为空或不是有效数字，请检查数据或修改范围。")}
                if (kind.round || kind == .radar || kind == .percent) && x<0{throw Failure("此图表不支持负数，请改用柱状图。")}
                nums.append(x)
            }
            values.append(nums)
        }
        if kind.round && values[0].reduce(0,+)<=0{throw Failure("总量必须大于零。")}
        let result=PlotData(keys:keys,series:series,values:values)
        if trend==true && kind.supportsTrend && result.fit(kind)==nil{throw Failure("趋势线需要至少两个不同的 X 值。")}
        try validateScale(result)
        return result
    }
}
public struct PlotData {
    public let keys:[String],series:[String],values:[[Double]]
    public var tsv:String{
        var lines=[(["分类"]+series).joined(separator:"\t")]
        for i in keys.indices{lines.append(([keys[i]]+values.map{number($0[i])}).joined(separator:"\t"))}
        return lines.joined(separator:"\n")
    }
}

public struct LinearFit{
    public let slope:Double,intercept:Double,r2:Double?,low:Double,high:Double
    public func prediction(_ x:Double)->Double{slope*x+intercept}
    public var summary:String{
        let line=String(format:"y = %.6g x %@ %.6g",slope,intercept<0 ? "−":"+",abs(intercept))
        return line+"     R² = "+(r2.map{String(format:"%.5g",$0)} ?? "未定义")
    }
}
public extension PlotData{
    func fit(_ kind:PlotKind)->LinearFit?{
        guard kind.supportsTrend,let y=values.first,y.count>=2 else{return nil}
        let x=kind == .scatter ? keys.compactMap{Double($0)}:y.indices.map{Double($0+1)}
        guard x.count==y.count else{return nil}
        var mx=0.0,my=0.0,xx=0.0,yy=0.0,xy=0.0
        for i in y.indices{
            let dx=x[i]-mx,dy=y[i]-my,n=Double(i+1)
            mx+=dx/n;my+=dy/n
            xx+=dx*(x[i]-mx);yy+=dy*(y[i]-my);xy+=dx*(y[i]-my)
        }
        guard xx>0 else{return nil}
        let slope=xy/xx,b=my-slope*mx
        guard slope.isFinite,b.isFinite else{return nil}
        let r=yy>0 ? xy/sqrt(xx)/sqrt(yy):0
        return LinearFit(slope:slope,intercept:b,r2:yy>0 ? min(1,r*r):nil,low:x.min()!,high:x.max()!)
    }
    func stack(_ percent:Bool)->[[Double]]{
        guard percent else{return values}
        var out=values
        for i in keys.indices{
            let total=values.reduce(0.0){$0+$1[i]}
            for j in values.indices{out[j][i]=total>0 ? values[j][i]/total*100:0}
        }
        return out
    }
}

extension Plot{
    public func regressionReport(_ calc:Calculator)throws->Sheet{
        let data=try self.data(calc)
        guard let fit=data.fit(kind) else{throw Failure("请选择折线图或散点图，且 X 至少有两个不同的数值。")}
        var s=Sheet("线性回归")
        s.reportRow(0,["来源",source.ref,"第一系列",data.series[0]])
        s.reportRow(1,["斜率",number(fit.slope),"截距",number(fit.intercept)])
        s.reportRow(2,["决定系数 R²",fit.r2.map(number) ?? "未定义","样本量",String(data.keys.count)])
        s.reportRow(3,[kind == .scatter ? "X 值":"分类序号 X","观测值 Y","拟合值","残差"],accent:true)
        for i in data.keys.indices{
            let x=kind == .scatter ? Double(data.keys[i])!:Double(i+1)
            let actual=data.values[0][i],predicted=fit.prediction(x)
            s.reportRow(i+4,[number(x),number(actual),number(predicted),number(actual-predicted)])
        }
        for i in 1...3{s.geometry.widths[i]=158}
        return s
    }
}
