# Agent Handoff
TASK: IOS-1 (hồi sinh 22/11) — Đưa VNOfficeMobile (iOS/iPadOS) lên vn-main và hoàn tất Phase 1 theo cổng lưu của chủ
AGENT/ROLE: Claude (Opus 4.8) / iOS mobile
BRANCH: mobile/ios-cl-2211 (từ origin/vn-main 0057a83d)
WORKTREE: /Volumes/Data/Worktrees/mobile-ios-cl-2211
OBJECTIVE: App iOS/iPadOS chạy UI dùng chung HIỆN TẠI của vn-main (đóng gói lúc build) + engine OOXMLKit của vn-main trong tiến trình, ngoại tuyến 100%. Mở → xem → sửa (tiếng Việt) → Lưu → đóng → mở lại, TÔN TRỌNG cổng lưu INBOX-MAC #16 (Q77B + M2b). Build + CHẠY THẬT xcodebuild test trên iPhone 17 + iPad Pro 13-inch (M5) Simulator.

## TRẠNG THÁI CỔNG LƯU (đã kiểm trên vn-main 0057a83d — KHÔNG giả định PASS)
- **Q77B: CHƯA ĐẠT.** Không có báo cáo/test/commit nào ghi Q77B PASS. Q77 (Windows) chỉ chứng minh pass-through (mọi part giống byte nguồn). Yêu cầu Q77B nằm ở INBOX-MAC #16/#17, DIRECTIVE-MUSE-LOP-RIENG-0511 (luồng O), chưa có kết quả.
- **M2b: CHƯA ĐẠT.** `docs/ios/M2B-PLAN-0611.md`: A1+A2 đã gộp (PR #20, vn-main e4aa5433), giai đoạn B (cửa sổ hàng) CHƯA làm; `save(to:)` 722 MB; chưa có tuyên bố đạt tiêu chí #15 (100k dòng, đỉnh < 300 MB, release, toàn suite + lossless). SheetPatcher đo 148 MB cho mở+sửa 1 ô+lưu (Linux) nhưng chưa ai claim cổng M2b PASS.
- **HỆ QUẢ (bắt buộc theo #16):** app KHÔNG ghi thay đổi vào tệp cho BẤT KỲ loại sửa nào. Mọi định dạng mở ở **CHẾ ĐỘ CHỈ XEM**: xem + thử sửa trong phiên được, nhưng Lưu bị từ chối (thông báo tiếng Việt), tệp gốc giữ nguyên TỪNG BYTE. Cổng ghi tại một nguồn `platform/mobile/save-gate.json` (`clearedEditKinds: []`), kiểm ở CẢ hai lớp: JS host (`save-gate.js`) và native (`SaveGate.swift` + `MobileFilesBridge.write`). Khi chủ mở cổng: đặt Q77B/M2b = PASS và thêm loại sửa đã qua Q77B vào `clearedEditKinds`; đường ghi native còn phải được dựng ở UI (xem NEXT ACTION).

## FINDINGS
- Nhánh nguồn `origin/claude/ooxml-offline-ios-library-fqqyj0` (gốc a2fa4c52, KHÔNG chung lịch sử với vn-main). App cũ chỉ nạp UI trong WKWebView và phơi API thô; KHÔNG nối tài liệu vào UI (không có open/save đi qua adapter). OOXMLKit của vn-main mới hơn hẳn (702 test vs ~137) → GIỮ bản vn-main.
- UI dùng chung nói chuyện với “engine tài liệu” qua `window.pywebview.api` (hợp đồng desktopApi trong `adapters/libreoffice/common/uno-bridge.js`). Điểm nối sạch nhất cho mobile là cung cấp một đối tượng CÙNG hợp đồng phương thức đó.
- Engine OOXMLKit đọc: `doc.read` (đoạn + run + định dạng), `sheet.readRows` (ô theo cửa sổ hàng), `slide.read` (shape/notes) — đủ để dựng màn hình đầu. Giao thức: `docs/ooxml/ENGINE-PROTOCOL.md`.
- iOS WebKit KHÔNG mở bàn phím cho vùng soạn thảo thừa hưởng `user-select:none` (shell.css đặt cho body) → phải bật lại `user-select:text` cho editable trong lớp CSS cảm ứng.

## IMPLEMENTATION SUMMARY
- **Chuyển app theo đường dẫn** (không merge/rebase): `ports/ios/VNOfficeMobile/**`. GIỮ `ports/ios/OOXMLKit` của vn-main.
- **Thay đổi dùng chung DUY NHẤT trên vn-main:** `adapters/libreoffice/common/uno-bridge.js` `init()` nhận `globalThis.__VNO_DOCUMENT_HOST__` (cùng hợp đồng phương thức như `window.pywebview.api`) làm `desktopApi` nếu có — điểm mở rộng theo CAPABILITY, không rẽ nhánh theo tên hệ điều hành; desktop KHÔNG đặt biến này nên hành vi giữ nguyên. (KHÔNG áp lại patch `platform/bootstrap.js` của nhánh cũ.)
- **platform/mobile/ (mã dùng chung, có khả năng mobile, không rẽ theo tên OS):**
  - `ooxml-view-model.js`: thuần dữ liệu, chuyển kết quả engine → đúng định dạng nhập sẵn có của app (REUSE): `doc.read`→HTML (`WriterAdapter._normalizeImportedHtml`), `sheet.readRows`→FODS tối thiểu (`SheetAdapter.loadFromFods`, tối đa 2000 hàng/sheet, ô ngày→ODF date), `slide.read`→FODP tối thiểu (`SlidesAdapter.parseFodp`).
  - `save-gate.js` + `save-gate.json`: cổng lưu (một nguồn), `evaluateSaveGate` (mở chỉ khi Q77B+M2b=PASS và loại sửa ∈ clearedEditKinds).
  - `mobile-document-host.js`: host cài vào `__VNO_DOCUMENT_HOST__`; `open_document_dialog` → engine → view-model; `save_*` → luôn qua cổng → chế độ chỉ xem; các dịch vụ desktop khác trả “chưa có trên bản di động”. Đăng ký Trợ giúp mobile vào catalog (`registerHelpEntries`).
  - `mobile-host-preload.js`: classic script chèn lúc documentStart, đặt host đồng bộ trước khi UnoBridge.init().
  - `mobile-help.json`: 3 mục Trợ giúp tiếng Việt (mở tệp, chế độ chỉ xem, nội dung hiển thị được).
- **Native (ports/ios/VNOfficeMobile, Swift/SwiftUI):** `HomeView` “Tài liệu” (thư mục ứng dụng + Mở từ Tệp dạng chép bản sao + tài liệu mẫu + Trợ giúp), `DocumentScreen` (WKWebView `vno://app/index.html?app=<kind>&singleApp=1&openFile=1`, scheme handler chỉ phục vụ gói, chống `..`; `OOXMLWebViewBridge` của vn-main — KHÔNG sửa Sources/), `MobileFilesBridge` (pending/pick/opened/write; `write` LUÔN qua `SaveGate`), `SaveGate.swift`, `DocumentLibrary.swift`. Nhãn “Chỉ xem” + thanh “Chế độ chỉ xem” tiếng Việt.
- **Đóng gói UI lúc build:** `embed-web-app.sh` (rsync `apps/ adapters/ platform/ branding/` + `index.html` + CSS cảm ứng vào `VNOfficeMobile.app/WebApp`, bỏ `*.py/os_services/*.test.js`) + tài liệu mẫu (fixture tổng hợp) vào `Samples/`. KHÔNG commit bản sao UI.
- **Dự án Xcode sinh lại** gồm app + `VNOfficeMobileTests` (unit) + `VNOfficeMobileUITests` (XCUITest) + scheme dùng chung; iOS 16; TARGETED_DEVICE_FAMILY 1,2.

## FILES CHANGED
Dùng chung vn-main: `adapters/libreoffice/common/uno-bridge.js` (1 khối capability); `tests/run-tests.js` (đăng ký suite 283).
Mới (mobile, theo capability): `platform/mobile/{ooxml-view-model,save-gate,mobile-document-host,mobile-host-preload}.js`, `platform/mobile/{save-gate,mobile-help}.json`.
iOS: `ports/ios/VNOfficeMobile/**` (project, SwiftUI, bridges, tests, embed-web-app.sh, MobileWebApp.css); `tests/ios/run-phase1.sh`; `tests/unit/mobile-document-host.test.js`; `docs/ios/PLAN-IOS-1-2211.md`, `docs/ios/HANDOFF-IOS-1-2211.md`, `docs/ios/evidence/ios-1-2211/*.png`.

## COMMANDS RUN (mọi bước nặng qua `/Volumes/Data/Worktrees/_lead/heavy-lock.sh claude-ios --`, DEVELOPER_DIR=Xcode, derivedData trong scratchpad, CODE_SIGNING_ALLOWED=NO)
- `xcodebuild build` + `xcodebuild test` trên iPhone 17 và iPad Pro 13-inch (M5); boot + install + launch + `xcrun simctl io screenshot` ở từng điểm Phase 1 (qua `tests/ios/run-phase1.sh`).
- `swift test` OOXMLKit (macOS). `npm test` (mốc trước + sau). `node scripts/audit-0610/i18n_parity.mjs`.
- Kiểm cấu trúc tệp engine lưu: `swift run ooxml-engine` (open lazy → setValues → save) + `unzip -t` + parse XML mọi part (Office for Mac BLOCKED — không Automation, không dùng osascript).

## BUILD RESULT
- iPhone 17 Simulator: **BUILD SUCCEEDED**. iPad Pro 13-inch (M5) Simulator: **BUILD SUCCEEDED** (qua xcodebuild test).
- `embed-web-app.sh`: đóng gói WebApp ~18 MB từ cây làm việc lúc build.

## TEST RESULTS
- **xcodebuild test — iPhone 17: TEST SUCCEEDED.** VNOfficeMobileTests: Executed 8 tests, 0 failures. VNOfficeMobileUITests: Executed 4 tests, 0 failures. (12/12)
- **xcodebuild test — iPad Pro 13-inch (M5): TEST SUCCEEDED.** VNOfficeMobileTests: Executed 8 tests, 0 failures. VNOfficeMobileUITests: Executed 4 tests, 0 failures. (12/12)
  - Unit (mỗi thiết bị, 8): cổng đóng cho mọi loại sửa; cổng chỉ mở khi CẢ Q77B+M2b=PASS + loại đã qua Q77B; native TỪ CHỐI ghi và tệp giữ nguyên SHA-256 (3 định dạng); engine round-trip DOCX (gõ “Xin chào Việt Nam — đã sửa trên iPhone” → export → mở lại khớp, tệp nguồn không đổi), XLSX (ô B2/C2), PPTX (tiêu đề slide, ghi chú còn nguyên); scheme handler chỉ phục vụ gói + chặn `..`; import không ghi đè (→ “ (2)/(3)”).
  - UI/XCUITest (mỗi thiết bị, 4): **XLSX** mở→sửa ô (gõ “Sổ tay Việt Nam”)→Lưu bị từ chối “chế độ chỉ xem”→đóng→mở lại thấy bản gốc→tệp không đổi byte; **PPTX** tương tự với chữ tiêu đề slide (gõ “Chiến lược Việt Nam”); **DOCX** luồng cổng CHỈ XEM đầy đủ (mở→xem đoạn tiếng Việt có định dạng→Lưu bị từ chối→mở lại bản gốc→tệp không đổi byte); Trợ giúp hiển thị mục “Chế độ chỉ xem” tiếng Việt.
    - **Lưu ý trung thực:** XCUITest KHÔNG gõ chữ trong GIAO DIỆN Doc. Thân bài Doc là MỘT contenteditable lớn đã được script tự đặt tiêu điểm; cú chạm tổng hợp của XCUITest vào một editable đã-có-tiêu-điểm không mở được phiên bàn phím (giới hạn đã biết của XCUITest với WKWebView; người dùng thật chạm là mở — đã xác nhận bằng ảnh thật trên cả hai thiết bị, xem evidence DOCX). Việc GÕ tiếng Việt vào Doc rồi lưu/mở-lại đúng được kiểm bằng `Phase1EngineTests.testEngineRoundTripDocxVietnameseParagraph` qua ĐÚNG engine OOXMLKit. XLSX và PPTX gõ thật trong UI qua XCUITest.
- **swift test OOXMLKit (macOS): PASS — Executed 702 tests, 0 failures (0 unexpected).** Không đổi so với vn-main (Sources/ không bị đụng).
- **npm test (worktree):** mốc TRƯỚC khi sửa (vn-main 0057a83d): **3979/3979 PASS, 0 FAIL.** SAU khi sửa (đã thêm suite 283 mobile 9 bài + đổi lời thông báo chỉ-xem để qua cổng tên sản phẩm): **3996/3996 PASS, 0 FAIL** — không giảm so với mốc.
- **tests/unit/mobile-document-host.test.js (suite 283): 9/9 PASS** (node): docReadToHtml giữ tiếng Việt/đậm/tiêu đề/escape; sheetsToFods nạp bằng SheetAdapter (ô ngày→date); slidesToFodp nạp bằng SlidesAdapter; cổng đóng mọi loại sửa; cổng mở chỉ khi đủ 2 cổng + clearedEditKinds; host mở 3 định dạng; Lưu/Lưu thành bị từ chối, không gửi lệnh ghi; preload khớp danh sách phương thức; Trợ giúp đủ 3 mục.
- **i18n parity: PASS 0/0** — VI=3234 EN=3234 missingVI=0 missingEN=0 placeholderMismatch=0.
- **Kiểm cấu trúc tệp engine lưu (thay cho Office Mac — BLOCKED):** rich-excel.xlsx lazy-open → `sheet.setValues` (path=patch) → save → `unzip -t`: “No errors detected”; parse XML 25/25 part, 0 lỗi; chữ sửa “Sổ tay Việt Nam — đã sửa” có mặt trong part sheet.

## PHASE 1 — KẾT QUẢ THEO ĐỊNH DẠNG × THIẾT BỊ
| Định dạng | iPhone 17 | iPad Pro 13" (M5) | Ghi chú |
|---|---|---|---|
| DOCX | Mở/Xem/Lưu-từ-chối/Mở-lại/Byte-identical: PASS (UI); gõ tiếng Việt: PASS (engine unit) | như iPhone | Chỉ xem |
| XLSX | Mở/Sửa-ô/Lưu-từ-chối/Mở-lại/Byte-identical: PASS (UI, gõ thật) | PASS | Chỉ xem |
| PPTX | Mở/Sửa-chữ-slide/Lưu-từ-chối/Mở-lại/Byte-identical: PASS (UI, gõ thật) | PASS | Chỉ xem |

## SCREENSHOTS (tự mở nhìn — bố cục iPhone/iPad, dấu tiếng Việt, thanh công cụ)
`docs/ios/evidence/ios-1-2211/` (30 ảnh, mỗi ảnh < 256 KB): `{iphone,ipad}-{docx,xlsx,pptx}-{0-home,1-opened,2-edited,3-save-refused,4-reopened}.png` + `*-help.png`. Đã xem: iPhone (Doc/Sheet/Slide dựng đúng, dấu tiếng Việt sạch, dải lệnh cuộn ngang, thanh Chỉ xem), iPad (dải lệnh đầy đủ hai bên, lưới Sheet rộng, bàn phím mở khi gõ slide, Trợ giúp hiển thị nội dung chỉ-xem).

## KNOWN FAILURES / LIMITS
- Không test FAIL. DOCX: XCUITest không gõ được trong UI (giới hạn synthetic-tap với contenteditable lớn đã mô tả) — đã bù bằng engine unit test + ảnh thật.
- Chế độ CHỈ XEM cho mọi định dạng (cổng Q77B+M2b chưa đạt) — đúng quyết định chủ #16.
- Hiển thị Phase 1 là MÀN HÌNH ĐẦU tối giản: Doc giữ chữ + đậm/nghiêng/màu/cỡ/căn/tiêu đề + bảng (bảng đặt cuối); Sheet giá trị + công thức ≤ 2000 hàng/sheet; Slide tiêu đề + chữ khung + ghi chú. Hình ảnh, bố cục trang, định dạng nâng cao CHƯA hiển thị (ghi trong Trợ giúp). Đây là phạm vi Phase 1, không phải lỗi.

## RISKS
- `__VNO_DOCUMENT_HOST__` là điểm nối dùng chung: desktop không đặt nên không ảnh hưởng; cần giữ hợp đồng phương thức khớp `window.pywebview.api` khi hai bên đổi.
- Chuyển OOXML→HTML/FODS/FODP tối giản mất định dạng — chấp nhận cho Phase 1 chỉ-xem; khi mở cổng lưu, KHÔNG được “lưu lại” màn-hình-đầu này (sẽ mất dữ liệu) — đường ghi phải đi qua engine `exportBytes`/`*.save` của đúng handle, chỉ cho loại sửa đã qua Q77B.
- XCUITest với WKWebView contenteditable: tiêu điểm/bàn phím tổng hợp không ổn định cho thân bài đã-focus (đã né bằng cách gõ XLSX/PPTX trong UI và DOCX qua engine).

## REQUESTS FOR LIBRARY OWNER (Muse) — gửi qua INBOX-WIN
Không có yêu cầu CHẶN. OOXMLKit hiện tại đủ cho Phase 1 (open lazy, doc.read, sheet.readRows/setValues, slide.read, exportBytes/save). Không sửa `Sources/` của OOXMLKit trong phiếu này. Đề xuất (không chặn): (1) `doc.read` trả thêm cờ heading/numbering ở mức run để màn-hình-đầu Doc bám sát Word hơn; (2) một op “thông tin trang/notesText” gộp cho Slide để giảm số lần gọi. Hai mục này chỉ để tối ưu Phase 2+, không cần cho Phase 1.

## OWNER DECISIONS NEEDED
1. **Ký/Provisioning/TestFlight:** build hiện CODE_SIGNING_ALLOWED=NO (chỉ Simulator). Chạy thiết bị thật + TestFlight cần Apple Developer App ID + provisioning phân phối (DEVELOPMENT_TEAM 8L78RWCQ55 kế thừa từ nhánh cũ — cần chủ xác nhận). NGOÀI phạm vi phiếu.
2. **Mở cổng lưu:** khi Q77B + M2b đạt, chủ quyết loại sửa nào (docx.paragraphText / xlsx.cellValue / pptx.shapeText) được bật; cập nhật `platform/mobile/save-gate.json`. Lúc đó cần dựng đường ghi native qua engine (NEXT ACTION) — nên là phiếu riêng có plan gate.
3. **Office for Mac oracle:** vẫn BLOCKED (không quyền Automation). Phiếu này dùng kiểm cấu trúc (unzip -t + parse XML) thay thế; nếu chủ cấp Automation sau, chạy lại đối chiếu Office thật.

## DEPENDENCIES/BLOCKERS
Không thêm third-party dependency. Không mạng lúc chạy. Office-Mac oracle BLOCKED (ghi rõ). Không push, không --force, không reset --hard, không xóa nhánh.

## CORE PATCH ID (if any)
None (không sửa LibreOffice Core, không sửa OOXMLKit Sources/).

## NEXT ACTION
Review rồi gộp `mobile/ios-cl-2211` vào `platform/mobile`. Phase 2 (phiếu riêng, plan gate): vỏ cảm ứng/VoiceOver; khi chủ mở cổng lưu → dựng đường ghi native (engine `exportBytes`/`*.save` của đúng handle cho loại sửa đã qua Q77B, ghi nguyên tử, cập nhật save-gate.json) + bật XCUITest kiểm Save thật + đối chiếu Office. Không push từ phiếu này.
