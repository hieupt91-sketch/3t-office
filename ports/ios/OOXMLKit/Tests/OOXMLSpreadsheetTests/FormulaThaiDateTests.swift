import XCTest
@testable import OOXMLSpreadsheet

/// M7 lát 85: THAIYEAR / THAIMONTHOFYEAR / THAIDAYOFWEEK — ngày Thái, lịch Phật giáo
/// (INBOX-MAC #17).
///
/// Lịch Thái (dương lịch Phật giáo) có tháng/ngày giống hệt lịch Gregorian, chỉ
/// khác năm: năm Phật lịch = năm Gregorian + 543.
/// - THAIYEAR(serial) = YEAR(serial) + 543.
/// - THAIMONTHOFYEAR(serial) = MONTH(serial).
/// - THAIDAYOFWEEK(serial) = WEEKDAY(serial, 1): 1 = Chủ nhật … 7 = Thứ bảy.
/// Đối số xử lý như YEAR/MONTH/WEEKDAY (dateArg): chuỗi ngày được ép kiểu,
/// serial âm hoặc vượt 9999-12-31 → #NUM!, không phải ngày → #VALUE!.
/// Giá trị kỳ vọng tính tay từ lịch Gregorian (MS-XLSX §2.2: mỗi hàm 1 đối số);
/// LibreOffice 24.2.7.2 không có 3 hàm này nên probe ghi nhận oracle-unsupported.
final class FormulaThaiDateTests: XCTestCase {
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

    // MARK: THAIYEAR — năm Phật lịch = năm Gregorian + 543

    func testThaiYear() {
        XCTAssertEqual(num("THAIYEAR(DATE(2024,1,15))"), 2567)
        XCTAssertEqual(num("THAIYEAR(DATE(2023,1,1))"), 2566)
        XCTAssertEqual(num("THAIYEAR(44927)"), 2566, "2023-01-01 dạng serial")
        XCTAssertEqual(num("THAIYEAR(1)"), 2443, "1900-01-01")
        XCTAssertEqual(num("THAIYEAR(60)"), 2443, "29/02/1900 (bug Excel)")
        XCTAssertEqual(num("THAIYEAR(0)"), 2442, "Excel THAIYEAR(0) = 2442 (lat 398)")
        XCTAssertEqual(num("THAIYEAR(DATE(2000,2,29))"), 2543, "năm nhuận")
        XCTAssertEqual(num("THAIYEAR(DATE(9999,12,31))"), 10542, "serial lớn nhất")
        XCTAssertEqual(num("THAIYEAR(2958465)"), 10542)
        XCTAssertEqual(num("THAIYEAR(44927.9)"), 2566, "phần thập phân giờ bị bỏ")
        XCTAssertEqual(num("THAIYEAR(\"2024-01-15\")"), 2567, "chuỗi ngày ép kiểu")
        XCTAssertEqual(num("THAIYEAR(\"15/1/2024\")"), 2567, "chuỗi d/m/yyyy")
        XCTAssertEqual(num("THAIYEAR(DATE(2024,1,15))"), num("YEAR(DATE(2024,1,15))") + 543,
                       "THAIYEAR = YEAR + 543")
    }

    // MARK: THAIMONTHOFYEAR — tháng 1..12 như MONTH

    func testThaiMonthOfYear() {
        XCTAssertEqual(num("THAIMONTHOFYEAR(DATE(2024,1,15))"), 1)
        XCTAssertEqual(num("THAIMONTHOFYEAR(DATE(2024,12,31))"), 12)
        XCTAssertEqual(num("THAIMONTHOFYEAR(44927)"), 1)
        XCTAssertEqual(num("THAIMONTHOFYEAR(1)"), 1)
        XCTAssertEqual(num("THAIMONTHOFYEAR(60)"), 2, "29/02/1900")
        XCTAssertEqual(num("THAIMONTHOFYEAR(0)"), 1, "1900-01-00")
        XCTAssertEqual(num("THAIMONTHOFYEAR(DATE(9999,12,31))"), 12)
        XCTAssertEqual(num("THAIMONTHOFYEAR(\"15/1/2024\")"), 1)
        XCTAssertEqual(num("THAIMONTHOFYEAR(DATE(2024,7,4))"), num("MONTH(DATE(2024,7,4))"),
                       "THAIMONTHOFYEAR = MONTH")
    }

