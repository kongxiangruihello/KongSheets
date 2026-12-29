import AppKit
import Core

extension Editor {
    func statisticalAction(_ action:Int,_ plot:Plot)throws{
        window.makeFirstResponder(grid);commit()
        let snapshot=book,current=index
        if action==16 {
            guard plot.statisticalLink==nil else{throw Failure("已有源数据。更换前请先解除关联。")}
            let indices=book.sheets.indices.filter{$0 != current && book.sheets[$0].visibility==nil}
            guard !indices.isEmpty else{throw Failure("请在同一工作簿中准备一张可见源表。")}
            let page=popup(indices.map{book.sheets[$0].name})
            let column=entry("列标，例如 C")
            let mode=popup(["帕累托图","经验累积分布图"],plot.kind == .scatter ? 1:0)
            guard dialog("关联已有统计图","适用于旧版统计明细。仅在全列重新计算的结果与当前明细逐格一致时关联。",[stack([label("统计方式"),mode]),stack([label("源工作表"),page]),stack([label("源数据列"),column])],"核对并关联")==0 else{return}
            let key=column.stringValue.trimmingCharacters(in:.whitespacesAndNewlines).uppercased()
            guard let (r,c)=pos(key+"1"),r==0,col(c)==key,c<256,indices.indices.contains(page.indexOfSelectedItem) else{throw Failure("请输入有效的列标，例如 A 或 AB。")}
            let source=indices[page.indexOfSelectedItem],cumulative=mode.indexOfSelectedItem==1
            let next=try workbookTask("正在逐格核对统计明细…"){
                try snapshot.linkingChart(on:current,id:plot.id,source:source,column:c,cumulative:cumulative)
            }
            change(next,current);status.stringValue="已关联 "+book.sheets[source].name+" · "+key+" 列"
            return
        }
        guard let link=plot.statisticalLink else{throw Failure("此图没有关联源数据。旧版统计图可使用「关联已有统计图」。")}
        if action==17{
            guard alert("解除统计关联？","保留当前图表和全部明细，解除后不再从「"+link.sheetName+"」刷新。",["取消","解除关联"])==1 else{return}
            var p=plot;p.statisticalLink=nil;putPlot(p);return
        }
        if action==15{
            let (target,column)=try link.resolve(book,excluding:index)
            state.reset();index=target;refresh();grid.select(0,column)
            status.stringValue="源数据 · "+sheet.name+" · "+col(column)+" 列"
            return
        }
        guard !state.filtering else{throw Failure("请先清除当前统计表的筛选。")}
        let plan=try workbookTask("正在核对源数据…"){
            try snapshot.refreshingChart(on:current,id:plot.id)
        }
        guard let revised=plan.book.sheets[current].charts?.first(where:{$0.id==plot.id}) else{throw Failure("未找到统计图。")}
        if plan.changed==0 && plan.book.sheets[current].cells==snapshot.sheets[current].cells && revised==plot{
            _=alert("统计结果已是最新",plan.source);return
        }
        let panel=NSAlert()
        panel.messageText="刷新「"+String(plot.title.prefix(36))+"」？"
        panel.informativeText=plan.source+"\n统计明细从 \(plan.oldRows) 行变为 \(plan.newRows) 行，共 \(plan.changed) 格数值变化。可一次撤销。"
        let preview=ChartPreview(frame:NSRect(x:0,y:0,width:440,height:262))
        preview.artwork=(revised,try revised.data(Calculator(plan.book,current)))
        panel.accessoryView=preview
        panel.addButton(withTitle:"刷新");panel.addButton(withTitle:"取消")
        guard panel.runModal() == .alertFirstButtonReturn else{return}
        change(plan.book,current);focusPlot(plot.id)
        status.stringValue="已刷新 "+plan.source+" · "+String(plan.changed)+" 格变化"
    }
}
