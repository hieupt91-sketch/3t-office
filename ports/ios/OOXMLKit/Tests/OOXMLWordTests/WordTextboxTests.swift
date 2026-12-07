import XCTest
@testable import OOXMLWord
import OOXMLPackage
import OOXMLTestSupport

/// Hộp văn bản DOCX: liệt kê + sửa chữ, cả hai bản VML + DrawingML.
/// Fixture rich-word.docx đã có sẵn 1 cặp hộp (1 VML + 1 DrawingML, cùng chữ
/// "Nội dung hộp văn bản") — cùng mẫu với file LAN d24 thu nhỏ.
final class WordTextboxTests: XCTestCase {
    let rich = "docx/rich-word.docx"

    func testTextboxParagraphsListed() throws {
        let doc = try WordDocument(data: try Fixtures.data(rich))
        let tps = doc.textboxParagraphs
        XCTAssertEqual(tps.count, 2, "1 VML + 1 DrawingML")
        XCTAssertEqual(tps.map(\.text), ["Nội dung hộp văn bản", "Nội dung hộp văn bản"])
        XCTAssertFalse(doc.paragraphs.contains { $0.text.contains("Nội dung hộp văn bản") },
                       "paragraphs (body) không lẫn chữ textbox")
    }

    func testStoryReplaceSyncsBothCopies() throws {
        let original = try Fixtures.data(rich)
        let url = try Fixtures.scratchDirectory("docx-textbox").appendingPathComponent("textbox-edited.docx")
        do {
            let doc = try WordDocument(contentsOf: Fixtures.url(rich))
            let n = doc.replaceText("Nội dung hộp văn bản", with: "Nội dung hộp văn bản (SỬA)")
            XCTAssertEqual(n, 2, "thay đúng 2 đoạn textbox, không đụng đoạn body")
            try doc.save(to: url)
        }
        let doc = try WordDocument(contentsOf: url)
        XCTAssertEqual(doc.textboxParagraphs.map(\.text),
                       ["Nội dung hộp văn bản (SỬA)", "Nội dung hộp văn bản (SỬA)"])
        XCTAssertEqual(doc.paragraphs[8].text, "Đoạn có hộp văn bản.", "đoạn body chứa hộp không bị đổi")
        let saved = try Data(contentsOf: url)
        try RoundTrip.verify(original: original, saved: saved, allowedChanges: ["word/document.xml"],
                             requireChanged: ["word/document.xml"], name: "docx-textbox.docx")
    }

    func testReplaceInSingleTextboxParagraph() throws {
        let url = try Fixtures.scratchDirectory("docx-textbox-single").appendingPathComponent("textbox-single.docx")
        do {
            let doc = try WordDocument(contentsOf: Fixtures.url(rich))
            let tps = doc.textboxParagraphs
            let n = tps[0].replaceText("Nội dung hộp văn bản", with: "Nội dung hộp văn bản (CHỈ BẢN NÀY)")
            XCTAssertGreaterThan(n, 0)
            try doc.save(to: url)
        }
        let doc = try WordDocument(contentsOf: url)
        // Ngữ nghĩa theo đoạn: chỉ đoạn được chọn đổi; đồng bộ 2 bản là việc
        // của story.replaceText, không phải của Paragraph.replaceText.
        XCTAssertEqual(doc.textboxParagraphs[0].text, "Nội dung hộp văn bản (CHỈ BẢN NÀY)")
        XCTAssertEqual(doc.textboxParagraphs[1].text, "Nội dung hộp văn bản")
    }

    func testSetTextInTextboxParagraph() throws {
        let url = try Fixtures.scratchDirectory("docx-textbox-settext").appendingPathComponent("textbox-settext.docx")
        do {
            let doc = try WordDocument(contentsOf: Fixtures.url(rich))
            doc.textboxParagraphs[0].setText("Hộp đã viết lại")
            try doc.save(to: url)
        }
        let doc = try WordDocument(contentsOf: url)
        XCTAssertEqual(doc.textboxParagraphs[0].text, "Hộp đã viết lại")
        XCTAssertEqual(doc.textboxParagraphs[1].text, "Nội dung hộp văn bản")
    }
}
