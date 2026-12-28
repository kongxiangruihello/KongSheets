import Foundation

extension Functions{
    static func statistics(_ f:String,_ a:[Value])throws->Value{
        let bad=Failure("#VALUE!"),num=Failure("#NUM!"),zero=Failure("#DIV/0!"),na=Failure("#N/A")
        func check(_ n:Int,_ max:Int?=nil)throws{guard (n...(max ?? n)).contains(a.count) else{throw bad}}
        func finite(_ n:Double)throws->Value{guard n.isFinite else{throw num};return .num(n)}
        guard let first=a.first else{throw bad}
        if f=="PEARSON"{return try more("CORREL",a)}
        if f=="TRIMMEAN"{
            try check(2)
            let values=first.items.compactMap{$0.numeric}.sorted(),p=try a[1].double()
            guard p>=0,p<=1 else{throw num}
            let k=Int(Double(values.count)*p/2),n=values.count-2*k
            guard n>0 else{throw zero}
            return try finite(values.dropFirst(k).dropLast(k).reduce(0,+)/Double(n))
        }
        if f=="MODE"{
            let values=a.flatMap{$0.items}.compactMap{$0.numeric}
            var counts=[Double:Int]()
            for n in values{counts[n,default:0]+=1}
            guard let high=counts.values.max(),high>1,let result=values.first(where:{counts[$0]==high}) else{throw na}
            return .num(result)
        }
        let x=try first.double()
        if f=="FORECAST"{
            try check(3)
            let points=Array(a.dropFirst())
            return try finite(x*more("SLOPE",points).double()+more("INTERCEPT",points).double())
        }
        if f=="RANK.AVG"{
            try check(2,3)
            let sorted=try a.count==3 ? a[2].bool():false
            let values=a[1].items.compactMap{$0.numeric}
            let ties=values.filter{$0==x}.count
            guard ties>0 else{throw na}
            return .num(Double(values.filter{sorted ? $0<x:$0>x}.count)+Double(ties+1)/2)
        }
        if f=="NPV"{
            guard a.count>=2 else{throw bad}
            guard x != -1 else{throw zero}
            let flows=a.dropFirst().flatMap{$0.items}.compactMap{$0.numeric}
            return try finite(flows.reversed().reduce(0){($0+$1)/(1+x)})
        }
        let y=try a.count>1 ? a[1].double():0
        switch f{
        case "PMT","FV","PV":
            try check(3,5)
            let amount=try a[2].double(),end=try a.count>=4 ? a[3].double():0
            let due=try a.count==5 ? a[4].bool():false
            guard x > -1 else{throw num}
            let gain=expm1(y*log1p(x)),growth=gain+1
            let factor=(x==0 ? y:gain/x)*(due ? 1+x:1)
            if f=="PMT"{guard factor != 0 else{throw zero};return try finite(-(amount*growth+end)/factor)}
            if f=="PV"{guard growth != 0 else{throw zero};return try finite(-(amount*factor+end)/growth)}
            return try finite(-(end*growth+amount*factor))
        case "EFFECT","NOMINAL":
            try check(2);let periods=Double(try a[1].int())
            guard x>0,periods>=1 else{throw num}
            return try finite(f=="EFFECT" ? expm1(periods*log1p(x/periods)):periods*expm1(log1p(x)/periods))
        case "STANDARDIZE","SLN","SYD":
            try check(f=="SYD" ? 4:3);let z=try a[2].double()
            if f=="STANDARDIZE"{guard z>0 else{throw num};return try finite((x-y)/z)}
            if f=="SLN"{guard z != 0 else{throw zero};return try finite((x-y)/z)}
            let t=try a[3].double()
            guard t>0,t<=z else{throw num}
            return try finite((x-y)*(z-t+1)*2/(z*(z+1)))
        case "DELTA","GESTEP":
            try check(1,2);return .num((f=="DELTA" ? x==y:x>=y) ? 1:0)
        case "MROUND","CEILING","FLOOR":
            try check(2)
            if y==0{if f=="FLOOR"{throw zero};return .num(0)}
            guard x==0 || x.sign==y.sign || (f != "MROUND" && y>0) else{throw num}
            let ratio=x/y
            return try finite(y*(f=="MROUND" ? ratio.rounded():(f=="CEILING" ? ceil(ratio):floor(ratio))))
        case "ATAN2":
            try check(2);guard x != 0 || y != 0 else{throw zero};return .num(atan2(y,x))
        case "COMBINA","PERMUTATIONA":
            try check(2);guard x>=0,y>=0 else{throw num}
            if f=="PERMUTATIONA"{return try finite(pow(floor(x),floor(y)))}
            if floor(y)==0{return .num(1)}
            return try more("COMBIN",[.num(floor(x)+floor(y)-1),.num(floor(y))])
        default:try check(1)
        }
        switch f{
        case "ASINH":return try finite(asinh(x))
        case "ACOSH":return try finite(acosh(x))
        case "ATANH","FISHER":return try finite(atanh(x))
        case "FISHERINV":return .num(tanh(x))
        case "ACOT":return .num(atan2(1,x))
        case "ACOTH":guard abs(x)>1 else{throw num};return try finite(atanh(1/x))
        case "SQRTPI":return try finite(sqrt(x*Double.pi))
        case "ISEVEN","ISODD":return .flag((abs(x).rounded(.towardZero).truncatingRemainder(dividingBy:2)==0)==(f=="ISEVEN"))
        case "FACTDOUBLE":
            guard x >= -1,x<301 else{throw num}
            return try finite(stride(from:Int(x),through:2,by:-2).reduce(1.0){$0*Double($1)})
        default:
            let denominator:Double
            switch f{
            case "SEC":denominator=cos(x)
            case "CSC":denominator=sin(x)
            case "COT":denominator=tan(x)
            case "SECH":denominator=cosh(x)
            case "CSCH":denominator=sinh(x)
            case "COTH":denominator=tanh(x)
            default:throw bad
            }
            guard denominator != 0 else{throw zero}
            return try finite(1/denominator)
        }
    }
}
