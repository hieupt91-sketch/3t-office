import XCTest
import OOXMLBridge
@testable import VNOfficeMobile

/// Test chạy trong app trên Simulator (host = VNOfficeMobile.app):
/// - cổng lưu đóng theo save-gate.json đóng gói (INBOX-MAC #16) và native từ chối ghi, tệp giữ nguyên byte;
/// - đường engine OOXMLKit (sửa → exportBytes → mở lại) đúng trên BẢN SAO TẠM — sẵn sàng cho khi cổng mở,
///   không ghi vào tài liệu của người dùng.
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

    func testBundledSaveGateIsClosedForEveryEditKind() {
        let gate = SaveGate.bundled
        XCTAssertNotEqual(gate.q77b, "PASS", "save-gate.json ghi Q77B PASS — cần bằng chứng trước khi bật lưu")
        XCTAssertNotEqual(gate.m2b, "PASS")
        XCTAssertTrue(gate.isViewOnlyForAllEdits)
        for kind in SaveGate.EditKind.allCases { XCTAssertFalse(gate.allows(kind), kind.rawValue) }
        XCTAssertTrue(SaveGate.load(from: nil).isViewOnlyForAllEdits, "thiếu cấu hình phải là cổng đóng")
    }

    func testGateOpensOnlyWithBothGatesAndClearedKind() {
        let open = SaveGate(q77b: "PASS", m2b: "PASS", clearedEditKinds: ["xlsx.cellValue"])
        XCTAssertTrue(open.allows(.xlsxCellValue))
        XCTAssertFalse(open.allows(.docxParagraphText))
        XCTAssertFalse(SaveGate(q77b: "PASS", m2b: "NOT_PASS", clearedEditKinds: ["xlsx.cellValue"]).allows(.xlsxCellValue))
    }

    func testNativeWriteIsRefusedAndFileStaysByteIdentical() throws {
        for name in DocumentLibrary.sampleNames {
            let url = try sample(name)
            let before = DocumentLibrary.sha256(of: url)
            let kind = ["docx": "docx.paragraphText", "xlsx": "xlsx.cellValue", "pptx": "pptx.shapeText"][url.pathExtension]!
            let reply = MobileFilesBridge.write(body: ["op": "write", "path": url.path, "editKind": kind,
                                                       "base64": Data("đã sửa".utf8).base64EncodedString()], gate: .bundled)
            XCTAssertEqual(reply["ok"] as? Bool, false)
            XCTAssertEqual(reply["viewOnly"] as? Bool, true)
            XCTAssertEqual(DocumentLibrary.sha256(of: url), before, "\(name) bị đổi byte")
        }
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
