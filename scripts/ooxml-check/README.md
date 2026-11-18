# G2 — Cổng kiểm tệp OOXML ghi ra (giai đoạn 1)

Phiếu #58 (ưu tiên 1); đặc tả: `docs/sync/DIRECTIVE-MUSE-LOP-RIENG-0511.md`
mục G2. Giai đoạn 2 (kiểm theo XSD ECMA-376 + lxml) **chưa có ở đây** —
xem "Việc tiếp theo" ở cuối.

## Chạy

```sh
python3 scripts/ooxml-check/check_package.py <tep.docx|tep.xlsx|tep.pptx> [...]
python3 scripts/ooxml-check/check_package.py --json <tep>   # ket qua dang JSON
python3 scripts/ooxml-check/check_package.py --baseline scripts/ooxml-check/baseline.json <tep>
```

Mã thoát: **0** = không có lỗi mới; **1** = có lỗi mới; **2** = lỗi sử
dụng (không có tệp, đường dẫn không tồn tại).

Windows chạy cổng này trên tệp thật rồi báo lại (phiếu #58): chỉ cần chạy
lệnh trên với tệp cần kiểm; không cần cài thêm gì (chỉ dùng thư viện
chuẩn Python).

## Kiểm những gì

| Nhóm | Mã lỗi | Ý nghĩa |
|---|---|---|
| ZIP | `not-a-zip` | Tệp không phải ZIP |
| ZIP | `zip-truncated` | ZIP bị cắt giữa chừng (thiếu End of Central Directory / không đọc được part) |
| ZIP | `zip-bad-entry` | CRC không khớp hoặc dữ liệu nén hỏng |
| ZIP | `zip-duplicate-part` | Cùng tên part xuất hiện 2+ lần |
| ZIP | `zip-part-case-collision` | Hai part chỉ khác hoa/thường (tên part so sánh không phân biệt hoa/thường) |
| Content_Types | `missing-content-types` | Thiếu `[Content_Types].xml` |
| Content_Types | `content-types-not-xml` | `[Content_Types].xml` không phải XML hợp lệ |
| Content_Types | `content-types-uncovered-part` | Part không có Override và không có Default cho đuôi của nó |
| Content_Types | `content-types-dangling-override` | Override trỏ đến part không có trong ZIP |
| Content_Types | `content-types-duplicate-override` / `content-types-duplicate-default` | Override / Default lặp lại |
| Content_Types | `content-types-bad-entry` | Default/Override thiếu thuộc tính bắt buộc |
| Relationships | `rels-not-xml` | Tệp `.rels` không phải XML hợp lệ |
| Relationships | `rels-duplicate-id` | Id lặp trong cùng tệp `.rels` |
| Relationships | `rels-missing-id` / `rels-missing-type` / `rels-missing-target` | Relationship thiếu Id / Type / Target |
| Relationships | `rels-dangling-target` | Target giải ra part không có trong ZIP |
| Relationships | `rels-external-no-mode` | Target tuyệt đối nhưng thiếu `TargetMode="External"` |
| Relationships | `missing-package-rels` | Thiếu `_rels/.rels` |
| Relationships | `missing-document-rel` | `_rels/.rels` không có relationship tới part tài liệu chính |
| Relationships | `rels-for-missing-part` | Tệp `.rels` của một part không tồn tại |
| XML | `xml-malformed` | Part `.xml` không well-formed |
| Relationships | `missing-rels` | Part dùng thuộc tính `r:*` nhưng không có tệp `.rels` |
| Relationships | `dangling-rel-id` | Thuộc tính `r:*` không có trong `.rels` của part đó |
| Hình | `docpr-duplicate-id` | `wp:docPr/@id` trùng trong cả gói (DOCX) |
| Hình | `docpr-missing-id` / `docpr-bad-id` | `wp:docPr` thiếu id / id không phải số nguyên dương |
| Hình | `cnvpr-duplicate-id` | `cNvPr/@id` trùng trong cùng part (không áp cho SmartArt, xem dưới) |
| DOCX | `dangling-num-id` | `w:numId` không có trong `numbering.xml` |
| DOCX | `dangling-abstract-num-id` | `w:abstractNumId` không có trong `numbering.xml` |
| DOCX | `dangling-style-id` | Tham chiếu style (`pStyle`/`rStyle`/`tblStyle`/`numStyle`/`basedOn`/`next`/`link`) không có trong `styles.xml` |
| DOCX | `duplicate-style-id` | `styleId` định nghĩa 2 lần |
| DOCX | `dangling-footnote-id` / `dangling-endnote-id` | Tham chiếu footnote/endnote không tồn tại |
| DOCX | `dangling-comment-id` | Tham chiếu comment không tồn tại |
| XLSX | `duplicate-sheet-id` / `duplicate-sheet-name` | `sheetId` / tên sheet trùng (tên so sánh không phân biệt hoa/thường) |
| XLSX | `shared-string-index-out-of-range` | Ô `t="s"` có chỉ số vượt số chuỗi trong `sharedStrings.xml` |
| XLSX | `cell-style-index-out-of-range` | Ô có chỉ số style vượt số `xf` trong `cellXfs` |
| XLSX | `dangling-numfmt-id` | `xf` dùng `numFmtId` tự định nghĩa (≥164) không có trong `numFmts` |
| PPTX | `duplicate-slide-id` | `sldId/@id` trùng trong `presentation.xml` |

## Quy ước biên (đã kiểm trên tệp mẫu của repo)

- Thuộc tính relationship **rỗng** (ví dụ `<a:hlinkClick r:id=""/>`) không
  tính là tham chiếu — các ứng dụng bỏ qua nó, và tệp mẫu
  `tests/fixtures/ooxml/pptx/media-loop/powerpoint-media-loop.pptx` có
  sẵn trường hợp này.
- `cNvPr` trong DiagramML (`ppt/diagrams/*.xml`, namespace `.../diagram`)
  **không kiểm trùng**: PowerPoint tự viết `id="0"` cho mọi hình trong sơ
  đồ SmartArt (định danh thật nằm ở data model); bằng chứng là tệp mẫu
  thật `sample-slides-smartart.pptx` có 6× `id="0"`.

## Baseline — lỗi cũ có sẵn, chỉ cấm lỗi mới

`baseline.json` ghi các lỗi đã biết có sẵn trong tệp mẫu của repo, dạng
`{basename_tep: [ma_loi, ...]}`. Lỗi trong baseline được báo là `KNOWN`
và không làm hỏng cổng. Hiện chỉ có một mục:

- `sample-slides-smartart.pptx` — `rels-dangling-target`: master trỏ tới
  `ppt/slideLayouts/slideLayout2.xml` nhưng tệp không có layout đó
  (kiểm bằng `unzip -l`; quan hệ treo thật trong tệp mẫu, không phải báo
  sai). Khi tệp mẫu được sửa thì xóa mục này khỏi baseline.

Thêm mục mới vào baseline chỉ khi đã xác minh đó là lỗi có sẵn trong tệp
mẫu (không phải báo sai của checker) — ghi rõ lý do như trên.

## Test

- Fixture: `scripts/ooxml-check/make_fixtures.py` dựng 3 gói sạch +
  42 gói hỏng có chủ đích (mỗi mã lỗi một fixture) vào thư mục tạm,
  kèm `expected.json`. Không commit fixture nhị phân.
- Cổng nối vào `npm test`: suite 280, `tests/unit/g2-ooxml-check.test.js`
  — chạy checker trên fixture (sạch phải 0 lỗi, hỏng phải bắt đúng mã)
  và trên toàn bộ tệp mẫu sạch trong `tests/fixtures/` với baseline
  (không lỗi mới).

## Việc tiếp theo (giai đoạn 2, chưa làm)

Kiểm theo XSD ECMA-376 + `lxml`, **chỉ trong test, không commit XSD**:
tải XSD lúc chạy (đã kiểm: `lxml` 5.2.1 có sẵn trên VM, trang ECMA
truy cập được), xử lý namespace mở rộng (MCE), danh sách miễn trừ ghi rõ
lý do, và **luôn so với tệp nguồn** để chỉ báo lỗi do mình tạo ra
(chi tiết và các bẫy báo sai đã biết: `docs/research-1105/06-ms-specs-poi-validator.md`
mục 3.3–3.4).
