"""Read a bounded first viewport from an XLSX package for fast local preview.

This module is deliberately read-only. LibreOffice remains authoritative for the
full workbook model, edits, save, and print.
"""

from __future__ import annotations

import posixpath
import re
import zipfile
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Any


_MAIN_NS = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
_REL_NS = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
_PKG_REL_NS = "http://schemas.openxmlformats.org/package/2006/relationships"
_MAX_SHARED_STRINGS_BYTES = 64 * 1024 * 1024
_MAX_SHARED_STRINGS = 1_000_000
_MAX_SHARED_STRING_CHARS = 64 * 1024 * 1024
_CELL_REF = re.compile(r"^([A-Z]+)([1-9][0-9]*)$")
_DIMENSION_REF = re.compile(r"^[A-Z]+([1-9][0-9]*):([A-Z]+)([1-9][0-9]*)$")
_MERGE_REF_ATTR = re.compile(r"<[^>]*mergeCell\b[^>]*\bref=\"([^\"]+)\"", re.IGNORECASE)
# 2646 hmm ↔ 8,43 ký tự Excel; 529 hmm ↔ 15 pt. JS đổi hmm → px bằng * 96 / 2540.
#: Sheet to hơn mức này (byte SAU giải nén) thì KHÔNG quét `<mergeCells>` trong lần dựng
#: cửa sổ đầu — vẽ trước cho nhanh, ô gộp vá sau. 8 MB chọn theo số đo 28 tệp LAN: mọi tệp
#: dưới ngưỡng này quét ô gộp hết dưới 25 ms, còn lan14 (65 MB) tốn 183 ms.
_MERGE_INLINE_LIMIT_BYTES = 8 * 1024 * 1024

_DEFAULT_COL_HMM = 2646
_DEFAULT_ROW_HMM = 529
_HMM_PER_CHAR = _DEFAULT_COL_HMM / 8.43
_HMM_PER_POINT = 2540 / 72
# Mã dựng sẵn ECMA 0–49. 14 và các mã ngày 27–36 theo locale vi-VN (Excel vi-VN:
# 14 = dd/mm/yyyy) để serial ngày hiện thành chuỗi ngày, không còn số thô.
_BUILTIN_NUM_FMTS = {
    0: "General", 1: "0", 2: "0.00", 3: "#,##0", 4: "#,##0.00",
    5: '"$"#,##0_);("$"#,##0)', 6: '"$"#,##0_);[Red]("$"#,##0)',
    7: '"$"#,##0.00_);("$"#,##0.00)', 8: '"$"#,##0.00_);[Red]("$"#,##0.00)',
    9: "0%", 10: "0.00%", 11: "0.00E+00", 12: "# ?/?", 13: "# ??/??",
    14: "dd/mm/yyyy", 15: "d-mmm-yy", 16: "d-mmm", 17: "mmm-yy",
    18: "h:mm AM/PM", 19: "h:mm:ss AM/PM", 20: "h:mm", 21: "h:mm:ss",
    22: "dd/mm/yyyy h:mm", 23: "General", 24: "General", 25: "General", 26: "General",
    27: "dd/mm/yyyy", 28: "dd/mm/yyyy", 29: "dd/mm/yyyy", 30: "dd/mm/yyyy", 31: "dd/mm/yyyy",
    32: "h:mm:ss", 33: "h:mm:ss", 34: "h:mm:ss", 35: "h:mm:ss", 36: "dd/mm/yyyy",
    37: "#,##0 ;(#,##0)", 38: "#,##0 ;[Red](#,##0)",
    39: "#,##0.00;(#,##0.00)", 40: "#,##0.00;[Red](#,##0.00)",
    41: '_(* #,##0_);_(* (#,##0);_(* "-"_);_(@_)',
    42: '_($* #,##0_);_($* (#,##0);_(* "-"_);_(@_)',
    43: '_(* #,##0.00_);_(* (#,##0.00);_(* "-"??_);_(@_)',
    44: '_($* #,##0.00_);_($* (#,##0.00);_(* "-"??_);_(@_)',
    45: "mm:ss", 46: "[h]:mm:ss", 47: "mmss.0", 48: "##0.0E+0", 49: "@",
}


def _column_number(label: str) -> int:
    number = 0
    for char in label:
        number = number * 26 + ord(char) - ord("A") + 1
    return number


def _resolve_sheet_target(target: str) -> str:
    target = str(target or "").replace("\\", "/")
    if not target or ":" in target or target.startswith("//"):
        raise ValueError("Workbook sheet relationship is not a local package path.")
    resolved = target.lstrip("/") if target.startswith("/") else posixpath.join("xl", target)
    resolved = posixpath.normpath(resolved)
    if resolved == ".." or resolved.startswith("../") or not resolved.startswith("xl/"):
        raise ValueError("Workbook sheet relationship escapes the XLSX package.")
    return resolved


