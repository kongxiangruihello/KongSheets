import AppKit
import Core
let green=NSColor(srgbRed:0.10,green:0.43,blue:0.32,alpha:1)
final class Grid:NSView {
    weak var owner:Editor!
    var r=0,c=0,y=0,x=0
    var rows:ClosedRange<Int>{min(r,y)...max(r,y)}
    var cols:ClosedRange<Int>{min(c,x)...max(c,x)}
    var key:String{address(r,c)}
    var width:CGFloat=120
    let height:CGFloat=26
    override var isFlipped:Bool{true}
    override var acceptsFirstResponder:Bool{true}
    func rect(_ row:Int,_ column:Int)->NSRect {
        NSRect(x:52+CGFloat(column)*width,y:height*CGFloat(row+1),width:width,height:height)
    }
    func resizeGrid(){setFrameSize(NSSize(width:52+width*256,height:height*100001))}
    func select(_ row:Int,_ column:Int,_ extend:Bool=false){
        y=max(0,min(row,99999));x=max(0,min(column,255))
        if !extend{r=y;c=x}
        scrollToVisible(rect(y,x));needsDisplay=true;owner.info()
    }
    override func draw(_ dirtyRect:NSRect){
        NSColor.textBackgroundColor.setFill();dirtyRect.fill()
        let v=visibleRect
        let start=max(0,Int(v.minY/height)-1),end=min(99999,Int(v.maxY/height))
        let first=max(0,Int((v.minX-52)/width)),last=min(255,Int(v.maxX/width))
        func paint(_ box:NSRect,_ value:String,_ style:Int,_ selected:Bool,_ header:Bool){
            if header || selected || style&4 != 0 {
                (selected ? green.withAlphaComponent(0.18):header ? NSColor.windowBackgroundColor:green.withAlphaComponent(0.10)).setFill();box.fill()
            }
            NSColor.gridColor.setStroke();NSBezierPath(rect:box).stroke()
            let p=NSMutableParagraphStyle();p.lineBreakMode = .byTruncatingTail
            p.alignment=header ? .center:Double(value) != nil ? .right:.left
            var font=NSFont.systemFont(ofSize:header ? 11:13,weight:style&1==1 ? .bold:.regular)
            if style&2==2{font=NSFontManager.shared.convert(font,toHaveTrait:.italicFontMask)}
            (value as NSString).draw(in:box.insetBy(dx:6,dy:4),withAttributes:[.font:font,.foregroundColor:header ? NSColor.secondaryLabelColor:NSColor.labelColor,.paragraphStyle:p])
        }
        guard start<=end,first<=last else{return}
        for row in start...end {
            for column in first...last {
                let k=address(row,column)
                paint(rect(row,column),owner.calc.display(k),owner.sheet.cells[k]?.style ?? 0,rows.contains(row) && cols.contains(column),false)
            }
        }
        green.setStroke();let outline=NSBezierPath(rect:rect(rows.lowerBound,cols.lowerBound).union(rect(rows.upperBound,cols.upperBound)));outline.lineWidth=2;outline.stroke()
        for row in start...end{var b=rect(row,0);b.origin.x=v.minX;b.size.width=52;paint(b,String(row+1),0,rows.contains(row),true)}
        for column in first...last{var b=rect(0,column);b.origin.y=v.minY;paint(b,col(column),0,cols.contains(column),true)}
        paint(NSRect(x:v.minX,y:v.minY,width:52,height:height),"",0,false,true)
    }
    override func mouseDown(with e:NSEvent){
        owner.commit();window?.makeFirstResponder(self)
        let p=convert(e.locationInWindow,from:nil)
        if p.x<visibleRect.minX+52 || p.y<visibleRect.minY+height{return}
        select(Int(p.y/height)-1,Int((p.x-52)/width),e.modifierFlags.contains(.shift))
        if e.clickCount==2{owner.edit(nil)}
    }
    override func mouseDragged(with e:NSEvent){
        let p=convert(e.locationInWindow,from:nil)
        select(Int(p.y/height)-1,Int((p.x-52)/width),true)
    }
    override func keyDown(with e:NSEvent){
        let ext=e.modifierFlags.contains(.shift)
        switch e.keyCode {
        case 123:select(y,x-1,ext)
        case 124:select(y,x+1,ext)
        case 125:select(y+1,x,ext)
        case 126:select(y-1,x,ext)
        case 48:select(r,c+(ext ? -1:1))
        case 36,76:owner.edit(nil)
        case 51,117:owner.clear()
        default:
            if !e.modifierFlags.contains(.command),let s=e.characters,!s.isEmpty,s.first?.isNewline==false{owner.edit("");if let field=owner.formula.currentEditor(){field.keyDown(with:e)}}
            else{super.keyDown(with:e)}
        }
    }
    @objc func copy(_ sender:Any?){owner.copyCells()}
    @objc func paste(_ sender:Any?){owner.pasteCells()}
    @objc func cut(_ sender:Any?){if owner.copyCells(){owner.clear()}}
}
