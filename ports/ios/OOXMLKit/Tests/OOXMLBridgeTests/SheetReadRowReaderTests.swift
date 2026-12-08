import XCTest
@testable import OOXMLBridge
import OOXMLKit
import OOXMLPackage
import OOXMLTestSupport

/// M7 lát 301 (#11 mục 3): `sheet.read` toàn trang qua `SheetRowReader` thay vì
/// đường DOM `Worksheet.cells` — không dựng cây XML cả sheet, chỉ trả ô nội dung
/// tới cột nội dung cuối + định dạng vùng rỗng ngoài đó theo dải (`styleRuns`,
/// cùng ngữ nghĩa cắt cột như `sheet.readRows`); `used` vẫn là hộp bao mức sheet
/// của MỌI ô đã lưu (kể cả ô chỉ-có-định-dạng), nay tính bằng `usedBounds()`.
final class SheetReadRowReaderTests: XCTestCase {
    private let bridge = OOXMLBridge()

    @discardableResult
    func call(_ op: String, _ args: [String: Any] = [:], file: StaticString = #filePath, line: UInt = #line) throws -> [String: Any] {
        let req = try JSONSerialization.data(withJSONObject: ["id": 1, "op": op, "args": args])
        let resp = try JSONSerialization.jsonObject(with: bridge.handle(req)) as! [String: Any]
        if resp["ok"] as? Bool != true {
            XCTFail("op \(op) lỗi: \(resp["error"] ?? [:])", file: file, line: line)
            throw BridgeError("test", "\(resp["error"] ?? [:])")
        }
        return resp["result"] as? [String: Any] ?? [:]
    }

    /// Cùng danh sách fixture với `SheetRowReaderTests.fixtures` (target test khác
    /// nên không dùng chung được).
    static let fixtures = [
        "xlsx/implicit-refs.xlsx", "xlsx/office-quirks.xlsx", "xlsx/prefixed-x.xlsx", "xlsx/rich-excel.xlsx",
        "xlsx/strict.xlsx", "real/sample-sheet-charts.xlsx", "real/sample-sheet-formulas.xlsx",
        "real/sample-sheet-hidden-autofilter.xlsx", "real/sample-sheet-pivot.xlsx",
        "real/sample-sheet-validation.xlsx", "real/sample-sheet.xlsx", "real/ton-kho-3t.xlsx",
    ]

    private func colLetters(_ col: Int) -> String {
        var n = col
        var s = ""
        while n > 0 {
            n -= 1
            s = String(UnicodeScalar(65 + n % 26)!) + s
            n /= 26
        }
        return s
    }

    private func cellsJSON(_ r: [String: Any]) throws -> String {
        let cells = (r["cells"] as! [[String: Any]]).sorted { ($0["ref"] as! String) < ($1["ref"] as! String) }
        return String(decoding: try JSONSerialization.data(withJSONObject: cells, options: [.sortedKeys]), as: UTF8.self)
    }

