import XCTest
@testable import OOXMLBridge
import OOXMLKit
import OOXMLTestSupport

/// Test cầu nối ở mức GIAO THỨC JSON (như WebView gọi): mỗi op đi qua handle(_:) JSON thật.
final class OOXMLBridgeTests: XCTestCase {
    let bridge = OOXMLBridge()

    /// Gửi 1 yêu cầu JSON, trả về result (bắt buộc ok), hoặc fail.
    @discardableResult
    func call(_ op: String, _ args: [String: Any] = [:], file: StaticString = #filePath, line: UInt = #line) throws -> [String: Any] {
        let req = try JSONSerialization.data(withJSONObject: ["id": 1, "op": op, "args": args])
        let resp = try JSONSerialization.jsonObject(with: bridge.handle(req)) as! [String: Any]
        if resp["ok"] as? Bool != true {
            let err = resp["error"] as? [String: Any]
            XCTFail("op \(op) lỗi: \(err ?? [:])", file: file, line: line)
            throw BridgeError("test", "\(err ?? [:])")
        }
        XCTAssertEqual(resp["id"] as? Int, 1, file: file, line: line)
        return resp["result"] as? [String: Any] ?? [:]
    }

    func callExpectingError(_ op: String, _ args: [String: Any]) throws -> [String: Any] {
        let req = try JSONSerialization.data(withJSONObject: ["id": 9, "op": op, "args": args])
        let resp = try JSONSerialization.jsonObject(with: bridge.handle(req)) as! [String: Any]
        XCTAssertEqual(resp["ok"] as? Bool, false)
        return resp["error"] as? [String: Any] ?? [:]
    }

    func openFixture(_ path: String) throws -> String {
        let b64 = try Fixtures.data(path).base64EncodedString()
        let r = try call("open", ["base64": b64])
        return r["handle"] as! String
    }

    // MARK: XLSX

    func testWorkbookOpenReadEditExport() throws {
        let h = try openFixture("xlsx/rich-excel.xlsx")
        let info = try call("info", ["handle": h])
        XCTAssertEqual(info["kind"] as? String, "xlsx")
        XCTAssertEqual((info["sheets"] as? [[String: Any]])?.count, 3)

        // Đọc vùng.
        let read = try call("sheet.read", ["handle": h, "sheet": "Dữ liệu", "range": "A1:E2"])
        let cells = read["cells"] as! [[String: Any]]
        let a1 = cells.first { $0["ref"] as? String == "A1" }!
        XCTAssertEqual((a1["value"] as! [String: Any])["v"] as? String, "Mã")
        let e2 = cells.first { $0["ref"] as? String == "E2" }!
        XCTAssertEqual(e2["formula"] as? String, "C2*D2")

        // Sửa giá trị + công thức + định dạng.
        try call("sheet.setValue", ["handle": h, "sheet": "Dữ liệu", "ref": "C3", "value": ["t": "n", "v": 250]])
        try call("sheet.setValue", ["handle": h, "sheet": "Dữ liệu", "ref": "F2", "value": ["t": "s", "v": "ghi chú"]])
        try call("sheet.setFormula", ["handle": h, "sheet": "Dữ liệu", "ref": "G2", "formula": "C2*2", "cached": ["t": "n", "v": 1000]])
        try call("sheet.format", ["handle": h, "sheet": "Dữ liệu", "ref": "F2", "change": ["bold": true, "fillColor": "FFFFFF00"]])

        // Xuất bytes → mở lại bằng bridge mới → kiểm.
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        let h2 = try call("open", ["base64": b64])["handle"] as! String
        let re = try call("sheet.read", ["handle": h2, "sheet": "Dữ liệu", "range": "C3:G3"])
        let c3 = (re["cells"] as! [[String: Any]]).first { $0["ref"] as? String == "C3" }!
        XCTAssertEqual((c3["value"] as! [String: Any])["v"] as? Double, 250)
        let reF = try call("sheet.read", ["handle": h2, "sheet": "Dữ liệu", "range": "F2:G2"])
        let g2 = (reF["cells"] as! [[String: Any]]).first { $0["ref"] as? String == "G2" }!
        XCTAssertEqual(g2["formula"] as? String, "C2*2")
    }

    func testSheetReadRowsMatchesSheetReadAndTracksEdits() throws {
        let b64 = try Fixtures.data("xlsx/rich-excel.xlsx").base64EncodedString()
        // Mở lười: hoãn kiểm tra gói + không dựng bảng chuỗi; đọc theo cửa sổ hàng không dựng DOM cả sheet.
        let h = try call("open", ["base64": b64, "lazy": true])["handle"] as! String
        let eager = try openFixture("xlsx/rich-excel.xlsx")

        func refs(_ r: [String: Any]) -> [String] { (r["cells"] as! [[String: Any]]).map { $0["ref"] as! String }.sorted() }
        func json(_ r: [String: Any]) throws -> String {
            let cells = (r["cells"] as! [[String: Any]]).sorted { ($0["ref"] as! String) < ($1["ref"] as! String) }
            return String(decoding: try JSONSerialization.data(withJSONObject: cells, options: [.sortedKeys]), as: UTF8.self)
        }
        let window = try call("sheet.readRows", ["handle": h, "sheet": "Dữ liệu", "range": "A1:E2"])
        let full = try call("sheet.read", ["handle": eager, "sheet": "Dữ liệu", "range": "A1:E2"])
        XCTAssertEqual(try json(window), try json(full), "sheet.readRows phải trả đúng như sheet.read")
        XCTAssertGreaterThan(window["rowCount"] as? Int ?? 0, 1)
        XCTAssertEqual(window["lastRow"] as? Int, (try call("sheet.readRows", ["handle": h, "sheet": "Dữ liệu"]))["lastRow"] as? Int)

        // from/count: chỉ trả ô của đúng các hàng được hỏi.
        let rows = try call("sheet.readRows", ["handle": h, "sheet": "Dữ liệu", "from": 2, "count": 1])
        XCTAssertFalse(refs(rows).isEmpty)
        XCTAssertTrue(refs(rows).allSatisfy { $0.hasSuffix("2") && !$0.hasSuffix("12") }, "\(refs(rows))")

        // Sửa ô rồi đọc lại: bộ đọc phải thấy thay đổi chưa lưu (không dùng chỉ mục cũ).
        try call("sheet.setValue", ["handle": h, "sheet": "Dữ liệu", "ref": "C3", "value": ["t": "n", "v": 777]])
        let after = try call("sheet.readRows", ["handle": h, "sheet": "Dữ liệu", "range": "C3:C3"])
        let c3 = (after["cells"] as! [[String: Any]]).first { $0["ref"] as? String == "C3" }!
        XCTAssertEqual((c3["value"] as! [String: Any])["v"] as? Double, 777)

        // Sai tên sheet / sai vùng → lỗi có mã, không sập.
        XCTAssertFalse(try callExpectingError("sheet.readRows", ["handle": h, "sheet": "Không có"]).isEmpty)
        XCTAssertFalse(try callExpectingError("sheet.readRows", ["handle": h, "sheet": "Dữ liệu", "range": "???"]).isEmpty)
        try call("close", ["handle": h])
        XCTAssertEqual(try callExpectingError("sheet.readRows", ["handle": h, "sheet": "Dữ liệu"])["code"] as? String, "handle")
    }

    // MARK: M7 lát 128 — sheet.readRows phủ giá trị tràn (spill: true)

    /// Ô tràn không lưu giá trị trong tệp nên `sheet.readRows` mặc định trả rỗng;
    /// với `spill: true` phải thấy giá trị tràn (neo SEQUENCE(3) tại D1 → D2=2, D3=3).
    func testSheetReadRowsSpillOverlay() throws {
        let b64 = try Fixtures.data("xlsx/rich-excel.xlsx").base64EncodedString()
        let h = try call("open", ["base64": b64, "lazy": true])["handle"] as! String
        try call("sheet.add", ["handle": h, "name": "Tràn"])
        try call("sheet.setFormula", ["handle": h, "sheet": "Tràn", "ref": "D1", "formula": "SEQUENCE(3)"])

        func cells(_ r: [String: Any]) -> [[String: Any]] { r["cells"] as! [[String: Any]] }
        func at(_ r: [String: Any], _ ref: String) -> [String: Any]? {
            cells(r).first { $0["ref"] as? String == ref }
        }
        func num(_ c: [String: Any]?) -> Double? { (c?["value"] as? [String: Any])?["v"] as? Double }

        // Mặc định (không spill): chỉ neo D1, D2/D3 không có trong kết quả.
        let plain = try call("sheet.readRows", ["handle": h, "sheet": "Tràn", "range": "D1:D3"])
        XCTAssertNotNil(at(plain, "D1"), "neo phai co trong ket qua")
        XCTAssertEqual(at(plain, "D1")?["formula"] as? String, "SEQUENCE(3)")
        XCTAssertNil(at(plain, "D2"), "khong spill: o tran khong co gia tri luu")
        XCTAssertNil(at(plain, "D3"), "khong spill: o tran khong co gia tri luu")

        // spill: true, cửa sổ theo vùng: D2=2, D3=3 xuất hiện; neo giữ công thức, giá trị lưu rỗng.
        let spilled = try call("sheet.readRows", ["handle": h, "sheet": "Tràn", "range": "D1:D3", "spill": true])
        XCTAssertEqual(num(at(spilled, "D2")), 2)
        XCTAssertEqual(num(at(spilled, "D3")), 3)
        XCTAssertEqual(at(spilled, "D1")?["formula"] as? String, "SEQUENCE(3)")
        XCTAssertEqual((at(spilled, "D1")?["value"] as? [String: Any])?["t"] as? String, "empty",
                       "gia tri luu cua neo van rong (chi phu o tran, khong tinh lai neo)")

        // spill: true, cửa sổ theo hàng (from/count): vẫn thấy ô tràn trong các hàng đó.
        let rows = try call("sheet.readRows", ["handle": h, "sheet": "Tràn", "from": 2, "count": 2, "spill": true])
        XCTAssertEqual(num(at(rows, "D2")), 2)
        XCTAssertEqual(num(at(rows, "D3")), 3)
        XCTAssertNil(at(rows, "D1"), "cua so hang 2-3 khong chua neo")

        // Tràn 2D: SEQUENCE(2,2) tại F1 → G1=2, F2=3, G2=4.
        try call("sheet.setFormula", ["handle": h, "sheet": "Tràn", "ref": "F1", "formula": "SEQUENCE(2,2)"])
        let twoD = try call("sheet.readRows", ["handle": h, "sheet": "Tràn", "range": "D1:G2", "spill": true])
        XCTAssertEqual(num(at(twoD, "G1")), 2)
        XCTAssertEqual(num(at(twoD, "F2")), 3)
        XCTAssertEqual(num(at(twoD, "G2")), 4)
        XCTAssertEqual(num(at(twoD, "D2")), 2, "tran doc D1 van con")
        try call("close", ["handle": h])
    }

    /// Tràn bị chặn → không phủ ô nào, ô chặn giữ giá trị; xóa ô chặn rồi đọc lại
    /// thì engine phải tính lại (không dùng bản tính cũ) và tràn xuất hiện.
    func testSheetReadRowsSpillBlockedAndInvalidated() throws {
        let b64 = try Fixtures.data("xlsx/rich-excel.xlsx").base64EncodedString()
        let h = try call("open", ["base64": b64, "lazy": true])["handle"] as! String
        try call("sheet.add", ["handle": h, "name": "Tràn"])
        try call("sheet.setValue", ["handle": h, "sheet": "Tràn", "ref": "D2", "value": ["t": "n", "v": 99]])
        try call("sheet.setFormula", ["handle": h, "sheet": "Tràn", "ref": "D1", "formula": "SEQUENCE(3)"])

        func at(_ r: [String: Any], _ ref: String) -> [String: Any]? {
            (r["cells"] as! [[String: Any]]).first { $0["ref"] as? String == ref }
        }
        func num(_ c: [String: Any]?) -> Double? { (c?["value"] as? [String: Any])?["v"] as? Double }

        let blocked = try call("sheet.readRows", ["handle": h, "sheet": "Tràn", "range": "D1:D3", "spill": true])
        XCTAssertEqual(num(at(blocked, "D2")), 99, "o chan giu gia tri")
        XCTAssertNil(at(blocked, "D3"), "tran bi chan: khong phu D3")

        // Xóa ô chặn → lần đọc sau phải tính lại, không dùng engine đã lưu lúc bị chặn.
        try call("sheet.clear", ["handle": h, "sheet": "Tràn", "ref": "D2"])
        let freed = try call("sheet.readRows", ["handle": h, "sheet": "Tràn", "range": "D1:D3", "spill": true])
        XCTAssertEqual(num(at(freed, "D2")), 2)
        XCTAssertEqual(num(at(freed, "D3")), 3)
        try call("close", ["handle": h])
    }

