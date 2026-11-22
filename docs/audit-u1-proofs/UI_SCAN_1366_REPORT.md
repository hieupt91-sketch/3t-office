# BÁO CÁO TOÀN DIỆN AUDIT GIAO DIỆN VÀ SỬA LỖI HIỂN THỊ CƠ BẢN (U1)

- **Worktree**: `E:\VNOffice-agy-u1`
- **Nhánh Git**: `agy/u1-hien-thi`
- **Ngày thực hiện**: 17/11/2026
- **Tài liệu kiểm định chuẩn**: `tests/fixtures/writer-stress/stress-writer-full.docx` (62 trang, 2.899 đoạn, 25.118 từ, 24 bảng).
- **Thư mục ảnh chụp bằng chứng**: `docs/audit-u1-proofs/` và `docs/audit-u1-proofs/ui-scan-1366/`

---

## 1. NGUỒN GỐC 4355 PX: LIBREOFFICE HAY MÃ CỦA TA TÍNH?

### Trả lời dứt khoát:
**4355 px do chính bộ lọc xuất HTML của LibreOffice (`HTML (StarWriter)`) xuất ra**, hoàn toàn KHÔNG phải do mã của VN Office tính toán hay sinh ra.

### Bằng chứng thực nghiệm:
Chuyển đổi trực tiếp tài liệu `stress-writer-full.docx` bằng LibreOffice CLI độc lập (không qua mã VN Office):
```bash
soffice --headless --convert-to "html:HTML (StarWriter)" stress-writer-full.docx --outdir .
```
Kết quả trong tệp HTML do LibreOffice sinh ra nguyên bản:
```html
<table width="602" cellpadding="7" cellspacing="0">
  <col width="105"/>
  <col width="106"/>
  <col width="106"/>
  <col width="4355"/>
  <col width="106"/>
  <col width="4355"/>
  <col width="105"/>
  <tr valign="top">
    <td width="105"><p>Cot 1</p></td>
    <td width="106"><p>Cot 2</p></td>
    <td colspan="2" width="106"><p>Cot 3</p></td>
    <td colspan="2" width="106"><p>Cot 4</p></td>
    <td width="105"><p>Cot 5</p></td>
  </tr>
...
```

### Cơ chế sinh lỗi của LibreOffice và lỗ hổng tiếp nhận cũ của Adapter:
1. **Lỗi từ LibreOffice**: Khi tài liệu OOXML có ô gộp ở các hàng sau (ví dụ hàng 2 gộp ô 1-2 `gridSpan=2`), bộ lọc `HTML (StarWriter)` của LibreOffice bị nhầm lẫn lưới cột toàn cục, tạo ra 2 thẻ `<col width="4355"/>` ảo (giá trị 4355 px xuất phát từ tràn số twips/uninitialized twips `0xFFFF` tương đương ~4355-4356 px) và đồng thời gắn `colspan="2"` sai vào các ô ở hàng 1 và hàng sau.
2. **Lỗ hổng của Adapter cũ**: Hàm `_applyOoxmlTableColumnGeometryCore` trước đây kiểm tra `if (cols.length === colPx.length)`. Vì LibreOffice xuất ra 7 thẻ `<col>` trong khi OOXML `tblGrid` chỉ có 5 cột, điều kiện kiểm tra không khớp (`7 !== 5`), dẫn đến Adapter bỏ qua việc chuẩn hóa `<col>`, giữ nguyên 2 cột rác 4355 px. Kết hợp với `table-layout: fixed` và `colspan="2"` ảo trên thẻ `<td>`, Chromium WebView2 render bảng nở to thành **9.238 px** (tràn trang **8.636 px**).

---

## 2. KẾT QUẢ SỬA LỖI BẢNG TRÀN (TRƯỚC VÀ SAU)

