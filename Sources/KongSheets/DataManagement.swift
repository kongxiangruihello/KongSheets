import AppKit
import Core

extension Editor{
    func manageData(_ action:Int)throws{
        let area=grid.area
        if action==19{
            let enable = !sheet.protected
            guard !sheet.externalLock else{throw Failure("请在原软件中管理受密码保护的工作表。")}
            let caption=enable ? "保护工作表":"解除工作表保护"
            let note=enable ? "默认锁定所有单元格。若要允许填写部分区域，请先选中该区域，在「数据」中选择「解锁选区」。此功能用于防止误改，不加密文件。":"解除后可编辑所有单元格，原有锁定标记会保留。"
            guard alert(caption+" · "+sheet.name,note,["取消",caption])==1 else{return}
            var next=book
            try next.sheets[index].setProtection(enable)
            change(next,index,protectionToggle:true);return
        }
        guard !sheet.protected else{throw Failure("请先解除工作表保护。")}
        if action==15{
            var rules=sheet.rules ?? []
            guard !rules.isEmpty else{throw Failure("当前表没有条件格式或数据验证规则。")}
            let names=["lessThan":"小于","greaterThan":"大于","equal":"等于","lessThanOrEqual":"小于等于","greaterThanOrEqual":"大于等于","dataBar":"数据条","iconSet":"箭头图标集","colorScale":"色阶"]
            let choices=rules.enumerated().map{n,r -> String in
                var desc=names[r.op] ?? "数值范围"
                if let low=r.low{desc+=" "+number(low)}
                if let high=r.high{desc+=" 至 "+number(high)}
                if !r.options.isEmpty{desc="下拉 · "+r.options.joined(separator:"、")}
                return "\(n+1)  "+r.area.ref+"  "+desc
            }
            let list=popup(choices,rules.firstIndex{$0.area.overlaps(area)} ?? 0)
            let response=dialog("条件格式与验证","选择一条规则以定位或移除，其他规则保持不变。",[list],"定位",extra:"删除规则")
            let n=list.indexOfSelectedItem
            guard rules.indices.contains(n) else{return}
            if response==0{
                let target=rules[n].area
                grid.select(target.top,target.left);grid.select(target.bottom,target.right,true)
            }else if response==2 && alert("删除规则？",choices[n],["取消","删除"])==1{
                rules.remove(at:n);modify{$0.rules=rules.isEmpty ? nil:rules}
            }
            return
        }
        guard grid.extra.isEmpty,state.hidden.isEmpty,sheet.geometry.hiddenRows.isEmpty,sheet.geometry.hiddenCols.isEmpty else{throw Failure("请先显示全部行列并选择一个连续区域。")}
        if action==16{
            let options=try records.listOptions(area)
            let target=entry("例如 D2:D100")
            guard dialog("提取下拉选项","从 "+area.ref+" 提取 "+String(options.count)+" 个不重复选项。源数据改变后需重新提取。\n"+String(options.joined(separator:"、").prefix(80)),[target],"应用到目标区域")==0 else{return}
            let parts=target.stringValue.uppercased().components(separatedBy:":")
            guard parts.count<=2,let (r,c)=pos(parts[0]),let (y,x)=pos(parts.last!),max(r,y)<100000,max(c,x)<256 else{throw Failure("请填写有效的目标区域。")}
            let dst=Span(r,c,y,x)
            var rules=sheet.rules ?? []
            let rule=DataRule(dst,options:options)
            guard !rules.contains(where:{$0.color==nil && $0.area.overlaps(dst)}) else{throw Failure("目标区域已有验证规则，请先在规则管理中移除。")}
            for (key,value) in sheet.cells{
                if let (row,col)=pos(key),dst.contains(row,col),!rule.accepts(value.raw){throw Failure(key+" 的值不在列表内。")}
            }
            rules.append(rule);modify{$0.rules=rules};grid.select(dst.top,dst.left);return
        }
        apply{v in var cell=v;cell.unlocked=action==17 ? true:nil;return cell}
        status.stringValue=area.ref+(action==17 ? " 已设为可编辑":" 已设为锁定")+" · 开启工作表保护后生效"
    }
    func adjustPivot()throws{
        guard var source=sheet.pivotSource,let group=source.groups.first,let column=source.column,!source.fields.isEmpty else{throw Failure("请先打开含列字段且可刷新的数据透视表。")}
        let names=source.fields.enumerated().map{col($0.offset)+"  "+String($0.element.prefix(24))}
        let row=popup(names,group),colField=popup(names,column),value=popup(names,source.measure),metric=popup(Records.measures,source.mode)
        let second=popup(["不使用"]+names,source.groups.count>1 ? source.groups[1]+1:0)
        let third=popup(["不使用"]+names,source.groups.count>2 ? source.groups[2]+1:0)
        let swap=Button("交换行列字段"){
            let a=row.indexOfSelectedItem
            row.selectItem(at:colField.indexOfSelectedItem);colField.selectItem(at:a)
        }
        let controls=[stack([label("首要行字段"),row]),stack([label("第二分组"),second]),stack([label("第三分组"),third]),stack([label("列字段"),colField]),swap,stack([label("统计列"),value]),stack([label("汇总方式"),metric])]
        let choice=dialog("调整透视表 · "+source.name,"可保留原表进行对照，或更新当前透视表。",controls,"生成对照表",extra:"更新当前表")
        guard choice==0 || choice==2 else{return}
        source.groups=[row.indexOfSelectedItem,second.indexOfSelectedItem-1,third.indexOfSelectedItem-1].filter{$0>=0}
        source.column=colField.indexOfSelectedItem
        source.measure=value.indexOfSelectedItem;source.mode=metric.indexOfSelectedItem
        var result=try source.refresh(book)
        if choice==0{appendReport(result);return}
        guard alert("更新当前透视表？","当前表的手动修改会被替换，可撤销。",["取消","更新"])==1 else{return}
        result.name=sheet.name;result.tabColor=sheet.tabColor
        state.reset();modify{$0=result};grid.select(0,0)
    }
}
