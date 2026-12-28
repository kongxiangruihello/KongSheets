import AppKit
import Core

extension Editor {
    func advancedData(_ action:Int)throws {
        let t=records
        if action==20{
            guard sheet.geometry.merges.isEmpty,t.last>0 else{throw Failure("请使用首行为表头且没有合并单元格的数据表。")}
            let names=["不使用"]+(0...t.right).map{col($0)+"  "+String(t.heading($0).prefix(14))}
            let search=NSSearchField()
            search.placeholderString="整行搜索关键词（可选）"
            search.stringValue=state.search
            search.widthAnchor.constraint(equalToConstant:350).isActive=true
            let mode=popup(["同时满足全部条件","满足任一条件"],state.matchAny ? 1:0)
            var controls:[NSView]=[search,mode]
            var rows=[(NSPopUpButton,NSPopUpButton,NSTextField)]()
            for i in 0..<max(3,state.filters.count){
                let old=state.filters.indices.contains(i) ? state.filters[i]:nil
                let field=NSPopUpButton(),op=NSPopUpButton(),term=NSTextField()
                field.addItems(withTitles:names);op.addItems(withTitles:RowFilter.names)
                field.selectItem(at:old.map{$0.column+1} ?? 0);op.selectItem(at:old?.mode ?? 0)
                term.stringValue=old?.term ?? "";term.placeholderString="条件值"
                for (view,width) in [(field as NSView,132),(op as NSView,112),(term as NSView,118)]{
                    view.widthAnchor.constraint(equalToConstant:CGFloat(width)).isActive=true
                }
                controls.append(stack([field,op,term]))
                rows.append((field,op,term))
            }
            let answer=dialog("组合筛选与搜索","同一列可重复选择，例如成绩至少 60 且小于 80。关键词另行匹配整行，首行保留。",controls,"应用",extra:"清空条件")
            if answer==2{state.reset();applyFilters([],enabled:false);return}
            guard answer==0 else{return}
            var filters=[RowFilter]()
            for (field,op,term) in rows where field.indexOfSelectedItem>0{
                filters.append(try RowFilter(field.indexOfSelectedItem-1,op.indexOfSelectedItem,term.stringValue))
            }
            state.search=search.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
            state.matchAny=mode.indexOfSelectedItem==1
            applyFilters(filters,enabled:!filters.isEmpty || !state.search.isEmpty)
            return
        }
        guard grid.extra.isEmpty,state.hidden.isEmpty,sheet.geometry.hiddenRows.isEmpty,sheet.geometry.hiddenCols.isEmpty else{
            throw Failure("请选择连续区域，清除筛选并显示隐藏行列。")
        }
        if action==21{
            guard grid.area.right<=t.right else{throw Failure("请选择含数据的关键列。")}
            let columns=Array(grid.cols)
            let result=try workbookTask("正在核对重复记录…"){try t.reviewed(columns,clean:true,keepLast:false)}
            appendReport(result);return
        }
        let area=grid.area
        let (lo,hi)=try t.outlierBounds(area)
        var flags=Set<String>()
        for r in area.top...area.bottom{
            if let v=Double(t.value(r,area.left)),v.isFinite,(v<lo || v>hi){flags.insert(address(r,area.left))}
        }
        let answer=alert("发现 \(flags.count) 个潜在异常值","\(area.ref) · 四分位距法（1.5 倍）。低于 \(number(lo)) 或高于 \(number(hi)) 的数字会被标记。写入后界限固定，同一选区的浅黄下限和浅红上限规则会被替换。",["临时标记","取消","写入条件格式"])
        if answer==0{
            state.flags=flags;updateFilter();showStatistics();grid.needsDisplay=true
        }else if answer==2{
            modify{s in
                let low=DataRule(area,low:lo,color:"FFF2BB",op:"lessThan")
                let high=DataRule(area,low:hi,color:"FFDAD6",op:"greaterThan")
                var rules=s.rules ?? []
                rules.removeAll{$0.area==area && (($0.op=="lessThan" && $0.color=="FFF2BB") || ($0.op=="greaterThan" && $0.color=="FFDAD6"))}
                s.rules=[low,high]+rules
            }
        }
    }

    func compareGrades()throws{
        let t=records
        guard t.last>0 else{throw Failure("请将表头放在第一行。")}
        let names=(0...t.right).map{col($0)+"  "+String(t.heading($0).prefix(20))}
        let score=popup(names,min(grid.c,t.right)),group=popup(["不分组"]+names)
        let pass=entry("及格线"),excellent=entry("优秀线")
        pass.stringValue="60";excellent.stringValue="90"
        let views=[stack([label("成绩列"),score]),stack([label("分组列"),group]),stack([label("及格线"),pass]),stack([label("优秀线"),excellent])]
        guard dialog("班级成绩对比","首行为表头，仅汇总可见行。每条有效记录按一人成绩统计，缺分和异常值单列。",views,"生成新表")==0 else{return}
        guard let p=Double(pass.stringValue),let e=Double(excellent.stringValue) else{throw Failure("请输入数字分数线。")}
        let g=group.indexOfSelectedItem-1
        let out=try t.gradeComparison(score:score.indexOfSelectedItem,group:g<0 ? nil:g,pass:p,excellent:e,hidden:state.hidden.union(sheet.geometry.hiddenRows))
        appendReport(out)
    }
}
