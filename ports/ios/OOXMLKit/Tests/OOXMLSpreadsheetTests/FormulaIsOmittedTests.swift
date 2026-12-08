import XCTest
@testable import OOXMLSpreadsheet

/// M7 lát 87: ISOMITTED + COVARIANCE — lấp hai hàm còn thiếu cuối cùng của
/// Excel mà engine chưa có (INBOX-MAC #17).
///
/// - ISOMITTED(tên_tham_số) (Excel 365): TRUE khi tham số LAMBDA đang xét bị
///   bỏ qua ở lần gọi này; FALSE khi đã truyền giá trị. Chỉ nhận đúng 1 đối
///   số là tên trần là tham số LAMBDA trong phạm vi; mọi dạng khác → #VALUE!
///   (không phải tên, tên không phải tham số — gồm biến LET, tên định nghĩa,
///   ô — sai số lượng đối số). Dùng tham số bị bỏ qua làm giá trị ở đâu cũng
///   → #VALUE! (như Excel); gọi lambda thừa đối số → #VALUE!; gọi thiếu thì
///   các tham số còn lại bị bỏ qua thay vì lỗi như trước.
/// - COVARIANCE(x, y): tên tương thích cũ của COVAR — hiệp phương sai tổng
///   thể Σ((x−mx)(y−my))/n; cùng ngữ nghĩa/lỗi với COVARIANCE.P/COVAR.
///
/// Giá trị kỳ vọng tính tay theo tài liệu Microsoft (MS-XLSX §2.2).
/// LibreOffice 24.2.7.2 chưa chắc có ISOMITTED (xem probe-lat87): probe ghi
/// nhận oracle-unsupported nếu LO trả #NAME?. Hai giả định cần kiểm bằng
/// Excel thật (COM, #11): ISOMITTED(x) trong lambda lồng nhau vẫn thấy tham
/// số bị bỏ qua của lambda ngoài (phạm vi từ vựng qua bao đóng); và đối số
/// trống viết tường minh `f(,2)` có tính là "bỏ qua" hay không (hiện engine
/// coi là đã truyền, giá trị rỗng — chưa có test).
final class FormulaIsOmittedTests: XCTestCase {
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

    func bl(_ formula: String, _ cells: [String: CellValue] = [:]) -> Bool {
        if case .bool(let b) = calc(formula, cells) { return b }
        XCTFail("mong logic, nhận \(calc(formula, cells)) cho \(formula)")
        return false
    }

    // MARK: ISOMITTED — cơ bản

    func testIsOmittedBasic() {
        XCTAssertTrue(bl("LAMBDA(x, [y], ISOMITTED(y))(1)"), "y bị bỏ qua")
        XCTAssertFalse(bl("LAMBDA(x, [y], ISOMITTED(x))(1)"), "x đã truyền")
        XCTAssertFalse(bl("LAMBDA(x, y, ISOMITTED(y))(1,2)"), "cả hai đã truyền")
    }

    func testIsOmittedBoth() {
        XCTAssertEqual(num("LAMBDA([x], [y], IF(ISOMITTED(x),1,0)+IF(ISOMITTED(y),10,0))()"), 11, accuracy: 1e-9, "cả hai bỏ qua")
        XCTAssertEqual(num("LAMBDA(x, [y], IF(ISOMITTED(x),1,0)+IF(ISOMITTED(y),10,0))(5)"), 10, accuracy: 1e-9, "chỉ y bỏ qua")
        XCTAssertEqual(num("LAMBDA(x, y, IF(ISOMITTED(x),1,0)+IF(ISOMITTED(y),10,0))(5,6)"), 0, accuracy: 1e-9, "không ai bỏ qua")
    }

    func testIsOmittedDefaultIdiom() {
        XCTAssertEqual(num("LAMBDA(x, [y], IF(ISOMITTED(y), x*2, x+y))(5)"), 10, accuracy: 1e-9, "y mặc định = x*2")
        XCTAssertEqual(num("LAMBDA(x, y, IF(ISOMITTED(y), x*2, x+y))(5,3)"), 8, accuracy: 1e-9, "y đã truyền")
    }

    func testIsOmittedCaseInsensitive() {
        XCTAssertFalse(bl("LAMBDA(X, ISOMITTED(x))(1)"), "tên tham số không phân biệt hoa/thường")
        XCTAssertEqual(calc("LAMBDA(x, ISOMITTED(Y))(1)"), err("#CALC!"), "Y không phải tham số (lat 395 sua theo Excel)")
    }

    // MARK: ISOMITTED — lỗi

    func testIsOmittedValueErrors() {
        XCTAssertEqual(calc("LAMBDA(x, y, x+y)(1)"), err("#VALUE!"), "dùng y bị bỏ qua làm giá trị")
        XCTAssertEqual(calc("LAMBDA(x, y, y)(1)"), err("#VALUE!"), "trả thẳng tham số bị bỏ qua")
        XCTAssertEqual(calc("LAMBDA(x, y, SUM(x,y))(1)"), err("#VALUE!"), "tham số bị bỏ qua trong SUM")
        XCTAssertEqual(calc("LAMBDA(x, x+1)(1,2)"), err("#VALUE!"), "thừa đối số")
    }

