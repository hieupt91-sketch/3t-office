import UIKit
import WebKit
import UniformTypeIdentifiers
import OOXMLBridge

/// Cầu nối tệp native ↔ host JS (`messageHandlers.mobileFiles`). Chỉ chuyển ĐƯỜNG DẪN trong thư mục ứng dụng;
/// engine OOXMLKit tự đọc tệp. Lệnh ghi luôn qua `SaveGate`. Khi cổng mở (IOS-SAVE-ENABLE-2811), lệnh `saveCommit`
/// ghi NGUYÊN TỬ với an toàn dữ liệu: mở lại bản tạm bằng engine (kiểm cấu trúc), sao lưu bản gốc (.bak), rồi
/// thay thế nguyên tử. Lỗi ở bất kỳ bước nào → bản gốc giữ nguyên.
final class MobileFilesBridge: NSObject, WKScriptMessageHandlerWithReply, UIDocumentPickerDelegate {
    private var pendingDocument: URL?
    private let library: DocumentLibrary
    private let gate: SaveGate
    private let documentsFolder: URL
    private var pickerReply: ((Any?, String?) -> Void)?
    var onOpened: ((URL) -> Void)?

    init(initialDocument: URL?, library: DocumentLibrary, gate: SaveGate = .bundled) {
        self.pendingDocument = initialDocument
        self.library = library
        self.gate = gate
        self.documentsFolder = library.folder
    }

    func install(into controller: WKUserContentController, name: String = "mobileFiles") {
        controller.addScriptMessageHandler(self, contentWorld: .page, name: name)
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard let body = message.body as? [String: Any], let op = body["op"] as? String else {
            replyHandler(["ok": false, "error": "mobileFiles: yêu cầu không hợp lệ"], nil); return
        }
        switch op {
        case "pending":
            if let url = pendingDocument {
                pendingDocument = nil
                replyHandler(["ok": true, "path": url.path, "fileName": url.lastPathComponent], nil)
            } else {
                replyHandler(["ok": false], nil)
            }
        case "pick":
            presentPicker(reply: replyHandler)
        case "opened":
            if let path = body["path"] as? String { onOpened?(URL(fileURLWithPath: path)) }
            replyHandler(["ok": true], nil)
        case "saveCommit":
            replyHandler(Self.saveCommit(body: body, gate: gate), nil)
        case "saveAsCommit":
            replyHandler(saveAsCommit(body: body, gate: gate), nil)
        case "discardStage":
            if let staged = body["staged"] as? String { try? FileManager.default.removeItem(atPath: staged) }
            replyHandler(["ok": true], nil)
        default:
            replyHandler(["ok": false, "error": "mobileFiles: lệnh không hỗ trợ (\(op))"], nil)
        }
    }

    /// Mở lại bản tạm bằng engine OOXMLKit (kiểm cấu trúc + nội dung mở lại được) — lớp kiểm độc lập thứ hai
    /// (engine `*.save` đã tự mở lại kiểm một lần). Trả nil nếu hợp lệ, hoặc câu lỗi.
    static func verifyStaged(_ path: String) -> String? {
        guard FileManager.default.fileExists(atPath: path) else { return "bản tạm không tồn tại" }
        let reply = OOXMLBridge().perform(op: "open", args: ["path": path])
        if reply["ok"] as? Bool == true { return nil }
        let err = (reply["error"] as? [String: Any])?["message"] as? String ?? (reply["error"] as? String)
        return "mở lại bản tạm thất bại: \(err ?? "không rõ")"
    }

    /// Lưu tại chỗ với an toàn dữ liệu: kiểm bản tạm → sao lưu bản gốc (.bak) → thay thế nguyên tử.
    /// Cổng phải cho phép loại sửa; thất bại ở bất kỳ bước nào giữ nguyên bản gốc.
    static func saveCommit(body: [String: Any], gate: SaveGate) -> [String: Any] {
        guard let kindRaw = body["editKind"] as? String, let kind = SaveGate.EditKind(rawValue: kindRaw), gate.allows(kind) else {
            return ["ok": false, "error": SaveGate.viewOnlyMessage]
        }
        guard let targetPath = body["path"] as? String, let stagedPath = body["staged"] as? String else {
            return ["ok": false, "error": "saveCommit: thiếu path/staged"]
        }
        if let problem = verifyStaged(stagedPath) {
            try? FileManager.default.removeItem(atPath: stagedPath)
            return ["ok": false, "error": "Bản lưu không hợp lệ (\(problem)). Tệp gốc được giữ nguyên."]
        }
        let target = URL(fileURLWithPath: targetPath)
        let staged = URL(fileURLWithPath: stagedPath)
        let fm = FileManager.default
        var backupPath: String?
        // Sao lưu bản gốc (phòng mất dữ liệu). Không chặn lưu nếu không sao lưu được, nhưng ghi rõ.
        if fm.fileExists(atPath: targetPath) {
            // Đuôi ".bak" (không phải docx/xlsx/pptx) nên không hiện trong danh sách Tài liệu.
            let bak = targetPath + ".bak"
            try? fm.removeItem(atPath: bak)
            if (try? fm.copyItem(atPath: targetPath, toPath: bak)) != nil { backupPath = bak }
        }
        do {
            if fm.fileExists(atPath: targetPath) {
                _ = try fm.replaceItemAt(target, withItemAt: staged) // nguyên tử; xóa staged
            } else {
                try fm.moveItem(at: staged, to: target)
            }
            return ["ok": true, "path": targetPath, "backup": backupPath as Any]
        } catch {
            try? fm.removeItem(atPath: stagedPath)
            return ["ok": false, "error": "Không thay thế được tệp gốc: \(error.localizedDescription). Tệp gốc được giữ nguyên.",
                    "backup": backupPath as Any]
        }
    }

