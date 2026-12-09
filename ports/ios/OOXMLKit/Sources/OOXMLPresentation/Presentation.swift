import Foundation
import OOXMLPackage

public enum PresentationError: Error, Equatable, CustomStringConvertible {
    case notAPresentation
    case slideIndexOutOfRange(Int)
    case noNotesMaster
    case shapeHasNoText
    case shapeHasNoName
    case unsupportedImage
    case invalidTransition(String)
    case shapeNotFound(String)
    case invalidTiming(String)

    public var description: String {
        switch self {
        case .notAPresentation: return "Tệp không phải bản trình chiếu PPTX"
        case .slideIndexOutOfRange(let i): return "Không có slide số \(i + 1)"
        case .noNotesMaster: return "Bản trình chiếu chưa có notes master — không tạo được ghi chú mới"
        case .shapeHasNoText: return "Hình này không chứa khung chữ"
        case .shapeHasNoName: return "Hình này không có thuộc tính tên"
        case .unsupportedImage: return "Chỉ hỗ trợ ảnh PNG, JPEG, GIF"
        case .invalidTransition(let message): return message
        case .shapeNotFound(let message): return message
        case .invalidTiming(let message): return message
        }
    }
}

public struct SlideSection: Equatable, Sendable {
    public let name: String
    public let slideIds: [UInt32]
}

/// Cài đặt trình chiếu: phần tử `p:showPr` trong part Presentation Properties
/// (`ppt/presProps.xml`, root `p:presentationPr`, nối bằng relationship loại
/// `presProps` từ presentation). Giá trị mặc định theo PowerPoint khi chưa có
/// phần tử: loop tắt, animation/narration/timings bật.
public struct ShowSettings: Equatable, Sendable {
    public var loop: Bool
    public var showAnimation: Bool
    public var showNarration: Bool
    public var useTimings: Bool

    public init(loop: Bool = false, showAnimation: Bool = true, showNarration: Bool = true, useTimings: Bool = true) {
        self.loop = loop
        self.showAnimation = showAnimation
        self.showNarration = showNarration
        self.useTimings = useTimings
    }
}

extension Presentation {
    /// Part Presentation Properties lần theo relationship `presProps` từ
    /// presentation; không giả định part luôn tồn tại hay luôn có tên cố định.
    private func presPropsPart() throws -> PartName? {
        try package.relatedPart(from: mainPart, .presProps)
    }

    private func decodeShowSettings(_ element: XElement) -> ShowSettings {
        func b(_ name: String, _ def: Bool) -> Bool {
            guard let v = element.attribute(name) else { return def }
            return v == "1" || v.lowercased() == "true"
        }
        return ShowSettings(loop: b("loop", false), showAnimation: b("showAnimation", true),
                            showNarration: b("showNarration", true), useTimings: b("useTimings", true))
    }

    /// Đọc cài đặt trình chiếu từ `presProps.xml`/`showPr`; chưa có part hoặc
    /// chưa có `showPr` thì trả mặc định đã công bố. Nếu gói chỉ còn cấu trúc cũ
    /// do bản thư viện trước ghi nhầm vào `presentation.xml`, getter đọc nốt
    /// cấu trúc đó để không mất cài đặt của người dùng.
    public var showSettings: ShowSettings {
        if let part = (try? presPropsPart()) ?? nil, let doc = try? package.xml(part) {
            guard let showPr = doc.root.firstChild(NS.p, "showPr") else { return ShowSettings() }
            return decodeShowSettings(showPr)
        }
        if let legacy = document.root.firstChild(NS.p, "presentationPr")?.firstChild(NS.p, "showSettings") {
            return decodeShowSettings(legacy)
        }
        return ShowSettings()
    }

