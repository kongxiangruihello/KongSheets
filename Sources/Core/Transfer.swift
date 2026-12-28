import Foundation

extension Book {
    public static func clipText(_ rows:[[String]]) -> String {
        rows.map { row in
            row.map { field in
                if field.isEmpty && row.count == 1 || field.unicodeScalars.contains(where: { $0 == "\"" || $0 == "\t" || $0 == "\r" || $0 == "\n" || $0 == "\u{feff}" }) {
                    return "\"" + field.replacingOccurrences(of:"\"",with:"\"\"") + "\""
                }
                return field
            }.joined(separator:"\t")
        }.joined(separator:"\n")
    }

    public static func delimited(_ text:String, tab:Bool, maxCells:Int) throws -> [[String]] {
        let limit=Failure("数据超过行列或单元格数量限制。")
        let malformed=Failure("引号未配对或结束引号后有多余字符。请检查原始数据。")
        var input=text.unicodeScalars.makeIterator()
        var ch=input.next()
        if ch == "\u{feff}" { ch=input.next() }
        let delimiter:Unicode.Scalar=tab ? "\t" : ","
        var rows=[[String]](), row=[String](), value="", quoted=false, closed=false, count=0
        func endField() throws {
            guard row.count<256, count<maxCells, rows.count<100000 else { throw limit }
            row.append(value)
            value=""
            closed=false
            count+=1
        }
        while let c=ch {
            ch=input.next()
            if quoted {
                if c != "\"" { value.unicodeScalars.append(c) }
                else if ch == "\"" { value.append("\""); ch=input.next() }
                else { quoted=false; closed=true }
            } else if c == delimiter { try endField() }
            else if c == "\r" || c == "\n" {
                if c == "\r" && ch == "\n" { ch=input.next() }
                try endField()
                rows.append(row)
                row=[]
            } else if closed { throw malformed }
            else if c == "\"" && value.isEmpty { quoted=true }
            else { value.unicodeScalars.append(c) }
        }
        if quoted { throw malformed }
        if closed || !row.isEmpty || !value.isEmpty || rows.isEmpty {
            try endField()
            rows.append(row)
        }
        return rows
    }

    public static func transposedValues(_ rows:[[String]]) throws -> [[String]] {
        guard let width=rows.first?.count, width>0, rows.count<=256,
              rows.allSatisfy({$0.count==width}) else {
            throw Failure("转置需要每行列数相同，且原区域不超过 256 行。")
        }
        return (0..<width).map { column in rows.map { $0[column] } }
    }
}
