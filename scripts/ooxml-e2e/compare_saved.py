#!/usr/bin/env python3
"""So tệp XLSX trước và sau khi lưu qua engine: chỉ đúng các ô dự kiến được đổi, mọi phần khác giữ nguyên byte.

  python compare_saved.py goc.xlsx da-luu.xlsx '{"Sheet1!B3": {"v": 123.5}, "Sheet1!D9": {"f": "SUM(B1:B3)", "v": 6}}'
In JSON {"ok": bool, "problems": [...]}. Khóa "v" thiếu = không so giá trị; {"v": null} = ô phải trống.
"""

import json
import re
import sys
import zipfile
from xml.etree import ElementTree as ET

M = "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"
R = "{http://schemas.openxmlformats.org/officeDocument/2006/relationships}"
MAY_CHANGE = {"[Content_Types].xml", "xl/workbook.xml", "xl/_rels/workbook.xml.rels", "xl/sharedStrings.xml", "xl/calcChain.xml"}


def read(path):
    package = zipfile.ZipFile(path)
    assert package.testzip() is None
    names = package.namelist()
    assert len(names) == len(set(names)), "mục ZIP trùng tên"
    for name in names:
        if name.endswith((".xml", ".rels")):
            ET.fromstring(package.read(name))
    strings = []
    if "xl/sharedStrings.xml" in names:
        for item in ET.fromstring(package.read("xl/sharedStrings.xml")).findall(f"{M}si"):
            strings.append("".join(t.text or "" for r in [item, *item.findall(f"{M}r")] for t in r.findall(f"{M}t")))
    rels = {rel.get("Id"): rel.get("Target") for rel in ET.fromstring(package.read("xl/_rels/workbook.xml.rels"))}
    cells, parts = {}, {}
    for sheet in ET.fromstring(package.read("xl/workbook.xml")).iter(f"{M}sheet"):
        target = rels[sheet.get(f"{R}id")]
        part = target.lstrip("/") if target.startswith("/") else "xl/" + target
        if "worksheets/" not in part:
            continue
        parts[sheet.get("name")] = part
        shared = {}
        for cell in ET.fromstring(package.read(part)).iter(f"{M}c"):
            kind, value, formula = cell.get("t", "n"), cell.find(f"{M}v"), cell.find(f"{M}f")
            raw = value.text if value is not None else None
            if kind == "s" and raw is not None:
                raw = strings[int(raw)]
            elif kind == "inlineStr":
                raw = "".join(t.text or "" for t in cell.iter(f"{M}t"))
            elif kind == "n" and raw is not None:
                raw = float(raw)
            text = None
            if formula is not None:
                text = formula.text or f"<{formula.get('t')} {formula.get('si')}>"
                if formula.get("t") == "shared" and formula.text:
                    shared[formula.get("si")] = formula.text
            cells[f"{sheet.get('name')}!{cell.get('r')}"] = (raw, text, cell.get("s", "0"), kind if kind in ("b", "e") else "")
    return package, cells, parts


STYLES = "xl/styles.xml"


def describe(root, index):
    """Các thuộc tính định dạng cần kiểm của một chỉ số cellXfs."""
    xf = root.find(f"{M}cellXfs")[int(index)]
    font = root.find(f"{M}fonts")[int(xf.get("fontId", 0))]
    fill = root.find(f"{M}fills")[int(xf.get("fillId", 0))].find(f"{M}patternFill/{M}fgColor")
    codes = {n.get("numFmtId"): n.get("formatCode") for n in root.iter(f"{M}numFmt")}
    number = xf.get("numFmtId", "0")
    color = font.find(f"{M}color")
    return {"bold": font.find(f"{M}b") is not None, "italic": font.find(f"{M}i") is not None,
            "font": font.find(f"{M}name").get("val"), "size": float(font.find(f"{M}sz").get("val")),
            "color": dict(color.attrib) if color is not None else None,
            "fill": fill.get("rgb") if fill is not None else None, "code": codes.get(number, number)}


def appended_only(before, after):
    """Định dạng có sẵn trong styles.xml phải còn nguyên, đúng thứ tự; chỉ được nối thêm vào cuối."""
    text = lambda node: ET.canonicalize(ET.tostring(node, encoding="unicode"))
    old, new = ET.fromstring(before), ET.fromstring(after)
    for node in old:
        other = new.find(node.tag)
        if other is None or [text(n) for n in node] != [text(n) for n in other][:len(node)]:
            return False
        if node.tag in {f"{M}{n}" for n in ("fonts", "fills", "borders", "cellXfs", "numFmts")} and int(other.get("count", len(other))) != len(other):
            return False
    return True


def column_widths(package, part):
    result = {}
    for col in ET.fromstring(package.read(part)).iter(f"{M}col"):
        for index in range(int(col.get("min")), min(int(col.get("max")), 200) + 1):
            result[index] = dict(col.attrib, min="", max="")
    return result


