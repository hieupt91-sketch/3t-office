"""Fake-stdio coverage for S3-1: mở XLSX qua engine sau cờ (engine_open.py + móc main.py)."""

from __future__ import annotations

import hashlib
import importlib.util
import io
import os
import stat
import subprocess
import sys
import textwrap
import threading
import zipfile
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
CLIENT_PATH = ROOT / "platform" / "ooxml" / "engine_client.py"
OPEN_PATH = ROOT / "platform" / "ooxml" / "engine_open.py"


def load_module(name: str, path: Path):
    sys.modules.pop(name, None)
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


@pytest.fixture(scope="module")
def client_module():
    return load_module("_vno_s3_client_test", CLIENT_PATH)


@pytest.fixture(scope="module")
def open_module():
    return load_module("_vno_s3_open_test", OPEN_PATH)


def fake_engine_script(tmp_path: Path) -> Path:
    script = tmp_path / "fake_engine_s3.py"
    script.write_text(textwrap.dedent("""\
        #!/usr/bin/env python3
        import json, os, sys, time
        mode = os.environ.get("S3_FAKE_MODE", "ok")
        marker = os.environ.get("S3_FAKE_MARKER")
        if marker:
            with open(marker, "w") as fh:
                fh.write("started")
        sheets = [
            {"name": "Bang1", "state": "visible", "kind": "worksheet"},
            {"name": "An", "state": "hidden", "kind": "worksheet"},
            {"name": "Bang2", "state": "visible", "kind": "worksheet"},
        ]
        if mode == "no_visible":
            sheets = [{"name": "An", "state": "hidden", "kind": "worksheet"}]
        if mode == "empty":
            sheets = []
        for line in sys.stdin:
            request = json.loads(line)
            op = request.get("op")
            args = request.get("args", {})
            rid = request["id"]
            def err(code, message):
                print(json.dumps({"id": rid, "ok": False,
                                  "error": {"code": code, "message": message}}), flush=True)
            def ok(result):
                print(json.dumps({"id": rid, "ok": True, "result": result}), flush=True)
            if op == "open":
                if mode == "hang":
                    time.sleep(3)
                if mode == "garbage":
                    print("khong phai json", flush=True)
                    continue
                if mode == "open_error":
                    err("open_failed", "không mở được gói")
                    continue
                ok({"handle": "fake-h1", "kind": "xlsx", "sheets": sheets})
            elif op == "workbook.styles":
                if mode == "styles_error":
                    err("styles_failed", "không đọc được styles")
                    continue
                if mode == "unsupported":
                    ok({"ok": False, "unsupported": ["styles.formats"]})
                    continue
                ok({"count": 2, "formats": [
                    {"numberFormatId": 0, "numberFormat": "General"},
                    {"numberFormatId": 164, "numberFormat": "#,##0"},
                ]})
            elif op == "sheet.layout":
                if mode == "layout_error":
                    err("layout_failed", "không đọc được layout")
                    continue
                features = []
                if mode == "layout_feature":
                    features = ["conditionalFormatting"]
                if mode == "drawing":
                    features = ["drawing"]
                bounds = {"lastRow": 0, "lastColumn": 0} if mode == "empty_bounds" else {"lastRow": 5, "lastColumn": 3}
                result = {
                    "columns": [{"min": 1, "max": 3, "width": 12}],
                    "merges": ["A1:B1"], "frozenRows": 1,
                    "dimension": "A1:C5", "defaultColumnWidth": 8.43,
                    "defaultRowHeight": 15, "rowCount": 5, "lastRow": 5,
                    "unsupportedViewFeatures": features,
                    "rows": [{"r": 2, "height": 30}] if "from" in args else [],
                    "echo": args,
                }
                if args.get("contentBounds"):
                    result["contentBounds"] = bounds
                ok(result)
            elif op == "sheet.readRows":
                if mode == "readrows_error":
                    err("read_failed", "không đọc được hàng")
                    continue
                ok({
                    "cells": [{"ref": "A1", "value": "ok", "style": 0},
                              {"ref": "B2", "value": 42, "style": 1}],
                    "styleRuns": [{"r": 3, "c1": 1, "c2": 3, "style": 1}],
                    "rowCount": 5, "lastRow": 5,
                    "clippedAtColumn": 3, "styleRunsThroughColumn": 3,
                    "echo": args,
                })
            elif op == "sheet.drawings":
                ok({"count": 1, "drawings": [
                    {"index": 0, "kind": "picture", "anchor": "oneCell", "hidden": False},
                ], "echo": args})
            elif op == "sheet.drawingImage":
                ok({"found": True, "base64": "aGk=", "contentType": "image/png",
                    "bytes": 2, "echo": args})
            elif op == "close":
                ok({})
            else:
                ok({})
    """), encoding="utf-8")
    script.chmod(script.stat().st_mode | stat.S_IXUSR)
    return script


