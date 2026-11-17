"""S5: cắt FODS phình (đuôi chỉ-có-định-dạng) trước khi đắp metadata.

Bất biến: bung number-columns-repeated / number-rows-repeated rồi so từng ô logic
của hai thứ tự (đắp rồi cắt, và cắt rồi đắp rồi cắt) phải trùng. Cờ
VNO_XLSX_TRIM_BEFORE_OVERLAY=0 tắt đường cắt trước.
"""

from __future__ import annotations

import inspect
import io
import os
import unittest
import zipfile
from unittest.mock import patch

import main as vn_main
from adapters.libreoffice.common import ooxml_zip_patch as patcher

_CELL_OPEN = "<table:table-cell"
_ROW_OPEN = "<table:table-row"


def _grid(cells_per_row: int, rows: int) -> str:
    cell = '<table:table-cell table:style-name="ce1"/>'
    row = _ROW_OPEN + ">" + (cell * cells_per_row) + "</table:table-row>"
    return row * rows


def _xlsx() -> bytes:
    sheet = (
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        "<sheetData><row r=\"1\">"
        '<c r="A1" s="1" t="inlineStr"><is><t>Hello</t></is></c>'
        '<c r="J1" s="1"/>'
        '<c r="CV1" s="1"/>'
        "</row></sheetData></worksheet>"
    )
    entries = {
        "xl/workbook.xml": (
            '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
            'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
            '<sheets><sheet name="Data" sheetId="1" r:id="rId1"/></sheets></workbook>'
        ),
        "xl/_rels/workbook.xml.rels": (
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" '
            'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" '
            'Target="worksheets/sheet1.xml"/></Relationships>'
        ),
        "xl/styles.xml": (
            '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            '<cellXfs count="2"><xf numFmtId="0"/><xf numFmtId="0" applyAlignment="1">'
            '<alignment horizontal="center"/></xf></cellXfs></styleSheet>'
        ),
        "xl/worksheets/sheet1.xml": sheet,
        "[Content_Types].xml": (
            '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
            '<Default Extension="xml" ContentType="application/xml"/>'
            '<Override PartName="/xl/workbook.xml" '
            'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
            '<Override PartName="/xl/worksheets/sheet1.xml" '
            'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
            '<Override PartName="/xl/styles.xml" '
            'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
            "</Types>"
        ),
    }
    stream = io.BytesIO()
    with zipfile.ZipFile(stream, "w") as archive:
        for name, content in entries.items():
            archive.writestr(name, content)
    return stream.getvalue()


def _fods() -> str:
    # Cột A có chữ. 180 ô riêng lẻ chỉ có style — đúng dạng lan06, không phải một ô lặp khổng lồ.
    tail = '<table:table-cell table:style-name="ce1"/>' * 180
    body = (
        "<table:table-row>"
        '<table:table-cell office:value-type="string" office:string-value="Hello">'
        "<text:p>Hello</text:p></table:table-cell>"
        f"{tail}</table:table-row>"
    )
    return (
        '<office:document xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
        'xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" '
        'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" '
        'xmlns:vno="https://vnoffice.vn/ns/spreadsheet/1.0">'
        "<office:body><office:spreadsheet>"
        '<table:table table:name="Data">'
        f"{body}</table:table>"
        "</office:spreadsheet></office:body></office:document>"
    )


def _logical_cells(xml: str) -> dict[tuple[str, int, int], str]:
    """Bung lặp hàng/cột. Bỏ ô tự đóng hoàn toàn rỗng. Khớp script so ô của Q86."""
    found: dict[tuple[str, int, int], str] = {}
    for table_start, table_end in patcher._sheet_open_xml_blocks(xml, ("table:table",)):
        table = xml[table_start:table_end]
        open_end = table.find(">")
        name = (patcher._xml_attrs(table[: open_end + 1]) if open_end >= 0 else {}).get("table:name", "")
        row_number = 1
        for row_start, row_end in patcher._sheet_open_xml_blocks(table, ("table:table-row",)):
            row = table[row_start:row_end]
            row_repeat = patcher._repeat_count(row, "table:number-rows-repeated")
            flat: list[tuple[int, str]] = []
            column = 1
            for cell_start, cell_end in patcher._sheet_open_xml_blocks(
                row, ("table:table-cell", "table:covered-table-cell")
            ):
                cell = row[cell_start:cell_end]
                repeat = patcher._repeat_count(cell, "table:number-columns-repeated")
                base = patcher._P1_COL_REPEAT_WITH_WS_RE.sub("", cell)
                for offset in range(repeat):
                    flat.append((column + offset, base))
                column += repeat
            for row_offset in range(row_repeat):
                for col, base in flat:
                    if base.strip() in ("<table:table-cell/>", "<table:table-cell />"):
                        continue
                    found[(name, row_number + row_offset, col)] = base
            row_number += row_repeat
    return found


def _overlay_then_optimize(xlsx: bytes, fods: str) -> str:
    patcher._INDEX_MEMO.clear()
    return patcher.optimize_fods_streaming(patcher.overlay_sheet_xlsx_fods_p1(xlsx, fods))


def _trim_then_overlay_then_optimize(xlsx: bytes, fods: str) -> str:
    patcher._INDEX_MEMO.clear()
    trimmed = patcher.optimize_fods_streaming(fods)
    overlaid = patcher.overlay_sheet_xlsx_fods_p1(xlsx, trimmed)
    return patcher.optimize_fods_streaming(overlaid)


