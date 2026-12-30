# W3: lưu XLSX qua ooxml-engine (30/12/2026)

Cờ `VNO_OOXML_ENGINE=1`, **mặc định tắt**. Tắt cờ thì đường lưu LibreOffice không đổi.

## Cách chạy

1. Lúc mở và sau mỗi lần lưu, `sheet-engine-save.js` chụp nội dung từng ô cùng "phần khung" (FODS của sổ khi mọi ô trống).
2. Lúc lưu, nếu khung còn nguyên và chỉ nội dung ô đổi thì gửi danh sách ô cho `main.py: save_sheet_cells_in_place`.
3. `engine_save.py` gọi `xlsx.save`, kiểm CRC, kiểm không mất phần nào, chỉ những phần được phép mới đổi, rồi `main.py`
   kiểm tệp trên đĩa, giữ bản sao lưu và thay nguyên tử.
4. Bất kỳ điều gì khác (định dạng, hàng/cột, sheet, ghi chú, công thức mảng, mật khẩu, tệp bị người khác sửa...) đều về đường cũ.

Giới hạn đã biết: sheet đang đứng lúc lưu không được ghi lại khi đi đường engine; sổ trên 1,5 triệu ô không chụp nên đi đường cũ.

## Hai lỗi có sẵn tìm thấy khi kiểm (đã sửa, không phụ thuộc cờ)

- Mở XLSX có biểu đồ neo vào ô: các hàng của bảng dữ liệu trong biểu đồ bị đọc thành hàng của sheet, các hàng thật phía dưới
  bị thay hoặc mất; lưu lại thì mất luôn trong tệp. Sửa ở các bộ tách hàng/ô/bảng của `ooxml_zip_patch.py`.
- Mở sổ thứ hai trong cùng phiên: sửa ô đầu tiên không tính lại công thức vì còn đồ thị phụ thuộc của sổ trước.

## Kiểm đầu-cuối (giao diện thật trong Chromium, `main.py` thật, engine release Linux)

    python3 scripts/ooxml-e2e/make_fixtures.py /tmp/e2e
    OOXML_ENGINE_PATH=<engine> node scripts/ooxml-e2e/sheet-save.mjs /tmp/e2e

18/18 tình huống đạt; lượt đi engine mất khoảng 35-130 ms, lượt LibreOffice khoảng 310-440 ms trên cùng tệp nhỏ.
Windows, macOS và Excel thật: NOT RUN.
