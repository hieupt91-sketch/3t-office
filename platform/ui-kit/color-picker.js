/**
 * 3T Office UI Kit — Shared Split Color Picker & Palette Popover
 * Hỗ trợ nút tách đôi (bấm chính áp màu hiện tại, bấm mũi tên mở bảng màu chủ đề,
 * màu chuẩn, tự động và hộp thoại màu tùy chỉnh hex).
 */

import { ICONS } from "./icons.js";
import { t } from "../i18n/i18n.js";
import { globalCommandBus } from "../commands/command-bus.js";
import { activateExclusivePanel, deactivateExclusivePanel } from "./exclusive-panels.js";
import { setKeyboardRibbonInvoker, clearKeyboardRibbonInvoker } from "../shell/focus-manager.js";

const COLOR_PICKER_PANEL_ID = "vno-color-picker";

export const DEFAULT_OFFICE_THEME_COLORS = {
  lt1: "FFFFFF",
  dk1: "000000",
  lt2: "E7E6E6",
  dk2: "44546A",
  accent1: "4472C4",
  accent2: "ED7D31",
  accent3: "A5A5A5",
  accent4: "FFC000",
  accent5: "5B9BD5",
  accent6: "70AD47"
};

export const STANDARD_PALETTE_COLORS = [
  { hex: "#C00000", key: "colorPicker.colorNames.darkRed", fallback: "Đỏ sẫm" },
  { hex: "#FF0000", key: "colorPicker.colorNames.red", fallback: "Đỏ" },
  { hex: "#FFC000", key: "colorPicker.colorNames.orange", fallback: "Cam" },
  { hex: "#FFFF00", key: "colorPicker.colorNames.yellow", fallback: "Vàng" },
  { hex: "#92D050", key: "colorPicker.colorNames.lightGreen", fallback: "Xanh lá nhạt" },
  { hex: "#00B050", key: "colorPicker.colorNames.green", fallback: "Xanh lá" },
  { hex: "#00B0F0", key: "colorPicker.colorNames.lightBlue", fallback: "Xanh da trời" },
  { hex: "#0070C0", key: "colorPicker.colorNames.blue", fallback: "Xanh dương" },
  { hex: "#002060", key: "colorPicker.colorNames.darkBlue", fallback: "Xanh dương đậm" },
  { hex: "#7030A0", key: "colorPicker.colorNames.purple", fallback: "Tím" }
];

/**
 * 15 màu tô sáng (Highlight) chuẩn Microsoft Word trong popover 5x3 (giá trị OOXML w:highlight cố định).
 */
export const WORD_HIGHLIGHT_COLORS = [
  { name: "yellow", hex: "#FFFF00", key: "colorPicker.highlightColors.yellow", fallback: "Vàng" },
  { name: "green", hex: "#00FF00", key: "colorPicker.highlightColors.green", fallback: "Xanh lá sáng" },
  { name: "cyan", hex: "#00FFFF", key: "colorPicker.highlightColors.cyan", fallback: "Ngọc lam" },
  { name: "magenta", hex: "#FF00FF", key: "colorPicker.highlightColors.magenta", fallback: "Hồng tươi" },
  { name: "blue", hex: "#0000FF", key: "colorPicker.highlightColors.blue", fallback: "Xanh dương" },
  { name: "red", hex: "#FF0000", key: "colorPicker.highlightColors.red", fallback: "Đỏ" },
  { name: "darkBlue", hex: "#000080", key: "colorPicker.highlightColors.darkBlue", fallback: "Xanh dương đậm" },
  { name: "darkCyan", hex: "#008080", key: "colorPicker.highlightColors.darkCyan", fallback: "Xanh cổ vịt" },
  { name: "darkGreen", hex: "#008000", key: "colorPicker.highlightColors.darkGreen", fallback: "Xanh lá đậm" },
  { name: "darkMagenta", hex: "#800080", key: "colorPicker.highlightColors.darkMagenta", fallback: "Tím" },
  { name: "darkRed", hex: "#800000", key: "colorPicker.highlightColors.darkRed", fallback: "Đỏ sẫm" },
  { name: "darkYellow", hex: "#808000", key: "colorPicker.highlightColors.darkYellow", fallback: "Vàng sẫm" },
  { name: "darkGray", hex: "#808080", key: "colorPicker.highlightColors.darkGray", fallback: "Xám 50%" },
  { name: "lightGray", hex: "#C0C0C0", key: "colorPicker.highlightColors.lightGray", fallback: "Xám 25%" },
  { name: "black", hex: "#000000", key: "colorPicker.highlightColors.black", fallback: "Đen" }
];

const WORD_HIGHLIGHT_ALL = [
  ...WORD_HIGHLIGHT_COLORS,
  { name: "white", hex: "#FFFFFF", key: "colorPicker.highlightColors.white", fallback: "Trắng" }
];
const HIGHLIGHT_BY_LOWER_NAME = new Map(WORD_HIGHLIGHT_ALL.map((item) => [item.name.toLowerCase(), item]));
const HIGHLIGHT_BY_HEX = new Map([
  ...WORD_HIGHLIGHT_ALL.map((item) => [item.hex, item]),
  ["#FFCD00", WORD_HIGHLIGHT_COLORS[0]]
]);

