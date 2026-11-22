"""Ba bước "sửa theo tệp gốc" chỉ được chạm ĐÚNG những ô cần sửa — và ra y hệt bản cũ.

VÌ SAO CÓ BÀI NÀY
-----------------
`_restore_formula_results_and_missing_errors_step`, `_restore_literal_error_cells_step`
và `_restore_empty_string_cells_step` từng chạy `cell_re.sub(fix, out_xml)`: MỘT lần gọi
hàm Python cho MỖI ô của sheet đầu ra. Đo trên bảng tính khách lan14 (1.435.645 ô ở đầu
ra): `fix` bị gọi 1.435.645 lần và `_fix_cell` 1.260.188 lần, trong khi tập toạ độ đáng
quan tâm chỉ là 68.125 ô — 4,7%. Nay ba bước dùng `_OutputCellLocator`: một lượt dựng chỉ
mục hàng rồi mỗi toạ độ là một `str.find` chạy trong C.

Bài kiểm này chốt hai điều:
  1. **Giống byte**: cùng đầu vào, đường sửa đích danh và đường quét từng ô (bật lại bằng
     `VNO_CELL_SCAN_LEGACY=1`) phải cho `replacements` BẰNG NHAU — và cả hai phải thật sự
     sửa đúng (có khẳng định nội dung, để hai đường cùng sai không lọt).
  2. **Không nở theo số ô**: thời gian ba bước trên một sheet 60.000 ô mà chỉ 60 ô đáng
     quan tâm phải nằm trong một TỈ LỆ so với mốc chuẩn đo ngay trong bài (một lượt
     `re.finditer` quét cùng chuỗi đó), chứ không phải một số giây cứng.

Kèm theo là các cổng an toàn: thẻ ô viết hoa `<C`, toạ độ chữ thường, ô trong hàng không
theo thứ tự cột, và XML có thụt lề — mỗi cổng phải đưa về đường cũ, không được sai kết quả.
"""

from __future__ import annotations

import io
import os
import re
import sys
import time
import unittest
import zipfile
from unittest import mock

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "adapters", "libreoffice", "common"))

import ooxml_zip_patch as patcher  # noqa: E402

MAIN_NS = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
REL_NS = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
STYLES = (
    f'<styleSheet xmlns="{MAIN_NS}"><numFmts count="0"/>'
    '<fonts count="1"><font><sz val="11"/><name val="Calibri"/></font></fonts>'
    '<fills count="1"><fill><patternFill patternType="none"/></fill></fills>'
    '<borders count="1"><border/></borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyFont="1"/></cellXfs>'
    "</styleSheet>"
)
SST = (
    f'<sst xmlns="{MAIN_NS}" count="2" uniqueCount="2">'
    "<si><t/></si><si><t>x</t></si></sst>"
)


def _package(sheet_xml: str) -> bytes:
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w", zipfile.ZIP_DEFLATED) as package:
        package.writestr(
            "xl/workbook.xml",
            f'<workbook xmlns="{MAIN_NS}" xmlns:r="{REL_NS}">'
            '<sheets><sheet name="S" sheetId="1" r:id="rId1"/></sheets></workbook>',
        )
        package.writestr(
            "xl/_rels/workbook.xml.rels",
            f'<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            f'<Relationship Id="rId1" Type="{REL_NS}/worksheet" Target="worksheets/sheet1.xml"/>'
            "</Relationships>",
        )
        package.writestr("xl/worksheets/sheet1.xml", sheet_xml)
        package.writestr("xl/styles.xml", STYLES)
        package.writestr("xl/sharedStrings.xml", SST)
    return buffer.getvalue()


def _sheet(rows: str) -> str:
    return f'<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n<worksheet xmlns="{MAIN_NS}" xmlns:r="{REL_NS}"><sheetData>{rows}</sheetData></worksheet>'


