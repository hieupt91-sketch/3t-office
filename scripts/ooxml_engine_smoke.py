#!/usr/bin/env python3
"""Kiểm nhanh `ooxml-engine` đã dựng (Windows/macOS/Linux, chỉ thư viện chuẩn Python, không mạng).

Chạy một loạt thao tác THẬT qua giao thức stdio trên fixture của kho và kiểm kết quả — để biết bản dựng/đóng gói chạy được trên
máy này (thiếu DLL, sai kiến trúc, lỗi mã hóa đường dẫn, …) trước khi đo hay tích hợp:
  xlsx: mở lười, đọc theo `range`, bố cục + `contentBounds`, định dạng, `xlsx.save` (ghi chuỗi + xóa ô) rồi đọc lại bằng engine
        (gồm tệp `<sst/>` tự đóng và tệp tiền tố `x:` + BOM từng làm đường lười thất bại);
  docx: mở, đọc cửa sổ, `docx.save` rồi đọc lại;  pptx: mở, đọc slide.
Không sửa tệp nguồn (lưu ra thư mục tạm). Mã thoát 0 = mọi kiểm đạt.

  python scripts/ooxml_engine_smoke.py --engine path/to/ooxml-engine[.exe] [--fixtures <thư mục Fixtures>]
"""
import argparse, json, os, platform, shutil, subprocess, sys, tempfile, time, zipfile
from pathlib import Path

# Console Windows mặc định dùng cp1252 nên in tiếng Việt lỗi UnicodeEncodeError; ép UTF-8 (thay ký tự không in được thay vì sập).
for _stream in (sys.stdout, sys.stderr):
    try:
        _stream.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

DEFAULT_FIXTURES = Path(__file__).resolve().parents[1] / "ports/ios/OOXMLKit/Tests/OOXMLTestSupport/Fixtures"


