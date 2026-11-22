import importlib.util
import tempfile
import unittest
import zipfile
from pathlib import Path


MODULE_PATH = Path(__file__).resolve().parents[1] / "apps" / "sheet" / "xlsx_preview.py"
SPEC = importlib.util.spec_from_file_location("vno_xlsx_preview_test", MODULE_PATH)
XLSX_PREVIEW = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(XLSX_PREVIEW)


def _write_workbook(path: Path, *, sheet_target="worksheets/sheet2.xml"):
    entries = {
        "xl/workbook.xml": """<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><bookViews><workbookView activeTab="1"/></bookViews><sheets><sheet name="Hidden" sheetId="1" r:id="rId1"/><sheet name="Hoạt động" sheetId="2" r:id="rId2"/></sheets></workbook>""",
        "xl/_rels/workbook.xml.rels": f"""<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="worksheet" Target="{sheet_target}"/><Relationship Id="rId3" Type="sharedStrings" Target="sharedStrings.xml"/></Relationships>""",
        "xl/sharedStrings.xml": """<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><si><t>Xin chào</t></si><si><r><t>nhiều </t></r><r><t>đoạn</t></r></si></sst>""",
        "xl/worksheets/sheet2.xml": """<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><dimension ref="A1:C42"/><sheetData><row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="inlineStr"><is><t>văn bản</t></is></c><c r="C1"><f>SUM(A2:A3)</f><v>12</v></c></row><row r="2"><c r="A2" t="s"><v>1</v></c><c r="B2" t="b"><v>1</v></c></row><row r="42"><c r="C42"><v>99</v></c></row></sheetData></worksheet>""",
        "xl/worksheets/sheet1.xml": """<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><dimension ref="A1:A1"/><sheetData/></worksheet>""",
    }
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as archive:
        for name, content in entries.items():
            archive.writestr(name, content)


