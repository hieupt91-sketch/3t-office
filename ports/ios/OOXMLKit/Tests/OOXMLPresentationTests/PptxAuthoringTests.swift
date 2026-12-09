import XCTest
@testable import OOXMLPresentation
import OOXMLPackage
import OOXMLTestSupport

/// GĐ D — PPTX soạn thảo đủ dùng: nhân bản chép ghi chú/bình luận;
/// tạo slide mới từ layout đầy đủ (kế hoạch §4 GĐ D).
final class PptxAuthoringTests: XCTestCase {
    private let rich = "pptx/rich-deck.pptx"

    // MARK: Nhân bản chép ghi chú

    func testDuplicateSlideCopiesNotes() throws {
        let original = try Fixtures.data(rich)
        let deck = try Presentation(data: original)
        let src = deck.slides[0]
        XCTAssertEqual(src.notesText, "Chào mừng, giới thiệu thành phần tham dự.\nNhấn mạnh mục tiêu Công ty TNHH 3T.")
        let dup = try deck.duplicateSlide(at: 0)
        XCTAssertEqual(dup.notesText, src.notesText)
        XCTAssertEqual(dup.notesPart, "/ppt/notesSlides/notesSlide2.xml")
        XCTAssertNotEqual(dup.notesPart, src.notesPart)
        // Notes mới trỏ về slide mới, không trỏ về slide gốc; notesMaster dùng chung.
        let pkg = deck.package
        XCTAssertTrue(try pkg.relatedPart(from: dup.notesPart!, .slide) == dup.part)
        XCTAssertEqual(try pkg.relatedPart(from: dup.notesPart!, .notesMaster),
                       try pkg.relatedPart(from: src.notesPart!, .notesMaster))
        let saved = try deck.save()
        let re = try Presentation(data: saved)
        XCTAssertEqual(re.slides[1].notesText, src.notesText)
        XCTAssertEqual(re.slides[0].notesText, src.notesText, "ghi chú gốc không đổi")
        try RoundTrip.verify(original: original, saved: saved,
                             allowedChanges: ["ppt/presentation.xml", "ppt/_rels/presentation.xml.rels", "[Content_Types].xml",
                                              "ppt/slides/slide4.xml", "ppt/slides/_rels/slide4.xml.rels",
                                              "ppt/notesSlides/notesSlide2.xml", "ppt/notesSlides/_rels/notesSlide2.xml.rels",
                                              "docProps/app.xml"],
                             requireChanged: ["ppt/slides/slide4.xml", "ppt/notesSlides/notesSlide2.xml"], name: "gdd-duplicate-notes.pptx")
        Fixtures.publishArtifact(saved, name: "gdd-duplicate-notes.pptx")
    }

    // MARK: Nhân bản chép bình luận

    func testDuplicateSlideCopiesComments() throws {
        let original = try Fixtures.data(rich)
        let deck = try Presentation(data: original)
        let dup = try deck.duplicateSlide(at: 1) // slide 2: chart + bình luận, không ghi chú
        XCTAssertNil(dup.notesPart)
        let pkg = deck.package
        XCTAssertEqual(try pkg.relatedParts(from: dup.part, .comments), ["/ppt/comments/comment2.xml"])
        // Slide gốc giữ nguyên bình luận cũ; commentAuthors ở cấp presentation dùng chung.
        XCTAssertEqual(try pkg.relatedParts(from: deck.slides[1].part, .comments), ["/ppt/comments/comment1.xml"])
        XCTAssertTrue(pkg.hasPart("/ppt/commentAuthors.xml"))
        let saved = try deck.save()
        let re = try Presentation(data: saved)
        XCTAssertEqual(try re.package.relatedParts(from: re.slides[2].part, .comments), ["/ppt/comments/comment2.xml"])
        XCTAssertTrue(try RoundTrip.partString(saved, "ppt/comments/comment2.xml").contains("Kiểm tra lại số liệu Q4"))
        try RoundTrip.verify(original: original, saved: saved,
                             allowedChanges: ["ppt/presentation.xml", "ppt/_rels/presentation.xml.rels", "[Content_Types].xml",
                                              "ppt/slides/slide4.xml", "ppt/slides/_rels/slide4.xml.rels", "ppt/charts/chart2.xml",
                                              "ppt/charts/_rels/chart2.xml.rels", "ppt/embeddings/Microsoft_Excel_Worksheet1.xlsx",
                                              "ppt/comments/comment2.xml", "docProps/app.xml"],
                             requireChanged: ["ppt/slides/slide4.xml", "ppt/charts/chart2.xml", "ppt/comments/comment2.xml"],
                             name: "gdd-duplicate-comments.pptx")
        Fixtures.publishArtifact(saved, name: "gdd-duplicate-comments.pptx")
    }

