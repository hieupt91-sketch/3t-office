import Foundation
import OOXMLPackage

/// Một đối tượng neo trong phần vẽ của trang tính: ảnh, biểu đồ, hình, nhóm hoặc đường nối.
///
/// Vì sao cần: `sheet.layout` báo `drawing` trong `unsupportedViewFeatures`, nghĩa là màn hình đầu dựng từ
/// `readRows` + `layout` + `workbook.styles` KHÔNG vẽ được sheet đó và giao diện phải rơi về đường đầy đủ
/// (LibreOffice/FODS). Đo trên 28 tệp khách thật: **78/185 sheet** bị chặn vì `drawing` — tính riêng sheet ĐẦU
/// (sheet hiện ra khi mở tệp) thì 11 trong 14 tệp bị chặn là do nó. Đọc được phần vẽ là gỡ đúng nút thắt đó.
public struct SheetDrawing: Equatable, Sendable {
    /// Loại đối tượng, theo phần tử con của neo trong `xl/drawings/drawingN.xml`.
    public enum Kind: String, Sendable {
        case picture      // xdr:pic
        case chart        // xdr:graphicFrame có quan hệ tới part biểu đồ
        case graphicFrame // xdr:graphicFrame khác (bảng, SmartArt, OLE…)
        case shape        // xdr:sp
        case group        // xdr:grpSp
        case connector    // xdr:cxnSp
        case unknown
    }

    /// Vị trí neo theo Ô: cột/hàng đánh số từ 1 (tệp lưu từ 0), kèm độ lệch trong ô tính bằng EMU.
    public struct Anchor: Equatable, Sendable {
        public var column: Int
        public var columnOffsetEMU: Int
        public var row: Int
        public var rowOffsetEMU: Int
        public init(column: Int, columnOffsetEMU: Int, row: Int, rowOffsetEMU: Int) {
            self.column = column
            self.columnOffsetEMU = columnOffsetEMU
            self.row = row
            self.rowOffsetEMU = rowOffsetEMU
        }
    }

    /// Kiểu neo: `twoCell` (có `from` và `to`), `oneCell` (có `from` + kích thước), `absolute` (toạ độ tuyệt đối).
    public enum AnchorKind: String, Sendable {
        case twoCell, oneCell, absolute
    }

    /// Thứ tự trong phần vẽ (từ 0) — dùng làm mã để lấy byte ảnh qua `sheet.drawingImage`.
    public var index: Int
    /// Với đối tượng NẰM TRONG một nhóm: `index` của nhóm cha. nil nếu nằm trực tiếp dưới neo.
    ///
    /// Con của nhóm không có neo theo ô riêng. Vị trí của nó được tính sẵn **tương đối với khung của nhóm**
    /// (`offsetXEMU`/`offsetYEMU` từ góc trái trên khung nhóm, `widthEMU`/`heightEMU` là kích thước trong khung đó),
    /// đã ánh xạ qua `a:chOff`/`a:chExt` của nhóm. Giao diện biết khung nhóm từ neo của nhóm nên đặt con được ngay,
    /// không cần biết bề rộng cột.
    public var parentIndex: Int?
    public var kind: Kind
    public var anchorKind: AnchorKind
    /// `editAs` của neo hai ô: `twoCell` (mặc định), `oneCell`, `absolute` — cách đối tượng co giãn theo ô.
    public var editAs: String?
    public var from: Anchor?
    public var to: Anchor?
    /// Kích thước (EMU) cho neo một ô / tuyệt đối; nil với neo hai ô (kích thước suy từ `from`…`to`).
    public var widthEMU: Int?
    public var heightEMU: Int?
    /// Toạ độ tuyệt đối (EMU) của neo `absolute`.
    public var offsetXEMU: Int?
    public var offsetYEMU: Int?
    public var name: String?
    public var descriptionText: String?
    public var hidden: Bool
    /// Phần ảnh trong gói (ví dụ `/xl/media/image1.png`) và kiểu nội dung của nó — có với ảnh.
    public var imagePart: String?
    public var imageContentType: String?
    /// Phần biểu đồ trong gói — có với biểu đồ.
    public var chartPart: String?

