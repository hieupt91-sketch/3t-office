"""W3: lưu XLSX qua engine bằng danh sách ô đã đổi (engine_save.py + móc main.py), dùng engine giả."""

import importlib.util
import os
import sys
import zipfile
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
_spec = importlib.util.spec_from_file_location("_vno_engine_save_test", ROOT / "platform" / "ooxml" / "engine_save.py")
engine_save = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(engine_save)

SHEET = "xl/worksheets/sheet1.xml"


def package(path, sheet="<worksheet/>", drop=()):
    parts = {"[Content_Types].xml": "<Types/>", "xl/workbook.xml": "<workbook/>", SHEET: sheet, "xl/charts/chart1.xml": "<c/>"}
    with zipfile.ZipFile(path, "w") as target:
        for name, body in parts.items():
            if name not in drop:
                target.writestr(name, body)


class FakeClient:
    def __init__(self, path="patch", changed=(SHEET,), drop=(), ok=True, formulas=None):
        self.calls, self.path, self.changed, self.drop, self.ok = [], path, list(changed), drop, ok
        self.formulas = formulas or {}
        self.closed = False

    def request(self, op, params, timeout=None):
        self.calls.append((op, params))
        if op == "open":
            return {"ok": True, "handle": "h1"}
        if op == "sheet.readRows":
            return {"ok": True, "cells": [{"ref": ref, "formula": text} for ref, text in self.formulas.items()]}
        if op == "xlsx.save":
            if not self.ok:
                return {"ok": False, "code": "unsupported"}
            package(params["target_path"], "<worksheet>new</worksheet>", self.drop)
            return {"ok": True, "path": self.path, "changedParts": self.changed}
        return {"ok": True}

    def close(self):
        self.closed = True


DELTA = {"cells": [{"sheet": "S", "ref": "A1", "value": 5, "type": "number"}], "recalculated": [], "cleared_cells": []}


def run(tmp_path, client, delta=DELTA, sheet="<worksheet/>"):
    source, target = tmp_path / "a.xlsx", tmp_path / "out.xlsx"
    package(source, sheet)
    return engine_save.save_cells(client, source=str(source), target=str(target), delta=delta)


def reason(tmp_path, client, **kwargs):
    with pytest.raises(engine_save.EngineSaveFallback) as caught:
        run(tmp_path, client, **kwargs)
    return caught.value.reason


def test_only_changed_cells_are_sent(tmp_path):
    client = FakeClient()
    assert run(tmp_path, client) == {"path": "patch", "changedParts": [SHEET]}
    assert [op for op, _ in client.calls] == ["xlsx.save"]
    assert client.calls[0][1]["delta"] == {"cells": DELTA["cells"], "cleared_cells": [], "structural_ops": []}


def test_recalculated_cells_keep_the_formula_text_of_the_file(tmp_path):
    client = FakeClient(formulas={"B2": "_xlfn.XLOOKUP(A1,C:C,D:D)"})
    delta = {"cells": [], "recalculated": [{"sheet": "S", "ref": "B2", "cached": 7, "cachedType": "number"}]}
    run(tmp_path, client, delta)
    assert client.calls[-1][1]["delta"]["cells"] == [
        {"sheet": "S", "ref": "B2", "formula": "_xlfn.XLOOKUP(A1,C:C,D:D)", "cached": 7, "cachedType": "number"}]
    assert ("close", {"handle": "h1"}) in client.calls


def test_anything_uncertain_falls_back(tmp_path):
    recalculated = {"recalculated": [{"sheet": "S", "ref": "B2", "cached": 7}]}
    assert reason(tmp_path, FakeClient(), delta=recalculated) == "source_formula_missing"
    assert reason(tmp_path, FakeClient(), delta={}) == "nothing_changed"
    assert reason(tmp_path, FakeClient(), delta={"cells": [{"sheet": "S", "ref": "A0"}]}) == "delta_invalid"
    assert reason(tmp_path, FakeClient(), delta={"cells": "x"}) == "delta_invalid"
    assert reason(tmp_path, FakeClient(ok=False)) == "engine_refused:unsupported"
    assert reason(tmp_path, FakeClient(drop=("xl/charts/chart1.xml",))) == "verify_lost_parts"
    assert reason(tmp_path, FakeClient(changed=("xl/styles.xml",))) == "verify_unexpected_part"


def test_array_formula_sheet_is_only_saved_by_the_patch_path(tmp_path):
    sheet = '<worksheet><c><f t="array" ref="A1:A2">B1:B2</f></c></worksheet>'
    assert reason(tmp_path, FakeClient(path="dom"), sheet=sheet) == "array_formula"
    assert run(tmp_path, FakeClient(path="patch"), sheet=sheet)["path"] == "patch"


WORKBOOK = ('<workbook xmlns="m" xmlns:r="rel"><bookViews><workbookView xWindow="1"{tab}/></bookViews><sheets>'
            '<sheet name="Một" r:id="r1"/><sheet name="A &amp; B" r:id="r2"/><sheet name="Ẩn" state="hidden" r:id="r3"/>'
            '</sheets></workbook>')
RELS = "<Relationships>" + "".join(f'<Relationship Id="r{n}" Target="worksheets/sheet{n}.xml"/>' for n in (1, 2, 3)) + "</Relationships>"


