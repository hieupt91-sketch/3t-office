"""Q86b: bo trung o khi tinh chieu cao hang (_compute_xlsx_sheet_layouts).

Do tren tep LAN that (lan01.xlsx, sheet 'Nguon le phi'): vung o rong nhung mang
chi so dinh dang trai het 16383 cot sinh ra 2.738.367 o. Chieu cao hang
(_excel_row_height_from_cells) chi la phep max tren danh sach `explicit`, nen hai
o co cung (xf, descent cot) dong gop y het nhau -> bo trung ngay trong vong quet.
Ket qua phai KHONG DOI; day la cac bat bien giu dieu do.

Them: `explicit_cols` nay theo doi theo TEN cot va chi cho cac doan `<col style>`
ngan (< 64 cot) - doan duy nhat ma no duoc dung den.
"""

from __future__ import annotations

import io
import unittest
import zipfile

import main

patcher = main._ooxml_zip_patch()

WORKBOOK_XML = (
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"'
    ' xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
    '<sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets></workbook>'
)

WORKBOOK_RELS_XML = (
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/'
    'relationships/worksheet" Target="worksheets/sheet1.xml"/></Relationships>'
)

# fonts: 0 Calibri 11 (Normal), 1 Times New Roman 23 (cao), 2 Times New Roman 10
# cellXfs: 0 Normal, 1 TNR23, 2 TNR10, 3 TNR10 boc chu
STYLES_XML = (
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    "<fonts count=\"3\">"
    "<font><sz val=\"11\"/><name val=\"Calibri\"/></font>"
    "<font><sz val=\"23\"/><name val=\"Times New Roman\"/></font>"
    "<font><sz val=\"10\"/><name val=\"Times New Roman\"/></font>"
    "</fonts>"
    "<cellXfs count=\"4\">"
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>'
    '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" applyFont="1"/>'
    '<xf numFmtId="0" fontId="2" fillId="0" borderId="0" applyFont="1"/>'
    '<xf numFmtId="0" fontId="2" fillId="0" borderId="0" applyFont="1" applyAlignment="1">'
    '<alignment wrapText="1"/></xf>'
    "</cellXfs></styleSheet>"
)


def _name(index: int) -> str:
    return patcher._column_name_from_index(index)


def _make_xlsx(sheet_xml: str) -> bytes:
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        archive.writestr("xl/workbook.xml", WORKBOOK_XML.encode("utf-8"))
        archive.writestr("xl/_rels/workbook.xml.rels", WORKBOOK_RELS_XML.encode("utf-8"))
        archive.writestr("xl/worksheets/sheet1.xml", sheet_xml.encode("utf-8"))
        archive.writestr("xl/styles.xml", STYLES_XML.encode("utf-8"))
    return buf.getvalue()


def _sheet(cols_xml: str, rows_xml: str, merges_xml: str = "") -> str:
    return (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<sheetFormatPr defaultRowHeight="15"/>'
        f"<cols>{cols_xml}</cols><sheetData>{rows_xml}</sheetData>{merges_xml}</worksheet>"
    )


def _wide_row(row: int, first: int, last: int, style: int) -> str:
    cells = "".join(
        f'<c r="{_name(col)}{row}" s="{style}"/>' for col in range(first, last + 1)
    )
    return f'<row r="{row}">{cells}</row>'


def _layouts(xlsx: bytes, dedupe: bool) -> dict:
    truoc = patcher._XLSX_DEDUPE_ROW_EXTENTS
    try:
        patcher._XLSX_DEDUPE_ROW_EXTENTS = dedupe
        return patcher._compute_xlsx_sheet_layouts(xlsx)
    finally:
        patcher._XLSX_DEDUPE_ROW_EXTENTS = truoc


def _both(xlsx: bytes) -> tuple[dict, dict]:
    return _layouts(xlsx, False), _layouts(xlsx, True)