def _read_shared_strings(package: zipfile.ZipFile) -> list[str]:
    try:
        info = package.getinfo("xl/sharedStrings.xml")
    except KeyError:
        return []
    if info.file_size > _MAX_SHARED_STRINGS_BYTES:
        raise ValueError("The XLSX shared-string table is too large for fast preview.")
    strings: list[str] = []
    total_chars = 0
    with package.open(info) as stream:
        for _, item in ET.iterparse(stream, events=("end",)):
            if item.tag == f"{{{_MAIN_NS}}}si":
                value = "".join(node.text or "" for node in item.iter() if node.tag == f"{{{_MAIN_NS}}}t")
                total_chars += len(value)
                if len(strings) >= _MAX_SHARED_STRINGS or total_chars > _MAX_SHARED_STRING_CHARS:
                    raise ValueError("The XLSX shared-string table exceeds the preview limit.")
                strings.append(value)
                item.clear()
    return strings


def _numeric_value(raw: str) -> int | float | str:
    try:
        if not any(char in raw for char in ".eE"):
            return int(raw)
        return float(raw)
    except (ValueError, OverflowError):
        return raw


def _parse_dimension(reference: str | None) -> tuple[int, int] | None:
    if not reference:
        return None
    end = str(reference).split(":", 1)[-1]
    match = re.fullmatch(r"([A-Z]+)([1-9][0-9]*)", end)
    if not match:
        return None
    return int(match.group(2)), _column_number(match.group(1))


def _local_tag(tag: str) -> str:
    return tag.rsplit("}", 1)[-1]


def _chars_to_hmm(width_chars: float) -> int:
    return max(0, int(round(float(width_chars) * _HMM_PER_CHAR)))


def _points_to_hmm(points: float) -> int:
    return max(0, int(round(float(points) * _HMM_PER_POINT)))


def _truthy(value: str | None) -> bool:
    return str(value or "").strip().lower() in {"1", "true"}


def _cell_rc(reference: str) -> tuple[int, int] | None:
    match = _CELL_REF.fullmatch(str(reference or "").strip())
    if match is None:
        return None
    return int(match.group(2)) - 1, _column_number(match.group(1)) - 1


def _clip_rect(
    r0: int, c0: int, r1: int, c1: int, start_row: int, start_col: int, row_limit: int, col_limit: int
) -> dict[str, int] | None:
    wr0 = max(r0, start_row)
    wc0 = max(c0, start_col)
    wr1 = min(r1, start_row + row_limit - 1)
    wc1 = min(c1, start_col + col_limit - 1)
    if wr0 > wr1 or wc0 > wc1:
        return None
    return {"r0": wr0 - start_row, "c0": wc0 - start_col, "r1": wr1 - start_row, "c1": wc1 - start_col}


def _parse_merge_ref(reference: str) -> tuple[int, int, int, int] | None:
    parts = str(reference or "").split(":")
    start = _cell_rc(parts[0])
    end = _cell_rc(parts[-1]) if len(parts) > 1 else start
    if start is None or end is None:
        return None
    r0, c0 = start
    r1, c1 = end
    if r1 < r0:
        r0, r1 = r1, r0
    if c1 < c0:
        c0, c1 = c1, c0
    return r0, c0, r1, c1


def _merges_from_xml_bytes(
    blob: bytes, start_row: int, start_col: int, row_limit: int, col_limit: int
) -> list[dict[str, int]]:
    merges: list[dict[str, int]] = []
    text = blob.decode("utf-8", errors="ignore")
    for ref in _MERGE_REF_ATTR.findall(text):
        parsed = _parse_merge_ref(ref)
        if parsed is None:
            continue
        clipped = _clip_rect(*parsed, start_row, start_col, row_limit, col_limit)
        if clipped is not None:
            merges.append(clipped)
    return merges


def _scan_merge_bytes(chunk: bytes, state: dict[str, Any]) -> bool:
    """Feed worksheet bytes; return True once the mergeCells block is complete."""
    if state.get("done"):
        return True
    captured: bytearray = state.setdefault("captured", bytearray())
    if state.get("capturing"):
        captured.extend(chunk)
        blob = bytes(captured)
        if b"</mergeCells>" in blob or b"</mergeCells >" in blob:
            state["done"] = True
            return True
        if b"/>" in blob[:400] and b"mergeCell" not in blob[blob.find(b"mergeCells") + 10:400]:
            state["done"] = True
            return True
        if len(captured) > 2_000_000:
            state["done"] = True
            return True
        return False
    data = state.get("tail", b"") + chunk
    idx = data.find(b"mergeCells")
    if idx >= 0:
        start = data.rfind(b"<", 0, idx)
        state["capturing"] = True
        captured.extend(data[start if start >= 0 else idx:])
        state["tail"] = b""
        return _scan_merge_bytes(b"", state)
    keep = 16
    state["tail"] = data[-keep:] if len(data) > keep else data
    return False


#: Bảng màu chỉ số cũ của Excel (`<color indexed="N"/>`). 0–7 lặp lại ở 8–15 theo đặc tả;
#: 64/65 là "tự động" (màu hệ thống) nên trả None thay vì đoán đen/trắng.
_INDEXED_COLORS = [
    0x000000, 0xFFFFFF, 0xFF0000, 0x00FF00, 0x0000FF, 0xFFFF00, 0xFF00FF, 0x00FFFF,
    0x000000, 0xFFFFFF, 0xFF0000, 0x00FF00, 0x0000FF, 0xFFFF00, 0xFF00FF, 0x00FFFF,
    0x800000, 0x008000, 0x000080, 0x808000, 0x800080, 0x008080, 0xC0C0C0, 0x808080,
    0x9999FF, 0x993366, 0xFFFFCC, 0xCCFFFF, 0x660066, 0xFF8080, 0x0066CC, 0xCCCCFF,
    0x000080, 0xFF00FF, 0xFFFF00, 0x00FFFF, 0x800080, 0x800000, 0x008080, 0x0000FF,
    0x00CCFF, 0xCCFFFF, 0xCCFFCC, 0xFFFF99, 0x99CCFF, 0xFF99CC, 0xCC99FF, 0xFFCC99,
    0x3366FF, 0x33CCCC, 0x99CC00, 0xFFCC00, 0xFF9900, 0xFF6600, 0x666699, 0x969696,
    0x003366, 0x339966, 0x003300, 0x333300, 0x993300, 0x993366, 0x333399, 0x333333,
]