    public init(index: Int, kind: Kind, anchorKind: AnchorKind, editAs: String? = nil,
                from: Anchor? = nil, to: Anchor? = nil, widthEMU: Int? = nil, heightEMU: Int? = nil,
                offsetXEMU: Int? = nil, offsetYEMU: Int? = nil, name: String? = nil,
                descriptionText: String? = nil, hidden: Bool = false, imagePart: String? = nil,
                imageContentType: String? = nil, chartPart: String? = nil, parentIndex: Int? = nil) {
        self.index = index
        self.parentIndex = parentIndex
        self.kind = kind
        self.anchorKind = anchorKind
        self.editAs = editAs
        self.from = from
        self.to = to
        self.widthEMU = widthEMU
        self.heightEMU = heightEMU
        self.offsetXEMU = offsetXEMU
        self.offsetYEMU = offsetYEMU
        self.name = name
        self.descriptionText = descriptionText
        self.hidden = hidden
        self.imagePart = imagePart
        self.imageContentType = imageContentType
        self.chartPart = chartPart
    }
}

extension Workbook {
    /// Không gian tên của phần vẽ trang tính và của DrawingML.
    static let xdrNamespace = XMLNamespace("http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing", prefix: "xdr")
    static let aNamespace = XMLNamespace("http://schemas.openxmlformats.org/drawingml/2006/main", prefix: "a")
    static let rNamespace = XMLNamespace("http://schemas.openxmlformats.org/officeDocument/2006/relationships", prefix: "r")

