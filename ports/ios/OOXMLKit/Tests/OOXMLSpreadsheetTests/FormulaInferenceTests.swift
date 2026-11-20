import XCTest
@testable import OOXMLSpreadsheet

/// M7 lát 68: CONFIDENCE.NORM/T, Z.TEST, F.TEST, T.TEST, CHISQ.TEST,
/// PHI, GAUSS (kiểm định giả thuyết / khoảng tin cậy).
/// Giá trị kỳ vọng lấy từ scipy 1.11.4 (stats.norm/t/f/chi2).
/// Lỗi theo tài liệu Microsoft; LibreOffice khác ở ca lỗi miền
/// (probe-lat68: LO trả #VALUE! thay cho #NUM!, #DIV/0! thay cho #N/A;
/// CHISQ.TEST 1 hàng LO làm goodness-of-fit, Swift #NUM! theo df = 0).
final class FormulaInferenceTests: XCTestCase {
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

    /// A = 1..5, B = 3,5,7,9,11, C = 1..5, D = 2,4,5,4,5,
    /// E = 5,5,5,5,5 (hằng số), F1 = 1 (một điểm).
    var samples: [String: CellValue] {
        ["A1": n(1), "A2": n(2), "A3": n(3), "A4": n(4), "A5": n(5),
         "B1": n(3), "B2": n(5), "B3": n(7), "B4": n(9), "B5": n(11),
         "C1": n(1), "C2": n(2), "C3": n(3), "C4": n(4), "C5": n(5),
         "D1": n(2), "D2": n(4), "D3": n(5), "D4": n(4), "D5": n(5),
         "E1": n(5), "E2": n(5), "E3": n(5), "E4": n(5), "E5": n(5),
         "F1": n(1)]
    }

    /// Bảng CHISQ 2x2 (thực tế G1:H2, kỳ vọng I1:J2), 2x3 (G4:I5 / K4:M5),
    /// 1x3 (G7:I7 / K7:M7), kỳ vọng 0 (G9:H10 / I9:J10), kỳ vọng âm (K1:L2).
    var chisq: [String: CellValue] {
        ["G1": n(10), "H1": n(20), "G2": n(20), "H2": n(10),
         "I1": n(15), "J1": n(15), "I2": n(15), "J2": n(15),
         "G4": n(8), "H4": n(12), "I4": n(20), "G5": n(12), "H5": n(8), "I5": n(20),
         "K4": n(10), "L4": n(10), "M4": n(20), "K5": n(10), "L5": n(10), "M5": n(20),
         "G7": n(10), "H7": n(20), "I7": n(30),
         "K7": n(15), "L7": n(20), "M7": n(25),
         "G9": n(10), "H9": n(20), "G10": n(20), "H10": n(10),
         "I9": n(0), "J9": n(15), "I10": n(15), "J10": n(15),
         "K1": n(-15), "L1": n(15), "K2": n(15), "L2": n(15)]
    }

    func testConfidenceNorm() {
        XCTAssertEqual(num("CONFIDENCE.NORM(0.05,2,100)"), 0.3919927969080108, accuracy: 1e-9)
        XCTAssertEqual(num("CONFIDENCE.NORM(0.01,1.5,25)"), 0.7727487910646701, accuracy: 1e-9)
        XCTAssertEqual(num("CONFIDENCE.NORM(0.1,5,16)"), 2.0560670336893403, accuracy: 1e-9)
        XCTAssertEqual(num("CONFIDENCE(0.05,2,100)"), 0.3919927969080108, accuracy: 1e-9, "bí danh cũ")
        XCTAssertEqual(num("CONFIDENCE.NORM(0.05,2,100.9)"), 0.3919927969080108, accuracy: 1e-9, "size cắt về nguyên")
        XCTAssertEqual(calc("CONFIDENCE.NORM(0,2,100)"), err("#NUM!"), "alpha = 0")
        XCTAssertEqual(calc("CONFIDENCE.NORM(1,2,100)"), err("#NUM!"), "alpha = 1")
        XCTAssertEqual(calc("CONFIDENCE.NORM(0.05,0,100)"), err("#NUM!"), "sd = 0")
        XCTAssertEqual(calc("CONFIDENCE.NORM(0.05,2,0)"), err("#NUM!"), "size = 0")
        XCTAssertEqual(calc("CONFIDENCE.NORM(0.05,2,0.5)"), err("#NUM!"), "size cắt về 0")
    }

