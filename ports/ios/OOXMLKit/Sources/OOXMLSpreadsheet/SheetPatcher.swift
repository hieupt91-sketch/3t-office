import Foundation
import OOXMLPackage

public enum SheetPatchError: Error, Equatable, CustomStringConvertible {
    /// Trường hợp đường vá không xử lý: người gọi dùng `Worksheet` (đường DOM) thay thế. Chưa có gì bị sửa.
    case unsupported(String)
    case alreadyCommitted

    public var description: String {
        switch self {
        case .unsupported(let why): return "Đường vá sheet không hỗ trợ trường hợp này (\(why)); dùng Worksheet"
        case .alreadyCommitted: return "SheetPatcher đã ghi xong; tạo bộ vá mới để sửa tiếp"
        }
    }
}

/// Ghi giá trị vào ô của một trang tính LỚN mà không dựng DOM cho cả sheet.
///
/// `Worksheet.setValue` cần cây XML của toàn bộ `sheetN.xml` (sheet ~100.000 hàng: hàng trăm MB). Bộ vá
/// này chỉ parse những hàng bị sửa, ghi ô bằng CHÍNH các hàm của `Worksheet` (`insertNewCell`, `write`,
/// `updateDimension`), rồi ghép kết quả vào byte gốc; mọi hàng khác giữ nguyên từng byte.
///
/// Phạm vi: đặt giá trị (số/chuỗi/bool/lỗi/rỗng), đặt công thức (kèm giá trị đệm) và đặt chỉ số định dạng cho ô.
/// Những trường hợp cần hiểu biết toàn sheet thì từ chối bằng `SheetPatchError.unsupported` trước khi sửa bất cứ
/// gì, để người gọi rơi về đường DOM: ô đích là ô CHỦ của công thức chia sẻ (ô con thì vá được), sheet có công thức
/// mảng/bảng dữ liệu, số hàng/ô ngầm định, hàng không tăng dần, `<sheetData/>` tự đóng, hoặc sheet đang được giữ
/// ở dạng DOM. Ô đích đang có công thức THƯỜNG thì ghi đè được (như `Worksheet`), kèm hủy `calcChain`.
public final class SheetPatcher {
    public let workbook: Workbook
    public let part: PartName

    private let reader: SheetRowReader
    private enum Content {
        case value(CellValue)
        case formula(String, cached: CellValue)
    }
    /// Lần ghi đã xếp cho một ô. Gộp tuần tự như gọi `Worksheet` lần lượt: nội dung lần sau thắng, chỉ số định dạng
    /// lần sau thắng, và ghi nội dung không đụng định dạng đã đặt.
    private struct CellEdit {
        var content: Content?
        var style: Int?
    }
    private var edits: [CellReference: CellEdit] = [:]
    /// Vùng cần xóa nội dung (áp SAU mọi lần ghi, như delta của `xlsx.save`). Ô vẫn giữ định dạng.
    private var clearedRanges: [CellRange] = []
    private var committed = false
    /// Số hàng dựng DOM cùng lúc khi chỉ xóa: xóa cả trăm nghìn hàng vẫn chỉ giữ một lượt này trong RAM.
    static let clearBatchRows = 256

    init(workbook: Workbook, part: PartName) throws {
        self.workbook = workbook
        self.part = part
        if workbook.isWorksheetLoaded(part) || workbook.package.isXMLLoaded(part) {
            throw SheetPatchError.unsupported("sheet đang được giữ ở dạng DOM")
        }
        reader = try SheetRowReader(workbook: workbook, part: part)
        if reader.sheetDataSelfClosing { throw SheetPatchError.unsupported("sheetData tự đóng") }
        if !reader.ascending { throw SheetPatchError.unsupported("hàng không tăng dần") }
        if reader.hasImplicitRowNumbers { throw SheetPatchError.unsupported("số hàng ngầm định") }
        arrayRanges = try arrayFormulaRanges()
    }

