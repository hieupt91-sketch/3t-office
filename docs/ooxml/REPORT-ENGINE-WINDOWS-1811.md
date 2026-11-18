# ooxml-engine trên Windows thật — số đo 18/11/2026

Máy đo: Windows 10 Pro 19045, Python 3.12.10, ổ E (SSD). Engine **không tự dựng**: lấy
artifact `ooxml-engine-windows-x64` của CI run `44085550993` (`vn-main` `e0e60088`), thư mục
`ooxml-engine.exe` + 16 DLL, 63,7 MB. `SHA256SUMS.txt` **17/17 khớp** trước khi đo.

Tệp nguồn là 28 tệp khách thật trong `file test\lan` (`lan01`–`lan28`). Chúng **chỉ được đọc**;
mọi bản lưu đi vào thư mục tạm rồi bị xóa. Không tệp nào được commit hay gửi ra ngoài.

Script đã dùng (đều của kho, không sửa): `scripts/ooxml_engine_smoke.py`,
`scripts/ooxml_perf_check.py`. Hai bộ kiểm độc lập (`contentBounds`, tên mục ZIP) do tôi viết
trong thư mục tạm của phiên, không thuộc kho.

## 1. Smoke trên máy thật — 6/6 PASS

| Kịch bản | ms | Ghi chú |
|---|---|---|
| xlsx `lazy-empty-sst.xlsx` | 89 | path=patch, 40 ô |
| xlsx `lazy-prefixed-bom.xlsx` | 187 | path=patch, 40 ô |
| xlsx `rich-excel.xlsx` | 56 | path=patch, 41 ô, 5 định dạng |
| xlsx `real/sample-sheet.xlsx` | 28 | 10 ô |
| docx `rich-word.docx` | 65 | 21 đoạn |
| pptx `rich-deck.pptx` | 39 | slide 0: 2 shape |

Đây là lần đầu bộ smoke chạy trên Windows của người dùng cuối (trước đó chỉ có runner CI).
Gói tự chứa: chạy được mà không cài Swift trên máy.

## 2. `ooxml_perf_check.py` — 28 tệp LAN

Mỗi kịch bản một tiến trình engine MỚI, 3 lần, bảng ghi **trung vị (min–max)** ms.
`open` = mở lười; `màn đầu` = open + `readRows` 60 hàng đầu; `cuộn` = thêm 60 hàng giữa tệp;
`lưu 1 ô` = `xlsx.save` ghi 1 ô; `lưu ghi+xóa` = thêm một ô bị xóa.