    /// Ghi cài đặt trình chiếu vào `p:showPr` của part Presentation Properties.
    /// Nếu gói chưa có part, tạo `ppt/presProps.xml` bằng OPC content-type và
    /// relationship APIs; nếu part đã có thì đi theo relationship hiện hữu.
    /// Nội dung khác trong part (kể cả `extLst` và các con lạ của `showPr`) được
    /// giữ nguyên. Cấu trúc cũ ghi nhầm trong `presentation.xml` được dọn đi.
    public func setShowSettings(_ s: ShowSettings) throws {
        let contentType = "application/vnd.openxmlformats-officedocument.presentationml.presProps+xml"
        let part: PartName
        let doc: XDocument
        if let existing = try presPropsPart() {
            part = existing
            if package.hasPart(existing) {
                doc = try package.xml(existing)
            } else {
                let root = XElement(name: "p:presentationPr",
                                    attributes: [XAttribute(name: "xmlns:p", value: "http://schemas.openxmlformats.org/presentationml/2006/main")])
                doc = XDocument(root: root)
                package.setXML(doc, for: part, contentType: contentType)
            }
        } else {
            part = PartName("/ppt/presProps.xml")
            let root = XElement(name: "p:presentationPr",
                                attributes: [XAttribute(name: "xmlns:p", value: "http://schemas.openxmlformats.org/presentationml/2006/main")])
            doc = XDocument(root: root)
            package.setXML(doc, for: part, contentType: contentType)
            _ = try package.relationships(of: mainPart).add(.presProps, to: part)
        }
        let root = doc.root
        let showPr: XElement
        if let existing = root.firstChild(NS.p, "showPr") {
            showPr = existing
        } else {
            showPr = XElement(name: "p:showPr")
            if let ext = root.firstChild(NS.p, "extLst") { root.insert(showPr, before: ext) } else { root.append(showPr) }
        }
        showPr.setAttribute("loop", s.loop ? "1" : "0")
        showPr.setAttribute("showAnimation", s.showAnimation ? "1" : "0")
        showPr.setAttribute("showNarration", s.showNarration ? "1" : "0")
        showPr.setAttribute("useTimings", s.useTimings ? "1" : "0")
        package.markModified(part)
        if let legacy = document.root.firstChild(NS.p, "presentationPr") {
            legacy.removeFromParent()
            package.markModified(mainPart)
        }
    }
}

/// Thông tin trích từ theme của bản trình chiếu (a:theme): tên theme, bảng
/// màu (slot -> mã hex srgb, hoặc lastClr của sysClr) và font latin chính/phụ.
/// Dùng để đối chiếu/đồng bộ màu sắc, font khi không còn LibreOffice.
public struct ThemeInfo: Equatable, Sendable {
    public let name: String?
    public let colorSchemeName: String?
    public let colors: [String: String]
    public let majorFontLatin: String?
    public let minorFontLatin: String?
    public let part: String
}

extension Presentation {
    /// Theme của slide đầu tiên (qua layout -> slideMaster -> theme), dự phòng
    /// là theme gắn trực tiếp vào presentation. Không có theme thì nil.
    public var theme: ThemeInfo? {
        var part: PartName?
        for slide in slides {
            if let layout = slide.layoutPart,
               let master = try? package.relatedPart(from: layout, .slideMaster),
               let candidate = try? package.relatedPart(from: master, .theme),
               package.hasPart(candidate) { part = candidate; break }
        }
        if part == nil { part = try? package.relatedPart(from: mainPart, .theme) }
        guard let part, let doc = try? package.xml(part) else { return nil }
        let root = doc.root
        var colors: [String: String] = [:]
        let scheme = root.firstChild(NS.a, "themeElements")?.firstChild(NS.a, "clrScheme")
        for slot in scheme?.elements ?? [] where slot.namespaceURI == NS.a.primaryURI {
            if let srgb = slot.firstChild(NS.a, "srgbClr")?.attribute("val") { colors[slot.localName] = srgb }
            else if let sys = slot.firstChild(NS.a, "sysClr"), let last = sys.attribute("lastClr") { colors[slot.localName] = last }
        }
        let fonts = root.firstChild(NS.a, "themeElements")?.firstChild(NS.a, "fontScheme")
        return ThemeInfo(name: root.attribute("name"),
                         colorSchemeName: scheme?.attribute("name"),
                         colors: colors,
                         majorFontLatin: fonts?.firstChild(NS.a, "majorFont")?.firstChild(NS.a, "latin")?.attribute("typeface"),
                         minorFontLatin: fonts?.firstChild(NS.a, "minorFont")?.firstChild(NS.a, "latin")?.attribute("typeface"),
                         part: part.value)
    }
}

/// Bản trình chiếu PPTX/PPTM/POTX.
public final class Presentation {
    public let package: OPCPackage
    public let mainPart: PartName
    let document: XDocument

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

    public init(package: OPCPackage) throws {
        self.package = package
        guard let main = try? package.mainDocumentPart(), package.hasPart(main) else {
            throw PresentationError.notAPresentation
        }
        // Như WordDocument (gói L8): part chính có mà XML hỏng/quá sâu thì
        // truyền thẳng XMLError có mã, không gộp thành notAPresentation.
        let doc = try package.xml(main)
        guard doc.root.is(NS.p, "presentation") else { throw PresentationError.notAPresentation }
        mainPart = main
        document = doc
    }

    // MARK: Tạo mới từ trống (GĐ A soạn thảo)

