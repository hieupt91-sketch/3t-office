"""Đường lưu LibreOffice: kết quả công thức đã tính lại và phông Normal của tệp gốc."""
import importlib.util
import io
from pathlib import Path
import re
import unittest
import zipfile

PATH = Path(__file__).parents[1] / "adapters/libreoffice/common/ooxml_zip_patch.py"
SPEC = importlib.util.spec_from_file_location("sheet_save_recalculated", PATH)
patcher = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(patcher)

REL = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet"


def package(cells, sheet_name="Data", styles=None):
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w") as z:
        z.writestr("xl/workbook.xml", f'<workbook><sheets><sheet name="{sheet_name}" sheetId="1" r:id="rId1"/></sheets></workbook>')
        z.writestr("xl/_rels/workbook.xml.rels", f'<Relationships><Relationship Id="rId1" Type="{REL}" Target="worksheets/sheet1.xml"/></Relationships>')
        z.writestr("xl/worksheets/sheet1.xml", f'<worksheet><sheetData><row r="1">{cells}</row></sheetData></worksheet>')
        if styles:
            z.writestr("xl/styles.xml", styles)
    return out.getvalue()


def fods(cells, sheet_name="Data"):
    return (f'<office:document><office:body><office:spreadsheet><table:table table:name="{sheet_name}">'
            f"<table:table-row>{cells}</table:table-row></table:table></office:spreadsheet></office:body></office:document>")


def number(value, formula="=X1*2"):
    return (f'<table:table-cell office:value-type="float" office:value="{value}" table:formula="of:{formula}" '
            f'vno:formula="{formula}"><text:p>{value}</text:p></table:table-cell>')


class RecalculatedResultTests(unittest.TestCase):
    def saved(self, source, output, grid, sheet_name="Data"):
        replacements = {}
        patcher._restore_formula_results_and_missing_errors_step(
            package(output, sheet_name), package(source, sheet_name), replacements, None, grid)
        xml = replacements["xl/worksheets/sheet1.xml"]
        return re.findall(r"<v>([^<]*)</v>", xml)

    def test_result_changed_by_an_edited_input_is_kept(self):
        cell = '<c r="B1"><f>A1*2</f><v>{}</v></c>'
        self.assertEqual(self.saved(cell.format(20), cell.format(154), fods("<table:table-cell/>" + number(154))), ["154"])

    def test_result_still_shown_by_the_grid_comes_from_the_source(self):
        cell = '<c r="A1"><f>RATE(1,2,3)</f><v>{}</v></c>'
        self.assertEqual(self.saved(cell.format(10), cell.format(11), fods(number(10.0))), ["10"])

    def test_repeated_columns_and_encoded_sheet_name(self):
        cell = '<c r="D1"><f>A1*2</f><v>{}</v></c>'
        grid = fods('<table:table-cell table:number-columns-repeated="3"/>' + number(8), "A &amp; B")
        self.assertEqual(self.saved(cell.format(4), cell.format(8), grid, "A &amp; B"), ["8"])

    def test_function_nobody_can_compute_keeps_the_excel_result(self):
        cell = '<c r="A1"{}><f>MYADDIN(1)</f><v>{}</v></c>'
        grid = fods('<table:table-cell office:value-type="string" table:formula="of:=MYADDIN(1)" vno:formula="=MYADDIN(1)">'
                    "<text:p>#NAME?</text:p></table:table-cell>")
        self.assertEqual(self.saved(cell.format("", 42), cell.format(' t="e"', "#NAME?"), grid), ["42"])

    def test_restored_value_brings_its_own_type(self):
        cell = '<c r="A1" s="3"{}><f>MYADDIN(1)</f><v>{}</v></c>'
        for source_type, value, expected in (("", "28", '<c r="A1" s="3">'), (' t="b"', "1", '<c r="A1" s="3" t="b">')):
            replacements = {}
            patcher._restore_formula_results_and_missing_errors_step(
                package(cell.format(' t="str"', "28" if value == "28" else "TRUE")), package(cell.format(source_type, value)), replacements, None)
            self.assertIn(f"{expected}<f>MYADDIN(1)</f><v>{value}</v></c>", replacements["xl/worksheets/sheet1.xml"])

    def test_new_error_from_an_edited_input_is_kept(self):
        cell = '<c r="A1"{}><f>1/X1</f><v>{}</v></c>'
        grid = fods('<table:table-cell office:value-type="string" table:formula="of:=1/[.X1]" vno:formula="=1/X1">'
                    "<text:p>#DIV/0!</text:p></table:table-cell>")
        self.assertEqual(self.saved(cell.format("", "0.5"), cell.format(' t="e"', "#DIV/0!"), grid), ["#DIV/0!"])

    def test_dates_compare_by_serial_and_comments_are_ignored(self):
        cell = '<c r="A1"><f>X1+1</f><v>{}</v></c>'
        grid = fods('<table:table-cell office:value-type="date" office:date-value="2026-12-31" table:formula="of:=[.X1]+1" vno:formula="=X1+1">'
                    "<office:annotation><text:p>ghi chú</text:p></office:annotation><text:p>46387</text:p></table:table-cell>")
        self.assertEqual(self.saved(cell.format(46000), cell.format(46387), grid), ["46387"])

    def test_same_cached_result(self):
        same = patcher._same_cached_result
        self.assertTrue(same("TRUE", "1") and same("1000", "1E3") and same("0.1", "0.10000000000000001"))
        self.assertFalse(same("2002", "1404000") or same("", "0") or same("a", "b"))


class SourceNormalFontTests(unittest.TestCase):
    STYLES = ('<styleSheet><fonts count="1"><font><sz val="12"/><name val="Times New Roman"/></font></fonts>'
              '<cellStyleXfs count="1"><xf fontId="0"/></cellStyleXfs><cellXfs count="1"><xf fontId="0" xfId="0"/></cellXfs>'
              '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>')

    def test_normal_font_becomes_the_default_cell_style(self):
        out = patcher.fods_with_source_normal_font("<office:styles></office:styles>", package("", styles=self.STYLES))
        self.assertIn("Times New Roman", out)
        self.assertIn('fo:font-size="12pt"', out)

    def test_existing_default_style_and_missing_styles_are_untouched(self):
        source = package("", styles=self.STYLES)
        for text in ('<office:styles><style:default-style style:family="table-cell"/></office:styles>', "<a/>"):
            self.assertEqual(patcher.fods_with_source_normal_font(text, source), text)


if __name__ == "__main__":
    unittest.main()
