"""Mở XLSX qua OOXML engine cho S3 (nạp đầy đủ sau cờ ``VNO_OOXML_ENGINE_OPEN``).

Thực thi §3.2 + cổng tính năng §4 của bản chi tiết S3
(``docs/ooxml/P1-S3-PLAN.md`` / bản chi tiết triển khai 7/12): mở lazy,
lấy styles + layout mọi sheet, kiểm cổng tính năng (gồm quét byte tạm
§4.2), rồi đọc cửa sổ đầu 200 hàng của sheet active. Mọi thất bại trả
``None`` kèm lý do ghi log để phía gọi rơi về đường FODS như cũ — module
này không bao giờ ném lỗi ra ngoài ``open_full_load``.
"""

from __future__ import annotations

import hashlib
import importlib.util
import io
import logging
import re
import secrets
import sys
import zipfile
from pathlib import Path
from typing import Any, Callable
from xml.etree import ElementTree

LOGGER = logging.getLogger("vnoffice.ooxml_engine_open")

FIRST_WINDOW_ROWS = 200
_SHEET_NS = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
_REL_NS = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
_PKG_REL_NS = "http://schemas.openxmlformats.org/package/2006/relationships"

# §4.1: tính năng trong unsupportedViewFeatures chặn mở qua engine ở v1.
# "drawing" cũng chặn ở lát S3-1 (cổng nới ở S3-4 khi đã vẽ được ảnh);
# chuỗi lạ ngoài danh sách đã biết cũng chặn — khác rỗng là rơi về FODS.
_BLOCKING_FEATURES = {
    "conditionalFormatting",
    "dataValidations",
    "legacyDrawing",
    "tableParts",
    "sparklines",
}


_FORMULA_TEXT = re.compile(rb"<f\b[^>]*>([^<]*)</f>")
_FORMULA_WITHOUT_CACHE = re.compile(rb"(?:</f>|<f\b[^>]*/>)\s*</c>")
#: openpyxl ghi `<f>…</f><v/>`; còn `t="str"` với `<v></v>` là kết quả chữ rỗng thật của Excel.
_FORMULA_EMPTY_CACHE = re.compile(
    rb"<c\b(?![^>]*\bt=[\"']str[\"'])[^>]*>\s*<f\b(?:[^>]*/>|[^>]*>[^<]*</f>)\s*(?:<v\s*/>|<v>\s*</v>)")
_VOLATILE = re.compile(rb"\b(?:TODAY|NOW|RAND|RANDBETWEEN|RANDARRAY|OFFSET|INDIRECT|CELL|INFO)\s*\(", re.IGNORECASE)
#: Viền/nền của hàng, cột trống nằm sát vùng dữ liệu vẫn phải hiện; quá xa thì bỏ như đường FODS.
_STYLE_TAIL_ROWS = 2000
_STYLE_TAIL_COLUMNS = 64


#: Lý do chỉ còn hiệu lực khi phía gọi không đọc phần không phải ô (``read_head``).
_HEAD_REASONS = {"print_titles", "page_setup", "header_footer", "page_breaks", "scenarios"}


class _Fallback(Exception):
    """Lý do nội bộ để rơi về FODS; không thoát khỏi module này."""

    def __init__(self, reason: str):
        super().__init__(reason)
        self.reason = reason


def _load_client_module():
    name = "vno_ooxml_engine_client"
    module = sys.modules.get(name)
    if module is not None:
        return module
    path = Path(__file__).resolve().with_name("engine_client.py")
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise ImportError(f"Cannot load engine client: {path}")
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    try:
        spec.loader.exec_module(module)
    except Exception:
        sys.modules.pop(name, None)
        raise
    return module


def _column_letter(column: int) -> str:
    letters = ""
    value = max(1, int(column))
    while value > 0:
        value, remainder = divmod(value - 1, 26)
        letters = chr(ord("A") + remainder) + letters
    return letters


def _is_visible(sheet: dict[str, Any]) -> bool:
    return str(sheet.get("state") or "visible") == "visible"


