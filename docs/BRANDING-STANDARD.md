# CHUẨN NHẬN DIỆN 3T OFFICE (Logo · Icon · Biểu tượng)

> Tài liệu chuẩn branding dùng chung cho VN Writer (Doc), VN Sheet (Sheet), VN Slides (Slide) và bộ suite 3T Office.
> Mọi agent (Claude/Codex/agy/grok…) PHẢI theo file này khi đụng tới logo, icon ứng dụng, hay biểu tượng trong giao diện.
> Cập nhật: 07/12/2026. Chủ sở hữu vùng: Design/Brand (theo AGENTS.md §5). Đổi bản sắc màu/biểu tượng suite phải có owner chốt.

---

## 0. Nguyên tắc gốc

1. **MỘT nguồn sự thật cho mỗi tài sản.** File SVG trong `branding/` là nguồn gốc. Mọi định dạng khác (`.ico` cho Windows, logo trong app) phải *mô phỏng đúng* SVG, không được tự vẽ lệch.
2. **3 app là 3 sản phẩm riêng, chung một bộ nhận diện.** Giống Microsoft Office (Word/Excel/PowerPoint): mỗi app có màu + icon riêng, nhưng cùng ngôn ngữ thiết kế (khối bo góc, nền gradient, viền sáng, bóng đổ, điểm nhấn vàng).
3. **Không sao chép tài sản độc quyền.** Hình khối phải do ta tự vẽ. Quy ước *màu theo loại* (Doc xanh / Sheet lục / Slide cam-đỏ) là quy ước phổ biến (LibreOffice, WPS, OnlyOffice đều dùng) — được phép, nhưng KHÔNG dùng logo, font biểu tượng, hay hình vẽ của Microsoft.
4. **Không phụ thuộc font hệ thống trong logo.** Logo không được render bằng thẻ `<text>` + font cài sẵn (máy thiếu font sẽ vẽ sai). Chữ trong logo phải là path.

---

## 1. Tên & cấu trúc thương hiệu

- **Suite:** `3T Office` (tên hiển thị khắp nơi: installer, lối tắt, About).
- **3 ứng dụng (tên ngắn, dùng trên lối tắt/taskbar):** `Doc` · `Sheet` · `Slide`.
- Tên kỹ thuật nội bộ giữ nguyên: `writer` / `sheet` / `slides` (id app, tên file icon).
- Không trộn tên cũ "VN Office / VN Writer…" vào nhận diện mới (chỉ giữ để gỡ lối tắt cũ).

---

## 2. Bảng màu chuẩn (color tokens)

Mỗi app một cặp gradient nền (sáng ở trên-trái → đậm ở dưới-phải) + dùng chung **vàng nhấn** và **bộ trung tính**.

| Token | Hex | Dùng cho |
|---|---|---|
| `doc.bg.start` | `#1B6AB8` | nền Doc (xanh dương) — đầu gradient |
| `doc.bg.end` | `#0B3C6E` | nền Doc — cuối gradient |
| `sheet.bg.start` | `#16803D` | nền Sheet (xanh lục) |
| `sheet.bg.end` | `#0A5024` | nền Sheet |
| `slide.bg.start` | `#D9531E` | nền Slide (cam-đỏ) |
| `slide.bg.end` | `#8F260A` | nền Slide |
| `suite.bg.start` | `#FF8A00` | nền suite 3T Office (cam-đỏ) — đầu gradient |
| `suite.bg.end` | `#E63500` | nền suite — cuối gradient |
| `suite.blue.start` | `#1A5FE8` | dải xanh nhấn góc dưới-phải suite |
| `suite.blue.end` | `#0A30A0` | dải xanh nhấn (đậm) |
| `accent.gold.light` | `#FCD34D` | điểm nhấn vàng (sáng) |
| `accent.gold` | `#F59E0B` | điểm nhấn vàng (chuẩn) — bút Doc, đường xu hướng Sheet, chấm Slide, chữ V suite |
| `accent.gold.deep` | `#D97706` | vàng (đậm) |
| `surface.white` | `#FFFFFF` | vật thể trắng (trang giấy, màn hình, thẻ bảng) |
| `rim.white` | `#FFFFFF` @ opacity 0.20 | viền sáng trong của khối |
| `shadow` | `#000000` @ opacity 0.25 | bóng đổ vật thể |

