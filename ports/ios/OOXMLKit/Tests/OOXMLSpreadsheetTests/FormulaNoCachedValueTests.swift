import XCTest
@testable import OOXMLSpreadsheet
import OOXMLPackage

/// M7 lát 174 — ô công thức thiếu giá trị đệm `<v>` (kịch bản #11, Windows 18/11):
/// tệp do công cụ khác sinh (openpyxl/POI/PHPExcel) ghi `<f>` mà không ghi `<v>`.
/// Bộ đọc giữ công thức nhưng giá trị rỗng; `FormulaEngine.recalculate()` phải tính
/// đúng 9 hàm khách thật dùng trên 28 tệp LAN (VLOOKUP/TRIM/TEXT/SUMIF/SUM/NA/TODAY/
/// LEFT/RIGHT — 138 506 ô, độ phủ hàm 100% theo `docs/ooxml/KHA-THI-THAY-LIBREOFFICE-1811.md`).
/// Đây là phía engine của phép thử độ chính xác mà Windows sẽ chạy khi lệnh
/// `workbook.recalculate` có mặt trên giao thức (phần giao thức thuộc iOS-coord).
final class FormulaNoCachedValueTests: XCTestCase {
    /// Dựng XLSX tối thiểu từ XML của sheet (mẫu `SheetRowReaderTests.workbook(sheetXML:)`).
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

    /// Sổ thử 9 hàm y hệt bảng đối chiếu của Windows trên #11 (K1/K3/K8) + 6 hàm còn lại.
    /// Mọi ô công thức chỉ có `<f>`, không có `<v>` — đúng dạng openpyxl ghi.
    private func noCachedValueWorkbook() throws -> Workbook {
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        let xml = "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\"><sheetData>"
            + "<row r=\"1\"><c r=\"A1\"><v>1</v></c><c r=\"B1\"><v>1000</v></c>"
            + "<c r=\"D1\"><v>10</v></c><c r=\"E1\"><v>2</v></c><c r=\"H1\"><v>1234567.89</v></c>"
            + "<c r=\"K1\"><f>VLOOKUP(E1,A1:B3,2,FALSE)</f></c></row>"
            + "<row r=\"2\"><c r=\"A2\"><v>2</v></c><c r=\"B2\"><v>2500</v></c><c r=\"D2\"><v>20</v></c>"
            + "<c r=\"K2\"><f>TRIM(\"  hello   world  \")</f></c></row>"
            + "<row r=\"3\"><c r=\"A3\"><v>3</v></c><c r=\"B3\"><v>3000</v></c><c r=\"D3\"><v>30</v></c>"
            + "<c r=\"K3\"><f>SUM(D1:D3)</f></c></row>"
            + "<row r=\"4\"><c r=\"K4\"><f>SUMIF(A1:A3,\">1\",B1:B3)</f></c></row>"
            + "<row r=\"5\"><c r=\"K5\"><f>NA()</f></c></row>"
            + "<row r=\"6\"><c r=\"K6\"><f>TODAY()</f></c></row>"
            + "<row r=\"7\"><c r=\"K7\"><f>LEFT(\"Hello\",2)</f></c></row>"
            + "<row r=\"8\"><c r=\"K8\"><f>TEXT(H1,\"#,##0.00\")</f></c></row>"
            + "<row r=\"9\"><c r=\"K9\"><f>RIGHT(\"Hello\",3)</f></c></row>"
            + "</sheetData></worksheet>"
        return try workbook(sheetXML: xml)
    }

    /// Bộ đọc (cả DOM lẫn bộ đọc theo hàng như `sheet.readRows`) giữ công thức
    /// nhưng giá trị rỗng — đúng quan sát của Windows: ô mang `"formula"` mà `"t": "empty"`.
    func testLoaderKeepsFormulaWithoutCachedValue() throws {
        let wb = try noCachedValueWorkbook()
        let ws = try wb.worksheet(at: 0)
        let k1 = try XCTUnwrap(ws.cells.first { $0.reference.a1 == "K1" })
        XCTAssertEqual(k1.formula, "VLOOKUP(E1,A1:B3,2,FALSE)")
        XCTAssertEqual(k1.value, .empty)
        let reader = try wb.rowReader(forSheetAt: 0)
        let k1r = try XCTUnwrap(try reader.cell("K1"))
        XCTAssertEqual(k1r.formula, "VLOOKUP(E1,A1:B3,2,FALSE)")
        XCTAssertEqual(k1r.value, .empty, "đường đọc theo hàng cũng trả rỗng khi thiếu <v>")
    }

