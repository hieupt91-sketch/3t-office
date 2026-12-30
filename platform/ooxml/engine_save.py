"""Lưu XLSX qua OOXML engine bằng danh sách ô đã đổi (W3, sau cờ ``VNO_OOXML_ENGINE=1``).

Giao diện chỉ gửi các ô khác với lúc mở; engine vá thẳng vào gói XLSX gốc nên mọi phần khác (biểu đồ, pivot,
ảnh, macro, định dạng) giữ nguyên byte. Module này KHÔNG thay tệp đích: nó chỉ dựng tệp tạm đã kiểm lại, việc
thay tệp nguyên tử vẫn do ``main.py`` làm. Bất kỳ điều gì không chắc chắn đều ném ``EngineSaveFallback`` để phía
gọi lưu bằng LibreOffice như cũ.
"""

from __future__ import annotations

import copy
import importlib.util
import os
import re
import shutil
import struct
import tempfile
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
_STYLES_PART = "xl/styles.xml"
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
                               "cached": item.get("cached"), "cachedType": item.get("cachedType"),
                               **({"styleIndex": item["styleIndex"]} if "styleIndex" in item else {})})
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


def _sheet_parts(package: zipfile.ZipFile) -> list[tuple[str, str, str]]:
    """(tên, trạng thái, phần) của mọi trang tính theo thứ tự trong sổ."""
    targets = {rel.get("Id"): str(rel.get("Target") or "")
               for rel in ElementTree.fromstring(package.read("xl/_rels/workbook.xml.rels"))}
    result = []
    for item in ElementTree.fromstring(package.read("xl/workbook.xml")).iter():
        if item.tag.rpartition("}")[2] == "sheet":
            target = targets.get(next((value for key, value in item.attrib.items() if key.endswith("}id")), None), "")
            result.append((item.get("name"), item.get("state", "visible"),
                           target.lstrip("/") if target.startswith("/") else "xl/" + target))
    return result


def _before_sheet_data(body: bytes) -> int:
    """Khung nhìn và độ rộng cột luôn đứng trước sheetData, nên không phải dò cả trang tính lớn."""
    data = re.search(rb"<(?:\w+:)?sheetData\b", body)
    return data.start() if data else len(body)


def _active_sheet_changes(package: zipfile.ZipFile, active_sheet: str, changes: dict[str, bytes]) -> dict[str, bytes]:
    """Các phần phải viết lại để tệp mở ra đúng ``active_sheet``; rỗng khi tệp đã đúng hoặc không chắc chắn."""
    workbook = package.read("xl/workbook.xml")
    sheets = _sheet_parts(package)
    names = [name for name, _state, _part in sheets]
    view = _WORKBOOK_VIEW.search(workbook)
    if active_sheet not in names or view is None:
        return {}
    index = names.index(active_sheet)
    current = re.search(rb"\sactiveTab\s*=\s*[\"'](\d+)", view.group(0))
    if (int(current.group(1)) if current else 0) == index or sheets[index][1] != "visible":
        return {}
    result = {"xl/workbook.xml": workbook[:view.start()]
              + _set_attribute(view.group(0), _ACTIVE_TAB, b' activeTab="%d"' % index) + workbook[view.end():]}
    for position, (_name, _state, part) in enumerate(sheets):
        body = changes.get(part) or package.read(part)
        match = _SHEET_VIEW.search(body, 0, _before_sheet_data(body))
        if match is None:
            if position == index:
                return {}  # không có khung nhìn để đánh dấu: giữ nguyên trang đang mở của tệp
            continue
        tag = (_set_attribute(match.group(0), _TAB_SELECTED, b' tabSelected="1"') if position == index
               else _TAB_SELECTED.sub(b"", match.group(0)))
        if tag != match.group(0):
            result[part] = body[:match.start()] + tag + body[match.end():]
    return result


