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

## ĐÃ TÌM RA NGUYÊN NHÂN 19/11 — trường `NUMPAGES` của chân trang, không phải mục

Nghi phạm `syncActiveSection()` ghi ở trên **SAI**. Bằng chứng: cho ma trận in nguyên văn giá
trị `footerHtml` (hàm `truongLech` nay in cả bốn mốc trước/sau/Undo/Redo) rồi dựng bài thử
`tests/live/cdp/claude-undo-footer-numpages-probe.desktop.mjs`. Bài thử tái hiện **7/7 lần,
xác định, trong 1 phút**:

```
LỆCH writer.section.nextPage
   trước lệnh   NUMPAGES=1 | _livePageCount=1 | đang chờ dàn trang=false
   sau áp dụng  NUMPAGES=1 | _livePageCount=1 | đang chờ dàn trang=false
   sau Undo     NUMPAGES=1 | _livePageCount=1 | đang chờ dàn trang=false
   sau Redo     NUMPAGES=2 | _livePageCount=2 | đang chờ dàn trang=false
ĐẠT  writer.section.continuous   (mọi mốc NUMPAGES=1 — lệnh này KHÔNG thêm trang)
```

Chân trang lệch **chỉ ở một chữ số**: trường `<span data-vno-field="NUMPAGES">` trong chân
trang mặc định mà `writer.footer.insert` (lệnh số 216) chèn. Ma trận không bao giờ xoá
`footerDom`, nên từ lệnh 216 trở đi mọi lệnh đều chạy với chân trang có trường này — còn các
lệnh ngắt trang đã kiểm trước đó (`writer.page.break` số 213, `writer.page.blank` số 214) thì
chạy khi chân trang còn rỗng, nên không ai phát hiện.

Ngữ cảnh mà bốn bài thử trước thiếu chính là **chân trang có trường NUMPAGES**, không phải
"210 lệnh chạy trước".

### Stack trace thật của chỗ ghi (bọc setter + `_syncHeaderFooterPageFields`)

Sau khi ÁP DỤNG `writer.section.nextPage`: **không có lần ghi nào** (danh sách rỗng) — tức giá
trị `1` là giá trị CŨ, chưa ai cập nhật dù tài liệu đã thành 2 trang. Sau Ctrl+Y:

```
GAN footerDom.innerHTML            (_isUndoingRedoing = true)
    at WriterAdapter._restoreSnapshot (writer-adapter.js:20742)
    at WriterAdapter.redo            (writer-adapter.js:20606)

GHI NUMPAGES  1 -> 2               (_isUndoingRedoing = false)
    at WriterAdapter._syncHeaderFooterPageFields
    at WriterAdapter._recomputeLivePagination (writer-adapter.js:21133)
    at                                         writer-adapter.js:20834   ← callback debounce
```

Đúng là "có thứ gì đó ghi đè chân trang SAU KHI `_restoreSnapshot` trả về", nhưng kẻ ghi là
**lần dàn trang sống** do chính `_restoreSnapshot()` phát sự kiện `input` (dòng 20814) hẹn ra.

### Vì sao lệch pha

`_recomputeLivePagination()` — nơi duy nhất tính số trang và ghi nó vào trường NUMPAGES — chỉ
được hẹn bởi **sự kiện `input` trên `bodyDom`** (`_paginationInputHandler`, dòng 21438), tức
chỉ khi người dùng GÕ. Lệnh sửa DOM bằng JS (ngắt mục, ngắt cột, phong bì, nhãn) **không phát
`input`**, nên:

- sau khi áp dụng lệnh: chân trang giữ số trang CŨ (lỗi thật người dùng thấy — chèn ngắt mục
  xong, tài liệu 2 trang mà chân trang vẫn ghi "Trang 1 / 1" cho tới khi gõ chữ tiếp theo);
- sau Ctrl+Y: `_restoreSnapshot()` CÓ phát `input` → dàn trang chạy → chân trang thành
  "Trang 1 / 2".

Hai mốc so sánh của ma trận vì thế khác nhau đúng một chữ số.

### Bản sửa (19/11)

1. `recordSnapshot()` hẹn luôn `_schedulePaginationRecompute()` khi thật sự ghi được một bước
   lịch sử — chỗ duy nhất mọi lệnh rời rạc đều đi qua, vẫn gom cụm theo debounce nên không
   thêm lần tính nào cho luồng gõ chữ. Sửa đúng lỗi người dùng thấy: số trang trong đầu/chân
   trang nay cập nhật sau MỌI lệnh, không chỉ sau khi gõ.
2. Hàng rào mock DOM của `_recomputeLivePagination()` được chốt lại: có mock khai báo
   `children`/`querySelectorAll` nhưng phần tử con không có `classList` thật, và timer mới hẹn
   nổ giữa một test khác làm đứng cả `npm test`.
3. Ma trận chụp trạng thái **sau khi dàn trang đã ổn định** (`choDanTrangOnDinh`). Giá trị
   NUMPAGES là giá trị SUY RA, cập nhật theo debounce `max(250, chi_phí_lần_trước × 8)` ms —
   chụp cứng ở mốc 250/300 ms làm hai lần chụp rơi vào hai điểm khác nhau trên cùng đường ổn
   định. Phép so sánh vẫn so đầy đủ mọi trường như trước, chỉ dịch điểm lấy mẫu.

Kết quả ma trận đầy đủ: **123 PASS / 7 FAIL → 129 PASS / 1 FAIL / 127 bỏ qua** (chỉ còn
`writer.section.delete`, hỏng ở nhánh Undo — việc riêng). `npm test`: 3946/3946 PASS, 0 FAIL.

## 20/11 — FAIL cuối cùng `writer.section.delete`: lỗi PHÉP ĐO, app đúng

