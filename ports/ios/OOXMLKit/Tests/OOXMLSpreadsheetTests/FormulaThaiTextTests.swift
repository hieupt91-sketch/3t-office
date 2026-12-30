import XCTest
@testable import OOXMLSpreadsheet

/// M7 lát 86: THAIDIGIT / THAINUMSOUND / THAINUMSTRING / THAISTRINGLENGTH /
/// ISTHAIDIGIT / ROUNDBAHTDOWN / ROUNDBAHTUP — nhóm hàm Thái còn lại
/// (INBOX-MAC #17). Mỗi hàm đúng 1 đối số theo MS-XLSX §2.2.
///
/// - THAIDIGIT(text): chữ số Ả Rập 0–9 → chữ số Thái ๐–๙, ký tự khác giữ nguyên.
/// - THAINUMSOUND(number): = BAHTTEXT — số → chữ Thái + "บาท"/"สตางค์"
///   ("ถ้วน" khi hết lẻ); mô tả VBA của hai hàm giống hệt nhau.
/// - THAINUMSTRING(number): số → chữ Thái, KHÔNG kèm đơn vị tiền; phần thập
///   phân đọc từng chữ số sau "จุด"; âm thêm "ลบ".
/// - THAISTRINGLENGTH(text): số cụm chữ (extended grapheme cluster) — ký tự
///   gốc + dấu kết hợp đếm là 1, trong khi LEN đếm từng Unicode scalar.
/// - ISTHAIDIGIT(text): TRUE khi chuỗi không rỗng và mọi ký tự đều là chữ số
///   Thái ๐–๙; số/logic/trống → FALSE; lỗi trong đối số → FALSE (quy ước IS*).
/// - ROUNDBAHTDOWN/UP(number): làm tròn về đồng baht nguyên, tương đương
///   ROUNDDOWN/ROUNDUP với num_digits = 0 (DOWN về 0, UP xa 0).
///
/// Giá trị kỳ vọng tính tay; LibreOffice 24.2.7.2 không có 7 hàm này nên probe
/// ghi nhận oracle-unsupported (như lát 85). Ba giả định cần kiểm bằng Excel
/// thật (COM): THAINUMSTRING đọc phần thập phân "จุด" + từng chữ số;
/// THAISTRINGLENGTH đếm theo cụm chữ; ISTHAIDIGIT kiểm toàn bộ chuỗi.
/// Các chuỗi có dấu kết hợp viết bằng \u{...} để chắc đúng code point.
final class FormulaThaiTextTests: XCTestCase {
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

    func str(_ formula: String, _ cells: [String: CellValue] = [:]) -> String {
        if case .string(let s) = calc(formula, cells) { return s }
        XCTFail("mong chuỗi, nhận \(calc(formula, cells)) cho \(formula)")
        return ""
    }

    func bl(_ formula: String, _ cells: [String: CellValue] = [:]) -> Bool {
        if case .bool(let b) = calc(formula, cells) { return b }
        XCTFail("mong logic, nhận \(calc(formula, cells)) cho \(formula)")
        return false
    }

    // MARK: THAIDIGIT — chữ số Ả Rập → chữ số Thái

    func testThaiDigit() {
        XCTAssertEqual(str("THAIDIGIT(\"123\")"), "๑๒๓")
        XCTAssertEqual(str("THAIDIGIT(\"abc\")"), "abc")
        XCTAssertEqual(str("THAIDIGIT(\"a1b2\")"), "a๑b๒")
        XCTAssertEqual(str("THAIDIGIT(\"123,400.25 บาท\")"), "๑๒๓,๔๐๐.๒๕ บาท")
        XCTAssertEqual(str("THAIDIGIT(\"\")"), "")
        XCTAssertEqual(str("THAIDIGIT(\"0\")"), "๐")
        XCTAssertEqual(str("THAIDIGIT(\"9876543210\")"), "๙๘๗๖๕๔๓๒๑๐")
        XCTAssertEqual(str("THAIDIGIT(\"๑๒๓\")"), "๑๒๓", "chữ số Thái giữ nguyên")
        XCTAssertEqual(str("THAIDIGIT(123)"), "๑๒๓", "số ép thành chuỗi General")
        XCTAssertEqual(str("THAIDIGIT(12.5)"), "๑๒.๕")
        XCTAssertEqual(str("THAIDIGIT(TRUE)"), "TRUE", "không có chữ số")
        XCTAssertEqual(str("THAIDIGIT(\"2024\")"), "๒๐๒๔")
    }

