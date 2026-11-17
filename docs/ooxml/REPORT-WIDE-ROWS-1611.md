# Báo cáo: đọc hàng rộng (nhiều nghìn ô trống có định dạng) — 16/11

## Dấu hiệu từ máy thật
Windows đo 28 tệp LAN (#27): `lan09` màn đầu 842 ms / cuộn 1,6 s dù mở chỉ 36 ms; `lan14` 792 ms / 1,2 s; `lan10` lưu 1,5 s. Đọc một cửa sổ hàng giữa tệp tốn ~0,8 s, khác hẳn tệp tổng hợp của em (9 ms). Em chưa có tệp thật; dựng tệp tổng hợp tái hiện giả thuyết "hàng rất rộng": 300 hàng × 16.384 ô trống có định dạng (`s="1"`), 12,5 MB nén (cỡ lan09), 96 MB XML.

## Kết quả đo trước khi sửa (Linux x86, qua `ooxml-engine`)
- màn đầu (60 hàng, không `range`): **38 s**, cuộn **76 s**; 5 hàng (82.000 ô) 3,6 s (~44 µs/ô); `range A1:Z60` (1.620 ô trả về) vẫn **1,1 s** vì dựng DOM mọi ô của hàng rồi mới lọc cột.
- Tệp thật chưa tới mức này (lan09 chỉ 0,8 s) nhưng cùng dạng lỗi: chi phí tỉ lệ với số ô CỦA HÀNG chứ không với số ô cần hiển thị.

## Sửa
1. `SheetRowReader`: khi đọc theo vùng (`range`), bỏ các ô ngoài cột yêu cầu TRƯỚC khi dựng DOM (quét byte từng ô, xét riêng cột trong `r`; không giả định thứ tự ô; thiếu `r` thì quay về đường parse đầy đủ). `A1:Z60`: 1.118 ms → **72 ms**; `A100:AZ199` (100 hàng giữa tệp): 202 ms.
2. Bridge `readRows`/`read`: nhớ định dạng số theo chỉ số style trong mỗi lần gọi (trước đây tra cả bảng định dạng cho từng ô): 82.000 ô 3,6 s → 2,7 s.
3. Tài liệu giao thức: LUÔN truyền `range` có giới hạn cột khi vẽ màn hình (`ENGINE-PROTOCOL.md` §4.1b).

## Chưa giải quyết (nói rõ)
- ~~Đọc KHÔNG có `range` trên hàng rộng vẫn rất chậm (60 hàng ≈ 28 s, 68 MB JSON): chi phí còn lại là dựng từ điển + `JSONSerialization` cho hàng triệu ô. Cách dùng đúng là `range`; có thể thêm tham số giới hạn cột mặc định hoặc bộ tuần tự hóa gọn nếu cần.~~ → **đã làm 17/11, xem mục cuối.**
- ~~Chưa có tệp thật lan09/lan14/lan10 nên chưa biết đặc điểm thật của chúng (có thể không phải hàng rộng): cần Windows đo `ooxml-bench run rows-window <tệp>` / chạy lại sau PR này.~~ → **Windows đã đo cả 28 tệp 17/11, xem mục cuối.**
- `lan10` lưu 1,5 s dù màn đầu 79 ms: nguyên nhân khác (đường vá/ghi), chưa điều tra.

## Kiểm chứng
`testColumnTrimmedReadsMatchFullReadThenFilterOnEveryFixture`: vùng cột/hàng đủ kiểu (1 cột, nhiều cột, ngoài biên, cuối tệp) trên mọi fixture bằng đúng kết quả đọc đủ rồi lọc; `swift test -c release` từ build sạch xem PR.

## Bổ sung: `contentBounds` (16/11)
Windows xác nhận `lan01` đúng dạng này (sheet "Nguồn lệ phí": 2.738.367 mục định dạng trải hết 16.383 cột; LibreOffice gộp thành ô lặp, phía app bung ra 149,5 MB rồi cắt) và đã sửa phía FODS (55,8 → 35,5 s trong app thật). Để UI/S3 chọn bề rộng `range` mà không phải đọc cả sheet, `sheet.layout` có thêm tùy chọn `contentBounds` (hàng/cột cuối thật sự có nội dung, bỏ qua ô chỉ có định dạng).
- Đo (Linux, `ooxml-engine`, lần gọi đầu / lần sau nhờ nhớ): tệp hàng rộng 4,9 triệu ô trống: 103 ms → cột cuối đúng là 1; XLSX 9,7 MB: 35 ms; 38 MB (407.365 hàng): 131 ms; lần sau ~0 ms.
- Test: khớp đường DOM (cell có giá trị/công thức) trên 12 fixture; tệp tổng hợp 16.384 cột với 16.382 ô trống có định dạng và một hàng chỉ có định dạng: chỉ tính cột/hàng có nội dung.
- Giới hạn: ô `<c …></c>` không phần tử con coi là trống; ô thiếu `r` đọc lại bằng DOM đúng hàng đó (đường chậm hơn, hiếm).

## Bổ sung: `readRows` tự cắt cột + trả định dạng theo DẢI (Windows, 17/11) — đóng mục "chưa giải quyết" ở trên

Windows đã có cả 28 tệp LAN thật. Đo ban đầu bản Release trên Windows cho thấy thư viện **rất nhanh ở tệp bình thường
nhưng sụp ở đúng hai tệp**: `lan16` (16,2 MB, 14 sheet) 0,88 s và `lan14` (**56.401 hàng**) 1,90 s, trong khi `lan01`
(6,9 MB, chỉ 3.341 hàng) mất **202 s** và `lan06` (872 hàng) **329 s**. Không phải do số hàng.

### Nguyên nhân, đo trên tệp thật
| | ô tổng | ô có nội dung | ô rỗng ngoài cột ND | khớp `<col style>` | gộp được |
|---|---|---|---|---|---|
| `lan01` / `Nguồn lệ phí` | 2.738.367 | 4.649 | 2.732.028 | **0** | 1 dải/hàng (một xf `s=12`) |
| `lan06` / `VAT Nhập` | 3.522.756 | 2.203 | 3.520.410 | **0** | **1,4 lần** — khối 10 cột LẶP `[51,52,53,53,54,59,38,38,38,55]` × 1.638 |

Hai điều quan trọng: (1) định dạng vùng rỗng **không** suy ra được từ `<col>`, nên cắt trơn là mất định dạng;
(2) chỉ gộp dải là **không đủ** — `lan06` gộp xong vẫn còn 2,46 triệu dải. Phần định dạng vùng rỗng phải có cửa sổ
**CỘT**, đúng như phần ô đã có cửa sổ **HÀNG**.

### Đã làm
- `SheetRowReader.walkCells(inRows:)` — một lượt quét byte qua từng ô của cửa sổ hàng, dùng chung cho hai hàm dưới.
- `SheetRowReader.contentLastColumn(inRows:)` — cột nội dung cuối của ĐÚNG cửa sổ. Không dùng `contentBounds()` ở đây
  vì nó quét cả sheet: đo riêng trên `lan14` tốn 0,069 s cho một con số không cần tới, và đó chính là 0,08 s hồi quy
  của `lan14` ở bản thử đầu. `contentBounds()` giữ nguyên cho `sheet.layout`.
- `SheetRowReader.styleOnlyRuns(inRows:beyondColumn:throughColumn:)` — ô rỗng liền nhau cùng xf gộp thành dải, có biên cột.
- Bridge `sheet.readRows`: cắt ô theo `clippedAtColumn`, trả `styleRuns` + `styleRunsThroughColumn` (mặc định
  `clippedAtColumn` + 64); `styleToColumn` để đổi biên, `fullWidth: true` để về đường cũ mà đối chiếu.

### Số đo (cùng một binary Release, hai chế độ, 28 tệp, mỗi sheet `readRows(1..200)` + `layout`)
| | cũ (`fullWidth`) | mới | nhanh hơn |
|---|---|---|---|
| **cả 28 tệp** | **521,03 s** | **19,05 s** | **27,4 lần** |
| `lan06` | 318,33 s | 3,91 s | 81 lần |
| `lan01` | 181,87 s | 2,60 s | 70 lần |
| `lan09` | 6,55 s | 2,71 s | 2,4 lần |
| `lan14` | 1,41 s | 1,39 s | — |

**Không tệp nào chậm đi.** Hai tệp thoạt trông chậm hơn ở bản thử đầu được đo lại 3 lần: `lan17` là nhiễu (−0,01 s),
`lan14` chậm thật 0,08 s và đã sửa hết bằng `contentLastColumn`.

### Kiểm chứng
- `swift test`: **694 PASS / 0 FAIL** (16 bài trong `SheetRowReaderTests`).
- Bộ kiểm đầu-cuối trên tệp khách thật, 12 trường hợp (kể cả `styleToColumn` = mặc định / 16384 / 0): với mỗi cửa sổ,
  ô trong vùng cắt **giống hệt từng trường** đường `fullWidth`; bung `styleRuns` ra **trùng khít** tập ô bị cắt, đúng
  cả chỉ số định dạng, không trùng không thiếu; mọi ô bị cắt đều RỖNG. **0 lỗi.**
- **Kiểm đột biến 6/6 bắt được:** bỏ biên cột; gộp dải bỏ qua xf khác nhau; coi `<c></c>` rỗng là có nội dung; ô thiếu
  `r` vẫn coi là quét được; không ngắt dải khi sang hàng mới; bridge lặng lẽ bỏ ô mà không trả dải.
  Đột biến "coi `<c></c>` là có nội dung" **ban đầu LỌT** — không fixture nào có ô rỗng đóng thẻ tường minh ngoài cột
  nội dung; đã thêm `testExplicitlyClosedEmptyCellsCountAsStyleOnly` và đột biến đó bị bắt.

### Còn lại
- `lan06` với `styleToColumn: 16384` vẫn mất 8,6 s cho 20 hàng (114.680 dải): khối 10 cột lặp không gộp được. Mặc định
  (biên 64) chỉ 0,051 s. Nếu UI thật cần vẽ định dạng xa hàng nghìn cột thì phải nghĩ cách khác (mô tả theo chu kỳ lặp).
- Đường MỞ TỆP trên Windows vẫn chưa nối vào thư viện: `platform/ooxml/engine_client.py` đã có `engine_open_enabled()`
  / `VNO_OOXML_ENGINE_OPEN` nhưng `main.py` chỉ nối `VNO_OOXML_ENGINE == "shadow"` cho đường LƯU. Đây là việc kế tiếp.
- `lan10` lưu 1,5 s: vẫn chưa điều tra (nguyên nhân khác, đường vá/ghi).
