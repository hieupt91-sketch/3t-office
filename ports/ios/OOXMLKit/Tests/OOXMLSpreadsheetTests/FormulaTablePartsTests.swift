import XCTest
import OOXMLTestSupport
@testable import OOXMLSpreadsheet

/// M7 lát 104: nạp bảng (ListObject) từ `tableParts` của tệp .xlsx thật vào
/// `FormulaEngine(workbook:)` để tham chiếu có cấu trúc chạy trên tệp thật
/// (lát 103 chỉ đăng ký bảng trong bộ nhớ qua `defineTable`).
///
/// Fixture `table-structured-ref.xlsx` = probe.xlsx của lát 103, sinh bởi
/// `probe_lat103.py` (bảng Bang1 trên Data A1:B5: tiêu đề Ten/Gia, dữ liệu
/// a/10 b/20 c/30, tổng Tong/60; 23 công thức trên KQ + 3 công thức [@Gia]
/// trên Data). Giá trị kỳ vọng theo Excel — đã đối chiếu LibreOffice 24.2.7.2
/// ở lát 103; 4 điểm LO lệch Excel giữ nguyên ngữ nghĩa lát 103 (cột lạ /
/// bảng lạ → #REF!, nhiều cột gộp vùng, `@Gia` viết tắt hợp lệ).
final class FormulaTablePartsTests: XCTestCase {
    private func engineFromTableFixture() throws -> FormulaEngine {
        let wb = try Workbook(data: Fixtures.data("xlsx/table-structured-ref.xlsx"))
        let e = try FormulaEngine(workbook: wb)
        e.recalculate()
        return e
    }

    func testLoadTableFromFile() throws {
        let e = try engineFromTableFixture()
        let expected: [(String, CellValue)] = [
            ("A1", .number(60)), ("A2", .number(60)), ("A3", .number(0)),
            ("A4", .string("Ten")), ("A5", .number(60)), ("A6", .number(120)),
            ("A7", .number(60)), ("A8", .number(3)), ("A9", .number(1)),
            ("A10", .number(20)), ("A11", .number(0)), ("A12", .number(60)),
            ("A13", .number(3)), ("A14", .error("#REF!")), ("A15", .error("#REF!")),
            ("A16", .number(120)), ("A17", .number(60)), ("A18", .number(60)),
            ("A19", .error("#VALUE!")), ("A20", .number(2)), ("A21", .number(5)),
            ("A22", .number(1)), ("A23", .error("#VALUE!")),
        ]
        for (ref, value) in expected {
            XCTAssertEqual(e.value(sheet: "KQ", at: ref), value, "KQ!\(ref)")
        }
        XCTAssertEqual(e.value(sheet: "Data", at: "D2"), .number(10))
        XCTAssertEqual(e.value(sheet: "Data", at: "D3"), .string("b"))
        XCTAssertEqual(e.value(sheet: "Data", at: "D4"), .number(30))
        XCTAssertTrue(e.circularCells.isEmpty)
    }

    /// Bảng BangKe trong rich-excel.xlsx: ref A1:E6, không có hàng tổng,
    /// cột Số lượng = 500+120+8+300+25, cột Thành tiền là công thức chia sẻ
    /// C*D (500*85000 + 120*4500 + 8*1650000 + 300*2000 + 25*120000).
    /// (Giá trị đệm của B2 trên sheet Tổng hợp trong fixture là 59.340.000,
    /// cũ so với công thức — không khẳng định ở đây.)
    func testLoadTableFromRichExcelFixture() throws {
        let wb = try Workbook(data: Fixtures.data("xlsx/rich-excel.xlsx"))
        let e = try FormulaEngine(workbook: wb)
        e.setFormula("=SUM(BangKe[Số lượng])", sheet: "Tổng hợp", at: "Z1")
        e.setFormula("=SUM(BangKe[Thành tiền])", sheet: "Tổng hợp", at: "Z2")
        e.setFormula("=ROWS(BangKe[#Data])", sheet: "Tổng hợp", at: "Z3")
        e.setFormula("=COLUMNS(BangKe[#Data])", sheet: "Tổng hợp", at: "Z4")
        e.setFormula("=SUM(BangKe[#Headers])", sheet: "Tổng hợp", at: "Z5")
        e.setFormula("=SUM(BangKe[#Totals])", sheet: "Tổng hợp", at: "Z6")
        e.setFormula("=SUM(BangKe)", sheet: "Tổng hợp", at: "Z7")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Tổng hợp", at: "Z1"), .number(953))
        XCTAssertEqual(e.value(sheet: "Tổng hợp", at: "Z2"), .number(59_840_000))
        XCTAssertEqual(e.value(sheet: "Tổng hợp", at: "Z3"), .number(5))
        XCTAssertEqual(e.value(sheet: "Tổng hợp", at: "Z4"), .number(5))
        XCTAssertEqual(e.value(sheet: "Tổng hợp", at: "Z5"), .number(0))
        XCTAssertEqual(e.value(sheet: "Tổng hợp", at: "Z6"), .error("#REF!")) // lat 396: BangKe khong co hang tong -> #Totals #REF!
        // Toàn bảng: Mã 1+2+3+4+5, Số lượng 953, Đơn giá 1.861.500, Thành tiền 59.840.000.
        XCTAssertEqual(e.value(sheet: "Tổng hợp", at: "Z7"), .number(61_702_468))
    }

    /// Lưu rồi mở lại: `tableParts` + part bảng giữ nguyên nên engine nạp lại
    /// vẫn tính được tham chiếu có cấu trúc.
    func testRoundTripKeepsTable() throws {
        let wb = try Workbook(data: Fixtures.data("xlsx/table-structured-ref.xlsx"))
        let data = try wb.save()
        let wb2 = try Workbook(data: data)
        let e = try FormulaEngine(workbook: wb2)
        e.setFormula("=SUM(Bang1[Gia])", sheet: "KQ", at: "Z1")
        e.setFormula("=SUM(Bang1)", sheet: "KQ", at: "Z2")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z1"), .number(60))
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z2"), .number(120))
    }
}