def _rich_text_blocked(data: bytes, tag: bytes) -> bool:
    """True khi một <si>/<is> có >1 run và ít nhất một run có <rPr> (§4.2)."""
    pattern = re.compile(rb"<%s\b[^>]*>(.*?)</%s>" % (tag, tag), re.DOTALL)
    for match in pattern.finditer(data):
        segment = match.group(1)
        runs = segment.count(b"<r>") + segment.count(b"<r ")
        if runs > 1 and b"<rPr" in segment:
            return True
    return False


def _tab_color(sheet_xml_head: bytes) -> dict[str, Any] | None:
    """Đọc tabColor ở đầu sheet XML (§4.2: đọc đầu tệp thay vì chặn)."""
    match = re.search(rb"<tabColor\b([^>]*)>", sheet_xml_head)
    if not match:
        return None
    attrs = match.group(1).decode("utf-8", errors="replace")
    color: dict[str, Any] = {}
    for key in ("rgb", "theme", "tint", "indexed", "auto"):
        attr = re.search(rf'\b{key}="([^"]*)"', attrs)
        if attr:
            color[key] = attr.group(1)
    return color or None


def _scan_package_gate(
    package: zipfile.ZipFile, sheet_parts: dict[str, str]
) -> tuple[list[str], dict[str, dict[str, Any]]]:
    """Cổng §4.2: quét tên mục ZIP + byte đầu tệp. Trả (lý do chặn, tabColor theo sheet)."""
    reasons: list[str] = []
    tab_colors: dict[str, dict[str, Any]] = {}
    names = package.namelist()
    lowered = [name.replace("\\", "/").lower() for name in names]

    def has_entry(*needles: str) -> bool:
        return any(any(needle in name for needle in needles) for name in lowered)

    if has_entry("xl/comments", "xl/threadedcomments"):
        reasons.append("zip:comments")
    if has_entry("/pivottables/", "/pivotcache"):
        reasons.append("zip:pivot")
    if has_entry("/slicers/", "/timelines/"):
        reasons.append("zip:slicer")
    if has_entry("/externallinks/"):
        reasons.append("zip:external_links")

    workbook_bytes = b""
    if "xl/workbook.xml" in names:
        workbook_bytes = package.read("xl/workbook.xml")
    # Thẻ rỗng `<workbookProtection/>` (openpyxl, LibreOffice hay ghi) không khóa gì cả.
    protection = re.search(rb"<(?:\w+:)?workbookProtection\b([^>]*)", workbook_bytes)
    if protection and re.search(rb"password|hashValue|lock\w*\s*=\s*[\"'](?:1|true)[\"']", protection.group(1), re.IGNORECASE):
        reasons.append("workbook_protection")
    if b"Print_Titles" in workbook_bytes:
        reasons.append("print_titles")

    if "xl/sharedstrings.xml" in lowered:
        shared = package.read(names[lowered.index("xl/sharedstrings.xml")])
        if _rich_text_blocked(shared, b"si"):
            reasons.append("rich_text")

    for sheet_name, part in sheet_parts.items():
        try:
            data = package.read(part)
        except KeyError:
            continue
        if b't="array"' in data or b"t='array'" in data or b't="dataTable"' in data or b"t='dataTable'" in data:
            reasons.append(f"array_formula:{sheet_name}")
        if _rich_text_blocked(data, b"is"):
            reasons.append(f"rich_text:{sheet_name}")
        if b"<sheetProtection" in data:
            reasons.append(f"sheet_protection:{sheet_name}")
        if b"<pageSetup" in data:
            reasons.append(f"page_setup:{sheet_name}")
        if b"<headerFooter" in data:
            reasons.append(f"header_footer:{sheet_name}")
        if b"<rowBreaks" in data or b"<colBreaks" in data:
            reasons.append(f"page_breaks:{sheet_name}")
        if b"<scenarios" in data:
            reasons.append(f"scenarios:{sheet_name}")
        if re.search(rb"<\w+:sheetData\b", data):  # các phép dò byte dưới đây chỉ biết thẻ không tiền tố
            reasons.append(f"prefixed_markup:{sheet_name}")
        # Excel tính lại lúc mở; giao diện chỉ hiện giá trị đệm nên phải để LibreOffice tính.
        if _FORMULA_WITHOUT_CACHE.search(data) or _FORMULA_EMPTY_CACHE.search(data):
            reasons.append(f"formula_no_cache:{sheet_name}")
        if any(_VOLATILE.search(match) for match in _FORMULA_TEXT.findall(data)):
            reasons.append(f"volatile_formula:{sheet_name}")
        if re.search(rb"<col[^>]*\boutlineLevel\s*=\s*[\"'][1-9]", data):
            reasons.append(f"column_outline:{sheet_name}")
        color = _tab_color(data[:16384])
        if color is not None:
            tab_colors[sheet_name] = color
    return reasons, tab_colors


