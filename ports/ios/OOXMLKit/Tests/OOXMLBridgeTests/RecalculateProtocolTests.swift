import XCTest
@testable import OOXMLBridge
import OOXMLKit
import OOXMLTestSupport

/// Cờ `recalculate` / lệnh `workbook.recalculate` (issue #11): ô chỉ có `<f>` mà không có `<v>` phải đọc ra giá trị
/// tính được qua giao thức, đúng như Excel tự tính khi mở.
final class RecalculateProtocolTests: XCTestCase {
    func send(_ bridge: OOXMLBridge, _ op: String, _ args: [String: Any]) throws -> [String: Any] {
        let req = try JSONSerialization.data(withJSONObject: ["id": 1, "op": op, "args": args])
        let resp = try JSONSerialization.jsonObject(with: bridge.handle(req)) as! [String: Any]
        guard resp["ok"] as? Bool == true else { throw BridgeError("test", "\(op): \(resp["error"] ?? "")") }
        return resp["result"] as? [String: Any] ?? [:]
    }

    func value(_ cells: [[String: Any]], _ ref: String) -> [String: Any]? {
        cells.first { $0["ref"] as? String == ref }?["value"] as? [String: Any]
    }

    /// Tệp có công thức KHÔNG giá trị lưu sẵn (một hàm chưa hỗ trợ thì có giá trị lưu sẵn).
    func makeNoCacheFile() throws -> String {
        let b = OOXMLBridge()
        let h = try send(b, "open", ["base64": try Fixtures.data("xlsx/rich-excel.xlsx").base64EncodedString()])["handle"] as! String
        let s = "Dữ liệu"
        try _ = send(b, "sheet.setValue", ["handle": h, "sheet": s, "ref": "H1", "value": ["t": "n", "v": 4]])
        try _ = send(b, "sheet.setValue", ["handle": h, "sheet": s, "ref": "H2", "value": ["t": "n", "v": 6]])
        try _ = send(b, "sheet.setFormula", ["handle": h, "sheet": s, "ref": "I1", "formula": "SUM(H1:H2)"])
        try _ = send(b, "sheet.setFormula", ["handle": h, "sheet": s, "ref": "I2", "formula": "I1*10"])
        try _ = send(b, "sheet.setFormula", ["handle": h, "sheet": s, "ref": "I3", "formula": "LEFT(\"VNOffice\",2)"])
        try _ = send(b, "sheet.setFormula", ["handle": h, "sheet": s, "ref": "I4", "formula": "NA()"])
        try _ = send(b, "sheet.setFormula", ["handle": h, "sheet": s, "ref": "I5", "formula": "KHONGCOHAMNAY(1)",
                                             "cached": ["t": "n", "v": 77]])
        return try send(b, "exportBytes", ["handle": h])["base64"] as! String
    }

    func testRecalculateFillsFormulaCellsWithoutCachedValue() throws {
        let file = try makeNoCacheFile()
        for lazy in [false, true] {
            for op in ["sheet.readRows", "sheet.read"] {
                let b = OOXMLBridge()
                let opened = try send(b, "open", ["base64": file, "lazy": lazy, "recalculate": true])
                let h = opened["handle"] as! String
                let info = opened["recalc"] as? [String: Any]
                XCTAssertGreaterThanOrEqual(info?["formulas"] as? Int ?? 0, 5)
                var args: [String: Any] = ["handle": h, "sheet": "Dữ liệu", "range": "H1:I5"]
                // Không xin tính lại: giữ nguyên hành vi cũ (giá trị lưu trong tệp — ở đây rỗng).
                let plain = try send(b, op, args)["cells"] as! [[String: Any]]
                XCTAssertEqual(value(plain, "I1")?["t"] as? String, "empty", "\(op) lazy=\(lazy)")
                args["recalculate"] = true
                let cells = try send(b, op, args)["cells"] as! [[String: Any]]
                XCTAssertEqual(value(cells, "I1")?["v"] as? Double, 10, "\(op) lazy=\(lazy)")
                XCTAssertEqual(value(cells, "I2")?["v"] as? Double, 100, "\(op) lazy=\(lazy)")
                XCTAssertEqual(value(cells, "I3")?["v"] as? String, "VN", "\(op) lazy=\(lazy)")
                XCTAssertEqual(value(cells, "I4")?["t"] as? String, "e")
                XCTAssertEqual(value(cells, "I4")?["v"] as? String, "#N/A")
                // Hàm chưa hỗ trợ: giữ số Excel đã lưu, báo kèm lỗi của engine.
                let i5 = cells.first { $0["ref"] as? String == "I5" }
                XCTAssertEqual((i5?["value"] as? [String: Any])?["v"] as? Double, 77)
                XCTAssertEqual(i5?["recalcError"] as? String, "#NAME?")
            }
        }
    }

    func testRecalculateWithoutOpenFlagAndAfterEdit() throws {
        let b = OOXMLBridge()
        let h = try send(b, "open", ["base64": try makeNoCacheFile()])["handle"] as! String
        let args: [String: Any] = ["handle": h, "sheet": "Dữ liệu", "range": "I1:I2", "recalculate": true]
        // Không có cờ ở `open`: lần đọc đầu tự tính.
        var cells = try send(b, "sheet.readRows", args)["cells"] as! [[String: Any]]
        XCTAssertEqual(value(cells, "I2")?["v"] as? Double, 100)
        // Sửa ô đầu vào: kết quả cũ bị bỏ, lần đọc sau tính theo số mới.
        try _ = send(b, "sheet.setValues", ["handle": h, "sheet": "Dữ liệu", "cells": [["ref": "H1", "value": ["t": "n", "v": 14]]]])
        cells = try send(b, "sheet.readRows", args)["cells"] as! [[String: Any]]
        XCTAssertEqual(value(cells, "I1")?["v"] as? Double, 20)
        XCTAssertEqual(value(cells, "I2")?["v"] as? Double, 200)
        // Lệnh riêng.
        let r = try send(b, "workbook.recalculate", ["handle": h])
        XCTAssertGreaterThanOrEqual(r["formulas"] as? Int ?? 0, 5)
        XCTAssertEqual(r["circular"] as? Int, 0)
    }
}