def _with_column_widths(body: bytes, widths: dict[int, float]) -> bytes:
    """Đặt độ rộng (đơn vị ký tự của Excel) cho vài cột; kiểu, ẩn, nhóm và các cột khác giữ nguyên."""
    end = _before_sheet_data(body)
    head = body[:end]
    if re.search(rb"<\w+:worksheet\b", head) or b"<!--" in head:
        raise EngineSaveFallback("columns_prefix")
    block = re.search(rb"<cols\s*>(.*?)</cols\s*>", head, re.S)
    if block is None and re.search(rb"<cols\b", head):
        raise EngineSaveFallback("columns_shape")
    columns: list[tuple[int, int, dict[str, str]]] = []
    if block:
        for item in ElementTree.fromstring(b"<cols>" + block.group(1) + b"</cols>"):
            if any("}" in key for key in item.attrib) or len(item):
                raise EngineSaveFallback("columns_shape")
            columns.append((int(item.get("min")), int(item.get("max")), dict(item.attrib)))
    for column, width in widths.items():
        rest: list[tuple[int, int, dict[str, str]]] = []
        attributes: dict[str, str] = {}
        for first, last, item in columns:
            if not first <= column <= last:
                rest.append((first, last, item))
                continue
            attributes = dict(item)
            if first < column:
                rest.append((first, column - 1, item))
            if column < last:
                rest.append((column + 1, last, item))
        attributes.pop("bestFit", None)
        attributes.update(width=f"{width:.8g}", customWidth="1")
        columns = sorted(rest + [(column, column, attributes)], key=lambda item: item[0])
    markup = "<cols>" + "".join(
        "<col " + " ".join(f'{key}="{value}"' for key, value in {**item, "min": first, "max": last}.items()) + "/>"
        for first, last, item in columns) + "</cols>"
    start, stop = block.span() if block else (end, end)
    return body[:start] + markup.encode("ascii") + body[stop:]


#: Các phần tử đứng sau mergeCells trong trang tính (thứ tự của CT_Worksheet).
_AFTER_MERGES = re.compile(
    rb"<(?:phoneticPr|conditionalFormatting|dataValidations|hyperlinks|printOptions|pageMargins|pageSetup|headerFooter"
    rb"|rowBreaks|colBreaks|customProperties|cellWatches|ignoredErrors|smartTags|drawing|legacyDrawing|legacyDrawingHF"
    rb"|drawingHF|picture|oleObjects|controls|webPublishItems|tableParts|extLst)\b|</worksheet\s*>")
_ROW = re.compile(rb"<row\b[^>]*>")


def _plain_sheet(body: bytes) -> None:
    """Chỉ sửa bằng chuỗi trên trang tính không tiền tố, không chú thích, không CDATA."""
    if re.search(rb"<\w+:worksheet\b", body[:4096]) or b"<!--" in body or b"<![CDATA[" in body:
        raise EngineSaveFallback("layout_shape")


def _with_row_heights(body: bytes, heights: dict[int, float]) -> bytes:
    """Đặt chiều cao cố định (điểm) cho vài hàng; hàng chưa có trong tệp được thêm đúng thứ tự."""
    _plain_sheet(body)
    body = re.sub(rb"<sheetData\s*/>", b"<sheetData></sheetData>", body, count=1)
    start, stop = re.search(rb"<sheetData\b[^>]*>", body), body.rfind(b"</sheetData>")
    if not start or stop < start.end():
        raise EngineSaveFallback("layout_shape")
    waiting, pieces, done = sorted(heights), [], 0
    new_row = lambda number: b'<row r="%d" ht="%s" customHeight="1"/>' % (number, f"{heights[number]:g}".encode())
    for match in _ROW.finditer(body, start.end(), stop):
        if not waiting:
            break
        number = re.search(rb"\sr\s*=\s*[\"'](\d+)", match.group(0))
        if number is None:
            raise EngineSaveFallback("layout_shape")
        while waiting and waiting[0] < int(number.group(1)):
            pieces += [body[done:match.start()], new_row(waiting.pop(0))]
            done = match.start()
        if waiting and waiting[0] == int(number.group(1)):
            tag = re.sub(rb"\s(?:ht|customHeight)\s*=\s*(?:\"[^\"]*\"|'[^']*')", b"", match.group(0))
            end = len(tag) - (2 if tag.endswith(b"/>") else 1)
            pieces += [body[done:match.start()],
                       tag[:end].rstrip() + b' ht="%s" customHeight="1"' % f"{heights[waiting.pop(0)]:g}".encode() + tag[end:]]
            done = match.end()
    if waiting:
        pieces += [body[done:stop], *map(new_row, waiting)]
        done = stop
    return b"".join([*pieces, body[done:]])


