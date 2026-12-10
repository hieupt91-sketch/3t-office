import XCTest
@testable import OOXMLSpreadsheet

final class FormulaFunctionsSlice2Tests: XCTestCase {
    func n(_ d: Double) -> CellValue { .number(d) }
    func s(_ x: String) -> CellValue { .string(x) }
    func err(_ e: String) -> CellValue { .error(e) }

    /// Tính một công thức tại Sheet1!Z99; `fixedNow` cố định đồng hồ (UTC).
    func calc(_ formula: String, _ cells: [String: CellValue] = [:], now: Date? = nil) -> CellValue {
        let e = FormulaEngine()
        e.addSheet("Sheet1")
        e.timeZone = TimeZone(secondsFromGMT: 0)!
        if let now = now { e.clock = { now } }
        for (k, v) in cells { e.setValue(v, sheet: "Sheet1", at: k) }
        e.setFormula(formula, sheet: "Sheet1", at: "Z99")
        e.recalculate()
        return e.value(sheet: "Sheet1", at: "Z99")
    }

    /// So sánh kết quả số với sai số cho phép (cho YEARFRAC và các giá trị thập phân lặp).
    func numNear(_ formula: String, _ expected: Double, accuracy: Double = 1e-12, _ message: String = "") {
        let v = calc(formula)
        if case .number(let d) = v {
            XCTAssertEqual(d, expected, accuracy: accuracy, message)
        } else {
            XCTFail("\(formula) phải là số, nhận \(v)")
        }
    }

    /// Bảng dữ liệu dùng chung cho tra cứu/điều kiện.
    var data: [String: CellValue] {
        [
            "A1": n(10), "A2": n(20), "A3": n(30), "A4": n(40),
            "B1": s("x"), "B2": s("y"), "B3": s("z"), "B4": s("w"),
            "C1": n(1.5), "C2": n(2.5), "C3": n(3.5), "C4": n(4.5),
            "D1": s("Apple"), "D2": s("Banana"), "D3": s("Cherry"),
            "F1": n(1), "G1": n(2), "H1": n(3), "F2": s("p"), "G2": s("q"), "H2": s("r"),
            "J1": n(30), "J2": n(20), "J3": n(10),
            "M1": n(5), "M2": n(10), "M3": n(15), "M4": s("apple"), "M5": s("Apricot"), "M6": n(20),
            "N1": n(1), "N2": n(2), "N3": n(3), "N4": n(4), "N5": n(5), "N6": n(6),
            "P1": n(1), "P2": err("#N/A"), "P3": n(3),
            "Q1": n(1), "R1": s(">12"),
        ]
    }

    // MARK: Tra cứu

    func testVlookupHlookup() {
        XCTAssertEqual(calc("VLOOKUP(20,A1:C4,2,FALSE)", data), s("y"))
        XCTAssertEqual(calc("VLOOKUP(25,A1:C4,3)", data), n(2.5), "xấp xỉ: lớn nhất ≤ khóa")
        XCTAssertEqual(calc("VLOOKUP(50,A1:C4,2)", data), s("w"))
        XCTAssertEqual(calc("VLOOKUP(40,A1:C4,3,TRUE)", data), n(4.5))
        XCTAssertEqual(calc("VLOOKUP(\"ban*\",D1:D3,1,FALSE)", data), s("Banana"), "ký tự đại diện")
        XCTAssertEqual(calc("VLOOKUP(\"CHERRY\",D1:D3,1,FALSE)", data), s("Cherry"), "không phân biệt hoa thường")
        XCTAssertEqual(calc("HLOOKUP(2,F1:H2,2,FALSE)", data), s("q"))
        XCTAssertEqual(calc("HLOOKUP(2.5,F1:H2,2)", data), s("q"))
        XCTAssertEqual(calc("VLOOKUP(20,A1:C4,2,FALSE)&\"!\"", data), s("y!"))
        XCTAssertEqual(calc("VLOOKUP(10,A1:E4,5,FALSE)", data), n(0), "ô kết quả rỗng → 0")
    }

    func testVlookupHlookupErrors() {
        XCTAssertEqual(calc("VLOOKUP(25,A1:C4,3,FALSE)", data), err("#N/A"))
        XCTAssertEqual(calc("VLOOKUP(5,A1:C4,2)", data), err("#N/A"), "nhỏ hơn mọi giá trị")
        XCTAssertEqual(calc("VLOOKUP(\"q\",A1:C4,2,FALSE)", data), err("#N/A"), "khác kiểu")
        XCTAssertEqual(calc("VLOOKUP(20,A1:C4,4,FALSE)", data), err("#REF!"))
        XCTAssertEqual(calc("VLOOKUP(20,A1:C4,0,FALSE)", data), err("#VALUE!"))
        XCTAssertEqual(calc("VLOOKUP(20,A1:C4)", data), err("#VALUE!"))
        XCTAssertEqual(calc("VLOOKUP(#DIV/0!,A1:C4,2)", data), err("#DIV/0!"))
        XCTAssertEqual(calc("VLOOKUP(20,A1:C4,2,\"abc\")", data), err("#VALUE!"))
        XCTAssertEqual(calc("HLOOKUP(2,F1:H2,3,FALSE)", data), err("#REF!"))
        XCTAssertEqual(calc("HLOOKUP(9,F1:H2,2,FALSE)", data), err("#N/A"))
        XCTAssertEqual(calc("VLOOKUP(20,Hoang!A1:C4,2)", data), err("#REF!"), "sheet không tồn tại")
        XCTAssertEqual(calc("1+VLOOKUP(25,A1:C4,3,FALSE)", data), err("#N/A"), "lỗi lan qua toán tử")
    }

    func testMatch() {
        XCTAssertEqual(calc("MATCH(30,A1:A4,0)", data), n(3))
        XCTAssertEqual(calc("MATCH(35,A1:A4,1)", data), n(3))
        XCTAssertEqual(calc("MATCH(35,A1:A4)", data), n(3))
        XCTAssertEqual(calc("MATCH(40,A1:A4,1)", data), n(4))
        XCTAssertEqual(calc("MATCH(25,J1:J3,-1)", data), n(1), "giảm dần: nhỏ nhất ≥ khóa")
        XCTAssertEqual(calc("MATCH(2,F1:H1,0)", data), n(2), "vector ngang")
        XCTAssertEqual(calc("MATCH(\"b*\",D1:D3,0)", data), n(2))
        XCTAssertEqual(calc("MATCH(\"cherry\",D1:D3,0)", data), n(3))
        XCTAssertEqual(calc("MATCH(5,A1:A4,1)", data), err("#N/A"))
        XCTAssertEqual(calc("MATCH(35,A1:A4,0)", data), err("#N/A"))
        XCTAssertEqual(calc("MATCH(10,A1:C4,0)", data), err("#N/A"), "vùng 2 chiều")
        XCTAssertEqual(calc("MATCH(\"x\",A1:A4,0)", data), err("#N/A"), "khác kiểu")
        XCTAssertEqual(calc("MATCH(10)", data), err("#VALUE!"))
        XCTAssertEqual(calc("MATCH(#REF!,A1:A4,0)", data), err("#REF!"))
    }

    func testIndexAndChoose() {
        XCTAssertEqual(calc("INDEX(A1:C4,2,3)", data), n(2.5))
        XCTAssertEqual(calc("INDEX(A1:A4,3)", data), n(30))
        XCTAssertEqual(calc("INDEX(F1:H1,2)", data), n(2))
        XCTAssertEqual(calc("SUM(INDEX(A1:C4,0,1))", data), n(100), "cả cột")
        XCTAssertEqual(calc("SUM(INDEX(A1:C4,2,0))", data), n(22.5), "cả hàng (chữ bị bỏ qua)")
        XCTAssertEqual(calc("INDEX(A1:C4,MATCH(30,A1:A4,0),2)", data), s("z"))
        XCTAssertEqual(calc("INDEX(A1:C4,5,1)", data), err("#REF!"))
        XCTAssertEqual(calc("INDEX(A1:C4,1,4)", data), err("#REF!"))
        XCTAssertEqual(calc("INDEX(A1:C4,-1,1)", data), err("#VALUE!"))
        XCTAssertEqual(calc("INDEX(A1:C4,0,1)", data), err("#VALUE!"), "vùng nhiều ô ở ngữ cảnh đơn")
        XCTAssertEqual(calc("INDEX(A1:C4,2)", data), err("#VALUE!"), "mảng 2 chiều, 1 chỉ số → cả hàng")
        XCTAssertEqual(calc("INDEX(A1:A4)", data), err("#VALUE!"))
        XCTAssertEqual(calc("INDEX(#N/A,1,1)", data), err("#N/A"))
        XCTAssertEqual(calc("CHOOSE(2,\"a\",\"b\",\"c\")"), s("b"))
        XCTAssertEqual(calc("CHOOSE(2.9,\"a\",\"b\",\"c\")"), s("b"), "cắt phần thập phân")
        XCTAssertEqual(calc("CHOOSE(2,A1,A2)", data), n(20))
        XCTAssertEqual(calc("SUM(CHOOSE(1,A1:A4,B1:B2))", data), n(100), "trả tham chiếu")
        XCTAssertEqual(calc("CHOOSE(4,\"a\",\"b\",\"c\")"), err("#VALUE!"))
        XCTAssertEqual(calc("CHOOSE(0,\"a\")"), err("#VALUE!"))
        XCTAssertEqual(calc("CHOOSE(\"x\",1,2)"), err("#VALUE!"))
        XCTAssertEqual(calc("CHOOSE(#N/A,1,2)"), err("#N/A"))
        XCTAssertEqual(calc("CHOOSE(2,1,#DIV/0!)"), err("#DIV/0!"))
        XCTAssertEqual(calc("CHOOSE(1)"), err("#VALUE!"))
    }

    // MARK: Văn bản

    func testTextBasics() {
        XCTAssertEqual(calc("LEFT(\"Việt Nam\",4)"), s("Việt"))
        XCTAssertEqual(calc("LEFT(\"abc\")"), s("a"))
        XCTAssertEqual(calc("LEFT(\"abc\",10)"), s("abc"))
        XCTAssertEqual(calc("LEFT(\"abc\",0)"), s(""))
        XCTAssertEqual(calc("RIGHT(\"Việt Nam\",3)"), s("Nam"))
        XCTAssertEqual(calc("RIGHT(12345,2)"), s("45"))
        XCTAssertEqual(calc("MID(\"hello\",2,3)"), s("ell"))
        XCTAssertEqual(calc("MID(\"hello\",4,99)"), s("lo"))
        XCTAssertEqual(calc("MID(\"hello\",10,2)"), s(""))
        XCTAssertEqual(calc("LEN(\"Việt Nam\")"), n(8))
        XCTAssertEqual(calc("LEN(\"\")"), n(0))
        XCTAssertEqual(calc("LEN(12.5)"), n(4))
        XCTAssertEqual(calc("UPPER(\"aBc đ\")"), s("ABC Đ"))
        XCTAssertEqual(calc("LOWER(\"ABC Đ\")"), s("abc đ"))
        XCTAssertEqual(calc("TRIM(\"  a   b  \")"), s("a b"))
        XCTAssertEqual(calc("UPPER(A1)", data), s("10"))
    }

    func testTextVietnameseLocale() {
        // 45658 = 01/01/2025 (thứ tư).
        XCTAssertEqual(calc("TEXT(45658,\"[$-vi-VN]dd/mm/yyyy\")"), s("01/01/2025"), "ngày kiểu Việt")
        XCTAssertEqual(calc("TEXT(45658,\"[$-vi-VN]dddd\")"), s("thứ tư"), "tên thứ tiếng Việt")
        XCTAssertEqual(calc("TEXT(45658,\"[$-vi-VN]dd mmmm yyyy\")"), s("01 tháng 1 2025"), "tháng tiếng Việt")
        XCTAssertEqual(calc("TEXT(45658,\"[$-042A]dd/mm/yyyy\")"), s("01/01/2025"), "thẻ LCID 042A = vi")
        XCTAssertEqual(calc("TEXT(1234567.891,\"[$-vi-VN]#,##0.00\")"), s("1.234.567,89"), "nghìn chấm, thập phân phẩy")
        XCTAssertEqual(calc("TEXT(0.5,\"[$-vi-VN]0.0%\")"), s("50,0%"), "phần trăm kiểu Việt")
        XCTAssertEqual(calc("TEXT(1234.5,\"[$₫-vi-VN]#,##0\")"), s("₫1.235"), "ký hiệu tiền tệ trong thẻ locale")
        XCTAssertEqual(calc("TEXT(45658,\"mmmm\")"), s("January"), "không thẻ locale: giữ mặc định tiếng Anh")
        XCTAssertEqual(calc("TEXT(1234567.891,\"#,##0.00\")"), s("1,234,567.89"), "không thẻ locale: giữ ngăn cách Mỹ")
    }

