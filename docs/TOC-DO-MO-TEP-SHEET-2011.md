# Mở tệp Sheet để chỉnh sửa: 9,5 giây đi đâu, và một đường nhanh đang bị tắt (20/11/2026)

## Cách đo (lặp lại được)

`tests/live/cdp/claude-sheet-open-breakdown.desktop.mjs`, chạy trên **app desktop thật**:

```
OPEN_FILE="E:\VN OFice\file test\lan\lan01.xlsx" LAP=3 \
  node --experimental-websocket tests/live/cdp/claude-sheet-open-breakdown.desktop.mjs
```

Ba điều bài đo này làm khác những lần đo trước, và cả ba đều cần thiết:

1. **Khởi động app KHÔNG kèm tệp**, cài hai lớp đo, rồi mới mở tệp. Phía Python bật bằng
   `VNO_PERF_DEBUG=1`; phía JS bằng `window.__vnoPerfDebug = true` + `window.__vnoPerfReport`.
   Nếu truyền `filePath` lúc khởi động thì việc mở đã xong trước khi CDP nối được, và các
   lời gọi `__vnoPerfReport` bị chặn bởi cờ chưa bật → **không thu được chặng JS nào**.
2. Mở tệp qua `pywebview.api.open_document_dialog(kind, path)` — hàm này **nhận đường dẫn**
   nên không cần hộp thoại hệ điều hành (chỉ CDP, không điều khiển chuột/bàn phím hệ thống).
3. **Nhiều lượt trên CÙNG một profile.** Lượt 1 là khởi động lạnh của LibreOffice và sai
   gần ba lần so với thực tế.

Cắt nhật ký Python **ngay sau mỗi lượt**: `session.output` chỉ giữ 30.000 ký tự cuối, đọc ở
cuối thì dòng `soffice_convert` của các lượt trước đã trôi mất.

## `lan01` (6,9 MB, 3 sheet, 37.598 ô)

| | Lượt 1 (lạnh) | Lượt 2 | Lượt 3 |
|---|---|---|---|
| Tổng tới lúc chỉnh sửa được | 24,4 s | **9,9 s** | 9,5 s |

Tách bạch lượt 2 (tổng 9,91 s):

| Chặng | Giây |
|---|---|
| `sheet_view_open` — Python mở XLSX cho màn hình xem nhanh | **1,77** |
| `soffice_convert` — LibreOffice XLSX→FODS | **2,65** |
| `native_overlay` — đắp dữ liệu từ tệp gốc | 0,96 |
| `optimize_fods` | 0,36 |
| `read_fods` (6,1 triệu ký tự) | 0,007 |
| *chưa thuộc chặng nào được ghi nhật ký* | **~1,7** |
| **phía Python, tổng** | **7,46** |
| phía JS — `parseFods` 2,24 s là phần chính | **2,45** |

Trong `native_overlay`, các helper đắt nhất: `overlay_cell_metadata_p1_fast` 392 ms,
`overlay_page_margins` 216 ms, `overlay_pivot_chart_metadata` 150 ms,
`overlay_structured_formulas_fast` 111 ms.

**Cảnh báo về phép trừ:** lần đầu tôi suy ra "soffice chiếm ~5,2 s" bằng cách lấy tổng trừ
các chặng đã biết, rồi báo con số đó ra ngoài. Đo trực tiếp thì soffice chỉ **2,65 s**. Bài
học: chặng nào chưa có mốc đo thì ghi là "chưa biết", đừng dồn hết vào chặng gần nhất.

## Đường nạp nhanh ĐÃ CÓ, nhưng chỉ bật cho FODS > 20 MB

`main.py`:

```python
_SHEET_LARGE_FODS_CHARS = 20 * 1024 * 1024
def _should_use_sheet_open_payload(fods_xml: str) -> bool:
    """Small workbooks deliberately retain the established FODS bridge/parser."""
    return _sheet_open_payload_enabled() or len(fods_xml or "") > _SHEET_LARGE_FODS_CHARS
```

FODS của `lan01` là 6,1 MB → đi đường cũ, tức JS dựng **cây DOM cho 6,1 triệu ký tự**.

Thử bằng chính biến môi trường có sẵn (`SHEET_OPEN_PAYLOAD=1`), không sửa một dòng mã nào,
hai profile riêng, 3 lượt mỗi đường — `lan01` lượt 2:

| | Đường FODS/DOM (đang dùng) | Đường payload |
|---|---|---|
| **Tổng tới lúc chỉnh sửa được** | **9,91 s** | **7,92 s** |
| Phía JS | 2,45 s | **0,67 s** |
| Phía Python | 7,46 s | 7,24 s |

Chặng JS đổi hẳn hình dạng: `parseFods` 2,24 s (DOM parse 0,95 + đi qua sheet 1,12 + dựng
model 0,93) biến thành `buildSheetPayloadModel` **0,45 s** (pass 1: 0,28 s, pass 2: 0,15 s).

Phía Python **không đắt thêm** (7,46 → 7,24 s), tức việc đóng gói payload không bù lại phần
tiết kiệm được.

### Vì sao chưa hạ ngưỡng ngay

Chú thích trong mã nói rõ đây là lựa chọn **có chủ ý**: sổ nhỏ giữ đường FODS đã ổn định.
Hạ ngưỡng là đổi đường nạp cho phần lớn tệp của người dùng, nên cần thước đo đúng tầm:

1. **Đợt rà 28 tệp khách mở → sửa → lưu** (`scripts/layout-audit/batch_document_audit.py xlsx`)
   với `diffs=0`. Đây là thước đo thật, vì nó so tệp lưu ra sau khi đi qua mô hình. Mốc hiện
   tại: 27/28 PASS, `diffs=0`.
2. `npm test` và `pytest`.
3. Đo trên nhiều cỡ tệp, không chỉ `lan01`.

Lưới an toàn đã có sẵn trong mã: nếu `build_sheet_open_payload` lỗi thì tự lùi về đường FODS
(`_record_sheet_open_payload_failure("build")`), và JS lỗi dựng model thì lấy bản FODS dự
phòng đang giữ trong phiên.

**Chưa chạy đợt rà 28 tệp** vì lúc này có hai agent khác đang đo thời gian trên app thật —
chạy 28 lần mở app song song sẽ làm sai số liệu của họ. Đây là việc tiếp theo, không phải
việc đã làm.

## Ghi chú công cụ

`Select-Object -First N` trên đầu ra của một lệnh đang chảy sẽ **đóng pipeline và giết tiến
trình** (node trả exit 255, lượt cuối không in). Dùng `-Last` hoặc ghi ra tệp rồi đọc.