def _with_merges(body: bytes, added: set[str], removed: set[str]) -> bytes:
    """Thêm, bớt vùng gộp ô. Vùng cần bớt phải có trong tệp, nếu không thì tệp khác điều giao diện đang biết."""
    _plain_sheet(body)
    tail = max(body.rfind(b"</sheetData>"), 0)
    block = re.compile(rb"<mergeCells\b[^>]*>(.*?)</mergeCells\s*>", re.S).search(body, tail)
    current = re.findall(rb"<mergeCell\b[^>]*?\sref\s*=\s*[\"']([^\"']+)", block.group(1)) if block else []
    ranges = [item.decode("ascii") for item in current]
    if not removed <= set(ranges) or added & set(ranges):
        raise EngineSaveFallback("merges_differ")
    ranges = [item for item in ranges if item not in removed] + sorted(added)
    markup = b"" if not ranges else (f'<mergeCells count="{len(ranges)}">' + "".join(
        f'<mergeCell ref="{item}"/>' for item in ranges) + "</mergeCells>").encode("ascii")
    if block:
        return body[:block.start()] + markup + body[block.end():]
    place = _AFTER_MERGES.search(body, tail)
    if place is None:
        raise EngineSaveFallback("layout_shape")
    return body[:place.start()] + markup + body[place.start():]


def _layout_changes(package: zipfile.ZipFile, layout: Any) -> dict[str, bytes]:
    """Các trang tính viết lại theo ``layout``: độ rộng cột, chiều cao hàng (điểm ảnh) và vùng gộp ô đã đổi."""
    if not layout:
        return {}
    items = {name: layout.get(name) or [] for name in ("columns", "rows", "merges")} if isinstance(layout, dict) else {}
    if not items or any(not isinstance(value, list) or len(value) > MAX_CELLS for value in items.values()):
        raise EngineSaveFallback("delta_invalid")
    sized = lambda pixels: isinstance(pixels, (int, float)) and not isinstance(pixels, bool) and 0 < pixels <= 2000
    columns: dict[str, dict[int, float]] = {}
    rows: dict[str, dict[int, float]] = {}
    merges: dict[str, tuple[set[str], set[str]]] = {}
    digit = _load_styles_module().default_digit_width(package.read(_STYLES_PART)) if items["columns"] else 7
    for item in items["columns"]:
        name, pixels = str(item.get("col") or ""), item.get("px")
        if not re.fullmatch(r"[A-Z]{1,3}", name) or not sized(pixels):
            raise EngineSaveFallback("delta_invalid")
        columns.setdefault(str(item.get("sheet")), {})[_column_number(name)] = round(pixels / digit * 256) / 256
    for item in items["rows"]:
        number, pixels = item.get("row"), item.get("px")
        if not isinstance(number, int) or not 1 <= number <= 1_048_576 or not sized(pixels) or pixels > 546:
            raise EngineSaveFallback("delta_invalid")
        rows.setdefault(str(item.get("sheet")), {})[number] = pixels * 0.75
    for item in items["merges"]:
        area = str(item.get("range") or "")
        if not re.fullmatch(r"[A-Z]{1,3}[1-9]\d*:[A-Z]{1,3}[1-9]\d*", area):
            raise EngineSaveFallback("delta_invalid")
        merges.setdefault(str(item.get("sheet")), (set(), set()))[1 if item.get("removed") else 0].add(area)
    parts = {name: part for name, _state, part in _sheet_parts(package)}
    result = {}
    for sheet in columns.keys() | rows.keys() | merges.keys():
        if sheet not in parts:
            raise EngineSaveFallback("layout_sheet")
        body = package.read(parts[sheet])
        if sheet in columns:
            body = _with_column_widths(body, columns[sheet])
        if sheet in rows:
            body = _with_row_heights(body, rows[sheet])
        if sheet in merges:
            body = _with_merges(body, *merges[sheet])
        result[parts[sheet]] = body
    return result


