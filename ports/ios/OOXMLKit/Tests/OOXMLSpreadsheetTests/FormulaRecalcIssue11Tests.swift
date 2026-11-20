import XCTest
@testable import OOXMLSpreadsheet

/// Ba lỗi tìm thấy khi đo `recalculate` trên 28 tệp khách (issue #11, bình luận 7040425462).
/// Dữ liệu ở đây tự dựng, không lấy từ tệp khách.
final class FormulaRecalcIssue11Tests: XCTestCase {
    func calc(_ formula: String, _ cells: [String: CellValue] = [:], other: [String: CellValue] = [:]) -> CellValue {
        let e = FormulaEngine()
        e.addSheet("S"); e.addSheet("T")
        for (k, v) in cells { e.setValue(v, sheet: "S", at: k) }
        for (k, v) in other { e.setValue(v, sheet: "T", at: k) }
        e.setFormula(formula, sheet: "S", at: "Z99")
        e.recalculate()
        return e.value(sheet: "S", at: "Z99")
    }

    /// Lỗi 1: tiêu chí là ô lỗi từng làm sập tiến trình (ép mở wildcard nil).
    func testSumifErrorCriterionDoesNotCrash() {
        let cells: [String: CellValue] = ["A1": .string("x"), "A2": .string("y"), "B1": .number(1), "B2": .number(2),
                                          "C1": .error("#N/A")]
        XCTAssertEqual(calc("SUMIF(A1:A2,C1,B1:B2)", cells), .number(0))
        XCTAssertEqual(calc("COUNTIF(A1:A2,C1)", cells), .number(0))
        // Tiêu chí lỗi vẫn khớp ô có CÙNG lỗi.
        var withErr = cells; withErr["A2"] = .error("#N/A")
        XCTAssertEqual(calc("SUMIF(A1:A2,C1,B1:B2)", withErr), .number(2))
    }

    /// Lỗi 2: vùng cả cột rộng hơn vùng dữ liệu từng vượt maxGridCells → #VALUE!.
    func testWholeColumnLookupWiderThanData() {
        var t: [String: CellValue] = ["A1": .string("Ma"), "B1": .string("Ten")]
        for i in 2...5 { t["A\(i)"] = .number(Double(i)); t["B\(i)"] = .number(Double(i * 10)) }
        XCTAssertEqual(calc("VLOOKUP(3,T!$A:$B,2,FALSE)", other: t), .number(30))
        XCTAssertEqual(calc("VLOOKUP(3,T!$A:$E,2,FALSE)", other: t), .number(30))
        XCTAssertEqual(calc("VLOOKUP(3,T!A:J,2,0)", other: t), .number(30))
        // Cột chỉ số nằm ngoài vùng dữ liệu nhưng trong vùng tra → 0, không phải #REF!.
        XCTAssertEqual(calc("VLOOKUP(3,T!$A:$E,5,FALSE)", other: t), .number(0))
        XCTAssertEqual(calc("VLOOKUP(99,T!$A:$E,2,FALSE)", other: t), .error("#N/A"))
        XCTAssertEqual(calc("MATCH(4,T!A:A,0)", other: t), .number(4))
        XCTAssertEqual(calc("INDEX(T!B:B,MATCH(4,T!A:A,0))", other: t), .number(40))
        // Tra gần đúng trên cả cột: khoá lớn hơn mọi giá trị → hàng cuối có dữ liệu.
        XCTAssertEqual(calc("VLOOKUP(100,T!$A:$C,2,TRUE)", other: t), .number(50))
    }

    /// Lỗi 3: công thức trỏ ô trống phải hiện 0 như Excel.
    func testReferenceToBlankCellIsZero() {
        XCTAssertEqual(calc("Z9"), .number(0))
        XCTAssertEqual(calc("T!XEV1"), .number(0))
        XCTAssertEqual(calc("Z9+0"), .number(0))
        // Chuỗi rỗng vẫn là chuỗi rỗng, không bị đổi thành 0.
        XCTAssertEqual(calc("\"\""), .string(""))
        XCTAssertEqual(calc("ISBLANK(Z9)"), .bool(true))
    }

