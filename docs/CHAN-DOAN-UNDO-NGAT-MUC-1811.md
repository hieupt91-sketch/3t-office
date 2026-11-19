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

## Bổ sung 19/11 — ĐÃ BIẾT CHÍNH XÁC TRƯỜNG NÀO LỆCH: `footerHtml`

Thay vì dựng thêm bài thử song song, tôi sửa chính bộ ma trận để nó **nói ra trường nào
lệch** (`truongLech()` trong `writer-undo-matrix-full.desktop.mjs`). Chạy lại:

> Redo (Ctrl+Y) không tái lập lại trạng thái sau khi áp dụng — **lệch ở: `footerHtml`**

Cả **sáu** lệnh hỏng redo (`break.column`, `section.nextPage`, `section.evenPage`,
`section.oddPage`, `mailings.envelopes`, `mailings.labels`) đều lệch ở **đúng một trường
duy nhất là chân trang**. Nội dung thân bài, thiết lập trang, cột, mục — tất cả khớp.

Nghĩa là: **Ctrl+Y dựng lại nội dung đúng, nhưng chân trang thì sai.** Người dùng thấy:
làm lại một dấu ngắt mục xong, chân trang nhảy sang của mục khác.

Lệnh thứ bảy (`section.delete`) hỏng ở nhánh KHÁC: Undo không khôi phục được trạng thái
ban đầu — việc riêng, không chung nguyên nhân.

### Hai bản sửa đã thử và BỊ BÁC

1. Giữ con trỏ khi dàn trang + ghi ảnh chụp sau khi `_applyPageSetup()` (nhánh
   `claude/undo-con-tro-ngat-muc`): bài thử cô lập chuyển sang ĐẠT, **ma trận không đổi**.
2. Đặt lại `headerHtml`/`footerHtml` lần cuối ở cuối `_restoreSnapshot()`: **ma trận vẫn
   lệch ở `footerHtml`** — tức có thứ gì đó ghi đè chân trang SAU khi `_restoreSnapshot`
   trả về. Nghi phạm còn lại: `syncActiveSection()` chạy theo sự kiện đổi vùng chọn ngay
   sau đó — nó ghi chân trang hiện tại vào bản ghi của mục cũ rồi vẽ chân trang của mục
   mới. Cả hai bản sửa đều KHÔNG gộp vào bản phát hành.

### Bài thử của tôi chưa tái hiện được, ghi lại để người sau khỏi mất công

`claude-undo-pagebreak-probe.desktop.mjs` đã thử: gõ chữ / để tài liệu rỗng (`RONG=1`),
đặt sẵn đầu–chân trang (`CHANTRANG=1`), lặp lệnh 5 lần cho trạng thái tích tụ, dùng phím
thật thay vì gọi hàm. **Tất cả đều ĐẠT.** Ngữ cảnh ma trận còn khác ở chỗ nào đó chưa tìm
ra — nhiều khả năng nằm ở 210 lệnh chạy trước đó trong cùng một phiên.

**Hướng tiếp theo nên đi:** cho ma trận in luôn NỘI DUNG chân trang trước/sau (cắt ngắn),
sẽ thấy ngay nó nhảy sang chân trang của mục nào — rẻ hơn nhiều so với dựng lại ngữ cảnh.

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
