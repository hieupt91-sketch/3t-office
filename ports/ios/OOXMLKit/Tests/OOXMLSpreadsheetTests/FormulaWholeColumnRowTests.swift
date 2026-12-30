import XCTest
@testable import OOXMLSpreadsheet

/// M7 lat 426: MO TRUC tham chieu toan cot/toan hang (B:B, 12:12) -
/// tong hop + tham chieu/tra cuu (71 ten, guong lat 419 tren truc tran x
/// cau truc). Kiem toan 515 ten that: truoc lat truc toan cot/hang khoa
/// 0/515, lat nay khoa 71/71 (tieu chi 8 + AGGREGATE/SUBTOTAL 2 +
/// tong/dem 10 + trung tam/phan tan/thu tu 37 + tham chieu/tra cuu 14).
/// Du lieu kiem (sheet Data): cot B = tieu de "Gia", 10/20/30/40/50,
/// chu "x", trong, 50 (6 so, tong 200); cot C tieu chi a/b/a/b/a + a;
/// cot D 5/15/25/35/45; cot E 5, loi #DIV/0! (=1/0), 7; cot F
/// TRUE/FALSE/3; hang 12 B..F = 1..5, hang 13 B..F = 10..50. Sheet
/// Data2: B2=100, B3=200 (3D toan cot). So ky vong doc lap Python
/// lat426-expect.py (thong ke/percentile/rank/percentrank theo
/// Microsoft tren cot B), doi chieu cheo lat 396/419 khi toan cot suy
/// ve vung B2:B9. LO 24.2 rieng NOT RUN. DIAG tong ROW/COLUMN/SEQUENCE
/// tinh n(n+1)/2 (sua so hoc 11/12: ban dau dung n(n-1)/2 cho tong toan
/// cot/hang); COUNTIF tren mang ham giu #VALUE! khoa lat 91 nen dem phan
/// tu bien bang SUMPRODUCT(--(...)).
final class FormulaWholeColumnRowTests: XCTestCase {

    func calc(_ e: FormulaEngine, _ formula: String, sheet: String = "KQ", at: String = "Z99") -> CellValue {
        e.setFormula(formula, sheet: sheet, at: at)
        e.recalculate()
        return e.value(sheet: sheet, at: at)
    }

    /// Dat cong thuc mang (CSE) len vung roi doc toan bo gia tri theo thu tu hang.
    func cse(_ e: FormulaEngine, _ formula: String, _ range: String, sheet: String = "KQ") -> [CellValue] {
        let r = CellRange(range)!
        e.setArrayFormula(formula, sheet: sheet, range: r)
        e.recalculate()
        var out: [CellValue] = []
        for row in r.start.row...r.end.row {
            for col in r.start.column...r.end.column {
                out.append(e.value(sheet: sheet, at: CellReference(column: col, row: row).a1))
            }
        }
        return out
    }

    /// So thuc voi dung sai tuong doi (lat 426).
    func nearAbs426(_ e: FormulaEngine, _ formula: String, _ expected: Double, _ msg: String, sheet: String = "KQ", at: String = "Z99") {
        let v = calc(e, formula, sheet: sheet, at: at)
        guard case .number(let d) = v else {
            XCTFail("PROBE \(msg) (lat 426): ky vong so \(expected), nhan \(v)")
            return
        }
        XCTAssertEqual(d, expected, accuracy: abs(expected) * 1e-9 + 1e-12, "PROBE \(msg) (lat 426)")
    }

    /// So luoi CSE voi dung sai tuong doi cho o so (lat 426).
    func nearGrid426(_ e: FormulaEngine, _ formula: String, _ range: String,
                     _ expected: [CellValue], _ msg: String, sheet: String = "KQ") {
        let got = cse(e, formula, range, sheet: sheet)
        XCTAssertEqual(got.count, expected.count, "PROBE \(msg) (lat 426): so o")
        for (i, pair) in zip(got, expected).enumerated() {
            if case .number(let d) = pair.0, case .number(let x) = pair.1 {
                XCTAssertEqual(d, x, accuracy: abs(x) * 1e-9 + 1e-12, "PROBE \(msg) (lat 426): o \(i)")
            } else {
                XCTAssertEqual(pair.0, pair.1, "PROBE \(msg) (lat 426): o \(i)")
            }
        }
    }