def _finish_package(target: str, active_sheet: Any, layout: Any) -> None:
    """Ghi bố cục (rộng cột, cao hàng, gộp ô) và trang tính đang mở vào tệp tạm. Trang đang mở chỉ là tiện ích: không làm được thì tệp vẫn
    giữ trang mở cũ; bố cục thì bắt buộc, không ghi được phải lưu bằng LibreOffice."""
    rewritten = f"{target}.tab"
    try:
        with zipfile.ZipFile(target) as before:
            changes = _layout_changes(before, layout)
            if isinstance(active_sheet, str) and active_sheet:
                try:
                    changes |= _active_sheet_changes(before, active_sheet, changes)
                except Exception:
                    pass
        if not changes:
            return
        for body in changes.values():
            ElementTree.fromstring(body)
        _replace_parts(target, rewritten, changes)
        os.replace(rewritten, target)
    except Exception as exc:
        try:
            os.remove(rewritten)
        except OSError:
            pass
        if layout:
            raise exc if isinstance(exc, EngineSaveFallback) else EngineSaveFallback(f"layout:{type(exc).__name__}") from exc


def _replace_parts(source: str, target: str, changes: dict[str, bytes]) -> None:
    """Chép gói ZIP, thay vài phần. Phần không đổi được chép nguyên dữ liệu đã nén nên tệp lớn không phải nén lại."""
    with open(source, "rb") as raw, zipfile.ZipFile(source) as before, \
            zipfile.ZipFile(target, "w", compression=zipfile.ZIP_DEFLATED) as after:
        for item in before.infolist():
            if item.filename in changes:
                info = zipfile.ZipInfo(item.filename, item.date_time)
                info.compress_type, info.external_attr = zipfile.ZIP_DEFLATED, item.external_attr
                after.writestr(info, changes[item.filename])
                continue
            raw.seek(item.header_offset)
            header = raw.read(30)
            if header[:4] != b"PK\x03\x04" or item.flag_bits & 1:
                raise ValueError("mục ZIP lạ")
            raw.seek(item.header_offset + 30 + sum(struct.unpack("<HH", header[26:30])))
            info = copy.copy(item)
            info.flag_bits &= ~8  # kích thước đã biết, ghi thẳng vào đầu mục
            info.extra = b""
            info.header_offset = after.fp.tell()
            after.fp.write(info.FileHeader(False))
            remaining = item.compress_size
            while remaining:
                block = raw.read(min(remaining, 1 << 20))
                if not block:
                    raise ValueError("mục ZIP bị cụt")
                after.fp.write(block)
                remaining -= len(block)
            after.filelist.append(info)
            after.NameToInfo[info.filename] = info
            after.start_dir = after.fp.tell()
            after._didModify = True