> **CANONICAL = giá trị trong `branding/icons/*.svg`.** Các giá trị khác đang tồn tại (`#0F4C81`, `#0F6D38`, `#B53818`, `#C01E17` trong `platform/ui-kit/icons.js`; `#C01E17` ở brandLogo) là **lệch chuẩn — cần sửa về bảng trên** (xem §6).

---

## 3. Hình khối icon ứng dụng (app tile)

Lưới thiết kế **256×256**. Mọi app-icon dùng chung khung:

- **Khối nền:** **squircle kiểu iOS** (góc bo liền mượt, continuous corner) cùng footprint `x16 y16 w224 h224`, tô gradient nền của app (hướng chéo `20,20 → 236,236`). Path chuẩn (SVG, footprint 16..240): `M128 16C37.21 16 16 37.21 16 128C16 218.79 37.21 240 128 240C218.79 240 240 218.79 240 128C240 37.21 218.79 16 128 16Z`. Normalized 32: `M16 0C3.03 0 0 3.03 0 16C0 28.97 3.03 32 16 32C28.97 32 32 28.97 32 16C32 3.03 28.97 0 16 0Z` (scale k=L/32, offset gốc). GDI+: hàm `New-SquirclePath` trong `generate-icons.ps1`.
- **Viền sáng trong:** đã BỎ (icon iOS phẳng, không viền hairline).
- **Vật thể chính:** trắng (`surface.white`) với gradient trắng→phớt màu app, có bóng đổ `dy=4 stdDeviation=6 opacity=0.25`.
- **Điểm nhấn vàng** (`accent.gold`): 1 chi tiết nhỏ mỗi app.
- Icon nhỏ (≤24px) bỏ bóng/viền, bo góc `~18%`, lề `1px` (xem `generate-icons.ps1`).

**Ý tưởng biểu tượng mỗi app (giữ cố định):**

| App | Màu | Biểu tượng | Nhấn vàng |
|---|---|---|---|
| **Doc** | xanh dương | trang giấy gấp góc + 3–4 dòng chữ | ngòi bút |
| **Sheet** | xanh lục | thẻ bảng có thanh tiêu đề + lưới + cột số liệu tăng dần | đường xu hướng + chấm |
| **Slide** | cam-đỏ | màn trình chiếu 16:9 trên giá đỡ + nút play/tam giác | chấm tròn góc |
| **3T Office (suite)** | cam-đỏ | chữ **"3T"** trắng (dạng path) + dải xanh góc dưới-phải | dải xanh `suite.blue.*` |

---

## 4. Logo suite 3T Office — CHÍNH THỨC: "3T"

**Owner chốt 07/12/2026: dùng logo chữ "3T"** (nền cam-đỏ gradient `suite.bg.*`, chữ **"3T"** trắng bo tròn, dải xanh `suite.blue.*` góc dưới-phải, viền sáng + bóng chuẩn §3).

- Chữ "3T" là **path vector** (không `<text>`/font) → `branding/icons/vnoffice.svg`, `branding/3t/3t-mark.svg`, và `brandLogo` trong `platform/ui-kit/icons.js` dùng cùng một hình. `.ico` do `generate-icons.ps1` vẽ lại **đúng geometry đó** bằng GDI+ (bezier + 2 thanh chữ T).
- Phương án cũ "V vàng + sao" đã **bỏ** — không dùng lại.

---

## 5. Biểu tượng trong giao diện (ribbon / thanh công cụ)

- Nguồn tập trung DUY NHẤT: `platform/ui-kit/icons.js` (object `ICONS`). Nút ribbon lấy icon qua đây — không nhúng SVG rời rạc trong từng file app.
- Phong cách: **đa sắc (multi-tone)**, `viewBox="0 0 24 24"` (logo app/brand có thể 32), nét `stroke-width` 1.2–1.5, bo góc nhẹ, nền khối bo `rx≈5`.
- Thêm icon mới: đặt trong `ICONS`, theo đúng viewBox 24 + bảng màu chức năng đang dùng (xanh file, lục xác nhận/thêm, đỏ xoá/cảnh báo, vàng nhấn).
- 3 logo app/brand trong `icons.js` (`appWriter/appSheet/appSlides/brandLogo`) phải đồng bộ **màu + ý tưởng** với §2/§3 (hiện đang lệch — §6).

