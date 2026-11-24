# Mở tệp Sheet mất 9,5 giây đi đâu — và vì sao hai chặng đầu KHÔNG chồng lấn được (20/11/2026)

Đo bằng `tests/live/cdp/claude-sheet-open-breakdown.desktop.mjs` trên app desktop thật, qua
CDP, LOCALAPPDATA riêng, 3 lượt trên cùng một profile. **Chỉ đọc lượt 2–3**; lượt 1 là khởi
động lạnh của LibreOffice (25,9 s — không phải con số người dùng gặp).

## 1. Bảng chặng ĐẦY ĐỦ — không còn khoảng trống

Trước vé này, các chặng ghi nhật ký chỉ cộng được 5,50 s trên tổng 7,10 s phía Python, tức
~1,6 s không thuộc chặng nào. Nay đã khép.

### `lan01` (6,9 MB, 37.598 ô) — lượt 3, tổng 9,63 s

| chặng | ms | ghi chú |
|---|---:|---|
| `preopen_checks` | 3,5 | **mốc mới** — vân tay tệp, dò mã hoá, kiểm gói |
| `quick_view_dispatch` | **2147,6** | **mốc mới** — bọc toàn bộ khối xem nhanh |
| &nbsp;&nbsp;├ `sheet_xlsx_preview_parse` | 15,4 | **màn hình xem nhanh CÓ DỮ LIỆU tại đây** (đọc zip cục bộ, không đụng soffice) |
| &nbsp;&nbsp;├ `sheet_view_open` (UNO) | 1660,9 | |
| &nbsp;&nbsp;└ `sheet_view_window` (UNO) | 418,2 | có ghi nhật ký từ trước nhưng **bị bộ lọc của bài đo giấu đi** |
| `read_source_xlsx` | 3,0 | **mốc mới** — đọc XLSX nguồn + dựng lại gói cho mọi sheet hiện |
| `soffice_convert` | 2501,7 | LibreOffice XLSX→FODS |
| `metadata_prefetch_wait` | 0,0 | luồng nền đã xong trước — chồng lấn này hoạt động hoàn hảo |
| `read_fods` | 7,1 | |
| `native_overlay` | 947,3 | |
| `optimize_fods` | 382,7 | |
| `reoverlay_xf_indices` | **539,2** | **mốc mới — thủ phạm lớn nhất của 1,6 s vô hình** |
| `tempdir_cleanup` | 1,3 | **mốc mới** |
| `build_response_payload` | 3,2 | **mốc mới** |
| **tổng các chặng** | **6536,6** | |
| **`python_total`** | **6553,0** | **mốc mới** |
| **lệch** | **16,4 ms (0,25 %)** | |

Phía JS: 2,43 s, trong đó `parseFods` 2,19 s.

### `lan14` (9,7 MB, 1.490.828 ô) — lượt 3, tổng 66,50 s

| chặng | ms |
|---|---:|
| `preopen_checks` | 4,4 |
| `quick_view_dispatch` | 4382,5 |
| `read_source_xlsx` | **1373,3** (`rewritten=True` — dựng lại gói zip 9,7 MB) |
| `soffice_convert` | 13831,6 |
| `read_fods` | 267,1 |
| `native_overlay` | 11121,1 |
| `optimize_fods` | 6686,0 |
| `build_compact_payload` | 8910,7 |
| `store_fallback_session` | 1296,5 |
| `tempdir_cleanup` | 18,1 |
| `build_response_payload` | 5,1 |
| **tổng các chặng** | **47896,4** |
| **`python_total`** | **48144,5** |
| **lệch** | **248,1 ms (0,5 %)** |

Hai điều chỉ lộ ra nhờ mốc mới: `read_source_xlsx` tốn **1,37 s** trên lan14 vì
`make_all_sheets_visible_for_import` phải dựng lại cả gói zip; và `lan14` đi nhánh
`build_compact_payload` còn `lan01` đi nhánh `reoverlay_xf_indices`.

Lưu ý về bài đo: bộ lọc danh sách trắng cũ giấu mất những chặng CÓ ghi nhật ký nhưng không
nằm trong danh sách (`sheet_view_window`, `build_compact_payload`, `store_fallback_session`…),
làm tổng hụt mà không rõ vì sao. Nay in mọi dòng `[VNO Open Perf]` của lượt đó.

## 2. KHÔNG thể cho `sheet_view_open` chồng lấn với `soffice_convert`

Kết luận: **không làm được** — hai việc đó dùng chung MỘT tiến trình LibreOffice, MỘT khoá,
MỘT thư mục profile. Bằng chứng từ mã, không suy đoán:

1. `_PersistentSofficeManager` (`main.py:1198`) giữ **đúng một** worker:
   `self._worker: _SofficeUnoWorker | None` — không có pool.
2. Cả hai lối vào đều lấy **cùng một** `self._lock` (RLock) trong suốt lời gọi:
   - `view_operation()` (`main.py:1313`) → `with self._lock:` → `sheet_view_open` dùng nó.
   - `convert()` (`main.py:1269`) → `with self._lock:`.
3. Việc chuyển đổi XLSX→FODS **đi qua đúng worker đó**: `_run_soffice_convert` đặt
   `persistent_pair_is_validated = ... or (app_kind == "sheet" and target_ext == "fods" and
   source_ext in {".xlsx", ".xls"})` (`main.py:1731`), nên `use_persistent_worker` là True.
4. Cùng thư mục profile: worker khởi động với `profile_uri = _profile_uri(self.app_kind)`
   (`main.py:1001`) và CLI cũng dùng `-env:UserInstallation={_profile_uri(app_kind)}`
   (`main.py:1703`) — đều là `lo-profile-sheet`. LibreOffice chỉ cho MỘT tiến trình trên một
   profile; chính vì vậy mới có `release_for_cli_fallback()` (`main.py:1262`), hàm này **DỪNG
   worker** trước khi chạy CLI. Nếu ép chạy song song mà rơi vào nhánh CLI thì tài liệu xem
   nhanh đang mở sẽ bị huỷ theo worker.
5. Ngoài ra còn `_convert_lock` (`main.py:943`) tuần tự hoá mọi lần chuyển đổi.

Cho chạy đồng thời vì thế **không rút ngắn được gì** (bên thứ hai chỉ đứng chờ khoá) và **có
thể gây lỗi** (worker bị dừng giữa chừng làm mất view). Đúng trường hợp vé dặn là phải báo
"không làm được" và đừng cố.

Hệ quả: Phần 3 của vé (cho chồng lấn) **không thực hiện**.

## 3. Việc thứ tự hiện nay là CỐ Ý, và nó không trì hoãn màn hình xem nhanh

`_open_sheet_quick_view_if_enabled` (`main.py:4445`) làm theo thứ tự:

1. `parse_xlsx_preview(path)` — đọc zip cục bộ, **15,4 ms** → vẽ ngay màn hình xem nhanh qua
   `window.__vnoSheetQuickViewOpen(...)`. **Người dùng thấy dữ liệu ở đây**, không phải sau 2 s.
2. Khởi một luồng nền `_attach_sheet_quick_view_engine` (mở view UNO: 1,66 s + 0,42 s).
3. `ready_event.wait(timeout=180)` (`main.py:4504`) — luồng chính **chờ** bước 2 xong rồi mới
   trả về để `open_document_dialog` chạy `soffice_convert`.

Lời chú thích tại chỗ ghi "Keep the view worker ahead of the full-model conversion". Theo mục
2, đây không chỉ là ưu tiên mà là **rào an toàn**: nếu không chờ, việc chuyển đổi sẽ tranh
cùng một worker/khoá với việc mở view.

## 4. Đề xuất (CHƯA làm — cần người phụ trách quyết)

Vì màn hình xem nhanh đã có dữ liệu sau 15 ms từ zip cục bộ, **2,08 s của bước gắn engine UNO
(`sheet_view_open` + `sheet_view_window`) nằm trên đường tới lúc chỉnh sửa được mà không làm
màn hình đầu hiện sớm hơn**. Hai hướng, cả hai đều đổi hành vi người dùng thấy nên không tự ý làm:

- **Bỏ/hoãn bước gắn engine UNO.** Tiết kiệm ~2,1 s trên 9,6 s của lan01. Cái mất: trong lúc
  còn nạp, cuộn ra ngoài cửa sổ 40×20 đầu tiên sẽ không có dữ liệu (hiện do view UNO phục vụ).
- **Worker UNO thứ hai, profile riêng** (`lo-profile-sheet-view`). Đây là cách DUY NHẤT để
  thật sự chồng lấn. Giá phải trả: thêm một tiến trình soffice (lượt lạnh ~15 s, xem
  `pipe_resolve=15172 ms` ở lượt 1), thêm RAM, và phải rà lại toàn bộ logic
  `release_for_cli_fallback`.

Ngoài ra, `reoverlay_xf_indices` (539 ms trên lan01) và `read_source_xlsx` (1,37 s trên lan14)
nay đã nhìn thấy được và đều là ứng viên tối ưu — nhưng thuộc đường khác, không phải việc
chồng lấn của vé này.
