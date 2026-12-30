import XCTest
@testable import OOXMLSpreadsheet
import OOXMLPackage
import OOXMLTestSupport

/// M7 lát 302 (#11 mục 3): `FormulaEngine(workbook:)` nạp qua `SheetRowReader` thay vì dựng DOM
/// cả sheet (`Worksheet` + `contentCells` chỉ còn là đường dự phòng khi reader lỗi).
/// Ô chỉ-có-định-dạng vẫn bị bỏ trước khi giải mã (như lát 300); công thức chia sẻ/mảng, hàng ẩn
/// và bảng vẫn nạp đủ — kết quả tính lại hai đường bằng nhau.
final class FormulaEngineRowReaderTests: XCTestCase {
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

    /// Fixture tổng hợp: sheet S (99.996 ô chỉ-có-định-dạng + công thức thường/chia sẻ/mảng,
    /// hàng ẩn + SUBTOTAL, chuỗi chia sẻ), sheet T (công thức xuyên sheet), và — khi
    /// `withTable` — sheet D mang bảng Bang1 + tham chiếu có cấu trúc.
    private func workbook(withTable: Bool = true) throws -> Workbook {
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        let od = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let rels = "http://schemas.openxmlformats.org/package/2006/relationships"
        // --- Sheet S ---
        // Mỗi hàng chỉ xuất hiện MỘT lần (một `<row r="…">` duy nhất): vòng lặp
        // ghi ô nội dung trước rồi ô chỉ-có-định-dạng sau, để cả đường DOM
        // (`rows[r]`, `hiddenRows`) lẫn đường reader (`rowNumbers`) đều thấy
        // đúng một hàng.
        var contentRows: [Int: String] = [:]
        contentRows[1] = "<c r=\"A1\"><v>1</v></c><c r=\"B1\"><f>SUM(A2:A6)</f><v>15</v></c>"
            + "<c r=\"C1\" t=\"str\"><v></v></c>"
            + "<c r=\"D1\" t=\"inlineStr\"><is><t>hi</t></is></c>"
            + "<c r=\"E1\"><f>B2</f><v>0</v></c>"
            + "<c r=\"F1\" t=\"s\"><v>0</v></c>"
        for r in 2...6 { contentRows[r] = "<c r=\"A\(r)\"><v>\(r - 1)</v></c>" }
        contentRows[8] = "<c r=\"A8\"><f t=\"shared\" ref=\"A8:A10\" si=\"0\">B8*2</f><v>6</v></c>"
            + "<c r=\"B8\"><v>3</v></c><c r=\"C8\"><f t=\"array\" ref=\"C8:C10\">A8:A10+100</f><v>106</v></c>"
        contentRows[9] = "<c r=\"A9\"><f t=\"shared\" si=\"0\"/><v>8</v></c>"
            + "<c r=\"B9\"><v>4</v></c><c r=\"C9\"><f t=\"array\" ref=\"C8:C10\"/><v>108</v></c>"
        contentRows[10] = "<c r=\"A10\"><f t=\"shared\" si=\"0\"/><v>10</v></c>"
            + "<c r=\"B10\"><v>5</v></c><c r=\"C10\"><f t=\"array\" ref=\"C8:C10\"/><v>110</v></c>"
        contentRows[12] = "<c r=\"A12\"><v>7</v></c><c r=\"B12\"><f>SUBTOTAL(109,A12:A13)</f><v>8</v></c>"
        contentRows[13] = "<c r=\"A13\"><v>8</v></c><c r=\"B13\"><f>SUM(A12:A13)</f><v>15</v></c>"
        // Cột đã có ô nội dung trên từng hàng (để vòng fill bỏ qua).
        let contentCols: [Int: Set<Int>] = [1: [2, 3, 4, 5, 6], 8: [2, 3], 9: [2, 3], 10: [2, 3], 12: [2], 13: [2]]
        var s = "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\"><sheetData>"
        for r in 1...500 {
            s += "<row r=\"\(r)\""
            if r == 12 { s += " hidden=\"1\"" }
            s += ">"
            if let frag = contentRows[r] { s += frag }
            // Ô chỉ-có-định-dạng: 500 hàng x 200 cột (trừ các ô nội dung đã ghi).
            for c in 2...201 {
                if contentCols[r]?.contains(c) == true { continue }
                s += "<c r=\"\(colLetters(c))\(r)\" s=\"1\"/>"
            }
            s += "</row>"
        }
        s += "</sheetData></worksheet>"
        // --- Sheet T: công thức xuyên sheet ---
        let t = "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\"><sheetData>"
            + "<row r=\"1\"><c r=\"A1\"><f>S!B1+1</f><v>16</v></c></row></sheetData></worksheet>"
        // --- Sheet D: bảng Bang1 + tham chiếu có cấu trúc ---
        let d = "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\" xmlns:r=\"\(od)\"><sheetData>"
            + "<row r=\"1\"><c r=\"A1\" t=\"inlineStr\"><is><t>Ten</t></is></c>"
            + "<c r=\"B1\" t=\"inlineStr\"><is><t>Gia</t></is></c>"
            + "<c r=\"D1\"><f>SUM(Bang1[Gia])</f><v>60</v></c></row>"
            + "<row r=\"2\"><c r=\"A2\" t=\"inlineStr\"><is><t>a</t></is></c><c r=\"B2\"><v>10</v></c>"
            + "<c r=\"D2\"><f>SUM(Bang1[[#Data],[Gia]])</f><v>60</v></c></row>"
            + "<row r=\"3\"><c r=\"A3\" t=\"inlineStr\"><is><t>b</t></is></c><c r=\"B3\"><v>20</v></c>"
            + "<c r=\"D3\"><f>ROWS(Bang1[Gia])</f><v>3</v></c></row>"
            + "<row r=\"4\"><c r=\"A4\" t=\"inlineStr\"><is><t>c</t></is></c><c r=\"B4\"><v>30</v></c>"
            + "<c r=\"D4\"><f>SUM(Bang1[[#Totals],[Gia]])</f><v>60</v></c></row>"
            + "<row r=\"5\"><c r=\"A5\" t=\"inlineStr\"><is><t>Tong</t></is></c>"
            + "<c r=\"B5\"><f>SUM(B2:B4)</f><v>60</v></c></row>"
            + "</sheetData><tableParts><tablePart r:id=\"rIdT\"/></tableParts></worksheet>"
        let table = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
            + "<table xmlns=\"\(ns)\" id=\"1\" name=\"Bang1\" displayName=\"Bang1\" ref=\"A1:B5\" headerRowCount=\"1\" totalsRowCount=\"1\">"
            + "<tableColumns count=\"2\"><tableColumn id=\"1\" name=\"Ten\"/><tableColumn id=\"2\" name=\"Gia\" totalsRowFunction=\"sum\"/></tableColumns></table>"
        var sheetsXML = "<sheets><sheet name=\"S\" sheetId=\"1\" r:id=\"rId1\"/><sheet name=\"T\" sheetId=\"2\" r:id=\"rId2\"/>"
        if withTable { sheetsXML += "<sheet name=\"D\" sheetId=\"3\" r:id=\"rId3\"/>" }
        sheetsXML += "</sheets>"
        var wbRels = "<Relationship Id=\"rId1\" Type=\"\(od)/worksheet\" Target=\"worksheets/sheet1.xml\"/>"
            + "<Relationship Id=\"rId2\" Type=\"\(od)/worksheet\" Target=\"worksheets/sheet2.xml\"/>"
            + "<Relationship Id=\"rIdSS\" Type=\"\(od)/sharedStrings\" Target=\"sharedStrings.xml\"/>"
        if withTable { wbRels += "<Relationship Id=\"rId3\" Type=\"\(od)/worksheet\" Target=\"worksheets/sheet3.xml\"/>" }
        let package = OPCPackage()
        package.setData(Data("<?xml version=\"1.0\"?><workbook xmlns=\"\(ns)\" xmlns:r=\"\(od)\">\(sheetsXML)</workbook>".utf8),
                        for: PartName("/xl/workbook.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml")
        package.setData(Data(s.utf8), for: PartName("/xl/worksheets/sheet1.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml")
        package.setData(Data(t.utf8), for: PartName("/xl/worksheets/sheet2.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml")
        package.setData(Data("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><sst xmlns=\"\(ns)\" count=\"1\" uniqueCount=\"1\"><si><t>chuỗi</t></si></sst>".utf8),
                        for: PartName("/xl/sharedStrings.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml")
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(od)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>".utf8),
                        for: PartName("/_rels/.rels"))
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\">\(wbRels)</Relationships>".utf8),
                        for: PartName("/xl/_rels/workbook.xml.rels"))
        if withTable {
            package.setData(Data(d.utf8), for: PartName("/xl/worksheets/sheet3.xml"),
                            contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml")
            package.setData(Data(table.utf8), for: PartName("/xl/tables/table1.xml"),
                            contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.table+xml")
            package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rIdT\" Type=\"\(od)/table\" Target=\"../tables/table1.xml\"/></Relationships>".utf8),
                            for: PartName("/xl/worksheets/_rels/sheet3.xml.rels"))
        }
        return try Workbook(data: try package.save())
    }

    /// Đường cũ (DOM) tái hiện đúng vòng lặp cầu nối trước lát 302, để đối chiếu.
    private func oldDOMEngine(_ wb: Workbook) throws -> FormulaEngine {
        let e = FormulaEngine()
        for name in wb.sheetNames {
            guard let ws = try? wb.worksheet(named: name) else { continue }
            e.addSheet(name)
            for c in ws.contentCells {
                if let f = c.formula { e.setFormula(f, sheet: name, at: c.reference.a1) }
                else if c.value != .empty { e.setValue(c.value, sheet: name, at: c.reference.a1) }
            }
            for af in ws.arrayFormulas { e.setArrayFormula(af.formula, sheet: name, range: af.range) }
            for r in ws.hiddenRows { e.setRowHidden(sheet: name, row: r, hidden: true) }
        }
        e.defineTable(SpreadsheetTable(name: "Bang1", sheet: "D", ref: CellRange("A1:B5")!,
                                       columns: ["Ten", "Gia"], headerRowCount: 1, totalsRowCount: 1))
        return e
    }

    private func sortedByRef(_ cells: [Cell]) -> [Cell] {
        cells.sorted { $0.reference < $1.reference }
    }

    /// `SheetRowReader.contentCells()` trùng `Worksheet.contentCells` trên mọi fixture thật
    /// (kể cả ô chỉ-có-định-dạng, công thức chia sẻ, chuỗi chia sẻ, inlineStr).
    func testContentCellsMatchesWorksheetOnEveryFixture() throws {
        for path in SheetRowReaderTests.fixtures {
            let data = try Fixtures.data(path)
            let eager = try Workbook(data: data)
            let lazy = try Workbook(data: data, deferValidation: true, lazyModel: true)
            for index in eager.sheets.indices where eager.sheets[index].kind == .worksheet {
                let expected = try eager.worksheet(at: index).contentCells
                let reader = try lazy.rowReader(forSheetAt: index)
                let actual = try reader.contentCells()
                XCTAssertEqual(sortedByRef(actual), expected, "\(path) sheet \(eager.sheets[index].name)")
            }
        }
    }

    /// `arrayFormulas()` / `hiddenRows()` / `tablePartIds()` của reader trùng đường DOM
    /// trên mọi fixture thật.
    func testReaderMetadataMatchesWorksheetOnEveryFixture() throws {
        for path in SheetRowReaderTests.fixtures {
            let data = try Fixtures.data(path)
            let eager = try Workbook(data: data)
            let lazy = try Workbook(data: data, deferValidation: true, lazyModel: true)
            for index in eager.sheets.indices where eager.sheets[index].kind == .worksheet {
                let ws = try eager.worksheet(at: index)
                let reader = try lazy.rowReader(forSheetAt: index)
                let actualArrays = try reader.arrayFormulas().map { ($0.range.description, $0.master.a1, $0.formula) }
                    .sorted { $0.1 < $1.1 }
                let expectedArrays = ws.arrayFormulas.map { ($0.range.description, $0.master.a1, $0.formula) }
                    .sorted { $0.1 < $1.1 }
                XCTAssertEqual(actualArrays.map { "\($0.0)|\($0.1)|\($0.2)" },
                               expectedArrays.map { "\($0.0)|\($0.1)|\($0.2)" },
                               "\(path) sheet \(eager.sheets[index].name): arrayFormulas")
                XCTAssertEqual(try reader.hiddenRows(), ws.hiddenRows,
                               "\(path) sheet \(eager.sheets[index].name): hiddenRows")
                let expectedIds = ws.document.root.firstChild(NS.s, "tableParts")?
                    .children(NS.s, "tablePart").compactMap { $0.attribute("id", in: NS.r) } ?? []
                XCTAssertEqual(try reader.tablePartIds(), expectedIds,
                               "\(path) sheet \(eager.sheets[index].name): tablePartIds")
            }
        }
    }

    /// Engine nạp qua reader cho cùng kết quả tính lại như đường DOM cũ trên fixture tổng hợp
    /// (công thức thường + chia sẻ + mảng, hàng ẩn + SUBTOTAL, xuyên sheet, bảng).
    func testEngineFromWorkbookMatchesDOMEngine() throws {
        let wb = try workbook()
        let newEngine = try FormulaEngine(workbook: wb)
        let oldEngine = try oldDOMEngine(wb)
        newEngine.recalculate()
        oldEngine.recalculate()
        let refs: [(String, String)] = [
            ("S", "A1"), ("S", "B1"), ("S", "C1"), ("S", "D1"), ("S", "E1"), ("S", "F1"),
            ("S", "A8"), ("S", "A9"), ("S", "A10"), ("S", "C8"), ("S", "C9"), ("S", "C10"),
            ("S", "B12"), ("S", "B13"), ("S", "GS500"),
            ("T", "A1"), ("D", "D1"), ("D", "D2"), ("D", "D3"), ("D", "D4"), ("D", "B5"),
        ]
        for (sheet, ref) in refs {
            XCTAssertEqual(newEngine.value(sheet: sheet, at: ref), oldEngine.value(sheet: sheet, at: ref),
                           "\(sheet)!\(ref)")
        }
        // Giá trị tuyệt đối (không chỉ bằng nhau giữa hai đường).
        XCTAssertEqual(newEngine.value(sheet: "S", at: "B1"), .number(15))
        XCTAssertEqual(newEngine.value(sheet: "S", at: "E1"), .number(0))
        XCTAssertEqual(newEngine.value(sheet: "S", at: "F1"), .string("chuỗi"))
        XCTAssertEqual(newEngine.value(sheet: "S", at: "A8"), .number(6))
        XCTAssertEqual(newEngine.value(sheet: "S", at: "A9"), .number(8))
        XCTAssertEqual(newEngine.value(sheet: "S", at: "A10"), .number(10))
        XCTAssertEqual(newEngine.value(sheet: "S", at: "C8"), .number(106))
        XCTAssertEqual(newEngine.value(sheet: "S", at: "C9"), .number(108))
        XCTAssertEqual(newEngine.value(sheet: "S", at: "C10"), .number(110))
        XCTAssertEqual(newEngine.value(sheet: "S", at: "B12"), .number(8))
        XCTAssertEqual(newEngine.value(sheet: "S", at: "B13"), .number(15))
        XCTAssertEqual(newEngine.value(sheet: "T", at: "A1"), .number(16))
        XCTAssertEqual(newEngine.value(sheet: "D", at: "D1"), .number(60))
        XCTAssertEqual(newEngine.value(sheet: "D", at: "D2"), .number(60))
        XCTAssertEqual(newEngine.value(sheet: "D", at: "D3"), .number(3))
        XCTAssertEqual(newEngine.value(sheet: "D", at: "D4"), .number(60))
        XCTAssertEqual(newEngine.value(sheet: "D", at: "B5"), .number(60))
        XCTAssertTrue(newEngine.circularCells.isEmpty)
    }

    /// `FormulaEngine(workbook:)` không parse DOM của sheet: trên workbook lười, số part XML
    /// đã nạp không tăng (sheet chỉ đọc bằng byte + DOM từng hàng có nội dung).
    func testEngineLoadDoesNotParseSheetDOM() throws {
        let package = try workbook(withTable: false).package
        let lazy = try Workbook(data: try package.save(), deferValidation: true, lazyModel: true)
        let before = lazy.package.loadedXMLPartCount
        _ = try FormulaEngine(workbook: lazy)
        XCTAssertEqual(lazy.package.loadedXMLPartCount, before,
                       "engine nạp qua reader không được nạp DOM của sheet vào gói")
    }
}
