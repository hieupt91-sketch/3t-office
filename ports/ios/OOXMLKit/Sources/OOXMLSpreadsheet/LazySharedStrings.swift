import Foundation
import OOXMLPackage

/// M2b giai đoạn A (issue #10, kế hoạch `docs/ios/M2B-PLAN-0611.md` §4.1):
/// bảng chuỗi chia sẻ lười — lúc mở chỉ quét 1 lượt byte thô của part
/// `xl/sharedStrings.xml` để dựng chỉ mục offset, không parse DOM `<sst>`,
/// không giữ toàn bộ chuỗi trong RAM.
///
/// - Mỗi mục là `(offset, length, rich)` ≈ 12 byte/mục (≈ 3,6 MB với
///   300.000 mục, thay cho ~160 MB của `SharedStrings` eager).
/// - Chuỗi chỉ được giải mã khi truy cập (`subscript` / `text(at:)`), qua
///   cache LRU trần 1.024 mục.
/// - `index(for:)` giữ ngữ nghĩa hiện tại (dùng lại nếu đã có, thêm mới ở
///   cuối). Tra cứu chuỗi chưa từng gặp quét tuyến tính toàn bộ `<sst>`
///   (xem kế hoạch §4.1 — chấp nhận khi số lần thêm ít; nếu đo bench thấy
///   sửa hàng loạt chậm hơn M2 quá 10% thì ghi thành rủi ro còn mở, không
///   lặng lẽ giữ lại bảng băm toàn bộ chuỗi).
/// - Chuỗi mới thêm vào **đuôi chờ** (`tail`); `serializedData()` ghi part
///   bằng byte thô gốc + các `<si>` mới, chỉ sửa 2 thuộc tính
///   `count`/`uniqueCount` trên thẻ mở `<sst>`.
///
/// Giả định: nội dung `<t>` đã escape XML nên chuỗi byte `<si` không xuất hiện trong text.
/// Hỗ trợ: tiền tố namespace tùy ý (`<x:sst>`, `<x:si>`… như tệp do OpenXML SDK .NET ghi; phần tử con dùng cùng tiền tố
/// với `<sst>`), BOM đầu tệp, và `<sst …/>` tự đóng (bảng rỗng — Excel ghi như vậy khi tệp không có chuỗi chia sẻ).
public final class LazySharedStrings {

    public enum InitError: Error {
        case missingSST
        case unterminatedSI
    }

    /// Một mục `<si>` trong part gốc.
    public struct Entry {
        /// Byte bắt đầu của `<si` trong part gốc.
        public let offset: Int
        /// Độ dài byte từ `<si` tới hết `</si>` (hoặc `/>` với `<si/>`).
        public let length: Int
        /// Có chứa `<r>` (rich text) hay không — xác định lúc quét.
        public let rich: Bool
    }

    private let raw: [UInt8]
    private let sstStart: Int
    private let sstOpenEnd: Int
    private let sstCloseStart: Int
    /// `<sst …/>` tự đóng (không có thẻ đóng): bảng rỗng.
    private let selfClosing: Bool
    /// Tiền tố của `<sst>` kèm dấu ":" (rỗng nếu không có), và dạng không có ":" để khai báo `xmlns:` khi bọc.
    private let prefix: String
    private let prefixName: String
    private let namespaceURI: String
    private let entries: [Entry]
    private let baseCount: Int
    private let baseUnique: Int

    /// Số lần `index(for:)` đã gọi — `count` tăng 1 mỗi lần gọi, giống
    /// `SharedStrings.bumpCount()` (kể cả khi chuỗi đã có).
    private var bumpCalls = 0
    /// Chuỗi đã tra hoặc đã thêm → chỉ số của nó (chỉ các chuỗi từng được hỏi, không phải cả bảng).
    private var seen: [String: Int] = [:]
    /// Chỉ mục băm của bảng gốc, dựng ở lần tra trượt đầu tiên: băm chuỗi → chỉ số ĐẦU TIÊN có băm đó.
    /// Chỉ giữ số (≈ 12 byte/mục), không giữ chuỗi.
    private var hashFirst: [Int: Int32]?
    /// Các chỉ số còn lại có cùng băm (chuỗi lặp hoặc va chạm băm), tăng dần.
    private var hashMore: [Int: [Int32]] = [:]
    /// XML `<si>...</si>` của các chuỗi mới thêm (đuôi chờ).
    private var tailXML: [String] = []
    private var tailTexts: [String] = []

