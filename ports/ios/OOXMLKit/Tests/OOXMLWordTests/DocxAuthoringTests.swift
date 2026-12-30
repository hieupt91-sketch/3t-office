import XCTest
@testable import OOXMLWord
import OOXMLPackage
import OOXMLTestSupport

/// GĐ B soạn thảo — tạo bảng/danh sách/section/bình luận mới; giữ liên kết/trường
/// khi thay chữ; theo dõi thay đổi cho replace/định dạng/chèn ảnh.
final class DocxAuthoringTests: XCTestCase {
    let rich = "docx/rich-word.docx"
    let who = Revision(author: "Phạm Hiếu", date: Date(timeIntervalSince1970: 1_792_765_200)) // 2026-10-23T14:20:00Z

    // MARK: Bảng

    func testAddTableRoundTrip() throws {
        let doc = try WordDocument.new()
        let table = try doc.addTable(rows: 2, columns: 3)
        XCTAssertEqual(doc.tables.count, 1)
        XCTAssertEqual(table.rows.count, 2)
        XCTAssertEqual(table.rows[0].count, 3)
        table.cell(row: 0, column: 0)?.setText("Chỉ tiêu")
        table.cell(row: 0, column: 1)?.setText("Giá trị")
        table.cell(row: 1, column: 2)?.setText("12,5 tỷ")
        XCTAssertNil(table.cell(row: 2, column: 0), "vượt hàng → nil")
        XCTAssertNil(table.cell(row: 0, column: 3), "vượt cột → nil")
        let saved = try doc.save()
        let xml = try RoundTrip.partString(saved, "word/document.xml")
        // Cột rộng đều nhau, tổng = vùng chữ Letter (12240 − 1440×2 = 9360).
        XCTAssertTrue(xml.contains("<w:tblW w:w=\"9360\" w:type=\"dxa\"/>"), xml)
        XCTAssertEqual(xml.components(separatedBy: "<w:gridCol w:w=\"3120\"/>").count - 1, 3, xml)
        XCTAssertTrue(xml.contains("<w:tblBorders>"), xml)
        XCTAssertTrue(xml.contains("<w:tblLayout w:type=\"fixed\"/>"), xml)

        let re = try WordDocument(data: saved)
        XCTAssertEqual(re.tables.count, 1)
        XCTAssertEqual(re.tables[0].rows.map { $0.map(\.text) },
                       [["Chỉ tiêu", "Giá trị", ""], ["", "", "12,5 tỷ"]])
        try RoundTrip.verify(original: try WordDocument.new().save(), saved: saved,
                             allowedChanges: ["word/document.xml"],
                             requireChanged: ["word/document.xml"], name: "gđb-table.docx")
    }

    func testAddTableFromData() throws {
        let doc = try WordDocument.new()
        let table = try doc.addTable(data: [["Tên", "Số lượng"], ["Bút", "10"], ["Vở", "5"]])
        XCTAssertEqual(table.rows.count, 3)
        XCTAssertEqual(table.rows[0].count, 2)
        let re = try WordDocument(data: try doc.save())
        XCTAssertEqual(re.tables[0].rows.map { $0.map(\.text) },
                       [["Tên", "Số lượng"], ["Bút", "10"], ["Vở", "5"]])
    }

    func testInsertTableAfterParagraph() throws {
        let doc = try WordDocument.new()
        let first = doc.appendParagraph("Trước bảng")
        _ = try doc.insertTable(rows: 1, columns: 2, after: first)
        doc.appendParagraph("Sau bảng")
        let re = try WordDocument(data: try doc.save())
        // Đoạn trong ô bảng cũng nằm trong doc.paragraphs (1 hàng × 2 cột = 2 đoạn rỗng).
        XCTAssertEqual(re.paragraphs.map(\.text), ["", "Trước bảng", "", "", "Sau bảng"])
        XCTAssertEqual(re.tables.count, 1)
        XCTAssertEqual(re.tables[0].rows[0].count, 2)
    }

