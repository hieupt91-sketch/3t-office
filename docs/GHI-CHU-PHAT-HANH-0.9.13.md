# VN Office 0.9.13 — có gì mới so với 0.9.12

0.9.12 phát hành 03/11/2026. Bản này gom **171 commit** (45 tính năng, 22 tối ưu tốc độ,
21 sửa lỗi, còn lại là tài liệu/hạ tầng kiểm thử).

Phần lớn khối lượng nằm ở thư viện OOXMLKit (bộ xử lý tài liệu viết bằng Swift) — thư viện
đó **chưa được nối vào app Windows**, nên dưới đây tách riêng "người dùng thấy ngay" và
"chuẩn bị cho sau".

---

## 1. Người dùng thấy ngay

### Mở bảng tính lớn: màn hình đầu nhanh và ĐÚNG hơn hẳn

Trước đây mở một tệp XLSX nặng phải chờ LibreOffice nạp xong mới thấy gì. Từ 0.9.12 đã có
màn hình xem nhanh, nhưng nó hiện khá thô. Bản này sửa gần như toàn bộ:

| | 0.9.12 | 0.9.13 |
|---|---|---|
| Ngày tháng | hiện số sê-ri `43773` | **04/11/2019** |
| Số tiền | `250000` | **250.000** theo đúng mã định dạng của ô |
| Ô gộp | không có, chữ bẹp trong một cột | **gộp đúng** |
| Bề rộng cột | mọi cột bằng nhau | **đúng bề rộng thật** |
| Màu nền, in đậm, căn lề | không có | **có** (kể cả màu theme) |
| Viền ô | chỉ lưới xám | **viền thật**: mảnh/đậm/đôi/gạch, đúng màu, chia đúng cạnh chung giữa hai ô |
| Chữ dài | bị cắt cụt giữa chừng | **tràn sang ô trống như Excel**, cắt đúng ở ô có dữ liệu |
| Tên tệp trên tab | ghi "Bảng tính 1.xlsx" suốt lúc nạp | **tên tệp thật ngay từ giây đầu** |

Đo trên máy thật, tệp khách thật: màn hình đầu có dữ liệu sau **2,2–3,7 giây** cho cả 28 tệp
mẫu, kể cả tệp 16 MB.

### Tốc độ mở tệp

- Bước đắp dữ liệu định dạng cho 28 tệp khách: **91,0 → 49,4 giây** (nhanh 1,84 lần).
- `lan06` (10,7 MB, sheet tô định dạng tới cột XFD): riêng phần xử lý **35,7 → 8,0 giây**;
  đo lại trong app thật sau khi gộp: bước đắp còn **0,81 giây**.
- `lan01` nạp đầy đủ: **35,5 → 31,0 giây**; chuỗi trung gian **156,8 → 11,3 triệu ký tự**.
- Sheet rất lớn nay **vẽ trước, ghép ô gộp sau**: `lan14` (33.642 hàng) dựng cửa sổ đầu
  **202,7 → 38,0 ms**.

### Sửa lỗi "chỉnh một ô xong là app đứng hình" (quan trọng)

Chủ dự án báo: mở tệp Sheet, chỉnh **đúng một ô** xong là app đơ. Tái hiện và đo được bằng
app thật — thủ phạm **không phải việc Lưu**, mà là bộ **tự động phục hồi**: cứ 2 phút nó
tuần tự hóa CẢ SỔ ra chuỗi FODS **ngay trên luồng giao diện**, và sửa một ô là đủ để kích
hoạt.

| Tệp | Trước | Sau |
|---|---|---|
| 6,9 MB, 3 sheet | đứng 415 ms ở giây ~110 sau khi sửa một ô | 435 ms (dưới ngưỡng, vẫn chụp bình thường) |
| 33.642 hàng × 49 cột | **app ngừng đáp ứng** — lệnh đo qua CDP cũng hết giờ sau 5 phút | **không còn cú đứng nào trong 4 phút** |

Cách sửa: không chụp khi người dùng đang gõ (khoảng ngơi tỉ lệ với chi phí chụp); giãn nhịp
theo chi phí thật; và sổ trên 400 nghìn ô thì **tắt hẳn chụp tự động cho tệp đó, có báo rõ**
— *"Tự động phục hồi đã tạm tắt cho tệp này; hãy nhấn Lưu khi cần"*.

**Đánh đổi ghi rõ:** sổ rất lớn không còn bản phục hồi tự động cho tới khi việc tuần tự hóa
rẻ đi. Đổi "mất dữ liệu khi app sập — hiếm" lấy "app dùng được".

### Sửa lỗi mất dữ liệu (quan trọng)

Hàng nào được ghi **lộn thứ tự cột** — Excel không bao giờ làm thế, nhưng tệp do phần mềm
kế toán, POI hay PHPExcel xuất ra thì có — bị mất các ô nằm sau ô đầu tiên vượt cửa sổ.
Nay không mất nữa, có 3 bài kiểm hồi quy riêng.

