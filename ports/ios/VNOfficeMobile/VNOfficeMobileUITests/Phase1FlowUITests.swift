import XCTest

/// Phase 1 trên Simulator, đúng cổng lưu của chủ (INBOX-MAC #16 — Q77B, M2b chưa PASS):
/// Mở → Xem → Sửa (tiếng Việt) → Lưu (bị từ chối, thông báo chỉ xem) → Đóng → Mở lại thấy bản gốc,
/// tệp giữ nguyên từng byte (SHA-256 trước/sau, đọc từ accessibilityValue của bản DEBUG).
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

    private func open(_ name: String, expect original: String) -> XCUIElement {
        documentRow(name).tap()
        let web = app.webViews.firstMatch
        XCTAssertTrue(web.waitForExistence(timeout: 20), "WebView chưa hiện")
        XCTAssertTrue(text(containing: original, in: web).waitForExistence(timeout: 40), "chưa hiện nội dung gốc «\(original)»")
        XCTAssertTrue(app.descendants(matching: .any)["viewOnlyBadge"].waitForExistence(timeout: 5), "thiếu nhãn Chỉ xem")
        XCTAssertTrue(text(containing: "Chế độ chỉ xem", in: web).waitForExistence(timeout: 10), "thiếu thanh Chế độ chỉ xem")
        return web
    }

    private func saveAndExpectViewOnly(_ web: XCUIElement, step: String) {
        let save = web.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Lưu")).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 10), "không thấy nút Lưu trên thanh truy cập nhanh")
        save.tap()
        XCTAssertTrue(text(containing: "Không thể lưu", in: web).waitForExistence(timeout: 15), "không có hộp thoại từ chối lưu")
        XCTAssertTrue(text(containing: "chế độ chỉ xem", in: web).exists, "thông báo không nói rõ chế độ chỉ xem")
        checkpoint("\(step)-3-save-refused")
        web.buttons["Đồng ý"].firstMatch.tap()
    }

    private func closeDocument() {
        let back = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        XCTAssertTrue(app.navigationBars["Tài liệu"].waitForExistence(timeout: 10), "chưa về màn hình Tài liệu")
    }

    /// Chạm vào khung soạn thảo (contenteditable = textView) chứa đoạn chữ `anchor`, rồi gõ vào chính khung đó.
    /// Chạm vào đúng vị trí của đoạn chữ `anchor` bên trong khung soạn thảo (textView) chứa nó, rồi gõ qua bàn phím.
    /// Cần chạm bằng toạ độ của textView (không phải `label.tap()` của phần tử chữ) để iOS mở phiên bàn phím.
    private func typeIntoEditable(containing anchor: String, in web: XCUIElement, text typed: String) {
        let label = text(containing: anchor, in: web)
        XCTAssertTrue(label.waitForExistence(timeout: 10), "không thấy «\(anchor)»")
        let point = CGPoint(x: label.frame.maxX - 2, y: label.frame.midY)
        let editors = web.descendants(matching: .textView).allElementsBoundByIndex.filter { $0.frame.width > 1 && $0.frame.height > 1 }
        let editor = editors.filter { $0.frame.contains(point) }.max { $0.frame.height < $1.frame.height }
            ?? editors.max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
        XCTAssertNotNil(editor, "không thấy khung soạn thảo cho «\(anchor)»")
        let spot = editor!.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: point.x - editor!.frame.minX, dy: point.y - editor!.frame.minY))
        spot.tap()
        // Doc: thân bài là một contenteditable đã có tiêu điểm từ script nên chạm lại không đổi tiêu điểm →
        // bàn phím không mở. Chạm nhãn «Chỉ xem» (không gắn hành động) để bỏ tiêu điểm webview, rồi chạm lại thân
        // bài: lần này là một lần đổi tiêu điểm thật và iOS mở bàn phím.
        if !app.keyboards.firstMatch.waitForExistence(timeout: 4) {
            // Chạm thanh điều hướng native (vùng tiêu đề, không phải nút) để webview nhả tiêu điểm, rồi chạm lại thân bài.
            app.navigationBars.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            spot.tap()
        }
        if !app.keyboards.firstMatch.waitForExistence(timeout: 4) { spot.doubleTap() }
        if !app.keyboards.firstMatch.waitForExistence(timeout: 4) { spot.press(forDuration: 0.7) }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "bàn phím không mở khi chạm vào «\(anchor)»")
        app.typeText(typed)
    }

    private func hash(_ name: String) -> String { (documentRow(name).value as? String) ?? "" }

    private func runFlow(name: String, original: String, step: String, typed: String, edit: (XCUIElement) -> Void) {
        checkpoint("\(step)-0-home")
        let before = hash(name)
        XCTAssertTrue(before.hasPrefix("sha256:"), "bản DEBUG phải có SHA-256 trong accessibilityValue (\(before))")

        let web = open(name, expect: original)
        checkpoint("\(step)-1-opened")
        edit(web)
        let editedVisible = text(containing: typed, in: web).waitForExistence(timeout: 10)
        checkpoint("\(step)-2-edited")
        XCTAssertTrue(editedVisible, "chưa thấy chữ vừa sửa «\(typed)»")
        saveAndExpectViewOnly(web, step: step)
        closeDocument()
        XCTAssertEqual(hash(name), before, "\(name) bị đổi byte sau khi bấm Lưu")

        let reopened = open(name, expect: original)
        XCTAssertFalse(text(containing: typed, in: reopened).exists, "mở lại vẫn thấy thay đổi chưa lưu — sai với chế độ chỉ xem")
        checkpoint("\(step)-4-reopened")
        closeDocument()
        XCTAssertEqual(hash(name), before)
    }

    /// Doc: luồng cổng CHỈ XEM đầy đủ (mở → xem tiếng Việt → Lưu bị từ chối → mở lại thấy bản gốc → tệp không đổi byte).
    /// KHÔNG gõ chữ trong giao diện: thân bài Doc là một contenteditable lớn đã được script tự đặt tiêu điểm, nên
    /// cú chạm tổng hợp của XCUITest không mở được phiên bàn phím (giới hạn đã biết của XCUITest với WKWebView — người
    /// dùng thật chạm là mở). Việc GÕ tiếng Việt vào Doc rồi lưu/mở lại được kiểm bằng
    /// VNOfficeMobileTests.Phase1EngineTests.testEngineRoundTripDocxVietnameseParagraph (qua đúng engine OOXMLKit).
    func testDocxViewOnlyGateAndReopen() {
        let name = "Mẫu - Báo cáo.docx", original = "BÁO CÁO TỔNG KẾT NĂM 2026"
        checkpoint("docx-0-home")
        let before = hash(name)
        XCTAssertTrue(before.hasPrefix("sha256:"), "bản DEBUG phải có SHA-256 (\(before))")
        let web = open(name, expect: original)
        XCTAssertTrue(text(containing: "TNHH 3T", in: web).waitForExistence(timeout: 10), "không thấy đoạn tiếng Việt có định dạng")
        checkpoint("docx-1-opened")
        saveAndExpectViewOnly(web, step: "docx")
        closeDocument()
        XCTAssertEqual(hash(name), before, "\(name) bị đổi byte sau khi bấm Lưu")
        _ = open(name, expect: original)
        checkpoint("docx-4-reopened")
        closeDocument()
        XCTAssertEqual(hash(name), before)
    }

    func testXlsxOpenEditCellSaveRefusedReopen() {
        runFlow(name: "Mẫu - Bảng tính.xlsx", original: "Tên hàng", step: "xlsx", typed: "Sổ tay Việt Nam") { web in
            let cell = self.text(containing: "Sổ tay da", in: web)
            XCTAssertTrue(cell.waitForExistence(timeout: 10))
            cell.doubleTap()
            self.app.typeText(" Sổ tay Việt Nam\n")
        }
    }

    func testPptxOpenEditSlideTextSaveRefusedReopen() {
        runFlow(name: "Mẫu - Trình chiếu.pptx", original: "Kế hoạch kinh doanh 2027", step: "pptx", typed: "Chiến lược Việt Nam") { web in
            // Trang chiếu: chạm lần 1 chọn khung, lần 2 (toạ độ) vào chế độ sửa rồi gõ.
            let title = self.text(containing: "Kế hoạch kinh doanh 2027", in: web)
            XCTAssertTrue(title.waitForExistence(timeout: 10))
            title.tap()
            self.typeIntoEditable(containing: "Kế hoạch kinh doanh 2027", in: web, text: " Chiến lược Việt Nam")
        }
    }

    func testHelpExplainsViewOnlyInVietnamese() {
        app.buttons["helpButton"].tap()
        XCTAssertTrue(app.staticTexts["Mở tài liệu trên iPhone và iPad"].waitForExistence(timeout: 5))
        let viewOnly = app.staticTexts["Chế độ chỉ xem trên di động"]
        for _ in 0..<4 where !viewOnly.exists { app.swipeUp() }
        XCTAssertTrue(viewOnly.waitForExistence(timeout: 5), "Trợ giúp thiếu mục Chế độ chỉ xem")
        checkpoint("help")
        app.buttons["Xong"].tap()
    }
}
