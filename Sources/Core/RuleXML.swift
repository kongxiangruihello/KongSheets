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
            if r.visual{
                output+="<conditionalFormatting sqref='\(r.area.ref)'><cfRule type='\(r.op)' priority='\(i+1)'>\(r.visualXML)</cfRule></conditionalFormatting>"
            }else if let color=r.color,let idx=palette.firstIndex(of:color),let n=r.low{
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
        func span(_ ref:String)->Span?{
            let keys=ref.replacingOccurrences(of:"$",with:"").components(separatedBy:":")
            guard keys.count<=2,let (r,c)=pos(keys[0]),let (y,x)=pos(keys.last!),max(r,y)<100000,max(c,x)<256 else{return nil}
            return Span(r,c,y,x)
        }
        for parent in children(root,"conditionalFormatting"){
            for ref in attribute(parent,"sqref").split(whereSeparator:{$0.isWhitespace}){
            guard let area=span(String(ref)) else{continue}
            for n in children(parent,"cfRule"){
                if let i=visuals.firstIndex(of:attribute(n,"type")){result.append(visualRule(area,i));continue}
                let op=attribute(n,"operator")
                guard attribute(n,"type")=="cellIs",["lessThan","greaterThan","equal","lessThanOrEqual","greaterThanOrEqual"].contains(op),let id=Int(attribute(n,"dxfId")),colors.indices.contains(id),palette.contains(colors[id]),let val=Double(children(n,"formula").first?.stringValue ?? ""),val.isFinite else{continue}
                result.append(DataRule(area,low:val,color:colors[id],op:op))
            }
        }
        }
        for n in children(children(root,"dataValidations").first,"dataValidation"){
            for ref in attribute(n,"sqref").split(whereSeparator:{$0.isWhitespace}){
            guard let area=span(String(ref)),let value=children(n,"formula1").first?.stringValue else{continue}
            let kind=attribute(n,"type")
            if kind=="list",value.first=="\"",value.last=="\"",value.count>2{
                result.append(DataRule(area,options:String(value.dropFirst().dropLast()).components(separatedBy:",")))
            }else if kind=="decimal",["","between"].contains(attribute(n,"operator")),let lo=Double(value),let hi=Double(children(n,"formula2").first?.stringValue ?? ""),lo.isFinite,hi.isFinite{
                result.append(DataRule(area,low:lo,high:hi))
            }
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

public extension DataRule{
    static let visuals=["colorScale","dataBar","iconSet"]
    var visual:Bool{Self.visuals.contains(op)}
    static func visualRule(_ area:Span,_ i:Int)->DataRule{DataRule(area,color:"176856",op:visuals[i])}
}
extension DataRule{
    var visualXML:String{
        switch op{
        case "colorScale":return "<colorScale><cfvo type='min'/><cfvo type='percent' val='50'/><cfvo type='max'/><color rgb='FFF3B8A9'/><color rgb='FFFFEEC4'/><color rgb='FF7AC9AC'/></colorScale>"
        case "dataBar":return "<dataBar minLength='0' maxLength='100'><cfvo type='min'/><cfvo type='max'/><color rgb='FF4EAB91'/></dataBar>"
        default:return "<iconSet iconSet='3Arrows'><cfvo type='percent' val='0'/><cfvo type='percent' val='33'/><cfvo type='percent' val='67'/></iconSet>"
        }
    }
}
