import AppKit
import Core

final class ActionItem:NSMenuItem{
    let callback:()->Void
    init(_ name:String,_ callback:@escaping()->Void){
        self.callback=callback;super.init(title:name,action:#selector(run),keyEquivalent:"");target=self
    }
    required init(coder:NSCoder){fatalError()}
    @objc func run(){callback()}
}
extension App{
    @objc func customTools(_ sender:Any?){editor?.customize()}
    @objc func zoomReset(_ sender:Any?){editor?.viewport.magnification=1}
    @objc func zoomIn(_ sender:Any?){editor?.zoom(0.1)}
    @objc func zoomOut(_ sender:Any?){editor?.zoom(-0.1)}
}
extension Editor{
    func zoom(_ delta:CGFloat){viewport.magnification=max(0.5,min(2.5,viewport.magnification+delta))}
    func setFocusMode(_ on:Bool){
        for v in focusViews{v.isHidden=on}
        if on{window.makeFirstResponder(grid);status.stringValue="沉浸编辑  ·  ⇧⌘F 退出"}
        else{arrangeTools();info()}
    }
    private func toolName(_ v:NSView)->String{
        if let p=v as? Choices{return p.item(at:0)?.title ?? ""}
        return (v as? Button)?.title ?? ""
    }
    func orderedTools(_ i:Int)->[NSView]{
        let order=defaults.stringArray(forKey:"toolOrder"+String(i)) ?? []
        func rank(_ v:NSView)->Int{
            let name=toolName(v)
            return name.isEmpty ? -1:(order.firstIndex(of:name) ?? order.count)
        }
        return toolItems[i].sorted{rank($0)<rank($1)}
    }
    func customize(){
        let hidden=Set(defaults.stringArray(forKey:"overflowTools") ?? [])
        let names=toolItems.flatMap{$0}.map(toolName).filter{!$0.isEmpty}
        let checks=names.map{name -> NSButton in
            let b=NSButton(checkboxWithTitle:name,target:nil,action:nil);b.state=hidden.contains(name) ? .off:.on;return b
        }
        var views=[NSView]()
        for i in stride(from:0,to:checks.count,by:4){
            let row=Array(checks[i..<min(checks.count,i+4)])
            for b in row{b.widthAnchor.constraint(equalToConstant:90).isActive=true}
            views.append(stack(row))
        }
        let orders=toolItems.indices.map{popup(orderedTools($0).map(toolName).filter{!$0.isEmpty})}
        for (i,list) in orders.enumerated(){
            func move(_ step:Int){
                var names=list.itemTitles
                let n=list.indexOfSelectedItem
                guard names.indices.contains(n),names.indices.contains(n+step) else{return}
                names.swapAt(n,n+step);list.removeAllItems();list.addItems(withTitles:names);list.selectItem(at:n+step)
            }
            views.append(stack([label(i==0 ? "第一排":"第二排"),list,Button("向左"){move(-1)},Button("向右"){move(1)}]))
        }
        let response=dialog("自定义双排工具栏","取消勾选可收进「更多」。在下方选中工具后调整位置，展开列表可查看顺序。",views,"保存",extra:"恢复默认")
        guard response==0 || response==2 else{return}
        for (i,list) in orders.enumerated(){defaults.set(response==2 ? []:list.itemTitles,forKey:"toolOrder"+String(i))}
        defaults.set(response==2 ? []:checks.filter{$0.state == .off}.map{$0.title},forKey:"overflowTools")
        arrangeTools()
    }
    func arrangeTools(){
        let hidden=Set(defaults.stringArray(forKey:"overflowTools") ?? [])
        let symbols=["套用格式":"paintpalette.fill","字体":"textformat","字号":"textformat.size","字色":"textformat.alt","底色":"paintpalette","格式":"slider.horizontal.3","行列":"tablecells","首页":"house","保存":"square.and.arrow.down","打印":"printer","批注":"text.bubble","查找":"magnifyingglass","格式刷":"paintbrush","数据":"tablecells","分析":"chart.xyaxis.line","图表":"chart.bar","排版":"textformat","文件":"folder","粘贴":"doc.on.clipboard","冻结":"snowflake","填充":"arrow.down.square","合并":"rectangle.split.3x1"]
        for (i,row) in toolRows.enumerated(){
            let menu=NSMenu()
            var room=window.contentLayoutRect.width-132,shown=[NSView]()
            for v in orderedTools(i){
                let name=toolName(v)
                if let p=v as? Choices,let symbol=symbols[name]{
                    p.item(at:0)?.image=NSImage(systemSymbolName:symbol,accessibilityDescription:name)
                    if ["分析","图表","数据"].contains(name){p.contentTintColor = .systemBlue}
                    else if ["字色","底色","格式"].contains(name){p.contentTintColor = .systemOrange}
                    else{p.contentTintColor=green}
                }
                if let b=v as? Button{
                    if b.title=="单元格"{
                        b.image=NSImage(systemSymbolName:"square.grid.2x2",accessibilityDescription:"单元格格式")
                        b.toolTip="设置单元格格式 ⌘1";b.imagePosition = .imageLeading;b.contentTintColor=green
                    }
                    if ["批注","格式刷"].contains(name){b.contentTintColor = .systemOrange}
                    if ["打印","查找"].contains(name){b.contentTintColor = .systemBlue}
                }
                let width=max(v.intrinsicContentSize.width,24)+row.spacing+3
                if name.isEmpty || (!hidden.contains(name) && room>=width){shown.append(v);room-=width;continue}
                if let p=v as? Choices{
                    let m=NSMenu(title:name)
                    for (j,k) in p.itemTitles.dropFirst().enumerated(){m.addItem(ActionItem(k){[weak p] in p?.handle(j)})}
                    let item=NSMenuItem(title:name,action:nil,keyEquivalent:"");item.submenu=m;menu.addItem(item)
                }else if let b=v as? Button{menu.addItem(ActionItem(name){[weak b] in b?.actionBlock()})}
            }
            for v in row.arrangedSubviews{row.removeArrangedSubview(v);v.removeFromSuperview()}
            for v in shown{row.addArrangedSubview(v)}
            if i==0{
                if menu.items.count>0{menu.addItem(.separator())}
                menu.addItem(ActionItem("自定义工具栏…"){[weak self] in self?.customize()})
                menu.addItem(ActionItem("历史版本…"){[weak self] in self?.restoreVersion()})
                menu.addItem(ActionItem("沉浸式编辑"){app.focusMode(nil)})
            }
            if menu.items.count>0{
                let p=NSPopUpButton(frame:.zero,pullsDown:true)
                menu.insertItem(withTitle:"更多",action:nil,keyEquivalent:"",at:0);p.menu=menu
                p.font = .systemFont(ofSize:12);row.addArrangedSubview(p)
            }
        }
        indicateFormat()
    }
    func indicateFormat(){
        let bits=sheet.cells[grid.key]?.style ?? 0
        for b in toolItems.flatMap({$0}).compactMap({$0 as? Button}) where b.title=="B" || b.title=="I"{
            let on=(bits & (b.title=="B" ? 1:2)) != 0
            b.bezelColor=on ? green:nil;b.contentTintColor=on ? .white:.labelColor
        }
    }
}
final class SheetPicker:NSPopUpButton{
    weak var editor:Editor?
    override func rightMouseDown(with event:NSEvent){
        let m=NSMenu()
        for (i,t) in ["复制工作表","向前移动","向后移动","重命名","删除工作表"].enumerated(){
            m.addItem(ActionItem(t){[weak self] in self?.editor?.sheetCommand(i)})
        }
        m.addItem(ActionItem("隐藏工作表"){[weak self] in self?.editor?.layoutAction(11)})
        m.addItem(ActionItem("显示工作表…"){[weak self] in self?.editor?.layoutAction(12)})
        NSMenu.popUpContextMenu(m,with:event,for:self)
    }
}
