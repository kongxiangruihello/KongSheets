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
            case .stacked,.percent:tag="barChart";props="<c:barDir val='col'/><c:grouping val='\(k == .stacked ? "stacked":"percentStacked")'/>"
            case .line:tag="lineChart";props="<c:grouping val='standard'/>"
            case .pie:tag="pieChart"
            case .ring:tag="doughnutChart"
            case .area:tag="areaChart";props="<c:grouping val='standard'/>"
            case .scatter:tag="scatterChart";props=connectScatter==true ? "<c:scatterStyle val='line'/>":"<c:scatterStyle val='marker'/>"
            case .radar:tag="radarChart";props="<c:radarStyle val='marker'/>"
            }
            var out="<c:\(tag)>"+props+"<c:varyColors val='\(k.round ? 1:0)'/>"
            for c in columns{
                let j=c-first,color=colors[j%8]
                out+="<c:ser><c:idx val='\(j)'/><c:order val='\(j)'/><c:tx><c:v>\(xml(data?.series[j] ?? col(c)))</c:v></c:tx>"
                let fill="<a:solidFill><a:srgbClr val='\(color)'/></a:solidFill>"
                if k == .line || k == .radar{out+="<c:spPr><a:ln w='25400'>\(fill)</a:ln></c:spPr>"}
                else if k == .scatter && connectScatter==true{out+="<c:spPr><a:ln w='25400'>\(fill)</a:ln></c:spPr><c:marker><c:symbol val='none'/></c:marker>"}
                else if k == .scatter{out+="<c:marker><c:symbol val='circle'/><c:size val='6'/><c:spPr>\(fill)</c:spPr></c:marker>"}
                else if !k.round{out+="<c:spPr>\(fill)</c:spPr>"}
                if k.round,let data{
                    for i in data.keys.indices{
                        out+="<c:dPt><c:idx val='\(i)'/><c:spPr><a:solidFill><a:srgbClr val='\(colors[i%8])'/></a:solidFill></c:spPr></c:dPt>"
                    }
                }
                if j==0 && trend==true && kind.supportsTrend{
                    out+="<c:trendline><c:trendlineType val='linear'/><c:dispRSqr val='1'/><c:dispEq val='1'/></c:trendline>"
                }
                if a.left<a.right{
                    let key=k == .scatter ? "xVal":"cat",t=k == .scatter ? "numRef":"strRef"
                    out+="<c:\(key)><c:\(t)><c:f>\(ref(a.left))</c:f>"+cache(data?.keys ?? [],k == .scatter)+"</c:\(t)></c:\(key)>"
                }
                let key=k == .scatter ? "yVal":"val"
                let nums=data?.values[j].map(number) ?? []
                out+="<c:\(key)><c:numRef><c:f>\(ref(c))</c:f>"+cache(nums,true)+"</c:numRef></c:\(key)></c:ser>"
            }
            if labels{out+="<c:dLbls><c:showVal val='1'/></c:dLbls>"}
            if k == .column && histogram==true{out+="<c:gapWidth val='0'/>"}
            if k.stackedBars{out+="<c:overlap val='100'/>"}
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
                let caption=(side=="b" ? xTitle:yTitle) ?? ""
                var extras=axis==1 && hideGrid != true ? "<c:majorGridlines/>":""
                if !caption.isEmpty{extras+="<c:title><c:tx><c:rich><a:bodyPr/><a:lstStyle/><a:p><a:r><a:t>\(xml(caption))</a:t></a:r></a:p></c:rich></c:tx></c:title>"}
                let bounds=axis==1 ? valueScale.map{"<c:max val='\($0.upper)'/><c:min val='\($0.lower)'/>"} ?? "":""
                let ticks=axis==1 ? valueScale.map{"<c:majorUnit val='\($0.interval)'/>"} ?? "":""
                chart+="<c:\(tag)><c:axId val='\(101+axis)'/><c:scaling><c:orientation val='minMax'/>\(bounds)</c:scaling><c:axPos val='\(side)'/>\(extras)<c:crossAx val='\(102-axis)'/><c:crosses val='autoZero'/>\(ticks)</c:\(tag)>"
            }
        }
        chart+="</c:plotArea>"
        if legend{chart+="<c:legend><c:legendPos val='\(legendTop==true ? "t":"b")' /></c:legend>"}
        return chart+"<c:plotVisOnly val='0'/></c:chart></c:chartSpace>"
    }
}
extension Book{
    func saveDrawings(_ i:Int,_ types:inout String,_ binary:(String,Data)throws->Void,_ add:(String,String)throws->Void)throws->String{
        let plots=sheets[i].charts ?? [],pics=sheets[i].pictures ?? []
        guard !plots.isEmpty || !pics.isEmpty else{return ""}
        let id=i+1,drawing="drawing\(id).xml"
        let calc=Calculator(self,i)
        types+="<Override PartName='/xl/drawings/\(drawing)' ContentType='application/vnd.openxmlformats-officedocument.drawing+xml'/>"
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
        for (j,pic) in pics.enumerated(){
            guard let ext=pic.ext,j<100 else{throw Failure("仅支持 PNG 与 JPEG，每表最多 100 张图片。")}
            let name="photo\(id)_\(j)."+ext,rid="pic\(j)"
            try binary("xl/media/"+name,pic.data)
            types+="<Override PartName='/xl/media/\(name)' ContentType='image/\(ext)'/>"
            rels+="<Relationship Id='\(rid)' Type='\(officeRel)/image' Target='../media/\(name)'/>"
            body+="""
            <xdr:absoluteAnchor><xdr:pos x="\(max(0,pic.x-52)*9525)" y="\(max(0,pic.y-28)*9525)"/><xdr:ext cx="\(pic.width*9525)" cy="\(pic.height*9525)"/>
            <xdr:pic><xdr:nvPicPr><xdr:cNvPr id="\(j+plots.count+2)" name="Image \(j+1)"/><xdr:cNvPicPr/></xdr:nvPicPr>
            <xdr:blipFill><a:blip r:embed="\(rid)"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill><xdr:spPr><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic><xdr:clientData/></xdr:absoluteAnchor>
            """
        }
        try add("xl/drawings/"+drawing,body+"</xdr:wsDr>")
        try add("xl/drawings/_rels/"+drawing+".rels",rels+"</Relationships>")
        return "<drawing xmlns:r='\(officeRel)' r:id='drawing'/>"
    }
}

