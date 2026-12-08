import XCTest
@testable import OOXMLSpreadsheet
import OOXMLPackage
import OOXMLTestSupport

/// Hai kiểu tệp thật mà đường mở lười từng KHÔNG mở được (Windows báo 16/11, lan22/lan23):
///  (a) `xl/sharedStrings.xml` chỉ có `<sst …/>` tự đóng (Excel ghi như vậy khi không có chuỗi chia sẻ);
///  (b) toàn bộ part dùng tiền tố namespace `x:` + BOM (OpenXML SDK .NET), có chuỗi chia sẻ.
/// Fixture tổng hợp (không dùng tệp thật). Mỗi kiểu: mở lười, đọc hàng, vá (ghi chuỗi mới, số, công thức, xóa), lưu,
/// mở lại bằng đường đầy đủ và khớp đường DOM.
final class LazyOpenRobustnessTests: XCTestCase {
    static let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
    static let od = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    static let bom = "\u{FEFF}"

    enum Variant: CaseIterable { case emptySelfClosingSST, prefixedWithBOM, plainWithSST }

    /// Dựng gói XLSX tối thiểu theo kiểu.
    func makePackage(_ v: Variant) throws -> Data {
        let rels = "http://schemas.openxmlformats.org/package/2006/relationships"
        let decl = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
        let pfx = v == .prefixedWithBOM ? "x:" : ""
        let nsDecl = v == .prefixedWithBOM ? "xmlns:x=\"\(Self.ns)\"" : "xmlns=\"\(Self.ns)\""
        let lead = v == .prefixedWithBOM ? Self.bom : ""
        func el(_ n: String, _ attrs: String = "", _ inner: String? = nil) -> String {
            inner.map { "<\(pfx)\(n)\(attrs.isEmpty ? "" : " " + attrs)>\($0)</\(pfx)\(n)>" } ?? "<\(pfx)\(n)\(attrs.isEmpty ? "" : " " + attrs)/>"
        }
        let workbook = lead + decl + "<\(pfx)workbook \(nsDecl) xmlns:r=\"\(Self.od)\">"
            + el("sheets", "", el("sheet", "name=\"Số liệu\" sheetId=\"1\" r:id=\"rId1\"")) + "</\(pfx)workbook>"
        var rows = ""
        for r in 1...6 {
            var cells = ""
            if v == .emptySelfClosingSST {
                cells = el("c", "r=\"A\(r)\"", el("v", "", String(r))) + el("c", "r=\"B\(r)\"", el("v", "", String(r * 10)))
            } else {
                cells = el("c", "r=\"A\(r)\" t=\"s\"", el("v", "", String(r % 2))) + el("c", "r=\"B\(r)\"", el("v", "", String(r * 10)))
            }
            rows += el("row", "r=\"\(r)\" spans=\"1:2\"", cells)
        }
        let sheet = lead + decl + "<\(pfx)worksheet \(nsDecl)>" + el("dimension", "ref=\"A1:B6\"") + el("sheetData", "", rows) + "</\(pfx)worksheet>"
        let sst: String = v == .emptySelfClosingSST
            ? decl + "<sst \(nsDecl)/>"
            : lead + decl + "<\(pfx)sst \(nsDecl) count=\"6\" uniqueCount=\"2\">"
                + el("si", "", el("t", "", "Việt Nam")) + el("si", "", el("t", "", "Hà Nội")) + "</\(pfx)sst>"
        let package = OPCPackage()
        package.setData(Data(workbook.utf8), for: PartName("/xl/workbook.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml")
        package.setData(Data(sheet.utf8), for: PartName("/xl/worksheets/sheet1.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml")
        package.setData(Data(sst.utf8), for: PartName("/xl/sharedStrings.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml")
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(Self.od)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>".utf8),
                        for: PartName("/_rels/.rels"))
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(Self.od)/worksheet\" Target=\"worksheets/sheet1.xml\"/><Relationship Id=\"rId2\" Type=\"\(Self.od)/sharedStrings\" Target=\"sharedStrings.xml\"/></Relationships>".utf8),
                        for: PartName("/xl/_rels/workbook.xml.rels"))
        return try package.save()
    }

    func semantic(_ cells: [Cell]) -> [String] { cells.map { "\($0.reference.a1)|\($0.value)|\($0.formula ?? "-")|\($0.styleIndex)" } }

