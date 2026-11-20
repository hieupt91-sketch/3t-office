import XCTest
@testable import OOXMLSpreadsheet

/// M7 lát 66: T.DIST/T.DIST.2T/T.DIST.RT/T.INV/T.INV.2T, CHISQ.DIST/
/// CHISQ.DIST.RT/CHISQ.INV/CHISQ.INV.RT, F.DIST/F.DIST.RT/F.INV/F.INV.RT,
/// EXPON.DIST (phân phối liên tục t / chi-square / F / mũ).
/// Giá trị kỳ vọng lấy từ scipy 1.11.4 (stats.t/chi2/f/expon).
final class FormulaContinuousDistTests: XCTestCase {
    func n(_ d: Double) -> CellValue { .number(d) }
    func err(_ e: String) -> CellValue { .error(e) }

    func calc(_ formula: String) -> CellValue {
        let e = FormulaEngine()
        e.addSheet("Sheet1")
        e.setFormula(formula, sheet: "Sheet1", at: "Z99")
        e.recalculate()
        return e.value(sheet: "Sheet1", at: "Z99")
    }

    func num(_ formula: String) -> Double {
        if case .number(let d) = calc(formula) { return d }
        XCTFail("mong số, nhận \(calc(formula)) cho \(formula)")
        return .nan
    }

    func testTDist() {
        XCTAssertEqual(num("T.DIST(1,10,TRUE)"), 0.82955343384897, accuracy: 1e-9)
        XCTAssertEqual(num("T.DIST(1,10,FALSE)"), 0.23036198922913867, accuracy: 1e-9)
        XCTAssertEqual(num("T.DIST(0,10,TRUE)"), 0.5, accuracy: 1e-12)
        XCTAssertEqual(num("T.DIST(-1.5,5,TRUE)"), 0.09695184012123657, accuracy: 1e-9)
        XCTAssertEqual(num("T.DIST(2,30,FALSE)"), 0.056852275047197844, accuracy: 1e-9)
        XCTAssertEqual(num("T.DIST(0.5,1,TRUE)"), 0.6475836176504333, accuracy: 1e-9)
        XCTAssertEqual(num("T.DIST(1,10.9,TRUE)"), 0.82955343384897, accuracy: 1e-9, "df cắt về nguyên")
        XCTAssertEqual(calc("T.DIST(1,0,TRUE)"), err("#NUM!"), "df = 0")
        XCTAssertEqual(calc("T.DIST(1,0.5,TRUE)"), err("#NUM!"), "df cắt về 0")
        XCTAssertEqual(calc("T.DIST(1,-2,TRUE)"), err("#NUM!"), "df < 0")
    }

    func testTDist2TAndRT() {
        XCTAssertEqual(num("T.DIST.2T(1.5,10)"), 0.16450732644544017, accuracy: 1e-9)
        XCTAssertEqual(num("T.DIST.2T(0,10)"), 1, accuracy: 1e-12)
        XCTAssertEqual(num("T.DIST.2T(2.5,5)"), 0.054490099342376204, accuracy: 1e-9)
        XCTAssertEqual(calc("T.DIST.2T(-1,10)"), err("#NUM!"), "x < 0")
        XCTAssertEqual(num("T.DIST.RT(1,10)"), 0.17044656615103004, accuracy: 1e-9)
        XCTAssertEqual(num("T.DIST.RT(0,10)"), 0.5, accuracy: 1e-12)
        XCTAssertEqual(calc("T.DIST.RT(-0.5,10)"), err("#NUM!"), "x < 0")
    }

