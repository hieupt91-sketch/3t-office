# Chẩn đoán treo chuột Sheet

- Mục tiêu: ghi thời gian handler chuột và nhận biết renderer ngừng heartbeat, mặc định tắt.
- Hiện trạng: lưới dùng DOM listeners, desktop có bridge pywebview và server Python nội bộ.
- Thay đổi: cờ trong URL khởi chạy, bộ đo listener cài trước khi tải Sheet, API nhận log và luồng Python theo dõi heartbeat; không đổi adapter hay Core.
- Phụ thuộc: pywebview; log cục bộ trong thư mục dữ liệu người dùng.
- Rủi ro: đo và ghi nhiều log làm chậm khi bật; heartbeat thiếu có thể do bridge, khởi động hoặc cửa sổ nền, không chứng minh handler nào bị kẹt. JS không đọc được stack đang chạy khi luồng chính treo.
- Kiểm thử: cú pháp, thử luồng ghi log và cờ, bộ Node và i18n parity; tái hiện chuột thật cần người dùng.
- Hoàn tác: bỏ cờ môi trường; gỡ các thay đổi chẩn đoán nếu không còn cần.
