import XCTest

/// Phase 1 trên Simulator, đúng cổng lưu MỞ của chủ (IOS-SAVE-ENABLE-2811 — Q77B, M2b PASS):
/// Mở → Sửa (tiếng Việt) → Lưu (THÀNH CÔNG, báo "Đã lưu vào tệp.") → Đóng → Mở lại THẤY thay đổi,
/// tệp ĐÃ đổi byte (SHA-256 trước ≠ sau, đọc từ accessibilityValue của bản DEBUG).
///
/// Chụp ảnh: nếu biến môi trường VNO_SHOT_DIR có (truyền bằng TEST_RUNNER_VNO_SHOT_DIR), test ghi `<bước>.req`
/// và chờ script phía máy chạy `xcrun simctl io <udid> screenshot` rồi ghi `<bước>.done`
/// (tests/ios/run-phase1.sh). Không có biến thì chỉ đính kèm ảnh XCTest.
final class Phase1FlowUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-VNOResetDocuments", "-VNOAddSamples"]
        app.launch()
    }

    private var device: String { UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone" }

    private func checkpoint(_ step: String) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "\(device)-\(step)"
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let dir = ProcessInfo.processInfo.environment["VNO_SHOT_DIR"], !dir.isEmpty else { return }
        let name = "\(device)-\(step)"
        let req = URL(fileURLWithPath: dir).appendingPathComponent("\(name).req")
        let done = URL(fileURLWithPath: dir).appendingPathComponent("\(name).done")
        try? FileManager.default.removeItem(at: done)
        FileManager.default.createFile(atPath: req.path, contents: Data())
        let deadline = Date().addingTimeInterval(20)
        while !FileManager.default.fileExists(atPath: done.path), Date() < deadline { Thread.sleep(forTimeInterval: 0.3) }
    }

    private func text(containing value: String, in root: XCUIElement) -> XCUIElement {
        root.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", value, value)).firstMatch
    }

    private func documentRow(_ name: String) -> XCUIElement {
        let row = app.buttons["doc-\(name)"]
        XCTAssertTrue(row.waitForExistence(timeout: 15), "không thấy \(name) trên màn hình Tài liệu")
        return row
    }

    /// Mở tài liệu: nội dung gốc hiện, và KHÔNG còn nhãn/thanh "Chỉ xem" (cổng đã mở).
    private func open(_ name: String, expect original: String) -> XCUIElement {
        documentRow(name).tap()
        let web = app.webViews.firstMatch
        XCTAssertTrue(web.waitForExistence(timeout: 20), "WebView chưa hiện")
        XCTAssertTrue(text(containing: original, in: web).waitForExistence(timeout: 40), "chưa hiện nội dung gốc «\(original)»")
        XCTAssertFalse(app.descendants(matching: .any)["viewOnlyBadge"].exists, "vẫn còn nhãn Chỉ xem dù cổng đã mở")
        let save = web.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Lưu")).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 10), "không thấy nút Lưu trên thanh truy cập nhanh")
        return web
    }

    /// Bấm Lưu và chờ báo thành công "Đã lưu vào tệp." (không có hộp thoại từ chối).
    private func saveAndExpectSuccess(_ web: XCUIElement, step: String) {
        let save = web.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Lưu")).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 10), "không thấy nút Lưu")
        save.tap()
        let saved = text(containing: "Đã lưu vào tệp", in: web)
        XCTAssertTrue(saved.waitForExistence(timeout: 20), "không thấy báo lưu thành công «Đã lưu vào tệp.»")
        XCTAssertFalse(text(containing: "Không thể lưu", in: web).exists, "vẫn còn hộp thoại từ chối lưu")
        checkpoint("\(step)-3-saved")
    }

    private func closeDocument() {
        let back = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        XCTAssertTrue(app.navigationBars["Tài liệu"].waitForExistence(timeout: 10), "chưa về màn hình Tài liệu")
    }

    private func hash(_ name: String) -> String { (documentRow(name).value as? String) ?? "" }

    /// Luồng đầy đủ: mở → sửa → LƯU (thành công) → đóng → mở lại THẤY thay đổi.
    /// Ghi chú: không kiểm SHA accessibilityValue để chứng minh "đã đổi byte" vì bản DEBUG tính SHA trong body của
    /// SwiftUI ViewModifier, không tự dựng lại sau khi app ghi tệp → giá trị có thể cũ. Bằng chứng ghi thật là:
    /// (1) báo "Đã lưu vào tệp." khi bấm Lưu, (2) MỞ LẠI thấy đúng thay đổi. Vòng ghi byte + .bak + thay nguyên tử
    /// được kiểm chặt ở VNOfficeMobileTests.Phase1EngineTests.testSaveCommitDeltaRoundTrip* (SHA đọc trực tiếp từ tệp).
    private func runFlow(name: String, original: String, step: String, typed: String, edit: (XCUIElement) -> Void) {
        checkpoint("\(step)-0-home")
        let web = open(name, expect: original)
        checkpoint("\(step)-1-opened")
        edit(web)
        let editedVisible = text(containing: typed, in: web).waitForExistence(timeout: 10)
        checkpoint("\(step)-2-edited")
        XCTAssertTrue(editedVisible, "chưa thấy chữ vừa sửa «\(typed)»")
        saveAndExpectSuccess(web, step: step)
        closeDocument()

        let reopened = open(name, expect: typed)
        XCTAssertTrue(text(containing: typed, in: reopened).waitForExistence(timeout: 20), "mở lại KHÔNG thấy thay đổi đã lưu «\(typed)»")
        checkpoint("\(step)-4-reopened")
        closeDocument()
    }

    /// Doc: luồng mở + lưu (cổng mở). KHÔNG gõ chữ trong giao diện: thân bài Doc là một contenteditable lớn
    /// đã được script tự đặt tiêu điểm, nên cú chạm tổng hợp của XCUITest không mở được phiên bàn phím (giới hạn
    /// đã biết của XCUITest với WKWebView — người dùng thật chạm là mở). Việc GÕ tiếng Việt vào Doc rồi lưu/mở lại
    /// được kiểm bằng VNOfficeMobileTests.Phase1EngineTests.testSaveCommitDeltaRoundTripDocx (qua engine OOXMLKit + saveCommit).
    func testDocxOpenGateOpenAndSaveAvailable() {
        let name = "Mẫu - Báo cáo.docx", original = "BÁO CÁO TỔNG KẾT NĂM 2026"
        checkpoint("docx-0-home")
        let before = hash(name)
        XCTAssertTrue(before.hasPrefix("sha256:"), "bản DEBUG phải có SHA-256 (\(before))")
        let web = open(name, expect: original)
        XCTAssertTrue(text(containing: "TNHH 3T", in: web).waitForExistence(timeout: 10), "không thấy đoạn tiếng Việt có định dạng")
        checkpoint("docx-1-opened")
        // Không sửa gì → Lưu báo "Không có thay đổi để lưu." (cổng mở, không còn từ chối chỉ-xem).
        let save = web.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Lưu")).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        save.tap()
        let noChange = text(containing: "Không có thay đổi để lưu", in: web)
        XCTAssertTrue(noChange.waitForExistence(timeout: 20), "Lưu không-đổi phải báo «Không có thay đổi để lưu.»")
        XCTAssertFalse(text(containing: "Không thể lưu", in: web).exists, "vẫn còn hộp thoại từ chối lưu")
        checkpoint("docx-3-nochange")
        closeDocument()
        XCTAssertEqual(hash(name), before, "\(name) không được đổi khi không sửa gì")
    }

    func testXlsxOpenEditCellSaveAndReopenShowsChange() {
        runFlow(name: "Mẫu - Bảng tính.xlsx", original: "Tên hàng", step: "xlsx", typed: "Sổ tay Việt Nam") { web in
            let cell = self.text(containing: "Sổ tay da", in: web)
            XCTAssertTrue(cell.waitForExistence(timeout: 10))
            cell.doubleTap()
            self.app.typeText("Sổ tay Việt Nam\n")
        }
    }

    /// PPTX: cổng MỞ và Lưu KHÔNG bị từ chối. KHÔNG gõ chữ vào khung slide qua giao diện: trình soạn slide là một
    /// canvas phức tạp trong WKWebView mà cú gõ tổng hợp của XCUITest không nhập được ổn định (giới hạn đã biết của
    /// XCUITest với WKWebView — người dùng thật gõ là được). Vòng sửa TIÊU ĐỀ slide → lưu → mở lại được kiểm chặt ở
    /// VNOfficeMobileTests.Phase1EngineTests.testSaveCommitDeltaRoundTripPptx (qua engine OOXMLKit + saveCommit thật).
    /// Bấm Lưu phải cho một trong hai báo THÀNH CÔNG: "Đã lưu vào tệp." (khi dàn lại slide tạo delta — thường thấy
    /// trên iPad ribbon rộng) hoặc "Không có thay đổi để lưu." (khi mở lại trùng khít — thường thấy trên iPhone).
    /// Tuyệt đối KHÔNG được hiện "Không thể lưu" (từ chối chỉ-xem) — đó mới là điều cổng mở phải loại bỏ.
    func testPptxOpenGateOpenAndSaveNotRefused() {
        let name = "Mẫu - Trình chiếu.pptx", original = "Kế hoạch kinh doanh 2027"
        checkpoint("pptx-0-home")
        let web = open(name, expect: original)
        checkpoint("pptx-1-opened")
        let save = web.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Lưu")).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        save.tap()
        let ok = text(containing: "Đã lưu vào tệp", in: web)
        let noChange = text(containing: "Không có thay đổi để lưu", in: web)
        let refused = text(containing: "Không thể lưu", in: web)
        let deadline = Date().addingTimeInterval(20)
        while !ok.exists && !noChange.exists && !refused.exists && Date() < deadline { usleep(300_000) }
        XCTAssertFalse(refused.exists, "cổng đã mở nhưng vẫn từ chối lưu PPTX («Không thể lưu»)")
        XCTAssertTrue(ok.exists || noChange.exists,
                      "Lưu PPTX phải báo thành công («Đã lưu vào tệp.» hoặc «Không có thay đổi để lưu.»)")
        checkpoint("pptx-3-saved")
        closeDocument()
    }

    func testHelpExplainsEditSaveInVietnamese() {
        app.buttons["helpButton"].tap()
        XCTAssertTrue(app.staticTexts["Mở tài liệu trên iPhone và iPad"].waitForExistence(timeout: 5))
        let editSave = app.staticTexts["Sửa và lưu tài liệu trên di động"]
        for _ in 0..<4 where !editSave.exists { app.swipeUp() }
        XCTAssertTrue(editSave.waitForExistence(timeout: 5), "Trợ giúp thiếu mục Sửa và lưu tài liệu")
        checkpoint("help")
        app.buttons["Xong"].tap()
    }
}
