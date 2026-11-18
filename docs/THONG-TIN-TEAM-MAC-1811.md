# Thông tin cho team macOS — 18/11/2026

Lấy mã ở nhánh **`vn-main`** của kho `hieupt91-sketch/3t-office`, HEAD hôm nay là **`1dbfc387`**.
Đọc tiếp sau `THONG-TIN-TEAM-MAC-1910.md`.

Hôm nay Windows đẩy 8 commit. Phần lớn là **mã dùng chung**, nên máy Mac lấy về là có ngay —
nhưng có ba chỗ **phải kiểm lại trên macOS** vì Windows không kiểm hộ được.

## 1. Những gì đã vào `vn-main`

| Commit | Nội dung | Vùng |
|---|---|---|
| `57cd18c2` | Số đo `ooxml-engine` trên Windows thật (28 tệp LAN), `contentBounds` 28/28 khớp | tài liệu |
| `99d3782b` | Xem nhanh Sheet đặt đúng tên tệp lên tab ngay (trước đó ghi "Bảng tính 1.xlsx" suốt lúc nạp) | **dùng chung** |
| `2e9170e5` | Q82C: hoàn tác theo mảnh từ trong Writer + khôi phục Q82 (tốc độ gõ) | **dùng chung** |
| `7c3e28fd` | Sửa `crosscheck_xlsx_save.py` báo sai khi ô đích có định dạng ngày | OOXMLKit (script kiểm) |
| `e482025f` | XV1: xem nhanh hiện đúng định dạng ngày/số, ô gộp, bề rộng cột | **dùng chung** |
| `3e407fd4` | Báo cáo khả thi thay LibreOffice (đo trên 28 tệp khách thật) | tài liệu |
| `b317281d` | Khai giấy phép Swift runtime + ICU; bỏ `MPL-2.0` khỏi `package.json` | **dùng chung** |
| `1dbfc387` | XV2: xem nhanh có màu nền/phông/căn lề, chữ tràn ô, sheet lớn vẽ trước — vá ô gộp sau | **dùng chung** |

`npm test` trên `vn-main`: **3941/3941 PASS, 0 FAIL**. `pytest tests/test_xlsx_preview.py`: 12 passed.

## 2. Ba chỗ team Mac phải tự kiểm — Windows không kiểm hộ được

**a. Lớp chữ tràn ô trong xem nhanh (QtWebEngine).**
`apps/sheet/sheet-quick-view.css` thêm `.vno-sheet-quick-spill`: một `<span>` `position: absolute`
nằm trong `<td>`, rộng đúng bằng vùng ô trống bên cạnh. Trên WebView2 hiển thị đúng. **QtWebEngine
cần nhìn lại bằng ảnh chụp** — nhất là khi ô có `position: relative` và bảng dùng `table-layout`
cố định. Nếu lệch, báo lại chứ đừng sửa CSS riêng cho Mac (luật: mã dùng chung sửa ở `main` trước).

**b. Đường vá ô gộp ở luồng nền.**
`main.py` `_patch_sheet_quick_view_merges` chạy ở thread phụ rồi gọi
`window.evaluate_js("window.__vnoSheetQuickViewApplyMerges?.(…)")`. Trên Windows (pywebview +
WebView2) chạy đúng: đo được `sheet_quick_view_merges_patched: 234,0 ms merges=15` với `lan14`.
**Trên Qt, `evaluate_js` từ thread KHÁC thread giao diện có thể không an toàn** — cần kiểm và nếu
phải đưa về thread chính thì sửa trong `platform/os_services/` chứ không rải điều kiện hệ điều
hành vào `main.py`.

**c. Ngưỡng hoãn quét ô gộp.**
`apps/sheet/xlsx_preview.py` có `_MERGE_INLINE_LIMIT_BYTES = 8 MB`: sheet to hơn thì vẽ trước,
quét `<mergeCells>` sau. Ngưỡng chọn theo số đo trên ổ SSD máy Windows. Máy Mac nếu khác nhiều
thì đo lại và báo — đừng đổi ngầm.

## 3. Giấy phép: phần nào áp cho Mac

