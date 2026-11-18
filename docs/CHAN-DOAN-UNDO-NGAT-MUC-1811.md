# Vì sao 7 lệnh ngắt mục / ngắt cột bị ma trận hoàn tác chấm FAIL (18/11/2026)

Bảy lệnh: `writer.break.column`, `writer.section.nextPage`, `writer.section.evenPage`,
`writer.section.oddPage`, `writer.section.delete`, `writer.mailings.envelopes`,
`writer.mailings.labels`. Ma trận đầy đủ chấm **123 PASS / 7 FAIL / 127 bỏ qua** trên 257
lệnh, số này **không đổi** giữa nhánh Q82C và `vn-main` đã gộp — tức không phải lỗi mới.

Lý do ma trận ghi: *"Redo (Ctrl+Y) không tái lập lại trạng thái sau khi áp dụng"*.

## Đã dựng bài thử riêng (`tests/live/cdp/claude-undo-pagebreak-probe.desktop.mjs`)

Chạy đúng trình tự của ma trận: gõ chữ thật → đặt con trỏ → `clearUndoRedo` → gọi lệnh qua
`CommandBus` → Ctrl+Z thật → Ctrl+Y thật, rồi so **đúng những trường mà ma trận so**
(không chỉ HTML).

**Lần chạy FAIL tái hiện được:**

| | sau khi áp dụng | sau Redo |
|---|---|---|
| HTML | 725 ký tự | 725 ký tự (**khớp**) |
| Con trỏ | `offset=136` | **`offset=0`** |
| Mục đang chọn | `section-2` | **`section-1`** |

Nội dung khôi phục đúng. Cái sai là **con trỏ nhảy về đầu tài liệu**, và vì
`getActiveSectionId()` suy ra mục từ vị trí con trỏ nên "mục đang chọn" sai theo.

**Hậu quả người dùng thật:** sau Ctrl+Z rồi Ctrl+Y trên một dấu ngắt mục, con trỏ không ở
chỗ cũ, và mọi thay đổi Thiết lập trang (lề, hướng giấy, đầu/chân trang) sau đó sẽ áp vào
**nhầm mục**.

## Nhưng đây là một CUỘC ĐUA, không phải sai logic cố định

Thêm **một lệnh đọc trạng thái (~20 ms)** vào giữa bước áp dụng và bước Ctrl+Z thì bài thử
**chuyển sang ĐẠT**: con trỏ về đúng `offset=136`, mục đúng `section-2`, mọi trường khớp.

Dữ liệu trong ảnh chụp hoàn tác là ĐÚNG — đọc thẳng ra được
`_lastSnapshot.selection = {start: 136, end: 136}`. Nghĩa là dấu con trỏ đã được ghi đúng;
vấn đề nằm ở **thời điểm** ảnh chụp "sau khi áp dụng" sẵn sàng so với lúc người dùng bấm
Ctrl+Z. Bấm quá sớm thì nhánh làm lại nhận ảnh chụp chưa kịp cập nhật dấu con trỏ.

Máy móc liên quan (đã đọc, không đoán):
- `insertSectionBreak()` đặt `activeSectionId = id` **trước** `recordSnapshot()`, nên thứ tự
  trong lệnh là đúng.
- `_createSnapshot()` có lưu `activeSectionId`, `sectionPageSetups`, `sectionSequence` và
  `selection`.
- `_restoreSnapshot()` có khôi phục lại cả ba.
- `syncActiveSection()` bị chặn khi `_isUndoingRedoing` đang bật, nhưng chạy lại ngay sau đó
  theo sự kiện đổi vùng chọn — và nó lấy mục **theo con trỏ**, nên con trỏ sai là mục sai.

## Việc cần làm (chưa làm, cố ý)

1. Tìm chỗ ảnh chụp "sau khi áp dụng" được ghi trễ và làm cho nó **chốt xong trước khi lệnh
   trả về**, thay vì chờ nhịp sau. Các lệnh ngắt mục/ngắt cột đều gọi `_applyPageSetup()` +
   `_applyColumns()` (dựng lại DOM) nên dễ rơi vào khe này hơn lệnh khác — khớp với việc
   `writer.section.continuous` (không dựng lại trang) thì ĐẠT.
2. Phòng thủ thêm ở `_restoreSnapshot()`: nếu khôi phục dấu con trỏ thất bại thì **vẫn giữ
   `activeSectionId` theo ảnh chụp**, đừng để `syncActiveSection()` tính lại từ con trỏ sai.
3. Sau khi sửa, chạy lại ma trận đầy đủ và kỳ vọng 130/130.

## Ghi chú về bộ kiểm

`writer-undo-matrix-full.desktop.mjs` trước đây **ghi đè** báo cáo
`docs/AUDIT-DOC-UNDO-FULL-1610.md` mỗi lần chạy, tức xóa mất bản ghi lịch sử và làm người
đọc tưởng số cũ đã đổi. Nay nó ghi theo ngày chạy (`AUDIT-DOC-UNDO-FULL-<ddMM>.md`), đổi
được bằng biến `UNDO_MATRIX_REPORT`.
