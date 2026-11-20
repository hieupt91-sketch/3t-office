import XCTest
@testable import OOXMLSpreadsheet

/// M7 lát 79: tên tương thích cũ (trước Excel 2010) + CEILING.PRECISE /
/// FLOOR.PRECISE / ISO.CEILING / TRUNC / GAMMALN(.PRECISE) (INBOX-MAC #17).
/// Tên cũ là bí danh của các hàm .DIST: NORMDIST→NORM.DIST,
/// NORMSDIST→NORM.S.DIST(z,TRUE), LOGNORMDIST→LOGNORM.DIST(...,TRUE),
/// BETADIST→BETA.DIST(...,TRUE), CHIDIST→CHISQ.DIST.RT, CHIINV→CHISQ.INV.RT,
/// FDIST→F.DIST.RT, FINV→F.INV.RT, TDIST(tails 1/2)→T.DIST.RT/T.DIST.2T,
/// TINV→T.INV.2T, CRITBINOM→BINOM.INV, NEGBINOMDIST/HYPGEOMDIST→.DIST(...,FALSE).
/// Giá trị kỳ vọng theo Excel 2016 (tests/functions/golden-batch1-math.json,
/// golden-batch2-stats.json); đối chiếu LibreOffice 24.2.7.2 trong probe-lat79.
final class FormulaCompatLegacyTests: XCTestCase {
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

    // MARK: Phân phối chuẩn (tên cũ)

    func testNormLegacy() {
        XCTAssertEqual(num("NORMDIST(0.5,0,1,TRUE)"), 0.6914624612740131, accuracy: 1e-12)
        XCTAssertEqual(num("NORMDIST(0.5,0,1,FALSE)"), 0.3520653267642995, accuracy: 1e-12)
        XCTAssertEqual(num("NORMSDIST(0.5)"), 0.6914624612740131, accuracy: 1e-12)
        XCTAssertEqual(num("NORMSDIST(-1)"), 0.15865525393145707, accuracy: 1e-12)
        XCTAssertEqual(num("NORMINV(0.6,10,2)"), 10.5066942062716, accuracy: 1e-9)
        XCTAssertEqual(num("NORMSINV(0.6)"), 0.2533471031357998, accuracy: 1e-9)
        XCTAssertEqual(calc("=NORMDIST(0.5,0,1,TRUE)"), calc("=NORM.DIST(0.5,0,1,TRUE)"),
                       "bí danh phải bằng hàm mới")
        XCTAssertEqual(calc("=NORMSDIST(0.5)"), calc("=NORM.S.DIST(0.5,TRUE)"),
                       "bí danh phải bằng hàm mới")
        XCTAssertEqual(calc("=NORMDIST(0,0,0,TRUE)"), err("#NUM!"), "sd = 0")
        XCTAssertEqual(calc("=NORMDIST(0.5,0,1)"), err("#VALUE!"), "thiếu cumulative")
        XCTAssertEqual(calc("=NORMINV(0,0,1)"), err("#NUM!"), "p = 0")
        XCTAssertEqual(calc("=NORMSINV(1.5)"), err("#NUM!"), "p > 1")
        XCTAssertEqual(calc("=NORMSDIST()"), err("#VALUE!"), "thiếu đối số")
    }

    // MARK: Log-chuẩn / mũ / Weibull (tên cũ)