def fake_popen(script: Path):
    def launch(_command, **kwargs):
        return subprocess.Popen([sys.executable, str(script)], **kwargs)
    return launch


def make_client(client_module, tmp_path, monkeypatch, mode="ok", timeout=2.0):
    monkeypatch.setenv("S3_FAKE_MODE", mode)
    script = fake_engine_script(tmp_path)
    return client_module.EngineClient(str(script), timeout=timeout, popen=fake_popen(script))


def make_xlsx(tmp_path: Path, *, active_tab: int = 0, sheet1_extra: str = "",
              workbook_extra: str = "", extra_entries: dict | None = None,
              shared_strings: str | None = None, tab_color: bool = False) -> Path:
    workbook_xml = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        f'<bookViews><workbookView activeTab="{active_tab}"/></bookViews>'
        '<sheets>'
        '<sheet name="Bang1" sheetId="1" r:id="rId1"/>'
        '<sheet name="An" sheetId="2" state="hidden" r:id="rId2"/>'
        '<sheet name="Bang2" sheetId="3" r:id="rId3"/>'
        '</sheets>'
        '<definedNames><definedName name="VungGia">Bang1!$A$1:$C$5</definedName>'
        f'{workbook_extra}</definedNames>'
        '<calcPr calcId="191029" fullCalcOnLoad="1"/>'
        '</workbook>'
    )
    rels_xml = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/>'
        '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet3.xml"/>'
        '</Relationships>'
    )

    def sheet_xml(extra: str = "", with_tab_color: bool = False) -> str:
        color = '<tabColor rgb="FFFF0000"/>' if with_tab_color else ""
        return (
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            f'<sheetPr>{color}</sheetPr>'
            '<sheetData><row r="1"><c r="A1" t="s"><v>0</v></c></row></sheetData>'
            f'{extra}</worksheet>'
        )

    target = tmp_path / "book.xlsx"
    with zipfile.ZipFile(target, "w") as package:
        package.writestr("[Content_Types].xml", "<Types/>")
        package.writestr("xl/workbook.xml", workbook_xml)
        package.writestr("xl/_rels/workbook.xml.rels", rels_xml)
        package.writestr("xl/worksheets/sheet1.xml", sheet_xml(sheet1_extra, tab_color))
        package.writestr("xl/worksheets/sheet2.xml", sheet_xml())
        package.writestr("xl/worksheets/sheet3.xml", sheet_xml())
        package.writestr(
            "docProps/core.xml",
            '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties">'
            "<dc:title>Bảng giá</dc:title></cp:coreProperties>",
        )
        if shared_strings is not None:
            package.writestr("xl/sharedStrings.xml", shared_strings)
        for name, content in (extra_entries or {}).items():
            package.writestr(name, content)
    return target


def open_session(open_module, client_module, tmp_path, monkeypatch, mode="ok", timeout=2.0, **xlsx_kwargs):
    book = make_xlsx(tmp_path, **xlsx_kwargs)
    client = make_client(client_module, tmp_path, monkeypatch, mode=mode, timeout=timeout)
    return open_module.open_full_load_detailed(book, client=client)


