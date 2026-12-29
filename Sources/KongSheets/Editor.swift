import AppKit
import Core

func alert(_ title:String,_ detail:String="",_ choices:[String]=["好"])->Int {
    let a=NSAlert();a.messageText=title;a.informativeText=detail
    for s in choices{a.addButton(withTitle:s)}
    return a.runModal().rawValue-1000
}
final class Button:NSButton {
    var actionBlock:()->Void={}
    init(_ label:String,_ block:@escaping ()->Void){
        super.init(frame:.zero);title=label;bezelStyle = .rounded;actionBlock=block;target=self;action=#selector(runBlock)
    }
    required init?(coder:NSCoder){fatalError()}
    @objc func runBlock(){actionBlock()}
}
func label(_ text:String,_ size:CGFloat=13)->NSTextField{
    let t=NSTextField(labelWithString:text);t.font = .systemFont(ofSize:size,weight:.medium);return t
}
func stack(_ views:[NSView],_ vertical:Bool=false)->NSStackView{
    let s=NSStackView(views:views);s.orientation=vertical ? .vertical:.horizontal;s.spacing=8;s.alignment=vertical ? .leading:.centerY;return s
}
func display(_ view:NSView,in window:NSWindow){
    let base=NSView();window.contentView=base
    view.translatesAutoresizingMaskIntoConstraints=false;base.addSubview(view)
    NSLayoutConstraint.activate([view.leadingAnchor.constraint(equalTo:base.leadingAnchor,constant:14),view.trailingAnchor.constraint(equalTo:base.trailingAnchor,constant:-14),view.topAnchor.constraint(equalTo:base.topAnchor,constant:12),view.bottomAnchor.constraint(equalTo:base.bottomAnchor,constant:-12)])
}
final class Editor:NSObject,NSTextFieldDelegate {
    var pictureViews=[PictureView]()
    var brush:Cell?
    var repeatBrush=false,pageMode=false
    weak var brushButton:Button?
    let findScope=NSPopUpButton(),findField=NSPopUpButton()
    let exactMatch=NSButton(checkboxWithTitle:"整格匹配",target:nil,action:nil)
    let matchCase=NSButton(checkboxWithTitle:"区分大小写",target:nil,action:nil)
    var lastSearch:(WorkbookSearch,Int?,Set<Int>,[SearchMatch])?
    let state=TableViewState()
    var plotViews=[UUID:PlotView](),selectedPlot:UUID?,hidePlots=false
    let assistant=FormulaAssistant()
    let query=NSSearchField(),replacement=NSTextField()
    weak var findRow:NSStackView?
    var book=Book(){didSet{lastSearch=nil}}
    var index=0
    var sheet:Sheet{book.sheets[index]}
    var calc=Calculator(Sheet(""))
    let grid=Grid(),formula=NSTextField(),location=label("A1"),status=label(""),tabs=SheetPicker(frame:.zero,pullsDown:false)
    let undo=UndoManager()
    var window:NSWindow
    var destination:URL?
    var dirty=false
    var pending:DispatchWorkItem?
    var title="",original:URL?
    var page:NSView!
    var legacyDraft:URL?
    var draftURL=Storage.drafts
    let documentTabs=NSStackView()
    var toolRows=[NSStackView](),toolItems=[[NSView]]()
    var focusViews=[NSView]()
    var viewport:NSScrollView!
    init(_ w:NSWindow,_ b:Book,_ name:String){
        book=b;window=w;index=b.sheets.firstIndex{$0.visibility==nil} ?? 0;super.init()
        title=name
        let safe=String(name.prefix(42)).replacingOccurrences(of:"/",with:"-")
        draftURL=Storage.drafts.appendingPathComponent(UUID().uuidString+"-"+safe+".json")
        w.title=name;undo.levelsOfUndo=40
        grid.owner=self
        let scroll=NSScrollView()
        viewport=scroll;scroll.allowsMagnification=true;scroll.minMagnification=0.5;scroll.maxMagnification=2.5
        scroll.hasHorizontalScroller=true;scroll.hasVerticalScroller=true;scroll.documentView=grid
        scroll.contentView.postsBoundsChangedNotifications=true
        NotificationCenter.default.addObserver(self,selector:#selector(scrolled),name:NSView.boundsDidChangeNotification,object:scroll.contentView)
        let brand=label("KongSheets",18);brand.textColor=green;brand.font=NSFont(name:"Georgia-Bold",size:17)
        func btn(_ s:String,_ f:@escaping(Editor)->Void)->Button{Button(s){[weak self] in if let e=self{e.window.makeFirstResponder(e.grid);e.commit();f(e)}}}
        let files=Choices("文件",["打开…","另存为…","导出 CSV…","收藏当前文件","导出 TSV…"]){[weak self] i in
            guard let e=self else{return}
            e.window.makeFirstResponder(e.grid);e.commit()
            switch i{case 0:app.openFile();case 1:_=e.save(true);case 2:e.export();case 4:e.export("tsv")
            default:if let u=e.destination{app.favorite(u)}else{_=alert("请先保存工作簿")}}
        }
        let paste=Choices("粘贴",["全部","仅数值","仅公式","仅格式","粘贴数值预览…","转置粘贴数值…"]){[weak self] i in
            guard let e=self else{return};e.window.makeFirstResponder(e.grid);e.commit();e.pasteCells(i)
        }
        let paint=btn("格式刷"){$0.paintStyle(NSApp.currentEvent?.modifierFlags.contains(.option)==true)};brushButton=paint
        let top=stack([brand,btn("首页"){_ in app.home()},files,btn("保存"){e in _=e.save()},btn("打印"){$0.openPrint()},btn("撤销"){$0.undo.undo()},btn("重做"){$0.undo.redo()},paste,paint,btn("批注"){$0.note()},btn("查找"){$0.toggleFind()},dataMenu(),analysisMenu(),plotMenu()])
        top.spacing=5
        for v in top.arrangedSubviews{if let b=v as? Button{b.font = .systemFont(ofSize:12)}}
        let icons=["首页":"house","保存":"square.and.arrow.down","打印":"printer","撤销":"arrow.uturn.backward","重做":"arrow.uturn.forward","查找":"magnifyingglass","批注":"note.text","格式刷":"paintbrush"]
        for case let b as Button in top.arrangedSubviews{
            if let symbol=icons[b.title],let image=NSImage(systemSymbolName:symbol,accessibilityDescription:b.title){
                b.image=image;b.toolTip=b.title
                b.imagePosition=["首页","打印","撤销","重做","查找"].contains(b.title) ? .imageOnly:.imageLeading
                b.contentTintColor=green
            }
        }
        paint.toolTip="格式刷 · 按住 ⌥ 点击可连续使用，Esc 退出"
        let bar=tools();bar.addArrangedSubview(layoutMenu())
        for row in [top,bar]{
            row.wantsLayer=true;row.layer?.cornerRadius=8
            row.layer?.backgroundColor=green.withAlphaComponent(0.055).cgColor
            row.edgeInsets=NSEdgeInsets(top:5,left:8,bottom:5,right:8)
            row.distribution = .equalSpacing
        }
        formula.delegate=self;formula.placeholderString="输入文字、数字或公式，例如 =SUM(B2:B10)"
        formula.font = .monospacedSystemFont(ofSize:14,weight:.regular)
        location.widthAnchor.constraint(equalToConstant:85).isActive=true
        let line=setupBar()
        formula.setContentHuggingPriority(.defaultLow,for:.horizontal)
        tabs.editor=self;tabs.target=self;tabs.action=#selector(changeTab)
        let manage=Choices("工作表",["复制当前工作表","向前移动","向后移动","重命名","删除工作表","清除标签颜色","松绿","靛蓝","朱红","紫藤","秋金"]){[weak self] in self?.sheetCommand($0)}
        tabs.widthAnchor.constraint(lessThanOrEqualToConstant:210).isActive=true
        status.font = .monospacedDigitSystemFont(ofSize:12,weight:.medium);status.textColor = .secondaryLabelColor
        let foot=stack([tabs,btn("＋"){$0.add()},manage,status])
        documentTabs.spacing=4
        toolRows=[top,bar];toolItems=toolRows.map{$0.arrangedSubviews}
        focusViews=[documentTabs,top,bar,assistant.hint]
        let body=stack([documentTabs,top,bar,filterBar(),searchBar(),line,assistant.hint,scroll,foot],true)
        for v in [top,bar,line,assistant.hint,scroll]{v.widthAnchor.constraint(equalTo:body.widthAnchor).isActive=true}
        display(body,in:w);page=w.contentView;refresh();w.makeFirstResponder(grid)
    }
    @objc func scrolled(){grid.needsDisplay=true;grid.positionEditor()}
    func refresh(_ changed:String?=nil,batch:[String]?=nil){
        if let key=changed{calc.update(book,sheet:index,key:key)}
        else if let batch{calc.update(book,sheet:index,keys:batch)}
        else{calc=Calculator(book,index)}
        updateFilter();grid.resizeGrid(changed);grid.needsDisplay=true
        if sheet.geometry.hiddenRows.contains(grid.r) || sheet.geometry.hiddenCols.contains(grid.c){grid.select(grid.r,grid.c)}
        if pageMode{updatePages()}
        info();syncPlots();syncPictures()
        if changed != nil{return}
        tabs.removeAllItems();tabs.addItems(withTitles:book.sheets.map{$0.name});tabs.selectItem(at:index)
        for (i,s) in book.sheets.enumerated(){
            tabs.item(at:i)?.isHidden=s.visibility != nil
            if let color=tint(s.tabColor){
                let dot=NSImage(size:NSSize(width:14,height:14),flipped:false){_ in color.setFill();NSBezierPath(ovalIn:NSRect(x:2,y:2,width:10,height:10)).fill();return true}
                tabs.item(at:i)?.image=dot
            }
        }
    }
    func info(){
        let g=grid
        indicateFormat();location.stringValue=(sheet.locked(g.key) ? "🔒 ":"")+g.key
        formula.stringValue=sheet.cells[g.key]?.raw ?? ""
        showHelp()
        if formula.stringValue.hasPrefix("="),let reason=Functions.errors[calc.display(g.key)]{
            assistant.hint.stringValue=calc.display(g.key)+"   "+reason
        }
        showStatistics()
        if !g.extra.isEmpty{status.stringValue="已选 "+String(g.blocks.count)+" 个区域 · ⌘C 按选择顺序复制";return}
        let hidden=state.hidden.union(sheet.geometry.hiddenRows),hiddenCols=sheet.geometry.hiddenCols
        let count=(g.rows.count-hidden.filter{g.rows.contains($0)}.count)*(g.cols.count-hiddenCols.filter{g.cols.contains($0)}.count)
        if count>50000{status.stringValue="已选 \(count) 格";return}
        var n=0,sum=0.0
        for r in g.rows where !hidden.contains(r){for c in g.cols where !hiddenCols.contains(c){if let v=Double(calc.display(address(r,c))){n+=1;sum+=v}}}
        status.stringValue="已选 \(count) 格    数值 \(n)    合计 \(number(sum))    平均 \(n==0 ? "—":number(sum/Double(n)))"
    }
    func change(_ b:Book,_ i:Int,_ changed:String?=nil,protectionToggle:Bool=false,batch:[String]?=nil){
        if !protectionToggle && !undo.isUndoing && !undo.isRedoing{
            do{try book.checkProtection(b,key:changed)}
            catch{refresh();_=alert("工作表已保护",error.localizedDescription);return}
        }
        if index==i && book.sheets.count==b.sheets.count && !undo.isUndoing && !undo.isRedoing{
            do{
                if let k=changed,let (r,c)=pos(k){
                    if let rule=sheet.validation(r,c),!rule.accepts(b.sheets[i].cells[k]?.raw ?? ""){
                        throw Failure("\(k) 不符合数据验证要求，请重新输入。")
                    }
                }else{try b.sheets[i].validChanges(from:sheet)}
            }catch{info();_=alert("未写入数据",error.localizedDescription);return}
        }
        if index != i{state.reset();grid.extra=[]}
        state.flags=[]
        let prior=book,old=index
        undo.registerUndo(withTarget:self){$0.change(prior,old,changed,batch:batch)}
        book=b;index=b.sheets[i].visibility==nil ? i:(b.sheets.firstIndex{$0.visibility==nil} ?? 0);refresh(changed,batch:batch);mark()
    }
    func mark(){
        let wasDirty=dirty
        dirty=true;window.isDocumentEdited=true;pending?.cancel()
        if !wasDirty{app.refreshTabs()}
        let task=DispatchWorkItem{[weak self] in self?.backup()}
        pending=task;DispatchQueue.main.asyncAfter(deadline:.now()+0.7,execute:task)
    }
    func edit(_ value:String?){grid.begin(value)}
    func controlTextDidChange(_ obj:Notification){
        if (obj.object as? NSTextField) === grid.inline{formula.stringValue=grid.inline.stringValue;grid.positionEditor()}
        showHelp(field)
    }
    func control(_ control:NSControl,textView:NSTextView,doCommandBy command:Selector)->Bool{
        if command == #selector(NSResponder.insertTab(_:)),complete(textView){return true}
        if command == #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)) || command == #selector(NSResponder.insertLineBreak(_:)){
            if control === formula{assistant.height?.constant=82}
            textView.insertText("\n",replacementRange:textView.selectedRange());return true
        }
        if command == #selector(NSResponder.cancelOperation(_:)){
            let original=sheet.cells[grid.key]?.raw ?? ""
            formula.stringValue=original;grid.inline.stringValue=original
            window.makeFirstResponder(grid);return true
        }
        return false
    }
    func controlTextDidEndEditing(_ obj:Notification){
        if (obj.object as? NSTextField) === grid.inline{
            let value=grid.inline.stringValue;grid.inline.delegate=nil;grid.inline.removeFromSuperview();formula.stringValue=value
        }
        assistant.picking=nil;commit();info()
        let move=obj.userInfo?["NSTextMovement"] as? Int
        if move==NSTextMovement.return.rawValue || move==NSTextMovement.tab.rawValue{
            window.makeFirstResponder(grid)
            let m=grid.span(grid.r,grid.c)
            if move==NSTextMovement.tab.rawValue{grid.select(grid.r,m.right+1)}else{grid.select(m.bottom+1,grid.c)}
        }
    }
    func commit(){
        var v=sheet.cells[grid.key] ?? Cell()
        guard v.raw != formula.stringValue else{return}
        v.raw=formula.stringValue;if v.raw.rangeOfCharacter(from:.newlines) != nil{v.wrap=true};var b=book;b.sheets[index].set(grid.key,v);change(b,index,grid.key)
    }
    func apply(_ f:(Cell)->Cell){
        guard grid.blocks.reduce(0,{$0+($1.right-$1.left+1)*($1.bottom-$1.top+1)})<=100000 else{_=alert("请分批操作，每次最多 10 万格");return}
        var b=book
        for a in grid.blocks{
            for r in a.top...a.bottom where !state.hidden.contains(r) && !sheet.geometry.hiddenRows.contains(r){
                for c in a.left...a.right where !sheet.geometry.hiddenCols.contains(c){
                    let k=address(r,c);b.sheets[index].set(k,f(sheet.cells[k] ?? Cell()))
                }
            }
        }
        change(b,index)
    }
    func format(_ mask:Int){style{$0.style ^= mask}}
    func clear(){style{$0.raw=""}}
    func shift(_ rows:Bool,_ d:Int){
        if !state.hidden.isEmpty{_=alert("请先清除筛选再调整行列。");return}
        if book.referenced(index){_=alert("其他工作表引用了本表，请先调整跨表引用再插删行列。");return}
        do{var b=book;try b.sheets[index].shift(rows:rows,at:rows ? grid.r:grid.c,delta:d);change(b,index)}
        catch{_=alert(error.localizedDescription)}
    }
    @objc func changeTab(){let n=tabs.indexOfSelectedItem;commit();state.reset();index=n;refresh();grid.select(0,0)}
    func add(){
        var b=book,n=b.sheets.count+1
        while b.sheets.contains(where:{$0.name=="工作表\(n)"}){n+=1}
        b.sheets.append(Sheet("工作表\(n)"));change(b,b.sheets.count-1);grid.select(0,0)
    }
    func remove(){
        if book.sheets.contains(where:{$0.charts?.contains(where:{$0.statisticalLink?.sheetName==sheet.name})==true}){
            _=alert("有统计图关联到本表，请先在图表菜单中解除关联。");return
        }
        if book.referenced(index){_=alert("其他工作表仍在引用本表，无法删除。");return};if book.sheets.filter({$0.visibility==nil}).count>1 && alert("删除当前工作表？",sheet.name,["取消","删除"])==1{var b=book;b.sheets.remove(at:index);change(b,0)}}
    func rename(){
        let a=NSAlert(),f=NSTextField(frame:NSRect(x:0,y:0,width:240,height:24))
        f.stringValue=sheet.name;a.accessoryView=f;a.messageText="工作表名称";a.addButton(withTitle:"确定");a.addButton(withTitle:"取消")
        guard a.runModal() == .alertFirstButtonReturn else{return}
        let s=f.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !s.isEmpty,s.utf16.count<=31,!s.contains(where:{"[]:/\\?*".contains($0)}),!book.sheets.contains(where:{$0.name.lowercased()==s.lowercased()}) else{_=alert("名称无效或重复");return}
        var b=book;b.rename(index,to:s);change(b,index)
    }
    func leave()->Bool{
        commit();guard dirty else{return true}
        switch alert("保存对工作簿的修改？",title,["保存","取消","不保存"]){case 0:return save();case 2:clean();return true;default:return false}
    }
    func save(_ other:Bool=false)->Bool{
        commit()
        if book.compatibility?.isEmpty==false && alert("保存前检查",compatibilityText,["取消","继续保存副本"]) != 1{return false}
        var u=destination
        if other || u==nil {
            let panel=NSSavePanel();panel.nameFieldStringValue=window.title+" 副本.xlsx"
            guard panel.runModal() == .OK,let path=panel.url,path.pathExtension.lowercased()=="xlsx" else{return false}
            u=path
        }
        guard let path=u else{return false}
        guard !app.owns(path,except:self) else{_=alert("文件正在其他标签页中使用，请另存为新文件。");return false}
        let snapshot=book
        do{try workbookTask("正在保存并回读校验…"){try Storage.write(snapshot,to:path)};destination=path;title=path.deletingPathExtension().lastPathComponent;window.title=title;clean();app.recent(path);return true}
        catch{_=alert("保存失败",error.localizedDescription);return false}
    }
    func export(_ ext:String="csv"){
        let p=NSSavePanel();p.nameFieldStringValue=sheet.name+"."+ext;p.message="仅导出当前工作表的值，公式和格式不会保留。"
        guard p.runModal() == .OK,let u=p.url,u.pathExtension.lowercased()==ext,!app.owns(u) else{return}
        do{try book.csv(index,separator:ext=="tsv" ? "\t" : ",").write(to:u,atomically:true,encoding:.utf8)}catch{_=alert(error.localizedDescription)}
    }
}
