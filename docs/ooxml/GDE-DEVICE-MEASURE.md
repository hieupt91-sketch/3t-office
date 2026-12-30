# GĐ E — Đo hiệu năng soạn thảo: số VM + danh sách phép đo trên máy thật

Ngày: 2026-11-26. Nhánh: `muse/ooxmlkit-bridge-measure` (từ GĐ D `291273ac`).
Cổng kế hoạch GĐ E: bridge test xanh + số đo iPhone thật được ghi lại.
Phần bridge test đã xanh (suite 1666/1666 debug+release). Phần số VM có dưới đây.
**Số iPhone/Mac thật CHƯA có** — cần chủ/máy, xem §3.

## 1. Số đo trên VM (Linux x86_64, 1.5 vCPU, ~8 GB RAM, build release)

### 1a. Mở/sửa/lưu qua bridge JSON — file thật nhỏ (probe `BridgePerfProbeTests`, đã xóa sau khi đo)

| Thao tác | Thời gian | Ghi chú |
|---|---|---|
| `workbook.new` XLSX + sửa 100 ô + lưu | 0.001 + 0.008 + 0.003 s | tạo từ trống |
| `workbook.new` DOCX + thêm bảng 5×4 + danh sách 10 mục + lưu | 0.003 + 0.002 + 0.003 s | tạo từ trống |
| `workbook.new` PPTX + thêm 2 slide + lưu | 0.001 + 0.001 + 0.004 s | tạo từ trống |
| Mở `real/sample-sheet-validation.xlsx` + sửa CF + DV + lưu | 0.019 + 0.001 + 0.002 s | file thật |
| Mở `docx/rich-word.docx` + thêm bảng 3×3 + bình luận + lưu | 0.027 + 0.014 + 0.003 s | file thật |
| Mở `pptx/rich-deck.pptx` + nhân bản slide 0 + lưu | 0.039 + 0.001 + 0.004 s | file thật |

Peak RSS toàn tiến trình probe (6 test): **59.7–65.9 MB** — các thao tác trên file nhỏ
không đẩy RSS vượt baseline của tiến trình test. Kết luận: file nhỏ không cần lazy model.

### 1b. Bench 60 — file tổng hợp XLSX (`ooxml-bench`, median 3 lần chạy)

| Chế độ | 1.01 MB (10.850 hàng) | 9.71 MB (104.501 hàng) |
|---|---|---|
| open-eager | 0.405 s / 57.5 MB | 2.528 s / 379.5 MB |
| open-lazy | 0.002 s / 21.4 MB | 0.007 s / 29.6 MB |
| workbook-eager | 0.677 s / 57.7 MB | 4.848 s / 379.5 MB |
| workbook-lazy | 0.201 s / 39.2 MB | 2.172 s / 194.9 MB |
| sheet-lazy (truy cập sheet) | 0.520 s / 75.7 MB | 5.447 s / 533.6 MB |
| rows-window (đọc 100 hàng) | 0.073 s / 27.6 MB | 0.662 s / 78.5 MB |
| rows-all (đọc hết) | 0.757 s / 31.6 MB | 7.581 s / 79.1 MB |
| save-eager (lưu DOM toàn bộ) | 1.274 s / 108.0 MB | 12.941 s / 868.3 MB |
| save-lazy (lưu DOM toàn bộ) | 1.304 s / 108.3 MB | 12.505 s / 865.6 MB |

Lưu ý: `save-eager`/`save-lazy` ở đây là **lưu DOM toàn bộ**, không phải đường vá
(`xlsx.save` patch). Đường vá 1 ô trên file 10 MB đã đo ở M-5: **2.59 s / 173 MB**
(median 3 lần) — rẻ hơn nhiều. Bridge `sheet.setValues` đi đường vá khi được.

### 1c. Kết luận về lazy model (kế hoạch GĐ E: "lazy model cho soạn thảo nếu số đo cho thấy cần")

