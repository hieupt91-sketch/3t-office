# PLAN — IOS-RELEASE-PREP-2311

TASK: Chuẩn bị VNOfficeMobile (iOS/iPadOS) cho bản build thử nghiệm (TestFlight và/hoặc development/ad-hoc) và chạy archive THẬT để chứng minh bản Release biên dịch + đóng gói được.
BRANCH/WORKTREE: `mobile/ios-cl-2211` @ `/Volumes/Data/Worktrees/mobile-ios-cl-2211`
OWNER đã cho phép: build thử nghiệm cho iPhone và iPad. KHÔNG bịa chứng chỉ/khoá.

## 1. Objective
- App có bộ biểu tượng hợp lệ (gồm 1024×1024), phiên bản hợp lý, Info.plist đúng cho phát hành thử.
- Có sẵn pipeline archive → export → upload (script + ExportOptions) cho CẢ hai đường: TestFlight và cài trực tiếp (development/ad-hoc).
- Chạy THẬT những gì chạy được trên máy này; ghi rõ bước nào thuộc về chủ.

## 2. Current capability (đầu phiếu)
- Xcode project `ports/ios/VNOfficeMobile/VNOfficeMobile.xcodeproj`, scheme dùng chung `VNOfficeMobile` + 2 test target. IOS-1 đã PASS (unit 8/0, UI 4/0 trên iPhone 17 & iPad Pro 13" M5), chế độ CHỈ XEM (cổng lưu đóng).
- Thiếu: AppIcon.appiconset có 0 PNG (chỉ Contents.json rỗng 1024). MARKETING_VERSION=0.1. Không có key `ITSAppUsesNonExemptEncryption`. Chưa có ExportOptions/scripts phát hành.

## 3. Những gì THIẾU để phát hành thử (và ai làm)
| Hạng mục | Làm được ở phiếu này | Cần chủ (ngoài máy/không bịa) |
|---|---|---|
| App icons (đủ cỡ + 1024) | ✅ tạo nguyên bản, kiểm bằng archive | — |
| Versioning + Info.plist | ✅ 0.9.13 / build 1, encryption=NO | — |
| ExportOptions + scripts | ✅ 3 plist + archive/export/upload.sh | — |
| Archive Release THẬT | ✅ ARCHIVE SUCCEEDED (ký Development) | — |
| **Chứng chỉ Apple Distribution** | ❌ máy không có | ✅ tạo trong Dev portal / để Xcode quản lý |
| **Provisioning App Store/Ad Hoc** | ❌ | ✅ tạo (App Store cho vn.office.VNOfficeMobile đã có sẵn theo ghi nhận) |
| **Khoá App Store Connect API (.p8)** | ❌ không có | ✅ tạo Issuer ID + Key ID + .p8 (KHÔNG commit) |
| **UDID iPhone + iPad** để cài dev/ad-hoc | ❌ không có máy cắm | ✅ lấy UDID, đăng ký, regenerate profile |
| **Upload TestFlight** | ❌ cần cert phân phối + API key + mạng | ✅ chạy `upload.sh` sau khi có khoá |

## 4. Hai đường phân phối (tóm tắt — chi tiết ở HANDOFF)
### A. TestFlight (App Store Connect)
1. Xác nhận App record cho `vn.office.VNOfficeMobile` (team 8L78RWCQ55).
2. Tạo chứng chỉ **Apple Distribution** + provisioning **App Store** (hoặc để Xcode quản lý tự động).
3. Tạo **App Store Connect API key**: Issuer ID, Key ID, tải `AuthKey_<KeyID>.p8` — để NGOÀI repo.
4. `archive.sh` → `export.sh` (ExportOptions-appstore.plist) → `upload.sh` (đặt `ASC_API_*`).

### B. Development / Ad-hoc (cài trực tiếp lên máy)
1. Lấy UDID iPhone/iPad (Finder/Xcode Devices), đăng ký trong Dev portal.
2. Regenerate profile **Development** (hoặc **Ad Hoc**) chứa UDID.
3. Cắm máy → `archive.sh` → `export.sh` (ExportOptions-development.plist / -adhoc.plist) → `xcrun devicectl device install app`.

## 5. Files/modules thay đổi (chỉ vùng iOS — AGENTS §2/§12)
- `ports/ios/VNOfficeMobile/release/icon/make-appicon.py` (MỚI, nguồn tạo icon, stdlib)
- `ports/ios/VNOfficeMobile/VNOfficeMobile/Assets.xcassets/AppIcon.appiconset/*` (13 PNG + Contents.json)
- `ports/ios/VNOfficeMobile/VNOfficeMobile.xcodeproj/project.pbxproj` (MARKETING_VERSION, ITSAppUsesNonExemptEncryption)
- `ports/ios/VNOfficeMobile/release/{ExportOptions-appstore,-development,-adhoc}.plist`, `{archive,export,upload}.sh`, `.gitignore`
- `docs/ios/PLAN-IOS-RELEASE-2311.md`, `docs/ios/RELEASE-NOTES-0.9.13-ios.md`, `docs/ios/HANDOFF-IOS-RELEASE-2311.md`, `docs/ios/evidence/ios-release-2311/*`

## 6. Dependency / Risk
- KHÔNG thêm third-party dependency. KHÔNG commit bí mật (.p8/.mobileprovision/.p12/.cer bị `.gitignore`).
- Rủi ro: team cert sẵn có (379VRLNN5A) khác team profile App Store (8L78RWCQ55) → phân phối thật phải do chủ ký bằng team 8L78RWCQ55. Archive Development ký được là nhờ cert 379VRLNN5A (chứng minh build/đóng gói OK), KHÔNG dùng để nộp Store.
- Icon tạo deterministic từ script → tái lập được; là nhãn hiệu NGUYÊN BẢN của 3T, không giống sản phẩm khác.

## 7. Test plan
- `xcodebuild archive` Release generic/platform=iOS (THẬT).
- Kiểm Assets.car nhúng AppIcon 1024 (`assetutil`), Info.plist (version/bundle id/encryption/device family).
- `xcodebuild test` iPhone 17 Simulator (CODE_SIGNING_ALLOWED=NO) — kỳ vọng unit 8/0, UI 4/0.
- Gates: `npm test` không hồi quy; i18n parity 0/0; swift test OOXMLKit không đụng (không sửa Sources/).

## 8. Rollback
- Mọi thay đổi khu trú trong `ports/ios/**` + `docs/ios/**`. Hoàn tác = `git revert` commit phiếu này. Không đụng vùng chung/app khác.