Ma trận ghi *"Undo (Ctrl+Z) không khôi phục trạng thái ban đầu"*. Lần này nhánh Undo cũng được
cho in nguyên văn trường lệch (trước chỉ nhánh Redo có). Số liệu thật từ ma trận:

| mốc | `NUMPAGES` trên chân trang |
|---|---|
| trước lệnh | **1** |
| sau khi áp dụng | 1 |
| **sau Undo** | **2** ← bị chấm là lệch |
| sau Redo | 1 |

Nguyên văn hai chuỗi:

```
trước lệnh: "<p style=\"text-align: center; font-size: 10pt; margin: 0;\">Trang
             <span data-vno-field=\"PAGE\">1</span> / <span data-vno-field=\"NUMPAGES\">1</span></p>"
sau Undo  : "<p style=\"text-align: center; font-size: 10pt; margin: 0;\">Trang
             <span data-vno-field=\"PAGE\">1</span> / <span data-vno-field=\"NUMPAGES\">2</span></p>"
```

**"sau Undo" mới là ĐÚNG, "trước lệnh" là SAI.** Tài liệu mẫu của lệnh này có một dấu ngắt mục
`nextPage` nên thật sự **2 trang**, chân trang phải ghi "Trang 1 / 2".

### Vì sao trạng thái tham chiếu sai — đúng dòng nào

`SPECIAL_SETUP["writer.section.delete"]` dựng tài liệu rồi nhánh `setup.initialHtml` chạy:

```js
body.innerHTML = <initialHtml>;        // gán thẳng DOM
adapter.sectionPageSetups = { ... };   // đặt tay model mục
adapter.activeSectionId = "section-2";
adapter._applyColumns?.();             // gọi thẳng hàm nội bộ
adapter.clearUndoRedo();
```

Không dòng nào là một LỆNH: không có `recordSnapshot()`, không có sự kiện `input`, nên
`_recomputeLivePagination()` không bao giờ chạy cho tài liệu vừa dựng. Số trang và trường
`NUMPAGES` giữ nguyên giá trị của tài liệu thuộc **lệnh trước đó** (1 trang).

Ứng dụng thật không bao giờ ở trạng thái này: khi nạp tài liệu, adapter gọi
`_recomputeLivePagination()` ngay trong luồng khởi tạo. Đây là trạng thái **người dùng không
tạo ra được**.

### Người dùng thật có thấy lỗi không? KHÔNG — đã kiểm bằng mắt

`tests/live/cdp/claude-section-delete-user-flow.desktop.mjs` đi đúng luồng người dùng, không
dùng lối tắt nào của bộ kiểm (không gán `innerHTML`, không đặt tay model, không
`clearUndoRedo`), toàn bộ bằng click chuột thật qua CDP:

> gõ chữ → tab **Chèn** ▸ nút "Chân trang" → tab **Bố cục** ▸ "Ngắt" ▸ "Ngắt mục — Trang kế
> tiếp" → tab **Bố cục** ▸ "Tùy chọn mục" ▸ "Xóa ngắt mục" → **Ctrl+Z thật**

```
TRƯỚC KHI XOÁ: 2 trang | NUMPAGES = 2     (ảnh: thanh trạng thái "Trang 2 / 2")
SAU KHI XOÁ  : 1 trang | NUMPAGES = 1     (ảnh: "Trang 1 / 1")
SAU CTRL+Z   : 2 trang | NUMPAGES = 2     (ảnh: "Trang 2 / 2")
→ KHỚP TOÀN BỘ 13/13 trường. Ctrl+Y cũng KHỚP TOÀN BỘ 13/13.
```

Ảnh chụp từng bước đã xem bằng mắt: tài liệu trở về đúng hai trang như trước khi xoá,
`activeSectionId` cũng về đúng `section-2`. **Undo không hỏng.**

### Bản sửa

Chỉ sửa **điều kiện đầu vào** của phép thử: sau khi dựng tài liệu mẫu, ma trận làm đúng việc
ứng dụng làm khi mở tài liệu — gọi `_recomputeLivePagination()` — rồi mới `clearUndoRedo()`.
`isStateEqual()` và `truongLech()` **giữ nguyên**, vẫn so đủ 13 trường. Nhánh Undo nay cũng in
nguyên văn trường lệch như nhánh Redo.

Kết quả: **129 PASS / 1 FAIL → 130 PASS / 0 FAIL / 127 bỏ qua.**

## Việc cần làm (chưa làm, cố ý)

1. ~~Tìm chỗ ảnh chụp "sau khi áp dụng" được ghi trễ~~ — đã xong 19/11, xem mục trên.
2. Phòng thủ thêm ở `_restoreSnapshot()`: nếu khôi phục dấu con trỏ thất bại thì **vẫn giữ
   `activeSectionId` theo ảnh chụp**, đừng để `syncActiveSection()` tính lại từ con trỏ sai.
   (Ma trận không so `activeSectionId` nên không chấm được; luồng người dùng thật 20/11 thì
   khôi phục đúng, nhưng bài thử hẹp dựng tài liệu bằng tay vẫn thấy nó rơi về `section-1`.)
3. ~~Chạy lại ma trận đầy đủ và kỳ vọng 130/130~~ — đạt 20/11: **130 PASS / 0 FAIL**.

## Ghi chú về bộ kiểm

`writer-undo-matrix-full.desktop.mjs` trước đây **ghi đè** báo cáo
`docs/AUDIT-DOC-UNDO-FULL-1610.md` mỗi lần chạy, tức xóa mất bản ghi lịch sử và làm người
đọc tưởng số cũ đã đổi. Nay nó ghi theo ngày chạy (`AUDIT-DOC-UNDO-FULL-<ddMM>.md`), đổi
được bằng biến `UNDO_MATRIX_REPORT`.
