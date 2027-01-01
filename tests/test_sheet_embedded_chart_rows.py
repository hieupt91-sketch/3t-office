"""Biểu đồ neo vào ô mang theo bảng dữ liệu riêng; các hàng của nó không được lẫn vào hàng của sheet."""

import base64
import io
import json
import os
import sys
import unittest
import zipfile
import zlib
from unittest.mock import patch

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from adapters.libreoffice.common import ooxml_zip_patch as patcher
from adapters.libreoffice.sheet import sheet_open_payload

CHART = (
    '<draw:frame draw:name="Chart 1"><draw:object draw:notify-on-update-of-ranges="S.A1:S.A2">'
    '<office:document><office:body><office:chart><chart:chart chart:class="chart:bar">'
    '<chart:series chart:values-cell-range-address="S.A1:S.A2"/>'
    '<table:table table:name="local-table"><table:table-rows>'
    '<table:table-row><table:table-cell><text:p>GIA1</text:p></table:table-cell></table:table-row>'
    '<table:table-row><table:table-cell><text:p>GIA2</text:p></table:table-cell></table:table-row>'
    '</table:table-rows></table:table></chart:chart></office:chart></office:body></office:document>'
    '</draw:object><draw:image><office:binary-data>AAAA</office:binary-data></draw:image></draw:frame>'
)


def row(value, extra=""):
    return (
        f'<table:table-row table:style-name="ro{value}"><table:table-cell office:value-type="float" office:value="{value}">'
        f'<text:p>{value}</text:p></table:table-cell><table:table-cell>{extra}</table:table-cell></table:table-row>'
    )


def table(name, body):
    return f'<table:table table:name="{name}">{body}</table:table>'


STYLES = "".join(
    f'<style:style style:name="ro{n}" style:family="table-row"><style:table-row-properties style:row-height="{n}cm"/></style:style>'
    for n in range(1, 6)
)
FODS = (
    '<office:document xmlns:office="o" xmlns:table="t" xmlns:text="x" xmlns:draw="d" xmlns:chart="c" xmlns:style="s">'
    f'<office:automatic-styles>{STYLES}</office:automatic-styles><office:body><office:spreadsheet>'
    + table("S", f"<table:shapes>{CHART}</table:shapes>" + row(1) + row(2, CHART) + row(3) + row(4))
    + table("T", row(5))
    + "</office:spreadsheet></office:body></office:document>"
)


def xlsx():
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w") as package:
        package.writestr("xl/workbook.xml", "<workbook/>")
    return buffer.getvalue()


class EmbeddedChartRowsTests(unittest.TestCase):
    def test_every_scanner_skips_rows_inside_an_embedded_chart(self):
        for scanner in (patcher._flat_xml_blocks, patcher._fast_sheet_xml_blocks):
            tables = [FODS[a:b] for a, b in scanner(FODS, ("table:table",))]
            self.assertEqual(len(tables), 2, scanner.__name__)
            rows = [tables[0][a:b] for a, b in scanner(tables[0], ("table:table-row",))]
            self.assertEqual([r.split('"')[1] for r in rows], ["ro1", "ro2", "ro3", "ro4"], scanner.__name__)
            cells = list(scanner(rows[1], ("table:table-cell", "table:covered-table-cell")))
            self.assertEqual(len(cells), 2, scanner.__name__)
            self.assertIn("local-table", rows[1])

    def test_table_rewrite_sees_the_whole_host_table(self):
        seen = []

        def process(match):
            seen.append(match.group(2))
            return match.group(0)

        self.assertEqual(patcher._sub_fods_tables(FODS, process), FODS)
        self.assertEqual(len(seen), 2)
        self.assertTrue(seen[0].endswith(row(4)))

    def test_row_heights_stay_on_their_own_rows(self):
        self.assertEqual(
            patcher._extract_fods_row_heights_cm(FODS), {"S": {1: 1.0, 2: 2.0, 3: 3.0, 4: 4.0}, "T": {1: 5.0}}
        )

    def test_without_embedded_objects_keeps_everything_else(self):
        bare = patcher._without_embedded_objects(FODS)
        self.assertNotIn("local-table", bare)
        self.assertEqual(bare.count("</draw:object>"), 2)
        self.assertEqual(bare.count("<table:table-row"), 5)
        self.assertEqual(patcher._without_embedded_objects(row(1)), row(1))

    def test_open_payload_rows_match_the_sheet(self):
        for threshold in (sheet_open_payload._P1B_LARGE_FODS_CHARS, 1):
            with patch.object(sheet_open_payload, "_P1B_LARGE_FODS_CHARS", threshold):
                final, payload = sheet_open_payload.build_sheet_open_payload_legacy(xlsx(), FODS, patcher)
            records = [json.loads(line) for line in zlib.decompress(base64.b64decode(payload["rowsDeflateBase64"])).decode().splitlines()]
            self.assertEqual([r[0] for r in records], ["sheet"] + ["row-xml"] * 4 + ["end-sheet", "sheet", "row-xml", "end-sheet"])
            stream = "".join(r[1] for r in records if r[0] == "row-xml")
            self.assertNotIn("GIA1", stream)
            self.assertNotIn("chart:chart", stream)
            self.assertIn("chart:chart", payload["supportXml"])
            self.assertEqual(final.count("GIA1"), 2)


if __name__ == "__main__":
    unittest.main()
