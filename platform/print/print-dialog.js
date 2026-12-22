import { chooseDefaultPrinter, getPrintErrorMessage, parsePageRange } from "./print-model.js";
import { captureEditorFocus, restoreEditorFocus } from "../shell/focus-manager.js";
import { t } from "../i18n/i18n.js";

let _printStylesPromise = null;

function ensurePrintStyles() {
  if (typeof document === "undefined") return Promise.resolve();
  if (document.getElementById("vno-print-dialog-styles")) return Promise.resolve();
  if (_printStylesPromise) return _printStylesPromise;
  _printStylesPromise = new Promise((resolve, reject) => {
    const link = document.createElement("link");
    link.id = "vno-print-dialog-styles";
    link.rel = "stylesheet";
    link.href = new URL("./print-dialog.css", import.meta.url).href;
    link.onload = resolve;
    link.onerror = () => reject(new Error("Không tải được giao diện hộp thoại in của 3T Office."));
    document.head.appendChild(link);
  }).catch((error) => {
    _printStylesPromise = null;
    throw error;
  });
  return _printStylesPromise;
}

function escapeHtml(value) {
  return String(value ?? "").replace(/[&<>"']/g, (character) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;", "'": "&#39;"
  })[character]);
}

function selectedPages(state) {
  if (state.rangeMode === "current") return { pageRange: String(state.currentDocumentPage), pages: [state.currentDocumentPage] };
  if (state.rangeMode === "custom") return parsePageRange(state.rangeInput, state.totalPages);
  return { pageRange: "", pages: null };
}

/**
 * Tên bộ dựng trang in hiển thị cho người dùng. Người dùng không cần biết tên thư viện bên
 * trong (bản quyền của chúng được ghi đầy đủ trong Trợ giúp → Giới thiệu và THIRD-PARTY-NOTICES),
 * nên giao diện chỉ nói "bộ dựng tích hợp" hay "phần mềm văn phòng trên máy".
 */
const OFFICE_PREFERENCE_KEY = "vno.print.useInstalledOffice";

function readOfficePreference() {
  try {
    return globalThis.localStorage?.getItem(OFFICE_PREFERENCE_KEY) === "1";
  } catch {
    return false;
  }
}

function writeOfficePreference(enabled) {
  try {
    globalThis.localStorage?.setItem(OFFICE_PREFERENCE_KEY, enabled ? "1" : "0");
  } catch { /* storage may be unavailable; the choice then applies to this dialog only */ }
}

export function engineDisplayName(engineId) {
  const value = String(engineId || "").trim().toLowerCase();
  if (!value) return "đang kiểm tra…";
  if (value.includes("libre") || value.includes("soffice") || value.includes("open")) {
    return "bộ dựng tích hợp của 3T Office";
  }
  return "phần mềm văn phòng có sẵn trên máy";
}

const PRINT_JOB_POLL_INTERVAL_MS = 100;
const SCREEN_PRINT_READY_TIMEOUT_MS = 1000;
const SCREEN_PRINT_READY_POLL_INTERVAL_MS = 16;

const waitForPrintJob = async (engine, initialResult, { onProgress, isCancelled } = {}) => {
  let result = initialResult;
  const jobId = String(result?.jobId || "").trim();
  if (!jobId || ["ok", "error", "cancelled"].includes(result?.status)) return result;
  if (typeof engine?.getPrintJobStatus !== "function") {
    throw new Error("Cầu nối in chưa hỗ trợ theo dõi tiến độ tác vụ bất đồng bộ.");
  }
  while (true) {
    if (isCancelled?.()) return { status: "cancelled", jobId };
    const progress = Math.max(0, Math.min(100, Number(result?.progress) || 0));
    onProgress?.(progress, result?.message || "");
    await new Promise((resolve) => setTimeout(resolve, PRINT_JOB_POLL_INTERVAL_MS));
    if (isCancelled?.()) return { status: "cancelled", jobId };
    result = await engine.getPrintJobStatus(jobId);
    if (["ok", "error", "cancelled"].includes(result?.status)) return result;
  }
};

/**
 * Sheet/Slides may finish restoring their in-memory source one or more ticks
 * after the print dialog has started. Keep checking the screen renderer for a
 * short, bounded window so a transiently empty print-only DOM does not lock
 * this dialog onto the native PDF fallback.
 */