def _parse_workbook_meta(workbook_xml: str) -> dict[str, Any]:
    """definedNames + calcPr + trạng thái sheet + activeTab từ workbook.xml (§3.2 bước 7)."""
    meta: dict[str, Any] = {"definedNames": [], "calcPr": {}, "sheets": [], "activeTab": 0}
    if not workbook_xml:
        return meta
    try:
        root = ElementTree.fromstring(workbook_xml)
    except ElementTree.ParseError:
        return meta
    ns = {"m": _SHEET_NS, "r": _REL_NS}
    view = root.find("m:bookViews/m:workbookView", ns)
    if view is not None:
        try:
            meta["activeTab"] = int(view.get("activeTab") or 0)
        except ValueError:
            meta["activeTab"] = 0
    for sheet in root.findall("m:sheets/m:sheet", ns):
        meta["sheets"].append({
            "name": sheet.get("name") or "",
            "state": sheet.get("state") or "visible",
            "sheetId": sheet.get("sheetId"),
            "relId": sheet.get(f"{{{_REL_NS}}}id"),
        })
    for defined in root.findall("m:definedNames/m:definedName", ns):
        local_sheet_id = defined.get("localSheetId")
        meta["definedNames"].append({
            "name": defined.get("name") or "",
            "localSheetId": int(local_sheet_id) if local_sheet_id not in (None, "") else None,
            "hidden": (defined.get("hidden") or "").lower() in {"1", "true"},
            "text": defined.text or "",
        })
    calc_pr = root.find("m:calcPr", ns)
    if calc_pr is not None:
        meta["calcPr"] = dict(calc_pr.attrib)
    return meta


def _sheet_parts(package: zipfile.ZipFile, meta: dict[str, Any]) -> dict[str, str]:
    """Ánh xạ tên sheet → mục xl/worksheets/*.xml qua workbook.xml.rels."""
    names = set(package.namelist())
    rel_targets: dict[str, str] = {}
    if "xl/_rels/workbook.xml.rels" in names:
        try:
            rels_root = ElementTree.fromstring(package.read("xl/_rels/workbook.xml.rels"))
            for rel in rels_root.findall(f"{{{_PKG_REL_NS}}}Relationship"):
                target = (rel.get("Target") or "").lstrip("/")
                if target and not target.startswith("xl/"):
                    target = "xl/" + target
                rel_targets[rel.get("Id") or ""] = target
        except ElementTree.ParseError:
            rel_targets = {}
    parts: dict[str, str] = {}
    fallback_index = 0
    for sheet in meta.get("sheets", []):
        fallback_index += 1
        target = rel_targets.get(sheet.get("relId") or "")
        if target and target in names:
            parts[sheet["name"]] = target
        else:
            candidate = f"xl/worksheets/sheet{fallback_index}.xml"
            if candidate in names:
                parts[sheet["name"]] = candidate
    return parts