# Tệp GỐC người dùng mở. A1 công thức có giá trị đã tính; A2 ô lỗi công thức mà
# LibreOffice sẽ làm mất; A3 lỗi thuần (không công thức); A4 công thức có TRUE;
# A5/A6 ô chuỗi rỗng (shared string số 0 là <si><t/></si>).
SOURCE_SHEET = _sheet(
    '<row r="1"><c r="A1" s="1"><f>SUM(B1:B2)</f><v>42</v></c><c r="B1"><v>1</v></c></row>'
    '<row r="2"><c r="A2" s="1" t="e"><f>NA()</f><v>#N/A</v></c></row>'
    '<row r="3"><c r="A3" t="e"><v>#N/A</v></c></row>'
    '<row r="4"><c r="A4"><f>IF(B1=TRUE,1,2)</f><v>1</v></c></row>'
    '<row r="5"><c r="A5" s="1" t="s"><v>0</v></c></row>'
    '<row r="6"><c r="A6" s="1" t="s"><v>0</v></c></row>'
)
# Tệp soffice vừa ghi: A1 mất giá trị đã tính, A2 mất hẳn, A3 thành công thức "=#N/A",
# A4 thành TRUE(), A5 chỉ còn style, A6 lại có giá trị (bước S13 phải để yên).
OUTPUT_SHEET = _sheet(
    '<row r="1"><c r="A1" s="1"><f>SUM(B1:B2)</f><v>0</v></c><c r="B1"><v>1</v></c></row>'
    '<row r="3"><c r="A3" s="1" t="e"><f>#N/A</f><v>#N/A</v></c></row>'
    '<row r="4"><c r="A4"><f>IF(B1=TRUE(),1,2)</f><v>1</v></c></row>'
    '<row r="5"><c r="A5" s="1"/></row>'
    '<row r="6"><c r="A6" s="1" t="s"><v>1</v></c></row>'
)

SHEET_ENTRY = "xl/worksheets/sheet1.xml"


def _run_steps(output_bytes: bytes, source_bytes: bytes) -> dict:
    """Ba bước, đúng thứ tự và đúng tham số như `postprocess_sheet_xlsx` gọi."""
    replacements: dict[str, str] = {}
    copier = patcher._SourceXfCopier(output_bytes, source_bytes)
    active = copier if copier.available else None
    patcher._restore_formula_results_and_missing_errors_step(output_bytes, source_bytes, replacements, active)
    patcher._restore_literal_error_cells_step(output_bytes, source_bytes, replacements)
    patcher._restore_empty_string_cells_step(output_bytes, source_bytes, replacements, active)
    return replacements


def _both_paths(output_bytes: bytes, source_bytes: bytes) -> tuple[dict, dict]:
    fast = _run_steps(output_bytes, source_bytes)
    with mock.patch.dict(os.environ, {"VNO_CELL_SCAN_LEGACY": "1"}):
        legacy = _run_steps(output_bytes, source_bytes)
    return fast, legacy


