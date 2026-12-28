import AppKit
import Core
let green=NSColor(srgbRed:0.10,green:0.43,blue:0.32,alpha:1)
func tint(_ hex:String?)->NSColor? {
    guard let s=hex,let n=Int(s,radix:16) else{return nil}
    return NSColor(srgbRed:CGFloat(n>>16)/255,green:CGFloat((n>>8)&255)/255,blue:CGFloat(n&255)/255,alpha:1)
}
private struct Axis {
    let start:CGFloat,step:Int,count:Int
    var stops=[CGFloat]()
    init(_ start:CGFloat,_ step:Int,_ count:Int){self.start=start;self.step=step;self.count=count}
    mutating func update(_ sizes:[Int:Int]){
        stops=[start]
        if let end=sizes.keys.max(){for i in 0...min(end,count-1){stops.append(stops.last!+CGFloat(sizes[i] ?? step))}}
    }
    func at(_ i:Int)->CGFloat {
        if stops.isEmpty{return start+CGFloat(step*i)}
        if i<stops.count{return stops[i]}
        return stops.last!+CGFloat(step*(i-stops.count+1))
    }
    func hit(_ p:CGFloat)->Int {
        var l=0,h=count
        while h-l>1{let m=(l+h)/2;if at(m)>p{h=m}else{l=m}}
        return l
    }
    func visible(_ offset:CGFloat,_ end:CGFloat,_ fixed:Int)->[Int]{
        var result=Array(hit(offset+start)...hit(max(offset+start,end)))
        if fixed>0{
            result.removeAll{$0<fixed}
            result.append(contentsOf:0..<min(fixed,hit(max(0,end-offset))+1))
        }
        return result
    }
}
final class Grid:NSView {
    weak var owner:Editor!
    var r=0,c=0,y=0,x=0
    var rows:ClosedRange<Int>{min(r,y)...max(r,y)}
    var cols:ClosedRange<Int>{min(c,x)...max(c,x)}
    var extra=[Span]()
    var blocks:[Span]{extra+[area]}
    var area:Span{Span(r,c,y,x)}
    var key:String{address(r,c)}
    private var h=Axis(52,120,256),v=Axis(28,28,100000)
    private var model=Layout()
    private var mergesByBlock=[Int:[Span]]()
    private var longMerges=[Span]()
    private var filteredRows=Set<Int>()
    private var dragHeight=[Int:Int]()
    private var drag:(row:Bool,i:Int,origin:CGFloat,initial:Int)?
    private var seed:Span?,extensionArea:Span?
    private var painting=false
    private var moving:(source:Span,row:Int,column:Int,copy:Bool)?
    var sheetPages=[Span]()
    private var canMove:Bool{
        extra.isEmpty && filteredRows.isEmpty && model.hiddenCols.isEmpty &&
        !model.merges.contains(where:{$0.overlaps(area)}) &&
        (area.top>=model.fixedRows || area.bottom<model.fixedRows) &&
        (area.left>=model.fixedCols || area.right<model.fixedCols)
    }
    var handle:NSRect{
        let b=box(span(area.bottom,area.right))
        return NSRect(x:b.maxX-5,y:b.maxY-5,width:9,height:9)
    }
    var inline=NSTextField()
    override var isFlipped:Bool{true}
    override var acceptsFirstResponder:Bool{true}
    private var textRows=TextRows()
    func resizeGrid(_ changed:String?=nil){
        let m=textRows.layout(owner.sheet,owner.calc,changed:changed)
        if h.stops.isEmpty || model.widths != m.widths || model.hiddenCols != m.hiddenCols{
            var sizes=m.widths;for c in m.hiddenCols{sizes[c]=0};h.update(sizes)
        }
        if v.stops.isEmpty || model.heights != m.heights || filteredRows != owner.state.hidden.union(m.hiddenRows){
            filteredRows=owner.state.hidden.union(m.hiddenRows)
            var sizes=m.heights
            for row in filteredRows{sizes[row]=0}
            v.update(sizes)
        }
        if model.merges != m.merges{
            mergesByBlock.removeAll(keepingCapacity:true)
            longMerges.removeAll()
            for span in m.merges{
                let start=span.top/32,end=span.bottom/32
                if end-start>32{longMerges.append(span);continue}
                for block in start...end{mergesByBlock[block,default:[]].append(span)}
            }
        }
        model=m
        let photos=owner.sheet.pictures ?? []
        let width=photos.map{CGFloat($0.x+$0.width)+25}.max() ?? 0
        let height=photos.map{CGFloat($0.y+$0.height)+25}.max() ?? 0
        setFrameSize(NSSize(width:max(width,h.at(256)),height:max(height,v.at(100000))))
    }
    func span(_ row:Int,_ column:Int)->Span{
        mergesByBlock[row/32]?.first{$0.contains(row,column)} ?? longMerges.first{$0.contains(row,column)} ?? Span(row,column,row,column)
    }
    func box(_ m:Span)->NSRect{
        let dx=m.left<model.fixedCols ? visibleRect.minX:0
        let dy=m.top<model.fixedRows ? visibleRect.minY:0
        return NSRect(x:h.at(m.left)+dx,y:v.at(m.top)+dy,width:h.at(m.right+1)-h.at(m.left),height:v.at(m.bottom+1)-v.at(m.top))
    }
    func select(_ row:Int,_ column:Int,_ extend:Bool=false,_ append:Bool=false){
        if !extend{if append{extra.append(area)}else{extra=[]}}
        y=max(0,min(row,99999));x=max(0,min(column,255))
        func available(_ n:Int,_ current:Int,_ limit:Int,_ hidden:Set<Int>)->Int{
            let d=n>=current ? 1:-1
            var k=n
            while hidden.contains(k){k+=d}
            if k<0 || k>=limit{k=n;while hidden.contains(k){k-=d}}
            return max(0,min(limit-1,k))
        }
        y=available(y,r,100000,filteredRows);x=available(x,c,256,model.hiddenCols)
        if !extend{
            let m=span(y,x);r=m.top;c=m.left;y=r;x=c
        }
        var target=box(Span(y,x,y,x))
        let left=h.at(x>=model.fixedCols ? model.fixedCols:0),top=v.at(y>=model.fixedRows ? model.fixedRows:0)
        target.origin.x-=left;target.size.width+=left
        target.origin.y-=top;target.size.height+=top
        scrollToVisible(target);needsDisplay=true;owner.info()
    }
    func positionEditor(){
        guard inline.superview != nil else{return}
        var rect=box(span(r,c)).insetBy(dx:1,dy:1)
        let value=inline.currentEditor()?.string ?? inline.stringValue
        if !value.isEmpty{
            let text=(value+" ") as NSString
            let bounds=text.boundingRect(with:NSSize(width:max(1,rect.width-10),height:CGFloat.greatestFiniteMagnitude),options:[.usesLineFragmentOrigin,.usesFontLeading],attributes:[.font:NSFont.systemFont(ofSize:14)])
            rect.size.height=max(rect.height,ceil(bounds.height)+10)
        }
        if inline.frame != rect{inline.frame=rect}
    }
    func begin(_ text:String?){
        inline.stringValue=text ?? owner.formula.stringValue
        inline.font = .systemFont(ofSize:14);inline.delegate=nil;inline.isEditable=true;inline.isSelectable=true;inline.focusRingType = .none
        inline.usesSingleLineMode=false;inline.maximumNumberOfLines=0
        inline.lineBreakMode = .byCharWrapping;inline.cell?.wraps=true;inline.cell?.isScrollable=false
        inline.isBordered=true;inline.isBezeled=false
        if inline.superview == nil{addSubview(inline)}
        positionEditor()
        guard let w=window,w.makeFirstResponder(inline),let field=inline.currentEditor() else{
            inline.removeFromSuperview()
            owner.formula.selectText(nil)
            return
        }
        inline.delegate=owner
        field.selectAll(nil)
    }
    override func draw(_ dirtyRect:NSRect){
        NSColor.textBackgroundColor.setFill();dirtyRect.fill()
        let view=visibleRect
        let rr=v.visible(view.minY,view.maxY,model.fixedRows).filter{!filteredRows.contains($0)},cc=h.visible(view.minX,view.maxX,model.fixedCols).filter{!model.hiddenCols.contains($0)}
        func paint(_ b:NSRect,_ value:String,_ cell:Cell,_ selected:Bool,_ header:Bool,_ mark:Indicator?=nil){
            let background=tint(cell.fill) ?? (cell.style&4==4 ? tint("D5F2E4"):nil)
            (header ? NSColor.windowBackgroundColor:background ?? NSColor.textBackgroundColor).setFill();b.fill()
            let inset=mark?.draw(b) ?? 0
            if selected{green.withAlphaComponent(0.13).setFill();b.fill()}
            (cell.border==true ? green:NSColor.gridColor).setStroke()
            let frame=NSBezierPath(rect:b);frame.lineWidth=cell.border==true ? 1.5:0.6;frame.stroke()
            cell.drawEdges(b)
            if value.isEmpty{return}
            let p=NSMutableParagraphStyle();p.lineBreakMode = cell.multiline(value) ? .byCharWrapping:.byTruncatingTail
            p.alignment=header || cell.alignment=="center" ? .center:cell.alignment=="right" || (cell.alignment==nil && Double(value) != nil) ? .right:.left
            let size=header ? CGFloat(11):CGFloat(cell.size ?? 12)
            let font=cell.gridFont(size)
            let color: NSColor=header ? .secondaryLabelColor:(tint(cell.ink) ?? (background==nil && mark?.type != "colorScale" ? .labelColor:.black))
            let text=cell.formatted(value)
            var content=b.divided(atDistance:min(inset,b.width),from:.minXEdge).remainder.insetBy(dx:5,dy:2)
            guard content.width>0,content.height>0 else{return}
            if let indent=cell.indent{p.firstLineHeadIndent=CGFloat(indent)*size}
            let rich=cell.attributed(text,font,color,p)
            let height:CGFloat
            if cell.multiline(value){
                height=ceil(rich.boundingRect(with:NSSize(width:content.width,height:CGFloat.greatestFiniteMagnitude),options:[.usesLineFragmentOrigin,.usesFontLeading]).height)+1
            }else{height=ceil(size*1.4)}
            let gap=max(0,content.height-height)
            let offset:CGFloat
            switch cell.vertical{
            case "top":offset=0
            case "bottom":offset=gap
            case "center":offset=gap/2
            default:offset=cell.multiline(value) ? 0:gap/2
            }
            content.origin.y+=offset;content.size.height-=offset
            rich.draw(in:content)
        }
        var drawn=Set<String>()
        for row in rr{for column in cc{
            let m=span(row,column),k=m.first
            guard drawn.insert(k).inserted else{continue}
            let b=box(m)
            guard b.insetBy(dx:-2,dy:-2).intersects(dirtyRect) else{continue}
            var cell=owner.sheet.cells[k] ?? Cell()
            let value=owner.calc.display(k)
            if let rule=owner.sheet.rules?.first(where:{$0.color != nil && $0.area.contains(row,column) && $0.matches(value)}){cell.fill=rule.color}
            if owner.state.flags.contains(k){cell.fill="FFCD82"}
            paint(b,value,cell,area.overlaps(m) || extra.contains(where:{$0.overlaps(m)}),false,Indicator(owner.sheet,owner.calc,row,column,value))
            if value.isEmpty,let spark=owner.sheet.sparks?[k]{spark.draw(b,owner.calc)}
            if cell.note != nil{
                let mark=NSBezierPath();mark.move(to:NSPoint(x:b.maxX-10,y:b.minY));mark.line(to:NSPoint(x:b.maxX,y:b.minY));mark.line(to:NSPoint(x:b.maxX,y:b.minY+10));mark.close()
                NSColor.systemOrange.setFill();mark.fill()
            }
            let filter=row==0 && owner.state.filtering && column<=owner.state.right
            if filter || (owner.sheet.validation(row,column)?.options.isEmpty==false){
                let marked=filter && owner.state.filters.contains{$0.column==column}
                let arrow=NSRect(x:b.maxX-20,y:b.midY-9,width:18,height:18)
                (marked ? green:NSColor.controlBackgroundColor).setFill()
                NSBezierPath(roundedRect:arrow,xRadius:4,yRadius:4).fill()
                ("▾" as NSString).draw(at:NSPoint(x:arrow.minX+4,y:arrow.minY),withAttributes:[.foregroundColor:marked ? NSColor.white:green,.font:NSFont.systemFont(ofSize:13)])
            }
            for (region,color) in owner.assistant.highlight where region.overlaps(m){
                color.withAlphaComponent(0.12).setFill();b.fill()
                let path=NSBezierPath(rect:b.insetBy(dx:1,dy:1));path.lineWidth=1.4;color.setStroke();path.stroke()
            }
            if m.contains(r,c){green.setStroke();let outline=NSBezierPath(rect:b.insetBy(dx:1,dy:1));outline.lineWidth=2;outline.stroke()}
        }}
        for (n,page) in sheetPages.enumerated(){
            let rect=box(page).insetBy(dx:1,dy:1)
            guard rect.intersects(view) else{continue}
            let frame=NSBezierPath(rect:rect)
            frame.lineWidth=2;NSColor.systemBlue.setStroke();frame.stroke()
            let title=("第 "+String(n+1)+" 页") as NSString
            let attributes:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:24,weight:.bold),.foregroundColor:NSColor.systemBlue.withAlphaComponent(0.26)]
            let visible=rect.intersection(view),size=title.size(withAttributes:attributes)
            if visible.width>size.width && visible.height>size.height{
                title.draw(at:NSPoint(x:visible.midX-size.width/2,y:visible.midY-size.height/2),withAttributes:attributes)
            }
        }
        if canMove{
            green.setStroke();let border=NSBezierPath(rect:box(area).insetBy(dx:1,dy:1));border.lineWidth=2;border.stroke()
        }
        if let a=extensionArea{
            let path=NSBezierPath(rect:box(a));green.withAlphaComponent(0.1).setFill();path.fill();green.setStroke();path.lineWidth=2;path.stroke()
        }
        if extra.isEmpty && filteredRows.isEmpty && model.hiddenCols.isEmpty && !model.merges.contains(where:{$0.overlaps(area)}){
            NSColor.textBackgroundColor.setFill();handle.insetBy(dx:-1,dy:-1).fill();green.setFill();handle.fill()
        }
        for row in rr{var b=box(Span(row,0,row,0));b.origin.x=view.minX;b.size.width=h.start;paint(b,String(row+1),Cell(),rows.contains(row),true)}
        for column in cc{var b=box(Span(0,column,0,column));b.origin.y=view.minY;b.size.height=v.start;paint(b,col(column),Cell(),cols.contains(column),true)}
        paint(NSRect(x:view.minX,y:view.minY,width:h.start,height:v.start),"",Cell(),false,true)
    }
    func point(_ p:NSPoint)->(Int,Int){
        let row=p.y<visibleRect.minY+v.at(model.fixedRows) ? v.hit(p.y-visibleRect.minY):v.hit(p.y)
        let column=p.x<visibleRect.minX+h.at(model.fixedCols) ? h.hit(p.x-visibleRect.minX):h.hit(p.x)
        return(row,column)
    }
    override func mouseDown(with e:NSEvent){
        owner.focusPlot(nil)
        let p=convert(e.locationInWindow,from:nil)
        let (row,column)=point(p),view=visibleRect
        if p.y>=view.minY+v.start && p.x>=view.minX+h.start && owner.beginPick(row,column){return}
        window?.makeFirstResponder(self);owner.commit()
        if p.y<view.minY+v.start || p.x<view.minX+h.start{
            let isRow=p.x<view.minX+h.start
            let axis=isRow ? v:h,i=isRow ? row:column,q=isRow ? p.y:p.x
            for j in [i-1,i] where j>=0 {
                let b=box(isRow ? Span(j,0,j,0):Span(0,j,0,j))
                if abs(q-(isRow ? b.maxY:b.maxX))<6{
                    if e.clickCount==2{owner.fit(isRow,j...j);return}
                    drag=(isRow,j,q,Int(axis.at(j+1)-axis.at(j)));return
                }
            }
            return
        }
        if owner.brush != nil{painting=true;select(row,column);return}
        if extra.isEmpty,handle.contains(p),filteredRows.isEmpty,model.hiddenCols.isEmpty,!model.merges.contains(where:{$0.overlaps(area)}){
            if e.clickCount==2{seed=nil;extensionArea=nil;owner.fillToNeighbor();return}
            seed=area;return
        }
        let region=box(area)
        if canMove,e.clickCount==1,!e.modifierFlags.contains(.shift),!e.modifierFlags.contains(.command),
           region.contains(p),!region.insetBy(dx:4,dy:4).contains(p){
            moving=(area,row-area.top,column-area.left,e.modifierFlags.contains(.option));return
        }
        let rect=box(span(row,column))
        if p.x>=rect.maxX-10,p.y<=rect.minY+10,owner.sheet.cells[span(row,column).first]?.note != nil{
            select(row,column);owner.note();return
        }
        if p.x>=box(span(row,column)).maxX-21{
            if row==0 && owner.state.filtering && column<=owner.state.right{owner.showFilter(column);return}
            if let options=owner.sheet.validation(row,column)?.options,!options.isEmpty{
                select(row,column);owner.listMenu(options,at:p);return
            }
        }
        select(row,column,e.modifierFlags.contains(.shift),e.modifierFlags.contains(.command))
        if e.modifierFlags.contains(.option),owner.sheet.cells[key]?.link != nil{owner.openLink();return}
        if e.clickCount==2{owner.edit(nil)}
    }
    override func mouseDragged(with e:NSEvent){
        let p=convert(e.locationInWindow,from:nil)
        if owner.assistant.picking != nil{
            let (a,b)=point(p);owner.movePick(a,b);return
        }
        if let move=moving{
            _=autoscroll(with:e)
            let (a,b)=point(convert(e.locationInWindow,from:nil))
            let row=a-move.row,column=b-move.column
            let dest=Span(row,column,row+move.source.bottom-move.source.top,column+move.source.right-move.source.left)
            extensionArea=row>=0 && column>=0 && dest.bottom<100000 && dest.right<256 ? dest:nil
            owner.status.stringValue=(move.copy ? "复制到 ":"移动到 ")+(extensionArea?.ref ?? "超出范围")+"   ·   Esc 取消"
            needsDisplay=true;return
        }
        if let source=seed{
            _=autoscroll(with:e)
            let (a,b)=point(p)
            var next=source
            if a>source.bottom && (b<=source.right || p.y-box(source).maxY>=p.x-box(source).maxX){next.bottom=a}
            else if b>source.right{next.right=b}
            extensionArea=next;needsDisplay=true;return
        }
        if let d=drag{
            let n=d.initial+Int((d.row ? p.y:p.x)-d.origin)
            if d.row{model.heights[d.i]=max(20,min(400,n));dragHeight[d.i]=model.heights[d.i];var sizes=model.heights;for row in filteredRows{sizes[row]=0};v.update(sizes)}
            else{model.widths[d.i]=max(38,min(700,n));var widths=model.widths;for c in model.hiddenCols{widths[c]=0};h.update(widths)}
            needsDisplay=true;return
        }
        let (a,b)=point(p);select(a,b,true)
    }
    override func mouseUp(with e:NSEvent){
        owner.assistant.picking=nil
        if let move=moving{
            let dest=extensionArea
            moving=nil;extensionArea=nil;needsDisplay=true;owner.info()
            guard let target=dest,target != move.source else{return}
            let occupied=owner.sheet.cells.keys.contains{key in
                guard let (row,column)=pos(key) else{return false}
                return target.contains(row,column) && (move.copy || !move.source.contains(row,column))
            }
            if occupied && alert("替换 "+target.ref+" 的原内容？","目标区域已有数据或格式。可使用撤销恢复。",["取消","替换"]) != 1{return}
            do{
                let next=try owner.book.moving(move.source,in:owner.index,to:target,copy:move.copy)
                owner.change(next,owner.index);select(target.top,target.left);select(target.bottom,target.right,true)
            }catch{_=alert("操作未完成",error.localizedDescription)}
            return
        }
        if painting{painting=false;owner.finishPaint();return}
        if let source=seed{
            let a=extensionArea;seed=nil;extensionArea=nil;needsDisplay=true
            if let a=a,a != source{let across=a.right>source.right;owner.dragFill(source,across ? a.right:a.bottom,across)}
            return
        }
        if drag != nil{drag=nil;var l=model;l.heights=owner.sheet.geometry.heights.merging(dragHeight){_,new in new};dragHeight=[:];owner.modify{$0.geometry=l}}
    }
    override func keyDown(with e:NSEvent){
        let ext=e.modifierFlags.contains(.shift)
        switch e.keyCode {
        case 53:moving=nil;owner.info();if app.focus{app.focusMode(nil)};extra=[];seed=nil;extensionArea=nil;painting=false;needsDisplay=true;if owner.brush != nil{owner.paintStyle()}
        case 123:select(y,x-1,ext)
        case 124:select(y,ext ? x+1:span(r,c).right+1,ext)
        case 125:select(ext ? y+1:span(r,c).bottom+1,x,ext)
        case 126:select(y-1,x,ext)
        case 48:select(r,c+(ext ? -1:1))
        case 36,76:owner.edit(nil)
        case 51,117:owner.clear()
        default:
            if !e.modifierFlags.contains(.command),let s=e.characters,!s.isEmpty,s.first?.isNewline==false{owner.edit("");if let field=inline.currentEditor() ?? owner.formula.currentEditor(){field.keyDown(with:e)}}
            else{super.keyDown(with:e)}
        }
    }
    @objc func pasteValues(_ sender:Any?){owner.pasteCells(1)}
    @objc func pasteFormats(_ sender:Any?){owner.pasteCells(3)}
    @objc func editNote(_ sender:Any?){owner.note()}
    @objc func boldCell(_ sender:Any?){owner.format(1)}
    @objc func italicCell(_ sender:Any?){owner.format(2)}
    @objc func fillDown(_ sender:Any?){fill(false)}
    @objc func fillRight(_ sender:Any?){fill(true)}
    private func fill(_ across:Bool){
        guard filteredRows.isEmpty,model.hiddenCols.isEmpty else{_=alert("请先显示全部行列再填充");return}
        owner.modify{try $0.fill(area,across:across,series:false)}
    }
    @objc func copy(_ sender:Any?){owner.copyCells()}
    @objc func paste(_ sender:Any?){owner.pasteCells()}
    @objc func cut(_ sender:Any?){guard extra.isEmpty else{_=alert("多区域请使用复制");return};if owner.copyCells(cut:true){owner.apply{var v=$0;v.raw="";v.note=nil;return v}}}

    override func rightMouseDown(with event:NSEvent){
        window?.makeFirstResponder(self);owner.commit()
        let p=convert(event.locationInWindow,from:nil),m=NSMenu()
        let (a,b)=point(p)
        let row=p.x<visibleRect.minX+52,column=p.y<visibleRect.minY+28
        if row ? !rows.contains(a):(column ? !cols.contains(b):!blocks.contains(where:{$0.contains(a,b)})){select(a,b)}
        func item(_ title:String,_ action:@escaping(Editor)->Void){m.addItem(ActionItem(title){[weak self] in if let e=self?.owner{action(e)}})}
        func group(_ name:String,_ titles:[String],_ action:@escaping(Editor,Int)->Void){
            let sub=NSMenu(title:name)
            for (i,title) in titles.enumerated(){
                sub.addItem(ActionItem(title){[weak self] in if let e=self?.owner{action(e,i)}})
            }
            let root=NSMenuItem(title:name,action:nil,keyEquivalent:"")
            root.submenu=sub;m.addItem(root)
        }
        func structure(_ isRow:Bool){
            let name=isRow ? "行":"列"
            let count=String(isRow ? rows.count:cols.count)
            item((isRow ? "上方":"左侧")+"插入 "+count+" "+name){$0.shiftSelection(rows:isRow,delete:false)}
            item((isRow ? "下方":"右侧")+"插入 "+count+" "+name){$0.shiftSelection(rows:isRow,delete:false,after:true)}
            item("删除所选 "+count+" "+name+"…"){$0.shiftSelection(rows:isRow,delete:true)}
        }
        if row || column{
            let name=row ? "行":"列"
            structure(row)
            m.addItem(.separator())
            item("自动调整"+(row ? "行高":"列宽")){$0.fit(row,row ? $0.grid.rows:$0.grid.cols)}
            item("隐藏"+name){$0.layoutAction(row ? 8:9)}
            item("显示全部行列"){$0.layoutAction(10)}
        }else{
            item("剪切"){$0.grid.cut(nil)};item("复制"){_=$0.copyCells()};item("粘贴"){$0.pasteCells()}
            group("选择性粘贴",["仅数值","仅公式","仅格式","粘贴数值预览…","转置粘贴数值…"]){e,i in e.pasteCells(i+1)}
            m.addItem(.separator())
            item("沿邻列向下续填"){$0.fillToNeighbor()}
            let stats=QuickStatistic.allCases
            group("快速统计",stats.map{"逐列"+$0.title}+stats.map{"逐行"+$0.title}){e,i in e.quickStats(stats[i%stats.count],byColumn:i<stats.count)}
            group("套用格式",QuickFormat.allCases.map{$0.rawValue}){e,i in e.quickStyle(QuickFormat.allCases[i])}
            item("设置单元格格式…"){$0.formatPanel()}
            item("连续格式刷"){$0.paintStyle(true)}
            group("调整行列",["在上方插入等量行","在下方插入等量行","删除所选整行…","在左侧插入等量列","在右侧插入等量列","删除所选整列…"]){e,i in
                e.shiftSelection(rows:i<3,delete:i%3==2,after:i%3==1)
            }
            m.addItem(.separator())
            item("插入或编辑批注"){$0.note()};item("编辑链接…"){$0.layoutAction(4)}
            item("插入图片…"){$0.insertPicture()};item("设置数字格式…"){$0.layoutAction(1)}
            item("设置边框…"){$0.layoutAction(0)};item("冻结至此处"){$0.layoutAction(6)}
            m.addItem(.separator())
            item("清除内容"){$0.clear()}
        }
        NSMenu.popUpContextMenu(m,with:event,for:self)
    }
    override func swipe(with event:NSEvent){
        if event.deltaX != 0{app.cycle(event.deltaX>0 ? -1:1)}else{super.swipe(with:event)}
    }
}
