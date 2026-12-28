import AppKit
import Core

final class Welcome:NSView {
    override var isFlipped:Bool{true}
    override var intrinsicContentSize:NSSize{NSSize(width:760,height:166)}
    override func draw(_ dirtyRect:NSRect){
        let shape=NSBezierPath(roundedRect:bounds,xRadius:18,yRadius:18)
        NSGradient(starting:tint("112F32")!,ending:tint("206758")!)!.draw(in:shape,angle:0)
        func line(_ text:String,_ font:NSFont,_ x:CGFloat,_ y:CGFloat,_ alpha:CGFloat){
            (text as NSString).draw(at:NSPoint(x:x,y:y),withAttributes:[.font:font,.foregroundColor:NSColor.white.withAlphaComponent(alpha)])
        }
        line("K O N G O F F I C E     /     09",.systemFont(ofSize:11,weight:.medium),30,23,0.75)
        line("KongSheets",NSFont(name:"Georgia-Bold",size:41) ?? .boldSystemFont(ofSize:41),28,49,1)
        line("教学记录     /     研究数据     /     统计分析",.systemFont(ofSize:14),30,115,0.91)
        let gold=tint("E4C78D")!
        gold.setFill();NSRect(x:31,y:104,width:42,height:2).fill()
        for i in 0...5{
            NSColor.white.withAlphaComponent(0.13).setFill()
            NSRect(x:410,y:30+i*21,width:320,height:1).fill()
        }
        let values=[35,61,47,74,85,60,76,99,83,104]
        let path=NSBezierPath()
        for (i,n) in values.enumerated(){
            let px=CGFloat(424+i*32),py=CGFloat(140-n)
            NSColor.white.withAlphaComponent(0.14).setFill()
            NSBezierPath(roundedRect:NSRect(x:px-9,y:py,width:18,height:135-py),xRadius:3,yRadius:3).fill()
            let pt=NSPoint(x:px,y:py-5)
            if i==0{path.move(to:pt)}else{path.line(to:pt)}
            gold.setFill();NSBezierPath(ovalIn:NSRect(x:px-3,y:py-8,width:6,height:6)).fill()
        }
        gold.setStroke();path.lineWidth=1.5;path.stroke()
    }
}
final class LibraryPage:NSView{override var isFlipped:Bool{true}}
extension App {
    func chartExample(){
        var b=Book(),s=Sheet("成绩分布示例")
        let rows=[["成绩区间","甲班","乙班"],["60 分以下","2","1"],["60–69 分","5","3"],["70–79 分","10","13"],["80–89 分","16","15"],["90 分以上","7","8"]]
        for (i,row) in rows.enumerated(){
            for (j,str) in row.enumerated(){
                var v=Cell(str)
                if i==0{v.style=1;v.fill="216B52";v.ink="FFFFFF"}
                else if i%2==1{v.fill="EDF6F2"}
                s.set(address(i,j),v)
            }
        }
        s.set("A8",Cell("合计",5));s.set("B8",Cell("=SUM(B2:B6)",5));s.set("C8",Cell("=SUM(C2:C6)",5))
        s.set("A10",Cell("模拟数据",1));s.set("A11",Cell("试着修改 B2 的人数"))
        s.set("A12",Cell("双击图表修改标题"));s.set("A13",Cell("右键编辑或导出"))
        s.geometry.widths=[0:164,1:70,2:70];s.geometry.heights[0]=36
        var plot=Plot(Span(0,0,5,2),.column,"两班成绩分布（示例）")
        plot.labels=true;plot.x=380;plot.y=46;plot.width=510;plot.height=326
        s.charts=[plot];b.sheets=[s];start(b,s.name)
    }
}
