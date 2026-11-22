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
- **Kiểm đột biến:** bỏ biên cột; gộp dải bỏ qua xf khác nhau; coi `<c></c>` rỗng là có nội dung; ô thiếu `r` vẫn coi
  là quét được; không ngắt dải khi sang hàng mới; bridge lặng lẽ bỏ ô mà không trả dải. **5/5 phép ở tầng thư viện bị
  bắt** (phép ở tầng bridge bắt bằng bộ kiểm đầu-cuối).
  Đột biến "coi `<c></c>` là có nội dung" **ban đầu LỌT** — không fixture nào có ô rỗng đóng thẻ tường minh ngoài cột
  nội dung; đã thêm `testExplicitlyClosedEmptyCellsCountAsStyleOnly`, và nay chính bài đó là bài bắt được nó.

  **Đính chính cách đo (17/11, phát hiện khi làm `sheet.drawings`):** bộ phát hiện đột biến đầu tiên chỉ tìm dòng
  `Test Case … failed (`. Khi một đột biến làm test **SẬP** (ví dụ `XCTAssertEqual` thất bại rồi `Index out of range`,
  hoặc chia cho 0) thì không có dòng đó, nên nó báo nhầm là "không bắt được". Bộ phát hiện nay xét **mã thoát khác 0**,
  dòng `XCTAssert`, `Fatal error`, và việc **thiếu dòng tổng kết `with 0 failures`**. Chạy lại toàn bộ bằng bộ đã sửa:
  **11/11 phép đột biến (5 của `SheetRowReader` + 6 của `SheetDrawings`) đều bị bắt.**

## Bổ sung: `sheet.drawings` — gỡ nút thắt lớn nhất của đường MỞ qua thư viện (Windows, 17/11)

Sau khi `readRows` nhanh, câu hỏi kế là đường mở tệp có nên chuyển sang thư viện không. Đo trước khi làm:

**Màn hình đầu đầy đủ qua thư viện (mở lazy + `layout` + `readRows` + `workbook.styles`), chỉ SHEET ĐẦU:**
trung bình **0,36 s/tệp** trên 28 tệp LAN thật; chậm nhất `lan14` 1,53 s và `lan09` 1,24 s; `lan01` **0,44 s**
trong khi đường LibreOffice hiện tại mất **31,0 s**.

**Nhưng** `sheet.layout` báo `unsupportedViewFeatures` khác rỗng ở rất nhiều sheet, tức giao diện phải rơi về
đường đầy đủ: **185 sheet thì chỉ 103 vẽ được (56%)**; tính riêng sheet ĐẦU thì chỉ **14/28 tệp**.
Thứ chặn, đếm theo sheet: `drawing` **78**, `conditionalFormatting` 26, `legacyDrawing` 8, `tableParts` 1 —
và trong 14 tệp bị chặn ở sheet đầu thì **11 tệp là do `drawing`**. Gỡ được `drawing` thì sheet đầu vẽ được đi từ
14/28 lên **24/28**; thêm định dạng có điều kiện nữa là 27/28.

Nên đã thêm `SheetDrawing` + `Workbook.sheetDrawings(forSheetNamed:)` / `sheetDrawingImage(forSheetNamed:index:)`
và hai lệnh bridge `sheet.drawings` / `sheet.drawingImage` (xem `ENGINE-PROTOCOL.md` §4.1f).

**Đối chiếu trên 28 tệp khách thật, 0 lệch:** số neo gốc và số `xdr:pic` do engine trả **khớp đúng** số đếm thẳng
từ zip ở cả 28 tệp; byte ảnh lấy ra đúng là ảnh thật. Riêng **nhóm (`xdr:grpSp`) ban đầu bị thiếu**: `lan12` có
12 `xdr:pic` nhưng chỉ 7 nằm trực tiếp dưới neo, 5 ảnh còn lại nằm trong 2 nhóm — đã bung nhóm (có ánh xạ
`a:chOff`/`a:chExt`, đệ quy cho nhóm lồng), nay trả đủ 12.

**Phát hiện cần ghi:** `lan02` dùng ảnh **WMF** (`xl/media/image1.wmf`). Thư viện trả byte đúng, nhưng **trình duyệt
không vẽ được WMF/EMF** — giao diện sẽ phải chuyển đổi hoặc rơi về đường đầy đủ cho sheet có ảnh loại này.

## Bổ sung: chỗ thứ TƯ của cùng một bệnh — bộ đắp metadata XLSX (Windows, 17/11)

Cùng một bệnh đã sửa ở ba chỗ (`optimize_fods` Q86, `_compute_xlsx_sheet_layouts` Q86b, `sheet.readRows` Q87)
còn chỗ thứ tư: **bộ đắp metadata đi qua từng ô rỗng chỉ-có-định-dạng của XLSX**. Đo chặng riêng tiến trình cho
thấy `lan06` mất **28,8 s ở bước đắp dù FODS đã cắt còn 1,86 MB** — nghẽn không nằm ở FODS mà ở 3.526.847 ô `xf`
trong XLSX (sheet "VAT Nhập": 3.522.756 ô, chỉ **2.203 ô có nội dung**, cột nội dung cuối = **10**).

