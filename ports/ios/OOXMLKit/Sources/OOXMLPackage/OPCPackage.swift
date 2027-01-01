import Foundation
import OOXMLZip

public enum PackageError: Error, Equatable, CustomStringConvertible {
    case missingContentTypes
    case partNotFound(PartName)
    case missingRelationship(source: PartName, type: String)
    case invalidPart(PartName, String)
    case validationFailed([String])

    public var description: String {
        switch self {
        case .missingContentTypes: return "Gói thiếu [Content_Types].xml — không phải tài liệu OOXML"
        case .partNotFound(let p): return "Không tìm thấy phần \(p)"
        case .missingRelationship(let s, let t): return "Phần \(s) thiếu quan hệ \(t)"
        case .invalidPart(let p, let m): return "Phần \(p) không hợp lệ: \(m)"
        case .validationFailed(let issues): return "Gói sau khi lưu không hợp lệ: " + issues.joined(separator: "; ")
        }
    }
}

/// Gói OPC (ECMA-376 phần 2). Nguyên tắc giữ dữ liệu:
/// - Phần không bị sửa được chép nguyên byte nén từ tệp gốc.
/// - Phần XML được sửa bằng DOM giữ nguyên phần tử/thuộc tính lạ, chỉ ghi lại phần đó.
/// - Thứ tự mục ZIP giữ như gốc; phần mới thêm vào cuối.
public final class OPCPackage {
    public let archive: ZipArchive
    public let contentTypes: ContentTypes
    private var zipNameByKey: [String: String] = [:]
    private var xmlCache: [PartName: XDocument] = [:]
    private var modifiedXML: Set<PartName> = []
    private var relsCache: [PartName: Relationships] = [:]
    private var pendingData: [PartName: Data] = [:]
    private var removed: Set<PartName> = []
    private var sourceValidationIssues: Set<String>?
    /// Baseline kiểm chứng NHẸ cho đường lưu truyền phát (tính muộn như baseline thường).
    private var lightSourceIssuesCache: Set<String>?
    /// Gói mở bằng `deferValidation`: baseline kiểm tra tính khi cần (lúc `save(to:)`), không tốn lúc mở.
    private var baselineDeferred = false
    public var compression: ZipCompression = .deflate
    /// Phần bị ghi lại có kích thước thô từ ngưỡng này trở lên được nén ở mức NHANH thay cho mức mặc định
    /// (chỉ áp dụng khi `compression` đang là mức mặc định). Sheet 23 MB: nén 0,5 giây thay vì 1,3 giây, tệp
    /// lớn hơn khoảng 3,5%. Đặt `nil` để luôn dùng đúng `compression`.
    public var fastCompressionThreshold: Int? = 4 << 20

    /// Số phần XML đã parse thành DOM (để kiểm chứng/benchmark tính lười).
    public var loadedXMLPartCount: Int { xmlCache.count }

    public convenience init(contentsOf url: URL, limits: ZipLimits = ZipLimits()) throws {
        try self.init(archive: ZipArchive(contentsOf: url, limits: limits))
    }

    public convenience init(data: Data, limits: ZipLimits = ZipLimits()) throws {
        try self.init(archive: ZipArchive(data: data, limits: limits))
    }

    /// Mở LƯỜI: chỉ đọc central directory + `[Content_Types].xml`; không giải nén/parse phần nào khác
    /// cho tới khi được truy cập. Kết quả đọc/lưu giống hệt `init(contentsOf:)`.
    public convenience init(contentsOf url: URL, deferValidation: Bool, limits: ZipLimits = ZipLimits()) throws {
        try self.init(archive: ZipArchive(contentsOf: url, limits: limits), deferValidation: deferValidation)
    }

    public convenience init(data: Data, deferValidation: Bool, limits: ZipLimits = ZipLimits()) throws {
        try self.init(archive: ZipArchive(data: data, limits: limits), deferValidation: deferValidation)
    }

