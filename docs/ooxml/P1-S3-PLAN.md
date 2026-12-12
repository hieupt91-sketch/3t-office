# KẾ HOẠCH S3 — SHEET UI NẠP ĐẦY ĐỦ QUA ENGINE (SAU CỜ)

> **Issue:** #18 ([PLAN][perf]) + #27 (phiếu tuần 16–20/11, mục M-3) + #58 (phiếu 16–22/11, việc A — ưu tiên số 1).
> **Trạng thái:** ĐÃ DUYỆT 14/11 (màn hình đầu) + **ĐỔI TRỌNG TÂM 16/11** —
> iOS-coord XÁC NHẬN đổi mục tiêu S3 từ "màn hình đầu" sang "dùng được
> đầy đủ" qua engine (#27, comment thứ 21, 6916695333, 19:41 +07 16/11;
> theo quyền điều phối chủ đã giao ở #18). **Bản sửa này (16/11) CHỜ
> DUYỆT LẠI** — mục tiêu/mốc mới đã chốt, thiết kế cửa sổ (§3.2–3.3)
> cần iOS-coord + Windows xem lại trước khi viết code S3 theo bản mới.
> (Bản màn hình đầu: duyệt 14/11, #27 comment thứ 7; bản sửa 23:44 13/11
> theo chỉ đạo iOS-coord #27 comment 6858145674 + PR #42 đã gộp,
> vn-main `e8def917`.)
> **Nhánh làm việc:** nhánh MỚI từ vn-main hiện tại (`4110377d`)
> (không dùng lại `muse/p1-e2e-open-1011` — nhánh snapshot cũ đã gây PR
> #38 bẩn, thay bằng #40).
> **Ngày viết:** 13/11/2026; **sửa trọng tâm:** 16/11/2026 (Muse, theo phiếu #27/#58).

## 1. Mục tiêu

Khi cờ `VNO_OOXML_ENGINE_OPEN=1` bật, Sheet UI **nạp đầy đủ qua engine**
thay vì chờ LibreOffice chuyển toàn bộ workbook sang FODS. "Dùng được
đầy đủ" nghĩa là: mở xong thì cuộn tới bất kỳ chỗ nào, sửa ô, tìm kiếm,
lưu đều chạy mà không phải chờ nạp hết. Cách làm: **đọc theo cửa sổ khi
cần** (virtual grid), không dựng toàn bộ 1,5–2,7 triệu ô trong RAM trước.
Mục đích duy nhất của S3 là **đo đầu-cuối** đường engine ở UI thật: mở
gói + đọc dữ liệu + dựng hình (`render_ms`), trên cùng bộ fixture với
đường cũ. S3 không đổi mặc định, không thay đường lưu, không gỡ FODS.
(Màn hình đầu đã 2,4 s nên không còn là điểm nghẽn: người dùng chờ
35–56 s trước khi "dùng được đầy đủ" — lý do đổi trọng tâm, #27 comment 21.)

Ngưỡng đạt của S3 (đã chốt 14/11, §8 câu 3 — giữ mục 1; S3 v1 không
cần parity đường lưu; **mốc đo mới chốt 16/11, #27 comment 21**):
- lan01 **dùng được đầy đủ < 10 s** (nay 35,5 s sau sửa FODS của Windows,
  mục B); lan06 **< 15 s** (nay 71 s). Có bảng số đầu-cuối cho 27 tệp XLSX
  bộ LAN + 2 tệp tổng hợp 1 MB / 10 MB: `package_ms` (mở lazy),
  `first_window_ms` (cửa sổ đầu), `scroll_ms` (cuộn), `render_ms` (dựng
  hình qua CDP trên Windows), `peak_rss_kb` (engine).
- Nội dung **khớp đường FODS từng ô** trên toàn bộ nội dung đã nạp: giá
  trị, công thức (chuỗi công thức + giá trị cache), định dạng
  (font/fill/border/căn + numberFormat), ô gộp, độ rộng cột / cao hàng,
  freeze panes, autoFilter. **Lệch một ô = FAIL**, không sửa expected để xanh.
- Mọi lỗi engine đều rơi về đường FODS cũ, người dùng không thấy lỗi
  engine; cờ tắt = hành vi hôm nay, từng byte.

## 2. Hiện trạng (đã kiểm chứng)

**Đường cũ (mặc định, không đổi):** `main.py`
`_open_document_dialog_impl` → `_run_soffice_convert` sang FODS →
`_apply_native_import_overlay` → `_optimize_fods_for_sheet` → nếu
`_should_use_sheet_open_payload` (cờ `SHEET_OPEN_PAYLOAD=1` hoặc FODS
> 20 MB) thì `build_sheet_open_payload` (compact v2: `rowsDeflateBase64`
+ `supportXml`) + fallback session giữ FODS đầy đủ; ngược lại trả
`content` = FODS. UI nhận `payload` (`status/sourcePath/fileName/format`
+ `sheetPayload`/`openId` hoặc `content`), parse bằng
`sheet-payload-parser.js` rồi `SheetAdapter._commitWorkbook`.

**API engine đã có (vn-main `0fe0d837`, không cần sửa bridge):**
- `open` với `"lazy": true` (ENGINE-PROTOCOL §4.1b); `sheet.readRows`
  (`from`/`count` hoặc `range`, trả `cells`/`rowCount`/`lastRow`);
  `sheet.setValues` (đường vá byte, rơi về DOM khi không đủ điều kiện).
- Phía client (M-2, #27): `EngineClient.open(path, lazy=False)`,
  `read_rows(...)`, `set_values(...)`; `measure_open` báo thêm pha màn
  hình đầu. Số đo thật (M-2, engine release, VM Linux 4 CPU / 7,9 GB,
  3 lần, trung vị): tệp 10 MB (104.501 hàng) màn hình đầu 535 ms
  (434–580), RAM 78,5 MB — khớp RAM tham chiếu iOS-coord (0,30–0,46 s /
  78 MB); đọc toàn bộ 30.911 ms / 1,86 GB.
- Lệnh bridge mới (vn-main `e8def917`, PR #42, ENGINE-PROTOCOL §4.1d–e):
  `sheet.layout` (cột, ô gộp, freeze panes, vùng lọc, vùng dùng, mặc định,
  thuộc tính hàng trong cửa sổ — chỉ đọc đầu/đuôi `sheetN.xml`) và
  `workbook.styles` (phần tử thứ `s` = định dạng của ô có `style = s`:
  phông, màu đã giải ra RGB kể cả theme+tint và indexed, nền, viền, căn
  lề, mã định dạng số; gọi một lần sau `open`, cache theo handle).
  `sheet.readRows` trả cả chuỗi công thức (`formula`, không tiền tố `=`).
  Số đo thật (iOS-coord, Linux, tệp tổng hợp 9,7 MB): màn hình đầu qua
  engine thật 278–337 ms; `sheet.layout` 129 ms lần đầu,
  `workbook.styles` < 1 ms; `SheetLayoutTests` 5 test, khớp đường DOM
  trên 12 fixture. Giới hạn đã biết: chưa có định dạng có điều kiện /
  validation / hình / biểu đồ (vẫn để LibreOffice); làm tròn tint lệch
  Excel vài đơn vị mỗi kênh.
- **Mốc đo mới 16/11 (Windows đo app thật, #27 comment 19–20; iOS-coord
  chốt ở comment 21):** lan01 nạp đầy đủ **55,8 → 35,5 s** sau mục B
  (Windows gộp `4110377d`: `_p1_apply_metadata_row` gom ô lặp 16358 cột,
  lan01 2.738.367 ô → 5.914 đoạn, chuỗi 222,5M → 12,6M ký tự); lan06
  **71,0/71,1 s** (FODS 146 MB mà nội dung thật chỉ 2,49 MB — cắt trước
  rồi đắp sau là việc riêng của lan06); lan14 255 MB là nội dung thật
  (1,28 triệu ô, chỉ engine giải quyết). Engine (số Windows): lan01 mở +
  60 hàng đầu 30–110 ms, cuộn 32–177 ms, lưu 1 ô 386 ms / 91 MB.
  **Bắt buộc khi đọc từ engine (đã đo): truyền `range` có giới hạn cột
  (`"A1:AZ200"`).** Tệp có hàng 16.383 ô trống có định dạng (đúng
  lan01/`Nguồn lệ phí`): đọc 60 hàng không `range` = ~1 triệu ô, vài
  chục giây; có `range` = ~70 ms (#57 đã gộp). Giới hạn cột lấy theo
  **cột có dữ liệu**, không phải `dimension` (dimension phủ cả vùng ô
  trống có định dạng). iOS-coord làm ngay phía thư viện: thêm vào
  `sheet.layout` tùy chọn `contentBounds` (hàng/cột cuối thực sự có giá
  trị, công thức hay chuỗi — bỏ qua ô chỉ có định dạng), đúng ngữ nghĩa
  Windows đang dùng để cắt ô chỉ-có-định-dạng trong FODS
  (`max_style_only_col_repeat`); iOS-coord báo khi PR sẵn sàng — **S3
  chờ `contentBounds` này để chọn bề rộng `range` mà không phải đọc cả
  sheet** (trước đó dùng `dimension` thì vẫn đúng nhưng chậm ở tệp có
  hàng dài ô trống có định dạng).
- **Ràng buộc UI đã kiểm chứng bằng đọc code (muse, 16/11 — xem §3.3):**
  `SheetAdapter._commitWorkbook`
  (`adapters/libreoffice/sheet/sheet-adapter.js:6141`) hôm nay nhận
  **toàn bộ model workbook** (`sheetsData` đầy đủ cho mọi sheet + comment,
  ô gộp, tên vùng, bảng, định dạng có điều kiện, validation, chart, ảnh…)
  rồi mới vẽ; cả hai đường gọi (`loadFromFods`, `loadFromPayload`) đều
  dựng xong toàn bộ workbook trước. **Chưa có đường commit theo cửa sổ.**
  S3 phải giải quyết ràng buộc này (xem §3.3, hai phương án) — không thể
  chỉ thay nguồn dữ liệu mà giữ nguyên `_commitWorkbook`.

**Phương pháp đo dựng hình đã có:** `docs/ooxml/BENCH-OLD-VS-NEW-24-10.md`
— mở app thật qua WebView2 CDP (`claude-sheet-open.mjs`,
`roundtrip-file.mjs`, `batch_document_audit.py`), hồ sơ người dùng ấm,
≥ 3 lần, trung vị/min/max, `loadMs` + long task > 50 ms qua CDP
Performance. Chỉ chạy được trên Windows.

## 3. Thiết kế

### 3.1. Cờ và điểm móc

- Cờ `VNO_OOXML_ENGINE_OPEN=1` (đã có từ S1, mặc định tắt). S3 chỉ chạy
  khi cờ bật **và** `app_kind == "sheet"` **và** tệp `.xlsx` không mã hóa.
  Cờ tắt: không gọi engine, không đổi một dòng hành vi.
- Điểm móc duy nhất ở Python: trong `_open_document_dialog_impl`,
  nhánh sheet/xlsx, **trước** `_run_soffice_convert`. **Cổng tính năng
  (bắt buộc cho v1, duyệt 14/11):** nếu sheet có thứ v1 không vẽ được
  (định dạng có điều kiện, validation, hình/biểu đồ, bảng, pivot) thì
  **rơi về FODS**, không hiển thị bản thiếu. Cờ phát hiện do iOS-coord
  thêm vào `sheet.layout` (chưa có lúc viết bản này — S3 kiểm tra cờ
  đó khi đã có; trước đó, nếu chưa có cờ thì coi như chưa đủ điều kiện
  v1 cho sheet có các thành phần trên và rơi về FODS theo cách phát hiện
  sẵn có, không tự bịa cờ). Thử engine path trong `try/except` hẹp:
  - Thành công → trả payload engine (mục 3.3), bỏ qua soffice.
  - Bất kỳ lỗi nào (`OOXMLProtocolError`, `OOXMLUnsupportedError`,
    timeout, kết quả rỗng, engine không tìm thấy) → ghi log +
    `_open_perf_log(phase="engine_open_failed")` rồi đi tiếp đường FODS
    cũ **y như hôm nay**, không đổi thông báo lỗi cho người dùng.
- Không đổi chữ ký `_open_document_dialog_impl`; không đổi đường Writer /
  Slides; không đổi `_open_sheet_quick_view_if_enabled` (preview P8 vẫn
  chạy như cũ — nó không phụ thuộc nguồn dữ liệu chính).

### 3.2. Luồng engine (S3 — nạp đầy đủ theo cửa sổ)

1. `EngineClient.open(path, lazy=True)` → metadata sheets
   (`name`/`kind`/`state`).
2. Lấy `contentBounds` từ `sheet.layout` (iOS-coord thêm — xem §2; nếu
   chưa có thì dùng `dimension` nhưng chỉ làm mốc tạm, xem §7) rồi đọc
   cửa sổ đầu của sheet đang mở: `read_rows(handle, sheet, range)` với
   `range` giới hạn cột theo **cột có dữ liệu** (vd. `"A1:AZ200"` cho
   lan01 — bắt buộc, xem §2). Sheet đang mở = sheet được đánh dấu active
   trong `workbook.xml` (khớp quy ước FODS hiện tại); nếu không xác định
   được → sheet visible đầu tiên; nếu workbook không có sheet visible →
   fallback FODS. Cửa sổ đầu đủ để UI vẽ + người dùng thấy nội dung ngay
   (mốc `first_window_ms`); phần còn lại nạp nền theo nhu cầu.
3. Đọc metadata hiển thị bằng **lệnh bridge mới** (KHÔNG đọc ZIP gốc bằng
   Python — chỉ đạo iOS-coord #27 comment 6858145674; sheet 23 MB XML sẽ
   phá mục tiêu nạp đầy đủ): `workbook.styles(handle)` một lần sau
   `open`, cache theo handle; `sheet.layout(handle, sheet, from, count)`
   theo từng cửa sổ hàng. Hai lệnh này thay thế hoàn toàn bước đọc
   `styles.xml`/`sheetN.xml` bằng Python trong bản kế hoạch đầu.
4. Map engine → model UI (mục 3.3) → UI vẽ cửa sổ đầu; các cửa sổ sau
   nạp khi cuộn tới / chuyển sheet / tìm kiếm chạm tới, qua cùng client
   (`read_rows` theo `range`), nối vào cùng model. S3 dùng MỘT nguồn dữ
   liệu (engine) cho cả phiên khi cờ bật; không trộn FODS và engine
   trong cùng một lần mở.
5. Sửa ô trong UI: đi qua model UI như hôm nay (ô ngoài cửa sổ đã nạp
   vẫn sửa được — ghi qua `setValues` / đường vá byte, không đợi nạp
   cửa sổ đó). Lưu: dùng luồng lưu hiện tại (bytes gốc + delta); S3
   kiểm chứng parity lưu (mục 5) chứ không sửa đường lưu.
6. Tìm kiếm: tìm trong cửa sổ đã nạp trước; nếu chưa đủ thì đọc tiếp
   theo cửa sổ qua engine (không dựng toàn bộ workbook trong RAM chỉ để
   tìm).

### 3.3. Mapping engine → UI (quyết định chính của bản kế hoạch)

Model đích = **intermediate workbook model mà `sheet-payload-parser.js`
trả ra** (cùng object `SheetAdapter._commitWorkbook` nhận từ đường FODS),
không phải FODS text. Python dựng model này từ:

| Nguồn | Dữ liệu UI cần | Cách lấy (S3) |
|---|---|---|
| `open` | danh sách sheet (tên/trạng thái) | bridge `open` |
| `readRows` | ô: `ref`, giá trị, `numberFormat`, `style` (index), chuỗi công thức (`formula`, không tiền tố `=`) + giá trị cache | bridge `sheet.readRows` |
| `workbook.styles` | định dạng theo `style` index: font/fill/border/căn/numberFormat (màu đã giải ra RGB) | bridge `workbook.styles`, gọi một lần sau `open`, cache theo handle |
| `sheet.layout` | ô gộp, độ rộng cột + cột ẩn, cao hàng + hàng ẩn, freeze, autoFilter, used range/`dimension`, mặc định | bridge `sheet.layout` theo từng cửa sổ hàng |

**Đề xuất:** làm đủ bảng trên trong S3 (định dạng + công thức + metadata
đều có qua 4 lệnh bridge), vì cửa sổ đầu thiếu định dạng là sai nhìn
thấy được. Nếu lúc làm thấy phần style vượt quá một lát cắt, **dừng và
báo trên #27** thay vì lặng lẽ ra cửa sổ không định dạng — phương án rơi
lại là S3 v1 chỉ hiển thị giá trị + numberFormat, ghi rõ là giới hạn v1,
và định dạng theo sau ở lát riêng.

**Ràng buộc `_commitWorkbook` (muse đọc code 16/11 — cần iOS-coord /
Windows chốt phương án, §8 câu 4):** `SheetAdapter._commitWorkbook`
(`adapters/libreoffice/sheet/sheet-adapter.js:6141`) hôm nay nhận toàn bộ
model workbook (`sheetsData` đầy đủ cho mọi sheet + comment, ô gộp, tên
vùng, bảng, định dạng có điều kiện, validation, chart, ảnh…) rồi mới vẽ;
cả hai đường gọi (`loadFromFods`, `loadFromPayload`) đều dựng xong toàn
bộ workbook trước. Muốn "dùng được đầy đủ" mà không dựng 1,5–2,7 triệu
ô trước, có hai phương án:
- **(A) Entry point commit theo cửa sổ (đề nghị):** thêm một entry point
  mới nhận model cửa sổ đầu (sheets + `sheetsData` chỉ cửa sổ đã nạp +
  metadata đầy đủ từ `sheet.layout`/`workbook.styles`) để vẽ ngay, rồi
  các cửa sổ sau nạp nền và nối vào cùng model qua cùng entry point
  (không qua `_commitWorkbook` toàn bộ lại từ đầu). Đòi hỏi tách
  `_commitWorkbook` thành: khởi tạo lưới/metadata một lần + nạp dữ liệu
  theo cửa sổ.
- **(B) Nạp nền sau lần commit đầu:** giữ `_commitWorkbook` nguyên — lần
  đầu commit model chỉ có cửa sổ đầu (các ô ngoài cửa sổ để trống), rồi
  đọc nền theo lô (`read_rows` theo `range`) và điền dần vào `sheetsData`
  + vẽ lại vùng vừa điền. Đơn giản hơn ở UI nhưng mọi thao tác chạm ô
  chưa nạp (sửa/tìm/lưu) phải chờ hoặc tự kích hoạt nạp cửa sổ đó, và
  lần commit đầu vẫn phải có đủ metadata toàn workbook (tên sheet, ô
  gộp, freeze, độ rộng cột...) — metadata lấy từ `sheet.layout` theo
  từng sheet, không cần đọc dữ liệu.
- Cả hai phương án đều cần: **không trộn FODS và engine trong cùng một
  lần mở**; sheet nào có thứ v1 không vẽ được thì rơi về FODS ngay từ
  đầu (cổng `unsupportedViewFeatures`); tìm kiếm/sửa/lưu trên ô chưa
  nạp phải nạp cửa sổ đó trước (hoặc qua `setValues` trực tiếp).

**Không làm trong S3:** dựng FODS từ engine (phương án đã cân nhắc và
loại — tốn công serialize lại đúng thứ tự XF/overlay mà đường FODS đã
làm, không thêm gì so với map trực tiếp sang model); đọc `styles.xml` /
`sheetN.xml` bằng Python (đã bị loại bởi chỉ đạo iOS-coord — dùng
`sheet.layout` + `workbook.styles`); thêm lệnh bridge mới (hai lệnh cần
thiết đã có từ PR #42; riêng `contentBounds` là việc iOS-coord đã nhận
làm — xem §2); đổi `_commitWorkbook` hay `sheet-payload-parser.js` ngoài
entry point nhận model đã dựng (nếu chọn phương án A) / cơ chế điền nền
(nếu chọn phương án B).

### 3.4. Đo `render_ms` / `scroll_ms` qua CDP (Windows)

- Chạy trên máy Windows (owner/Windows team), không chạy trên VM Linux:
  mở app thật qua WebView2 CDP bằng script đã có
  (`claude-sheet-open.mjs` / `batch_document_audit.py`), cờ
  `VNO_OOXML_ENGINE_OPEN=1`, hồ sơ ấm, mỗi tệp ≥ 3 lần, trung vị/min/max.
- Mốc: `first_window_ms` = từ lúc UI nhận cửa sổ đầu đến lúc lưới vẽ xong
  cửa sổ đó; `scroll_ms` = từ lúc cuộn tới lúc cửa sổ mới vẽ xong (khớp
  mốc `loadMs` của BENCH-OLD-VS-NEW; long task > 50 ms ghi riêng). VM
  Linux báo `render_ms`/`scroll_ms` = NOT RUN như S1/S2.
- Đối chiếu: cùng tệp, cùng máy, đường FODS (cờ tắt) làm baseline. Mốc
  đạt: lan01 < 10 s, lan06 < 15 s (dùng được đầy đủ, §1).

## 4. Phạm vi (in / out)

**Trong S3:** Sheet/xlsx, nạp đầy đủ theo cửa sổ + chuyển sheet qua
engine (đọc theo nhu cầu khi cuộn/tìm/sửa); cờ `VNO_OOXML_ENGINE_OPEN`;
fallback FODS cho mọi lỗi; mapping mục 3.3 + entry point commit theo
cửa sổ (§3.3, phương án A — hoặc điền nền phương án B, sau khi chốt §8
câu 4); đo `first_window_ms`/`scroll_ms` qua CDP trên Windows; test
fake-stdio + parity nội dung + parity lưu trên bộ fixture mục 5.

**Ngoài S3:** Writer/Slides qua engine (lát S3-docx/pptx riêng sau);
đổi mặc định; gỡ FODS; đường lưu qua engine (`xlsx.save` — thuộc E-1
của iOS-coord, không động vào `xlsx.save`/`SheetPatcher`/`SheetRowReader`
theo phiếu #27); công thức tính lại trong UI (engine trả giá trị cache;
tính lại thuộc engine công thức M7); undo/redo, filter UI, chart,
ảnh — dùng model UI hiện tại, không thêm tính năng.

## 5. Kiểm chứng (AGENTS §8)

- Test Python fake-stdio mới: `open(lazy)` + `read_rows` theo cửa sổ
  (`range` giới hạn cột) + mapping (giá trị/công thức/style/ô gộp/
  metadata) + mọi lỗi engine → fallback; PASS kèm số thật.
- Parity nội dung: bộ 27 tệp XLSX LAN + 2 tệp tổng hợp 1 MB / 10 MB;
  so **toàn bộ nội dung đã nạp** engine vs FODS theo từng ô (giá trị,
  công thức, numberFormat, style index → định dạng đã map, ô gộp,
  cột/hàng). Lệch một ô = FAIL, liệt kê từng ô lệch, không sửa expected.
  Riêng lan01/lan06/lan14 (tệp lớn) kiểm thêm cuộn sâu + tìm kiếm chạm
  vùng chưa nạp.
- Parity lưu: **S3 v1 không cần** (chốt 14/11, §8 câu 3). Cùng loạt sửa
  trên doc engine-load vs FODS-load, lưu bằng đường hiện tại, so kết quả
  — để lát sau, không chặn S3 v1.
- Đo CDP trên Windows: bảng mục 1 cho 27 tệp LAN + 2 tệp tổng hợp;
  `first_window_ms`/`scroll_ms` thật, không suy từ số VM. Mốc đạt:
  lan01 < 10 s, lan06 < 15 s (dùng được đầy đủ).
- `npm test` + `pytest` liên quan trước PR; CI `ios-ooxmlkit.yml` xanh;
  mục chưa đo ghi NOT RUN.

## 6. Tệp chạm tới (sau khi duyệt)

- `main.py` — điểm móc mục 3.1 (hẹp, trong `_open_document_dialog_impl`).
- `platform/ooxml/engine_client.py` — helper `open_full_load`
  (mở lazy + `read_rows` theo cửa sổ `range` + `workbook.styles` +
  `sheet.layout`/`contentBounds`) và wrapper cho hai lệnh bridge mới;
  không đổi API đã có.
- `adapters/libreoffice/sheet/` — module mapping engine → model UI
  (mới, đặt cạnh `sheet_open_payload.py`); không sửa parser FODS.
- `apps/sheet/*` (JS) — entry point commit theo cửa sổ (§3.3 phương án
  A) hoặc cơ chế điền nền (§3.3 phương án B); không sửa logic lưới.
- `tests/test_ooxml_engine_s3_*.py` (mới) + script CDP trên Windows.
- Không đổi: `ports/ios/OOXMLKit` (hai lệnh bridge đã có từ PR #42, S3
  không thêm lệnh mới — riêng `contentBounds` là việc iOS-coord đã nhận
  làm phía thư viện, xem §2); không đổi mặc định; không gỡ
  `ooxml_zip_patch.py` (đường FODS vẫn dùng).

## 7. Rủi ro & rollback

- Map style sai (index → `cellXfs` lệch) → cửa sổ sai định dạng:
  chặn bằng parity mục 5 trên 27 tệp LAN trước PR.
- Engine treo/crash giữa phiên → mọi lệnh sau lỗi → fallback FODS ở lần
  mở tiếp theo; trong phiên, UI báo lỗi mở như đường cũ (không kẹt).
- Cuộn/tìm chạm vùng chưa nạp mà nạp chậm → đo ở mục 5; nếu chậm hơn
  FODS thì ghi rõ, không giấu.
- Chưa có `contentBounds` (iOS-coord chưa xong PR) mà dùng `dimension`
  làm bề rộng `range` → tệp có hàng dài ô trống có định dạng (lan01)
  đọc chậm (vài chục giây cho 60 hàng không `range`). **Trước khi PR
  `contentBounds` gộp, S3 chỉ dùng `dimension` để chặn trên, còn bề rộng
  `range` thực tế lấy theo cột có dữ liệu đã thấy trong cửa sổ
  (`sheet.layout` trả `dimension` + dữ liệu từng hàng — không đọc cả
  sheet); ghi rõ là giải pháp tạm trong PR, thay bằng `contentBounds`
  ngay khi có.
- Ràng buộc `_commitWorkbook` (§3.3): nếu phương án A phức tạp hơn dự
  kiến thì **dừng và báo trên #27** thay vì lặng lẽ dựng toàn bộ model
  rồi mới vẽ (đi ngược mục tiêu nạp đầy đủ).
- Rollback: `VNO_OOXML_ENGINE_OPEN=0` (hoặc gỡ biến); không có thay đổi
  mặc định nào để hoàn tác. Mọi thay đổi S3 sau cờ nên người dùng không
  bị ảnh hưởng.

## 8. Câu hỏi chờ Windows chốt (trả lời bằng comment trên #27)

1. ~~Duyệt thiết kế mục 3 (đặc biệt mapping mục 3.3 + metadata đọc từ ZIP
   gốc thay vì thêm lệnh bridge)?~~ **ĐÃ TRẢ LỜI 23:00 13/11 (iOS-coord,
   #27 comment 6858145674) — dạng sửa đổi: KHÔNG đọc ZIP bằng Python;
   dùng `sheet.layout` + `workbook.styles` (PR #42, đã gộp vn-main
   `e8def917`). Bản kế hoạch này đã sửa theo hướng đó (mục 3.2/3.3/6).**
2. ~~Ai chạy đo CDP `render_ms` trên Windows, trên máy nào, và bộ fixture
   có giữ nguyên 27 tệp LAN + 2 tệp tổng hợp không?~~ **ĐÃ TRẢ LỜI
   07:42 14/11 (iOS-coord, #27 comment thứ 7): chạy trên máy Windows
   của chủ, sau khi chủ mở máy thứ Hai 16/11; agent Windows cung cấp /
   xác nhận script CDP; bộ fixture giữ nguyên 27 tệp LAN + 2 tệp tổng
   hợp.**
3. ~~Ngưỡng đạt mục 1 có giữ không (parity từng ô + bảng số đầu-cuối), hay
   muốn nới/lùi phần nào (ví dụ: S3 v1 không cần parity lưu)?~~ **ĐÃ
   TRẢ LỜI 07:42 14/11 (iOS-coord, #27 comment thứ 7): giữ nguyên mục 1
   (parity từng ô + bảng số đầu-cuối); S3 v1 không cần parity đường
   lưu.**
4. **MỚI 16/11 (chờ iOS-coord + Windows chốt — bản sửa trọng tâm này):**
   (a) Đổi mục tiêu sang "dùng được đầy đủ" + mốc lan01 < 10 s / lan06
   < 15 s + parity từng ô trên toàn bộ nội dung đã nạp (§1) — iOS-coord
   đã chốt ở #27 comment 21, còn chờ Windows xác nhận mốc có giữ không.
   (b) Ràng buộc `_commitWorkbook` (§3.3): muse đọc code thấy UI hôm nay
   cần toàn bộ model trước khi vẽ — chọn **phương án A** (entry point
   commit theo cửa sổ) hay **phương án B** (commit cửa sổ đầu rồi điền
   nền), hay Windows có phương án khác?
   (c) Trước khi PR `contentBounds` gộp, S3 dùng giải pháp tạm ở §7
   (bề rộng `range` theo cột có dữ liệu đã thấy) có chấp nhận được không,
   hay phải chờ `contentBounds` xong mới viết code S3?

---
*Bản màn hình đầu đã được duyệt đủ (14/11). **Bản sửa trọng tâm 16/11
CHƯA được duyệt** — mục tiêu/mốc mới đã chốt ở #27 comment 21, thiết kế
cửa sổ (§3.2–3.3) + câu hỏi §8.4 chờ iOS-coord + Windows xem lại. Chưa
viết code S3 theo bản mới cho tới khi bản sửa này được duyệt.*
