import Foundation
private let chartNS="http://schemas.openxmlformats.org/drawingml/2006/chart"
private let drawingNS="http://schemas.openxmlformats.org/drawingml/2006/main"
private let officeRel="http://schemas.openxmlformats.org/officeDocument/2006/relationships"
private let sheetNS="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing"
private let relNS="http://schemas.openxmlformats.org/package/2006/relationships"
extension Plot {
    func chartXML(_ sheet:String,_ data:PlotData?) ->String{
        let a=source,first=a.left+(a.left<a.right ? 1:0),start=a.top+(header ? 1:0)
        let name=xml("'"+sheet.replacingOccurrences(of:"'",with:"''")+"'!")
        func ref(_ c:Int)->String{name+"$"+col(c)+"$"+String(start+1)+":$"+col(c)+"$"+String(a.bottom+1)}
        func cache(_ vs:[String],_ numeric:Bool)->String{
            let type=numeric ? "numCache":"strCache"
            var out="<c:\(type)>"+(numeric ? "<c:formatCode>General</c:formatCode>":"")+"<c:ptCount val='\(vs.count)'/>"
            for (i,v) in vs.enumerated(){out+="<c:pt idx='\(i)'><c:v>\(xml(v))</c:v></c:pt>"}
            return out+"</c:\(type)>"
        }
        func group(_ k:PlotKind,_ columns:[Int])->String{
            var tag="",props=""
            switch k{
            case .column,.bar,.combo:tag="barChart";props="<c:barDir val='\(k == .bar ? "bar":"col")'/><c:grouping val='clustered'/>"
            case .line:tag="lineChart";props="<c:grouping val='standard'/>"
            case .pie:tag="pieChart"
            case .ring:tag="doughnutChart"
            case .area:tag="areaChart";props="<c:grouping val='standard'/>"
            case .scatter:tag="scatterChart";props="<c:scatterStyle val='marker'/>"
            case .radar:tag="radarChart";props="<c:radarStyle val='marker'/>"
            }
            var out="<c:\(tag)>"+props+"<c:varyColors val='\(k.round ? 1:0)'/>"
            for c in columns{
                let j=c-first,color=theme.colors[j%8]
                out+="<c:ser><c:idx val='\(j)'/><c:order val='\(j)'/><c:tx><c:v>\(xml(data?.series[j] ?? col(c)))</c:v></c:tx>"
                let fill="<a:solidFill><a:srgbClr val='\(color)'/></a:solidFill>"
                if k == .line || k == .radar{out+="<c:spPr><a:ln w='25400'>\(fill)</a:ln></c:spPr>"}
                else if k == .scatter{out+="<c:marker><c:symbol val='circle'/><c:size val='6'/><c:spPr>\(fill)</c:spPr></c:marker>"}
                else if !k.round{out+="<c:spPr>\(fill)</c:spPr>"}
                if a.left<a.right{
                    let key=k == .scatter ? "xVal":"cat",t=k == .scatter ? "numRef":"strRef"
                    out+="<c:\(key)><c:\(t)><c:f>\(ref(a.left))</c:f>"+cache(data?.keys ?? [],k == .scatter)+"</c:\(t)></c:\(key)>"
                }
                let key=k == .scatter ? "yVal":"val"
                let nums=data?.values[j].map(number) ?? []
                out+="<c:\(key)><c:numRef><c:f>\(ref(c))</c:f>"+cache(nums,true)+"</c:numRef></c:\(key)></c:ser>"
            }
            if labels{out+="<c:dLbls><c:showVal val='1'/></c:dLbls>"}
            if k == .ring{out+="<c:holeSize val='56'/>"}
            if !k.round{out+="<c:axId val='101'/><c:axId val='102'/>"}
            return out+"</c:\(tag)>"
        }
        var chart="<c:chartSpace xmlns:c='\(chartNS)' xmlns:a='\(drawingNS)'><c:chart><c:title><c:tx><c:rich><a:bodyPr/><a:lstStyle/><a:p><a:r><a:t>\(xml(title))</a:t></a:r></a:p></c:rich></c:tx></c:title><c:plotArea><c:layout/>"
        if kind == .combo && first<a.right{chart+=group(.column,Array(first..<a.right))+group(.line,[a.right])}
        else{chart+=group(kind,Array(first...a.right))}
        if !kind.round{
            for axis in 0...1{
                let tag=axis==0 && kind != .scatter ? "catAx":"valAx"
                let side=(axis==0) != (kind == .bar) ? "b":"l"
                chart+="<c:\(tag)><c:axId val='\(101+axis)'/><c:scaling><c:orientation val='minMax'/></c:scaling><c:axPos val='\(side)'/><c:crossAx val='\(102-axis)'/><c:crosses val='autoZero'/></c:\(tag)>"
            }
        }
        chart+="</c:plotArea>"
        if legend{chart+="<c:legend><c:legendPos val='b'/></c:legend>"}
        return chart+"<c:plotVisOnly val='0'/></c:chart></c:chartSpace>"
    }
}
extension Book{
    func saveDrawings(_ i:Int,_ types:inout String,_ add:(String,String)throws->Void)throws->String{
        guard let plots=sheets[i].charts,!plots.isEmpty else{return ""}
        let id=i+1,drawing="drawing\(id).xml"
        let calc=Calculator(self,i)
        types+="<Override PartName='/xl/drawings/\(drawing)' ContentType='application/vnd.openxmlformats-officedocument.drawing+xml'/>"
        try add("xl/worksheets/_rels/sheet\(id).xml.rels","<Relationships xmlns='\(relNS)'><Relationship Id='drawing' Type='\(officeRel)/drawing' Target='../drawings/\(drawing)'/></Relationships>")
        var rels="<Relationships xmlns='\(relNS)'>"
        var body="<xdr:wsDr xmlns:xdr='\(sheetNS)' xmlns:a='\(drawingNS)' xmlns:c='\(chartNS)' xmlns:r='\(officeRel)'>"
        for (j,p) in plots.enumerated(){
            try p.validate()
            let path="chart\(id)_\(j+1).xml",rid="rId\(j+1)"
            types+="<Override PartName='/xl/charts/\(path)' ContentType='application/vnd.openxmlformats-officedocument.drawingml.chart+xml'/>"
            rels+="<Relationship Id='\(rid)' Type='\(officeRel)/chart' Target='../charts/\(path)'/>"
            try add("xl/charts/"+path,p.chartXML(sheets[i].name,try? p.data(calc)))
            body+="""
            <xdr:absoluteAnchor><xdr:pos x="\(Int(max(0,p.x-52)*9525))" y="\(Int(max(0,p.y-28)*9525))"/><xdr:ext cx="\(Int(p.width*9525))" cy="\(Int(p.height*9525))"/>
            <xdr:graphicFrame macro=""><xdr:nvGraphicFramePr><xdr:cNvPr id="\(j+2)" name="Chart \(j+1)"/><xdr:cNvGraphicFramePr/></xdr:nvGraphicFramePr>
            <xdr:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/></xdr:xfrm><a:graphic><a:graphicData uri="\(chartNS)"><c:chart r:id="\(rid)"/></a:graphicData></a:graphic></xdr:graphicFrame><xdr:clientData/></xdr:absoluteAnchor>
            """
        }
        try add("xl/drawings/"+drawing,body+"</xdr:wsDr>")
        try add("xl/drawings/_rels/"+drawing+".rels",rels+"</Relationships>")
        return "<drawing xmlns:r='\(officeRel)' r:id='drawing'/>"
    }
}
