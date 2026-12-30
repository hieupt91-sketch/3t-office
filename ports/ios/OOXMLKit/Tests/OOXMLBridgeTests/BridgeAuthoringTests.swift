import XCTest
@testable import OOXMLBridge
import OOXMLKit
import OOXMLTestSupport

/// GĐ E — lệnh bridge cho API soạn thảo mới (GĐ A–D): mỗi lệnh đi qua JSON thật
/// như WebView gọi. Mỗi test mở–gọi lệnh–lưu–đóng–mở lại qua bridge.
final class BridgeAuthoringTests: XCTestCase {
    let bridge = OOXMLBridge()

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
        return try call("open", ["base64": b64])["handle"] as! String
    }

    func tmpPath(_ name: String) -> String {
        FileManager.default.temporaryDirectory.appendingPathComponent(name).path
    }

    func exportData(_ h: String) throws -> Data {
        let b64 = try call("exportBytes", ["handle": h])["base64"] as! String
        return Data(base64Encoded: b64)!
    }

    // MARK: - GĐ A: tạo mới từ trống

    func testWorkbookNewXlsxSetValueSaveReopen() throws {
        let info = try call("workbook.new", ["kind": "xlsx"])
        let h = info["handle"] as! String
        XCTAssertEqual(info["kind"] as? String, "xlsx")
        XCTAssertEqual((info["sheets"] as! [[String: Any]]).count, 1)
        XCTAssertEqual((info["sheets"] as! [[String: Any]])[0]["name"] as? String, "Sheet1")

        // Đọc qua SheetRowReader trên tài liệu mới trong bộ nhớ cũng phải chạy.
        let empty = try call("sheet.read", ["handle": h, "range": "A1:B2"])
        XCTAssertEqual((empty["cells"] as! [[String: Any]]).count, 0)

        try call("sheet.setValue", ["handle": h, "ref": "A1", "value": ["t": "s", "v": "Xin chào"]])
        try call("sheet.setValue", ["handle": h, "ref": "B2", "value": ["t": "n", "v": 42]])
        let read = try call("sheet.read", ["handle": h, "range": "A1:B2"])
        let cells = read["cells"] as! [[String: Any]]
        XCTAssertEqual((cells.first { $0["ref"] as? String == "A1" }!["value"] as! [String: Any])["v"] as? String, "Xin chào")
        XCTAssertEqual((cells.first { $0["ref"] as? String == "B2" }!["value"] as! [String: Any])["v"] as? Double, 42)

        let saved = try exportData(h)
        Fixtures.publishArtifact(saved, name: "gđe-blank.xlsx")
        try call("save", ["handle": h, "path": tmpPath("gde-blank.xlsx")])
        let h2 = try call("open", ["path": tmpPath("gde-blank.xlsx")])["handle"] as! String
        let re = try call("sheet.read", ["handle": h2, "range": "A1:B2"])
        let reCells = re["cells"] as! [[String: Any]]
        XCTAssertEqual((reCells.first { $0["ref"] as? String == "A1" }!["value"] as! [String: Any])["v"] as? String, "Xin chào")
        XCTAssertEqual((reCells.first { $0["ref"] as? String == "B2" }!["value"] as! [String: Any])["v"] as? Double, 42)
    }

    func testWorkbookNewDocxAddTableSaveReopen() throws {
        let info = try call("workbook.new", ["kind": "docx"])
        let h = info["handle"] as! String
        XCTAssertEqual(info["kind"] as? String, "docx")
        XCTAssertEqual(info["paragraphs"] as? Int, 1)
        XCTAssertEqual(info["tables"] as? Int, 0)

        try call("doc.appendParagraph", ["handle": h, "text": "Xin chào thế giới"])
        let added = try call("doc.addTable", ["handle": h, "data": [["Chỉ tiêu", "Giá trị"], ["A", "1"]]])
        XCTAssertEqual(added["table"] as? Int, 0)
        XCTAssertEqual(added["rows"] as? Int, 2)
        XCTAssertEqual(added["columns"] as? Int, 2)
        let read = try call("doc.read", ["handle": h])
        XCTAssertEqual((read["tables"] as! [[[String]]]).count, 1)
        XCTAssertEqual((read["tables"] as! [[[String]]])[0][0], ["Chỉ tiêu", "Giá trị"])

        let saved = try exportData(h)
        Fixtures.publishArtifact(saved, name: "gđe-blank.docx")
        let h2 = try call("open", ["base64": saved.base64EncodedString()])["handle"] as! String
        let re = try call("doc.read", ["handle": h2])
        XCTAssertEqual((re["tables"] as! [[[String]]])[0][1], ["A", "1"])
    }

    func testWorkbookNewPptxAddSlideSaveReopen() throws {
        let info = try call("workbook.new", ["kind": "pptx"])
        let h = info["handle"] as! String
        XCTAssertEqual(info["kind"] as? String, "pptx")
        XCTAssertEqual(info["slides"] as? Int, 1)

        let layouts = try call("slide.layouts", ["handle": h])
        XCTAssertEqual((layouts["layouts"] as! [[String: Any]]).count, 1)
        XCTAssertEqual((layouts["layouts"] as! [[String: Any]])[0]["name"] as? String, "Blank")

        let added = try call("slide.add", ["handle": h, "layoutIndex": 0])
        XCTAssertEqual(added["index"] as? Int, 1)
        XCTAssertEqual(added["slides"] as? Int, 2)

        let saved = try exportData(h)
        Fixtures.publishArtifact(saved, name: "gđe-blank.pptx")
        let h2 = try call("open", ["base64": saved.base64EncodedString()])["handle"] as! String
        XCTAssertEqual(try call("info", ["handle": h2])["slides"] as? Int, 2)
    }

    func testWorkbookNewInvalidKindErrors() throws {
        let err = try callExpectingError("workbook.new", ["kind": "pdf"])
        XCTAssertEqual(err["code"] as? String, "args")
    }

    // MARK: - GĐ B: DOCX qua bridge

    func testDocAddTableAndList() throws {
        let h = try openFixture("docx/rich-word.docx")
        let total0 = (try call("doc.read", ["handle": h])["total"] as? Int)!
        // Fixture đã có sẵn 1 bảng (rich-word.docx) — đếm từ đầu.
        let tables0 = (try call("doc.read", ["handle": h])["tables"] as! [[[String]]]).count

        let added = try call("doc.addTable", ["handle": h, "rows": 2, "columns": 3])
        XCTAssertEqual(added["table"] as? Int, tables0)
        XCTAssertEqual(added["rows"] as? Int, 2)
        XCTAssertEqual(added["columns"] as? Int, 3)

        // addTable chèn thêm 2×3 đoạn ô vào doc.paragraphs — đo lại total sau khi thêm bảng.
        let totalAfterTable = (try call("doc.read", ["handle": h])["total"] as? Int)!
        let list = try call("doc.appendList", ["handle": h, "items": ["Một", "Hai", "Ba"], "format": "bullet"])
        XCTAssertEqual(list["count"] as? Int, 3)
        XCTAssertEqual(list["firstIndex"] as? Int, totalAfterTable)
        XCTAssertEqual(totalAfterTable, total0 + 6)

        let read = try call("doc.read", ["handle": h])
        XCTAssertEqual((read["tables"] as! [[[String]]]).count, tables0 + 1)
        let texts = (read["paragraphs"] as! [[String: Any]]).map { $0["text"] as! String }
        XCTAssertTrue(texts.contains("Một") && texts.contains("Hai") && texts.contains("Ba"))

        let saved = try exportData(h)
        Fixtures.publishArtifact(saved, name: "gđe-docx-table-list.docx")
        let h2 = try call("open", ["base64": saved.base64EncodedString()])["handle"] as! String
        let re = try call("doc.read", ["handle": h2])
        XCTAssertEqual((re["tables"] as! [[[String]]]).count, tables0 + 1)
        let reTexts = (re["paragraphs"] as! [[String: Any]]).map { $0["text"] as! String }
        XCTAssertTrue(reTexts.contains("Một") && reTexts.contains("Ba"))
    }

    func testDocInsertTableAfterParagraph() throws {
        let h = try openFixture("docx/rich-word.docx")
        let tables0 = (try call("doc.read", ["handle": h])["tables"] as! [[[String]]]).count
        let added = try call("doc.insertTable", ["handle": h, "rows": 1, "columns": 2, "afterIndex": 0])
        XCTAssertEqual(added["table"] as? Int, tables0)
        XCTAssertEqual(added["rows"] as? Int, 1)
        XCTAssertEqual(added["columns"] as? Int, 2)
        let saved = try exportData(h)
        let h2 = try call("open", ["base64": saved.base64EncodedString()])["handle"] as! String
        XCTAssertEqual((try call("doc.read", ["handle": h2])["tables"] as! [[[String]]]).count, tables0 + 1)
    }

    func testDocAddSectionAndComment() throws {
        let h = try openFixture("docx/rich-word.docx")
        let before = (try call("doc.sections", ["handle": h])["sections"] as! [[String: Any]]).count
        // Fixture đã có sẵn 1 bình luận (id 0, "Nguyễn Văn A") — đếm từ đầu.
        let comments0 = (try call("doc.comments", ["handle": h])["comments"] as! [[String: Any]]).count

        let sec = try call("doc.addSection", ["handle": h,
            "pageSize": ["width": 11906, "height": 16838, "orientation": "portrait"],
            "margins": ["top": 1440, "right": 1440, "bottom": 1440, "left": 1440, "header": 720, "footer": 720, "gutter": 0],
            "breakType": "continuous"])
        XCTAssertEqual(sec["sections"] as? Int, before + 1)
        XCTAssertEqual(sec["index"] as? Int, before)

        let comment = try call("doc.addComment", ["handle": h, "index": 0, "text": "Cần góp ý chỗ này", "author": "Muse"])
        XCTAssertEqual(comment["id"] as? Int, comments0)
        let comments = try call("doc.comments", ["handle": h])["comments"] as! [[String: Any]]
        XCTAssertEqual(comments.count, comments0 + 1)
        XCTAssertEqual(comments[comments0]["author"] as? String, "Muse")
        XCTAssertEqual(comments[comments0]["text"] as? String, "Cần góp ý chỗ này")

        let saved = try exportData(h)
        Fixtures.publishArtifact(saved, name: "gđe-docx-section-comment.docx")
        let h2 = try call("open", ["base64": saved.base64EncodedString()])["handle"] as! String
        let reComments = try call("doc.comments", ["handle": h2])["comments"] as! [[String: Any]]
        XCTAssertEqual(reComments.count, comments0 + 1)
        XCTAssertEqual(reComments[comments0]["text"] as? String, "Cần góp ý chỗ này")
        XCTAssertEqual((try call("doc.sections", ["handle": h2])["sections"] as! [[String: Any]]).count, before + 1)
    }

    func testDocTrackedChangesViaBridge() throws {
        let h = try openFixture("docx/rich-word.docx")
        let total0 = (try call("doc.read", ["handle": h])["total"] as? Int)!

        // Thay chữ có theo dõi → chấp nhận xong mới thấy chữ mới.
        try call("doc.appendParagraph", ["handle": h, "text": "Xin chào thế giới"])
        let replaced = try call("doc.replaceTextWithRevision", ["handle": h, "index": total0,
            "find": "thế giới", "replace": "bạn đọc", "revision": ["author": "Muse"]])
        XCTAssertEqual(replaced["count"] as? Int, 1)
        let accepted = try call("doc.acceptAllRevisions", ["handle": h])
        XCTAssertGreaterThanOrEqual(accepted["count"] as! Int, 1)
        let read = try call("doc.read", ["handle": h])
        let texts = (read["paragraphs"] as! [[String: Any]]).map { $0["text"] as! String }
        XCTAssertTrue(texts.contains("Xin chào bạn đọc"))

        // Đổi định dạng run có theo dõi → chấp nhận xong mới thấy đậm.
        let idx = (try call("doc.read", ["handle": h])["total"] as? Int)! - 1
        try call("doc.appendParagraph", ["handle": h, "text": "Đậm lên nào"])
        let boldIdx = (try call("doc.read", ["handle": h])["total"] as? Int)! - 1
        XCTAssertEqual(boldIdx, idx + 1)
        try call("doc.setRunFormat", ["handle": h, "index": boldIdx, "run": 0,
            "bold": true, "revision": ["author": "Muse"]])
        XCTAssertGreaterThanOrEqual(try call("doc.acceptAllRevisions", ["handle": h])["count"] as! Int, 1)
        let boldRead = try call("doc.read", ["handle": h])
        let boldRuns = ((boldRead["paragraphs"] as! [[String: Any]])[boldIdx]["runs"] as! [[String: Any]])
        XCTAssertEqual(boldRuns[0]["bold"] as? Bool, true)
        // Không revision → đổi thẳng.
        try call("doc.setRunFormat", ["handle": h, "index": boldIdx, "run": 0, "bold": false])
        let plainRead = try call("doc.read", ["handle": h])
        let plainRuns = ((plainRead["paragraphs"] as! [[String: Any]])[boldIdx]["runs"] as! [[String: Any]])
        XCTAssertEqual(plainRuns[0]["bold"] as? Bool, false)

        // Chèn ảnh có theo dõi → đoạn ảnh mới xuất hiện.
        let png = try Fixtures.data("real/sample-writer-image.docx")
        let img = try OPCPackage(data: png).data(of: "/word/media/image1.png")
        let before = (try call("doc.read", ["handle": h])["total"] as? Int)!
        let ins = try call("doc.insertImage", ["handle": h, "base64": img.base64EncodedString(),
            "revision": ["author": "Muse"]])
        XCTAssertEqual(ins["paragraphs"] as? Int, before + 1)
        let saved = try exportData(h)
        let h2 = try call("open", ["base64": saved.base64EncodedString()])["handle"] as! String
        XCTAssertEqual(try call("doc.read", ["handle": h2])["total"] as? Int, before + 1)
    }

    // MARK: - GĐ C: XLSX qua bridge

    func testSheetConditionalFormattingViaBridge() throws {
        let h = try openFixture("real/sample-sheet-validation.xlsx")
        let sheet = "Kiểm tra"
        let list = try call("sheet.conditionalFormattings", ["handle": h, "sheet": sheet])
        let rules = list["rules"] as! [[String: Any]]
        XCTAssertEqual(rules.count, 3)
        XCTAssertEqual((rules[0]["rule"] as! [String: Any])["type"] as? String, "cellIs")
        XCTAssertEqual((rules[0]["rule"] as! [String: Any])["operator"] as? String, "greaterThan")
        XCTAssertEqual((rules[0]["rule"] as! [String: Any])["formula"] as? [String], ["80"])
        XCTAssertEqual((rules[0]["rule"] as! [String: Any])["priority"] as? Int, 1)

        let updated = try call("sheet.updateConditionalFormatting", ["handle": h, "sheet": sheet, "index": 0,
            "range": "A2:A4", "rule": ["type": "cellIs", "operator": "lessThan", "formula": ["60"], "priority": 1]])
        XCTAssertEqual(updated["ranges"] as? [String], ["A2:A4"])
        let after = try call("sheet.conditionalFormattings", ["handle": h, "sheet": sheet])
        let afterRules = after["rules"] as! [[String: Any]]
        XCTAssertEqual((afterRules[0]["rule"] as! [String: Any])["operator"] as? String, "lessThan")
        XCTAssertEqual((afterRules[0]["rule"] as! [String: Any])["formula"] as? [String], ["60"])

        let removed = try call("sheet.removeConditionalFormatting", ["handle": h, "sheet": sheet, "index": 2])
        XCTAssertEqual(removed["count"] as? Int, 2)

        let saved = try exportData(h)
        Fixtures.publishArtifact(saved, name: "gđe-sheet-cf.xlsx")
        let h2 = try call("open", ["base64": saved.base64EncodedString()])["handle"] as! String
        let re = try call("sheet.conditionalFormattings", ["handle": h2, "sheet": sheet])
        XCTAssertEqual((re["rules"] as! [[String: Any]]).count, 2)
        XCTAssertEqual(((re["rules"] as! [[String: Any]])[0]["rule"] as! [String: Any])["operator"] as? String, "lessThan")
    }

    func testSheetUpdateCFInvalidIndexErrors() throws {
        let h = try openFixture("real/sample-sheet-validation.xlsx")
        _ = try callExpectingError("sheet.updateConditionalFormatting", ["handle": h, "sheet": "Kiểm tra", "index": 99,
            "range": "A2:A4", "rule": ["type": "cellIs", "formula": ["1"], "priority": 1]])
    }

    func testSheetDataValidationViaBridge() throws {
        let h = try openFixture("real/sample-sheet-validation.xlsx")
        let sheet = "Kiểm tra"
        let list = try call("sheet.dataValidations", ["handle": h, "sheet": sheet])
        let rules = list["rules"] as! [[String: Any]]
        XCTAssertEqual(rules.count, 2)
        XCTAssertEqual((rules[0]["rule"] as! [String: Any])["type"] as? String, "list")
        XCTAssertEqual((rules[0]["ranges"] as! [String]), ["B2:B4"])
        XCTAssertEqual((rules[1]["rule"] as! [String: Any])["type"] as? String, "whole")

        let updated = try call("sheet.updateDataValidation", ["handle": h, "sheet": sheet, "index": 1,
            "range": "C2:C4", "rule": ["type": "whole", "operator": "between", "formula1": "0", "formula2": "20", "allowBlank": true]])
        XCTAssertEqual(updated["ranges"] as? [String], ["C2:C4"])
        let after = try call("sheet.dataValidations", ["handle": h, "sheet": sheet])
        let afterRules = after["rules"] as! [[String: Any]]
        XCTAssertEqual((afterRules[1]["rule"] as! [String: Any])["formula2"] as? String, "20")
        // Thuộc tính ngoài model (error/prompt) của quy tắc list được giữ nguyên.
        XCTAssertEqual((afterRules[0]["rule"] as! [String: Any])["extra"] as? [String: String],
                       ["error": "Giá trị phải thuộc danh sách Đạt, Không đạt, Đang xử lý.",
                        "errorTitle": "Giá trị không hợp lệ", "errorStyle": "warning",
                        "prompt": "Chọn một giá trị trong danh sách.", "promptTitle": "Trạng thái",
                        "showDropDown": "false", "showErrorMessage": "true", "showInputMessage": "true"])

        let removed = try call("sheet.removeDataValidation", ["handle": h, "sheet": sheet, "index": 0])
        XCTAssertEqual(removed["count"] as? Int, 1)
        let saved = try exportData(h)
        let h2 = try call("open", ["base64": saved.base64EncodedString()])["handle"] as! String
        XCTAssertEqual(((try call("sheet.dataValidations", ["handle": h2, "sheet": sheet])["rules"] as! [[String: Any]]).count), 1)
    }

    func testSheetCommentsViaBridge() throws {
        let h = try openFixture("xlsx/rich-excel.xlsx")
        let sheet = "Dữ liệu"
        let list = try call("sheet.comments", ["handle": h, "sheet": sheet])
        let comments = list["comments"] as! [[String: Any]]
        XCTAssertEqual(comments.count, 1)
        XCTAssertEqual(comments[0]["cell"] as? String, "C4")
        XCTAssertEqual(comments[0]["author"] as? String, "Trần Thị B")
        XCTAssertEqual(comments[0]["text"] as? String, "Kiểm tra lại tồn kho mực in")

        try call("sheet.updateCommentText", ["handle": h, "sheet": sheet, "cell": "C4", "text": "Đã kiểm tra xong"])
        let after = try call("sheet.comments", ["handle": h, "sheet": sheet])
        XCTAssertEqual(((after["comments"] as! [[String: Any]])[0]["text"] as? String), "Đã kiểm tra xong")

        try call("sheet.removeComment", ["handle": h, "sheet": sheet, "cell": "C4"])
        XCTAssertEqual(((try call("sheet.comments", ["handle": h, "sheet": sheet])["comments"] as! [[String: Any]]).count), 0)

        let saved = try exportData(h)
        let h2 = try call("open", ["base64": saved.base64EncodedString()])["handle"] as! String
        XCTAssertEqual(((try call("sheet.comments", ["handle": h2, "sheet": sheet])["comments"] as! [[String: Any]]).count), 0)
    }

    func testSheetTablesViaBridge() throws {
        let h = try openFixture("xlsx/table-structured-ref.xlsx")
        let sheet = "Data"
        let list = try call("sheet.tables", ["handle": h, "sheet": sheet])
        var tables = list["tables"] as! [[String: Any]]
        XCTAssertEqual(tables.count, 1)
        XCTAssertEqual(tables[0]["name"] as? String, "Bang1")
        XCTAssertEqual(tables[0]["ref"] as? String, "A1:B5")
        XCTAssertEqual((tables[0]["columns"] as! [[String: Any]]).map { $0["name"] as! String }, ["Ten", "Gia"])
        XCTAssertEqual((tables[0]["columns"] as! [[String: Any]])[1]["totalsRowFunction"] as? String, "sum")

        try call("sheet.setTableTotalsRowFunction", ["handle": h, "sheet": sheet, "table": "Bang1", "column": "Gia", "function": "average"])
        tables = try call("sheet.tables", ["handle": h, "sheet": sheet])["tables"] as! [[String: Any]]
        XCTAssertEqual((tables[0]["columns"] as! [[String: Any]])[1]["totalsRowFunction"] as? String, "average")

        try call("sheet.renameTableColumn", ["handle": h, "sheet": sheet, "table": "Bang1", "column": "Gia", "new": "Đơn giá"])
        tables = try call("sheet.tables", ["handle": h, "sheet": sheet])["tables"] as! [[String: Any]]
        XCTAssertEqual((tables[0]["columns"] as! [[String: Any]]).map { $0["name"] as! String }, ["Ten", "Đơn giá"])

        try call("sheet.setTableStyle", ["handle": h, "sheet": sheet, "table": "Bang1", "style": "TableStyleMedium9"])
        tables = try call("sheet.tables", ["handle": h, "sheet": sheet])["tables"] as! [[String: Any]]
        XCTAssertEqual(tables[0]["styleName"] as? String, "TableStyleMedium9")

        let resized = try call("sheet.resizeTable", ["handle": h, "sheet": sheet, "table": "Bang1", "ref": "A1:C6"])
        XCTAssertEqual(resized["ref"] as? String, "A1:C6")
        tables = try call("sheet.tables", ["handle": h, "sheet": sheet])["tables"] as! [[String: Any]]
        XCTAssertEqual((tables[0]["columns"] as! [[String: Any]]).count, 3)

        let renamed = try call("sheet.renameTable", ["handle": h, "sheet": sheet, "old": "Bang1", "new": "BangMoi"])
        XCTAssertEqual(renamed["name"] as? String, "BangMoi")

        try call("sheet.setTableTotalsRowVisible", ["handle": h, "sheet": sheet, "table": "BangMoi", "visible": false])
        tables = try call("sheet.tables", ["handle": h, "sheet": sheet])["tables"] as! [[String: Any]]
        XCTAssertEqual(tables[0]["totalsRowCount"] as? Int, 0)

        let saved = try exportData(h)
        Fixtures.publishArtifact(saved, name: "gđe-sheet-tables.xlsx")
        let h2 = try call("open", ["base64": saved.base64EncodedString()])["handle"] as! String
        let re = try call("sheet.tables", ["handle": h2, "sheet": sheet])["tables"] as! [[String: Any]]
        XCTAssertEqual(re[0]["name"] as? String, "BangMoi")
        XCTAssertEqual(re[0]["ref"] as? String, "A1:C5")
        XCTAssertEqual((re[0]["columns"] as! [[String: Any]]).map { $0["name"] as! String }, ["Ten", "Đơn giá", "Column3"])
    }

    func testSheetPivotViaBridge() throws {
        let h = try openFixture("real/sample-sheet-pivot.xlsx")
        let sheet = "BangTongHop"
        let list = try call("sheet.pivotTables", ["handle": h, "sheet": sheet])
        let pivots = list["pivotTables"] as! [[String: Any]]
        XCTAssertEqual(pivots.count, 1)
        XCTAssertEqual(pivots[0]["name"] as? String, "DoanhThuTheoKhuVuc")
        XCTAssertEqual(pivots[0]["sourceSheet"] as? String, "DoanhThuNguon")
        XCTAssertEqual(pivots[0]["sourceRef"] as? String, "A1:C10")

        let renamed = try call("sheet.renamePivotTable", ["handle": h, "sheet": sheet, "old": "DoanhThuTheoKhuVuc", "new": "TongHopMoi"])
        XCTAssertEqual(renamed["name"] as? String, "TongHopMoi")
        try call("sheet.updatePivotDataSource", ["handle": h, "sheet": sheet, "pivot": "TongHopMoi", "sourceSheet": "DoanhThuNguon", "ref": "A1:C12"])
        let after = try call("sheet.pivotTables", ["handle": h, "sheet": sheet])["pivotTables"] as! [[String: Any]]
        XCTAssertEqual(after[0]["sourceRef"] as? String, "A1:C12")

        let saved = try exportData(h)
        Fixtures.publishArtifact(saved, name: "gđe-sheet-pivot.xlsx")
        let h2 = try call("open", ["base64": saved.base64EncodedString()])["handle"] as! String
        let re = try call("sheet.pivotTables", ["handle": h2, "sheet": sheet])["pivotTables"] as! [[String: Any]]
        XCTAssertEqual(re[0]["name"] as? String, "TongHopMoi")
        XCTAssertEqual(re[0]["sourceRef"] as? String, "A1:C12")
    }

    func testSheetChartsViaBridge() throws {
        let h = try openFixture("real/sample-sheet-charts.xlsx")
        let sheet = "DoanhThu"
        let list = try call("sheet.charts", ["handle": h, "sheet": sheet])
        let charts = list["charts"] as! [[String: Any]]
        XCTAssertEqual(charts.count, 1)
        XCTAssertEqual(charts[0]["title"] as? String, "Doanh thu theo tháng")
        XCTAssertEqual(charts[0]["seriesCount"] as? Int, 1)

        try call("sheet.setChartTitle", ["handle": h, "sheet": sheet, "chart": 0, "title": "Doanh thu 2025"])
        let after = try call("sheet.charts", ["handle": h, "sheet": sheet])["charts"] as! [[String: Any]]
        XCTAssertEqual(after[0]["title"] as? String, "Doanh thu 2025")

        try call("sheet.updateChartSeries", ["handle": h, "sheet": sheet, "chart": 0, "series": 0,
            "titleFormula": "DoanhThu!$C$1", "categoriesFormula": "DoanhThu!$A$2:$A$13", "valuesFormula": "DoanhThu!$C$2:$C$13"])

        let saved = try exportData(h)
        Fixtures.publishArtifact(saved, name: "gđe-sheet-charts.xlsx")
        let h2 = try call("open", ["base64": saved.base64EncodedString()])["handle"] as! String
        let re = try call("sheet.charts", ["handle": h2, "sheet": sheet])["charts"] as! [[String: Any]]
        XCTAssertEqual(re[0]["title"] as? String, "Doanh thu 2025")
        XCTAssertEqual(re[0]["seriesCount"] as? Int, 1)
    }

    // MARK: - GĐ D: PPTX qua bridge

    func testSlideDuplicateCopiesNotesViaBridge() throws {
        let h = try openFixture("pptx/gdd-notes-comments.pptx")
        let notes = "Chào mừng, giới thiệu thành phần tham dự.\nNhấn mạnh mục tiêu Công ty TNHH 3T."
        let read0 = try call("slide.read", ["handle": h, "index": 0])
        XCTAssertEqual(read0["notes"] as? String, notes)

        let total0 = try call("info", ["handle": h])["slides"] as! Int
        let dup = try call("slide.duplicate", ["handle": h, "index": 0])
        XCTAssertEqual(dup["slides"] as? Int, total0 + 1)
        let readDup = try call("slide.read", ["handle": h, "index": 1])
        XCTAssertEqual(readDup["notes"] as? String, notes)

        let saved = try exportData(h)
        Fixtures.publishArtifact(saved, name: "gđe-duplicate-notes.pptx")
        let h2 = try call("open", ["base64": saved.base64EncodedString()])["handle"] as! String
        XCTAssertEqual(try call("slide.read", ["handle": h2, "index": 1])["notes"] as? String, notes)
    }

    func testSlideAddFromLayoutViaBridge() throws {
        let h = try openFixture("pptx/gdd-full-layout.pptx")
        let layouts = try call("slide.layouts", ["handle": h])["layouts"] as! [[String: Any]]
        XCTAssertEqual(layouts.map { $0["name"] as! String }, ["Title Slide", "Title and Content", "Title and Picture"])

        let total0 = try call("info", ["handle": h])["slides"] as! Int
        let added = try call("slide.add", ["handle": h, "layoutIndex": 2])
        XCTAssertEqual(added["index"] as? Int, total0)
        XCTAssertEqual(added["slides"] as? Int, total0 + 1)
        let read = try call("slide.read", ["handle": h, "index": total0])
        XCTAssertFalse((read["shapes"] as! [[String: Any]]).isEmpty)

        let saved = try exportData(h)
        Fixtures.publishArtifact(saved, name: "gđe-add-slide.pptx")
        let h2 = try call("open", ["base64": saved.base64EncodedString()])["handle"] as! String
        XCTAssertEqual(try call("info", ["handle": h2])["slides"] as? Int, total0 + 1)
    }
}
