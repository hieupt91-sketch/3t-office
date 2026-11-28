# EDIT-FIDELITY-ORACLE-2811 — Ma trận độ chính xác sửa-và-lưu của OOXMLKit engine

Ngày: 2026-11-28 · Nhánh: `mac/edit-oracle-2811` · Engine: `ooxml-engine` (release, build từ HEAD worktree).

## Mục tiêu

Đo **TRUNG THỰC** op sửa nào của OOXMLKit engine lưu-rồi-đọc-lại được nguyên vẹn, để biết chính xác
op nào an toàn bật cho tính năng SỬA trên iOS. Với mỗi op sửa thực tế của người dùng di động, chạy round-trip đầy đủ
qua API công khai của engine (giao thức stdio JSON, `docs/ooxml/ENGINE-PROTOCOL.md`):

1. **Sửa qua API → lưu** (ưu tiên đường **delta save** `xlsx.save`/`docx.save`/`pptx.save` — chính là đường lưu
   mà máy bàn và điện thoại dùng, không cần LibreOffice; §7 ENGINE-PROTOCOL).
2. **Mở lại bằng TIẾN TRÌNH engine MỚI** → đọc lại giá trị, khẳng định đúng giá trị mới.
3. **Kiểm tra cấu trúc tệp** (thư viện chuẩn Python, không phụ thuộc engine tự chấm):
   `zipfile.testzip()` sạch; mọi part `.xml`/`.rels` parse được; `[Content_Types].xml` phủ hết mọi part
   (Default theo đuôi hoặc Override theo partname); mọi `Relationship` nội bộ resolve tới part có thật.
4. **Mở lại trong LibreOffice pilot** (`soffice --headless --convert-to pdf`) để chắc tệp không hỏng.

## Oracle & giới hạn

- **Oracle = ba lớp độc lập**: (a) chính engine đọc-lại bằng tiến trình mới (bắt lỗi ghi sai/không bền giữa phiên);
  (b) kiểm cấu trúc OPC bằng thư viện chuẩn (độc lập với engine); (c) LibreOffice pilot mở tệp đã lưu.
- **Office COM KHÔNG có trên macOS** → dùng LibreOffice + kiểm cấu trúc làm oracle. **Còn nợ**: xác minh bằng
  Microsoft Office COM trên Windows (mở tệp đã lưu bằng Word/Excel/PowerPoint thật) — chưa chạy ở phiếu này.
- Fixture **tổng hợp (synthetic)**, sinh bằng `make_oracle_fixtures.py` (tái dùng `ooxml_common.py` của OOXMLKit),
  nội dung biết trước để khẳng định round-trip chính xác. Không dùng tệp khách thật.
- Cấu hình chạy: engine release; `VNOFFICE_SOFFICE_PATH` = LibreOffice pilot
  `build/macos-offline-pilot-theme-20261022-v4`. 21 op, LibreOffice **ON** cho mọi tệp đã lưu.

## Quy ước verdict

- **SAFE** — round-trip đọc-lại đúng **VÀ** cấu trúc hợp lệ **VÀ** LibreOffice mở sạch. An toàn bật cho lưu.
- **DEGRADES** — có ghi tệp nhưng mất/đổi dữ liệu, hoặc cấu trúc/LibreOffice có vấn đề. Không có trường hợp nào ở đợt này.
- **UNSUPPORTED** — engine **từ chối an toàn** (trả `unsupported`, **không ghi tệp đích**); không có API cho op này
  qua đường delta. Đây là guardrail đúng (không làm hỏng tệp) nhưng tính năng CHƯA có cho di động.

---

## XLSX (`oracle-sheet.xlsx`, sheet `DuLieu`)

