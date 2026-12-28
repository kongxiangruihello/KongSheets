import AppKit
import Core

struct Indicator{
    let type:String,ratio:Double
    init?(_ sheet:Sheet,_ calc:Calculator,_ r:Int,_ c:Int,_ raw:String){
        guard let x=Double(raw),x.isFinite,let rule=sheet.rules?.first(where:{$0.visual && $0.area.contains(r,c)}) else{return nil}
        type=rule.op;ratio=calc.fraction(x,in:rule.area)
    }
    func draw(_ rect:NSRect)->CGFloat{
        let t=CGFloat(ratio)
        if type=="colorScale"{
            let base=tint("FFEEC4")!,end=tint(t<0.5 ? "F3B8A9":"7AC9AC")!
            (base.blended(withFraction:abs(t-0.5)*2,of:end) ?? base).setFill();rect.fill()
        }else if type=="dataBar"{
            green.withAlphaComponent(0.32).setFill()
            NSRect(x:rect.minX+2,y:rect.minY+3,width:max(0,rect.width-4)*t,height:max(0,rect.height-6)).fill()
        }else{
            let i=ratio<0.33 ? 0:ratio<0.67 ? 1:2
            let size=min(14,rect.height*0.65)
            (["↓","→","↑"][i] as NSString).draw(at:NSPoint(x:rect.minX+3,y:rect.midY-size*0.65),withAttributes:[.font:NSFont.boldSystemFont(ofSize:size),.foregroundColor:tint(["BD4435","B47817","177757"][i])!])
            return size+2
        }
        return 0
    }
}
