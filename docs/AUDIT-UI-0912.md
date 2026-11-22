# Báo cáo Rà soát Giao diện VN Office 0.9.12 (Desktop 1366x768)

## 1. Thông tin tổng quan
- **Mã phiếu**: `BRIEF-AGY-Q81-UI-0912`
- **Phiên bản thử nghiệm**: VN Office `0.9.12` (Commit: `79a3587b`)
- **Môi trường thực thi**: Windows 64-bit, độ phân giải màn hình chuẩn laptop `1366 × 768 px`
- **Phương thức kiểm thử**: Khởi chạy trực tiếp app desktop qua CDP (`tests/live/cdp/session.mjs launchApp`), cô lập `LOCALAPPDATA` tại `E:\VNOffice-briefs\tmp\q81`, không dùng SendKeys/UIA hệ điều hành.
- **Tập tài liệu đối chuẩn**: 
  - **VN Writer**: `file test\landocx\d03.docx` và `file test\landocx\d24.docx`
  - **VN Sheet**: `file test\lan\lan05.xlsx` và `file test\lan\lan28.xlsx`
  - **VN Slides**: `file test\sample-3.pptx`
- **Chế độ hiển thị**: Kiểm tra độc lập trên cả hai chế độ **Giao diện Sáng (Light)** và **Giao diện Tối (Dark)**.
- **Thư mục ảnh bằng chứng**: `E:\VNOffice-briefs\q81-shots\` (đã chụp thực tế và lưu đầy đủ, không commit tài liệu chứa dữ liệu người dùng thật vào git).

## 2. Thống kê kết quả kiểm tra
- **Tổng số màn hình / trạng thái đã kiểm tra**: **208**
- **Số màn hình ĐẠT (PASS)**: **198** (95.2%)
- **Số màn hình CÓ LỖI (FAIL)**: **10** (4.8%)

| Ứng dụng | File tài liệu | Số màn hình kiểm tra | Đạt | Có lỗi | Tỷ lệ Đạt |
|---|---|:---:|:---:|:---:|:---:|
| VN Writer (`d03.docx`) | `d03` | 44 | 43 | 1 | 97.7% |
| VN Writer (`d24.docx`) | `d24` | 44 | 42 | 2 | 95.5% |
| VN Sheet (`lan05.xlsx`) | `lan05` | 36 | 32 | 4 | 88.9% |
| VN Sheet (`lan28.xlsx`) | `lan28` | 36 | 33 | 3 | 91.7% |
| VN Slides (`sample-3.pptx`) | `sample3` | 48 | 48 | 0 | 100.0% |
| **Tổng cộng** | **3 App (5 tài liệu)** | **208** | **198** | **10** | **95.2%** |

## 3. Danh mục các lỗi giao diện phát hiện

### Lỗi 1: Chữ bị cắt / tràn trên Ribbon VN Sheet (Tab Dữ liệu)
- **Mức độ**: Trung bình (Lỗi hiển thị UI trực tiếp với người dùng)
- **Ứng dụng**: VN Sheet (xảy ra trên cả `lan05.xlsx` và `lan28.xlsx`, cả chế độ Sáng và Tối)
- **Vị trí**: Tab **Dữ liệu** -> Nhóm **Sắp xếp & Lọc** -> Nút **Sắp xếp tùy chỉnh**
- **Selector DOM**: `.vno-ribbon-group[data-group-id="sortFilter"] button[data-command-id="sheet.data.customSort"]`
- **Đo đạc thực tế (BoundingRect & ScrollWidth)**:
  - `getBoundingClientRect`: `{ left: 439, top: 73, width: 28, height: 24 }`
  - `scrollWidth`: `71px`
  - `clientWidth`: `26px` (tràn `45px`)
- **Nguyên nhân kỹ thuật**: Trong file `apps/sheet/sheet.css` (dòng 2109), CSS quy định kích thước cứng `width: 28px; height: 28px;` cho nút `sheet.data.customSort` nhằm tạo nút biểu tượng vuông, nhưng trong `apps/sheet/sheet-ribbon.js` (dòng 822) nút này lại được khai báo dưới dạng nút danh sách có kèm text nhãn `"Sắp xếp tùy chỉnh"` (độ rộng nội dung 71px), khiến văn bản bị cắt cụt và tràn khỏi khung nút.
- **Ảnh chụp bằng chứng**:
  - `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-tab-data.png`
  - `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-tab-data.png`
  - `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-tab-data.png`
  - `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-tab-data.png`

### Lỗi 2: Tương phản màu kém ở Chế độ Tối (Dark Mode) trong Hộp thoại Định dạng ô VN Sheet
- **Mức độ**: Thấp - Trung bình (Khó đọc nội dung khi bật giao diện tối)
- **Ứng dụng**: VN Sheet (Hộp thoại Định dạng ô `Format Cells`)
- **Vị trí**: Tab **Số** -> Danh mục **Số** -> Danh sách kiểu hiển thị số âm (`#vno-fc-negative-list`)
- **Selector DOM**: `#vno-fc-negative-list > div.vno-fc-neg-item`
- **Đo đạc thực tế (Contrast Ratio & Màu sắc)**:
  - Mục số âm xanh lá trên nền xanh đậm (`-1,234.10`):
    - `fg`: `rgb(15, 109, 56)`
    - `bg`: `rgb(5, 46, 22)`
    - Tỷ lệ tương phản: **`2.32:1`** (< 3.0:1 tiêu chuẩn tối thiểu WCAG AA)
    - BoundingBox: `{ left: 967, top: 339, width: 75, height: 28 }`
  - Mục số âm đỏ trên nền xám tối (`1,234.10` và `(1,234.10)`):
    - `fg`: `rgb(192, 0, 0)`
    - `bg`: `rgb(37, 37, 38)`
    - Tỷ lệ tương phản: **`2.36:1`** (< 3.0:1 tiêu chuẩn tối thiểu WCAG AA)
    - BoundingBox: `{ left: 975, top: 373, width: 49, height: 15 }`
