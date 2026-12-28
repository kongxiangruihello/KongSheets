import AppKit
import Core

extension Cell{
    func attributed(_ value:String,_ font:NSFont,_ ink:NSColor,_ para:NSParagraphStyle)->NSMutableAttributedString{
        let a=NSMutableAttributedString(string:value,attributes:[.font:font,.foregroundColor:link==nil ? ink:NSColor.linkColor,.paragraphStyle:para])
        if strike==true{a.addAttribute(.strikethroughStyle,value:1,range:NSRange(location:0,length:a.length))}
        if link != nil || underline != nil{a.addAttribute(.underlineStyle,value:underline?.hasPrefix("double")==true ? 9:1,range:NSRange(location:0,length:a.length))}
        if let runs=runs,value==raw{
            var start=0
            for run in runs{
                let n=run.text.utf16.count
                guard n<=a.length-start else{break}
                let range=NSRange(location:start,length:n)
                let pointSize=run.points.map{CGFloat($0)*font.pointSize/CGFloat(max(1,size ?? 12))} ?? font.pointSize
                var f=NSFont(name:run.face ?? font.fontName,size:pointSize) ?? font
                if run.underline==true{a.addAttribute(.underlineStyle,value:1,range:range)}
                if run.strike==true{a.addAttribute(.strikethroughStyle,value:1,range:range)}
                if run.bold{f=NSFontManager.shared.convert(f,toHaveTrait:.boldFontMask)}
                if run.italic{f=NSFontManager.shared.convert(f,toHaveTrait:.italicFontMask)}
                a.addAttribute(.font,value:f,range:range)
                if let color=tint(run.color){a.addAttribute(.foregroundColor,value:color,range:range)}
                start+=n
            }
        }
        return a
    }
    func drawEdges(_ b:NSRect){
        guard edges != nil || border==true else{return}
        for (side,e) in borderLines{
            let vertical=side=="left" || side=="right"
            let x=side=="right" ? b.maxX:b.minX,y=side=="bottom" ? b.maxY:b.minY
            (tint(e.color) ?? green).setStroke()
            for offset in e.style=="double" ? [-1.1,1.1]:[0.0]{
                let d=CGFloat(offset),path=NSBezierPath()
                path.move(to:NSPoint(x:x+(vertical ? d:0),y:y+(vertical ? 0:d)))
                path.line(to:NSPoint(x:vertical ? x+d:b.maxX,y:vertical ? b.maxY:y+d))
                path.lineWidth=e.style=="thick" ? 3:e.style.hasPrefix("medium") ? 2:1
                if e.style=="dashed" || e.style=="dotted"{path.setLineDash([e.style=="dotted" ? 1:5,2],count:2,phase:0)}
                path.stroke()
            }
        }
    }
}