export async function waitForScreenPrintReady(getSource, {
  maxWaitMs = SCREEN_PRINT_READY_TIMEOUT_MS,
  pollIntervalMs = SCREEN_PRINT_READY_POLL_INTERVAL_MS,
} = {}) {
  if (typeof getSource !== "function") return null;
  const timeout = Math.max(0, Number(maxWaitMs) || 0);
  const interval = Math.max(0, Number(pollIntervalMs) || 0);
  const deadline = Date.now() + timeout;
  while (true) {
    let source = null;
    try {
      source = getSource();
    } catch {
      // A source can be transiently incomplete during document recovery.
    }
    if (source) return source;
    if (Date.now() >= deadline) return null;
    await new Promise((resolve) => setTimeout(resolve, Math.min(interval, Math.max(0, deadline - Date.now()))));
  }
}

export async function preparePrintSource({ useOffice, getScreenSource, maxWaitMs, prepareOffice }) {
  const screenSource = useOffice ? null : await waitForScreenPrintReady(getScreenSource, { maxWaitMs });
  if (screenSource) return { screenSource, prepared: null };
  return { screenSource: null, prepared: await prepareOffice() };
}

export function startPrintDialogLoading({ preparePreview, loadOffice, loadPrinters }) {
  const preview = preparePreview(false);
  Promise.resolve().then(loadOffice);
  Promise.resolve().then(loadPrinters);
  return preview;
}

