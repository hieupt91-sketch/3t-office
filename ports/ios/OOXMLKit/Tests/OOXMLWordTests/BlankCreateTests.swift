import XCTest
@testable import OOXMLWord
import OOXMLPackage
import OOXMLTestSupport

/// GĐ A soạn thảo — tạo tài liệu Word trống từ `WordDocument.new()`.
final class BlankCreateTests: XCTestCase {
    func testNewWordDocumentRoundTrip() throws {
        // Ghi fixture thuần (chưa sửa gì) ra OOXMLKIT_ARTIFACTS để commit + kiểm chéo ngoài.
        let blank = try WordDocument.new().save()
        Fixtures.publishArtifact(blank, name: "blank.docx")

        let doc = try WordDocument(data: blank)
        XCTAssertEqual(doc.paragraphs.count, 1, "tài liệu trống có đúng 1 đoạn rỗng")
        XCTAssertEqual(doc.paragraphs[0].text, "")
        XCTAssertEqual(doc.sections.count, 1, "có 1 section Letter mặc định")
        XCTAssertTrue(doc.styles.contains { $0.id == "Normal" && $0.type == "paragraph" })
        XCTAssertFalse(doc.isTrackingRevisions)
        doc.appendParagraph("Xin chào thế giới")
        let saved = try doc.save()
        XCTAssertEqual(PackageValidator.validate(saved), [], "gói trống phải hợp lệ")

        // Mở lại bằng chính thư viện.
        let re = try WordDocument(data: saved)
        XCTAssertEqual(re.paragraphs.count, 2)
        XCTAssertEqual(re.paragraphs[0].text, "")
        XCTAssertEqual(re.paragraphs[1].text, "Xin chào thế giới")

        // Lưu không sửa gì phải giữ nguyên byte (mở–tạo–lưu–đóng–mở lại).
        try RoundTrip.verify(original: saved, saved: try re.save(), allowedChanges: [], name: "blank-rt.docx")
    }

    func testNewWordDocumentPackageStructure() throws {
        let saved = try WordDocument.new().save()
        let pkg = try OPCPackage(data: saved)
        XCTAssertEqual(Set(pkg.partNames.map(\.zipName)), [
            "_rels/.rels",
            "word/document.xml", "word/_rels/document.xml.rels",
            "word/styles.xml", "word/numbering.xml", "word/fontTable.xml",
            "word/settings.xml", "word/theme/theme1.xml",
            "docProps/core.xml", "docProps/app.xml",
        ])
        XCTAssertEqual(try pkg.relatedPart(from: .root, .officeDocument), PartName("/word/document.xml"))
        let documentXML = try RoundTrip.partString(saved, "word/document.xml")
        XCTAssertTrue(documentXML.contains("<w:sectPr>"), documentXML)
        XCTAssertTrue(documentXML.contains("w:w=\"12240\" w:h=\"15840\""), documentXML)
        let numberingXML = try RoundTrip.partString(saved, "word/numbering.xml")
        XCTAssertTrue(numberingXML.contains("<w:numbering"), numberingXML)
    }

    func testBlankFixtureOpens() throws {
        let data = try Fixtures.data("blank/blank.docx")
        XCTAssertEqual(PackageValidator.validate(data), [])
        let doc = try WordDocument(data: data)
        XCTAssertEqual(doc.paragraphs.count, 1)
        XCTAssertEqual(doc.paragraphs[0].text, "")
        try RoundTrip.assertNoOpSaveIsLossless(data, saved: try doc.save(), name: "blank-fixture.docx")
    }
}
