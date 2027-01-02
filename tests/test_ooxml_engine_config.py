"""Khóa ``ooxmlEngine`` của vnoffice-config.json bật engine cho bản cài thử; mặc định và biến môi trường vẫn được tôn trọng."""

import json
import re
from pathlib import Path

import pytest

import main

ROOT = Path(__file__).resolve().parents[1]
FLAGS = ("VNO_OOXML_ENGINE_OPEN", "VNO_OOXML_ENGINE")


def _apply(monkeypatch, tmp_path, text, **environment):
    import os
    for name in FLAGS:
        monkeypatch.setenv(name, "")  # để monkeypatch trả lại giá trị cũ sau bài kiểm
        monkeypatch.delenv(name)
    for name, value in environment.items():
        monkeypatch.setenv(name, value)
    path = tmp_path / "vnoffice-config.json"
    if text is not None:
        path.write_text(text, encoding="utf-8")
    main._apply_ooxml_engine_config(path)
    return tuple(os.environ.get(name) for name in FLAGS)


@pytest.mark.parametrize("text", [None, "", "[]", "{hỏng", "{}", '{"ooxmlEngine": true}', '{"ooxmlEngine": {"open": "false", "save": 1}}'])
def test_engine_stays_off_without_an_explicit_true(monkeypatch, tmp_path, text):
    assert _apply(monkeypatch, tmp_path, text) == (None, None)


def test_open_and_save_are_switched_separately(monkeypatch, tmp_path):
    assert _apply(monkeypatch, tmp_path, '{"ooxmlEngine": {"save": true}}') == (None, "1")
    # PowerShell 5.1 và Notepad có thể ghi BOM.
    assert _apply(monkeypatch, tmp_path, '\ufeff{"ooxmlEngine": {"open": true, "save": true}}') == ("1", "1")


def test_environment_wins_over_the_config(monkeypatch, tmp_path):
    text = json.dumps({"ooxmlEngine": {"open": True, "save": True}})
    assert _apply(monkeypatch, tmp_path, text, VNO_OOXML_ENGINE="0", VNO_OOXML_ENGINE_OPEN="0") == ("0", "0")


def test_released_builds_never_switch_the_engine_on():
    assert "ooxmlEngine" not in json.loads((ROOT / "vnoffice-config.example.json").read_text(encoding="utf-8"))
    release = (ROOT / "scripts/release/release-pilot.ps1").read_text(encoding="utf-8")
    assert "OoxmlEngineDir" in release and "OoxmlEngineTrial" not in release
    build = (ROOT / "scripts/build-pilot.ps1").read_text(encoding="utf-8")
    assert re.search(r'if \(\$OoxmlEngineTrial\) \{ \$config\["ooxmlEngine"\]', build)


def test_local_server_starts_without_looking_up_the_host_name(monkeypatch):
    """Tra ngược 127.0.0.1 làm ứng dụng đứng 35 giây lúc khởi động trên máy macOS không có DNS ngược."""
    import socket

    def lookup(*_args):
        raise AssertionError("không được tra tên máy")

    monkeypatch.setattr(socket, "getfqdn", lookup)
    server, port = main._start_static_server()
    server.shutdown()
    server.server_close()
    assert server.server_port == port


def test_vietnamese_log_lines_never_break_an_operation(monkeypatch):
    """Bản cài Windows: stderr là devnull cp1252; dòng cảnh báo có tên trang tính tiếng Việt từng làm việc mở tệp kẹt mãi."""
    import io
    import logging
    import sys

    for name in ("stdout", "stderr"):
        monkeypatch.setattr(sys, name, io.TextIOWrapper(io.BytesIO(), encoding="cp1252"))
    main._make_console_output_safe()
    print("Dữ liệu")
    handler = logging.StreamHandler(sys.stderr)
    handler.handle(logging.LogRecord("vnoffice", logging.WARNING, "", 0, "drawing:Dữ liệu", None, None))
    monkeypatch.setattr(sys, "stdout", None)
    main._make_console_output_safe()
