import AppKit
import Core

struct Clip:Codable{
    let rows:[Int],col:Int,origins:[[Int]],cut:Bool,cells:[[Cell]],values:[[String]]
}
extension Editor{
    @discardableResult func copyCells(cut:Bool=false,board:NSPasteboard = .general)->Bool{
        guard grid.blocks.reduce(0,{$0+($1.bottom-$1.top+1)*($1.right-$1.left+1)})<=100000 else{_=alert("每次最多复制 10 万格");return false}
        var rows=[Int](),cols=[[Int]]()
        let layout=sheet.geometry
        for a in grid.blocks{
            let visible=(a.left...a.right).filter{!layout.hiddenCols.contains($0)}
            if visible.isEmpty{continue}
            for r in a.top...a.bottom where !state.hidden.contains(r) && !layout.hiddenRows.contains(r){
                rows.append(r);cols.append(visible)
            }
        }
        guard !rows.isEmpty else{return false}
        var cells=[[Cell]](),values=[[String]]()
        for j in rows.indices{
            let r=rows[j]
            cells.append(cols[j].map{sheet.cells[address(r,$0)] ?? Cell()})
            values.append(cols[j].map{calc.display(address(r,$0))})
        }
        let clip=Clip(rows:rows,col:grid.cols.lowerBound,origins:cols,cut:cut,cells:cells,values:values)
        guard let bytes=try? JSONEncoder().encode(clip) else{return false}
        board.clearContents()
        let text=Book.clipText(values)
        return board.setString(text,forType:.string) && board.setData(bytes,forType:.init("org.kongoffice.range"))
    }
    func pasteCells(_ action:Int=0,board:NSPasteboard = .general,confirm:((NSAlert)->NSApplication.ModalResponse)?=nil){
        guard let text=board.string(forType:.string) else{return}
        let clip=board.data(forType:.init("org.kongoffice.range")).flatMap{try? JSONDecoder().decode(Clip.self,from:$0)}
        guard text.utf8.count<=64*1024*1024 else{_=alert("剪贴板文本超过 64 MB");return}
        let preview=action==4 || action==5
        let mode=preview ? 1 : action
        let cells:[[Cell]]
        do{
            if preview || clip==nil{
                let values=try clip?.values ?? Book.delimited(text,tab:true,maxCells:100000)
                let data=try action==5 ? Book.transposedValues(values) : values
                cells=data.map{$0.map{Cell($0)}}
            }else{cells=clip!.cells}
        }catch{_=alert(error.localizedDescription);return}
        if mode==3 && clip==nil{_=alert("格式粘贴需要先在 KongSheets 中复制。");return}
        if !state.hidden.isEmpty && cells.count>1{_=alert("请先清除筛选再粘贴多行数据。");return}
        guard !cells.isEmpty,grid.r+cells.count<=100000,cells.allSatisfy({grid.c+$0.count<=256}),cells.reduce(0,{$0+$1.count})<=100000 else{_=alert("粘贴范围过大");return}
        if !preview,let a=clip{
            guard a.origins.map({$0.count})==cells.map({$0.count}),a.origins.allSatisfy({$0.allSatisfy{(0..<256).contains($0)}}),a.rows.count==cells.count,(0...255).contains(a.col),a.rows.allSatisfy({(0..<100000).contains($0)}),a.values.map({$0.count})==cells.map({$0.count}) else{return}
        }
        let target=Span(grid.r,grid.c,grid.r+cells.count-1,grid.c+max(0,(cells.map{$0.count}.max() ?? 1)-1))
        if sheet.geometry.hiddenRows.contains(where:{(target.top...target.bottom).contains($0)}) || sheet.geometry.hiddenCols.contains(where:{(target.left...target.right).contains($0)}){_=alert("目标区域含隐藏行列，请先取消隐藏。");return}
        if sheet.geometry.merges.contains(where:{$0.overlaps(target)}) && (target.bottom != grid.r || target.right != grid.c){_=alert("请先拆分粘贴区域内的合并单元格");return}
        var skipEmpty=false
        if preview{
            var occupied=0, preserved=0
            for (r,row) in cells.enumerated(){for (c,v) in row.enumerated(){
                if v.raw.hasPrefix("="){_=alert("仅粘贴数值时无法写入等号开头的文本。");return}
                if let old=sheet.cells[address(grid.r+r,grid.c+c)],!old.raw.isEmpty{
                    occupied+=1
                    if v.raw.isEmpty{preserved+=1}
                }
            }}
            let panel=NSAlert()
            panel.messageText=action==5 ? "转置粘贴数值" : "粘贴数值预览"
            panel.informativeText="\(cells.count) 行 × \(target.right-target.left+1) 列    \(grid.key) → \(address(target.bottom,target.right))\n目标中有 \(occupied) 格已有内容。仅写入数值，保留目标格式。\n预览前 5 行、4 列，↵ 表示换行，⇥ 表示制表符。"
            let skip=NSButton(checkboxWithTitle:"跳过空白（可保留 \(preserved) 格已有内容）",target:nil,action:nil)
            skip.state = .on
            let view=NSView(frame:NSRect(x:0,y:0,width:480,height:CGFloat(32+min(cells.count,5)*26)))
            skip.frame=NSRect(x:0,y:0,width:480,height:26)
            view.addSubview(skip)
            for (r,row) in cells.prefix(5).enumerated(){for (c,v) in row.prefix(4).enumerated(){
                let sample=String(v.raw.prefix(80)).map{ $0.isNewline ? "↵" : ($0=="\t" ? "⇥" : String($0)) }.joined()
                let label=NSTextField(labelWithString:sample.isEmpty ? "（空）" : sample)
                label.lineBreakMode = .byTruncatingTail
                label.frame=NSRect(x:CGFloat(120*c),y:CGFloat(32+26*(min(cells.count,5)-1-r)),width:114,height:22)
                view.addSubview(label)
            }}
            panel.accessoryView=view
            panel.addButton(withTitle:"粘贴");panel.addButton(withTitle:"取消")
            guard (confirm?(panel) ?? panel.runModal()) == .alertFirstButtonReturn else{return}
            skipEmpty=skip.state == .on
        }
        var b=book,edited=[String]()
        do{
            for (r,row) in cells.enumerated(){for (c,var v) in row.enumerated(){
                let key=address(grid.r+r,grid.c+c)
                var old=sheet.cells[key] ?? Cell()
                if let a=clip,!a.cut,mode==0 || mode==2{v=try v.translated(grid.r+r-a.rows[r],grid.c+c-a.origins[r][c])}
                switch mode{
                case 1:
                    if clip==nil && v.raw.hasPrefix("="){throw Failure("外部公式没有可用的计算结果，请先复制计算后的数值。")}
                    if skipEmpty && v.raw.isEmpty{continue}
                    old.raw=preview ? v.raw : (clip?.values[r][c] ?? v.raw)
                    if old.raw.hasPrefix("="){throw Failure("暂不能将等号开头的文字作为纯值粘贴。")}
                case 2:if !v.raw.hasPrefix("="){continue};old.raw=v.raw
                case 3:old=old.styled(like:v)
                default:old=v
                }
                if old.raw != (sheet.cells[key]?.raw ?? ""){edited.append(key)}
                b.sheets[index].set(key,old)
            }}
            change(b,index,batch:edited.count<=4096 ? edited:nil)
        }catch{_=alert(error.localizedDescription)}
    }
    func paintStyle(_ persistent:Bool=false){
        repeatBrush=persistent && brush==nil
        brush=brush==nil ? (sheet.cells[grid.key] ?? Cell()):nil
        brushButton?.bezelColor=brush==nil ? nil:green
        if brush != nil{status.stringValue=repeatBrush ? "连续格式刷 · Esc 退出":"格式刷已开启 · 拖选目标区域，Esc 取消"}else{info()}
    }
    func finishPaint(){
        guard let source=brush else{return}
        if !repeatBrush{paintStyle()}
        apply{$0.styled(like:source)}
        if repeatBrush{status.stringValue="连续格式刷 · Esc 退出"}
    }
    func note(){
        let a=NSAlert(),scroll=NSScrollView(frame:NSRect(x:0,y:0,width:340,height:140))
        let t=NSTextView(frame:scroll.bounds);t.isRichText=false;t.string=sheet.cells[grid.key]?.note ?? ""
        t.font = .systemFont(ofSize:14);t.isVerticallyResizable=true;t.textContainer?.widthTracksTextView=true
        scroll.hasVerticalScroller=true;scroll.documentView=t
        a.messageText="单元格批注 · "+grid.key;a.accessoryView=scroll
        for title in ["保存","取消","删除批注"]{a.addButton(withTitle:title)}
        a.window.initialFirstResponder=t
        let answer=a.runModal()
        guard answer == .alertFirstButtonReturn || answer == .alertThirdButtonReturn else{return}
        let value=answer == .alertThirdButtonReturn ? "":t.string
        guard value.utf16.count<=32767 else{_=alert("批注过长");return}
        let key=grid.key
        modify{s in var v=s.cells[key] ?? Cell();v.note=value.isEmpty ? nil:value;s.set(key,v)}
    }
    func fitBoth(){
        var l=sheet.geometry
        measure(false,grid.cols,&l)
        measure(true,grid.rows,&l)
        modify{$0.geometry=l}
    }
    func fit(_ rows:Bool,_ range:ClosedRange<Int>){
        var l=sheet.geometry
        measure(rows,range,&l)
        modify{$0.geometry=l}
    }
    private func measure(_ rows:Bool,_ range:ClosedRange<Int>,_ l:inout Layout){
        var sizes=[Int:Int]()
        for (key,cell) in sheet.cells{
            guard let (r,c)=pos(key),range.contains(rows ? r:c),!l.merges.contains(where:{$0.contains(r,c)}) else{continue}
            let size=CGFloat(cell.size ?? 12)
            let font=cell.gridFont(size)
            let text=cell.formatted(calc.display(key))
            let width=rows && cell.multiline(text) ? CGFloat((l.widths[c] ?? 120)-10):100000
            let p=NSMutableParagraphStyle();p.lineBreakMode = .byCharWrapping
            if rows{p.firstLineHeadIndent=CGFloat(cell.indent ?? 0)*size}
            let rich=cell.attributed(text,font,.labelColor,p)
            let box=rich.boundingRect(with:NSSize(width:max(1,width),height:10000),options:[.usesLineFragmentOrigin,.usesFontLeading])
            let i=rows ? r:c,n=rows ? min(400,Int(ceil(box.height))+10):min(700,Int(ceil(box.width+CGFloat(cell.indent ?? 0)*size))+20)
            sizes[i]=max(sizes[i] ?? (rows ? 24:38),n)
        }
        for i in range{if rows{l.heights[i]=sizes[i]}else{l.widths[i]=sizes[i]}}
    }
    func sheetCommand(_ i:Int){
        window.makeFirstResponder(grid);commit()
        var b=book
        switch i{
        case 0:b.duplicate(index);change(b,index+1)
        case 1,2:
            let next=index+(i==1 ? -1:1)
            guard b.sheets.indices.contains(next) else{NSSound.beep();return}
            b.sheets.swapAt(index,next);change(b,next)
        case 3:rename()
        case 4:remove()
        default:
            let colors:[String?]=[nil,"176A51","2355A1","AD442F","8454A4","BD8016"]
            modify{$0.tabColor=colors[i-5]}
        }
    }
    func dragFill(_ a:Span,_ end:Int,_ across:Bool){
        guard state.hidden.isEmpty,sheet.geometry.hiddenRows.isEmpty,sheet.geometry.hiddenCols.isEmpty else{_=alert("请先显示隐藏行列再拖动填充");return}
        do{
            var b=book
            try b.sheets[index].extendSelection(a,to:end,across:across)
            try b.sheets[index].validChanges(from:sheet)
            change(b,index)
            grid.select(a.top,a.left);grid.select(across ? a.bottom:end,across ? end:a.right,true)
        }catch{_=alert(error.localizedDescription)}
    }
}