    func testIsOmittedBadArgument() {
        XCTAssertEqual(calc("LAMBDA(x, ISOMITTED(1))(1)"), err("#VALUE!"), "đối số không phải tên")
        XCTAssertEqual(calc("LAMBDA(x, ISOMITTED(A1))(1)"), err("#VALUE!"), "đối số là ô")
        XCTAssertEqual(calc("LAMBDA(x, ISOMITTED(1/0))(1)"), err("#VALUE!"), "đối số là biểu thức lỗi")
        XCTAssertEqual(calc("LAMBDA(x, ISOMITTED(x,y))(1)"), err("#VALUE!"), "2 đối số")
        XCTAssertEqual(calc("LAMBDA(x, ISOMITTED())(1)"), err("#VALUE!"), "0 đối số")
        XCTAssertEqual(calc("ISOMITTED(x)"), err("#CALC!"), "ngoài lambda -> #CALC! (lat 395 sua theo Excel)")
        XCTAssertEqual(calc("ISOMITTED(A1)"), err("#VALUE!"), "ngoài lambda, đối số là ô")
    }

    func testIsOmittedLetVariable() {
        XCTAssertEqual(calc("LET(v, 5, LAMBDA(x, ISOMITTED(v))(1))"), err("#CALC!"), "v là biến LET, không phải tham số (lat 395 sua theo Excel)")
        XCTAssertEqual(num("LAMBDA([x], LET(t, ISOMITTED(x), IF(t, 7, 8)))()"), 7, accuracy: 1e-9, "ISOMITTED trong LET của thân lambda, x bỏ qua")
        XCTAssertEqual(num("LAMBDA(x, LET(t, ISOMITTED(x), IF(t, 7, 8)))(3)"), 8, accuracy: 1e-9, "ISOMITTED trong LET của thân lambda, x đã truyền")
    }

    // MARK: ISOMITTED — lambda lồng nhau, tên định nghĩa, hàm trợ giúp

    func testIsOmittedNestedLambda() {
        XCTAssertTrue(bl("LAMBDA([x], LAMBDA(y, ISOMITTED(x))(1))()"), "tham số lambda ngoài bị bỏ qua, thấy từ lambda trong")
        XCTAssertFalse(bl("LAMBDA(x, LAMBDA(y, ISOMITTED(x))(1))(9)"), "tham số lambda ngoài đã truyền")
        XCTAssertFalse(bl("LAMBDA([x], LAMBDA(y, ISOMITTED(y))(1))()"), "y của lambda trong đã truyền")
    }

    func testIsOmittedNamedLambda() throws {
        let e = FormulaEngine()
        e.addSheet("Sheet1")
        e.defineNameExpression("F", expr: try FormulaParser.parse("LAMBDA(x, [y], ISOMITTED(y))"))
        e.setFormula("F(1)", sheet: "Sheet1", at: "Z99")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "Z99"), .bool(true), "tên định nghĩa chứa lambda, y bỏ qua")
        e.setFormula("F(1,2)", sheet: "Sheet1", at: "Z99")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "Z99"), .bool(false), "tên định nghĩa chứa lambda, y đã truyền")
    }

    func testIsOmittedWithMapHelper() {
        // MAP truyền đúng số đối số theo số mảng (lát 29 giữ kiểm số tham số
        // đúng bằng số mảng — lambda thừa tham số → #VALUE! như Excel, nên
        // ISOMITTED trong hàm trợ giúp chỉ gặp tham số ĐÃ truyền → FALSE).
        XCTAssertEqual(num("SUM(MAP({1;2}, LAMBDA(v, IF(ISOMITTED(v), 99, v*10))))"), 30, accuracy: 1e-9, "v đã truyền trong MAP → v*10")
        XCTAssertEqual(num("SUM(MAP({1;2}, {10;20}, LAMBDA(a, b, IF(ISOMITTED(b), 99, a+b))))"), 33, accuracy: 1e-9, "cả hai đã truyền trong MAP → a+b")
    }

    // MARK: COVARIANCE — bí danh của COVAR

    /// x = 1..5 (A), y = 3, 5, 7, 9, 11 (B): Σ(x−mx)(y−my) = 20.
    var perfect: [String: CellValue] {
        ["A1": n(1), "A2": n(2), "A3": n(3), "A4": n(4), "A5": n(5),
         "B1": n(3), "B2": n(5), "B3": n(7), "B4": n(9), "B5": n(11)]
    }

    /// x = 1..5 (C), y = 2, 4, 5, 4, 5 (D): Σ(x−mx)(y−my) = 6.
    var partial: [String: CellValue] {
        ["C1": n(1), "C2": n(2), "C3": n(3), "C4": n(4), "C5": n(5),
         "D1": n(2), "D2": n(4), "D3": n(5), "D4": n(4), "D5": n(5)]
    }

    func testCovarianceEqualsCovar() {
        XCTAssertEqual(num("COVARIANCE(B1:B5,A1:A5)", perfect), 4, accuracy: 1e-9, "20/5")
        XCTAssertEqual(num("COVARIANCE(D1:D5,C1:C5)", partial), 1.2, accuracy: 1e-9, "6/5")
        XCTAssertEqual(num("COVARIANCE(B1:B5,A1:A5)", perfect), num("COVAR(B1:B5,A1:A5)", perfect), accuracy: 0, "bí danh của COVAR")
        XCTAssertEqual(num("COVARIANCE(B1:B5,A1:A5)", perfect), num("COVARIANCE.P(B1:B5,A1:A5)", perfect), accuracy: 0, "= COVARIANCE.P")
    }

    func testCovarianceErrors() {
        XCTAssertEqual(calc("COVARIANCE(B1:B4,A1:A5)", perfect), err("#N/A"), "khác số điểm")
        XCTAssertEqual(num("COVARIANCE(B1,A1)", perfect), 0, accuracy: 1e-9, "tổng thể 1 cặp = 0")
        XCTAssertEqual(calc("COVARIANCE(B1:B5)", perfect), err("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc("COVARIANCE(B1:B5,A1:A5,1)", perfect), err("#VALUE!"), "thừa đối số")
    }
}
