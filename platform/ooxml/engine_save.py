"""Lưu XLSX qua OOXML engine bằng danh sách ô đã đổi (W3, sau cờ ``VNO_OOXML_ENGINE=1``).

Giao diện chỉ gửi các ô khác với lúc mở; engine vá thẳng vào gói XLSX gốc nên mọi phần khác (biểu đồ, pivot,
ảnh, macro, định dạng) giữ nguyên byte. Module này KHÔNG thay tệp đích: nó chỉ dựng tệp tạm đã kiểm lại, việc
thay tệp nguyên tử vẫn do ``main.py`` làm. Bất kỳ điều gì không chắc chắn đều ném ``EngineSaveFallback`` để phía
gọi lưu bằng LibreOffice như cũ.
"""

from __future__ import annotations

import os
import re
import zipfile
from pathlib import Path
from typing import Any
from xml.etree import ElementTree

SAVE_TIMEOUT = 60.0
READ_TIMEOUT = 30.0
MAX_CELLS = 200_000
#: Hai hàng cần đọc cách nhau không quá số này thì gộp chung một cửa sổ đọc.
_WINDOW_GAP = 50
_WINDOW_ROWS = 2000
_REF = re.compile(r"^([A-Z]{1,3})([1-9][0-9]{0,6})$")
_ALWAYS_ALLOWED_PARTS = {
    "[Content_Types].xml", "xl/workbook.xml", "xl/_rels/workbook.xml.rels",
    "xl/sharedStrings.xml", "xl/calcChain.xml",
}


class EngineSaveFallback(Exception):
    """Lần lưu này phải đi đường LibreOffice; ``reason`` chỉ để ghi nhật ký."""

    def __init__(self, reason: str):
        super().__init__(reason)
        self.reason = reason


def engine_save_enabled() -> bool:
    return os.environ.get("VNO_OOXML_ENGINE", "").strip().lower() in {"1", "true", "yes", "on"}


def _column_number(letters: str) -> int:
    value = 0
    for char in letters:
        value = value * 26 + ord(char) - 64
    return value


def _column_letters(number: int) -> str:
    letters = ""
    while number > 0:
        number, remainder = divmod(number - 1, 26)
        letters = chr(65 + remainder) + letters
    return letters


def _windows(rows: list[int]) -> list[tuple[int, int]]:
    result: list[tuple[int, int]] = []
    for row in sorted(set(rows)):
        if result and row - result[-1][1] <= _WINDOW_GAP and row - result[-1][0] < _WINDOW_ROWS:
            result[-1] = (result[-1][0], row)
        else:
            result.append((row, row))
    return result


def _check_delta(delta: Any) -> tuple[list[dict[str, Any]], list[dict[str, Any]], list[dict[str, Any]]]:
    if not isinstance(delta, dict):
        raise EngineSaveFallback("delta_invalid")
    groups = []
    for key in ("cells", "recalculated", "cleared_cells"):
        items = delta.get(key) or []
        if not isinstance(items, list) or not all(isinstance(item, dict) for item in items):
            raise EngineSaveFallback("delta_invalid")
        groups.append(items)
    cells, recalculated, cleared = groups
    if len(cells) + len(recalculated) + len(cleared) > MAX_CELLS:
        raise EngineSaveFallback("too_many_changes")
    for item in cells + recalculated:
        if not isinstance(item.get("sheet"), str) or not _REF.match(str(item.get("ref") or "")):
            raise EngineSaveFallback("delta_invalid")
    return cells, recalculated, cleared


