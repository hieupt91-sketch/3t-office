"""Khóa hành vi đọc thuộc tính ô nguồn (r, s, t) trong bước khôi phục công thức và lỗi.

Vé P6 (agy): Vòng quét ô nguồn bỏ _xml_attrs() cho 1,5 triệu ô, thay bằng _cell_attrs_r_s_t
không dựng dict.

Bài kiểm tra này khóa chặt 4 hành vi cốt lõi theo đúng đặc tả XML và quy ước của _xml_attrs():
  1. Nháy đơn ('...') hợp lệ, độc lập hoặc trộn cùng nháy kép (\"...\").
  2. Trùng tên thuộc tính: lấy lần CUỐI (lần xuất hiện sau ghi đè lần trước).
  3. Giải thực thể XML khi có '&' (_unescape_xml: &amp;, &lt;, &gt;, &#..;, &#x..;).
  4. Khoảng trắng quanh '=' đúng tập [ \\t\\r\\n].
"""

from __future__ import annotations

import io
import os
import sys
import unittest
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "adapters", "libreoffice", "common"))

import ooxml_zip_patch as patcher  # noqa: E402


class TestSourceCellAttrsScan(unittest.TestCase):
    """Kiểm tra đơn vị cho hàm _cell_attrs_r_s_t đối chiếu với _xml_attrs."""

    def test_single_quotes(self):
        """Hỗ trợ đầy đủ giá trị nháy đơn cho r, s, t."""
        cases = [
            (" r='A1'", "A1", "", ""),
            (" r='B2' s='5'", "B2", "5", ""),
            (" r='C3' s='10' t='s'", "C3", "10", "s"),
            (" r=\"D4\" s='20' t=\"str\"", "D4", "20", "str"),
            (" r='E5' s=\"30\" t='e'", "E5", "30", "e"),
            (" r='F6' title=\"It's fine\"", "F6", "", ""),
            (" r=\"G7\" title='Say \"Hello\"'", "G7", "", ""),
        ]
        for raw, exp_r, exp_s, exp_t in cases:
            r, s, t = patcher._cell_attrs_r_s_t(raw)
            self.assertEqual(r, exp_r, f"r sai trên {raw!r}")
            self.assertEqual(s, exp_s, f"s sai trên {raw!r}")
            self.assertEqual(t, exp_t, f"t sai trên {raw!r}")

            # Khớp 100% với _xml_attrs
            base = patcher._xml_attrs(raw)
            self.assertEqual(r, base.get("r"))
            self.assertEqual(s, base.get("s", ""))
            self.assertEqual(t, base.get("t", ""))

    def test_duplicate_attributes_last_wins(self):
        """Khi trùng tên thuộc tính, lấy lần CUỐI."""
        cases = [
            (" r=\"A1\" r=\"B2\"", "B2", "", ""),
            (" r=\"A1\" s=\"1\" r=\"C3\"", "C3", "1", ""),
            (" r=\"A1\" s=\"1\" s=\"2\"", "A1", "2", ""),
            (" r=\"A1\" t=\"s\" t=\"e\"", "A1", "", "e"),
            (" r='A1' r=\"B2\"", "B2", "", ""),
            (" r=\"A1\" r='C3'", "C3", "", ""),
            (" r=\"A1\" s=\"1\" t=\"s\" s=\"99\" t=\"str\"", "A1", "99", "str"),
            (" r=\"A1\" r=\"A2\" r=\"A3\" r=\"A4\"", "A4", "", ""),
        ]
        for raw, exp_r, exp_s, exp_t in cases:
            r, s, t = patcher._cell_attrs_r_s_t(raw)
            self.assertEqual(r, exp_r, f"r sai trên {raw!r}")
            self.assertEqual(s, exp_s, f"s sai trên {raw!r}")
            self.assertEqual(t, exp_t, f"t sai trên {raw!r}")

            base = patcher._xml_attrs(raw)
            self.assertEqual(r, base.get("r"))
            self.assertEqual(s, base.get("s", ""))
            self.assertEqual(t, base.get("t", ""))

    def test_xml_entities_unescaped(self):
        """Giải thực thể XML khi giá trị có '&'."""
        cases = [
            (" r=\"A&amp;1\"", "A&1", "", ""),
            (" r='A&lt;1'", "A<1", "", ""),
            (" r=\"A&gt;1\" s=\"1&amp;2\"", "A>1", "1&2", ""),
            (" r=\"A&quot;1\" t=\"&amp;\"", "A\"1", "", "&"),
            (" r=\"A&apos;1\"", "A'1", "", ""),
            (" r=\"A&#65;1\"", "A@1".replace("@", "A"), "", ""),  # chr(65) == 'A'
            (" r=\"A&#x42;1\"", "AB1", "", ""),  # chr(0x42) == 'B'
        ]
        for raw, exp_r, exp_s, exp_t in cases:
            r, s, t = patcher._cell_attrs_r_s_t(raw)
            self.assertEqual(r, exp_r, f"r sai trên {raw!r}")
            self.assertEqual(s, exp_s, f"s sai trên {raw!r}")
            self.assertEqual(t, exp_t, f"t sai trên {raw!r}")

            base = patcher._xml_attrs(raw)
            self.assertEqual(r, base.get("r"))
            self.assertEqual(s, base.get("s", ""))
            self.assertEqual(t, base.get("t", ""))

    def test_whitespace_around_equals(self):
        """Khoảng trắng quanh '=' đúng tập [ \\t\\r\\n]."""
        cases = [
            (" r = \"A1\"", "A1", "", ""),
            (" r\t=\t\"A1\" s\t=\t\"2\"", "A1", "2", ""),
            (" r\r\n=\r\n\"A1\" s \t = \t '3'", "A1", "3", ""),
            ("   r   =   \"A1\"   s   =   \"4\"   t   =   \"s\"   ", "A1", "4", "s"),
        ]
        for raw, exp_r, exp_s, exp_t in cases:
            r, s, t = patcher._cell_attrs_r_s_t(raw)
            self.assertEqual(r, exp_r, f"r sai trên {raw!r}")
            self.assertEqual(s, exp_s, f"s sai trên {raw!r}")
            self.assertEqual(t, exp_t, f"t sai trên {raw!r}")

            base = patcher._xml_attrs(raw)
            self.assertEqual(r, base.get("r"))
            self.assertEqual(s, base.get("s", ""))
            self.assertEqual(t, base.get("t", ""))

    def test_other_attributes_ignored(self):
        """Các thuộc tính khác (cm, vm, ph, ...) không làm sai lệch r, s, t."""
        cases = [
            (" r=\"A1\" vm=\"1\" s=\"2\" cm=\"3\"", "A1", "2", ""),
            (" custom:attr=\"val\" r='B2' s=\"5\" t='s'", "B2", "5", "s"),
            (" r=\"C3\" ph=\"1\"", "C3", "", ""),
        ]
        for raw, exp_r, exp_s, exp_t in cases:
            r, s, t = patcher._cell_attrs_r_s_t(raw)
            self.assertEqual(r, exp_r)
            self.assertEqual(s, exp_s)
            self.assertEqual(t, exp_t)