    func testLognormExponWeibullLegacy() {
        XCTAssertEqual(num("LOGNORMDIST(2,0,1)"), 0.7558914042144174, accuracy: 1e-9)
        XCTAssertEqual(num("LOGINV(0.7,0,1)"), 1.6894457434840042, accuracy: 1e-9)
        XCTAssertEqual(num("LOGINV(LOGNORMDIST(2.5,1,0.7),1,0.7)"), 2.5, accuracy: 1e-9, "đi-về")
        XCTAssertEqual(num("EXPONDIST(0.5,3,TRUE)"), 0.7768698398515702, accuracy: 1e-12)
        XCTAssertEqual(num("EXPONDIST(0.5,3,FALSE)"), 0.6693904804452895, accuracy: 1e-12)
        XCTAssertEqual(num("WEIBULL(2,1.5,3,TRUE)"), 0.41977020402532705, accuracy: 1e-12)
        XCTAssertEqual(num("WEIBULL(2,1.5,3,FALSE)"), 0.2368778222828562, accuracy: 1e-12)
        XCTAssertEqual(calc("=LOGNORMDIST(2,0,1)"), calc("=LOGNORM.DIST(2,0,1,TRUE)"),
                       "bí danh phải bằng hàm mới")
        XCTAssertEqual(calc("=WEIBULL(2,1.5,3,FALSE)"), calc("=WEIBULL.DIST(2,1.5,3,FALSE)"),
                       "bí danh phải bằng hàm mới")
        XCTAssertEqual(calc("=LOGNORMDIST(0,0,1)"), err("#NUM!"), "x = 0")
        XCTAssertEqual(calc("=LOGINV(0,0,1)"), err("#NUM!"), "p = 0")
        XCTAssertEqual(calc("=EXPONDIST(0.5,0,TRUE)"), err("#NUM!"), "lambda = 0")
        XCTAssertEqual(calc("=WEIBULL(-1,1,1,TRUE)"), err("#NUM!"), "x < 0")
    }

    // MARK: Gamma / beta + GAMMALN (tên cũ)

    func testGammaBetaLegacy() {
        XCTAssertEqual(num("GAMMALN(5)"), 3.1780538303479458, accuracy: 1e-12)
        XCTAssertEqual(num("GAMMALN(0.5)"), 0.5723649429247001, accuracy: 1e-12)
        XCTAssertEqual(num("GAMMALN.PRECISE(10.5)"), 13.940625219403762, accuracy: 1e-12)
        XCTAssertEqual(num("GAMMADIST(2,3,1,TRUE)"), 0.3233235838169366, accuracy: 1e-9)
        XCTAssertEqual(num("GAMMADIST(2,3,1,FALSE)"), 0.2706705664732254, accuracy: 1e-12)
        XCTAssertEqual(num("GAMMAINV(0.9,5,2)"), 15.987179172105261, accuracy: 1e-9)
        XCTAssertEqual(num("BETADIST(0.4,2,3)"), 0.5248, accuracy: 1e-12)
        XCTAssertEqual(num("BETADIST(0.4,2,3,0,1)"), 0.5248, accuracy: 1e-12, "khoảng [0,1] tường minh")
        XCTAssertEqual(num("BETAINV(0.2,3,4)"), 0.2686491542206679, accuracy: 1e-9)
        XCTAssertEqual(calc("=GAMMADIST(2,3,1,TRUE)"), calc("=GAMMA.DIST(2,3,1,TRUE)"),
                       "bí danh phải bằng hàm mới")
        XCTAssertEqual(calc("=BETADIST(0.4,2,3)"), calc("=BETA.DIST(0.4,2,3,TRUE)"),
                       "bí danh phải bằng hàm mới")
        XCTAssertEqual(calc("=GAMMALN(0)"), err("#NUM!"), "x = 0")
        XCTAssertEqual(calc("=GAMMALN(-1)"), err("#NUM!"), "x < 0")
        XCTAssertEqual(calc("=GAMMALN.PRECISE(0)"), err("#NUM!"), "x = 0")
        XCTAssertEqual(calc("=GAMMADIST(2,0,1,TRUE)"), err("#NUM!"), "alpha = 0")
        XCTAssertEqual(calc("=BETADIST(2,2,3)"), err("#NUM!"), "x ngoài [0,1]")
        XCTAssertEqual(calc("=BETAINV(1.5,3,4)"), err("#NUM!"), "p > 1")
    }

    // MARK: Chi-square / F (tên cũ)