    func testTextErrors() {
        XCTAssertEqual(calc("LEFT(\"abc\",-1)"), err("#VALUE!"))
        XCTAssertEqual(calc("RIGHT(\"abc\",-1)"), err("#VALUE!"))
        XCTAssertEqual(calc("MID(\"abc\",0,1)"), err("#VALUE!"))
        XCTAssertEqual(calc("MID(\"abc\",1,-1)"), err("#VALUE!"))
        XCTAssertEqual(calc("MID(\"abc\",1)"), err("#VALUE!"))
        XCTAssertEqual(calc("LEFT(\"abc\",\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("LEN(#N/A)"), err("#N/A"))
        XCTAssertEqual(calc("LEFT(1/0,2)"), err("#DIV/0!"))
        XCTAssertEqual(calc("UPPER(#REF!)"), err("#REF!"))
        XCTAssertEqual(calc("TRIM(A1:A2)", data), err("#VALUE!"))
        XCTAssertEqual(calc("LEN()"), err("#VALUE!"))
    }

    func testFindSearchSubstituteReplace() {
        XCTAssertEqual(calc("FIND(\"b\",\"abcb\")"), n(2))
        XCTAssertEqual(calc("FIND(\"b\",\"abcb\",3)"), n(4))
        XCTAssertEqual(calc("FIND(\"\",\"abc\")"), n(1))
        XCTAssertEqual(calc("SEARCH(\"B\",\"abc\")"), n(2))
        XCTAssertEqual(calc("SEARCH(\"a*c\",\"xxabbc\")"), n(3))
        XCTAssertEqual(calc("SEARCH(\"?b\",\"xab\")"), n(2))
        XCTAssertEqual(calc("SEARCH(\"~*\",\"a*b\")"), n(2))
        XCTAssertEqual(calc("FIND(\"*\",\"a*b\")"), n(2), "FIND không dùng ký tự đại diện")
        XCTAssertEqual(calc("FIND(\"B\",\"abc\")"), err("#VALUE!"), "phân biệt hoa thường")
        XCTAssertEqual(calc("FIND(\"z\",\"abc\")"), err("#VALUE!"))
        XCTAssertEqual(calc("FIND(\"a\",\"abc\",0)"), err("#VALUE!"))
        XCTAssertEqual(calc("FIND(\"a\",\"abc\",9)"), err("#VALUE!"))
        XCTAssertEqual(calc("SEARCH(\"z\",\"abc\")"), err("#VALUE!"))
        XCTAssertEqual(calc("FIND(\"a\",#N/A)"), err("#N/A"))
        XCTAssertEqual(calc("SUBSTITUTE(\"a-b-c\",\"-\",\"+\")"), s("a+b+c"))
        XCTAssertEqual(calc("SUBSTITUTE(\"a-b-c\",\"-\",\"+\",2)"), s("a-b+c"))
        XCTAssertEqual(calc("SUBSTITUTE(\"a-b-c\",\"-\",\"+\",3)"), s("a-b-c"))
        XCTAssertEqual(calc("SUBSTITUTE(\"abc\",\"\",\"x\")"), s("abc"))
        XCTAssertEqual(calc("SUBSTITUTE(\"Abc\",\"a\",\"x\")"), s("Abc"), "phân biệt hoa thường")
        XCTAssertEqual(calc("SUBSTITUTE(\"a-b\",\"-\",\"+\",0)"), err("#VALUE!"))
        XCTAssertEqual(calc("SUBSTITUTE(#N/A,\"-\",\"+\")"), err("#N/A"))
        XCTAssertEqual(calc("REPLACE(\"abcdef\",2,3,\"XY\")"), s("aXYef"))
        XCTAssertEqual(calc("REPLACE(\"abc\",9,2,\"Z\")"), s("abcZ"))
        XCTAssertEqual(calc("REPLACE(\"abc\",1,0,\">\")"), s(">abc"))
        XCTAssertEqual(calc("REPLACE(\"abc\",0,1,\"Z\")"), err("#VALUE!"))
        XCTAssertEqual(calc("REPLACE(\"abc\",1,-1,\"Z\")"), err("#VALUE!"))
        XCTAssertEqual(calc("REPLACE(\"abc\",1,1)"), err("#VALUE!"))
    }

    func testTextFormatting() {
        XCTAssertEqual(calc("TEXT(1234.5,\"#,##0.00\")"), s("1,234.50"))
        XCTAssertEqual(calc("TEXT(1234567,\"#,##0\")"), s("1,234,567"))
        XCTAssertEqual(calc("TEXT(3.14159,\"0.00\")"), s("3.14"))
        XCTAssertEqual(calc("TEXT(2.675,\"0.00\")"), s("2.68"))
        XCTAssertEqual(calc("TEXT(5,\"000\")"), s("005"))
        XCTAssertEqual(calc("TEXT(0.256,\"0.0%\")"), s("25.6%"))
        XCTAssertEqual(calc("TEXT(0.5,\"0%\")"), s("50%"))
        XCTAssertEqual(calc("TEXT(0.5,\"#.00\")"), s(".50"))
        XCTAssertEqual(calc("TEXT(7,\"0.0#\")"), s("7.0"))
        XCTAssertEqual(calc("TEXT(2.5,\"0.0#\")"), s("2.5"))
        XCTAssertEqual(calc("TEXT(2.567,\"0.0#\")"), s("2.57"))
        XCTAssertEqual(calc("TEXT(-5,\"0\")"), s("-5"))
        XCTAssertEqual(calc("TEXT(1500,\"0 \"\"VND\"\"\")"), s("1500 VND"))
        XCTAssertEqual(calc("TEXT(-1234.5,\"#,##0.00;(#,##0.00)\")"), s("(1,234.50)"))
        XCTAssertEqual(calc("TEXT(0,\"0;-0;\"\"zero\"\"\")"), s("zero"))
        XCTAssertEqual(calc("TEXT(12,\"General\")"), s("12"))
        XCTAssertEqual(calc("TEXT(\"abc\",\"0\")"), s("abc"), "chuỗi không phải số giữ nguyên")
        XCTAssertEqual(calc("TEXT(\"12\",\"0.0\")"), s("12.0"), "chuỗi số được ép")
        XCTAssertEqual(calc("TEXT(45306,\"dd/mm/yyyy\")"), s("15/01/2024"))
        XCTAssertEqual(calc("TEXT(45306,\"yyyy-mm-dd\")"), s("2024-01-15"))
        XCTAssertEqual(calc("TEXT(45306,\"mmm d, yyyy\")"), s("Jan 15, 2024"))
        XCTAssertEqual(calc("TEXT(45306,\"mmmm\")"), s("January"))
        XCTAssertEqual(calc("TEXT(45306,\"dddd\")"), s("Monday"))
        XCTAssertEqual(calc("TEXT(45306,\"ddd\")"), s("Mon"))
        XCTAssertEqual(calc("TEXT(45306.75,\"hh:mm\")"), s("18:00"))
        XCTAssertEqual(calc("TEXT(45306.75,\"h:mm AM/PM\")"), s("6:00 PM"))
        XCTAssertEqual(calc("TEXT(45306.5,\"dd/mm/yyyy hh:mm:ss\")"), s("15/01/2024 12:00:00"))
        XCTAssertEqual(calc("TEXT(60,\"dd/mm/yyyy\")"), s("29/02/1900"), "bug năm nhuận 1900")
        XCTAssertEqual(calc("TEXT(1,\"1E+0\")"), err("#VALUE!"), "ký hiệu khoa học chưa hỗ trợ")
        XCTAssertEqual(calc("TEXT(-1,\"dd/mm/yyyy\")"), err("#VALUE!"))
        XCTAssertEqual(calc("TEXT(#N/A,\"0\")"), err("#N/A"))
        XCTAssertEqual(calc("TEXT(1)"), err("#VALUE!"))
    }

    func testValueConcatTextjoin() {
        XCTAssertEqual(calc("VALUE(\"1,234.5\")"), n(1234.5))
        XCTAssertEqual(calc("VALUE(\"12%\")"), n(0.12))
        XCTAssertEqual(calc("VALUE(\" 42 \")"), n(42))
        XCTAssertEqual(calc("VALUE(\"-3.5\")"), n(-3.5))
        XCTAssertEqual(calc("VALUE(\"2024-01-15\")"), n(45306))
        XCTAssertEqual(calc("VALUE(\"12:00\")"), n(0.5))
        XCTAssertEqual(calc("VALUE(7)"), n(7))
        XCTAssertEqual(calc("VALUE(\"abc\")"), err("#VALUE!"))
        XCTAssertEqual(calc("VALUE(\"\")"), err("#VALUE!"))
        XCTAssertEqual(calc("VALUE(\"1,23\")"), err("#VALUE!"))
        XCTAssertEqual(calc("VALUE(\"0x10\")"), err("#VALUE!"))
        XCTAssertEqual(calc("VALUE(\"inf\")"), err("#VALUE!"))
        XCTAssertEqual(calc("VALUE(TRUE)"), err("#VALUE!"))
        XCTAssertEqual(calc("VALUE(#N/A)"), err("#N/A"))
        XCTAssertEqual(calc("CONCAT(\"a\",A1:A2,TRUE)", data), s("a1020TRUE"))
        XCTAssertEqual(calc("CONCAT(B1:B4)", data), s("xyzw"))
        XCTAssertEqual(calc("CONCAT(\"a\",Q1:Q3)", data), s("a1"), "ô rỗng = chuỗi rỗng")
        XCTAssertEqual(calc("CONCAT()"), err("#VALUE!"))
        XCTAssertEqual(calc("CONCAT(\"a\",P1:P3)", data), err("#N/A"))
        XCTAssertEqual(calc("TEXTJOIN(\",\",TRUE,Q1:Q3,\"z\")", data), s("1,z"))
        XCTAssertEqual(calc("TEXTJOIN(\"-\",FALSE,Q1:Q3)", data), s("1--"))
        XCTAssertEqual(calc("TEXTJOIN(\"-\",TRUE,B1:B3)", data), s("x-y-z"))
        XCTAssertEqual(calc("TEXTJOIN(\"-\",TRUE,\"a\",\"\",\"b\")"), s("a-b"))
        XCTAssertEqual(calc("TEXTJOIN(\",\",TRUE,P1:P3)", data), err("#N/A"))
        XCTAssertEqual(calc("TEXTJOIN(\",\",\"x\",1)"), err("#VALUE!"))
        XCTAssertEqual(calc("TEXTJOIN(\",\",TRUE)"), err("#VALUE!"))
    }

    // MARK: M7 lát 44 — CLEAN/PROPER/REPT/T/CODE/CHAR/UNICODE/UNICHAR/NUMBERVALUE

    func testTextCleanProperReptT() {
        XCTAssertEqual(calc("CLEAN(\"a\u{0001}b\u{0007}c\")"), s("abc"))
        XCTAssertEqual(calc("CLEAN(\"a\u{007F}b\")"), s("a\u{007F}b"), "127 không phải ký tự điều khiển 0–31")
        XCTAssertEqual(calc("CLEAN(123)"), s("123"))
        XCTAssertEqual(calc("CLEAN(\"\")"), s(""))
        XCTAssertEqual(calc("CLEAN(\"a\",\"b\")"), err("#VALUE!"))
        XCTAssertEqual(calc("PROPER(\"hello world\")"), s("Hello World"))
        XCTAssertEqual(calc("PROPER(\"don't stop\")"), s("Don'T Stop"), "Excel: dấu ' là ranh giới từ")
        XCTAssertEqual(calc("PROPER(\"HELLO-WORLD\")"), s("Hello-World"))
        XCTAssertEqual(calc("PROPER(\"abc123def\")"), s("Abc123Def"))
        XCTAssertEqual(calc("PROPER(123)"), s("123"))
        XCTAssertEqual(calc("REPT(\"ab\",3)"), s("ababab"))
        XCTAssertEqual(calc("REPT(\"x\",0)"), s(""))
        XCTAssertEqual(calc("REPT(\"\",5)"), s(""))
        XCTAssertEqual(calc("REPT(\"ab\",2.9)"), s("abab"), "cắt về nguyên")
        XCTAssertEqual(calc("REPT(\"a\",-1)"), err("#VALUE!"))
        XCTAssertEqual(calc("REPT(\"ab\",20000)"), err("#VALUE!"), "kết quả 40.000 > 32.767 ký tự")
        XCTAssertEqual(calc("REPT(\"a\",32767)"), s(String(repeating: "a", count: 32767)))
        XCTAssertEqual(calc("REPT(\"a\",32768)"), err("#VALUE!"))
        XCTAssertEqual(calc("T(\"abc\")"), s("abc"))
        XCTAssertEqual(calc("T(123)"), s(""))
        XCTAssertEqual(calc("T(TRUE)"), s(""))
        XCTAssertEqual(calc("T(\"\")"), s(""))
        XCTAssertEqual(calc("T(1/0)"), err("#DIV/0!"), "lỗi lan truyền")
    }

    func testCodeCharUnicodeUnichar() {
        XCTAssertEqual(calc("CODE(\"A\")"), n(65))
        XCTAssertEqual(calc("CODE(\"abc\")"), n(97), "chỉ ký tự đầu")
        XCTAssertEqual(calc("CODE(\"\")"), err("#VALUE!"))
        XCTAssertEqual(calc("CODE(\"€\")"), n(128), "Windows-1252")
        XCTAssertEqual(calc("CODE(\"ñ\")"), n(241))
        XCTAssertEqual(calc("CODE(65)"), n(54), "ép thành \"65\" rồi lấy '6'")
        XCTAssertEqual(calc("CHAR(65)"), s("A"))
        XCTAssertEqual(calc("CHAR(97)"), s("a"))
        XCTAssertEqual(calc("CHAR(10)"), s("\n"))
        XCTAssertEqual(calc("CHAR(128)"), s("€"))
        XCTAssertEqual(calc("CHAR(65.9)"), s("A"), "cắt về nguyên")
        XCTAssertEqual(calc("CHAR(0)"), err("#VALUE!"))
        XCTAssertEqual(calc("CHAR(256)"), err("#VALUE!"))
        XCTAssertEqual(calc("UNICODE(\"A\")"), n(65))
        XCTAssertEqual(calc("UNICODE(\"€\")"), n(8364))
        XCTAssertEqual(calc("UNICODE(\"😀\")"), n(128512))
        XCTAssertEqual(calc("UNICODE(\"\")"), err("#VALUE!"))
        XCTAssertEqual(calc("UNICHAR(65)"), s("A"))
        XCTAssertEqual(calc("UNICHAR(8364)"), s("€"))
        XCTAssertEqual(calc("UNICHAR(128512)"), s("😀"))
        XCTAssertEqual(calc("UNICHAR(65.9)"), s("A"))
        XCTAssertEqual(calc("UNICHAR(0)"), err("#VALUE!"))
        XCTAssertEqual(calc("UNICHAR(55296)"), err("#VALUE!"), "surrogate cao D800")
        XCTAssertEqual(calc("UNICHAR(1114112)"), err("#VALUE!"), "vượt 10FFFF")
    }

    func testNumberValue() {
        XCTAssertEqual(calc("NUMBERVALUE(\"1234.5\")"), n(1234.5))
        XCTAssertEqual(calc("NUMBERVALUE(\"1,234.5\")"), n(1234.5))
        XCTAssertEqual(calc("NUMBERVALUE(\"1.234,5\",\",\",\".\")"), n(1234.5))
        XCTAssertEqual(calc("NUMBERVALUE(\"12%\")"), n(0.12))
        XCTAssertEqual(calc("NUMBERVALUE(\"\")"), n(0))
        XCTAssertEqual(calc("NUMBERVALUE(\" 42 \")"), n(42))
        XCTAssertEqual(calc("NUMBERVALUE(\"-1,234.5\")"), n(-1234.5))
        XCTAssertEqual(calc("NUMBERVALUE(123)"), n(123))
        XCTAssertEqual(calc("NUMBERVALUE(\"abc\")"), err("#VALUE!"))
        XCTAssertEqual(calc("NUMBERVALUE(\"1,234.5\",\",\",\",\")"), err("#VALUE!"), "hai dấu trùng nhau")
        XCTAssertEqual(calc("NUMBERVALUE(\"1,234.5\",\"..\",\",\")"), err("#VALUE!"), "dấu phải 1 ký tự")
        XCTAssertEqual(calc("NUMBERVALUE(\"1.234.5\")"), err("#VALUE!"))
    }

    // MARK: Ngày giờ

    func testDateSerialsAnd1900Bug() {
        XCTAssertEqual(calc("DATE(1900,1,1)"), n(1))
        XCTAssertEqual(calc("DATE(1900,2,28)"), n(59))
        XCTAssertEqual(calc("DATE(1900,2,29)"), n(60), "29/02/1900 không có thật nhưng Excel chấp nhận")
        XCTAssertEqual(calc("DATE(1900,3,1)"), n(61))
        XCTAssertEqual(calc("DATE(1970,1,1)"), n(25569))
        XCTAssertEqual(calc("DATE(2000,1,1)"), n(36526))
        XCTAssertEqual(calc("DATE(2024,1,15)"), n(45306))
        XCTAssertEqual(calc("DATE(2024,14,1)"), n(45689), "tháng tràn sang năm sau")
        XCTAssertEqual(calc("DATE(2024,1,0)"), n(45291))
        XCTAssertEqual(calc("DATE(2024,3,0)"), n(45351), "29/02/2024")
        XCTAssertEqual(calc("DATE(2024,0,1)"), n(45261), "tháng 0 = tháng 12 năm trước")
        XCTAssertEqual(calc("DATE(99,1,1)"), n(36161), "năm 0–1899 cộng 1900")
        XCTAssertEqual(calc("DATE(1900,1,0)"), n(0))
        XCTAssertEqual(calc("DATE(1900,3,0)"), n(60))
        XCTAssertEqual(calc("DATE(2024,1,1)+30"), n(45322))
        XCTAssertEqual(calc("DATE(10000,1,1)"), err("#NUM!"))
        XCTAssertEqual(calc("DATE(-1,1,1)"), err("#NUM!"))
        XCTAssertEqual(calc("DATE(\"x\",1,1)"), err("#VALUE!"))
        XCTAssertEqual(calc("DATE(2024,1)"), err("#VALUE!"))
        XCTAssertEqual(calc("DATE(2024,#N/A,1)"), err("#N/A"))
    }

    func testYearMonthDay() {
        XCTAssertEqual(calc("YEAR(45306)"), n(2024))
        XCTAssertEqual(calc("MONTH(45306)"), n(1))
        XCTAssertEqual(calc("DAY(45306)"), n(15))
        XCTAssertEqual(calc("YEAR(45306.99)"), n(2024), "bỏ phần giờ")
        XCTAssertEqual(calc("YEAR(60)"), n(1900))
        XCTAssertEqual(calc("MONTH(60)"), n(2))
        XCTAssertEqual(calc("DAY(60)"), n(29))
        XCTAssertEqual(calc("DAY(59)"), n(28))
        XCTAssertEqual(calc("DAY(61)"), n(1))
        XCTAssertEqual(calc("MONTH(61)"), n(3))
        XCTAssertEqual(calc("YEAR(0)"), n(1900))
        XCTAssertEqual(calc("DAY(0)"), n(0))
        XCTAssertEqual(calc("YEAR(1)"), n(1900))
        XCTAssertEqual(calc("YEAR(\"2024-01-15\")"), n(2024))
        XCTAssertEqual(calc("MONTH(\"2024/03/09\")"), n(3))
        XCTAssertEqual(calc("DAY(A1)", ["A1": .number(45306)]), n(15))
        XCTAssertEqual(calc("YEAR(-1)"), err("#NUM!"))
        XCTAssertEqual(calc("YEAR(3000000)"), err("#NUM!"))
        XCTAssertEqual(calc("YEAR(\"abc\")"), err("#VALUE!"))
        XCTAssertEqual(calc("MONTH(#N/A)"), err("#N/A"))
        XCTAssertEqual(calc("DAY()"), err("#VALUE!"))
    }

    func testTodayNow() {
        let t = Date(timeIntervalSince1970: 1_700_000_000) // 2023-11-14 22:13:20 UTC
        XCTAssertEqual(calc("TODAY()", now: t), n(45244))
        if case .number(let d) = calc("NOW()", now: t) {
            XCTAssertEqual(d, 45244 + 80000.0 / 86400.0, accuracy: 1e-9)
        } else { XCTFail("NOW phải là số") }
        XCTAssertEqual(calc("TEXT(TODAY(),\"yyyy-mm-dd\")", now: t), s("2023-11-14"))
        XCTAssertEqual(calc("YEAR(NOW())", now: t), n(2023))
        XCTAssertEqual(calc("TODAY(1)"), err("#VALUE!"))
        XCTAssertEqual(calc("NOW(1)"), err("#VALUE!"))
        // Múi giờ +7 đẩy sang 15/11.
        let e = FormulaEngine(); e.addSheet("S")
        e.timeZone = TimeZone(secondsFromGMT: 7 * 3600)!; e.clock = { t }
        e.setFormula("TODAY()", sheet: "S", at: "A1"); e.recalculate()
        XCTAssertEqual(e.value(sheet: "S", at: "A1"), n(45245))
    }

    func testEdateEomonthDatedif() {
        XCTAssertEqual(calc("EDATE(DATE(2024,1,31),1)"), n(45351), "kẹp về cuối tháng: 29/02/2024")
        XCTAssertEqual(calc("EDATE(45306,-1)"), n(45275))
        XCTAssertEqual(calc("EDATE(45351,12)"), n(45716), "29/02/2024 + 12 tháng = 28/02/2025")
        XCTAssertEqual(calc("EDATE(45306,0)"), n(45306))
        XCTAssertEqual(calc("EDATE(\"2024-01-15\",1)"), n(45337))
        XCTAssertEqual(calc("EOMONTH(45306,0)"), n(45322))
        XCTAssertEqual(calc("EOMONTH(45306,1)"), n(45351))
        XCTAssertEqual(calc("EOMONTH(45306,-1)"), n(45291))
        XCTAssertEqual(calc("EOMONTH(45306,-13)"), n(44926), "tháng 12/2022 → 31/12/2022")
    }

    func testEdateErrors() {
        XCTAssertEqual(calc("EDATE(-1,1)"), err("#NUM!"))
        XCTAssertEqual(calc("EDATE(DATE(1900,3,1),-5)"), err("#NUM!"), "trước 1900")
        XCTAssertEqual(calc("EDATE(\"abc\",1)"), err("#VALUE!"))
        XCTAssertEqual(calc("EDATE(45306,\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("EDATE(45306)"), err("#VALUE!"))
        XCTAssertEqual(calc("EOMONTH(#N/A,1)"), err("#N/A"))
        XCTAssertEqual(calc("EOMONTH(0,1)"), err("#NUM!"), "serial 0 không phải ngày hợp lệ")
    }

    func testDatedif() {
        let s0 = "DATE(2020,1,15)", e0 = "DATE(2024,3,10)"
        XCTAssertEqual(calc("DATEDIF(\(s0),\(e0),\"Y\")"), n(4))
        XCTAssertEqual(calc("DATEDIF(\(s0),\(e0),\"M\")"), n(49))
        XCTAssertEqual(calc("DATEDIF(\(s0),\(e0),\"D\")"), n(1516))
        XCTAssertEqual(calc("DATEDIF(\(s0),\(e0),\"YM\")"), n(1))
        XCTAssertEqual(calc("DATEDIF(\(s0),\(e0),\"MD\")"), n(24))
        XCTAssertEqual(calc("DATEDIF(\(s0),\(e0),\"YD\")"), n(55))
        XCTAssertEqual(calc("DATEDIF(\(s0),\(e0),\"y\")"), n(4), "đơn vị không phân biệt hoa thường")
        XCTAssertEqual(calc("DATEDIF(DATE(2024,1,15),DATE(2024,1,15),\"D\")"), n(0))
        XCTAssertEqual(calc("DATEDIF(DATE(2023,12,31),DATE(2024,1,1),\"M\")"), n(0))
        XCTAssertEqual(calc("DATEDIF(DATE(2000,2,29),DATE(2001,2,28),\"Y\")"), n(0))
        XCTAssertEqual(calc("DATEDIF(DATE(2000,2,29),DATE(2004,2,29),\"Y\")"), n(4))
        XCTAssertEqual(calc("DATEDIF(\(e0),\(s0),\"D\")"), err("#NUM!"), "bắt đầu sau kết thúc")
        XCTAssertEqual(calc("DATEDIF(\(s0),\(e0),\"X\")"), err("#NUM!"))
        XCTAssertEqual(calc("DATEDIF(\(s0),\(e0))"), err("#VALUE!"))
        XCTAssertEqual(calc("DATEDIF(\"abc\",\(e0),\"D\")"), err("#VALUE!"))
        XCTAssertEqual(calc("DATEDIF(#N/A,\(e0),\"D\")"), err("#N/A"))
    }

    // MARK: Ngày giờ còn lại (M7 lát 48)

    func testTimeHourMinuteSecond() {
        XCTAssertEqual(calc("TIME(12,0,0)"), n(0.5))
        XCTAssertEqual(calc("TIME(0,0,0)"), n(0))
        XCTAssertEqual(calc("TIME(23,59,59)"), n(86399.0 / 86400.0))
        XCTAssertEqual(calc("TIME(25,0,0)"), n(3600.0 / 86400.0), "25 giờ cuộn sang 1:00")
        XCTAssertEqual(calc("TIME(0,90,0)"), n(5400.0 / 86400.0), "90 phút = 1:30")
        XCTAssertEqual(calc("TIME(1.9,0,0)"), n(3600.0 / 86400.0), "cắt về nguyên")
        XCTAssertEqual(calc("TIME(32767,32767,32767)"), n(36787.0 / 86400.0), "cuộn: 10:13:07")
        XCTAssertEqual(calc("TIME(-1,0,0)"), err("#NUM!"))
        XCTAssertEqual(calc("TIME(32768,0,0)"), err("#NUM!"))
        XCTAssertEqual(calc("TIME(12,0)"), err("#VALUE!"))
        XCTAssertEqual(calc("TIME(\"x\",0,0)"), err("#VALUE!"))
        XCTAssertEqual(calc("TIME(#N/A,0,0)"), err("#N/A"))
        XCTAssertEqual(calc("HOUR(TIME(18,30,15))"), n(18))
        XCTAssertEqual(calc("MINUTE(TIME(18,30,15))"), n(30))
        XCTAssertEqual(calc("SECOND(TIME(18,30,15))"), n(15))
        XCTAssertEqual(calc("HOUR(45306.5)"), n(12))
        XCTAssertEqual(calc("MINUTE(45306.5)"), n(0))
        XCTAssertEqual(calc("SECOND(45306.5)"), n(0))
        XCTAssertEqual(calc("HOUR(DATE(2024,1,15)+TIME(23,59,59))"), n(23))
        XCTAssertEqual(calc("MINUTE(DATE(2024,1,15)+TIME(23,59,59))"), n(59))
        XCTAssertEqual(calc("SECOND(DATE(2024,1,15)+TIME(23,59,59))"), n(59), "bù sai số nhị phân của serial")
        XCTAssertEqual(calc("SECOND(0.999988425925926)"), n(59), "literal 23:59:59")
        XCTAssertEqual(calc("HOUR(\"13:30\")"), n(13))
        XCTAssertEqual(calc("MINUTE(\"13:30\")"), n(30))
        XCTAssertEqual(calc("SECOND(\"13:30:45\")"), n(45))
        XCTAssertEqual(calc("HOUR(\"25:00\")"), n(1), "25:00 cuộn về 1:00")
        XCTAssertEqual(calc("HOUR(0)"), n(0))
        XCTAssertEqual(calc("HOUR(TRUE)"), n(0), "TRUE → serial 1 → 0:00")
        XCTAssertEqual(calc("HOUR(0.75)"), n(18))
        XCTAssertEqual(calc("MINUTE(0.75)"), n(0))
        XCTAssertEqual(calc("HOUR(-1)"), err("#NUM!"))
        XCTAssertEqual(calc("HOUR(\"abc\")"), err("#VALUE!"))
        XCTAssertEqual(calc("HOUR(#REF!)"), err("#REF!"))
        XCTAssertEqual(calc("HOUR()"), err("#VALUE!"))
    }

    func testDateValueTimeValue() {
        // Golden Excel 2016 (tests/functions/golden-batch4-misc.json).
        XCTAssertEqual(calc("DATEVALUE(\"1/2/2024\")"), n(45323), "d/m/yyyy")
        XCTAssertEqual(calc("DATEVALUE(\"2024-03-05\")"), n(45356))
        XCTAssertEqual(calc("DATEVALUE(\"5 March 2024\")"), n(45356))
        XCTAssertEqual(calc("DATEVALUE(\"March 5, 2024\")"), n(45356))
        XCTAssertEqual(calc("DATEVALUE(\"31/12/2023\")"), n(45291), "ngày 31 chỉ đọc được d/m")
        XCTAssertEqual(calc("DATEVALUE(\"12/31/2023\")"), n(45291), "dự phòng m/d khi tháng > 12")
        XCTAssertEqual(calc("DATEVALUE(\"2024-03-05 08:15\")"), n(45356), "bỏ phần giờ")
        XCTAssertEqual(calc("DATEVALUE(\"31/02/2024\")"), err("#VALUE!"))
        XCTAssertEqual(calc("DATEVALUE(\"abc\")"), err("#VALUE!"))
        XCTAssertEqual(calc("DATEVALUE(\"13:30\")"), err("#VALUE!"), "chỉ có giờ")
        XCTAssertEqual(calc("DATEVALUE(45356)"), err("#VALUE!"), "chỉ nhận chuỗi")
        XCTAssertEqual(calc("DATEVALUE()"), err("#VALUE!"))
        XCTAssertEqual(calc("TIMEVALUE(\"6:30 PM\")"), n(66600.0 / 86400.0))
        XCTAssertEqual(calc("TIMEVALUE(\"18:30:15\")"), n(66615.0 / 86400.0))
        XCTAssertEqual(calc("TIMEVALUE(\"12:00 AM\")"), n(0))
        XCTAssertEqual(calc("TIMEVALUE(\"2024-03-05 08:15\")"), n(0.34375), "bỏ phần ngày")
        XCTAssertEqual(calc("TIMEVALUE(\"25:00\")"), n(3600.0 / 86400.0), "25:00 cuộn về 1:00")
        XCTAssertEqual(calc("TIMEVALUE(\"48:30\")"), n(1800.0 / 86400.0), "48:30 cuộn về 0:30")
        XCTAssertEqual(calc("TIMEVALUE(\"10000:00\")"), err("#VALUE!"))
        XCTAssertEqual(calc("TIMEVALUE(\"23:59:60\")"), n(0), "giây 60 cuộn sang 0:00")
        XCTAssertEqual(calc("TIMEVALUE(\"abc\")"), err("#VALUE!"))
        XCTAssertEqual(calc("TIMEVALUE(0.5)"), err("#VALUE!"), "chỉ nhận chuỗi")
        XCTAssertEqual(calc("TIMEVALUE(\"12:30\")"), n(45000.0 / 86400.0))
        // Phân tích ngày mở rộng cũng sửa YEAR/VALUE cho cùng chuỗi.
        XCTAssertEqual(calc("VALUE(\"1/2/2024\")"), n(45323))
        XCTAssertEqual(calc("YEAR(\"1/2/2024\")"), n(2024))
        XCTAssertEqual(calc("YEAR(\"5 March 2024\")"), n(2024))
    }

    func testDays() {
        XCTAssertEqual(calc("DAYS(\"2024-03-10\",\"2024-01-15\")"), n(55))
        XCTAssertEqual(calc("DAYS(DATE(2024,1,15),DATE(2024,1,15))"), n(0))
        XCTAssertEqual(calc("DAYS(DATE(2024,1,15),DATE(2024,3,10))"), n(-55), "âm được")
        XCTAssertEqual(calc("DAYS(45307.9,45306.1)"), n(1), "cắt phần giờ từng đầu")
        XCTAssertEqual(calc("DAYS(\"abc\",\"2024-01-15\")"), err("#VALUE!"))
        XCTAssertEqual(calc("DAYS(45306)"), err("#VALUE!"))
        XCTAssertEqual(calc("DAYS(#N/A,45306)"), err("#N/A"))
    }

    func testDays360() {
        // Golden Excel 2016 (tests/functions/golden-batch4-misc.json).
        XCTAssertEqual(calc("DAYS360(DATE(2024,1,31),DATE(2024,3,1))"), n(31))
        XCTAssertEqual(calc("DAYS360(DATE(2024,1,31),DATE(2024,3,1),TRUE)"), n(31))
        XCTAssertEqual(calc("DAYS360(DATE(2024,2,29),DATE(2024,3,31))"), n(30))
        XCTAssertEqual(calc("DAYS360(DATE(2024,2,29),DATE(2024,3,31),TRUE)"), n(31))
        XCTAssertEqual(calc("DAYS360(DATE(2023,2,28),DATE(2023,12,31))"), n(300))
        XCTAssertEqual(calc("DAYS360(DATE(2024,5,31),DATE(2024,1,15))"), n(-135))
        XCTAssertEqual(calc("DAYS360(DATE(2024,1,1),DATE(2025,1,1))"), n(360))
        // Quy tắc tháng 2 của phương pháp Mỹ (Microsoft Learn 30/360 US).
        XCTAssertEqual(calc("DAYS360(DATE(2024,1,15),DATE(2024,2,29))"), n(46), "cuối tháng 2 & start < 30 → mùng 1 tháng sau")
        XCTAssertEqual(calc("DAYS360(DATE(2024,1,15),DATE(2024,2,29),TRUE)"), n(44), "châu Âu: không có quy tắc tháng 2")
        XCTAssertEqual(calc("DAYS360(DATE(2024,1,30),DATE(2024,2,29))"), n(29), "start = 30 → cuối tháng 2 giữ nguyên")
        XCTAssertEqual(calc("DAYS360(DATE(2024,1,31),DATE(2024,12,31))"), n(330))
        XCTAssertEqual(calc("DAYS360(DATE(2024,1,31),DATE(2024,12,31),TRUE)"), n(330))
        XCTAssertEqual(calc("DAYS360(DATE(2024,1,15),DATE(2024,2,29),2)"), err("#NUM!"))
        XCTAssertEqual(calc("DAYS360(DATE(2024,1,15),DATE(2024,2,29),\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("DAYS360(\"abc\",DATE(2024,1,15))"), err("#VALUE!"))
        XCTAssertEqual(calc("DAYS360(DATE(2024,1,15))"), err("#VALUE!"))
    }

    func testYearfrac() {
        numNear("YEARFRAC(DATE(2024,1,15),DATE(2024,3,10),0)", 55.0 / 360.0)
        numNear("YEARFRAC(DATE(2024,1,15),DATE(2024,3,10),1)", 55.0 / 366.0, accuracy: 1e-12, "actual/actual, 2024 nhuận")
        numNear("YEARFRAC(DATE(2024,1,15),DATE(2024,3,10),2)", 55.0 / 360.0)
        numNear("YEARFRAC(DATE(2024,1,15),DATE(2024,3,10),3)", 55.0 / 365.0)
        numNear("YEARFRAC(DATE(2024,1,15),DATE(2024,3,10),4)", 55.0 / 360.0)
        numNear("YEARFRAC(DATE(2024,1,15),DATE(2024,3,10))", 55.0 / 360.0, accuracy: 1e-12, "mặc định basis 0")
        numNear("YEARFRAC(DATE(2024,1,1),DATE(2025,1,1))", 1.0)
        numNear("YEARFRAC(DATE(2023,6,1),DATE(2025,6,1),1)", 2.0, accuracy: 1e-12, "qua 2 năm, có năm nhuận")
        numNear("YEARFRAC(DATE(2024,2,28),DATE(2024,3,1),1)", 2.0 / 366.0)
        numNear("YEARFRAC(DATE(2023,2,28),DATE(2023,3,1),1)", 1.0 / 365.0)
        numNear("YEARFRAC(DATE(2024,3,10),DATE(2024,1,15),1)", -55.0 / 366.0, accuracy: 1e-12, "đảo ngày → âm")
        numNear("YEARFRAC(DATE(9999,12,30),DATE(9999,12,31),1)", 1.0 / 365.0, accuracy: 1e-12, "sát serial tối đa")
        XCTAssertEqual(calc("YEARFRAC(DATE(2024,1,15),DATE(2024,3,10),5)"), err("#NUM!"))
        XCTAssertEqual(calc("YEARFRAC(DATE(2024,1,15),DATE(2024,3,10),1.5)"), err("#NUM!"))
        XCTAssertEqual(calc("YEARFRAC(DATE(2024,1,15),DATE(2024,3,10),\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("YEARFRAC(DATE(2024,1,15))"), err("#VALUE!"))
    }

    func testIsoWeeknum() {
        // Golden Excel 2016 (tests/functions/golden-batch4-misc.json).
        XCTAssertEqual(calc("ISOWEEKNUM(DATE(2024,12,30))"), n(1))
        XCTAssertEqual(calc("ISOWEEKNUM(DATE(2024,1,1))"), n(1))
        XCTAssertEqual(calc("ISOWEEKNUM(DATE(2021,1,3))"), n(53))
        XCTAssertEqual(calc("ISOWEEKNUM(DATE(2020,12,31))"), n(53))
        XCTAssertEqual(calc("ISOWEEKNUM(DATE(2019,12,29))"), n(52))
        XCTAssertEqual(calc("ISOWEEKNUM(DATE(2019,12,30))"), n(1), "thứ Hai 30/12/2019 thuộc tuần 1 của 2020")
        XCTAssertEqual(calc("ISOWEEKNUM(DATE(2024,1,15))"), n(3))
        XCTAssertEqual(calc("ISOWEEKNUM(0)"), err("#NUM!"))
        XCTAssertEqual(calc("ISOWEEKNUM(\"abc\")"), err("#VALUE!"))
    }

    // MARK: Toán

    func testMath() {
        XCTAssertEqual(calc("ROUNDUP(3.141,2)"), n(3.15))
        XCTAssertEqual(calc("ROUNDUP(3.14,2)"), n(3.14))
        XCTAssertEqual(calc("ROUNDUP(-3.141,2)"), n(-3.15))
        XCTAssertEqual(calc("ROUNDUP(1234,-2)"), n(1300))
        XCTAssertEqual(calc("ROUNDUP(0.3*3,1)"), n(0.9), "0.8999999999999999 → 0.9")
        XCTAssertEqual(calc("ROUNDUP(2.1,0)"), n(3))
        XCTAssertEqual(calc("ROUNDDOWN(3.999,2)"), n(3.99))
        XCTAssertEqual(calc("ROUNDDOWN(-3.999,2)"), n(-3.99))
        XCTAssertEqual(calc("ROUNDDOWN(1299,-2)"), n(1200))
        XCTAssertEqual(calc("ROUNDDOWN(0,3)"), n(0))
        XCTAssertEqual(calc("ROUNDDOWN(2.9,0)"), n(2))
        XCTAssertEqual(calc("INT(2.9)"), n(2))
        XCTAssertEqual(calc("INT(-1.5)"), n(-2))
        XCTAssertEqual(calc("INT(\"7.8\")"), n(7))
        XCTAssertEqual(calc("MOD(10,3)"), n(1))
        XCTAssertEqual(calc("MOD(-3,2)"), n(1))
        XCTAssertEqual(calc("MOD(3,-2)"), n(-1))
        XCTAssertEqual(calc("MOD(5.5,2)"), n(1.5))
        XCTAssertEqual(calc("POWER(2,10)"), n(1024))
        XCTAssertEqual(calc("POWER(9,0.5)"), n(3))
        XCTAssertEqual(calc("POWER(2,-1)"), n(0.5))
        XCTAssertEqual(calc("SQRT(16)"), n(4))
        XCTAssertEqual(calc("SQRT(0)"), n(0))
    }

    func testMathErrors() {
        XCTAssertEqual(calc("MOD(5,0)"), err("#DIV/0!"))
        XCTAssertEqual(calc("POWER(0,0)"), err("#NUM!"))
        XCTAssertEqual(calc("POWER(0,-1)"), err("#DIV/0!"))
        XCTAssertEqual(calc("POWER(-8,0.5)"), err("#NUM!"))
        XCTAssertEqual(calc("POWER(10,1000)"), err("#NUM!"))
        XCTAssertEqual(calc("SQRT(-1)"), err("#NUM!"))
        XCTAssertEqual(calc("SQRT(\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("INT(\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("ROUNDUP(\"x\",1)"), err("#VALUE!"))
        XCTAssertEqual(calc("ROUNDDOWN(1)"), err("#VALUE!"))
        XCTAssertEqual(calc("ROUNDUP(#N/A,1)"), err("#N/A"))
        XCTAssertEqual(calc("MOD(#REF!,1)"), err("#REF!"))
        XCTAssertEqual(calc("SQRT(1/0)"), err("#DIV/0!"))
        XCTAssertEqual(calc("INT(A1:A2)", data), err("#VALUE!"))
    }

    // MARK: Điều kiện / thống kê

    func testCountifSumifAverageif() {
        XCTAssertEqual(calc("COUNTIF(M1:M6,\">9\")", data), n(3))
        XCTAssertEqual(calc("COUNTIF(M1:M6,\"a*\")", data), n(2))
        XCTAssertEqual(calc("COUNTIF(M1:M6,10)", data), n(1))
        XCTAssertEqual(calc("COUNTIF(M1:M6,\"<>10\")", data), n(5))
        XCTAssertEqual(calc("COUNTIF(M1:M6,\"=APPLE\")", data), n(1))
        XCTAssertEqual(calc("COUNTIF(M1:M6,\"<=10\")", data), n(2))
        XCTAssertEqual(calc("COUNTIF(M1:M6,R1)", data), n(2), "tiêu chí từ ô: >12")
        XCTAssertEqual(calc("COUNTIF(Q1:Q3,\"\")", data), n(2), "đếm ô trống")
        XCTAssertEqual(calc("COUNTIF(Q1:Q3,\"<>\")", data), n(1), "đếm ô không trống")
        XCTAssertEqual(calc("COUNTIF(M1:M6,\"zzz\")", data), n(0))
        XCTAssertEqual(calc("COUNTIF(P1:P3,\"#N/A\")", data), n(1), "khớp giá trị lỗi")
        XCTAssertEqual(calc("COUNTIF(M1:M6,\"~*\")", data), n(0))
        XCTAssertEqual(calc("COUNTIF(M1:M6,TRUE)", data), n(0))
        XCTAssertEqual(calc("SUMIF(M1:M6,\">9\")", data), n(45))
        XCTAssertEqual(calc("SUMIF(M1:M6,\">9\",N1:N6)", data), n(11))
        XCTAssertEqual(calc("SUMIF(M1:M3,\">5\",N2:N6)", data), n(7), "vùng tổng căn theo góc trên trái")
        XCTAssertEqual(calc("SUMIF(M1:M6,\"apple\",N1:N6)", data), n(4))
        XCTAssertEqual(calc("SUMIF(M1:M6,\"zzz\")", data), n(0))
        XCTAssertEqual(calc("AVERAGEIF(M1:M6,\">9\")", data), n(15))
        XCTAssertEqual(calc("AVERAGEIF(M1:M6,\">9\",N1:N6)", data), n(11.0 / 3.0))
        XCTAssertEqual(calc("COUNTIF(A1:A4,\">=\"&20)", data), n(3))
    }

    func testIfFamilyErrors() {
        XCTAssertEqual(calc("AVERAGEIF(M1:M6,\">100\")", data), err("#DIV/0!"))
        XCTAssertEqual(calc("SUMIF(M1:M3,\">0\",P1:P3)", data), err("#N/A"), "lỗi ở vùng tổng được khớp")
        XCTAssertEqual(calc("SUMIF(M1:M1,\">100\",P2:P3)", data), n(0), "ô lỗi không được khớp thì bỏ qua")
        XCTAssertEqual(calc("COUNTIF(M1:M6)", data), err("#VALUE!"))
        XCTAssertEqual(calc("SUMIF(M1:M6)", data), err("#VALUE!"))
        XCTAssertEqual(calc("COUNTIF(Hoang!A1:A2,1)", data), err("#REF!"))
        XCTAssertEqual(calc("COUNTIF(P1:P3,#N/A)", data), n(1), "tiêu chí là giá trị lỗi")
        XCTAssertEqual(calc("SUMIF(#DIV/0!,\">0\")", data), err("#DIV/0!"))
    }

    func testSumifsCountifs() {
        XCTAssertEqual(calc("SUMIFS(N1:N6,M1:M6,\">5\",M1:M6,\"<20\")", data), n(5))
        XCTAssertEqual(calc("COUNTIFS(M1:M6,\">5\",N1:N6,\"<=3\")", data), n(2))
        XCTAssertEqual(calc("COUNTIFS(M1:M6,\">5\")", data), n(3))
        XCTAssertEqual(calc("SUMIFS(N1:N6,M1:M6,\"a*\")", data), n(9))
        XCTAssertEqual(calc("SUMIFS(N1:N6,M1:M6,\"zzz\")", data), n(0))
        XCTAssertEqual(calc("COUNTIFS(M1:M6,\"zzz\",N1:N6,\">0\")", data), n(0))
        XCTAssertEqual(calc("COUNTIFS(M1:M6,\">5\",N1:N5,\">0\")", data), err("#VALUE!"), "khác kích thước")
        XCTAssertEqual(calc("SUMIFS(N1:N6,M1:M5,\">5\")", data), err("#VALUE!"))
        XCTAssertEqual(calc("SUMIFS(N1:N6,M1:M6)", data), err("#VALUE!"))
        XCTAssertEqual(calc("COUNTIFS(M1:M6)", data), err("#VALUE!"))
        XCTAssertEqual(calc("SUMIFS(P1:P3,M1:M3,\">0\")", data), err("#N/A"))
        XCTAssertEqual(calc("COUNTIFS(#REF!,\">0\")", data), err("#REF!"))
    }

    // M7 lát 42: MAXIFS / MINIFS / AVERAGEIFS.
    func testMaxifsMinifsAverageifs() {
        XCTAssertEqual(calc("MAXIFS(N1:N6,M1:M6,\">5\")", data), n(6))
        XCTAssertEqual(calc("MINIFS(N1:N6,M1:M6,\">5\")", data), n(2))
        XCTAssertEqual(calc("AVERAGEIFS(N1:N6,M1:M6,\">5\")", data), n(11.0 / 3.0))
        XCTAssertEqual(calc("MAXIFS(N1:N6,M1:M6,\"a*\")", data), n(5))
        XCTAssertEqual(calc("MINIFS(N1:N6,M1:M6,\"a*\")", data), n(4))
        XCTAssertEqual(calc("AVERAGEIFS(N1:N6,M1:M6,\"a*\")", data), n(4.5))
        XCTAssertEqual(calc("MAXIFS(N1:N6,M1:M6,\">5\",N1:N6,\"<=3\")", data), n(3))
        XCTAssertEqual(calc("MINIFS(N1:N6,M1:M6,\">5\",N1:N6,\"<=3\")", data), n(2))
        XCTAssertEqual(calc("AVERAGEIFS(N1:N6,M1:M6,\">5\",N1:N6,\"<=3\")", data), n(2.5))
        XCTAssertEqual(calc("MAXIFS(N1:N6,M1:M6,\"zzz\")", data), n(0), "không khớp → 0")
        XCTAssertEqual(calc("MINIFS(N1:N6,M1:M6,\"zzz\")", data), n(0), "không khớp → 0")
        XCTAssertEqual(calc("AVERAGEIFS(N1:N6,M1:M6,\"zzz\")", data), err("#DIV/0!"), "không khớp → #DIV/0!")
        XCTAssertEqual(calc("MAXIFS(M1:M6,N1:N6,\">0\")", data), n(20), "chữ trong vùng giá trị bị bỏ qua")
        XCTAssertEqual(calc("MINIFS(M1:M6,N1:N6,\">0\")", data), n(5))
        XCTAssertEqual(calc("AVERAGEIFS(M1:M6,N1:N6,\">0\")", data), n(12.5))
        XCTAssertEqual(calc("MAXIFS(N1:N6,M1:M6,R1)", data), n(6), "tiêu chí từ ô: >12")
        XCTAssertEqual(calc("MINIFS(N1:N6,M1:M6,R1)", data), n(3))
        XCTAssertEqual(calc("AVERAGEIFS(N1:N6,M1:M6,R1)", data), n(4.5))
        XCTAssertEqual(calc("MAXIFS(N1:N6,M1:M6,10)", data), n(2))
        XCTAssertEqual(calc("MINIFS(N1:N6,M1:M6,10)", data), n(2))
        XCTAssertEqual(calc("AVERAGEIFS(N1:N6,M1:M6,10)", data), n(2))
        XCTAssertEqual(calc("MAXIFS(P1:P3,M1:M3,\">0\")", data), err("#N/A"), "lỗi ở vùng giá trị được khớp")
        XCTAssertEqual(calc("MINIFS(P1:P3,M1:M3,\">0\")", data), err("#N/A"))
        XCTAssertEqual(calc("AVERAGEIFS(P1:P3,M1:M3,\">0\")", data), err("#N/A"))
        XCTAssertEqual(calc("MAXIFS(P1:P3,M1:M3,\">100\")", data), n(0), "ô lỗi không được khớp thì bỏ qua")
        XCTAssertEqual(calc("AVERAGEIFS(P1:P3,M1:M3,\">100\")", data), err("#DIV/0!"))
        XCTAssertEqual(calc("MAXIFS(N1:N6,M1:M5,\">5\")", data), err("#VALUE!"), "khác kích thước")
        XCTAssertEqual(calc("MINIFS(N1:N6,M1:M6)", data), err("#VALUE!"))
        XCTAssertEqual(calc("AVERAGEIFS(N1:N6)", data), err("#VALUE!"))
        XCTAssertEqual(calc("MAXIFS(N1:N6,M1:M6,\">5\",N1:N5,\">0\")", data), err("#VALUE!"))
        XCTAssertEqual(calc("MAXIFS(#REF!,M1:M6,\">0\")", data), err("#REF!"))
    }

    // MARK: Logic

    func testLogic() {
        XCTAssertEqual(calc("IFERROR(1/0,\"x\")"), s("x"))
        XCTAssertEqual(calc("IFERROR(5,\"x\")"), n(5))
        XCTAssertEqual(calc("IFERROR(VLOOKUP(1,A1:C4,2,FALSE),\"không có\")", data), s("không có"))
        XCTAssertEqual(calc("IFERROR(#N/A,#REF!)"), err("#REF!"), "nhánh thay thế cũng có thể là lỗi")
        XCTAssertEqual(calc("IFERROR(1,1/0)"), n(1), "tính lười")
        XCTAssertEqual(calc("IFNA(NA(),\"m\")"), s("m"))
        XCTAssertEqual(calc("IFNA(1/0,\"m\")"), err("#DIV/0!"), "chỉ bắt #N/A")
        XCTAssertEqual(calc("IFNA(3,\"m\")"), n(3))
        XCTAssertEqual(calc("IFERROR(1)"), err("#VALUE!"))
        XCTAssertEqual(calc("IFS(FALSE,1,TRUE,2)"), n(2))
        XCTAssertEqual(calc("IFS(1>2,\"a\",2>1,\"b\")"), s("b"))
        XCTAssertEqual(calc("IFS(TRUE,1,1/0,2)"), n(1), "tính lười")
        XCTAssertEqual(calc("IFS(FALSE,1)"), err("#N/A"))
        XCTAssertEqual(calc("IFS(TRUE)"), err("#VALUE!"))
        XCTAssertEqual(calc("IFS(\"x\",1)"), err("#VALUE!"))
        XCTAssertEqual(calc("IFS(#DIV/0!,1)"), err("#DIV/0!"))
        XCTAssertEqual(calc("SWITCH(2,1,\"a\",2,\"b\")"), s("b"))
        XCTAssertEqual(calc("SWITCH(9,1,\"a\",\"dflt\")"), s("dflt"))
        XCTAssertEqual(calc("SWITCH(\"B\",\"a\",1,\"b\",2)"), n(2), "không phân biệt hoa thường")
        XCTAssertEqual(calc("SWITCH(1,\"1\",\"text\",1,\"num\")"), s("num"), "khác kiểu không khớp")
        XCTAssertEqual(calc("SWITCH(9,1,\"a\")"), err("#N/A"))
        XCTAssertEqual(calc("SWITCH(1,1)"), err("#VALUE!"))
        XCTAssertEqual(calc("SWITCH(#REF!,1,2)"), err("#REF!"))
        XCTAssertEqual(calc("SWITCH(2,1,\"a\",2,1/0)"), err("#DIV/0!"))
    }

    func testUnknownStillNameError() {
        XCTAssertEqual(calc("FOO(1)"), err("#NAME?"))
        // LAMBDA đã triển khai ở M7 lát 28: LAMBDA(1) là hàm không tham số, thân là hằng 1;
        // hàm trần trong ô → #VALUE! theo Excel, không còn #NAME?.
        XCTAssertEqual(calc("LAMBDA(1)", data), err("#VALUE!"))
    }

    // MARK: Engine: phụ thuộc, lan lỗi, chéo sheet

    func testEngineDependenciesThroughNewFunctions() {
        let e = FormulaEngine()
        e.addSheet("Sheet1"); e.addSheet("Giá")
        e.timeZone = TimeZone(secondsFromGMT: 0)!
        // Bảng giá ở sheet khác; một ô trong bảng là công thức.
        e.setValue(s("A"), sheet: "Giá", at: "A1"); e.setValue(n(100), sheet: "Giá", at: "B1")
        e.setValue(s("B"), sheet: "Giá", at: "A2"); e.setFormula("B1*2", sheet: "Giá", at: "B2")
        e.setValue(s("B"), sheet: "Sheet1", at: "A1")
        e.setFormula("VLOOKUP(A1,Giá!A1:B2,2,FALSE)", sheet: "Sheet1", at: "B1")
        e.setFormula("INDEX(Giá!B1:B2,MATCH(A1,Giá!A1:A2,0))+1", sheet: "Sheet1", at: "B2")
        e.setFormula("SUMIF(Giá!A1:A2,\"B\",Giá!B1:B2)", sheet: "Sheet1", at: "B3")
        e.setFormula("IFERROR(VLOOKUP(\"Z\",Giá!A1:B2,2,FALSE),-1)", sheet: "Sheet1", at: "B4")
        e.setFormula("VLOOKUP(\"Z\",Giá!A1:B2,2,FALSE)", sheet: "Sheet1", at: "B5")
        e.setFormula("B5+1", sheet: "Sheet1", at: "B6")
        e.setFormula("TEXTJOIN(\"|\",TRUE,B1:B3)", sheet: "Sheet1", at: "B7")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "B1"), n(200))
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "B2"), n(201))
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "B3"), n(200))
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "B4"), n(-1))
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "B5"), err("#N/A"))
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "B6"), err("#N/A"), "lỗi lan sang ô phụ thuộc")
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "B7"), s("200|201|200"))
        // Đổi giá trị gốc → tính lại đúng chuỗi phụ thuộc.
        e.setValue(n(50), sheet: "Giá", at: "B1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "B1"), n(100))
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "B7"), s("100|101|100"))
    }

    func testEngineCircularThroughIndex() {
        let e = FormulaEngine()
        e.addSheet("S")
        e.setFormula("SUM(INDEX(A1:A3,0,1))", sheet: "S", at: "A3")
        e.setValue(n(1), sheet: "S", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "S", at: "A3"), err("#REF!"))
        XCTAssertEqual(e.circularCells.count, 1)
    }

    func testEngineDateCells() {
        let e = FormulaEngine()
        e.addSheet("S")
        e.setValue(n(45306), sheet: "S", at: "A1")
        e.setFormula("EDATE(A1,1)", sheet: "S", at: "B1")
        e.setFormula("TEXT(B1,\"dd/mm/yyyy\")", sheet: "S", at: "C1")
        e.setFormula("DATEDIF(A1,B1,\"D\")", sheet: "S", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "S", at: "B1"), n(45337))
        XCTAssertEqual(e.value(sheet: "S", at: "C1"), s("15/02/2024"))
        XCTAssertEqual(e.value(sheet: "S", at: "D1"), n(31))
    }

    // MARK: OFFSET / ROW / COLUMN / ROWS / COLUMNS (M7 lát 45)

    func testOffsetBasic() {
        XCTAssertEqual(calc("SUM(OFFSET(A1,1,0,2,1))", data), n(50), "A2:A3 = 20+30")
        XCTAssertEqual(calc("SUM(OFFSET(A1:A2,1,0))", data), n(50), "mặc định giữ kích thước gốc")
        XCTAssertEqual(calc("OFFSET(A1,2,2)", data), n(3.5), "một ô C3")
        XCTAssertEqual(calc("OFFSET(A1,2,1)", data), s("z"), "một ô B3")
        XCTAssertEqual(calc("OFFSET(C2,-1,-1)", data), s("x"), "B1")
        XCTAssertEqual(calc("OFFSET(A1,1.9,0)", data), n(20), "hàng cắt về nguyên")
        XCTAssertEqual(calc("SUM(OFFSET(A:A,0,0,2,1))", data), n(30), "cột nguyên, lấy 2 hàng đầu")
        XCTAssertEqual(calc("SUM(OFFSET(B2,0,0,1,2))", data), n(2.5), "B2 là chữ (bỏ qua) + C2")
        XCTAssertEqual(calc("AVERAGE(OFFSET(A1,0,0,4,1))", data), n(25), "dùng được trong AVERAGE")
        XCTAssertEqual(calc("COUNT(OFFSET(A1,0,0,2,2))", data), n(2), "A1:B2 có 2 số")
    }

    func testOffsetErrors() {
        XCTAssertEqual(calc("OFFSET(A1,-1,0)", data), err("#REF!"), "lên khỏi hàng 1")
        XCTAssertEqual(calc("OFFSET(A1,0,-1)", data), err("#REF!"), "sang trái khỏi cột A")
        XCTAssertEqual(calc("OFFSET(A1048576,1,0)", data), err("#REF!"), "vượt hàng cuối")
        XCTAssertEqual(calc("OFFSET(A1,0,0,0,1)", data), err("#VALUE!"), "chiều cao 0")
        XCTAssertEqual(calc("OFFSET(A1,0,0,-1,1)", data), err("#VALUE!"), "chiều cao âm")
        XCTAssertEqual(calc("OFFSET(A1,0,0,1,0)", data), err("#VALUE!"), "chiều rộng 0")
        XCTAssertEqual(calc("OFFSET(5,0,0)", data), err("#VALUE!"), "tham chiếu phải là vùng")
        XCTAssertEqual(calc("OFFSET(\"A1\",0,0)", data), err("#VALUE!"), "chuỗi không phải tham chiếu")
        XCTAssertEqual(calc("OFFSET(A1)", data), err("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc("OFFSET(A1,0,0,1,1,1)", data), err("#VALUE!"), "thừa đối số")
        XCTAssertEqual(calc("OFFSET(#N/A,0,0)", data), err("#N/A"), "lỗi lan truyền")
        XCTAssertEqual(calc("OFFSET(A:A,1,0)", data), err("#REF!"), "dịch cả cột xuống 1 tràn khỏi bảng")
        XCTAssertEqual(calc("OFFSET(A1,0,0,1048577,1)", data), err("#REF!"), "chiều cao vượt bảng")
    }

    func testOffsetNamedRange() {
        let e = FormulaEngine()
        e.addSheet("Sheet1")
        e.setValue(n(10), sheet: "Sheet1", at: "A1"); e.setValue(n(20), sheet: "Sheet1", at: "A2")
        e.setValue(n(30), sheet: "Sheet1", at: "B1"); e.setValue(n(40), sheet: "Sheet1", at: "B2")
        e.defineName("Vung", sheet: "Sheet1",
                     range: CellRange(CellReference(column: 1, row: 1), CellReference(column: 2, row: 2)))
        e.setFormula("SUM(OFFSET(Vung,1,0,1,2))", sheet: "Sheet1", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "D1"), n(60), "A2:B2 = 20+40")
    }

    func testRowColumn() {
        XCTAssertEqual(calc("ROW()", data), n(99), "ô công thức Z99")
        XCTAssertEqual(calc("COLUMN()", data), n(26), "ô công thức Z99")
        XCTAssertEqual(calc("ROW(A1)", data), n(1))
        XCTAssertEqual(calc("COLUMN(A1)", data), n(1))
        XCTAssertEqual(calc("ROW(B3)", data), n(3))
        XCTAssertEqual(calc("COLUMN(C5)", data), n(3))
        XCTAssertEqual(calc("ROW(A1:B3)", data), n(1), "hàng đầu của vùng")
        XCTAssertEqual(calc("COLUMN(A1:B3)", data), n(1), "cột đầu của vùng")
        XCTAssertEqual(calc("ROW(A4:B4)", data), n(4))
        XCTAssertEqual(calc("COLUMN(B1:B4)", data), n(2))
        XCTAssertEqual(calc("ROW(SEQUENCE(3))", data), n(1), "hằng mảng: hàng đầu")
        XCTAssertEqual(calc("ROW(5)", data), err("#VALUE!"), "số không phải tham chiếu")
        XCTAssertEqual(calc("COLUMN(\"A1\")", data), err("#VALUE!"), "chuỗi không phải tham chiếu")
        XCTAssertEqual(calc("ROW(A1,B1)", data), err("#VALUE!"), "thừa đối số")
        XCTAssertEqual(calc("ROW(#DIV/0!)", data), err("#DIV/0!"), "lỗi lan truyền")
    }

    func testRowsColumns() {
        XCTAssertEqual(calc("ROWS(A1:A4)", data), n(4))
        XCTAssertEqual(calc("COLUMNS(A1:C4)", data), n(3))
        XCTAssertEqual(calc("ROWS(A1)", data), n(1))
        XCTAssertEqual(calc("COLUMNS(A1)", data), n(1))
        XCTAssertEqual(calc("ROWS(A:A)", data), n(1048576), "cột nguyên")
        XCTAssertEqual(calc("COLUMNS(1:1)", data), n(16384), "hàng nguyên")
        XCTAssertEqual(calc("ROWS(SEQUENCE(3,2))", data), n(3))
        XCTAssertEqual(calc("COLUMNS(SEQUENCE(3,2))", data), n(2))
        XCTAssertEqual(calc("ROWS(5)", data), err("#VALUE!"), "số không phải vùng")
        XCTAssertEqual(calc("COLUMNS(\"A1\")", data), err("#VALUE!"))
        XCTAssertEqual(calc("ROWS()", data), err("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc("ROWS(A1,A2)", data), err("#VALUE!"), "thừa đối số")
        XCTAssertEqual(calc("ROWS(#N/A)", data), err("#N/A"), "lỗi lan truyền")
    }

    // MARK: Hàm thông tin (M7 lát 46)

    func testInformationFunctions() {
        let cells: [String: CellValue] = [
            "A1": n(10), "B1": s("x"), "C1": .bool(true), "D1": err("#DIV/0!"), "E1": err("#N/A"),
            "F1": s("5"), "G1": n(0),
        ]
        // ISBLANK: chỉ ô thật sự trống; H1 không đặt giá trị
        XCTAssertEqual(calc("ISBLANK(H1)", cells), .bool(true))
        XCTAssertEqual(calc("ISBLANK(A1)", cells), .bool(false))
        XCTAssertEqual(calc("ISBLANK(\"\")", cells), .bool(false), "chuỗi rỗng không phải trống")
        XCTAssertEqual(calc("ISBLANK(0)", cells), .bool(false))
        XCTAssertEqual(calc("ISBLANK(D1)", cells), .bool(false), "IS* không lan truyền lỗi đối số (Excel; oracle đợt 2 #26)")
        XCTAssertEqual(calc("ISBLANK(A1:B1)", cells), err("#VALUE!"), "vùng nhiều ô")
        XCTAssertEqual(calc("ISNUMBER(A1:B1)", cells), err("#VALUE!"), "vùng nhiều ô")
        XCTAssertEqual(calc("ISERROR(A1:B1)", cells), err("#VALUE!"), "vùng nhiều ô")
        XCTAssertEqual(calc("ISNONTEXT(A1:B1)", cells), err("#VALUE!"), "vùng nhiều ô")
        XCTAssertEqual(calc("ERROR.TYPE(A1:B1)", cells), err("#VALUE!"), "vùng nhiều ô")
        XCTAssertEqual(calc("ISBLANK()", cells), err("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc("ISBLANK(A1,B1)", cells), err("#VALUE!"), "thừa đối số")
        // ISERR / ISERROR / ISNA
        XCTAssertEqual(calc("ISERR(D1)", cells), .bool(true))
        XCTAssertEqual(calc("ISERR(E1)", cells), .bool(false), "ISERR trừ #N/A")
        XCTAssertEqual(calc("ISERR(A1)", cells), .bool(false))
        XCTAssertEqual(calc("ISERROR(D1)", cells), .bool(true))
        XCTAssertEqual(calc("ISERROR(E1)", cells), .bool(true))
        XCTAssertEqual(calc("ISERROR(A1)", cells), .bool(false))
        XCTAssertEqual(calc("ISERROR(H1)", cells), .bool(false))
        XCTAssertEqual(calc("ISERROR(1/0)", cells), .bool(true))
        XCTAssertEqual(calc("ISNA(E1)", cells), .bool(true))
        XCTAssertEqual(calc("ISNA(D1)", cells), .bool(false))
        XCTAssertEqual(calc("ISNA(A1)", cells), .bool(false))
        XCTAssertEqual(calc("ISNA(NA())", cells), .bool(true))
        // ISNUMBER / ISTEXT / ISLOGICAL / ISNONTEXT
        XCTAssertEqual(calc("ISNUMBER(A1)", cells), .bool(true))
        XCTAssertEqual(calc("ISNUMBER(B1)", cells), .bool(false))
        XCTAssertEqual(calc("ISNUMBER(\"5\")", cells), .bool(false), "chuỗi số không phải số")
        XCTAssertEqual(calc("ISNUMBER(D1)", cells), .bool(false), "lỗi → FALSE")
        XCTAssertEqual(calc("ISNUMBER(H1)", cells), .bool(false))
        XCTAssertEqual(calc("ISTEXT(B1)", cells), .bool(true))
        XCTAssertEqual(calc("ISTEXT(F1)", cells), .bool(true), "chuỗi \"5\" vẫn là văn bản")
        XCTAssertEqual(calc("ISTEXT(A1)", cells), .bool(false))
        XCTAssertEqual(calc("ISTEXT(D1)", cells), .bool(false))
        XCTAssertEqual(calc("ISLOGICAL(C1)", cells), .bool(true))
        XCTAssertEqual(calc("ISLOGICAL(1)", cells), .bool(false))
        XCTAssertEqual(calc("ISLOGICAL(D1)", cells), .bool(false))
        XCTAssertEqual(calc("ISNONTEXT(A1)", cells), .bool(true))
        XCTAssertEqual(calc("ISNONTEXT(B1)", cells), .bool(false))
        XCTAssertEqual(calc("ISNONTEXT(\"\")", cells), .bool(false))
        XCTAssertEqual(calc("ISNONTEXT(H1)", cells), .bool(true), "ô trống không phải văn bản")
        XCTAssertEqual(calc("ISNONTEXT(D1)", cells), .bool(true), "lỗi không phải văn bản")
        // ISREF
        XCTAssertEqual(calc("ISREF(A1)", cells), .bool(true))
        XCTAssertEqual(calc("ISREF(A1:B1)", cells), .bool(true))
        XCTAssertEqual(calc("ISREF(1)", cells), .bool(false))
        XCTAssertEqual(calc("ISREF(\"A1\")", cells), .bool(false))
        XCTAssertEqual(calc("ISREF(NA())", cells), .bool(false), "lỗi không phải tham chiếu")
        XCTAssertEqual(calc("ISREF(INDIRECT(\"A1\"))", cells), .bool(true))
        // TYPE: số 1, chuỗi 2, logic 4, lỗi 16, mảng/vùng nhiều ô 64
        XCTAssertEqual(calc("TYPE(A1)", cells), n(1))
        XCTAssertEqual(calc("TYPE(B1)", cells), n(2))
        XCTAssertEqual(calc("TYPE(C1)", cells), n(4))
        XCTAssertEqual(calc("TYPE(D1)", cells), n(16))
        XCTAssertEqual(calc("TYPE(H1)", cells), n(1), "ô trống → 1")
        XCTAssertEqual(calc("TYPE(A1:B1)", cells), n(64))
        XCTAssertEqual(calc("TYPE(\"x\")", cells), n(2))
        XCTAssertEqual(calc("TYPE(1/0)", cells), n(16), "lỗi → 16, không lan truyền")
        XCTAssertEqual(calc("TYPE({1,2})", cells), n(64))
        XCTAssertEqual(calc("TYPE({5})", cells), n(1))
        XCTAssertEqual(calc("TYPE()", cells), err("#VALUE!"))
        // N
        XCTAssertEqual(calc("N(A1)", cells), n(10))
        XCTAssertEqual(calc("N(B1)", cells), n(0), "chuỗi → 0 kể cả chuỗi số")
        XCTAssertEqual(calc("N(F1)", cells), n(0))
        XCTAssertEqual(calc("N(C1)", cells), n(1))
        XCTAssertEqual(calc("N(FALSE)", cells), n(0))
        XCTAssertEqual(calc("N(\"5\")", cells), n(0))
        XCTAssertEqual(calc("N(H1)", cells), n(0))
        XCTAssertEqual(calc("N(D1)", cells), err("#DIV/0!"), "lỗi lan truyền")
        XCTAssertEqual(calc("N(A1:B1)", cells), err("#VALUE!"), "vùng nhiều ô")
        XCTAssertEqual(calc("N()", cells), err("#VALUE!"))
    }

    func testInformationFunctionsImplicitIntersectionInCSE() {
        // Trong công thức mảng (CSE), position được đặt nên scalar() giao ngầm vùng theo
        // vị trí từng ô — kể cả khi ô giao nhau chứa #VALUE! thì IS* vẫn xét ô đó.
        // (Ngoài CSE, position = nil nên scalar() không giao ngầm: ISBLANK(A1:B1) → #VALUE!,
        // đã khóa ở testInformationFunctions.)
        let e = FormulaEngine()
        e.addSheet("Sheet1")
        e.timeZone = TimeZone(secondsFromGMT: 0)!
        e.setValue(n(10), sheet: "Sheet1", at: "A1")
        e.setFormula("1+\"a\"", sheet: "Sheet1", at: "B1") // B1 chứa #VALUE!
        e.setArrayFormula("ISBLANK(A1:B1)", sheet: "Sheet1", range: CellRange("D1:E1")!)
        e.recalculate()
        // D1 giao ngầm A1:B1 theo độ lệch: D1←A1=10 → FALSE; E1←B1=#VALUE! → FALSE (không ném)
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "D1"), .bool(false), "CSE D1←A1=10")
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "E1"), .bool(false), "CSE E1←B1 chứa #VALUE! → FALSE, không ném")
    }

    func testIsFormula() {
        let e = FormulaEngine()
        e.addSheet("Sheet1")
        e.timeZone = TimeZone(secondsFromGMT: 0)!
        e.setFormula("1+1", sheet: "Sheet1", at: "A1")
        e.setValue(n(5), sheet: "Sheet1", at: "A2")
        e.setFormula("\"\"", sheet: "Sheet1", at: "A3")
        func at(_ f: String) -> CellValue {
            e.setFormula(f, sheet: "Sheet1", at: "Z99")
            e.recalculate()
            return e.value(sheet: "Sheet1", at: "Z99")
        }
        XCTAssertEqual(at("ISFORMULA(A1)"), .bool(true))
        XCTAssertEqual(at("ISFORMULA(A2)"), .bool(false), "ô hằng")
        XCTAssertEqual(at("ISFORMULA(A3)"), .bool(true), "công thức trả chuỗi rỗng vẫn là công thức")
        XCTAssertEqual(at("ISFORMULA(A4)"), .bool(false), "ô trống")
        XCTAssertEqual(at("ISBLANK(A3)"), .bool(false), "công thức trả \"\" không phải trống")
        XCTAssertEqual(at("ISFORMULA(A1:A2)"), err("#VALUE!"), "vùng nhiều ô")
        XCTAssertEqual(at("ISFORMULA(1)"), err("#VALUE!"), "không phải tham chiếu")
        XCTAssertEqual(at("ISFORMULA(NA())"), err("#N/A"), "lỗi lan truyền")
        XCTAssertEqual(at("ISFORMULA()"), err("#VALUE!"))
    }

    // MARK: Toán làm tròn / số nguyên (M7 lát 47)

    func testMround() {
        XCTAssertEqual(calc("MROUND(1.3,0.2)"), n(1.4), "1.3/0.2 = 6.5 → 7 × 0.2 (không sai số nhị phân)")
        XCTAssertEqual(calc("MROUND(5,2)"), n(6), "giữa chừng ra xa 0")
        XCTAssertEqual(calc("MROUND(5.5,2)"), n(6))
        XCTAssertEqual(calc("MROUND(7,2)"), n(8))
        XCTAssertEqual(calc("MROUND(10,3)"), n(9))
        XCTAssertEqual(calc("MROUND(10.5,3)"), n(12))
        XCTAssertEqual(calc("MROUND(1.25,0.5)"), n(1.5))
        XCTAssertEqual(calc("MROUND(2.5,0.5)"), n(2.5), "đúng bội số giữ nguyên")
        XCTAssertEqual(calc("MROUND(0,3)"), n(0))
        XCTAssertEqual(calc("MROUND(10,0)"), n(0), "multiple = 0 → 0")
        XCTAssertEqual(calc("MROUND(-5,2)"), err("#NUM!"), "khác dấu")
        XCTAssertEqual(calc("MROUND(5,-2)"), err("#NUM!"), "khác dấu")
        XCTAssertEqual(calc("MROUND(\"x\",1)"), err("#VALUE!"))
        XCTAssertEqual(calc("MROUND(#N/A,1)"), err("#N/A"), "lỗi lan truyền")
        XCTAssertEqual(calc("MROUND(1)"), err("#VALUE!"), "thiếu đối số")
    }

    func testCeilingFloorLegacy() {
        XCTAssertEqual(calc("CEILING(2.5,1)"), n(3))
        XCTAssertEqual(calc("CEILING(2.4,1)"), n(3))
        XCTAssertEqual(calc("CEILING(7.6,2.5)"), n(10))
        XCTAssertEqual(calc("CEILING(7.5,2.5)"), n(7.5), "đúng bội số giữ nguyên")
        XCTAssertEqual(calc("CEILING(-2.5,-1)"), n(-3), "âm: ra xa 0")
        XCTAssertEqual(calc("CEILING(-2.4,-1)"), n(-3))
        XCTAssertEqual(calc("CEILING(2.5,-1)"), err("#NUM!"), "khác dấu")
        XCTAssertEqual(calc("CEILING(-2.5,1)"), err("#NUM!"), "khác dấu")
        XCTAssertEqual(calc("CEILING(2.5,0)"), n(0))
        XCTAssertEqual(calc("CEILING(0,1)"), n(0))
        XCTAssertEqual(calc("FLOOR(2.5,1)"), n(2))
        XCTAssertEqual(calc("FLOOR(2.9,1)"), n(2))
        XCTAssertEqual(calc("FLOOR(7.6,2.5)"), n(7.5))
        XCTAssertEqual(calc("FLOOR(-2.5,-1)"), n(-2), "âm: về phía 0")
        XCTAssertEqual(calc("FLOOR(-2.9,-1)"), n(-2))
        XCTAssertEqual(calc("FLOOR(2.5,-1)"), err("#NUM!"), "khác dấu")
        XCTAssertEqual(calc("FLOOR(-2.5,1)"), err("#NUM!"), "khác dấu")
        XCTAssertEqual(calc("FLOOR(2.5,0)"), n(0))
        XCTAssertEqual(calc("CEILING(\"x\",1)"), err("#VALUE!"))
        XCTAssertEqual(calc("FLOOR(#DIV/0!,1)"), err("#DIV/0!"), "lỗi lan truyền")
        XCTAssertEqual(calc("CEILING(1)"), err("#VALUE!"), "thiếu đối số")
    }

    func testCeilingFloorMath() {
        XCTAssertEqual(calc("CEILING.MATH(2.5)"), n(3), "mặc định significance = 1")
        XCTAssertEqual(calc("CEILING.MATH(2.5,1)"), n(3))
        XCTAssertEqual(calc("CEILING.MATH(7.6,2.5)"), n(10))
        XCTAssertEqual(calc("CEILING.MATH(-2.5,1)"), n(-2), "âm, mode mặc định → về phía 0")
        XCTAssertEqual(calc("CEILING.MATH(-2.5,1,1)"), n(-3), "âm, mode ≠ 0 → ra xa 0")
        XCTAssertEqual(calc("CEILING.MATH(2.5,-1)"), n(3), "significance lấy trị tuyệt đối")
        XCTAssertEqual(calc("CEILING.MATH(2.5,0)"), n(0))
        XCTAssertEqual(calc("CEILING.MATH(0,1)"), n(0))
        XCTAssertEqual(calc("FLOOR.MATH(2.5)"), n(2))
        XCTAssertEqual(calc("FLOOR.MATH(2.5,1)"), n(2))
        XCTAssertEqual(calc("FLOOR.MATH(7.6,2.5)"), n(7.5))
        XCTAssertEqual(calc("FLOOR.MATH(-2.5,1)"), n(-2), "âm, mode mặc định → về phía 0")
        XCTAssertEqual(calc("FLOOR.MATH(-2.5,1,1)"), n(-3), "âm, mode ≠ 0 → ra xa 0")
        XCTAssertEqual(calc("FLOOR.MATH(2.5,-1)"), n(2), "significance lấy trị tuyệt đối")
        XCTAssertEqual(calc("FLOOR.MATH(2.5,0)"), n(0))
        XCTAssertEqual(calc("CEILING.MATH(\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("FLOOR.MATH(#N/A)"), err("#N/A"), "lỗi lan truyền")
        XCTAssertEqual(calc("CEILING.MATH()"), err("#VALUE!"))
        XCTAssertEqual(calc("CEILING.MATH(1,1,1,1)"), err("#VALUE!"), "thừa đối số")
    }

    func testEvenOddSignQuotient() {
        XCTAssertEqual(calc("EVEN(1.5)"), n(2))
        XCTAssertEqual(calc("EVEN(3)"), n(4))
        XCTAssertEqual(calc("EVEN(2)"), n(2), "đã chẵn giữ nguyên")
        XCTAssertEqual(calc("EVEN(0)"), n(0))
        XCTAssertEqual(calc("EVEN(0.5)"), n(2))
        XCTAssertEqual(calc("EVEN(-1.5)"), n(-2))
        XCTAssertEqual(calc("EVEN(-3)"), n(-4))
        XCTAssertEqual(calc("ODD(1.5)"), n(3))
        XCTAssertEqual(calc("ODD(3)"), n(3), "đã lẻ giữ nguyên")
        XCTAssertEqual(calc("ODD(2)"), n(3))
        XCTAssertEqual(calc("ODD(0)"), n(1))
        XCTAssertEqual(calc("ODD(0.5)"), n(1))
        XCTAssertEqual(calc("ODD(-1.5)"), n(-3))
        XCTAssertEqual(calc("ODD(-2)"), n(-3))
        XCTAssertEqual(calc("SIGN(5)"), n(1))
        XCTAssertEqual(calc("SIGN(-5)"), n(-1))
        XCTAssertEqual(calc("SIGN(0)"), n(0))
        XCTAssertEqual(calc("SIGN(-0.001)"), n(-1))
        XCTAssertEqual(calc("QUOTIENT(5,2)"), n(2))
        XCTAssertEqual(calc("QUOTIENT(-5,2)"), n(-2), "cắt về 0")
        XCTAssertEqual(calc("QUOTIENT(5,-2)"), n(-2))
        XCTAssertEqual(calc("QUOTIENT(10,3)"), n(3))
        XCTAssertEqual(calc("QUOTIENT(0,5)"), n(0))
        XCTAssertEqual(calc("QUOTIENT(5,0)"), err("#DIV/0!"))
        XCTAssertEqual(calc("EVEN(\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("ODD(#N/A)"), err("#N/A"), "lỗi lan truyền")
        XCTAssertEqual(calc("SIGN()"), err("#VALUE!"))
        XCTAssertEqual(calc("QUOTIENT(5)"), err("#VALUE!"), "thiếu đối số")
    }

    // MARK: Toán tổ hợp (M7 lát 49)

    func testCombinFunctions() {
        // FACT (golden-batch13: FACT(5) = 120)
        XCTAssertEqual(calc("FACT(0)"), n(1))
        XCTAssertEqual(calc("FACT(1)"), n(1))
        XCTAssertEqual(calc("FACT(5)"), n(120))
        XCTAssertEqual(calc("FACT(5.9)"), n(120), "cắt về nguyên")
        numNear("FACT(170)", 7.257415615307999e306, accuracy: 1e292)
        XCTAssertEqual(calc("FACT(171)"), err("#NUM!"), "171! tràn Double")
        XCTAssertEqual(calc("FACT(-1)"), err("#NUM!"))
        XCTAssertEqual(calc("FACT(\"abc\")"), err("#VALUE!"))
        XCTAssertEqual(calc("FACT()"), err("#VALUE!"))
        // FACTDOUBLE (golden-batch1: 7 → 105, 8 → 384)
        XCTAssertEqual(calc("FACTDOUBLE(0)"), n(1))
        XCTAssertEqual(calc("FACTDOUBLE(1)"), n(1))
        XCTAssertEqual(calc("FACTDOUBLE(2)"), n(2))
        XCTAssertEqual(calc("FACTDOUBLE(5)"), n(15))
        XCTAssertEqual(calc("FACTDOUBLE(6)"), n(48))
        XCTAssertEqual(calc("FACTDOUBLE(7)"), n(105))
        XCTAssertEqual(calc("FACTDOUBLE(8)"), n(384))
        XCTAssertEqual(calc("FACTDOUBLE(-1)"), n(1))
        XCTAssertEqual(calc("FACTDOUBLE(-2)"), err("#NUM!"))
        numNear("FACTDOUBLE(170)", 1.0898143681335203e154, accuracy: 1e140)
        // COMBIN (golden-batch13: COMBIN(5,2) = 10)
        XCTAssertEqual(calc("COMBIN(5,2)"), n(10))
        XCTAssertEqual(calc("COMBIN(10,3)"), n(120))
        XCTAssertEqual(calc("COMBIN(5,0)"), n(1))
        XCTAssertEqual(calc("COMBIN(5,5)"), n(1))
        XCTAssertEqual(calc("COMBIN(5.9,2.9)"), n(10), "cắt về nguyên")
        XCTAssertEqual(calc("COMBIN(1030,2)"), n(529935))
        numNear("COMBIN(100,50)", 1.008913445455642e29, accuracy: 1e15)
        XCTAssertEqual(calc("COMBIN(5,6)"), err("#NUM!"))
        XCTAssertEqual(calc("COMBIN(-1,2)"), err("#NUM!"))
        XCTAssertEqual(calc("COMBIN(5,-1)"), err("#NUM!"))
        XCTAssertEqual(calc("COMBIN(1030,515)"), err("#NUM!"), "kết quả tràn Double")
        // COMBINA (golden-batch1: COMBINA(4,3) = 20)
        XCTAssertEqual(calc("COMBINA(10,3)"), n(220))
        XCTAssertEqual(calc("COMBINA(4,3)"), n(20))
        XCTAssertEqual(calc("COMBINA(5,10)"), n(1001), "số chọn được lớn hơn số loại")
        XCTAssertEqual(calc("COMBINA(0,0)"), n(1))
        XCTAssertEqual(calc("COMBINA(0,5)"), err("#NUM!"))
        XCTAssertEqual(calc("COMBINA(-1,2)"), err("#NUM!"))
        XCTAssertEqual(calc("COMBINA(2,-1)"), err("#NUM!"))
        // PERMUT / PERMUTATIONA
        XCTAssertEqual(calc("PERMUT(5,2)"), n(20))
        XCTAssertEqual(calc("PERMUT(10,3)"), n(720))
        XCTAssertEqual(calc("PERMUT(100,3)"), n(970200))
        XCTAssertEqual(calc("PERMUT(5,0)"), n(1))
        XCTAssertEqual(calc("PERMUT(5,5)"), n(120))
        XCTAssertEqual(calc("PERMUT(5,6)"), err("#NUM!"))
        XCTAssertEqual(calc("PERMUT(-1,2)"), err("#NUM!"))
        XCTAssertEqual(calc("PERMUTATIONA(10,3)"), n(1000))
        XCTAssertEqual(calc("PERMUTATIONA(5,2)"), n(25))
        XCTAssertEqual(calc("PERMUTATIONA(10,10)"), n(1e10))
        XCTAssertEqual(calc("PERMUTATIONA(0,0)"), n(1))
        XCTAssertEqual(calc("PERMUTATIONA(-1,2)"), err("#NUM!"))
        XCTAssertEqual(calc("PERMUTATIONA(2,-1)"), err("#NUM!"))
        // GCD / LCM (golden-batch1: GCD(12,18) = 6, LCM(4,6) = 12)
        XCTAssertEqual(calc("GCD(12,18)"), n(6))
        XCTAssertEqual(calc("GCD(12,18,24)"), n(6))
        XCTAssertEqual(calc("GCD(0,5)"), n(5))
        XCTAssertEqual(calc("GCD(0,0)"), n(0))
        XCTAssertEqual(calc("GCD(-12,18)"), n(6), "số âm lấy trị tuyệt đối")
        XCTAssertEqual(calc("GCD(5.9,2.9)"), n(1), "cắt về nguyên")
        XCTAssertEqual(calc("GCD(A1:A3)", data), n(10), "vùng A1:A3 = 10,20,30")
        XCTAssertEqual(calc("GCD(M1:M3)", data), n(5), "vùng 5,10,15")
        XCTAssertEqual(calc("GCD(P1:P3)", data), err("#N/A"), "lỗi trong vùng lan truyền")
        XCTAssertEqual(calc("GCD(\"abc\")"), err("#VALUE!"))
        XCTAssertEqual(calc("LCM(4,6)"), n(12))
        XCTAssertEqual(calc("LCM(4,6,10)"), n(60))
        XCTAssertEqual(calc("LCM(0,5)"), n(0))
        XCTAssertEqual(calc("LCM(-4,6)"), err("#NUM!"))
        XCTAssertEqual(calc("LCM(5.9,2.9)"), n(10))
        XCTAssertEqual(calc("LCM(A1:A2)", data), n(20), "vùng 10,20")
        // MULTINOMIAL (golden-batch1: (2,3,4) = 1260)
        XCTAssertEqual(calc("MULTINOMIAL(2,3)"), n(10))
        XCTAssertEqual(calc("MULTINOMIAL(1,1,1)"), n(6))
        XCTAssertEqual(calc("MULTINOMIAL(2,3,4)"), n(1260))
        XCTAssertEqual(calc("MULTINOMIAL(0,0)"), n(1))
        XCTAssertEqual(calc("MULTINOMIAL(2.9,3.9)"), n(10), "cắt về nguyên")
        XCTAssertEqual(calc("MULTINOMIAL(-1,2)"), err("#NUM!"))
        XCTAssertEqual(calc("MULTINOMIAL()"), err("#VALUE!"), "không có đối số")
    }

    func testSumSqFunctions() {
        // SUMSQ (golden-batch1: A1:A5 = 1..5 → 55; SUMSQ(1,2,3) = 14)
        let ab: [String: CellValue] = [
            "A1": n(1), "A2": n(2), "A3": n(3), "A4": n(4), "A5": n(5),
            "B1": n(10), "B2": n(20), "B3": n(30), "B4": n(40), "B5": n(50),
        ]
        XCTAssertEqual(calc("SUMSQ(A1:A5)", ab), n(55))
        XCTAssertEqual(calc("SUMSQ(1,2,3)"), n(14))
        XCTAssertEqual(calc("SUMSQ(3,4)"), n(25))
        XCTAssertEqual(calc("SUMSQ(3,4,5)"), n(50))
        XCTAssertEqual(calc("SUMSQ(\"3\")"), n(9), "chuỗi số trực tiếp được ép")
        XCTAssertEqual(calc("SUMSQ(TRUE)"), n(1), "logic trực tiếp được ép")
        XCTAssertEqual(calc("SUMSQ(M1:M6)", data), n(750), "chữ trong vùng bị bỏ qua: 5²+10²+15²+20²")
        XCTAssertEqual(calc("SUMSQ(Z1:Z3)"), n(0), "vùng rỗng → 0")
        XCTAssertEqual(calc("SUMSQ(P1:P3)", data), err("#N/A"), "lỗi trong vùng lan truyền")
        XCTAssertEqual(calc("SUMSQ(\"abc\")"), err("#VALUE!"))
        XCTAssertEqual(calc("SUMSQ()"), err("#VALUE!"), "không có đối số")
        XCTAssertEqual(calc("SUMSQ(1e200,1e200)"), err("#NUM!"), "tràn số")
        XCTAssertEqual(calc("SUMSQ({1,2,3})"), n(14), "hằng mảng")
        // SUMX2MY2 / SUMX2PY2 / SUMXMY2 (golden-batch1: −5445 / 5555 / 4455)
        XCTAssertEqual(calc("SUMX2MY2(A1:A5,B1:B5)", ab), n(-5445))
        XCTAssertEqual(calc("SUMX2PY2(A1:A5,B1:B5)", ab), n(5555))
        XCTAssertEqual(calc("SUMXMY2(A1:A5,B1:B5)", ab), n(4455))
        XCTAssertEqual(calc("SUMX2MY2({1,2,3},{4,5,6})"), n(-63))
        XCTAssertEqual(calc("SUMX2PY2({1,2,3},{4,5,6})"), n(91))
        XCTAssertEqual(calc("SUMXMY2({1,2,3},{4,5,6})"), n(27))
        XCTAssertEqual(calc("SUMX2MY2(3,2)"), n(5), "đối số vô hướng")
        XCTAssertEqual(calc("SUMX2MY2(A1:A3,B1:B2)", ab), err("#N/A"), "khác số lượng giá trị")
        XCTAssertEqual(calc("SUMX2MY2(1)"), err("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc("SUMX2MY2(1,2,3)"), err("#VALUE!"), "thừa đối số")
        XCTAssertEqual(calc("SUMX2MY2(\"a\",1)"), err("#VALUE!"), "chữ trực tiếp không ép được")
        XCTAssertEqual(calc("SUMX2MY2(P1:P3,N1:N3)", data), err("#N/A"), "lỗi trong vùng lan truyền")
        // Cặp có chữ trong vùng thì bỏ qua (B2 = "x" → chỉ còn 2 cặp)
        let mixed: [String: CellValue] = [
            "A1": n(1), "A2": n(2), "A3": n(3),
            "B1": n(10), "B2": s("x"), "B3": n(30),
        ]
        XCTAssertEqual(calc("SUMX2MY2(A1:A3,B1:B3)", mixed), n(-990))
        XCTAssertEqual(calc("SUMXMY2(A1:A3,B1:B3)", mixed), n(810))
    }

    func testTrigFunctions() {
        // Lượng giác ngược / xuôi (golden Excel 2016)
        numNear("ACOS(0.5)", 1.0471975511965976)
        XCTAssertEqual(calc("ACOS(1)"), n(0))
        numNear("ACOS(-1)", Double.pi)
        XCTAssertEqual(calc("ACOS(2)"), err("#NUM!"))
        numNear("ASIN(0.5)", 0.5235987755982988)
        numNear("ASIN(1)", Double.pi / 2)
        XCTAssertEqual(calc("ASIN(-2)"), err("#NUM!"))
        numNear("ATAN(1)", Double.pi / 4)
        XCTAssertEqual(calc("ATAN(0)"), n(0))
        numNear("ATAN2(1,1)", Double.pi / 4)
        numNear("ATAN2(-1,0)", Double.pi)
        numNear("ATAN2(0,1)", Double.pi / 2)
        XCTAssertEqual(calc("ATAN2(0,0)"), err("#DIV/0!"))
        XCTAssertEqual(calc("COS(0)"), n(1))
        numNear("COS(PI())", -1)
        numNear("SIN(PI()/2)", 1)
        numNear("TAN(PI()/4)", 1)
        XCTAssertEqual(calc("ACOSH(1)"), n(0))
        numNear("ACOSH(2)", 1.3169578969248168)
        XCTAssertEqual(calc("ACOSH(0)"), err("#NUM!"))
        XCTAssertEqual(calc("ASINH(0)"), n(0))
        numNear("ASINH(1)", 0.881373587019543)
        numNear("ATANH(0.5)", 0.5493061443340549)
        XCTAssertEqual(calc("ATANH(1)"), err("#NUM!"))
        XCTAssertEqual(calc("ATANH(-1)"), err("#NUM!"))
        XCTAssertEqual(calc("COSH(0)"), n(1))
        XCTAssertEqual(calc("SINH(0)"), n(0))
        numNear("TANH(1)", 0.7615941559557649)
        // Chuyển đổi góc + PI + SQRTPI
        XCTAssertEqual(calc("DEGREES(PI())"), n(180))
        numNear("DEGREES(1)", 57.29577951308232)
        numNear("RADIANS(180)", Double.pi)
        numNear("PI()", Double.pi)
        numNear("SQRTPI(1)", 1.772453850905516)
        numNear("SQRTPI(2)", 2.5066282746310002)
        XCTAssertEqual(calc("SQRTPI(0)"), n(0))
        XCTAssertEqual(calc("SQRTPI(-1)"), err("#NUM!"))
        // Sai số lượng đối số + lỗi lan truyền
        XCTAssertEqual(calc("ACOS()"), err("#VALUE!"))
        XCTAssertEqual(calc("COS(1,2)"), err("#VALUE!"))
        XCTAssertEqual(calc("PI(1)"), err("#VALUE!"))
        XCTAssertEqual(calc("ATAN2(1)"), err("#VALUE!"))
        XCTAssertEqual(calc("ACOS(\"a\")"), err("#VALUE!"))
        XCTAssertEqual(calc("ACOS(P2)", data), err("#N/A"), "lỗi lan truyền")
    }

    func testRomanArabic() {
        // ROMAN — ví dụ Microsoft Learn (499 qua 5 form)
        XCTAssertEqual(calc("ROMAN(499,0)"), s("CDXCIX"))
        XCTAssertEqual(calc("ROMAN(499,1)"), s("LDVLIV"))
        XCTAssertEqual(calc("ROMAN(499,2)"), s("XDIX"))
        XCTAssertEqual(calc("ROMAN(499,3)"), s("VDIV"))
        XCTAssertEqual(calc("ROMAN(499,4)"), s("ID"))
        XCTAssertEqual(calc("ROMAN(2026)"), s("MMXXVI"))
        XCTAssertEqual(calc("ROMAN(999,2)"), s("XMIX"))
        XCTAssertEqual(calc("ROMAN(999,3)"), s("VMIV"))
        XCTAssertEqual(calc("ROMAN(999,4)"), s("IM"))
        XCTAssertEqual(calc("ROMAN(0)"), s(""))
        XCTAssertEqual(calc("ROMAN(499.9)"), s("CDXCIX"), "cắt phần lẻ về 0")
        XCTAssertEqual(calc("ROMAN(4000)"), err("#VALUE!"))
        XCTAssertEqual(calc("ROMAN(-1)"), err("#VALUE!"))
        XCTAssertEqual(calc("ROMAN(499,5)"), err("#VALUE!"))
        XCTAssertEqual(calc("ROMAN(499,-1)"), err("#VALUE!"))
        XCTAssertEqual(calc("ROMAN(\"abc\")"), err("#VALUE!"))
        // ARABIC
        XCTAssertEqual(calc("ARABIC(\"MMXXVI\")"), n(2026))
        XCTAssertEqual(calc("ARABIC(\"CDXCIX\")"), n(499))
        XCTAssertEqual(calc("ARABIC(\"MCMXCIX\")"), n(1999))
        XCTAssertEqual(calc("ARABIC(\"IV\")"), n(4))
        XCTAssertEqual(calc("ARABIC(\"XL\")"), n(40))
        XCTAssertEqual(calc("ARABIC(\"VL\")"), n(45), "cặp trừ không chuẩn vẫn cộng/trừ theo vị trí")
        XCTAssertEqual(calc("ARABIC(\"mmxxvi\")"), n(2026), "không phân biệt hoa thường")
        XCTAssertEqual(calc("ARABIC(\"\")"), n(0))
        XCTAssertEqual(calc("ARABIC(\"ABC\")"), err("#VALUE!"))
        XCTAssertEqual(calc("ARABIC(\"M1X\")"), err("#VALUE!"))
    }

    /// E-3: định dạng số nâng cao của TEXT (giá trị khớp LibreOffice 24.2 trong bộ oracle, Excel cùng kết quả).
    func testTextAdvancedNumberFormats() {
        XCTAssertEqual(calc("TEXT(1234567,\"#,##0,\")"), s("1,235"), "dấu phẩy cuối chia 1000")
        XCTAssertEqual(calc("TEXT(1234567,\"0.0,,\")"), s("1.2"), "hai dấu phẩy cuối chia 10^6")
        XCTAssertEqual(calc("TEXT(12345.6789,\"0.00E+00\")"), s("1.23E+04"))
        XCTAssertEqual(calc("TEXT(0.000123,\"0.0E+0\")"), s("1.2E-4"))
        XCTAssertEqual(calc("TEXT(99999,\"0.0E+0\")"), s("1.0E+5"), "làm tròn đẩy định trị lên 10")
        XCTAssertEqual(calc("TEXT(0.5,\"# ?/?\")"), s(" 1/2"))
        XCTAssertEqual(calc("TEXT(1.25,\"# ?/4\")"), s("1 1/4"))
        XCTAssertEqual(calc("TEXT(1.5,\"[h]:mm\")"), s("36:00"), "giờ tích lũy vượt 24")
        XCTAssertEqual(calc("TEXT(2,\"[h]:mm\")"), s("48:00"))
    }
}
