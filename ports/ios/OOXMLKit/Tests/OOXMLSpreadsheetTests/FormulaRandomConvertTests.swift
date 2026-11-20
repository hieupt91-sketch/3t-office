import XCTest
import OOXMLTestSupport
@testable import OOXMLSpreadsheet

/// M7 lát 76: RAND / RANDBETWEEN / EXACT / BASE / DECIMAL / SERIESSUM / HYPERLINK
/// (INBOX-MAC #17). Nhóm hàm còn thiếu của Excel 2016: ngẫu nhiên (chỉ kiểm tính
/// chất, không kiểm giá trị cụ thể), so sánh phân biệt hoa/thường, chuyển đổi cơ số
/// 2–36, chuỗi lũy thừa, liên kết. Đối chiếu LibreOffice 24.2.7.2 trong probe-lat76.
final class FormulaRandomConvertTests: XCTestCase {
    func n(_ d: Double) -> CellValue { .number(d) }
    func s(_ str: String) -> CellValue { .string(str) }
    func err(_ e: String) -> CellValue { .error(e) }

    func calc(_ formula: String, _ cells: [String: CellValue] = [:],
              _ formulas: [String: String] = [:]) -> CellValue {
        let e = FormulaEngine()
        e.addSheet("Sheet1")
        for (k, v) in cells { e.setValue(v, sheet: "Sheet1", at: k) }
        for (k, f) in formulas { e.setFormula(f, sheet: "Sheet1", at: k) }
        e.setFormula(formula, sheet: "Sheet1", at: "Z99")
        e.recalculate()
        return e.value(sheet: "Sheet1", at: "Z99")
    }

    func num(_ formula: String, _ cells: [String: CellValue] = [:],
             _ formulas: [String: String] = [:]) -> Double {
        if case .number(let d) = calc(formula, cells, formulas) { return d }
        XCTFail("mong số, nhận \(calc(formula, cells, formulas)) cho \(formula)")
        return .nan
    }

    func str(_ formula: String, _ cells: [String: CellValue] = [:],
             _ formulas: [String: String] = [:]) -> String {
        if case .string(let s) = calc(formula, cells, formulas) { return s }
        XCTFail("mong chuỗi, nhận \(calc(formula, cells, formulas)) cho \(formula)")
        return ""
    }

    func bl(_ formula: String, _ cells: [String: CellValue] = [:],
            _ formulas: [String: String] = [:]) -> Bool {
        if case .bool(let b) = calc(formula, cells, formulas) { return b }
        XCTFail("mong logic, nhận \(calc(formula, cells, formulas)) cho \(formula)")
        return false
    }

    // MARK: RAND / RANDBETWEEN — chỉ kiểm tính chất (không có giá trị cố định).

    func testRandInUnitInterval() {
        for _ in 0..<100 {
            let v = num("RAND()")
            XCTAssertTrue(v >= 0 && v < 1, "RAND() ngoài [0,1): \(v)")
        }
        XCTAssertEqual(calc("RAND(1)"), err("#VALUE!"))
        XCTAssertEqual(calc("RAND(\"x\")"), err("#VALUE!"))
    }

    func testRandBetween() {
        for _ in 0..<100 {
            XCTAssertEqual(num("RANDBETWEEN(5,5)"), 5, accuracy: 0)
            let v = num("RANDBETWEEN(1,10)")
            XCTAssertTrue(v >= 1 && v <= 10 && v == v.rounded(.towardZero),
                          "RANDBETWEEN(1,10) ngoài 1..10 hoặc không nguyên: \(v)")
            // Giới hạn cắt cụt về số nguyên: 1.9..2.9 chỉ cho 1 hoặc 2.
            let t = num("RANDBETWEEN(1.9,2.9)")
            XCTAssertTrue(t == 1 || t == 2, "RANDBETWEEN(1.9,2.9) = \(t)")
            let neg = num("RANDBETWEEN(-3,-1)")
            XCTAssertTrue(neg >= -3 && neg <= -1, "RANDBETWEEN(-3,-1) = \(neg)")
        }
        XCTAssertEqual(calc("RANDBETWEEN(10,1)"), err("#NUM!"))
        XCTAssertEqual(calc("RANDBETWEEN(\"a\",2)"), err("#VALUE!"))
        XCTAssertEqual(calc("RANDBETWEEN(1)"), err("#VALUE!"))
        XCTAssertEqual(calc("RANDBETWEEN(1,2,3)"), err("#VALUE!"))
    }

