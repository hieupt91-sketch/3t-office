import XCTest
@testable import OOXMLSpreadsheet
import OOXMLPackage
import OOXMLTestSupport

/// `SheetPatcher`: ghi giá trị ô bằng cách vá byte của sheet, không dựng DOM cả sheet.
/// Yêu cầu cốt lõi: với cùng một loạt sửa, XML của sheet phải GIỐNG đường DOM (`Worksheet.setValue`)
/// về cấu trúc, và mọi hàng không bị đụng giữ nguyên từng byte.
final class SheetPatcherTests: XCTestCase {
    static let fixtures = SheetRowReaderTests.fixtures

    /// So hai cây XML: tên, thuộc tính (đúng thứ tự), nút con (đúng thứ tự, kể cả text).
    private func assertSameTree(_ a: XElement, _ b: XElement, _ context: String, path: String = "") {
        let here = path + "/" + a.name
        XCTAssertEqual(a.name, b.name, "\(context) \(here): tên phần tử")
        XCTAssertEqual(a.attributes.map { "\($0.name)=\($0.value)" }, b.attributes.map { "\($0.name)=\($0.value)" },
                       "\(context) \(here): thuộc tính")
        guard a.children.count == b.children.count else {
            XCTFail("\(context) \(here): số nút con \(a.children.count) ≠ \(b.children.count)")
            return
        }
        for (x, y) in zip(a.children, b.children) {
            switch (x, y) {
            case (.element(let ex), .element(let ey)): assertSameTree(ex, ey, context, path: here)
            case (.text(let tx), .text(let ty)): XCTAssertEqual(tx, ty, "\(context) \(here): text")
            default:
                if x.element == nil, y.element == nil { continue }
                XCTFail("\(context) \(here): loại nút khác nhau")
            }
        }
    }

    private struct Plan {
        var edits: [(CellReference, CellValue)] = []
    }

    /// Loạt sửa phủ: ghi đè ô có sẵn, ô mới trong hàng có sẵn, hàng mới chen giữa, hàng mới ở cuối.
    private func plan(for cells: [Cell]) -> Plan {
        var plan = Plan()
        let plain = cells.filter { $0.formula == nil }
        let maxRow = cells.map(\.reference.row).max() ?? 0
        let maxCol = cells.map(\.reference.column).max() ?? 0
        let values: [CellValue] = [.number(42.5), .string("vá ô — tiếng Việt <&>"), .bool(true), .empty, .number(-7), .string("Mã")]
        for (i, c) in plain.prefix(6).enumerated() { plan.edits.append((c.reference, values[i % values.count])) }
        if let last = plain.last { plan.edits.append((last.reference, .string("ô cuối"))) }
        if let row = plain.first?.reference.row {
            plan.edits.append((CellReference(column: maxCol + 2, row: row), .number(1)))
            plan.edits.append((CellReference(column: maxCol + 1, row: row), .string("cột mới")))
        }
        let used = Set(cells.map(\.reference.row))
        if maxRow > 1, let gap = (1...maxRow).first(where: { !used.contains($0) }) {
            plan.edits.append((CellReference(column: 2, row: gap), .string("hàng chen giữa")))
        }
        plan.edits.append((CellReference(column: 1, row: maxRow + 2), .number(100)))
        plan.edits.append((CellReference(column: 3, row: maxRow + 2), .string("hàng mới")))
        plan.edits.append((CellReference(column: 2, row: maxRow + 5), .bool(false)))
        return plan
    }

