import XCTest
@testable import OOXMLSpreadsheet
import OOXMLPackage
import OOXMLTestSupport

/// GĐ A soạn thảo — tạo workbook trống từ `Workbook.new()`.
final class BlankCreateTests: XCTestCase {
    func testNewWorkbookRoundTrip() throws {
        // Ghi fixture thuần (chưa sửa gì) ra OOXMLKIT_ARTIFACTS để commit + kiểm chéo ngoài.
        let blank = try Workbook.new().save()
        Fixtures.publishArtifact(blank, name: "blank.xlsx")

        let wb = try Workbook(data: blank)
        XCTAssertEqual(wb.sheetNames, ["Sheet1"])
        XCTAssertEqual(wb.sheets.count, 1)
        let sheet = try wb.worksheet(named: "Sheet1")
        try sheet.setValue("Xin chào", at: "A1")
        try sheet.setValue(42, at: "B2")
        let saved = try wb.save()
        XCTAssertEqual(PackageValidator.validate(saved), [], "gói trống phải hợp lệ")

        // Mở lại bằng chính thư viện.
        let re = try Workbook(data: saved)
        XCTAssertEqual(re.sheetNames, ["Sheet1"])
        let reSheet = try re.worksheet(named: "Sheet1")
        XCTAssertEqual(try reSheet.value("A1"), .string("Xin chào"))
        XCTAssertEqual(try reSheet.value("B2"), .number(42))

        // Lưu không sửa gì phải giữ nguyên byte (mở–tạo–lưu–đóng–mở lại).
        try RoundTrip.verify(original: saved, saved: try re.save(), allowedChanges: [], name: "blank-rt.xlsx")
    }

    func testNewWorkbookPackageStructure() throws {
        let saved = try Workbook.new().save()
        let pkg = try OPCPackage(data: saved)
        XCTAssertEqual(Set(pkg.partNames.map(\.zipName)), [
            "_rels/.rels",
            "xl/workbook.xml", "xl/_rels/workbook.xml.rels",
            "xl/worksheets/sheet1.xml", "xl/styles.xml", "xl/theme/theme1.xml",
            "docProps/core.xml", "docProps/app.xml",
        ])
        XCTAssertEqual(try pkg.relatedPart(from: .root, .officeDocument), PartName("/xl/workbook.xml"))
        let workbookXML = try RoundTrip.partString(saved, "xl/workbook.xml")
        XCTAssertTrue(workbookXML.contains("name=\"Sheet1\""), workbookXML)
        XCTAssertTrue(workbookXML.contains("r:id=\"rId1\""), workbookXML)
        let sheetXML = try RoundTrip.partString(saved, "xl/worksheets/sheet1.xml")
        XCTAssertTrue(sheetXML.contains("<sheetData/>"), sheetXML)
        // sharedStrings.xml chưa có — chỉ được tạo khi ghi chuỗi đầu tiên.
        XCTAssertFalse(pkg.hasPart(PartName("/xl/sharedStrings.xml")))
    }

    func testBlankFixtureOpens() throws {
        let data = try Fixtures.data("blank/blank.xlsx")
        XCTAssertEqual(PackageValidator.validate(data), [])
        let wb = try Workbook(data: data)
        XCTAssertEqual(wb.sheetNames, ["Sheet1"])
        XCTAssertEqual(try wb.worksheet(named: "Sheet1").value("A1"), .empty)
        try RoundTrip.assertNoOpSaveIsLossless(data, saved: try wb.save(), name: "blank-fixture.xlsx")
    }
}
