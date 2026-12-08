import XCTest
import OOXMLTestSupport
@testable import OOXMLSpreadsheet

/// M7 lát 75: LOOKUP / ADDRESS / FORMULATEXT / COUNTBLANK / DOLLAR / FIXED (INBOX-MAC #17).
/// LOOKUP cổ điển (khớp gần đúng, không ký tự đại diện); ADDRESS kiểu A1/R1C1;
/// FORMULATEXT trả chuỗi công thức gốc kèm "="; COUNTBLANK đếm cả ô chứa công
/// thức trả ""; DOLLAR/FIXED theo đúng tài liệu Microsoft; đối chiếu LibreOffice
/// 24.2.7.2 trong probe-lat75.
final class FormulaLookupTextTests: XCTestCase {
    func n(_ d: Double) -> CellValue { .number(d) }
    func s(_ str: String) -> CellValue { .string(str) }
    func err(_ e: String) -> CellValue { .error(e) }

    func calc(_ formula: String, _ cells: [String: CellValue] = [:],
              _ formulas: [String: String] = [:]) -> CellValue {
        let e = FormulaEngine()
        e.addSheet("Sheet1")
        for (k, v) in cells { e.setValue(v, sheet: "Sheet1", at: k) }
        for (k, f) in formulas { e.setFormula(f, sheet: "Sheet1", at: k) }
        e.setFormula(formula, sheet: "Sheet1", at: "Z99")
        e.recalculate()
        return e.value(sheet: "Sheet1", at: "Z99")
    }

    func num(_ formula: String, _ cells: [String: CellValue] = [:],
             _ formulas: [String: String] = [:]) -> Double {
        if case .number(let d) = calc(formula, cells, formulas) { return d }
        XCTFail("mong số, nhận \(calc(formula, cells, formulas)) cho \(formula)")
        return .nan
    }

    func str(_ formula: String, _ cells: [String: CellValue] = [:],
             _ formulas: [String: String] = [:]) -> String {
        if case .string(let s) = calc(formula, cells, formulas) { return s }
        XCTFail("mong chuỗi, nhận \(calc(formula, cells, formulas)) cho \(formula)")
        return ""
    }

    // Dữ liệu tra cứu dùng chung: H = số đã sắp, I = giá trị trả; F/G = khóa chữ.
    var nums: [String: CellValue] {
        var c: [String: CellValue] = [:]
        for (i, v) in [1, 3, 5, 7, 7, 9, 11, 13].enumerated() { c["H\(i + 1)"] = .number(Double(v)) }
        for (i, v) in [0.1, 0.2, 0.3, 0.4, 50, 60, 70, 80].enumerated() { c["I\(i + 1)"] = .number(v) }
        for (i, k) in ["k1", "k2", "k3", "k4", "k5"].enumerated() { c["F\(i + 1)"] = .string(k) }
        for (i, v) in [100, 200, 300, 400, 500].enumerated() { c["G\(i + 1)"] = .number(Double(v)) }
        return c
    }

    func testLookupVector() {
        // Trùng khóa 7 lấy lần xuất hiện CUỐI (I5 = 50), như Excel.
        XCTAssertEqual(num("LOOKUP(7,H1:H8,I1:I8)", nums), 50, accuracy: 1e-12)
        XCTAssertEqual(num("LOOKUP(6,H1:H8,I1:I8)", nums), 0.3, accuracy: 1e-12)
        XCTAssertEqual(num("LOOKUP(100,H1:H8,I1:I8)", nums), 80, accuracy: 1e-12)
        XCTAssertEqual(calc("LOOKUP(0,H1:H8,I1:I8)", nums), err("#N/A"))
        XCTAssertEqual(num("LOOKUP(\"k3\",F1:F5,G1:G5)", nums), 300, accuracy: 1e-12)
        XCTAssertEqual(num("LOOKUP(\"k9\",F1:F5,G1:G5)", nums), 500, accuracy: 1e-12)
        XCTAssertEqual(calc("LOOKUP(\"a\",F1:F5,G1:G5)", nums), err("#N/A"))
        // Vector tra cứu không phải vector → #VALUE!; kết quả khác độ dài → #N/A.
        XCTAssertEqual(calc("LOOKUP(7,H1:I8,G1:G5)", nums), err("#VALUE!"))
        XCTAssertEqual(calc("LOOKUP(7,F1:F5,G1:G4)", nums), err("#N/A"))
        // Ô kết quả trống → 0.
        XCTAssertEqual(num("LOOKUP(1,H1:H2,I1:I2)", ["H1": .number(1), "H2": .number(2)]), 0, accuracy: 1e-12)
    }