def _with_source_formulas(client: Any, source: str, recalculated: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Ô công thức chỉ đổi KẾT QUẢ: lấy nguyên văn công thức từ tệp gốc, không dùng bản đã qua giao diện."""
    if not recalculated:
        return []
    opened = client.request("open", {"path": source, "lazy": True}, timeout=READ_TIMEOUT)
    if opened.get("ok") is not True:
        raise EngineSaveFallback("source_open_failed")
    handle = opened.get("handle")
    try:
        by_sheet: dict[str, dict[str, dict[str, Any]]] = {}
        for item in recalculated:
            by_sheet.setdefault(item["sheet"], {})[item["ref"]] = item
        result: list[dict[str, Any]] = []
        for sheet, items in by_sheet.items():
            parsed = [_REF.match(ref).groups() for ref in items]
            first = _column_letters(min(_column_number(column) for column, _ in parsed))
            last = _column_letters(max(_column_number(column) for column, _ in parsed))
            formulas: dict[str, str] = {}
            for top, bottom in _windows([int(row) for _, row in parsed]):
                read = client.request("sheet.readRows", {
                    "handle": handle, "sheet": sheet, "range": f"{first}{top}:{last}{bottom}",
                }, timeout=READ_TIMEOUT)
                if read.get("ok") is not True:
                    raise EngineSaveFallback("source_read_failed")
                for cell in read.get("cells") or []:
                    if cell.get("formula"):
                        formulas[cell.get("ref")] = cell["formula"]
            for ref, item in items.items():
                formula = formulas.get(ref)
                if not formula:
                    raise EngineSaveFallback("source_formula_missing")
                result.append({"sheet": sheet, "ref": ref, "formula": formula,
                               "cached": item.get("cached"), "cachedType": item.get("cachedType")})
        return result
    finally:
        try:
            client.request("close", {"handle": handle})
        except Exception:
            pass


def _verify_package(source: str, target: str, changed_parts: list[str]) -> None:
    with zipfile.ZipFile(source) as before, zipfile.ZipFile(target) as after:
        if after.testzip() is not None:
            raise EngineSaveFallback("verify_crc")
        lost = set(before.namelist()) - set(after.namelist()) - {"xl/calcChain.xml"}
        if lost:
            raise EngineSaveFallback("verify_lost_parts")
    for part in changed_parts:
        name = str(part).lstrip("/")
        if name not in _ALWAYS_ALLOWED_PARTS and not name.startswith("xl/worksheets/"):
            raise EngineSaveFallback("verify_unexpected_part")


def _has_group_formula(source: str, changed_parts: list[str]) -> bool:
    with zipfile.ZipFile(source) as package:
        names = set(package.namelist())
        for part in changed_parts:
            name = str(part).lstrip("/")
            if name.startswith("xl/worksheets/") and name in names:
                if re.search(rb"<(?:\w+:)?f\b[^>]*\bt\s*=\s*[\"'](?:array|dataTable)[\"']", package.read(name)):
                    return True
    return False


_WORKBOOK_VIEW = re.compile(rb"<(?:\w+:)?workbookView\b[^>]*>")
_SHEET_VIEW = re.compile(rb"<(?:\w+:)?sheetView\b[^>]*>")
_ACTIVE_TAB = re.compile(rb"\s+activeTab\s*=\s*(?:\"[^\"]*\"|'[^']*')")
_TAB_SELECTED = re.compile(rb"\s+tabSelected\s*=\s*(?:\"[^\"]*\"|'[^']*')")


def _set_attribute(tag: bytes, existing: re.Pattern[bytes], attribute: bytes) -> bytes:
    tag = existing.sub(b"", tag)
    end = -2 if tag.endswith(b"/>") else -1
    return tag[:end].rstrip() + attribute + tag[end:]


def _active_sheet_changes(package: zipfile.ZipFile, active_sheet: str) -> dict[str, bytes]:
    """Các phần phải viết lại để tệp mở ra đúng ``active_sheet``; rỗng khi tệp đã đúng hoặc không chắc chắn."""
    workbook = package.read("xl/workbook.xml")
    sheets = [item for item in ElementTree.fromstring(workbook).iter() if item.tag.rpartition("}")[2] == "sheet"]
    names = [item.get("name") for item in sheets]
    view = _WORKBOOK_VIEW.search(workbook)
    if active_sheet not in names or view is None:
        return {}
    index = names.index(active_sheet)
    current = re.search(rb"\sactiveTab\s*=\s*[\"'](\d+)", view.group(0))
    if (int(current.group(1)) if current else 0) == index or sheets[index].get("state", "visible") != "visible":
        return {}
    changes = {"xl/workbook.xml": workbook[:view.start()]
               + _set_attribute(view.group(0), _ACTIVE_TAB, b' activeTab="%d"' % index) + workbook[view.end():]}
    targets = {rel.get("Id"): str(rel.get("Target") or "")
               for rel in ElementTree.fromstring(package.read("xl/_rels/workbook.xml.rels"))}
    for position, item in enumerate(sheets):
        relation = next((value for key, value in item.attrib.items() if key.endswith("}id")), None)
        target = targets.get(relation, "")
        part = target.lstrip("/") if target.startswith("/") else "xl/" + target
        body = package.read(part)
        # Khung nhìn luôn đứng trước sheetData, nên không phải dò cả trang tính lớn.
        data = re.search(rb"<(?:\w+:)?sheetData\b", body)
        match = _SHEET_VIEW.search(body, 0, data.start() if data else len(body))
        if match is None:
            if position == index:
                return {}  # không có khung nhìn để đánh dấu: giữ nguyên trang đang mở của tệp
            continue
        tag = (_set_attribute(match.group(0), _TAB_SELECTED, b' tabSelected="1"') if position == index
               else _TAB_SELECTED.sub(b"", match.group(0)))
        if tag != match.group(0):
            changes[part] = body[:match.start()] + tag + body[match.end():]
    return changes


def _apply_active_sheet(target: str, active_sheet: Any) -> None:
    """Ghi trang tính đang mở vào tệp tạm. Chỉ là tiện ích: không làm được thì tệp vẫn giữ trang mở cũ."""
    if not isinstance(active_sheet, str) or not active_sheet:
        return
    rewritten = f"{target}.tab"
    try:
        with zipfile.ZipFile(target) as before:
            changes = _active_sheet_changes(before, active_sheet)
            if not changes:
                return
            for body in changes.values():
                ElementTree.fromstring(body)
            with zipfile.ZipFile(rewritten, "w", compression=zipfile.ZIP_DEFLATED) as after:
                for item in before.infolist():
                    info = zipfile.ZipInfo(item.filename, item.date_time)
                    info.compress_type = item.compress_type
                    info.external_attr = item.external_attr
                    after.writestr(info, changes.get(item.filename) or before.read(item))
        os.replace(rewritten, target)
    except Exception:
        try:
            os.remove(rewritten)
        except OSError:
            pass


def save_cells(client: Any, *, source: str, target: str, delta: Any) -> dict[str, Any]:
    """Ghi ``delta`` vào ``target`` (tệp tạm, khác ``source``). Trả ``{"path", "changedParts"}``."""
    cells, recalculated, cleared = _check_delta(delta)
    if not (cells or recalculated or cleared):
        raise EngineSaveFallback("nothing_changed")
    try:
        engine_cells = cells + _with_source_formulas(client, source, recalculated)
        response = client.request("xlsx.save", {
            "source_document_path": source, "target_path": target,
            "delta": {"cells": engine_cells, "cleared_cells": cleared, "structural_ops": []},
        }, timeout=SAVE_TIMEOUT)
    except EngineSaveFallback:
        raise
    except Exception as exc:
        raise EngineSaveFallback(f"engine_error:{type(exc).__name__}") from exc
    if response.get("ok") is not True or not Path(target).is_file():
        raise EngineSaveFallback(f"engine_refused:{response.get('code') or 'unknown'}")
    changed_parts = [str(part) for part in response.get("changedParts") or []]
    _apply_active_sheet(target, delta.get("activeSheet"))
    _verify_package(source, target, changed_parts)
    # Đường DOM bung công thức mảng thành công thức thường khi ghi vào ô đầu mảng: không để điều đó tới tệp của người dùng.
    if response.get("path") != "patch" and _has_group_formula(source, changed_parts):
        raise EngineSaveFallback("array_formula")
    return {"path": response.get("path"), "changedParts": changed_parts}
