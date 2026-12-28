import AppKit
import Core

final class TableViewState {
    var filters=[RowFilter](),matchAny=false,search=""
    var hidden=Set<Int>(),flags=Set<String>()
    var filtering=false,last=0,right=0
    var summary=label("",12)
    var row:NSStackView?
    func reset(){matchAny=false;search="";filters=[];hidden=[];flags=[];filtering=false;last=0;right=0}
}
extension Editor {
    var records:Records{Records(sheet,calc)}
    func dataMenu()->Choices{
        Choices("数据",["升序排列","降序排列","多条件排序…","表头筛选…","清除所有筛选","下拉列表…","数字范围验证…","条件格式…","清除选区规则","查找重复项…","删除重复记录…","文本分列…","检查空白及异常…","分类汇总…","清除检查标记","管理条件格式与验证…","从选区提取下拉选项…","解锁选区","锁定选区","保护或解除工作表保护…","组合筛选与搜索…","按所选列一键去重到新表","异常值标记与条件格式…"]){[weak self] i in
            guard let e=self else{return}
            e.window.makeFirstResponder(e.grid)
            e.performData(i)
        }
    }
    func filterBar()->NSStackView{
        let bar=stack([state.summary,Button("组合筛选"){[weak self] in self?.performData(20)},Button("显示全部"){[weak self] in self?.performData(4)}])
        state.summary.textColor=green;bar.isHidden=true;state.row=bar;return bar
    }
    func updateFilter(){
        if state.filtering{
            let t=records
            state.last=t.last;state.right=t.right
            state.hidden=t.filtered(state.filters,any:state.matchAny,search:state.search)
            if state.hidden.contains(grid.r) || state.hidden.contains(grid.y){grid.r=0;grid.y=0}
        }else{state.hidden=[]}
        state.row?.isHidden = !state.filtering && state.flags.isEmpty
    }
    func showStatistics(){
        if state.filtering{
            var stats=Stats()
            for row in 1..<(state.last+1) where !state.hidden.contains(row){stats.add(calc.display(address(row,grid.c)))}
            let fields=state.filters.map{col($0.column)}.joined(separator:state.matchAny ? "或":"且")+(state.search.isEmpty ? "":" · 搜索 "+String(state.search.prefix(10)))
            state.summary.stringValue="筛选 \(fields)   \(stats.rows) / \(state.last) 行    \(col(grid.c)) 列合计 \(number(stats.sum))    平均 \(stats.average)"
        }else if !state.flags.isEmpty{state.summary.stringValue="标记了 \(state.flags.count) 个单元格，橙色底纹仅供检查"}
    }
    func popup(_ titles:[String],_ initial:Int=0)->NSPopUpButton{
        let p=NSPopUpButton();p.addItems(withTitles:titles)
        if titles.indices.contains(initial){p.selectItem(at:initial)}
        p.widthAnchor.constraint(equalToConstant:210).isActive=true;return p
    }
    func entry(_ placeholder:String)->NSTextField{
        let f=NSTextField();f.placeholderString=placeholder;f.widthAnchor.constraint(equalToConstant:220).isActive=true;return f
    }
    func dialog(_ title:String,_ message:String,_ views:[NSView],_ action:String="确定",extra:String?=nil)->Int{
        let a=NSAlert();a.messageText=title;a.informativeText=message
        let body=stack(views,true);body.frame=NSRect(origin:.zero,size:body.fittingSize)
        let size=body.fittingSize
        let width=max(320,size.width+36)
        let inset=NSView(frame:NSRect(x:0,y:0,width:width,height:size.height+16))
        body.frame.origin=NSPoint(x:18,y:8)
        inset.addSubview(body)
        if size.height>370{
            let scroll=NSScrollView(frame:NSRect(x:0,y:0,width:width+18,height:370))
            scroll.hasVerticalScroller=true;scroll.documentView=inset
            inset.scroll(NSPoint(x:0,y:inset.frame.height-370))
            a.accessoryView=scroll
        }else{a.accessoryView=inset}
        a.addButton(withTitle:action);a.addButton(withTitle:"取消")
        if let text=extra{a.addButton(withTitle:text)}
        return a.runModal().rawValue-1000
    }
    func applyFilters(_ fs:[RowFilter],enabled:Bool=true){
        state.flags=[];state.filters=fs;state.filtering=enabled;updateFilter();grid.resizeGrid()
        grid.select(0,grid.c);window.makeFirstResponder(grid)
    }
    func showFilter(_ c:Int){
        guard sheet.geometry.merges.isEmpty else{_=alert("请先拆分合并区域再筛选");return}
        let t=records
        guard t.last>0 else{_=alert("第一行为表头，请先录入数据行。");return}
        let labels=(0...max(c,t.right)).map{col($0)+"  "+String(t.value(0,$0).prefix(18))}
        let column=popup(labels,c),old=state.filters.first{$0.column==c}
        let type=popup(RowFilter.names,old?.mode ?? 0),term=entry("关键词、数字或 yyyy-MM-dd")
        term.stringValue=old?.term ?? ""
        let answer=dialog("表头筛选","本次设置将替换该列条件。当前组合方式为"+(state.matchAny ? "任一满足。":"全部满足。"),[stack([label("列"),column]),stack([label("条件"),type]),term],"应用",extra:"清除此列")
        guard answer != 1 else{return}
        let k=column.indexOfSelectedItem
        var fs=state.filters.filter{$0.column != k}
        do{
            if answer==0{fs.append(try RowFilter(k,type.indexOfSelectedItem,term.stringValue))}
            applyFilters(fs)
        }catch{_=alert(error.localizedDescription)}
    }
    func performData(_ action:Int){
        window.makeFirstResponder(grid);commit()
        if action>=20{do{try advancedData(action)}catch{_=alert("操作未完成",error.localizedDescription)};return}
        if action>=15{do{try manageData(action)}catch{_=alert("操作未完成",error.localizedDescription)};return}
        if action==3{showFilter(grid.c);return}
        if action==14{state.flags=[];updateFilter();showStatistics();grid.needsDisplay=true;return}
        if action==4{state.reset();applyFilters([],enabled:false);return}
        if [0,1,2,10,11].contains(action) && (!sheet.geometry.hiddenRows.isEmpty || !sheet.geometry.hiddenCols.isEmpty){_=alert("请先显示隐藏行列，以免移动未显示的数据。");return}
        if !state.hidden.isEmpty && action != 13{_=alert("请先显示全部行，避免修改隐藏数据。");return}
        let t=records,c=grid.c,area=grid.area
        let names=(0...max(t.right,c)).map{col($0)+"  "+String(t.value(0,$0).prefix(20))}
        let selector=popup(names,c)
        do{
            switch action{
            case 0...2,9,10:
                guard t.last>0 else{throw Failure("请在第一行表头下方录入数据。")}
                var order=[Int]()
                if action<=2{
                    var fields=[SortField(c,action==0)]
                    if action==2{
                        let second=popup(["不使用"]+names),third=popup(["不使用"]+names)
                        let columns=[selector,second,third],dirs=(0..<3).map{_ in popup(["升序","降序"])}
                        let rows=(0..<3).map{i in stack([columns[i],dirs[i]])}
                        guard dialog("多条件排序","保留首行表头。按以下顺序移动完整数据行，空白排在最后。",rows,"排序")==0 else{return}
                        fields=[]
                        for i in 0..<3{
                            let k=columns[i].indexOfSelectedItem-(i==0 ? 0:1)
                            if k>=0{fields.append(SortField(k,dirs[i].indexOfSelectedItem==0))}
                        }
                    }else if alert("按 \(col(c)) 列"+(action==0 ? "升序":"降序")+"排列？","第一行作为表头保留。当前工作表其余 \(t.last) 行将整行移动。",["排列","取消"]) != 0{return}
                    order=t.order(fields)
                }else{
                    let scope=popup(["当前列 \(col(c))","所选列 \(col(area.left))–\(col(area.right))","整行内容"])
                    guard dialog("重复记录","首行保留，忽略大小写和首尾空格。空白键不参与去重。",[scope],"检查")==0 else{return}
                    let keys=scope.indexOfSelectedItem==0 ? [c]:scope.indexOfSelectedItem==1 ? Array(grid.cols):Array(0...t.right)
                    let dup=t.duplicates(keys)
                    if dup.isEmpty{_=alert("没有发现重复记录");return}
                    let sample=dup.prefix(12).map{String($0+1)}.joined(separator:"、")
                    state.flags=Set(dup.map{address($0,keys[0])});updateFilter();grid.select(dup[0],keys[0]);grid.needsDisplay=true
                    if action==9{_=alert("发现 \(dup.count) 条重复记录","保留首次出现的记录，后续重复行包括 "+sample);return}
                    guard alert("删除 \(dup.count) 条重复记录？","将整行删除，保留第一条。涉及行号 "+sample,["取消","删除重复行"])==1 else{return}
                    let dropped=Set(dup);order=(1...t.last).filter{!dropped.contains($0)}
                }
                guard !book.referenced(index) else{throw Failure("其他表正在引用本表，请先调整引用再移动整行。")}
                let out=try t.reordered(order);modify{$0=out}
            case 5...7:
                let rule:DataRule
                if action==5{
                    let f=entry("出勤，迟到，请假，缺勤")
                    guard dialog("下拉列表 · "+area.ref,"用英文或中文逗号分隔，允许留空。",[f])==0 else{return}
                    let items=f.stringValue.replacingOccurrences(of:"，",with:",").components(separatedBy:",").map{$0.trimmingCharacters(in:.whitespacesAndNewlines)}
                    guard !items.contains(where:{$0.isEmpty || $0.contains("\"") || $0.hasPrefix("=")}),Set(items).count==items.count,items.joined(separator:",").utf16.count<=253 else{throw Failure("请检查重复项、空选项、引号或列表总长度。")}
                    rule=DataRule(area,options:items)
                }else if action==6{
                    let lo=entry("最小值"),hi=entry("最大值");lo.stringValue="0";hi.stringValue="100"
                    guard dialog("数字范围 · "+area.ref,"包含上下限，允许留空。",[lo,hi])==0 else{return}
                    guard let x=Double(lo.stringValue),let y=Double(hi.stringValue),x.isFinite,y.isFinite,x<=y else{throw Failure("上下限无效")}
                    rule=DataRule(area,low:x,high:y)
                }else{
                    let op=popup(["小于","大于","等于","小于等于","大于等于"]),color=popup(["浅红","杏黄","青玉","浅蓝"]),f=entry("比较值");f.stringValue="60"
                    guard dialog("条件格式 · "+area.ref,"按数字或公式结果动态着色。",[op,f,color])==0 else{return}
                    guard let n=Double(f.stringValue),n.isFinite else{throw Failure("请输入有效数字。")}
                    rule=DataRule(area,low:n,color:["FFDAD6","FFF2BB","D5F2E4","DBEAFE"][color.indexOfSelectedItem],op:["lessThan","greaterThan","equal","lessThanOrEqual","greaterThanOrEqual"][op.indexOfSelectedItem])
                }
                var rules=sheet.rules ?? []
                if rule.color==nil{
                    for (key,v) in sheet.cells{
                        if let (r,x)=pos(key),area.contains(r,x),!rule.accepts(v.raw){throw Failure("\(key) 的现有值不符合要求，未添加规则。")}
                    }
                    guard !rules.contains(where:{$0.color==nil && $0.area.overlaps(area) && $0.area != area}) else{throw Failure("请先清除重叠的数据验证规则。")}
                    rules.removeAll{$0.area==area && $0.color==nil}
                }
                rules.append(rule);modify{$0.rules=rules}
            case 8:
                guard alert("清除与选区相交的全部验证和颜色规则？","相交的规则会整条移除。",["取消","清除"])==1 else{return}
                modify{s in s.rules?.removeAll{$0.area.overlaps(area)};if s.rules?.isEmpty==true{s.rules=nil}}
            case 11:
                let mode=popup(["逗号 ,","中文逗号 ，","制表符 Tab","分号 ;","空格","竖线 |","自定义"]),custom=entry("自定义单个字符")
                guard dialog("文本分列","选择单列，结果向右展开，已有内容不会覆盖。",[mode,custom],"分列")==0 else{return}
                let sep=[",","，","\t",";"," ","|",custom.stringValue][mode.indexOfSelectedItem]
                guard sep.count==1,let ch=sep.first else{throw Failure("请输入一个分隔符")}
                modify{try $0.split(area,by:ch)}
            case 12:
                let lo=entry("可选最小值"),hi=entry("可选最大值")
                let mode=popup(["空白及公式错误","空白、非数字和超出范围的值"])
                guard dialog("检查数据 · "+area.ref,"仅检查选区。第二种模式可设置合理范围，如 0 至 100。",[mode,lo,hi],"检查")==0 else{return}
                guard grid.rows.count*grid.cols.count<=500000 else{throw Failure("请每次检查不超过 50 万格。")}
                let a=Double(lo.stringValue) ?? -Double.infinity,b=Double(hi.stringValue) ?? Double.infinity
                guard a<=b,lo.stringValue.isEmpty || a.isFinite,hi.stringValue.isEmpty || b.isFinite else{throw Failure("检查范围无效")}
                var flags=Set<String>(),blank=0
                for r in grid.rows{for x in grid.cols{
                    let k=address(r,x),v=calc.display(k)
                    if v.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty{blank+=1;flags.insert(k)}
                    else if Functions.errors[v] != nil || (mode.indexOfSelectedItem==1 && !(Double(v).map{$0.isFinite && $0>=a && $0<=b} ?? false)){flags.insert(k)}
                }}
                state.flags=flags;updateFilter();showStatistics();grid.needsDisplay=true
                _=alert("空白 \(blank) 格，异常 \(flags.count-blank) 格",flags.sorted().prefix(15).joined(separator:"、"))
            case 13:
                let measure=popup(names,t.right)
                guard dialog("分类汇总","第一行是表头，按当前可见数据生成独立的汇总快照。",[stack([label("分组列"),selector]),stack([label("统计列"),measure])],"生成工作表")==0 else{return}
                var s=t.summary(group:selector.indexOfSelectedItem,measure:measure.indexOfSelectedItem,hidden:state.hidden)
                var b=book,n=1
                while b.sheets.contains(where:{$0.name==s.name}){n+=1;s.name="分类汇总 \(n)"}
                b.sheets.append(s);change(b,b.sheets.count-1);grid.select(0,0)
            default:break
            }
        }catch{_=alert(error.localizedDescription)}
    }
    func listMenu(_ options:[String],at point:NSPoint){
        let m=NSMenu()
        for value in options{
            let item=NSMenuItem(title:value,action:#selector(chooseList(_:)),keyEquivalent:"")
            item.target=self;m.addItem(item)
        }
        m.popUp(positioning:nil,at:point,in:grid)
    }
    @objc func chooseList(_ item:NSMenuItem){formula.stringValue=item.title;commit()}
}
