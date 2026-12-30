import XCTest
@testable import OOXMLSpreadsheet
import OOXMLPackage
import OOXMLTestSupport

/// M7 lát 300 (#11 mục 3): `Worksheet.cells` vẫn dựng DOM cho cả ô trống chỉ
/// có định dạng, nhưng đường tính lại không còn trả giá giải mã chúng —
/// `FormulaEngine(workbook:)` nạp qua `contentCells` (bỏ qua ô chỉ-có-định-dạng
/// TRƯỚC khi giải mã; lan01: ~2,7 triệu ô). Engine coi ô vắng mặt là `.empty`
/// y hệt nên kết quả tính lại không đổi.
final class WorksheetContentCellsTests: XCTestCase {
    private func colLetters(_ col: Int) -> String {
        var n = col
        var s = ""
        while n > 0 {
            n -= 1
            s = String(UnicodeScalar(65 + n % 26)!) + s
            n /= 26
        }
        return s
    }

    /// 99.996 ô chỉ-có-định-dạng (500 hàng x 200 cột, s=1) + 10 ô nội dung:
    /// A1=1, B1=SUM(A2:A6), C1 chuỗi rỗng dạng `str`, D1 inlineStr, E1=B2
    /// (trỏ ô chỉ-có-định-dạng → 0), A2:A6=1...5.
    private func workbook() throws -> Workbook {
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        var xml = "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\"><sheetData>"
        xml += "<row r=\"1\"><c r=\"A1\"><v>1</v></c><c r=\"B1\"><f>SUM(A2:A6)</f><v>15</v></c>"
        xml += "<c r=\"C1\" t=\"str\"><v></v></c>"
        xml += "<c r=\"D1\" t=\"inlineStr\"><is><t>hi</t></is></c>"
        xml += "<c r=\"E1\"><f>B2</f><v>0</v></c></row>"
        for r in 2...6 { xml += "<row r=\"\(r)\"><c r=\"A\(r)\"><v>\(r - 1)</v></c></row>" }
        for r in 1...500 {
            xml += "<row r=\"\(r)\">"
            for c in 2...201 {
                // Hàng 1 đã có B1/C1/D1/E1 là ô nội dung — không ghi đè bằng ô chỉ-có-định-dạng.
                if r == 1 && (2...5).contains(c) { continue }
                xml += "<c r=\"\(colLetters(c))\(r)\" s=\"1\"/>"
            }
            xml += "</row>"
        }
        xml += "</sheetData></worksheet>"
        let rels = "http://schemas.openxmlformats.org/package/2006/relationships"
        let od = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let package = OPCPackage()
        package.setData(Data("<?xml version=\"1.0\"?><workbook xmlns=\"\(ns)\" xmlns:r=\"\(od)\"><sheets><sheet name=\"S\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>".utf8),
                        for: PartName("/xl/workbook.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml")
        package.setData(Data(xml.utf8), for: PartName("/xl/worksheets/sheet1.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml")
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(od)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>".utf8),
                        for: PartName("/_rels/.rels"))
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(od)/worksheet\" Target=\"worksheets/sheet1.xml\"/></Relationships>".utf8),
                        for: PartName("/xl/_rels/workbook.xml.rels"))
        return try Workbook(data: try package.save())
    }

    /// `cells` vẫn gồm cả ô chỉ-có-định-dạng (ngữ nghĩa #11 mục 3 được giữ).
    func testCellsKeepsStyleOnlyCells() throws {
        let ws = try workbook().worksheet(at: 0)
        XCTAssertEqual(ws.cells.count, 100_006)
        let styleOnly = ws.cells.filter { $0.value == .empty && $0.formula == nil }
        XCTAssertEqual(styleOnly.count, 99_996)
        XCTAssertTrue(styleOnly.allSatisfy { $0.styleIndex == 1 })
        let last = try XCTUnwrap(ws.cell("GS500"))
        XCTAssertEqual(last.value, .empty)
        XCTAssertNil(last.formula)
        XCTAssertEqual(last.styleIndex, 1)
        // Vùng đã dùng vẫn bao cả ô chỉ-có-định-dạng.
        XCTAssertEqual(ws.usedRange?.description, "A1:GS500")
    }

    /// `contentCells` chỉ còn 10 ô nội dung, giữ cả trường hợp biên:
    /// chuỗi rỗng dạng `str` (C1) và chuỗi nội tuyến (D1) KHÔNG bị bỏ.
    func testContentCellsSkipsStyleOnlyCells() throws {
        let ws = try workbook().worksheet(at: 0)
        let content = ws.contentCells
        XCTAssertEqual(content.count, 10)
        XCTAssertEqual(content.map(\.reference.a1),
                       ["A1", "B1", "C1", "D1", "E1", "A2", "A3", "A4", "A5", "A6"])
        XCTAssertEqual(try ws.cell("C1")?.value, .string(""))
        XCTAssertEqual(try ws.cell("D1")?.value, .string("hi"))
        XCTAssertEqual(try ws.cell("B1")?.formula, "SUM(A2:A6)")
        XCTAssertEqual(try ws.cell("E1")?.formula, "B2")
        XCTAssertFalse(content.contains { $0.reference.a1 == "GS500" })
    }

    /// Trên mọi fixture thật, `contentCells` trùng đúng `cells` lọc theo
    /// "có giá trị khác rỗng hoặc có công thức".
    func testContentCellsMatchesFilteredCellsOnEveryFixture() throws {
        for path in SheetRowReaderTests.fixtures {
            let wb = try Workbook(data: try Fixtures.data(path))
            for index in wb.sheets.indices where wb.sheets[index].kind == .worksheet {
                let ws = try wb.worksheet(at: index)
                let expected = ws.cells.filter { $0.value != .empty || $0.formula != nil }
                XCTAssertEqual(ws.contentCells, expected, "\(path) sheet \(wb.sheets[index].name)")
            }
        }
    }

    /// Engine nạp qua `contentCells` cho cùng kết quả như đường cũ nạp qua
    /// `cells` (vòng lặp của cầu nối trước lát 300).
    func testEngineFromWorkbookEqualsEngineFromCells() throws {
        let wb = try workbook()
        let ws = try wb.worksheet(at: 0)
        let newEngine = try FormulaEngine(workbook: wb)
        let oldEngine = FormulaEngine()
        oldEngine.addSheet("S")
        for c in ws.cells {
            if let f = c.formula { oldEngine.setFormula(f, sheet: "S", at: c.reference.a1) }
            else if c.value != .empty { oldEngine.setValue(c.value, sheet: "S", at: c.reference.a1) }
        }
        newEngine.recalculate()
        oldEngine.recalculate()
        for ref in ["A1", "B1", "C1", "D1", "E1", "A2", "A3", "A4", "A5", "A6", "B2", "GS500"] {
            XCTAssertEqual(newEngine.value(sheet: "S", at: ref), oldEngine.value(sheet: "S", at: ref),
                           "ô \(ref)")
        }
    }

    /// Tính lại trên tệp nhiều ô chỉ-có-định-dạng: công thức trỏ ô rỗng ra 0,
    /// ô chỉ-có-định-dạng đọc như ô vắng mặt (`.empty`).
    func testEngineRecalculatesWithStyleOnlyCells() throws {
        let wb = try workbook()
        let engine = try FormulaEngine(workbook: wb)
        engine.recalculate()
        XCTAssertEqual(engine.value(sheet: "S", at: "B1"), .number(15))
        XCTAssertEqual(engine.value(sheet: "S", at: "E1"), .number(0))
        XCTAssertEqual(engine.value(sheet: "S", at: "B2"), .empty)
        XCTAssertEqual(engine.value(sheet: "S", at: "GS500"), .empty)
        XCTAssertEqual(engine.value(sheet: "S", at: "C1"), .string(""))
    }
}
