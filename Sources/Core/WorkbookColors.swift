import Foundation

// SpreadsheetML theme order differs from the order of children in clrScheme.
struct WorkbookColors {
    private var theme=[Int:String]()
    init(_ root:XMLNode?=nil) {
        let scheme=children(children(root,"themeElements").first,"clrScheme").first
        let keys=["lt1","dk1","lt2","dk2","accent1","accent2","accent3","accent4","accent5","accent6","hlink","folHlink"]
        for (i,key) in keys.enumerated(){
            let node=children(scheme,key).first
            let rgb=attribute(children(node,"srgbClr").first,"val")
            theme[i]=Self.hex(rgb.isEmpty ? attribute(children(node,"sysClr").first,"lastClr"):rgb)
        }
    }
    static func hex(_ text:String)->String?{
        guard [6,8].contains(text.utf8.count),text.utf8.allSatisfy({(48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)}) else{return nil}
        return String(text.suffix(6)).uppercased()
    }
    func resolve(_ node:XMLNode?)->String?{
        let base=Self.hex(attribute(node,"rgb")) ?? Int(attribute(node,"theme")).flatMap{theme[$0]}
        guard let base,let n=Int(base,radix:16) else{return nil}
        guard let tint=Double(attribute(node,"tint")),(-1...1).contains(tint),tint != 0 else{return base}
        // Scale HSL luminance while preserving hue and saturation.
        let channels=[n>>16,(n>>8)&255,n&255].map{Double($0)/255}
        let l=(channels.max()!+channels.min()!)/2
        let target=tint<0 ? l*(1+tint):l+(1-l)*tint
        let scale=(l==0 || l==1) ? 0:min(target,1-target)/min(l,1-l)
        return channels.map{v in
            let x=Int(((target+(v-l)*scale)*255).rounded())
            return String(format:"%02X",max(0,min(255,x)))
        }.joined()
    }
}
