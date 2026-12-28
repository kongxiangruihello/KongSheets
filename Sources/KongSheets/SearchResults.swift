import AppKit
import Core

final class SearchResults:NSObject,NSTableViewDataSource,NSTableViewDelegate {
    let table=NSTableView()
    let hits:[SearchMatch]
    let pages:[String]
    let search:WorkbookSearch
    let replacement:String?
    init(_ hits:[SearchMatch],_ book:Book,_ search:WorkbookSearch,_ replacement:String?) {
        self.hits=hits
        pages=book.sheets.map{$0.name}
        self.search=search
        self.replacement=replacement
        super.init()
        var columns:[(String,CGFloat)]=[("工作表",128),("位置",76),(replacement==nil ? "匹配内容" : "替换前",replacement==nil ? 450:218)]
        if replacement != nil{columns.append(("替换后",218))}
        for (name,width) in columns {
            let col=NSTableColumn(identifier:NSUserInterfaceItemIdentifier(name))
            col.title=name;col.width=width
            table.addTableColumn(col)
        }
        table.usesAlternatingRowBackgroundColors=true
        table.rowHeight=25
        table.dataSource=self;table.delegate=self
        if replacement==nil{table.target=self;table.doubleAction=#selector(jump)}
    }
    func numberOfRows(in tableView:NSTableView)->Int{hits.count}
    func tableView(_ tableView:NSTableView,viewFor tableColumn:NSTableColumn?,row:Int)->NSView? {
        guard hits.indices.contains(row),let column=tableColumn else{return nil}
        let hit=hits[row]
        let value:String
        switch column.title{
        case "工作表":value=pages[hit.sheet]
        case "位置":value=hit.key
        case "替换后":value=search.replacement(hit,with:replacement ?? "")
        default:value=hit.text
        }
        let field=NSTextField(labelWithString:value.isEmpty ? "（清空）" : value.map{$0.isNewline ? "↵" : String($0)}.joined())
        field.lineBreakMode = .byTruncatingTail
        field.toolTip=value
        return field
    }
    @objc private func jump(){if table.clickedRow>=0{NSApp.stopModal(withCode:.alertFirstButtonReturn)}}
    func run()->Int? {
        let dialog=NSAlert()
        let count=Set(hits.map{$0.sheet}).count
        dialog.messageText="\(count) 张工作表 · \(hits.count) 个匹配单元格"
        let formulas=search.field == .notes ? 0:hits.filter{$0.formula}.count
        dialog.informativeText=replacement==nil ? "选择结果后定位，或双击跳转。悬停可查看完整内容。" : "将替换列表中的全部匹配项，其中涉及 \(formulas) 个公式。确认后可一次撤销。"
        let scroll=NSScrollView(frame:NSRect(x:0,y:0,width:708,height:320))
        scroll.hasVerticalScroller=true;scroll.hasHorizontalScroller=true
        table.frame=scroll.contentView.bounds
        table.autoresizingMask=[.width]
        scroll.documentView=table
        dialog.accessoryView=scroll
        dialog.addButton(withTitle:replacement==nil ? "定位" : "全部替换")
        let cancel=dialog.addButton(withTitle:"取消")
        if replacement != nil{dialog.buttons[0].keyEquivalent="";cancel.keyEquivalent="\r"}
        table.reloadData()
        table.selectRowIndexes(IndexSet(integer:0),byExtendingSelection:false)
        guard dialog.runModal() == .alertFirstButtonReturn,hits.indices.contains(table.selectedRow) else{return nil}
        return table.selectedRow
    }
}
