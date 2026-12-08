import XCTest
@testable import OOXMLSpreadsheet
import OOXMLPackage

/// M7 lát 230 — 4 lỗi Windows đo được khi chạy `recalculate` (PR #65) trên 28 tệp
/// khách thật, engine dựng từ vn-main `65c2712b` (#11 comment 7040425462, 20/11):
/// 1. Engine SẬP khi tiêu chí SUMIF là ô lỗi (NA()): `FormulaTextSupport`
///    `wildcard!.matches` khi tiêu chí lỗi (đã khóa ở lát 175 bằng `??`, nay
///    thêm test hồi quy đúng ca tái hiện của Windows).
/// 2. VLOOKUP qua vùng rộng hơn vùng có dữ liệu → #VALUE! (Excel 30):
///    `grid()` vật chất hóa toàn bộ cột ($A:$E = 5,2 triệu ô > `maxGridCells`
///    4 triệu) thay vì cắt theo vùng có dữ liệu như Excel.
/// 3. Tham chiếu ô trống trả rỗng thay vì 0: `=Z9` (Z9 trống) → `{"t":"empty"}`,
///    Excel hiện 0.
/// 4. Tham chiếu sổ ngoài không nhất quán: `'[1]Tên trang'!A591` → #REF! (ghi đè
///    giá trị đệm), trong khi `[1]ds!N8:O10` → #NAME? (giữ đệm + recalcError).
///    Mọi tham chiếu sổ ngoài phải đi đường #NAME? (không hỗ trợ → giữ đệm).
final class FormulaWindowsRecalcFixesTests: XCTestCase {
    /// Dựng XLSX tối thiểu nhiều sheet từ XML từng sheet (mẫu
    /// `FormulaNoCachedValueTests.workbook(sheetXML:)`).
    private func workbook(sheets: [(name: String, xml: String)]) throws -> Workbook {
        let rels = "http://schemas.openxmlformats.org/package/2006/relationships"
        let od = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        let package = OPCPackage()
        var sheetsXML = "", relsXML = ""
        for (i, s) in sheets.enumerated() {
            sheetsXML += "<sheet name=\"\(s.name)\" sheetId=\"\(i + 1)\" r:id=\"rId\(i + 1)\"/>"
            relsXML += "<Relationship Id=\"rId\(i + 1)\" Type=\"\(od)/worksheet\" Target=\"worksheets/sheet\(i + 1).xml\"/>"
            package.setData(Data(s.xml.utf8), for: PartName("/xl/worksheets/sheet\(i + 1).xml"),
                            contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml")
        }
        package.setData(Data("<?xml version=\"1.0\"?><workbook xmlns=\"\(ns)\" xmlns:r=\"\(od)\"><sheets>\(sheetsXML)</sheets></workbook>".utf8),
                        for: PartName("/xl/workbook.xml"),
                        contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml")
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\"><Relationship Id=\"rId1\" Type=\"\(od)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>".utf8),
                        for: PartName("/_rels/.rels"))
        package.setData(Data("<?xml version=\"1.0\"?><Relationships xmlns=\"\(rels)\">\(relsXML)</Relationships>".utf8),
                        for: PartName("/xl/_rels/workbook.xml.rels"))
        return try Workbook(data: try package.save())
    }

    private func str(_ cell: String, _ text: String) -> String {
        "<c r=\"\(cell)\" t=\"inlineStr\"><is><t>\(text)</t></is></c>"
    }

    private func num(_ cell: String, _ value: Double) -> String {
        "<c r=\"\(cell)\"><v>\(value)</v></c>"
    }

    private func f(_ cell: String, _ formula: String) -> String {
        "<c r=\"\(cell)\"><f>\(formula)</f></c>"
    }

    private func sheet(_ rows: [String]) -> String {
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        return "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\"><sheetData>" + rows.joined() + "</sheetData></worksheet>"
    }

    // MARK: Lỗi 1 — tiêu chí *IF(S) là ô lỗi (NA()) thì sập

