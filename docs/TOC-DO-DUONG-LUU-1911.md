# Đường lưu bảng tính tiêu thời gian vào đâu — đo bằng cProfile trên tệp khách thật (19/11/2026)

## Cách đo (để người sau lặp lại được)

```
# 1. Dựng FODS nguồn từ tệp khách bằng chính LibreOffice đóng gói
& "$env:USERPROFILE\tools\libreoffice\program\soffice.exe" --headless --norestore `
  "-env:UserInstallation=file:///<thư mục profile RIÊNG>" --convert-to fods --outdir <ra> lan14.xlsx

# 2. Chạy postprocess_sheet_xlsx dưới cProfile, mỗi bản module một tiến trình riêng
python do_tung_buoc.py <ooxml_zip_patch.py> <lan14.fods> <lan14.xlsx>
```

`do_tung_buoc.py` nằm trong thư mục tạm của phiên làm việc; nó gọi
`postprocess_sheet_xlsx(xlsx_bytes, source_fods=…, enabled=True, source_xlsx_bytes=…)` —
**có** truyền `source_xlsx_bytes`, tức đi đúng đường "sửa theo tệp gốc" mà bản lưu thật đi.

**Lưu ý khi đọc số:** cProfile tính thêm phí đo cho mỗi lần gọi hàm, nên đoạn mã gọi hàm
nhiều lần bị phóng đại. Dùng số này để XẾP HẠNG chỗ đắt, không phải để tuyên bố thời gian
thật. Thời gian thật được đo riêng bằng `time.perf_counter()` ở mục sau.

## Kết quả: lan14 (33.642 hàng × 49 cột, 1,65 triệu ô)

Tổng dưới cProfile: **180,57 s**.

| Bước | Cộng dồn | Của chính nó | Số lần gọi |
|---|---|---|---|
| `_restore_formula_results_and_missing_errors_step` | **69,23 s** | 11,12 s | 1 |
| `_restore_empty_string_cells_step` | **36,46 s** | 10,08 s | 1 |
| `_preserve_external_links` → `_preserve_external_formulas` | 16,98 s | 2,93 s | 1 |
| `_restore_literal_error_cells_step` | 13,98 s | 0,02 s | 1 |
| `_restore_lost_leading_newlines_step` | 8,16 s | 0,00 s | 1 |
| `_prefix_excel_2016_unsupported_functions` | 6,93 s | 0,02 s | 1 |
| `_apply_sheet_theme_to_xlsx` | 5,78 s | 0,00 s | 1 |
| `_restore_hidden_columns_and_rows_step` | 4,00 s | 0,08 s | 1 |

Nhưng điều đáng giá hơn là **những chỗ cắt ngang mọi bước**:

| Thủ phạm dùng chung | Cộng dồn | Số lần gọi |
|---|---|---|
| `_xml_attrs` | 40,35 s | **4.342.585** |
| `_is_xml_name_char` (do `_xml_attrs` gọi) | 17,79 s | **33.503.560** |
| `re._compile` (tra bảng nhớ đệm mẫu regex) | 19,41 s | **15.654.865** |
| `enum.__get__` + `enum.value` (do `re._compile` đọc cờ `re.IGNORECASE`) | 5,92 s | **11.799.194** |
| `re.Pattern.search` | 17,94 s | 15.381.041 |
| `re.Pattern.sub` | 62,30 s | 2.116.876 |

Nói cách khác: phần lớn thời gian **không** nằm trong logic của bước nào cả, mà nằm ở hai
thói quen lặp lại khắp nơi:

1. `_xml_attrs()` quét từng ký tự bằng Python (có chú thích cũ nói làm thế để "khỏi biên
   dịch regex mỗi ô") — thực tế chậm hơn nhiều một regex biên dịch sẵn chạy trong C.
2. Các vòng lặp **từng ô** gọi `re.search(chuỗi_mẫu, …, re.IGNORECASE)` thay vì mẫu đã
   biên dịch. Mỗi lần gọi vẫn phải vào `re._compile` tra bảng nhớ đệm và đọc `.value` của
   cờ enum — 15,6 triệu lần tra bảng chỉ để lấy lại đúng một đối tượng đã có.

## Đã sửa (19/11/2026)

- `_xml_attrs()`: viết lại bằng **một** regex biên dịch sẵn ở mức module, tương đương từng
  bước với vòng lặp cũ (chi tiết từng ca biên ghi trong chính docstring của hàm).
- Biên dịch sẵn 18 mẫu dùng trong các vòng lặp từng ô, và thay vào:
  `_restore_formula_results_and_missing_errors_step` (vòng quét ô gốc + hàm `fix`),
  `_restore_literal_error_cells_step` (`_fix_cell`, `_same_formula`),
  `_restore_empty_string_cells_step`, `_preserve_external_formulas` (`rebuild`).
- **Không đổi một ký tự nào trong nội dung các mẫu** — chỉ đổi chỗ biên dịch.

### Nghiệm thu

1. **So `_xml_attrs` cũ ↔ mới trên dữ liệu thật**: lấy MỌI chuỗi thuộc tính của MỌI thẻ
   trong MỌI phần XML của `lan01`, `lan06`, `lan14`, `lan23` — **8.142.174 chuỗi, 0 lệch**;
   cộng 30 chuỗi biên dựng tay (nháy lệch, nháy không đóng, `a=b="1"`, `abc def="1"`,
   thực thể XML, tên có dấu, trùng tên, giá trị nhiều dòng) — 0 lệch.
2. **So byte đầu ra**: `postprocess_sheet_xlsx` qua hai bản module, mỗi bản một tiến trình
   riêng (module có nhớ đệm trong tiến trình), so **SHA-256 từng thành viên ZIP**:

   | Tệp khách | Trước | Sau | Nhanh | Thành viên ZIP | Lệch |
   |---|---|---|---|---|---|
   | `lan01.xlsx` | 42,64 s | 35,45 s | 1,20× | 13 | **0** |
   | `lan06.xlsx` | 73,89 s | 63,60 s | 1,16× | 23 | **0** |
   | `lan23.xlsx` | 0,10 s | 0,08 s | 1,25× | 17 | **0** |
   | `lan14.xlsx` | 65,90 s | 56,95 s | 1,16× | 23 | **0** |
   | `lan14.xlsx` + FODS 243 MB | 83,69 s | 72,56 s | 1,15× | 24 | **0** |

   Mức lợi thật ổn định quanh **15–20%** cho cả đường lưu, thấp hơn tỉ lệ cProfile gợi ý
   (đúng như cảnh báo ở đầu tài liệu: cProfile phóng đại đoạn gọi hàm nhiều).
3. Bài kiểm hồi quy mới `tests/test_xml_attrs.py` khóa 9 nhóm hành vi của `_xml_attrs`.

## Một cú đơ KHÁC, cùng gốc, tìm được khi đọc mã (đã sửa cùng đợt)

`SheetAdapter._applyOpenedWorkbookResult()` mở đầu bằng:

```js
previous = { content: this.serializeToFods(), … };   // bản lùi nếu mở thất bại
```

Tức **mỗi lần mở tệp**, app tuần tự hóa CẢ sổ ĐANG MỞ ra chuỗi FODS, ngay trên luồng giao
diện. Đang mở một sổ lớn rồi mở tệp khác thì app đứng im đúng bằng thời gian tuần tự hóa
(với `lan14` là chuỗi 321 MB) — cùng loại lỗi "chỉnh một ô là đơ" đã sửa ở bộ tự động phục
hồi, chỉ khác lối vào. Và **đường thành công không bao giờ đọc tới bản lùi đó**.

Đã có sẵn trong cùng tệp một cơ chế lùi lại RẺ mà `_commitWorkbook()` vốn đã tin:
`_snapshotGridForOpen()` chụp **theo tham chiếu** mọi khóa của `grid` (vài chục khóa), và
`_restoreGridAfterFailedOpen()` đặt lại — kể cả xóa những khóa mới phát sinh. Nó đủ vì giai
đoạn dựng mô hình luôn GÁN đối tượng mới cho `grid.sheets`/`grid.sheetsData`/… chứ không sửa
tại chỗ. Nay `_applyOpenedWorkbookResult()` dùng đúng cơ chế đó.

Bài kiểm mới `tests/unit/sheet-open-rollback.test.js` khóa hai điều: mở tệp thành công
**không gọi `serializeToFods()` lần nào**, và cặp chụp/khôi phục lùi lại đầy đủ cả ba kiểu
thay đổi (đổi giá trị khóa, thêm khóa mới, xóa khóa cũ).

## Miếng lớn còn lại (chưa làm, cố ý)

1. **`_restore_formula_results_and_missing_errors_step` (69 s) quét toàn bộ ô hai lần**:
   một lượt dựng chỉ mục từ sheet GỐC, rồi một lượt `cell_re.sub(fix, out_xml)` gọi lại
   hàm `fix` cho **từng ô** của sheet ĐẦU RA — kể cả khi `source` chỉ chứa vài trăm toạ độ
   đáng quan tâm. Đã có sẵn `_insert_or_replace_cells()` làm đúng việc "sửa một tập ô nhỏ
   bằng một lượt quét"; chuyển bước này sang cách đó là miếng lớn nhất còn lại. Cần một đợt
   so byte riêng vì nó đổi cách sinh chuỗi.
2. **`_restore_empty_string_cells_step` (36 s)** cùng dạng.
3. **`_apply_accounting_number_formats_from_fods`** vẫn `ET.fromstring` cả chuỗi FODS
   (~11 s + vài GB RAM với lan14) — đang có vé riêng.
4. Lưu ý: FODS do `soffice --convert-to fods` sinh **không có** thuộc tính `vno:*`, nên các
   bước đọc `vno:` (định dạng số kế toán, freeze, ghi chú…) KHÔNG chạy trong lần đo này.
   Muốn đo đúng phần đó phải lấy chuỗi FODS từ chính app (`serializeToFods()`).
