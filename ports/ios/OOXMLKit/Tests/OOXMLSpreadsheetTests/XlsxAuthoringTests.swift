import XCTest
@testable import OOXMLSpreadsheet
import OOXMLPackage
import OOXMLTestSupport

/// GĐ C soạn thảo XLSX — sửa CF/DV/comment/bảng/pivot/chart đã có,
/// insert/delete cột qua bảng, Strict namespace. Mỗi test mở–sửa–lưu–đóng–mở lại.
final class XlsxAuthoringTests: XCTestCase {
    func load(_ fixture: String, sheet: String) throws -> (Workbook, Worksheet) {
        let wb = try Workbook(data: try Fixtures.data(fixture))
        return (wb, try wb.worksheet(named: sheet))
    }

    func formula(_ ws: Worksheet, _ a1: String) -> String? {
        CellReference(a1).flatMap { ws.cell($0)?.formula }
    }

    // MARK: - Conditional formatting

    func testCFRead() throws {
        let (_, ws) = try load("real/sample-sheet-validation.xlsx", sheet: "Kiểm tra")
        let rules = ws.conditionalFormattings
        XCTAssertEqual(rules.count, 3)
        XCTAssertEqual(rules[0].ranges.map(\.description), ["A2:A4"])
        XCTAssertEqual(rules[0].rule.type, "cellIs")
        XCTAssertEqual(rules[0].rule.operator, "greaterThan")
        XCTAssertEqual(rules[0].rule.formula, ["80"])
        XCTAssertEqual(rules[0].rule.priority, 1)
        XCTAssertEqual(rules[0].rule.differentialStyleID, 0)
        XCTAssertEqual(rules[1].rule.type, "cellIs")
        XCTAssertEqual(rules[1].rule.operator, "lessThan")
        XCTAssertEqual(rules[1].rule.formula, ["50"])
        XCTAssertEqual(rules[1].rule.priority, 2)
        XCTAssertEqual(rules[1].rule.differentialStyleID, 1)
        XCTAssertEqual(rules[2].rule.type, "containsBlanks")
        XCTAssertEqual(rules[2].rule.formula, [])
        XCTAssertEqual(rules[2].rule.priority, 3)
        XCTAssertEqual(rules[2].rule.differentialStyleID, 2)
    }

    func testCFUpdate() throws {
        let data = try Fixtures.data("real/sample-sheet-validation.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "Kiểm tra")
        try ws.updateConditionalFormatting(at: 0, range: CellRange("A2:A4")!,
                                           rule: CFRule(type: "cellIs", operator: "greaterThanOrEqual",
                                                        formula: ["90"], priority: 1, differentialStyleID: 0))
        let rules = ws.conditionalFormattings
        XCTAssertEqual(rules[0].rule.operator, "greaterThanOrEqual")
        XCTAssertEqual(rules[0].rule.formula, ["90"])
        XCTAssertEqual(rules[1].rule.formula, ["50"])
        let saved = try wb.save()
        Fixtures.publishArtifact(saved, name: "gđc-cf-update.xlsx")
        let re = try Workbook(data: saved)
        let reRules = try re.worksheet(named: "Kiểm tra").conditionalFormattings
        XCTAssertEqual(reRules[0].rule.operator, "greaterThanOrEqual")
        XCTAssertEqual(reRules[0].rule.formula, ["90"])
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet1.xml"],
                             requireChanged: ["xl/worksheets/sheet1.xml"], name: "gđc-cf-update.xlsx")
    }