#: Thứ tự chỉ số `theme="N"` của XLSX KHÁC thứ tự thẻ trong `<a:clrScheme>`: hai cặp đầu
#: đảo nhau (0=lt1, 1=dk1, 2=lt2, 3=dk2), từ 4 trở đi là accent1..6, hlink, folHlink.
_THEME_ORDER = ["lt1", "dk1", "lt2", "dk2", "accent1", "accent2", "accent3",
                "accent4", "accent5", "accent6", "hlink", "folHlink"]

#: Tên cạnh viền trong `<border>` → khóa ngắn gửi cho giao diện. Rút ngắn vì payload xem
#: nhanh gửi theo từng khối định dạng, mà bảng có khung thì gần như khối nào cũng có viền.
#: `<diagonal>`/`<vertical>`/`<horizontal>` cố tình bỏ: ô thường không dùng, CSS cũng không
#: vẽ được viền chéo bằng `border`.
_BORDER_EDGES = {"left": "l", "right": "r", "top": "t", "bottom": "b"}


def _rgb_from_hex(text: str | None) -> int | None:
    """`FFRRGGBB` hoặc `RRGGBB` → số nguyên 0xRRGGBB (bỏ kênh alpha)."""
    if not text:
        return None
    value = text.strip()
    if len(value) == 8:
        value = value[2:]
    if len(value) != 6:
        return None
    try:
        return int(value, 16)
    except ValueError:
        return None


def _apply_tint(rgb: int, tint: float) -> int:
    """Áp `tint` của màu theme.

    Excel tính tint trong không gian HLS. Đây là phép XẤP XỈ tuyến tính trên từng kênh —
    lệch vài phần trăm sắc độ. Bản vẽ này chỉ sống vài giây trước khi mô hình đầy đủ thay
    thế nên chấp nhận được; ghi rõ ở đây để sau không ai tưởng đã làm đúng đặc tả.
    """
    if not tint:
        return rgb
    out = 0
    for shift in (16, 8, 0):
        channel = (rgb >> shift) & 0xFF
        if tint > 0:
            channel = channel + (255 - channel) * tint
        else:
            channel = channel * (1 + tint)
        out |= max(0, min(255, int(round(channel)))) << shift
    return out


def _load_theme_colors(package: zipfile.ZipFile) -> list[int]:
    """Bảng màu theme theo đúng thứ tự chỉ số của XLSX; rỗng nếu tệp không có theme."""
    name = next((n for n in package.namelist()
                 if n.lower().startswith("xl/theme/") and n.lower().endswith(".xml")), None)
    if name is None:
        return []
    try:
        root = ET.fromstring(package.read(name))
    except (KeyError, ET.ParseError):
        return []
    scheme = next((node for node in root.iter() if _local_tag(node.tag) == "clrScheme"), None)
    if scheme is None:
        return []
    by_name: dict[str, int] = {}
    for slot in list(scheme):
        key = _local_tag(slot.tag)
        for child in slot:
            tag = _local_tag(child.tag)
            if tag == "srgbClr":
                rgb = _rgb_from_hex(child.attrib.get("val"))
            elif tag == "sysClr":
                rgb = _rgb_from_hex(child.attrib.get("lastClr"))
            else:
                continue
            if rgb is not None:
                by_name[key] = rgb
            break
    return [by_name.get(key, 0) for key in _THEME_ORDER] if by_name else []


def _color_value(node: "ET.Element | None", theme: list[int]) -> int | None:
    """`<color>` của XLSX → số nguyên 0xRRGGBB; None nếu là màu tự động hoặc không rõ."""
    if node is None:
        return None
    if _truthy(node.attrib.get("auto")):
        return None
    rgb = _rgb_from_hex(node.attrib.get("rgb"))
    if rgb is None and node.attrib.get("indexed") is not None:
        try:
            index = int(node.attrib["indexed"])
        except (TypeError, ValueError):
            index = -1
        if 0 <= index < len(_INDEXED_COLORS):
            rgb = _INDEXED_COLORS[index]
    if rgb is None and node.attrib.get("theme") is not None and theme:
        try:
            index = int(node.attrib["theme"])
        except (TypeError, ValueError):
            index = -1
        if 0 <= index < len(theme):
            rgb = theme[index]
    if rgb is None:
        return None
    try:
        tint = float(node.attrib.get("tint", "0") or 0)
    except (TypeError, ValueError):
        tint = 0.0
    return _apply_tint(rgb, tint)