| # | Thao tác | API op | Đọc lại đúng? | Cấu trúc hợp lệ? | LibreOffice mở sạch? | Verdict |
|---|---|---|---|---|---|---|
| X1 | Đổi ô thành chuỗi | `xlsx.save` delta `cells(type=string)` | ✅ `Giấy A4 80gsm` | ✅ | ✅ | **SAFE** (patch) |
| X2 | Đổi ô thành số | `xlsx.save` delta `cells(type=number)` | ✅ `777` | ✅ | ✅ | **SAFE** (patch) |
| X3 | Đặt công thức ô | `xlsx.save` delta `cells(formula+cached)` | ✅ `C2*2` | ✅ | ✅ | **SAFE** (patch) |
| X4 | Xóa ô | `xlsx.save` delta `cleared_cells` | ✅ ô trống | ✅ | ✅ | **SAFE** (patch) |
| X5 | In đậm ô bằng style **có sẵn** | `xlsx.save` delta `cells(styleIndex)` | ✅ `style=1` (xf đậm) | ✅ | ✅ | **SAFE** (patch) |
| X6 | In đậm ô (**tạo định dạng mới**) | `sheet.format(bold)` + `save` (FULL, không delta) | ✅ font có `<b/>` | ✅ | ✅ | **SAFE** (full save) |
| X7 | In đậm ô **qua delta** (cờ `bold`) | `xlsx.save` delta `cells(bold)` — ngoài schema | ❌ từ chối, không ghi tệp | — | — | **UNSUPPORTED** |

**Ghi chú XLSX.** Delta `cells` chỉ nhận `value/type`, `formula/cached/cachedType`, `styleIndex`. Muốn in đậm/nghiêng
một ô **qua delta**, client phải tự tính một `styleIndex` **đã tồn tại** trong `cellXfs` của workbook (X5). Delta
**không** tạo được định dạng đậm mới (X7: trả `unsupported: ["cells[0].bold"]`, không ghi tệp). Năng lực tạo định dạng
đậm mới **có** trong thư viện qua `sheet.format` + full `save` (X6) nhưng **chưa nối vào delta**. `styleIndex` ngoài phạm vi
cũng bị từ chối sạch (đã probe: `unsupported: ["cells[0].styleIndex: không tồn tại style 99"]`).

## DOCX (`oracle-word.docx`)

| # | Thao tác | API op | Đọc lại đúng? | Cấu trúc hợp lệ? | LibreOffice mở sạch? | Verdict |
|---|---|---|---|---|---|---|
| D1 | Đổi chữ đoạn văn | `docx.save` delta `paragraphs(setText)` | ✅ | ✅ | ✅ | **SAFE** |
| D2 | Thay chữ trong đoạn | `docx.save` delta `paragraphs(replaceText)` | ✅ `Kính gửi Hội đồng Quản trị...` | ✅ | ✅ | **SAFE** |
| D3 | Chèn đoạn mới | `docx.save` delta `paragraphs(insert)` | ✅ đoạn[1]=`Tóm tắt điều hành` | ✅ | ✅ | **SAFE** |
| D4 | Thêm đoạn cuối | `docx.save` delta `paragraphs(append)` | ✅ | ✅ | ✅ | **SAFE** |
| D5 | Căn giữa đoạn | `docx.save` delta `paragraphs(alignment)` | ✅ `center` | ✅ | ✅ | **SAFE** |
| D6 | Sửa ô bảng | `docx.save` delta `cells(table)` | ✅ `15,2 tỷ` | ✅ | ✅ | **SAFE** |
| D7 | Sửa chữ header | `docx.save` delta `stories(header)` | ✅ (kiểm `word/header1.xml`) | ✅ | ✅ | **SAFE** |
| D8 | In đậm run | `doc.setRunEffect(bold)` + `save` (FULL, không delta) | ✅ `bold=true` | ✅ | ✅ | **SAFE** (full save) |
| D9 | In đậm run **qua delta** | `docx.save` delta `paragraphs(setBold)` — ngoài schema | ❌ từ chối, không ghi tệp | — | — | **UNSUPPORTED** |

**Ghi chú DOCX.** Delta `docx.save` chỉ có `paragraphs` (setText/replaceText/alignment/insert/delete/append),
`cells` (ô bảng), `stories` (header/footer). **Không có op định dạng run** (đậm/nghiêng/gạch chân/màu/cỡ) trong delta
(D9: `unsupported: ["paragraphs[0]: setBold"]`, không ghi tệp). Năng lực định dạng run **có** qua `doc.setRunEffect`
(effect `bold`, `italic`, `caps`, `strike`, …) + full `save` (D8). `doc.read` không lộ chữ header nên D7 khẳng định
round-trip bằng cách kiểm part `word/header1.xml` của tệp đã lưu.

