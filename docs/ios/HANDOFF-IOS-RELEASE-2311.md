# Agent Handoff — IOS-RELEASE-PREP-2311
TASK: IOS-RELEASE-PREP-2311 — Chuẩn bị VNOfficeMobile cho bản build thử nghiệm (TestFlight và/hoặc development/ad-hoc) + chạy archive THẬT.
AGENT/ROLE: Claude (Opus 4.8) / iOS release
BRANCH: mobile/ios-cl-2211
WORKTREE: /Volumes/Data/Worktrees/mobile-ios-cl-2211
OBJECTIVE: App iOS/iPadOS có biểu tượng hợp lệ (gồm 1024), phiên bản 0.9.13, Info.plist đúng, pipeline archive→export→upload cho cả TestFlight và cài trực tiếp; chứng minh bản Release biên dịch + archive được. Bước ký phân phối + upload là của chủ.

OBJECTIVE ĐÃ ĐẠT (những gì làm được trên máy này):
- Icon nguyên bản "3T Office" (13 PNG + 1024 marketing) tạo deterministic bằng `release/icon/make-appicon.py`.
- MARKETING_VERSION=0.9.13, CURRENT_PROJECT_VERSION=1, ITSAppUsesNonExemptEncryption=NO; Info.plist xác nhận qua archive thật.
- 3 ExportOptions plist + 3 script (archive/export/upload) không chứa bí mật.
- `xcodebuild archive` Release generic/platform=iOS: **ARCHIVE SUCCEEDED** (ký Development THẬT), AppIcon 1024 nhúng trong Assets.car.
- `xcodebuild test` iPhone 17: unit 8/0, UI 4/0. npm test 3996/3996. i18n 0/0.

---

## TRẠNG THÁI PHÁT HÀNH — AI LÀM GÌ

| Thành phần | Trạng thái | Chủ cần làm |
|---|---|---|
| App icons (đủ cỡ + 1024) | ✅ XONG, kiểm qua archive | — |
| Version 0.9.13 / build 1, Info.plist | ✅ XONG, kiểm qua archive | — |
| ExportOptions + scripts | ✅ XONG, offline-ready | — |
| Archive Release (chứng minh build) | ✅ ARCHIVE SUCCEEDED | — |
| Chứng chỉ **Apple Distribution** | ❌ máy KHÔNG có | ✅ tạo / để Xcode quản lý |
| Provisioning **App Store** / **Ad Hoc** | ❌ | ✅ tạo (App Store profile cho vn.office.VNOfficeMobile đã ghi nhận có) |
| **App Store Connect API key** (.p8) | ❌ không có | ✅ tạo Issuer/Key/.p8 (KHÔNG commit) |
| **UDID** iPhone + iPad | ❌ không có máy cắm | ✅ lấy + đăng ký |
| Upload TestFlight | ❌ cần cert + key + mạng | ✅ chạy `upload.sh` |

Máy hiện tại chỉ có chứng chỉ **Apple Development: Trung Hieu Pham (team 379VRLNN5A)**; các provisioning profile đều thuộc team **8L78RWCQ55** (gồm một profile App Store cho `vn.office.VNOfficeMobile`). KHÔNG có Apple Distribution cert, KHÔNG có App Store Connect API key, KHÔNG có thiết bị cắm. Vì vậy đường **ký phân phối + upload** phải do chủ hoàn tất. **Tuyệt đối KHÔNG commit** `.p8`, `.mobileprovision`, `.p12`, `.cer` (đã có `release/.gitignore`).

> Lưu ý team: archive ở phiếu này ký bằng cert Development (team 379VRLNN5A) chỉ để CHỨNG MINH build/đóng gói. Bản nộp Store/cài thật phải ký bằng **team 8L78RWCQ55** (team của các provisioning profile). Khi chủ ký, đảm bảo `DEVELOPMENT_TEAM=8L78RWCQ55` và tài khoản Xcode đã đăng nhập có quyền team đó.

---

## ĐƯỜNG A — TESTFLIGHT (App Store Connect)

### A1. Xác nhận App record
- Vào App Store Connect → **My Apps**. Nếu chưa có, bấm **+ → New App**:
  - Platform: iOS; Bundle ID: **vn.office.VNOfficeMobile** (team **8L78RWCQ55**); tên hiển thị + SKU tuỳ chọn.
  - (Bundle ID phải đã được đăng ký trong Apple Developer → Identifiers; nếu chưa, tạo App ID trước.)

