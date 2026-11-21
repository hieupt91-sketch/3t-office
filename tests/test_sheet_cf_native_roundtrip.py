"""P16: conditional formatting imported from XLSX keeps its native dxf and multi-area sqref on save."""
from __future__ import annotations

import html
import io
import json
import re
import unittest
import zipfile

from adapters.libreoffice.common import ooxml_zip_patch as patcher


WORKBOOK = (
    '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
    '<sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets></workbook>'
)
RELS = (
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" '
    'Target="worksheets/sheet1.xml"/></Relationships>'
)
# Excel's own "Light Red Fill with Dark Red Text" dxf: patternFill without patternType -> bgColor paints.
EXCEL_DXF = (
    '<dxf><font><color rgb="FF9C0006"/></font>'
    '<fill><patternFill><bgColor rgb="FFFFC7CE"/></patternFill></fill></dxf>'
)
STYLES = (
    '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<fonts count="1"><font/></fonts><fills count="1"><fill/></fills><borders count="1"><border/></borders>'
    '<cellStyleXfs count="1"><xf/></cellStyleXfs><cellXfs count="1"><xf/></cellXfs>'
    '<cellStyles count="1"><cellStyle name="Normal" xfId="0"/></cellStyles>'
    f'<dxfs count="1">{EXCEL_DXF}</dxfs><tableStyles count="0"/>'
    '</styleSheet>'
)


def sheet_xml(cf: str) -> str:
    return (
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<sheetData><row r="1"><c r="A1"><v>1</v></c></row></sheetData>'
        f'{cf}<pageMargins left="0.7" right="0.7" top="0.75" bottom="0.75" header="0.3" footer="0.3"/>'
        '</worksheet>'
    )


SOURCE_CF = (
    '<conditionalFormatting sqref="A1:A3 C1:C3"><cfRule type="duplicateValues" dxfId="0" priority="1"/></conditionalFormatting>'
    '<conditionalFormatting sqref="B1:B9"><cfRule type="cellIs" dxfId="0" priority="2" operator="greaterThanOrEqual">'
    '<formula>5</formula></cfRule></conditionalFormatting>'
)


def make_xlsx(cf: str = SOURCE_CF, styles: str = STYLES) -> bytes:
    output = io.BytesIO()
    with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as package:
        package.writestr("xl/workbook.xml", WORKBOOK)
        package.writestr("xl/_rels/workbook.xml.rels", RELS)
        package.writestr("xl/worksheets/sheet1.xml", sheet_xml(cf))
        package.writestr("xl/styles.xml", styles)
    return output.getvalue()


def fods_with(rules: list[dict]) -> str:
    payload = html.escape(json.dumps(rules, ensure_ascii=False, separators=(",", ":")), quote=True)
    return (
        '<office:document xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
        'xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" '
        f'xmlns:vno="{patcher.SHEET_VNO_NS}"><office:body><office:spreadsheet>'
        f'<table:table table:name="Sheet1" vno:conditional-formatting="{payload}"><table:table-row/></table:table>'
        '</office:spreadsheet></office:body></office:document>'
    )


def save(rules: list[dict]) -> tuple[str, str]:
    # The LibreOffice-converted target: same package without the source CF.
    target = make_xlsx(cf="", styles=STYLES.replace(f'<dxfs count="1">{EXCEL_DXF}</dxfs>', '<dxfs count="0"/>'))
    replacements: dict[str, str] = {}
    patcher.apply_conditional_formatting_from_fods(target, fods_with(rules), replacements)
    patched = patcher.patch_ooxml_zip(target, replacements)
    return (
        patcher.read_zip_entry(patched, "xl/worksheets/sheet1.xml").decode(),
        patcher.read_zip_entry(patched, "xl/styles.xml").decode(),
    )


def app_round_trip(rules: list[dict]) -> list[dict]:
    """What the app hands back: the imported JSON, untouched (plus its id field)."""
    return json.loads(json.dumps(rules))


class SheetCfNativeRoundTripTests(unittest.TestCase):
    def test_import_reads_excel_dxf_fill_from_bgcolor(self):
        rules = patcher.parse_conditional_formatting_from_xlsx(make_xlsx())["Sheet1"]
        self.assertEqual({rule["color"] for rule in rules}, {"#ffc7ce"})

    def test_unedited_rules_keep_native_dxf_and_multi_area_sqref(self):
        rules = app_round_trip(patcher.parse_conditional_formatting_from_xlsx(make_xlsx())["Sheet1"])
        sheet, styles = save(rules)
        blocks = re.findall(r'<conditionalFormatting sqref="([^"]+)">([\s\S]*?)</conditionalFormatting>', sheet)
        self.assertEqual([sqref for sqref, _ in blocks], ["A1:A3 C1:C3", "B1:B9"])
        self.assertIn('type="duplicateValues"', blocks[0][1])
        self.assertIn('operator="greaterThanOrEqual"', blocks[1][1])
        dxf_ids = [int(x) for x in re.findall(r'dxfId="(\d+)"', sheet)]
        dxfs = patcher._parse_dxf_elements(styles)
        self.assertEqual(len(dxfs), int(re.search(r'<dxfs count="(\d+)"', styles).group(1)))
        for dxf_id in dxf_ids:
            self.assertIn('rgb="FF9C0006"', dxfs[dxf_id])
            self.assertIn('rgb="FFFFC7CE"', dxfs[dxf_id])

    def test_shifted_range_without_formula_refs_keeps_native_rule(self):
        rules = app_round_trip(patcher.parse_conditional_formatting_from_xlsx(make_xlsx())["Sheet1"])
        for rule in rules:  # app inserted a row above: every range moved down one row
            rule["range"]["start"]["r"] += 1
            rule["range"]["end"]["r"] += 1
        sheet, _ = save(rules)
        self.assertIn('<conditionalFormatting sqref="A2:A4 C2:C4">', sheet)
        self.assertIn('operator="greaterThanOrEqual"', sheet)

    def test_user_edited_rule_uses_app_model(self):
        rules = app_round_trip(patcher.parse_conditional_formatting_from_xlsx(make_xlsx())["Sheet1"])
        for rule in rules:
            if rule["type"] == "duplicate":
                rule["color"] = "#c6efce"
        sheet, styles = save(rules)
        self.assertNotIn('sqref="A1:A3 C1:C3"', sheet)
        self.assertIn('<conditionalFormatting sqref="A1:A3">', sheet)
        self.assertIn('rgb="FFC6EFCE"', styles)


if __name__ == "__main__":
    unittest.main()
