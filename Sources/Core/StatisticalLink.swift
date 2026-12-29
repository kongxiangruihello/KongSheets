import Foundation
import CryptoKit

// Kept in the existing per-plot XLSX metadata. No copy of the source records.
public struct StatisticalLink:Codable,Equatable {
    public var sheetName:String
    public let column:Int,heading:String,cumulative:Bool
    let range:Span
    let digest:String
    let generatedNote:String?

    static func fingerprint(_ sheet:Sheet,_ range:Span,_ cumulative:Bool)->String{
        var raw=[String]()
        for r in 0...range.bottom{
            for c in 0...(cumulative ? 1:3){raw.append(sheet.cells[address(r,c)]?.raw ?? "")}
        }
        let bytes=(try? JSONEncoder().encode(raw)) ?? Data()
        return Data(SHA256.hash(data:bytes)).base64EncodedString()
    }

    public func resolve(_ book:Book,excluding report:Int)throws->(Int,Int){
        guard let i=book.sheets.firstIndex(where:{$0.name==sheetName}),i != report,book.sheets[i].visibility==nil else{
            throw Failure("找不到可见的源表「"+sheetName+"」，请检查工作表名称和可见性。")
        }
        let data=Records(book.sheets[i],Calculator(book,i))
        let matches=(0...data.right).filter{data.value(0,$0)==heading}
        guard !heading.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,matches.count==1,let c=matches.first else{
            throw Failure("源字段「"+heading+"」已改名或出现重名。请核对源数据后重新制图。")
        }
        guard !book.sheets[i].geometry.hiddenCols.contains(c) else{throw Failure("请先显示源数据列。")}
        return (i,c)
    }
}

public struct StatisticalRefresh {
    public let book:Book,changed:Int,oldRows:Int,newRows:Int,source:String
}

public extension Records {
    func linkedChart(_ column:Int,cumulative:Bool,hidden:Set<Int>=[],filtered:Bool=false)throws->Sheet{
        let omitted=hidden.union(sheet.geometry.hiddenRows)
        var result=try statisticalChart(column,cumulative:cumulative,hidden:omitted)
        let key=value(0,column)
        guard !filtered,omitted.isEmpty,!sheet.geometry.hiddenCols.contains(column),
              !key.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
              (0...right).filter({value(0,$0)==key}).count==1,
              let area=result.charts?.first?.source else{
            let previous=result.cells["A1"]?.note ?? ""
            result.cells["A1"]?.note=previous+" · 独立快照，未关联源数据。"
            return result
        }
        let digest=StatisticalLink.fingerprint(result,area,cumulative)
        let note=result.cells["A1"]?.note
        result.charts?[0].statisticalLink=StatisticalLink(sheetName:sheet.name,column:column,heading:key,cumulative:cumulative,range:area,digest:digest,generatedNote:note)
        return result
    }
}

public extension Book {
    func refreshingChart(on index:Int,id:UUID)throws->StatisticalRefresh{
        guard sheets.indices.contains(index),let n=sheets[index].charts?.firstIndex(where:{$0.id==id}),
              var plot=sheets[index].charts?[n],let link=plot.statisticalLink else{throw Failure("此图表没有关联的统计源。")}
        let (i,c)=try link.resolve(self,excluding:index)
        guard sheets[i].geometry.hiddenRows.isEmpty else{throw Failure("源表含隐藏行，请先显示全部行再刷新。")}
        try plot.validate()
        let old=sheets[index],area=plot.source
        guard !old.protected,area==link.range,area.top==0,area.left==0,area.right==(link.cumulative ? 1:2),plot.header,
              StatisticalLink.fingerprint(old,area,link.cumulative)==link.digest else{
            throw Failure("统计区域、表头或数据已修改，或工作表已保护。为避免覆盖，请恢复原始内容或从源表重新生成。")
        }
        let data=Records(sheets[i],Calculator(self,i))
        let fresh=try data.linkedChart(c,cumulative:link.cumulative)
        guard let generated=fresh.charts?.first,let nextLink=generated.statisticalLink else{throw Failure("源字段不可用。")}
        let extent=Span(0,0,max(area.bottom,generated.source.bottom),link.cumulative ? 1:3)
        guard !old.geometry.merges.contains(where:{$0.overlaps(extent)}) else{throw Failure("请先拆分统计区域内的合并单元格。")}
        var result=old,changed=0
        for r in 0...extent.bottom{
            for colIndex in 0...extent.right{
                let key=address(r,colIndex),before=old.cells[key],after=fresh.cells[key]
                if r>area.bottom && (before != nil || old.sparks?[key] != nil){
                    throw Failure("新增统计行会覆盖 "+key+"，请先移走该位置的内容或格式。")
                }
                if before?.raw != after?.raw{changed+=1}
                if var v=before{
                    if after==nil && v.note==nil && v.link==nil{result.cells[key]=nil;continue}
                    v.raw=after?.raw ?? ""
                    if key=="A1",v.note==link.generatedNote{
                        v.note=after?.note
                    }
                    result.set(key,v)
                }else{result.cells[key]=after}
            }
        }
        plot.source=generated.source
        plot.statisticalLink=nextLink
        result.charts?[n]=plot
        var next=self
        next.sheets[index]=result
        try next.sheets[index].validChanges(from:old)
        _=try plot.data(Calculator(next,index))
        return StatisticalRefresh(book:next,changed:changed,oldRows:area.bottom,newRows:generated.source.bottom,source:link.sheetName+" · "+col(c)+" 列 · "+link.heading)
    }

    // Reconnect an older snapshot only after an exact comparison of the entire result.
    func linkingChart(on index:Int,id:UUID,source:Int,column:Int,cumulative:Bool)throws->Book{
        guard sheets.indices.contains(index),sheets.indices.contains(source),index != source,
              sheets[source].visibility==nil,(0..<256).contains(column),!sheets[index].protected,
              let j=sheets[index].charts?.firstIndex(where:{$0.id==id}),let plot=sheets[index].charts?[j] else{throw Failure("请选择有效的源表和列。")}
        let t=Records(sheets[source],Calculator(self,source))
        let generated=try t.linkedChart(column,cumulative:cumulative)
        guard let link=generated.charts?.first?.statisticalLink,plot.header,plot.source==link.range,
              StatisticalLink.fingerprint(sheets[index],plot.source,cumulative)==link.digest else{
            throw Failure("源数据与当前统计明细不完全一致，或源列没有唯一表头。未建立关联。")
        }
        var next=self
        next.sheets[index].charts?[j].statisticalLink=link
        return next
    }
}