### A2. Chứng chỉ Apple Distribution + provisioning App Store
- **Cách dễ (khuyến nghị):** để Xcode quản lý tự động. Mở `VNOfficeMobile.xcodeproj` → target → Signing & Capabilities → tick **Automatically manage signing**, team = **8L78RWCQ55**. Xcode sẽ tự tạo Apple Distribution cert + App Store profile khi archive với `-allowProvisioningUpdates`.
- **Cách thủ công:** Apple Developer → Certificates → **+ → Apple Distribution** → tạo. Rồi Profiles → **+ → App Store** cho App ID `vn.office.VNOfficeMobile`.

### A3. App Store Connect API key (.p8) — để upload không cần mật khẩu
- App Store Connect → **Users and Access → Integrations → App Store Connect API → +**.
- Role: tối thiểu **App Manager**. Ghi lại:
  - **Issuer ID** (UUID ở đầu trang),
  - **Key ID**,
  - Tải tệp **`AuthKey_<KeyID>.p8`** (chỉ tải được MỘT lần). **Đặt NGOÀI repo**, ví dụ `~/private_keys/AuthKey_<KeyID>.p8`.

### A4. Một chuỗi lệnh archive → export → upload (dùng script đã commit)
```bash
cd ports/ios/VNOfficeMobile/release
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer

# 1) Archive (ký phân phối tự động — cần cert/profile ở A2; thêm -allowProvisioningUpdates nếu để Xcode tạo)
EXTRA_ARGS="-allowProvisioningUpdates DEVELOPMENT_TEAM=8L78RWCQ55" ./archive.sh

# 2) Export .ipa theo App Store
EXPORT_OPTIONS=./ExportOptions-appstore.plist ./export.sh

# 3) Upload lên TestFlight (đặt khoá API — KHÔNG commit)
export ASC_API_KEY_ID=<Key ID>
export ASC_API_ISSUER_ID=<Issuer ID>
export ASC_API_KEY_PATH=~/private_keys/AuthKey_<KeyID>.p8
./upload.sh
```
- Sau khi upload, vào App Store Connect → TestFlight: đợi "Processing", điền Export Compliance (đã khai `ITSAppUsesNonExemptEncryption=NO` nên thường tự qua), thêm tester nội bộ.
- **Thay thế không cần API key:** mở app **Transporter** (Mac App Store) → kéo `.ipa` từ `release/build/export/` → **Deliver**.

---

## ĐƯỜNG B — DEVELOPMENT / AD-HOC (cài trực tiếp lên iPhone/iPad)

### B1. Lấy UDID thiết bị
- **Qua Finder (macOS):** cắm iPhone/iPad → mở Finder → chọn thiết bị ở thanh bên → bấm vào dòng thông tin dưới tên thiết bị cho tới khi hiện **UDID** → chuột phải → Copy.
- **Qua Xcode:** Window → Devices and Simulators → chọn thiết bị → trường **Identifier** chính là UDID.
- Làm cho CẢ iPhone và iPad.

### B2. Đăng ký UDID + regenerate profile
- Apple Developer → **Devices → +** → dán UDID (đặt tên), thêm từng thiết bị.
- Profiles → chọn (hoặc tạo) profile **Development** (hoặc **Ad Hoc** nếu phát .ipa cho nhiều máy) cho App ID `vn.office.VNOfficeMobile` → tick các thiết bị vừa thêm → **Generate** → tải về/để Xcode đồng bộ.
- (Development cần Apple Development cert — máy chủ đã có; Ad Hoc cần Apple Distribution cert — xem A2.)

### B3. Một chuỗi lệnh archive → export → cài
```bash
cd ports/ios/VNOfficeMobile/release
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer

# 1) Archive
EXTRA_ARGS="-allowProvisioningUpdates DEVELOPMENT_TEAM=8L78RWCQ55" ./archive.sh

# 2) Export .ipa (development hoặc ad-hoc)
EXPORT_OPTIONS=./ExportOptions-development.plist ./export.sh   # hoặc ExportOptions-adhoc.plist

# 3) Cắm thiết bị rồi cài trực tiếp
xcrun devicectl list devices                                   # lấy <device-id>
xcrun devicectl device install app --device <device-id> build/export/VNOfficeMobile.ipa
```
- Lần chạy đầu trên thiết bị: Cài đặt → General → VPN & Device Management → Tin cậy hồ sơ nhà phát triển.

---