    /// 99.996 ô chỉ-có-định-dạng (500 hàng x 200 cột, s=1) + 10 ô nội dung
    /// (như WorksheetContentCellsTests của lát 300).
    private func workbookData() throws -> Data {
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        var xml = "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\"><sheetData>"
        xml += "<row r=\"1\"><c r=\"A1\"><v>1</v></c><c r=\"B1\"><f>SUM(A2:A6)</f><v>15</v></c>"
        xml += "<c r=\"C1\" t=\"str\"><v></v></c>"
        xml += "<c r=\"D1\" t=\"inlineStr\"><is><t>hi</t></is></c>"
        xml += "<c r=\"E1\"><f>B2</f><v>0</v></c></row>"
        for r in 2...6 { xml += "<row r=\"\(r)\"><c r=\"A\(r)\"><v>\(r - 1)</v></c></row>" }
        for r in 1...500 {
            xml += "<row r=\"\(r)\">"
            for c in 2...201 {
                if r == 1 && (2...5).contains(c) { continue }
                xml += "<c r=\"\(colLetters(c))\(r)\" s=\"1\"/>"
            }
            xml += "</row>"
        }
        xml += "</sheetData></worksheet>"
        let rels = "http://schemas.openxmlformats.org/package/2006/relationships"
        let od = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let package = OPCPackage()
        package.setData(Data("<?xml version=\"1.0\"?><workbook xmlns=\"\(ns)\" xmlns:r=\"\(od)\"><sheets><sheet name=\"S\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>".utf8),
                        for: PartName("/xl/workbook.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml")
        package.setData(Data(xml.utf8), for: PartName("/xl/worksheets/sheet1.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml")
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(od)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>".utf8),
                        for: PartName("/_rels/.rels"))
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(od)/worksheet\" Target=\"worksheets/sheet1.xml\"/></Relationships>".utf8),
                        for: PartName("/xl/_rels/workbook.xml.rels"))
        return try package.save()
    }

    /// Toàn trang trên tệp 100k ô chỉ-có-định-dạng: chỉ trả ô nội dung + ô rỗng
    /// trong cột nội dung (2.006 ô), định dạng ngoài cột nội dung theo dải,
    /// `used` vẫn bao cả vùng ô chỉ-có-định-dạng như đường DOM cũ.
    func testSheetReadNoRangeReturnsContentCellsPlusStyleRuns() throws {
        let data = try workbookData()
        let h = try call("open", ["base64": data.base64EncodedString(), "lazy": true])["handle"] as! String
        let read = try call("sheet.read", ["handle": h, "sheet": "S"])
        let cells = read["cells"] as! [[String: Any]]
        let byRef = Dictionary(uniqueKeysWithValues: cells.map { ($0["ref"] as! String, $0) })

        // 10 ô nội dung + ô rỗng trong 5 cột nội dung: hàng 1: 5, hàng 2–6: 5/hàng,
        // hàng 7–500: 4/hàng (B..E) = 5 + 25 + 1976 = 2.006 ô.
        XCTAssertEqual(cells.count, 2_006)
        for ref in ["A1", "B1", "C1", "D1", "E1", "A2", "A3", "A4", "A5", "A6"] {
            XCTAssertNotNil(byRef[ref], "thiếu ô nội dung \(ref)")
        }
        XCTAssertEqual((byRef["A1"]?["value"] as? [String: Any])?["v"] as? Double, 1)
        XCTAssertEqual(byRef["B1"]?["formula"] as? String, "SUM(A2:A6)")
        XCTAssertEqual((byRef["C1"]?["value"] as? [String: Any])?["v"] as? String, "")
        XCTAssertEqual((byRef["D1"]?["value"] as? [String: Any])?["v"] as? String, "hi")
        // Ô rỗng trong cột nội dung vẫn trả từng ô, giữ đúng style.
        XCTAssertEqual(byRef["B2"]?["style"] as? Int, 1)
        XCTAssertEqual((byRef["B2"]?["value"] as? [String: Any])?["t"] as? String, "empty")
        XCTAssertFalse(byRef.keys.contains("F1"), "ô ngoài cột nội dung không trả từng ô")
        XCTAssertFalse(byRef.keys.contains("GS500"))

        // `used` mức sheet, bao cả ô chỉ-có-định-dạng — trùng đường DOM cũ.
        XCTAssertEqual(read["used"] as? String, "A1:GS500")
        let domUsed = try Workbook(data: data).worksheet(at: 0).usedRange?.description
        XCTAssertEqual(read["used"] as? String, domUsed)

        // Cắt cột tại cột nội dung cuối (5); dải định dạng tới 5 + 64 = 69.
        XCTAssertEqual(read["clippedAtColumn"] as? Int, 5)
        XCTAssertEqual(read["styleRunsThroughColumn"] as? Int, 69)
        let runs = read["styleRuns"] as! [[String: Any]]
        var covered = 0
        for run in runs {
            XCTAssertEqual(run["style"] as? Int, 1)
            covered += (run["c2"] as! Int) - (run["c1"] as! Int) + 1
            XCTAssertGreaterThanOrEqual(run["c1"] as! Int, 6)
            XCTAssertLessThanOrEqual(run["c2"] as! Int, 69)
        }
        // 500 hàng x 64 cột (6...69) = 32.000 ô rỗng gộp thành dải.
        XCTAssertEqual(covered, 32_000)
        // Đọc theo range vẫn dùng `used` mức sheet.
        let ranged = try call("sheet.read", ["handle": h, "sheet": "S", "range": "A1:E6"])
        XCTAssertEqual(ranged["used"] as? String, "A1:GS500")
        XCTAssertEqual((ranged["cells"] as! [[String: Any]]).count, 30)
        try call("close", ["handle": h])
    }

    /// Trên mọi fixture + mọi worksheet: `used` của `sheet.read` toàn trang trùng
    /// đúng `Worksheet.usedRange` (đường DOM); các ô trả về + dải định dạng bung ra
    /// trùng khít `sheet.readRows` đọc đủ bề rộng theo `used`.
    func testSheetReadMatchesDOMUsedAndReadRowsOnEveryFixture() throws {
        for path in Self.fixtures {
            let data = try Fixtures.data(path)
            let eager = try Workbook(data: data)
            let h = try call("open", ["base64": data.base64EncodedString(), "lazy": true])["handle"] as! String
            for (index, info) in eager.sheets.enumerated() where info.kind == .worksheet {
                let domUsed = try eager.worksheet(at: index).usedRange?.description ?? ""
                let read = try call("sheet.read", ["handle": h, "sheetIndex": index])
                XCTAssertEqual(read["used"] as? String, domUsed, "\(path) sheet \(info.name): used")
                guard !domUsed.isEmpty else {
                    XCTAssertEqual((read["cells"] as! [[String: Any]]).count, 0, "\(path) sheet \(info.name)")
                    continue
                }
                let rows = try call("sheet.readRows", ["handle": h, "sheetIndex": index, "range": domUsed])
                let all = rows["cells"] as! [[String: Any]]
                let readCells = read["cells"] as! [[String: Any]]
                if let clipped = read["clippedAtColumn"] as? Int {
                    let through = read["styleRunsThroughColumn"] as? Int ?? clipped
                    // Ô trong cột nội dung: trả từng ô, giống hệt đường đọc đủ bề rộng.
                    let inClip = all.filter { ref in
                        let r = CellReference(ref["ref"] as! String)!; return r.column <= clipped
                    }
                    XCTAssertEqual(try cellsJSON(["cells": readCells]),
                                   try cellsJSON(["cells": inClip]),
                                   "\(path) sheet \(info.name): ô trong cột nội dung")
                    // Ô rỗng ngoài cột nội dung tới `through`: bung dải phải trùng
                    // từng ô, từng chỉ số định dạng.
                    let runs = (read["styleRuns"] as? [[String: Any]]) ?? []
                    var covered: [String: Int] = [:]
                    for run in runs {
                        for c in (run["c1"] as! Int)...(run["c2"] as! Int) {
                            covered["\(colLetters(c))\(run["r"] as! Int)"] = run["style"] as? Int
                        }
                    }
                    let dropped = all.filter { d in
                        let r = CellReference(d["ref"] as! String)!
                        let empty = (d["value"] as? [String: Any])?["t"] as? String == "empty" && d["formula"] == nil
                        return empty && r.column > clipped && r.column <= through
                    }
                    XCTAssertEqual(covered.count, dropped.count, "\(path) sheet \(info.name): số ô dải phủ")
                    for d in dropped {
                        XCTAssertEqual(covered[d["ref"] as! String], d["style"] as? Int,
                                       "\(path) sheet \(info.name): dải sai style tại \(d["ref"] as! String)")
                    }
                    // Ô CÓ nội dung ngoài cột nội dung thì không được rơi mất.
                    let contentBeyond = all.filter { d in
                        let r = CellReference(d["ref"] as! String)!
                        let empty = (d["value"] as? [String: Any])?["t"] as? String == "empty" && d["formula"] == nil
                        return !empty && r.column > clipped
                    }
                    XCTAssertTrue(contentBeyond.isEmpty, "\(path) sheet \(info.name): mất ô nội dung ngoài cột cắt: \(contentBeyond.map { $0["ref"] as! String })")
                } else {
                    // Đường dự phòng (ô thiếu `r`, hàng cấu trúc lạ): đọc đủ bề rộng.
                    XCTAssertEqual(try cellsJSON(read), try cellsJSON(rows),
                                   "\(path) sheet \(info.name): fallback phải trả đủ như readRows")
                }
            }
            try call("close", ["handle": h])
        }
    }

    /// `sheet.read` theo `range` trả đúng như `sheet.readRows` cùng vùng, trên mọi fixture.
    func testSheetReadRangeEqualsReadRowsOnEveryFixture() throws {
        for path in Self.fixtures {
            let data = try Fixtures.data(path)
            let eager = try Workbook(data: data)
            let h = try call("open", ["base64": data.base64EncodedString(), "lazy": true])["handle"] as! String
            for (index, info) in eager.sheets.enumerated() where info.kind == .worksheet {
                let used = try eager.worksheet(at: index).usedRange?.description ?? ""
                guard !used.isEmpty else { continue }
                let read = try call("sheet.read", ["handle": h, "sheetIndex": index, "range": used])
                let rows = try call("sheet.readRows", ["handle": h, "sheetIndex": index, "range": used])
                XCTAssertEqual(try cellsJSON(read), try cellsJSON(rows), "\(path) sheet \(info.name)")
            }
            try call("close", ["handle": h])
        }
    }

    /// `sheet.read` không nạp DOM sheet: sau khi đọc toàn trang, `sheet.setValues`
    /// vẫn đi đường vá (`path: "patch"`) — trước lát này đường DOM làm vá bị từ chối.
    /// Sửa xong đọc lại phải thấy giá trị mới, và `used` mở rộng theo ô mới.
    func testSheetReadDoesNotLoadSheetDOM() throws {
        let b64 = try Fixtures.data("xlsx/rich-excel.xlsx").base64EncodedString()
        let h = try call("open", ["base64": b64, "lazy": true])["handle"] as! String
        let before = try call("sheet.read", ["handle": h, "sheet": "Dữ liệu"])
        let usedBefore = before["used"] as! String
        XCTAssertFalse(usedBefore.isEmpty)
        let r = try call("sheet.setValues", ["handle": h, "sheet": "Dữ liệu", "cells": [
            ["ref": "C3", "value": ["t": "n", "v": 777]],
            ["ref": "Z100", "value": ["t": "s", "v": "xa"]],
        ]])
        XCTAssertEqual(r["path"] as? String, "patch", "sheet.read không được nạp DOM sheet")
        let after = try call("sheet.read", ["handle": h, "sheet": "Dữ liệu", "range": "C3:C3"])
        let c3 = ((after["cells"] as! [[String: Any]]).first { $0["ref"] as? String == "C3" }!)
        XCTAssertEqual((c3["value"] as? [String: Any])?["v"] as? Double, 777)
        let whole = try call("sheet.read", ["handle": h, "sheet": "Dữ liệu"])
        XCTAssertTrue((whole["used"] as! String).hasSuffix("Z100"), "used phải mở rộng tới Z100, được \(whole["used"] as! String)")
        try call("close", ["handle": h])
    }
}
