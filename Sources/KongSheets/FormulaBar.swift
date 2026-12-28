import AppKit
import Core

final class FormulaAssistant {
    let hint=label("",12)
    var choices=[String]()
    var highlight=[(Span,NSColor)]()
    var height:NSLayoutConstraint?
    var picking:(row:Int,col:Int,range:NSRange)?
    let colors:[NSColor]=[.systemBlue,.systemOrange,.systemPurple,.systemPink,.systemTeal]
    let ref=try! NSRegularExpression(pattern:#"(?i)"(?:[^"]|"")*"|(?<![\p{L}0-9_])(?:(?:'(?:[^']|'')+'|[\p{L}0-9_.]+)!)?\$?[a-z]{1,3}\$?[0-9]+(?::\$?[a-z]{1,3}\$?[0-9]+)?(?![\p{L}0-9_(])"#)
    func update(_ text:String,_ sheet:String,_ field:NSTextView?=nil){
        highlight=[];choices=[];hint.stringValue=""
        guard text.first=="=" else{return}
        let full=NSRange(location:0,length:text.utf16.count)
        let ns=text as NSString
        let caret=min(field?.selectedRange().location ?? full.length,full.length)
        let prefix=ns.substring(to:caret)
        let start=String(prefix.reversed().prefix{$0.isLetter}.reversed()).uppercased()
        if !start.isEmpty{choices=Functions.help.keys.filter{$0.hasPrefix(start)}.sorted()}
        var stack=[String](),word="",inString=false
        for ch in prefix{
            if ch=="\""{inString.toggle()}
            if inString{continue}
            if ch=="("{stack.append(word.uppercased())}
            if ch==")" && !stack.isEmpty{stack.removeLast()}
            if ch.isLetter{word.append(ch)}else if !ch.isWhitespace{word=""}
        }
        if let f=choices.first{
            let list=choices.prefix(5).joined(separator:"   ")
            hint.stringValue="Tab 补全   "+list+"      "+(Functions.help[f] ?? "")
        }else if let f=stack.last,let h=Functions.help[f]{
            hint.stringValue=f+" ( "+h+" )    ·    拖选单元格插入引用"
        }else{hint.stringValue="输入函数名后按 Tab 补全，或在运算符后拖选引用区域"}
        guard text.count<4096 else{return}
        if let view=field,view.string==text{view.layoutManager?.removeTemporaryAttribute(.foregroundColor,forCharacterRange:full)}
        for match in ref.matches(in:text,range:full){
            let token=ns.substring(with:match.range)
            if token.first=="\""{continue}
            let parts=token.components(separatedBy:"!")
            if parts.count>1{
                let name=parts.dropLast().joined(separator:"!").trimmingCharacters(in:CharacterSet(charactersIn:"'")).replacingOccurrences(of:"''",with:"'")
                if name.caseInsensitiveCompare(sheet) != .orderedSame{continue}
            }
            let pair=parts.last!.uppercased().replacingOccurrences(of:"$",with:"").components(separatedBy:":")
            guard let (r,c)=pos(pair[0]),let (y,x)=pos(pair.last!),max(r,y)<100000,max(c,x)<256 else{continue}
            let span=Span(r,c,y,x)
            let color=highlight.first{$0.0==span}?.1 ?? colors[highlight.count%colors.count]
            highlight.append((span,color))
            if let view=field,view.string==text{view.layoutManager?.addTemporaryAttribute(.foregroundColor,value:color,forCharacterRange:match.range)}
        }
    }
}
extension Editor {
    var field:NSTextView?{(grid.inline.currentEditor() ?? formula.currentEditor()) as? NSTextView}
    func setupBar()->NSStackView{
        formula.usesSingleLineMode=false;formula.maximumNumberOfLines=0;formula.lineBreakMode = .byCharWrapping
        formula.cell?.wraps=true;formula.cell?.isScrollable=false
        assistant.height=formula.heightAnchor.constraint(equalToConstant:26)
        assistant.height?.isActive=true
        formula.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        assistant.hint.textColor = .secondaryLabelColor
        assistant.hint.lineBreakMode = .byTruncatingTail
        assistant.hint.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        let expand=Button("↕"){[weak self] in self?.expandFormula()}
        expand.toolTip="展开或收起公式栏，⌥ Return 换行"
        let sum=Button("Σ 求和"){[weak self] in self?.autoSum()}
        sum.bezelColor=green
        let functions=Functions.help.keys.sorted()
        let list=Choices("函数",functions){[weak self] i in self?.insertFunction(functions[i])}
        let stats=QuickStatistic.allCases
        let quick=Choices("快速统计",stats.map{"逐列"+$0.title+"（下方）"}+stats.map{"逐行"+$0.title+"（右侧）"}){[weak self] i in
            self?.quickStats(stats[i%stats.count],byColumn:i<stats.count)
        }
        return stack([location,label("ƒx",16),formula,expand,list,sum,quick])
    }
    func expandFormula(){
        let open=(assistant.height?.constant ?? 26)<40
        assistant.height?.constant=open ? 82:26
        if open{window.makeFirstResponder(formula)}
    }
    func showHelp(_ view:NSTextView?=nil){
        assistant.update(view?.string ?? formula.stringValue,sheet.name,view)
        grid.needsDisplay=true
    }
    func insertFunction(_ name:String){
        if field==nil{window.makeFirstResponder(formula)}
        guard let view=field else{return}
        if !view.string.hasPrefix("="){
            view.insertText("="+name+"(",replacementRange:NSRange(location:0,length:view.string.utf16.count))
        }else{
            let n=view.string.utf16.count
            let selected=view.selectedRange()
            let range=selected.length==n ? NSRange(location:n,length:0):selected
            view.insertText(name+"(",replacementRange:range)
        }
        showHelp(view)
    }
    func complete(_ view:NSTextView)->Bool{
        guard view.string.hasPrefix("="),!view.hasMarkedText() else{return false}
        let caret=view.selectedRange().location
        let prefix=(view.string as NSString).substring(to:caret)
        let token=String(prefix.reversed().prefix{$0.isLetter}.reversed())
        guard !token.isEmpty,let f=Functions.help.keys.sorted().first(where:{$0.hasPrefix(token.uppercased())}) else{return false}
        let length=token.utf16.count
        view.insertText(f+"(",replacementRange:NSRange(location:caret-length,length:length))
        showHelp(view);return true
    }
    func beginPick(_ r:Int,_ c:Int)->Bool{
        guard let view=field,!view.hasMarkedText(),view.string.hasPrefix("=") else{return false}
        let sel=view.selectedRange()
        let prefix=(view.string as NSString).substring(to:sel.location).trimmingCharacters(in:.whitespacesAndNewlines)
        guard let last=prefix.last,"=,+-*/(^&<>:!".contains(last),prefix.filter({$0=="\""}).count%2==0 else{return false}
        assistant.picking=(r,c,sel);movePick(r,c);return true
    }
    func movePick(_ row:Int,_ column:Int){
        guard let state=assistant.picking,let view=field,NSMaxRange(state.range)<=view.string.utf16.count else{return}
        let span=Span(state.row,state.col,row,column)
        let ref=(row==state.row && column==state.col) ? span.first:span.ref
        view.insertText(ref,replacementRange:state.range)
        assistant.picking=(state.row,state.col,NSRange(location:state.range.location,length:ref.utf16.count))
        showHelp(view)
    }
    func autoSum(){
        if !state.hidden.isEmpty{_=alert("筛选时请查看可见行统计，或清除筛选后再使用 SUM。");return}
        window.makeFirstResponder(grid);commit()
        let area=grid.area
        var targetRow=area.top,targetCol=area.left,range=area
        func occupied(_ row:Int,_ column:Int)->Bool{
            !(sheet.cells[address(row,column)]?.raw ?? "").isEmpty
        }
        if area.top==area.bottom && area.left==area.right && !occupied(targetRow,targetCol){
            if targetRow>0 && occupied(targetRow-1,targetCol){
                var top=targetRow-1
                while top>0 && occupied(top-1,targetCol){top-=1}
                range=Span(top,targetCol,targetRow-1,targetCol)
            }else if targetCol>0 && occupied(targetRow,targetCol-1){
                var left=targetCol-1
                while left>0 && occupied(targetRow,left-1){left-=1}
                range=Span(targetRow,left,targetRow,targetCol-1)
            }else{insertFunction("SUM");return}
        }else if area.top==area.bottom && area.left != area.right{targetCol=area.right+1}
        else{targetRow=area.bottom+1}
        guard targetRow<100000,targetCol<256,!occupied(targetRow,targetCol),!sheet.geometry.merges.contains(where:{$0.contains(targetRow,targetCol)}) else{
            _=alert("求和位置不可用","请在选区下方或右侧留一个空白、未合并的单元格。");return
        }
        grid.select(targetRow,targetCol)
        formula.stringValue="=SUM("+range.ref+")";commit()
    }
}