    /// Vùng của các công thức mảng/bảng dữ liệu trong sheet: ô nằm trong vùng này không vá được (cần hiểu cả nhóm);
    /// ô ngoài vùng vá bình thường dù sheet có công thức mảng ở nơi khác.
    private var arrayRanges: [CellRange] = []
    private func touchesArray(_ ref: CellReference) -> Bool { arrayRanges.contains { $0.contains(ref) } }

    /// Xếp hàng một lần ghi giá trị (ghi đè lần xếp trước cho cùng ô). Chưa sửa gì cho tới `commit()`.
    public func setValue(_ value: CellValue, at ref: CellReference) throws {
        guard !committed else { throw SheetPatchError.alreadyCommitted }
        if case .string(let s) = value, s.count > 32_767 { throw SpreadsheetError.stringTooLong(s.count) }
        edits[ref, default: CellEdit()].content = .value(value)
    }

    /// Xếp hàng ghi công thức (có hay không có "=" ở đầu đều được) kèm giá trị đệm, như `Worksheet.setFormula`.
    public func setFormula(_ formula: String, cachedValue: CellValue = .empty, at ref: CellReference) throws {
        guard !committed else { throw SheetPatchError.alreadyCommitted }
        if case .string(let s) = cachedValue, s.count > 32_767 { throw SpreadsheetError.stringTooLong(s.count) }
        let text = FormulaRewriter.fileText(of: formula)
        edits[ref, default: CellEdit()].content = .formula(text, cached: cachedValue)
    }

    public func setFormula(_ formula: String, cachedValue: CellValue = .empty, at a1: String) throws {
        guard let ref = CellReference(a1) else { throw SpreadsheetError.invalidReference(a1) }
        try setFormula(formula, cachedValue: cachedValue, at: ref)
    }

    /// Xếp hàng đặt chỉ số định dạng (0 = bỏ thuộc tính), như `Worksheet.setStyleIndex`. Không kiểm chỉ số có
    /// tồn tại trong styles hay không (đường DOM cũng không kiểm ở mức này).
    public func setStyleIndex(_ index: Int, at ref: CellReference) throws {
        guard !committed else { throw SheetPatchError.alreadyCommitted }
        edits[ref, default: CellEdit()].style = index
    }

    public func setStyleIndex(_ index: Int, at a1: String) throws {
        guard let ref = CellReference(a1) else { throw SpreadsheetError.invalidReference(a1) }
        try setStyleIndex(index, at: ref)
    }

    public func setValue(_ value: CellValue, at a1: String) throws {
        guard let ref = CellReference(a1) else { throw SpreadsheetError.invalidReference(a1) }
        try setValue(value, at: ref)
    }

    /// Xếp hàng một lần xóa nội dung ô trong vùng (như `Worksheet.clear` cho từng ô có sẵn: bỏ giá trị và công
    /// thức, giữ định dạng, ô trống không có định dạng thì bị gỡ). Áp sau mọi lần ghi khi `commit()`.
    public func clear(range: CellRange) {
        clearedRanges.append(range)
    }

    private func isCleared(_ ref: CellReference) -> Bool {
        clearedRanges.contains { $0.contains(ref) }
    }

