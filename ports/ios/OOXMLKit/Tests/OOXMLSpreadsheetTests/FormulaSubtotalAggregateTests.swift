import XCTest
import OOXMLTestSupport
@testable import OOXMLSpreadsheet

/// M7 lát 72: SUBTOTAL + AGGREGATE (INBOX-MAC #17).
/// Dữ liệu: A=1..5; B=10,20,30,40,50; C1="x", C2=TRUE; D1=1/0; K=1,2,2,3,3,3.
/// Hàng 3 ẩn tay. Chuẩn Excel (golden-batch1-math + tài liệu MS); khác biệt đã
/// biết với LO ghi trong từng test (probe-lat72, probe-lat72b).
final class FormulaSubtotalAggregateTests: XCTestCase {
    func n(_ d: Double) -> CellValue { .number(d) }
    func err(_ e: String) -> CellValue { .error(e) }

    /// `formulas` đăng ký trước khi tính (cho ô chứa SUBTOTAL/AGGREGATE lồng nhau).
    func calc(_ formula: String, _ cells: [String: CellValue] = [:],
              formulas: [String: String] = [:], hiddenRows: [Int] = []) -> CellValue {
        let e = FormulaEngine()
        e.addSheet("Sheet1")
        for (k, v) in cells { e.setValue(v, sheet: "Sheet1", at: k) }
        for (k, f) in formulas { e.setFormula(f, sheet: "Sheet1", at: k) }
        for r in hiddenRows { e.setRowHidden(sheet: "Sheet1", row: r, hidden: true) }
        e.setFormula(formula, sheet: "Sheet1", at: "Z99")
        e.recalculate()
        return e.value(sheet: "Sheet1", at: "Z99")
    }

    func num(_ formula: String, _ cells: [String: CellValue] = [:],
             formulas: [String: String] = [:], hiddenRows: [Int] = []) -> Double {
        if case .number(let d) = calc(formula, cells, formulas: formulas, hiddenRows: hiddenRows) { return d }
        XCTFail("mong số, nhận \(calc(formula, cells, formulas: formulas, hiddenRows: hiddenRows)) cho \(formula)")
        return .nan
    }

    var data: [String: CellValue] {
        ["A1": n(1), "A2": n(2), "A3": n(3), "A4": n(4), "A5": n(5),
         "B1": n(10), "B2": n(20), "B3": n(30), "B4": n(40), "B5": n(50),
         "C1": .string("x"), "C2": .bool(true),
         "K1": n(1), "K2": n(2), "K3": n(2), "K4": n(3), "K5": n(3), "K6": n(3)]
    }

    var withError: [String: CellValue] {
        var d = data
        d["D1"] = .error("#DIV/0!")
        return d
    }

    // MARK: SUBTOTAL cơ bản (golden-batch1-math, A=1..5)

    func testSubtotalBasic() {
        XCTAssertEqual(num("SUBTOTAL(9,A1:A5)", data), 15, accuracy: 1e-9)
        XCTAssertEqual(num("SUBTOTAL(1,A1:A5)", data), 3, accuracy: 1e-9)
        XCTAssertEqual(num("SUBTOTAL(2,A1:A5)", data), 5, accuracy: 1e-9)
        XCTAssertEqual(num("SUBTOTAL(4,A1:A5)", data), 5, accuracy: 1e-9)
        XCTAssertEqual(num("SUBTOTAL(5,A1:A5)", data), 1, accuracy: 1e-9)
        XCTAssertEqual(num("SUBTOTAL(6,A1:A5)", data), 120, accuracy: 1e-9)
        XCTAssertEqual(num("SUBTOTAL(7,A1:A5)", data), 1.5811388300841898, accuracy: 1e-9)
        XCTAssertEqual(num("SUBTOTAL(8,A1:A5)", data), 1.4142135623730951, accuracy: 1e-9)
        XCTAssertEqual(num("SUBTOTAL(10,A1:A5)", data), 2.5, accuracy: 1e-9)
        XCTAssertEqual(num("SUBTOTAL(11,A1:A5)", data), 2, accuracy: 1e-9)
        XCTAssertEqual(num("SUBTOTAL(9,B1:B5)", data), 150, accuracy: 1e-9)
    }

    /// Chữ/logic trong vùng bị bỏ qua (trừ COUNTA): COUNT(A:C)=10, AVERAGE=16.5.
    /// LO đếm TRUE thành số (COUNT=11, AVERAGE=15.09) — khác biệt đã biết, theo Excel.
    func testSubtotalIgnoresTextAndLogicalInRefs() {
        XCTAssertEqual(num("SUBTOTAL(2,A1:C5)", data), 10, accuracy: 1e-9)
        XCTAssertEqual(num("SUBTOTAL(3,A1:C5)", data), 12, accuracy: 1e-9, "10 số + \"x\" + TRUE")
        XCTAssertEqual(num("SUBTOTAL(1,A1:C5)", data), 16.5, accuracy: 1e-9)
        XCTAssertEqual(num("SUBTOTAL(9,A1:C5)", data), 165, accuracy: 1e-9)
    }