    // MARK: M7 lát 131 — sheet.read (đường DOM) phủ giá trị tràn (spill: true)

    /// Cùng lớp phủ như lát 128 (`sheet.readRows`) nhưng cho đường DOM: ô tràn không lưu
    /// giá trị trong tệp nên `sheet.read` mặc định trả rỗng; với `spill: true` phải thấy
    /// giá trị tràn (neo SEQUENCE(3) tại D1 → D2=2, D3=3).
    func testSheetReadSpillOverlay() throws {
        let b64 = try Fixtures.data("xlsx/rich-excel.xlsx").base64EncodedString()
        let h = try call("open", ["base64": b64, "lazy": true])["handle"] as! String
        try call("sheet.add", ["handle": h, "name": "Tràn"])
        try call("sheet.setFormula", ["handle": h, "sheet": "Tràn", "ref": "D1", "formula": "SEQUENCE(3)"])

        func cells(_ r: [String: Any]) -> [[String: Any]] { r["cells"] as! [[String: Any]] }
        func at(_ r: [String: Any], _ ref: String) -> [String: Any]? {
            cells(r).first { $0["ref"] as? String == ref }
        }
        func num(_ c: [String: Any]?) -> Double? { (c?["value"] as? [String: Any])?["v"] as? Double }

        // Mặc định (không spill): chỉ neo D1, D2/D3 không có trong kết quả.
        let plain = try call("sheet.read", ["handle": h, "sheet": "Tràn", "range": "D1:D3"])
        XCTAssertNotNil(at(plain, "D1"), "neo phai co trong ket qua")
        XCTAssertEqual(at(plain, "D1")?["formula"] as? String, "SEQUENCE(3)")
        XCTAssertNil(at(plain, "D2"), "khong spill: o tran khong co gia tri luu")
        XCTAssertNil(at(plain, "D3"), "khong spill: o tran khong co gia tri luu")

        // spill: true, theo vùng: D2=2, D3=3 xuất hiện; neo giữ công thức, giá trị lưu rỗng.
        let spilled = try call("sheet.read", ["handle": h, "sheet": "Tràn", "range": "D1:D3", "spill": true])
        XCTAssertEqual(num(at(spilled, "D2")), 2)
        XCTAssertEqual(num(at(spilled, "D3")), 3)
        XCTAssertEqual(at(spilled, "D1")?["formula"] as? String, "SEQUENCE(3)")
        XCTAssertEqual((at(spilled, "D1")?["value"] as? [String: Any])?["t"] as? String, "empty",
                       "gia tri luu cua neo van rong (chi phu o tran, khong tinh lai neo)")

        // spill: true, không range (đọc toàn sheet): vẫn thấy ô tràn.
        let whole = try call("sheet.read", ["handle": h, "sheet": "Tràn", "spill": true])
        XCTAssertEqual(num(at(whole, "D2")), 2)
        XCTAssertEqual(num(at(whole, "D3")), 3)

        // Tràn 2D: SEQUENCE(2,2) tại F1 → G1=2, F2=3, G2=4.
        try call("sheet.setFormula", ["handle": h, "sheet": "Tràn", "ref": "F1", "formula": "SEQUENCE(2,2)"])
        let twoD = try call("sheet.read", ["handle": h, "sheet": "Tràn", "range": "D1:G2", "spill": true])
        XCTAssertEqual(num(at(twoD, "G1")), 2)
        XCTAssertEqual(num(at(twoD, "F2")), 3)
        XCTAssertEqual(num(at(twoD, "G2")), 4)
        XCTAssertEqual(num(at(twoD, "D2")), 2, "tran doc D1 van con")
        try call("close", ["handle": h])
    }

    /// Tràn bị chặn → không phủ ô nào, ô chặn giữ giá trị; xóa ô chặn rồi đọc lại
    /// thì engine phải tính lại (không dùng bản tính cũ) và tràn xuất hiện.
    func testSheetReadSpillBlockedAndInvalidated() throws {
        let b64 = try Fixtures.data("xlsx/rich-excel.xlsx").base64EncodedString()
        let h = try call("open", ["base64": b64, "lazy": true])["handle"] as! String
        try call("sheet.add", ["handle": h, "name": "Tràn"])
        try call("sheet.setValue", ["handle": h, "sheet": "Tràn", "ref": "D2", "value": ["t": "n", "v": 99]])
        try call("sheet.setFormula", ["handle": h, "sheet": "Tràn", "ref": "D1", "formula": "SEQUENCE(3)"])

        func at(_ r: [String: Any], _ ref: String) -> [String: Any]? {
            (r["cells"] as! [[String: Any]]).first { $0["ref"] as? String == ref }
        }
        func num(_ c: [String: Any]?) -> Double? { (c?["value"] as? [String: Any])?["v"] as? Double }

        let blocked = try call("sheet.read", ["handle": h, "sheet": "Tràn", "range": "D1:D3", "spill": true])
        XCTAssertEqual(num(at(blocked, "D2")), 99, "o chan giu gia tri")
        XCTAssertNil(at(blocked, "D3"), "tran bi chan: khong phu D3")

        // Xóa ô chặn → lần đọc sau phải tính lại, không dùng engine đã lưu lúc bị chặn.
        try call("sheet.clear", ["handle": h, "sheet": "Tràn", "ref": "D2"])
        let freed = try call("sheet.read", ["handle": h, "sheet": "Tràn", "range": "D1:D3", "spill": true])
        XCTAssertEqual(num(at(freed, "D2")), 2)
        XCTAssertEqual(num(at(freed, "D3")), 3)
        try call("close", ["handle": h])
    }

    // MARK: M7 lát 132 — neo tràn bị chặn hiển thị #SPILL! khi đọc với spill: true

    /// Neo bị chặn: Excel hiển thị #SPILL! ngay tại ô neo, nhưng ô neo lưu giá trị
    /// rỗng trong tệp nên `sheet.read` mặc định không thấy lỗi; với `spill: true`
    /// phải thấy lỗi (công thức neo giữ nguyên, ô chặn giữ giá trị).
    func testSheetReadSpillBlockedAnchorShowsSpillError() throws {
        let b64 = try Fixtures.data("xlsx/rich-excel.xlsx").base64EncodedString()
        let h = try call("open", ["base64": b64, "lazy": true])["handle"] as! String
        try call("sheet.add", ["handle": h, "name": "Tràn"])
        try call("sheet.setValue", ["handle": h, "sheet": "Tràn", "ref": "D2", "value": ["t": "n", "v": 99]])
        try call("sheet.setFormula", ["handle": h, "sheet": "Tràn", "ref": "D1", "formula": "SEQUENCE(3)"])

        func at(_ r: [String: Any], _ ref: String) -> [String: Any]? {
            (r["cells"] as! [[String: Any]]).first { $0["ref"] as? String == ref }
        }
        func num(_ c: [String: Any]?) -> Double? { (c?["value"] as? [String: Any])?["v"] as? Double }
        func val(_ c: [String: Any]?) -> [String: Any]? { c?["value"] as? [String: Any] }

        // Mặc định (không spill): neo vẫn rỗng như lát 131 (không phủ lỗi khi tắt).
        let plain = try call("sheet.read", ["handle": h, "sheet": "Tràn", "range": "D1:D3"])
        XCTAssertEqual(val(at(plain, "D1"))?["t"] as? String, "empty", "khong spill: neo giu gia tri luu rong")

        // spill: true: neo = #SPILL!, công thức giữ nguyên, ô chặn giữ 99, D3 không phủ.
        let blocked = try call("sheet.read", ["handle": h, "sheet": "Tràn", "range": "D1:D3", "spill": true])
        XCTAssertEqual(val(at(blocked, "D1"))?["t"] as? String, "e", "neo bi chan phai la loi")
        XCTAssertEqual(val(at(blocked, "D1"))?["v"] as? String, "#SPILL!")
        XCTAssertEqual(at(blocked, "D1")?["formula"] as? String, "SEQUENCE(3)")
        XCTAssertEqual(num(at(blocked, "D2")), 99, "o chan giu gia tri")
        XCTAssertNil(at(blocked, "D3"), "tran bi chan: khong phu D3")

        // Xóa ô chặn → neo hết #SPILL!, trở lại giá trị lưu rỗng (lát 131), tràn xuất hiện.
        try call("sheet.clear", ["handle": h, "sheet": "Tràn", "ref": "D2"])
        let freed = try call("sheet.read", ["handle": h, "sheet": "Tràn", "range": "D1:D3", "spill": true])
        XCTAssertEqual(val(at(freed, "D1"))?["t"] as? String, "empty", "het chan: neo lai la gia tri luu rong")
        XCTAssertEqual(num(at(freed, "D2")), 2)
        XCTAssertEqual(num(at(freed, "D3")), 3)
        try call("close", ["handle": h])
    }

    /// Cùng hành vi cho `sheet.readRows` (dùng chung lớp phủ): neo bị chặn hiện
    /// #SPILL! trong cửa sổ hàng; xóa ô chặn thì lỗi biến mất, tràn xuất hiện.
    func testSheetReadRowsSpillBlockedAnchorShowsSpillError() throws {
        let b64 = try Fixtures.data("xlsx/rich-excel.xlsx").base64EncodedString()
        let h = try call("open", ["base64": b64, "lazy": true])["handle"] as! String
        try call("sheet.add", ["handle": h, "name": "Tràn"])
        try call("sheet.setValue", ["handle": h, "sheet": "Tràn", "ref": "D2", "value": ["t": "n", "v": 99]])
        try call("sheet.setFormula", ["handle": h, "sheet": "Tràn", "ref": "D1", "formula": "SEQUENCE(3)"])

        func at(_ r: [String: Any], _ ref: String) -> [String: Any]? {
            (r["cells"] as! [[String: Any]]).first { $0["ref"] as? String == ref }
        }
        func num(_ c: [String: Any]?) -> Double? { (c?["value"] as? [String: Any])?["v"] as? Double }
        func val(_ c: [String: Any]?) -> [String: Any]? { c?["value"] as? [String: Any] }

        let blocked = try call("sheet.readRows", ["handle": h, "sheet": "Tràn", "range": "D1:D3", "spill": true])
        XCTAssertEqual(val(at(blocked, "D1"))?["t"] as? String, "e", "neo bi chan phai la loi")
        XCTAssertEqual(val(at(blocked, "D1"))?["v"] as? String, "#SPILL!")
        XCTAssertEqual(num(at(blocked, "D2")), 99, "o chan giu gia tri")
        XCTAssertNil(at(blocked, "D3"), "tran bi chan: khong phu D3")

        try call("sheet.clear", ["handle": h, "sheet": "Tràn", "ref": "D2"])
        let freed = try call("sheet.readRows", ["handle": h, "sheet": "Tràn", "range": "D1:D3", "spill": true])
        XCTAssertEqual(val(at(freed, "D1"))?["t"] as? String, "empty", "het chan: neo lai la gia tri luu rong")
        XCTAssertEqual(num(at(freed, "D2")), 2)
        XCTAssertEqual(num(at(freed, "D3")), 3)
        try call("close", ["handle": h])
    }

