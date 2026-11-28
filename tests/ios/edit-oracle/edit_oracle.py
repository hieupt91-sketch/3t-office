#!/usr/bin/env python3
"""EDIT-ORACLE-2811 — đo TRUNG THỰC op sửa nào của OOXMLKit engine lưu-và-đọc-lại được.

Cho mỗi op sửa thực tế của người dùng di động (DOCX/XLSX/PPTX), chạy round-trip đầy đủ
qua API CÔNG KHAI của engine (giao thức stdio JSON, docs/ooxml/ENGINE-PROTOCOL.md):

  sửa qua API -> lưu (delta hoặc full save) -> MỞ LẠI bằng TIẾN TRÌNH engine MỚI
  -> đọc lại giá trị, khẳng định đúng
  -> kiểm tra cấu trúc tệp (zip testzip, mọi part XML parse, [Content_Types] phủ hết part, mọi rels resolve)
  -> mở lại trong LibreOffice pilot (headless -> PDF) để chắc tệp không hỏng.

Oracle = chính engine đọc lại (fresh process) + kiểm cấu trúc thư viện chuẩn + LibreOffice.
(Office COM không có trên macOS — còn nợ xác minh COM trên Windows.)

Chỉ thư viện chuẩn Python. Không mạng. Không sửa tệp nguồn.

  python3 edit_oracle.py --engine <path> --fixtures <dir> --out <dir> [--soffice <path>] [--no-libreoffice]
"""
import argparse
import json
import os
import posixpath
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
import zipfile

for _s in (sys.stdout, sys.stderr):
    try:
        _s.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

CT_NS = "http://schemas.openxmlformats.org/package/2006/content-types"
REL_NS = "http://schemas.openxmlformats.org/package/2006/relationships"


# ------------------------------------------------------------------ engine client
class Engine:
    """Một tiến trình ooxml-engine, nói JSON-lines qua stdio."""

    def __init__(self, path):
        self.proc = subprocess.Popen([path], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                     stderr=subprocess.DEVNULL, text=True, encoding="utf-8", bufsize=1)
        self._id = 0

    def call(self, op, **args):
        self._id += 1
        req = json.dumps({"id": self._id, "op": op, "args": args}, ensure_ascii=False)
        self.proc.stdin.write(req + "\n")
        self.proc.stdin.flush()
        line = self.proc.stdout.readline()
        if not line:
            raise RuntimeError(f"engine không phản hồi cho op={op}")
        return json.loads(line)

    def close(self):
        try:
            self.proc.stdin.close()
            self.proc.wait(timeout=10)
        except Exception:
            self.proc.kill()


def ok_or(resp):
    if not resp.get("ok"):
        return None, (resp.get("error") or {}).get("message") or json.dumps(resp.get("result"), ensure_ascii=False)
    return resp.get("result", {}), None


# ------------------------------------------------------------------ structural oracle
def structural_check(path):
    """Trả (ok, [vấn đề]). Thuần thư viện chuẩn."""
    problems = []
    try:
        zf = zipfile.ZipFile(path)
    except Exception as ex:
        return False, [f"không mở được zip: {ex}"]
    with zf:
        if zf.testzip() is not None:
            problems.append(f"zip testzip hỏng ở {zf.testzip()}")
        names = [n for n in zf.namelist() if not n.endswith("/")]
        # 1. mọi part XML/.rels parse được
        for n in names:
            if n.endswith(".xml") or n.endswith(".rels"):
                try:
                    ET.fromstring(zf.read(n))
                except Exception as ex:
                    problems.append(f"XML không parse: {n}: {ex}")
        # 2. [Content_Types].xml phủ hết part
        if "[Content_Types].xml" not in names:
            problems.append("thiếu [Content_Types].xml")
        else:
            try:
                ct = ET.fromstring(zf.read("[Content_Types].xml"))
                defaults = {e.get("Extension", "").lower() for e in ct.findall(f"{{{CT_NS}}}Default")}
                overrides = {e.get("PartName") for e in ct.findall(f"{{{CT_NS}}}Override")}
                for n in names:
                    if n == "[Content_Types].xml":
                        continue
                    ext = n.rsplit(".", 1)[-1].lower() if "." in n else ""
                    if ("/" + n) in overrides or ext in defaults:
                        continue
                    problems.append(f"part không được [Content_Types] phủ: {n}")
            except Exception as ex:
                problems.append(f"[Content_Types].xml lỗi: {ex}")
        # 3. mọi rels resolve
        nameset = set(names)
        for n in names:
            if not n.endswith(".rels"):
                continue
            base = posixpath.dirname(posixpath.dirname(n))  # bỏ "_rels"
            try:
                root = ET.fromstring(zf.read(n))
            except Exception:
                continue
            for rel in root.findall(f"{{{REL_NS}}}Relationship"):
                if (rel.get("TargetMode") or "Internal") == "External":
                    continue
                tgt = rel.get("Target", "")
                resolved = tgt[1:] if tgt.startswith("/") else posixpath.normpath(posixpath.join(base, tgt))
                if resolved not in nameset:
                    problems.append(f"rels {n}: target không resolve: {tgt} -> {resolved}")
    return (not problems), problems


