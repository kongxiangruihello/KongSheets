import Foundation

// Quoted strings are literals. A sheet qualifier applies to both ends of a range.
private let moveRefs=try! NSRegularExpression(pattern:#"(?i)"(?:[^"]|"")*"|(?<![\p{L}\p{N}_.$])(?:('(?:[^']|'')+'|[\p{L}\p{N}_.]+)!)?(\$?[A-Z]{1,3}\$?[1-9][0-9]*)(?:\s*:\s*(\$?[A-Z]{1,3}\$?[1-9][0-9]*))?(?![\p{L}\p{N}_.!(])"#)

extension Book{
    public func moving(_ area:Span,in index:Int,to target:Span,copy:Bool=false)throws->Book{
        let old=sheets[index],dy=target.top-area.top,dx=target.left-area.left
        guard target.top>=0,target.left>=0,target.bottom<100000,target.right<256,
              target.bottom-area.bottom==dy,target.right-area.right==dx,
              (area.bottom-area.top+1)*(area.right-area.left+1)<=100000 else{throw Failure("目标超出范围或选区超过 10 万格。")}
        if target==area{return self}
        guard old.geometry.hiddenRows.isEmpty,old.geometry.hiddenCols.isEmpty,
              !old.geometry.merges.contains(where:{$0.overlaps(area) || $0.overlaps(target)}) else{throw Failure("请显示隐藏行列并避开合并单元格。")}
        var result=self
        if !copy{
            for r in area.top...area.bottom{for c in area.left...area.right{
                var empty=Cell();empty.unlocked=old.cells[address(r,c)]?.unlocked
                result.sheets[index].set(address(r,c),empty)
            }}
        }
        for r in area.top...area.bottom{for c in area.left...area.right{
            let cell=old.cells[address(r,c)] ?? Cell()
            let destination=address(r+dy,c+dx)
            var placed=copy ? try cell.translated(dy,dx):cell
            placed.unlocked=old.cells[destination]?.unlocked
            result.sheets[index].set(destination,placed)
        }}
        if !copy{
            for (i,sheet) in result.sheets.enumerated(){
                for (key,cell) in sheet.cells where cell.raw.hasPrefix("=") && (i==index || cell.raw.contains("!")){
                    let text=NSMutableString(string:cell.raw)
                    for match in moveRefs.matches(in:cell.raw,range:NSRange(location:0,length:text.length)).reversed(){
                        func part(_ j:Int)->String?{
                            let range=match.range(at:j)
                            return range.location==NSNotFound ? nil:text.substring(with:range)
                        }
                        guard let a=part(2) else{continue}
                        if var name=part(1){
                            if name.first=="'"{name=String(name.dropFirst().dropLast()).replacingOccurrences(of:"''",with:"'")}
                            if name.caseInsensitiveCompare(old.name) != .orderedSame{continue}
                        }else if i != index{continue}
                        func position(_ token:String)->(Int,Int)?{pos(token.uppercased().replacingOccurrences(of:"$",with:""))}
                        let b=part(3)
                        guard let (r,c)=position(a),let (y,x)=position(b ?? a),Span(r,c,y,x).overlaps(area) else{continue}
                        guard area.contains(r,c),area.contains(y,x) else{
                            throw Failure(sheet.name+" · "+key+" 的公式范围与选区部分重叠。为避免改变计算结果，请移动完整范围或按住 ⌥ 复制。")
                        }
                        func moved(_ t:String,_ row:Int,_ column:Int)->String{
                            let prefix=t.first=="$" ? "$":""
                            let absolute=t.dropFirst().contains("$") ? "$":""
                            return prefix+col(column+dx)+absolute+String(row+dy+1)
                        }
                        if let b=b{text.replaceCharacters(in:match.range(at:3),with:moved(b,y,x))}
                        text.replaceCharacters(in:match.range(at:2),with:moved(a,r,c))
                    }
                    if text as String != cell.raw{
                        var v=cell;v.raw=text as String;result.sheets[i].set(key,v)
                    }
                }
            }
        }
        try checkProtection(result)
        for i in sheets.indices{try result.sheets[i].validChanges(from:sheets[i])}
        return result
    }
}
