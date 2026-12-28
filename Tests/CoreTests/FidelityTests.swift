import XCTest
@testable import Core
final class FidelityTests:XCTestCase{
    func testFormatting()throws{
        var b=Book(),s=Sheet("教学")
        var x=Cell("1234.5");x.formatCode="¥#,##0.00";x.edges=["bottom":Edge("double","235588")]
        XCTAssertEqual(x.formatted(x.raw),"¥1,234.50")
        s.set("A1",x)
        var y=Cell("甲乙");y.runs=[TextRun("甲",true,false,"112233"),TextRun("乙",false,true)]
        y.link="https://example.org/?a=1&b=2";s.set("C2",y)
        s.geometry.hiddenRows=[2,9];s.geometry.hiddenCols=[1,5]
        s.geometry.fixedRows=2;s.geometry.fixedCols=3
        b.sheets=[s,Sheet("备份")];b.sheets[1].visibility="hidden"
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("style.xlsx")
        try b.write(url)
        let file=try Book.read(url)
        XCTAssertEqual(file.sheets[0].cells,s.cells)
        XCTAssertEqual(file.sheets[1].visibility,"hidden")
        XCTAssertEqual(file.sheets[0].geometry,s.geometry)
    }
}
extension FidelityTests{
    func testVisibilityAndPrinting()throws{
        var s=Sheet("成绩")
        s.set("A1",Cell("姓名"));s.set("C4",Cell("结束"))
        s.geometry.hiddenRows=[1];s.geometry.hiddenCols=[1]
        var settings=PrintLayout();settings.repeatTop=true
        let pages=try PagePlan(s,settings)
        XCTAssertEqual(pages.pages[0].rows,[0,2,3])
        XCTAssertEqual(pages.pages[0].columns,[0,2])
        try s.shift(rows:true,at:0,delta:1)
        XCTAssertEqual(s.geometry.hiddenRows,[2])
        var money=Cell();money.formatCode="000000"
        XCTAssertEqual(money.formatted("123"),"000123")
        money.formatCode="yyyy年mm月dd日"
        XCTAssertEqual(money.formatted("25569"),"1970年01月01日")
    }
}
extension FidelityTests{
    func testBulkFallback()throws{
        let reader=LargeSheet("大表",[Format()],[])
        let key="<row r='1'><c r='A1' s='0' t='inlineStr'><is><t xml:space='preserve'>"
        let end="</t></is></c></row>"
        let value=String(repeating:"行",count:180000)
        let data=Data((key+value+"&amp;lt;"+end).utf8)
        XCTAssertTrue(reader.fastRows(data,0..<data.count))
        XCTAssertTrue(reader.sheet.cells["A1"]?.raw == value+"&lt;")
        let foreign=Data((key+value+"&#x41;"+end).utf8)
        XCTAssertFalse(reader.fastRows(foreign,0..<foreign.count))
        let unknown=Data((key+value+end+"<row r='2'><other/></row>").utf8)
        XCTAssertFalse(reader.fastRows(unknown,0..<unknown.count))
    }
}
