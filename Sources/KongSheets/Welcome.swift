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
        line("K O N G O F F I C E     /     05",.systemFont(ofSize:11,weight:.medium),30,23,0.75)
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
