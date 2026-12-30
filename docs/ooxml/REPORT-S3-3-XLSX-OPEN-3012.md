# S3-3: mở XLSX qua ooxml-engine, nạp đủ rồi mới cho sửa (30/12/2026)

Cờ `VNO_OOXML_ENGINE_OPEN=1`, **mặc định tắt**. Tắt cờ thì đường mở không đổi.

## Vì sao đổi so với S3-2

S3-2 hiện 200 hàng đầu rồi nạp dần khi cuộn. Trong lúc đó lưới giữ một sổ **thiếu dữ liệu**: SUM, tìm kiếm, lưu, in,
PDF và tự phục hồi đều có thể chạy trên phần đã nạp. Nay `SheetAdapter.loadFromEngineFully` đọc mọi hàng của mọi trang
(khối 1.000 hàng, xin trước một khối) rồi mới commit **một lần**. Bản xem nhanh giữ màn hình trong lúc chờ. Một khối
lỗi thì không commit, và Python mở lại tệp bằng LibreOffice.

## Tệp nào rơi về LibreOffice

Biểu đồ, ảnh, ghi chú, bảng tổng hợp, sparkline, trang được bảo vệ và luật định dạng có điều kiện dạng x14 vẫn rơi về
LibreOffice như S3-1. Nay thêm:

| Lý do | Vì sao |
|---|---|
| `formula_no_cache` | công thức chưa có kết quả đệm (openpyxl ghi `<f>…</f><v/>`): engine sẽ cho ô trống |
| `volatile_formula` | TODAY, NOW, RAND, OFFSET, INDIRECT… phải tính lại lúc mở |
| `prefixed_markup` | thẻ có tiền tố (`<x:sheetData>`): các phép dò byte không nhận ra |

`<workbookProtection/>` rỗng và `outlineLevel="0"` không còn làm rơi về LibreOffice.

## Phần không phải ô

`sheet_head_fods_for_engine` dựng một FODS chỉ có các bảng rỗng rồi phủ bằng **chính các bước** mà đường LibreOffice phủ;
giao diện đọc nó bằng `parseFods`. Nhờ vậy các tệp có thiết lập trang, đầu/chân trang, tiêu đề in, ngắt trang, chia khung,
kịch bản, định dạng có điều kiện, kiểm tra dữ liệu và bảng (`tableParts`) nay mở được qua engine với cùng một mô hình.
Tính năng nào đọc sót thì không được ghi vào `handled` và tệp rơi về LibreOffice. Nhóm hàng dựng từ `outlineLevel`.

## Lỗi có sẵn đã sửa trên đường thường (không cần cờ)

- Danh sách kiểm tra lấy từ vùng ô (`=$A$1:$A$5`) hiện thành một mục `[.$A$1:.$A$5]` và **lưu lại thành chuỗi đó**, làm
  hỏng danh sách trong tệp. Nay đọc quy tắc thẳng từ XLSX (cả x14), chọn được giá trị từ vùng và lưu đúng nguồn.
- Quy tắc nhiều vùng rời bị gộp thành một hình bao; giới hạn là công thức bị bỏ khi lưu; `showDropDown` bị đặt lại.
- Bảng dùng kiểu ứng dụng chưa vẽ (ví dụ `TableStyleMedium9`) bị lưu thành `TableStyleMedium2`.
- Đầu/chân trang có dấu tiếng Việt làm lỗi bước phủ thiết lập trang khi bảng đã có sẵn thuộc tính đó.

## Kết quả đo (Linux x86, 4 lõi; engine release Swift 6.0.3; thời gian tới khi sửa được)

`scripts/ooxml-e2e/open-parity.mjs` mở cùng tệp bằng hai đường trong giao diện thật rồi so giá trị, công thức, định dạng
từng ô, cột, hàng, ô gộp, cố định, bộ lọc, tên vùng.

| Tệp | Ô | LibreOffice | Engine | So mô hình |
|---|---:|---:|---:|---|
| 20.000 hàng × 7 cột | 140.000 | 6,3 s | 3,5 s | giống hệt |
| 100.000 hàng (1 lần đo, máy đang chạy việc khác) | 666.666 | 24,5 s | 15,1 s | giống hệt |
| lazy-empty-sst | 80 | 0,58 s | 0,30 s | giống hệt |
| sample-sheet-hidden-autofilter | 38 | 0,84 s | 0,33 s | giống hệt |

Khác biệt còn lại ở tệp nhỏ nhiều định dạng, đã xem từng loại:

- Engine ghi rõ phông mặc định của tệp (Calibri 11), đường LibreOffice bỏ trống; lưới vẽ như nhau.
- Viền mảnh 1px so với 0,99px; hàng trống cao mặc định được đường LibreOffice ghi rõ 20px.
- Engine đúng với tệp hơn: TRUE thường không bị biến thành `=TRUE()`, giữ định dạng số khoa học.

## Tốc độ engine

`FastJSON` thay `JSONSerialization` ở câu trả lời của cầu nối: đọc 20.000 hàng × 7 cột 5,8 s còn 1,35 s. Bản engine
Windows/macOS dựng trước 30/12 vẫn dùng được nhưng chưa có phần tăng tốc này.

## Kiểm tra

- `swift test -c release` (Linux): 719/719.
- `tests/test_ooxml_engine_s3_open.py`: 46/46, `test_sheet_validation_advanced.py`: 4/4. Toàn bộ kiểm tra JS: 4102/4102.
- `sheet-save.mjs` với CẢ HAI cờ mở và lưu: 18/18.
- Giao diện Windows, macOS và Office thật: **NOT RUN**.