    /// Cache LRU các chuỗi đã giải mã qua `subscript` (trần 1.024 mục).
    private var cache: [Int: String] = [:]
    private var cacheOrder: [Int] = []
    private let cacheCap = 1_024

    /// Số mục đã giải mã (chỉ để test quan sát tính lười).
    var decodedCount = 0

    // MARK: - Khởi tạo (quét 1 lượt byte thô)

    public init(data: Data) throws {
        let bytes = [UInt8](data)
        self.raw = bytes
        // Tiền tố của `<sst>`: tìm thẻ mở có tên cục bộ `sst` (`<sst`, `<x:sst`), bỏ qua khai báo XML/chú thích.
        guard let (start, pfx) = LazySharedStrings.findSSTOpen(in: bytes) else { throw InitError.missingSST }
        prefix = pfx
        prefixName = pfx.isEmpty ? "" : String(pfx.dropLast())
        guard let openEnd = LazySharedStrings.findTagEnd(in: bytes, from: start) else { throw InitError.missingSST }
        sstStart = start
        sstOpenEnd = openEnd
        let selfClose = openEnd > start && bytes[openEnd - 1] == 0x2F // `<sst …/>`
        selfClosing = selfClose
        let closeNeedle = Array("</\(pfx)sst>".utf8)
        let closeStart: Int
        if selfClose {
            closeStart = openEnd + 1
        } else if let c = LazySharedStrings.findLast(closeNeedle, in: bytes) {
            closeStart = c
        } else {
            throw InitError.missingSST
        }
        sstCloseStart = closeStart

        let tag = String(bytes: bytes[start...openEnd], encoding: .utf8) ?? ""
        namespaceURI = (pfx.isEmpty ? LazySharedStrings.attribute(tag, name: "xmlns")
                                    : LazySharedStrings.attribute(tag, name: "xmlns:" + String(pfx.dropLast())))
            ?? NS.s.primaryURI
        let parsedCount = LazySharedStrings.attribute(tag, name: "count").flatMap(Int.init)
        let parsedUnique = LazySharedStrings.attribute(tag, name: "uniqueCount").flatMap(Int.init)

        var found: [Entry] = []
        let siOpen = Array("<\(pfx)si".utf8)
        let siClose = Array("</\(pfx)si>".utf8)
        var pos = openEnd + 1
        while !selfClose, pos < closeStart {
            guard let si = LazySharedStrings.find(siOpen, in: bytes, from: pos, boundaryAfter: true),
                  si < closeStart else { break }
            if si + siOpen.count < bytes.count, bytes[si + siOpen.count] == 0x2F { // <si/>
                guard si + siOpen.count + 1 < bytes.count, bytes[si + siOpen.count + 1] == 0x3E else {
                    throw InitError.unterminatedSI
                }
                found.append(Entry(offset: si, length: siOpen.count + 2, rich: false))
                pos = si + siOpen.count + 2
                continue
            }
            guard let gt = LazySharedStrings.findByte(0x3E, in: bytes, from: si),
                  let close = LazySharedStrings.find(siClose, in: bytes, from: gt) else {
                throw InitError.unterminatedSI
            }
            let rich = LazySharedStrings.containsRichRun(in: bytes, prefix: Array(pfx.utf8), from: gt + 1, to: close)
            found.append(Entry(offset: si, length: close + siClose.count - si, rich: rich))
            pos = close + siClose.count
        }
        entries = found
        baseCount = parsedCount ?? found.count
        baseUnique = parsedUnique ?? found.count
    }

    // MARK: - Thuộc tính

    /// Số mục `<si>` trong part gốc.
    public var entryCount: Int { entries.count }

    /// Tổng số tham chiếu (thuộc tính `count` + số lần `index(for:)` đã gọi).
    public var count: Int { baseCount + bumpCalls }

    /// Số chuỗi duy nhất (thuộc tính `uniqueCount` + số chuỗi mới đã thêm).
    public var uniqueCount: Int { baseUnique + tailTexts.count }

    /// Có thay đổi chưa ghi ra không: chuỗi mới đã thêm (`tail`) hoặc
    /// `count` đã tăng do `index(for:)` được gọi. Đọc thuần không làm bẩn.
    /// `Workbook` dùng cờ này để quyết định có đẩy `serializedData()` vào
    /// gói khi lưu hay không (không bẩn → giữ nguyên byte nén gốc).
    var hasUnwrittenChanges: Bool { !tailXML.isEmpty || bumpCalls > 0 }

