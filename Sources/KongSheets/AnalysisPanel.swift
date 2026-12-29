import AppKit
import Core

extension Editor{
    func analysisMenu()->Choices{
        let m=Choices("分析",["数据透视表…","多条件分类汇总…","刷新当前汇总表","描述性统计…","成绩分布与及格率…","频数直方图…","合并工作表…","重复记录核对与清理…","色阶","数据条","箭头图标集","调整透视字段与统计方式…","班级成绩对比与自定义分数线…"]){[weak self] i in
            guard let e=self else{return}
            e.window.makeFirstResponder(e.grid);e.commit()
            do{try e.analyze(i)}catch{_=alert("无法完成分析",error.localizedDescription)}
        }
        m.contentTintColor=green;return m
    }
    func appendReport(_ result:Sheet){
        var b=book,s=result,n=1
        while b.sheets.contains(where:{$0.name.caseInsensitiveCompare(s.name) == .orderedSame}){n+=1;s.name=result.name+" \(n)"}
        b.sheets.append(s);change(b,b.sheets.count-1);grid.select(0,0)
    }
    func analyze(_ i:Int)throws{
        if i==12{try compareGrades();return}
        if i==11{try adjustPivot();return}
        if i==2{
            if sheet.pivotSource==nil,let p=sheet.charts?.first(where:{$0.statisticalLink != nil}){
                try statisticalAction(14,p);return
            }
            guard let src=sheet.pivotSource else{throw Failure("请打开由未筛选数据生成的透视表或多条件汇总表。")}
            var s=try src.refresh(book)
            guard alert("刷新「"+sheet.name+"」？","将从源表重新计算并替换本表，包括手工修改。可撤销。",["取消","刷新"])==1 else{return}
            s.name=sheet.name;s.tabColor=sheet.tabColor
            state.reset();modify{$0=s};grid.select(0,0);return
        }
        if i>=8{
            let a=grid.area
            guard state.hidden.isEmpty else{throw Failure("视觉规则覆盖整个选区，请先清除筛选。")}
            modify{s in
                var rules=s.rules ?? []
                rules.removeAll{$0.visual && $0.area==a}
                rules.insert(.visualRule(a,i-8),at:0);s.rules=rules
            }
            return
        }
        if i==6{
            guard book.sheets.count>1 else{throw Failure("请先在工作簿中准备至少两张表。")}
            let choices=book.sheets.map{NSButton(checkboxWithTitle:$0.name,target:nil,action:nil)}
            for b in choices{b.state = .on}
            let list=stack(choices,true)
            list.frame=NSRect(origin:.zero,size:list.fittingSize)
            let scroll=NSScrollView();scroll.hasVerticalScroller=true
            scroll.widthAnchor.constraint(equalToConstant:320).isActive=true
            scroll.heightAnchor.constraint(equalToConstant:min(240,list.frame.height+8)).isActive=true
            scroll.documentView=list
            guard dialog("合并工作表","按第一行列名对齐，列顺序可以不同。复制计算结果，包含隐藏行，增加来源表名。",[scroll],"合并到新表")==0 else{return}
            appendReport(try book.combined(choices.indices.filter{choices[$0].state == .on}));return
        }
        let t=records
        guard t.last>0 else{throw Failure("首行作为表头，请先添加数据行。")}
        let labels=(0...t.right).map{col($0)+"  "+String(t.heading($0).prefix(20))}
        let field=popup(labels,min(grid.c,t.right))
        let scope=state.hidden.isEmpty ? "首行为表头，结果写入新工作表。":"仅分析当前可见行，生成独立快照。"
        if i<=1{
            let second=popup(["不使用"]+labels),third=popup(["不使用"]+labels)
            let column=popup(labels,min(1,t.right)),measure=popup(labels,t.right)
            let mode=popup(Records.measures)
            var views:[NSView]=[stack([label("行字段"),field]),stack([label("第二分组"),second]),stack([label("第三分组"),third])]
            if i==0{views.append(stack([label("列字段"),column]))}
            views.append(stack([label("统计列"),measure]))
            if i==0{views.append(stack([label("汇总方式"),mode]))}
            guard dialog(i==0 ? "数据透视表":"多条件分类汇总",scope+" 合计和平均值只使用数字。",views,"生成")==0 else{return}
            let groups=[field.indexOfSelectedItem,second.indexOfSelectedItem-1,third.indexOfSelectedItem-1].filter{$0>=0}
            appendReport(try t.pivot(groups,column:i==0 ? column.indexOfSelectedItem:nil,measure:measure.indexOfSelectedItem,mode:mode.indexOfSelectedItem,hidden:state.hidden))
        }else if i<=5{
            let bins=entry("1 至 30");bins.stringValue="10"
            var views:[NSView]=[stack([label("统计列"),field])]
            if i==5{views.append(stack([label("等宽分组数"),bins]))}
            let notes=["四分位数采用线性插值，标准差按样本计算。","仅统计 0 至 100 分，及格线 60，优秀线 90。","左闭右开，最后一组包含最大值。"]
            guard dialog(["描述性统计","成绩分析","频数直方图"][i-3],scope+notes[i-3],views,"生成")==0 else{return}
            appendReport(try t.distribution(field.indexOfSelectedItem,kind:i-3,bins:Int(bins.stringValue) ?? 0,hidden:state.hidden))
        }else{
            guard state.hidden.isEmpty else{throw Failure("请先清除筛选再核对全表。")}
            let match=popup(["当前列","所选列","整行内容"]),keep=popup(["保留第一条","保留最后一条"]),action=popup(["生成重复记录清单","生成去重副本"])
            guard dialog("重复记录核对","忽略首尾空格及英文字母大小写，空白键不参与。结果为数值副本，原表不变。",[match,keep,action],"生成")==0 else{return}
            let keys=match.indexOfSelectedItem==0 ? [grid.c]:match.indexOfSelectedItem==1 ? Array(grid.cols):Array(0...t.right)
            appendReport(try t.reviewed(keys,clean:action.indexOfSelectedItem==1,keepLast:keep.indexOfSelectedItem==1))
        }
    }
}
