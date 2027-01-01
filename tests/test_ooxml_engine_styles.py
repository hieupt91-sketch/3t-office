"""W3: thêm định dạng ô và độ rộng cột khi lưu qua engine (engine_styles.py, engine_save.py)."""

import importlib.util
import math
import zipfile
from pathlib import Path
from xml.etree import ElementTree as ET

import pytest

ROOT = Path(__file__).resolve().parents[1]


def load(name):
    spec = importlib.util.spec_from_file_location(f"_vno_{name}_test", ROOT / "platform" / "ooxml" / f"{name}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


styles, engine_save = load("engine_styles"), load("engine_save")
M = "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"
FONTS = ('<fonts count="2"><font><sz val="11"/><color theme="1"/><name val="Calibri"/><family val="2"/><scheme val="minor"/></font>'
         '<font><i/><sz val="12"/><color theme="4" tint="-0.25"/><name val="Arial"/></font></fonts>')
BOOK = ('<?xml version="1.0"?>\n<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">{codes}' + FONTS +
        '<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>'
        '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
        '<cellStyleXfs count="1"><xf/></cellStyleXfs><cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
        '<xf numFmtId="164" fontId="1" fillId="0" borderId="0" xfId="0"><alignment horizontal="left" readingOrder="2"/></xf></cellXfs>'
        '<extLst><ext uri="x"/></extLst></styleSheet>')
CODES = '<numFmts count="1"><numFmt numFmtId="164" formatCode="0.0&quot;kg&quot;"/></numFmts>'
SOURCE = BOOK.format(codes=CODES).encode()


def add(*requests, source=SOURCE):
    data, indexes = styles.add_cell_formats(source, [{"base": base, "set": wanted} for base, wanted in requests])
    root = ET.fromstring(data)
    for name in ("fonts", "fills", "borders", "cellXfs"):
        assert int(root.find(M + name).get("count")) == len(root.find(M + name))
    return data, indexes, root


def font_of(root, index):
    return root.find(M + "fonts")[int(root.find(M + "cellXfs")[index].get("fontId"))]


def test_everything_not_asked_for_survives():
    data, [index], root = add((1, {"bold": True, "wrap": True}))
    font, xf = font_of(root, index), root.find(M + "cellXfs")[index]
    assert [node.tag[len(M):] for node in font] == ["b", "i", "sz", "color", "name"]
    assert font.find(M + "color").attrib == {"theme": "4", "tint": "-0.25"}
    assert xf.get("numFmtId") == "164"
    assert xf.find(M + "alignment").attrib == {"horizontal": "left", "readingOrder": "2", "wrapText": "1"}
    # Phần cũ còn nguyên byte: bỏ chỗ mới thêm là ra lại tệp gốc.
    text = data.decode()
    assert FONTS.split(">", 1)[1].removesuffix("</fonts>") in text and '<extLst><ext uri="x"/></extLst>' in text


def test_equal_formats_are_not_added_twice():
    _, indexes, root = add((0, {"bold": True}), (0, {"bold": True}), (0, {"italic": False}))
    assert indexes[0] == indexes[1] == 2
    assert len(root.find(M + "fonts")) == 3


def test_number_formats_reuse_builtin_and_existing_codes():
    _, indexes, root = add((0, {"numberFormat": "#,##0"}), (0, {"numberFormat": '0.0"kg"'}), (0, {"numberFormat": '0 "<&>"'}))
    xfs = root.find(M + "cellXfs")
    assert [xfs[i].get("numFmtId") for i in indexes] == ["3", "164", "165"]
    assert [n.get("formatCode") for n in root.iter(M + "numFmt")] == ['0.0"kg"', '0 "<&>"']
    assert root.find(M + "numFmts").get("count") == "2"


def test_first_custom_number_format_creates_the_list_in_the_right_place():
    source = BOOK.format(codes="").replace('numFmtId="164"', 'numFmtId="0"').encode()
    _, _, root = add((0, {"numberFormat": "0.000"}), source=source)
    assert [node.tag[len(M):] for node in root][:2] == ["numFmts", "fonts"]


def test_fill_border_and_removal():
    line = {"style": "thin", "color": "333333"}
    _, [index, plain], root = add((1, {"fill": "FFFF00", "left": line, "color": None}), (1, {"horizontal": None, "fill": None}))
    xf = root.find(M + "cellXfs")[index]
    fill = root.find(M + "fills")[int(xf.get("fillId"))][0]
    assert fill.get("patternType") == "solid" and fill.find(M + "fgColor").get("rgb") == "FFFFFF00"
    border = root.find(M + "borders")[int(xf.get("borderId"))]
    assert border.find(M + "left").get("style") == "thin" and not border.find(M + "right").attrib
    assert font_of(root, index).find(M + "color").attrib == {"theme": "1"}  # bỏ màu: về màu chữ mặc định của tệp
    assert root.find(M + "cellXfs")[plain].find(M + "alignment").attrib == {"readingOrder": "2"}


@pytest.mark.parametrize("base,wanted", [(5, {"bold": True}), (-1, {"bold": True}), (0, {}), (0, {"bold": 1}), (0, {"color": "red"}),
                                         (0, {"size": 500}), (0, {"font": ""}), (0, {"numberFormat": "0\n"}), (0, {"lạ": 1}),
                                         (0, {"left": {"style": "wave", "color": "000000"}})])
def test_bad_requests_are_refused(base, wanted):
    with pytest.raises(styles.StyleError):
        styles.add_cell_formats(SOURCE, [{"base": base, "set": wanted}])


@pytest.mark.parametrize("source", [b"", b"<a/>", SOURCE.replace(b"<fonts", b"<!--x--><fonts"), SOURCE.replace(FONTS.encode(), b"")])
def test_strange_styles_are_refused(source):
    with pytest.raises(styles.StyleError):
        styles.add_cell_formats(source, [{"base": 0, "set": {"bold": True}}])


@pytest.mark.parametrize("digit", [7, 8])
def test_every_column_width_reads_back_as_the_same_pixels(digit):
    for pixels in range(1, 2001):
        width = round(pixels / digit * 256) / 256
        written = float(f"{width:.8g}")
        assert math.floor(((256 * written + 128 // digit) / 256) * digit + 1e-6) == pixels


def columns(markup, widths, prefix=""):
    body = f"<worksheet>{prefix}{markup}<sheetData><c><v>&lt;cols></v></c></sheetData></worksheet>".encode()
    root = ET.fromstring(engine_save._with_column_widths(body, widths))
    return [(int(c.get("min")), int(c.get("max")), {k: v for k, v in c.attrib.items() if k not in ("min", "max")}) for c in root.iter("col")]


def test_a_column_is_cut_out_of_its_group():
    group = '<cols><col min="2" max="5" width="9" style="4" hidden="1" bestFit="1"/><col min="8" max="8" width="3"/></cols>'
    old = {"width": "9", "style": "4", "hidden": "1", "bestFit": "1"}
    new = {"width": "20.5", "style": "4", "hidden": "1", "customWidth": "1"}
    assert columns(group, {3: 20.5, 1: 20.5}) == [
        (1, 1, {"width": "20.5", "customWidth": "1"}), (2, 2, old), (3, 3, new), (4, 5, old), (8, 8, {"width": "3"})]


def test_the_first_column_width_creates_the_list():
    assert columns("", {2: 12}) == [(2, 2, {"width": "12", "customWidth": "1"})]


@pytest.mark.parametrize("prefix", ["<!-- <cols></cols> -->", "<cols/>"])
def test_strange_sheets_are_left_to_libreoffice(prefix):
    with pytest.raises(engine_save.EngineSaveFallback):
        columns("", {2: 12}, prefix)


def test_only_a_column_width_never_needs_the_engine(tmp_path):
    source, target = tmp_path / "a.xlsx", tmp_path / "b.xlsx"
    with zipfile.ZipFile(source, "w", zipfile.ZIP_DEFLATED) as package:
        package.writestr("[Content_Types].xml", "<Types/>")
        package.writestr("xl/workbook.xml", '<workbook xmlns:r="u"><sheets><sheet name="S" r:id="r1"/></sheets></workbook>')
        package.writestr("xl/_rels/workbook.xml.rels", '<R><Relationship Id="r1" Target="worksheets/sheet1.xml"/></R>')
        package.writestr("xl/styles.xml", SOURCE)
        package.writestr("xl/worksheets/sheet1.xml", "<worksheet><sheetData/></worksheet>")
        package.writestr("xl/media/a.png", bytes(range(256)) * 50)
    delta = {"cells": [], "recalculated": [], "cleared_cells": [], "layout": {"columns": [{"sheet": "S", "col": "C", "px": 140}]}}
    engine_save.save_cells(None, source=str(source), target=str(target), delta=delta)
    with zipfile.ZipFile(source) as old, zipfile.ZipFile(target) as new:
        assert new.testzip() is None and new.namelist() == old.namelist()
        assert new.read("xl/worksheets/sheet1.xml") == b'<worksheet><cols><col width="20" customWidth="1" min="3" max="3"/></cols><sheetData/></worksheet>'
        assert all(new.read(name) == old.read(name) for name in old.namelist() if "sheet1" not in name)
    delta["layout"]["columns"][0]["sheet"] = "khác"
    with pytest.raises(engine_save.EngineSaveFallback):
        engine_save.save_cells(None, source=str(source), target=str(target), delta=delta)


def test_row_heights_change_only_the_row_tag_and_missing_rows_are_added_in_order():
    body = (b'<worksheet><sheetData><row r="2" ht="15" spans="1:2" customHeight="0"><c r="A2"><v>1</v></c></row><row r="5"/>'
            b"</sheetData><pageMargins/></worksheet>")
    heights = {1: 30, 2: 22.5, 4: 9, 5: 12, 9: 40}
    assert engine_save._with_row_heights(body, heights) == (
        b'<worksheet><sheetData><row r="1" ht="30" customHeight="1"/><row r="2" spans="1:2" ht="22.5" customHeight="1"><c r="A2"><v>1</v></c></row>'
        b'<row r="4" ht="9" customHeight="1"/><row r="5" ht="12" customHeight="1"/><row r="9" ht="40" customHeight="1"/>'
        b"</sheetData><pageMargins/></worksheet>")
    assert engine_save._with_row_heights(b"<worksheet><sheetData/></worksheet>", {3: 30}) == (
        b'<worksheet><sheetData><row r="3" ht="30" customHeight="1"/></sheetData></worksheet>')


def test_merges_are_placed_where_excel_expects_them():
    body = b'<worksheet><sheetData/><autoFilter ref="A1:B2"/>%s<conditionalFormatting/><pageMargins/></worksheet>'
    old = b'<mergeCells count="1"><mergeCell ref="A1:B1"/></mergeCells>'
    one = b'<mergeCells count="1"><mergeCell ref="C1:D1"/></mergeCells>'
    assert engine_save._with_merges(body % b"", {"C1:D1"}, set()) == body % one
    assert engine_save._with_merges(body % old, {"C1:D1"}, {"A1:B1"}) == body % one
    assert engine_save._with_merges(body % old, set(), {"A1:B1"}) == body % b""
    for added, removed in ((set(), {"X1:Y1"}), ({"A1:B1"}, set())):
        with pytest.raises(engine_save.EngineSaveFallback):
            engine_save._with_merges(body % old, added, removed)


@pytest.mark.parametrize("body", [b'<x:worksheet xmlns:x="u"><x:sheetData/></x:worksheet>', b"<worksheet><!-- <row> --><sheetData></sheetData></worksheet>",
                                  b"<worksheet><sheetData><row><c/></row></sheetData></worksheet>"])
def test_unusual_sheets_are_not_edited_as_text(body):
    with pytest.raises(engine_save.EngineSaveFallback):
        engine_save._with_row_heights(body, {4: 30})


@pytest.mark.parametrize("layout", [[1], {"rows": [{"sheet": "S", "row": 0, "px": 20}]}, {"rows": [{"sheet": "S", "row": 1, "px": 600}]},
                                    {"columns": [{"sheet": "S", "col": "a", "px": 20}]}, {"merges": [{"sheet": "S", "range": 'A1:B1"'}]},
                                    {"merges": "A1:B1"}])
def test_bad_layout_is_refused(tmp_path, layout):
    path = tmp_path / "a.xlsx"
    with zipfile.ZipFile(path, "w") as package:
        package.writestr("xl/styles.xml", SOURCE)
    with zipfile.ZipFile(path) as package, pytest.raises(engine_save.EngineSaveFallback):
        engine_save._layout_changes(package, layout)