    // MARK: THAINUMSOUND — = BAHTTEXT (kiểm lại các golden Excel 2016)

    func testThaiNumSound() {
        XCTAssertEqual(str("THAINUMSOUND(0)"), "ศูนย์บาทถ้วน")
        XCTAssertEqual(str("THAINUMSOUND(1)"), "หนึ่งบาทถ้วน")
        XCTAssertEqual(str("THAINUMSOUND(11)"), "สิบเอ็ดบาทถ้วน")
        XCTAssertEqual(str("THAINUMSOUND(21)"), "ยี่สิบเอ็ดบาทถ้วน")
        // M7 lát 296: 1 cuối số nhiều chữ số → "เอ็ด".
        XCTAssertEqual(str("THAINUMSOUND(101)"), "หนึ่งร้อยเอ็ดบาทถ้วน")
        XCTAssertEqual(str("THAINUMSOUND(1000000)"), "หนึ่งล้านบาทถ้วน")
        XCTAssertEqual(str("THAINUMSOUND(1234.56)"), "หนึ่งพันสองร้อยสามสิบสี่บาทห้าสิบหกสตางค์")
        XCTAssertEqual(str("THAINUMSOUND(0.25)"), "ยี่สิบห้าสตางค์")
        XCTAssertEqual(str("THAINUMSOUND(0.01)"), "หนึ่งสตางค์")
        XCTAssertEqual(str("THAINUMSOUND(-5)"), "ลบห้าบาทถ้วน")
        XCTAssertEqual(str("THAINUMSOUND(20)"), "ยี่สิบบาทถ้วน")
        XCTAssertEqual(str("THAINUMSOUND(1234)"), str("BAHTTEXT(1234)"), "THAINUMSOUND = BAHTTEXT")
        XCTAssertEqual(str("THAINUMSOUND(1234.56)"), str("BAHTTEXT(1234.56)"))
    }

    // MARK: THAINUMSTRING — chữ Thái không kèm đơn vị tiền

    func testThaiNumString() {
        XCTAssertEqual(str("THAINUMSTRING(0)"), "ศูนย์")
        XCTAssertEqual(str("THAINUMSTRING(1)"), "หนึ่ง")
        XCTAssertEqual(str("THAINUMSTRING(11)"), "สิบเอ็ด")
        XCTAssertEqual(str("THAINUMSTRING(21)"), "ยี่สิบเอ็ด")
        XCTAssertEqual(str("THAINUMSTRING(101)"), "หนึ่งร้อยเอ็ด")
        XCTAssertEqual(str("THAINUMSTRING(123)"), "หนึ่งร้อยยี่สิบสาม")
        XCTAssertEqual(str("THAINUMSTRING(1234)"), "หนึ่งพันสองร้อยสามสิบสี่")
        XCTAssertEqual(str("THAINUMSTRING(1000000)"), "หนึ่งล้าน")
        XCTAssertEqual(str("THAINUMSTRING(1000001)"), "หนึ่งล้านเอ็ด")
        XCTAssertEqual(str("THAINUMSTRING(20)"), "ยี่สิบ")
        XCTAssertEqual(str("THAINUMSTRING(123.45)"), "หนึ่งร้อยยี่สิบสามจุดสี่ห้า")
        XCTAssertEqual(str("THAINUMSTRING(0.25)"), "ศูนย์จุดสองห้า")
        XCTAssertEqual(str("THAINUMSTRING(0.05)"), "ศูนย์จุดศูนย์ห้า")
        XCTAssertEqual(str("THAINUMSTRING(1.5)"), "หนึ่งจุดห้า")
        XCTAssertEqual(str("THAINUMSTRING(10.10)"), "สิบจุดหนึ่ง", "10.10 ép General thành 10.1")
        XCTAssertEqual(str("THAINUMSTRING(-5)"), "ลบห้า")
        XCTAssertEqual(str("THAINUMSTRING(-123.45)"), "ลบหนึ่งร้อยยี่สิบสามจุดสี่ห้า")
        XCTAssertEqual(str("THAINUMSTRING(1234)"), "หนึ่งพันสองร้อยสามสิบสี่",
                       "khác BAHTTEXT ở chỗ không có hậu tố บาทถ้วน")
        XCTAssertEqual(str("THAINUMSTRING(1234) & \"บาทถ้วน\""), str("BAHTTEXT(1234)"))
    }

