"""Kiem thu Phase 1 — Luong cap key MIEN PHI qua email + token typ=lic + don hardcode.

Bao phu:
1. free/request hop le -> 200 queued, KHONG lo key tho trong HTTP, key co seats_max=1 source=email_free,
   outbox giu ban ma hoa key (keys_enc) giai ma ra dung key.
2. Honeypot -> 200 trung tinh, khong tao key.
3. Chua cau hinh SMTP -> 503 (fail-closed), khong sinh key mo coi.
4. Gioi han toc do theo IP -> 429.
5. Token mang typ="lic" + mode; verify tu choi token typ="cert" (Phase 2).
6. Da don hardcode STK/MST trong templates.py; template free_key_issued gui thang key.
7. Sau khi gui SMTP thanh cong, keys_enc bi xoa khoi outbox.
"""

from __future__ import annotations

import base64
import json
import sqlite3
import time
from pathlib import Path

import pytest
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ed25519
from fastapi.testclient import TestClient

from app import Settings, create_app
import license as lic_mod
from emails.service import decrypt_payload


SECRET = "a" * 32


def _settings(tmp_path: Path, priv_b64: str) -> Settings:
    data_dir = tmp_path / "data"
    updates_dir = tmp_path / "updates"
    (updates_dir / "channels").mkdir(parents=True, exist_ok=True)
    (updates_dir / "channels" / "pilot.json").write_text(
        json.dumps({"channel": "pilot", "version": "0.9.33"}), encoding="utf-8"
    )
    return Settings(
        data_dir=data_dir,
        updates_dir=updates_dir,
        reports_dir=tmp_path / "reports",
        backups_dir=tmp_path / "backups",
        logs_dir=tmp_path / "logs",
        install_token_secret=SECRET,
        admin_username="admin_owner",
        admin_password="secretpassword123",
        product="3t-office",
        license_signing_key=priv_b64,
    )


def _gen_key_b64() -> tuple[str, ed25519.Ed25519PrivateKey]:
    priv = ed25519.Ed25519PrivateKey.generate()
    raw = priv.private_bytes(
        encoding=serialization.Encoding.Raw,
        format=serialization.PrivateFormat.Raw,
        encryption_algorithm=serialization.NoEncryption(),
    )
    return base64.b64encode(raw).decode("ascii"), priv


@pytest.fixture
def free_env(tmp_path: Path, monkeypatch):
    """App voi SMTP da cau hinh (is_configured=True) de thu luong free/request."""
    monkeypatch.setenv("SMTP_HOST", "localhost")
    monkeypatch.setenv("SMTP_PORT", "2525")
    monkeypatch.delenv("FREE_EMAIL_FLOW_ENABLED", raising=False)
    priv_b64, priv = _gen_key_b64()
    settings = _settings(tmp_path, priv_b64)
    app = create_app(settings)
    client = TestClient(app, base_url="https://testserver")
    return {
        "client": client,
        "db_path": settings.data_dir / "3t-office-cloud.sqlite3",
        "priv": priv,
    }


def _db(db_path) -> sqlite3.Connection:
    conn = sqlite3.connect(db_path)
    conn.row_factory = sqlite3.Row
    return conn


# ---------------------------------------------------------------------------


def test_free_request_happy_path_no_raw_key(free_env):
    client = free_env["client"]
    db_path = free_env["db_path"]
    email = "nguoidung@example.vn"

    r = client.post(
        "/api/v1/license/free/request",
        json={"email": email},
        headers={"CF-Connecting-IP": "203.0.113.10"},
    )
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["ok"] is True
    assert body["status"] == "queued"
    # KHONG lo key tho (3TO-...) trong HTTP response.
    assert "3TO-" not in r.text

    with _db(db_path) as conn:
        krow = conn.execute(
            "SELECT key_hash, seats_max, status, source, email FROM license_keys WHERE email = ?",
            (email,),
        ).fetchone()
        assert krow is not None
        assert krow["seats_max"] == 1
        assert krow["status"] == "active"
        assert krow["source"] == "email_free"

        orow = conn.execute(
            "SELECT payload_json, template, status FROM email_outbox WHERE to_email = ?",
            (email,),
        ).fetchone()
        assert orow is not None
        assert orow["template"] == "free_key_issued"
        payload = json.loads(orow["payload_json"])
        # Key tho khong nam ro trong outbox, chi co ban ma hoa keys_enc.
        assert "keys_enc" in payload
        dec = decrypt_payload(payload["keys_enc"], SECRET)
        assert dec is not None
        raw_key = dec["raw_keys"][0]
        # Key giai ma ra khop voi hash da luu.
        assert lic_mod.hash_key(raw_key) == krow["key_hash"]
        assert lic_mod.normalize_and_validate_key(raw_key) == raw_key