def test_open_success_payload_shape(open_module, client_module, tmp_path, monkeypatch):
    session, reason = open_session(open_module, client_module, tmp_path, monkeypatch, active_tab=2)
    assert reason is None
    assert session is not None
    try:
        payload = session.payload()
        assert payload["openId"] == session.open_id
        assert payload["activeSheet"] == "Bang2"
        assert payload["styles"]["count"] == 2
        assert set(payload["layouts"]) == {"Bang1", "An", "Bang2"}
        assert payload["contentBoundsBySheet"]["Bang1"] == {"lastRow": 5, "lastColumn": 3}
        first = payload["firstWindow"]
        assert first["sheet"] == "Bang2" and first["r0"] == 1 and first["r1"] == 200
        assert [c["ref"] for c in first["cells"]] == ["A1", "B2"]
        assert first["styleRuns"][0]["c2"] == 3
        assert first["rows"] == [{"r": 2, "height": 30}]
        meta = payload["workbookMeta"]
        assert meta["activeTab"] == 2
        assert meta["definedNames"][0]["name"] == "VungGia"
        assert meta["calcPr"]["fullCalcOnLoad"] == "1"
        assert [s["name"] for s in meta["sheets"]] == ["Bang1", "An", "Bang2"]
        assert "<workbook" in session.ooxml_workbook_xml
        assert "Bảng giá" in session.doc_props["core"]
        assert len(session.fingerprint["sha256"]) == 64
        assert session.fingerprint["sha256"] == hashlib.sha256(session.path.read_bytes()).hexdigest()

        window = session.window("Bang1", 1, 2)
        assert window["ok"] is True
        assert window["cells"][0]["value"] == "ok"
        assert window["rows"] == [{"r": 2, "height": 30}]
        assert session.window("KhongCo", 1, 2)["ok"] is False
    finally:
        session.close()
    assert session.window("Bang1", 1, 2)["ok"] is False


def test_active_tab_hidden_falls_back_to_first_visible(open_module, client_module, tmp_path, monkeypatch):
    session, reason = open_session(open_module, client_module, tmp_path, monkeypatch, active_tab=1)
    assert session is not None, reason
    try:
        assert session.active_sheet == "Bang1"
    finally:
        session.close()


def test_empty_sheet_first_window_still_opens(open_module, client_module, tmp_path, monkeypatch):
    session, reason = open_session(open_module, client_module, tmp_path, monkeypatch, mode="empty_bounds")
    assert session is not None, reason
    try:
        assert session.first_window["cells"] == []
        assert session.first_window["rows"] == [{"r": 2, "height": 30}]
    finally:
        session.close()


def test_tab_color_read_from_sheet_head_without_blocking(open_module, client_module, tmp_path, monkeypatch):
    session, reason = open_session(open_module, client_module, tmp_path, monkeypatch, tab_color=True)
    assert session is not None, reason
    try:
        assert session.layouts["Bang1"]["tabColor"]["rgb"] == "FFFF0000"
    finally:
        session.close()


@pytest.mark.parametrize("mode,expected_reason", [
    ("open_error", "open_failed"),
    ("garbage", "engine_error:JSONDecodeError"),
    ("unsupported", "engine_error:OOXMLUnsupportedError"),
    ("no_visible", "no_visible_sheet"),
    ("empty", "empty_result"),
    ("layout_feature", "feature:conditionalFormatting:Bang1"),
    ("drawing", "drawing:Bang1"),
    ("layout_error", "layout_failed:Bang1"),
    ("styles_error", "styles_failed"),
    ("readrows_error", "first_window_failed"),
])
def test_engine_failures_fall_back(open_module, client_module, tmp_path, monkeypatch, mode, expected_reason):
    session, reason = open_session(open_module, client_module, tmp_path, monkeypatch, mode=mode)
    assert session is None
    assert reason == expected_reason