    /// Lưu thành tệp MỚI trong thư mục ứng dụng (không bao giờ ghi đè): tên duy nhất từ suggestedName.
    func saveAsCommit(body: [String: Any], gate: SaveGate) -> [String: Any] {
        guard let kindRaw = body["editKind"] as? String, let kind = SaveGate.EditKind(rawValue: kindRaw), gate.allows(kind) else {
            return ["ok": false, "error": SaveGate.viewOnlyMessage]
        }
        guard let stagedPath = body["staged"] as? String else { return ["ok": false, "error": "saveAsCommit: thiếu staged"] }
        if let problem = Self.verifyStaged(stagedPath) {
            try? FileManager.default.removeItem(atPath: stagedPath)
            return ["ok": false, "error": "Bản lưu không hợp lệ (\(problem))."]
        }
        let suggested = (body["suggestedName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? URL(fileURLWithPath: (body["path"] as? String) ?? "TaiLieu").lastPathComponent
        let target = DocumentLibrary.uniqueURL(in: documentsFolder, for: suggested)
        do {
            try FileManager.default.moveItem(at: URL(fileURLWithPath: stagedPath), to: target)
            return ["ok": true, "path": target.path]
        } catch {
            try? FileManager.default.removeItem(atPath: stagedPath)
            return ["ok": false, "error": "Không lưu được bản mới: \(error.localizedDescription)"]
        }
    }

    private func presentPicker(reply: @escaping (Any?, String?) -> Void) {
        guard pickerReply == nil else { reply(["ok": false, "error": "Đang có một hộp chọn tệp khác."], nil); return }
        let types = ["docx", "xlsx", "pptx"].compactMap { UTType(filenameExtension: $0) }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.delegate = self
        pickerReply = reply
        guard let top = UIApplication.shared.topViewController else {
            pickerReply = nil; reply(["ok": false, "error": "Không hiện được hộp chọn tệp."], nil); return
        }
        top.present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let reply = pickerReply else { return }
        pickerReply = nil
        guard let source = urls.first else { reply(["ok": false, "cancelled": true], nil); return }
        do {
            let copy = try library.importCopy(of: source)
            reply(["ok": true, "path": copy.path, "fileName": copy.lastPathComponent], nil)
        } catch {
            reply(["ok": false, "error": "Không chép được tệp vào ứng dụng: \(error.localizedDescription)"], nil)
        }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        pickerReply?(["ok": false, "cancelled": true], nil)
        pickerReply = nil
    }
}

extension UIApplication {
    var topViewController: UIViewController? {
        let scene = connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
            ?? connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}

/// Phục vụ gói WebApp chỉ đọc qua vno://app/… (không qua mạng; tránh giới hạn module ES của file://).
final class LocalWebSchemeHandler: NSObject, WKURLSchemeHandler {
    private let root: URL?

    init(root: URL? = Bundle.main.url(forResource: "WebApp", withExtension: nil)) { self.root = root?.standardizedFileURL }

    static func mimeType(for ext: String) -> String {
        switch ext.lowercased() {
        case "html", "htm": return "text/html"
        case "js", "mjs": return "text/javascript"
        case "css": return "text/css"
        case "json": return "application/json"
        case "svg": return "image/svg+xml"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "ico": return "image/x-icon"
        case "ttf": return "font/ttf"
        case "otf": return "font/otf"
        case "woff": return "font/woff"
        case "woff2": return "font/woff2"
        default: return "application/octet-stream"
        }
    }

    /// Đường dẫn trong gói, hoặc nil nếu thoát khỏi thư mục WebApp.
    func fileURL(for url: URL) -> URL? {
        guard let root else { return nil }
        let relative = (url.path.removingPercentEncoding ?? url.path).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let file = root.appendingPathComponent(relative).standardizedFileURL
        guard file.path.hasPrefix(root.path + "/") else { return nil }
        return file
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else { return }
        guard let file = fileURL(for: url), let data = try? Data(contentsOf: file) else {
            let notFound = HTTPURLResponse(url: url, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "text/plain"])!
            urlSchemeTask.didReceive(notFound)
            urlSchemeTask.didReceive(Data())
            urlSchemeTask.didFinish()
            return
        }
        let mime = Self.mimeType(for: file.pathExtension)
        let headers = ["Content-Type": mime + (mime.hasPrefix("text/") || mime == "application/json" ? "; charset=utf-8" : ""),
                       "Content-Length": String(data.count), "Cache-Control": "no-store"]
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)!
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}
}
