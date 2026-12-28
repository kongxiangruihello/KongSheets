import Foundation

public struct SearchMatch {
    public let sheet:Int
    public let key:String
    public let text:String
    public let formula:Bool
}

public struct WorkbookSearch:Equatable {
    public enum Field:Int { case original, constants, formulas, values, notes }
    public let field:Field
    public let query:String
    let exact:Bool
    let options:String.CompareOptions
    public init(_ text:String,field:Field,exact:Bool=false,caseSensitive:Bool=false) {
        query=text
        self.field=field
        self.exact=exact
        options=caseSensitive ? [] : .caseInsensitive
    }
    public func matches(in book:Book,sheet:Int?=nil,excluding:Set<Int>=[]) -> [SearchMatch] {
        guard !query.isEmpty else{return []}
        var result=[SearchMatch]()
        for i in book.sheets.indices where sheet==nil || sheet==i {
            let page=book.sheets[i], layout=page.geometry
            guard page.visibility==nil else{continue}
            let calc=Calculator(book,i)
            var found=[(Int,Int,SearchMatch)]()
            for (key,cell) in page.cells {
                guard let (r,c)=pos(key), !layout.hiddenRows.contains(r), !layout.hiddenCols.contains(c),
                      sheet==nil || !excluding.contains(r) else{continue}
                let formula=cell.raw.hasPrefix("=")
                let text:String
                switch field {
                case .constants: if formula{continue};text=cell.raw
                case .formulas: if !formula{continue};text=cell.raw
                case .original: text=cell.raw
                case .values: text=calc.display(key)
                case .notes: text=cell.note ?? ""
                }
                let match=exact ? text.compare(query,options:options) == .orderedSame : text.range(of:query,options:options) != nil
                if match {found.append((r,c,SearchMatch(sheet:i,key:key,text:text,formula:formula)))}
            }
            found.sort{($0.0,$0.1)<($1.0,$1.1)}
            result.append(contentsOf:found.map{$0.2})
        }
        return result
    }
    public func replacement(_ hit:SearchMatch,with value:String)->String {
        exact ? value : hit.text.replacingOccurrences(of:query,with:value,options:options)
    }
    public func applying(_ hits:[SearchMatch],to book:Book,with value:String)throws->Book {
        guard field != .values,!query.isEmpty else{throw Failure("计算结果仅供查找，请在原始内容中修改。")}
        var next=book
        var affected=Set<Int>()
        for hit in hits {
            let i=hit.sheet
            guard book.sheets.indices.contains(i), var cell=book.sheets[i].cells[hit.key],
                  (field == .notes ? cell.note : cell.raw)==hit.text else{throw Failure("内容已变化，请重新查找。")}
            let text=replacement(hit,with:value)
            if field == .notes {cell.note=text.isEmpty ? nil:text}
            else {
                guard hit.formula == text.hasPrefix("=") || text.isEmpty else{
                    throw Failure(book.sheets[i].name+" · "+hit.key+" 会在文字与公式之间转换，请单独编辑。")
                }
                cell.raw=text
            }
            next.sheets[i].set(hit.key,cell)
            affected.insert(i)
        }
        try book.checkProtection(next)
        for i in affected {try next.sheets[i].validChanges(from:book.sheets[i])}
        return next
    }
}
