import Foundation
import OOXMLPackage

// MARK: - Mô hình đọc (GĐ C soạn thảo XLSX)

/// Một vùng định dạng có điều kiện cùng quy tắc của nó.
/// `ranges` là toàn bộ sqref (thường chỉ một vùng).
public struct ConditionalFormattingEntry: Equatable, Sendable {
    public let ranges: [CellRange]
    public let rule: CFRule

    public init(ranges: [CellRange], rule: CFRule) {
        self.ranges = ranges
        self.rule = rule
    }
}

/// Một quy tắc kiểm tra dữ liệu cùng vùng áp dụng.
public struct DataValidationEntry: Equatable, Sendable {
    public let ranges: [CellRange]
    public let rule: DataValidationRule

    public init(ranges: [CellRange], rule: DataValidationRule) {
        self.ranges = ranges
        self.rule = rule
    }
}

/// Bình luận (comment) trên một ô. `text` là phần nội dung (không gồm tiền tố "Tác giả:").
public struct SheetComment: Equatable, Sendable {
    public let cell: CellReference
    public let author: String
    public let text: String

    public init(cell: CellReference, author: String, text: String) {
        self.cell = cell
        self.author = author
        self.text = text
    }
}

/// Một cột của bảng (table): tên hiển thị + hàm hàng tổng (nil = không có).
public struct SpreadsheetTableColumn: Equatable, Sendable {
    public let name: String
    public let totalsRowFunction: String?

    public init(name: String, totalsRowFunction: String? = nil) {
        self.name = name
        self.totalsRowFunction = totalsRowFunction
    }
}

/// Bảng (table) đã có trong sheet.
public struct SpreadsheetTableInfo: Equatable, Sendable {
    public let name: String
    public let displayName: String
    public let ref: CellRange
    public let headerRowCount: Int
    public let totalsRowCount: Int
    public let columns: [SpreadsheetTableColumn]
    public let styleName: String?
    public let showFirstColumn: Bool
    public let showLastColumn: Bool
    public let showRowStripes: Bool
    public let showColumnStripes: Bool

    public init(name: String, displayName: String, ref: CellRange, headerRowCount: Int, totalsRowCount: Int,
                columns: [SpreadsheetTableColumn], styleName: String?, showFirstColumn: Bool, showLastColumn: Bool,
                showRowStripes: Bool, showColumnStripes: Bool) {
        self.name = name
        self.displayName = displayName
        self.ref = ref
        self.headerRowCount = headerRowCount
        self.totalsRowCount = totalsRowCount
        self.columns = columns
        self.styleName = styleName
        self.showFirstColumn = showFirstColumn
        self.showLastColumn = showLastColumn
        self.showRowStripes = showRowStripes
        self.showColumnStripes = showColumnStripes
    }
}

/// Pivot table đã có trong sheet.
public struct PivotTableInfo: Equatable, Sendable {
    public let name: String
    public let cacheId: Int
    public let location: CellRange
    public let sourceSheet: String?
    public let sourceRef: CellRange?
    public let styleName: String?

    public init(name: String, cacheId: Int, location: CellRange, sourceSheet: String?, sourceRef: CellRange?, styleName: String?) {
        self.name = name
        self.cacheId = cacheId
        self.location = location
        self.sourceSheet = sourceSheet
        self.sourceRef = sourceRef
        self.styleName = styleName
    }
}

/// Biểu đồ gắn trên sheet (đánh địa chỉ theo thứ tự tài liệu trong `charts`).
public struct ChartInfo: Equatable, Sendable {
    public let part: String
    public let title: String?
    public let seriesCount: Int

    public init(part: String, title: String?, seriesCount: Int) {
        self.part = part
        self.title = title
        self.seriesCount = seriesCount
    }
}

// MARK: - Định dạng có điều kiện (đọc + sửa)

extension Worksheet {
    /// Mọi quy tắc CF của sheet theo thứ tự tài liệu (phẳng hoá các `<conditionalFormatting>`).
    public var conditionalFormattings: [ConditionalFormattingEntry] {
        var out: [ConditionalFormattingEntry] = []
        for cf in document.root.children(NS.s, "conditionalFormatting") {
            let ranges = Self.parseSqref(cf.attribute("sqref"))
            for ruleEl in cf.children(NS.s, "cfRule") {
                out.append(ConditionalFormattingEntry(ranges: ranges, rule: Self.parseCFRule(ruleEl)))
            }
        }
        return out
    }

    /// Sửa quy tắc CF thứ `index` (theo thứ tự của `conditionalFormattings`):
    /// thay nội dung quy tắc và vùng áp dụng. Thuộc tính/con lạ trong quy tắc cũ
    /// (vd `extLst`) được giữ lại. Nếu quy tắc cũ chung `<conditionalFormatting>`
    /// với quy tắc khác mà vùng đổi, quy tắc mới được tách sang phần tử riêng.
    public func updateConditionalFormatting(at index: Int, ranges: [CellRange], rule: CFRule) throws {
        guard Self.validateCFRule(rule) else {
            throw SpreadsheetError.invalidSetting("quy tắc định dạng có điều kiện không hợp lệ")
        }
        guard !ranges.isEmpty else {
            throw SpreadsheetError.invalidSetting("vùng định dạng có điều kiện không được rỗng")
        }
        let flat = flatCFRuleElements()
        guard flat.indices.contains(index) else {
            throw SpreadsheetError.invalidSetting("không có quy tắc định dạng có điều kiện số \(index)")
        }
        let (cf, old) = flat[index]
        let new = Self.cfRuleElement(rule, qualify: { document.root.qualifiedName($0, in: NS.s).name })
        Self.carryOverUnknownChildren(from: old, to: new, known: ["formula", "colorScale", "dataBar", "iconSet"])
        // Chỉ tách sang phần tử riêng khi vùng thực sự đổi mà phần tử cũ còn quy tắc khác;
        // sửa cùng vùng thì thay tại chỗ để khỏi sinh thêm <conditionalFormatting> trùng sqref.
        let sameRange = Self.parseSqref(cf.attribute("sqref")) == ranges
        if cf.children(NS.s, "cfRule").count == 1 || sameRange {
            cf.insert(new, before: old)
            old.removeFromParent()
            cf.setAttribute("sqref", ranges.map(\.description).joined(separator: " "))
        } else {
            // Tách ra phần tử riêng để khỏi kéo vùng của các quy tắc còn lại theo.
            old.removeFromParent()
            let split = XElement(name: document.root.qualifiedName("conditionalFormatting", in: NS.s).name,
                                 attributes: [XAttribute(name: "sqref", value: ranges.map(\.description).joined(separator: " "))])
            split.append(new)
            if let parent = cf.parent, let pos = parent.children.firstIndex(where: { $0.element === cf }) {
                parent.insert(split, at: pos + 1)
            } else {
                document.root.insertChild(split, schemaOrder: Worksheet.worksheetOrder)
            }
        }
        workbook.package.markModified(part)
    }

    /// Tiện ích: sửa một quy tắc CF với một vùng duy nhất.
    public func updateConditionalFormatting(at index: Int, range: CellRange, rule: CFRule) throws {
        try updateConditionalFormatting(at: index, ranges: [range], rule: rule)
    }

    /// Xóa quy tắc CF thứ `index`; phần tử `<conditionalFormatting>` rỗng cũng bị xóa.
    public func removeConditionalFormatting(at index: Int) throws {
        let flat = flatCFRuleElements()
        guard flat.indices.contains(index) else {
            throw SpreadsheetError.invalidSetting("không có quy tắc định dạng có điều kiện số \(index)")
        }
        let (cf, old) = flat[index]
        old.removeFromParent()
        if cf.children(NS.s, "cfRule").isEmpty { cf.removeFromParent() }
        workbook.package.markModified(part)
    }

    /// Danh sách phẳng (phần tử chứa, phần tử quy tắc) theo thứ tự tài liệu.
    func flatCFRuleElements() -> [(XElement, XElement)] {
        var out: [(XElement, XElement)] = []
        for cf in document.root.children(NS.s, "conditionalFormatting") {
            for ruleEl in cf.children(NS.s, "cfRule") { out.append((cf, ruleEl)) }
        }
        return out
    }

    /// Tách sqref ("A1:B2 C3:D4") thành các vùng; bỏ qua mảnh không phân tích được.
    static func parseSqref(_ sqref: String?) -> [CellRange] {
        (sqref ?? "").split(whereSeparator: { $0.isWhitespace }).compactMap { CellRange(String($0)) }
    }

    /// Chuyển các phần tử con lạ (không thuộc `known`) từ phần tử cũ sang phần tử mới,
    /// giữ nguyên thứ tự — để sửa quy tắc không làm mất `extLst`/mở rộng của nhà cung cấp khác.
    static func carryOverUnknownChildren(from old: XElement, to new: XElement, known: Set<String>) {
        for node in old.children {
            guard let e = node.element, !known.contains(e.localName) else { continue }
            e.removeFromParent()
            new.append(e)
        }
    }

