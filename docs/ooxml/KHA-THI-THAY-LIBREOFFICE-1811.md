# Thay LibreOffice bằng OOXMLKit: đo trên tệp khách thật (18/11/2026)

Đây là phần đo mà phiếu M10 giao cho Muse; Muse dừng nên Windows làm. Toàn bộ số đo chạy
trên máy Windows 10 thật với `ooxml-engine` lấy từ artifact CI (`vn-main` `e0e60088`,
SHA256 17/17 khớp), trên 28 tệp XLSX khách thật trong `file test\lan`. Tệp chỉ được đọc;
mọi bản lưu ra thư mục tạm rồi xóa.

Kết luận ngắn: **đọc và lưu đã đủ tốt để thay; công thức thì chưa, và lý do không phải
thiếu hàm.**

## 1. Lưu (`xlsx.save`) — đạt, có hai trọng tài độc lập

`ports/ios/OOXMLKit/scripts/crosscheck_xlsx_save.py`, 28 tệp × 5 vòng delta ngẫu nhiên có
hạt giống = **140 lần lưu**:

| Vòng | Kết quả |
|---|---|
| openpyxl làm trọng tài | **140/140 đạt, 0 lỗi** |
| openpyxl **+ LibreOffice headless** | **140/140 đạt, 0 lỗi** |

Mỗi lần lưu còn kiểm `zipfile.testzip()` sạch và ô ghi vào đọc lại đúng giá trị/công thức,
ô trong vùng xóa phải trống.

**Một lỗi đã sửa trong chính bộ kiểm (không phải engine):** vòng đầu báo 3/140 FAIL. Đọc
thẳng XML của tệp lưu ra thì engine ghi **đúng số** cả ba (`lan20!B335` = `<v>1459.25</v>`,
`lan20!C244` = `<v>1039.25</v>`, `lan28!D113` = `<v>122.75</v>`); ba ô đó vốn mang định dạng
NGÀY (`[$-409]d-mmm-yyyy`, numFmtId 14) nên openpyxl tự đổi số thành `datetime` khi đọc, rồi
bộ kiểm đem `datetime` so với số. Đã sửa bộ kiểm (đổi ngược về số sê-ri trước khi so) —
commit `7c3e28fd`.

## 2. Công thức — hàm thì đủ, nhưng engine KHÔNG tự tính

### 2.1. Khách thật dùng rất ít hàm

Kiểm kê `<f>` trong cả 28 tệp (đếm theo SỐ Ô, công thức chia sẻ tính cho từng ô con):
**138 506 ô công thức, chỉ 9 hàm khác nhau.**

| Hàm | Số ô | % | Số tệp |
|---|---|---|---|
| VLOOKUP | 68 249 | 49,3% | 3 |
| TRIM | 33 619 | 24,3% | 1 |
| TEXT | 13 849 | 10,0% | 1 |
| SUMIF | 1 104 | 0,8% | 2 |
| SUM | 249 | 0,2% | 12 |
| NA | 2 | 0,0% | 1 |
| TODAY, LEFT, RIGHT | 1 mỗi hàm | 0,0% | 1 |

**Cả 9 hàm đều đã có trong engine** (bộ tính công thức hiện có 169 hàm). Về mặt *danh sách
hàm*, độ phủ trên dữ liệu khách thật là **100%**.

### 2.2. Nhưng đường đọc của engine không tính công thức

Dựng một sổ bằng openpyxl — openpyxl ghi `<f>` mà **không** ghi `<v>` — với đúng 9 hàm đó,
rồi `open` + `sheet.readRows`:

| Ô | Công thức | Engine trả về | Đáp án |
|---|---|---|---|
| K1 | `=VLOOKUP(E1,A1:B3,2,FALSE)` | `{"t":"empty"}` | 2500 |
| K3 | `=SUM(D1:D3)` | `{"t":"empty"}` | 60 |
| K8 | `=TEXT(H1,"#,##0.00")` | `{"t":"empty"}` | `1,234,567.89` |

**10/10 ô trả về rỗng.** Ô vẫn mang `"formula": "VLOOKUP(E1,A1:B3,2,FALSE)"` — engine đọc
được công thức, chỉ không tính nó.

Lý do nằm trong mã: `FormulaEngine.recalculate()` tồn tại và được dùng trong `main.swift`
(đường đo tốc độ), nhưng **giao thức stdio không có lệnh nào gọi tới nó** — danh sách lệnh
hiện có 45 lệnh `sheet.*`/`workbook.*`, không có `recalc`. Đường lưu thay vào đó đặt
`calcPr fullCalcOnLoad="1"` để **Excel** tính lại khi người dùng mở tệp.

### 2.3. Việc này ảnh hưởng tới ai: đo trên tệp thật

Đếm ô công thức **thiếu `<v>`** trong 28 tệp:

| | |
|---|---|
| Tổng ô công thức | 138 506 |
| Thiếu giá trị đệm | **21 (0,02%)** |
| Tệp có ô thiếu | **chỉ `lan23`, và thiếu 100%** |

`lan23` là tệp do công cụ KHÁC sinh ra (dùng tiền tố namespace `<x:c>`, có BOM — cùng tệp
mà bản sửa #54 mới mở được). Mở `lan23` bằng engine: **25/25 ô công thức trả về rỗng**,
trong khi Excel hiện số. Ví dụ `C306` = `SUM(E296:E304)` → `{"t":"empty"}`.

Nói cách khác: tệp do Excel ghi thì không sao (Excel luôn đệm sẵn `<v>`), nhưng **tệp do
phần mềm kế toán / POI / PHPExcel sinh ra sẽ hiện ô trống** nếu giao diện vẽ từ engine.
Trên kho tài liệu LAN thật, nhóm tệp kiểu này không phải cá biệt.

## 3. Kết luận và việc cần làm

| Hạng mục | Trạng thái |
|---|---|
| Mở / đọc / bố cục | **Đạt** — 28/28 tệp, mở 0,55 s, màn hình đầu 1,68 s cho CẢ 28 tệp (`REPORT-ENGINE-WINDOWS-1811.md`) |
| `contentBounds` | **Đạt** — 28/28 khớp bộ quét độc lập |
| Lưu | **Đạt** — 140/140 với hai trọng tài độc lập |
| Danh sách hàm công thức | **Đạt** — 9/9 hàm khách dùng đều có |
| **Tính lại công thức qua giao thức** | **THIẾU** — không có lệnh nào gọi được bộ tính |

Việc cần (vùng của iOS-coord, không phải Windows):

1. Thêm lệnh tính lại vào giao thức stdio (ví dụ `workbook.recalculate`, hoặc cờ
   `recalculate: true` cho `open`/`sheet.readRows`), để ô thiếu `<v>` vẫn hiện đúng.
2. Khi đã có lệnh đó: đối chiếu giá trị engine tính với giá trị Excel đệm sẵn trên chính 28
   tệp này — đó là phép thử độ chính xác thật, hiện chưa làm được vì engine không tính.
3. Quyết định hành vi khi người dùng SỬA ô: Excel tính lại ngay; engine hiện không.

Chừng nào chưa có mục 1, giao diện **không thể** bỏ LibreOffice cho nhóm tệp sinh bởi công
cụ khác, dù mọi thứ khác đã sẵn sàng.
