import XCTest
@testable import OOXMLSpreadsheet

/// M7 lát 84: AREAS + tham chiếu hợp nhất "(A1:B2,C3:D4)" (INBOX-MAC #17).
///
/// AREAS đếm số vùng: vùng đơn → 1, hợp nhất → số phần (đệ quy qua hợp nhất
/// lồng nhau), tên vùng/cuộc gọi trả tham chiếu → 1, hằng/mảng/giá trị → #VALUE!.
/// Hợp nhất được xếp chồng theo chiều dọc (đệm ô trống tới chiều rộng lớn nhất)
/// nên SUM/COUNT/AVERAGE/MIN/MAX trên hợp nhất tính đúng như Excel.
/// Giá trị kỳ vọng đối chiếu LibreOffice 24.2.7.2 trong probe lát 84.
/// Giới hạn đã biết: tham chiếu 3D (Sheet1:Sheet3!A1) chưa được parser hỗ trợ;
/// TRANSPOSE/INDEX/ROWS trên hợp nhất có thể khác Excel.
final class FormulaAreasUnionTests: XCTestCase {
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

    var data: [String: CellValue] {
        ["A1": n(1), "A2": n(2), "B1": n(3), "B2": n(4),
         "C1": n(5), "C3": n(7), "D4": n(9), "E5": n(11)]
    }

    // MARK: AREAS — vùng đơn

    func testAreasSingleRef() {
        XCTAssertEqual(num("AREAS(A1:B2)", data), 1)
        XCTAssertEqual(num("AREAS(A1)", data), 1)
        XCTAssertEqual(num("AREAS(A1:A1)", data), 1)
        XCTAssertEqual(num("AREAS(Sheet1!A1:B2)", data), 1, "tham chiếu có tên sheet")
        XCTAssertEqual(num("AREAS((A1))", data), 1, "nhóm một phần tử không phải hợp nhất")
    }

    // MARK: AREAS — hợp nhất

    func testAreasUnion() {
        XCTAssertEqual(num("AREAS((A1:B2,C3:D4))", data), 2)
        XCTAssertEqual(num("AREAS((A1,B2,C3))", data), 3)
        XCTAssertEqual(num("AREAS((A1:B2,C3:D4,E5))", data), 3)
        XCTAssertEqual(num("AREAS((A1:B2,(C3,D4)))", data), 3, "hợp nhất lồng nhau")
        XCTAssertEqual(num("AREAS((Sheet1!A1,Sheet1!B2))", data), 2, "hợp nhất có tên sheet")
    }

    // MARK: AREAS — tên vùng và cuộc gọi trả tham chiếu