    /// Đọc một `<cfRule>` thành model. Thuộc tính ngoài model vào `extraAttributes`
    /// (vd `rank` của top10, `text` của containsText) để sửa mà không mất.
    static func parseCFRule(_ el: XElement) -> CFRule {
        let knownAttrs: Set<String> = ["type", "operator", "priority", "dxfId", "stopIfTrue"]
        var extra: [String: String] = [:]
        for a in el.attributes where !knownAttrs.contains(a.name) { extra[a.name] = a.value }
        let formulas = el.children(NS.s, "formula").map(\.textContent)
        var visual: CFVisualFormat?
        if let cs = el.firstChild(NS.s, "colorScale") {
            let thresholds = cs.children(NS.s, "cfvo").map { Self.parseCFThreshold($0) }
            let colors = cs.children(NS.s, "color").map { Self.parseCFColor($0) }
            visual = .colorScale(thresholds: thresholds, colors: colors)
        } else if let db = el.firstChild(NS.s, "dataBar") {
            let cfvos = db.children(NS.s, "cfvo")
            let minimum = cfvos.first.map { Self.parseCFThreshold($0) } ?? CFThreshold(type: .autoMinimum)
            let maximum = cfvos.dropFirst().first.map { Self.parseCFThreshold($0) } ?? CFThreshold(type: .autoMaximum)
            let color = db.firstChild(NS.s, "color").map { Self.parseCFColor($0) } ?? "000000"
            visual = .dataBar(minimum: minimum, maximum: maximum, color: color, showValue: Self.parseXMLBoolDefaultTrue(db.attribute("showValue")))
        } else if let ic = el.firstChild(NS.s, "iconSet") {
            let thresholds = ic.children(NS.s, "cfvo").map { Self.parseCFThreshold($0) }
            visual = .iconSet(name: ic.attribute("iconSet") ?? "", thresholds: thresholds,
                              reverse: Self.parseXMLBool(ic.attribute("reverse")), showValue: Self.parseXMLBoolDefaultTrue(ic.attribute("showValue")))
        }
        return CFRule(type: el.attribute("type") ?? "", operator: el.attribute("operator"),
                      formula: formulas, priority: Int(el.attribute("priority") ?? "") ?? 0,
                      differentialStyleID: el.attribute("dxfId").flatMap(Int.init),
                      stopIfTrue: Self.parseXMLBool(el.attribute("stopIfTrue")), visualFormat: visual,
                      extraAttributes: extra)
    }

    /// Đọc boolean OOXML: "1"/"true" = true; "0"/"false"/vắng = false.
    static func parseXMLBool(_ value: String?) -> Bool {
        guard let v = value else { return false }
        return v == "1" || v.lowercased() == "true"
    }

    /// Đọc boolean mặc định true: chỉ "0"/"false" là false (vd showValue của dataBar/iconSet).
    static func parseXMLBoolDefaultTrue(_ value: String?) -> Bool {
        guard let v = value else { return true }
        return v != "0" && v.lowercased() != "false"
    }

    static func parseCFThreshold(_ el: XElement) -> CFThreshold {
        let type = CFThresholdType(rawValue: el.attribute("type") ?? "") ?? .number
        return CFThreshold(type: type, value: el.attribute("val"))
    }

    /// Màu CF dạng hex: bỏ alpha FF đầu nếu có (model ghi 6 ký tự, writer tự thêm FF).
    static func parseCFColor(_ el: XElement) -> String {
        guard let rgb = el.attribute("rgb") else { return "000000" }
        if rgb.count == 8 && rgb.hasPrefix("FF") { return String(rgb.dropFirst(2)) }
        return rgb
    }

    // MARK: - Kiểm tra dữ liệu (đọc + sửa)

    /// Mọi quy tắc DV của sheet theo thứ tự tài liệu.
    public var dataValidations: [DataValidationEntry] {
        guard let container = document.root.firstChild(NS.s, "dataValidations") else { return [] }
        return container.children(NS.s, "dataValidation").map { el in
            DataValidationEntry(ranges: Self.parseSqref(el.attribute("sqref")), rule: Self.parseDataValidation(el))
        }
    }

    /// Sửa quy tắc DV thứ `index`: thay nội dung quy tắc và vùng áp dụng.
    /// Thuộc tính ngoài model (error/prompt/showDropDown…) được giữ qua `extraAttributes`;
    /// phần tử con lạ được giữ lại.
    public func updateDataValidation(at index: Int, ranges: [CellRange], rule: DataValidationRule) throws {
        guard Self.validateDataValidationRule(rule) else {
            throw SpreadsheetError.invalidSetting("quy tắc kiểm tra dữ liệu không hợp lệ")
        }
        guard !ranges.isEmpty else {
            throw SpreadsheetError.invalidSetting("vùng kiểm tra dữ liệu không được rỗng")
        }
        guard let container = document.root.firstChild(NS.s, "dataValidations") else {
            throw SpreadsheetError.invalidSetting("sheet không có quy tắc kiểm tra dữ liệu nào")
        }
        let items = container.children(NS.s, "dataValidation")
        guard items.indices.contains(index) else {
            throw SpreadsheetError.invalidSetting("không có quy tắc kiểm tra dữ liệu số \(index)")
        }
        let old = items[index]
        let new = Self.dataValidationElement(rule, ranges: ranges, qualify: { document.root.qualifiedName($0, in: NS.s).name })
        Self.carryOverUnknownChildren(from: old, to: new, known: ["formula1", "formula2"])
        container.insert(new, before: old)
        old.removeFromParent()
        workbook.package.markModified(part)
    }

    /// Tiện ích: sửa một quy tắc DV với một vùng duy nhất.
    public func updateDataValidation(at index: Int, range: CellRange, rule: DataValidationRule) throws {
        try updateDataValidation(at: index, ranges: [range], rule: rule)
    }

    /// Xóa quy tắc DV thứ `index`; cập nhật `count`, xóa `<dataValidations>` khi rỗng.
    public func removeDataValidation(at index: Int) throws {
        guard let container = document.root.firstChild(NS.s, "dataValidations") else {
            throw SpreadsheetError.invalidSetting("sheet không có quy tắc kiểm tra dữ liệu nào")
        }
        let items = container.children(NS.s, "dataValidation")
        guard items.indices.contains(index) else {
            throw SpreadsheetError.invalidSetting("không có quy tắc kiểm tra dữ liệu số \(index)")
        }
        items[index].removeFromParent()
        let remaining = container.children(NS.s, "dataValidation")
        if remaining.isEmpty { container.removeFromParent() }
        else { container.setAttribute("count", String(remaining.count)) }
        workbook.package.markModified(part)
    }

    /// Đọc một `<dataValidation>` thành model. `formula2` thừa (vd "0" của LibreOffice
    /// trên quy tắc list) được bỏ — Excel không dùng nó ngoài between/notBetween.
    static func parseDataValidation(_ el: XElement) -> DataValidationRule {
        let knownAttrs: Set<String> = ["type", "sqref", "operator", "allowBlank"]
        var extra: [String: String] = [:]
        for a in el.attributes where !knownAttrs.contains(a.name) { extra[a.name] = a.value }
        let op = el.attribute("operator")
        let formula2 = (op == "between" || op == "notBetween") ? el.firstChild(NS.s, "formula2")?.textContent : nil
        return DataValidationRule(type: el.attribute("type") ?? "",
                                  formula1: el.firstChild(NS.s, "formula1")?.textContent,
                                  formula2: formula2,
                                  operator: op,
                                  allowBlank: Self.parseXMLBool(el.attribute("allowBlank")),
                                  extraAttributes: extra)
    }
}

// MARK: - Bình luận (đọc + sửa)

extension Worksheet {
    /// Mọi bình luận của sheet theo thứ tự tài liệu. `text` là phần nội dung
    /// (đã bỏ tiền tố "Tác giả:" và ký tự xuống dòng đầu mà Excel ghi).
    public var comments: [SheetComment] {
        guard let part = try? workbook.package.relatedPart(from: self.part, .comments),
              workbook.package.hasPart(part),
              let doc = try? workbook.package.xml(part),
              let list = doc.root.firstChild(NS.s, "commentList") else { return [] }
        let authors = doc.root.firstChild(NS.s, "authors")?.children(NS.s, "author").map(\.textContent) ?? []
        return list.children(NS.s, "comment").compactMap { cm in
            guard let ref = cm.attribute("ref").flatMap(CellReference.init) else { return nil }
            let authorId = Int(cm.attribute("authorId") ?? "") ?? 0
            let author = authors.indices.contains(authorId) ? authors[authorId] : ""
            return SheetComment(cell: ref, author: author,
                                text: Self.commentBodyText(cm.firstChild(NS.s, "text"), author: author))
        }
    }

