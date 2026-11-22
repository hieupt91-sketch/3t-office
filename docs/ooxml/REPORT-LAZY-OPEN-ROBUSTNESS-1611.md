# Báo cáo: đường mở lười không mở được 2/28 tệp LAN thật — nguyên nhân và sửa (16/11)

## Nguồn
Windows chạy `scripts/ooxml_perf_check.py` trên 28 tệp LAN thật (Windows 10, `ooxml-engine.exe` build từ `vn-main` `902d0e6d`): 26/28 đạt (lan01 lưu 1 ô 386 ms/91 MB, lan06 497 ms/119 MB; trước đây LibreOffice mất 56–73 s chỉ để MỞ), **lan22 và lan23 không mở được** (báo trên #27).

## Nguyên nhân (đều là lỗi của thư viện, không phải của tệp)
- **A (lan22):** `xl/sharedStrings.xml` chỉ có `<sst …/>` tự đóng (Excel ghi vậy khi không có chuỗi chia sẻ). `LazySharedStrings` tìm `</sst>` ⇒ `missingSST`.
- **B (lan23):** tệp do OpenXML SDK (.NET) ghi, mọi phần tử có tiền tố `x:` + BOM. `LazySharedStrings` giả định `<sst>`/`<si>`/`<t>` không có tiền tố.
- **C (chẩn đoán):** bridge `open` dùng `try?` nên mọi lỗi lazy thành một câu chung "không nhận diện được tệp".

## Sửa
- `LazySharedStrings`: nhận thẻ gốc `sst` có tiền tố bất kỳ (kèm BOM), `<sst …/>` tự đóng = bảng rỗng; khi thêm chuỗi vào bảng rỗng thì ghi `<sst …>…</sst>` hợp lệ và sửa `count`/`uniqueCount`; chuỗi mới ghi với đúng tiền tố; giải mã từng mục bọc đúng khai báo `xmlns:x`.
- Chưa phải sửa: `SheetRowReader`, đường vá, `layout` — đã hỗ trợ tiền tố từ trước (test mới chứng minh trên tệp có tiền tố thật).
- Bridge `open`: lazy lỗi thì thử lại bằng đường đầy đủ; nếu cả ba loại đều lỗi thì báo lỗi gốc của LOẠI khớp phần tài liệu chính (ví dụ "không mở được bảng tính: …"), không phải câu chung.

## Kiểm chứng
- Hai fixture tổng hợp mới `xlsx/lazy-empty-sst.xlsx` và `xlsx/lazy-prefixed-bom.xlsx` (`scripts/fixtures/make_lazy_edge_fixtures.py`, đã nối vào `make_all.sh`); không dùng tệp LAN thật.
- Không có bản sửa thì cả ba test mới đỏ với đúng lỗi `missingSST` mà Windows thấy (đã chạy thử).
- `LazyOpenRobustnessTests` (mở lười + đọc hàng khớp đường đầy đủ + bố cục; vá ghi chuỗi mới/số/công thức/xóa → lưu → mở lại bằng đường đầy đủ khớp đường DOM, gói không lỗi; sửa `count`/`uniqueCount` khi bảng rỗng được thêm chuỗi), `OOXMLBridgeTests` (mở lười + `readRows` + `xlsx.save` `path=patch` trên cả hai fixture; thông báo lỗi đúng loại).
- `swift test -c release` từ build sạch: 681/681. `scripts/crosscheck_xlsx_save.py --libreoffice` trên `Fixtures/xlsx` (có hai fixture mới): 40 lần lưu, 0 lỗi (openpyxl đọc được tệp có tiền tố).

## Giới hạn
- Chưa chạy lại trên Windows với lan22/lan23 thật: cần Windows chạy lại `ooxml_perf_check.py` (tiêu chí: 28/28 mở được). Fixture của em tái hiện kiểu lỗi mô tả, không chắc tệp thật không còn đặc điểm khác.
- Ghi chú thêm của Windows chưa làm trong PR này: lag lan09/lan14/lan10 (cần đo từng pha), lỗi sập ngăn xếp ở đệ quy lambda trên Windows, job CI Windows.
