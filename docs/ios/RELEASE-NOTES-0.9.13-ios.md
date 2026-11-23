# VN Office (3T Office) cho iPhone & iPad — Ghi chú bản thử nghiệm 0.9.13

Phiên bản: **0.9.13** (build 1) · Nền tảng: iOS/iPadOS 16.0 trở lên · iPhone + iPad
Kênh: TestFlight / cài thử nội bộ (development/ad-hoc)

Chào bạn, cảm ơn đã thử nghiệm **3T Office** trên iPhone/iPad. Đây là bản **Giai đoạn 1 (Phase 1)**: mục tiêu là mở và XEM tài liệu Office ngay trên máy, hoàn toàn **ngoại tuyến** (không cần mạng).

## Bản này làm được gì
- **Mở và xem** tài liệu:
  - **Văn bản (.docx)** — xem đoạn chữ tiếng Việt có định dạng (đậm/nghiêng/màu/cỡ/căn lề/tiêu đề) và bảng.
  - **Bảng tính (.xlsx)** — xem giá trị ô và công thức (tối đa khoảng 2000 dòng mỗi trang tính ở màn hình đầu).
  - **Trình chiếu (.pptx)** — xem tiêu đề, chữ trong khung và ghi chú của từng slide.
- **Mở tệp từ ứng dụng Tệp (Files)** — app chép một bản sao vào thư mục của app để xem (không đụng bản gốc).
- **Tài liệu mẫu** sẵn trong app để dùng thử ngay.
- **Giao diện tiếng Việt**, dùng chung bộ giao diện VN Office của bản máy tính (đóng gói sẵn trong app, chạy offline).
- **Trợ giúp trong app** (tiếng Việt): mục "Mở tệp", "Chế độ chỉ xem", "Nội dung hiển thị được".

## Giới hạn quan trọng của bản thử nghiệm (đọc kỹ)
- **CHỈ XEM — chưa lưu thay đổi.** Bạn có thể thử gõ/sửa trong phiên để xem thao tác, nhưng **nút Lưu bị từ chối** kèm thông báo tiếng Việt "chế độ chỉ xem". Tệp gốc **giữ nguyên từng byte**. Đây là quyết định an toàn: cổng ghi tài liệu (kiểm chất lượng lossless Q77B/M2b) **chưa mở**. Khi cổng mở, bản sau sẽ bật tính năng Lưu cho từng loại sửa đã kiểm.
- **Màn hình đầu tối giản.** Chưa hiển thị: hình ảnh, bố cục trang đầy đủ, một số định dạng nâng cao. Những phần này nằm trong kế hoạch Giai đoạn 2.
- Mở tệp rất lớn có thể chậm trên máy cũ.

## Định dạng hỗ trợ
`.docx` (Word), `.xlsx` (Excel), `.pptx` (PowerPoint) — chuẩn OOXML.

## Cần bạn phản hồi điều gì
- Tài liệu nào mở KHÔNG đúng (sai chữ, mất dấu tiếng Việt, sai bố cục) — gửi kèm tên/loại tệp nếu được.
- Chữ tiếng Việt có dấu hiển thị sạch không (iPhone và iPad).
- Thao tác chạm/cuộn/bàn phím có mượt không.

## Quyền riêng tư
- App chạy **offline**, xử lý tài liệu **ngay trên máy**. **Không** gửi nội dung tài liệu ra mạng/AI.
- Không dùng mã hoá riêng (khai báo `ITSAppUsesNonExemptEncryption = NO`).

Mọi góp ý xin gửi về nhóm phát triển. Cảm ơn bạn!