def _load_cell_num_fmts(package: zipfile.ZipFile) -> list[str]:
    """Map cellXfs index → Excel format code. styles.xml is small; the sheet is not."""
    try:
        styles_xml = package.read("xl/styles.xml")
    except KeyError:
        return []
    root = ET.fromstring(styles_xml)
    codes = dict(_BUILTIN_NUM_FMTS)
    for node in root.iter():
        if _local_tag(node.tag) != "numFmt":
            continue
        try:
            fmt_id = int(node.attrib.get("numFmtId", ""))
        except (TypeError, ValueError):
            continue
        format_code = node.attrib.get("formatCode")
        if format_code is not None:
            codes[fmt_id] = format_code

    def xf_entries(section: str) -> list[tuple[int, str | None, str | None]]:
        parent = None
        for node in root.iter():
            if _local_tag(node.tag) == section:
                parent = node
                break
        if parent is None:
            return []
        entries: list[tuple[int, str | None, str | None]] = []
        for xf in list(parent):
            if _local_tag(xf.tag) != "xf":
                continue
            try:
                num_id = int(xf.attrib.get("numFmtId", "0"))
            except (TypeError, ValueError):
                num_id = 0
            entries.append((num_id, xf.attrib.get("applyNumberFormat"), xf.attrib.get("xfId")))
        return entries

    style_xfs = xf_entries("cellStyleXfs")
    cell_xfs = xf_entries("cellXfs")
    resolved: list[str] = []
    for num_id, apply, xf_id in cell_xfs:
        if apply in {"0", "false"} and xf_id is not None and style_xfs:
            try:
                num_id = style_xfs[int(xf_id)][0]
            except (TypeError, ValueError, IndexError):
                pass
        resolved.append(codes.get(num_id, "General"))
    return resolved


def _load_cell_appearance(package: zipfile.ZipFile) -> list[dict[str, Any]]:
    """cellXfs index → dáng vẻ ô (phông, đậm/nghiêng, màu chữ, màu nền, căn lề, viền).

    Chỉ đọc `styles.xml` (và `theme1.xml`) — cả hai đều nhỏ, đọc MỘT lần cho cả tệp, nên
    chi phí không phụ thuộc số ô. Khóa trả về trùng tên với `viewFormatToStyle` của
    `sheet-quick-view.js` đã có sẵn, để không phải viết thêm lớp chuyển đổi nào.
    """
    try:
        root = ET.fromstring(package.read("xl/styles.xml"))
    except (KeyError, ET.ParseError):
        return []
    theme = _load_theme_colors(package)

    def section(name: str) -> list[ET.Element]:
        parent = next((node for node in root.iter() if _local_tag(node.tag) == name), None)
        return list(parent) if parent is not None else []

    fonts: list[dict[str, Any]] = []
    for font in section("fonts"):
        info: dict[str, Any] = {}
        for child in font:
            tag = _local_tag(child.tag)
            val = child.attrib.get("val")
            if tag == "b" and val != "0":
                info["weight"] = 700
            elif tag == "i" and val != "0":
                info["posture"] = "italic"
            elif tag == "u" and val != "none":
                info["underline"] = 1
            elif tag == "strike" and val != "0":
                info["strike"] = 1
            elif tag == "sz" and val:
                try:
                    info["size"] = float(val)
                except ValueError:
                    pass
            elif tag in {"name", "rFont"} and val:
                info["font"] = val
            elif tag == "color":
                color = _color_value(child, theme)
                if color is not None:
                    info["color"] = color
        fonts.append(info)

    fills: list[int | None] = []
    for fill in section("fills"):
        pattern = next((c for c in fill if _local_tag(c.tag) == "patternFill"), None)
        if pattern is None or pattern.attrib.get("patternType") in {None, "none"}:
            fills.append(None)
            continue
        fg = next((c for c in pattern if _local_tag(c.tag) == "fgColor"), None)
        bg = next((c for c in pattern if _local_tag(c.tag) == "bgColor"), None)
        # patternType="solid": màu HIỂN THỊ nằm ở fgColor, không phải bgColor — chỗ này
        # ngược trực giác và là lỗi kinh điển khi đọc XLSX.
        color = _color_value(fg, theme)
        if color is None:
            color = _color_value(bg, theme)
        fills.append(color)

    borders: list[dict[str, str]] = []
    for border in section("borders"):
        edges: dict[str, str] = {}
        for child in border:
            key = _BORDER_EDGES.get(_local_tag(child.tag))
            if key is None:
                continue
            line = child.attrib.get("style")
            if not line or line == "none":
                continue
            color = _color_value(
                next((c for c in child if _local_tag(c.tag) == "color"), None), theme
            )
            # Viền KHÔNG khai màu (hoặc `indexed="64"` = màu hệ thống) thì Excel vẽ đen;
            # nếu để None thì giao diện sẽ bỏ luôn cạnh đó và bảng mất khung.
            edges[key] = f"{line}|#{(0 if color is None else color) & 0xFFFFFF:06x}"
        borders.append(edges)

    def xf_appearance(xf: ET.Element) -> dict[str, Any]:
        out: dict[str, Any] = {}
        if xf.attrib.get("applyFont") not in {"0", "false"}:
            try:
                out.update(fonts[int(xf.attrib.get("fontId", "0"))])
            except (TypeError, ValueError, IndexError):
                pass
        if xf.attrib.get("applyFill") not in {"0", "false"}:
            try:
                fill = fills[int(xf.attrib.get("fillId", "0"))]
            except (TypeError, ValueError, IndexError):
                fill = None
            if fill is not None:
                out["bg"] = fill
        if xf.attrib.get("applyBorder") not in {"0", "false"}:
            try:
                edges = borders[int(xf.attrib.get("borderId", "0"))]
            except (TypeError, ValueError, IndexError):
                edges = {}
            # Chỉ gắn khi có cạnh: `borderId="0"` (không viền) không được xóa viền mà kiểu ô
            # đã đặt, vì ô chỉ ghi đè những gì nó thực sự khai.
            if edges:
                out["border"] = dict(edges)
        alignment = next((c for c in xf if _local_tag(c.tag) == "alignment"), None)
        if alignment is not None and xf.attrib.get("applyAlignment") not in {"0", "false"}:
            if alignment.attrib.get("horizontal"):
                out["halign"] = alignment.attrib["horizontal"]
            if alignment.attrib.get("vertical"):
                out["valign"] = alignment.attrib["vertical"]
            if _truthy(alignment.attrib.get("wrapText")):
                out["wrap"] = True
        return out

    style_xfs = section("cellStyleXfs")
    resolved: list[dict[str, Any]] = []
    for xf in section("cellXfs"):
        info: dict[str, Any] = {}
        # Định dạng của KIỂU Ô là nền, định dạng riêng của ô đè lên.
        xf_id = xf.attrib.get("xfId")
        if xf_id is not None and style_xfs:
            try:
                info.update(xf_appearance(style_xfs[int(xf_id)]))
            except (TypeError, ValueError, IndexError):
                pass
        info.update(xf_appearance(xf))
        resolved.append(info)
    return resolved