class ColumnNameTests(unittest.TestCase):
    def test_ten_cot_khop_voi_chi_so(self):
        self.assertEqual("A", _name(1))
        self.assertEqual("Z", _name(26))
        self.assertEqual("AA", _name(27))
        self.assertEqual("XFD", _name(16384))

    def test_doi_qua_lai_khong_mat_mat(self):
        for index in list(range(1, 300)) + [702, 703, 16383, 16384]:
            self.assertEqual(index, patcher._column_index(_name(index)), f"cot {index}")


class RowHeightDedupeTests(unittest.TestCase):
    """Bo trung KHONG duoc doi ket qua, du hang co bao nhieu o trung lap."""

    LONG_COLS = (
        '<col min="1" max="3" width="10" style="1"/>'
        '<col min="4" max="16384" width="9" style="2"/>'
    )

    def test_hang_nhieu_nghin_o_cung_style(self):
        rows = _wide_row(1, 1, 2000, 2) + _wide_row(2, 1, 2000, 1)
        xlsx = _make_xlsx(_sheet(self.LONG_COLS, rows))
        cu, moi = _both(xlsx)
        self.assertEqual(cu, moi)
        self.assertTrue(cu["Sheet1"]["rows"], "phai tinh ra chieu cao hang")

    def test_nhieu_style_khac_nhau_trong_mot_hang(self):
        cells = "".join(
            f'<c r="{_name(col)}1" s="{col % 3}"/>' for col in range(1, 900)
        )
        xlsx = _make_xlsx(_sheet(self.LONG_COLS, f'<row r="1">{cells}</row>'))
        cu, moi = _both(xlsx)
        self.assertEqual(cu, moi)

    def test_o_gop_nhieu_hang_van_bi_bo_qua(self):
        # A1:A2 gop nhieu hang mang font cao -> Excel KHONG nang hang 1 theo o do.
        rows = (
            '<row r="1"><c r="A1" s="1"/>' + "".join(
                f'<c r="{_name(col)}1" s="2"/>' for col in range(2, 400)
            ) + "</row>"
            + '<row r="2"><c r="A2" s="2"/></row>'
        )
        merges = '<mergeCells count="1"><mergeCell ref="A1:A2"/></mergeCells>'
        xlsx = _make_xlsx(_sheet(self.LONG_COLS, rows, merges))
        cu, moi = _both(xlsx)
        self.assertEqual(cu, moi)
        khong_gop = _make_xlsx(_sheet(self.LONG_COLS, rows))
        self.assertNotEqual(
            cu["Sheet1"]["rows"].get("1"),
            _layouts(khong_gop, True)["Sheet1"]["rows"].get("1"),
            "o gop nhieu hang phai lam hang 1 thap hon",
        )

    def test_hang_customFormat(self):
        # customFormat -> cell_reference la hang so cua ca hang; khoa bo trung chi con xf.
        rows = (
            '<row r="1" s="1" customFormat="1">'
            + "".join(f'<c r="{_name(col)}1" s="2"/>' for col in range(1, 500))
            + "</row>"
        )
        xlsx = _make_xlsx(_sheet(self.LONG_COLS, rows))
        cu, moi = _both(xlsx)
        self.assertEqual(cu, moi)

    def test_descent_cot_phai_nam_trong_khoa_bo_trung(self):
        # Doan `<col style>` font CAO nam o GIUA hang: o cot 100-102 dong gop nhieu hon o
        # cot 1 du cung mot xf, vi `cell_reference` lay descent style cot cua chinh cot do.
        # Neu khoa bo trung chi co xf thi o cot 100 bi loai -> hang thap di.
        cols = (
            '<col min="1" max="99" width="9" style="2"/>'
            '<col min="100" max="102" width="9" style="1"/>'
            '<col min="103" max="16384" width="9" style="2"/>'
        )
        rows = _wide_row(1, 1, 200, 2)
        xlsx = _make_xlsx(_sheet(cols, rows))
        cu, moi = _both(xlsx)
        self.assertEqual(cu, moi)
        # Khong co doan font cao o giua -> hang phai THAP hon; neu bang nhau thi phep
        # bo trung da nuot mat dong gop cua cot 100-102.
        phang = _make_xlsx(_sheet('<col min="1" max="16384" width="9" style="2"/>', rows))
        self.assertGreater(
            moi["Sheet1"]["rows"]["1"],
            _layouts(phang, True)["Sheet1"]["rows"]["1"],
            "descent style cot phai con trong khoa bo trung",
        )

    def test_o_boc_chu_khong_bi_gop_nham(self):
        rows = (
            '<row r="1">'
            '<c r="A1" s="3" t="inlineStr"><is><t>mot chuoi du dai de phai xuong dong</t></is></c>'
            + "".join(f'<c r="{_name(col)}1" s="3"/>' for col in range(2, 300))
            + "</row>"
        )
        xlsx = _make_xlsx(_sheet(self.LONG_COLS, rows))
        cu, moi = _both(xlsx)
        self.assertEqual(cu, moi)