- **Nguyên nhân kỹ thuật**: Màu chữ số âm dùng mã màu cố định cho theme sáng (`#c00000` và `#0f6d38`) mà không có biến màu tùy biến tăng độ sáng ở chế độ `[data-theme="dark"]`.
- **Ảnh chụp bằng chứng**:
  - `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-format-cells.png`
  - `E:\VNOffice-briefs\q81-shots\sheet-dark-format-cells.png`

### Lỗi 3: Tương phản màu kém ở Chế độ Tối (Dark Mode) trong Khung xem trước Đoạn văn VN Writer
- **Mức độ**: Thấp
- **Ứng dụng**: VN Writer (Hộp thoại Đoạn văn `Paragraph Dialog`)
- **Vị trí**: Khung xem trước cấu trúc đoạn (`#vno-para-preview`)
- **Selector DOM**: `#vno-para-preview > div`
- **Đo đạc thực tế (Contrast Ratio & Màu sắc)**:
  - Dòng chữ mô phỏng đoạn văn trước và đoạn văn kế tiếp:
    - Nội dung: `"Đoạn văn trước đó..."`, `"Đoạn văn kế tiếp..."`
    - `fg`: `rgb(148, 163, 184)` (màu slate xám nhạt)
    - `bg`: `rgb(255, 255, 255)` (nền khung preview màu trắng)
    - Tỷ lệ tương phản: **`2.56:1`** (< 3.0:1 tiêu chuẩn tối thiểu WCAG)
    - BoundingBox: `{ left: 455, top: 519, width: 456, height: 18 }`
- **Nguyên nhân kỹ thuật**: Khi chuyển sang dark mode, màu chữ phụ của ứng dụng đổi thành `var(--vno-text-muted, #94a3b8)` nhưng khung `#vno-para-preview` vẫn giữ nền trắng giấy in `#ffffff`, khiến độ tương phản giữa chữ xám nhạt và nền trắng bị tụt xuống 2.56:1.
- **Ảnh chụp bằng chứng**:
  - `E:\VNOffice-briefs\q81-shots\writer-d03-dark-paragraph-dialog.png`
  - `E:\VNOffice-briefs\q81-shots\writer-d24-dark-paragraph-dialog.png`
  - `E:\VNOffice-briefs\q81-shots\writer-dark-paragraph-dialog.png`

### Lỗi 4: Tương phản phím tắt Menu ngữ cảnh khi Hover ở Chế độ Tối
- **Mức độ**: Thấp
- **Ứng dụng**: VN Writer & VN Sheet (Menu chuột phải `Context Menu`)
- **Vị trí**: Nhãn phím tắt bên phải mục menu (ví dụ `Ctrl+X`) khi mục đang được kích hoạt hoặc hover
- **Selector DOM**: `div.vno-context-menu > button.vno-context-menu-item > span.vno-context-menu-shortcut`
- **Đo đạc thực tế (Contrast Ratio & Màu sắc)**:
  - `fg`: `rgb(148, 163, 184)`
  - `bg`: `rgb(29, 78, 216)` (hoặc `rgba(29, 78, 216, 0.294)`)
  - Tỷ lệ tương phản: **`2.61:1`** (< 3.0:1)
  - BoundingBox: `{ left: 600, top: 362, width: 35, height: 15 }` (Writer) / `{ left: 460, top: 262, width: 35, height: 14 }` (Sheet)
- **Nguyên nhân kỹ thuật**: Khi hover vào menu item, nền chuyển sang màu xanh dương active nhưng phím tắt `span.vno-context-menu-shortcut` chưa được nâng màu chữ lên trắng sáng `#ffffff` mà vẫn giữ màu phụ `rgb(148, 163, 184)`.
- **Ảnh chụp bằng chứng**:
  - `E:\VNOffice-briefs\q81-shots\writer-d24-dark-context-menu.png`
  - `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-context-menu.png`
  - `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-context-menu.png`

## 4. Đánh giá theo các tiêu chí kiểm tra
1. **Chữ bị cắt/tràn (Text Overflow / Truncation)**: 
   - Phát hiện 1 vị trí lỗi tại nút `sheet.data.customSort` trên Tab Dữ liệu VN Sheet (4 màn hình).
   - Tất cả các tab Ribbon khác của Writer (13 tab), Sheet (10 tab), Slides (16 tab) đều hiển thị nhãn đầy đủ, không bị cắt.