def _format_blocks(
    fmt_grid: list[list[Any]],
    num_fmts: list[str] | None = None,
    looks: list[dict[str, Any]] | None = None,
) -> list[dict[str, Any]]:
    """Gộp các ô LIỀN NHAU cùng một định dạng thành một khối.

    Ô trong lưới là CHỈ SỐ `cellXfs` (hoặc mã định dạng số dạng chuỗi, cho mã gọi cũ và
    cho test). Gộp theo khóa giúp payload không phình: một hàng tiêu đề 20 ô cùng kiểu
    chỉ còn một khối.
    """
    num_fmts = num_fmts or []
    looks = looks or []

    def describe(key: Any) -> dict[str, Any]:
        if isinstance(key, str):
            return {"numFmt": key}
        out: dict[str, Any] = {}
        if 0 <= key < len(looks):
            out.update(looks[key])
        if 0 <= key < len(num_fmts):
            code = num_fmts[key]
            if code and code != "General":
                out["numFmt"] = code
        return out

    blocks: list[dict[str, Any]] = []
    for row_index, row in enumerate(fmt_grid):
        col = 0
        width = len(row)
        while col < width:
            key = row[col]
            if key == "" or key is None:
                col += 1
                continue
            end = col
            while end + 1 < width and row[end + 1] == key:
                end += 1
            described = describe(key)
            if described:
                blocks.append({"r0": row_index, "c0": col, "r1": row_index, "c1": end, **described})
            col = end + 1
    return blocks