class TestRestoreFormulaStepWithNewScanner(unittest.TestCase):
    """Kiểm tra tích hợp bước _restore_formula_results_and_missing_errors_step với các thẻ ô đặc thù."""

    def _make_package(self, sheet_xml: str) -> bytes:
        main_ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        rel_ns = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        buf = io.BytesIO()
        with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
            z.writestr(
                "[Content_Types].xml",
                f'<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
                '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
                '<Default Extension="xml" ContentType="application/xml"/>'
                '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
                '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
                "</Types>",
            )
            z.writestr(
                "_rels/.rels",
                f'<Relationships xmlns="{rel_ns}">'
                '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
                "</Relationships>",
            )
            z.writestr(
                "xl/_rels/workbook.xml.rels",
                f'<Relationships xmlns="{rel_ns}">'
                '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
                "</Relationships>",
            )
            z.writestr(
                "xl/workbook.xml",
                f'<workbook xmlns="{main_ns}"><sheets><sheet name="Sheet1" sheetId="1" r:id="rId1" xmlns:r="{rel_ns}"/></sheets></workbook>',
            )
            z.writestr("xl/worksheets/sheet1.xml", sheet_xml)
        return buf.getvalue()

    def test_restore_formula_single_quotes_and_duplicate_attrs(self):
        """Khôi phục kết quả công thức từ tệp nguồn dùng nháy đơn hoặc trùng thuộc tính."""
        # Tệp nguồn có ô A1 dùng nháy đơn, B1 có thuộc tính trùng (lần cuối r="B1")
        src_sheet = (
            '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            "<sheetData>"
            '<row r="1">'
            "<c r='A1' s='1'><f>SUM(B1:B2)</f><v>100</v></c>"
            '<c r="Z9" r="B1" s="2"><f>A1*2</f><v>200</v></c>'
            "</row>"
            "</sheetData>"
            "</worksheet>"
        )
        src_bytes = self._make_package(src_sheet)

        # Đầu ra (LibreOffice đã tính hoặc chưa có giá trị v)
        out_sheet = (
            '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            "<sheetData>"
            '<row r="1">'
            '<c r="A1" s="1"><f>SUM(B1:B2)</f><v>0</v></c>'
            '<c r="B1" s="2"><f>A1*2</f><v>0</v></c>'
            "</row>"
            "</sheetData>"
            "</worksheet>"
        )
        out_bytes = self._make_package(out_sheet)

        replacements: dict[str, str] = {}
        patcher._restore_formula_results_and_missing_errors_step(
            out_bytes, src_bytes, replacements, None
        )

        self.assertIn("xl/worksheets/sheet1.xml", replacements)
        res_xml = replacements["xl/worksheets/sheet1.xml"]
        self.assertIn("<v>100</v>", res_xml, "A1 không được khôi phục giá trị 100")
        self.assertIn("<v>200</v>", res_xml, "B1 không được khôi phục giá trị 200")


if __name__ == "__main__":
    unittest.main()
