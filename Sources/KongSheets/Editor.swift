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
    let state=TableViewState()
    var plotViews=[UUID:PlotView](),selectedPlot:UUID?,hidePlots=false
    let assistant=FormulaAssistant()
    let query=NSSearchField(),replacement=NSTextField()
    weak var findRow:NSStackView?
    var book=Book(),index=0
    var sheet:Sheet{book.sheets[index]}
    var calc=Calculator(Sheet(""))
    let grid=Grid(),formula=NSTextField(),location=label("A1"),status=label(""),tabs=NSPopUpButton()
    let undo=UndoManager()
    var window:NSWindow
    var destination:URL?
    var dirty=false
    var pending:DispatchWorkItem?
    static let recovery=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("KongSheets/draft.json")
    init(_ w:NSWindow,_ b:Book,_ name:String){
        book=b;window=w;super.init()
        w.title=name;undo.levelsOfUndo=40
        grid.owner=self;grid.resizeGrid()
        let scroll=NSScrollView()
        scroll.hasHorizontalScroller=true;scroll.hasVerticalScroller=true;scroll.documentView=grid
        scroll.contentView.postsBoundsChangedNotifications=true
        NotificationCenter.default.addObserver(self,selector:#selector(scrolled),name:NSView.boundsDidChangeNotification,object:scroll.contentView)
        let brand=label("KongSheets",18);brand.textColor=green
        func btn(_ s:String,_ f:@escaping(Editor)->Void)->Button{Button(s){[weak self] in if let e=self{e.window.makeFirstResponder(e.grid);e.commit();f(e)}}}
        let top=stack([brand,dataMenu(),plotMenu(),btn("首页"){_ in app.home()},btn("打开"){_ in app.openFile()},btn("保存"){e in _=e.save()},btn("另存为"){e in _=e.save(true)},btn("打印"){$0.openPrint()},btn("导出 CSV"){$0.export()},btn("撤销"){$0.undo.undo()},btn("重做"){$0.undo.redo()},btn("查找"){$0.toggleFind()},btn("收藏"){e in if let u=e.destination{app.favorite(u)}else{_=alert("请先保存工作簿")}}])
        let bar=tools()
        formula.delegate=self;formula.placeholderString="输入文字、数字或公式，例如 =SUM(B2:B10)"
        formula.font = .monospacedSystemFont(ofSize:14,weight:.regular)
        location.widthAnchor.constraint(equalToConstant:85).isActive=true
        let line=setupBar()
        formula.setContentHuggingPriority(.defaultLow,for:.horizontal)
        tabs.target=self;tabs.action=#selector(changeTab)
        let foot=stack([tabs,btn("＋"){$0.add()},btn("改名"){$0.rename()},btn("删除表"){$0.remove()},status])
        let body=stack([top,bar,filterBar(),searchBar(),line,assistant.hint,scroll,foot],true)
        for v in [line,assistant.hint,scroll]{v.widthAnchor.constraint(equalTo:body.widthAnchor).isActive=true}
        display(body,in:w);refresh();w.makeFirstResponder(grid)
    }
    @objc func scrolled(){grid.needsDisplay=true;grid.positionEditor()}
    func refresh(_ changed:String?=nil){
        if let key=changed{calc.update(book,sheet:index,key:key)}
        else{calc=Calculator(book,index)}
        updateFilter();grid.resizeGrid();grid.needsDisplay=true;info();syncPlots()
        tabs.removeAllItems();tabs.addItems(withTitles:book.sheets.map{$0.name});tabs.selectItem(at:index)
    }
    func info(){
        let g=grid
        location.stringValue=g.key
        formula.stringValue=sheet.cells[g.key]?.raw ?? ""
        showHelp()
        if formula.stringValue.hasPrefix("="),let reason=Functions.errors[calc.display(g.key)]{
            assistant.hint.stringValue=calc.display(g.key)+"   "+reason
        }
        showStatistics()
        let count=(state.hidden.isEmpty ? g.rows.count:g.rows.filter{!state.hidden.contains($0)}.count)*g.cols.count
        if count>50000{status.stringValue="已选 \(count) 格";return}
        var n=0,sum=0.0
        for r in g.rows where !state.hidden.contains(r){for c in g.cols{if let v=Double(calc.display(address(r,c))){n+=1;sum+=v}}}
        status.stringValue="已选 \(count) 格    数值 \(n)    合计 \(number(sum))    平均 \(n==0 ? "—":number(sum/Double(n)))"
    }
    func change(_ b:Book,_ i:Int,_ changed:String?=nil){
        if index==i && !undo.isUndoing && !undo.isRedoing{
            do{
                if let k=changed,let (r,c)=pos(k){
                    if let rule=sheet.validation(r,c),!rule.accepts(b.sheets[i].cells[k]?.raw ?? ""){
                        throw Failure("\(k) 不符合数据验证要求，请重新输入。")
                    }
                }else{try b.sheets[i].validChanges(from:sheet)}
            }catch{info();_=alert("未写入数据",error.localizedDescription);return}
        }
        if index != i{state.reset()}
        state.flags=[]
        let prior=book,old=index
        undo.registerUndo(withTarget:self){$0.change(prior,old,changed)}
        book=b;index=i;refresh(changed);mark()
    }
    func mark(){
        dirty=true;window.isDocumentEdited=true;pending?.cancel()
        let task=DispatchWorkItem{[weak self] in self?.backup()}
        pending=task;DispatchQueue.main.asyncAfter(deadline:.now()+0.7,execute:task)
    }
    func backup(){
        guard dirty else{return}
        do{try FileManager.default.createDirectory(at:Self.recovery.deletingLastPathComponent(),withIntermediateDirectories:true)
            try JSONEncoder().encode(book).write(to:Self.recovery,options:.atomic)
        }catch{status.stringValue="恢复副本保存失败，请立即另存为"}
    }
    func clean(){dirty=false;pending?.cancel();window.isDocumentEdited=false;try? FileManager.default.removeItem(at:Self.recovery)}
    func edit(_ value:String?){grid.begin(value)}
    func controlTextDidChange(_ obj:Notification){
        if (obj.object as? NSTextField) === grid.inline{formula.stringValue=grid.inline.stringValue}
        showHelp(field)
    }
    func control(_ control:NSControl,textView:NSTextView,doCommandBy command:Selector)->Bool{
        if command == #selector(NSResponder.insertTab(_:)),complete(textView){return true}
        if command == #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)),control === formula{
            assistant.height?.constant=82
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
        v.raw=formula.stringValue;var b=book;b.sheets[index].set(grid.key,v);change(b,index,grid.key)
    }
    func apply(_ f:(Cell)->Cell){
        guard grid.rows.count*grid.cols.count<=100000 else{_=alert("请分批操作，每次最多 10 万格");return}
        var b=book
        for r in grid.rows where !state.hidden.contains(r){for c in grid.cols{let k=address(r,c);b.sheets[index].set(k,f(sheet.cells[k] ?? Cell()))}}
        change(b,index)
    }
    func format(_ mask:Int){style{$0.style ^= mask}}
    func clear(){style{$0.raw=""}}
    @discardableResult func copyCells()->Bool{
        guard grid.rows.count*grid.cols.count<=100000 else{return false}
        let cells=grid.rows.filter{!state.hidden.contains($0)}.map{r in grid.cols.map{c in sheet.cells[address(r,c)] ?? Cell()}}
        let text=cells.map{$0.map{$0.raw}.joined(separator:"\t")}.joined(separator:"\n")
        let p=NSPasteboard.general;p.clearContents();p.setString(text,forType:.string)
        return p.setData(try? JSONEncoder().encode(cells),forType:.init("org.kongoffice.cells"))
    }
    func pasteCells(){
        let p=NSPasteboard.general
        guard let text=p.string(forType:.string) else{return}
        let own=p.data(forType:.init("org.kongoffice.cells")).flatMap{try? JSONDecoder().decode([[Cell]].self,from:$0)}
        let cells=own ?? Book.table(text,separator:"\t").map{$0.map{Cell($0)}}
        if !state.hidden.isEmpty && cells.count>1{_=alert("请先清除筛选再粘贴多行数据。");return}
        guard grid.r+cells.count<=100000,cells.allSatisfy({grid.c+$0.count<=256}) else{_=alert("粘贴范围过大");return}
        let target=Span(grid.r,grid.c,grid.r+max(0,cells.count-1),grid.c+max(0,(cells.map{$0.count}.max() ?? 1)-1))
        if sheet.geometry.merges.contains(where:{$0.overlaps(target)}) && (target.bottom != grid.r || target.right != grid.c){_=alert("请先拆分粘贴区域内的合并单元格");return}
        var b=book
        for (r,row) in cells.enumerated(){for (c,v) in row.enumerated(){b.sheets[index].set(address(grid.r+r,grid.c+c),v)}}
        change(b,index)
    }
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
    func remove(){if book.referenced(index){_=alert("其他工作表仍在引用本表，无法删除。");return};if book.sheets.count>1 && alert("删除当前工作表？",sheet.name,["取消","删除"])==1{var b=book;b.sheets.remove(at:index);change(b,0)}}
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
        switch alert("保存对工作簿的修改？",window.title,["保存","取消","不保存"]){case 0:return save();case 2:clean();return true;default:return false}
    }
    func save(_ other:Bool=false)->Bool{
        commit()
        var u=destination
        if other || u==nil {
            let panel=NSSavePanel();panel.nameFieldStringValue=window.title+" 副本.xlsx"
            guard panel.runModal() == .OK,let path=panel.url,path.pathExtension.lowercased()=="xlsx",path != app.source else{return false}
            u=path
        }
        guard let path=u else{return false}
        do{try book.write(path);destination=path;window.title=path.deletingPathExtension().lastPathComponent;clean();app.recent(path);return true}
        catch{_=alert("保存失败",error.localizedDescription);return false}
    }
    func export(){
        let p=NSSavePanel();p.nameFieldStringValue=sheet.name+".csv";p.message="仅导出当前工作表的值，公式和格式不会保留。"
        guard p.runModal() == .OK,let u=p.url,u.pathExtension.lowercased()=="csv",u != app.source else{return}
        do{try book.csv(index).write(to:u,atomically:true,encoding:.utf8)}catch{_=alert(error.localizedDescription)}
    }
}