## PPTX (`oracle-deck.pptx`)

| # | Thao tác | API op | Đọc lại đúng? | Cấu trúc hợp lệ? | LibreOffice mở sạch? | Verdict |
|---|---|---|---|---|---|---|
| P1 | Đổi tiêu đề slide | `pptx.save` delta `slide.setTitle` | ✅ `Mục tiêu kinh doanh 2030` | ✅ | ✅ | **SAFE** |
| P2 | Đổi chữ nội dung slide | `pptx.save` delta `shape.replaceText` | ✅ `Công ty Cổ phần 3T` | ✅ | ✅ | **SAFE** |
| P3 | Đổi ghi chú slide | `pptx.save` delta `slide.setNotes` | ✅ | ✅ | ✅ | **SAFE** |
| P4 | Đổi tên shape | `pptx.save` delta `shape.rename` | ✅ `Phụ đề chính` | ✅ | ✅ | **SAFE** |
| P5 | In đậm run (slide) | KHÔNG có API định dạng run cho slide | ❌ từ chối, không ghi tệp | — | — | **UNSUPPORTED** |

**Ghi chú PPTX.** Delta `pptx.save` có `slide.setTitle`, `shape.replaceText`, `slide.setNotes`, `shape.rename`,
`slide.add`, `slide.delete`. **Không có API định dạng run (đậm/nghiêng) cho slide ở BẤT KỲ đâu** — cả delta lẫn
op tương tác (khác DOCX có `doc.setRunEffect`, XLSX có `sheet.format`). P5: `unsupported: ["slides[0]: shape.setBold"]`,
không ghi tệp. `slide.setText` (đặt chữ nguyên shape) tồn tại ở đường tương tác nhưng không có trong schema delta;
thay chữ qua delta dùng `shape.replaceText` (P2).

---

## Tổng kết

| Định dạng | SAFE (delta) | SAFE (full save) | UNSUPPORTED |
|---|---|---|---|
| XLSX | X1,X2,X3,X4,X5 | X6 (bold ad-hoc) | X7 (bold qua delta) |
| DOCX | D1,D2,D3,D4,D5,D6,D7 | D8 (bold run) | D9 (bold run qua delta) |
| PPTX | P1,P2,P3,P4 | — | P5 (bold run, không có API) |

**21 op đã kiểm · 18 SAFE · 0 DEGRADES · 3 UNSUPPORTED · LibreOffice ON toàn bộ.**

**An toàn BẬT cho lưu trên iOS ngay (đường delta):** mọi op sửa VĂN BẢN/GIÁ TRỊ thực tế —
ô chuỗi/số/công thức/xóa ô + áp style có sẵn (XLSX); chữ đoạn/thay chữ/chèn/thêm/căn lề/ô bảng/header (DOCX);
tiêu đề/nội dung/ghi chú/đổi tên shape (PPTX). Tất cả round-trip đúng, cấu trúc hợp lệ, LibreOffice mở sạch.

**CHƯA bật được qua delta (cần thư viện bổ sung — xem HANDOFF):** in đậm/nghiêng/định dạng ký tự khi lưu **qua delta**
cho cả ba định dạng. Guardrail hiện từ chối an toàn (không hỏng tệp), nhưng người dùng di động bấm nút **Đậm/Nghiêng**
sẽ không lưu được định dạng đó qua đường delta.

## Tái lập

```sh
VNOFFICE_SOFFICE_PATH=/Volumes/Data/Projects/3t-office/build/macos-offline-pilot-theme-20261022-v4/LibreOffice.app/Contents/MacOS/soffice \
  tests/ios/edit-oracle/run.sh
```

Harness: `tests/ios/edit-oracle/{make_oracle_fixtures.py, edit_oracle.py, run.sh, fixtures/, results.json}`.
Chỉ thư viện chuẩn Python; không phụ thuộc bên thứ ba; không mạng; **không sửa `Sources/` của OOXMLKit**.