    /// Dung engine lat 426 (fixture mo ta o dau tep).
    func make426Engine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.addSheet("Data2")
        e.addSheet("KQ")
        e.setValue(.string("Gia"), sheet: "Data", at: "B1")
        for (i, v) in [10.0, 20, 30, 40, 50].enumerated() {
            e.setValue(.number(v), sheet: "Data", at: "B\(i + 2)")
        }
        e.setValue(.string("x"), sheet: "Data", at: "B7")
        e.setValue(.number(50), sheet: "Data", at: "B9")
        for (i, v) in ["a", "b", "a", "b", "a"].enumerated() {
            e.setValue(.string(v), sheet: "Data", at: "C\(i + 2)")
        }
        e.setValue(.string("a"), sheet: "Data", at: "C9")
        for (i, v) in [5.0, 15, 25, 35, 45].enumerated() {
            e.setValue(.number(v), sheet: "Data", at: "D\(i + 2)")
        }
        e.setValue(.number(5), sheet: "Data", at: "E2")
        e.setFormula("=1/0", sheet: "Data", at: "E3")
        e.setValue(.number(7), sheet: "Data", at: "E4")
        e.setValue(.bool(true), sheet: "Data", at: "F2")
        e.setValue(.bool(false), sheet: "Data", at: "F3")
        e.setValue(.number(3), sheet: "Data", at: "F4")
        for (i, v) in [1.0, 2, 3, 4, 5].enumerated() {
            e.setValue(.number(v), sheet: "Data", at: "\(Character(UnicodeScalar(72 + i)!))12")
        }
        for (i, v) in [10.0, 20, 30, 40, 50].enumerated() {
            e.setValue(.number(v), sheet: "Data", at: "\(Character(UnicodeScalar(72 + i)!))13")
        }
        e.setValue(.number(100), sheet: "Data2", at: "B2")
        e.setValue(.number(200), sheet: "Data2", at: "B3")
        e.recalculate()
        return e
    }

    func testAggregateReferenceOnWholeColumnsRows() throws {
        let e = make426Engine()

        // --- Tong/dem tren toan cot B (6 so: 10,20,30,40,50,50) ---
        XCTAssertEqual(calc(e, "=SUM(Data!B:B)"), .number(200), "SUM toan cot")
        XCTAssertEqual(calc(e, "=SUM(Data!$B:$B)"), .number(200), "SUM toan cot tuyet doi")
        XCTAssertEqual(calc(e, "=SUM(Data!B2:B1048576)"), .number(200), "SUM vung mo toi hang cuoi = toan cot")
        XCTAssertEqual(calc(e, "=PRODUCT(Data!B:B)"), .number(600_000_000), "PRODUCT toan cot")
        XCTAssertEqual(calc(e, "=SUMSQ(Data!B:B)"), .number(8000), "SUMSQ toan cot")
        XCTAssertEqual(calc(e, "=COUNT(Data!B:B)"), .number(6), "COUNT toan cot chi dem so")
        XCTAssertEqual(calc(e, "=COUNTA(Data!B:B)"), .number(8), "COUNTA toan cot dem ca chu")
        XCTAssertEqual(calc(e, "=COUNTBLANK(Data!B:B)"), .number(1_048_568), "COUNTBLANK toan cot = 1048576-8")
        XCTAssertEqual(calc(e, "=SUMPRODUCT(Data!B:B,Data!D:D)"), .number(4750), "SUMPRODUCT hai toan cot ghep theo hang, trong=0")
        XCTAssertEqual(calc(e, "=SUMX2MY2(Data!B:B,Data!D:D)"), .number(1375), "SUMX2MY2 toan cot bo cap co o trong (Excel: o trong bi bo qua)")
        XCTAssertEqual(calc(e, "=SUMX2PY2(Data!B:B,Data!D:D)"), .number(9625), "SUMX2PY2 toan cot bo cap trong")
        XCTAssertEqual(calc(e, "=SUMXMY2(Data!B:B,Data!D:D)"), .number(125), "SUMXMY2 toan cot bo cap trong")
        XCTAssertEqual(calc(e, "=SUMXMY2(Data!B2:B9,Data!D2:D9)"), .number(125), "SUMXMY2 vung thuong cung bo cap trong nhu toan cot")
        XCTAssertEqual(calc(e, "=SUM(Data!F:F)"), .number(3), "SUM toan cot bo qua bool trong o")
        XCTAssertEqual(calc(e, "=COUNT(Data!F:F)"), .number(1), "COUNT toan cot bo qua bool")
        XCTAssertEqual(calc(e, "=COUNTA(Data!F:F)"), .number(3), "COUNTA toan cot dem bool")
        XCTAssertEqual(calc(e, "=SUM((Data!B:B,Data!D:D))"), .number(325), "SUM hop nhat hai toan cot")
        XCTAssertEqual(calc(e, "=SUM(Data:Data2!B:B)"), .number(500), "SUM 3D toan cot hai sheet")
        XCTAssertEqual(calc(e, "=SUM(Data!12:12)"), .number(15), "SUM toan hang")
        XCTAssertEqual(calc(e, "=COUNT(Data!12:12)"), .number(5), "COUNT toan hang")
        XCTAssertEqual(calc(e, "=SUM(Data!12:13)"), .number(165), "SUM hai toan hang")

        // --- Loi trong cot: lan loi, AGGREGATE bo qua ---
        XCTAssertEqual(calc(e, "=SUM(Data!E:E)"), .error("#DIV/0!"), "SUM cot co loi lan loi")
        XCTAssertEqual(calc(e, "=COUNT(Data!E:E)"), .number(2), "COUNT cot co loi van dem so")
        XCTAssertEqual(calc(e, "=COUNTA(Data!E:E)"), .number(3), "COUNTA cot co loi dem ca o loi")
        XCTAssertEqual(calc(e, "=AGGREGATE(9,6,Data!E:E)"), .number(12), "AGGREGATE SUM bo qua loi toan cot")
        XCTAssertEqual(calc(e, "=AGGREGATE(1,6,Data!E:E)"), .number(6), "AGGREGATE AVERAGE bo qua loi")
        XCTAssertEqual(calc(e, "=AGGREGATE(14,6,Data!E:E,1)"), .number(7), "AGGREGATE LARGE bo qua loi")
        XCTAssertEqual(calc(e, "=SUBTOTAL(109,Data!E:E)"), .error("#DIV/0!"), "SUBTOTAL cot co loi lan loi")

        // --- Tieu chi tren toan cot ---
        XCTAssertEqual(calc(e, "=SUMIF(Data!C:C,\"a\",Data!B:B)"), .number(140), "SUMIF tieu chi + vung tong toan cot")
        XCTAssertEqual(calc(e, "=SUMIF(Data!B:B,\">25\")"), .number(170), "SUMIF mot vung toan cot")
        XCTAssertEqual(calc(e, "=SUMIF(Data!B:B,\">25\",Data!D:D)"), .number(105), "SUMIF tong tren cot khac")
        XCTAssertEqual(calc(e, "=COUNTIF(Data!C:C,\"a\")"), .number(4), "COUNTIF toan cot")
        XCTAssertEqual(calc(e, "=COUNTIF(Data!B:B,\">25\")"), .number(4), "COUNTIF so toan cot")
        XCTAssertEqual(calc(e, "=COUNTIFS(Data!C:C,\"a\",Data!B:B,\">=30\")"), .number(3), "COUNTIFS hai toan cot")
        XCTAssertEqual(calc(e, "=SUMIFS(Data!B:B,Data!C:C,\"a\",Data!B:B,\">25\")"), .number(130), "SUMIFS toan cot")
        nearAbs426(e, "=AVERAGEIF(Data!C:C,\"a\",Data!B:B)", 35, "AVERAGEIF toan cot")
        nearAbs426(e, "=AVERAGEIFS(Data!B:B,Data!C:C,\"a\",Data!B:B,\">25\")", 130.0 / 3.0, "AVERAGEIFS toan cot")
        XCTAssertEqual(calc(e, "=MAXIFS(Data!B:B,Data!C:C,\"a\")"), .number(50), "MAXIFS toan cot")
        XCTAssertEqual(calc(e, "=MINIFS(Data!B:B,Data!C:C,\"a\")"), .number(10), "MINIFS toan cot")
        XCTAssertEqual(calc(e, "=SUMIFS(Data!B:B,Data!C:C,\"khongco\")"), .number(0), "SUMIFS khong khop = 0")

        // --- Trung tam/phan tan/thu tu tren toan cot B ---
        nearAbs426(e, "=AVERAGE(Data!B:B)", 200.0 / 6.0, "AVERAGE toan cot")
        nearAbs426(e, "=AVERAGEA(Data!B:B)", 25, "AVERAGEA chu=0, trong bo qua")
        XCTAssertEqual(calc(e, "=MEDIAN(Data!B:B)"), .number(35), "MEDIAN toan cot")
        XCTAssertEqual(calc(e, "=MODE(Data!B:B)"), .number(50), "MODE toan cot")
        XCTAssertEqual(calc(e, "=MODE.SNGL(Data!B:B)"), .number(50), "MODE.SNGL toan cot")
        XCTAssertEqual(calc(e, "=MODE.MULT(Data!B:B)"), .number(50), "MODE.MULT mot mode vo huong")
        XCTAssertEqual(calc(e, "=MAX(Data!B:B)"), .number(50), "MAX toan cot")
        XCTAssertEqual(calc(e, "=MIN(Data!B:B)"), .number(10), "MIN toan cot")
        XCTAssertEqual(calc(e, "=MAXA(Data!B:B)"), .number(50), "MAXA toan cot")
        XCTAssertEqual(calc(e, "=MINA(Data!B:B)"), .number(0), "MINA chu thanh 0")
        XCTAssertEqual(calc(e, "=LARGE(Data!B:B,2)"), .number(50), "LARGE toan cot")
        XCTAssertEqual(calc(e, "=SMALL(Data!B:B,2)"), .number(20), "SMALL toan cot")
        nearAbs426(e, "=GEOMEAN(Data!B:B)", 29.04191221840858, "GEOMEAN toan cot")
        nearAbs426(e, "=HARMEAN(Data!B:B)", 24.161073825503355, "HARMEAN toan cot")
        nearAbs426(e, "=TRIMMEAN(Data!B:B,0.2)", 200.0 / 6.0, "TRIMMEAN 0.2 loai 0 diem (lam tron xuong boi 2)")
        nearAbs426(e, "=TRIMMEAN(Data!B:B,0.34)", 35, "TRIMMEAN 0.34 loai 2 diem")
        nearAbs426(e, "=AVEDEV(Data!B:B)", 13.333333333333334, "AVEDEV toan cot")
        nearAbs426(e, "=DEVSQ(Data!B:B)", 1333.3333333333333, "DEVSQ toan cot")
        nearAbs426(e, "=STDEV(Data!B:B)", 16.32993161855452, "STDEV toan cot")
        nearAbs426(e, "=STDEVP(Data!B:B)", 14.907119849998598, "STDEVP toan cot")
        nearAbs426(e, "=STDEVA(Data!B:B)", 20.701966780270627, "STDEVA chu=0")
        nearAbs426(e, "=STDEVPA(Data!B:B)", 19.364916731037084, "STDEVPA chu=0")
        nearAbs426(e, "=STDEV.S(Data!B:B)", 16.32993161855452, "STDEV.S toan cot")
        nearAbs426(e, "=STDEV.P(Data!B:B)", 14.907119849998598, "STDEV.P toan cot")
        nearAbs426(e, "=VAR(Data!B:B)", 266.6666666666667, "VAR toan cot")
        nearAbs426(e, "=VARP(Data!B:B)", 222.22222222222223, "VARP toan cot")
        nearAbs426(e, "=VARA(Data!B:B)", 428.57142857142856, "VARA chu=0")
        nearAbs426(e, "=VARPA(Data!B:B)", 375, "VARPA chu=0")
        nearAbs426(e, "=VAR.S(Data!B:B)", 266.6666666666667, "VAR.S toan cot")
        nearAbs426(e, "=VAR.P(Data!B:B)", 222.22222222222223, "VAR.P toan cot")
        nearAbs426(e, "=SKEW(Data!B:B)", -0.3827327723098722, "SKEW toan cot")
        nearAbs426(e, "=SKEW.P(Data!B:B)", -0.2795084971874742, "SKEW.P toan cot")
        nearAbs426(e, "=KURT(Data!B:B)", -1.48125, "KURT toan cot")
        nearAbs426(e, "=PERCENTILE(Data!B:B,0.25)", 22.5, "PERCENTILE toan cot")
        nearAbs426(e, "=PERCENTILE.INC(Data!B:B,0.75)", 47.5, "PERCENTILE.INC toan cot")
        nearAbs426(e, "=PERCENTILE.EXC(Data!B:B,0.25)", 17.5, "PERCENTILE.EXC toan cot")
        nearAbs426(e, "=PERCENTILE.EXC(Data!B:B,0.75)", 50, "PERCENTILE.EXC 0.75 toan cot")
        nearAbs426(e, "=PERCENTRANK(Data!B:B,30)", 0.4, "PERCENTRANK toan cot")
        nearAbs426(e, "=PERCENTRANK.INC(Data!B:B,35)", 0.5, "PERCENTRANK.INC noi suy toan cot")
        nearAbs426(e, "=PERCENTRANK.EXC(Data!B:B,30)", 0.428, "PERCENTRANK.EXC cat 3 chu so co nghia nhu Excel (lat 287)")
        nearAbs426(e, "=PERCENTRANK.EXC(Data!B:B,30,10)", 0.4285714285, "PERCENTRANK.EXC significance 10")
        nearAbs426(e, "=QUARTILE(Data!B:B,1)", 22.5, "QUARTILE toan cot")
        nearAbs426(e, "=QUARTILE.INC(Data!B:B,3)", 47.5, "QUARTILE.INC toan cot")
        nearAbs426(e, "=QUARTILE.EXC(Data!B:B,1)", 17.5, "QUARTILE.EXC toan cot")
        XCTAssertEqual(calc(e, "=RANK(30,Data!B:B)"), .number(4), "RANK toan cot")
        XCTAssertEqual(calc(e, "=RANK.EQ(50,Data!B:B)"), .number(1), "RANK.EQ toan cot")
        nearAbs426(e, "=RANK.AVG(50,Data!B:B)", 1.5, "RANK.AVG trung lap toan cot")
        XCTAssertEqual(calc(e, "=RANK(10,Data!B:B,1)"), .number(1), "RANK tang dan toan cot")
        nearAbs426(e, "=AVERAGE(Data!12:12)", 3, "AVERAGE toan hang")
        nearAbs426(e, "=MEDIAN(Data!12:12)", 3, "MEDIAN toan hang")

        // --- AGGREGATE/SUBTOTAL tren toan cot ---
        XCTAssertEqual(calc(e, "=SUBTOTAL(109,Data!B:B)"), .number(200), "SUBTOTAL SUM toan cot")
        XCTAssertEqual(calc(e, "=SUBTOTAL(103,Data!B:B)"), .number(8), "SUBTOTAL COUNTA toan cot")
        XCTAssertEqual(calc(e, "=SUBTOTAL(104,Data!B:B)"), .number(50), "SUBTOTAL MAX toan cot")
        XCTAssertEqual(calc(e, "=AGGREGATE(9,4,Data!B:B)"), .number(200), "AGGREGATE SUM toan cot")
        XCTAssertEqual(calc(e, "=AGGREGATE(14,4,Data!B:B,2)"), .number(50), "AGGREGATE LARGE toan cot")
        XCTAssertEqual(calc(e, "=AGGREGATE(15,4,Data!B:B,2)"), .number(20), "AGGREGATE SMALL toan cot")
        nearAbs426(e, "=AGGREGATE(17,4,Data!B:B,1)", 22.5, "AGGREGATE QUARTILE toan cot")
        nearAbs426(e, "=AGGREGATE(16,4,Data!B:B,0.5)", 35, "AGGREGATE PERCENTILE toan cot")

        // --- Tham chieu/tra cuu tren toan cot/hang ---
        XCTAssertEqual(calc(e, "=INDEX(Data!B:B,4)"), .number(30), "INDEX toan cot theo hang tuyet doi")
        XCTAssertEqual(calc(e, "=INDEX(Data!B:B,1)"), .string("Gia"), "INDEX toan cot hang 1 la tieu de")
        XCTAssertEqual(calc(e, "=SUM(INDEX(Data!B:B,0))"), .number(200), "INDEX hang 0 tra ca cot")
        XCTAssertEqual(calc(e, "=ROWS(Data!B:B)"), .number(1_048_576), "ROWS toan cot")
        XCTAssertEqual(calc(e, "=COLUMNS(Data!B:B)"), .number(1), "COLUMNS toan cot")
        XCTAssertEqual(calc(e, "=ROWS(Data!12:12)"), .number(1), "ROWS toan hang")
        XCTAssertEqual(calc(e, "=COLUMNS(Data!12:12)"), .number(16_384), "COLUMNS toan hang")
        XCTAssertEqual(calc(e, "=AREAS(Data!B:B)"), .number(1), "AREAS toan cot")
        XCTAssertEqual(calc(e, "=AREAS((Data!B:B,Data!D:D))"), .number(2), "AREAS hop nhat toan cot")
        XCTAssertEqual(calc(e, "=ISREF(Data!B:B)"), .bool(true), "ISREF toan cot")
        XCTAssertEqual(calc(e, "=ROW(INDEX(Data!B:B,4))"), .number(4), "ROW cua INDEX toan cot giu tham chieu")
        XCTAssertEqual(calc(e, "=COLUMN(INDEX(Data!B:B,4))"), .number(2), "COLUMN cua INDEX toan cot")
        XCTAssertEqual(calc(e, "=CELL(\"address\",Data!B:B)"), .string("Data!$B$1"), "CELL address toan cot khac sheet co ten sheet nhu Excel")
        XCTAssertEqual(calc(e, "=CELL(\"address\",INDEX(Data!B:B,4))"), .string("Data!$B$4"), "CELL address INDEX toan cot")
        XCTAssertEqual(calc(e, "=MATCH(30,Data!B:B,0)"), .number(4), "MATCH toan cot vi tri tuyet doi")
        XCTAssertEqual(calc(e, "=XMATCH(30,Data!B:B)"), .number(4), "XMATCH toan cot")
        XCTAssertEqual(calc(e, "=MATCH(35,Data!B:B,1)"), .number(4), "MATCH gan dung toan cot")
        XCTAssertEqual(calc(e, "=INDEX(Data!B:B,MATCH(40,Data!B:B,0))"), .number(40), "INDEX+MATCH toan cot")
        XCTAssertEqual(calc(e, "=VLOOKUP(30,Data!B:C,2,FALSE)"), .string("a"), "VLOOKUP bang hai toan cot")
        XCTAssertEqual(calc(e, "=VLOOKUP(35,Data!B:C,2,TRUE)"), .string("a"), "VLOOKUP gan dung toan cot")
        XCTAssertEqual(calc(e, "=XLOOKUP(30,Data!B:B,Data!C:C)"), .string("a"), "XLOOKUP hai toan cot")
        XCTAssertEqual(calc(e, "=XLOOKUP(99,Data!B:B,Data!C:C,\"khong\")"), .string("khong"), "XLOOKUP khong thay toan cot")
        XCTAssertEqual(calc(e, "=LOOKUP(35,Data!B:B,Data!C:C)"), .string("a"), "LOOKUP toan cot")
        XCTAssertEqual(calc(e, "=HLOOKUP(3,Data!H12:L13,2,FALSE)"), .number(30), "HLOOKUP bang toan hang")
        XCTAssertEqual(calc(e, "=INDEX(Data!12:12,10)"), .number(3), "INDEX toan hang theo cot")
        XCTAssertEqual(calc(e, "=SUM(INDEX(Data!H12:L13,0,2))"), .number(22), "INDEX hang 0 tren vung toan hang")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Data!B:B,0,1))"), .number(0), "OFFSET toan cot sang cot C (toan chu)")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Data!B2,0,0,3,1))"), .number(60), "OFFSET vung con tu o trong cot")
        XCTAssertEqual(calc(e, "=OFFSET(Data!B:B,1,0)"), .error("#REF!"), "OFFSET toan cot xuong 1 vuot sheet")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"Data!B:B\"))"), .number(200), "INDIRECT chuoi toan cot")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"Data!12:12\"))"), .number(15), "INDIRECT chuoi toan hang")
        XCTAssertEqual(calc(e, "=ROWS(INDIRECT(\"Data!B:B\"))"), .number(1_048_576), "ROWS qua INDIRECT toan cot")

        // --- Giao ngam dinh (@ va vo huong) tren toan cot ---
        XCTAssertEqual(calc(e, "=@Data!B:B", sheet: "Data", at: "H3"), .number(20), "@ toan cot cung hang")
        XCTAssertEqual(calc(e, "=@Data!B:B", sheet: "Data", at: "H1"), .string("Gia"), "@ toan cot hang tieu de")
        XCTAssertEqual(calc(e, "=SUM(@Data!B:B)", sheet: "Data", at: "H3"), .number(20), "SUM(@toan cot) la o giao")
        XCTAssertEqual(calc(e, "=Data!B:B", sheet: "Data", at: "H3"), .error("#VALUE!"), "vung nhieu o o thuong -> #VALUE! nhu vung thuong (quy uoc lat 90/golden batch16)")
        XCTAssertEqual(calc(e, "=ROW(Data!B:B)", sheet: "Data", at: "H3"), .error("#SPILL!"), "ROW toan cot tran tu H3 bi chan boi du lieu H12 nhu Excel")
        XCTAssertEqual(calc(e, "=ROW(Data!B:B)", sheet: "KQ", at: "A1"), .number(1), "ROW toan cot tran tu A1 sheet trong bat dau 1")
        XCTAssertEqual(calc(e, "=INDEX(ROW(Data!B:B),1)"), .number(1), "DIAG ROW phan tu 1")
        XCTAssertEqual(calc(e, "=INDEX(ROW(Data!B:B),2)"), .number(2), "DIAG ROW phan tu 2")
        XCTAssertEqual(calc(e, "=INDEX(ROW(Data!B:B),1048576)"), .number(1_048_576), "DIAG ROW phan tu cuoi")
        XCTAssertEqual(calc(e, "=ROWS(ROW(Data!B:B))"), .number(1_048_576), "DIAG ROWS cua ROW toan cot")
        XCTAssertEqual(calc(e, "=INDEX(COLUMN(Data!12:12),1)"), .number(1), "DIAG COLUMN phan tu 1")
        XCTAssertEqual(calc(e, "=INDEX(COLUMN(Data!12:12),16384)"), .number(16_384), "DIAG COLUMN phan tu cuoi")
        XCTAssertEqual(calc(e, "=COLUMNS(COLUMN(Data!12:12))"), .number(16_384), "DIAG COLUMNS cua COLUMN toan hang")
        XCTAssertEqual(calc(e, "=SUM(TAKE(ROW(Data!B:B),524288))"), .number(137_439_215_616), "DIAG tong nua dau ROW")
        XCTAssertEqual(calc(e, "=SUM(DROP(ROW(Data!B:B),524288))"), .number(412_317_122_560), "DIAG tong nua sau ROW")
        XCTAssertEqual(calc(e, "=INDEX(ROW(Data!B:B),524288)"), .number(524_288), "DIAG ROW phan tu giua")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,8192))"), .number(33_558_528), "DIAG tong nua dau COLUMN")
        XCTAssertEqual(calc(e, "=SUM(DROP(COLUMN(Data!12:12),,8192))"), .number(100_667_392), "DIAG tong nua sau COLUMN")
        XCTAssertEqual(calc(e, "=INDEX(COLUMN(Data!12:12),8192)"), .number(8192), "DIAG COLUMN phan tu giua")
        XCTAssertEqual(calc(e, "=COUNT(ROW(Data!B:B))"), .number(1_048_576), "DIAG COUNT ROW toan cot")
        XCTAssertEqual(calc(e, "=SUM(ROW(Data!B1:B1048576))"), .number(549_756_338_176), "DIAG SUM ROW vung tuong minh du cot")
        XCTAssertEqual(calc(e, "=SUM(ROW(Data!B2:B1048576))"), .number(549_756_338_175), "DIAG SUM ROW vung tuong minh tu hang 2")
        XCTAssertEqual(calc(e, "=SUM(COLUMN(Data!A12:XFD12))"), .number(134_225_920), "DIAG SUM COLUMN vung tuong minh du hang")
        XCTAssertEqual(calc(e, "=SUM(COLUMN(Data!B12:XFD12))"), .number(134_225_919), "DIAG SUM COLUMN vung tuong minh tu cot B")
        XCTAssertEqual(calc(e, "=SUMPRODUCT(ROW(Data!B:B))"), .number(549_756_338_176), "DIAG SUMPRODUCT ROW toan cot")
        XCTAssertEqual(calc(e, "=SUM(SEQUENCE(1048576))"), .number(549_756_338_176), "DIAG SUM SEQUENCE 1048576")
        XCTAssertEqual(calc(e, "=COUNT(ROW(Data!B2:B1048576))"), .number(1_048_575), "DIAG COUNT ROW tu hang 2")
        XCTAssertEqual(calc(e, "=SUMPRODUCT(--(ROW(Data!B:B)>1048576))"), .number(0), "DIAG ROW khong phan tu vuot 1048576")
        XCTAssertEqual(calc(e, "=SUMPRODUCT(--(ROW(Data!B:B)=1048576))"), .number(1), "DIAG ROW phan tu 1048576 dung mot lan")
        XCTAssertEqual(calc(e, "=SUMPRODUCT(--(COLUMN(Data!12:12)=16384))"), .number(1), "DIAG COLUMN phan tu 16384 dung mot lan")
        XCTAssertEqual(calc(e, "=SUMPRODUCT(--(COLUMN(Data!12:12)=8192))"), .number(1), "DIAG COLUMN phan tu 8192 dung mot lan")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,4096))"), .number(8_390_656), "DIAG tong phan tu COLUMN 4096 dau")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,6144))"), .number(18_877_440), "DIAG tong phan tu COLUMN 6144 dau")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,8191))"), .number(33_550_336), "DIAG tong phan tu COLUMN 8191 dau")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,8193))"), .number(33_566_721), "DIAG tong phan tu COLUMN 8193 dau")
        XCTAssertEqual(calc(e, "=SUM(ROW(Data!B:B))"), .number(549_756_338_176), "SUM(ROW(toan cot)) du 1048576 hang")
        XCTAssertEqual(calc(e, "=SUM(COLUMN(Data!12:12))"), .number(134_225_920), "SUM(COLUMN(toan hang)) du 16384 cot")
        XCTAssertEqual(calc(e, "=@Data!12:12", sheet: "Data", at: "J20"), .number(3), "@ toan hang cung cot J")
        XCTAssertEqual(calc(e, "=SUM(Data!B:B)", sheet: "Data", at: "H3"), .number(200), "SUM toan cot dat tren cung sheet ngoai cot B")

        // --- Duong tham chieu LET/INDEX tren toan cot ---
        XCTAssertEqual(calc(e, "=LET(x,Data!B:B,SUM(x))"), .number(200), "LET giu toan cot")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,Data!B:B,Data!D:D))"), .number(200), "IF nhanh toan cot")
        XCTAssertEqual(calc(e, "=SUM(IFERROR(Data!B:B,0))"), .number(200), "IFERROR toan cot")
        XCTAssertEqual(calc(e, "=SUM(FILTER(Data!B:B,Data!B:B>25))"), .number(170), "FILTER toan cot cat theo dieu kien")
        XCTAssertEqual(calc(e, "=SUM(UNIQUE(Data!B:B))"), .number(150), "UNIQUE toan cot gom trung + trong")
        XCTAssertEqual(calc(e, "=COUNTA(UNIQUE(Data!B:B))"), .number(7), "UNIQUE toan cot: hang trong giu .empty theo quy uoc engine lat 387 (Excel hien 0 -> P1 cau 67)")

        // --- CSE tren toan cot/hang: cat theo vung dich ---
        nearGrid426(e, "=Data!B:B", "AA1:AA3", [.string("Gia"), .number(10), .number(20)], "CSE toan cot cat 3 o dau")
        nearGrid426(e, "=ROW(Data!B:B)", "AB1:AB3", [.number(1), .number(2), .number(3)], "CSE ROW toan cot")
        nearGrid426(e, "=COLUMN(Data!12:12)", "AC1:AE1", [.number(1), .number(2), .number(3)], "CSE COLUMN toan hang")
        nearGrid426(e, "=Data!B:B*2", "AD1:AD3", [.error("#VALUE!"), .number(20), .number(40)], "CSE toan cot nhan 2, chu loi")

        // --- Tu tham chieu: SUM toan cot dat trong chinh cot do la vong ---
        e.setFormula("=SUM(B:B)", sheet: "Data", at: "B10")
        e.recalculate()
        XCTAssertTrue(e.circularCells.contains { $0.sheet == "Data" && $0.ref.a1 == "B10" },
                      "SUM(B:B) tai B10 phai bi danh dau vong (circular)")
    }

    /// DIAG lat 426: khoanh phan tu bat thuong trong day COLUMN(12:12)
    /// (tong TAKE 8192 thua 8192; TAKE 6144 dung, TAKE 8191 thua 8192).
    func testWholeColumnRowDiag() throws {
        let e = make426Engine()
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,8191))"), .number(33_550_336), "DIAG TAKE 8191 sach")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,8192))"), .number(33_558_528), "DIAG TAKE 8192 sach")
        XCTAssertEqual(calc(e, "=ROW(Data!B:B)", sheet: "KQ", at: "A1"), .number(1), "DIAG dat tran ROW tai KQ A1")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,8191))"), .number(33_550_336), "DIAG TAKE 8191 sau tran A1")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,8192))"), .number(33_558_528), "DIAG TAKE 8192 sau tran A1")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,7168))"), .number(25_693_696), "DIAG TAKE 7168")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,7680))"), .number(29_495_040), "DIAG TAKE 7680")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,7936))"), .number(31_494_016), "DIAG TAKE 7936")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,8064))"), .number(32_518_080), "DIAG TAKE 8064")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,8128))"), .number(33_036_256), "DIAG TAKE 8128")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,8160))"), .number(33_296_880), "DIAG TAKE 8160")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,8176))"), .number(33_427_576), "DIAG TAKE 8176")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,8184))"), .number(33_493_020), "DIAG TAKE 8184")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,8188))"), .number(33_525_766), "DIAG TAKE 8188")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,8190))"), .number(33_542_145), "DIAG TAKE 8190")
        XCTAssertEqual(calc(e, "=INDEX(COLUMN(Data!12:12),8191)"), .number(8191), "DIAG INDEX COLUMN 8191 truc tiep")
        XCTAssertEqual(calc(e, "=INDEX(TAKE(COLUMN(Data!12:12),,8192),8191)"), .number(8191), "DIAG INDEX tren TAKE 8191")
        XCTAssertEqual(calc(e, "=COLUMNS(TAKE(COLUMN(Data!12:12),,8191))"), .number(8191), "DIAG COLUMNS TAKE 8191")
        XCTAssertEqual(calc(e, "=SUM(TAKE(COLUMN(Data!12:12),,-8193))"), .number(100_675_584), "DIAG TAKE cuoi 8193")
        XCTAssertEqual(calc(e, "=INDEX(TAKE(COLUMN(Data!12:12),,8191),8191)"), .number(8191), "DIAG INDEX TAKE8191 phan tu 8191")
        XCTAssertEqual(calc(e, "=SUM(TAKE(SEQUENCE(1,16384),,8191))"), .number(33_550_336), "DIAG SUM TAKE SEQUENCE 8191")
        XCTAssertEqual(calc(e, "=AVERAGE(TAKE(COLUMN(Data!12:12),,8191))"), .number(4096), "DIAG AVERAGE TAKE COLUMN 8191")
        XCTAssertEqual(calc(e, "=SUMPRODUCT(TAKE(COLUMN(Data!12:12),,8191))"), .number(33_550_336), "DIAG SUMPRODUCT TAKE COLUMN 8191")
        XCTAssertEqual(calc(e, "=SUM(TAKE(TRANSPOSE(ROW(Data!B1:B16384)),,8191))"), .number(33_550_336), "DIAG SUM TAKE TRANSPOSE ROW 8191")
        XCTAssertEqual(calc(e, "=SUM(SEQUENCE(1,8191))"), .number(33_550_336), "DIAG SUM SEQUENCE ngang 8191")
        XCTAssertEqual(calc(e, "=SUM(SEQUENCE(8191))"), .number(33_550_336), "DIAG SUM SEQUENCE doc 8191")
        XCTAssertEqual(calc(e, "=AVERAGE(SEQUENCE(1,8191))"), .number(4096), "DIAG AVERAGE SEQUENCE 8191")
        XCTAssertEqual(calc(e, "=MAX(TAKE(COLUMN(Data!12:12),,8191))"), .number(8191), "DIAG MAX TAKE COLUMN 8191")
        XCTAssertEqual(calc(e, "=COUNT(TAKE(COLUMN(Data!12:12),,8191))"), .number(8191), "DIAG COUNT TAKE COLUMN 8191")
        XCTAssertEqual(calc(e, "=SUM(TAKE(SEQUENCE(1,16384),,8190))"), .number(33_542_145), "DIAG SUM TAKE SEQUENCE 8190")
        XCTAssertEqual(calc(e, "=SUM(TAKE(SEQUENCE(1,16384),,8192))"), .number(33_558_528), "DIAG SUM TAKE SEQUENCE 8192")
        XCTAssertEqual(calc(e, "=SUM(SEQUENCE(1,4096))"), .number(8_390_656), "DIAG SUM SEQUENCE 4096")
        XCTAssertEqual(calc(e, "=SUM(SEQUENCE(1,8192))"), .number(33_558_528), "DIAG SUM SEQUENCE 8192")
        XCTAssertEqual(calc(e, "=SUM(SEQUENCE(1,16384))"), .number(134_225_920), "DIAG SUM SEQUENCE 16384")
        XCTAssertEqual(calc(e, "=SUM(SEQUENCE(1,8191))"), .number(33_550_336), "DIAG SUM SEQUENCE 8191 lan hai")
        XCTAssertEqual(calc(e, "=SUM(SEQUENCE(1,8191),SEQUENCE(1,1))"), .number(33_550_337), "DIAG SUM SEQUENCE 8191 hai doi so")
        XCTAssertEqual(calc(e, "=SUMSQ(SEQUENCE(1,8191))"), .number(183_218_384_896), "DIAG SUMSQ SEQUENCE 8191")
    }
}