## FILES CHANGED (chỉ vùng iOS + docs iOS — AGENTS §2/§12)
- `ports/ios/VNOfficeMobile/release/icon/make-appicon.py` (MỚI — nguồn tạo icon, Python chuẩn, không dependency)
- `ports/ios/VNOfficeMobile/release/icon/appicon-1024.png` (master để xem/duyệt)
- `ports/ios/VNOfficeMobile/VNOfficeMobile/Assets.xcassets/AppIcon.appiconset/` (13 PNG + Contents.json mới)
- `ports/ios/VNOfficeMobile/VNOfficeMobile.xcodeproj/project.pbxproj` (MARKETING_VERSION=0.9.13, ITSAppUsesNonExemptEncryption=NO, cả Debug+Release target app)
- `ports/ios/VNOfficeMobile/release/ExportOptions-appstore.plist`, `-development.plist`, `-adhoc.plist`
- `ports/ios/VNOfficeMobile/release/archive.sh`, `export.sh`, `upload.sh`, `.gitignore`
- `docs/ios/PLAN-IOS-RELEASE-2311.md`, `docs/ios/RELEASE-NOTES-0.9.13-ios.md`, `docs/ios/HANDOFF-IOS-RELEASE-2311.md`
- `docs/ios/evidence/ios-release-2311/archive-evidence.txt`, `appicon-1024.png`

## COMMANDS RUN (bước nặng qua heavy-lock `claude-rel`, DEVELOPER_DIR=Xcode, derivedData trong scratchpad, xoá sau)
- Tạo icon: `python3 make-appicon.py` (15 s) → 13 PNG + Contents.json; xem master 1024 + 120 + 20 (tự nhìn).
- `xcodebuild archive -scheme VNOfficeMobile -destination 'generic/platform=iOS' -configuration Release` (qua archive.sh).
- Kiểm archive: `PlistBuddy` trên Info.plist; `assetutil --info Assets.car` xác nhận AppIcon 1024 nhúng.
- `xcodebuild test -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO`.
- `npm test`; `node scripts/audit-0610/i18n_parity.mjs`; `plutil -lint` 3 plist; `bash -n` 3 script.

## BUILD RESULT
- **xcodebuild archive (Release, generic/platform=iOS): ARCHIVE SUCCEEDED.** Ký Development (Apple Development: Trung Hieu Pham / team 379VRLNN5A) + iOS Team Provisioning Profile (tự động). Archive 34 MB; `.app` 20 MB.
- `.app` Info.plist: CFBundleShortVersionString=0.9.13, CFBundleVersion=1, CFBundleIdentifier=vn.office.VNOfficeMobile, CFBundleDisplayName="3T Office", MinimumOSVersion=16.0, ITSAppUsesNonExemptEncryption=false, UIDeviceFamily=[1,2].
- Assets.car nhúng AppIcon đủ cỡ, gồm **Icon-1024.png 1024×1024** (marketing). Bước `Validate ... -validate-for-store` trong archive không báo lỗi.

## TEST RESULTS
- **xcodebuild test — iPhone 17 Simulator: TEST SUCCEEDED.** VNOfficeMobileTests 8/0, VNOfficeMobileUITests 4/0 (đúng mốc IOS-1). Thay đổi icon/version/plist KHÔNG làm hỏng app.
- **npm test: 3996/3996 PASS, 0 FAIL** — không hồi quy so với mốc IOS-1 (3996/3996).
- **i18n parity: PASS** — VI=3234 EN=3234 missingVI=0 missingEN=0 placeholderMismatch=0 (0/0).
- **swift test OOXMLKit: NOT RUN** — không đụng `Sources/` (đúng phạm vi; không cần chạy).

## KNOWN FAILURES / LIMITS
- Không test FAIL.
- Ký PHÂN PHỐI (App Store/Ad Hoc) và UPLOAD: **BLOCKED trên máy này** — thiếu Apple Distribution cert + App Store Connect API key + thiết bị cắm. Đây là bước của chủ (xem Đường A/B). Archive Development ký được chỉ để chứng minh build, KHÔNG dùng nộp Store.
- Deployment target giữ **16.0** (hợp lý, đã có sẵn; hạ xuống 15.0 có rủi ro API SwiftUI nên không đổi).

## RISKS
- Lệch team cert (379VRLNN5A) vs profile (8L78RWCQ55): chủ phải ký phân phối bằng team 8L78RWCQ55.
- Icon là ảnh raster tạo từ script; nếu đổi thiết kế, sửa `make-appicon.py` rồi chạy lại (deterministic). Là nhãn hiệu NGUYÊN BẢN của 3T, không giống sản phẩm khác.

## DEPENDENCIES/BLOCKERS
- Không thêm third-party dependency. Không commit bí mật. Không mạng lúc chạy (trừ upload — của chủ).

## CORE PATCH ID (if any): None (không sửa LibreOffice Core, không sửa OOXMLKit Sources/).

## NEXT ACTION
Chủ chạy Đường A (TestFlight) hoặc Đường B (cài trực tiếp) theo các bước trên. Không push từ phiếu này.