    /// Sửa nội dung bình luận tại ô (tác giả giữ nguyên). Ghi lại `<text>` giữ nguyên
    /// `rPr` của các run; đồng bộ cả chữ trong shape VML nếu shape đó đang có chữ trần.
    public func updateCommentText(at cell: String, text: String) throws {
        guard let ref = CellReference(cell) else { throw SpreadsheetError.invalidReference(cell) }
        guard let part = try workbook.package.relatedPart(from: self.part, .comments),
              workbook.package.hasPart(part) else {
            throw SpreadsheetError.invalidSetting("sheet không có bình luận nào")
        }
        let doc = try workbook.package.xml(part)
        guard let list = doc.root.firstChild(NS.s, "commentList"),
              let cm = list.children(NS.s, "comment").first(where: { $0.attribute("ref").flatMap(CellReference.init) == ref }) else {
            throw SpreadsheetError.invalidSetting("không có bình luận tại \(ref.a1)")
        }
        let authors = doc.root.firstChild(NS.s, "authors")?.children(NS.s, "author").map(\.textContent) ?? []
        let authorId = Int(cm.attribute("authorId") ?? "") ?? 0
        let author = authors.indices.contains(authorId) ? authors[authorId] : ""
        let qualify: (String) -> String = { doc.root.qualifiedName($0, in: NS.s).name }
        Self.setCommentText(cm, text: text, author: author, qualify: qualify)
        try syncCommentVMLText(cell: ref, text: text, author: author)
        workbook.package.markModified(part)
    }

    /// Xóa bình luận tại ô (cả shape VML). Hết bình luận thì gỡ cả phần comments +
    /// VML + quan hệ + `<legacyDrawing>` của sheet.
    public func removeComment(at cell: String) throws {
        guard let ref = CellReference(cell) else { throw SpreadsheetError.invalidReference(cell) }
        guard let part = try workbook.package.relatedPart(from: self.part, .comments),
              workbook.package.hasPart(part) else {
            throw SpreadsheetError.invalidSetting("sheet không có bình luận nào")
        }
        let doc = try workbook.package.xml(part)
        guard let list = doc.root.firstChild(NS.s, "commentList"),
              let cm = list.children(NS.s, "comment").first(where: { $0.attribute("ref").flatMap(CellReference.init) == ref }) else {
            throw SpreadsheetError.invalidSetting("không có bình luận tại \(ref.a1)")
        }
        cm.removeFromParent()
        _ = try removeCommentVMLShape(cell: ref)
        if list.children(NS.s, "comment").isEmpty {
            try workbook.removeCommentParts(from: self)
            workbook.package.removePart(part)
        } else {
            workbook.package.markModified(part)
        }
    }

    /// Nội dung bình luận từ `<text>`: nối các `<t>`, bỏ run đầu nếu là "Tác giả:"
    /// và một ký tự xuống dòng đầu.
    static func commentBodyText(_ textEl: XElement?, author: String) -> String {
        guard let textEl else { return "" }
        let runs = textEl.children(NS.s, "r")
        var parts: [String] = []
        for (idx, r) in runs.enumerated() {
            guard let t = r.firstChild(NS.s, "t")?.textContent else { continue }
            if idx == 0, !author.isEmpty, t == author + ":" { continue }
            parts.append(t)
        }
        var body = parts.joined()
        if body.hasPrefix("\n") { body.removeFirst() }
        else if body.hasPrefix("\r\n") { body.removeFirst(2) }
        return body
    }

    /// Ghi lại `<text>` của bình luận: giữ `rPr` các run, run đầu là "Tác giả:",
    /// run sau là "\n" + nội dung mới; bỏ các run thừa.
    static func setCommentText(_ cm: XElement, text: String, author: String, qualify: (String) -> String) {
        let textEl = cm.firstChild(NS.s, "text") ?? {
            let e = XElement(name: qualify("text"))
            cm.insertChild(e, schemaOrder: ["text", "commentPr"])
            return e
        }()
        let runs = textEl.children(NS.s, "r")
        func setRunText(_ run: XElement, _ value: String) {
            let t = run.firstChild(NS.s, "t") ?? {
                let e = XElement(name: qualify("t"))
                run.append(e)
                return e
            }()
            t.setText(value)
            t.setAttribute("xml:space", "preserve")
        }
        if runs.count >= 2 {
            if !author.isEmpty { setRunText(runs[0], author + ":") }
            setRunText(runs[1], "\n" + text)
            for extra in runs.dropFirst(2) { extra.removeFromParent() }
        } else if runs.count == 1 {
            setRunText(runs[0], text)
        } else {
            let run = XElement(name: qualify("r"))
            let t = XElement(name: qualify("t"), children: [.text(text)])
            t.setAttribute("xml:space", "preserve")
            run.append(t)
            textEl.append(run)
        }
    }

    /// Đồng bộ chữ hiển thị trong shape VML của bình luận — chỉ khi shape có chữ trần
    /// (không có phần tử con): tránh phá định dạng font mà Excel/LibreOffice đã ghi.
    func syncCommentVMLText(cell: CellReference, text: String, author: String) throws {
        guard let vmlPart = try workbook.package.relatedPart(from: part, .vmlDrawing),
              workbook.package.hasPart(vmlPart),
              let doc = try? workbook.package.xml(vmlPart) else { return }
        guard let shape = Self.commentVMLShape(in: doc, cell: cell),
              let textbox = Self.firstDescendant(shape, localName: "textbox"),
              let div = Self.firstDescendant(textbox, localName: "div"),
              div.elements.isEmpty, !div.textContent.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        div.setText(author.isEmpty ? text : author + ":\n" + text)
        workbook.package.markModified(vmlPart)
    }

    /// Xóa shape VML của bình luận tại ô. Trả về true nếu đã xóa.
    @discardableResult
    func removeCommentVMLShape(cell: CellReference) throws -> Bool {
        guard let vmlPart = try workbook.package.relatedPart(from: part, .vmlDrawing),
              workbook.package.hasPart(vmlPart),
              let doc = try? workbook.package.xml(vmlPart) else { return false }
        guard let shape = Self.commentVMLShape(in: doc, cell: cell) else { return false }
        shape.removeFromParent()
        workbook.package.markModified(vmlPart)
        return true
    }

    /// Shape VML của bình luận tại ô (khớp `x:Row`/`x:Column` 0-based trong ClientData).
    static func commentVMLShape(in doc: XDocument, cell: CellReference) -> XElement? {
        var shapes: [XElement] = []
        doc.root.forEachDescendant { e in if e.localName == "shape" { shapes.append(e) } }
        return shapes.first { shape in
            guard let client = firstDescendant(shape, localName: "ClientData"),
                  let row = firstDescendant(client, localName: "Row")?.textContent.trimmingCharacters(in: .whitespaces),
                  let col = firstDescendant(client, localName: "Column")?.textContent.trimmingCharacters(in: .whitespaces) else { return false }
            return row == String(cell.row - 1) && col == String(cell.column - 1)
        }
    }

    /// Phần tử con đầu tiên (theo chiều sâu) có localName cho trước.
    static func firstDescendant(_ root: XElement, localName: String) -> XElement? {
        var found: XElement?
        root.forEachDescendant { e in if found == nil, e.localName == localName { found = e } }
        return found
    }
}

extension Workbook {
    /// Gỡ phần comments + VML của một sheet (khi đã hết bình luận): xóa `<legacyDrawing>`,
    /// quan hệ comments/vmlDrawing và phần VML. Phần comments do bên gọi gỡ sau
    /// (cần giữ lại để xóa phần tử comment trước khi gỡ phần).
    func removeCommentParts(from ws: Worksheet) throws {
        let rels = try package.relationships(of: ws.part)
        if let vml = try package.relatedPart(from: ws.part, .vmlDrawing), package.hasPart(vml) {
            if let rid = rels.all.first(where: { rels.targetPart($0) == vml })?.id { rels.remove(id: rid) }
            package.removePart(vml)
        }
        if let c = try package.relatedPart(from: ws.part, .comments), package.hasPart(c) {
            if let rid = rels.all.first(where: { rels.targetPart($0) == c })?.id { rels.remove(id: rid) }
        }
        ws.document.root.firstChild(NS.s, "legacyDrawing")?.removeFromParent()
        package.markModified(ws.part)
    }
}

// MARK: - Bảng (đọc + sửa)

extension Worksheet {
    /// Mọi bảng của sheet theo thứ tự tài liệu.
    public var tables: [SpreadsheetTableInfo] {
        guard let parts = try? workbook.package.relatedParts(from: part, .table) else { return [] }
        return parts.compactMap { p in
            guard workbook.package.hasPart(p), let doc = try? workbook.package.xml(p),
                  doc.root.localName == "table" else { return nil }
            return Self.parseSpreadsheetTable(doc.root)
        }
    }

    /// Đổi tên bảng (cả `name` và `displayName`); viết lại mọi tham chiếu cấu trúc
    /// tới bảng trong công thức toàn workbook + tên đã định nghĩa.
    public func renameTable(_ oldName: String, to newName: String) throws {
        guard oldName != newName else { return }
        try Self.validateTableName(newName)
        let names = tables.map(\.name)
        guard names.contains(oldName) else { throw SpreadsheetError.invalidSetting("không có bảng tên \(oldName)") }
        guard !names.contains(where: { $0.lowercased() == newName.lowercased() }) else {
            throw SpreadsheetError.invalidSetting("đã có bảng tên \(newName)")
        }
        let (part, _, root) = try tableDocument(oldName)
        root.setAttribute("name", newName)
        root.setAttribute("displayName", newName)
        workbook.package.markModified(part)
        try workbook.renameStructuredRefs(table: oldName, to: newName)
    }

