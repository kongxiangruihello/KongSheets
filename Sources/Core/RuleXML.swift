import Foundation

extension DataRule {
    static let palette=["FFDAD6","FFF2BB","D5F2E4","DBEAFE"]
    static var differential:String{
        let styles=palette.map{"<dxf><fill><patternFill><bgColor rgb='FF\($0)'/></patternFill></fill></dxf>"}.joined()
        return "<dxfs count='\(palette.count)'>\(styles)</dxfs>"
    }
    static func encode(_ rules:[DataRule])->String{
        var output="",checks="",count=0
        for (i,r) in rules.enumerated(){
            if let color=r.color,let idx=palette.firstIndex(of:color),let n=r.low{
                output+="<conditionalFormatting sqref='\(r.area.ref)'><cfRule type='cellIs' dxfId='\(idx)' priority='\(i+1)' operator='\(r.op)'><formula>\(n)</formula></cfRule></conditionalFormatting>"
            }else if r.color==nil{
                let kind=r.options.isEmpty ? "decimal":"list"
                let value=r.options.isEmpty ? "<formula1>\(r.low ?? 0)</formula1><formula2>\(r.high ?? 0)</formula2>":"<formula1>&quot;"+xml(r.options.joined(separator:","))+"&quot;</formula1>"
                checks+="<dataValidation type='\(kind)' allowBlank='1' showErrorMessage='1' sqref='\(r.area.ref)'>\(value)</dataValidation>"
                count+=1
            }
        }
        if count>0{output+="<dataValidations count='\(count)'>\(checks)</dataValidations>"}
        return output
    }
    static func decode(_ root:XMLNode,_ colors:[String])->[DataRule]?{
        var result=[DataRule]()
        func span(_ n:XMLNode)->Span?{
            let keys=attribute(n,"sqref").replacingOccurrences(of:"$",with:"").components(separatedBy:":")
            guard keys.count<=2,let (r,c)=pos(keys[0]),let (y,x)=pos(keys.last!),max(r,y)<100000,max(c,x)<256 else{return nil}
            return Span(r,c,y,x)
        }
        for parent in children(root,"conditionalFormatting"){
            guard let area=span(parent) else{continue}
            for n in children(parent,"cfRule"){
                let op=attribute(n,"operator")
                guard attribute(n,"type")=="cellIs",["lessThan","greaterThan","equal","lessThanOrEqual","greaterThanOrEqual"].contains(op),let id=Int(attribute(n,"dxfId")),colors.indices.contains(id),palette.contains(colors[id]),let val=Double(children(n,"formula").first?.stringValue ?? ""),val.isFinite else{continue}
                result.append(DataRule(area,low:val,color:colors[id],op:op))
            }
        }
        for n in children(children(root,"dataValidations").first,"dataValidation"){
            guard let area=span(n),let value=children(n,"formula1").first?.stringValue else{continue}
            let kind=attribute(n,"type")
            if kind=="list",value.first=="\"",value.last=="\"",value.count>2{
                result.append(DataRule(area,options:String(value.dropFirst().dropLast()).components(separatedBy:",")))
            }else if kind=="decimal",["","between"].contains(attribute(n,"operator")),let lo=Double(value),let hi=Double(children(n,"formula2").first?.stringValue ?? ""),lo.isFinite,hi.isFinite{
                result.append(DataRule(area,low:lo,high:hi))
            }
        }
        return result.isEmpty ? nil:result
    }
    static func colors(_ root:XMLNode)->[String]{
        children(children(root,"dxfs").first,"dxf").map{dxf in
            let p=children(children(dxf,"fill").first,"patternFill").first
            return String(attribute(children(p,"bgColor").first,"rgb").suffix(6)).uppercased()
        }
    }
}
extension Sheet {
    var orderedRules:[DataRule]{
        let a=rules ?? []
        return a.filter{$0.color != nil}+a.filter{$0.color==nil}
    }
}