    func testErrorCriteriaDoesNotCrashSumifFamily() throws {
        let xml = sheet([
            "<row r=\"1\">" + str("A1", "x") + num("B1", 1) + f("C1", "NA()") + f("D1", "SUMIF(A1:A2,C1,B1:B2)") + f("D2", "SUMIF(A1:A2,NA(),B1:B2)") + f("D3", "COUNTIF(A1:A2,C1)") + f("D4", "COUNTIFS(A1:A2,C1,B1:B2,\">0\")") + f("D5", "SUMIFS(B1:B2,A1:A2,C1)") + f("D6", "AVERAGEIF(A1:A2,C1,B1:B2)") + f("D7", "MAXIFS(B1:B2,A1:A2,C1)") + "</row>",
            "<row r=\"2\">" + str("A2", "y") + num("B2", 2) + "</row>",
        ])
        let wb = try workbook(sheets: [("S", xml)])
        let e = try FormulaEngine(workbook: wb)
        e.recalculate()
        // Tiêu chí lỗi không khớp ô văn bản nào (Excel) → tổng/bộ đếm 0, không sập.
        XCTAssertEqual(e.value(sheet: "S", at: "D1"), .number(0), "SUMIF tiêu chí là ô NA()")
        XCTAssertEqual(e.value(sheet: "S", at: "D2"), .number(0), "SUMIF tiêu chí NA() trực tiếp")
        XCTAssertEqual(e.value(sheet: "S", at: "D3"), .number(0), "COUNTIF tiêu chí là ô NA()")
        XCTAssertEqual(e.value(sheet: "S", at: "D4"), .number(0), "COUNTIFS tiêu chí là ô NA()")
        XCTAssertEqual(e.value(sheet: "S", at: "D5"), .number(0), "SUMIFS tiêu chí là ô NA()")
        XCTAssertEqual(e.value(sheet: "S", at: "D6"), .error("#DIV/0!"), "AVERAGEIF không khớp ô nào")
        XCTAssertEqual(e.value(sheet: "S", at: "D7"), .number(0), "MAXIFS không khớp ô nào")
        XCTAssertTrue(e.circularCells.isEmpty)
    }

    // MARK: Lỗi 2 — VLOOKUP qua vùng rộng hơn vùng có dữ liệu

    /// Sheet T chỉ có dữ liệu A1:B5 (A=1...5, B=10...50) + hàng 7/8 cho HLOOKUP.
    private func lookupWorkbook() throws -> Workbook {
        let t = sheet([
            "<row r=\"1\">" + num("A1", 1) + num("B1", 10) + "</row>",
            "<row r=\"2\">" + num("A2", 2) + num("B2", 20) + "</row>",
            "<row r=\"3\">" + num("A3", 3) + num("B3", 30) + "</row>",
            "<row r=\"4\">" + num("A4", 4) + num("B4", 40) + "</row>",
            "<row r=\"5\">" + num("A5", 5) + num("B5", 50) + "</row>",
            "<row r=\"7\">" + num("A7", 1) + num("B7", 2) + num("C7", 3) + num("D7", 4) + num("E7", 5) + "</row>",
            "<row r=\"8\">" + num("A8", 10) + num("B8", 20) + num("C8", 30) + num("D8", 40) + num("E8", 50) + "</row>",
        ])
        let s = sheet([
            "<row r=\"1\">" + f("K1", "VLOOKUP(3,T!$A:$B,2,FALSE)") + f("K2", "VLOOKUP(3,T!$A:$E,2,FALSE)") + f("K3", "VLOOKUP(3,T!$A:$Z,2,FALSE)") + f("K4", "VLOOKUP(3,T!$A:$E,2,TRUE)") + f("K5", "MATCH(3,T!$A:$A,0)") + f("K6", "MATCH(3,T!$A:$E,0)") + f("K7", "VLOOKUP(\"\",T!$A:$A,1,FALSE)") + f("K8", "HLOOKUP(3,T!$7:$1000,2,FALSE)") + f("K9", "LOOKUP(3,T!$A:$A)") + f("K10", "LOOKUP(3,T!$A:$E)") + f("K11", "MATCH(\"\",T!$A:$A,0)") + "</row>",
        ])
        return try workbook(sheets: [("T", t), ("S", s)])
    }