/**
 * Chuẩn hóa đối số màu tô sáng về { name, hex, isNone } theo danh sách w:highlight của Word.
 */
export function resolveWordHighlightColor(value, fallback = "yellow") {
  const raw = typeof value === "string" ? value.trim() : "";
  const lower = raw.toLowerCase();
  if (lower === "none" || lower === "transparent" || lower === "nocolor") {
    return { name: "none", hex: "transparent", isNone: true };
  }
  if (raw) {
    const byName = HIGHLIGHT_BY_LOWER_NAME.get(lower);
    if (byName) return { name: byName.name, hex: byName.hex, isNone: false };
    const hex = normalizeHexColor(raw);
    if (hex) {
      const byHex = HIGHLIGHT_BY_HEX.get(hex);
      if (byHex) return { name: byHex.name, hex: byHex.hex, isNone: false };
    }
  }
  if (fallback && fallback !== value) {
    return resolveWordHighlightColor(fallback, "yellow");
  }
  return { name: "yellow", hex: "#FFFF00", isNone: false };
}

const SHADE_FACTORS = [
  [0.8, -0.05, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8],
  [0.6, -0.15, 0.6, 0.6, 0.6, 0.6, 0.6, 0.6, 0.6, 0.6],
  [0.4, -0.25, 0.4, 0.4, 0.4, 0.4, 0.4, 0.4, 0.4, 0.4],
  [-0.1, -0.35, -0.1, -0.25, -0.25, -0.25, -0.25, -0.25, -0.25, -0.25],
  [-0.25, -0.5, -0.25, -0.5, -0.5, -0.5, -0.5, -0.5, -0.5, -0.5]
];

const recentColorsByCommand = new Map();
let activeColorPopoverCleanup = null;

function tr(key, fallback) {
  const value = t(key, fallback);
  return value && value !== key ? value : fallback;
}

function tintOrShade(hexStr, factor) {
  const clean = String(hexStr || "000000").replace("#", "");
  const r = parseInt(clean.slice(0, 2), 16) || 0;
  const g = parseInt(clean.slice(2, 4), 16) || 0;
  const b = parseInt(clean.slice(4, 6), 16) || 0;
  const adjust = (channel) => {
    if (factor > 0) return Math.round(channel + (255 - channel) * factor);
    return Math.round(channel * (1 + factor));
  };
  const toHex = (n) => Math.max(0, Math.min(255, n)).toString(16).padStart(2, "0").toUpperCase();
  return `#${toHex(adjust(r))}${toHex(adjust(g))}${toHex(adjust(b))}`;
}

/**
 * Sinh ma trận 6 hàng x 10 cột chuẩn bảng màu chủ đề (Office Theme Colors).
 */
export function getThemeColorMatrix(colors = DEFAULT_OFFICE_THEME_COLORS) {
  const palette = colors || DEFAULT_OFFICE_THEME_COLORS;
  const base10 = [
    palette.lt1 || "FFFFFF",
    palette.dk1 || "000000",
    palette.lt2 || "E7E6E6",
    palette.dk2 || "44546A",
    palette.accent1 || "4472C4",
    palette.accent2 || "ED7D31",
    palette.accent3 || "A5A5A5",
    palette.accent4 || "FFC000",
    palette.accent5 || "5B9BD5",
    palette.accent6 || "70AD47"
  ];
  const rows = [base10.map((hex) => `#${String(hex).replace("#", "").toUpperCase()}`)];
  for (let r = 0; r < SHADE_FACTORS.length; r++) {
    const row = [];
    for (let c = 0; c < 10; c++) {
      row.push(tintOrShade(base10[c], SHADE_FACTORS[r][c]));
    }
    rows.push(row);
  }
  return rows;
}

/**
 * Chuẩn hóa chuỗi màu (#RGB, #RRGGBB hoặc rgb(...)) sang #RRGGBB, hoặc trả về null nếu không hợp lệ.
 */
export function normalizeHexColor(value) {
  const text = String(value || "").trim();
  if (!text) return null;
  const shortMatch = text.match(/^#?([0-9a-fA-F]{3})$/);
  if (shortMatch) {
    const [r, g, b] = shortMatch[1].split("");
    return `#${r}${r}${g}${g}${b}${b}`.toUpperCase();
  }
  const fullMatch = text.match(/^#?([0-9a-fA-F]{6})$/);
  if (fullMatch) {
    return `#${fullMatch[1].toUpperCase()}`;
  }
  const rgbMatch = text.match(/^rgba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})(?:\s*,\s*[\d.]+)?\s*\)$/i);
  if (rgbMatch) {
    const toHex = (n) => Math.max(0, Math.min(255, Number(n))).toString(16).padStart(2, "0").toUpperCase();
    return `#${toHex(rgbMatch[1])}${toHex(rgbMatch[2])}${toHex(rgbMatch[3])}`;
  }
  return null;
}