    func testCFUpdateChangesRangeSplitsElement() throws {
        // Fixture có 1 <conditionalFormatting> chứa 3 quy tắc; đổi vùng của quy tắc
        // giữa thì quy tắc đó phải tách sang phần tử riêng, 2 quy tắc còn lại giữ vùng cũ.
        let data = try Fixtures.data("real/sample-sheet-validation.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "Kiểm tra")
        try ws.updateConditionalFormatting(at: 1, range: CellRange("B2:B4")!,
                                           rule: CFRule(type: "cellIs", operator: "lessThan",
                                                        formula: ["50"], priority: 2, differentialStyleID: 1))
        let rules = ws.conditionalFormattings
        XCTAssertEqual(rules.count, 3)
        // Quy tắc tách ra thành phần tử riêng nên đứng cuối theo thứ tự tài liệu.
        XCTAssertEqual(rules[0].ranges.map(\.description), ["A2:A4"])
        XCTAssertEqual(rules[0].rule.formula, ["80"])
        XCTAssertEqual(rules[1].ranges.map(\.description), ["A2:A4"])
        XCTAssertEqual(rules[1].rule.type, "containsBlanks")
        XCTAssertEqual(rules[2].ranges.map(\.description), ["B2:B4"])
        XCTAssertEqual(rules[2].rule.formula, ["50"])
        let saved = try wb.save()
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "Kiểm tra").conditionalFormattings[2].ranges.map(\.description), ["B2:B4"])
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet1.xml"],
                             requireChanged: ["xl/worksheets/sheet1.xml"], name: "gđc-cf-split.xlsx")
    }

    func testCFRemove() throws {
        let data = try Fixtures.data("real/sample-sheet-validation.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "Kiểm tra")
        try ws.removeConditionalFormatting(at: 2)
        XCTAssertEqual(ws.conditionalFormattings.count, 2)
        XCTAssertEqual(ws.conditionalFormattings.map(\.rule.type), ["cellIs", "cellIs"])
        let saved = try wb.save()
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "Kiểm tra").conditionalFormattings.count, 2)
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet1.xml"],
                             requireChanged: ["xl/worksheets/sheet1.xml"], name: "gđc-cf-remove.xlsx")
    }

    func testCFVisualRead() throws {
        let (_, ws) = try load("xlsx/cf-visual.xlsx", sheet: "CF")
        let rules = ws.conditionalFormattings
        XCTAssertEqual(rules.count, 5)
        // colorScale: min / percent 50 / max, 3 màu (bỏ alpha FF).
        if case .colorScale(let thresholds, let colors) = rules[0].rule.visualFormat {
            XCTAssertEqual(thresholds.map(\.type), [.minimum, .percent, .maximum])
            XCTAssertEqual(thresholds[1].value, "50")
            XCTAssertEqual(colors, ["F8696B", "FFEB84", "63BE7B"])
        } else { XCTFail("quy tắc 0 phải là colorScale") }
        XCTAssertEqual(rules[0].rule.type, "colorScale")
        // dataBar: num 0 → num 50, màu 638EC6, showValue mặc định true.
        if case .dataBar(let minimum, let maximum, let color, let showValue) = rules[1].rule.visualFormat {
            XCTAssertEqual(minimum.type, .number)
            XCTAssertEqual(minimum.value, "0")
            XCTAssertEqual(maximum.type, .number)
            XCTAssertEqual(maximum.value, "50")
            XCTAssertEqual(color, "638EC6")
            XCTAssertTrue(showValue)
        } else { XCTFail("quy tắc 1 phải là dataBar") }
        // iconSet 3Arrows: percent 0/33/67, không đảo, hiện giá trị.
        if case .iconSet(let name, let thresholds, let reverse, let showValue) = rules[2].rule.visualFormat {
            XCTAssertEqual(name, "3Arrows")
            XCTAssertEqual(thresholds.map(\.value), ["0", "33", "67"])
            XCTAssertFalse(reverse)
            XCTAssertTrue(showValue)
        } else { XCTFail("quy tắc 2 phải là iconSet") }
        XCTAssertEqual(rules[3].rule.type, "expression")
        XCTAssertEqual(rules[3].rule.formula, ["$D1>30"])
        XCTAssertEqual(rules[3].rule.differentialStyleID, 0)
        // top10: rank=3 nằm trong extraAttributes để sửa mà không mất.
        XCTAssertEqual(rules[4].rule.type, "top10")
        XCTAssertEqual(rules[4].rule.extraAttributes["rank"], "3")
        XCTAssertEqual(rules[4].rule.differentialStyleID, 1)
    }

    func testCFVisualUpdate() throws {
        let data = try Fixtures.data("xlsx/cf-visual.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "CF")
        let newScale = CFVisualFormat.colorScale(
            thresholds: [CFThreshold(type: .minimum), CFThreshold(type: .percent, value: "75"), CFThreshold(type: .maximum)],
            colors: ["FF0000", "00FF00", "0000FF"])
        try ws.updateConditionalFormatting(at: 0, range: CellRange("A1:A5")!,
                                           rule: CFRule(type: "colorScale", formula: [], priority: 1, visualFormat: newScale))
        if case .colorScale(let thresholds, let colors) = ws.conditionalFormattings[0].rule.visualFormat {
            XCTAssertEqual(thresholds[1].value, "75")
            XCTAssertEqual(colors, ["FF0000", "00FF00", "0000FF"])
        } else { XCTFail("quy tắc 0 phải còn là colorScale sau khi sửa") }
        // top10 giữ nguyên rank sau khi sửa quy tắc khác.
        XCTAssertEqual(ws.conditionalFormattings[4].rule.extraAttributes["rank"], "3")
        let saved = try wb.save()
        let re = try Workbook(data: saved)
        if case .colorScale(_, let colors) = try re.worksheet(named: "CF").conditionalFormattings[0].rule.visualFormat {
            XCTAssertEqual(colors, ["FF0000", "00FF00", "0000FF"])
        } else { XCTFail("mở lại: quy tắc 0 phải còn là colorScale") }
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet1.xml"],
                             requireChanged: ["xl/worksheets/sheet1.xml"], name: "gđc-cf-visual-update.xlsx")
    }

    // MARK: - Kiểm tra dữ liệu

    func testDVRead() throws {
        let (_, ws) = try load("real/sample-sheet-validation.xlsx", sheet: "Kiểm tra")
        let rules = ws.dataValidations
        XCTAssertEqual(rules.count, 2)
        // Quy tắc list: formula2 "0" thừa của LibreOffice được bỏ.
        XCTAssertEqual(rules[0].rule.type, "list")
        XCTAssertEqual(rules[0].rule.formula1, "\"Đạt,Không đạt,Đang xử lý\"")
        XCTAssertNil(rules[0].rule.formula2)
        XCTAssertEqual(rules[0].rule.operator, "equal")
        XCTAssertTrue(rules[0].rule.allowBlank)
        XCTAssertEqual(rules[0].rule.extraAttributes["error"], "Giá trị phải thuộc danh sách Đạt, Không đạt, Đang xử lý.")
        XCTAssertEqual(rules[0].rule.extraAttributes["errorTitle"], "Giá trị không hợp lệ")
        XCTAssertEqual(rules[0].rule.extraAttributes["errorStyle"], "warning")
        XCTAssertEqual(rules[0].rule.extraAttributes["prompt"], "Chọn một giá trị trong danh sách.")
        XCTAssertEqual(rules[0].rule.extraAttributes["promptTitle"], "Trạng thái")
        XCTAssertEqual(rules[0].rule.extraAttributes["showDropDown"], "false")
        XCTAssertEqual(rules[0].rule.extraAttributes["showErrorMessage"], "true")
        XCTAssertEqual(rules[0].rule.extraAttributes["showInputMessage"], "true")
        XCTAssertEqual(rules[0].ranges.map(\.description), ["B2:B4"])
        // Quy tắc whole between 0–10.
        XCTAssertEqual(rules[1].rule.type, "whole")
        XCTAssertEqual(rules[1].rule.operator, "between")
        XCTAssertEqual(rules[1].rule.formula1, "0")
        XCTAssertEqual(rules[1].rule.formula2, "10")
        XCTAssertTrue(rules[1].rule.allowBlank)
        XCTAssertEqual(rules[1].ranges.map(\.description), ["C2:C4"])
    }

    func testDVUpdatePreservesExtras() throws {
        let data = try Fixtures.data("real/sample-sheet-validation.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "Kiểm tra")
        let old = ws.dataValidations[0].rule
        let updated = DataValidationRule(type: old.type, formula1: "\"Đạt,Không đạt\"", formula2: nil,
                                         operator: old.operator, allowBlank: old.allowBlank,
                                         extraAttributes: old.extraAttributes)
        try ws.updateDataValidation(at: 0, range: CellRange("B2:B4")!, rule: updated)
        let rules = ws.dataValidations
        XCTAssertEqual(rules[0].rule.formula1, "\"Đạt,Không đạt\"")
        XCTAssertNil(rules[0].rule.formula2)
        XCTAssertEqual(rules[0].rule.extraAttributes["errorTitle"], "Giá trị không hợp lệ")
        XCTAssertEqual(rules[0].rule.extraAttributes["showDropDown"], "false")
        XCTAssertEqual(rules[1].rule.formula2, "10")
        let saved = try wb.save()
        Fixtures.publishArtifact(saved, name: "gđc-dv-update.xlsx")
        let xml = try RoundTrip.partString(saved, "xl/worksheets/sheet1.xml")
        XCTAssertFalse(xml.contains("<formula2>0</formula2>"), "formula2 thừa của LibreOffice phải bị bỏ khi sửa")
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "Kiểm tra").dataValidations[0].rule.formula1, "\"Đạt,Không đạt\"")
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet1.xml"],
                             requireChanged: ["xl/worksheets/sheet1.xml"], name: "gđc-dv-update.xlsx")
    }

    func testDVUpdateRange() throws {
        let data = try Fixtures.data("real/sample-sheet-validation.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "Kiểm tra")
        let old = ws.dataValidations[1].rule
        try ws.updateDataValidation(at: 1, range: CellRange("C2:C5")!, rule: old)
        XCTAssertEqual(ws.dataValidations[1].ranges.map(\.description), ["C2:C5"])
        let saved = try wb.save()
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "Kiểm tra").dataValidations[1].ranges.map(\.description), ["C2:C5"])
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet1.xml"],
                             requireChanged: ["xl/worksheets/sheet1.xml"], name: "gđc-dv-range.xlsx")
    }

    func testDVRemove() throws {
        let data = try Fixtures.data("real/sample-sheet-validation.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "Kiểm tra")
        try ws.removeDataValidation(at: 0)
        XCTAssertEqual(ws.dataValidations.count, 1)
        XCTAssertEqual(ws.dataValidations[0].rule.type, "whole")
        let saved = try wb.save()
        let xml = try RoundTrip.partString(saved, "xl/worksheets/sheet1.xml")
        XCTAssertTrue(xml.contains("count=\"1\""), xml)
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "Kiểm tra").dataValidations.count, 1)
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet1.xml"],
                             requireChanged: ["xl/worksheets/sheet1.xml"], name: "gđc-dv-remove.xlsx")
    }

    // MARK: - Bình luận

    func testCommentsRead() throws {
        let (_, ws) = try load("xlsx/rich-excel.xlsx", sheet: "Dữ liệu")
        let comments = ws.comments
        XCTAssertEqual(comments.count, 1)
        XCTAssertEqual(comments[0].cell.a1, "C4")
        XCTAssertEqual(comments[0].author, "Trần Thị B")
        XCTAssertEqual(comments[0].text, "Kiểm tra lại tồn kho mực in")
    }

    func testCommentUpdate() throws {
        let data = try Fixtures.data("xlsx/rich-excel.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "Dữ liệu")
        try ws.updateCommentText(at: "C4", text: "Đã kiểm tra, OK")
        let comments = ws.comments
        XCTAssertEqual(comments[0].text, "Đã kiểm tra, OK")
        XCTAssertEqual(comments[0].author, "Trần Thị B")
        let saved = try wb.save()
        Fixtures.publishArtifact(saved, name: "gđc-comment-update.xlsx")
        let re = try Workbook(data: saved)
        let reComments = try re.worksheet(named: "Dữ liệu").comments
        XCTAssertEqual(reComments[0].text, "Đã kiểm tra, OK")
        XCTAssertEqual(reComments[0].author, "Trần Thị B")
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/comments1.xml"],
                             requireChanged: ["xl/comments1.xml"], name: "gđc-comment-update.xlsx")
    }

    func testCommentRemove() throws {
        let data = try Fixtures.data("xlsx/rich-excel.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "Dữ liệu")
        try ws.removeComment(at: "C4")
        XCTAssertEqual(ws.comments.count, 0)
        let saved = try wb.save()
        Fixtures.publishArtifact(saved, name: "gđc-comment-remove.xlsx")
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "Dữ liệu").comments.count, 0)
        let pkg = try OPCPackage(data: saved)
        XCTAssertFalse(pkg.hasPart(PartName("/xl/comments1.xml")))
        XCTAssertFalse(pkg.hasPart(PartName("/xl/drawings/vmlDrawing1.vml")))
        let sheetXML = try RoundTrip.partString(saved, "xl/worksheets/sheet1.xml")
        XCTAssertFalse(sheetXML.contains("legacyDrawing"), sheetXML)
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet1.xml", "xl/comments1.xml",
                                              "xl/drawings/vmlDrawing1.vml", "xl/worksheets/_rels/sheet1.xml.rels",
                                              "[Content_Types].xml"],
                             requireChanged: ["xl/worksheets/sheet1.xml"], name: "gđc-comment-remove.xlsx")
    }
}