    /// Mọi đối tượng neo trong các phần vẽ của sheet `name`, theo thứ tự trong tệp.
    /// Chỉ đọc; không dựng DOM của `sheetN.xml` (phần dữ liệu ô) — chỉ parse `xl/drawings/drawingN.xml`.
    public func sheetDrawings(forSheetNamed name: String) throws -> [SheetDrawing] {
        guard let info = sheets.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
            throw SpreadsheetError.sheetNotFound(name)
        }
        guard let part = info.part else { return [] }
        return try sheetDrawings(ofPart: part)
    }

    /// Như trên nhưng theo chỉ số sheet.
    public func sheetDrawings(forSheetAt index: Int) throws -> [SheetDrawing] {
        guard sheets.indices.contains(index) else { throw SpreadsheetError.sheetNotFound("#\(index)") }
        guard let part = sheets[index].part else { return [] }
        return try sheetDrawings(ofPart: part)
    }

    func sheetDrawings(ofPart sheetPart: PartName) throws -> [SheetDrawing] {
        var out: [SheetDrawing] = []
        for drawingPart in try package.relatedParts(from: sheetPart, .drawing) where package.hasPart(drawingPart) {
            // Phần vẽ hỏng không được làm hỏng cả lần mở: bỏ qua phần đó, vẫn trả các phần còn lại.
            guard let doc = try? package.xml(drawingPart) else { continue }
            let rels = try? package.relationships(of: drawingPart)
            for child in doc.root.elements {
                guard let anchorKind = SheetDrawing.AnchorKind(elementName: child.localName) else { continue }
                let parentIdx = out.count
                let drawing = parseAnchor(child, kind: anchorKind, index: parentIdx, rels: rels)
                out.append(drawing)
                // Nhóm: bung các con ra, vì ảnh nằm TRONG nhóm cũng phải vẽ. Đo trên `lan12`: phần vẽ đầu có 12
                // `xdr:pic` nhưng chỉ 7 nằm trực tiếp dưới neo — 5 ảnh còn lại nằm trong 2 nhóm; không bung thì mất.
                if drawing.kind == .group {
                    let skip: Set<String> = ["from", "to", "ext", "pos", "clientData"]
                    if let groupElement = child.elements.first(where: { !skip.contains($0.localName) }) {
                        expandGroup(groupElement, parentIndex: parentIdx, rels: rels, into: &out)
                    }
                }
            }
        }
        return out
    }

    private func parseAnchor(_ element: XElement, kind anchorKind: SheetDrawing.AnchorKind,
                             index: Int, rels: Relationships?) -> SheetDrawing {
        let xdr = Workbook.xdrNamespace
        let a = Workbook.aNamespace

        func anchor(_ name: String) -> SheetDrawing.Anchor? {
            guard let e = element.firstChild(xdr, name) else { return nil }
            func value(_ local: String) -> Int { Int(e.firstChild(xdr, local)?.textContent.trimmed ?? "") ?? 0 }
            // Tệp lưu cột/hàng từ 0; API dùng từ 1 như mọi chỗ khác trong thư viện.
            return SheetDrawing.Anchor(column: value("col") + 1, columnOffsetEMU: value("colOff"),
                                       row: value("row") + 1, rowOffsetEMU: value("rowOff"))
        }

        var drawing = SheetDrawing(index: index, kind: .unknown, anchorKind: anchorKind,
                                   editAs: element.attribute("editAs"),
                                   from: anchor("from"), to: anchorKind == .twoCell ? anchor("to") : nil)
        if let ext = element.firstChild(xdr, "ext") {
            drawing.widthEMU = Int(ext.attribute("cx") ?? "")
            drawing.heightEMU = Int(ext.attribute("cy") ?? "")
        }
        if let pos = element.firstChild(xdr, "pos") {
            drawing.offsetXEMU = Int(pos.attribute("x") ?? "")
            drawing.offsetYEMU = Int(pos.attribute("y") ?? "")
        }

        // Phần tử nội dung của neo (bỏ qua from/to/ext/pos/clientData).
        let skip: Set<String> = ["from", "to", "ext", "pos", "clientData"]
        guard let content = element.elements.first(where: { !skip.contains($0.localName) }) else { return drawing }
        fill(&drawing, from: content, rels: rels)
        _ = a
        return drawing
    }

    /// Lấy loại, tên/mô tả/ẩn, và phần ảnh / phần biểu đồ từ phần tử nội dung (`xdr:pic`, `xdr:sp`, …).
    private func fill(_ drawing: inout SheetDrawing, from content: XElement, rels: Relationships?) {
        drawing.kind = SheetDrawing.Kind(elementName: content.localName)

        // Tên / mô tả / ẩn nằm trong cNvPr, ở độ sâu khác nhau tuỳ loại.
        var nvPr: XElement?
        content.forEachDescendant { e in
            if nvPr == nil, e.localName == "cNvPr" { nvPr = e }
        }
        if let nvPr {
            drawing.name = nvPr.attribute("name")
            drawing.descriptionText = nvPr.attribute("descr")
            let hidden = nvPr.attribute("hidden")
            drawing.hidden = hidden == "1" || hidden == "true"
        }

        // Ảnh: a:blip@r:embed -> phần ảnh trong gói.
        if drawing.kind == .picture, let rels {
            var embed: String?
            content.forEachDescendant { e in
                if embed == nil, e.localName == "blip" {
                    embed = e.attribute("embed", in: Workbook.rNamespace) ?? e.attribute("r:embed")
                }
            }
            if let embed, let target = rels.targetPart(id: embed) {
                drawing.imagePart = target.description
                drawing.imageContentType = package.contentType(of: target)
            }
        }

        // Biểu đồ: a:graphic/a:graphicData/c:chart@r:id.
        if drawing.kind == .graphicFrame || drawing.kind == .chart, let rels {
            var chartId: String?
            content.forEachDescendant { e in
                if chartId == nil, e.localName == "chart" {
                    chartId = e.attribute("id", in: Workbook.rNamespace) ?? e.attribute("r:id")
                }
            }
            if let chartId, let target = rels.targetPart(id: chartId) {
                drawing.chartPart = target.description
                drawing.kind = .chart
            }
        }

        // Nhóm: luôn báo kích thước KHUNG của nó (`a:ext` trong `grpSpPr/xfrm`), vì toạ độ các con được tính
        // tương đối với khung này. Giao diện lấy kích thước thật của khung từ neo rồi co theo tỉ lệ.
        if drawing.kind == .group, drawing.widthEMU == nil,
           let xfrm = content.elements.first(where: { $0.localName == "grpSpPr" })?.firstChild(Workbook.aNamespace, "xfrm"),
           let ext = xfrm.firstChild(Workbook.aNamespace, "ext") {
            drawing.widthEMU = Int(ext.attribute("cx") ?? "")
            drawing.heightEMU = Int(ext.attribute("cy") ?? "")
        }
    }

    /// Phép biến đổi từ hệ toạ độ CON của một nhóm sang khung của nhóm (gốc 0,0 ở góc trái trên khung nhóm).
    /// OOXML: con nằm trong hệ `a:chOff`/`a:chExt`, khung nhóm là `a:off`/`a:ext`, nên
    /// `x_khung = (x_con − chOff.x) × ext.cx / chExt.cx`.
    private struct GroupTransform {
        var childOriginX = 0, childOriginY = 0
        var scaleX = 1.0, scaleY = 1.0
        /// Gốc của khung nhóm này trong khung của nhóm NGOÀI CÙNG (để lồng nhiều cấp).
        var baseX = 0.0, baseY = 0.0

        func mapX(_ x: Int) -> Int { Int((Double(x - childOriginX) * scaleX + baseX).rounded()) }
        func mapY(_ y: Int) -> Int { Int((Double(y - childOriginY) * scaleY + baseY).rounded()) }
        func mapWidth(_ cx: Int) -> Int { Int((Double(cx) * scaleX).rounded()) }
        func mapHeight(_ cy: Int) -> Int { Int((Double(cy) * scaleY).rounded()) }
    }

    /// Đọc `a:xfrm` của một nhóm và dựng phép biến đổi cho các con của nó, nối tiếp phép biến đổi `outer` nếu có.
    private func groupTransform(_ groupElement: XElement, outer: GroupTransform?) -> GroupTransform {
        let a = Workbook.aNamespace
        var t = GroupTransform()
        var xfrm: XElement?
        for child in groupElement.elements where child.localName == "grpSpPr" {
            xfrm = child.firstChild(a, "xfrm")
        }
        guard let xfrm else { return outer ?? t }
        func pair(_ local: String, _ k1: String, _ k2: String) -> (Int, Int)? {
            guard let e = xfrm.firstChild(a, local) else { return nil }
            return (Int(e.attribute(k1) ?? "") ?? 0, Int(e.attribute(k2) ?? "") ?? 0)
        }
        let off = pair("off", "x", "y") ?? (0, 0)
        let ext = pair("ext", "cx", "cy") ?? (0, 0)
        let chOff = pair("chOff", "x", "y") ?? (0, 0)
        let chExt = pair("chExt", "cx", "cy") ?? ext
        t.childOriginX = chOff.0
        t.childOriginY = chOff.1
        // chExt = 0 là tệp hỏng; giữ tỉ lệ 1 thay vì chia cho 0.
        t.scaleX = chExt.0 > 0 ? Double(ext.0) / Double(chExt.0) : 1
        t.scaleY = chExt.1 > 0 ? Double(ext.1) / Double(chExt.1) : 1
        if let outer {
            // Khung của nhóm này nằm trong khung nhóm ngoài: đưa gốc và tỉ lệ về hệ ngoài cùng.
            t.baseX = Double(outer.mapX(off.0))
            t.baseY = Double(outer.mapY(off.1))
            t.scaleX *= outer.scaleX
            t.scaleY *= outer.scaleY
        } else {
            t.baseX = 0
            t.baseY = 0
        }
        return t
    }

    /// Bung các con của một `xdr:grpSp` thành đối tượng riêng, vị trí tính sẵn tương đối với khung của nhóm.
    /// Có đệ quy cho nhóm lồng nhau; giới hạn độ sâu để tệp hỏng không làm treo.
    private func expandGroup(_ groupElement: XElement, parentIndex: Int, rels: Relationships?,
                             into out: inout [SheetDrawing], outer: GroupTransform? = nil, depth: Int = 0) {
        guard depth < 16 else { return }
        let a = Workbook.aNamespace
        let t = groupTransform(groupElement, outer: outer)
        let skip: Set<String> = ["nvGrpSpPr", "grpSpPr"]
        for child in groupElement.elements where !skip.contains(child.localName) {
            let kind = SheetDrawing.Kind(elementName: child.localName)
            guard kind != .unknown else { continue }
            var drawing = SheetDrawing(index: out.count, kind: kind, anchorKind: .oneCell, parentIndex: parentIndex)
            // a:xfrm của con nằm trong spPr/grpSpPr/xfrm tuỳ loại.
            var xfrm: XElement?
            child.forEachDescendant { e in
                if xfrm == nil, e.localName == "xfrm", e.parent?.localName.hasSuffix("spPr") == true
                    || e.parent?.localName == "graphicFrame" || e.parent?.localName == "xfrm" {
                    xfrm = e
                }
            }
            if xfrm == nil { child.forEachDescendant { e in if xfrm == nil, e.localName == "xfrm" { xfrm = e } } }
            if let xfrm {
                if let off = xfrm.firstChild(a, "off") {
                    drawing.offsetXEMU = t.mapX(Int(off.attribute("x") ?? "") ?? 0)
                    drawing.offsetYEMU = t.mapY(Int(off.attribute("y") ?? "") ?? 0)
                }
                if let ext = xfrm.firstChild(a, "ext") {
                    drawing.widthEMU = t.mapWidth(Int(ext.attribute("cx") ?? "") ?? 0)
                    drawing.heightEMU = t.mapHeight(Int(ext.attribute("cy") ?? "") ?? 0)
                }
            }
            fill(&drawing, from: child, rels: rels)
            out.append(drawing)
            if kind == .group {
                expandGroup(child, parentIndex: parentIndex, rels: rels, into: &out, outer: t, depth: depth + 1)
            }
        }
    }

    /// Byte của phần ảnh thuộc một đối tượng vẽ, kèm kiểu nội dung. nil nếu đối tượng đó không phải ảnh.
    ///
    /// Chỉ trả về phần mà CHÍNH phần vẽ của sheet này tham chiếu tới — không phải một lệnh đọc phần gói bất kỳ.
    public func sheetDrawingImage(forSheetNamed name: String, index: Int) throws -> (data: Data, contentType: String?)? {
        let drawings = try sheetDrawings(forSheetNamed: name)
        guard let hit = drawings.first(where: { $0.index == index }), let partName = hit.imagePart else { return nil }
        let part = PartName(partName)
        guard package.hasPart(part) else { return nil }
        return (try package.data(of: part), hit.imageContentType)
    }
}

extension SheetDrawing.AnchorKind {
    init?(elementName: String) {
        switch elementName {
        case "twoCellAnchor": self = .twoCell
        case "oneCellAnchor": self = .oneCell
        case "absoluteAnchor": self = .absolute
        default: return nil
        }
    }
}

extension SheetDrawing.Kind {
    init(elementName: String) {
        switch elementName {
        case "pic": self = .picture
        case "graphicFrame": self = .graphicFrame
        case "sp": self = .shape
        case "grpSp": self = .group
        case "cxnSp": self = .connector
        default: self = .unknown
        }
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