    // MARK: THAISTRINGLENGTH — đếm cụm chữ (grapheme), khác LEN ở dấu kết hợp

    func testThaiStringLength() {
        XCTAssertEqual(num("THAISTRINGLENGTH(\"abc\")"), 3)
        XCTAssertEqual(num("THAISTRINGLENGTH(\"\")"), 0)
        XCTAssertEqual(num("THAISTRINGLENGTH(\"๑๒๓\")"), 3)
        XCTAssertEqual(num("THAISTRINGLENGTH(\"123\")"), 3)
        XCTAssertEqual(num("THAISTRINGLENGTH(123)"), 3)
        XCTAssertEqual(num("THAISTRINGLENGTH(\"a b\")"), 3)
        // ก + ่ (U+0E01 U+0E48): 1 cụm, LEN = 2.
        XCTAssertEqual(num("THAISTRINGLENGTH(\"\u{0E01}\u{0E48}\")"), 1)
        XCTAssertEqual(num("LEN(\"\u{0E01}\u{0E48}\")"), 2)
        // เก่า = เ + (ก+่) + า: 3 cụm, LEN = 4.
        XCTAssertEqual(num("THAISTRINGLENGTH(\"\u{0E40}\u{0E01}\u{0E48}\u{0E32}\")"), 3)
        XCTAssertEqual(num("LEN(\"\u{0E40}\u{0E01}\u{0E48}\u{0E32}\")"), 4)
        // สวัสดี = ส + (ว+ั) + ส + (ด+ี): 4 cụm, LEN = 6.
        XCTAssertEqual(num("THAISTRINGLENGTH(\"\u{0E2A}\u{0E27}\u{0E31}\u{0E2A}\u{0E14}\u{0E35}\")"), 4)
        XCTAssertEqual(num("LEN(\"\u{0E2A}\u{0E27}\u{0E31}\u{0E2A}\u{0E14}\u{0E35}\")"), 6)
        // ำ (U+0E33, một code point) = 1.
        XCTAssertEqual(num("THAISTRINGLENGTH(\"\u{0E33}\")"), 1)
        // ก + ํ (U+0E4D) + า (U+0E32): 2 cụm theo UAX #29 — า (SARA AA) là
        // chữ cái độc lập (Lo), không phải dấu kết hợp, nên tách cụm sau ํ;
        // chỉ dạng tiền hợp nhất ำ (U+0E33) mới đếm là 1. LEN = 3.
        // MỞ: Excel có thể đếm dãy "sara am" tách này là 1 đơn vị hiển thị
        // (như Uniscribe) — cần kiểm bằng Excel thật (COM).
        XCTAssertEqual(num("THAISTRINGLENGTH(\"\u{0E01}\u{0E4D}\u{0E32}\")"), 2)
        XCTAssertEqual(num("LEN(\"\u{0E01}\u{0E4D}\u{0E32}\")"), 3)
        // e + dấu sắc kết hợp (U+0301): 1 cụm, LEN = 2.
        XCTAssertEqual(num("THAISTRINGLENGTH(\"e\u{0301}\")"), 1)
        XCTAssertEqual(num("LEN(\"e\u{0301}\")"), 2)
        // Chuỗi emoji nối ZWJ: 1 cụm, LEN = 5 scalar.
        XCTAssertEqual(num("THAISTRINGLENGTH(\"👨‍👩‍👧\")"), 1)
        XCTAssertEqual(num("LEN(\"👨‍👩‍👧\")"), 5)
    }