    /// Tạo bài thuyết trình trống mới: một master, một layout "Blank", một slide trống, khổ 16:9.
    /// Gói tạo ra lưu được bằng `save()` hiện có và mở lại được bằng chính thư viện.
    public static func new() throws -> Presentation {
        let package = OPCPackage()
        let mainPart = PartName("/ppt/presentation.xml")
        let masterPart = PartName("/ppt/slideMasters/slideMaster1.xml")
        let layoutPart = PartName("/ppt/slideLayouts/slideLayout1.xml")
        let slidePart = PartName("/ppt/slides/slide1.xml")
        let themePart = PartName("/ppt/theme/theme1.xml")
        let presPropsPart = PartName("/ppt/presProps.xml")
        let viewPropsPart = PartName("/ppt/viewProps.xml")
        let tableStylesPart = PartName("/ppt/tableStyles.xml")
        let corePart = PartName("/docProps/core.xml")
        let appPart = PartName("/docProps/app.xml")

        // Quan hệ trước để lấy đúng rId cho sldMasterId/sldId trong presentation.xml
        // và sldLayoutId trong slideMaster1.xml.
        let mainRels = try package.relationships(of: mainPart)
        let masterRid = mainRels.add(.slideMaster, to: masterPart, reuseExisting: false)
        let slideRid = mainRels.add(.slide, to: slidePart, reuseExisting: false)
        mainRels.add(.presProps, to: presPropsPart, reuseExisting: false)
        mainRels.add(.viewProps, to: viewPropsPart, reuseExisting: false)
        mainRels.add(.theme, to: themePart, reuseExisting: false)
        mainRels.add(.tableStyles, to: tableStylesPart, reuseExisting: false)

        let masterRels = try package.relationships(of: masterPart)
        let layoutRid = masterRels.add(.slideLayout, to: layoutPart, reuseExisting: false)
        masterRels.add(.theme, to: themePart, reuseExisting: false)
        try package.relationships(of: slidePart).add(.slideLayout, to: layoutPart, reuseExisting: false)
        try package.relationships(of: layoutPart).add(.slideMaster, to: masterPart, reuseExisting: false)

        let doc = try XDocument(string: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:presentation xmlns:a="\(NS.a.primaryURI)" xmlns:r="\(NS.r.primaryURI)" xmlns:p="\(NS.p.primaryURI)"><p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="\(masterRid)"/></p:sldMasterIdLst><p:sldIdLst><p:sldId id="256" r:id="\(slideRid)"/></p:sldIdLst><p:sldSz cx="12192000" cy="6858000"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>
        """)
        package.setXML(doc, for: mainPart, contentType: ContentType.presentation)
        package.setXML(try minimalSlideMaster(layoutRid: layoutRid), for: masterPart, contentType: ContentType.slideMaster)
        package.setXML(try minimalSlideLayout(), for: layoutPart, contentType: ContentType.slideLayout)
        package.setXML(try minimalSlide(), for: slidePart, contentType: ContentType.slide)
        package.setXML(try BlankDocument.themeDocument(), for: themePart, contentType: ContentType.theme)
        package.setXML(try minimalPresProps(), for: presPropsPart, contentType: ContentType.presProps)
        package.setXML(try minimalViewProps(), for: viewPropsPart, contentType: ContentType.viewProps)
        package.setXML(try minimalTableStyles(), for: tableStylesPart, contentType: ContentType.tableStyles)
        package.setXML(try BlankDocument.corePropertiesDocument(), for: corePart, contentType: ContentType.coreProperties)
        package.setXML(try minimalAppProperties(), for: appPart, contentType: ContentType.extendedProperties)

        let rootRels = try package.relationships(of: .root)
        rootRels.add(.officeDocument, to: mainPart)
        rootRels.add(.coreProperties, to: corePart)
        rootRels.add(.extendedProperties, to: appPart)

        return try Presentation(package: package)
    }

    /// Slide trống: cùng mẫu mà `addSlide(layout:)` vẫn dùng (chỉ có khung nhóm rỗng).
    private static func minimalSlide() throws -> XDocument {
        try XDocument(string: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sld xmlns:a="\(NS.a.primaryURI)" xmlns:r="\(NS.r.primaryURI)" xmlns:p="\(NS.p.primaryURI)"><p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr></p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>
        """)
    }