def parse_xlsx_preview(
    source_path: str | Path,
    max_rows: int = 40,
    max_cols: int = 20,
    *,
    sheet_index: int | None = None,
    start_row: int = 0,
    start_col: int = 0,
) -> dict[str, Any]:
    """Return a bounded viewport and workbook sheet names using local OOXML only."""
    row_limit = max(1, min(int(max_rows), 200))
    col_limit = max(1, min(int(max_cols), 100))
    start_row = max(0, int(start_row))
    start_col = max(0, int(start_col))
    with zipfile.ZipFile(source_path, "r") as package:
        names = set(package.namelist())
        if "xl/workbook.xml" not in names or "xl/_rels/workbook.xml.rels" not in names:
            raise ValueError("The XLSX workbook manifest is incomplete.")
        workbook = ET.fromstring(package.read("xl/workbook.xml"))
        relationships = ET.fromstring(package.read("xl/_rels/workbook.xml.rels"))
        relationship_targets = {}
        for relation in relationships.findall(f"{{{_PKG_REL_NS}}}Relationship"):
            if relation.attrib.get("TargetMode", "").lower() == "external":
                continue
            relationship_targets[relation.attrib.get("Id", "")] = relation.attrib.get("Target", "")

        workbook_view = workbook.find(f"{{{_MAIN_NS}}}bookViews/{{{_MAIN_NS}}}workbookView")
        try:
            active_index = int(workbook_view.attrib.get("activeTab", "0")) if workbook_view is not None else 0
        except (TypeError, ValueError):
            active_index = 0
        sheet_elements = workbook.findall(f"{{{_MAIN_NS}}}sheets/{{{_MAIN_NS}}}sheet")
        if not sheet_elements:
            raise ValueError("The XLSX workbook contains no worksheets.")
        active_index = max(0, min(active_index, len(sheet_elements) - 1))
        if sheet_index is not None:
            active_index = max(0, min(int(sheet_index), len(sheet_elements) - 1))
        sheets = [
            {"name": element.attrib.get("name", f"Sheet{index + 1}"), "rows": 1, "cols": 1,
             "dimensions_known": False}
            for index, element in enumerate(sheet_elements)
        ]
        active_sheet = sheet_elements[active_index]
        relationship_id = active_sheet.attrib.get(f"{{{_REL_NS}}}id", "")
        sheet_target = _resolve_sheet_target(relationship_targets.get(relationship_id, ""))
        if sheet_target not in names:
            raise ValueError("The active XLSX worksheet is missing.")
        shared_strings = _read_shared_strings(package)
        xf_codes = _load_cell_num_fmts(package)
        xf_looks = _load_cell_appearance(package)
        # `<mergeCells>` nằm SAU `<sheetData>`, nên muốn biết ô gộp thì phải giải nén hết
        # sheet. Trên lan14 (65 MB sau giải nén) riêng việc đó tốn ~183 ms, gấp 6,7 lần cả
        # phần dựng cửa sổ. Với sheet lớn: VẼ TRƯỚC, báo `merges_pending`, rồi giao diện
        # gọi `parse_xlsx_preview_merges` ở luồng nền và vá ô gộp vào sau.
        try:
            sheet_bytes = package.getinfo(sheet_target).file_size
        except KeyError:
            sheet_bytes = 0
        scan_merges_now = sheet_bytes <= _MERGE_INLINE_LIMIT_BYTES

        row_count = col_count = 1
        dimension_ref = None
        values: list[list[Any]] = []
        formulas: list[list[str]] = []
        strings: list[list[str]] = []
        fmt_grid: list[list[str]] = []
        default_col_hmm = _DEFAULT_COL_HMM
        default_row_hmm = _DEFAULT_ROW_HMM
        col_widths_raw: list[int | None] = [None] * col_limit
        col_hidden_raw = [False] * col_limit
        col_xf: list[int | None] = [None] * col_limit
        row_heights_raw: list[int | None] = [None] * row_limit
        row_hidden_raw = [False] * row_limit
        merges: list[dict[str, int]] = []
        last_row_index = 0
        stop_row = start_row + row_limit
        row_tag = f"{{{_MAIN_NS}}}row"
        cell_tag = f"{{{_MAIN_NS}}}c"
        dimension_tag = f"{{{_MAIN_NS}}}dimension"
        format_pr_tag = f"{{{_MAIN_NS}}}sheetFormatPr"
        col_tag = f"{{{_MAIN_NS}}}col"
        merge_tag = f"{{{_MAIN_NS}}}mergeCell"
        value_tag = f"{{{_MAIN_NS}}}v"
        formula_tag = f"{{{_MAIN_NS}}}f"
        text_tag = f"{{{_MAIN_NS}}}t"

        def ensure_row(local_row: int) -> None:
            nonlocal col_count
            while len(values) <= local_row:
                width = min(max(col_count - start_col, 1), col_limit)
                values.append([""] * width)
                formulas.append([""] * width)
                strings.append([""] * width)
                fmt_grid.append([""] * width)

        def handle_col(element: ET.Element) -> None:
            try:
                min_c = int(element.attrib.get("min", "1"))
                max_c = int(element.attrib.get("max", str(min_c)))
            except (TypeError, ValueError):
                return
            window_lo = start_col + 1
            window_hi = start_col + col_limit
            lo = max(min_c, window_lo)
            hi = min(max_c, window_hi)
            if lo > hi:
                return
            width_attr = element.attrib.get("width")
            hmm = None
            if width_attr:
                try:
                    hmm = _chars_to_hmm(float(width_attr))
                except (TypeError, ValueError):
                    hmm = None
            hidden = _truthy(element.attrib.get("hidden"))
            style_attr = element.attrib.get("style")
            xf_index = None
            if style_attr:
                try:
                    xf_index = int(style_attr)
                except (TypeError, ValueError):
                    xf_index = None
            for column_1 in range(lo, hi + 1):
                local_col = column_1 - start_col - 1
                if hmm is not None:
                    col_widths_raw[local_col] = hmm
                if hidden:
                    col_hidden_raw[local_col] = True
                if xf_index is not None:
                    col_xf[local_col] = xf_index

        def handle_row(element: ET.Element) -> int:
            nonlocal last_row_index, col_count
            try:
                row_index = int(element.attrib.get("r", ""))
            except ValueError:
                row_index = 0
            if row_index < 1:
                row_index = last_row_index + 1
            last_row_index = row_index
            if not (start_row < row_index <= stop_row):
                return row_index
            local_row = row_index - start_row - 1
            height_attr = element.attrib.get("ht")
            if height_attr:
                try:
                    row_heights_raw[local_row] = _points_to_hmm(float(height_attr))
                except (TypeError, ValueError):
                    pass
            if _truthy(element.attrib.get("hidden")):
                row_hidden_raw[local_row] = True
            row_xf = None
            row_style = element.attrib.get("s")
            if row_style:
                try:
                    row_xf = int(row_style)
                except (TypeError, ValueError):
                    row_xf = None
            ensure_row(local_row)
            row_values = values[local_row]
            row_formulas = formulas[local_row]
            row_strings = strings[local_row]
            row_fmts = fmt_grid[local_row]
            for cell in element.findall(cell_tag):
                reference = _CELL_REF.fullmatch(cell.attrib.get("r", ""))
                if reference is None:
                    continue
                row_from_ref = int(reference.group(2))
                column = _column_number(reference.group(1)) - 1
                if row_from_ref != row_index or column < start_col or column >= start_col + col_limit:
                    continue
                local_col = column - start_col
                if local_col >= len(row_values):
                    if dimension_ref:
                        continue
                    extra = local_col + 1 - len(row_values)
                    row_values.extend([""] * extra)
                    row_formulas.extend([""] * extra)
                    row_strings.extend([""] * extra)
                    row_fmts.extend([""] * extra)
                    col_count = max(col_count, column + 1)
                value_node = cell.find(value_tag)
                formula_node = cell.find(formula_tag)
                raw_value = value_node.text if value_node is not None and value_node.text is not None else ""
                cell_type = cell.attrib.get("t", "")
                value: Any = raw_value
                if cell_type == "s" and raw_value:
                    string_index = int(raw_value)
                    if string_index < 0 or string_index >= len(shared_strings):
                        raise ValueError("The XLSX cell refers to a missing shared string.")
                    value = shared_strings[string_index]
                elif cell_type == "inlineStr":
                    value = "".join(node.text or "" for node in cell.iter() if node.tag == text_tag)
                elif cell_type == "b":
                    value = raw_value == "1"
                elif cell_type in {"", "n"} and raw_value:
                    value = _numeric_value(raw_value)
                row_values[local_col] = value
                row_strings[local_col] = value if isinstance(value, str) else ("TRUE" if value is True else "FALSE" if value is False else str(value))
                if formula_node is not None and formula_node.text:
                    row_formulas[local_col] = "=" + formula_node.text
                xf_index = None
                style_attr = cell.attrib.get("s")
                if style_attr:
                    try:
                        xf_index = int(style_attr)
                    except (TypeError, ValueError):
                        xf_index = None
                if xf_index is None:
                    xf_index = col_xf[local_col] if local_col < len(col_xf) else None
                if xf_index is None:
                    xf_index = row_xf
                # Lưới giữ CHỈ SỐ cellXfs chứ không phải mã định dạng: một chỉ số mang
                # đủ cả định dạng số lẫn phông/màu/căn lề, và gộp khối chính xác hơn.
                if xf_index is not None and 0 <= xf_index < max(len(xf_codes), len(xf_looks)):
                    code = xf_codes[xf_index] if xf_index < len(xf_codes) else ""
                    look = xf_looks[xf_index] if xf_index < len(xf_looks) else {}
                    if (code and code != "General") or look:
                        row_fmts[local_col] = xf_index
            return row_index

        with package.open(sheet_target) as sheet_stream:
            pull = ET.XMLPullParser(events=("end",))
            past_window = False
            merge_state: dict[str, Any] = {}
            while True:
                chunk = sheet_stream.read(65536)
                if past_window:
                    if not scan_merges_now:
                        break
                    if chunk and _scan_merge_bytes(chunk, merge_state):
                        break
                    if not chunk:
                        break
                    continue
                if chunk:
                    pull.feed(chunk)
                else:
                    pull.close()
                for _, element in pull.read_events():
                    tag = element.tag
                    if tag == dimension_tag:
                        dimension_ref = element.attrib.get("ref")
                        dimensions = _parse_dimension(dimension_ref)
                        if dimensions:
                            row_count, col_count = dimensions
                        element.clear()
                    elif tag == format_pr_tag:
                        default_col = element.attrib.get("defaultColWidth")
                        default_row = element.attrib.get("defaultRowHeight")
                        if default_col:
                            try:
                                default_col_hmm = _chars_to_hmm(float(default_col))
                            except (TypeError, ValueError):
                                pass
                        if default_row:
                            try:
                                default_row_hmm = _points_to_hmm(float(default_row))
                            except (TypeError, ValueError):
                                pass
                        element.clear()
                    elif tag == col_tag:
                        handle_col(element)
                        element.clear()
                    elif tag == merge_tag:
                        parsed = _parse_merge_ref(element.attrib.get("ref", ""))
                        if parsed is not None:
                            clipped = _clip_rect(*parsed, start_row, start_col, row_limit, col_limit)
                            if clipped is not None:
                                merges.append(clipped)
                        element.clear()
                    elif tag == row_tag:
                        if not past_window:
                            row_index = handle_row(element)
                            if row_index >= stop_row:
                                past_window = True
                        element.clear()
                if not chunk:
                    break
            if merge_state.get("captured") and not merges:
                merges = _merges_from_xml_bytes(
                    bytes(merge_state["captured"]), start_row, start_col, row_limit, col_limit
                )

        row_count = max(1, row_count)
        col_count = max(1, col_count)
        preview_rows = max(1, min(max(0, row_count - start_row), row_limit))
        preview_cols = max(1, min(max(0, col_count - start_col), col_limit))
        if not dimension_ref:
            preview_cols = max(preview_cols, min(max((len(row) for row in values), default=0), col_limit))
        while len(values) < preview_rows:
            values.append([""] * preview_cols)
            formulas.append([""] * preview_cols)
            strings.append([""] * preview_cols)
            fmt_grid.append([""] * preview_cols)
        values = [(row[:preview_cols] + [""] * max(0, preview_cols - len(row))) for row in values[:preview_rows]]
        formulas = [(row[:preview_cols] + [""] * max(0, preview_cols - len(row))) for row in formulas[:preview_rows]]
        strings = [(row[:preview_cols] + [""] * max(0, preview_cols - len(row))) for row in strings[:preview_rows]]
        fmt_grid = [(row[:preview_cols] + [""] * max(0, preview_cols - len(row))) for row in fmt_grid[:preview_rows]]
        col_widths = [
            col_widths_raw[index] if index < len(col_widths_raw) and col_widths_raw[index] is not None else default_col_hmm
            for index in range(preview_cols)
        ]
        row_heights = [
            row_heights_raw[index] if index < len(row_heights_raw) and row_heights_raw[index] is not None else default_row_hmm
            for index in range(preview_rows)
        ]
        col_hidden = [bool(col_hidden_raw[index]) if index < len(col_hidden_raw) else False for index in range(preview_cols)]
        row_hidden = [bool(row_hidden_raw[index]) if index < len(row_hidden_raw) else False for index in range(preview_rows)]
        active_name = active_sheet.attrib.get("name", f"Sheet{active_index + 1}")
        sheets[active_index].update({"rows": row_count, "cols": col_count, "dimensions_known": bool(dimension_ref)})
        return {
            "ok": True,
            "sheet": active_index,
            "sheets": sheets,
            "window": {
                "ok": True,
                "values": values,
                "formulas": formulas,
                "strings": strings,
                "col_widths": col_widths,
                "row_heights": row_heights,
                "col_hidden": col_hidden,
                "row_hidden": row_hidden,
                "formats": _format_blocks(fmt_grid, xf_codes, xf_looks),
                "merges": merges,
                # Giao diện đọc cờ này để biết còn phải hỏi ô gộp ở luồng nền.
                "merges_pending": not scan_merges_now,
                "sheet_rows": row_count,
                "sheet_cols": col_count,
            },
            "active_sheet_name": active_name,
            "rows": preview_rows,
            "cols": preview_cols,
        }