    /// lan06: hai sheet tra chéo theo vùng A:G tạo vòng TĨNH nhưng khi tính thật không ô nào cần lại chính nó.
    func testCrossSheetRangeCycleThatIsNotRealIsComputed() {
        let e = FormulaEngine()
        e.addSheet("K"); e.addSheet("V")
        e.setValue(.string("a"), sheet: "K", at: "A1")
        e.setValue(.string("b"), sheet: "K", at: "A2")
        e.setValue(.number(7), sheet: "K", at: "C2")
        e.setFormula("SUMIF(V!A1:A5,\"x\",V!B1:B5)", sheet: "K", at: "B1")   // nằm trong K!A:G
        e.setValue(.string("x"), sheet: "V", at: "A1")
        e.setFormula("VLOOKUP(\"b\",K!$A:$G,3,FALSE)", sheet: "V", at: "B1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "V", at: "B1"), .number(7))
        XCTAssertEqual(e.value(sheet: "K", at: "B1"), .number(7))
        XCTAssertTrue(e.circularCells.isEmpty, "\(e.circularCells)")
    }

    /// Vòng thật vẫn bị phát hiện; ô chỉ phụ thuộc vòng không bị liệt kê là vòng.
    func testRealCycleStillDetected() {
        let e = FormulaEngine()
        e.addSheet("S")
        e.setFormula("B1+1", sheet: "S", at: "A1")
        e.setFormula("A1+1", sheet: "S", at: "B1")
        e.setFormula("A1*2", sheet: "S", at: "C1")
        e.recalculate()
        XCTAssertEqual(Set(e.circularCells.map { $0.ref.description }), ["A1", "B1"])
        XCTAssertEqual(e.value(sheet: "S", at: "A1"), .error("#REF!"))
        XCTAssertEqual(e.value(sheet: "S", at: "C1"), .error("#REF!"))
    }

    /// Cắt hàng cho họ SUMIF trên vùng cả cột phải giữ nguyên kết quả, kể cả đếm ô trống.
    func testWholeColumnConditionalAggregatesKeepSemantics() {
        var t: [String: CellValue] = [:]
        for i in 1...5 { t["A\(i)"] = .string(i % 2 == 0 ? "x" : "y"); t["B\(i)"] = .number(Double(i)) }
        let total = Double(CellReference.maxRow)
        XCTAssertEqual(calc("SUMIF(T!A:A,\"x\",T!B:B)", other: t), .number(6))
        XCTAssertEqual(calc("AVERAGEIF(T!A:A,\"y\",T!B:B)", other: t), .number(3))
        XCTAssertEqual(calc("COUNTIF(T!A:A,\"x\")", other: t), .number(2))
        XCTAssertEqual(calc("COUNTIF(T!A:A,\"\")", other: t), .number(total - 5))
        XCTAssertEqual(calc("COUNTIF(T!A:B,\"<>x\")", other: t), .number(2 * total - 2))
        XCTAssertEqual(calc("SUMIFS(T!B:B,T!A:A,\"x\",T!B:B,\">2\")", other: t), .number(4))
        XCTAssertEqual(calc("COUNTIFS(T!A:A,\"y\",T!B:B,\">1\")", other: t), .number(2))
        XCTAssertEqual(calc("COUNTIFS(T!C:C,\"\",T!D:D,\"\")", other: t), .number(total))
        XCTAssertEqual(calc("SUMPRODUCT(T!B:B,T!B:B)", other: t), .number(55))
        // Chiều cao khác nhau vẫn #VALUE! như Excel.
        XCTAssertEqual(calc("SUMIFS(T!B:B,T!A1:A5,\"x\")", other: t), .error("#VALUE!"))
    }

    /// Ô công thức trỏ ô trống được ô khác thấy là 0 (không phải trống) — như Excel.
    func testDependentSeesZero() {
        let e = FormulaEngine()
        e.addSheet("S")
        e.setFormula("Z9", sheet: "S", at: "A1")
        e.setFormula("ISBLANK(A1)", sheet: "S", at: "A2")
        e.setFormula("COUNT(A1)", sheet: "S", at: "A3")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "S", at: "A2"), .bool(false))
        XCTAssertEqual(e.value(sheet: "S", at: "A3"), .number(1))
    }
}
