/**
 * Host tài liệu của vỏ di động (iOS/iPadOS). Cài vào `globalThis.__VNO_DOCUMENT_HOST__` để UnoBridge dùng
 * cùng hợp đồng phương thức như cầu nối Python desktop (open_document_dialog, save_document_in_place, …).
 *
 * - Đọc tệp: native (Swift) chọn/đưa đường dẫn tệp → engine OOXMLKit trong tiến trình (messageHandlers.ooxml)
 *   → chuyển sang định dạng nhập sẵn có của app (ooxml-view-model.js). Chụp lại NỘI DUNG GỐC (baseline) để so khi lưu.
 * - Lưu (IOS-SAVE-ENABLE-2811): so baseline với nội dung app xuất → dựng delta khai báo (save-model.js) →
 *   engine `*.save` áp delta trên bản gốc (giữ nguyên byte phần không đụng, tự mở lại kiểm chứng) → native ghi
 *   nguyên tử (mở lại kiểm, sao lưu .bak, thay thế nguyên tử). Loại sửa engine KHÔNG biểu diễn được được BÁO RÕ
 *   (dropped), không âm thầm coi là thành công.
 * - Ngoại tuyến hoàn toàn: không fetch mạng; tài nguyên đọc qua vno:// trong gói ứng dụng.
 */

import { docReadToHtml, sheetsToFods, slidesToFodp, MAX_SHEET_ROWS } from "./ooxml-view-model.js";
import { EDIT_KINDS, evaluateSaveGate } from "./save-gate.js";
import { buildSaveDelta } from "./save-model.js";

const KIND_BY_EXT = { docx: "writer", xlsx: "sheet", pptx: "slides" };
const APP_NAMES = { writer: "Doc", sheet: "Sheet", slides: "Slide" };
const SAVE_OP = { writer: "docx.save", sheet: "xlsx.save", slides: "pptx.save" };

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
 * @param {(state: object) => void} [options.onStatus] hiện thanh trạng thái (sửa được / kết quả lưu)
 */