    func testAreasNamedAndRefCalls() {
        let e = FormulaEngine()
        e.addSheet("Sheet1")
        for (k, v) in data { e.setValue(v, sheet: "Sheet1", at: k) }
        e.defineName("Khoi", sheet: "Sheet1", range: CellRange(CellReference("A1"), CellReference("B2")))
        e.setFormula("AREAS(Khoi)", sheet: "Sheet1", at: "Z98")
        e.setFormula("AREAS(INDIRECT(\"A1:B2\"))", sheet: "Sheet1", at: "Z97")
        e.setFormula("AREAS(OFFSET(A1,0,0,2,2))", sheet: "Sheet1", at: "Z96")
        e.setFormula("AREAS(INDEX(A1:B2,1,1))", sheet: "Sheet1", at: "Z95")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "Z98"), n(1), "tên vùng")
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "Z97"), n(1), "INDIRECT trả tham chiếu")
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "Z96"), n(1), "OFFSET trả tham chiếu")
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "Z95"), n(1), "INDEX một ô")
    }

    // MARK: AREAS — lỗi

    func testAreasErrors() {
        XCTAssertEqual(calc("AREAS()", data), err("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc("AREAS(A1,B1)", data), err("#VALUE!"), "thừa đối số")
        XCTAssertEqual(calc("AREAS(1)", data), err("#VALUE!"), "hằng số không phải tham chiếu")
        XCTAssertEqual(calc("AREAS(\"A1\")", data), err("#VALUE!"), "chuỗi không phải tham chiếu")
        XCTAssertEqual(calc("AREAS(A1+B1)", data), err("#VALUE!"), "biểu thức không phải tham chiếu")
        XCTAssertEqual(calc("AREAS({1,2})", data), err("#VALUE!"), "hằng mảng không phải tham chiếu")
        XCTAssertEqual(calc("AREAS(KhongCo)", data), err("#NAME?"), "tên không tồn tại")
        XCTAssertEqual(calc("AREAS((1,2))", data), err("#NAME?"), "hợp nhất chứa hằng → lỗi cú pháp thành #NAME? ở tầng bench")
        XCTAssertEqual(calc("AREAS(A1:B2,C3)", data), err("#VALUE!"), "dấu phẩy ngoài ngoặc là ngăn đối số")
    }

    // MARK: Hợp nhất trong hàm tổng hợp

    func testUnionAggregates() {
        XCTAssertEqual(num("SUM((A1:A2,B1:B2))", data), 10, "1+2+3+4")
        XCTAssertEqual(num("SUM((A1:B2,C1:C1))", data), 15, "rộng 2 + rộng 1: đệm ô trống")
        XCTAssertEqual(num("COUNT((A1:A2,B1:B2))", data), 4)
        XCTAssertEqual(num("AVERAGE((A1:A2,B1:B2))", data), 2.5)
        XCTAssertEqual(num("MIN((A1:B2,D4))", data), 1)
        XCTAssertEqual(num("MAX((A1:B2,D4))", data), 9)
        XCTAssertEqual(num("SUM((A1,C3,E5))", data), 19, "1+7+11")
        XCTAssertEqual(num("SUM((A1:B2,(C3,D4)))", data), 26, "hợp nhất lồng nhau: 1+3+4+7+9+... = 26")
    }

    // MARK: Hợp nhất chứa chữ — hàm tổng hợp bỏ qua như vùng thường

    func testUnionWithTextIgnored() {
        let cells: [String: CellValue] = ["A1": .string("x"), "A2": n(2), "B1": n(3), "B2": n(4)]
        XCTAssertEqual(num("SUM((A1:A2,B1:B2))", cells), 9, "chữ trong vùng bị bỏ qua")
        XCTAssertEqual(num("AVERAGE((A1:A2,B1:B2))", cells), 3)
        XCTAssertEqual(num("COUNT((A1:A2,B1:B2))", cells), 3)
        XCTAssertEqual(num("SUBTOTAL(9,(A1:A2,B1:B2))", cells), 9, "SUBTOTAL cũng trải hợp nhất thành vùng")
        XCTAssertEqual(num("MIN((A1:A2,B1:B2))", cells), 2)
        XCTAssertEqual(num("MAX((A1:A2,B1:B2))", cells), 4)
    }

    // MARK: Hợp nhất như toán hạng

    func testUnionAsOperand() {
        XCTAssertEqual(calc("=(A1,B2)", data), err("#VALUE!"), "hợp nhất nhiều ô không ép về đơn")
        XCTAssertEqual(num("SUM((A1:A2,B1:B2))+100", data), 110)
    }

    // MARK: ROW/COLUMN/ROWS/COLUMNS từ chối hợp nhất

    func testRefInfoRejectsUnion() {
        XCTAssertEqual(calc("ROWS((A1:B2,C3:D4))", data), err("#VALUE!"), "ROWS cần một vùng đơn")
        XCTAssertEqual(calc("COLUMNS((A1:B2,C3:D4))", data), err("#VALUE!"), "COLUMNS cần một vùng đơn")
        XCTAssertEqual(calc("ROW((A1:B2,C3:D4))", data), err("#VALUE!"), "ROW cần một vùng đơn")
        XCTAssertEqual(calc("COLUMN((A1:B2,C3:D4))", data), err("#VALUE!"), "COLUMN cần một vùng đơn")
        XCTAssertEqual(num("ROWS(A1:B2)", data), 2, "vùng đơn vẫn tính thường")
        XCTAssertEqual(num("COLUMNS(A1:B2)", data), 2, "vùng đơn vẫn tính thường")
    }
}
