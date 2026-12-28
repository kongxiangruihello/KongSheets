import Foundation

public enum PlotKind:String, Codable,CaseIterable {
    case column="柱状图",bar="条形图",line="折线图",pie="饼图",ring="环形图",area="面积图",scatter="散点图",radar="雷达图",combo="柱线组合图"
    public var round:Bool{self == .pie || self == .ring}
}
public enum Palette:String,Codable,CaseIterable {
    case jade="青绿山水",blue="学术蓝",earth="敦煌",ink="期刊灰阶"
    public var colors:[String]{
        switch self{
        case .jade:return ["176856","DA8544","4274AC","A84A58","6D9E77","786099","C4A236","268E9E"]
        case .blue:return ["234D83","2E95AF","DA7737","8A5195","47815C","AD4C64","6969C5","8E7924"]
        case .earth:return ["9F3F28","1C716F","DEA439","3D5D84","AD6687","977147","739058","BC6C34"]
        case .ink:return ["212121","868686","494949","BABABA","646464","A6A6A6","363636","D5D5D5"]
        }
    }
}
public struct Plot:Codable,Equatable {
    public var id=UUID(),title:String,kind:PlotKind,source:Span
    public var histogram:Bool?
    public var theme=Palette.jade,legend=true,labels=false,header=true
    public var x=100.0,y=100.0,width=600.0,height=370.0
    public init(_ source:Span,_ kind:PlotKind,_ title:String){
        self.source=source;self.kind=kind;self.title=title
    }
    public func validate()throws{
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
        if [.bar,.column,.combo].contains(kind) && n>150{throw Failure("柱形图最多 150 个分类，请缩小范围或使用折线图。")}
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
                if (kind.round || kind == .radar) && x<0{throw Failure("此图表不支持负数，请改用柱状图。")}
                nums.append(x)
            }
            values.append(nums)
        }
        if kind.round && values[0].reduce(0,+)<=0{throw Failure("总量必须大于零。")}
        return PlotData(keys:keys,series:series,values:values)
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