    // MARK: EXACT — phân biệt hoa/thường.

    func testExact() {
        XCTAssertTrue(bl("EXACT(\"abc\",\"abc\")"))
        XCTAssertFalse(bl("EXACT(\"abc\",\"Abc\")"))
        XCTAssertFalse(bl("EXACT(\"a\",\"a \")"))
        XCTAssertTrue(bl("EXACT(1,\"1\")"))
        XCTAssertTrue(bl("EXACT(1.5,\"1.5\")"))
        XCTAssertTrue(bl("EXACT(TRUE,\"TRUE\")"))
        XCTAssertTrue(bl("EXACT(\"\",\"\")"))
        XCTAssertTrue(bl("EXACT(A1,\"\")", ["A1": .empty]))
        XCTAssertFalse(bl("EXACT(\"Việt\",\"việt\")"))
        XCTAssertEqual(calc("EXACT(1/0,\"x\")"), err("#DIV/0!"))
        XCTAssertEqual(calc("EXACT(\"a\")"), err("#VALUE!"))
        XCTAssertEqual(calc("EXACT(\"a\",\"b\",\"c\")"), err("#VALUE!"))
    }

    // MARK: BASE — số → văn bản cơ số 2–36.

    func testBase() {
        XCTAssertEqual(str("BASE(255,16)"), "FF")
        XCTAssertEqual(str("BASE(255,16,4)"), "00FF")
        XCTAssertEqual(str("BASE(255,2)"), "11111111")
        XCTAssertEqual(str("BASE(10,8)"), "12")
        XCTAssertEqual(str("BASE(35,36)"), "Z")
        XCTAssertEqual(str("BASE(36,36)"), "10")
        XCTAssertEqual(str("BASE(0,2)"), "0")
        XCTAssertEqual(str("BASE(0,2,3)"), "000")
        XCTAssertEqual(str("BASE(100,10)"), "100")
        XCTAssertEqual(str("BASE(255,16,2)"), "FF")
        XCTAssertEqual(str("BASE(\"255\",16)"), "FF")
        XCTAssertEqual(str("BASE(255.9,16)"), "FF")
        XCTAssertEqual(str("BASE(1295,36)"), "ZZ")
        XCTAssertEqual(calc("BASE(-1,10)"), err("#NUM!"))
        XCTAssertEqual(calc("BASE(10,1)"), err("#NUM!"))
        XCTAssertEqual(calc("BASE(10,37)"), err("#NUM!"))
        XCTAssertEqual(calc("BASE(10,10,-1)"), err("#NUM!"))
        XCTAssertEqual(calc("BASE(10,10,256)"), err("#NUM!"))
        XCTAssertEqual(calc("BASE(\"abc\",10)"), err("#VALUE!"))
        XCTAssertEqual(calc("BASE(10)"), err("#VALUE!"))
        XCTAssertEqual(calc("BASE(10,16,2,3)"), err("#VALUE!"))
    }

    // MARK: DECIMAL — văn bản cơ số 2–36 → số.