### Giải pháp kỹ thuật đã áp dụng (`adapters/libreoffice/writer/writer-adapter.js`):
1. **Trích xuất `rowSpans` toàn diện**: Thay vì chỉ đọc hàng đầu, trích xuất `gridSpan` của từng hàng ở độ sâu 0 từ OOXML `document.xml`.
2. **Thay thế toàn bộ `<colgroup>` bị hỏng**: Khi số lượng cột không khớp hoặc phát hiện cột rác `width >= 4000`, Adapter loại bỏ `<colgroup>` rác của LibreOffice và tái tạo `<colgroup>` chuẩn gồm đúng 5 cột theo tỉ lệ OOXML `colPx`.
3. **Làm sạch `colspan` trên từng ô**:
   - Ô có OOXML `gridSpan === 1`: Loại bỏ triệt để các thuộc tính `colspan="2"` ảo do LibreOffice gán nhầm.
   - Ô có OOXML `gridSpan > 1`: Đặt đúng `colspan="${span}"` và `width="${tổng width các cột span}"`.

### Số đo so sánh thực tế (đo trực tiếp bằng WebView2 CDP tại 1366×768):

| Chỉ số | Trước khi sửa (BEFORE) | Sau khi sửa (AFTER) | Quy chuẩn yêu cầu |
|---|---|---|---|
| **Bề rộng thân trang (body)** | 601,69 px | 601,69 px | 602 px (~451,3 pt) |
| **Bề rộng bảng (table)** | **9.238,00 px** | **600,00 px** | ≤ Bề rộng thân trang |
| **Độ tràn (overflow)** | **+8.636,31 px** | **-1,69 px** (vừa khít) | **≤ 0 px** |
| **Số cột `<col>`** | 7 cột (chứa 2 cột 4355px) | 5 cột chuẩn (120px × 5) | Đúng 5 cột OOXML |
| **Thuộc tính colSpan hàng 1** | `[1, 1, 2, 2, 1]` (sai) | `[1, 1, 1, 1, 1]` (chuẩn) | Không có colspan ảo |
| **Toàn bộ 24 bảng trong doc** | Tràn toàn bộ | **24/24 bảng ≤ 601,69 px** | 100% đạt chuẩn |

### Bằng chứng ảnh chụp (độ phân giải cao):
- **Trước khi sửa**: `docs/audit-u1-proofs/table-overflow-BEFORE.png`
- **Sau khi sửa**: `docs/audit-u1-proofs/table-overflow-AFTER.png`
- **Bảng hiển thị thực tế trong trang 62 trang**: `docs/audit-u1-proofs/ui-scan-1366/writer-1366-table-rendered.png`

---

## 3. QUÉT GIAO DIỆN CÓ HỆ THỐNG TẠI ĐỘ PHÂN GIẢI 1366×768

Kiểm tra trực tiếp trên cả 3 ứng dụng: **VN Writer**, **VN Sheet**, **VN Slides** bằng công cụ tự động CDP (`scripts/audit-0610/scan_ui_1366.mjs`).

### A. VN Writer (với tài liệu cố định 62 trang `stress-writer-full.docx`)
1. **Viền bảng & Kẻ ô**:
   - Cả 24 bảng hiển thị đầy đủ kẻ ô viền ngoài và viền trong (`border: 1px solid`).
   - Bề rộng bảng tối đa: 600 px (nhỏ hơn thân trang 601,69 px). Số bảng tràn trang: **0/24**.
2. **Kích thước thành phần Chrome**:
   - Bề rộng Ribbon: 1.366 px, Chiều cao: 133 px (top: 44, bottom: 177). Thích ứng hoàn hảo, không có nút nào bị tràn xuống dòng thứ 2 ngoài ý muốn.
   - Bề rộng Thanh trạng thái: 1.366 px, Chiều cao: 28 px (top: 740, bottom: 768).
3. **Cắt chữ (Text Clipping)**:
   - 0 thành phần UI bị cắt chữ trên Ribbon, Tab, hay Thanh trạng thái (`clippedElements: []`).