    /// Đổi tên một cột của bảng; viết lại tham chiếu cột trong công thức
    /// toàn workbook (kể cả công thức hàng tổng) + ô tiêu đề của cột.
    public func renameTableColumn(table tableName: String, column oldName: String, to newName: String) throws {
        guard oldName != newName else { return }
        let (part, _, root) = try tableDocument(tableName)
        guard let colsEl = root.firstChild(NS.s, "tableColumns") else {
            throw SpreadsheetError.invalidSetting("bảng \(tableName) không có cột nào")
        }
        let items = colsEl.children(NS.s, "tableColumn")
        guard let colEl = items.first(where: { $0.attribute("name") == oldName }) else {
            throw SpreadsheetError.invalidSetting("bảng \(tableName) không có cột \(oldName)")
        }
        guard !items.contains(where: { $0.attribute("name") == newName }) else {
            throw SpreadsheetError.invalidSetting("bảng \(tableName) đã có cột \(newName)")
        }
        colEl.setAttribute("name", newName)
        workbook.package.markModified(part)
        try workbook.renameTableColumnRefs(table: tableName, column: oldName, to: newName)
        if let table = tables.first(where: { $0.name == tableName }), table.headerRowCount == 1,
           let idx = table.columns.firstIndex(where: { $0.name == newName }) {
            let ref = CellReference(column: table.ref.start.column + idx, row: table.ref.start.row)
            try setValue(.string(newName), at: ref.a1)
        }
    }

    /// Đổi kích thước bảng. Mở rộng chiều rộng: thêm cột (tên `Column<id>`, ô tiêu đề
    /// được ghi); thu hẹp: bỏ cột thừa. Hàng tổng (nếu có) được dời sang hàng cuối mới
    /// kèm công thức/giá trị/style; công thức tổng của cột bị bỏ được xóa.
    /// Ô dữ liệu ngoài vùng mới KHÔNG bị xóa (giống Excel) — bên gọi tự dọn nếu cần.
    public func resizeTable(_ name: String, to newRef: CellRange) throws {
        let (part, doc, root) = try tableDocument(name)
        let qualify: (String) -> String = { doc.root.qualifiedName($0, in: NS.s).name }
        guard let oldRef = root.attribute("ref").flatMap(CellRange.init) else {
            throw SpreadsheetError.invalidSetting("bảng \(name) thiếu ref")
        }
        guard let colsEl = root.firstChild(NS.s, "tableColumns") else {
            throw SpreadsheetError.invalidSetting("bảng \(name) không có cột nào")
        }
        let headerCount = Int(root.attribute("headerRowCount") ?? "") ?? 1
        let totalsCount = Int(root.attribute("totalsRowCount") ?? "") ?? 0
        let oldW = oldRef.end.column - oldRef.start.column + 1
        let newW = newRef.end.column - newRef.start.column + 1
        let newH = newRef.end.row - newRef.start.row + 1
        guard newH >= headerCount + totalsCount, newW >= 1 else {
            throw SpreadsheetError.invalidSetting("vùng mới của bảng \(name) quá nhỏ (cần ít nhất \(headerCount + totalsCount) hàng, 1 cột)")
        }
        // 1) Dời hàng tổng nếu chiều cao đổi: copy công thức/giá trị/style sang hàng mới.
        if totalsCount == 1, oldRef.end.row != newRef.end.row {
            let width = min(oldW, newW)
            var saved: [(Int, Cell)] = []
            for i in 0..<width {
                if let c = cell(CellReference(column: oldRef.start.column + i, row: oldRef.end.row)) { saved.append((i, c)) }
            }
            for (i, _) in saved { try clear(CellReference(column: oldRef.start.column + i, row: oldRef.end.row).a1) }
            for (i, c) in saved {
                let ref = CellReference(column: newRef.start.column + i, row: newRef.end.row)
                if let f = c.formula { try setFormula(f, at: ref.a1, cachedValue: c.value) }
                else if case .empty = c.value {} else { try setValue(c.value, at: ref.a1) }
                if c.styleIndex != 0 { try setStyleIndex(c.styleIndex, at: ref.a1) }
            }
        }
        // 2) Thu hẹp chiều rộng: xóa công thức tổng của cột bị bỏ (ở hàng tổng cũ).
        if newW < oldW, totalsCount == 1 {
            for i in newW..<oldW {
                try clear(CellReference(column: oldRef.start.column + i, row: oldRef.end.row).a1)
            }
        }
        // 3) Điều chỉnh số cột của tableColumns.
        let colEls = colsEl.children(NS.s, "tableColumn")
        if newW > oldW {
            var maxId = colEls.compactMap { Int($0.attribute("id") ?? "") }.max() ?? 0
            var used = Set(colEls.compactMap { $0.attribute("name") })
            for i in oldW..<newW {
                maxId += 1
                var n = maxId
                var colName = "Column\(n)"
                while used.contains(colName) { n += 1; colName = "Column\(n)" }
                used.insert(colName)
                let el = XElement(name: qualify("tableColumn"), attributes: [
                    XAttribute(name: "id", value: String(maxId)),
                    XAttribute(name: "name", value: colName)])
                colsEl.append(el)
                if headerCount == 1 {
                    let ref = CellReference(column: newRef.start.column + i, row: newRef.start.row)
                    try setValue(.string(colName), at: ref.a1)
                }
            }
        } else if newW < oldW {
            for el in colEls.suffix(oldW - newW) { el.removeFromParent() }
        }
        colsEl.setAttribute("count", String(max(newW, 1)))
        // 4) Cập nhật ref + autoFilter (không gồm hàng tổng).
        root.setAttribute("ref", newRef.description)
        if let af = root.firstChild(NS.s, "autoFilter") {
            let afEnd = CellReference(column: newRef.end.column, row: newRef.end.row - totalsCount)
            af.setAttribute("ref", CellRange(newRef.start, afEnd).description)
        }
        workbook.package.markModified(part)
    }

    /// Đổi style của bảng (tạo `<tableStyleInfo>` nếu chưa có).
    public func setTableStyle(_ name: String, styleName: String, showFirstColumn: Bool = false, showLastColumn: Bool = false, showRowStripes: Bool = true, showColumnStripes: Bool = false) throws {
        let (part, doc, root) = try tableDocument(name)
        let qualify: (String) -> String = { doc.root.qualifiedName($0, in: NS.s).name }
        let style = root.firstChild(NS.s, "tableStyleInfo") ?? {
            let e = XElement(name: qualify("tableStyleInfo"))
            root.insertChild(e, schemaOrder: ["autoFilter", "tableColumns", "tableStyleInfo"])
            return e
        }()
        style.setAttribute("name", styleName)
        style.setAttribute("showFirstColumn", showFirstColumn ? "1" : "0")
        style.setAttribute("showLastColumn", showLastColumn ? "1" : "0")
        style.setAttribute("showRowStripes", showRowStripes ? "1" : "0")
        style.setAttribute("showColumnStripes", showColumnStripes ? "1" : "0")
        workbook.package.markModified(part)
    }

    /// Bật/tắt hàng tổng. Bật: chèn 1 hàng trống dưới bảng + mở rộng ref.
    /// Tắt: xóa hàm tổng các cột, thu ref, xóa hàng tổng.
    public func setTableTotalsRowVisible(_ name: String, visible: Bool) throws {
        let (part, _, root) = try tableDocument(name)
        guard let ref = root.attribute("ref").flatMap(CellRange.init) else {
            throw SpreadsheetError.invalidSetting("bảng \(name) thiếu ref")
        }
        let totalsCount = Int(root.attribute("totalsRowCount") ?? "") ?? 0
        if visible == (totalsCount == 1) { return }
        if visible {
            try insertRows(at: ref.end.row + 1)
            let newRef = CellRange(ref.start, CellReference(column: ref.end.column, row: ref.end.row + 1))
            root.setAttribute("ref", newRef.description)
            root.setAttribute("totalsRowCount", "1")
            root.removeAttribute("totalsRowShown")
        } else {
            if let colsEl = root.firstChild(NS.s, "tableColumns") {
                for colEl in colsEl.children(NS.s, "tableColumn") { colEl.removeAttribute("totalsRowFunction") }
            }
            let newRef = CellRange(ref.start, CellReference(column: ref.end.column, row: ref.end.row - 1))
            root.setAttribute("ref", newRef.description)
            root.setAttribute("totalsRowCount", "0")
            root.removeAttribute("totalsRowShown")
            try deleteRows(at: ref.end.row)
        }
        workbook.package.markModified(part)
    }

