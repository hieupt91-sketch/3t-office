#!/usr/bin/env python3
"""Chạy ứng dụng thật (main.py + giao diện) trong trình duyệt thường để kiểm đầu-cuối trên máy không có pywebview.

CHỈ dùng cho kiểm thử: thay module ``webview`` bằng bản giả, phục vụ giao diện tĩnh và chuyển mọi lời gọi
``window.pywebview.api.<hàm>`` thành POST ``/__api/<hàm>`` tới đúng ``VnOfficeApi`` của ứng dụng. Mở/lưu vẫn đi
qua LibreOffice và ooxml-engine thật trên máy này. Chỉ nghe ở 127.0.0.1.

  python scripts/ooxml-e2e/app_bridge.py --app sheet --port 9190
"""

from __future__ import annotations

import argparse
import faulthandler
import json
import os
import sys
import threading
import time
import traceback
import types
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def install_fake_webview() -> None:
    fake = types.ModuleType("webview")
    fake.settings = {}
    fake.OPEN_DIALOG, fake.SAVE_DIALOG, fake.FOLDER_DIALOG = 10, 30, 20
    fake.windows = []
    fake.active_window = lambda: fake.windows[0] if fake.windows else None

    class FakeWindow:
        uid = "e2e"

        def evaluate_js(self, *_args, **_kwargs):
            return None

        def __getattr__(self, _name):
            return lambda *_args, **_kwargs: None

    fake.windows.append(FakeWindow())
    sys.modules["webview"] = fake


def dump_stacks() -> None:
    """Cứ 50 giây in ngăn xếp mọi luồng: kẹt ở đâu thì nhật ký CI thấy ở đó. Chạy trong Python (giữ GIL) nên không đọc
    khung đang đổi như faulthandler.dump_traceback_later."""
    while True:
        time.sleep(50)
        for ident, frame in sys._current_frames().items():
            if ident != threading.get_ident():
                print(f"[luồng {ident}]\n" + "".join(traceback.format_stack(frame)[-8:]), file=sys.stderr, flush=True)


def report_file_holders() -> None:
    """Windows: khi thay tệp bị từ chối, in tiến trình đang giữ tệp đích (Restart Manager) và lúc nào thì hết bị giữ."""
    import ctypes
    from ctypes import wintypes

    class Holder(ctypes.Structure):
        _fields_ = [("pid", wintypes.DWORD), ("started", wintypes.FILETIME), ("name", wintypes.WCHAR * 256),
                    ("service", wintypes.WCHAR * 64), ("kind", ctypes.c_int), ("status", wintypes.ULONG),
                    ("session", wintypes.DWORD), ("restartable", wintypes.BOOL)]

    manager = ctypes.WinDLL("rstrtmgr")
    replace = os.replace

    def holders(path: str) -> list[str]:
        session, key = wintypes.DWORD(), ctypes.create_unicode_buffer(64)
        if manager.RmStartSession(ctypes.byref(session), 0, key):
            return ["không hỏi được"]
        try:
            names = (wintypes.LPCWSTR * 1)(path)
            manager.RmRegisterResources(session, 1, names, 0, None, 0, None)
            needed, count, reasons = wintypes.UINT(), wintypes.UINT(16), wintypes.DWORD()
            found = (Holder * 16)()
            code = manager.RmGetList(session, ctypes.byref(needed), ctypes.byref(count), found, ctypes.byref(reasons))
            return [f"mã {code}"] + [f"{item.name} (pid {item.pid})" for item in found[:count.value]]
        finally:
            manager.RmEndSession(session)

    def traced(source, target, *args, **kwargs):
        started = time.monotonic()
        while True:
            try:
                result = replace(source, target, *args, **kwargs)
                if time.monotonic() - started > 0.3:
                    print(f"[giữ tệp] thay được sau {time.monotonic() - started:.1f} giây", file=sys.stderr, flush=True)
                return result
            except PermissionError as exc:
                waited = time.monotonic() - started
                print(f"[giữ tệp] {waited:.1f} giây, {exc}: {holders(str(target))}, python {os.getpid()}", file=sys.stderr, flush=True)
                if waited > 8:
                    raise
                time.sleep(1)

    os.replace = traced


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--app", default="sheet")
    parser.add_argument("--port", type=int, default=9190)
    options = parser.parse_args()

    if os.environ.get("CI"):
        faulthandler.enable()
        if os.name == "nt":
            report_file_holders()
        threading.Thread(target=dump_stacks, daemon=True).start()
    install_fake_webview()
    sys.path.insert(0, str(ROOT))
    import main as app

    dialog_answers: list[object] = []
    app._create_file_dialog = lambda _window, _kind, **_kwargs: dialog_answers.pop(0) if dialog_answers else None
    api = app.VnOfficeApi(app_kind=options.app)

    class Handler(app._StaticFileHandler):
        def do_POST(self):
            name = self.path.removeprefix("/__api/")
            args = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)) or b"[]")
            if os.environ.get("CI"):
                print(f"[api] {name}", file=sys.stderr, flush=True)
            try:
                if name == "__queue_dialog":
                    dialog_answers.extend(args)
                    body = {"result": True}
                elif name.startswith("_") or not callable(getattr(api, name, None)):
                    body = {"missing": True}
                else:
                    body = {"result": getattr(api, name)(*args)}
            except Exception as exc:  # trả lỗi về trang như pywebview
                traceback.print_exc()
                body = {"error": f"{type(exc).__name__}: {exc}"}
            if os.environ.get("CI"):
                print(f"[api] xong {name}", file=sys.stderr, flush=True)
            data = json.dumps(body, ensure_ascii=False, default=str).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

    server = app._QuietTCPServer(("127.0.0.1", options.port), Handler)
    print(f"READY {options.port}", flush=True)
    server.serve_forever()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
