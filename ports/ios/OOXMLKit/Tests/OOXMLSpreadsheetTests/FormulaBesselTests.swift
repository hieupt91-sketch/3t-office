import XCTest
import OOXMLTestSupport
@testable import OOXMLSpreadsheet

/// M7 lát 73: BESSELI / BESSELJ / BESSELK / BESSELY (INBOX-MAC #17).
/// Hàm Bessel cấp nguyên n ≥ 0 (Excel cắt cụt n không nguyên; n < 0 → #NUM!;
/// BESSELK/BESSELY yêu cầu x > 0). Chuẩn Excel (tài liệu MS + giá trị
/// tham chiếu chuẩn); các ca x lớn (Miller/Hankel/tiệm cận) đối chiếu
/// LibreOffice 24.2.7.2 trong probe-lat73.
final class FormulaBesselTests: XCTestCase {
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

    func testBesselI() {
        XCTAssertEqual(num("BESSELI(1,0)"), 1.2660658777520082, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELI(1,1)"), 0.565159103992485, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELI(1,2)"), 0.135747669767038, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELI(2,0)"), 2.2795853023360673, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELI(0,0)"), 1, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELI(0,1)"), 0, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELI(5,0)"), 27.23987182360445, accuracy: 1e-9)
        XCTAssertEqual(num("BESSELI(-1,1)"), -0.565159103992485, accuracy: 1e-12)
        // n không nguyên → cắt cụt về 2.
        XCTAssertEqual(num("BESSELI(1,2.9)"), 0.135747669767038, accuracy: 1e-12)
    }

    func testBesselJ() {
        XCTAssertEqual(num("BESSELJ(1,0)"), 0.7651976865579666, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELJ(1,1)"), 0.4400505857449335, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELJ(2,0)"), 0.22389077914123562, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELJ(2,1)"), 0.5767248077568734, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELJ(5,2)"), 0.0465651162777523, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELJ(0,0)"), 1, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELJ(0,2)"), 0, accuracy: 1e-12)
        // J_n(−x) = (−1)^n · J_n(x).
        XCTAssertEqual(num("BESSELJ(-2,1)"), -0.5767248077568734, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELJ(-2,0)"), 0.22389077914123562, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELJ(2,2.9)"), num("BESSELJ(2,2)"), accuracy: 1e-12)
    }

    func testBesselK() {
        XCTAssertEqual(num("BESSELK(1,0)"), 0.421024438240708, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELK(1,1)"), 0.6019072301972346, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELK(2,0)"), 0.113893872749533, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELK(2,1)"), 0.139865881816522, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELK(0.5,0)"), 0.924419071227666, accuracy: 1e-12)
        // K_2(1) = K_0(1) + 2·K_1(1) (truy hồi thuận).
        XCTAssertEqual(num("BESSELK(1,2)"), 1.6248388986351774, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELK(1,2.9)"), 1.6248388986351774, accuracy: 1e-12)
    }

    func testBesselY() {
        XCTAssertEqual(num("BESSELY(1,0)"), 0.088256964215677, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELY(1,1)"), -0.781212821300529, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELY(2,0)"), 0.510375672649745, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELY(2,1)"), -0.107032431540938, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELY(1,2)"), num("BESSELY(1,2.9)"), accuracy: 1e-12)
    }

    func testBesselLargeX() {
        // Giá trị kiểm chứng độc lập bằng mpmath 30 chữ số (probe-lat73):
        // J(20,·) qua Miller; J(60/100,·) qua Hankel; K(10/20,·) qua
        // tiệm cận; Y(15/20,·) qua Hankel; I(20,0) qua chuỗi đỉnh.
        XCTAssertEqual(num("BESSELJ(20,0)"), 0.16702466434058315, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELJ(20,1)"), 0.066833124175850046, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELJ(60,0)"), -0.09147180408906187, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELJ(60,2)"), 0.093025083547667413, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELJ(100,0)"), 0.019985850304223122, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELJ(100,3)"), 0.076284201720331943, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELK(10,0)"), 1.7780062316167652e-5, accuracy: 1e-14)
        XCTAssertEqual(num("BESSELK(10,1)"), 1.8648773453825585e-5, accuracy: 1e-14)
        XCTAssertEqual(num("BESSELK(20,0)"), 5.7412378153365243e-10, accuracy: 1e-18)
        XCTAssertEqual(num("BESSELK(20,3)"), 7.1489666920154838e-10, accuracy: 1e-18)
        XCTAssertEqual(num("BESSELY(10,0)"), 0.055671167283599391, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELY(10,1)"), 0.24901542420695388, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELY(15,0)"), 0.20546429603891826, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELY(20,1)"), -0.1655116143625213, accuracy: 1e-12)
        XCTAssertEqual(num("BESSELI(20,0)"), 43558282.559553533, accuracy: 1e-2)
        XCTAssertEqual(num("BESSELI(10,3)"), 1758.3807166108532, accuracy: 1e-9)
    }

    func testBesselErrors() {
        XCTAssertEqual(calc("BESSELI(1,-1)"), err("#NUM!"))
        // n = −0.5 cắt cụt về 0 (trước khi kiểm n < 0) → J_0(1) hợp lệ.
        XCTAssertEqual(num("BESSELJ(1,-0.5)"), 0.7651976865579666, accuracy: 1e-12)
        XCTAssertEqual(calc("BESSELK(1,-2)"), err("#NUM!"))
        XCTAssertEqual(calc("BESSELY(1,-1)"), err("#NUM!"))
        XCTAssertEqual(calc("BESSELK(0,0)"), err("#NUM!"))
        XCTAssertEqual(calc("BESSELK(-1,0)"), err("#NUM!"))
        XCTAssertEqual(calc("BESSELY(0,0)"), err("#NUM!"))
        XCTAssertEqual(calc("BESSELY(-1,0)"), err("#NUM!"))
        XCTAssertEqual(calc("BESSELI(\"x\",0)"), err("#VALUE!"))
        XCTAssertEqual(calc("BESSELJ(1,\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("BESSELI(1)"), err("#VALUE!"))
        XCTAssertEqual(calc("BESSELJ(1,0,0)"), err("#VALUE!"))
    }
}