def test_engine_timeout_falls_back(open_module, client_module, tmp_path, monkeypatch):
    session, reason = open_session(open_module, client_module, tmp_path, monkeypatch, mode="hang", timeout=0.3)
    assert session is None
    assert reason == "engine_error:OOXMLProtocolError"


@pytest.mark.parametrize("xlsx_kwargs,expected_prefix", [
    ({"extra_entries": {"xl/comments1.xml": "<comments/>"}}, "zip:comments"),
    ({"extra_entries": {"xl/threadedComments/threadedComment1.xml": "<x/>"}}, "zip:comments"),
    ({"extra_entries": {"xl/pivotTables/pivotTable1.xml": "<x/>"}}, "zip:pivot"),
    ({"extra_entries": {"xl/pivotCache/pivotCacheDefinition1.xml": "<x/>"}}, "zip:pivot"),
    ({"extra_entries": {"xl/slicers/slicer1.xml": "<x/>"}}, "zip:slicer"),
    ({"extra_entries": {"xl/timelines/timeline1.xml": "<x/>"}}, "zip:slicer"),
    ({"extra_entries": {"xl/externalLinks/externalLink1.xml": "<x/>"}}, "zip:external_links"),
    ({"sheet1_extra": '<sheetData><row r="1"><c r="A1"><f t="array" ref="A1:A2">SUM(B1:B2)</f></c></row></sheetData>'}, "array_formula:Bang1"),
    ({"sheet1_extra": '<sheetProtection sheet="1" password="AB12"/>'}, "sheet_protection:Bang1"),
    ({"sheet1_extra": '<pageSetup paperSize="9" orientation="landscape"/>'}, "page_setup:Bang1"),
    ({"sheet1_extra": '<headerFooter><oddHeader><c>Tiêu đề</c></oddHeader></headerFooter>'}, "header_footer:Bang1"),
    ({"sheet1_extra": '<cols><col min="1" max="1" outlineLevel="1"/></cols>'}, "column_outline:Bang1"),
    ({"sheet1_extra": '<sheetData><row r="1"><c r="A1" t="inlineStr"><is><r><rPr><b/></rPr><t>a</t></r><r><t>b</t></r></is></c></row></sheetData>'}, "rich_text:Bang1"),
    ({"workbook_extra": '<definedName name="_xlnm.Print_Titles" localSheetId="0">Bang1!$1:$1</definedName>'}, "print_titles"),
    ({"sheet1_extra": '<sheetData><row r="2"><c r="A2"><f>1+1</f></c></row></sheetData>'}, "formula_no_cache:Bang1"),
    ({"sheet1_extra": '<sheetData><row r="2"><c r="A2"><f>1+1</f><v /></c></row></sheetData>'}, "formula_no_cache:Bang1"),
    ({"sheet1_extra": '<x:sheetData xmlns:x="u"/>'}, "prefixed_markup:Bang1"),
    ({"sheet1_extra": '<sheetData><row r="2"><c r="A2"><f>YEAR(today())</f><v>2026</v></c></row></sheetData>'}, "volatile_formula:Bang1"),
    ({"shared_strings": '<sst><si><r><rPr><b/></rPr><t>a</t></r><r><t>b</t></r></si></sst>'}, "rich_text"),
])
def test_feature_gate_byte_scans_fall_back(open_module, client_module, tmp_path, monkeypatch, xlsx_kwargs, expected_prefix):
    session, reason = open_session(open_module, client_module, tmp_path, monkeypatch, **xlsx_kwargs)
    assert session is None
    assert reason.startswith(expected_prefix), reason


@pytest.mark.parametrize("extra", [
    '<cols><col min="1" max="1" outlineLevel="0"/></cols>',
    '<sheetData><row r="2"><c r="A2"><f>1+1</f><v>2</v></c></row></sheetData>',
    '<sheetData><row r="2"><c r="A2" t="str"><f>IF(1,"","")</f><v></v></c></row></sheetData>',
    '<sheetData><row r="2"><c r="A2"><f>MYTODAY</f><v>2</v></c></row></sheetData>',
])
def test_harmless_markup_does_not_fall_back(open_module, client_module, tmp_path, monkeypatch, extra):
    session, reason = open_session(open_module, client_module, tmp_path, monkeypatch, sheet1_extra=extra)
    assert session is not None, reason
    session.close()