    public convenience init(archive: ZipArchive) throws {
        try self.init(archive: archive, deferValidation: false)
    }

    /// `deferValidation: true` bỏ bước kiểm tra toàn gói lúc mở (vốn giải nén + parse MỌI phần).
    /// Tập vấn đề sẵn có của nguồn (`knownSourceIssues`) được tính muộn từ byte nguồn khi `save(to:)` cần.
    public init(archive: ZipArchive, deferValidation: Bool) throws {
        self.archive = archive
        for name in archive.entryNames { zipNameByKey[OPCPackage.key(PartName(zipName: name))] = name }
        guard let ctName = zipNameByKey[OPCPackage.key(.contentTypes)] else { throw PackageError.missingContentTypes }
        do {
            contentTypes = ContentTypes(document: try XDocument(data: archive.contents(of: ctName)))
        } catch {
            throw PackageError.invalidPart(.contentTypes, "\(error)")
        }
        if deferValidation {
            baselineDeferred = true
        } else {
            sourceValidationIssues = Set(PackageValidator.validate(self))
        }
    }

    /// Gói rỗng (để tạo tài liệu mới).
    public init() {
        archive = ZipArchive()
        contentTypes = ContentTypes()
        sourceValidationIssues = []
    }

    /// Vấn đề cấu trúc đã có sẵn trong tệp nguồn (không tính là lỗi do lần lưu mới).
    private func sourceIssues() -> Set<String> {
        if let s = sourceValidationIssues { return s }
        var result: Set<String> = []
        if baselineDeferred, !archive.sourceData.isEmpty,
           let src = try? OPCPackage(archive: ZipArchive(data: archive.sourceData, limits: archive.limits), deferValidation: true) {
            result = Set(PackageValidator.validate(src))
        }
        sourceValidationIssues = result
        return result
    }

    // MARK: Phần

    public var partNames: [PartName] {
        var names = archive.entryNames.filter { !$0.hasSuffix("/") }.map(PartName.init(zipName:))
        names.removeAll { removed.contains($0) || $0 == .contentTypes }
        for p in pendingData.keys where !names.contains(p) { names.append(p) }
        return names
    }

    public func hasPart(_ part: PartName) -> Bool {
        if removed.contains(part) { return false }
        if pendingData[part] != nil || xmlCache[part] != nil && modifiedXML.contains(part) { return true }
        return zipNameByKey[OPCPackage.key(part)] != nil
    }

    public func contentType(of part: PartName) -> String? {
        contentTypes.contentType(for: part)
    }

    /// Byte của phần (bản mới nhất, kể cả thay đổi chưa lưu).
    public func data(of part: PartName) throws -> Data {
        guard !removed.contains(part) else { throw PackageError.partNotFound(part) }
        if modifiedXML.contains(part), let doc = xmlCache[part] { return doc.serialized() }
        if let d = pendingData[part] { return d }
        if part.isRelationshipsPart, let src = part.relationshipsSource, let r = relsCache[src], r.isModified {
            return r.document.serialized()
        }
        guard let name = zipNameByKey[OPCPackage.key(part)] else { throw PackageError.partNotFound(part) }
        return try archive.contents(of: name)
    }

    /// DOM của phần XML (được cache; mọi sửa đổi cần gọi `markModified`).
    public func xml(_ part: PartName) throws -> XDocument {
        if let d = xmlCache[part] { return d }
        let raw = try data(of: part)
        let doc: XDocument
        do {
            doc = try XDocument(data: raw)
        } catch {
            throw PackageError.invalidPart(part, "\(error)")
        }
        xmlCache[part] = doc
        return doc
    }

    /// Phần này đã được parse thành DOM và đang nằm trong bộ đệm.
    public func isXMLLoaded(_ part: PartName) -> Bool { xmlCache[part] != nil }

    public func markModified(_ part: PartName) {
        modifiedXML.insert(part)
        pendingData[part] = nil
        removed.remove(part)
    }

