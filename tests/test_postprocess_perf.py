"""Chốt hiệu năng cho postprocess_sheet_xlsx() — đường LƯU của VN Sheet.

VÌ SAO CÓ BÀI NÀY
-----------------
Bước hậu xử lý này từng chậm đi gần gấp đôi mà không ai hay: cùng một bảng tính khách
thật (`lan14.xlsx`, 33.642 hàng × 49 cột, FODS nguồn 321 MB) bản 11/10/2026 mất 105 s,
còn bản 19/11/2026 mất 185–193 s — chậm gấp 1,9 lần trong 5 tuần. Không bài kiểm nào
bắt được vì mọi bài kiểm hiện có đều dùng FODS vài trăm byte: chúng nhanh bất kể bên
trong quét theo số BẢNG hay theo số THẺ HÀNG/Ô.

Nguyên nhân khi đó: 12 mẫu regex viết `r"<table:table\\b([^>]*)>"`. Trong regex Python
`\\b` là biên từ, mà giữa `e` và `-` CŨNG là biên từ, nên mẫu đó khớp cả
`<table:table-row>` và `<table:table-cell>`: trên FODS của lan14 nó khớp 1.563.985 lần
trong khi số bảng thật chỉ là 10, mỗi lần khớp còn kéo theo `_xml_attrs()` /
`re.search()` / `json.loads()`.

CÁCH BÀI NÀY BẮT LỖI
--------------------
Dựng FODS tổng hợp 27 MB chỉ có 3 bảng thật nhưng 240.000 thẻ ô: thời gian chạy sẽ nở
ra theo số thẻ nếu ai đó lại viết mẫu khớp nhầm, và gần như không đổi khi mẫu chỉ khớp
đúng thẻ `<table:table>`.

Ngưỡng KHÔNG đặt bằng số giây cứng (máy yếu hay máy đang bận sẽ làm bài kiểm chập
chờn) mà đo theo một mốc chuẩn chạy ngay trong bài: một lượt `re.finditer` quét hết
cùng chuỗi FODS đó. Mốc này cùng loại công việc nên co giãn theo tốc độ máy, nhưng
KHÔNG nở ra khi lỗi quay lại. Số đo thật trên máy phát triển (Windows, Python 3.12):
mốc chuẩn 0,08 s, mã đã sửa 1,5 s (tỉ lệ ~18), mã còn lỗi `\\b` 9,5 s (tỉ lệ ~120).
Ngưỡng tỉ lệ 45 vì vậy còn dư hơn hai lần cho mã hiện tại mà vẫn bắt được kiểu chậm
gấp 2,4 lần trở lên.
"""

from __future__ import annotations

import io
import re
import sys
import time
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "adapters" / "libreoffice" / "common"))

import ooxml_zip_patch as patcher  # noqa: E402

SHEET_NAMES = ("Bảng 1", "Bảng 2", "Bảng 3")
ROWS_PER_SHEET = 20000
CELLS_PER_ROW = 4
# Xem phần đầu tệp: ngưỡng là TỈ LỆ so với mốc chuẩn đo ngay trong bài, không phải số giây cứng.
MAX_RATIO = 45.0
# Sàn giây để máy quá nhanh (mốc chuẩn gần 0) không tạo ra ngưỡng vô lý.
MIN_SECONDS = 3.0


def _build_fods() -> str:
    """FODS tổng hợp: ít bảng, rất nhiều thẻ hàng/ô (giống bảng tính khách thật)."""
    head = (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<office:document xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0"'
        ' xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0"'
        ' xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0"'
        ' xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0"'
        ' xmlns:vno="https://vnoffice.vn/ns/spreadsheet/1.0">'
        "<office:body><office:spreadsheet>"
    )
    row = "".join(
        [
            '<table:table-row table:style-name="ro1">',
            *[
                '<table:table-cell office:value-type="float" office:value="%d">'
                "<text:p>%d</text:p></table:table-cell>" % (index, index)
                for index in range(CELLS_PER_ROW)
            ],
            "</table:table-row>",
        ]
    )
    body = row * ROWS_PER_SHEET
    tables = "".join(
        '<table:table table:name="%s">'
        '<table:table-column table:style-name="co1"/>%s</table:table>' % (name, body)
        for name in SHEET_NAMES
    )
    return head + tables + "</office:spreadsheet></office:body></office:document>"


