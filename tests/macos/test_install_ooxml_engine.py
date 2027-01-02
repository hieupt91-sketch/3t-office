"""Bước đưa ooxml-engine vào gói ứng dụng macOS: kiểm mã băm, thử engine trước khi thay bản đang có."""

from __future__ import annotations

import hashlib
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "ports/macos/scripts/install-ooxml-engine.sh"
pytestmark = pytest.mark.skipif(sys.platform != "linux" or not shutil.which("bash"), reason="bản macOS thật được kiểm ở engine-binaries.yml")


def _setup(tmp_path: Path, smoke_code: int = 0):
    engine = tmp_path / "tải về" / "ooxml-engine"
    engine.parent.mkdir()
    engine.write_bytes(b"#!/bin/sh\nexit 0\n")
    engine.chmod(0o644)
    digest = hashlib.sha256(engine.read_bytes()).hexdigest()
    engine.with_name("ooxml-engine.sha256").write_text(f"{digest}  ooxml-engine\n", encoding="utf-8")
    app = tmp_path / "Ứng dụng" / "app"
    app.mkdir(parents=True)
    (app / "main.py").write_text("", encoding="utf-8")
    python = tmp_path / "python-gia"
    python.write_text(f'#!/bin/sh\necho "$@" > "{tmp_path}/goi"\nexit {smoke_code}\n', encoding="utf-8")
    python.chmod(0o755)
    return engine, app, python


def _run(engine: Path, app: Path, python: Path, *extra: str):
    return subprocess.run(["bash", str(SCRIPT), "--engine", str(engine), "--app-root", str(app), "--python", str(python), *extra],
                          capture_output=True, text=True, encoding="utf-8")


def test_engine_lands_where_the_app_looks_for_it(tmp_path):
    engine, app, python = _setup(tmp_path)
    result = _run(engine, app, python)
    assert result.returncode == 0, result.stderr
    assert os.access(app / "bin/ooxml-engine", os.X_OK)
    assert [item.name for item in (app / "bin").iterdir()] == ["ooxml-engine"]
    assert "ooxml_engine_smoke.py --engine" in (tmp_path / "goi").read_text(encoding="utf-8")
    sys.path.insert(0, str(ROOT))
    from importlib import util
    spec = util.spec_from_file_location("engine_client_for_test", ROOT / "platform/ooxml/engine_client.py")
    client = util.module_from_spec(spec)
    spec.loader.exec_module(client)
    if not os.environ.get("OOXML_ENGINE_PATH"):
        assert client.find_engine_path(app) == str((app / "bin/ooxml-engine").resolve())


def test_wrong_checksum_or_failed_smoke_keeps_the_current_engine(tmp_path):
    engine, app, python = _setup(tmp_path, smoke_code=1)
    (app / "bin").mkdir()
    (app / "bin/ooxml-engine").write_text("bản cũ", encoding="utf-8")
    assert _run(engine, app, python).returncode != 0
    engine.write_bytes(b"bi sua")
    result = _run(engine, app, python)
    assert result.returncode == 3 and "SHA-256" in result.stderr
    assert (app / "bin/ooxml-engine").read_text(encoding="utf-8") == "bản cũ"
    assert [item.name for item in (app / "bin").iterdir()] == ["ooxml-engine"]


def test_missing_checksum_is_refused(tmp_path):
    engine, app, python = _setup(tmp_path)
    engine.with_name("ooxml-engine.sha256").unlink()
    assert _run(engine, app, python).returncode == 2
    assert not (app / "bin").exists()


def test_trial_turns_the_engine_on_and_keeps_other_settings(tmp_path):
    engine, app, python = _setup(tmp_path)
    python.write_text(f'#!/bin/sh\ncase "$*" in *ooxml_engine_smoke.py*) exit 0;; esac\nexec "{sys.executable}" "$@"\n', encoding="utf-8")
    config = app / "vnoffice-config.json"
    config.write_text('{"update": {"channel": "pilot"}}', encoding="utf-8")
    assert _run(engine, app, python).returncode == 0
    assert "ooxmlEngine" not in config.read_text(encoding="utf-8")
    assert _run(engine, app, python, "--trial").returncode == 0
    assert json.loads(config.read_text(encoding="utf-8")) == {"update": {"channel": "pilot"}, "ooxmlEngine": {"open": True, "save": True}}