    // MARK: ISTHAIDIGIT — chuỗi toàn chữ số Thái?

    func testIsThaiDigit() {
        XCTAssertTrue(bl("ISTHAIDIGIT(\"๕\")"))
        XCTAssertTrue(bl("ISTHAIDIGIT(\"๑๒๓\")"))
        XCTAssertTrue(bl("ISTHAIDIGIT(\"๐\")"))
        XCTAssertTrue(bl("ISTHAIDIGIT(\"๙\")"))
        XCTAssertTrue(bl("ISTHAIDIGIT(\"๐๑๒๓๔๕๖๗๘๙\")"))
        XCTAssertFalse(bl("ISTHAIDIGIT(\"5\")"))
        XCTAssertFalse(bl("ISTHAIDIGIT(\"123\")"))
        XCTAssertFalse(bl("ISTHAIDIGIT(\"๑2\")"))
        XCTAssertFalse(bl("ISTHAIDIGIT(\"abc\")"))
        XCTAssertFalse(bl("ISTHAIDIGIT(\"\")"))
        XCTAssertFalse(bl("ISTHAIDIGIT(\"๕ \")"))
        XCTAssertFalse(bl("ISTHAIDIGIT(\" ๕\")"))
        XCTAssertFalse(bl("ISTHAIDIGIT(5)"))
        XCTAssertFalse(bl("ISTHAIDIGIT(TRUE)"))
        XCTAssertFalse(bl("ISTHAIDIGIT(1/0)"), "lỗi đối số KHÔNG lan truyền (quy ước IS*)")
        XCTAssertFalse(bl("ISTHAIDIGIT(A9)", ["A9": .empty]), "ô trống → FALSE")
    }

    // MARK: ROUNDBAHTDOWN — về 0, tới đồng baht nguyên

    func testRoundBahtDown() {
        XCTAssertEqual(num("ROUNDBAHTDOWN(123.99)"), 123)
        XCTAssertEqual(num("ROUNDBAHTDOWN(123.01)"), 123)
        XCTAssertEqual(num("ROUNDBAHTDOWN(123.5)"), 123)
        XCTAssertEqual(num("ROUNDBAHTDOWN(0.5)"), 0)
        XCTAssertEqual(num("ROUNDBAHTDOWN(0.99)"), 0)
        XCTAssertEqual(num("ROUNDBAHTDOWN(-123.99)"), -123)
        XCTAssertEqual(num("ROUNDBAHTDOWN(-0.5)"), 0)
        XCTAssertEqual(num("ROUNDBAHTDOWN(0)"), 0)
        XCTAssertEqual(num("ROUNDBAHTDOWN(100)"), 100)
        XCTAssertEqual(num("ROUNDBAHTDOWN(1e15)"), 1e15)
        XCTAssertEqual(num("ROUNDBAHTDOWN(123.99)"), num("ROUNDDOWN(123.99,0)"))
        XCTAssertEqual(num("ROUNDBAHTDOWN(-123.99)"), num("ROUNDDOWN(-123.99,0)"))
    }

    // MARK: ROUNDBAHTUP — xa 0, tới đồng baht nguyên

    func testRoundBahtUp() {
        XCTAssertEqual(num("ROUNDBAHTUP(123.01)"), 124)
        XCTAssertEqual(num("ROUNDBAHTUP(123.99)"), 124)
        XCTAssertEqual(num("ROUNDBAHTUP(123.0)"), 123)
        XCTAssertEqual(num("ROUNDBAHTUP(0.01)"), 1)
        XCTAssertEqual(num("ROUNDBAHTUP(0.5)"), 1)
        XCTAssertEqual(num("ROUNDBAHTUP(-123.01)"), -124)
        XCTAssertEqual(num("ROUNDBAHTUP(-123.99)"), -124)
        XCTAssertEqual(num("ROUNDBAHTUP(-0.01)"), -1)
        XCTAssertEqual(num("ROUNDBAHTUP(0)"), 0)
        XCTAssertEqual(num("ROUNDBAHTUP(123.01)"), num("ROUNDUP(123.01,0)"))
        XCTAssertEqual(num("ROUNDBAHTUP(-123.01)"), num("ROUNDUP(-123.01,0)"))
    }

