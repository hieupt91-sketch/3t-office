# Đóng gói `ooxml-engine` cho app desktop (Windows, macOS)

App (`platform/ooxml/engine_client.py`) chạy engine như tiến trình con nói JSON Lines qua stdio. Engine được tìm theo thứ tự:
1. biến môi trường `OOXML_ENGINE_PATH` (tệp phải tồn tại, không thì coi như không có);
2. `bin/ooxml-engine(.exe)`, `bin/ooxml-engine/…` cạnh gốc ứng dụng;
3. bản dựng cục bộ trong `ports/ios/OOXMLKit/.build/…`.
Không có engine ⇒ app giữ đường LibreOffice cũ (cờ `VNO_OOXML_ENGINE*` mặc định tắt).

## Bật engine cho một bản cài (02/01/2027)
Ứng dụng đọc khóa `ooxmlEngine` trong `vnoffice-config.json` cạnh `main.py`:
```json
{ "ooxmlEngine": { "open": true, "save": true } }
```
- `open`: mở XLSX bằng engine. `save`: lưu XLSX bằng engine. Chỉ giá trị `true` mới bật; không có khóa này thì như cũ (tắt).
- Biến môi trường `VNO_OOXML_ENGINE_OPEN` và `VNO_OOXML_ENGINE` đã đặt sẵn, kể cả `0`, luôn thắng tệp cấu hình.
- Tắt lại: xóa khóa này rồi mở lại ứng dụng. Bản cập nhật giữ nguyên tệp cấu hình; cài lại bằng Setup.exe thì ghi đè.

| | Gói có engine, tắt | Gói thử, bật sẵn |
|---|---|---|
| Windows | `build-pilot.ps1 -OoxmlEngineDir <thư mục artifact>` hoặc `release-pilot.ps1 ... -OoxmlEngineDir <thư mục>` | `build-pilot.ps1 -OoxmlEngineDir <thư mục> -OoxmlEngineTrial`, rồi `build-installer.ps1` |
| macOS | `install-ooxml-engine.sh --engine <tệp> --app-root <.../app>` | thêm `--trial` |

`release-pilot.ps1` cố ý không có tham số bật: bật cho mọi người dùng là quyết định của chủ dự án.

## Bản dựng sẵn từ CI (`.github/workflows/engine-binaries.yml`, không phải cổng bắt buộc)
| Nền tảng | Artifact | Cách dựng | Ghi chú |
|---|---|---|---|
| macOS | `ooxml-engine-macos-universal` | `swift build -c release --product ooxml-engine --arch arm64 --arch x86_64` | một tệp chạy cả Apple silicon lẫn Intel (artifact trước 31/12/2026 chỉ có Apple silicon do lấy nhầm tệp trung gian); dùng runtime Swift của hệ điều hành |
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
- **Giấy phép khi gói kèm — đã rà 18/11/2026 (Windows).** Ba nhóm, ràng buộc khác hẳn nhau:
  - **Swift runtime + Foundation (12 DLL): Apache-2.0 kèm Runtime Library Exception.** Không vướng với sản
    phẩm đóng mã — điều khoản ngoại lệ sinh ra đúng để như vậy. Đã khai trong
    `scripts/audit-licenses/components.json`, toàn văn ở `THIRD-PARTY-NOTICES` mục 15. Cổng
    `node scripts/audit-licenses/check-licenses.mjs` PASS.
  - **ICU (`_FoundationICU.dll`, 35,9 MB): giấy phép Unicode v3**, kiểu cho phép; nghĩa vụ duy nhất là giữ
    thông báo bản quyền. Đã khai; `THIRD-PARTY-NOTICES` mục 16.
  - **CRT Visual C++ (`MSVCP140.dll`, `VCRUNTIME140.dll`, `VCRUNTIME140_1.dll`): KHÔNG ĐƯỢC GÓI KÈM** cho
    tới khi chủ dự án quyết. Thuộc tính tệp ghi rõ "Microsoft Corporation / Microsoft® Visual Studio®".
    Microsoft chỉ cho phát tán "Distributable Code" này cho **người có giấy phép Visual Studio hợp lệ**;
    bản dựng hiện sinh ra trên máy CI của GitHub nên quyền đó không đứng tên 3T. Hai đường gỡ:
    (a) bộ cài gọi gói **Visual C++ Redistributable chính thức** của Microsoft (gói nằm trong bộ cài nên
    vẫn cài được offline, và Windows Update vá lỗi bảo mật CRT hộ); (b) cài Visual Studio trên máy dựng
    của 3T để quyền phát tán đứng tên mình. Chưa chốt ⇒ **bước đóng gói phải loại ba tệp này ra.**
- **Chưa ký số.** Authenticode (Windows) và codesign + notarize (macOS). Rà 18/11: dịch vụ ký trên mây của
  Microsoft (Trusted Signing / Artifact Signing) **không dùng được** — chỉ nhận pháp nhân Mỹ/Canada và đòi
  lịch sử thuế từ 3 năm. Còn lại là mua chứng thư OV/EV từ CA thương mại (hoặc đại lý trong nước), khóa
  bắt buộc nằm trong token phần cứng/HSM từ 06/2023 nên **không ký tự động trên CI bằng token USB được**.
  macOS: tài khoản tổ chức cần mã D-U-N-S, tên pháp nhân phải khớp bản ghi D&B. Chủ dự án quyết, chưa mua.
- **Windows (30/12/2026):** `scripts/build-pilot.ps1 -OoxmlEngineDir <thư mục artifact>` chép engine vào
  `app\bin\ooxml-engine`, tự loại ba DLL CRT nói trên rồi chạy smoke test trên bản đã chép. Bỏ trống tham số thì gói như
  cũ, không có engine. CI (`package-windows`) chạy script này, dựng bộ cài, cài và thử ở mỗi lượt. Engine khởi động ẩn cửa sổ console; thiếu DLL thì
  thoát êm và app dùng LibreOffice.
- **macOS (31/12/2026):** `ports/macos/scripts/install-ooxml-engine.sh --engine <ooxml-engine từ artifact> --app-root
  <Versions/<phiên bản>/app>` kiểm mã băm, kiểm đủ hai kiến trúc, chạy smoke test rồi mới đặt vào `bin/ooxml-engine`. Engine hỏng
  thì bản đang có giữ nguyên. CI chạy script này trên macOS thật ở mỗi lượt. Khi chạy từ Xcode, `--app-root` là gốc kho.
  Gói `.pkg` phải ký lại engine cùng ứng dụng khi có tài khoản Apple.
- Bộ đối chiếu Microsoft Office cho Mac (`tests/macos/oracle/engine_office_check.sh`) vẫn chặn ở quyền Automation (-1712); Windows chưa cho COM (#11). Chưa có kiểm bằng Office thật ở cả hai nền tảng.
