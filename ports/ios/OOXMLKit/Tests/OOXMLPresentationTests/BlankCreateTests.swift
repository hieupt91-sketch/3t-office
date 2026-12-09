import XCTest
@testable import OOXMLPresentation
import OOXMLPackage
import OOXMLTestSupport

/// GĐ A soạn thảo — tạo bài thuyết trình trống từ `Presentation.new()`.
final class BlankCreateTests: XCTestCase {
    func testNewPresentationRoundTrip() throws {
        // Ghi fixture thuần (chưa sửa gì) ra OOXMLKIT_ARTIFACTS để commit + kiểm chéo ngoài.
        let blank = try Presentation.new().save()
        Fixtures.publishArtifact(blank, name: "blank.pptx")

        let deck = try Presentation(data: blank)
        XCTAssertEqual(deck.slides.count, 1, "bài trống có đúng 1 slide")
        XCTAssertEqual(deck.slideSize?.width, 12_192_000)
        XCTAssertEqual(deck.slideSize?.height, 6_858_000)
        XCTAssertEqual(deck.layouts.count, 1)
        XCTAssertEqual(deck.layouts[0].name, "Blank")
        XCTAssertEqual(deck.slides[0].text, "")
        _ = try deck.addSlide(layout: deck.layouts[0].part)
        XCTAssertEqual(deck.slides.count, 2)
        let saved = try deck.save()
        XCTAssertEqual(PackageValidator.validate(saved), [], "gói trống phải hợp lệ")

        // Mở lại bằng chính thư viện.
        let re = try Presentation(data: saved)
        XCTAssertEqual(re.slides.count, 2)
        XCTAssertEqual(re.layouts.count, 1)

        // Lưu không sửa gì phải giữ nguyên byte (mở–tạo–lưu–đóng–mở lại).
        try RoundTrip.verify(original: saved, saved: try re.save(), allowedChanges: [], name: "blank-rt.pptx")
    }

    func testNewPresentationPackageStructure() throws {
        let saved = try Presentation.new().save()
        let pkg = try OPCPackage(data: saved)
        XCTAssertEqual(Set(pkg.partNames.map(\.zipName)), [
            "_rels/.rels",
            "ppt/presentation.xml", "ppt/_rels/presentation.xml.rels",
            "ppt/slides/slide1.xml", "ppt/slides/_rels/slide1.xml.rels",
            "ppt/slideMasters/slideMaster1.xml", "ppt/slideMasters/_rels/slideMaster1.xml.rels",
            "ppt/slideLayouts/slideLayout1.xml", "ppt/slideLayouts/_rels/slideLayout1.xml.rels",
            "ppt/theme/theme1.xml", "ppt/presProps.xml", "ppt/viewProps.xml", "ppt/tableStyles.xml",
            "docProps/core.xml", "docProps/app.xml",
        ])
        XCTAssertEqual(try pkg.relatedPart(from: .root, .officeDocument), PartName("/ppt/presentation.xml"))
        let presentationXML = try RoundTrip.partString(saved, "ppt/presentation.xml")
        XCTAssertTrue(presentationXML.contains("<p:sldId id=\"256\" r:id=\"rId2\""), presentationXML)
        XCTAssertTrue(presentationXML.contains("<p:sldSz cx=\"12192000\" cy=\"6858000\""), presentationXML)
        let layoutXML = try RoundTrip.partString(saved, "ppt/slideLayouts/slideLayout1.xml")
        XCTAssertTrue(layoutXML.contains("type=\"blank\""), layoutXML)
    }

    func testBlankFixtureOpens() throws {
        let data = try Fixtures.data("blank/blank.pptx")
        XCTAssertEqual(PackageValidator.validate(data), [])
        let deck = try Presentation(data: data)
        XCTAssertEqual(deck.slides.count, 1)
        XCTAssertEqual(deck.layouts.count, 1)
        try RoundTrip.assertNoOpSaveIsLossless(data, saved: try deck.save(), name: "blank-fixture.pptx")
    }
}