def parse_xlsx_preview_merges(
    source_path: str | Path,
    *,
    sheet_index: int | None = None,
    max_rows: int = 40,
    max_cols: int = 20,
    start_row: int = 0,
    start_col: int = 0,
) -> dict[str, Any]:
    """CHỈ đọc `<mergeCells>` của một sheet, cắt về đúng cửa sổ đang vẽ.

    Dùng cho sheet lớn, nơi `parse_xlsx_preview` trả `merges_pending: True` để vẽ ngay.
    Không dựng ô, không đọc chuỗi chia sẻ, không đọc định dạng — chỉ chạy dọc tệp tìm
    đuôi `<mergeCells>`.
    """
    row_limit = max(1, min(int(max_rows), 200))
    col_limit = max(1, min(int(max_cols), 100))
    start_row = max(0, int(start_row))
    start_col = max(0, int(start_col))
    with zipfile.ZipFile(source_path) as package:
        names = set(package.namelist())
        workbook = ET.fromstring(package.read("xl/workbook.xml"))
        relationships = ET.fromstring(package.read("xl/_rels/workbook.xml.rels"))
        targets = {
            relation.attrib.get("Id", ""): relation.attrib.get("Target", "")
            for relation in relationships.findall(f"{{{_PKG_REL_NS}}}Relationship")
            if relation.attrib.get("TargetMode", "").lower() != "external"
        }
        sheet_elements = workbook.findall(f"{{{_MAIN_NS}}}sheets/{{{_MAIN_NS}}}sheet")
        if not sheet_elements:
            raise ValueError("The XLSX workbook contains no worksheets.")
        view = workbook.find(f"{{{_MAIN_NS}}}bookViews/{{{_MAIN_NS}}}workbookView")
        try:
            index = int(view.attrib.get("activeTab", "0")) if view is not None else 0
        except (TypeError, ValueError):
            index = 0
        if sheet_index is not None:
            index = int(sheet_index)
        index = max(0, min(index, len(sheet_elements) - 1))
        target = _resolve_sheet_target(targets.get(sheet_elements[index].attrib.get(f"{{{_REL_NS}}}id", ""), ""))
        if target not in names:
            raise ValueError("The active XLSX worksheet is missing.")
        state: dict[str, Any] = {}
        with package.open(target) as stream:
            while True:
                chunk = stream.read(262144)
                if not chunk:
                    break
                if _scan_merge_bytes(chunk, state):
                    break
        captured = state.get("captured")
        merges = _merges_from_xml_bytes(
            bytes(captured), start_row, start_col, row_limit, col_limit
        ) if captured else []
    return {"merges": merges}


def parse_xlsx_preview_window(
    source_path: str | Path, sheet_index: int, r0: int, c0: int, r1: int, c1: int
) -> dict[str, Any]:
    """Read one bounded 40x20 viewport, used until the UNO preview session attaches."""
    first_row, first_col = max(0, int(r0)), max(0, int(c0))
    last_row, last_col = int(r1), int(c1)
    if last_row < first_row or last_col < first_col:
        raise ValueError("XLSX preview window coordinates are invalid.")
    row_count, col_count = last_row - first_row + 1, last_col - first_col + 1
    if row_count > 40 or col_count > 20:
        raise ValueError("XLSX preview windows are limited to 40 rows by 20 columns.")
    return parse_xlsx_preview(
        source_path,
        max_rows=row_count,
        max_cols=col_count,
        sheet_index=sheet_index,
        start_row=first_row,
        start_col=first_col,
    )
