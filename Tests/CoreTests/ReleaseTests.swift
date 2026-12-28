import XCTest
import Darwin
@testable import Core

final class ReleaseTests:XCTestCase{
    func testAdditionalCases(){
        var s=Sheet("学期")
        for (i,n) in [60,82,90,99,100].enumerated(){
            s.set(address(i,0),Cell(String(n)))
            s.set(address(i,1),Cell(i%2==0 ? "甲":"乙"))
        }
        let cases=["SUMIFS(A1:A5,B1:B5,\"甲\",A1:A5,\">=90\")":"190",
                   "AVERAGEIFS(A1:A5,B1:B5,\"乙\")":"90.5",
                   "COUNTIFS(A1:A5,\">=60\",A1:A5,\"<90\")":"2",
                   "COUNTIFS(A1:A5,\"<80\",B1:B2,\"甲\")":"#VALUE!",
                   "SUMPRODUCT(A1:A5,B1:B2)":"#VALUE!",
                   "PERCENTILE(A1:A5,0.5)":"90","TRUNC(-123.45,-1)":"-120",
                   "LOG(2,1)":"#DIV/0!","FACT(-1)":"#NUM!","COMBIN(3,5)":"#NUM!",
                   "REPT(\"文字\",99999999)":"#VALUE!","HOUR(TIME(28,11,0))":"4"]
        for (formula,expected) in cases{
            s.set("C1",Cell("="+formula))
            XCTAssertEqual(Calculator(s).display("C1"),expected,formula)
        }
    }
    func testRepeatedLargeWorkbook()throws{
        let u=FileManager.default.temporaryDirectory.appendingPathComponent("session-load.xlsx")
        defer{try? FileManager.default.removeItem(at:u)}
        var b=Book()
        for r in 0..<20000{
            b.sheets[0].set(address(r,0),Cell("教学资料 \(r)"))
            b.sheets[0].set(address(r,1),Cell(String(r)))
            b.sheets[0].set(address(r,2),Cell("=B\(r+1)+1"))
        }
        try b.write(u)
        var peaks=[Int]()
        for _ in 0..<3{
            try autoreleasepool{
                let read=try Book.read(u)
                XCTAssertEqual(read.sheets[0].cells,b.sheets[0].cells)
                XCTAssertEqual(Calculator(read,0).display("C20000"),"20000")
            }
            var info=rusage()
            if getrusage(RUSAGE_SELF,&info)==0{peaks.append(Int(info.ru_maxrss)/1048576)}
        }
        print("Three repeated reads of 60000 cells: test process peak RSS in MiB \(peaks)")
    }
}
