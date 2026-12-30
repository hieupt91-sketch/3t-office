import XCTest
@testable import OOXMLSpreadsheet

/// M7 lát 83: LENB / LEFTB / RIGHTB / MIDB / FINDB / SEARCHB / REPLACEB /
/// PHONETIC — hàm văn bản byte đôi DBCS (INBOX-MAC #17).
///
/// Mô hình byte theo Excel (ngôn ngữ DBCS): ký tự rộng (CJK toàn chiều rộng,
/// Hangul, kana toàn chiều rộng, ký tự ngoài BMP) = 2 byte, còn lại = 1 byte
/// (kể cả katakana nửa chiều rộng và ký tự Latin). Vị trí byte rơi giữa một
/// ký tự rộng thì hàm cắt bỏ ký tự bị cắt dở; REPLACEB thay cả ký tự giao
/// với vùng byte. PHONETIC không có dữ liệu furigana trong engine nên trả
/// lại đúng chuỗi đầu vào (cùng hành vi LibreOffice khi không có furigana).
/// Giá trị kỳ vọng đối chiếu LibreOffice 24.2.7.2 trong probe lát 83.
final class FormulaDoubleByteTests: XCTestCase {
    func n(_ d: Double) -> CellValue { .number(d) }
    func err(_ e: String) -> CellValue { .error(e) }

    func calc(_ formula: String) -> CellValue {
        let e = FormulaEngine()
        e.addSheet("Sheet1")
        e.setFormula(formula, sheet: "Sheet1", at: "Z99")
        e.recalculate()
        return e.value(sheet: "Sheet1", at: "Z99")
    }

    func str(_ formula: String) -> String {
        if case .string(let s) = calc(formula) { return s }
        XCTFail("mong chuỗi, nhận \(calc(formula)) cho \(formula)")
        return ""
    }

    func num(_ formula: String) -> Double {
        if case .number(let d) = calc(formula) { return d }
        XCTFail("mong số, nhận \(calc(formula)) cho \(formula)")
        return .nan
    }

    // MARK: LENB