    /// Áp mọi lần ghi đã xếp vào byte của sheet. Ném `unsupported` thì gói chưa bị đổi.
    public func commit() throws {
        guard !committed else { throw SheetPatchError.alreadyCommitted }
        guard !edits.isEmpty || !clearedRanges.isEmpty else { committed = true; return }

        for ref in edits.keys where touchesArray(ref) {
            throw SheetPatchError.unsupported("ô \(ref.a1) nằm trong vùng công thức mảng/bảng dữ liệu")
        }
        for range in clearedRanges where arrayRanges.contains(where: { $0.intersects(range) }) {
            throw SheetPatchError.unsupported("vùng xóa \(range) chạm vùng công thức mảng/bảng dữ liệu")
        }

        // Hàng hiện có nằm trong các vùng xóa (chỉ hàng đã có trong tệp; hàng chưa có thì không có gì để xóa).
        var clearRows = Set<Int>()
        for range in clearedRanges {
            var index = reader.lowerBound(range.start.row)
            while index < reader.rowCount, reader.rowNumbers[index] <= range.end.row {
                clearRows.insert(index)
                index += 1
            }
        }
        let byRow = Dictionary(grouping: edits.keys, by: \.row)
        // Hàng cuối đi đường thường khi có hàng mới nối sau nó; hàng vừa ghi vừa xóa cũng vậy.
        let lastRow = reader.rowCount > 0 ? reader.rowNumbers[reader.rowCount - 1] : 0
        let appendsRows = byRow.keys.contains { $0 > lastRow }
        let clearOnly = clearRows.filter { index in
            byRow[reader.rowNumbers[index]] == nil && !(appendsRows && index == reader.rowCount - 1)
        }.sorted()
        let cleared = try clearedSegments(clearOnly)

        // Giai đoạn 1: dựng DOM nhỏ cho từng hàng bị đụng và kiểm mọi điều kiện, CHƯA sửa gì.
        var patches: [RowPatch] = []
        var appended: [Int] = [] // hàng mới lớn hơn mọi hàng hiện có
        for r in byRow.keys.sorted() {
            let index = reader.lowerBound(r)
            if index < reader.rowCount, reader.rowNumbers[index] == r {
                patches.append(try existingRowPatch(index: index))
            } else if index < reader.rowCount {
                let at = reader.rowStarts[index]
                patches.append(try newRowPatch(rows: [r], bytes: at..<at, after: nil))
            } else {
                appended.append(r)
            }
        }
        if !appended.isEmpty {
            if reader.rowCount == 0 {
                let at = reader.sheetDataOpenEnd
                patches.append(try newRowPatch(rows: appended, bytes: at..<at, after: nil))
            } else {
                // Hàng mới nối ngay sau phần tử hàng cuối (như Worksheet.rowElement): đi qua DOM nhỏ của hàng cuối.
                let last = reader.rowCount - 1
                if let i = patches.firstIndex(where: { $0.index == last }) {
                    try addRows(appended, to: &patches[i])
                } else {
                    var patch = try existingRowPatch(index: last)
                    try addRows(appended, to: &patch)
                    patches.append(patch)
                }
            }
        }
        // Công thức hiện có trong ô đích: chia sẻ/mảng/bảng dữ liệu cần hiểu cả nhóm ⇒ từ chối; công thức thường
        // thì bị ghi đè (nếu có ghi nội dung) và phải hủy calcChain như đường DOM.
        var dropsOrAddsFormula = cleared.droppedFormula
        for patch in patches {
            for (_, row) in patch.rows {
                if try checkFormulas(in: row) { dropsOrAddsFormula = true }
            }
        }
        for edit in edits.values {
            if case .formula = edit.content { dropsOrAddsFormula = true }
        }
        let head = try patchedHead()
        var didClear = cleared.didClear

        // Giai đoạn 2: ghi giá trị bằng các hàm dùng chung với Worksheet.
        for patch in patches {
            let root = patch.document.root
            let q: (String) -> String = { root.qualifiedName($0, in: NS.s).name }
            for (r, row) in patch.rows {
                for ref in (byRow[r] ?? []).sorted() {
                    guard let edit = edits[ref] else { continue }
                    let existing = row.children(NS.s, "c").first { $0.attribute("r").flatMap(CellReference.init) == ref }
                    let c = existing ?? Worksheet.insertNewCell(ref, into: row, name: q("c"))
                    switch edit.content {
                    case .value(let value)?:
                        try Worksheet.write(value, formula: nil, into: c, workbook: workbook, q: q)
                    case .formula(let text, let cached)?:
                        try Worksheet.write(cached, formula: text, into: c, workbook: workbook, q: q)
                    case nil: break
                    }
                    if let style = edit.style {
                        if style == 0 { c.removeAttribute("s") } else { Worksheet.setAttributeAfterR(c, "s", String(style)) }
                    }
                }
                // Xóa sau khi ghi (cùng thứ tự với đường DOM): ô trong vùng xóa mất giá trị và công thức, giữ định dạng.
                if try clearCells(in: row, q: q) { didClear = true }
            }
        }

        // Giai đoạn 3: ghép byte gốc + các đoạn đã sửa.
        var out = Data(capacity: reader.data.count + 4096)
        out.append(slice(0..<reader.rootOpenEnd))
        out.append(head)
        var cursor = reader.sheetDataOpenStart
        let segments = cleared.segments + patches.map { ($0.bytes, XElement.serializedFragment($0.sheetData.children)) }
        for (bytes, data) in segments.sorted(by: { ($0.bytes.lowerBound, $0.bytes.isEmpty ? 0 : 1) < ($1.bytes.lowerBound, $1.bytes.isEmpty ? 0 : 1) }) {
            out.append(slice(cursor..<bytes.lowerBound))
            out.append(data)
            cursor = bytes.upperBound
        }
        out.append(slice(cursor..<reader.data.count))

        workbook.package.setData(out, for: part)
        if dropsOrAddsFormula { workbook.invalidateCalcChain() }
        if didClear || edits.values.contains(where: { $0.content != nil }) { workbook.requestRecalculation() }
        committed = true
    }