    func testConfidenceT() {
        XCTAssertEqual(num("CONFIDENCE.T(0.05,2,10)"), 1.4307138119051444, accuracy: 1e-9)
        XCTAssertEqual(num("CONFIDENCE.T(0.05,1,5)"), 1.2416639982037665, accuracy: 1e-9)
        XCTAssertEqual(num("CONFIDENCE.T(0.01,3,30)"), 1.5097347366295042, accuracy: 1e-9)
        XCTAssertEqual(calc("CONFIDENCE.T(0.05,2,1)"), err("#NUM!"), "size = 1 → df = 0")
        XCTAssertEqual(calc("CONFIDENCE.T(0.05,2,0)"), err("#NUM!"), "size = 0")
        XCTAssertEqual(calc("CONFIDENCE.T(0,2,10)"), err("#NUM!"), "alpha = 0")
        XCTAssertEqual(calc("CONFIDENCE.T(0.05,-2,10)"), err("#NUM!"), "sd < 0")
    }

    func testZTest() {
        XCTAssertEqual(num("Z.TEST(A1:A5,3)", samples), 0.5, accuracy: 1e-12)
        XCTAssertEqual(num("Z.TEST(A1:A5,4)", samples), 0.9213503964748574, accuracy: 1e-9)
        XCTAssertEqual(num("Z.TEST(A1:A5,4,2)", samples), 0.8682237613585136, accuracy: 1e-9)
        XCTAssertEqual(num("Z.TEST(A1:A5,2,1)", samples), 0.012673659338734126, accuracy: 1e-9)
        XCTAssertEqual(num("Z.TEST(B1:B5,7)", samples), 0.5, accuracy: 1e-12)
        XCTAssertEqual(num("ZTEST(A1:A5,4)", samples), 0.9213503964748574, accuracy: 1e-9, "bí danh cũ")
        XCTAssertEqual(calc("Z.TEST(A1:A5,3,0)", samples), err("#NUM!"), "sigma = 0")
        XCTAssertEqual(calc("Z.TEST(A1:A5,3,-1)", samples), err("#NUM!"), "sigma < 0")
        XCTAssertEqual(calc("Z.TEST(F1:F1,1)", samples), err("#DIV/0!"), "1 điểm, không sigma")
        XCTAssertEqual(calc("Z.TEST(E1:E5,5)", samples), err("#DIV/0!"), "mảng hằng số, không sigma")
        XCTAssertEqual(calc("Z.TEST(Z1:Z5,3)", samples), err("#N/A"), "mảng rỗng")
    }

    func testFTest() {
        XCTAssertEqual(num("F.TEST(B1:B5,A1:A5)", samples), 0.208, accuracy: 1e-9)
        XCTAssertEqual(num("F.TEST(A1:A5,B1:B5)", samples), 0.208, accuracy: 1e-9, "đảo vai trò, cùng p")
        XCTAssertEqual(num("F.TEST(D1:D5,C1:C5)", samples), 0.6328125, accuracy: 1e-9)
        XCTAssertEqual(num("F.TEST(A1:A5,A1:A5)", samples), 1.0, accuracy: 1e-12)
        XCTAssertEqual(num("FTEST(B1:B5,A1:A5)", samples), 0.208, accuracy: 1e-9, "bí danh cũ")
        XCTAssertEqual(calc("F.TEST(E1:E5,A1:A5)", samples), err("#DIV/0!"), "var = 0")
        XCTAssertEqual(calc("F.TEST(F1:F1,A1:A5)", samples), err("#DIV/0!"), "1 điểm")
        XCTAssertEqual(calc("F.TEST(Z1:Z5,A1:A5)", samples), err("#DIV/0!"), "mảng rỗng")
    }