| Tệp | MB | open | màn đầu | cuộn | lưu 1 ô | lưu ghi+xóa | RAM đỉnh lưu MB | đường lưu | testzip |
|---|---|---|---|---|---|---|---|---|---|
| lan01 | 6.87 | 20 (20–28) | 59 (58–59) | 98 (93–207) | 423 (412–438) | 416 (411–416) | 92 (91–92) | patch | sạch |
| lan02 | 0.06 | 22 (22–29) | 44 (44–45) | 51 (50–154) | 69 (68–70) | 69 (67–71) | 21 (20–21) | patch | sạch |
| lan03 | 10.03 | 27 (27–35) | 35 (35–36) | 41 (40–42) | 254 (251–257) | 254 (249–268) | 59 (59–59) | patch | sạch |
| lan04 | 4.45 | 19 (18–25) | 44 (43–174) | 58 (57–58) | 106 (100–147) | 104 (104–108) | 33 (33–33) | patch | sạch |
| lan05 | 0.05 | 15 (15–22) | 50 (50–50) | 65 (63–66) | 53 (52–54) | 54 (54–55) | 17 (17–17) | patch | sạch |
| lan06 | 10.73 | 22 (22–29) | 25 (25–26) | 27 (27–27) | 523 (516–536) | 518 (515–542) | 119 (119–119) | patch | sạch |
| lan07 | 0.04 | 15 (15–23) | 23 (23–23) | 28 (28–28) | 41 (39–42) | 40 (40–40) | 15 (15–15) | patch | sạch |
| lan08 | 0.18 | 17 (17–24) | 37 (37–38) | 50 (50–51) | 57 (56–58) | 57 (57–58) | 17 (17–17) | patch | sạch |
| lan09 | 12.68 | 31 (31–150) | 68 (67–68) | 74 (73–74) | 683 (677–801) | 675 (674–682) | 72 (72–73) | patch | sạch |
| lan10 | 9.8 | 27 (24–592) | 31 (31–31) | 33 (33–33) | 1470 (1463–1481) | 1523 (1479–1575) | 56 (56–56) | patch | sạch |
| lan11 | 7.99 | 24 (23–32) | 31 (30–32) | 35 (35–35) | 228 (226–239) | 234 (228–363) | 49 (49–49) | patch | sạch |
| lan12 | 8.06 | 25 (25–35) | 38 (38–39) | 40 (40–41) | 231 (227–235) | 230 (230–231) | 51 (51–51) | patch | sạch |
| lan13 | 0.04 | 17 (15–23) | 23 (23–24) | 28 (27–28) | 41 (41–42) | 42 (41–42) | 15 (15–15) | patch | sạch |
| lan14 | 9.29 | 27 (27–37) | 590 (589–617) | 751 (741–767) | 1661 (1651–1665) | 1946 (1937–2055) | 211 (211–211) | patch | sạch |
| lan15 | 0.29 | 16 (15–136) | 31 (31–32) | 38 (38–39) | 66 (66–68) | 68 (67–70) | 20 (20–20) | patch | sạch |
| lan16 | 16.16 | 33 (32–40) | 42 (41–177) | 47 (47–47) | 358 (355–454) | 348 (345–356) | 86 (86–86) | patch | sạch |
| lan17 | 0.09 | 18 (18–24) | 26 (25–26) | 31 (31–31) | 59 (58–60) | 60 (58–60) | 15 (15–15) | patch | sạch |
| lan18 | 0.26 | 15 (14–21) | 26 (26–147) | 160 (29–165) | 41 (40–43) | 41 (41–153) | 16 (16–16) | patch | sạch |
| lan19 | 0.15 | 14 (14–21) | 28 (28–30) | 32 (32–32) | 39 (38–167) | 41 (40–42) | 15 (15–15) | patch | sạch |
| lan20 | 0.03 | 15 (15–22) | 37 (35–38) | 55 (54–56) | 48 (44–186) | 46 (45–46) | 16 (16–16) | patch | sạch |
| lan21 | 0.07 | 15 (15–23) | 74 (16–158) | 19 (18–19) | 42 (38–171) | 41 (39–42) | 15 (15–15) | patch | sạch |
| lan22 | 0.21 | 15 (15–23) | 25 (25–25) | 29 (29–30) | 94 (94–96) | 99 (98–101) | 26 (26–26) | patch | sạch |
| lan23 | 0.04 | 16 (15–22) | 37 (36–38) | 56 (55–56) | 56 (54–56) | 55 (54–55) | 17 (17–17) | patch | sạch |
| lan24 | 0.04 | 15 (15–22) | 28 (28–29) | 37 (35–37) | 38 (36–38) | 38 (38–179) | 15 (15–15) | patch | sạch |
| lan25 | 0.03 | 16 (15–23) | 66 (65–66) | 115 (111–117) | 45 (42–46) | 44 (44–44) | 16 (16–16) | patch | sạch |
| lan26 | 14.85 | 26 (26–33) | 61 (61–61) | 68 (68–69) | 355 (348–359) | 361 (358–371) | 78 (78–78) | patch | sạch |
| lan27 | 0.05 | 16 (16–22) | 50 (49–51) | 82 (81–82) | 56 (54–56) | 56 (55–57) | 18 (18–18) | patch | sạch |
| lan28 | 0.06 | 16 (15–23) | 53 (53–54) | 87 (86–88) | 55 (54–56) | 55 (54–57) | 16 (16–16) | patch | sạch |

**Tổng 28 tệp** (cộng trung vị từng tệp): open **0,55 s**, màn đầu **1,68 s**, cuộn **2,23 s**,
lưu 1 ô **7,19 s**, lưu ghi+xóa **7,52 s**. **0 lỗi** trên 28 × 5 × 3 lần chạy.

- **56/56 lần lưu đi đường `patch`** — không lần nào phải dựng DOM.
- **`zipfile.testzip()` = sạch cả 56 lần.**
- **`lan22`/`lan23` xác nhận trên tệp thật:** bản sửa #54 (`<sst/>` tự đóng, tiền tố namespace +
  BOM) đúng. Trước #54 engine không mở được hai tệp này.