extension XlsxAuthoringTests {
    // MARK: - Bảng

    func testTablesReadBang1() throws {
        let (_, ws) = try load("xlsx/table-structured-ref.xlsx", sheet: "Data")
        let tables = ws.tables
        XCTAssertEqual(tables.count, 1)
        XCTAssertEqual(tables[0].name, "Bang1")
        XCTAssertEqual(tables[0].displayName, "Bang1")
        XCTAssertEqual(tables[0].ref.description, "A1:B5")
        XCTAssertEqual(tables[0].headerRowCount, 1)
        XCTAssertEqual(tables[0].totalsRowCount, 1)
        XCTAssertEqual(tables[0].columns.map(\.name), ["Ten", "Gia"])
        XCTAssertEqual(tables[0].columns[0].totalsRowFunction, nil)
        XCTAssertEqual(tables[0].columns[1].totalsRowFunction, "sum")
        XCTAssertEqual(tables[0].styleName, "TableStyleMedium2")
        XCTAssertTrue(tables[0].showRowStripes)
        XCTAssertFalse(tables[0].showFirstColumn)
    }

    func testTablesReadBangKe() throws {
        let (_, ws) = try load("xlsx/rich-excel.xlsx", sheet: "Dữ liệu")
        let tables = ws.tables
        XCTAssertEqual(tables.count, 1)
        XCTAssertEqual(tables[0].name, "BangKe")
        XCTAssertEqual(tables[0].ref.description, "A1:E6")
        XCTAssertEqual(tables[0].headerRowCount, 1)
        XCTAssertEqual(tables[0].totalsRowCount, 0)
        XCTAssertEqual(tables[0].columns.map(\.name), ["Mã", "Tên hàng", "Số lượng", "Đơn giá", "Thành tiền"])
        XCTAssertEqual(tables[0].styleName, "TableStyleMedium2")
    }

