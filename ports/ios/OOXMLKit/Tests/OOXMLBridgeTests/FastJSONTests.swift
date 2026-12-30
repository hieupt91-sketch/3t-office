import Foundation
import XCTest
@testable import OOXMLBridge

final class FastJSONTests: XCTestCase {
    private func roundTrip(_ object: [String: Any]) throws -> NSDictionary {
        try XCTUnwrap(JSONSerialization.jsonObject(with: FastJSON.data(object)) as? NSDictionary)
    }

    func testMatchesJSONSerializationForEveryKindOfValue() throws {
        let object: [String: Any] = [
            "chuỗi": "Tiếng Việt \"3T\" \\ / 😀 e\u{301}", "điều khiển": "a\u{0}b\u{1F}\n\r\t\u{7F}\u{2028}", "": "",
            "int": Int.min, "max": Int.max, "bool": true, "no": false, "null": NSNull(),
            "double": 0.1 + 0.2, "tiny": 5e-324, "big": 1.7976931348623157e308, "whole": 15000.0, "neg": -1234.5, "e16": 1e16,
            "list": [1, "a", 2.5, false, NSNull(), ["x": [Any]()] as [String: Any]] as [Any],
            "rows": [["a": 1], ["b": "2"]] as [[String: Any]], "names": ["một", "hai"], "ints": [3, 2, 1],
            "nested": ["k": ["deep": [String: Any]()] as [String: Any]] as [String: Any], "number": NSNumber(value: 42),
        ]
        let expected = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONSerialization.data(withJSONObject: object)) as? NSDictionary)
        XCTAssertEqual(try roundTrip(object), expected)
    }

    func testDoublesKeepEveryBit() throws {
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<2000 {
            let value = Double(bitPattern: generator.next())
            guard value.isFinite else { continue }
            let text = String(decoding: try FastJSON.data(["v": value]), as: UTF8.self)
            XCTAssertEqual(Double(text.dropFirst(5).dropLast()), value == 0 ? 0 : value, text)
        }
    }

    func testValuesJSONCannotHoldAreRefused() {
        XCTAssertThrowsError(try FastJSON.data(["v": Double.nan]))
        XCTAssertThrowsError(try FastJSON.data(["v": Double.infinity]))
        XCTAssertThrowsError(try FastJSON.data(["v": Date()]))
    }
}
