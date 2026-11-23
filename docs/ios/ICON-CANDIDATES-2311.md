# ICON-REDO-2311 — Mẫu icon ứng viên cho VNOfficeMobile (3T Office)

Icon cũ (cam → đỏ, chữ "3T" đọc nhầm thành "BT", có nêm xanh tím ở góc dưới-phải)
bị đánh giá "xấu quá, chuối quá". Đây là 4 mẫu thay thế — gọn, hiện đại, chuyên
nghiệp, nhãn hiệu NGUYÊN BẢN của 3T Office, không giống Microsoft/Office/Google/
iWork hay sản phẩm nào khác. Không nêm góc, không bo góc sẵn, không alpha (PNG RGB
đục toàn khung — iOS tự bo góc).

Bộ ba màu suite dùng xuyên suốt (cố ý khác hệ xanh-lục-cam của sản phẩm khác):
**tím = Doc, teal = Sheet, hồng san hô = Slide.**

## Các mẫu

**Mẫu 1 — Chữ lồng "3T" (duotone).**
Màu: nền xanh indigo thẫm `#273573→#171f47`, chữ trắng. Ý tưởng: chữ lồng "3T"
geometric-sans, số 3 mở counter về trái (không còn giống chữ B), T cân đối — điềm
đạm, dễ nhận diện thương hiệu "3T".

**Mẫu 2 — Ba thẻ xoè (suite).**
Màu: nền sáng `#eef1f8→#dbe1ef`; ba thẻ tím `#5b53e6` / teal `#15b7a6` / san hô
`#ff6a7b`. Ý tưởng: ba thẻ tài liệu bo góc xếp xoè như quạt (Doc/Sheet/Slide), có
bóng mềm bake sẵn — nói thẳng "đây là bộ ứng dụng văn phòng", hiện đại và phẳng.

**Mẫu 3 — Trang tài liệu gập góc.**
Màu: nền teal thẫm `#0f6b66→#0a4a46`, trang trắng, ba vạch nội dung tím/teal/san
hô. Ý tưởng: một trang giấy bo góc gập góc trên-phải (biểu tượng tài liệu kinh
điển, trung tính), ba vạch màu ám chỉ ba app của suite.

**Mẫu 4 — Số "3" chủ đạo, nét chuyển màu bộ ba.**
Màu: nền than chì `#272b36→#14161d`; nét số 3 chuyển tím→teal→san hô. Ý tưởng: một
số "3" đậm, tự tin, chiếm trọn khung, gói ba màu suite trong một glyph — tối giản,
sang, nổi bật trên màn hình.

## Đề xuất xếp hạng (của người thực hiện)
1. **Mẫu 2 (Ba thẻ xoè)** — khuyến nghị chính: nói rõ nhất "đây là bộ ứng dụng
   văn phòng", tinh tế, thân thiện, đọc tốt ở mọi cỡ, màu thương hiệu riêng.
2. **Mẫu 3 (Trang gập góc)** — á quân chắc tay: chuyên nghiệp, tương phản tốt
   trên nền teal, an toàn.
3. **Mẫu 4 (Số 3 chuyển màu)** — nổi bật/sang nhất trên nền tối, nhưng chỗ thắt
   giữa số 3 hơi nhọn và hình trừu tượng (không nói thẳng "văn phòng").
4. **Mẫu 1 (Chữ lồng 3T)** — chắc chắn, đúng thương hiệu "3T", nhưng kiểu
   monogram cảm giác hơi chung chung so với 2/3.

Cả 4 mẫu đều đạt chuẩn để phát hành; chọn theo gu của chủ.

## Bằng chứng render
- Ảnh so sánh (đánh số 1–4, kèm hàng 60px chứng minh đọc được khi nhỏ):
  `docs/ios/evidence/icon-redo-2311/contact-sheet.png`
- Mỗi mẫu: `candN-...-1024.png`, `-180.png`, `-60.png` cùng thư mục.
- Script tạo (thuần Python chuẩn, tái lập được):
  `ports/ios/VNOfficeMobile/release/icon/candidates/` (`iconlib.py`,
  `cand1_monogram.py`, `cand2_cards.py`, `cand3_fold.py`, `cand4_glyph3.py`,
  `build_all.py`).

## Khi chủ chọn 1 số
Việc thay vào bộ icon đang cài là thay-một-dòng:
1. Tạo master từ script của mẫu được chọn (ví dụ mẫu 2):
   `python3 cand2_cards.py` rồi dùng master 1024 đó làm nguồn, HOẶC chỉnh
   `make-appicon.py` để gọi `build_sample` của mẫu đó.
2. Sinh đủ các cỡ iOS (sips downscale như `make-appicon.py` đang làm) và ghi lại
   `Contents.json`.
3. Chạy lại bước kiểm tra/validate icon (không alpha, đúng kích thước, RGB đục).

Chưa thay gì trong `Assets.xcassets/AppIcon.appiconset/` — chờ chủ chọn số trước.