def _load_styles_module() -> Any:
    spec = importlib.util.spec_from_file_location("vno_ooxml_engine_styles", Path(__file__).with_name("engine_styles.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def _source_with_formats(source: str, directory: str, formats: Any) -> tuple[str, bytes | None, list[int]]:
    """Tệp gốc đã thêm các định dạng mới vào cuối ``styles.xml``; trả thêm chỉ số của từng định dạng."""
    if not formats:
        return source, None, []
    if not isinstance(formats, list) or not all(isinstance(item, dict) for item in formats):
        raise EngineSaveFallback("delta_invalid")
    module = _load_styles_module()
    try:
        with zipfile.ZipFile(source) as package:
            styles, indexes = module.add_cell_formats(package.read(_STYLES_PART), formats)
        prepared = os.path.join(directory, "source.xlsx")
        _replace_parts(source, prepared, {_STYLES_PART: styles})
    except Exception as exc:
        raise EngineSaveFallback(f"styles:{exc}" if isinstance(exc, module.StyleError) else f"styles:{type(exc).__name__}") from exc
    return prepared, styles, indexes


def _with_style_indexes(items: list[dict[str, Any]], indexes: list[int]) -> list[dict[str, Any]]:
    result = []
    for item in items:
        if "format" in item:
            position = item["format"]
            if not isinstance(position, int) or not 0 <= position < len(indexes):
                raise EngineSaveFallback("delta_invalid")
            item = {**{key: value for key, value in item.items() if key != "format"}, "styleIndex": indexes[position]}
        result.append(item)
    return result


def save_cells(client: Any, *, source: str, target: str, delta: Any) -> dict[str, Any]:
    """Ghi ``delta`` vào ``target`` (tệp tạm, khác ``source``). Trả ``{"path", "changedParts"}``, thêm ``"styles"``
    (chỉ số định dạng trong tệp của từng mục ``delta["formats"]``) khi có định dạng mới."""
    cells, recalculated, cleared = _check_delta(delta)
    layout = delta.get("layout")
    if not (cells or recalculated or cleared or layout):
        raise EngineSaveFallback("nothing_changed")
    if not (cells or recalculated or cleared):
        shutil.copyfile(source, target)
        _finish_package(target, delta.get("activeSheet"), layout)
        _verify_package(source, target, [])
        return {"path": "patch", "changedParts": []}
    with tempfile.TemporaryDirectory(prefix="vnoffice_styles_") as directory:
        prepared, styles, indexes = _source_with_formats(source, directory, delta.get("formats"))
        cells, recalculated = _with_style_indexes(cells, indexes), _with_style_indexes(recalculated, indexes)
        style_only = sum(1 for item in cells if item.get("styleOnly"))
        try:
            engine_cells = cells + _with_source_formulas(client, source, recalculated)
            response = client.request("xlsx.save", {
                "source_document_path": prepared, "target_path": target,
                "delta": {"cells": engine_cells, "cleared_cells": cleared, "structural_ops": []},
            }, timeout=SAVE_TIMEOUT)
        except EngineSaveFallback:
            raise
        except Exception as exc:
            raise EngineSaveFallback(f"engine_error:{type(exc).__name__}") from exc
    if response.get("ok") is not True or not Path(target).is_file():
        raise EngineSaveFallback(f"engine_refused:{response.get('code') or 'unknown'}")
    if style_only and response.get("styleOnly") != style_only:
        # Engine bản cũ không biết "chỉ đổi định dạng" và sẽ xóa nội dung ô: không bao giờ nhận tệp đó.
        raise EngineSaveFallback("engine_too_old")
    changed_parts = [str(part) for part in response.get("changedParts") or []]
    _finish_package(target, delta.get("activeSheet"), layout)
    _verify_package(source, target, changed_parts)
    if styles is not None:
        with zipfile.ZipFile(target) as package:
            if package.read(_STYLES_PART) != styles:
                raise EngineSaveFallback("verify_styles")
    # Đường DOM bung công thức mảng thành công thức thường khi ghi vào ô đầu mảng: không để điều đó tới tệp của người dùng.
    if response.get("path") != "patch" and _has_group_formula(source, changed_parts):
        raise EngineSaveFallback("array_formula")
    return {"path": response.get("path"), "changedParts": changed_parts, **({"styles": indexes} if indexes else {})}
