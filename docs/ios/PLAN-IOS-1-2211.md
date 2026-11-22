# KẾ HOẠCH IOS-1 (22/11/2026) — Đưa VNOfficeMobile lên vn-main, hoàn tất Phase 1 theo cổng lưu

Nhánh `mobile/ios-cl-2211` (từ `origin/vn-main` `0057a83d`), worktree `/Volumes/Data/Worktrees/mobile-ios-cl-2211`.
Phiếu gốc: `lead/parity-2410:docs/lead/IOS-1-CODEX.md`; quyết định chủ: `docs/sync/INBOX-MAC.md` #15, #16.

## 1. Mục tiêu
App iOS/iPadOS `VNOfficeMobile` chạy trên iPhone 17 + iPad Pro 13-inch (M5) Simulator với UI dùng chung HIỆN TẠI
của vn-main (đóng gói lúc build), engine OOXMLKit của vn-main trong tiến trình, ngoại tuyến 100 %.
Luồng Phase 1: Mở → Xem → Sửa → Lưu → Đóng → Mở lại, **tuân thủ cổng lưu của chủ**.

## 2. Trạng thái cổng (đã kiểm trên vn-main 0057a83d, 22/11)
| Cổng | Bằng chứng tìm được | Trạng thái |
|---|---|---|
| Q77B (sửa qua API công khai → Word/PowerPoint/Excel 2016 + LibreOffice đọc lại khớp, không hỏi sửa tệp) | Chỉ có yêu cầu ở INBOX-MAC #16/#17 và DIRECTIVE-MUSE-LOP-RIENG-0511 §luồng O; không có báo cáo, test hay commit nào ghi Q77B PASS. Q77 (Windows) chỉ chứng minh pass-through (mọi part giống byte). | **CHƯA ĐẠT (không có PASS)** |
| M2b (100k dòng mở+truy cập+sửa+lưu đỉnh < 300 MB, release) | `docs/ios/M2B-PLAN-0611.md`: A1+A2 xong (PR #20, `e4aa5433`), giai đoạn B chưa làm; `save(to:)` 722 MB. SheetPatcher (`LIBRARY-CHANGELOG` 11–12/11) đo 148 MB cho mở+sửa 1 ô+lưu trên Linux x86, nhưng chưa có ai tuyên bố cổng M2b PASS theo tiêu chí #15 (sửa+lưu ≤ 5,8 s, toàn suite, Windows đo lại). | **CHƯA ĐẠT (không có PASS)** |

Hệ quả bắt buộc (#16): app iOS **KHÔNG ghi thay đổi vào tệp** cho bất kỳ loại sửa nào. Mọi định dạng ở chế độ
**CHỈ XEM** (được thử sửa trong phiên nhưng Lưu bị từ chối, có thông báo tiếng Việt rõ ràng; tệp gốc giữ nguyên từng byte).
Cổng được ghi tại một chỗ (`platform/mobile/save-gate.json`) và kiểm ở CẢ hai lớp (JS host + native Swift).
Đường lưu engine (op → exportBytes → ghi nguyên tử) được dựng sẵn và chỉ chạy trong test trên bản sao tạm, để khi chủ
mở cổng chỉ cần đổi cấu hình + thêm loại sửa đã qua Q77B.

## 3. Đường dẫn chuyển từ `origin/claude/ooxml-offline-ios-library-fqqyj0` (không merge/rebase)
- `ports/ios/VNOfficeMobile/**` (Xcode project, SwiftUI app, `embed-web-app.sh`, `MobileWebApp.css`) — chuyển theo đường dẫn rồi sửa.
- `platform/mobile/mobile-document-adapter.js` — thay bằng host mới (mục 4), không giữ bản cũ.
- KHÔNG chuyển: `ports/ios/OOXMLKit/**` (giữ bản vn-main mới hơn), `.github/workflows/ios-ooxmlkit.yml` (vn-main đã có CI riêng
  cho OOXMLKit; không đổi CI trong phiếu này), `docs/ios/*` cũ đã có bản vn-main.
- Tệp dùng chung nhánh cũ sửa: `platform/bootstrap.js` (rẽ nhánh `__VNO_MOBILE_NATIVE__`) → KHÔNG áp lại; thay bằng điểm mở rộng
  capability ở UnoBridge (mục 4). `AGENTS.md` §13, `docs/SPEC-MOBILE.md` §10 → chỉ thêm 1 mục ngắn trỏ tới tài liệu iOS mới
  (SPEC-MOBILE), AGENTS.md không đổi. `09-templates/AGENT-HANDOFF.md` → không đổi (dùng mẫu của vn-main).

## 4. Thiết kế
```
SwiftUI (danh sách tài liệu + Mở từ Tệp + Trợ giúp)  ── ports/ios/VNOfficeMobile
   └─ WKWebView vno://app/index.html?app=<kind>&singleApp=1&openFile=1   (UI dùng chung, đóng gói lúc build)
        ├─ window.__VNO_DOCUMENT_HOST__  ← platform/mobile/mobile-document-host.js (cài lúc documentStart)
        │     open_document_dialog / save_* / engine_status … (cùng hợp đồng desktopApi mà UnoBridge đã dùng)
        │     OOXML → mô hình UI: DOCX→HTML (doc.read), XLSX→FODS tối thiểu (sheet.readRows), PPTX→FODP tối thiểu (slide.read)
        │     Lưu: kiểm save-gate → đóng thì trả lỗi tiếng Việt "chế độ chỉ xem"
        ├─ messageHandlers.ooxml        → OOXMLWebViewBridge (OOXMLKit vn-main, không sửa Sources/)
        └─ messageHandlers.mobileFiles  → Swift: đọc tệp đã chọn / Files picker / ghi (bị cổng chặn)
```
- **Thay đổi dùng chung duy nhất:** `adapters/libreoffice/common/uno-bridge.js` `init()` nhận `globalThis.__VNO_DOCUMENT_HOST__`
  (một đối tượng do host gốc cung cấp, cùng hợp đồng phương thức như `window.pywebview.api`) làm `desktopApi` trước khi chờ pywebview.
  Theo capability (có host thì dùng), không rẽ nhánh theo tên hệ điều hành; desktop không có biến này → hành vi giữ nguyên.
- Trợ giúp: `platform/mobile/mobile-help.json` (một nguồn) → host JS đăng ký vào `registerHelpEntries()` (tab Trợ giúp/F1 của UI) và
  màn hình Trợ giúp SwiftUI đọc cùng tệp.
- Đóng gói UI: `embed-web-app.sh` chép `index.html apps adapters platform branding` từ cây làm việc vào `WebApp/` của gói lúc build
  (bỏ `*.py`, `__pycache__`), không commit bản sao.

## 5. Rủi ro
- UI desktop rộng trên iPhone: dùng lớp CSS cảm ứng của nhánh cũ; kiểm bằng ảnh chụp, lỗi bố cục ghi lại cho Phase 2.
- Chuyển OOXML → HTML/FODS/FODP tối thiểu mất định dạng (chỉ chữ, đậm/nghiêng, bảng chữ; giá trị ô; chữ shape). Chấp nhận cho
  Phase 1 CHỈ XEM, ghi rõ trong Trợ giúp + handoff.
- Đĩa ~7,5 GB, RAM 8 GB: một derivedData ở scratchpad, mọi bước nặng qua heavy-lock, xóa derivedData khi xong.
- Tệp lớn: XLSX đọc `sheet.readRows` giới hạn 2.000 hàng/sheet ở Phase 1 (ghi trong thông báo).

## 6. Kiểm thử
- `swift test` OOXMLKit (số bài phải giữ như baseline vn-main).
- `npm test` baseline trước khi sửa và sau khi sửa (không giảm) + unit test mới cho bộ chuyển đổi/cổng (`tests/unit/mobile-*.test.js`).
- `node scripts/audit-0610/i18n_parity.mjs` 0/0.
- `xcodebuild build` iPhone 17 + iPad Pro 13-inch (M5); `xcodebuild test`: target `VNOfficeMobileTests` (engine round-trip trên bản sao
  tạm + cổng chặn ghi) và `VNOfficeMobileUITests` (XCUITest Phase 1: mở 3 định dạng, sửa, Lưu → thông báo chỉ xem, đóng, mở lại thấy
  bản gốc, tệp không đổi byte) trên cả hai simulator.
- Ảnh `xcrun simctl io <udid> screenshot` → `docs/ios/evidence/ios-1-2211/` (< 3 MB); kiểm cấu trúc tệp (unzip -t, parse XML).

## 7. Rollback
Mọi thay đổi trên nhánh riêng, commit nhỏ. Gỡ: revert commit; thay đổi dùng chung chỉ là 1 khối trong `uno-bridge.js` (desktop
không đặt `__VNO_DOCUMENT_HOST__` nên revert không ảnh hưởng desktop).
