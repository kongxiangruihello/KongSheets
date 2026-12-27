import Foundation
import ZIPFoundation

public enum ChartDocument {
    // A portable snapshot contains the artwork alone, without the workbook or hidden cells.
    public static func make(_ plot:Plot,_ png:Data,presentation:Bool)throws->Data{
        let archive=try Archive(accessMode:.create)
        func write(_ name:String,_ bytes:Data)throws{
            try archive.addEntry(with:name,type:.file,uncompressedSize:Int64(bytes.count),compressionMethod:.deflate){offset,count in
                let i=Int(offset)
                return bytes.subdata(in:i..<min(i+count,bytes.count))
            }
        }
        let root="http://schemas.openxmlformats.org/",r=root+"officeDocument/2006/relationships"
        let a=root+"drawingml/2006/main",p=root+"presentationml/2006/main",w=root+"wordprocessingml/2006/main"
        let mime="application/vnd.openxmlformats-officedocument."
        var types="<Types xmlns='\(root)package/2006/content-types'><Default Extension='rels' ContentType='application/vnd.openxmlformats-package.relationships+xml'/><Default Extension='xml' ContentType='application/xml'/><Default Extension='png' ContentType='image/png'/>"
        func part(_ path:String,_ body:String,_ type:String="")throws{
            _=try XMLDocument(xmlString:body,options:[.nodeLoadExternalEntitiesNever])
            if !type.isEmpty{types+="<Override PartName='/\(path)' ContentType='\(mime)\(type)+xml'/>"}
            try write(path,Data(body.utf8))
        }
        func rels(_ path:String,_ pairs:[(String,String)])throws{
            var body="<Relationships xmlns='\(root)package/2006/relationships'>"
            for (i,v) in pairs.enumerated(){body+="<Relationship Id='rId\(i+1)' Type='\(r)/\(v.0)' Target='\(v.1)'/>"}
            try part(path,body+"</Relationships>")
        }
        let office=presentation ? "ppt/presentation.xml":"word/document.xml"
        try rels("_rels/.rels",[("officeDocument",office)])
        try write((presentation ? "ppt":"word")+"/media/chart.png",png)
        let width=presentation ? 12192000:5715000,height=presentation ? 6858000:8600000
        let factor=min(Double(width)/plot.width,Double(height)/plot.height)*(presentation ? 0.94:1)
        let cx=Int(plot.width*factor),cy=Int(plot.height*factor)
        let x=presentation ? (width-cx)/2:0,y=presentation ? (height-cy)/2:0
        let prefix=presentation ? "p":"pic"
        let picture="""
        <P:pic><P:nvPicPr><P:cNvPr id="2" name="Chart" descr="\(xml(plot.title))"/><P:cNvPicPr><a:picLocks noChangeAspect="1"/></P:cNvPicPr>\(presentation ? "<p:nvPr/>":"")</P:nvPicPr>
        <P:blipFill><a:blip r:embed="rId1"/><a:stretch><a:fillRect/></a:stretch></P:blipFill>
        <P:spPr><a:xfrm><a:off x="\(x)" y="\(y)"/><a:ext cx="\(cx)" cy="\(cy)"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></P:spPr></P:pic>
        """.replacingOccurrences(of:"P:",with:prefix+":")
        if !presentation{
            try rels("word/_rels/document.xml.rels",[("image","media/chart.png")])
            let body="""
            <w:document xmlns:w="\(w)" xmlns:r="\(r)" xmlns:a="\(a)" xmlns:wp="\(root)drawingml/2006/wordprocessingDrawing" xmlns:pic="\(root)drawingml/2006/picture">
            <w:body><w:p><w:pPr><w:jc w:val="center"/></w:pPr><w:r><w:drawing><wp:inline><wp:extent cx="\(cx)" cy="\(cy)"/><wp:docPr id="1" name="Chart"/>
            <a:graphic><a:graphicData uri="\(root)drawingml/2006/picture">\(picture)</a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>
            <w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="720" w:footer="720" w:gutter="0"/></w:sectPr></w:body></w:document>
            """
            try part(office,body,"wordprocessingml.document.main")
        }else{
            let ns="xmlns:p='\(p)' xmlns:r='\(r)' xmlns:a='\(a)'"
            let st="presentationml."
            try rels("ppt/_rels/presentation.xml.rels",[("slide","slides/slide1.xml"),("slideMaster","slideMasters/slideMaster1.xml")])
            try part(office,"<p:presentation \(ns)><p:sldMasterIdLst><p:sldMasterId id='2147483648' r:id='rId2'/></p:sldMasterIdLst><p:sldIdLst><p:sldId id='256' r:id='rId1'/></p:sldIdLst><p:sldSz cx='\(width)' cy='\(height)'/><p:notesSz cx='6858000' cy='9144000'/></p:presentation>",st+"presentation.main")
            func tree(_ pic:String)->String{
                "<p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id='1' name=''/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/>\(pic)</p:spTree></p:cSld>"
            }
            try rels("ppt/slides/_rels/slide1.xml.rels",[("image","../media/chart.png"),("slideLayout","../slideLayouts/slideLayout1.xml")])
            try part("ppt/slides/slide1.xml","<p:sld \(ns)>\(tree(picture))</p:sld>",st+"slide")
            try rels("ppt/slideLayouts/_rels/slideLayout1.xml.rels",[("slideMaster","../slideMasters/slideMaster1.xml")])
            try part("ppt/slideLayouts/slideLayout1.xml","<p:sldLayout \(ns) type='blank'>\(tree(""))</p:sldLayout>",st+"slideLayout")
            try rels("ppt/slideMasters/_rels/slideMaster1.xml.rels",[("slideLayout","../slideLayouts/slideLayout1.xml"),("theme","../theme/theme1.xml")])
            let map="<p:clrMap bg1='lt1' tx1='dk1' bg2='lt2' tx2='dk2' accent1='accent1' accent2='accent2' accent3='accent3' accent4='accent4' accent5='accent5' accent6='accent6' hlink='hlink' folHlink='folHlink'/>"
            try part("ppt/slideMasters/slideMaster1.xml","<p:sldMaster \(ns)>\(tree(""))\(map)<p:sldLayoutIdLst><p:sldLayoutId id='2147483649' r:id='rId1'/></p:sldLayoutIdLst></p:sldMaster>",st+"slideMaster")
            let keys=["dk1","lt1","dk2","lt2","accent1","accent2","accent3","accent4","accent5","accent6","hlink","folHlink"]
            let colors=["152B25","FFFFFF","32433A","EFF6F3"]+plot.theme.colors
            let scheme=zip(keys,colors).map{"<a:\($0)><a:srgbClr val='\($1)'/></a:\($0)>"}.joined()
            let face="<a:latin typeface='Arial'/><a:ea typeface='PingFang SC'/><a:cs typeface='Arial'/>"
            let fill="<a:solidFill><a:schemeClr val='phClr'/></a:solidFill>"
            let fills=String(repeating:fill,count:3),lines=String(repeating:"<a:ln w='12700'>\(fill)</a:ln>",count:3),effects=String(repeating:"<a:effectStyle><a:effectLst/></a:effectStyle>",count:3)
            let theme="""
            <a:theme xmlns:a="\(a)" name="KongSheets"><a:themeElements><a:clrScheme name="KongSheets">\(scheme)</a:clrScheme>
            <a:fontScheme name="Office"><a:majorFont>\(face)</a:majorFont><a:minorFont>\(face)</a:minorFont></a:fontScheme>
            <a:fmtScheme name="Standard"><a:fillStyleLst>\(fills)</a:fillStyleLst><a:lnStyleLst>\(lines)</a:lnStyleLst><a:effectStyleLst>\(effects)</a:effectStyleLst><a:bgFillStyleLst>\(fills)</a:bgFillStyleLst></a:fmtScheme></a:themeElements></a:theme>
            """
            try part("ppt/theme/theme1.xml",theme,"theme")
        }
        try part("[Content_Types].xml",types+"</Types>")
        guard let data=archive.data else{throw Failure("图表文档导出失败")}
        return data
    }
}
