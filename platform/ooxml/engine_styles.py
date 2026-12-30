"""Thêm định dạng ô vào ``xl/styles.xml`` khi lưu XLSX qua engine.

Mỗi yêu cầu là một định dạng gốc (chỉ số trong ``cellXfs``) cùng các thuộc tính đã đổi. Định dạng gốc được chép
nguyên rồi chỉ sửa đúng các thuộc tính đó, nên màu theme, họ phông, kiểu ô… vẫn còn. Mọi thứ có sẵn trong tệp giữ
nguyên byte và nguyên thứ tự; phần mới luôn nối vào cuối, nên chỉ số cũ không bao giờ đổi nghĩa.
"""

from __future__ import annotations

import copy
import re
from typing import Any
from xml.etree import ElementTree as ET
from xml.sax.saxutils import quoteattr

_FONT_ORDER = ["b", "i", "strike", "condense", "extend", "outline", "shadow", "u", "vertAlign", "sz", "color",
               "name", "family", "charset", "scheme"]
_BORDER_ORDER = ["start", "end", "left", "right", "top", "bottom", "diagonal", "vertical", "horizontal"]
_BUILTIN_NUMBER_FORMATS = {"General": 0, "0": 1, "0.00": 2, "#,##0": 3, "#,##0.00": 4, "0%": 9, "0.00%": 10,
                           "0.00E+00": 11, "@": 49}
_HEX = re.compile(r"^[0-9A-F]{6}$")
_LINES = {"thin", "medium", "thick", "double", "dashed", "mediumDashed", "dotted"}
_SIDES = ("left", "right", "top", "bottom")
_BOOLEANS = {"bold", "italic", "strike", "wrap", "shrink", "locked", "hidden"}
_CHOICES = {
    "underline": {None, "single", "double", "singleAccounting", "doubleAccounting"},
    "horizontal": {None, "left", "center", "right", "justify", "fill", "centerContinuous", "distributed"},
    "vertical": {"top", "center", "bottom", "justify", "distributed"},
}
#: Excel giới hạn 65.490 định dạng ô trong một sổ.
MAX_CELL_FORMATS = 64_000


class StyleError(ValueError):
    """Không thêm được định dạng một cách chắc chắn."""


def _check(name: str, value: Any) -> None:
    if name in _BOOLEANS:
        valid = isinstance(value, bool)
    elif name in _CHOICES:
        valid = value is None or isinstance(value, str)
        valid = valid and value in _CHOICES[name]
    elif name in {"color", "fill"}:
        valid = value is None or (isinstance(value, str) and bool(_HEX.match(value)))
    elif name in _SIDES:
        valid = value is None or (isinstance(value, dict) and value.get("style") in _LINES
                                  and bool(_HEX.match(str(value.get("color")))))
    elif name == "size":
        valid = value is None or (isinstance(value, (int, float)) and not isinstance(value, bool) and 1 <= value <= 409)
    elif name == "font":
        valid = value is None or (isinstance(value, str) and 0 < len(value) <= 31)
    elif name in {"indent", "rotation"}:
        valid = isinstance(value, int) and not isinstance(value, bool) and (0 <= value <= (250 if name == "indent" else 180) or (name == "rotation" and value == 255))
    elif name == "numberFormat":
        valid = isinstance(value, str) and 0 < len(value) <= 255 and all(ord(char) >= 32 for char in value)
    else:
        valid = False
    if not valid:
        raise StyleError(f"thuộc tính {name}")


class _Collection:
    """Một danh sách trong styles.xml (fonts, fills, borders, cellXfs): đọc bằng cây, ghi thêm bằng chuỗi."""

    def __init__(self, xml: str, root: ET.Element, namespace: str, name: str):
        self.namespace, self.name = namespace, name
        node = root.find(f"{{{namespace}}}{name}")
        self.items = list(node) if node is not None else []
        opening = re.search(rf"<{name}(?=[\s>])[^>]*[^/]>|<{name}>", xml)
        end = xml.find(f"</{name}>")
        if not self.items or opening is None or end < opening.end():
            raise StyleError(f"thiếu {name}")
        self.opening, self.end = opening, end
        self.original = len(self.items)
        self.known = {}
        for index, item in enumerate(self.items):
            self.known.setdefault(self._key(item), index)

    @staticmethod
    def _key(item: ET.Element) -> str:
        return ET.canonicalize(ET.tostring(item, encoding="unicode"), strip_text=True)

    def add(self, item: ET.Element) -> int:
        key = self._key(item)
        if key not in self.known:
            self.known[key] = len(self.items)
            self.items.append(item)
        return self.known[key]

    def _markup(self, item: ET.Element) -> str:
        prefix = f"{{{self.namespace}}}"
        if not item.tag.startswith(prefix) or any("}" in key for key in item.attrib):
            raise StyleError(f"phần tử lạ trong {self.name}")
        tag = item.tag[len(prefix):]
        attributes = "".join(f" {key}={quoteattr(value)}" for key, value in item.attrib.items())
        children = "".join(self._markup(child) for child in item)
        return f"<{tag}{attributes}>{children}</{tag}>" if children else f"<{tag}{attributes}/>"

    def edits(self) -> list[tuple[int, int, str]]:
        added = self.items[self.original:]
        if not added:
            return []
        opening = re.sub(r'(\scount\s*=\s*)(["\'])\d*\2', rf'\g<1>"{len(self.items)}"', self.opening.group(0), count=1)
        return [(self.opening.start(), self.opening.end(), opening),
                (self.end, self.end, "".join(self._markup(item) for item in added))]


