import Foundation
import XCTest
import Core

final class TransferTests:XCTestCase {
    func testClipboard()throws{
        let rows=[["首行\r\n末行","A\tB","他说\"好\"",""],["\u{feff}内容"],[""]]
        XCTAssertEqual(try Book.delimited(Book.clipText(rows),tab:true,maxCells:6),rows)
        XCTAssertThrowsError(try Book.delimited("\"错行\n下一行",tab:true,maxCells:10))
        XCTAssertThrowsError(try Book.delimited("A\tB",tab:true,maxCells:1))
    }
    func testTranspose()throws{
        XCTAssertEqual(try Book.transposedValues([["1","2","3"],["4","5","6"]]),[["1","4"],["2","5"],["3","6"]])
        XCTAssertThrowsError(try Book.transposedValues([["A"],["A","B"]]))
    }
    func testFiles()throws{
        let text="段一\r\n段二\t\"引用\",末尾"
        var b=Book()
        b.sheets[0].set("A1",Cell(text))
        b.sheets[0].set("B2",Cell("=1+2"))
        for ext in ["csv","tsv"]{
            let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+"."+ext)
            defer{try? FileManager.default.removeItem(at:url)}
            let output=b.csv(0,separator:ext=="csv" ? "," : "\t")
            for encoding in [String.Encoding.utf8,.utf16]{
                try output.write(to:url,atomically:true,encoding:encoding)
                let sheet=try Book.read(url).sheets[0]
                XCTAssertEqual(sheet.cells["A1"]?.raw,text)
                XCTAssertEqual(sheet.cells["B2"]?.raw,"3")
            }
        }
    }
}
