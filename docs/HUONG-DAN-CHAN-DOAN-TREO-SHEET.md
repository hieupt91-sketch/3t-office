# Ghi log khi Sheet treo do chuột

1. Đóng toàn bộ cửa sổ 3T Office trước khi thử, để cửa sổ mới nhận biến môi trường.
2. Mở PowerShell, chạy `$env:VNO_INPUT_WATCHDOG = "1"`, sau đó chạy lệnh hoặc đường dẫn tới 3T Office Sheet trong cùng cửa sổ PowerShell. Với mã nguồn: `python main.py --app sheet`.
3. Trong Sheet, thử bấm nhanh các ô, Ctrl+bấm nhiều ô, kéo chọn và cuộn cho đến khi gặp treo. Có thể thử cả bảng trống.
4. Gửi tệp `%LOCALAPPDATA%\VNOffice\updates\sheet-input-watchdog.log` cho người điều tra. Tệp ghi thời gian handler, loại sự kiện, stack lúc đăng ký và heartbeat; không ghi nội dung ô. Mở Developer Tools Console nếu cần xem log trực tiếp.
5. Để tắt, đóng ứng dụng rồi chạy `Remove-Item Env:VNO_INPUT_WATCHDOG` trong PowerShell, hoặc mở một PowerShell mới và chạy lại ứng dụng.

Khi bật, đo và ghi log có thể làm ứng dụng chậm. Bộ đo bao phủ các handler đăng ký bằng `addEventListener` sau khi khởi động, không đo handler gán qua thuộc tính `onclick` hay xử lý native. `heartbeat_missing` cũng có thể xảy ra khi bridge bận hoặc cửa sổ nền; stack là vị trí đăng ký handler chứ không phải stack đang chạy lúc treo. Nếu treo hoàn toàn, sự kiện đang chạy có thể chưa tới được Python; đối chiếu sự kiện cuối đã nhận và log Console sau khi ứng dụng phục hồi. Nếu cả tiến trình Python/GIL bị kẹt, watchdog Python cũng không ghi được cho đến khi tiến trình chạy tiếp.