    // MARK: M7 lát 173 — ô tràn tổng hợp kế thừa định dạng số của neo khi đọc với spill: true

    /// Excel áp định dạng số của neo cho cả vùng tràn; ô tràn không lưu trong
    /// tệp nên lớp phủ tổng hợp chúng với style 0 — nay phải chép style /
    /// numberFormat / isDate của neo. Ô đã có trong tệp giữ định dạng riêng
    /// của nó (ngoài phạm vi lát này).
    func testSheetReadRowsSpillOverlayInheritsAnchorNumberFormat() throws {
        let b64 = try Fixtures.data("xlsx/rich-excel.xlsx").base64EncodedString()
        let h = try call("open", ["base64": b64, "lazy": true])["handle"] as! String
        try call("sheet.add", ["handle": h, "name": "Tràn"])
        try call("sheet.setFormula", ["handle": h, "sheet": "Tràn", "ref": "D1", "formula": "SEQUENCE(3)"])
        try call("sheet.format", ["handle": h, "sheet": "Tràn", "ref": "D1", "change": ["numberFormat": "dd/mm/yyyy"]])
        // Đối chứng: neo không định dạng thì ô tràn giữ style 0.
        try call("sheet.setFormula", ["handle": h, "sheet": "Tràn", "ref": "F1", "formula": "SEQUENCE(3)"])

        func at(_ r: [String: Any], _ ref: String) -> [String: Any]? {
            (r["cells"] as! [[String: Any]]).first { $0["ref"] as? String == ref }
        }
        func num(_ c: [String: Any]?) -> Double? { (c?["value"] as? [String: Any])?["v"] as? Double }

        let spilled = try call("sheet.readRows", ["handle": h, "sheet": "Tràn", "range": "D1:F3", "spill": true])
        let d1 = at(spilled, "D1")!
        let d1Style = d1["style"] as? Int
        XCTAssertNotEqual(d1Style, 0, "neo D1 da duoc dinh dang so ngay")
        XCTAssertEqual(d1["numberFormat"] as? String, "dd/mm/yyyy", "neo giu dung ma dinh dang")
        XCTAssertEqual(d1["isDate"] as? Bool, true, "neo la dinh dang ngay")
        for ref in ["D2", "D3"] {
            let c = at(spilled, ref)!
            XCTAssertEqual(num(c), ref == "D2" ? 2 : 3, "\(ref) giu gia tri tran")
            XCTAssertEqual(c["style"] as? Int, d1Style, "\(ref) ke thua style cua neo D1")
            XCTAssertEqual(c["numberFormat"] as? String, "dd/mm/yyyy", "\(ref) ke thua dinh dang ngay cua neo")
            XCTAssertEqual(c["isDate"] as? Bool, true, "\(ref) ke thua co ngay cua neo")
        }
        // Đối chứng: neo F1 không định dạng (style 0, numberFormat "General")
        // → ô tràn F2/F3 kế thừa đúng như vậy, không có cờ ngày.
        for ref in ["F2", "F3"] {
            let c = at(spilled, ref)!
            XCTAssertEqual(c["style"] as? Int, 0, "\(ref) ke thua style 0 cua neo khong dinh dang")
            XCTAssertEqual(c["numberFormat"] as? String, "General", "\(ref) ke thua General cua neo")
            XCTAssertNil(c["isDate"], "\(ref) khong co co ngay")
        }
        // Cùng hành vi cho đường DOM sheet.read.
        let viaRead = try call("sheet.read", ["handle": h, "sheet": "Tràn", "range": "D1:D3", "spill": true])
        XCTAssertEqual(at(viaRead, "D2")?["style"] as? Int, d1Style, "sheet.read: D2 ke thua style cua neo")
        XCTAssertEqual(at(viaRead, "D2")?["numberFormat"] as? String, "dd/mm/yyyy", "sheet.read: D2 ke thua dinh dang ngay")
        try call("close", ["handle": h])
    }

    // MARK: M7 lát 133 — `used` của `sheet.read` gồm ô tràn khi `spill: true`

    /// `used` (vùng đã dùng) chỉ tính theo ô đã lưu nên ô tràn — không lưu giá trị
    /// trong tệp — không vào vùng; với `spill: true` phải gồm cả ô tràn (mức sheet,
    /// không giới hạn theo `range` yêu cầu).
    func testSheetReadUsedIncludesSpillCells() throws {
        let b64 = try Fixtures.data("xlsx/rich-excel.xlsx").base64EncodedString()
        let h = try call("open", ["base64": b64, "lazy": true])["handle"] as! String
        try call("sheet.add", ["handle": h, "name": "Tràn"])
        try call("sheet.setFormula", ["handle": h, "sheet": "Tràn", "ref": "D1", "formula": "SEQUENCE(3)"])

        func used(_ r: [String: Any]) -> String { r["used"] as! String }

        // Mặc định (không spill): chỉ neo đã lưu.
        let plain = try call("sheet.read", ["handle": h, "sheet": "Tràn", "range": "D1:D3"])
        XCTAssertEqual(used(plain), "D1", "khong spill: used chi theo o da luu")

        // spill: true, theo vùng: gồm D2/D3 tràn.
        let spilled = try call("sheet.read", ["handle": h, "sheet": "Tràn", "range": "D1:D3", "spill": true])
        XCTAssertEqual(used(spilled), "D1:D3")

        // spill: true, chỉ đọc neo: used vẫn mức sheet, gồm cả tràn ngoài vùng đọc.
        let narrow = try call("sheet.read", ["handle": h, "sheet": "Tràn", "range": "D1:D1", "spill": true])
        XCTAssertEqual(used(narrow), "D1:D3", "used la muc sheet, khong gioi han theo range")

        // spill: true, không range: gồm tràn.
        let whole = try call("sheet.read", ["handle": h, "sheet": "Tràn", "spill": true])
        XCTAssertEqual(used(whole), "D1:D3")

        // Tràn 2D: SEQUENCE(2,2) tại F1 → hộp bao D1:G3 (gồm cả D3 của tràn D1).
        try call("sheet.setFormula", ["handle": h, "sheet": "Tràn", "ref": "F1", "formula": "SEQUENCE(2,2)"])
        let twoD = try call("sheet.read", ["handle": h, "sheet": "Tràn", "spill": true])
        XCTAssertEqual(used(twoD), "D1:G3")
        try call("close", ["handle": h])
    }

    /// Tràn bị chặn: không có ô tràn nào nên `used` chỉ theo ô đã lưu (neo + ô chặn);
    /// xóa ô chặn thì tràn xuất hiện và `used` mở rộng theo.
    func testSheetReadUsedWithBlockedSpillStaysStored() throws {
        let b64 = try Fixtures.data("xlsx/rich-excel.xlsx").base64EncodedString()
        let h = try call("open", ["base64": b64, "lazy": true])["handle"] as! String
        try call("sheet.add", ["handle": h, "name": "Tràn"])
        try call("sheet.setValue", ["handle": h, "sheet": "Tràn", "ref": "D2", "value": ["t": "n", "v": 99]])
        try call("sheet.setFormula", ["handle": h, "sheet": "Tràn", "ref": "D1", "formula": "SEQUENCE(3)"])

        func used(_ r: [String: Any]) -> String { r["used"] as! String }

        let blocked = try call("sheet.read", ["handle": h, "sheet": "Tràn", "spill": true])
        XCTAssertEqual(used(blocked), "D1:D2", "tran bi chan: khong co o tran de mo rong used")

        try call("sheet.clear", ["handle": h, "sheet": "Tràn", "ref": "D2"])
        let freed = try call("sheet.read", ["handle": h, "sheet": "Tràn", "spill": true])
        XCTAssertEqual(used(freed), "D1:D3")
        try call("close", ["handle": h])
    }

    func testSheetSetValuesUsesPatchPathAndFallsBackToDOM() throws {
        let b64 = try Fixtures.data("real/sample-sheet.xlsx").base64EncodedString()
        let h = try call("open", ["base64": b64, "lazy": true])["handle"] as! String
        // Đọc trước để có chỉ mục hàng trong bộ đệm, rồi ghi: lần đọc sau phải thấy giá trị mới.
        let before = try call("sheet.readRows", ["handle": h, "from": 1, "count": 3])
        XCTAssertFalse((before["cells"] as! [[String: Any]]).isEmpty)
        let lastRow = before["lastRow"] as! Int
        let cells: [[String: Any]] = [
            ["ref": "A\(lastRow + 3)", "value": ["t": "s", "v": "vá qua bridge"]],
            ["ref": "B\(lastRow + 3)", "value": ["t": "n", "v": 12.5]],
        ]
        let r = try call("sheet.setValues", ["handle": h, "cells": cells])
        XCTAssertEqual(r["path"] as? String, "patch")
        XCTAssertEqual(r["count"] as? Int, 2)
        let after = try call("sheet.readRows", ["handle": h, "from": lastRow + 3, "count": 1])
        let got = (after["cells"] as! [[String: Any]])
        XCTAssertEqual((got.first { $0["ref"] as? String == "A\(lastRow + 3)" }?["value"] as? [String: Any])?["v"] as? String, "vá qua bridge")
        XCTAssertEqual(after["lastRow"] as? Int, lastRow + 3)
        // Xuất → mở lại bằng đường thường: tệp hợp lệ và giữ giá trị.
        let out = try call("exportBytes", ["handle": h])["base64"] as! String
        let h2 = try call("open", ["base64": out])["handle"] as! String
        let re = try call("sheet.read", ["handle": h2, "range": "B\(lastRow + 3):B\(lastRow + 3)"])
        XCTAssertEqual(((re["cells"] as! [[String: Any]]).first?["value"] as? [String: Any])?["v"] as? Double, 12.5)

        // Sheet đang ở dạng DOM → đường vá từ chối, bridge tự ghi bằng DOM.
        // Lát 301: `sheet.read` không còn dựng DOM (đọc qua SheetRowReader), nên
        // nạp DOM bằng một lệnh ghi qua DOM (setFormula) trước khi kiểm tra.
        try call("sheet.setFormula", ["handle": h2, "ref": "Z1", "formula": "1+1"])
        let r2 = try call("sheet.setValues", ["handle": h2, "cells": [["ref": "C1", "value": ["t": "n", "v": 5]]]])
        XCTAssertEqual(r2["path"] as? String, "dom")
        let c1 = try call("sheet.read", ["handle": h2, "range": "C1:C1"])
        XCTAssertEqual(((c1["cells"] as! [[String: Any]]).first?["value"] as? [String: Any])?["v"] as? Double, 5)
        XCTAssertFalse(try callExpectingError("sheet.setValues", ["handle": h, "cells": [["ref": "??", "value": 1]]]).isEmpty)
    }

    func testXlsxSaveDeltaWritesReopensAndPreservesUntouchedParts() throws {
        let dir = try Fixtures.scratchDirectory("xlsx-save-delta")
        let source = dir.appendingPathComponent("source.xlsx")
        let target = dir.appendingPathComponent("staging.xlsx")
        let sourceData = try Fixtures.data("xlsx/rich-excel.xlsx")
        try sourceData.write(to: source)

        let result = try call("xlsx.save", [
            "source_document_path": source.path,
            "target_path": target.path,
            "delta": [
                "cells": [
                    ["sheet": "Dữ liệu", "ref": "A1", "type": "string", "value": "đã lưu"],
                    ["sheet": "Dữ liệu", "ref": "G2", "formula": "C2*2", "cached": 500],
                    ["sheet": "Dữ liệu", "ref": "H2", "type": "number", "value": 12.5, "styleIndex": 1],
                ],
                "cleared_cells": [["sheet": "Dữ liệu", "range": "A2"]],
                "structural_ops": [
                    ["op": "sheet.freezePanes", "args": ["sheet": "Dữ liệu", "rows": 1, "cols": 1]],
                    ["op": "sheet.setTabColor", "args": ["sheet": "Dữ liệu", "color": "FF0000"]],
                    ["op": "sheet.setPrintArea", "args": ["sheet": "Dữ liệu", "range": "A1:H2"]],
                ],
            ],
        ])

        XCTAssertEqual(result["ok"] as? Bool, true)
        XCTAssertEqual(result["unsupported"] as? [String], [])
        XCTAssertFalse((result["changedParts"] as? [String] ?? []).isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: target.path))