    // MARK: - Đọc lười

    /// Văn bản của mục thứ `index` (`nil` ngoài phạm vi). Chỉ giải mã khi
    /// truy cập; lần truy cập sau dùng cache LRU.
    public func text(at index: Int) -> String? {
        guard index >= 0 else { return nil }
        if index < entries.count {
            if let hit = cache[index] {
                touchCache(index)
                return hit
            }
            let e = entries[index]
            let slice = Data(raw[e.offset ..< e.offset + e.length])
            let nsDecl = prefix.isEmpty ? "xmlns=\"\(namespaceURI)\"" : "xmlns:\(prefixName)=\"\(namespaceURI)\""
            let wrapped = Data("<\(prefix)sst \(nsDecl)>".utf8)
                + slice + Data("</\(prefix)sst>".utf8)
            guard let doc = try? XDocument(data: wrapped),
                  let si = doc.root.children(NS.s, "si").first else { return nil }
            let t = SharedStrings.text(of: si)
            decodedCount += 1
            storeCache(index: index, text: t)
            return t
        }
        let ti = index - entries.count
        guard ti < tailTexts.count else { return nil }
        return tailTexts[ti]
    }

    public subscript(index: Int) -> String? { text(at: index) }

    public func isRichText(_ index: Int) -> Bool {
        guard index >= 0 else { return false }
        if index < entries.count { return entries[index].rich }
        return false
    }

    // MARK: - Thêm / tra cứu

    /// Chỉ số của chuỗi thuần (dùng lại nếu đã có, ngược lại thêm mới ở
    /// cuối). Tăng `count` 1 mỗi lần gọi, giống `SharedStrings`.
    public func index(for text: String) -> Int {
        bumpCalls += 1
        if let i = seen[text] { return i }
        if hashFirst == nil { buildHashIndex() }
        let h = text.hashValue
        if let first = hashFirst?[h] {
            // Ứng viên theo thứ tự tăng dần: trả mục ĐẦU TIÊN có văn bản bằng (như bản quét tuyến tính cũ).
            for candidate in [first] + (hashMore[h] ?? []) where entryText(Int(candidate)) == text {
                seen[text] = Int(candidate)
                return Int(candidate)
            }
        }
        let escaped = SharedStrings.escape(text)
        let preserve = text.first?.isWhitespace == true
            || text.last?.isWhitespace == true || text.contains("\n")
        let tOpen = preserve ? "<\(prefix)t xml:space=\"preserve\">" : "<\(prefix)t>"
        tailXML.append("<\(prefix)si>\(tOpen)\(LazySharedStrings.xmlEscape(escaped))</\(prefix)t></\(prefix)si>")
        tailTexts.append(text)
        let i = entries.count + tailTexts.count - 1
        seen[text] = i
        return i
    }

    /// Văn bản của mục gốc thứ `i` cho việc tra cứu: đường nhanh cho mục dạng thuần, ngược lại giải mã đầy đủ.
    private func entryText(_ i: Int) -> String? {
        fastText(i) ?? text(at: i)
    }

    /// Dựng chỉ mục băm cho mọi mục gốc trong một lượt. `String.hashValue` tính trên dạng chuẩn hóa nên hai
    /// chuỗi bằng nhau theo `==` (kể cả khác dạng tổ hợp Unicode) luôn cùng băm.
    private func buildHashIndex() {
        var first: [Int: Int32] = [:]
        first.reserveCapacity(entries.count)
        for i in 0..<entries.count {
            guard let t = entryText(i) else { continue }
            let h = t.hashValue
            if first[h] == nil { first[h] = Int32(i) } else { hashMore[h, default: []].append(Int32(i)) }
        }
        hashFirst = first
    }