def libreoffice_check(soffice, path, workdir):
    """Chuyển sang PDF bằng LibreOffice headless. Trả (ok, msg)."""
    outdir = os.path.join(workdir, "pdf")
    os.makedirs(outdir, exist_ok=True)
    profile = "file://" + os.path.join(workdir, "lo-profile")
    cmd = [soffice, "--headless", "--norestore", "--convert-to", "pdf",
           "--outdir", outdir, f"-env:UserInstallation={profile}", path]
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=180)
    except subprocess.TimeoutExpired:
        return False, "LibreOffice timeout 180s"
    pdf = os.path.join(outdir, os.path.splitext(os.path.basename(path))[0] + ".pdf")
    if os.path.exists(pdf) and os.path.getsize(pdf) > 0:
        return True, f"PDF {os.path.getsize(pdf)} bytes"
    return False, f"không sinh PDF (rc={r.returncode}) {(r.stderr or r.stdout)[:160]}"


# ------------------------------------------------------------------ edit producers
def delta_save(engine, op, src, dst, delta):
    r = engine.call(op, source_document_path=src, target_path=dst, delta=delta)
    res, err = ok_or(r)
    if err:
        return None, err
    if not res.get("ok", True):
        return res, "unsupported: " + json.dumps(res.get("unsupported"), ensure_ascii=False)
    return res, None


def interactive_save(engine_path, src, dst, ops):
    """open(src) -> các op tương tác -> save(dst) full. Dùng tiến trình riêng."""
    e = Engine(engine_path)
    try:
        r = e.call("open", path=src)
        res, err = ok_or(r)
        if err:
            return None, f"open: {err}"
        h = res["handle"]
        for op, args in ops:
            rr = e.call(op, handle=h, **args)
            _, err = ok_or(rr)
            if err:
                return None, f"{op}: {err}"
        rr = e.call("save", handle=h, path=dst)
        _, err = ok_or(rr)
        if err:
            return None, f"save: {err}"
        return {"path": "full"}, None
    finally:
        e.close()


# ------------------------------------------------------------------ readback helpers (fresh engine)
def xlsx_read_cell(engine_path, path, sheet, ref):
    e = Engine(engine_path)
    try:
        res, err = ok_or(e.call("open", path=path))
        if err:
            return None, f"open: {err}"
        h = res["handle"]
        res, err = ok_or(e.call("sheet.read", handle=h, sheet=sheet, range=ref))
        if err:
            return None, f"read: {err}"
        for c in res.get("cells", []):
            if c["ref"] == ref:
                return c, None
        return {"absent": True}, None
    finally:
        e.close()


def docx_read(engine_path, path, count=40):
    e = Engine(engine_path)
    try:
        res, err = ok_or(e.call("open", path=path))
        if err:
            return None, f"open: {err}"
        h = res["handle"]
        res, err = ok_or(e.call("doc.read", handle=h, **{"from": 0, "count": count}))
        if err:
            return None, f"read: {err}"
        return res, None
    finally:
        e.close()