def main():
    source, saved, expected = sys.argv[1], sys.argv[2], json.loads(sys.argv[3])
    before, old, _ = read(source)
    after, new, parts = read(saved)
    problems = []
    # "@active": trang tính phải mở ra khi mở lại tệp; chỉ khi đó dấu tabSelected mới được phép đổi.
    active = expected.pop("@active", None)
    if active is not None:
        names = [s.get("name") for s in ET.fromstring(after.read("xl/workbook.xml")).iter(f"{M}sheet")]
        views = [int(v.get("activeTab", 0)) for v in ET.fromstring(after.read("xl/workbook.xml")).iter(f"{M}workbookView")]
        if [names[v] for v in views] != [active]:
            problems.append(f"trang mở ra: {views} trong {names}, chờ {active}")
        for name, part in parts.items():
            selected = any(v.get("tabSelected") in ("1", "true") for v in ET.fromstring(after.read(part)).iter(f"{M}sheetView"))
            if selected != (name == active):
                problems.append(f"tabSelected sai ở {name}")
    # "@widths": {"Trang!2": độ rộng ký tự}: đúng các cột này đổi độ rộng, cột khác và thuộc tính khác giữ nguyên.
    widths = expected.pop("@widths", None)
    if widths is not None:
        for name, part in parts.items():
            was, now = column_widths(before, part), column_widths(after, part)
            for index in sorted(set(was) | set(now)):
                want = widths.get(f"{name}!{index}")
                if want is None and was.get(index) != now.get(index):
                    problems.append(f"cột {name}!{index}: {was.get(index)} -> {now.get(index)}")
                elif want is not None and abs(float(now[index].get("width", 0)) - want) > 0.01:
                    problems.append(f"cột {name}!{index}: rộng {now[index].get('width')}, chờ {want}")
    # "@rows": {"Trang!3": chiều cao điểm}: hàng cao cố định; "@merges": {"Trang": [vùng gộp ô còn lại trong tệp]}.
    heights, merges = expected.pop("@rows", None), expected.pop("@merges", None)
    if heights is not None:
        for name, part in parts.items():
            was, now = ({int(row.get("r")): {k: v for k, v in row.attrib.items() if k != "spans"} for row in ET.fromstring(p.read(part)).iter(f"{M}row")}
                        for p in (before, after))
            for index in sorted(set(was) | set(now)):
                want = heights.get(f"{name}!{index}")
                if want is not None and (float(now[index].get("ht", 0)), now[index].get("customHeight")) != (want, "1"):
                    problems.append(f"hàng {name}!{index}: {now[index]}, chờ {want}")
                elif want is None and was.get(index, {}).get("ht") != now.get(index, {}).get("ht"):
                    problems.append(f"hàng {name}!{index}: {was.get(index)} -> {now.get(index)}")
    for name, want in (merges or {}).items():
        found = sorted(m.get("ref") for m in ET.fromstring(after.read(parts[name])).iter(f"{M}mergeCell"))
        if found != sorted(want):
            problems.append(f"gộp ô {name}: {found}, chờ {want}")
    formatted = any("fmt" in want for want in expected.values())
    if formatted and not appended_only(before.read(STYLES), after.read(STYLES)):
        problems.append("định dạng có sẵn trong styles.xml bị đổi")
    if set(before.namelist()) - set(after.namelist()) - {"xl/calcChain.xml"}:
        problems.append("mất phần: " + ", ".join(set(before.namelist()) - set(after.namelist())))
    for name in before.namelist():
        if formatted and name == STYLES:
            continue
        if name in after.namelist() and name not in MAY_CHANGE and not name.startswith("xl/worksheets/sheet"):
            if before.read(name) != after.read(name):
                problems.append(f"phần bị đổi: {name}")
    for part in [n for n in before.namelist() if re.match(r"xl/worksheets/sheet\d+\.xml$", n)]:
        # So dạng chuẩn hóa: <a></a> và <a/> là một; <dimension> được phép nới khi thêm ô ngoài vùng cũ.
        strip = lambda data: ET.canonicalize(re.sub(rb"<(\w+:)?sheetData\b.*</(\w+:)?sheetData>|<(\w+:)?dimension[^>]*>", b"", data, flags=re.S).decode("utf-8"))
        if active is not None:
            plain = strip
            strip = lambda data, plain=plain: plain(re.sub(rb'\s+tabSelected="[^"]*"', b"", data))
        if widths is not None:
            keep = strip
            strip = lambda data, keep=keep: keep(re.sub(rb"<cols>.*?</cols>", b"", data, flags=re.S))
        if merges is not None:
            plain_merges = strip
            strip = lambda data, keep=plain_merges: keep(re.sub(rb"<mergeCells\b.*?</mergeCells>", b"", data, flags=re.S))
        if strip(before.read(part)) != strip(after.read(part)):
            problems.append(f"ngoài sheetData bị đổi: {part}")
    empty = (None, None, "0", "")
    for ref in sorted(set(old) | set(new)):
        a, b = old.get(ref, empty), new.get(ref, empty)
        if ref in expected:
            want = expected[ref]
            if "f" in want and (b[1] or "") != (want["f"] or ""):
                problems.append(f"{ref}: công thức {b[1]!r}, chờ {want['f']!r}")
            if "v" in want:
                same = b[0] == want["v"] or (isinstance(b[0], float) and isinstance(want["v"], (int, float)) and abs(b[0] - want["v"]) < 1e-9)
                if not same:
                    problems.append(f"{ref}: giá trị {b[0]!r}, chờ {want['v']!r}")
            if "fmt" in want:
                was = describe(ET.fromstring(before.read(STYLES)), a[2])
                now = describe(ET.fromstring(after.read(STYLES)), b[2])
                if now != {**was, **want["fmt"]}:
                    problems.append(f"{ref}: định dạng {now}, chờ {want['fmt']} trên nền {was}")
            elif "s" in want and b[2] != str(want["s"]):
                problems.append(f"{ref}: định dạng {b[2]}, chờ {want['s']}")
            elif "s" not in want and a[2] != b[2]:
                problems.append(f"{ref}: định dạng đổi {a[2]} -> {b[2]}")
        elif a != b:
            problems.append(f"{ref}: {a} -> {b}")
    for ref in expected:
        if ref not in new and expected[ref].get("v", None) is not None:
            problems.append(f"{ref}: không có trong tệp đã lưu")
    print(json.dumps({"ok": not problems, "problems": problems[:40]}, ensure_ascii=False))
    return 0 if not problems else 1


if __name__ == "__main__":
    raise SystemExit(main())