/** Open the shared, document-backed print dialog. The engine is supplied by an adapter. */
export async function openPrintDialog({
  appKind,
  content,
  documentName = "Tài liệu",
  sourcePath = null,
  pageSetupLabel = "",
  currentPage = 1,
  selectionRanges = [],
  screenPrint = null,
  engine
} = {}) {
  if (typeof document === "undefined") return false;
  captureEditorFocus();
  await ensurePrintStyles();

  const safeCurrentPage = Math.max(1, Number.isInteger(Number(currentPage)) ? Number(currentPage) : 1);
  const printableSelectionRanges = Array.isArray(selectionRanges)
    ? selectionRanges.map((range) => String(range || "").trim()).filter(Boolean)
    : [];
  const fileName = String(documentName || "").split(/[\\/]/).filter(Boolean).pop() || "";
  const safeDocumentName = /^(?:TaiLieu|BangTinh|TrinhChieu)$/i.test(fileName) ? t("printDialog.untitled", "Tài liệu chưa đặt tên") : fileName || t("printDialog.untitled", "Tài liệu chưa đặt tên");
  const state = {
    rangeMode: "all",
    currentDocumentPage: safeCurrentPage,
    currentPreviewPage: safeCurrentPage,
    totalPages: 1,
    rangeInput: "",
    sheetScope: "active",
    preparedSheetScope: "active",
    slidesPrintMode: "slides",
    slidesPerPage: 3,
    sessionId: "",
    printers: [],
    printersLoaded: false,
    printerError: "",
    officeTouched: false,
    printing: false,
    preparing: false,
    officeAvailable: false,
    preferredEngine: "LibreOffice",
    engineUsed: "LibreOffice",
    screenPrintActive: null,
    prepareRevision: 0,
    closed: false
  };
  const overlay = document.createElement("div");
  overlay.className = "vno-print-dialog-overlay";
  overlay.innerHTML = `
    <section class="vno-print-dialog" role="dialog" aria-modal="true" aria-labelledby="vno-print-title" tabindex="-1">
      <header class="vno-print-dialog-header">
        <div><h2 id="vno-print-title">${t("printDialog.title", "In tài liệu")}</h2><p>${escapeHtml(safeDocumentName)}</p></div>
        <button class="vno-print-close" type="button" aria-label="Đóng hộp thoại in" title="Đóng (Esc)">×</button>
      </header>
      <div class="vno-print-dialog-body">
        <form class="vno-print-options" novalidate>
          <div class="vno-print-options-content">
          <label for="vno-print-printer">Máy in</label>
          <select id="vno-print-printer" name="printer" aria-describedby="vno-print-printer-help" disabled>
            <option value="">Đang tải danh sách máy in…</option>
          </select>
          <span id="vno-print-printer-help" class="vno-print-muted">Máy in mặc định được chọn sẵn.</span>

          <label for="vno-print-copies">Số bản</label>
          <input id="vno-print-copies" name="copies" type="number" min="1" max="999" value="1" inputmode="numeric">

          <div class="vno-print-engine-options">
            <label class="vno-print-office-option" hidden><input id="vno-print-use-office" type="checkbox" disabled> <span>Dùng phần mềm văn phòng có sẵn trên máy để in (chính xác nhất)</span></label>
            <p class="vno-print-engine-used" role="status" aria-live="polite">Bộ dựng trang in: đang kiểm tra…</p>
          </div>

          <fieldset class="vno-print-sheet-scope" data-print-scope${appKind === "sheet" ? "" : " hidden"}>
            <legend>${t("printDialog.sheetScopeLegend", "Phạm vi sổ làm việc")}</legend>
            <label><input type="radio" name="sheetScope" value="active" checked> <span>${t("printDialog.sheetActive", "In trang tính hiện hoạt")}</span></label>
            <label><input type="radio" name="sheetScope" value="workbook"> <span>${t("printDialog.sheetWorkbook", "In toàn bộ sổ làm việc")}</span></label>
            <label><input type="radio" name="sheetScope" value="selection"${printableSelectionRanges.length ? "" : " disabled"}> <span>${t("printDialog.sheetSelection", "In vùng chọn")}</span></label>
            <span class="vno-print-muted vno-print-selection-help"${printableSelectionRanges.length ? " hidden" : ""}>${t("printDialog.sheetSelectionHelp", "Hãy bôi đen vùng ô cần in trước khi mở hộp thoại.")}</span>
          </fieldset>

          ${appKind === "writer" ? `
          <fieldset class="vno-print-sheet-scope" data-print-scope>
            <legend>${t("printDialog.writerScopeLegend", "Phạm vi in")}</legend>
            <label><input type="radio" name="documentScope" value="all" checked> <span>${t("printDialog.writerScopeAll", "Tất cả tài liệu")}</span></label>
            <label><input type="radio" name="documentScope" value="current"> <span>${t("printDialog.writerScopeCurrent", "Trang hiện tại")}</span></label>
            <label><input type="radio" name="documentScope" value="selection" disabled> <span>${t("printDialog.writerScopeSelection", "Vùng chọn (văn bản đang bôi đen)")}</span></label>
            <span class="vno-print-muted vno-print-selection-help">${t("printDialog.writerScopeSelectionHelp", "Hãy bôi đen văn bản cần in trước khi mở hộp thoại.")}</span>
          </fieldset>` : ""}

          ${appKind === "slides" ? `
          <fieldset class="vno-print-sheet-scope" data-print-scope>
            <legend>${t("printDialog.slidesScopeLegend", "Phạm vi slide")}</legend>
            <label><input type="radio" name="documentScope" value="all" checked> <span>${t("printDialog.slidesScopeAll", "In tất cả slide")}</span></label>
            <label><input type="radio" name="documentScope" value="current"> <span>${t("printDialog.slidesScopeCurrent", "Slide hiện tại")}</span></label>
            <label><input type="radio" name="documentScope" value="selection" disabled> <span>${t("printDialog.slidesScopeSelection", "Slide đã chọn")}</span></label>
            <label><input type="radio" name="documentScope" value="hidden" disabled> <span>${t("printDialog.slidesScopeHidden", "Slide ẩn")}</span></label>
            <span class="vno-print-muted vno-print-selection-help">${t("printDialog.slidesScopeSelectionHelp", "Chưa thể in riêng slide đã chọn hoặc slide ẩn trong hộp thoại này.")}</span>
          </fieldset>` : ""}

          ${appKind === "slides" ? `
          <fieldset class="vno-print-slides-layout">
            <legend>${t("slidesDialogs.printModeLegend", "Bố trí trang chiếu")}</legend>
            <label><input type="radio" name="slidesPrintMode" value="slides" checked> <span>${t("slidesDialogs.printModeSlides", "Trang chiếu")}</span></label>
            <label><input type="radio" name="slidesPrintMode" value="handout"> <span>${t("slidesDialogs.printModeHandout", "Bản phát tay")}</span></label>
            <label><input type="radio" name="slidesPrintMode" value="notes"> <span>${t("slidesDialogs.printModeNotes", "Trang ghi chú")}</span></label>
            <label class="vno-print-slides-per-page-label" hidden>${t("slidesDialogs.printSlidesPerPage", "Số trang chiếu mỗi tờ")}
              <select name="slidesPerPage" aria-label="${t("slidesDialogs.printSlidesPerPage", "Số trang chiếu mỗi tờ")}">
                <option value="3">3</option><option value="6">6</option><option value="9">9</option>
              </select>
            </label>
          </fieldset>` : ""}

          <fieldset class="vno-print-range">
            <legend>${t("printDialog.pageRangeLegend", "Phạm vi trang")}</legend>
            <label><input type="radio" name="rangeMode" value="all" checked> <span>${t("printDialog.allPages", "Tất cả ({count} trang)").replace("{count}", String(state.totalPages))}</span></label>
            <label><input type="radio" name="rangeMode" value="current"> <span>${t("printDialog.currentPage", "Trang hiện tại ({page})").replace("{page}", String(state.currentDocumentPage))}</span></label>
            <label><input type="radio" name="rangeMode" value="custom"> <span>${t("printDialog.customPages", "Trang từ–đến")}</span></label>
            <input id="vno-print-range-input" name="pageRange" type="text" autocomplete="off" placeholder="${t("printDialog.rangePlaceholder", "Ví dụ: 1-3,5")}" aria-label="${t("printDialog.rangeLabel", "Nhập trang cần in")}" disabled>
            <span class="vno-print-muted">${t("printDialog.rangeHelp", "Dùng dấu phẩy để chọn nhiều khoảng, ví dụ 1-3,5.")}</span>
          </fieldset>

          <div class="vno-print-page-setup" aria-label="Thiết lập trang">${escapeHtml(pageSetupLabel || "Thiết lập trang theo tài liệu")}</div>
          <p class="vno-print-dialog-status" role="status" aria-live="polite">Đang tạo bản xem trước từ tài liệu…</p>
          </div>
          <div class="vno-print-dialog-actions">
            <button class="vno-print-cancel" type="button">Hủy</button>
            <button class="vno-print-submit" type="submit" disabled>In</button>
          </div>
        </form>
        <section class="vno-print-preview" aria-label="Xem trước các trang in">
          <div class="vno-print-preview-toolbar">
            <button type="button" class="vno-print-prev" aria-label="Trang trước" disabled>◀</button>
            <label>Trang <input class="vno-print-preview-page" type="number" min="1" value="1" aria-label="Số trang xem trước"> / <span class="vno-print-total">1</span></label>
            <button type="button" class="vno-print-next" aria-label="Trang sau" disabled>▶</button>
          </div>
          <div class="vno-print-preview-stage"><div class="vno-print-preview-loading">Đang dựng trang thật từ bộ máy tài liệu…</div></div>
        </section>
      </div>
    </section>`;
  document.body.appendChild(overlay);

  const dialog = overlay.querySelector(".vno-print-dialog");
  const form = overlay.querySelector(".vno-print-options");
  const printerSelect = overlay.querySelector("#vno-print-printer");
  const copiesInput = overlay.querySelector("#vno-print-copies");
  const rangeInput = overlay.querySelector("#vno-print-range-input");
  const status = overlay.querySelector(".vno-print-dialog-status");
  const submit = overlay.querySelector(".vno-print-submit");
  const previewPage = overlay.querySelector(".vno-print-preview-page");
  const previewTotal = overlay.querySelector(".vno-print-total");
  const previewStage = overlay.querySelector(".vno-print-preview-stage");
  const prevButton = overlay.querySelector(".vno-print-prev");
  const nextButton = overlay.querySelector(".vno-print-next");
  const officeOption = overlay.querySelector("#vno-print-use-office");
  const sheetScopeInputs = [...overlay.querySelectorAll("input[name='sheetScope']")];
  const slidesPrintModeInputs = [...overlay.querySelectorAll("input[name='slidesPrintMode']")];
  const slidesPerPageSelect = overlay.querySelector("select[name='slidesPerPage']");
  const slidesPerPageLabel = overlay.querySelector(".vno-print-slides-per-page-label");
  const officeOptionLabel = officeOption.parentElement.querySelector("span");
  const engineUsedLabel = overlay.querySelector(".vno-print-engine-used");
  const documentScopeInputs = [...overlay.querySelectorAll("input[name='documentScope']")];
  const rangeModeInputs = [...overlay.querySelectorAll("input[name='rangeMode']")];

  const screenPrintForCurrentOptions = () => {
    if (appKind === "sheet" && state.sheetScope !== "active") return null;
    if (appKind === "slides" && state.slidesPrintMode !== "slides") return null;
    const source = typeof screenPrint === "function" ? screenPrint() : screenPrint;
    if (!source?.container || !source?.pageSelector) return null;
    const pageCount = Number(source.pageCount ?? source.result?.totalPages)
      || source.container.querySelectorAll?.(source.pageSelector)?.length
      || 0;
    if (!pageCount || !source.container.querySelectorAll?.(source.pageSelector)?.length) return null;
    return { ...source, pageCount };
  };

  const screenPrintCanBecomeReady = appKind === "sheet"
    ? () => state.sheetScope === "active"
    : appKind === "slides"
      ? () => state.slidesPrintMode === "slides"
      : () => false;

  const screenPrintPages = (source) => source?.container?.querySelectorAll?.(source.pageSelector) || [];

  const cloneScreenPrintPage = (source, page) => {
    const pages = screenPrintPages(source);
    const original = pages[page - 1];
    if (!original) return null;
    if (typeof original.cloneNode === "function") return original.cloneNode(true);
    const fallback = document.createElement("div");
    fallback.innerHTML = original.outerHTML || original.innerHTML || "";
    return fallback.children?.[0] || fallback;
  };

  const printScreenDom = async (source, pagesToPrint) => {
    const pages = [...screenPrintPages(source)];
    if (!pages.length || typeof window === "undefined" || typeof window.print !== "function") return false;
    const selected = new Set(pagesToPrint || pages.map((_, index) => index + 1));
    const previousDisplay = pages.map((page) => page.style?.display || "");
    const root = document.documentElement;
    const previousMarker = root?.dataset?.vnoScreenPrint;
    if (root?.dataset) root.dataset.vnoScreenPrint = "1";
    pages.forEach((page, index) => {
      if (page.style) page.style.display = selected.has(index + 1) ? "" : "none";
    });
    try {
      window.print();
      return true;
    } finally {
      pages.forEach((page, index) => { if (page.style) page.style.display = previousDisplay[index]; });
      if (root?.dataset) {
        if (previousMarker === undefined) delete root.dataset.vnoScreenPrint;
        else root.dataset.vnoScreenPrint = previousMarker;
      }
    }
  };

  const close = async () => {
    if (state.closed) return;
    state.closed = true;
    overlay.remove();
    restoreEditorFocus();
    if (state.sessionId && engine?.cancelPrintDocument) {
      try { await engine.cancelPrintDocument(state.sessionId); } catch { /* temporary files expire with the app */ }
    }
  };
  overlay.querySelector(".vno-print-close").addEventListener("click", close);
  overlay.querySelector(".vno-print-cancel").addEventListener("click", close);
  overlay.addEventListener("click", (event) => { if (event.target === overlay) close(); });
  dialog.addEventListener("keydown", (event) => {
    if (event.key === "Escape") {
      event.preventDefault();
      close();
      return;
    }
    if (event.key !== "Tab") return;
    const focusable = [...dialog.querySelectorAll("button:not(:disabled), input:not(:disabled), select:not(:disabled)")]
      .filter((element) => element.offsetParent !== null);
    if (!focusable.length) return;
    const first = focusable[0];
    const last = focusable[focusable.length - 1];
    if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus(); }
    else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
  });

  const updatePreviewControls = () => {
    previewPage.value = String(state.currentPreviewPage);
    previewPage.max = String(state.totalPages);
    previewTotal.textContent = String(state.totalPages);
    prevButton.disabled = state.currentPreviewPage <= 1;
    nextButton.disabled = state.currentPreviewPage >= state.totalPages;
    overlay.querySelectorAll("input[name='rangeMode']").forEach((radio) => {
      const label = radio.parentElement.querySelector("span");
      if (radio.value === "all" && label) label.textContent = t("printDialog.allPages", "Tất cả ({count} trang)").replace("{count}", String(state.totalPages));
      if (radio.value === "current" && label) label.textContent = t("printDialog.currentPage", "Trang hiện tại ({page})").replace("{page}", String(state.currentDocumentPage));
    });
  };

  const showPreviewPage = async (pageNumber) => {
    const page = Math.max(1, Math.min(state.totalPages, Number(pageNumber) || 1));
    state.currentPreviewPage = page;
    updatePreviewControls();
    previewStage.innerHTML = `<div class="vno-print-preview-loading">Đang tải trang ${page}…</div>`;
    const screenSource = state.screenPrintActive;
    if (screenSource) {
      const renderedPage = cloneScreenPrintPage(screenSource, page);
      if (renderedPage) {
        renderedPage.classList?.add("vno-print-screen-preview-page");
        previewStage.replaceChildren(renderedPage);
        return;
      }
    }
    try {
      const result = await waitForPrintJob(engine, await engine.getPrintPreviewPage(state.sessionId, page), {
        onProgress: (progress) => {
          if (!state.closed && state.currentPreviewPage === page) status.textContent = `Đang dựng… ${progress}%`;
        },
        isCancelled: () => state.closed || state.currentPreviewPage !== page,
      });
      if (state.closed || state.currentPreviewPage !== page) return;
      if (result?.status !== "ok" || !result.dataUrl) throw new Error(result?.message || "Không tải được ảnh trang in.");
      const image = document.createElement("img");
      image.className = "vno-print-preview-image";
      image.alt = `Bản xem trước trang ${page} trên ${state.totalPages}`;
      image.src = result.dataUrl;
      previewStage.replaceChildren(image);
    } catch (error) {
      if (state.closed || state.currentPreviewPage !== page) return;
      previewStage.innerHTML = `<p class="vno-print-preview-error">${escapeHtml(getPrintErrorMessage(error))}</p>`;
    }
  };

  const validateOptions = () => {
    if (state.closed || state.printing || state.preparing) {
      submit.disabled = true;
      return;
    }
    const copies = Number(copiesInput.value);
    try {
      if (!state.printersLoaded) throw new Error("Đang tải danh sách máy in…");
      if (state.printerError) throw new Error(state.printerError);
      selectedPages(state);
      if (!printerSelect.value) throw new Error("Hãy chọn một máy in trong danh sách.");
      if (!Number.isInteger(copies) || copies < 1 || copies > 999) throw new Error("Số bản phải từ 1 đến 999.");
      if (!state.sessionId && !state.screenPrintActive) throw new Error("Chưa tạo được bản xem trước để in.");
      status.textContent = "Sẵn sàng in.";
      status.classList.remove("is-error");
      submit.disabled = false;
    } catch (error) {
      status.textContent = error.message;
      status.classList.add("is-error");
      submit.disabled = true;
    }
  };

  const preparePreview = async (useOffice, previousSession = "") => {
    const revision = ++state.prepareRevision;
    state.preparing = true;
    officeOption.disabled = true;
    sheetScopeInputs.forEach((input) => { input.disabled = true; });
    submit.disabled = true;
    status.classList.remove("is-error", "is-success");
    status.textContent = "Đang tạo lại bản xem trước…";
    previewStage.innerHTML = '<div class="vno-print-preview-loading">Đang tạo bản xem trước…</div>';
    try {
      const { screenSource, prepared } = await preparePrintSource({
        useOffice,
        getScreenSource: screenPrintForCurrentOptions,
        maxWaitMs: screenPrintCanBecomeReady() ? SCREEN_PRINT_READY_TIMEOUT_MS : 0,
        prepareOffice: async () => {
          if (state.closed || revision !== state.prepareRevision) return null;
          return await waitForPrintJob(engine, await engine.preparePrintDocument(
            appKind,
            content,
            documentName,
            sourcePath,
            Boolean(useOffice) && !(appKind === "slides" && state.slidesPrintMode !== "slides"),
            appKind === "sheet" ? {
              sheetScope: state.sheetScope,
              selectionRanges: printableSelectionRanges,
            } : appKind === "slides" ? {
              slidesPrintMode: state.slidesPrintMode,
              slidesPerPage: state.slidesPerPage,
            } : null,
          ), {
            onProgress: (progress) => {
              if (!state.closed && revision === state.prepareRevision) status.textContent = `Đang dựng… ${progress}%`;
            },
            isCancelled: () => state.closed || revision !== state.prepareRevision,
          });
        },
      });
      if (state.closed || revision !== state.prepareRevision) {
        if (prepared?.sessionId) await engine.cancelPrintDocument?.(prepared.sessionId);
        return false;
      }
      if (!screenSource && prepared?.status !== "ok") throw new Error(prepared?.message || "Không tạo được bản xem trước.");
      state.sessionId = prepared?.sessionId || "";
      state.screenPrintActive = screenSource;
      const screenPageCount = Number(state.screenPrintActive?.pageCount) || 0;
      state.totalPages = Math.max(1, screenPageCount || Number(prepared?.pageCount) || 1);
      state.engineUsed = String(prepared?.engine || "LibreOffice");
      state.useOfficeSelected = Boolean(useOffice);
      state.preparedSheetScope = state.sheetScope;
      state.currentDocumentPage = Math.min(state.currentDocumentPage, state.totalPages);
      state.currentPreviewPage = Math.min(state.currentPreviewPage, state.totalPages);
      engineUsedLabel.textContent = state.screenPrintActive
        ? "Bộ dựng trang in: renderer màn hình (bản xem trước = bản in)"
        : `Bộ dựng trang in: ${engineDisplayName(state.engineUsed)}`;
      updatePreviewControls();
      state.preparing = false;
      officeOption.disabled = !state.officeAvailable;
      sheetScopeInputs.forEach((input) => {
        input.disabled = input.value === "selection" && !printableSelectionRanges.length;
      });
      validateOptions();
      await showPreviewPage(state.currentPreviewPage);
      if (previousSession && previousSession !== state.sessionId) {
        try { await engine.cancelPrintDocument?.(previousSession); } catch { /* old preview expires with the app */ }
      }
      return true;
    } catch (error) {
      if (state.closed || revision !== state.prepareRevision) return false;
      state.preparing = false;
      officeOption.checked = Boolean(state.useOfficeSelected);
      state.sheetScope = state.preparedSheetScope;
      sheetScopeInputs.forEach((input) => {
        input.checked = input.value === state.sheetScope;
        input.disabled = input.value === "selection" && !printableSelectionRanges.length;
      });
      officeOption.disabled = !state.officeAvailable;
      status.textContent = getPrintErrorMessage(error);
      status.classList.add("is-error");
      previewStage.innerHTML = `<p class="vno-print-preview-error">${escapeHtml(getPrintErrorMessage(error))}</p>`;
      validateOptions();
      return false;
    }
  };

  prevButton.addEventListener("click", () => showPreviewPage(state.currentPreviewPage - 1));
  nextButton.addEventListener("click", () => showPreviewPage(state.currentPreviewPage + 1));
  previewPage.addEventListener("change", () => showPreviewPage(previewPage.value));
  rangeModeInputs.forEach((radio) => radio.addEventListener("change", () => {
    state.rangeMode = radio.value;
    rangeInput.disabled = state.rangeMode !== "custom";
    if (state.rangeMode === "all" || state.rangeMode === "current") {
      documentScopeInputs.forEach((input) => { input.checked = input.value === state.rangeMode; });
    }
    if (state.rangeMode === "custom") rangeInput.focus();
    validateOptions();
  }));
  documentScopeInputs.forEach((radio) => radio.addEventListener("change", () => {
    if (!radio.checked || !["all", "current"].includes(radio.value)) return;
    state.rangeMode = radio.value;
    rangeModeInputs.forEach((input) => { input.checked = input.value === state.rangeMode; });
    rangeInput.disabled = true;
    validateOptions();
  }));
  sheetScopeInputs.forEach((radio) => radio.addEventListener("change", async () => {
    if (appKind !== "sheet" || state.preparing || !radio.checked) return;
    const previousSession = state.sessionId;
    state.sheetScope = radio.value;
    await preparePreview(officeOption.checked, previousSession);
  }));
  slidesPrintModeInputs.forEach((radio) => radio.addEventListener("change", async () => {
    if (appKind !== "slides" || state.preparing || !radio.checked) return;
    state.slidesPrintMode = radio.value;
    slidesPerPageLabel.hidden = state.slidesPrintMode !== "handout";
    await preparePreview(officeOption.checked, state.sessionId);
  }));
  slidesPerPageSelect?.addEventListener("change", async () => {
    if (state.preparing) return;
    state.slidesPerPage = Number(slidesPerPageSelect.value);
    await preparePreview(officeOption.checked, state.sessionId);
  });
  rangeInput.addEventListener("input", () => { state.rangeInput = rangeInput.value; validateOptions(); });
  copiesInput.addEventListener("input", validateOptions);
  printerSelect.addEventListener("change", validateOptions);
  officeOption.addEventListener("change", async () => {
    if (!state.officeAvailable || state.preparing) return;
    state.officeTouched = true;
    writeOfficePreference(officeOption.checked);
    const previousSession = state.sessionId;
    await preparePreview(officeOption.checked, previousSession);
  });

  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    if (state.printing || submit.disabled) return;
    let range;
    try { range = selectedPages(state); }
    catch (error) { status.textContent = error.message; status.classList.add("is-error"); return; }
    state.printing = true;
    submit.disabled = true;
      printerSelect.disabled = true;
      copiesInput.disabled = true;
      rangeInput.disabled = true;
    status.classList.remove("is-error", "is-success");
    status.textContent = "Đang gửi tài liệu đến máy in…";
    submit.textContent = "Đang in…";
    try {
      const screenPrinted = state.screenPrintActive
        ? await printScreenDom(state.screenPrintActive, range.pages)
        : false;
      if (!screenPrinted && !state.sessionId) throw new Error("Không thể mở hộp thoại in màn hình.");
      const result = screenPrinted ? { status: "ok" } : await engine.printDocument(state.sessionId, {
          printer: printerSelect.value,
          copies: Number(copiesInput.value),
          pageRange: range.pageRange
        });
      if (result?.status === "cancelled") {
        status.textContent = "Đã hủy thao tác lưu PDF.";
        state.printing = false;
        printerSelect.disabled = false;
        copiesInput.disabled = false;
        rangeInput.disabled = state.rangeMode !== "custom";
        submit.textContent = "In";
        submit.disabled = false;
        return;
      }
      if (result?.status !== "ok") throw new Error(result?.message || "Máy in không nhận được tài liệu.");
      status.textContent = result.path
        ? `Đã tạo PDF: ${result.path}`
        : (screenPrinted ? "Đã mở hộp thoại in của hệ điều hành với đúng bản xem trước." : "Đã gửi tài liệu đến hàng đợi máy in.");
      status.classList.add("is-success");
      submit.textContent = "In lại";
      state.printing = false;
      submit.disabled = false;
      printerSelect.disabled = false;
      copiesInput.disabled = false;
      rangeInput.disabled = state.rangeMode !== "custom";
    } catch (error) {
      status.textContent = getPrintErrorMessage(error);
      status.classList.add("is-error");
      state.printing = false;
      printerSelect.disabled = false;
      copiesInput.disabled = false;
      rangeInput.disabled = state.rangeMode !== "custom";
      submit.textContent = "Thử in lại";
      submit.disabled = !printerSelect.value;
    }
  });

  dialog.focus();
  overlay.querySelector(".vno-print-close").focus();
  try {
    if (!engine?.preparePrintDocument || !engine?.getInstalledPrinters) {
      throw new Error("Dịch vụ in chỉ hoạt động trong 3T Office bản cài trên máy.");
    }
    let initialPreview;
    return await startPrintDialogLoading({
      preparePreview: (useOffice) => (initialPreview = preparePreview(useOffice)),
      loadOffice: async () => {
        try {
          const engineStatus = await engine.getPrintEngineStatus?.(appKind);
          if (state.closed) return;
          state.officeAvailable = engineStatus?.status === "ok" && Boolean(engineStatus.officeAvailable);
          state.preferredEngine = String(engineStatus?.preferredEngine || "LibreOffice");
          officeOption.parentElement.hidden = !state.officeAvailable;
          officeOptionLabel.textContent = "Dùng phần mềm văn phòng có sẵn trên máy để in (chính xác nhất)";
          if (state.officeAvailable && readOfficePreference()) {
            await initialPreview;
            if (state.closed || state.officeTouched || state.preparing || state.printing) return;
            officeOption.checked = true;
            await preparePreview(true, state.sessionId);
          } else {
            officeOption.disabled = !state.officeAvailable || state.preparing;
          }
        } catch { /* Office detection failure leaves the screen preview available. */ }
      },
      loadPrinters: async () => {
        try {
          const printerResult = await engine.getInstalledPrinters();
          if (state.closed) return;
          if (printerResult?.status !== "ok") throw new Error(printerResult?.message || "Không đọc được danh sách máy in Windows.");
          state.printers = Array.isArray(printerResult.printers) ? printerResult.printers : [];
          printerSelect.replaceChildren();
          if (!state.printers.length) {
            printerSelect.add(new Option("Không tìm thấy máy in", ""));
          } else {
            for (const printer of state.printers) printerSelect.add(new Option(
              printer.name.replace(/Microsoft Print to PDF/gi, "In ra PDF").replace(/Microsoft XPS Document Writer/gi, "In ra XPS"),
              printer.name
            ));
            printerSelect.value = chooseDefaultPrinter(state.printers);
            printerSelect.disabled = false;
          }
        } catch (error) {
          if (state.closed) return;
          state.printerError = getPrintErrorMessage(error);
        }
        state.printersLoaded = true;
        validateOptions();
      },
    });
  } catch (error) {
    status.textContent = getPrintErrorMessage(error);
    status.classList.add("is-error");
    previewStage.innerHTML = `<p class="vno-print-preview-error">${escapeHtml(getPrintErrorMessage(error))}</p>`;
    submit.disabled = true;
    return false;
  }
}