    func testAddTableInvalidThrows() throws {
        let doc = try WordDocument.new()
        XCTAssertThrowsError(try doc.addTable(rows: 0, columns: 2)) { error in
            XCTAssertTrue(error is WordError, "\(error)")
            XCTAssertTrue("\(error)".contains("1 hàng"), "\(error)")
        }
        XCTAssertThrowsError(try doc.addTable(rows: 2, columns: 0)) { error in
            XCTAssertTrue(error is WordError, "\(error)")
        }
        XCTAssertThrowsError(try doc.addTable(data: [])) { error in
            XCTAssertTrue(error is WordError, "\(error)")
        }
    }

    // MARK: Danh sách

    func testAppendListRoundTrip() throws {
        let doc = try WordDocument.new()
        let ps = try doc.appendList(["Một", "Hai", "Ba"], format: .bullet)
        XCTAssertEqual(ps.count, 3)
        XCTAssertEqual(ps.map(\.text), ["Một", "Hai", "Ba"])
        let numIds = ps.compactMap(\.numbering?.numId)
        XCTAssertEqual(numIds.count, 3, "mỗi đoạn đều gắn numbering")
        XCTAssertEqual(Set(numIds).count, 1, "cùng một danh sách → chung numId")
        XCTAssertEqual(ps[0].numbering?.level, 0)
        let saved = try doc.save()
        let numberingXML = try RoundTrip.partString(saved, "word/numbering.xml")
        XCTAssertTrue(numberingXML.contains("<w:numFmt w:val=\"bullet\"/>"), numberingXML)
        XCTAssertTrue(numberingXML.contains("<w:lvlText w:val=\"•\"/>"), numberingXML)

        let re = try WordDocument(data: saved)
        XCTAssertEqual(re.paragraphs.filter { $0.numbering != nil }.map(\.text), ["Một", "Hai", "Ba"])
        XCTAssertEqual(Set(re.paragraphs.compactMap(\.numbering?.numId)).count, 1)
        try RoundTrip.verify(original: try WordDocument.new().save(), saved: saved,
                             allowedChanges: ["word/document.xml", "word/numbering.xml"],
                             requireChanged: ["word/document.xml", "word/numbering.xml"], name: "gđb-list.docx")
    }

    func testAppendListDecimalLevelAndEmpty() throws {
        let doc = try WordDocument.new()
        let before = doc.paragraphs.count
        let empty = try doc.appendList([], format: .decimal)
        XCTAssertTrue(empty.isEmpty)
        XCTAssertEqual(doc.paragraphs.count, before, "danh sách rỗng không tạo đoạn")
        let ps = try doc.appendList(["a", "b"], format: .decimal, level: 1)
        XCTAssertEqual(ps[0].numbering?.level, 1)
        let xml = try RoundTrip.partString(try doc.save(), "word/numbering.xml")
        XCTAssertTrue(xml.contains("<w:numFmt w:val=\"decimal\"/>"), xml)
        XCTAssertThrowsError(try doc.appendList(["x"], format: .decimal, level: 9)) { error in
            XCTAssertTrue(error is WordError, "\(error)")
        }
    }

    // MARK: Section

    func testAddSectionInheritsPageSize() throws {
        let doc = try WordDocument.new()
        let newSection = try doc.addSection()
        XCTAssertEqual(doc.sections.count, 2)
        XCTAssertEqual(doc.sections[0].pageSize, SectionPageSize(width: 12240, height: 15840))
        XCTAssertEqual(newSection.pageSize, SectionPageSize(width: 12240, height: 15840),
                       "không chỉ định → sao chép khổ giấy section hiện tại")
        XCTAssertEqual(doc.sections[0].breakType, .nextPage)
        XCTAssertEqual(newSection.breakType, .nextPage)
        let re = try WordDocument(data: try doc.save())
        XCTAssertEqual(re.sections.count, 2)
        try RoundTrip.verify(original: try WordDocument.new().save(), saved: try doc.save(),
                             allowedChanges: ["word/document.xml"],
                             requireChanged: ["word/document.xml"], name: "gđb-section.docx")
    }