    // MARK: Lỗi — thiếu/thừa đối số, đối số không phải số, lỗi lan truyền

    func testThaiErrors() {
        XCTAssertEqual(calc("=THAIDIGIT()"), err("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc("=THAIDIGIT(1,2)"), err("#VALUE!"), "thừa đối số")
        XCTAssertEqual(calc("=THAIDIGIT(1/0)"), err("#DIV/0!"), "lỗi đối số lan truyền")
        XCTAssertEqual(calc("=THAINUMSOUND()"), err("#VALUE!"))
        XCTAssertEqual(calc("=THAINUMSOUND(1,2)"), err("#VALUE!"))
        XCTAssertEqual(calc("=THAINUMSOUND(\"abc\")"), err("#VALUE!"), "không phải số")
        XCTAssertEqual(calc("=THAINUMSOUND(1e15)"), err("#NUM!"), "vượt giới hạn BAHTTEXT")
        XCTAssertEqual(calc("=THAINUMSTRING()"), err("#VALUE!"))
        XCTAssertEqual(calc("=THAINUMSTRING(1,2)"), err("#VALUE!"))
        XCTAssertEqual(calc("=THAINUMSTRING(\"abc\")"), err("#VALUE!"))
        XCTAssertEqual(calc("=THAINUMSTRING(1e15)"), err("#NUM!"))
        XCTAssertEqual(calc("=THAINUMSTRING(1/0)"), err("#DIV/0!"))
        XCTAssertEqual(calc("=THAISTRINGLENGTH()"), err("#VALUE!"))
        XCTAssertEqual(calc("=THAISTRINGLENGTH(1,2)"), err("#VALUE!"))
        XCTAssertEqual(calc("=THAISTRINGLENGTH(1/0)"), err("#DIV/0!"))
        XCTAssertEqual(calc("=ISTHAIDIGIT()"), err("#VALUE!"))
        XCTAssertEqual(calc("=ISTHAIDIGIT(1,2)"), err("#VALUE!"))
        XCTAssertEqual(calc("=ROUNDBAHTDOWN()"), err("#VALUE!"))
        XCTAssertEqual(calc("=ROUNDBAHTDOWN(1,2)"), err("#VALUE!"), "chỉ 1 đối số theo MS-XLSX")
        XCTAssertEqual(calc("=ROUNDBAHTDOWN(\"abc\")"), err("#VALUE!"))
        XCTAssertEqual(calc("=ROUNDBAHTDOWN(1/0)"), err("#DIV/0!"))
        XCTAssertEqual(calc("=ROUNDBAHTUP()"), err("#VALUE!"))
        XCTAssertEqual(calc("=ROUNDBAHTUP(1,2)"), err("#VALUE!"))
        XCTAssertEqual(calc("=ROUNDBAHTUP(\"abc\")"), err("#VALUE!"))
    }

    // MARK: Tham chiếu ô

    func testThaiFromCells() {
        let cells: [String: CellValue] = ["A1": .string("2024"), "A2": n(123.45),
                                          "A3": .string("๑๒๓"), "A4": n(123.99)]
        XCTAssertEqual(str("THAIDIGIT(A1)", cells), "๒๐๒๔")
        XCTAssertEqual(str("THAINUMSTRING(A2)", cells), "หนึ่งร้อยยี่สิบสามจุดสี่ห้า")
        XCTAssertEqual(str("THAINUMSOUND(A2)", cells), "หนึ่งร้อยยี่สิบสามบาทสี่สิบห้าสตางค์")
        XCTAssertTrue(bl("ISTHAIDIGIT(A3)", cells))
        XCTAssertEqual(num("THAISTRINGLENGTH(A3)", cells), 3)
        XCTAssertEqual(num("ROUNDBAHTDOWN(A4)", cells), 123)
        XCTAssertEqual(num("ROUNDBAHTUP(A4)", cells), 124)
    }
}
