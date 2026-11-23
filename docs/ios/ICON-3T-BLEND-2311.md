# ICON-3T-BLEND-2311 — Trộn logo thương hiệu 3T vào icon "ba thẻ" (candidate 2)

Chủ đã chọn **candidate 2** (ba thẻ xoè — tinh thần "bộ ứng dụng văn phòng") và muốn
**logo thương hiệu 3T thật** hoà vào đó. Tài liệu này mô tả 3 biến thể để chủ chọn,
cách xem bằng chứng, và lệnh áp dụng một bước.

Định hướng thẩm mỹ của chủ: **"khoa học mà vẫn có phong cách"** — chính xác, công nghệ,
tinh gọn nhưng không khô khan. Mỗi biến thể đều: căn theo lưới/keyline, canh giữa quang học,
giữ nhịp "ô vuông pixel" của logo 3T như một mô-típ dữ liệu có chủ đích (xếp theo lưới,
không rải lộn xộn; lược bớt ở cỡ nhỏ), nền chuyển màu phẳng sạch + lưới mảnh rất mờ gợi
"bản vẽ kỹ thuật". Tránh bóng loáng kiểu cũ ở phần nền, tránh rối mắt.

## Ba biến thể

| Mã | Ý tưởng | Nền đã chọn | Chất "khoa học + phong cách" |
|----|---------|-------------|------------------------------|
| **V-A** | Logo 3T là mark chính, căn giữa; mô-típ ba thẻ xoè làm **hậu cảnh** (chỉ bằng đường viền mảnh + nền cực nhạt) | **Navy** (bạc & cam nổi rõ) | Ba thẻ vẽ như "khung bản vẽ" xoè cân xứng sau mark; lưới mờ + chùm ô dữ liệu bay lên góc trên-phải theo lưới |
| **V-B** | Ba thẻ xoè phía trước (tím / trắng-teal / san hô), **mark 3T nằm trên thẻ trước** | **Sáng trung tính** | Bố cục thẻ căn lưới, bo góc đồng nhất, bóng đổ mềm tiết chế; thẻ trắng = "tài liệu" mang thương hiệu, dải tiêu đề teal phẳng sạch |
| **V-C** | Logo 3T **sạch, đậm, full-bleed**, không thẻ | **Navy** | Mark phóng to canh giữa quang học trên nền chuyển màu phẳng + lưới kỹ thuật mờ; giữ nguyên các ô pixel sẵn có của logo làm nhịp dữ liệu — **an toàn nhất ở cỡ nhỏ** |

Lý do nền: nền trắng của màn hình chính làm chữ **T bạc** của logo bị "chìm" (xem bản thử
V-A/V-C nền sáng trong quá trình làm). Vì vậy A và C dùng **navy sâu** để bạc & cam đọc rõ;
B dùng nền sáng vì mark nằm trên **thẻ trắng** nên bạc vẫn tương phản tốt.

## Bằng chứng (đã render, tự rà soát bằng mắt)

Thư mục: `docs/ios/evidence/icon-3t-blend-2311/`
- `contact-sheet.png` — bảng so sánh có nhãn V-A / V-B / V-C (~300px mỗi bản) + **hàng 60px thật** chứng minh độ đọc được ở cỡ nhỏ.
- `V-A-1024.png`, `V-A-180.png`, `V-A-60.png`
- `V-B-1024.png`, `V-B-180.png`, `V-B-60.png`
- `V-C-1024.png`, `V-C-180.png`, `V-C-60.png`

Nhận xét sau khi tự xem: logo đã **tách nền trắng sạch** (không viền trắng), giữ chữ T bạc
bên trong (không bị "ăn" vào), giữ cạnh anti-alias. Ở 60px: **V-C** đọc "3T" rõ nhất,
**V-A** vẫn nhận ra 3T (hơi nhiều chi tiết hơn), **V-B** đọc được "bộ thẻ" nhưng mark 3T
trên thẻ trở nên rất nhỏ — đây là hạn chế cố hữu của ý tưởng B ở cỡ nhỏ.

Khuyến nghị: **V-C** (chính, an toàn mọi cỡ) → **V-A** (vừa thương hiệu vừa gợi "bộ ứng dụng")
→ **V-B** (kể chuyện "suite" tốt nhất nhưng mark nhỏ khi thu nhỏ).

## Ràng buộc App Store đã đảm bảo
- 1 ảnh vuông, **full-bleed**, KHÔNG tự bo góc, KHÔNG tự thêm viền.
- **KHÔNG alpha** — PNG RGB đục (color-type 2), nền phủ kín khung.
- Đọc được ở 60 / 40 / 20px (đã kiểm tra bằng mắt).

## Công cụ (tái lập được, chỉ framework hệ thống)
- `ports/ios/VNOfficeMobile/release/icon/blend/blend_icon.swift` — Swift + CoreGraphics/CoreImage:
  nạp JPG, khử nền trắng (flood-fill từ viền + alpha mềm), ghép lên nền + thẻ, làm phẳng RGB đục, xuất PNG mọi cỡ.
- `contact_sheet.swift` — ghép bảng so sánh có nhãn (CoreText).
- `build.sh` — biên dịch công cụ.
- `render.sh` — sinh lại toàn bộ bằng chứng + contact sheet.

Không thêm phụ thuộc bên thứ ba; dùng `swiftc` có sẵn trên macOS.

## Áp dụng vào app (một lệnh) — CHƯA chạy, chờ chủ chốt

Hiện **chưa** thay icon trong `AppIcon.appiconset` (giữ nguyên để chủ chọn trước).
Khi đã chốt biến thể, chạy đúng một lệnh để sinh lại tất cả kích thước + cập nhật `Contents.json`:

```bash
cd ports/ios/VNOfficeMobile/release/icon/blend
./apply.sh C      # hoặc A, hoặc B
```

Lệnh này sinh `Icon-20/29/40/58/60/76/80/87/120/152/167/180/1024.png` vào
`ports/ios/VNOfficeMobile/VNOfficeMobile/Assets.xcassets/AppIcon.appiconset/` và ghi lại `Contents.json`.