class XlsxPreviewTests(unittest.TestCase):
    def test_active_sheet_shared_and_inline_strings_cached_formula_and_dimensions(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "preview.xlsx"
            _write_workbook(source)

            preview = XLSX_PREVIEW.parse_xlsx_preview(source, max_rows=40, max_cols=20)

            self.assertEqual(preview["active_sheet_name"], "Hoạt động")
            self.assertEqual(preview["sheet"], 1)
            self.assertEqual(preview["sheets"][0]["dimensions_known"], False)
            self.assertEqual((preview["sheets"][1]["rows"], preview["sheets"][1]["cols"]), (42, 3))
            self.assertEqual(preview["window"]["values"], [["Xin chào", "văn bản", 12], ["nhiều đoạn", True, ""]] + [[""] * 3 for _ in range(38)])
            self.assertEqual(preview["window"]["formulas"][0], ["", "", "=SUM(A2:A3)"])
            self.assertEqual(preview["window"]["strings"][1], ["nhiều đoạn", "TRUE", ""])
            self.assertEqual((preview["rows"], preview["cols"]), (40, 3))

    def test_active_sheet_viewport_is_bounded_and_dimension_is_read_before_rows(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "preview.xlsx"
            _write_workbook(source)

            preview = XLSX_PREVIEW.parse_xlsx_preview(source, max_rows=1, max_cols=2)

            self.assertEqual(len(preview["window"]["values"]), 1)
            self.assertEqual(len(preview["window"]["values"][0]), 2)
            self.assertEqual(preview["sheets"][1]["rows"], 42)
            self.assertEqual(preview["sheets"][1]["cols"], 3)

    def test_local_window_reads_requested_rows_and_columns_for_early_scroll(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "preview.xlsx"
            _write_workbook(source)

            result = XLSX_PREVIEW.parse_xlsx_preview_window(source, 1, 40, 0, 41, 2)

            self.assertEqual(result["sheet"], 1)
            self.assertEqual(result["window"]["values"], [["", "", ""], ["", "", 99]])
            self.assertEqual((result["window"]["sheet_rows"], result["window"]["sheet_cols"]), (42, 3))
            self.assertEqual(len(result["window"]["row_heights"]), 2)

    def test_local_window_enforces_the_preview_viewport_limit(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "preview.xlsx"
            _write_workbook(source)

            with self.assertRaisesRegex(ValueError, "limited to 40 rows"):
                XLSX_PREVIEW.parse_xlsx_preview_window(source, 1, 0, 0, 40, 2)

    def test_rejects_relationship_that_escapes_the_xlsx_package(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "preview.xlsx"
            _write_workbook(source, sheet_target="../../outside.xml")

            with self.assertRaisesRegex(ValueError, "escapes"):
                XLSX_PREVIEW.parse_xlsx_preview(source)

    def test_builtin_and_custom_numfmt_in_the_preview_window(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "fmt.xlsx"
            _write_format_workbook(source)

            preview = XLSX_PREVIEW.parse_xlsx_preview(source, max_rows=40, max_cols=20)
            window = preview["window"]
            by_cell = {(item["r0"], item["c0"]): item["numFmt"] for item in window["formats"]}

            self.assertEqual(window["values"][0][0], 43773)
            self.assertEqual(by_cell[(0, 0)], "dd/mm/yyyy")
            self.assertEqual(window["values"][0][1], 1234)
            self.assertEqual(by_cell[(0, 1)], "#,##0")
            self.assertNotIn((0, 2), by_cell)

    def test_merges_are_window_relative_and_clipped(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "merge.xlsx"
            _write_format_workbook(source)

            preview = XLSX_PREVIEW.parse_xlsx_preview(source, max_rows=40, max_cols=20)
            self.assertEqual(preview["window"]["merges"], [{"r0": 0, "c0": 0, "r1": 0, "c1": 9}, {"r0": 1, "c0": 0, "r1": 1, "c1": 1}])

            window = XLSX_PREVIEW.parse_xlsx_preview_window(source, 0, 0, 5, 2, 7)["window"]
            self.assertEqual(window["merges"], [{"r0": 0, "c0": 0, "r1": 0, "c1": 2}])

    def test_col_range_to_xfd_is_clipped_to_the_preview_window(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "wide.xlsx"
            _write_format_workbook(source)

            preview = XLSX_PREVIEW.parse_xlsx_preview(source, max_rows=40, max_cols=20)
            widths = preview["window"]["col_widths"]
            self.assertEqual(len(widths), 20)
            self.assertEqual(widths[0], XLSX_PREVIEW._chars_to_hmm(12.5))
            self.assertEqual(widths[1], XLSX_PREVIEW._chars_to_hmm(20))
            self.assertEqual(widths[2], XLSX_PREVIEW._chars_to_hmm(10.90625))
            self.assertEqual(widths[19], XLSX_PREVIEW._chars_to_hmm(10.90625))
            self.assertEqual(preview["sheets"][0]["cols"], 16384)

    def test_row_without_ht_uses_default_then_529(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "rows.xlsx"
            _write_format_workbook(source)
            preview = XLSX_PREVIEW.parse_xlsx_preview(source, max_rows=40, max_cols=20)
            heights = preview["window"]["row_heights"]
            self.assertEqual(heights[0], XLSX_PREVIEW._points_to_hmm(20.5))
            self.assertEqual(heights[1], XLSX_PREVIEW._points_to_hmm(33))

            source2 = Path(directory) / "plain.xlsx"
            _write_workbook(source2)
            plain = XLSX_PREVIEW.parse_xlsx_preview(source2, max_rows=40, max_cols=20)
            self.assertTrue(all(height == 529 for height in plain["window"]["row_heights"]))


class XlsxPreviewAppearanceTests(unittest.TestCase):
    """XV2: xem nhanh phải mang theo màu nền, phông, đậm/nghiêng và căn lề."""

    def test_fill_font_alignment_and_theme_color_reach_the_format_blocks(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "dangve.xlsx"
            _write_appearance_workbook(source)

            blocks = XLSX_PREVIEW.parse_xlsx_preview(source, max_rows=10, max_cols=6)["window"]["formats"]
            by_cell = {(b["r0"], b["c0"]): b for b in blocks}

            tieu_de = by_cell[(0, 0)]
            self.assertEqual(tieu_de["bg"], 0xFFFF00, "nền vàng của fgColor solid")
            self.assertEqual(tieu_de["weight"], 700, "in đậm")
            self.assertEqual(tieu_de["halign"], "center")
            self.assertEqual(tieu_de["font"], "Times New Roman")
            self.assertEqual(tieu_de["size"], 13.0)
            self.assertTrue(tieu_de.get("wrap"), "wrapText=1")

            # Màu theme: chỉ số 4 = accent1; thứ tự chỉ số KHÁC thứ tự thẻ trong clrScheme.
            self.assertEqual(by_cell[(1, 0)]["color"], 0x4472C4)
            # Ô nghiêng + gạch chân, không có nền.
            nghieng = by_cell[(1, 1)]
            self.assertEqual(nghieng["posture"], "italic")
            self.assertEqual(nghieng["underline"], 1)
            self.assertNotIn("bg", nghieng)

    def test_cell_borders_reach_the_format_blocks(self):
        """XV3: bảng kê/hóa đơn nào cũng có khung, xem nhanh phải mang viền theo."""
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "vien.xlsx"
            _write_appearance_workbook(source)

            blocks = XLSX_PREVIEW.parse_xlsx_preview(source, max_rows=10, max_cols=6)["window"]["formats"]
            by_cell = {(b["r0"], b["c0"]): b for b in blocks}

            # Khung thin 4 cạnh: `indexed="64"` không có trong bảng màu nên phải ra đen.
            self.assertEqual(
                by_cell[(2, 0)]["border"],
                {"l": "thin|#000000", "r": "thin|#000000", "t": "thin|#000000", "b": "thin|#000000"},
            )
            # Chỉ trên/dưới: màu rgb giữ nguyên, màu theme 4 = accent1; không sinh khóa l/r.
            self.assertEqual(
                by_cell[(2, 1)]["border"],
                {"t": "thick|#ff0000", "b": "double|#4472c4"},
            )
            # applyBorder="0" thì bỏ qua borderId, giống cách applyFont/applyFill đang làm.
            self.assertNotIn("border", by_cell[(2, 2)])
            # style="none" không phải là một cạnh có viền.
            self.assertNotIn("border", by_cell[(2, 3)])

    def test_merge_scan_is_deferred_for_big_sheets_and_available_separately(self):
        with tempfile.TemporaryDirectory() as directory:
            nho = Path(directory) / "nho.xlsx"
            _write_appearance_workbook(nho)
            cua_so = XLSX_PREVIEW.parse_xlsx_preview(nho, max_rows=10, max_cols=6)["window"]
            self.assertFalse(cua_so["merges_pending"], "sheet nhỏ thì quét luôn")
            self.assertEqual(cua_so["merges"], [{"r0": 0, "c0": 0, "r1": 0, "c1": 2}])

            to = Path(directory) / "to.xlsx"
            _write_appearance_workbook(to, padding_bytes=XLSX_PREVIEW._MERGE_INLINE_LIMIT_BYTES + 1)
            cua_so_to = XLSX_PREVIEW.parse_xlsx_preview(to, max_rows=10, max_cols=6)["window"]
            self.assertTrue(cua_so_to["merges_pending"], "sheet lớn thì hoãn để vẽ trước")
            self.assertEqual(cua_so_to["merges"], [], "chưa có ô gộp ở lần vẽ đầu")

            # Luồng nền lấy đúng dữ liệu đó, cắt về cùng cửa sổ.
            sau = XLSX_PREVIEW.parse_xlsx_preview_merges(to, max_rows=10, max_cols=6)
            self.assertEqual(sau["merges"], [{"r0": 0, "c0": 0, "r1": 0, "c1": 2}])

    def test_deferred_merges_respect_the_window_offset(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "lech.xlsx"
            _write_appearance_workbook(source, padding_bytes=XLSX_PREVIEW._MERGE_INLINE_LIMIT_BYTES + 1)
            sau = XLSX_PREVIEW.parse_xlsx_preview_merges(
                source, max_rows=10, max_cols=6, start_row=0, start_col=1
            )
            # A1:C1 cắt theo cửa sổ bắt đầu từ cột B -> còn c0=0..c1=1 trong tọa độ cửa sổ.
            self.assertEqual(sau["merges"], [{"r0": 0, "c0": 0, "r1": 0, "c1": 1}])


def _write_appearance_workbook(path: Path, *, padding_bytes: int = 0):
    """Sổ nhỏ có đủ nền solid, phông, đậm/nghiêng/gạch chân, căn lề, màu theme và ô gộp.

    `padding_bytes` nhồi thêm hàng rỗng để sheet vượt ngưỡng hoãn quét ô gộp — dùng cho
    bài kiểm đường "vẽ trước, vá ô gộp sau".
    """
    styles = (
        f'<styleSheet {NS}>'
        '<fonts count="4">'
        '<font><sz val="11"/><name val="Calibri"/></font>'
        '<font><b/><sz val="13"/><name val="Times New Roman"/></font>'
        '<font><sz val="11"/><color theme="4"/><name val="Calibri"/></font>'
        '<font><i/><u/><sz val="11"/><name val="Calibri"/></font>'
        '</fonts>'
        '<fills count="3">'
        '<fill><patternFill patternType="none"/></fill>'
        '<fill><patternFill patternType="gray125"/></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="FFFFFF00"/><bgColor indexed="64"/></patternFill></fill>'
        '</fills>'
        '<borders count="4">'
        '<border><left/><right/><top/><bottom/><diagonal/></border>'
        # Khung thin đủ 4 cạnh, màu `indexed="64"` (màu hệ thống) như Excel thật ghi.
        '<border>'
        '<left style="thin"><color indexed="64"/></left>'
        '<right style="thin"><color indexed="64"/></right>'
        '<top style="thin"><color indexed="64"/></top>'
        '<bottom style="thin"><color indexed="64"/></bottom>'
        '<diagonal/></border>'
        # Chỉ trên/dưới, màu rgb và màu theme — kiểu hàng tổng cộng của bảng kê.
        '<border>'
        '<left/><right/>'
        '<top style="thick"><color rgb="FFFF0000"/></top>'
        '<bottom style="double"><color theme="4"/></bottom>'
        '<diagonal/></border>'
        '<border><left style="none"/><right style="none"/><diagonal/></border>'
        '</borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="8">'
        '<xf numFmtId="0" fontId="0" fillId="0" xfId="0"/>'
        '<xf numFmtId="0" fontId="1" fillId="2" xfId="0" applyFont="1" applyFill="1" applyAlignment="1">'
        '<alignment horizontal="center" vertical="center" wrapText="1"/></xf>'
        '<xf numFmtId="0" fontId="2" fillId="0" xfId="0" applyFont="1"/>'
        '<xf numFmtId="0" fontId="3" fillId="0" xfId="0" applyFont="1"/>'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1"/>'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="2" xfId="0" applyBorder="1"/>'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="0"/>'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="3" xfId="0" applyBorder="1"/>'
        '</cellXfs></styleSheet>'
    )
    theme = (
        '<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="T">'
        '<a:themeElements><a:clrScheme name="X">'
        '<a:dk1><a:sysClr val="windowText" lastClr="000000"/></a:dk1>'
        '<a:lt1><a:sysClr val="window" lastClr="FFFFFF"/></a:lt1>'
        '<a:dk2><a:srgbClr val="44546A"/></a:dk2>'
        '<a:lt2><a:srgbClr val="E7E6E6"/></a:lt2>'
        '<a:accent1><a:srgbClr val="4472C4"/></a:accent1>'
        '<a:accent2><a:srgbClr val="ED7D31"/></a:accent2>'
        '<a:accent3><a:srgbClr val="A5A5A5"/></a:accent3>'
        '<a:accent4><a:srgbClr val="FFC000"/></a:accent4>'
        '<a:accent5><a:srgbClr val="5B9BD5"/></a:accent5>'
        '<a:accent6><a:srgbClr val="70AD47"/></a:accent6>'
        '<a:hlink><a:srgbClr val="0563C1"/></a:hlink>'
        '<a:folHlink><a:srgbClr val="954F72"/></a:folHlink>'
        '</a:clrScheme></a:themeElements></a:theme>'
    )
    nhoi = ""
    if padding_bytes:
        # Hàng rỗng có thuộc tính dài: làm sheet to mà không thêm ô nào vào cửa sổ.
        don_vi = '<row r="%d" customFormat="0" ht="15" customHeight="0" thickBot="0"/>'
        # Chia cho độ dài NGẮN NHẤT có thể (số hàng nhỏ thì chuỗi ngắn hơn) rồi cộng dư,
        # để chắc chắn vượt ngưỡng — lần đầu tôi chia cho độ dài của số 6 chữ số nên
        # thiếu 110 KB và bài kiểm trượt.
        so_hang = max(1, padding_bytes // (len(don_vi) - 2) + 2000)
        nhoi = "".join(don_vi % (100 + i) for i in range(so_hang))
    sheet = (
        f'<worksheet {NS}>'
        '<dimension ref="A1:F40"/>'
        '<sheetData>'
        '<row r="1"><c r="A1" s="1" t="inlineStr"><is><t>Tiêu đề</t></is></c></row>'
        '<row r="2"><c r="A2" s="2"><v>1</v></c><c r="B2" s="3"><v>2</v></c></row>'
        '<row r="3"><c r="A3" s="4"><v>3</v></c><c r="B3" s="5"><v>4</v></c>'
        '<c r="C3" s="6"><v>5</v></c><c r="D3" s="7"><v>6</v></c></row>'
        f'{nhoi}'
        '</sheetData>'
        '<mergeCells count="1"><mergeCell ref="A1:C1"/></mergeCells>'
        '</worksheet>'
    )
    entries = {
        "xl/workbook.xml": f'<workbook {NS}><bookViews><workbookView activeTab="0"/></bookViews><sheets><sheet name="Data" sheetId="1" r:id="rId1"/></sheets></workbook>',
        "xl/_rels/workbook.xml.rels": (
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="worksheet" Target="worksheets/sheet1.xml"/>'
            '</Relationships>'
        ),
        "xl/styles.xml": styles,
        "xl/theme/theme1.xml": theme,
        "xl/worksheets/sheet1.xml": sheet,
    }
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as archive:
        for name, content in entries.items():
            archive.writestr(name, content)


NS = 'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"'


def _write_format_workbook(path: Path):
    styles = (
        f'<styleSheet {NS}>'
        '<numFmts count="1"><numFmt numFmtId="164" formatCode="#,##0"/></numFmts>'
        '<cellXfs count="3">'
        '<xf numFmtId="0"/>'
        '<xf numFmtId="14" applyNumberFormat="1"/>'
        '<xf numFmtId="164" applyNumberFormat="1"/>'
        '</cellXfs></styleSheet>'
    )
    sheet = (
        f'<worksheet {NS}>'
        '<dimension ref="A1:XFD40"/>'
        '<sheetFormatPr defaultColWidth="10.90625" defaultRowHeight="20.5"/>'
        '<cols>'
        '<col min="1" max="1" width="12.5" customWidth="1"/>'
        '<col min="2" max="2" width="20" customWidth="1"/>'
        '<col min="3" max="16384" width="10.90625"/>'
        '</cols>'
        '<sheetData>'
        '<row r="1"><c r="A1" s="1"><v>43773</v></c><c r="B1" s="2"><v>1234</v></c><c r="C1"><v>9</v></c></row>'
        '<row r="2" ht="33"><c r="A2"><v>1</v></c></row>'
        '</sheetData>'
        '<mergeCells count="2"><mergeCell ref="A1:J1"/><mergeCell ref="A2:B2"/></mergeCells>'
        '</worksheet>'
    )
    entries = {
        "xl/workbook.xml": f'<workbook {NS}><bookViews><workbookView activeTab="0"/></bookViews><sheets><sheet name="Data" sheetId="1" r:id="rId1"/></sheets></workbook>',
        "xl/_rels/workbook.xml.rels": (
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="worksheet" Target="worksheets/sheet1.xml"/>'
            '<Relationship Id="rId2" Type="styles" Target="styles.xml"/>'
            '</Relationships>'
        ),
        "xl/styles.xml": styles,
        "xl/worksheets/sheet1.xml": sheet,
    }
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as archive:
        for name, content in entries.items():
            archive.writestr(name, content)


if __name__ == "__main__":
    unittest.main()