    /// Trước khi tính lại, engine chưa có giá trị nào cho 9 ô — khoảng trống đường đọc
    /// mà lệnh giao thức `workbook.recalculate` (iOS-coord) sẽ lấp.
    func testValuesEmptyBeforeRecalculate() throws {
        let wb = try noCachedValueWorkbook()
        let e = try FormulaEngine(workbook: wb)
        for ref in ["K1", "K2", "K3", "K4", "K5", "K6", "K7", "K8", "K9"] {
            XCTAssertEqual(e.value(sheet: "S", at: ref), .empty, "\(ref) chưa tính phải rỗng")
        }
    }

    /// Sau `recalculate()`, cả 9 hàm đều ra đúng đáp án Excel (bảng của Windows trên #11).
    func testRecalculateComputesNineRealCustomerFunctions() throws {
        let wb = try noCachedValueWorkbook()
        let e = try FormulaEngine(workbook: wb)
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "S", at: "K1"), .number(2500), "VLOOKUP khớp chính xác")
        XCTAssertEqual(e.value(sheet: "S", at: "K2"), .string("hello world"), "TRIM gộp khoảng trắng")
        XCTAssertEqual(e.value(sheet: "S", at: "K3"), .number(60), "SUM")
        XCTAssertEqual(e.value(sheet: "S", at: "K4"), .number(5500), "SUMIF >1 trên B1:B3")
        XCTAssertEqual(e.value(sheet: "S", at: "K5"), .error("#N/A"), "NA()")
        XCTAssertEqual(e.value(sheet: "S", at: "K7"), .string("He"), "LEFT")
        XCTAssertEqual(e.value(sheet: "S", at: "K8"), .string("1,234,567.89"), "TEXT với #,##0.00")
        XCTAssertEqual(e.value(sheet: "S", at: "K9"), .string("llo"), "RIGHT")
        // TODAY: số sê-ri của hôm nay (Excel epoch 1899-12-30 = Unix epoch + 25569 ngày);
        // dung sai ±1 ngày cho lệch múi giờ giữa máy chạy test và đồng hồ engine.
        let todaySerial = (Date().timeIntervalSince1970 / 86400 + 25569).rounded(.down)
        guard case .number(let n) = e.value(sheet: "S", at: "K6") else {
            return XCTFail("TODAY() phải trả số, thực tế \(e.value(sheet: "S", at: "K6"))")
        }
        XCTAssertEqual(n, todaySerial, accuracy: 1, "TODAY() = số sê-ri hôm nay")
    }

    /// Tính lại vẫn đúng khi một ô công thức phụ thuộc ô công thức khác cũng thiếu `<v>`
    /// (chuỗi phụ thuộc hoàn toàn không có giá trị đệm — trường hợp tệ nhất của lan23).
    func testChainedFormulasWithoutCachedValues() throws {
        let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        let xml = "<?xml version=\"1.0\"?><worksheet xmlns=\"\(ns)\"><sheetData>"
            + "<row r=\"1\"><c r=\"A1\"><v>10</v></c><c r=\"A2\"><v>20</v></c>"
            + "<c r=\"B1\"><f>SUM(A1:A2)</f></c></row>"
            + "<row r=\"2\"><c r=\"B2\"><f>B1*2</f></c></row>"
            + "<row r=\"3\"><c r=\"B3\"><f>TEXT(B2,\"#,##0.00\")</f></c></row>"
            + "</sheetData></worksheet>"
        let wb = try workbook(sheetXML: xml)
        let e = try FormulaEngine(workbook: wb)
        XCTAssertEqual(e.value(sheet: "S", at: "B3"), .empty)
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "S", at: "B1"), .number(30))
        XCTAssertEqual(e.value(sheet: "S", at: "B2"), .number(60))
        XCTAssertEqual(e.value(sheet: "S", at: "B3"), .string("60.00"))
    }
}