def _build_xlsx() -> bytes:
    sheets = "".join(
        f'<sheet name="{name}" sheetId="{index + 1}" r:id="rId{index + 1}"/>'
        for index, name in enumerate(SHEET_NAMES)
    )
    rels = "".join(
        f'<Relationship Id="rId{index + 1}"'
        ' Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet"'
        f' Target="worksheets/sheet{index + 1}.xml"/>'
        for index in range(len(SHEET_NAMES))
    )
    rows = "".join(
        f'<row r="{number}">'
        + "".join(
            f'<c r="{chr(65 + column)}{number}"><v>{column}</v></c>'
            for column in range(CELLS_PER_ROW)
        )
        + "</row>"
        for number in range(1, 201)
    )
    sheet_xml = (
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        f"<sheetData>{rows}</sheetData></worksheet>"
    )
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w", zipfile.ZIP_DEFLATED) as package:
        package.writestr(
            "xl/workbook.xml",
            '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"'
            ' xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
            f"<sheets>{sheets}</sheets></workbook>",
        )
        package.writestr(
            "xl/_rels/workbook.xml.rels",
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            f"{rels}</Relationships>",
        )
        for index in range(len(SHEET_NAMES)):
            package.writestr(f"xl/worksheets/sheet{index + 1}.xml", sheet_xml)
        package.writestr(
            "xl/styles.xml",
            '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            '<numFmts count="0"/><cellXfs count="1"><xf numFmtId="0"/></cellXfs></styleSheet>',
        )
    return buffer.getvalue()


class PostprocessSheetPerfTests(unittest.TestCase):
    def test_postprocess_does_not_scale_with_row_and_cell_tags(self):
        fods = _build_fods()
        self.assertGreater(len(fods), 20_000_000, "FODS tổng hợp phải đủ lớn mới có ý nghĩa")
        self.assertEqual(fods.count("<table:table table:name="), len(SHEET_NAMES))
        self.assertGreater(fods.count("<table:table-cell"), 200_000)
        saved = _build_xlsx()

        # Mốc chuẩn: một lượt quét hết FODS, cùng loại công việc với các bước hậu xử lý
        # nhưng không nở ra khi mẫu regex khớp nhầm. Dùng nó để quy đổi tốc độ máy.
        started = time.perf_counter()
        cells = sum(1 for _ in re.finditer(r"<table:table-cell(?![-\w])([^>]*)>", fods))
        baseline = time.perf_counter() - started
        self.assertEqual(cells, len(SHEET_NAMES) * ROWS_PER_SHEET * CELLS_PER_ROW)

        started = time.perf_counter()
        output = patcher.postprocess_sheet_xlsx(
            saved,
            source_fods=fods,
            source_xlsx_bytes=saved,
            workbook_filename="perf.xlsx",
        )
        elapsed = time.perf_counter() - started

        self.assertTrue(output)
        limit = max(baseline * MAX_RATIO, MIN_SECONDS)
        self.assertLess(
            elapsed,
            limit,
            f"postprocess_sheet_xlsx mất {elapsed:.1f}s cho FODS {len(fods) / 1e6:.0f} MB chỉ có "
            f"{len(SHEET_NAMES)} bảng (mốc chuẩn {baseline:.2f}s, tỉ lệ {elapsed / baseline:.0f} "
            f"so với ngưỡng {MAX_RATIO:.0f}) — có bước đang quét theo số thẻ hàng/ô thay vì "
            f"theo số bảng; hãy kiểm tra các mẫu regex `<table:table…`.",
        )


if __name__ == "__main__":
    unittest.main()
