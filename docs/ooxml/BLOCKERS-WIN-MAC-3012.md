# Điểm chặn khi ráp OOXMLKit vào bản Windows và macOS (30/12/2026)

Ráp = ứng dụng gọi `ooxml-engine` cho phần mở, lưu XLSX. LibreOffice vẫn đi kèm và là đường mặc định; hai cờ
`VNO_OOXML_ENGINE_OPEN` và `VNO_OOXML_ENGINE` đều tắt. Thiếu engine hoặc engine lỗi thì ứng dụng chạy như trước.

## Dùng được ngay từ thứ Bảy

| Việc | Windows | macOS |
|---|---|---|
| Bản engine dựng sẵn trên GitHub Actions | có, x64, qua smoke test | có, Apple silicon và Intel; qua smoke test ở lượt của PR 71 |
| Ứng dụng tìm và chạy engine | có, ẩn cửa sổ dòng lệnh | có |
| Chép engine vào gói cài | `build-pilot.ps1 -OoxmlEngineDir`, CI dựng bộ cài và cài thử (02/01/2027) | `ports/macos/scripts/install-ooxml-engine.sh`, chạy thử trên macOS ở CI |
| Mở, sửa, lưu XLSX thật trong ứng dụng | **PASS** trên máy Windows của GitHub (7401d516): 24/24 bài sửa và lưu, 50/50 tệp ngẫu nhiên đúng từng ô, 12/12 PPTX, 12/12 DOCX | **PASS** trên Linux và macOS 15 (GitHub, 7401d516): 24/24 bài sửa và lưu, 50/50 tệp ngẫu nhiên đúng từng ô, 12/12 PPTX, 12/12 DOCX |

## Lỗi riêng của Windows đã gặp và đã sửa

Lưu đè lên tệp đang mở báo "Access is denied", **kể cả khi tắt engine**. Tiến trình LibreOffice chạy sẵn còn giữ tệp nguồn
sau khi chuyển đổi (đo bằng Restart Manager), Windows không cho thay tệp đang bị giữ. Nay trên Windows LibreOffice đọc một
bản sao tạm (`soffice_uno_worker.py`), bản sao được dọn sau khi dùng. Linux và macOS không đổi.

## Lỗi chỉ lộ ra ở ứng dụng đã cài (02/01/2027)

- **Windows:** bản cài chạy bằng `pythonw`, nhật ký đi vào `devnull` theo bảng mã cp1252. Dòng cảnh báo có chữ Việt ném lỗi ra
  giữa việc mở tệp, nên tệp có biểu đồ trên trang tên tiếng Việt kẹt ở 12% khi bật engine. Đã sửa trong `main.py`.
- **macOS:** mỗi lần khởi động tra ngược tên máy của 127.0.0.1; máy GitHub không có DNS ngược nên đứng 35 giây. Đã bỏ việc tra.

Bật cho bản thử: xem "Bật engine cho một bản cài" trong `ENGINE-PACKAGING.md`.

## Cần chủ dự án quyết

1. **Windows, ba tệp CRT Visual C++.** Không được gói kèm khi chưa có quyền phát tán. Đề xuất: bộ cài kèm gói Visual C++
   Redistributable chính thức. Chưa quyết thì engine chỉ chạy trên máy đã có sẵn gói đó; máy khác dùng LibreOffice.
2. **Windows, chữ ký số.** Cần chứng thư OV hoặc EV, khóa nằm trong token hoặc HSM. Chưa có thì Windows cảnh báo khi cài.
3. **macOS, ký và công chứng.** Cần tài khoản Apple Developer của tổ chức (mã D-U-N-S). Chưa có thì chỉ phát nội bộ.

Không mục nào chặn việc ráp và thử nội bộ; cả ba chặn việc phát cho người dùng ngoài.

## Cần máy thật

- Chạy `build-pilot.ps1` có engine, cài lên một máy Windows sạch, mở và lưu tệp thật.
- Trên Mac: đặt engine vào ứng dụng, chạy `scripts/ooxml_engine_smoke.py`, mở và lưu tệp thật.
- Mở tệp đã lưu bằng Microsoft Office thật (issue #11). Oracle trên Mac còn vướng quyền Automation (-1712), Windows chưa
  cho COM.

## Phần thư viện không thay được LibreOffice

PDF, in, `.doc`/`.xls`/`.ppt`, ODF, và tệp XLSX có biểu đồ, ảnh, bảng tổng hợp, ghi chú, trang được bảo vệ. Các tệp này đi
đường LibreOffice, nên **không bỏ LibreOffice khỏi bộ cài**. Kích thước engine Windows: 63,7 MB, cộng thêm vào bộ cài.
Writer và Slides chưa nối vào engine.