/** Cập nhật thanh chỉ báo màu trên biểu tượng chữ A / bút tô. */
export function updateColorIconIndicator(containerEl, color) {
  if (!containerEl?.querySelector) return;
  const indicator = containerEl.querySelector('[data-color-indicator="true"], rect');
  if (!indicator) return;
  const lower = String(color || "").trim().toLowerCase();
  if (lower === "none" || lower === "transparent") {
    indicator.setAttribute("fill", "transparent");
    indicator.setAttribute("stroke", "#94A3B8");
    indicator.setAttribute("stroke-width", "1");
    return;
  }
  indicator.removeAttribute("stroke");
  indicator.removeAttribute("stroke-width");
  const namedHighlight = HIGHLIGHT_BY_LOWER_NAME.get(lower);
  const resolved = color === "auto"
    ? "#000000"
    : (namedHighlight?.hex || normalizeHexColor(color) || color || "#C01E17");
  indicator.setAttribute("fill", resolved);
}

function captureCurrentSelection() {
  if (typeof window === "undefined") return null;
  const selection = window.getSelection?.();
  if (!selection || !selection.rangeCount) return null;
  const range = selection.getRangeAt(0);
  if (typeof range?.cloneRange !== "function") return null;
  const container = range.commonAncestorContainer?.nodeType === 1
    ? range.commonAncestorContainer
    : range.commonAncestorContainer?.parentElement;
  if (container?.closest?.(".vno-ribbon, .vno-color-popover, .vno-dialog-overlay")) {
    return null;
  }
  return range.cloneRange();
}

function restoreSelection(savedRange) {
  if (!savedRange || typeof window === "undefined") return;
  if (savedRange.startContainer && savedRange.startContainer.isConnected === false) return;
  const selection = window.getSelection?.();
  if (!selection) return;
  selection.removeAllRanges?.();
  selection.addRange?.(savedRange);
}

function recordRecentColor(commandId, hex) {
  if (!commandId) return;
  const normalized = normalizeHexColor(hex);
  if (!normalized) return;
  const current = recentColorsByCommand.get(commandId) || [];
  const next = [normalized, ...current.filter((c) => c !== normalized)].slice(0, 10);
  recentColorsByCommand.set(commandId, next);
}

export function closeActiveColorPicker() {
  if (typeof activeColorPopoverCleanup === "function") {
    const cleanup = activeColorPopoverCleanup;
    activeColorPopoverCleanup = null;
    cleanup();
  }
  deactivateExclusivePanel(COLOR_PICKER_PANEL_ID);
}

/**
 * Hộp thoại chọn màu tùy chỉnh (hỗ trợ cả <input type="color"> và nhập mã Hex).
 */
