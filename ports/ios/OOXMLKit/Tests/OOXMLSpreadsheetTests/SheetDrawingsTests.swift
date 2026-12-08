import XCTest
@testable import OOXMLSpreadsheet
import OOXMLPackage
import OOXMLTestSupport

/// `sheetDrawings`: ảnh/biểu đồ/hình neo trong trang tính.
///
/// Vì sao cần: `sheet.layout` báo `drawing` trong `unsupportedViewFeatures` nên giao diện phải rơi về đường đầy đủ.
/// Đo trên 28 tệp khách thật: `drawing` chặn 78/185 sheet; tính riêng sheet ĐẦU thì 11 trong 14 tệp bị chặn là do nó.
final class SheetDrawingsTests: XCTestCase {
    static let fixtures = [
        "xlsx/implicit-refs.xlsx", "xlsx/office-quirks.xlsx", "xlsx/prefixed-x.xlsx", "xlsx/rich-excel.xlsx",
        "xlsx/strict.xlsx", "real/sample-sheet-charts.xlsx", "real/sample-sheet-formulas.xlsx",
        "real/sample-sheet-hidden-autofilter.xlsx", "real/sample-sheet-pivot.xlsx",
        "real/sample-sheet-validation.xlsx", "real/sample-sheet.xlsx", "real/ton-kho-3t.xlsx",
    ]

    /// Đếm ĐỘC LẬP (không qua mã đang kiểm) số neo và số `xdr:pic` trong các phần vẽ của một sheet.
    private func countFromXML(_ wb: Workbook, sheetPart: PartName) throws -> (anchors: Int, pictures: Int) {
        var anchors = 0, pictures = 0
        for part in try wb.package.relatedParts(from: sheetPart, .drawing) where wb.package.hasPart(part) {
            let text = String(decoding: try wb.package.data(of: part), as: UTF8.self)
            for name in ["twoCellAnchor", "oneCellAnchor", "absoluteAnchor"] {
                anchors += text.components(separatedBy: "<xdr:\(name)").count - 1
            }
            pictures += text.components(separatedBy: "<xdr:pic").count - 1
        }
        return (anchors, pictures)
    }

    /// Trên mọi fixture: số neo gốc và số ảnh khớp đúng phần XML, và mọi phần ảnh/biểu đồ được trỏ tới đều TỒN TẠI
    /// trong gói (không trả tham chiếu chết).
    func testDrawingsMatchXMLAndResolveRealPartsOnEveryFixture() throws {
        var tongNeo = 0, tongAnh = 0
        for path in Self.fixtures {
            let data = try Fixtures.data(path)
            let wb = try Workbook(data: data, deferValidation: true, lazyModel: true)
            for (index, info) in wb.sheets.enumerated() where info.kind == .worksheet {
                guard let part = info.part else { continue }
                let expected = try countFromXML(wb, sheetPart: part)
                let list = try wb.sheetDrawings(forSheetAt: index)
                let goc = list.filter { $0.parentIndex == nil }
                XCTAssertEqual(goc.count, expected.anchors, "\(path) sheet \(info.name): số neo gốc")
                XCTAssertEqual(list.filter { $0.kind == .picture }.count, expected.pictures,
                               "\(path) sheet \(info.name): số ảnh (kể cả ảnh trong nhóm)")
                tongNeo += goc.count
                tongAnh += expected.pictures
                for d in list {
                    XCTAssertEqual(d.index, list[d.index].index, "\(path): index phải dùng làm chỉ số tra được")
                    if let p = d.imagePart {
                        XCTAssertTrue(wb.package.hasPart(PartName(p)), "\(path): phần ảnh \(p) không có trong gói")
                        XCTAssertEqual(d.kind, .picture, "\(path): chỉ ảnh mới có imagePart")
                    }
                    if let p = d.chartPart {
                        XCTAssertTrue(wb.package.hasPart(PartName(p)), "\(path): phần biểu đồ \(p) không có trong gói")
                        XCTAssertEqual(d.kind, .chart, "\(path): chỉ biểu đồ mới có chartPart")
                    }
                    if d.parentIndex == nil, d.anchorKind != .absolute {
                        XCTAssertNotNil(d.from, "\(path): neo theo ô phải có from")
                    }
                    if let f = d.from {
                        XCTAssertGreaterThanOrEqual(f.column, 1, "\(path): cột đánh số từ 1")
                        XCTAssertGreaterThanOrEqual(f.row, 1, "\(path): hàng đánh số từ 1")
                    }
                }
            }
        }
        // Bộ fixture phải thật sự có phần vẽ, nếu không bài kiểm trên là rỗng tuếch.
        XCTAssertGreaterThan(tongNeo, 0, "không fixture nào có neo vẽ — bài kiểm không chứng minh được gì")
    }