    func testLazyOpenAndReadMatchEagerForEveryVariant() throws {
        for v in Variant.allCases {
            let data = try makePackage(v)
            let eager = try Workbook(data: data)
            let lazy = try Workbook(data: data, deferValidation: true, lazyModel: true)   // trước đây: missingSST / không mở được
            let expected = try eager.worksheet(at: 0).cells
            let actual = try lazy.rowReader(forSheetAt: 0).cells(inRows: 1...CellReference.maxRow)
            XCTAssertEqual(semantic(actual), semantic(expected), "\(v)")
            XCTAssertEqual(actual.count, 12, "\(v)")
            if v != .emptySelfClosingSST {
                XCTAssertEqual(actual.first { $0.reference.a1 == "A1" }?.value, .string("Hà Nội"), "\(v): chuỗi chia sẻ giải đúng (kể cả có tiền tố/BOM)")
            }
            // Bố cục đọc được cả khi có tiền tố.
            let layout = try lazy.rowReader(forSheetAt: 0).layout(rows: 1...3)
            XCTAssertEqual(layout.dimension?.description, "A1:B6", "\(v)")
        }
    }

    func testPatchWriteNewStringsSaveAndReopenMatchDOMForEveryVariant() throws {
        for v in Variant.allCases {
            let data = try makePackage(v)
            let lazy = try Workbook(data: data, deferValidation: true, lazyModel: true)
            let patcher = try lazy.patcher(forSheetAt: 0)
            try patcher.setValue(.string("chuỗi mới <&> \"x\""), at: "C2")   // chuỗi chưa có trong bảng (bảng có thể rỗng)
            try patcher.setValue(.string("Việt Nam"), at: "C3")               // chuỗi có sẵn (nếu bảng không rỗng)
            try patcher.setValue(.number(42.5), at: "B2")
            try patcher.setFormula("A1+B1", cachedValue: .number(11), at: "D1")
            patcher.clear(range: CellRange("A5:B5")!)
            try patcher.commit()
            let saved = try lazy.save()

            // Đường DOM làm cùng việc.
            let dom = try Workbook(data: data)
            let ws = try dom.worksheet(at: 0)
            try ws.setValue(.string("chuỗi mới <&> \"x\""), at: "C2")
            try ws.setValue(.string("Việt Nam"), at: "C3")
            try ws.setValue(.number(42.5), at: "B2")
            try ws.setFormula("A1+B1", at: "D1", cachedValue: .number(11))
            for cell in ws.cells where CellRange("A5:B5")!.contains(cell.reference) { try ws.clear(cell.reference.a1) }
            let expected = semantic(try Workbook(data: try dom.save()).worksheet(at: 0).cells)
            let reopened = try Workbook(data: saved)    // mở lại bằng đường ĐẦY ĐỦ: XML sau khi vá phải hợp lệ
            XCTAssertEqual(semantic(try reopened.worksheet(at: 0).cells), expected, "\(v)")
            XCTAssertEqual(PackageValidator.validate(saved), [], "\(v): gói sau khi vá không có lỗi")
            // Và vẫn mở được bằng đường lười.
            _ = try Workbook(data: saved, deferValidation: true, lazyModel: true)
        }
    }

    func testSelfClosingSSTCountsAreRepairedWhenStringsAreAdded() throws {
        let data = try makePackage(.emptySelfClosingSST)
        let lazy = try Workbook(data: data, deferValidation: true, lazyModel: true)
        let patcher = try lazy.patcher(forSheetAt: 0)
        try patcher.setValue(.string("một"), at: "C1")
        try patcher.setValue(.string("hai"), at: "C2")
        try patcher.setValue(.string("một"), at: "C3")
        try patcher.commit()
        let saved = try lazy.save()
        let sst = String(decoding: try OPCPackage(data: saved).data(of: PartName("/xl/sharedStrings.xml")), as: UTF8.self)
        XCTAssertTrue(sst.contains("</sst>"), "thẻ tự đóng phải thành thẻ mở/đóng: \(sst)")
        XCTAssertTrue(sst.contains("uniqueCount=\"2\""), sst)
        XCTAssertTrue(sst.contains("count=\"3\""), sst)
        XCTAssertEqual(try Workbook(data: saved).worksheet(at: 0).value("C3"), .string("một"))
    }
}
