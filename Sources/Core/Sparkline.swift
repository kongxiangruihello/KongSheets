import Foundation

public struct Sparkline:Codable,Equatable{
    public let source:Span,bars:Bool
    public init(_ range:Span,_ bars:Bool=false){source=range;self.bars=bars}
    public func values(_ calc:Calculator)->[Double]?{
        let a=source
        guard a.top>=0,a.bottom<100000,a.left>=0,a.right<256,a.bottom>=a.top,a.right>=a.left,
              (a.top==a.bottom || a.left==a.right),a.bottom-a.top<2000 else{return nil}
        var points=[Double]()
        for r in a.top...a.bottom{for c in a.left...a.right{
            guard let n=Double(calc.display(address(r,c))),n.isFinite,abs(n)<1e100 else{return nil}
            points.append(n)
        }}
        return points.count>1 ? points:nil
    }
}
extension Sheet{
    public mutating func addSparks(_ area:Span,at row:Int,_ column:Int,byRow:Bool,bars:Bool,_ calc:Calculator)throws{
        let n=byRow ? area.bottom-area.top+1:area.right-area.left+1
        guard n<=1000,(area.bottom-area.top+1)*(area.right-area.left+1)<=100000 else{throw Failure("一次最多插入 1,000 张迷你图、10 万个数据点。")}
        var result=sparks ?? [:]
        for i in 0..<n{
            let r=row+(byRow ? i:0),c=column+(byRow ? 0:i)
            guard r>=0,c>=0,r<100000,c<256 else{throw Failure("目标区域越界。")}
            let key=address(r,c)
            guard !area.contains(r,c),(cells[key]?.raw ?? "").isEmpty,result[key]==nil,
                  !geometry.merges.contains(where:{$0.contains(r,c)}) else{throw Failure(key+" 已占用或属于合并区域，请选择空白位置。")}
            let src=byRow ? Span(area.top+i,area.left,area.top+i,area.right):Span(area.top,area.left+i,area.bottom,area.left+i)
            let spark=Sparkline(src,bars)
            guard spark.values(calc) != nil else{throw Failure(src.ref+" 需要 2 至 2,000 个连续数值。")}
            result[key]=spark
        }
        sparks=result
    }
    var sparkXML:String{
        guard let items=sparks,!items.isEmpty else{return ""}
        var result="<extLst><ext uri='{05C60535-1F16-4fd2-B633-F4F36F0B64E0}' xmlns:x14='http://schemas.microsoft.com/office/spreadsheetml/2009/9/main'><x14:sparklineGroups xmlns:xm='http://schemas.microsoft.com/office/excel/2006/main'>"
        let prefix=xml("'"+name.replacingOccurrences(of:"'",with:"''")+"'!")
        for bars in [false,true]{
            let keys=items.keys.filter{items[$0]?.bars==bars}.sorted()
            if keys.isEmpty{continue}
            result+="<x14:sparklineGroup type='\(bars ? "column":"line")' last='1'><x14:colorSeries rgb='FF176856'/><x14:colorLast rgb='FFBD593C'/><x14:sparklines>"
            for key in keys{
                result+="<x14:sparkline><xm:f>\(prefix)\(items[key]!.source.ref)</xm:f><xm:sqref>\(xml(key))</xm:sqref></x14:sparkline>"
            }
            result+="</x14:sparklines></x14:sparklineGroup>"
        }
        return result+"</x14:sparklineGroups></ext></extLst>"
    }
    mutating func readSparks(_ root:XMLNode){
        for ext in children(children(root,"extLst").first,"ext"){
            for group in children(children(ext,"sparklineGroups").first,"sparklineGroup"){
                let type=attribute(group,"type")
                guard ["","line","column"].contains(type) else{continue}
                for spark in children(children(group,"sparklines").first,"sparkline"){
                    guard let formula=children(spark,"f").first?.stringValue,let sep=formula.lastIndex(of:"!"),
                          let target=children(spark,"sqref").first?.stringValue?.replacingOccurrences(of:"$",with:""),
                          let (r,c)=pos(target),r<100000,c<256 else{continue}
                    let sheet=String(formula[..<sep])
                    guard sheet==name || sheet=="'"+name.replacingOccurrences(of:"'",with:"''")+"'" else{continue}
                    let pair=formula[formula.index(after:sep)...].replacingOccurrences(of:"$",with:"").components(separatedBy:":")
                    guard pair.count==2,let (a,b)=pos(pair[0]),let (y,x)=pos(pair[1]),max(a,y)<100000,max(b,x)<256 else{continue}
                    if sparks==nil{sparks=[:]}
                    sparks?[address(r,c)]=Sparkline(Span(a,b,y,x),type=="column")
                }
            }
        }
    }
}