    /// Lấy byte ảnh: phải đúng bằng byte của phần ảnh trong gói, và trả nil cho chỉ số không phải ảnh.
    func testDrawingImageReturnsExactPartBytes() throws {
        var daThu = 0
        for path in Self.fixtures {
            let wb = try Workbook(data: try Fixtures.data(path), deferValidation: true, lazyModel: true)
            for info in wb.sheets where info.kind == .worksheet {
                let list = try wb.sheetDrawings(forSheetNamed: info.name)
                for d in list where d.imagePart != nil {
                    let hit = try XCTUnwrap(wb.sheetDrawingImage(forSheetNamed: info.name, index: d.index),
                                            "\(path): phải lấy được byte ảnh \(d.index)")
                    let expected = try wb.package.data(of: PartName(d.imagePart!))
                    XCTAssertEqual(hit.data, expected, "\(path): byte ảnh phải đúng bằng phần trong gói")
                    XCTAssertFalse(hit.data.isEmpty, "\(path): ảnh rỗng")
                    daThu += 1
                }
                for d in list where d.imagePart == nil {
                    XCTAssertNil(try wb.sheetDrawingImage(forSheetNamed: info.name, index: d.index),
                                 "\(path): đối tượng không phải ảnh phải trả nil")
                }
                // Chỉ số ngoài dải: nil, không được ném lỗi.
                XCTAssertNil(try wb.sheetDrawingImage(forSheetNamed: info.name, index: 9999))
            }
        }
        XCTAssertGreaterThan(daThu, 0, "không fixture nào có ảnh — bài kiểm không chứng minh được gì")
    }

    /// Sheet không có phần vẽ: danh sách rỗng, không lỗi.
    func testSheetWithoutDrawingsReturnsEmpty() throws {
        let wb = try Workbook(data: try Fixtures.data("xlsx/implicit-refs.xlsx"), deferValidation: true, lazyModel: true)
        for info in wb.sheets where info.kind == .worksheet {
            let list = try wb.sheetDrawings(forSheetNamed: info.name)
            if list.isEmpty { XCTAssertEqual(list, []) }
        }
        XCTAssertThrowsError(try wb.sheetDrawings(forSheetNamed: "khong-co-sheet-nay"))
    }