    func testChiSqFLegacy() {
        XCTAssertEqual(num("CHIDIST(5,2)"), 0.0820849986238988, accuracy: 1e-9)
        XCTAssertEqual(num("CHIINV(0.1,6)"), 10.64464067566842, accuracy: 1e-9)
        XCTAssertEqual(num("FDIST(1.5,3,7)"), 0.2958089192964377, accuracy: 1e-9)
        XCTAssertEqual(num("FINV(0.1,2,9)"), 3.006452417400265, accuracy: 1e-9)
        XCTAssertEqual(calc("=CHIDIST(5,2)"), calc("=CHISQ.DIST.RT(5,2)"),
                       "bí danh phải bằng hàm mới")
        XCTAssertEqual(calc("=FDIST(1.5,3,7)"), calc("=F.DIST.RT(1.5,3,7)"),
                       "bí danh phải bằng hàm mới")
        XCTAssertEqual(calc("=CHIDIST(-1,2)"), err("#NUM!"), "x < 0")
        XCTAssertEqual(calc("=CHIINV(0,6)"), err("#NUM!"), "p = 0")
        XCTAssertEqual(calc("=FDIST(1.5,0,7)"), err("#NUM!"), "df1 = 0")
        XCTAssertEqual(calc("=FINV(0,2,9)"), err("#NUM!"), "p = 0")
    }

    // MARK: t (tên cũ)

    func testTLegacy() {
        XCTAssertEqual(num("TDIST(2,10,1)"), 0.0366940173853702, accuracy: 1e-9)
        XCTAssertEqual(num("TDIST(2,10,2)"), 0.0733880347707404, accuracy: 1e-9)
        XCTAssertEqual(num("TINV(0.1,15)"), 1.7530503556925723, accuracy: 1e-9)
        XCTAssertEqual(calc("=TDIST(2,10,1)"), calc("=T.DIST.RT(2,10)"), "tails = 1")
        XCTAssertEqual(calc("=TDIST(2,10,2)"), calc("=T.DIST.2T(2,10)"), "tails = 2")
        XCTAssertEqual(calc("=TINV(0.1,15)"), calc("=T.INV.2T(0.1,15)"), "bí danh phải bằng hàm mới")
        XCTAssertEqual(calc("=TDIST(2,10,3)"), err("#NUM!"), "tails = 3")
        XCTAssertEqual(calc("=TDIST(2,10,0)"), err("#NUM!"), "tails = 0")
        XCTAssertEqual(calc("=TDIST(-1,10,1)"), err("#NUM!"), "x < 0")
        XCTAssertEqual(calc("=TDIST(2,0,1)"), err("#NUM!"), "df = 0")
        XCTAssertEqual(calc("=TINV(0,15)"), err("#NUM!"), "p = 0")
        XCTAssertEqual(calc("=TINV(1.5,15)"), err("#NUM!"), "p > 1")
    }

    // MARK: Phân phối rời rạc (tên cũ)

    func testDiscreteLegacy() {
        XCTAssertEqual(num("BINOMDIST(5,10,0.5,FALSE)"), 0.24609375000000008, accuracy: 1e-12)
        XCTAssertEqual(num("BINOMDIST(5,10,0.5,TRUE)"), 0.623046875, accuracy: 1e-12)
        XCTAssertEqual(num("CRITBINOM(20,0.3,0.9)"), 9, accuracy: 1e-12)
        XCTAssertEqual(num("POISSON(2,4,TRUE)"), 0.2381033055535443, accuracy: 1e-12)
        XCTAssertEqual(num("POISSON(2,4,FALSE)"), 0.14652511110987343, accuracy: 1e-12)
        XCTAssertEqual(num("NEGBINOMDIST(2,3,0.5)"), 0.1875, accuracy: 1e-12)
        XCTAssertEqual(num("HYPGEOMDIST(1,4,6,15)"), 0.3692307692307693, accuracy: 1e-12)
        XCTAssertEqual(calc("=BINOMDIST(5,10,0.5,FALSE)"), calc("=BINOM.DIST(5,10,0.5,FALSE)"),
                       "bí danh phải bằng hàm mới")
        XCTAssertEqual(calc("=CRITBINOM(20,0.3,0.9)"), calc("=BINOM.INV(20,0.3,0.9)"),
                       "bí danh phải bằng hàm mới")
        XCTAssertEqual(calc("=NEGBINOMDIST(2,3,0.5)"), calc("=NEGBINOM.DIST(2,3,0.5,FALSE)"),
                       "bí danh phải bằng hàm mới")
        XCTAssertEqual(calc("=HYPGEOMDIST(1,4,6,15)"), calc("=HYPGEOM.DIST(1,4,6,15,FALSE)"),
                       "bí danh phải bằng hàm mới")
        XCTAssertEqual(calc("=BINOMDIST(11,10,0.5,FALSE)"), err("#NUM!"), "k > n")
        XCTAssertEqual(calc("=CRITBINOM(20,1.5,0.9)"), err("#NUM!"), "p > 1")
        XCTAssertEqual(calc("=POISSON(2,0,TRUE)"), err("#NUM!"), "mean = 0")
        XCTAssertEqual(calc("=NEGBINOMDIST(-1,3,0.5)"), err("#NUM!"), "x < 0")
        XCTAssertEqual(calc("=HYPGEOMDIST(5,4,6,15)"), err("#NUM!"), "k > kMax")
    }