- File nhỏ/thật: không cần — mọi thao tác < 0.05 s.
- File lớn (10 MB): mở eager 2.5 s / 380 MB, lưu DOM 13 s / 870 MB — **cần lazy**.
  Nhưng lazy đã có sẵn và đã nối vào bridge: `Workbook(lazyModel)` + `SheetRowReader`
  (`sheet.read` từ lát 301) + đường vá `xlsx.save`. **GĐ E không viết thêm lazy model** —
  app chỉ cần gọi đúng đường lazy đã có khi mở file lớn. Việc còn lại là đo lại các
  đường đó trên iPhone thật (§3) vì iOS giới hạn bộ nhớ app (jetsam) mà VM không mô phỏng.

## 2. Cách chạy lại số VM

```bash
cd ports/ios/OOXMLKit
swift build -c release --product ooxml-bench --scratch-path <dir>
B=<dir>/release/ooxml-bench
$B gen 1000000 /tmp/s1.xlsx; $B gen 10000000 /tmp/s10.xlsx
for f in s1 s10; do for m in zip-list open-eager open-lazy workbook-eager workbook-lazy \
  sheet-lazy rows-window rows-all save-eager save-lazy; do
  for i in 1 2 3; do $B run $m /tmp/$f.xlsx; done; done; done
```

## 3. Phép đo còn cần trên máy thật (cần chủ/máy)

Chạy bằng `scripts/gde-device-measure.sh` (Mac) — bench 60 + (tùy chọn `--full-suite`)
+ LibreOffice mở 11 artifact GĐ E. Phần iPhone cần app host / Xcode, không có script tự động.

### 3a. Mac arm64 (Xcode) — bắt buộc trước khi coi GĐ E khép

1. `bash scripts/gde-device-measure.sh --full-suite` từ gốc worktree → ghi bench 60 +
   full suite release (kỳ vọng 1666 test, 0 failure) + LibreOffice 11/11.
2. Mở 3 file trống `blank.xlsx` / `blank.docx` / `blank.pptx` (fixture GĐ A) bằng
   **Excel/Word/PowerPoint thật** → xác nhận **không có hộp thoại repair**.
   (Đây là mục NOT RUN cuối cùng của "mở bằng Office thật" — treo từ trước GĐ E.)
3. Mở 11 artifact `gđe-*` bằng Office thật, kiểm tra nội dung sửa hiện đúng:
   bảng/danh sách/bình luận/section (DOCX), CF/DV/bảng/pivot/chart (XLSX),
   slide nhân bản có notes + slide thêm từ layout (PPTX).

### 3b. iPhone thật (app host / Xcode Instruments) — bắt buộc trước khi app dùng soạn thảo

1. Mở file XLSX 10 MB (synth-10mb, sinh bằng `ooxml-bench gen`) trong app host →
   ghi **thời gian mở + peak memory** (Instruments → Allocations / Memory gauge).
   So với VM: mở lazy 0.007 s / 30 MB; mở eager 2.5 s / 380 MB.
2. Sửa 100 ô + lưu (đường vá `xlsx.save`) → thời gian + peak memory.
   So với VM (M-5): 2.59 s / 173 MB cho 1 ô trên file 10 MB.
3. Mở DOCX `rich-word.docx` + thêm bảng 5×4 + lưu; mở PPTX `rich-deck.pptx` +
   nhân bản slide + lưu → thời gian + peak memory từng bước.
4. Ghi rõ **mẫu iPhone + iOS + dung lượng RAM** kèm mỗi số (jetsam khác nhau theo máy).
5. Nếu peak memory iPhone vượt ~500 MB khi mở/lưu file 10 MB bằng đường eager/DOM,
   app **phải** dùng đường lazy + vá (đã có sẵn) — không mở eager file lớn trong app.

## 4. Giới hạn còn biết (GĐ E)

- Số VM là Linux x86_64 — không thay thế số arm64 Apple Silicon (CPU, I/O, jetsam khác).
- Chưa mở file nào bằng Word/Excel/PowerPoint thật (chỉ LibreOffice + bộ đọc độc lập).
- `python-pptx` không có trên VM nên `verify_artifacts.py` chỉ kiểm PPTX ở mức zlib/CRC +
  expat — bù bằng LibreOffice 11/11 (xem §3a).
- Bridge `sheet.updatePivotDataSource` dùng tham số `sourceSheet` cho sheet nguồn
  (không dùng `sheet` vì key đó đã chọn sheet chứa pivot) — ghi rõ trong báo cáo GĐ E.