class TrimBeforeOverlayTests(unittest.TestCase):
    def test_flag_defaults_on_and_zero_restores_old_order(self):
        env = os.environ.copy()
        env.pop("VNO_XLSX_TRIM_BEFORE_OVERLAY", None)
        with patch.dict(os.environ, env, clear=True):
            self.assertTrue(patcher.xlsx_trim_before_overlay_enabled())
        with patch.dict(os.environ, {"VNO_XLSX_TRIM_BEFORE_OVERLAY": "0"}):
            self.assertFalse(patcher.xlsx_trim_before_overlay_enabled())
            self.assertFalse(patcher.should_trim_fods_before_overlay(_grid(200, 500)))

    def test_wide_style_tail_is_lan06_shape_not_a_dense_grid(self):
        original = patcher._TRIM_BEFORE_OVERLAY_MIN_CHARS
        patcher._TRIM_BEFORE_OVERLAY_MIN_CHARS = 1
        try:
            wide = _grid(200, 500)
            dense = _grid(21, 5000)
            self.assertGreaterEqual(wide.count(_CELL_OPEN), patcher._TRIM_BEFORE_OVERLAY_MIN_CELLS)
            self.assertTrue(patcher.fods_has_wide_style_tail(wide))
            self.assertTrue(patcher.should_trim_fods_before_overlay(wide))
            self.assertFalse(patcher.fods_has_wide_style_tail(dense))
            self.assertFalse(patcher.fods_has_wide_style_tail(_grid(4, 3)))
        finally:
            patcher._TRIM_BEFORE_OVERLAY_MIN_CHARS = original
        self.assertGreaterEqual(patcher._TRIM_BEFORE_OVERLAY_MIN_CHARS, 20 * 1024 * 1024)
        self.assertGreaterEqual(patcher._TRIM_BEFORE_OVERLAY_MIN_CELLS_PER_ROW, 50)

    def test_trim_first_matches_overlay_first_on_every_logical_cell(self):
        xlsx = _xlsx()
        fods = _fods()
        old = _logical_cells(_overlay_then_optimize(xlsx, fods))
        new = _logical_cells(_trim_then_overlay_then_optimize(xlsx, fods))
        self.assertTrue(old, "fixture phải còn ô sau khi đắp và cắt")
        self.assertEqual(old, new)
        # Cột J (10) nằm trong vùng giữ nên còn metadata. Cột GR (200) là đuôi bị cắt.
        self.assertIn(("Data", 1, 10), new)
        self.assertNotIn(("Data", 1, 100), new)
        self.assertIn("Hello", new[("Data", 1, 1)])

    def test_trim_first_shrinks_the_fods_the_overlay_sees(self):
        fods = _fods()
        trimmed = patcher.optimize_fods_streaming(fods)
        self.assertLess(trimmed.count("<table:table-cell"), fods.count("<table:table-cell"))
        self.assertLess(len(trimmed), len(fods))

    def test_open_path_calls_the_trim_gate(self):
        source = inspect.getsource(vn_main.VnOfficeApi._open_document_dialog_impl)
        self.assertIn("should_trim_fods_before_overlay", source)
        self.assertIn('phase="trim_before_overlay"', source)
        self.assertLess(
            source.index("should_trim_fods_before_overlay"),
            source.index('phase="native_overlay"'),
        )

    def test_sheet_shell_drops_cells_and_keeps_sibling_tags(self):
        xml = (
            "<worksheet><sheetData><row><c><v>1</v></c></row></sheetData>"
            '<pageMargins left="0.7" right="0.7" top="0.75" bottom="0.75"/>'
            '<drawing r:id="rId4"/>'
            "</worksheet>"
        )
        shell = patcher._strip_sheet_data_body(xml)
        self.assertNotIn("<c>", shell)
        self.assertIn("</sheetData>", shell)
        self.assertIn('<pageMargins left="0.7"', shell)
        self.assertEqual(
            patcher._drawing_rid_from_sheet_bytes(xml.encode("utf-8")),
            "rId4",
        )
        self.assertEqual(
            patcher._drawing_rid_from_sheet_bytes(shell.encode("utf-8")),
            "rId4",
        )

    def test_wide_xf_map_stamps_only_columns_the_row_still_has(self):
        # 5000 cột style trong xlsx, hàng FODS chỉ còn 3 ô. Đường nhanh phải
        # trùng đường duyệt đủ map: cột 100 không được đẻ thêm ô.
        row = (
            "<table:table-row>"
            '<table:table-cell table:style-name="ce1"/>'
            '<table:table-cell table:style-name="ce1"/>'
            '<table:table-cell table:style-name="ce1"/>'
            "</table:table-row>"
        )
        wide = {col: 5 for col in range(1, 5000)}
        wide[1] = 7
        wide[100] = 9
        stamped = patcher._p1_apply_metadata_row(row, {}, {}, wide, {})
        narrow = patcher._p1_apply_metadata_row(row, {}, {}, {1: 7, 2: 5, 3: 5}, {})
        self.assertEqual(stamped, narrow)
        self.assertIn('vno:xf="7"', stamped)
        self.assertNotIn('vno:xf="9"', stamped)


if __name__ == "__main__":
    unittest.main()