export function showCustomColorDialog({
  initialColor = "#DC2626",
  title,
  savedRange = null,
  returnFocus = null,
  onApply
} = {}) {
  if (typeof document === "undefined" || !document.body) return null;
  const normalizedInitial = normalizeHexColor(initialColor) || "#DC2626";
  const previousFocused = returnFocus || document.activeElement;
  const dialogTitle = title || tr("colorPicker.customTitle", "Màu tùy chỉnh");

  document.getElementById("vno-custom-color-dialog-overlay")?.remove();
  const overlay = document.createElement("div");
  overlay.className = "vno-dialog-overlay";
  overlay.id = "vno-custom-color-dialog-overlay";
  overlay.innerHTML = `
    <section class="vno-dialog-box vno-custom-color-dialog" role="dialog" aria-modal="true" aria-labelledby="vno-custom-color-title" style="width:min(360px, calc(100vw - 32px));">
      <header class="vno-dialog-header">
        <strong id="vno-custom-color-title">${dialogTitle}</strong>
        <button type="button" class="vno-btn vno-btn-icon-only" data-action="close" aria-label="${tr("colorPicker.close", "Đóng")}">×</button>
      </header>
      <div class="vno-dialog-body vno-custom-color-body">
        <div class="vno-custom-color-row">
          <label class="vno-custom-color-field">
            <span>${tr("colorPicker.customPickLabel", "Chọn màu:")}</span>
            <input type="color" data-color-native value="${normalizedInitial.toLowerCase()}" aria-label="${tr("colorPicker.customPickLabel", "Chọn màu:")}">
          </label>
          <label class="vno-custom-color-field vno-custom-color-hex-field">
            <span>${tr("colorPicker.customHexLabel", "Mã màu Hex:")}</span>
            <input type="text" class="vno-dialog-input" data-color-hex value="${normalizedInitial}" maxlength="7" spellcheck="false" autocomplete="off" aria-label="${tr("colorPicker.customHexLabel", "Mã màu Hex:")}">
          </label>
          <div class="vno-custom-color-preview-wrap">
            <span>${tr("colorPicker.customPreview", "Xem trước")}</span>
            <div class="vno-custom-color-preview" data-color-preview style="background:${normalizedInitial};" aria-hidden="true"></div>
          </div>
        </div>
        <div class="vno-custom-color-error" data-color-error role="alert" aria-live="polite"></div>
      </div>
      <footer class="vno-dialog-footer">
        <button type="button" class="vno-btn" data-action="cancel">${tr("colorPicker.cancel", "Hủy")}</button>
        <button type="button" class="vno-btn vno-btn-primary" data-action="apply">${tr("colorPicker.apply", "Áp dụng")}</button>
      </footer>
    </section>
  `;
  document.body.appendChild(overlay);

  const box = overlay.querySelector(".vno-dialog-box");
  const nativeInput = overlay.querySelector("[data-color-native]");
  const hexInput = overlay.querySelector("[data-color-hex]");
  const preview = overlay.querySelector("[data-color-preview]");
  const errorEl = overlay.querySelector("[data-color-error]");
  const cancelBtn = overlay.querySelector('[data-action="cancel"]');
  const closeBtn = overlay.querySelector('[data-action="close"]');
  const applyBtn = overlay.querySelector('[data-action="apply"]');

  let closed = false;
  const close = (restore = true) => {
    if (closed) return;
    closed = true;
    document.removeEventListener("keydown", onKeyDown, true);
    overlay.remove();
    if (restore && previousFocused?.isConnected) previousFocused.focus?.();
  };

  const syncFromHex = (raw) => {
    const valid = normalizeHexColor(raw);
    if (!valid) return false;
    if (nativeInput) nativeInput.value = valid.toLowerCase();
    if (preview) preview.style.background = valid;
    if (errorEl) errorEl.textContent = "";
    return true;
  };

  nativeInput?.addEventListener("input", () => {
    const valid = normalizeHexColor(nativeInput.value);
    if (valid && hexInput) hexInput.value = valid;
    if (valid && preview) preview.style.background = valid;
    if (errorEl) errorEl.textContent = "";
  });

  hexInput?.addEventListener("input", () => {
    syncFromHex(hexInput.value);
  });

  const commit = () => {
    const valid = normalizeHexColor(hexInput?.value ?? nativeInput?.value);
    if (!valid) {
      if (errorEl) errorEl.textContent = tr("colorPicker.customInvalidHex", "Nhập mã màu hex hợp lệ (ví dụ #DC2626).");
      hexInput?.focus?.();
      return;
    }
    close(false);
    restoreSelection(savedRange);
    onApply?.(valid);
  };

  const onKeyDown = (event) => {
    if (!overlay.isConnected) return;
    if (event.key === "Escape") {
      event.preventDefault();
      event.stopPropagation();
      close(true);
      return;
    }
    if (event.key === "Enter") {
      const active = document.activeElement;
      if (active === cancelBtn || active === closeBtn) {
        event.preventDefault();
        close(true);
        return;
      }
      if (active !== nativeInput) {
        event.preventDefault();
        commit();
      }
      return;
    }
    if (event.key === "Tab") {
      const focusables = Array.from(box.querySelectorAll(
        'button:not([disabled]), input:not([disabled]):not([type="hidden"])'
      ));
      if (!focusables.length) return;
      const first = focusables[0];
      const last = focusables[focusables.length - 1];
      if (event.shiftKey && (document.activeElement === first || !box.contains(document.activeElement))) {
        event.preventDefault();
        last.focus?.();
      } else if (!event.shiftKey && (document.activeElement === last || !box.contains(document.activeElement))) {
        event.preventDefault();
        first.focus?.();
      }
    }
  };

  closeBtn?.addEventListener("click", () => close(true));
  cancelBtn?.addEventListener("click", () => close(true));
  applyBtn?.addEventListener("click", commit);
  overlay.addEventListener("click", (event) => {
    if (event.target === overlay) close(true);
  });
  document.addEventListener("keydown", onKeyDown, true);
  hexInput?.focus?.();
  hexInput?.select?.();
  return overlay;
}

/**
 * Mở popover bảng màu:
 * - mode = "default": Tự động, Màu chủ đề, Màu chuẩn, Màu vừa dùng, Màu khác...
 * - mode = "highlight" (hoặc fixedPalette + hideThemeColors + hideMoreColors): lưới màu cố định theo tên + Không tô màu (none).
 */
