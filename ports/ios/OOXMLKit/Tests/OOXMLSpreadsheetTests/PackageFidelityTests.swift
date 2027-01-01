import Foundation
import XCTest
@testable import OOXMLSpreadsheet
import OOXMLPackage
import OOXMLTestSupport
import OOXMLZip

/// Lưu tệp có sẵn phải giữ danh sách phần, thứ tự phần trong ZIP và byte của mọi phần không sửa (issue #73).
final class PackageFidelityTests: XCTestCase {
    private static let od = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    private static let rels = "http://schemas.openxmlformats.org/package/2006/relationships"
    private static let main = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
    private static let type = "application/vnd.openxmlformats-officedocument.spreadsheetml"

    /// Sổ dùng chuỗi tại chỗ, không có sharedStrings; `[Content_Types].xml` không đứng đầu ZIP.
    private func source(calcChain: Bool) -> Data {
        let chainRel = calcChain ? "<Relationship Id=\"rId2\" Type=\"\(Self.od)/calcChain\" Target=\"calcChain.xml\"/>" : ""
        let chainType = calcChain ? "<Override PartName=\"/xl/calcChain.xml\" ContentType=\"\(Self.type).calcChain+xml\"/>" : ""
        var parts: [(String, String)] = [
            ("_rels/.rels", "<Relationships xmlns=\"\(Self.rels)\"><Relationship Id=\"rId1\" Type=\"\(Self.od)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>"),
            ("xl/workbook.xml", "<workbook xmlns=\"\(Self.main)\" xmlns:r=\"\(Self.od)\"><sheets><sheet name=\"Một\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>"),
            ("xl/worksheets/sheet1.xml", "<worksheet xmlns=\"\(Self.main)\"><sheetData><row r=\"1\"><c r=\"A1\" t=\"inlineStr\"><is><t>gốc</t></is></c><c r=\"B1\"><f>1+1</f><v>2</v></c></row></sheetData></worksheet>"),
        ]
        if calcChain { parts.append(("xl/calcChain.xml", "<calcChain xmlns=\"\(Self.main)\"><c r=\"B1\" i=\"1\"/></calcChain>")) }
        parts.append(("[Content_Types].xml", "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/xl/workbook.xml\" ContentType=\"\(Self.type).sheet.main+xml\"/><Override PartName=\"/xl/worksheets/sheet1.xml\" ContentType=\"\(Self.type).worksheet+xml\"/>\(chainType)</Types>"))
        parts.append(("xl/_rels/workbook.xml.rels", "<Relationships xmlns=\"\(Self.rels)\"><Relationship Id=\"rId1\" Type=\"\(Self.od)/worksheet\" Target=\"worksheets/sheet1.xml\"/>\(chainRel)</Relationships>"))
        let zip = ZipArchive()
        for (name, xml) in parts { zip.setContents(Data(("<?xml version=\"1.0\" encoding=\"UTF-8\"?>" + xml).utf8), for: name) }
        return zip.serialize()
    }

    private func edit(_ data: Data, lazy: Bool, _ body: ((CellValue, String) throws -> Void) throws -> Void) throws -> Data {
        let wb = try Workbook(data: data, deferValidation: lazy, lazyModel: lazy)
        if lazy {
            let patcher = try wb.patcher(forSheetAt: 0)
            try body { try patcher.setValue($0, at: $1) }
            try patcher.commit()
        } else {
            let sheet = try wb.worksheet(at: 0)
            try body { try sheet.setValue($0, at: $1) }
        }
        return try wb.save()
    }

    func testNewTextKeepsPartListOrderAndUntouchedBytes() throws {
        let src = source(calcChain: false)
        let texts = ["A1": "  hai đầu  ", "C1": "a<&>b\nc", "D4": "_x000D_ \u{01}", "E5": ""]
        for lazy in [false, true] {
            let saved = try edit(src, lazy: lazy) { set in
                for (ref, text) in texts { try set(.string(text), ref) }
            }
            let (before, after) = (try ZipArchive(data: src), try ZipArchive(data: saved))
            XCTAssertEqual(after.entryNames, before.entryNames, "lazy=\(lazy)")
            for name in before.entryNames where name != "xl/worksheets/sheet1.xml" && name != "xl/workbook.xml" {
                XCTAssertEqual(after.rawCompressedData(of: after.entry(name)!), before.rawCompressedData(of: before.entry(name)!), name)
            }
            XCTAssertEqual(PackageValidator.validate(saved), [])
            let full = try Workbook(data: saved).worksheet(at: 0)
            let rows = try Workbook(data: saved, deferValidation: true, lazyModel: true).rowReader(forSheetAt: 0).cells(inRows: 1...10)
            for (ref, text) in texts {
                XCTAssertEqual(try full.value(ref), .string(text), "lazy=\(lazy) \(ref)")
                XCTAssertEqual(rows.first { $0.reference.a1 == ref }?.value, .string(text), "lazy=\(lazy) \(ref)")
            }
        }
    }

    /// Ghi đè công thức phải bỏ calcChain; các phần còn lại vẫn giữ thứ tự.
    func testDroppingCalcChainKeepsOrderOfRemainingParts() throws {
        let src = source(calcChain: true)
        for lazy in [false, true] {
            let saved = try edit(src, lazy: lazy) { set in try set(.number(5), "B1") }
            let expected = try ZipArchive(data: src).entryNames.filter { $0 != "xl/calcChain.xml" }
            XCTAssertEqual(try ZipArchive(data: saved).entryNames, expected, "lazy=\(lazy)")
            XCTAssertEqual(PackageValidator.validate(saved), [])
        }
    }
}