    func testAddSectionWithA4AndContinuous() throws {
        let doc = try WordDocument.new()
        doc.appendParagraph("Phần một")
        let a4 = SectionPageSize(width: 11906, height: 16838)
        let newSection = try doc.addSection(pageSize: a4, breakType: .continuous)
        XCTAssertEqual(doc.sections.count, 2)
        XCTAssertEqual(newSection.pageSize, a4)
        XCTAssertEqual(doc.sections[0].pageSize, SectionPageSize(width: 12240, height: 15840),
                       "section cũ giữ khổ Letter")
        XCTAssertEqual(doc.sections[0].breakType, .continuous, "kiểu ngắt ghi vào sectPr kết thúc section cũ")
        XCTAssertEqual(newSection.breakType, .continuous)
        // Lề section mới sao chép lề cũ (1440).
        XCTAssertEqual(newSection.margins?.left, 1440)
        let re = try WordDocument(data: try doc.save())
        XCTAssertEqual(re.sections.count, 2)
        XCTAssertEqual(re.sections[1].pageSize, a4)
        XCTAssertEqual(re.sections[0].breakType, .continuous)
    }

    func testAddSectionKeepsTextOrder() throws {
        let doc = try WordDocument.new()
        doc.appendParagraph("Phần một")
        _ = try doc.addSection()
        doc.appendParagraph("Phần hai")
        let re = try WordDocument(data: try doc.save())
        XCTAssertEqual(re.paragraphs.map(\.text), ["", "Phần một", "", "Phần hai"],
                       "đoạn ngắt rỗng nằm giữa hai phần")
        XCTAssertEqual(re.sections.count, 2)
    }

    // MARK: Bình luận

    func testAddCommentRoundTrip() throws {
        let doc = try WordDocument.new()
        let p = doc.appendParagraph("Đoạn cần góp ý")
        let id = try p.addComment("Cần nguồn số liệu", author: "Muse", date: who.date)
        XCTAssertEqual(id, 0, "bình luận đầu tiên có id 0")
        XCTAssertEqual(doc.commentEntries,
                       [WordComment(id: 0, author: "Muse", date: who.date, text: "Cần nguồn số liệu")])
        let saved = try doc.save()
        let xml = try RoundTrip.partString(saved, "word/document.xml")
        XCTAssertTrue(xml.contains("<w:commentRangeStart w:id=\"0\"/>"), xml)
        XCTAssertTrue(xml.contains("<w:commentRangeEnd w:id=\"0\"/>"), xml)
        XCTAssertTrue(xml.contains("<w:commentReference w:id=\"0\"/>"), xml)
        let commentsXML = try RoundTrip.partString(saved, "word/comments.xml")
        XCTAssertTrue(commentsXML.contains("<w:comment w:id=\"0\" w:author=\"Muse\" w:date=\"2026-10-23T14:20:00Z\""), commentsXML)
        XCTAssertTrue(commentsXML.contains("<w:annotationRef/>"), commentsXML)
        XCTAssertTrue(commentsXML.contains("Cần nguồn số liệu"), commentsXML)

        let re = try WordDocument(data: saved)
        XCTAssertEqual(re.commentEntries,
                       [WordComment(id: 0, author: "Muse", date: who.date, text: "Cần nguồn số liệu")])
        XCTAssertEqual(re.paragraphs[1].text, "Đoạn cần góp ý", "chữ đoạn không đổi (run tham chiếu không mang chữ)")
        try RoundTrip.verify(original: try WordDocument.new().save(), saved: saved,
                             allowedChanges: ["word/document.xml", "word/comments.xml",
                                              "word/_rels/document.xml.rels", "[Content_Types].xml"],
                             requireChanged: ["word/document.xml", "word/comments.xml"],
                             name: "gđb-comment.docx")
    }

