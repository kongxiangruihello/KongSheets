import XCTest
@testable import Core

final class FormulaTests:XCTestCase{
    func testCatalog(){
        var cases=[String:String]()
        cases["SIN(0)"]="0"
        cases["COS(0)"]="1"
        cases["TAN(0)"]="0"
        cases["ASIN(0)"]="0"
        cases["ACOS(1)"]="0"
        cases["ATAN(0)"]="0"
        cases["SINH(0)"]="0"
        cases["COSH(0)"]="1"
        cases["TANH(0)"]="0"
        cases["DEGREES(PI())"]="180"
        cases["RADIANS(0)"]="0"
        cases["EXP(0)"]="1"
        cases["LN(1)"]="0"
        cases["LOG10(100)"]="2"
        cases["LOG(8,2)"]="3"
        cases["FACT(5)"]="120"
        cases["COMBIN(5,2)"]="10"
        cases["PERMUT(5,2)"]="20"
        cases["EVEN(-3)"]="-4"
        cases["ODD(4)"]="5"
        cases["QUOTIENT(7,2)"]="3"
        cases["TRUNC(12.59,1)"]="12.5"
        cases["GCD(18,12)"]="6"
        cases["LCM(3,4)"]="12"
        cases["SUMSQ(A1:A3)"]="14"
        cases["SUMPRODUCT(A1:A3,B1:B3)"]="140"
        cases["DEVSQ(A1:A3)"]="2"
        cases["AVEDEV(1,3)"]="1"
        cases["VARP(1,3)"]="1"
        cases["STDEVP(1,3)"]="1"
        cases["GEOMEAN(2,8)"]="4"
        cases["HARMEAN(2,6)"]="3"
        cases["PERCENTILE(A1:A3,0.25)"]="1.5"
        cases["QUARTILE(A1:A3,3)"]="2.5"
        cases["CORREL(A1:A3,B1:B3)"]="1"
        cases["SLOPE(B1:B3,A1:A3)"]="10"
        cases["INTERCEPT(B1:B3,A1:A3)"]="0"
        cases["RSQ(B1:B3,A1:A3)"]="1"
        cases["ROWS(A1:B3)"]="3"
        cases["COLUMNS(A1:B3)"]="2"
        cases["EXACT(\"A\",\"a\")"]="FALSE"
        cases["FIND(\"史\",\"思想史\")"]="3"
        cases["SEARCH(\"a\",\"BA\")"]="2"
        cases["REPT(\"甲\",3)"]="甲甲甲"
        cases["REPLACE(\"ABCD\",2,2,\"X\")"]="AXD"
        cases["CLEAN(\"书\")"]="书"
        cases["PROPER(\"hello world\")"]="Hello World"
        cases["VALUE(\"123.5\")"]="123.5"
        cases["T(\"文献\")"]="文献"
        cases["N(TRUE)"]="1"
        cases["ISLOGICAL(FALSE)"]="TRUE"
        cases["ISNONTEXT(42)"]="TRUE"
        cases["TRUE()"]="TRUE"
        cases["FALSE()"]="FALSE"
        cases["TIME(12,0,0)"]="0.5"
        cases["HOUR(0.5)"]="12"
        cases["MINUTE(TIME(8,15,0))"]="15"
        cases["SECOND(TIME(8,0,12))"]="12"
        cases["COUNTIFS(A1:A3,\">1\",B1:B3,\"<30\")"]="1"
        cases["SUMIFS(B1:B3,A1:A3,\">1\")"]="50"
        cases["AVERAGEIFS(B1:B3,A1:A3,\">1\")"]="25"
        let original=[
            "SUM(A1:A3)":"6","PRODUCT(A1:A3)":"6","COUNT(A1:A4)":"3","COUNTA(A1:A4)":"4","COUNTBLANK(A1:A5)":"1",
            "MIN(A1:A3)":"1","MAX(A1:A3)":"3","AVERAGE(A1:A3)":"2","MEDIAN(4,3,8,1)":"3.5","LARGE(A1:A3,2)":"2","SMALL(A1:A3,1)":"1",
            "RANK(3,A1:A3)":"1","STDEV(A1:A3)":"1","VAR(A1:A3)":"1",
            "COUNTIF(A1:A3,\">=2\")":"2","SUMIF(A1:A3,\"<3\",B1:B3)":"30","AVERAGEIF(A1:A3,\">1\")":"2.5",
            "IF(1=1,\"及格\",1/0)":"及格","IFERROR(1/0,\"待定\")":"待定","AND(1<2,2<>3)":"TRUE","OR(FALSE,TRUE)":"TRUE","NOT(FALSE)":"TRUE",
            "ABS(-2)":"2","INT(-1.2)":"-2","ROUND(8.55,1)":"8.6","ROUNDUP(-1.2,0)":"-2","ROUNDDOWN(1.99,1)":"1.9",
            "MOD(-3,2)":"1","POWER(3,2)":"9","SQRT(9)":"3","SIGN(-4)":"-1","PI()":"3.14159265358979",
            "LEN(\"孔子\")":"2","LEFT(\"儒学\",1)":"儒","RIGHT(\"思想史\")":"史","MID(\"思想史\",2,1)":"想",
            "UPPER(\"ab\")":"AB","LOWER(\"Ab\")":"ab","TRIM(\" a  b \")":"a b","CONCATENATE(\"a\",\"B\")":"aB","SUBSTITUTE(\"天天\",\"天\",\"年\",2)":"天年",
            "DATE(1970,1,1)":"25569","YEAR(25569)":"1970","MONTH(25569)":"1","DAY(60)":"29",
            "XLOOKUP(2,A1:A3,B1:B3)":"20","INDEX(A1:B3,2,2)":"20","MATCH(2,A1:A3,0)":"2","VLOOKUP(3,A1:B3,2,FALSE)":"30","HLOOKUP(10,A1:B3,2,0)":"20",
            "ISBLANK(C5)":"TRUE","ISNUMBER(A1)":"TRUE","ISTEXT(A4)":"TRUE"]
        cases["ASINH(0)"]="0"
        cases["ACOSH(1)"]="0"
        cases["ATANH(0)"]="0"
        cases["ATAN2(1,0)"]="0"
        cases["COT(PI()/4)"]="1"
        cases["SEC(0)"]="1"
        cases["CSC(PI()/2)"]="1"
        cases["COTH(0)"]="#DIV/0!"
        cases["SECH(0)"]="1"
        cases["CSCH(0)"]="#DIV/0!"
        cases["ACOT(1)"]="0.785398163397448"
        cases["ACOTH(1)"]="#NUM!"
        cases["SQRTPI(0)"]="0"
        cases["FACTDOUBLE(7)"]="105"
        cases["COMBINA(3,2)"]="6"
        cases["PERMUTATIONA(3,2)"]="9"
        cases["MROUND(7,4)"]="8"
        cases["CEILING(7,3)"]="9"
        cases["FLOOR(7,3)"]="6"
        cases["ISEVEN(8)"]="TRUE"
        cases["ISODD(3)"]="TRUE"
        cases["DELTA(1,2)"]="0"
        cases["GESTEP(3,2)"]="1"
        cases["STANDARDIZE(90,80,5)"]="2"
        cases["MODE(2,3,2)"]="2"
        cases["PEARSON(A1:A3,B1:B3)"]="1"
        cases["FORECAST(4,B1:B3,A1:A3)"]="40"
        cases["TRIMMEAN(A1:A3,0.7)"]="2"
        cases["FISHER(0)"]="0"
        cases["FISHERINV(0)"]="0"
        cases["RANK.AVG(2,A1:A3)"]="2"
        cases["PMT(0,12,1200)"]="-100"
        cases["PV(0,12,-100)"]="1200"
        cases["FV(0,12,100)"]="-1200"
        cases["NPV(0.1,110)"]="100"
        cases["SLN(1000,100,5)"]="180"
        cases["SYD(1000,100,5,1)"]="300"
        cases["EFFECT(0.1,1)"]="0.1"
        cases["NOMINAL(0.1,1)"]="0.1"
        cases.merge(original){a,_ in a}
        XCTAssertEqual(Set(cases.keys.map{String($0.prefix(while:{$0 != "("}))}),Set(Functions.help.keys))
        var s=Sheet("学期")
        for i in 1...3{s.set("A\(i)",Cell("\(i)"));s.set("B\(i)",Cell("\(i*10)"))}
        s.set("A4",Cell("00123"))
        for (formula,result) in cases{
            s.set("D1",Cell("="+formula))
            XCTAssertEqual(Calculator(s).display("D1"),result,formula)
        }
    }
    func testDependencyAndErrors()throws{
        var b=Book();b.sheets.append(Sheet("总 评"))
        b.sheets[0].set("A1",Cell("80"));b.sheets[0].set("A2",Cell("90"))
        b.sheets[1].set("B1",Cell("=SUM(工作表1!$A$1:A2)"))
        b.sheets[1].set("B2",Cell("=B1*50%"))
        b.sheets[0].set("B1",Cell("='总 评'!B2"))
        b.sheets[0].set("C1",Cell("=1+2^3"))
        b.sheets[0].set("D1",Cell("='总 评'!D1"));b.sheets[1].set("D1",Cell("=工作表1!D1"))
        let calc=Calculator(b,0)
        XCTAssertEqual(calc.display("B1"),"85")
        XCTAssertEqual(calc.display("C1"),"9")
        let before=calc.evaluations
        b.sheets[0].set("A1",Cell("100"));calc.update(b,sheet:0,key:"A1")
        XCTAssertEqual(calc.display("C1"),"9")
        XCTAssertEqual(calc.evaluations,before)
        XCTAssertEqual(calc.display("B1"),"95")
        XCTAssertEqual(calc.display("D1"),"#CYCLE!")
        XCTAssertTrue(b.referenced(1))
        b.rename(1,to:"总分 统计")
        XCTAssertEqual(b.sheets[0].cells["B1"]?.raw,"='总分 统计'!B2")
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("cross.xlsx")
        try b.write(url)
        XCTAssertEqual(Calculator(try Book.read(url),0).display("B1"),"95")
    }
    func testTenThousandRows(){
        var b=Book()
        for row in 1...10000{
            b.sheets[0].set("A\(row)",Cell("1"))
            b.sheets[0].set("B\(row)",Cell("=A\(row)*2"))
        }
        b.sheets[0].set("C1",Cell("=SUM(B1:B10000)"))
        let calc=Calculator(b,0)
        XCTAssertEqual(calc.display("C1"),"20000")
        let before=calc.evaluations
        b.sheets[0].set("A512",Cell("5"))
        calc.update(b,sheet:0,key:"A512")
        XCTAssertEqual(calc.display("C1"),"20008")
        XCTAssertEqual(calc.evaluations-before,2)
    }
    func testErrors(){
        var s=Sheet("表")
        for (f,v) in ["=IFERROR(1/0,42)":"42","=VLOOKUP(1,A1:B3,2,TRUE)":"#MODE!","=1/0":"#DIV/0!","=缺表!A1":"#REF!","=SQRT(-1)":"#NUM!","=IF(FALSE,1/0,1)":"1","=SUM(A1:XFD1048576)":"#LIMIT!","=1+":"#VALUE!"]{
            s.set("D5",Cell(f));XCTAssertEqual(Calculator(s).display("D5"),v,f)
        }
    }
}
