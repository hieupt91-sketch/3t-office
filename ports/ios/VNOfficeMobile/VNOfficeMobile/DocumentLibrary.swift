import Foundation
import CryptoKit

enum DocumentKind: String {
    case writer, sheet, slides

    init?(fileExtension ext: String) {
        switch ext.lowercased() {
        case "docx": self = .writer
        case "xlsx": self = .sheet
        case "pptx": self = .slides
        default: return nil
        }
    }

    var appName: String { switch self { case .writer: return "Doc"; case .sheet: return "Sheet"; case .slides: return "Slide" } }
    var symbol: String { switch self { case .writer: return "doc.text"; case .sheet: return "tablecells"; case .slides: return "rectangle.on.rectangle" } }
}

struct LibraryDocument: Identifiable, Hashable {
    let url: URL
    var id: String { url.path }
    var name: String { url.lastPathComponent }
    var kind: DocumentKind? { DocumentKind(fileExtension: url.pathExtension) }
}

/// Thư mục tài liệu của ứng dụng (Documents — hiện trong ứng dụng Tệp › Trên iPhone của tôi › VNOfficeMobile).
/// Ứng dụng KHÔNG ghi đè tài liệu ở đây khi cổng lưu đóng; chỉ chép tệp vào (nhập từ Tệp / tài liệu mẫu).
@MainActor
final class DocumentLibrary: ObservableObject {
    @Published private(set) var documents: [LibraryDocument] = []
    @Published var lastError: String?
    let folder: URL

    init(folder: URL? = nil) {
        self.folder = folder ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        refresh()
    }

    func refresh() {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil,
                                                                 options: [.skipsHiddenFiles])) ?? []
        documents = urls.filter { DocumentKind(fileExtension: $0.pathExtension) != nil }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .map(LibraryDocument.init(url:))
    }

    /// Chép một tệp (từ hộp chọn Tệp hoặc tài liệu mẫu) vào thư mục ứng dụng, không bao giờ ghi đè tệp đã có.
    @discardableResult
    func importCopy(of source: URL) throws -> URL {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let target = uniqueURL(for: source.lastPathComponent)
        try FileManager.default.copyItem(at: source, to: target)
        refresh()
        return target
    }

    static let sampleNames = ["Mẫu - Báo cáo.docx", "Mẫu - Bảng tính.xlsx", "Mẫu - Trình chiếu.pptx"]

    func addSamples() {
        guard let dir = Bundle.main.url(forResource: "Samples", withExtension: nil) else {
            lastError = "Không tìm thấy tài liệu mẫu trong gói ứng dụng."; return
        }
        for name in Self.sampleNames where !FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path) {
            do { try FileManager.default.copyItem(at: dir.appendingPathComponent(name), to: folder.appendingPathComponent(name)) }
            catch { lastError = "Không thêm được «\(name)»: \(error.localizedDescription)" }
        }
        refresh()
    }

    /// Chỉ dùng cho chạy kiểm thử tự động (đối số khởi chạy -VNOResetDocuments): xóa tài liệu trong thư mục ứng dụng.
    func removeAllForTesting() {
        for doc in documents { try? FileManager.default.removeItem(at: doc.url) }
        refresh()
    }

    func uniqueURL(for name: String) -> URL { DocumentLibrary.uniqueURL(in: folder, for: name) }

    /// Đường dẫn chưa dùng trong thư mục (thêm " (2)", " (3)"… nếu trùng) — bảo đảm importCopy không ghi đè.
    static func uniqueURL(in folder: URL, for name: String) -> URL {
        var candidate = folder.appendingPathComponent(name)
        let base = (name as NSString).deletingPathExtension, ext = (name as NSString).pathExtension
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(base) (\(n)).\(ext)"); n += 1
        }
        return candidate
    }

    static func sha256(of url: URL) -> String {
        guard let data = try? Data(contentsOf: url) else { return "unreadable" }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