    /// Layout "Blank": chỉ có khung nhóm rỗng, không placeholder nào.
    private static func minimalSlideLayout() throws -> XDocument {
        try XDocument(string: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sldLayout xmlns:a="\(NS.a.primaryURI)" xmlns:r="\(NS.r.primaryURI)" xmlns:p="\(NS.p.primaryURI)" type="blank"><p:cSld name="Blank"><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr></p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>
        """)
    }

    /// Master tối thiểu: nền theo theme, clrMap mặc định, 1 layout, txStyles với cỡ chữ tiêu đề/thân chuẩn.
    private static func minimalSlideMaster(layoutRid: String) throws -> XDocument {
        try XDocument(string: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sldMaster xmlns:a="\(NS.a.primaryURI)" xmlns:r="\(NS.r.primaryURI)" xmlns:p="\(NS.p.primaryURI)"><p:cSld><p:bg><p:bgRef idx="1001"><a:schemeClr val="bg1"/></p:bgRef></p:bg><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr></p:spTree></p:cSld><p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/><p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="\(layoutRid)"/></p:sldLayoutIdLst><p:txStyles><p:titleStyle><a:lvl1pPr><a:defRPr sz="4400"/></a:lvl1pPr></p:titleStyle><p:bodyStyle><a:lvl1pPr><a:defRPr sz="2800"/></a:lvl1pPr></p:bodyStyle><p:otherStyle><a:defPPr><a:defRPr sz="1800"/></a:defPPr></p:otherStyle></p:txStyles></p:sldMaster>
        """)
    }

    private static func minimalPresProps() throws -> XDocument {
        try XDocument(string: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:presentationPr xmlns:a="\(NS.a.primaryURI)" xmlns:r="\(NS.r.primaryURI)" xmlns:p="\(NS.p.primaryURI)"><p:showPr><p:present/><p:sldAll/></p:showPr></p:presentationPr>
        """)
    }

    private static func minimalViewProps() throws -> XDocument {
        try XDocument(string: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:viewPr xmlns:a="\(NS.a.primaryURI)" xmlns:r="\(NS.r.primaryURI)" xmlns:p="\(NS.p.primaryURI)"><p:normalViewPr/><p:gridSpacing cx="76200" cy="76200"/></p:viewPr>
        """)
    }

    private static func minimalTableStyles() throws -> XDocument {
        try XDocument(string: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <a:tblStyleLst xmlns:a="\(NS.a.primaryURI)" def="{5C22544A-7EE6-4342-B048-85BDC9FD1C3A}"/>
        """)
    }

    /// docProps/app.xml với số slide = 1 — để `updateAppSlideCount` giữ đúng khi thêm/xóa slide.
    private static func minimalAppProperties() throws -> XDocument {
        try XDocument(string: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties" xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes"><Application>Microsoft Office PowerPoint</Application><Slides>1</Slides><AppVersion>16.0000</AppVersion></Properties>
        """)
    }

    var rels: Relationships { try! package.relationships(of: mainPart) }
    var sldIdLst: XElement? { document.root.firstChild(NS.p, "sldIdLst") }

    public var slides: [Slide] {
        let rels = self.rels
        return (sldIdLst?.children(NS.p, "sldId") ?? []).compactMap { e in
            guard let rid = e.attribute("id", in: NS.r), let part = rels.targetPart(id: rid), package.hasPart(part),
                  let id = UInt32(e.attribute("id") ?? "") else { return nil }
            return try? Slide(presentation: self, part: part, slideId: id, relId: rid)
        }
    }

    public func slide(at index: Int) throws -> Slide {
        let all = slides
        guard all.indices.contains(index) else { throw PresentationError.slideIndexOutOfRange(index) }
        return all[index]
    }

    /// Kích thước slide (EMU).
    public var slideSize: (width: Int, height: Int)? {
        guard let s = document.root.firstChild(NS.p, "sldSz"), let cx = Int(s.attribute("cx") ?? ""), let cy = Int(s.attribute("cy") ?? "") else { return nil }
        return (cx, cy)
    }

    private var sectionList: XElement? {
        document.root.firstChild(NS.p, "extLst")?.descendants(NS.p14, "sectionLst").first
    }

    public var sections: [SlideSection] {
        (sectionList?.children(NS.p14, "section") ?? []).map { s in
            SlideSection(name: s.attribute("name") ?? "",
                         slideIds: s.firstChild(NS.p14, "sldIdLst")?.children(NS.p14, "sldId").compactMap { UInt32($0.attribute("id") ?? "") } ?? [])
        }
    }

    @discardableResult
    public func replaceText(_ find: String, with replacement: String, includeNotes: Bool = true) -> Int {
        slides.reduce(0) { $0 + $1.replaceText(find, with: replacement, includeNotes: includeNotes) }
    }

    // MARK: Thao tác slide