    public func isModified(_ part: PartName) -> Bool {
        modifiedXML.contains(part) || pendingData[part] != nil
    }

    /// Tạo/ghi đè phần XML.
    public func setXML(_ doc: XDocument, for part: PartName, contentType: String? = nil) {
        xmlCache[part] = doc
        markModified(part)
        if let ct = contentType { registerContentType(ct, for: part) }
    }

    /// Tạo/ghi đè phần nhị phân (ảnh, media…).
    public func setData(_ data: Data, for part: PartName, contentType: String? = nil) {
        pendingData[part] = data
        xmlCache[part] = nil
        modifiedXML.remove(part)
        removed.remove(part)
        if let ct = contentType { registerContentType(ct, for: part) }
    }

    /// Đăng ký kiểu nội dung: dùng Default theo đuôi nếu khớp, ngược lại Override.
    public func registerContentType(_ ct: String, for part: PartName) {
        if contentTypes.contentType(for: part) == ct { return }
        let ext = part.fileExtension
        if !ext.isEmpty, contentTypes.defaults[ext] == nil, ct.hasPrefix("image/") || ct.hasPrefix("audio/") || ct.hasPrefix("video/") {
            contentTypes.setDefault(extension: ext, contentType: ct)
        } else {
            contentTypes.setOverride(part, contentType: ct)
        }
    }

    /// Xóa phần cùng tệp .rels của nó và Override kiểu nội dung.
    public func removePart(_ part: PartName) {
        removed.insert(part)
        xmlCache[part] = nil
        modifiedXML.remove(part)
        pendingData[part] = nil
        contentTypes.removeOverride(part)
        let rels = part.relationshipsPart
        if hasPart(rels) || relsCache[part] != nil {
            removed.insert(rels)
            relsCache[part] = nil
        }
    }

    /// Tên phần chưa dùng theo mẫu, ví dụ ("/xl/worksheets/sheet", "xml") → /xl/worksheets/sheet3.xml.
    public func uniquePartName(prefix: String, ext: String, start: Int = 1) -> PartName {
        var n = start
        while hasPart(PartName("\(prefix)\(n).\(ext)")) { n += 1 }
        return PartName("\(prefix)\(n).\(ext)")
    }

    // MARK: Quan hệ

    /// Quan hệ của phần nguồn (dùng `PartName.root` cho quan hệ cấp gói). Tạo rỗng nếu chưa có.
    public func relationships(of source: PartName) throws -> Relationships {
        if let r = relsCache[source] { return r }
        let relsPart = source.relationshipsPart
        let r: Relationships
        if hasPart(relsPart) {
            let raw = try data(of: relsPart)
            do {
                r = Relationships(source: source, document: try XDocument(data: raw))
            } catch {
                throw PackageError.invalidPart(relsPart, "\(error)")
            }
        } else {
            r = Relationships(source: source)
            r.isModified = false // chỉ ghi khi thật sự thêm quan hệ
        }
        relsCache[source] = r
        return r
    }

    /// Phần đích đầu tiên có kiểu `type` từ `source`.
    public func relatedPart(from source: PartName, _ type: RelationshipType) throws -> PartName? {
        let rels = try relationships(of: source)
        return rels.first(type).flatMap(rels.targetPart)
    }

    public func relatedParts(from source: PartName, _ type: RelationshipType) throws -> [PartName] {
        let rels = try relationships(of: source)
        return rels.filter(type).compactMap(rels.targetPart)
    }

    /// Phần tài liệu chính (quan hệ officeDocument cấp gói).
    public func mainDocumentPart() throws -> PartName {
        guard let p = try relatedPart(from: .root, .officeDocument) else {
            throw PackageError.missingRelationship(source: .root, type: RelationshipType.officeDocument.uri)
        }
        return p
    }