class EngineSession:
    """Một phiên engine chỉ-đọc cho một tài liệu đang mở (§3.2)."""

    def __init__(self, *, client: Any, handle: str, path: Path, fingerprint: dict[str, Any],
                 sheets: list[dict[str, Any]], styles: dict[str, Any],
                 layouts: dict[str, dict[str, Any]], active_sheet: str,
                 workbook_meta: dict[str, Any], ooxml_workbook_xml: str,
                 doc_props: dict[str, str | None], first_window: dict[str, Any],
                 head: dict[str, Any] | None = None):
        self.open_id = secrets.token_urlsafe(32)
        self.client = client
        self.handle = handle
        self.path = path
        self.fingerprint = fingerprint
        self.sheets = sheets
        self.styles = styles
        self.layouts = layouts
        self.active_sheet = active_sheet
        self.workbook_meta = workbook_meta
        self.ooxml_workbook_xml = ooxml_workbook_xml
        self.doc_props = doc_props
        self.first_window = first_window
        self.head = head
        self._closed = False

    @property
    def content_bounds_by_sheet(self) -> dict[str, Any]:
        return {
            name: layout.get("contentBounds") or {"lastRow": 0, "lastColumn": 0}
            for name, layout in self.layouts.items()
        }

    def _load_bounds(self, sheet: str) -> dict[str, int]:
        """Vùng phải nạp: phần có nội dung cộng phần chỉ có định dạng nằm sát nó."""
        layout = self.layouts[sheet]
        bounds = layout.get("contentBounds") or {}
        last_row, last_column = int(bounds.get("lastRow") or 0), int(bounds.get("lastColumn") or 0)
        corner = re.match(r"^(?:[A-Z]{1,3}\d+:)?([A-Z]{1,3})(\d+)$", str(layout.get("dimension") or ""))
        used_column = 0
        for letter in corner.group(1) if corner else "":
            used_column = used_column * 26 + ord(letter) - 64
        used_row = max(int(corner.group(2)) if corner else 0, int(layout.get("lastRow") or 0))
        return {
            "lastRow": max(last_row, min(used_row, last_row + _STYLE_TAIL_ROWS)),
            "lastColumn": max(last_column, min(used_column, last_column + _STYLE_TAIL_COLUMNS)),
        }

    def payload(self) -> dict[str, Any]:
        """enginePayload theo §3.2 bước 7 (map sang model UI làm ở JS, lát S3-2)."""
        return {
            "openId": self.open_id,
            "styles": self.styles,
            "layouts": self.layouts,
            "firstWindow": self.first_window,
            "activeSheet": self.active_sheet,
            "contentBoundsBySheet": self.content_bounds_by_sheet,
            "loadBoundsBySheet": {name: self._load_bounds(name) for name in self.layouts},
            "head": self.head,
            "workbookMeta": self.workbook_meta,
            "sheets": self.sheets,
        }

    def window(self, sheet: str, r0: int, r1: int) -> dict[str, Any]:
        """Đọc một cửa sổ hàng qua engine; lỗi trả {"ok": False, "error": ...}."""
        if self._closed:
            return {"ok": False, "error": "phiên engine đã đóng"}
        if sheet not in self.layouts:
            return {"ok": False, "error": f"sheet không có trong phiên: {sheet}"}
        r0 = max(1, int(r0))
        r1 = max(r0, int(r1))
        bounds = self.layouts[sheet].get("contentBounds") or {}
        last_column = max(int(bounds.get("lastColumn") or 0), self._load_bounds(sheet)["lastColumn"])
        if last_column <= 0:
            return {"ok": True, "sheet": sheet, "r0": r0, "r1": r1,
                    "cells": [], "styleRuns": [], "rows": [],
                    "clippedAtColumn": 0, "styleRunsThroughColumn": 0}
        try:
            rows_result = self.client.read_rows(
                self.handle, sheet=sheet,
                range=f"A{r0}:{_column_letter(last_column)}{r1}",
            )
            if rows_result.get("ok") is not True:
                return {"ok": False, "error": str(rows_result.get("error") or "readRows thất bại")}
            layout_result = self.client.sheet_layout(
                self.handle, sheet, from_row=r0, count=r1 - r0 + 1,
            )
        except Exception as exc:
            return {"ok": False, "error": f"{type(exc).__name__}: {exc}"[:300]}
        if layout_result.get("ok") is not True:
            return {"ok": False, "error": str(layout_result.get("error") or "layout thất bại")}
        return {
            "ok": True,
            "sheet": sheet,
            "r0": r0,
            "r1": r1,
            "cells": rows_result.get("cells") or [],
            "styleRuns": rows_result.get("styleRuns") or [],
            "rows": layout_result.get("rows") or [],
            "clippedAtColumn": rows_result.get("clippedAtColumn"),
            "styleRunsThroughColumn": rows_result.get("styleRunsThroughColumn"),
        }

    def close(self) -> None:
        if self._closed:
            return
        self._closed = True
        try:
            self.client.request("close", {"handle": self.handle})
        except Exception:
            pass
        try:
            self.client.close()
        except Exception:
            pass