- Mốc tham chiếu trên cùng máy: đường LibreOffice/FODS mất **~31 s** để có màn hình đầu của
  `lan01`; engine **59 ms**. Hai đường KHÔNG làm cùng một việc (engine chưa vẽ
  `conditionalFormatting`, `drawing`), nên đây là mốc tham chiếu, không phải tuyên bố ngang
  chức năng.
- Chỗ còn chậm, theo thứ tự đáng làm: `lan14` (33 642 hàng × 49 cột) màn đầu 590 ms, lưu
  1,7–1,9 s, RAM đỉnh 211 MB; `lan10` lưu 1,5 s dù chỉ 12 hàng có nội dung.

## 3. `contentBounds` — giá gần bằng 0, giá trị rất lớn

`sheet.layout` với `from:1, count:60`, so giữa có và không `contentBounds: true`; mỗi cấu hình
một tiến trình riêng, 3 lần, lấy MIN.

| Tệp | layout không bounds | có bounds | gia tăng | `dimension` | `contentBounds` | unsupportedViewFeatures (sheet đầu) |
|---|---|---|---|---|---|---|
| lan01 | 5 | 5 | +0 | A1:L431 | 431×12 | — |
| lan02 | 2 | 2 | +0 | A1:L29 | 25×10 | drawing |
| lan03 | 2 | 2 | +0 | A1:F5 | 5×6 | conditionalFormatting, drawing |
| lan04 | 4 | 4 | −0 | A1:H215 | 141×8 | drawing |
| lan05 | 5 | 5 | +0 | A1:J1072 | **84**×10 | — |
| lan06 | 1 | 1 | +0 | A1:C9 | 9×2 | — |
| lan07 | 2 | 2 | +0 | A1:G19 | 19×7 | — |
| lan08 | 2 | 2 | +0 | A2:G16 | 15×7 | drawing |
| lan09 | 7 | 7 | +1 | A1:AA1007 | **22×3** | drawing |
| lan10 | 2 | 2 | +0 | A2:Q29 | **12×4** | drawing |
| lan11 | 4 | 5 | +0 | A1:Z999 | **21×1** | — |
| lan12 | 2 | 2 | +0 | A1:F33 | 22×6 | drawing |
| lan13 | 2 | 2 | +0 | A1:G19 | 19×7 | — |
| lan14 | 300 | 364 | **+64** | A1:AW33643 | 33642×49 | conditionalFormatting, drawing |
| lan15 | 5 | 5 | +0 | A1:FN46 | 46×**5** | — |
| lan16 | 2 | 2 | +0 | A1:H15 | 15×5 | conditionalFormatting, drawing |
| lan17 | 3 | 3 | +0 | A1:G19 | 19×7 | — |
| lan18 | 1 | 2 | +0 | A1:I20 | 20×9 | drawing |
| lan19 | 23 | 22 | −1 | A1:T26 | 26×16 | drawing |
| lan20 | 4 | 4 | +0 | A1:F348 | 348×6 | — |
| lan21 | 2 | 2 | +0 | A1:C1 | 1×3 | — |
| lan22 | 31 | 31 | +0 | A1:IP32 | 32×**4** | — |
| lan23 | 4 | 4 | +0 | A1:J450 | 450×10 | — |
| lan24 | 2 | 2 | +0 | A2:L35 | 33×8 | drawing |
| lan25 | 4 | 4 | +0 | A1:AB183 | 183×28 | tableParts |
| lan26 | 6 | 7 | +1 | A1:Z998 | **13**×12 | drawing |
| lan27 | 6 | 7 | +0 | A1:L434 | 434×12 | — |
| lan28 | 5 | 5 | +0 | A1:M148 | 148×13 | — |

- **Giá: 0 ms trên 27/28 tệp.** Chỉ `lan14` tốn +64 ms (300 → 364 ms).
- **`dimension` nói dối rất nhiều trên tệp khách thật:** `lan09` khai 1007 hàng × 27 cột, thật
  22×3; `lan11` 999×26 → 21×1; `lan26` 998×26 → 13×12; `lan05` 1072 hàng → 84; `lan22` tới cột
  IP (250) → 4 cột; `lan15` tới FN (170) → 5 cột. Giao diện nên lấy `contentBounds` làm biên
  thanh cuộn và biên vùng vẽ thay cho `dimension`.
