import Foundation
public enum Functions {
    static let additional:[String:String]=[
        "SIN": "弧度 · 正弦",
        "COS": "弧度 · 余弦",
        "TAN": "弧度 · 正切",
        "ASIN": "数值 · 反正弦",
        "ACOS": "数值 · 反余弦",
        "ATAN": "数值 · 反正切",
        "SINH": "数值 · 双曲正弦",
        "COSH": "数值 · 双曲余弦",
        "TANH": "数值 · 双曲正切",
        "DEGREES": "弧度 · 转角度",
        "RADIANS": "角度 · 转弧度",
        "EXP": "指数 · 自然指数",
        "LN": "正数 · 自然对数",
        "LOG10": "正数 · 常用对数",
        "LOG": "正数, [底数] · 对数",
        "FACT": "非负整数 · 阶乘",
        "COMBIN": "总数, 选取数 · 组合数",
        "PERMUT": "总数, 选取数 · 排列数",
        "EVEN": "数值 · 向外取偶数",
        "ODD": "数值 · 向外取奇数",
        "QUOTIENT": "被除数, 除数 · 商的整数部分",
        "TRUNC": "数值, [位数] · 截断",
        "GCD": "非负数… · 最大公约数",
        "LCM": "非负数… · 最小公倍数",
        "SUMSQ": "数值或区域… · 平方和",
        "SUMPRODUCT": "同形区域… · 乘积之和",
        "DEVSQ": "数值或区域… · 离差平方和",
        "AVEDEV": "数值或区域… · 平均绝对偏差",
        "VARP": "数值或区域… · 总体方差",
        "STDEVP": "数值或区域… · 总体标准差",
        "GEOMEAN": "正数… · 几何平均数",
        "HARMEAN": "正数… · 调和平均数",
        "PERCENTILE": "区域, 比例 · 百分位数",
        "QUARTILE": "区域, 0 至 4 · 四分位数",
        "CORREL": "两个区域 · 相关系数",
        "SLOPE": "因变量, 自变量 · 回归斜率",
        "INTERCEPT": "因变量, 自变量 · 回归截距",
        "RSQ": "因变量, 自变量 · 决定系数",
        "ROWS": "区域 · 行数",
        "COLUMNS": "区域 · 列数",
        "EXACT": "文本1, 文本2 · 区分大小写",
        "FIND": "查找文本, 原文, [起点] · 区分大小写",
        "SEARCH": "查找文本, 原文, [起点] · 忽略大小写",
        "REPT": "文本, 次数 · 重复",
        "REPLACE": "原文, 起点, 长度, 新文",
        "CLEAN": "文本 · 去除控制字符",
        "PROPER": "英文 · 单词首字母大写",
        "VALUE": "数字文本 · 转数值",
        "T": "值 · 返回文本",
        "N": "值 · 返回数字",
        "ISLOGICAL": "值 · 是否为逻辑值",
        "ISNONTEXT": "值 · 是否非文本",
        "TRUE": "无参数 · 真",
        "FALSE": "无参数 · 假",
        "TIME": "时, 分, 秒 · 时间值",
        "HOUR": "时间 · 小时",
        "MINUTE": "时间 · 分钟",
        "SECOND": "时间 · 秒",
        "COUNTIFS": "区域1, 条件1, … · 多条件计数",
        "SUMIFS": "求和区域, 条件区域, 条件, …",
        "AVERAGEIFS": "平均区域, 条件区域, 条件, …"
]
    static let statistical:[String:String]=[
        "ASINH":"反双曲正弦",
        "ACOSH":"反双曲余弦",
        "ATANH":"反双曲正切",
        "ATAN2":"横坐标, 纵坐标 · 极角",
        "COT":"余切",
        "SEC":"正割",
        "CSC":"余割",
        "COTH":"双曲余切",
        "SECH":"双曲正割",
        "CSCH":"双曲余割",
        "ACOT":"反余切",
        "ACOTH":"反双曲余切",
        "SQRTPI":"与 π 乘积的平方根",
        "FACTDOUBLE":"双阶乘",
        "COMBINA":"可重复组合数",
        "PERMUTATIONA":"可重复排列数",
        "MROUND":"数值, 倍数 · 就近舍入",
        "CEILING":"向上取整到倍数",
        "FLOOR":"向下取整到倍数",
        "ISEVEN":"是否偶数",
        "ISODD":"是否奇数",
        "DELTA":"两数相等时返回 1",
        "GESTEP":"达到阈值时返回 1",
        "STANDARDIZE":"值, 均值, 标准差 · 标准分",
        "MODE":"众数",
        "PEARSON":"皮尔逊相关系数",
        "FORECAST":"预测值, 因变量, 自变量 · 线性预测",
        "TRIMMEAN":"数列, 剔除比例 · 截尾平均",
        "FISHER":"费舍尔变换",
        "FISHERINV":"费舍尔逆变换",
        "RANK.AVG":"数值, 区域, [升序] · 并列平均排名",
        "PMT":"利率, 期数, 现值, [终值], [期初付款]",
        "PV":"利率, 期数, 付款额, [终值], [期初付款]",
        "FV":"利率, 期数, 付款额, [现值], [期初付款]",
        "NPV":"折现率, 现金流… · 净现值",
        "SLN":"原值, 残值, 年限 · 直线折旧",
        "SYD":"原值, 残值, 年限, 期数 · 年数总和折旧",
        "EFFECT":"名义年利率, 年计息次数 · 实际年利率",
        "NOMINAL":"实际年利率, 年计息次数 · 名义年利率",
    ]
    public static let help:[String:String]=[
        "SUM":"数值或区域… · 求和","PRODUCT":"数值或区域… · 连乘","COUNT":"数值或区域… · 数值个数",
        "COUNTA":"区域… · 非空个数","COUNTBLANK":"区域 · 空白个数","MIN":"数值或区域… · 最小值","MAX":"数值或区域… · 最大值",
        "AVERAGE":"数值或区域… · 平均值","MEDIAN":"数值或区域… · 中位数","LARGE":"区域, 名次 · 第几大","SMALL":"区域, 名次 · 第几小",
        "RANK":"数值, 区域, [升序标记] · 排名","STDEV":"区域… · 样本标准差","VAR":"区域… · 样本方差",
        "COUNTIF":"区域, 条件 · 条件计数","SUMIF":"区域, 条件, [求和区域]","AVERAGEIF":"区域, 条件, [平均区域]",
        "IF":"条件, 成立值, [否则值]","IFERROR":"表达式, 出错时的值","AND":"条件… · 全部成立","OR":"条件… · 任一成立","NOT":"条件 · 取反",
        "ABS":"数值 · 绝对值","INT":"数值 · 向下取整","ROUND":"数值, 位数 · 四舍五入","ROUNDUP":"数值, 位数 · 远离零","ROUNDDOWN":"数值, 位数 · 趋向零",
        "MOD":"被除数, 除数 · 余数","POWER":"底数, 指数","SQRT":"非负数 · 平方根","SIGN":"数值 · 符号","PI":"无参数 · 圆周率",
        "LEN":"文本 · 字符数","LEFT":"文本, [字符数] · 从左取","RIGHT":"文本, [字符数] · 从右取","MID":"文本, 起点, 字符数",
        "UPPER":"文本 · 大写","LOWER":"文本 · 小写","TRIM":"文本 · 整理空格","CONCATENATE":"文本… · 拼接","SUBSTITUTE":"文本, 原文, 新文, [第几次]",
        "DATE":"年, 月, 日 · 日期序号","YEAR":"日期序号 · 年","MONTH":"日期序号 · 月","DAY":"日期序号 · 日",
        "XLOOKUP":"查找值, 查找范围, 返回范围, [未找到], [0 精确 / -1 较小 / 1 较大], [1 正向 / -1 反向]",
        "INDEX":"区域, 行号, [列号]","MATCH":"查找值, 单行或单列, 0 · 精确匹配","VLOOKUP":"查找值, 区域, 列号, [FALSE 精确 / TRUE 升序近似]",
        "HLOOKUP":"查找值, 区域, 行号, [FALSE 精确 / TRUE 升序近似]","ISBLANK":"单元格 · 是否空白","ISNUMBER":"值 · 是否为数字","ISTEXT":"值 · 是否为文本"
    ].merging(additional){a,_ in a}.merging(statistical){a,_ in a}
    public static let errors=["#NAME?":"函数名或引用名称无法识别","#VALUE!":"请检查参数、引号和括号","#NUM!":"数值超出范围","#REF!":"引用的工作表或单元格无效","#DIV/0!":"除数为零或没有可平均的数值","#CYCLE!":"出现循环引用，请检查引用链","#N/A":"未找到匹配项","#LIMIT!":"计算范围或嵌套层数超限","#MODE!":"请检查查找模式，近似查找要求首行或首列按升序排列"]
    static func run(_ name:String,_ a:[Value])throws->Value {
        let invalid=Failure("#VALUE!"),num=Failure("#NUM!"),zero=Failure("#DIV/0!")
        guard help[name] != nil else{throw Failure("#NAME?")}
        if statistical[name] != nil{return try statistics(name,a)}
        if additional[name] != nil{return try more(name,a)}
        if name=="PI"{guard a.isEmpty else{throw invalid};return .num(Double.pi)}
        guard let first=a.first else{throw invalid}
        func count(_ low:Int,_ high:Int?=nil)throws{
            guard a.count>=low && a.count<=(high ?? low) else{throw invalid}
        }
        func real(_ n:Double)throws->Value{guard n.isFinite else{throw num};return .num(n)}
        func mean(_ ns:[Double])throws->Double{guard !ns.isEmpty else{throw zero};return ns.reduce(0,+)/Double(ns.count)}
        func numbers()->[Double]{a.flatMap{$0.items}.compactMap{$0.numeric}}
        switch name{
        case "SUM":return try real(numbers().reduce(0,+))
        case "PRODUCT":let ns=numbers();return try real(ns.isEmpty ? 0:ns.reduce(1,*))
        case "COUNT":return .num(Double(numbers().count))
        case "COUNTA":return .num(Double(a.flatMap{$0.items}.filter{!$0.isBlank}.count))
        case "COUNTBLANK":try count(1);return .num(Double(first.items.filter{$0.string.isEmpty}.count))
        case "MIN":return .num(numbers().min() ?? 0)
        case "MAX":return .num(numbers().max() ?? 0)
        case "AVERAGE":return try real(mean(numbers()))
        case "MEDIAN":
            let ns=numbers().sorted(),i=ns.count/2;guard !ns.isEmpty else{throw num}
            return try real(ns.count%2==0 ? (ns[i-1]+ns[i])/2:ns[i])
        case "STDEV","VAR":
            let ns=numbers(),avg=try mean(ns);guard ns.count>1 else{throw zero}
            let variance=ns.reduce(0.0){$0+($1-avg)*($1-avg)}/Double(ns.count-1)
            return try real(name=="STDEV" ? sqrt(variance):variance)
        case "LARGE","SMALL":
            try count(2);let ns=first.items.compactMap{$0.numeric}.sorted(),i=try a[1].int()
            guard i>0,i<=ns.count else{throw num}
            return .num(ns[name=="LARGE" ? ns.count-i:i-1])
        case "RANK":
            try count(2,3);let n=try first.double(),ns=a[1].items.compactMap{$0.numeric}
            guard ns.contains(n) else{throw Failure("#N/A")}
            let asc=a.count==3 ? try a[2].bool():false
            return .num(Double(ns.filter{asc ? $0<n:$0>n}.count+1))
        case "COUNTIF","SUMIF","AVERAGEIF":
            try count(2,name=="COUNTIF" ? 2:3)
            let values=first.items,results=a.count==3 ? a[2].items:values
            guard values.count==results.count else{throw invalid}
            let criterion=a[1].string
            let op=["<>","<=",">=","<",">","="].first{criterion.hasPrefix($0)} ?? ""
            let s=String(criterion.dropFirst(op.count))
            let target:Value
            if s.hasPrefix("0") && s.count>1 && !s.hasPrefix("0."){target = .text(s)}
            else{target=Double(s).map(Value.num) ?? .text(s)}
            var n=0,matched=[Double]()
            for (i,v) in values.enumerated(){
                if target.numeric != nil && v.numeric==nil && !v.isBlank{continue}
                if v.compare(op.isEmpty ? "=":op,target){n+=1;if let value=results[i].numeric{matched.append(value)}}
            }
            if name=="COUNTIF"{return .num(Double(n))}
            return try real(name=="SUMIF" ? matched.reduce(0,+):mean(matched))
        case "AND","OR":
            let flags=try a.flatMap{$0.items}.map{try $0.bool()}
            return .flag(name=="AND" ? !flags.contains(false):flags.contains(true))
        case "NOT":try count(1);return .flag(try !first.bool())
        case "ISNUMBER":try count(1);return .flag(first.numeric != nil)
        case "ISTEXT":try count(1);if case .text=first{return .flag(true)};return .flag(false)
        case "ISBLANK":try count(1);return .flag(first.isBlank)
        case "ABS","INT","SQRT","SIGN":
            try count(1);let n=try first.double()
            if name=="ABS"{return .num(abs(n))}
            if name=="INT"{return .num(floor(n))}
            if name=="SIGN"{return .num(n==0 ? 0:n>0 ? 1:-1)}
            return try real(sqrt(n))
        case "ROUND","ROUNDUP","ROUNDDOWN":
            try count(2);let n=try first.double(),d=try a[1].int()
            guard abs(d)<=100 else{throw num}
            let factor=pow(10.0,Double(d))
            let rule:FloatingPointRoundingRule=name=="ROUND" ? .toNearestOrAwayFromZero:name=="ROUNDUP" ? .awayFromZero:.towardZero
            return try real((n*factor).rounded(rule)/factor)
        case "MOD","POWER":
            try count(2);let x=try first.double(),y=try a[1].double()
            if name=="POWER"{return try real(pow(x,y))}
            guard y != 0 else{throw zero};return try real(x-y*floor(x/y))
        case "LEN":try count(1);return .num(Double(first.string.count))
        case "LEFT","RIGHT":
            try count(1,2);let n=a.count==1 ? 1:try a[1].int();guard n>=0 else{throw invalid}
            return .text(String(name=="LEFT" ? first.string.prefix(n):first.string.suffix(n)))
        case "MID":
            try count(3);let start=try a[1].int(),length=try a[2].int()
            guard start>0,length>=0 else{throw invalid}
            return .text(String(first.string.dropFirst(start-1).prefix(length)))
        case "TRIM":try count(1);return .text(first.string.split(separator:" ").joined(separator:" "))
        case "UPPER":try count(1);return .text(first.string.uppercased())
        case "LOWER":try count(1);return .text(first.string.lowercased())
        case "CONCATENATE":
            var out=""
            for v in a{guard out.utf8.count+v.string.utf8.count<=131072 else{throw invalid};out+=v.string}
            return .text(out)
        case "SUBSTITUTE":
            try count(3,4)
            let old=a[1].string,new=a[2].string
            if old.isEmpty{return first}
            let parts=first.string.components(separatedBy:old)
            if a.count==3{
                guard (parts.count-1)*new.utf8.count<=131072 else{throw invalid}
                return .text(parts.joined(separator:new))
            }
            let j=try a[3].int();guard j>0 else{throw invalid}
            if j>=parts.count{return first}
            return .text(parts.prefix(j).joined(separator:old)+new+parts.dropFirst(j).joined(separator:old))
        case "DATE","YEAR","MONTH","DAY":
            var cal=Calendar(identifier:.gregorian);cal.timeZone=TimeZone(secondsFromGMT:0)!
            if name=="DATE"{
                try count(3);var y=try first.int();let m=try a[1].int(),d=try a[2].int()
                guard (0...9999).contains(y),abs(m)<120000,abs(d)<3000000 else{throw num}
                if y<1900{y+=1900}
                if y==1900 && m==2 && d==29{return .num(60)}
                guard let dt=cal.date(from:DateComponents(year:y,month:m,day:d)) else{throw num}
                let serial=(dt.timeIntervalSince1970/86400).rounded()+25569
                guard serial>=2,serial<2958466 else{throw num}
                return .num(serial<61 ? serial-1:serial)
            }
            try count(1);let day=try first.int()
            guard day>=1,day<2958466 else{throw num}
            if day==60{return .num(name=="YEAR" ? 1900:name=="MONTH" ? 2:29)}
            let date=Date(timeIntervalSince1970:Double(day+(day<60 ? 1:0)-25569)*86400)
            return .num(Double(cal.component(name=="YEAR" ? .year:name=="MONTH" ? .month:.day,from:date)))
        default:return try lookup(name,a)
        }
    }
    private static func lookup(_ name:String,_ a:[Value])throws->Value{
        let invalid=Failure("#VALUE!"),mode=Failure("#MODE!"),ref=Failure("#REF!")
        guard a.count>=2 else{throw invalid}
        let source=name=="INDEX" ? a[0]:a[1]
        let width:Int
        if case .range(_,let n)=source{width=n}else{width=1}
        let data=source.items,height=data.count/width
        if name=="INDEX"{
            guard a.count<=3 else{throw invalid}
            var r=try a[1].int(),c=a.count==3 ? try a[2].int():1
            if height==1 && a.count==2{c=r;r=1}
            guard r>=1,c>=1,r<=height,c<=width else{throw ref}
            return data[(r-1)*width+c-1]
        }
        if name=="XLOOKUP"{
            guard (3...6).contains(a.count),width==1 || height==1 else{throw invalid}
            let result=a[2].items
            let w:Int
            if case .range(_,let size)=a[2]{w=size}else{w=1}
            guard result.count==data.count,w==width else{throw invalid}
            let match=a.count>4 ? try a[4].double():0
            let direction=a.count>5 ? try a[5].double():1
            guard [-1.0,0,1].contains(match),abs(direction)==1 else{throw mode}
            var best:Int?
            for j in data.indices{
                let i=direction==1 ? j:data.count-1-j
                if data[i].compare("=",a[0]){return result[i]}
                if match==0 || data[i].isBlank{continue}
                let op=match<0 ? "<":">"
                if data[i].compare(op,a[0]),best==nil || data[i].compare(match<0 ? ">":"<",data[best!]){best=i}
            }
            if let i=best{return result[i]}
            throw Failure("#N/A")
        }
        if name=="MATCH"{
            guard a.count==3,try a[2].double()==0,width==1 || height==1 else{throw mode}
            if let n=data.firstIndex(where:{$0.compare("=",a[0])}){return .num(Double(n+1))}
        }else{
            guard (3...4).contains(a.count) else{throw invalid}
            let approx=a.count==4 ? try a[3].bool():true
            let i=try a[2].int(),vertical=name=="VLOOKUP"
            guard i>=1,i<=(vertical ? width:height) else{throw ref}
            var previous:Value?,candidate:Value?
            for j in 0..<(vertical ? height:width){
                let key=data[vertical ? j*width:j],value=data[vertical ? j*width+i-1:(i-1)*width+j]
                if !approx{if key.compare("=",a[0]){return value};continue}
                if key.isBlank{continue}
                if let old=previous,key.compare("<",old){throw mode}
                previous=key
                if key.compare("<=",a[0]){candidate=value}
            }
            if approx && previous==nil{throw mode}
            if let found=candidate{return found}
        }
        throw Failure("#N/A")
    }
}