    /// Đặt hàm hàng tổng cho một cột (`sum`, `average`, `count`, `countNums`, `min`,
    /// `max`, `stdDev`, `var`). Ghi công thức SUBTOTAL kèm tham chiếu cấu trúc +
    /// giá trị đệm tính bằng Swift. `function = nil` = xóa hàm của cột đó.
    public func setTableTotalsRowFunction(table tableName: String, column columnName: String, function: String?) throws {
        let (part, _, root) = try tableDocument(tableName)
        guard let ref = root.attribute("ref").flatMap(CellRange.init) else {
            throw SpreadsheetError.invalidSetting("bảng \(tableName) thiếu ref")
        }
        let totalsCount = Int(root.attribute("totalsRowCount") ?? "") ?? 0
        guard totalsCount == 1 else {
            throw SpreadsheetError.invalidSetting("bảng \(tableName) chưa có hàng tổng — bật bằng setTableTotalsRowVisible trước")
        }
        guard let colsEl = root.firstChild(NS.s, "tableColumns"),
              let idx = colsEl.children(NS.s, "tableColumn").firstIndex(where: { $0.attribute("name") == columnName }) else {
            throw SpreadsheetError.invalidSetting("bảng \(tableName) không có cột \(columnName)")
        }
        let colEl = colsEl.children(NS.s, "tableColumn")[idx]
        let totalsCellRef = CellReference(column: ref.start.column + idx, row: ref.end.row)
        if let fn = function {
            guard let subtotal = Self.subtotalNumber(for: fn) else {
                throw SpreadsheetError.invalidSetting("hàm tổng không hỗ trợ: \(fn) (sum, average, count, countNums, min, max, stdDev, var)")
            }
            colEl.setAttribute("totalsRowFunction", fn)
            let formula = "SUBTOTAL(\(subtotal),\(tableName)[\(Workbook.quoteStructuredName(columnName))])"
            let value = try computeTotalsValue(table: tableName, column: columnName, function: fn)
            try setFormula(formula, at: totalsCellRef.a1, cachedValue: value)
        } else {
            colEl.removeAttribute("totalsRowFunction")
            try clear(totalsCellRef.a1)
        }
        workbook.package.markModified(part)
    }

    /// Số hàm SUBTOTAL (dạng 10x = bỏ qua hàng ẩn) cho tên hàm hàng tổng của Excel.
    static func subtotalNumber(for function: String) -> Int? {
        switch function.lowercased() {
        case "average": return 101
        case "countnums": return 102
        case "count": return 103
        case "max": return 104
        case "min": return 105
        case "stddev": return 107
        case "sum": return 109
        case "var": return 110
        default: return nil
        }
    }

    /// Giá trị đệm cho ô tổng: tính từ các ô dữ liệu của cột (số bỏ qua ô trống/chữ).
    func computeTotalsValue(table tableName: String, column columnName: String, function: String) throws -> CellValue {
        guard let table = tables.first(where: { $0.name == tableName }),
              let idx = table.columns.firstIndex(where: { $0.name == columnName }) else { return .empty }
        let ref = table.ref
        let firstDataRow = ref.start.row + table.headerRowCount
        let lastDataRow = ref.end.row - table.totalsRowCount
        var numbers: [Double] = []
        var nonEmpty = 0
        if firstDataRow <= lastDataRow {
            for row in firstDataRow...lastDataRow {
                guard let c = cell(CellReference(column: ref.start.column + idx, row: row)) else { continue }
                if case .empty = c.value { continue }
                nonEmpty += 1
                if case .number(let n) = c.value { numbers.append(n) }
            }
        }
        switch function.lowercased() {
        case "sum": return numbers.isEmpty ? .empty : .number(numbers.reduce(0, +))
        case "average": return numbers.isEmpty ? .empty : .number(numbers.reduce(0, +) / Double(numbers.count))
        case "count": return .number(Double(nonEmpty))
        case "countnums": return .number(Double(numbers.count))
        case "min": return numbers.isEmpty ? .empty : .number(numbers.min()!)
        case "max": return numbers.isEmpty ? .empty : .number(numbers.max()!)
        case "stddev":
            guard numbers.count >= 2 else { return .empty }
            let mean = numbers.reduce(0, +) / Double(numbers.count)
            let v = numbers.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(numbers.count - 1)
            return .number(v.squareRoot())
        case "var":
            guard numbers.count >= 2 else { return .empty }
            let mean = numbers.reduce(0, +) / Double(numbers.count)
            return .number(numbers.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(numbers.count - 1))
        default: return .empty
        }
    }

    /// Tìm phần table theo tên: trả về (phần, tài liệu, phần tử `<table>`).
    func tableDocument(_ name: String) throws -> (part: PartName, doc: XDocument, root: XElement) {
        let parts = try workbook.package.relatedParts(from: part, .table)
        for p in parts {
            guard workbook.package.hasPart(p), let doc = try? workbook.package.xml(p),
                  doc.root.localName == "table", doc.root.attribute("name") == name else { continue }
            return (p, doc, doc.root)
        }
        throw SpreadsheetError.invalidSetting("không có bảng tên \(name)")
    }

    /// Đọc một `<table>` thành model. `showRowStripes` mặc định 1 theo schema
    /// (fixture BangKe/Bang1 không ghi thuộc tính này).
    static func parseSpreadsheetTable(_ root: XElement) -> SpreadsheetTableInfo? {
        guard let ref = root.attribute("ref").flatMap(CellRange.init) else { return nil }
        let colsEl = root.firstChild(NS.s, "tableColumns")
        let columns = colsEl?.children(NS.s, "tableColumn").map {
            SpreadsheetTableColumn(name: $0.attribute("name") ?? "", totalsRowFunction: $0.attribute("totalsRowFunction"))
        } ?? []
        let style = root.firstChild(NS.s, "tableStyleInfo")
        func flag(_ name: String, _ def: Bool) -> Bool {
            guard let v = style?.attribute(name) else { return def }
            return v == "1" || v.lowercased() == "true"
        }
        return SpreadsheetTableInfo(
            name: root.attribute("name") ?? "",
            displayName: root.attribute("displayName") ?? root.attribute("name") ?? "",
            ref: ref,
            headerRowCount: Int(root.attribute("headerRowCount") ?? "") ?? 1,
            totalsRowCount: Int(root.attribute("totalsRowCount") ?? "") ?? 0,
            columns: columns,
            styleName: style?.attribute("name"),
            showFirstColumn: flag("showFirstColumn", false),
            showLastColumn: flag("showLastColumn", false),
            showRowStripes: flag("showRowStripes", true),
            showColumnStripes: flag("showColumnStripes", false))
    }

    /// Kiểm tra tên bảng theo quy tắc Excel: 1–255 ký tự, không khoảng trắng,
    /// bắt đầu bằng chữ/`_`/`\`, không phải tham chiếu ô (A1, C, R, R1C1).
    static func validateTableName(_ name: String) throws {
        guard !name.isEmpty, name.count <= 255 else {
            throw SpreadsheetError.invalidSetting("tên bảng phải dài 1–255 ký tự")
        }
        guard name.rangeOfCharacter(from: .whitespaces) == nil else {
            throw SpreadsheetError.invalidSetting("tên bảng không được chứa khoảng trắng")
        }
        let first = name.unicodeScalars.first!
        guard first == "_" || first == "\\" || CharacterSet.letters.contains(first) else {
            throw SpreadsheetError.invalidSetting("tên bảng phải bắt đầu bằng chữ, _ hoặc \\")
        }
        guard CellReference(name) == nil, name.uppercased() != "C", name.uppercased() != "R",
              !isR1C1Style(name) else {
            throw SpreadsheetError.invalidSetting("tên bảng không được là tham chiếu ô (vd A1, C, R, R1C1)")
        }
    }

    /// R1C1: R<so>C<so>, R<so>, C<so> (dạng [] cũng tính).
    static func isR1C1Style(_ name: String) -> Bool {
        let s = name.uppercased().replacingOccurrences(of: "[", with: "").replacingOccurrences(of: "]", with: "")
        guard s.count >= 2 else { return false }
        let d = CharacterSet.decimalDigits
        func allDigits(_ sub: Substring) -> Bool { !sub.isEmpty && sub.unicodeScalars.allSatisfy { d.contains($0) } }
        if s.hasPrefix("R") {
            let rest = s.dropFirst()
            if let c = rest.firstIndex(of: "C") {
                return allDigits(rest[..<c]) && allDigits(rest[rest.index(after: c)...])
            }
            return allDigits(rest)
        }
        if s.hasPrefix("C") { return allDigits(s.dropFirst()) }
        return false
    }
}

// MARK: - Tham chiếu cấu trúc (structured references)