    func testDuplicateSlideWithoutNotesOrCommentsCreatesNone() throws {
        let deck = try Presentation(data: try Fixtures.data(rich))
        let dup = try deck.duplicateSlide(at: 2) // slide 3: chỉ có layout
        XCTAssertNil(dup.notesPart)
        XCTAssertTrue(try deck.package.relatedParts(from: dup.part, .comments).isEmpty)
        XCTAssertTrue(try deck.package.relatedParts(from: dup.part, .modernComment).isEmpty)
        let saved = try deck.save()
        let re = try Presentation(data: saved)
        XCTAssertNil(re.slides[3].notesPart)
        XCTAssertFalse(re.package.hasPart("/ppt/notesSlides/notesSlide2.xml"), "không tạo notes rỗng")
        XCTAssertFalse(re.package.hasPart("/ppt/comments/comment2.xml"), "không tạo comments rỗng")
    }

    func testDuplicateSlideCopiesNotesAndCommentsTogether() throws {
        // Fixture gdd-notes-comments: slide 1 có CẢ notes (notesSlide1) lẫn bình luận (comment2).
        let original = try Fixtures.data("pptx/gdd-notes-comments.pptx")
        let deck = try Presentation(data: original)
        let srcNotes = deck.slides[0].notesText
        XCTAssertEqual(srcNotes, "Chào mừng, giới thiệu thành phần tham dự.\nNhấn mạnh mục tiêu Công ty TNHH 3T.")
        let dup = try deck.duplicateSlide(at: 0)
        XCTAssertEqual(dup.notesText, srcNotes)
        XCTAssertEqual(dup.notesPart, "/ppt/notesSlides/notesSlide2.xml")
        let pkg = deck.package
        XCTAssertEqual(try pkg.relatedParts(from: dup.part, .comments), ["/ppt/comments/comment3.xml"])
        let saved = try deck.save()
        let re = try Presentation(data: saved)
        XCTAssertEqual(re.slides[1].notesText, srcNotes)
        XCTAssertTrue(try RoundTrip.partString(saved, "ppt/comments/comment3.xml").contains("ban 2"))
        try RoundTrip.verify(original: original, saved: saved,
                             allowedChanges: ["ppt/presentation.xml", "ppt/_rels/presentation.xml.rels", "[Content_Types].xml",
                                              "ppt/slides/slide4.xml", "ppt/slides/_rels/slide4.xml.rels",
                                              "ppt/notesSlides/notesSlide2.xml", "ppt/notesSlides/_rels/notesSlide2.xml.rels",
                                              "ppt/comments/comment3.xml", "docProps/app.xml"],
                             requireChanged: ["ppt/slides/slide4.xml", "ppt/notesSlides/notesSlide2.xml", "ppt/comments/comment3.xml"],
                             name: "gdd-duplicate-notes-comments.pptx")
        Fixtures.publishArtifact(saved, name: "gdd-duplicate-notes-comments.pptx")
    }

    // MARK: Tệp thật có notes/comments

    func testDuplicateSlideOnRealDecksCopiesNotesAndComments() throws {
        // sample-slides-notes.pptx: slide 1 và 3 có ghi chú.
        let notesDeck = try Presentation(data: try Fixtures.data("real/sample-slides-notes.pptx"))
        let n0 = notesDeck.slides[0].notesText
        XCTAssertNotNil(n0)
        let dup = try notesDeck.duplicateSlide(at: 0)
        XCTAssertEqual(dup.notesText, n0)
        XCTAssertNotEqual(dup.notesPart, notesDeck.slides[0].notesPart)
        let savedNotes = try notesDeck.save()
        let reNotes = try Presentation(data: savedNotes)
        XCTAssertEqual(reNotes.slides[1].notesText, n0)
        XCTAssertEqual(PackageValidator.validate(savedNotes), [])
        // sample-slides-comments.pptx: slide 1 có 2 bình luận.
        let cmDeck = try Presentation(data: try Fixtures.data("real/sample-slides-comments.pptx"))
        let cmDup = try cmDeck.duplicateSlide(at: 0)
        let cmParts = try cmDeck.package.relatedParts(from: cmDup.part, .comments)
        XCTAssertEqual(cmParts.count, 1)
        let savedCm = try cmDeck.save()
        let cmXML = try RoundTrip.partString(savedCm, cmParts[0].zipName)
        XCTAssertTrue(cmXML.contains("Can doi chieu so lieu quy II truoc khi trinh."))
        XCTAssertTrue(cmXML.contains("Xac nhan chu ky nguoi soan."))
        XCTAssertEqual(PackageValidator.validate(savedCm), [])
        Fixtures.publishArtifact(savedNotes, name: "gdd-duplicate-real-notes.pptx")
        Fixtures.publishArtifact(savedCm, name: "gdd-duplicate-real-comments.pptx")
    }

    // MARK: Tạo slide từ layout đầy đủ