    func testLookupOverRangeWiderThanData() throws {
        let wb = try lookupWorkbook()
        let e = try FormulaEngine(workbook: wb)
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "S", at: "K1"), .number(30), "VLOOKUP $A:$B (đối chứng, vốn đúng)")
        XCTAssertEqual(e.value(sheet: "S", at: "K2"), .number(30), "VLOOKUP $A:$E rộng hơn dữ liệu")
        XCTAssertEqual(e.value(sheet: "S", at: "K3"), .number(30), "VLOOKUP $A:$Z (26 triệu ô, vượt cap cũ)")
        XCTAssertEqual(e.value(sheet: "S", at: "K4"), .number(30), "VLOOKUP $A:$E khớp gần đúng")
        XCTAssertEqual(e.value(sheet: "S", at: "K5"), .number(3), "MATCH cả cột $A:$A")
        XCTAssertEqual(e.value(sheet: "S", at: "K6"), .error("#N/A"), "MATCH vùng 2D $A:$E không phải vector")
        XCTAssertEqual(e.value(sheet: "S", at: "K7"), .number(0), "VLOOKUP \"\" khớp ô trống đầu tiên sau dữ liệu (A6)")
        XCTAssertEqual(e.value(sheet: "S", at: "K8"), .number(30), "HLOOKUP hàng 7:1000 rộng hơn dữ liệu")
        XCTAssertEqual(e.value(sheet: "S", at: "K9"), .number(3), "LOOKUP cổ điển cả cột $A:$A")
        XCTAssertEqual(e.value(sheet: "S", at: "K10"), .number(0), "LOOKUP mảng 2D $A:$E → cột cuối E3 trống = 0")
        XCTAssertEqual(e.value(sheet: "S", at: "K11"), .number(6), "MATCH \"\" cả cột → ô trống đầu tiên A6")
        XCTAssertTrue(e.circularCells.isEmpty)
    }

    // MARK: Lỗi 3 — tham chiếu ô trống trả rỗng thay vì 0

    func testBareReferenceToEmptyCellIsZero() throws {
        let xml = sheet([
            "<row r=\"1\">" + f("A1", "Z9") + f("B1", "IF(TRUE,Z9,1)") + f("C1", "Z9+0") + f("D1", "Z9&amp;\"x\"") + f("E1", "ISBLANK(Z9)") + f("F1", "ISNUMBER(Z9)") + f("H1", "\"\"") + f("I1", "H1") + f("J1", "Z9*5") + f("K1", "SUM(Z9)") + f("L1", "IF(FALSE,1,Z9)") + "</row>",
        ])
        let wb = try workbook(sheets: [("S", xml)])
        let e = try FormulaEngine(workbook: wb)
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "S", at: "A1"), .number(0), "=Z9 (Z9 trống) hiện 0 như Excel")
        XCTAssertEqual(e.value(sheet: "S", at: "B1"), .number(0), "IF(TRUE,Z9,1) = 0")
        XCTAssertEqual(e.value(sheet: "S", at: "C1"), .number(0), "=Z9+0 (đối chứng, vốn đúng)")
        XCTAssertEqual(e.value(sheet: "S", at: "D1"), .string("x"), "=Z9&\"x\" không thành \"0x\"")
        XCTAssertEqual(e.value(sheet: "S", at: "E1"), .bool(true), "ISBLANK(Z9) vẫn TRUE")
        XCTAssertEqual(e.value(sheet: "S", at: "F1"), .bool(false), "ISNUMBER(Z9) vẫn FALSE")
        XCTAssertEqual(e.value(sheet: "S", at: "I1"), .number(0), "=H1 với H1=\"\" cũng hiện 0")
        XCTAssertEqual(e.value(sheet: "S", at: "J1"), .number(0), "=Z9*5")
        XCTAssertEqual(e.value(sheet: "S", at: "K1"), .number(0), "SUM(Z9)")
        XCTAssertEqual(e.value(sheet: "S", at: "L1"), .number(0), "IF(FALSE,1,Z9) = 0")
        XCTAssertTrue(e.circularCells.isEmpty)
    }

    // MARK: Lỗi 4 — tham chiếu sổ ngoài phải #NAME? (giữ giá trị đệm), không #REF!

    func testExternalWorkbookReferencesAreNameError() throws {
        let xml = sheet([
            "<row r=\"1\">" + num("B1", 7)
                + f("A1", "'[1]Tên trang'!A591")
                + f("A2", "[1]ds!N8:O10")
                + f("A3", "SUM([1]ds!N8:O10)")
                + f("A4", "'[1]Book'!A1+B1")
                + f("A5", "MissingSheet!A1")
                + f("A6", "'Tên trang'!A1")
                + f("A7", "SUM('[1]Tên trang'!A591:A600)")
                + f("A9", "'[1]Book'!Tong")
                + "</row>",
        ])
        let wb = try workbook(sheets: [("S", xml)])
        let e = try FormulaEngine(workbook: wb)
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "S", at: "A1"), .error("#NAME?"), "sổ ngoài có nháy → #NAME? để cầu nối giữ đệm")
        XCTAssertEqual(e.value(sheet: "S", at: "A2"), .error("#NAME?"), "sổ ngoài không nháy → #NAME?")
        XCTAssertEqual(e.value(sheet: "S", at: "A3"), .error("#NAME?"), "SUM qua sổ ngoài → #NAME?")
        XCTAssertEqual(e.value(sheet: "S", at: "A4"), .error("#NAME?"), "nhị phân với sổ ngoài → #NAME?")
        XCTAssertEqual(e.value(sheet: "S", at: "A5"), .error("#REF!"), "sheet nội bộ không tồn tại vẫn #REF!")
        XCTAssertEqual(e.value(sheet: "S", at: "A6"), .error("#REF!"), "sheet nội bộ có nháy không tồn tại vẫn #REF!")
        XCTAssertEqual(e.value(sheet: "S", at: "A7"), .error("#NAME?"), "vùng sổ ngoài có nháy → #NAME?")
        XCTAssertEqual(e.value(sheet: "S", at: "A9"), .error("#NAME?"), "tên định nghĩa trên sổ ngoài → #NAME?")
        XCTAssertTrue(e.circularCells.isEmpty)
    }
}