---

## 6. Rà soát đồng bộ 07/12/2026 — các điểm LỆCH (ĐÃ SỬA trên nhánh `claude/branding-standard`)

> Trạng thái: L1–L4, L6, L7 ✅ đã sửa + kiểm ảnh (16–256px). L5 ✅ `.ico` đã vẽ lại khớp SVG (vẫn là 2 code-path, xem ghi chú).

| # | Vị trí | Lệch | Sửa về |
|---|---|---|---|
| L1 | `icons.js appWriter` | xanh `#0F4C81`, biểu tượng chữ "W" | `doc.bg.*`, ý tưởng trang giấy+bút (hoặc giữ W nhưng đúng màu — chốt ở §7) |
| L2 | `icons.js appSheet` | lục `#0F6D38` | `sheet.bg.*` |
| L3 | `icons.js appSlides` | đỏ-cam `#B53818` | `slide.bg.*` |
| L4 | `icons.js brandLogo` | đỏ `#C01E17` | `suite.bg.*` `#D32F2F` |
| L5 | `generate-icons.ps1` | vẽ lại tay bằng GDI+, dễ trôi khỏi SVG | lý tưởng: raster hoá trực tiếp từ SVG; tối thiểu: ghi chú "mirror SVG" + kiểm khi đổi |
| L6 | `3t-mark.svg` | khung `x=4 rx=50`, gradient dọc, bóng khác, chữ bằng `<text>`+font | nếu giữ PA-B: đưa về khung §3, chữ thành path |
| L7 | nhận diện suite | PA-A (V+sao) vs PA-B (3T) song song | chốt 1 (§7) rồi đồng bộ cả 3 nguồn |

**Đang ĐÚNG chuẩn (giữ nguyên):** 3 file `branding/icons/{writer,sheet,slides}.svg` khung + gradient + nhấn vàng nhất quán; bộ icon chức năng trong `icons.js` (fileNew/fileOpen/…) nhất quán 24px đa sắc.

---

## 7. QUYẾT ĐỊNH OWNER (đã chốt 07/12/2026)

1. **Nhận diện suite 3T Office:** chọn **"chữ 3T"** (nền cam-đỏ, dải xanh góc). → đã đồng bộ `vnoffice.svg`, `3t-mark.svg`, `brandLogo` (icons.js), `vnoffice.ico`.
2. **Biểu tượng Doc trong app:** **giữ chữ "W"** (chỉ chỉnh màu về `doc.bg.start` `#1B6AB8`) — ưu tiên ít rủi ro, không đổi bố cục. (Icon lối tắt/taskbar của Doc vẫn là trang giấy+bút — hai nơi khác style nhưng cùng màu xanh Doc; chấp nhận.)

**Còn lại (owner-run khi phát hành):** gói `.ico` mới + `icons.js` mới chỉ vào sản phẩm sau khi **build lại** gói cài. Bản dist hiện có (`E:\VNOffice-dist\VNOffice-0.9.19\icons\vnoffice.ico` + logo trong app) vẫn là bản cũ cho tới lần build kế tiếp.

---

## 8. Quy trình đổi icon/logo (checklist)

1. Sửa SVG gốc trong `branding/icons/` (hoặc `branding/3t/`) — theo §2/§3.
2. Chạy `branding/generate-icons.ps1` để sinh lại `.ico` đa độ phân giải (16–256).
3. Nếu là logo app/brand hiển thị trong app: cập nhật tương ứng trong `platform/ui-kit/icons.js`.
4. Copy icon vào gói phát hành (`<dist>/icons/`) — do quy trình build/installer lo.
5. Kiểm trực quan ở 16/24/32/48/256px (lối tắt, taskbar, Task Manager, "Open with", ribbon) trước khi gộp.