    // MARK: THAIDAYOFWEEK — 1 = Chủ nhật … 7 = Thứ bảy như WEEKDAY loại 1

    func testThaiDayOfWeek() {
        XCTAssertEqual(num("THAIDAYOFWEEK(1)"), 1, "1900-01-01 Chủ nhật")
        XCTAssertEqual(num("THAIDAYOFWEEK(2)"), 2, "1900-01-02 Thứ hai")
        XCTAssertEqual(num("THAIDAYOFWEEK(7)"), 7, "1900-01-06 Thứ bảy")
        XCTAssertEqual(num("THAIDAYOFWEEK(0)"), 7, "serial 0 = Thứ bảy như WEEKDAY")
        XCTAssertEqual(num("THAIDAYOFWEEK(60)"), 4, "29/02/1900 Thứ tư")
        XCTAssertEqual(num("THAIDAYOFWEEK(44927)"), 1, "2023-01-01 Chủ nhật")
        XCTAssertEqual(num("THAIDAYOFWEEK(DATE(2024,1,15))"), 2, "2024-01-15 Thứ hai")
        XCTAssertEqual(num("THAIDAYOFWEEK(DATE(2000,2,29))"), 3, "2000-02-29 Thứ ba")
        XCTAssertEqual(num("THAIDAYOFWEEK(DATE(9999,12,31))"), 6, "9999-12-31 Thứ sáu")
        XCTAssertEqual(num("THAIDAYOFWEEK(TRUE)"), 1, "TRUE ép thành serial 1")
        XCTAssertEqual(num("THAIDAYOFWEEK(DATE(2024,1,15))"), num("WEEKDAY(DATE(2024,1,15))"),
                       "THAIDAYOFWEEK = WEEKDAY loại 1")
    }

    // MARK: Lỗi

    func testThaiDateErrors() {
        XCTAssertEqual(calc("=THAIYEAR()"), err("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc("=THAIYEAR(1,2)"), err("#VALUE!"), "thừa đối số")
        XCTAssertEqual(calc("=THAIMONTHOFYEAR()"), err("#VALUE!"))
        XCTAssertEqual(calc("=THAIDAYOFWEEK(1,1)"), err("#VALUE!"), "không nhận loại trả về")
        XCTAssertEqual(calc("=THAIYEAR(-1)"), err("#NUM!"), "serial âm")
        XCTAssertEqual(calc("=THAIMONTHOFYEAR(-0.5)"), err("#NUM!"))
        XCTAssertEqual(calc("=THAIDAYOFWEEK(2958466)"), err("#NUM!"), "vượt 9999-12-31")
        XCTAssertEqual(calc("=THAIYEAR(\"abc\")"), err("#VALUE!"), "chuỗi không phải ngày")
        XCTAssertEqual(calc("=THAIYEAR(\"2024-02-30\")"), err("#VALUE!"), "ngày không tồn tại")
        XCTAssertEqual(calc("=THAIMONTHOFYEAR(\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("=THAIDAYOFWEEK(1/0)"), err("#DIV/0!"), "lỗi đối số lan truyền")
    }

    // MARK: Tham chiếu ô

    func testThaiDateFromCell() {
        let cells: [String: CellValue] = ["A1": n(44927), "A2": n(0)]
        XCTAssertEqual(num("THAIYEAR(A1)", cells), 2566)
        XCTAssertEqual(num("THAIMONTHOFYEAR(A1)", cells), 1)
        XCTAssertEqual(num("THAIDAYOFWEEK(A1)", cells), 1)
        XCTAssertEqual(num("THAIYEAR(A2)", cells), 2442, "Excel THAIYEAR o trong = 2442 (lat 398)")
    }
}