    func testLookupArray() {
        // Mảng rộng hơn cao: tìm ở hàng đầu, trả ở hàng cuối.
        let wide: [String: CellValue] = ["K1": .string("a"), "L1": .string("b"), "M1": .string("c"),
                                          "K2": .number(10), "L2": .number(20), "M2": .number(30)]
        XCTAssertEqual(num("LOOKUP(\"b\",K1:M2)", wide), 20, accuracy: 1e-12)
        XCTAssertEqual(num("LOOKUP(\"c\",K1:M2)", wide), 30, accuracy: 1e-12)
        // Khớp gần đúng: "z" lớn hơn mọi giá trị → lấy giá trị lớn nhất ("c" → 30);
        // chỉ nhỏ hơn mọi giá trị mới #N/A.
        XCTAssertEqual(num("LOOKUP(\"z\",K1:M2)", wide), 30, accuracy: 1e-12)
        XCTAssertEqual(calc("LOOKUP(\"0\",K1:M2)", wide), err("#N/A"))
        // Mảng cao hơn rộng (kể cả vuông): tìm ở cột đầu, trả ở cột cuối.
        XCTAssertEqual(num("LOOKUP(7,H1:I8)", nums), 50, accuracy: 1e-12)
        XCTAssertEqual(num("LOOKUP(2,H1:I8)", nums), 0.1, accuracy: 1e-12)
        XCTAssertEqual(num("LOOKUP(7,H1:H8)", nums), 7, accuracy: 1e-12)
    }

    func testAddress() {
        XCTAssertEqual(str("ADDRESS(1,1)"), "$A$1")
        XCTAssertEqual(str("ADDRESS(1,1,2)"), "A$1")
        XCTAssertEqual(str("ADDRESS(1,1,3)"), "$A1")
        XCTAssertEqual(str("ADDRESS(1,1,4)"), "A1")
        XCTAssertEqual(str("ADDRESS(27,28)"), "$AB$27")
        XCTAssertEqual(str("ADDRESS(1,16384)"), "$XFD$1")
        XCTAssertEqual(str("ADDRESS(1,1,1,FALSE)"), "R1C1")
        XCTAssertEqual(str("ADDRESS(1,1,2,FALSE)"), "R1C[1]")
        XCTAssertEqual(str("ADDRESS(1,1,3,FALSE)"), "R[1]C1")
        XCTAssertEqual(str("ADDRESS(1,1,4,FALSE)"), "R[1]C[1]")
        XCTAssertEqual(str("ADDRESS(1,1,1,TRUE,\"Data\")"), "Data!$A$1")
        XCTAssertEqual(str("ADDRESS(1,1,1,TRUE,\"My Sheet\")"), "'My Sheet'!$A$1")
        XCTAssertEqual(str("ADDRESS(1,1,1,TRUE,\"\")"), "$A$1")
        XCTAssertEqual(str("ADDRESS(1,1,1,TRUE,\"O'Brien\")"), "'O''Brien'!$A$1")
        XCTAssertEqual(calc("ADDRESS(0,1)"), err("#VALUE!"))
        XCTAssertEqual(calc("ADDRESS(1,0)"), err("#VALUE!"))
        XCTAssertEqual(calc("ADDRESS(1,1,5)"), err("#VALUE!"))
        XCTAssertEqual(calc("ADDRESS(1,1,0)"), err("#VALUE!"))
        XCTAssertEqual(calc("ADDRESS(1048577,1)"), err("#VALUE!"))
        XCTAssertEqual(calc("ADDRESS(1,16385)"), err("#VALUE!"))
    }