    func testPatchedSheetMatchesDOMPathOnEveryFixture() throws {
        var supported = 0
        for path in Self.fixtures {
            let data = try Fixtures.data(path)
            let probe = try Workbook(data: data)
            for (index, info) in probe.sheets.enumerated() where info.kind == .worksheet {
                let context = "\(path) sheet \(info.name)"
                // Mỗi ô một giá trị (lần sau cùng thắng), áp theo thứ tự ô tăng dần ở CẢ hai đường để chỉ số
                // trong bảng chuỗi dùng chung trùng nhau.
                var unique: [CellReference: CellValue] = [:]
                for (ref, value) in plan(for: try probe.worksheet(at: index).cells).edits { unique[ref] = value }
                let edits = unique.keys.sorted().map { ($0, unique[$0]!) }

                // Đường vá (mở lười, không dựng DOM sheet).
                let patched = try Workbook(data: data, deferValidation: true, lazyModel: true)
                let patcher: SheetPatcher
                do {
                    patcher = try patched.patcher(forSheetAt: index)
                    for (ref, value) in edits { try patcher.setValue(value, at: ref) }
                    try patcher.commit()
                } catch let e as SheetPatchError {
                    guard case .unsupported = e else { throw e }
                    continue
                }
                supported += 1

                // Đường DOM với đúng loạt sửa đó.
                let dom = try Workbook(data: data)
                let ws = try dom.worksheet(at: index)
                for (ref, value) in edits { try ws.setValue(value, at: ref.a1) }

                let part = try XCTUnwrap(info.part)
                let a = try XDocument(data: try patched.package.data(of: part))
                let b = try XDocument(data: try dom.package.data(of: part))
                assertSameTree(a.root, b.root, context)

                // Lưu → mở lại: mọi ô của mọi sheet phải bằng nhau giữa hai đường.
                let reA = try Workbook(data: try patched.save())
                let reB = try Workbook(data: try dom.save())
                for (i, s) in reA.sheets.enumerated() where s.kind == .worksheet {
                    XCTAssertEqual(try reA.worksheet(at: i).cells, try reB.worksheet(at: i).cells, "\(context) → mở lại sheet \(s.name)")
                }
            }
        }
        XCTAssertGreaterThanOrEqual(supported, 8, "đường vá phải áp được cho phần lớn sheet mẫu, không được rơi hết về DOM")
    }