### VN Writer

- **Hoàn tác theo mảnh từ (Q82C)**: Ctrl+Z không còn nuốt cả đoạn; đồng thời khôi phục bản
  tăng tốc độ gõ (Q82) từng phải gỡ ra.
- Đoạn Word có ngắt dòng không còn bị tách thành hai mục làm lệch đánh số (Q85).
- Phần sau của đoạn bị tách không còn thụt đầu dòng lần nữa (Q85).
- Sửa bảng có `colgroup` hỏng làm tràn khung, kèm đợt rà giao diện ở độ phân giải 1366×768.

### Giao diện

- Bốn lỗi từ đợt rà Q81 (Q84): nút "Sắp xếp tùy chỉnh" bị ép khung làm tràn nhãn; Định dạng ô
  ở chế độ tối thiếu tương phản; khung xem trước Đoạn văn sai màu ở chế độ tối; phím tắt
  trong menu chuột phải quá mờ khi rê chuột.
- Hộp thoại **Giới thiệu** trước ghi "LibreOffice 7.6+" trong khi bản đóng gói thật là
  **26.2.6.3** — nay hiện đúng.

---

## 2. Chuẩn bị cho sau (chưa bật trong bản cài)

Thư viện OOXMLKit tiến rất xa trong kỳ này: đọc sheet theo cửa sổ hàng, vá byte thay vì dựng
DOM, nén song song, engine công thức (169 hàm, tính lại 100 nghìn dòng từ ~270 giây xuống 3
giây), `xlsx.save`/`docx.save`/`pptx.save` theo delta, CI dựng sẵn engine cho Windows và macOS.

Đo trên máy Windows thật với 28 tệp khách: mở 0,55 giây, màn hình đầu 1,68 giây, lưu 7,19
giây cho **cả 28 tệp cộng lại**; 140/140 lần lưu đạt với hai bộ kiểm độc lập.

**Vẫn còn một rào chắn**: engine không tính lại công thức qua giao thức, nên tệp do công cụ
khác sinh ra (không có sẵn giá trị đệm) sẽ hiện ô trống. Chừng nào chưa có lệnh tính lại thì
chưa thay LibreOffice được. Chi tiết: `docs/ooxml/KHA-THI-THAY-LIBREOFFICE-1811.md`.

---

## 3. Giấy phép

- Khai thêm Swift runtime (Apache-2.0 kèm Runtime Library Exception) và ICU (giấy phép
  Unicode) vào danh mục kiểm giấy phép và `THIRD-PARTY-NOTICES`, chuẩn bị cho ngày đóng gói
  engine.
- `package.json` sửa từ `MPL-2.0` (giấy phép của LibreOffice) sang `UNLICENSED` — để nguyên
  là tuyên bố sai rằng sản phẩm này nguồn mở.
- Ba DLL CRT của Visual C++ **không được gói kèm** cho tới khi chủ dự án quyết; đã ghi rõ
  trong `docs/ooxml/ENGINE-PACKAGING.md`.

---

## 4. Việc đã biết, chưa làm

- **7/130 lệnh Writer có Ctrl+Y chưa khôi phục đúng vị trí con trỏ** (ngắt cột, ngắt mục
  trang kế/chẵn/lẻ, xóa ngắt mục, phong bì, nhãn). Nguyên nhân đã chẩn đoán xong, có bản sửa
  thử trên nhánh riêng nhưng chưa dịch chuyển được cổng kiểm — xem
  `docs/CHAN-DOAN-UNDO-NGAT-MUC-1811.md`.
- **Lưu tệp rất lớn sau khi sửa vẫn chậm**: `lan14` (1,65 triệu ô) phải dựng chuỗi trung gian
  321 MB; bản lưu ra ĐÚNG (đạt đối chiếu Excel) nhưng mất nhiều phút. Đã có phân tích từng
  chặng.
- Xem nhanh chưa vẽ định dạng theo điều kiện và viền chéo.
- 61 nút ribbon chưa có chức năng — đều hiện thông báo rõ ràng, không im lặng.

---

## 5. Kiểm thử của bản này

| Bộ | Kết quả |
|---|---|
| `npm test` | **3946/3946 PASS, 0 FAIL** |
| `pytest tests/test_xlsx_preview.py` | 13 passed |
| Rà 28 tệp khách (mở → sửa → lưu) | **27/28 PASS**, `diffs=0`, lint sạch, đối chiếu Excel COM đạt |
| Ma trận hoàn tác Writer (257 lệnh) | 123 PASS / 7 FAIL / 127 bỏ qua — **đúng bằng mốc trước khi gộp** |
| Dựng gói + chạy thử bộ cài | đạt, 0 tệp từ điển GPL trong gói |
