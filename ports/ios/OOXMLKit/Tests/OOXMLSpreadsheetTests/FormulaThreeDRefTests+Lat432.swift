import XCTest
@testable import OOXMLSpreadsheet

// M7 lat 432: MO TRUC THAM CHIEU 3D (S1:S3!A1:A5) - tong hop + tham
// chieu/tra cuu 71 ten, guong lat 426 tren truc toan cot/hang (tiep
// lat 431, truc toan cot/hang khep 515/515). Ky vong theo hanh vi
// Excel: chi nhom ham Microsoft liet ke nhan tham chieu 3D (SUM,
// AVERAGE, AVERAGEA, COUNT, COUNTA, MAX, MAXA, MIN, MINA, PRODUCT,
// STDEV/STDEVA/STDEVP/STDEVPA, VAR/VARA/VARP/VARPA + ten moi
// STDEV.S/P, VAR.S/P) moi tinh tren luoi xep chong 3 sheet; ham
// tong hop khac (tieu chi, SUMPRODUCT/SUMSQ/SUMX, trung tam/phan
// tan/thu tu) va tra cuu (MATCH/VLOOKUP/XLOOKUP/LOOKUP/HLOOKUP/
// XMATCH) tren 3D -> #VALUE!; INDEX dung area_num chon sheet,
// ROWS/COLUMNS tra kich thuoc mot vung, AREAS dem sheet, INDIRECT
// chuoi 3D -> #REF!. So ky vong tinh doc lap bang Python
// (statistics tren 15 gia tri xep chong), khong chep output engine.
// LO 24.2 rieng NOT RUN.
extension FormulaThreeDRefTests {

