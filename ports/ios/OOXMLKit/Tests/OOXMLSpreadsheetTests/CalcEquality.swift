import Foundation
import XCTest
@testable import OOXMLSpreadsheet

// sin, cos, exp, pow... của Apple và của Linux có thể lệch nhau ở chữ số có nghĩa cuối cùng,
// nên số tính từ các hàm đó không so được từng bit giữa hai hệ. Ở đây chỉ phần số được phép
// lệch tương đối 1e-12; kiểu giá trị, mã lỗi và phần chữ ("i", dấu) vẫn phải khớp đúng.

private let calcRelativeTolerance = 1e-12

private func calcNumbersMatch(_ a: Double, _ b: Double) -> Bool {
    a == b || abs(a - b) <= calcRelativeTolerance * max(abs(a), abs(b))
}

/// Tách "0.03+1.01i" thành phần số và phần chữ xung quanh.
private func splitNumbers(_ s: String) -> (numbers: [Double], rest: String) {
    let pattern = try! NSRegularExpression(pattern: "[0-9]+(?:\\.[0-9]+)?(?:[eE][+-]?[0-9]+)?")
    let ns = s as NSString
    let all = NSRange(location: 0, length: ns.length)
    let numbers = pattern.matches(in: s, range: all).map { Double(ns.substring(with: $0.range)) ?? .nan }
    return (numbers, pattern.stringByReplacingMatches(in: s, range: all, withTemplate: "#"))
}

func calcValuesMatch(_ a: CellValue, _ b: CellValue) -> Bool {
    switch (a, b) {
    case (.number(let x), .number(let y)):
        return calcNumbersMatch(x, y)
    case (.string(let x), .string(let y)):
        if x == y { return true }
        let (p, q) = (splitNumbers(x), splitNumbers(y))
        return p.rest == q.rest && p.numbers.count == q.numbers.count
            && zip(p.numbers, q.numbers).allSatisfy(calcNumbersMatch)
    default:
        return a == b
    }
}

func XCTAssertCalcEqual(_ got: CellValue, _ expected: CellValue, _ message: String = "",
                        file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(calcValuesMatch(got, expected), "\(got) khác \(expected) - \(message)", file: file, line: line)
}

func XCTAssertCalcEqual(_ got: [CellValue], _ expected: [CellValue], _ message: String = "",
                        file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(got.count == expected.count && zip(got, expected).allSatisfy(calcValuesMatch),
                  "\(got) khác \(expected) - \(message)", file: file, line: line)
}

final class CalcEqualityTests: XCTestCase {
    func testChiBoQuaChuSoCuoi() {
        XCTAssertTrue(calcValuesMatch(.number(0.6420926159343308), .number(0.6420926159343306)))
        XCTAssertTrue(calcValuesMatch(.string("-0.000187346204629452+0.999355987381473i"),
                                      .string("-0.00018734620462949+0.999355987381473i")))
        XCTAssertFalse(calcValuesMatch(.number(0.64209261594), .number(0.64209261593)))
        XCTAssertFalse(calcValuesMatch(.string("1.5+2i"), .string("1.5-2i")))
        XCTAssertFalse(calcValuesMatch(.string("1.5+2i"), .string("1.5+2j")))
        XCTAssertFalse(calcValuesMatch(.string("1.5+2.00000001i"), .string("1.5+2i")))
        XCTAssertFalse(calcValuesMatch(.string("1.5"), .number(1.5)))
        XCTAssertFalse(calcValuesMatch(.error("#NUM!"), .error("#N/A")))
    }
}
