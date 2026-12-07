# Audit treo khi khởi động 3T Office

## Phạm vi và trạng thái

- Nhánh: `codex/startup-hang-audit`
- Phạm vi đọc: `main.py` từ sau `_INSTANCE_DISPATCH_READY.clear()` đến `webview.start(...)`, cùng `adapters/libreoffice/common/soffice_uno_worker.py`.
- Không tái hiện được hiện tượng treo trong môi trường audit; không có bản cài mới/WebView2 cold để chạy thử. Trạng thái thực nghiệm: **NOT RUN**.
- Không sửa code sản phẩm và không thay đổi cơ chế single-instance; lỗi “hố đen” relaunch đã được lead tách sang ticket khác.

## Các điểm đồng bộ trước vòng lặp GUI

| Điểm | Thao tác đồng bộ trên main thread | Điều kiện có thể chậm/treo | Đánh giá |
|---|---|---|---|
| `main.py:6450-6493` | Xóa cờ dispatch, thử lấy khóa/IPC single-instance; khi đã có owner thì vòng lặp kết thúc. Nhánh gửi request có timeout `0.75s`, takeover có timeout `0.45s`, tối đa 200 lần. | Endpoint/lock cũ, filesystem hoặc loopback IPC lỗi. Có thể kéo dài nhiều giây nếu lock bị giữ nhưng endpoint không trả lời. Đây là đường single-instance, không giải thích tốt cho lần mở đầu không có instance. | Thấp cho ca “first launch”; tách khỏi ticket này |
| `main.py:6500-6523`, `565-590` | `_start_static_server()` bind tuần tự `8080..8099`, tạo daemon HTTP thread và chỉ kiểm tra `is_alive()`. | `bind()`/filesystem/socket stack của OS phản hồi bất thường. Không có timeout từng `bind`, nhưng chỉ 20 cổng và bắt `OSError`; port bị trình duyệt sử dụng chỉ làm thử cổng kế tiếp. | Thấp; bằng chứng hiện có đã loại cơ chế quét port là thủ phạm chính |
| `main.py:6501` và `48-64` | Nếu bật `VNO_STARTUP_TRACE_FILE`, append một dòng JSON đồng bộ. | Đĩa/antivirus/file lock chậm. `OSError` được bắt, nhưng một syscall filesystem có thể mất lâu; chỉ xảy ra khi bật trace. | Thấp |
| `main.py:6529-6546`, `3743-3773` | Tạo `VnOfficeApi`, trong đó khởi tạo `PerformanceLog` và `AutoRecoverStore`. `PerformanceLog` đọc `performance/settings.json`; `AutoRecoverStore` tạo thư mục recovery và dọn file mồ côi. | Filesystem/profile bị antivirus hoặc ổ đĩa chậm. Không có timeout API. Các thao tác này không gọi mạng/subprocess/UNO. | Thấp đến vừa trên máy mới hoặc recovery store bất thường |
| `main.py:6536-6546`, `6177-6200`, `6203-6228` | `build_launch_url()` và `webview.create_window()`. URL chỉ là `http://localhost:<port>`; riêng Sheet đọc separator locale qua Win32/`locale.localeconv()`. | `create_window()` là lời gọi đồng bộ của pywebview, không có timeout do app đặt. Backend thường chỉ hoàn tất object window tại đây; WebView2 cold thường được khởi tạo khi `webview.start()`, nhưng cần xác minh bằng trace runtime. | Vừa; điểm cần đo, nhưng chưa phải bằng chứng WebView2 đã treo ở đây |
| `main.py:6551-6555`, `6596-6600` | Kiểm tra `is_file()` cho các file restore và icon. | Filesystem rất chậm. Không có vòng lặp lớn trong luồng thông thường. | Thấp |
| `main.py:6559-6562`, `1611-1627`, `1590-1608` | Khi mở DOCX Writer, `_initial_open_skips_engine_prewarm()` có thể mở ZIP và đọc toàn bộ các member `word/*.xml` để tìm `txbxContent`, trước khi tạo thread prewarm. | DOCX rất lớn, file trên ổ/network redirect, antivirus giữ file, ZIP lỗi. Không có timeout; đây là I/O đồng bộ thật trên main thread. Với blank launch hoặc Sheet/Slides thông thường không chạy nhánh này. | Vừa cho launch mở DOCX; thấp cho blank first launch |
| `main.py:6560`, `5167-5185` | `api._start_document_engine()` chỉ đánh dấu và gọi `threading.Thread(... _PERSISTENT_SOFFICE.prepare ...)`; không `join()`/`wait()` trên main thread. | Tạo thread có thể lỗi tức thời (`RuntimeError`), còn việc spawn worker/UNO nằm ngoài main thread. | Không phải điểm block main |
| `main.py:6573-6583`, `6589-6608` | Set AppUserModelID và đăng ký event handlers. | Win32/pywebview API lỗi; lỗi đều được bắt hoặc chỉ log. Không có chờ khóa/mạng. | Thấp |
| `main.py:6618-6625` | `webview.start(...)` vào vòng lặp GUI; callback chỉ set `_INSTANCE_DISPATCH_READY`. | Khởi tạo WebView2 Runtime lần đầu, tạo browser process/profile, renderer navigation tới localhost, hoặc contention CPU/RAM/Edge runtime với browser đang mở. Không có timeout ứng dụng bao quanh lời gọi này; nếu backend không vào loop thì process vẫn sống nhưng UI không hiện. | **Cao nhất** |

## Đường soffice/UNO và timeout

Đường prewarm hiện tại là:

```text
main.py:6560
  -> thread daemon: main.py:5176-5181
  -> _PersistentSofficeManager.prepare(): main.py:1242-1252
  -> _ensure_locked(): main.py:1210-1240
  -> _SofficeUnoWorker.start(): main.py:990-1057
  -> worker subprocess
  -> soffice_uno_worker.py:448-488
```

- `main.py:1008-1020` gọi `subprocess.Popen()` trong worker thread, không phải main thread.
- Parent chờ handshake tối đa 100 giây tại `main.py:1030-1033`; hết hạn thì gọi `stop(grace_seconds=0.5)` và báo lỗi trong background (`main.py:1031-1037`, `1250-1252`).
- Worker gọi soffice ở `soffice_uno_worker.py:462-469`, sau đó `_connect()` có deadline retry 90 giây tại `soffice_uno_worker.py:44-56`, đồng thời phát hiện process đã chết. Tuy nhiên một lần `resolver.resolve()` riêng không có timeout nội tại; nếu lời gọi UNO đó tự kẹt, deadline chỉ được kiểm tra sau khi lời gọi trả về. Parent vẫn có mốc chờ handshake 100 giây và cơ chế stop/kill worker, nhưng đây không phải hard timeout tuyệt đối cho từng syscall/UNO call.
- Vì `prepare()` không được `join()` trước `webview.start()`, soffice treo/chậm không làm main thread chờ theo. Nó vẫn có thể tranh CPU/IO/profile lock với WebView2 và làm toàn máy chậm, nhưng đó là contention gián tiếp, không phải block trực tiếp.
- Các operation UNO sau khi UI đã lên có timeout riêng (`main.py:1115`, `1141`), không nằm trên first-paint path.

## Kết luận ứng viên

Ứng viên số 1 là **WebView2/pywebview tại `main.py:6618-6625`**, đặc biệt trên máy mới/cold runtime hoặc khi Edge/WebView2 đang chịu contention với trình duyệt đang mở. Lý do: đây là điểm duy nhất chắc chắn giữ main thread trước khi UI loop chạy, không có timeout ứng dụng, và không có log “đã vào GUI loop” trước callback. Trình duyệt mở không chiếm port static server theo cách làm bind `8080` thất bại; tác động hợp lý hơn là contention tài nguyên/runtime/profile.

Ứng viên số 2 trong ca mở file là DOCX preflight tại `main.py:6559` → `1590-1608`; nó có I/O đồng bộ không timeout nhưng chỉ đọc ZIP để quyết định prewarm, không phải mọi lần mở app.

Soffice prewarm là ứng viên gián tiếp: parent có ngưỡng chờ handshake khoảng 100 giây và worker có deadline retry pipe khoảng 90 giây ở background, nhưng một `resolver.resolve()` có thể tự kẹt lâu hơn trước khi deadline được kiểm tra. Dù vậy, theo code hiện tại nó không thể là nguyên nhân trực tiếp làm main thread đứng trước `webview.start()`.

## Đề xuất patch tối thiểu — chờ lead verify

Chỉ đề xuất, chưa triển khai:

1. Thêm mốc trace ngay trước `webview.start()` và trong callback vào GUI loop; thêm watchdog daemon 15–30 giây. Nếu callback chưa chạy, ghi lỗi chẩn đoán và hiển thị thông báo native “WebView2 chưa khởi tạo” để không còn trạng thái process sống nhưng không có tín hiệu. Không tự timeout/kill `webview.start()` từ thread khác vì vòng lặp GUI thuộc main thread và việc cưỡng bức thoát có rủi ro.
2. Giữ soffice prewarm ở background như hiện tại; nếu cần giảm contention, chỉ hiển thị trạng thái timeout/failure sau khi UI lên, không đưa `prepare()` về main thread.
3. Với DOCX preflight, cân nhắc giới hạn kích thước/đọc nền có kiểm soát và fallback an toàn; phải được lead xác nhận vì thay đổi quyết định CLI-vs-UNO.

## Handoff

- Objective: audit nguyên nhân treo first launch trước GUI loop.
- Files changed: `docs/qa/STARTUP-HANG-AUDIT.md`.
- Core patch: None.
- Commit: **BLOCKED** — Git index nằm ngoài vùng ghi của sandbox tại `E:\VN OFice\.git\worktrees\VNOffice-wt-codex-startup`; chưa push/merge.
- Tests/build: **NOT RUN** — audit tĩnh, không có môi trường WebView2 cold/bản cài mới để tái hiện; không claim đã tái hiện treo.
- Next action: lead chạy bản cài mới với startup trace, đối chiếu mốc “before webview start”/“GUI loop entered”, rồi quyết định watchdog/WebView2 diagnostic patch.

## Cập nhật lead — 07/12/2026

- Đã HIỆN THỰC phần đầu đề xuất #1 (rủi ro = 0, opt-in): thêm 2 mốc trace trong `main.py`:
  - `pywebview_start_calling` — ngay trước `webview.start(...)`.
  - `pywebview_gui_loop_entered` — trong callback vào vòng lặp GUI (thay cho lambda set cờ).
  Hai mốc này chỉ ghi khi bật `VNO_STARTUP_TRACE_FILE`, không đổi hành vi production.
- Cách đo khi tái hiện treo: bật trace rồi mở app; nếu log có `pywebview_start_calling` mà KHÔNG có `pywebview_gui_loop_entered` → xác nhận ứng viên #1 (kẹt trong `webview.start`, WebView2 cold/contention). Khi đó mới thêm watchdog + thông báo native (chưa làm vì rủi ro báo nhầm trên máy khởi động chậm).
- Lỗi “tắt hẳn mở lại không được” (relaunch đâm vào instance treo) đã sửa riêng ở fix chặn ân hạn single-instance (cùng nhánh) — nên kể cả khi lần đầu treo, giờ đóng/mở lại là vào được.