def slide_read(engine_path, path, index):
    e = Engine(engine_path)
    try:
        res, err = ok_or(e.call("open", path=path))
        if err:
            return None, f"open: {err}"
        h = res["handle"]
        res, err = ok_or(e.call("slide.read", handle=h, index=index))
        if err:
            return None, f"read: {err}"
        return res, None
    finally:
        e.close()


def part_text(path, partname):
    with zipfile.ZipFile(path) as z:
        return z.read(partname).decode("utf-8")


# ------------------------------------------------------------------ test matrix
def build_cases():
    """Mỗi case: dict(id, fmt, title, api, mech, run(ctx)->(roundtrip_ok, detail, want, got)).
    ctx = dict(engine_path, src, dst)."""
    cases = []

    # ---------- XLSX (delta xlsx.save) ----------
    def add(fmt, cid, title, api, mech, fn):
        cases.append({"id": cid, "fmt": fmt, "title": title, "api": api, "mech": mech, "run": fn})

    SH = "DuLieu"

    def x_str(ctx):
        want = "Giấy A4 80gsm"
        r, err = delta_save(ctx["E"], "xlsx.save", ctx["src"], ctx["dst"],
                            {"cells": [{"sheet": SH, "ref": "B2", "type": "string", "value": want}]})
        if err:
            return False, err, want, None, r
        c, e2 = xlsx_read_cell(ctx["engine_path"], ctx["dst"], SH, "B2")
        got = (c or {}).get("value", {}).get("v")
        return got == want, e2 or "", want, got, r
    add("XLSX", "X1", "Đổi ô thành chuỗi", "xlsx.save delta cells(type=string)", "delta", x_str)

    def x_num(ctx):
        want = 777.0
        r, err = delta_save(ctx["E"], "xlsx.save", ctx["src"], ctx["dst"],
                            {"cells": [{"sheet": SH, "ref": "C2", "type": "number", "value": 777}]})
        if err:
            return False, err, want, None, r
        c, e2 = xlsx_read_cell(ctx["engine_path"], ctx["dst"], SH, "C2")
        got = (c or {}).get("value", {}).get("v")
        return got == want, e2 or "", want, got, r
    add("XLSX", "X2", "Đổi ô thành số", "xlsx.save delta cells(type=number)", "delta", x_num)

    def x_formula(ctx):
        want = "C2*2"
        r, err = delta_save(ctx["E"], "xlsx.save", ctx["src"], ctx["dst"],
                            {"cells": [{"sheet": SH, "ref": "D2", "formula": "C2*2", "cached": 1000, "cachedType": "number"}]})
        if err:
            return False, err, want, None, r
        c, e2 = xlsx_read_cell(ctx["engine_path"], ctx["dst"], SH, "D2")
        got = (c or {}).get("formula")
        gnorm = (got or "").lstrip("=")
        return gnorm == want, e2 or "", want, got, r
    add("XLSX", "X3", "Đặt công thức ô", "xlsx.save delta cells(formula+cached)", "delta", x_formula)

    def x_clear(ctx):
        r, err = delta_save(ctx["E"], "xlsx.save", ctx["src"], ctx["dst"],
                            {"cells": [], "cleared_cells": [{"sheet": SH, "range": "A3"}]})
        if err:
            return False, err, "<trống>", None, r
        c, e2 = xlsx_read_cell(ctx["engine_path"], ctx["dst"], SH, "A3")
        got = c
        empty = c.get("absent") or (c.get("value", {}).get("t") == "empty") or (c.get("value", {}).get("v") in (None, ""))
        return bool(empty), e2 or "", "<trống>", json.dumps(got, ensure_ascii=False), r
    add("XLSX", "X4", "Xóa ô", "xlsx.save delta cleared_cells", "delta", x_clear)

    def x_boldstyle(ctx):
        # delta chỉ cho áp styleIndex có sẵn; xf #1 của fixture là ĐẬM.
        r, err = delta_save(ctx["E"], "xlsx.save", ctx["src"], ctx["dst"],
                            {"cells": [{"sheet": SH, "ref": "C2", "type": "number", "value": 500, "styleIndex": 1}]})
        if err:
            return False, err, "style=1 (đậm)", None, r
        c, e2 = xlsx_read_cell(ctx["engine_path"], ctx["dst"], SH, "C2")
        got = (c or {}).get("style")
        return got == 1, e2 or "", "style=1 (đậm)", got, r
    add("XLSX", "X5", "In đậm ô bằng style có sẵn", "xlsx.save delta cells(styleIndex)", "delta", x_boldstyle)

    def x_boldadhoc(ctx):
        # tạo định dạng đậm mới qua sheet.format + full save (KHÔNG qua delta).
        r, err = interactive_save(ctx["engine_path"], ctx["src"], ctx["dst"],
                                  [("sheet.format", {"sheet": SH, "ref": "B3", "change": {"bold": True}})])
        if err:
            return False, err, "B3 đậm", None, r
        c, e2 = xlsx_read_cell(ctx["engine_path"], ctx["dst"], SH, "B3")
        # Kiểm cấu trúc: style index của B3 trỏ tới font có <b/>.
        try:
            styles = part_text(ctx["dst"], "xl/styles.xml")
            sidx = (c or {}).get("style", 0)
            root = ET.fromstring(styles.encode("utf-8"))
            ns = "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"
            xfs = root.find(f"{ns}cellXfs").findall(f"{ns}xf")
            fid = int(xfs[sidx].get("fontId"))
            fonts = root.find(f"{ns}fonts").findall(f"{ns}font")
            is_bold = fonts[fid].find(f"{ns}b") is not None
        except Exception as ex:
            return False, f"đọc style: {ex}", "B3 đậm", None, r
        return is_bold, e2 or "", "B3 font có <b/>", f"style={sidx} bold={is_bold}", r
    add("XLSX", "X6", "In đậm ô (tạo định dạng mới)", "sheet.format(bold) + save (FULL, không delta)", "interactive", x_boldadhoc)

    def x_bolddelta(ctx):
        # Mô phỏng client di động bấm "Đậm" rồi gửi delta có cờ bold -> delta KHÔNG có trường này.
        r, err = delta_save(ctx["E"], "xlsx.save", ctx["src"], ctx["dst"],
                            {"cells": [{"sheet": SH, "ref": "E2", "type": "string", "value": "x", "bold": True}]})
        wrote = os.path.exists(ctx["dst"])
        detail = f"từ chối an toàn, không ghi tệp; unsupported={(r or {}).get('unsupported')}" if (err and not wrote) else f"GHI TỆP dù {err}"
        return False, detail, "ô đậm qua delta", None, r
    add("XLSX", "X7", "In đậm ô qua delta (cờ bold)", "xlsx.save delta cells(bold) — ngoài schema", "delta", x_bolddelta)

    # ---------- DOCX (delta docx.save) ----------
    def d_settext(ctx):
        want = "BÁO CÁO KINH DOANH 2026"
        r, err = delta_save(ctx["E"], "docx.save", ctx["src"], ctx["dst"],
                            {"paragraphs": [{"op": "setText", "index": 0, "text": want}]})
        if err:
            return False, err, want, None, r
        res, e2 = docx_read(ctx["engine_path"], ctx["dst"])
        got = res["paragraphs"][0]["text"] if res else None
        return got == want, e2 or "", want, got, r
    add("DOCX", "D1", "Đổi chữ đoạn văn", "docx.save delta paragraphs(setText)", "delta", d_settext)

    def d_replace(ctx):
        r, err = delta_save(ctx["E"], "docx.save", ctx["src"], ctx["dst"],
                            {"paragraphs": [{"op": "replaceText", "index": 1, "find": "Ban Giám đốc", "replace": "Hội đồng Quản trị"}]})
        if err:
            return False, err, "...Hội đồng Quản trị...", None, r
        res, e2 = docx_read(ctx["engine_path"], ctx["dst"])
        got = res["paragraphs"][1]["text"] if res else None
        return (got is not None and "Hội đồng Quản trị" in got), e2 or "", "chứa 'Hội đồng Quản trị'", got, r
    add("DOCX", "D2", "Thay chữ trong đoạn", "docx.save delta paragraphs(replaceText)", "delta", d_replace)

    def d_insert(ctx):
        want = "Tóm tắt điều hành"
        r, err = delta_save(ctx["E"], "docx.save", ctx["src"], ctx["dst"],
                            {"paragraphs": [{"op": "insert", "index": 0, "text": want, "style": "Heading2"}]})
        if err:
            return False, err, want, None, r
        res, e2 = docx_read(ctx["engine_path"], ctx["dst"])
        got = res["paragraphs"][1]["text"] if res else None
        return got == want, e2 or "", f"đoạn[1]=={want}", got, r
    add("DOCX", "D3", "Chèn đoạn mới", "docx.save delta paragraphs(insert)", "delta", d_insert)

    def d_append(ctx):
        want = "Phụ lục A - số liệu chi tiết"
        r, err = delta_save(ctx["E"], "docx.save", ctx["src"], ctx["dst"],
                            {"paragraphs": [{"op": "append", "text": want}]})
        if err:
            return False, err, want, None, r
        res, e2 = docx_read(ctx["engine_path"], ctx["dst"])
        texts = [p["text"] for p in res["paragraphs"]] if res else []
        return want in texts, e2 or "", want, "; ".join(texts[-3:]), r
    add("DOCX", "D4", "Thêm đoạn cuối", "docx.save delta paragraphs(append)", "delta", d_append)

    def d_align(ctx):
        r, err = delta_save(ctx["E"], "docx.save", ctx["src"], ctx["dst"],
                            {"paragraphs": [{"op": "alignment", "index": 1, "value": "center"}]})
        if err:
            return False, err, "center", None, r
        res, e2 = docx_read(ctx["engine_path"], ctx["dst"])
        got = res["paragraphs"][1].get("alignment") if res else None
        return got == "center", e2 or "", "center", got, r
    add("DOCX", "D5", "Căn giữa đoạn", "docx.save delta paragraphs(alignment)", "delta", d_align)

    def d_cell(ctx):
        want = "15,2 tỷ"
        r, err = delta_save(ctx["E"], "docx.save", ctx["src"], ctx["dst"],
                            {"cells": [{"table": 0, "row": 1, "column": 1, "text": want}]})
        if err:
            return False, err, want, None, r
        res, e2 = docx_read(ctx["engine_path"], ctx["dst"])
        got = res["tables"][0][1][1] if res and res.get("tables") else None
        return got == want, e2 or "", want, got, r
    add("DOCX", "D6", "Sửa ô bảng", "docx.save delta cells(table)", "delta", d_cell)

    def d_header(ctx):
        want = "Tài liệu MẬT 3T"
        r, err = delta_save(ctx["E"], "docx.save", ctx["src"], ctx["dst"],
                            {"stories": [{"kind": "header", "story": 0, "paragraph": 0, "text": want}]})
        if err:
            return False, err, want, None, r
        # doc.read không lộ header -> kiểm cấu trúc part.
        try:
            txt = part_text(ctx["dst"], "word/header1.xml")
        except Exception as ex:
            return False, f"đọc header: {ex}", want, None, r
        return want in txt, "", want, "header1.xml chứa chuỗi" if want in txt else "KHÔNG thấy", r
    add("DOCX", "D7", "Sửa chữ header", "docx.save delta stories(header)", "delta", d_header)

    def d_runbold(ctx):
        # delta docx KHÔNG có op định dạng run -> dùng full save để chứng minh năng lực thư viện.
        r, err = interactive_save(ctx["engine_path"], ctx["src"], ctx["dst"],
                                  [("doc.setRunEffect", {"index": 2, "run": 0, "effect": "bold", "on": True})])
        if err:
            return False, err, "đoạn[2] run đậm", None, r
        res, e2 = docx_read(ctx["engine_path"], ctx["dst"])
        got = res["paragraphs"][2]["runs"][0].get("bold") if res else None
        return got is True, e2 or "", "bold=true", got, r
    add("DOCX", "D8", "In đậm run", "doc.setRunEffect(bold) + save (FULL, không delta)", "interactive", d_runbold)

    def d_bolddelta(ctx):
        r, err = delta_save(ctx["E"], "docx.save", ctx["src"], ctx["dst"],
                            {"paragraphs": [{"op": "setBold", "index": 2, "run": 0}]})
        wrote = os.path.exists(ctx["dst"])
        detail = f"từ chối an toàn, không ghi tệp; unsupported={(r or {}).get('unsupported')}" if (err and not wrote) else f"GHI TỆP dù {err}"
        return False, detail, "run đậm qua delta", None, r
    add("DOCX", "D9", "In đậm run qua delta", "docx.save delta paragraphs(setBold) — ngoài schema", "delta", d_bolddelta)

    # ---------- PPTX (delta pptx.save) ----------
    def p_title(ctx):
        want = "Mục tiêu kinh doanh 2030"
        r, err = delta_save(ctx["E"], "pptx.save", ctx["src"], ctx["dst"],
                            {"slides": [{"op": "slide.setTitle", "slide": 1, "text": want}]})
        if err:
            return False, err, want, None, r
        res, e2 = slide_read(ctx["engine_path"], ctx["dst"], 1)
        got = res.get("title") if res else None
        return got == want, e2 or "", want, got, r
    add("PPTX", "P1", "Đổi tiêu đề slide", "pptx.save delta slide.setTitle", "delta", p_title)

    def p_body(ctx):
        want_sub = "Công ty Cổ phần 3T"
        r, err = delta_save(ctx["E"], "pptx.save", ctx["src"], ctx["dst"],
                            {"slides": [{"op": "shape.replaceText", "slide": 0, "shape": "Phụ đề 2",
                                         "find": "TNHH 3T", "replace": "Cổ phần 3T"}]})
        if err:
            return False, err, want_sub, None, r
        res, e2 = slide_read(ctx["engine_path"], ctx["dst"], 0)
        got = None
        for s in (res or {}).get("shapes", []):
            if s.get("placeholder") == "subTitle" or s.get("name") == "Phụ đề 2":
                got = s.get("text")
        return got == want_sub, e2 or "", want_sub, got, r
    add("PPTX", "P2", "Đổi chữ nội dung slide", "pptx.save delta shape.replaceText", "delta", p_body)

    def p_notes(ctx):
        want = "Ghi chú diễn giả đã cập nhật qua delta"
        r, err = delta_save(ctx["E"], "pptx.save", ctx["src"], ctx["dst"],
                            {"slides": [{"op": "slide.setNotes", "slide": 0, "text": want}]})
        if err:
            return False, err, want, None, r
        res, e2 = slide_read(ctx["engine_path"], ctx["dst"], 0)
        got = res.get("notes") if res else None
        return got == want, e2 or "", want, got, r
    add("PPTX", "P3", "Đổi ghi chú slide", "pptx.save delta slide.setNotes", "delta", p_notes)

    def p_rename(ctx):
        want = "Phụ đề chính"
        r, err = delta_save(ctx["E"], "pptx.save", ctx["src"], ctx["dst"],
                            {"slides": [{"op": "shape.rename", "slide": 0, "shape": "Phụ đề 2", "name": want}]})
        if err:
            return False, err, want, None, r
        res, e2 = slide_read(ctx["engine_path"], ctx["dst"], 0)
        names = [s.get("name") for s in (res or {}).get("shapes", [])]
        return want in names, e2 or "", want, "; ".join(n for n in names if n), r
    add("PPTX", "P4", "Đổi tên shape", "pptx.save delta shape.rename", "delta", p_rename)

    def p_bolddelta(ctx):
        # PPTX không có op định dạng run ở BẤT KỲ đâu (delta lẫn tương tác).
        r, err = delta_save(ctx["E"], "pptx.save", ctx["src"], ctx["dst"],
                            {"slides": [{"op": "shape.setBold", "slide": 0, "shape": "Phụ đề 2"}]})
        wrote = os.path.exists(ctx["dst"])
        detail = f"từ chối an toàn, không ghi tệp; unsupported={(r or {}).get('unsupported')}" if (err and not wrote) else f"GHI TỆP dù {err}"
        return False, detail, "run đậm", None, r
    add("PPTX", "P5", "In đậm run (slide)", "KHÔNG có API định dạng run cho slide", "delta", p_bolddelta)

    return cases


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--engine", required=True)
    ap.add_argument("--fixtures", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--soffice", default=os.environ.get("VNOFFICE_SOFFICE_PATH"))
    ap.add_argument("--no-libreoffice", action="store_true")
    a = ap.parse_args()

    engine_path = os.path.abspath(a.engine)
    fixtures = {"XLSX": os.path.join(a.fixtures, "oracle-sheet.xlsx"),
                "DOCX": os.path.join(a.fixtures, "oracle-word.docx"),
                "PPTX": os.path.join(a.fixtures, "oracle-deck.pptx")}
    os.makedirs(a.out, exist_ok=True)
    saved_dir = os.path.join(a.out, "saved")
    os.makedirs(saved_dir, exist_ok=True)
    work = tempfile.mkdtemp(prefix="edit-oracle-")

    use_lo = (not a.no_libreoffice) and a.soffice and os.path.exists(a.soffice)
    lo_note = "ON" if use_lo else ("OFF (không có soffice)" if not use_lo else "OFF")

    E = Engine(engine_path)  # tiến trình dùng cho các lệnh delta save (stateless)
    results = []
    try:
        for case in build_cases():
            fmt = case["fmt"]
            src = fixtures[fmt]
            dst = os.path.join(saved_dir, f'{case["id"]}-{os.path.basename(src)}')
            ctx = {"E": E, "engine_path": engine_path, "src": src, "dst": dst}
            rec = {"id": case["id"], "fmt": fmt, "title": case["title"], "api": case["api"], "mech": case["mech"]}
            try:
                rt_ok, detail, want, got, saveres = case["run"](ctx)
            except Exception as ex:
                rt_ok, detail, want, got, saveres = False, f"EXC {type(ex).__name__}: {ex}", None, None, None
            rec["save_path"] = (saveres or {}).get("path") if isinstance(saveres, dict) else None
            rec["save_unsupported"] = (saveres or {}).get("unsupported") if isinstance(saveres, dict) else None
            rec["roundtrip"] = bool(rt_ok)
            rec["want"] = want
            rec["got"] = got
            rec["detail"] = detail
            # cấu trúc + LibreOffice chỉ khi có tệp
            if os.path.exists(dst):
                s_ok, s_probs = structural_check(dst)
                rec["structural"] = s_ok
                rec["structural_problems"] = s_probs
                if use_lo:
                    lo_ok, lo_msg = libreoffice_check(a.soffice, dst, work)
                    rec["libreoffice"] = lo_ok
                    rec["libreoffice_msg"] = lo_msg
                else:
                    rec["libreoffice"] = None
                    rec["libreoffice_msg"] = "NOT RUN"
            else:
                rec["structural"] = None
                rec["structural_problems"] = ["không có tệp đích (save thất bại)"]
                rec["libreoffice"] = None
                rec["libreoffice_msg"] = "NOT RUN"
            # verdict
            if rec["roundtrip"] and rec["structural"] and (rec["libreoffice"] in (True, None)):
                rec["verdict"] = "SAFE"
            elif (not rec["roundtrip"]) and rec["structural"] is None:
                rec["verdict"] = "UNSUPPORTED"
            else:
                rec["verdict"] = "DEGRADES"
            results.append(rec)
            print(f'  [{rec["verdict"]:11}] {rec["id"]} {fmt} {case["title"]}'
                  f' | rt={rec["roundtrip"]} struct={rec["structural"]} lo={rec["libreoffice"]} path={rec["save_path"]}')
    finally:
        E.close()
        shutil.rmtree(work, ignore_errors=True)

    with open(os.path.join(a.out, "results.json"), "w", encoding="utf-8") as f:
        json.dump({"engine": engine_path, "libreoffice": lo_note, "results": results}, f, ensure_ascii=False, indent=2)

    n_safe = sum(1 for r in results if r["verdict"] == "SAFE")
    print(f'\nTổng {len(results)} op | SAFE {n_safe} '
          f'| DEGRADES {sum(1 for r in results if r["verdict"] == "DEGRADES")} '
          f'| UNSUPPORTED {sum(1 for r in results if r["verdict"] == "UNSUPPORTED")} '
          f'| LibreOffice {lo_note}')
    print("results.json:", os.path.join(a.out, "results.json"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