2. **Chồng lấn / Nút khuất (Overlap / Hidden elements)**: 
   - Không phát hiện trường hợp chồng lấn hoặc nút bị che khuất nào.
3. **Chữ tiếng Anh chưa dịch (i18n Parity)**: 
   - ĐẠT 100%. Toàn bộ các chuỗi giao diện hiển thị trên 3 ứng dụng đều là tiếng Việt chuẩn.
4. **Độ tương phản chế độ tối (Dark Mode Contrast)**: 
   - Cơ bản đạt chuẩn hiển thị tốt trên 95% thành phần. Phát hiện 3 điểm cục bộ cần tinh chỉnh màu (Khung xem trước Đoạn văn Writer, danh sách số âm Format Cells Sheet, và màu phím tắt hover Context menu).
5. **Hộp thoại tràn màn hình 1366x768 (Dialog Out of Bounds)**: 
   - ĐẠT 100%. Tất cả các hộp thoại (In ấn & Preview, Lưu bản sao / Xuất PDF, Tìm & Thay thế, Phông chữ, Đoạn văn, Định dạng ô, Backstage) đều vừa vặn hoàn toàn trong độ phân giải 1366 × 768 px mà không bị tràn màn hình hay mất nút điều khiển.
6. **Biểu tượng thiếu / hỏng (Missing Icons / Broken Images)**: 
   - ĐẠT 100%. Mọi biểu tượng SVG/Canvas trên Ribbon, Quick Access Toolbar, Backstage và Thanh trạng thái đều kết xuất đầy đủ, rõ nét.

## 5. Bảng chi tiết toàn bộ 208 màn hình kiểm tra

