"""Shared local print pipeline helpers. No document content leaves the device."""

from __future__ import annotations

import base64
import hashlib
import json
import os
import re
import shutil
import subprocess
import tempfile
import threading
import time
import uuid
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import Callable


_PAGES_COUNT_RE = re.compile(rb"/Type\s*/Pages\b[^>]*?/Count\s+(\d+)|/Count\s+(\d+)[^>]*?/Type\s*/Pages\b")
_PAGE_OBJECT_RE = re.compile(rb"/Type\s*/Page(?![A-Za-z])")


def fast_pdf_page_count(pdf_path: str) -> int | None:
    """Page count of a LibreOffice-written PDF without re-opening it in LibreOffice.

    Returns None whenever the file does not look like a plain (uncompressed
    page tree) PDF, or when the two independent readings disagree; callers then
    use the slower engine inspection, so a wrong count is never trusted.
    """
    try:
        data = Path(pdf_path).read_bytes()
    except OSError:
        return None
    if not data.startswith(b"%PDF-"):
        return None
    declared = [int(a or b) for a, b in _PAGES_COUNT_RE.findall(data)]
    objects = len(_PAGE_OBJECT_RE.findall(data))
    if not declared or objects < 1:
        return None
    total = max(declared)
    return total if total == objects else None


def _perf(stage: str, started: float, **fields) -> None:
    """Stage timing for the print preview; silent unless VNO_PERF_DEBUG is set."""
    if os.environ.get("VNO_PERF_DEBUG") != "1":
        return
    extra = " ".join(f"{k}={v}" for k, v in fields.items())
    print(f"[VNO Open Perf] {stage} {(time.perf_counter() - started) * 1000:.1f}ms {extra}".rstrip(), flush=True)


def build_slides_handout_pdf(source_pdf: str, output_pdf: str, slides_per_page: int) -> int:
    """Arrange converted slide pages on landscape A4 sheets using pypdf."""
    if slides_per_page not in {3, 6, 9}:
        raise ValueError("Chọn 3, 6 hoặc 9 trang chiếu mỗi tờ.")
    try:
        from pypdf import PdfReader, PdfWriter, Transformation
    except ImportError as exc:
        raise RuntimeError("Thiếu mô-đun xử lý PDF để tạo bản phát tay.") from exc

    reader = PdfReader(source_pdf)
    source_pages = list(reader.pages)
    if not source_pages:
        raise RuntimeError("Bản xem trước không có trang chiếu để dàn thành bản phát tay.")
    columns = 3 if slides_per_page in {3, 9} else 2
    rows = slides_per_page // columns
    sheet_width, sheet_height = 841.89, 595.28
    margin, gap = 22.0, 12.0
    cell_width = (sheet_width - 2 * margin - (columns - 1) * gap) / columns
    cell_height = (sheet_height - 2 * margin - (rows - 1) * gap) / rows
    writer = PdfWriter()
    for start in range(0, len(source_pages), slides_per_page):
        sheet = writer.add_blank_page(width=sheet_width, height=sheet_height)
        for offset, source_page in enumerate(source_pages[start:start + slides_per_page]):
            row, column = divmod(offset, columns)
            source_width = float(source_page.mediabox.width)
            source_height = float(source_page.mediabox.height)
            scale = min(cell_width / source_width, cell_height / source_height)
            rendered_width, rendered_height = source_width * scale, source_height * scale
            x = margin + column * (cell_width + gap) + (cell_width - rendered_width) / 2
            y = sheet_height - margin - (row + 1) * cell_height - row * gap + (cell_height - rendered_height) / 2
            sheet.merge_transformed_page(
                source_page,
                Transformation().scale(scale).translate(tx=x, ty=y),
                over=True,
            )
    with open(output_pdf, "wb") as handle:
        writer.write(handle)
    return len(writer.pages)


