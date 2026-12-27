import AppKit
import Core

final class Welcome:NSView {
    override var isFlipped:Bool{true}
    override var intrinsicContentSize:NSSize{NSSize(width:760,height:166)}
    override func draw(_ dirtyRect:NSRect){
        let shape=NSBezierPath(roundedRect:bounds,xRadius:18,yRadius:18)
        NSGradient(starting:tint("123E35")!,ending:tint("267D63")!)!.draw(in:shape,angle:0)
        func line(_ text:String,_ font:NSFont,_ x:CGFloat,_ y:CGFloat,_ alpha:CGFloat){
            (text as NSString).draw(at:NSPoint(x:x,y:y),withAttributes:[.font:font,.foregroundColor:NSColor.white.withAlphaComponent(alpha)])
        }
        line("K O N G O F F I C E     /     02",.systemFont(ofSize:11,weight:.medium),30,23,0.75)
        line("KongSheets",NSFont(name:"Georgia-Bold",size:41) ?? .boldSystemFont(ofSize:41),28,49,1)
        line("电子表格     ·     教学、研究与日常记录",.systemFont(ofSize:14),30,115,0.91)
        for i in 0..<8 {
            for j in 0..<5 {
                let active=j>=[3,2,4,1,3,2,0,1][i]
                NSColor.white.withAlphaComponent(active ? CGFloat(0.22+0.05*Double(j)):0.065).setFill()
                NSBezierPath(roundedRect:NSRect(x:CGFloat(465+i*34),y:CGFloat(25+j*24),width:30,height:20),xRadius:3,yRadius:3).fill()
            }
        }
    }
}
final class LibraryPage:NSView{override var isFlipped:Bool{true}}
extension App {
    func template(_ grade:Bool){
        var b=Book(),s=Sheet(grade ? "成绩登记":"文献目录")
        let titles=grade ? ["学号","姓名","平时成绩","期末成绩","总评（40/60）"]:["作者","题名","刊物 / 出版社","年份","页码","备注"]
        for (i,t) in titles.enumerated(){
            var c=Cell(t,1);c.fill="216B52";c.ink="FFFFFF";c.size=14
            s.set(address(0,i),c)
        }
        s.geometry.widths=grade ? [0:158,4:170]:[1:280,2:175,5:200]
        s.geometry.heights[0]=40;s.geometry.freezeRow=true
        if grade{s.set("E2",Cell("=C2*0.4+D2*0.6"))}
        b.sheets=[s];start(b,s.name)
    }
}
