import XCTest
@testable import OOXMLSpreadsheet
import OOXMLPackage
import OOXMLTestSupport

/// `SheetRowReader`: đọc ô theo cửa sổ hàng từ byte thô, không dựng DOM cả sheet.
/// Yêu cầu cốt lõi: kết quả phải GIỐNG HỆT đường DOM (`Worksheet`) trên mọi fixture.
final class SheetRowReaderTests: XCTestCase {
    static let fixtures = [
        "xlsx/implicit-refs.xlsx", "xlsx/office-quirks.xlsx", "xlsx/prefixed-x.xlsx", "xlsx/rich-excel.xlsx",
        "xlsx/strict.xlsx", "real/sample-sheet-charts.xlsx", "real/sample-sheet-formulas.xlsx",
        "real/sample-sheet-hidden-autofilter.xlsx", "real/sample-sheet-pivot.xlsx",
        "real/sample-sheet-validation.xlsx", "real/sample-sheet.xlsx", "real/ton-kho-3t.xlsx",
    ]

    private func worksheetSheets(_ wb: Workbook) -> [(index: Int, name: String)] {
        wb.sheets.enumerated().filter { $0.element.kind == .worksheet }.map { ($0.offset, $0.element.name) }
    }

    func testAllCellsMatchWorksheetOnEveryFixture() throws {
        for path in Self.fixtures {
            let data = try Fixtures.data(path)
            let eager = try Workbook(data: data)
            let lazy = try Workbook(data: data, deferValidation: true, lazyModel: true)
            for (index, name) in worksheetSheets(eager) {
                let expected = try eager.worksheet(at: index).cells
                let reader = try lazy.rowReader(forSheetAt: index)
                let actual = try reader.cells(inRows: 1...CellReference.maxRow).sorted { $0.reference < $1.reference }
                XCTAssertEqual(actual, expected, "\(path) sheet \(name)")
                XCTAssertEqual(reader.lastRowNumber, expected.map(\.reference.row).max() ?? reader.lastRowNumber,
                               "\(path) sheet \(name): hàng cuối")
            }
        }
    }

    func testReaderDoesNotParseSheetDOM() throws {
        let wb = try Workbook(data: try Fixtures.data("xlsx/rich-excel.xlsx"), deferValidation: true, lazyModel: true)
        let before = wb.package.loadedXMLPartCount
        let reader = try wb.rowReader(forSheetAt: 0)
        _ = try reader.cells(inRows: 1...5)
        XCTAssertEqual(wb.package.loadedXMLPartCount, before, "bộ đọc không được nạp DOM của sheet vào gói")
    }

    func testWindowAndRangeMatchWorksheet() throws {
        for path in Self.fixtures {
            let data = try Fixtures.data(path)
            let eager = try Workbook(data: data)
            for (index, name) in worksheetSheets(eager) {
                let all = try eager.worksheet(at: index).cells
                guard let maxRow = all.map(\.reference.row).max() else { continue }
                let reader = try eager.rowReader(forSheetAt: index)
                let mid = max(1, maxRow / 2)
                for window in [1...1, mid...mid, mid...maxRow, maxRow...(maxRow + 10), (maxRow + 1)...(maxRow + 5)] {
                    let expected = all.filter { window.contains($0.reference.row) }
                    let actual = try reader.cells(inRows: window).sorted { $0.reference < $1.reference }
                    XCTAssertEqual(actual, expected, "\(path) sheet \(name) hàng \(window)")
                }
                let range = CellRange(CellReference(column: 2, row: 1), CellReference(column: 3, row: maxRow))
                let expected = all.filter { range.contains($0.reference) }
                XCTAssertEqual(try reader.cells(in: range).sorted { $0.reference < $1.reference }, expected,
                               "\(path) sheet \(name) vùng \(range)")
                if let some = all.last {
                    XCTAssertEqual(try reader.cell(some.reference), some, "\(path) sheet \(name) ô \(some.reference)")
                }
            }
        }
    }