def test_load_bounds_keep_styled_tail_but_not_the_whole_grid(open_module, client_module, tmp_path, monkeypatch):
    session, reason = open_session(open_module, client_module, tmp_path, monkeypatch)
    assert session is not None, reason
    layout = session.layouts["Bang1"]
    assert session.payload()["loadBoundsBySheet"]["Bang1"] == {"lastRow": 5, "lastColumn": 3}
    layout["dimension"] = "A1:H40"
    assert session._load_bounds("Bang1") == {"lastRow": 40, "lastColumn": 8}
    layout["dimension"] = "A1:XFD1048576"
    assert session._load_bounds("Bang1") == {"lastRow": 2005, "lastColumn": 67}
    layout["dimension"] = None
    assert session._load_bounds("Bang1") == {"lastRow": 5, "lastColumn": 3}
    session.close()


HEAD_BREAKS = '<rowBreaks count="1" manualBreakCount="1"><brk id="4" man="1"/></rowBreaks>'


def test_page_breaks_need_head_reader(open_module, client_module, tmp_path, monkeypatch):
    session, reason = open_session(open_module, client_module, tmp_path, monkeypatch, sheet1_extra=HEAD_BREAKS)
    assert session is None and reason.startswith("page_breaks")
    book = make_xlsx(tmp_path, sheet1_extra=HEAD_BREAKS)
    client = make_client(client_module, tmp_path, monkeypatch)
    head = {"fods": "<x/>", "handled": {}, "pageBreaks": {"Bang1": {"rows": [5], "cols": []}}}
    session, reason = open_module.open_full_load_detailed(book, client=client, read_head=lambda data: head)
    try:
        assert reason is None
        assert session.payload()["head"]["pageBreaks"] == head["pageBreaks"]
    finally:
        session.close()


def test_head_reader_failure_falls_back(open_module, client_module, tmp_path, monkeypatch):
    def broken(_data):
        raise ValueError("hỏng")
    session, reason = open_module.open_full_load_detailed(
        make_xlsx(tmp_path), client=make_client(client_module, tmp_path, monkeypatch), read_head=broken)
    assert session is None and "ValueError" in reason


def test_workbook_protection_falls_back(open_module, client_module, tmp_path, monkeypatch):
    book = make_xlsx(tmp_path)
    raw = book.read_bytes()
    with zipfile.ZipFile(io.BytesIO(raw)) as src:
        entries = {name: src.read(name) for name in src.namelist()}
    entries["xl/workbook.xml"] = entries["xl/workbook.xml"].replace(
        b"<sheets>", b'<workbookProtection workbookPassword="AB12"/><sheets>'
    )
    with zipfile.ZipFile(book, "w") as dst:
        for name, content in entries.items():
            dst.writestr(name, content)
    client = make_client(client_module, tmp_path, monkeypatch)
    session, reason = open_module.open_full_load_detailed(book, client=client)
    assert session is None
    assert reason == "workbook_protection"


def test_client_wrappers_and_timeout_override(client_module, tmp_path, monkeypatch):
    client = make_client(client_module, tmp_path, monkeypatch)
    try:
        opened = client.open(tmp_path / "book.xlsx", lazy=True)
        handle = opened["handle"]
        layout = client.sheet_layout(handle, "Bang1", content_bounds=True)
        assert layout["echo"]["contentBounds"] is True
        assert "from" not in layout["echo"]
        windowed = client.sheet_layout(handle, "Bang1", from_row=3, count=10)
        assert windowed["echo"]["from"] == 3 and windowed["echo"]["count"] == 10
        styles = client.workbook_styles(handle)
        assert styles["count"] == 2
        drawings = client.sheet_drawings(handle, "Bang1")
        assert drawings["drawings"][0]["kind"] == "picture"
        image = client.sheet_drawing_image(handle, "Bang1", 0)
        assert image["found"] is True and image["contentType"] == "image/png"
    finally:
        client.close()

    slow = make_client(client_module, tmp_path, monkeypatch, mode="hang", timeout=5)
    try:
        with pytest.raises(client_module.OOXMLProtocolError, match="0.3"):
            slow.request("open", {"path": "x.xlsx"}, timeout=0.3)
    finally:
        slow.close()


