/**
 * Host tài liệu của vỏ di động (iOS/iPadOS). Cài vào `globalThis.__VNO_DOCUMENT_HOST__` để UnoBridge dùng
 * cùng hợp đồng phương thức như cầu nối Python desktop (open_document_dialog, save_document_in_place, …).
 *
 * - Đọc tệp: native (Swift) chọn/đưa đường dẫn tệp → engine OOXMLKit trong tiến trình (messageHandlers.ooxml)
 *   → chuyển sang định dạng nhập sẵn có của app (ooxml-view-model.js).
 * - Lưu: luôn qua cổng lưu (save-gate.js + save-gate.json). Cổng chưa đạt → trả lỗi tiếng Việt "chế độ chỉ xem",
 *   không gửi gì xuống native, tệp gốc giữ nguyên. Native chặn ghi thêm một lần nữa (phòng thủ hai lớp).
 * - Ngoại tuyến hoàn toàn: không fetch mạng; tài nguyên đọc qua vno:// trong gói ứng dụng.
 */

import { docReadToHtml, sheetsToFods, slidesToFodp, MAX_SHEET_ROWS } from "./ooxml-view-model.js";
import { EDIT_KINDS, VIEW_ONLY_TITLE, evaluateSaveGate, viewOnlyMessage } from "./save-gate.js";

const KIND_BY_EXT = { docx: "writer", xlsx: "sheet", pptx: "slides" };
const APP_NAMES = { writer: "Doc", sheet: "Sheet", slides: "Slide" };

function defaultNative() {
  const handlers = globalThis.window?.webkit?.messageHandlers;
  return async (name, payload) => {
    const handler = handlers?.[name];
    if (!handler) throw new Error(`Cầu nối native chưa sẵn sàng: ${name}`);
    return await handler.postMessage(payload);
  };
}

function fileNameOf(path) {
  return String(path || "").split(/[/\\]/).pop() || "";
}

function extOf(path) {
  return (/\.([^.\\/]+)$/.exec(String(path || ""))?.[1] || "").toLowerCase();
}

/**
 * @param {object} [options]
 * @param {(handler: string, payload: object) => Promise<any>} [options.native]
 * @param {object} [options.gateConfig] nội dung save-gate.json (mặc định: nạp từ gói ứng dụng)
 * @param {(state: object) => void} [options.onViewOnly] hiện thanh "Chế độ chỉ xem"
 */
