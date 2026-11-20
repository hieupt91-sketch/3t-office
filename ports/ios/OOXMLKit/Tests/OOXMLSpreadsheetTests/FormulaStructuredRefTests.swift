import XCTest
import OOXMLTestSupport
@testable import OOXMLSpreadsheet

/// M7 lát 103: tham chiếu có cấu trúc của bảng (ListObject) — `Bang1[Gia]`,
/// `Bang1[[#Data],[Gia]]`, `Bang1[#All]`, `Bang1[@Gia]`, tên bảng trần.
/// Dữ liệu kiểm: bảng Bang1 trên sheet Data, A1:B5 (tiêu đề Ten/Gia;
/// a/10, b/20, c/30; tổng Tong/60). Đối chiếu LibreOffice 24.2.7.2 bằng
/// probe-lat103 (23 ca); engine theo Excel ở 4 điểm LO lệch: cột lạ → #REF!
/// (LO #NAME?), bảng lạ → #REF! (LO #VALUE!), nhiều cột hợp lệ (LO #N/A),
/// `@Gia` viết tắt hợp lệ (LO #NAME? — chỉ `[[#This Row],[Gia]]` chạy).
/// Giới hạn đã biết: vùng dữ liệu 0 hàng → SUM = 0 nhưng ROWS → #VALUE!
/// (chưa có vùng rỗng trong mô hình). M7 lát 105: `INDIRECT("Bang1[Gia]")`
/// và `INDIRECT("Bang1")` (tên bảng trần) — đối chiếu LibreOffice 24.2.7.2
/// bằng probe-lat105 (20 ca KQ + 3 ca Data); engine theo Excel ở các điểm
/// LO lệch: cột lạ → #REF! (LO #NAME?), `@Gia` viết tắt hợp lệ (LO #NAME?),
/// nhiều cột hợp lệ (LO #REF! qua INDIRECT), `Data!Bang1[Gia]` có định rõ
/// sheet không được nhận — cả trực tiếp (#NAME!) lẫn qua INDIRECT (#REF!),
/// LO cũng trả #REF! — Excel thật chưa kiểm, #11), tên bảng trần
/// `INDIRECT("Bang1")` = toàn bảng [#All] như tham chiếu trực tiếp (LO qua
/// INDIRECT chỉ trả vùng dữ liệu 60 — Excel thật chưa kiểm, #11).
final class FormulaStructuredRefTests: XCTestCase {
    private func engine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.addSheet("KQ")
        e.setValue(.string("Ten"), sheet: "Data", at: "A1")
        e.setValue(.string("Gia"), sheet: "Data", at: "B1")
        e.setValue(.string("a"), sheet: "Data", at: "A2")
        e.setValue(.number(10), sheet: "Data", at: "B2")
        e.setValue(.string("b"), sheet: "Data", at: "A3")
        e.setValue(.number(20), sheet: "Data", at: "B3")
        e.setValue(.string("c"), sheet: "Data", at: "A4")
        e.setValue(.number(30), sheet: "Data", at: "B4")
        e.setValue(.string("Tong"), sheet: "Data", at: "A5")
        e.setValue(.number(60), sheet: "Data", at: "B5")
        e.defineTable(SpreadsheetTable(
            name: "Bang1", sheet: "Data",
            ref: CellRange("A1", "B5"),
            columns: ["Ten", "Gia"], headerRowCount: 1, totalsRowCount: 1))
        return e
    }

    private func calc(_ e: FormulaEngine, _ formula: String, sheet: String = "KQ", at: String = "Z99") -> CellValue {
        e.setFormula(formula, sheet: sheet, at: at)
        e.recalculate()
        return e.value(sheet: sheet, at: at)
    }

    func testParseStructuredRef() throws {
        let expr = try FormulaParser.parse("=SUM(Bang1[[#Data],[Gia]])")
        XCTAssertEqual(expr, .call("SUM", [.structuredRef(table: "Bang1", sections: [.data], columns: ["Gia"])]))
        XCTAssertEqual(try FormulaParser.parse("Bang1[Gia]"),
                       .structuredRef(table: "Bang1", sections: [.data], columns: ["Gia"]))
        XCTAssertEqual(try FormulaParser.parse("Bang1[@Gia]"),
                       .structuredRef(table: "Bang1", sections: [.thisRow], columns: ["Gia"]))
        XCTAssertEqual(try FormulaParser.parse("Bang1[#All]"),
                       .structuredRef(table: "Bang1", sections: [.all], columns: []))
    }

    func testColumnSum() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(Bang1[Gia])"), .number(60))
        XCTAssertEqual(calc(e, "=SUM(Bang1[[#Data],[Gia]])"), .number(60))
    }

    func testHeadersColumn() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(Bang1[[#Headers],[Gia]])"), .number(0))
        XCTAssertEqual(calc(e, "=Bang1[[#Headers],[Ten]]"), .string("Ten"))
    }

    func testDataAndAllSections() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(Bang1[#Data])"), .number(60))
        XCTAssertEqual(calc(e, "=COLUMNS(Bang1[#Data])"), .number(2))
        XCTAssertEqual(calc(e, "=SUM(Bang1[#All])"), .number(120))
        XCTAssertEqual(calc(e, "=ROWS(Bang1[#All])"), .number(5))
    }

    func testTotalsSection() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(Bang1[#Totals])"), .number(60))
        XCTAssertEqual(calc(e, "=ROWS(Bang1[#Totals])"), .number(1))
        XCTAssertEqual(calc(e, "=SUM(Bang1[[#Totals],[Gia]])"), .number(60))
    }

    func testRowsColumnsIndex() {
        let e = engine()
        XCTAssertEqual(calc(e, "=ROWS(Bang1[Gia])"), .number(3))
        XCTAssertEqual(calc(e, "=ROWS(Bang1[#Headers])"), .number(1))
        XCTAssertEqual(calc(e, "=INDEX(Bang1[Gia],2)"), .number(20))
    }

    func testTextColumn() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(Bang1[Ten])"), .number(0))
        XCTAssertEqual(calc(e, "=COUNTA(Bang1[Ten])"), .number(3))
    }

    func testUnknownColumnIsRefError() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(Bang1[KhongCo])"), .error("#REF!"))
    }

    func testUnknownTableIsRefError() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(BangX[Gia])"), .error("#REF!"))
    }

    func testBareTableNameIsWholeTable() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(Bang1)"), .number(120))
    }

    func testHeadersPlusDataColumn() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(Bang1[[#Headers],[#Data],[Gia]])"), .number(60))
    }

    func testMultiColumnMergesToRange() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(Bang1[[Gia],[Ten]])"), .number(60))
        // Vùng gộp A2:B4 (3x2): 1 chỉ số trên mảng 2 chiều → cả hàng → #VALUE!
        // ở ô đơn (giống INDEX(A1:C4,2) — FormulaFunctionsSlice2Tests).
        XCTAssertEqual(calc(e, "=INDEX(Bang1[[Gia],[Ten]],2)"), .error("#VALUE!"))
        // 2 chỉ số chứng minh hình dạng gộp (không phải xếp chồng 6x1):
        // hàng 2 cột 1 = "b"; hàng 1 cột 2 = 10.
        XCTAssertEqual(calc(e, "=INDEX(Bang1[[Gia],[Ten]],2,1)"), .string("b"))
        XCTAssertEqual(calc(e, "=INDEX(Bang1[[Gia],[Ten]],1,2)"), .number(10))
    }

    func testThisRow() {
        let e = engine()
        XCTAssertEqual(calc(e, "=Bang1[@Gia]", sheet: "Data", at: "D2"), .number(10))
        XCTAssertEqual(calc(e, "=Bang1[@Ten]", sheet: "Data", at: "D3"), .string("b"))
        XCTAssertEqual(calc(e, "=Bang1[[#This Row],[Gia]]", sheet: "Data", at: "D4"), .number(30))
    }

    func testThisRowOutsideDataIsValueError() {
        let e = engine()
        // Hàng 1 là tiêu đề, hàng 19 ngoài bảng → #VALUE! (Excel; probe-lat103 ca 23).
        XCTAssertEqual(calc(e, "=Bang1[@Gia]", sheet: "KQ", at: "A1"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=SUM(Bang1[[#This Row],[Gia]])", sheet: "KQ", at: "A23"), .error("#VALUE!"))
    }

    func testCaseInsensitive() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(bang1[gia])"), .number(60))
        XCTAssertEqual(calc(e, "=SUM(BANG1[GIA])"), .number(60))
    }

    func testTopoDependencyThroughTable() {
        let e = engine()
        // Ô trong bảng là công thức: SUM qua tham chiếu có cấu trúc phải tính
        // sau ô đó (cạnh phụ thuộc qua expandedReferences).
        e.setFormula("=5+5", sheet: "Data", at: "B2")
        e.setFormula("=10+20", sheet: "Data", at: "B4")
        XCTAssertEqual(calc(e, "=SUM(Bang1[Gia])"), .number(60))
        XCTAssertEqual(calc(e, "=SUM(Bang1)"), .number(120))
    }

    func testColumnNameWithSpace() {
        let e = engine()
        e.addSheet("Kho")
        e.setValue(.string("Ten Hang"), sheet: "Kho", at: "A1")
        e.setValue(.string("Gia Ban"), sheet: "Kho", at: "B1")
        e.setValue(.string("x"), sheet: "Kho", at: "A2")
        e.setValue(.number(5), sheet: "Kho", at: "B2")
        e.setValue(.string("y"), sheet: "Kho", at: "A3")
        e.setValue(.number(7), sheet: "Kho", at: "B3")
        e.defineTable(SpreadsheetTable(
            name: "Bang2", sheet: "Kho",
            ref: CellRange("A1", "B3"),
            columns: ["Ten Hang", "Gia Ban"], headerRowCount: 1, totalsRowCount: 0))
        XCTAssertEqual(calc(e, "=SUM(Bang2[Gia Ban])"), .number(12))
        XCTAssertEqual(calc(e, "=INDEX(Bang2[[#Data],[Ten Hang]],1)"), .string("x"))
        XCTAssertEqual(calc(e, "=Bang2[@Gia Ban]", sheet: "Kho", at: "D2"), .number(5))
    }

    func testTableWithoutHeaderRow() {
        let e = engine()
        e.addSheet("KhongTieuDe")
        e.setValue(.number(3), sheet: "KhongTieuDe", at: "A1")
        e.setValue(.number(4), sheet: "KhongTieuDe", at: "B1")
        e.setValue(.number(5), sheet: "KhongTieuDe", at: "A2")
        e.setValue(.number(6), sheet: "KhongTieuDe", at: "B2")
        e.defineTable(SpreadsheetTable(
            name: "Bang4", sheet: "KhongTieuDe",
            ref: CellRange("A1", "B2"),
            columns: ["C1", "C2"], headerRowCount: 0, totalsRowCount: 0))
        XCTAssertEqual(calc(e, "=SUM(Bang4[C1])"), .number(8))
        XCTAssertEqual(calc(e, "=SUM(Bang4[C2])"), .number(10))
        XCTAssertEqual(calc(e, "=SUM(Bang4[#Headers])"), .number(0))
    }

    func testEmptyDataBodySumsToZero() {
        let e = engine()
        e.addSheet("Rong")
        e.setValue(.string("Ten"), sheet: "Rong", at: "A1")
        e.setValue(.string("Gia"), sheet: "Rong", at: "B1")
        e.defineTable(SpreadsheetTable(
            name: "Bang3", sheet: "Rong",
            ref: CellRange("A1", "B1"),
            columns: ["Ten", "Gia"], headerRowCount: 1, totalsRowCount: 0))
        XCTAssertEqual(calc(e, "=SUM(Bang3[Gia])"), .number(0))
    }

    // MARK: M7 lát 105 — INDIRECT("tham chiếu có cấu trúc")

    func testIndirectStructuredRef() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"Bang1[Gia]\"))"), .number(60))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"Bang1[[#Data],[Gia]]\"))"), .number(60))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"Bang1[#Totals]\"))"), .number(60))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"Bang1[#All]\"))"), .number(120))
        XCTAssertEqual(calc(e, "=ROWS(INDIRECT(\"Bang1[Gia]\"))"), .number(3))
        XCTAssertEqual(calc(e, "=INDEX(INDIRECT(\"Bang1[Gia]\"),2)"), .number(20))
        XCTAssertEqual(calc(e, "=INDIRECT(\"Bang1[[#Headers],[Ten]]\")"), .string("Ten"))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"Bang1[#Data]\"))"), .number(60))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"Bang1[Ten]\"))"), .number(0))
        XCTAssertEqual(calc(e, "=ISREF(INDIRECT(\"Bang1[Gia]\"))"), .bool(true))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"Bang1[[#Headers],[#Data],[Gia]]\"))"), .number(60))
    }

    func testIndirectBareTableName() {
        let e = engine()
        // INDIRECT("Bang1") = tham chiếu trực tiếp Bang1 = toàn bảng [#All]
        // (lát 103); LO qua INDIRECT chỉ trả vùng dữ liệu (60) — Excel thật
        // chưa kiểm, #11 (probe-lat105 ca 8–9).
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"Bang1\"))"), .number(120))
        XCTAssertEqual(calc(e, "=ROWS(INDIRECT(\"Bang1\"))"), .number(5))
    }

    func testIndirectStructuredRefThisRow() {
        let e = engine()
        XCTAssertEqual(calc(e, "=INDIRECT(\"Bang1[@Gia]\")", sheet: "Data", at: "D2"), .number(10))
        XCTAssertEqual(calc(e, "=INDIRECT(\"Bang1[@Ten]\")", sheet: "Data", at: "D3"), .string("b"))
        XCTAssertEqual(calc(e, "=INDIRECT(\"Bang1[[#This Row],[Gia]]\")", sheet: "Data", at: "D4"), .number(30))
        // Ngoài vùng dữ liệu → #VALUE! (Excel; probe-lat105 ca 15, 19).
        XCTAssertEqual(calc(e, "=INDIRECT(\"Bang1[@Gia]\")"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=INDIRECT(\"Bang1[[#This Row],[Gia]]\")"), .error("#VALUE!"))
    }

    func testIndirectStructuredRefErrors() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"BangX[Gia]\"))"), .error("#REF!"))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"Bang1[KhongCo]\"))"), .error("#REF!"))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"Bang1[Gia\"))"), .error("#REF!"))
        // Nhiều cột hợp lệ như tham chiếu trực tiếp (Excel; LO qua INDIRECT
        // trả #REF! — probe-lat105 ca 13).
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"Bang1[[Gia],[Ten]]\"))"), .number(60))
    }

    func testIndirectStructuredRefSheetQualified() {
        let e = engine()
        // Tham chiếu có cấu trúc KHÔNG nhận tiền tố sheet — cả trực tiếp
        // (lỗi cú pháp → #NAME?, quy ước chung của engine) lẫn qua INDIRECT
        // (chuỗi không phân tích được → #REF!); LO cũng trả #REF! qua
        // INDIRECT (probe-lat105 ca 17). Excel thật chưa kiểm — #11.
        XCTAssertEqual(calc(e, "=SUM(Data!Bang1[Gia])"), .error("#NAME?"))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"Data!Bang1[Gia]\"))"), .error("#REF!"))
    }

    func testIndirectStructuredRefCaseInsensitive() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"bang1[gia]\"))"), .number(60))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"BANG1[GIA]\"))"), .number(60))
    }
}