extension Workbook {
    /// Quét công thức, tìm tham chiếu cấu trúc tới bảng `table` (vd `Bang1`,
    /// `Bang1[Gia]`, `Bang1[@Gia]`, `Bang1[[#This Row],[Gia]]`), gọi `handler` với
    /// nội dung nhóm `[...]` (nil với tên trần). Handler trả về phần thay thế cho
    /// TOÀN BỘ tham chiếu, hoặc nil để giữ nguyên. Chuỗi trong `"..."` được bỏ qua.
    static func mapStructuredRefs(in formula: String, table: String, _ handler: (String?) -> String?) -> String {
        let chars = Array(formula)
        var out = ""
        var i = 0
        while i < chars.count {
            if chars[i] == "\"" {
                var j = i + 1
                while j < chars.count {
                    if chars[j] == "\"" {
                        if j + 1 < chars.count, chars[j + 1] == "\"" { j += 2; continue }
                        break
                    }
                    j += 1
                }
                let end = min(j + 1, chars.count)
                out.append(String(chars[i..<end]))
                i = end
                continue
            }
            if Self.matchesTableName(chars, at: i, table: table) {
                let after = i + table.count
                if after < chars.count, chars[after] == "[" {
                    var depth = 0
                    var j = after
                    var inQuote = false
                    while j < chars.count {
                        let c = chars[j]
                        if c == "'" {
                            if inQuote, j + 1 < chars.count, chars[j + 1] == "'" { j += 2; continue }
                            inQuote.toggle()
                        } else if !inQuote {
                            if c == "[" { depth += 1 }
                            else if c == "]" {
                                depth -= 1
                                if depth == 0 { break }
                            }
                        }
                        j += 1
                    }
                    let end = min(j + 1, chars.count)
                    let group = String(chars[(after + 1)..<j])
                    if let replacement = handler(group) { out.append(replacement) }
                    else { out.append(String(chars[i..<end])) }
                    i = end
                    continue
                }
                if after == chars.count || Self.isStructuredRefDelimiter(chars[after]) {
                    if let replacement = handler(nil) { out.append(replacement); i = after; continue }
                }
                out.append(chars[i])
                i += 1
                continue
            }
            out.append(chars[i])
            i += 1
        }
        return out
    }

    /// Tên bảng xuất hiện tại vị trí `i` (không phân biệt hoa/thường, không phải
    /// phần của tên dài hơn: ký tự trước không phải chữ/số/`_`/`\`/`.`/`]`).
    static func matchesTableName(_ chars: [Character], at i: Int, table: String) -> Bool {
        guard i + table.count <= chars.count else { return false }
        if i > 0 {
            let prev = chars[i - 1]
            if prev.isLetter || prev.isNumber || prev == "_" || prev == "." || prev == "\\" || prev == "]" { return false }
        }
        let name = table.map { $0.lowercased() }
        return chars[i..<(i + table.count)].map { $0.lowercased() } == name
    }

    /// Dấu phân cách được phép đứng sau tên bảng trần (không gồm `(` tên hàm, `:` vùng).
    static func isStructuredRefDelimiter(_ c: Character) -> Bool {
        ",)+-*/^&=<>%;".contains(c)
    }

    /// Đổi tên cột trong một nhóm `[...]` (vd `Gia`, `@Gia`, `[#This Row],[Gia]`,
    /// `['Gia ban']`). Trả về nhóm mới, hoặc nil nếu không đổi/không nhận dạng được.
    static func renameColumnInGroup(_ group: String, old: String, new: String) -> String? {
        // Dạng cột trần: toàn bộ nhóm là một tên cột (`Gia`, `@Gia`, `'Gia ban'`).
        if !group.hasPrefix("[") {
            let at = group.hasPrefix("@")
            let rawName = at ? String(group.dropFirst()) : group
            guard unquoteStructuredName(rawName) == old else { return nil }
            return (at ? "@" : "") + quoteStructuredName(new)
        }
        var result = ""
        var i = group.startIndex
        var changed = false
        while i < group.endIndex {
            guard group[i] == "[" else { return nil }
            guard let close = group[i...].firstIndex(of: "]") else { return nil }
            let item = String(group[group.index(after: i)..<close])
            if item.hasPrefix("#") {
                result += "[\(item)]"
            } else {
                let at = item.hasPrefix("@")
                let rawName = at ? String(item.dropFirst()) : item
                let colName = Self.unquoteStructuredName(rawName)
                if colName == old {
                    result += "[\(at ? "@" : "")\(Self.quoteStructuredName(new))]"
                    changed = true
                } else {
                    result += "[\(item)]"
                }
            }
            i = group.index(after: close)
            if i < group.endIndex, group[i] == "," {
                result += ","
                i = group.index(after: i)
            } else if i < group.endIndex {
                return nil
            }
        }
        return changed ? result : nil
    }

    /// Nhóm `[...]` có nhắc tới cột `column` không (kể cả dạng @, trích dẫn, #This Row).
    static func groupReferencesColumn(_ group: String, column: String) -> Bool {
        // Dạng cột trần: toàn bộ nhóm là một tên cột (`Gia`, `@Gia`, `'Gia ban'`).
        if !group.hasPrefix("[") {
            let rawName = group.hasPrefix("@") ? String(group.dropFirst()) : group
            return unquoteStructuredName(rawName) == column
        }
        var i = group.startIndex
        while i < group.endIndex {
            guard group[i] == "[" else { return false }
            guard let close = group[i...].firstIndex(of: "]") else { return false }
            let item = String(group[group.index(after: i)..<close])
            if !item.hasPrefix("#") {
                let rawName = item.hasPrefix("@") ? String(item.dropFirst()) : item
                if unquoteStructuredName(rawName) == column { return true }
            }
            i = group.index(after: close)
            if i < group.endIndex, group[i] == "," { i = group.index(after: i) }
            else if i < group.endIndex { return false }
        }
        return false
    }

