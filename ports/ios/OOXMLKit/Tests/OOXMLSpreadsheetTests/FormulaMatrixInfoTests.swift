import XCTest
@testable import OOXMLSpreadsheet

/// M7 lát 77: MDETERM / MINVERSE / SHEET / SHEETS / CELL / INFO
/// (INBOX-MAC #17). Ma trận (định thức, nghịch đảo) + hàm thông tin về
/// sheet/ô/hệ thống. Giá trị kỳ vọng theo Excel; đối chiếu LibreOffice
/// 24.2.7.2 trong probe-lat77 (một số giá trị INFO/CELL phụ thuộc môi
/// trường nên chỉ kiểm tính chất trong probe).
final class FormulaMatrixInfoTests: XCTestCase {
    func n(_ d: Double) -> CellValue { .number(d) }
    func s(_ str: String) -> CellValue { .string(str) }
    func err(_ e: String) -> CellValue { .error(e) }

    /// Engine 2 sheet: "Data" (thứ 1) + "Sheet1" (thứ 2).
    func engine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.addSheet("Sheet1")
        for (k, v) in ["A1": 1.0, "B1": 2.0, "A2": 3.0, "B2": 4.0] {
            e.setValue(.number(v), sheet: "Data", at: k)
        }
        e.setValue(.string("txt"), sheet: "Sheet1", at: "A1")
        e.setValue(.number(5), sheet: "Sheet1", at: "C1")
        return e
    }

    func calc(_ formula: String, _ sheet: String = "Sheet1", at: String = "Z99") -> CellValue {
        let e = engine()
        e.setFormula(formula, sheet: sheet, at: at)
        e.recalculate()
        return e.value(sheet: sheet, at: at)
    }

    func num(_ formula: String, _ sheet: String = "Sheet1", at: String = "Z99") -> Double {
        if case .number(let d) = calc(formula, sheet, at: at) { return d }
        XCTFail("mong số, nhận \(calc(formula, sheet, at: at)) cho \(formula)")
        return .nan
    }

    /// Đặt công thức mảng (CSE) lên vùng rồi đọc toàn bộ giá trị theo thứ tự hàng.
    func cse(_ formula: String, _ range: String, _ sheet: String = "Data") -> [CellValue] {
        let e = engine()
        let r = CellRange(range)!
        e.setArrayFormula(formula, sheet: sheet, range: r)
        e.recalculate()
        var out: [CellValue] = []
        for row in r.start.row...r.end.row {
            for col in r.start.column...r.end.column {
                out.append(e.value(sheet: sheet, at: CellReference(column: col, row: row).a1))
            }
        }
        return out
    }

    func nums(_ values: [CellValue]) -> [Double] {
        values.map { v in
            if case .number(let d) = v { return d }
            XCTFail("mong số, nhận \(v)")
            return .nan
        }
    }

    /// Tính công thức trên engine cho trước (dùng khi cần neo tràn chung).
    func calcOn(_ e: FormulaEngine, _ formula: String, _ sheet: String = "Sheet1", at: String = "Z99") -> CellValue {
        e.setFormula(formula, sheet: sheet, at: at)
        e.recalculate()
        return e.value(sheet: sheet, at: at)
    }

    // MARK: MDETERM

    func testMdeterm2x2() {
        XCTAssertEqual(calc("=MDETERM(Data!A1:B2)"), n(-2), "det [[1,2],[3,4]] = -2")
        XCTAssertEqual(calc("=MDETERM({1,2;3,4})"), n(-2), "hằng mảng 2x2")
    }

    func testMdeterm3x3() {
        XCTAssertEqual(num("=MDETERM({1,2,3;0,1,4;5,6,0})"), 1, accuracy: 1e-9,
                       "det 3x3 = 1")
    }

    func testMdetermIdentitySingularScalar() {
        XCTAssertEqual(num("=MDETERM({1,0,0;0,1,0;0,0,1})"), 1, accuracy: 1e-9, "đơn vị")
        XCTAssertEqual(calc("=MDETERM({1,2;2,4})"), n(0), "suy biến → 0, không phải lỗi")
        XCTAssertEqual(calc("=MDETERM(5)"), n(5), "1x1 = chính nó")
        XCTAssertEqual(calc("=MDETERM({-3})"), n(-3))
    }

    func testMdetermErrors() {
        XCTAssertEqual(calc("=MDETERM(Data!A1:B3)"), err("#VALUE!"), "không vuông")
        XCTAssertEqual(calc("=MDETERM(Data!A1:B2,Data!A1:B2)"), err("#VALUE!"), "2 đối số")
        XCTAssertEqual(calc("=MDETERM()"), err("#VALUE!"), "0 đối số")
        // Ô chuỗi trong ma trận → #VALUE!.
        let e = engine()
        e.setValue(.string("x"), sheet: "Data", at: "B1")
        e.setFormula("=MDETERM(Data!A1:B2)", sheet: "Sheet1", at: "Z99")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "Z99"), err("#VALUE!"))
        // Ô trống trong ma trận → #VALUE!.
        let e2 = engine()
        e2.clear(sheet: "Data", at: "B1")
        e2.setFormula("=MDETERM(Data!A1:B2)", sheet: "Sheet1", at: "Z99")
        e2.recalculate()
        XCTAssertEqual(e2.value(sheet: "Sheet1", at: "Z99"), err("#VALUE!"))
        // Ô lỗi lan truyền nguyên vẹn.
        let e3 = engine()
        e3.setFormula("=1/0", sheet: "Data", at: "B1")
        e3.setFormula("=MDETERM(Data!A1:B2)", sheet: "Sheet1", at: "Z99")
        e3.recalculate()
        XCTAssertEqual(e3.value(sheet: "Sheet1", at: "Z99"), err("#DIV/0!"))
    }

    // MARK: MINVERSE

    func testMinverse2x2() {
        let got = nums(cse("=MINVERSE({4,7;2,6})", "D1:E2"))
        XCTAssertEqual(got.count, 4)
        XCTAssertEqual(got[0], 0.6, accuracy: 1e-9)
        XCTAssertEqual(got[1], -0.7, accuracy: 1e-9)
        XCTAssertEqual(got[2], -0.2, accuracy: 1e-9)
        XCTAssertEqual(got[3], 0.4, accuracy: 1e-9)
    }

    func testMinverseIdentityAnd1x1() {
        let got = nums(cse("=MINVERSE({1,0,0;0,1,0;0,0,1})", "D1:F3"))
        XCTAssertEqual(got, [1, 0, 0, 0, 1, 0, 0, 0, 1], "đơn vị nghịch đảo ra chính nó")
        XCTAssertEqual(calc("=MINVERSE(4)"), n(0.25), "1x1")
    }

    func testMinverseErrors() {
        XCTAssertEqual(calc("=MINVERSE({1,2;2,4})"), err("#NUM!"), "suy biến")
        XCTAssertEqual(calc("=MINVERSE(Data!A1:B3)"), err("#VALUE!"), "không vuông")
        XCTAssertEqual(calc("=MINVERSE({1,\"x\";3,4})"), err("#VALUE!"), "chuỗi trong ma trận")
        XCTAssertEqual(calc("=MINVERSE()"), err("#VALUE!"))
    }

    // MARK: SHEET / SHEETS

    func testSheet() {
        XCTAssertEqual(calc("=SHEET()", "Sheet1"), n(2), "công thức ở Sheet1")
        XCTAssertEqual(calc("=SHEET()", "Data"), n(1), "công thức ở Data")
        XCTAssertEqual(calc("=SHEET(Data!A1)"), n(1))
        XCTAssertEqual(calc("=SHEET(Sheet1!A1)"), n(2))
        XCTAssertEqual(calc("=SHEET(\"Data\")"), n(1), "tên sheet dạng chuỗi")
        XCTAssertEqual(calc("=SHEET(\"data\")"), n(1), "không phân biệt hoa/thường")
        XCTAssertEqual(calc("=SHEET(\"Nope\")"), err("#REF!"), "tên không có")
        XCTAssertEqual(calc("=SHEET(5)"), err("#VALUE!"))
        XCTAssertEqual(calc("=SHEET(Data!A1,Data!A1)"), err("#VALUE!"))
    }

    func testSheets() {
        XCTAssertEqual(calc("=SHEETS()"), n(2), "workbook có 2 sheet")
        XCTAssertEqual(calc("=SHEETS(Data!A1)"), n(1), "tham chiếu một sheet")
        XCTAssertEqual(calc("=SHEETS(5)"), err("#VALUE!"))
        XCTAssertEqual(calc("=SHEETS(\"Data\")"), err("#VALUE!"))
    }

    // MARK: CELL

    func testCellAddressColRow() {
        XCTAssertEqual(calc("=CELL(\"address\",Data!B2)"), s("Data!$B$2"),
                       "khác sheet thì kèm tên sheet")
        XCTAssertEqual(calc("=CELL(\"address\",C1)"), s("$C$1"), "cùng sheet thì chỉ địa chỉ")
        XCTAssertEqual(calc("=CELL(\"address\")", "Sheet1", at: "Z99"), s("$Z$99"),
                       "không tham chiếu → ô chứa công thức")
        XCTAssertEqual(calc("=CELL(\"col\",Data!B2)"), n(2))
        XCTAssertEqual(calc("=CELL(\"row\",Data!B2)"), n(2))
        XCTAssertEqual(calc("=CELL(\"COL\",Data!B2)"), n(2), "không phân biệt hoa/thường")
    }

    func testCellTypeContents() {
        XCTAssertEqual(calc("=CELL(\"type\",Data!A1)"), s("v"), "số → v")
        XCTAssertEqual(calc("=CELL(\"type\",Sheet1!A1)"), s("l"), "chuỗi → l")
        XCTAssertEqual(calc("=CELL(\"type\",Sheet1!B1)"), s("b"), "trống → b")
        XCTAssertEqual(calc("=CELL(\"contents\",Data!A1)"), n(1))
        XCTAssertEqual(calc("=CELL(\"contents\",Sheet1!A1)"), s("txt"))
        XCTAssertEqual(calc("=CELL(\"contents\",Sheet1!B1)"), n(0), "trống → 0")
        let e = engine()
        e.setFormula("=1/0", sheet: "Data", at: "A1")
        e.setFormula("=CELL(\"contents\",Data!A1)", sheet: "Sheet1", at: "Z99")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "Z99"), err("#DIV/0!"), "ô lỗi giữ nguyên mã")
    }

    func testCellStaticInfoAndErrors() {
        XCTAssertEqual(calc("=CELL(\"filename\",Data!A1)"), s(""), "engine không giữ đường dẫn tệp")
        XCTAssertEqual(calc("=CELL(\"format\",Data!A1)"), s("G"), "engine không lưu định dạng số")
        XCTAssertEqual(calc("=CELL(\"width\",Data!A1)"), n(8.43), "rộng cột mặc định Excel")
        XCTAssertEqual(calc("=CELL(\"badtype\",Data!A1)"), err("#VALUE!"))
        XCTAssertEqual(calc("=CELL(\"col\",5)"), err("#VALUE!"), "tham chiếu không phải vùng")
        XCTAssertEqual(calc("=CELL()"), err("#VALUE!"))
        XCTAssertEqual(calc("=CELL(5,Data!A1)"), err("#VALUE!"))
    }

    // MARK: INFO

    func testInfo() {
        XCTAssertEqual(calc("=INFO(\"release\")"), s("16.0"))
        XCTAssertEqual(calc("=INFO(\"system\")"), s("mac"))
        XCTAssertEqual(calc("=INFO(\"recalc\")"), s("Automatic"))
        XCTAssertEqual(calc("=INFO(\"numfile\")"), n(2), "số sheet của workbook")
        XCTAssertEqual(calc("=INFO(\"origin\")"), s("$A$1"))
        XCTAssertEqual(calc("=INFO(\"directory\")"), s(""), "engine không giữ thư mục")
        if case .string(let os) = calc("=INFO(\"osversion\")") {
            XCTAssertFalse(os.isEmpty, "osversion là chuỗi không rỗng")
        } else {
            XCTFail("INFO(\"osversion\") phải trả chuỗi")
        }
        XCTAssertEqual(calc("=INFO(\"badtype\")"), err("#VALUE!"))
        XCTAssertEqual(calc("=INFO(5)"), err("#VALUE!"))
        XCTAssertEqual(calc("=INFO()"), err("#VALUE!"))
        XCTAssertEqual(calc("=INFO(\"memavail\")"), err("#VALUE!"), "chưa hỗ trợ")
    }

    // MARK: M7 lát 184 — TYPE/SHEET/SHEETS/CELL/INFO với đối số mảng/vùng/tràn.

    func testSlice184TypeArraySpill() {
        // TYPE đã trả 64 cho mảng/vùng (khóa ở Slice2Tests); lát này khóa
        // thêm tràn và SEQUENCE (Excel: giá trị là mảng → 64).
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc("=TYPE(Data!A1:B2)"), n(64), "vùng nhiều ô → 64")
        XCTAssertEqual(calc("=TYPE({1,\"a\"})"), n(64), "hằng mảng → 64")
        XCTAssertEqual(calc("=TYPE(SEQUENCE(3))"), n(64), "kết quả hàm trả mảng → 64")
        XCTAssertEqual(calcOn(e, "=TYPE(Data!D1#)"), n(64), "tràn → 64")
        XCTAssertEqual(calc("=TYPE(TRUE)"), n(4), "logic → 4 (LO trả 1, lệch đã biết của oracle)")
        XCTAssertEqual(calc("=TYPE(Data!A9)"), n(1), "ô trống → 1")
    }

    func testSlice184SheetArraySpill() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        // Mảng hằng tên sheet nâng theo từng phần tử.
        e.setFormula("=SHEET({\"Data\",\"Sheet1\"})", sheet: "Data", at: "G1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "G1"), n(1))
        XCTAssertEqual(e.value(sheet: "Data", at: "H1"), n(2))
        XCTAssertEqual(calc("=INDEX(SHEET({\"Data\",\"Sheet1\"}),2)"), n(2))
        // Tham chiếu tràn là một tham chiếu → số sheet của neo.
        XCTAssertEqual(calcOn(e, "=SHEET(Data!D1#)"), n(1))
        XCTAssertEqual(calcOn(e, "=LET(t,Data!D1#,SHEET(t))"), n(1), "biến LET giữ tràn")
        // Lỗi theo từng phần tử.
        XCTAssertEqual(calc("=INDEX(SHEET({\"Data\",\"Nope\"}),2)"), err("#REF!"), "tên không có → #REF! từng ô")
        XCTAssertEqual(calc("=INDEX(SHEET({\"Data\",5}),2)"), err("#VALUE!"), "số → #VALUE! từng ô")
        // Vùng tham chiếu giữ vô hướng: số sheet của vùng.
        XCTAssertEqual(calc("=SHEET(Data!A1:B2)"), n(1))
        // Mảng 1x1 ép về phần tử duy nhất.
        XCTAssertEqual(calc("=SHEET({\"Data\"})"), n(1))
        XCTAssertEqual(calc("=SHEET({\"Nope\"})"), err("#REF!"))
        // Trong CSE ánh xạ theo vị trí từng ô như scalar().
        XCTAssertEqual(cse("=SHEET({\"Data\",\"Sheet1\"})", "D1:E1"),
                       [n(1), n(2)])
    }

    func testSlice184SheetsArraySpill() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        // Mảng hằng chữ KHÔNG phải tham chiếu → #VALUE! cả lần gọi
        // (SHEETS không nâng như SHEET vì đối số phải là tham chiếu).
        XCTAssertEqual(calc("=SHEETS({\"Data\",\"Sheet1\"})"), err("#VALUE!"))
        XCTAssertEqual(calc("=INDEX(SHEETS({\"Data\",\"Sheet1\"}),2)"), err("#VALUE!"))
        XCTAssertEqual(calc("=SHEETS(SEQUENCE(3))"), err("#VALUE!"))
        // Tham chiếu tràn là một tham chiếu → 1.
        XCTAssertEqual(calcOn(e, "=SHEETS(Data!D1#)"), n(1))
        XCTAssertEqual(calcOn(e, "=LET(t,Data!D1#,SHEETS(t))"), n(1), "biến LET giữ tràn")
        // Vùng tham chiếu giữ vô hướng.
        XCTAssertEqual(calc("=SHEETS(Data!A1:B2)"), n(1))
        // Chuỗi không phải tham chiếu → #VALUE! (kể cả mảng 1x1).
        XCTAssertEqual(calc("=SHEETS({\"Data\"})"), err("#VALUE!"))
    }

    func testSlice184CellArrayInfoType() {
        let e = engine()
        e.setValue(.string("row"), sheet: "Data", at: "E1")
        e.setValue(.string("col"), sheet: "Data", at: "E2")
        // Loại_thông_tin là mảng hằng → tràn theo từng phần tử.
        e.setFormula("=CELL({\"row\",\"col\"},Data!A1)", sheet: "Data", at: "G1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "G1"), n(1))
        XCTAssertEqual(e.value(sheet: "Data", at: "H1"), n(1))
        XCTAssertEqual(calc("=INDEX(CELL({\"row\",\"col\"},Data!A1),2)"), n(1))
        // Mảng dọc.
        e.setFormula("=CELL({\"row\";\"col\"},Data!B2)", sheet: "Data", at: "G1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "G1"), n(2))
        XCTAssertEqual(e.value(sheet: "Data", at: "G2"), n(2))
        XCTAssertEqual(calc("=INDEX(CELL({\"row\";\"col\"},Data!B2),2)"), n(2))
        // Vùng làm đối số lấy giá trị từng ô.
        e.setFormula("=CELL(Data!E1:E2,Data!A1)", sheet: "Data", at: "G1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "G1"), n(1))
        XCTAssertEqual(e.value(sheet: "Data", at: "G2"), n(1))
        XCTAssertEqual(calcOn(e, "=INDEX(CELL(Data!E1:E2,Data!A1),2)"), n(1))
        // Lỗi ở ô loại chỉ lan cho ô đó; tham chiếu giữ góc trên-trái.
        XCTAssertEqual(calc("=INDEX(CELL({\"row\",\"nosuch\"},Data!A1),1)"), n(1))
        XCTAssertEqual(calc("=INDEX(CELL({\"row\",\"nosuch\"},Data!A1),2)"), err("#VALUE!"))
        XCTAssertEqual(calc("=INDEX(CELL({\"row\",\"col\"},Data!A1:B2),2)"), n(1),
                       "tham chiếu lấy góc trên-trái cho mọi phần tử")
        XCTAssertEqual(calc("=CELL(\"row\",{1,2})"), err("#VALUE!"), "tham chiếu không phải mảng hằng")
        // Trong CSE ánh xạ theo vị trí từng ô như scalar().
        XCTAssertEqual(cse("=CELL({\"row\",\"col\"},Data!A1)", "D1:E1"),
                       [n(1), n(1)])
    }

    func testSlice184CellSpillRef() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        // Tham chiếu tràn lấy ô neo (D1) thay vì #VALUE!.
        XCTAssertEqual(calcOn(e, "=CELL(\"row\",Data!D1#)"), n(1))
        XCTAssertEqual(calcOn(e, "=CELL(\"address\",Data!D1#)"), s("Data!$D$1"))
        XCTAssertEqual(calcOn(e, "=CELL(\"contents\",Data!D1#)"), n(1))
        XCTAssertEqual(calcOn(e, "=CELL(\"type\",Data!D1#)"), s("v"))
        XCTAssertEqual(calcOn(e, "=LET(t,Data!D1#,CELL(\"address\",t))"), s("Data!$D$1"),
                       "biến LET giữ tràn")
        // Loại_thông_tin là mảng + tham chiếu tràn: neo D1 → row 1, col 4.
        XCTAssertEqual(calcOn(e, "=INDEX(CELL({\"row\",\"col\"},Data!D1#),2)"), n(4))
        // Kết quả hàm trả mảng (không có neo) không phải tham chiếu.
        XCTAssertEqual(calc("=CELL(\"row\",SEQUENCE(3))"), err("#VALUE!"))
    }

    func testSlice184InfoArrayInfoType() {
        let e = engine()
        e.setValue(.string("release"), sheet: "Data", at: "E3")
        e.setValue(.string("numfile"), sheet: "Data", at: "E4")
        // Loại_thông_tin là mảng hằng → tràn theo từng phần tử.
        e.setFormula("=INFO({\"release\",\"system\"})", sheet: "Data", at: "G1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "G1"), s("16.0"))
        XCTAssertEqual(e.value(sheet: "Data", at: "H1"), s("mac"))
        XCTAssertEqual(calc("=INDEX(INFO({\"release\",\"system\"}),2)"), s("mac"))
        XCTAssertEqual(calc("=INDEX(INFO({\"numfile\",\"recalc\"}),1)"), n(2))
        XCTAssertEqual(calc("=INDEX(INFO({\"numfile\",\"recalc\"}),2)"), s("Automatic"))
        // Vùng làm đối số lấy giá trị từng ô.
        e.setFormula("=INFO(Data!E3:E4)", sheet: "Data", at: "G1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "G1"), s("16.0"))
        XCTAssertEqual(e.value(sheet: "Data", at: "G2"), n(2))
        XCTAssertEqual(calcOn(e, "=INDEX(INFO(Data!E3:E4),2)"), n(2))
        // Lỗi ở ô loại chỉ lan cho ô đó.
        XCTAssertEqual(calc("=INDEX(INFO({\"release\",\"nosuch\"}),1)"), s("16.0"))
        XCTAssertEqual(calc("=INDEX(INFO({\"release\",\"nosuch\"}),2)"), err("#VALUE!"))
        // Trong CSE ánh xạ theo vị trí từng ô như scalar().
        XCTAssertEqual(cse("=INFO({\"release\",\"numfile\"})", "D1:E1"),
                       [s("16.0"), n(2)])
    }
}