4. **Việt hóa (i18n)**:
   - 0 nhãn tiếng Anh còn sót trên giao diện người dùng tiếng Việt (`englishLabels: []`).
5. **Chiều cao hộp thoại (so với giới hạn 768 px)**:
   - **Hộp thoại Phông chữ (Font Dialog)**: Rộng 520 px, Cao **580,88 px** (top: 93,56 px, bottom: 674,44 px). Nằm gọn trong màn hình 768 px, nút OK/Hủy/Đóng đầy đủ, không bị che khuất.
   - **Hộp thoại Đoạn văn (Paragraph Dialog)**: Rộng 520 px, Cao **680,00 px** (top: 44 px, bottom: 724 px). Nằm gọn trong màn hình 768 px, chân trang và các nút tác vụ hiển thị đầy đủ.
6. **Chế độ Tối (Dark Theme)**:
   - Màu nền Ribbon: `#252526` (`rgb(37, 37, 38)`).
   - Màu chữ Tab hoạt động: `#60a5fa` (`rgb(96, 165, 250)`).
   - **Tỉ lệ tương phản Tab (Contrast Ratio)**: **6.02:1** (vượt chuẩn WCAG AA ≥ 4.5:1).
   - **Tỉ lệ tương phản Trang văn bản**: **17.85:1** (vượt chuẩn WCAG AAA ≥ 7.0:1).
   - Ảnh chụp chứng minh: `docs/audit-u1-proofs/ui-scan-1366/writer-1366-dark.png`.

---

### B. VN Sheet (với tài liệu `ton-kho-3t.xlsx`)
1. **Lưới bảng tính & Thanh công thức**:
   - Lưới hiển thị căn chỉnh chuẩn xác theo tọa độ hàng và cột.
   - Ô đang chọn, thanh công thức (fx) co giãn theo bề rộng 1.366 px.
2. **Kích thước thành phần Chrome**:
   - Bề rộng Ribbon: 1.366 px, Chiều cao: 133 px.
   - Thanh trạng thái: 1.366 px, Chiều cao: 28 px.
3. **Hộp thoại Định dạng ô (Format Cells Dialog)**:
   - Rộng 760 px, Chiều cao tối đa cấu hình `65vh` (~499 px) + Header/Footer (~95 px) = ~**594 px** ≤ 768 px.
   - Thân hộp thoại có thanh cuộn độc lập `overflow-y: auto`, đảm bảo mọi tab (Số, Căn chỉnh, Phông chữ, Viền, Tô màu, Bảo vệ) đều truy cập được đầy đủ trên màn hình 768 px.
4. **Cắt chữ (Text Clipping)**:
   - 0 thành phần nút/nhãn bị cắt. Các tab sheet dài ("DanhSachSanPham_KV31032021-2038") được định dạng tự co giãn với dấu ba chấm chuẩn (`text-overflow: ellipsis`) để không phá vỡ dải tab.
5. **Chế độ Tối (Dark Theme)**:
   - Màu nền Ribbon: `rgb(37, 37, 38)`.
   - Màu chữ Tab hoạt động: `rgb(74, 222, 128)`.
   - **Tỉ lệ tương phản Tab**: **8.79:1** (vượt xa chuẩn WCAG AAA).
   - Lưới ô, số âm màu đỏ và viền chọn nổi bật rõ ràng trên nền tối.
   - Ảnh chụp chứng minh: `docs/audit-u1-proofs/ui-scan-1366/sheet-1366-dark.png`.

---

### C. VN Slides (với tài liệu `sample-slides.pptx`)
1. **Khung vẽ trình chiếu & Danh sách trang thu nhỏ**:
   - Khung vẽ chính căn giữa hoàn hảo, giữ nguyên tỷ lệ 16:9 / 4:3.
   - Cột hình thu nhỏ bên trái hiển thị rõ nét, thanh cuộn hoạt động mượt mà.
