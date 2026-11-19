"""Lượt quét từ vựng thu thập ô `vno:number-format` phải ra ĐÚNG như cây DOM cũ.

Bước này từng gọi `ET.fromstring()` trên CẢ chuỗi FODS: với bảng tính khách lan14 (FODS
321 MB) chỉ riêng việc dựng cây đã mất ~9 s và vài GB bộ nhớ, trong khi hàm chỉ cần 5
thuộc tính trên 3 loại thẻ. Bài kiểm này chốt những chỗ dễ sai nhất của lượt quét thay
thế, trên một FODS dựng tay:

* tiền tố namespace KHÔNG phải `table:`/`office:`/`vno:` (ở đây là `t:`/`o:`/`v:`), và
  còn có một tiền tố `table:` mồi nhử trỏ sang URI khác — nó phải bị bỏ qua hoàn toàn;
* `table:number-rows-repeated` (hàng lặp chỉ ghi nhận ở số hàng ĐẦU, giống bản DOM) và
  `table:number-columns-repeated` (ô lặp ghi nhận cho từng cột);
* hàng nằm sâu trong `<table:table-header-rows>` vẫn được tính;
* ô `office:value-type="string"` không lấy lại `excelCode` nhưng vẫn sinh mã kế toán;
* JSON trong thuộc tính dùng `&quot;`, và một ô dùng nháy đơn để JSON giữ nguyên `"`;
* tên sheet chứa thực thể XML.
"""

from __future__ import annotations

import io
import os
import re
import sys
import unittest
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "adapters", "libreoffice", "common"))

import ooxml_zip_patch as patcher  # noqa: E402

ACCOUNTING_2 = '_(* #,##0.00 [$₫]_);_(* (#,##0.00 [$₫])_);_(* "-"?? [$₫]_);_(@_)'
ACCOUNTING_0 = '_(* #,##0 [$₫]_);_(* (#,##0 [$₫])_);_(* "-"?? [$₫]_);_(@_)'

JSON_ACC_2 = "{&quot;category&quot;:&quot;accounting&quot;,&quot;decimals&quot;:2}"
JSON_ACC_0 = (
    "{&quot;category&quot;:&quot;accounting&quot;,&quot;decimals&quot;:0,"
    "&quot;currencySymbol&quot;:&quot;₫&quot;}"
)
JSON_CODE = "{&quot;excelCode&quot;:&quot;0.00&quot;}"

FODS = (
    '<?xml version="1.0" encoding="UTF-8"?>\n'
    "<!--vno-document-properties-hex:7b7d-->\n"
    '<o:document xmlns:o="urn:oasis:names:tc:opendocument:xmlns:office:1.0"'
    ' xmlns:t="urn:oasis:names:tc:opendocument:xmlns:table:1.0"'
    ' xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0"'
    ' xmlns:v="https://vnoffice.vn/ns/spreadsheet/1.0"'
    ' xmlns:table="urn:example:khong-phai-odf">'
    "<o:body><o:spreadsheet>"
    '<t:table t:name="Sheet1">'
    "<t:table-column/>"
    "<t:table-header-rows>"
    f'<t:table-row><t:table-cell o:value-type="string" v:number-format="{JSON_ACC_2}">'
    "<text:p>Tiêu đề</text:p></t:table-cell></t:table-row>"
    "</t:table-header-rows>"
    '<t:table-row t:number-rows-repeated="2">'
    f'<t:table-cell t:number-columns-repeated="2" o:value-type="float" v:number-format="{JSON_ACC_0}"/>'
    f'<t:table-cell o:value-type="string" v:number-format="{JSON_ACC_2}"><text:p>x</text:p></t:table-cell>'
    "</t:table-row>"
    "<t:table-row/>"
    "<t:table-row>"
    f'<t:table-cell o:value-type="float" v:number-format="{JSON_CODE}"/>'
    "<t:covered-table-cell o:value-type='float' v:number-format='{\"excelCode\":\"0\"}'/>"
    "</t:table-row>"
    # Bảng mồi nhử: tiền tố `table:` ở đây trỏ sang URI khác nên KHÔNG phải bảng ODF.
    '<table:table table:name="MoiNhu"><table:table-row>'
    f'<table:table-cell table:number-columns-repeated="3" v:number-format="{JSON_ACC_2}"/>'
    "</table:table-row></table:table>"
    "</t:table>"
    '<t:table t:name="Bảng &quot;B&quot;">'
    f'<t:table-row><t:table-cell o:value-type="float" v:number-format="{JSON_ACC_2}"/></t:table-row>'
    "</t:table>"
    "</o:spreadsheet></o:body></o:document>"
)

