import Foundation

// Resolve only internal package relationships. Never follow an external URL.
struct ExcelCharts{
    let doc:(String)throws->XMLDocument
    func related(_ path:String,_ suffix:String)throws->[String:String]{
        let base=(path as NSString).deletingLastPathComponent
        let rels=try doc(base+"/_rels/"+(path as NSString).lastPathComponent+".rels")
        var result=[String:String]()
        for n in children(rels.rootElement(),"Relationship") where attribute(n,"Type").hasSuffix("/"+suffix) && attribute(n,"TargetMode") != "External" {
            let t=attribute(n,"Target")
            let absolute=(t.hasPrefix("/") ? t:"/"+base+"/"+t) as NSString
            let target=absolute.standardizingPath
            if target.hasPrefix("/xl/"){result[attribute(n,"Id")]=String(target.dropFirst())}
        }
        return result
    }
    private func child(_ node:XMLNode?,_ tags:String...)->XMLNode?{
        var n=node
        for tag in tags{n=children(n,tag).first}
        return n
    }
    private func link(_ n:XMLNode?)->String{
        (n as? XMLElement)?.attributes?.first{$0.localName=="id"}?.stringValue ?? ""
    }
    func load(_ path:String,_ root:XMLNode,_ sheet:Sheet)->[Plot]?{
        guard let element=children(root,"drawing").first,let drawings=try? related(path,"drawing"),let drawing=drawings[link(element)],
              let xml=try? doc(drawing),let files=try? related(drawing,"chart") else{return nil}
        var result=[Plot]()
        for node in xml.rootElement()?.children ?? [] where result.count<100{
            let chart=child(node,"graphicFrame","graphic","graphicData","chart")
            guard let target=files[link(chart)],let data=try? doc(target),let main=child(data.rootElement(),"chart"),let area=child(main,"plotArea") else{continue}
            let groups=(area.children ?? []).filter{($0.localName ?? "").hasSuffix("Chart")}
            guard let group=groups.first else{continue}
            let kind:PlotKind
            if groups.count==2 && groups[0].localName=="barChart" && groups[1].localName=="lineChart"{kind = .combo}
            else if groups.count==1{
                switch group.localName{
                case "barChart":
                    let mode=attribute(child(group,"grouping"),"val")
                    kind=attribute(child(group,"barDir"),"val")=="bar" ? .bar:mode=="stacked" ? .stacked:mode=="percentStacked" ? .percent:.column
                case "lineChart":kind = .line
                case "areaChart":kind = .area
                case "pieChart":kind = .pie
                case "doughnutChart":kind = .ring
                case "scatterChart":kind = .scatter
                case "radarChart":kind = .radar
                default:continue
                }
            }else{continue}
            if !kind.stackedBars && ["stacked","percentStacked"].contains(attribute(child(group,"grouping"),"val")){continue}
            func range(_ node:XMLNode?)->Span?{
                let str=node?.stringValue ?? ""
                guard let split=str.lastIndex(of:"!") else{return nil}
                var name=String(str[..<split])
                if name.hasPrefix("'") && name.hasSuffix("'"){name=String(name.dropFirst().dropLast()).replacingOccurrences(of:"''",with:"'")}
                guard name.caseInsensitiveCompare(sheet.name) == .orderedSame else{return nil}
                let pair=str[str.index(after:split)...].replacingOccurrences(of:"$",with:"").split(separator:":")
                guard let a=pair.first,let b=pair.last,let (r,c)=pos(String(a)),let (y,x)=pos(String(b)),c==x else{return nil}
                return Span(r,c,y,x)
            }
            let series=groups.flatMap{children($0,"ser")}
            let columns=series.compactMap{range(child($0,kind == .scatter ? "yVal":"val","numRef","f"))}
            guard let first=columns.first,columns.count==series.count,columns.enumerated().allSatisfy({$0.element.left==first.left+$0.offset && $0.element.top==first.top && $0.element.bottom==first.bottom}) else{continue}
            let labels=child(series[0],kind == .scatter ? "xVal":"cat")
            let category=range(child(labels,"strRef","f") ?? child(labels,"numRef","f"))
            if labels != nil && category==nil{continue}
            if let labels=category{
                guard labels.left+1==first.left,labels.top==first.top,labels.bottom==first.bottom else{continue}
            }else if columns.count>1{continue}
            let header=first.top>0 && range(child(series[0],"tx","strRef","f"))?.top==first.top-1
            let source=Span(first.top-(header ? 1:0),category?.left ?? first.left,first.bottom,columns.last!.right)
            let title=child(main,"title","tx","rich")?.stringValue ?? kind.rawValue
            var plot=Plot(source,kind,String(title.prefix(200)));plot.header=header
            plot.legend=child(main,"legend") != nil
            plot.labels=["1","true"].contains(attribute(child(group,"dLbls","showVal"),"val"))
            let from=child(node,"from"),origin=child(node,"pos"),ext=child(node,"ext")
            let c=min(256,max(0,Int(child(from,"col")?.stringValue ?? "") ?? 0))
            let r=min(100000,max(0,Int(child(from,"row")?.stringValue ?? "") ?? 0))
            let dx=(0..<c).reduce(0){$0+(sheet.geometry.widths[$1] ?? 120)}
            let dy=(0..<r).reduce(0){$0+(sheet.geometry.heights[$1] ?? 28)}
            plot.x=52+(Double(attribute(origin,"x")).map{$0/9525} ?? Double(dx))
            plot.y=28+(Double(attribute(origin,"y")).map{$0/9525} ?? Double(dy))
            if let w=Double(attribute(ext,"cx")),let h=Double(attribute(ext,"cy")){
                plot.width=max(360,min(1800,w/9525));plot.height=max(260,min(1200,h/9525))
            }
            if (try? plot.validate()) != nil{result.append(plot)}
        }
        return result.isEmpty ? nil:result
    }
}