    func testTInv() {
        XCTAssertEqual(num("T.INV(0.95,10)"), 1.8124611228107335, accuracy: 1e-9)
        XCTAssertEqual(num("T.INV(0.025,10)"), -2.2281388519649385, accuracy: 1e-9)
        XCTAssertEqual(num("T.INV(0.5,5)"), 0, accuracy: 1e-9)
        XCTAssertEqual(num("T.INV(0.975,30)"), 2.0422724563012373, accuracy: 1e-9)
        XCTAssertEqual(num("T.INV(T.DIST(1.7,8,TRUE),8)"), 1.7, accuracy: 1e-9, "đi-về")
        XCTAssertEqual(calc("T.INV(0,10)"), err("#NUM!"), "p = 0")
        XCTAssertEqual(calc("T.INV(1,10)"), err("#NUM!"), "p = 1")
        XCTAssertEqual(calc("T.INV(1.5,10)"), err("#NUM!"), "p > 1")
        XCTAssertEqual(num("T.INV.2T(0.05,10)"), 2.2281388519649385, accuracy: 1e-9)
        XCTAssertEqual(num("T.INV.2T(1,10)"), 0, accuracy: 1e-9)
        XCTAssertEqual(num("T.INV.2T(0.01,5)"), 4.032142983557536, accuracy: 1e-9)
        XCTAssertEqual(calc("T.INV.2T(0,10)"), err("#NUM!"), "p = 0")
        XCTAssertEqual(calc("T.INV.2T(1.5,10)"), err("#NUM!"), "p > 1")
    }

    func testChisqDist() {
        XCTAssertEqual(num("CHISQ.DIST(5,10,TRUE)"), 0.10882198108584877, accuracy: 1e-9)
        XCTAssertEqual(num("CHISQ.DIST(5,10,FALSE)"), 0.0668009428905426, accuracy: 1e-9)
        XCTAssertEqual(num("CHISQ.DIST(0,10,TRUE)"), 0, accuracy: 1e-12)
        XCTAssertEqual(num("CHISQ.DIST(10,5,TRUE)"), 0.9247647538534878, accuracy: 1e-9)
        XCTAssertEqual(num("CHISQ.DIST(3,1,FALSE)"), 0.05139344326792309, accuracy: 1e-9)
        XCTAssertEqual(calc("CHISQ.DIST(-1,10,TRUE)"), err("#NUM!"), "x < 0")
        XCTAssertEqual(calc("CHISQ.DIST(0,1,FALSE)"), err("#NUM!"), "pdf vô hạn tại x = 0, df = 1")
        XCTAssertEqual(calc("CHISQ.DIST(5,0,TRUE)"), err("#NUM!"), "df = 0")
        XCTAssertEqual(num("CHISQ.DIST.RT(5,10)"), 0.8911780189141513, accuracy: 1e-9)
        XCTAssertEqual(num("CHISQ.DIST.RT(0,10)"), 1, accuracy: 1e-12)
        XCTAssertEqual(calc("CHISQ.DIST.RT(-1,10)"), err("#NUM!"), "x < 0")
    }

    func testChisqInv() {
        XCTAssertEqual(num("CHISQ.INV(0.95,10)"), 18.307038053275146, accuracy: 1e-9)
        XCTAssertEqual(num("CHISQ.INV(0.05,5)"), 1.1454762260617692, accuracy: 1e-9)
        XCTAssertEqual(num("CHISQ.INV(0,10)"), 0, accuracy: 1e-12)
        XCTAssertEqual(num("CHISQ.INV(0.5,10)"), 9.34181776559197, accuracy: 1e-9)
        XCTAssertEqual(num("CHISQ.INV(CHISQ.DIST(7,9,TRUE),9)"), 7, accuracy: 1e-9, "đi-về")
        XCTAssertEqual(calc("CHISQ.INV(1,10)"), err("#NUM!"), "p = 1")
        XCTAssertEqual(calc("CHISQ.INV(-0.1,10)"), err("#NUM!"), "p < 0")
        XCTAssertEqual(num("CHISQ.INV.RT(0.05,10)"), 18.30703805327515, accuracy: 1e-9)
        XCTAssertEqual(num("CHISQ.INV.RT(1,10)"), 0, accuracy: 1e-12)
        XCTAssertEqual(calc("CHISQ.INV.RT(0,10)"), err("#NUM!"), "p = 0")
    }