export function createMobileDocumentHost(options = {}) {
  const native = options.native || defaultNative();
  let gateConfigPromise = options.gateConfig ? Promise.resolve(options.gateConfig) : null;
  const onStatus = options.onStatus || showStatusBanner;
  const docs = new Map(); // path → { handle, appKind, baseline }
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
      const message = response?.error?.message || response?.error || "lỗi không xác định";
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
    const previous = docs.get(path);
    if (previous) {
      docs.delete(path);
      await engine("close", { handle: previous.handle }).catch(() => {});
    }
    let opened;
    try {
      opened = await engine("open", kind === "sheet" ? { path, lazy: true } : { path });
    } catch (error) {
      return { status: "error", message: `Không đọc được «${fileName}». Tệp có thể bị hỏng hoặc được bảo vệ bằng mật khẩu. (${error.message})` };
    }
    const content = await readForApp(kind, opened.handle, opened);
    docs.set(path, { handle: opened.handle, appKind: kind, baseline: content });
    onStatus({ fileName, appKind: kind, editable: true });
    releaseScriptFocusAfterOpen();
    native("mobileFiles", { op: "opened", path, viewOnly: false }).catch(() => {});
    return { status: "ok", sourcePath: path, fileName, format: extOf(path), content, viewOnly: false };
  }

  /**
   * Lưu thật: dựng delta từ baseline ↔ content, gọi engine `*.save` ghi ra staging (tự mở lại kiểm chứng),
   * rồi nhờ native ghi nguyên tử (mở lại kiểm + sao lưu + thay thế). `targetPath` khác `sourcePath` = Lưu thành.
   */
  async function performSave(content, appKind, sourcePath, targetPath, { saveAs = false, suggestedName = "" } = {}) {
    const gate = evaluateSaveGate(await loadGate(), EDIT_KINDS[appKind]);
    if (!gate.allowed) {
      return { status: "error", title: "Chưa thể lưu", message: `Lưu chưa được bật cho loại thao tác này (${gate.reason}).` };
    }
    const entry = docs.get(sourcePath);
    if (!entry || entry.appKind !== appKind) {
      return { status: "error", message: "Hãy mở lại tài liệu trước khi lưu (chưa có bản gốc để so sánh thay đổi)." };
    }
    let built;
    try {
      built = buildSaveDelta(appKind, entry.baseline, String(content ?? ""));
    } catch (error) {
      return { status: "error", message: `Không dựng được thay đổi để lưu: ${error.message}` };
    }
    const droppedText = built.dropped.map((d) => d.detail);
    if (built.changeCount === 0) {
      if (built.dropped.length) {
        return { status: "error", title: "Không lưu được thay đổi này",
          message: `Thay đổi bạn vừa làm chưa lưu được trên bản di động:\n• ${droppedText.join("\n• ")}\nTệp gốc được giữ nguyên.`, dropped: droppedText };
      }
      // Không có gì thay đổi về nội dung — coi như đã lưu (không ghi đĩa).
      onStatus({ fileName: fileNameOf(targetPath || sourcePath), appKind, editable: true, saved: true, noChange: true });
      return { status: "ok", sourcePath, targetPath: targetPath || sourcePath, changedParts: [], dropped: droppedText, noChange: true };
    }

    const staged = `${targetPath || sourcePath}.vnosave-${Date.now()}-${++seq}.tmp`;
    let result;
    try {
      result = await engine(built.opName, { source_document_path: sourcePath, target_path: staged, delta: built.delta });
    } catch (error) {
      await native("mobileFiles", { op: "discardStage", staged }).catch(() => {});
      return { status: "error", message: `Lưu thất bại khi ghi bản tạm: ${error.message}. Tệp gốc được giữ nguyên.` };
    }
    if (result?.ok !== true) {
      await native("mobileFiles", { op: "discardStage", staged }).catch(() => {});
      const unsupported = Array.isArray(result?.unsupported) ? result.unsupported : [];
      return { status: "error", title: "Không lưu được thay đổi này",
        message: `Engine không thể biểu diễn một số thay đổi, nên KHÔNG ghi gì để tránh hỏng tệp:\n• ${unsupported.join("\n• ") || "không rõ"}\nTệp gốc được giữ nguyên.`,
        dropped: droppedText.concat(unsupported) };
    }

    // Native: mở lại staging bằng engine (kiểm lần 2) + sao lưu bản gốc + thay thế nguyên tử.
    const commit = await native("mobileFiles", {
      op: saveAs ? "saveAsCommit" : "saveCommit",
      path: targetPath || sourcePath, staged, editKind: EDIT_KINDS[appKind], suggestedName
    });
    if (!commit?.ok) {
      await native("mobileFiles", { op: "discardStage", staged }).catch(() => {});
      return { status: "error", message: commit?.error || "Không ghi được tệp. Tệp gốc được giữ nguyên." };
    }
    const finalPath = commit.path || targetPath || sourcePath;
    // Sau khi ghi, bản gốc trên đĩa = bản vừa lưu → cập nhật baseline + handle cho lần lưu kế tiếp.
    try {
      const reopened = await openPathInternalRehandle(appKind, finalPath);
      if (reopened) docs.set(finalPath, reopened);
    } catch { /* best effort: lần lưu sau sẽ yêu cầu mở lại nếu thiếu */ }
    onStatus({ fileName: fileNameOf(finalPath), appKind, editable: true, saved: true });
    return { status: "ok", sourcePath: finalPath, targetPath: finalPath, fileName: fileNameOf(finalPath),
      changedParts: result.changedParts || [], dropped: droppedText, backup: commit.backup || null };
  }

  // Mở lại tệp sau khi ghi để làm mới baseline/handle (không đổi UI).
  async function openPathInternalRehandle(appKind, path) {
    const prev = docs.get(path);
    if (prev) await engine("close", { handle: prev.handle }).catch(() => {});
    const opened = await engine("open", appKind === "sheet" ? { path, lazy: true } : { path });
    const baseline = await readForApp(appKind, opened.handle, opened);
    return { handle: opened.handle, appKind, baseline };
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
    async save_document_in_place(content, appKind = "writer", targetPath = null, sourcePath = null) {
      const src = sourcePath || targetPath;
      return performSave(content, appKind, src, targetPath || src);
    },
    async save_document_dialog(content, appKind = "writer", _format, suggestedName = "", sourcePath = null) {
      if (!sourcePath) return { status: "error", message: "Hãy mở một tài liệu trước khi dùng Lưu thành." };
      return performSave(content, appKind, sourcePath, null, { saveAs: true, suggestedName: suggestedName || fileNameOf(sourcePath) });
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

/** Thanh trạng thái phía trên vùng soạn thảo (role=status, đọc được bằng VoiceOver). */
export function showStatusBanner({ editable = true, saved = false, noChange = false } = {}) {
  const doc = globalThis.document;
  if (!doc?.body) return;
  let bar = doc.getElementById("vno-mobile-status");
  if (!bar) {
    bar = doc.createElement("div");
    bar.id = "vno-mobile-status";
    bar.className = "vno-mobile-status";
    bar.setAttribute("role", "status");
    bar.setAttribute("aria-live", "polite");
    doc.body.appendChild(bar);
  }
  bar.dataset.saved = saved ? "true" : "false";
  bar.textContent = saved
    ? (noChange ? "Không có thay đổi để lưu." : "Đã lưu vào tệp.")
    : (editable ? "Có thể sửa và lưu trên iPhone/iPad." : "");
  bar.style.display = bar.textContent ? "" : "none";
  if (saved && globalThis.setTimeout) globalThis.setTimeout(() => { if (bar) bar.style.display = "none"; }, 2500);
}

// Giữ tên cũ cho tương thích (một số nơi có thể còn tham chiếu).
export const showViewOnlyBanner = showStatusBanner;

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