    // MARK: Nội bộ

    private typealias Segment = (bytes: Range<Int>, data: Data)

    /// Kiểm công thức hiện có trong các ô đích của hàng. Trả true nếu có công thức bị bỏ; ném `unsupported` nếu ô thuộc
    /// nhóm công thức mà đường vá không hiểu.
    private func checkFormulas(in row: XElement) throws -> Bool {
        var dropped = false
        for c in row.children(NS.s, "c") {
            guard let ref = c.attribute("r").flatMap(CellReference.init) else {
                throw SheetPatchError.unsupported("ô không ghi địa chỉ")
            }
            let cleared = isCleared(ref)
            guard edits[ref] != nil || cleared, let f = c.firstChild(NS.s, "f") else { continue }
            if let type = f.attribute("t"), type != "normal" {
                // Ô CON của nhóm công thức chia sẻ (`<f t="shared" si="N"/>`, không `ref`, không chữ): ghi đè hoặc xóa
                // nó chỉ cần bỏ `<f>` của chính ô đó — ô chủ và các ô con khác không đổi, Excel vẫn đọc nhóm bình
                // thường (kết quả ô giống đường DOM, vốn bung cả nhóm thành công thức thường). Ô CHỦ (có `ref`/chữ)
                // cần chọn ô chủ mới và dịch lại công thức ⇒ để đường DOM.
                let isSharedChild = type == "shared" && f.attribute("ref") == nil
                    && f.textContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                guard isSharedChild else {
                    throw SheetPatchError.unsupported("ô \(ref.a1) thuộc công thức \(type)")
                }
            }
            if cleared || edits[ref]?.content != nil { dropped = true }
        }
        return dropped
    }

    /// Xóa nội dung các ô của hàng nằm trong vùng xóa: mất giá trị và công thức, giữ định dạng. Trả true nếu có ô bị chạm.
    private func clearCells(in row: XElement, q: (String) -> String) throws -> Bool {
        guard !clearedRanges.isEmpty else { return false }
        var touched = false
        for c in row.children(NS.s, "c") {
            guard let ref = c.attribute("r").flatMap(CellReference.init), isCleared(ref) else { continue }
            try Worksheet.write(.empty, formula: nil, into: c, workbook: workbook, q: q)
            let style = c.attribute("s")
            if (style == nil || style == "0") && c.elements.isEmpty
                && c.attributes.allSatisfy({ $0.name == "r" || $0.name == "s" }) {
                c.removeFromParent()
            }
            touched = true
        }
        return touched
    }