    /// Engine lat 432: S1/S2/S3 cung hinh A1:C5.
    /// A: S1 10..50, S2 1..5, S3 100..500 (xep chong 15 so, tong
    /// 1665, trung binh 111, max 500, min 1).
    /// B: chu/logic/loi/trong/so (COUNT so=4, COUNTA=12, SUM loi
    /// #DIV/0! sheet dau).
    /// C: chu/logic/so/trong khong loi cho ho A (12 gia tri A:
    /// 0,1,5,7 / 0,0,3,0 / 2.5,1,4,9; trung binh 2.708333...).
    /// Ten Gia3D = S1:S3!A1:A5.
    func make432Engine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("S1")
        e.addSheet("S2")
        e.addSheet("S3")
        e.addSheet("KQ")
        func col(_ sheet: String, _ letter: String, _ vals: [CellValue]) {
            for (i, v) in vals.enumerated() { e.setValue(v, sheet: sheet, at: "\(letter)\(i + 1)") }
        }
        func nums(_ xs: [Double]) -> [CellValue] { xs.map { .number($0) } }
        col("S1", "A", nums([10, 20, 30, 40, 50]))
        col("S2", "A", nums([1, 2, 3, 4, 5]))
        col("S3", "A", nums([100, 200, 300, 400, 500]))
        col("S1", "B", [.string("x"), .bool(true)])
        e.setFormula("=1/0", sheet: "S1", at: "B3")
        e.setValue(.number(7), sheet: "S1", at: "B5")
        col("S2", "B", [.string("y"), .bool(false), .number(3)])
        e.setValue(.string("8"), sheet: "S2", at: "B5")
        col("S3", "B", [.number(2.5), .bool(true)])
        e.setFormula("=NA()", sheet: "S3", at: "B4")
        e.setValue(.number(9), sheet: "S3", at: "B5")
        col("S1", "C", [.string("x"), .bool(true), .number(5)])
        e.setValue(.number(7), sheet: "S1", at: "C5")
        col("S2", "C", [.string("y"), .bool(false), .number(3)])
        e.setValue(.string("8"), sheet: "S2", at: "C5")
        col("S3", "C", [.number(2.5), .bool(true)])
        e.setValue(.number(4), sheet: "S3", at: "C4")
        e.setValue(.number(9), sheet: "S3", at: "C5")
        e.defineNameExpression("Gia3D", expr: try! FormulaParser.parse("=S1:S3!A1:A5"))
        return e
    }

    func testAggregateReferenceOn3DRefs() {
        let e = make432Engine()
        // --- Nhom Excel nhan 3D: tinh tren luoi xep chong ---
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1:A5)"), .number(1665), "PROBE SUM 3D (lat 432)")
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1)"), .number(111), "PROBE SUM 3D mot o (lat 432)")
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A:A)"), .number(1665), "PROBE SUM 3D toan cot (lat 432)")
        XCTAssertEqual(calc(e, "=AVERAGE(S1:S3!A1:A5)"), .number(111), "PROBE AVERAGE 3D (lat 432)")
        XCTAssertEqual(calc(e, "=COUNT(S1:S3!A1:A5)"), .number(15), "PROBE COUNT 3D (lat 432)")
        XCTAssertEqual(calc(e, "=COUNT(S1:S3!B1:B5)"), .number(4), "PROBE COUNT 3D bo loi/chu/logic (lat 432)")
        XCTAssertEqual(calc(e, "=COUNTA(S1:S3!B1:B5)"), .number(12), "PROBE COUNTA 3D dem loi (lat 432)")
        XCTAssertEqual(calc(e, "=MAX(S1:S3!A1:A5)"), .number(500), "PROBE MAX 3D (lat 432)")
        XCTAssertEqual(calc(e, "=MIN(S1:S3!A1:A5)"), .number(1), "PROBE MIN 3D (lat 432)")
        XCTAssertEqual(calc(e, "=PRODUCT(S1:S3!A1:A2)"), .number(8000000), "PROBE PRODUCT 3D (lat 432)")
        near(e, "=STDEV(S1:S3!A1:A5)", 162.73115427424636, accuracy: 1e-7, "PROBE STDEV 3D (lat 432)")
        near(e, "=STDEV.S(S1:S3!A1:A5)", 162.73115427424636, accuracy: 1e-7, "PROBE STDEV.S 3D (lat 432)")
        near(e, "=STDEVP(S1:S3!A1:A5)", 157.21323099535866, accuracy: 1e-7, "PROBE STDEVP 3D (lat 432)")
        near(e, "=STDEV.P(S1:S3!A1:A5)", 157.21323099535866, accuracy: 1e-7, "PROBE STDEV.P 3D (lat 432)")
        near(e, "=VAR(S1:S3!A1:A5)", 26481.428571428572, accuracy: 1e-5, "PROBE VAR 3D (lat 432)")
        near(e, "=VAR.S(S1:S3!A1:A5)", 26481.428571428572, accuracy: 1e-5, "PROBE VAR.S 3D (lat 432)")
        near(e, "=VARP(S1:S3!A1:A5)", 24716, accuracy: 1e-7, "PROBE VARP 3D (lat 432)")
        near(e, "=VAR.P(S1:S3!A1:A5)", 24716, accuracy: 1e-7, "PROBE VAR.P 3D (lat 432)")
        // Ho A tren cot C (chu=0, TRUE=1, FALSE=0, trong bo qua).
        near(e, "=AVERAGEA(S1:S3!C1:C5)", 2.7083333333333335, accuracy: 1e-12, "PROBE AVERAGEA 3D (lat 432)")
        XCTAssertEqual(calc(e, "=MAXA(S1:S3!C1:C5)"), .number(9), "PROBE MAXA 3D (lat 432)")
        XCTAssertEqual(calc(e, "=MINA(S1:S3!C1:C5)"), .number(0), "PROBE MINA 3D (lat 432)")
        near(e, "=STDEVA(S1:S3!C1:C5)", 3.0185662862098, accuracy: 1e-9, "PROBE STDEVA 3D (lat 432)")
        near(e, "=STDEVPA(S1:S3!C1:C5)", 2.8900571889766393, accuracy: 1e-9, "PROBE STDEVPA 3D (lat 432)")
        near(e, "=VARA(S1:S3!C1:C5)", 9.111742424242424, accuracy: 1e-9, "PROBE VARA 3D (lat 432)")
        near(e, "=VARPA(S1:S3!C1:C5)", 8.352430555555555, accuracy: 1e-9, "PROBE VARPA 3D (lat 432)")
        // Loi trong luoi xep chong lan (sheet dau truoc).
        XCTAssertEqual(calc(e, "=SUM(S1:S3!B1:B5)"), .error("#DIV/0!"), "PROBE SUM 3D loi lan (lat 432)")
        XCTAssertEqual(calc(e, "=MAX(S1:S3!B1:B5)"), .error("#DIV/0!"), "PROBE MAX 3D loi lan (lat 432)")
        XCTAssertEqual(calc(e, "=AVERAGE(S1:S3!B1:B5)"), .error("#DIV/0!"), "PROBE AVERAGE 3D loi lan (lat 432)")
        // SUBTOTAL nhan 3D nhu Excel (can Windows xac nhan qua P1).
        XCTAssertEqual(calc(e, "=SUBTOTAL(109,S1:S3!A1:A5)"), .number(1665), "PROBE SUBTOTAL 3D (lat 432)")
        // Ten 3D + hop nhat chua 3D.
        XCTAssertEqual(calc(e, "=SUM(Gia3D)"), .number(1665), "PROBE SUM ten 3D (lat 432)")
        XCTAssertEqual(calc(e, "=SUM((S1:S3!A1:A5,S1!A1))"), .number(1675), "PROBE SUM hop nhat 3D (lat 432)")

        // --- Nhom Excel KHONG nhan 3D -> #VALUE! ---
        for (f, m) in [
            ("=SUMIF(S1:S3!A1:A5,\">25\")", "SUMIF"),
            ("=SUMIFS(S1:S3!A1:A5,S1:S3!A1:A5,\">25\")", "SUMIFS"),
            ("=COUNTIF(S1:S3!A1:A5,\">25\")", "COUNTIF"),
            ("=COUNTIFS(S1:S3!A1:A5,\">25\")", "COUNTIFS"),
            ("=AVERAGEIF(S1:S3!A1:A5,\">25\")", "AVERAGEIF"),
            ("=AVERAGEIFS(S1:S3!A1:A5,S1:S3!A1:A5,\">25\")", "AVERAGEIFS"),
            ("=MAXIFS(S1:S3!A1:A5,S1:S3!A1:A5,\">25\")", "MAXIFS"),
            ("=MINIFS(S1:S3!A1:A5,S1:S3!A1:A5,\">25\")", "MINIFS"),
            ("=COUNTBLANK(S1:S3!B1:B5)", "COUNTBLANK"),
            ("=SUMPRODUCT(S1:S3!A1:A5)", "SUMPRODUCT"),
            ("=SUMSQ(S1:S3!A1:A5)", "SUMSQ"),
            ("=SUMXMY2(S1:S3!A1:A5,S1:S3!A1:A5)", "SUMXMY2"),
            ("=SUMX2MY2(S1:S3!A1:A5,S1:S3!A1:A5)", "SUMX2MY2"),
            ("=SUMX2PY2(S1:S3!A1:A5,S1:S3!A1:A5)", "SUMX2PY2"),
            ("=MEDIAN(S1:S3!A1:A5)", "MEDIAN"),
            ("=MODE(S1:S3!A1:A5)", "MODE"),
            ("=MODE.SNGL(S1:S3!A1:A5)", "MODE.SNGL"),
            ("=LARGE(S1:S3!A1:A5,1)", "LARGE"),
            ("=SMALL(S1:S3!A1:A5,1)", "SMALL"),
            ("=PERCENTILE(S1:S3!A1:A5,0.5)", "PERCENTILE"),
            ("=PERCENTILE.INC(S1:S3!A1:A5,0.5)", "PERCENTILE.INC"),
            ("=PERCENTILE.EXC(S1:S3!A1:A5,0.5)", "PERCENTILE.EXC"),
            ("=QUARTILE(S1:S3!A1:A5,1)", "QUARTILE"),
            ("=QUARTILE.INC(S1:S3!A1:A5,1)", "QUARTILE.INC"),
            ("=QUARTILE.EXC(S1:S3!A1:A5,1)", "QUARTILE.EXC"),
            ("=PERCENTRANK(S1:S3!A1:A5,30)", "PERCENTRANK"),
            ("=RANK(30,S1:S3!A1:A5)", "RANK"),
            ("=RANK.EQ(30,S1:S3!A1:A5)", "RANK.EQ"),
            ("=RANK.AVG(30,S1:S3!A1:A5)", "RANK.AVG"),
            ("=GEOMEAN(S1:S3!A1:A5)", "GEOMEAN"),
            ("=HARMEAN(S1:S3!A1:A5)", "HARMEAN"),
            ("=TRIMMEAN(S1:S3!A1:A5,0.2)", "TRIMMEAN"),
            ("=DEVSQ(S1:S3!A1:A5)", "DEVSQ"),
            ("=AVEDEV(S1:S3!A1:A5)", "AVEDEV"),
            ("=KURT(S1:S3!A1:A5)", "KURT"),
            ("=SKEW(S1:S3!A1:A5)", "SKEW"),
            ("=SKEW.P(S1:S3!A1:A5)", "SKEW.P"),
            ("=MEDIAN(Gia3D)", "MEDIAN ten 3D"),
        ] {
            XCTAssertEqual(calc(e, f), .error("#VALUE!"), "PROBE \(m) 3D #VALUE! (lat 432)")
        }

        // --- Tham chieu/tra cuu tren 3D ---
        XCTAssertEqual(calc(e, "=INDEX(S1:S3!A1:A5,2,1,2)"), .number(2), "PROBE INDEX 3D area 2 (lat 432)")
        XCTAssertEqual(calc(e, "=INDEX(S1:S3!A1:A5,5,1,3)"), .number(500), "PROBE INDEX 3D area 3 (lat 432)")
        XCTAssertEqual(calc(e, "=INDEX(S1:S3!A1:A5,1,1)"), .number(10), "PROBE INDEX 3D area mac dinh (lat 432)")
        XCTAssertEqual(calc(e, "=INDEX(S1:S3!A1:A5,1,1,4)"), .error("#REF!"), "PROBE INDEX 3D area vuot (lat 432)")
        XCTAssertEqual(calc(e, "=ROWS(S1:S3!A1:A5)"), .number(5), "PROBE ROWS 3D (lat 432)")
        XCTAssertEqual(calc(e, "=COLUMNS(S1:S3!A1:B5)"), .number(2), "PROBE COLUMNS 3D (lat 432)")
        XCTAssertEqual(calc(e, "=AREAS(S1:S3!A1:A5)"), .number(3), "PROBE AREAS 3D (lat 432)")
        XCTAssertEqual(calc(e, "=ISREF(S1:S3!A1)"), .bool(true), "PROBE ISREF 3D (lat 432)")
        for (f, m) in [
            ("=MATCH(30,S1:S3!A1:A5,0)", "MATCH"),
            ("=XMATCH(30,S1:S3!A1:A5)", "XMATCH"),
            ("=VLOOKUP(30,S1:S3!A1:B5,1,FALSE)", "VLOOKUP"),
            ("=HLOOKUP(30,S1:S3!A1:E2,1,FALSE)", "HLOOKUP"),
            ("=LOOKUP(30,S1:S3!A1:A5)", "LOOKUP"),
            ("=XLOOKUP(30,S1:S3!A1:A5,S1:S3!A1:A5)", "XLOOKUP"),
            ("=OFFSET(S1:S3!A1,1,0)", "OFFSET"),
        ] {
            XCTAssertEqual(calc(e, f), .error("#VALUE!"), "PROBE \(m) 3D #VALUE! (lat 432)")
        }
        XCTAssertEqual(calc(e, "=INDIRECT(\"S1:S3!A1\")"), .error("#REF!"), "PROBE INDIRECT 3D #REF! (lat 432)")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"S1:S3!A1:A5\"))"), .error("#REF!"), "PROBE SUM INDIRECT 3D #REF! (lat 432)")
        XCTAssertEqual(calc(e, "=ROWS(INDIRECT(\"S1:S3!A1:A5\"))"), .error("#REF!"), "PROBE ROWS INDIRECT 3D #REF! (lat 432)")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"(S1:S3!A1:A5,S1!A1)\"))"), .error("#REF!"), "PROBE INDIRECT hop nhat 3D #REF! (lat 432)")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"S1:S1!A1:A5\"))"), .number(150), "PROBE INDIRECT 3D mot sheet (lat 432)")
        // Duong tham chieu: SUM qua INDEX area + LET giu 3D.
        XCTAssertEqual(calc(e, "=SUM(INDEX(S1:S3!A1:A5,0,0,2))"), .number(15), "PROBE SUM INDEX 3D area 2 (lat 432)")
        XCTAssertEqual(calc(e, "=LET(x,Gia3D,SUM(x))"), .number(1665), "PROBE LET ten 3D (lat 432)")
    }
}
