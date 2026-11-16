# Báo cáo: đệ quy lambda làm sập tiến trình trên Windows và cách sửa (16/11)

## Nguồn
Windows chạy `swift test` (debug, Swift 6.4.1, Windows 10 x64): `FormulaDynamicArrayTests.testLambdaRecursiveDefinedName` (`=LOOP(1)` với `LOOP = LAMBDA(x, LOOP(x+1))`) tràn ngăn xếp (`c00000fd`), giết cả target `OOXMLSpreadsheetTests`. Test khẳng định "dừng ở giới hạn 512, không tràn ngăn xếp" nhưng giới hạn độ sâu một mình không bảo đảm điều đó.

## Số đo (Linux x86, `ooxml-bench stack-probe <KB>` — tính `=LOOP(1)` trên luồng có ngăn xếp N KB)
| Bản dựng | Ngăn xếp tối thiểu cho độ sâu 512 |
|---|---|
| release | giữa 256 và 384 KB (qua ở 384 KB, sập ở 256 KB) |
| debug | giữa 2 và 4 MB (qua ở 4 MB, sập ở 2 MB) |
Nền tảng: luồng chính Windows 1 MB, Linux 8 MB, luồng phụ iOS 512 KB. Vậy debug trên Windows sập (khớp báo cáo) và release trên luồng phụ iOS sát giới hạn.

Tái hiện trên Linux bằng `ulimit -s 1024` (ngăn xếp luồng chính 1 MB): bản debug **sập** (signal 11) ở đúng test này khi chưa sửa, đạt sau khi sửa.

## Sửa (hai lớp)
1. `FormulaEngine.recalculate()` chạy trên một `Thread` riêng, ngăn xếp 32 MB, ngân sách đệ quy lambda 24 MB: độc lập với luồng gọi và với bản dựng (debug ~4 MB cho độ sâu 512). Chi phí tạo luồng không đáng kể (tính lại 100.000 dòng vẫn 3,1 s).
2. `FormulaEvaluator` có **ngân sách ngăn xếp** cho đệ quy lambda (mặc định 192 KB, đo từ lần gọi lambda ngoài cùng bằng địa chỉ ngăn xếp): dùng hết thì trả `#VALUE!` (như khi quá độ sâu 512) thay vì tràn. Bảo vệ người gọi dùng thẳng evaluator trên luồng nhỏ.

## Kiểm chứng
- `FormulaStackSafetyTests` (3 test): `recalculate()` chạy đúng (`LOOP` → `#VALUE!`, `DOWN(100)` = 5050) khi luồng GỌI chỉ có 256 KB; evaluator dùng thẳng trên luồng 512 KB dừng ở ngân sách (`#VALUE!`); ngân sách lớn + ngăn xếp đủ thì đệ quy hữu hạn không bị cắt.
- `swift test -c release` từ build sạch: 679/679; oracle công thức 510/510 khớp, 0 lệch; test debug chạy được cả với `ulimit -s 1024`.

## Giới hạn / chưa làm
- Chưa chạy trên Windows thật: cần Windows chạy lại `swift test` (tiêu chí: mọi target PASS, 0 crash).
- Chỉ đệ quy lambda có ngân sách; các đệ quy sâu khác (parser lồng ngoặc sâu, sao chép cây XML) chưa có ngân sách riêng — vẫn được luồng 32 MB che trong `recalculate()`, nhưng không được che nếu gọi ngoài đó.
- Job CI Windows chưa thêm (xem báo cáo riêng khi làm).