`scripts/audit-licenses/components.json` nay khai **Swift runtime (Apache-2.0 kèm Runtime Library
Exception)** và **ICU (giấy phép Unicode)**; toàn văn ở `THIRD-PARTY-NOTICES` mục 15 và 16.
Cổng `node scripts/audit-licenses/check-licenses.mjs` PASS với 19 thành phần, 3 ngoại lệ.

- Bản engine **macOS universal dùng runtime Swift của hệ điều hành**, không gói kèm DLL như
  Windows — nên mục 15 chủ yếu áp cho gói Windows. Nếu bản Mac có nhúng gì thêm thì **báo để khai
  bổ sung**, đừng để sót.
- **Ba DLL CRT Visual C++ KHÔNG được gói kèm** (chi tiết trong `docs/ooxml/ENGINE-PACKAGING.md`).
  Việc này chỉ liên quan Windows.
- `package.json` đổi `"license"` từ `MPL-2.0` sang `UNLICENSED` + `"private": true`. `MPL-2.0` là
  giấy phép của LibreOffice, không phải của sản phẩm; để nguyên là tuyên bố sai rằng sản phẩm
  nguồn mở. Nội dung EULA thật vẫn chờ chủ dự án.
- Hộp thoại Giới thiệu trước ghi LibreOffice "7.6+" trong khi bản đóng gói thật là **26.2.6.3**.
  Đã sửa ở `platform/about/about-dialog.js` và `main.py`. **Bản Mac kiểm giúp số phiên bản
  LibreOffice đang đóng gói trên macOS có đúng 26.2 không**, nếu khác thì nó đang hiện sai.

## 4. Ký số — phần Mac cần chuẩn bị trước

Rà ngày 18/11:

- Dịch vụ ký trên mây của Microsoft (Trusted Signing / Artifact Signing) **không dùng được**: chỉ
  nhận pháp nhân Mỹ/Canada, đòi lịch sử thuế từ 3 năm. Bỏ hướng này.
- macOS: đăng ký **Apple Developer Program kiểu tổ chức cần mã D-U-N-S**, tên pháp nhân phải khớp
  bản ghi D&B, và Apple **không nhận tên thương mại/viết tắt**. Mã D-U-N-S miễn phí nhưng mất vài
  ngày đến vài tuần — nếu bản Mac định phát hành thì **xin mã này sớm**, vì nó là đường găng.
  Đăng ký kiểu cá nhân thì nhanh hơn nhưng tên cá nhân hiện ra thay cho tên công ty.
- Chủ dự án quyết tên pháp nhân đứng trên chứng thư; chưa mua gì.

## 5. Phát hiện ảnh hưởng tới cả hai nền tảng: engine KHÔNG tính công thức

Chi tiết `docs/ooxml/KHA-THI-THAY-LIBREOFFICE-1811.md`, đã báo ở issue #11.

`FormulaEngine.recalculate()` có thật (169 hàm), nhưng **giao thức stdio không có lệnh nào gọi
tới nó**: ô công thức không có `<v>` đệm sẵn đọc ra **rỗng**. Trên 28 tệp khách thật chỉ 0,02% ô
thiếu `<v>` — nhưng **toàn bộ nằm ở một tệp do công cụ khác sinh ra (`lan23`), và tệp đó thiếu
100%**: engine trả rỗng 25/25 ô công thức.

⇒ Chừng nào chưa có lệnh tính lại, **giao diện (cả Windows lẫn Mac) không thể bỏ LibreOffice** cho
nhóm tệp sinh bởi phần mềm kế toán/POI/PHPExcel. Mở/đọc/bố cục/lưu thì đã đạt.

## 6. Việc Mac nên làm sau khi lấy bản này

1. `npm test` trên macOS (mốc Windows: 3941/3941 PASS).
2. Mở `lan06`, `lan14`, `lan01` bằng app Mac, **chụp ảnh màn hình đầu và tự nhìn**: ô gộp, màu nền,
   chữ tràn, bề rộng cột. Script Windows dùng: `tests/live/cdp/claude-sheet-shots-batch.desktop.mjs`
   (chạy qua CDP, không điều khiển hệ điều hành).
3. Báo lại mục 2a/2b nếu QtWebEngine khác.
4. Nếu định phát hành bản Mac: xin mã D-U-N-S ngay, đừng chờ tới lúc đóng gói.