class OutputCellLocatorEquivalenceTests(unittest.TestCase):
    def setUp(self):
        self.source = _package(SOURCE_SHEET)
        self.output = _package(OUTPUT_SHEET)

    def test_targeted_scan_is_actually_used_for_this_sheet(self):
        locator = patcher._OutputCellLocator(OUTPUT_SHEET)
        self.assertTrue(locator.available, "cổng an toàn chặn sai → các khẳng định dưới sẽ vô nghĩa")
        self.assertEqual(
            [coord for coord, _span in locator.locate({"A1", "A3", "A4", "A5", "A6", "A2"})],
            ["A1", "A3", "A4", "A5", "A6"],
            "A2 không có trong đầu ra nên không được báo là tìm thấy",
        )

    def test_both_paths_give_the_same_bytes(self):
        fast, legacy = _both_paths(self.output, self.source)
        self.assertEqual(fast, legacy)

    def test_the_repairs_really_happen(self):
        # Để hai đường cùng sai không lọt qua bài kiểm.
        for name, replacements in zip(("đích danh", "quét cũ"), _both_paths(self.output, self.source)):
            sheet = replacements[SHEET_ENTRY]
            with self.subTest(duong=name):
                self.assertIn("<f>SUM(B1:B2)</f><v>42</v>", sheet, "A1 phải lấy lại giá trị đã tính của tệp gốc")
                self.assertRegex(sheet, r'<c r="A2"[^>]* t="e"><f>NA\(\)</f><v>#N/A</v></c>', "A2 bị mất phải được chèn lại")
                self.assertRegex(sheet, r'<c r="A3"[^>]*><v>#N/A</v></c>', "A3 là lỗi thuần, phải bỏ <f>")
                self.assertIn("<f>IF(B1=TRUE,1,2)</f>", sheet, "A4 phải lấy lại đúng chữ công thức của tệp gốc")
                self.assertRegex(sheet, r'<c r="A5"[^>]* t="s"><v>0</v></c>', "A5 phải thành ô chuỗi rỗng")
                self.assertIn('<c r="A6" s="1" t="s"><v>1</v></c>', sheet, "A6 đã có giá trị thì phải để yên")

    def test_a_row_missing_from_the_output_is_inserted_in_row_order(self):
        """Hàng 2 không có trong sheet đầu ra: ô lỗi A2 nằm trong một thẻ `<row>` MỚI, và thẻ
        đó phải đứng ĐÚNG chỗ (Excel đòi `<row>` tăng dần theo `r`). Trước vé P8 hàng mới bị
        nối vào cuối (1,3,4,5,6,2) và bài kiểm này ghim hành vi sai đó lại."""
        fast, legacy = _both_paths(self.output, self.source)
        order = re.findall(r'<row r="(\d+)"', fast[SHEET_ENTRY])
        self.assertEqual(order, re.findall(r'<row r="(\d+)"', legacy[SHEET_ENTRY]))
        self.assertEqual(order, ["1", "2", "3", "4", "5", "6"])


    def test_uppercase_cell_tags_fall_back_to_the_old_scan(self):
        locator = patcher._OutputCellLocator(OUTPUT_SHEET.replace('<c r="A1"', '<C r="A1"'))
        self.assertFalse(locator.available)

    def test_lowercase_coordinates_fall_back_but_the_xmlns_r_attribute_does_not(self):
        # `xmlns:r="http://…"` ở ngay thẻ <worksheet>: nếu cổng viết lỏng (`r="[a-z]`) thì
        # MỌI sheet đều bị đẩy về đường cũ và phần tăng tốc không bao giờ chạy.
        self.assertTrue(patcher._OutputCellLocator(OUTPUT_SHEET).available)
        self.assertFalse(patcher._OutputCellLocator(OUTPUT_SHEET.replace('r="A1"', 'r="a1"')).available)

    def test_cells_out_of_column_order_make_locate_give_up(self):
        jumbled = _sheet('<row r="1"><c r="B1"><v>1</v></c><c r="A1"><v>2</v></c></row>')
        locator = patcher._OutputCellLocator(jumbled)
        self.assertTrue(locator.available)
        self.assertIsNone(locator.locate({"A1", "B1"}))

    def test_pretty_printed_sheet_still_gives_the_same_bytes(self):
        pretty = OUTPUT_SHEET.replace("</c><c", "</c>\n      <c").replace("</row><row", "</row>\n    <row")
        fast, legacy = _both_paths(_package(pretty), self.source)
        self.assertEqual(fast, legacy)

    def test_a_cell_tag_inside_text_is_not_mistaken_for_a_cell(self):
        # Ô A7 chứa VĂN BẢN có đúng chuỗi `r="A9"`; không được nhận nó là ô A9.
        tricky = _sheet(
            '<row r="7"><c r="A7" t="inlineStr"><is><t>r="A9"</t></is></c></row>'
            '<row r="9"><c r="A9"><f>SUM(B1:B2)</f><v>7</v></c></row>'
        )
        locator = patcher._OutputCellLocator(tricky)
        self.assertTrue(locator.available)
        found = dict(locator.locate({"A9"}))
        self.assertIn("A9", found)
        tag_start = found["A9"][0]
        self.assertTrue(tricky.startswith('<c r="A9">', tag_start))