export function openColorPickerPopover({
  anchor,
  arrowButton,
  commandId,
  currentColor = "#DC2626",
  themeColors = DEFAULT_OFFICE_THEME_COLORS,
  recentColors,
  mode = "default",
  fixedPalette = null,
  hideThemeColors = false,
  hideMoreColors = false,
  hideAuto = false,
  columns,
  savedRange = null,
  onSelect,
  onClose
} = {}) {
  if (typeof document === "undefined" || !document.body) return null;

  closeActiveColorPicker();

  const isHighlightMode = mode === "highlight";
  const paletteItems = Array.isArray(fixedPalette)
    ? fixedPalette
    : (isHighlightMode ? WORD_HIGHLIGHT_COLORS : null);
  const useFixedOnly = Boolean(paletteItems);
  const showTheme = !useFixedOnly && !hideThemeColors;
  const showAuto = !useFixedOnly && !hideAuto;
  const showMore = !useFixedOnly && !hideMoreColors;
  const showNone = isHighlightMode || useFixedOnly;
  const gridCols = Number(columns) > 0 ? Number(columns) : (useFixedOnly ? 5 : 10);

  const capturedRange = savedRange || captureCurrentSelection();
  const normalizedCurrent = isHighlightMode
    ? resolveWordHighlightColor(currentColor, "yellow").name
    : (currentColor === "auto" ? "auto" : (normalizeHexColor(currentColor) || "#DC2626"));

  const popover = document.createElement("div");
  popover.className = `vno-ribbon-dropdown-menu vno-color-popover${useFixedOnly ? " vno-color-highlight-popover" : ""}`;
  popover.setAttribute("role", "dialog");
  popover.setAttribute("aria-modal", "false");
  popover.setAttribute("aria-label", tr("colorPicker.paletteLabel", "Bảng chọn màu"));
  popover.dataset.colorPickerPopover = commandId || "color";

  const makeSwatch = (value, hex, label, isSelected) =>
    `<button type="button" class="vno-color-swatch" data-color-swatch="${value}" role="gridcell" tabindex="-1" aria-label="${label}" aria-selected="${isSelected}" title="${label}" style="background:${hex};"></button>`;

  let contentHtml = "";
  if (useFixedOnly) {
    const fixedHtml = paletteItems
      .map((item) => {
        const val = item.name || item.value || item.hex;
        const label = item.key ? tr(item.key, item.fallback || val) : (item.fallback || val);
        const selected = isHighlightMode
          ? normalizedCurrent === val
          : (normalizeHexColor(normalizedCurrent) === normalizeHexColor(item.hex) || normalizedCurrent === val);
        return makeSwatch(val, item.hex, label, selected);
      })
      .join("");
    contentHtml += `
      <div class="vno-color-grid vno-color-highlight-grid" role="grid" aria-label="${tr("colorPicker.paletteLabel", "Bảng chọn màu")}">
        ${fixedHtml}
      </div>
    `;
    if (showNone) {
      contentHtml += `
        <div class="vno-color-popover-divider" role="separator"></div>
        <button type="button" class="vno-color-no-btn" data-color-value="none" aria-pressed="${normalizedCurrent === "none"}">
          <span class="vno-color-no-swatch" aria-hidden="true"></span>
          <span>${tr("colorPicker.noHighlight", "Không tô màu")}</span>
        </button>
      `;
    }
  } else {
    const themeMatrix = getThemeColorMatrix(themeColors);
    const recent = Array.isArray(recentColors) ? recentColors : (recentColorsByCommand.get(commandId) || []);
    const themeHtml = showTheme
      ? themeMatrix
        .map((row) => row.map((hex) => makeSwatch(hex, hex, hex, normalizedCurrent === normalizeHexColor(hex))).join(""))
        .join("")
      : "";
    const standardHtml = STANDARD_PALETTE_COLORS
      .map((item) => makeSwatch(item.hex, item.hex, `${tr(item.key, item.fallback)} (${item.hex})`, normalizedCurrent === normalizeHexColor(item.hex)))
      .join("");
    const recentHtml = recent.length > 0
      ? `<div class="vno-color-section-title">${tr("colorPicker.recentColors", "Màu vừa dùng")}</div>
         <div class="vno-color-grid vno-color-recent-grid" role="grid" aria-label="${tr("colorPicker.recentColors", "Màu vừa dùng")}">
           ${recent.map((hex) => makeSwatch(hex, hex, hex, normalizedCurrent === normalizeHexColor(hex))).join("")}
         </div>`
      : "";
    const paletteIcon = ICONS.themePalette || `<svg viewBox="0 0 24 24" width="15" height="15" fill="none" stroke="currentColor" stroke-width="1.8"><circle cx="12" cy="12" r="9"/></svg>`;

    if (showAuto) {
      contentHtml += `
        <button type="button" class="vno-color-auto-btn" data-color-value="auto" aria-pressed="${normalizedCurrent === "auto"}">
          <span class="vno-color-auto-swatch" aria-hidden="true"></span>
          <span>${tr("colorPicker.automatic", "Tự động")}</span>
        </button>
      `;
    }
    if (showTheme) {
      contentHtml += `
        <div class="vno-color-section-title">${tr("colorPicker.themeColors", "Màu chủ đề")}</div>
        <div class="vno-color-grid vno-color-theme-grid" role="grid" aria-label="${tr("colorPicker.themeColors", "Màu chủ đề")}">
          ${themeHtml}
        </div>
      `;
    }
    contentHtml += `
      <div class="vno-color-section-title">${tr("colorPicker.standardColors", "Màu chuẩn")}</div>
      <div class="vno-color-grid vno-color-standard-grid" role="grid" aria-label="${tr("colorPicker.standardColors", "Màu chuẩn")}">
        ${standardHtml}
      </div>
      ${recentHtml}
    `;
    if (showMore) {
      contentHtml += `
        <div class="vno-color-popover-divider" role="separator"></div>
        <button type="button" class="vno-color-more-btn" data-action="more-colors">
          <span class="vno-color-more-icon" aria-hidden="true">${paletteIcon}</span>
          <span>${tr("colorPicker.moreColors", "Màu khác…")}</span>
        </button>
      `;
    }
  }

  popover.innerHTML = contentHtml;

  document.body.appendChild(popover);

  // Định vị bên dưới nút neo, tự tránh tràn viewport
  const rect = anchor?.getBoundingClientRect?.() || { left: 16, right: 56, top: 64, bottom: 88 };
  const popWidth = popover.offsetWidth || (useFixedOnly ? 156 : 228);
  const popHeight = popover.offsetHeight || (useFixedOnly ? 140 : 270);
  let left = rect.left;
  if (left + popWidth > window.innerWidth - 8) {
    left = Math.max(8, window.innerWidth - popWidth - 8);
  }
  let top = rect.bottom + 2;
  if (top + popHeight > window.innerHeight - 8 && rect.top > popHeight + 8) {
    top = rect.top - popHeight - 2;
  }
  popover.style.left = `${Math.max(8, left)}px`;
  popover.style.top = `${Math.max(8, top)}px`;

  const autoBtn = popover.querySelector('[data-color-value="auto"]');
  const noneBtn = popover.querySelector('[data-color-value="none"]');
  const fixedSwatches = Array.from(popover.querySelectorAll(".vno-color-highlight-grid .vno-color-swatch"));
  const themeSwatches = Array.from(popover.querySelectorAll(".vno-color-theme-grid .vno-color-swatch"));
  const standardSwatches = Array.from(popover.querySelectorAll(".vno-color-standard-grid .vno-color-swatch"));
  const recentSwatches = Array.from(popover.querySelectorAll(".vno-color-recent-grid .vno-color-swatch"));
  const moreBtn = popover.querySelector('[data-action="more-colors"]');

  // Dựng lưới 2D cho điều hướng bàn phím thống nhất
  const navRows = [];
  if (autoBtn) navRows.push([autoBtn]);
  for (let i = 0; i < fixedSwatches.length; i += gridCols) {
    navRows.push(fixedSwatches.slice(i, i + gridCols));
  }
  for (let i = 0; i < themeSwatches.length; i += 10) {
    navRows.push(themeSwatches.slice(i, i + 10));
  }
  if (standardSwatches.length) navRows.push(standardSwatches);
  if (recentSwatches.length) navRows.push(recentSwatches);
  if (noneBtn) navRows.push([noneBtn]);
  if (moreBtn) navRows.push([moreBtn]);

  const findPosition = (el) => {
    for (let r = 0; r < navRows.length; r++) {
      const c = navRows[r].indexOf(el);
      if (c !== -1) return { r, c };
    }
    return { r: 0, c: 0 };
  };

  const focusItem = (el) => {
    if (!el) return;
    for (const row of navRows) {
      for (const item of row) {
        if (item) item.tabIndex = item === el ? 0 : -1;
      }
    }
    el.focus?.();
  };

  let closed = false;
  const close = (restoreFocus = false) => {
    if (closed) return;
    closed = true;
    document.removeEventListener("mousedown", onOutsideDown, true);
    document.removeEventListener("keydown", onKeyDown, true);
    popover.remove();
    arrowButton?.setAttribute?.("aria-expanded", "false");
    arrowButton?.classList?.remove?.("is-active");
    if (activeColorPopoverCleanup === close) activeColorPopoverCleanup = null;
    deactivateExclusivePanel(COLOR_PICKER_PANEL_ID);
    onClose?.();
    if (restoreFocus) (arrowButton || anchor)?.focus?.();
  };

  const chooseColor = (value, { isCustom = false } = {}) => {
    close(false);
    if (isCustom) recordRecentColor(commandId, value);
    restoreSelection(capturedRange);
    onSelect?.(value);
  };

  const onOutsideDown = (event) => {
    if (popover.contains(event.target)) return;
    if (anchor?.contains?.(event.target) || arrowButton?.contains?.(event.target)) return;
    close(false);
  };

  const onKeyDown = (event) => {
    if (event.key === "Escape") {
      event.preventDefault();
      event.stopPropagation();
      close(true);
      return;
    }
    if (!popover.contains(document.activeElement)) return;
    const { r, c } = findPosition(document.activeElement);
    if (event.key === "ArrowDown") {
      event.preventDefault();
      const nextR = (r + 1) % navRows.length;
      const targetRow = navRows[nextR];
      focusItem(targetRow[Math.min(c, targetRow.length - 1)]);
    } else if (event.key === "ArrowUp") {
      event.preventDefault();
      const prevR = (r - 1 + navRows.length) % navRows.length;
      const targetRow = navRows[prevR];
      focusItem(targetRow[Math.min(c, targetRow.length - 1)]);
    } else if (event.key === "ArrowRight") {
      event.preventDefault();
      const row = navRows[r];
      if (c + 1 < row.length) focusItem(row[c + 1]);
      else focusItem(navRows[(r + 1) % navRows.length][0]);
    } else if (event.key === "ArrowLeft") {
      event.preventDefault();
      const row = navRows[r];
      if (c > 0) focusItem(row[c - 1]);
      else {
        const prevRow = navRows[(r - 1 + navRows.length) % navRows.length];
        focusItem(prevRow[prevRow.length - 1]);
      }
    } else if (event.key === "Home") {
      event.preventDefault();
      focusItem(navRows[r][0]);
    } else if (event.key === "End") {
      event.preventDefault();
      const row = navRows[r];
      focusItem(row[row.length - 1]);
    } else if (event.key === "Tab") {
      event.preventDefault();
      close(true);
    }
  };

  // Ngăn mousedown làm mất vùng chọn trong văn bản khi nhấp chuột
  popover.addEventListener("mousedown", (event) => {
    event.preventDefault();
  });

  autoBtn?.addEventListener("click", (event) => {
    event.preventDefault();
    event.stopPropagation();
    chooseColor("auto");
  });

  noneBtn?.addEventListener("click", (event) => {
    event.preventDefault();
    event.stopPropagation();
    chooseColor("none");
  });

  for (const swatch of [...fixedSwatches, ...themeSwatches, ...standardSwatches, ...recentSwatches]) {
    swatch.addEventListener("click", (event) => {
      event.preventDefault();
      event.stopPropagation();
      chooseColor(swatch.dataset.colorSwatch);
    });
  }

  moreBtn?.addEventListener("click", (event) => {
    event.preventDefault();
    event.stopPropagation();
    close(false);
    showCustomColorDialog({
      initialColor: normalizedCurrent === "auto" ? "#000000" : normalizedCurrent,
      savedRange: capturedRange,
      returnFocus: arrowButton || anchor,
      onApply: (hex) => {
        recordRecentColor(commandId, hex);
        onSelect?.(hex);
      }
    });
  });

  activeColorPopoverCleanup = () => close(false);
  activateExclusivePanel(COLOR_PICKER_PANEL_ID, () => close(false));
  arrowButton?.setAttribute?.("aria-expanded", "true");
  arrowButton?.classList?.add?.("is-active");

  document.addEventListener("keydown", onKeyDown, true);
  setTimeout(() => {
    if (!closed) document.addEventListener("mousedown", onOutsideDown, true);
  }, 0);

  const selectedSwatch = popover.querySelector('.vno-color-swatch[aria-selected="true"]')
    || (normalizedCurrent === "none" ? noneBtn : null)
    || fixedSwatches[0]
    || themeSwatches[0]
    || autoBtn
    || noneBtn;
  focusItem(selectedSwatch);
  return popover;
}

