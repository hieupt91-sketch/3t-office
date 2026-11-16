import XCTest
@testable import OOXMLBridge
import OOXMLKit
import OOXMLTestSupport

/// Hai dạng tệp HỢP LỆ gặp ở tệp thật trên Windows (16/11) mà đường mở lười từng từ chối:
/// (a) `sharedStrings.xml` chỉ có `<sst .../>` tự đóng (Excel ghi khi sổ không có chuỗi);
/// (b) mọi thẻ SpreadsheetML mang tiền tố namespace (`<x:workbook>`, `<x:row>`, `<x:sst>`…,
///     kèm BOM) như OpenXML SDK sinh ra.
/// Fixture dựng tổng hợp từ fixture sẵn có, không dùng tệp của người dùng.
final class RealFileShapeTests: XCTestCase {
    let bridge = OOXMLBridge()
    let mainNS = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"

    private func call(_ op: String, _ args: [String: Any], file: StaticString = #filePath, line: UInt = #line) throws -> [String: Any] {
        let req = try JSONSerialization.data(withJSONObject: ["id": 1, "op": op, "args": args])
        let resp = try JSONSerialization.jsonObject(with: bridge.handle(req)) as! [String: Any]
        if resp["ok"] as? Bool != true {
            XCTFail("op \(op) lỗi: \(resp["error"] ?? "?")", file: file, line: line)
            throw BridgeError("test", "\(resp["error"] ?? "?")")
        }
        return resp["result"] as? [String: Any] ?? [:]
    }

    private func error(_ op: String, _ args: [String: Any]) throws -> [String: Any] {
        let req = try JSONSerialization.data(withJSONObject: ["id": 1, "op": op, "args": args])
        let resp = try JSONSerialization.jsonObject(with: bridge.handle(req)) as! [String: Any]
        XCTAssertEqual(resp["ok"] as? Bool, false)
        return resp["error"] as? [String: Any] ?? [:]
    }

    private func cellsJSON(_ r: [String: Any]) throws -> String {
        let cells = (r["cells"] as! [[String: Any]]).sorted { ($0["ref"] as! String) < ($1["ref"] as! String) }
        return String(decoding: try JSONSerialization.data(withJSONObject: cells, options: [.sortedKeys]), as: UTF8.self)
    }

    // MARK: Dựng fixture

    /// Sổ có part sharedStrings là `<sst .../>` tự đóng và không ô nào tham chiếu bảng chuỗi.
    private func selfClosingSSTWorkbook() throws -> Data {
        let wb = try Workbook(data: Fixtures.data("xlsx/implicit-refs.xlsx"), deferValidation: true, lazyModel: true)
        let ws = try wb.worksheet(at: 0)
        try ws.setValue("tạm", at: "D1")   // tạo part sharedStrings + quan hệ + content type
        try ws.setValue(5, at: "D1")       // ô không còn tham chiếu bảng chuỗi
        let pkg = try OPCPackage(data: wb.save())
        let sst = try XCTUnwrap(try pkg.relatedPart(from: pkg.mainDocumentPart(), .sharedStrings))
        let xml = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\r\n<sst xmlns=\"\(mainNS)\"/>"
        pkg.setData(Data(xml.utf8), for: sst)
        return try pkg.save()
    }