    /// Bỏ cặp nháy đơn bao ngoài (kèm giải thoát `''` → `'`).
    static func unquoteStructuredName(_ s: String) -> String {
        guard s.hasPrefix("'"), s.hasSuffix("'"), s.count >= 2 else { return s }
        return String(s.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
    }

    /// Trích dẫn tên cột khi chứa khoảng trắng/ký tự đặc biệt (thoát `'` thành `''`).
    static func quoteStructuredName(_ name: String) -> String {
        let needsQuote = name.isEmpty || name.hasPrefix("@")
            || name.contains(where: { $0.isWhitespace || "[]#,@'".contains($0) })
        guard needsQuote else { return name }
        return "'" + name.replacingOccurrences(of: "'", with: "''") + "'"
    }

    /// Viết lại mọi tham chiếu cấu trúc tới bảng `oldName` thành `newName`
    /// trong công thức toàn workbook + tên đã định nghĩa. Trả về true nếu có đổi.
    @discardableResult
    func renameStructuredRefs(table oldName: String, to newName: String) throws -> Bool {
        var changed = false
        for sheet in sheets {
            guard let ws = try? worksheet(named: sheet.name) else { continue }
            let rewrote = ws.rewriteFormulas { formula in
                Self.mapStructuredRefs(in: formula, table: oldName) { group in
                    guard let g = group else { return newName }
                    return newName + "[" + g + "]"
                }
            }
            if rewrote { changed = true }
        }
        for dn in definedNames {
            let newFormula = Self.mapStructuredRefs(in: dn.formula, table: oldName) { group in
                guard let g = group else { return newName }
                return newName + "[" + g + "]"
            }
            if newFormula != dn.formula {
                let localSheet = dn.localSheetIndex.flatMap { sheets.indices.contains($0) ? sheets[$0].name : nil }
                try defineName(dn.name, formula: newFormula, localSheet: localSheet, hidden: dn.hidden)
                changed = true
            }
        }
        if changed { invalidateCalcChain(); requestRecalculation() }
        return changed
    }

    /// Đổi tên cột trong mọi tham chiếu cấu trúc tới bảng (cả công thức hàng tổng).
    @discardableResult
    func renameTableColumnRefs(table tableName: String, column oldName: String, to newName: String) throws -> Bool {
        var changed = false
        for sheet in sheets {
            guard let ws = try? worksheet(named: sheet.name) else { continue }
            let rewrote = ws.rewriteFormulas { formula in
                Self.mapStructuredRefs(in: formula, table: tableName) { group in
                    guard let g = group else { return nil }
                    guard let renamed = Self.renameColumnInGroup(g, old: oldName, new: newName) else { return nil }
                    return tableName + "[" + renamed + "]"
                }
            }
            if rewrote { changed = true }
        }
        for dn in definedNames {
            let newFormula = Self.mapStructuredRefs(in: dn.formula, table: tableName) { group in
                guard let g = group else { return nil }
                guard let renamed = Self.renameColumnInGroup(g, old: oldName, new: newName) else { return nil }
                return tableName + "[" + renamed + "]"
            }
            if newFormula != dn.formula {
                let localSheet = dn.localSheetIndex.flatMap { sheets.indices.contains($0) ? sheets[$0].name : nil }
                try defineName(dn.name, formula: newFormula, localSheet: localSheet, hidden: dn.hidden)
                changed = true
            }
        }
        if changed { invalidateCalcChain(); requestRecalculation() }
        return changed
    }

    /// Thay mọi tham chiếu cấu trúc tới bảng (hoặc tới một cột của bảng) bằng `#REF!`.
    /// Dùng khi bảng/cột bị xóa hẳn khỏi sheet.
    @discardableResult
    func invalidateStructuredRefs(table tableName: String, column: String? = nil) throws -> Bool {
        var changed = false
        for sheet in sheets {
            guard let ws = try? worksheet(named: sheet.name) else { continue }
            let rewrote = ws.rewriteFormulas { formula in
                Self.mapStructuredRefs(in: formula, table: tableName) { group in
                    guard let g = group else { return "#REF!" }
                    if let col = column {
                        guard Self.groupReferencesColumn(g, column: col) else { return nil }
                        return "#REF!"
                    }
                    return "#REF!"
                }
            }
            if rewrote { changed = true }
        }
        for dn in definedNames {
            let newFormula = Self.mapStructuredRefs(in: dn.formula, table: tableName) { group in
                guard let g = group else { return "#REF!" }
                if let col = column {
                    guard Self.groupReferencesColumn(g, column: col) else { return nil }
                    return "#REF!"
                }
                return "#REF!"
            }
            if newFormula != dn.formula {
                let localSheet = dn.localSheetIndex.flatMap { sheets.indices.contains($0) ? sheets[$0].name : nil }
                try defineName(dn.name, formula: newFormula, localSheet: localSheet, hidden: dn.hidden)
                changed = true
            }
        }
        if changed { invalidateCalcChain(); requestRecalculation() }
        return changed
    }

    /// Gỡ một bảng khỏi sheet: xóa phần table + quan hệ + mục `<tableParts>`
    /// (cập nhật `count`); phần tử rỗng cũng bị xóa.
    func removeTable(_ tablePart: PartName, from ws: Worksheet) throws {
        let rels = try package.relationships(of: ws.part)
        // Lấy rId TRƯỚC khi gỡ quan hệ — tra rels sau khi gỡ sẽ không thấy nữa.
        let rid = rels.all.first(where: { rels.targetPart($0) == tablePart })?.id
        if let rid { rels.remove(id: rid) }
        package.removePart(tablePart)
        if let partsEl = ws.document.root.firstChild(NS.s, "tableParts") {
            for item in partsEl.children(NS.s, "tablePart") {
                guard let itemRid = item.attribute("id", in: NS.r), itemRid == rid else { continue }
                item.removeFromParent()
            }
            let remaining = partsEl.children(NS.s, "tablePart")
            if remaining.isEmpty { partsEl.removeFromParent() }
            else { partsEl.setAttribute("count", String(remaining.count)) }
        }
        package.markModified(ws.part)
    }

    /// Điều chỉnh tham chiếu pivot (vị trí + nguồn cache) theo phép biến đổi
    /// đã dùng cho cột/hàng (vd `adjustColumns`/`adjustRows`). Quét mọi pivot
    /// của workbook: vị trí chỉ đổi khi pivot nằm trên sheet đang sửa; nguồn
    /// cache đổi khi nguồn thuộc sheet đang sửa (pivot và nguồn có thể khác sheet).
    /// Kết quả chứa `#REF!` thì bỏ qua.
    func adjustPivotReferences(sheet ws: Worksheet, using transform: (String) -> String) throws {
        for s in sheets where s.kind == .worksheet {
            guard let sheet = try? worksheet(named: s.name) else { continue }
            for pivotPart in try package.relatedParts(from: sheet.part, .pivotTable) where package.hasPart(pivotPart) {
                guard let pivotDoc = try? package.xml(pivotPart),
                      pivotDoc.root.localName == "pivotTableDefinition" else { continue }
                var pivotChanged = false
                if sheet.part == ws.part, let loc = pivotDoc.root.firstChild(NS.s, "location"),
                   let ref = loc.attribute("ref") {
                    let newRef = transform(ref)
                    if newRef != ref, !newRef.contains("#REF!") {
                        loc.setAttribute("ref", newRef)
                        pivotChanged = true
                    }
                }
                if let cachePart = try package.relatedPart(from: pivotPart, .pivotCacheDefinition),
                   package.hasPart(cachePart), let cacheDoc = try? package.xml(cachePart),
                   cacheDoc.root.localName == "pivotCacheDefinition",
                   let source = cacheDoc.root.firstChild(NS.s, "cacheSource")?.firstChild(NS.s, "worksheetSource"),
                   let sheetName = source.attribute("sheet"),
                   let srcSheet = try? worksheet(named: sheetName), srcSheet.part == ws.part,
                   let ref = source.attribute("ref") {
                    let newRef = transform(ref)
                    if newRef != ref, !newRef.contains("#REF!") {
                        source.setAttribute("ref", newRef)
                        // refreshOnLoad là thuộc tính của pivotCacheDefinition.
                        cacheDoc.root.setAttribute("refreshOnLoad", "1")
                        package.markModified(cachePart)
                        pivotChanged = true
                    }
                }
                if pivotChanged { package.markModified(pivotPart) }
            }
        }
    }
}

// MARK: - Pivot table (đọc + sửa)

extension Worksheet {
    /// Mọi pivot table của sheet theo thứ tự tài liệu.
    public var pivotTables: [PivotTableInfo] {
        guard let parts = try? workbook.package.relatedParts(from: part, .pivotTable) else { return [] }
        return parts.compactMap { p in
            guard workbook.package.hasPart(p), let doc = try? workbook.package.xml(p),
                  doc.root.localName == "pivotTableDefinition",
                  let name = doc.root.attribute("name"),
                  let cacheId = Int(doc.root.attribute("cacheId") ?? ""),
                  let loc = doc.root.firstChild(NS.s, "location"),
                  let locRef = loc.attribute("ref").flatMap(CellRange.init) else { return nil }
            var sourceSheet: String?
            var sourceRef: CellRange?
            if let cachePart = try? workbook.package.relatedPart(from: p, .pivotCacheDefinition),
               workbook.package.hasPart(cachePart),
               let cacheDoc = try? workbook.package.xml(cachePart),
               let source = cacheDoc.root.firstChild(NS.s, "cacheSource")?.firstChild(NS.s, "worksheetSource") {
                sourceSheet = source.attribute("sheet")
                sourceRef = source.attribute("ref").flatMap(CellRange.init)
            }
            return PivotTableInfo(name: name, cacheId: cacheId, location: locRef,
                                  sourceSheet: sourceSheet, sourceRef: sourceRef,
                                  styleName: doc.root.firstChild(NS.s, "pivotTableStyleInfo")?.attribute("name"))
        }
    }

    /// Đổi tên pivot table (không được rỗng hoặc chứa `[`/`]`).
    public func renamePivotTable(_ oldName: String, to newName: String) throws {
        guard oldName != newName else { return }
        guard !newName.isEmpty, !newName.contains("["), !newName.contains("]") else {
            throw SpreadsheetError.invalidSetting("tên pivot table không được rỗng hoặc chứa [ ]")
        }
        guard pivotTables.contains(where: { $0.name == oldName }) else {
            throw SpreadsheetError.invalidSetting("không có pivot table tên \(oldName)")
        }
        guard !pivotTables.contains(where: { $0.name == newName }) else {
            throw SpreadsheetError.invalidSetting("đã có pivot table tên \(newName)")
        }
        let (part, doc) = try pivotDocument(oldName)
        doc.root.setAttribute("name", newName)
        workbook.package.markModified(part)
    }

    /// Đổi nguồn dữ liệu của pivot table (sheet + vùng trong cache definition);
    /// đặt `refreshOnLoad="1"` để Excel/LibreOffice nạp lại cache khi mở.
    /// Cache cũ (records/sharedItems) coi như lỗi thời cho tới lần refresh đó.
    public func updatePivotDataSource(_ pivotName: String, sheet: String, ref: CellRange) throws {
        guard (try? workbook.worksheet(named: sheet)) != nil else {
            throw SpreadsheetError.invalidSetting("không có sheet tên \(sheet)")
        }
        let (pivotPart, _) = try pivotDocument(pivotName)
        guard let cachePart = try workbook.package.relatedPart(from: pivotPart, .pivotCacheDefinition),
              workbook.package.hasPart(cachePart) else {
            throw SpreadsheetError.invalidSetting("pivot table \(pivotName) không có cache definition")
        }
        let cacheDoc = try workbook.package.xml(cachePart)
        guard let source = cacheDoc.root.firstChild(NS.s, "cacheSource")?.firstChild(NS.s, "worksheetSource") else {
            throw SpreadsheetError.invalidSetting("pivot table \(pivotName) không dùng nguồn worksheet")
        }
        source.setAttribute("sheet", sheet)
        source.setAttribute("ref", ref.description)
        // refreshOnLoad là thuộc tính của pivotCacheDefinition (không phải của
        // pivotTableDefinition): báo Excel/LibreOffice nạp lại cache khi mở.
        cacheDoc.root.setAttribute("refreshOnLoad", "1")
        workbook.package.markModified(cachePart)
        workbook.package.markModified(pivotPart)
    }