class Engine:
    def __init__(self, exe):
        self.p = subprocess.Popen([exe], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                  text=True, encoding="utf-8", bufsize=1)
        self.n = 0

    def call(self, op, **args):
        self.n += 1
        self.p.stdin.write(json.dumps({"id": self.n, "op": op, "args": args}, ensure_ascii=False) + "\n")
        self.p.stdin.flush()
        line = self.p.stdout.readline()
        if not line:
            raise RuntimeError(f"engine đóng kết nối (stderr: {self.p.stderr.read()[:300]})")
        r = json.loads(line)
        if not r.get("ok"):
            raise RuntimeError(f"{op}: {r.get('error') or r}")
        return r["result"]

    def close(self):
        try:
            self.p.stdin.close(); self.p.wait(timeout=10)
        except Exception:
            self.p.kill()


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--engine", required=True)
    ap.add_argument("--fixtures", default=str(DEFAULT_FIXTURES))
    a = ap.parse_args()
    fx = Path(a.fixtures)
    tmp = Path(tempfile.mkdtemp(prefix="ooxml-smoke-"))
    results = []

    def check(name, fn):
        t = time.perf_counter()
        try:
            detail = fn() or ""
            results.append((name, True, (time.perf_counter() - t) * 1000, detail))
        except Exception as ex:
            results.append((name, False, (time.perf_counter() - t) * 1000, f"{type(ex).__name__}: {ex}"))

    exe = str(Path(a.engine))
    print(f"engine: {exe} ({Path(exe).stat().st_size / 1048576:.1f} MB) — {platform.system()} {platform.machine()}, Python {platform.python_version()}")

    def xlsx_case(name, sheet_name=None):
        src = fx / "xlsx" / name
        def run():
            e = Engine(exe)
            try:
                info = e.call("open", path=str(src), lazy=True)
                h = info["handle"]
                sheet = sheet_name or info["sheets"][0]["name"]
                rows = e.call("sheet.readRows", handle=h, sheetIndex=0, range="A1:H20")
                if not rows["cells"]:
                    raise AssertionError("readRows không trả ô nào")
                lay = e.call("sheet.layout", handle=h, sheetIndex=0, contentBounds=True)
                if lay["contentBounds"]["lastRow"] <= 0:
                    raise AssertionError("contentBounds rỗng")
                st = e.call("workbook.styles", handle=h)
                dst = tmp / f"out-{name}"
                res = e.call("xlsx.save", source_document_path=str(src), target_path=str(dst), delta={
                    "cells": [{"sheet": sheet, "ref": "Z2", "value": "Việt Nam <&>", "type": "string"}],
                    "cleared_cells": [{"sheet": sheet, "range": "B3"}]})
                if zipfile.ZipFile(dst).testzip() is not None:
                    raise AssertionError("testzip lỗi")
                h2 = e.call("open", path=str(dst), lazy=True)["handle"]
                back = e.call("sheet.readRows", handle=h2, sheetIndex=0, range="Z2:Z2")["cells"]
                if not back or back[0]["value"].get("v") != "Việt Nam <&>":
                    raise AssertionError(f"đọc lại không khớp: {back}")
                return f"path={res.get('path')}, {len(rows['cells'])} ô, {st['count']} định dạng"
            finally:
                e.close()
        return run

    for name in ("lazy-empty-sst.xlsx", "lazy-prefixed-bom.xlsx", "rich-excel.xlsx"):
        if (fx / "xlsx" / name).exists():
            check(f"xlsx {name}", xlsx_case(name))
    if (fx / "real" / "sample-sheet.xlsx").exists():
        src = fx / "real" / "sample-sheet.xlsx"
        def real_xlsx():
            e = Engine(exe)
            try:
                h = e.call("open", path=str(src), lazy=True)["handle"]
                return f"{len(e.call('sheet.readRows', handle=h, sheetIndex=0, **{'from': 1, 'count': 20})['cells'])} ô"
            finally:
                e.close()
        check("xlsx real/sample-sheet.xlsx", real_xlsx)

    if (fx / "docx" / "rich-word.docx").exists():
        src = fx / "docx" / "rich-word.docx"
        def docx_case():
            e = Engine(exe)
            try:
                h = e.call("open", path=str(src))["handle"]
                total = e.call("doc.read", handle=h, **{"from": 0, "count": 3})["total"]
                dst = tmp / "out.docx"
                e.call("docx.save", source_document_path=str(src), target_path=str(dst),
                       delta={"paragraphs": [{"op": "setText", "index": 0, "text": "Đã sửa qua smoke"}]})
                h2 = e.call("open", path=str(dst))["handle"]
                first = e.call("doc.read", handle=h2, **{"from": 0, "count": 1})["paragraphs"][0]["text"]
                if first != "Đã sửa qua smoke":
                    raise AssertionError(f"đọc lại: {first!r}")
                return f"{total} đoạn"
            finally:
                e.close()
        check("docx rich-word.docx", docx_case)

    if (fx / "pptx" / "rich-deck.pptx").exists():
        src = fx / "pptx" / "rich-deck.pptx"
        def pptx_case():
            e = Engine(exe)
            try:
                h = e.call("open", path=str(src))["handle"]
                s = e.call("slide.read", handle=h, index=0)
                return f"slide 0: {len(s.get('shapes', []))} shape"
            finally:
                e.close()
        check("pptx rich-deck.pptx", pptx_case)

    shutil.rmtree(tmp, ignore_errors=True)
    width = max(len(r[0]) for r in results) if results else 10
    for name, ok, ms, detail in results:
        print(f"{'PASS' if ok else 'FAIL'}  {name:<{width}}  {ms:7.0f} ms  {detail}")
    failed = [r for r in results if not r[1]]
    print(f"{len(results) - len(failed)}/{len(results)} đạt")
    return 1 if failed or not results else 0


if __name__ == "__main__":
    sys.exit(main())