/**
 * Tạo nút tách đôi chọn màu (Split Button) trên Ribbon:
 * - Phần chính: áp màu đang chọn hiện tại cho vùng chọn.
 * - Phần mũi tên: mở bảng màu (Chủ đề + Chuẩn + Tự động + Màu khác..., hoặc bảng màu cố định khi mode = "highlight").
 */
export function createSplitColorButton({
  commandId,
  label,
  labelKey,
  icon,
  defaultColor = "#DC2626",
  ariaLabel,
  themeColors,
  mode = "default",
  fixedPalette = null,
  hideThemeColors = false,
  hideMoreColors = false,
  hideAuto = false,
  columns
} = {}) {
  const def = globalCommandBus.getDefinition(commandId);
  const state = globalCommandBus.getState(commandId);
  const displayLabel = (labelKey ? t(labelKey, label) : label) || state?.label || def?.label || commandId;
  const iconKey = icon || state?.icon || def?.icon || "colorText";
  const iconSvg = ICONS[iconKey] || ICONS.colorText || "";
  const shortcut = state?.shortcut || def?.shortcut || "";
  const accessibleName = ariaLabel || (shortcut ? `${displayLabel} (${shortcut})` : displayLabel);

  const getCurrentColor = () => {
    const busColor = globalCommandBus.getState(commandId)?.currentColor;
    return busColor || defaultColor;
  };

  if (typeof document === "undefined" || typeof document.createElement !== "function") {
    return { commandId, label: displayLabel, currentColor: getCurrentColor() };
  }

  const wrapper = document.createElement("div");
  wrapper.className = "vno-split-btn";
  wrapper.setAttribute("role", "group");
  wrapper.setAttribute("aria-label", accessibleName);
  if (commandId) wrapper.setAttribute("data-split-command-id", commandId);

  const mainBtn = document.createElement("button");
  mainBtn.type = "button";
  mainBtn.className = "vno-btn vno-ribbon-btn-small vno-split-btn-main";
  if (commandId) mainBtn.setAttribute("data-command-id", commandId);
  mainBtn.setAttribute("aria-label", accessibleName);
  mainBtn.title = accessibleName;
  mainBtn.innerHTML = `<span class="vno-btn-icon" aria-hidden="true">${iconSvg}</span>`;

  const arrowBtn = document.createElement("button");
  arrowBtn.type = "button";
  arrowBtn.className = "vno-btn vno-ribbon-btn-small vno-split-btn-arrow";
  arrowBtn.setAttribute("data-dropdown-arrow", "true");
  if (commandId) arrowBtn.setAttribute("data-split-arrow", commandId);
  const openLabel = `${tr("colorPicker.openPalette", "Mở bảng chọn màu")}: ${displayLabel}`;
  arrowBtn.setAttribute("aria-label", openLabel);
  arrowBtn.setAttribute("aria-haspopup", "dialog");
  arrowBtn.setAttribute("aria-expanded", "false");
  arrowBtn.title = openLabel;
  arrowBtn.innerHTML = `<span class="vno-btn-arrow" aria-hidden="true">${ICONS.chevronDown || `<svg viewBox="0 0 24 24" width="10" height="10" fill="none" stroke="currentColor" stroke-width="2"><polyline points="6 9 12 15 18 9"/></svg>`}</span>`;

  updateColorIconIndicator(mainBtn, getCurrentColor());

  if (state && !state.enabled) {
    mainBtn.disabled = true;
    arrowBtn.disabled = true;
  }

  let mousedownSavedRange = null;
  let openPopoverEl = null;

  const rememberRange = () => {
    const captured = captureCurrentSelection();
    if (captured) mousedownSavedRange = captured;
  };

  mainBtn.addEventListener("mousedown", (event) => {
    event.preventDefault();
    rememberRange();
  });

  arrowBtn.addEventListener("mousedown", (event) => {
    event.preventDefault();
    rememberRange();
  });

  const applyColor = (color) => {
    const targetColor = color || getCurrentColor();
    updateColorIconIndicator(mainBtn, targetColor);
    globalCommandBus.execute(commandId, targetColor);
  };

  mainBtn.addEventListener("click", (event) => {
    closeActiveColorPicker();
    if (mainBtn.closest(".vno-ribbon-content")) {
      if (event.detail === 0) setKeyboardRibbonInvoker(mainBtn);
      else clearKeyboardRibbonInvoker();
    }
    if (mousedownSavedRange) {
      restoreSelection(mousedownSavedRange);
      mousedownSavedRange = null;
    }
    applyColor(getCurrentColor());
  });

  const togglePopover = () => {
    if (openPopoverEl && openPopoverEl.isConnected) {
      closeActiveColorPicker();
      openPopoverEl = null;
      return;
    }
    const rangeToUse = mousedownSavedRange || captureCurrentSelection();
    mousedownSavedRange = null;
    openPopoverEl = openColorPickerPopover({
      anchor: wrapper,
      arrowButton: arrowBtn,
      commandId,
      currentColor: getCurrentColor(),
      themeColors,
      mode,
      fixedPalette,
      hideThemeColors,
      hideMoreColors,
      hideAuto,
      columns,
      savedRange: rangeToUse,
      onSelect: (chosenColor) => {
        openPopoverEl = null;
        applyColor(chosenColor);
      },
      onClose: () => {
        openPopoverEl = null;
      }
    });
  };

  arrowBtn.addEventListener("click", (event) => {
    event.stopPropagation();
    togglePopover();
  });

  mainBtn.addEventListener("keydown", (event) => {
    if (event.key === "ArrowDown") {
      event.preventDefault();
      togglePopover();
    }
  });

  arrowBtn.addEventListener("keydown", (event) => {
    if (event.key === "ArrowDown" || event.key === "Enter" || event.key === " ") {
      event.preventDefault();
      togglePopover();
    }
  });

  globalCommandBus.subscribe((updatedId, newState) => {
    if (updatedId !== commandId) return;
    mainBtn.disabled = !newState.enabled;
    arrowBtn.disabled = !newState.enabled;
    if (newState.currentColor) {
      updateColorIconIndicator(mainBtn, newState.currentColor);
    }
    if (newState.label) {
      const nextAcc = (newState.shortcut || shortcut) ? `${newState.label} (${newState.shortcut || shortcut})` : newState.label;
      mainBtn.setAttribute("aria-label", nextAcc);
      mainBtn.title = nextAcc;
      wrapper.setAttribute("aria-label", nextAcc);
    }
  });

  wrapper.appendChild(mainBtn);
  wrapper.appendChild(arrowBtn);
  return wrapper;
}