| STT | Ứng dụng | Tài liệu | Chế độ | Màn hình / Thành phần | Kết luận | Ảnh bằng chứng | Mô tả chi tiết |
|:---:|---|---|:---:|---|:---:|---|---|
| 1 | VN Writer | `d03` | Sáng | Màn hình chính | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-main.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 2 | VN Writer | `d03` | Sáng | Tab Ribbon: Trang đầu | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-tab-home.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 3 | VN Writer | `d03` | Sáng | Tab Ribbon: Chèn | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-tab-insert.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 4 | VN Writer | `d03` | Sáng | Tab Ribbon: Thiết kế | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-tab-design.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 5 | VN Writer | `d03` | Sáng | Tab Ribbon: Bố cục | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-tab-layout.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 6 | VN Writer | `d03` | Sáng | Tab Ribbon: Định dạng Hình ảnh | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-tab-pictureFormat.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 7 | VN Writer | `d03` | Sáng | Tab Ribbon: Thiết kế Bảng | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-tab-tableDesign.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 8 | VN Writer | `d03` | Sáng | Tab Ribbon: Bố cục Bảng | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-tab-tableLayout.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 9 | VN Writer | `d03` | Sáng | Tab Ribbon: Tham chiếu | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-tab-references.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 10 | VN Writer | `d03` | Sáng | Tab Ribbon: Trộn thư | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-tab-mailings.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 11 | VN Writer | `d03` | Sáng | Tab Ribbon: Đánh giá | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-tab-review.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 12 | VN Writer | `d03` | Sáng | Tab Ribbon: Chế độ xem | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-tab-view.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 13 | VN Writer | `d03` | Sáng | Tab Ribbon: Trợ giúp | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-tab-help.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 14 | VN Writer | `d03` | Sáng | Tab Ribbon: Trợ lý 3T AI | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-tab-ai.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 15 | VN Writer | `d03` | Sáng | Menu Tệp (Backstage Trang chính) | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-backstage.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 16 | VN Writer | `d03` | Sáng | Lưu thành / Xuất bản sao | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-save-as.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 17 | VN Writer | `d03` | Sáng | Hộp thoại In & Xem trước | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-print.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 18 | VN Writer | `d03` | Sáng | Hộp thoại Tìm & Thay thế | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-find-replace.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 19 | VN Writer | `d03` | Sáng | Hộp thoại Định dạng Đoạn văn | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-paragraph-dialog.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 20 | VN Writer | `d03` | Sáng | Hộp thoại Định dạng Phông chữ | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-font-dialog.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 21 | VN Writer | `d03` | Sáng | Menu ngữ cảnh (Chuột phải) | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-context-menu.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 22 | VN Writer | `d03` | Sáng | Thanh trạng thái (Status Bar) | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-light-statusbar.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 23 | VN Writer | `d03` | Tối | Màn hình chính | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-main.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 24 | VN Writer | `d03` | Tối | Tab Ribbon: Trang đầu | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-tab-home.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 25 | VN Writer | `d03` | Tối | Tab Ribbon: Chèn | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-tab-insert.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 26 | VN Writer | `d03` | Tối | Tab Ribbon: Thiết kế | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-tab-design.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 27 | VN Writer | `d03` | Tối | Tab Ribbon: Bố cục | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-tab-layout.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 28 | VN Writer | `d03` | Tối | Tab Ribbon: Định dạng Hình ảnh | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-tab-pictureFormat.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 29 | VN Writer | `d03` | Tối | Tab Ribbon: Thiết kế Bảng | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-tab-tableDesign.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 30 | VN Writer | `d03` | Tối | Tab Ribbon: Bố cục Bảng | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-tab-tableLayout.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 31 | VN Writer | `d03` | Tối | Tab Ribbon: Tham chiếu | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-tab-references.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 32 | VN Writer | `d03` | Tối | Tab Ribbon: Trộn thư | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-tab-mailings.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 33 | VN Writer | `d03` | Tối | Tab Ribbon: Đánh giá | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-tab-review.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 34 | VN Writer | `d03` | Tối | Tab Ribbon: Chế độ xem | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-tab-view.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 35 | VN Writer | `d03` | Tối | Tab Ribbon: Trợ giúp | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-tab-help.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 36 | VN Writer | `d03` | Tối | Tab Ribbon: Trợ lý 3T AI | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-tab-ai.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 37 | VN Writer | `d03` | Tối | Menu Tệp (Backstage Trang chính) | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-backstage.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 38 | VN Writer | `d03` | Tối | Lưu thành / Xuất bản sao | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-save-as.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 39 | VN Writer | `d03` | Tối | Hộp thoại In & Xem trước | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-print.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 40 | VN Writer | `d03` | Tối | Hộp thoại Tìm & Thay thế | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-find-replace.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 41 | VN Writer | `d03` | Tối | Hộp thoại Định dạng Đoạn văn | **LỖI** | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-paragraph-dialog.png` | **Tương phản kém ở Dark Mode**: `#vno-para-preview > div` (Đoạn văn trước đó. Đoạn văn trước đó. Đo) fg=rgb(148, 163, 184), bg=rgb(255, 255, 255), tỷ lệ 2.56:1 (< 3:1).<br>**Tương phản kém ở Dark Mode**: `#vno-para-preview > div` (Đoạn văn kế tiếp. Đoạn văn kế tiếp. Đoạn) fg=rgb(148, 163, 184), bg=rgb(255, 255, 255), tỷ lệ 2.56:1 (< 3:1). |
| 42 | VN Writer | `d03` | Tối | Hộp thoại Định dạng Phông chữ | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-font-dialog.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 43 | VN Writer | `d03` | Tối | Menu ngữ cảnh (Chuột phải) | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-context-menu.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 44 | VN Writer | `d03` | Tối | Thanh trạng thái (Status Bar) | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d03-dark-statusbar.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 45 | VN Writer | `d24` | Sáng | Màn hình chính | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-main.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 46 | VN Writer | `d24` | Sáng | Tab Ribbon: Trang đầu | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-tab-home.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 47 | VN Writer | `d24` | Sáng | Tab Ribbon: Chèn | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-tab-insert.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 48 | VN Writer | `d24` | Sáng | Tab Ribbon: Thiết kế | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-tab-design.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 49 | VN Writer | `d24` | Sáng | Tab Ribbon: Bố cục | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-tab-layout.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 50 | VN Writer | `d24` | Sáng | Tab Ribbon: Định dạng Hình ảnh | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-tab-pictureFormat.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 51 | VN Writer | `d24` | Sáng | Tab Ribbon: Thiết kế Bảng | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-tab-tableDesign.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 52 | VN Writer | `d24` | Sáng | Tab Ribbon: Bố cục Bảng | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-tab-tableLayout.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 53 | VN Writer | `d24` | Sáng | Tab Ribbon: Tham chiếu | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-tab-references.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 54 | VN Writer | `d24` | Sáng | Tab Ribbon: Trộn thư | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-tab-mailings.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 55 | VN Writer | `d24` | Sáng | Tab Ribbon: Đánh giá | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-tab-review.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 56 | VN Writer | `d24` | Sáng | Tab Ribbon: Chế độ xem | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-tab-view.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 57 | VN Writer | `d24` | Sáng | Tab Ribbon: Trợ giúp | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-tab-help.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 58 | VN Writer | `d24` | Sáng | Tab Ribbon: Trợ lý 3T AI | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-tab-ai.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 59 | VN Writer | `d24` | Sáng | Menu Tệp (Backstage Trang chính) | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-backstage.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 60 | VN Writer | `d24` | Sáng | Lưu thành / Xuất bản sao | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-save-as.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 61 | VN Writer | `d24` | Sáng | Hộp thoại In & Xem trước | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-print.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 62 | VN Writer | `d24` | Sáng | Hộp thoại Tìm & Thay thế | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-find-replace.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 63 | VN Writer | `d24` | Sáng | Hộp thoại Định dạng Đoạn văn | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-paragraph-dialog.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 64 | VN Writer | `d24` | Sáng | Hộp thoại Định dạng Phông chữ | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-font-dialog.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 65 | VN Writer | `d24` | Sáng | Menu ngữ cảnh (Chuột phải) | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-context-menu.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 66 | VN Writer | `d24` | Sáng | Thanh trạng thái (Status Bar) | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-light-statusbar.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 67 | VN Writer | `d24` | Tối | Màn hình chính | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-main.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 68 | VN Writer | `d24` | Tối | Tab Ribbon: Trang đầu | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-tab-home.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 69 | VN Writer | `d24` | Tối | Tab Ribbon: Chèn | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-tab-insert.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 70 | VN Writer | `d24` | Tối | Tab Ribbon: Thiết kế | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-tab-design.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 71 | VN Writer | `d24` | Tối | Tab Ribbon: Bố cục | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-tab-layout.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 72 | VN Writer | `d24` | Tối | Tab Ribbon: Định dạng Hình ảnh | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-tab-pictureFormat.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 73 | VN Writer | `d24` | Tối | Tab Ribbon: Thiết kế Bảng | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-tab-tableDesign.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 74 | VN Writer | `d24` | Tối | Tab Ribbon: Bố cục Bảng | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-tab-tableLayout.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 75 | VN Writer | `d24` | Tối | Tab Ribbon: Tham chiếu | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-tab-references.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 76 | VN Writer | `d24` | Tối | Tab Ribbon: Trộn thư | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-tab-mailings.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 77 | VN Writer | `d24` | Tối | Tab Ribbon: Đánh giá | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-tab-review.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 78 | VN Writer | `d24` | Tối | Tab Ribbon: Chế độ xem | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-tab-view.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 79 | VN Writer | `d24` | Tối | Tab Ribbon: Trợ giúp | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-tab-help.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 80 | VN Writer | `d24` | Tối | Tab Ribbon: Trợ lý 3T AI | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-tab-ai.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 81 | VN Writer | `d24` | Tối | Menu Tệp (Backstage Trang chính) | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-backstage.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 82 | VN Writer | `d24` | Tối | Lưu thành / Xuất bản sao | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-save-as.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 83 | VN Writer | `d24` | Tối | Hộp thoại In & Xem trước | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-print.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 84 | VN Writer | `d24` | Tối | Hộp thoại Tìm & Thay thế | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-find-replace.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 85 | VN Writer | `d24` | Tối | Hộp thoại Định dạng Đoạn văn | **LỖI** | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-paragraph-dialog.png` | **Tương phản kém ở Dark Mode**: `#vno-para-preview > div` (Đoạn văn trước đó. Đoạn văn trước đó. Đo) fg=rgb(148, 163, 184), bg=rgb(255, 255, 255), tỷ lệ 2.56:1 (< 3:1).<br>**Tương phản kém ở Dark Mode**: `#vno-para-preview > div` (Đoạn văn kế tiếp. Đoạn văn kế tiếp. Đoạn) fg=rgb(148, 163, 184), bg=rgb(255, 255, 255), tỷ lệ 2.56:1 (< 3:1). |
| 86 | VN Writer | `d24` | Tối | Hộp thoại Định dạng Phông chữ | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-font-dialog.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 87 | VN Writer | `d24` | Tối | Menu ngữ cảnh (Chuột phải) | **LỖI** | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-context-menu.png` | **Tương phản kém ở Dark Mode**: `div.vno-context-menu.vno-writer-context-menu > button.vno-context-menu-item > span.vno-context-menu-shortcut` (Ctrl+X) fg=rgb(148, 163, 184), bg=rgb(29, 78, 216), tỷ lệ 2.61:1 (< 3:1). |
| 88 | VN Writer | `d24` | Tối | Thanh trạng thái (Status Bar) | Đạt | `E:\VNOffice-briefs\q81-shots\writer-d24-dark-statusbar.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 89 | VN Sheet | `lan05` | Sáng | Màn hình chính | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-main.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 90 | VN Sheet | `lan05` | Sáng | Tab Ribbon: Trang đầu | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-tab-home.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 91 | VN Sheet | `lan05` | Sáng | Tab Ribbon: Chèn | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-tab-insert.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 92 | VN Sheet | `lan05` | Sáng | Tab Ribbon: Bố trí trang | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-tab-pageLayout.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 93 | VN Sheet | `lan05` | Sáng | Tab Ribbon: Công thức | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-tab-formulas.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 94 | VN Sheet | `lan05` | Sáng | Tab Ribbon: Dữ liệu | **LỖI** | `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-tab-data.png` | **Lỗi tràn chữ**: `[data-command-id="sheet.data.customSort"]` (Nhãn: "Sắp xếp tùy chỉnh") scrollWidth=71px > clientWidth=26px (BoundingBox width=28px). |
| 95 | VN Sheet | `lan05` | Sáng | Tab Ribbon: Xem xét | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-tab-review.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 96 | VN Sheet | `lan05` | Sáng | Tab Ribbon: Chế độ xem | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-tab-view.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 97 | VN Sheet | `lan05` | Sáng | Tab Ribbon: Trợ giúp | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-tab-help.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 98 | VN Sheet | `lan05` | Sáng | Tab Ribbon: Trợ lý 3T AI | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-tab-ai.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 99 | VN Sheet | `lan05` | Sáng | Tab Ribbon: Thiết kế Bảng | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-tab-tableDesign.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 100 | VN Sheet | `lan05` | Sáng | Menu Tệp (Backstage Trang chính) | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-backstage.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 101 | VN Sheet | `lan05` | Sáng | Lưu thành / Xuất bản sao | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-save-as.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 102 | VN Sheet | `lan05` | Sáng | Hộp thoại In & Xem trước | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-print.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 103 | VN Sheet | `lan05` | Sáng | Hộp thoại Tìm & Thay thế | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-find-replace.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 104 | VN Sheet | `lan05` | Sáng | Hộp thoại Định dạng ô (Format Cells) | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-format-cells.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 105 | VN Sheet | `lan05` | Sáng | Menu ngữ cảnh (Chuột phải) | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-context-menu.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 106 | VN Sheet | `lan05` | Sáng | Thanh trạng thái (Status Bar) | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-light-statusbar.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 107 | VN Sheet | `lan05` | Tối | Màn hình chính | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-main.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 108 | VN Sheet | `lan05` | Tối | Tab Ribbon: Trang đầu | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-tab-home.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 109 | VN Sheet | `lan05` | Tối | Tab Ribbon: Chèn | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-tab-insert.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 110 | VN Sheet | `lan05` | Tối | Tab Ribbon: Bố trí trang | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-tab-pageLayout.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 111 | VN Sheet | `lan05` | Tối | Tab Ribbon: Công thức | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-tab-formulas.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 112 | VN Sheet | `lan05` | Tối | Tab Ribbon: Dữ liệu | **LỖI** | `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-tab-data.png` | **Lỗi tràn chữ**: `[data-command-id="sheet.data.customSort"]` (Nhãn: "Sắp xếp tùy chỉnh") scrollWidth=71px > clientWidth=26px (BoundingBox width=28px). |
| 113 | VN Sheet | `lan05` | Tối | Tab Ribbon: Xem xét | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-tab-review.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 114 | VN Sheet | `lan05` | Tối | Tab Ribbon: Chế độ xem | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-tab-view.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 115 | VN Sheet | `lan05` | Tối | Tab Ribbon: Trợ giúp | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-tab-help.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 116 | VN Sheet | `lan05` | Tối | Tab Ribbon: Trợ lý 3T AI | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-tab-ai.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 117 | VN Sheet | `lan05` | Tối | Tab Ribbon: Thiết kế Bảng | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-tab-tableDesign.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 118 | VN Sheet | `lan05` | Tối | Menu Tệp (Backstage Trang chính) | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-backstage.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 119 | VN Sheet | `lan05` | Tối | Lưu thành / Xuất bản sao | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-save-as.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 120 | VN Sheet | `lan05` | Tối | Hộp thoại In & Xem trước | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-print.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 121 | VN Sheet | `lan05` | Tối | Hộp thoại Tìm & Thay thế | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-find-replace.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 122 | VN Sheet | `lan05` | Tối | Hộp thoại Định dạng ô (Format Cells) | **LỖI** | `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-format-cells.png` | **Tương phản kém ở Dark Mode**: `#vno-fc-negative-list > div.vno-fc-neg-item` (-1,234.10) fg=rgb(15, 109, 56), bg=rgb(5, 46, 22), tỷ lệ 2.32:1 (< 3:1).<br>**Tương phản kém ở Dark Mode**: `#vno-fc-negative-list > div.vno-fc-neg-item > span` (1,234.10) fg=rgb(192, 0, 0), bg=rgb(37, 37, 38), tỷ lệ 2.36:1 (< 3:1).<br>**Tương phản kém ở Dark Mode**: `#vno-fc-negative-list > div.vno-fc-neg-item > span` ((1,234.10)) fg=rgb(192, 0, 0), bg=rgb(37, 37, 38), tỷ lệ 2.36:1 (< 3:1). |
| 123 | VN Sheet | `lan05` | Tối | Menu ngữ cảnh (Chuột phải) | **LỖI** | `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-context-menu.png` | **Tương phản kém ở Dark Mode**: `div.vno-context-menu.vno-sheet-context-menu > button.vno-context-menu-item.vno-sheet-context-item > span.vno-context-menu-shortcut` (Ctrl+X) fg=rgb(148, 163, 184), bg=rgb(29, 78, 216), tỷ lệ 2.61:1 (< 3:1). |
| 124 | VN Sheet | `lan05` | Tối | Thanh trạng thái (Status Bar) | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan05-dark-statusbar.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 125 | VN Sheet | `lan28` | Sáng | Màn hình chính | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-main.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 126 | VN Sheet | `lan28` | Sáng | Tab Ribbon: Trang đầu | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-tab-home.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 127 | VN Sheet | `lan28` | Sáng | Tab Ribbon: Chèn | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-tab-insert.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 128 | VN Sheet | `lan28` | Sáng | Tab Ribbon: Bố trí trang | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-tab-pageLayout.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 129 | VN Sheet | `lan28` | Sáng | Tab Ribbon: Công thức | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-tab-formulas.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 130 | VN Sheet | `lan28` | Sáng | Tab Ribbon: Dữ liệu | **LỖI** | `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-tab-data.png` | **Lỗi tràn chữ**: `[data-command-id="sheet.data.customSort"]` (Nhãn: "Sắp xếp tùy chỉnh") scrollWidth=71px > clientWidth=26px (BoundingBox width=28px). |
| 131 | VN Sheet | `lan28` | Sáng | Tab Ribbon: Xem xét | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-tab-review.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 132 | VN Sheet | `lan28` | Sáng | Tab Ribbon: Chế độ xem | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-tab-view.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 133 | VN Sheet | `lan28` | Sáng | Tab Ribbon: Trợ giúp | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-tab-help.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 134 | VN Sheet | `lan28` | Sáng | Tab Ribbon: Trợ lý 3T AI | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-tab-ai.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 135 | VN Sheet | `lan28` | Sáng | Tab Ribbon: Thiết kế Bảng | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-tab-tableDesign.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 136 | VN Sheet | `lan28` | Sáng | Menu Tệp (Backstage Trang chính) | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-backstage.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 137 | VN Sheet | `lan28` | Sáng | Lưu thành / Xuất bản sao | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-save-as.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 138 | VN Sheet | `lan28` | Sáng | Hộp thoại In & Xem trước | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-print.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 139 | VN Sheet | `lan28` | Sáng | Hộp thoại Tìm & Thay thế | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-find-replace.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 140 | VN Sheet | `lan28` | Sáng | Hộp thoại Định dạng ô (Format Cells) | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-format-cells.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 141 | VN Sheet | `lan28` | Sáng | Menu ngữ cảnh (Chuột phải) | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-context-menu.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 142 | VN Sheet | `lan28` | Sáng | Thanh trạng thái (Status Bar) | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-light-statusbar.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 143 | VN Sheet | `lan28` | Tối | Màn hình chính | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-main.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 144 | VN Sheet | `lan28` | Tối | Tab Ribbon: Trang đầu | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-tab-home.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 145 | VN Sheet | `lan28` | Tối | Tab Ribbon: Chèn | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-tab-insert.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 146 | VN Sheet | `lan28` | Tối | Tab Ribbon: Bố trí trang | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-tab-pageLayout.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 147 | VN Sheet | `lan28` | Tối | Tab Ribbon: Công thức | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-tab-formulas.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 148 | VN Sheet | `lan28` | Tối | Tab Ribbon: Dữ liệu | **LỖI** | `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-tab-data.png` | **Lỗi tràn chữ**: `[data-command-id="sheet.data.customSort"]` (Nhãn: "Sắp xếp tùy chỉnh") scrollWidth=71px > clientWidth=26px (BoundingBox width=28px). |
| 149 | VN Sheet | `lan28` | Tối | Tab Ribbon: Xem xét | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-tab-review.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 150 | VN Sheet | `lan28` | Tối | Tab Ribbon: Chế độ xem | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-tab-view.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 151 | VN Sheet | `lan28` | Tối | Tab Ribbon: Trợ giúp | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-tab-help.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 152 | VN Sheet | `lan28` | Tối | Tab Ribbon: Trợ lý 3T AI | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-tab-ai.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 153 | VN Sheet | `lan28` | Tối | Tab Ribbon: Thiết kế Bảng | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-tab-tableDesign.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 154 | VN Sheet | `lan28` | Tối | Menu Tệp (Backstage Trang chính) | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-backstage.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 155 | VN Sheet | `lan28` | Tối | Lưu thành / Xuất bản sao | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-save-as.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 156 | VN Sheet | `lan28` | Tối | Hộp thoại In & Xem trước | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-print.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 157 | VN Sheet | `lan28` | Tối | Hộp thoại Tìm & Thay thế | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-find-replace.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 158 | VN Sheet | `lan28` | Tối | Hộp thoại Định dạng ô (Format Cells) | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-format-cells.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 159 | VN Sheet | `lan28` | Tối | Menu ngữ cảnh (Chuột phải) | **LỖI** | `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-context-menu.png` | **Tương phản kém ở Dark Mode**: `div.vno-context-menu.vno-sheet-context-menu > button.vno-context-menu-item.vno-sheet-context-item > span.vno-context-menu-shortcut` (Ctrl+X) fg=rgb(148, 163, 184), bg=rgba(29, 78, 216, 0.294), tỷ lệ 2.61:1 (< 3:1). |
| 160 | VN Sheet | `lan28` | Tối | Thanh trạng thái (Status Bar) | Đạt | `E:\VNOffice-briefs\q81-shots\sheet-lan28-dark-statusbar.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 161 | VN Slides | `sample3` | Sáng | Màn hình chính | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-main.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 162 | VN Slides | `sample3` | Sáng | Tab Ribbon: Trang đầu | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-tab-home.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 163 | VN Slides | `sample3` | Sáng | Tab Ribbon: Chèn | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-tab-insert.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 164 | VN Slides | `sample3` | Sáng | Tab Ribbon: Thiết kế | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-tab-design.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 165 | VN Slides | `sample3` | Sáng | Tab Ribbon: Chuyển tiếp | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-tab-transitions.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 166 | VN Slides | `sample3` | Sáng | Tab Ribbon: Hoạt hình | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-tab-animations.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 167 | VN Slides | `sample3` | Sáng | Tab Ribbon: Trình chiếu | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-tab-slideshow.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 168 | VN Slides | `sample3` | Sáng | Tab Ribbon: Đánh giá | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-tab-review.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 169 | VN Slides | `sample3` | Sáng | Tab Ribbon: Chế độ xem | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-tab-view.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 170 | VN Slides | `sample3` | Sáng | Tab Ribbon: Trợ giúp | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-tab-help.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 171 | VN Slides | `sample3` | Sáng | Tab Ribbon: Thiết kế biểu đồ | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-tab-chartDesign.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 172 | VN Slides | `sample3` | Sáng | Tab Ribbon: Phát lại | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-tab-mediaPlayback.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 173 | VN Slides | `sample3` | Sáng | Tab Ribbon: Thiết kế bảng | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-tab-tableDesign.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 174 | VN Slides | `sample3` | Sáng | Tab Ribbon: Bố cục bảng | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-tab-tableLayout.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 175 | VN Slides | `sample3` | Sáng | Tab Ribbon: Định dạng hình | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-tab-shapeFormat.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 176 | VN Slides | `sample3` | Sáng | Tab Ribbon: Định dạng ảnh | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-tab-pictureFormat.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 177 | VN Slides | `sample3` | Sáng | Tab Ribbon: Trợ lý 3T AI | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-tab-ai.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 178 | VN Slides | `sample3` | Sáng | Menu Tệp (Backstage Trang chính) | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-backstage.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 179 | VN Slides | `sample3` | Sáng | Lưu thành / Xuất bản sao | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-save-as.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 180 | VN Slides | `sample3` | Sáng | Hộp thoại In & Xem trước | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-print.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 181 | VN Slides | `sample3` | Sáng | Hộp thoại Tìm & Thay thế | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-find-replace.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 182 | VN Slides | `sample3` | Sáng | Hộp thoại Định dạng Phông chữ | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-font-dialog.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 183 | VN Slides | `sample3` | Sáng | Menu ngữ cảnh (Chuột phải) | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-context-menu.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 184 | VN Slides | `sample3` | Sáng | Thanh trạng thái (Status Bar) | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-light-statusbar.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 185 | VN Slides | `sample3` | Tối | Màn hình chính | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-main.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 186 | VN Slides | `sample3` | Tối | Tab Ribbon: Trang đầu | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-tab-home.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 187 | VN Slides | `sample3` | Tối | Tab Ribbon: Chèn | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-tab-insert.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 188 | VN Slides | `sample3` | Tối | Tab Ribbon: Thiết kế | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-tab-design.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 189 | VN Slides | `sample3` | Tối | Tab Ribbon: Chuyển tiếp | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-tab-transitions.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 190 | VN Slides | `sample3` | Tối | Tab Ribbon: Hoạt hình | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-tab-animations.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 191 | VN Slides | `sample3` | Tối | Tab Ribbon: Trình chiếu | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-tab-slideshow.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 192 | VN Slides | `sample3` | Tối | Tab Ribbon: Đánh giá | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-tab-review.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 193 | VN Slides | `sample3` | Tối | Tab Ribbon: Chế độ xem | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-tab-view.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 194 | VN Slides | `sample3` | Tối | Tab Ribbon: Trợ giúp | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-tab-help.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 195 | VN Slides | `sample3` | Tối | Tab Ribbon: Thiết kế biểu đồ | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-tab-chartDesign.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 196 | VN Slides | `sample3` | Tối | Tab Ribbon: Phát lại | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-tab-mediaPlayback.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 197 | VN Slides | `sample3` | Tối | Tab Ribbon: Thiết kế bảng | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-tab-tableDesign.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 198 | VN Slides | `sample3` | Tối | Tab Ribbon: Bố cục bảng | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-tab-tableLayout.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 199 | VN Slides | `sample3` | Tối | Tab Ribbon: Định dạng hình | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-tab-shapeFormat.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 200 | VN Slides | `sample3` | Tối | Tab Ribbon: Định dạng ảnh | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-tab-pictureFormat.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 201 | VN Slides | `sample3` | Tối | Tab Ribbon: Trợ lý 3T AI | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-tab-ai.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 202 | VN Slides | `sample3` | Tối | Menu Tệp (Backstage Trang chính) | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-backstage.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 203 | VN Slides | `sample3` | Tối | Lưu thành / Xuất bản sao | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-save-as.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 204 | VN Slides | `sample3` | Tối | Hộp thoại In & Xem trước | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-print.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 205 | VN Slides | `sample3` | Tối | Hộp thoại Tìm & Thay thế | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-find-replace.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 206 | VN Slides | `sample3` | Tối | Hộp thoại Định dạng Phông chữ | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-font-dialog.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 207 | VN Slides | `sample3` | Tối | Menu ngữ cảnh (Chuột phải) | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-context-menu.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |
| 208 | VN Slides | `sample3` | Tối | Thanh trạng thái (Status Bar) | Đạt | `E:\VNOffice-briefs\q81-shots\slides-sample3-dark-statusbar.png` | Hiển thị đầy đủ, căn lề chuẩn, không tràn viền, icon sắc nét, vừa vặn độ phân giải 1366x768. |