import Foundation
import OOXMLZip
import OOXMLPackage

public struct SheetInfo: Equatable, Sendable {
    public enum Kind: Sendable { case worksheet, chartsheet, other }
    public let name: String
    public let sheetId: Int
    public let state: String // visible | hidden | veryHidden
    public let part: PartName?
    public let kind: Kind
}

public struct DefinedName: Equatable, Sendable {
    public let name: String
    public let localSheetIndex: Int?
    public let formula: String
    public let hidden: Bool
}

public enum CalcMode: String, Sendable {
    case automatic
    case automaticExceptTables = "autoNoTable"
    case manual
}

public enum SheetThemePreset: Sendable {
    case ocean
}

/// Sổ tính XLSX/XLSM/XLTX. Mở → sửa → `save()`: chỉ các phần bị sửa được ghi lại.
public final class Workbook {
    public let package: OPCPackage
    public let workbookPart: PartName
    let document: XDocument
    public private(set) var sharedStrings: SharedStrings?
    /// Bảng chuỗi chia sẻ LƯỜI (chỉ có khi mở bằng `lazyModel: true`):
    /// lúc mở chỉ quét chỉ mục offset, không parse DOM `<sst>`.
    /// Khi có nó, `sharedStrings` (eager) giữ `nil`.
    var lazySharedStrings: LazySharedStrings?
    private var lazySharedStringsPart: PartName?
    /// Mở bằng đường lười (`lazyModel: true`) hay đường eager mặc định.
    public private(set) var isLazyModel = false
    public let styles: StyleSheet?
    private final class WeakSheet { weak var sheet: Worksheet?; init(_ s: Worksheet) { sheet = s } }
    /// Cache yếu (tránh vòng tham chiếu): mọi sửa đổi nằm trong DOM của gói, nên tạo lại Worksheet luôn nhất quán.
    private var loaded: [PartName: WeakSheet] = [:]
    private var calcChainInvalid = false
    private var needsRecalculation = false
    /// Khi đã sửa giá trị/công thức, đặt calcPr fullCalcOnLoad="1" để Excel tính lại giá trị đệm khi mở.
    public var forceFullCalculationOnLoad = true

    public convenience init(contentsOf url: URL) throws {
        try self.init(package: OPCPackage(contentsOf: url))
    }

    /// Mở LƯỜI: bỏ kiểm tra toàn gói lúc mở (chỉ parse phần được truy cập). Kết quả giống `init(contentsOf:)`.
    public convenience init(contentsOf url: URL, deferValidation: Bool) throws {
        try self.init(package: OPCPackage(contentsOf: url, deferValidation: deferValidation))
    }

    public convenience init(data: Data) throws {
        try self.init(package: OPCPackage(data: data))
    }

    public convenience init(data: Data, deferValidation: Bool) throws {
        try self.init(package: OPCPackage(data: data, deferValidation: deferValidation))
    }

    /// Mở LƯỜI THEO MÔ HÌNH (opt-in, gói M2b giai đoạn A — issue #10):
    /// bảng chuỗi chia sẻ chỉ quét chỉ mục offset, không parse DOM `<sst>`
    /// lúc mở; chuỗi chỉ giải mã khi ô đọc tới. Mặc định eager giữ nguyên.
    /// `deferValidation` vẫn áp dụng như đường mở lười (`init(contentsOf:deferValidation:)`).
    public convenience init(contentsOf url: URL, deferValidation: Bool, lazyModel: Bool) throws {
        try self.init(package: OPCPackage(contentsOf: url, deferValidation: deferValidation), lazyModel: lazyModel)
    }

    /// Như trên, mở từ dữ liệu trong bộ nhớ.
    public convenience init(data: Data, deferValidation: Bool, lazyModel: Bool) throws {
        try self.init(package: OPCPackage(data: data, deferValidation: deferValidation), lazyModel: lazyModel)
    }

    public init(package: OPCPackage, lazyModel: Bool = false) throws {
        self.package = package
        self.isLazyModel = lazyModel
        guard let main = try? package.mainDocumentPart(), package.hasPart(main) else { throw SpreadsheetError.notASpreadsheet }
        workbookPart = main
        document = try package.xml(main)
        guard document.root.is(NS.s, "workbook") else { throw SpreadsheetError.notASpreadsheet }
        if let p = try package.relatedPart(from: main, .sharedStrings), package.hasPart(p) {
            if lazyModel {
                // Chỉ lấy byte thô của part, KHÔNG parse DOM `<sst>` lúc mở.
                lazySharedStrings = try LazySharedStrings(data: package.data(of: p))
                lazySharedStringsPart = p
            } else {
                sharedStrings = try SharedStrings(package: package, part: p)
            }
        }
        if let p = try package.relatedPart(from: main, .styles), package.hasPart(p) {
            styles = try StyleSheet(package: package, part: p)
        } else {
            styles = nil
        }
    }

    // MARK: Tạo mới từ trống (GĐ A soạn thảo)

