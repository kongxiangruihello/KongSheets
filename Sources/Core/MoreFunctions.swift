import Foundation
extension Functions{
    static func more(_ f:String,_ a:[Value])throws->Value{
        let bad=Failure("#VALUE!"),num=Failure("#NUM!"),zero=Failure("#DIV/0!")
        func check(_ n:Int,_ m:Int?=nil)throws{guard a.count>=n,a.count<=(m ?? n) else{throw bad}}
        func real(_ x:Double)throws->Value{guard x.isFinite else{throw num};return .num(x)}
        func text(_ v:String)throws->Value{guard v.utf8.count<=131072 else{throw bad};return .text(v)}
        func width(_ v:Value)->Int{if case .range(_,let w)=v{return w};return 1}
        if f=="TRUE" || f=="FALSE"{try check(0);return .flag(f=="TRUE")}
        guard let v=a.first else{throw bad}
        let s=v.string
        switch f{
        case "ROWS","COLUMNS":
            try check(1);return .num(Double(f=="ROWS" ? v.items.count/width(v):width(v)))
        case "ISLOGICAL","ISNONTEXT","T","N":
            try check(1)
            if f=="T"{if case .text=v{return v};return .text("")}
            if f=="N"{if case .flag(let b)=v{return .num(b ? 1:0)};return .num(v.numeric ?? 0)}
            if f=="ISLOGICAL"{if case .flag=v{return .flag(true)};return .flag(false)}
            if case .text=v{return .flag(false)};return .flag(true)
        case "EXACT":try check(2);return .flag(s==a[1].string)
        case "FIND","SEARCH":
            try check(2,3)
            let source=a[1].string,start=a.count==3 ? try a[2].int():1
            guard start>=1,start<=source.count+1 else{throw bad}
            if s.isEmpty{return .num(Double(start))}
            let portion=source.dropFirst(start-1)
            guard let found=portion.range(of:s,options:f=="FIND" ? []:.caseInsensitive) else{throw bad}
            return .num(Double(start+portion.distance(from:portion.startIndex,to:found.lowerBound)))
        case "REPT":
            try check(2);let n=try a[1].int()
            guard n>=0,n*s.utf8.count<=131072 else{throw bad}
            return .text(s.isEmpty ? "":String(repeating:s,count:n))
        case "REPLACE":
            try check(4);let i=try a[1].int(),n=try a[2].int()
            guard i>0,n>=0 else{throw bad}
            return try text(String(s.prefix(i-1))+a[3].string+String(s.dropFirst(i-1+n)))
        case "CLEAN":try check(1);return .text(String(s.unicodeScalars.filter{$0.value>=32}))
        case "PROPER":try check(1);return .text(s.capitalized)
        case "VALUE":
            try check(1);guard let x=Double(s.trimmingCharacters(in:.whitespacesAndNewlines)) else{throw bad};return try real(x)
        case "TIME":
            try check(3);let p=try a.map{try $0.int()}
            let t=p[0]*3600+p[1]*60+p[2];guard t>=0,p.allSatisfy({$0<=32767}) else{throw num}
            return .num(Double(t%86400)/86400)
        case "HOUR","MINUTE","SECOND":
            try check(1);let t=try v.double();guard t>=0,t<2958466 else{throw num}
            let n=Int(((t-floor(t))*86400).rounded())%86400
            return .num(Double(f=="HOUR" ? n/3600:(f=="MINUTE" ? n/60%60:n%60)))
        case "SUMIFS","COUNTIFS","AVERAGEIFS":
            let start=f=="COUNTIFS" ? 0:1
            guard a.count>=start+2,(a.count-start)%2==0 else{throw bad}
            let source=v.items
            var keep=Array(repeating:true,count:source.count)
            for j in stride(from:start,to:a.count,by:2){
                let values=a[j].items,rule=a[j+1].string
                guard source.count==values.count,width(v)==width(a[j]) else{throw bad}
                let op=["<>",">=","<=",">","<","="].first{rule.hasPrefix($0)} ?? ""
                let word=String(rule.dropFirst(op.count)),target=Double(word).map(Value.num) ?? .text(word)
                for i in values.indices where keep[i]{
                    let item=values[i]
                    keep[i]=(target.numeric==nil || item.numeric != nil || item.isBlank) && item.compare(op.isEmpty ? "=":op,target)
                }
            }
            var count=0,sum=0.0
            for i in keep.indices where keep[i]{
                if f=="COUNTIFS"{count+=1}else if let n=source[i].numeric{sum+=n;count+=1}
            }
            if f=="COUNTIFS"{return .num(Double(count))}
            if f=="AVERAGEIFS" && count==0{throw zero}
            return try real(f=="SUMIFS" ? sum:sum/Double(count))
        case "SUMPRODUCT":
            let arrays=a.map{$0.items}
            guard arrays.allSatisfy({$0.count==arrays[0].count}),a.allSatisfy({width($0)==width(v)}) else{throw bad}
            var total=0.0
            for i in arrays[0].indices{var x=1.0;for list in arrays{x*=list[i].numeric ?? 0};total+=x}
            return try real(total)
        case "PERCENTILE","QUARTILE":
            try check(2);let ns=v.items.compactMap{$0.numeric}.sorted()
            let p=f=="QUARTILE" ? Double(try a[1].int())/4:try a[1].double()
            guard !ns.isEmpty,(0...1).contains(p) else{throw num}
            let x=p*Double(ns.count-1),i=Int(x)
            return try real(ns[i]+(ns[min(i+1,ns.count-1)]-ns[i])*(x-Double(i)))
        case "CORREL","RSQ","SLOPE","INTERCEPT":
            try check(2);let y=v.items,x=a[1].items
            guard x.count==y.count else{throw Failure("#N/A")}
            var n=0.0,mx=0.0,my=0.0,xx=0.0,yy=0.0,xy=0.0
            for i in x.indices{
                guard let u=x[i].numeric,let w=y[i].numeric else{continue}
                n+=1;let dx=u-mx,dy=w-my;mx+=dx/n;my+=dy/n
                xx+=dx*(u-mx);yy+=dy*(w-my);xy+=dx*(w-my)
            }
            guard xx>0 else{throw zero}
            if f=="SLOPE"{return try real(xy/xx)}
            if f=="INTERCEPT"{return try real(my-mx*xy/xx)}
            guard yy>0 else{throw zero}
            let r=xy/sqrt(xx*yy);return try real(f=="RSQ" ? r*r:r)
        case "SUMSQ","DEVSQ","AVEDEV","VARP","STDEVP","GEOMEAN","HARMEAN","GCD","LCM":
            let ns=a.flatMap{$0.items}.compactMap{$0.numeric},n=Double(ns.count)
            if f=="SUMSQ"{return try real(ns.reduce(0){$0+$1*$1})}
            guard n>0 else{throw zero}
            if f=="GCD" || f=="LCM"{
                var acc=f=="GCD" ? 0:1
                for x in ns{
                    guard x>=0,x<9007199254740992 else{throw num}
                    var u=acc,w=Int(x)
                    while w != 0{(u,w)=(w,u%w)}
                    if f=="GCD"{acc=u}else if u==0{acc=0}else{
                        let z=(acc/u).multipliedReportingOverflow(by:Int(x))
                        guard !z.overflow,z.partialValue<9007199254740992 else{throw num};acc=z.partialValue
                    }
                }
                return .num(Double(acc))
            }
            if f=="GEOMEAN" || f=="HARMEAN"{
                guard ns.allSatisfy({$0>0}) else{throw num}
                if f=="GEOMEAN"{return try real(exp(ns.reduce(0){$0+log($1)}/n))}
                return try real(n/ns.reduce(0){$0+1/$1})
            }
            let mean=ns.reduce(0,+)/n
            if f=="AVEDEV"{return try real(ns.reduce(0){$0+abs($1-mean)}/n)}
            var ss=0.0;for z in ns{ss+=(z-mean)*(z-mean)}
            return try real(f=="DEVSQ" ? ss:(f=="VARP" ? ss/n:sqrt(ss/n)))
        case "FACT","COMBIN","PERMUT":
            try check(f=="FACT" ? 1:2);let n=try v.int()
            var k=f=="FACT" ? n:try a[1].int()
            guard n>=0,k>=0,n>=k else{throw num}
            if f=="COMBIN"{k=min(k,n-k)}
            guard k<=1024 else{throw num}
            var x=1.0
            for i in 0..<k{x*=Double(n-i)/Double(f=="COMBIN" ? i+1:1)}
            return try real(x)
        case "LOG","TRUNC","QUOTIENT":
            try check(f=="QUOTIENT" ? 2:1,2)
            let x=try v.double(),y=a.count==2 ? try a[1].double():(f=="LOG" ? 10.0:0.0)
            if f=="QUOTIENT"{if y==0{throw zero};return try real((x/y).rounded(.towardZero))}
            if f=="LOG"{guard x>0,y>0 else{throw num};if y==1{throw zero};return try real(log(x)/log(y))}
            guard abs(y)<=308 else{throw num}
            let scale=pow(10,y.rounded(.towardZero))
            return try real((x*scale).rounded(.towardZero)/scale)
        default:break
        }
        try check(1);let x=try v.double()
        switch f{
        case "SIN":return try real(sin(x))
        case "COS":return try real(cos(x))
        case "TAN":return try real(tan(x))
        case "ASIN":return try real(asin(x))
        case "ACOS":return try real(acos(x))
        case "ATAN":return try real(atan(x))
        case "SINH":return try real(sinh(x))
        case "COSH":return try real(cosh(x))
        case "TANH":return try real(tanh(x))
        case "DEGREES":return try real(x*180/Double.pi)
        case "RADIANS":return try real(x*Double.pi/180)
        case "EXP":return try real(exp(x))
        case "LN":return try real(log(x))
        case "LOG10":return try real(log10(x))
        case "ODD","EVEN":
            var z=ceil(abs(x));if z.truncatingRemainder(dividingBy:2) != (f=="ODD" ? 1:0){z+=1}
            return try real(x<0 ? -z:z)
        default:throw Failure("#NAME?")
        }
    }
}