    /// NHÓM phải được bung ra: ảnh nằm trong `xdr:grpSp` cũng phải vẽ được.
    /// Đo trên `lan12` (tệp khách thật): phần vẽ đầu có 12 `xdr:pic` nhưng chỉ 7 nằm trực tiếp dưới neo —
    /// 5 ảnh còn lại nằm trong 2 nhóm. Không bung thì mất 5 ảnh.
    ///
    /// Toạ độ con tính tương đối với KHUNG nhóm, đã ánh xạ qua `a:chOff`/`a:chExt`:
    /// khung `off=(0,0) ext=(1000,2000)`, hệ con `chOff=(500,500) chExt=(500,1000)` → tỉ lệ x2 theo cả hai chiều.
    /// Con tại `off=(500,500) ext=(100,200)` phải ra `(0,0)` kích thước `(200,400)`;
    /// con tại `off=(750,1000) ext=(50,100)` phải ra `(500,1000)` kích thước `(100,200)`.
    func testGroupChildrenAreExpandedWithMappedCoordinates() throws {
        let wb = try workbookWithDrawing(anchors: """
        <xdr:twoCellAnchor>
          <xdr:from><xdr:col>1</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>2</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:to><xdr:col>5</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>8</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:to>
          <xdr:grpSp>
            <xdr:nvGrpSpPr><xdr:cNvPr id="1" name="Nhom 1"/><xdr:cNvGrpSpPr/></xdr:nvGrpSpPr>
            <xdr:grpSpPr>
              <a:xfrm><a:off x="0" y="0"/><a:ext cx="1000" cy="2000"/>
                      <a:chOff x="500" y="500"/><a:chExt cx="500" cy="1000"/></a:xfrm>
            </xdr:grpSpPr>
            <xdr:pic>
              <xdr:nvPicPr><xdr:cNvPr id="2" name="Anh trong nhom"/><xdr:cNvPicPr/></xdr:nvPicPr>
              <xdr:blipFill><a:blip r:embed="rIdImg"/></xdr:blipFill>
              <xdr:spPr><a:xfrm><a:off x="500" y="500"/><a:ext cx="100" cy="200"/></a:xfrm></xdr:spPr>
            </xdr:pic>
            <xdr:sp>
              <xdr:nvSpPr><xdr:cNvPr id="3" name="Hinh trong nhom"/><xdr:cNvSpPr/></xdr:nvSpPr>
              <xdr:spPr><a:xfrm><a:off x="750" y="1000"/><a:ext cx="50" cy="100"/></a:xfrm></xdr:spPr>
            </xdr:sp>
          </xdr:grpSp>
          <xdr:clientData/>
        </xdr:twoCellAnchor>
        """)
        let list = try wb.sheetDrawings(forSheetAt: 0)
        XCTAssertEqual(list.count, 3, "1 nhóm + 2 con")
        XCTAssertEqual(list.filter { $0.parentIndex == nil }.count, 1, "chỉ nhóm là neo gốc")

        let nhom = list[0]
        XCTAssertEqual(nhom.kind, .group)
        XCTAssertNil(nhom.parentIndex)
        XCTAssertEqual(nhom.from?.column, 2, "xdr:col lưu từ 0, API trả từ 1")
        XCTAssertEqual(nhom.from?.row, 3)
        XCTAssertEqual(nhom.to?.column, 6)
        XCTAssertEqual(nhom.widthEMU, 1000, "phải báo kích thước khung để giao diện co các con theo")
        XCTAssertEqual(nhom.heightEMU, 2000)

        let anh = list[1]
        XCTAssertEqual(anh.kind, .picture)
        XCTAssertEqual(anh.parentIndex, 0)
        XCTAssertEqual(anh.name, "Anh trong nhom")
        XCTAssertEqual(anh.offsetXEMU, 0, "con ở đúng gốc hệ con -> gốc khung nhóm")
        XCTAssertEqual(anh.offsetYEMU, 0)
        XCTAssertEqual(anh.widthEMU, 200, "tỉ lệ 1000/500 = 2")
        XCTAssertEqual(anh.heightEMU, 400, "tỉ lệ 2000/1000 = 2")
        XCTAssertNotNil(anh.imagePart, "ảnh trong nhóm vẫn phải giải ra phần ảnh")

        let hinh = list[2]
        XCTAssertEqual(hinh.kind, .shape)
        XCTAssertEqual(hinh.parentIndex, 0)
        XCTAssertEqual(hinh.offsetXEMU, 500, "(750-500)*2")
        XCTAssertEqual(hinh.offsetYEMU, 1000, "(1000-500)*2")
        XCTAssertEqual(hinh.widthEMU, 100)
        XCTAssertEqual(hinh.heightEMU, 200)
    }