def make_api_stub():
    import main

    api = object.__new__(main.VnOfficeApi)
    api._sheet_open_sessions = {}
    api._sheet_engine_sessions = {}
    api._sheet_open_session_lock = threading.RLock()
    api._last_sheet_open_id = None
    api._current_file_path = None
    api._document_password = None
    api._record_disk_fingerprint = lambda path, fingerprint=None: None
    return api


def test_main_hook_flag_off_never_spawns_engine(tmp_path, monkeypatch):
    monkeypatch.delenv("VNO_OOXML_ENGINE_OPEN", raising=False)
    marker = tmp_path / "engine-started"
    monkeypatch.setenv("S3_FAKE_MARKER", str(marker))
    script = fake_engine_script(tmp_path)
    monkeypatch.setenv("OOXML_ENGINE_PATH", str(script))
    book = make_xlsx(tmp_path)
    api = make_api_stub()
    result = api._try_sheet_engine_open(str(book), "fp", 0.0, "fods")
    assert result is None
    assert not marker.exists()


def test_main_hook_flag_on_opens_and_window_reads(tmp_path, monkeypatch):
    monkeypatch.setenv("VNO_OOXML_ENGINE_OPEN", "1")
    monkeypatch.setenv("S3_FAKE_MODE", "ok")
    marker = tmp_path / "engine-started"
    monkeypatch.setenv("S3_FAKE_MARKER", str(marker))
    script = fake_engine_script(tmp_path)
    monkeypatch.setenv("OOXML_ENGINE_PATH", str(script))
    book = make_xlsx(tmp_path, active_tab=2)
    api = make_api_stub()
    payload = api._try_sheet_engine_open(str(book), "fp", 0.0, "fods")
    assert payload is not None
    assert marker.exists()
    assert payload["status"] == "ok"
    assert payload["enginePayload"]["activeSheet"] == "Bang2"
    assert payload["openId"] == payload["enginePayload"]["openId"]
    assert "ooxmlWorkbookXml" in payload
    assert "ooxmlCorePropertiesXml" in payload
    assert "content" not in payload

    window = api.sheet_engine_window(payload["openId"], "Bang1", 1, 2)
    assert window["ok"] is True
    assert window["cells"][0]["ref"] == "A1"

    assert set(payload["enginePayload"]["xlsxLayouts"]) >= {"Bang1", "Bang2"}

    # Giao diện nạp xong thì trả phiên; trả hai lần vẫn yên.
    assert api.sheet_engine_release(payload["openId"]) == {"ok": True}
    assert api.sheet_engine_release(payload["openId"]) == {"ok": True}
    assert api._sheet_engine_sessions == {}
    assert api.sheet_engine_window(payload["openId"], "Bang1", 1, 2)["ok"] is False
    api._clear_sheet_open_sessions()


def test_main_hook_engine_failure_falls_back_to_none(tmp_path, monkeypatch):
    monkeypatch.setenv("VNO_OOXML_ENGINE_OPEN", "1")
    monkeypatch.setenv("S3_FAKE_MODE", "open_error")
    script = fake_engine_script(tmp_path)
    monkeypatch.setenv("OOXML_ENGINE_PATH", str(script))
    book = make_xlsx(tmp_path)
    api = make_api_stub()
    assert api._try_sheet_engine_open(str(book), "fp", 0.0, "fods") is None
    assert api._sheet_engine_sessions == {}
