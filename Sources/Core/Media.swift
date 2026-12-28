import Foundation

public struct SheetPicture:Codable,Equatable{
    public var data:Data,x:Int,y:Int,width:Int,height:Int
    public init(_ data:Data,_ x:Int,_ y:Int,_ width:Int,_ height:Int){
        self.data=data;self.x=x;self.y=y;self.width=width;self.height=height
    }
    var ext:String?{
        if data.starts(with:[137,80,78,71,13,10,26,10]){return "png"}
        if data.starts(with:[255,216,255]){return "jpeg"}
        return nil
    }
}
extension ExcelCharts{
    func media(_ path:String,_ root:XMLNode,_ sheet:inout Sheet,_ part:(String)throws->Data,_ warnings:inout Set<String>)throws{
        let links=children(children(root,"hyperlinks").first,"hyperlink")
        func attr(_ n:XMLNode?,_ name:String)->String{
            (n as? XMLElement)?.attributes?.first{$0.localName==name}?.stringValue ?? ""
        }
        if !links.isEmpty{
            let file=(path as NSString).lastPathComponent
            let refs=try? doc((path as NSString).deletingLastPathComponent+"/_rels/"+file+".rels")
            var targets=[String:String]()
            for n in children(refs?.rootElement(),"Relationship") where attribute(n,"Type").hasSuffix("/hyperlink"){
                targets[attribute(n,"Id")]=attribute(n,"Target")
            }
            for n in links{
                let key=attribute(n,"ref"),location=attribute(n,"location")
                guard let (r,c)=pos(key),r<100000,c<256 else{warnings.insert("区域超链接");continue}
                var cell=sheet.cells[key] ?? Cell()
                if let t=targets[attr(n,"id")]{cell.link=t}
                else if !location.isEmpty{cell.link="#"+location}
                else{warnings.insert("无法解析的链接");continue}
                sheet.set(key,cell)
            }
        }
        guard let tag=children(root,"drawing").first else{return}
        guard let drawing=try related(path,"drawing")[attr(tag,"id")] else{warnings.insert("未识别的绘图");return}
        let body=try doc(drawing),images=(try? related(drawing,"image")) ?? [:]
        let l=sheet.geometry
        func coordinate(_ n:XMLNode?,_ axis:String)->Int{
            let isX=axis=="col"
            let stop=max(0,min(isX ? 256:100000,Int(children(n,axis).first?.stringValue ?? "") ?? 0))
            let offset=Int(children(n,axis+"Off").first?.stringValue ?? "") ?? 0
            return (0..<stop).reduce(0){$0+(isX ? (l.widths[$1] ?? 120):(l.heights[$1] ?? 28))}+offset/9525
        }
        var found=[SheetPicture]()
        for anchor in body.rootElement()?.children ?? [] where anchor.kind == .element{
            guard let pic=children(anchor,"pic").first else{
                if children(anchor,"graphicFrame").isEmpty{warnings.insert("形状或文本框")}
                continue
            }
            let blip=children(children(pic,"blipFill").first,"blip").first
            guard let file=images[attr(blip,"embed")],found.count<100 else{warnings.insert("链接图片或超出 100 张上限");continue}
            let bytes=try part(file)
            let from=children(anchor,"from").first,to=children(anchor,"to").first
            let origin=children(anchor,"pos").first,ext=children(anchor,"ext").first
            func unit(_ n:XMLNode?,_ a:String)->Int{((Int(attribute(n,a)) ?? 0)+0)/9525}
            let x=from==nil ? unit(origin,"x"):coordinate(from,"col")
            let y=from==nil ? unit(origin,"y"):coordinate(from,"row")
            let w=to==nil ? unit(ext,"cx"):coordinate(to,"col")-x
            let h=to==nil ? unit(ext,"cy"):coordinate(to,"row")-y
            let picture=SheetPicture(bytes,max(0,min(x,200000))+52,max(0,min(y,40000000))+28,max(1,min(10000,w)),max(1,min(10000,h)))
            guard picture.ext != nil else{warnings.insert("PNG、JPEG 以外的图片");continue}
            found.append(picture)
        }
        sheet.pictures=found.isEmpty ? nil:found
    }
}
extension Sheet{
    var hyperlinkXML:String{
        let keys=cells.keys.filter{cells[$0]?.link != nil}.sorted()
        guard !keys.isEmpty else{return ""}
        var out="<hyperlinks xmlns:r='http://schemas.openxmlformats.org/officeDocument/2006/relationships'>"
        for k in keys{
            let t=cells[k]!.link!
            let ref=t.hasPrefix("#") ? "location=\""+xml(String(t.dropFirst()))+"\"":"r:id='link"+k+"'"
            out+="<hyperlink ref='\(k)' \(ref)/>"
        }
        return out+"</hyperlinks>"
    }
}
