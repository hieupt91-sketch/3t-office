import XCTest
@testable import OOXMLSpreadsheet

/// M7 lát 67: LOGNORM.DIST/LOGNORM.INV, GAMMA.DIST/GAMMA.INV,
/// BETA.DIST/BETA.INV, WEIBULL.DIST (phân phối log-chuẩn / gamma / beta / Weibull).
/// Giá trị kỳ vọng lấy từ scipy 1.11.4 (stats.lognorm/gamma/beta/weibull_min).
final class FormulaLognormGammaBetaTests: XCTestCase {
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

    func testGammaOfWholeNumberIsExactFactorial() {
        var factorial = 1.0
        for x in 1...23 {
            if x > 1 { factorial *= Double(x - 1) }
            XCTAssertEqual(calc("GAMMA(\(x))"), n(factorial), "GAMMA(\(x))")
        }
        XCTAssertEqual(num("GAMMA(2.5)"), 1.329340388179137, accuracy: 1e-12)
        XCTAssertEqual(num("GAMMA(24)") / (factorial * 23), 1, accuracy: 1e-12)
    }

    func testLognormDist() {
        XCTAssertEqual(num("LOGNORM.DIST(1,0,1,TRUE)"), 0.5, accuracy: 1e-12)
        XCTAssertEqual(num("LOGNORM.DIST(1,0,1,FALSE)"), 0.3989422804014327, accuracy: 1e-9)
        XCTAssertEqual(num("LOGNORM.DIST(2,0,1,TRUE)"), 0.7558914042144173, accuracy: 1e-9)
        XCTAssertEqual(num("LOGNORM.DIST(0.5,0,1,TRUE)"), 0.24410859578558275, accuracy: 1e-9)
        XCTAssertEqual(num("LOGNORM.DIST(10,2,0.5,TRUE)"), 0.7274670383157374, accuracy: 1e-9)
        XCTAssertEqual(num("LOGNORM.DIST(3,1,0.5,FALSE)"), 0.260838872701926, accuracy: 1e-9)
        XCTAssertEqual(calc("LOGNORM.DIST(0,0,1,TRUE)"), err("#NUM!"), "x = 0")
        XCTAssertEqual(calc("LOGNORM.DIST(-1,0,1,TRUE)"), err("#NUM!"), "x < 0")
        XCTAssertEqual(calc("LOGNORM.DIST(1,0,0,TRUE)"), err("#NUM!"), "sd = 0")
        XCTAssertEqual(calc("LOGNORM.DIST(1,0,-1,TRUE)"), err("#NUM!"), "sd < 0")
    }

    func testLognormInv() {
        XCTAssertEqual(num("LOGNORM.INV(0.5,0,1)"), 1.0, accuracy: 1e-12)
        XCTAssertEqual(num("LOGNORM.INV(0.975,0,1)"), 7.099071384231335, accuracy: 1e-9)
        XCTAssertEqual(num("LOGNORM.INV(0.025,0,1)"), 0.14086349409321744, accuracy: 1e-9)
        XCTAssertEqual(num("LOGNORM.INV(0.9,2,0.5)"), 14.02407902761348, accuracy: 1e-9)
        XCTAssertEqual(num("LOGNORM.INV(LOGNORM.DIST(2.5,1,0.7,TRUE),1,0.7)"), 2.5, accuracy: 1e-9, "đi-về")
        XCTAssertEqual(calc("LOGNORM.INV(0,0,1)"), err("#NUM!"), "p = 0")
        XCTAssertEqual(calc("LOGNORM.INV(1,0,1)"), err("#NUM!"), "p = 1")
        XCTAssertEqual(calc("LOGNORM.INV(1.5,0,1)"), err("#NUM!"), "p > 1")
        XCTAssertEqual(calc("LOGNORM.INV(0.5,0,0)"), err("#NUM!"), "sd = 0")
    }

    func testGammaDist() {
        XCTAssertEqual(num("GAMMA.DIST(2,3,2,TRUE)"), 0.08030139707139418, accuracy: 1e-9)
        XCTAssertEqual(num("GAMMA.DIST(2,3,2,FALSE)"), 0.09196986029286058, accuracy: 1e-9)
        XCTAssertEqual(num("GAMMA.DIST(0,3,2,TRUE)"), 0.0, accuracy: 1e-12)
        XCTAssertEqual(num("GAMMA.DIST(0,1,2,FALSE)"), 0.5, accuracy: 1e-12)
        XCTAssertEqual(num("GAMMA.DIST(5,2,1,TRUE)"), 0.9595723180054873, accuracy: 1e-9)
        XCTAssertEqual(num("GAMMA.DIST(1,0.5,1,FALSE)"), 0.2075537487102974, accuracy: 1e-9)
        XCTAssertEqual(calc("GAMMA.DIST(-1,3,2,TRUE)"), err("#NUM!"), "x < 0")
        XCTAssertEqual(calc("GAMMA.DIST(2,0,2,TRUE)"), err("#NUM!"), "alpha = 0")
        XCTAssertEqual(calc("GAMMA.DIST(2,3,0,TRUE)"), err("#NUM!"), "beta = 0")
        XCTAssertEqual(calc("GAMMA.DIST(0,0.5,2,FALSE)"), err("#NUM!"), "pdf vô hạn")
    }