def _require_ok(result: Any, reason: str) -> dict[str, Any]:
    if not isinstance(result, dict) or result.get("ok") is not True:
        raise _Fallback(reason)
    return result


def open_full_load_detailed(
    path: str | Path, *, client: Any | None = None, read_head: Callable[[bytes], dict[str, Any]] | None = None
) -> tuple[EngineSession | None, str | None]:
    """Như open_full_load nhưng trả thêm lý do fallback (None khi mở đạt).

    ``read_head`` đọc phần không phải ô (trang in, định dạng có điều kiện…) và cho biết tính năng nào của từng sheet
    đã đọc trọn; không có nó thì các tính năng đó rơi về LibreOffice.
    """
    target = Path(path)
    handle = ""
    try:
        client_module = _load_client_module()
        if client is None:
            client = client_module.EngineClient()
        if not client.available:
            raise _Fallback("engine_unavailable")

        try:
            raw = target.read_bytes()
        except OSError as exc:
            raise _Fallback(f"read_failed:{type(exc).__name__}") from exc
        fingerprint = {
            "size": len(raw),
            "sha256": hashlib.sha256(raw).hexdigest(),
        }
        try:
            package = zipfile.ZipFile(io.BytesIO(raw))
            names = package.namelist()
        except zipfile.BadZipFile as exc:
            raise _Fallback("bad_package") from exc

        workbook_xml = ""
        if "xl/workbook.xml" in names:
            workbook_xml = package.read("xl/workbook.xml").decode("utf-8", errors="replace")
        workbook_meta = _parse_workbook_meta(workbook_xml)
        doc_props = {
            key: (package.read(entry).decode("utf-8", errors="replace") if entry in names else None)
            for key, entry in (
                ("core", "docProps/core.xml"),
                ("app", "docProps/app.xml"),
                ("custom", "docProps/custom.xml"),
            )
        }
        sheet_parts = _sheet_parts(package, workbook_meta)
        gate_reasons, tab_colors = _scan_package_gate(package, sheet_parts)
        package.close()
        if read_head is not None:
            gate_reasons = [reason for reason in gate_reasons if reason.split(":")[0] not in _HEAD_REASONS]
        if gate_reasons:
            raise _Fallback(gate_reasons[0])
        head = read_head(raw) if read_head is not None else None

        opened = _require_ok(client.open(target, lazy=True), "open_failed")
        handle = str(opened.get("handle") or "")
        if not handle:
            raise _Fallback("empty_result")
        sheets = [s for s in (opened.get("sheets") or []) if isinstance(s, dict) and s.get("name")]
        if not sheets:
            raise _Fallback("empty_result")
        for sheet in sheets:
            # Engine thật trả kind theo enum Swift ("worksheet"/"chartsheet"/
            # "other"); "sheet" giữ cho fake test cũ. Chỉ worksheet mới mở
            # qua engine — chartsheet/other rơi về FODS như trước.
            kind = str(sheet.get("kind") or "worksheet")
            if kind not in ("worksheet", "sheet"):
                raise _Fallback(f"unsupported_sheet_kind:{kind}")
        visible = [s for s in sheets if _is_visible(s)]
        if not visible:
            raise _Fallback("no_visible_sheet")

        styles = _require_ok(client.workbook_styles(handle), "styles_failed")
        if not isinstance(styles.get("formats"), list):
            raise _Fallback("styles_failed")

        layouts: dict[str, dict[str, Any]] = {}
        for sheet in sheets:
            name = str(sheet["name"])
            layout = _require_ok(
                client.sheet_layout(handle, name, content_bounds=True),
                f"layout_failed:{name}",
            )
            if not isinstance(layout.get("contentBounds"), dict):
                raise _Fallback(f"layout_failed:{name}")
            features = layout.get("unsupportedViewFeatures") or []
            for feature in features:
                feature = str(feature)
                if head and feature in head["handled"].get(name, ()):
                    continue
                if feature == "drawing":
                    raise _Fallback(f"drawing:{name}")
                if feature in _BLOCKING_FEATURES:
                    raise _Fallback(f"feature:{feature}:{name}")
                raise _Fallback(f"feature:unknown:{feature}:{name}")
            layout = dict(layout)
            if name in tab_colors:
                layout["tabColor"] = tab_colors[name]
            layouts[name] = layout

        active_tab = int(workbook_meta.get("activeTab") or 0)
        active_sheet = ""
        if 0 <= active_tab < len(sheets) and _is_visible(sheets[active_tab]):
            active_sheet = str(sheets[active_tab]["name"])
        if not active_sheet:
            active_sheet = str(visible[0]["name"])

        bounds = layouts[active_sheet].get("contentBounds") or {}
        last_column = int(bounds.get("lastColumn") or 0)
        if last_column <= 0:
            window_layout = _require_ok(
                client.sheet_layout(handle, active_sheet, from_row=1, count=FIRST_WINDOW_ROWS),
                "first_window_failed",
            )
            first_window = {
                "sheet": active_sheet, "r0": 1, "r1": FIRST_WINDOW_ROWS,
                "cells": [], "styleRuns": [],
                "rows": window_layout.get("rows") or [],
                "clippedAtColumn": 0, "styleRunsThroughColumn": 0,
            }
        else:
            rows_result = _require_ok(
                client.read_rows(
                    handle, sheet=active_sheet,
                    range=f"A1:{_column_letter(last_column)}{FIRST_WINDOW_ROWS}",
                ),
                "first_window_failed",
            )
            window_layout = _require_ok(
                client.sheet_layout(handle, active_sheet, from_row=1, count=FIRST_WINDOW_ROWS),
                "first_window_failed",
            )
            first_window = {
                "sheet": active_sheet, "r0": 1, "r1": FIRST_WINDOW_ROWS,
                "cells": rows_result.get("cells") or [],
                "styleRuns": rows_result.get("styleRuns") or [],
                "rows": window_layout.get("rows") or [],
                "clippedAtColumn": rows_result.get("clippedAtColumn"),
                "styleRunsThroughColumn": rows_result.get("styleRunsThroughColumn"),
            }

        session = EngineSession(
            client=client, handle=handle, path=target, fingerprint=fingerprint,
            sheets=sheets, styles=styles, layouts=layouts,
            active_sheet=active_sheet, workbook_meta=workbook_meta,
            ooxml_workbook_xml=workbook_xml, doc_props=doc_props,
            first_window=first_window, head=head,
        )
        return session, None
    except _Fallback as fallback:
        LOGGER.warning(
            "event=engine_open_fallback reason=%s file=%s",
            fallback.reason, target.name,
        )
        _cleanup(client, handle)
        return None, fallback.reason
    except Exception as exc:  # mọi lỗi engine/giao thức → FODS (§3.1)
        reason = f"engine_error:{type(exc).__name__}"
        LOGGER.warning(
            "event=engine_open_fallback reason=%s file=%s detail=%s",
            reason, target.name, str(exc)[:200],
        )
        _cleanup(client, handle)
        return None, reason


def _cleanup(client: Any | None, handle: str) -> None:
    if client is None:
        return
    if handle:
        try:
            client.request("close", {"handle": handle})
        except Exception:
            pass
    try:
        client.close()
    except Exception:
        pass


def open_full_load(path: str | Path, *, client: Any | None = None) -> EngineSession | None:
    """Mở trọn gói qua engine (§3.2). None = fallback FODS, lý do đã ghi log."""
    session, _reason = open_full_load_detailed(path, client=client)
    return session