def test_free_request_honeypot_neutral(free_env):
    client = free_env["client"]
    db_path = free_env["db_path"]
    r = client.post(
        "/api/v1/license/free/request",
        json={"email": "bot@example.vn", "website": "http://spam.example"},
        headers={"CF-Connecting-IP": "203.0.113.11"},
    )
    assert r.status_code == 200
    assert r.json()["status"] == "queued"
    with _db(db_path) as conn:
        n = conn.execute("SELECT COUNT(*) FROM license_keys WHERE email = ?", ("bot@example.vn",)).fetchone()[0]
        assert n == 0


def test_free_request_fail_closed_without_smtp(tmp_path, monkeypatch):
    monkeypatch.delenv("SMTP_HOST", raising=False)
    monkeypatch.delenv("SMTP_PORT", raising=False)
    priv_b64, _ = _gen_key_b64()
    settings = _settings(tmp_path, priv_b64)
    app = create_app(settings)
    client = TestClient(app, base_url="https://testserver")

    r = client.post(
        "/api/v1/license/free/request",
        json={"email": "khach@example.vn"},
        headers={"CF-Connecting-IP": "203.0.113.12"},
    )
    assert r.status_code == 503
    assert r.json()["error"] == "email_service_unavailable"
    with _db(settings.data_dir / "3t-office-cloud.sqlite3") as conn:
        n = conn.execute("SELECT COUNT(*) FROM license_keys").fetchone()[0]
        assert n == 0


def test_free_request_rate_limited_by_ip(free_env):
    client = free_env["client"]
    ip = "203.0.113.20"
    codes = []
    for i in range(7):
        r = client.post(
            "/api/v1/license/free/request",
            json={"email": f"u{i}@example.vn"},
            headers={"CF-Connecting-IP": ip},
        )
        codes.append(r.status_code)
    # Nguong IP = 5/cua so -> phai co 429 xuat hien.
    assert 429 in codes
    assert codes.count(200) <= 5


def test_token_typ_lic_and_reject_cert(free_env):
    priv = free_env["priv"]
    pub = priv.public_key()
    token, _ = lic_mod.issue_license_token(
        priv, license_id="lid-1", device_fingerprint="fp12345678", key_hint="WXYZ"
    )
    payload = lic_mod.verify_license_token(token, pub)
    assert payload is not None
    assert payload["typ"] == "lic"
    assert payload.get("mode") == "offline_perpetual"

    # Token loai "cert" (Phase 2) phai bi tu choi.
    cert_token, _ = lic_mod.issue_license_token(
        priv, license_id="lid-1", device_fingerprint="fp12345678", key_hint="WXYZ", typ="cert"
    )
    assert lic_mod.verify_license_token(cert_token, pub) is None


def test_no_hardcoded_bank_in_templates_and_free_template():
    tpl_src = (Path(__file__).resolve().parents[1] / "emails" / "templates.py").read_text(encoding="utf-8")
    assert "3101126773" not in tpl_src
    assert "CONG TY TNHH DT CN VA XL 3T" not in tpl_src

    from emails.templates import render_template
    subject, body = render_template("free_key_issued", {"key_hint": "WXYZ"}, raw_keys=["3TO-ABCDE-FGHJK-MNPQR-STVWX"])
    assert "3TO-ABCDE-FGHJK-MNPQR-STVWX" in body
    assert "MIỄN PHÍ" in body


def test_keys_enc_wiped_after_send(free_env, monkeypatch):
    client = free_env["client"]
    db_path = free_env["db_path"]
    email = "wipe@example.vn"
    r = client.post(
        "/api/v1/license/free/request",
        json={"email": email},
        headers={"CF-Connecting-IP": "203.0.113.30"},
    )
    assert r.status_code == 200

    # Gia lap gui SMTP thanh cong (khong ket noi mang that).
    from emails.service import EmailService
    monkeypatch.setattr(EmailService, "send_smtp_message", lambda self, to, subj, body: None)
    monkeypatch.setattr(EmailService, "is_configured", property(lambda self: True))

    svc = EmailService(smtp_host="localhost", smtp_port=2525)
    with sqlite3.connect(db_path) as conn:
        conn.row_factory = sqlite3.Row
        res = svc.dispatch_queued_emails(conn, encryption_secret=SECRET)
        assert res["sent"] >= 1

    with _db(db_path) as conn:
        orow = conn.execute(
            "SELECT payload_json, status FROM email_outbox WHERE to_email = ?", (email,)
        ).fetchone()
        assert orow["status"] == "sent"
        payload = json.loads(orow["payload_json"])
        assert "keys_enc" not in payload