    /// Đường nhanh: mục có đúng dạng `<si><t>RAW</t></si>` (hoặc `<t xml:space="preserve">`) mà RAW không chứa
    /// thứ gì cần giải mã (`<`, `&`, CR, chuỗi thoát `_x…`) và không có khoảng trắng ở hai đầu, tab hay xuống
    /// dòng — khi đó văn bản chính là RAW, khỏi parse XML. Mọi dạng khác trả `nil` để đi đường giải mã đầy đủ.
    func fastText(_ i: Int) -> String? {
        guard i >= 0, i < entries.count else { return nil }
        let e = entries[i]
        let end = e.offset + e.length
        let p = prefix
        let prefixes: [[UInt8]] = [Array("<\(p)si><\(p)t>".utf8), Array("<\(p)si><\(p)t xml:space=\"preserve\">".utf8)]
        let suffix = Array("</\(p)t></\(p)si>".utf8)
        guard e.length > suffix.count, raw[(end - suffix.count)..<end].elementsEqual(suffix) else { return nil }
        for prefix in prefixes where e.length >= prefix.count + suffix.count
            && raw[e.offset..<(e.offset + prefix.count)].elementsEqual(prefix) {
            let from = e.offset + prefix.count, to = end - suffix.count
            guard from < to else { return nil }
            func isSpace(_ c: UInt8) -> Bool { c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D }
            if isSpace(raw[from]) || isSpace(raw[to - 1]) { return nil }
            var k = from
            while k < to {
                let c = raw[k]
                if c == 0x3C || c == 0x26 || c == 0x0D || c == 0x0A || c == 0x09 { return nil }
                if c == 0x5F, k + 1 < to, raw[k + 1] == 0x78 { return nil } // "_x"
                k += 1
            }
            return String(decoding: raw[from..<to], as: UTF8.self)
        }
        return nil
    }

    // MARK: - Ghi ra

    /// Byte của part: byte thô gốc (giữ nguyên mọi thứ chưa đụng) + các
    /// `<si>` mới chèn trước `</sst>`, thẻ mở `<sst>` sửa `count` /
    /// `uniqueCount`. Khi chưa thêm chuỗi nào, trả đúng byte gốc.
    public func serializedData() -> Data {
        if tailXML.isEmpty, bumpCalls == 0,
           count == baseCount, uniqueCount == baseUnique {
            return Data(raw)
        }
        var tag = String(bytes: raw[sstStart...sstOpenEnd], encoding: .utf8) ?? ""
        if selfClosing {
            // `<sst …/>` → `<sst …>` rồi thêm `<si>` và thẻ đóng.
            tag = String(tag.dropLast(2)).trimmingCharacters(in: .whitespacesAndNewlines) + ">"
        }
        tag = LazySharedStrings.patchAttribute(tag, name: "uniqueCount",
                                               value: String(uniqueCount))
        tag = LazySharedStrings.patchAttribute(tag, name: "count",
                                               value: String(count))
        var out = Data()
        out.append(contentsOf: raw[0..<sstStart])
        out.append(contentsOf: tag.utf8)
        if selfClosing {
            for xml in tailXML { out.append(contentsOf: xml.utf8) }
            out.append(contentsOf: "</\(prefix)sst>".utf8)
            out.append(contentsOf: raw[(sstOpenEnd + 1)...])
        } else {
            out.append(contentsOf: raw[(sstOpenEnd + 1)..<sstCloseStart])
            for xml in tailXML { out.append(contentsOf: xml.utf8) }
            out.append(contentsOf: raw[sstCloseStart...])
        }
        return out
    }

    // MARK: - Hỗ trợ nội bộ

    private func storeCache(index: Int, text: String) {
        cache[index] = text
        cacheOrder.append(index)
        while cacheOrder.count > cacheCap {
            let old = cacheOrder.removeFirst()
            cache.removeValue(forKey: old)
        }
    }

    private func touchCache(_ index: Int) {
        if let i = cacheOrder.firstIndex(of: index) {
            cacheOrder.remove(at: i)
            cacheOrder.append(index)
        }
    }

    /// Tìm needle từ `from`; `boundaryAfter` yêu cầu byte sau needle là
    /// `>`, khoảng trắng, `/` (để `<si` không khớp `<sin>`...).
    private static func find(_ needle: [UInt8], in bytes: [UInt8], from: Int,
                             boundaryAfter: Bool = false) -> Int? {
        guard !needle.isEmpty, from <= bytes.count - needle.count else { return nil }
        var i = from
        while i <= bytes.count - needle.count {
            if bytes[i] == needle[0], bytes[i..<i + needle.count].elementsEqual(needle) {
                if boundaryAfter {
                    let after = i + needle.count
                    if after >= bytes.count { return i }
                    switch bytes[after] {
                    case 0x3E, 0x20, 0x09, 0x0A, 0x0D, 0x2F: return i
                    default: break
                    }
                } else {
                    return i
                }
            }
            i += 1
        }
        return nil
    }