def tabbed(path, tab="", view2='<sheetViews><sheetView workbookViewId="0"><pane/></sheetView></sheetViews>'):
    sheets = ['<sheetViews><sheetView tabSelected="1" workbookViewId="0"/></sheetViews>', view2, view2]
    with zipfile.ZipFile(path, "w") as package_file:
        package_file.writestr("xl/workbook.xml", WORKBOOK.format(tab=tab))
        package_file.writestr("xl/_rels/workbook.xml.rels", RELS)
        for number, views in enumerate(sheets, 1):
            package_file.writestr(f"xl/worksheets/sheet{number}.xml",
                                  f'<worksheet>{views}<sheetData><c t="str"><v> tabSelected="1"</v></c></sheetData></worksheet>')
    return path


def test_the_open_sheet_is_kept(tmp_path):
    path = tabbed(tmp_path / "t.xlsx")
    engine_save._finish_package(str(path), "A & B", None)
    with zipfile.ZipFile(path) as saved:
        assert 'activeTab="1"' in saved.read("xl/workbook.xml").decode()
        first, second, third = (saved.read(f"xl/worksheets/sheet{n}.xml").decode() for n in (1, 2, 3))
    assert '<sheetView workbookViewId="0"/>' in first and '<sheetView workbookViewId="0" tabSelected="1"><pane/>' in second
    assert first.count('tabSelected="1"') == 1 and third.count("tabSelected") == 1  # chữ trong ô không bị đụng tới
    assert [item.name for item in tmp_path.iterdir()] == ["t.xlsx"]


@pytest.mark.parametrize("name,tab", [("Một", ""), ("A & B", ' activeTab="1"'), ("Ẩn", ""), ("không có", ""), (None, "")])
def test_the_file_is_untouched_when_the_open_sheet_needs_no_change(tmp_path, name, tab):
    path = tabbed(tmp_path / "t.xlsx", tab)
    before = path.read_bytes()
    engine_save._finish_package(str(path), name, None)
    assert path.read_bytes() == before


def test_a_sheet_without_a_view_keeps_the_old_open_sheet(tmp_path):
    path = tabbed(tmp_path / "t.xlsx", view2="")
    before = path.read_bytes()
    engine_save._finish_package(str(path), "A & B", None)
    assert path.read_bytes() == before


def test_far_apart_rows_are_read_in_separate_windows():
    assert engine_save._windows([5, 1, 40, 900, 901]) == [(1, 40), (900, 901)]


@pytest.mark.parametrize("value,expected", [("", False), ("0", False), ("off", False), ("1", True), ("true", True)])
def test_flag_is_off_by_default(monkeypatch, value, expected):
    monkeypatch.setenv("VNO_OOXML_ENGINE", value)
    assert engine_save.engine_save_enabled() is expected


@pytest.fixture
def api(tmp_path, monkeypatch):
    main = pytest.importorskip("main")
    monkeypatch.setattr(main, "_user_data_dir", lambda: tmp_path / "data")
    (tmp_path / "data").mkdir()
    instance = main.VnOfficeApi(app_kind="sheet")
    fake = FakeClient()
    client_module = main._load_local_module("vno_ooxml_engine_client", main._OOXML_ENGINE_CLIENT_PATH)
    monkeypatch.setattr(client_module, "EngineClient", lambda path: fake)
    monkeypatch.setattr(client_module, "find_engine_path", lambda: "engine")
    monkeypatch.setattr(instance, "_sheet_engine_save_ready", lambda: True)
    monkeypatch.setattr(main, "_verify_saved_file", lambda path: None)
    instance._book = tmp_path / "so.xlsx"
    package(instance._book)
    instance.fake = fake
    return instance


def test_main_replaces_the_file_and_closes_the_engine(api):
    api._record_disk_fingerprint(str(api._book))
    result = api.save_sheet_cells_in_place(DELTA, str(api._book))
    assert result["status"] == "ok" and result["engine"] is True
    assert zipfile.ZipFile(api._book).read(SHEET) == b"<worksheet>new</worksheet>"
    assert api.fake.closed
    # Lần lưu kế tiếp không được tưởng chính mình là người khác sửa tệp.
    assert api.save_sheet_cells_in_place(DELTA, str(api._book))["status"] == "ok"


def test_main_never_patches_a_file_it_did_not_open(api):
    before = api._book.read_bytes()
    assert api.save_sheet_cells_in_place(DELTA, str(api._book)) == {"status": "fallback", "reason": "unknown_source"}
    assert api._book.read_bytes() == before


def test_main_reports_a_file_changed_by_someone_else(api):
    api._record_disk_fingerprint(str(api._book))
    package(api._book, "<worksheet>nguoi khac sua</worksheet>")
    os.utime(api._book, (1, 1))
    before = api._book.read_bytes()
    assert api.save_sheet_cells_in_place(DELTA, str(api._book))["status"] == "external_change"
    assert api._book.read_bytes() == before


def test_main_leaves_the_file_alone_when_the_engine_fails(api):
    api._record_disk_fingerprint(str(api._book))
    before = api._book.read_bytes()
    api.fake.ok = False
    assert api.save_sheet_cells_in_place(DELTA, str(api._book))["status"] == "fallback"
    assert api._book.read_bytes() == before


def test_flag_off_never_starts_the_engine(tmp_path, monkeypatch):
    main = pytest.importorskip("main")
    monkeypatch.delenv("VNO_OOXML_ENGINE", raising=False)
    book = tmp_path / "so.xlsx"
    package(book)
    assert main.VnOfficeApi(app_kind="sheet").save_sheet_cells_in_place(DELTA, str(book)) == {
        "status": "fallback", "reason": "disabled"}
