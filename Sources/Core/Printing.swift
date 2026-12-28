import Foundation
import CoreGraphics

public struct PrintLayout:Codable,Equatable {
    public static let papers=["A4","A3","A5","Letter","Legal"]
    public static let codes=[9,8,11,1,5]
    public var paper=0,landscape=false,fit=1
    public var left=15,right=15,top=20,bottom=20
    public var header="&A",footer="第 &P 页 / 共 &N 页",repeatTop=false,lines=true
    public var area:Span?,rowBreaks=Set<Int>(),columnBreaks=Set<Int>()
    public init(){}
    public var size:CGSize{
        let dims=[(595.28,841.89),(841.89,1190.55),(419.53,595.28),(612,792),(612,1008)]
        let (w,h)=dims[paper]
        return CGSize(width:landscape ? h:w,height:landscape ? w:h)
    }
    public var content:CGRect{
        let pt=72.0/25.4
        return CGRect(x:Double(left)*pt,y:Double(top)*pt,width:size.width-Double(left+right)*pt,height:size.height-Double(top+bottom)*pt)
    }
    public func validate()throws{
        guard Self.papers.indices.contains(paper),(0...2).contains(fit),[top,bottom,left,right].allSatisfy({(5...100).contains($0)}),
              size.width-Double(left+right)*72/25.4>=72,size.height-Double(top+bottom)*72/25.4>=72 else{throw Failure("请检查页边距，四边各 5 至 100 毫米，需保留足够的内容空间。")}
        if let a=area{guard a.top>=0,a.bottom>=a.top,a.bottom<100000,a.left>=0,a.right>=a.left,a.right<256 else{throw Failure("打印区域超出工作表范围。")}}
    }
    mutating func shift(_ rows:Bool,_ i:Int,_ d:Int)throws{
        let before=rows ? rowBreaks:columnBreaks
        var after=Set<Int>()
        for n in before{
            let shifted=i<n ? n+d:n
            if shifted>0 && shifted<(rows ? 100000:256){after.insert(shifted)}
        }
        if rows{rowBreaks=after}else{columnBreaks=after}
        guard var a=area else{return}
        var lo=rows ? a.top:a.left,hi=rows ? a.bottom:a.right
        if i>hi{return}
        if i<lo || (i==lo && d>0){lo+=d}
        hi+=d
        guard lo<=hi else{throw Failure("请先清除打印区域再删除最后一行或列。")}
        if rows{a.top=lo;a.bottom=hi}else{a.left=lo;a.right=hi}
        area=a;try validate()
    }
}
extension Sheet {
    public var usedArea:Span{
        var row=0,column=0
        for k in sparks?.keys ?? Dictionary<String,Sparkline>().keys{if let (r,c)=pos(k){row=max(row,r);column=max(column,c)}}
        for k in cells.keys{if let (r,c)=pos(k){row=max(row,r);column=max(column,c)}}
        for m in geometry.merges{row=max(row,m.bottom);column=max(column,m.right)}
        return Span(0,0,row,column)
    }
}
public struct PrintPage {
    public let rows:[Int],columns:[Int]
}
public struct PagePlan {
    public let settings:PrintLayout,area:Span,scale:Double
    public let pages:[PrintPage]
    public static func row(_ i:Int,_ l:Layout)->Double{Double(l.heights[i] ?? 28)*0.75}
    public static func column(_ i:Int,_ l:Layout)->Double{Double(l.widths[i] ?? 120)*0.75}
    public init(_ sheet:Sheet,_ p:PrintLayout)throws{
        try p.validate()
        let a=p.area ?? sheet.usedArea,l=sheet.geometry
        let rows=(a.top...a.bottom).filter{!l.hiddenRows.contains($0)},cols=(a.left...a.right).filter{!l.hiddenCols.contains($0)}
        guard let firstRow=rows.first,!cols.isEmpty else{throw Failure("打印范围没有可见行列。")}
        let width=cols.reduce(0.0){$0+Self.column($1,l)}
        let height=rows.reduce(0.0){$0+Self.row($1,l)}
        let frame=p.content
        let repeated=p.repeatTop ? firstRow:nil
        let repeatHeight=p.repeatTop && rows.count>1 ? Self.row(firstRow,l):0
        let tallest=rows.dropFirst().map{Self.row($0,l)}.max() ?? Self.row(firstRow,l)
        let widest=cols.map{Self.column($0,l)}.max() ?? 1
        var ratio=min(1.0,frame.width/widest,frame.height/(tallest+repeatHeight),frame.height/Self.row(firstRow,l))
        if p.fit>=1{ratio=min(ratio,frame.width/width)}
        if p.fit==2{ratio=min(ratio,frame.height/height)}
        func groups(_ range:[Int],_ limit:Double,_ cuts:Set<Int>,_ first:Int?,_ size:(Int)->Double)->[[Int]]{
            var groups=[[Int]](),items=[Int](),length=0.0
            for i in range{
                let v=size(i)*ratio
                if !items.isEmpty && (cuts.contains(i) || length+v>limit+0.00001){
                    groups.append(items);items=[];length=0
                    if let title=first{items.append(title);length=size(title)*ratio}
                }
                items.append(i);length+=v
            }
            if !items.isEmpty{groups.append(items)}
            return groups
        }
        let horizontal=groups(cols,frame.width,p.fit==0 ? p.columnBreaks:[],nil){Self.column($0,l)}
        let vertical=groups(rows,frame.height,p.fit==2 ? []:p.rowBreaks,repeated){Self.row($0,l)}
        guard horizontal.count*vertical.count<=3000,rows.count*cols.count<=3000000 else{throw Failure("打印范围过大，请缩小打印区域或调整缩放。")}
        settings=p;area=a;scale=ratio
        pages=vertical.flatMap{r in horizontal.map{c in PrintPage(rows:r,columns:c)}}
    }
}