export function createMobileDocumentHost(options = {}) {
  const native = options.native || defaultNative();
  let gateConfigPromise = options.gateConfig ? Promise.resolve(options.gateConfig) : null;
  const onViewOnly = options.onViewOnly || showViewOnlyBanner;
  const handles = new Map(); // path → handle
  let seq = 0;

  const loadGate = () => {
    if (!gateConfigPromise) {
      gateConfigPromise = fetch(new URL("./save-gate.json", import.meta.url))
        .then((r) => (r.ok ? r.json() : null))
        .catch(() => null); // không đọc được cấu hình = cổng đóng (evaluateSaveGate trả allowed:false)
    }
    return gateConfigPromise;
  };

  async function engine(op, args = {}) {
    const response = await native("ooxml", { id: ++seq, op, args });
    if (!response?.ok) {
      const message = response?.error?.message || "lỗi không xác định";
      throw new Error(`Engine OOXML: ${message}`);
    }
    return response.result;
  }

  async function readForApp(kind, handle, opened) {
    if (kind === "writer") return docReadToHtml(await engine("doc.read", { handle }));
    if (kind === "sheet") {
      const sheets = [];
      for (let i = 0; i < (opened.sheets || []).length; i++) {
        const meta = opened.sheets[i];
        if (meta.kind && meta.kind !== "worksheet") continue;
        const rows = await engine("sheet.readRows", { handle, sheetIndex: i, from: 1, count: MAX_SHEET_ROWS, styleToColumn: 0 });
        sheets.push({ name: meta.name, cells: rows.cells || [] });
      }
      return sheetsToFods(sheets);
    }
    const slides = [];
    for (let i = 0; i < Number(opened.slides || 0); i++) slides.push(await engine("slide.read", { handle, index: i }));
    return slidesToFodp(slides);
  }

  async function openPath(appKind, path) {
    const fileName = fileNameOf(path);
    const kind = KIND_BY_EXT[extOf(path)];
    if (!kind) return { status: "error", message: `Bản di động chỉ mở được tệp .docx, .xlsx và .pptx («${fileName}»).` };
    if (kind !== appKind) {
      return { status: "error", message: `«${fileName}» là tệp của ${APP_NAMES[kind]}. Hãy quay lại màn hình Tài liệu và chạm vào tệp để mở bằng đúng ứng dụng.` };
    }
    const previous = handles.get(path);
    if (previous) {
      handles.delete(path);
      await engine("close", { handle: previous }).catch(() => {});
    }
    let opened;
    try {
      opened = await engine("open", kind === "sheet" ? { path, lazy: true } : { path });
    } catch (error) {
      return { status: "error", message: `Không đọc được «${fileName}». Tệp có thể bị hỏng hoặc được bảo vệ bằng mật khẩu. (${error.message})` };
    }
    handles.set(path, opened.handle);
    const content = await readForApp(kind, opened.handle, opened);
    onViewOnly({ fileName, appKind: kind, message: viewOnlyMessage(fileName) });
    releaseScriptFocusAfterOpen();
    native("mobileFiles", { op: "opened", path, viewOnly: true }).catch(() => {});
    return { status: "ok", sourcePath: path, fileName, format: extOf(path), content, viewOnly: true };
  }

  async function refuseOrSave(appKind, targetPath) {
    const decision = evaluateSaveGate(await loadGate(), EDIT_KINDS[appKind]);
    const fileName = fileNameOf(targetPath);
    if (!decision.allowed) {
      onViewOnly({ fileName, appKind, message: viewOnlyMessage(fileName), saveAttempted: true });
      return { status: "error", viewOnly: true, title: VIEW_ONLY_TITLE, message: viewOnlyMessage(fileName), reason: decision.reason };
    }
    // Chưa có loại sửa nào qua Q77B nên nhánh ghi chưa được dựng ở lớp UI (xem docs/ios/HANDOFF-IOS-1-2211.md).
    return { status: "error", message: "Lưu tệp trên thiết bị di động chưa được hỗ trợ cho thao tác này." };
  }

  const unavailable = (feature) => async () => ({ status: "error", message: `${feature} chưa có trên bản iPhone/iPad.` });

  return {
    isMobileDocumentHost: true,
    async engine_status() { return { available: true, engine: "OOXMLKit", offline: true }; },
    async open_document_dialog(appKind = "writer", sourcePath = null) {
      let path = sourcePath;
      if (!path) {
        const pending = await native("mobileFiles", { op: "pending" }).catch(() => null);
        path = pending?.ok ? pending.path : null;
      }
      if (!path) {
        const picked = await native("mobileFiles", { op: "pick", appKind });
        if (!picked?.ok) return picked?.cancelled ? { status: "cancelled" } : { status: "error", message: picked?.error || "Không chọn được tệp." };
        path = picked.path;
      }
      return await openPath(appKind, path);
    },
    async save_document_in_place(_content, appKind = "writer", targetPath = null) { return refuseOrSave(appKind, targetPath); },
    async save_document_dialog(_content, appKind = "writer", _format, suggestedName = "", sourcePath = null) {
      return refuseOrSave(appKind, sourcePath || suggestedName);
    },
    async acknowledge_external_change() { return { status: "ok" }; },
    export_pdf_dialog: unavailable("Xuất PDF"),
    prepare_print_document: unavailable("In"),
    print_document: unavailable("In"),
    get_print_preview_page: unavailable("Xem trước khi in"),
    get_installed_printers: unavailable("Danh sách máy in"),
    async get_print_engine_status() { return { status: "ok", officeAvailable: false, preferredEngine: "none" }; },
    async cancel_print_document() { return false; },
    create_new_document_window: unavailable("Mở cửa sổ tài liệu mới"),
    open_file_in_new_window: unavailable("Mở tệp trong cửa sổ mới"),
    async set_window_title() { return true; },
    close_current_window: unavailable("Đóng cửa sổ"),
    open_mail_merge_data_dialog: unavailable("Trộn thư"),
    open_writer_reference_document: unavailable("So sánh tài liệu"),
    set_document_password: unavailable("Đặt mật khẩu tệp"),
    async read_clipboard_data() { return { status: "unavailable", text: "", html: "" }; },
    async write_clipboard_data() { return { status: "unavailable" }; },
    async report_frontend_error() { return { queued: false }; },
    get_sheet_open_fallback: unavailable("Bản dự phòng bảng tính"),
    get_latest_sheet_open_fallback: unavailable("Bản dự phòng bảng tính"),
    async release_sheet_open_fallback() { return false; },
    async sheet_view_window() { return { ok: false, error: "Màn hình xem nhanh chưa có trên bản di động." }; },
    async sheet_xlsx_preview_window() { return { ok: false, error: "Màn hình xem nhanh chưa có trên bản di động." }; },
    async sheet_view_close() { return { ok: true }; },
    async get_autorecover_settings() { return { enabled: false, interval_minutes: 0 }; },
    async set_autorecover_settings() { return { enabled: false, interval_minutes: 0 }; },
    async list_autorecover_snapshots() { return []; },
    read_autorecover_snapshot: unavailable("Tự khôi phục"),
    write_autorecover_snapshot: unavailable("Tự khôi phục"),
    async delete_autorecover_snapshot() { return false; },
    async delete_autorecover_document() { return false; },
    async get_performance_log_settings() { return { enabled: false }; }
  };
}

