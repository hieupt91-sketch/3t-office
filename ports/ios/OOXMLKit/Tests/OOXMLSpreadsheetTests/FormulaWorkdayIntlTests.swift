import XCTest
@testable import OOXMLSpreadsheet

/// M7 lát 78: NETWORKDAYS.INTL / WORKDAY.INTL (INBOX-MAC #17).
/// Ngày làm việc với cuối tuần tùy chọn (mã số 1–7, 11–17 hoặc chuỗi 7 ký
/// tự 0/1 bắt đầu từ Thứ hai). Giá trị kỳ vọng theo Excel (tài liệu
/// Microsoft Learn); đối chiếu LibreOffice 24.2.7.2 trong probe-lat78.
/// Mốc serial: DATE(2024,1,1)=45292 (Thứ hai); 2024-01-05=45296 (Thứ sáu),
/// 2024-01-06=45297 (Thứ bảy), 2024-01-07=45298 (Chủ nhật),
/// 2024-01-08=45299, 2024-01-15=45306, 2023-12-29=45289 (Thứ sáu).
final class FormulaWorkdayIntlTests: XCTestCase {
    func n(_ d: Double) -> CellValue { .number(d) }
    func err(_ e: String) -> CellValue { .error(e) }

    /// Engine 2 sheet: "Data" (lễ H1:H2 = 2024-01-01, 2024-01-02) + "Sheet1".
    func engine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.addSheet("Sheet1")
        e.setValue(.number(45292), sheet: "Data", at: "H1")
        e.setValue(.number(45293), sheet: "Data", at: "H2")
        return e
    }

    func calc(_ formula: String, _ sheet: String = "Sheet1", at: String = "Z99") -> CellValue {
        let e = engine()
        e.setFormula(formula, sheet: sheet, at: at)
        e.recalculate()
        return e.value(sheet: sheet, at: at)
    }

    /// Tuần 2024-01-01 (T2) … 2024-01-07 (CN), dùng chung cho cả hai hàm.

    // MARK: NETWORKDAYS.INTL — mặc định và mã số

    func testNetworkdaysIntlDefault() {
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7))"), n(5),
                       "mặc định T7+CN: T2–T6 = 5")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),1)"), n(5),
                       "mã 1 = T7+CN")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),\"0000011\")"), n(5),
                       "chuỗi T7+CN")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7))"),
                       calc("=NETWORKDAYS(DATE(2024,1,1),DATE(2024,1,7))"),
                       "mặc định phải bằng NETWORKDAYS")
    }

    func testNetworkdaysIntlWeekendCodes() {
        XCTAssertEqual(calc(String(format: "=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),%d)", 2)), n(5),
                       "mã 2 = CN+T2: T3–T7 = 5")
        XCTAssertEqual(calc(String(format: "=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),%d)", 3)), n(5),
                       "mã 3 = T2+T3")
        XCTAssertEqual(calc(String(format: "=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),%d)", 4)), n(5),
                       "mã 4 = T3+T4")
        XCTAssertEqual(calc(String(format: "=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),%d)", 5)), n(5),
                       "mã 5 = T4+T5")
        XCTAssertEqual(calc(String(format: "=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),%d)", 6)), n(5),
                       "mã 6 = T5+T6")
        XCTAssertEqual(calc(String(format: "=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),%d)", 7)), n(5),
                       "mã 7 = T6+T7: T2–T5 + CN = 5")
        XCTAssertEqual(calc(String(format: "=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),%d)", 11)), n(6),
                       "mã 11 = chỉ CN: T2–T7 = 6")
        XCTAssertEqual(calc(String(format: "=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),%d)", 12)), n(6),
                       "mã 12 = chỉ T2")
        XCTAssertEqual(calc(String(format: "=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),%d)", 17)), n(6),
                       "mã 17 = chỉ T7")
    }

    func testNetworkdaysIntlStringSpec() {
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),\"1000000\")"), n(6),
                       "chỉ nghỉ Thứ hai")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),\"0100000\")"), n(6),
                       "chỉ nghỉ Thứ ba")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),\"0000001\")"), n(6),
                       "chỉ nghỉ Chủ nhật")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),\"0000000\")"), n(7),
                       "không ngày nghỉ cuối tuần")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),\"1111111\")"), n(0),
                       "nghỉ cả tuần")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),\"0000010\")"), n(6),
                       "chỉ nghỉ Thứ bảy")
    }

    func testNetworkdaysIntlReversedAndHolidays() {
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,7),DATE(2024,1,1))"), n(-5),
                       "đảo đầu: đếm âm")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,5),1,DATE(2024,1,1))"), n(4),
                       "lễ rơi vào ngày làm việc thì trừ")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,5),1,Data!H1:H2)"), n(3),
                       "lễ theo vùng: trừ 2 ngày")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),1,DATE(2024,1,6))"), n(5),
                       "lễ rơi vào cuối tuần không trừ thêm")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,1))"), n(1),
                       "cùng ngày làm việc = 1")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,6),DATE(2024,1,6))"), n(0),
                       "cùng ngày Thứ bảy = 0")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,6),DATE(2024,1,6),11)"), n(1),
                       "Thứ bảy là ngày làm việc khi cuối tuần chỉ là CN")
    }

    func testNetworkdaysIntlLongRange() {
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,2,28))"), n(43),
                       "T1–T2/2024: 59 ngày − 16 cuối tuần")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2023,1,1),DATE(2024,1,1))"), n(261),
                       "cả năm 2023: 366 ngày − 105 cuối tuần")
    }

    func testNetworkdaysIntlErrors() {
        // M7 lát 90: mã số ngoài miền → #NUM! (Microsoft Learn; golden batch4
        // mã 20 → #NUM!); chuỗi đặc tả sai → #VALUE! như cũ.
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),0)"), err("#NUM!"),
                       "mã 0 không hợp lệ")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),8)"), err("#NUM!"),
                       "mã 8 không hợp lệ")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),10)"), err("#NUM!"),
                       "mã 10 không hợp lệ")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),18)"), err("#NUM!"),
                       "mã 18 không hợp lệ")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,3,1),DATE(2024,3,31),20)"), err("#NUM!"),
                       "mã 20 không hợp lệ (golden batch4)")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),\"000001\")"), err("#VALUE!"),
                       "chuỗi 6 ký tự")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),\"0000012\")"), err("#VALUE!"),
                       "chuỗi chứa ký tự khác 0/1")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),\"x\")"), err("#VALUE!"),
                       "chuỗi không phải đặc tả cuối tuần")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1))"), err("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),1,DATE(2024,1,1),1)"),
                       err("#VALUE!"), "thừa đối số")
        XCTAssertEqual(calc("=NETWORKDAYS.INTL(\"không phải ngày\",DATE(2024,1,7))"), err("#VALUE!"),
                       "start không phải ngày")
    }

    // MARK: WORKDAY.INTL

    func testWorkdayIntlBasic() {
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,1),1)"), n(45293), "T2 +1 = T3 01-02")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,5),1)"), n(45299), "T6 +1 = T2 01-08")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,6),1)"), n(45299), "T7 +1 = T2 01-08")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,6),0)"), n(45297), "days = 0: giữ nguyên T7")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,1),0)"), n(45292), "days = 0: giữ nguyên start")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,1),-1)"), n(45289), "lùi 1 = T6 2023-12-29")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,1),10)"), n(45306), "+10 = T2 01-15")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,1),10.9)"), n(45306), "days lẻ cắt phần thập phân")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,1),1)"),
                       calc("=WORKDAY(DATE(2024,1,1),1)"), "mặc định phải bằng WORKDAY")
    }

    func testWorkdayIntlWeekend() {
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,6),1,11)"), n(45299),
                       "cuối tuần chỉ CN: T7 +1 nhảy qua CN → T2 01-08")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,6),1,17)"), n(45298),
                       "cuối tuần chỉ T7: CN 01-07 là ngày làm việc")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,6),1,\"0000011\")"), n(45299),
                       "chuỗi T7+CN như mặc định")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,6),1,\"1000000\")"), n(45298),
                       "chỉ nghỉ T2: CN 01-07 là ngày làm việc")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,6),1,\"0000000\")"), n(45298),
                       "không ngày nghỉ: +1 = ngày hôm sau")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,6),1,7)"), n(45298),
                       "mã 7 = T6+T7: CN 01-07 là ngày làm việc")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,1),5,2)"), n(45297),
                       "cuối tuần CN+T2: +5 từ T2 01-01 → T7 01-06")
    }

    func testWorkdayIntlHolidays() {
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,1),1,1,DATE(2024,1,2))"), n(45294),
                       "bỏ qua lễ 2024-01-02")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,1),2,1,Data!H1:H2)"), n(45295),
                       "lễ theo vùng H1:H2 = 01-01, 01-02: 01-01 +2 = 01-04")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,5),1,1,DATE(2024,1,6))"), n(45299),
                       "lễ rơi vào T7 không đổi kết quả")
    }

    func testWorkdayIntlErrors() {
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,1),1,18)"), err("#NUM!"), "mã 18 (M7 lát 90)")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,1),1,0)"), err("#NUM!"), "mã 0 (M7 lát 90)")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,1),1,\"00000\")"), err("#VALUE!"),
                       "chuỗi 5 ký tự")
        XCTAssertEqual(calc("=WORKDAY.INTL(\"không phải ngày\",1)"), err("#VALUE!"), "start sai")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,1),\"x\")"), err("#VALUE!"), "days sai")
        XCTAssertEqual(calc("=WORKDAY.INTL(DATE(2024,1,1))"), err("#VALUE!"), "thiếu đối số")
    }
}