    func testAddCommentIdsIncrement() throws {
        let doc = try WordDocument.new()
        let p1 = doc.appendParagraph("Đoạn một")
        let p2 = doc.appendParagraph("Đoạn hai")
        XCTAssertEqual(try p1.addComment("Góp ý 1", author: "A"), 0)
        XCTAssertEqual(try p2.addComment("Góp ý 2", author: "B"), 1)
        let re = try WordDocument(data: try doc.save())
        XCTAssertEqual(re.commentEntries.map(\.id), [0, 1])
        XCTAssertEqual(re.commentEntries.map(\.text), ["Góp ý 1", "Góp ý 2"])
        XCTAssertEqual(re.commentEntries.map(\.author), ["A", "B"])
    }

    func testAddCommentEmptyAuthorThrows() throws {
        let doc = try WordDocument.new()
        let p = doc.appendParagraph("Đoạn")
        XCTAssertThrowsError(try p.addComment("Nội dung", author: "  ")) { error in
            XCTAssertTrue(error is WordError, "\(error)")
            XCTAssertTrue("\(error)".contains("tác giả"), "\(error)")
        }
    }

    // MARK: setText giữ liên kết/trường

    func testSetTextKeepsHyperlink() throws {
        let original = try Fixtures.data(rich)
        let doc = try WordDocument(data: original)
        let p = doc.paragraphs[2]
        XCTAssertEqual(p.text, "Xem chi tiết tại trang web 3T.")
        p.setText("Xem chi tiết tại trang mới.")
        XCTAssertEqual(p.text, "Xem chi tiết tại trang mới.")
        let saved = try doc.save()
        let xml = try RoundTrip.partString(saved, "word/document.xml")
        XCTAssertTrue(xml.contains("<w:hyperlink"), "phần tử liên kết còn đó")
        XCTAssertFalse(xml.contains("trang web 3T"), "chữ cũ trong liên kết đã bị xóa, không còn lẫn vào chữ mới")
        let rels = try RoundTrip.partString(saved, "word/_rels/document.xml.rels")
        XCTAssertTrue(rels.contains("hyperlink"), "quan hệ đích liên kết còn đó")
        let re = try WordDocument(data: saved)
        XCTAssertEqual(re.paragraphs[2].text, "Xem chi tiết tại trang mới.")
        try RoundTrip.verify(original: original, saved: saved, allowedChanges: ["word/document.xml"],
                             requireChanged: ["word/document.xml"], name: "gđb-settext-link.docx")
    }

    func testSetTextKeepsField() throws {
        let original = try Fixtures.data(rich)
        let doc = try WordDocument(data: original)
        let p = doc.paragraphs[3]
        XCTAssertEqual(p.text, "Trang 1 / 3", "kết quả trường, không gồm mã trường")
        p.setText("Trang 9 / 9")
        XCTAssertEqual(p.text, "Trang 9 / 9")
        let saved = try doc.save()
        let xml = try RoundTrip.partString(saved, "word/document.xml")
        XCTAssertTrue(xml.contains("<w:instrText xml:space=\"preserve\"> PAGE </w:instrText>"), "mã trường còn đó")
        XCTAssertTrue(xml.contains("<w:fldChar w:fldCharType=\"begin\"/>"), xml)
        XCTAssertTrue(xml.contains("<w:fldChar w:fldCharType=\"separate\"/>"), xml)
        XCTAssertTrue(xml.contains("<w:fldChar w:fldCharType=\"end\"/>"), xml)
        XCTAssertFalse(xml.contains("Trang 1 / 3"), "chữ kết quả cũ đã bị xóa")
        let re = try WordDocument(data: saved)
        XCTAssertEqual(re.paragraphs[3].text, "Trang 9 / 9")
        try RoundTrip.verify(original: original, saved: saved, allowedChanges: ["word/document.xml"],
                             requireChanged: ["word/document.xml"], name: "gđb-settext-field.docx")
    }

    // MARK: Theo dõi thay đổi