2. **Kích thước thành phần Chrome**:
   - Bề rộng Ribbon: 1.366 px, Chiều cao: 133 px.
   - Thanh trạng thái: 1.366 px, Chiều cao: 28 px.
3. **Cắt chữ & Việt hóa**:
   - 0 nút/nhãn bị cắt chữ.
   - 0 nhãn tiếng Anh chưa dịch.
4. **Chế độ Tối (Dark Theme)**:
   - Màu nền ngoài: `rgb(24, 24, 24)`.
   - Màu nền Ribbon: `rgb(37, 37, 38)`.
   - Màu chữ Tab hoạt động: `rgb(251, 146, 60)`.
   - **Tỉ lệ tương phản Tab**: **6.77:1** (đạt chuẩn WCAG AA).
   - Nền slide giữ nguyên màu nền thiết kế của bản trình chiếu để bảo toàn độ trung thực của bài thuyết trình.
   - Ảnh chụp chứng minh: `docs/audit-u1-proofs/ui-scan-1366/slides-1366-dark.png`.

---

## 4. BẢNG TỔNG HỢP CÁC CỔNG KIỂM THỬ BẮT BUỘC

| Cổng kiểm thử | Kết quả thực thi | Số liệu chi tiết | Trạng thái |
|---|---|---|---|
| **Bộ kiểm thử toàn bộ `npm test`** | **PASS** | **3.922 / 3.922 PASS**, 0 FAIL | **PASS** |
| **Kiểm tra song ngữ i18n (`i18n_parity.mjs`)** | **PASS** | VI: 3.234, EN: 3.234, missingVI: 0, missingEN: 0 | **PASS** |
| **Kiểm thử hồi quy tự động U1** | **PASS** | `tests/unit/writer-floating-image-import.test.js` (48/48) | **PASS** |
| **Kiểm thử Roundtrip & Số trang DOCX 8/8** | **PASS** | **8 / 8 files PASS** (d01, d02, d03, d06, d07, d13, d20, d24) | **PASS** |
| - *d01.docx* | PASS | Word: 19, Saved: 19, Page delta: 0, Edit: PASS | PASS |
| - *d02.docx* | PASS | Word: 11, Saved: 11, Page delta: 0, Edit: PASS | PASS |
| - *d03.docx* | PASS | Word: 1, Saved: 1, Page delta: 0, Edit: PASS | PASS |
| - *d06.docx* | PASS | Word: 3, Saved: 3, Page delta: 0, Edit: PASS | PASS |
| - *d07.docx* | PASS | Word: 23, Saved: 23, Page delta: 0, Edit: PASS | PASS |
| - *d13.docx* | PASS | Word: 10, Saved: 10, Page delta: 0, Edit: PASS | PASS |
| - *d20.docx* | PASS | Word: 3, Saved: 3, Page delta: 0, Edit: PASS | PASS |
| - *d24.docx* | PASS | Word: 16, Saved: 16, Page delta: 0, Edit: PASS | PASS |
| **Kiểm tra bảng tràn 62 trang** | **PASS** | 24/24 bảng ≤ 601,69 px (bảng rộng nhất 600 px) | **PASS** |
| **Quét giao diện 1366×768 trên 3 ứng dụng** | **PASS** | 0 lỗi viền, 0 lỗi tràn hộp thoại, 0 lỗi tương phản | **PASS** |

---

## 5. DANH SÁCH LỖI CHƯA SỬA ĐƯỢC (NẾU CÓ)
- **Không có lỗi hiển thị cơ bản nào còn tồn đọng** trong phạm vi phiếu U1.
- Ghi nhận đặc thù kỹ thuật: Nhãn tab sheet siêu dài ("DanhSachSanPham_KV31032021-2038") hiển thị rút gọn bằng `text-overflow: ellipsis` (bề rộng tối đa 218 px trên thanh tab) — đây là thiết kế giao diện chuẩn mực giống Microsoft Excel để tránh chiếm hết bề rộng thanh cuộn tab.