    /// Nhân bản slide, chèn ngay sau bản gốc (cùng phân đoạn). Ảnh/layout/media dùng chung;
    /// biểu đồ, SmartArt, workbook nhúng được sao chép riêng. Ghi chú và bình luận
    /// cũng được sao chép riêng (GĐ D); `commentAuthors.xml` ở cấp presentation dùng chung.
    @discardableResult
    public func duplicateSlide(at index: Int) throws -> Slide {
        let src = try slide(at: index)
        let newPart = package.uniquePartName(prefix: src.part.directory + "/slide", ext: "xml")
        let shareable: Set<String> = ["slideLayout", "image", "hyperlink", "media", "audio", "video", "tags", "slide", "themeOverride"]
        let skipped: Set<String> = ["notesSlide", "comments"]
        var copied: [PartName: PartName] = [:]
        try package.duplicatePart(src.part, as: newPart,
                                  shareable: { shareable.contains(Presentation.relKind($0.type)) },
                                  skip: { skipped.contains(Presentation.relKind($0.type)) || RelationshipType.modernComment.matches($0.type) },
                                  copied: &copied)
        let rid = rels.add(.slide, to: newPart, reuseExisting: false)
        let ids = (sldIdLst?.children(NS.p, "sldId") ?? []).compactMap { UInt32($0.attribute("id") ?? "") }
        let newId = max(255, ids.max() ?? 255) + 1
        let srcEl = sldIdLst!.children(NS.p, "sldId").first { $0.attribute("id") == String(src.slideId) }!
        let rName = srcEl.attributes.first { $0.name.hasSuffix(":id") }?.name ?? "r:id"
        let el = XElement(name: srcEl.name, attributes: [XAttribute(name: "id", value: String(newId)), XAttribute(name: rName, value: rid)])
        sldIdLst!.insert(el, after: srcEl)
        if let sec = sectionList {
            for s in sec.children(NS.p14, "section") {
                guard let list = s.firstChild(NS.p14, "sldIdLst"),
                      let pos = list.children(NS.p14, "sldId").first(where: { $0.attribute("id") == String(src.slideId) }) else { continue }
                list.insert(XElement(name: pos.name, attributes: [XAttribute(name: "id", value: String(newId))]), after: pos)
            }
        }
        // GĐ D: bản nhân mang theo ghi chú + bình luận của slide gốc.
        try copyNotesAndComments(from: src, to: newPart, copied: &copied)
        package.markModified(mainPart)
        try updateAppSlideCount()
        return try Slide(presentation: self, part: newPart, slideId: newId, relId: rid)
    }

    /// GĐ D: sao chép ghi chú + bình luận của slide gốc sang bản nhân.
    ///
    /// - Ghi chú (`notesSlide`): sao chép riêng part; `notesMaster` dùng chung;
    ///   quan hệ `slide` của notes mới trỏ về slide mới nhờ `copied` đã chứa
    ///   slide gốc → slide mới — nên `slide` CỐ Ý vắng mặt trong `shareable`
    ///   (nằm trong đó thì notes mới trỏ nhầm về slide gốc).
    /// - Bình luận (`comments` cổ điển + `modernComment`): sao chép riêng part;
    ///   `commentAuthors.xml` ở cấp presentation dùng chung, không đụng tới.
    ///   Trong XML slide không có neo bình luận nên chỉ cần chép part + quan hệ.
    private func copyNotesAndComments(from src: Slide, to newPart: PartName, copied: inout [PartName: PartName]) throws {
        let shareable: Set<String> = ["slideLayout", "image", "hyperlink", "media", "audio", "video", "tags", "themeOverride", "notesMaster"]
        let isShareable = { (rel: Relationship) in shareable.contains(Presentation.relKind(rel.type)) }
        if let notesPart = src.notesPart {
            let newNotes = package.uniquePartName(prefix: notesPart.directory + "/notesSlide", ext: "xml")
            try package.duplicatePart(notesPart, as: newNotes, shareable: isShareable, copied: &copied)
            _ = try package.relationships(of: newPart).add(.notesSlide, to: newNotes, reuseExisting: false)
        }
        for kind in [RelationshipType.comments, RelationshipType.modernComment] {
            guard let srcComments = try? package.relatedPart(from: src.part, kind), package.hasPart(srcComments) else { continue }
            let newComments = package.uniquePartName(prefix: srcComments.directory + "/comment", ext: "xml")
            try package.duplicatePart(srcComments, as: newComments, shareable: isShareable, copied: &copied)
            _ = try package.relationships(of: newPart).add(kind, to: newComments, reuseExisting: false)
        }
    }

