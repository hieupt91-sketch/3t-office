import XCTest
@testable import OOXMLSpreadsheet

/// Đệm vùng dùng chung và lọc neo tràn chỉ được làm nhanh hơn, không được đổi kết quả.
final class FormulaSharedRangeTests: XCTestCase {
    /// Mỗi công thức viết thẳng vùng (dùng đệm) phải bằng đúng công thức đó qua OFFSET (không bao giờ dùng đệm).
    func testCachedLookupsMatchUncachedOnes() {
        let e = FormulaEngine()
        e.addSheet("S")
        let keys: [CellValue] = [.number(1), .string("Bút"), .string("bút"), .string("Bu\u{301}t"), .string("7"), .number(7),
                                 .bool(true), .empty, .string("a*b"), .error("#N/A"), .number(-0.5), .string(""), .string("Straße")]
        for r in 1...120 {
            e.setValue(keys[(r * 5) % keys.count], sheet: "S", at: "A\(r)")
            e.setFormula("ROW()*2", sheet: "S", at: "B\(r)")
        }
        let probes = ["1", "\"bút\"", "\"BÚT\"", "\"Bu\u{301}t\"", "\"7\"", "7", "TRUE", "\"a*b\"", "\"a~*b\"", "\"*út\"", "\"không có\"", "\"ß\"", "\"STRASSE\"", "\"straße\"", "\"\"", "\">0\"", "\"<>7\"", "-0.5"]
        var pairs: [(String, String, String)] = []
        var row = 0
        let dynamic = "OFFSET($A$1,0,0,120,1)", table = "OFFSET($A$1,0,0,120,2)"
        for _ in 0..<2 {
            for p in probes {
                for (fast, slow) in [
                    ("VLOOKUP(\(p),$A$1:$B$120,2,FALSE)", "VLOOKUP(\(p),\(table),2,FALSE)"),
                    ("MATCH(\(p),$A$1:$A$120,0)", "MATCH(\(p),\(dynamic),0)"),
                    ("COUNTIF($A$1:$A$120,\(p))", "COUNTIF(\(dynamic),\(p))"),
                    ("COUNTIFS($A$1:$A$120,\(p),$B$1:$B$120,\">50\")", "COUNTIFS(\(dynamic),\(p),OFFSET($B$1,0,0,120,1),\">50\")"),
                    ("SUMIFS($B$1:$B$120,$A$1:$A$120,\(p),$B$1:$B$120,\"<200\")",
                     "SUMIFS(OFFSET($B$1,0,0,120,1),\(dynamic),\(p),OFFSET($B$1,0,0,120,1),\"<200\")"),
                    ("AVERAGEIFS($B$1:$B$120,$A$1:$A$120,\(p))", "AVERAGEIFS(OFFSET($B$1,0,0,120,1),\(dynamic),\(p))"),
                    ("MAXIFS(B:B,A:A,\(p))", "MAXIFS(OFFSET($B$1,0,0,120,1),\(dynamic),\(p))"),
                    ("MINIFS($A$1:$A$120,$A$1:$A$120,\(p))", "MINIFS(\(dynamic),\(dynamic),\(p))"),
                    ("SUMIF($A$1:$A$120,\(p),$B$1:$B$120)", "SUMIF(\(dynamic),\(p),OFFSET($B$1,0,0,120,1))"),
                ] {
                    row += 1
                    e.setFormula(fast, sheet: "S", at: "D\(row)")
                    e.setFormula(slow, sheet: "S", at: "E\(row)")
                    pairs.append((fast, "D\(row)", "E\(row)"))
                }
            }
        }
        e.recalculate()
        for (text, fast, slow) in pairs {
            XCTAssertEqual(e.value(sheet: "S", at: fast), e.value(sheet: "S", at: slow), text)
        }
        XCTAssertEqual(e.value(sheet: "S", at: "D3"), .number(9)) // COUNTIF số 1: 120 ô, 13 giá trị xoay vòng
    }

