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
- Đọc KHÔNG có `range` trên hàng rộng vẫn rất chậm (60 hàng ≈ 28 s, 68 MB JSON): chi phí còn lại là dựng từ điển + `JSONSerialization` cho hàng triệu ô. Cách dùng đúng là `range`; có thể thêm tham số giới hạn cột mặc định hoặc bộ tuần tự hóa gọn nếu cần.
- Chưa có tệp thật lan09/lan14/lan10 nên chưa biết đặc điểm thật của chúng (có thể không phải hàng rộng): cần Windows đo `ooxml-bench run rows-window <tệp>` / chạy lại sau PR này.
- `lan10` lưu 1,5 s dù màn đầu 79 ms: nguyên nhân khác (đường vá/ghi), chưa điều tra.

## Kiểm chứng
`testColumnTrimmedReadsMatchFullReadThenFilterOnEveryFixture`: vùng cột/hàng đủ kiểu (1 cột, nhiều cột, ngoài biên, cuối tệp) trên mọi fixture bằng đúng kết quả đọc đủ rồi lọc; `swift test -c release` từ build sạch xem PR.
