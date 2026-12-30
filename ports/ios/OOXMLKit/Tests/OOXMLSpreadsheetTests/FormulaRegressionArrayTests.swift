import XCTest
@testable import OOXMLSpreadsheet

/// M7 lát 71: TREND, GROWTH, LINEST, LOGEST, COVAR, GAMMA (INBOX-MAC #17).
/// Giá trị kỳ vọng theo probe LibreOffice 24.2.7.2 (probe-lat71, probe-lat71b)
/// + quy tắc Excel đã biết: hệ số LINEST/LOGEST đảo thứ tự cột x, chặn
/// cuối; stats 5 hàng: hệ số, sai số chuẩn, R² + SE_y, F + df, SSreg + SSresid.
/// Khác biệt đã biết với LO (ghi trong code): lệch số quan sát → #N/A
/// (LO #VALUE!); y ≤ 0 với GROWTH/LOGEST → #NUM! (LO #VALUE!);
/// GAMMA(0)/GAMMA(nguyên âm) → #NUM! (LO #VALUE!).
final class FormulaRegressionArrayTests: XCTestCase {
    func n(_ d: Double) -> CellValue { .number(d) }
    func err(_ e: String) -> CellValue { .error(e) }

    private func engine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        return e
    }

    private func calc(_ e: FormulaEngine, _ formula: String, at: String = "Z99") -> CellValue {
        e.setFormula(formula, sheet: "Data", at: at)
        e.recalculate()
        return e.value(sheet: "Data", at: at)
    }

    private func num(_ e: FormulaEngine, _ formula: String) -> Double {
        if case .number(let d) = calc(e, formula) { return d }
        XCTFail("mong số, nhận \(calc(e, formula)) cho \(formula)")
        return .nan
    }

    /// Đặt công thức mảng (CSE) lên vùng rồi đọc toàn bộ giá trị theo thứ tự hàng.
    private func cse(_ e: FormulaEngine, _ formula: String, _ range: String) -> [CellValue] {
        let r = CellRange(range)!
        e.setArrayFormula(formula, sheet: "Data", range: r)
        e.recalculate()
        var out: [CellValue] = []
        for row in r.start.row...r.end.row {
            for col in r.start.column...r.end.column {
                out.append(e.value(sheet: "Data", at: CellReference(column: col, row: row).a1))
            }
        }
        return out
    }

    /// So sánh lưới số với sai số cho phép (dùng cho kết quả mảng động).
    private func checkNums(_ got: [CellValue], _ want: [Double], _ message: String = "",
                           accuracy: Double = 1e-9,
                           file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(got.count, want.count, "số ô khác nhau: \(got) vs \(want) — \(message)", file: file, line: line)
        for (g, w) in zip(got, want) {
            if case .number(let d) = g {
                XCTAssertEqual(d, w, accuracy: accuracy, message, file: file, line: line)
            } else {
                XCTFail("mong số \(w), nhận \(g) — \(message)", file: file, line: line)
            }
        }
    }

    /// x = 1..5 (A), y = 2, 4, 5, 4, 5 (B): slope 0.6, intercept 2.2, RSQ 0.6.
    /// x = 1..5 (C), y = 2, 4, 8, 16, 32 (D): y = 2^x.
    /// x1 = 1..5 (E), x2 = 1, 3, 2, 5, 4 (F), y = 6, 14, 13, 24, 23 (G) = 2*x1 + 3*x2 + 1.
    private func loadData(_ e: FormulaEngine) {
        let vals: [String: Double] = [
            "A1": 1, "A2": 2, "A3": 3, "A4": 4, "A5": 5,
            "B1": 2, "B2": 4, "B3": 5, "B4": 4, "B5": 5,
            "C1": 1, "C2": 2, "C3": 3, "C4": 4, "C5": 5,
            "D1": 2, "D2": 4, "D3": 8, "D4": 16, "D5": 32,
            "E1": 1, "E2": 2, "E3": 3, "E4": 4, "E5": 5,
            "F1": 1, "F2": 3, "F3": 2, "F4": 5, "F5": 4,
            "G1": 6, "G2": 14, "G3": 13, "G4": 24, "G5": 23,
        ]
        for (k, v) in vals { e.setValue(.number(v), sheet: "Data", at: k) }
    }

    // MARK: TREND

    func testTrendBasic() {
        let e = engine(); loadData(e)
        checkNums(cse(e, "=TREND(B1:B5,A1:A5)", "H1:H5"), [2.8, 3.4, 4, 4.6, 5.2],
                  "0.6x + 2.2, khớp probe-lat71")
        checkNums(cse(e, "=TREND(B1:B5,A1:A5,{6;7})", "H1:H2"), [5.8, 6.4],
                  "new_x mảng dọc")
        checkNums(cse(e, "=TREND(B1:B5,A1:A5,,FALSE)", "H1:H5"), [1.2, 2.4, 3.6, 4.8, 6],
                  "const=FALSE: slope 66/55 = 1.2, khớp probe-lat71")
    }

    func testTrendSingleCellAndRow() {
        let e = engine(); loadData(e)
        XCTAssertEqual(num(e, "=TREND(B1:B5,A1:A5,6)"), 5.8, accuracy: 1e-9, "new_x vô hướng → 1 ô")
        XCTAssertEqual(num(e, "=TREND(B1:B5,A1:A5)"), 2.8, accuracy: 1e-9,
                       "mảng nhiều phần tử ở ô đơn → góc trên-trái 2.8 (lát 90)")
        checkNums(cse(e, "=TREND({2,4,5,4,5},{1,2,3,4,5})", "H1:L1"), [2.8, 3.4, 4, 4.6, 5.2],
                  "known_y dạng hàng → kết quả hàng")
        checkNums(cse(e, "=TREND(B1:B5,A1:A5,{6,7})", "H1:I1"), [5.8, 6.4],
                  "new_x dạng hàng → kết quả hàng")
    }

    func testTrendIgnoresTextInRange() {
        let e = engine(); loadData(e)
        e.setValue(.string("t"), sheet: "Data", at: "B3")
        // Bỏ cặp (5,3): còn (2,1),(4,2),(4,4),(5,5) → slope 0.6, intercept 1.95.
        checkNums(cse(e, "=TREND(B1:B5,A1:A5)", "H1:H4"), [2.55, 3.15, 4.35, 4.95],
                  "ô chữ trong vùng bị bỏ cùng cặp, như SLOPE")
    }

    // MARK: GROWTH

    func testGrowthBasic() {
        let e = engine(); loadData(e)
        checkNums(cse(e, "=GROWTH(D1:D5,C1:C5)", "H1:H5"), [2, 4, 8, 16, 32],
                  "2^x, khớp probe-lat71")
        XCTAssertEqual(num(e, "=GROWTH(D1:D5,C1:C5,6)"), 64, accuracy: 1e-9, "new_x vô hướng")
        checkNums(cse(e, "=GROWTH(D1:D5,C1:C5,,FALSE)", "H1:H1"), [2],
                  "const=FALSE: exp(0.6931·1) = 2, khớp probe-lat71")
    }

    // MARK: LINEST

    func testLinestBasic() {
        let e = engine(); loadData(e)
        checkNums(cse(e, "=LINEST(B1:B5,A1:A5)", "H1:I1"), [0.6, 2.2], "slope, chặn")
        checkNums(cse(e, "=LINEST(B1:B5,A1:A5,FALSE)", "H1:I1"), [1.2, 0],
                  "const=FALSE: chặn 0, khớp probe-lat71")
        checkNums(cse(e, "=LINEST({3,5,7,9,11},{1,2,3,4,5})", "H1:I1"), [2, 1],
                  "đường y = 2x + 1")
        XCTAssertEqual(num(e, "=INDEX(LINEST(B1:B5,A1:A5),1,1)"), 0.6, accuracy: 1e-9,
                       "ô đơn lấy phần tử đầu qua INDEX")
    }

    func testLinestStats() {
        let e = engine(); loadData(e)
        let got = cse(e, "=LINEST(B1:B5,A1:A5,TRUE,TRUE)", "H1:I5")
        // Hàng 1: hệ số; hàng 2: sai số chuẩn; hàng 3: R² + SE_y; hàng 4: F + df; hàng 5: SSreg + SSresid.
        checkNums(Array(got[0...1]), [0.6, 2.2])
        checkNums(Array(got[2...3]), [0.282842712474619, 0.938083151964686])
        checkNums(Array(got[4...5]), [0.6, 0.894427190999916])
        checkNums(Array(got[6...7]), [4.5, 3])
        checkNums(Array(got[8...9]), [3.6, 2.4])
    }

    func testLinestMultiX() {
        let e = engine(); loadData(e)
        checkNums(cse(e, "=LINEST(G1:G5,E1:F5)", "H1:J1"), [3, 2, 1],
                  "hệ số đảo thứ tự cột x (x2 trước, x1 sau) + chặn, khớp probe-lat71b")
        checkNums(cse(e, "=LINEST(G1:G5,E1:F5,FALSE)", "H1:J1"),
                  [3.13888888888889, 2.13888888888889, 0], accuracy: 1e-9)
        let stats = cse(e, "=LINEST(G1:G5,E1:F5,TRUE,TRUE)", "H1:J5")
        checkNums(Array(stats[0...2]), [3, 2, 1])
        checkNums([stats[6]], [1], "R² = 1 (vừa hoàn hảo)")
        XCTAssertEqual(stats[8], err("#N/A"), "ô thừa hàng 3 là #N/A")
        XCTAssertEqual(stats[11], err("#N/A"), "ô thừa hàng 4 là #N/A")
        XCTAssertEqual(stats[14], err("#N/A"), "ô thừa hàng 5 là #N/A")
        checkNums([stats[12]], [226], "SSreg = 226", accuracy: 1e-6)
        if case .number(let f) = stats[9] {
            XCTAssertGreaterThan(f, 1e20, "F rất lớn khi vừa hoàn hảo")
        } else {
            XCTFail("mong F là số, nhận \(stats[9])")
        }
    }

    func testLinestCollinearIsValueError() {
        let e = engine(); loadData(e)
        // x2 = 6 − x1: ma trận suy biến → #VALUE! (khớp probe-lat71).
        e.setValue(.number(5), sheet: "Data", at: "F1")
        e.setValue(.number(4), sheet: "Data", at: "F2")
        e.setValue(.number(3), sheet: "Data", at: "F3")
        e.setValue(.number(2), sheet: "Data", at: "F4")
        e.setValue(.number(1), sheet: "Data", at: "F5")
        XCTAssertEqual(calc(e, "=LINEST(G1:G5,E1:F5)"), err("#VALUE!"))
        XCTAssertEqual(num(e, "=INDEX(LINEST(B1:B5,A1:A5,TRUE,TRUE),1,1)"), 0.6, accuracy: 1e-9,
                       "ô đơn lấy hệ số đầu qua INDEX")
    }

    // MARK: LOGEST

    func testLogestBasic() {
        let e = engine(); loadData(e)
        checkNums(cse(e, "=LOGEST(D1:D5,C1:C5)", "H1:I1"), [2, 1], "m = 2, b = 1")
        let stats = cse(e, "=LOGEST(D1:D5,C1:C5,TRUE,TRUE)", "H1:I5")
        checkNums(Array(stats[0...1]), [2, 1])
        checkNums([stats[4]], [1], "R² = 1 (thang log)")
        checkNums([stats[8]], [4.80453013918201], "SSreg thang log, khớp probe-lat71", accuracy: 1e-9)
    }

    // MARK: COVAR + GAMMA

    func testCovar() {
        let e = engine(); loadData(e)
        XCTAssertEqual(num(e, "=COVAR(B1:B5,A1:A5)"), 1.2, accuracy: 1e-12, "khớp probe-lat71")
        XCTAssertEqual(num(e, "=COVARIANCE.P(B1:B5,A1:A5)"), 1.2, accuracy: 1e-12, "COVAR = COVARIANCE.P")
        XCTAssertEqual(calc(e, "=COVAR(B1:B5,A1:A4)"), err("#N/A"), "lệch số quan sát")
    }

    func testGamma() {
        let e = engine()
        XCTAssertEqual(num(e, "=GAMMA(0.5)"), 1.7724538509055162, accuracy: 1e-12, "√π")
        XCTAssertEqual(num(e, "=GAMMA(5)"), 24, accuracy: 1e-9, "4!")
        XCTAssertEqual(num(e, "=GAMMA(1)"), 1, accuracy: 1e-9)
        XCTAssertEqual(num(e, "=GAMMA(2.5)"), 1.329340388179137, accuracy: 1e-12)
        XCTAssertEqual(num(e, "=GAMMA(-0.5)"), -3.544907701811032, accuracy: 1e-12)
        XCTAssertEqual(num(e, "=GAMMA(10)"), 362880, accuracy: 1e-6, "9!")
        XCTAssertEqual(calc(e, "=GAMMA(0)"), err("#NUM!"), "cực tại 0")
        XCTAssertEqual(calc(e, "=GAMMA(-1)"), err("#NUM!"), "cực tại nguyên âm")
        XCTAssertEqual(calc(e, "=GAMMA(172)"), err("#NUM!"), "tràn")
        XCTAssertEqual(calc(e, "=GAMMA(\"x\")"), err("#VALUE!"), "không phải số")
    }

    // MARK: Lỗi

    func testRegressionErrors() {
        let e = engine(); loadData(e)
        XCTAssertEqual(calc(e, "=TREND(B1:B5,A1:A4)"), err("#REF!"), "lệch số quan sát (M7 lát 90: golden LINEST/TREND lệch kích thước → #REF!)")
        XCTAssertEqual(calc(e, "=LINEST(B1:B5,A1:A4)"), err("#REF!"), "lệch số quan sát (M7 lát 90: golden LINEST(F1:F3,G1:G4) → #REF!)")
        XCTAssertEqual(num(e, "=INDEX(GROWTH(B1:B5,A1:A5),1,1)"), 2.63901, accuracy: 1e-4,
                       "GROWTH trên y dương vẫn chạy (không phải lỗi)")
        e.setValue(.number(0), sheet: "Data", at: "B3")
        XCTAssertEqual(calc(e, "=GROWTH(B1:B5,A1:A5)"), err("#NUM!"), "y có 0 → #NUM!")
        XCTAssertEqual(calc(e, "=LOGEST(B1:B5,A1:A5)"), err("#NUM!"), "y có 0 → #NUM!")
        e.setValue(.number(5), sheet: "Data", at: "B3")
        XCTAssertEqual(calc(e, "=TREND(B1:B5,A1:A5,1,2,3,4,5)"), err("#VALUE!"), "thừa đối số")
        XCTAssertEqual(num(e, "=INDEX(LINEST(B1:B5),1,1)"), 0.6, accuracy: 1e-9,
                       "known_x bỏ trống → 1..n")
        XCTAssertEqual(calc(e, "=INDEX(TREND(B1:B5),1,1)"), .number(2.8),
                       "known_x + new_x bỏ trống → dự báo tại 1..n, ô đầu")
    }

    func testTrendConstantXIsDiv0() {
        let e = engine(); loadData(e)
        for r in 1...5 { e.setValue(.number(3), sheet: "Data", at: "A\(r)") }
        XCTAssertEqual(calc(e, "=TREND(B1:B5,A1:A5)"), err("#DIV/0!"), "x hằng như SLOPE")
        XCTAssertEqual(calc(e, "=SLOPE(B1:B5,A1:A5)"), err("#DIV/0!"), "đối chiếu SLOPE")
    }

    func testTrendNewXWrongVarsIsValueError() {
        let e = engine(); loadData(e)
        XCTAssertEqual(calc(e, "=TREND(G1:G5,E1:F5,{1,2,3})"), err("#VALUE!"),
                       "new_x 1 hàng 3 cột không khớp 2 biến")
    }
}
