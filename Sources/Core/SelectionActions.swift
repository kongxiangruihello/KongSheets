import Foundation

public enum QuickStatistic:String,CaseIterable {
    case sum="SUM",average="AVERAGE",count="COUNT",maxValue="MAX",minValue="MIN"
    public var title:String{
        switch self {
        case .sum:return "求和"
        case .average:return "平均值"
        case .count:return "数字计数"
        case .maxValue:return "最大值"
        case .minValue:return "最小值"
        }
    }
}

public enum QuickFormat:String,CaseIterable {
    case header="表头",total="合计行",numeric="两位小数",percent="百分比",wrapped="多行文字",clear="清除格式"
    public func apply(_ original:Cell)->Cell{
        var cell=original
        switch self{
        case .header,.total:
            cell.style=(cell.style & 3) | 1
            cell.fill=self == .header ? "216B52":"D9EDE5"
            cell.ink=self == .header ? "FFFFFF":"174C3C"
            cell.vertical="center"
            if self == .header{cell.alignment="center";cell.wrap=true}
        case .numeric,.percent:
            cell.kind=self == .numeric ? 2:10
            cell.formatCode=nil
        case .wrapped:cell.wrap=true;cell.vertical="top";cell.alignment="left"
        case .clear:return original.styled(like:Cell())
        }
        return cell
    }
}

public extension Sheet {
    func adjacentFillEnd(_ source:Span)throws->Int{
        let start=source.bottom+1
        guard start<100000 else{throw Failure("已到工作表末行。")}
        func filled(_ row:Int,_ col:Int)->Bool{!(cells[address(row,col)]?.raw ?? "").isEmpty}
        guard let guide=[source.left-1,source.right+1].first(where:{(0..<256).contains($0) && filled(start,$0)}) else{
            throw Failure("选区左侧或右侧的下一行需要有连续数据。")
        }
        var end=source.bottom
        while end<99999 && filled(end+1,guide){
            if (source.left...source.right).contains(where:{c in
                let v=cells[address(end+1,c)]
                return !(v?.raw ?? "").isEmpty || v?.link != nil || v?.note != nil || sparks?[address(end+1,c)] != nil
            }){break}
            end+=1
        }
        guard end>=start else{throw Failure("下一行已有内容，未执行填充。")}
        return end
    }

    mutating func summarize(_ area:Span,byColumn:Bool,using function:QuickStatistic)throws->Span{
        let bottom=area.bottom+1,right=area.right+1
        let target=byColumn ? Span(bottom,area.left,bottom,area.right):Span(area.top,right,area.bottom,right)
        let whole=Span(area.top,area.left,target.bottom,target.right)
        let layout=geometry
        guard target.bottom<100000,target.right<256,
              (area.bottom-area.top+1)*(area.right-area.left+1)<=100000,
              !layout.merges.contains(where:{$0.overlaps(whole)}),
              !layout.hiddenRows.contains(where:{(whole.top...whole.bottom).contains($0)}),
              !layout.hiddenCols.contains(where:{(whole.left...whole.right).contains($0)}) else{
            throw Failure("请选择不超过 10 万格的可见区域，避开合并单元格并留出结果位置。")
        }
        var pending=[String:Cell]()
        for n in (byColumn ? area.left:area.top)...(byColumn ? area.right:area.bottom){
            let input=byColumn ? Span(area.top,n,area.bottom,n):Span(n,area.left,n,area.right)
            let key=byColumn ? address(bottom,n):address(n,right)
            var cell=cells[key] ?? Cell()
            guard cell.raw.isEmpty,cell.link==nil,cell.note==nil,sparks?[key]==nil,!locked(key) else{
                throw Failure(key+" 已有内容或被锁定，整批统计均未写入。")
            }
            cell.raw="="+function.rawValue+"("+input.ref+")"
            pending[key]=cell
        }
        for (key,value) in pending{set(key,value)}
        return target
    }
}