class ShortColumnSpanTests(unittest.TestCase):
    """`<col style>` ngan da co du o tuong minh thi font cua no KHONG tinh la o ngam."""

    COLS = (
        '<col min="1" max="3" width="10" style="1"/>'
        '<col min="4" max="16384" width="9" style="2"/>'
    )

    def _cao(self, so_o_tuong_minh: int) -> float:
        cells = "".join(
            f'<c r="{_name(col)}1" s="2"/>' for col in range(1, so_o_tuong_minh + 1)
        )
        xlsx = _make_xlsx(_sheet(self.COLS, f'<row r="1">{cells}</row>'))
        cu, moi = _both(xlsx)
        self.assertEqual(cu, moi, "bo trung khong duoc doi ket qua")
        return moi["Sheet1"]["rows"]["1"]

    def test_che_du_doan_ngan_thi_hang_thap_hon(self):
        chua_che = self._cao(2)   # cot C con trong -> font TNR 23 cua doan tinh la o ngam
        da_che = self._cao(3)     # A,B,C deu co o -> bo font TNR 23
        self.assertGreater(chua_che, da_che)

    def test_doan_DAI_du_che_het_van_phai_tinh_la_o_ngam(self):
        # Quy tac cu: chi doan NGAN (< 64 cot) moi duoc bo khi da co du o tuong minh.
        # Doan 1..70 dai 70 cot -> du ca 70 cot deu co o, font TNR 23 cua no VAN tinh.
        cols = (
            '<col min="1" max="70" width="9" style="1"/>'
            '<col min="71" max="16384" width="9" style="2"/>'
        )
        xlsx = _make_xlsx(_sheet(cols, _wide_row(1, 1, 70, 2)))
        cu, moi = _both(xlsx)
        self.assertEqual(cu, moi)
        # Cung tinh huong nhung doan dau chi 60 cot (NGAN) va cung duoc che het: luc nay
        # font TNR 23 PHAI bi bo -> hang thap hon. Neu ma coi moi doan deu ngan thi hai
        # ket qua bang nhau va phep so sanh nay hong.
        cols_ngan = (
            '<col min="1" max="60" width="9" style="1"/>'
            '<col min="61" max="16384" width="9" style="2"/>'
        )
        ngan = _layouts(_make_xlsx(_sheet(cols_ngan, _wide_row(1, 1, 60, 2))), True)
        self.assertGreater(
            moi["Sheet1"]["rows"]["1"],
            ngan["Sheet1"]["rows"]["1"],
            "doan `<col style>` dai khong duoc bo du da co du o tuong minh",
        )

    def test_khong_co_doan_ngan_thi_khong_can_theo_doi_cot(self):
        cols = '<col min="1" max="16384" width="9" style="2"/>'
        rows = _wide_row(1, 1, 1500, 2)
        xlsx = _make_xlsx(_sheet(cols, rows))
        cu, moi = _both(xlsx)
        self.assertEqual(cu, moi)


if __name__ == "__main__":
    unittest.main()
