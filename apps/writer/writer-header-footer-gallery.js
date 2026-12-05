/**
 * VN Writer Header/Footer Gallery.
 *
 * This module owns only the Writer UI presets. The adapter remains responsible
 * for writing the selected HTML into the document zone and restoring the caret.
 */

import { t } from "../../platform/i18n/i18n.js";

const FIELD_PAGE = '<span data-vno-field="PAGE">1</span>';
const FIELD_NUMPAGES = '<span data-vno-field="NUMPAGES">1</span>';

export const HEADER_FOOTER_GALLERY_PRESETS = [
  { id: "blank", labelKey: "blank", preview: "<span class=\"vno-header-footer-preview-empty\"></span>" },
  { id: "threeColumns", labelKey: "threeColumns", preview: "<span>A</span><span>B</span><span>C</span>" },
  { id: "pageCentered", labelKey: "pageCentered", preview: "<span class=\"vno-header-footer-preview-center\">1 / 1</span>" },
  { id: "titleAndPage", labelKey: "titleAndPage", preview: "<span>Aa</span><span>1</span>" },
  { id: "titleRule", labelKey: "titleRule", preview: "<span class=\"vno-header-footer-preview-rule\">Aa</span>" }
];

function galleryText(id, part) {
  const key = `writerDialogs.headerFooterGallery.${id}.${part}`;
  const value = t(key);
  return value && value !== key ? value : id;
}

function contentText(key, fallback) {
  const value = t(`writerDialogs.headerFooterGallery.content.${key}`);
  return value && !value.startsWith("writerDialogs.") ? value : fallback;
}

function paragraph(content, style = "") {
  return `<p style="margin:0;${style}">${content}</p>`;
}

function pageText() {
  return `Trang ${FIELD_PAGE} / ${FIELD_NUMPAGES}`;
}

function columns(cells) {
  return `<table style="width:100%;border:none;border-collapse:collapse;margin:0;"><tbody><tr>${cells.map(({ align, html }) => `<td style="width:33.333%;border:none;padding:0;text-align:${align};">${html}</td>`).join("")}</tr></tbody></table>`;
}

function presetHtml(zone, id) {
  const isHeader = zone === "header";
  const title = contentText("documentTitle", "Tiêu đề tài liệu");
  const office = contentText("office", "3T Office");
  const page = pageText();

  switch (id) {
    case "threeColumns":
      return columns(isHeader
        ? [
            { align: "left", html: office },
            { align: "center", html: title },
            { align: "right", html: page }
          ]
        : [
            { align: "left", html: office },
            { align: "center", html: page },
            { align: "right", html: contentText("date", "Ngày tháng năm") }
          ]);
    case "pageCentered":
      return paragraph(page, "text-align:center;");
    case "titleAndPage":
      return columns([
        { align: "left", html: title },
        { align: "center", html: "" },
        { align: "right", html: page }
      ]);
    case "titleRule":
      return paragraph(isHeader ? title : page, `${isHeader ? "border-bottom" : "border-top"}:1px solid #94a3b8;padding-${isHeader ? "bottom" : "top"}:3pt;`);
    case "blank":
    default:
      return paragraph("<br>");
  }
}

/**
 * Resolve a gallery item to the adapter payload. Keeping this data boundary in
 * the Writer app means the gallery never reaches into LibreOffice internals.
 */
export function getHeaderFooterPresetContent(zone, presetId) {
  const normalizedZone = zone === "footer" ? "footer" : "header";
  const preset = HEADER_FOOTER_GALLERY_PRESETS.find((item) => item.id === presetId)
    || HEADER_FOOTER_GALLERY_PRESETS[0];
  return {
    zone: normalizedZone,
    presetId: preset.id,
    html: presetHtml(normalizedZone, preset.id)
  };
}

let activeGallery = null;

function closeGallery() {
  if (!activeGallery) return;
  activeGallery.cleanup?.();
  activeGallery.element?.remove?.();
  activeGallery = null;
}

