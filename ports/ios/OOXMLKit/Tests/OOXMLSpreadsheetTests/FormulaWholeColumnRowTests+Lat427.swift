import XCTest
@testable import OOXMLSpreadsheet

// M7 lat 427: van ban/logic/toan vo huong tren tham chieu TOAN COT/TOAN
// HANG (B:B, 12:12) - guong lat 420 cung 122 ten tren truc tran x cau
// truc (tiep lat 426 mo truc toan cot/hang 71/515). Ham vo huong nang
// theo tung o cua cot/hang: CSE anh xa theo o (o dich hang i lay o cot
// hang i), INDEX/TAKE/FILTER lay phan tu, o trong trong cot tinh nhu
// Excel (o trong = 0 trong so hoc, bi bo qua trong GCD/LCM/CONCAT,
// TEXTJOIN TRUE bo qua). So ky vong tinh doc lap bang Python
// (lat427-expect.py, doi chieu cheo lat 420 khi cot suy ve 5 o dau),
// khong chep output engine. LO 24.2 rieng NOT RUN.
extension FormulaWholeColumnRowTests {

    /// So thuc voi dung sai tuong doi (lat 427).
    func nearAbs427(_ e: FormulaEngine, _ formula: String, _ expected: Double, _ msg: String, sheet: String = "KQ", at: String = "Z99") {
        let v = calc(e, formula, sheet: sheet, at: at)
        guard case .number(let d) = v else {
            XCTFail("PROBE \(msg) (lat 427): ky vong so \(expected), nhan \(v)")
            return
        }
        XCTAssertEqual(d, expected, accuracy: abs(expected) * 1e-9 + 1e-12, "PROBE \(msg) (lat 427)")
    }

    /// So luoi CSE voi dung sai tuong doi cho o so (lat 427).
    func nearGrid427(_ e: FormulaEngine, _ formula: String, _ range: String,
                     _ expected: [CellValue], _ msg: String, sheet: String = "KQ") {
        let got = cse(e, formula, range, sheet: sheet)
        XCTAssertEqual(got.count, expected.count, "PROBE \(msg) (lat 427): so o")
        for (i, pair) in zip(got, expected).enumerated() {
            if case .number(let d) = pair.0, case .number(let x) = pair.1 {
                XCTAssertEqual(d, x, accuracy: abs(x) * 1e-9 + 1e-12, "PROBE \(msg) (lat 427): o \(i)")
            } else {
                XCTAssertEqual(pair.0, pair.1, "PROBE \(msg) (lat 427): o \(i)")
            }
        }
    }

    /// Dung engine lat 427: fixture lat 426 cong cac cot/hang tu hang 1
    /// (de CSE anh xa thang hang 1..5): W = 10/20/30/40/50, X = 2/2/3/3/5,
    /// Q Chu, R SoChu, S Ma (S4 trong), T Ten a/a/b/b/c, U Mix
    /// 1/TRUE/loi DIV0/loi VALUE/4, V hon hop 5/15/"7"/25; hang 20
    /// A..E = 10..50, hang 21 A..E = a/a/b/b/c.
    func make427Engine() -> FormulaEngine {
        let e = make426Engine()
        for (i, v) in [10.0, 20, 30, 40, 50].enumerated() {
            e.setValue(.number(v), sheet: "Data", at: "W\(i + 1)")
            e.setValue(.number(v), sheet: "Data", at: "\(Character(UnicodeScalar(65 + i)!))20")
        }
        for (i, v) in [2.0, 2, 3, 3, 5].enumerated() {
            e.setValue(.number(v), sheet: "Data", at: "X\(i + 1)")
        }
        let chu = ["  Ha Noi  ", "hELLO wORLD", "Xin chào", "a\u{7}b", "AbC"]
        let sochu = ["0012.50", "-3.5", " 42 ", "7%", "0"]
        let ma = ["a,b,c", "x;y", "p.q", "", "z"]
        let ten = ["a", "a", "b", "b", "c"]
        for i in 0..<5 {
            e.setValue(.string(chu[i]), sheet: "Data", at: "Q\(i + 1)")
            e.setValue(.string(sochu[i]), sheet: "Data", at: "R\(i + 1)")
            if !ma[i].isEmpty { e.setValue(.string(ma[i]), sheet: "Data", at: "S\(i + 1)") }
            e.setValue(.string(ten[i]), sheet: "Data", at: "T\(i + 1)")
            e.setValue(.string(ten[i]), sheet: "Data", at: "\(Character(UnicodeScalar(65 + i)!))21")
        }
        e.setValue(.number(1), sheet: "Data", at: "U1")
        e.setValue(.bool(true), sheet: "Data", at: "U2")
        e.setFormula("=1/0", sheet: "Data", at: "U3")
        e.setFormula("=\"x\"+0", sheet: "Data", at: "U4")
        e.setValue(.number(4), sheet: "Data", at: "U5")
        e.setValue(.number(5), sheet: "Data", at: "V1")
        e.setValue(.number(15), sheet: "Data", at: "V2")
        e.setValue(.string("7"), sheet: "Data", at: "V3")
        e.setValue(.number(25), sheet: "Data", at: "V4")
        e.recalculate()
        return e
    }