    // MARK: CEILING.PRECISE / FLOOR.PRECISE / ISO.CEILING

    func testPreciseCeilFloor() {
        XCTAssertEqual(num("CEILING.PRECISE(4.2)"), 5, accuracy: 1e-12)
        XCTAssertEqual(num("CEILING.PRECISE(-4.2)"), -4, accuracy: 1e-12)
        XCTAssertEqual(num("CEILING.PRECISE(4.2,-2)"), 6, accuracy: 1e-12, "dấu significance bị bỏ qua")
        XCTAssertEqual(num("CEILING.PRECISE(4.2,2)"), 6, accuracy: 1e-12)
        XCTAssertEqual(num("CEILING.PRECISE(0)"), 0, accuracy: 1e-12)
        XCTAssertEqual(num("CEILING.PRECISE(4.2,0)"), 0, accuracy: 1e-12)
        XCTAssertEqual(num("ISO.CEILING(4.2)"), 5, accuracy: 1e-12)
        XCTAssertEqual(num("ISO.CEILING(-4.2)"), -4, accuracy: 1e-12)
        XCTAssertEqual(num("ISO.CEILING(4.2,2)"), 6, accuracy: 1e-12)
        XCTAssertEqual(num("FLOOR.PRECISE(4.8)"), 4, accuracy: 1e-12)
        XCTAssertEqual(num("FLOOR.PRECISE(-4.2)"), -5, accuracy: 1e-12)
        XCTAssertEqual(num("FLOOR.PRECISE(4.8,2)"), 4, accuracy: 1e-12)
        XCTAssertEqual(num("FLOOR.PRECISE(-4.2,2)"), -6, accuracy: 1e-12)
        XCTAssertEqual(num("FLOOR.PRECISE(0)"), 0, accuracy: 1e-12)
        XCTAssertEqual(calc("=CEILING.PRECISE()"), err("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc("=CEILING.PRECISE(1,1,1)"), err("#VALUE!"), "thừa đối số")
        XCTAssertEqual(calc("=FLOOR.PRECISE(\"x\")"), err("#VALUE!"), "không phải số")
        XCTAssertEqual(calc("=ISO.CEILING(\"x\")"), err("#VALUE!"), "không phải số")
    }

    // MARK: TRUNC

    func testTrunc() {
        XCTAssertEqual(num("TRUNC(8.9)"), 8, accuracy: 1e-12)
        XCTAssertEqual(num("TRUNC(-8.9)"), -8, accuracy: 1e-12)
        XCTAssertEqual(num("TRUNC(8.912,2)"), 8.91, accuracy: 1e-12)
        XCTAssertEqual(num("TRUNC(-8.912,2)"), -8.91, accuracy: 1e-12)
        XCTAssertEqual(num("TRUNC(123.456,-1)"), 120, accuracy: 1e-12)
        XCTAssertEqual(num("TRUNC(-123.456,-1)"), -120, accuracy: 1e-12)
        XCTAssertEqual(num("TRUNC(123.456,0)"), 123, accuracy: 1e-12)
        XCTAssertEqual(num("TRUNC(0.5)"), 0, accuracy: 1e-12)
        XCTAssertEqual(num("TRUNC(-0.5)"), 0, accuracy: 1e-12)
        XCTAssertEqual(num("TRUNC(8.912,2.9)"), 8.91, accuracy: 1e-12, "num_digits cắt về nguyên")
        XCTAssertEqual(calc("=TRUNC(\"x\")"), err("#VALUE!"), "không phải số")
        XCTAssertEqual(calc("=TRUNC()"), err("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc("=TRUNC(1,2,3)"), err("#VALUE!"), "thừa đối số")
    }
}
