import AppKit
import Core

extension Editor {
    func fillToNeighbor(){
        window.makeFirstResponder(grid);commit()
        guard grid.extra.isEmpty,state.hidden.isEmpty,sheet.geometry.hiddenCols.isEmpty,sheet.geometry.hiddenRows.isEmpty else{
            _=alert("请选中一块连续区域，并先显示全部行列。");return
        }
        let source=grid.area
        do{
            let end=try sheet.adjacentFillEnd(source)
            var b=book
            try b.sheets[index].extendSelection(source,to:end,across:false)
            try book.checkProtection(b)
            try b.sheets[index].validChanges(from:sheet)
            change(b,index)
            status.stringValue="已向下填充 \(end-source.bottom) 行，至第 \(end+1) 行"
        }catch{_=alert("未执行填充",error.localizedDescription)}
    }

    func quickStats(_ function:QuickStatistic,byColumn:Bool){
        window.makeFirstResponder(grid);commit()
        guard grid.extra.isEmpty,state.hidden.isEmpty else{_=alert("请清除筛选并选中一块连续区域。");return}
        do{
            var b=book
            let result=try b.sheets[index].summarize(grid.area,byColumn:byColumn,using:function)
            try book.checkProtection(b)
            try b.sheets[index].validChanges(from:sheet)
            change(b,index)
            grid.select(result.top,result.left)
            grid.select(result.bottom,result.right,true)
            status.stringValue=function.title+" · "+result.ref
        }catch{_=alert("未写入统计结果",error.localizedDescription)}
    }
    func quickStyle(_ preset:QuickFormat){
        window.makeFirstResponder(grid);commit()
        apply{preset.apply($0)}
    }

    func shiftSelection(rows:Bool,delete:Bool,after:Bool=false){
        window.makeFirstResponder(grid);commit()
        guard grid.extra.isEmpty,state.hidden.isEmpty,sheet.geometry.hiddenRows.isEmpty,sheet.geometry.hiddenCols.isEmpty else{
            _=alert("请选中一块连续区域，并先显示全部行列。");return
        }
        guard !book.referenced(index) else{_=alert("其他工作表引用了本表，请先调整跨表引用再插删行列。");return}
        let range=rows ? grid.rows:grid.cols
        let count=range.count,name=rows ? "行":"列"
        let start=after ? range.upperBound+1:range.lowerBound
        guard count<=256,start+count<=(rows ? 100000:256) else{_=alert("每次最多操作 256 "+name+"，且不能超出工作表范围。");return}
        if delete {
            let label=rows ? "\(range.lowerBound+1) 至 \(range.upperBound+1)":col(range.lowerBound)+" 至 "+col(range.upperBound)
            guard alert("删除 \(count) "+name+"？","将删除 "+label+" 的整"+name+"数据，包括选区以外的内容。",["取消","删除"])==1 else{return}
        }
        do{
            var b=book
            try b.sheets[index].shift(rows:rows,at:start,delta:delete ? -count:count)
            try book.checkProtection(b)
            change(b,index)
            grid.select(rows ? start:grid.r,rows ? grid.c:start)
            status.stringValue=(delete ? "已删除 ":"已插入 ")+String(count)+" "+name
        }catch{_=alert("行列未调整",error.localizedDescription)}
    }
}