    func testTextLogicMathOnWholeColumnsRows() throws {
        let e = make427Engine()

        // --- Van ban tren toan cot Q/R/S/T ---
        XCTAssertEqual(cse(e, "=LEN(Data!Q:Q)", "AA1:AA5"), [.number(10), .number(11), .number(8), .number(3), .number(3)], "PROBE CSE LEN toan cot Chu (lat 427)")
        XCTAssertEqual(cse(e, "=LENB(Data!Q:Q)", "AA1:AA5"), [.number(10), .number(11), .number(8), .number(3), .number(3)], "PROBE CSE LENB toan cot Chu nhu LEN (lat 427)")
        XCTAssertEqual(calc(e, "=SUM(LEN(Data!Q:Q&\"\"))"), .number(35), "PROBE SUM LEN toan cot Chu qua &, o trong len 0 (lat 427)")
        XCTAssertEqual(calc(e, "=LEN(INDEX(Data!Q:Q,3))"), .number(8), "PROBE LEN INDEX toan cot (lat 427)")
        XCTAssertEqual(cse(e, "=UPPER(Data!Q:Q)", "AA1:AA5"), [.string("  HA NOI  "), .string("HELLO WORLD"), .string("XIN CHÀO"), .string("A\u{7}B"), .string("ABC")], "PROBE CSE UPPER toan cot Chu (lat 427)")
        XCTAssertEqual(cse(e, "=LOWER(Data!Q:Q)", "AA1:AA5"), [.string("  ha noi  "), .string("hello world"), .string("xin chào"), .string("a\u{7}b"), .string("abc")], "PROBE CSE LOWER toan cot Chu (lat 427)")
        XCTAssertEqual(cse(e, "=PROPER(Data!Q:Q)", "AA1:AA5"), [.string("  Ha Noi  "), .string("Hello World"), .string("Xin Chào"), .string("A\u{7}B"), .string("Abc")], "PROBE CSE PROPER toan cot Chu (lat 427)")
        XCTAssertEqual(calc(e, "=TRIM(INDEX(Data!Q:Q,1))"), .string("Ha Noi"), "PROBE TRIM INDEX toan cot (lat 427)")
        XCTAssertEqual(cse(e, "=TRIM(Data!Q:Q)", "AA1:AA5"), [.string("Ha Noi"), .string("hELLO wORLD"), .string("Xin chào"), .string("a\u{7}b"), .string("AbC")], "PROBE CSE TRIM toan cot Chu (lat 427)")
        XCTAssertEqual(cse(e, "=CLEAN(Data!Q:Q)", "AA1:AA5"), [.string("  Ha Noi  "), .string("hELLO wORLD"), .string("Xin chào"), .string("ab"), .string("AbC")], "PROBE CSE CLEAN toan cot Chu bo dieu khien (lat 427)")
        XCTAssertEqual(cse(e, "=LEFT(Data!Q:Q,2)", "AA1:AA5"), [.string("  "), .string("hE"), .string("Xi"), .string("a\u{7}"), .string("Ab")], "PROBE CSE LEFT toan cot Chu (lat 427)")
        XCTAssertEqual(cse(e, "=LEFTB(Data!Q:Q,2)", "AA1:AA5"), [.string("  "), .string("hE"), .string("Xi"), .string("a\u{7}"), .string("Ab")], "PROBE CSE LEFTB toan cot Chu nhu LEFT (lat 427)")
        XCTAssertEqual(cse(e, "=RIGHT(Data!Q:Q,2)", "AA1:AA5"), [.string("  "), .string("LD"), .string("ào"), .string("\u{7}b"), .string("bC")], "PROBE CSE RIGHT toan cot Chu (lat 427)")
        XCTAssertEqual(cse(e, "=RIGHTB(Data!Q:Q,2)", "AA1:AA5"), [.string("  "), .string("LD"), .string("ào"), .string("\u{7}b"), .string("bC")], "PROBE CSE RIGHTB toan cot Chu nhu RIGHT (lat 427)")
        XCTAssertEqual(cse(e, "=MID(Data!Q:Q,2,3)", "AA1:AA5"), [.string(" Ha"), .string("ELL"), .string("in "), .string("\u{7}b"), .string("bC")], "PROBE CSE MID toan cot Chu (lat 427)")
        XCTAssertEqual(cse(e, "=MIDB(Data!Q:Q,2,3)", "AA1:AA5"), [.string(" Ha"), .string("ELL"), .string("in "), .string("\u{7}b"), .string("bC")], "PROBE CSE MIDB toan cot Chu nhu MID (lat 427)")
        XCTAssertEqual(calc(e, "=LEFT(INDEX(Data!Q:Q,3),3)"), .string("Xin"), "PROBE LEFT INDEX toan cot (lat 427)")
        XCTAssertEqual(cse(e, "=LEFT(Data!W:W&\"\",Data!X:X-1)", "AA1:AA5"), [.string("1"), .string("2"), .string("30"), .string("40"), .string("50")], "PROBE CSE LEFT toan cot so ky tu cot X (lat 427)")
        XCTAssertEqual(calc(e, "=FIND(\"o\",INDEX(Data!Q:Q,1))"), .number(7), "PROBE FIND INDEX toan cot (lat 427)")
        XCTAssertEqual(calc(e, "=FINDB(\"o\",INDEX(Data!Q:Q,1))"), .number(7), "PROBE FINDB INDEX toan cot (lat 427)")
        XCTAssertEqual(calc(e, "=SEARCH(\"O\",INDEX(Data!Q:Q,1))"), .number(7), "PROBE SEARCH INDEX toan cot khong phan biet hoa (lat 427)")
        XCTAssertEqual(calc(e, "=SEARCHB(\"O\",INDEX(Data!Q:Q,1))"), .number(7), "PROBE SEARCHB INDEX toan cot (lat 427)")
        XCTAssertEqual(calc(e, "=FIND(\"z\",INDEX(Data!Q:Q,1))"), .error("#VALUE!"), "PROBE FIND khong co VALUE toan cot (lat 427)")
        XCTAssertEqual(cse(e, "=SEARCH(\"a\",Data!T:T)", "AA1:AA5"), [.number(1), .number(1), .error("#VALUE!"), .error("#VALUE!"), .error("#VALUE!")], "PROBE CSE SEARCH toan cot Ten (lat 427)")
        XCTAssertEqual(cse(e, "=SUBSTITUTE(Data!T:T,\"a\",\"z\")", "AA1:AA5"), [.string("z"), .string("z"), .string("b"), .string("b"), .string("c")], "PROBE CSE SUBSTITUTE toan cot Ten (lat 427)")
        XCTAssertEqual(calc(e, "=SUBSTITUTE(INDEX(Data!S:S,1),\",\",\";\")"), .string("a;b;c"), "PROBE SUBSTITUTE INDEX toan cot Ma (lat 427)")
        XCTAssertEqual(calc(e, "=REPLACE(INDEX(Data!Q:Q,5),2,1,\"x\")"), .string("AxC"), "PROBE REPLACE INDEX toan cot (lat 427)")
        XCTAssertEqual(calc(e, "=REPLACEB(INDEX(Data!Q:Q,5),2,1,\"x\")"), .string("AxC"), "PROBE REPLACEB INDEX toan cot (lat 427)")
        XCTAssertEqual(cse(e, "=REPT(Data!T:T,2)", "AA1:AA5"), [.string("aa"), .string("aa"), .string("bb"), .string("bb"), .string("cc")], "PROBE CSE REPT toan cot Ten (lat 427)")
        XCTAssertEqual(calc(e, "=REPT(INDEX(Data!T:T,1),3)"), .string("aaa"), "PROBE REPT INDEX toan cot (lat 427)")
        XCTAssertEqual(cse(e, "=EXACT(Data!T:T,Data!T:T)", "AA1:AA5"), [.bool(true), .bool(true), .bool(true), .bool(true), .bool(true)], "PROBE CSE EXACT toan cot voi chinh no (lat 427)")
        XCTAssertEqual(cse(e, "=EXACT(TAKE(Data!T:T,5),TAKE(Data!T:T,3))", "AA1:AA5"), [.bool(true), .bool(true), .bool(true), .error("#N/A"), .error("#N/A")], "PROBE CSE EXACT hai doan cot lech kich thuoc dem NA (lat 427)")
        XCTAssertEqual(cse(e, "=VALUE(Data!R:R)", "AA1:AA5"), [.number(12.5), .number(-3.5), .number(42), .number(0.07), .number(0)], "PROBE CSE VALUE toan cot SoChu (lat 427)")
        XCTAssertEqual(calc(e, "=VALUE(INDEX(Data!V:V,3))"), .number(7), "PROBE VALUE INDEX toan cot hon hop chu 7 (lat 427)")
        XCTAssertEqual(cse(e, "=NUMBERVALUE(Data!R:R&\"\")", "AA1:AA5"), [.number(12.5), .number(-3.5), .number(42), .number(0.07), .number(0)], "PROBE CSE NUMBERVALUE toan cot SoChu (lat 427)")
        nearAbs427(e, "=NUMBERVALUE(INDEX(Data!R:R,1),\".\",\",\")", 12.5, "NUMBERVALUE INDEX toan cot mot o")
        XCTAssertEqual(cse(e, "=TEXT(Data!W:W,\"0.0\")", "AA1:AA5"), [.string("10.0"), .string("20.0"), .string("30.0"), .string("40.0"), .string("50.0")], "PROBE CSE TEXT toan cot W (lat 427)")
        XCTAssertEqual(cse(e, "=TEXT(Data!X:X/100,\"0%\")", "AA1:AA5"), [.string("2%"), .string("2%"), .string("3%"), .string("3%"), .string("5%")], "PROBE CSE TEXT phan tram cot X (lat 427)")
        XCTAssertEqual(calc(e, "=TEXT(INDEX(Data!W:W,3),\"00\")"), .string("30"), "PROBE TEXT INDEX toan cot mot o (lat 427)")
        XCTAssertEqual(cse(e, "=TEXT(Data!W:W*100,\"#,##0\")", "AA1:AA5"), [.string("1,000"), .string("2,000"), .string("3,000"), .string("4,000"), .string("5,000")], "PROBE CSE TEXT ngan toan cot W (lat 427)")
        XCTAssertEqual(cse(e, "=TEXT(Data!Q:Q,\"0\")", "AA1:AA5"), [.string("  Ha Noi  "), .string("hELLO wORLD"), .string("Xin chào"), .string("a\u{7}b"), .string("AbC")], "PROBE CSE TEXT toan cot Chu chu giu nguyen (lat 427)")
        XCTAssertEqual(cse(e, "=N(Data!V:V)", "AA1:AA4"), [.number(5), .number(15), .number(0), .number(25)], "PROBE CSE N toan cot hon hop chu thanh 0 (lat 427)")
        XCTAssertEqual(calc(e, "=N(INDEX(Data!U:U,2))"), .number(1), "PROBE N INDEX toan cot Mix logic TRUE thanh 1 (lat 427)")
        XCTAssertEqual(cse(e, "=T(Data!V:V)", "AA1:AA4"), [.string(""), .string(""), .string("7"), .string("")], "PROBE CSE T toan cot hon hop so thanh rong (lat 427)")
        XCTAssertEqual(calc(e, "=T(INDEX(Data!Q:Q,5))"), .string("AbC"), "PROBE T INDEX toan cot (lat 427)")
        XCTAssertEqual(cse(e, "=CHAR(Data!W:W+55)", "AA1:AA5"), [.string("A"), .string("K"), .string("U"), .string("_"), .string("i")], "PROBE CSE CHAR toan cot W cong 55 (lat 427)")
        XCTAssertEqual(calc(e, "=CHAR(INDEX(Data!W:W,1)+55)"), .string("A"), "PROBE CHAR INDEX toan cot (lat 427)")
        XCTAssertEqual(cse(e, "=CODE(Data!T:T)", "AA1:AA5"), [.number(97), .number(97), .number(98), .number(98), .number(99)], "PROBE CSE CODE toan cot Ten (lat 427)")
        XCTAssertEqual(cse(e, "=UNICODE(Data!T:T)", "AA1:AA5"), [.number(97), .number(97), .number(98), .number(98), .number(99)], "PROBE CSE UNICODE toan cot Ten (lat 427)")
        XCTAssertEqual(calc(e, "=UNICODE(INDEX(Data!Q:Q,3))"), .number(88), "PROBE UNICODE INDEX toan cot X (lat 427)")
        XCTAssertEqual(cse(e, "=UNICHAR(Data!W:W+55)", "AA1:AA5"), [.string("A"), .string("K"), .string("U"), .string("_"), .string("i")], "PROBE CSE UNICHAR toan cot W (lat 427)")
        XCTAssertEqual(cse(e, "=FIXED(Data!W:W/7,1)", "AA1:AA5"), [.string("1.4"), .string("2.9"), .string("4.3"), .string("5.7"), .string("7.1")], "PROBE CSE FIXED toan cot W (lat 427)")
        XCTAssertEqual(calc(e, "=FIXED(INDEX(Data!W:W,3),2)"), .string("30.00"), "PROBE FIXED INDEX toan cot (lat 427)")
        XCTAssertEqual(calc(e, "=FIXED(INDEX(Data!W:W,3)*50,0,TRUE)"), .string("1500"), "PROBE FIXED INDEX toan cot khong dau phay (lat 427)")
        XCTAssertEqual(calc(e, "=DOLLAR(INDEX(Data!W:W,3))"), .string("$30.00"), "PROBE DOLLAR INDEX toan cot (lat 427)")
        XCTAssertEqual(cse(e, "=DOLLAR(Data!W:W/7,1)", "AA1:AA5"), [.string("$1.4"), .string("$2.9"), .string("$4.3"), .string("$5.7"), .string("$7.1")], "PROBE CSE DOLLAR toan cot W (lat 427)")
        XCTAssertEqual(calc(e, "=DOLLAR(INDEX(Data!R:R,2))"), .string("($3.50)"), "PROBE DOLLAR INDEX toan cot am ngoac (lat 427)")
        XCTAssertEqual(cse(e, "=TEXTBEFORE(TAKE(Data!S:S,5),\",\")", "AA1:AA5"), [.string("a"), .error("#N/A"), .error("#N/A"), .error("#N/A"), .error("#N/A")], "PROBE CSE TEXTBEFORE doan cot Ma NA ke ca o trong (lat 427)")
        XCTAssertEqual(cse(e, "=TEXTBEFORE(TAKE(Data!S:S,5),\",\",1,0,0,\"x\")", "AA1:AA5"), [.string("a"), .string("x"), .string("x"), .string("x"), .string("x")], "PROBE CSE TEXTBEFORE doan cot Ma thay the (lat 427)")
        XCTAssertEqual(cse(e, "=TEXTAFTER(TAKE(Data!S:S,5),\",\",1,0,0,\"x\")", "AA1:AA5"), [.string("b,c"), .string("x"), .string("x"), .string("x"), .string("x")], "PROBE CSE TEXTAFTER doan cot Ma thay the (lat 427)")
        XCTAssertEqual(cse(e, "=TEXTAFTER(TAKE(Data!S:S,5),\",\",2,0,0,\"x\")", "AA1:AA5"), [.string("c"), .string("x"), .string("x"), .string("x"), .string("x")], "PROBE CSE TEXTAFTER doan cot Ma lan hai (lat 427)")
        XCTAssertEqual(cse(e, "=TEXTAFTER(TAKE(Data!S:S,5),\",\",-1,0,0,\"x\")", "AA1:AA5"), [.string("c"), .string("x"), .string("x"), .string("x"), .string("x")], "PROBE CSE TEXTAFTER doan cot Ma lan cuoi (lat 427)")
        XCTAssertEqual(calc(e, "=CONCAT(Data!T:T)"), .string("aabbc"), "PROBE CONCAT toan cot Ten o trong khong dong gop (lat 427)")
        XCTAssertEqual(calc(e, "=CONCAT(Data!W:W&\"\")"), .string("1020304050"), "PROBE CONCAT toan cot W qua & (lat 427)")
        XCTAssertEqual(calc(e, "=CONCATENATE(INDEX(Data!T:T,1),INDEX(Data!T:T,3),INDEX(Data!W:W,3))"), .string("ab30"), "PROBE CONCATENATE INDEX toan cot (lat 427)")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\"-\",TRUE,Data!T:T)"), .string("a-a-b-b-c"), "PROBE TEXTJOIN toan cot Ten (lat 427)")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\",\",TRUE,Data!S:S)"), .string("a,b,c,x;y,p.q,z"), "PROBE TEXTJOIN toan cot Ma bo o trong (lat 427)")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\"-\",FALSE,TAKE(Data!S:S,5))"), .string("a,b,c-x;y-p.q--z"), "PROBE TEXTJOIN doan cot Ma giu o trong (lat 427)")
        XCTAssertEqual(cse(e, "=TEXTSPLIT(INDEX(Data!S:S,1),\",\")", "AA1:AC1"), [.string("a"), .string("b"), .string("c")], "PROBE CSE TEXTSPLIT INDEX toan cot Ma ngang (lat 427)")
        XCTAssertEqual(cse(e, "=TEXTSPLIT(TEXTJOIN(\",\",TRUE,Data!S:S),\",\")", "AA1:AF1"), [.string("a"), .string("b"), .string("c"), .string("x;y"), .string("p.q"), .string("z")], "PROBE CSE TEXTSPLIT TEXTJOIN toan cot Ma (lat 427)")
        XCTAssertEqual(cse(e, "=Data!T:T&\"!\"", "AA1:AA5"), [.string("a!"), .string("a!"), .string("b!"), .string("b!"), .string("c!")], "PROBE CSE noi chuoi toan cot Ten (lat 427)")
        XCTAssertEqual(calc(e, "=SUM(LEN(Data!W:W&\"\"))"), .number(10), "PROBE SUM LEN toan cot W qua & (lat 427)")

    }

    func testLogicInfoOnWholeColumnsRows() throws {
        let e = make427Engine()

        // --- Logic/thong tin tren toan cot ---
        XCTAssertEqual(cse(e, "=IF(Data!W:W>25,Data!W:W,0)", "AA1:AA5"), [.number(0), .number(0), .number(30), .number(40), .number(50)], "PROBE CSE IF toan cot W (lat 427)")
        XCTAssertEqual(calc(e, "=IF(INDEX(Data!W:W,3)>25,\"lon\",\"nho\")"), .string("lon"), "PROBE IF INDEX toan cot (lat 427)")
        XCTAssertEqual(cse(e, "=IFS(Data!W:W>=40,\"cao\",Data!W:W>=20,\"vua\",TRUE,\"thap\")", "AA1:AA5"), [.string("thap"), .string("vua"), .string("vua"), .string("cao"), .string("cao")], "PROBE CSE IFS toan cot W (lat 427)")
        XCTAssertEqual(cse(e, "=SWITCH(Data!T:T,\"a\",1,\"b\",2,0)", "AA1:AA5"), [.number(1), .number(1), .number(2), .number(2), .number(0)], "PROBE CSE SWITCH toan cot Ten (lat 427)")
        XCTAssertEqual(calc(e, "=AND(TAKE(Data!W:W,5)>5)"), .bool(true), "PROBE AND doan cot W tat ca lon 5 (lat 427)")
        XCTAssertEqual(calc(e, "=AND(Data!W:W>5)"), .bool(false), "PROBE AND toan cot W o trong tinh 0 nen FALSE nhu Excel (lat 427)")
        XCTAssertEqual(calc(e, "=AND(TAKE(Data!W:W,5)>25)"), .bool(false), "PROBE AND doan cot W khong tat ca lon 25 (lat 427)")
        XCTAssertEqual(calc(e, "=OR(Data!W:W>45)"), .bool(true), "PROBE OR toan cot W co lon 45 (lat 427)")
        XCTAssertEqual(calc(e, "=OR(Data!W:W>60)"), .bool(false), "PROBE OR toan cot W khong lon 60 (lat 427)")
        XCTAssertEqual(calc(e, "=XOR(INDEX(Data!W:W,5)>45,INDEX(Data!W:W,1)>15)"), .bool(true), "PROBE XOR INDEX toan cot mot dung mot sai (lat 427)")
        XCTAssertEqual(calc(e, "=XOR(INDEX(Data!W:W,5)>45,INDEX(Data!W:W,1)>5)"), .bool(false), "PROBE XOR INDEX toan cot hai TRUE thanh FALSE (lat 427)")
        XCTAssertEqual(cse(e, "=NOT(Data!W:W>25)", "AA1:AA5"), [.bool(true), .bool(true), .bool(false), .bool(false), .bool(false)], "PROBE CSE NOT toan cot W (lat 427)")
        XCTAssertEqual(calc(e, "=NOT(INDEX(Data!W:W,1)>5)"), .bool(false), "PROBE NOT INDEX toan cot (lat 427)")
        XCTAssertEqual(cse(e, "=ISNUMBER(Data!V:V)", "AA1:AA4"), [.bool(true), .bool(true), .bool(false), .bool(true)], "PROBE CSE ISNUMBER toan cot hon hop (lat 427)")
        XCTAssertEqual(cse(e, "=ISTEXT(Data!V:V)", "AA1:AA4"), [.bool(false), .bool(false), .bool(true), .bool(false)], "PROBE CSE ISTEXT toan cot hon hop (lat 427)")
        XCTAssertEqual(cse(e, "=ISBLANK(TAKE(Data!S:S,5))", "AA1:AA5"), [.bool(false), .bool(false), .bool(false), .bool(true), .bool(false)], "PROBE CSE ISBLANK doan cot Ma o trong that TRUE (lat 427)")
        XCTAssertEqual(calc(e, "=SUMPRODUCT(--ISNUMBER(Data!W:W))"), .number(5), "PROBE SUMPRODUCT ISNUMBER toan cot W (lat 427)")
        XCTAssertEqual(cse(e, "=ISERROR(Data!U:U)", "AA1:AA5"), [.bool(false), .bool(false), .bool(true), .bool(true), .bool(false)], "PROBE CSE ISERROR toan cot Mix loi (lat 427)")
        XCTAssertEqual(cse(e, "=ISERR(Data!U:U)", "AA1:AA5"), [.bool(false), .bool(false), .bool(true), .bool(true), .bool(false)], "PROBE CSE ISERR toan cot Mix loi (lat 427)")
        XCTAssertEqual(cse(e, "=ISNA(Data!U:U)", "AA1:AA5"), [.bool(false), .bool(false), .bool(false), .bool(false), .bool(false)], "PROBE CSE ISNA toan cot Mix loi khong NA (lat 427)")
        XCTAssertEqual(calc(e, "=ISNA(MATCH(99,Data!W:W,0))"), .bool(true), "PROBE ISNA MATCH toan cot khong co (lat 427)")
        XCTAssertEqual(cse(e, "=ISLOGICAL(Data!U:U)", "AA1:AA5"), [.bool(false), .bool(true), .bool(false), .bool(false), .bool(false)], "PROBE CSE ISLOGICAL toan cot Mix (lat 427)")
        XCTAssertEqual(cse(e, "=ISNONTEXT(Data!V:V)", "AA1:AA4"), [.bool(true), .bool(true), .bool(false), .bool(true)], "PROBE CSE ISNONTEXT toan cot hon hop (lat 427)")
        XCTAssertEqual(cse(e, "=ISEVEN(Data!W:W)", "AA1:AA5"), [.bool(true), .bool(true), .bool(true), .bool(true), .bool(true)], "PROBE CSE ISEVEN toan cot W chan (lat 427)")
        XCTAssertEqual(cse(e, "=ISODD(Data!X:X)", "AA1:AA5"), [.bool(false), .bool(false), .bool(true), .bool(true), .bool(true)], "PROBE CSE ISODD toan cot X (lat 427)")
        XCTAssertEqual(calc(e, "=TYPE(INDEX(Data!W:W,3))"), .number(1), "PROBE TYPE INDEX toan cot so (lat 427)")
        XCTAssertEqual(calc(e, "=TYPE(INDEX(Data!T:T,1))"), .number(2), "PROBE TYPE INDEX toan cot chu (lat 427)")
        XCTAssertEqual(calc(e, "=TYPE(TAKE(Data!W:W,5))"), .number(64), "PROBE TYPE doan cot mang 64 (lat 427)")
        XCTAssertEqual(calc(e, "=ERROR.TYPE(INDEX(Data!U:U,3))"), .number(2), "PROBE ERROR.TYPE INDEX toan cot DIV0 (lat 427)")
        XCTAssertEqual(calc(e, "=ERROR.TYPE(INDEX(Data!U:U,4))"), .number(3), "PROBE ERROR.TYPE INDEX toan cot VALUE (lat 427)")
        XCTAssertEqual(calc(e, "=ERROR.TYPE(NA())"), .number(7), "PROBE ERROR.TYPE NA doi chung toan cot (lat 427)")
        XCTAssertEqual(cse(e, "=IFERROR(Data!U:U+0,0)", "AA1:AA5"), [.number(1), .number(1), .number(0), .number(0), .number(4)], "PROBE CSE IFERROR toan cot Mix loi (lat 427)")
        XCTAssertEqual(calc(e, "=IFERROR(INDEX(Data!U:U,3),\"loi\")"), .string("loi"), "PROBE IFERROR INDEX toan cot loi (lat 427)")
        XCTAssertEqual(cse(e, "=IFNA(Data!U:U+0,0)", "AA1:AA5"), [.number(1), .number(1), .error("#DIV/0!"), .error("#VALUE!"), .number(4)], "PROBE CSE IFNA toan cot Mix khong NA giu loi (lat 427)")
        XCTAssertEqual(calc(e, "=IFNA(MATCH(99,Data!W:W,0),-1)"), .number(-1), "PROBE IFNA MATCH toan cot khong co (lat 427)")
        XCTAssertEqual(calc(e, "=IF(TRUE(),INDEX(Data!W:W,5),0)"), .number(50), "PROBE TRUE INDEX toan cot (lat 427)")
        XCTAssertEqual(calc(e, "=IF(FALSE(),0,INDEX(Data!W:W,1))"), .number(10), "PROBE FALSE INDEX toan cot (lat 427)")
        XCTAssertEqual(calc(e, "=IFNA(NA(),INDEX(Data!W:W,2))"), .number(20), "PROBE NA IFNA INDEX toan cot (lat 427)")
        XCTAssertEqual(calc(e, "=LET(s,Data!W:W,SUM(FILTER(s,s<>\"\"))+INDEX(s,5))"), .number(200), "PROBE LET toan cot W (lat 427)")
        XCTAssertEqual(calc(e, "=LET(t,Data!T:T,CONCAT(t))"), .string("aabbc"), "PROBE LET toan cot Ten CONCAT (lat 427)")
        XCTAssertEqual(calc(e, "=SUMPRODUCT(--(Data!W:W>25))"), .number(3), "PROBE SUMPRODUCT so sanh toan cot (lat 427)")
        XCTAssertEqual(cse(e, "=Data!W:W>25", "AA1:AA5"), [.bool(false), .bool(false), .bool(true), .bool(true), .bool(true)], "PROBE CSE so sanh toan cot W (lat 427)")
        XCTAssertEqual(cse(e, "=Data!W:W%", "AA1:AA5"), [.number(0.1), .number(0.2), .number(0.3), .number(0.4), .number(0.5)], "PROBE CSE phan tram toan cot W (lat 427)")

    }

    func testMathOnWholeColumnsRows() throws {
        let e = make427Engine()

        // --- Toan vo huong tren toan cot W/X ---
        XCTAssertEqual(calc(e, "=@Data!W:W", sheet: "Data", at: "H3"), .number(30), "PROBE giao ngam @ toan cot cung hang (lat 427)")
        XCTAssertEqual(calc(e, "=ABS(@Data!W:W)", sheet: "Data", at: "H3"), .number(30), "PROBE ABS giao ngam @ toan cot (lat 427)")
        XCTAssertEqual(calc(e, "=@Data!W:W", sheet: "Data", at: "H8"), .number(0), "PROBE giao ngam @ toan cot hang trong ra 0 nhu Excel (lat 427)")
        XCTAssertEqual(cse(e, "=ABS(Data!W:W-35)", "AA1:AA5"), [.number(25), .number(15), .number(5), .number(5), .number(15)], "PROBE CSE ABS toan cot W tru 35 (lat 427)")
        XCTAssertEqual(cse(e, "=ABS(Data!W:W)", "AA1:AA7"), [.number(10), .number(20), .number(30), .number(40), .number(50), .number(0), .number(0)], "PROBE CSE ABS toan cot W ke ca o trong thanh 0 (lat 427)")
        XCTAssertEqual(calc(e, "=ABS(INDEX(Data!R:R,2)+0)"), .number(3.5), "PROBE ABS INDEX toan cot SoChu am (lat 427)")
        XCTAssertEqual(cse(e, "=SIGN(Data!W:W-30)", "AA1:AA5"), [.number(-1), .number(-1), .number(0), .number(1), .number(1)], "PROBE CSE SIGN toan cot W (lat 427)")
        nearGrid427(e, "=INT(Data!W:W/7)", "AA1:AA5", [.number(1), .number(2), .number(4), .number(5), .number(7)], "INT toan cot W chia 7")
        nearGrid427(e, "=TRUNC(Data!W:W/7,1)", "AA1:AA5", [.number(1.4), .number(2.8), .number(4.2), .number(5.7), .number(7.1)], "TRUNC toan cot W")
        nearGrid427(e, "=ROUND(Data!W:W/7,1)", "AA1:AA5", [.number(1.4), .number(2.9), .number(4.3), .number(5.7), .number(7.1)], "ROUND toan cot W")
        nearGrid427(e, "=ROUNDUP(Data!W:W/7,1)", "AA1:AA5", [.number(1.5), .number(2.9), .number(4.3), .number(5.8), .number(7.2)], "ROUNDUP toan cot W")
        nearGrid427(e, "=ROUNDDOWN(Data!W:W/7,1)", "AA1:AA5", [.number(1.4), .number(2.8), .number(4.2), .number(5.7), .number(7.1)], "ROUNDDOWN toan cot W")
        nearGrid427(e, "=MROUND(Data!W:W,7)", "AA1:AA5", [.number(7), .number(21), .number(28), .number(42), .number(49)], "MROUND toan cot W")
        nearGrid427(e, "=FLOOR(Data!W:W,7)", "AA1:AA5", [.number(7), .number(14), .number(28), .number(35), .number(49)], "FLOOR toan cot W")
        nearGrid427(e, "=FLOOR.MATH(Data!W:W,7)", "AA1:AA5", [.number(7), .number(14), .number(28), .number(35), .number(49)], "FLOOR.MATH toan cot W")
        nearGrid427(e, "=CEILING(Data!W:W,7)", "AA1:AA5", [.number(14), .number(21), .number(35), .number(42), .number(56)], "CEILING toan cot W")
        nearGrid427(e, "=CEILING.MATH(Data!W:W,7)", "AA1:AA5", [.number(14), .number(21), .number(35), .number(42), .number(56)], "CEILING.MATH toan cot W")
        nearGrid427(e, "=SQRT(Data!W:W)", "AA1:AA5", [.number(3.1622776601683795), .number(4.47213595499958), .number(5.477225575051661), .number(6.324555320336759), .number(7.0710678118654755)], "SQRT toan cot W")
        nearGrid427(e, "=SQRTPI(Data!W:W/10)", "AA1:AA5", [.number(1.7724538509055159), .number(2.5066282746310002), .number(3.0699801238394655), .number(3.5449077018110318), .number(3.963327297606011)], "SQRTPI toan cot W")
        nearGrid427(e, "=POWER(Data!W:W/10,2)", "AA1:AA5", [.number(1), .number(4), .number(9), .number(16), .number(25)], "POWER toan cot W")
        nearGrid427(e, "=EXP(Data!W:W/50)", "AA1:AA5", [.number(1.2214027581601699), .number(1.4918246976412703), .number(1.8221188003905089), .number(2.225540928492468), .number(2.718281828459045)], "EXP toan cot W")
        nearGrid427(e, "=LN(Data!W:W)", "AA1:AA5", [.number(2.302585092994046), .number(2.995732273553991), .number(3.4011973816621555), .number(3.6888794541139363), .number(3.912023005428146)], "LN toan cot W")
        nearGrid427(e, "=LOG(Data!W:W)", "AA1:AA5", [.number(1), .number(1.3010299956639813), .number(1.4771212547196624), .number(1.6020599913279625), .number(1.6989700043360187)], "LOG toan cot W")
        nearGrid427(e, "=LOG(Data!W:W,2)", "AA1:AA5", [.number(3.321928094887362), .number(4.321928094887363), .number(4.906890595608519), .number(5.321928094887363), .number(5.643856189774724)], "LOG co so 2 toan cot W")
        nearGrid427(e, "=LOG10(Data!W:W)", "AA1:AA5", [.number(1), .number(1.3010299956639813), .number(1.4771212547196624), .number(1.6020599913279625), .number(1.6989700043360187)], "LOG10 toan cot W")
        nearGrid427(e, "=MOD(Data!W:W,7)", "AA1:AA5", [.number(3), .number(6), .number(2), .number(5), .number(1)], "MOD toan cot W")
        nearGrid427(e, "=QUOTIENT(Data!W:W,7)", "AA1:AA5", [.number(1), .number(2), .number(4), .number(5), .number(7)], "QUOTIENT toan cot W")
        nearAbs427(e, "=SIN(INDEX(Data!W:W,3)/30)", 0.8414709848078965, "SIN INDEX toan cot")
        nearAbs427(e, "=COS(INDEX(Data!W:W,3)/30)", 0.5403023058681398, "COS INDEX toan cot")
        nearAbs427(e, "=TAN(INDEX(Data!W:W,3)/30)", 1.5574077246549023, "TAN INDEX toan cot")
        nearAbs427(e, "=ASIN(INDEX(Data!W:W,1)/20)", 0.5235987755982989, "ASIN INDEX toan cot")
        nearAbs427(e, "=ACOS(INDEX(Data!W:W,1)/20)", 1.0471975511965979, "ACOS INDEX toan cot")
        nearAbs427(e, "=ATAN(INDEX(Data!W:W,3)/30)", 0.7853981633974483, "ATAN INDEX toan cot")
        nearAbs427(e, "=ATAN2(INDEX(Data!W:W,1),INDEX(Data!W:W,3))", 1.2490457723982544, "ATAN2 INDEX toan cot x y")
        nearAbs427(e, "=SINH(INDEX(Data!W:W,1)/10)", 1.1752011936438014, "SINH INDEX toan cot")
        nearAbs427(e, "=COSH(INDEX(Data!W:W,1)/10)", 1.5430806348152437, "COSH INDEX toan cot")
        nearAbs427(e, "=TANH(INDEX(Data!W:W,1)/10)", 0.7615941559557649, "TANH INDEX toan cot")
        nearAbs427(e, "=ASINH(INDEX(Data!W:W,3)/30)", 0.881373587019543, "ASINH INDEX toan cot")
        nearAbs427(e, "=ACOSH(INDEX(Data!W:W,5)/25)", 1.3169578969248166, "ACOSH INDEX toan cot")
        nearAbs427(e, "=ATANH(INDEX(Data!W:W,1)/20)", 0.5493061443340548, "ATANH INDEX toan cot")
        nearGrid427(e, "=SIN(Data!W:W/50)", "AA1:AA5", [.number(0.19866933079506122), .number(0.3894183423086505), .number(0.5646424733950354), .number(0.7173560908995228), .number(0.8414709848078965)], "SIN toan cot W")
        nearGrid427(e, "=DEGREES(Data!W:W/50)", "AA1:AA5", [.number(11.459155902616466), .number(22.918311805232932), .number(34.37746770784939), .number(45.836623610465864), .number(57.29577951308232)], "DEGREES toan cot W")
        nearGrid427(e, "=RADIANS(Data!W:W)", "AA1:AA5", [.number(0.17453292519943295), .number(0.3490658503988659), .number(0.5235987755982988), .number(0.6981317007977318), .number(0.8726646259971648)], "RADIANS toan cot W")
        nearAbs427(e, "=PI()*INDEX(Data!W:W,1)", 31.41592653589793, "PI INDEX toan cot")
        nearAbs427(e, "=SUMPRODUCT(SIN(TAKE(Data!W:W,5)/50))", 2.7115572222061664, "SUMPRODUCT SIN doan cot")
        nearGrid427(e, "=FACT(Data!X:X+2)", "AA1:AA5", [.number(24), .number(24), .number(120), .number(120), .number(5040)], "FACT toan cot X")
        XCTAssertEqual(calc(e, "=FACT(INDEX(Data!X:X,3))"), .number(6), "PROBE FACT INDEX toan cot X 3 (lat 427)")
        nearGrid427(e, "=FACTDOUBLE(Data!X:X+3)", "AA1:AA5", [.number(15), .number(15), .number(48), .number(48), .number(384)], "FACTDOUBLE toan cot X")
        nearGrid427(e, "=COMBIN(Data!W:W/10,2)", "AA1:AA5", [.error("#NUM!"), .number(1), .number(3), .number(6), .number(10)], "COMBIN toan cot W k lon n NUM")
        nearGrid427(e, "=PERMUT(Data!W:W/10,2)", "AA1:AA5", [.error("#NUM!"), .number(2), .number(6), .number(12), .number(20)], "PERMUT toan cot W k lon n NUM")
        XCTAssertEqual(calc(e, "=GCD(INDEX(Data!W:W,4),INDEX(Data!W:W,5))"), .number(10), "PROBE GCD INDEX toan cot 40 50 (lat 427)")
        XCTAssertEqual(calc(e, "=GCD(Data!W:W,15)"), .number(5), "PROBE GCD toan cot W doc ca cot bo o trong nhu Excel (lat 427)")
        XCTAssertEqual(calc(e, "=LCM(INDEX(Data!W:W,1),INDEX(Data!W:W,2))"), .number(20), "PROBE LCM INDEX toan cot (lat 427)")
        XCTAssertEqual(calc(e, "=LCM(Data!W:W,6)"), .number(600), "PROBE LCM toan cot W doc ca cot bo o trong nhu Excel (lat 427)")
        nearGrid427(e, "=EVEN(Data!W:W/7)", "AA1:AA5", [.number(2), .number(4), .number(6), .number(6), .number(8)], "EVEN toan cot W")
        nearGrid427(e, "=ODD(Data!W:W/7)", "AA1:AA5", [.number(3), .number(3), .number(5), .number(7), .number(9)], "ODD toan cot W")
        XCTAssertEqual(cse(e, "=ROMAN(Data!W:W)", "AA1:AA5"), [.string("X"), .string("XX"), .string("XXX"), .string("XL"), .string("L")], "PROBE CSE ROMAN toan cot W (lat 427)")
        nearGrid427(e, "=ARABIC(ROMAN(Data!W:W))", "AA1:AA5", [.number(10), .number(20), .number(30), .number(40), .number(50)], "ARABIC ROMAN toan cot W")
        XCTAssertEqual(calc(e, "=ARABIC(\"XL\")"), .number(40), "PROBE ARABIC doi chung toan cot XL (lat 427)")
        XCTAssertEqual(cse(e, "=BASE(Data!W:W,16)", "AA1:AA5"), [.string("A"), .string("14"), .string("1E"), .string("28"), .string("32")], "PROBE CSE BASE toan cot W co so 16 (lat 427)")
        nearGrid427(e, "=DECIMAL(BASE(Data!W:W,16),16)", "AA1:AA5", [.number(10), .number(20), .number(30), .number(40), .number(50)], "DECIMAL BASE toan cot W")
        XCTAssertEqual(calc(e, "=DECIMAL(\"FF\",16)"), .number(255), "PROBE DECIMAL doi chung toan cot FF (lat 427)")
        nearGrid427(e, "=BITAND(Data!W:W,12)", "AA1:AA5", [.number(8), .number(4), .number(12), .number(8), .number(0)], "BITAND toan cot W")
        nearGrid427(e, "=BITOR(Data!W:W,12)", "AA1:AA5", [.number(14), .number(28), .number(30), .number(44), .number(62)], "BITOR toan cot W")
        nearGrid427(e, "=BITXOR(Data!W:W,12)", "AA1:AA5", [.number(6), .number(24), .number(18), .number(36), .number(62)], "BITXOR toan cot W")
        nearGrid427(e, "=DELTA(Data!W:W,30)", "AA1:AA5", [.number(0), .number(0), .number(1), .number(0), .number(0)], "DELTA toan cot W 30")
        nearGrid427(e, "=GESTEP(Data!W:W,30)", "AA1:AA5", [.number(0), .number(0), .number(1), .number(1), .number(1)], "GESTEP toan cot W 30")
        nearGrid427(e, "=ERF(Data!W:W/50)", "AA1:AA5", [.number(0.22270258921047847), .number(0.42839235504666845), .number(0.6038560908479259), .number(0.7421009647076605), .number(0.8427007929497149)], "ERF toan cot W")
        nearGrid427(e, "=ERFC(Data!W:W/50)", "AA1:AA5", [.number(0.7772974107895215), .number(0.5716076449533315), .number(0.3961439091520741), .number(0.2578990352923395), .number(0.15729920705028513)], "ERFC toan cot W")
        XCTAssertEqual(calc(e, "=ISNUMBER(RAND())"), .bool(true), "PROBE ISNUMBER RAND chi khoa kieu toan cot (lat 427)")
        XCTAssertEqual(calc(e, "=RANDBETWEEN(INDEX(Data!W:W,3),INDEX(Data!W:W,3))"), .number(30), "PROBE RANDBETWEEN INDEX toan cot tat dinh (lat 427)")
        XCTAssertEqual(calc(e, "=RANDBETWEEN(5,5)"), .number(5), "PROBE RANDBETWEEN tat dinh doi chung toan cot (lat 427)")

    }

    func testWholeColumnRowPaths() throws {
        let e = make427Engine()

        // --- Hai toan cot, tong hop nang, duong tham chieu ---
        nearGrid427(e, "=Data!W:W+Data!X:X", "AA1:AA5", [.number(12), .number(22), .number(33), .number(43), .number(55)], "hai toan cot cong")
        nearGrid427(e, "=Data!W:W*2", "AA1:AA5", [.number(20), .number(40), .number(60), .number(80), .number(100)], "toan cot nhan 2")
        XCTAssertEqual(calc(e, "=SUM(ABS(FILTER(Data!W:W,Data!W:W<>\"\")-35))"), .number(65), "PROBE SUM ABS FILTER toan cot W (lat 427)")
        XCTAssertEqual(calc(e, "=SUM(SQRT(Data!W:W*Data!W:W))"), .number(150), "PROBE SUM SQRT binh phuong toan cot o trong 0 (lat 427)")
        XCTAssertEqual(calc(e, "=SUM(ABS(TAKE(Data!E:E,4)))"), .error("#DIV/0!"), "PROBE SUM ABS doan cot co loi lan loi (lat 427)")
        XCTAssertEqual(calc(e, "=ISERROR(INDEX(Data!E:E,3))"), .bool(true), "PROBE ISERROR INDEX toan cot loi (lat 427)")
        XCTAssertEqual(calc(e, "=ABS(INDEX(Data!W:W,3))"), .number(30), "PROBE ABS INDEX toan cot (lat 427)")
        XCTAssertEqual(calc(e, "=ABS(OFFSET(INDEX(Data!W:W,3),1,0))"), .number(40), "PROBE ABS OFFSET INDEX toan cot (lat 427)")
        XCTAssertEqual(calc(e, "=SUM(ABS(OFFSET(Data!W1,0,0,5,1)-35))"), .number(65), "PROBE SUM ABS OFFSET vung con trong cot (lat 427)")
        XCTAssertEqual(calc(e, "=INDEX(INDIRECT(\"Data!W:W\"),3)"), .number(30), "PROBE INDEX INDIRECT chuoi toan cot (lat 427)")
        XCTAssertEqual(calc(e, "=SUMPRODUCT(--(INDIRECT(\"Data!W:W\")>25))"), .number(3), "PROBE SUMPRODUCT INDIRECT toan cot (lat 427)")
        XCTAssertEqual(calc(e, "=LAMBDA(v,SUM(ABS(FILTER(v,v<>\"\")-30)))(Data!W:W)"), .number(60), "PROBE LAMBDA ABS toan cot (lat 427)")
        XCTAssertEqual(calc(e, "=CONCAT(LET(t,Data!T:T,UPPER(t)))"), .string("AABBC"), "PROBE LET UPPER toan cot Ten (lat 427)")
        XCTAssertEqual(calc(e, "=SUM(ABS(FILTER(Data!W:W,Data!W:W>25)-35))"), .number(25), "PROBE SUM ABS FILTER toan cot lon 25 (lat 427)")
        XCTAssertEqual(calc(e, "=SUM(UNIQUE(TAKE(Data!W:W,5)))"), .number(150), "PROBE SUM UNIQUE doan cot W (lat 427)")
        XCTAssertEqual(calc(e, "=ABS(INDEX(Data!W:W,MATCH(40,Data!W:W,0)))"), .number(40), "PROBE ABS INDEX MATCH toan cot (lat 427)")
        XCTAssertEqual(cse(e, "=ABS(Data!W:W Data!W2:W4)", "AA1:AA3"), [.number(20), .number(30), .number(40)], "PROBE CSE ABS giao toan cot tung o W2:W4 (lat 427)")
        XCTAssertEqual(calc(e, "=ABS(Data!W:W Data!W2:W4)"), .error("#VALUE!"), "PROBE ABS giao toan cot o thuong VALUE khoa lat 420 (lat 427)")

        // --- Toan hang 20/21 ---
        XCTAssertEqual(cse(e, "=ABS(Data!20:20-35)", "AA1:AE1"), [.number(25), .number(15), .number(5), .number(5), .number(15)], "PROBE CSE ABS toan hang 20 tru 35 (lat 427)")
        XCTAssertEqual(cse(e, "=LEN(Data!21:21)", "AA1:AE1"), [.number(1), .number(1), .number(1), .number(1), .number(1)], "PROBE CSE LEN toan hang 21 (lat 427)")
        XCTAssertEqual(calc(e, "=CONCAT(Data!21:21)"), .string("aabbc"), "PROBE CONCAT toan hang 21 (lat 427)")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\"-\",TRUE,Data!21:21)"), .string("a-a-b-b-c"), "PROBE TEXTJOIN toan hang 21 (lat 427)")
        XCTAssertEqual(calc(e, "=INDEX(Data!20:20,3)"), .number(30), "PROBE INDEX toan hang theo cot (lat 427)")
        XCTAssertEqual(calc(e, "=SUM(ABS(FILTER(Data!20:20,Data!20:20<>\"\")-35))"), .number(65), "PROBE SUM ABS FILTER toan hang (lat 427)")
        XCTAssertEqual(calc(e, "=@Data!20:20", sheet: "Data", at: "C25"), .number(30), "PROBE giao ngam @ toan hang cung cot C (lat 427)")
        XCTAssertEqual(calc(e, "=ABS(@Data!20:20)", sheet: "Data", at: "C25"), .number(30), "PROBE ABS giao ngam @ toan hang (lat 427)")
        XCTAssertEqual(cse(e, "=UPPER(Data!21:21)", "AA1:AE1"), [.string("A"), .string("A"), .string("B"), .string("B"), .string("C")], "PROBE CSE UPPER toan hang 21 (lat 427)")
        XCTAssertEqual(calc(e, "=SUMPRODUCT(--(Data!20:20>25))"), .number(3), "PROBE SUMPRODUCT so sanh toan hang (lat 427)")
        XCTAssertEqual(calc(e, "=COUNTBLANK(Data!W:W)"), .number(1_048_571), "PROBE COUNTBLANK toan cot W dem du duoi trong (lat 427)")
        XCTAssertEqual(calc(e, "=COUNTIF(Data!B:B,\"\")"), .number(1_048_566), "PROBE COUNTIF toan cot tieu chi rong dem du o trong, cot B co 10 o khong trong ke ca B20/B21 cua fixture hang (lat 427)")
        XCTAssertEqual(calc(e, "=SUMPRODUCT(Data!W:W,Data2!B:B)"), .number(8000), "PROBE SUMPRODUCT hai toan cot hai sheet ghep theo hang (lat 427)")

        // --- Cot dong theo du lieu (engine moi): them hang 6 ---
        let e2 = make427Engine()
        e2.setValue(.number(100), sheet: "Data", at: "W5")
        e2.setValue(.number(60), sheet: "Data", at: "W6")
        e2.setValue(.string("d"), sheet: "Data", at: "T6")
        e2.recalculate()
        XCTAssertEqual(calc(e2, "=SUM(Data!W:W)"), .number(260), "PROBE SUM toan cot sau them hang 6 (lat 427)")
        XCTAssertEqual(calc(e2, "=SUM(ABS(FILTER(Data!W:W,Data!W:W<>\"\")-35))"), .number(140), "PROBE SUM ABS FILTER toan cot sau doi du lieu (lat 427)")
        XCTAssertEqual(calc(e2, "=ABS(INDEX(Data!W:W,6))"), .number(60), "PROBE ABS INDEX toan cot hang moi (lat 427)")
        XCTAssertEqual(calc(e2, "=CONCAT(Data!T:T)"), .string("aabbcd"), "PROBE CONCAT toan cot sau them chu hang 6 (lat 427)")
        XCTAssertEqual(calc(e2, "=SUMPRODUCT(--ISNUMBER(Data!W:W))"), .number(6), "PROBE SUMPRODUCT ISNUMBER toan cot sau them hang (lat 427)")
    }
}