# (tên sheet, cột, số cột lặp, số hàng đã đi qua, JSON đã giải thực thể, là ô số)
EXPECTED_RECORDS = [
    ("Sheet1", 1, 1, 0, '{"category":"accounting","decimals":2}', False),
    ("Sheet1", 1, 2, 1, '{"category":"accounting","decimals":0,"currencySymbol":"₫"}', True),
    ("Sheet1", 3, 1, 1, '{"category":"accounting","decimals":2}', False),
    ("Sheet1", 1, 1, 4, '{"excelCode":"0.00"}', True),
    ("Sheet1", 2, 1, 4, '{"excelCode":"0"}', True),
    ('Bảng "B"', 1, 1, 0, '{"category":"accounting","decimals":2}', True),
]

SHEET_ADDRESSES = ("A1", "A2", "B2", "C2", "A5", "B5", "D9")


def _build_xlsx() -> bytes:
    cells = "".join(
        f'<c r="{address}" s="1"><v>1</v></c>' for address in SHEET_ADDRESSES
    )
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w", zipfile.ZIP_DEFLATED) as package:
        package.writestr(
            "xl/workbook.xml",
            '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"'
            ' xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
            '<sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets></workbook>',
        )
        package.writestr(
            "xl/_rels/workbook.xml.rels",
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1"'
            ' Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet"'
            ' Target="worksheets/sheet1.xml"/></Relationships>',
        )
        package.writestr(
            "xl/worksheets/sheet1.xml",
            '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            f"<sheetData><row r=\"1\">{cells}</row></sheetData></worksheet>",
        )
        package.writestr(
            "xl/styles.xml",
            '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            '<numFmts count="0"/><cellXfs count="2"><xf numFmtId="0"/>'
            '<xf numFmtId="0" fontId="3"/></cellXfs></styleSheet>',
        )
    return buffer.getvalue()


def _codes_by_address(replacements: dict) -> dict[str, str]:
    """Mã định dạng mà hậu xử lý gán cho từng ô (đọc lại styles.xml + sheet XML đã sửa)."""
    styles = replacements.get(patcher.XLSX_STYLES_ENTRY, "")
    formats = {
        int(node.group(1)): patcher._unescape_xml(node.group(2))
        for node in re.finditer(r'<numFmt numFmtId="(\d+)" formatCode="([^"]*)"/>', styles)
    }
    xfs = re.findall(r"<xf\b[^>]*?/>|<xf\b[^>]*?>[\s\S]*?</xf>", re.search(r"<cellXfs\b[^>]*>([\s\S]*?)</cellXfs>", styles).group(1))
    sheet = replacements.get("xl/worksheets/sheet1.xml", "")
    out = {}
    for cell in re.finditer(r'<c r="([A-Z]+\d+)"([^>]*)>', sheet):
        style = re.search(r'\bs="(\d+)"', cell.group(2))
        if not style:
            continue
        numfmt = re.search(r'numFmtId="(\d+)"', xfs[int(style.group(1))])
        if numfmt and int(numfmt.group(1)) in formats:
            out[cell.group(1)] = formats[int(numfmt.group(1))]
    return out


