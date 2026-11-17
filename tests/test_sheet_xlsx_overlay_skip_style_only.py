"""S6: bỏ duyệt ô XLSX chỉ-có-định-dạng ngoài cột nội dung cuối.

Bất biến: bung number-columns-repeated / number-rows-repeated rồi so từng ô logic
của overlay khi cờ bật và khi VNO_XLSX_OVERLAY_SKIP_STYLE_ONLY=0. Cờ mặc định bật.
"""

from __future__ import annotations

import io
import os
import unittest
import zipfile
from unittest.mock import patch

from adapters.libreoffice.common import ooxml_zip_patch as patcher


def _col_name(index: int) -> str:
    name = ""
    while index:
        index, remainder = divmod(index - 1, 26)
        name = chr(65 + remainder) + name
    return name


def _xlsx(
    cells: str,
    *,
    dimension: str | None = "A1:XFD1",
    styles: str | None = None,
    extra_rows: str = "",
) -> bytes:
    dim = f'<dimension ref="{dimension}"/>' if dimension else ""
    sheet = (
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        f"{dim}<sheetData><row r=\"1\">{cells}</row>{extra_rows}</sheetData></worksheet>"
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
        "xl/styles.xml": styles
        or (
            '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            '<cellXfs count="3"><xf numFmtId="0"/><xf numFmtId="0" applyAlignment="1">'
            '<alignment horizontal="center"/></xf>'
            '<xf numFmtId="1"/></cellXfs></styleSheet>'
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


def _fods(cell_count: int = 180) -> str:
    tail = '<table:table-cell table:style-name="ce1"/>' * cell_count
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
    found: dict[tuple[str, int, int], str] = {}
    for table_start, table_end in patcher._sheet_open_xml_blocks(xml, ("table:table",)):
        table = xml[table_start:table_end]
        open_end = table.find(">")
        name = (patcher._xml_attrs(table[: open_end + 1]) if open_end >= 0 else {}).get(
            "table:name", ""
        )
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


def _overlay(xlsx: bytes, fods: str) -> str:
    patcher._INDEX_MEMO.clear()
    return patcher.optimize_fods_streaming(patcher.overlay_sheet_xlsx_fods_p1(xlsx, fods))


def _xf_map(xlsx: bytes) -> dict[tuple[int, int], int]:
    patcher._INDEX_MEMO.clear()
    _formats, _strings, xfs = patcher._xlsx_cells_with_metadata_p1(
        xlsx, include_xf=True, parallel=False
    )
    return xfs.get("Data") or {}


_WIDE_CELLS = (
    '<c r="A1" s="1" t="inlineStr"><is><t>Hello</t></is></c>'
    '<c r="J1" s="1"/>'
    f'<c r="{_col_name(50)}1" s="1"/>'
    '<c r="CV1" s="1"/>'
)


class SkipStyleOnlyOverlayTests(unittest.TestCase):
    def test_flag_defaults_on_and_zero_restores_full_walk(self):
        env = os.environ.copy()
        env.pop("VNO_XLSX_OVERLAY_SKIP_STYLE_ONLY", None)
        with patch.dict(os.environ, env, clear=True):
            self.assertTrue(patcher.xlsx_overlay_skip_style_only_enabled())
        with patch.dict(os.environ, {"VNO_XLSX_OVERLAY_SKIP_STYLE_ONLY": "0"}):
            self.assertFalse(patcher.xlsx_overlay_skip_style_only_enabled())
            xml = (
                '<worksheet><dimension ref="A1:XFD1"/><sheetData>'
                '<row r="1"><c r="A1" t="inlineStr"><is><t>x</t></is></c>'
                '<c r="CV1" s="1"/></row></sheetData></worksheet>'
            )
            self.assertIsNone(patcher._xlsx_style_only_clip_column(xml))

    def test_last_content_column_ignores_self_closing_and_empty_body(self):
        xml = (
            "<worksheet><sheetData><row r=\"1\">"
            '<c r="A1" s="1" t="inlineStr"><is><t>Hello</t></is></c>'
            '<c r="J1" s="1"/>'
            '<c r="K1" s="1"></c>'
            '<c r="CV1" s="1"/>'
            "</row></sheetData></worksheet>"
        )
        last, fallback = patcher._xlsx_last_content_column(xml)
        self.assertEqual(last, 1)
        self.assertFalse(fallback)

    def test_wide_dimension_clips_style_only_beyond_keep_window(self):
        xlsx = _xlsx(_WIDE_CELLS, dimension="A1:XFD1")
        with patch.dict(os.environ, {"VNO_XLSX_OVERLAY_SKIP_STYLE_ONLY": "1"}):
            xfs = _xf_map(xlsx)
        self.assertEqual(xfs[(1, 1)], 1)
        self.assertEqual(xfs[(1, 10)], 1)
        self.assertEqual(xfs[(1, 50)], 1)
        self.assertNotIn((1, 100), xfs)

    def test_content_cell_at_high_column_is_kept(self):
        cells = (
            '<c r="A1" s="1" t="inlineStr"><is><t>Hello</t></is></c>'
            '<c r="CV1" s="2" t="inlineStr"><is><t>Far</t></is></c>'
            '<c r="CW1" s="1"/>'
        )
        xlsx = _xlsx(cells, dimension="A1:XFD1")
        with patch.dict(os.environ, {"VNO_XLSX_OVERLAY_SKIP_STYLE_ONLY": "1"}):
            xfs = _xf_map(xlsx)
        self.assertEqual(xfs[(1, 100)], 2)
        self.assertNotIn((1, 101), xfs)

    def test_missing_r_on_content_cell_falls_back_to_full_walk(self):
        xml = (
            '<worksheet><dimension ref="A1:XFD1"/><sheetData><row r="1">'
            '<c t="inlineStr"><is><t>Hello</t></is></c>'
            '<c r="CV1" s="1"/>'
            "</row></sheetData></worksheet>"
        )
        last, fallback = patcher._xlsx_last_content_column(xml)
        self.assertTrue(fallback)
        self.assertIsNone(patcher._xlsx_style_only_clip_column(xml))
        xlsx = _xlsx(
            '<c t="inlineStr"><is><t>Hello</t></is></c><c r="CV1" s="1"/>',
            dimension="A1:XFD1",
        )
        with patch.dict(os.environ, {"VNO_XLSX_OVERLAY_SKIP_STYLE_ONLY": "1"}):
            xfs = _xf_map(xlsx)
        self.assertIn((1, 100), xfs)

    def test_no_dimension_keeps_far_style_only_cells(self):
        xlsx = _xlsx(_WIDE_CELLS, dimension=None)
        with patch.dict(os.environ, {"VNO_XLSX_OVERLAY_SKIP_STYLE_ONLY": "1"}):
            xfs = _xf_map(xlsx)
        self.assertIn((1, 100), xfs)

    def test_narrow_dimension_does_not_clip(self):
        xlsx = _xlsx(_WIDE_CELLS, dimension="A1:AX1")
        with patch.dict(os.environ, {"VNO_XLSX_OVERLAY_SKIP_STYLE_ONLY": "1"}):
            xfs = _xf_map(xlsx)
        self.assertIn((1, 100), xfs)

    def test_second_row_content_survives_first_row_style_tail(self):
        tail = "".join(f'<c r="{_col_name(col)}1" s="1"/>' for col in range(2, 120))
        xlsx = _xlsx(
            f'<c r="A1" s="1" t="inlineStr"><is><t>Hello</t></is></c>{tail}',
            dimension="A1:XFD2",
            extra_rows=(
                '<row r="2"><c r="A2" s="2" t="inlineStr"><is><t>Row2</t></is></c></row>'
            ),
        )
        with patch.dict(os.environ, {"VNO_XLSX_OVERLAY_SKIP_STYLE_ONLY": "1"}):
            xfs = _xf_map(xlsx)
        self.assertEqual(xfs[(1, 1)], 1)
        self.assertNotIn((1, 100), xfs)
        self.assertEqual(xfs[(2, 1)], 2)

    def test_iterator_jumps_style_only_tail(self):
        xml = (
            "<row r=\"1\">"
            '<c r="A1" t="inlineStr"><is><t>x</t></is></c>'
            + "".join(f'<c r="{_col_name(col)}1" s="1"/>' for col in range(2, 120))
            + "</row>"
        )
        kept = []
        for attrs, _start, _end in patcher._iter_xlsx_cell_spans_p1(xml, clip_col=64):
            col = patcher._p1_cell_r_column(attrs)
            kept.append(col)
        self.assertEqual(kept[0], 1)
        self.assertEqual(max(kept), 64)
        self.assertNotIn(100, kept)

    def test_overlay_matches_full_walk_on_every_logical_cell(self):
        xlsx = _xlsx(_WIDE_CELLS, dimension="A1:XFD1")
        fods = _fods()
        with patch.dict(os.environ, {"VNO_XLSX_OVERLAY_SKIP_STYLE_ONLY": "0"}):
            old = _logical_cells(_overlay(xlsx, fods))
        with patch.dict(os.environ, {"VNO_XLSX_OVERLAY_SKIP_STYLE_ONLY": "1"}):
            patcher._INDEX_MEMO.clear()
            stamped = patcher.overlay_sheet_xlsx_fods_p1(xlsx, fods)
            new = _logical_cells(patcher.optimize_fods_streaming(stamped))
        self.assertTrue(old, "fixture phải còn ô sau khi đắp và cắt")
        self.assertEqual(old, new)
        self.assertIn(("Data", 1, 1), new)
        self.assertIn(("Data", 1, 10), new)
        self.assertIn(("Data", 1, 50), new)
        self.assertNotIn(("Data", 1, 100), new)
        self.assertIn("Hello", new[("Data", 1, 1)])
        # optimize gộp ô style nên có thể bỏ vno:xf; overlay trước cắt phải còn xf trong cửa sổ giữ.
        before = _logical_cells(stamped)
        self.assertIn('vno:xf="1"', before[("Data", 1, 50)])
        self.assertIn('vno:xf="1"', before[("Data", 1, 10)])
        self.assertIn(("Data", 1, 100), before)
        self.assertNotIn("vno:xf", before[("Data", 1, 100)])

    def test_keep_window_matches_fods_optimize_default(self):
        self.assertEqual(
            patcher._XLSX_OVERLAY_STYLE_ONLY_KEEP_COLS,
            64,
        )
        xml = (
            '<worksheet><dimension ref="A1:XFD1"/><sheetData><row r="1">'
            '<c r="A1" t="inlineStr"><is><t>x</t></is></c>'
            "</row></sheetData></worksheet>"
        )
        with patch.dict(os.environ, {"VNO_XLSX_OVERLAY_SKIP_STYLE_ONLY": "1"}):
            self.assertEqual(patcher._xlsx_style_only_clip_column(xml), 64)

    def test_layout_ignores_style_only_font_beyond_keep_window(self):
        styles = (
            '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            "<fonts count=\"2\">"
            "<font><sz val=\"11\"/><name val=\"Calibri\"/></font>"
            "<font><sz val=\"23\"/><name val=\"Times New Roman\"/></font>"
            "</fonts>"
            "<cellXfs count=\"2\">"
            '<xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>'
            '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" applyFont="1"/>'
            "</cellXfs></styleSheet>"
        )
        far = _xlsx(
            '<c r="A1" s="0" t="inlineStr"><is><t>x</t></is></c>'
            '<c r="CV1" s="1"/>',
            dimension="A1:XFD1",
            styles=styles,
        )
        near = _xlsx(
            '<c r="A1" s="0" t="inlineStr"><is><t>x</t></is></c>',
            dimension="A1:XFD1",
            styles=styles,
        )
        with patch.dict(os.environ, {"VNO_XLSX_OVERLAY_SKIP_STYLE_ONLY": "1"}):
            patcher._INDEX_MEMO.clear()
            clipped = patcher._compute_xlsx_sheet_layouts(far)
            patcher._INDEX_MEMO.clear()
            baseline = patcher._compute_xlsx_sheet_layouts(near)
        self.assertEqual(
            clipped["Data"]["rows"].get("1"),
            baseline["Data"]["rows"].get("1"),
            "font cao ở cột 100 không được đẩy cao hàng khi đã cắt đuôi",
        )
        with patch.dict(os.environ, {"VNO_XLSX_OVERLAY_SKIP_STYLE_ONLY": "0"}):
            patcher._INDEX_MEMO.clear()
            full = patcher._compute_xlsx_sheet_layouts(far)
        self.assertGreater(
            full["Data"]["rows"]["1"],
            clipped["Data"]["rows"]["1"],
            "đường đầy đủ phải còn thấy font cao ở cột 100",
        )


class HangLonThuTuCot(unittest.TestCase):
    """Hàng ghi LỘN THỨ TỰ cột: ô cột lớn đứng trước ô nội dung cột nhỏ.

    Bản cắt nhảy thẳng tới `</row>` khi gặp ô vượt cột cắt. Nếu hàng lộn thứ tự
    thì phần còn lại của hàng bị bỏ và ô nội dung phía sau MẤT. Excel luôn ghi
    tăng dần nên tệp Excel không chạm phải, nhưng POI / PHPExcel / xuất từ
    Google Sheets thì không bảo đảm. Lỗi này đã xảy ra thật và bộ test đầu
    không bắt được, nên giữ bài canh ở đây.
    """

    SHEET = (
        '<worksheet><dimension ref="A1:BZ1"/><sheetData>'
        '<row r="1"><c r="A1"><v>1</v></c><c r="BZ1" s="7"/><c r="C1"><v>99</v></c></row>'
        "</sheetData></worksheet>"
    )

    def _o_noi_dung(self, clip_col):
        return [
            attrs
            for attrs, body in patcher._iter_xlsx_cell_parts_p1(self.SHEET, clip_col=clip_col)
            if "<v>" in body
        ]

    def test_o_noi_dung_sau_o_vuot_cot_khong_bi_mat(self):
        clip = patcher._xlsx_style_only_clip_column(self.SHEET)
        self.assertIsNotNone(clip, "dimension BZ rộng hơn 64 nên phải có cột cắt")
        self.assertEqual(
            self._o_noi_dung(clip),
            self._o_noi_dung(None),
            "ô nội dung đứng sau ô chỉ-có-định-dạng vượt cột cắt bị mất",
        )

    def test_hang_lon_thu_tu_khong_bi_cat_than_hang(self):
        body = '<c r="A1"><v>1</v></c><c r="BZ1" s="7"/><c r="C1"><v>99</v></c>'
        self.assertEqual(
            patcher._xlsx_clip_row_body_style_only_tail(body, 64),
            body,
            "hàng lộn thứ tự phải trả nguyên, cắt ở đây là mất ô C1",
        )

    def test_hang_tang_dan_van_duoc_cat(self):
        """Canh ngược: bài trên không được làm mất phần lãi tốc độ."""
        tail = "".join('<c r="%s1" s="7"/>' % _col_name(c) for c in range(70, 80))
        body = '<c r="A1"><v>1</v></c>' + tail
        self.assertEqual(
            patcher._xlsx_clip_row_body_style_only_tail(body, 64),
            '<c r="A1"><v>1</v></c>',
            "hàng tăng dần vẫn phải cắt hết đuôi chỉ-có-định-dạng",
        )


if __name__ == "__main__":
    unittest.main()