    /// Xử lý các hàng CHỈ bị xóa (chỉ số hàng hiện có, tăng dần) theo từng lượt nhỏ: dựng DOM, kiểm, xóa, rồi chỉ giữ byte kết
    /// quả. Không đụng gì tới gói nên ném `unsupported` giữa chừng vẫn an toàn. Lượt không có ô nào bị chạm giữ byte gốc.
    private func clearedSegments(_ indices: [Int]) throws -> (segments: [Segment], didClear: Bool, droppedFormula: Bool) {
        var result: (segments: [Segment], didClear: Bool, droppedFormula: Bool) = ([], false, false)
        var i = 0
        while i < indices.count {
            var run = indices[i]..<(indices[i] + 1)
            i += 1
            while i < indices.count, indices[i] == run.upperBound, run.count < SheetPatcher.clearBatchRows {
                run = run.lowerBound..<(run.upperBound + 1)
                i += 1
            }
            let bytes = reader.byteRange(of: run)
            let mini = try miniDocument(bytes: bytes)
            let rows = mini.sheetData.elements
            guard rows.count == run.count, rows.allSatisfy({ $0.is(NS.s, "row") && $0.attribute("r") != nil }) else {
                throw SheetPatchError.unsupported("hàng \(reader.rowNumbers[run.lowerBound]) có cấu trúc lạ")
            }
            let root = mini.document.root
            let q: (String) -> String = { root.qualifiedName($0, in: NS.s).name }
            var touched = false
            for row in rows {
                if try checkFormulas(in: row) { result.droppedFormula = true }
                if try clearCells(in: row, q: q) { touched = true }
            }
            if touched {
                result.segments.append((bytes, XElement.serializedFragment(mini.sheetData.children)))
                result.didClear = true
            }
        }
        return result
    }

    private struct RowPatch {
        let index: Int? // chỉ số hàng hiện có trong chỉ mục (nil = chỉ gồm hàng mới)
        let bytes: Range<Int> // khoảng byte gốc bị thay (rỗng = chèn)
        let document: XDocument
        let sheetData: XElement
        var rows: [(number: Int, element: XElement)]
    }

    private func miniDocument(bytes: Range<Int>) throws -> (document: XDocument, sheetData: XElement) {
        let parsed = try reader.parse(bytes: bytes)
        guard let sd = parsed.document.root.firstChild(NS.s, "sheetData") else {
            throw SheetPatchError.unsupported("không dựng được sheetData")
        }
        return (parsed.document, sd)
    }

    private func existingRowPatch(index: Int) throws -> RowPatch {
        let bytes = reader.byteRange(of: index..<(index + 1))
        let mini = try miniDocument(bytes: bytes)
        let elements = mini.sheetData.elements
        guard elements.count == 1, let row = elements.first, row.is(NS.s, "row"), row.attribute("r") != nil else {
            throw SheetPatchError.unsupported("hàng \(reader.rowNumbers[index]) có cấu trúc lạ")
        }
        return RowPatch(index: index, bytes: bytes, document: mini.document, sheetData: mini.sheetData,
                        rows: [(reader.rowNumbers[index], row)])
    }

    /// DOM nhỏ rỗng chèn tại `bytes` (rỗng), chứa các hàng mới theo thứ tự tăng dần.
    private func newRowPatch(rows numbers: [Int], bytes: Range<Int>, after: XElement?) throws -> RowPatch {
        let mini = try miniDocument(bytes: bytes)
        var patch = RowPatch(index: nil, bytes: bytes, document: mini.document, sheetData: mini.sheetData, rows: [])
        try addRows(numbers, to: &patch)
        return patch
    }

    /// Thêm các hàng mới vào DOM nhỏ, ngay sau hàng cuối đang có trong đó (hoặc ở đầu nếu chưa có hàng nào).
    private func addRows(_ numbers: [Int], to patch: inout RowPatch) throws {
        let name = patch.document.root.qualifiedName("row", in: NS.s).name
        var previous = patch.rows.last?.element
        for r in numbers.sorted() {
            let row = XElement(name: name, attributes: [XAttribute(name: "r", value: String(r))])
            if let previous {
                patch.sheetData.insert(row, after: previous)
            } else {
                patch.sheetData.insert(row, at: 0)
            }
            patch.rows.append((r, row))
            previous = row
        }
    }