    func testGammaInv() {
        XCTAssertEqual(num("GAMMA.INV(0.5,3,2)"), 5.348120627447118, accuracy: 1e-9)
        XCTAssertEqual(num("GAMMA.INV(0.95,3,2)"), 12.591587243743977, accuracy: 1e-9)
        XCTAssertEqual(num("GAMMA.INV(0.05,2,1)"), 0.35536151069866195, accuracy: 1e-9)
        XCTAssertEqual(num("GAMMA.INV(0,3,2)"), 0, accuracy: 1e-12)
        XCTAssertEqual(num("GAMMA.INV(GAMMA.DIST(4,3,2,TRUE),3,2)"), 4, accuracy: 1e-9, "đi-về")
        XCTAssertEqual(calc("GAMMA.INV(1,3,2)"), err("#NUM!"), "p = 1")
        XCTAssertEqual(calc("GAMMA.INV(-0.1,3,2)"), err("#NUM!"), "p < 0")
        XCTAssertEqual(calc("GAMMA.INV(0.5,0,2)"), err("#NUM!"), "alpha = 0")
    }

    func testBetaDist() {
        XCTAssertEqual(num("BETA.DIST(0.5,2,3,TRUE)"), 0.6875, accuracy: 1e-12)
        XCTAssertEqual(num("BETA.DIST(0.5,2,3,FALSE)"), 1.5, accuracy: 1e-9)
        XCTAssertEqual(num("BETA.DIST(0.25,2,5,TRUE)"), 0.466064453125, accuracy: 1e-9)
        XCTAssertEqual(num("BETA.DIST(1,2,3,TRUE,0,2)"), 0.6875, accuracy: 1e-12, "khoảng [0,2]")
        XCTAssertEqual(num("BETA.DIST(0.75,3,2,TRUE)"), 0.73828125, accuracy: 1e-9)
        XCTAssertEqual(num("BETA.DIST(0,2,3,TRUE)"), 0.0, accuracy: 1e-12)
        XCTAssertEqual(num("BETA.DIST(1,2,3,TRUE)"), 1.0, accuracy: 1e-12)
        XCTAssertEqual(num("BETA.DIST(0,1,1,FALSE)"), 1.0, accuracy: 1e-12)
        XCTAssertEqual(calc("BETA.DIST(1.5,2,3,TRUE)"), err("#NUM!"), "x > B")
        XCTAssertEqual(calc("BETA.DIST(-0.1,2,3,TRUE)"), err("#NUM!"), "x < A")
        XCTAssertEqual(calc("BETA.DIST(0.5,0,3,TRUE)"), err("#NUM!"), "alpha = 0")
        XCTAssertEqual(calc("BETA.DIST(0.5,2,3,TRUE,2,1)"), err("#NUM!"), "A >= B")
        XCTAssertEqual(calc("BETA.DIST(0,0.5,2,FALSE)"), err("#NUM!"), "pdf vô hạn")
    }

    func testBetaInv() {
        XCTAssertEqual(num("BETA.INV(0.5,2,3)"), 0.3857275681323895, accuracy: 1e-9)
        XCTAssertEqual(num("BETA.INV(0.95,2,5)"), 0.5818034092520259, accuracy: 1e-9)
        XCTAssertEqual(num("BETA.INV(0.5,2,3,0,2)"), 0.771455136264779, accuracy: 1e-9, "khoảng [0,2]")
        XCTAssertEqual(num("BETA.INV(0,2,3)"), 0, accuracy: 1e-12)
        XCTAssertEqual(num("BETA.INV(1,2,3)"), 1, accuracy: 1e-12)
        XCTAssertEqual(num("BETA.INV(BETA.DIST(0.4,2,3,TRUE),2,3)"), 0.4, accuracy: 1e-9, "đi-về")
        XCTAssertEqual(calc("BETA.INV(-0.1,2,3)"), err("#NUM!"), "p < 0")
        XCTAssertEqual(calc("BETA.INV(1.1,2,3)"), err("#NUM!"), "p > 1")
        XCTAssertEqual(calc("BETA.INV(0.5,0,3)"), err("#NUM!"), "alpha = 0")
    }

    func testWeibullDist() {
        XCTAssertEqual(num("WEIBULL.DIST(1,2,1,TRUE)"), 0.6321205588285577, accuracy: 1e-9)
        XCTAssertEqual(num("WEIBULL.DIST(1,2,1,FALSE)"), 0.7357588823428848, accuracy: 1e-9)
        XCTAssertEqual(num("WEIBULL.DIST(2,1.5,1,TRUE)"), 0.9408942534380438, accuracy: 1e-9)
        XCTAssertEqual(num("WEIBULL.DIST(0,2,1,TRUE)"), 0.0, accuracy: 1e-12)
        XCTAssertEqual(num("WEIBULL.DIST(0,1,2,FALSE)"), 0.5, accuracy: 1e-12)
        XCTAssertEqual(num("WEIBULL.DIST(0,2,1,FALSE)"), 0.0, accuracy: 1e-12)
        XCTAssertEqual(num("WEIBULL.DIST(3,2,2,FALSE)"), 0.1580988368427965, accuracy: 1e-9)
        XCTAssertEqual(calc("WEIBULL.DIST(-1,2,1,TRUE)"), err("#NUM!"), "x < 0")
        XCTAssertEqual(calc("WEIBULL.DIST(1,0,1,TRUE)"), err("#NUM!"), "alpha = 0")
        XCTAssertEqual(calc("WEIBULL.DIST(1,2,0,TRUE)"), err("#NUM!"), "beta = 0")
        XCTAssertEqual(calc("WEIBULL.DIST(0,0.5,1,FALSE)"), err("#NUM!"), "pdf vô hạn")
    }
}
