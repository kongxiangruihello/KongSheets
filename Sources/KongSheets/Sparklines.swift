import AppKit
import Core

extension Sparkline{
    func draw(_ rect:NSRect,_ calc:Calculator){
        let frame=rect.insetBy(dx:5,dy:4)
        guard frame.width>0,frame.height>0 else{return}
        guard let points=values(calc) else{
            ("—" as NSString).draw(at:frame.origin,withAttributes:[.foregroundColor:NSColor.gray]);return
        }
        var low=points.min()!,high=points.max()!
        if bars{low=min(0,low);high=max(0,high)}
        let step=frame.width/CGFloat(bars ? points.count:points.count-1)
        func y(_ n:Double)->CGFloat{high==low ? frame.midY:frame.maxY-(n-low)/(high-low)*frame.height}
        let line=NSBezierPath()
        for (i,n) in points.enumerated(){
            let pt=NSPoint(x:frame.minX+CGFloat(i)*step,y:y(n))
            let last=i==points.count-1
            if bars{
                (last ? NSColor.systemOrange:green).setFill()
                NSRect(x:pt.x+step*0.1,y:min(y(0),pt.y),width:step*0.8,height:abs(pt.y-y(0))).fill()
            }else{
                if i==0{line.move(to:pt)}else{line.line(to:pt)}
                if last{
                    green.setStroke();line.lineWidth=1.6;line.stroke()
                    NSColor.systemOrange.setFill();NSBezierPath(ovalIn:NSRect(x:pt.x-2,y:pt.y-2,width:4,height:4)).fill()
                }
            }
        }
    }
}
extension Editor{
    func sparkline(_ remove:Bool){
        let src=grid.area
        if remove{
            modify{s in
                let rest=s.sparks?.filter{key,_ in
                    guard let (r,c)=pos(key) else{return true}
                    return !src.contains(r,c)
                }
                s.sparks=rest?.isEmpty==true ? nil:rest
            }
            return
        }
        guard state.hidden.isEmpty,sheet.geometry.hiddenRows.isEmpty,sheet.geometry.hiddenCols.isEmpty,grid.extra.isEmpty else{_=alert("请显示所有行列并选中连续的数值区域");return}
        let orientation=popup(["每行一图，向下排列","每列一图，向右排列"],src.left==src.right ? 1:0)
        let chart=popup(["折线","柱状"]),destination=entry("左上角单元格")
        destination.stringValue=address(src.top,src.right+1)
        guard dialog("迷你图 · "+src.ref,"选区不含表头。请指定空白的起始单元格，图形会跟随数值更新。",[orientation,chart,destination],"插入")==0 else{return}
        guard let (r,c)=pos(destination.stringValue.uppercased()) else{_=alert("请输入单元格地址");return}
        modify{try $0.addSparks(src,at:r,c,byRow:orientation.indexOfSelectedItem==0,bars:chart.indexOfSelectedItem==1,self.calc)}
    }
}