    /// Dựng XLSX tối thiểu từ XML của sheet (không có sharedStrings).
    private func workbook(sheetXML: String) throws -> Workbook {
        let rels = "http://schemas.openxmlformats.org/package/2006/relationships"
        let od = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let package = OPCPackage()
        package.setData(Data("<?xml version=\"1.0\"?><workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"\(od)\"><sheets><sheet name=\"S\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>".utf8),
                        for: PartName("/xl/workbook.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml")
        package.setData(Data(sheetXML.utf8), for: PartName("/xl/worksheets/sheet1.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml")
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(od)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>".utf8),
                        for: PartName("/_rels/.rels"))
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(od)/worksheet\" Target=\"worksheets/sheet1.xml\"/></Relationships>".utf8),
                        for: PartName("/xl/_rels/workbook.xml.rels"))
        return try Workbook(data: try package.save())
    }

    func testSharedFormulaDependentOutsideMasterWindow() throws {
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        var rows = "<row r=\"1\"><c r=\"A1\"><v>1</v></c><c r=\"B1\"><f t=\"shared\" ref=\"B1:B200\" si=\"0\">A1*2</f><v>2</v></c></row>"
        for r in 2...200 {
            rows += "<row r=\"\(r)\"><c r=\"A\(r)\"><v>\(r)</v></c><c r=\"B\(r)\"><f t=\"shared\" si=\"0\"/><v>\(r * 2)</v></c></row>"
        }
        let wb = try workbook(sheetXML: "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\"><sheetData>\(rows)</sheetData></worksheet>")
        let reader = try wb.rowReader(forSheetAt: 0)
        XCTAssertEqual(reader.rowCount, 200)
        XCTAssertEqual(reader.lastRowNumber, 200)
        let cell = try XCTUnwrap(try reader.cell("B150"))
        XCTAssertEqual(cell.formula, "A150*2")
        XCTAssertEqual(cell.value, .number(300))
        XCTAssertEqual(try reader.cells(inRows: 150...151).map(\.reference.a1), ["A150", "B150", "A151", "B151"])
        XCTAssertEqual(try reader.cells(inRows: 1...200).sorted { $0.reference < $1.reference },
                       try wb.worksheet(at: 0).cells)
    }

    func testEmptyAndSelfClosingSheetData() throws {
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        for body in ["<sheetData/>", "<sheetData></sheetData>"] {
            let wb = try workbook(sheetXML: "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\">\(body)<rowBreaks count=\"0\"/></worksheet>")
            let reader = try wb.rowReader(forSheetAt: 0)
            XCTAssertEqual(reader.rowCount, 0)
            XCTAssertEqual(reader.lastRowNumber, 0)
            XCTAssertEqual(try reader.cells(inRows: 1...100), [])
        }
    }

    func testNonAscendingRowsAndQuotedGreaterThan() throws {
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        let xml = "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\"><sheetData>"
            + "<row r=\"5\" spans=\"1:2\"><c r=\"A5\" t=\"str\"><v>năm &gt; bốn</v></c></row>"
            + "<row r=\"2\"><c r=\"A2\"><v>2</v></c></row>"
            + "<row r=\"9\"><c r=\"A9\" t=\"inlineStr\"><is><t>a &lt;row b</t></is></c></row>"
            + "</sheetData><rowBreaks count=\"1\"><brk id=\"3\"/></rowBreaks></worksheet>"
        let wb = try workbook(sheetXML: xml)
        let reader = try wb.rowReader(forSheetAt: 0)
        XCTAssertEqual(reader.rowCount, 3)
        XCTAssertEqual(reader.lastRowNumber, 9)
        XCTAssertEqual(try reader.cell("A2")?.value, .number(2))
        XCTAssertEqual(try reader.cell("A5")?.value, .string("năm > bốn"))
        XCTAssertEqual(try reader.cell("A9")?.value, .string("a <row b"))
        XCTAssertNil(try reader.cell("A3"))
        XCTAssertEqual(try reader.cells(inRows: 1...9).sorted { $0.reference < $1.reference },
                       try wb.worksheet(at: 0).cells)
    }

    func testSnapshotReflectsUnsavedEditsAtCreation() throws {
        let wb = try Workbook(data: try Fixtures.data("xlsx/rich-excel.xlsx"))
        let ws = try wb.worksheet(at: 0)
        try ws.setValue("mới", at: "Z99")
        let reader = try wb.rowReader(forSheetAt: 0)
        XCTAssertEqual(try reader.cell("Z99")?.value, .string("mới"))
    }

    /// Đọc theo vùng có bỏ ô ngoài cột TRƯỚC khi dựng DOM phải cho đúng kết quả như đọc đủ rồi lọc theo cột, ở mọi cột/hàng,
    /// kể cả tệp có tiền tố namespace và ô công thức chia sẻ.
    func testColumnTrimmedReadsMatchFullReadThenFilterOnEveryFixture() throws {
        let extra = ["xlsx/lazy-prefixed-bom.xlsx", "xlsx/lazy-empty-sst.xlsx"]
        for path in Self.fixtures + extra {
            // Fixture bổ sung (tiền tố/BOM, bảng chuỗi rỗng) có thể chưa có ở nhánh này: bỏ qua thay vì lỗi.
            guard let data = (extra.contains(path) ? try? Fixtures.data(path) : try Fixtures.data(path)) else { continue }
            let wb = try Workbook(data: data, deferValidation: true, lazyModel: true)
            for (index, name) in worksheetSheets(try Workbook(data: data)) {
                let reader = try wb.rowReader(forSheetAt: index)
                let all = try reader.cells(inRows: 1...CellReference.maxRow).sorted { $0.reference < $1.reference }
                let maxRow = max(1, all.map(\.reference.row).max() ?? 1)
                let maxCol = max(1, all.map(\.reference.column).max() ?? 1)
                for (c0, c1) in [(1, 1), (1, 3), (2, 2), (2, maxCol), (maxCol, maxCol), (1, maxCol + 5), (maxCol + 1, maxCol + 4)] {
                    for (r0, r1) in [(1, maxRow), (1, 2), (max(1, maxRow / 2), maxRow)] {
                        let range = CellRange(CellReference(column: c0, row: r0), CellReference(column: c1, row: r1))
                        let expected = all.filter { range.contains($0.reference) }
                        let actual = try reader.cells(in: range).sorted { $0.reference < $1.reference }
                        XCTAssertEqual(actual, expected, "\(path) sheet \(name) vùng \(range)")
                    }
                }
            }
        }
    }

    /// `contentBounds`: hàng/cột cuối có NỘI DUNG (bỏ qua ô chỉ có định dạng) khớp đường DOM trên mọi fixture; và với sheet có
    /// vùng ô trống có định dạng trải hết 16.384 cột thì chỉ cột thật sự có dữ liệu được tính.
    func testContentBoundsMatchDOMAndIgnoreStyleOnlyCells() throws {
        for path in Self.fixtures {
            let data = try Fixtures.data(path)
            let eager = try Workbook(data: data)
            let lazy = try Workbook(data: data, deferValidation: true, lazyModel: true)
            for (index, name) in worksheetSheets(eager) {
                let withContent = try eager.worksheet(at: index).cells.filter { $0.value != .empty || $0.formula != nil }
                let expected = (withContent.map(\.reference.row).max() ?? 0, withContent.map(\.reference.column).max() ?? 0)
                let actual = try lazy.rowReader(forSheetAt: index).contentBounds()
                XCTAssertEqual(actual.lastRow, expected.0, "\(path) sheet \(name): hàng cuối")
                XCTAssertEqual(actual.lastColumn, expected.1, "\(path) sheet \(name): cột cuối")
            }
        }
        // Hàng có ô số ở A, B rồi 16.382 ô trống có định dạng đến XFD; thêm một hàng chỉ có định dạng.
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        func col(_ n: Int) -> String { var n = n, s = ""; while n > 0 { let r = (n - 1) % 26; s = String(UnicodeScalar(65 + r)!) + s; n = (n - 1) / 26 }; return s }
        var rows = ""
        for r in 1...3 {
            var cells = "<c r=\"A\(r)\"><v>\(r)</v></c><c r=\"B\(r)\" t=\"inlineStr\"><is><t>x</t></is></c>"
            for c in 3...16384 { cells += "<c r=\"\(col(c))\(r)\" s=\"1\"/>" }
            rows += "<row r=\"\(r)\">\(cells)</row>"
        }
        rows += "<row r=\"9\"><c r=\"D9\" s=\"1\"/><c r=\"E9\" s=\"1\"></c></row>"
        let xml = "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\"><sheetData>\(rows)</sheetData></worksheet>"
        let rels = "http://schemas.openxmlformats.org/package/2006/relationships"
        let od = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let package = OPCPackage()
        package.setData(Data("<?xml version=\"1.0\"?><workbook xmlns=\"\(ns)\" xmlns:r=\"\(od)\"><sheets><sheet name=\"S\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>".utf8),
                        for: PartName("/xl/workbook.xml"), contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml")
        package.setData(Data(xml.utf8), for: PartName("/xl/worksheets/sheet1.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml")
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(od)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>".utf8), for: PartName("/_rels/.rels"))
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(od)/worksheet\" Target=\"worksheets/sheet1.xml\"/></Relationships>".utf8), for: PartName("/xl/_rels/workbook.xml.rels"))
        let wb = try Workbook(data: try package.save(), deferValidation: true, lazyModel: true)
        let bounds = try wb.rowReader(forSheetAt: 0).contentBounds()
        XCTAssertEqual(bounds.lastRow, 3, "hàng 9 chỉ có định dạng không tính")
        XCTAssertEqual(bounds.lastColumn, 2, "16.382 ô trống có định dạng sau cột B không tính")
    }

    // MARK: styleOnlyRuns — định dạng vùng rỗng trả theo DẢI thay vì theo ô

    /// XLSX tối thiểu từ XML của sheet, mở ở chế độ lười (không dựng DOM cả sheet).
    private func lazyWorkbook(sheetXML: String) throws -> Workbook {
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        let rels = "http://schemas.openxmlformats.org/package/2006/relationships"
        let od = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let package = OPCPackage()
        package.setData(Data("<?xml version=\"1.0\"?><workbook xmlns=\"\(ns)\" xmlns:r=\"\(od)\"><sheets><sheet name=\"S\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>".utf8),
                        for: PartName("/xl/workbook.xml"), contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml")
        package.setData(Data(sheetXML.utf8), for: PartName("/xl/worksheets/sheet1.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml")
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(od)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>".utf8),
                        for: PartName("/_rels/.rels"))
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(od)/worksheet\" Target=\"worksheets/sheet1.xml\"/></Relationships>".utf8),
                        for: PartName("/xl/_rels/workbook.xml.rels"))
        return try Workbook(data: try package.save(), deferValidation: true, lazyModel: true)
    }

    /// Sheet có ô `<c …>` nào KHÔNG ghi thuộc tính `r` (tham chiếu ô) hay không — đọc thẳng byte của phần sheet.
    /// Dùng để chứng minh `styleOnlyRuns` chỉ trả nil đúng ở trường hợp nó được phép.
    private static func hasCellWithoutReference(_ reader: SheetRowReader) throws -> Bool {
        let xml = String(decoding: try reader.workbook.package.data(of: reader.part), as: UTF8.self)
        var i = xml.startIndex
        while let open = xml.range(of: "<c", range: i..<xml.endIndex) {
            guard let close = xml.range(of: ">", range: open.upperBound..<xml.endIndex) else { break }
            let tag = xml[open.upperBound..<close.lowerBound]
            // "<c" phải là đúng thẻ ô (ký tự sau là dấu cách hoặc / hoặc >), không phải "<cols", "<col".
            if let first = tag.first, first == " " || first == "\t" || first == "\n" || first == "\r" || first == "/" {
                if !tag.contains("r=\"") && !tag.contains("r='") { return true }
            } else if tag.isEmpty {
                return true // "<c>" trần
            }
            i = close.upperBound
        }
        return false
    }

    private static func columnName(_ n: Int) -> String {
        var n = n, s = ""
        while n > 0 {
            let r = (n - 1) % 26
            s = String(UnicodeScalar(65 + r)!) + s
            n = (n - 1) / 26
        }
        return s
    }

    /// Hợp đồng của `styleOnlyRuns`: bung các dải ra từng ô phải trùng KHÍT tập ô chỉ-có-định-dạng trong
    /// `(beyond, through]`, đúng cả chỉ số định dạng, không trùng lặp, không thiếu, không thừa — và mọi ô ấy phải RỖNG.
    /// Đây là điều bảo đảm việc cắt cột không làm mất định dạng.
    private func assertRunsCoverExactly(_ reader: SheetRowReader, rows: ClosedRange<Int>, beyond: Int, through: Int,
                                        allCells: [Cell], _ label: String) throws {
        let runs = try XCTUnwrap(reader.styleOnlyRuns(inRows: rows, beyondColumn: beyond, throughColumn: through), label)
        try assertRuns(runs, reader: reader, rows: rows, beyond: beyond, through: through, allCells: allCells, label)
    }

    private func assertRuns(_ runs: [SheetRowReader.StyleRun], reader: SheetRowReader, rows: ClosedRange<Int>,
                            beyond: Int, through: Int, allCells: [Cell], _ label: String) throws {
        var expanded: [String: Int] = [:]
        for run in runs {
            XCTAssertLessThanOrEqual(run.firstColumn, run.lastColumn, "\(label): dải ngược")
            XCTAssertGreaterThan(run.firstColumn, beyond, "\(label): dải lấn vào vùng trả theo ô")
            XCTAssertLessThanOrEqual(run.lastColumn, through, "\(label): dải vượt biên cột")
            for c in run.firstColumn...run.lastColumn {
                let ref = "\(Self.columnName(c))\(run.row)"
                XCTAssertNil(expanded[ref], "\(label): \(ref) nằm trong hai dải")
                expanded[ref] = run.style
            }
        }
        var expected: [String: Int] = [:]
        for cell in allCells where rows.contains(cell.reference.row)
            && cell.reference.column > beyond && cell.reference.column <= through {
            guard cell.value == .empty, cell.formula == nil else { continue }
            expected[cell.reference.a1] = cell.styleIndex
        }
        XCTAssertEqual(expanded, expected, "\(label): dải bung ra phải trùng khít ô chỉ-có-định-dạng")
    }

    /// Trên mọi fixture: dải phủ đúng vùng rỗng ngoài `contentBounds`, và các ô còn trả theo ô (cột ≤ cột nội dung
    /// cuối) vẫn giống hệt đường đọc đủ bề rộng rồi lọc theo cột.
    func testStyleOnlyRunsCoverDroppedCellsExactlyOnEveryFixture() throws {
        for path in Self.fixtures {
            let data = try Fixtures.data(path)
            let eager = try Workbook(data: data)
            let lazy = try Workbook(data: data, deferValidation: true, lazyModel: true)
            for (index, name) in worksheetSheets(eager) {
                let reader = try lazy.rowReader(forSheetAt: index)
                let all = try reader.cells(inRows: 1...CellReference.maxRow)
                let maxRow = max(1, all.map(\.reference.row).max() ?? 1)
                let last = try reader.contentBounds().lastColumn
                // Trả nil = "không gộp được an toàn", người gọi đọc đủ bề rộng. nil chỉ được phép khi sheet thật sự
                // có ô thiếu thuộc tính `r`; còn khi trả dải thì dải phải trùng khít.
                let thieuRef = try Self.hasCellWithoutReference(reader)
                for rows in [1...maxRow, 1...1, max(1, maxRow / 2)...maxRow] {
                    let label = "\(path) sheet \(name) hàng \(rows)"
                    guard let runs = reader.styleOnlyRuns(inRows: rows, beyondColumn: last,
                                                          throughColumn: CellReference.maxColumn) else {
                        XCTAssertTrue(thieuRef, "\(label): trả nil nhưng mọi ô đều có r — không có lý do bỏ gộp")
                        continue
                    }
                    try assertRuns(runs, reader: reader, rows: rows, beyond: last,
                                   through: CellReference.maxColumn, allCells: all, label)
                    // Ô trả theo ô: cắt cột trước khi dựng DOM phải cho đúng như đọc đủ rồi lọc.
                    if last >= 1 {
                        let expected = all.filter { rows.contains($0.reference.row) && $0.reference.column <= last }
                        XCTAssertEqual(try reader.cells(inRows: rows, inColumns: 1...last), expected,
                                       "\(path) sheet \(name) hàng \(rows): ô trong vùng cắt")
                    }
                }
            }
        }
    }

    /// Hình dạng `lan01`: sau cột nội dung cuối là MỘT xf duy nhất tới XFD → mỗi hàng gộp còn ĐÚNG MỘT dải
    /// (2.732.028 ô thật trong tệp khách gộp còn 260 dải).
    func testStyleOnlyRunsCoalesceUniformTrailingRegionToOneRunPerRow() throws {
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        var rows = ""
        for r in 1...3 {
            var cells = "<c r=\"A\(r)\"><v>\(r)</v></c><c r=\"B\(r)\" t=\"inlineStr\"><is><t>x</t></is></c>"
            for c in 3...16384 { cells += "<c r=\"\(Self.columnName(c))\(r)\" s=\"12\"/>" }
            rows += "<row r=\"\(r)\">\(cells)</row>"
        }
        let wb = try lazyWorkbook(sheetXML: "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\"><sheetData>\(rows)</sheetData></worksheet>")
        let reader = try wb.rowReader(forSheetAt: 0)
        XCTAssertEqual(try reader.contentBounds().lastColumn, 2)
        let runs = try XCTUnwrap(reader.styleOnlyRuns(inRows: 1...3, beyondColumn: 2, throughColumn: 16384))
        XCTAssertEqual(runs.count, 3, "49.146 ô rỗng phải gộp còn 3 dải")
        XCTAssertEqual(runs.map(\.row), [1, 2, 3])
        for run in runs {
            XCTAssertEqual(run.firstColumn, 3)
            XCTAssertEqual(run.lastColumn, 16384)
            XCTAssertEqual(run.style, 12)
        }
        try assertRunsCoverExactly(reader, rows: 1...3, beyond: 2, through: 16384,
                                   allCells: try reader.cells(inRows: 1...3), "vùng rỗng một xf")
    }

    /// Hình dạng `lan06` / `VAT Nhập`: vùng rỗng là KHỐI 10 CỘT LẶP `[51,52,53,53,54,59,38,38,38,55]`, gộp chỉ được
    /// 1,4 lần. Chứng minh vì sao phải có biên cột `throughColumn`: cùng một hàng, biên 64 cột cho vài chục dải còn
    /// biên hết bề rộng cho hàng nghìn dải.
    func testStyleOnlyRunsSplitRepeatingPatternAndRespectThroughColumn() throws {
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        let pattern = [51, 52, 53, 53, 54, 59, 38, 38, 38, 55]
        var cells = "<c r=\"A1\"><v>1</v></c>"
        for c in 2...2000 { cells += "<c r=\"\(Self.columnName(c))1\" s=\"\(pattern[(c - 1) % 10])\"/>" }
        let wb = try lazyWorkbook(sheetXML: "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\"><sheetData><row r=\"1\">\(cells)</row></sheetData></worksheet>")
        let reader = try wb.rowReader(forSheetAt: 0)
        XCTAssertEqual(try reader.contentBounds().lastColumn, 1)
        let all = try reader.cells(inRows: 1...1)

        // Số dải đúng = số lần xf đổi khi đi từ cột 2 sang cột 2000 (tính độc lập với mã đang kiểm).
        func expectedRunCount(through: Int) -> Int {
            var n = 0
            var prev: Int?
            for c in 2...through {
                let xf = pattern[(c - 1) % 10]
                if prev != xf { n += 1 }
                prev = xf
            }
            return n
        }
        for through in [64, 100, 2000] {
            let runs = try XCTUnwrap(reader.styleOnlyRuns(inRows: 1...1, beyondColumn: 1, throughColumn: through))
            XCTAssertEqual(runs.count, expectedRunCount(through: through), "biên \(through): số dải")
            XCTAssertEqual(runs.map(\.lastColumn).max(), through, "biên \(through): dải cuối phải dừng đúng biên")
            try assertRunsCoverExactly(reader, rows: 1...1, beyond: 1, through: through, allCells: all, "biên \(through)")
        }
        // Biên 64 phải ít dải hơn hẳn biên hết bề rộng — đây chính là lý do có tham số này.
        let hep = try XCTUnwrap(reader.styleOnlyRuns(inRows: 1...1, beyondColumn: 1, throughColumn: 64)).count
        let rong = try XCTUnwrap(reader.styleOnlyRuns(inRows: 1...1, beyondColumn: 1, throughColumn: 2000)).count
        XCTAssertLessThan(hep * 10, rong, "biên cột phải cắt được số dải đi hàng chục lần")
        // Biên không lớn hơn vùng trả theo ô thì không có dải nào.
        XCTAssertEqual(reader.styleOnlyRuns(inRows: 1...1, beyondColumn: 1, throughColumn: 1), [])
        XCTAssertEqual(reader.styleOnlyRuns(inRows: 1...1, beyondColumn: 10, throughColumn: 0), [])
    }

    /// Ô thiếu thuộc tính `r`: không suy ra được cột nên KHÔNG gộp được. Phải trả `nil` để người gọi đọc đủ bề rộng,
    /// tuyệt đối không được trả dải thiếu ô (im lặng làm mất định dạng).
    func testStyleOnlyRunsReturnNilWhenCellLacksReference() throws {
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        let xml = "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\"><sheetData>"
            + "<row r=\"1\"><c r=\"A1\"><v>1</v></c><c s=\"7\"/><c s=\"7\"/></row></sheetData></worksheet>"
        let wb = try lazyWorkbook(sheetXML: xml)
        let reader = try wb.rowReader(forSheetAt: 0)
        XCTAssertNil(reader.styleOnlyRuns(inRows: 1...1, beyondColumn: 1, throughColumn: 100),
                     "ô thiếu r phải trả nil, không trả dải thiếu ô")
    }

    /// Ô rỗng viết dạng ĐÓNG THẺ TƯỜNG MINH `<c r="…" s="…"></c>` (không có `<v>`/`<f>`/`<is>`) vẫn là ô CHỈ CÓ
    /// ĐỊNH DẠNG, y như dạng tự đóng `<c …/>`. Không được tính là có nội dung — nếu tính, cột nội dung cuối bị đẩy
    /// ra xa và việc cắt cột mất tác dụng. Hai dạng viết phải cho kết quả GIỐNG HỆT nhau.
    func testExplicitlyClosedEmptyCellsCountAsStyleOnly() throws {
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        func sheet(_ emptyCell: (Int) -> String) -> String {
            var cells = "<c r=\"A1\"><v>1</v></c><c r=\"B1\" t=\"inlineStr\"><is><t>x</t></is></c>"
            for c in 3...40 { cells += emptyCell(c) }
            // Ô có nội dung nhưng rỗng chuỗi: `<v></v>` CÓ phần tử con nên vẫn là nội dung.
            return "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\"><sheetData><row r=\"1\">\(cells)</row></sheetData></worksheet>"
        }
        let tuDong = try lazyWorkbook(sheetXML: sheet { "<c r=\"\(Self.columnName($0))1\" s=\"9\"/>" })
        let dongTuongMinh = try lazyWorkbook(sheetXML: sheet { "<c r=\"\(Self.columnName($0))1\" s=\"9\"></c>" })
        for (ten, wb) in [("tự đóng", tuDong), ("đóng thẻ tường minh", dongTuongMinh)] {
            let reader = try wb.rowReader(forSheetAt: 0)
            XCTAssertEqual(reader.contentLastColumn(inRows: 1...1), 2, "\(ten): cột nội dung cuối phải là B")
            XCTAssertEqual(try reader.contentBounds().lastColumn, 2, "\(ten): contentBounds cũng phải là B")
            XCTAssertEqual(reader.styleOnlyRuns(inRows: 1...1, beyondColumn: 2, throughColumn: 40),
                           [SheetRowReader.StyleRun(row: 1, firstColumn: 3, lastColumn: 40, style: 9)],
                           "\(ten): 38 ô rỗng phải gộp thành một dải")
            // Và ô bị cắt đúng là ô RỖNG trên đường DOM — cắt không làm mất nội dung nào.
            for cell in try reader.cells(inRows: 1...1) where cell.reference.column > 2 {
                XCTAssertEqual(cell.value, .empty, "\(ten): \(cell.reference.a1) phải rỗng")
                XCTAssertNil(cell.formula, "\(ten): \(cell.reference.a1) không được có công thức")
            }
        }
        // Ngược lại: `<v></v>` rỗng VẪN là nội dung (có phần tử con), nên cột nội dung cuối phải tiến ra.
        let coThePhanTuCon = try lazyWorkbook(sheetXML:
            "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\"><sheetData><row r=\"1\">"
            + "<c r=\"A1\"><v>1</v></c><c r=\"D1\" s=\"9\"><v></v></c></row></sheetData></worksheet>")
        XCTAssertEqual(try coThePhanTuCon.rowReader(forSheetAt: 0).contentLastColumn(inRows: 1...1), 4,
                       "ô có <v> rỗng vẫn tính là nội dung")
    }

    /// `contentLastColumn(inRows:)` phải khớp cột nội dung lớn nhất của ĐÚNG cửa sổ hàng đó, trên mọi fixture —
    /// và với cửa sổ phủ cả sheet thì khớp `contentBounds().lastColumn`.
    func testContentLastColumnMatchesWindowOnEveryFixture() throws {
        for path in Self.fixtures {
            let data = try Fixtures.data(path)
            let eager = try Workbook(data: data)
            let lazy = try Workbook(data: data, deferValidation: true, lazyModel: true)
            for (index, name) in worksheetSheets(eager) {
                let reader = try lazy.rowReader(forSheetAt: index)
                let all = try reader.cells(inRows: 1...CellReference.maxRow)
                let maxRow = max(1, all.map(\.reference.row).max() ?? 1)
                let thieuRef = try Self.hasCellWithoutReference(reader)
                for rows in [1...maxRow, 1...1, 2...3, max(1, maxRow / 2)...maxRow, (maxRow + 1)...(maxRow + 5)] {
                    let label = "\(path) sheet \(name) hàng \(rows)"
                    let expected = all.filter { rows.contains($0.reference.row) && ($0.value != .empty || $0.formula != nil) }
                        .map(\.reference.column).max() ?? 0
                    guard let actual = reader.contentLastColumn(inRows: rows) else {
                        XCTAssertTrue(thieuRef, "\(label): trả nil nhưng mọi ô đều có r")
                        continue
                    }
                    XCTAssertEqual(actual, expected, label)
                }
                if !thieuRef {
                    XCTAssertEqual(reader.contentLastColumn(inRows: 1...CellReference.maxRow),
                                   try reader.contentBounds().lastColumn,
                                   "\(path) sheet \(name): cửa sổ phủ cả sheet phải khớp contentBounds")
                }
            }
        }
    }

    /// Hàng tự đóng, hàng không có ô rỗng, và cửa sổ hàng không chứa hàng nào: không dải nào, không lỗi.
    func testStyleOnlyRunsOnRowsWithoutStyleOnlyCells() throws {
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        let xml = "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\"><sheetData>"
            + "<row r=\"1\"><c r=\"A1\"><v>1</v></c><c r=\"B1\"><v>2</v></c></row>"
            + "<row r=\"2\"/>"
            + "<row r=\"3\"><c r=\"A3\" s=\"4\"/><c r=\"C3\" s=\"4\"/></row>"
            + "</sheetData></worksheet>"
        let wb = try lazyWorkbook(sheetXML: xml)
        let reader = try wb.rowReader(forSheetAt: 0)
        XCTAssertEqual(reader.styleOnlyRuns(inRows: 1...2, beyondColumn: 2, throughColumn: 100), [])
        XCTAssertEqual(reader.styleOnlyRuns(inRows: 50...60, beyondColumn: 2, throughColumn: 100), [])
        // Hàng 3: A3 nằm trong vùng trả theo ô, C3 thành dải riêng (không liền nhau nên không gộp với A3).
        let runs = try XCTUnwrap(reader.styleOnlyRuns(inRows: 3...3, beyondColumn: 2, throughColumn: 100))
        XCTAssertEqual(runs, [SheetRowReader.StyleRun(row: 3, firstColumn: 3, lastColumn: 3, style: 4)])
    }
}