    /// Tạo workbook trống mới: một sheet "Sheet1", styles + theme tối thiểu theo ECMA-376.
    /// Gói tạo ra lưu được bằng `save()` hiện có và mở lại được bằng chính thư viện.
    /// `sharedStrings.xml` không có sẵn — được tạo khi ghi chuỗi đầu tiên (như Excel).
    public static func new() throws -> Workbook {
        let package = OPCPackage()
        let workbookPart = PartName("/xl/workbook.xml")
        let sheetPart = PartName("/xl/worksheets/sheet1.xml")
        let stylesPart = PartName("/xl/styles.xml")
        let themePart = PartName("/xl/theme/theme1.xml")
        let corePart = PartName("/docProps/core.xml")
        let appPart = PartName("/docProps/app.xml")

        // Quan hệ trước để lấy đúng rId cho <sheet r:id="…"> trong workbook.xml.
        let sheetRid = try package.relationships(of: workbookPart).add(.worksheet, to: sheetPart, reuseExisting: false)
        try package.relationships(of: workbookPart).add(.styles, to: stylesPart, reuseExisting: false)
        try package.relationships(of: workbookPart).add(.theme, to: themePart, reuseExisting: false)

        let doc = try XDocument(string: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="\(NS.s.primaryURI)" xmlns:r="\(NS.r.primaryURI)"><bookViews><workbookView/></bookViews><sheets><sheet name="Sheet1" sheetId="1" r:id="\(sheetRid)"/></sheets></workbook>
        """)
        package.setXML(doc, for: workbookPart, contentType: ContentType.workbook)

        // Cùng mẫu sheet rỗng mà `addWorksheet(named:)` vẫn dùng.
        let sheet = try XDocument(string: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="\(NS.s.primaryURI)" xmlns:r="\(NS.r.primaryURI)"><dimension ref="A1"/><sheetViews><sheetView workbookViewId="0"/></sheetViews><sheetFormatPr defaultRowHeight="15"/><sheetData/><pageMargins left="0.7" right="0.7" top="0.75" bottom="0.75" header="0.3" footer="0.3"/></worksheet>
        """)
        package.setXML(sheet, for: sheetPart, contentType: ContentType.worksheet)

        package.setXML(try minimalStyles(), for: stylesPart, contentType: ContentType.spreadsheetStyles)
        package.setXML(try BlankDocument.themeDocument(), for: themePart, contentType: ContentType.theme)
        package.setXML(try BlankDocument.corePropertiesDocument(), for: corePart, contentType: ContentType.coreProperties)
        package.setXML(try minimalAppProperties(), for: appPart, contentType: ContentType.extendedProperties)

        let rootRels = try package.relationships(of: .root)
        rootRels.add(.officeDocument, to: workbookPart)
        rootRels.add(.coreProperties, to: corePart)
        rootRels.add(.extendedProperties, to: appPart)

        return try Workbook(package: package)
    }

    /// styles.xml tối thiểu chuẩn của Excel: 1 phông Calibri 11, 2 fill, 1 border, 1 xf + style Normal.
    private static func minimalStyles() throws -> XDocument {
        try XDocument(string: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <styleSheet xmlns="\(NS.s.primaryURI)"><fonts count="1"><font><sz val="11"/><color theme="1"/><name val="Calibri"/><family val="2"/><scheme val="minor"/></font></fonts><fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills><borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/></cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>
        """)
    }

    /// docProps/app.xml với TitlesOfParts/HeadingPairs cho 1 sheet — để `updateAppTitles` giữ đúng khi thêm/đổi tên sheet.
    private static func minimalAppProperties() throws -> XDocument {
        try XDocument(string: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties" xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes"><Application>Microsoft Excel</Application><DocSecurity>0</DocSecurity><ScaleCrop>false</ScaleCrop><HeadingPairs><vt:vector size="2" baseType="variant"><vt:variant><vt:lpstr>Worksheets</vt:lpstr></vt:variant><vt:variant><vt:i4>1</vt:i4></vt:variant></vt:vector></HeadingPairs><TitlesOfParts><vt:vector size="1" baseType="lpstr"><vt:lpstr>Sheet1</vt:lpstr></vt:vector></TitlesOfParts><AppVersion>16.0300</AppVersion></Properties>
        """)
    }

    // MARK: Sheet

    private var sheetsElement: XElement? { document.root.firstChild(NS.s, "sheets") }

    public var sheets: [SheetInfo] {
        guard let rels = try? package.relationships(of: workbookPart) else { return [] }
        return (sheetsElement?.children(NS.s, "sheet") ?? []).map { s in
            let rid = s.attribute("id", in: NS.r)
            let rel = rid.flatMap { rels[$0] }
            let kind: SheetInfo.Kind
            if let rel, RelationshipType.worksheet.matches(rel.type) { kind = .worksheet }
            else if let rel, RelationshipType.chartsheet.matches(rel.type) { kind = .chartsheet }
            else { kind = .other }
            return SheetInfo(name: s.attribute("name") ?? "", sheetId: Int(s.attribute("sheetId") ?? "") ?? 0,
                             state: s.attribute("state") ?? "visible", part: rel.flatMap(rels.targetPart), kind: kind)
        }
    }

    public var sheetNames: [String] { sheets.map(\.name) }