    func testLenB() {
        XCTAssertEqual(num(#"LENB("abc")"#), 3)
        XCTAssertEqual(num(#"LENB("あいう")"#), 6, "kana toàn chiều rộng = 2 byte mỗi ký tự")
        XCTAssertEqual(num(#"LENB("aあb")"#), 4)
        XCTAssertEqual(num(#"LENB("ＡＢ")"#), 4, "fullwidth Latin = 2 byte")
        XCTAssertEqual(num(#"LENB("ｱｲ")"#), 2, "katakana nửa chiều rộng = 1 byte")
        XCTAssertEqual(num(#"LENB("")"#), 0)
        XCTAssertEqual(num(#"LENB("😀")"#), 2, "ký tự ngoài BMP = 2 byte")
        XCTAssertEqual(num(#"LENB("é")"#), 1)
        XCTAssertEqual(num("LENB(TRUE)"), 4, "logic ép thành chuỗi \"TRUE\"")
        XCTAssertEqual(num("LENB(123)"), 3, "số ép thành chuỗi")
        XCTAssertEqual(calc("LENB()"), err("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc(#"LENB("a","b")"#), err("#VALUE!"), "thừa đối số")
    }

    // MARK: LEFTB / RIGHTB

    func testLeftB() {
        XCTAssertEqual(str(#"LEFTB("あいう",2)"#), "あ")
        XCTAssertEqual(str(#"LEFTB("あいう",3)"#), "あ", "3 byte cắt dở ký tự い → bỏ")
        XCTAssertEqual(str(#"LEFTB("あいう",4)"#), "あい")
        XCTAssertEqual(str(#"LEFTB("abc",2)"#), "ab")
        XCTAssertEqual(str(#"LEFTB("aあb",3)"#), "aあ")
        XCTAssertEqual(str(#"LEFTB("aあb",2)"#), "a", "2 byte cắt dở あ → chỉ còn a")
        XCTAssertEqual(str(#"LEFTB("abc",0)"#), "")
        XCTAssertEqual(str(#"LEFTB("abc",99)"#), "abc")
        XCTAssertEqual(str(#"LEFTB("abc")"#), "a", "mặc định 1 byte")
        XCTAssertEqual(calc(#"LEFTB("abc",-1)"#), err("#VALUE!"), "số byte âm")
    }

    func testRightB() {
        XCTAssertEqual(str(#"RIGHTB("あいう",2)"#), "う")
        XCTAssertEqual(str(#"RIGHTB("あいう",3)"#), "う", "3 byte cắt dở い → bỏ")
        XCTAssertEqual(str(#"RIGHTB("あいう",4)"#), "いう")
        XCTAssertEqual(str(#"RIGHTB("abc",2)"#), "bc")
        XCTAssertEqual(str(#"RIGHTB("aあb",3)"#), "あb")
        XCTAssertEqual(str(#"RIGHTB("aあb",2)"#), "b")
        XCTAssertEqual(str(#"RIGHTB("abc",0)"#), "")
        XCTAssertEqual(str(#"RIGHTB("abc",99)"#), "abc")
    }

    // MARK: MIDB

    func testMidB() {
        XCTAssertEqual(str(#"MIDB("あいう",1,2)"#), "あ")
        XCTAssertEqual(str(#"MIDB("あいう",3,2)"#), "い")
        XCTAssertEqual(str(#"MIDB("あいう",2,2)"#), "", "bắt đầu giữa あ, い không nằm gọn → rỗng")
        XCTAssertEqual(str(#"MIDB("abcdef",2,3)"#), "bcd")
        XCTAssertEqual(str(#"MIDB("aあb",2,2)"#), "あ")
        XCTAssertEqual(str(#"MIDB("abc",5,2)"#), "", "vị trí bắt đầu vượt chuỗi")
        XCTAssertEqual(str(#"MIDB("abc",2,0)"#), "")
        XCTAssertEqual(calc(#"MIDB("abc",0,1)"#), err("#VALUE!"), "vị trí bắt đầu < 1")
        XCTAssertEqual(calc(#"MIDB("abc",1,-1)"#), err("#VALUE!"), "số byte âm")
    }

    // MARK: FINDB

    func testFindB() {
        XCTAssertEqual(num(#"FINDB("い","あいう")"#), 3, "vị trí tính bằng byte")
        XCTAssertEqual(num(#"FINDB("う","あいう")"#), 5)
        XCTAssertEqual(num(#"FINDB("b","abc")"#), 2)
        XCTAssertEqual(num(#"FINDB("あ","aあb")"#), 2)
        XCTAssertEqual(num(#"FINDB("b","aあb")"#), 4)
        XCTAssertEqual(num(#"FINDB("","abc")"#), 1, "chuỗi tìm rỗng → vị trí bắt đầu")
        XCTAssertEqual(num(#"FINDB("い","あいう",3)"#), 3)
        XCTAssertEqual(calc(#"FINDB("x","abc")"#), err("#VALUE!"), "không tìm thấy")
        XCTAssertEqual(calc(#"FINDB("い","あいう",4)"#), err("#VALUE!"), "bắt đầu sau vị trí khớp")
        XCTAssertEqual(calc(#"FINDB("a","abc",0)"#), err("#VALUE!"), "vị trí bắt đầu < 1")
    }

    // MARK: SEARCHB

    func testSearchB() {
        XCTAssertEqual(num(#"SEARCHB("b","AあB")"#), 4, "không phân biệt hoa/thường, vị trí byte")
        XCTAssertEqual(num(#"SEARCHB("?","あいう")"#), 1, "? khớp một ký tự")
        XCTAssertEqual(num(#"SEARCHB("い*","あいう")"#), 3, "* khớp phần còn lại")
        XCTAssertEqual(num(#"SEARCHB("B","abc")"#), 2)
        XCTAssertEqual(calc(#"SEARCHB("x","abc")"#), err("#VALUE!"), "không tìm thấy")
    }

    // MARK: REPLACEB

    func testReplaceB() {
        XCTAssertEqual(str(#"REPLACEB("あいう",1,2,"X")"#), "Xいう")
        XCTAssertEqual(str(#"REPLACEB("あいう",3,2,"X")"#), "あXう")
        XCTAssertEqual(str(#"REPLACEB("abcdef",2,3,"X")"#), "aXef")
        XCTAssertEqual(str(#"REPLACEB("abc",2,0,"X")"#), "aXbc", "0 byte = chèn")
        XCTAssertEqual(str(#"REPLACEB("abc",5,1,"X")"#), "abcX", "vị trí vượt chuỗi = nối cuối")
        XCTAssertEqual(str(#"REPLACEB("aあb",2,2,"XY")"#), "aXYb")
        XCTAssertEqual(str(#"REPLACEB("あいう",2,2,"X")"#), "Xう", "vùng byte giao cả あ và い → thay cả hai")
        XCTAssertEqual(calc(#"REPLACEB("abc",0,1,"X")"#), err("#VALUE!"), "vị trí bắt đầu < 1")
        XCTAssertEqual(calc(#"REPLACEB("abc",1,-1,"X")"#), err("#VALUE!"), "số byte âm")
    }

    // MARK: PHONETIC

    func testPhonetic() {
        XCTAssertEqual(str(#"PHONETIC("あいう")"#), "あいう", "không có furigana → trả lại chuỗi")
        XCTAssertEqual(str(#"PHONETIC("abc")"#), "abc")
        XCTAssertEqual(str("PHONETIC(123)"), "123", "số ép thành chuỗi")
        XCTAssertEqual(calc("PHONETIC()"), err("#VALUE!"), "thiếu đối số")
    }

    // MARK: Lỗi đối số

    func testDoubleByteErrors() {
        XCTAssertEqual(calc(#"LEFTB("abc",-1)"#), err("#VALUE!"))
        XCTAssertEqual(calc(#"RIGHTB("abc",-1)"#), err("#VALUE!"))
        XCTAssertEqual(calc(#"MIDB("abc",1,2,3)"#), err("#VALUE!"), "thừa đối số")
        XCTAssertEqual(calc(#"FINDB("a")"#), err("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc(#"SEARCHB("a","abc",0)"#), err("#VALUE!"))
        XCTAssertEqual(calc(#"REPLACEB("abc",1,1)"#), err("#VALUE!"), "thiếu chuỗi mới")
    }
}