    func testFormulaText() {
        XCTAssertEqual(str("FORMULATEXT(B1)", [:], ["B1": "SUM(A1:A2)"]), "=SUM(A1:A2)")
        XCTAssertEqual(str("FORMULATEXT(B1)", [:], ["B1": "A1+1"]), "=A1+1")
        XCTAssertEqual(calc("FORMULATEXT(A1)", ["A1": .number(5)]), err("#N/A"))
        XCTAssertEqual(calc("FORMULATEXT(Z1)"), err("#N/A"))
        XCTAssertEqual(calc("FORMULATEXT(B1:B2)", [:], ["B1": "SUM(A1:A2)"]), err("#VALUE!"))
        XCTAssertEqual(calc("FORMULATEXT(\"B1\")"), err("#VALUE!"))
        // Ô thuộc công thức mảng CSE vẫn trả chuỗi công thức mảng.
        let e = FormulaEngine()
        e.addSheet("Sheet1")
        e.setValue(.number(2), sheet: "Sheet1", at: "A1")
        e.setValue(.number(3), sheet: "Sheet1", at: "A2")
        e.setArrayFormula("A1:A2*2", sheet: "Sheet1", range: CellRange(CellReference(column: 3, row: 1),
                                                                       CellReference(column: 3, row: 2)))
        e.setFormula("FORMULATEXT(C2)", sheet: "Sheet1", at: "Z99")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "Z99"), .string("=A1:A2*2"))
    }

    func testCountBlank() {
        let cells: [String: CellValue] = ["A1": .number(1), "A3": .string("x"), "A4": .bool(true)]
        XCTAssertEqual(num("COUNTBLANK(A1:A5)", cells), 2, accuracy: 1e-12)
        XCTAssertEqual(num("COUNTBLANK(Z1:Z3)"), 3, accuracy: 1e-12)
        XCTAssertEqual(num("COUNTBLANK(5)"), 0, accuracy: 1e-12)
        XCTAssertEqual(num("COUNTBLANK(\"\")"), 1, accuracy: 1e-12)
        // Công thức trả "" vẫn tính là trống; ô lỗi không tính.
        XCTAssertEqual(num("COUNTBLANK(B1:B1)", [:], ["B1": "\"\""]), 1, accuracy: 1e-12)
        XCTAssertEqual(num("COUNTBLANK(A1:A3)",
                          ["A1": .number(1), "A2": .error("#DIV/0!")]), 1, accuracy: 1e-12)
    }

    func testDollar() {
        XCTAssertEqual(str("DOLLAR(1234.567)"), "$1,234.57")
        XCTAssertEqual(str("DOLLAR(1234.567,2)"), "$1,234.57")
        XCTAssertEqual(str("DOLLAR(1234.567,0)"), "$1,235")
        XCTAssertEqual(str("DOLLAR(-1234.567)"), "($1,234.57)")
        XCTAssertEqual(str("DOLLAR(1234.567,-2)"), "$1,200")
        XCTAssertEqual(str("DOLLAR(-1234.567,-2)"), "($1,200)")
        XCTAssertEqual(str("DOLLAR(0.5,0)"), "$1")
        XCTAssertEqual(str("DOLLAR(0)"), "$0.00")
        // Âm làm tròn về 0 vẫn giữ ngoặc như Excel.
        XCTAssertEqual(str("DOLLAR(-0.001,2)"), "($0.00)")
        XCTAssertEqual(str("DOLLAR(\"1234.5\")"), "$1,234.50")
        XCTAssertEqual(str("DOLLAR(1234.567,2.9)"), "$1,234.57")
    }

    func testFixed() {
        XCTAssertEqual(str("FIXED(1234.567,2)"), "1,234.57")
        XCTAssertEqual(str("FIXED(1234.567)"), "1,234.57")
        XCTAssertEqual(str("FIXED(1234.567,2,TRUE)"), "1234.57")
        XCTAssertEqual(str("FIXED(1234.567,0)"), "1,235")
        XCTAssertEqual(str("FIXED(-1234.567,2)"), "-1,234.57")
        XCTAssertEqual(str("FIXED(1234.567,-2)"), "1,200")
        XCTAssertEqual(str("FIXED(-1234.567,-2)"), "-1,200")
        XCTAssertEqual(str("FIXED(0.5,0)"), "1")
        XCTAssertEqual(str("FIXED(0)"), "0.00")
        // Âm làm tròn về 0: giữ dấu trừ chỉ khi KHÔNG có chữ số thập phân
        // (TEXT(-0.4,"0") → "-0"); có thập phân thì bỏ dấu (Excel:
        // TEXT(-0.001,"0.00") → "0.00" — golden-batch3).
        XCTAssertEqual(str("FIXED(-0.001,2)"), "0.00")
    }

    // MARK: M7 lát 185 — ROWS/COLUMNS/AREAS/COUNTBLANK/FORMULATEXT với hằng
    // mảng + tham chiếu tràn (Excel 365). Kỳ vọng theo Excel; đối chiếu
    // LibreOffice 24.2.7.2 trong probe_lat185.py (LO không có SEQUENCE/toán
    // tử # nên các ca tràn chỉ có giá trị engine; COUNTBLANK(5/""/TRUE): LO
    // #VALUE!, engine giữ hành vi lát 75 — cần Excel thật, #11).

    /// Engine 2 sheet: "Data" (A1=1,B1=2,A2=3,B2=4,C1="txt") + neo tràn
    /// D1=SEQUENCE(3), F1=SEQUENCE(2,2), H1=SEQUENCE(2,3); K1=A1+B1 (công
    /// thức vô hướng); L1=_xlfn.SEQUENCE(3) (dạng lưu trong tệp XLSX);
    /// M1=_xlfn._xlws.FILTER (dạng lưu của hàm mảng động trong tệp XLSX).
    func engine2() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.addSheet("Sheet1")
        for (k, v) in ["A1": 1.0, "B1": 2.0, "A2": 3.0, "B2": 4.0] {
            e.setValue(.number(v), sheet: "Data", at: k)
        }
        e.setValue(.string("txt"), sheet: "Data", at: "C1")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "F1")
        e.setFormula("=SEQUENCE(2,3)", sheet: "Data", at: "H1")
        e.setFormula("=A1+B1", sheet: "Data", at: "K1")
        e.setFormula("=_xlfn.SEQUENCE(3)", sheet: "Data", at: "L1")
        e.setFormula("=_xlfn._xlws.FILTER(A1:A3,A1:A3>1)", sheet: "Data", at: "M1")
        return e
    }

    func calcOn(_ e: FormulaEngine, _ formula: String, _ sheet: String = "Sheet1",
                at: String = "Z99") -> CellValue {
        e.setFormula(formula, sheet: sheet, at: at)
        e.recalculate()
        return e.value(sheet: sheet, at: at)
    }

    func testRowsColumnsArraySpill() {
        // Vùng thường (đường cũ) + hằng mảng + kết quả hàm trả mảng.
        XCTAssertEqual(num("ROWS(A1:B2)", ["A1": .number(1), "B2": .number(4)]), 2, accuracy: 1e-12)
        XCTAssertEqual(num("COLUMNS(A1:B2)", ["A1": .number(1), "B2": .number(4)]), 2, accuracy: 1e-12)
        XCTAssertEqual(num("ROWS({1,2;3,4})"), 2, accuracy: 1e-12)
        XCTAssertEqual(num("COLUMNS({1,2;3,4})"), 2, accuracy: 1e-12)
        XCTAssertEqual(num("ROWS({1,2,3})"), 1, accuracy: 1e-12)
        XCTAssertEqual(num("COLUMNS({1;2;3})"), 1, accuracy: 1e-12)
        XCTAssertEqual(num("ROWS({1,2;3,4;5,6})"), 3, accuracy: 1e-12)
        XCTAssertEqual(num("COLUMNS({1,2;3,4;5,6})"), 2, accuracy: 1e-12)
        XCTAssertEqual(num("ROWS(SEQUENCE(3))"), 3, accuracy: 1e-12)
        XCTAssertEqual(num("COLUMNS(SEQUENCE(2,3))"), 3, accuracy: 1e-12)
        XCTAssertEqual(num("ROWS(TRANSPOSE({1;2;3}))"), 1, accuracy: 1e-12)
        XCTAssertEqual(num("COLUMNS(TRANSPOSE({1;2;3}))"), 3, accuracy: 1e-12)
        XCTAssertEqual(num("ROWS(TRANSPOSE(A1:B2))", ["A1": .number(1), "B2": .number(4)]), 2, accuracy: 1e-12)
        // Tham chiếu tràn (LO không có toán tử # — chỉ có giá trị engine).
        let e = engine2()
        XCTAssertEqual(calcOn(e, "=ROWS(Data!D1#)"), .number(3))
        XCTAssertEqual(calcOn(e, "=COLUMNS(Data!D1#)"), .number(1))
        XCTAssertEqual(calcOn(e, "=ROWS(Data!F1#)"), .number(2))
        XCTAssertEqual(calcOn(e, "=COLUMNS(Data!F1#)"), .number(2))
        XCTAssertEqual(calcOn(e, "=ROWS(Data!H1#)"), .number(2))
        XCTAssertEqual(calcOn(e, "=COLUMNS(Data!H1#)"), .number(3))
        XCTAssertEqual(calcOn(e, "=ROWS(Data!A1:B2)"), .number(2))
        // Lỗi: giá trị vô hướng, lỗi lan truyền, sai số lượng đối số.
        XCTAssertEqual(calc("ROWS(5)"), err("#VALUE!"))
        XCTAssertEqual(calc("COLUMNS(\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("ROWS(1/0)"), err("#DIV/0!"))
        XCTAssertEqual(calc("ROWS(A1:B2,C1)", ["A1": .number(1), "B2": .number(4)]), err("#VALUE!"))
    }

    func testAreasArraySpill() {
        XCTAssertEqual(num("AREAS(A1:B2)", ["A1": .number(1), "B2": .number(4)]), 1, accuracy: 1e-12)
        XCTAssertEqual(num("AREAS((A1:B2,C1:D2))", ["A1": .number(1), "B2": .number(4)]), 2, accuracy: 1e-12)
        XCTAssertEqual(num("AREAS(A1)", ["A1": .number(1)]), 1, accuracy: 1e-12)
        XCTAssertEqual(calc("AREAS({1,2})"), err("#VALUE!"))
        XCTAssertEqual(calc("AREAS(5)"), err("#VALUE!"))
        XCTAssertEqual(calc("AREAS(1/0)"), err("#DIV/0!"))
        // Tham chiếu tràn là một tham chiếu → 1 (như SHEET/SHEETS/CELL, lát 184);
        // INDIRECT("Data!D1#") đã trả 1 từ lát 112 — hai cách viết cùng một
        // tham chiếu phải cho cùng kết quả. Neo không tràn → #VALUE! (toán tử
        // "#" trực tiếp, lát 111 — khác INDIRECT("...#") trả #REF!, lát 112).
        let e = engine2()
        XCTAssertEqual(calcOn(e, "=AREAS(Data!D1#)"), .number(1))
        XCTAssertEqual(calcOn(e, "=AREAS(Data!F1#)"), .number(1))
        XCTAssertEqual(calcOn(e, "=AREAS(INDIRECT(\"Data!D1#\"))"), .number(1))
        XCTAssertEqual(calcOn(e, "=AREAS(Data!A1)"), .number(1))
        XCTAssertEqual(calcOn(e, "=AREAS(Data!K1#)"), .error("#VALUE!"))
    }

    func testCountBlankArraySpill() {
        XCTAssertEqual(num("COUNTBLANK({1,\"\",2})"), 1, accuracy: 1e-12)
        XCTAssertEqual(num("COUNTBLANK({\"\";\"\"})"), 2, accuracy: 1e-12)
        XCTAssertEqual(num("COUNTBLANK({1,\"\";3,4})"), 1, accuracy: 1e-12)
        XCTAssertEqual(num("COUNTBLANK(SEQUENCE(3))"), 0, accuracy: 1e-12)
        // Vô hướng giữ hành vi lát 75 (LO #VALUE! — cần Excel thật, #11).
        XCTAssertEqual(num("COUNTBLANK(5)"), 0, accuracy: 1e-12)
        XCTAssertEqual(num("COUNTBLANK(\"\")"), 1, accuracy: 1e-12)
        XCTAssertEqual(num("COUNTBLANK(TRUE)"), 0, accuracy: 1e-12)
        XCTAssertEqual(calc("COUNTBLANK(1/0)"), err("#DIV/0!"))
        let e = engine2()
        XCTAssertEqual(calcOn(e, "=COUNTBLANK(Data!A1:B2)"), .number(0))
        XCTAssertEqual(calcOn(e, "=COUNTBLANK(Data!A1:A9)"), .number(7))
        XCTAssertEqual(calcOn(e, "=COUNTBLANK(Data!D1#)"), .number(0))
        XCTAssertEqual(calcOn(e, "=COUNTBLANK(Data!F1#)"), .number(0))
    }

    func testFormulaTextXlfnPrefix() {
        // FORMULATEXT trả chuỗi công thức HIỂN THỊ như Excel: tiền tố
        // _xlfn. / _xlfn._xlws. chỉ có trong tệp XLSX, không hiện trên thanh
        // công thức — phải lược bỏ (trước lát này engine trả nguyên
        // "=_xlfn.SEQUENCE(3)").
        let e = engine2()
        XCTAssertEqual(calcOn(e, "=FORMULATEXT(Data!K1)"), .string("=A1+B1"))
        XCTAssertEqual(calcOn(e, "=FORMULATEXT(Data!D1)"), .string("=SEQUENCE(3)"))
        XCTAssertEqual(calcOn(e, "=FORMULATEXT(Data!L1)"), .string("=SEQUENCE(3)"))
        XCTAssertEqual(calcOn(e, "=FORMULATEXT(Data!M1)"), .string("=FILTER(A1:A3,A1:A3>1)"))
        XCTAssertEqual(calcOn(e, "=FORMULATEXT(Data!A1)"), .error("#N/A"))
        XCTAssertEqual(calcOn(e, "=FORMULATEXT(Data!A1:B2)"), .error("#VALUE!"))
        // M7 lát 265: FORMULATEXT trên tham chiếu tràn nay trả chuỗi công thức
        // của ô neo, thay cho #VALUE! khóa sai trước đây — MS Support:
        // "If the Reference argument is to ... a range or defined name
        // containing more than one cell, FORMULATEXT returns the value in the
        // upper leftmost cell of the row, column, or range"; Exceljet: Excel
        // 365 tràn từng ô. Vùng thường nhiều ô vẫn #VALUE! như đã khóa.
        XCTAssertEqual(calcOn(e, "=FORMULATEXT(Data!D1#)"), .string("=SEQUENCE(3)"))
        XCTAssertEqual(calcOn(e, "=FORMULATEXT({1,2})"), .error("#VALUE!"))
    }
}
