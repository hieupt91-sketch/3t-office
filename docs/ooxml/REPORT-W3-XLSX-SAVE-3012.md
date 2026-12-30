# W3: lưu XLSX qua ooxml-engine (30/12/2026)

Cờ `VNO_OOXML_ENGINE=1`, **mặc định tắt**. Tắt cờ thì đường lưu LibreOffice không đổi.

## Cách chạy

1. Lúc mở và sau mỗi lần lưu, `sheet-engine-save.js` chụp nội dung từng ô cùng "phần khung" (FODS của sổ khi mọi ô trống).
2. Lúc lưu, nếu khung còn nguyên và chỉ nội dung ô đổi thì gửi danh sách ô cho `main.py: save_sheet_cells_in_place`.
3. `engine_save.py` gọi `xlsx.save`, kiểm CRC, kiểm không mất phần nào, chỉ những phần được phép mới đổi, rồi `main.py`
   kiểm tệp trên đĩa, giữ bản sao lưu và thay nguyên tử.
4. Bất kỳ điều gì khác (chèn/xóa hàng cột, sheet, ghi chú, công thức mảng, mật khẩu, tệp bị người khác sửa...) đều về đường cũ.

Giới hạn đã biết: sheet đang đứng lúc lưu không được ghi lại khi đi đường engine; sổ trên 1,5 triệu ô không chụp nên đi đường cũ.

## Hai lỗi có sẵn tìm thấy khi kiểm (đã sửa, không phụ thuộc cờ)

- Mở XLSX có biểu đồ neo vào ô: các hàng của bảng dữ liệu trong biểu đồ bị đọc thành hàng của sheet, các hàng thật phía dưới
  bị thay hoặc mất; lưu lại thì mất luôn trong tệp. Sửa ở các bộ tách hàng/ô/bảng của `ooxml_zip_patch.py`.
- Mở sổ thứ hai trong cùng phiên: sửa ô đầu tiên không tính lại công thức vì còn đồ thị phụ thuộc của sổ trước.

## Kiểm đầu-cuối (giao diện thật trong Chromium, `main.py` thật, engine release Linux)

    python3 scripts/ooxml-e2e/make_fixtures.py /tmp/e2e
    OOXML_ENGINE_PATH=<engine> node scripts/ooxml-e2e/sheet-save.mjs /tmp/e2e

24/24 tình huống đạt (cả khi mở bằng engine); lượt đi engine mất khoảng 35-130 ms, lượt LibreOffice khoảng 310-440 ms trên cùng tệp nhỏ.
Windows, macOS và Excel thật: NOT RUN.

## Bổ sung 31/12: đổi định dạng ô và bố cục cũng đi engine

- **Định dạng ô** (`adapters/libreoffice/sheet/sheet-engine-style.js`, `platform/ooxml/engine_styles.py`): so dấu vân tay
  định dạng lúc mở với hiện tại, chỉ gửi thuộc tính đã đổi. Phía Python chép định dạng gốc trong `xl/styles.xml`, sửa
  đúng các thuộc tính đó rồi nối vào cuối danh sách. Màu theme, họ phông và chỉ số định dạng có sẵn không đổi (đường
  LibreOffice đổi màu theme thành mã màu cố định ở ô đã sửa). Gồm: đậm, nghiêng, gạch chân, gạch ngang, phông, cỡ, màu
  chữ, nền đơn sắc, bốn viền, căn lề, xuống dòng, thụt, xoay, co chữ, khóa, mã định dạng số.
- **Độ rộng cột**: chỉ ghi lại phần tử `<cols>` cho đúng cột đã đổi, kiểu, ẩn và nhóm của cột giữ nguyên.
- **Chiều cao hàng, gộp và bỏ gộp ô**: chỉ sửa thẻ `<row>` của hàng đã đổi và khối `<mergeCells>`. Vùng gộp có viền thì ô bị
  che nhận định dạng của ô góc, vì Excel vẽ viền vùng gộp theo từng ô. Ô bị cắt đi hoặc bị vùng gộp che thì định dạng cũ
  trong tệp về mặc định, đúng như màn hình.
- **Engine**: ô trong `delta.cells` nhận `styleOnly: true` cùng `styleIndex`; engine so lại nội dung ô trước và sau khi ghi.
- **Vẫn đi LibreOffice**: nền chuyển màu hoặc hoa văn, viền chéo, chỉ số trên/dưới, hướng chữ, chữ nhiều kiểu trong một
  ô, và mọi thứ ở mục 4 phía trên.
- **Lỗi có sẵn đã sửa** (cả đường LibreOffice): bấm tăng/giảm số thập phân trên ô có định dạng mang từ tệp Excel thì màn
  hình đổi nhưng lưu xong mất thay đổi, vì mã định dạng gốc không được sửa theo.