    func testReplaceTextWithRevision() throws {
        let doc = try WordDocument(data: try Fixtures.data(rich))
        let n = doc.paragraphs[0].replaceText("TỔNG KẾT", with: "SƠ KẾT", revision: who)
        XCTAssertEqual(n, 1)
        XCTAssertEqual(doc.paragraphs[0].replaceText("không có", with: "x", revision: who), 0)
        let saved = try doc.save()
        let xml = try RoundTrip.partString(saved, "word/document.xml")
        XCTAssertTrue(xml.contains("<w:delText>BÁO CÁO TỔNG KẾT NĂM 2026</w:delText>"), "chữ cũ còn dưới dạng đã xóa")
        XCTAssertTrue(xml.contains("<w:ins "), xml)
        let re = try WordDocument(data: saved)
        XCTAssertEqual(re.paragraphs[0].text, "BÁO CÁO SƠ KẾT NĂM 2026", "chữ hiển thị = chữ mới")
        // Từ chối → khôi phục chữ gốc.
        re.rejectAllRevisions()
        let back = try WordDocument(data: try re.save())
        XCTAssertEqual(back.paragraphs[0].text, "BÁO CÁO TỔNG KẾT NĂM 2026")
        try RoundTrip.verify(original: try Fixtures.data(rich), saved: saved,
                             allowedChanges: ["word/document.xml"],
                             requireChanged: ["word/document.xml"], name: "gđb-replace-rev.docx")
    }

    func testRunFormatWithRevision() throws {
        let doc = try WordDocument(data: try Fixtures.data(rich))
        let run = doc.paragraphs[0].runs[0]
        XCTAssertTrue(run.isBold, "tiêu đề đậm sẵn")
        run.setBold(false, revision: who)
        XCTAssertFalse(run.isBold)
        let saved = try doc.save()
        let xml = try RoundTrip.partString(saved, "word/document.xml")
        XCTAssertEqual(xml.components(separatedBy: "<w:rPrChange").count - 1, 1, xml)
        XCTAssertTrue(xml.contains("w:author=\"Phạm Hiếu\""), xml)
        // Từ chối → định dạng quay về như trước, markup biến mất.
        let doc2 = try WordDocument(data: saved)
        XCTAssertGreaterThanOrEqual(doc2.rejectAllRevisions(), 1)
        XCTAssertTrue(doc2.paragraphs[0].runs[0].isBold)
        let xml2 = try RoundTrip.partString(try doc2.save(), "word/document.xml")
        XCTAssertFalse(xml2.contains("<w:rPrChange"), xml2)
    }

    func testInsertImageWithRevision() throws {
        let original = try Fixtures.data(rich)
        let png = try Fixtures.data("real/sample-writer-image.docx")
        let img = try OPCPackage(data: png).data(of: "/word/media/image1.png")
        let doc = try WordDocument(data: original)
        let p = try doc.insertImage(img, after: doc.paragraphs[0], revision: who)
        XCTAssertEqual(p.text, "")
        let saved = try doc.save()
        let xml = try RoundTrip.partString(saved, "word/document.xml")
        XCTAssertTrue(xml.contains("<w:rPr><w:ins w:id="), "dấu đoạn ảnh được đánh dấu chèn")
        XCTAssertTrue(xml.contains("<w:ins "), xml)
        // Từ chối → đoạn ảnh không còn ảnh (ảnh gốc image1.png của fixture vẫn còn).
        let doc2 = try WordDocument(data: saved)
        XCTAssertGreaterThan(doc2.rejectAllRevisions(), 0)
        let back = try WordDocument(data: try doc2.save())
        XCTAssertEqual(back.paragraphs[1].element.descendants(NS.a, "blip").count, 0,
                       "từ chối chèn ảnh → đoạn ảnh không còn ảnh")
        let re = try WordDocument(data: saved)
        let images = try re.package.relatedParts(from: re.mainPart, .image)
        let newImage = images.first { $0 != "/word/media/image1.png" }!
        try RoundTrip.verify(original: original, saved: saved,
                             allowedChanges: ["word/document.xml", "word/_rels/document.xml.rels", newImage.zipName],
                             requireChanged: ["word/document.xml", "word/_rels/document.xml.rels", newImage.zipName],
                             name: "gđb-image-rev.docx")
    }
}
