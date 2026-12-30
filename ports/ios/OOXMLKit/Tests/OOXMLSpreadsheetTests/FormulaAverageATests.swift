import XCTest
import OOXMLTestSupport
@testable import OOXMLSpreadsheet

/// M7 lát 74: AVERAGEA / MINA / MAXA / STDEVA / STDEVPA / VARA / VARPA (INBOX-MAC #17).
/// Họ hàm "A": chữ/logic TRONG VÙNG cũng được tính (TRUE → 1, FALSE → 0,
/// chữ → 0 kể cả chữ số trong ô); đối số trực tiếp giữ quy ước cũ
/// (chuỗi số ép thành số, chuỗi không ép được → #VALUE!); ô trống bỏ qua.
/// Chuẩn Excel (tài liệu MS); đối chiếu LibreOffice 24.2.7.2 trong probe-lat74.
final class FormulaAverageATests: XCTestCase {
    func n(_ d: Double) -> CellValue { .number(d) }
    func err(_ e: String) -> CellValue { .error(e) }

    func calc(_ formula: String, _ cells: [String: CellValue] = [:]) -> CellValue {
        let e = FormulaEngine()
        e.addSheet("Sheet1")
        for (k, v) in cells { e.setValue(v, sheet: "Sheet1", at: k) }
        e.setFormula(formula, sheet: "Sheet1", at: "Z99")
        e.recalculate()
        return e.value(sheet: "Sheet1", at: "Z99")
    }

    func num(_ formula: String, _ cells: [String: CellValue] = [:]) -> Double {
        if case .number(let d) = calc(formula, cells) { return d }
        XCTFail("mong số, nhận \(calc(formula, cells)) cho \(formula)")
        return .nan
    }

    func testAverageA() {
        XCTAssertEqual(num("AVERAGEA(1,2,3)"), 2, accuracy: 1e-12)
        XCTAssertEqual(num("AVERAGEA(1,2,\"3\")"), 2, accuracy: 1e-12)
        XCTAssertEqual(num("AVERAGEA(TRUE,FALSE,10)"), 11.0 / 3.0, accuracy: 1e-12)
        // Chữ/logic trong vùng: TRUE → 1, FALSE → 0, chữ → 0, ô trống bỏ qua.
        let cells: [String: CellValue] = ["A1": .number(10), "A2": .string("x"),
                                          "A3": .bool(true), "A4": .bool(false)]
        XCTAssertEqual(num("AVERAGEA(A1:A4)", cells), 11.0 / 4.0, accuracy: 1e-12)
        // Chữ số trong ô vẫn tính 0 (khác đối số trực tiếp "5" → 5).
        XCTAssertEqual(num("AVERAGEA(A1:A2)", ["A1": .number(4), "A2": .string("5")]),
                       2, accuracy: 1e-12)
        XCTAssertEqual(num("AVERAGEA(\"5\",1)"), 3, accuracy: 1e-12)
        // Không có giá trị nào → #DIV/0!.
        XCTAssertEqual(calc("AVERAGEA(Z1:Z3)"), err("#DIV/0!"))
        // Lỗi trong vùng lan truyền; chữ trực tiếp không ép được → #VALUE!.
        XCTAssertEqual(calc("AVERAGEA(1,\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("AVERAGEA(A1:A2)", ["A1": .error("#DIV/0!"), "A2": .number(1)]),
                       err("#DIV/0!"))
    }

    func testMinAMaxA() {
        XCTAssertEqual(num("MINA(3,1,2)"), 1, accuracy: 1e-12)
        XCTAssertEqual(num("MAXA(3,1,2)"), 3, accuracy: 1e-12)
        XCTAssertEqual(num("MINA(TRUE,FALSE)"), 0, accuracy: 1e-12)
        XCTAssertEqual(num("MAXA(TRUE,FALSE)"), 1, accuracy: 1e-12)
        // Chữ trong vùng tính 0 nên MINA/MAXA trên toàn chữ đều 0.
        let cells: [String: CellValue] = ["A1": .string("a"), "A2": .string("b")]
        XCTAssertEqual(num("MINA(A1:A2)", cells), 0, accuracy: 1e-12)
        XCTAssertEqual(num("MAXA(A1:A2)", cells), 0, accuracy: 1e-12)
        // Không có giá trị nào → 0 (khác AVERAGEA/STDEVA).
        XCTAssertEqual(num("MINA(Z1:Z3)"), 0, accuracy: 1e-12)
        XCTAssertEqual(num("MAXA(Z1:Z3)"), 0, accuracy: 1e-12)
        XCTAssertEqual(calc("MINA(\"x\")"), err("#VALUE!"))
    }

    func testStdevAVarA() {
        // [1,2,3,4,5]: phương sai mẫu 2.5, tổng thể 2.
        XCTAssertEqual(num("STDEVA(1,2,3,4,5)"), 1.5811388300841898, accuracy: 1e-12)
        XCTAssertEqual(num("STDEVPA(1,2,3,4,5)"), 1.4142135623730951, accuracy: 1e-12)
        XCTAssertEqual(num("VARA(1,2,3,4,5)"), 2.5, accuracy: 1e-12)
        XCTAssertEqual(num("VARPA(1,2,3,4,5)"), 2, accuracy: 1e-12)
        // Chữ trong vùng tính 0: [1,2,"x"] → [1,2,0]: phương sai mẫu 1.
        let cells: [String: CellValue] = ["A1": .number(1), "A2": .number(2),
                                          "A3": .string("x")]
        XCTAssertEqual(num("VARA(A1:A3)", cells), 1, accuracy: 1e-12)
        XCTAssertEqual(num("STDEVA(A1:A3)", cells), 1, accuracy: 1e-12)
        // Logic trong vùng: [TRUE,FALSE,0] → [1,0,0]: phương sai mẫu 1/3.
        let logic: [String: CellValue] = ["A1": .bool(true), "A2": .bool(false),
                                          "A3": .number(0)]
        XCTAssertEqual(num("VARA(A1:A3)", logic), 1.0 / 3.0, accuracy: 1e-12)
        // Ngưỡng n: mẫu cần ≥ 2, tổng thể cần ≥ 1.
        XCTAssertEqual(calc("STDEVA(5)"), err("#DIV/0!"))
        XCTAssertEqual(calc("VARA(5)"), err("#DIV/0!"))
        XCTAssertEqual(num("STDEVPA(5)"), 0, accuracy: 1e-12)
        XCTAssertEqual(num("VARPA(5)"), 0, accuracy: 1e-12)
        XCTAssertEqual(calc("STDEVA(\"x\")"), err("#VALUE!"))
    }
}