extension Sheet{
    var properties:String{
        let color=tabColor.map{"<tabColor rgb='FF\($0)'/>"} ?? ""
        guard let p=printing else{return color.isEmpty ? "":"<sheetPr>"+color+"</sheetPr>"}
        return p.property.replacingOccurrences(of:"<sheetPr>",with:"<sheetPr>"+color)
    }
    func writeNotes(_ id:Int,_ types:inout String,_ drawing:String,_ add:(String,String)throws->Void)throws->String{
        let keys=cells.keys.filter{cells[$0]?.note != nil}.sorted()
        let links=cells.keys.filter{cells[$0]?.link != nil}.sorted()
        guard !keys.isEmpty || !drawing.isEmpty || !links.isEmpty else{return ""}
        var rels="<Relationships xmlns='\(relNS)'>"
        for key in links{
            if let link=cells[key]?.link,!link.hasPrefix("#"){
                rels+="<Relationship Id='link\(key)' Type='\(officeRel)/hyperlink' Target=\"\(xml(link))\" TargetMode='External'/>"
            }
        }
        if !drawing.isEmpty{rels+="<Relationship Id='drawing' Type='\(officeRel)/drawing' Target='../drawings/drawing\(id).xml'/>"}
        if !keys.isEmpty{
            let notes="comments\(id).xml",vml="drawings/comments\(id).vml"
            types+="<Override PartName='/xl/\(notes)' ContentType='application/vnd.openxmlformats-officedocument.spreadsheetml.comments+xml'/><Override PartName='/xl/\(vml)' ContentType='application/vnd.openxmlformats-officedocument.vmlDrawing'/>"
            rels+="<Relationship Id='notes' Type='\(officeRel)/comments' Target='../\(notes)'/><Relationship Id='vml' Type='\(officeRel)/vmlDrawing' Target='../\(vml)'/>"
            var text="<comments xmlns='http://schemas.openxmlformats.org/spreadsheetml/2006/main'><authors><author>KongSheets</author></authors><commentList>"
            var shapes="<xml xmlns:v='urn:schemas-microsoft-com:vml' xmlns:o='urn:schemas-microsoft-com:office:office' xmlns:x='urn:schemas-microsoft-com:office:excel'><v:shapetype id='_x0000_t202' coordsize='21600,21600' o:spt='202' path='m,l,21600r21600,l21600,xe'><v:stroke joinstyle='miter'/><v:path gradientshapeok='t' o:connecttype='rect'/></v:shapetype>"
            for (i,k) in keys.enumerated(){
                guard let (r,c)=pos(k),let note=cells[k]?.note else{throw Failure("批注地址错误")}
                text+="<comment ref='\(k)' authorId='0'><text><t xml:space='preserve'>\(xml(note))</t></text></comment>"
                shapes+="<v:shape id='_x0000_s\(1025+i)' type='#_x0000_t202' style='position:absolute;width:160pt;height:80pt;visibility:hidden' fillcolor='#ffffe1' o:insetmode='auto'><v:textbox><div style='text-align:left'/></v:textbox><x:ClientData ObjectType='Note'><x:MoveWithCells/><x:SizeWithCells/><x:AutoFill>False</x:AutoFill><x:Row>\(r)</x:Row><x:Column>\(c)</x:Column></x:ClientData></v:shape>"
            }
            try add("xl/"+notes,text+"</commentList></comments>")
            try add("xl/"+vml,shapes+"</xml>")
        }
        try add("xl/worksheets/_rels/sheet\(id).xml.rels",rels+"</Relationships>")
        return keys.isEmpty ? "":"<legacyDrawing xmlns:r='\(officeRel)' r:id='vml'/>"
    }
}
