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
| Windows x64 | `ooxml-engine-windows-x64` | `swift build -c release --product ooxml-engine --static-swift-stdlib` (Swift 6.1.3, `windows-latest`), rồi gom các DLL mà tiến trình thực sự nạp (đo bằng `Process.Modules`) cạnh exe | `continue-on-error` (thử nghiệm). **Đã đo ở CI:** exe 9,5 MB một mình KHÔNG chạy khi PATH sạch (0/6; `--static-swift-stdlib` không nhúng Foundation). Thư mục `dist` gồm exe + 16 DLL (Swift runtime, Foundation, ICU, dispatch, CRT Visual C++) = **63,7 MB** chạy **6/6 với PATH sạch** (chỉ thư mục hệ thống) — tức tự chứa. Artifact là một **thư mục**, không phải một tệp |
Mỗi artifact kèm `*.sha256`. Mọi bản dựng chạy `scripts/ooxml_engine_smoke.py` (thao tác thật qua stdio trên fixture: mở lười, đọc `range`, bố cục + `contentBounds`, định dạng, `xlsx.save`, `docx.save`, đọc pptx, gồm tệp `<sst/>` tự đóng và tiền tố `x:`+BOM) trước khi tải lên.

## Kiểm trên máy của bạn
```
python scripts/ooxml_engine_smoke.py --engine <đường dẫn ooxml-engine[.exe]>
python scripts/ooxml_perf_check.py   --engine <đường dẫn> --repeats 3 "<thư mục tệp xlsx>"
```
Smoke phát hiện nhanh: thiếu DLL/runtime, sai kiến trúc, lỗi mã hóa đường dẫn tiếng Việt, tệp lạ không mở được.

## Chưa làm / chưa kiểm (nói rõ)
- Windows: kích thước 63,7 MB do Foundation/ICU; giảm được nếu liên kết tĩnh Foundation (cần kiểm toolchain Windows có thư viện tĩnh) — chưa làm. Chạy trên máy người dùng cuối còn phụ thuộc Visual C++ Redistributable nếu không gói CRT (CI đã gói `vcruntime140`, `msvcp140`).
- **Giấy phép khi gói kèm:** DLL kèm theo gồm Swift runtime, Foundation, ICU (`_FoundationICU.dll`) và CRT Visual C++ — cần chủ dự án/agent Windows đưa vào danh mục kiểm giấy phép (`scripts/check-licenses.mjs`) và kiểm điều khoản phân phối lại trước khi phát hành; em chưa kiểm và không tự quyết phần pháp lý.
- Chưa ký số (Authenticode trên Windows, codesign + notarize trên macOS): app đóng gói cần ký cả engine; Gatekeeper/SmartScreen có thể chặn tệp tải xuống chưa ký.
- Chưa tích hợp vào quy trình đóng gói app (`bin/`): cần agent Windows/Mac nhận artifact vào bộ cài.
- Bộ đối chiếu Microsoft Office cho Mac (`tests/macos/oracle/engine_office_check.sh`) vẫn chặn ở quyền Automation (-1712); Windows chưa cho COM (#11). Chưa có kiểm bằng Office thật ở cả hai nền tảng.