        let savedData = try Data(contentsOf: target)
        let reopenedHandle = try call("open", ["base64": savedData.base64EncodedString()])["handle"] as! String
        let read = try call("sheet.read", ["handle": reopenedHandle, "sheet": "Dữ liệu", "range": "A1:H2"])
        let cells = read["cells"] as! [[String: Any]]
        let a1 = cells.first { $0["ref"] as? String == "A1" }!
        XCTAssertEqual((a1["value"] as! [String: Any])["v"] as? String, "đã lưu")
        let g2 = cells.first { $0["ref"] as? String == "G2" }!
        XCTAssertEqual(g2["formula"] as? String, "C2*2")
        let h2 = cells.first { $0["ref"] as? String == "H2" }!
        XCTAssertEqual((h2["value"] as! [String: Any])["v"] as? Double, 12.5)
        XCTAssertFalse(cells.contains { $0["ref"] as? String == "A2" })
    }

    func testXlsxSaveDeltaUnsupportedDoesNotWriteTarget() throws {
        let dir = try Fixtures.scratchDirectory("xlsx-save-unsupported")
        let source = dir.appendingPathComponent("source.xlsx")
        let target = dir.appendingPathComponent("staging.xlsx")
        try Fixtures.data("xlsx/rich-excel.xlsx").write(to: source)

        let result = try call("xlsx.save", [
            "source_document_path": source.path,
            "target_path": target.path,
            "delta": ["cells": [], "cleared_cells": [], "structural_ops": [["op": "sheet.add"]]],
        ])

        XCTAssertEqual(result["ok"] as? Bool, false)
        XCTAssertEqual(result["changedParts"] as? [String], [])
        XCTAssertFalse((result["unsupported"] as? [String] ?? []).isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
    }

    func testSheetStructuralOps() throws {
        let h = try openFixture("xlsx/rich-excel.xlsx")
        try call("sheet.insertRows", ["handle": h, "sheet": "Dữ liệu", "at": 3, "count": 2])
        try call("sheet.add", ["handle": h, "name": "Mới"])
        try call("sheet.rename", ["handle": h, "old": "Tổng hợp", "new": "TH"])
        try call("sheet.delete", ["handle": h, "name": "Ẩn"])
        let info = try call("info", ["handle": h])
        let names = (info["sheets"] as! [[String: Any]]).map { $0["name"] as! String }
        XCTAssertEqual(names, ["Dữ liệu", "TH", "Mới"])
        // hàng 3 cũ (Bút bi) đã xuống hàng 5 sau khi chèn 2 hàng
        let read = try call("sheet.read", ["handle": h, "sheet": "Dữ liệu", "range": "B5:B5"])
        XCTAssertEqual(((read["cells"] as! [[String: Any]]).first?["value"] as? [String: Any])?["v"] as? String, "Bút bi Thiên Long")
    }

    func testRealWorkbookThroughBridge() throws {
        for f in Fixtures.list("real", extensions: ["xlsx"]) {
            let h = try openFixture(f)
            let info = try call("info", ["handle": h])
            XCTAssertEqual(info["kind"] as? String, "xlsx")
            try call("sheet.setValue", ["handle": h, "sheetIndex": 0, "ref": "AZ900", "value": ["t": "s", "v": "bridge"]])
            let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
            let h2 = try call("open", ["base64": b64])["handle"] as! String
            let re = try call("sheet.read", ["handle": h2, "sheetIndex": 0, "range": "AZ900:AZ900"])
            XCTAssertEqual(((re["cells"] as! [[String: Any]]).first?["value"] as? [String: Any])?["v"] as? String, "bridge", f)
        }
    }

    // MARK: DOCX

    func testWordThroughBridge() throws {
        let h = try openFixture("docx/rich-word.docx")
        let info = try call("info", ["handle": h])
        XCTAssertEqual(info["kind"] as? String, "docx")
        let read = try call("doc.read", ["handle": h, "from": 0, "count": 2])
        let ps = read["paragraphs"] as! [[String: Any]]
        XCTAssertEqual(ps[0]["text"] as? String, "BÁO CÁO TỔNG KẾT NĂM 2026")
        XCTAssertEqual(ps[0]["style"] as? String, "Heading1")
        try call("doc.setText", ["handle": h, "index": 0, "text": "BÁO CÁO (BẢN CẦU NỐI)"])
        let n = try call("doc.replace", ["handle": h, "find": "Công ty TNHH 3T", "replace": "3T Group"])["count"] as! Int
        XCTAssertGreaterThan(n, 0)
        try call("doc.appendParagraph", ["handle": h, "text": "Dòng mới qua cầu nối"])
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        let h2 = try call("open", ["base64": b64])["handle"] as! String
        let re = try call("doc.read", ["handle": h2])["paragraphs"] as! [[String: Any]]
        XCTAssertEqual(re[0]["text"] as? String, "BÁO CÁO (BẢN CẦU NỐI)")
        XCTAssertEqual(re.last?["text"] as? String, "Dòng mới qua cầu nối")
    }

    // MARK: PPTX

    func testPresentationThroughBridge() throws {
        let h = try openFixture("pptx/rich-deck.pptx")
        XCTAssertEqual(try call("info", ["handle": h])["slides"] as? Int, 3)
        let s0 = try call("slide.read", ["handle": h, "index": 0])
        XCTAssertEqual(s0["title"] as? String, "Kế hoạch kinh doanh 2027")
        XCTAssertTrue((s0["notes"] as? String)?.contains("Chào mừng") ?? false)
        try call("slide.setText", ["handle": h, "index": 0, "shape": "Tiêu đề 1", "text": "Kế hoạch 2028"])
        try call("slide.setNotes", ["handle": h, "index": 2, "text": "Ghi chú cuối"])
        try call("slide.delete", ["handle": h, "index": 1])
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        let h2 = try call("open", ["base64": b64])["handle"] as! String
        XCTAssertEqual(try call("info", ["handle": h2])["slides"] as? Int, 2)
        XCTAssertEqual(try call("slide.read", ["handle": h2, "index": 0])["title"] as? String, "Kế hoạch 2028")
        XCTAssertEqual(try call("slide.read", ["handle": h2, "index": 1])["notes"] as? String, "Ghi chú cuối")
    }

    func testSetNotesReadsBackInTheSameSession() throws {
        let h = try openFixture("real/slides-saved-roundtrip.pptx")
        try call("slide.setNotes", ["handle": h, "index": 0, "text": "Ghi chú đọc lại cùng phiên"])
        XCTAssertEqual(try call("slide.read", ["handle": h, "index": 0])["notes"] as? String, "Ghi chú đọc lại cùng phiên")
        let exported = try call("exportBytes", ["handle": h])["base64"] as! String
        let reopened = try call("open", ["base64": exported])
        XCTAssertEqual(try call("slide.read", ["handle": reopened["handle"] as! String, "index": 0])["notes"] as? String,
                       "Ghi chú đọc lại cùng phiên")
    }

    // MARK: Lỗi

    func testErrorsAreStructured() throws {
        XCTAssertEqual(try callExpectingError("open", ["base64": "@@@"])["code"] as? String, "open")
        XCTAssertEqual(try callExpectingError("info", ["handle": "khong-co"])["code"] as? String, "handle")
        XCTAssertEqual(try callExpectingError("khongCoOp", [:])["code"] as? String, "op")
        let h = try openFixture("docx/rich-word.docx")
        XCTAssertEqual(try callExpectingError("sheet.read", ["handle": h])["code"] as? String, "kind", "docx không phải bảng tính")
    }

    func testMalformedJSONUsesRequestErrorCode() throws {
        let response = try JSONSerialization.jsonObject(with: bridge.handle(Data("{\"id\":1,".utf8))) as! [String: Any]
        let error = try XCTUnwrap(response["error"] as? [String: Any])
        XCTAssertEqual(response["ok"] as? Bool, false)
        XCTAssertEqual(error["code"] as? String, "request")
        XCTAssertEqual(error["message"] as? String, "JSON không hợp lệ")
    }

    func testNotesMasterCreationFailureUsesUnsupportedCode() throws {
        let package = try OPCPackage(data: Fixtures.data("pptx/rich-deck.pptx"))
        let presentation = try Presentation(package: package)
        let presentationRelationships = try package.relationships(of: presentation.mainPart)
        for relationship in presentationRelationships.filter(.notesMaster) {
            if let part = presentationRelationships.targetPart(relationship) { package.removePart(part) }
            presentationRelationships.remove(id: relationship.id)
        }
        try package.xml(presentation.mainPart).root.firstChild(NS.p, "notesMasterIdLst")?.removeFromParent()

        for slide in presentation.slides {
            guard let layout = slide.layoutPart,
                  let master = try package.relatedPart(from: layout, .slideMaster) else { continue }
            let masterRelationships = try package.relationships(of: master)
            for relationship in masterRelationships.filter(.theme) {
                masterRelationships.remove(id: relationship.id)
            }
        }

        let handle = try call("open", ["base64": try package.save().base64EncodedString()])["handle"] as! String
        let error = try callExpectingError("slide.setNotes", ["handle": handle, "index": 2, "text": "Ghi chú"])
        XCTAssertEqual(error["code"] as? String, "unsupported")
    }

    func testSaveToFileRoundTrip() throws {
        let h = try openFixture("xlsx/rich-excel.xlsx")
        let dir = try Fixtures.scratchDirectory("bridge-save")
        let url = dir.appendingPathComponent("out.xlsx")
        try call("sheet.setValue", ["handle": h, "sheetIndex": 0, "ref": "Z99", "value": ["t": "n", "v": 7]])
        try call("save", ["handle": h, "path": url.path])
        try call("close", ["handle": h])
        let h2 = try call("open", ["path": url.path])["handle"] as! String
        let re = try call("sheet.read", ["handle": h2, "sheetIndex": 0, "range": "Z99:Z99"])
        XCTAssertEqual(((re["cells"] as! [[String: Any]]).first?["value"] as? [String: Any])?["v"] as? Double, 7)
    }

    func testDocxSaveDeltaWritesReopensAndPreservesUntouchedParts() throws {
        let dir = try Fixtures.scratchDirectory("docx-save-delta")
        let source = dir.appendingPathComponent("source.docx")
        let target = dir.appendingPathComponent("staging.docx")
        let sourceData = try Fixtures.data("docx/rich-word.docx")
        try sourceData.write(to: source)
        let originalHandle = try call("open", ["base64": sourceData.base64EncodedString()])["handle"] as! String
        let originalParagraphs = try call("doc.read", ["handle": originalHandle])["paragraphs"] as! [[String: Any]]
        let originalRuns = originalParagraphs[1]["runs"] as! [[String: Any]]

        let result = try call("docx.save", [
            "source_document_path": source.path,
            "target_path": target.path,
            "delta": [
                "paragraphs": [
                    ["op": "setText", "index": 0, "text": "Đã sửa qua delta"],
                    ["op": "alignment", "index": 1, "value": "center"],
                    ["op": "replaceText", "index": 1, "find": "Ban Giám đốc", "replace": "Ban điều hành"],
                ],
                "cells": [["table": 0, "row": 0, "column": 0, "text": "Ô đã sửa"]],
            ],
        ])

        XCTAssertEqual(result["ok"] as? Bool, true)
        XCTAssertEqual(result["unsupported"] as? [String], [])
        XCTAssertEqual(result["changedParts"] as? [String], ["word/document.xml"])
        let savedData = try Data(contentsOf: target)
        let reopenedHandle = try call("open", ["base64": savedData.base64EncodedString()])["handle"] as! String
        let read = try call("doc.read", ["handle": reopenedHandle])
        let paragraphs = read["paragraphs"] as! [[String: Any]]
        XCTAssertEqual(paragraphs[0]["text"] as? String, "Đã sửa qua delta")
        XCTAssertEqual(paragraphs[1]["alignment"] as? String, "center")
        XCTAssertTrue((paragraphs[1]["text"] as? String)?.contains("Ban điều hành") == true)
        let savedRuns = paragraphs[1]["runs"] as! [[String: Any]]
        XCTAssertEqual(savedRuns.count, originalRuns.count, "thay một phần chữ giữ nguyên ranh giới run")
        for (before, after) in zip(originalRuns, savedRuns) {
            XCTAssertEqual(after["bold"] as? Bool, before["bold"] as? Bool)
            XCTAssertEqual(after["italic"] as? Bool, before["italic"] as? Bool)
            XCTAssertEqual(after["color"] as? String, before["color"] as? String)
            XCTAssertEqual(after["fontSize"] as? Double, before["fontSize"] as? Double)
        }
        let tables = read["tables"] as! [[[String]]]
        XCTAssertEqual(tables[0][0][0], "Ô đã sửa")
    }

    /// Chuỗi thao tác trộn (đổi nội dung xen lẫn insert/delete/append): chỉ số của mỗi thao tác tính theo trạng thái HIỆN
    /// TẠI (sau các thao tác trước) — kết quả phải bằng đúng việc áp lần lượt trực tiếp bằng thư viện.
    func testDocxSaveDeltaSequentialStructuralOpsMatchDirectApplication() throws {
        let dir = try Fixtures.scratchDirectory("docx-save-sequence")
        let source = dir.appendingPathComponent("source.docx")
        let target = dir.appendingPathComponent("staging.docx")
        let sourceData = try Fixtures.data("docx/rich-word.docx")
        try sourceData.write(to: source)
        let ops: [[String: Any]] = [
            ["op": "setText", "index": 0, "text": "đầu"],
            ["op": "insert", "index": 0, "text": "chèn sau đầu"],
            ["op": "setText", "index": 1, "text": "đoạn vừa chèn đã đổi"],   // chỉ số 1 = đoạn vừa chèn
            ["op": "append", "text": "cuối tài liệu"],
            ["op": "delete", "index": 2],                                  // đoạn gốc thứ hai nay ở chỉ số 2
            ["op": "setText", "index": 0, "text": "đầu lần hai"],
        ]
        let result = try call("docx.save", ["source_document_path": source.path, "target_path": target.path,
                                            "delta": ["paragraphs": ops]])
        XCTAssertEqual(result["ok"] as? Bool, true, "\(result)")

        let direct = try WordDocument(data: sourceData)
        try direct.paragraphs[0].setText("đầu")
        _ = try direct.insertParagraph("chèn sau đầu", style: nil, after: direct.paragraphs[0])
        direct.paragraphs[1].setText("đoạn vừa chèn đã đổi")
        _ = direct.appendParagraph("cuối tài liệu", style: nil)
        try direct.removeParagraph(direct.paragraphs[2])
        direct.paragraphs[0].setText("đầu lần hai")
        let saved = try WordDocument(data: try Data(contentsOf: target))
        XCTAssertEqual(saved.paragraphs.map(\.text), direct.paragraphs.map(\.text))
    }

    /// Hai kiểu tệp thật từng làm đường mở lười thất bại (`<sst/>` tự đóng; tiền tố `x:` + BOM): mở lười, đọc hàng, `xlsx.save`
    /// (ghi chuỗi mới + xóa ô) đều chạy, và tệp kết quả mở lại được bằng đường đầy đủ với giá trị đúng.
    func testLazyOpenWorksOnEmptySSTAndPrefixedWorkbooks() throws {
        for name in ["lazy-empty-sst.xlsx", "lazy-prefixed-bom.xlsx"] {
            let data = try Fixtures.data("xlsx/" + name)
            let h = try call("open", ["base64": data.base64EncodedString(), "lazy": true])["handle"] as! String
            let rows = try call("sheet.readRows", ["handle": h, "sheetIndex": 0, "from": 1, "count": 5])
            XCTAssertEqual((rows["cells"] as! [[String: Any]]).count, 10, name)
            XCTAssertEqual(rows["rowCount"] as? Int, 40, name)

            let dir = try Fixtures.scratchDirectory("lazy-edge-" + name)
            let source = dir.appendingPathComponent("source.xlsx"), target = dir.appendingPathComponent("staging.xlsx")
            try data.write(to: source)
            let result = try call("xlsx.save", [
                "source_document_path": source.path, "target_path": target.path,
                "delta": ["cells": [["sheet": "Số liệu", "ref": "C2", "type": "string", "value": "chuỗi mới <&>"],
                                    ["sheet": "Số liệu", "ref": "B3", "type": "number", "value": 99]],
                          "cleared_cells": [["sheet": "Số liệu", "range": "B5"]]],
            ])
            XCTAssertEqual(result["ok"] as? Bool, true, name)
            XCTAssertEqual(result["path"] as? String, "patch", "\(name): đường vá phải chạy trên tệp loại này")
            let wb = try Workbook(data: try Data(contentsOf: target))
            let ws = try wb.worksheet(at: 0)
            XCTAssertEqual(try ws.value("C2"), .string("chuỗi mới <&>"), name)
            XCTAssertEqual(try ws.value("B3"), .number(99), name)
            XCTAssertEqual(try ws.value("B5"), .empty, name)
        }
    }

    /// Lỗi mở KHÔNG bị nuốt thành câu chung: tệp có phần tài liệu chính là bảng tính nhưng hỏng báo lỗi của bảng tính;
    /// tệp không phải OOXML mới báo câu chung.
    func testOpenReportsOriginalErrorForMatchingKind() throws {
        let rels = "http://schemas.openxmlformats.org/package/2006/relationships"
        let od = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let package = OPCPackage()
        package.setData(Data("<broken".utf8), for: PartName("/xl/workbook.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml")
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(od)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>".utf8),
                        for: PartName("/_rels/.rels"))
        let broken = try package.save()
        for lazy in [false, true] {
            let error = try callExpectingError("open", ["base64": broken.base64EncodedString(), "lazy": lazy])
            let message = error["message"] as? String ?? ""
            XCTAssertTrue(message.contains("không mở được bảng tính"), "lazy=\(lazy): \(message)")
        }
        let notOOXML = try callExpectingError("open", ["base64": Data("không phải zip".utf8).base64EncodedString()])
        XCTAssertTrue((notOOXML["message"] as? String ?? "").contains("không nhận diện được"), "\(notOOXML)")
    }

    /// `sheet.layout` với `contentBounds`: có khi được hỏi, không có khi không hỏi.
    func testSheetLayoutContentBoundsIsOptIn() throws {
        let h = try openFixture("xlsx/rich-excel.xlsx")
        let plain = try call("sheet.layout", ["handle": h, "sheetIndex": 1])
        XCTAssertNil(plain["contentBounds"])
        let withBounds = try call("sheet.layout", ["handle": h, "sheetIndex": 1, "contentBounds": true])
        let b = try XCTUnwrap(withBounds["contentBounds"] as? [String: Int])
        XCTAssertGreaterThan(b["lastRow"] ?? 0, 0)
        XCTAssertGreaterThan(b["lastColumn"] ?? 0, 0)
    }

    /// Bộ nhớ đệm danh sách slide: đọc lại phải thấy trạng thái mới sau sửa tại chỗ, nhân đôi, di chuyển và xóa.
    func testSlideListCacheStaysCoherentAfterStructuralOps() throws {
        let data = try Fixtures.data("pptx/rich-deck.pptx")
        let h = try call("open", ["base64": data.base64EncodedString()])["handle"] as! String
        func title(_ i: Int) throws -> String? { try call("slide.read", ["handle": h, "index": i])["title"] as? String }
        let count = try Presentation(data: data).slides.count
        XCTAssertGreaterThanOrEqual(count, 2)
        let first = try title(0), second = try title(1)
        _ = try call("slide.setTitle", ["handle": h, "index": 0, "text": "Tiêu đề mới"])
        XCTAssertEqual(try title(0), "Tiêu đề mới")
        _ = try call("slide.duplicate", ["handle": h, "index": 0])           // nhân đôi: thêm một slide ngay sau slide 0
        XCTAssertEqual(try title(1), "Tiêu đề mới")
        XCTAssertEqual(try title(2), second)
        _ = try call("slide.move", ["handle": h, "from": 2, "to": 0])
        XCTAssertEqual(try title(0), second)
        _ = try call("slide.delete", ["handle": h, "index": 0])
        XCTAssertEqual(try title(0), "Tiêu đề mới")
        XCTAssertNotEqual(try title(0), first)
    }

    /// Bộ nhớ đệm danh sách đoạn/bảng của handle: sau mọi lệnh sửa, đọc lại phải thấy trạng thái mới (sửa tại chỗ, chèn,
    /// thêm cuối, xóa cả tài liệu thay thế) và đọc cửa sổ phải đúng như đọc toàn bộ.
    func testDocReadCacheStaysCoherentAfterEdits() throws {
        let data = try Fixtures.data("docx/rich-word.docx")
        let h = try call("open", ["base64": data.base64EncodedString()])["handle"] as! String
        func texts(_ args: [String: Any] = [:]) throws -> [String] {
            var a = args; a["handle"] = h
            return (try call("doc.read", a)["paragraphs"] as! [[String: Any]]).map { $0["text"] as! String }
        }
        let all0 = try texts()
        XCTAssertGreaterThan(all0.count, 2)
        // Cửa sổ khớp cắt từ toàn bộ (kể cả cửa sổ chạm đầu/cuối và from âm).
        XCTAssertEqual(try texts(["from": 1, "count": 2]), Array(all0[1..<3]))
        XCTAssertEqual(try texts(["from": all0.count - 1, "count": 5]), [all0.last!])
        XCTAssertEqual(try texts(["from": all0.count + 3, "count": 5]), [])
        XCTAssertEqual(try texts(["from": -1, "count": 2]), [all0[0]])

        _ = try call("doc.setText", ["handle": h, "index": 1, "text": "đã đổi tại chỗ"])
        XCTAssertEqual(try texts()[1], "đã đổi tại chỗ")

        _ = try call("doc.insertParagraph", ["handle": h, "afterIndex": 0, "text": "mới chèn"])
        let afterInsert = try texts()
        XCTAssertEqual(afterInsert.count, all0.count + 1)
        XCTAssertEqual(afterInsert[1], "mới chèn")
        XCTAssertEqual(afterInsert[2], "đã đổi tại chỗ")
        // Sửa theo chỉ số MỚI sau khi chèn (cache phải được dựng lại).
        _ = try call("doc.setText", ["handle": h, "index": 1, "text": "mới chèn, đã sửa"])
        XCTAssertEqual(try texts()[1], "mới chèn, đã sửa")

        _ = try call("doc.appendParagraph", ["handle": h, "text": "cuối cùng"])
        XCTAssertEqual(try texts().last, "cuối cùng")
        XCTAssertEqual(try texts().count, all0.count + 2)

        _ = try call("doc.replace", ["handle": h, "find": "cuối cùng", "replace": "đã thay"])
        XCTAssertEqual(try texts().last, "đã thay")
    }

    func testDocxSaveDeltaUnsupportedDoesNotWriteTarget() throws {
        let dir = try Fixtures.scratchDirectory("docx-save-unsupported")
        let source = dir.appendingPathComponent("source.docx")
        let target = dir.appendingPathComponent("staging.docx")
        try Fixtures.data("docx/rich-word.docx").write(to: source)

        let result = try call("docx.save", [
            "source_document_path": source.path,
            "target_path": target.path,
            "delta": ["paragraphs": [["op": "insertImage", "index": 0]]],
        ])

        XCTAssertEqual(result["ok"] as? Bool, false)
        XCTAssertEqual(result["changedParts"] as? [String], [])
        XCTAssertFalse((result["unsupported"] as? [String] ?? []).isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
    }

    func testPptxSaveDeltaWritesReopensAndPreservesUntouchedParts() throws {
        let dir = try Fixtures.scratchDirectory("pptx-save-delta")
        let source = dir.appendingPathComponent("source.pptx")
        let target = dir.appendingPathComponent("staging.pptx")
        let sourceData = try Fixtures.data("pptx/rich-deck.pptx")
        try sourceData.write(to: source)

        let result = try call("pptx.save", [
            "source_document_path": source.path,
            "target_path": target.path,
            "delta": [
                "slides": [
                    ["op": "shape.replaceText", "slide": 0, "shape": "Tiêu đề 1", "find": "2027", "replace": "2028"],
                    ["op": "shape.rename", "slide": 0, "shape": "Tiêu đề 1", "name": "Tiêu đề chính"],
                    ["op": "slide.setNotes", "slide": 0, "text": "Ghi chú đã cập nhật"],
                    ["op": "slide.setTitle", "slide": 1, "text": "Mục tiêu 2028"],
                ],
            ],
        ])

        XCTAssertEqual(result["ok"] as? Bool, true)
        XCTAssertEqual(result["unsupported"] as? [String], [])
        let changedParts = result["changedParts"] as? [String] ?? []
        XCTAssertTrue(changedParts.contains("ppt/slides/slide1.xml"))
        XCTAssertTrue(changedParts.contains { $0.hasPrefix("ppt/notesSlides/") })
        XCTAssertFalse(changedParts.contains { $0.hasPrefix("ppt/media/") })
        XCTAssertTrue(changedParts.contains("ppt/slides/slide2.xml"))
        XCTAssertFalse(changedParts.contains("ppt/slides/slide3.xml"))
        XCTAssertFalse(changedParts.contains("ppt/theme/theme1.xml"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: target.path))

        let savedData = try Data(contentsOf: target)
        let reopenedHandle = try call("open", ["base64": savedData.base64EncodedString()])["handle"] as! String
        let slide = try call("slide.read", ["handle": reopenedHandle, "index": 0])
        XCTAssertEqual(slide["title"] as? String, "Kế hoạch kinh doanh 2028")
        XCTAssertEqual(slide["notes"] as? String, "Ghi chú đã cập nhật")
        let reopenedDeck = try Presentation(data: savedData)
        for slide in reopenedDeck.slides {
            XCTAssertLessThanOrEqual(try reopenedDeck.package.relationships(of: slide.part).filter(.notesSlide).count, 1)
        }
        let shapes = slide["shapes"] as? [[String: Any]] ?? []
        XCTAssertTrue(shapes.contains { $0["name"] as? String == "Tiêu đề chính" })
        XCTAssertEqual(try call("slide.read", ["handle": reopenedHandle, "index": 1])["title"] as? String, "Mục tiêu 2028")
    }

    func testPptxSaveDeltaRejectsDuplicateNotesRelationships() throws {
        let dir = try Fixtures.scratchDirectory("pptx-save-duplicate-notes")
        let source = dir.appendingPathComponent("source.pptx")
        let target = dir.appendingPathComponent("staging.pptx")
        let package = try OPCPackage(data: Fixtures.data("pptx/rich-deck.pptx"))
        let presentation = try Presentation(package: package)
        let slide = try XCTUnwrap(presentation.slides.first)
        let notesPart = try XCTUnwrap(slide.notesPart)
        try package.relationships(of: slide.part).add(.notesSlide, to: notesPart, reuseExisting: false)
        try package.save().write(to: source)

        let error = try callExpectingError("pptx.save", [
            "source_document_path": source.path,
            "target_path": target.path,
            "delta": ["slides": []],
        ])

        XCTAssertEqual(error["code"] as? String, "reopen")
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
    }

    func testPptxSaveDeltaUnsupportedDoesNotWriteTarget() throws {
        let dir = try Fixtures.scratchDirectory("pptx-save-unsupported")
        let source = dir.appendingPathComponent("source.pptx")
        let target = dir.appendingPathComponent("staging.pptx")
        try Fixtures.data("pptx/rich-deck.pptx").write(to: source)

        let result = try call("pptx.save", [
            "source_document_path": source.path,
            "target_path": target.path,
            "delta": ["slides": [["op": "slide.setTransition", "slide": 0]]],
        ])

        XCTAssertEqual(result["ok"] as? Bool, false)
        XCTAssertEqual(result["changedParts"] as? [String], [])
        XCTAssertFalse((result["unsupported"] as? [String] ?? []).isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
    }

    func testPptxSaveDeltaAddsAndDeletesSlide() throws {
        let dir = try Fixtures.scratchDirectory("pptx-slide-structure-delta")
        let source = dir.appendingPathComponent("source.pptx")
        let target = dir.appendingPathComponent("staging.pptx")
        try Fixtures.data("pptx/rich-deck.pptx").write(to: source)

        let result = try call("pptx.save", [
            "source_document_path": source.path,
            "target_path": target.path,
            "delta": ["slides": [
                ["op": "slide.delete", "slide": 1],
                ["op": "slide.add", "layoutName": "Title and Content", "index": 1],
            ]],
        ])

        XCTAssertEqual(result["ok"] as? Bool, true)
        XCTAssertEqual(result["unsupported"] as? [String], [])
        XCTAssertTrue((result["changedParts"] as? [String] ?? []).contains("ppt/presentation.xml"))
        let savedData = try Data(contentsOf: target)
        let reopenedHandle = try call("open", ["base64": savedData.base64EncodedString()])["handle"] as! String
        XCTAssertEqual(try call("info", ["handle": reopenedHandle])["slides"] as? Int, 3)
        XCTAssertEqual(try call("slide.read", ["handle": reopenedHandle, "index": 1])["title"] as? String, "")
    }

    // MARK: Bridge ops mới — hyperlink và core properties

    func testSheetHyperlinkBridgeRoundTrip() throws {
        let h = try openFixture("xlsx/rich-excel.xlsx")
        try call("sheet.setHyperlink", ["handle": h, "sheet": "Dữ liệu", "ref": "A1", "target": "https://example.invalid/tai-lieu"])
        var links = try call("sheet.hyperlinks", ["handle": h, "sheet": "Dữ liệu"])["hyperlinks"] as! [[String: Any]]
        XCTAssertTrue(links.contains { $0["cell"] as? String == "A1" && $0["target"] as? String == "https://example.invalid/tai-lieu" })

        // Xuất → mở lại bằng bridge mới → liên kết vẫn còn.
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        let h2 = try call("open", ["base64": b64])["handle"] as! String
        links = try call("sheet.hyperlinks", ["handle": h2, "sheet": "Dữ liệu"])["hyperlinks"] as! [[String: Any]]
        XCTAssertTrue(links.contains { $0["cell"] as? String == "A1" })

        // Xóa → xuất → mở lại → liên kết không còn.
        try call("sheet.removeHyperlink", ["handle": h2, "sheet": "Dữ liệu", "ref": "A1"])
        let b64b = try call("exportBytes", ["handle": h2])["base64"] as! String
        let h3 = try call("open", ["base64": b64b])["handle"] as! String
        links = try call("sheet.hyperlinks", ["handle": h3, "sheet": "Dữ liệu"])["hyperlinks"] as! [[String: Any]]
        XCTAssertFalse(links.contains { $0["cell"] as? String == "A1" })
    }

    func testSetPropertiesBridgeRoundTrip() throws {
        let h = try openFixture("docx/rich-word.docx")
        try call("setProperties", ["handle": h, "title": "Tieu de test", "creator": "Tester"])
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        let savedData = Data(base64Encoded: b64)!
        let pkg = try OPCPackage(data: savedData)
        let part = try pkg.relatedPart(from: .root, .coreProperties)
        XCTAssertNotNil(part)
        let core = try pkg.xml(part!)
        XCTAssertEqual(core.root.firstChild(NS.dc, "title")?.textContent, "Tieu de test")
        XCTAssertEqual(core.root.firstChild(NS.dc, "creator")?.textContent, "Tester")
    }

    func testSheetAutoFilterBridgeRoundTrip() throws {
        let h = try openFixture("xlsx/rich-excel.xlsx")
        try call("sheet.setAutoFilter", ["handle": h, "sheet": "Dữ liệu", "range": "A1:E2"])
        var b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        var sheetXML = try RoundTrip.partString(Data(base64Encoded: b64)!, "xl/worksheets/sheet1.xml")
        XCTAssertTrue(sheetXML.contains("<autoFilter ref=\"A1:E2\"/>"), sheetXML)

        // Xóa → xuất → mở lại → không còn autoFilter.
        let h2 = try call("open", ["base64": b64])["handle"] as! String
        try call("sheet.removeAutoFilter", ["handle": h2, "sheet": "Dữ liệu"])
        b64 = try call("exportBytes", ["handle": h2])["base64"] as! String
        sheetXML = try RoundTrip.partString(Data(base64Encoded: b64)!, "xl/worksheets/sheet1.xml")
        XCTAssertFalse(sheetXML.contains("<autoFilter "), sheetXML)
    }

    func testSlideDuplicateBridgeRoundTrip() throws {
        let h = try openFixture("pptx/rich-deck.pptx")
        XCTAssertEqual(try call("info", ["handle": h])["slides"] as? Int, 3)
        let dup = try call("slide.duplicate", ["handle": h, "index": 0])
        XCTAssertEqual(dup["slides"] as? Int, 4)
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        let h2 = try call("open", ["base64": b64])["handle"] as! String
        XCTAssertEqual(try call("info", ["handle": h2])["slides"] as? Int, 4)
    }

    func testSheetDimensionsAndPageSetupBridgeRoundTrip() throws {
        let h = try openFixture("xlsx/rich-excel.xlsx")
        try call("sheet.setColumnWidth", ["handle": h, "sheet": "Dữ liệu", "col": 2, "width": 20.5])
        try call("sheet.setColumnHidden", ["handle": h, "sheet": "Dữ liệu", "col": 3, "hidden": true])
        try call("sheet.setRowHeight", ["handle": h, "sheet": "Dữ liệu", "row": 2, "height": 30])
        try call("sheet.setRowHidden", ["handle": h, "sheet": "Dữ liệu", "row": 3, "hidden": true])
        try call("sheet.setPageSetup", ["handle": h, "sheet": "Dữ liệu",
                                        "margins": ["left": 0.5, "right": 0.5, "top": 0.5, "bottom": 0.5, "header": 0.2, "footer": 0.2],
                                        "orientation": "landscape", "paperSize": 9])
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        let sheetXML = try RoundTrip.partString(Data(base64Encoded: b64)!, "xl/worksheets/sheet1.xml")
        XCTAssertTrue(sheetXML.contains("width=\"20.5\""), sheetXML)
        XCTAssertTrue(sheetXML.contains("hidden=\"1\""), sheetXML)
        XCTAssertTrue(sheetXML.contains("ht=\"30\""), sheetXML)
        XCTAssertTrue(sheetXML.contains("<pageMargins left=\"0.5\""), sheetXML)
        XCTAssertTrue(sheetXML.contains("orientation=\"landscape\""), sheetXML)
        XCTAssertTrue(sheetXML.contains("paperSize=\"9\""), sheetXML)
    }

    func testSheetStateAndWorkbookOptionsBridge() throws {
        let h = try openFixture("xlsx/rich-excel.xlsx")
        let sheets = try call("info", ["handle": h])["sheets"] as! [[String: Any]]
        let other = sheets.first { ($0["name"] as? String) != "Dữ liệu" }!
        let otherName = other["name"] as! String
        try call("sheet.setState", ["handle": h, "sheet": otherName, "state": "hidden"])
        let after = try call("info", ["handle": h])["sheets"] as! [[String: Any]]
        XCTAssertEqual(after.first { ($0["name"] as? String) == otherName }!["state"] as? String, "hidden")
        try call("workbook.setCalculationOptions", ["handle": h, "calcMode": "manual", "iterate": false, "date1904": false])
        try call("workbook.setTheme", ["handle": h, "preset": "ocean"])
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        let wbXML = try RoundTrip.partString(Data(base64Encoded: b64)!, "xl/workbook.xml")
        XCTAssertTrue(wbXML.contains("calcMode=\"manual\""), wbXML)
        let h2 = try call("open", ["base64": b64])["handle"] as! String
        let reopened = try call("info", ["handle": h2])["sheets"] as! [[String: Any]]
        XCTAssertEqual(reopened.first { ($0["name"] as? String) == otherName }!["state"] as? String, "hidden")
    }

    func testDocSetSpacingBridgeRoundTrip() throws {
        let h = try openFixture("docx/rich-word.docx")
        try call("doc.setSpacing", ["handle": h, "index": 0, "before": 120, "after": 60, "line": 360, "lineRule": "auto"])
        let read = try call("doc.read", ["handle": h, "from": 0, "count": 1])["paragraphs"] as! [[String: Any]]
        let spacing = read.first!["spacing"] as! [String: Any]
        XCTAssertEqual(spacing["before"] as? Int, 120)
        XCTAssertEqual(spacing["line"] as? Int, 360)
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        let h2 = try call("open", ["base64": b64])["handle"] as! String
        let re = try call("doc.read", ["handle": h2, "from": 0, "count": 1])["paragraphs"] as! [[String: Any]]
        XCTAssertEqual((re.first!["spacing"] as! [String: Any])["after"] as? Int, 60)
    }

    func testDocSetRunEffectBridgeRoundTrip() throws {
        let h = try openFixture("docx/rich-word.docx")
        try call("doc.setRunEffect", ["handle": h, "index": 1, "run": 0, "effect": "caps", "on": true])
        try call("doc.setRunEffect", ["handle": h, "index": 1, "run": 0, "effect": "shadow", "on": true])
        let read = try call("doc.read", ["handle": h, "from": 1, "count": 1])["paragraphs"] as! [[String: Any]]
        let runs = read.first!["runs"] as! [[String: Any]]
        XCTAssertEqual(runs.first!["caps"] as? Bool, true)
        XCTAssertEqual(runs.first!["shadow"] as? Bool, true)
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        let h2 = try call("open", ["base64": b64])["handle"] as! String
        let re = try call("doc.read", ["handle": h2, "from": 1, "count": 1])["paragraphs"] as! [[String: Any]]
        let reRuns = re.first!["runs"] as! [[String: Any]]
        XCTAssertEqual(reRuns.first!["caps"] as? Bool, true)
        XCTAssertEqual(reRuns.first!["shadow"] as? Bool, true)
    }

    func testDocSetNumberingBridgeRoundTrip() throws {
        let h = try openFixture("docx/rich-word.docx")
        try call("doc.setNumbering", ["handle": h, "index": 0, "format": "bullet"])
        var read = try call("doc.read", ["handle": h, "from": 0, "count": 1])["paragraphs"] as! [[String: Any]]
        var numbering = read.first!["numbering"] as! [String: Any]
        XCTAssertEqual(numbering["format"] as? String, "bullet")
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        let h2 = try call("open", ["base64": b64])["handle"] as! String
        read = try call("doc.read", ["handle": h2, "from": 0, "count": 1])["paragraphs"] as! [[String: Any]]
        numbering = read.first!["numbering"] as! [String: Any]
        XCTAssertEqual(numbering["format"] as? String, "bullet")
        try call("doc.removeNumbering", ["handle": h2, "index": 0])
        read = try call("doc.read", ["handle": h2, "from": 0, "count": 1])["paragraphs"] as! [[String: Any]]
        XCTAssertNil(read.first!["numbering"])
    }

    func testDocInsertFieldBridgeRoundTrip() throws {
        let h = try openFixture("docx/rich-word.docx")
        try call("doc.insertField", ["handle": h, "index": 0, "instruction": "PAGE", "result": "3"])
        var read = try call("doc.read", ["handle": h, "from": 0, "count": 1])["paragraphs"] as! [[String: Any]]
        XCTAssertTrue((read.first!["text"] as! String).hasSuffix("3"))
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        let h2 = try call("open", ["base64": b64])["handle"] as! String
        read = try call("doc.read", ["handle": h2, "from": 0, "count": 1])["paragraphs"] as! [[String: Any]]
        XCTAssertTrue((read.first!["text"] as! String).hasSuffix("3"))
    }

    func testSlideTransitionAnimationBridge() throws {
        let h = try openFixture("pptx/rich-deck.pptx")
        let tr = try call("slide.transition", ["handle": h, "index": 0])
        XCTAssertEqual(tr["found"] as? Bool, true)
        XCTAssertEqual(tr["type"] as? String, "prism")
        try call("slide.setTransition", ["handle": h, "index": 0, "type": "fade", "speed": "fast", "durationMs": 1000])
        let tr2 = try call("slide.transition", ["handle": h, "index": 0])
        XCTAssertEqual(tr2["type"] as? String, "fade")
        XCTAssertEqual(tr2["speed"] as? String, "fast")
        XCTAssertEqual(tr2["durationMs"] as? Int, 1000)
        try call("slide.addFadeEntrance", ["handle": h, "index": 0, "shapeId": 3, "delayMs": 100, "durationMs": 600])
        let anims = try call("slide.animations", ["handle": h, "index": 0])["animations"] as! [[String: Any]]
        XCTAssertEqual(anims.count, 1)
        XCTAssertEqual(anims[0]["presetID"] as? Int, 10)
        XCTAssertEqual(anims[0]["shapeId"] as? Int, 3)
        let removed = try call("slide.removeTransition", ["handle": h, "index": 0])["removed"] as? Bool
        XCTAssertEqual(removed, true)
        try call("slide.removeAnimations", ["handle": h, "index": 0])
        let anims2 = try call("slide.animations", ["handle": h, "index": 0])["animations"] as! [[String: Any]]
        XCTAssertTrue(anims2.isEmpty)
    }

    func testSlideAnimationStepsTimingBridge() throws {
        let h = try openFixture("pptx/rich-deck.pptx")
        var steps = try call("slide.animationSteps", ["handle": h, "index": 0])["steps"] as! [[String: Any]]
        XCTAssertTrue(steps.isEmpty)
        try call("slide.addFadeEntrance", ["handle": h, "index": 0, "shapeId": 3, "delayMs": 100, "durationMs": 600])
        steps = try call("slide.animationSteps", ["handle": h, "index": 0])["steps"] as! [[String: Any]]
        XCTAssertEqual(steps.count, 1)
        XCTAssertEqual(steps[0]["presetID"] as? Int, 10)
        XCTAssertEqual(steps[0]["shapeId"] as? Int, 3)
        XCTAssertEqual(steps[0]["durationMs"] as? Int, 600)
        XCTAssertEqual(steps[0]["delayMs"] as? Int, 100)
        let changed = try call("slide.setAnimationTiming", ["handle": h, "index": 0, "shapeId": 3, "durationMs": 1200, "delayMs": 250])["changed"] as? Int
        XCTAssertEqual(changed, 1)
        steps = try call("slide.animationSteps", ["handle": h, "index": 0])["steps"] as! [[String: Any]]
        XCTAssertEqual(steps[0]["durationMs"] as? Int, 1200)
        XCTAssertEqual(steps[0]["delayMs"] as? Int, 250)
        let none = try call("slide.setAnimationTiming", ["handle": h, "index": 0, "shapeId": 999, "durationMs": 1000])["changed"] as? Int
        XCTAssertEqual(none, 0)
    }

    func testDocSectionsBridge() throws {
        let h = try openFixture("docx/rich-word.docx")
        let sections = try call("doc.sections", ["handle": h])["sections"] as! [[String: Any]]
        XCTAssertEqual(sections.count, 1)
        let headerLinked = sections.first!["headerLinked"] as! [String: Bool]
        XCTAssertEqual(headerLinked["default"], false)
        // Section đầu tiên không liên kết được + index ngoài phạm vi đều báo lỗi.
        _ = try callExpectingError("doc.setSectionLinked", ["handle": h, "index": 0, "kind": "header", "linked": true])
        _ = try callExpectingError("doc.setSectionLinked", ["handle": h, "index": 5, "kind": "header", "linked": true])
        // Thuộc tính section qua bridge: đọc giá trị fixture + ghi/đọc lại.
        XCTAssertEqual(sections.first!["pageWidth"] as? Int, 11906)
        XCTAssertEqual(sections.first!["marginLeft"] as? Int, 1701)
        try call("doc.setSectionProperties", ["handle": h, "index": 0, "pageWidth": 11906, "pageHeight": 8391,
                                              "orientation": "landscape", "marginTop": 1440, "marginRight": 1440,
                                              "marginBottom": 1440, "marginLeft": 1440,
                                              "breakType": "continuous", "titlePage": true, "columns": 2])
        let after = try call("doc.sections", ["handle": h])["sections"] as! [[String: Any]]
        XCTAssertEqual(after.first!["orientation"] as? String, "landscape")
        XCTAssertEqual(after.first!["marginTop"] as? Int, 1440)
        XCTAssertEqual(after.first!["breakType"] as? String, "continuous")
        XCTAssertEqual(after.first!["titlePage"] as? Bool, true)
        XCTAssertEqual(after.first!["columns"] as? Int, 2)
        _ = try callExpectingError("doc.setSectionProperties", ["handle": h, "index": 9, "columns": 2])
    }

    func testDocInsertFootnoteBridge() throws {
        let h = try openFixture("docx/rich-word.docx")
        let r = try call("doc.insertFootnote", ["handle": h, "index": 0, "text": "Chú thích qua bridge"])
        XCTAssertEqual(r["id"] as? Int, 2)
        let r2 = try call("doc.insertEndnote", ["handle": h, "index": 0, "text": "Endnote qua bridge"])
        XCTAssertEqual(r2["id"] as? Int, 2)
        let saved = try call("exportBytes", ["handle": h])["base64"] as? String
        XCTAssertNotNil(saved)
    }

    func testDocWatermarkBridge() throws {
        let h = try openFixture("docx/rich-word.docx")
        XCTAssertTrue(try call("doc.watermark", ["handle": h]).isEmpty)
        try call("doc.setWatermark", ["handle": h, "text": "BẢN NHÁP"])
        XCTAssertEqual(try call("doc.watermark", ["handle": h])["text"] as? String, "BẢN NHÁP")
        try call("doc.removeWatermark", ["handle": h])
        XCTAssertTrue(try call("doc.watermark", ["handle": h]).isEmpty)
    }

    func testDocRunTextEffectsBridge() throws {
        let h = try openFixture("docx/rich-word.docx")
        try call("doc.setRunTextEffects", ["handle": h, "index": 0, "run": 0,
                                           "glow": ["color": "FF0000", "alpha": 60, "radiusPt": 8],
                                           "reflection": ["preset": "standard"],
                                           "softEdgePt": 2.5,
                                           "textFill": ["color": "00B050", "alpha": 100]])
        try call("doc.setRunTextEffects", ["handle": h, "index": 0, "run": 0,
                                           "textFill": ["stops": [["pos": 0, "color": "FF0000"], ["pos": 100, "color": "0000FF", "alpha": 80]],
                                                        "angle": 90]])
        _ = try callExpectingError("doc.setRunTextEffects", ["handle": h, "index": 0, "run": 0,
                                                             "glow": ["color": "ZZZ", "radiusPt": 1]])
        _ = try callExpectingError("doc.setRunTextEffects", ["handle": h, "index": 0, "run": 99, "softEdgePt": 1])
        try call("doc.setRunTextEffects", ["handle": h, "index": 0, "run": 0,
                                           "glow": [String: Any](), "reflection": [String: Any](), "textFill": [String: Any]()])
    }

    func testSlideEntranceBridge() throws {
        let h = try openFixture("pptx/rich-deck.pptx")
        try call("slide.addFadeEntrance", ["handle": h, "index": 0, "shapeId": 3, "durationMs": 700])
        try call("slide.addEntranceEffect", ["handle": h, "index": 0, "shapeId": 4, "presetID": 3, "filter": "blinds", "durationMs": 800])
        try call("slide.addAppearEntrance", ["handle": h, "index": 0, "shapeId": 2])
        let steps = try call("slide.animationSteps", ["handle": h, "index": 0])["steps"] as! [[String: Any]]
        XCTAssertEqual(steps.count, 3)
        _ = try callExpectingError("slide.addEntranceEffect", ["handle": h, "index": 0, "shapeId": 4, "presetID": 0, "filter": "blinds"])
        _ = try callExpectingError("slide.addFadeEntrance", ["handle": h, "index": 0, "shapeId": 999])
    }

    func testSlideShowSettingsBridgeRoundTrip() throws {
        let h = try openFixture("pptx/rich-deck.pptx")
        var settings = try call("slide.showSettings", ["handle": h])
        XCTAssertEqual(settings["loop"] as? Bool, false)
        try call("slide.setShowSettings", ["handle": h, "loop": true, "useTimings": false])
        settings = try call("slide.showSettings", ["handle": h])
        XCTAssertEqual(settings["loop"] as? Bool, true)
        XCTAssertEqual(settings["useTimings"] as? Bool, false)
        XCTAssertEqual(settings["showAnimation"] as? Bool, true)
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        let h2 = try call("open", ["base64": b64])["handle"] as! String
        settings = try call("slide.showSettings", ["handle": h2])
        XCTAssertEqual(settings["loop"] as? Bool, true)
        XCTAssertEqual(settings["useTimings"] as? Bool, false)
    }

    func testSlideThemeBridge() throws {
        let h = try openFixture("pptx/rich-deck.pptx")
        let theme = try call("slide.theme", ["handle": h])
        XCTAssertEqual(theme["found"] as? Bool, true)
        XCTAssertEqual(theme["name"] as? String, "Office")
        let colors = theme["colors"] as! [String: String]
        XCTAssertEqual(colors["accent1"], "18A303")
        XCTAssertEqual(theme["majorFontLatin"] as? String, "Arial")
    }

    func testSheetRewriteLegacyConcatBridge() throws {
        let h = try openFixture("xlsx/rich-excel.xlsx")
        try call("sheet.setFormula", ["handle": h, "ref": "Z99", "formula": "CONCAT(A1, B1)"])
        let result = try call("sheet.rewriteLegacyConcat", ["handle": h])
        XCTAssertEqual(result["changed"] as? Int, 1)
        let read = try call("sheet.read", ["handle": h, "range": "Z99:Z99"])
        let cells = read["cells"] as! [[String: Any]]
        XCTAssertEqual(cells.first?["formula"] as? String, "((A1)&(B1))")
    }

    func testDocStyleAndRevisionsBridge() throws {
        let h = try openFixture("docx/rich-word.docx")
        let count = try call("doc.acceptAllRevisions", ["handle": h])["count"] as! Int
        XCTAssertGreaterThanOrEqual(count, 0)
        try call("doc.setStyle", ["handle": h, "index": 0, "style": "Title"])
        let read = try call("doc.read", ["handle": h, "from": 0, "count": 1])
        let paras = read["paragraphs"] as! [[String: Any]]
        XCTAssertEqual(paras.first!["style"] as? String, "Title")
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        let h2 = try call("open", ["base64": b64])["handle"] as! String
        let re = try call("doc.read", ["handle": h2, "from": 0, "count": 1])["paragraphs"] as! [[String: Any]]
        XCTAssertEqual(re.first!["style"] as? String, "Title")
    }

    func testSlideTitleAndRenameShapeBridge() throws {
        let h = try openFixture("pptx/rich-deck.pptx")
        try call("slide.setTitle", ["handle": h, "index": 0, "text": "Tieu de moi"])
        let read = try call("slide.read", ["handle": h, "index": 0])
        XCTAssertEqual(read["title"] as? String, "Tieu de moi")
        let shapes = read["shapes"] as! [[String: Any]]
        let firstName = shapes.first!["name"] as! String
        try call("slide.renameShape", ["handle": h, "index": 0, "shape": firstName, "new": "Khung moi"])
        let re = try call("slide.read", ["handle": h, "index": 0])["shapes"] as! [[String: Any]]
        XCTAssertTrue(re.contains { ($0["name"] as? String) == "Khung moi" })
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        let h2 = try call("open", ["base64": b64])["handle"] as! String
        XCTAssertEqual(try call("slide.read", ["handle": h2, "index": 0])["title"] as? String, "Tieu de moi")
    }

    func testSheetViewPrintProtectionValidationBridge() throws {
        let h = try openFixture("xlsx/rich-excel.xlsx")
        try call("sheet.setViewOptions", ["handle": h, "sheet": "Dữ liệu",
                                          "options": ["showGridLines": false, "showRowColumnHeaders": true, "zoomScale": 150]])
        try call("sheet.setPrintOptions", ["handle": h, "sheet": "Dữ liệu",
                                           "options": ["gridLines": true, "headings": true]])
        try call("sheet.setSheetProtection", ["handle": h, "sheet": "Dữ liệu", "options": [:]])
        try call("workbook.setWorkbookProtection", ["handle": h, "lockStructure": true])
        try call("sheet.addDataValidation", ["handle": h, "sheet": "Dữ liệu", "range": "A1:A2",
                                             "rule": ["type": "whole", "operator": "between", "formula1": "1", "formula2": "10"]])
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        let saved = Data(base64Encoded: b64)!
        let sheetXML = try RoundTrip.partString(saved, "xl/worksheets/sheet1.xml")
        XCTAssertTrue(sheetXML.contains("showGridLines=\"0\""), sheetXML)
        XCTAssertTrue(sheetXML.contains("zoomScale=\"150\""), sheetXML)
        XCTAssertTrue(sheetXML.contains("<printOptions"), sheetXML)
        XCTAssertTrue(sheetXML.contains("gridLines=\"1\""), sheetXML)
        XCTAssertTrue(sheetXML.contains("<sheetProtection"), sheetXML)
        XCTAssertTrue(sheetXML.contains("type=\"whole\""), sheetXML)
        XCTAssertTrue(sheetXML.contains("sqref=\"A1:A2\""), sheetXML)
        let wbXML = try RoundTrip.partString(saved, "xl/workbook.xml")
        XCTAssertTrue(wbXML.contains("<workbookProtection"), wbXML)
    }

    func testSheetConditionalFormattingBridgeRoundTrip() throws {
        let h = try openFixture("xlsx/rich-excel.xlsx")
        try call("sheet.addConditionalFormatting", ["handle": h, "sheet": "Dữ liệu", "range": "A1:A2",
                                                    "rule": ["type": "cellIs", "operator": "greaterThan", "formula": ["100"], "priority": 1]])
        try call("sheet.addConditionalFormatting", ["handle": h, "sheet": "Dữ liệu", "range": "B1:B2",
                                                    "rule": ["type": "colorScale", "formula": [], "priority": 2,
                                                             "visual": ["kind": "colorScale",
                                                                          "thresholds": [["type": "min"], ["type": "max"]],
                                                                          "colors": ["FF0000", "00FF00"]]]])
        var b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        var sheetXML = try RoundTrip.partString(Data(base64Encoded: b64)!, "xl/worksheets/sheet1.xml")
        XCTAssertTrue(sheetXML.contains("sqref=\"A1:A2\""), sheetXML)
        XCTAssertTrue(sheetXML.contains("<cfRule type=\"cellIs\" priority=\"1\" operator=\"greaterThan\""), sheetXML)
        XCTAssertTrue(sheetXML.contains("<formula>100</formula>"), sheetXML)
        XCTAssertTrue(sheetXML.contains("<colorScale>"), sheetXML)

        // Xóa theo vùng → chỉ còn colorScale; xóa hết → không còn conditionalFormatting.
        let h2 = try call("open", ["base64": b64])["handle"] as! String
        try call("sheet.clearConditionalFormatting", ["handle": h2, "sheet": "Dữ liệu", "range": "A1:A2"])
        b64 = try call("exportBytes", ["handle": h2])["base64"] as! String
        sheetXML = try RoundTrip.partString(Data(base64Encoded: b64)!, "xl/worksheets/sheet1.xml")
        XCTAssertFalse(sheetXML.contains("sqref=\"A1:A2\""), sheetXML)
        XCTAssertTrue(sheetXML.contains("sqref=\"B1:B2\""), sheetXML)
        let h3 = try call("open", ["base64": b64])["handle"] as! String
        try call("sheet.clearConditionalFormatting", ["handle": h3, "sheet": "Dữ liệu"])
        b64 = try call("exportBytes", ["handle": h3])["base64"] as! String
        sheetXML = try RoundTrip.partString(Data(base64Encoded: b64)!, "xl/worksheets/sheet1.xml")
        XCTAssertFalse(sheetXML.contains("<conditionalFormatting"), sheetXML)
    }

    func testSlideSetTableCellBridgeRoundTrip() throws {
        // rich-deck slide 2 (index 1) có bảng 2x2, ô (1,1) ban đầu là "14,1 tỷ".
        let h = try openFixture("pptx/rich-deck.pptx")
        try call("slide.setTableCell", ["handle": h, "index": 1, "row": 1, "column": 1, "text": "15,0 tỷ"])
        let read = try call("slide.read", ["handle": h, "index": 1])["shapes"] as! [[String: Any]]
        let table = read.first { $0["table"] != nil }!["table"] as! [[String]]
        XCTAssertTrue(table.flatMap { $0 }.contains("15,0 tỷ"))
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        let h2 = try call("open", ["base64": b64])["handle"] as! String
        let re = try call("slide.read", ["handle": h2, "index": 1])["shapes"] as! [[String: Any]]
        let reTable = re.first { $0["table"] != nil }!["table"] as! [[String]]
        XCTAssertTrue(reTable.flatMap { $0 }.contains("15,0 tỷ"))
        XCTAssertFalse(reTable.flatMap { $0 }.contains("14,1 tỷ"))
    }

    func testDocInsertImageBridgeRoundTrip() throws {
        // PNG 1x1 trong suốt.
        let pngB64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
        let h = try openFixture("docx/rich-word.docx")
        let before = try call("doc.read", ["handle": h])["total"] as! Int
        let result = try call("doc.insertImage", ["handle": h, "base64": pngB64, "description": "Anh test"])
        XCTAssertEqual(result["paragraphs"] as? Int, before + 1)
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        let docXML = try RoundTrip.partString(Data(base64Encoded: b64)!, "word/document.xml")
        XCTAssertTrue(docXML.contains("<w:drawing>"), docXML)
        let h2 = try call("open", ["base64": b64])["handle"] as! String
        XCTAssertEqual(try call("doc.read", ["handle": h2])["total"] as? Int, before + 1)
    }

    func testDocTextboxParagraphsThroughBridge() throws {
        let h = try openFixture("docx/rich-word.docx")
        let r = try call("doc.textboxParagraphs", ["handle": h])
        XCTAssertEqual(r["total"] as? Int, 2, "1 VML + 1 DrawingML")
        let ps = r["paragraphs"] as! [[String: Any]]
        XCTAssertEqual(ps.map { $0["text"] as? String }, ["Nội dung hộp văn bản", "Nội dung hộp văn bản"])
        // doc.replace đã phủ textbox từ trước: thay qua cầu nối phải đổi cả 2 bản.
        let n = try call("doc.replace", ["handle": h, "find": "Nội dung hộp văn bản", "replace": "Nội dung hộp văn bản (CẦU NỐI)"])["count"] as! Int
        XCTAssertEqual(n, 2)
        let re = try call("doc.textboxParagraphs", ["handle": h])["paragraphs"] as! [[String: Any]]
        XCTAssertEqual(re.map { $0["text"] as? String }, ["Nội dung hộp văn bản (CẦU NỐI)", "Nội dung hộp văn bản (CẦU NỐI)"])
    }
}