    /// Sao chép một phần (và đệ quy các phần mà nó tham chiếu, trừ những phần được phép dùng chung)
    /// sang tên mới. Trả về tên phần mới. `shareable` quyết định quan hệ nào giữ nguyên đích.
    public func duplicatePart(_ part: PartName, as newPart: PartName,
                              shareable: (Relationship) -> Bool,
                              skip: (Relationship) -> Bool = { _ in false },
                              copied: inout [PartName: PartName]) throws {
        copied[part] = newPart
        if let doc = xmlCache[part], modifiedXML.contains(part) {
            setXML(try XDocument(data: doc.serialized()), for: newPart)
        } else {
            setData(try data(of: part), for: newPart)
        }
        if let ct = contentType(of: part) { registerContentType(ct, for: newPart) }
        let srcRels = try relationships(of: part)
        guard !srcRels.all.isEmpty else { return }
        let dstRels = try relationships(of: newPart)
        for rel in srcRels.all {
            if skip(rel) { continue }
            if rel.isExternal || shareable(rel) {
                if let t = srcRels.targetPart(rel), !rel.isExternal {
                    dstRels.add(type: rel.type, target: newPart.relativeTarget(to: t), external: false, id: rel.id)
                } else {
                    dstRels.add(type: rel.type, target: rel.target, external: rel.isExternal, id: rel.id)
                }
                continue
            }
            guard let target = srcRels.targetPart(rel) else { continue }
            let newTarget: PartName
            if let done = copied[target] {
                newTarget = done
            } else {
                let base = target.fileName
                let stem = base.range(of: #"\d*\.[^.]+$"#, options: .regularExpression).map { String(base[..<$0.lowerBound]) } ?? base
                newTarget = uniquePartName(prefix: "\(target.directory)/\(stem)", ext: target.fileExtension)
                try duplicatePart(target, as: newTarget, shareable: shareable, skip: skip, copied: &copied)
            }
            dstRels.add(type: rel.type, target: newPart.relativeTarget(to: newTarget), external: false, id: rel.id)
        }
    }

    /// Mọi phần đạt được từ gốc qua quan hệ nội bộ.
    public func reachableParts() throws -> Set<PartName> {
        var seen: Set<PartName> = []
        var queue: [PartName] = [.root]
        while let p = queue.popLast() {
            let rels = try relationships(of: p)
            for r in rels.all {
                guard let t = rels.targetPart(r), !seen.contains(t), hasPart(t) else { continue }
                seen.insert(t)
                queue.append(t)
            }
        }
        return seen
    }

    /// Xóa các phần trong `candidates` không còn đạt được từ gốc (dùng sau khi xóa slide/sheet).
    @discardableResult
    public func removeUnreachable(among candidates: Set<PartName>) throws -> [PartName] {
        let reachable = try reachableParts()
        var out: [PartName] = []
        for p in candidates.sorted() where !reachable.contains(p) && hasPart(p) {
            removePart(p)
            out.append(p)
        }
        return out
    }

    /// Mọi phần đạt được từ `start` (không gồm `start`).
    public func partsReachable(from start: PartName) throws -> Set<PartName> {
        var seen: Set<PartName> = []
        var queue = [start]
        while let p = queue.popLast() {
            let rels = try relationships(of: p)
            for r in rels.all {
                guard let t = rels.targetPart(r), t != start, !seen.contains(t), hasPart(t) else { continue }
                seen.insert(t)
                queue.append(t)
            }
        }
        return seen
    }

    // MARK: Lưu

    /// Áp các thay đổi vào ZIP và trả về byte của gói mới.
    public func save() throws -> Data {
        flushChanges()
        return archive.serialize()
    }

    /// Đẩy mọi thay đổi đang chờ (quan hệ đã sửa, phần XML đã sửa, dữ liệu
    /// chờ, phần đã xóa, [Content_Types].xml) vào trạng thái `archive` —
    /// bước dùng chung của `save()` và `saveStreaming(to:)`.
    private func flushChanges() {
        for (source, rels) in relsCache where rels.isModified {
            let part = source.relationshipsPart
            if removed.contains(part) { continue }
            writeEntry(part, rels.document.serialized())
            rels.isModified = false
        }
        for part in modifiedXML.sorted() {
            guard let doc = xmlCache[part] else { continue }
            writeEntry(part, doc.serialized())
        }
        for (part, data) in pendingData.sorted(by: { $0.key < $1.key }) {
            writeEntry(part, data)
        }
        for part in removed {
            if let name = zipNameByKey[OPCPackage.key(part)] {
                archive.removeEntry(name)
                zipNameByKey[OPCPackage.key(part)] = nil
            }
        }
        if contentTypes.isModified {
            // Gói có sẵn: giữ đúng chỗ của [Content_Types].xml trong ZIP gốc. Chỉ gói mới dựng mới đưa nó lên đầu như Office.
            let isNew = zipNameByKey[OPCPackage.key(.contentTypes)] == nil
            writeEntry(.contentTypes, contentTypes.document.serialized())
            contentTypes.isModified = false
            if isNew { archive.moveEntry(PartName.contentTypes.zipName, to: 0) }
        }
        modifiedXML.removeAll()
        pendingData.removeAll()
        removed.removeAll()
    }

    private func writeEntry(_ part: PartName, _ data: Data) {
        let name = zipNameByKey[OPCPackage.key(part)] ?? part.zipName
        // Nội dung mới trùng hệt bản trong tệp gốc → giữ nguyên byte nén gốc (không nén lại).
        if let e = archive.entry(name), e.isPassthrough, e.uncompressedSize == data.count,
           e.crc32 == CRC32.checksum(data), (try? archive.contents(of: e)) == data {
            return
        }
        var effective = compression
        if case .deflate(.default) = compression, let limit = fastCompressionThreshold, data.count >= limit {
            effective = .deflate(.fast)
        }
        archive.setContents(data, for: name, compression: effective)
        zipNameByKey[OPCPackage.key(part)] = name
    }

    /// Khóa tra cứu: tên phần đã giải mã, không phân biệt hoa thường (gói cũ có thể ghi tên UTF-8 thô).
    static func key(_ part: PartName) -> String { part.value.lowercased() }

    /// Lưu an toàn: ghi tệp tạm, mở lại và kiểm tra hợp lệ, rồi mới thay tệp đích (nguyên tử).
    /// Nếu kiểm tra thất bại, tệp gốc không bị đụng tới.
    public func save(to url: URL, verify: Bool = true) throws {
        // Baseline phải tính TRƯỚC save() (save() sửa archive); với gói mở lười nó tính từ byte nguồn.
        let known = verify ? sourceIssues() : []
        let data = try save()
        if verify {
            let issues = PackageValidator.validate(data).filter { !known.contains($0) }
            guard issues.isEmpty else { throw PackageError.validationFailed(issues) }
        }
        try data.write(to: url, options: .atomic)
    }

    /// Vấn đề sẵn có của nguồn theo bộ kiểm chứng NHẸ (cho `saveStreaming`).
    /// Gói đã có baseline đầy đủ lúc mở thì dùng luôn baseline đó (tập cha).
    private func lightSourceIssues() -> Set<String> {
        if let s = sourceValidationIssues { return s }
        if let s = lightSourceIssuesCache { return s }
        var result: Set<String> = []
        if baselineDeferred, !archive.sourceData.isEmpty,
           let src = try? OPCPackage(archive: ZipArchive(data: archive.sourceData, limits: archive.limits), deferValidation: true) {
            result = Set(PackageValidator.validateLight(src))
        }
        lightSourceIssuesCache = result
        return result
    }

    /// Lưu TRUYỀN PHÁT (opt-in, gói L9 — issue #10): ghi từng mục ZIP thẳng
    /// xuống tệp tạm, không dựng toàn bộ byte của gói trong RAM và không
    /// parse lại DOM của các phần XML lớn khi kiểm chứng (xem
    /// `PackageValidator.validateLight`). Đỉnh RAM khi lưu tệp lớn thấp hơn
    /// hẳn `save(to:)`; nội dung tệp ra khớp từng byte với đường thường ở
    /// cùng một trạng thái gói. Hợp đồng an toàn giữ nguyên: tệp tạm →
    /// kiểm chứng → thay nguyên tử; kiểm chứng hỏng thì tệp gốc nguyên vẹn.
    /// Mặc định KHÔNG đổi: caller phải gọi tường minh hàm này.
    public func saveStreaming(to url: URL, verify: Bool = true) throws {
        // Baseline lỗi sẵn có của NGUỒN chỉ cần khi kết quả có lỗi cần lọc; kiểm gói nguồn giải nén toàn bộ các phần
        // (tệp 38 MB: ~0,9 s) nên tính LƯỜI. Chụp trước các thứ cần để tính sau (flush sửa archive).
        let cachedBaseline: Set<String>? = verify ? (sourceValidationIssues ?? lightSourceIssuesCache) : []
        let snapshot = (verify && cachedBaseline == nil && baselineDeferred) ? archive.sourceData : Data()
        let snapshotLimits = archive.limits
        flushChanges()
        let fm = FileManager.default
        let tmp = url.deletingLastPathComponent()
            .appendingPathComponent(".\(url.lastPathComponent).streaming-\(UUID().uuidString).tmp")
        do {
            guard fm.createFile(atPath: tmp.path, contents: nil) else {
                throw PackageError.validationFailed(["Không tạo được tệp tạm để lưu truyền phát: \(tmp.lastPathComponent)"])
            }
            let handle = try FileHandle(forWritingTo: tmp)
            let writer = ZipStreamingWriter(handle: handle)
            for e in archive.entries {
                try writer.writeEntry(e, compressed: archive.rawCompressedData(of: e))
            }
            try writer.finish(comment: archive.comment)
            try handle.close()
        } catch {
            try? fm.removeItem(at: tmp)
            throw error
        }
        if verify {
            let issues: [String]
            do {
                let check = try OPCPackage(contentsOf: tmp, deferValidation: true)
                let found = PackageValidator.validateLight(check)
                if found.isEmpty {
                    issues = []
                } else {
                    let known: Set<String>
                    if let cachedBaseline {
                        known = cachedBaseline
                    } else if !snapshot.isEmpty,
                              let src = try? OPCPackage(archive: ZipArchive(data: snapshot, limits: snapshotLimits), deferValidation: true) {
                        known = Set(PackageValidator.validateLight(src))
                    } else {
                        known = []
                    }
                    issues = found.filter { !known.contains($0) }
                }
            } catch {
                issues = ["Không mở được gói sau khi lưu: \(error)"]
            }
            guard issues.isEmpty else {
                try? fm.removeItem(at: tmp)
                throw PackageError.validationFailed(issues)
            }
        }
        // Thay nguyên tử bằng hoán đổi tên trong cùng thư mục (mỗi bước là
        // một rename): đích cũ được giữ làm bản dự phòng cho tới khi tệp mới
        // đã vào đúng chỗ, hỏng giữa chừng thì khôi phục lại.
        if fm.fileExists(atPath: url.path) {
            let backup = url.deletingLastPathComponent()
                .appendingPathComponent(".\(url.lastPathComponent).backup-\(UUID().uuidString).tmp")
            try fm.moveItem(at: url, to: backup)
            do {
                try fm.moveItem(at: tmp, to: url)
            } catch {
                try? fm.moveItem(at: backup, to: url)
                try? fm.removeItem(at: tmp)
                throw error
            }
            try? fm.removeItem(at: backup)
        } else {
            try fm.moveItem(at: tmp, to: url)
        }
    }
}
