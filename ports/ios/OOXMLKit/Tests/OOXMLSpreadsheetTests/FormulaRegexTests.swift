import XCTest
@testable import OOXMLSpreadsheet

/// M7 lát 88: REGEXTEST / REGEXEXTRACT / REGEXREPLACE — ba hàm regex của
/// Excel Microsoft 365 (INBOX-MAC #17).
///
/// Ngữ nghĩa theo tài liệu Microsoft (support.microsoft.com, đối chiếu qua
/// các bài tổng hợp 2026):
/// - REGEXTEST(văn_bản, mẫu, [phân_biệt_hoa_thường=0]): TRUE/FALSE, khớp một
///   phần (muốn khớp toàn chuỗi thì neo ^…$); cờ 0 = phân biệt (mặc định),
///   1 = không phân biệt.
/// - REGEXEXTRACT(văn_bản, mẫu, [chế_độ_trả=0], [phân_biệt_hoa_thường=0]):
///   0 = lần khớp đầu; 1 = mọi lần khớp (tràn xuống theo hàng); 2 = các
///   nhóm bắt của lần khớp đầu (tràn xuống; nhóm không tham gia → "");
///   không khớp → #N/A.
/// - REGEXREPLACE(văn_bản, mẫu, thay_thế, [lần=0], [phân_biệt_hoa_thường=0]):
///   lần 0 = thay mọi lần; lần dương thay đúng lần đó; lần âm đếm từ cuối;
///   lần vượt số lần khớp / không khớp → giữ nguyên văn bản. Mẫu thay thế
///   dùng $1…$n, $0 = cả lần khớp, $$ = "$" nguyên dạng, ${tên} = nhóm có
///   tên; dấu \ không có nghĩa đặc biệt ("\1" giữ nguyên "\1").
/// - Mẫu sai, cờ/chế độ/lần không hợp lệ, sai số đối số → #VALUE!; lỗi
///   trong đối số lan truyền.
///
/// Động cơ regex là NSRegularExpression (ICU, Foundation) theo vị PCRE2:
/// lớp ký tự, lượng từ, nhóm (kể cả (?<tên>…), (?P<tên>… được dịch sang
/// (?<tên>…)), neo, xen kẽ, nhìn trước/sau. Cờ nội tuyến (?i)… Excel không
/// hỗ trợ → #VALUE!; \K không có trong ICU → #VALUE!; mẫu rỗng ICU trên
/// Linux từ chối → #VALUE! (Excel PCRE2 chấp nhận mẫu rỗng).
/// Khác biệt đã biết với Excel, cần kiểm bằng Excel thật (COM, #11):
/// dấu `.` của ICU khớp 1 đơn vị UTF-16 nên không khớp ký tự ngoài BMP
/// (REGEXTEST("a😀b","^a.$") engine FALSE, Excel PCRE2 TRUE); mẫu không có
/// nhóm bắt mà gọi chế độ 2 thì engine trả cả lần khớp (chưa rõ Excel trả
/// gì); lần vượt số lần khớp engine giữ nguyên văn bản (chưa rõ Excel).
/// LibreOffice 24.2.7.2 chưa có ba hàm này nên probe ghi oracle-unsupported;
/// giá trị kỳ vọng tính tay + đối chiếu độc lập bằng Python `re`.
final class FormulaRegexTests: XCTestCase {
    private func engine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        return e
    }

    private func calc(_ e: FormulaEngine, _ formula: String, at: String = "Z99") -> CellValue {
        e.setFormula(formula, sheet: "Data", at: at)
        e.recalculate()
        return e.value(sheet: "Data", at: at)
    }

    /// Đặt công thức mảng (CSE) lên vùng rồi đọc toàn bộ giá trị theo thứ tự hàng.
    private func cse(_ e: FormulaEngine, _ formula: String, _ range: String) -> [CellValue] {
        let r = CellRange(range)!
        e.setArrayFormula(formula, sheet: "Data", range: r)
        e.recalculate()
        var out: [CellValue] = []
        for row in r.start.row...r.end.row {
            for col in r.start.column...r.end.column {
                out.append(e.value(sheet: "Data", at: CellReference(column: col, row: row).a1))
            }
        }
        return out
    }

    private func bl(_ formula: String) -> Bool {
        if case .bool(let b) = calc(engine(), formula) { return b }
        XCTFail("mong logic, nhận \(calc(engine(), formula)) cho \(formula)")
        return false
    }

    private func str(_ formula: String) -> String {
        if case .string(let s) = calc(engine(), formula) { return s }
        XCTFail("mong chuỗi, nhận \(calc(engine(), formula)) cho \(formula)")
        return ""
    }

    // MARK: REGEXTEST

    func testRegexTestBasic() {
        XCTAssertTrue(bl("=REGEXTEST(\"abc123\", \"[0-9]+\")"), "có số")
        XCTAssertFalse(bl("=REGEXTEST(\"abc\", \"[0-9]+\")"), "không có số")
        XCTAssertTrue(bl("=REGEXTEST(\"AB-1234\", \"^[A-Z]{2}-[0-9]{4}$\")"), "neo toàn chuỗi")
        XCTAssertFalse(bl("=REGEXTEST(\"ab-1234\", \"^[A-Z]{2}-[0-9]{4}$\")"), "thường thì sai hoa")
        XCTAssertTrue(bl("=REGEXTEST(\"ab-1234\", \"^[A-Z]{2}-[0-9]{4}$\", 1)"), "cờ 1 bỏ phân biệt hoa/thường")
        XCTAssertTrue(bl("=REGEXTEST(\"2024-01-15\", \"^\\d{4}-\\d{2}-\\d{2}$\")"), "ngày ISO")
        XCTAssertFalse(bl("=REGEXTEST(\"2024-1-5\", \"^\\d{4}-\\d{2}-\\d{2}$\")"), "ngày thiếu số 0")
    }

    func testRegexTestPartialVsAnchored() {
        XCTAssertTrue(bl("=REGEXTEST(\"hello world\", \"world\")"), "khớp một phần")
        XCTAssertFalse(bl("=REGEXTEST(\"hello world\", \"^world$\")"), "neo thì không khớp")
        XCTAssertTrue(bl("=REGEXTEST(\"a.c\", \"a\\.c\")"), "chấm thoát khớp chấm thật")
        XCTAssertTrue(bl("=REGEXTEST(\"abc\", \"a.c\")"), "chấm khớp ký tự bất kỳ")
    }

    func testRegexTestCoercionAndCase() {
        XCTAssertTrue(bl("=REGEXTEST(12345, \"^\\d+$\")"), "số ép thành chuỗi")
        XCTAssertFalse(bl("=REGEXTEST(\"Hello\", \"hello\")"), "mặc định phân biệt hoa/thường")
        XCTAssertTrue(bl("=REGEXTEST(\"Hello\", \"hello\", 1)"), "cờ 1 không phân biệt")
        XCTAssertTrue(bl("=REGEXTEST(\"café\", \"^caf.$\")"), "é là 1 đơn vị UTF-16")
        // ICU: "." khớp 1 đơn vị UTF-16, emoji là 2 đơn vị → FALSE; Excel
        // PCRE2 (theo điểm mã) sẽ TRUE — giả định cần kiểm bằng Excel thật (#11).
        XCTAssertFalse(bl("=REGEXTEST(\"a😀b\", \"^a.$\")"), "ICU: . không khớp emoji")
    }

    func testRegexTestErrors() {
        XCTAssertEqual(calc(engine(), "=REGEXTEST(\"abc\", \"(\")"), .error("#VALUE!"), "mẫu sai")
        XCTAssertEqual(calc(engine(), "=REGEXTEST(\"abc\", \"[0-9]+\", 2)"), .error("#VALUE!"), "cờ chỉ nhận 0/1")
        XCTAssertEqual(calc(engine(), "=REGEXTEST(\"abc\")"), .error("#VALUE!"), "thiếu mẫu")
        XCTAssertEqual(calc(engine(), "=REGEXTEST(\"abc\", \"[0-9]+\", 1, 2)"), .error("#VALUE!"), "thừa đối số")
        XCTAssertEqual(calc(engine(), "=REGEXTEST(\"abc\", \"(?i)ABC\")"), .error("#VALUE!"), "cờ nội tuyến không hỗ trợ")
        XCTAssertEqual(calc(engine(), "=REGEXTEST(\"ab\", \"a\\Kb\")"), .error("#VALUE!"), "\\K không có trong ICU")
        XCTAssertEqual(calc(engine(), "=REGEXTEST(1/0, \"x\")"), .error("#DIV/0!"), "lỗi lan truyền")
        XCTAssertEqual(calc(engine(), "=REGEXTEST(\"abc\", 1/0)"), .error("#DIV/0!"), "lỗi trong mẫu lan truyền")
    }

    // MARK: REGEXEXTRACT

    func testRegexExtractFirstMatch() {
        XCTAssertEqual(str("=REGEXEXTRACT(\"order 12345 shipped\", \"[0-9]+\")"), "12345")
        XCTAssertEqual(str("=REGEXEXTRACT(\"abc123def456\", \"[0-9]+\")"), "123", "chế độ 0 chỉ lấy lần đầu")
        XCTAssertEqual(str("=REGEXEXTRACT(12345, \"\\d+\")"), "12345", "số ép thành chuỗi")
        XCTAssertEqual(calc(engine(), "=REGEXEXTRACT(\"abc\", \"[0-9]+\")"), .error("#N/A"), "không khớp")
    }

    func testRegexExtractAllMatches() {
        XCTAssertEqual(cse(engine(), "=REGEXEXTRACT(\"a@b.com and c@d.org\", \"[\\w.]+@[\\w.]+\", 1)", "D1:D2"),
                       [.string("a@b.com"), .string("c@d.org")], "mọi lần khớp tràn xuống")
        XCTAssertEqual(cse(engine(), "=REGEXEXTRACT(\"a1b2c3\", \"[0-9]\", 1)", "D1:D3"),
                       [.string("1"), .string("2"), .string("3")])
        XCTAssertEqual(cse(engine(), "=REGEXEXTRACT(\"abc123\", \"[0-9]+\", 1)", "D1:D1"),
                       [.string("123")], "một lần khớp vẫn là mảng 1 ô")
    }

    func testRegexExtractGroups() {
        XCTAssertEqual(cse(engine(), "=REGEXEXTRACT(\"2024-01-15\", \"(\\d{4})-(\\d{2})-(\\d{2})\", 2)", "D1:D3"),
                       [.string("2024"), .string("01"), .string("15")], "nhóm của lần khớp đầu")
        XCTAssertEqual(cse(engine(), "=REGEXEXTRACT(\"John Smith\", \"(\\w+) (\\w+)\", 2)", "D1:D2"),
                       [.string("John"), .string("Smith")])
        XCTAssertEqual(cse(engine(), "=REGEXEXTRACT(\"price: $12.50\", \"\\$([0-9]+\\.[0-9]{2})\", 2)", "D1:D1"),
                       [.string("12.50")])
        XCTAssertEqual(cse(engine(), "=REGEXEXTRACT(\"ab\", \"(a)|(z)\", 2)", "D1:D2"),
                       [.string("a"), .string("")], "nhóm không tham gia → chuỗi rỗng")
        XCTAssertEqual(cse(engine(), "=REGEXEXTRACT(\"a1b2\", \"([a-z])([0-9])\", 2)", "D1:D2"),
                       [.string("a"), .string("1")], "chỉ nhóm của lần khớp ĐẦU")
        // Mẫu không có nhóm bắt, chế độ 2: engine trả cả lần khớp (1 phần tử).
        // Hành vi Excel chưa rõ — giả định cần kiểm bằng Excel thật (#11).
        XCTAssertEqual(cse(engine(), "=REGEXEXTRACT(\"abc123\", \"[0-9]+\", 2)", "D1:D1"),
                       [.string("123")])
    }

    func testRegexExtractCaseAndErrors() {
        XCTAssertEqual(str("=REGEXEXTRACT(\"ABC\", \"[a-z]+\", 0, 1)"), "ABC", "cờ 1 không phân biệt")
        XCTAssertEqual(calc(engine(), "=REGEXEXTRACT(\"ABC\", \"[a-z]+\")"), .error("#N/A"), "phân biệt hoa/thường thì không khớp")
        XCTAssertEqual(calc(engine(), "=REGEXEXTRACT(\"abc\", \"[0-9]+\", 3)"), .error("#VALUE!"), "chế độ trả chỉ 0/1/2")
        XCTAssertEqual(calc(engine(), "=REGEXEXTRACT(\"abc\", \"[0-9]+\", 0, 2)"), .error("#VALUE!"), "cờ chỉ nhận 0/1")
        XCTAssertEqual(calc(engine(), "=REGEXEXTRACT(\"abc\", \"(\")"), .error("#VALUE!"), "mẫu sai")
        XCTAssertEqual(calc(engine(), "=REGEXEXTRACT(\"abc\")"), .error("#VALUE!"), "thiếu mẫu")
        XCTAssertEqual(calc(engine(), "=REGEXEXTRACT(\"abc\", \"[a-z]+\", 1, 1, 2)"), .error("#VALUE!"), "thừa đối số")
        XCTAssertEqual(calc(engine(), "=REGEXEXTRACT(1/0, \"x\")"), .error("#DIV/0!"), "lỗi lan truyền")
    }

    // MARK: REGEXREPLACE

    func testRegexReplaceBasic() {
        XCTAssertEqual(str("=REGEXREPLACE(\"hello world\", \"o\", \"0\")"), "hell0 w0rld")
        XCTAssertEqual(str("=REGEXREPLACE(\"a1b2c3\", \"[0-9]\", \"#\")"), "a#b#c#")
        XCTAssertEqual(str("=REGEXREPLACE(\"a-b_c\", \"[^a-z]\", \"\")"), "abc", "xóa ký tự không phải chữ")
        XCTAssertEqual(str("=REGEXREPLACE(\"one two three\", \"\\s+\", \"-\")"), "one-two-three")
        XCTAssertEqual(str("=REGEXREPLACE(\"abc\", \"x\", \"y\")"), "abc", "không khớp → giữ nguyên")
    }

    func testRegexReplaceGroups() {
        XCTAssertEqual(str("=REGEXREPLACE(\"James Henry\", \"^(\\w+) (\\w+)$\", \"$2, $1\")"), "Henry, James")
        XCTAssertEqual(str("=REGEXREPLACE(\"Lopez, Maria\", \"^(.+), (.+)$\", \"$2 $1\")"), "Maria Lopez")
        XCTAssertEqual(str("=REGEXREPLACE(\"cost $5\", \"\\$([0-9]+)\", \"$$$1\")"), "cost $5", "$$ thành $ rồi $1 thành 5")
        XCTAssertEqual(str("=REGEXREPLACE(\"John Smith\", \"(?<first>\\w+) (?<last>\\w+)\", \"${last}, ${first}\")"),
                       "Smith, John", "nhóm có tên ${…}")
        XCTAssertEqual(str("=REGEXREPLACE(\"ab\", \"(a)(b)\", \"$10\")"), "a0", "$10 với 2 nhóm = nhóm 1 + \"0\"")
        XCTAssertEqual(str("=REGEXREPLACE(\"aa\", \"a\", \"\\1\")"), "\\1\\1", "dấu \\ không có nghĩa đặc biệt")
        XCTAssertEqual(str("=REGEXREPLACE(\"aa\", \"(a)\", \"<$0>\")"), "<a><a>", "$0 = cả lần khớp")
        XCTAssertEqual(str("=REGEXREPLACE(\"2024-01\", \"(?P<y>\\d{4})-(?P<m>\\d{2})\", \"${m}/${y}\")"),
                       "01/2024", "mẫu (?P<tên>…) được dịch sang (?<tên>…) cho ICU")
    }

    func testRegexReplaceOccurrence() {
        XCTAssertEqual(str("=REGEXREPLACE(\"aaa\", \"a\", \"b\", 2)"), "aba", "lần thứ 2")
        XCTAssertEqual(str("=REGEXREPLACE(\"aaa\", \"a\", \"b\", -1)"), "aab", "lần cuối")
        XCTAssertEqual(str("=REGEXREPLACE(\"aaa\", \"a\", \"b\", -2)"), "aba", "lần áp cuối")
        XCTAssertEqual(str("=REGEXREPLACE(\"aaa\", \"a\", \"b\", 0)"), "bbb", "lần 0 = thay mọi lần")
        XCTAssertEqual(str("=REGEXREPLACE(\"aaa\", \"a\", \"b\")"), "bbb", "mặc định thay mọi lần")
        XCTAssertEqual(str("=REGEXREPLACE(\"a1b2\", \"[0-9]\", \"#\", 2)"), "a1b#", "lần 2 của [0-9]")
        // Lần vượt số lần khớp: engine giữ nguyên văn bản (giả định cần kiểm bằng Excel thật).
        XCTAssertEqual(str("=REGEXREPLACE(\"aaa\", \"a\", \"b\", 5)"), "aaa")
        XCTAssertEqual(str("=REGEXREPLACE(\"aaa\", \"a\", \"b\", -5)"), "aaa")
        XCTAssertEqual(str("=REGEXREPLACE(\"abc\", \"x\", \"y\", 2)"), "abc", "không khớp thì lần nào cũng giữ nguyên")
    }

    func testRegexReplaceCaseAndErrors() {
        XCTAssertEqual(str("=REGEXREPLACE(\"ABC\", \"a\", \"x\", 0, 1)"), "xBC", "cờ 1 không phân biệt")
        XCTAssertEqual(str("=REGEXREPLACE(\"ABC\", \"a\", \"x\")"), "ABC", "phân biệt hoa/thường thì không khớp")
        XCTAssertEqual(calc(engine(), "=REGEXREPLACE(\"abc\", \"(\", \"x\")"), .error("#VALUE!"), "mẫu sai")
        XCTAssertEqual(calc(engine(), "=REGEXREPLACE(\"abc\", \"b\", \"x\", 1, 2)"), .error("#VALUE!"), "cờ chỉ nhận 0/1")
        XCTAssertEqual(calc(engine(), "=REGEXREPLACE(\"abc\", \"b\")"), .error("#VALUE!"), "thiếu mẫu thay thế")
        XCTAssertEqual(calc(engine(), "=REGEXREPLACE(\"abc\", \"b\", \"x\", 1, 1, 2)"), .error("#VALUE!"), "thừa đối số")
        XCTAssertEqual(calc(engine(), "=REGEXREPLACE(1/0, \"x\", \"y\")"), .error("#DIV/0!"), "lỗi lan truyền")
        XCTAssertEqual(calc(engine(), "=REGEXREPLACE(\"abc\", \"b\", 1/0)"), .error("#DIV/0!"), "lỗi trong mẫu thay thế lan truyền")
    }
}