class FodsNumberFormatScanTests(unittest.TestCase):
    def test_scan_handles_this_document_without_falling_back_to_the_dom(self):
        self.assertIsNotNone(
            patcher._fods_number_format_cells_scan(FODS),
            "lượt quét nhường lại cho DOM nên các khẳng định dưới đây sẽ vô nghĩa",
        )

    def test_scan_collects_exactly_what_the_dom_walk_collects(self):
        self.assertEqual(patcher._fods_number_format_cells_scan(FODS), EXPECTED_RECORDS)
        self.assertEqual(patcher._fods_number_format_cells_dom(FODS), EXPECTED_RECORDS)

    def test_decoy_prefix_bound_to_another_uri_is_ignored(self):
        # `table:` ở FODS này trỏ sang URI khác: không ô nào của bảng mồi nhử được ghi nhận.
        self.assertNotIn("MoiNhu", [record[0] for record in patcher._fods_number_format_cells_scan(FODS)])

    def test_target_cells_restyle_the_right_addresses(self):
        xlsx = _build_xlsx()
        replacements: dict = {}
        patcher._apply_accounting_number_formats_from_fods(
            xlsx, FODS, replacements, include_excel_codes=True
        )
        self.assertEqual(
            _codes_by_address(replacements),
            {
                "A1": ACCOUNTING_2,   # hàng trong <table:table-header-rows>
                "A2": ACCOUNTING_0,   # ô lặp 2 cột → A2 và B2
                "B2": ACCOUNTING_0,
                "C2": ACCOUNTING_2,   # ô chữ vẫn sinh mã kế toán
                "A5": "0.00",         # excelCode lấy lại nguyên văn
                "B5": "0",            # covered-table-cell, thuộc tính dùng nháy đơn
            },
            "D9 không có trong FODS nên phải giữ nguyên; hàng lặp 2 chỉ ghi ở hàng đầu",
        )

    def test_excel_codes_are_only_restored_when_asked(self):
        xlsx = _build_xlsx()
        replacements: dict = {}
        patcher._apply_accounting_number_formats_from_fods(xlsx, FODS, replacements)
        self.assertEqual(
            _codes_by_address(replacements),
            {"A1": ACCOUNTING_2, "A2": ACCOUNTING_0, "B2": ACCOUNTING_0, "C2": ACCOUNTING_2},
        )

    def test_nested_table_inside_a_cell_keeps_the_dom_numbering(self):
        # Bảng dữ liệu của biểu đồ nằm trong <draw:frame> của một ô: bản DOM đi vào cả
        # bảng lồng, và số hàng của bảng NGOÀI cũng đếm hàng của bảng lồng.
        nested = (
            '<?xml version="1.0" encoding="UTF-8"?>'
            '<o:document xmlns:o="urn:oasis:names:tc:opendocument:xmlns:office:1.0"'
            ' xmlns:t="urn:oasis:names:tc:opendocument:xmlns:table:1.0"'
            ' xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0"'
            ' xmlns:v="https://vnoffice.vn/ns/spreadsheet/1.0">'
            "<o:body><o:spreadsheet>"
            '<t:table t:name="Ngoai">'
            "<t:table-row>"
            f'<t:table-cell v:number-format="{JSON_ACC_2}"><draw:frame>'
            '<t:table t:name="local-table">'
            f'<t:table-row><t:table-cell v:number-format="{JSON_ACC_0}"/></t:table-row>'
            "</t:table></draw:frame></t:table-cell>"
            f'<t:table-cell v:number-format="{JSON_ACC_0}"/>'
            "</t:table-row>"
            f'<t:table-row><t:table-cell v:number-format="{JSON_CODE}"/></t:table-row>'
            "</t:table>"
            "</o:spreadsheet></o:body></o:document>"
        )
        self.assertIsNotNone(patcher._fods_number_format_cells_scan(nested))
        self.assertEqual(
            sorted(patcher._fods_number_format_cells_scan(nested)),
            sorted(patcher._fods_number_format_cells_dom(nested)),
        )


if __name__ == "__main__":
    unittest.main()