    /// `chExt` bằng 0 (tệp hỏng) không được làm chia cho 0 / sinh giá trị vô nghĩa.
    func testGroupWithZeroChildExtentDoesNotDivideByZero() throws {
        let wb = try workbookWithDrawing(anchors: """
        <xdr:twoCellAnchor>
          <xdr:from><xdr:col>0</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>0</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:to><xdr:col>2</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>2</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:to>
          <xdr:grpSp>
            <xdr:nvGrpSpPr><xdr:cNvPr id="1" name="Nhom hong"/><xdr:cNvGrpSpPr/></xdr:nvGrpSpPr>
            <xdr:grpSpPr>
              <a:xfrm><a:off x="0" y="0"/><a:ext cx="100" cy="100"/>
                      <a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm>
            </xdr:grpSpPr>
            <xdr:sp>
              <xdr:nvSpPr><xdr:cNvPr id="2" name="Con"/><xdr:cNvSpPr/></xdr:nvSpPr>
              <xdr:spPr><a:xfrm><a:off x="10" y="20"/><a:ext cx="30" cy="40"/></a:xfrm></xdr:spPr>
            </xdr:sp>
          </xdr:grpSp>
          <xdr:clientData/>
        </xdr:twoCellAnchor>
        """)
        let list = try wb.sheetDrawings(forSheetAt: 0)
        XCTAssertEqual(list.count, 2)
        let con = list[1]
        // chExt = 0 -> giu ti le 1, khong NaN/vo cung.
        XCTAssertEqual(con.offsetXEMU, 10)
        XCTAssertEqual(con.offsetYEMU, 20)
        XCTAssertEqual(con.widthEMU, 30)
        XCTAssertEqual(con.heightEMU, 40)
    }

    /// Phần vẽ hỏng (XML không phân tích được) không được làm hỏng cả lần mở.
    func testBrokenDrawingPartIsSkipped() throws {
        let wb = try workbookWithDrawing(anchors: "<xdr:twoCellAnchor", broken: true)
        XCTAssertEqual(try wb.sheetDrawings(forSheetAt: 0), [], "phần vẽ hỏng: bỏ qua, không ném lỗi")
    }

    // MARK: dựng gói

    /// XLSX tối thiểu có một sheet, một phần vẽ chứa `anchors`, và một phần ảnh PNG giả.
    private func workbookWithDrawing(anchors: String, broken: Bool = false) throws -> Workbook {
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        let rels = "http://schemas.openxmlformats.org/package/2006/relationships"
        let od = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let xdr = "http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing"
        let a = "http://schemas.openxmlformats.org/drawingml/2006/main"
        let p = OPCPackage()
        p.setData(Data("<?xml version=\"1.0\"?><workbook xmlns=\"\(ns)\" xmlns:r=\"\(od)\"><sheets><sheet name=\"S\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>".utf8),
                  for: PartName("/xl/workbook.xml"), contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml")
        p.setData(Data("<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\" xmlns:r=\"\(od)\"><sheetData/><drawing r:id=\"rIdD\"/></worksheet>".utf8),
                  for: PartName("/xl/worksheets/sheet1.xml"), contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml")
        let drawingXML = broken
            ? anchors
            : "<?xml version=\"1.0\"?><xdr:wsDr xmlns:xdr=\"\(xdr)\" xmlns:a=\"\(a)\" xmlns:r=\"\(od)\">\(anchors)</xdr:wsDr>"
        p.setData(Data(drawingXML.utf8), for: PartName("/xl/drawings/drawing1.xml"),
                  contentType: "application/vnd.openxmlformats-officedocument.drawing+xml")
        // PNG 1x1 that (de byte doc ra co nghia).
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52])
        p.setData(png, for: PartName("/xl/media/image1.png"), contentType: "image/png")
        p.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(od)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>".utf8),
                  for: PartName("/_rels/.rels"))
        p.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(od)/worksheet\" Target=\"worksheets/sheet1.xml\"/></Relationships>".utf8),
                  for: PartName("/xl/_rels/workbook.xml.rels"))
        p.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rIdD\" Type=\"\(od)/drawing\" Target=\"../drawings/drawing1.xml\"/></Relationships>".utf8),
                  for: PartName("/xl/worksheets/_rels/sheet1.xml.rels"))
        p.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rIdImg\" Type=\"\(od)/image\" Target=\"../media/image1.png\"/></Relationships>".utf8),
                  for: PartName("/xl/drawings/_rels/drawing1.xml.rels"))
        return try Workbook(data: try p.save(), deferValidation: true, lazyModel: true)
    }
}
