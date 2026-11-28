import XCTest
import OOXMLBridge
@testable import VNOfficeMobile

/// Test chạy trong app trên Simulator (host = VNOfficeMobile.app), đúng cổng lưu MỞ của chủ
/// (IOS-SAVE-ENABLE-2811 — Q77B, M2b PASS):
/// - cổng lưu đóng gói MỞ cho cả ba loại sửa; thiếu cấu hình vẫn phải là cổng đóng (an toàn);
/// - đường lưu native (engine `*.save` delta → bản tạm → kiểm lại → sao lưu .bak → thay thế nguyên tử) ghi
///   THẬT vào bản sao mẫu rồi mở lại THẤY thay đổi; bản tạm hỏng bị từ chối, bản gốc giữ nguyên byte.
@MainActor
final class Phase1EngineTests: XCTestCase {
    private var work: URL!

    override func setUpWithError() throws {
        work = FileManager.default.temporaryDirectory.appendingPathComponent("ios1-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
    }

    private func sample(_ name: String) throws -> URL {
        let src = try XCTUnwrap(Bundle.main.url(forResource: "Samples", withExtension: nil)?.appendingPathComponent(name))
        let copy = work.appendingPathComponent(name)
        try FileManager.default.copyItem(at: src, to: copy)
        return copy
    }

    private func call(_ bridge: OOXMLBridge, _ op: String, _ args: [String: Any]) throws -> [String: Any] {
        let r = bridge.perform(op: op, args: args)
        guard r["ok"] as? Bool == true else { XCTFail("\(op) lỗi: \(r)"); throw NSError(domain: "engine", code: 1) }
        return r["result"] as? [String: Any] ?? [:]
    }

    func testBundledSaveGateIsOpenForEveryEditKind() {
        let gate = SaveGate.bundled
        XCTAssertEqual(gate.q77b, "PASS", "save-gate.json phải ghi Q77B PASS (IOS-SAVE-ENABLE-2811 bật lưu)")
        XCTAssertEqual(gate.m2b, "PASS")
        XCTAssertFalse(gate.isViewOnlyForAllEdits)
        for kind in SaveGate.EditKind.allCases { XCTAssertTrue(gate.allows(kind), kind.rawValue) }
        XCTAssertTrue(SaveGate.load(from: nil).isViewOnlyForAllEdits, "thiếu cấu hình phải là cổng đóng (an toàn)")
    }

    func testGateOpensOnlyWithBothGatesAndClearedKind() {
        let open = SaveGate(q77b: "PASS", m2b: "PASS", clearedEditKinds: ["xlsx.cellValue"])
        XCTAssertTrue(open.allows(.xlsxCellValue))
        XCTAssertFalse(open.allows(.docxParagraphText))
        XCTAssertFalse(SaveGate(q77b: "PASS", m2b: "NOT_PASS", clearedEditKinds: ["xlsx.cellValue"]).allows(.xlsxCellValue))
    }

    /// Dựng bản tạm bằng đúng đường delta-save của engine (như host JS gọi): source + target + delta → ok.
    private func stageDelta(_ op: String, source: URL, delta: [String: Any], name: String) throws -> URL {
        let staged = work.appendingPathComponent("staged-\(name)")
        let bridge = OOXMLBridge()
        let r = try call(bridge, op, ["source_document_path": source.path, "target_path": staged.path, "delta": delta])
        XCTAssertEqual(r["ok"] as? Bool, true, "\(op) phải thành công: \(r)")
        XCTAssertTrue(FileManager.default.fileExists(atPath: staged.path), "chưa ghi bản tạm")
        return staged
    }

    /// Lưu THẬT qua đường native: delta-save → bản tạm → saveCommit (kiểm lại + .bak + thay nguyên tử).
    /// Mở lại tệp đích thấy thay đổi; tệp đổi byte; .bak giữ bản gốc.
    func testSaveCommitDeltaRoundTripDocx() throws {
        let url = try sample("Mẫu - Báo cáo.docx")
        let before = DocumentLibrary.sha256(of: url)
        let staged = try stageDelta("docx.save", source: url,
            delta: ["paragraphs": [["op": "setText", "index": 1, "text": "Xin chào Việt Nam — đã lưu trên iPhone"]]],
            name: "bao-cao.docx")
        let reply = MobileFilesBridge.saveCommit(body: ["op": "saveCommit", "path": url.path, "staged": staged.path,
                                                        "editKind": "docx.paragraphText"], gate: .bundled)
        XCTAssertEqual(reply["ok"] as? Bool, true, "saveCommit lỗi: \(reply)")
        XCTAssertNotEqual(DocumentLibrary.sha256(of: url), before, "tệp đích phải đổi byte sau khi lưu")
        let bak = try XCTUnwrap(reply["backup"] as? String)
        XCTAssertEqual(DocumentLibrary.sha256(of: URL(fileURLWithPath: bak)), before, ".bak phải giữ bản gốc")
        // Mở lại tệp đích: thấy thay đổi, đoạn 0 còn nguyên.
        let bridge = OOXMLBridge()
        let h = try XCTUnwrap(try call(bridge, "open", ["path": url.path])["handle"] as? String)
        let read = try call(bridge, "doc.read", ["handle": h, "from": 0, "count": 3])
        let texts = (read["paragraphs"] as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }
        XCTAssertEqual(texts[1], "Xin chào Việt Nam — đã lưu trên iPhone")
        XCTAssertEqual(texts[0], "BÁO CÁO TỔNG KẾT NĂM 2026")
    }

    func testSaveCommitDeltaRoundTripXlsx() throws {
        let url = try sample("Mẫu - Bảng tính.xlsx")
        let before = DocumentLibrary.sha256(of: url)
        let probe = OOXMLBridge()
        let opened = probe.perform(op: "open", args: ["path": url.path, "lazy": true])["result"] as? [String: Any] ?? [:]
        let sheetName = ((opened["sheets"] as? [[String: Any]])?.first?["name"] as? String) ?? "Sheet1"
        let staged = try stageDelta("xlsx.save", source: url,
            delta: ["cells": [["sheet": sheetName, "ref": "B2", "type": "string", "value": "Giấy A4 — Việt Nam"]]],
            name: "bang-tinh.xlsx")
        let reply = MobileFilesBridge.saveCommit(body: ["op": "saveCommit", "path": url.path, "staged": staged.path,
                                                        "editKind": "xlsx.cellValue"], gate: .bundled)
        XCTAssertEqual(reply["ok"] as? Bool, true, "saveCommit lỗi: \(reply)")
        XCTAssertNotEqual(DocumentLibrary.sha256(of: url), before)
        let bridge = OOXMLBridge()
        let h = try XCTUnwrap(try call(bridge, "open", ["path": url.path, "lazy": true])["handle"] as? String)
        let rows = try call(bridge, "sheet.readRows", ["handle": h, "sheetIndex": 0, "range": "A1:C3"])
        let cells = rows["cells"] as? [[String: Any]] ?? []
        let b2 = (cells.first { $0["ref"] as? String == "B2" }?["value"] as? [String: Any])?["v"] as? String
        XCTAssertEqual(b2, "Giấy A4 — Việt Nam")
    }

    func testSaveCommitDeltaRoundTripPptx() throws {
        let url = try sample("Mẫu - Trình chiếu.pptx")
        let before = DocumentLibrary.sha256(of: url)
        let staged = try stageDelta("pptx.save", source: url,
            delta: ["slides": [["op": "slide.setTitle", "slide": 0, "text": "Chiến lược Việt Nam 2027 — đã lưu"]]],
            name: "trinh-chieu.pptx")
        let reply = MobileFilesBridge.saveCommit(body: ["op": "saveCommit", "path": url.path, "staged": staged.path,
                                                        "editKind": "pptx.shapeText"], gate: .bundled)
        XCTAssertEqual(reply["ok"] as? Bool, true, "saveCommit lỗi: \(reply)")
        XCTAssertNotEqual(DocumentLibrary.sha256(of: url), before)
        let bridge = OOXMLBridge()
        let h = try XCTUnwrap(try call(bridge, "open", ["path": url.path])["handle"] as? String)
        let slide = try call(bridge, "slide.read", ["handle": h, "index": 0])
        XCTAssertEqual(slide["title"] as? String, "Chiến lược Việt Nam 2027 — đã lưu")
        XCTAssertNotNil(slide["notes"] as? String, "ghi chú phải còn nguyên")
    }

    /// An toàn dữ liệu: bản tạm hỏng (không mở lại được) → saveCommit TỪ CHỐI, tệp gốc giữ nguyên byte.
    func testSaveCommitRejectsCorruptStagedAndKeepsOriginal() throws {
        let url = try sample("Mẫu - Báo cáo.docx")
        let before = DocumentLibrary.sha256(of: url)
        let staged = work.appendingPathComponent("corrupt.docx")
        try Data("đây không phải tệp OOXML".utf8).write(to: staged)
        let reply = MobileFilesBridge.saveCommit(body: ["op": "saveCommit", "path": url.path, "staged": staged.path,
                                                        "editKind": "docx.paragraphText"], gate: .bundled)
        XCTAssertEqual(reply["ok"] as? Bool, false, "bản tạm hỏng phải bị từ chối")
        XCTAssertEqual(DocumentLibrary.sha256(of: url), before, "tệp gốc không được đổi khi kiểm bản tạm thất bại")
        XCTAssertFalse(FileManager.default.fileExists(atPath: staged.path), "bản tạm hỏng phải được dọn")
    }

    /// Cổng đóng (hoặc loại sửa chưa mở) → saveCommit từ chối dù bản tạm hợp lệ; tệp gốc giữ nguyên.
    func testSaveCommitRefusedWhenGateClosed() throws {
        let url = try sample("Mẫu - Báo cáo.docx")
        let before = DocumentLibrary.sha256(of: url)
        let staged = try stageDelta("docx.save", source: url,
            delta: ["paragraphs": [["op": "setText", "index": 1, "text": "thử"]]], name: "bao-cao-closed.docx")
        let reply = MobileFilesBridge.saveCommit(body: ["op": "saveCommit", "path": url.path, "staged": staged.path,
                                                        "editKind": "docx.paragraphText"], gate: .closed)
        XCTAssertEqual(reply["ok"] as? Bool, false, "cổng đóng phải từ chối ghi")
        XCTAssertEqual(DocumentLibrary.sha256(of: url), before, "cổng đóng: tệp gốc giữ nguyên")
    }

    private func exportAndReopen(_ bridge: OOXMLBridge, handle: String, name: String) throws -> (OOXMLBridge, String, URL) {
        let bytes = try call(bridge, "exportBytes", ["handle": handle])
        let data = try XCTUnwrap(Data(base64Encoded: try XCTUnwrap(bytes["base64"] as? String)))
        let outDir = FileManager.default.temporaryDirectory.appendingPathComponent("ios1-export", isDirectory: true)
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        let out = outDir.appendingPathComponent("edited-" + name)
        try data.write(to: out, options: .atomic)
        print("VNO_EXPORT_FILE=\(out.path)")
        let reopened = OOXMLBridge()
        let h = try XCTUnwrap(try call(reopened, "open", ["path": out.path])["handle"] as? String)
        return (reopened, h, out)
    }

    func testEngineRoundTripDocxVietnameseParagraph() throws {
        let url = try sample("Mẫu - Báo cáo.docx")
        let before = DocumentLibrary.sha256(of: url)
        let bridge = OOXMLBridge()
        let h = try XCTUnwrap(try call(bridge, "open", ["path": url.path])["handle"] as? String)
        _ = try call(bridge, "doc.setText", ["handle": h, "index": 1, "text": "Xin chào Việt Nam — đã sửa trên iPhone"])
        let (reopened, h2, _) = try exportAndReopen(bridge, handle: h, name: "bao-cao.docx")
        let read = try call(reopened, "doc.read", ["handle": h2, "from": 0, "count": 3])
        let texts = (read["paragraphs"] as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }
        XCTAssertEqual(texts[1], "Xin chào Việt Nam — đã sửa trên iPhone")
        XCTAssertEqual(texts[0], "BÁO CÁO TỔNG KẾT NĂM 2026")
        XCTAssertEqual(DocumentLibrary.sha256(of: url), before, "tệp nguồn không được đổi")
    }

    func testEngineRoundTripXlsxCell() throws {
        let url = try sample("Mẫu - Bảng tính.xlsx")
        let bridge = OOXMLBridge()
        let h = try XCTUnwrap(try call(bridge, "open", ["path": url.path, "lazy": true])["handle"] as? String)
        let set = try call(bridge, "sheet.setValues", ["handle": h, "sheetIndex": 0,
                                                     "cells": [["ref": "B2", "value": ["t": "s", "v": "Giấy A4 — Việt Nam"]],
                                                               ["ref": "C2", "value": ["t": "n", "v": 1234.5]]]])
        XCTAssertEqual(set["count"] as? Int, 2)
        let (reopened, h2, _) = try exportAndReopen(bridge, handle: h, name: "bang-tinh.xlsx")
        let rows = try call(reopened, "sheet.readRows", ["handle": h2, "sheetIndex": 0, "range": "A1:C2"])
        let cells = rows["cells"] as? [[String: Any]] ?? []
        func value(_ ref: String) -> Any? { (cells.first { $0["ref"] as? String == ref }?["value"] as? [String: Any])?["v"] }
        XCTAssertEqual(value("B2") as? String, "Giấy A4 — Việt Nam")
        XCTAssertEqual(value("C2") as? Double, 1234.5)
        XCTAssertEqual(value("A1") as? String, "Mã")
    }

    func testEngineRoundTripPptxSlideText() throws {
        let url = try sample("Mẫu - Trình chiếu.pptx")
        let bridge = OOXMLBridge()
        let h = try XCTUnwrap(try call(bridge, "open", ["path": url.path])["handle"] as? String)
        _ = try call(bridge, "slide.setText", ["handle": h, "index": 0, "shape": "Tiêu đề 1", "text": "Chiến lược 2027 — bản iPad"])
        let (reopened, h2, _) = try exportAndReopen(bridge, handle: h, name: "trinh-chieu.pptx")
        let slide = try call(reopened, "slide.read", ["handle": h2, "index": 0])
        XCTAssertEqual(slide["title"] as? String, "Chiến lược 2027 — bản iPad")
        XCTAssertNotNil(slide["notes"] as? String, "ghi chú phải còn nguyên")
    }

    func testLibraryImportNeverOverwritesExistingFile() throws {
        // Kiểm nguyên tắc KHÔNG ghi đè của importCopy qua đúng hàm đặt tên của nó (uniqueURL), không dựng
        // ObservableObject trong test để tránh va chạm vòng đời Combine với XCTest.
        let src = try sample("Mẫu - Báo cáo.docx")   // tệp "đã có" trong thư mục
        let srcHash = DocumentLibrary.sha256(of: src)
        // Tệp ngoài cùng tên nhưng nội dung khác, nằm ở thư mục khác.
        let external = work.appendingPathComponent("ngoai", isDirectory: true)
        try FileManager.default.createDirectory(at: external, withIntermediateDirectories: true)
        let other = external.appendingPathComponent("Mẫu - Báo cáo.docx")
        try Data("khác".utf8).write(to: other)
        let target = DocumentLibrary.uniqueURL(in: work, for: other.lastPathComponent)
        XCTAssertEqual(target.lastPathComponent, "Mẫu - Báo cáo (2).docx", "trùng tên phải thành « (2)»")
        try FileManager.default.copyItem(at: other, to: target)
        XCTAssertEqual(DocumentLibrary.sha256(of: src), srcHash, "tệp gốc trùng tên không được đổi")
        XCTAssertNotEqual(DocumentLibrary.sha256(of: target), srcHash)
        // Lần nữa: tên kế tiếp phải là « (3)».
        XCTAssertEqual(DocumentLibrary.uniqueURL(in: work, for: other.lastPathComponent).lastPathComponent, "Mẫu - Báo cáo (3).docx")
    }

    func testSchemeHandlerServesBundleOnlyAndRejectsTraversal() throws {
        let handler = LocalWebSchemeHandler()
        XCTAssertNotNil(handler.fileURL(for: URL(string: "vno://app/index.html?app=writer")!))
        XCTAssertNil(handler.fileURL(for: URL(string: "vno://app/../../etc/passwd")!))
        XCTAssertNil(handler.fileURL(for: URL(string: "vno://app/%2E%2E/Info.plist")!))
        XCTAssertEqual(LocalWebSchemeHandler.mimeType(for: "js"), "text/javascript")
        let index = try XCTUnwrap(handler.fileURL(for: URL(string: "vno://app/index.html")!))
        XCTAssertTrue(FileManager.default.fileExists(atPath: index.path), "UI dùng chung chưa được đóng gói")
        let preload = try XCTUnwrap(handler.fileURL(for: URL(string: "vno://app/platform/mobile/mobile-host-preload.js")!))
        XCTAssertTrue(FileManager.default.fileExists(atPath: preload.path))
    }
}