    /// Tìm phần pivot table theo tên.
    func pivotDocument(_ name: String) throws -> (part: PartName, doc: XDocument) {
        let parts = try workbook.package.relatedParts(from: part, .pivotTable)
        for p in parts {
            guard workbook.package.hasPart(p), let doc = try? workbook.package.xml(p),
                  doc.root.localName == "pivotTableDefinition",
                  doc.root.attribute("name") == name else { continue }
            return (p, doc)
        }
        throw SpreadsheetError.invalidSetting("không có pivot table tên \(name)")
    }
}

// MARK: - Biểu đồ (đọc + sửa)

extension Worksheet {
    /// Mọi biểu đồ gắn trên sheet theo thứ tự tài liệu (theo quan hệ chart của drawing).
    public var charts: [ChartInfo] {
        var out: [ChartInfo] = []
        guard let drawingParts = try? workbook.package.relatedParts(from: part, .drawing) else { return [] }
        for d in drawingParts {
            guard workbook.package.hasPart(d),
                  let rels = try? workbook.package.relationships(of: d) else { continue }
            for rel in rels.filter(.chart) {
                guard let chartPart = rels.targetPart(rel), workbook.package.hasPart(chartPart),
                      let cdoc = try? workbook.package.xml(chartPart),
                      cdoc.root.localName == "chartSpace" else { continue }
                let chartEl = cdoc.root.firstChild(NS.c, "chart")
                let title = chartEl?.firstChild(NS.c, "title").flatMap { Self.chartTitleText($0) }
                var seriesCount = 0
                chartEl?.firstChild(NS.c, "plotArea")?.forEachDescendant { e in
                    if e.localName == "ser" { seriesCount += 1 }
                }
                out.append(ChartInfo(part: chartPart.description, title: title, seriesCount: seriesCount))
            }
        }
        return out
    }

    /// Đặt tiêu đề biểu đồ (rich text). Tiêu đề liên kết cũ (strRef) được thay bằng
    /// rich text; `autoTitleDeleted` đặt về 0 để tiêu đề hiện ra.
    public func setChartTitle(chart index: Int, title: String) throws {
        let (part, doc) = try chartDocument(index: index)
        let qualifyC: (String) -> String = { doc.root.qualifiedName($0, in: NS.c).name }
        let qualifyA: (String) -> String = { doc.root.qualifiedName($0, in: NS.a).name }
        guard let chartEl = doc.root.firstChild(NS.c, "chart") else {
            throw SpreadsheetError.invalidSetting("phần chart thiếu phần tử chart")
        }
        let chartOrder = ["title", "autoTitleDeleted", "pivotFmts", "view3D", "floor", "sideWall", "backWall",
                          "plotArea", "plotVisOnly", "dispBlanksAs", "showDLblsOverMax", "extLst"]
        let titleEl = chartEl.firstChild(NS.c, "title") ?? {
            let e = XElement(name: qualifyC("title"))
            chartEl.insertChild(e, schemaOrder: chartOrder)
            return e
        }()
        titleEl.removeChildren(where: { $0.element?.localName == "tx" })
        let tx = XElement(name: qualifyC("tx"))
        let rich = XElement(name: qualifyC("rich"))
        rich.append(XElement(name: qualifyA("bodyPr")))
        rich.append(XElement(name: qualifyA("lstStyle")))
        let p = XElement(name: qualifyA("p"))
        let r = XElement(name: qualifyA("r"))
        r.append(XElement(name: qualifyA("t"), children: [.text(title)]))
        p.append(r)
        rich.append(p)
        tx.append(rich)
        titleEl.insertChild(tx, schemaOrder: ["tx", "layout", "overlay", "spPr", "txPr", "extLst"])
        if let atd = chartEl.firstChild(NS.c, "autoTitleDeleted") {
            atd.setAttribute("val", "0")
        } else {
            let atd = XElement(name: qualifyC("autoTitleDeleted"), attributes: [XAttribute(name: "val", value: "0")])
            chartEl.insertChild(atd, schemaOrder: chartOrder)
        }
        workbook.package.markModified(part)
    }

    /// Đổi công thức của một series: tiêu đề (`tx`), trục phân loại (`cat`) và/hoặc
    /// giá trị (`val`). Cache cũ (strCache/numCache/numLit) bị xóa để Excel/LibreOffice
    /// tính lại khi mở. `cat` giữ loại ref cũ (strRef/numRef); thiếu thì tạo strRef.
    public func updateChartSeries(chart index: Int, series: Int, titleFormula: String? = nil, categoriesFormula: String? = nil, valuesFormula: String? = nil) throws {
        let (part, doc) = try chartDocument(index: index)
        let qualifyC: (String) -> String = { doc.root.qualifiedName($0, in: NS.c).name }
        guard let plotArea = doc.root.firstChild(NS.c, "chart")?.firstChild(NS.c, "plotArea") else {
            throw SpreadsheetError.invalidSetting("phần chart thiếu plotArea")
        }
        var sers: [XElement] = []
        plotArea.forEachDescendant { e in if e.localName == "ser" { sers.append(e) } }
        guard sers.indices.contains(series) else {
            throw SpreadsheetError.invalidSetting("biểu đồ không có series số \(series)")
        }
        let ser = sers[series]
        let serOrder = ["idx", "order", "tx", "spPr", "marker", "dPt", "dLbls", "trendline", "errBars", "cat", "val", "smooth"]
        if let tf = titleFormula {
            let tx = ser.firstChild(NS.c, "tx") ?? {
                let e = XElement(name: qualifyC("tx"))
                ser.insertChild(e, schemaOrder: serOrder)
                return e
            }()
            let strRef = tx.firstChild(NS.c, "strRef") ?? {
                let e = XElement(name: qualifyC("strRef"))
                tx.insertChild(e, schemaOrder: ["strRef", "v"])
                return e
            }()
            Self.setChartFormula(strRef, formula: tf, qualify: qualifyC)
        }
        if let cf = categoriesFormula {
            let cat = ser.firstChild(NS.c, "cat") ?? {
                let e = XElement(name: qualifyC("cat"))
                ser.insertChild(e, schemaOrder: serOrder)
                return e
            }()
            Self.setChartCategoryFormula(cat, formula: cf, qualify: qualifyC)
        }
        if let vf = valuesFormula {
            let val = ser.firstChild(NS.c, "val") ?? {
                let e = XElement(name: qualifyC("val"))
                ser.insertChild(e, schemaOrder: serOrder)
                return e
            }()
            let numRef = val.firstChild(NS.c, "numRef") ?? {
                let e = XElement(name: qualifyC("numRef"))
                val.insertChild(e, schemaOrder: ["numRef", "numLit"])
                return e
            }()
            Self.setChartFormula(numRef, formula: vf, qualify: qualifyC)
        }
        workbook.package.markModified(part)
    }

    /// Tiêu đề biểu đồ dạng rich text (nối các `<a:t>`); tiêu đề liên kết (strRef) đọc là nil.
    static func chartTitleText(_ titleEl: XElement) -> String? {
        guard let tx = titleEl.firstChild(NS.c, "tx"), let rich = tx.firstChild(NS.c, "rich") else { return nil }
        var texts: [String] = []
        rich.forEachDescendant { e in if e.localName == "t" { texts.append(e.textContent) } }
        return texts.isEmpty ? nil : texts.joined()
    }

    /// Tìm phần chart thứ `index` (cùng thứ tự với `charts`).
    func chartDocument(index: Int) throws -> (part: PartName, doc: XDocument) {
        var found: [(PartName, XDocument)] = []
        guard let drawingParts = try? workbook.package.relatedParts(from: part, .drawing) else {
            throw SpreadsheetError.invalidSetting("sheet không có biểu đồ nào")
        }
        for d in drawingParts {
            guard workbook.package.hasPart(d),
                  let rels = try? workbook.package.relationships(of: d) else { continue }
            for rel in rels.filter(.chart) {
                guard let chartPart = rels.targetPart(rel), workbook.package.hasPart(chartPart),
                      let cdoc = try? workbook.package.xml(chartPart),
                      cdoc.root.localName == "chartSpace" else { continue }
                found.append((chartPart, cdoc))
            }
        }
        guard found.indices.contains(index) else {
            throw SpreadsheetError.invalidSetting("không có biểu đồ số \(index)")
        }
        return found[index]
    }

    /// Ghi `c:f` mới vào strRef/numRef, xóa cache cũ để ứng dụng đọc tính lại khi mở.
    static func setChartFormula(_ refEl: XElement, formula: String, qualify: (String) -> String) {
        let f = refEl.firstChild(NS.c, "f") ?? {
            let e = XElement(name: qualify("f"))
            refEl.insertChild(e, schemaOrder: ["f", "strCache", "numCache", "numLit", "extLst"])
            return e
        }()
        f.setText(formula)
        refEl.removeChildren(where: { $0.element.map { ["strCache", "numCache", "numLit"].contains($0.localName) } ?? false })
    }

    /// Ghi công thức trục phân loại: giữ loại ref cũ (strRef/numRef); thiếu thì tạo strRef.
    static func setChartCategoryFormula(_ cat: XElement, formula: String, qualify: (String) -> String) {
        if let strRef = cat.firstChild(NS.c, "strRef") {
            Self.setChartFormula(strRef, formula: formula, qualify: qualify)
            return
        }
        if let numRef = cat.firstChild(NS.c, "numRef") {
            Self.setChartFormula(numRef, formula: formula, qualify: qualify)
            return
        }
        let strRef = XElement(name: qualify("strRef"))
        cat.insertChild(strRef, schemaOrder: ["numRef", "numLit", "strRef", "strLit", "multiLvlStrRef", "extLst"])
        Self.setChartFormula(strRef, formula: formula, qualify: qualify)
    }
}
