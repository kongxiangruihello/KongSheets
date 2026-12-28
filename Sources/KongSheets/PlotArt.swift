import AppKit
import Core

private func esc(_ text:String)->String{
    text.replacingOccurrences(of:"&",with:"&amp;").replacingOccurrences(of:"<",with:"&lt;").replacingOccurrences(of:">",with:"&gt;")
}
private func tick(_ x:Double)->String{String(format:"%.5g",x==0 ? 0:x)}
private typealias Point=NSPoint

// One set of logical drawing operations for screen, print and vector export.
final class PlotArt {
    let plot:Plot,data:PlotData,w:Double,h:Double,vector:Bool
    private var svg=""
    private let dark="17332F",muted="536963",rule="D8E2DE"
    private lazy var palette=plot.colors
    init(_ p:Plot,_ d:PlotData,svg:Bool=false){
        plot=p;data=d;vector=svg
        let scale=min(p.width/720,p.height/430)
        w=p.width/scale;h=p.height/scale
    }
    private func path(_ points:[Point],_ color:String,_ width:Double=1,fill:Bool=false,alpha:Double=1){
        guard let first=points.first else{return}
        if vector{
            let coords=points.map{"\($0.x),\($0.y)"}.joined(separator:" ")
            let tag=fill ? "polygon":"polyline"
            let style=fill ? "fill='#\(color)'":"fill='none' stroke='#\(color)' stroke-width='\(width)' stroke-linejoin='round'"
            svg+="<\(tag) points='\(coords)' \(style) opacity='\(alpha)'/>"
        }else{
            let p=NSBezierPath();p.move(to:first)
            for x in points.dropFirst(){p.line(to:x)}
            p.lineWidth=width;p.lineJoinStyle = .round
            (tint(color) ?? .black).withAlphaComponent(alpha).set()
            if fill{p.close();p.fill()}else{p.stroke()}
        }
    }
    private func rect(_ x:Double,_ y:Double,_ dx:Double,_ dy:Double,_ color:String){
        if vector{svg+="<rect x='\(x)' y='\(y)' width='\(dx)' height='\(dy)' fill='#\(color)'/>"}
        else{tint(color)?.setFill();NSRect(x:x,y:y,width:dx,height:dy).fill()}
    }
    private func dot(_ p:Point,_ r:Double,_ color:String){
        if vector{svg+="<circle cx='\(p.x)' cy='\(p.y)' r='\(r)' fill='#\(color)'/>"}
        else{tint(color)?.setFill();NSBezierPath(ovalIn:NSRect(x:p.x-r,y:p.y-r,width:2*r,height:2*r)).fill()}
    }
    private func text(_ s:String,_ x:Double,_ y:Double,_ size:Double=13,_ align:Int=0,_ limit:Double=130,_ ink:String?=nil){
        let hex=ink ?? muted
        let font=NSFont.systemFont(ofSize:size,weight:size>19 ? .semibold:.regular)
        let attr:[NSAttributedString.Key:Any]=[.font:font,.foregroundColor:tint(hex) ?? .black]
        var value=String(s.prefix(100)).replacingOccurrences(of:"\n",with:" ")
        if (value as NSString).size(withAttributes:attr).width>limit{
            while !value.isEmpty && ((value+"…") as NSString).size(withAttributes:attr).width>limit{value.removeLast()}
            value+="…"
        }
        let sz=(value as NSString).size(withAttributes:attr)
        let left=x-(align==0 ? sz.width/2:align<0 ? 0:sz.width)
        if vector{svg+="<text x='\(left)' y='\(y+size*0.34)' font-family='Helvetica, PingFang SC, sans-serif' font-size='\(size)' font-weight='\(size>19 ? 600:400)' fill='#\(hex)'>\(esc(value))</text>"}
        else{(value as NSString).draw(at:Point(x:left,y:y-sz.height/2),withAttributes:attr)}
    }
    func render()->String{
        if vector{svg="<svg xmlns='http://www.w3.org/2000/svg' width='\(plot.width)' height='\(plot.height)' viewBox='0 0 \(w) \(h)'><title>\(esc(plot.title))</title>"}
        rect(0,0,w,h,"FFFFFF")
        rect(28,22,5,24,palette[0]);text(plot.title,45,34,23,-1,w-78,dark)
        path([Point(x:28,y:63),Point(x:w-28,y:63)],rule)
        if plot.kind.round{pie()}
        else{
            let count=data.series.count
            let above=plot.legend && plot.legendTop==true && plot.kind != .radar
            let footer=plot.legend && !above ? (count>4 ? 79.0:53.0):14.0
            if plot.legend{
                let n=min(count,4),step=(w-76)/Double(n)
                for (j,name) in data.series.enumerated(){
                    let x=40+Double(j%4)*step,y=(above ? 84:h-footer+23)+Double(j/4)*25
                    rect(x,y-5,14,10,palette[j]);text(name,x+22,y,14,-1,step-32,dark)
                }
            }
            if plot.kind == .radar{radar(h-footer)}else{cartesian(h-footer)}
        }
        return vector ? svg+"</svg>":""
    }
    private func pie(){
        let vals=data.values[0],total=vals.reduce(0,+)
        let show=plot.legend || plot.labels
        let center=Point(x:w*(show ? 0.31:0.5),y:(h+64)/2)
        let radius=min((h-108)/2,w*(show ? 0.26:0.43))
        let inner=plot.kind == .ring ? radius*0.56:0
        var angle = -Double.pi/2
        let step=min(31,(h-92)/Double(vals.count))
        for (i,v) in vals.enumerated(){
            let color=palette[i%8],sweep=v/total*2*Double.pi
            let num=max(2,Int(ceil(sweep*60)))
            func point(_ j:Int,_ r:Double)->Point{
                let a=angle+sweep*Double(j)/Double(num)
                return Point(x:center.x+r*cos(a),y:center.y+r*sin(a))
            }
            if v>0{
                let shape=(0...num).map{point($0,radius)}+(0...num).reversed().map{point($0,inner)}
                path(shape,color,fill:true);path([point(0,inner),point(0,radius)],"FFFFFF",1.4)
            }
            if show{
                let x=w*0.61,y=center.y+(Double(i)-Double(vals.count-1)/2)*step
                dot(Point(x:x,y:y),5,color)
                let suffix=(plot.labels ? tick(v)+" · ":"")+String(format:"%.1f%%",v/total*100)
                text(data.keys[i],x+13,y,13,-1,w-x-(plot.labels ? 162:104),dark)
                text(suffix,w-32,y,13,1,plot.labels ? 118:65)
            }
            angle+=sweep
        }
        if inner>0{text("合计",center.x,center.y-14);text(tick(total),center.x,center.y+10,21,0,inner*1.7,dark)}
    }
    private func radar(_ end:Double){
        let nc=data.keys.count,cx=w/2,cy=(end+63)/2,radius=(end-145)/2
        let maximum=max(1e-100,data.values.flatMap{$0}.max() ?? 1)
        func point(_ i:Int,_ radius:Double)->Point{
            let angle=2*Double.pi*Double(i)/Double(nc)-Double.pi/2
            return Point(x:cx+cos(angle)*radius,y:cy+sin(angle)*radius)
        }
        for i in 1...4{path((0...nc).map{point($0,radius*Double(i)/4)},rule)}
        for i in data.keys.indices{
            path([Point(x:cx,y:cy),point(i,radius)],rule)
            let pt=point(i,radius+22)
            text(data.keys[i],pt.x,pt.y,12,abs(pt.x-cx)<5 ? 0:pt.x<cx ? 1:-1,100)
        }
        text("0 – "+tick(maximum),30,86,12,-1)
        for (j,series) in data.values.enumerated(){
            let pts=series.enumerated().map{point($0.offset,radius*$0.element/maximum)}
            path(pts,palette[j],fill:true,alpha:0.10)
            path(pts+[pts[0]],palette[j],2.4)
            for (i,p) in pts.enumerated(){dot(p,3.5,palette[j]);if plot.labels{text(tick(series[i]),p.x,p.y-10,11,0,70,dark)}}
        }
    }
    private func cartesian(_ end:Double){
        let k=plot.kind,horizontal=k == .bar,scatter=k == .scatter
        let count=data.keys.count,series=data.series.count
        let above=plot.legend && plot.legendTop==true ? (series>4 ? 52.0:27.0):0
        let fit=plot.trend==true ? data.fit(k):nil
        let note=fit==nil ? 0.0:24.0
        let left=horizontal ? 130.0:92.0,right=w-47,top=105.0+above+note+(fit != nil && plot.yTitle != nil ? 22.0:0.0)
        let bottom=end-(plot.xTitle==nil ? 42.0:59.0)
        if let fit=fit{text(data.series[0]+"   ·   "+fit.summary,32,80+above,13,-1,w-60,palette[0])}
        if let title=plot.xTitle{text(title,(left+right)/2,bottom+44,14,0,w-110,dark)}
        if let title=plot.yTitle{text(title,32,top-24,13,-1,w-65,dark)}
        let values=data.stack(k == .percent)
        let dx=right-left,dy=bottom-top
        var vs=values.flatMap{$0}
        if k.stackedBars{
            vs=[]
            for i in data.keys.indices{
                vs.append(values.reduce(0.0){$0+max(0,$1[i])})
                vs.append(values.reduce(0.0){$0+min(0,$1[i])})
            }
        }
        if let fit=fit{vs += [fit.prediction(fit.low),fit.prediction(fit.high)]}
        let lo=plot.valueScale?.lower ?? min(0,vs.min() ?? 0)
        var hi=plot.valueScale?.upper ?? max(0,vs.max() ?? 0)
        if k == .percent{hi=100}
        if hi==lo{hi=1}
        let axis=horizontal ? dx:dy
        func scaled(_ v:Double)->Double{(v-lo)/(hi-lo)*axis}
        let zero=min(hi,max(0,lo))
        let base=horizontal ? left+scaled(zero):bottom-scaled(zero)
        let step=(horizontal ? dy:dx)/Double(count)
        var xs=[Double](),xmin=0.0,xmax=1.0
        if scatter{
            xs=data.keys.compactMap{Double($0)}
            xmin=xs.min()!;xmax=xs.max()!
            if xmin==xmax{let pad=max(1,abs(xmin)*0.1);xmin-=pad;xmax+=pad}
        }
        let divisions=plot.valueScale?.divisions ?? 4
        for i in 0...divisions{
            let fraction=Double(i)/Double(divisions),n=lo+(hi-lo)*fraction
            if horizontal{
                let x=left+dx*fraction
                if plot.hideGrid != true{path([Point(x:x,y:top),Point(x:x,y:bottom)],rule)}
                text(tick(n),x,bottom+20)
            }else{
                let y=bottom-dy*fraction
                if plot.hideGrid != true{path([Point(x:left,y:y),Point(x:right,y:y)],rule)}
                text(tick(n)+(k == .percent ? "%":""),left-12,y,13,1,77)

            }
        }
        if scatter{for i in 0...4{
            let f=Double(i)/4
            text(tick(xmin+(xmax-xmin)*f),left+dx*f,bottom+20)
        }}
        if horizontal{path([Point(x:base,y:top),Point(x:base,y:bottom)],muted)}
        else{path([Point(x:left,y:base),Point(x:right,y:base)],muted)}
        let every=max(1,Int(ceil((horizontal ? 18:64)/step)))
        if !scatter{
            for i in stride(from:0,to:count,by:every){
                let center=step*(Double(i)+0.5)
                if horizontal{text(data.keys[i],left-12,top+center,13,1,106)}
                else{text(data.keys[i],left+center,bottom+21,13,0,min(125,step*Double(every)-4))}
            }
        }
        if k.stackedBars{
            for i in data.keys.indices{
                var plus=0.0,minus=0.0
                let x=left+(Double(i)+0.5)*step
                for j in values.indices{
                    let value=values[j][i],start=value<0 ? minus:plus
                    if value<0{minus+=value}else{plus+=value}
                    let y=bottom-scaled(start),z=bottom-scaled(start+value)
                    rect(x-step*0.34,min(y,z),step*0.68,abs(y-z),palette[j])
                    if plot.labels && abs(y-z)>16 && step>48{
                        let label=tick(value)+(k == .percent ? "%":"")
                        rect(x-0.30*step,(y+z)/2-7,step*0.60,14,"FFFFFF")
                        text(label,x,(y+z)/2,11,0,step*0.58,dark)
                    }
                }
            }
            return
        }
        if let fit=fit{
            let x0=scatter ? left:left+step/2,x1=scatter ? right:right-step/2
            let y0=bottom-scaled(fit.prediction(fit.low)),y1=bottom-scaled(fit.prediction(fit.high))
            for i in stride(from:0,to:100,by:2){
                let t=Double(i)/100,u=t+0.014
                path([Point(x:x0+(x1-x0)*t,y:y0+(y1-y0)*t),Point(x:x0+(x1-x0)*u,y:y0+(y1-y0)*u)],palette[0],2)
            }
        }
        let bars=k == .combo ? series-1:series
        for (j,vals) in data.values.enumerated(){
            let color=palette[j]
            let isBar=horizontal || k == .column || (k == .combo && j<bars)
            var pts=[Point]()
            for (i,v) in vals.enumerated(){
                let center=(Double(i)+0.5)*step
                let unit=step*0.76/Double(max(1,bars))
                let shift=isBar ? (Double(j)-Double(bars-1)/2)*unit:0
                let x=scatter ? left+dx*((xs[i]-xmin)/(xmax-xmin)):left+center+shift
                let pt=horizontal ? Point(x:left+scaled(v),y:top+center+shift):Point(x:x,y:bottom-scaled(v))
                pts.append(pt)
                if isBar{
                    if horizontal{rect(min(pt.x,base),pt.y-unit*0.43,abs(pt.x-base),unit*0.86,color)}
                    else{let width=plot.histogram==true && k == .column && bars==1 ? step:unit*0.86;rect(pt.x-width/2,min(pt.y,base),width,abs(pt.y-base),color)}
                }
            }
            if !isBar{
                if k == .area{
                    let shape=[Point(x:pts[0].x,y:base)]+pts+[Point(x:pts.last!.x,y:base)]
                    path(shape,color,fill:true,alpha:0.22)
                }
                if !scatter || plot.connectScatter==true{path(pts,color,2.6)}
                if (scatter && plot.connectScatter != true) || (!scatter && count<45){for p in pts{dot(p,4.0,color)}}
            }
            if plot.labels && count*series<=50{
                for (i,p) in pts.enumerated(){
                    if horizontal{text(tick(vals[i]),p.x+(vals[i]<0 ? -6:6),p.y,11,vals[i]<0 ? 1:-1,40,dark)}
                    else{text(tick(vals[i]),p.x,p.y+(vals[i]<0 ? 11:-11),11,0,65,dark)}
                }
            }
        }
    }
}
