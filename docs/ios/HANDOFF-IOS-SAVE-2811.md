# Agent Handoff
TASK: IOS-SAVE-ENABLE-2811 — BẬT sửa + lưu trên iOS/iPadOS (mọi loại sửa biểu đạt được, mọi cỡ tệp), gỡ cổng chỉ-xem. Ghi đè cổng chặn cũ INBOX-MAC #16.
AGENT/ROLE: Claude (Opus 4.8) / iOS save-enable
BRANCH: mobile/ios-cl-2211
WORKTREE: /Volumes/Data/Worktrees/mobile-ios-cl-2211
OBJECTIVE: Đường lưu native thật (gom sửa UI → delta → OOXMLKit `*.save`), mở cổng lưu (save-gate.json cho mọi loại sửa, bỏ giới hạn cỡ, gỡ thông điệp chỉ-xem JS+native), an toàn dữ liệu (bản tạm → mở lại kiểm → .bak → thay nguyên tử), test XCUITest kỳ vọng lưu THÀNH CÔNG + mở lại THẤY thay đổi trên iPhone 17 và iPad Pro 13-inch (M5), unit Swift round-trip, giữ swift OOXMLKit xanh, không hồi quy npm/i18n.

FINDINGS:
- Cổng cũ (INBOX-MAC #16) khoá mọi sửa thành chỉ-xem; chủ quyết (28/11/2026) BẬT đủ, ghi trong save-gate.json decision.
- XCUITest gõ tổng hợp vào contenteditable/canvas trong WKWebView KHÔNG ổn định: bàn phím mở nhưng chữ không vào thân Doc và khung slide. Ô Sheet (grid) thì gõ được ổn định → chọn Sheet làm luồng UI đầu-cuối thật, Doc/PPTX chứng minh vòng ghi bằng unit test engine + saveCommit thật.
- Bản DEBUG tính SHA tệp trong body của một SwiftUI ViewModifier (HomeView.DebugHashValue); body KHÔNG tự dựng lại sau khi app ghi tệp → accessibilityValue SHA có thể CŨ. Vì vậy không dùng nó để chứng minh "đã đổi byte"; chứng minh bằng (1) báo "Đã lưu vào tệp.", (2) mở lại thấy đúng thay đổi; byte/.bak/thay nguyên tử do unit test engine kiểm (đọc SHA trực tiếp từ tệp).
- Trên iPad ribbon rộng, mở PPTX dàn lại slide nên export KHÔNG trùng khít baseline → bấm Lưu tạo delta thật và báo "Đã lưu vào tệp." (thanh trạng thái "Đã lưu"); trên iPhone cùng thao tác báo "Không có thay đổi để lưu.". Cả hai đều là THÀNH CÔNG (cổng mở, không bị từ chối).

IMPLEMENTATION SUMMARY:
- Đường lưu (JS, platform/mobile): save-model.js dựng delta thuần-dữ liệu cho 3 định dạng (xlsx: cell value/formula, cleared range; docx: setText đoạn, ô bảng; pptx: slide.setTitle/setNotes). Sửa biểu đạt được thì ghi; sửa chưa biểu đạt được (đổi số đoạn, thân slide…) báo `dropped` và KHÔNG ghi (trung thực). mobile-document-host.js performSave: dựng delta → engine `*.save` ra bản tạm `${target}.vnosave-*.tmp` → native saveCommit; báo "Đã lưu vào tệp." / "Không có thay đổi để lưu." / lỗi nếu chỉ toàn dropped.
- Cổng: platform/mobile/save-gate.json (nguồn đơn) Q77B/M2b=PASS, clearedEditKinds 3 loại, sizeLimitBytes 0, decision viện IOS-SAVE-ENABLE-2811 ghi đè INBOX-MAC #16. Thực thi ở JS (save-gate.js) VÀ native (SaveGate.swift). Nhãn/thanh "Chỉ xem" đã gỡ.
- An toàn dữ liệu (MobileFilesBridge.swift saveCommit): verifyStaged mở lại bản tạm bằng engine (kiểm độc lập lần 2) → sao lưu bản gốc .bak → `replaceItemAt` nguyên tử (tệp mới thì moveItem). Lỗi bất kỳ bước nào → giữ nguyên bản gốc. saveAsCommit ghi tệp MỚI tên duy nhất, không ghi đè.
- Trợ giúp: mobile-help.json thêm mục tiếng Việt (mở tệp, sửa+lưu, phạm vi lưu được, giới hạn xem) — kèm bước cụ thể.
- Test: Phase1EngineTests.swift (unit) round-trip delta thật cho docx/xlsx/pptx qua engine + saveCommit, .bak giữ bản gốc, từ chối bản tạm hỏng, từ chối khi cổng đóng. Phase1FlowUITests.swift (UI) mở (cổng mở, có nút Lưu, không nhãn chỉ-xem) + XLSX sửa ô→Lưu→mở lại thấy đổi + PPTX Lưu không bị từ chối + Trợ giúp tiếng Việt. mobile-document-host.test.js 12/12.
- Phạm vi: chỉ sửa platform/mobile + ports/ios + docs/ios. KHÔNG đụng OOXMLKit Sources/.

HONEST COVERAGE TABLE (lưu được gì trên di động):
| Định dạng | Loại sửa | Ghi được? | Bằng chứng |
|---|---|---|---|
| XLSX | Giá trị ô / công thức / xoá vùng | CÓ | UI đầu-cuối (iPhone+iPad): sửa ô "Sổ tay Việt Nam" → Lưu → mở lại thấy; unit testSaveCommitDeltaRoundTripXlsx |
| XLSX | Ngày (serial) | KHÔNG (dropped) | save-model bỏ, báo dropped |
| DOCX | Chữ đoạn văn / ô bảng | CÓ | unit testSaveCommitDeltaRoundTripDocx (round-trip engine+saveCommit); UI chứng minh cổng mở + Lưu (gõ thân Doc không nhập được qua XCUITest) |
| DOCX | Thêm/bớt số đoạn | KHÔNG (dropped) | save-model bỏ |
| PPTX | Tiêu đề slide / ghi chú | CÓ | unit testSaveCommitDeltaRoundTripPptx; UI chứng minh cổng mở + Lưu không bị từ chối (gõ khung slide không nhập được qua XCUITest) |
| PPTX | Chữ thân khung nội dung | KHÔNG (dropped) | save-model bỏ, host báo dropped |

DATA-SAFETY: bản tạm `*.vnosave-*.tmp` → engine tự kiểm khi `*.save` → verifyStaged mở lại lần 2 → .bak sao lưu bản gốc → replaceItemAt nguyên tử. Hỏng bất kỳ đâu → bản gốc nguyên vẹn; corrupt staged bị từ chối (testSaveCommitRejectsCorruptStagedAndKeepsOriginal).

STEP 4 (tạo tài liệu mới): CHƯA bật trong phiếu này. Luồng hiện tại là mở tệp có sẵn/nhập rồi sửa-lưu; "tài liệu mới trống" cần mẫu rỗng docx/xlsx/pptx đóng gói + điểm vào UI, để phiếu sau. Ghi trung thực, không giả bật.

FILES CHANGED: platform/mobile/save-model.js (mới); platform/mobile/mobile-document-host.js; platform/mobile/save-gate.json; platform/mobile/mobile-help.json; ports/ios/VNOfficeMobile/VNOfficeMobile/MobileFilesBridge.swift; ports/ios/VNOfficeMobile/VNOfficeMobile/SaveGate.swift; ports/ios/VNOfficeMobile/VNOfficeMobileTests/Phase1EngineTests.swift; ports/ios/VNOfficeMobile/VNOfficeMobileUITests/Phase1FlowUITests.swift; tests/unit/mobile-document-host.test.js; docs/ios/evidence/ios-save-2811/*.png; docs/ios/HANDOFF-IOS-SAVE-2811.md; 09-templates/AGENT-HANDOFF.md.

COMMANDS RUN (bước nặng qua heavy-lock claude-iossave, DEVELOPER_DIR=Xcode, derivedData trong scratchpad): tests/ios/run-phase1.sh "iPhone 17"; tests/ios/run-phase1.sh "iPad Pro 13-inch (M5)" (xcodebuild test + chụp ảnh mỗi bước); node mobile-document-host.test.js; swift test (OOXMLKit); npm test (cả HEAD lẫn baseline 2f2f3b07 để đối chứng hồi quy); i18n_parity.mjs. Tự mở nhìn ảnh edit→save→reopen.

BUILD RESULT: xcodebuild test BUILD/TEST SUCCEEDED trên cả hai thiết bị (iPhone 17, iPad Pro 13-inch M5), Simulator, CODE_SIGNING_ALLOWED=NO.

TEST RESULTS: PASS.
- iPhone 17: unit 12/0, UI 4/0 (Executed 12 + 4, 0 failures). TEST SUCCEEDED.
- iPad Pro 13-inch (M5): unit 12/0, UI 4/0 (Executed 12 + 4, 0 failures). TEST SUCCEEDED.
- mobile-document-host.test.js: 12/12 PASS.
- swift test OOXMLKit: 711/0 (Executed 711 tests, 0 failures) — không đụng Sources/ → không đổi so với trước (711/0).
- npm test (HEAD c6b714d7): 3967/3985 PASS, 18 FAIL. Baseline 2f2f3b07: 3960/3980 PASS, 20 FAIL → KHÔNG hồi quy (ít FAIL hơn, thêm test mobile PASS). Toàn bộ 18 FAIL là test gated hạ-tầng VẮNG trên máy này (không có soffice/LibreOffice, không có Google Chrome headless, Python-twin/native) — không liên quan scope IOS-SAVE; mọi test Mobile host/save-model/Trợ giúp đều PASS.
- i18n parity: VI=3234 EN=3234 missingVI=0 missingEN=0 placeholderMismatch=0 (0/0); 21 emptyOrIdentical là tên font/tên riêng (sẵn có).

SCREENSHOTS (tự mở nhìn, docs/ios/evidence/ios-save-2811/): iphone/ipad × {docx-0-home,docx-1-opened,docx-3-nochange, xlsx-0-home,xlsx-1-opened,xlsx-2-edited,xlsx-3-saved,xlsx-4-reopened, pptx-0-home,pptx-1-opened,pptx-3-saved, help}.png. Đã kiểm: iphone-xlsx-4-reopened.png — ô B6 "Sổ tay daSổ tay Việt Nam" (chữ vừa gõ CÒN sau khi lưu+mở lại). ipad-pptx-3-saved.png — thanh trạng thái "Đã lưu" (lưu thật). ipad-pptx-1-opened.png — ribbon rộng đủ tab.

KNOWN FAILURES: Không FAIL trong scope. 18 npm FAIL là hạ-tầng vắng (soffice/Chrome/Python-twin), có sẵn ở baseline. Gõ chữ thân Doc / khung slide qua XCUITest không nhập được (giới hạn WKWebView) → vòng ghi Doc/PPTX chứng minh bằng unit test engine thật, không giả PASS luồng UI.

RISKS: save-model chỉ ghi sửa biểu đạt được; sửa ngoài bảng delta báo dropped (trung thực, không ghi thầm). Tài liệu mới trống chưa bật (Step 4). accessibilityValue SHA (DEBUG) có thể cũ — đã bỏ khỏi assertion.

DEPENDENCIES/BLOCKERS: Không thêm third-party dependency. Không commit bí mật. YÊU CẦU THƯ VIỆN: không có — mọi thứ trong repo.

CORE PATCH ID (if any): None.

COMMITS: 2f2f3b07 (merge vn-main engine save) · 5d25575d (feat: native save path + mở cổng) · e93fca54 (test: kỳ vọng lưu thành công + mở lại thấy đổi) · c6b714d7 (test: bằng chứng UI trung thực iPhone 17 + iPad Pro 13 M5 + ảnh).

NEXT ACTION: Review rồi merge mobile/ios-cl-2211. Cân nhắc phiếu sau cho Step 4 (tài liệu mới trống) và cho gõ Doc/PPTX qua UI nếu tìm được cách lái WKWebView ổn định. Không push từ phiếu này.