PAGE_RANGE_ERROR = "Phạm vi trang không hợp lệ. Nhập số trang từ 1 đến tổng số trang, ví dụ 1-3,5."


def parse_page_range(value: object, total_pages: int) -> str:
    """Validate an Office-style 1-based page list and return LibreOffice syntax."""
    if type(total_pages) is not int or total_pages < 1:
        raise ValueError("Không xác định được số trang của tài liệu.")
    text = str(value or "").strip()
    if not text or text.casefold() in {"all", "tất cả"}:
        return ""

    pages: set[int] = set()
    for item in text.split(","):
        item = item.strip()
        match = re.fullmatch(r"(\d+)\s*(?:-\s*(\d+))?", item)
        if not match:
            raise ValueError(PAGE_RANGE_ERROR)
        start = int(match.group(1))
        end = int(match.group(2) or start)
        if start < 1 or end < start or end > total_pages:
            raise ValueError(PAGE_RANGE_ERROR)
        pages.update(range(start, end + 1))
    if not pages:
        raise ValueError(PAGE_RANGE_ERROR)

    ordered = sorted(pages)
    ranges: list[str] = []
    start = previous = ordered[0]
    for page in ordered[1:]:
        if page == previous + 1:
            previous = page
            continue
        ranges.append(str(start) if start == previous else f"{start}-{previous}")
        start = previous = page
    ranges.append(str(start) if start == previous else f"{start}-{previous}")
    return ",".join(ranges)


def select_default_printer(printers: list[dict]) -> str:
    for printer in printers:
        if printer.get("isDefault") and printer.get("name"):
            return str(printer["name"])
    return str(printers[0].get("name") or "") if printers else ""