class StepsDoNotScaleWithCellCountTests(unittest.TestCase):
    """Ngưỡng là TỈ LỆ so với mốc chuẩn đo ngay trong bài, không phải số giây cứng."""

    # Số đo thật trên máy phát triển (Windows, Python 3.12) với sheet 160.000 ô: mốc
    # chuẩn 0,038 s; đường sửa đích danh 0,054 s (tỉ lệ 1,4); đường quét từng ô
    # (VNO_CELL_SCAN_LEGACY=1) 0,964 s (tỉ lệ 25,5). Ngưỡng 8 nằm giữa, còn dư ~6 lần cho
    # máy chậm mà vẫn bắt được kiểu "quét lại từng ô". Sàn giây phải thấp hơn 0,96 s,
    # nếu không nó sẽ che mất chính lỗi cần bắt.
    ROWS = 4000
    COLUMNS = 40
    MAX_RATIO = 8.0
    MIN_SECONDS = 0.5

    def _big_output(self) -> str:
        rows = []
        for row in range(1, self.ROWS + 1):
            cells = "".join(
                f'<c r="{patcher._column_name_from_index(column)}{row}" s="1"><v>{column}</v></c>'
                for column in range(1, self.COLUMNS + 1)
            )
            rows.append(f'<row r="{row}">{cells}</row>')
        return _sheet("".join(rows))

    def _small_source(self) -> str:
        # 60 ô công thức trong 60 hàng đầu — tập đáng quan tâm chỉ 0,1% số ô đầu ra.
        rows = "".join(
            f'<row r="{row}"><c r="A{row}" s="1"><f>SUM(B{row}:C{row})</f><v>{row}</v></c></row>'
            for row in range(1, 61)
        )
        return _sheet(rows)

    def test_three_steps_stay_near_one_scan_of_the_sheet(self):
        output_sheet = self._big_output()
        output_bytes = _package(output_sheet)
        source_bytes = _package(self._small_source())
        self.assertGreater(output_sheet.count("<c "), 150_000)

        started = time.perf_counter()
        cells = sum(1 for _ in re.finditer(r"<c\b[^>]*>", output_sheet))
        baseline = time.perf_counter() - started
        self.assertEqual(cells, self.ROWS * self.COLUMNS)

        started = time.perf_counter()
        replacements = _run_steps(output_bytes, source_bytes)
        elapsed = time.perf_counter() - started

        self.assertIn("<v>1</v>", replacements[SHEET_ENTRY])
        limit = max(baseline * self.MAX_RATIO, self.MIN_SECONDS)
        self.assertLess(
            elapsed,
            limit,
            f"ba bước mất {elapsed:.2f}s cho sheet {cells:,} ô mà chỉ 60 ô đáng quan tâm "
            f"(mốc chuẩn {baseline:.3f}s, tỉ lệ {elapsed / baseline:.1f} so với ngưỡng "
            f"{self.MAX_RATIO:.0f}) — có bước đang quét lại từng ô của sheet đầu ra thay vì "
            f"chỉ chạm các toạ độ cần sửa; hãy kiểm `_OutputCellLocator`.",
        )



class InsertOrReplaceRowOrderTests(unittest.TestCase):
    """Vé P8: `_insert_or_replace_cells` giữ `<row>` tăng dần khi phải tạo hàng mới."""

    @staticmethod
    def _rows(xml):
        return [int(n) for n in re.findall(r'<row r="(\d+)"', xml)]

    @staticmethod
    def _run(sheet_data, coords):
        xml = f'<worksheet><sheetData>{sheet_data}</sheetData></worksheet>' if sheet_data is not None \
            else '<worksheet><sheetData/></worksheet>'
        return patcher._insert_or_replace_cells(xml, {c: f'<c r="{c}"><v>9</v></c>' for c in coords})

    def test_new_row_before_all_existing_rows(self):
        out = self._run('<row r="3"><c r="A3"><v>1</v></c></row><row r="5"><c r="A5"><v>1</v></c></row>', ["B1"])
        self.assertEqual(self._rows(out), [1, 3, 5])

    def test_new_rows_in_the_middle_and_at_the_end(self):
        out = self._run('<row r="1"><c r="A1"><v>1</v></c></row><row r="4"><c r="A4"><v>1</v></c></row>',
                        ["C3", "A2", "B9", "A7"])
        self.assertEqual(self._rows(out), [1, 2, 3, 4, 7, 9])
        self.assertIn('<row r="1"><c r="A1"><v>1</v></c></row>', out, "hàng có sẵn giữ nguyên byte")

    def test_existing_row_gets_cell_and_new_row_is_ordered(self):
        out = self._run('<row r="2"><c r="B2"><v>1</v></c></row>', ["A2", "A1"])
        self.assertEqual(self._rows(out), [1, 2])
        self.assertIn('<row r="2"><c r="A2"><v>9</v></c><c r="B2"><v>1</v></c></row>', out)

    def test_empty_self_closing_sheet_data(self):
        out = self._run(None, ["B3", "A1"])
        self.assertEqual(self._rows(out), [1, 3])
        self.assertIn('<sheetData><row r="1">', out)

    def test_whitespace_between_rows_is_kept(self):
        out = self._run('\n  <row r="1"><c r="A1"><v>1</v></c></row>\n  <row r="3"><c r="A3"><v>1</v></c></row>\n', ["A2"])
        self.assertEqual(self._rows(out), [1, 2, 3])
        self.assertIn('</row>\n  <row r="2">', out)


if __name__ == "__main__":
    unittest.main()