    // MARK: Trường hợp dựng tay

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
        return try Workbook(data: try package.save(), deferValidation: true, lazyModel: true)
    }

    private let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"

    private func sheet(_ body: String, head: String = "") -> String {
        "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\">\(head)<sheetData>\(body)</sheetData><pageMargins left=\"0.7\" right=\"0.7\" top=\"0.75\" bottom=\"0.75\" header=\"0.3\" footer=\"0.3\"/></worksheet>"
    }

    private func assertUnsupported(_ body: () throws -> Void, _ message: String, line: UInt = #line) {
        XCTAssertThrowsError(try body(), message, line: line) { error in
            guard case SheetPatchError.unsupported = error else { return XCTFail("\(message): lỗi \(error)", line: line) }
        }
    }

    func testUntouchedRowsStayByteIdenticalAndDimensionIsCreated() throws {
        let untouched1 = "<row r=\"1\"  spans=\"1:2\"><c r=\"A1\"   s=\"0\"><v>1</v></c><c r=\"B1\"><v>2</v></c></row>"
        let untouched3 = "<row r=\"3\"><c r=\"A3\" t=\"inlineStr\"><is><t xml:space=\"preserve\"> giữ nguyên </t></is></c></row>"
        let wb = try workbook(sheetXML: sheet(untouched1 + "\n  <row r=\"2\"><c r=\"A2\"><v>5</v></c></row>\n  " + untouched3))
        let patcher = try wb.patcher(forSheetAt: 0)
        try patcher.setValue(.number(9), at: "A2")
        try patcher.setValue(.string("xa"), at: "D7")
        try patcher.commit()
        let part = PartName("/xl/worksheets/sheet1.xml")
        let text = String(decoding: try wb.package.data(of: part), as: UTF8.self)
        XCTAssertTrue(text.contains(untouched1), "hàng 1 không bị đụng phải giữ nguyên byte")
        XCTAssertTrue(text.contains(untouched3), "hàng 3 không bị đụng phải giữ nguyên byte")
        XCTAssertTrue(text.contains("<dimension ref=\"A2:D7\"/>"), "phải tạo dimension như đường DOM: \(text.prefix(200))")
        XCTAssertFalse(wb.package.isXMLLoaded(part), "đường vá không được dựng DOM của sheet trong gói")
        let reopened = try Workbook(data: try wb.save())
        let ws = try reopened.worksheet(at: 0)
        XCTAssertEqual(try ws.value("A2"), .number(9))
        XCTAssertEqual(try ws.value("D7"), .string("xa"))
        XCTAssertEqual(try ws.value("A3"), .string(" giữ nguyên "))
    }

    func testExistingDimensionInsideRangeKeepsHeadBytes() throws {
        let head = "<sheetPr><tabColor rgb=\"FF00FF00\"/></sheetPr><dimension ref=\"A1:C9\"/><sheetViews><sheetView  workbookViewId=\"0\"/></sheetViews>"
        let wb = try workbook(sheetXML: sheet("<row r=\"1\"><c r=\"A1\"><v>1</v></c></row>", head: head))
        let patcher = try wb.patcher(forSheetAt: 0)
        try patcher.setValue(.number(2), at: "B2")
        try patcher.commit()
        let text = String(decoding: try wb.package.data(of: PartName("/xl/worksheets/sheet1.xml")), as: UTF8.self)
        XCTAssertTrue(text.contains(head), "ô nằm trong dimension cũ thì phần đầu sheet giữ nguyên byte")
    }

    func testUnsupportedCasesLeavePackageUntouched() throws {
        let part = PartName("/xl/worksheets/sheet1.xml")
        // Ô đích thuộc công thức chia sẻ (cần bung cả nhóm).
        var wb = try workbook(sheetXML: sheet("<row r=\"1\"><c r=\"A1\"><f t=\"shared\" ref=\"A1:A2\" si=\"0\">1+1</f><v>2</v></c><c r=\"B1\"><v>3</v></c></row><row r=\"2\"><c r=\"A2\"><f t=\"shared\" si=\"0\"/><v>2</v></c></row>"))
        var before = try wb.package.data(of: part)
        var patcher = try wb.patcher(forSheetAt: 0)
        try patcher.setValue(.number(5), at: "B1")
        try patcher.setValue(.number(5), at: "A1") // ô CHỦ của nhóm chia sẻ
        assertUnsupported({ try patcher.commit() }, "ô chủ của công thức chia sẻ")
        XCTAssertEqual(try wb.package.data(of: part), before, "từ chối thì byte sheet không đổi")
        // Ô nằm trong vùng công thức mảng/bảng dữ liệu: từ chối khi commit (ô ngoài vùng thì vá được, xem test riêng).
        for (formula, label) in [("<f t=\"dataTable\" ref=\"A1:A2\"/>", "bảng dữ liệu"), ("<f t=\"array\" ref=\"A1:A2\">B1:B2*2</f>", "công thức mảng")] {
            wb = try workbook(sheetXML: sheet("<row r=\"1\"><c r=\"A1\" t=\"str\">\(formula)<v>x</v></c></row><row r=\"2\"><c r=\"A2\"><v>1</v></c></row>"))
            before = try wb.package.data(of: part)
            patcher = try wb.patcher(forSheetAt: 0)
            try patcher.setValue(.number(5), at: "A2") // thành viên của vùng, không phải ô chủ
            assertUnsupported({ try patcher.commit() }, "ô trong vùng \(label)")
            XCTAssertEqual(try wb.package.data(of: part), before)
        }
        // Thẻ mảng không có ref đọc được ⇒ từ chối ngay (an toàn).
        wb = try workbook(sheetXML: sheet("<row r=\"1\"><c r=\"A1\"><f t=\"array\">B1:B2*2</f><v>2</v></c></row>"))
        assertUnsupported({ _ = try wb.patcher(forSheetAt: 0) }, "mảng không có ref")
        // Số hàng ngầm định.
        wb = try workbook(sheetXML: sheet("<row><c r=\"A1\"><v>1</v></c></row>"))
        assertUnsupported({ _ = try wb.patcher(forSheetAt: 0) }, "hàng ngầm định")
        // Ô không ghi địa chỉ trong hàng bị sửa.
        wb = try workbook(sheetXML: sheet("<row r=\"1\"><c><v>1</v></c></row><row r=\"2\"><c r=\"A2\"><v>1</v></c></row>"))
        before = try wb.package.data(of: part)
        patcher = try wb.patcher(forSheetAt: 0)
        try patcher.setValue(.number(5), at: "C1")
        assertUnsupported({ try patcher.commit() }, "ô ngầm định")
        XCTAssertEqual(try wb.package.data(of: part), before)
        // sheetData tự đóng.
        wb = try workbook(sheetXML: "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\"><sheetData/></worksheet>")
        assertUnsupported({ _ = try wb.patcher(forSheetAt: 0) }, "sheetData tự đóng")
        // Sheet đang mở bằng đường DOM.
        wb = try workbook(sheetXML: sheet("<row r=\"1\"><c r=\"A1\"><v>1</v></c></row>"))
        let ws = try wb.worksheet(at: 0)
        assertUnsupported({ _ = try wb.patcher(forSheetAt: 0) }, "sheet đang ở dạng DOM")
        _ = ws
    }

    func testEmptySheetDataAppendsRowsAndGuardsReuse() throws {
        let wb = try workbook(sheetXML: sheet(""))
        let patcher = try wb.patcher(forSheetAt: 0)
        try patcher.setValue(.string("b"), at: "B3")
        try patcher.setValue(.string("a"), at: "A1")
        try patcher.setValue(.string("ghi đè"), at: "A1")
        XCTAssertThrowsError(try patcher.setValue(.string(String(repeating: "x", count: 32_768)), at: "A2"))
        try patcher.commit()
        XCTAssertThrowsError(try patcher.commit()) { XCTAssertEqual($0 as? SheetPatchError, .alreadyCommitted) }
        XCTAssertThrowsError(try patcher.setValue(.number(1), at: "A9"))
        let reopened = try Workbook(data: try wb.save())
        XCTAssertEqual(try reopened.worksheet(at: 0).cells.map { "\($0.reference.a1)=\($0.value)" },
                       ["A1=string(\"ghi đè\")", "B3=string(\"b\")"])
        // Vá lần hai trên cùng sổ (bộ vá mới đọc byte đã vá).
        let again = try wb.patcher(forSheetAt: 0)
        try again.setValue(.number(7), at: "A2")
        try again.commit()
        XCTAssertEqual(try Workbook(data: try wb.save()).worksheet(at: 0).cells.map(\.reference.a1), ["A1", "A2", "B3"])
    }

    // MARK: Công thức, định dạng, calcChain

    /// Gói có calcChain để kiểm việc hủy nó.
    private func workbookWithCalcChain(sheetXML: String) throws -> Workbook {
        let rels = "http://schemas.openxmlformats.org/package/2006/relationships"
        let od = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let package = OPCPackage()
        package.setData(Data("<?xml version=\"1.0\"?><workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"\(od)\"><sheets><sheet name=\"S\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>".utf8),
                        for: PartName("/xl/workbook.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml")
        package.setData(Data(sheetXML.utf8), for: PartName("/xl/worksheets/sheet1.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml")
        package.setData(Data("<?xml version=\"1.0\"?><calcChain xmlns=\"\(ns)\"><c r=\"A1\" i=\"1\"/></calcChain>".utf8),
                        for: PartName("/xl/calcChain.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.calcChain+xml")
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(od)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>".utf8),
                        for: PartName("/_rels/.rels"))
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(od)/worksheet\" Target=\"worksheets/sheet1.xml\"/><Relationship Id=\"rId2\" Type=\"\(od)/calcChain\" Target=\"calcChain.xml\"/></Relationships>".utf8),
                        for: PartName("/xl/_rels/workbook.xml.rels"))
        return try Workbook(data: try package.save(), deferValidation: true, lazyModel: true)
    }

    func testPlainFormulaTargetIsOverwrittenAndCalcChainIsDropped() throws {
        let body = sheet("<row r=\"1\"><c r=\"A1\"><f>1+1</f><v>2</v></c><c r=\"B1\"><v>3</v></c></row>")
        // Ghi giá trị lên ô công thức thường: công thức bị bỏ, calcChain bị hủy (như Worksheet.setValue).
        let wb = try workbookWithCalcChain(sheetXML: body)
        XCTAssertTrue(wb.package.hasPart(PartName("/xl/calcChain.xml")))
        let patcher = try wb.patcher(forSheetAt: 0)
        try patcher.setValue(.number(5), at: "A1")
        try patcher.commit()
        let reopened = try Workbook(data: try wb.save())
        XCTAssertEqual(try reopened.worksheet(at: 0).value("A1"), .number(5))
        XCTAssertNil(try reopened.worksheet(at: 0).cell("A1")?.formula)
        XCTAssertFalse(reopened.package.hasPart(PartName("/xl/calcChain.xml")), "calcChain phải bị hủy")

        // Cùng thao tác bằng đường DOM cho cùng kết quả.
        let dom = try Workbook(data: try workbookWithCalcChain(sheetXML: body).save())
        try dom.worksheet(at: 0).setValue(.number(5), at: "A1")
        let domReopened = try Workbook(data: try dom.save())
        XCTAssertEqual(try reopened.worksheet(at: 0).cells, try domReopened.worksheet(at: 0).cells)
        XCTAssertEqual(reopened.package.hasPart(PartName("/xl/calcChain.xml")), domReopened.package.hasPart(PartName("/xl/calcChain.xml")))

        // Ghi công thức mới (kể cả lên ô trống) cũng hủy calcChain; chỉ đặt định dạng thì KHÔNG.
        let formulaWB = try workbookWithCalcChain(sheetXML: body)
        let fp = try formulaWB.patcher(forSheetAt: 0)
        try fp.setFormula("=B1*2", cachedValue: .number(6), at: "C1")
        try fp.commit()
        let formulaReopened = try Workbook(data: try formulaWB.save())
        XCTAssertEqual(try formulaReopened.worksheet(at: 0).cell("C1")?.formula, "B1*2")
        XCTAssertEqual(try formulaReopened.worksheet(at: 0).value("C1"), .number(6))
        XCTAssertFalse(formulaReopened.package.hasPart(PartName("/xl/calcChain.xml")))

        let styleWB = try workbookWithCalcChain(sheetXML: body)
        let sp = try styleWB.patcher(forSheetAt: 0)
        try sp.setStyleIndex(3, at: "B1")
        try sp.commit()
        XCTAssertTrue(styleWB.package.hasPart(PartName("/xl/calcChain.xml")), "chỉ đổi định dạng không làm mất calcChain")
        XCTAssertEqual(try Workbook(data: try styleWB.save()).worksheet(at: 0).cell("B1")?.styleIndex, 3)
    }

    func testEditsAreMergedLikeSequentialWorksheetCalls() throws {
        let body = sheet("<row r=\"1\"><c r=\"A1\" s=\"2\"><v>1</v></c></row>")
        let wb = try workbook(sheetXML: body)
        let p = try wb.patcher(forSheetAt: 0)
        try p.setStyleIndex(5, at: "A1")              // định dạng
        try p.setFormula("A2+1", cachedValue: .number(9), at: "A1") // rồi công thức: không đổi định dạng đã đặt
        try p.setStyleIndex(0, at: "B2")               // định dạng 0 trên ô chưa có: tạo ô không thuộc tính s
        try p.setValue(.string("x"), at: "B2")
        try p.commit()
        let dom = try workbook(sheetXML: body)
        let ws = try dom.worksheet(at: 0)
        try ws.setStyleIndex(5, at: "A1")
        try ws.setFormula("A2+1", at: "A1", cachedValue: .number(9))
        try ws.setStyleIndex(0, at: "B2")
        try ws.setValue(.string("x"), at: "B2")
        let part = PartName("/xl/worksheets/sheet1.xml")
        assertSameTree(try XDocument(data: try wb.package.data(of: part)).root,
                       try XDocument(data: try dom.package.data(of: part)).root, "gộp ghi")
        let cell = try XCTUnwrap(try Workbook(data: try wb.save()).worksheet(at: 0).cell("A1"))
        XCTAssertEqual(cell.styleIndex, 5)
        XCTAssertEqual(cell.formula, "A2+1")
    }

    func testFormulaAndStyleEditsMatchDOMPathOnEveryFixture() throws {
        var supported = 0
        for path in Self.fixtures {
            let data = try Fixtures.data(path)
            let probe = try Workbook(data: data)
            let styleIndex = (probe.styles?.cellFormatCount ?? 0) > 1 ? 1 : 0
            for (index, info) in probe.sheets.enumerated() where info.kind == .worksheet {
                let context = "\(path) sheet \(info.name)"
                let cells = try probe.worksheet(at: index).cells
                let plain = cells.filter { $0.formula == nil }
                let maxRow = cells.map(\.reference.row).max() ?? 1
                let plainFormula = cells.first { $0.formula != nil && $0.formulaType == nil }
                // Mỗi bước là một lệnh Worksheet tương ứng; chạy lần lượt trên cả hai đường.
                enum Step { case value(CellValue, String), formula(String, CellValue, String), style(Int, String) }
                var steps: [Step] = []
                if plain.count > 0 { steps.append(.formula("1+1", .number(2), plain[0].reference.a1)) }
                if plain.count > 1 { steps.append(.formula("=\"x\"&\"y\"", .string("xy"), plain[1].reference.a1)) }
                if plain.count > 2 { steps.append(.formula("TRUE", .bool(true), plain[2].reference.a1)) }
                if plain.count > 3 { steps.append(.style(styleIndex, plain[3].reference.a1)) }
                if let f = plainFormula { steps.append(.value(.number(5), f.reference.a1)) }
                let newCell = CellReference(column: 2, row: maxRow + 4).a1
                steps.append(.formula("SUM(A1:A3)", .number(1), newCell))
                steps.append(.style(styleIndex, newCell))
                steps.append(.value(.string("giá trị — Việt"), CellReference(column: 1, row: maxRow + 6).a1))

                let patched = try Workbook(data: data, deferValidation: true, lazyModel: true)
                do {
                    let patcher = try patched.patcher(forSheetAt: index)
                    for step in steps {
                        switch step {
                        case .value(let v, let a1): try patcher.setValue(v, at: a1)
                        case .formula(let f, let c, let a1): try patcher.setFormula(f, cachedValue: c, at: a1)
                        case .style(let st, let a1): try patcher.setStyleIndex(st, at: a1)
                        }
                    }
                    try patcher.commit()
                } catch SheetPatchError.unsupported { continue }
                supported += 1

                let dom = try Workbook(data: data)
                let ws = try dom.worksheet(at: index)
                for step in steps {
                    switch step {
                    case .value(let v, let a1): try ws.setValue(v, at: a1)
                    case .formula(let f, let c, let a1): try ws.setFormula(f, at: a1, cachedValue: c)
                    case .style(let st, let a1): try ws.setStyleIndex(st, at: a1)
                    }
                }
                let part = try XCTUnwrap(info.part)
                assertSameTree(try XDocument(data: try patched.package.data(of: part)).root,
                               try XDocument(data: try dom.package.data(of: part)).root, context)
                let reA = try Workbook(data: try patched.save()), reB = try Workbook(data: try dom.save())
                for (i, s) in reA.sheets.enumerated() where s.kind == .worksheet {
                    XCTAssertEqual(try reA.worksheet(at: i).cells, try reB.worksheet(at: i).cells, "\(context) → mở lại \(s.name)")
                }
                for name in reA.package.partNames.map(\.description).filter({ $0.hasSuffix("calcChain.xml") }) + reB.package.partNames.map(\.description).filter({ $0.hasSuffix("calcChain.xml") }) {
                    XCTAssertEqual(reA.package.hasPart(PartName(name)), reB.package.hasPart(PartName(name)), "\(context): calcChain")
                }
                XCTAssertEqual(reA.package.partNames.map(\.description).sorted(), reB.package.partNames.map(\.description).sorted(), "\(context): danh sách phần")
            }
        }
        XCTAssertGreaterThanOrEqual(supported, 8, "đường vá phải áp được cho phần lớn sheet mẫu")
    }

    // MARK: Xóa vùng

    func testClearRangeKeepsOtherRowsStyleAndAppliesAfterWrites() throws {
        let row1 = "<row r=\"1\"><c r=\"A1\"><v>1</v></c></row>"
        let row4 = "<row r=\"4\"><c r=\"A4\" t=\"inlineStr\"><is><t>giữ</t></is></c></row>"
        let body = row1
            + "<row r=\"2\"><c r=\"A2\" s=\"3\"><v>7</v></c><c r=\"B2\"><f>A1+1</f><v>2</v></c><c r=\"C2\"><v>9</v></c></row>"
            + "<row r=\"3\"><c r=\"A3\"><v>8</v></c></row>" + row4
        let wb = try workbookWithCalcChain(sheetXML: sheet(body))
        let patcher = try wb.patcher(forSheetAt: 0)
        try patcher.setValue(.string("mới"), at: "A3")          // bị xóa sau
        try patcher.setValue(.number(5), at: "E9")              // ngoài vùng xóa, giữ lại
        patcher.clear(range: CellRange("A2:C3")!)
        try patcher.commit()
        let part = PartName("/xl/worksheets/sheet1.xml")
        let text = String(decoding: try wb.package.data(of: part), as: UTF8.self)
        XCTAssertTrue(text.contains(row1), "hàng ngoài vùng xóa giữ nguyên byte")
        XCTAssertTrue(text.contains(row4), "hàng ngoài vùng xóa giữ nguyên byte")
        let ws = try Workbook(data: try wb.save()).worksheet(at: 0)
        XCTAssertEqual(try ws.value("A2"), .empty, "xóa giá trị")
        XCTAssertEqual(try ws.cell("A2")?.styleIndex, 3, "ô có định dạng vẫn còn, chỉ mất giá trị")
        XCTAssertNil(try ws.cell("C2"), "ô trống không định dạng bị gỡ")
        XCTAssertNil(try ws.cell("B2")?.formula, "công thức bị xóa")
        XCTAssertEqual(try ws.value("A3"), .empty, "xóa thắng ghi")
        XCTAssertEqual(try ws.value("E9"), .number(5))
        XCTAssertEqual(try ws.value("A4"), .string("giữ"))
        XCTAssertFalse(try Workbook(data: try wb.save()).package.hasPart(PartName("/xl/calcChain.xml")), "xóa công thức hủy calcChain")
    }

    func testClearRangeRejectsSharedFormulaMaster() throws {
        let part = PartName("/xl/worksheets/sheet1.xml")
        let wb = try workbook(sheetXML: sheet("<row r=\"1\"><c r=\"A1\"><f t=\"shared\" ref=\"A1:A2\" si=\"0\">1+1</f><v>2</v></c></row><row r=\"2\"><c r=\"A2\"><f t=\"shared\" si=\"0\"/><v>2</v></c></row>"))
        let before = try wb.package.data(of: part)
        let patcher = try wb.patcher(forSheetAt: 0)
        patcher.clear(range: CellRange("A1")!) // ô chủ
        assertUnsupported({ try patcher.commit() }, "xóa ô chủ của công thức chia sẻ")
        XCTAssertEqual(try wb.package.data(of: part), before, "từ chối thì gói chưa bị đổi")
    }

    /// Xóa nhiều hàng hơn một lượt xử lý: kết quả giống đường DOM, kể cả hàng cách quãng, hàng vừa ghi vừa xóa, hàng mới nối cuối.
    func testClearingManyRowsInBatchesMatchesDOM() throws {
        let part = PartName("/xl/worksheets/sheet1.xml")
        func row(_ r: Int, _ b: String) -> String {
            "<row r=\"\(r)\"><c r=\"A\(r)\" s=\"\(r % 4)\"><v>\(r)</v></c><c r=\"B\(r)\">\(b)</c><c r=\"D\(r)\"><v>1</v></c></row>"
        }
        let count = SheetPatcher.clearBatchRows * 3 + 7
        let numbers = (1...count).map { $0 > 300 ? $0 + 5 : $0 }
        let xml = sheet(numbers.map { row($0, $0 % 3 == 0 ? "<f>A\($0)*2</f><v>0</v>" : "<v>2</v>") }.joined())
        let last = numbers.last!
        let range = CellRange("A4:B1048576")!
        func describe(_ c: Cell) -> String { "\(c.reference.a1)|\(c.value)|\(c.formula ?? "-")|\(c.styleIndex)" }
        for appends in [false, true] {
            let wb = try workbook(sheetXML: xml)
            let patcher = try wb.patcher(forSheetAt: 0)
            let dom = try workbook(sheetXML: xml)
            let ws = try dom.worksheet(at: 0)
            var writes = ["A10": 5.0, "C400": 7.0, "D700": 8.0]
            if appends { writes["A\(last + 2)"] = 9 }
            for (ref, value) in writes {
                try patcher.setValue(.number(value), at: ref)
                try ws.setValue(value, at: ref)
            }
            patcher.clear(range: range)
            for cell in ws.cells where range.contains(cell.reference) { try ws.clear(cell.reference.a1) }
            try patcher.commit()
            let saved = try wb.save()
            let got = try Workbook(data: saved).worksheet(at: 0).cells.map(describe)
            let want = try Workbook(data: try dom.save()).worksheet(at: 0).cells.map(describe)
            XCTAssertEqual(got, want, "appends=\(appends)")
            let text = String(decoding: try wb.package.data(of: part), as: UTF8.self)
            XCTAssertTrue(text.contains(row(2, "<v>2</v>")), "hàng ngoài vùng giữ nguyên byte")
            let reader = try Workbook(data: saved, deferValidation: true, lazyModel: true).rowReader(forSheetAt: 0)
            XCTAssertNil(try reader.firstContentCell(in: range))
            XCTAssertEqual(try reader.firstContentCell(in: CellRange("B3:D1048576")!)?.a1, "B3")
        }
        // Từ chối ở lượt sau cùng thì gói chưa bị đổi.
        let shared = "<f t=\"shared\" ref=\"B\(last):B\(last + 1)\" si=\"0\">1+1</f><v>2</v>"
        let wb = try workbook(sheetXML: sheet(numbers.map { row($0, $0 == last ? shared : "<v>2</v>") }.joined()))
        let before = try wb.package.data(of: part)
        let patcher = try wb.patcher(forSheetAt: 0)
        patcher.clear(range: CellRange("A1:B1048576")!)
        assertUnsupported({ try patcher.commit() }, "ô chủ nằm ở lượt cuối")
        XCTAssertEqual(try wb.package.data(of: part), before)
    }

    /// Sheet có công thức mảng ở nơi khác vẫn vá được; chỉ ô trong vùng mảng bị từ chối. Hàng chứa công thức mảng
    /// ngoài vùng ghi giữ nguyên byte.
    func testCellsOutsideArrayRangeArePatchedAndArrayRowsStayIdentical() throws {
        let arrayRow = "<row r=\"3\"><c r=\"A3\"><f t=\"array\" ref=\"A3:A4\">B3:B4*2</f><v>2</v></c></row><row r=\"4\"><c r=\"A4\"><v>4</v></c></row>"
        let wb = try workbook(sheetXML: sheet("<row r=\"1\"><c r=\"A1\"><v>1</v></c></row>" + arrayRow))
        let patcher = try wb.patcher(forSheetAt: 0)
        try patcher.setValue(.number(9), at: "A1")
        try patcher.setValue(.string("mới"), at: "C9")
        patcher.clear(range: CellRange("A1:B2")!)
        try patcher.commit()
        let text = String(decoding: try wb.package.data(of: PartName("/xl/worksheets/sheet1.xml")), as: UTF8.self)
        XCTAssertTrue(text.contains(arrayRow), "hàng công thức mảng không bị đụng phải giữ nguyên byte")
        let ws = try Workbook(data: try wb.save()).worksheet(at: 0)
        XCTAssertEqual(try ws.value("C9"), .string("mới"))
        XCTAssertEqual(try ws.value("A1"), .empty, "xóa thắng ghi")
        // Vùng xóa chạm vùng mảng ⇒ từ chối.
        let wb2 = try workbook(sheetXML: sheet(arrayRow))
        let p2 = try wb2.patcher(forSheetAt: 0)
        p2.clear(range: CellRange("A4:B5")!)
        assertUnsupported({ try p2.commit() }, "xóa chạm vùng mảng")
    }

    /// Ô CON của nhóm công thức chia sẻ vá được: ô chủ và các ô con khác giữ nguyên byte; kết quả từng ô (đã bung công thức)
    /// giống đường DOM, vốn bung cả nhóm thành công thức thường.
    func testSharedFormulaChildrenArePatchedAndMatchDOM() throws {
        func rows() -> String {
            var out = "<row r=\"1\"><c r=\"A1\"><v>1</v></c><c r=\"B1\"><f t=\"shared\" ref=\"B1:B6\" si=\"0\">A1*2</f><v>2</v></c></row>"
            for r in 2...6 {
                out += "<row r=\"\(r)\"><c r=\"A\(r)\"><v>\(r)</v></c><c r=\"B\(r)\"><f t=\"shared\" si=\"0\"/><v>\(r * 2)</v></c></row>"
            }
            return out
        }
        let xml = sheet(rows())
        for (label, setup) in [
            ("giá trị", { (p: SheetPatcher) in try p.setValue(.number(99), at: "B3") }),
            ("công thức", { (p: SheetPatcher) in try p.setFormula("A3+100", cachedValue: .number(103), at: "B3") }),
            ("xóa", { (p: SheetPatcher) in p.clear(range: CellRange("B3:B4")!) }),
        ] as [(String, (SheetPatcher) throws -> Void)] {
            let wb = try workbook(sheetXML: xml)
            let patcher = try wb.patcher(forSheetAt: 0)
            try setup(patcher)
            try patcher.commit()
            let text = String(decoding: try wb.package.data(of: PartName("/xl/worksheets/sheet1.xml")), as: UTF8.self)
            XCTAssertTrue(text.contains("<f t=\"shared\" ref=\"B1:B6\" si=\"0\">A1*2</f>"), "\(label): ô chủ giữ nguyên")
            XCTAssertTrue(text.contains("<row r=\"5\"><c r=\"A5\"><v>5</v></c><c r=\"B5\"><f t=\"shared\" si=\"0\"/><v>10</v></c></row>"),
                          "\(label): ô con khác giữ nguyên byte")
            // Đường DOM làm cùng việc.
            let dom = try workbook(sheetXML: xml)
            let ws = try dom.worksheet(at: 0)
            switch label {
            case "giá trị": try ws.setValue(.number(99), at: "B3")
            case "công thức": try ws.setFormula("A3+100", at: "B3", cachedValue: .number(103))
            default: try ws.clear("B3"); try ws.clear("B4")
            }
            // So phần ngữ nghĩa: đường DOM bung nhóm thành công thức thường (`formulaType` nil), đường vá giữ nhóm
            // (`formulaType` "shared" cho ô chủ/ô con còn lại); địa chỉ, giá trị, công thức đã bung và định dạng phải trùng.
            func semantic(_ cells: [Cell]) -> [String] {
                cells.map { "\($0.reference.a1)|\($0.value)|\($0.formula ?? "-")|\($0.styleIndex)" }
            }
            let a = semantic(try Workbook(data: try wb.save()).worksheet(at: 0).cells)
            let b = semantic(try Workbook(data: try dom.save()).worksheet(at: 0).cells)
            XCTAssertEqual(a, b, "\(label): ô đã bung công thức phải giống đường DOM")
        }
    }
}