def list_installed_printers(
    *,
    runner: Callable = subprocess.run,
    is_windows: bool | None = None,
    powershell_path: str | None = None,
) -> dict:
    """Query Windows' installed printer queue through built-in PowerShell/WMI."""
    windows = os.name == "nt" if is_windows is None else is_windows
    if not windows:
        return {"status": "error", "message": "Danh sách máy in hiện chỉ được hỗ trợ trên Windows."}
    powershell = powershell_path or shutil.which("powershell.exe") or shutil.which("powershell")
    if not powershell:
        return {"status": "error", "message": "Không tìm thấy PowerShell để đọc danh sách máy in Windows."}

    script = (
        "$OutputEncoding = New-Object System.Text.UTF8Encoding; "
        "[Console]::OutputEncoding = $OutputEncoding; "
        "$defaultName = Get-CimInstance -ClassName Win32_Printer | "
        "Where-Object { $_.Default } | Select-Object -First 1 -ExpandProperty Name; "
        "$items = @(Get-Printer -ErrorAction Stop | Sort-Object Name | ForEach-Object { "
        "[pscustomobject]@{ name = $_.Name; isDefault = ($_.Name -eq $defaultName); status = [string]$_.PrinterStatus } }); "
        "ConvertTo-Json -InputObject $items -Compress -Depth 3"
    )
    try:
        result = runner(
            [powershell, "-NoProfile", "-NonInteractive", "-Command", script],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=15,
            check=False,
            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        return {"status": "error", "message": f"Không đọc được danh sách máy in: {exc}"}
    if result.returncode != 0:
        detail = (result.stderr or "").strip()
        return {"status": "error", "message": detail or "Windows không trả về danh sách máy in."}
    try:
        payload = json.loads((result.stdout or "[]").strip() or "[]")
    except json.JSONDecodeError as exc:
        return {"status": "error", "message": f"Danh sách máy in Windows không hợp lệ: {exc}"}
    if isinstance(payload, dict):
        payload = [payload]
    if not isinstance(payload, list):
        return {"status": "error", "message": "Danh sách máy in Windows không hợp lệ."}
    printers = [
        {
            "name": str(item.get("name") or item.get("Name") or "").strip(),
            "isDefault": bool(item.get("isDefault", item.get("IsDefault", False))),
            "status": str(item.get("status") or item.get("Status") or ""),
        }
        for item in payload
        if isinstance(item, dict) and str(item.get("name") or item.get("Name") or "").strip()
    ]
    if not printers:
        return {"status": "error", "message": "Windows chưa cài máy in nào."}
    return {"status": "ok", "printers": printers, "defaultPrinter": select_default_printer(printers)}


class PrintPipeline:
    """Own temporary PDFs and call injected local LibreOffice operations."""

    def __init__(
        self,
        *,
        write_source: Callable[..., str],
        convert_pdf: Callable[[str, str, str], str],
        office_candidates: Callable[[str], tuple[dict[str, str], ...]] | None = None,
        convert_office_pdf: Callable[[str, str, str, dict[str, str]], str] | None = None,
        convert_notes_pdf: Callable[[str, str, str, str], str] | None = None,
        inspect_pdf: Callable[[str, str], int],
        render_page: Callable[[str, str, int, str], None],
        render_pages: Callable[[str, str, list[int], str], None] | None = None,
        print_pdf: Callable[[str, str, str, int, str, str | None], dict],
    ):
        self._write_source = write_source
        self._convert_pdf = convert_pdf
        self._office_candidates = office_candidates or (lambda _kind: ())
        self._convert_office_pdf = convert_office_pdf
        self._convert_notes_pdf = convert_notes_pdf
        self._inspect_pdf = inspect_pdf
        self._render_page = render_page
        self._render_pages = render_pages
        self._print_pdf = print_pdf
        self._sessions: dict[str, dict] = {}
        self._jobs: dict[str, dict] = {}
        self._page_cache: dict[tuple[str, int], bytes] = {}
        self._page_cache_bytes = 0
        self._cache_enabled = os.environ.get("VNO_PRINT_PAGE_CACHE", "1").strip().lower() not in {"0", "false", "off", "no"}
        self._batch_enabled = os.environ.get("VNO_PRINT_BATCH_RENDER", "1").strip().lower() not in {"0", "false", "off", "no"}
        self._executor = ThreadPoolExecutor(max_workers=4, thread_name_prefix="VNO print")
        self._lock = threading.RLock()

    @staticmethod
    def _cache_key(content: str, app_kind: str, print_options: dict, engine: str) -> str:
        payload = json.dumps(
            {
                "content": content,
                "app": app_kind,
                "options": print_options,
                "engine": engine,
            },
            ensure_ascii=False,
            sort_keys=True,
            separators=(",", ":"),
            default=str,
        ).encode("utf-8")
        return hashlib.sha256(payload).hexdigest()

    def _cache_page_locked(self, key: tuple[str, int], data: bytes) -> None:
        previous = self._page_cache.pop(key, None)
        if previous is not None:
            self._page_cache_bytes -= len(previous)
        self._page_cache[key] = data
        self._page_cache_bytes += len(data)
        # Keep the cache useful on long-running desktop sessions without allowing
        # a large document to retain every rendered page forever.
        max_bytes = int(os.environ.get("VNO_PRINT_CACHE_BYTES", str(128 * 1024 * 1024)))
        while self._page_cache and self._page_cache_bytes > max_bytes:
            _, evicted = self._page_cache.popitem()
            self._page_cache_bytes -= len(evicted)

    def _job_response_locked(self, job_id: str) -> dict:
        job = self._jobs.get(job_id)
        if not job:
            return {"status": "error", "message": "Tác vụ in đã hết hạn hoặc không tồn tại."}
        response = dict(job["response"])
        response["jobId"] = job_id
        response["progress"] = int(job.get("progress", response.get("progress", 0)))
        return response

    def _set_job(self, job_id: str, *, status: str, progress: int, response: dict | None = None) -> None:
        with self._lock:
            job = self._jobs.get(job_id)
            if not job:
                return
            if job.get("status") == "cancelled" and status != "cancelled":
                return
            job["status"] = status
            job["progress"] = max(0, min(100, int(progress)))
            if response is not None:
                job["response"] = response

    def _submit(self, fn: Callable, *args) -> dict:
        job_id = uuid.uuid4().hex
        with self._lock:
            self._jobs[job_id] = {
                "status": "pending",
                "progress": 0,
                "response": {"status": "pending", "message": "Đang dựng bản xem trước…"},
                "session_id": args[0] if args and isinstance(args[0], str) else None,
                "future": None,
            }
        future = self._executor.submit(fn, job_id, *args)
        with self._lock:
            if job_id in self._jobs:
                self._jobs[job_id]["future"] = future
        with self._lock:
            return self._job_response_locked(job_id)

    def _run_prepare_job(self, job_id: str, *args) -> None:
        self._set_job(job_id, status="running", progress=1, response={"status": "running", "message": "Đang chuẩn bị bản in…"})
        try:
            result = self.prepare(*args, progress=lambda value, message: self._set_job(
                job_id, status="running", progress=value,
                response={"status": "running", "message": message},
            ))
            with self._lock:
                cancelled = self._jobs.get(job_id, {}).get("status") == "cancelled"
            if cancelled:
                if result.get("sessionId"):
                    self.cancel(result["sessionId"])
                return
            self._set_job(job_id, status="ok" if result.get("status") == "ok" else "error", progress=100, response=result)
        except Exception as exc:
            self._set_job(job_id, status="error", progress=100, response={"status": "error", "message": f"Không tạo được bản xem trước để in: {exc}"})

    def submit_prepare(self, *args) -> dict:
        return self._submit(self._run_prepare_job, *args)

    def _run_preview_job(self, job_id: str, session_id: str, page_number: int) -> None:
        self._set_job(job_id, status="running", progress=5, response={"status": "running", "message": f"Đang dựng trang {page_number}…"})
        try:
            result = self.preview_page(session_id, page_number)
            status = "ok" if result.get("status") == "ok" else "error"
            self._set_job(job_id, status=status, progress=100, response=result)
        except Exception as exc:
            self._set_job(job_id, status="error", progress=100, response={"status": "error", "message": f"Không dựng được ảnh trang {page_number}: {exc}"})
        finally:
            with self._lock:
                session = self._sessions.get(session_id)
                if session:
                    session["active_jobs"].discard(job_id)
                    if session.get("cancelled") and not session["active_jobs"]:
                        self._sessions.pop(session_id, None)
                        session["temp_dir"].cleanup()

    def submit_preview(self, session_id: str, page_number: int) -> dict:
        session_id = str(session_id or "")
        with self._lock:
            session = self._sessions.get(session_id)
            if not session:
                return {"status": "error", "message": "Phiên xem trước đã hết hạn. Hãy mở lại hộp thoại in."}
            if type(page_number) is not int or not 1 <= page_number <= session["page_count"]:
                return {"status": "error", "message": "Số trang xem trước nằm ngoài tài liệu."}
            cache_key = (session["render_cache_key"], page_number - 1)
            if self._cache_enabled and cache_key in self._page_cache:
                data = self._page_cache.pop(cache_key)
                self._page_cache[cache_key] = data
                return {"status": "ok", "dataUrl": f"data:image/png;base64,{base64.b64encode(data).decode('ascii')}"}
            existing = session["preview_jobs"].get(page_number)
            if existing:
                return self._job_response_locked(existing)
            job_id = uuid.uuid4().hex
            self._jobs[job_id] = {
                "status": "pending", "progress": 0,
                "response": {"status": "pending", "message": f"Đang dựng trang {page_number}…"},
                "session_id": session_id, "future": None,
            }
            session["preview_jobs"][page_number] = job_id
            session["active_jobs"].add(job_id)
        future = self._executor.submit(self._run_preview_job, job_id, session_id, page_number)
        with self._lock:
            if job_id in self._jobs:
                self._jobs[job_id]["future"] = future
            return self._job_response_locked(job_id)

    def job_status(self, job_id: str) -> dict:
        with self._lock:
            return self._job_response_locked(str(job_id or ""))

    def prepare(
        self,
        app_kind: str,
        content: str,
        suggested_name: str = "TaiLieu",
        source_path: str | None = None,
        use_office: bool = True,
        print_options: dict | None = None,
        progress: Callable[[int, str], None] | None = None,
    ) -> dict:
        if app_kind not in {"writer", "sheet", "slides"}:
            return {"status": "error", "message": "Không xác định được ứng dụng cần in."}
        if not isinstance(content, str) or not content.strip():
            return {"status": "error", "message": "Tài liệu đang trống hoặc chưa sẵn sàng để in."}
        # Windows scanners can briefly hold a freshly written PDF while the
        # UNO worker is recovering; keep cleanup from masking the print error.
        temp_dir = tempfile.TemporaryDirectory(prefix="vnoffice_print_", ignore_cleanup_errors=True)
        root = temp_dir.name
        try:
            if progress:
                progress(5, "Đang ghi dữ liệu tài liệu…")
            _t = time.perf_counter()
            if app_kind == "sheet" and isinstance(print_options, dict):
                native_source_path = self._write_source(
                    content, app_kind, root, source_path, print_options,
                )
            else:
                native_source_path = self._write_source(content, app_kind, root, source_path)
            _perf("print_write_source", _t, chars=len(content))
            if progress:
                progress(30, "Đang dựng PDF xem trước…")
            _t = time.perf_counter()
            options = print_options if isinstance(print_options, dict) else {}
            slides_mode = str(options.get("slidesPrintMode") or "slides") if app_kind == "slides" else "slides"
            engine_name = "LibreOffice"
            if app_kind == "slides" and slides_mode == "notes":
                if not self._convert_notes_pdf:
                    raise RuntimeError("Chưa có bộ dựng trang ghi chú cho bản trình chiếu.")
                pdf_path = self._convert_notes_pdf(native_source_path, app_kind, root, content)
            elif use_office and self._convert_office_pdf and not (app_kind == "slides" and slides_mode == "handout"):
                for candidate in self._office_candidates(app_kind):
                    try:
                        candidate_pdf = self._convert_office_pdf(native_source_path, app_kind, root, candidate)
                        if Path(candidate_pdf).is_file() and Path(candidate_pdf).stat().st_size > 0:
                            pdf_path = candidate_pdf
                            engine_name = str(candidate["engine"])
                            break
                    except Exception:
                        # The print dialog reports the successful fallback engine only.
                        try:
                            (Path(root) / f"{Path(native_source_path).stem}.pdf").unlink(missing_ok=True)
                        except OSError:
                            pass
                else:
                    pdf_path = self._convert_pdf(native_source_path, app_kind, root)
            else:
                pdf_path = self._convert_pdf(native_source_path, app_kind, root)
            if app_kind == "slides" and slides_mode == "handout":
                slides_per_page = options.get("slidesPerPage", 3)
                if type(slides_per_page) is not int or slides_per_page not in {3, 6, 9}:
                    raise ValueError("Chọn 3, 6 hoặc 9 trang chiếu mỗi tờ.")
                handout_path = str(Path(root) / "handout.pdf")
                build_slides_handout_pdf(pdf_path, handout_path, slides_per_page)
                pdf_path = handout_path
            if not Path(pdf_path).is_file() or Path(pdf_path).stat().st_size <= 0:
                raise RuntimeError("LibreOffice không tạo được tệp PDF xem trước.")
            _perf("print_convert_pdf", _t, engine=engine_name,
                  bytes=Path(pdf_path).stat().st_size if Path(pdf_path).is_file() else 0)
            if progress:
                progress(85, "Đang xác định số trang…")
            _t = time.perf_counter()
            page_count = self._inspect_pdf(app_kind, pdf_path)
            _perf("print_inspect_pdf", _t)
            if type(page_count) is not int or page_count < 1:
                raise RuntimeError("LibreOffice không xác định được số trang PDF.")
            session_id = uuid.uuid4().hex
            with self._lock:
                self._sessions[session_id] = {
                    "temp_dir": temp_dir,
                    "app_kind": app_kind,
                    "pdf_path": str(pdf_path),
                    "page_count": page_count,
                    "engine": engine_name,
                    "render_cache_key": self._cache_key(content, app_kind, options, engine_name),
                    "suggested_name": Path(str(suggested_name or "TaiLieu")).stem or "TaiLieu",
                    "preview_jobs": {},
                    "active_jobs": set(),
                    "cancelled": False,
                    "render_lock": threading.Lock(),
                }
            if progress:
                progress(100, "Đã sẵn sàng bản xem trước.")
            return {
                "status": "ok", "sessionId": session_id,
                "pageCount": page_count, "engine": engine_name,
            }
        except Exception as exc:
            temp_dir.cleanup()
            return {"status": "error", "message": f"Không tạo được bản xem trước để in: {exc}"}

    def preview_page(self, session_id: str, page_number: int) -> dict:
        with self._lock:
            session = self._sessions.get(str(session_id or ""))
            if not session:
                return {"status": "error", "message": "Phiên xem trước đã hết hạn. Hãy mở lại hộp thoại in."}
            if type(page_number) is not int or not 1 <= page_number <= session["page_count"]:
                return {"status": "error", "message": "Số trang xem trước nằm ngoài tài liệu."}
            cache_key = (session["render_cache_key"], page_number - 1)
            cached = self._page_cache.get(cache_key) if self._cache_enabled else None
            if cached is not None:
                self._page_cache.pop(cache_key)
                self._page_cache[cache_key] = cached
                return {"status": "ok", "dataUrl": f"data:image/png;base64,{base64.b64encode(cached).decode('ascii')}"}
            render_lock = session["render_lock"]
        try:
            with render_lock:
                with self._lock:
                    session = self._sessions.get(str(session_id or ""))
                    if not session or session.get("cancelled"):
                        return {"status": "error", "message": "Phiên xem trước đã bị hủy."}
                    cache_key = (session["render_cache_key"], page_number - 1)
                    cached = self._page_cache.get(cache_key) if self._cache_enabled else None
                    if cached is not None:
                        return {"status": "ok", "dataUrl": f"data:image/png;base64,{base64.b64encode(cached).decode('ascii')}"}
                    page_indices = [page_number - 1]
                    if self._render_pages and self._batch_enabled:
                        page_indices.extend(
                            index for index in range(page_number, min(session["page_count"], page_number + 3))
                            if (session["render_cache_key"], index) not in self._page_cache
                        )
                    temp_dir = Path(session["temp_dir"].name)
                    app_kind, pdf_path = session["app_kind"], session["pdf_path"]
                if self._render_pages and self._batch_enabled:
                    self._render_pages(app_kind, pdf_path, page_indices, str(temp_dir))
                else:
                    self._render_page(app_kind, pdf_path, page_number - 1, str(temp_dir / f"page-{page_number:05d}.png"))
                with self._lock:
                    session = self._sessions.get(str(session_id or ""))
                    if not session:
                        return {"status": "error", "message": "Phiên xem trước đã bị hủy."}
                    for index in page_indices:
                        image_path = temp_dir / f"page-{index + 1:05d}.png"
                        data = image_path.read_bytes()
                        if self._cache_enabled:
                            self._cache_page_locked((session["render_cache_key"], index), data)
                    data = (
                        self._page_cache[(session["render_cache_key"], page_number - 1)]
                        if self._cache_enabled
                        else (temp_dir / f"page-{page_number:05d}.png").read_bytes()
                    )
                    return {"status": "ok", "dataUrl": f"data:image/png;base64,{base64.b64encode(data).decode('ascii')}"}
        except Exception as exc:
            return {"status": "error", "message": f"Không dựng được ảnh trang {page_number}: {exc}"}

    def print_document(
        self,
        session_id: str,
        printer: str,
        copies: int,
        page_range: object = "",
        destination_path: str | None = None,
    ) -> dict:
        with self._lock:
            session = self._sessions.get(str(session_id or ""))
            if not session:
                return {"status": "error", "message": "Phiên in đã hết hạn. Hãy mở lại hộp thoại in."}
            selected_printer = str(printer or "").strip()
            if not selected_printer:
                return {"status": "error", "message": "Hãy chọn máy in trước khi in."}
            if type(copies) is not int or not 1 <= copies <= 999:
                return {"status": "error", "message": "Số bản phải từ 1 đến 999."}
            try:
                normalized_range = parse_page_range(page_range, session["page_count"])
                result = self._print_pdf(
                    session["app_kind"],
                    session["pdf_path"],
                    selected_printer,
                    copies,
                    normalized_range,
                    destination_path,
                )
                if not isinstance(result, dict) or not result.get("ok"):
                    detail = result.get("error") if isinstance(result, dict) else "Máy in không xác nhận được lệnh in."
                    return {"status": "error", "message": f"Máy in '{selected_printer}' không in được tài liệu: {detail}"}
                response = {
                    "status": "ok", "message": "Đã gửi đến máy in.",
                    "printer": selected_printer, "engine": session.get("engine", "LibreOffice"),
                }
                if destination_path:
                    response["path"] = str(destination_path)
                return response
            except Exception as exc:
                return {"status": "error", "message": f"Máy in '{selected_printer}' không in được tài liệu: {exc}"}

    def cancel(self, session_id: str) -> bool:
        with self._lock:
            session_id = str(session_id or "")
            session = self._sessions.get(session_id)
            job = self._jobs.get(session_id)
            if job and job["status"] in {"pending", "running"}:
                job["status"] = "cancelled"
                job["progress"] = 100
                job["response"] = {"status": "cancelled", "message": "Đã hủy tác vụ in."}
                if job.get("future"):
                    job["future"].cancel()
                return True
        if not session:
            return False
        session["cancelled"] = True
        for job_id in session["active_jobs"]:
            job = self._jobs.get(job_id)
            if job and job["status"] in {"pending", "running"}:
                job["status"] = "cancelled"
                job["progress"] = 100
                job["response"] = {"status": "cancelled", "message": "Đã hủy tác vụ in."}
                if job.get("future"):
                    job["future"].cancel()
        if not session["active_jobs"]:
            with self._lock:
                self._sessions.pop(session_id, None)
            session["temp_dir"].cleanup()
        return True

    def suggested_name(self, session_id: str) -> str:
        with self._lock:
            session = self._sessions.get(str(session_id or ""))
        return str(session.get("suggested_name") or "TaiLieu") if session else "TaiLieu"

    def engine_status(self, app_kind: str) -> dict[str, object]:
        candidates = self._office_candidates(str(app_kind or ""))
        return {
            "status": "ok",
            "appKind": app_kind,
            "officeAvailable": bool(candidates),
            "preferredEngine": candidates[0]["engine"] if candidates else "LibreOffice",
        }

    def close(self) -> None:
        with self._lock:
            sessions = list(self._sessions.values())
            self._sessions.clear()
            for job in self._jobs.values():
                if job["status"] in {"pending", "running"}:
                    job["status"] = "cancelled"
                    job["response"] = {"status": "cancelled", "message": "Đã đóng phiên in."}
                    if job.get("future"):
                        job["future"].cancel()
        for session in sessions:
            session["temp_dir"].cleanup()
        self._executor.shutdown(wait=False, cancel_futures=True)
