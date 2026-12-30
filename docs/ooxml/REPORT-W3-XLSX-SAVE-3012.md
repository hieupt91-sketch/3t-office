# W3: lưu XLSX qua ooxml-engine (30/12/2026)

Cờ `VNO_OOXML_ENGINE=1`, **mặc định tắt**. Tắt cờ thì đường lưu LibreOffice không đổi.

## Cách chạy

1. Lúc mở và sau mỗi lần lưu, `sheet-engine-save.js` chụp nội dung từng ô cùng "phần khung" (FODS của sổ khi mọi ô trống).
2. Lúc lưu, nếu khung còn nguyên và chỉ nội dung ô đổi thì gửi danh sách ô cho `main.py: save_sheet_cells_in_place`.
3. `engine_save.py` gọi `xlsx.save`, kiểm CRC, kiểm không mất phần nào, chỉ những phần được phép mới đổi, rồi `main.py`
   kiểm tệp trên đĩa, giữ bản sao lưu và thay nguyên tử.
4. Bất kỳ điều gì khác (chèn/xóa hàng cột, độ cao hàng, gộp ô, sheet, ghi chú, công thức mảng, mật khẩu, tệp bị người khác sửa...) đều về đường cũ.

Giới hạn đã biết: sheet đang đứng lúc lưu không được ghi lại khi đi đường engine; sổ trên 1,5 triệu ô không chụp nên đi đường cũ.

## Hai lỗi có sẵn tìm thấy khi kiểm (đã sửa, không phụ thuộc cờ)

- Mở XLSX có biểu đồ neo vào ô: các hàng của bảng dữ liệu trong biểu đồ bị đọc thành hàng của sheet, các hàng thật phía dưới
  bị thay hoặc mất; lưu lại thì mất luôn trong tệp. Sửa ở các bộ tách hàng/ô/bảng của `ooxml_zip_patch.py`.
- Mở sổ thứ hai trong cùng phiên: sửa ô đầu tiên không tính lại công thức vì còn đồ thị phụ thuộc của sổ trước.

## Kiểm đầu-cuối (giao diện thật trong Chromium, `main.py` thật, engine release Linux)

    python3 scripts/ooxml-e2e/make_fixtures.py /tmp/e2e
    OOXML_ENGINE_PATH=<engine> node scripts/ooxml-e2e/sheet-save.mjs /tmp/e2e

22/22 tình huống đạt (cả khi mở bằng engine); lượt đi engine mất khoảng 35-130 ms, lượt LibreOffice khoảng 310-440 ms trên cùng tệp nhỏ.
Windows, macOS và Excel thật: NOT RUN.

## Bổ sung 31/12: đổi định dạng ô và độ rộng cột cũng đi engine

- **Định dạng ô** (`adapters/libreoffice/sheet/sheet-engine-style.js`, `platform/ooxml/engine_styles.py`): so dấu vân tay
  định dạng lúc mở với hiện tại, chỉ gửi thuộc tính đã đổi. Phía Python chép định dạng gốc trong `xl/styles.xml`, sửa
  đúng các thuộc tính đó rồi nối vào cuối danh sách. Màu theme, họ phông và chỉ số định dạng có sẵn không đổi (đường
  LibreOffice đổi màu theme thành mã màu cố định ở ô đã sửa). Gồm: đậm, nghiêng, gạch chân, gạch ngang, phông, cỡ, màu
  chữ, nền đơn sắc, bốn viền, căn lề, xuống dòng, thụt, xoay, co chữ, khóa, mã định dạng số.
- **Độ rộng cột**: chỉ ghi lại phần tử `<cols>` cho đúng cột đã đổi, kiểu, ẩn và nhóm của cột giữ nguyên.
- **Engine**: ô trong `delta.cells` nhận `styleOnly: true` cùng `styleIndex`; engine so lại nội dung ô trước và sau khi ghi.
- **Vẫn đi LibreOffice**: nền chuyển màu hoặc hoa văn, viền chéo, chỉ số trên/dưới, hướng chữ, chữ nhiều kiểu trong một
  ô, và mọi thứ ở mục 4 phía trên.
- **Lỗi có sẵn đã sửa** (cả đường LibreOffice): bấm tăng/giảm số thập phân trên ô có định dạng mang từ tệp Excel thì màn
  hình đổi nhưng lưu xong mất thay đổi, vì mã định dạng gốc không được sửa theo.