- **Lỗi có sẵn đã sửa, ảnh hưởng người dùng hiện tại**: LibreOffice đánh số lại định dạng mỗi lần lưu, nhưng giao diện vẫn
  gửi số của tệp lúc mở. Định dạng một ô, lưu, sửa tiếp rồi lưu lại thì ô khác nhận nhầm định dạng (ví dụ ô `0.00` thành
  chữ 18 điểm, căn giữa). Nay mỗi lần lưu trả bảng đổi số (`sourceXf`), giao diện dùng bảng đó cho lần sau.

### Kiểm bằng sửa ngẫu nhiên (`scripts/ooxml-e2e/sheet-fuzz.mjs`)

Mỗi lượt làm 2 đến 10 thao tác ngẫu nhiên, lưu hai lần bằng từng đường, mở lại rồi so. Chỗ hai tệp khác nhau thì tệp của
engine phải khớp màn hình trước khi lưu. Phép kiểm này tìm ra lỗi đánh số định dạng ở trên. `LOSS=1` in cả những chỗ đường
LibreOffice lệch màn hình.

### Đường LibreOffice (đang dùng mặc định): ba lỗi có sẵn tìm được nhờ phép kiểm trên, đã sửa

- **Kết quả công thức cũ**: sửa một ô rồi lưu thì ô công thức phụ thuộc vẫn được ghi kết quả của tệp lúc mở, vì bước hậu
  kỳ trả lại kết quả gốc cho mọi công thức không đổi chữ. Mở lại trong 3T hoặc trình xem không tự tính sẽ thấy tổng sai.
  Nay chỉ trả lại khi lưới vẫn đang hiện đúng kết quả đó, hoặc khi hàm không tính được (`#NAME?`). Kiểu của ô đi theo giá
  trị, nên số 28 không còn thành chữ "28". Chi phí: 1,4 giây cho 50.000 ô công thức, chỉ khi có kết quả khác tệp gốc.
- **Viền vừa thành viền mảnh**: LibreOffice chỉ ghi viền vừa từ 1,75pt, viền dày từ 2,49pt.
- **Ô chưa có phông riêng bị ghi Arial 10**: nay dùng phông Normal của tệp gốc.

Còn lệch, ảnh hưởng nhỏ: mất trạng thái thu gọn của nhóm, mất mã số của ô trống có định dạng.

### Mở tệp và chèn, xóa hàng cột (đường mặc định): lỗi có sẵn đã sửa

- **Mở XLSX có biểu đồ neo vào ô có dữ liệu**: ô đó bị nhân lên và phần còn lại của hàng bị đẩy sang phải, lưu lại là
  hỏng dữ liệu. Bước tối ưu lấy nhầm số cột lặp của bảng nằm trong biểu đồ làm số lặp của ô chủ.
- **Tiêu đề in ghi nhầm trang** khi có biểu đồ ở trang đứng trước: bảng trong biểu đồ bị đếm thành một trang tính.
- **Chèn, xóa hàng cột**: vùng của bảng, bộ lọc, tên vùng, nhóm hàng cột, tiêu đề in, vùng nguồn biểu đồ và công thức trong
  định dạng có điều kiện không dời theo ô. Riêng bảng còn làm tệp có thể bị Excel báo hỏng. Nay dời theo cùng quy tắc với
  công thức trong ô (`apps/sheet/structure-shift.js`), hoàn tác và làm lại khớp.
- **Lưu sau khi chèn, xóa**: phép sửa theo tệp gốc dùng toạ độ cũ nên ô lỗi và siêu liên kết hiện lại ở chỗ cũ. Giao diện
  nay gửi danh sách lần dời (`vno:moved`).
- **Hàng đã bỏ ẩn bị ẩn lại** sau khi lưu.
- **Chép trang có bảng**: bản chép mất bảng. Nay có bảng với tên riêng, công thức trong bản chép trỏ sang bảng đó.
- **Tên trang có dấu nháy kép** làm công thức trỏ tới trang đó thành lỗi.

`scripts/ooxml-e2e/sheet-structure-fuzz.mjs` làm ngẫu nhiên chèn, xóa, đổi tên, chép, dời trang, ẩn hàng, nhóm, tên vùng, biểu
đồ rồi so màn hình với tệp mở lại. Hai lượt cuối, mỗi lượt 24: 20/24 và 20/24 khớp hẳn. Các chỗ lệch còn lại không phải dữ
liệu: độ rộng cột trống ngoài vùng dữ liệu, biểu đồ và nhóm đặt trên hàng trống.