def add_cell_formats(styles: bytes, requests: list[dict[str, Any]]) -> tuple[bytes, list[int]]:
    """Trả ``(styles mới, chỉ số cellXfs cho từng yêu cầu)``. Ném ``StyleError`` khi có gì không chắc chắn."""
    try:
        xml = styles.decode("utf-8-sig")
        root = ET.fromstring(xml)
    except (UnicodeDecodeError, ET.ParseError) as exc:
        raise StyleError("styles.xml không đọc được") from exc
    if not root.tag.endswith("}styleSheet") or not re.search(r"<styleSheet[\s>]", xml) or "<!--" in xml or "<![CDATA[" in xml:
        raise StyleError("styles.xml dạng lạ")
    ns = root.tag[1:].partition("}")[0]
    q = lambda name: f"{{{ns}}}{name}"
    fonts, fills, borders, xfs = (_Collection(xml, root, ns, name) for name in ("fonts", "fills", "borders", "cellXfs"))
    listed = root.findall(f"{q('numFmts')}/{q('numFmt')}")
    codes = {item.get("formatCode"): int(item.get("numFmtId", "0")) for item in listed}
    next_code = max([163, *codes.values()]) + 1
    new_codes: list[tuple[int, str]] = []

    def pick(collection: _Collection, xf: ET.Element, attribute: str) -> ET.Element:
        index = int(xf.get(attribute, "0"))
        if not 0 <= index < len(collection.items):
            raise StyleError(attribute)
        return copy.deepcopy(collection.items[index])

    def put(parent: ET.Element, name: str, child: ET.Element | None, order: list[str]) -> None:
        for old in parent.findall(q(name)):
            parent.remove(old)
        if child is not None:
            parent.append(child)
        parent[:] = sorted(parent, key=lambda node: order.index(node.tag.rpartition("}")[2])
                           if node.tag.rpartition("}")[2] in order else len(order))

    def rgb(name: str, value: str) -> ET.Element:
        return ET.Element(q(name), {"rgb": "FF" + value})

    default_font = pick(fonts, xfs.items[0], "fontId")
    result = []
    for request in requests:
        base, wanted = request.get("base"), request.get("set")
        if not isinstance(base, int) or not 0 <= base < xfs.original or not isinstance(wanted, dict) or not wanted:
            raise StyleError("định dạng gốc")
        for name, value in wanted.items():
            _check(name, value)
        xf = copy.deepcopy(xfs.items[base])

        if {"bold", "italic", "strike", "underline", "color", "size", "font"} & wanted.keys():
            font = pick(fonts, xf, "fontId")
            for name, tag in (("bold", "b"), ("italic", "i"), ("strike", "strike")):
                if name in wanted:
                    put(font, tag, ET.Element(q(tag)) if wanted[name] else None, _FONT_ORDER)
            if "underline" in wanted:
                kind = wanted["underline"]
                put(font, "u", None if kind is None else ET.Element(q("u"), {} if kind == "single" else {"val": kind}), _FONT_ORDER)
            if "color" in wanted:
                put(font, "color", rgb("color", wanted["color"]) if wanted["color"] else copy.deepcopy(default_font.find(q("color"))), _FONT_ORDER)
            if "size" in wanted:
                put(font, "sz", ET.Element(q("sz"), {"val": f"{wanted['size']:g}"}) if wanted["size"] else copy.deepcopy(default_font.find(q("sz"))), _FONT_ORDER)
            if "font" in wanted:
                for tag in ("name", "family", "charset", "scheme"):
                    put(font, tag, None if wanted["font"] else copy.deepcopy(default_font.find(q(tag))), _FONT_ORDER)
                if wanted["font"]:
                    put(font, "name", ET.Element(q("name"), {"val": wanted["font"]}), _FONT_ORDER)
            xf.set("fontId", str(fonts.add(font)))
            xf.set("applyFont", "1")

        if "fill" in wanted:
            fill = ET.Element(q("fill"))
            pattern = ET.SubElement(fill, q("patternFill"), {"patternType": "solid" if wanted["fill"] else "none"})
            if wanted["fill"]:
                pattern.append(rgb("fgColor", wanted["fill"]))
                pattern.append(ET.Element(q("bgColor"), {"indexed": "64"}))
            xf.set("fillId", str(fills.add(fill)))
            xf.set("applyFill", "1")

        if set(_SIDES) & wanted.keys():
            border = pick(borders, xf, "borderId")
            for side in _SIDES:
                if side in wanted:
                    line = ET.Element(q(side))
                    if wanted[side]:
                        line.set("style", wanted[side]["style"])
                        line.append(rgb("color", wanted[side]["color"]))
                    put(border, side, line, _BORDER_ORDER)
            xf.set("borderId", str(borders.add(border)))
            xf.set("applyBorder", "1")

        if "numberFormat" in wanted:
            code = wanted["numberFormat"]
            number = _BUILTIN_NUMBER_FORMATS.get(code, codes.get(code))
            if number is None:
                number, next_code = next_code, next_code + 1
                codes[code] = number
                new_codes.append((number, code))
            xf.set("numFmtId", str(number))
            xf.set("applyNumberFormat", "1")

        order = ["alignment", "protection", "extLst"]
        if {"horizontal", "vertical", "wrap", "indent", "rotation", "shrink"} & wanted.keys():
            alignment = copy.deepcopy(xf.find(q("alignment")))
            alignment = ET.Element(q("alignment")) if alignment is None else alignment
            for name, attribute in (("horizontal", "horizontal"), ("vertical", "vertical"), ("wrap", "wrapText"),
                                    ("indent", "indent"), ("rotation", "textRotation"), ("shrink", "shrinkToFit")):
                if name in wanted:
                    value = wanted[name]
                    if value is None or value is False or value == 0 or (name == "vertical" and value == "bottom"):
                        alignment.attrib.pop(attribute, None)
                    else:
                        alignment.set(attribute, "1" if value is True else str(value))
            put(xf, "alignment", alignment if alignment.attrib else None, order)
            xf.set("applyAlignment", "1")
        if {"locked", "hidden"} & wanted.keys():
            protection = copy.deepcopy(xf.find(q("protection")))
            protection = ET.Element(q("protection")) if protection is None else protection
            for name in ("locked", "hidden"):
                if name in wanted:
                    protection.set(name, "1" if wanted[name] else "0")
            put(xf, "protection", protection, order)
            xf.set("applyProtection", "1")
        result.append(xfs.add(xf))

    if len(xfs.items) > MAX_CELL_FORMATS:
        raise StyleError("quá nhiều định dạng")
    edits = [edit for collection in (fonts, fills, borders, xfs) for edit in collection.edits()]
    if new_codes:
        markup = "".join(f'<numFmt numFmtId="{number}" formatCode={quoteattr(code)}/>' for number, code in new_codes)
        existing = re.search(r"<numFmts(?=[\s>])[^>]*[^/]>|<numFmts>", xml)
        if existing:
            end = xml.find("</numFmts>")
            opening = re.sub(r'(\scount\s*=\s*)(["\'])\d*\2', rf'\g<1>"{len(listed) + len(new_codes)}"', existing.group(0), count=1)
            edits += [(existing.start(), existing.end(), opening), (end, end, markup)]
        elif re.search(r"<numFmts\s*/>", xml):
            raise StyleError("numFmts rỗng")
        else:
            opening = re.search(r"<styleSheet(?=[\s>])[^>]*>", xml)
            edits.append((opening.end(), opening.end(), f'<numFmts count="{len(new_codes)}">{markup}</numFmts>'))
    for start, end, text in sorted(edits, reverse=True):
        xml = xml[:start] + text + xml[end:]
    written = ET.fromstring(xml)
    if len(written.find(q("cellXfs"))) != len(xfs.items):
        raise StyleError("kiểm lại cellXfs")
    return xml.encode("utf-8"), result


def default_digit_width(styles: bytes) -> int:
    """Bề rộng một chữ số (điểm ảnh) của phông mặc định; cùng bảng với đường mở và lưu bằng LibreOffice (S30c)."""
    root = ET.fromstring(styles)
    ns = root.tag[1:].partition("}")[0]
    font = root.find(f"{{{ns}}}fonts/{{{ns}}}font")
    read = lambda tag: "" if font is None or font.find(f"{{{ns}}}{tag}") is None else font.find(f"{{{ns}}}{tag}").get("val", "")
    name, size = read("name").lower(), float(read("sz") or 11)
    if "arial" in name:
        return 8 if size >= 11 else 7
    if "times" in name or "calibri" in name:
        return 8 if size >= 12 else 7
    return 7