    func testFDist() {
        XCTAssertEqual(num("F.DIST(2,5,10,TRUE)"), 0.8358050491002613, accuracy: 1e-9)
        XCTAssertEqual(num("F.DIST(2,5,10,FALSE)"), 0.16200574218011457, accuracy: 1e-9)
        XCTAssertEqual(num("F.DIST(1,5,10,TRUE)"), 0.5348805734622, accuracy: 1e-9)
        XCTAssertEqual(num("F.DIST(0,5,10,TRUE)"), 0, accuracy: 1e-12)
        XCTAssertEqual(num("F.DIST(0.5,2,3,FALSE)"), 0.4871392896287467, accuracy: 1e-9)
        XCTAssertEqual(calc("F.DIST(-1,5,10,TRUE)"), err("#NUM!"), "x < 0")
        XCTAssertEqual(calc("F.DIST(0,1,5,FALSE)"), err("#NUM!"), "pdf vô hạn tại x = 0, d1 = 1")
        XCTAssertEqual(calc("F.DIST(2,0,10,TRUE)"), err("#NUM!"), "d1 = 0")
        XCTAssertEqual(calc("F.DIST(2,5,0,TRUE)"), err("#NUM!"), "d2 = 0")
        XCTAssertEqual(num("F.DIST.RT(2,5,10)"), 0.1641949508997387, accuracy: 1e-9)
        XCTAssertEqual(num("F.DIST.RT(0,5,10)"), 1, accuracy: 1e-12)
    }

    func testFInv() {
        XCTAssertEqual(num("F.INV(0.95,5,10)"), 3.3258345304130112, accuracy: 1e-9)
        XCTAssertEqual(num("F.INV(0.05,5,10)"), 0.21119042878234498, accuracy: 1e-9)
        XCTAssertEqual(num("F.INV(0,5,10)"), 0, accuracy: 1e-12)
        XCTAssertEqual(num("F.INV(0.5,5,10)"), 0.9319331608510479, accuracy: 1e-9)
        XCTAssertEqual(num("F.INV(F.DIST(2.5,4,7,TRUE),4,7)"), 2.5, accuracy: 1e-9, "đi-về")
        XCTAssertEqual(calc("F.INV(1,5,10)"), err("#NUM!"), "p = 1")
        XCTAssertEqual(num("F.INV.RT(0.05,5,10)"), 3.3258345304130112, accuracy: 1e-9)
        XCTAssertEqual(num("F.INV.RT(1,5,10)"), 0, accuracy: 1e-12)
        XCTAssertEqual(calc("F.INV.RT(0,5,10)"), err("#NUM!"), "p = 0")
    }

    func testExponDist() {
        XCTAssertEqual(num("EXPON.DIST(1,2,FALSE)"), 0.27067056647322535, accuracy: 1e-9)
        XCTAssertEqual(num("EXPON.DIST(1,2,TRUE)"), 0.8646647167633873, accuracy: 1e-9)
        XCTAssertEqual(num("EXPON.DIST(0,2,TRUE)"), 0, accuracy: 1e-12)
        XCTAssertEqual(num("EXPON.DIST(0,2,FALSE)"), 2, accuracy: 1e-12)
        XCTAssertEqual(num("EXPON.DIST(3,0.5,TRUE)"), 0.7768698398515702, accuracy: 1e-9)
        XCTAssertEqual(calc("EXPON.DIST(-1,2,TRUE)"), err("#NUM!"), "x < 0")
        XCTAssertEqual(calc("EXPON.DIST(1,0,TRUE)"), err("#NUM!"), "lambda = 0")
        XCTAssertEqual(calc("EXPON.DIST(1,-1,TRUE)"), err("#NUM!"), "lambda < 0")
    }
}