    // MARK: Hàng ẩn tay (mã 101–111)

    func testSubtotalHiddenRows() {
        XCTAssertEqual(num("SUBTOTAL(109,A1:A5)", data, hiddenRows: [3]), 12, accuracy: 1e-9)
        XCTAssertEqual(num("SUBTOTAL(101,A1:A5)", data, hiddenRows: [3]), 3, accuracy: 1e-9)
        XCTAssertEqual(num("SUBTOTAL(102,A1:A5)", data, hiddenRows: [3]), 4, accuracy: 1e-9)
        XCTAssertEqual(num("SUBTOTAL(103,A1:C5)", data, hiddenRows: [3]), 10, accuracy: 1e-9)
        XCTAssertEqual(num("SUBTOTAL(109,B1:B5)", data, hiddenRows: [3]), 120, accuracy: 1e-9)
        // Mã 1–11 vẫn tính cả hàng ẩn.
        XCTAssertEqual(num("SUBTOTAL(9,A1:A5)", data, hiddenRows: [3]), 15, accuracy: 1e-9)
        // Ô đơn bị ẩn: 109 → 0, 9 → giá trị ô.
        XCTAssertEqual(num("SUBTOTAL(109,A3)", data, hiddenRows: [3]), 0, accuracy: 1e-9)
        XCTAssertEqual(num("SUBTOTAL(9,A3)", data, hiddenRows: [3]), 3, accuracy: 1e-9)
    }

    // MARK: Hàm lồng nhau (theo tài liệu Excel: bỏ qua dù trong vùng hay đối số riêng)

    func testSubtotalIgnoresNested() {
        let f = ["F1": "=SUBTOTAL(9,A1:A5)"]
        XCTAssertEqual(num("SUBTOTAL(9,A1:A5,F1)", data, formulas: f), 15, accuracy: 1e-9,
                       "LO đếm đối số riêng thành 30 — khác biệt đã biết, theo Excel")
        XCTAssertEqual(num("SUBTOTAL(9,H1:H3)", data,
                           formulas: ["H1": "=1", "H2": "=SUBTOTAL(9,A1:A2)", "H3": "=3"]),
                       4, accuracy: 1e-9, "1 + 3, bỏ H2 lồng trong vùng (LO khớp: 4)")
    }