/**
 * Trên iPhone/iPad, tiêu điểm do script đặt (app tự focus vùng soạn thảo khi nạp) KHÔNG mở phiên bàn phím;
 * chạm vào vùng đã có tiêu điểm cũng không mở lại. Bỏ tiêu điểm đó sau khi mở tài liệu để lần chạm đầu tiên
 * của người dùng focus bằng cử chỉ thật và bàn phím hiện ra.
 */
export function releaseScriptFocusAfterOpen(win = globalThis.window) {
  if (!win?.setTimeout) return;
  const release = () => {
    const active = win.document?.activeElement;
    if (active && active !== win.document.body && active.isContentEditable) active.blur();
  };
  win.setTimeout(release, 0);
  win.setTimeout(release, 600); // app có thể focus lại sau khi dựng xong tài liệu
}

/** Thanh "Chế độ chỉ xem" cố định phía trên vùng soạn thảo (role=status, đọc được bằng VoiceOver). */
export function showViewOnlyBanner({ message, saveAttempted = false } = {}) {
  const doc = globalThis.document;
  if (!doc?.body) return;
  let bar = doc.getElementById("vno-mobile-view-only");
  if (!bar) {
    bar = doc.createElement("div");
    bar.id = "vno-mobile-view-only";
    bar.className = "vno-mobile-view-only";
    bar.setAttribute("role", "status");
    bar.setAttribute("aria-live", "polite");
    const label = doc.createElement("strong");
    label.textContent = `${VIEW_ONLY_TITLE}: `;
    const text = doc.createElement("span");
    text.className = "vno-mobile-view-only-text";
    bar.append(label, text);
    doc.body.appendChild(bar);
  }
  bar.querySelector(".vno-mobile-view-only-text").textContent = saveAttempted
    ? "Chưa lưu được trên iPhone/iPad — thay đổi chưa ghi vào tệp, tệp gốc giữ nguyên."
    : "Xem và thử sửa được, nhưng thay đổi chưa được ghi vào tệp.";
  bar.title = message || "";
  bar.dataset.saveAttempted = saveAttempted ? "true" : "false";
}

/** Cài host + đăng ký Trợ giúp di động. Gọi từ preload (classic script) trước khi UnoBridge khởi tạo. */
export async function installMobileDocumentHost(options = {}) {
  const host = createMobileDocumentHost(options);
  globalThis.__VNO_DOCUMENT_HOST__ = host;
  try {
    const [{ registerHelpEntries }, entries] = await Promise.all([
      import("../help/help-catalog.js"),
      fetch(new URL("./mobile-help.json", import.meta.url)).then((r) => r.json())
    ]);
    registerHelpEntries(entries);
  } catch (error) {
    console.warn("[MobileDocumentHost] Không nạp được Trợ giúp di động:", error);
  }
  return host;
}