    /// Đổi một part dùng namespace mặc định sang tiền tố `x:` cho mọi thẻ không tiền tố.
    private func prefixed(_ data: Data, bom: Bool) throws -> Data {
        var s = String(decoding: data, as: UTF8.self)
        let re = try NSRegularExpression(pattern: "<(/?)([A-Za-z][A-Za-z0-9]*)(?=[\\s/>])")
        s = re.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "<$1x:$2")
        XCTAssertTrue(s.contains("xmlns=\"\(mainNS)\""), "part phải khai báo namespace mặc định")
        s = s.replacingOccurrences(of: "xmlns=\"\(mainNS)\"", with: "xmlns:x=\"\(mainNS)\"")
        return (bom ? Data([0xEF, 0xBB, 0xBF]) : Data()) + Data(s.utf8)
    }

    /// `rich-excel.xlsx` với workbook, mọi worksheet và sharedStrings viết bằng tiền tố `x:`.
    private func prefixedWorkbook() throws -> Data {
        let original = try Fixtures.data("xlsx/rich-excel.xlsx")
        let wb = try Workbook(data: original)
        let pkg = try OPCPackage(data: original)
        let main = try pkg.mainDocumentPart()
        var parts = [main] + wb.sheets.filter { $0.kind == .worksheet }.compactMap(\.part)
        let sst = try XCTUnwrap(try pkg.relatedPart(from: main, .sharedStrings))
        parts.append(sst)
        for p in parts { pkg.setData(try prefixed(try pkg.data(of: p), bom: p == sst), for: p) }
        return try pkg.save()
    }

    // MARK: (a) `<sst/>` tự đóng

    func testSelfClosingSharedStringsOpensLazyAndTakesNewStrings() throws {
        let data = try selfClosingSSTWorkbook()
        XCTAssertTrue(try RoundTrip.partString(data, "xl/sharedStrings.xml").hasSuffix("/>"), "fixture phải là thẻ tự đóng")

        let wb = try Workbook(data: data, deferValidation: true, lazyModel: true)
        XCTAssertTrue(wb.isLazyModel, "bảng rỗng tự đóng vẫn đi đường lười")
        let ws = try wb.worksheet(at: 0)
        XCTAssertEqual(try ws.value("A1"), .number(1))
        XCTAssertEqual(try ws.value("D1"), .number(5))

        // Lưu không sửa: part giữ nguyên byte.
        XCTAssertEqual(try RoundTrip.partString(try wb.save(), "xl/sharedStrings.xml"),
                       try RoundTrip.partString(data, "xl/sharedStrings.xml"))

        try ws.setValue("Chuỗi đầu tiên", at: "E1")
        try ws.setValue("a < b & c", at: "E2")
        let saved = try wb.save()
        let sst = try RoundTrip.partString(saved, "xl/sharedStrings.xml")
        XCTAssertTrue(sst.contains("<si><t>Chuỗi đầu tiên</t></si>"))
        XCTAssertTrue(sst.hasSuffix("</sst>"), "thẻ tự đóng phải thành cặp mở/đóng")
        XCTAssertFalse(sst.contains("/ "), "không được chèn thuộc tính sau dấu `/` của thẻ tự đóng")
        XCTAssertTrue(sst.contains("uniqueCount=\"2\""))
        let re = try Workbook(data: saved)   // eager: parse XML đầy đủ, part hỏng sẽ ném lỗi
        let ws2 = try re.worksheet(at: 0)
        XCTAssertEqual(try ws2.value("E1"), .string("Chuỗi đầu tiên"))
        XCTAssertEqual(try ws2.value("E2"), .string("a < b & c"))
        XCTAssertEqual(try ws2.value("A1"), .number(1))

        // Qua giao thức: mở lười + đọc cửa sổ hàng.
        let h = try call("open", ["base64": data.base64EncodedString(), "lazy": true])["handle"] as! String
        let rows = try call("sheet.readRows", ["handle": h, "sheetIndex": 0, "from": 1, "count": 5])
        XCTAssertFalse((rows["cells"] as? [[String: Any]] ?? []).isEmpty)
    }

    // MARK: (b) thẻ có tiền tố namespace

    func testPrefixedSpreadsheetOpensLazyAndMatchesOriginal() throws {
        let original = try Fixtures.data("xlsx/rich-excel.xlsx")
        let data = try prefixedWorkbook()
        XCTAssertTrue(try RoundTrip.partString(data, "xl/worksheets/sheet1.xml").contains("<x:row"), "fixture phải có tiền tố")
        XCTAssertTrue(try RoundTrip.partString(data, "xl/sharedStrings.xml").contains("<x:sst"))

        // Mức thư viện: không ném lỗi, giá trị khớp tệp gốc.
        let wb = try Workbook(data: data, deferValidation: true, lazyModel: true)
        let ws = try wb.worksheet(named: "Dữ liệu")
        let ref = try Workbook(data: original).worksheet(named: "Dữ liệu")
        for cell in ["A1", "B2", "C2", "A8", "D7", "G2"] {
            XCTAssertEqual(try ws.value(cell), try ref.value(cell), "ô \(cell)")
        }
        XCTAssertEqual(try ws.value("A1"), .string("Mã"))

        // Sửa + lưu + mở lại bằng đường eager.
        try ws.setValue("Chuỗi mới sau tiền tố", at: "B3")
        let re = try Workbook(data: try wb.save()).worksheet(named: "Dữ liệu")
        XCTAssertEqual(try re.value("B3"), .string("Chuỗi mới sau tiền tố"))
        XCTAssertEqual(try re.value("A1"), .string("Mã"), "chuỗi gốc còn nguyên")
        XCTAssertEqual(try re.value("A8"), try ref.value("A8"), "rich text còn")

        // Mức giao thức: mở lười rồi sheet.readRows phải khớp sheet.read của tệp gốc không tiền tố.
        let h = try call("open", ["base64": data.base64EncodedString(), "lazy": true])["handle"] as! String
        let o = try call("open", ["base64": original.base64EncodedString()])["handle"] as! String
        let window = try call("sheet.readRows", ["handle": h, "sheet": "Dữ liệu", "range": "A1:G8"])
        let full = try call("sheet.read", ["handle": o, "sheet": "Dữ liệu", "range": "A1:G8"])
        XCTAssertEqual(try cellsJSON(window), try cellsJSON(full))
        XCTAssertFalse((window["cells"] as! [[String: Any]]).isEmpty)
        let lastRow = try call("sheet.readRows", ["handle": o, "sheet": "Dữ liệu"])["lastRow"] as? Int
        XCTAssertEqual(try call("sheet.readRows", ["handle": h, "sheet": "Dữ liệu"])["lastRow"] as? Int, lastRow)

        // Ghi qua giao thức (đường vá hoặc DOM đều được, miễn đúng) rồi đọc lại.
        _ = try call("sheet.setValue", ["handle": h, "sheet": "Dữ liệu", "ref": "C3", "value": ["t": "n", "v": 12345]])
        let after = try call("sheet.readRows", ["handle": h, "sheet": "Dữ liệu", "range": "C3:C3"])
        let c3 = try XCTUnwrap((after["cells"] as! [[String: Any]]).first { $0["ref"] as? String == "C3" })
        XCTAssertEqual((c3["value"] as? [String: Any])?["v"] as? Double, 12345)
    }

    // MARK: Lỗi mở phải nói đúng nguyên nhân

    func testOpenReportsRealCauseForBrokenSpreadsheet() throws {
        // Gói XLSX hợp lệ nhưng sharedStrings hỏng: trước đây báo "không nhận diện được tệp".
        let pkg = try OPCPackage(data: Fixtures.data("xlsx/rich-excel.xlsx"), deferValidation: true)
        let sst = try XCTUnwrap(try pkg.relatedPart(from: pkg.mainDocumentPart(), .sharedStrings))
        pkg.setData(Data("<sst xmlns=\"\(mainNS)\"><si><t>dở".utf8), for: sst)
        guard let broken = try? pkg.save() else { return }   // bản lưu có kiểm tra thì bỏ qua ca này
        for lazy in [true, false] {
            let err = try error("open", ["base64": broken.base64EncodedString(), "lazy": lazy])
            XCTAssertEqual(err["code"] as? String, "open")
            let message = err["message"] as? String ?? ""
            XCTAssertTrue(message.contains("bảng tính"), "phải nêu loại tệp và lỗi gốc, nhận: \(message)")
            XCTAssertFalse(message.contains("không nhận diện"), "tệp đúng là XLSX, không được báo sai loại")
        }
    }

    func testOpenStillRejectsNonOfficeData() throws {
        let err = try error("open", ["base64": Data("đây không phải ZIP".utf8).base64EncodedString()])
        XCTAssertEqual(err["code"] as? String, "open")
        XCTAssertFalse((err["message"] as? String ?? "").isEmpty)
    }
}
