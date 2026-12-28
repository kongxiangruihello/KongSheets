import Foundation

private let tokens=try! NSRegularExpression(pattern:#"(?i)"(?:[^"]|"")*"|'(?:[^']|'')*'|(?<![\p{L}\d_.$])(\$?)([A-Z]{1,3})(\$?)([0-9]+)(?![\p{L}\d_.!(])"#)
public extension Cell{
    func translated(_ dy:Int,_ dx:Int)throws->Cell{
        guard raw.hasPrefix("="),dy != 0 || dx != 0 else{return self}
        var cell=self
        let s=NSMutableString(string:raw)
        for m in tokens.matches(in:raw,range:NSRange(location:0,length:s.length)).reversed() where m.range(at:1).location != NSNotFound{
            func group(_ n:Int)->String{s.substring(with:m.range(at:n))}
            guard let (r,c)=pos(group(2).uppercased()+group(4)) else{continue}
            let y=r+(group(3).isEmpty ? dy:0),x=c+(group(1).isEmpty ? dx:0)
            guard (0..<1048576).contains(y),(0..<16384).contains(x) else{throw Failure("公式引用超出范围，操作已取消。")}
            s.replaceCharacters(in:m.range,with:group(1)+col(x)+group(3)+String(y+1))
        }
        cell.raw=s as String;return cell
    }
    func styled(like source:Cell)->Cell{
        var v=source;v.raw=raw;v.runs=runs;v.link=link;v.note=note;v.unlocked=unlocked;return v
    }
}
public extension Sheet{
    mutating func extendSelection(_ source:Span,to end:Int,across:Bool)throws{
        let first=across ? source.left:source.top,last=across ? source.right:source.bottom
        guard end>last,end<(across ? 256:100000) else{return}
        var whole=source
        if across{whole.right=end}else{whole.bottom=end}
        guard (whole.bottom-whole.top+1)*(whole.right-whole.left+1)<=100000,!geometry.merges.contains(where:{$0.overlaps(whole)}) else{throw Failure("请避开合并单元格，每次最多填充 10 万格。")}
        let df=DateFormatter();df.locale=Locale(identifier:"en_US_POSIX");df.timeZone=TimeZone(secondsFromGMT:0);df.dateFormat="yyyy-MM-dd"
        let count=last-first+1
        var pending=[String:Cell]()
        for line in (across ? source.top:source.left)...(across ? source.bottom:source.right){
            func key(_ i:Int)->String{across ? address(line,i):address(i,line)}
            let values=(first...last).map{cells[key($0)]?.raw ?? ""}
            if values.allSatisfy({$0.isEmpty}){continue}
            let dates=values.compactMap{v -> Double? in
                guard v.count==10,let d=df.date(from:v),df.string(from:d)==v else{return nil}
                return d.timeIntervalSince1970/86400
            }
            let isDate=dates.count==count
            let nums=isDate ? dates:values.compactMap{Double($0)}
            let step=nums.count>=2 ? nums[1]-nums[0]:1.0
            let series=nums.count==count && nums.enumerated().allSatisfy{abs($0.element-nums[0]-Double($0.offset)*step)<0.0000001}
            let ids=series ? nil:IdentifierSequence(values)
            for i in (last+1)...end{
                let origin=first+(i-first)%count
                var v=try (cells[key(origin)] ?? Cell()).translated(across ? 0:i-origin,across ? i-origin:0)
                if series{
                    let n=nums[0]+Double(i-first)*step
                    if isDate{v.raw=df.string(from:Date(timeIntervalSince1970:n*86400))}
                    else if values[0].hasPrefix("0"),values[0].count>1,values[0].allSatisfy({$0.isNumber}),n>=0,n.rounded()==n{
                        let digits=number(n);v.raw=String(repeating:"0",count:max(0,values[0].count-digits.count))+digits
                    }else{v.raw=number(n)}
                }
                if let ids=ids{v.raw=try ids.value(i-first)}
                v.note=cells[key(i)]?.note
                pending[key(i)]=v
            }
        }
        for (k,v) in pending{set(k,v)}
    }
}
public extension Book{
    mutating func duplicate(_ index:Int){
        var copy=Book();copy.sheets=[sheets[index]]
        var n=1,title=""
        repeat{
            let suffix=" 副本\(n)"
            var base=sheets[index].name
            while base.utf16.count+suffix.utf16.count>31{base.removeLast()}
            title=base+suffix;n+=1
        }while sheets.contains(where:{$0.name.caseInsensitiveCompare(title) == .orderedSame})
        copy.rename(0,to:title)
        if var plots=copy.sheets[0].charts{for i in plots.indices{plots[i].id=UUID()};copy.sheets[0].charts=plots}
        sheets.insert(copy.sheets[0],at:index+1)
    }
}

private struct IdentifierSequence{
    let prefix:String,suffix:String,width:Int,start:Int,step:Int
    init?(_ values:[String]){
        guard let first=values.first,!first.hasPrefix("="),Double(first)==nil else{return nil}
        func parts(_ s:String)->(String,String,String)?{
            guard let end=s.lastIndex(where:{$0.isASCII && $0.isNumber}) else{return nil}
            var begin=end
            while begin>s.startIndex{
                let prior=s.index(before:begin)
                guard s[prior].isASCII,s[prior].isNumber else{break}
                begin=prior
            }
            return (String(s[..<begin]),String(s[begin...end]),String(s[s.index(after:end)...]))
        }
        guard let (head,digits,tail)=parts(first),!head.isEmpty || !tail.isEmpty else{return nil}
        var numbers=[Int]()
        for s in values{
            guard let (a,b,c)=parts(s),a==head,c==tail,b.count<=12,let n=Int(b) else{return nil}
            numbers.append(n)
        }
        let delta=numbers.count>1 ? numbers[1]-numbers[0]:1
        guard numbers.enumerated().allSatisfy({$0.element==numbers[0]+delta*$0.offset}) else{return nil}
        prefix=head;suffix=tail;width=digits.hasPrefix("0") ? digits.count:0;start=numbers[0];step=delta
    }
    func value(_ index:Int)throws->String{
        let n=start+index*step
        guard n>=0 else{throw Failure("编号不能为负数，填充已取消。")}
        let digits=String(n)
        return prefix+String(repeating:"0",count:max(0,width-digits.count))+digits+suffix
    }
}