Đã làm (Grok S5+S6, `grok/s5-fods-trim`): cắt FODS **trước** khi đắp, và bỏ duyệt ô chỉ-có-định-dạng ngoài cột
nội dung cuối. Cột cắt = `max(cột nội dung cuối, 64)`, khớp `keep_limit` của `optimize_fods_streaming` nên ô
logic sau khi cắt trùng đường cũ. Chỉ cắt khi `dimension` rộng hơn 64 (lưới dày như `lan14`, AW = 49, không bị
quét thêm). Ô nội dung thiếu `r` → đi đường đầy đủ, không đoán cột. Cờ `VNO_XLSX_OVERLAY_SKIP_STYLE_ONLY=0` và
`VNO_XLSX_TRIM_BEFORE_OVERLAY=0` khôi phục đường cũ.

**Số đo độc lập (mỗi đường một tiến trình riêng — bộ đắp có cache trong tiến trình nên chạy chung là vô nghĩa;
hai thứ tự, lấy min):**

| | cũ | mới |
|---|---|---|
| 28 tệp, bước đắp | 91,04 s | **49,36 s** (1,84×) |
| 28 tệp, tổng | 108,75 s | **64,96 s** (1,67×) |
| tệp có FODS cuối khác | — | **0** (so sha256, không chỉ đếm ô) |
| tệp chậm đi | — | **0** |

`lan06` tách bốn cấu hình, cả bốn cho FODS cuối **cùng một mã băm** `a270fab9b9fa6644`:

| cấu hình | cắt | đắp | tối ưu | tổng |
|---|---|---|---|---|
| gốc | — | 29,47 | 6,24 | **35,73 s** |
| chỉ S5 | 4,67 | 27,01 | 0,15 | **31,84 s** |
| chỉ S6 | — | 6,22 | 4,24 | **10,47 s** |
| **S5+S6** | 4,63 | 3,19 | 0,15 | **7,98 s** |

Nên **phải gộp cả hai**: S5 một mình gần như vô ích (35,73 → 31,84 — chính vì vậy cổng của nó đổ lần đầu), nhưng
S5 đứng cạnh S6 mới đưa `lan06` xuống dưới 8 s.

### Lỗi mất dữ liệu tìm được khi duyệt lại (đã sửa)

Bản cắt nhảy thẳng tới `</row>` khi gặp ô vượt cột cắt, nên **hàng ghi lộn thứ tự cột** bị mất ô có nội dung:

```
<c r="A1"><v>1</v></c><c r="BZ1" s="7"/><c r="C1"><v>99</v></c>
duyệt đủ    -> ô nội dung A1, C1
sau khi cắt -> chỉ A1            <- MẤT C1
```

Excel luôn ghi tăng dần nên tệp Excel không chạm phải, nhưng POI / PHPExcel / xuất từ Google Sheets thì không bảo
đảm. Đã thêm `_xlsx_span_has_content_cell`: trước khi nhảy, quét đoạn sắp bỏ xem còn `<v>`/`<f>`/`<is>` không —
một lượt `[vfi]` loại xong trường hợp thường, ba lượt chính xác chỉ chạy khi lượt đầu thấy nghi. **Bản canh tốn
0,20 s trên `lan06`** (6,06 → 6,26 s bước đắp), tức 3%. Bộ 12 test của S6 không bắt được lỗi này → thêm 3 bài
canh, trong đó một bài canh **ngược** để bản canh không ăn mất phần lãi tốc độ; kiểm đột biến **4/4 bị bắt**.

### Hai lần tôi tự sai ở mục này, ghi lại để không lặp

1. Đoán bản canh tốn 3 giây vì quét 3 lượt, tối ưu xuống 1 lượt — **không đổi gì** (6,03 → 6,24 s, nhiễu). Tắt hẳn
   bản canh mới biết nó chỉ tốn 0,20 s. Đoán chỗ nghẽn mà không đo thì sai.
2. Kết luận "Grok báo lạc quan 2,1 lần" vì so `lan06` đắp 6,06 s của tôi với 2,90 s của phiếu. Thực ra phiếu đo
   phần đắp **sau khi S5 đã cắt** (3,19 s khi tôi đo lại) — tôi so hai cấu hình khác nhau. Số của Grok đúng, và
   tổng 28 tệp của nó (97,91 → 49,87; 115,71 → 67,78) khớp số tôi đo trong vài phần trăm.

### Còn lại
- `lan06` với `styleToColumn: 16384` vẫn mất 8,6 s cho 20 hàng (114.680 dải): khối 10 cột lặp không gộp được. Mặc định
  (biên 64) chỉ 0,051 s. Nếu UI thật cần vẽ định dạng xa hàng nghìn cột thì phải nghĩ cách khác (mô tả theo chu kỳ lặp).
- Đường MỞ TỆP trên Windows vẫn chưa nối vào thư viện: `platform/ooxml/engine_client.py` đã có `engine_open_enabled()`
  / `VNO_OOXML_ENGINE_OPEN` nhưng `main.py` chỉ nối `VNO_OOXML_ENGINE == "shadow"` cho đường LƯU. Đây là việc kế tiếp.
- `lan10` lưu 1,5 s: vẫn chưa điều tra (nguyên nhân khác, đường vá/ghi).
