import AppKit
import Core

extension Cell{
    func multiline(_ text:String)->Bool{
        wrap==true || text.rangeOfCharacter(from:.newlines) != nil
    }
    func gridFont(_ size:CGFloat)->NSFont{
        var font=face.flatMap{NSFont(name:$0,size:size)} ?? NSFont.systemFont(ofSize:size)
        if style&1==1{font=NSFontManager.shared.convert(font,toHaveTrait:.boldFontMask)}
        if style&2==2{font=NSFontManager.shared.convert(font,toHaveTrait:.italicFontMask)}
        return font
    }
    func measuredHeight(_ value:String,width:CGFloat,printing:Bool)->Int{
        let scale:CGFloat=printing ? 0.75:1
        let size=CGFloat(self.size ?? 12)*(printing ? 0.8:1)
        let para=NSMutableParagraphStyle()
        para.lineBreakMode = .byCharWrapping
        if !printing,let indent=indent{para.firstLineHeadIndent=CGFloat(indent)*size}
        let text=attributed(value,gridFont(size),.labelColor,para)
        let available=max(1,width*scale-(printing ? 6:10))
        let bounds=text.boundingRect(with:NSSize(width:available,height:CGFloat.greatestFiniteMagnitude),options:[.usesLineFragmentOrigin,.usesFontLeading])
        return Int(ceil((bounds.height+6)/scale))
    }
}

// Derived heights are display-only. Retain the saved row height as a minimum.
struct TextRows{
    private var candidates=[String:(Int,Int)]()
    private var measured=[String:Int]()
    private var previous:Layout?
    private var formulaRows=false
    mutating func layout(_ sheet:Sheet,_ calc:Calculator,changed:String?=nil,printing:Bool=false)->Layout{
        var l=sheet.geometry
        if let key=changed{
            if candidates[key]==nil,!formulaRows,let cached=previous{
                if let cell=sheet.cells[key]{
                    if !cell.multiline(cell.raw){return cached}
                }else{return cached}
            }
            candidates[key]=nil;measured[key]=nil
            if let cell=sheet.cells[key],cell.multiline(cell.raw){candidates[key]=pos(key)}
        }else{
            candidates.removeAll();measured.removeAll();formulaRows=false
            for (key,cell) in sheet.cells where cell.wrap==true || cell.raw.utf8.contains(10) || cell.raw.utf8.contains(13) || cell.raw.utf8.contains(0xe2) && cell.multiline(cell.raw){
                candidates[key]=pos(key)
            }
        }
        for (key,(r,c)) in candidates{
            guard let cell=sheet.cells[key] else{continue}
            if cell.raw.hasPrefix("="){formulaRows=true}
            let area=l.merges.first{$0.contains(r,c)} ?? Span(r,c,r,c)
            guard area.top==r,area.left==c else{continue}
            let height:Int
            if let old=measured[key],!cell.raw.hasPrefix("="){height=old}
            else{
                let width=(area.left...area.right).reduce(0){$0+(l.hiddenCols.contains($1) ? 0:(l.widths[$1] ?? 120))}
                guard width>0 else{continue}
                let raw=calc.display(key)
                let icon=Indicator(sheet,calc,r,c,raw)?.type=="iconSet" ? 16:0
                height=cell.measuredHeight(cell.formatted(raw),width:CGFloat(width-icon),printing:printing)
                measured[key]=height
            }
            let rows=(area.top...area.bottom).filter{!l.hiddenRows.contains($0)}
            guard let last=rows.last else{continue}
            let available=rows.reduce(0){$0+(l.heights[$1] ?? 28)}
            if height>available{l.heights[last]=(l.heights[last] ?? 28)+height-available}
        }
        previous=l
        return l
    }
}
