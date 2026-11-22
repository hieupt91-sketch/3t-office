import Foundation

/// Cổng lưu phía native (phòng thủ lớp 2, cùng cấu hình `platform/mobile/save-gate.json` với host JS).
/// Quyết định chủ INBOX-MAC #16: chỉ ghi tệp đã sửa khi CẢ Q77B lẫn M2b đạt và loại sửa đã qua Q77B.
/// Không đọc được cấu hình = cổng đóng.
struct SaveGate: Equatable {
    enum EditKind: String, CaseIterable {
        case docxParagraphText = "docx.paragraphText"
        case xlsxCellValue = "xlsx.cellValue"
        case pptxShapeText = "pptx.shapeText"
    }

    var q77b: String
    var m2b: String
    var clearedEditKinds: [String]

    static let closed = SaveGate(q77b: "UNKNOWN", m2b: "UNKNOWN", clearedEditKinds: [])

    static func load(from url: URL?) -> SaveGate {
        guard let url, let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let gates = json["gates"] as? [String: Any] else { return .closed }
        let status = { (name: String) -> String in ((gates[name] as? [String: Any])?["status"] as? String) ?? "UNKNOWN" }
        return SaveGate(q77b: status("Q77B"), m2b: status("M2b"),
                        clearedEditKinds: json["clearedEditKinds"] as? [String] ?? [])
    }

    static var bundled: SaveGate {
        load(from: Bundle.main.webAppFile("platform/mobile/save-gate.json"))
    }

    func allows(_ kind: EditKind) -> Bool {
        q77b == "PASS" && m2b == "PASS" && clearedEditKinds.contains(kind.rawValue)
    }

    /// Không loại sửa nào được ghi → mọi tài liệu ở chế độ chỉ xem.
    var isViewOnlyForAllEdits: Bool { !EditKind.allCases.contains(where: allows) }

    static let viewOnlyMessage = "Tài liệu đang ở chế độ chỉ xem trên iPhone/iPad: thay đổi chưa được ghi vào tệp, tệp gốc được giữ nguyên."
}

extension Bundle {
    /// Tệp trong gói UI dùng chung đã nhúng (VNOfficeMobile.app/WebApp/…), nil nếu không có.
    func webAppFile(_ relative: String) -> URL? {
        guard let url = resourceURL?.appendingPathComponent("WebApp").appendingPathComponent(relative),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }
}
