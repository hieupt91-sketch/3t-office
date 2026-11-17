# Đóng gói `ooxml-engine` cho app desktop (Windows, macOS)

App (`platform/ooxml/engine_client.py`) chạy engine như tiến trình con nói JSON Lines qua stdio. Engine được tìm theo thứ tự:
1. biến môi trường `OOXML_ENGINE_PATH` (tệp phải tồn tại, không thì coi như không có);
2. `bin/ooxml-engine(.exe)`, `bin/ooxml-engine/…` cạnh gốc ứng dụng;
3. bản dựng cục bộ trong `ports/ios/OOXMLKit/.build/…`.
Không có engine ⇒ app giữ đường LibreOffice cũ (cờ `VNO_OOXML_ENGINE*` mặc định tắt).

## Bản dựng sẵn từ CI (`.github/workflows/engine-binaries.yml`, không phải cổng bắt buộc)
| Nền tảng | Artifact | Cách dựng | Ghi chú |
|---|---|---|---|
| macOS | `ooxml-engine-macos-universal` | `swift build -c release --product ooxml-engine --arch arm64 --arch x86_64` | một tệp chạy cả Apple silicon lẫn Intel; dùng runtime Swift của hệ điều hành |
| Windows x64 | `ooxml-engine-windows-x64` | `swift build -c release --product ooxml-engine --static-swift-stdlib` (Swift 6.1.3, `windows-latest`) | `continue-on-error` (thử nghiệm); mục tiêu: không cần gói DLL Swift. CI chạy smoke lần thứ hai với PATH đã bỏ thư mục Swift để kiểm điều này |
Mỗi artifact kèm `*.sha256`. Mọi bản dựng chạy `scripts/ooxml_engine_smoke.py` (thao tác thật qua stdio trên fixture: mở lười, đọc `range`, bố cục + `contentBounds`, định dạng, `xlsx.save`, `docx.save`, đọc pptx, gồm tệp `<sst/>` tự đóng và tiền tố `x:`+BOM) trước khi tải lên.

## Kiểm trên máy của bạn
```
python scripts/ooxml_engine_smoke.py --engine <đường dẫn ooxml-engine[.exe]>
python scripts/ooxml_perf_check.py   --engine <đường dẫn> --repeats 3 "<thư mục tệp xlsx>"
```
Smoke phát hiện nhanh: thiếu DLL/runtime, sai kiến trúc, lỗi mã hóa đường dẫn tiếng Việt, tệp lạ không mở được.

## Chưa làm / chưa kiểm (nói rõ)
- Windows liên kết tĩnh: chưa biết kết quả cho đến khi CI chạy (xem tab Actions); nếu thất bại thì phương án dự phòng là gói kèm DLL runtime của Swift cạnh `ooxml-engine.exe` (đo kích thước gói khi đó).
- Chưa ký số (Authenticode trên Windows, codesign + notarize trên macOS): app đóng gói cần ký cả engine; Gatekeeper/SmartScreen có thể chặn tệp tải xuống chưa ký.
- Chưa tích hợp vào quy trình đóng gói app (`bin/`): cần agent Windows/Mac nhận artifact vào bộ cài.
- Bộ đối chiếu Microsoft Office cho Mac (`tests/macos/oracle/engine_office_check.sh`) vẫn chặn ở quyền Automation (-1712); Windows chưa cho COM (#11). Chưa có kiểm bằng Office thật ở cả hai nền tảng.