    /// Sửa ô nguồn thì lần tính sau không được dùng chỉ mục cũ.
    func testCachesDoNotOutliveOneRecalculation() {
        let e = FormulaEngine()
        e.addSheet("S")
        for r in 1...100 { e.setValue(.number(Double(r)), sheet: "S", at: "A\(r)") }
        for r in 1...4 { e.setFormula("COUNTIF($A$1:$A$100,5)+MATCH(9,$A$1:$A$100,0)", sheet: "S", at: "C\(r)") }
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "S", at: "C4"), .number(10))
        e.setValue(.number(5), sheet: "S", at: "A1"); e.setValue(.number(9), sheet: "S", at: "A2")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "S", at: "C4"), .number(4))
    }

    /// Vùng dùng chung gồm nhiều ô công thức: thứ tự tính và vòng thật vẫn đúng.
    func testSharedRangeOfFormulasKeepsOrderAndRealCycles() {
        let e = FormulaEngine()
        e.addSheet("S")
        for r in 1...50 {
            e.setFormula(r == 50 ? "7" : "B\(r + 1)+1", sheet: "S", at: "B\(r)")
            e.setFormula("SUM($B$1:$B$50)", sheet: "S", at: "C\(r)")
        }
        e.recalculate()
        let total = Double((0..<50).reduce(0) { $0 + 7 + $1 })
        for r in [1, 25, 50] { XCTAssertEqual(e.value(sheet: "S", at: "C\(r)"), .number(total)) }
        e.setFormula("C1", sheet: "S", at: "B50")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "S", at: "C1"), .error("#REF!"))
        XCTAssertTrue(e.circularCells.contains(CellAddress(sheet: "S", ref: CellReference(column: 3, row: 1))))
    }

    /// Sổ kế toán tổng hợp theo mã trên toàn cột, có cả mã không tồn tại: thời gian phải tăng theo số dòng, không theo bình phương.
    func testWholeColumnLedgerStaysFast() {
        let e = FormulaEngine()
        e.addSheet("S")
        let n = 5000
        for r in 1...n {
            e.setValue(.string("Mã \(r % 500)"), sheet: "S", at: "A\(r)")
            e.setValue(.number(Double(r)), sheet: "S", at: "B\(r)")
            e.setFormula("SUMIFS(B:B,A:A,A\(r),B:B,\">0\")", sheet: "S", at: "D\(r)")
            e.setFormula("IFERROR(VLOOKUP(\"Thiếu \(r)\",A:B,2,0),-1)", sheet: "S", at: "E\(r)")
        }
        let start = Date()
        e.recalculate()
        XCTAssertLessThan(Date().timeIntervalSince(start), 20)
        XCTAssertEqual(e.value(sheet: "S", at: "D1"), .number(Double(stride(from: 1, through: n, by: 500).reduce(0, +))))
        XCTAssertEqual(e.value(sheet: "S", at: "E5000"), .number(-1))
    }

    func testOnlyProvablySingleValuedFormulasSkipSpillSearch() throws {
        func single(_ text: String) throws -> Bool { try FormulaParser.parse(text).isAlwaysSingleValue }
        for text in ["A1*2", "SUM(A1:A9)", "IF(A1>0,SUM(B1:B3),\"\")", "VLOOKUP(A1,B:C,2,FALSE)", "INDEX(B1:B9,MATCH(A1,A1:A9,0))",
                     "INDEX(B1:C9,2,1)", "SUMIFS(A1:A9,B1:B9,C1,D1:D9,\">2\")", "-A1%"] {
            XCTAssertTrue(try single(text), text)
        }
        for text in ["A1:A3", "A1:A3*2", "IF(A1:A3>0,1,0)", "SUMIF(A1:A9,C1:C3,B1:B9)", "INDEX(B1:C9,2)", "INDEX(B1:B9,0)", "INDEX(B1:B9,A1)",
                     "VLOOKUP(A1:A3,B:C,2,FALSE)", "VLOOKUP(A1,B:D,{2,3},FALSE)", "SEQUENCE(3)", "UNIQUE(A1:A9)", "XLOOKUP(A1,B1:B9,C1:D9)", "OFFSET(A1,0,0,3)",
                     "TenVung", "COUNTIFS(A1:A9,C1:C2)", "{1,2}", "A1#", "LET(x,A1:A3,x)"] {
            XCTAssertFalse(try single(text), text)
        }
    }

    /// Bảng danh mục 200 hàng × 3.000 hàng tra: trước đây dựng 600.000 cạnh phụ thuộc và lưới mới cho mỗi công thức.
    func testLookupHeavySheetStaysFast() {
        let e = FormulaEngine()
        e.addSheet("S")
        for r in 1...3000 {
            e.setValue(.number(Double(r)), sheet: "S", at: "A\(r)")
            e.setFormula("A\(r)*2", sheet: "S", at: "B\(r)")
            e.setFormula("VLOOKUP(\((r * 7) % 200 + 1),$A$1:$B$200,2,FALSE)", sheet: "S", at: "C\(r)")
            e.setFormula("COUNTIF(A:A,A\(r))", sheet: "S", at: "D\(r)")
        }
        let start = Date()
        e.recalculate()
        XCTAssertLessThan(Date().timeIntervalSince(start), 20)
        XCTAssertEqual(e.value(sheet: "S", at: "C3000"), .number(2))
        XCTAssertEqual(e.value(sheet: "S", at: "D3000"), .number(1))
    }
}
