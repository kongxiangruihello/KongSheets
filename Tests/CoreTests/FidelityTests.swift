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