    func testAddSlideFromFullLayoutCopiesGeometryFormattingAndShapes() throws {
        let original = try Fixtures.data("pptx/gdd-full-layout.pptx")
        let deck = try Presentation(data: original)
        XCTAssertEqual(deck.layouts.map(\.name), ["Title Slide", "Title and Content", "Title and Picture"])
        let slide = try deck.addSlide(layout: deck.layouts[2].part)
        // Placeholder tiêu đề/nội dung: khung + định dạng của layout, chữ bắt đầu trống.
        XCTAssertEqual(slide.title, "")
        XCTAssertEqual(slide.titleShape?.frame?.x, 457200)
        XCTAssertEqual(slide.titleShape?.frame?.y, 274638)
        XCTAssertEqual(slide.titleShape?.frame?.width, 11277600)
        XCTAssertEqual(slide.titleShape?.frame?.height, 1177290)
        XCTAssertEqual(slide.shapes[1].placeholderType, "body")
        XCTAssertEqual(slide.shapes[1].frame?.x, 457200)
        XCTAssertEqual(slide.shapes[1].frame?.y, 1600200)
        XCTAssertEqual(slide.shapes[1].frame?.width, 5486400)
        XCTAssertEqual(slide.shapes[1].frame?.height, 4525965)
        XCTAssertEqual(slide.shapes[1].text, "")
        // Header/footer (dt/ftr/sldNum) không chép sang.
        XCTAssertFalse(slide.shapes.contains { ["dt", "ftr", "sldNum"].contains($0.placeholderType ?? "") })
        // Placeholder ảnh: có khung, chưa có ảnh.
        let pic = slide.shapes.first { $0.placeholderType == "pic" }
        XCTAssertNotNil(pic)
        XCTAssertEqual(pic?.kind, .picture)
        XCTAssertEqual(pic?.frame?.x, 6400800)
        XCTAssertEqual(pic?.frame?.y, 1600200)
        XCTAssertEqual(pic?.frame?.width, 5181600)
        XCTAssertEqual(pic?.frame?.height, 4525965)
        XCTAssertNil(pic?.imagePart)
        // Placeholder biểu đồ: biểu đồ được sao chép riêng (không dùng chung chart1 của layout).
        let chartShape = slide.shapes.first { $0.placeholderType == "chart" }
        XCTAssertNotNil(chartShape)
        XCTAssertEqual(chartShape?.kind, .graphicFrame)
        XCTAssertEqual(chartShape?.chartPart, "/ppt/charts/chart2.xml")
        XCTAssertEqual(try deck.package.data(of: "/ppt/charts/chart2.xml"),
                       try deck.package.data(of: "/ppt/charts/chart1.xml"))
        XCTAssertTrue(deck.package.hasPart("/ppt/embeddings/Microsoft_Excel_Worksheet1.xlsx"), "workbook nhúng của biểu đồ được chép riêng")
        // Hình thường không placeholder: chép nguyên cả chữ.
        XCTAssertEqual(slide.shape(named: "Trang trí")?.text, "3T")
        XCTAssertEqual(slide.shape(named: "Trang trí")?.frame?.x, 11277600)
        // Nhóm trong layout: chép cả nhóm + hình con.
        XCTAssertEqual(slide.shape(named: "Nhóm trang trí")?.children.map(\.text), ["Nhóm A"])
        let saved = try deck.save()
        let slideXML = try RoundTrip.partString(saved, slide.part.zipName)
        XCTAssertFalse(slideXML.contains("Tiêu đề mẫu"), "chữ mẫu của layout không chép thành nội dung")
        XCTAssertFalse(slideXML.contains("Nội dung mẫu"))
        XCTAssertTrue(slideXML.contains("sz=\"4400\""), "cỡ chữ mặc định của tiêu đề theo layout")
        XCTAssertTrue(slideXML.contains("sz=\"2800\""), "cỡ chữ mặc định của nội dung theo layout")
        XCTAssertTrue(try RoundTrip.partString(saved, "ppt/slides/_rels/slide4.xml.rels").contains("chart2.xml"),
                      "biểu đồ trỏ quan hệ mới của slide")
        let re = try Presentation(data: saved)
        XCTAssertEqual(re.slides.count, 4)
        XCTAssertEqual(re.slides[3].title, "")
        XCTAssertEqual(re.slides[3].shape(named: "Trang trí")?.text, "3T")
        XCTAssertEqual(re.slides[3].shape(named: "Nhóm trang trí")?.children.map(\.text), ["Nhóm A"])
        XCTAssertEqual(re.slides[3].shape(named: "Chart Placeholder 4")?.chartPart, "/ppt/charts/chart2.xml")
        try RoundTrip.verify(original: original, saved: saved,
                             allowedChanges: ["ppt/presentation.xml", "ppt/_rels/presentation.xml.rels", "[Content_Types].xml",
                                              "ppt/slides/slide4.xml", "ppt/slides/_rels/slide4.xml.rels", "ppt/charts/chart2.xml",
                                              "ppt/charts/_rels/chart2.xml.rels", "ppt/embeddings/Microsoft_Excel_Worksheet1.xlsx",
                                              "docProps/app.xml"],
                             requireChanged: ["ppt/slides/slide4.xml", "ppt/charts/chart2.xml"], name: "gdd-addslide-full-layout.pptx")
        Fixtures.publishArtifact(saved, name: "gdd-addslide-full-layout.pptx")
    }
}