    /// Phần đầu sheet (giữa thẻ mở gốc và `<sheetData`) sau khi nới `<dimension>`; giữ nguyên byte nếu không đổi.
    private func patchedHead() throws -> Data {
        let original = slice(reader.rootOpenEnd..<reader.sheetDataOpenStart)
        var doc = Data(capacity: reader.rootOpenTag.count + original.count + 32)
        doc.append(reader.rootOpenTag)
        doc.append(original)
        let rootName = String(decoding: reader.rootOpenTag.dropFirst().prefix { !SheetRowReader.isDelimiter($0) }, as: UTF8.self)
        doc.append(Data("</\(rootName)>".utf8))
        let parsed: XDocument
        do {
            parsed = try XDocument(data: doc)
        } catch {
            throw SheetPatchError.unsupported("phần đầu sheet không parse riêng được")
        }
        let before = parsed.root.firstChild(NS.s, "dimension")?.attribute("ref")
        for ref in edits.keys.sorted() { Worksheet.updateDimension(root: parsed.root, ref) }
        let after = parsed.root.firstChild(NS.s, "dimension")?.attribute("ref")
        if before != nil, before == after { return original }
        return XElement.serializedFragment(parsed.root.children)
    }

    /// Quét byte của sheetData tìm thẻ `<f t="array"|"dataTable" ref="…">` và lấy vùng `ref`. Thẻ thiếu/không đọc được
    /// `ref` ⇒ từ chối (an toàn): ném `unsupported`.
    private func arrayFormulaRanges() throws -> [CellRange] {
        let from = reader.sheetDataOpenEnd, to = reader.sheetDataEnd
        guard from < to else { return [] }
        var ranges: [CellRange] = []
        var failure: String?
        reader.data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let b = raw.bindMemory(to: UInt8.self)
            for needle in ["t=\"array\"", "t='array'", "t=\"dataTable\"", "t='dataTable'"] {
                let pattern = Array(needle.utf8)
                var cursor = from
                while cursor < to, let hit = SheetRowReader.find(pattern, in: b, from: cursor, to: to, boundaryAfter: false) {
                    cursor = hit + pattern.count
                    // Thẻ chứa vị trí này: từ '<' gần nhất phía trước tới '>' kế tiếp.
                    var open = hit
                    while open > from, b[open] != UInt8(ascii: "<") { open -= 1 }
                    var close = hit
                    while close < to, b[close] != UInt8(ascii: ">") { close += 1 }
                    let tag = String(decoding: UnsafeBufferPointer(rebasing: b[open..<min(close, to)]), as: UTF8.self)
                    guard let r = Self.attribute("ref", in: tag), let range = CellRange(r) else {
                        failure = "công thức mảng/bảng dữ liệu không có vùng ref đọc được"
                        return
                    }
                    ranges.append(range)
                }
            }
        }
        if let failure { throw SheetPatchError.unsupported(failure) }
        return ranges
    }

    private static func attribute(_ name: String, in tag: String) -> String? {
        for quote in ["\"", "'"] {
            guard let start = tag.range(of: " \(name)=\(quote)") else { continue }
            let rest = tag[start.upperBound...]
            if let end = rest.firstIndex(of: Character(quote)) { return String(rest[..<end]) }
        }
        return nil
    }

    private func slice(_ range: Range<Int>) -> Data {
        let base = reader.data.startIndex
        return reader.data.subdata(in: (base + range.lowerBound)..<(base + range.upperBound))
    }
}

extension Workbook {
    /// Bộ vá giá trị ô cho sheet thứ `index` — không dựng DOM cả sheet. Ném `SheetPatchError.unsupported`
    /// khi sheet thuộc trường hợp phải đi đường DOM.
    public func patcher(forSheetAt index: Int) throws -> SheetPatcher {
        let all = sheets
        guard all.indices.contains(index) else { throw SpreadsheetError.sheetNotFound("#\(index)") }
        return try patcher(all[index])
    }

    /// Bộ vá giá trị ô cho sheet tên `name`.
    public func patcher(forSheetNamed name: String) throws -> SheetPatcher {
        guard let info = sheets.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
            throw SpreadsheetError.sheetNotFound(name)
        }
        return try patcher(info)
    }

    private func patcher(_ info: SheetInfo) throws -> SheetPatcher {
        guard info.kind == .worksheet, let part = info.part else { throw SpreadsheetError.notAWorksheet(info.name) }
        return try SheetPatcher(workbook: self, part: part)
    }
}