    func testRenameTableColumn() throws {
        let data = try Fixtures.data("xlsx/table-structured-ref.xlsx")
        let wb = try Workbook(data: data)
        let dataSheet = try wb.worksheet(named: "Data")
        let kq = try wb.worksheet(named: "KQ")
        try dataSheet.renameTableColumn(table: "Bang1", column: "Gia", to: "Đơn giá")
        XCTAssertEqual(dataSheet.tables[0].columns.map(\.name), ["Ten", "Đơn giá"])
        XCTAssertEqual(try dataSheet.value("B1"), .string("Đơn giá"))
        // Mọi tham chiếu cột Gia được viết lại (khoảng trắng và dấu để nguyên, không bao nháy đơn);
        // tham chiếu cột khác, bảng khác, tên trần và cột không có thì giữ nguyên.
        XCTAssertEqual(formula(kq, "A1"), "SUM(Bang1[Đơn giá])")
        XCTAssertEqual(formula(kq, "A2"), "SUM(Bang1[[#Data],[Đơn giá]])")
        XCTAssertEqual(formula(kq, "A3"), "SUM(Bang1[[#Headers],[Đơn giá]])")
        XCTAssertEqual(formula(kq, "A4"), "Bang1[[#Headers],[Ten]]")
        XCTAssertEqual(formula(kq, "A5"), "SUM(Bang1[#Data])")
        XCTAssertEqual(formula(kq, "A8"), "ROWS(Bang1[Đơn giá])")
        XCTAssertEqual(formula(kq, "A10"), "INDEX(Bang1[Đơn giá],2)")
        XCTAssertEqual(formula(kq, "A11"), "SUM(Bang1[Ten])")
        XCTAssertEqual(formula(kq, "A12"), "SUM(Bang1[[#Totals],[Đơn giá]])")
        XCTAssertEqual(formula(kq, "A14"), "SUM(Bang1[KhongCo])")
        XCTAssertEqual(formula(kq, "A15"), "SUM(BangX[Gia])")
        XCTAssertEqual(formula(kq, "A16"), "SUM(Bang1)")
        XCTAssertEqual(formula(kq, "A17"), "SUM(Bang1[[#Headers],[#Data],[Đơn giá]])")
        XCTAssertEqual(formula(kq, "A18"), "SUM(Bang1[[Đơn giá],[Ten]])")
        XCTAssertEqual(formula(kq, "A19"), "Bang1[[#This Row],[Đơn giá]]")
        XCTAssertEqual(formula(kq, "A22"), "ROWS(Bang1[#Totals])")
        XCTAssertEqual(formula(kq, "A23"), "SUM(Bang1[[#This Row],[Đơn giá]])")
        XCTAssertEqual(formula(dataSheet, "D2"), "Bang1[[#This Row],[Đơn giá]]")
        XCTAssertEqual(formula(dataSheet, "D3"), "Bang1[@Ten]")
        XCTAssertEqual(formula(dataSheet, "D4"), "Bang1[[#This Row],[Đơn giá]]")
        let saved = try wb.save()
        Fixtures.publishArtifact(saved, name: "gđc-table-rename-column.xlsx")
        let re = try Workbook(data: saved)
        let reKQ = try re.worksheet(named: "KQ")
        XCTAssertEqual(formula(reKQ, "A1"), "SUM(Bang1[Đơn giá])")
        XCTAssertEqual(formula(reKQ, "A19"), "Bang1[[#This Row],[Đơn giá]]")
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet1.xml", "xl/worksheets/sheet2.xml",
                                              "xl/tables/table1.xml", "xl/workbook.xml",
                                              // Ghi ô tiêu đề "Đơn giá" tạo sharedStrings.xml mới
                                              // (fixture dùng inlineStr nên chưa có phần này).
                                              "xl/sharedStrings.xml", "[Content_Types].xml",
                                              "xl/_rels/workbook.xml.rels"],
                             requireChanged: ["xl/tables/table1.xml"], name: "gđc-table-rename-column.xlsx")
    }

    func testStructuredNameEscaping() {
        for (name, escaped) in [("Đơn giá", "Đơn giá"), ("a#b", "a'#b"), ("a[b]", "a'[b']"), ("it's", "it''s"), ("@c", "'@c"), ("a,b", "a,b")] {
            XCTAssertEqual(Workbook.escapeStructuredName(name), escaped)
            XCTAssertEqual(Workbook.unescapeStructuredName(escaped), name)
        }
    }

    func testRenameColumnInGroupForms() {
        func rename(_ group: String, _ old: String = "Gia", _ new: String = "Đơn giá") -> String? {
            Workbook.renameColumnInGroup(group, old: old, new: new)
        }
        XCTAssertEqual(rename("Gia"), "Đơn giá")
        XCTAssertEqual(rename("gia"), "Đơn giá", "Excel không phân biệt hoa/thường")
        XCTAssertEqual(rename("@Gia"), "[#This Row],[Đơn giá]")
        XCTAssertEqual(rename("@[Đơn giá]", "Đơn giá", "Gia"), "[#This Row],[Gia]")
        XCTAssertEqual(rename("[Ten]:[Gia]"), "[Ten]:[Đơn giá]", "khoảng cột")
        XCTAssertEqual(rename("[#Data], [Gia]"), "[#Data], [Đơn giá]")
        XCTAssertEqual(rename("[#Data],[a'[b']]", "a[b]", "Gia"), "[#Data],[Gia]")
        XCTAssertEqual(rename("Gia", "Gia", "Số #"), "Số '#")
        XCTAssertNil(rename("#Data"))
        XCTAssertNil(rename("[#Data],[Ten]"))
        XCTAssertTrue(Workbook.groupReferencesColumn("[Ten]:[Gia]", column: "Gia"))
        XCTAssertFalse(Workbook.groupReferencesColumn("[#Data],[Ten]", column: "Gia"))
        // Ngoặc vuông đã thoát không kết thúc nhóm sớm.
        XCTAssertEqual(Workbook.mapStructuredRefs(in: "SUM(Bang1[a'[b']])+1", table: "Bang1") { "X[\($0 ?? "")]" }, "SUM(X[a'[b']])+1")
    }

    /// Tên đã định nghĩa trỏ vào bảng phải được viết lại, kể cả khi bộ tính chưa hiểu công thức; thuộc tính khác giữ nguyên.
    func testRenameTableRewritesDefinedNames() throws {
        let wb = try Workbook(data: try Fixtures.data("xlsx/table-structured-ref.xlsx"))
        let names = XElement(name: "definedNames")
        for (name, formula) in [("TongGia", "SUM(Bang1[Gia])"), ("Gia?", "Bang1[Gia]"), ("Khac", "BangX[Gia]")] {
            let e = XElement(name: "definedName", attributes: [XAttribute(name: "name", value: name), XAttribute(name: "hidden", value: "true"),
                                                                XAttribute(name: "comment", value: "ghi chú")])
            e.setText(formula)
            names.append(e)
        }
        wb.document.root.insertChild(names, schemaOrder: Workbook.workbookOrder)
        let ws = try wb.worksheet(named: "Data")
        try ws.renameTableColumn(table: "Bang1", column: "Gia", to: "Đơn giá")
        try ws.renameTable("Bang1", to: "BangMoi")
        let saved = try wb.save()
        XCTAssertEqual(try Workbook(data: saved).definedNames.map(\.formula), ["SUM(BangMoi[Đơn giá])", "BangMoi[Đơn giá]", "BangX[Gia]"])
        let xml = try RoundTrip.partString(saved, "xl/workbook.xml")
        XCTAssertEqual(xml.components(separatedBy: "hidden=\"true\"").count, 4, xml)
        XCTAssertEqual(xml.components(separatedBy: "comment=\"ghi chú\"").count, 4, xml)
        try ws.deleteColumns(at: 2)
        XCTAssertEqual(wb.definedNames.map(\.formula), ["SUM(#REF!)", "#REF!", "BangX[Gia]"])
    }

    func testRenameTable() throws {
        let data = try Fixtures.data("xlsx/table-structured-ref.xlsx")
        let wb = try Workbook(data: data)
        let dataSheet = try wb.worksheet(named: "Data")
        let kq = try wb.worksheet(named: "KQ")
        try dataSheet.renameTable("Bang1", to: "BangMoi")
        XCTAssertEqual(dataSheet.tables[0].name, "BangMoi")
        XCTAssertEqual(dataSheet.tables[0].displayName, "BangMoi")
        XCTAssertEqual(formula(kq, "A1"), "SUM(BangMoi[Gia])")
        XCTAssertEqual(formula(kq, "A15"), "SUM(BangX[Gia])")
        XCTAssertEqual(formula(kq, "A19"), "BangMoi[@Gia]")
        XCTAssertEqual(formula(dataSheet, "D2"), "BangMoi[@Gia]")
        let saved = try wb.save()
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "Data").tables[0].name, "BangMoi")
        XCTAssertEqual(formula(try re.worksheet(named: "KQ"), "A1"), "SUM(BangMoi[Gia])")
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet1.xml", "xl/worksheets/sheet2.xml",
                                              "xl/tables/table1.xml", "xl/workbook.xml"],
                             requireChanged: ["xl/tables/table1.xml"], name: "gđc-table-rename.xlsx")
    }

    func testResizeTableWider() throws {
        let data = try Fixtures.data("xlsx/rich-excel.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "Dữ liệu")
        try ws.resizeTable("BangKe", to: CellRange("A1:F7")!)
        let table = ws.tables[0]
        XCTAssertEqual(table.ref.description, "A1:F7")
        XCTAssertEqual(table.columns.map(\.name), ["Mã", "Tên hàng", "Số lượng", "Đơn giá", "Thành tiền", "Column6"])
        XCTAssertEqual(try ws.value("F1"), .string("Column6"))
        let tableXML = try RoundTrip.partString(try wb.save(), "xl/tables/table1.xml")
        XCTAssertTrue(tableXML.contains("<autoFilter ref=\"A1:F7\""), tableXML)
        let saved = try wb.save()
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "Dữ liệu").tables[0].ref.description, "A1:F7")
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet1.xml", "xl/tables/table1.xml", "xl/workbook.xml",
                                              // Ghi ô tiêu đề "Column6" thêm chuỗi vào sharedStrings.xml có sẵn.
                                              "xl/sharedStrings.xml"],
                             requireChanged: ["xl/tables/table1.xml"], name: "gđc-table-resize-wider.xlsx")
    }

    func testResizeTableNarrower() throws {
        let data = try Fixtures.data("xlsx/table-structured-ref.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "Data")
        try ws.resizeTable("Bang1", to: CellRange("A1:A5")!)
        let table = ws.tables[0]
        XCTAssertEqual(table.ref.description, "A1:A5")
        XCTAssertEqual(table.columns.map(\.name), ["Ten"])
        // Công thức tổng của cột bị bỏ (ô B5) được xóa cùng cột.
        XCTAssertEqual(try ws.value("B5"), .empty)
        let tableXML = try RoundTrip.partString(try wb.save(), "xl/tables/table1.xml")
        XCTAssertTrue(tableXML.contains("<autoFilter ref=\"A1:A4\""), tableXML)
        let saved = try wb.save()
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "Data").tables[0].ref.description, "A1:A5")
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet1.xml", "xl/tables/table1.xml", "xl/workbook.xml"],
                             requireChanged: ["xl/tables/table1.xml"], name: "gđc-table-resize-narrower.xlsx")
    }

    func testTableStyle() throws {
        let data = try Fixtures.data("xlsx/rich-excel.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "Dữ liệu")
        try ws.setTableStyle("BangKe", styleName: "TableStyleMedium9", showFirstColumn: true, showRowStripes: false)
        let table = ws.tables[0]
        XCTAssertEqual(table.styleName, "TableStyleMedium9")
        XCTAssertTrue(table.showFirstColumn)
        XCTAssertFalse(table.showRowStripes)
        let saved = try wb.save()
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "Dữ liệu").tables[0].styleName, "TableStyleMedium9")
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/tables/table1.xml"],
                             requireChanged: ["xl/tables/table1.xml"], name: "gđc-table-style.xlsx")
    }

    func testTableTotalsRow() throws {
        let data = try Fixtures.data("xlsx/rich-excel.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "Dữ liệu")
        // Bật hàng tổng: ref mở rộng, ô tổng còn trống.
        try ws.setTableTotalsRowVisible("BangKe", visible: true)
        XCTAssertEqual(ws.tables[0].ref.description, "A1:E7")
        XCTAssertEqual(ws.tables[0].totalsRowCount, 1)
        // Đặt hàm sum cho cột Thành tiền: công thức SUBTOTAL + giá trị đệm tính bằng Swift.
        try ws.setTableTotalsRowFunction(table: "BangKe", column: "Thành tiền", function: "sum")
        XCTAssertEqual(ws.tables[0].columns[4].totalsRowFunction, "sum")
        XCTAssertEqual(formula(ws, "E7"), "SUBTOTAL(109,BangKe[Thành tiền])")
        XCTAssertEqual(try ws.value("E7"), .number(59840000))
        // Tắt hàng tổng: ref thu lại, hàm tổng biến mất, công thức "Tổng:" cũ về lại E7.
        try ws.setTableTotalsRowVisible("BangKe", visible: false)
        XCTAssertEqual(ws.tables[0].ref.description, "A1:E6")
        XCTAssertEqual(ws.tables[0].totalsRowCount, 0)
        XCTAssertNil(ws.tables[0].columns[4].totalsRowFunction)
        XCTAssertEqual(formula(ws, "E7"), "\"Tổng: \"&TEXT(SUM(E2:E6),\"#,##0\")")
        let saved = try wb.save()
        Fixtures.publishArtifact(saved, name: "gđc-table-totals.xlsx")
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "Dữ liệu").tables[0].ref.description, "A1:E6")
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet1.xml", "xl/tables/table1.xml", "xl/workbook.xml",
                                              // Sửa giá trị/công thức khiến save() gỡ calcChain (hành vi chuẩn
                                              // của thư viện khi fullCalcOnLoad) + cập nhật Content_Types/rels.
                                              "xl/calcChain.xml", "[Content_Types].xml",
                                              "xl/_rels/workbook.xml.rels"],
                             requireChanged: ["xl/tables/table1.xml"], name: "gđc-table-totals.xlsx")
    }

    func testTableTotalsRowFunctionRequiresTotalsRow() throws {
        let (_, ws) = try load("xlsx/rich-excel.xlsx", sheet: "Dữ liệu")
        XCTAssertThrowsError(try ws.setTableTotalsRowFunction(table: "BangKe", column: "Thành tiền", function: "sum"))
    }

    func testInsertColumnThroughTable() throws {
        let data = try Fixtures.data("xlsx/table-structured-ref.xlsx")
        let wb = try Workbook(data: data)
        let dataSheet = try wb.worksheet(named: "Data")
        let kq = try wb.worksheet(named: "KQ")
        try dataSheet.insertColumns(at: 2)
        let table = dataSheet.tables[0]
        XCTAssertEqual(table.ref.description, "A1:C5")
        XCTAssertEqual(table.columns.map(\.name), ["Ten", "Column3", "Gia"])
        XCTAssertEqual(try dataSheet.value("B1"), .string("Column3"))
        // Công thức tham chiếu cấu trúc dời ô nhưng giữ nguyên nội dung.
        XCTAssertEqual(formula(dataSheet, "E2"), "Bang1[@Gia]")
        XCTAssertEqual(formula(dataSheet, "E3"), "Bang1[@Ten]")
        XCTAssertEqual(formula(kq, "A19"), "Bang1[@Gia]")
        let tableXML = try RoundTrip.partString(try wb.save(), "xl/tables/table1.xml")
        XCTAssertTrue(tableXML.contains("<autoFilter ref=\"A1:C4\""), tableXML)
        let saved = try wb.save()
        Fixtures.publishArtifact(saved, name: "gđc-table-insert-column.xlsx")
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "Data").tables[0].ref.description, "A1:C5")
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet1.xml", "xl/worksheets/sheet2.xml",
                                              "xl/tables/table1.xml", "xl/workbook.xml",
                                              // Ghi ô tiêu đề "Column3" tạo sharedStrings.xml mới
                                              // (fixture dùng inlineStr nên chưa có phần này).
                                              "xl/sharedStrings.xml", "[Content_Types].xml",
                                              "xl/_rels/workbook.xml.rels"],
                             requireChanged: ["xl/tables/table1.xml"], name: "gđc-table-insert-column.xlsx")
    }

    func testDeleteColumnThroughTable() throws {
        let data = try Fixtures.data("xlsx/table-structured-ref.xlsx")
        let wb = try Workbook(data: data)
        let dataSheet = try wb.worksheet(named: "Data")
        let kq = try wb.worksheet(named: "KQ")
        try dataSheet.deleteColumns(at: 2)
        let table = dataSheet.tables[0]
        XCTAssertEqual(table.ref.description, "A1:A5")
        XCTAssertEqual(table.columns.map(\.name), ["Ten"])
        XCTAssertEqual(table.totalsRowCount, 1)
        // Tham chiếu tới cột bị xóa thành #REF!; tham chiếu cột còn lại giữ nguyên.
        XCTAssertEqual(formula(dataSheet, "C2"), "#REF!")
        XCTAssertEqual(formula(dataSheet, "C3"), "Bang1[@Ten]")
        XCTAssertEqual(formula(kq, "A1"), "SUM(#REF!)")
        XCTAssertEqual(formula(kq, "A11"), "SUM(Bang1[Ten])")
        XCTAssertEqual(formula(kq, "A19"), "#REF!")
        let saved = try wb.save()
        Fixtures.publishArtifact(saved, name: "gđc-table-delete-column.xlsx")
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "Data").tables[0].ref.description, "A1:A5")
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet1.xml", "xl/worksheets/sheet2.xml",
                                              "xl/tables/table1.xml", "xl/workbook.xml"],
                             requireChanged: ["xl/tables/table1.xml"], name: "gđc-table-delete-column.xlsx")
    }

    func testDeleteAllTableColumns() throws {
        let data = try Fixtures.data("xlsx/table-structured-ref.xlsx")
        let wb = try Workbook(data: data)
        let dataSheet = try wb.worksheet(named: "Data")
        let kq = try wb.worksheet(named: "KQ")
        try dataSheet.deleteColumns(at: 1, count: 2)
        XCTAssertEqual(dataSheet.tables.count, 0)
        XCTAssertEqual(formula(dataSheet, "B2"), "#REF!")
        XCTAssertEqual(formula(kq, "A1"), "SUM(#REF!)")
        let saved = try wb.save()
        let pkg = try OPCPackage(data: saved)
        XCTAssertFalse(pkg.hasPart(PartName("/xl/tables/table1.xml")))
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "Data").tables.count, 0)
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet1.xml", "xl/worksheets/sheet2.xml",
                                              "xl/tables/table1.xml", "xl/workbook.xml",
                                              "xl/worksheets/_rels/sheet1.xml.rels", "[Content_Types].xml"],
                             requireChanged: ["xl/worksheets/sheet1.xml"], name: "gđc-table-delete-all.xlsx")
    }

    func testDeleteTotalsRow() throws {
        let data = try Fixtures.data("xlsx/table-structured-ref.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "Data")
        try ws.deleteRows(at: 5)
        let table = ws.tables[0]
        XCTAssertEqual(table.ref.description, "A1:B4")
        XCTAssertEqual(table.totalsRowCount, 0)
        XCTAssertNil(table.columns[1].totalsRowFunction)
        XCTAssertEqual(try ws.value("B5"), .empty)
        let saved = try wb.save()
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "Data").tables[0].totalsRowCount, 0)
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet1.xml", "xl/tables/table1.xml", "xl/workbook.xml"],
                             requireChanged: ["xl/tables/table1.xml"], name: "gđc-table-delete-totals-row.xlsx")
    }

    // MARK: - Pivot table

    func testPivotRead() throws {
        let (_, ws) = try load("real/sample-sheet-pivot.xlsx", sheet: "BangTongHop")
        let pivots = ws.pivotTables
        XCTAssertEqual(pivots.count, 1)
        XCTAssertEqual(pivots[0].name, "DoanhThuTheoKhuVuc")
        XCTAssertEqual(pivots[0].cacheId, 1)
        XCTAssertEqual(pivots[0].location.description, "A1:E6")
        XCTAssertEqual(pivots[0].sourceSheet, "DoanhThuNguon")
        XCTAssertEqual(pivots[0].sourceRef?.description, "A1:C10")
        XCTAssertEqual(pivots[0].styleName, "PivotStyleLight16")
    }

    func testPivotRename() throws {
        let data = try Fixtures.data("real/sample-sheet-pivot.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "BangTongHop")
        try ws.renamePivotTable("DoanhThuTheoKhuVuc", to: "TongHopMoi")
        XCTAssertEqual(ws.pivotTables[0].name, "TongHopMoi")
        let saved = try wb.save()
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "BangTongHop").pivotTables[0].name, "TongHopMoi")
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/pivotTables/pivotTable1.xml"],
                             requireChanged: ["xl/pivotTables/pivotTable1.xml"], name: "gđc-pivot-rename.xlsx")
    }

    func testPivotUpdateSource() throws {
        let data = try Fixtures.data("real/sample-sheet-pivot.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "BangTongHop")
        try ws.updatePivotDataSource("DoanhThuTheoKhuVuc", sheet: "DoanhThuNguon", ref: CellRange("A1:C12")!)
        XCTAssertEqual(ws.pivotTables[0].sourceRef?.description, "A1:C12")
        let saved = try wb.save()
        let pivotXML = try RoundTrip.partString(saved, "xl/pivotTables/pivotTable1.xml")
        // refreshOnLoad KHÔNG thuộc pivotTableDefinition — nó nằm ở cache definition.
        XCTAssertFalse(pivotXML.contains("refreshOnLoad"), pivotXML)
        let cacheXML = try RoundTrip.partString(saved, "xl/pivotCache/pivotCacheDefinition1.xml")
        XCTAssertTrue(cacheXML.contains("ref=\"A1:C12\""), cacheXML)
        XCTAssertTrue(cacheXML.contains("refreshOnLoad=\"1\""), cacheXML)
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "BangTongHop").pivotTables[0].sourceRef?.description, "A1:C12")
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/pivotTables/pivotTable1.xml", "xl/pivotCache/pivotCacheDefinition1.xml"],
                             requireChanged: ["xl/pivotCache/pivotCacheDefinition1.xml"], name: "gđc-pivot-source.xlsx")
    }

    func testPivotShiftWithSourceRows() throws {
        // Chèn hàng trên sheet nguồn (khác sheet chứa pivot): nguồn cache + bảng nguồn
        // cùng giãn; vị trí pivot không đổi.
        let data = try Fixtures.data("real/sample-sheet-pivot.xlsx")
        let wb = try Workbook(data: data)
        let src = try wb.worksheet(named: "DoanhThuNguon")
        let pivotSheet = try wb.worksheet(named: "BangTongHop")
        try src.insertRows(at: 2)
        XCTAssertEqual(pivotSheet.pivotTables[0].sourceRef?.description, "A1:C11")
        XCTAssertEqual(pivotSheet.pivotTables[0].location.description, "A1:E6")
        XCTAssertEqual(src.tables[0].ref.description, "A1:C11")
        let saved = try wb.save()
        Fixtures.publishArtifact(saved, name: "gđc-pivot-shift.xlsx")
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "BangTongHop").pivotTables[0].sourceRef?.description, "A1:C11")
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet1.xml", "xl/tables/table1.xml",
                                              "xl/pivotTables/pivotTable1.xml", "xl/pivotCache/pivotCacheDefinition1.xml",
                                              "xl/workbook.xml"],
                             requireChanged: ["xl/pivotCache/pivotCacheDefinition1.xml"], name: "gđc-pivot-shift.xlsx")
    }

    func testPivotShiftLocation() throws {
        let data = try Fixtures.data("real/sample-sheet-pivot.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "BangTongHop")
        try ws.insertRows(at: 1)
        XCTAssertEqual(ws.pivotTables[0].location.description, "A2:E7")
        let saved = try wb.save()
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "BangTongHop").pivotTables[0].location.description, "A2:E7")
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet2.xml", "xl/pivotTables/pivotTable1.xml",
                                              "xl/workbook.xml"],
                             requireChanged: ["xl/pivotTables/pivotTable1.xml"], name: "gđc-pivot-location.xlsx")
    }

    // MARK: - Biểu đồ

    func testChartRead() throws {
        let (_, ws) = try load("real/sample-sheet-charts.xlsx", sheet: "DoanhThu")
        let charts = ws.charts
        XCTAssertEqual(charts.count, 1)
        XCTAssertEqual(charts[0].title, "Doanh thu theo tháng")
        XCTAssertEqual(charts[0].seriesCount, 1)
    }

    func testChartSetTitle() throws {
        let data = try Fixtures.data("real/sample-sheet-charts.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "DoanhThu")
        try ws.setChartTitle(chart: 0, title: "Doanh thu 2025")
        XCTAssertEqual(ws.charts[0].title, "Doanh thu 2025")
        let saved = try wb.save()
        Fixtures.publishArtifact(saved, name: "gđc-chart-title.xlsx")
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "DoanhThu").charts[0].title, "Doanh thu 2025")
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/charts/chart1.xml"],
                             requireChanged: ["xl/charts/chart1.xml"], name: "gđc-chart-title.xlsx")
    }

    func testChartUpdateSeries() throws {
        let data = try Fixtures.data("real/sample-sheet-charts.xlsx")
        let wb = try Workbook(data: data)
        let ws = try wb.worksheet(named: "DoanhThu")
        try ws.updateChartSeries(chart: 0, series: 0, titleFormula: "DoanhThu!$C$1",
                                 categoriesFormula: "DoanhThu!$A$2:$A$6", valuesFormula: "DoanhThu!$B$2:$B$6")
        let saved = try wb.save()
        let chartXML = try RoundTrip.partString(saved, "xl/charts/chart1.xml")
        XCTAssertTrue(chartXML.contains("<c:f>DoanhThu!$C$1</c:f>"), chartXML)
        XCTAssertTrue(chartXML.contains("<c:f>DoanhThu!$A$2:$A$6</c:f>"), chartXML)
        XCTAssertTrue(chartXML.contains("<c:f>DoanhThu!$B$2:$B$6</c:f>"), chartXML)
        XCTAssertFalse(chartXML.contains("<c:strCache>"), "cache chuỗi cũ phải bị xóa")
        XCTAssertFalse(chartXML.contains("<c:numCache>"), "cache số cũ phải bị xóa")
        let re = try Workbook(data: saved)
        XCTAssertEqual(try re.worksheet(named: "DoanhThu").charts[0].seriesCount, 1)
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/charts/chart1.xml"],
                             requireChanged: ["xl/charts/chart1.xml"], name: "gđc-chart-series.xlsx")
    }

    // MARK: - Strict namespace

    func testStrictAddWorksheet() throws {
        let data = try Fixtures.data("xlsx/strict.xlsx")
        let wb = try Workbook(data: data)
        let sheet = try wb.addWorksheet(named: "Moi")
        try sheet.setValue(7, at: "A1")
        try sheet.addConditionalFormatting(range: CellRange("A1:A1")!,
                                           rule: CFRule(type: "cellIs", operator: "greaterThan",
                                                        formula: ["5"], priority: 1))
        let saved = try wb.save()
        let sheetXML = try RoundTrip.partString(saved, "xl/worksheets/sheet2.xml")
        // Sheet mới dùng đúng namespace Strict của workbook gốc.
        XCTAssertTrue(sheetXML.contains("xmlns=\"http://purl.oclc.org/ooxml/spreadsheetml/main\""), sheetXML)
        // Phần tử mới không mang tiền tố (không có <x:...).
        XCTAssertTrue(sheetXML.contains("<c r=\"A1\""), sheetXML)
        XCTAssertFalse(sheetXML.contains("<x:"), sheetXML)
        XCTAssertTrue(sheetXML.contains("<cfRule"), sheetXML)
        let re = try Workbook(data: saved)
        XCTAssertEqual(re.sheetNames, ["Sheet1", "Moi"])
        XCTAssertEqual(try re.worksheet(named: "Moi").value("A1"), .number(7))
        XCTAssertEqual(try re.worksheet(named: "Moi").conditionalFormattings.count, 1)
        try RoundTrip.verify(original: data, saved: saved,
                             allowedChanges: ["xl/worksheets/sheet2.xml", "xl/workbook.xml",
                                              "xl/worksheets/_rels/sheet2.xml.rels", "xl/_rels/workbook.xml.rels",
                                              "[Content_Types].xml", "docProps/app.xml"],
                             requireChanged: ["xl/worksheets/sheet2.xml"], name: "gđc-strict-add-sheet.xlsx")
    }
}