    private static func findLast(_ needle: [UInt8], in bytes: [UInt8]) -> Int? {
        guard !needle.isEmpty, bytes.count >= needle.count else { return nil }
        var i = bytes.count - needle.count
        while i >= 0 {
            if bytes[i..<i + needle.count].elementsEqual(needle) { return i }
            i -= 1
        }
        return nil
    }

    private static func findByte(_ b: UInt8, in bytes: [UInt8], from: Int) -> Int? {
        var i = from
        while i < bytes.count {
            if bytes[i] == b { return i }
            i += 1
        }
        return nil
    }

    /// Có `<r` (+ biên) trong khoảng — `<rPh` / `<rPr` bị loại vì byte sau
    /// `<r` là `P`, không phải biên.
    private static func containsRichRun(in bytes: [UInt8], prefix: [UInt8], from: Int, to: Int) -> Bool {
        let needle = [0x3C] + prefix + [0x72] // `<r` hoặc `<x:r`
        var i = from
        while i + needle.count <= to {
            if bytes[i] == 0x3C, bytes[i..<i + needle.count].elementsEqual(needle) {
                let after = i + needle.count
                if after >= to { return true }
                switch bytes[after] {
                case 0x3E, 0x20, 0x09, 0x0A, 0x0D, 0x2F: return true
                default: break
                }
            }
            i += 1
        }
        return false
    }

    /// Thẻ mở của phần tử gốc `sst` (tên cục bộ `sst`, có thể có tiền tố): trả (vị trí `<`, tiền tố kèm ":").
    private static func findSSTOpen(in bytes: [UInt8]) -> (Int, String)? {
        var i = 0
        while i < bytes.count {
            guard let lt = findByte(0x3C, in: bytes, from: i) else { return nil }
            if lt + 1 < bytes.count, bytes[lt + 1] == 0x3F || bytes[lt + 1] == 0x21 { // <? hoặc <!
                guard let gt = findByte(0x3E, in: bytes, from: lt) else { return nil }
                i = gt + 1
                continue
            }
            var e = lt + 1
            while e < bytes.count, !(bytes[e] == 0x20 || bytes[e] == 0x09 || bytes[e] == 0x0A || bytes[e] == 0x0D
                                    || bytes[e] == 0x3E || bytes[e] == 0x2F) { e += 1 }
            let name = String(decoding: bytes[(lt + 1)..<e], as: UTF8.self)
            if name == "sst" { return (lt, "") }
            if name.hasSuffix(":sst") { return (lt, String(name.dropLast(3))) }
            return nil // phần tử gốc khác
        }
        return nil
    }

    /// `>` kết thúc thẻ bắt đầu tại `from` (bỏ qua `>` trong giá trị thuộc tính).
    private static func findTagEnd(in bytes: [UInt8], from: Int) -> Int? {
        var i = from
        var quote: UInt8 = 0
        while i < bytes.count {
            let c = bytes[i]
            if quote != 0 { if c == quote { quote = 0 } } else if c == 0x22 || c == 0x27 { quote = c } else if c == 0x3E { return i }
            i += 1
        }
        return nil
    }

    /// Giá trị thuộc tính `name="..."` trong thẻ (chuỗi đã lấy ra); `nil`
    /// nếu không có. Tìm `name` trước rồi `uniqueCount` để tránh nhầm
    /// `count` nằm trong `uniqueCount`.
    private static func attribute(_ tag: String, name: String) -> String? {
        let key = name + "=\""
        guard let r = tag.range(of: key) else { return nil }
        let rest = tag[r.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        return String(rest[..<end])
    }

    /// Thay giá trị thuộc tính, hoặc chèn mới ngay trước `>` cuối thẻ.
    private static func patchAttribute(_ tag: String, name: String, value: String) -> String {
        let key = name + "=\""
        if let r = tag.range(of: key) {
            let rest = tag[r.upperBound...]
            if let end = rest.firstIndex(of: "\"") {
                return String(tag[..<r.upperBound]) + value + String(tag[end...])
            }
        }
        guard let gt = tag.lastIndex(of: ">") else { return tag }
        return String(tag[..<gt]) + " \(name)=\"\(value)\"" + String(tag[gt...])
    }

    /// Escape XML cho nội dung `<t>` (sau `SharedStrings.escape`).
    private static func xmlEscape(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        for c in s {
            switch c {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            default: out.append(c)
            }
        }
        return out
    }
}
