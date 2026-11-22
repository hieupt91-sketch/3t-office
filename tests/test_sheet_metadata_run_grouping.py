"""Q86: gom cac cot lien tiep co metadata giong het nhau thanh mot o lap.

Loi that do duoc tren tep LAN that (lan01.xlsx): sheet 'Nguon le phi' co o rong
nhung mang chi so dinh dang cho ca 16383 cot. Ban cu dap metadata len TUNG cot
mot, lam chuoi FODS phinh tu 6,1 len 156,8 trieu ky tu, roi
optimize_fods_streaming cat bo gan het ngay sau do. Gom lai cho ket qua tuong
duong ve ngu nghia ODF ma khong dung chuoi rac.
"""

from __future__ import annotations

import re
import unittest

from adapters.libreoffice.common import ooxml_zip_patch as patcher

COL_REPEAT = re.compile(r'table:number-columns-repeated="(\d+)"')
# Xoa ca khoang trang dung truoc, de o sau khi bung khong con khoang trang doi.
COL_REPEAT_WITH_WS = re.compile(r'\s*table:number-columns-repeated="\d+"')


def cells_of(row_xml: str) -> list[str]:
    return [
        row_xml[start:end]
        for start, end in patcher._sheet_open_xml_blocks(
            row_xml, ("table:table-cell", "table:covered-table-cell")
        )
    ]


def expand(row_xml: str) -> list[str]:
    """Bung het number-columns-repeated -> danh sach o logic."""
    flat: list[str] = []
    for cell in cells_of(row_xml):
        match = COL_REPEAT.search(cell)
        repeat = int(match.group(1)) if match else 1
        flat.extend([COL_REPEAT_WITH_WS.sub("", cell)] * repeat)
    return flat


class MetadataRunGroupingTests(unittest.TestCase):
    def _row(self, repeat: int) -> str:
        return (
            "<table:table-row>"
            f'<table:table-cell table:number-columns-repeated="{repeat}"/>'
            "</table:table-row>"
        )

    def test_dong_nhat_gom_thanh_mot_o_lap(self):
        row = self._row(40)
        xf = {column: 7 for column in range(1, 41)}
        out = patcher._p1_apply_metadata_row(row, {}, {}, xf)
        self.assertEqual(1, len(cells_of(out)), "40 cot cung mot xf phai thanh MOT o")
        self.assertIn('table:number-columns-repeated="40"', out)
        self.assertIn('vno:xf="7"', out)

    def test_bung_ra_van_dung_tung_o(self):
        row = self._row(40)
        xf = {column: 7 for column in range(1, 41)}
        out = patcher._p1_apply_metadata_row(row, {}, {}, xf)
        flat = expand(out)
        self.assertEqual(40, len(flat))
        self.assertTrue(all('vno:xf="7"' in cell for cell in flat))

    def test_metadata_khac_nhau_thi_khong_gom(self):
        row = self._row(4)
        xf = {1: 1, 2: 1, 3: 2, 4: 2}
        out = patcher._p1_apply_metadata_row(row, {}, {}, xf)
        flat = expand(out)
        self.assertEqual(4, len(flat))
        self.assertEqual(
            ['vno:xf="1"', 'vno:xf="1"', 'vno:xf="2"', 'vno:xf="2"'],
            [re.search(r'vno:xf="\d+"', cell).group(0) for cell in flat],
        )
        self.assertEqual(2, len(cells_of(out)), "hai doan khac nhau -> hai o")

    def test_cot_khong_lien_tiep_thi_khong_gom(self):
        row = self._row(5)
        xf = {1: 3, 2: 3, 5: 3}
        out = patcher._p1_apply_metadata_row(row, {}, {}, xf)
        flat = expand(out)
        self.assertEqual(5, len(flat))
        stamped = [index for index, cell in enumerate(flat, 1) if "vno:xf" in cell]
        self.assertEqual([1, 2, 5], stamped)

    def test_doan_gom_khong_vuot_qua_nguong_cua_bo_toi_uu(self):
        # Doan dai hon max_style_only_col_repeat (64) se kich hoat nhanh "giu them"
        # trong optimize_fods_streaming va lam ket qua khac ban khong gom.
        self.assertLessEqual(
            patcher._P1_GROUP_METADATA_MAX_RUN, 64,
            "gioi han doan gom phai <= max_style_only_col_repeat mac dinh",
        )
        row = self._row(200)
        xf = {column: 5 for column in range(1, 201)}
        out = patcher._p1_apply_metadata_row(row, {}, {}, xf)
        repeats = [int(value) for value in COL_REPEAT.findall(out)]
        self.assertTrue(repeats, "phai co o lap")
        self.assertLessEqual(max(repeats), patcher._P1_GROUP_METADATA_MAX_RUN)
        self.assertEqual(200, len(expand(out)))

    def test_ket_qua_y_het_ban_khong_gom(self):
        row = self._row(300)
        formats = {column: "#,##0" for column in range(1, 51)}
        strings = {7: "x", 8: "x"}
        xf = {column: 9 for column in range(1, 301)}
        grouped = expand(patcher._p1_apply_metadata_row(row, formats, strings, xf))
        original = patcher._P1_GROUP_METADATA_RUNS
        try:
            patcher._P1_GROUP_METADATA_RUNS = False
            plain = expand(patcher._p1_apply_metadata_row(row, formats, strings, xf))
        finally:
            patcher._P1_GROUP_METADATA_RUNS = original
        self.assertEqual(300, len(plain))
        self.assertEqual(plain, grouped, "bung ra phai trung tung o voi ban cu")

    def test_tat_bang_bien_moi_truong_thi_quay_ve_ban_cu(self):
        row = self._row(10)
        xf = {column: 2 for column in range(1, 11)}
        original = patcher._P1_GROUP_METADATA_RUNS
        try:
            patcher._P1_GROUP_METADATA_RUNS = False
            out = patcher._p1_apply_metadata_row(row, {}, {}, xf)
        finally:
            patcher._P1_GROUP_METADATA_RUNS = original
        self.assertEqual(10, len(cells_of(out)), "tat gom -> 10 o rieng le nhu truoc")


if __name__ == "__main__":
    unittest.main()