function positionGallery(gallery, targetEl) {
  const width = 390;
  const rect = targetEl?.getBoundingClientRect?.();
  const left = rect
    ? Math.max(10, Math.min(rect.left, window.innerWidth - width - 10))
    : 260;
  gallery.style.position = "fixed";
  gallery.style.left = `${left}px`;
  gallery.style.top = `${rect ? rect.bottom + 4 : 110}px`;
  gallery.style.zIndex = "1000";
}

/**
 * Open the Word-like Header/Footer preset picker.
 * @param {Object} options
 * @param {"header"|"footer"} options.zone
 * @param {HTMLElement} [options.targetEl]
 * @param {(payload: {zone: string, presetId: string, html: string}) => void} options.onSelect
 */
export function showHeaderFooterGallery(options = {}) {
  if (typeof document === "undefined" || !document.body) return null;
  closeGallery();

  const zone = options.zone === "footer" ? "footer" : "header";
  const targetEl = options.targetEl;
  const onSelect = typeof options.onSelect === "function" ? options.onSelect : () => {};
  const zoneLabel = t(`writerDialogs.headerFooterGallery.${zone}Title`);
  const title = t("writerDialogs.headerFooterGallery.title");
  const hint = t("writerDialogs.headerFooterGallery.hint");

  const gallery = document.createElement("div");
  gallery.className = "vno-header-footer-gallery";
  gallery.setAttribute("role", "dialog");
  gallery.setAttribute("aria-label", `${title}: ${zoneLabel}`);
  gallery.innerHTML = `
    <div class="vno-header-footer-gallery-header">
      <strong>${title}</strong>
      <span>${zoneLabel} · ${hint}</span>
    </div>
    <div class="vno-header-footer-gallery-grid">
      ${HEADER_FOOTER_GALLERY_PRESETS.map((preset) => `
        <button type="button" class="vno-header-footer-card" data-preset-id="${preset.id}" aria-label="${galleryText(preset.labelKey, "label")}: ${galleryText(preset.labelKey, "desc")}">
          <span class="vno-header-footer-card-preview">${preset.preview}</span>
          <span class="vno-header-footer-card-name">${galleryText(preset.labelKey, "label")}</span>
          <span class="vno-header-footer-card-desc">${galleryText(preset.labelKey, "desc")}</span>
        </button>
      `).join("")}
    </div>
  `;
  document.body.appendChild(gallery);
  positionGallery(gallery, targetEl);

  const cards = [...gallery.querySelectorAll(".vno-header-footer-card")];
  const onDocumentClick = (event) => {
    if (!gallery.contains(event.target) && !targetEl?.contains?.(event.target)) closeGallery();
  };
  const onKeyDown = (event) => {
    const index = cards.indexOf(document.activeElement);
    if (event.key === "Escape") {
      event.preventDefault();
      closeGallery();
      targetEl?.focus?.();
      return;
    }
    if (!cards.length || index < 0) return;
    let next = -1;
    if (event.key === "ArrowRight" || event.key === "ArrowDown") next = (index + 1) % cards.length;
    if (event.key === "ArrowLeft" || event.key === "ArrowUp") next = (index - 1 + cards.length) % cards.length;
    if (event.key === "Home") next = 0;
    if (event.key === "End") next = cards.length - 1;
    if (next >= 0) {
      event.preventDefault();
      cards[next].focus();
    }
  };

  cards.forEach((card) => card.addEventListener("click", (event) => {
    event.stopPropagation();
    const payload = getHeaderFooterPresetContent(zone, card.dataset.presetId);
    closeGallery();
    onSelect(payload);
  }));
  document.addEventListener("click", onDocumentClick);
  document.addEventListener("keydown", onKeyDown);
  activeGallery = {
    element: gallery,
    cleanup: () => {
      document.removeEventListener("click", onDocumentClick);
      document.removeEventListener("keydown", onKeyDown);
    }
  };

  setTimeout(() => cards[0]?.focus?.(), 0);
  return gallery;
}

export function closeHeaderFooterGallery() {
  closeGallery();
}
