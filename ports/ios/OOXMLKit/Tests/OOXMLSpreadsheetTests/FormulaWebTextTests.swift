import XCTest
@testable import OOXMLSpreadsheet

/// M7 lát 80: ENCODEURL / JIS / BAHTTEXT / FILTERXML (INBOX-MAC #17).
/// M7 lát 81: ASC — đối xứng JIS.
/// Giá trị kỳ vọng theo Excel 2016 + đối chiếu LibreOffice 24.2.7.2
/// trong probe-lat80 (cases-lat80.txt, lat80-probe.log).
/// Khác biệt LO đã biết, ghi trong run_oracle.py KNOWN_ORACLE_DIFFERENCES:
///  - ENCODEURL(""): engine "" (theo Excel), LO #VALUE!.
///  - ENCODEURL giữ nguyên "." "~" theo RFC 3986 (LO mã %2E %7E).
final class FormulaWebTextTests: XCTestCase {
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

    // MARK: ENCODEURL — mã phần trăm UTF-8 (RFC 3986)

    func testEncodeURL() {
        XCTAssertEqual(str("ENCODEURL(\"a+b=c&d\")"), "a%2Bb%3Dc%26d")
        XCTAssertEqual(str("ENCODEURL(\"https://example.com/a b?x=1&y=2\")"),
                       "https%3A%2F%2Fexample.com%2Fa%20b%3Fx%3D1%26y%3D2")
        XCTAssertEqual(str("ENCODEURL(\"Việt Nam\")"), "Vi%E1%BB%87t%20Nam")
        XCTAssertEqual(str("ENCODEURL(\"abc-_.~123\")"), "abc-_.~123", "ký tự không dành riêng giữ nguyên")
        XCTAssertEqual(str("ENCODEURL(\"a b\")"), "a%20b")
        XCTAssertEqual(str("ENCODEURL(\"100%\")"), "100%25")
        XCTAssertEqual(str("ENCODEURL(\"a/b?c=d&e=f\")"), "a%2Fb%3Fc%3Dd%26e%3Df")
        XCTAssertEqual(str("ENCODEURL(\"\")"), "", "chuỗi rỗng → rỗng (theo Excel; LO #VALUE!)")
        XCTAssertEqual(str("ENCODEURL(123)"), "123", "số ép thành chuỗi")
        XCTAssertEqual(calc("=ENCODEURL()"), err("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc("=ENCODEURL(\"a\",\"b\")"), err("#VALUE!"), "thừa đối số")
    }

    // MARK: JIS — nửa chiều rộng → toàn chiều rộng

    func testJIS() {
        XCTAssertEqual(str("JIS(\"abc123\")"), "ａｂｃ１２３")
        XCTAssertEqual(str("JIS(\"Hello, World!\")"), "Ｈｅｌｌｏ，\u{3000}Ｗｏｒｌｄ！", "khoảng trắng → U+3000")
        XCTAssertEqual(str("JIS(\"ABC xyz 09\")"), "ＡＢＣ\u{3000}ｘｙｚ\u{3000}０９", "khoảng trắng → U+3000")
        XCTAssertEqual(str("JIS(\"ｱｲｳｴｵ\")"), "アイウエオ")
        XCTAssertEqual(str("JIS(\"ｶﾞｷﾞｸﾞ\")"), "ガギグ", "dakuten ghép")
        XCTAssertEqual(str("JIS(\"ﾊﾟ\")"), "パ", "handakuten ghép")
        XCTAssertEqual(str("JIS(\"ｶﾞ\")"), "ガ")
        XCTAssertEqual(str("JIS(\"､｡\")"), "、。")
        XCTAssertEqual(str("JIS(\"1ﾞ\")"), "１゛", "dakuten không ghép được → U+309B")
        XCTAssertEqual(str("JIS(\"1ﾟ\")"), "１゜", "handakuten không ghép được → U+309C")
        // Lưu ý: JIS("ﾞ") đứng một mình hiện #NAME? do lỗi tokenizer có sẵn
        // (quét theo grapheme cluster: '"' + dấu kết hợp gộp thành một ký tự,
        // nên chuỗi mở đầu bằng dấu kết hợp không tokenize được — LEN("ﾞ")
        // cũng vậy; ngoài phạm vi lát này, ghi nhận để sửa riêng).
        XCTAssertEqual(str("JIS(\"ＡＢＣ\")"), "ＡＢＣ", "đã toàn chiều rộng thì giữ nguyên")
        XCTAssertEqual(str("JIS(\"123\")"), "１２３")
        XCTAssertEqual(str("JIS(\"\")"), "")
        XCTAssertEqual(calc("=JIS()"), err("#VALUE!"), "thiếu đối số")
    }

    // MARK: ASC — toàn chiều rộng → nửa chiều rộng (M7 lát 81, đối xứng JIS)

    func testASC() {
        XCTAssertEqual(str("ASC(\"ａｂｃ１２３\")"), "abc123")
        XCTAssertEqual(str("ASC(\"Ｈｅｌｌｏ，\u{3000}Ｗｏｒｌｄ！\")"), "Hello, World!", "U+3000 → khoảng trắng")
        XCTAssertEqual(str("ASC(\"ＡＢＣ\u{3000}ｘｙｚ\u{3000}０９\")"), "ABC xyz 09")
        XCTAssertEqual(str("ASC(\"アイウエオ\")"), "ｱｲｳｴｵ")
        XCTAssertEqual(str("ASC(\"ガギグ\")"), "ｶﾞｷﾞｸﾞ", "dakuten tách thành kana + ﾞ")
        XCTAssertEqual(str("ASC(\"パ\")"), "ﾊﾟ", "handakuten tách thành kana + ﾟ")
        XCTAssertEqual(str("ASC(\"ヴ\")"), "ｳﾞ")
        XCTAssertEqual(str("ASC(\"ヷヺ\")"), "ﾜﾞｦﾞ")
        XCTAssertEqual(str("ASC(\"、。\")"), "､｡")
        XCTAssertEqual(str("ASC(\"ヵヶ\")"), "ｶｹ", "JIS X 0201 không có nửa chiều rộng riêng cho ヵヶ")
        XCTAssertEqual(str("ASC(\"゛\")"), "ﾞ", "U+309B → ﾞ (đối xứng JIS)")
        XCTAssertEqual(str("ASC(\"゜\")"), "ﾟ")
        XCTAssertEqual(str("ASC(\"ABC xyz 09\")"), "ABC xyz 09", "đã nửa chiều rộng thì giữ nguyên")
        XCTAssertEqual(str("ASC(\"ＡＢＣ\")"), "ABC")
        XCTAssertEqual(str("ASC(\"\")"), "")
        XCTAssertEqual(str("ASC(123)"), "123", "số ép thành chuỗi")
        XCTAssertEqual(str("ASC(JIS(\"ｶﾞ\"))"), "ｶﾞ", "vòng JIS → ASC trả lại chuỗi gốc")
        XCTAssertEqual(str("ASC(\"ヰヱ\")"), "ヰヱ", "không có dạng nửa chiều rộng trong JIS X 0201")
        XCTAssertEqual(calc("=ASC()"), err("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc("=ASC(\"a\",\"b\")"), err("#VALUE!"), "thừa đối số")
    }

    // MARK: Chuỗi mở đầu bằng dấu kết hợp (M7 lát 82)

    /// Trước lát 82, LEN("ﾞ") trả #NAME? vì tokenizer quét theo grapheme
    /// cluster nên '"' + U+FF9E gộp thành một Character, không thấy dấu '"'.
    func testCombiningMarkStrings() {
        XCTAssertEqual(calc("LEN(\"\u{FF9E}\")"), n(1))
        XCTAssertEqual(calc("LEN(\"́\")"), n(1), "dấu kết hợp U+0301 đứng một mình")
        XCTAssertEqual(calc("LEN(\"́x\")"), n(2))
        XCTAssertEqual(calc("LEN(\"a\u{FF9E}\")"), n(2), "dấu kết hợp ở cuối chuỗi")
    }

    // MARK: BAHTTEXT — số → chữ Thái

    func testBahtText() {
        XCTAssertEqual(str("BAHTTEXT(0)"), "ศูนย์บาทถ้วน")
        XCTAssertEqual(str("BAHTTEXT(1)"), "หนึ่งบาทถ้วน")
        XCTAssertEqual(str("BAHTTEXT(11)"), "สิบเอ็ดบาทถ้วน")
        XCTAssertEqual(str("BAHTTEXT(21)"), "ยี่สิบเอ็ดบาทถ้วน")
        // M7 lát 296: 1 cuối số nhiều chữ số → "เอ็ด" (quy tắc tiếng Thái):
        // 101 = "หนึ่งร้อยเอ็ด", 1000001 = "หนึ่งล้านเอ็ด" (trước đây khóa sai "หนึ่ง").
        XCTAssertEqual(str("BAHTTEXT(101)"), "หนึ่งร้อยเอ็ดบาทถ้วน")
        XCTAssertEqual(str("BAHTTEXT(1000000)"), "หนึ่งล้านบาทถ้วน")
        XCTAssertEqual(str("BAHTTEXT(1234.56)"), "หนึ่งพันสองร้อยสามสิบสี่บาทห้าสิบหกสตางค์")
        XCTAssertEqual(str("BAHTTEXT(1234567.89)"),
                       "หนึ่งล้านสองแสนสามหมื่นสี่พันห้าร้อยหกสิบเจ็ดบาทแปดสิบเก้าสตางค์")
        XCTAssertEqual(str("BAHTTEXT(1234.567)"), "หนึ่งพันสองร้อยสามสิบสี่บาทห้าสิบเจ็ดสตางค์", "làm tròn 2 lẻ")
        XCTAssertEqual(str("BAHTTEXT(0.25)"), "ยี่สิบห้าสตางค์", "không có phầnบาท")
        XCTAssertEqual(str("BAHTTEXT(0.01)"), "หนึ่งสตางค์")
        XCTAssertEqual(str("BAHTTEXT(-5)"), "ลบห้าบาทถ้วน")
        XCTAssertEqual(str("BAHTTEXT(1000000000000)"), "หนึ่งล้านล้านบาทถ้วน")
        XCTAssertEqual(str("BAHTTEXT(10.10)"), "สิบบาทสิบสตางค์")
        XCTAssertEqual(str("BAHTTEXT(20)"), "ยี่สิบบาทถ้วน")
        XCTAssertEqual(str("BAHTTEXT(1000001)"), "หนึ่งล้านเอ็ดบาทถ้วน")
        XCTAssertEqual(calc("=BAHTTEXT(\"abc\")"), err("#VALUE!"), "không phải số")
        XCTAssertEqual(calc("=BAHTTEXT()"), err("#VALUE!"), "thiếu đối số")
    }

    // MARK: FILTERXML — XPath con trên XML tối thiểu

    func testFilterXML() {
        XCTAssertEqual(str("FILTERXML(\"<a><b>hello</b></a>\", \"//b\")"), "hello")
        XCTAssertEqual(str("FILTERXML(\"<a><b>1</b><b>2</b></a>\", \"//b\")"), "1", "nhiều khớp → nút đầu")
        XCTAssertEqual(str("FILTERXML(\"<a><b>1</b><b>2</b></a>\", \"//b[2]\")"), "2")
        XCTAssertEqual(str("FILTERXML(\"<a><b>1</b><b>2</b></a>\", \"//b[last()]\")"), "2")
        XCTAssertEqual(str("FILTERXML(\"<a><b>hello</b></a>\", \"/a/b\")"), "hello")
        XCTAssertEqual(str("FILTERXML(\"<a><b>hello</b></a>\", \"//b/text()\")"), "hello")
        XCTAssertEqual(str("FILTERXML(\"<a><b>x<i>y</i>z</b></a>\", \"//b\")"), "xyz", "văn bản con cháu nối lại")
        XCTAssertEqual(str("FILTERXML(\"<a><b><![CDATA[x<y]]></b></a>\", \"//b\")"), "x<y")
        XCTAssertEqual(str("FILTERXML(\"<a><b>a&amp;b</b></a>\", \"//b\")"), "a&b", "thực thể")
        XCTAssertEqual(str("FILTERXML(\"<a><b>hello</b></a>\", \"//*\")"), "hello", "wildcard")
        XCTAssertEqual(str("FILTERXML(\"<?xml version='1.0'?><a><b>hi</b></a>\", \"//b\")"), "hi", "khai báo XML")
        XCTAssertEqual(str("FILTERXML(\"<a><b id='x'>hello</b></a>\", \"//b\")"), "hello")
        XCTAssertEqual(str("FILTERXML(\"<a/>\", \"//a\")"), "", "phần tử rỗng")
        XCTAssertEqual(calc("=FILTERXML(\"<a><b>hello</b></a>\", \"//c\")"), err("#N/A"), "không khớp")
        XCTAssertEqual(calc("=FILTERXML(\"<a><b>hello</a>\", \"//b\")"), err("#VALUE!"), "XML hỏng")
        XCTAssertEqual(calc("=FILTERXML(\"<a><b>hello</b></a>\", \"///\")"), err("#VALUE!"), "XPath hỏng")
        XCTAssertEqual(str("FILTERXML(\"<a><b id='x'>hello</b></a>\", \"//b/@id\")"), "x", "giá trị thuộc tính")
        XCTAssertEqual(str("FILTERXML(\"<a><b id='x'>hello</b></a>\", \"//@id\")"), "x")
        XCTAssertEqual(str("FILTERXML(\"<a><b id='x'>hello</b><b id='y'>bye</b></a>\", \"//b[@id='y']\")"), "bye", "vị từ thuộc tính")
        XCTAssertEqual(str("FILTERXML(\"<a><b id='x'>hello</b></a>\", \"//b[@id='x']/text()\")"), "hello")
        XCTAssertEqual(calc("=FILTERXML(\"<a><b id='x'>hello</b></a>\", \"//b/@missing\")"), err("#N/A"), "thuộc tính không có")
        XCTAssertEqual(calc("=FILTERXML(\"<a><b id='x'>hello</b></a>\", \"//b[@id='z']\")"), err("#N/A"), "vị từ không khớp")
        XCTAssertEqual(calc("=FILTERXML(\"b\", \"//b\")"), err("#VALUE!"), "không phải XML")
        XCTAssertEqual(calc("=FILTERXML(\"<a><b>hello</b></a>\")"), err("#VALUE!"), "thiếu xpath")
    }
}