    func testTTestPaired() {
        XCTAssertEqual(num("T.TEST(B1:B5,A1:A5,2,1)", samples), 0.004812678330044227, accuracy: 1e-9)
        XCTAssertEqual(num("T.TEST(B1:B5,A1:A5,1,1)", samples), 0.0024063391650221136, accuracy: 1e-9)
        XCTAssertEqual(num("T.TEST(D1:D5,C1:C5,2,1)", samples), 0.08900934250008564, accuracy: 1e-9)
        XCTAssertEqual(num("TTEST(B1:B5,A1:A5,2,1)", samples), 0.004812678330044227, accuracy: 1e-9, "bí danh cũ")
        XCTAssertEqual(calc("T.TEST(B1:B4,A1:A5,2,1)", samples), err("#N/A"), "cặp khác cỡ")
        XCTAssertEqual(calc("T.TEST(A1:A5,A1:A5,2,1)", samples), err("#DIV/0!"), "hiệu = 0, sd = 0")
        XCTAssertEqual(calc("T.TEST(F1:F1,A1:A5,2,1)", samples), err("#N/A"), "cặp khác cỡ (1 vs 5)")
    }

    func testTTestTwoSample() {
        XCTAssertEqual(num("T.TEST(B1:B5,A1:A5,2,2)", samples), 0.03526520347508, accuracy: 1e-9)
        XCTAssertEqual(num("T.TEST(B1:B5,A1:A5,1,2)", samples), 0.01763260173754, accuracy: 1e-9)
        XCTAssertEqual(num("T.TEST(B1:B5,A1:A5,2,3)", samples), 0.04546461897093042, accuracy: 1e-9)
        XCTAssertEqual(num("T.TEST(D1:D5,C1:C5,2,2)", samples), 0.2959993049157026, accuracy: 1e-9)
        XCTAssertEqual(num("T.TEST(D1:D5,C1:C5,2,3)", samples), 0.29795168786685805, accuracy: 1e-9)
        XCTAssertEqual(calc("T.TEST(B1:B5,A1:A5,3,1)", samples), err("#NUM!"), "tails = 3")
        XCTAssertEqual(calc("T.TEST(B1:B5,A1:A5,2,4)", samples), err("#NUM!"), "type = 4")
        XCTAssertEqual(calc("T.TEST(F1:F1,A1:A5,2,2)", samples), err("#DIV/0!"), "mẫu 1 điểm")
        XCTAssertEqual(calc("T.TEST(E1:E5,E1:E5,2,2)", samples), err("#DIV/0!"), "hai mẫu hằng số bằng nhau")
        XCTAssertEqual(calc("T.TEST(E1:E5,E1:E5,2,3)", samples), err("#DIV/0!"), "Welch, se = 0")
    }

    func testChisqTest() {
        XCTAssertEqual(num("CHISQ.TEST(G1:H2,I1:J2)", chisq), 0.009823274507519235, accuracy: 1e-9)
        XCTAssertEqual(num("CHISQ.TEST(G4:I5,K4:M5)", chisq), 0.4493289641172217, accuracy: 1e-9)
        XCTAssertEqual(num("CHITEST(G1:H2,I1:J2)", chisq), 0.009823274507519235, accuracy: 1e-9, "bí danh cũ")
        XCTAssertEqual(calc("CHISQ.TEST(G7:I7,K7:M7)", chisq), err("#NUM!"), "1 hàng → df = 0 (LO làm goodness-of-fit, chờ #11)")
        XCTAssertEqual(calc("CHISQ.TEST(G9:H10,I9:J10)", chisq), err("#DIV/0!"), "kỳ vọng = 0")
        XCTAssertEqual(calc("CHISQ.TEST(G1:H2,K1:L2)", chisq), err("#NUM!"), "kỳ vọng âm (LO trả 1, chờ #11)")
        XCTAssertEqual(calc("CHISQ.TEST(G1:H2,I1:I2)", chisq), err("#N/A"), "khác cỡ")
    }

    func testPhiGauss() {
        XCTAssertEqual(num("PHI(0)"), 0.3989422804014327, accuracy: 1e-12)
        XCTAssertEqual(num("PHI(1)"), 0.24197072451914337, accuracy: 1e-9)
        XCTAssertEqual(num("PHI(-1)"), 0.24197072451914337, accuracy: 1e-9)
        XCTAssertEqual(num("PHI(2)"), 0.05399096651318805, accuracy: 1e-9)
        XCTAssertEqual(num("GAUSS(0)"), 0.0, accuracy: 1e-12)
        XCTAssertEqual(num("GAUSS(1)"), 0.3413447460685429, accuracy: 1e-9)
        XCTAssertEqual(num("GAUSS(-1)"), -0.3413447460685429, accuracy: 1e-9)
        XCTAssertEqual(num("GAUSS(1.96)"), 0.4750021048517795, accuracy: 1e-9)
    }
}