    /// Bố cục (layout) có sẵn: (tên, phần) theo thứ tự của slide master.
    public var layouts: [(name: String, part: PartName)] {
        var out: [(String, PartName)] = []
        for master in (try? package.relatedParts(from: mainPart, .slideMaster)) ?? [] {
            guard let mdoc = try? package.xml(master), let mrels = try? package.relationships(of: master) else { continue }
            for l in mdoc.root.firstChild(NS.p, "sldLayoutIdLst")?.children(NS.p, "sldLayoutId") ?? [] {
                guard let rid = l.attribute("id", in: NS.r), let part = mrels.targetPart(id: rid), package.hasPart(part),
                      let ldoc = try? package.xml(part) else { continue }
                out.append((ldoc.root.firstChild(NS.p, "cSld")?.attribute("name") ?? part.fileName, part))
            }
        }
        return out
    }

    /// Thêm slide mới theo layout (như Home ▸ New Slide): sao chép ĐẦY ĐỦ các hình
    /// của layout — placeholder tiêu đề/nội dung kèm khung (`spPr`) và định dạng chữ
    /// (`txBody`) của layout, hình ảnh/biểu đồ/nhóm/hình thường trong layout.
    /// Placeholder chữ bắt đầu trống (chữ mẫu của layout không chép thành nội dung);
    /// header/footer (dt/ftr/sldNum) không chép như PowerPoint.
    /// `index` = vị trí chèn (mặc định cuối). Slide mới vào phân đoạn của slide đứng trước.
    @discardableResult
    public func addSlide(layout: PartName, at index: Int? = nil) throws -> Slide {
        let ldoc = try package.xml(layout)
        let newPart = package.uniquePartName(prefix: "/ppt/slides/slide", ext: "xml")
        let doc = try XDocument(string: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sld xmlns:a="\(NS.a.primaryURI)" xmlns:r="\(NS.r.primaryURI)" xmlns:p="\(NS.p.primaryURI)"><p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr></p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>
        """)
        let tree = doc.root.firstChild(NS.p, "cSld")!.firstChild(NS.p, "spTree")!
        var nextId = 2
        var copied: [PartName: PartName] = [:]
        for element in ldoc.root.firstChild(NS.p, "cSld")?.firstChild(NS.p, "spTree")?.elements ?? [] {
            guard NS.p.matches(element.namespaceURI) else { continue }
            // PowerPoint không chép header/footer (dt/ftr/sldNum) sang slide mới.
            if element.localName == "sp",
               let ph = element.firstChild(NS.p, "nvSpPr")?.firstChild(NS.p, "nvPr")?.firstChild(NS.p, "ph"),
               ["dt", "ftr", "sldNum"].contains(ph.attribute("type") ?? "") { continue }
            guard ["sp", "pic", "graphicFrame", "grpSp", "cxnSp"].contains(element.localName) else { continue }
            tree.append(try copyLayoutShape(element, from: layout, to: newPart, nextId: &nextId, copied: &copied))
        }
        package.setXML(doc, for: newPart, contentType: ContentType.slide)
        try package.relationships(of: newPart).add(.slideLayout, to: layout)
        let rid = rels.add(.slide, to: newPart, reuseExisting: false)

        let list: XElement = sldIdLst ?? {
            let e = XElement(name: document.root.qualifiedName("sldIdLst", in: NS.p).name)
            document.root.insertChild(e, schemaOrder: ["sldMasterIdLst", "notesMasterIdLst", "handoutMasterIdLst", "sldIdLst", "sldSz", "notesSz"])
            return e
        }()
        let items = list.children(NS.p, "sldId")
        let newId = max(255, items.compactMap { UInt32($0.attribute("id") ?? "") }.max() ?? 255) + 1
        let rName = list.qualifiedName("id", in: NS.r).name
        let el = XElement(name: list.qualifiedName("sldId", in: NS.p).name,
                            attributes: [XAttribute(name: "id", value: String(newId)), XAttribute(name: rName, value: rid)])
        let pos = min(max(index ?? items.count, 0), items.count)
        if pos < items.count { list.insert(el, before: items[pos]) } else { list.append(el) }
        if let sec = sectionList {
            let prevId = pos > 0 ? items[pos - 1].attribute("id") : nil
            let sections = sec.children(NS.p14, "section")
            let target = sections.first { s in
                s.firstChild(NS.p14, "sldIdLst")?.children(NS.p14, "sldId").contains { $0.attribute("id") == prevId } ?? false
            } ?? (pos == 0 ? sections.first : sections.last)
            if let l = target?.firstChild(NS.p14, "sldIdLst") {
                let e = XElement(name: l.qualifiedName("sldId", in: NS.p14).name, attributes: [XAttribute(name: "id", value: String(newId))])
                if let prev = l.children(NS.p14, "sldId").first(where: { $0.attribute("id") == prevId }) { l.insert(e, after: prev) } else { l.insert(e, at: 0) }
            }
        }
        package.markModified(mainPart)
        try updateAppSlideCount()
        return try Slide(presentation: self, part: newPart, slideId: newId, relId: rid)
    }

    /// Sao chép một hình từ layout sang slide mới (GĐ D — "layout đầy đủ"):
    /// giữ nguyên `spPr` (khung/vị trí) và định dạng chữ của layout; cấp id `cNvPr`
    /// mới cho hình và mọi hình con trong nhóm; viết lại mọi quan hệ sang slide mới.
    private func copyLayoutShape(_ element: XElement, from layout: PartName, to newSlide: PartName,
                                 nextId: inout Int, copied: inout [PartName: PartName]) throws -> XElement {
        let copy = element.deepCopy()
        prepareLayoutShape(copy, nextId: &nextId)
        try rewireLayoutReferences(in: copy, from: layout, to: newSlide, copied: &copied)
        return copy
    }

    /// Chuẩn bị một hình đã tách khỏi layout: id `cNvPr` mới; placeholder chữ thì
    /// bỏ chữ mẫu (giữ khung đoạn + định dạng mặc định); đệ quy hình con trong nhóm.
    /// (Không viết lại quan hệ ở đây — `copyLayoutShape` viết lại một lần cho cả cây
    /// để khỏi tra trùng một `rId` đã viết lại.)
    private func prepareLayoutShape(_ element: XElement, nextId: inout Int) {
        if let cNvPr = element.elements.first(where: { $0.localName.hasPrefix("nv") })?.firstChild(NS.p, "cNvPr") {
            cNvPr.setAttribute("id", String(nextId))
            nextId += 1
        }
        if element.localName == "sp",
           element.firstChild(NS.p, "nvSpPr")?.firstChild(NS.p, "nvPr")?.firstChild(NS.p, "ph") != nil,
           let txBody = element.firstChild(NS.p, "txBody") {
            stripPlaceholderTextRuns(txBody)
        }
        if element.localName == "grpSp" {
            for child in element.elements where ["sp", "pic", "graphicFrame", "grpSp", "cxnSp"].contains(child.localName) {
                prepareLayoutShape(child, nextId: &nextId)
            }
        }
    }

    /// Bỏ các run chữ trong `txBody` của placeholder, giữ `bodyPr`, `lstStyle` và
    /// khung đoạn (`a:pPr`, `a:endParaRPr`) — placeholder mới bắt đầu trống
    /// nhưng giữ định dạng mặc định của layout (cỡ chữ tiêu đề/nội dung…).
    /// Hình thường không placeholder thì KHÔNG gọi hàm này (chữ của nó là nội dung thật).
    private func stripPlaceholderTextRuns(_ txBody: XElement) {
        for p in txBody.children(NS.a, "p") {
            let runs = p.elements.filter { ["r", "br", "fld"].contains($0.localName) }
            for run in runs { run.removeFromParent() }
        }
    }

    /// Viết lại mọi thuộc tính quan hệ (`r:id`, `r:embed`, `r:link`, `r:dm`…) trong
    /// một hình đã chép từ layout: tra quan hệ của layout, rồi
    /// - ảnh/liên kết dùng chung: thêm quan hệ cùng đích từ slide mới;
    /// - còn lại (chart, diagram, OLE…): sao chép riêng part qua `copied`;
    /// - liên kết ngoài: thêm quan hệ ngoài cùng đích.
    /// Thuộc tính không tra được trong quan hệ của layout thì giữ nguyên.
    private func rewireLayoutReferences(in element: XElement, from layout: PartName, to newSlide: PartName,
                                        copied: inout [PartName: PartName]) throws {
        let layoutRels = try package.relationships(of: layout)
        let newRels = try package.relationships(of: newSlide)
        let shareable: Set<String> = ["slideLayout", "image", "hyperlink", "media", "audio", "video", "tags", "themeOverride"]
        var refs: [(XElement, XAttribute)] = []
        for a in element.attributes where a.name.hasPrefix("r:") { refs.append((element, a)) }
        element.forEachDescendant { e in
            for a in e.attributes where a.name.hasPrefix("r:") { refs.append((e, a)) }
        }
        for (el, attr) in refs {
            guard let rel = layoutRels[attr.value] else { continue }
            if rel.isExternal {
                let newId = newRels.addExternal(RelationshipType(rel.type), target: rel.target)
                el.setAttribute(attr.name, newId)
                continue
            }
            guard let target = layoutRels.targetPart(rel) else { continue }
            if shareable.contains(Presentation.relKind(rel.type)) {
                let newId = newRels.add(RelationshipType(rel.type), to: target)
                el.setAttribute(attr.name, newId)
                continue
            }
            let newTarget: PartName
            if let done = copied[target] {
                newTarget = done
            } else {
                let base = target.fileName
                let stem = base.range(of: #"\d*\.[^.]+$"#, options: .regularExpression).map { String(base[..<$0.lowerBound]) } ?? base
                newTarget = package.uniquePartName(prefix: "\(target.directory)/\(stem)", ext: target.fileExtension)
                try package.duplicatePart(target, as: newTarget,
                                          shareable: { shareable.contains(Presentation.relKind($0.type)) },
                                          copied: &copied)
            }
            let newId = newRels.add(RelationshipType(rel.type), to: newTarget)
            el.setAttribute(attr.name, newId)
        }
    }

    /// Xóa slide cùng ghi chú, bình luận và mọi phần chỉ slide đó dùng (ảnh, biểu đồ…).
    /// Cập nhật phân đoạn và trình chiếu tùy chỉnh.
    public func deleteSlide(at index: Int) throws {
        let s = try slide(at: index)
        var candidates = try package.partsReachable(from: s.part)
        candidates.insert(s.part)
        for e in sldIdLst?.children(NS.p, "sldId") ?? [] where e.attribute("id") == String(s.slideId) { e.removeFromParent() }
        for show in document.root.firstChild(NS.p, "custShowLst")?.children(NS.p, "custShow") ?? [] {
            for sld in show.firstChild(NS.p, "sldLst")?.children(NS.p, "sld") ?? [] where sld.attribute("id", in: NS.r) == s.relId {
                sld.removeFromParent()
            }
        }
        for sec in sectionList?.children(NS.p14, "section") ?? [] {
            for e in sec.firstChild(NS.p14, "sldIdLst")?.children(NS.p14, "sldId") ?? [] where e.attribute("id") == String(s.slideId) {
                e.removeFromParent()
            }
        }
        rels.remove(id: s.relId)
        package.removePart(s.part)
        try package.removeUnreachable(among: candidates)
        package.markModified(mainPart)
        try updateAppSlideCount()
    }

    /// Đổi vị trí slide. Slide chuyển sang phân đoạn của vị trí mới để phân đoạn luôn liền mạch.
    public func moveSlide(from: Int, to: Int) throws {
        guard let list = sldIdLst else { throw PresentationError.slideIndexOutOfRange(from) }
        var items = list.children(NS.p, "sldId")
        guard items.indices.contains(from) else { throw PresentationError.slideIndexOutOfRange(from) }
        guard items.indices.contains(to) else { throw PresentationError.slideIndexOutOfRange(to) }
        if from == to { return }
        let moving = items.remove(at: from)
        moving.removeFromParent()
        if to < items.count {
            list.insert(moving, before: items[to])
        } else {
            list.insert(moving, after: items.last!)
        }
        items.insert(moving, at: to)
        let order = items.compactMap { $0.attribute("id") }
        if let sec = sectionList, let movedId = moving.attribute("id") {
            let sections = sec.children(NS.p14, "section")
            let neighbor = to > 0 ? order[to - 1] : (order.count > 1 ? order[1] : nil)
            let target = sections.first { s in
                s.firstChild(NS.p14, "sldIdLst")?.children(NS.p14, "sldId").contains { $0.attribute("id") == neighbor } ?? false
            }
            for s in sections {
                guard let l = s.firstChild(NS.p14, "sldIdLst") else { continue }
                var ids = l.children(NS.p14, "sldId").compactMap { $0.attribute("id") }
                ids.removeAll { $0 == movedId }
                if s === target { ids.append(movedId) }
                ids.sort { (order.firstIndex(of: $0) ?? 0) < (order.firstIndex(of: $1) ?? 0) }
                let template = l.children(NS.p14, "sldId").first?.name ?? l.qualifiedName("sldId", in: NS.p14).name
                l.removeAllChildren()
                for id in ids { l.append(XElement(name: template, attributes: [XAttribute(name: "id", value: id)])) }
            }
        }
        package.markModified(mainPart)
    }

    private func updateAppSlideCount() throws {
        guard let app = try package.relatedPart(from: .root, .extendedProperties), package.hasPart(app) else { return }
        let doc = try package.xml(app)
        guard let el = doc.root.elements.first(where: { $0.localName == "Slides" }) else { return }
        let n = String(slides.count)
        if el.textContent != n {
            el.setText(n)
            package.markModified(app)
        }
    }

    static func relKind(_ type: String) -> String {
        String(type.split(separator: "/").last ?? "")
    }

    // MARK: Lưu

    public func save() throws -> Data { try package.save() }
    public func save(to url: URL) throws { try package.save(to: url) }
}