    func testDecimal() {
        XCTAssertEqual(num("DECIMAL(\"FF\",16)"), 255, accuracy: 1e-12)
        XCTAssertEqual(num("DECIMAL(\"ff\",16)"), 255, accuracy: 1e-12)
        XCTAssertEqual(num("DECIMAL(\"101\",2)"), 5, accuracy: 1e-12)
        XCTAssertEqual(num("DECIMAL(\"777\",8)"), 511, accuracy: 1e-12)
        XCTAssertEqual(num("DECIMAL(\"Z\",36)"), 35, accuracy: 1e-12)
        XCTAssertEqual(num("DECIMAL(\"10\",36)"), 36, accuracy: 1e-12)
        XCTAssertEqual(num("DECIMAL(\"-FF\",16)"), -255, accuracy: 1e-12)
        XCTAssertEqual(num("DECIMAL(\"+10\",10)"), 10, accuracy: 1e-12)
        XCTAssertEqual(num("DECIMAL(\"  FF  \",16)"), 255, accuracy: 1e-12)
        XCTAssertEqual(num("DECIMAL(255,16)"), 597, accuracy: 1e-12)
        XCTAssertEqual(num("DECIMAL(\"10\",16.9)"), 16, accuracy: 1e-12)
        XCTAssertEqual(calc("DECIMAL(\"2\",1)"), err("#NUM!"))
        XCTAssertEqual(calc("DECIMAL(\"2\",37)"), err("#NUM!"))
        XCTAssertEqual(calc("DECIMAL(\"G\",16)"), err("#NUM!"))
        XCTAssertEqual(calc("DECIMAL(\"12\",2)"), err("#NUM!"))
        XCTAssertEqual(calc("DECIMAL(\"\",16)"), err("#VALUE!"))
        XCTAssertEqual(calc("DECIMAL(\"-\",16)"), err("#VALUE!"))
        XCTAssertEqual(calc("DECIMAL(\"FF\")"), err("#VALUE!"))
        XCTAssertEqual(calc("DECIMAL(\"FF\",16,2)"), err("#VALUE!"))
    }

    // MARK: SERIESSUM — chuỗi lũy thừa.

    func testSeriesSum() {
        let coef: [String: CellValue] = ["C1": .number(1), "C2": .number(2), "C3": .number(3)]
        XCTAssertEqual(num("SERIESSUM(2,0,1,C1:C3)", coef), 17, accuracy: 1e-12)
        XCTAssertEqual(num("SERIESSUM(3,2,1,4)"), 36, accuracy: 1e-12)
        XCTAssertEqual(num("SERIESSUM(1,0,1,C1:C3)", coef), 6, accuracy: 1e-12)
        XCTAssertEqual(num("SERIESSUM(2,1,2,C1:C2)", coef), 18, accuracy: 1e-12)
        XCTAssertEqual(calc("SERIESSUM(0,0,1,1)"), err("#NUM!"))
        XCTAssertEqual(calc("SERIESSUM(0,-1,1,1)"), err("#DIV/0!"))
        XCTAssertEqual(num("SERIESSUM(2,0,1,C1:C3)", ["C1": .number(1), "C2": .empty, "C3": .number(3)]),
                       13, accuracy: 1e-12)
        XCTAssertEqual(calc("SERIESSUM(2,0,1,\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("SERIESSUM(\"x\",0,1,1)"), err("#VALUE!"))
        XCTAssertEqual(calc("SERIESSUM(2,0,1)"), err("#VALUE!"))
        XCTAssertEqual(calc("SERIESSUM(2,0,1,C1:C2)",
                            ["C1": .number(1), "C2": .string("x")]), err("#VALUE!"))
    }

    // MARK: HYPERLINK — trả tên hiển thị, không có thì trả địa chỉ.

    func testHyperlink() {
        XCTAssertEqual(str("HYPERLINK(\"https://example.com\",\"Example\")"), "Example")
        XCTAssertEqual(str("HYPERLINK(\"https://example.com\")"), "https://example.com")
        XCTAssertEqual(str("HYPERLINK(\"https://example.com\",\"\")"), "")
        XCTAssertEqual(str("HYPERLINK(A1,\"x\")", ["A1": .string("http://a")]), "x")
        XCTAssertEqual(str("HYPERLINK(1,\"2\")"), "2")
        XCTAssertEqual(str("HYPERLINK(\"#A1\",\"Ô đầu tiên\")"), "Ô đầu tiên")
        XCTAssertEqual(calc("HYPERLINK(1/0,\"x\")"), err("#DIV/0!"))
        XCTAssertEqual(calc("HYPERLINK()"), err("#VALUE!"))
        XCTAssertEqual(calc("HYPERLINK(\"a\",\"b\",\"c\")"), err("#VALUE!"))
    }
}
