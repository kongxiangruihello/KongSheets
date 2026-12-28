import AppKit
import Core

final class Choices:NSPopUpButton {
    var handle:(Int)->Void={_ in}
    init(_ title:String,_ items:[String],_ f:@escaping(Int)->Void){
        super.init(frame:.zero,pullsDown:true)
        addItem(withTitle:title);addItems(withTitles:items);handle=f
        target=self;action=#selector(pick)
        font = .systemFont(ofSize:12)
    }
    required init?(coder:NSCoder){fatalError()}
    @objc private func pick(){let i=self.indexOfSelectedItem;if i>0{handle(i-1)}}
}

extension Editor {
    func modify(_ action:(inout Sheet)throws->Void){
        var b=book
        do{try action(&b.sheets[index]);change(b,index)}catch{_=alert(error.localizedDescription)}
    }
    func style(_ action:(inout Cell)->Void){
        apply{cell in var v=cell;action(&v);return v}
    }
    func tools()->NSStackView{
        func menu(_ name:String,_ items:[String],_ f:@escaping(Editor,Int)->Void)->Choices{
            Choices(name,items){[weak self] i in
                guard let e=self else{return}
                e.window.makeFirstResponder(e.grid);e.commit()
                if (!e.state.hidden.isEmpty || !e.sheet.geometry.hiddenRows.isEmpty || !e.sheet.geometry.hiddenCols.isEmpty) && ["合并","填充","行列"].contains(name){_=alert("请先清除筛选并显示隐藏行列再调整选区。");return}
                f(e,i)
            }
        }
        let fonts=["系统默认","苹方","宋体","黑体","楷体","Helvetica","Times New Roman","Menlo"]
        let names:[String?]=[nil,"PingFangSC-Regular","STSong","STHeitiSC-Light","STKaiti","Helvetica","TimesNewRomanPSMT","Menlo-Regular"]
        let sizes=[9,10,11,12,13,14,16,18,20,24,28,32,36]
        let ink:[String?]=[nil,"101918","216B52","1C5490","AB382C","81439B","FFFFFF"]
        let fill:[String?]=[nil,"D5F2E4","DBEAFE","FFF2BB","FFDAD6","EEE4FF","216B52"]
        let fontMenu=menu("字体",fonts){e,i in e.style{$0.face=names[i]}}
        let sizeMenu=menu("字号",sizes.map{String($0)}){e,i in e.style{$0.size=sizes[i]==12 ? nil:sizes[i]}}
        let colorMenu=menu("字色",["自动","墨黑","松绿","靛蓝","朱红","紫色","白色"]){e,i in e.style{$0.ink=ink[i]}}
        let fillMenu=menu("底色",["无","青玉","浅蓝","杏黄","浅红","淡紫","松绿"]){e,i in
            e.style{v in v.style &= 3;v.fill=fill[i];if i==1{v.style |= 4;v.fill=nil}}
        }
        let formatMenu=menu("格式",["常规","数字  0.00","百分比  0.00%","日期  yyyy-mm-dd","全部边框","清除边框","清除格式","左对齐","居中","右对齐","自动换行开关","下划线","删除线","顶端对齐","垂直居中","底端对齐","设置单元格格式…","连续格式刷"]){e,i in
            if i==16{e.formatPanel();return}
            if i==17{e.paintStyle(true);return}
            e.style{v in
                switch i{
                case 0...3:let ids:[Int?]=[nil,2,10,14];v.kind=ids[i];v.formatCode=nil
                case 4:v.border=true;v.edges=nil
                case 5:v.border=nil;v.edges=nil
                case 7...9:v.alignment=["left","center","right"][i-7]
                case 10:v.wrap=v.wrap==true ? nil:true
                case 11:v.underline=v.underline==nil ? "single":nil
                case 12:v.strike=v.strike==true ? nil:true
                case 13...15:v.vertical=["top","center","bottom"][i-13]
                default:v=v.styled(like:Cell())
                }
            }
        }
        let merge=menu("合并",["合并所选区域","拆分所选区域","合并后居中","逐行合并并居中","逐列合并并居中"]){e,i in
            let area=e.grid.area
            e.modify{s in
                if i==1{s.geometry.merges.removeAll{$0.overlaps(area)};return}
                try s.mergeAligned(area,mode:i)
            }
            e.grid.select(area.top,area.left)
        }
        let fillTool=menu("填充",["向下填充","向右填充","向下生成等差序列","向右生成等差序列","沿邻列向下续填"]){e,i in
            if i==4{e.fillToNeighbor();return}
            e.modify{try $0.fill(e.grid.area,across:i%2==1,series:i>=2)}
        }
        let freeze=menu("冻结",["冻结首行","冻结首列","冻结首行与首列","取消冻结"]){e,i in
            e.modify{s in s.geometry.fixedRows=(i==0 || i==2) ? 1:0;s.geometry.fixedCols=(i==1 || i==2) ? 1:0}
        }
        let structure=menu("行列",["上方插入行","删除当前行","左侧插入列","删除当前列","恢复当前行高","恢复当前列宽","自动调整所选行高","自动调整所选列宽","同时调整行高与列宽","在上方插入等量行","在下方插入等量行","删除所选整行…","在左侧插入等量列","在右侧插入等量列","删除所选整列…"]){e,i in
            if i>=9{e.shiftSelection(rows:i<12,delete:i%3==2,after:i%3==1);return}
            if i==8{e.fitBoth();return}
            if i>=6{e.fit(i==6,i==6 ? e.grid.rows:e.grid.cols)}
            else if i<4{e.shift(i<2,i%2==0 ? 1:-1)}
            else{e.modify{s in if i==4{s.geometry.heights[e.grid.r]=nil}else{s.geometry.widths[e.grid.c]=nil}}}
        }
        let quick=menu("套用格式",QuickFormat.allCases.map{$0.rawValue}){e,i in e.quickStyle(QuickFormat.allCases[i])}
        let bar=stack([Button("单元格"){[weak self] in self?.formatPanel()},fontMenu,sizeMenu,Button("B"){[weak self] in self?.format(1)},Button("I"){[weak self] in self?.format(2)},colorMenu,fillMenu,formatMenu,quick,merge,fillTool,freeze,structure])
        for case let b as Button in bar.arrangedSubviews where b.title=="B" || b.title=="I"{
            b.toolTip=b.title=="B" ? "粗体 ⌘B":"斜体 ⌘I"
            b.font=b.title=="B" ? .boldSystemFont(ofSize:13):NSFontManager.shared.convert(.systemFont(ofSize:13),toHaveTrait:.italicFontMask)
        }
        bar.spacing=4;return bar
    }
    func searchBar()->NSStackView{
        query.placeholderString="查找内容";replacement.placeholderString="替换为"
        for f in [query,replacement]{f.widthAnchor.constraint(equalToConstant:190).isActive=true}
        query.target=self;query.action=#selector(nextMatch)
        query.sendsWholeSearchString=true
        findScope.addItems(withTitles:["当前工作表","整个工作簿"])
        findScope.toolTip="整个工作簿包括临时筛选隐藏的行，跳转到这些行会清除筛选。"
        findField.addItems(withTitles:["原始内容","非公式内容","仅公式","计算结果","批注"])
        findField.target=self;findField.action=#selector(searchFieldChanged)
        let filters=stack([findScope,findField,matchCase,exactMatch,Button("完成"){[weak self] in self?.toggleFind(false)}])
        let actions=stack([query,Button("上一处"){[weak self] in self?.find(-1)},Button("下一处"){[weak self] in self?.find(1)},Button("全部结果…"){[weak self] in self?.showMatches()},replacement,Button("替换"){[weak self] in self?.replace(false)},Button("全部替换…"){[weak self] in self?.replace(true)}])
        let bar=stack([filters,actions],true)
        bar.isHidden=true;findRow=bar;return bar
    }
    @objc func searchFieldChanged(){
        let editable=findField.indexOfSelectedItem != WorkbookSearch.Field.values.rawValue
        replacement.isEnabled=editable
        if let row=findRow?.arrangedSubviews.last as? NSStackView {
            for button in row.arrangedSubviews.suffix(2){(button as? NSButton)?.isEnabled=editable}
        }
        replacement.placeholderString=editable ? "替换为":"计算结果只读"
    }
    func toggleFind(_ show:Bool=true){
        window.makeFirstResponder(grid);commit();findRow?.isHidden = !show
        if show{query.selectText(nil)}else{lastSearch=nil}
    }
    @objc func nextMatch(){find(1)}
    var searchRequest:WorkbookSearch {
        WorkbookSearch(query.stringValue,field:WorkbookSearch.Field(rawValue:findField.indexOfSelectedItem) ?? .original,exact:exactMatch.state == .on,caseSensitive:matchCase.state == .on)
    }
    func hits()->[SearchMatch]{
        let request=searchRequest,scope:Int?=findScope.indexOfSelectedItem==1 ? nil:index
        let hidden:Set<Int>=scope==nil ? []:state.hidden
        if let cached=lastSearch,cached.0==request,cached.1==scope,cached.2==hidden{return cached.3}
        let snapshot=book
        let list=(try? workbookTask("正在查找…"){request.matches(in:snapshot,sheet:scope,excluding:hidden)}) ?? []
        lastSearch=(request,scope,hidden,list)
        if list.isEmpty{status.stringValue=request.query.isEmpty ? "请输入查找内容":"未找到匹配内容"}
        return list
    }
    func locate(_ list:[SearchMatch],_ i:Int){
        let hit=list[i]
        if let (r,c)=pos(hit.key){
            if hit.sheet != index || state.hidden.contains(r){state.reset();index=hit.sheet;refresh()}
            grid.select(r,c);status.stringValue="第 \(i+1) 处，共 \(list.count) 处 · \(sheet.name) · \(hit.key)"
        }
    }
    func showMatches(){
        let list=hits()
        guard !list.isEmpty,let i=SearchResults(list,book,searchRequest,nil).run() else{return}
        locate(list,i)
    }
    func find(_ d:Int){
        let list=hits(),n=list.count
        guard n>0 else{return}
        let i=list.firstIndex{$0.sheet==index && $0.key==grid.key}.map{($0+n+d)%n} ?? (d==1 ? 0:n-1)
        locate(list,i)
    }
    func replace(_ all:Bool){
        let request=searchRequest,to=replacement.stringValue
        guard request.field != .values else{return}
        let list=hits()
        guard !list.isEmpty else{return}
        let selection:[SearchMatch]
        if all {
            guard SearchResults(list,book,request,to).run() != nil else{return}
            selection=list
        }else{
            guard let hit=list.first(where:{$0.sheet==index && $0.key==grid.key}) else{find(1);return}
            selection=[hit]
        }
        do{
            let original=book
            let next=try workbookTask("正在检查替换内容…"){try request.applying(selection,to:original,with:to)}
            change(next,index)
            if !all{find(1)}else{status.stringValue="已处理 \(selection.count) 个单元格"}
        }catch{_=alert("替换已取消",error.localizedDescription)}
    }
}