- `unsupportedViewFeatures` (sheet đầu): `drawing` 13 tệp, `conditionalFormatting` 3,
  `tableParts` 1, **14 tệp rỗng** — 14/28 tệp vẽ được màn hình đầu chỉ bằng engine. Số này chỉ
  tính sheet ĐẦU; bản đếm theo mọi sheet (26 sheet có `conditionalFormatting`) vẫn như cũ.

### 3b. Kiểm độc lập `contentBounds`: 28/28 khớp chính xác

Không tin số của chính engine: quét trực tiếp `sheet1.xml` bằng `zipfile` + bộ quét tay (ô có
nội dung = `<c>` KHÔNG tự đóng và thân chứa `<v>`/`<f>`/`<is>`), so hàng cuối và cột cuối với
`contentBounds`. **28/28 khớp đúng từng số.** Bảng cũng in hàng/cột lớn nhất của ô
*chỉ-có-định-dạng* để thấy khoảng cách: `lan11` 999×26 ô chỉ-có-định-dạng so với 21×1 ô có nội
dung; `lan22` 32×250 so với 32×4; `lan15` 44×170 so với 46×5.

**Một lần tôi tự sai ở mục này, ghi lại để không lặp:** bản quét đầu dùng regex
`<c\s+[^>]*?r="..."([^>]*)>(.*?)</c>`. `[^>]*` ăn luôn dấu `/` của ô tự đóng, nên `(.*?)</c>`
ngoạm nội dung của ô SAU nó và ô chỉ-có-định-dạng bị đếm thành ô có nội dung. Kết quả: 10/28 tệp
hiện ra như "engine cắt thiếu 1 cột". Dấu hiệu *cùng một kiểu lệch ở nhiều tệp* là mùi của lỗi
trong bộ dò, không phải trong vật bị đo — nghi bộ dò trước, và quét tay lại thì 28/28 khớp.
Nếu báo sớm hơn một bước thì đã báo sai cho iOS-coord.

`lan23` phải quét riêng vì cả ô cũng có tiền tố (`<x:c>`, `<x:v>`): sau khi bỏ tiền tố được
450×10, khớp engine.

## 4. Tên mục ZIP trên tệp thật — trả lời câu hỏi của iOS-coord

Quét **109 tệp OOXML** trên máy này (chỉ đọc danh sách tên mục; không trích nội dung, không gửi
tệp đi đâu) rồi thử `open` từng tệp bằng engine:

- **0 tệp** có `\` trong tên mục ZIP (lỗi số 1 của iOS-coord **không xuất hiện** ở bộ tệp thật
  này — vẫn nên sửa, nhưng không chặn Windows).
- **0 tệp** có `[content_types].xml` viết thường.
- **5 tệp** có `[Content_Types].xml` KHÔNG phải mục đầu (`xl/_rels/workbook.xml.rels`,
  `word/styles.xml` hoặc `ppt/theme/theme1.xml` đứng trước): `lan21.xlsx`, `d05.docx`,
  `sample-3.pptx` và 2 tệp khách. **Engine mở được cả 5.**
- **107/107 tệp ZIP hợp lệ: engine mở được hết.**
- **2 tệp engine từ chối, và từ chối ĐÚNG:** `d10.docx` và 1 tệp khách cùng 805 KB — tám byte
  đầu là `25 50 44 46 2D 31 2E 37` = `%PDF-1.7`. Đây là **PDF bị đặt tên `.docx`**, không phải
  `.doc` cũ. Việc của giao diện: nhận ra chữ ký PDF/OLE2 rồi nói rõ với người dùng (hoặc chuyển
  sang 3T Reader), thay vì báo "không nhận diện được tệp".

## 5. Việc Windows nhận tiếp

1. Đưa artifact engine vào `bin/` của bộ cài + `OOXML_ENGINE_PATH` (xem `ENGINE-PACKAGING.md`).
2. Giao diện dùng `contentBounds` làm biên cuộn thay `dimension`.
3. Nhận diện chữ ký PDF/OLE2 khi mở tệp đặt sai đuôi.

Không nhận: giấy phép Swift runtime/ICU/CRT và ký số Authenticode/notarize — chủ dự án quyết.