    func testAggregateIgnoresNestedByOptions() {
        let f = ["F1": "=SUBTOTAL(9,A1:A5)"]
        XCTAssertEqual(num("AGGREGATE(9,0,A1:A5,F1)", data, formulas: f), 15, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(9,4,A1:A5,F1)", data, formulas: f), 30, accuracy: 1e-9,
                       "options 4–7 không bỏ hàm lồng")
        XCTAssertEqual(num("AGGREGATE(9,0,H1:H3)", data,
                           formulas: ["H1": "=1", "H2": "=SUBTOTAL(9,A1:A2)", "H3": "=3"]),
                       4, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(9,4,H1:H3)", data,
                           formulas: ["H1": "=1", "H2": "=SUBTOTAL(9,A1:A2)", "H3": "=3"]),
                       7, accuracy: 1e-9, "1 + 3 + 3, options 4 giữ hàm lồng")
    }

    // MARK: AGGREGATE options bỏ hàng ẩn / bỏ lỗi

    func testAggregateOptions() {
        XCTAssertEqual(num("AGGREGATE(9,0,A1:A5)", data, hiddenRows: [3]), 15, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(9,4,A1:A5)", data, hiddenRows: [3]), 15, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(9,1,A1:A5)", data, hiddenRows: [3]), 12, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(9,5,A1:A5)", data, hiddenRows: [3]), 12, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(9,1,A3)", data, hiddenRows: [3]), 0, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(9,2,D1:D1)", withError), 0, accuracy: 1e-9, "bỏ lỗi trong vùng")
        XCTAssertEqual(num("AGGREGATE(9,6,D1:D1)", withError), 0, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(9,3,D1:D1)", withError, hiddenRows: [1]), 0, accuracy: 1e-9,
                       "bỏ hàng ẩn + lỗi")
        XCTAssertEqual(calc("AGGREGATE(9,0,D1:D1)", withError), err("#DIV/0!"), "không bỏ lỗi thì lan truyền")
        XCTAssertEqual(num("AGGREGATE(9,2,NA())", data), 0, accuracy: 1e-9, "bỏ cả lỗi trực tiếp (LO khớp)")
        XCTAssertEqual(num("AGGREGATE(9,6,1/0)", data), 0, accuracy: 1e-9)
        XCTAssertEqual(calc("AGGREGATE(9,0,NA())", data), err("#N/A"))
    }

    // MARK: AGGREGATE mã 1–13 và mã k 14–19 (golden-batch1-math)

    func testAggregateCodes() {
        XCTAssertEqual(num("AGGREGATE(9,6,A1:A5)", data), 15, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(4,6,A1:A5)", data), 5, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(1,6,A1:A5)", data), 3, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(1,0,A1:C5)", data), 16.5, accuracy: 1e-9, "theo Excel, TRUE trong vùng bị bỏ")
        XCTAssertEqual(num("AGGREGATE(2,0,A1:C5)", data), 10, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(3,0,A1:C5)", data), 12, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(6,0,A1:A5)", data), 120, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(7,0,A1:A5)", data), 1.5811388300841898, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(8,0,A1:A5)", data), 1.4142135623730951, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(10,0,A1:A5)", data), 2.5, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(11,0,A1:A5)", data), 2, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(12,0,K1:K6)", data), 2.5, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(13,0,K1:K6)", data), 3, accuracy: 1e-9)
    }

    func testAggregateKFunctions() {
        XCTAssertEqual(num("AGGREGATE(14,6,A1:A5,2)", data), 4, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(15,6,A1:A5,2)", data), 2, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(16,0,A1:A5,0.25)", data), 2, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(17,0,A1:A5,1)", data), 2, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(18,0,A1:A5,0.5)", data), 3, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(19,0,A1:A5,2)", data), 3, accuracy: 1e-9)
        XCTAssertEqual(calc("AGGREGATE(14,0,A1:A5,0)", data), err("#NUM!"))
        XCTAssertEqual(calc("AGGREGATE(14,0,A1:A5,6)", data), err("#NUM!"))
        XCTAssertEqual(calc("AGGREGATE(16,0,A1:A5,2)", data), err("#NUM!"), "k PERCENTILE.INC ngoài [0,1]")
        XCTAssertEqual(calc("AGGREGATE(18,0,A1:A5,1)", data), err("#NUM!"), "k PERCENTILE.EXC ngoài (0,1)")
    }

    // MARK: Đối số trực tiếp + lỗi mã

    func testDirectArgsAndBadCodes() {
        XCTAssertEqual(num("SUBTOTAL(9,5)", data), 5, accuracy: 1e-9)
        XCTAssertEqual(num("AGGREGATE(9,4,5,6)", data), 11, accuracy: 1e-9)
        XCTAssertEqual(num("SUBTOTAL(3,\"x\")", data), 1, accuracy: 1e-9)
        XCTAssertEqual(calc("SUBTOTAL(9,\"x\")", data), err("#VALUE!"))
        XCTAssertEqual(calc("SUBTOTAL(9,NA())", data), err("#N/A"))
        XCTAssertEqual(calc("SUBTOTAL(9,D1:D1)", withError), err("#DIV/0!"))
        XCTAssertEqual(calc("SUBTOTAL(12,A1:A5)", data), err("#VALUE!"))
        XCTAssertEqual(calc("SUBTOTAL(0,A1:A5)", data), err("#VALUE!"))
        XCTAssertEqual(calc("SUBTOTAL(112,A1:A5)", data), err("#VALUE!"))
        XCTAssertEqual(calc("AGGREGATE(20,0,A1:A5)", data), err("#VALUE!"))
        XCTAssertEqual(calc("AGGREGATE(9,8,A1:A5)", data), err("#VALUE!"))
        XCTAssertEqual(calc("AGGREGATE(14,0,A1:A5)", data), err("#VALUE!"), "thiếu k")
        XCTAssertEqual(calc("SUBTOTAL(9)", data), err("#VALUE!"), "thiếu vùng")
    }

    // MARK: Cầu nối workbook — hàng ẩn trong tệp thật đi qua engine

    func testBridgeLoadsHiddenRows() throws {
        let wb = try Workbook(data: Fixtures.data("xlsx/rich-excel.xlsx"))
        let ws = try wb.worksheet(named: "Dữ liệu")
        try ws.setRowHidden(row: 4, hidden: true) // E4 = 13.200.000
        try ws.setFormula("=SUBTOTAL(109,E2:E6)", at: "Z1")
        try ws.setFormula("=SUBTOTAL(9,E2:E6)", at: "Z2")
        XCTAssertEqual(ws.hiddenRows, [4])
        let e = try FormulaEngine(workbook: wb)
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Dữ liệu", at: "Z1"), .number(46640000),
                       "59.840.000 − 13.200.000 (hàng 4 ẩn)")
        XCTAssertEqual(e.value(sheet: "Dữ liệu", at: "Z2"), .number(59840000), "mã 9 tính cả hàng ẩn")
    }
}
