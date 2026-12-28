import Foundation
public enum Templates{
    public static let names=["成绩管理","课堂考勤","科研经费","文献整理"]
    public static func make(_ i:Int)->Book{
        var b=Book(),s=Sheet(names[i])
        s.tabColor=["176A51","2355A1","AD442F","8454A4"][i]
        switch i{
        case 0:
            s.reportRow(0,["学号","姓名","班级","平时成绩","期末成绩","总评","结果"])
            s.rules=[DataRule(Span(1,3,500,4),low:0,high:100),.visualRule(Span(1,5,500,5),0)]
            s.cells["F1"]?.note="平时成绩占 40%，期末占 60%。两项均录入后计算，保留一位小数。"
            for r in 2...501{
                s.set("F\(r)",Cell("=IF(COUNT(D\(r):E\(r))=2,ROUND(D\(r)*0.4+E\(r)*0.6,1),\"\")"))
                s.set("G\(r)",Cell("=IF(ISNUMBER(F\(r)),IF(F\(r)>=60,\"及格\",\"未及格\"),\"\")"))
            }
        case 1:
            s.reportRow(0,["学号","姓名"]+(1...18).map{"第 \($0) 次"}+["到课次数","已登记","到课率"])
            s.rules=[DataRule(Span(1,2,500,19),options:["出勤","迟到","请假","缺勤"]),.visualRule(Span(1,22,500,22),1)]
            s.cells["W1"]?.note="到课率 =（出勤 + 迟到）÷ 已登记次数。请假计入已登记，空白不计。"
            for r in 2...501{
                let a="C\(r):T\(r)"
                s.set("U\(r)",Cell("=IF(V\(r)=0,\"\",COUNTIF(\(a),\"出勤\")+COUNTIF(\(a),\"迟到\"))"))
                s.set("V\(r)",Cell("=COUNTA(\(a))"))
                var v=Cell("=IF(V\(r)=0,\"\",U\(r)/V\(r))");v.kind=10;s.set("W\(r)",v)
            }
        case 2:
            s.reportRow(0,["日期","项目名称","经费科目","摘要","到账（元）","支出（元）","累计结余（元）","凭证号","报销状态"])
            s.geometry.widths[3]=210;s.geometry.widths[6]=155
            s.rules=[DataRule(Span(1,4,500,5),low:0,high:1e12),DataRule(Span(1,8,500,8),options:["待报销","已提交","已报销","无需报销"]),DataRule(Span(1,6,500,6),low:0,color:"FFDAD6",op:"lessThan")]
            s.cells["G1"]?.note="按本表记录顺序累计到账减去支出，建议每个项目使用一张表。"
            for r in 2...501{
                var v=Cell("=IF(COUNT(E\(r):F\(r))=0,\"\",SUM(E$2:E\(r))-SUM(F$2:F\(r)))");v.kind=2;s.set("G\(r)",v)
            }
        default:
            s.reportRow(0,["作者","题名","类型","期刊或出版社","年份","卷期","页码","DOI / 链接","主题词","核心论点","史料与方法","阅读进度","引用位置"])
            s.geometry.widths=[0:135,1:310,3:190,7:230,9:280,10:250,12:180]
            s.rules=[DataRule(Span(1,2,4999,2),options:["期刊论文","专著","学位论文","档案","报刊","书评","其他"]),DataRule(Span(1,11,4999,11),options:["待读","在读","已读","已摘录","已引用"])]
        }
        s.geometry.freezeCol=true;b.sheets=[s];return b
    }
}