extension Editor{
    func layoutMenu()->Choices{
        let choices=Choices("排版",["边框样式与颜色…","数字、货币与日期…","局部文字格式…","插入图片…","编辑链接…","打开链接…","冻结至当前单元格","取消冻结","隐藏所选行","隐藏所选列","显示全部行列","隐藏当前工作表","显示工作表…","兼容性检查…","显示或隐藏分页线","设置单元格格式…"]){[weak self] i in
            guard let e=self else{return};e.window.makeFirstResponder(e.grid);e.commit();e.layoutAction(i)
        }
        choices.contentTintColor=green;return choices
    }
    func layoutAction(_ i:Int){
        let colors=["111827","1F7059","2355A1","AE3F30","9259AB","B37B18"]
        let palette=popup(["墨黑","松绿","靛蓝","朱红","紫藤","秋金"])
        switch i{
        case 0:
            let line=popup(["细线","中线","粗线","虚线","点线","双线","清除"])
            let whereTo=popup(["四边","上边","下边","左边","右边"])
            guard dialog("单元格边框","对所选单元格应用边框。",[whereTo,line,palette],"应用")==0 else{return}
            let k=line.indexOfSelectedItem,j=whereTo.indexOfSelectedItem
            let sides=["top","bottom","left","right"]
            style{v in
                var edges=v.borderLines
                for (n,side) in sides.enumerated() where j==0 || j==n+1{
                    edges[side]=k==6 ? nil:Edge(["thin","medium","thick","dashed","dotted","double"][k],colors[palette.indexOfSelectedItem])
                }
                v.border=nil;v.edges=edges.isEmpty ? nil:edges
            }
        case 1:
            let codes=["#,##0.00","¥#,##0.00","$#,##0.00","€#,##0.00","0.00%","000000","yyyy-mm-dd","yyyy/mm/dd","yyyy年mm月dd日","yyyy-mm"]
            let list=popup(codes),code=entry("可另填格式，如 0.000")
            guard dialog("显示格式","自填代码优先。支持小数位、补零、千分位、百分比和常见日期。复杂代码保存到 Excel，当前显示可能简化。",[list,code],"应用")==0 else{return}
            let value=code.stringValue.isEmpty ? codes[list.indexOfSelectedItem]:code.stringValue
            guard value.utf16.count<=255 else{_=alert("代码过长");return}
            style{$0.kind=nil;$0.formatCode=value}
        case 2:richText()
        case 3:insertPicture()
        case 4:
            let key=grid.key,field=entry("https://… 或文件路径")
            field.stringValue=sheet.cells[key]?.link ?? ""
            let pick=Button("选择本地文件…"){
                let p=NSOpenPanel();if p.runModal() == .OK,let u=p.url{field.stringValue=u.absoluteString}
            }
            guard dialog("链接 · "+key,"留空删除链接。本地文件链接会把完整路径写入工作簿。",[field,pick],"保存")==0 else{return}
            let text=field.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
            let target=text.hasPrefix("/") ? URL(fileURLWithPath:text).absoluteString:text
            guard target.isEmpty || permitted(target) != nil else{_=alert("请输入 HTTP、HTTPS 或本地文件地址");return}
            modify{s in var v=s.cells[key] ?? Cell();v.link=target.isEmpty ? nil:target;if v.raw.isEmpty{v.raw=target};s.set(key,v)}
        case 5:openLink()
        case 6,7:
            let a=grid.area
            modify{s in s.geometry.fixedRows=i==6 ? a.top:0;s.geometry.fixedCols=i==6 ? a.left:0}
        case 8,9,10:
            var l=sheet.geometry
            if i==8{l.hiddenRows.formUnion(grid.rows)}
            if i==9{l.hiddenCols.formUnion(grid.cols)}
            if i==10{l.hiddenRows=[];l.hiddenCols=[]}
            guard l.hiddenRows.count<100000,l.hiddenCols.count<256 else{_=alert("请保留至少一行一列");return}
            modify{$0.geometry=l};grid.select(grid.r,grid.c)
        case 11:
            guard let next=book.sheets.indices.first(where:{$0 != index && book.sheets[$0].visibility==nil}) else{_=alert("至少保留一张可见工作表");return}
            var b=book;b.sheets[index].visibility="hidden";change(b,next);grid.select(0,0)
        case 12:
            let ids=book.sheets.indices.filter{book.sheets[$0].visibility != nil}
            guard !ids.isEmpty else{_=alert("没有隐藏的工作表");return}
            let select=popup(ids.map{book.sheets[$0].name})
            guard dialog("显示工作表","请选择要恢复的工作表。",[select],"显示")==0 else{return}
            var b=book;let j=ids[select.indexOfSelectedItem];b.sheets[j].visibility=nil;change(b,j);grid.select(0,0)
        case 14:togglePages()
        case 15:formatPanel()
        default:_=alert("兼容性检查",compatibilityText)
        }
    }
    var compatibilityText:String{
        let warnings=book.compatibility ?? []
        return (warnings.isEmpty ? "未检测到已知的不兼容部件。":warnings.joined(separator:"\n"))+"\n请保留原件。图片按原始位图保存，富文本保留粗体、斜体和 RGB 字色。隐藏不构成数据保护。"
    }
    private func permitted(_ value:String)->URL?{
        guard let u=URL(string:value),let scheme=u.scheme?.lowercased() else{return nil}
        if ["http","https"].contains(scheme),u.host != nil{return u}
        return u.isFileURL && (u.host ?? "").isEmpty && u.path.hasPrefix("/") ? u:nil
    }
    func openLink(){
        guard let value=sheet.cells[grid.key]?.link,let u=permitted(value) else{_=alert("请选择包含网页或本地文件链接的单元格。");return}
        guard alert(u.isFileURL ? "在访达中显示文件？":"在浏览器中打开链接？",value,["取消","继续"])==1 else{return}
        if u.isFileURL{NSWorkspace.shared.activateFileViewerSelecting([u])}else{NSWorkspace.shared.open(u)}
    }
    func richText(){
        let key=grid.key
        guard var v=sheet.cells[key],!v.raw.isEmpty,!v.raw.hasPrefix("="),Double(v.raw)==nil else{_=alert("请选择含文字的单元格。");return}
        let scroll=NSScrollView(),t=NSTextView(frame:NSRect(x:0,y:0,width:390,height:130))
        scroll.widthAnchor.constraint(equalToConstant:400).isActive=true;scroll.heightAnchor.constraint(equalToConstant:132).isActive=true
        t.isEditable=false;t.isSelectable=true;t.textContainer?.widthTracksTextView=true
        t.textStorage?.setAttributedString(v.attributed(v.raw,.systemFont(ofSize:15),.labelColor,.default))
        scroll.documentView=t;scroll.hasVerticalScroller=true
        let operation=popup(["加粗","斜体","松绿","靛蓝","朱红","清除局部格式"])
        guard dialog("局部文字格式","在下框选中文字，未选择时应用到全部文字。",[scroll,operation],"应用")==0 else{return}
        let range=t.selectedRange(),op=operation.indexOfSelectedItem
        var result=[TextRun](),offset=0
        for item in v.runs ?? [TextRun(v.raw)]{
            for ch in item.text{
                let text=String(ch),length=text.utf16.count
                var run=item;run.text=text
                if range.length==0 || NSIntersectionRange(range,NSRange(location:offset,length:length)).length>0{
                    if op==0{run.bold=true}else if op==1{run.italic=true}else if op==5{run=TextRun(text)}else{run.color=["216B52","2355A1","AE3F30"][op-2]}
                }
                if let last=result.last,last.bold==run.bold,last.italic==run.italic,last.color==run.color,last.face==run.face,last.points==run.points,last.underline==run.underline,last.strike==run.strike{result[result.count-1].text+=text}else{result.append(run)}
                offset+=length
            }
        }
        v.runs=result;modify{$0.set(key,v)}
    }
}