    /// Đặt sheet ở trạng thái hiện, ẩn hoặc ẩn sâu.
    /// Workbook luôn cần có ít nhất một sheet ở trạng thái hiện.
    /// Dùng `sheets` để đọc lại trạng thái sau khi cập nhật.
    public func setSheetState(named name: String, state: SheetState) throws {
        let all = sheets
        let elements = sheetsElement?.children(NS.s, "sheet") ?? []
        guard let index = all.firstIndex(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }),
              elements.indices.contains(index) else {
            throw SpreadsheetError.sheetNotFound(name)
        }
        let element = elements[index]
        if state != .visible && all.enumerated().filter({ $0.offset != index }).allSatisfy({ $0.element.state != "visible" }) {
            throw SpreadsheetError.cannotDeleteLastVisibleSheet
        }
        let value = state == .visible ? nil : state.rawValue
        guard element.attribute("state") != value else { return }
        if let value { element.setAttribute("state", value) } else { element.removeAttribute("state") }
        package.markModified(workbookPart)
    }

    /// Ghi chế độ tính toán OOXML. OOXMLKit không tự tính công thức; chế độ áp dụng khi mở bằng ứng dụng bảng tính.
    public func setCalculationOptions(calcMode: CalcMode, iterate: Bool, date1904: Bool) throws {
        let calcPr = document.root.firstChild(NS.s, "calcPr") ?? {
            let element = XElement(name: document.root.qualifiedName("calcPr", in: NS.s).name)
            document.root.insertChild(element, schemaOrder: Workbook.workbookOrder)
            return element
        }()
        calcPr.setAttribute("calcMode", calcMode.rawValue)
        calcPr.setAttribute("iterate", iterate ? "1" : "0")
        let workbookPr = document.root.firstChild(NS.s, "workbookPr") ?? {
            let element = XElement(name: document.root.qualifiedName("workbookPr", in: NS.s).name)
            document.root.insertChild(element, schemaOrder: Workbook.workbookOrder)
            return element
        }()
        workbookPr.setAttribute("date1904", date1904 ? "1" : "0")
        package.markModified(workbookPart)
    }

    /// Áp dụng bảng màu xanh dương cho chủ đề workbook; giữ nguyên hiệu ứng và phần mở rộng không liên quan.
    public func setTheme(preset: SheetThemePreset) throws {
        guard let themePart = try package.relatedPart(from: workbookPart, .theme), package.hasPart(themePart) else {
            throw SpreadsheetError.invalidSetting("workbook không có phần theme để cập nhật")
        }
        let theme = try package.xml(themePart)
        let themeElements = theme.root.firstChild(NS.a, "themeElements") ?? {
            let element = XElement(name: theme.root.qualifiedName("themeElements", in: NS.a).name)
            theme.root.insertChild(element, schemaOrder: ["themeElements", "objectDefaults", "extraClrSchemeLst"])
            return element
        }()
        let colorScheme = themeElements.firstChild(NS.a, "clrScheme") ?? {
            let element = XElement(name: themeElements.qualifiedName("clrScheme", in: NS.a).name,
                                   attributes: [XAttribute(name: "name", value: "VN Office Ocean")])
            themeElements.insertChild(element, schemaOrder: ["clrScheme", "fontScheme", "fmtScheme"])
            return element
        }()
        let colors: [(String, String)] = [
            ("dk1", "000000"), ("lt1", "FFFFFF"), ("dk2", "1F1F1F"), ("lt2", "E7E6E6"),
            ("accent1", "0070C0"), ("accent2", "00B0F0"), ("accent3", "4472C4"),
            ("accent4", "70AD47"), ("accent5", "FFC000"), ("accent6", "ED7D31"),
            ("hlink", "0563C1"), ("folHlink", "954F72"),
        ]
        let colorOrder = ["dk1", "lt1", "dk2", "lt2", "accent1", "accent2", "accent3", "accent4", "accent5", "accent6", "hlink", "folHlink"]
        for (name, hex) in colors {
            for old in colorScheme.children(NS.a, name) { old.removeFromParent() }
            let color = XElement(name: colorScheme.qualifiedName(name, in: NS.a).name)
            color.append(XElement(name: color.qualifiedName("srgbClr", in: NS.a).name,
                                  attributes: [XAttribute(name: "val", value: hex)]))
            colorScheme.insertChild(color, schemaOrder: colorOrder)
        }
        for fontKind in ["majorFont", "minorFont"] {
            let fontScheme = themeElements.firstChild(NS.a, "fontScheme")
            if let font = fontScheme?.firstChild(NS.a, fontKind) {
                let latin = font.firstChild(NS.a, "latin") ?? {
                    let element = XElement(name: font.qualifiedName("latin", in: NS.a).name)
                    font.insertChild(element, schemaOrder: ["latin", "ea", "cs"])
                    return element
                }()
                latin.setAttribute("typeface", "Aptos")
            }
        }
        package.markModified(themePart)
    }

    /// Bật/tắt bảo vệ cấu trúc workbook bằng mật khẩu kiểu legacy SpreadsheetML nếu có.
    /// Hash mật khẩu 16-bit của định dạng này chỉ ngăn sửa nhầm, không mã hóa dữ liệu.
    public func setWorkbookProtection(lockStructure: Bool, password: String? = nil) throws {
        guard lockStructure || password == nil else {
            throw SpreadsheetError.invalidSetting("không thể đặt mật khẩu khi tắt bảo vệ workbook")
        }
        guard lockStructure else {
            document.root.firstChild(NS.s, "workbookProtection")?.removeFromParent()
            package.markModified(workbookPart)
            return
        }
        let protection = document.root.firstChild(NS.s, "workbookProtection") ?? {
            let element = XElement(name: document.root.qualifiedName("workbookProtection", in: NS.s).name)
            document.root.insertChild(element, schemaOrder: Workbook.workbookOrder)
            return element
        }()
        protection.setAttribute("lockStructure", "1")
        if let password { protection.setAttribute("workbookPassword", Self.legacyPasswordHash(password)) }
        else { protection.removeAttribute("workbookPassword") }
        package.markModified(workbookPart)
    }

    private static func legacyPasswordHash(_ password: String) -> String {
        var hash: UInt16 = 0
        for byte in password.utf16.reversed() {
            let rotate = (hash & 0x4000) != 0
            hash = (hash << 1) & 0x7fff
            if rotate { hash |= 1 }
            hash ^= byte
        }
        hash = ((hash & 0x4000) != 0 ? ((hash << 1) & 0x7fff) | 1 : (hash << 1) & 0x7fff)
        hash ^= UInt16(truncatingIfNeeded: password.utf16.count)
        hash ^= 0xCE4B
        return String(format: "%04X", hash)
    }

    /// Lưu vùng in cục bộ dưới tên định nghĩa OOXML chuẩn.
    /// `localSheetId` được tính theo thứ tự sheet hiện tại trong workbook.
    /// Phương thức này được gọi từ `Worksheet.setPrintArea(range:)`.
    func setPrintArea(range: CellRange, for worksheet: Worksheet) throws {
        guard let index = sheets.firstIndex(where: { $0.name.caseInsensitiveCompare(worksheet.name) == .orderedSame }) else {
            throw SpreadsheetError.sheetNotFound(worksheet.name)
        }
        let definedNamesElement = document.root.firstChild(NS.s, "definedNames") ?? {
            let element = XElement(name: document.root.qualifiedName("definedNames", in: NS.s).name)
            document.root.insertChild(element, schemaOrder: Workbook.workbookOrder)
            return element
        }()
        let existing = definedNamesElement.children(NS.s, "definedName").first {
            $0.attribute("name") == "_xlnm.Print_Area" && $0.attribute("localSheetId") == String(index)
        }
        let sheetName = worksheet.name.replacingOccurrences(of: "'", with: "''")
        func absolute(_ reference: CellReference) -> String {
            "$\(CellReference.columnName(reference.column))$\(reference.row)"
        }
        let first = absolute(range.start)
        let last = range.start == range.end ? "" : ":\(absolute(range.end))"
        let formula = "'\(sheetName)'!\(first)\(last)"
        if let existing {
            guard existing.textContent != formula else { return }
            existing.setText(formula)
        } else {
            let name = XElement(name: document.root.qualifiedName("definedName", in: NS.s).name, attributes: [
                XAttribute(name: "name", value: "_xlnm.Print_Area"), XAttribute(name: "localSheetId", value: String(index)),
            ])
            name.setText(formula)
            definedNamesElement.append(name)
        }
        package.markModified(workbookPart)
    }

    /// Viết lại CONCAT vô hướng trong mọi sheet thường của sổ (xem
    /// `Worksheet.rewriteLegacyConcat`). Trả về tổng số ô đã đổi.
    @discardableResult
    public func rewriteLegacyConcat() throws -> Int {
        var total = 0
        for (i, info) in sheets.enumerated() where info.kind == .worksheet {
            total += try worksheet(at: i).rewriteLegacyConcat()
        }
        return total
    }

    public func worksheet(named name: String) throws -> Worksheet {
        guard let info = sheets.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
            throw SpreadsheetError.sheetNotFound(name)
        }
        return try worksheet(info)
    }

    public func worksheet(at index: Int) throws -> Worksheet {
        let all = sheets
        guard all.indices.contains(index) else { throw SpreadsheetError.sheetNotFound("#\(index)") }
        return try worksheet(all[index])
    }

    private func worksheet(_ info: SheetInfo) throws -> Worksheet {
        guard info.kind == .worksheet, let part = info.part else { throw SpreadsheetError.notAWorksheet(info.name) }
        if let w = loaded[part]?.sheet { return w }
        let w = try Worksheet(workbook: self, name: info.name, part: part)
        loaded[part] = WeakSheet(w)
        return w
    }

    public var isDate1904: Bool {
        let v = document.root.firstChild(NS.s, "workbookPr")?.attribute("date1904")
        return v == "1" || v == "true"
    }

    public var definedNames: [DefinedName] {
        (document.root.firstChild(NS.s, "definedNames")?.children(NS.s, "definedName") ?? []).map {
            DefinedName(name: $0.attribute("name") ?? "", localSheetIndex: $0.attribute("localSheetId").flatMap { Int($0) },
                        formula: $0.textContent, hidden: $0.attribute("hidden") == "1")
        }
    }

    // MARK: Tên định nghĩa (M7 lát 31)

    /// Thêm hoặc cập nhật một tên định nghĩa (named range) do người dùng đặt, ghi vào
    /// `xl/workbook.xml` để `save()` giữ lại (mở lại vẫn thấy; `FormulaEngine(workbook:)` nạp để tính).
    /// - Parameters:
    ///   - name: tên theo quy tắc Excel (không giống địa chỉ ô, không khoảng trắng, không tiền tố `_xlnm`).
    ///   - formula: đích của tên — vùng/ô (`Sheet!$A$1:$B$2`), hằng (`1.5`) hay biểu thức;
    ///     dấu `=` đầu (nếu có) được bỏ. Tham chiếu tới workbook ngoài chưa hỗ trợ nên bị từ chối.
    ///   - localSheet: tên sheet làm phạm vi cục bộ; `nil` = phạm vi workbook. Cùng tên + cùng
    ///     phạm vi thì lần định nghĩa sau ghi đè lần trước (như Name Manager của Excel).
    ///   - hidden: tên ẩn (không hiện trong Name Manager nhưng công thức vẫn tính được).
    public func defineName(_ name: String, formula: String, localSheet: String? = nil, hidden: Bool = false) throws {
        let key = try Workbook.validateDefinedName(name)
        var text = formula.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("=") { text.removeFirst() }
        guard !text.isEmpty else {
            throw SpreadsheetError.invalidDefinedName("công thức của tên \"\(key)\" đang trống")
        }
        guard (try? FormulaParser.parse(text)) != nil else {
            throw SpreadsheetError.invalidDefinedName("không phân tích được công thức \"\(text)\" của tên \"\(key)\"")
        }
        let localIndex = try localSheetIndex(for: localSheet)
        let dns = document.root.firstChild(NS.s, "definedNames") ?? {
            let element = XElement(name: document.root.qualifiedName("definedNames", in: NS.s).name)
            document.root.insertChild(element, schemaOrder: Workbook.workbookOrder)
            return element
        }()
        if let existing = dns.children(NS.s, "definedName").first(where: {
            ($0.attribute("name") ?? "").caseInsensitiveCompare(key) == .orderedSame
                && $0.attribute("localSheetId").flatMap(Int.init) == localIndex
        }) {
            existing.setText(text)
            if hidden { existing.setAttribute("hidden", "1") } else { existing.removeAttribute("hidden") }
        } else {
            var attrs = [XAttribute(name: "name", value: key)]
            if let li = localIndex { attrs.append(XAttribute(name: "localSheetId", value: String(li))) }
            if hidden { attrs.append(XAttribute(name: "hidden", value: "1")) }
            let element = XElement(name: document.root.qualifiedName("definedName", in: NS.s).name, attributes: attrs)
            element.setText(text)
            dns.append(element)
        }
        package.markModified(workbookPart)
    }

    /// Gỡ một tên định nghĩa (phạm vi workbook hoặc cục bộ `localSheet`).
    public func removeDefinedName(_ name: String, localSheet: String? = nil) throws {
        let key = try Workbook.validateDefinedName(name)
        let localIndex = try localSheetIndex(for: localSheet)
        guard let dns = document.root.firstChild(NS.s, "definedNames"),
              let element = dns.children(NS.s, "definedName").first(where: {
                  ($0.attribute("name") ?? "").caseInsensitiveCompare(key) == .orderedSame
                      && $0.attribute("localSheetId").flatMap(Int.init) == localIndex
              }) else {
            throw SpreadsheetError.invalidDefinedName("không có tên \"\(key)\"\(localSheet.map { " trên sheet \"\($0)\"" } ?? "") để gỡ")
        }
        element.removeFromParent()
        if dns.elements.isEmpty { dns.removeFromParent() }
        package.markModified(workbookPart)
    }

    /// Chỉ số sheet của tên cục bộ (`nil` = phạm vi workbook).
    private func localSheetIndex(for localSheet: String?) throws -> Int? {
        guard let localSheet else { return nil }
        guard let index = sheets.firstIndex(where: { $0.name.caseInsensitiveCompare(localSheet) == .orderedSame }) else {
            throw SpreadsheetError.sheetNotFound(localSheet)
        }
        return index
    }

    /// Kiểm tra tên định nghĩa theo quy tắc Excel; trả về tên gốc khi hợp lệ.
    public static func validateDefinedName(_ name: String) throws -> String {
        let lower = name.lowercased()
        guard !name.isEmpty, name.count <= 255 else {
            throw SpreadsheetError.invalidDefinedName("tên \"\(name)\" phải dài 1–255 ký tự")
        }
        guard !lower.hasPrefix("_xlnm") else {
            throw SpreadsheetError.invalidDefinedName("tên \"\(name)\" dùng tiền tố hệ thống _xlnm")
        }
        guard lower != "c" && lower != "r" else {
            throw SpreadsheetError.invalidDefinedName("tên \"\(name)\" trùng với hàng/cột hiện tại (C/R)")
        }
        if name.range(of: "^[A-Za-z]{1,3}[0-9]+$", options: .regularExpression) != nil {
            throw SpreadsheetError.invalidDefinedName("tên \"\(name)\" trông giống địa chỉ ô (dạng A1)")
        }
        if name.range(of: "^R[0-9]*C[0-9]*$", options: [.regularExpression, .caseInsensitive]) != nil {
            throw SpreadsheetError.invalidDefinedName("tên \"\(name)\" trông giống địa chỉ ô (dạng R1C1)")
        }
        guard let first = name.unicodeScalars.first,
              CharacterSet.letters.contains(first) || first == "_" || first == "\\" else {
            throw SpreadsheetError.invalidDefinedName("tên \"\(name)\" phải bắt đầu bằng chữ, _ hoặc \\")
        }
        let allowed = CharacterSet.letters.union(.decimalDigits).union(CharacterSet(charactersIn: "_.\\"))
        guard name.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            throw SpreadsheetError.invalidDefinedName("tên \"\(name)\" chỉ được chứa chữ, số, _ . \\")
        }
        return name
    }

    static let workbookOrder = ["fileVersion", "fileSharing", "workbookPr", "workbookProtection", "bookViews", "sheets",
                                "functionGroups", "externalReferences", "definedNames", "calcPr", "oleSize",
                                "customWorkbookViews", "pivotCaches", "smartTagPr", "smartTagTypes", "webPublishing",
                                "fileRecoveryPr", "webPublishObjects", "extLst"]

    public static func validateSheetName(_ name: String) throws {
        let bad = CharacterSet(charactersIn: ":\\/?*[]")
        guard !name.isEmpty, name.count <= 31, name.rangeOfCharacter(from: bad) == nil,
              !name.hasPrefix("'"), !name.hasSuffix("'"), name.caseInsensitiveCompare("History") != .orderedSame else {
            throw SpreadsheetError.invalidSheetName(name)
        }
    }

    /// Thêm trang tính trống ở cuối.
    @discardableResult
    public func addWorksheet(named name: String) throws -> Worksheet {
        try Workbook.validateSheetName(name)
        if sheetNames.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            throw SpreadsheetError.duplicateSheetName(name)
        }
        let part = package.uniquePartName(prefix: workbookPart.directory + "/worksheets/sheet", ext: "xml")
        // GĐ C: sheet mới dùng đúng namespace của workbook gốc (Strict giữ Strict,
        // Transitional giữ Transitional) thay vì luôn Transitional. `namespaceURI`
        // của root chính là URI s của workbook; r lấy theo tiền tố đã khai báo
        // (namespaceURI(forPrefix:) cần nil cho namespace mặc định, không phải "").
        let rootNS = document.root.namespaceURI ?? NS.s.primaryURI
        let rNS: String = {
            guard let p = document.root.prefix(for: NS.r) else { return NS.r.primaryURI }
            return document.root.namespaceURI(forPrefix: p.isEmpty ? nil : p) ?? NS.r.primaryURI
        }()
        let doc = try XDocument(string: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="\(rootNS)" xmlns:r="\(rNS)"><dimension ref="A1"/><sheetViews><sheetView workbookViewId="0"/></sheetViews><sheetFormatPr defaultRowHeight="15"/><sheetData/><pageMargins left="0.7" right="0.7" top="0.75" bottom="0.75" header="0.3" footer="0.3"/></worksheet>
        """)
        package.setXML(doc, for: part, contentType: ContentType.worksheet)
        let rid = try package.relationships(of: workbookPart).add(.worksheet, to: part, reuseExisting: false)
        let sheets = sheetsElement ?? {
            let e = XElement(name: document.root.qualifiedName("sheets", in: NS.s).name)
            document.root.insertChild(e, schemaOrder: Workbook.workbookOrder)
            return e
        }()
        let nextId = (self.sheets.map(\.sheetId).max() ?? 0) + 1
        let (rName, needsDecl) = sheets.qualifiedName("id", in: NS.r)
        if needsDecl { document.root.setAttribute("xmlns:r", NS.r.primaryURI) }
        sheets.append(XElement(name: sheets.qualifiedName("sheet", in: NS.s).name, attributes: [
            XAttribute(name: "name", value: name), XAttribute(name: "sheetId", value: String(nextId)),
            XAttribute(name: rName, value: rid),
        ]))
        package.markModified(workbookPart)
        try updateAppTitles(append: name)
        let w = try Worksheet(workbook: self, name: name, part: part)
        loaded[part] = WeakSheet(w)
        return w
    }

    /// Đổi tên sheet và cập nhật mọi tham chiếu tới nó: công thức ô, tên định nghĩa, xác thực dữ liệu,
    /// định dạng có điều kiện, liên kết nội bộ, chuỗi dữ liệu biểu đồ, nguồn pivot cache, docProps/app.xml.
    public func renameSheet(_ old: String, to new: String) throws {
        try Workbook.validateSheetName(new)
        guard let el = sheetsElement?.children(NS.s, "sheet").first(where: { $0.attribute("name")?.caseInsensitiveCompare(old) == .orderedSame }) else {
            throw SpreadsheetError.sheetNotFound(old)
        }
        let oldName = el.attribute("name")!
        if oldName == new { return }
        if sheetNames.contains(where: { $0.caseInsensitiveCompare(new) == .orderedSame && $0.caseInsensitiveCompare(oldName) != .orderedSame }) {
            throw SpreadsheetError.duplicateSheetName(new)
        }
        el.setAttribute("name", new)
        let rewrite = { (f: String) in FormulaRewriter.renameSheet(f, from: oldName, to: new) }
        for dn in document.root.firstChild(NS.s, "definedNames")?.children(NS.s, "definedName") ?? [] {
            let t = dn.textContent
            let n = rewrite(t)
            if n != t { dn.setText(n) }
        }
        package.markModified(workbookPart)
        for info in sheets where info.kind == .worksheet {
            let ws = try worksheet(info)
            if ws.part == el.attribute("id", in: NS.r).flatMap({ try? package.relationships(of: workbookPart).targetPart(id: $0) }) ?? nil {
                ws.name = new
            }
            _ = ws.rewriteFormulas(rewrite)
        }
        for part in package.partNames {
            let ct = package.contentType(of: part) ?? ""
            if ct == ContentType.chart {
                let doc = try package.xml(part)
                var changed = false
                doc.root.forEachDescendant { e in
                    if e.is(NS.c, "f") {
                        let t = e.textContent
                        let n = rewrite(t)
                        if n != t { e.setText(n); changed = true }
                    }
                }
                if changed { package.markModified(part) }
            } else if ct.hasSuffix("pivotCacheDefinition+xml") {
                let doc = try package.xml(part)
                var changed = false
                doc.root.forEachDescendant { e in
                    if e.is(NS.s, "worksheetSource"), e.attribute("sheet") == oldName {
                        e.setAttribute("sheet", new)
                        changed = true
                    }
                }
                if changed { package.markModified(part) }
            }
        }
        try updateAppTitles(rename: oldName, to: new)
    }

    /// Xóa sheet: gỡ khỏi sổ, xóa phần sheet và mọi phần chỉ sheet đó dùng (ảnh, bình luận, bảng…),
    /// tham chiếu tới sheet trong công thức/tên/biểu đồ thành #REF! (như Excel), sửa localSheetId và tab đang chọn.
    public func deleteSheet(named name: String) throws {
        let all = sheets
        guard let index = all.firstIndex(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
            throw SpreadsheetError.sheetNotFound(name)
        }
        let info = all[index]
        let visibleOthers = all.enumerated().filter { $0.offset != index && $0.element.state == "visible" }
        guard !visibleOthers.isEmpty else { throw SpreadsheetError.cannotDeleteLastVisibleSheet }
        let el = sheetsElement!.children(NS.s, "sheet")[index]
        let rid = el.attribute("id", in: NS.r)
        el.removeFromParent()
        // Tên định nghĩa: bỏ tên cục bộ của sheet bị xóa, dịch chỉ số các sheet sau.
        if let dns = document.root.firstChild(NS.s, "definedNames") {
            for dn in dns.children(NS.s, "definedName") {
                if let l = dn.attribute("localSheetId").flatMap({ Int($0) }) {
                    if l == index { dn.removeFromParent(); continue }
                    if l > index { dn.setAttribute("localSheetId", String(l - 1)) }
                }
                let t = dn.textContent
                let n = FormulaRewriter.invalidateSheet(t, named: info.name)
                if n != t { dn.setText(n) }
            }
            if dns.elements.isEmpty { dns.removeFromParent() }
        }
        for view in document.root.firstChild(NS.s, "bookViews")?.children(NS.s, "workbookView") ?? [] {
            for attr in ["activeTab", "firstSheet"] {
                if let v = view.attribute(attr).flatMap({ Int($0) }), v >= index, v > 0 {
                    view.setAttribute(attr, String(v - 1))
                }
            }
        }
        package.markModified(workbookPart)
        if let part = info.part {
            var candidates = try package.partsReachable(from: part)
            candidates.insert(part)
            if let rid { try package.relationships(of: workbookPart).remove(id: rid) }
            package.removePart(part)
            loaded[part] = nil
            try package.removeUnreachable(among: candidates)
        }
        let rewrite = { (f: String) in FormulaRewriter.invalidateSheet(f, named: info.name) }
        for other in sheets where other.kind == .worksheet {
            _ = try worksheet(other).rewriteFormulas(rewrite)
        }
        try rewriteCharts(rewrite)
        try updateAppTitles(remove: info.name)
        invalidateCalcChain()
        requestRecalculation()
    }

    func rewriteCharts(_ rewrite: (String) -> String) throws {
        for part in package.partNames where package.contentType(of: part) == ContentType.chart {
            let doc = try package.xml(part)
            var changed = false
            doc.root.forEachDescendant { e in
                if e.is(NS.c, "f") {
                    let t = e.textContent
                    let n = rewrite(t)
                    if n != t { e.setText(n); changed = true }
                }
            }
            if changed { package.markModified(part) }
        }
    }

    /// Cập nhật TitlesOfParts trong docProps/app.xml (nếu có) để Office/Finder hiển thị đúng danh sách sheet.
    private func updateAppTitles(rename old: String? = nil, to new: String? = nil, append: String? = nil, remove: String? = nil) throws {
        guard let app = try package.relatedPart(from: .root, .extendedProperties), package.hasPart(app) else { return }
        let doc = try package.xml(app)
        let vt = XMLNamespace("http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes", prefix: "vt")
        guard let vector = doc.root.elements.first(where: { $0.localName == "TitlesOfParts" })?.firstChild(vt, "vector") else { return }
        let items = vector.children(vt, "lpstr")
        var changed = false
        if let old, let new {
            for e in items where e.textContent == old {
                e.setText(new)
                changed = true
            }
        }
        if let append {
            let existing = Set(sheetNames)
            let e = XElement(name: vector.qualifiedName("lpstr", in: vt).name)
            e.setText(append)
            if let last = items.last(where: { existing.contains($0.textContent) && $0.textContent != append }) {
                vector.insert(e, after: last)
            } else {
                vector.insert(e, at: 0)
            }
            vector.setAttribute("size", String(items.count + 1))
            // Cặp đầu tiên của HeadingPairs là số trang tính (tên nhóm có thể đã bản địa hóa).
            if let pairs = doc.root.elements.first(where: { $0.localName == "HeadingPairs" })?.firstChild(vt, "vector") {
                let variants = pairs.children(vt, "variant")
                if variants.count >= 2, let n = variants[1].firstChild(vt, "i4"), let c = Int(n.textContent) {
                    n.setText(String(c + 1))
                }
            }
            changed = true
        }
        if let remove, let item = items.first(where: { $0.textContent == remove }) {
            item.removeFromParent()
            vector.setAttribute("size", String(items.count - 1))
            if let pairs = doc.root.elements.first(where: { $0.localName == "HeadingPairs" })?.firstChild(vt, "vector") {
                let variants = pairs.children(vt, "variant")
                if variants.count >= 2, let n = variants[1].firstChild(vt, "i4"), let c = Int(n.textContent), c > 0 {
                    n.setText(String(c - 1))
                }
            }
            changed = true
        }
        if changed { package.markModified(app) }
    }

    // MARK: Trạng thái tính toán

    func sharedStringsCreatingIfNeeded() throws -> SharedStrings {
        if let s = sharedStrings { return s }
        let s = try SharedStrings.create(in: package, workbookPart: workbookPart)
        sharedStrings = s
        return s
    }

    // MARK: Bảng chuỗi chia sẻ — chuyển tiếp eager/lười (M2b A2)

    /// Văn bản của chuỗi chia sẻ thứ `index` (`nil` ngoài phạm vi).
    /// Đường lười chỉ giải mã mục được hỏi (cache LRU 1.024 mục).
    func string(at index: Int) -> String? {
        if let lazy = lazySharedStrings { return lazy[index] }
        return sharedStrings?[index]
    }

    /// Mục thứ `index` có phải rich text không.
    func isRichText(at index: Int) -> Bool {
        if let lazy = lazySharedStrings { return lazy.isRichText(index) }
        return sharedStrings?.isRichText(index) ?? false
    }

    /// Chỉ số của chuỗi thuần (dùng lại nếu đã có, ngược lại thêm mới ở
    /// cuối). Đường lười: chuỗi mới vào đuôi chờ, ghi ra ở lần lưu sau.
    func stringIndex(for text: String) throws -> Int {
        if isLazyModel { return try lazySharedStringsCreatingIfNeeded().index(for: text) }
        return try sharedStringsCreatingIfNeeded().index(for: text)
    }

    /// Tạo phần sharedStrings mới cho workbook chưa có (đường lười): ghi
    /// trực tiếp byte `<sst>` rỗng, không parse DOM.
    func lazySharedStringsCreatingIfNeeded() throws -> LazySharedStrings {
        if let l = lazySharedStrings { return l }
        let part = PartName(workbookPart.directory + "/sharedStrings.xml")
        let data = Data("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><sst xmlns=\"\(NS.s.primaryURI)\" count=\"0\" uniqueCount=\"0\"></sst>".utf8)
        package.setData(data, for: part, contentType: ContentType.sharedStrings)
        _ = try package.relationships(of: workbookPart).add(.sharedStrings, to: part)
        let l = try LazySharedStrings(data: data)
        lazySharedStrings = l
        lazySharedStringsPart = part
        return l
    }

    /// Đẩy byte sharedStrings lười đã đổi vào gói trước khi lưu. Không bẩn
    /// thì không đụng tới part (giữ nguyên byte nén gốc khi lưu không sửa).
    private func flushLazySharedStrings() {
        guard isLazyModel, let lazy = lazySharedStrings, let part = lazySharedStringsPart,
              lazy.hasUnwrittenChanges else { return }
        package.setData(lazy.serializedData(), for: part)
    }

    /// Trang tính của `part` đang được giữ ở dạng DOM (đã mở bằng `worksheet(…)` và còn sống).
    func isWorksheetLoaded(_ part: PartName) -> Bool { loaded[part]?.sheet != nil }

    func invalidateCalcChain() { calcChainInvalid = true }
    func requestRecalculation() { needsRecalculation = true }

    private func applyCalculationState() throws {
        if calcChainInvalid {
            // calcChain chỉ là bộ đệm thứ tự tính: xóa an toàn, Excel tự dựng lại.
            let rels = try package.relationships(of: workbookPart)
            for r in rels.filter(.calcChain) {
                if let p = rels.targetPart(r) { package.removePart(p) }
                rels.remove(id: r.id)
            }
            calcChainInvalid = false
        }
        if needsRecalculation && forceFullCalculationOnLoad {
            let calcPr = document.root.firstChild(NS.s, "calcPr") ?? {
                let e = XElement(name: document.root.qualifiedName("calcPr", in: NS.s).name)
                document.root.insertChild(e, schemaOrder: Workbook.workbookOrder)
                return e
            }()
            if calcPr.attribute("fullCalcOnLoad") != "1" {
                calcPr.setAttribute("fullCalcOnLoad", "1")
                package.markModified(workbookPart)
            }
            needsRecalculation = false
        }
    }

    // MARK: Lưu

    public func save() throws -> Data {
        try applyCalculationState()
        flushLazySharedStrings()
        return try package.save()
    }

    /// Lưu an toàn (ghi tạm → kiểm tra → thay nguyên tử).
    public func save(to url: URL) throws {
        try applyCalculationState()
        flushLazySharedStrings()
        try package.save(to: url)
    }

    /// Lưu TRUYỀN PHÁT (opt-in, gói L9 — issue #10): như `save(to:)` nhưng
    /// ghi từng mục ZIP thẳng xuống đĩa và kiểm chứng nhẹ, nên đỉnh RAM khi
    /// lưu bảng tính lớn thấp hơn hẳn. Nội dung tệp ra khớp từng byte với
    /// `save(to:)` ở cùng trạng thái. Mặc định không đổi — chỉ khi caller
    /// gọi tường minh hàm này mới đi đường truyền phát.
    public func saveStreaming(to url: URL) throws {
        try applyCalculationState()
        flushLazySharedStrings()
        try package.saveStreaming(to: url)
    }

    // MARK: Ngày tháng

    /// Số sê-ri ngày của Excel → Date (UTC). Tính cả lỗi năm nhuận 1900 của Excel.
    public func date(fromSerial serial: Double) -> Date {
        let base: TimeInterval = isDate1904 ? -2_082_844_800 : -2_209_161_600 // 1904-01-01 / 1899-12-30
        var s = serial
        if !isDate1904 && s < 60 { s += 1 }
        return Date(timeIntervalSince1970: base + s * 86_400)
    }

    public func serial(from date: Date) -> Double {
        let base: TimeInterval = isDate1904 ? -2_082_844_800 : -2_209_161_600
        var s = (date.timeIntervalSince1970 - base) / 86_400
        if !isDate1904 && s < 61 { s -= 1 }
        return s
    }
}
