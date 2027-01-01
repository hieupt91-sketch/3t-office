/**
 * 3T Slide — Enterprise Canvas Controller & Presentation Engine
 */

import { globalCommandBus } from "../../platform/commands/command-bus.js";
import { createSelectionPane } from "../../platform/ui-kit/selection-pane.js";
import { showSlidesZoomDialog } from "./slides-zoom-dialog.js";
import { globalShortcutManager } from "../../platform/commands/shortcut-manager.js";
import { withLazyFeatureProgress } from "../../platform/startup/lazy-feature.js";
import { t, getLocale } from "../../platform/i18n/i18n.js";
import { formatDateTime } from "../../platform/ui-kit/datetime-format.js";
import { createLazyDialogs } from "../../platform/ui-kit/lazy-dialogs.js";
import { resolveWordArtStyle, buildWordArtCss, applyWordArtCss } from "./slides-wordart.js";
import { normalizeSlidesChart } from "./slides-chart-data.js";
import { SHAPE_PRESETS, presetOf, presetGeomType, renderPresetGeometry } from "./shape-presets.js";
import { createMatcher } from "../../platform/find/find-engine.js";
import { InputNormalizer } from "../../platform/keyboard/input-normalizer.js";

const { showPromptDialog } = createLazyDialogs("slides");

export function trapFocus(dialogBox, event) {
  if (!dialogBox || event.key !== "Tab") return;
  const focusables = Array.from(dialogBox.querySelectorAll(
    'button:not([disabled]):not([style*="display: none"]):not([style*="display:none"]), ' +
    'input:not([disabled]):not([type="hidden"]):not([style*="display: none"]):not([style*="display:none"]), ' +
    'select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])'
  )).filter(el => el.offsetParent !== null || el.offsetWidth > 0 || el.offsetHeight > 0);

  if (focusables.length === 0) return;
  const first = focusables[0];
  const last = focusables[focusables.length - 1];

  if (event.shiftKey) {
    if (document.activeElement === first || !dialogBox.contains?.(document.activeElement)) {
      event.preventDefault();
      last?.focus?.();
    }
  } else {
    if (document.activeElement === last || !dialogBox.contains?.(document.activeElement)) {
      event.preventDefault();
      first?.focus?.();
    }
  }
}

export const SLIDE_MASTER_THEMES = [
  {
    id: "modern-blue",
    name: "Xanh Doanh Nghiệp",
    nameKey: "slidesDialogs.themeCorporateBlue",
    fontFamily: "Inter, 'Segoe UI', sans-serif",
    titleColor: "#1e3a8a",
    bodyColor: "#334155",
    accentColor: "#2563eb",
    bgColor: "#f8fafc",
    logoText: "3T OFFICE • DOANH NGHIỆP"
  },
  {
    id: "corporate-red",
    name: "Terracotta Ấm Áp",
    nameKey: "slidesDialogs.themeWarmTerracotta",
    fontFamily: "'Times New Roman', serif",
    titleColor: "#991b1b",
    bodyColor: "#1f2937",
    accentColor: "#b53818",
    bgColor: "#fffdfa",
    logoText: "3T OFFICE • SÁNG TẠO"
  },
  {
    id: "emerald-green",
    name: "Xanh Lá Thiên Nhiên",
    nameKey: "slidesDialogs.themeNaturalGreen",
    fontFamily: "'Segoe UI', sans-serif",
    titleColor: "#064e3b",
    bodyColor: "#334155",
    accentColor: "#059669",
    bgColor: "#f0fdf4",
    logoText: "3T OFFICE • BỀN VỮNG"
  },
  {
    id: "minimal-dark",
    name: "Than Chì Hiện Đại",
    nameKey: "slidesDialogs.themeModernCharcoal",
    fontFamily: "system-ui, sans-serif",
    titleColor: "#f8fafc",
    bodyColor: "#cbd5e1",
    accentColor: "#38bdf8",
    bgColor: "#0f172a",
    logoText: "3T OFFICE • HIỆN ĐẠI"
  },
  {
    id: "minimal-monochrome",
    name: "Đơn Sắc Tối Giản",
    nameKey: "slidesDialogs.themeMinimalMonochrome",
    fontFamily: "Arial, sans-serif",
    titleColor: "#111827",
    bodyColor: "#4b5563",
    accentColor: "#9ca3af",
    bgColor: "#ffffff",
    logoText: "3T OFFICE • TỐI GIẢN"
  },
  {
    id: "energetic-orange",
    name: "Cam Năng Động",
    nameKey: "slidesDialogs.themeEnergeticOrange",
    fontFamily: "Verdana, sans-serif",
    titleColor: "#9a3412",
    bodyColor: "#431407",
    accentColor: "#f97316",
    bgColor: "#fff7ed",
    logoText: "3T OFFICE • NĂNG ĐỘNG"
  }
];

export const ENTRANCE_ANIMATION_TYPES = [
  { id: "none", name: "Không có hiệu ứng" },
  { id: "fadeIn", name: "Mờ dần (Fade In)", keyframe: "vnoAnimFadeIn" },
  { id: "flyIn", name: "Bay từ dưới lên (Fly In)", keyframe: "vnoAnimFlyIn" },
  { id: "zoomIn", name: "Thu phóng (Zoom In)", keyframe: "vnoAnimZoomIn" },
  { id: "bounceIn", name: "Nảy nhẹ (Bounce In)", keyframe: "vnoAnimBounceIn" },
  { id: "slideLeft", name: "Trượt từ trái sang (Slide Left)", keyframe: "vnoAnimSlideLeft" }
];

export const SLIDE_LAYOUT_TYPES = [
  {
    id: "title-only",
    name: "Tiêu đề",
    nameEn: "Title Slide",
    description: "Chỉ hiển thị tiêu đề lớn ở trung tâm trang chiếu",
    descEn: "Title slide with centered text",
    badge: "Độc lập",
    badgeEn: "Stand-alone",
    previewSvg: `<svg viewBox="0 0 120 68" width="100%" height="56" fill="none">
      <rect width="120" height="68" rx="4" fill="#F8FAFC" stroke="#CBD5E1" stroke-width="1.5"/>
      <rect x="20" y="24" width="80" height="12" rx="2" fill="#B53818"/>
      <rect x="35" y="40" width="50" height="6" rx="1" fill="#94A3B8"/>
    </svg>`
  },
  {
    id: "title-content",
    name: "Tiêu đề + Nội dung",
    nameEn: "Title and Content",
    description: "Tiêu đề ở trên và một vùng nội dung chính bên dưới",
    descEn: "Title on top and a main content area below",
    badge: "Mặc định",
    badgeEn: "Default",
    previewSvg: `<svg viewBox="0 0 120 68" width="100%" height="56" fill="none">
      <rect width="120" height="68" rx="4" fill="#F8FAFC" stroke="#CBD5E1" stroke-width="1.5"/>
      <rect x="12" y="10" width="60" height="8" rx="1.5" fill="#B53818"/>
      <rect x="12" y="24" width="96" height="34" rx="2" fill="#EFF6FF" stroke="#93C5FD" stroke-width="1"/>
      <line x1="18" y1="32" x2="90" y2="32" stroke="#3B82F6" stroke-width="1.5" stroke-linecap="round"/>
      <line x1="18" y1="38" x2="80" y2="38" stroke="#94A3B8" stroke-width="1.5" stroke-linecap="round"/>
      <line x1="18" y1="44" x2="65" y2="44" stroke="#94A3B8" stroke-width="1.5" stroke-linecap="round"/>
    </svg>`
  },
  {
    id: "two-content",
    name: "Hai nội dung",
    nameEn: "Two Content",
    description: "Tiêu đề ở trên và hai cột nội dung song song cạnh nhau",
    descEn: "Title on top and two side-by-side content columns",
    badge: "2 cột",
    badgeEn: "2 Columns",
    previewSvg: `<svg viewBox="0 0 120 68" width="100%" height="56" fill="none">
      <rect width="120" height="68" rx="4" fill="#F8FAFC" stroke="#CBD5E1" stroke-width="1.5"/>
      <rect x="12" y="10" width="60" height="8" rx="1.5" fill="#B53818"/>
      <rect x="12" y="24" width="45" height="34" rx="2" fill="#EFF6FF" stroke="#93C5FD" stroke-width="1"/>
      <line x1="16" y1="32" x2="48" y2="32" stroke="#3B82F6" stroke-width="1.5" stroke-linecap="round"/>
      <line x1="16" y1="38" x2="42" y2="38" stroke="#94A3B8" stroke-width="1.5" stroke-linecap="round"/>
      <line x1="16" y1="44" x2="45" y2="44" stroke="#94A3B8" stroke-width="1.5" stroke-linecap="round"/>
      <rect x="63" y="24" width="45" height="34" rx="2" fill="#EFF6FF" stroke="#93C5FD" stroke-width="1"/>
      <line x1="67" y1="32" x2="99" y2="32" stroke="#3B82F6" stroke-width="1.5" stroke-linecap="round"/>
      <line x1="67" y1="38" x2="93" y2="38" stroke="#94A3B8" stroke-width="1.5" stroke-linecap="round"/>
      <line x1="67" y1="44" x2="96" y2="44" stroke="#94A3B8" stroke-width="1.5" stroke-linecap="round"/>
    </svg>`
  },
  {
    id: "blank",
    name: "Trống",
    nameEn: "Blank",
    description: "Trang chiếu trắng hoàn toàn, tự do chèn hình khối và hình ảnh",
    descEn: "Blank slide for freely inserting shapes and images",
    badge: "Tự do",
    badgeEn: "Freeform",
    previewSvg: `<svg viewBox="0 0 120 68" width="100%" height="56" fill="none">
      <rect width="120" height="68" rx="4" fill="#F8FAFC" stroke="#CBD5E1" stroke-width="1.5"/>
      <rect x="25" y="18" width="70" height="32" rx="2" fill="none" stroke="#CBD5E1" stroke-width="1" stroke-dasharray="3 3"/>
    </svg>`
  }
];

// 8 hướng cursor CSS chuẩn theo thứ tự vòng tròn (0°, 45°, 90°...):
export const CURSOR_CYCLE = ["ns-resize", "nesw-resize", "ew-resize", "nwse-resize"];
// Góc cơ sở (độ) của mỗi handle khi KHÔNG xoay (0° = hướng lên/n):
export const BASE_ANGLE = { n: 0, ne: 45, e: 90, se: 135, s: 180, sw: 225, w: 270, nw: 315 };

export function cursorForHandle(dir, rotationDeg) {
  const angle = (BASE_ANGLE[dir] + (rotationDeg || 0)) % 180; // resize cursor đối xứng 180°
  const normalized = ((angle % 180) + 180) % 180;
  const idx = Math.round(normalized / 45) % 4;
  return CURSOR_CYCLE[idx];
}

import { customSlideSize, pxToCm, cmToPx, parseCm } from "./slide-size.js";
import { ANIMATION_EFFECTS, animationEffectsOfClass, animationEffect, animationClassOf, animationKeyframeName, animationInlineCss } from "./slide-animation-classes.js";
import { setCellSize, distributeSizes, effectiveRowHeights, effectiveColWidths, TABLE_STYLES, applyBorderMode, effectiveEdge, alignCellHtml, setCellValign, tableOptions, effectiveCellFill, fillCells, tableState, mergeMap, expandSelection, insertRow as tblInsertRow, insertCol as tblInsertCol, deleteRow as tblDeleteRow, deleteCol as tblDeleteCol, mergeCells as tblMergeCells, splitCell as tblSplitCell } from "./slide-table-ops.js";

export class SlidesCanvasController {
  constructor(container, options = {}) {
    this.container = container;
    this.options = options;
    this._slideInsertDialogsPromise = null;
    this._slidesChartModulePromise = null;
    this._slidesChartTools = null;
    this.slides = Array.isArray(options.initialSlides)
      ? options.initialSlides.map(slide => JSON.parse(JSON.stringify(slide)))
      : options.isBlankTemplate !== false ? [{
          id: 1,
          title: "",
          body: "",
          layoutType: "title-content",
          shapes: [],
          comments: [],
          notes: "",
          titleAnimation: { type: "none", duration: 500, delay: 0 },
          hidden: false
        }] : [
      {
        id: 1,
        title: "3T OFFICE — BỘ ỨNG DỤNG VĂN PHÒNG VIỆT",
        body: "• Doc: soạn công văn và biên bản\n• Sheet: theo dõi công việc và tổng hợp số liệu\n• Slide: chuẩn bị báo cáo cuộc họp",
        layoutType: "title-content",
        shapes: [],
        comments: [],
        notes: "Giới thiệu ba ứng dụng trong 3T Office và công việc phù hợp với từng ứng dụng.",
        titleAnimation: { type: "fadeIn", duration: 600, delay: 100 },
        bodyAnimation: { type: "flyIn", duration: 700, delay: 300 },
        hidden: false
      },
      {
        id: 2,
        title: "QUY TRÌNH CHUẨN BỊ BÁO CÁO",
        body: "1. Thu thập số liệu tuần trong Sheet\n2. Viết nội dung báo cáo trong Doc\n3. Tóm tắt các điểm chính trong Slide\n4. Kiểm tra và lưu tài liệu trước cuộc họp",
        layoutType: "title-content",
        shapes: [],
        comments: [],
        notes: "Hướng dẫn nhóm chuẩn bị báo cáo tuần: tổng hợp số liệu, viết nội dung và trình bày kết quả.",
        titleAnimation: { type: "fadeIn", duration: 500, delay: 0 },
        hidden: false
      },
      {
        id: 3,
        title: "KIỂM TRA TRƯỚC KHI CHIA SẺ",
        body: "• Đọc lại nội dung và đối chiếu số liệu\n• Xem trước bố cục và các trang in\n• Lưu bản làm việc và xuất PDF khi cần chia sẻ",
        layoutType: "title-content",
        shapes: [],
        comments: [],
        notes: "Nhắc người thuyết trình kiểm tra số liệu, bố cục và lưu tài liệu trước khi chia sẻ.",
        titleAnimation: { type: "zoomIn", duration: 600, delay: 200 },
        hidden: false
      }
    ];
    this.currentSlideIndex = 0;
    // Presentation-level section catalogue. Equivalent to [{id, name, startSlideIndex}]:
    // each entry is a named start boundary; the next section (or end of deck) is the end.
    // Slides also keep sectionId so FODP round-trip and contiguous grouping stay in sync.
    this.sections = [];
    this.slideClipboard = null;
    this.collapsedSectionIds = new Set();
    this.undoStack = [];
    this.redoStack = [];
    this.slideSorterOverlay = null;
    this._slideSorterKeyHandler = null;
    this._activeShowCleanup = null;
    this._activePresenterCleanup = null;
    this.navEl = null;
    this.canvasEl = null;
    this.titleEl = null;
    this.bodyRowEl = null;
    this.bodyEl = null;
    this.body2El = null;
    this.selectedTarget = null; // "title" | "body" | "body2" | shapeId
    this.selectedShapeIds = new Set();
    this.alignToSlideMode = false; // false = căn theo khung các đối tượng đang chọn (mặc định thật của PowerPoint), true = căn theo toàn bộ trang chiếu
    this.formatPainter = null;
    this._formatPainterActivatedAt = 0;
    this._formatPainterEscHandler = null;
    this.diagramGroupSelectionId = null;
    this.diagramGroupBoundsEl = null;
    this.smartGuidesLayer = null;
    this._windowKeyHandler = null;
    this.commentButtonEl = null;
    this.commentPanelEl = null;
    this.animationPaneEl = null;
    this.isAnimationPaneVisible = false;
    this._animationPaneEscapeHandler = null;
    this._activeAnimationIndex = 0;
    this._animationPaneTriggerEl = null;
    this.slideShowSettings = {
      loopUntilEsc: false,
      showWithoutNarration: false,
      useTimings: true,
      pointerColor: "#DC2626"
    };

    // Speaker Notes State
    this.isNotesVisible = false;
    this.notesPanelEl = null;
    this.notesTextarea = null;
    this.notesCharCountEl = null;
    this.notesToggleBtn = null;
    this.notesContentEl = null;

    // Master Theme (Mẫu slide chủ đạo toàn bài)
    this.masterTheme = {
      themeId: "modern-blue",
      fontFamily: "Inter, 'Segoe UI', sans-serif",
      titleColor: "#1e3a8a",
      bodyColor: "#334155",
      accentColor: "#2563eb",
      bgColor: "#f8fafc",
      logoText: options.isBlankTemplate !== false ? "" : "3T OFFICE • THUYẾT TRÌNH",
      footerText: options.isBlankTemplate !== false ? "" : "Tài liệu trình chiếu tiêu chuẩn 3T Office",
      showLogo: options.isBlankTemplate === false,
      showFooter: options.isBlankTemplate === false
    };
    // Bản mới = khổ Widescreen PowerPoint (960 × 540 pt) với 1 px canvas = 1 pt; không còn là tệp mở từ ngoài.
    this.imported = false;
    this.ptPerPx = 1;
    this.slideSize = { preset: "wide", width: 960, height: 540 };
    this.headerFooter = {
      showDate: false,
      showSlideNumber: options.isBlankTemplate === false,
      showFooter: options.isBlankTemplate === false,
      footerText: this.masterTheme.footerText,
      dateFormat: "dd/MM/yyyy",
      applyToAll: true
    };

    // Transitions (Hiệu ứng chuyển slide thật)
    this.transitionConfig = {
      type: "fade", // "fade" | "slide" | "zoom" | "flip"
      duration: 500 // ms
    };

    // View Tab State (Chế độ xem, Thước kẻ, Lưới, Đường gióng, Thu phóng)
    this.presentationView = "normal"; // "normal" | "slideSorter" | "reading"
    this.isReadingView = false;
    this.readingOverlay = null;
    this._readingKeyHandler = null;
    this.zoomLevel = 1.0;
    this._zoomFitMode = false;
    this._zoomFitMax = 1.0;
    this._stageResizeObserver = null;
    this.rulerVisible = false;
    this.gridlinesVisible = false;
    this.guidesVisible = false;
    this.guideCoords = { x: 480, y: 270 };
    this.stageEl = null;
    this.workspaceEl = null;
    this.canvasViewport = null;
    this.rulerCornerEl = null;
    this.rulerHEl = null;
    this.rulerVEl = null;
    this.gridlinesLayer = null;
    this.guidesLayer = null;
    this.spellcheckChecker = null;
    this.spellcheckController = null;
    this._onSpellcheckMenuClick = null;
    this._spellcheckOverlay = null;
    this._spellcheckModulePromise = null;
    this._spellcheckTools = null;
  }

  _bindEditablePaste(el) {
    if (!el || el._vnoPasteBound) return;
    el._vnoPasteBound = true;
    el.addEventListener("paste", (e) => {
      const clipboard = e.clipboardData;
      if (!clipboard) return;
      const html = clipboard.getData("text/html") || "";
      const text = clipboard.getData("text/plain") || "";
      // Nếu clipboard chứa bảng từ Sheet hoặc Doc dán vào hộp chữ:
      // Chèn văn bản phân tách bằng tab (TSV) để văn bản hiển thị rõ ràng, ngăn nắp trong hộp chữ
      if (html && /<table\b/i.test(html) && text) {
        e.preventDefault();
        document.execCommand("insertText", false, text);
        el.dispatchEvent(new Event("input", { bubbles: true }));
      }
    });
  }

  mount() {
    this.container.innerHTML = "";
    this.container.className = "vno-slides-studio";

    // 1. Thumbnails Navigator
    this.navEl = document.createElement("div");
    this.navEl.className = "vno-slide-navigator";

    const navHeader = document.createElement("div");
    navHeader.className = "vno-slide-nav-header";
    navHeader.innerHTML = `<button class="vno-slide-new-btn" id="vno-new-slide-btn" title="Thêm trang chiếu mới (Ctrl+M)">+ Thêm trang chiếu mới</button>`;
    navHeader.querySelector("#vno-new-slide-btn").addEventListener("click", () => this.addNewSlide());
    this.navEl.setAttribute("role", "region");
    this.navEl.setAttribute("aria-label", "Điều hướng trang chiếu");
    this.navEl.appendChild(navHeader);

    this.slideListContainer = document.createElement("div");
    this.slideListContainer.className = "vno-slide-thumb-list";
    this.slideListContainer.setAttribute("role", "tablist");
    this.slideListContainer.setAttribute("aria-label", "Danh sách trang chiếu");
    this.slideListContainer.setAttribute("aria-orientation", "vertical");
    this.slideListContainer.style.display = "flex";
    this.slideListContainer.style.flexDirection = "column";
    this.slideListContainer.style.gap = "10px";
    this.navEl.appendChild(this.slideListContainer);

    this.container.appendChild(this.navEl);

    // 2. Stage & Canvas
    const stage = document.createElement("div");
    stage.className = "vno-slide-stage";
    this.stageEl = stage;

    this.workspaceEl = document.createElement("div");
    this.workspaceEl.className = "vno-slide-workspace";

    this.rulerCornerEl = document.createElement("div");
    this.rulerCornerEl.className = "vno-slide-ruler-corner";
    this.rulerCornerEl.style.display = "none";

    this.rulerHEl = document.createElement("div");
    this.rulerHEl.className = "vno-slide-ruler-h";
    this.rulerHEl.style.display = "none";

    this.rulerVEl = document.createElement("div");
    this.rulerVEl.className = "vno-slide-ruler-v";
    this.rulerVEl.style.display = "none";

    this.canvasViewport = document.createElement("div");
    this.canvasViewport.className = "vno-slide-canvas-viewport";

    this.canvasEl = document.createElement("div");
    this.canvasEl.className = "vno-slide-canvas";
    this.canvasEl.tabIndex = -1;
    this.canvasEl.setAttribute("role", "region");
    this.canvasEl.setAttribute("aria-label", t("slidesDialogs.canvasRegion", "Vùng trình chiếu"));
    this._applySlideSizeToDom();

    this.titleEl = document.createElement("div");
    this.titleEl.className = "vno-slide-title";
    this.titleEl.contentEditable = "true";
    this.titleEl.spellcheck = false;
    this.titleEl.setAttribute("role", "textbox");
    this.titleEl.setAttribute("aria-label", "Tiêu đề trang chiếu");
    this.titleEl.setAttribute("aria-multiline", "false");
    this.titleEl.setAttribute("data-placeholder", "Bấm để thêm tiêu đề");
    this.titleEl.dataset.vnoNativeClipboard = "true";

    this.bodyRowEl = document.createElement("div");
    this.bodyRowEl.className = "vno-slide-body-row";

    this.bodyEl = document.createElement("div");
    this.bodyEl.className = "vno-slide-body";
    this.bodyEl.contentEditable = "true";
    this.bodyEl.spellcheck = false;
    this.bodyEl.setAttribute("role", "textbox");
    this.bodyEl.setAttribute("aria-label", "Nội dung trang chiếu");
    this.bodyEl.setAttribute("aria-multiline", "true");
    this.bodyEl.setAttribute("data-placeholder", "Bấm để thêm văn bản");
    this.bodyEl.dataset.vnoNativeClipboard = "true";

    this.body2El = document.createElement("div");
    this.body2El.className = "vno-slide-body vno-slide-body-col2 vno-slide-body-col-2";
    this.body2El.contentEditable = "true";
    this.body2El.spellcheck = false;
    this.body2El.setAttribute("role", "textbox");
    this.body2El.setAttribute("aria-label", "Nội dung trang chiếu cột 2");
    this.body2El.setAttribute("aria-multiline", "true");
    this.body2El.setAttribute("data-placeholder", "Bấm để thêm văn bản");
    this.body2El.dataset.vnoNativeClipboard = "true";
    this.body2El.style.display = "none";

    this.bodyRowEl.appendChild(this.bodyEl);
    this.bodyRowEl.appendChild(this.body2El);

    this.titleEl.addEventListener("input", () => {
      this._syncEditableFieldsFromDom();
      this.options.onDocumentChange?.();
      this._renderThumbnails();
    });

    this.bodyEl.addEventListener("input", () => {
      this._syncEditableFieldsFromDom();
      this.options.onDocumentChange?.();
      this._renderThumbnails();
    });

    this.body2El.addEventListener("input", () => {
      this._syncEditableFieldsFromDom();
      this.options.onDocumentChange?.();
      this._renderThumbnails();
    });

    this._bindEditablePaste(this.titleEl);
    this._bindEditablePaste(this.bodyEl);
    this._bindEditablePaste(this.body2El);

    this._titleNormalizer = new InputNormalizer({
      target: this.titleEl,
      onWordCommit: () => {
        this._syncEditableFieldsFromDom();
        this.options.onDocumentChange?.();
        this._renderThumbnails();
        this._syncUndoRedoState();
      }
    }).attach(this.titleEl);

    this._bodyNormalizer = new InputNormalizer({
      target: this.bodyEl,
      onWordCommit: () => {
        this._syncEditableFieldsFromDom();
        this.options.onDocumentChange?.();
        this._renderThumbnails();
        this._syncUndoRedoState();
      }
    }).attach(this.bodyEl);

    this._body2Normalizer = new InputNormalizer({
      target: this.body2El,
      onWordCommit: () => {
        this._syncEditableFieldsFromDom();
        this.options.onDocumentChange?.();
        this._renderThumbnails();
        this._syncUndoRedoState();
      }
    }).attach(this.body2El);

    this.titleEl.addEventListener("keydown", (e) => {
      if (e.key === "Tab") {
        e.preventDefault();
        e.stopPropagation();
        if (this.bodyEl && this.bodyEl.style.display !== "none") {
          this.bodyEl.focus();
        } else {
          this.selectNextObject(e.shiftKey);
        }
      } else if (e.key === "Escape") {
        e.preventDefault();
        this.titleEl.blur();
        this.canvasEl?.focus();
      }
    });
    this.bodyEl.addEventListener("keydown", (e) => {
      if (e.key === "Tab") {
        e.preventDefault();
        e.stopPropagation();
        if (e.shiftKey) {
          document.execCommand("outdent", false, null);
        } else {
          document.execCommand("indent", false, null);
        }
        this._syncEditableFieldsFromDom();
        this.options.onDocumentChange?.();
        this._renderThumbnails();
      } else if (e.key === "Escape") {
        e.preventDefault();
        this.bodyEl.blur();
        this.canvasEl?.focus();
      }
    });
    this.body2El.addEventListener("keydown", (e) => {
      if (e.key === "Tab") {
        e.preventDefault();
        e.stopPropagation();
        if (e.shiftKey) {
          document.execCommand("outdent", false, null);
        } else {
          document.execCommand("indent", false, null);
        }
        this._syncEditableFieldsFromDom();
        this.options.onDocumentChange?.();
        this._renderThumbnails();
      } else if (e.key === "Escape") {
        e.preventDefault();
        this.body2El.blur();
        this.canvasEl?.focus();
      }
    });

    const attachPlaceholderUndoTracking = (el, field) => {
      let beforeSnapshot = null;
      el.addEventListener("focus", () => {
        this.setSelectedTarget(field);
        beforeSnapshot = {
          text: (el.innerText || "").normalize("NFC"),
          html: this._captureEditableHtml(el)
        };
      });
      el.addEventListener("blur", () => {
        this._syncEditableFieldsFromDom();
        if (beforeSnapshot) {
          const afterText = (el.innerText || "").normalize("NFC");
          const afterHtml = this._captureEditableHtml(el);
          if (beforeSnapshot.text !== afterText || beforeSnapshot.html !== afterHtml) {
            this.undoStack.push({
              type: "placeholder-text-edit",
              slideIndex: this.currentSlideIndex,
              field,
              before: beforeSnapshot.text,
              beforeHtml: beforeSnapshot.html,
              after: afterText,
              afterHtml: afterHtml
            });
            this.redoStack = [];
            this._syncUndoRedoState();
          }
          beforeSnapshot = null;
        }
      });
    };

    attachPlaceholderUndoTracking(this.titleEl, "title");
    attachPlaceholderUndoTracking(this.bodyEl, "body");
    attachPlaceholderUndoTracking(this.body2El, "body2");

    this.titleEl.addEventListener("click", () => this.setSelectedTarget("title"));
    this.bodyEl.addEventListener("click", () => this.setSelectedTarget("body"));
    this.body2El.addEventListener("click", () => this.setSelectedTarget("body2"));
    this.titleEl.addEventListener("mouseup", () => this._onTextFieldFormatPainter("title"));
    this.bodyEl.addEventListener("mouseup", () => this._onTextFieldFormatPainter("body"));
    this.body2El.addEventListener("mouseup", () => this._onTextFieldFormatPainter("body2"));

    this.canvasEl.appendChild(this.titleEl);
    this.canvasEl.appendChild(this.bodyRowEl);
    this.canvasEl.style.position = "relative";

    // Slide Master UI Elements
    this.masterAccentEl = document.createElement("div");
    this.masterAccentEl.className = "vno-slide-master-accent";
    this.canvasEl.appendChild(this.masterAccentEl);

    this.masterLogoEl = document.createElement("div");
    this.masterLogoEl.className = "vno-slide-master-logo";
    this.canvasEl.appendChild(this.masterLogoEl);

    this.masterFooterEl = document.createElement("div");
    this.masterFooterEl.className = "vno-slide-master-footer";
    this.canvasEl.appendChild(this.masterFooterEl);

    this.shapesLayer = document.createElement("div");
    this.shapesLayer.className = "vno-slide-shapes-layer";
    this.shapesLayer.style.cssText = "position:absolute;inset:0;pointer-events:none;overflow:visible;";
    this.canvasEl.appendChild(this.shapesLayer);

    this.smartGuidesLayer = document.createElement("div");
    this.smartGuidesLayer.className = "vno-slide-smart-guides-layer";
    this.smartGuidesLayer.style.cssText = "position:absolute;inset:0;pointer-events:none;z-index:9990;";
    this.canvasEl.appendChild(this.smartGuidesLayer);

    this.commentButtonEl = document.createElement("button");
    this.commentButtonEl.type = "button";
    this.commentButtonEl.className = "vno-slide-comment-indicator";
    this.commentButtonEl.title = "Mở nhận xét của trang chiếu";
    this.commentButtonEl.setAttribute?.("aria-label", "Mở nhận xét của trang chiếu");
    this.commentButtonEl.innerHTML = `<span aria-hidden="true">◰</span><strong>0</strong>`;
    this.commentButtonEl.addEventListener("click", (event) => {
      event.stopPropagation();
      this.openCommentsPanel(false);
    });
    this.canvasEl.appendChild(this.commentButtonEl);

    // Gridlines overlay
    this.gridlinesLayer = document.createElement("div");
    this.gridlinesLayer.className = "vno-slide-gridlines-overlay";
    this.gridlinesLayer.style.display = "none";
    this.canvasEl.appendChild(this.gridlinesLayer);

    // Guides layer
    this.guidesLayer = document.createElement("div");
    this.guidesLayer.className = "vno-slide-guides-layer";
    this.guidesLayer.style.display = "none";
    this.canvasEl.appendChild(this.guidesLayer);
    this._renderGuidesLayer();

    this.canvasViewport.appendChild(this.canvasEl);
    this.workspaceEl.appendChild(this.rulerCornerEl);
    this.workspaceEl.appendChild(this.rulerHEl);
    this.workspaceEl.appendChild(this.rulerVEl);
    this.workspaceEl.appendChild(this.canvasViewport);
    stage.appendChild(this.workspaceEl);

    // Speaker Notes Panel (Dưới canvas, có thể thu gọn / mở rộng)
    this.notesPanelEl = document.createElement("div");
    this.notesPanelEl.className = "vno-slide-notes-panel is-collapsed";
    this.notesPanelEl.innerHTML = `
      <div class="vno-slide-notes-bar" id="vno-notes-bar">
        <div class="vno-slide-notes-label">
          <span style="font-weight:600;font-size:12px;">${t("slidesDialogs.speakerNotesTitle")}</span>
          <span class="vno-notes-badge" id="vno-notes-count">0 ký tự</span>
        </div>
        <button class="vno-btn vno-btn-sm vno-notes-toggle-btn" id="vno-notes-toggle" title="Ẩn/Hiện khung ghi chú">
          ▲ Mở ghi chú
        </button>
      </div>
      <div class="vno-slide-notes-content" id="vno-notes-content" style="display:none;">
        <textarea class="vno-slide-notes-input" id="vno-notes-textarea" placeholder="${t("slidesDialogs.speakerNotesPlaceholder")}"></textarea>
      </div>
    `;

    this.notesToggleBtn = this.notesPanelEl.querySelector("#vno-notes-toggle");
    this.notesContentEl = this.notesPanelEl.querySelector("#vno-notes-content");
    this.notesTextarea = this.notesPanelEl.querySelector("#vno-notes-textarea");
    this.notesCharCountEl = this.notesPanelEl.querySelector("#vno-notes-count");

    this.notesToggleBtn?.addEventListener("click", (e) => {
      e.stopPropagation();
      this.toggleNotes();
    });

    this.notesPanelEl.querySelector("#vno-notes-bar")?.addEventListener("click", (e) => {
      if (e.target !== this.notesToggleBtn) {
        this.toggleNotes();
      }
    });

    this.notesTextarea?.addEventListener("input", () => {
      this.options.onDocumentChange?.();
      const s = this.slides[this.currentSlideIndex];
      if (s) {
        s.notes = this.notesTextarea.value.normalize("NFC");
        this._updateNotesCharCount();
      }
    });

    if (this.notesTextarea) {
      this._notesNormalizer = new InputNormalizer({
        target: this.notesTextarea,
        onWordCommit: () => {
          const s = this.slides[this.currentSlideIndex];
          if (s) {
            s.notes = this.notesTextarea.value.normalize("NFC");
            this._updateNotesCharCount();
          }
        }
      }).attach(this.notesTextarea);
    }

    this._autoRecoverInputHandler = (event) => {
      if (event.target?.closest?.("[contenteditable='true'], [contenteditable=true], .vno-slide-notes-input")) {
        this.options.onDocumentChange?.();
      }
    };
    this.container.addEventListener("input", this._autoRecoverInputHandler);

    stage.appendChild(this.notesPanelEl);
    this.container.appendChild(stage);

    this._createCommentsPanel(stage);
    this._createAnimationPane(stage);

    this.selectSlide(0);
    this.applySlideMaster(this.masterTheme);
    this._syncUndoRedoState();
    this._setupCanvasEvents();
    this._applyViewState();
    this._watchStageResize();
    this._syncCommandStates();
  }

  _spellcheckRoots() {
    const fixedRoots = [this.titleEl, this.bodyEl, this.body2El];
    const shapeRoots = this.shapesLayer?.querySelectorAll?.("[contenteditable]") || [];
    return [...fixedRoots, ...shapeRoots].filter(root => root?.isConnected);
  }

  _refreshSpellcheckRoots() {
    if (!this.spellcheckChecker) return;
    this.spellcheckController?.destroy();
    this.spellcheckController = new this._spellcheckTools.SpellcheckDomController({
      roots: this._spellcheckRoots(),
      checker: this.spellcheckChecker,
      debounceMs: 400,
      onReplace: ({ root, textBefore, textAfter, htmlBefore, htmlAfter }) => {
        const slide = this.slides[this.currentSlideIndex];
        if (!slide) return;
        let field = null;
        if (root === this.titleEl) field = "title";
        else if (root === this.bodyEl) field = "body";
        else if (root === this.body2El) field = "body2";

        if (field) {
          this.undoStack.push({
            type: "placeholder-text-edit",
            slideIndex: this.currentSlideIndex,
            field,
            before: textBefore.normalize("NFC"),
            beforeHtml: htmlBefore,
            after: textAfter.normalize("NFC"),
            afterHtml: htmlAfter
          });
          this.redoStack = [];
          this._syncUndoRedoState();
          this._syncEditableFieldsFromDom();
          this.options.onDocumentChange?.();
          this._renderThumbnails();
        } else if (root?.dataset?.shapeTextId) {
          const shapeId = root.dataset.shapeTextId;
          this.undoStack.push({
            type: "shape-text-edit",
            slideIndex: this.currentSlideIndex,
            shapeId,
            before: textBefore,
            after: textAfter
          });
          this.redoStack = [];
          this._syncUndoRedoState();
          this._syncVisibleSpellcheckText();
          this.options.onDocumentChange?.();
          this._renderThumbnails();
        }
      }
    }).attach();
  }

  initializeSpellcheck() {
    if (this._spellcheckModulePromise) return this._spellcheckModulePromise;
    this._spellcheckModulePromise = Promise.all([
      import("../../platform/text/vi-spellchecker.js"),
      import("../../platform/text/spellcheck-dom-controller.js"),
      import("../../platform/text/dictionaries/vi-dictionary.js")
    ]).then(([spellcheck, domController, dictionary]) => {
      this._spellcheckTools = {
        VietnameseSpellChecker: spellcheck.VietnameseSpellChecker,
        tokenizeVietnamese: spellcheck.tokenizeVietnamese,
        normalizeVietnameseWord: spellcheck.normalizeVietnameseWord,
        SpellcheckDomController: domController.SpellcheckDomController,
        words: dictionary.VIETNAMESE_DICTIONARY_WORDS
      };
      this._setupVietnameseSpellcheck();
      return true;
    }).catch((error) => {
      this._spellcheckModulePromise = null;
      if (this.canvasEl?.dataset) this.canvasEl.dataset.spellcheckStatus = "error";
      throw error;
    });
    if (this.canvasEl?.dataset) this.canvasEl.dataset.spellcheckStatus = "loading";
    return this._spellcheckModulePromise;
  }

  _loadSlideInsertDialogs(featureName) {
    return withLazyFeatureProgress("slides", featureName, () => {
      if (!this._slideInsertDialogsPromise) {
        this._slideInsertDialogsPromise = import("./insert-dialogs.js").catch((error) => {
          this._slideInsertDialogsPromise = null;
          throw error;
        });
      }
      return this._slideInsertDialogsPromise;
    });
  }

  _loadDateTimeDialog() {
    if (!this._dateTimeDialogPromise) {
      this._dateTimeDialogPromise = withLazyFeatureProgress(
        "slides",
        "Ngày và giờ",
        () => import("../../platform/ui-kit/datetime-picker.js")
      ).catch((error) => {
        this._dateTimeDialogPromise = null;
        throw error;
      });
    }
    return this._dateTimeDialogPromise;
  }

  _loadSymbolPicker() {
    if (!this._symbolPickerPromise) {
      this._symbolPickerPromise = withLazyFeatureProgress(
        "slides",
        "Ký hiệu",
        () => import("../../platform/ui-kit/symbol-picker.js")
      ).catch((error) => {
        this._symbolPickerPromise = null;
        throw error;
      });
    }
    return this._symbolPickerPromise;
  }

  _loadSlidesChartTools(showProgress = true) {
    const load = () => {
      if (!this._slidesChartModulePromise) {
        this._slidesChartModulePromise = import("./slides-chart.js").then((module) => {
          this._slidesChartTools = module;
          if (this.shapesLayer) this._renderShapesLayer();
          this._renderThumbnails?.();
          if (this.slideSorterOverlay) this._renderSlideSorterGrid();
          if (this.isReadingView) this._renderReadingSlide();
          return module;
        }).catch((error) => {
          this._slidesChartModulePromise = null;
          this._slidesChartTools = null;
          throw error;
        });
      }
      return this._slidesChartModulePromise;
    };
    return showProgress
      ? withLazyFeatureProgress("slides", "Biểu đồ", load)
      : load();
  }

  initializeOptionalDocumentFeatures() {
    return this._loadSlidesChartTools(false).then(() => true);
  }

  _renderChartSvg(shape) {
    if (this._slidesChartTools?.generateSlidesChartSvg) return this._slidesChartTools.generateSlidesChartSvg(shape);
    if (!this._slidesChartModulePromise) {
      void this._loadSlidesChartTools(true).catch((error) => {
        console.error("3T Slide could not load chart tools.", error);
      });
    }
    const title = this._escapeShapeText(shape?.title || "Biểu đồ dữ liệu");
    return `<div class="vno-slides-chart-loading" role="status" aria-label="${title}">Đang tải biểu đồ…</div>`;
  }

  _setupVietnameseSpellcheck() {
    if (!this.canvasEl || typeof document === "undefined") return;
    this.canvasEl.dataset.spellcheckStatus = "loading";
    try {
      this.spellcheckChecker = new this._spellcheckTools.VietnameseSpellChecker(this._spellcheckTools.words);
      this._refreshSpellcheckRoots();
      this._onSpellcheckMenuClick = event => {
        if (!event.target.closest?.(".vno-spellcheck-menu")) return;
        queueMicrotask(() => this._syncVisibleSpellcheckText());
      };
      document.addEventListener("click", this._onSpellcheckMenuClick);
      this.canvasEl.dataset.spellcheckStatus = "ready";
      globalCommandBus.updateState("slides.review.toggleSpellCheck", { checked: this.spellcheckController?.enabled });
    } catch (error) {
      this.canvasEl.dataset.spellcheckStatus = "error";
      this.canvasEl.title = "Không thể khởi tạo bộ kiểm tra chính tả tiếng Việt.";
      console.warn("[SlidesCanvasController] Không thể khởi tạo kiểm tra chính tả tiếng Việt:", error);
    }
  }

  toggleSpellcheck() {
    if (!this.spellcheckController) {
      this.initializeSpellcheck?.();
      return false;
    }
    const next = !this.spellcheckController.enabled;
    this.spellcheckController.setEnabled(next);
    import("../../platform/text/spellcheck-dom-controller.js").then(({ setSpellcheckEnabled }) => {
      setSpellcheckEnabled(next);
    }).catch(() => {});
    globalCommandBus.updateState("slides.review.toggleSpellCheck", { checked: next });
    this.options?.shell?.setStatus?.(next ? "Đã bật kiểm tra chính tả." : "Đã tắt kiểm tra chính tả.");
    return true;
  }

  _ensureSpellChecker() {
    if (!this.spellcheckChecker) {
      if (!this._spellcheckTools) return null;
      this.spellcheckChecker = new this._spellcheckTools.VietnameseSpellChecker(this._spellcheckTools.words);
    }
    return this.spellcheckChecker;
  }

  _spellcheckFieldLabel(field) {
    if (field === "title") return t("slidesDialogs.spellcheckFieldTitle", "Tiêu đề");
    if (field === "body2") return t("slidesDialogs.spellcheckFieldBody2", "Nội dung cột 2");
    if (field === "shape") return t("slidesDialogs.spellcheckFieldShape", "Hình");
    return t("slidesDialogs.spellcheckFieldBody", "Nội dung");
  }

  _spellcheckFields(slide) {
    const fields = [
      { field: "title", text: String(slide?.title || "") },
      { field: "body", text: String(slide?.body || "") }
    ];
    if (slide?.body2 != null && String(slide.body2)) {
      fields.push({ field: "body2", text: String(slide.body2) });
    }
    for (const shape of slide?.shapes || []) {
      const text = String(shape.text || "");
      if (!text.trim()) continue;
      fields.push({ field: "shape", shapeId: shape.id, text });
    }
    return fields;
  }

  collectSpellcheckIssues(slideIndex = this.currentSlideIndex) {
    const checker = this._ensureSpellChecker();
    if (!checker) return [];
    const slide = this.slides[slideIndex];
    if (!slide) return [];
    const issues = [];
    for (const item of this._spellcheckFields(slide)) {
      for (const token of checker.checkText(item.text)) {
        issues.push({
          slideIndex,
          field: item.field,
          shapeId: item.shapeId,
          word: token.word,
          normalized: token.normalized,
          start: token.start,
          end: token.end,
          text: item.text,
          label: this._spellcheckFieldLabel(item.field)
        });
      }
    }
    return issues;
  }

  suggestSpellcheckWord(word) {
    return this._ensureSpellChecker().suggest(word);
  }

  _replaceInField(field, shapeId, fromText, nextText) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    const replaceHtml = (html) => {
      if (!html) return html;
      return String(html).replace(fromText, nextText);
    };
    if (shapeId != null) {
      const shape = slide.shapes?.find((item) => String(item.id) === String(shapeId));
      if (!shape) return false;
      shape.text = nextText;
      if (shape.textHtml) shape.textHtml = replaceHtml(shape.textHtml);
      return true;
    }
    if (field === "title") {
      slide.title = nextText;
      if (slide.titleHtml) slide.titleHtml = replaceHtml(slide.titleHtml);
      return true;
    }
    if (field === "body2") {
      slide.body2 = nextText;
      if (slide.body2Html) slide.body2Html = replaceHtml(slide.body2Html);
      return true;
    }
    slide.body = nextText;
    if (slide.bodyHtml) slide.bodyHtml = replaceHtml(slide.bodyHtml);
    return true;
  }

  _collectFindTargets() {
    this._syncEditableFieldsFromDom();
    const targets = [];
    (this.slides || []).forEach((slide, slideIndex) => {
      targets.push({ slideIndex, field: "title", shapeId: null, text: String(slide.title || "") });
      targets.push({ slideIndex, field: "body", shapeId: null, text: String(slide.body || "") });
      if (slide.body2 != null && String(slide.body2)) {
        targets.push({ slideIndex, field: "body2", shapeId: null, text: String(slide.body2) });
      }
      for (const shape of slide.shapes || []) {
        const text = String(shape.text || "");
        if (!text) continue;
        targets.push({ slideIndex, field: "shape", shapeId: shape.id, text });
      }
    });
    return targets;
  }

  _rewriteFieldHtml(html, findText, replaceText, all) {
    if (!html) return html;
    const source = String(html);
    const from = String(findText);
    const to = String(replaceText);
    return all ? source.split(from).join(to) : source.replace(from, to);
  }

  _setSlideFieldText(slideIndex, field, shapeId, nextText, findText, replaceText, all = false) {
    const slide = this.slides[slideIndex];
    if (!slide) return false;
    if (shapeId != null) {
      const shape = slide.shapes?.find(item => String(item.id) === String(shapeId));
      if (!shape) return false;
      shape.text = nextText;
      if (shape.textHtml) shape.textHtml = this._rewriteFieldHtml(shape.textHtml, findText, replaceText, all);
      return true;
    }
    if (field === "title") {
      slide.title = nextText;
      if (slide.titleHtml) slide.titleHtml = this._rewriteFieldHtml(slide.titleHtml, findText, replaceText, all);
      return true;
    }
    if (field === "body2") {
      slide.body2 = nextText;
      if (slide.body2Html) slide.body2Html = this._rewriteFieldHtml(slide.body2Html, findText, replaceText, all);
      return true;
    }
    slide.body = nextText;
    if (slide.bodyHtml) slide.bodyHtml = this._rewriteFieldHtml(slide.bodyHtml, findText, replaceText, all);
    return true;
  }

  _snapshotAllSlideTexts() {
    return (this.slides || []).map((slide, slideIndex) => ({
      slideIndex,
      title: slide.title,
      titleHtml: slide.titleHtml,
      body: slide.body,
      bodyHtml: slide.bodyHtml,
      body2: slide.body2,
      body2Html: slide.body2Html,
      shapes: (slide.shapes || []).map(shape => ({ id: shape.id, text: shape.text, textHtml: shape.textHtml }))
    }));
  }

  _restoreAllSlideTexts(snapshot) {
    for (const item of snapshot || []) {
      const slide = this.slides[item.slideIndex];
      if (!slide) continue;
      slide.title = item.title;
      if (item.titleHtml) slide.titleHtml = item.titleHtml;
      else delete slide.titleHtml;
      slide.body = item.body;
      if (item.bodyHtml) slide.bodyHtml = item.bodyHtml;
      else delete slide.bodyHtml;
      slide.body2 = item.body2;
      if (item.body2Html) slide.body2Html = item.body2Html;
      else delete slide.body2Html;
      for (const shapeSnap of item.shapes || []) {
        const shape = slide.shapes?.find(entry => String(entry.id) === String(shapeSnap.id));
        if (!shape) continue;
        shape.text = shapeSnap.text;
        if (shapeSnap.textHtml) shape.textHtml = shapeSnap.textHtml;
        else delete shape.textHtml;
      }
    }
    this.selectSlide(this.currentSlideIndex);
  }

  _revealFindTarget(target) {
    if (!target) return;
    if (this.currentSlideIndex !== target.slideIndex) this.selectSlide(target.slideIndex);
    else this.selectSlide(target.slideIndex);
    if (target.shapeId != null) this.setSelectedShapes([target.shapeId]);
    else this.setSelectedTarget(target.field);
    const fieldEl = target.field === "title" ? this.titleEl
      : target.field === "body2" ? this.body2El
        : target.field === "body" ? this.bodyEl
          : null;
    fieldEl?.focus?.();
  }

  _pushFindReplaceUndo(before) {
    this.undoStack.push({
      type: "find-replace",
      before,
      after: this._snapshotAllSlideTexts(),
      slideIndex: this.currentSlideIndex
    });
    this.redoStack = [];
    this._syncUndoRedoState();
  }

  findNext(query, options = {}) {
    const needle = String(query || "").trim();
    if (!needle) return false;
    const targets = this._collectFindTargets();
    if (!targets.length) return false;

    const opts = {
      matchCase: false,
      wholeWord: false,
      ignoreDiacritics: false,
      direction: "forward",
      ...options
    };
    const matcher = createMatcher(needle, opts);
    const isBackward = opts.direction === "backward";

    if (!this._findState || this._findState.query !== needle) {
      this._findState = { query: needle, locIndex: isBackward ? targets.length - 1 : 0, charIndex: 0 };
    }

    const startLoc = this._findState.locIndex || 0;
    const startChar = this._findState.charIndex || 0;

    for (let step = 0; step <= targets.length; step++) {
      const loc = isBackward
        ? (startLoc - step + targets.length) % targets.length
        : (startLoc + step) % targets.length;
      const targetText = String(targets[loc].text || "");
      const matches = matcher.findAll(targetText);
      if (matches.length > 0) {
        let match = null;
        if (step === 0 && startChar > 0) {
          if (isBackward) {
            const beforeMatches = matches.filter(m => m.index < startChar - needle.length);
            if (beforeMatches.length > 0) match = beforeMatches[beforeMatches.length - 1];
          } else {
            const afterMatches = matches.filter(m => m.index >= startChar);
            if (afterMatches.length > 0) match = afterMatches[0];
          }
        } else {
          match = isBackward ? matches[matches.length - 1] : matches[0];
        }

        if (match) {
          this._findState.locIndex = loc;
          this._findState.charIndex = isBackward ? match.index : match.index + match.length;
          this._findState.matchIndex = match.index;
          this._findState.matchLength = match.length;
          this._revealFindTarget(targets[loc]);
          return { ...targets[loc], index: match.index, query: needle };
        }
      }
    }
    return false;
  }

  findPrev(query, options = {}) {
    return this.findNext(query, { ...options, direction: "backward" });
  }

  replaceOne(findText, replaceText, options = {}) {
    const needle = String(findText || "").trim();
    if (!needle) return false;
    const replacement = replaceText == null ? "" : String(replaceText);
    const opts = {
      matchCase: false,
      wholeWord: false,
      ignoreDiacritics: false,
      ...options
    };
    const matcher = createMatcher(needle, opts);

    let match = null;
    if (this._findState?.query === needle && Number.isInteger(this._findState.matchIndex)) {
      const targets = this._collectFindTargets();
      const current = targets[this._findState.locIndex];
      if (current && matcher.matches(String(current.text).substr(this._findState.matchIndex, needle.length))) {
        match = { ...current, index: this._findState.matchIndex };
      }
    }
    if (!match) match = this.findNext(needle, opts);
    if (!match) return false;

    const before = this._snapshotAllSlideTexts();
    const rep = matcher.replace(match.text, replacement, false);
    this._setSlideFieldText(match.slideIndex, match.field, match.shapeId, rep.text, needle, replacement, false);
    this._pushFindReplaceUndo(before);
    this._findState = {
      query: needle,
      locIndex: this._findState?.locIndex || 0,
      charIndex: match.index + replacement.length,
      matchIndex: null,
      matchLength: 0
    };
    this._revealFindTarget(match);
    return true;
  }

  replaceAll(findText, replaceText, options = {}) {
    const needle = String(findText || "").trim();
    if (!needle) return 0;
    const replacement = replaceText == null ? "" : String(replaceText);
    const opts = {
      matchCase: false,
      wholeWord: false,
      ignoreDiacritics: false,
      ...options
    };
    const matcher = createMatcher(needle, opts);

    const before = this._snapshotAllSlideTexts();
    const targets = this._collectFindTargets();
    let count = 0;
    for (const target of targets) {
      const rep = matcher.replace(target.text, replacement, true);
      if (rep.count > 0) {
        count += rep.count;
        this._setSlideFieldText(target.slideIndex, target.field, target.shapeId, rep.text, needle, replacement, true);
      }
    }
    if (count > 0) {
      this._pushFindReplaceUndo(before);
      this.selectSlide(this.currentSlideIndex);
    }
    this._findState = { query: needle, locIndex: 0, charIndex: 0, matchIndex: null, matchLength: 0 };
    return count;
  }

  selectAllShapes() {
    const slide = this.slides[this.currentSlideIndex];
    const ids = (slide?.shapes || []).map(shape => String(shape.id));
    this.setSelectedShapes(ids);
    return true;
  }

  selectDrawingObjects() {
    const slide = this.slides[this.currentSlideIndex];
    const ids = (slide?.shapes || [])
      .filter(shape => shape.type !== "connector" && shape.diagramRole !== "connector")
      .map(shape => String(shape.id));
    this.setSelectedShapes(ids);
    return true;
  }

  selectAllForContext() {
    const active = typeof document !== "undefined" ? document.activeElement : null;
    if (active && active.isContentEditable && typeof document.execCommand === "function") {
      document.execCommand("selectAll", false, null);
      return true;
    }
    return this.selectAllShapes();
  }

  replaceSpellcheckIssue(issue, replacement) {
    if (!issue) return false;
    const source = String(issue.text ?? "");
    const nextReplacement = String(replacement ?? "");
    let next;
    if (source.slice(issue.start, issue.end) === issue.word) {
      next = source.slice(0, issue.start) + nextReplacement + source.slice(issue.end);
    } else {
      const index = source.indexOf(issue.word);
      if (index < 0) return false;
      next = source.slice(0, index) + nextReplacement + source.slice(index + issue.word.length);
    }
    const before = this._snapshotTextField(issue.field, issue.shapeId);
    if (!this._replaceInField(issue.field, issue.shapeId, source, next)) return false;
    const after = this._snapshotTextField(issue.field, issue.shapeId);
    this.undoStack.push({
      type: "text-format",
      slideIndex: this.currentSlideIndex,
      field: issue.field,
      shapeId: issue.shapeId,
      before,
      after
    });
    this.redoStack = [];
    this._syncUndoRedoState();
    this.selectSlide(this.currentSlideIndex);
    this._refreshSpellcheckRoots();
    return true;
  }

  replaceAllSpellcheckWord(word, replacement) {
    const target = this._spellcheckTools?.normalizeVietnameseWord?.(word) || "";
    if (!target) return 0;
    const nextReplacement = String(replacement ?? "");
    let count = 0;
    const issues = this.collectSpellcheckIssues();
    const seen = new Set();
    for (const issue of issues) {
      const key = `${issue.field}:${issue.shapeId || ""}`;
      if (issue.normalized !== target || seen.has(key)) continue;
      seen.add(key);
      const tokens = this._spellcheckTools?.tokenizeVietnamese?.(String(issue.text ?? "")) || [];
      let text = String(issue.text ?? "");
      for (let index = tokens.length - 1; index >= 0; index--) {
        const token = tokens[index];
        if (token.normalized !== target) continue;
        text = text.slice(0, token.start) + nextReplacement + text.slice(token.end);
        count++;
      }
      this._replaceInField(issue.field, issue.shapeId, issue.text, text);
    }
    if (count) {
      this.selectSlide(this.currentSlideIndex);
      this._refreshSpellcheckRoots();
    }
    return count;
  }

  _closeSpellcheckDialog() {
    this._spellcheckOverlay?.closeDialog?.();
    this._spellcheckOverlay = null;
  }

  async showSpellcheckDialog(options = {}) {
    options = options || {};
    if (!this._spellcheckTools) {
      await withLazyFeatureProgress("slides", "Chính tả", () => this.initializeSpellcheck());
    }
    const issues = this.collectSpellcheckIssues();
    if (typeof document === "undefined" || !document.createElement || !document.body) return issues;
    this._closeSpellcheckDialog();

    const overlay = document.createElement("div");
    overlay.className = "vno-dialog-overlay vno-slides-spellcheck-dialog";
    overlay.dataset.dialog = "slides-spellcheck";
    overlay.innerHTML = `
      <div class="vno-dialog-box" role="dialog" aria-modal="true" aria-labelledby="vno-slides-spell-title" style="width:460px;">
        <div class="vno-dialog-header">
          <strong id="vno-slides-spell-title">${this._escapeHtml(t("slidesDialogs.spellcheckTitle", "Chính tả"))}</strong>
          <button type="button" class="vno-btn vno-dialog-close-btn" aria-label="${this._escapeHtml(t("slidesDialogs.close", "Đóng"))}">&times;</button>
        </div>
        <div class="vno-dialog-body" id="vno-slides-spell-body"></div>
        <div class="vno-dialog-footer vno-spell-footer"></div>
      </div>`;

    const previousActive = document.activeElement;
    const body = overlay.querySelector("#vno-slides-spell-body");
    const footer = overlay.querySelector(".vno-spell-footer");
    let currentIndex = 0;
    let sessionIssues = issues;

    const close = () => {
      document.removeEventListener("keydown", onKey);
      overlay.remove();
      if (this._spellcheckOverlay === overlay) this._spellcheckOverlay = null;
      if (previousActive && typeof previousActive.focus === "function") {
        try { previousActive.focus(); } catch (_) {}
      }
    };
    overlay.closeDialog = close;

    const onKey = (event) => {
      if (event.key === "Escape") {
        event.preventDefault();
        close();
      } else {
        trapFocus(overlay.querySelector(".vno-dialog-box"), event);
      }
    };

    const refreshIssues = () => {
      sessionIssues = this.collectSpellcheckIssues();
      if (currentIndex >= sessionIssues.length) currentIndex = Math.max(0, sessionIssues.length - 1);
    };

    const renderComplete = (messageKey) => {
      overlay.dataset.spellcheckState = "done";
      overlay.removeAttribute("data-spell-word");
      body.innerHTML = `<p class="vno-spell-complete" role="status">${this._escapeHtml(t(messageKey, "Đã kiểm tra xong trang chiếu hiện tại. Không tìm thấy lỗi chính tả."))}</p>`;
      footer.innerHTML = `<button type="button" class="vno-btn vno-btn-primary" id="vno-slides-spell-close">${this._escapeHtml(t("slidesDialogs.spellcheckClose", "Đóng"))}</button>`;
      footer.querySelector("#vno-slides-spell-close").addEventListener("click", close);
      footer.querySelector("#vno-slides-spell-close").focus();
    };

    const renderIssue = () => {
      if (!sessionIssues.length) {
        renderComplete("slidesDialogs.spellcheckComplete");
        return;
      }
      const issue = sessionIssues[currentIndex];
      const suggestions = this.suggestSpellcheckWord(issue.word);
      overlay.dataset.spellcheckState = "issue";
      overlay.dataset.spellWord = issue.word;
      overlay.dataset.spellField = issue.field;
      if (issue.field === "title" || issue.field === "body" || issue.field === "body2") {
        this.setSelectedTarget(issue.field);
      } else if (issue.shapeId != null) {
        this.setSelectedTarget(issue.shapeId);
      }
      const suggestionOptions = suggestions.length
        ? suggestions.map((word, index) => `<option value="${this._escapeHtml(word)}" ${index === 0 ? "selected" : ""}>${this._escapeHtml(word)}</option>`).join("")
        : `<option value="">${this._escapeHtml(t("slidesDialogs.spellcheckNoSuggestions", "(Không có gợi ý gần)"))}</option>`;
      const changeTo = suggestions[0] || issue.word;
      body.innerHTML = `
        <p class="vno-spell-status" role="status">${this._escapeHtml(t("slidesDialogs.spellcheckStatus", { current: currentIndex + 1, total: sessionIssues.length }))}</p>
        <label>${this._escapeHtml(t("slidesDialogs.spellcheckNotInDictionary", "Không có trong từ điển:"))}
          <input id="vno-slides-spell-not-in-dict" class="vno-dialog-input" value="${this._escapeHtml(issue.word)}" readonly>
        </label>
        <label>${this._escapeHtml(t("slidesDialogs.spellcheckReplace", "Thay thế"))}:
          <input id="vno-slides-spell-word" class="vno-dialog-input" value="${this._escapeHtml(changeTo)}" autocomplete="off">
        </label>
        <p class="vno-spell-meta">${this._escapeHtml(t("slidesDialogs.spellcheckLocation", "Vị trí"))}: <strong id="vno-slides-spell-loc">${this._escapeHtml(issue.label)}</strong></p>
        <p class="vno-spell-context">${this._escapeHtml(t("slidesDialogs.spellcheckContext", "Nội dung"))}: <span id="vno-slides-spell-context">${this._escapeHtml(issue.text)}</span></p>
        <label>${this._escapeHtml(t("slidesDialogs.spellcheckSuggestions", "Gợi ý:"))}
          <select id="vno-slides-spell-suggestions" class="vno-select" size="${Math.min(5, Math.max(2, suggestions.length || 1))}">${suggestionOptions}</select>
        </label>`;
      footer.innerHTML = `
        <button type="button" class="vno-btn" id="vno-slides-spell-ignore">${this._escapeHtml(t("slidesDialogs.spellcheckIgnore", "Bỏ qua"))}</button>
        <button type="button" class="vno-btn" id="vno-slides-spell-ignore-all">${this._escapeHtml(t("slidesDialogs.spellcheckIgnoreAll", "Bỏ qua tất cả"))}</button>
        <button type="button" class="vno-btn" id="vno-slides-spell-add">${this._escapeHtml(t("slidesDialogs.spellcheckAdd", "Thêm vào từ điển"))}</button>
        <button type="button" class="vno-btn vno-btn-primary" id="vno-slides-spell-replace">${this._escapeHtml(t("slidesDialogs.spellcheckReplace", "Thay thế"))}</button>
        <button type="button" class="vno-btn" id="vno-slides-spell-replace-all">${this._escapeHtml(t("slidesDialogs.spellcheckReplaceAll", "Thay thế tất cả"))}</button>
        <button type="button" class="vno-btn" id="vno-slides-spell-close">${this._escapeHtml(t("slidesDialogs.spellcheckClose", "Đóng"))}</button>`;

      const wordInput = body.querySelector("#vno-slides-spell-word");
      const suggestionList = body.querySelector("#vno-slides-spell-suggestions");
      suggestionList.addEventListener("change", () => {
        if (suggestionList.value) wordInput.value = suggestionList.value;
      });
      suggestionList.addEventListener("dblclick", () => {
        if (suggestionList.value) {
          wordInput.value = suggestionList.value;
          applyReplace(false);
        }
      });

      const skipCurrent = () => {
        currentIndex += 1;
        if (currentIndex >= sessionIssues.length) renderComplete("slidesDialogs.spellcheckCompleteRemaining");
        else renderIssue();
      };

      const applyReplace = (all) => {
        const replacement = wordInput.value;
        if (!replacement) return;
        if (all) this.replaceAllSpellcheckWord(issue.word, replacement);
        else this.replaceSpellcheckIssue(issue, replacement);
        refreshIssues();
        renderIssue();
      };

      footer.querySelector("#vno-slides-spell-ignore").addEventListener("click", skipCurrent);
      footer.querySelector("#vno-slides-spell-ignore-all").addEventListener("click", () => {
        this._ensureSpellChecker().ignore(issue.word);
        this._refreshSpellcheckRoots();
        refreshIssues();
        renderIssue();
      });
      footer.querySelector("#vno-slides-spell-add").addEventListener("click", () => {
        this._ensureSpellChecker().addToPersonalDictionary(issue.word);
        this._refreshSpellcheckRoots();
        refreshIssues();
        renderIssue();
      });
      footer.querySelector("#vno-slides-spell-replace").addEventListener("click", () => applyReplace(false));
      footer.querySelector("#vno-slides-spell-replace-all").addEventListener("click", () => applyReplace(true));
      footer.querySelector("#vno-slides-spell-close").addEventListener("click", close);
      wordInput.focus();
      wordInput.select();
    };

    overlay.querySelector(".vno-dialog-close-btn").addEventListener("click", close);
    overlay.addEventListener("click", (event) => {
      if (event.target === overlay) close();
    });
    document.addEventListener("keydown", onKey);
    document.body.appendChild(overlay);
    this._spellcheckOverlay = overlay;
    renderIssue();
    return true;
  }

  _captureEditableHtml(el) {
    if (!el) return "";
    return String(el.innerHTML || "")
      .replace(/<span[^>]*data-vno-spelling-uncertain[^>]*>([\s\S]*?)<\/span>/gi, "$1")
      .replace(/<span[^>]*class="[^"]*vno-spelling-uncertain[^"]*"[^>]*>([\s\S]*?)<\/span>/gi, "$1");
  }

  _htmlLooksFormatted(html) {
    const value = String(html || "");
    return /<(b|strong|i|em|u|s|strike|font|ul|ol|li)\b/i.test(value)
      || /style\s*=\s*["'][^"']*(font-weight|font-style|text-decoration|text-shadow|color|background|font-family|font-size|text-align|line-height)/i.test(value);
  }

  _setEditableContent(el, html, plain) {
    if (!el) return;
    if (html && this._htmlLooksFormatted(html)) el.innerHTML = html;
    else el.innerText = plain || "";
  }

  _syncEditableFieldsFromDom() {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return;
    if (this.titleEl) {
      slide.title = (this.titleEl.innerText || "").normalize("NFC");
      const html = this._captureEditableHtml(this.titleEl);
      if (this._htmlLooksFormatted(html)) slide.titleHtml = html;
      else delete slide.titleHtml;
    }
    if (this.bodyEl) {
      slide.body = (this.bodyEl.innerText || "").normalize("NFC");
      const html = this._captureEditableHtml(this.bodyEl);
      if (this._htmlLooksFormatted(html)) slide.bodyHtml = html;
      else delete slide.bodyHtml;
    }
    if (this.body2El) {
      slide.body2 = (this.body2El.innerText || "").normalize("NFC");
      const html = this._captureEditableHtml(this.body2El);
      if (this._htmlLooksFormatted(html)) slide.body2Html = html;
      else delete slide.body2Html;
    }
  }

  _syncVisibleSpellcheckText() {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return;
    this._syncEditableFieldsFromDom();
    for (const root of this.shapesLayer?.querySelectorAll?.("[data-shape-text-id]") || []) {
      const shape = slide.shapes?.find(item => String(item.id) === root.dataset.shapeTextId);
      if (!shape) continue;
      shape.text = root.innerText || root.textContent || "";
      const html = this._captureEditableHtml(root);
      if (this._htmlLooksFormatted(html)) shape.textHtml = html;
      else delete shape.textHtml;
    }
    this._renderThumbnails();
  }

  /**
   * Cập nhật số lượng ký tự của Speaker Notes cho slide hiện tại.
   */
  _updateNotesCharCount() {
    if (!this.notesCharCountEl) return;
    const s = this.slides[this.currentSlideIndex];
    const len = (s && s.notes) ? s.notes.length : 0;
    this.notesCharCountEl.textContent = `${len} ký tự`;
  }

  /**
   * Bật hoặc ẩn thanh ghi chú người thuyết trình bên dưới canvas.
   * @param {boolean} [forceState]
   */
  toggleNotes(forceState) {
    if (forceState !== undefined) {
      this.isNotesVisible = !!forceState;
    } else {
      this.isNotesVisible = !this.isNotesVisible;
    }

    if (this.notesPanelEl && this.notesContentEl && this.notesToggleBtn) {
      if (this.isNotesVisible) {
        this.notesPanelEl.classList.remove("is-collapsed");
        this.notesPanelEl.classList.add("is-expanded");
        this.notesContentEl.style.display = "flex";
        this.notesToggleBtn.textContent = "▼ Thu gọn ghi chú";
        if (this.notesTextarea) this.notesTextarea.focus();
      } else {
        this.notesPanelEl.classList.add("is-collapsed");
        this.notesPanelEl.classList.remove("is-expanded");
        this.notesContentEl.style.display = "none";
        this.notesToggleBtn.textContent = "▲ Mở ghi chú";
      }
    }
    this._refitIfFitMode();
    this._syncCommandStates();
    this.options?.shell?.setStatus?.(this.isNotesVisible ? "Đã mở ngăn ghi chú." : "Đã đóng ngăn ghi chú.");
    return true;
  }

  /**
   * Đặt đối tượng đang được chọn trên canvas (title, body, hoặc shape ID).
   */
  setSelectedTarget(target, extraTargets = []) {
    this.selectedTarget = target;
    if (target == null || target === "title" || target === "body" || target === "body2") this._tableCursor = null;
    if (!this.selectedShapeIds) this.selectedShapeIds = new Set();
    this.diagramGroupSelectionId = null;
    if (target === "title" || target === "body" || target === "body2" || target == null) {
      this.selectedShapeIds.clear();
    } else {
      this.selectedShapeIds = new Set([String(target), ...(extraTargets || []).map(String)]);
    }
    this._updateSelectionUi();
    this._syncTableContext();
  }

  /**
   * Đặt danh sách các shape ID đang được chọn cùng lúc.
   * @param {Array<string|number>} shapeIds
   */
  setSelectedShapes(shapeIds = []) {
    if (!this.selectedShapeIds) this.selectedShapeIds = new Set();
    this.selectedShapeIds = new Set((shapeIds || []).map(String));
    this.selectedTarget = (shapeIds && shapeIds.length > 0) ? shapeIds[0] : null;
    this.diagramGroupSelectionId = null;
    this._updateSelectionUi();
  }

  _getDiagramGroupShapes(groupId) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide || !groupId) return [];
    return (slide.shapes || []).filter(shape => shape.diagramGroupId && shape.diagramGroupId === groupId);
  }

  getDiagramGroupBounds(groupId) {
    const shapes = this._getDiagramGroupShapes(groupId);
    if (!shapes.length) return null;
    let minX = Infinity;
    let minY = Infinity;
    let maxX = -Infinity;
    let maxY = -Infinity;
    for (const shape of shapes) {
      const x = Number.isFinite(shape.x) ? shape.x : 0;
      const y = Number.isFinite(shape.y) ? shape.y : 0;
      const w = Number.isFinite(shape.w) ? shape.w : 0;
      const h = Number.isFinite(shape.h) ? shape.h : 0;
      minX = Math.min(minX, x);
      minY = Math.min(minY, y);
      maxX = Math.max(maxX, x + w);
      maxY = Math.max(maxY, y + h);
    }
    return { x: minX, y: minY, w: maxX - minX, h: maxY - minY };
  }

  /**
   * Chọn toàn bộ sơ đồ cùng diagramGroupId (node + connector) như một đối tượng.
   * @param {string} groupId
   * @param {string|number} [primaryShapeId]
   */
  selectDiagramGroup(groupId, primaryShapeId = null) {
    const shapes = this._getDiagramGroupShapes(groupId);
    if (!shapes.length) return false;
    const ids = shapes.map(shape => String(shape.id));
    this.diagramGroupSelectionId = groupId;
    this.selectedShapeIds = new Set(ids);
    const primary = primaryShapeId && ids.includes(String(primaryShapeId))
      ? String(primaryShapeId)
      : (shapes.find(shape => shape.diagramRole === "node" || shape.type !== "connector")?.id || ids[0]);
    this.selectedTarget = primary;
    this._updateSelectionUi();
    return true;
  }

  /**
   * Click thường trên shape có diagramGroupId → chọn cả nhóm.
   * Ctrl/Shift+Click → chọn lẻ một shape trong nhóm (chỉnh vị trí từng node).
   */
  selectShapeFromUserClick(shape, event = {}) {
    if (!shape || shape.type === "connector") return false;
    if ((event.ctrlKey || event.metaKey) && shape.diagramGroupId) {
      this.diagramGroupSelectionId = null;
      this.selectedShapeIds = new Set([String(shape.id)]);
      this.selectedTarget = String(shape.id);
      this._updateSelectionUi();
      return true;
    }
    if (event.shiftKey || event.ctrlKey || event.metaKey) {
      this.diagramGroupSelectionId = null;
      const id = String(shape.id);
      const set = new Set(this.selectedShapeIds || []);
      if (set.has(id)) set.delete(id); else set.add(id);
      this.selectedShapeIds = set;
      this.selectedTarget = Array.from(set)[0] || null;
      this._updateSelectionUi();
      return true;
    }
    if (shape.groupId) {
      const slide = this.slides[this.currentSlideIndex];
      const groups = Array.isArray(slide?.groups) ? slide.groups : [];
      let rootId = shape.groupId;
      while (groups.find(group => group.id === rootId)?.parentId) {
        rootId = groups.find(group => group.id === rootId).parentId;
      }
      const groupIds = new Set([rootId]);
      let expanded = true;
      while (expanded) {
        expanded = false;
        for (const group of groups) {
          if (groupIds.has(group.parentId) && !groupIds.has(group.id)) {
            groupIds.add(group.id);
            expanded = true;
          }
        }
      }
      const ids = (slide?.shapes || []).filter(item => groupIds.has(item.groupId)).map(item => String(item.id));
      this.selectedShapeIds = new Set(ids);
      this.selectedTarget = String(shape.id);
      this._updateSelectionUi();
      return true;
    }
    if (shape.diagramGroupId) {
      return this.selectDiagramGroup(shape.diagramGroupId, shape.id);
    }
    this.setSelectedTarget(shape.id);
    return true;
  }

  _captureShapeGeometry(shape) {
    const geo = { x: shape.x, y: shape.y, w: shape.w, h: shape.h };
    if (Number.isFinite(shape.x1)) {
      geo.x1 = shape.x1;
      geo.y1 = shape.y1;
      geo.x2 = shape.x2;
      geo.y2 = shape.y2;
    }
    return geo;
  }

  _applyShapeGeometry(shape, geo) {
    if (!shape || !geo) return;
    for (const key of ["x", "y", "w", "h", "x1", "y1", "x2", "y2"]) {
      if (Number.isFinite(geo[key])) shape[key] = geo[key];
    }
  }

  _clampGroupDelta(movable, startGeometries, dx, dy) {
    let adjX = dx;
    let adjY = dy;
    let minX = Infinity;
    let minY = Infinity;
    let maxR = -Infinity;
    let maxB = -Infinity;
    for (const shape of movable) {
      const start = startGeometries.get(String(shape.id));
      if (!start) continue;
      const w = Number.isFinite(shape.w) ? shape.w : 0;
      const h = Number.isFinite(shape.h) ? shape.h : 0;
      minX = Math.min(minX, start.x + dx);
      minY = Math.min(minY, start.y + dy);
      maxR = Math.max(maxR, start.x + w + dx);
      maxB = Math.max(maxB, start.y + h + dy);
    }
    if (minX < 0) adjX += -minX;
    else if (maxR > this.slideSize.width) adjX += this.slideSize.width - maxR;
    if (minY < 0) adjY += -minY;
    else if (maxB > this.slideSize.height) adjY += this.slideSize.height - maxB;
    return { dx: adjX, dy: adjY };
  }

  _applyDiagramGroupDelta(groupId, startGeometries, dx, dy) {
    const shapes = this._getDiagramGroupShapes(groupId);
    if (!shapes.length) return { dx: 0, dy: 0 };
    const movable = shapes.filter(shape => shape.type !== "connector");
    const clamped = this._clampGroupDelta(movable, startGeometries, dx, dy);
    for (const shape of shapes) {
      const start = startGeometries.get(String(shape.id));
      if (!start) continue;
      if (shape.type === "connector" && shape.sourceId && shape.targetId) continue;
      shape.x = start.x + clamped.dx;
      shape.y = start.y + clamped.dy;
      if (Number.isFinite(start.x1)) {
        shape.x1 = start.x1 + clamped.dx;
        shape.y1 = start.y1 + clamped.dy;
        shape.x2 = start.x2 + clamped.dx;
        shape.y2 = start.y2 + clamped.dy;
        shape.x = Math.min(shape.x1, shape.x2);
        shape.y = Math.min(shape.y1, shape.y2);
        shape.w = Math.max(1, Math.abs(shape.x2 - shape.x1));
        shape.h = Math.max(1, Math.abs(shape.y2 - shape.y1));
      }
    }
    for (const shape of movable) {
      if (shape.diagramRole === "node" || shape.diagramGroupId) {
        this._updateDiagramConnectorsForNode(shape);
      }
    }
    return clamped;
  }

  _syncDiagramGroupDom(groupId) {
    if (!this.shapesLayer) return;
    const shapes = this._getDiagramGroupShapes(groupId);
    for (const shape of shapes) {
      const el = this.shapesLayer.querySelector?.(`[data-shape-id="${shape.id}"]`)
        || Array.from(this.shapesLayer.children || []).find(item => item.dataset?.shapeId === String(shape.id));
      if (!el) continue;
      if (shape.type === "connector") this._renderDiagramConnectorElement(el, shape);
      else {
        el.style.left = `${shape.x}px`;
        el.style.top = `${shape.y}px`;
      }
    }
    this._updateDiagramGroupBoundsUi();
  }

  /**
   * Di chuyển cả nhóm sơ đồ một offset, một bước Undo/Redo.
   */
  moveDiagramGroupBy(groupId, dx, dy) {
    const shapes = this._getDiagramGroupShapes(groupId);
    if (!shapes.length) return false;
    const startGeometries = new Map(shapes.map(shape => [String(shape.id), this._captureShapeGeometry(shape)]));
    const applied = this._applyDiagramGroupDelta(groupId, startGeometries, dx, dy);
    if (!applied || (applied.dx === 0 && applied.dy === 0)) return false;
    this.undoStack.push({
      type: "diagram-group-move",
      slideIndex: this.currentSlideIndex,
      diagramGroupId: groupId,
      shapes: shapes.map(shape => ({
        id: shape.id,
        from: startGeometries.get(String(shape.id)),
        to: this._captureShapeGeometry(shape)
      }))
    });
    this.redoStack = [];
    this._syncUndoRedoState();
    this._syncDiagramGroupDom(groupId);
    this._renderThumbnails();
    return true;
  }

  deleteDiagramGroup(groupId) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide || !groupId) return false;
    const removed = (slide.shapes || [])
      .map((shape, index) => ({ shape, index }))
      .filter(item => item.shape.diagramGroupId === groupId);
    if (!removed.length) return false;
    const ids = new Set(removed.map(item => String(item.shape.id)));
    slide.shapes = slide.shapes.filter(shape => !ids.has(String(shape.id)));
    this.undoStack.push({
      type: "diagram-group-delete",
      slideIndex: this.currentSlideIndex,
      diagramGroupId: groupId,
      shapes: this._cloneShapes(removed)
    });
    this.redoStack = [];
    this._syncUndoRedoState();
    this.diagramGroupSelectionId = null;
    this.selectedShapeIds = new Set();
    this.selectedTarget = null;
    this._removeDiagramGroupBounds();
    this._renderShapesLayer();
    return true;
  }

  deleteSelectedShapes() {
    if (this.diagramGroupSelectionId) {
      return this.deleteDiagramGroup(this.diagramGroupSelectionId);
    }
    if (!this.selectedShapeIds || this.selectedShapeIds.size === 0) return false;
    if (this.selectedShapeIds.size === 1) {
      return this.deleteShape(Array.from(this.selectedShapeIds)[0]);
    }
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    const selectedIds = new Set(this.selectedShapeIds);
    const extraConnectorIds = new Set();
    for (const shape of slide.shapes || []) {
      if (shape.diagramRole === "connector" && (
        selectedIds.has(String(shape.sourceId)) || selectedIds.has(String(shape.targetId))
      )) extraConnectorIds.add(String(shape.id));
    }
    const toRemove = new Set([...selectedIds, ...extraConnectorIds]);
    const removed = (slide.shapes || []).filter(shape => toRemove.has(String(shape.id)));
    if (!removed.length) return false;
    slide.shapes = slide.shapes.filter(shape => !toRemove.has(String(shape.id)));
    this.undoStack.push({
      type: "shapes-delete",
      slideIndex: this.currentSlideIndex,
      shapes: this._cloneShapes(removed)
    });
    this.redoStack = [];
    this._syncUndoRedoState();
    this.selectedShapeIds = new Set();
    this.selectedTarget = null;
    this._renderShapesLayer();
    const remaining = (slide.shapes || []).filter(s => s.type !== "connector");
    if (remaining.length > 0) {
      const nextShape = remaining[0];
      this.setSelectedTarget(nextShape.id);
      const nextEl = this.shapesLayer?.querySelector(`[data-shape-id="${nextShape.id}"]`);
      nextEl?.focus?.();
    } else {
      this.canvasEl?.focus?.();
    }
    return true;
  }

  duplicateSelectedShapes() {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide || !this.selectedShapeIds || this.selectedShapeIds.size === 0) return false;
    const allShapes = slide.shapes || [];
    const selected = allShapes.filter(s => this.selectedShapeIds.has(String(s.id)) && s.type !== "connector");
    if (!selected.length) return false;

    const clones = this._cloneShapes(selected);
    const newIds = [];
    clones.forEach((clone) => {
      clone.id = Date.now() + Math.floor(Math.random() * 10000);
      clone.x = Math.min(this.slideSize.width - (clone.w || 50), (clone.x || 0) + 20);
      clone.y = Math.min(this.slideSize.height - (clone.h || 50), (clone.y || 0) + 20);
      newIds.push(clone.id);
      slide.shapes.push(clone);
      this.undoStack.push({ type: "shape-add", slideIndex: this.currentSlideIndex, shape: { ...clone } });
    });
    this.redoStack = [];
    this._syncUndoRedoState();
    this.setSelectedShapes(newIds);
    this._renderShapesLayer();
    const firstNew = this.shapesLayer?.querySelector(`[data-shape-id="${newIds[0]}"]`);
    firstNew?.focus?.();
    return true;
  }

  _removeDiagramGroupBounds() {
    const el = this.diagramGroupBoundsEl;
    if (el?.parentNode) el.parentNode.removeChild(el);
    this.diagramGroupBoundsEl = null;
    const host = this.canvasEl || this.shapesLayer;
    if (host?.querySelectorAll) {
      host.querySelectorAll(".vno-diagram-group-bounds").forEach(node => {
        if (node.parentNode) node.parentNode.removeChild(node);
      });
    }
  }

  _updateDiagramGroupBoundsUi() {
    this._removeDiagramGroupBounds();
    if (!this.diagramGroupSelectionId) return;
    const host = this.canvasEl || this.shapesLayer;
    if (!host || typeof document === "undefined" || !document.createElement) return;
    const bounds = this.getDiagramGroupBounds(this.diagramGroupSelectionId);
    if (!bounds) return;
    const pad = 8;
    const box = document.createElement("div");
    box.className = "vno-diagram-group-bounds";
    box.dataset.diagramGroupId = String(this.diagramGroupSelectionId);
    box.setAttribute?.("aria-label", "Nhóm sơ đồ đang chọn");
    box.style.cssText = `position:absolute;left:${bounds.x - pad}px;top:${bounds.y - pad}px;width:${bounds.w + pad * 2}px;height:${bounds.h + pad * 2}px;border:2px dashed #16a34a;background:rgba(22,163,74,0.06);pointer-events:none;z-index:24;box-sizing:border-box;border-radius:6px;`;
    const delBtn = document.createElement("button");
    delBtn.type = "button";
    delBtn.className = "vno-shape-delete-btn vno-diagram-group-delete-btn";
    delBtn.title = "Xóa cả nhóm sơ đồ";
    delBtn.setAttribute?.("aria-label", "Xóa cả nhóm sơ đồ");
    delBtn.textContent = "×";
    delBtn.style.cssText = "pointer-events:auto;left:-10px;top:-10px;";
    delBtn.addEventListener("click", (event) => {
      event.stopPropagation();
      this.deleteDiagramGroup(this.diagramGroupSelectionId);
    });
    box.appendChild(delBtn);
    host.appendChild(box);
    this.diagramGroupBoundsEl = box;
  }

  _updateSelectionUi() {
    this._syncShapeFormatContext?.();
    this._renderSelectionPane?.();
    if (this.titleEl?.classList) {
      if (this.selectedTarget === "title") this.titleEl.classList.add("is-selected");
      else this.titleEl.classList.remove("is-selected");
    }
    if (this.bodyEl?.classList) {
      if (this.selectedTarget === "body") this.bodyEl.classList.add("is-selected");
      else this.bodyEl.classList.remove("is-selected");
    }
    if (this.body2El?.classList) {
      if (this.selectedTarget === "body2") this.body2El.classList.add("is-selected");
      else this.body2El.classList.remove("is-selected");
    }
    if (this.shapesLayer) {
      const items = this.shapesLayer.querySelectorAll?.(".vno-slide-shape-item") || [];
      const slide = this.slides[this.currentSlideIndex];
      const shapes = (slide && slide.shapes) || [];
      const groupSelected = !!this.diagramGroupSelectionId;
      items.forEach((item, idx) => {
        const sh = shapes[idx];
        const isSel = sh && (this.selectedShapeIds?.has(String(sh.id)) || String(this.selectedTarget) === String(sh.id));
        if (isSel) {
          item.classList.add("is-selected");
          if (groupSelected && sh.diagramGroupId === this.diagramGroupSelectionId) {
            item.classList.add("is-diagram-group-member");
            this._removeShapeSelectionHandles(item);
          } else {
            item.classList.remove("is-diagram-group-member");
            this._ensureShapeSelectionHandles(item, sh);
          }
        } else {
          item.classList.remove("is-selected");
          item.classList.remove("is-diagram-group-member");
          this._removeShapeSelectionHandles(item);
        }
      });
    }
    this._updateDiagramGroupBoundsUi();
    this._syncCommandStates();
  }

  /**
   * Cấu hình hiệu ứng xuất hiện (entrance animation) cho một đối tượng.
   * @param {"title"|"body"|"body2"|number|string} target
   * @param {{ type: string, duration?: number, delay?: number }} animationConfig
   */
  setObjectAnimation(target, animationConfig) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    const previous = this._getAnimationConfig(slide, target) || {};
    const undoBefore = this._snapshotSlideAnimations(slide);
    const cfg = {
      type: animationConfig?.type || "none",
      duration: parseInt(animationConfig?.duration, 10) || 500,
      delay: parseInt(animationConfig?.delay, 10) || 0,
      direction: ["left", "right", "top", "bottom"].includes(animationConfig?.direction)
        ? animationConfig.direction
        : (previous.direction || "bottom")
    };
    const start = this._normalizeAnimationStart(animationConfig?.start ?? previous.start);
    if (start) cfg.start = start;
    const keptTrigger = animationConfig?.trigger ?? previous.trigger;
    if (keptTrigger != null && keptTrigger !== "") cfg.trigger = keptTrigger;
    if (cfg.type !== "none") {
      cfg.order = Number.isFinite(animationConfig?.order)
        ? animationConfig.order
        : (Number.isFinite(previous.order) ? previous.order : this._nextAnimationOrder(slide, target));
    }

    if (target === "title") {
      slide.titleAnimation = cfg;
    } else if (target === "body") {
      slide.bodyAnimation = cfg;
    } else if (target === "body2") {
      slide.body2Animation = cfg;
    } else {
      const shape = (slide.shapes || []).find(s => String(s.id) === String(target));
      if (shape) {
        shape.animation = cfg;
      } else {
        slide.titleAnimation = cfg;
      }
    }
    if (JSON.stringify(undoBefore) !== JSON.stringify(this._snapshotSlideAnimations(slide))) this._pushAnimationUndo(undoBefore);
    this._renderShapesLayer();
    this._renderAnimationPane();
    return true;
  }

  /**
   * Lấy cấu hình animation hiện tại của đối tượng.
   */
  getObjectAnimation(target) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return { type: "none", duration: 500, delay: 0 };
    if (target === "title") {
      return slide.titleAnimation || { type: "none", duration: 500, delay: 0 };
    } else if (target === "body") {
      return slide.bodyAnimation || { type: "none", duration: 500, delay: 0 };
    } else if (target === "body2") {
      return slide.body2Animation || { type: "none", duration: 500, delay: 0 };
    } else {
      const shape = (slide.shapes || []).find(s => String(s.id) === String(target));
      return (shape && shape.animation) || { type: "none", duration: 500, delay: 0 };
    }
  }

  _isActiveAnimation(animation) {
    return !!(animation && animation.type && animation.type !== "none");
  }

  _normalizeAnimationStart(value) {
    if (value === "withPrevious" || value === "with-previous") return "withPrevious";
    if (value === "afterPrevious" || value === "after-previous") return "afterPrevious";
    if (value === "onClick" || value === "on-click") return "onClick";
    return "onClick";
  }

  /** slotId = "<đối tượng>" (hiệu ứng đầu) hoặc "<đối tượng>#k" (hiệu ứng thêm thứ k, k >= 1). */
  _splitAnimationSlot(slotId) {
    const match = String(slotId).match(/^(.*)#(\d+)$/);
    return match ? { target: match[1], k: Number(match[2]) } : { target: String(slotId), k: 0 };
  }

  /** Mảng hiệu ứng thêm của một đối tượng (tạo mới khi create = true); null nếu chưa có. */
  _extraAnimationsOf(slide, target, create = false) {
    if (!slide) return null;
    if (target === "title" || target === "body" || target === "body2") {
      if (create) { slide.extraAnimations = slide.extraAnimations || {}; slide.extraAnimations[target] = slide.extraAnimations[target] || []; }
      return slide.extraAnimations?.[target] || null;
    }
    const shape = (slide.shapes || []).find((item) => String(item.id) === String(target));
    if (!shape) return null;
    if (create) shape.extraAnimations = shape.extraAnimations || [];
    return shape.extraAnimations || null;
  }

  _getAnimationConfig(slide, slotId) {
    if (!slide) return null;
    const { target: slotTarget, k } = this._splitAnimationSlot(slotId);
    if (k > 0) return this._extraAnimationsOf(slide, slotTarget)?.[k - 1] || null;
    const target = slotTarget;
    if (target === "title") return slide.titleAnimation || null;
    if (target === "body") return slide.bodyAnimation || null;
    if (target === "body2") return slide.body2Animation || null;
    const shape = (slide.shapes || []).find((item) => String(item.id) === String(target));
    return shape?.animation || null;
  }

  _nextAnimationOrder(slide, exceptTarget) {
    const max = this.collectSlideAnimations(slide)
      .filter((item) => String(item.target) !== String(exceptTarget))
      .reduce((acc, item) => Math.max(acc, Number.isFinite(item.order) ? item.order : acc), -1);
    return max + 1;
  }

  /** <optgroup> Vào / Nhấn mạnh / Thoát cho danh sách chọn hiệu ứng. */
  _animationTypeOptionsHtml(currentType) {
    const groups = [
      ["entrance", t("slidesDialogs.animGroupEntrance", "Vào")],
      ["emphasis", t("slidesDialogs.animGroupEmphasis", "Nhấn mạnh")],
      ["exit", t("slidesDialogs.animGroupExit", "Thoát")]
    ];
    const current = animationEffect(currentType)?.id;
    return groups.map(([cls, label]) => `<optgroup label="${label}">${animationEffectsOfClass(cls)
      .map((effect) => `<option value="${effect.id}" ${current === effect.id ? "selected" : ""}>${this._animationTypeLabel(effect.id)}</option>`)
      .join("")}</optgroup>`).join("");
  }

  _animationTypeLabel(type) {
    switch (type) {
      case "spin":
        return t("slidesDialogs.animSpin", "Xoay tròn (nhấn mạnh)");
      case "growShrink":
        return t("slidesDialogs.animGrowShrink", "Phóng to / thu nhỏ (nhấn mạnh)");
      case "pulse":
        return t("slidesDialogs.animPulse", "Nhịp đập (nhấn mạnh)");
      case "fadeOut":
        return t("slidesDialogs.animFadeOut", "Mờ dần ra (thoát)");
      case "flyOut":
        return t("slidesDialogs.animFlyOut", "Bay ra (thoát)");
      case "zoomOut":
        return t("slidesDialogs.animZoomOut", "Thu nhỏ ra (thoát)");
      case "disappear":
        return t("slidesDialogs.animDisappear", "Biến mất (thoát)");
      case "fadeIn":
      case "fade":
        return t("slidesDialogs.animFadeIn", "Mờ dần xuất hiện (Fade In)");
      case "flyIn":
      case "fly":
        return t("slidesDialogs.animFlyIn", "Bay từ dưới lên (Fly In)");
      case "zoomIn":
      case "zoom":
        return t("slidesDialogs.animZoomIn", "Thu phóng xuất hiện (Zoom In)");
      case "bounceIn":
      case "bounce":
        return t("slidesDialogs.animBounceIn", "Nảy nhẹ xuất hiện (Bounce In)");
      case "slideLeft":
      case "slide":
        return t("slidesDialogs.animSlideLeft", "Trượt từ trái sang (Slide Left)");
      default:
        return type || t("slidesDialogs.noAnimation", "Không có hiệu ứng");
    }
  }

  _animationObjectLabel(slide, target) {
    const clip = (text) => String(text || "").replace(/\s+/g, " ").trim().substring(0, 28);
    if (target === "title") {
      const preview = clip(slide?.title);
      return preview
        ? `${t("slidesDialogs.targetTitle", "Tiêu đề")} ("${preview}")`
        : t("slidesDialogs.targetTitle", "Tiêu đề");
    }
    if (target === "body") {
      const preview = clip(slide?.body);
      const base = (slide?.layoutType === "two-content")
        ? t("slidesDialogs.targetCol1", "Nội dung cột 1")
        : t("slidesDialogs.targetBody", "Nội dung");
      return preview ? `${base} ("${preview}")` : base;
    }
    if (target === "body2") {
      const preview = clip(slide?.body2);
      const base = t("slidesDialogs.targetCol2", "Nội dung cột 2");
      return preview ? `${base} ("${preview}")` : base;
    }
    const shapes = slide?.shapes || [];
    const shape = shapes.find((item) => String(item.id) === String(target));
    if (!shape) return String(target);
    const preview = clip(shape.text || shape.title);
    if (preview) return preview;
    const idx = shapes.indexOf(shape) + 1;
    if (shape.type === "image") return `${t("slidesDialogs.shapeImage", "Hình ảnh")} #${idx}`;
    if (shape.type === "ellipse") return `${t("slidesDialogs.shapeEllipse", "Hình elip")} #${idx}`;
    if (shape.type === "wordart") return t("slidesDialogs.shapeWordArt", "Chữ nghệ thuật");
    if (shape.type === "chart") return t("slidesDialogs.shapeChart", "Biểu đồ");
    if (shape.type === "table") return t("slidesDialogs.shapeTable", "Bảng");
    if (shape.type === "textbox" || shape.type === "text") return t("slidesDialogs.shapeTextBox", "Hộp văn bản");
    return `${t("slidesDialogs.shapeRectangle", "Hình chữ nhật")} #${idx}`;
  }

  /**
   * Danh sách hiệu ứng đang gắn trên một trang, theo thứ tự chạy.
   * Model hiện có lưu animation trên từng đối tượng (title/body/body2/shape),
   * không có mảng slide.animations — pane dựng list từ các trường đó.
   */
  collectSlideAnimations(slide) {
    const current = slide || this.slides[this.currentSlideIndex];
    if (!current) return [];
    const layout = current.layoutType || "title-content";
    const slots = [];
    const pushWithExtras = (target, animation, defaultIndex) => {
      slots.push({ target, slotId: String(target), animation, defaultIndex });
      (this._extraAnimationsOf(current, target) || []).forEach((extra, i) => {
        if (this._isActiveAnimation(extra)) slots.push({ target, slotId: `${target}#${i + 1}`, animation: extra, defaultIndex: defaultIndex + 0.001 * (i + 1) });
      });
    };
    if (layout !== "blank" && this._isActiveAnimation(current.titleAnimation)) {
      pushWithExtras("title", current.titleAnimation, 0);
    }
    if (layout !== "blank" && layout !== "title-only" && this._isActiveAnimation(current.bodyAnimation)) {
      pushWithExtras("body", current.bodyAnimation, 1);
    }
    if (layout === "two-content" && this._isActiveAnimation(current.body2Animation)) {
      pushWithExtras("body2", current.body2Animation, 2);
    }
    (current.shapes || []).forEach((shape, idx) => {
      if (!this._isActiveAnimation(shape.animation) || shape.type === "connector") return;
      pushWithExtras(shape.id, shape.animation, 100 + idx);
    });
    slots.sort((a, b) => {
      const orderA = Number.isFinite(a.animation.order) ? a.animation.order : a.defaultIndex;
      const orderB = Number.isFinite(b.animation.order) ? b.animation.order : b.defaultIndex;
      if (orderA !== orderB) return orderA - orderB;
      return a.defaultIndex - b.defaultIndex;
    });
    return slots.map((slot, index) => ({
      index,
      target: slot.target,
      slotId: slot.slotId,
      trigger: this._validAnimationTrigger(current, slot.animation),
      type: slot.animation.type,
      duration: parseInt(slot.animation.duration, 10) || 500,
      delay: parseInt(slot.animation.delay, 10) || 0,
      direction: slot.animation.direction || "bottom",
      start: this._normalizeAnimationStart(slot.animation.start),
      order: Number.isFinite(slot.animation.order) ? slot.animation.order : index,
      label: this._animationObjectLabel(current, slot.target),
      typeLabel: this._animationTypeLabel(slot.animation.type) + (this._validAnimationTrigger(current, slot.animation)
        ? ` — ${t("slidesDialogs.animTriggerSuffix", "khi bấm")} "${this._animationObjectLabel(current, this._validAnimationTrigger(current, slot.animation))}"`
        : "")
    }));
  }

  /** Trigger hợp lệ = hình kích hoạt còn tồn tại trên trang và khác chính đối tượng; ngược lại null. */
  _validAnimationTrigger(slide, animation) {
    const trigger = animation?.trigger;
    if (trigger == null || trigger === "") return null;
    return (slide?.shapes || []).some((shape) => String(shape.id) === String(trigger)) ? String(trigger) : null;
  }

  /** Hiệu ứng chạy khi bấm vào một hình khác: Map đối tượng -> [{ id: hình kích hoạt, css, entrance }]. */
  _triggeredAnimationsByTarget(slide) {
    const groups = new Map();
    for (const item of this.collectSlideAnimations(slide)) {
      if (!item.trigger || item.target === "title" || item.target === "body" || item.target === "body2") continue;
      const key = String(item.target);
      const list = groups.get(key) || [];
      let group = list.find((entry) => entry.id === item.trigger);
      if (!group) { group = { id: item.trigger, items: [] }; list.push(group); }
      group.items.push(item);
      groups.set(key, list);
    }
    for (const list of groups.values()) {
      for (const group of list) {
        const css = group.items.map((entry) => animationInlineCss(entry.type, entry.duration, entry.delay, entry.direction)).filter(Boolean);
        group.css = css.length > 1 ? this._combineAnimationCss(css) : (css[0] || "");
        group.entrance = animationClassOf(group.items[0].type) === "entrance";
        delete group.items;
      }
    }
    return groups;
  }

  /**
   * Timeline chạy thật khi F5: delay CSS được tính từ thứ tự + kiểu bắt đầu,
   * không chỉ thứ tự hiển thị trong pane.
   */
  getAnimationTimeline(slide) {
    const list = this.collectSlideAnimations(slide).filter((item) => !item.trigger);
    let cursor = 0;
    let previousDuration = 0;
    return list.map((item, index) => {
      let playDelay;
      if (index === 0) {
        playDelay = item.delay || 0;
      } else if (item.start === "withPrevious") {
        playDelay = cursor;
      } else {
        playDelay = cursor + previousDuration;
      }
      cursor = playDelay;
      previousDuration = item.duration || 500;
      return { ...item, playDelay };
    });
  }

  /** Mục timeline ĐẦU của mỗi đối tượng; các hiệu ứng thêm của cùng đối tượng nằm trong `extras`. */
  _timelineByTarget(slide) {
    const map = new Map();
    for (const item of this.getAnimationTimeline(slide)) {
      const key = String(item.target);
      if (map.has(key)) map.get(key).extras.push(item);
      else map.set(key, { ...item, extras: [] });
    }
    return map;
  }

  /** CSS inline gộp mọi hiệu ứng của một đối tượng (animation: a, b) khi trình chiếu/xem trước. */
  _timelineItemStyle(item) {
    if (!item) return "";
    const css = [item, ...(item.extras || [])]
      .map((entry) => animationInlineCss(entry.type, entry.duration, entry.playDelay, entry.direction))
      .filter(Boolean);
    return css.length > 1 ? this._combineAnimationCss(css) : (css[0] || "");
  }

  _combineAnimationCss(list) {
    const props = new Map();
    const animations = [];
    list.forEach((css, index) => {
      for (const declaration of css.split(";")) {
        const at = declaration.indexOf(":");
        if (at < 0) continue;
        const name = declaration.slice(0, at).trim();
        const value = declaration.slice(at + 1).trim();
        if (!name) continue;
        if (name === "animation") animations.push(value);
        else if (name === "opacity") { if (index === 0) props.set(name, value); } // chỉ ẩn sẵn khi hiệu ứng đầu là hiệu ứng vào
        else if (!props.has(name)) props.set(name, value);
      }
    });
    return `${[...props].map(([name, value]) => `${name}:${value};`).join("")}animation:${animations.join(", ")};`;
  }

  _animationInlineStyle(animation, playDelay) {
    if (!this._isActiveAnimation(animation)) return "";
    const dur = animation.duration || 500;
    const del = playDelay != null ? playDelay : (animation.delay || 0);
    return animationInlineCss(animation.type, dur, del, animation.direction);
  }

  _snapshotSlideAnimations(slide) {
    return {
      titleAnimation: slide?.titleAnimation ? { ...slide.titleAnimation } : undefined,
      bodyAnimation: slide?.bodyAnimation ? { ...slide.bodyAnimation } : undefined,
      body2Animation: slide?.body2Animation ? { ...slide.body2Animation } : undefined,
      extraAnimations: slide?.extraAnimations ? JSON.parse(JSON.stringify(slide.extraAnimations)) : undefined,
      shapes: (slide?.shapes || []).map((shape) => ({
        id: shape.id,
        animation: shape.animation ? { ...shape.animation } : undefined,
        extraAnimations: shape.extraAnimations ? shape.extraAnimations.map((item) => ({ ...item })) : undefined
      }))
    };
  }

  _restoreSlideAnimations(slide, snapshot) {
    if (!slide || !snapshot) return;
    slide.titleAnimation = snapshot.titleAnimation ? { ...snapshot.titleAnimation } : undefined;
    slide.bodyAnimation = snapshot.bodyAnimation ? { ...snapshot.bodyAnimation } : undefined;
    slide.body2Animation = snapshot.body2Animation ? { ...snapshot.body2Animation } : undefined;
    slide.extraAnimations = snapshot.extraAnimations ? JSON.parse(JSON.stringify(snapshot.extraAnimations)) : undefined;
    const byId = new Map((snapshot.shapes || []).map((item) => [String(item.id), item]));
    (slide.shapes || []).forEach((shape) => {
      const saved = byId.get(String(shape.id));
      shape.animation = saved?.animation ? { ...saved.animation } : undefined;
      shape.extraAnimations = saved?.extraAnimations ? saved.extraAnimations.map((item) => ({ ...item })) : undefined;
    });
  }

  _pushAnimationUndo(before) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return;
    this.undoStack.push({
      type: "animations",
      slideIndex: this.currentSlideIndex,
      before,
      after: this._snapshotSlideAnimations(slide)
    });
    this.redoStack = [];
    this._syncUndoRedoState();
  }

  _assignAnimationOrders(slide, orderedTargets) {
    orderedTargets.forEach((target, index) => {
      const cfg = this._getAnimationConfig(slide, target);
      if (cfg) cfg.order = index;
    });
  }

  moveSlideAnimation(index, direction) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    const list = this.collectSlideAnimations(slide);
    const next = index + direction;
    if (next < 0 || next >= list.length) return false;
    const before = this._snapshotSlideAnimations(slide);
    const reordered = list.map((item) => item.slotId);
    const swapped = reordered[index];
    reordered[index] = reordered[next];
    reordered[next] = swapped;
    this._assignAnimationOrders(slide, reordered);
    this._pushAnimationUndo(before);
    this._renderAnimationPane(next);
    this._renderShapesLayer();
    return true;
  }

  removeSlideAnimation(index) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    const list = this.collectSlideAnimations(slide);
    const item = list[index];
    if (!item) return false;
    const before = this._snapshotSlideAnimations(slide);
    const { k } = this._splitAnimationSlot(item.slotId);
    const extras = this._extraAnimationsOf(slide, item.target);
    if (k > 0 && extras) {
      extras.splice(k - 1, 1);
    } else {
      // Xóa hiệu ứng đầu: hiệu ứng thêm đầu tiên (nếu có) lên làm hiệu ứng chính.
      const promoted = extras && extras.length ? extras.shift() : { type: "none", duration: 500, delay: 0 };
      if (item.target === "title") slide.titleAnimation = promoted;
      else if (item.target === "body") slide.bodyAnimation = promoted;
      else if (item.target === "body2") slide.body2Animation = promoted;
      else {
        const shape = (slide.shapes || []).find((entry) => String(entry.id) === String(item.target));
        if (shape) shape.animation = promoted;
      }
    }
    const remainingCount = list.length - 1;
    const nextFocus = remainingCount > 0 ? Math.min(index, remainingCount - 1) : "close";
    this._assignAnimationOrders(slide, this.collectSlideAnimations(slide).map((entry) => entry.slotId));
    this._pushAnimationUndo(before);
    this._renderAnimationPane(nextFocus);
    this._renderShapesLayer();
    return true;
  }

  setSlideAnimationStart(index, start) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    const list = this.collectSlideAnimations(slide);
    const item = list[index];
    const cfg = item ? this._getAnimationConfig(slide, item.slotId) : null;
    if (!cfg) return false;
    const normalized = this._normalizeAnimationStart(start);
    if (cfg.start === normalized) return true;
    const before = this._snapshotSlideAnimations(slide);
    cfg.start = normalized;
    this._pushAnimationUndo(before);
    this._renderAnimationPane();
    return true;
  }

  _selectedAnimationTarget() {
    const target = this.selectedTarget;
    if (target == null) return null;
    return target;
  }

  /**
   * Tab Hoạt hình: đổi kiểu / bắt đầu / thời lượng / trễ cho đối tượng đang chọn.
   * `allowCreate` = true (chọn kiểu hiệu ứng) được tạo hiệu ứng mới; các thuộc tính thời gian cần hiệu ứng có sẵn.
   */
  updateSelectedAnimation(patch, allowCreate = false) {
    const target = this._selectedAnimationTarget();
    if (target == null) return false;
    const slide = this.slides[this.currentSlideIndex];
    const existing = this._getAnimationConfig(slide, target);
    if (!allowCreate && !this._isActiveAnimation(existing)) return false;
    const base = existing && this._isActiveAnimation(existing) ? { ...existing } : { type: "none", duration: 500, delay: 0 };
    return this.setObjectAnimation(target, { ...base, ...patch });
  }

  /**
   * Thêm hoạt ảnh: thêm MỘT hiệu ứng nữa cho đối tượng đang chọn (ví dụ Vào rồi Thoát), xếp cuối chuỗi.
   * Đối tượng chưa có hiệu ứng thì hiệu ứng này thành hiệu ứng đầu.
   */
  addObjectAnimation(patch) {
    const target = this._selectedAnimationTarget();
    if (target == null) return false;
    const slide = this.slides[this.currentSlideIndex];
    if (!slide || !patch?.type || patch.type === "none") return false;
    const primary = this._getAnimationConfig(slide, target);
    if (!this._isActiveAnimation(primary)) return this.setObjectAnimation(target, { duration: 500, delay: 0, ...patch });
    const before = this._snapshotSlideAnimations(slide);
    const extras = this._extraAnimationsOf(slide, target, true);
    extras.push({
      type: patch.type,
      duration: parseInt(patch.duration, 10) || 500,
      delay: parseInt(patch.delay, 10) || 0,
      direction: ["left", "right", "top", "bottom"].includes(patch.direction) ? patch.direction : "bottom",
      start: this._normalizeAnimationStart(patch.start),
      order: this._nextAnimationOrder(slide, null)
    });
    this._pushAnimationUndo(before);
    this._renderShapesLayer();
    this._renderAnimationPane();
    return true;
  }

  /** Kích hoạt: hiệu ứng (slotId) chạy khi bấm vào hình `triggerId`; triggerId rỗng = bỏ kích hoạt (chạy theo thứ tự). */
  setAnimationTrigger(slotId, triggerId) {
    const slide = this.slides[this.currentSlideIndex];
    const cfg = this._getAnimationConfig(slide, slotId);
    if (!slide || !this._isActiveAnimation(cfg)) return false;
    const next = triggerId == null || triggerId === "" ? undefined : String(triggerId);
    if (next !== undefined && String(this._splitAnimationSlot(slotId).target) === next) return false;
    if ((cfg.trigger == null ? undefined : String(cfg.trigger)) === next) return true;
    const before = this._snapshotSlideAnimations(slide);
    if (next === undefined) delete cfg.trigger; else cfg.trigger = next;
    this._pushAnimationUndo(before);
    this._renderShapesLayer();
    this._renderAnimationPane();
    return true;
  }

  /** Hộp thoại Kích hoạt cho hiệu ứng đang chọn trong Ngăn hoạt hình (hoặc hiệu ứng đầu của đối tượng đang chọn). */
  openAnimationTriggerDialog() {
    if (typeof document === "undefined") return false;
    const slide = this.slides[this.currentSlideIndex];
    const items = this.collectSlideAnimations(slide);
    let slotId = null;
    if (this.isAnimationPaneVisible && Number.isInteger(this._activeAnimationIndex) && items[this._activeAnimationIndex]) slotId = items[this._activeAnimationIndex].slotId;
    else if (this.selectedTarget != null && this._isActiveAnimation(this._getAnimationConfig(slide, this.selectedTarget))) slotId = String(this.selectedTarget);
    if (slotId == null) return false;
    const item = items.find((entry) => entry.slotId === slotId);
    const candidates = (slide.shapes || []).filter((shape) => String(shape.id) !== String(item.target) && shape.type !== "connector");
    const previousFocused = document.activeElement;
    const overlay = document.createElement("div");
    overlay.className = "vno-dialog-overlay";
    const options = [`<option value="">${t("slidesDialogs.triggerNone", "Khi bấm chuột (theo thứ tự trang chiếu)")}</option>`]
      .concat(candidates.map((shape) => `<option value="${this._escapeShapeText(String(shape.id))}" ${String(item.trigger) === String(shape.id) ? "selected" : ""}>${this._escapeShapeText(`${t("slidesDialogs.triggerOnClickOf", "Khi bấm vào")}: ${this._animationObjectLabel(slide, shape.id)}`)}</option>`)).join("");
    overlay.innerHTML = `
      <div class="vno-dialog-box" role="dialog" aria-modal="true" aria-labelledby="vno-trigger-title" style="width:min(480px,calc(100vw - 32px));">
        <div class="vno-dialog-header"><span id="vno-trigger-title">${t("slidesDialogs.triggerTitle", "Kích hoạt hiệu ứng")}</span><button type="button" class="vno-btn vno-dialog-close-btn" aria-label="${t("slidesDialogs.close", "Đóng")}">&times;</button></div>
        <div class="vno-dialog-body" style="display:grid;gap:12px;">
          <p style="margin:0;font-size:12px;color:var(--vno-text-secondary,#475569);">${this._escapeShapeText(`${item.label} — ${item.typeLabel}`)}</p>
          <label for="vno-trigger-select" style="font-weight:600;">${t("slidesDialogs.triggerLabel", "Hiệu ứng này chạy")}</label>
          <select id="vno-trigger-select" class="vno-select">${options}</select>
          <p style="margin:0;font-size:12px;color:var(--vno-text-secondary,#475569);">${t("slidesDialogs.triggerHint", "Chọn một hình để hiệu ứng chỉ chạy khi bấm vào hình đó lúc trình chiếu.")}</p>
        </div>
        <div class="vno-dialog-footer"><button type="button" class="vno-btn" id="vno-trigger-cancel">${t("slidesDialogs.cancel", "Hủy")}</button><button type="button" class="vno-btn vno-btn-primary" id="vno-trigger-apply">${t("slidesDialogs.apply", "Áp dụng")}</button></div>
      </div>`;
    const close = () => { overlay.remove(); document.removeEventListener("keydown", onKey); previousFocused?.focus?.(); };
    const apply = () => { this.setAnimationTrigger(slotId, overlay.querySelector("#vno-trigger-select")?.value || ""); close(); };
    const onKey = (event) => {
      if (event.key === "Escape") { event.preventDefault(); close(); }
      else if (event.key === "Enter" && event.target?.tagName !== "BUTTON") { event.preventDefault(); apply(); }
    };
    document.addEventListener("keydown", onKey);
    overlay.addEventListener("click", (event) => { if (event.target === overlay) close(); });
    overlay.querySelector(".vno-dialog-close-btn")?.addEventListener("click", close);
    overlay.querySelector("#vno-trigger-cancel")?.addEventListener("click", close);
    overlay.querySelector("#vno-trigger-apply")?.addEventListener("click", apply);
    document.body.appendChild(overlay);
    overlay.querySelector("#vno-trigger-select")?.focus();
    return true;
  }

  /**
   * Sao chép hoạt ảnh (hai lần nhấn): lần 1 lấy hiệu ứng của đối tượng đang chọn, lần 2 áp lên đối tượng đang chọn
   * (có thể ở trang khác). Hiệu ứng mới xếp cuối chuỗi hoạt ảnh của trang đích; một bước hoàn tác.
   */
  animationPainter() {
    const target = this._selectedAnimationTarget();
    if (target == null) return false;
    const slide = this.slides[this.currentSlideIndex];
    const say = (message) => this.options?.shell?.setStatus?.(message);
    if (!this._animationPainterSource) {
      const config = this._getAnimationConfig(slide, target);
      if (!this._isActiveAnimation(config)) return false;
      this._animationPainterSource = { ...config };
      say("Đã lấy hiệu ứng. Chọn đối tượng đích rồi nhấn lại Sao chép hoạt ảnh.");
      return true;
    }
    const { order: _order, ...source } = this._animationPainterSource;
    this._animationPainterSource = null;
    const applied = this.setObjectAnimation(target, source);
    say(applied ? "Đã dán hiệu ứng lên đối tượng đang chọn." : "Không dán được hiệu ứng.");
    return applied;
  }

  /** Xem trước: chạy lần lượt các hiệu ứng của trang theo timeline (bắt đầu/trễ) rồi trả đối tượng về nguyên trạng. */
  previewSlideAnimations() {
    const slide = this.slides[this.currentSlideIndex];
    const timeline = this.getAnimationTimeline(slide);
    if (!timeline.length) return false;
    const elementOf = (target) => {
      if (target === "title") return this.titleEl;
      if (target === "body") return this.bodyEl;
      if (target === "body2") return this.body2El;
      const index = (slide.shapes || []).findIndex((shape) => String(shape.id) === String(target));
      return index >= 0 ? this.shapesLayer?.querySelectorAll?.(".vno-slide-shape-item")?.[index] : null;
    };
    const touched = [];
    let total = 0;
    for (const item of this._timelineByTarget(slide).values()) {
      const el = elementOf(item.target);
      if (!el) continue;
      const original = el.getAttribute("style");
      touched.push({ el, original });
      el.style.animation = "none";
      void el.offsetWidth;
      el.style.cssText += `;${this._timelineItemStyle(item)}`;
      for (const entry of [item, ...item.extras]) total = Math.max(total, entry.playDelay + entry.duration);
    }
    clearTimeout(this._animPreviewTimer);
    this._animPreviewTimer = setTimeout(() => {
      for (const { el, original } of touched) {
        if (original == null) el.removeAttribute("style"); else el.setAttribute("style", original);
      }
    }, total + 150);
    return touched.length > 0;
  }

  /** Đổi tên hiển thị hoặc ẩn/hiện một hình (Ngăn chọn); ghi vào lịch sử để hoàn tác. */
  _setShapeMeta(shapeId, prop, value) {
    const slide = this.slides[this.currentSlideIndex];
    const shape = (slide?.shapes || []).find((item) => String(item.id) === String(shapeId));
    if (!shape) return false;
    const from = prop === "hidden" ? Boolean(shape.hidden) : (shape.name ?? "");
    const to = prop === "hidden" ? Boolean(value) : String(value ?? "").trim();
    if (from === to) return false;
    this._applyShapeMeta(this.currentSlideIndex, shape.id, prop, to);
    this.undoStack.push({ type: "shape-meta", slideIndex: this.currentSlideIndex, shapeId: shape.id, prop, from, to });
    this.redoStack = [];
    this._syncUndoRedoState();
    this.options.onDocumentChange?.();
    return true;
  }

  _applyShapeMeta(slideIndex, shapeId, prop, value) {
    const shape = (this.slides[slideIndex]?.shapes || []).find((item) => String(item.id) === String(shapeId));
    if (!shape) return false;
    if (prop === "hidden") {
      if (value) shape.hidden = true; else delete shape.hidden;
    } else if (value) {
      shape.name = value;
    } else {
      delete shape.name;
    }
    if (slideIndex === this.currentSlideIndex) this._renderShapesLayer();
    this._renderSelectionPane();
    this._renderThumbnails?.();
    return true;
  }

  renameShape(shapeId, name) { return this._setShapeMeta(shapeId, "name", name); }

  setShapeHidden(shapeId, hidden) { return this._setShapeMeta(shapeId, "hidden", hidden); }

  /** Tên hiển thị của đối tượng trong Ngăn chọn: loại + số thứ tự theo loại trên trang. */
  _selectionPaneLabels(slide) {
    const names = { rect: "Hình chữ nhật", ellipse: "Hình elip", arrow: "Mũi tên", textbox: "Hộp văn bản", image: "Hình ảnh", table: "Bảng", chart: "Biểu đồ", line: "Đường thẳng", triangle: "Hình tam giác", diamond: "Hình thoi", video: "Video", audio: "Âm thanh" };
    const counters = {};
    return (slide.shapes || []).map((shape) => {
      const base = shape.name && !/^\d{6,}$/.test(String(shape.name)) ? String(shape.name) : (presetOf(shape.geomType)?.label || names[shape.type] || "Đối tượng");
      counters[base] = (counters[base] || 0) + 1;
      return { id: String(shape.id), hidden: Boolean(shape.hidden), label: shape.name && !/^\d{6,}$/.test(String(shape.name)) ? base : `${base} ${counters[base]}` };
    });
  }

  _renderSelectionPane() {
    if (!this.selectionPane || !this.isSelectionPaneVisible) return;
    const slide = this.slides[this.currentSlideIndex];
    const labels = slide ? this._selectionPaneLabels(slide) : [];
    const selected = new Set([...(this.selectedShapeIds || [])].map(String));
    if (this.selectedTarget != null) selected.add(String(this.selectedTarget));
    // Trên cùng trước: đối tượng cuối mảng được vẽ phía trên.
    this.selectionPane.setItems(labels.slice().reverse().map((item) => ({ ...item, selected: selected.has(item.id) })));
  }

  toggleSelectionPane(forceState) {
    const next = forceState === undefined ? !this.isSelectionPaneVisible : !!forceState;
    if (typeof document === "undefined") return false;
    if (next && this.isAnimationPaneVisible) this.toggleAnimationPane(false);
    if (!this.selectionPane && next && this.stageEl) {
      this.selectionPane = createSelectionPane({
        title: t("slidesDialogs.selectionPaneTitle", "Ngăn chọn"),
        hint: t("slidesDialogs.selectionPaneHint", "Danh sách đối tượng trên trang, trên cùng ở đầu. Nhấp để chọn; dùng nút ▲▼ hoặc Ctrl+Shift+mũi tên để đổi thứ tự lớp."),
        emptyText: t("slidesDialogs.selectionPaneEmpty", "Trang này chưa có hình, ảnh hay bảng nào."),
        closeLabel: t("slidesDialogs.close", "Đóng"),
        upLabel: t("slidesDialogs.selectionPaneUp", "Đưa lên một lớp"),
        downLabel: t("slidesDialogs.selectionPaneDown", "Đưa xuống một lớp"),
        onSelect: (id) => { this.setSelectedTarget(id); this._renderShapesLayer(); this._updateSelectionUi(); },
        onMove: (id, direction) => {
          this.setSelectedTarget(id);
          this.reorderSelectedShapes(direction);
          this._updateSelectionUi();
        },
        onRename: (id, name) => this.renameShape(id, name),
        onToggleHidden: (id, hidden) => this.setShapeHidden(id, hidden),
        renameLabel: t("slidesDialogs.selectionPaneRename", "Đổi tên (nhấp đúp hoặc F2)"),
        hideLabel: t("slidesDialogs.selectionPaneHide", "Ẩn đối tượng"),
        showLabel: t("slidesDialogs.selectionPaneShow", "Hiện đối tượng"),
        onClose: () => this.toggleSelectionPane(false)
      });
      this.stageEl.appendChild(this.selectionPane.el);
    }
    this.isSelectionPaneVisible = next;
    if (this.selectionPane) this.selectionPane.el.hidden = !next;
    if (next) {
      this._renderSelectionPane();
      this.selectionPane?.focus();
    } else {
      this.canvasEl?.focus?.();
    }
    try { globalCommandBus.updateState("slides.edit.selectionPane", { checked: next }); } catch (_) { /* chưa có bus */ }
    this.options?.shell?.setStatus?.(next ? "Đã mở ngăn chọn." : "Đã đóng ngăn chọn.");
    return true;
  }

  toggleAnimationPane(forceState) {
    if (forceState !== false && forceState !== undefined && this.isSelectionPaneVisible) this.toggleSelectionPane(false);
    const next = forceState === undefined ? !this.isAnimationPaneVisible : !!forceState;
    this.isAnimationPaneVisible = next;
    if (!this.animationPaneEl && next && this.stageEl) this._createAnimationPane(this.stageEl);
    if (this.animationPaneEl) this.animationPaneEl.hidden = !next;
    if (next) {
      this._animationPaneTriggerEl = (typeof document !== "undefined" && document.activeElement && document.activeElement !== document.body)
        ? document.activeElement
        : null;
      if (this._activeAnimationIndex == null || this._activeAnimationIndex < 0) {
        this._activeAnimationIndex = 0;
      }
      this._renderAnimationPane();
      const firstItem = this.animationPaneEl?.querySelector?.('.vno-anim-pane-item[tabindex="0"]');
      if (firstItem && typeof firstItem.focus === "function") {
        firstItem.focus();
      } else {
        this.animationPaneEl?.querySelector?.(".vno-anim-pane-close")?.focus?.();
      }
      if (!this._animationPaneEscapeHandler && typeof document !== "undefined") {
        this._animationPaneEscapeHandler = (event) => {
          if (event.key === "Escape" && this.isAnimationPaneVisible) {
            event.preventDefault?.();
            this.toggleAnimationPane(false);
          }
        };
        document.addEventListener?.("keydown", this._animationPaneEscapeHandler);
      }
    } else {
      if (this._animationPaneEscapeHandler && typeof document !== "undefined") {
        document.removeEventListener?.("keydown", this._animationPaneEscapeHandler);
        this._animationPaneEscapeHandler = null;
      }
      const trigger = this._animationPaneTriggerEl;
      this._animationPaneTriggerEl = null;
      if (trigger && typeof trigger.focus === "function" && trigger.isConnected) {
        trigger.focus();
      } else {
        this.canvasEl?.focus?.();
      }
    }
    this._syncCommandStates();
    this.options?.shell?.setStatus?.(this.isAnimationPaneVisible ? "Đã mở ngăn hoạt hình." : "Đã đóng ngăn hoạt hình.");
    return true;
  }

  _createAnimationPane(stage) {
    if (typeof document === "undefined" || !document.createElement) return;
    if (this.animationPaneEl) return;
    const panel = document.createElement("aside");
    panel.className = "vno-animation-pane";
    panel.hidden = !this.isAnimationPaneVisible;
    panel.setAttribute?.("role", "region");
    panel.setAttribute?.("aria-label", t("slidesDialogs.animationPaneTitle", "Ngăn hoạt hình"));
    panel.setAttribute?.("tabindex", "-1");
    panel.innerHTML = `
      <header>
        <strong id="vno-anim-pane-title">${t("slidesDialogs.animationPaneTitle", "Ngăn hoạt hình")}</strong>
        <button type="button" class="vno-anim-pane-close" title="${t("slidesDialogs.close", "Đóng")}" aria-label="${t("slidesDialogs.close", "Đóng")}">×</button>
      </header>
      <p class="vno-anim-pane-hint">${t("slidesDialogs.animationPaneHint", "Danh sách hiệu ứng trên trang đang chọn. Đổi thứ tự bằng nút lên/xuống, chọn cách bắt đầu, hoặc xóa hiệu ứng (không xóa đối tượng).")}</p>
      <div class="vno-anim-pane-list" role="listbox" aria-label="${t("slidesDialogs.animationPaneTitle", "Ngăn hoạt hình")}" aria-live="polite"></div>`;
    panel.querySelector?.(".vno-anim-pane-close")?.addEventListener?.("click", () => this.toggleAnimationPane(false));
    panel.addEventListener?.("click", (event) => {
      const button = event.target?.closest?.("[data-anim-action]");
      if (button) {
        const index = parseInt(button.getAttribute?.("data-anim-index"), 10);
        const action = button.getAttribute?.("data-anim-action");
        if (action === "up") this.moveSlideAnimation(index, -1);
        else if (action === "down") this.moveSlideAnimation(index, 1);
        else if (action === "remove") this.removeSlideAnimation(index);
        return;
      }
      const itemEl = event.target?.closest?.(".vno-anim-pane-item");
      if (itemEl && event.target?.tagName !== "SELECT") {
        const index = parseInt(itemEl.getAttribute?.("data-anim-index"), 10);
        if (!Number.isNaN(index)) {
          this._selectAnimationPaneItem(index, true);
        }
      }
    });
    panel.addEventListener?.("change", (event) => {
      const select = event.target?.closest?.("[data-anim-start]");
      if (!select) return;
      const index = parseInt(select.getAttribute?.("data-anim-index"), 10);
      this.setSlideAnimationStart(index, select.value);
    });
    panel.addEventListener?.("keydown", (event) => {
      if (event.key === "Escape") {
        event.preventDefault?.();
        event.stopPropagation?.();
        this.toggleAnimationPane(false);
        return;
      }

      const activeItemEl = event.target?.closest?.(".vno-anim-pane-item");
      if (!activeItemEl && event.target !== panel) return;

      const items = this.collectSlideAnimations();
      if (!items.length) return;

      const currentIndex = activeItemEl
        ? parseInt(activeItemEl.getAttribute?.("data-anim-index"), 10)
        : (this._activeAnimationIndex ?? 0);

      const isUp = event.key === "ArrowUp" || event.key === "Up";
      const isDown = event.key === "ArrowDown" || event.key === "Down";
      const isMoveUp = (event.altKey && event.shiftKey && isUp) || (event.ctrlKey && event.shiftKey && isUp);
      const isMoveDown = (event.altKey && event.shiftKey && isDown) || (event.ctrlKey && event.shiftKey && isDown);
      const isDelete = event.key === "Delete" || event.key === "Del";

      // Alt+Shift+Up (PowerPoint standard) or Ctrl+Shift+Up to move animation earlier
      if (isMoveUp) {
        event.preventDefault?.();
        event.stopPropagation?.();
        if (currentIndex > 0) {
          this.moveSlideAnimation(currentIndex, -1);
        }
        return;
      }

      // Alt+Shift+Down (PowerPoint standard) or Ctrl+Shift+Down to move animation later
      if (isMoveDown) {
        event.preventDefault?.();
        event.stopPropagation?.();
        if (currentIndex < items.length - 1) {
          this.moveSlideAnimation(currentIndex, 1);
        }
        return;
      }

      // Delete key removes animation from pane
      if (isDelete) {
        const tag = event.target?.tagName;
        if (tag !== "INPUT" && tag !== "TEXTAREA" && !event.target?.isContentEditable) {
          event.preventDefault?.();
          event.stopPropagation?.();
          this.removeSlideAnimation(currentIndex);
          return;
        }
      }

      // Do NOT intercept arrow keys on native select dropdowns
      if (event.target?.tagName === "SELECT") {
        return;
      }

      if (isDown) {
        event.preventDefault?.();
        event.stopPropagation?.();
        const nextIndex = Math.min(items.length - 1, currentIndex + 1);
        this._selectAnimationPaneItem(nextIndex, true);
        return;
      }

      if (isUp) {
        event.preventDefault?.();
        event.stopPropagation?.();
        const prevIndex = Math.max(0, currentIndex - 1);
        this._selectAnimationPaneItem(prevIndex, true);
        return;
      }

      if (event.key === "Home") {
        event.preventDefault?.();
        event.stopPropagation?.();
        this._selectAnimationPaneItem(0, true);
        return;
      }

      if (event.key === "End") {
        event.preventDefault?.();
        event.stopPropagation?.();
        this._selectAnimationPaneItem(items.length - 1, true);
        return;
      }
    });

    (stage || this.stageEl || this.container)?.appendChild?.(panel);
    this.animationPaneEl = panel;
  }

  _selectAnimationPaneItem(index, shouldFocus = false) {
    const panel = this.animationPaneEl;
    if (!panel) return;
    const items = panel.querySelectorAll?.(".vno-anim-pane-item") || [];
    if (!items.length) return;
    const clampedIndex = Math.max(0, Math.min(index, items.length - 1));
    this._activeAnimationIndex = clampedIndex;

    items.forEach?.((el, idx) => {
      const isSelected = idx === clampedIndex;
      el.setAttribute?.("tabindex", isSelected ? "0" : "-1");
      el.setAttribute?.("aria-selected", isSelected ? "true" : "false");
      if (isSelected) {
        el.classList?.add?.("is-selected");
        if (shouldFocus && typeof el.focus === "function") {
          el.focus();
        }
      } else {
        el.classList?.remove?.("is-selected");
      }
    });

    const animList = this.collectSlideAnimations();
    const current = animList[clampedIndex];
    if (current && current.target != null) {
      this.selectedTarget = current.target;
      this.shapesLayer?.querySelectorAll?.(".vno-slide-shape-item")?.forEach?.((el) => {
        const shapeId = el.dataset?.shapeId || el.getAttribute?.("data-shape-id");
        const isShapeSelected = String(shapeId) === String(current.target);
        el.classList?.[isShapeSelected ? "add" : "remove"]?.("is-selected");
      });
    }
  }

  _renderAnimationPane(focusIndex) {
    const panel = this.animationPaneEl;
    if (!panel || panel.hidden) return;
    const listEl = panel.querySelector?.(".vno-anim-pane-list");
    if (!listEl) return;
    const items = this.collectSlideAnimations();
    if (!items.length) {
      this._activeAnimationIndex = -1;
      listEl.innerHTML = `<div class="vno-anim-pane-empty" tabindex="0">${t("slidesDialogs.animationPaneEmpty", "Trang này chưa có hiệu ứng. Dùng Hiệu ứng đối tượng trên tab Hoạt hình để gắn hiệu ứng, rồi mở lại ngăn này để sắp xếp.")}</div>`;
      if (focusIndex === "close") {
        panel.querySelector?.(".vno-anim-pane-close")?.focus?.();
      }
      return;
    }

    if (focusIndex != null && typeof focusIndex === "number") {
      this._activeAnimationIndex = Math.max(0, Math.min(focusIndex, items.length - 1));
    } else if (this._activeAnimationIndex == null || this._activeAnimationIndex < 0 || this._activeAnimationIndex >= items.length) {
      this._activeAnimationIndex = 0;
    }

    const startOptions = (selected) => [
      ["onClick", t("slidesDialogs.animStartOnClick", "Khi click")],
      ["withPrevious", t("slidesDialogs.animStartWithPrevious", "Cùng với trước đó")],
      ["afterPrevious", t("slidesDialogs.animStartAfterPrevious", "Sau trước đó")]
    ].map(([value, label]) => `<option value="${value}" ${value === selected ? "selected" : ""}>${label}</option>`).join("");

    listEl.innerHTML = items.map((item) => {
      const isSelected = item.index === this._activeAnimationIndex;
      return `
      <div class="vno-anim-pane-item${isSelected ? " is-selected" : ""}" role="option" aria-selected="${isSelected ? "true" : "false"}" tabindex="${isSelected ? "0" : "-1"}" data-anim-index="${item.index}" data-anim-target="${this._escapeShapeText(String(item.target))}" aria-label="${item.index + 1}. ${this._escapeShapeText(item.label)}, ${this._escapeShapeText(item.typeLabel)}">
        <span class="vno-anim-pane-order" aria-hidden="true">${item.index + 1}</span>
        <div class="vno-anim-pane-meta">
          <strong class="vno-anim-pane-object">${this._escapeShapeText(item.label)}</strong>
          <span class="vno-anim-pane-type">${this._escapeShapeText(item.typeLabel)}</span>
          <label class="vno-anim-pane-start">
            <span>${t("slidesDialogs.animStartLabel", "Bắt đầu")}</span>
            <select data-anim-start data-anim-index="${item.index}" aria-label="${t("slidesDialogs.animStartLabel", "Bắt đầu")} ${item.index + 1}">
              ${startOptions(item.start)}
            </select>
          </label>
        </div>
        <div class="vno-anim-pane-actions">
          <button type="button" data-anim-action="up" data-anim-index="${item.index}" ${item.index === 0 ? "disabled" : ""} aria-label="${t("slidesDialogs.animMoveUp", "Đưa lên")}">${t("slidesDialogs.animMoveUpShort", "↑")}</button>
          <button type="button" data-anim-action="down" data-anim-index="${item.index}" ${item.index === items.length - 1 ? "disabled" : ""} aria-label="${t("slidesDialogs.animMoveDown", "Đưa xuống")}">${t("slidesDialogs.animMoveDownShort", "↓")}</button>
          <button type="button" data-anim-action="remove" data-anim-index="${item.index}" aria-label="${t("slidesDialogs.animRemove", "Xóa hiệu ứng")}">${t("slidesDialogs.animRemoveShort", "Xóa")}</button>
        </div>
      </div>`;
    }).join("");

    if (focusIndex != null && typeof focusIndex === "number") {
      const targetItem = listEl.querySelector?.(`.vno-anim-pane-item[data-anim-index="${this._activeAnimationIndex}"]`);
      targetItem?.focus?.();
    }
  }

  getSlideShowSettings() {
    const current = this.slideShowSettings || {};
    return {
      loopUntilEsc: !!current.loopUntilEsc,
      showWithoutNarration: !!current.showWithoutNarration,
      useTimings: current.useTimings !== false,
      pointerColor: current.pointerColor || "#DC2626"
    };
  }

  applySlideShowSettings(settings = {}) {
    const next = {
      loopUntilEsc: !!settings.loopUntilEsc,
      showWithoutNarration: !!settings.showWithoutNarration,
      useTimings: settings.useTimings !== false,
      pointerColor: String(settings.pointerColor || "#DC2626")
    };
    this.slideShowSettings = next;
    return next;
  }

  _getKeyframeName(type) {
    if (animationClassOf(type) && animationClassOf(type) !== "entrance") return animationKeyframeName(type);
    switch (type) {
      case "fadeIn":
      case "fade":
        return "vnoAnimFadeIn";
      case "flyIn":
      case "fly":
        return "vnoAnimFlyIn";
      case "zoomIn":
      case "zoom":
        return "vnoAnimZoomIn";
      case "bounceIn":
      case "bounce":
        return "vnoAnimBounceIn";
      case "slideLeft":
      case "slide":
        return "vnoAnimSlideLeft";
      default:
        return "vnoAnimFadeIn";
    }
  }

  /**
   * Chèn một hình khối vector THẬT vào slide hiện tại — lưu vào slide.shapes
   * (không chỉ hiện thông báo giả), hiển thị ngay trên canvas, có trong dữ liệu
   * để lưu file thật.
   * @param {"rect"|"ellipse"} shapeType
   */
  /** Chèn hình dựng sẵn (tam giác, hình thoi, sao, mũi tên...) từ thư viện hình; lưu ra PPTX là hình tự động chuẩn. */
  insertPresetShape(presetId) {
    if (presetId === "rect" || presetId === "ellipse") return this.insertShape(presetId);
    const geomType = presetGeomType(presetId);
    if (!geomType) return false;
    const extra = { geomType };
    const preset = presetOf(geomType);
    if (preset?.css?.borderRadius) extra.cornerRadius = preset.css.borderRadius;
    return this.insertShape("rect", extra);
  }

  /** Đổi hình dạng của các hình đang chọn (giữ vị trí, kích thước, màu, viền). */
  changeShapeType(presetId) {
    const geomType = presetId === "rect" || presetId === "ellipse" ? undefined : presetGeomType(presetId);
    if (presetId !== "rect" && presetId !== "ellipse" && !geomType) return false;
    const type = presetId === "ellipse" ? "ellipse" : "rect";
    const targets = this._selectedFormattableShapes().filter((shape) => shape.type === "rect" || shape.type === "ellipse");
    if (!targets.length) return false;
    return this.applyShapeStyle((shape) => ((shape.type === "rect" || shape.type === "ellipse") ? { type, geomType } : null)) !== false;
  }

  insertShape(shapeType = "rect", extra = null) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    if (!Array.isArray(slide.shapes)) slide.shapes = [];

    const isEllipse = shapeType === "ellipse" || shapeType === "circle";
    const isArrow = shapeType === "arrow";
    const isTextbox = shapeType === "textbox";
    const normalizedType = isEllipse ? "ellipse" : isArrow ? "arrow" : isTextbox ? "textbox" : "rect";

    const newShape = {
      id: Date.now() + Math.floor(Math.random() * 1000),
      type: normalizedType,
      w: isTextbox ? 240 : isArrow ? 200 : isEllipse ? 160 : 200,
      h: isTextbox ? 60 : isArrow ? 80 : isEllipse ? 160 : 120,
      color: isTextbox ? "transparent" : "#3b82f6",
      text: "",
      animation: { type: "none", duration: 500, delay: 0 },
      ...(extra && typeof extra === "object" ? extra : {})
    };
    const slideWidth = Number(this.slideSize?.width) || 960;
    const slideHeight = Number(this.slideSize?.height) || 540;
    const maxX = Math.max(0, slideWidth - newShape.w);
    const maxY = Math.max(0, slideHeight - newShape.h);
    const overlaps = (x, y, shape) => x < shape.x + shape.w && x + newShape.w > shape.x && y < shape.y + shape.h && y + newShape.h > shape.y;
    const centerX = Math.max(0, Math.round((slideWidth - newShape.w) / 2));
    const centerY = Math.max(0, Math.round((slideHeight - newShape.h) / 2));
    const positions = [{ x: centerX, y: centerY }];
    for (let step = 1; step <= 50; step++) {
      const x = centerX + step * 20;
      const y = centerY + step * 20;
      if (x <= maxX && y <= maxY) positions.push({ x, y });
    }
    const diagonalKeys = new Set(positions.map(({ x, y }) => `${x},${y}`));
    const nearby = [];
    for (let y = 0; y <= maxY; y += 20) for (let x = 0; x <= maxX; x += 20) {
      if (!diagonalKeys.has(`${x},${y}`)) nearby.push({ x, y });
    }
    nearby.push({ x: maxX, y: maxY });
    nearby.sort((a, b) => ((a.x - centerX) ** 2 + (a.y - centerY) ** 2) - ((b.x - centerX) ** 2 + (b.y - centerY) ** 2));
    positions.push(...nearby);
    const clearPosition = positions.find(({ x, y }) => !slide.shapes.some((shape) => overlaps(x, y, shape)));
    newShape.x = clearPosition?.x ?? centerX;
    newShape.y = clearPosition?.y ?? centerY;
    slide.shapes.push(newShape);

    this.undoStack.push({ type: "shape-add", slideIndex: this.currentSlideIndex, shape: { ...newShape } });
    this.redoStack = [];
    this._syncUndoRedoState();

    this.setSelectedTarget(newShape.id);
    this._renderShapesLayer();
    const newEl = this.shapesLayer?.querySelector(`[data-shape-id="${newShape.id}"]`);
    newEl?.focus?.();
    return true;
  }

  /**
   * Chèn > Hộp văn bản (PowerPoint Insert > Text Box): tạo một đối tượng hộp chữ độc lập
   * trên trang hiện tại và đặt con trỏ vào trong để gõ ngay.
   */
  insertTextBox() {
    if (!this.insertShape("textbox")) return false;
    const slide = this.slides[this.currentSlideIndex];
    const shape = slide?.shapes?.[slide.shapes.length - 1];
    const el = shape ? this.shapesLayer?.querySelector?.(`[data-shape-id="${shape.id}"]`) : null;
    el?._vnoStartTextEditing?.();
    return true;
  }

  /**
   * Sắp lớp (PowerPoint Arrange > Bring Forward / Send Backward / Bring to Front / Send to Back).
   * Thứ tự vẽ = thứ tự mảng slide.shapes (phần tử sau nằm trên), cũng là thứ tự lưu PPTX.
   * @param {"forward"|"backward"|"front"|"back"} direction
   */
  reorderSelectedShapes(direction) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide || !Array.isArray(slide.shapes) || slide.shapes.length < 2) return false;
    const selected = new Set([...(this.selectedShapeIds || [])].map(String));
    if (this.selectedTarget != null && !["title", "body", "body2"].includes(String(this.selectedTarget))) {
      selected.add(String(this.selectedTarget));
    }
    if (!selected.size) return false;
    const before = slide.shapes.map(s => s.id);
    const shapes = [...slide.shapes];
    const isSel = (s) => selected.has(String(s.id));
    let next;
    if (direction === "front") {
      next = [...shapes.filter(s => !isSel(s)), ...shapes.filter(isSel)];
    } else if (direction === "back") {
      next = [...shapes.filter(isSel), ...shapes.filter(s => !isSel(s))];
    } else if (direction === "forward") {
      next = [...shapes];
      for (let i = next.length - 2; i >= 0; i--) {
        if (isSel(next[i]) && !isSel(next[i + 1])) [next[i], next[i + 1]] = [next[i + 1], next[i]];
      }
    } else if (direction === "backward") {
      next = [...shapes];
      for (let i = 1; i < next.length; i++) {
        if (isSel(next[i]) && !isSel(next[i - 1])) [next[i], next[i - 1]] = [next[i - 1], next[i]];
      }
    } else {
      return false;
    }
    const after = next.map(s => s.id);
    if (after.every((id, i) => id === before[i])) return false;
    slide.shapes = next;
    this.undoStack.push({ type: "shape-order", slideIndex: this.currentSlideIndex, before, after });
    this.redoStack = [];
    this._syncUndoRedoState();
    this._renderShapesLayer();
    this._renderThumbnails();
    this.options.onDocumentChange?.();
    return true;
  }

  _applyShapeOrder(slideIndex, order) {
    const slide = this.slides[slideIndex];
    if (!slide || !Array.isArray(slide.shapes)) return false;
    const byId = new Map(slide.shapes.map(s => [String(s.id), s]));
    const ordered = order.map(id => byId.get(String(id))).filter(Boolean);
    const rest = slide.shapes.filter(s => !order.some(id => String(id) === String(s.id)));
    slide.shapes = [...ordered, ...rest];
    if (slideIndex !== this.currentSlideIndex) this.selectSlide(slideIndex);
    else this._renderShapesLayer();
    this._renderThumbnails();
    return true;
  }

  async insertTable(options = null) {
    options = options || {};
    let rows = Number(options.rows);
    let cols = Number(options.cols);
    if (!rows || !cols) {
      const { showSlideTableDialog } = await this._loadSlideInsertDialogs("Bảng");
      const picked = await showSlideTableDialog({ rows: 3, cols: 3 });
      if (!picked) return false;
      rows = picked.rows;
      cols = picked.cols;
    }
    rows = Math.max(1, Math.min(12, rows));
    cols = Math.max(1, Math.min(12, cols));
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    if (!Array.isArray(slide.shapes)) slide.shapes = [];
    // PowerPoint Chèn > Bảng tạo bảng với mọi ô TRỐNG (không điền sẵn «Cột 1»… thành nội dung).
    const cells = Array.from({ length: rows }, () => Array.from({ length: cols }, () => ""));
    const offset = slide.shapes.length * 16;
    const newShape = {
      id: Date.now() + Math.floor(Math.random() * 1000),
      type: "table",
      x: 80 + offset,
      y: 160 + offset,
      w: Math.min(720, cols * 140),
      h: Math.min(280, rows * 36 + 12),
      rows,
      cols,
      cells,
      color: "transparent",
      animation: { type: "none", duration: 500, delay: 0 }
    };
    slide.shapes.push(newShape);
    this.undoStack.push({ type: "shape-add", slideIndex: this.currentSlideIndex, shape: { ...newShape, cells: JSON.parse(JSON.stringify(cells)) } });
    this.redoStack = [];
    this._syncUndoRedoState();
    this.setSelectedTarget(newShape.id);
    this._renderShapesLayer();
    return newShape;
  }

  // ---------------- Thao tác bảng (Bố cục bảng) ----------------
  _activeTableShape() {
    const slide = this.slides[this.currentSlideIndex];
    const id = this._tableCursor?.shapeId ?? (this.selectedTarget != null ? this.selectedTarget : null);
    const shape = id == null ? null : (slide?.shapes || []).find(item => String(item.id) === String(id));
    return shape && shape.type === "table" ? shape : null;
  }

  _onTableCellFocus(shape, r, c, host) {
    const keepSelection = this._tableSel && String(this._tableSel.shapeId) === String(shape.id) && this._tableShiftDown;
    this._tableCursor = { shapeId: shape.id, r, c };
    if (!keepSelection) this._clearTableSelection(host);
    this._syncTableContext(shape.id);
  }

  _clearTableSelection(host) {
    this._tableSel = null;
    (host || this.shapesLayer)?.querySelectorAll?.(".is-table-cell-selected").forEach(td => td.classList.remove("is-table-cell-selected"));
  }

  _extendTableSelection(shape, r, c, host) {
    const cur = this._tableCursor;
    if (!cur) return;
    const box = expandSelection(shape, cur.r, cur.c, r, c);
    this._tableSel = { shapeId: shape.id, ...box };
    const spans = mergeMap(tableState(shape));
    host?.querySelectorAll?.("[data-table-row]").forEach(td => {
      const tr = Number(td.dataset.tableRow), tc = Number(td.dataset.tableCol);
      const span = spans[tr]?.[tc];
      const inside = tr >= box.r && tr <= box.r2 && tc >= box.c && tc <= box.c2;
      td.classList.toggle("is-table-cell-selected", Boolean(inside && span && !span.covered));
    });
    this._syncTableContext(shape.id);
  }

  /** Các hình đang chọn mà tab "Định dạng hình" áp dụng được (không gồm bảng/biểu đồ). */
  _selectedFormattableShapes() {
    const slide = this.slides?.[this.currentSlideIndex];
    if (!slide) return [];
    const ids = new Set(this.selectedShapeIds ? [...this.selectedShapeIds] : []);
    if (this.selectedTarget != null && !["title", "body", "body2"].includes(String(this.selectedTarget))) ids.add(String(this.selectedTarget));
    if (!ids.size) return [];
    return (slide.shapes || []).filter(shape => ids.has(String(shape.id)) && !["table", "chart"].includes(shape.type));
  }

  /** Hiện tab ngữ cảnh "Định dạng hình" (hình khối) và "Định dạng ảnh" (ảnh) theo đối tượng đang chọn. */
  _syncShapeFormatContext() {
    if (typeof document === "undefined" || typeof document.querySelector !== "function") return;
    const selected = this._selectedFormattableShapes();
    const show = (id, has) => {
      const tab = document.querySelector(`#vno-ribbon-tab-${id}`);
      if (tab) { tab.hidden = !has; tab.setAttribute("aria-hidden", has ? "false" : "true"); }
    };
    this._syncMediaContext();
    show("chartDesign", Boolean(this._selectedChartShape()));
    show("shapeFormat", selected.some((shape) => shape.type !== "image"));
    show("pictureFormat", selected.some((shape) => shape.type === "image"));
  }

  _selectedImage() {
    const selected = this._selectedFormattableShapes();
    return selected.length === 1 && selected[0].type === "image" ? selected[0] : null;
  }

  /** Cắt xén hiện tại của ảnh, theo phần trăm ảnh gốc: { l, t, r, b }. */
  _normalizedCropPct(shape) {
    let raw = shape.cropPct;
    if (typeof raw === "string") {
      try { raw = JSON.parse(raw); } catch (_) {
        const parts = raw.split(",").map((s) => parseFloat(s.trim()));
        raw = parts.length === 4 && parts.every((n) => !isNaN(n)) ? { l: parts[0], t: parts[1], r: parts[2], b: parts[3] } : null;
      }
    }
    if (raw && typeof raw === "object") {
      return { l: Number(raw.l ?? raw.left) || 0, t: Number(raw.t ?? raw.top) || 0, r: Number(raw.r ?? raw.right) || 0, b: Number(raw.b ?? raw.bottom) || 0 };
    }
    return { l: 0, t: 0, r: 0, b: 0 };
  }

  /**
   * Đặt cắt xén ảnh đang chọn (phần trăm ảnh gốc). Giữ nguyên tỉ lệ phóng của ảnh: khung co lại đúng phần bị cắt,
   * tâm khung đứng yên. Ghi cả cropPct (hiển thị) lẫn crop theo cm (lưu PPTX qua LibreOffice).
   */
  setImageCrop(pct) {
    const shape = this._selectedImage();
    if (!shape) return false;
    const clamp = (v) => Math.max(0, Math.min(95, Number(v) || 0));
    let next = { l: clamp(pct.l), t: clamp(pct.t), r: clamp(pct.r), b: clamp(pct.b) };
    if (next.l + next.r > 95) { next.r = Math.max(0, 95 - next.l); }
    if (next.t + next.b > 95) { next.b = Math.max(0, 95 - next.t); }
    const old = this._normalizedCropPct(shape);
    const oldVisW = 100 - old.l - old.r;
    const oldVisH = 100 - old.t - old.b;
    const newVisW = 100 - next.l - next.r;
    const newVisH = 100 - next.t - next.b;
    const w = Number(shape.w) * newVisW / oldVisW;
    const h = Number(shape.h) * newVisH / oldVisH;
    const x = Number(shape.x) + (Number(shape.w) - w) / 2;
    const y = Number(shape.y) + (Number(shape.h) - h) / 2;
    const probed = this._probeImageDimensionsAndDpi(shape.src);
    const origWCm = probed && probed.width > 0 ? (probed.width / (probed.dpiX || 96)) * 2.54 : (Number(shape.w) * 2.54 / 96) / (oldVisW / 100);
    const origHCm = probed && probed.height > 0 ? (probed.height / (probed.dpiY || 96)) * 2.54 : (Number(shape.h) * 2.54 / 96) / (oldVisH / 100);
    const isNone = next.l + next.r + next.t + next.b === 0;
    const cm = (value, total) => `${((value / 100) * total).toFixed(3)}cm`;
    return this.applyShapeStyle(() => ({
      cropPct: isNone ? undefined : next,
      crop: isNone ? undefined : { left: cm(next.l, origWCm), right: cm(next.r, origWCm), top: cm(next.t, origHCm), bottom: cm(next.b, origHCm) },
      x, y, w, h
    })) !== false;
  }

  /**
   * Chế độ cắt bằng tay (như nút Cắt của PowerPoint): kéo tay cầm ở cạnh/góc ảnh để cắt bỏ phần ngoài, cạnh đối diện đứng yên,
   * phần ảnh còn lại không bị co giãn. Bật/tắt bằng cùng lệnh; Esc hoặc Enter hoặc chọn đối tượng khác để thoát.
   */
  toggleCropMode(force) {
    const shape = this._selectedImage();
    const on = force === undefined ? !this._cropMode : !!force;
    if (on) {
      if (!shape || typeof document === "undefined") return false;
      if (shape.rotation) {
        this.options?.shell?.setStatus?.("Ảnh đang xoay nên chưa kéo cắt được. Dùng Cắt xén… để nhập số đo, hoặc đưa góc xoay về 0.");
        return false;
      }
      this._cropMode = true;
      this._cropModeShapeId = shape.id;
      this._cropModeKeyHandler = (event) => {
        if (event.key === "Escape" || event.key === "Enter") { event.preventDefault?.(); this.toggleCropMode(false); }
      };
      document.addEventListener("keydown", this._cropModeKeyHandler, true);
      this.shapesLayer?.querySelector?.(`[data-shape-id="${shape.id}"]`)?.classList?.add("is-cropping");
      this.options?.shell?.setStatus?.("Đang cắt ảnh: kéo các tay cầm ở cạnh hoặc góc ảnh. Nhấn Esc hoặc Enter để xong.");
      return true;
    }
    if (!this._cropMode) return false;
    this._cropMode = false;
    if (this._cropModeKeyHandler && typeof document !== "undefined") document.removeEventListener("keydown", this._cropModeKeyHandler, true);
    this._cropModeKeyHandler = null;
    this.shapesLayer?.querySelectorAll?.(".is-cropping")?.forEach?.((el) => el.classList.remove("is-cropping"));
    this._cropModeShapeId = null;
    this.options?.shell?.setStatus?.("Đã thoát chế độ cắt ảnh.");
    return true;
  }

  /** Kéo một tay cầm trong chế độ cắt: đổi cropPct theo cạnh bị kéo, cạnh đối diện giữ nguyên vị trí. */
  _beginCropDrag(shapeEl, shape, dir, event) {
    const old = this._normalizedCropPct(shape);
    const orig = { x: Number(shape.x), y: Number(shape.y), w: Number(shape.w), h: Number(shape.h) };
    const oldVisW = 100 - old.l - old.r;
    const oldVisH = 100 - old.t - old.b;
    const fullW = orig.w / (oldVisW / 100);
    const fullH = orig.h / (oldVisH / 100);
    const scale = this._pointerScale();
    const startX = event.clientX;
    const startY = event.clientY;
    const clamp = (value, max) => Math.max(0, Math.min(max, value));
    const compute = (dx, dy) => {
      const next = { ...old };
      if (dir.includes("w")) next.l = clamp(old.l + (dx / fullW) * 100, 95 - old.r);
      if (dir.includes("e")) next.r = clamp(old.r - (dx / fullW) * 100, 95 - old.l);
      if (dir.includes("n")) next.t = clamp(old.t + (dy / fullH) * 100, 95 - old.b);
      if (dir.includes("s")) next.b = clamp(old.b - (dy / fullH) * 100, 95 - old.t);
      return {
        next,
        x: orig.x + (fullW * (next.l - old.l)) / 100,
        y: orig.y + (fullH * (next.t - old.t)) / 100,
        w: (fullW * (100 - next.l - next.r)) / 100,
        h: (fullH * (100 - next.t - next.b)) / 100
      };
    };
    let last = null;
    const move = (moveEvent) => {
      last = compute((moveEvent.clientX - startX) / scale, (moveEvent.clientY - startY) / scale);
      shapeEl.style.left = `${last.x}px`;
      shapeEl.style.top = `${last.y}px`;
      shapeEl.style.width = `${last.w}px`;
      shapeEl.style.height = `${last.h}px`;
      const imgEl = shapeEl.querySelector?.("img");
      const info = this._computeImageCropStyles({ cropPct: last.next });
      if (imgEl && info) imgEl.style.cssText = info.cssText;
    };
    const up = () => {
      document.removeEventListener("pointermove", move);
      document.removeEventListener("pointerup", up);
      if (!last) return;
      const { next } = last;
      const probed = this._probeImageDimensionsAndDpi(shape.src);
      const origWCm = probed && probed.width > 0 ? (probed.width / (probed.dpiX || 96)) * 2.54 : (fullW * 2.54 / 96);
      const origHCm = probed && probed.height > 0 ? (probed.height / (probed.dpiY || 96)) * 2.54 : (fullH * 2.54 / 96);
      const cm = (value, total) => `${((value / 100) * total).toFixed(3)}cm`;
      const isNone = next.l + next.r + next.t + next.b === 0;
      this.applyShapeStyle(() => ({
        cropPct: isNone ? undefined : next,
        crop: isNone ? undefined : { left: cm(next.l, origWCm), right: cm(next.r, origWCm), top: cm(next.t, origHCm), bottom: cm(next.b, origHCm) },
        x: last.x, y: last.y, w: last.w, h: last.h
      }));
      if (this._cropMode) this.shapesLayer?.querySelector?.(`[data-shape-id="${shape.id}"]`)?.classList?.add("is-cropping");
    };
    document.addEventListener("pointermove", move);
    document.addEventListener("pointerup", up);
  }

  /** Cắt ảnh về tỉ lệ khung "a:b" (giữa ảnh) hoặc "reset" để bỏ cắt xén. */
  cropImageToRatio(ratio) {
    const shape = this._selectedImage();
    if (!shape) return false;
    if (ratio === "reset") return this.setImageCrop({ l: 0, t: 0, r: 0, b: 0 });
    const match = /^(\d+):(\d+)$/.exec(String(ratio));
    if (!match) return false;
    const target = Number(match[1]) / Number(match[2]);
    const old = this._normalizedCropPct(shape);
    const w = Number(shape.w);
    const h = Number(shape.h);
    const next = { ...old };
    if (w / h > target) {
      // Ảnh rộng hơn tỉ lệ đích: cắt hai bên trái/phải cho đủ hẹp.
      const removed = (w - h * target) / w;
      const share = (removed / 2) * (100 - old.l - old.r);
      next.l = old.l + share;
      next.r = old.r + share;
    } else {
      // Ảnh cao hơn tỉ lệ đích: cắt trên/dưới.
      const removed = (h - w / target) / h;
      const share = (removed / 2) * (100 - old.t - old.b);
      next.t = old.t + share;
      next.b = old.b + share;
    }
    return this.setImageCrop(next);
  }

  openCropDialog() {
    const shape = this._selectedImage();
    if (!shape || typeof document === "undefined") return false;
    const crop = this._normalizedCropPct(shape);
    const previousFocused = document.activeElement;
    const overlay = document.createElement("div");
    overlay.className = "vno-dialog-overlay";
    const field = (id, label, value) => `<label style="display:grid;gap:4px;font-weight:600;">${label}<input class="vno-input" type="number" min="0" max="95" step="0.5" id="vno-crop-${id}" value="${Math.round(value * 10) / 10}"></label>`;
    overlay.innerHTML = `
      <div class="vno-dialog-box" role="dialog" aria-modal="true" aria-labelledby="vno-crop-title" style="width:min(460px,calc(100vw - 32px));">
        <div class="vno-dialog-header"><span id="vno-crop-title">${t("slidesDialogs.cropTitle", "Cắt xén ảnh")}</span><button type="button" class="vno-btn vno-dialog-close-btn" aria-label="${t("slidesDialogs.close", "Đóng")}">&times;</button></div>
        <div class="vno-dialog-body" style="display:grid;gap:12px;">
          <p style="margin:0;font-size:12px;color:var(--vno-text-secondary,#475569);">${t("slidesDialogs.cropHint", "Nhập phần trăm cần cắt bỏ ở mỗi cạnh (0–95). Phần còn lại giữ nguyên tỉ lệ phóng của ảnh.")}</p>
          <div style="display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:10px;">
            ${field("left", t("slidesDialogs.cropLeft", "Trái (%)"), crop.l)}${field("right", t("slidesDialogs.cropRight", "Phải (%)"), crop.r)}
            ${field("top", t("slidesDialogs.cropTop", "Trên (%)"), crop.t)}${field("bottom", t("slidesDialogs.cropBottom", "Dưới (%)"), crop.b)}
          </div>
        </div>
        <div class="vno-dialog-footer"><button type="button" class="vno-btn" id="vno-crop-cancel">${t("slidesDialogs.cancel", "Hủy")}</button><button type="button" class="vno-btn vno-btn-primary" id="vno-crop-apply">${t("slidesDialogs.cropApply", "Áp dụng")}</button></div>
      </div>`;
    const close = () => { overlay.remove(); document.removeEventListener("keydown", onKey); previousFocused?.focus?.(); };
    const onKey = (event) => {
      if (event.key === "Escape") { event.preventDefault(); close(); }
      else if (event.key === "Enter" && event.target?.tagName === "INPUT") { event.preventDefault(); apply(); }
    };
    const apply = () => {
      const read = (id) => Number(overlay.querySelector(`#vno-crop-${id}`)?.value);
      this.setImageCrop({ l: read("left"), r: read("right"), t: read("top"), b: read("bottom") });
      close();
    };
    document.addEventListener("keydown", onKey);
    overlay.addEventListener("click", (event) => { if (event.target === overlay) close(); });
    overlay.querySelector(".vno-dialog-close-btn")?.addEventListener("click", close);
    overlay.querySelector("#vno-crop-cancel")?.addEventListener("click", close);
    overlay.querySelector("#vno-crop-apply")?.addEventListener("click", apply);
    document.body.appendChild(overlay);
    overlay.querySelector("#vno-crop-left")?.focus();
    return true;
  }

  /**
   * Định dạng nhanh các hình đang chọn: `build(shape)` trả về phần thay đổi {khóa: giá trị} (undefined = bỏ khóa).
   * Một bước hoàn tác cho cả nhóm hình.
   */
  applyShapeStyle(build) {
    const shapes = this._selectedFormattableShapes();
    if (!shapes.length) return false;
    const entries = [];
    for (const shape of shapes) {
      const change = typeof build === "function" ? build(shape) : build;
      if (!change) continue;
      const before = {};
      const after = {};
      for (const [key, value] of Object.entries(change)) {
        if (JSON.stringify(shape[key]) === JSON.stringify(value)) continue;
        before[key] = shape[key];
        after[key] = value;
      }
      if (!Object.keys(after).length) continue;
      for (const [key, value] of Object.entries(after)) { if (value === undefined) delete shape[key]; else shape[key] = value; }
      entries.push({ shapeId: shape.id, before, after });
    }
    if (!entries.length) return { changed: 0 };
    this.undoStack.push({ type: "shapes-style", slideIndex: this.currentSlideIndex, entries });
    this.redoStack = [];
    this._syncUndoRedoState();
    this._renderShapesLayer();
    this._renderThumbnails();
    if (this.slideSorterOverlay) this._renderSlideSorterGrid();
    this._updateSelectionUi();
    this.options.onDocumentChange?.();
    return { changed: entries.length };
  }

  /** Hiện tab ngữ cảnh "Bố cục bảng" khi đang ở trong bảng. */
  _syncTableContext(tableShapeId = null) {
    if (typeof document === "undefined" || typeof document.querySelector !== "function") return;
    let has = tableShapeId != null;
    if (!has) {
      const slide = this.slides?.[this.currentSlideIndex];
      const sel = this.selectedTarget;
      has = sel != null && (slide?.shapes || []).some(item => String(item.id) === String(sel) && item.type === "table");
    }
    for (const id of ["tableLayout", "tableDesign"]) {
      const tab = document.querySelector(`#vno-ribbon-tab-${id}`);
      if (tab) { tab.hidden = !has; tab.setAttribute("aria-hidden", has ? "false" : "true"); }
    }
    if (has) this._syncTableOptionStates();
  }

  /** Cập nhật trạng thái bật/tắt của các ô «Tùy chọn kiểu bảng» theo bảng đang chọn. */
  _syncTableOptionStates() {
    const shape = this._activeTableShape();
    if (!shape) return;
    const options = tableOptions(shape);
    const map = { headerRow: "slides.table.optHeaderRow", totalRow: "slides.table.optTotalRow", bandedRows: "slides.table.optBandedRows", firstCol: "slides.table.optFirstCol", lastCol: "slides.table.optLastCol", bandedCols: "slides.table.optBandedCols" };
    for (const [key, id] of Object.entries(map)) {
      try { globalCommandBus.updateState(id, { checked: Boolean(options[key]) }); } catch (_) { /* chưa có bus */ }
    }
  }

  /** Sửa thuộc tính bảng (kiểu, tùy chọn, màu ô) trong một bước hoàn tác. */
  _commitTablePatch(shape, patch) {
    const before = {};
    const after = {};
    for (const [key, value] of Object.entries(patch)) {
      before[key] = shape[key] === undefined ? undefined : JSON.parse(JSON.stringify(shape[key]));
      after[key] = value === undefined ? undefined : JSON.parse(JSON.stringify(value));
      if (value === undefined) delete shape[key]; else shape[key] = JSON.parse(JSON.stringify(value));
    }
    if (JSON.stringify(before) === JSON.stringify(after)) return true;
    this.undoStack.push({ type: "shape-format", slideIndex: this.currentSlideIndex, shapeId: shape.id, before, after });
    this.redoStack = [];
    this._syncUndoRedoState();
    this._renderShapesLayer();
    this._syncTableOptionStates();
    this.options?.onDocumentChange?.();
    return true;
  }

  /** Thiết kế bảng > Kiểu bảng: chọn bảng màu (tiêu đề và hàng sọc). */
  setTableStyle(styleId) {
    const shape = this._activeTableShape();
    if (!shape) return this._tableNotice("Hãy chọn một bảng hoặc đặt con trỏ vào một ô của bảng.");
    if (!TABLE_STYLES.some(item => item.id === styleId)) return this._tableNotice("Kiểu bảng không hợp lệ.");
    return this._commitTablePatch(shape, { tableStyle: styleId === "plain" ? undefined : styleId, tableOptions: tableOptions(shape) });
  }

  /** Thiết kế bảng > Tùy chọn kiểu bảng: bật/tắt hàng tiêu đề, hàng tổng, hàng/cột sọc, cột đầu/cuối. */
  toggleTableOption(name) {
    const shape = this._activeTableShape();
    if (!shape) return this._tableNotice("Hãy chọn một bảng hoặc đặt con trỏ vào một ô của bảng.");
    const options = tableOptions(shape);
    if (!(name in options)) return false;
    const next = { ...options, [name]: !options[name] };
    const hint = !shape.tableStyle ? "Chọn một kiểu ở nhóm Kiểu bảng để thấy màu tiêu đề và hàng sọc." : "";
    const done = this._commitTablePatch(shape, { tableOptions: next });
    if (hint) this.options?.shell?.setStatus?.(hint);
    return done;
  }

  /** Bố cục bảng > Phân phối đều hàng ("rows") hoặc cột ("cols"): vùng ô chọn nếu có từ hai hàng/cột trở lên, không thì cả bảng. */
  distributeTable(kind) {
    const shape = this._activeTableShape();
    if (!shape) return this._tableNotice("Hãy chọn một bảng hoặc đặt con trỏ vào một ô của bảng.");
    const state = tableState(shape);
    const sel = this._tableSel && String(this._tableSel.shapeId) === String(shape.id) ? this._tableSel : null;
    const [lo, hi, total] = kind === "rows" ? [sel?.r ?? 0, sel?.r2 ?? state.rows - 1, state.rows] : [sel?.c ?? 0, sel?.c2 ?? state.cols - 1, state.cols];
    const from = hi > lo ? lo : 0;
    const to = hi > lo ? hi : total - 1;
    const next = distributeSizes(shape, kind, from, to);
    if (!next) return this._tableNotice(kind === "rows" ? "Bảng chỉ có một hàng nên không cần phân phối đều." : "Bảng chỉ có một cột nên không cần phân phối đều.");
    return this._commitTablePatch(shape, next);
  }

  /** Bố cục bảng > Kích thước ô: hộp thoại đặt chiều cao hàng và bề rộng cột của ô đang đặt con trỏ (cm). */
  openTableSizeDialog() {
    const shape = this._activeTableShape();
    if (!shape || typeof document === "undefined") return this._tableNotice("Hãy đặt con trỏ vào một ô của bảng.");
    const cur = this._tableCursor && String(this._tableCursor.shapeId) === String(shape.id) ? this._tableCursor : { r: 0, c: 0 };
    const heights = effectiveRowHeights(shape);
    const widths = effectiveColWidths(shape);
    const fmt = (px) => String(pxToCm(px, this.ptPerPx)).replace(".", ",");
    const previousFocused = document.activeElement;
    const overlay = document.createElement("div");
    overlay.className = "vno-dialog-overlay";
    overlay.innerHTML = `
      <div class="vno-dialog-box" role="dialog" aria-modal="true" aria-labelledby="vno-tblsize-title" style="width:min(420px,calc(100vw - 32px));">
        <div class="vno-dialog-header"><span id="vno-tblsize-title">${t("slidesDialogs.tableSizeTitle", "Kích thước ô")}</span><button type="button" class="vno-btn vno-dialog-close-btn" aria-label="${t("slidesDialogs.close", "Đóng")}">&times;</button></div>
        <div class="vno-dialog-body" style="display:grid;gap:12px;">
          <label style="display:grid;gap:4px;font-weight:600;">${t("slidesDialogs.tableRowHeightCm", "Chiều cao hàng")} ${cur.r + 1} (cm)<input class="vno-input" type="text" inputmode="decimal" id="vno-tblsize-h" value="${fmt(heights[cur.r])}" autocomplete="off"></label>
          <label style="display:grid;gap:4px;font-weight:600;">${t("slidesDialogs.tableColWidthCm", "Bề rộng cột")} ${cur.c + 1} (cm)<input class="vno-input" type="text" inputmode="decimal" id="vno-tblsize-w" value="${fmt(widths[cur.c])}" autocomplete="off"></label>
          <p id="vno-tblsize-error" role="alert" style="margin:0;color:#b91c1c;font-size:12px;min-height:16px;"></p>
        </div>
        <div class="vno-dialog-footer"><button type="button" class="vno-btn" id="vno-tblsize-cancel">${t("slidesDialogs.cancel", "Hủy")}</button><button type="button" class="vno-btn vno-btn-primary" id="vno-tblsize-apply">${t("slidesDialogs.apply", "Áp dụng")}</button></div>
      </div>`;
    const close = () => { overlay.remove(); document.removeEventListener("keydown", onKey); previousFocused?.focus?.(); };
    const apply = () => {
      const hCm = parseCm(overlay.querySelector("#vno-tblsize-h").value);
      const wCm = parseCm(overlay.querySelector("#vno-tblsize-w").value);
      const error = overlay.querySelector("#vno-tblsize-error");
      if (!(hCm > 0) || !(wCm > 0) || hCm > 30 || wCm > 40) { error.textContent = t("slidesDialogs.tableSizeInvalid", "Nhập số lớn hơn 0 (chiều cao tối đa 30 cm, bề rộng tối đa 40 cm)."); return; }
      const next = setCellSize(shape, { row: cur.r, height: cmToPx(hCm, this.ptPerPx), col: cur.c, width: cmToPx(wCm, this.ptPerPx) });
      close();
      this._commitTablePatch(shape, next);
    };
    const onKey = (event) => {
      if (event.key === "Escape") { event.preventDefault(); close(); }
      else if (event.key === "Enter" && event.target?.tagName === "INPUT") { event.preventDefault(); apply(); }
    };
    document.addEventListener("keydown", onKey);
    overlay.addEventListener("click", (event) => { if (event.target === overlay) close(); });
    overlay.querySelector(".vno-dialog-close-btn")?.addEventListener("click", close);
    overlay.querySelector("#vno-tblsize-cancel")?.addEventListener("click", close);
    overlay.querySelector("#vno-tblsize-apply")?.addEventListener("click", apply);
    document.body.appendChild(overlay);
    overlay.querySelector("#vno-tblsize-h")?.focus();
    return true;
  }

  /** Phát lại phương tiện: option = "mediaLoop" (lặp lại cho đến khi dừng) | "mediaAutoplay" (tự động phát khi chiếu). Áp dụng cho video/âm thanh đang chọn. */
  toggleMediaOption(option) {
    if (option !== "mediaLoop" && option !== "mediaAutoplay") return false;
    const slide = this.slides?.[this.currentSlideIndex];
    const ids = new Set(this.selectedShapeIds ? [...this.selectedShapeIds].map(String) : []);
    if (this.selectedTarget != null) ids.add(String(this.selectedTarget));
    const media = (slide?.shapes || []).filter(shape => ids.has(String(shape.id)) && (shape.type === "video" || shape.type === "audio"));
    if (!media.length) return false;
    const turnOn = !media.every(shape => shape[option]);
    const entries = media.map(shape => ({ shapeId: shape.id, before: { [option]: shape[option] }, after: { [option]: turnOn ? true : undefined } }));
    for (const entry of entries) { if (turnOn) media.find(s => s.id === entry.shapeId)[option] = true; else delete media.find(s => s.id === entry.shapeId)[option]; }
    for (const entry of entries) {
      this.undoStack.push({ type: "shape-format", slideIndex: this.currentSlideIndex, shapeId: entry.shapeId, before: entry.before, after: entry.after });
    }
    this.redoStack = [];
    this._syncUndoRedoState();
    this._renderShapesLayer();
    this._syncMediaContext();
    this.options?.onDocumentChange?.();
    return true;
  }

  /** Hiện tab ngữ cảnh «Phát lại» khi đang chọn video/âm thanh; cập nhật trạng thái hai ô tùy chọn. */
  _syncMediaContext() {
    if (typeof document === "undefined" || typeof document.querySelector !== "function") return;
    const slide = this.slides?.[this.currentSlideIndex];
    const ids = new Set(this.selectedShapeIds ? [...this.selectedShapeIds].map(String) : []);
    if (this.selectedTarget != null) ids.add(String(this.selectedTarget));
    const media = (slide?.shapes || []).filter(shape => ids.has(String(shape.id)) && (shape.type === "video" || shape.type === "audio"));
    const tab = document.querySelector("#vno-ribbon-tab-mediaPlayback");
    if (tab) { tab.hidden = media.length === 0; tab.setAttribute("aria-hidden", media.length ? "false" : "true"); }
    if (media.length) {
      try {
        globalCommandBus.updateState("slides.media.loop", { checked: media.every(shape => shape.mediaLoop) });
        globalCommandBus.updateState("slides.media.autoplay", { checked: media.every(shape => shape.mediaAutoplay) });
      } catch (_) { /* chưa có bus */ }
    }
  }

  /** Thiết kế bảng > Viền bảng: mode = all | outside | inside | none cho vùng ô chọn, ô đang đặt con trỏ hoặc cả bảng. */
  setTableBorders(mode) {
    const shape = this._activeTableShape();
    if (!shape) return this._tableNotice("Hãy chọn một bảng hoặc đặt con trỏ vào một ô của bảng.");
    if (!["all", "outside", "inside", "none"].includes(mode)) return false;
    const state = tableState(shape);
    const cur = this._tableCursor && String(this._tableCursor.shapeId) === String(shape.id) ? this._tableCursor : null;
    const sel = this._tableSel && String(this._tableSel.shapeId) === String(shape.id) ? this._tableSel : null;
    const box = sel ? { r: sel.r, c: sel.c, r2: sel.r2, c2: sel.c2 } : cur && mode !== "outside" && mode !== "inside" ? { r: cur.r, c: cur.c, r2: cur.r, c2: cur.c } : { r: 0, c: 0, r2: state.rows - 1, c2: state.cols - 1 };
    if (mode === "inside" && box.r === box.r2 && box.c === box.c2) return this._tableNotice("Viền trong cần vùng từ hai ô trở lên. Chọn nhiều ô (Shift+nhấp) hoặc bỏ chọn ô để áp dụng cho cả bảng.");
    return this._commitTablePatch(shape, { cellBorders: applyBorderMode(shape, box, mode) });
  }

  /** Bố cục bảng > Căn chỉnh: left | center | right căn ngang chữ trong ô; top | middle | bottom căn dọc. Áp dụng cho vùng ô chọn, ô đang đặt con trỏ hoặc cả bảng. */
  setTableCellAlign(kind) {
    const shape = this._activeTableShape();
    if (!shape) return this._tableNotice("Hãy chọn một bảng hoặc đặt con trỏ vào một ô của bảng.");
    const state = tableState(shape);
    const cur = this._tableCursor && String(this._tableCursor.shapeId) === String(shape.id) ? this._tableCursor : null;
    const sel = this._tableSel && String(this._tableSel.shapeId) === String(shape.id) ? this._tableSel : null;
    const box = sel ? { r: sel.r, c: sel.c, r2: sel.r2, c2: sel.c2 } : cur ? { r: cur.r, c: cur.c, r2: cur.r, c2: cur.c } : { r: 0, c: 0, r2: state.rows - 1, c2: state.cols - 1 };
    if (kind === "top" || kind === "middle" || kind === "bottom") {
      return this._commitTablePatch(shape, { cellValign: setCellValign(shape, box, kind) });
    }
    if (!["left", "center", "right"].includes(kind)) return false;
    const spans = mergeMap(state);
    const cells = state.cells.map(row => row.slice());
    for (let r = box.r; r <= box.r2; r++) {
      for (let c = box.c; c <= box.c2; c++) {
        if (spans[r]?.[c]?.covered) continue;
        cells[r][c] = alignCellHtml(cells[r][c], kind);
      }
    }
    return this._commitTablePatch(shape, { cells });
  }

  /** Thiết kế bảng > Tô màu nền: tô vùng ô đang chọn (hoặc ô đang đặt con trỏ, hoặc cả bảng); color rỗng/none = bỏ tô tay. */
  setTableShading(color) {
    const shape = this._activeTableShape();
    if (!shape) return this._tableNotice("Hãy chọn một bảng hoặc đặt con trỏ vào một ô của bảng.");
    const state = tableState(shape);
    const cur = this._tableCursor && String(this._tableCursor.shapeId) === String(shape.id) ? this._tableCursor : null;
    const sel = this._tableSel && String(this._tableSel.shapeId) === String(shape.id) ? this._tableSel : null;
    const box = sel ? { r: sel.r, c: sel.c, r2: sel.r2, c2: sel.c2 } : cur ? { r: cur.r, c: cur.c, r2: cur.r, c2: cur.c } : { r: 0, c: 0, r2: state.rows - 1, c2: state.cols - 1 };
    const value = color && color !== "none" ? String(color) : null;
    return this._commitTablePatch(shape, { cellFills: fillCells(shape, box, value) });
  }

  _commitTableChange(shape, next) {
    const keys = ["rows", "cols", "cells", "merges", "cellFills", "cellValign", "cellBorders", "rowHeights", "colWidths", "w", "h"];
    const before = {};
    const after = {};
    for (const key of keys) {
      before[key] = shape[key] === undefined ? undefined : JSON.parse(JSON.stringify(shape[key]));
      after[key] = JSON.parse(JSON.stringify(next[key]));
    }
    Object.assign(shape, JSON.parse(JSON.stringify(next)));
    this.undoStack.push({ type: "shape-format", slideIndex: this.currentSlideIndex, shapeId: shape.id, before, after });
    this.redoStack = [];
    this._syncUndoRedoState();
    this._tableSel = null;
    this._renderShapesLayer();
    return true;
  }

  _tableNotice(message) {
    try { this.onStatus?.(message); } catch { /* không có thanh trạng thái */ }
    return false;
  }

  tableInsertRow(where = "below") {
    const shape = this._activeTableShape();
    const cur = this._tableCursor;
    if (!shape) return this._tableNotice("Hãy đặt con trỏ vào một ô của bảng.");
    const anchor = cur && String(cur.shapeId) === String(shape.id) ? cur : { r: 0, c: 0 };
    const state = tableState(shape);
    const spanRow = Math.max(...state.merges.filter(m => anchor.r >= m.r && anchor.r < m.r + m.rs && anchor.c >= m.c && anchor.c < m.c + m.cs).map(m => m.r + m.rs - 1), anchor.r);
    const index = where === "above" ? anchor.r : spanRow + 1;
    const next = tblInsertRow(shape, index);
    return next ? this._commitTableChange(shape, next) : this._tableNotice("Không thể chèn thêm hàng (tối đa 50 hàng).");
  }

  tableInsertCol(where = "right") {
    const shape = this._activeTableShape();
    const cur = this._tableCursor;
    if (!shape) return this._tableNotice("Hãy đặt con trỏ vào một ô của bảng.");
    const anchor = cur && String(cur.shapeId) === String(shape.id) ? cur : { r: 0, c: 0 };
    const state = tableState(shape);
    const spanCol = Math.max(...state.merges.filter(m => anchor.r >= m.r && anchor.r < m.r + m.rs && anchor.c >= m.c && anchor.c < m.c + m.cs).map(m => m.c + m.cs - 1), anchor.c);
    const index = where === "left" ? anchor.c : spanCol + 1;
    const next = tblInsertCol(shape, index);
    return next ? this._commitTableChange(shape, next) : this._tableNotice("Không thể chèn thêm cột (tối đa 26 cột).");
  }

  tableDeleteRow() {
    const shape = this._activeTableShape();
    const cur = this._tableCursor;
    if (!shape || !cur) return this._tableNotice("Hãy đặt con trỏ vào một ô của bảng.");
    const next = tblDeleteRow(shape, cur.r);
    if (!next) return this._tableNotice("Bảng chỉ còn một hàng. Dùng «Xóa bảng» để xóa cả bảng.");
    this._tableCursor = { shapeId: shape.id, r: Math.min(cur.r, next.rows - 1), c: Math.min(cur.c, next.cols - 1) };
    return this._commitTableChange(shape, next);
  }

  tableDeleteCol() {
    const shape = this._activeTableShape();
    const cur = this._tableCursor;
    if (!shape || !cur) return this._tableNotice("Hãy đặt con trỏ vào một ô của bảng.");
    const next = tblDeleteCol(shape, cur.c);
    if (!next) return this._tableNotice("Bảng chỉ còn một cột. Dùng «Xóa bảng» để xóa cả bảng.");
    this._tableCursor = { shapeId: shape.id, r: Math.min(cur.r, next.rows - 1), c: Math.min(cur.c, next.cols - 1) };
    return this._commitTableChange(shape, next);
  }

  tableDelete() {
    const shape = this._activeTableShape();
    if (!shape) return this._tableNotice("Hãy chọn một bảng.");
    this._tableCursor = null;
    this._tableSel = null;
    this.deleteShape(shape.id);
    this._syncTableContext(null);
    return true;
  }

  tableMergeCells() {
    const shape = this._activeTableShape();
    const sel = this._tableSel;
    if (!shape || !sel || String(sel.shapeId) !== String(shape.id)) return this._tableNotice("Chọn ít nhất hai ô: nhấp vào ô đầu, giữ Shift và nhấp vào ô cuối.");
    const next = tblMergeCells(shape, sel.r, sel.c, sel.r2, sel.c2);
    if (!next) return this._tableNotice("Chọn ít nhất hai ô để gộp.");
    this._tableCursor = { shapeId: shape.id, r: sel.r, c: sel.c };
    return this._commitTableChange(shape, next);
  }

  tableSplitCell() {
    const shape = this._activeTableShape();
    const cur = this._tableCursor;
    if (!shape || !cur) return this._tableNotice("Hãy đặt con trỏ vào ô đã gộp.");
    const next = tblSplitCell(shape, cur.r, cur.c);
    return next ? this._commitTableChange(shape, next) : this._tableNotice("Ô này chưa được gộp nên không cần tách.");
  }

  /**
   * Chèn WordArt — shape type=wordart với hiệu ứng CSS thật (fill/gradient, outline, shadow).
   * Tái dùng undo shape-add, kéo-thả và sửa chữ của shape thường.
   */
  async insertWordArt(options = null) {
    options = options || {};
    const hasExplicit = options.text != null || options.presetId != null || options.styleId != null;
    const picked = hasExplicit ? options : await (await this._loadSlideInsertDialogs("Chữ nghệ thuật")).showWordArtDialog(options);
    if (!picked) return false;
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    if (!Array.isArray(slide.shapes)) slide.shapes = [];
    const style = resolveWordArtStyle(picked);
    const offset = slide.shapes.length * 18;
    const newShape = {
      id: Date.now() + Math.floor(Math.random() * 1000),
      type: "wordart",
      x: 200 + (offset % 80),
      y: 160 + offset,
      w: 560,
      h: 120,
      color: "transparent",
      text: String(picked.text || "3T Office"),
      presetId: style.id,
      fontFamily: style.fontFamily,
      fontSize: style.fontSize,
      fillColor: style.fillColor,
      gradient: style.gradient,
      strokeColor: style.strokeColor,
      strokeWidth: style.strokeWidth,
      shadow: style.shadow,
      animation: { type: "none", duration: 500, delay: 0 }
    };
    slide.shapes.push(newShape);
    this.undoStack.push({ type: "shape-add", slideIndex: this.currentSlideIndex, shape: this._cloneShapes([newShape])[0] });
    this.redoStack = [];
    this._syncUndoRedoState();
    this.setSelectedTarget(newShape.id);
    this._renderShapesLayer();
    return newShape;
  }

  async insertChart(options = null) {
    const chartTools = await this._loadSlidesChartTools(true);
    const picked = options && (options.chartType || options.labels || options.data)
      ? normalizeSlidesChart(options)
      : await chartTools.showSlidesChartDialog();
    if (!picked) return false;
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    slide.shapes ||= [];
    const offset = (slide.shapes.length * 18) % 72;
    const newShape = {
      id: `chart-${Date.now()}-${Math.random().toString(36).slice(2, 7)}`,
      type: "chart",
      x: 150 + offset,
      y: 105 + offset,
      w: 660,
      h: 350,
      color: "transparent",
      ...picked,
      animation: { type: "none", duration: 500, delay: 0 }
    };
    slide.shapes.push(newShape);
    this.undoStack.push({ type: "shape-add", slideIndex: this.currentSlideIndex, shape: this._cloneShapes([newShape])[0] });
    this.redoStack = [];
    this._syncUndoRedoState();
    this.setSelectedTarget(newShape.id);
    this._renderShapesLayer();
    return newShape;
  }

  updateChart(shapeId, values = {}, recordHistory = true) {
    const shape = this.slides[this.currentSlideIndex]?.shapes?.find((item) => String(item.id) === String(shapeId));
    if (!shape || shape.type !== "chart") return false;
    const before = normalizeSlidesChart(shape);
    delete shape.series;
    Object.assign(shape, normalizeSlidesChart(values));
    const after = normalizeSlidesChart(shape);
    if (recordHistory && JSON.stringify(before) !== JSON.stringify(after)) {
      this.undoStack.push({ type: "chart-edit", slideIndex: this.currentSlideIndex, shapeId: shape.id, before, after });
      this.redoStack = [];
      this._syncUndoRedoState();
    }
    this._renderShapesLayer();
    if (this.slideSorterOverlay) this._renderSlideSorterGrid();
    return shape;
  }

  /** Thiết kế biểu đồ > Đổi kiểu biểu đồ: cột | đường | tròn | miền cho biểu đồ đang chọn, giữ dữ liệu và tiêu đề. */
  setChartType(chartType) {
    const shape = this._selectedChartShape();
    if (!shape) return false;
    if (!["bar", "line", "pie", "area"].includes(chartType)) return false;
    if (shape.chartType === chartType) return true;
    return Boolean(this.updateChart(shape.id, { ...shape, chartType }, true));
  }

  _selectedChartShape() {
    const slide = this.slides?.[this.currentSlideIndex];
    const id = this.selectedTarget;
    if (id == null) return null;
    const shape = (slide?.shapes || []).find(item => String(item.id) === String(id));
    return shape && shape.type === "chart" ? shape : null;
  }

  async editChart(shapeId = this.selectedTarget) {
    const shape = this.slides[this.currentSlideIndex]?.shapes?.find((item) => String(item.id) === String(shapeId));
    if (!shape || shape.type !== "chart") return false;
    const picked = await (await this._loadSlidesChartTools(true)).showSlidesChartDialog({ ...shape });
    return picked ? this.updateChart(shape.id, picked, true) : false;
  }

  _renderHeaderFooter() {
    if (!this.masterFooterEl) return;
    const slide = this.slides[this.currentSlideIndex];
    const hf = slide?.headerFooter || this.headerFooter || {};
    const dateText = hf.showDate ? formatDateTime(new Date(), hf.dateFormat || "dd/MM/yyyy") : "";
    const footerText = hf.showFooter !== false
      ? (hf.footerText ?? this.masterTheme?.footerText ?? "")
      : "";
    const pageText = hf.showSlideNumber !== false
      ? `Trang ${this.currentSlideIndex + 1} / ${this.slides.length}`
      : "";
    this.masterFooterEl.innerHTML = `
      <span class="vno-slide-hf-date" data-slide-placeholder="date">${dateText}</span>
      <span class="vno-slide-hf-footer" data-slide-placeholder="footer">${footerText}</span>
      <span class="vno-slide-hf-number" data-slide-placeholder="number">${pageText}</span>
    `;
  }

  applyHeaderFooter(config = {}, options = {}) {
    const next = {
      showDate: false,
      showSlideNumber: true,
      showFooter: true,
      footerText: this.masterTheme?.footerText || "",
      dateFormat: "dd/MM/yyyy",
      applyToAll: true,
      ...(this.headerFooter || {}),
      ...config
    };
    const applyToAll = options.applyToAll !== undefined ? options.applyToAll : next.applyToAll !== false;
    next.applyToAll = applyToAll;
    if (applyToAll) {
      this.headerFooter = next;
      this.slides.forEach(slide => {
        slide.headerFooter = { ...next };
      });
    } else {
      const slide = this.slides[this.currentSlideIndex];
      if (!slide) return false;
      slide.headerFooter = { ...next, applyToAll: false };
    }
    this._renderHeaderFooter();
    this._renderThumbnails?.();
    return true;
  }

  async openHeaderFooterDialog(options = null) {
    options = options || {};
    const current = this.slides[this.currentSlideIndex]?.headerFooter || this.headerFooter || {};
    const hasExplicit = options.showDate !== undefined || options.showSlideNumber !== undefined || options.showFooter !== undefined;
    const picked = hasExplicit ? { ...current, ...options } : await (await this._loadSlideInsertDialogs("Tùy chọn đầu trang và chân trang")).showHeaderFooterDialog(current);
    if (!picked) return false;
    return this.applyHeaderFooter(picked, { applyToAll: picked.applyToAll });
  }

  async insertDateTime(options = null) {
    options = options || {};
    let format = options.format;
    if (!format) {
      const { showDateTimeDialog } = await this._loadDateTimeDialog();
      const picked = await showDateTimeDialog({ defaultFormat: this.headerFooter?.dateFormat || "dd/MM/yyyy" });
      if (!picked) return false;
      format = picked.format;
    }
    return this.applyHeaderFooter(
      { showDate: true, dateFormat: format },
      { applyToAll: options.applyToAll !== false }
    );
  }

  insertSlideNumber(options = null) {
    options = options || {};
    return this.applyHeaderFooter(
      { showSlideNumber: true },
      { applyToAll: options.applyToAll !== false }
    );
  }

  async insertSymbol(options = null) {
    options = options || {};
    let ch = options.char || options.symbol;
    if (!ch) {
      const { showSymbolPicker } = await this._loadSymbolPicker();
      ch = await showSymbolPicker();
      if (!ch) return false;
    }
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    const shape = (slide.shapes || []).find(item => String(item.id) === String(this.selectedTarget));
    if (shape && shape.text !== undefined) {
      shape.text = (shape.text || "") + ch;
      this._renderShapesLayer();
      return true;
    }
    if (this.selectedTarget === "title" && this.titleEl) {
      this.titleEl.innerText = (this.titleEl.innerText || "") + ch;
      slide.title = this.titleEl.innerText;
      this._renderThumbnails?.();
      return true;
    }
    if (this.bodyEl) {
      this.bodyEl.innerText = (this.bodyEl.innerText || "") + ch;
      slide.body = this.bodyEl.innerText;
      this._renderThumbnails?.();
      return true;
    }
    return false;
  }

  async insertHyperlink(options = null) {
    options = options || {};
    let url = typeof options === "string" ? options : options.url;
    let text = typeof options === "string" ? "" : options.text;
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;

    const shape = (slide.shapes || []).find(item => String(item.id) === String(this.selectedTarget));
    let initialText = text;
    let initialUrl = url;

    if (!initialText) {
      if (typeof window !== "undefined") {
        const sel = window.getSelection?.();
        const selText = sel && sel.rangeCount > 0 ? sel.toString().trim() : "";
        if (selText) initialText = selText;
      }
      if (!initialText && shape && shape.text) {
        initialText = shape.text;
      }
    }
    if (!initialUrl && shape && shape.hyperlink) {
      initialUrl = shape.hyperlink;
    }

    if (!url) {
      const { showHyperlinkDialog } = await import("../../platform/ui-kit/hyperlink-dialog.js");
      const result = await showHyperlinkDialog({
        url: initialUrl || "https://",
        text: initialText || ""
      });
      if (!result || !result.url) return false;
      url = result.url;
      text = result.text;
    }

    if (!url) return false;

    if (shape) {
      const prevHyperlink = shape.hyperlink;
      const prevText = shape.text;
      shape.hyperlink = url;
      if (text) shape.text = text;
      this.undoStack.push({
        type: "shape-hyperlink",
        slideIndex: this.currentSlideIndex,
        shapeId: shape.id,
        before: { hyperlink: prevHyperlink, text: prevText },
        after: { hyperlink: shape.hyperlink, text: shape.text }
      });
      this.redoStack = [];
      this._syncUndoRedoState?.();
      this._renderShapesLayer();
      return true;
    }

    if (this.selectedTarget === "title" && this.titleEl) {
      const prevTitle = slide.title;
      slide.titleHyperlink = url;
      if (text) {
        this.titleEl.innerText = text;
        slide.title = text;
      }
      this.undoStack.push({
        type: "shape-hyperlink",
        slideIndex: this.currentSlideIndex,
        target: "title",
        before: { hyperlink: null, text: prevTitle },
        after: { hyperlink: url, text: slide.title }
      });
      this.redoStack = [];
      this._syncUndoRedoState?.();
      this._renderThumbnails?.();
      return true;
    }

    const linkText = text || url;
    const newShape = {
      id: `shape-${Date.now()}-${Math.random().toString(36).slice(2, 6)}`,
      type: "textbox",
      text: linkText,
      hyperlink: url,
      x: 180,
      y: 180,
      w: Math.max(200, Math.min(600, linkText.length * 10 + 30)),
      h: 50,
      fill: "transparent",
      stroke: "transparent",
      strokeWidth: 0,
      textColor: "#2563eb",
      fontSize: 18,
      textAlign: "left"
    };
    slide.shapes ||= [];
    slide.shapes.push(newShape);
    this.selectedTarget = newShape.id;
    this.selectedShapeIds = new Set([String(newShape.id)]);
    this.undoStack.push({
      type: "shape-add",
      slideIndex: this.currentSlideIndex,
      shape: structuredClone(newShape)
    });
    this.redoStack = [];
    this._syncUndoRedoState?.();
    this._renderShapesLayer();
    return true;
  }

  async showShapeActionDialog() {
    const slide = this.slides[this.currentSlideIndex];
    const shape = (slide?.shapes || []).find(item => String(item.id) === String(this.selectedTarget));
    if (!shape || typeof document === "undefined") return false;
    const current = typeof shape.action === "object" && shape.action ? shape.action : {};
    const currentKind = current.href ? (String(current.href).startsWith("#") ? "specific" : "web")
      : ({ "next-page": "next", "previous-page": "previous", "first-page": "first", "last-page": "last" })[current.action || shape.action] || "none";
    const targetSlide = current.href?.startsWith("#") ? current.href.slice(1) : current.slideId;
    const options = this.slides.map((item, index) => `<option value="${this._escapeShapeText(String(item.id))}" ${String(item.id) === String(targetSlide) ? "selected" : ""}>${index + 1}. ${this._escapeShapeText(item.title || `Trang chiếu ${index + 1}`)}</option>`).join("");
    const overlay = document.createElement("div");
    overlay.className = "vno-dialog-overlay";
    overlay.innerHTML = `<div class="vno-dialog-box" role="dialog" aria-modal="true" aria-labelledby="vno-action-title" style="width:460px;max-width:calc(100vw - 32px)">
      <div class="vno-dialog-header"><span id="vno-action-title">${t("slidesDialogs.actionTitle", "Tác vụ khi nhấp")}</span><button type="button" class="vno-btn vno-dialog-close-btn" aria-label="${t("slidesDialogs.close", "Đóng")}">×</button></div>
      <div class="vno-dialog-body" style="display:flex;flex-direction:column;gap:12px">
        <label for="vno-action-type">${t("slidesDialogs.actionType", "Khi nhấp đối tượng này")}</label>
        <select id="vno-action-type" class="vno-select">
          <option value="none">${t("slidesDialogs.actionNone", "Không")}</option><option value="next">${t("slidesDialogs.actionNext", "Trang kế tiếp")}</option>
          <option value="previous">${t("slidesDialogs.actionPrevious", "Trang trước")}</option><option value="first">${t("slidesDialogs.actionFirst", "Trang đầu")}</option>
          <option value="last">${t("slidesDialogs.actionLast", "Trang cuối")}</option><option value="specific">${t("slidesDialogs.actionSpecific", "Trang cụ thể")}</option>
          <option value="web">${t("slidesDialogs.actionWeb", "Mở địa chỉ web")}</option>
        </select>
        <label for="vno-action-slide">${t("slidesDialogs.actionSlide", "Chọn trang chiếu")}</label><select id="vno-action-slide" class="vno-select">${options}</select>
        <label for="vno-action-url">${t("slidesDialogs.actionUrl", "Địa chỉ web")}</label><input id="vno-action-url" type="url" class="vno-dialog-input" value="${this._escapeShapeText(current.href && !current.href.startsWith("#") ? current.href : "https://")}">
      </div>
      <div class="vno-dialog-footer"><button type="button" class="vno-btn" id="vno-action-cancel">${t("slidesDialogs.cancel", "Hủy")}</button><button type="button" class="vno-btn vno-btn-primary" id="vno-action-apply">${t("slidesDialogs.apply", "Áp dụng")}</button></div>
    </div>`;
    document.body.appendChild(overlay);
    const type = overlay.querySelector("#vno-action-type");
    const target = overlay.querySelector("#vno-action-slide");
    const url = overlay.querySelector("#vno-action-url");
    type.value = currentKind;
    const updateEnabled = () => { target.disabled = type.value !== "specific"; url.disabled = type.value !== "web"; };
    type.addEventListener("change", updateEnabled);
    updateEnabled();
    return await new Promise(resolve => {
      const close = (apply) => {
        if (apply) {
          const kind = type.value;
          const before = { action: shape.action, href: shape.href };
          delete shape.action; delete shape.href;
          if (kind === "next") shape.action = "next-page";
          else if (kind === "previous") shape.action = "previous-page";
          else if (kind === "first") shape.action = "first-page";
          else if (kind === "last") shape.action = "last-page";
          else if (kind === "specific") shape.action = { action: "show-page", href: `#${target.value}` };
          else if (kind === "web") {
            const value = String(url.value || "").trim();
            if (!/^https?:\/\//i.test(value)) { url.focus(); return; }
            shape.action = { action: "hyperlink", href: value };
          }
          const after = { action: shape.action, href: shape.href };
          this.undoStack.push({ type: "shape-action", slideIndex: this.currentSlideIndex, shapeId: shape.id, before, after });
          this.redoStack = [];
          this._syncUndoRedoState?.();
          this._renderShapesLayer();
        }
        overlay.remove();
        resolve(!!apply);
      };
      overlay.querySelector("#vno-action-apply")?.addEventListener("click", () => close(true));
      overlay.querySelector("#vno-action-cancel")?.addEventListener("click", () => close(false));
      overlay.querySelector(".vno-dialog-close-btn")?.addEventListener("click", () => close(false));
      overlay.addEventListener("click", event => { if (event.target === overlay) close(false); });
      type.focus();
    });
  }

  /** Chèn một sơ đồ gồm nhiều shape nhưng chỉ tạo một bước Undo/Redo. */
  insertDiagram(diagramType = "process", nodeCount = 4) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    slide.shapes ||= [];
    const count = Math.max(3, Math.min(6, parseInt(nodeCount, 10) || 4));
    const type = ["process", "cycle", "hierarchy", "list"].includes(diagramType) ? diagramType : "process";
    const groupId = `diagram-${Date.now()}-${Math.random().toString(36).slice(2, 7)}`;
    const palette = ["#2563eb", "#0f766e", "#d97706", "#7c3aed", "#dc2626", "#0891b2"];
    const nodes = [];

    const addNode = (x, y, w, h, text, level = 0) => {
      const node = {
        id: `${groupId}-node-${nodes.length + 1}`, type: "rect", x, y, w, h,
        color: palette[nodes.length % palette.length], text, diagramGroupId: groupId,
        diagramRole: "node", diagramLevel: level,
        animation: { type: "none", duration: 500, delay: 0 }
      };
      nodes.push(node);
      return node;
    };

    if (type === "process") {
      const w = count === 6 ? 112 : 128;
      const gap = count === 6 ? 28 : 36;
      const total = count * w + (count - 1) * gap;
      const startX = (960 - total) / 2;
      for (let i = 0; i < count; i++) addNode(startX + i * (w + gap), 225, w, 72, t("slidesDialogs.diagramStep", { number: i + 1 }));
    } else if (type === "cycle") {
      const radiusX = 245, radiusY = 145, w = 126, h = 62;
      for (let i = 0; i < count; i++) {
        const angle = -Math.PI / 2 + (Math.PI * 2 * i) / count;
        addNode(480 + Math.cos(angle) * radiusX - w / 2, 280 + Math.sin(angle) * radiusY - h / 2, w, h, t("slidesDialogs.diagramStep", { number: i + 1 }));
      }
    } else if (type === "hierarchy") {
      addNode(390, 125, 180, 72, t("slidesDialogs.diagramRoot"), 0);
      const childCount = count - 1, w = Math.min(150, 720 / childCount - 20), gap = 24;
      const total = childCount * w + (childCount - 1) * gap;
      const startX = (960 - total) / 2;
      for (let i = 0; i < childCount; i++) addNode(startX + i * (w + gap), 330, w, 68, t("slidesDialogs.diagramChild", { number: i + 1 }), 1);
    } else {
      for (let i = 0; i < count; i++) addNode(245 + (i % 3) * 42, 92 + i * 72, 390 - (i % 3) * 42, 54, t("slidesDialogs.diagramItem", { number: i + 1 }), i % 3);
    }

    const connectors = [];
    const connect = (from, to, arrow = true) => {
      const x1 = from.x + from.w / 2, y1 = from.y + from.h / 2;
      const x2 = to.x + to.w / 2, y2 = to.y + to.h / 2;
      connectors.push({
        id: `${groupId}-connector-${connectors.length + 1}`, type: "connector",
        x: Math.min(x1, x2), y: Math.min(y1, y2), w: Math.max(1, Math.abs(x2 - x1)), h: Math.max(1, Math.abs(y2 - y1)),
        x1, y1, x2, y2, color: "#475569", arrowEnd: arrow,
        diagramGroupId: groupId, diagramRole: "connector", sourceId: from.id, targetId: to.id
      });
    };
    if (type === "process" || type === "list") {
      for (let i = 0; i < nodes.length - 1; i++) connect(nodes[i], nodes[i + 1], type === "process");
    } else if (type === "cycle") {
      for (let i = 0; i < nodes.length; i++) connect(nodes[i], nodes[(i + 1) % nodes.length], true);
    } else {
      for (let i = 1; i < nodes.length; i++) connect(nodes[0], nodes[i], false);
    }

    const insertedShapes = [...connectors, ...nodes];
    if (this.slideSize.width !== 960 || this.slideSize.height !== 540) {
      const scaleX = this.slideSize.width / 960, scaleY = this.slideSize.height / 540;
      for (const shape of insertedShapes) {
        for (const key of ["x", "w", "x1", "x2"]) if (Number.isFinite(shape[key])) shape[key] *= scaleX;
        for (const key of ["y", "h", "y1", "y2"]) if (Number.isFinite(shape[key])) shape[key] *= scaleY;
      }
    }
    slide.shapes.push(...insertedShapes);
    this.undoStack.push({ type: "diagram-insert", slideIndex: this.currentSlideIndex, shapes: this._cloneShapes(insertedShapes), diagramGroupId: groupId });
    this.redoStack = [];
    this._syncUndoRedoState();
    this.diagramGroupSelectionId = groupId;
    this.selectedShapeIds = new Set(insertedShapes.map(shape => String(shape.id)));
    this.selectedTarget = nodes[0]?.id || null;
    this._renderShapesLayer();
    return { diagramGroupId: groupId, shapes: insertedShapes };
  }

  _cloneShapes(shapes) {
    return JSON.parse(JSON.stringify(shapes || []));
  }

  _escapeShapeText(value) {
    return String(value || "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
  }

  _parseCropCm(v) {
    if (typeof v === "number") return v;
    const m = String(v || "").match(/^([-\d.]+)\s*(cm|pt|mm|in|px)?$/i);
    if (!m) return 0;
    const n = parseFloat(m[1]) || 0;
    const u = (m[2] || "cm").toLowerCase();
    if (u === "cm") return n;
    if (u === "pt") return n * 2.54 / 72;
    if (u === "in") return n * 2.54;
    if (u === "mm") return n * 0.1;
    if (u === "px") return n * 2.54 / 96;
    return n;
  }

  _probeImageDimensionsAndDpi(src) {
    if (!src || typeof src !== "string" || !src.startsWith("data:")) return null;
    if (!this._imageDimsCache) this._imageDimsCache = new Map();
    const cacheKey = src.length > 256 ? src.slice(0, 256) + src.length : src;
    if (this._imageDimsCache.has(cacheKey)) {
      return this._imageDimsCache.get(cacheKey);
    }
    const comma = src.indexOf(",");
    if (comma < 0) return null;
    const b64 = src.slice(comma + 1, comma + 1 + 65536);
    let bytes;
    try {
      if (typeof Buffer !== "undefined") {
        bytes = Uint8Array.from(Buffer.from(b64, "base64"));
      } else if (typeof atob === "function") {
        const bin = atob(b64);
        bytes = new Uint8Array(bin.length);
        for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
      }
    } catch (_) {
      return null;
    }
    if (!bytes || bytes.length < 16) return null;

    let result = null;

    // PNG
    if (bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47) {
      if (bytes.length >= 24) {
        const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
        const width = view.getUint32(16);
        const height = view.getUint32(20);
        let dpiX = 96;
        let dpiY = 96;
        let offset = 8;
        while (offset + 8 <= bytes.length) {
          const len = view.getUint32(offset);
          const type = String.fromCharCode(bytes[offset + 4], bytes[offset + 5], bytes[offset + 6], bytes[offset + 7]);
          if (type === "pHYs" && offset + 12 + 9 <= bytes.length) {
            const ppuX = view.getUint32(offset + 8);
            const ppuY = view.getUint32(offset + 12);
            const unit = bytes[offset + 16];
            if (unit === 1 && ppuX > 0 && ppuY > 0) {
              dpiX = ppuX * 0.0254;
              dpiY = ppuY * 0.0254;
            }
            break;
          }
          if (type === "IDAT") break;
          offset += 12 + len;
        }
        result = { width, height, dpiX, dpiY };
      }
    }
    // JPEG
    else if (bytes[0] === 0xff && bytes[1] === 0xd8) {
      let offset = 2;
      let width = 0;
      let height = 0;
      let dpiX = 96;
      let dpiY = 96;
      const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
      while (offset + 4 <= bytes.length) {
        if (bytes[offset] !== 0xff) {
          offset++;
          continue;
        }
        const marker = bytes[offset + 1];
        if (marker === 0xd9 || marker === 0xda) break;
        if (marker === 0x00 || (marker >= 0xd0 && marker <= 0xd7)) {
          offset += 2;
          continue;
        }
        if (offset + 4 > bytes.length) break;
        const len = view.getUint16(offset + 2);
        // JFIF (APP0)
        if (marker === 0xe0 && len >= 14 && offset + 2 + len <= bytes.length) {
          const id = String.fromCharCode(bytes[offset + 4], bytes[offset + 5], bytes[offset + 6], bytes[offset + 7], bytes[offset + 8]);
          if (id === "JFIF\0") {
            const units = bytes[offset + 11];
            const xDen = view.getUint16(offset + 12);
            const yDen = view.getUint16(offset + 14);
            if (units === 1 && xDen > 0) {
              dpiX = xDen;
              dpiY = yDen > 0 ? yDen : xDen;
            } else if (units === 2 && xDen > 0) {
              dpiX = xDen * 2.54;
              dpiY = (yDen > 0 ? yDen : xDen) * 2.54;
            }
          }
        }
        // EXIF (APP1)
        if (marker === 0xe1 && len >= 14 && offset + 2 + len <= bytes.length) {
          const id = String.fromCharCode(bytes[offset + 4], bytes[offset + 5], bytes[offset + 6], bytes[offset + 7], bytes[offset + 8], bytes[offset + 9]);
          if (id === "Exif\0\0") {
            try {
              const tiffStart = offset + 10;
              const endian = view.getUint16(tiffStart);
              const little = endian === 0x4949;
              const ifdOffset = view.getUint32(tiffStart + 4, little);
              let p = tiffStart + ifdOffset;
              if (p + 2 <= bytes.length) {
                const numEntries = view.getUint16(p, little);
                p += 2;
                let xRes = 0, yRes = 0, resUnit = 2;
                for (let i = 0; i < numEntries && p + 12 <= bytes.length; i++) {
                  const tag = view.getUint16(p, little);
                  const tagType = view.getUint16(p + 2, little);
                  const valOffset = view.getUint32(p + 8, little);
                  if (tag === 0x011a && tagType === 5 && tiffStart + valOffset + 8 <= bytes.length) {
                    const num = view.getUint32(tiffStart + valOffset, little);
                    const den = view.getUint32(tiffStart + valOffset + 4, little);
                    if (den > 0) xRes = num / den;
                  } else if (tag === 0x011b && tagType === 5 && tiffStart + valOffset + 8 <= bytes.length) {
                    const num = view.getUint32(tiffStart + valOffset, little);
                    const den = view.getUint32(tiffStart + valOffset + 4, little);
                    if (den > 0) yRes = num / den;
                  } else if (tag === 0x0128 && tagType === 3) {
                    resUnit = view.getUint16(p + 8, little);
                  }
                  p += 12;
                }
                if (xRes > 0) {
                  if (resUnit === 3) {
                    dpiX = xRes * 2.54;
                    dpiY = (yRes > 0 ? yRes : xRes) * 2.54;
                  } else {
                    dpiX = xRes;
                    dpiY = yRes > 0 ? yRes : xRes;
                  }
                }
              }
            } catch (_) {}
          }
        }
        // SOF0, SOF1, SOF2
        if ((marker === 0xc0 || marker === 0xc1 || marker === 0xc2) && len >= 7 && offset + 9 <= bytes.length) {
          height = view.getUint16(offset + 5);
          width = view.getUint16(offset + 7);
          if (width > 0 && height > 0) break;
        }
        offset += 2 + len;
      }
      if (width > 0 && height > 0) {
        result = { width, height, dpiX, dpiY };
      }
    }

    this._imageDimsCache.set(cacheKey, result);
    return result;
  }

  _computeImageCropStyles(shape) {
    if (!shape) return null;

    // 1. If cropPct is available (from PPTX a:srcRect or preserved cropPct)
    let cropPct = shape.cropPct;
    if (typeof cropPct === "string") {
      try {
        cropPct = JSON.parse(cropPct);
      } catch (_) {
        const parts = cropPct.split(",").map((s) => parseFloat(s.trim()));
        if (parts.length === 4 && parts.every((n) => !isNaN(n))) {
          cropPct = { l: parts[0], t: parts[1], r: parts[2], b: parts[3] };
        } else {
          cropPct = null;
        }
      }
    }
    if (cropPct && typeof cropPct === "object") {
      const l = Number(cropPct.l ?? cropPct.left) || 0;
      const t = Number(cropPct.t ?? cropPct.top) || 0;
      const r = Number(cropPct.r ?? cropPct.right) || 0;
      const b = Number(cropPct.b ?? cropPct.bottom) || 0;
      const origW = 100;
      const origH = 100;
      const visW = Math.max(0.001, origW - l - r);
      const visH = Math.max(0.001, origH - t - b);
      const wPct = (origW / visW) * 100;
      const hPct = (origH / visH) * 100;
      const leftPct = (l / visW) * 100;
      const topPct = (t / visH) * 100;
      return {
        wPct,
        hPct,
        leftPct,
        topPct,
        cssText: `position:absolute;width:${wPct}%;height:${hPct}%;left:-${leftPct}%;top:-${topPct}%;max-width:none;max-height:none;object-fit:fill;pointer-events:none;`
      };
    }

    // 2. If only crop (cm) is available (ODP / FODP without PPTX)
    if (!shape.crop) return null;
    let crop = shape.crop;
    if (typeof crop === "string") {
      try { crop = JSON.parse(crop); } catch (_) { return null; }
    }
    if (!crop || typeof crop !== "object") return null;
    const topCm = this._parseCropCm(crop.top);
    const rightCm = this._parseCropCm(crop.right);
    const bottomCm = this._parseCropCm(crop.bottom);
    const leftCm = this._parseCropCm(crop.left);

    // Try reading logical dimensions from image data (JPEG JFIF/EXIF, PNG pHYs; fallback 96dpi)
    const probed = this._probeImageDimensionsAndDpi(shape.src);
    if (probed && probed.width > 0 && probed.height > 0) {
      const dpiX = probed.dpiX || 96;
      const dpiY = probed.dpiY || 96;
      const origWCm = (probed.width / dpiX) * 2.54;
      const origHCm = (probed.height / dpiY) * 2.54;
      const visW = origWCm - leftCm - rightCm;
      const visH = origHCm - topCm - bottomCm;
      if (visW > 0 && visH > 0) {
        const wPct = (origWCm / visW) * 100;
        const hPct = (origHCm / visH) * 100;
        const leftPct = (leftCm / visW) * 100;
        const topPct = (topCm / visH) * 100;
        return {
          wPct,
          hPct,
          leftPct,
          topPct,
          cssText: `position:absolute;width:${wPct}%;height:${hPct}%;left:-${leftPct}%;top:-${topPct}%;max-width:none;max-height:none;object-fit:fill;pointer-events:none;`
        };
      }
    }

    // Fallback: 96 DPI frame + crop
    const cmToPx = 37.795275591; // 96 DPI
    const topPx = topCm * cmToPx;
    const rightPx = rightCm * cmToPx;
    const bottomPx = bottomCm * cmToPx;
    const leftPx = leftCm * cmToPx;
    const shapeW = shape.w || 200;
    const shapeH = shape.h || 120;
    const origWPx = Math.max(1, shapeW + leftPx + rightPx);
    const origHPx = Math.max(1, shapeH + topPx + bottomPx);
    const wPct = (origWPx / shapeW) * 100;
    const hPct = (origHPx / shapeH) * 100;
    const leftPct = (leftPx / shapeW) * 100;
    const topPct = (topPx / shapeH) * 100;
    return {
      wPct,
      hPct,
      leftPct,
      topPct,
      cssText: `position:absolute;width:${wPct}%;height:${hPct}%;left:-${leftPct}%;top:-${topPct}%;max-width:none;max-height:none;object-fit:fill;pointer-events:none;`
    };
  }

  _shapePresentationHtml(shape, options = {}) {
    if (shape.hidden) return "";
    const shapeId = this._escapeShapeText(String(shape.id ?? ""));
    const actionValue = shape.action && typeof shape.action === "object" ? JSON.stringify(shape.action) : String(shape.action || shape.href || "");
    const actionAttr = actionValue ? ` data-vno-action="${this._escapeShapeText(actionValue)}"` : "";
    const morphAttrs = ` data-vno-shape-id="${shapeId}" data-vno-shape-type="${this._escapeShapeText(shape.type || "rect")}"${actionAttr}`;
    if (shape.type === "connector") {
      const marker = shape.arrowEnd ? "marker-end='url(#vno-show-arrow)'" : "";
      return `<svg class="vno-show-connector"${morphAttrs} style="position:absolute;inset:0;width:${this.slideSize.width}px;height:${this.slideSize.height}px;overflow:visible" viewBox="0 0 ${this.slideSize.width} ${this.slideSize.height}"><defs><marker id="vno-show-arrow" markerWidth="7" markerHeight="7" refX="6" refY="3.5" orient="auto"><path d="M0,0 L7,3.5 L0,7 Z" fill="${shape.color || "#475569"}"/></marker></defs><line x1="${shape.x1}" y1="${shape.y1}" x2="${shape.x2}" y2="${shape.y2}" stroke="${shape.color || "#475569"}" stroke-width="3" ${marker}/></svg>`;
    }
    if (shape.type === "ink" || shape.type === "path") {
      const stroke = shape.stroke || shape.color || "#DC2626";
      const strokeWidth = shape.strokeWidth || 3;
      const viewBox = shape.viewBox || `0 0 ${shape.w} ${shape.h}`;
      return `<svg class="vno-show-shape vno-show-ink"${morphAttrs} style="position:absolute;left:${shape.x}px;top:${shape.y}px;width:${shape.w}px;height:${shape.h}px;overflow:visible;pointer-events:none;" viewBox="${this._escapeShapeText(viewBox)}"><path d="${this._escapeShapeText(shape.d || "")}" stroke="${this._escapeShapeText(stroke)}" stroke-width="${strokeWidth}" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>`;
    }
    const transformParts = [];
    if (shape.rotation) transformParts.push(`rotate(${shape.rotation}deg)`);
    if (shape.flipH) transformParts.push("scaleX(-1)");
    if (shape.flipV) transformParts.push("scaleY(-1)");
    const rotateStyle = transformParts.length ? `transform:${transformParts.join(" ")};transform-origin:center center;` : "";
    const pos = `position:absolute;left:${shape.x}px;top:${shape.y}px;width:${shape.w}px;height:${shape.h}px;${rotateStyle}${actionValue ? "cursor:pointer;" : ""}`;
    let animStyle = "";
    let animAttrs = "";
    if (!options.suppressAnimation && shape.animation?.type && shape.animation.type !== "none") {
      const timelineItem = options.timeline?.get?.(String(shape.id));
      if (!options.timeline || timelineItem) { // hiệu ứng chạy khi bấm hình khác không nằm trong chuỗi tự chạy
        const playDelay = timelineItem ? timelineItem.playDelay : (shape.animation.delay || 0);
        animStyle = timelineItem ? this._timelineItemStyle(timelineItem) : this._animationInlineStyle(shape.animation, playDelay);
        animAttrs = ` data-vno-anim-target="${shapeId}" data-vno-anim-order="${timelineItem ? timelineItem.index : ""}" data-vno-anim-delay="${playDelay}" data-vno-anim-type="${this._escapeShapeText(shape.animation.type)}"`;
      }
    }
    const triggerGroups = options.triggered?.get?.(String(shape.id));
    if (!options.suppressAnimation && triggerGroups?.length) {
      if (triggerGroups[0].entrance) animStyle += "opacity:0;";
      animAttrs += ` data-vno-anim-triggers="${this._escapeShapeText(JSON.stringify(triggerGroups.map((group) => ({ id: group.id, css: group.css }))))}"`;
    }
    if (shape.type === "image" && shape.src) {
      const cropInfo = this._computeImageCropStyles(shape);
      if (cropInfo) {
        return `<div${morphAttrs}${animAttrs} style="${pos}${animStyle}overflow:hidden;box-shadow:none;"><img src="${shape.src}" style="position:absolute;width:${cropInfo.wPct}%;height:${cropInfo.hPct}%;left:-${cropInfo.leftPct}%;top:-${cropInfo.topPct}%;max-width:none;max-height:none;object-fit:fill;" /></div>`;
      }
      return `<img src="${shape.src}"${morphAttrs}${animAttrs} style="${pos}${animStyle}object-fit:contain;box-shadow:0 2px 8px rgba(0,0,0,.15)" />`;
    }
    const mediaAttrs = `${shape.mediaLoop ? " loop" : ""}${shape.mediaAutoplay ? " autoplay" : ""}`;
    if (shape.type === "video" && shape.src) return `<video src="${shape.src}"${morphAttrs}${animAttrs}${mediaAttrs} controls style="${pos}${animStyle}box-shadow:0 2px 8px rgba(0,0,0,.15)"></video>`;
    if (shape.type === "audio" && shape.src) return `<audio src="${shape.src}"${morphAttrs}${animAttrs}${mediaAttrs} controls style="${pos}${animStyle}"></audio>`;
    if (shape.type === "chart") return `<div class="vno-show-shape vno-show-chart"${morphAttrs}${animAttrs} style="${pos}${animStyle}background:#fff;overflow:hidden">${this._renderChartSvg(shape)}</div>`;
    if (shape.type === "wordart") {
      const textCss = buildWordArtCss(shape);
      const text = `<span class="vno-wordart-text" data-vno-wordart="true" data-vno-wordart-preset="${this._escapeShapeText(shape.presetId || "")}" style="${textCss}">${this._escapeShapeText(shape.text)}</span>`;
      return `<div class="vno-show-shape vno-show-wordart"${morphAttrs}${animAttrs} style="${pos}${animStyle}background:transparent;display:flex;align-items:center;justify-content:center;overflow:visible">${text}</div>`;
    }
    const isDiagramNode = !!(shape.diagramGroupId || shape.diagramRole === "node");
    // SLIDES-2-3110 c: hình dựng sẵn vẽ bằng SVG (cùng _presetForShape với trình soạn), phần tử không tô nền/viền.
    const preset = this._presetForShape(shape);
    const geometry = this._presetGeometrySvg(shape, preset);
    const radius = shape.type === "ellipse" ? "50%" : (isDiagramNode ? "6px" : (preset?.css?.borderRadius || "0px"));
    const border = !geometry && (shape.stroke || shape.strokeColor) ? `border:${shape.strokeWidth || 1}px solid ${shape.stroke || shape.strokeColor};box-sizing:border-box;` : "";
    const opacity = isDiagramNode ? ".85" : (shape.opacity != null ? String(shape.opacity) : "1");
    const textWeight = shape.fontWeight ? `font-weight:${shape.fontWeight};` : (!isDiagramNode ? "font-weight:normal;" : "");
    const textSize = shape.fontSize ? `font-size:${typeof shape.fontSize === "number" ? `${shape.fontSize}px` : shape.fontSize};` : "";
    const textColor = (shape.fontColor || shape.textColor) ? `color:${shape.fontColor || shape.textColor};` : "";
    const textAlign = shape.textAlign ? `text-align:${shape.textAlign};` : "";
    const textStyle = [textWeight, textSize, textColor, textAlign].filter(Boolean).join("");
    const text = shape.text !== undefined ? `<span class="vno-show-shape-text"${textStyle ? ` style="${textStyle}"` : ""}>${this._escapeShapeText(shape.text)}</span>` : "";
    const background = geometry ? "transparent" : (shape.fill || shape.color || "#3b82f6");
    return `<div class="vno-show-shape"${morphAttrs}${animAttrs} style="${pos}${animStyle}background:${background};opacity:${opacity};border-radius:${radius};${border}">${geometry}${text}</div>`;
  }

  _getMorphMatches(fromSlide, toSlide) {
    const fromById = new Map((fromSlide?.shapes || []).map(shape => [String(shape.id), shape]));
    return (toSlide?.shapes || []).flatMap((toShape) => {
      const fromShape = fromById.get(String(toShape.id));
      if (!fromShape || fromShape.type === "connector" || toShape.type === "connector" || fromShape.type !== toShape.type) return [];
      const geometry = [fromShape.x, fromShape.y, fromShape.w, fromShape.h, toShape.x, toShape.y, toShape.w, toShape.h];
      return geometry.every(Number.isFinite) ? [{ id: String(toShape.id), from: fromShape, to: toShape }] : [];
    });
  }

  _applyMorphTransition(content, fromSlide, toSlide, duration) {
    const matches = this._getMorphMatches(fromSlide, toSlide);
    if (!matches.length) return false;
    const nodes = [...(content.querySelectorAll?.("[data-vno-shape-id]") || [])];
    const nodeById = new Map(nodes.map(node => [String(node.dataset?.vnoShapeId || ""), node]));
    const matchedIds = new Set(matches.map(match => match.id));
    const ms = Math.max(1, Number(duration) || 500);

    for (const match of matches) {
      const node = nodeById.get(match.id);
      if (!node) continue;
      const scaleX = match.to.w ? match.from.w / match.to.w : 1;
      const scaleY = match.to.h ? match.from.h / match.to.h : 1;
      node.classList?.add("vno-morph-shape");
      node.dataset.vnoMorphState = "from";
      node.style.transition = `transform ${ms}ms ease-in-out, background-color ${ms}ms ease-in-out, opacity ${ms}ms ease-in-out`;
      node.style.transformOrigin = "top left";
      node.style.transform = `translate(${match.from.x - match.to.x}px, ${match.from.y - match.to.y}px) scale(${scaleX}, ${scaleY})`;
      node.style.backgroundColor = match.from.color || "#3b82f6";
      node.style.opacity = "0.9";
    }
    for (const node of nodes) {
      if (!matchedIds.has(String(node.dataset?.vnoShapeId || ""))) node.classList?.add("vno-morph-enter");
    }

    // Commit the FLIP start state before moving to the target state; this is required for a real CSS transition.
    for (const match of matches) void nodeById.get(match.id)?.offsetWidth;

    const start = () => {
      for (const match of matches) {
        const node = nodeById.get(match.id);
        if (!node) continue;
        node.dataset.vnoMorphState = "running";
        node.style.transform = "translate(0px, 0px) scale(1, 1)";
        node.style.backgroundColor = match.to.color || "#3b82f6";
        node.style.opacity = "0.9";
      }
    };
    setTimeout(start, 32);
    return true;
  }

  /**
   * P19: một hình trong ảnh thu nhỏ của trang nhập từ tệp, vẽ ở TỌA ĐỘ THẬT (px của trang) để cả trang được thu nhỏ
   * bằng một phép scale — chữ giữ màu/cỡ/phông (textHtml như trình soạn), ảnh/biểu đồ/hình dùng cùng đường vẽ trình chiếu.
   */
  _shapeThumbHtml(shape) {
    if (!shape || shape.hidden) return "";
    if ((shape.type === "textbox" || shape.type === "text") && !shape.diagramGroupId) {
      const num = (value) => (Number.isFinite(Number(value)) ? Number(value) : 0);
      const bg = (shape.fill && shape.fill !== "transparent" && shape.fill !== "none") ? shape.fill
        : ((shape.color && shape.color !== "transparent" && shape.color !== "none") ? shape.color : "transparent");
      const justify = shape.textVAlign === "middle" ? "center" : (shape.textVAlign === "bottom" ? "flex-end" : "flex-start");
      const transforms = [];
      if (shape.rotation) transforms.push(`rotate(${shape.rotation}deg)`);
      if (shape.flipH) transforms.push("scaleX(-1)");
      if (shape.flipV) transforms.push("scaleY(-1)");
      const box = `position:absolute;left:${num(shape.x)}px;top:${num(shape.y)}px;width:${num(shape.w)}px;height:${num(shape.h)}px;`
        + `padding:${num(shape.paddingTop)}px ${num(shape.paddingRight)}px ${num(shape.paddingBottom)}px ${num(shape.paddingLeft)}px;`
        + `box-sizing:border-box;overflow:hidden;display:flex;flex-direction:column;justify-content:${justify};background:${bg};`
        + (transforms.length ? `transform:${transforms.join(" ")};transform-origin:center center;` : "");
      const textCss = [
        shape.fontWeight ? `font-weight:${shape.fontWeight};` : "",
        shape.fontSize ? `font-size:${typeof shape.fontSize === "number" ? `${shape.fontSize}px` : shape.fontSize};` : "",
        (shape.fontColor || shape.textColor) ? `color:${shape.fontColor || shape.textColor};` : "",
        shape.textAlign ? `text-align:${shape.textAlign};` : ""
      ].join("");
      const inner = shape.textHtml && this._htmlLooksFormatted(shape.textHtml)
        ? shape.textHtml
        : this._escapeShapeText(shape.text || "");
      return `<div class="vno-thumb-shape vno-thumb-textbox" style="${box}"><div class="vno-thumb-shape-text" style="white-space:pre-wrap;overflow-wrap:break-word;${textCss}">${inner}</div></div>`;
    }
    if (shape.type === "image" && shape.src) {
      // Ngăn trái vẽ lại sau mỗi lần gõ: ảnh data: nhiều MB đổi sang blob: URL một lần để innerHTML không phải phân tích lại.
      const url = this._thumbImageUrl(shape.src);
      const pos = `position:absolute;left:${Number(shape.x) || 0}px;top:${Number(shape.y) || 0}px;width:${Number(shape.w) || 0}px;height:${Number(shape.h) || 0}px;`
        + (shape.rotation ? `transform:rotate(${shape.rotation}deg);transform-origin:center center;` : "");
      const crop = this._computeImageCropStyles(shape);
      const img = crop
        ? `<img src="${url}" alt="" style="position:absolute;width:${crop.wPct}%;height:${crop.hPct}%;left:-${crop.leftPct}%;top:-${crop.topPct}%;max-width:none;max-height:none;object-fit:fill;" />`
        : `<img src="${url}" alt="" style="width:100%;height:100%;object-fit:contain;" />`;
      return `<div class="vno-thumb-shape vno-thumb-image" style="${pos}overflow:hidden;">${img}</div>`;
    }
    return this._shapePresentationHtml(shape, { suppressAnimation: true });
  }

  /** data: URL lớn → blob: URL (bộ nhớ đệm theo chuỗi nguồn, thu hồi khi hủy trình soạn); nguồn khác giữ nguyên. */
  _thumbImageUrl(src) {
    const value = String(src || "");
    if (!value.startsWith("data:") || value.length < 4096
      || typeof URL === "undefined" || typeof URL.createObjectURL !== "function" || typeof Blob === "undefined" || typeof atob !== "function") {
      return value;
    }
    if (!this._thumbBlobUrls) this._thumbBlobUrls = new Map();
    const cached = this._thumbBlobUrls.get(value);
    if (cached) return cached;
    try {
      const comma = value.indexOf(",");
      const meta = value.slice(5, comma);
      if (!/;base64$/i.test(meta)) return value;
      const binary = atob(value.slice(comma + 1));
      const bytes = new Uint8Array(binary.length);
      for (let i = 0; i < binary.length; i += 1) bytes[i] = binary.charCodeAt(i);
      const url = URL.createObjectURL(new Blob([bytes], { type: meta.replace(/;base64$/i, "") || "application/octet-stream" }));
      this._thumbBlobUrls.set(value, url);
      return url;
    } catch (_) {
      return value;
    }
  }

  _shapeSorterHtml(shape) {
    if (shape.type === "connector") {
      return `<svg class="vno-sorter-shape" viewBox="0 0 ${this.slideSize.width} ${this.slideSize.height}" preserveAspectRatio="none"><line x1="${shape.x1}" y1="${shape.y1}" x2="${shape.x2}" y2="${shape.y2}" stroke="${shape.color || "#475569"}" stroke-width="8"/></svg>`;
    }
    if (shape.type === "wordart") {
      const box = `left:${shape.x / this.slideSize.width * 100}%;top:${shape.y / this.slideSize.height * 100}%;width:${shape.w / this.slideSize.width * 100}%;height:${shape.h / this.slideSize.height * 100}%;background:transparent;display:flex;align-items:center;justify-content:center;overflow:hidden`;
      return `<div class="vno-sorter-shape-node vno-sorter-wordart" style="${box}"><span class="vno-wordart-text" data-vno-wordart="true" style="${buildWordArtCss(shape, { fontScale: 0.22 })}">${this._escapeShapeText(shape.text || "")}</span></div>`;
    }
    if (shape.type === "chart") {
      const box = `left:${shape.x / this.slideSize.width * 100}%;top:${shape.y / this.slideSize.height * 100}%;width:${shape.w / this.slideSize.width * 100}%;height:${shape.h / this.slideSize.height * 100}%;background:#fff;overflow:hidden`;
      return `<div class="vno-sorter-shape-node vno-sorter-chart" data-chart-type="${this._escapeShapeText(shape.chartType)}" style="${box}">${this._renderChartSvg(shape)}</div>`;
    }
    if (shape.type === "textbox" || shape.type === "text") {
      const bg = (shape.color && shape.color !== "transparent" && shape.color !== "none") ? shape.color : "transparent";
      const box = `left:${shape.x / this.slideSize.width * 100}%;top:${shape.y / this.slideSize.height * 100}%;width:${shape.w / this.slideSize.width * 100}%;height:${shape.h / this.slideSize.height * 100}%;background:${bg};overflow:hidden;box-sizing:border-box`;
      return `<div class="vno-sorter-shape-node vno-sorter-textbox" style="${box}">${this._escapeShapeText(shape.text || "")}</div>`;
    }
    if (shape.type !== "rect" && shape.type !== "ellipse" && shape.type !== "arrow") return "";
    const box = `left:${shape.x / this.slideSize.width * 100}%;top:${shape.y / this.slideSize.height * 100}%;width:${shape.w / this.slideSize.width * 100}%;height:${shape.h / this.slideSize.height * 100}%`;
    // SLIDES-2-3110 c: hình dựng sẵn (mũi tên, sao…) vẽ bằng SVG như trình soạn, không thành khối chữ nhật.
    const preset = this._presetForShape(shape);
    const geometry = this._presetGeometrySvg(shape, preset);
    if (geometry) {
      return `<div class="vno-sorter-shape-node vno-sorter-preset" style="${box};background:transparent">${geometry}<span class="vno-sorter-shape-text">${this._escapeShapeText(shape.text || "")}</span></div>`;
    }
    const isDiagramNode = !!(shape.diagramGroupId || shape.diagramRole === "node");
    const radius = shape.type === "ellipse" ? "50%" : (isDiagramNode ? "4px" : (preset?.css?.borderRadius || "0px"));
    const border = (shape.stroke || shape.strokeColor) ? `;border:${Math.max(1, Math.round((shape.strokeWidth || 1) * 0.2))}px solid ${shape.stroke || shape.strokeColor};box-sizing:border-box` : "";
    const style = `${box};background:${shape.fill || shape.color || "#3b82f6"};border-radius:${radius}${border}`;
    return `<div class="vno-sorter-shape-node" style="${style}">${this._escapeShapeText(shape.text || "")}</div>`;
  }

  /**
   * Danh sách trang sẽ in - mặc định "Full Page Slides" của PowerPoint thật:
   * mỗi trang chiếu KHÔNG ẩn là một trang in. Trang chiếu ẩn (Hide Slide)
   * không được in mặc định, đúng hành vi PowerPoint thật (Print Hidden Slides
   * phải bật riêng - 3T Slide chưa có tùy chọn đó, xem GAP trong handoff).
   */
  computePrintPages() {
    const pages = [];
    this.slides.forEach((slide, index) => {
      if (slide.hidden) return;
      pages.push({ slide, index });
    });
    return { pages, totalPages: pages.length, slideWidth: this.slideSize.width, slideHeight: this.slideSize.height };
  }

  /** Cùng công thức &P/&N/ngày mà _renderHeaderFooter() dùng cho slide ĐANG active, áp dụng cho MỘT slide bất kỳ theo index thật của nó. */
  _computeSlideFooterTexts(slide, index) {
    const hf = slide?.headerFooter || this.headerFooter || {};
    const dateText = hf.showDate ? formatDateTime(new Date(), hf.dateFormat || "dd/MM/yyyy") : "";
    const footerText = hf.showFooter !== false ? (hf.footerText ?? this.masterTheme?.footerText ?? "") : "";
    const pageText = hf.showSlideNumber !== false ? `Trang ${index + 1} / ${this.slides.length}` : "";
    return { dateText, footerText, pageText };
  }

  /** Dựng một trang in THẬT cho một slide - tái sử dụng _slideSurfaceInlineStyle()/_shapeSorterHtml() (đã dùng cho Slide Sorter) để nội dung khớp với những gì các nơi khác của app đã hiển thị, không vẽ lại từ đầu. */
  _renderSlidePrintPage(slide, index) {
    const theme = this.masterTheme || {};
    const surface = document.createElement("div");
    surface.className = "vno-slides-print-surface";
    surface.style.cssText = `${this._slideSurfaceInlineStyle(slide)};font-family:${theme.fontFamily || "sans-serif"}`;

    const accent = document.createElement("div");
    accent.className = "vno-slides-print-accent";
    accent.style.background = theme.accentColor || "#b53818";
    surface.appendChild(accent);

    const title = document.createElement("div");
    title.className = "vno-slides-print-title";
    title.style.color = theme.titleColor || "#0f172a";
    title.textContent = slide.title || "";
    surface.appendChild(title);

    const body = document.createElement("div");
    body.className = "vno-slides-print-body";
    body.style.color = theme.bodyColor || "#475569";
    body.textContent = slide.body || "";
    surface.appendChild(body);

    const shapesHost = document.createElement("div");
    shapesHost.className = "vno-slides-print-shapes";
    shapesHost.innerHTML = (slide.shapes || []).map(shape => this._shapeSorterHtml(shape)).join("");
    surface.appendChild(shapesHost);

    const { dateText, footerText, pageText } = this._computeSlideFooterTexts(slide, index);
    if (dateText || footerText || pageText) {
      const footer = document.createElement("div");
      footer.className = "vno-slides-print-footer";
      footer.innerHTML =
        `<span class="vno-slides-print-hf-date">${this._escapeShapeText(dateText)}</span>` +
        `<span class="vno-slides-print-hf-footer">${this._escapeShapeText(footerText)}</span>` +
        `<span class="vno-slides-print-hf-number">${this._escapeShapeText(pageText)}</span>`;
      surface.appendChild(footer);
    }
    return surface;
  }

  /** Dựng vùng DOM CHỈ-DÙNG-ĐỂ-IN cho toàn bộ slide KHÔNG ẩn, ẩn khi xem thường và chỉ hiện trong @media print - canvas sống chỉ có 1 slide đang active trong DOM, không thể in trực tiếp toàn bộ deck. */
  _syncSlidesPrintOnlyDom() {
    if (typeof document === "undefined") return null;
    const result = this.computePrintPages();
    let container = document.querySelector("#vno-slides-print-only");
    if (!container) {
      container = document.createElement("div");
      container.id = "vno-slides-print-only";
      container.className = "vno-slides-print-only";
      if (typeof container.setAttribute === "function") container.setAttribute("id", "vno-slides-print-only");
      document.body.appendChild(container);
    }
    container.innerHTML = "";
    result.pages.forEach(({ slide, index }, order) => {
      const pageDiv = document.createElement("div");
      pageDiv.className = "vno-slides-print-page";
      const isLastPage = order === result.pages.length - 1;
      pageDiv.style.pageBreakAfter = isLastPage ? "auto" : "always";
      pageDiv.style.breakAfter = isLastPage ? "auto" : "page";
      pageDiv.style.breakInside = "avoid";
      pageDiv.appendChild(this._renderSlidePrintPage(slide, index));
      container.appendChild(pageDiv);
    });
    return { container, result };
  }

  /** Chuyển nút xem trước cũ về lệnh In dùng chung của Platform. */
  print() {
    return globalCommandBus.execute("common.file.print");
  }

  closePrintPreview() {
    if (typeof document === "undefined") return false;
    const overlay = document.querySelector(".vno-slides-print-preview-overlay");
    if (overlay) {
      document.removeEventListener("keydown", overlay._onKey);
      overlay.remove();
      if (this._printPreviewPrevFocus && typeof this._printPreviewPrevFocus.focus === "function") {
        try { this._printPreviewPrevFocus.focus(); } catch (_) {}
      }
      this._printPreviewPrevFocus = null;
      return true;
    }
    return false;
  }

  /** Mở overlay Xem trước khi in THẬT - dùng chung _renderSlidePrintPage() với print() nên Preview và bản in luôn khớp nhau. */
  openPrintPreview() {
    if (typeof document === "undefined") return null;
    if (!this._slidesChartTools) {
      return withLazyFeatureProgress("slides", "Xem trước khi in", async () => {
        await this._loadSlidesChartTools(false);
        return this.openPrintPreview();
      });
    }
    this.closePrintPreview();
    this._previewPageIndex = 0;

    const result = this.computePrintPages();
    const totalPages = result.totalPages;

    this._printPreviewPrevFocus = document.activeElement;
    const overlay = document.createElement("div");
    overlay.className = "vno-slides-print-preview-overlay";
    overlay.setAttribute("role", "dialog");
    overlay.setAttribute("aria-modal", "true");
    overlay.setAttribute("aria-label", t("slidesDialogs.printPreview.title", "Xem trước khi in"));

    const printLabel = t("slidesDialogs.printPreview.printBtn", "In tài liệu");
    const prevLabel = t("slidesDialogs.printPreview.prevPage", "◀ Trang trước");
    const nextLabel = t("slidesDialogs.printPreview.nextPage", "Trang sau ▶");
    const pagePrefix = t("slidesDialogs.printPreview.pagePrefix", "Trang ");
    const closeLabel = t("slidesDialogs.printPreview.closeTooltip", "Đóng xem trước (Esc)");
    const slideCountLabel = t("slidesDialogs.printPreview.slideCount", { count: totalPages }) || `${totalPages} trang chiếu`;

    overlay.innerHTML = `
      <header class="vno-slides-print-preview-toolbar" role="toolbar" aria-label="${t("slidesDialogs.printPreview.title", "Xem trước khi in")}">
        <button type="button" class="vno-btn vno-btn-primary vno-slides-pp-print" title="${printLabel} (Ctrl+P)">${printLabel}</button>
        <div class="vno-slides-pp-info">${this.slideSize.width}x${this.slideSize.height} · ${slideCountLabel}</div>
        <div class="vno-slides-pp-nav">
          <button type="button" class="vno-btn vno-slides-pp-prev" ${totalPages <= 1 ? "disabled" : ""} title="${prevLabel}">${prevLabel}</button>
          <div class="vno-slides-pp-page-indicator">${pagePrefix}<span class="vno-slides-pp-current">1</span> / <span class="vno-slides-pp-total">${totalPages}</span></div>
          <button type="button" class="vno-btn vno-slides-pp-next" ${totalPages <= 1 ? "disabled" : ""} title="${nextLabel}">${nextLabel}</button>
        </div>
        <button type="button" class="vno-btn vno-btn-icon-only vno-slides-pp-close" title="${closeLabel}" aria-label="${closeLabel}">&times;</button>
      </header>
      <main class="vno-slides-print-preview-viewport"></main>
    `;

    const viewport = overlay.querySelector(".vno-slides-print-preview-viewport");
    const renderPage = (index) => {
      this._previewPageIndex = Math.max(0, Math.min(totalPages - 1, index));
      viewport.innerHTML = "";
      const pageDiv = document.createElement("div");
      pageDiv.className = "vno-slides-print-preview-page";
      const entry = result.pages[this._previewPageIndex] || result.pages[0];
      if (entry) pageDiv.appendChild(this._renderSlidePrintPage(entry.slide, entry.index));
      viewport.appendChild(pageDiv);
      overlay.querySelector(".vno-slides-pp-current").textContent = String(this._previewPageIndex + 1);
      overlay.querySelector(".vno-slides-pp-prev").disabled = this._previewPageIndex <= 0;
      overlay.querySelector(".vno-slides-pp-next").disabled = this._previewPageIndex >= totalPages - 1;
    };

    overlay.querySelector(".vno-slides-pp-print").addEventListener("click", () => this.print());
    overlay.querySelector(".vno-slides-pp-prev").addEventListener("click", () => renderPage(this._previewPageIndex - 1));
    overlay.querySelector(".vno-slides-pp-next").addEventListener("click", () => renderPage(this._previewPageIndex + 1));
    overlay.querySelector(".vno-slides-pp-close").addEventListener("click", () => this.closePrintPreview());

    const onKey = (event) => {
      if (event.key === "Escape") { this.closePrintPreview(); }
      else if (event.key === "ArrowRight") { renderPage(this._previewPageIndex + 1); }
      else if (event.key === "ArrowLeft") { renderPage(this._previewPageIndex - 1); }
    };
    overlay._onKey = onKey;
    document.addEventListener("keydown", onKey);

    document.body.appendChild(overlay);
    renderPage(0);
    overlay.querySelector(".vno-slides-pp-close")?.focus();
    return overlay;
  }

  /**
   * Bộ chuẩn hóa gõ gọi lại ngay khi gắn vào khung chữ và khi rời khung, dù người dùng chưa gõ gì. Chưa đổi thì không
   * được ghi: textContent nối liền các đoạn, ghi vào mô hình là mất chỗ ngắt đoạn của tệp.
   */
  _shapeTextCommitter(shapeId, textEl, rich = true) {
    let seen = this._captureEditableHtml(textEl);
    return () => {
      const html = this._captureEditableHtml(textEl);
      if (html === seen) return;
      seen = html;
      this.updateShapeText(shapeId, rich ? (textEl.innerText || textEl.textContent) : textEl.textContent, rich ? html : undefined);
    };
  }

  updateShapeText(shapeId, text, html) {
    const shape = this.slides[this.currentSlideIndex]?.shapes?.find(item => String(item.id) === String(shapeId));
    if (!shape || shape.type === "connector") return false;
    // Mỗi dòng là một đoạn khi lưu PPTX, trong hộp văn bản lẫn trong hình; riêng WordArt giữ 1 dòng.
    const normalized = String(text || "").normalize("NFC");
    shape.text = shape.type !== "wordart"
      ? normalized.replace(/\r\n?/g, "\n").replace(/\n+$/, "")
      : normalized.replace(/\r?\n/g, " ");
    if (html !== undefined) {
      if (this._htmlLooksFormatted(html)) shape.textHtml = html;
      else delete shape.textHtml;
    }
    this._renderThumbnails();
    if (this.slideSorterOverlay) this._renderSlideSorterGrid();
    return true;
  }

  /**
   * Chèn một hình ảnh THẬT (do người dùng chọn qua hộp thoại file) vào slide hiện tại.
   * @param {string} dataUrl Ảnh dạng data URI đã đọc thật từ tệp người dùng chọn
   */
  insertImage(dataUrl) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide || !dataUrl) return false;
    if (!Array.isArray(slide.shapes)) slide.shapes = [];

    const offset = slide.shapes.length * 24;
    const newShape = {
      id: Date.now(),
      type: "image",
      x: 100 + offset,
      y: 100 + offset,
      w: 280,
      h: 180,
      src: dataUrl,
      animation: { type: "none", duration: 500, delay: 0 }
    };
    slide.shapes.push(newShape);

    this.setSelectedTarget(newShape.id);
    this._renderShapesLayer();
    return true;
  }

  /**
   * Chèn video/audio THẬT (đã đọc thành Data URL từ tệp người dùng chọn) vào slide hiện tại.
   * Giới hạn kích thước hợp lý: cảnh báo (không chặn) nếu tệp > MAX_MEDIA_SIZE_MB, vì Data URL
   * nhúng trực tiếp vào bộ nhớ/FODP sẽ phình to theo kích thước tệp gốc (base64 ~+33%).
   * @param {"video"|"audio"} mediaType
   * @param {string} dataUrl
   * @param {number} [sizeBytes]
   */
  insertMedia(mediaType, dataUrl, sizeBytes = 0) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide || !dataUrl || (mediaType !== "video" && mediaType !== "audio")) return false;
    if (!Array.isArray(slide.shapes)) slide.shapes = [];

    const MAX_MEDIA_SIZE_MB = 10;
    if (sizeBytes > MAX_MEDIA_SIZE_MB * 1024 * 1024) {
      console.warn(`[Slide] Tệp media ${(sizeBytes / 1024 / 1024).toFixed(1)}MB vượt ngưỡng khuyến nghị ${MAX_MEDIA_SIZE_MB}MB — có thể làm chậm lưu/mở tệp vì được nhúng dạng Data URL.`);
    }

    const offset = slide.shapes.length * 24;
    const newShape = {
      id: Date.now(),
      type: mediaType,
      x: 100 + offset,
      y: 100 + offset,
      w: mediaType === "video" ? 320 : 260,
      h: mediaType === "video" ? 200 : 40,
      src: dataUrl,
      animation: { type: "none", duration: 500, delay: 0 }
    };
    slide.shapes.push(newShape);
    this._recordShapeHistory("shape-add", newShape);

    this.setSelectedTarget(newShape.id);
    this._renderShapesLayer();
    return true;
  }

  insertVideo(dataUrl, sizeBytes) {
    return this.insertMedia("video", dataUrl, sizeBytes);
  }

  insertAudio(dataUrl, sizeBytes) {
    return this.insertMedia("audio", dataUrl, sizeBytes);
  }

  /**
   * Xóa một shape/media thật khỏi slide hiện tại theo id, có Undo/Redo qua stack Slides hiện có.
   * @param {string|number} [shapeId] Mặc định = shape đang được chọn (selectedTarget)
   */
  deleteShape(shapeId = this.selectedTarget) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide || !Array.isArray(slide.shapes) || shapeId == null) return false;
    const index = slide.shapes.findIndex((sh) => String(sh.id) === String(shapeId));
    if (index < 0) return false;
    const shape = slide.shapes[index];
    if (shape.diagramRole === "node" && shape.diagramGroupId) {
      const removed = slide.shapes
        .map((item, itemIndex) => ({ shape: item, index: itemIndex }))
        .filter(item => String(item.shape.id) === String(shapeId) || (
          item.shape.diagramRole === "connector" &&
          item.shape.diagramGroupId === shape.diagramGroupId &&
          (String(item.shape.sourceId) === String(shapeId) || String(item.shape.targetId) === String(shapeId))
        ));
      const removedIds = new Set(removed.map(item => String(item.shape.id)));
      slide.shapes = slide.shapes.filter(item => !removedIds.has(String(item.id)));
      this.undoStack.push({ type: "diagram-node-delete", slideIndex: this.currentSlideIndex, shapes: this._cloneShapes(removed) });
      this.redoStack = [];
      this._syncUndoRedoState();
    } else {
      const [removed] = slide.shapes.splice(index, 1);
      this._recordShapeHistory("shape-delete", removed);
    }
    if (String(this.selectedTarget) === String(shapeId)) this.setSelectedTarget(null);
    this._renderShapesLayer();
    return true;
  }

  _recordShapeHistory(type, shape) {
    this.undoStack.push({ type, slideIndex: this.currentSlideIndex, shape: { ...shape } });
    this.redoStack = [];
    this._syncUndoRedoState();
  }

  /**
   * Đồng bộ trạng thái enabled của common.edit.undo/redo trên Command Bus với stack thật.
   * Bắt buộc phải gọi sau MỌI thay đổi undoStack/redoStack — commandId này dùng chung toàn Suite
   * (Writer/Sheet cũng ghi vào cùng state), nên nếu Slides không tự đồng bộ, nút Undo/Redo và
   * phím tắt Ctrl+Z/Ctrl+Y sẽ bị kẹt ở trạng thái do app khác để lại lúc khởi động trang.
   */
  _syncUndoRedoState() {
    this.options.onDocumentChange?.();
    if (typeof globalCommandBus === "undefined" || !globalCommandBus?.updateState) return;
    const hasTextUndo = (this._titleNormalizer?.customUndoStack?.length > 1)
      || (this._bodyNormalizer?.customUndoStack?.length > 1)
      || (this._body2Normalizer?.customUndoStack?.length > 1)
      || (this._notesNormalizer?.customUndoStack?.length > 1);
    globalCommandBus.updateState("common.edit.undo", { enabled: this.undoStack.length > 0 || hasTextUndo });
    globalCommandBus.updateState("common.edit.redo", { enabled: this.redoStack.length > 0 });
  }

  _shapeFillEligible(shape) {
    if (!shape) return false;
    return !["image", "video", "audio", "table", "chart", "wordart", "connector"].includes(shape.type);
  }

  _captureTextComputedFormat() {
    if (typeof window === "undefined" || typeof window.getComputedStyle !== "function") return null;
    const selection = typeof window.getSelection === "function" ? window.getSelection() : null;
    let node = selection?.anchorNode || selection?.focusNode;
    if (node && node.nodeType === 3) node = node.parentNode;
    const inSlideEditable = (candidate) => {
      if (!candidate) return false;
      if (this.titleEl?.contains?.(candidate) || this.bodyEl?.contains?.(candidate) || this.body2El?.contains?.(candidate)) return true;
      const host = candidate.closest?.("[contenteditable='true'], [contenteditable=true], [contenteditable]");
      return !!(host && this.canvasEl?.contains?.(host));
    };
    if (!inSlideEditable(node)) {
      let field = null;
      if (this.selectedTarget === "title") field = this.titleEl;
      else if (this.selectedTarget === "body") field = this.bodyEl;
      else if (this.selectedTarget === "body2") field = this.body2El;
      node = field?.querySelector?.("font, span[style], b, strong, i, em, u") || field || null;
    }
    if (!node) return null;
    try {
      const style = window.getComputedStyle(node);
      return {
        fontWeight: style.fontWeight,
        fontStyle: style.fontStyle,
        textDecoration: style.textDecorationLine || style.textDecoration,
        color: style.color,
        backgroundColor: style.backgroundColor,
        fontFamily: style.fontFamily,
        fontSize: style.fontSize
      };
    } catch {
      return null;
    }
  }

  _captureFormatPainterSource() {
    const slide = this.slides[this.currentSlideIndex];
    const result = { text: null, shape: null };
    const target = this.selectedTarget;
    if (target && target !== "title" && target !== "body" && target !== "body2") {
      const shape = slide?.shapes?.find((item) => String(item.id) === String(target));
      if (this._shapeFillEligible(shape)) {
        result.shape = { color: shape.color || "#3b82f6" };
      }
    }
    const selectedIsText = target === "title" || target === "body" || target === "body2";
    const textFormat = this._captureTextComputedFormat();
    if (selectedIsText || textFormat) result.text = textFormat;
    return result;
  }

  toggleFormatPainter(opts = {}) {
    const locked = !!opts.locked;
    const now = Date.now();
    if (this.formatPainter) {
      if (locked) {
        this.formatPainter.locked = true;
        this._syncFormatPainterUi();
        return true;
      }
      if (now - (this._formatPainterActivatedAt || 0) < 400) return true;
      this.cancelFormatPainter();
      this.options?.shell?.setStatus?.("Đã hủy sao chép định dạng.");
      return false;
    }
    return this.startFormatPainter({ locked, source: opts.source });
  }

  startFormatPainter({ locked = false, source = null } = {}) {
    const captured = source || this._captureFormatPainterSource();
    if (!captured?.text && !captured?.shape) return false;
    this.formatPainter = {
      locked: !!locked,
      text: captured.text ? { ...captured.text } : null,
      shape: captured.shape ? { ...captured.shape } : null
    };
    this._formatPainterActivatedAt = Date.now();
    this._bindFormatPainterEscape();
    this._syncFormatPainterUi();
    return true;
  }

  cancelFormatPainter() {
    if (!this.formatPainter) return false;
    this.formatPainter = null;
    this._unbindFormatPainterEscape();
    this._syncFormatPainterUi();
    return true;
  }

  _syncFormatPainterUi() {
    const active = !!this.formatPainter;
    const locked = !!this.formatPainter?.locked;
    this.container?.classList?.toggle?.("vno-format-painter-active", active);
    this.container?.classList?.toggle?.("vno-format-painter-locked", locked);
    if (this.container?.dataset) {
      if (active) this.container.dataset.formatPainter = locked ? "locked" : "on";
      else delete this.container.dataset.formatPainter;
    }
    globalCommandBus?.updateState?.("slides.edit.formatPainter", { checked: active });
  }

  _bindFormatPainterEscape() {
    this._unbindFormatPainterEscape();
    if (typeof document === "undefined" || typeof document.addEventListener !== "function") return;
    this._formatPainterEscHandler = (event) => {
      if (event.key === "Escape" && this.formatPainter) {
        event.preventDefault();
        this.cancelFormatPainter();
      }
    };
    document.addEventListener("keydown", this._formatPainterEscHandler, true);
  }

  _unbindFormatPainterEscape() {
    if (this._formatPainterEscHandler && typeof document !== "undefined" && typeof document.removeEventListener === "function") {
      document.removeEventListener("keydown", this._formatPainterEscHandler, true);
    }
    this._formatPainterEscHandler = null;
  }

  _onTextFieldFormatPainter(field) {
    if (!this.formatPainter?.text) return;
    this.applyFormatPainterToTextField(field);
  }

  _snapshotTextField(field, shapeId) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return { text: "", html: undefined };
    if (shapeId != null) {
      const shape = slide.shapes?.find((item) => String(item.id) === String(shapeId));
      return { text: shape?.text || "", html: shape?.textHtml };
    }
    if (field === "title") return { text: slide.title, html: slide.titleHtml };
    if (field === "body2") return { text: slide.body2, html: slide.body2Html };
    return { text: slide.body, html: slide.bodyHtml };
  }

  _restoreTextField(field, snapshot, shapeId) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide || !snapshot) return;
    const apply = (target, textKey, htmlKey) => {
      target[textKey] = snapshot.text;
      if (snapshot.html) target[htmlKey] = snapshot.html;
      else delete target[htmlKey];
    };
    if (shapeId != null) {
      const shape = slide.shapes?.find((item) => String(item.id) === String(shapeId));
      if (shape) apply(shape, "text", "textHtml");
      return;
    }
    if (field === "title") apply(slide, "title", "titleHtml");
    else if (field === "body2") apply(slide, "body2", "body2Html");
    else apply(slide, "body", "bodyHtml");
  }

  _applyCopiedTextFormat(fmt, editable) {
    if (!fmt || typeof document === "undefined" || typeof document.execCommand !== "function") return false;
    editable?.focus?.();
    const selection = typeof window !== "undefined" && typeof window.getSelection === "function" ? window.getSelection() : null;
    if (selection && editable && (selection.rangeCount === 0 || selection.isCollapsed) && typeof document.createRange === "function") {
      try {
        const range = document.createRange();
        range.selectNodeContents(editable);
        selection.removeAllRanges();
        selection.addRange(range);
      } catch {
        /* selection host may be detached */
      }
    }
    const isBold = fmt.fontWeight === "bold" || parseInt(fmt.fontWeight, 10) >= 600;
    const isItalic = fmt.fontStyle === "italic";
    const deco = String(fmt.textDecoration || "");
    const isUnderline = deco.includes("underline");
    if (isBold && !document.queryCommandState("bold")) document.execCommand("bold");
    if (!isBold && document.queryCommandState("bold")) document.execCommand("bold");
    if (isItalic && !document.queryCommandState("italic")) document.execCommand("italic");
    if (!isItalic && document.queryCommandState("italic")) document.execCommand("italic");
    if (isUnderline && !document.queryCommandState("underline")) document.execCommand("underline");
    if (!isUnderline && document.queryCommandState("underline")) document.execCommand("underline");
    if (fmt.color) document.execCommand("foreColor", false, fmt.color);
    if (fmt.backgroundColor && fmt.backgroundColor !== "transparent" && fmt.backgroundColor !== "rgba(0, 0, 0, 0)") {
      document.execCommand("hiliteColor", false, fmt.backgroundColor);
    }
    if (fmt.fontFamily) document.execCommand("fontName", false, fmt.fontFamily);
    const fontSize = String(fmt.fontSize || "").trim();
    if (/^\d+(?:\.\d+)?(?:px|pt|em|rem|%)$/.test(fontSize)) {
      editable.style.fontSize = fontSize;
      editable.querySelectorAll?.("[style]").forEach((node) => {
        if (node.style?.fontSize) node.style.fontSize = fontSize;
      });
    }
    return true;
  }

  applyFormatPainterToTextField(field) {
    if (!this.formatPainter?.text) return false;
    const el = field === "title" ? this.titleEl : field === "body2" ? this.body2El : this.bodyEl;
    return this.applyFormatPainterToTextElement(el, { field });
  }

  applyFormatPainterToTextElement(editable, { field = "body", shapeId = null } = {}) {
    if (!this.formatPainter?.text) return false;
    const before = this._snapshotTextField(field, shapeId);
    const applied = this._applyCopiedTextFormat(this.formatPainter.text, editable);
    if (shapeId != null) this._syncVisibleSpellcheckText();
    else this._syncEditableFieldsFromDom();
    const after = this._snapshotTextField(field, shapeId);
    this.undoStack.push({
      type: "text-format",
      slideIndex: this.currentSlideIndex,
      field,
      shapeId,
      before,
      after
    });
    this.redoStack = [];
    this._syncUndoRedoState();
    this._renderThumbnails?.();
    if (!this.formatPainter.locked) this.cancelFormatPainter();
    return applied || true;
  }

  applyFormatPainterToShape(shape) {
    if (!this.formatPainter || !shape) return false;
    if (!this.formatPainter.shape || !this._shapeFillEligible(shape)) return false;
    const before = { color: shape.color };
    shape.color = this.formatPainter.shape.color;
    this.undoStack.push({
      type: "shape-format",
      slideIndex: this.currentSlideIndex,
      shapeId: shape.id,
      before,
      after: { color: shape.color }
    });
    this.redoStack = [];
    this._syncUndoRedoState();
    this._renderShapesLayer();
    this._renderThumbnails?.();
    if (!this.formatPainter.locked) this.cancelFormatPainter();
    return true;
  }

  applyFormatPainterToSelection(target = this.selectedTarget) {
    if (!this.formatPainter) return false;
    if (target === "title" || target === "body" || target === "body2") {
      return this.applyFormatPainterToTextField(target);
    }
    const slide = this.slides[this.currentSlideIndex];
    const shape = slide?.shapes?.find((item) => String(item.id) === String(target));
    if (shape) return this.applyFormatPainterToShape(shape);
    return false;
  }

  _renderShapesLayer() {
    if (!this.shapesLayer) return;
    this.shapesLayer.innerHTML = "";
    const slide = this.slides[this.currentSlideIndex];
    const shapes = (slide && slide.shapes) || [];

    shapes.forEach((shape) => {
      const el = document.createElement("div");
      const isConnector = shape.type === "connector";
      const isSel = this.selectedShapeIds?.has(String(shape.id)) || String(this.selectedTarget) === String(shape.id);
      el.className = `vno-slide-shape-item ${isConnector ? "is-connector" : ""} ${shape.diagramRole === "node" ? "is-diagram-node" : ""} ${isSel ? "is-selected" : ""}`;
      el.dataset.shapeId = String(shape.id);
      if (shape.diagramGroupId) {
        el.dataset.diagramGroupId = String(shape.diagramGroupId);
        el.setAttribute?.("aria-label", `Sơ đồ SmartArt: ${shape.text || "Mục sơ đồ"}`);
      } else {
        el.setAttribute?.("aria-label", shape.text || (shape.type === "wordart" ? "Chữ nghệ thuật" : "Hình vẽ"));
      }
      // Hiển thị góc xoay đọc được từ file thật (draw:transform rotate()).
      // Đây là hiển thị CHỈ ĐỌC — chưa có tay cầm/thao tác xoay tương tác
      // trên canvas (xem HANDOFF-SLIDES-SHAPE-ROTATION-DISPLAY.md).
      const transformParts = [];
      if (shape.rotation) transformParts.push(`rotate(${shape.rotation}deg)`);
      if (shape.flipH) transformParts.push("scaleX(-1)");
      if (shape.flipV) transformParts.push("scaleY(-1)");
      const rotateStyle = transformParts.length ? ` transform:${transformParts.join(" ")}; transform-origin:center center;` : "";
      el.style.cssText = `position:absolute; left:${shape.x}px; top:${shape.y}px; width:${shape.w}px; height:${shape.h}px; pointer-events:${isConnector ? "none" : "auto"}; cursor:${isConnector ? "default" : "move"};z-index:${isConnector ? 0 : 1};overflow:visible;${rotateStyle}`;
      if (shape.hidden) el.style.display = "none";
      if (!isConnector && this._textStyleEligible(shape) && shape.type !== "textbox") {
        const vAlign = shape.textVAlign || "middle";
        el.style.alignItems = vAlign === "top" ? "flex-start" : vAlign === "bottom" ? "flex-end" : "center";
      }
      if (shape.action || shape.href) {
        el.dataset.vnoAction = typeof shape.action === "object" ? JSON.stringify(shape.action) : String(shape.action || shape.href);
      }

      if (!isConnector) {
        el.tabIndex = 0;
        el.setAttribute?.("role", "button");
        el.addEventListener("pointerdown", () => {
          this._pointerFocusingShape = true;
          setTimeout(() => { this._pointerFocusingShape = false; }, 120);
        });
        el.addEventListener("focus", () => {
          if (this._pointerFocusingShape) return;
          if (!this.selectedShapeIds?.has(String(shape.id))) {
            this.setSelectedTarget(shape.id);
          }
        });
        el.addEventListener("contextmenu", (event) => {
          event.preventDefault();
          this._openShapeContextMenu(shape.id, event.clientX || 0, event.clientY || 0);
        });
        el.addEventListener("keydown", (event) => {
          if (event.defaultPrevented) return;
          if (event.key === "Delete" || event.key === "Backspace") {
            event.preventDefault();
            event.stopPropagation();
            this.deleteSelectedShapes();
          } else if ((event.ctrlKey || event.metaKey) && (event.key === "d" || event.key === "D")) {
            event.preventDefault();
            event.stopPropagation();
            this.duplicateSelectedShapes();
          } else if (event.key === "ContextMenu" || (event.shiftKey && event.key === "F10")) {
            event.preventDefault();
            event.stopPropagation();
            const rect = el.getBoundingClientRect?.() || { left: 100, top: 100 };
            this._openShapeContextMenu(shape.id, (rect.left || 0) + 24, (rect.top || 0) + 24);
          }
        });
      }

      if (isConnector) {
        this._renderDiagramConnectorElement(el, shape);
      } else if (shape.type === "ink" || shape.type === "path") {
        el.classList.add("is-ink");
        el.style.backgroundColor = "transparent";
        el.style.background = "transparent";
        el.style.border = "none";
        el.style.boxShadow = "none";
        el.style.overflow = "visible";
        const stroke = shape.stroke || shape.color || "#DC2626";
        const strokeWidth = shape.strokeWidth || 3;
        const viewBox = shape.viewBox || `0 0 ${shape.w} ${shape.h}`;
        el.innerHTML = `<svg viewBox="${this._escapeShapeText(viewBox)}" width="100%" height="100%" overflow="visible" style="pointer-events:none;"><path d="${this._escapeShapeText(shape.d || "")}" stroke="${this._escapeShapeText(stroke)}" stroke-width="${strokeWidth}" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>`;
      } else if (shape.type === "image" && shape.src) {
        const img = document.createElement("img");
        img.src = shape.src;
        const cropInfo = this._computeImageCropStyles(shape);
        if (cropInfo) {
          img.style.cssText = cropInfo.cssText;
        } else {
          img.style.cssText = "width:100%;height:100%;object-fit:cover;pointer-events:none;";
        }
        el.style.overflow = "hidden";
        el.style.boxShadow = "none";
        el.appendChild(img);
      } else if (shape.type === "video" && shape.src) {
        const video = document.createElement("video");
        video.src = shape.src;
        video.controls = true;
        video.style.cssText = "width:100%;height:100%;box-shadow:0 2px 8px rgba(0,0,0,0.15);";
        el.appendChild(video);
      } else if (shape.type === "audio" && shape.src) {
        const audio = document.createElement("audio");
        audio.src = shape.src;
        audio.controls = true;
        audio.style.cssText = "width:100%;height:100%;";
        el.appendChild(audio);
      } else if (shape.type === "chart") {
        el.classList.add("is-chart");
        el.style.backgroundColor = "#ffffff";
        el.style.opacity = "1";
        el.style.overflow = "hidden";
        el.innerHTML = this._renderChartSvg(shape);
        el.tabIndex = 0;
        el.setAttribute?.("aria-label", `Biểu đồ: ${shape.title || "Biểu đồ dữ liệu"}. Nhấn Enter để sửa dữ liệu.`);
        el.addEventListener("dblclick", (event) => { event.stopPropagation(); this.editChart(shape.id); });
        el.addEventListener("keydown", (event) => {
          if (event.key === "Enter") { event.preventDefault(); event.stopPropagation(); this.editChart(shape.id); }
          else if (event.key === "Delete" || event.key === "Backspace") { event.preventDefault(); event.stopPropagation(); this.deleteSelectedShapes(); }
        });
      } else if (shape.type === "wordart") {
        el.classList.add("is-wordart");
        el.style.backgroundColor = "transparent";
        el.style.opacity = "1";
        el.style.overflow = "visible";
        const textEl = document.createElement("div");
        textEl.className = "vno-wordart-text";
        textEl.dataset.shapeTextId = String(shape.id);
        textEl.dataset.vnoWordart = "true";
        if (shape.presetId) textEl.dataset.vnoWordartPreset = String(shape.presetId);
        textEl.textContent = shape.text || "";
        textEl.contentEditable = "false";
        textEl.setAttribute?.("role", "textbox");
        textEl.setAttribute?.("aria-label", shape.text || "WordArt");
        applyWordArtCss(textEl, shape);
const startEditing = (initialText) => {
            if (textEl.contentEditable !== "true") textEl.dataset.originalText = shape.text || "";
            textEl.contentEditable = "true";
            textEl.dataset.vnoNativeClipboard = "true";
            if (initialText !== undefined) textEl.textContent = initialText;
            textEl.focus();
          if (initialText !== undefined) {
            const selection = window.getSelection();
            const range = document.createRange();
            range.selectNodeContents(textEl);
            range.collapse(false);
            selection.removeAllRanges();
            selection.addRange(range);
          }
        };
        textEl.addEventListener("input", () => this.updateShapeText(shape.id, textEl.textContent));
        new InputNormalizer({ target: textEl, onWordCommit: this._shapeTextCommitter(shape.id, textEl, false) }).attach(textEl);
        textEl.addEventListener("blur", () => {
          textEl.contentEditable = "false";
          const before = textEl.dataset.originalText ?? "";
          const after = shape.text || "";
          if (before !== after) {
            this.undoStack.push({ type: "shape-text-edit", slideIndex: this.currentSlideIndex, shapeId: shape.id, before, after });
            this.redoStack = [];
            this._syncUndoRedoState();
          }
        });
        textEl.addEventListener("keydown", (event) => {
          if (event.key === "Escape") {
            event.preventDefault();
            textEl.blur();
            el.focus?.();
          } else if (event.key === "Tab") {
            event.preventDefault();
            event.stopPropagation();
            if (event.shiftKey) {
              document.execCommand("outdent", false, null);
            } else {
              document.execCommand("indent", false, null);
            }
          }
          event.stopPropagation();
        });
        el.addEventListener("dblclick", (event) => { event.stopPropagation(); startEditing(); });
        el.tabIndex = 0;
        el.addEventListener("keydown", (event) => {
          if (event.key === "Enter" || event.key === "F2") {
            event.preventDefault();
            event.stopPropagation();
            startEditing();
            return;
          }
          if (event.key === "Delete" || event.key === "Backspace") {
            event.preventDefault();
            event.stopPropagation();
            this.deleteSelectedShapes();
            return;
          }
          if ((event.ctrlKey || event.metaKey) && (event.key === "d" || event.key === "D")) {
            event.preventDefault();
            event.stopPropagation();
            this.duplicateSelectedShapes();
            return;
          }
          if (!event.ctrlKey && !event.metaKey && !event.altKey && event.key.length === 1 && event.key !== " ") {
            event.preventDefault(); event.stopPropagation(); startEditing(event.key);
            this.updateShapeText(shape.id, event.key);
          }
        });
        el.appendChild(textEl);
      } else if (shape.type === "table") {
        el.style.backgroundColor = "#ffffff";
        el.style.opacity = "1";
        el.style.borderRadius = "2px";
        el.classList.add("vno-slide-table-shape");
        const table = document.createElement("table");
        table.className = "vno-slide-table";
        table.style.cssText = "width:100%;height:100%;border-collapse:collapse;background:#fff;table-layout:fixed;";
        const tableModel = tableState(shape);
        const tableMap = mergeMap(tableModel);
        if (tableModel.colWidths) {
          const group = document.createElement("colgroup");
          tableModel.colWidths.forEach((width) => { const col = document.createElement("col"); col.style.width = `${width}px`; group.appendChild(col); });
          table.appendChild(group);
        }
        tableModel.cells.forEach((row, r) => {
          const tr = document.createElement("tr");
          if (tableModel.rowHeights) tr.style.height = `${tableModel.rowHeights[r]}px`;
          (row || []).forEach((cell, c) => {
            const spanInfo = tableMap[r][c];
            if (spanInfo.covered) return; // ô bị gộp vào ô khác: không vẽ
            const td = document.createElement(r === 0 ? "th" : "td");
            if (spanInfo.rs > 1) td.rowSpan = spanInfo.rs;
            if (spanInfo.cs > 1) td.colSpan = spanInfo.cs;
            td.dataset.tableRow = String(r);
            td.dataset.tableCol = String(c);
            td.contentEditable = "true";
            td.dataset.vnoNativeClipboard = "true";
            if (this._htmlLooksFormatted(cell)) td.innerHTML = cell;
            else td.textContent = cell || "";
            const tOptions = tableOptions(shape);
            const emphasised = (tOptions.headerRow && r === 0) || (tOptions.totalRow && r === tableModel.rows - 1) || (tOptions.firstCol && c === 0) || (tOptions.lastCol && c === tableModel.cols - 1);
            const cellFill = effectiveCellFill(shape, r, c) || "#fff";
            const edgeCss = (side) => {
              const edge = effectiveEdge(shape, r, c, side);
              return edge ? `${Math.max(1, Math.round(edge.widthPt / 0.75 * 100) / 100)}px solid ${edge.color}` : "none";
            };
            td.style.cssText = `border-top:${edgeCss("top")};border-right:${edgeCss("right")};border-bottom:${edgeCss("bottom")};border-left:${edgeCss("left")};padding:6px 8px;font-size:13px;background:${cellFill};font-weight:${emphasised ? "700" : "400"};vertical-align:${shape.cellValign?.[r]?.[c] || "top"};`;
            td.addEventListener("mousedown", (event) => {
              event.stopPropagation();
              if (event.shiftKey && this._tableCursor && String(this._tableCursor.shapeId) === String(shape.id)) {
                event.preventDefault(); // Shift+nhấp: chọn dải ô để gộp
                this._extendTableSelection(shape, r, c, el);
              }
            });
            td.addEventListener("focus", () => this._onTableCellFocus(shape, r, c, el));
            td.addEventListener("input", () => {
              if (!shape.cells[r]) shape.cells[r] = [];
              const html = this._captureEditableHtml(td);
              shape.cells[r][c] = this._htmlLooksFormatted(html) ? html : (td.textContent || "");
            });
            tr.appendChild(td);
          });
          table.appendChild(tr);
        });
        el.appendChild(table);
      } else if (shape.type === "textbox") {
        el.classList.add("is-textbox");
        const hasBg = shape.color && shape.color !== "transparent" && shape.color !== "none";
        el.style.backgroundColor = hasBg ? shape.color : "transparent";
        el.style.background = hasBg ? shape.color : "transparent";
        el.style.opacity = "1";
        el.style.borderRadius = "0";
        el.style.overflow = "visible";
        el.style.boxShadow = "none";
        el.style.display = "flex";
        el.style.flexDirection = "column";
        el.style.alignItems = "flex-start";
        const vAlign = shape.textVAlign || "top";
        el.style.justifyContent = vAlign === "top" ? "flex-start" : vAlign === "bottom" ? "flex-end" : "center";
        if (shape.paddingLeft != null || shape.paddingTop != null || shape.paddingRight != null || shape.paddingBottom != null) {
          const pt = shape.paddingTop ?? 0;
          const pr = shape.paddingRight ?? 0;
          const pb = shape.paddingBottom ?? 0;
          const pl = shape.paddingLeft ?? 0;
          el.style.padding = `${pt}px ${pr}px ${pb}px ${pl}px`;
          el.style.boxSizing = "border-box";
        }
        const textEl = document.createElement("div");
        textEl.className = "vno-shape-textbox-text is-textbox-text";
        textEl.dataset.shapeTextId = String(shape.id);
        textEl.style.width = "100%";
        textEl.style.boxSizing = "border-box";
        textEl.style.wordBreak = "normal";
        textEl.style.overflowWrap = "break-word";
        textEl.style.lineHeight = "1.15";
        textEl.style.cursor = "text";
        textEl.style.flexShrink = shape.autofit ? "1" : "0";
        textEl.style.overflow = "visible";
        if (shape.textDirection) textEl.style.cssText += ";" + this._textDirectionCss(shape.textDirection);
        if (Number(shape.textColumns) > 1) {
          textEl.style.columnCount = String(Math.min(8, Math.trunc(Number(shape.textColumns))));
          textEl.style.columnGap = `${Number.isFinite(Number(shape.columnSpacing)) ? Number(shape.columnSpacing) : 18}px`;
          textEl.style.columnFill = "balance";
        }
        if (shape.textHtml && this._htmlLooksFormatted(shape.textHtml)) textEl.innerHTML = shape.textHtml;
        else textEl.textContent = shape.text || "";
        textEl.contentEditable = "false";
        textEl.setAttribute?.("role", "textbox");
        textEl.setAttribute?.("aria-label", shape.text || "Hộp văn bản");
        const startEditing = (initialText) => {
          if (textEl.contentEditable !== "true") textEl.dataset.originalText = shape.text || "";
          textEl.contentEditable = "true";
          textEl.dataset.vnoNativeClipboard = "true";
          this._bindEditablePaste(textEl);
          if (initialText !== undefined) textEl.textContent = initialText;
          textEl.focus();
          if (initialText !== undefined) {
            const selection = window.getSelection();
            const range = document.createRange();
            range.selectNodeContents(textEl);
            range.collapse(false);
            selection.removeAllRanges();
            selection.addRange(range);
          }
        };
        textEl.addEventListener("input", () => this.updateShapeText(shape.id, textEl.innerText || textEl.textContent, this._captureEditableHtml(textEl)));
        new InputNormalizer({ target: textEl, onWordCommit: this._shapeTextCommitter(shape.id, textEl) }).attach(textEl);
        textEl.addEventListener("blur", () => {
          textEl.contentEditable = "false";
          const before = textEl.dataset.originalText ?? "";
          const after = shape.text || "";
          if (before !== after) {
            this.undoStack.push({ type: "shape-text-edit", slideIndex: this.currentSlideIndex, shapeId: shape.id, before, after });
            this.redoStack = [];
            this._syncUndoRedoState();
          }
        });
        el._vnoStartTextEditing = startEditing;
        textEl.addEventListener("keydown", (event) => {
          // Hộp văn bản như PowerPoint: Enter xuống đoạn mới (cần cho gạch đầu dòng / đánh số
          // nhiều mục); chỉ Esc mới thoát chế độ sửa chữ.
          if (event.key === "Escape") {
            event.preventDefault();
            textEl.blur();
            el.focus?.();
          } else if (event.key === "Tab") {
            event.preventDefault();
            event.stopPropagation();
            if (event.shiftKey) {
              document.execCommand("outdent", false, null);
            } else {
              document.execCommand("indent", false, null);
            }
          }
          event.stopPropagation();
        });
        el.addEventListener("dblclick", (event) => { event.stopPropagation(); startEditing(); });
        el.tabIndex = 0;
        el.addEventListener("keydown", (event) => {
          if (event.key === "Enter" || event.key === "F2") {
            event.preventDefault();
            event.stopPropagation();
            startEditing();
            return;
          }
          if (event.key === "Delete" || event.key === "Backspace") {
            event.preventDefault();
            event.stopPropagation();
            this.deleteSelectedShapes();
            return;
          }
          if ((event.ctrlKey || event.metaKey) && (event.key === "d" || event.key === "D")) {
            event.preventDefault();
            event.stopPropagation();
            this.duplicateSelectedShapes();
            return;
          }
          if (!event.ctrlKey && !event.metaKey && !event.altKey && event.key.length === 1 && event.key !== " ") {
            event.preventDefault(); event.stopPropagation(); startEditing(event.key);
            this.updateShapeText(shape.id, event.key);
          }
        });
        el.appendChild(textEl);
      } else {
        const preset = this._presetForShape(shape);
        if (preset?.path) {
          // Hình dựng sẵn: vẽ bằng SVG, phần tử không có nền/viền CSS (tránh khung chữ nhật bao quanh).
          el.style.backgroundColor = "transparent";
          el.style.border = "none";
          renderPresetGeometry(el, shape, preset);
        } else {
          el.style.backgroundColor = shape.fill || shape.color || "#3b82f6";
          if (shape.stroke || shape.strokeColor) {
            const sw = shape.strokeWidth || 1;
            const sc = shape.stroke || shape.strokeColor;
            const dashName = String(shape.strokeDash || "");
            const borderStyle = (shape.strokeDash || shape.strokeKind === "dash") ? (/^Dot$/i.test(dashName) ? "dotted" : "dashed") : "solid";
            el.style.border = `${sw}px ${borderStyle} ${sc}`;
            el.style.boxSizing = "border-box";
          } else {
            el.style.border = "none";
          }
        }
        if (shape.shadow) {
          const shadow = typeof shape.shadow === "object" ? shape.shadow : {};
          const toPx = (raw, fallback) => {
            const m = String(raw ?? "").match(/^(-?[\d.]+)\s*(cm|mm|pt|px)?$/i);
            if (!m) return fallback;
            const unit = (m[2] || "cm").toLowerCase();
            return Number(m[1]) * (unit === "cm" ? 37.8 : unit === "mm" ? 3.78 : unit === "pt" ? 1.333 : 1);
          };
          const ox = Math.round(toPx(shadow.offsetX, 4));
          const oy = Math.round(toPx(shadow.offsetY, 4));
          if (preset?.path) el.style.filter = `drop-shadow(${ox}px ${oy}px 4px rgba(0,0,0,0.35))`;
          else el.style.boxShadow = `${ox}px ${oy}px 8px rgba(0,0,0,0.35)`;
        }
        const isDiagramNode = !!(shape.diagramGroupId || shape.diagramRole === "node");
        el.style.opacity = isDiagramNode ? "0.85" : (shape.opacity != null ? String(shape.opacity) : "1");
        el.style.borderRadius = shape.type === "ellipse" ? "50%" : (isDiagramNode ? "6px" : (preset?.css?.borderRadius || "0"));
        if (shape.paddingLeft != null || shape.paddingTop != null || shape.paddingRight != null || shape.paddingBottom != null) {
          const pt = shape.paddingTop ?? 0;
          const pr = shape.paddingRight ?? 0;
          const pb = shape.paddingBottom ?? 0;
          const pl = shape.paddingLeft ?? 0;
          el.style.padding = `${pt}px ${pr}px ${pb}px ${pl}px`;
          el.style.boxSizing = "border-box";
        }
        if (shape.text !== undefined) {
          const textEl = document.createElement("div");
          textEl.className = isDiagramNode ? "vno-diagram-node-text" : "vno-shape-text";
          textEl.dataset.shapeTextId = String(shape.id);
          textEl.style.cssText = this._textDirectionCss(shape.textDirection);
          if (!isDiagramNode && Number(shape.textColumns) > 1) {
            textEl.style.columnCount = String(Math.min(8, Math.trunc(Number(shape.textColumns))));
            textEl.style.columnGap = `${Number.isFinite(Number(shape.columnSpacing)) ? Number(shape.columnSpacing) : 18}px`;
          }
          if (shape.paddingLeft != null || shape.paddingTop != null || shape.paddingRight != null || shape.paddingBottom != null) {
            textEl.style.padding = "0";
          }
          if (shape.fontWeight) {
            textEl.style.fontWeight = shape.fontWeight;
          } else if (!isDiagramNode) {
            textEl.style.fontWeight = "normal";
          }
          if (shape.fontSize) {
            textEl.style.fontSize = typeof shape.fontSize === "number" ? `${shape.fontSize}px` : shape.fontSize;
          }
          if (shape.textAlign) {
            textEl.style.textAlign = shape.textAlign;
          } else if (!isDiagramNode && shape.textHtml && shape.textHtml.includes("text-align:left")) {
            textEl.style.textAlign = "left";
          }
          if (shape.fontColor || shape.textColor) {
            textEl.style.color = shape.fontColor || shape.textColor;
          }
          if (shape.textHtml && this._htmlLooksFormatted(shape.textHtml)) textEl.innerHTML = shape.textHtml;
          else textEl.textContent = shape.text || "";
          textEl.contentEditable = "false";
          textEl.setAttribute?.("role", "textbox");
          textEl.setAttribute?.("aria-label", shape.text || t("slidesDialogs.diagramItem", { number: 1 }));
const startEditing = (initialText) => {
          if (textEl.contentEditable !== "true") textEl.dataset.originalText = shape.text || "";
          textEl.contentEditable = "true";
          textEl.dataset.vnoNativeClipboard = "true";
          if (initialText !== undefined) textEl.textContent = initialText;
          textEl.focus();
            if (initialText !== undefined) {
              // Replacing textContent after focus resets the caret to the start in Chromium.
              // Put it after the seed character so click-then-type preserves keyboard order.
              const selection = window.getSelection();
              const range = document.createRange();
              range.selectNodeContents(textEl);
              range.collapse(false);
              selection.removeAllRanges();
              selection.addRange(range);
            }
          };
          textEl.addEventListener("input", () => this.updateShapeText(shape.id, textEl.innerText || textEl.textContent, this._captureEditableHtml(textEl)));
          new InputNormalizer({ target: textEl, onWordCommit: this._shapeTextCommitter(shape.id, textEl) }).attach(textEl);
          textEl.addEventListener("blur", () => {
            textEl.contentEditable = "false";
            const before = textEl.dataset.originalText ?? "";
            const after = shape.text || "";
            if (before !== after) {
              this.undoStack.push({ type: "shape-text-edit", slideIndex: this.currentSlideIndex, shapeId: shape.id, before, after });
              this.redoStack = [];
              this._syncUndoRedoState();
            }
          });
          textEl.addEventListener("keydown", (event) => {
            if (event.key === "Escape") {
              event.preventDefault();
              textEl.blur();
              el.focus?.();
            } else if (event.key === "Tab") {
              event.preventDefault();
              event.stopPropagation();
              if (event.shiftKey) {
                document.execCommand("outdent", false, null);
              } else {
                document.execCommand("indent", false, null);
              }
            }
            event.stopPropagation();
          });
          el.addEventListener("dblclick", (event) => { event.stopPropagation(); startEditing(); });
          el.tabIndex = 0;
          el.addEventListener("keydown", (event) => {
            if (shape.diagramGroupId && (event.key === "Enter" || event.key === " ")) {
              event.preventDefault();
              event.stopPropagation();
              this.selectDiagramGroup(shape.diagramGroupId, shape.id);
              return;
            }
            if (!shape.diagramGroupId && (event.key === "Enter" || event.key === "F2")) {
              event.preventDefault();
              event.stopPropagation();
              startEditing();
              return;
            }
            if (event.key === "Delete" || event.key === "Backspace") {
              event.preventDefault();
              event.stopPropagation();
              this.deleteSelectedShapes();
              return;
            }
            if ((event.ctrlKey || event.metaKey) && (event.key === "d" || event.key === "D")) {
              event.preventDefault();
              event.stopPropagation();
              this.duplicateSelectedShapes();
              return;
            }
            if (!event.ctrlKey && !event.metaKey && !event.altKey && event.key.length === 1 && event.key !== " ") {
              event.preventDefault(); event.stopPropagation(); startEditing(event.key);
              this.updateShapeText(shape.id, event.key);
            }
          });
          el.appendChild(textEl);
        }
      }

      if (shape.animation && shape.animation.type && shape.animation.type !== "none") {
        const badge = document.createElement("span");
        badge.className = "vno-anim-badge";
        badge.textContent = `★ ${shape.animation.type}`;
        badge.title = `Hiệu ứng: ${shape.animation.type} (${shape.animation.duration}ms)`;
        el.appendChild(badge);
      }

      el.addEventListener("click", (e) => {
        e.stopPropagation();
        if (!isConnector) this.selectShapeFromUserClick(shape, e);
        el.focus?.();
      });

      if (!isConnector) this._attachShapeDrag(el, shape);

      this.shapesLayer.appendChild(el);
    });

    this._updateSelectionUi();
    this._renderThumbnails();
    this._refreshSpellcheckRoots();
  }

  _ensureShapeSelectionHandles(el, shape) {
    if (!el || shape.type === "connector") return;
    let delBtn = el.querySelector(".vno-shape-delete-btn");
    if (!delBtn) {
      delBtn = document.createElement("button");
      delBtn.type = "button";
      delBtn.className = "vno-shape-delete-btn";
      delBtn.title = "Xóa đối tượng này";
      delBtn.textContent = "×";
      delBtn.addEventListener("click", (e) => {
        e.stopPropagation();
        this.deleteShape(shape.id);
      });
      el.appendChild(delBtn);
    }
    delBtn.style.transform = shape.rotation ? `rotate(${-shape.rotation}deg)` : "";

    const existingHandles = el.querySelectorAll(".vno-shape-resize-handle");
    if (existingHandles.length === 0) {
      const handles = ["nw", "n", "ne", "e", "se", "s", "sw", "w"];
      handles.forEach(dir => {
        const h = document.createElement("div");
        h.className = `vno-shape-resize-handle vno-handle-${dir}`;
        h.dataset.handleDir = dir;
        h.style.cursor = cursorForHandle(dir, shape.rotation);
        this._attachResizeHandle(h, el, shape, dir);
        el.appendChild(h);
      });
    } else {
      existingHandles.forEach(h => {
        const dir = h.dataset.handleDir;
        if (dir) h.style.cursor = cursorForHandle(dir, shape.rotation);
      });
    }

    if (!el.querySelector(".vno-shape-rotate-handle")) {
      const stem = document.createElement("div");
      stem.className = "vno-shape-rotate-stem";
      el.appendChild(stem);

      const rotateHandle = document.createElement("div");
      rotateHandle.className = "vno-shape-rotate-handle";
      rotateHandle.title = "Xoay đối tượng (kéo để xoay, giữ Shift để xoay từng 15°)";
      rotateHandle.setAttribute("role", "button");
      rotateHandle.setAttribute("aria-label", "Tay cầm xoay đối tượng");
      this._attachRotateHandle(rotateHandle, el, shape);
      el.appendChild(rotateHandle);
    }
  }

  _removeShapeSelectionHandles(el) {
    if (!el) return;
    const delBtn = el.querySelector(".vno-shape-delete-btn");
    if (delBtn) delBtn.remove();
    el.querySelectorAll(".vno-shape-resize-handle").forEach(h => h.remove());
    el.querySelectorAll(".vno-shape-rotate-handle").forEach(h => h.remove());
    el.querySelectorAll(".vno-shape-rotate-stem").forEach(h => h.remove());
    el.querySelectorAll(".vno-shape-rotate-tooltip").forEach(h => h.remove());
  }

  /**
   * Tỉ lệ màn hình / toạ độ trang chiếu (thu phóng Chế độ xem dùng transform: scale()).
   * Kéo chuột N px trên màn hình phải dời hình N / tỉ lệ px trên trang — như PowerPoint,
   * hình luôn bám đúng con trỏ ở mọi mức thu phóng.
   */
  _pointerScale() {
    const el = this.canvasEl;
    const rectW = el?.getBoundingClientRect?.()?.width;
    const layoutW = el?.offsetWidth || this.slideSize?.width;
    const scale = rectW && layoutW ? rectW / layoutW : (this.zoomLevel || 1);
    return Number.isFinite(scale) && scale > 0.05 ? scale : 1;
  }

  _getObjectGroupShapes(groupId) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide || !groupId) return [];
    const groups = Array.isArray(slide.groups) ? slide.groups : [];
    let rootId = groupId;
    while (groups.find(group => group.id === rootId)?.parentId) {
      rootId = groups.find(group => group.id === rootId).parentId;
    }
    const ids = new Set([rootId]);
    let expanded = true;
    while (expanded) {
      expanded = false;
      for (const group of groups) {
        if (ids.has(group.parentId) && !ids.has(group.id)) {
          ids.add(group.id);
          expanded = true;
        }
      }
    }
    return (slide.shapes || []).filter(shape => ids.has(shape.groupId) && shape.type !== "connector");
  }

  _applyObjectGroupGeometry(entries, geometryKey) {
    for (const entry of entries) {
      const shape = this.slides[entry.slideIndex]?.shapes?.find(item => String(item.id) === String(entry.shapeId));
      if (!shape) continue;
      Object.assign(shape, entry[geometryKey]);
      const el = this.shapesLayer?.querySelector(`[data-shape-id="${shape.id}"]`);
      if (el) {
        el.style.left = `${shape.x}px`;
        el.style.top = `${shape.y}px`;
        el.style.width = `${shape.w}px`;
        el.style.height = `${shape.h}px`;
        el.style.transform = this._shapeTransformCss(shape);
      }
    }
  }

  _attachGroupResize(handleEl, shape, dir, event) {
    const slideIndex = this.currentSlideIndex;
    const members = this._getObjectGroupShapes(shape.groupId);
    if (members.length < 2) return false;
    const original = members.map(item => ({ shapeId: item.id, x: item.x, y: item.y, w: item.w, h: item.h, rotation: item.rotation }));
    const left = Math.min(...original.map(item => item.x));
    const top = Math.min(...original.map(item => item.y));
    const right = Math.max(...original.map(item => item.x + item.w));
    const bottom = Math.max(...original.map(item => item.y + item.h));
    const bounds = { x: left, y: top, w: right - left, h: bottom - top };
    const startX = event.clientX;
    const startY = event.clientY;
    const pointerScale = this._pointerScale();
    let changed = false;
    const move = moveEvent => {
      const dx = (moveEvent.clientX - startX) / pointerScale;
      const dy = (moveEvent.clientY - startY) / pointerScale;
      if (Math.abs(dx) + Math.abs(dy) < 2 && !changed) return;
      changed = true;
      const newW = Math.max(20, bounds.w + (dir.includes("e") ? dx : dir.includes("w") ? -dx : 0));
      const newH = Math.max(20, bounds.h + (dir.includes("s") ? dy : dir.includes("n") ? -dy : 0));
      const sx = newW / Math.max(bounds.w, 1);
      const sy = newH / Math.max(bounds.h, 1);
      const x0 = dir.includes("w") ? right - newW : left;
      const y0 = dir.includes("n") ? bottom - newH : top;
      for (const item of original) {
        const target = this.slides[slideIndex].shapes.find(candidate => String(candidate.id) === String(item.shapeId));
        if (!target) continue;
        target.x = x0 + (item.x - left) * sx;
        target.y = y0 + (item.y - top) * sy;
        target.w = Math.max(8, item.w * sx);
        target.h = Math.max(8, item.h * sy);
        const el = this.shapesLayer?.querySelector(`[data-shape-id="${target.id}"]`);
        if (el) {
          el.style.left = `${target.x}px`; el.style.top = `${target.y}px`;
          el.style.width = `${target.w}px`; el.style.height = `${target.h}px`;
        }
      }
    };
    const up = () => {
      document.removeEventListener("pointermove", move);
      document.removeEventListener("pointerup", up);
      if (!changed) return;
      const after = members.map(item => ({ ...item }));
      this.undoStack.push({ type: "shapes-transform", slideIndex, entries: original.map((item, index) => ({ shapeId: item.shapeId, before: item, after: { x: after[index].x, y: after[index].y, w: after[index].w, h: after[index].h, rotation: after[index].rotation } })) });
      this.redoStack = [];
      this._syncUndoRedoState();
      this._renderThumbnails();
    };
    document.addEventListener("pointermove", move);
    document.addEventListener("pointerup", up);
    return true;
  }

  _attachGroupRotate(handleEl, shape, event, shapeEl) {
    const slideIndex = this.currentSlideIndex;
    const members = this._getObjectGroupShapes(shape.groupId);
    if (members.length < 2) return false;
    const original = members.map(item => ({ shapeId: item.id, x: item.x, y: item.y, w: item.w, h: item.h, rotation: item.rotation }));
    const left = Math.min(...original.map(item => item.x));
    const top = Math.min(...original.map(item => item.y));
    const right = Math.max(...original.map(item => item.x + item.w));
    const bottom = Math.max(...original.map(item => item.y + item.h));
    const centerX = left + (right - left) / 2;
    const centerY = top + (bottom - top) / 2;
    const rect = this.canvasEl?.getBoundingClientRect?.() || { left: 0, top: 0 };
    const scale = this._pointerScale();
    const angleAt = e => Math.atan2((e.clientY - rect.top) / scale - centerY, (e.clientX - rect.left) / scale - centerX);
    const startAngle = angleAt(event);
    let changed = false;
    const move = moveEvent => {
      let delta = (angleAt(moveEvent) - startAngle) * 180 / Math.PI;
      // atan2 wraps at +/-PI; keep the group on the shortest rotation path
      // when the pointer crosses that boundary.
      delta = ((delta + 180) % 360 + 360) % 360 - 180;
      if (moveEvent.shiftKey) delta = Math.round(delta / 15) * 15;
      delta = Math.round(delta);
      changed = changed || Math.abs(delta) > 0;
      const radians = delta * Math.PI / 180;
      for (const item of original) {
        const target = this.slides[slideIndex].shapes.find(candidate => String(candidate.id) === String(item.shapeId));
        if (!target) continue;
        const cx = item.x + item.w / 2 - centerX;
        const cy = item.y + item.h / 2 - centerY;
        const nextCx = centerX + cx * Math.cos(radians) - cy * Math.sin(radians);
        const nextCy = centerY + cx * Math.sin(radians) + cy * Math.cos(radians);
        target.x = nextCx - item.w / 2;
        target.y = nextCy - item.h / 2;
        const nextRotation = ((item.rotation || 0) + delta) % 360;
        if (nextRotation) target.rotation = nextRotation; else delete target.rotation;
        const el = this.shapesLayer?.querySelector(`[data-shape-id="${target.id}"]`);
        if (el) {
          el.style.left = `${target.x}px`; el.style.top = `${target.y}px`;
          el.style.transform = this._shapeTransformCss(target);
        }
      }
    };
    const up = () => {
      document.removeEventListener("pointermove", move);
      document.removeEventListener("pointerup", up);
      if (!changed) return;
      const after = members.map(item => ({ ...item }));
      this.undoStack.push({ type: "shapes-transform", slideIndex, entries: original.map((item, index) => ({ shapeId: item.shapeId, before: item, after: { x: after[index].x, y: after[index].y, w: after[index].w, h: after[index].h, rotation: after[index].rotation } })) });
      this.redoStack = [];
      this._syncUndoRedoState();
      this._renderThumbnails();
      shapeEl?.classList?.remove("is-rotating");
      handleEl?.classList?.remove("is-rotating");
    };
    shapeEl?.classList?.add("is-rotating");
    handleEl?.classList?.add("is-rotating");
    document.addEventListener("pointermove", move);
    document.addEventListener("pointerup", up);
    return true;
  }

  _attachResizeHandle(handleEl, shapeEl, shape, dir) {
    handleEl.addEventListener("pointerdown", (event) => {
      event.stopPropagation();
      event.preventDefault();
      if (shape.groupId && this._attachGroupResize(handleEl, shape, dir, event)) return;
      if (this._cropMode && shape.type === "image" && String(this._cropModeShapeId) === String(shape.id) && !shape.rotation) {
        this._beginCropDrag(shapeEl, shape, dir, event);
        return;
      }

      const startClientX = event.clientX;
      const startClientY = event.clientY;
      const origX = shape.x;
      const origY = shape.y;
      const origW = shape.w;
      const origH = shape.h;
      const aspect = (origW && origH) ? origW / origH : 1;
      const pointerScale = this._pointerScale();
      let resized = false;

      const move = (moveEvent) => {
        const dx = (moveEvent.clientX - startClientX) / pointerScale;
        const dy = (moveEvent.clientY - startClientY) / pointerScale;
        if (!resized && Math.abs(dx) + Math.abs(dy) < 2) return;
        resized = true;

        // Bước 1: Chiếu delta chuột (màn hình) về hệ trục CỤC BỘ của hình
        const theta = (shape.rotation || 0) * Math.PI / 180;
        const cosT = Math.cos(theta), sinT = Math.sin(theta);
        const localDx = dx * cosT + dy * sinT;
        const localDy = -dx * sinT + dy * cosT;

        // Bước 2: Dùng localDx/localDy thay cho dx/dy trong toàn bộ logic tính newW/newH
        let newW = origW;
        let newH = origH;

        const isCorner = ["nw", "ne", "se", "sw"].includes(dir);
        const keepAspect = isCorner && (shape.type === "image" || moveEvent.shiftKey);

        if (dir.includes("e")) {
          newW = Math.max(20, origW + localDx);
        }
        if (dir.includes("s")) {
          newH = Math.max(20, origH + localDy);
        }
        if (dir.includes("w")) {
          newW = Math.max(20, origW - localDx);
        }
        if (dir.includes("n")) {
          newH = Math.max(20, origH - localDy);
        }

        if (keepAspect) {
          if (dir === "se" || dir === "nw" || dir === "ne" || dir === "sw") {
            newH = Math.max(20, Math.round(newW / aspect));
          }
        }

        // Bước 3: Giữ ĐÚNG góc neo (anchor corner) cố định trên MÀN HÌNH sau khi xoay lại
        const oldCenterX = origX + origW / 2;
        const oldCenterY = origY + origH / 2;

        const anchorOffsetMap = {
          nw: [1, 1], n: [0, 1], ne: [-1, 1], e: [-1, 0],
          se: [-1, -1], s: [0, -1], sw: [1, -1], w: [1, 0]
        };
        const [ox, oy] = anchorOffsetMap[dir] || [0, 0];
        const anchorLocalX = oldCenterX + ox * (origW / 2);
        const anchorLocalY = oldCenterY + oy * (origH / 2);

        const anchorOffsetX = anchorLocalX - oldCenterX;
        const anchorOffsetY = anchorLocalY - oldCenterY;
        const anchorScreenX = oldCenterX + (anchorOffsetX * cosT - anchorOffsetY * sinT);
        const anchorScreenY = oldCenterY + (anchorOffsetX * sinT + anchorOffsetY * cosT);

        const newAnchorOffsetX = ox * (newW / 2);
        const newAnchorOffsetY = oy * (newH / 2);
        const newCenterX = anchorScreenX - (newAnchorOffsetX * cosT - newAnchorOffsetY * sinT);
        const newCenterY = anchorScreenY - (newAnchorOffsetX * sinT + newAnchorOffsetY * cosT);

        let newX = newCenterX - newW / 2;
        let newY = newCenterY - newH / 2;

        // Bước 4: Áp dụng newX/newY/newW/newH
        if (!shape.rotation) {
          newX = Math.max(0, Math.min(this.slideSize.width - 20, newX));
          newY = Math.max(0, Math.min(this.slideSize.height - 20, newY));
          newW = Math.min(this.slideSize.width - newX, newW);
          newH = Math.min(this.slideSize.height - newY, newH);
        }

        shape.x = newX;
        shape.y = newY;
        shape.w = newW;
        shape.h = newH;

        shapeEl.style.left = `${newX}px`;
        shapeEl.style.top = `${newY}px`;
        shapeEl.style.width = `${newW}px`;
        shapeEl.style.height = `${newH}px`;

        if (shape.diagramRole === "node") {
          this._updateDiagramConnectorsForNode(shape);
        }
      };

      const up = () => {
        document.removeEventListener("pointermove", move);
        document.removeEventListener("pointerup", up);
        if (resized) {
          this.undoStack.push({
            type: "shape-resize",
            slideIndex: this.currentSlideIndex,
            shapeId: shape.id,
            from: { x: origX, y: origY, w: origW, h: origH },
            to: { x: shape.x, y: shape.y, w: shape.w, h: shape.h }
          });
          this.redoStack = [];
          this._syncUndoRedoState();
          this._renderThumbnails();
          if (this.slideSorterOverlay) this._renderSlideSorterGrid();
        }
      };

      document.addEventListener("pointermove", move);
      document.addEventListener("pointerup", up);
    });
  }

  _attachRotateHandle(handleEl, shapeEl, shape) {
    handleEl.addEventListener("pointerdown", (event) => {
      event.stopPropagation();
      event.preventDefault();
      if (shape.groupId && this._attachGroupRotate(handleEl, shape, event, shapeEl)) return;

      const origRotation = shape.rotation;
      const rect = shapeEl.getBoundingClientRect();
      const centerX = rect.left + rect.width / 2;
      const centerY = rect.top + rect.height / 2;
      let rotated = false;

      handleEl.classList.add("is-rotating");
      shapeEl.classList.add("is-rotating");
      if (document.body?.style) document.body.style.cursor = "grabbing";

      let tooltipEl = shapeEl.querySelector(".vno-shape-rotate-tooltip");
      if (!tooltipEl && typeof document !== "undefined" && document.createElement) {
        tooltipEl = document.createElement("div");
        tooltipEl.className = "vno-shape-rotate-tooltip";
        const initialDeg = origRotation || 0;
        tooltipEl.textContent = `${initialDeg}°`;
        tooltipEl.style.transform = `translateX(-50%) rotate(${-initialDeg}deg)`;
        shapeEl.appendChild(tooltipEl);
      }

      const move = (moveEvent) => {
        const dx = moveEvent.clientX - centerX;
        const dy = moveEvent.clientY - centerY;

        // Góc từ tâm hình tới vị trí chuột.
        // Hướng "lên" (dy < 0, dx = 0) là -90° theo Math.atan2.
        // Cần hướng "lên" là 0° (đối xứng vị trí tay cầm phía trên), cộng 90°.
        let deg = Math.atan2(dy, dx) * (180 / Math.PI) + 90;
        deg = ((deg % 360) + 360) % 360;

        if (moveEvent.shiftKey) {
          // Giữ Shift thì SNAP về bội số 15° (PowerPoint parity)
          deg = Math.round(deg / 15) * 15;
          deg = ((deg % 360) + 360) % 360;
        } else {
          deg = Math.round(deg);
          deg = ((deg % 360) + 360) % 360;
        }

        // Bỏ qua / set undefined nếu angle gần 0 (giữ đúng quy ước ODF/PPTX không có trường rotation khi không xoay)
        const isNearZero = deg === 0 || deg === 360 || Math.abs(deg) < 0.5;
        const targetRot = isNearZero ? undefined : deg;

        if (targetRot !== origRotation) {
          rotated = true;
        }

        if (targetRot !== undefined) {
          shape.rotation = targetRot;
          shapeEl.style.transform = `rotate(${targetRot}deg)`;
          shapeEl.style.transformOrigin = "center center";
        } else {
          delete shape.rotation;
          shapeEl.style.transform = "";
          shapeEl.style.transformOrigin = "";
        }

        // Cập nhật tooltip góc xoay thời gian thực
        if (tooltipEl) {
          const displayDeg = targetRot !== undefined ? targetRot : 0;
          tooltipEl.textContent = `${displayDeg}°`;
          tooltipEl.style.transform = `translateX(-50%) rotate(${-displayDeg}deg)`;
        }

        // Cập nhật con trỏ chuột của 8 tay cầm và xoay ngược nút xóa theo thời gian thực
        const currentRot = targetRot || 0;
        shapeEl.querySelectorAll(".vno-shape-resize-handle").forEach(h => {
          const dir = h.dataset.handleDir;
          if (dir) h.style.cursor = cursorForHandle(dir, currentRot);
        });
        const delBtn = shapeEl.querySelector(".vno-shape-delete-btn");
        if (delBtn) {
          delBtn.style.transform = targetRot ? `rotate(${-targetRot}deg)` : "";
        }
      };

      const up = () => {
        document.removeEventListener("pointermove", move);
        document.removeEventListener("pointerup", up);
        handleEl.classList.remove("is-rotating");
        shapeEl.classList.remove("is-rotating");
        if (tooltipEl) {
          tooltipEl.remove();
          tooltipEl = null;
        }
        if (document.body?.style) document.body.style.cursor = "";

        if (rotated) {
          this.undoStack.push({
            type: "shape-rotate",
            slideIndex: this.currentSlideIndex,
            shapeId: shape.id,
            from: origRotation,
            to: shape.rotation
          });
          this.redoStack = [];
          this._syncUndoRedoState();
          this._renderThumbnails();
          if (this.slideSorterOverlay) this._renderSlideSorterGrid();
        }
      };

      document.addEventListener("pointermove", move);
      document.addEventListener("pointerup", up);
    });
  }

  _clearSmartGuides() {
    if (this.smartGuidesLayer) this.smartGuidesLayer.innerHTML = "";
  }

  _renderSmartGuides(guideV, guideH) {
    if (!this.smartGuidesLayer) return;
    this.smartGuidesLayer.innerHTML = "";
    if (guideV !== null) {
      const v = document.createElement("div");
      v.className = "vno-smart-guide vno-smart-guide-v";
      v.style.cssText = `position:absolute;top:0;height:100%;left:${guideV}px;width:1px;border-left:1.5px dashed #ef4444;pointer-events:none;z-index:9999;box-sizing:border-box;`;
      this.smartGuidesLayer.appendChild(v);
    }
    if (guideH !== null) {
      const h = document.createElement("div");
      h.className = "vno-smart-guide vno-smart-guide-h";
      h.style.cssText = `position:absolute;left:0;width:100%;top:${guideH}px;height:1px;border-top:1.5px dashed #ef4444;pointer-events:none;z-index:9999;box-sizing:border-box;`;
      this.smartGuidesLayer.appendChild(h);
    }
  }

  _attachShapeDrag(el, shape) {
    el.addEventListener("pointerdown", (event) => {
      if (event.target?.classList?.contains("vno-shape-resize-handle")) return;
      if (event.target?.classList?.contains("vno-shape-rotate-handle") || event.target?.classList?.contains("vno-shape-rotate-stem")) return;
      if (event.target?.classList?.contains("vno-shape-delete-btn")) return;
      if (event.target?.classList?.contains("vno-diagram-node-text") && event.target.contentEditable === "true") return;
      if (this.formatPainter) {
        const textTarget = event.target?.closest?.("[data-shape-text-id]");
        if (textTarget && this.formatPainter.text) {
          event.preventDefault();
          event.stopPropagation();
          if (textTarget.contentEditable !== "true") el._vnoStartTextEditing?.();
          this.applyFormatPainterToTextElement(textTarget, { shapeId: shape.id });
          return;
        }
        const editingText = event.target?.closest?.("[contenteditable='true'], [contenteditable=true]");
        if (editingText && this.formatPainter.text) {
          event.preventDefault();
          event.stopPropagation();
          this.applyFormatPainterToTextElement(editingText, { shapeId: shape.id });
          return;
        }
        if (this.formatPainter.shape && this._shapeFillEligible(shape)) {
          event.preventDefault();
          event.stopPropagation();
          this.applyFormatPainterToShape(shape);
          return;
        }
      }

      if (el.setPointerCapture && event.pointerId != null) {
        try { el.setPointerCapture(event.pointerId); } catch (_) { /* ignore */ }
      }

      const startX = event.clientX;
      const startY = event.clientY;

      if (!this.selectedShapeIds) this.selectedShapeIds = new Set();
      if (!event.shiftKey && !event.ctrlKey && !event.metaKey) {
        if (shape.diagramGroupId) {
          if (this.diagramGroupSelectionId !== shape.diagramGroupId) {
            this.selectDiagramGroup(shape.diagramGroupId, shape.id);
          }
        } else if (shape.groupId && !this.selectedShapeIds.has(String(shape.id))) {
          this.selectShapeFromUserClick(shape, event);
        } else if (!this.selectedShapeIds.has(String(shape.id))) {
          this.setSelectedTarget(shape.id);
        }
      }

      const slide = this.slides[this.currentSlideIndex];
      const allShapes = (slide && slide.shapes) || [];
      const isDiagramGroupMove = !!(this.diagramGroupSelectionId && shape.diagramGroupId === this.diagramGroupSelectionId);

      const activeGroupIds = new Set();
      this.selectedShapeIds.forEach(id => {
        const s = allShapes.find(item => String(item.id) === id);
        if (s?.groupId) activeGroupIds.add(s.groupId);
      });

      const shapesToMove = isDiagramGroupMove
        ? allShapes.filter(s => s.diagramGroupId === this.diagramGroupSelectionId && s.type !== "connector")
        : allShapes.filter(s => {
          if (s.type === "connector") return false;
          if (this.selectedShapeIds.has(String(s.id))) return true;
          if (s.groupId && activeGroupIds.has(s.groupId)) return true;
          if (String(s.id) === String(shape.id)) return true;
          return false;
        });

      const movingEntries = shapesToMove.map(s => {
        const shapeEl = this.shapesLayer?.querySelector(`[data-shape-id="${s.id}"]`);
        return { shape: s, startX: s.x, startY: s.y, el: shapeEl };
      });

      const groupIdForMove = isDiagramGroupMove ? this.diagramGroupSelectionId : null;
      const groupStartGeometries = isDiagramGroupMove
        ? new Map(this._getDiagramGroupShapes(groupIdForMove).map(s => [String(s.id), this._captureShapeGeometry(s)]))
        : null;

      const otherShapes = allShapes.filter(s => !shapesToMove.includes(s) && s.type !== "connector");

      let moved = false;
      const pointerScale = this._pointerScale();

      const move = (moveEvent) => {
        let dx = (moveEvent.clientX - startX) / pointerScale;
        let dy = (moveEvent.clientY - startY) / pointerScale;
        if (!moved && Math.abs(dx) + Math.abs(dy) < 3) return;
        moved = true;

        let candX = shape.x;
        let candY = shape.y;
        const targetOrigin = movingEntries.find(m => m.shape === shape) || movingEntries[0];
        if (targetOrigin) {
          candX = targetOrigin.startX + dx;
          candY = targetOrigin.startY + dy;
        }

        const snapThreshold = 5;
        let guideV = null;
        let guideH = null;

        const candLeft = candX;
        const candCenterX = candX + shape.w / 2;
        const candRight = candX + shape.w;

        const candTop = candY;
        const candCenterY = candY + shape.h / 2;
        const candBottom = candY + shape.h;

        const refLinesX = [
          { val: this.slideSize.width / 2 }
        ];
        otherShapes.forEach(o => {
          refLinesX.push({ val: o.x });
          refLinesX.push({ val: o.x + o.w / 2 });
          refLinesX.push({ val: o.x + o.w });
        });

        for (const ref of refLinesX) {
          if (Math.abs(candLeft - ref.val) <= snapThreshold) {
            dx += (ref.val - candLeft);
            guideV = ref.val;
            break;
          } else if (Math.abs(candCenterX - ref.val) <= snapThreshold) {
            dx += (ref.val - candCenterX);
            guideV = ref.val;
            break;
          } else if (Math.abs(candRight - ref.val) <= snapThreshold) {
            dx += (ref.val - candRight);
            guideV = ref.val;
            break;
          }
        }

        const refLinesY = [
          { val: this.slideSize.height / 2 }
        ];
        otherShapes.forEach(o => {
          refLinesY.push({ val: o.y });
          refLinesY.push({ val: o.y + o.h / 2 });
          refLinesY.push({ val: o.y + o.h });
        });

        for (const ref of refLinesY) {
          if (Math.abs(candTop - ref.val) <= snapThreshold) {
            dy += (ref.val - candTop);
            guideH = ref.val;
            break;
          } else if (Math.abs(candCenterY - ref.val) <= snapThreshold) {
            dy += (ref.val - candCenterY);
            guideH = ref.val;
            break;
          } else if (Math.abs(candBottom - ref.val) <= snapThreshold) {
            dy += (ref.val - candBottom);
            guideH = ref.val;
            break;
          }
        }

        this._renderSmartGuides(guideV, guideH);

        if (isDiagramGroupMove && groupStartGeometries && groupIdForMove) {
          this._applyDiagramGroupDelta(groupIdForMove, groupStartGeometries, dx, dy);
          this._syncDiagramGroupDom(groupIdForMove);
          return;
        }

        movingEntries.forEach(m => {
          m.shape.x = Math.max(0, Math.min(this.slideSize.width - m.shape.w, m.startX + dx));
          m.shape.y = Math.max(0, Math.min(this.slideSize.height - m.shape.h, m.startY + dy));
          if (m.el) {
            m.el.style.left = `${m.shape.x}px`;
            m.el.style.top = `${m.shape.y}px`;
          }
          if (m.shape.diagramRole === "node") {
            this._updateDiagramConnectorsForNode(m.shape);
          }
        });
      };

      const up = () => {
        this._clearSmartGuides();
        document.removeEventListener("pointermove", move);
        document.removeEventListener("pointerup", up);
        if (moved) {
          if (isDiagramGroupMove && groupStartGeometries && groupStartGeometries.size) {
            const slideShapes = this.slides[this.currentSlideIndex]?.shapes || [];
            this.undoStack.push({
              type: "diagram-group-move",
              slideIndex: this.currentSlideIndex,
              diagramGroupId: groupIdForMove,
              shapes: [...groupStartGeometries.keys()].map(id => {
                const s = slideShapes.find(item => String(item.id) === id);
                return {
                  id: s ? s.id : id,
                  from: groupStartGeometries.get(id),
                  to: s ? this._captureShapeGeometry(s) : groupStartGeometries.get(id)
                };
              })
            });
          } else if (movingEntries.length === 1) {
            this.undoStack.push({
              type: "shape-move",
              slideIndex: this.currentSlideIndex,
              shapeId: movingEntries[0].shape.id,
              from: { x: movingEntries[0].startX, y: movingEntries[0].startY },
              to: { x: movingEntries[0].shape.x, y: movingEntries[0].shape.y }
            });
          } else {
            this.undoStack.push({
              type: "shapes-move",
              slideIndex: this.currentSlideIndex,
              moves: movingEntries.map(m => ({
                shapeId: m.shape.id,
                from: { x: m.startX, y: m.startY },
                to: { x: m.shape.x, y: m.shape.y }
              }))
            });
          }
          this.redoStack = [];
          this._syncUndoRedoState();
          this._renderThumbnails();
          if (this.slideSorterOverlay) this._renderSlideSorterGrid();
        }
      };

      document.addEventListener("pointermove", move);
      document.addEventListener("pointerup", up);
    });
  }

  _attachDiagramNodeDrag(el, shape) {
    return this._attachShapeDrag(el, shape);
  }

  _setupCanvasEvents() {
    if (!this.canvasEl) return;

    // Marquee / Rubber-band Selection
    const viewportOrCanvas = this.canvasViewport || this.canvasEl;
    viewportOrCanvas.addEventListener("pointerdown", (event) => {
      if (event.button !== 0) return;
      if (event.target.closest?.(".vno-slide-shape-item") ||
          event.target.closest?.(".vno-slide-comment-indicator") ||
          event.target.closest?.(".vno-slide-title") ||
          event.target.closest?.(".vno-slide-body") ||
          event.target.closest?.(".vno-shape-resize-handle") ||
          event.target.closest?.(".vno-slide-thumb-item") ||
          event.target.closest?.(".vno-ruler-track")) {
        return;
      }

      const canvasRect = this.canvasEl.getBoundingClientRect();
      const startClientX = event.clientX;
      const startClientY = event.clientY;

      if (!event.shiftKey && !event.ctrlKey) {
        this.setSelectedTarget(null);
      }

      const marqueeEl = document.createElement("div");
      marqueeEl.className = "vno-marquee-selection";
      marqueeEl.style.cssText = `position:absolute;left:${startClientX - canvasRect.left}px;top:${startClientY - canvasRect.top}px;width:0px;height:0px;border:1.5px dashed #2563eb;background:rgba(37,99,235,0.12);pointer-events:none;z-index:9998;box-sizing:border-box;`;
      this.canvasEl.appendChild(marqueeEl);

      let moved = false;
      const initialSelected = new Set(this.selectedShapeIds || []);

      const move = (moveEvent) => {
        const minClientX = Math.min(startClientX, moveEvent.clientX);
        const maxClientX = Math.max(startClientX, moveEvent.clientX);
        const minClientY = Math.min(startClientY, moveEvent.clientY);
        const maxClientY = Math.max(startClientY, moveEvent.clientY);
        const width = maxClientX - minClientX;
        const height = maxClientY - minClientY;

        if (!moved && width + height < 4) return;
        moved = true;

        const cRect = this.canvasEl.getBoundingClientRect();
        marqueeEl.style.left = `${minClientX - cRect.left}px`;
        marqueeEl.style.top = `${minClientY - cRect.top}px`;
        marqueeEl.style.width = `${width}px`;
        marqueeEl.style.height = `${height}px`;

        const currentSelected = new Set(initialSelected);

        const shapeEls = this.canvasEl.querySelectorAll(".vno-slide-shape-item");
        shapeEls.forEach((el) => {
          const sRect = el.getBoundingClientRect();
          const intersects = !(sRect.right < minClientX || sRect.left > maxClientX || sRect.bottom < minClientY || sRect.top > maxClientY);
          const shapeId = el.dataset.shapeId;
          if (intersects && shapeId) {
            currentSelected.add(String(shapeId));
          }
        });

        const slide = this.slides[this.currentSlideIndex];
        const shapes = (slide && slide.shapes) || [];
        shapes.forEach((sh) => {
          if (sh.type === "connector") return;
          const shEl = this.canvasEl.querySelector(`[data-shape-id="${sh.id}"]`);
          if (!shEl) {
            const shLeft = cRect.left + sh.x;
            const shTop = cRect.top + sh.y;
            const shRight = shLeft + sh.w;
            const shBottom = shTop + sh.h;
            if (!(shRight < minClientX || shLeft > maxClientX || shBottom < minClientY || shTop > maxClientY)) {
              currentSelected.add(String(sh.id));
            }
          }
        });

        this.selectedShapeIds = currentSelected;
        this.selectedTarget = Array.from(currentSelected)[0] || null;
        this._updateSelectionUi();
      };

      const up = () => {
        document.removeEventListener("pointermove", move);
        document.removeEventListener("pointerup", up);
        if (marqueeEl.parentNode) {
          marqueeEl.parentNode.removeChild(marqueeEl);
        }
      };

      document.addEventListener("pointermove", move);
      document.addEventListener("pointerup", up);
    });

    // Keyboard navigation & manipulation
    this._windowKeyHandler = (e) => {
      const activeEl = typeof document !== "undefined" ? document.activeElement : null;
      if (activeEl && (activeEl.isContentEditable || activeEl.tagName === "INPUT" || activeEl.tagName === "TEXTAREA")) {
        return;
      }
      // Don't intercept when focus is in thumbnail navigator, animation pane, dialogs, or context menus
      if (activeEl?.closest?.(".vno-slide-nav, .vno-slide-thumb-item, .vno-dialog-overlay, .vno-context-menu, .vno-animation-pane, .vno-slides-anim-pane")) {
        return;
      }

      const isCanvasFocus = !activeEl || activeEl === document.body ||
        activeEl === this.canvasEl ||
        !!activeEl.closest?.(".vno-slide-canvas, .vno-slide-shape-item, .vno-slide-title, .vno-slide-body");

      if (e.key === "Tab") {
        if (this.canvasEl && isCanvasFocus) {
          e.preventDefault();
          this.selectNextObject(e.shiftKey);
          return;
        }
      }

      if (e.altKey && ["ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight"].includes(e.key)) {
        if (this.canvasEl && isCanvasFocus) {
          e.preventDefault();
          this.selectNextObject(e.key === "ArrowUp" || e.key === "ArrowLeft");
          return;
        }
      }

      if (["ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight"].includes(e.key)) {
        if (this.selectedShapeIds && this.selectedShapeIds.size > 0) {
          e.preventDefault();
          const step = e.shiftKey ? 10 : 1;
          const dx = e.key === "ArrowLeft" ? -step : e.key === "ArrowRight" ? step : 0;
          const dy = e.key === "ArrowUp" ? -step : e.key === "ArrowDown" ? step : 0;
          this.nudgeSelected(dx, dy);
        } else if (isCanvasFocus) {
          e.preventDefault();
          this.selectNextObject(e.key === "ArrowUp" || e.key === "ArrowLeft");
        }
      }

      if (e.key === "Delete" || e.key === "Backspace") {
        if (this.selectedShapeIds && this.selectedShapeIds.size > 0) {
          e.preventDefault();
          this.deleteSelectedShapes();
        }
      }

      if ((e.ctrlKey || e.metaKey) && (e.key === "d" || e.key === "D")) {
        if (this.selectedShapeIds && this.selectedShapeIds.size > 0) {
          e.preventDefault();
          e.stopPropagation();
          this.duplicateSelectedShapes();
          return;
        }
      }

      if ((e.ctrlKey || e.metaKey) && (e.key === "k" || e.key === "K")) {
        e.preventDefault();
        e.stopPropagation();
        this.insertHyperlink();
        return;
      }

      if ((e.ctrlKey || e.metaKey) && (e.key === "g" || e.key === "G")) {
        e.preventDefault();
        e.stopPropagation();
        if (e.shiftKey) this.ungroupSelectedShapes();
        else this.groupSelectedShapes();
        return;
      }
    };

    if (typeof window !== "undefined") {
      window.addEventListener("keydown", this._windowKeyHandler);
    }
  }

  groupSelectedShapes() {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide || !this.selectedShapeIds || this.selectedShapeIds.size < 2) return false;
    const selectedList = slide.shapes?.filter(s => this.selectedShapeIds.has(String(s.id)) && s.type !== "connector") || [];
    if (selectedList.length < 2) return false;

    const newGroupId = `group-${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
    const previousGroups = selectedList.map(s => ({ shapeId: s.id, groupId: s.groupId || null }));
    const existingGroups = new Set(selectedList.map(shape => shape.groupId).filter(Boolean));
    const groups = Array.isArray(slide.groups) ? slide.groups : (slide.groups = []);
    const previousGroupParents = [];
    for (const groupId of existingGroups) {
      if (!groups.some(group => group.id === groupId)) groups.push({ id: groupId, parentId: null });
      const group = groups.find(item => item.id === groupId);
      previousGroupParents.push({ id: groupId, parentId: group.parentId || null });
      group.parentId = newGroupId;
    }
    const newShapeIds = selectedList.filter(shape => !shape.groupId).map(shape => shape.id);
    selectedList.forEach(shape => { if (!shape.groupId) shape.groupId = newGroupId; });
    groups.push({ id: newGroupId, parentId: null });

    this.undoStack.push({
      type: "shapes-group",
      slideIndex: this.currentSlideIndex,
      groupId: newGroupId,
      previousGroups,
      previousGroupParents,
      newShapeIds
    });
    this.redoStack = [];
    this._syncUndoRedoState();
    this._renderShapesLayer();
    return true;
  }

  ungroupSelectedShapes() {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide || !this.selectedShapeIds || this.selectedShapeIds.size === 0) return false;
    const allShapes = slide.shapes || [];
    const selected = allShapes.filter(s => this.selectedShapeIds.has(String(s.id)));
    const groups = Array.isArray(slide.groups) ? slide.groups : [];
    let targetGroup = selected.find(s => s.groupId)?.groupId;
    while (targetGroup && groups.find(group => group.id === targetGroup)?.parentId) {
      targetGroup = groups.find(group => group.id === targetGroup).parentId;
    }
    if (!targetGroup) return false;

    const childGroups = groups.filter(group => group.parentId === targetGroup);
    const previousChildParents = childGroups.map(group => ({ id: group.id, parentId: group.parentId || null }));
    const groupShapes = allShapes.filter(shape => shape.groupId === targetGroup);
    groupShapes.forEach(shape => { shape.groupId = null; });
    childGroups.forEach(group => { group.parentId = null; });
    slide.groups = groups.filter(group => group.id !== targetGroup);

    this.undoStack.push({
      type: "shapes-ungroup",
      slideIndex: this.currentSlideIndex,
      groupId: targetGroup,
      shapeIds: groupShapes.map(s => s.id),
      childGroupIds: childGroups.map(group => group.id),
      previousChildParents
    });
    this.redoStack = [];
    this._syncUndoRedoState();
    this._renderShapesLayer();
    return true;
  }

  /**
   * Căn chỉnh nhiều hình khối đang chọn - GAP-SLIDES-01/03 từ đợt audit Alignment
   * Parity trước đó. Tái sử dụng đúng cơ chế undo "shapes-move" đã có sẵn cho
   * nudgeSelected()/nhiều-hình-di-chuyển-cùng-lúc, nên một lần Ctrl+Z hoàn tác
   * TRỌN VẸN cả thao tác căn chỉnh, không phải từng hình một.
   * @param {"left"|"center"|"right"|"top"|"middle"|"bottom"} mode
   * @param {"selection"|"slide"} alignTo - Căn theo khung các hình đang chọn (mặc định,
   *   giống PowerPoint khi tắt Align to Slide) hoặc theo toàn bộ khung trang chiếu.
   */
  alignShapes(mode, alignTo = "selection") {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide || !this.selectedShapeIds || this.selectedShapeIds.size < 2) return false;
    const targets = (slide.shapes || []).filter(s => this.selectedShapeIds.has(String(s.id)) && s.type !== "connector");
    if (targets.length < 2) return false;

    let refLeft, refRight, refTop, refBottom;
    if (alignTo === "slide") {
      refLeft = 0; refRight = this.slideSize.width;
      refTop = 0; refBottom = this.slideSize.height;
    } else {
      refLeft = Math.min(...targets.map(s => s.x));
      refRight = Math.max(...targets.map(s => s.x + s.w));
      refTop = Math.min(...targets.map(s => s.y));
      refBottom = Math.max(...targets.map(s => s.y + s.h));
    }

    const moves = [];
    targets.forEach(s => {
      const from = { x: s.x, y: s.y };
      if (mode === "left") s.x = refLeft;
      else if (mode === "center") s.x = refLeft + (refRight - refLeft) / 2 - s.w / 2;
      else if (mode === "right") s.x = refRight - s.w;
      else if (mode === "top") s.y = refTop;
      else if (mode === "middle") s.y = refTop + (refBottom - refTop) / 2 - s.h / 2;
      else if (mode === "bottom") s.y = refBottom - s.h;
      const to = { x: s.x, y: s.y };
      if (from.x === to.x && from.y === to.y) return;
      const shapeEl = this.shapesLayer?.querySelector(`[data-shape-id="${s.id}"]`);
      if (shapeEl) { shapeEl.style.left = `${s.x}px`; shapeEl.style.top = `${s.y}px`; }
      if (s.diagramRole === "node") this._updateDiagramConnectorsForNode(s);
      moves.push({ shapeId: s.id, from, to });
    });

    if (moves.length === 0) return { aligned: 0 };
    this.undoStack.push({ type: "shapes-move", slideIndex: this.currentSlideIndex, moves });
    this.redoStack = [];
    this._syncUndoRedoState();
    this._renderThumbnails();
    return { aligned: moves.length };
  }

  /**
   * Phân phối đều khoảng cách giữa các hình - GAP-SLIDES-02. Giữ nguyên hình
   * đầu và cuối (theo trục đang phân phối), chia đều khoảng TRỐNG giữa các
   * hình còn lại - đúng cách PowerPoint thật làm (Distribute Horizontally/
   * Vertically), không phải chia đều khoảng cách tâm-tới-tâm.
   * @param {"horizontal"|"vertical"} axis
   */
  distributeShapes(axis, alignTo = "selection") {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide || !this.selectedShapeIds || this.selectedShapeIds.size < 2) return false;
    const targets = (slide.shapes || []).filter(s => this.selectedShapeIds.has(String(s.id)) && s.type !== "connector");
    if (targets.length < 2) return false;

    const isH = axis === "horizontal";
    const sizeOf = s => isH ? s.w : s.h;
    const posOf = s => isH ? s.x : s.y;
    const sorted = [...targets].sort((a, b) => posOf(a) - posOf(b));

    let spanStart, spanEnd;
    if (alignTo === "slide") {
      spanStart = 0;
      spanEnd = isH ? this.slideSize.width : this.slideSize.height;
    } else {
      spanStart = posOf(sorted[0]);
      spanEnd = posOf(sorted[sorted.length - 1]) + sizeOf(sorted[sorted.length - 1]);
    }

    const totalSize = sorted.reduce((sum, s) => sum + sizeOf(s), 0);
    const gapCount = sorted.length - 1;
    if (gapCount <= 0) return { distributed: 0 };
    const gap = (spanEnd - spanStart - totalSize) / gapCount;

    const moves = [];
    let cursor = spanStart;
    sorted.forEach((s, index) => {
      const from = { x: s.x, y: s.y };
      if (alignTo === "slide" || (index > 0 && index < sorted.length - 1)) {
        if (isH) s.x = Math.round(cursor); else s.y = Math.round(cursor);
      }
      cursor += sizeOf(s) + gap;
      const to = { x: s.x, y: s.y };
      if (from.x === to.x && from.y === to.y) return;
      const shapeEl = this.shapesLayer?.querySelector(`[data-shape-id="${s.id}"]`);
      if (shapeEl) { shapeEl.style.left = `${s.x}px`; shapeEl.style.top = `${s.y}px`; }
      if (s.diagramRole === "node") this._updateDiagramConnectorsForNode(s);
      moves.push({ shapeId: s.id, from, to });
    });

    if (moves.length === 0) return { distributed: 0 };
    this.undoStack.push({ type: "shapes-move", slideIndex: this.currentSlideIndex, moves });
    this.redoStack = [];
    this._syncUndoRedoState();
    this._renderThumbnails();
    return { distributed: moves.length };
  }

  /** GAP-SLIDES-05/06: hình có khung chữ hợp lệ để căn lề dọc / xoay hướng chữ (loại trừ media, biểu đồ, bảng, WordArt đã có định dạng riêng). */
  _textStyleEligible(shape) {
    if (!shape) return false;
    if (["connector", "image", "video", "audio", "chart", "table", "wordart"].includes(shape.type)) return false;
    return shape.text !== undefined;
  }

  /** Trả về CSS writing-mode cho các tùy chọn Hướng văn bản (GAP-SLIDES-06), khớp 4 lựa chọn thật của PowerPoint. */
  /**
   * Hình dựng sẵn dùng để vẽ SVG cho một hình. FIX-SLIDES-2510 D8: hình mũi tên mở từ PPTX được nhập là
   * `type:"arrow"` (geomType `ooxml-rightArrow`…) — trước chỉ tra preset cho `rect` nên vẽ thành chữ nhật.
   * `arrow` cũ không có geomType được lưu là right-arrow nên vẽ bằng preset Mũi tên phải.
   */
  _presetForShape(shape) {
    if (shape?.type === "rect") return presetOf(shape.geomType);
    if (shape?.type === "arrow") return presetOf(shape.geomType) || (!shape.geomType || /right-?arrow$/i.test(shape.geomType) ? presetOf("rightArrow") : null);
    return null;
  }

  /**
   * SLIDES-2-3110 c: SVG (chuỗi HTML) của hình dựng sẵn cho các đường vẽ bằng chuỗi — Sắp xếp trang, in/xem trước
   * in, trang ghi chú, hình thu nhỏ ngăn trái, trình chiếu. Cùng `_presetForShape()` với trình soạn nên mọi nơi vẽ
   * cùng một hình; thuộc tính SVG khớp `renderPresetGeometry()` (platform/shapes, bản DOM của trình soạn).
   * Trả "" khi hình không có đường vẽ preset (chữ nhật thường, elip, roundRect chỉ bo góc CSS).
   */
  _presetGeometrySvg(shape, preset = this._presetForShape(shape)) {
    if (!preset?.path) return "";
    const esc = (value) => this._escapeShapeText(String(value));
    const stroke = shape.stroke || shape.strokeColor;
    let strokeAttrs = "";
    if (stroke) {
      const dash = String(shape.strokeDash || "");
      const dashAttr = (shape.strokeDash || shape.strokeKind === "dash") ? ` stroke-dasharray="${/^Dot$/i.test(dash) ? "1 3" : "8 4"}"` : "";
      strokeAttrs = ` stroke="${esc(stroke)}" stroke-width="${esc(shape.strokeWidth || 1)}" vector-effect="non-scaling-stroke"${dashAttr}`;
    }
    return `<svg class="vno-shape-geometry" viewBox="0 0 100 100" preserveAspectRatio="none" aria-hidden="true" style="position:absolute;left:0;top:0;width:100%;height:100%;overflow:visible;pointer-events:none;"><path d="${esc(preset.path)}" fill="${esc(shape.fill || shape.color || "#3b82f6")}"${strokeAttrs}/></svg>`;
  }

  _textDirectionCss(direction) {
    if (direction === "vertical") return "writing-mode:vertical-rl;text-orientation:mixed;";
    if (direction === "vertical270") return "writing-mode:vertical-rl;text-orientation:mixed;transform:rotate(180deg);";
    if (direction === "stacked") return "writing-mode:vertical-lr;text-orientation:upright;";
    return "";
  }

  _targetShapesForTextStyle(explicitIds) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return [];
    let ids = explicitIds
      || (this.selectedShapeIds && this.selectedShapeIds.size ? this.selectedShapeIds : (this.selectedTarget ? new Set([String(this.selectedTarget)]) : null));
    if (!ids && slide.shapes && slide.shapes.length > 0) {
      const eligible = slide.shapes.filter(s => this._textStyleEligible(s));
      if (eligible.length > 0) ids = new Set([String(eligible[0].id)]);
    }
    if (!ids) return [];
    return (slide.shapes || []).filter(s => ids.has(String(s.id)) && this._textStyleEligible(s));
  }

  /** GAP-SLIDES-05: Căn lề dọc khung chữ (Top/Middle/Bottom) - a:bodyPr anchor thật của PowerPoint. */
  setTextVerticalAlign(align, explicitIds = null) {
    const targets = this._targetShapesForTextStyle(explicitIds);
    if (targets.length === 0) return false;
    const changes = [];
    targets.forEach(s => {
      if ((s.textVAlign || "middle") === align) return;
      const before = { textVAlign: s.textVAlign };
      s.textVAlign = align;
      changes.push({ shapeId: s.id, before, after: { textVAlign: align } });
    });
    if (changes.length === 0) return { changed: 0 };
    this.undoStack.push({ type: "shapes-text-style", slideIndex: this.currentSlideIndex, changes });
    this.redoStack = [];
    this._syncUndoRedoState();
    this._renderShapesLayer();
    this._renderThumbnails();
    this._syncCommandStates();
    return { changed: changes.length };
  }

  /** Chia cột văn bản trong khung chữ (1-3 cột) - a:bodyPr numCol thật của PowerPoint. */
  setTextColumns(count, explicitIds = null) {
    const columns = Math.max(1, Math.min(8, Math.trunc(Number(count)) || 1));
    const targets = this._targetShapesForTextStyle(explicitIds).filter(s => !s.diagramGroupId);
    if (targets.length === 0) return false;
    const changes = [];
    targets.forEach(s => {
      const current = Number(s.textColumns) > 1 ? Number(s.textColumns) : 1;
      if (current === columns) return;
      const before = { textColumns: s.textColumns, columnSpacing: s.columnSpacing };
      const after = { textColumns: columns > 1 ? columns : undefined, columnSpacing: columns > 1 ? (s.columnSpacing ?? 18) : undefined };
      if (after.textColumns === undefined) delete s.textColumns; else s.textColumns = after.textColumns;
      if (after.columnSpacing === undefined) delete s.columnSpacing; else s.columnSpacing = after.columnSpacing;
      changes.push({ shapeId: s.id, before, after });
    });
    if (changes.length === 0) return { changed: 0 };
    this.undoStack.push({ type: "shapes-text-style", slideIndex: this.currentSlideIndex, changes });
    this.redoStack = [];
    this._syncUndoRedoState();
    this._renderShapesLayer();
    this._renderThumbnails();
    this._syncCommandStates();
    return { changed: changes.length };
  }

  /** GAP-SLIDES-06: Xoay hướng chữ trong khung (Horizontal/Rotate 90°/Rotate 270°/Stacked) - a:bodyPr vert thật của PowerPoint. */
  setTextDirection(direction, explicitIds = null) {
    const targets = this._targetShapesForTextStyle(explicitIds);
    if (targets.length === 0) return false;
    const changes = [];
    targets.forEach(s => {
      if ((s.textDirection || "horizontal") === direction) return;
      const before = { textDirection: s.textDirection };
      s.textDirection = direction;
      changes.push({ shapeId: s.id, before, after: { textDirection: direction } });
    });
    if (changes.length === 0) return { changed: 0 };
    this.undoStack.push({ type: "shapes-text-style", slideIndex: this.currentSlideIndex, changes });
    this.redoStack = [];
    this._syncUndoRedoState();
    this._renderShapesLayer();
    this._renderThumbnails();
    this._syncCommandStates();
    return { changed: changes.length };
  }

  /** GAP-SLIDES-03: bật/tắt căn theo toàn bộ trang chiếu thay vì theo khung các đối tượng đang chọn. */
  toggleAlignToSlide() {
    this.alignToSlideMode = !this.alignToSlideMode;
    if (typeof globalCommandBus !== "undefined" && globalCommandBus?.updateState) {
      globalCommandBus.updateState("slides.arrange.alignToSlide", { checked: this.alignToSlideMode });
    }
    this.options?.shell?.setStatus?.(this.alignToSlideMode ? "Đã bật căn theo trang chiếu." : "Đã tắt căn theo trang chiếu (căn theo vùng chọn).");
    return true;
  }

  nudgeSelected(dx, dy) {
    if (this.diagramGroupSelectionId) {
      return this.moveDiagramGroupBy(this.diagramGroupSelectionId, dx, dy);
    }
    const slide = this.slides[this.currentSlideIndex];
    if (!slide || !this.selectedShapeIds || this.selectedShapeIds.size === 0) return false;
    const allShapes = slide.shapes || [];

    const activeGroupIds = new Set();
    this.selectedShapeIds.forEach(id => {
      const s = allShapes.find(item => String(item.id) === id);
      if (s?.groupId) activeGroupIds.add(s.groupId);
    });

    const shapesToMove = allShapes.filter(s => {
      if (s.type === "connector") return false;
      if (this.selectedShapeIds.has(String(s.id))) return true;
      if (s.groupId && activeGroupIds.has(s.groupId)) return true;
      return false;
    });

    if (shapesToMove.length === 0) return false;

    const moves = shapesToMove.map(s => {
      const from = { x: s.x, y: s.y };
      s.x = Math.max(0, Math.min(this.slideSize.width - s.w, s.x + dx));
      s.y = Math.max(0, Math.min(this.slideSize.height - s.h, s.y + dy));
      const shapeEl = this.shapesLayer?.querySelector(`[data-shape-id="${s.id}"]`);
      if (shapeEl) {
        shapeEl.style.left = `${s.x}px`;
        shapeEl.style.top = `${s.y}px`;
      }
      if (s.diagramRole === "node") this._updateDiagramConnectorsForNode(s);
      return { shapeId: s.id, from, to: { x: s.x, y: s.y } };
    });

    if (moves.length === 1) {
      this.undoStack.push({
        type: "shape-move",
        slideIndex: this.currentSlideIndex,
        shapeId: moves[0].shapeId,
        from: moves[0].from,
        to: moves[0].to
      });
    } else {
      this.undoStack.push({
        type: "shapes-move",
        slideIndex: this.currentSlideIndex,
        moves
      });
    }
    this.redoStack = [];
    this._syncUndoRedoState();
    this._renderThumbnails();
    return true;
  }

  selectNextObject(backward = false) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return;
    const targets = [];
    const layout = slide.layoutType || "title-content";
    if (layout !== "blank") {
      targets.push("title");
      if (layout !== "title-only") {
        targets.push("body");
        if (layout === "two-content") targets.push("body2");
      }
    }
    (slide.shapes || []).forEach(s => {
      if (s.type !== "connector") targets.push(s.id);
    });

    if (targets.length === 0) return;

    let curIdx = -1;
    if (this.selectedTarget) {
      curIdx = targets.findIndex(t => String(t) === String(this.selectedTarget));
    }

    let nextIdx;
    if (curIdx === -1) {
      nextIdx = backward ? targets.length - 1 : 0;
    } else {
      nextIdx = backward ? (curIdx - 1 + targets.length) % targets.length : (curIdx + 1) % targets.length;
    }

    const nextTarget = targets[nextIdx];
    this.setSelectedTarget(nextTarget);

    if (nextTarget === "title") this.titleEl?.focus();
    else if (nextTarget === "body") this.bodyEl?.focus();
    else if (nextTarget === "body2") this.body2El?.focus();
    else {
      const shEl = this.shapesLayer?.querySelector(`[data-shape-id="${nextTarget}"]`);
      shEl?.focus();
    }
  }



  _renderDiagramConnectorElement(el, shape) {
    const pad = 8;
    const leftToRight = shape.x2 >= shape.x1;
    const topToBottom = shape.y2 >= shape.y1;
    const sx = (leftToRight ? 0 : shape.w) + pad;
    const sy = (topToBottom ? 0 : shape.h) + pad;
    const ex = (leftToRight ? shape.w : 0) + pad;
    const ey = (topToBottom ? shape.h : 0) + pad;
    const markerId = `arrow-${String(shape.id).replace(/[^a-zA-Z0-9_-]/g, "")}`;
    el.style.left = `${shape.x - pad}px`; el.style.top = `${shape.y - pad}px`;
    el.style.width = `${shape.w + pad * 2}px`; el.style.height = `${shape.h + pad * 2}px`;
    el.innerHTML = `<svg viewBox="0 0 ${shape.w + pad * 2} ${shape.h + pad * 2}" width="100%" height="100%" overflow="visible"><defs><marker id="${markerId}" markerWidth="7" markerHeight="7" refX="6" refY="3.5" orient="auto"><path d="M0,0 L7,3.5 L0,7 Z" fill="${shape.color || "#475569"}"/></marker></defs><line x1="${sx}" y1="${sy}" x2="${ex}" y2="${ey}" stroke="${shape.color || "#475569"}" stroke-width="3" ${shape.arrowEnd ? `marker-end="url(#${markerId})"` : ""}/></svg>`;
  }

  _updateDiagramConnectorsForNode(node) {
    const shapes = this.slides[this.currentSlideIndex]?.shapes || [];
    const nodesById = new Map(shapes.filter(item => item.diagramRole === "node").map(item => [String(item.id), item]));
    for (const connector of shapes) {
      if (connector.diagramRole !== "connector" || connector.diagramGroupId !== node.diagramGroupId) continue;
      if (String(connector.sourceId) !== String(node.id) && String(connector.targetId) !== String(node.id)) continue;
      const source = nodesById.get(String(connector.sourceId));
      const target = nodesById.get(String(connector.targetId));
      if (!source || !target) continue;
      connector.x1 = source.x + source.w / 2; connector.y1 = source.y + source.h / 2;
      connector.x2 = target.x + target.w / 2; connector.y2 = target.y + target.h / 2;
      connector.x = Math.min(connector.x1, connector.x2); connector.y = Math.min(connector.y1, connector.y2);
      connector.w = Math.max(1, Math.abs(connector.x2 - connector.x1)); connector.h = Math.max(1, Math.abs(connector.y2 - connector.y1));
      const connectorEl = Array.from(this.shapesLayer?.children || []).find(item => item.dataset?.shapeId === String(connector.id));
      if (connectorEl) this._renderDiagramConnectorElement(connectorEl, connector);
    }
  }

  _applyLayoutToDom(layoutType) {
    layoutType = layoutType || "title-content";
    if (this.canvasEl) {
      this.canvasEl.dataset.layout = layoutType;
    }

    if (layoutType === "blank") {
      if (this.titleEl) this.titleEl.style.display = "none";
      if (this.bodyRowEl) this.bodyRowEl.style.display = "none";
    } else if (layoutType === "title-only") {
      if (this.titleEl) {
        this.titleEl.style.display = "block";
        this.titleEl.classList.add("is-title-only");
      }
      if (this.bodyRowEl) this.bodyRowEl.style.display = "none";
    } else if (layoutType === "two-content") {
      if (this.titleEl) {
        this.titleEl.style.display = "block";
        this.titleEl.classList.remove("is-title-only");
      }
      if (this.bodyRowEl) {
        this.bodyRowEl.style.display = "flex";
      }
      if (this.bodyEl) this.bodyEl.style.display = "block";
      if (this.body2El) this.body2El.style.display = "block";
    } else {
      // "title-content" (default)
      if (this.titleEl) {
        this.titleEl.style.display = "block";
        this.titleEl.classList.remove("is-title-only");
      }
      if (this.bodyRowEl) {
        this.bodyRowEl.style.display = "flex";
      }
      if (this.bodyEl) this.bodyEl.style.display = "block";
      if (this.body2El) this.body2El.style.display = "none";
    }
  }

  _renderThumbnails() {
    if (!this.slideListContainer) return;
    this.slideListContainer.innerHTML = "";
    const theme = this.masterTheme || {};
    this.slides.forEach((slide, idx) => {
      if (this._isSectionStart(idx)) {
        const section = this._sectionAtSlide(idx);
        if (section) this.slideListContainer.appendChild(this._createSectionHeaderEl(section, "thumb"));
      }
      if (slide.sectionId && this.collapsedSectionIds.has(slide.sectionId)) return;
      const item = document.createElement("div");
      item.className = `vno-slide-thumb-item ${idx === this.currentSlideIndex ? "is-active" : ""}${slide.hidden ? " is-hidden" : ""}`;
      const layout = slide.layoutType || "title-content";

      let cardInner = "";
      const isImportedSlide = Boolean(this.imported || slide.imported);
      const topAccent = isImportedSlide ? "" : `<div style="height:2px;background:${theme.accentColor || "#b53818"};margin-bottom:3px;"></div>`;
      if (layout === "blank" && (!slide.title && (!slide.shapes || !slide.shapes.length))) {
        cardInner = `
          <div style="flex:1;display:flex;align-items:center;justify-content:center;color:#94a3b8;font-style:italic;font-size:9px;">
            Trang trống
          </div>
        `;
      } else if (layout === "blank") {
        const thumbTitle = slide.title || (slide.shapes?.find(s => s.text)?.text) || "";
        const isDarkBg = slide.background?.color === "#eb1e95" || slide.background?.color === "#000000";
        cardInner = `
          <div style="flex:1;display:flex;flex-direction:column;justify-content:center;padding:4px;overflow:hidden;">
            ${thumbTitle ? `<div style="font-size:8px;font-weight:700;color:${isDarkBg ? "#ffffff" : "#334155"};line-height:1.2;max-height:28px;overflow:hidden;text-overflow:ellipsis;">${this._escapeHtml(thumbTitle.substring(0, 32))}</div>` : ""}
            ${slide.shapes?.length ? `<div style="font-size:7px;color:${isDarkBg ? "#fce7f3" : "#94a3b8"};margin-top:2px;">${slide.shapes.length} đối tượng</div>` : ""}
          </div>
        `;
      } else if (layout === "title-only") {
        cardInner = `
          ${topAccent}
          <div style="flex:1;display:flex;align-items:center;justify-content:center;text-align:center;font-weight:bold;font-size:8px;color:${theme.titleColor || "#0f172a"};padding:2px;">
            ${(slide.title || "Tiêu đề").substring(0, 32)}
          </div>
        `;
      } else if (layout === "two-content") {
        cardInner = `
          ${topAccent}
          <div style="font-weight:bold;color:${theme.titleColor || "#0f172a"};margin-bottom:2px;">${(slide.title || "").substring(0, 22)}...</div>
          <div style="display:flex;gap:4px;flex:1;font-size:6px;color:${theme.bodyColor || "#64748b"};line-height:1.1;">
            <div style="flex:1;overflow:hidden;">${(slide.body || "").substring(0, 20)}...</div>
            <div style="flex:1;overflow:hidden;border-left:1px dashed #cbd5e1;padding-left:2px;">${(slide.body2 || "").substring(0, 20)}...</div>
          </div>
        `;
      } else {
        // title-content
        cardInner = `
          ${topAccent}
          <div style="font-weight:bold;color:${theme.titleColor || "#0f172a"};margin-bottom:4px;">${(slide.title || "").substring(0, 24)}...</div>
          <div style="color:${theme.bodyColor || "#64748b"};">${(slide.body || "").substring(0, 36)}...</div>
        `;
      }

      // P19: trang nhập từ tệp (PowerPoint) chỉ gồm các hình → ảnh thu nhỏ là bản thu nhỏ THẬT của trang (vẽ ở kích thước
      // trang rồi scale), không phải thẻ tóm tắt "tiêu đề cắt 32 ký tự + N đối tượng" thiếu ảnh/màu chữ.
      const trueMiniature = isImportedSlide && layout === "blank" && (slide.shapes || []).some(shape => !shape.hidden);
      let thumbBody;
      if (trueMiniature) {
        const slideW = this.slideSize?.width || 960;
        const slideH = this.slideSize?.height || 540;
        const shapesHtml = (slide.shapes || []).map(shape => this._shapeThumbHtml(shape)).join("");
        // SVG viewBox tự co trang (W×H px) vừa khung thẻ ở mọi độ rộng ngăn trái — không cần đo DOM mỗi lần vẽ lại.
        thumbBody = `<svg class="vno-slide-thumb-render" aria-hidden="true" focusable="false" viewBox="0 0 ${slideW} ${slideH}" preserveAspectRatio="xMidYMid meet"><foreignObject x="0" y="0" width="${slideW}" height="${slideH}"><div xmlns="http://www.w3.org/1999/xhtml" class="vno-slide-thumb-render-surface" style="position:relative;width:${slideW}px;height:${slideH}px;overflow:hidden;">${shapesHtml}</div></foreignObject></svg>`;
      } else {
        // SLIDES-2-3110 c: hình của trang (hình dựng sẵn bằng SVG) vẽ cùng hàm với Sắp xếp trang/in.
        const thumbShapes = (slide.shapes || []).filter(shape => !shape.hidden).map(shape => this._shapeSorterHtml(shape)).join("");
        thumbBody = `${cardInner}${thumbShapes ? `<div class="vno-slide-thumb-shapes" aria-hidden="true">${thumbShapes}</div>` : ""}`;
      }
      item.innerHTML = `
        <span class="vno-slide-thumb-num${slide.hidden ? " is-hidden-number" : ""}">${idx + 1}${slide.hidden ? `<span class="vno-slide-hidden-mark" title="${t("slidesDialogs.hiddenSlideBadge", "Ẩn")}">⊘</span>` : ""}</span>
        <div class="vno-slide-thumb-card${trueMiniature ? " is-miniature" : ""}" style="${this._slideSurfaceInlineStyle(slide)};font-family:${theme.fontFamily || "sans-serif"};">
          ${thumbBody}
        </div>
      `;
      item.tabIndex = idx === this.currentSlideIndex ? 0 : -1;
      item.setAttribute("role", "tab");
      item.setAttribute("aria-selected", idx === this.currentSlideIndex ? "true" : "false");
      const hiddenAria = slide.hidden ? `, ${t("slidesDialogs.hiddenSlideAria", "Trang chiếu ẩn")}` : "";
      item.setAttribute("aria-label", `Trang chiếu ${idx + 1}: ${slide.title || "Không có tiêu đề"}${hiddenAria}`);

      item.setAttribute("draggable", "true");
      item.dataset.slideIndex = String(idx);
      item.addEventListener("dragstart", (event) => {
        event.dataTransfer?.setData("text/plain", String(idx));
        if (event.dataTransfer) event.dataTransfer.effectAllowed = "move";
        item.classList.add("is-dragging");
      });
      item.addEventListener("dragend", () => {
        item.classList.remove("is-dragging");
        this.slideListContainer?.querySelectorAll(".is-drag-over").forEach(el => el.classList.remove("is-drag-over"));
      });
      item.addEventListener("dragover", (event) => {
        event.preventDefault();
        if (event.dataTransfer) event.dataTransfer.dropEffect = "move";
        item.classList.add("is-drag-over");
      });
      item.addEventListener("dragleave", () => {
        item.classList.remove("is-drag-over");
      });
      item.addEventListener("drop", (event) => {
        event.preventDefault();
        item.classList.remove("is-drag-over");
        const fromIndex = Number(event.dataTransfer?.getData("text/plain"));
        if (!Number.isNaN(fromIndex) && fromIndex !== idx) {
          this.moveSlide(fromIndex, idx);
        }
      });

      // Mouse drag reorder (tương thích cả CDP và thao tác chuột)
      item.addEventListener("mousedown", (event) => {
        if (event.button !== 0) return;
        const fromIdx = idx;
        const startY = event.clientY;
        const startX = event.clientX;
        let isDragging = false;

        const onMouseMove = (moveEvt) => {
          const dy = Math.abs(moveEvt.clientY - startY);
          const dx = Math.abs(moveEvt.clientX - startX);
          if (!isDragging && (dy > 4 || dx > 4)) {
            isDragging = true;
            item.classList.add("is-dragging");
          }
          if (isDragging) {
            moveEvt.preventDefault();
            const elUnder = document.elementFromPoint(moveEvt.clientX, moveEvt.clientY);
            const targetItem = elUnder?.closest?.(".vno-slide-thumb-item");
            this.slideListContainer?.querySelectorAll(".is-drag-over").forEach(el => el.classList.remove("is-drag-over"));
            if (targetItem && targetItem !== item) {
              targetItem.classList.add("is-drag-over");
            }
          }
        };

        const onMouseUp = (upEvt) => {
          document.removeEventListener("mousemove", onMouseMove);
          document.removeEventListener("mouseup", onMouseUp);

          if (isDragging) {
            item.classList.remove("is-dragging");
            this.slideListContainer?.querySelectorAll(".is-drag-over").forEach(el => el.classList.remove("is-drag-over"));

            const elUnder = document.elementFromPoint(upEvt.clientX, upEvt.clientY);
            let targetItem = elUnder?.closest?.(".vno-slide-thumb-item");
            if (!targetItem) {
              const allThumbs = Array.from(this.slideListContainer?.querySelectorAll(".vno-slide-thumb-item") || []);
              for (const th of allThumbs) {
                const r = th.getBoundingClientRect();
                if (upEvt.clientY >= r.top - 15 && upEvt.clientY <= r.bottom + 20) {
                  targetItem = th;
                  break;
                }
              }
            }
            if (targetItem) {
              const toIdx = Number(targetItem.dataset.slideIndex);
              if (!Number.isNaN(toIdx) && toIdx !== fromIdx) {
                this.moveSlide(fromIdx, toIdx);
              }
            }
          }
        };

        document.addEventListener("mousemove", onMouseMove);
        document.addEventListener("mouseup", onMouseUp);
      });

      item.addEventListener("click", () => this.selectSlide(idx));
      item.addEventListener("contextmenu", (event) => {
        event.preventDefault();
        this._openSlideSectionMenu(idx, event.clientX || 0, event.clientY || 0);
      });
      item.addEventListener("keydown", (event) => {
        if ((event.ctrlKey || event.metaKey) && event.key === "ArrowUp" && idx > 0) {
          event.preventDefault();
          event.stopPropagation();
          this.moveSlide(idx, idx - 1, true, this.slides[idx - 1]?.sectionId || null);
          this.slideListContainer?.querySelector(`[data-slide-index="${idx - 1}"]`)?.focus();
        } else if ((event.ctrlKey || event.metaKey) && event.key === "ArrowDown" && idx < this.slides.length - 1) {
          event.preventDefault();
          event.stopPropagation();
          this.moveSlide(idx, idx + 1, true, this.slides[idx + 1]?.sectionId || null);
          this.slideListContainer?.querySelector(`[data-slide-index="${idx + 1}"]`)?.focus();
        } else if (event.key === "ArrowDown" || event.key === "ArrowRight") {
          event.preventDefault();
          event.stopPropagation();
          const nextIdx = Math.min(this.slides.length - 1, idx + 1);
          if (nextIdx !== idx) {
            this.selectSlide(nextIdx);
            this.slideListContainer?.querySelector(`[data-slide-index="${nextIdx}"]`)?.focus();
          }
        } else if (event.key === "ArrowUp" || event.key === "ArrowLeft") {
          event.preventDefault();
          event.stopPropagation();
          const prevIdx = Math.max(0, idx - 1);
          if (prevIdx !== idx) {
            this.selectSlide(prevIdx);
            this.slideListContainer?.querySelector(`[data-slide-index="${prevIdx}"]`)?.focus();
          }
        } else if (event.key === "Home") {
          event.preventDefault();
          event.stopPropagation();
          if (this.slides.length > 0) {
            this.selectSlide(0);
            this.slideListContainer?.querySelector('[data-slide-index="0"]')?.focus();
          }
        } else if (event.key === "End") {
          event.preventDefault();
          event.stopPropagation();
          const lastIdx = this.slides.length - 1;
          if (lastIdx >= 0) {
            this.selectSlide(lastIdx);
            this.slideListContainer?.querySelector(`[data-slide-index="${lastIdx}"]`)?.focus();
          }
        } else if (event.key === "Enter" || event.key === " ") {
          event.preventDefault();
          event.stopPropagation();
          this.selectSlide(idx);
          if (this.titleEl) {
            this.titleEl.focus();
          } else if (this.canvasEl) {
            this.canvasEl.focus();
          }
        } else if (event.key === "Delete" || event.key === "Backspace") {
          event.preventDefault();
          event.stopPropagation();
          if (this.slides.length > 1) {
            this.deleteCurrentSlide(true, true);
          }
        } else if ((event.ctrlKey || event.metaKey) && (event.key === "d" || event.key === "D")) {
          event.preventDefault();
          event.stopPropagation();
          this.duplicateCurrentSlide(true, true);
          this.slideListContainer?.querySelector(`[data-slide-index="${this.currentSlideIndex}"]`)?.focus();
        } else if (event.key === "ContextMenu" || (event.shiftKey && event.key === "F10")) {
          event.preventDefault();
          event.stopPropagation();
          const rect = item.getBoundingClientRect?.() || { left: 100, top: 100 };
          this._openSlideSectionMenu(idx, (rect.left || 0) + 24, (rect.top || 0) + 24);
        }
      });
      this.slideListContainer.appendChild(item);
    });
  }

  /** Vẽ lại trang sau khi hoàn tác/làm lại mà vẫn giữ đối tượng đang chọn (như PowerPoint). */
  _selectSlideKeepingSelection(index) {
    const target = this.selectedTarget;
    const ids = [...(this.selectedShapeIds || [])];
    this.selectSlide(index);
    if (target == null || this.currentSlideIndex !== index) return;
    const slide = this.slides[index];
    const exists = (id) => ['title', 'body', 'body2'].includes(String(id)) || (slide?.shapes || []).some((shape) => String(shape.id) === String(id));
    if (!exists(target)) return;
    this.setSelectedTarget(target, ids.filter((id) => String(id) !== String(target) && exists(id)));
    this._renderShapesLayer();
    this._updateSelectionUi();
  }

  /** Ẩn đồ họa nền: bỏ các hình/logo của bản cái trên trang đang chọn (PowerPoint: Thiết kế > Ẩn đồ họa nền). */
  _applyBackgroundGraphicsVisibility() {
    const slide = this.slides[this.currentSlideIndex];
    const hide = !!slide?.hideBackgroundGraphics;
    if (hide) {
      if (this.masterAccentEl) this.masterAccentEl.style.display = "none";
      if (this.masterLogoEl) this.masterLogoEl.style.display = "none";
    }
    try { globalCommandBus.updateState("slides.design.hideBackground", { checked: hide }); } catch (_) { /* chưa có bus */ }
  }

  toggleHideBackgroundGraphics() {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    const before = !!slide.hideBackgroundGraphics;
    if (before) delete slide.hideBackgroundGraphics; else slide.hideBackgroundGraphics = true;
    this.undoStack.push({ type: "slide-prop", slideIndex: this.currentSlideIndex, key: "hideBackgroundGraphics", before: before ? true : undefined, after: before ? undefined : true });
    this.redoStack = [];
    this._syncUndoRedoState?.();
    this.selectSlide(this.currentSlideIndex);
    this.options.onDocumentChange?.();
    return true;
  }

  selectSlide(index) {
    if (index < 0 || index >= this.slides.length) return;
    this.selectedShapeIds = new Set();
    this.selectedTarget = null;
    this.currentSlideIndex = index;
    const s = this.slides[index];
    const layout = s.layoutType || "title-content";

    this._applyLayoutToDom(layout);

    const isImported = Boolean(this.imported || s?.imported);
    if (this.masterAccentEl) this.masterAccentEl.style.display = isImported ? "none" : "";
    if (this.masterLogoEl) this.masterLogoEl.style.display = isImported ? "none" : "";
    if (this.masterFooterEl && isImported && !s?.headerFooter) {
      this.masterFooterEl.style.display = "none";
    } else if (this.masterFooterEl && !isImported) {
      this.masterFooterEl.style.display = "";
    }

    this._applyBackgroundGraphicsVisibility();
    if (this.titleEl) this._setEditableContent(this.titleEl, s.titleHtml, s.title || "");
    if (this.bodyEl) this._setEditableContent(this.bodyEl, s.bodyHtml, s.body || "");
    if (this.body2El) this._setEditableContent(this.body2El, s.body2Html, s.body2 || "");

    if (this.notesTextarea) {
      this.notesTextarea.value = s.notes || "";
      this._updateNotesCharCount();
    }

    this._renderHeaderFooter();
    this._applySlideSurface();

    this._renderShapesLayer();
    this._refreshSpellcheckRoots();
    this._renderCommentsUi();
    this._renderAnimationPane();

    if (this.isReadingView) {
      this._renderReadingSlide();
    }

    if (this.options.onChange) {
      this.options.onChange(this.currentSlideIndex + 1, this.slides.length);
    }
    this._renderThumbnails();
    this._syncCommandStates();
  }

  applySlideLayout(layoutType, recordUndo = true) {
    const s = this.slides[this.currentSlideIndex];
    if (!s) return false;
    const valid = SLIDE_LAYOUT_TYPES.some(l => l.id === layoutType);
    if (!valid) return false;

    const oldLayout = s.layoutType || "title-content";
    if (recordUndo && oldLayout !== layoutType) {
      this.undoStack.push({
        type: "layout",
        index: this.currentSlideIndex,
        oldLayout,
        newLayout: layoutType
      });
      this.redoStack = [];
      this._syncUndoRedoState();
    }

    s.layoutType = layoutType;
    if (layoutType === "two-content" && s.body2 === undefined) {
      // Cột phải mới là placeholder trống như PowerPoint (không chèn chữ gợi ý thành nội dung).
      s.body2 = "";
    }

    this._applyLayoutToDom(layoutType);
    if (this.body2El && s.body2 !== undefined) {
      this.body2El.innerText = s.body2;
    }
    this._renderThumbnails();
    return true;
  }

  resetSlideLayout() {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    const layout = slide.layoutType || "title-content";
    if (layout === "two-content" && slide.body2 === undefined) slide.body2 = "";
    this.selectSlide(this.currentSlideIndex);
    return true;
  }

  getSlideLayout() {
    const s = this.slides[this.currentSlideIndex];
    return (s && s.layoutType) || "title-content";
  }

  _isSlideHidden(slideOrIndex) {
    const slide = typeof slideOrIndex === "number" ? this.slides[slideOrIndex] : slideOrIndex;
    return !!slide?.hidden;
  }

  _findVisibleSlideIndex(fromIndex, direction) {
    const n = this.slides.length;
    if (!n) return -1;
    const step = direction < 0 ? -1 : 1;
    for (let i = fromIndex; i >= 0 && i < n; i += step) {
      if (!this._isSlideHidden(i)) return i;
    }
    return -1;
  }

  _firstVisibleSlideIndex() {
    return this._findVisibleSlideIndex(0, 1);
  }

  _resolveShowStartIndex(startIndex) {
    const idx = Number.isInteger(startIndex) ? startIndex : this.currentSlideIndex;
    const clamped = Math.max(0, Math.min(idx, Math.max(0, this.slides.length - 1)));
    const forward = this._findVisibleSlideIndex(clamped, 1);
    if (forward >= 0) return forward;
    return this._findVisibleSlideIndex(clamped, -1);
  }

  toggleCurrentSlideHidden(recordUndo = true, forceState) {
    const index = this.currentSlideIndex;
    const slide = this.slides[index];
    if (!slide) return false;
    const before = !!slide.hidden;
    const after = forceState === undefined ? !before : !!forceState;
    if (before === after) {
      this._syncCommandStates();
      return true;
    }
    slide.hidden = after;
    if (recordUndo) {
      this.undoStack.push({ type: "hidden", index, before, after });
      this.redoStack = [];
      this._syncUndoRedoState();
    }
    this._renderThumbnails();
    if (this.slideSorterOverlay) this._renderSlideSorterGrid();
    this._syncCommandStates();
    return true;
  }

  addNewSlide(recordUndo = true, layoutType = "title-content") {
    // PowerPoint (Ctrl+M / Trang mới): trang mới nằm NGAY SAU trang đang chọn và các
    // placeholder để TRỐNG — chữ gợi ý chỉ là hướng dẫn trên màn hình, không phải nội dung
    // (trước đây trang luôn nối vào cuối và mang sẵn «Tiêu đề trang chiếu mới» thành chữ thật,
    // bị lưu vào PPTX).
    const newSlide = {
      id: Date.now(),
      title: "",
      body: "",
      body2: layoutType === "two-content" ? "" : undefined,
      layoutType,
      shapes: [],
      notes: "",
      comments: [],
      hidden: false,
      headerFooter: this.headerFooter?.applyToAll !== false ? { ...(this.headerFooter || {}) } : undefined
    };
    const current = Number.isInteger(this.currentSlideIndex) ? this.currentSlideIndex : this.slides.length - 1;
    const newIdx = Math.max(0, Math.min(this.slides.length, current + 1));
    this.slides.splice(newIdx, 0, newSlide);
    const previous = this.slides[newIdx - 1];
    if (previous?.sectionId) newSlide.sectionId = previous.sectionId;
    if (recordUndo) {
      this.undoStack.push({ type: "add", index: newIdx, slide: newSlide });
      this.redoStack = [];
      this._syncUndoRedoState();
    }
    this.selectSlide(newIdx);
    return true;
  }

  duplicateCurrentSlide(recordUndo = true, forceSlide = false) {
    if (!forceSlide && !this.slideSorterOverlay && this.selectedShapeIds && this.selectedShapeIds.size > 0) {
      return this.duplicateSelectedShapes();
    }
    const cur = this.slides[this.currentSlideIndex];
    if (!cur) return false;
    const dup = {
      id: Date.now(),
      // PowerPoint «Nhân đôi trang chiếu» tạo bản sao y hệt — không tự thêm hậu tố vào tiêu đề.
      title: cur.title,
      titleHtml: cur.titleHtml,
      body: cur.body,
      bodyHtml: cur.bodyHtml,
      body2: cur.body2,
      body2Html: cur.body2Html,
      layoutType: cur.layoutType || "title-content",
      shapes: (cur.shapes || []).map(s => ({ ...s, animation: s.animation ? { ...s.animation } : undefined, extraAnimations: s.extraAnimations ? s.extraAnimations.map((a) => ({ ...a })) : undefined })),
      notes: cur.notes || "",
      titleAnimation: cur.titleAnimation ? { ...cur.titleAnimation } : undefined,
      bodyAnimation: cur.bodyAnimation ? { ...cur.bodyAnimation } : undefined,
      body2Animation: cur.body2Animation ? { ...cur.body2Animation } : undefined,
      transition: cur.transition ? { ...cur.transition } : undefined,
      sectionId: cur.sectionId || undefined,
      hidden: !!cur.hidden,
      background: cur.background ? JSON.parse(JSON.stringify(cur.background)) : undefined,
      comments: (cur.comments || []).map(comment => ({ ...comment, id: `${comment.id}-copy-${Date.now()}` }))
    };
    const targetIdx = this.currentSlideIndex + 1;
    this.slides.splice(targetIdx, 0, dup);
    if (recordUndo) {
      this.undoStack.push({ type: "add", index: targetIdx, slide: dup });
      this.redoStack = [];
      this._syncUndoRedoState();
    }
    this.selectSlide(targetIdx);
    this.slideListContainer?.querySelector(`[data-slide-index="${this.currentSlideIndex}"]`)?.focus?.();
    return true;
  }

  copyCurrentSlide() {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    this.slideClipboard = JSON.parse(JSON.stringify(slide));
    return true;
  }

  cutCurrentSlide() {
    if (this.slides.length <= 1 || !this.copyCurrentSlide()) return false;
    return this.deleteCurrentSlide(true, true);
  }

  pasteSlideAfterCurrent() {
    if (!this.slideClipboard) return false;
    const slide = JSON.parse(JSON.stringify(this.slideClipboard));
    slide.id = Date.now();
    slide.comments = (slide.comments || []).map(comment => ({ ...comment, id: `${comment.id}-paste-${Date.now()}` }));
    const index = Math.max(0, Math.min(this.slides.length, this.currentSlideIndex + 1));
    this.slides.splice(index, 0, slide);
    this.undoStack.push({ type: "add", index, slide });
    this.redoStack = [];
    this._syncUndoRedoState();
    this.selectSlide(index);
    this.slideListContainer?.querySelector(`[data-slide-index="${index}"]`)?.focus?.();
    return true;
  }

  deleteCurrentSlide(recordUndo = true, forceSlide = false) {
    if (!forceSlide && !this.slideSorterOverlay && this.selectedShapeIds && this.selectedShapeIds.size > 0) {
      return this.deleteSelectedShapes();
    }
    if (this.slides.length <= 1) return false;
    const delIdx = this.currentSlideIndex;
    const [deleted] = this.slides.splice(delIdx, 1);
    if (recordUndo) {
      this.undoStack.push({ type: "delete", index: delIdx, slide: deleted });
      this.redoStack = [];
      this._syncUndoRedoState();
    }
    const nextIdx = Math.max(0, delIdx - 1);
    this.selectSlide(nextIdx);
    this.slideListContainer?.querySelector(`[data-slide-index="${this.currentSlideIndex}"]`)?.focus?.();
    return true;
  }

  /**
   * Di chuyển một slide trong mảng dữ liệu thật và ghi lịch sử hoàn tác.
   */
  moveSlide(fromIndex, toIndex, recordUndo = true, targetSectionId = undefined) {
    if (!Number.isInteger(fromIndex) || !Number.isInteger(toIndex) ||
        fromIndex < 0 || fromIndex >= this.slides.length ||
        toIndex < 0 || toIndex >= this.slides.length || fromIndex === toIndex) return false;

    const selectedSlide = this.slides[this.currentSlideIndex];
    const destinationSectionId = targetSectionId === undefined
      ? (this.slides[toIndex]?.sectionId || null)
      : (targetSectionId || null);
    const [movedSlide] = this.slides.splice(fromIndex, 1);
    const oldSectionId = movedSlide.sectionId || null;
    if (destinationSectionId) movedSlide.sectionId = destinationSectionId;
    else delete movedSlide.sectionId;
    this.slides.splice(toIndex, 0, movedSlide);
    if (recordUndo) {
      this.undoStack.push({ type: "move", fromIndex, toIndex, oldSectionId, newSectionId: movedSlide.sectionId || null });
      this.redoStack = [];
      this._syncUndoRedoState();
    }
    this.currentSlideIndex = Math.max(0, this.slides.indexOf(selectedSlide));
    this.selectSlide(this.currentSlideIndex);
    this._renderSlideSorterGrid();
    return true;
  }

  _defaultSectionName() {
    const n = this.sections.length + 1;
    return getLocale() === "en" ? `Section ${n}` : `Phần ${n}`;
  }

  _sectionAtSlide(index) {
    const id = this.slides[index]?.sectionId;
    if (!id) return null;
    return this.sections.find(item => item.id === id) || null;
  }

  getSectionForSlide(index) {
    return this._sectionAtSlide(index);
  }

  getSectionRange(sectionId) {
    let start = -1;
    let end = -1;
    this.slides.forEach((slide, index) => {
      if (slide.sectionId === sectionId) {
        if (start < 0) start = index;
        end = index + 1;
      }
    });
    if (start < 0) return null;
    return { start, end, count: end - start };
  }

  _isSectionStart(index) {
    const slide = this.slides[index];
    if (!slide?.sectionId) return false;
    if (index === 0) return true;
    return this.slides[index - 1].sectionId !== slide.sectionId;
  }

  _refreshSectionStarts() {
    for (const section of this.sections) {
      const range = this.getSectionRange(section.id);
      section.startSlideIndex = range ? range.start : -1;
    }
    this.sections.sort((left, right) => {
      const leftIndex = left.startSlideIndex < 0 ? Number.POSITIVE_INFINITY : left.startSlideIndex;
      const rightIndex = right.startSlideIndex < 0 ? Number.POSITIVE_INFINITY : right.startSlideIndex;
      return leftIndex - rightIndex;
    });
  }

  _orderedSectionRanges() {
    return this.sections
      .map(section => ({ section, range: this.getSectionRange(section.id) }))
      .filter(item => item.range)
      .sort((a, b) => a.range.start - b.range.start);
  }

  _captureSectionState() {
    return {
      sections: this.sections.map(section => ({
        id: section.id,
        name: section.name,
        startSlideIndex: section.startSlideIndex
      })),
      membership: this.slides.map(slide => slide.sectionId || null),
      slideIds: this.slides.map(slide => slide.id),
      currentSlideIndex: this.currentSlideIndex
    };
  }

  _restoreSectionState(state) {
    if (!state) return false;
    const byId = new Map(this.slides.map(slide => [slide.id, slide]));
    if (Array.isArray(state.slideIds) && state.slideIds.length === this.slides.length) {
      const restored = state.slideIds.map(id => byId.get(id)).filter(Boolean);
      if (restored.length === this.slides.length) this.slides = restored;
    }
    this.sections = (state.sections || []).map(section => ({ ...section }));
    this.slides.forEach((slide, index) => {
      const sectionId = state.membership?.[index];
      if (sectionId) slide.sectionId = sectionId;
      else delete slide.sectionId;
    });
    this._refreshSectionStarts();
    const nextIndex = Number.isInteger(state.currentSlideIndex)
      ? Math.max(0, Math.min(state.currentSlideIndex, Math.max(0, this.slides.length - 1)))
      : this.currentSlideIndex;
    this.currentSlideIndex = nextIndex;
    this._refreshSectionUi(false);
    if (typeof this.selectSlide === "function") this.selectSlide(nextIndex);
    return true;
  }

  _recordSectionUndo(before) {
    this.undoStack.push({
      type: "section-state",
      before,
      after: this._captureSectionState()
    });
    this.redoStack = [];
    this._syncUndoRedoState();
  }

  _refreshSectionUi(syncCommands = true) {
    this._refreshSectionStarts();
    this._renderThumbnails();
    if (this.slideSorterOverlay) this._renderSlideSorterGrid();
    if (syncCommands) this._syncCommandStates();
  }

  isSectionCollapsed(sectionId) {
    return this.collapsedSectionIds.has(sectionId);
  }

  toggleSectionCollapsed(sectionId) {
    if (!this.sections.some(section => section.id === sectionId)) return false;
    if (this.collapsedSectionIds.has(sectionId)) this.collapsedSectionIds.delete(sectionId);
    else this.collapsedSectionIds.add(sectionId);
    this._renderThumbnails();
    if (this.slideSorterOverlay) this._renderSlideSorterGrid();
    return true;
  }

  _createSectionHeaderEl(section, variant) {
    const range = this.getSectionRange(section.id);
    const count = range?.count || 0;
    const collapsed = this.collapsedSectionIds.has(section.id);
    const header = document.createElement("div");
    header.className = variant === "sorter" ? "vno-slide-section-divider" : "vno-slide-section-header";
    header.dataset.sectionId = section.id;
    header.dataset.collapsed = collapsed ? "true" : "false";
    header.setAttribute?.("role", "heading");
    header.setAttribute?.("aria-level", "2");
    header.tabIndex = 0;
    if (variant === "sorter") {
      header.style.cssText = "grid-column:1/-1;display:flex;align-items:center;gap:12px;padding:5px 4px;border-bottom:3px solid var(--vno-app-current, #b53818);color:var(--vno-app-current-fg, #7c2d12);font-size:15px;font-weight:800";
    }
    const toggle = document.createElement("button");
    toggle.type = "button";
    toggle.className = "vno-slide-section-toggle";
    toggle.dataset.sectionToggle = "true";
    toggle.setAttribute("aria-expanded", collapsed ? "false" : "true");
    toggle.setAttribute("aria-label", collapsed
      ? t("slidesDialogs.sectionExpand", "Mở rộng phần")
      : t("slidesDialogs.sectionCollapse", "Thu gọn phần"));
    toggle.title = collapsed
      ? t("slidesDialogs.sectionExpand", "Mở rộng phần")
      : t("slidesDialogs.sectionCollapse", "Thu gọn phần");
    toggle.textContent = collapsed ? "▸" : "▾";
    toggle.addEventListener("click", (event) => {
      event.preventDefault();
      event.stopPropagation();
      this.toggleSectionCollapsed(section.id);
    });
    const nameEl = document.createElement("span");
    nameEl.className = "vno-slide-section-name";
    nameEl.textContent = section.name;
    const countEl = document.createElement("span");
    countEl.className = "vno-slide-section-count";
    countEl.textContent = `(${count})`;
    header.appendChild(toggle);
    header.appendChild(nameEl);
    header.appendChild(countEl);
    header.addEventListener("click", (event) => {
      if (event.target === toggle || toggle.contains?.(event.target)) return;
      if (range) this.selectSlide(range.start);
    });
    header.addEventListener("contextmenu", (event) => {
      event.preventDefault();
      if (range) this._openSlideSectionMenu(range.start, event.clientX || 0, event.clientY || 0);
    });
    header.addEventListener("keydown", (event) => {
      if (event.key === "Enter" || event.key === " ") {
        event.preventDefault();
        this.toggleSectionCollapsed(section.id);
      }
    });
    return header;
  }

  addSection(slideIndex, name, recordUndo = true) {
    const slide = this.slides[slideIndex];
    const cleanName = String(name || "").trim();
    if (!slide || !cleanName) return false;
    const before = recordUndo ? this._captureSectionState() : null;
    const id = `section-${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
    this.sections.push({ id, name: cleanName, startSlideIndex: slideIndex });
    const originalId = slide.sectionId || null;
    for (let index = slideIndex; index < this.slides.length; index++) {
      if (index > slideIndex) {
        const sid = this.slides[index].sectionId || null;
        if (sid && sid !== originalId) break;
        if (originalId && !sid) break;
      }
      this.slides[index].sectionId = id;
    }
    this._refreshSectionStarts();
    this.sections = this.sections.filter(section => section.id === id || this.getSectionRange(section.id));
    this._refreshSectionStarts();
    if (recordUndo) this._recordSectionUndo(before);
    this._refreshSectionUi();
    return id;
  }

  renameSection(sectionId, name, recordUndo = true) {
    const section = this.sections.find(item => item.id === sectionId);
    const cleanName = String(name || "").trim();
    if (!section || !cleanName) return false;
    if (section.name === cleanName) return true;
    const before = recordUndo ? this._captureSectionState() : null;
    section.name = cleanName;
    if (recordUndo) this._recordSectionUndo(before);
    this._refreshSectionUi();
    return true;
  }

  removeSection(sectionId, recordUndo = true) {
    const index = this.sections.findIndex(item => item.id === sectionId);
    if (index < 0) return false;
    const before = recordUndo ? this._captureSectionState() : null;
    this.sections.splice(index, 1);
    this.slides.forEach(slide => {
      if (slide.sectionId === sectionId) delete slide.sectionId;
    });
    this.collapsedSectionIds.delete(sectionId);
    if (recordUndo) this._recordSectionUndo(before);
    this._refreshSectionUi();
    return true;
  }

  moveSection(sectionId, direction, recordUndo = true) {
    const dir = direction < 0 ? -1 : 1;
    const ordered = this._orderedSectionRanges();
    const idx = ordered.findIndex(item => item.section.id === sectionId);
    if (idx < 0) return false;
    const neighbor = ordered[idx + dir];
    if (!neighbor) return false;
    const range = ordered[idx].range;
    const selectedId = this.slides[this.currentSlideIndex]?.id;
    const before = recordUndo ? this._captureSectionState() : null;
    const block = this.slides.splice(range.start, range.count);
    const insertAt = dir < 0
      ? neighbor.range.start
      : neighbor.range.start - range.count + neighbor.range.count;
    this.slides.splice(insertAt, 0, ...block);
    this._refreshSectionStarts();
    if (selectedId != null) {
      const next = this.slides.findIndex(slide => slide.id === selectedId);
      if (next >= 0) this.currentSlideIndex = next;
    }
    if (recordUndo) this._recordSectionUndo(before);
    this.selectSlide(this.currentSlideIndex);
    this._refreshSectionUi();
    return true;
  }

  promptAddCurrentSection() {
    return this._promptAddSection(this.currentSlideIndex);
  }

  promptRenameCurrentSection() {
    const section = this._sectionAtSlide(this.currentSlideIndex);
    if (!section) return false;
    return this._promptRenameSection(section.id);
  }

  removeCurrentSection() {
    const section = this._sectionAtSlide(this.currentSlideIndex);
    if (!section) return false;
    return this.removeSection(section.id);
  }

  moveCurrentSectionUp() {
    const section = this._sectionAtSlide(this.currentSlideIndex);
    if (!section) return false;
    return this.moveSection(section.id, -1);
  }

  moveCurrentSectionDown() {
    const section = this._sectionAtSlide(this.currentSlideIndex);
    if (!section) return false;
    return this.moveSection(section.id, 1);
  }

  async _promptAddSection(slideIndex) {
    const name = await showPromptDialog({
      title: t("slidesDialogs.sectionAddTitle", "Thêm phần"),
      message: t("slidesDialogs.sectionAddMessage", "Tên phần"),
      defaultValue: this._defaultSectionName(),
      confirmText: t("slidesDialogs.sectionAddConfirm", "Thêm")
    });
    return name === null ? false : this.addSection(slideIndex, name);
  }

  async _promptRenameSection(sectionId) {
    const section = this.sections.find(item => item.id === sectionId);
    if (!section) return false;
    const name = await showPromptDialog({
      title: t("slidesDialogs.sectionRenameTitle", "Đổi tên phần"),
      message: t("slidesDialogs.sectionRenameMessage", "Tên mới"),
      defaultValue: section.name,
      confirmText: t("slidesDialogs.sectionRenameConfirm", "Đổi tên")
    });
    return name === null ? false : this.renameSection(sectionId, name);
  }

  _openSlideSectionMenu(slideIndex, clientX, clientY) {
    document.querySelector?.(".vno-slide-section-menu")?.remove?.();
    const slide = this.slides[slideIndex];
    if (!slide) return false;
    const section = this._sectionAtSlide(slideIndex);
    const previousFocused = typeof document !== "undefined" ? document.activeElement : null;
    const triggerEl = (previousFocused && previousFocused !== document.body && document.body.contains(previousFocused))
      ? previousFocused
      : (this.slideListContainer?.querySelector(`[data-slide-index="${slideIndex}"]`) || this.canvasEl);

    if ((!clientX && !clientY) && triggerEl?.getBoundingClientRect) {
      const rect = triggerEl.getBoundingClientRect();
      clientX = Math.round(rect.left + 24);
      clientY = Math.round(rect.top + 24);
    }
    const clampedX = Math.max(10, Math.min(clientX || 100, (typeof window !== "undefined" ? window.innerWidth : 1200) - 220));
    const clampedY = Math.max(10, Math.min(clientY || 100, (typeof window !== "undefined" ? window.innerHeight : 800) - 200));
    const menu = document.createElement("div");
    menu.className = "vno-slide-section-menu vno-context-menu";
    menu.setAttribute?.("role", "menu");
    menu.setAttribute?.("aria-label", "Tùy chọn trang chiếu và phần");
    menu.style.cssText = `position:fixed;left:${clampedX}px;top:${clampedY}px;z-index:10040;min-width:190px;max-height:calc(100vh - 20px);overflow-y:auto;padding:6px;background:var(--vno-bg-surface,#ffffff);color:var(--vno-text-primary,#0f172a);border:1px solid var(--vno-border-default,#cbd5e1);border-radius:6px;box-shadow:0 8px 24px rgba(15,23,42,.2)`;
    
    let menuHtml = `
      <button type="button" data-slide-action="new" role="menuitem" tabindex="0">${t("slides.newSlide", "Trang mới")}</button>
      <button type="button" data-slide-action="duplicate" role="menuitem" tabindex="-1">${t("slides.duplicateSlide", "Nhân đôi trang")}</button>
      <button type="button" data-slide-action="copy" role="menuitem" tabindex="-1">${t("slides.context.copy", "Sao chép trang chiếu")}</button>
      <button type="button" data-slide-action="cut" role="menuitem" tabindex="-1"${this.slides.length <= 1 ? " disabled style='opacity:0.5;cursor:not-allowed;'" : ""}>${t("slides.context.cut", "Cắt trang chiếu")}</button>
      <button type="button" data-slide-action="paste" role="menuitem" tabindex="-1"${this.slideClipboard ? "" : " disabled style='opacity:0.5;cursor:not-allowed;'"}>${t("slides.context.paste", "Dán trang chiếu")}</button>
      <button type="button" data-slide-action="delete" role="menuitem" tabindex="-1"${this.slides.length <= 1 ? " disabled style='opacity:0.5;cursor:not-allowed;'" : ""}>${t("slides.deleteSlide", "Xóa trang")}</button>
      <div style="height:1px;background:var(--vno-border-default,#cbd5e1);margin:4px 0;"></div>
      <button type="button" data-slide-action="hide" role="menuitem" tabindex="-1">${t("slides.context.hide", slide.hidden ? "Hiện trang chiếu" : "Ẩn trang chiếu")}</button>
      <button type="button" data-slide-action="move-up" role="menuitem" tabindex="-1"${slideIndex <= 0 ? " disabled style='opacity:0.5;cursor:not-allowed;'" : ""}>${t("slides.context.moveUp", "Chuyển lên")}</button>
      <button type="button" data-slide-action="move-down" role="menuitem" tabindex="-1"${slideIndex >= this.slides.length - 1 ? " disabled style='opacity:0.5;cursor:not-allowed;'" : ""}>${t("slides.context.moveDown", "Chuyển xuống")}</button>
      <button type="button" data-slide-action="sort" role="menuitem" tabindex="-1">${t("slides.context.sort", "Bộ sắp xếp trang chiếu")}</button>
      <button type="button" data-slide-action="layout" role="menuitem" tabindex="-1">${t("slides.context.layout", "Bố cục")}</button>
      <div style="height:1px;background:var(--vno-border-default,#cbd5e1);margin:4px 0;"></div>
      <button type="button" data-section-action="add" role="menuitem" tabindex="-1">${t("slidesDialogs.sectionAddTitle", "Thêm phần")}</button>
      ${section ? `<button type="button" data-section-action="rename" role="menuitem" tabindex="-1">${t("slidesDialogs.sectionRenameTitle", "Đổi tên phần")}</button><button type="button" data-section-action="remove" role="menuitem" tabindex="-1">${t("slidesDialogs.removeSectionKeepSlides", "Xóa Phần (giữ trang chiếu)")}</button>` : ""}
    `;
    menu.innerHTML = menuHtml;

    for (const button of menu.querySelectorAll?.("button") || []) {
      button.style.cssText = "display:block;width:100%;padding:8px;text-align:left;border:0;background:transparent;color:inherit;cursor:pointer;border-radius:4px;font-size:13px;";
      button.addEventListener("mouseenter", () => { button.style.backgroundColor = "var(--vno-bg-hover,#f1f5f9)"; });
      button.addEventListener("mouseleave", () => { if (document.activeElement !== button) button.style.backgroundColor = "transparent"; });
      button.addEventListener("focus", () => { button.style.backgroundColor = "var(--vno-bg-hover,#f1f5f9)"; });
      button.addEventListener("blur", () => { button.style.backgroundColor = "transparent"; });
    }
    const close = (restoreFocus = true) => {
      document.removeEventListener("click", onDocClick);
      menu.remove();
      if (restoreFocus && triggerEl && typeof triggerEl.focus === "function") {
        try { triggerEl.focus(); } catch (_) {}
      }
    };
    const onDocClick = (e) => {
      if (!menu.contains(e.target)) close(true);
    };
    setTimeout(() => {
      if (typeof document !== "undefined") document.addEventListener("click", onDocClick);
    }, 0);

    menu.querySelector('[data-slide-action="new"]')?.addEventListener("click", () => {
      close(false);
      this.addNewSlide();
    });
    menu.querySelector('[data-slide-action="duplicate"]')?.addEventListener("click", () => {
      close(false);
      this.selectSlide(slideIndex);
      this.duplicateCurrentSlide(true, true);
    });
    menu.querySelector('[data-slide-action="delete"]')?.addEventListener("click", () => {
      close(false);
      this.selectSlide(slideIndex);
      this.deleteCurrentSlide(true, true);
    });
    menu.querySelector('[data-slide-action="copy"]')?.addEventListener("click", () => {
      close(false);
      this.selectSlide(slideIndex);
      this.copyCurrentSlide();
    });
    menu.querySelector('[data-slide-action="cut"]')?.addEventListener("click", () => {
      close(false);
      this.selectSlide(slideIndex);
      this.cutCurrentSlide();
    });
    menu.querySelector('[data-slide-action="paste"]')?.addEventListener("click", () => {
      close(false);
      this.selectSlide(slideIndex);
      this.pasteSlideAfterCurrent();
    });
    menu.querySelector('[data-slide-action="hide"]')?.addEventListener("click", () => {
      close(false);
      this.selectSlide(slideIndex);
      this.toggleCurrentSlideHidden();
    });
    menu.querySelector('[data-slide-action="move-up"]')?.addEventListener("click", () => {
      close(false);
      this.moveSlide(slideIndex, slideIndex - 1, true, this.slides[slideIndex - 1]?.sectionId || null);
      this.slideListContainer?.querySelector(`[data-slide-index="${slideIndex - 1}"]`)?.focus?.();
    });
    menu.querySelector('[data-slide-action="move-down"]')?.addEventListener("click", () => {
      close(false);
      this.moveSlide(slideIndex, slideIndex + 1, true, this.slides[slideIndex + 1]?.sectionId || null);
      this.slideListContainer?.querySelector(`[data-slide-index="${slideIndex + 1}"]`)?.focus?.();
    });
    menu.querySelector('[data-slide-action="sort"]')?.addEventListener("click", () => {
      close(false);
      this.openSlideSorter?.();
    });
    menu.querySelector('[data-slide-action="layout"]')?.addEventListener("click", () => {
      close(false);
      this.selectSlide(slideIndex);
      globalCommandBus?.execute?.("slides.layout.apply");
    });
    menu.querySelector('[data-section-action="add"]')?.addEventListener("click", async () => {
      close(false);
      await this._promptAddSection(slideIndex);
      if (triggerEl && typeof triggerEl.focus === "function") {
        try { triggerEl.focus(); } catch (_) {}
      }
    });
    menu.querySelector('[data-section-action="rename"]')?.addEventListener("click", async () => {
      close(false);
      if (section) await this._promptRenameSection(section.id);
      if (triggerEl && typeof triggerEl.focus === "function") {
        try { triggerEl.focus(); } catch (_) {}
      }
    });
    menu.querySelector('[data-section-action="remove"]')?.addEventListener("click", () => {
      close(true);
      if (section) this.removeSection(section.id);
    });
    menu.addEventListener("keydown", event => {
      if (event.key === "Escape") {
        event.preventDefault();
        event.stopPropagation();
        close(true);
      } else if (event.key === "Tab") {
        event.stopPropagation();
        trapFocus(menu, event);
      } else if (event.key === "ArrowDown" || event.key === "ArrowUp") {
        event.preventDefault();
        event.stopPropagation();
        const buttons = Array.from(menu.querySelectorAll("button:not([disabled])"));
        if (!buttons.length) return;
        const curIdx = buttons.indexOf(document.activeElement);
        let nextIdx;
        if (event.key === "ArrowDown") {
          nextIdx = curIdx === -1 ? 0 : (curIdx + 1) % buttons.length;
        } else {
          nextIdx = curIdx === -1 ? buttons.length - 1 : (curIdx - 1 + buttons.length) % buttons.length;
        }
        buttons.forEach((b, i) => b.setAttribute("tabindex", i === nextIdx ? "0" : "-1"));
        buttons[nextIdx]?.focus();
      } else if (event.key === "Home") {
        event.preventDefault();
        event.stopPropagation();
        const buttons = Array.from(menu.querySelectorAll("button:not([disabled])"));
        if (buttons[0]) {
          buttons.forEach((b, i) => b.setAttribute("tabindex", i === 0 ? "0" : "-1"));
          buttons[0].focus();
        }
      } else if (event.key === "End") {
        event.preventDefault();
        event.stopPropagation();
        const buttons = Array.from(menu.querySelectorAll("button:not([disabled])"));
        const last = buttons[buttons.length - 1];
        if (last) {
          buttons.forEach((b, i) => b.setAttribute("tabindex", i === buttons.length - 1 ? "0" : "-1"));
          last.focus();
        }
      }
    });
    document.body.appendChild(menu);
    const viewportHeight = typeof window !== "undefined" ? window.innerHeight : 800;
    const menuHeight = menu.getBoundingClientRect?.().height || menu.offsetHeight || 0;
    if (menuHeight && clampedY + menuHeight > viewportHeight - 10) {
      menu.style.top = `${Math.max(10, viewportHeight - menuHeight - 10)}px`;
    }
    menu.querySelector("button:not([disabled])")?.focus?.();
    return true;
  }

  /** CSS transform của hình: xoay + lật ngang/dọc (dùng chung cho mọi nơi đặt lại transform sau kéo/xoay/đổi cỡ). */
  _shapeTransformCss(shape) {
    const parts = [];
    if (shape?.rotation) parts.push(`rotate(${shape.rotation}deg)`);
    if (shape?.flipH) parts.push("scaleX(-1)");
    if (shape?.flipV) parts.push("scaleY(-1)");
    return parts.join(" ");
  }

  formatShape(shapeId, patch = {}, recordHistory = true) {
    const slide = this.slides[this.currentSlideIndex];
    const shape = slide?.shapes?.find(item => String(item.id) === String(shapeId));
    if (!shape) return false;
    const allowed = ["fill", "color", "stroke", "strokeColor", "strokeWidth", "w", "h", "rotation"];
    const changes = Object.fromEntries(Object.entries(patch).filter(([key]) => allowed.includes(key)));
    if (!Object.keys(changes).length) return false;
    const before = Object.fromEntries(Object.keys(changes).map(key => [key, shape[key]]));
    const after = { ...changes };
    if (JSON.stringify(before) === JSON.stringify(after)) return shape;
    Object.assign(shape, after);
    if (recordHistory) {
      this.undoStack.push({ type: "shape-format", slideIndex: this.currentSlideIndex, shapeId: shape.id, before, after });
      this.redoStack = [];
      this._syncUndoRedoState();
    }
    this._renderShapesLayer();
    this._renderThumbnails();
    if (this.slideSorterOverlay) this._renderSlideSorterGrid();
    this.options.onDocumentChange?.();
    return shape;
  }

  openShapeFormatDialog(shapeId = this.selectedTarget) {
    if (typeof document === "undefined" || !document.createElement) return false;
    const slide = this.slides[this.currentSlideIndex];
    const shape = slide?.shapes?.find(item => String(item.id) === String(shapeId));
    if (!shape || ["image", "chart", "table", "video", "audio"].includes(shape.type)) return false;
    const colorValue = (value, fallback) => /^#[0-9a-f]{6}$/i.test(String(value || "")) ? String(value).toLowerCase() : fallback;
    const fill = colorValue(shape.fill || shape.color, "#3b82f6");
    const stroke = colorValue(shape.stroke || shape.strokeColor, "#1f2937");
    const strokeWidth = Number(shape.strokeWidth) || 0;
    const palette = ["#3b82f6", "#f97316", "#16a34a", "#dc2626", "#7c3aed", "#111827", "#ffffff"];
    const previousFocused = document.activeElement;
    const overlay = document.createElement("div");
    overlay.className = "vno-dialog-overlay";
    overlay.innerHTML = `
      <div class="vno-dialog-box" role="dialog" aria-modal="true" aria-labelledby="vno-shape-format-title" style="width:min(520px,calc(100vw - 32px));">
        <div class="vno-dialog-header"><span id="vno-shape-format-title">${t("slidesDialogs.shapeFormatTitle")}</span><button type="button" class="vno-btn vno-dialog-close-btn" aria-label="${t("slidesDialogs.close")}">&times;</button></div>
        <div class="vno-dialog-body" style="display:grid;gap:14px;">
          <fieldset style="border:0;padding:0;margin:0;"><legend style="font-weight:600;margin-bottom:6px;">${t("slidesDialogs.shapeFill")}</legend><div style="display:flex;gap:8px;flex-wrap:wrap;">${palette.map(color => `<button type="button" data-shape-fill="${color}" aria-label="${t("slidesDialogs.shapeFillColor").replace("{color}", color)}" aria-pressed="${fill === color}" class="vno-shape-format-swatch${fill === color ? " is-selected" : ""}" style="width:34px;height:34px;border-radius:50%;border:2px solid ${fill === color ? "#0f172a" : "#cbd5e1"};background:${color};cursor:pointer;"></button>`).join("")}</div></fieldset>
          <fieldset style="border:0;padding:0;margin:0;"><legend style="font-weight:600;margin-bottom:6px;">${t("slidesDialogs.shapeOutline")}</legend><div style="display:flex;gap:8px;flex-wrap:wrap;">${palette.map(color => `<button type="button" data-shape-stroke="${color}" aria-label="${t("slidesDialogs.shapeOutlineColor").replace("{color}", color)}" aria-pressed="${stroke === color}" class="vno-shape-format-stroke-swatch${stroke === color ? " is-selected" : ""}" style="width:34px;height:34px;border-radius:50%;border:2px solid ${stroke === color ? "#0f172a" : "#cbd5e1"};background:${color};cursor:pointer;"></button>`).join("")}</div><div style="display:flex;gap:6px;margin-top:8px;">${[0,1,2,4].map(width => `<button type="button" data-shape-stroke-width="${width}" aria-pressed="${strokeWidth === width}" class="vno-btn${strokeWidth === width ? " is-selected" : ""}">${width === 0 ? t("slidesDialogs.shapeNoOutline") : t("slidesDialogs.shapeLineWidth").replace("{width}", String(width))}</button>`).join("")}</div></fieldset>
          <div style="display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:10px;">
            <label style="display:grid;gap:4px;font-weight:600;">${t("slidesDialogs.shapeWidth")}<input class="vno-input" type="number" min="24" max="${Math.round(this.slideSize.width)}" step="1" id="vno-shape-format-width" value="${Math.round(shape.w || 120)}"></label>
            <label style="display:grid;gap:4px;font-weight:600;">${t("slidesDialogs.shapeHeight")}<input class="vno-input" type="number" min="24" max="${Math.round(this.slideSize.height)}" step="1" id="vno-shape-format-height" value="${Math.round(shape.h || 80)}"></label>
            <label style="display:grid;gap:4px;font-weight:600;">${t("slidesDialogs.shapeRotation")}<input class="vno-input" type="number" min="-360" max="360" step="1" id="vno-shape-format-rotation" value="${Math.round(Number(shape.rotation) || 0)}"></label>
          </div>
          <div id="vno-shape-format-error" role="alert" aria-live="polite" style="color:#b91c1c;min-height:1.25em;"></div>
        </div>
        <div class="vno-dialog-footer"><button type="button" class="vno-btn" id="vno-shape-format-cancel">${t("slidesDialogs.cancel")}</button><button type="button" class="vno-btn vno-btn-primary" id="vno-shape-format-apply">${t("slidesDialogs.applyShapeFormat")}</button></div>
      </div>`;
    const close = result => { overlay.remove(); previousFocused?.focus?.(); return result; };
    overlay.addEventListener("click", event => { if (event.target === overlay) close(false); });
    overlay.querySelector(".vno-dialog-close-btn")?.addEventListener("click", () => close(false));
    overlay.querySelector("#vno-shape-format-cancel")?.addEventListener("click", () => close(false));
    overlay.querySelectorAll("[data-shape-fill]").forEach(button => button.addEventListener("click", () => {
      overlay.querySelectorAll("[data-shape-fill]").forEach(item => { item.classList.toggle("is-selected", item === button); item.setAttribute("aria-pressed", String(item === button)); });
    }));
    overlay.querySelectorAll("[data-shape-stroke]").forEach(button => button.addEventListener("click", () => {
      overlay.querySelectorAll("[data-shape-stroke]").forEach(item => { item.classList.toggle("is-selected", item === button); item.setAttribute("aria-pressed", String(item === button)); });
    }));
    overlay.querySelectorAll("[data-shape-stroke-width]").forEach(button => button.addEventListener("click", () => {
      overlay.querySelectorAll("[data-shape-stroke-width]").forEach(item => { item.classList.toggle("is-selected", item === button); item.setAttribute("aria-pressed", String(item === button)); });
    }));
    overlay.querySelector("#vno-shape-format-apply")?.addEventListener("click", () => {
      const width = Number(overlay.querySelector("#vno-shape-format-width")?.value);
      const height = Number(overlay.querySelector("#vno-shape-format-height")?.value);
      const rotation = Number(overlay.querySelector("#vno-shape-format-rotation")?.value);
      const error = overlay.querySelector("#vno-shape-format-error");
      if (!Number.isFinite(width) || width < 24 || width > this.slideSize.width || !Number.isFinite(height) || height < 24 || height > this.slideSize.height || !Number.isFinite(rotation) || rotation < -360 || rotation > 360) {
        if (error) error.textContent = t("slidesDialogs.shapeFormatInvalid");
        return;
      }
      const fillColor = overlay.querySelector("[data-shape-fill].is-selected")?.dataset.shapeFill || fill;
      const strokeColor = overlay.querySelector("[data-shape-stroke].is-selected")?.dataset.shapeStroke || stroke;
      const lineWidth = Number(overlay.querySelector("[data-shape-stroke-width].is-selected")?.dataset.shapeStrokeWidth ?? strokeWidth);
      this.formatShape(shape.id, {
        fill: fillColor, color: fillColor,
        stroke: lineWidth > 0 ? strokeColor : undefined,
        strokeColor: lineWidth > 0 ? strokeColor : undefined,
        strokeWidth: lineWidth, w: width, h: height, rotation
      });
      close(true);
    });
    overlay.addEventListener("keydown", event => { if (event.key === "Escape") { event.preventDefault(); close(false); } });
    document.body.appendChild(overlay);
    overlay.querySelector("[data-shape-fill]")?.focus?.();
    return true;
  }

  _openShapeContextMenu(shapeId, clientX, clientY) {
    document.querySelector?.(".vno-shape-context-menu")?.remove?.();
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    const shape = (slide.shapes || []).find(s => String(s.id) === String(shapeId));
    if (!shape) return false;

    this.setSelectedTarget(shape.id);
    const shapeEl = this.shapesLayer?.querySelector(`[data-shape-id="${shape.id}"]`);
    const previousFocused = shapeEl || (typeof document !== "undefined" ? document.activeElement : null);

    if ((!clientX && !clientY) && previousFocused?.getBoundingClientRect) {
      const rect = previousFocused.getBoundingClientRect();
      clientX = Math.round(rect.left + 24);
      clientY = Math.round(rect.top + 24);
    }
    const clampedX = Math.max(10, Math.min(clientX || 100, (typeof window !== "undefined" ? window.innerWidth : 1200) - 220));
    const clampedY = Math.max(10, Math.min(clientY || 100, (typeof window !== "undefined" ? window.innerHeight : 800) - 180));

    const menu = document.createElement("div");
    menu.className = "vno-shape-context-menu vno-context-menu";
    menu.setAttribute("role", "menu");
    menu.setAttribute("aria-label", `Tùy chọn hình vẽ ${shape.text || ""}`);
    menu.style.cssText = `position:fixed;left:${clampedX}px;top:${clampedY}px;z-index:10040;min-width:180px;padding:6px;background:var(--vno-bg-surface,#ffffff);color:var(--vno-text-primary,#0f172a);border:1px solid var(--vno-border-default,#cbd5e1);border-radius:6px;box-shadow:0 8px 24px rgba(15,23,42,.2)`;

    let itemsHtml = `
      <button type="button" data-action="format" role="menuitem" tabindex="-1">${t("slidesDialogs.shapeFormatMenu")}</button>
      <button type="button" data-action="duplicate" role="menuitem" tabindex="0">Nhân đôi (Ctrl+D)</button>
      <button type="button" data-action="delete" role="menuitem" tabindex="-1">Xóa hình vẽ (Delete)</button>
      <button type="button" data-action="order-front" role="menuitem" tabindex="-1">Đưa lên trên cùng</button>
      <button type="button" data-action="order-forward" role="menuitem" tabindex="-1">Đưa lên trên một lớp</button>
      <button type="button" data-action="order-backward" role="menuitem" tabindex="-1">Đưa xuống dưới một lớp</button>
      <button type="button" data-action="order-back" role="menuitem" tabindex="-1">Đưa xuống dưới cùng</button>
    `;
    if (shape.rotation) {
      itemsHtml += `<button type="button" data-action="reset-rotation" role="menuitem" tabindex="-1">Đặt lại góc xoay (0°)</button>`;
    }
    if (shape.type === "chart") {
      itemsHtml += `<button type="button" data-action="edit-chart" role="menuitem" tabindex="-1">Chỉnh sửa biểu đồ...</button>`;
    }
    if (shape.diagramGroupId) {
      itemsHtml += `<button type="button" data-action="delete-group" role="menuitem" tabindex="-1">Xóa nhóm sơ đồ</button>`;
    }
    menu.innerHTML = itemsHtml;

    for (const button of menu.querySelectorAll("button")) {
      button.style.cssText = "display:block;width:100%;padding:8px;text-align:left;border:0;background:transparent;color:inherit;cursor:pointer;border-radius:4px;font-size:13px;";
      button.addEventListener("mouseenter", () => { button.style.backgroundColor = "var(--vno-bg-hover,#f1f5f9)"; });
      button.addEventListener("mouseleave", () => { if (document.activeElement !== button) button.style.backgroundColor = "transparent"; });
      button.addEventListener("focus", () => { button.style.backgroundColor = "var(--vno-bg-hover,#f1f5f9)"; });
      button.addEventListener("blur", () => { button.style.backgroundColor = "transparent"; });
    }

    const close = (restoreFocus = true) => {
      document.removeEventListener("click", onDocClick);
      menu.remove();
      if (restoreFocus) {
        try {
          if (shapeEl && typeof shapeEl.focus === "function") {
            shapeEl.focus();
          } else if (previousFocused && typeof previousFocused.focus === "function") {
            previousFocused.focus();
          }
        } catch (_) {}
      }
    };
    const onDocClick = (e) => {
      if (!menu.contains(e.target)) close(true);
    };
    setTimeout(() => {
      if (typeof document !== "undefined") document.addEventListener("click", onDocClick);
    }, 0);

    menu.querySelector('[data-action="format"]')?.addEventListener("click", () => {
      close(false);
      this.openShapeFormatDialog(shape.id);
    });
    menu.querySelector('[data-action="duplicate"]')?.addEventListener("click", () => {
      close(false);
      this.duplicateSelectedShapes();
    });
    menu.querySelector('[data-action="delete"]')?.addEventListener("click", () => {
      close(false);
      this.deleteSelectedShapes();
    });
    for (const [action, direction] of [["order-front", "front"], ["order-forward", "forward"], ["order-backward", "backward"], ["order-back", "back"]]) {
      menu.querySelector(`[data-action="${action}"]`)?.addEventListener("click", () => {
        close(false);
        this.reorderSelectedShapes(direction);
      });
    }
    menu.querySelector('[data-action="reset-rotation"]')?.addEventListener("click", () => {
      close(false);
      this.resetShapeRotation(shape.id);
    });
    menu.querySelector('[data-action="edit-chart"]')?.addEventListener("click", () => {
      close(false);
      this.editChart(shape.id);
    });
    menu.querySelector('[data-action="delete-group"]')?.addEventListener("click", () => {
      close(false);
      this.deleteDiagramGroup(shape.diagramGroupId);
    });

    menu.addEventListener("keydown", (event) => {
      if (event.key === "Escape") {
        event.preventDefault();
        event.stopPropagation();
        close(true);
      } else if (event.key === "Tab") {
        event.stopPropagation();
        trapFocus(menu, event);
      } else if (event.key === "ArrowDown" || event.key === "ArrowUp") {
        event.preventDefault();
        event.stopPropagation();
        const buttons = Array.from(menu.querySelectorAll("button:not([disabled])"));
        if (!buttons.length) return;
        const curIdx = buttons.indexOf(document.activeElement);
        let nextIdx;
        if (event.key === "ArrowDown") {
          nextIdx = curIdx === -1 ? 0 : (curIdx + 1) % buttons.length;
        } else {
          nextIdx = curIdx === -1 ? buttons.length - 1 : (curIdx - 1 + buttons.length) % buttons.length;
        }
        buttons.forEach((b, i) => b.setAttribute("tabindex", i === nextIdx ? "0" : "-1"));
        buttons[nextIdx]?.focus();
      } else if (event.key === "Home") {
        event.preventDefault();
        event.stopPropagation();
        const buttons = Array.from(menu.querySelectorAll("button:not([disabled])"));
        if (buttons[0]) {
          buttons.forEach((b, i) => b.setAttribute("tabindex", i === 0 ? "0" : "-1"));
          buttons[0].focus();
        }
      } else if (event.key === "End") {
        event.preventDefault();
        event.stopPropagation();
        const buttons = Array.from(menu.querySelectorAll("button:not([disabled])"));
        const last = buttons[buttons.length - 1];
        if (last) {
          buttons.forEach((b, i) => b.setAttribute("tabindex", i === buttons.length - 1 ? "0" : "-1"));
          last.focus();
        }
      }
    });

    document.body.appendChild(menu);
    menu.querySelector("button:not([disabled])")?.focus?.();
    return true;
  }

  resetShapeRotation(shapeId) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    const shape = (slide.shapes || []).find(s => String(s.id) === String(shapeId));
    if (!shape || !shape.rotation) return false;
    const fromRot = shape.rotation;
    delete shape.rotation;
    this.undoStack.push({
      type: "shape-rotate",
      slideIndex: this.currentSlideIndex,
      shapeId: shape.id,
      from: fromRot,
      to: undefined
    });
    this.redoStack = [];
    this._syncUndoRedoState();
    this._renderShapesLayer();
    this._renderThumbnails();
    if (this.slideSorterOverlay) this._renderSlideSorterGrid();
    return true;
  }

  /** Trang ghi chú: một trang chiếu thu nhỏ ở trên, ghi chú của người thuyết trình ở dưới (PowerPoint: Chế độ xem > Trang ghi chú). */
  openNotesPage() {
    if (this.notesPageOverlay || typeof document === "undefined") return false;
    this._notesPagePreviousFocused = document.activeElement;
    const overlay = document.createElement("div");
    overlay.className = "vno-notespage-overlay";
    overlay.style.zIndex = "900";
    overlay.setAttribute("role", "dialog");
    overlay.setAttribute("aria-modal", "true");
    overlay.setAttribute("aria-label", t("slidesDialogs.notesPageTitle", "Trang ghi chú"));
    overlay.innerHTML = `
      <header class="vno-notespage-header">
        <strong>${t("slidesDialogs.notesPageTitle", "Trang ghi chú")}</strong>
        <div class="vno-notespage-nav">
          <button type="button" data-notes-nav="prev" aria-label="${t("slidesDialogs.notesPagePrev", "Trang trước")}">◀</button>
          <span class="vno-notespage-counter" aria-live="polite"></span>
          <button type="button" data-notes-nav="next" aria-label="${t("slidesDialogs.notesPageNext", "Trang sau")}">▶</button>
        </div>
        <button type="button" class="vno-notespage-close" aria-label="${t("slidesDialogs.close", "Đóng")}" title="${t("slidesDialogs.close", "Đóng")} (Esc)">×</button>
      </header>
      <main class="vno-notespage-page">
        <div class="vno-notespage-slide"></div>
        <label class="vno-notespage-label">${t("slidesDialogs.notesPageLabel", "Ghi chú của người thuyết trình")}
          <textarea class="vno-notespage-text" rows="8"></textarea>
        </label>
      </main>`;
    overlay.querySelector(".vno-notespage-close").addEventListener("click", () => this.closeNotesPage());
    overlay.addEventListener("click", (event) => {
      const nav = event.target.closest?.("[data-notes-nav]");
      if (!nav) return;
      this._commitNotesPageText();
      const next = this.currentSlideIndex + (nav.dataset.notesNav === "next" ? 1 : -1);
      if (next >= 0 && next < this.slides.length) { this.currentSlideIndex = next; this._renderNotesPage(); }
    });
    overlay.querySelector(".vno-notespage-text").addEventListener("change", () => this._commitNotesPageText());
    this._notesPageKeyHandler = (event) => {
      if (event.key === "Escape") { event.preventDefault(); this.closeNotesPage(); }
      else if (event.key === "Tab") trapFocus(overlay, event);
    };
    document.addEventListener("keydown", this._notesPageKeyHandler);
    document.body.appendChild(overlay);
    this.notesPageOverlay = overlay;
    this.presentationView = "notesPage";
    try { globalCommandBus.updateState("slides.view.notesPage", { checked: true }); } catch (_) { /* chưa có bus */ }
    this._renderNotesPage();
    overlay.querySelector(".vno-notespage-text").focus();
    return true;
  }

  _renderNotesPage() {
    const overlay = this.notesPageOverlay;
    if (!overlay) return;
    const slide = this.slides[this.currentSlideIndex];
    const theme = this.masterTheme || {};
    const escapeHtml = (value) => String(value || "").replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;").replaceAll('"', "&quot;");
    overlay.querySelector(".vno-notespage-slide").innerHTML = `
      <div class="vno-slide-sorter-preview" style="${this._slideSurfaceInlineStyle(slide)};font-family:${theme.fontFamily || "sans-serif"}">
        <div class="vno-slide-sorter-accent" style="background:${theme.accentColor || "#b53818"}"></div>
        <div class="vno-slide-sorter-title" style="color:${theme.titleColor || "#0f172a"}">${escapeHtml(slide.title || "")}</div>
        <div class="vno-slide-sorter-body" style="color:${theme.bodyColor || "#475569"}">${escapeHtml(slide.body)}</div>
        ${(slide.shapes || []).map((shape) => this._shapeSorterHtml(shape)).join("")}
      </div>`;
    overlay.querySelector(".vno-notespage-text").value = slide.notes || "";
    overlay.querySelector(".vno-notespage-counter").textContent = `${this.currentSlideIndex + 1} / ${this.slides.length}`;
    overlay.querySelector('[data-notes-nav="prev"]').disabled = this.currentSlideIndex <= 0;
    overlay.querySelector('[data-notes-nav="next"]').disabled = this.currentSlideIndex >= this.slides.length - 1;
  }

  _commitNotesPageText() {
    const textarea = this.notesPageOverlay?.querySelector(".vno-notespage-text");
    const slide = this.slides[this.currentSlideIndex];
    if (!textarea || !slide) return false;
    const next = textarea.value.normalize("NFC");
    if ((slide.notes || "") === next) return false;
    const before = { notes: slide.notes };
    slide.notes = next;
    this.undoStack.push({ type: "slide-props", slideIndex: this.currentSlideIndex, before, after: { notes: next } });
    this.redoStack = [];
    this._syncUndoRedoState?.();
    this.options.onDocumentChange?.();
    return true;
  }

  closeNotesPage() {
    if (!this.notesPageOverlay) return false;
    this._commitNotesPageText();
    document.removeEventListener("keydown", this._notesPageKeyHandler);
    this.notesPageOverlay.remove();
    this.notesPageOverlay = null;
    this._notesPageKeyHandler = null;
    this.presentationView = "normal";
    try { globalCommandBus.updateState("slides.view.notesPage", { checked: false }); } catch (_) { /* chưa có bus */ }
    this.selectSlide(this.currentSlideIndex);
    const previous = this._notesPagePreviousFocused;
    this._notesPagePreviousFocused = null;
    if (previous && typeof previous.focus === "function" && previous.isConnected) { try { previous.focus(); } catch (_) { /* bỏ qua */ } }
    return true;
  }

  /** Dạng dàn bài: danh sách mọi trang với tiêu đề và nội dung sửa trực tiếp (PowerPoint: Chế độ xem > Dạng dàn bài). */
  openOutlineView() {
    if (this.outlineOverlay || typeof document === "undefined") return false;
    this._outlinePreviousFocused = document.activeElement;
    const overlay = document.createElement("div");
    overlay.className = "vno-outline-overlay";
    overlay.style.zIndex = "900";
    overlay.setAttribute("role", "dialog");
    overlay.setAttribute("aria-modal", "true");
    overlay.setAttribute("aria-label", t("slidesDialogs.outlineTitle", "Dạng dàn bài"));
    overlay.innerHTML = `
      <header class="vno-outline-header">
        <div><strong>${t("slidesDialogs.outlineTitle", "Dạng dàn bài")}</strong><span>${t("slidesDialogs.outlineHint", "Sửa tiêu đề và nội dung từng trang; Enter ở tiêu đề chuyển xuống nội dung, Ctrl+Enter thêm trang mới.")}</span></div>
        <button type="button" class="vno-outline-close" aria-label="${t("slidesDialogs.close", "Đóng")}" title="${t("slidesDialogs.close", "Đóng")} (Esc)">×</button>
      </header>
      <main class="vno-outline-list" aria-live="polite"></main>`;
    overlay.querySelector(".vno-outline-close").addEventListener("click", () => this.closeOutlineView());
    this._outlineKeyHandler = (event) => {
      if (event.key === "Escape") {
        event.preventDefault();
        this.closeOutlineView();
      } else if (event.key === "Tab") {
        trapFocus(overlay, event);
      }
    };
    document.addEventListener("keydown", this._outlineKeyHandler);
    document.body.appendChild(overlay);
    this.outlineOverlay = overlay;
    this.presentationView = "outline";
    this._renderOutlineList();
    try { globalCommandBus.updateState("slides.view.outline", { checked: true }); } catch (_) { /* chưa có bus */ }
    overlay.querySelector(`[data-outline-field="title"][data-slide-index="${this.currentSlideIndex}"]`)?.focus?.();
    return true;
  }

  closeOutlineView() {
    if (!this.outlineOverlay) return false;
    document.removeEventListener("keydown", this._outlineKeyHandler);
    this.outlineOverlay.remove();
    this.outlineOverlay = null;
    this._outlineKeyHandler = null;
    this.presentationView = "normal";
    try { globalCommandBus.updateState("slides.view.outline", { checked: false }); } catch (_) { /* chưa có bus */ }
    this.selectSlide(this.currentSlideIndex);
    this._renderThumbnails();
    const previous = this._outlinePreviousFocused;
    this._outlinePreviousFocused = null;
    if (previous && typeof previous.focus === "function" && previous.isConnected) { try { previous.focus(); } catch (_) { /* bỏ qua */ } }
    return true;
  }

  _renderOutlineList() {
    const list = this.outlineOverlay?.querySelector(".vno-outline-list");
    if (!list) return;
    list.innerHTML = "";
    this.slides.forEach((slide, index) => {
      const hasBody = (slide.layoutType || "title-content") !== "blank" && slide.layoutType !== "title-only";
      const row = document.createElement("section");
      row.className = `vno-outline-row${index === this.currentSlideIndex ? " is-current" : ""}`;
      row.innerHTML = `
        <button type="button" class="vno-outline-number" data-slide-index="${index}" aria-label="Trang chiếu ${index + 1}">${index + 1}</button>
        <div class="vno-outline-fields">
          <input type="text" class="vno-outline-title" data-outline-field="title" data-slide-index="${index}" aria-label="Tiêu đề trang chiếu ${index + 1}">
          ${hasBody ? `<textarea class="vno-outline-body" rows="3" data-outline-field="body" data-slide-index="${index}" aria-label="Nội dung trang chiếu ${index + 1}"></textarea>` : ""}
        </div>`;
      // Gán bằng thuộc tính value để chữ của người dùng không bao giờ bị hiểu là HTML.
      row.querySelector('[data-outline-field="title"]').value = slide.title || "";
      const bodyEl = row.querySelector('[data-outline-field="body"]');
      if (bodyEl) bodyEl.value = slide.body || "";
      list.appendChild(row);
    });
    list.onclick = (event) => {
      const number = event.target.closest?.(".vno-outline-number");
      if (!number) return;
      this.currentSlideIndex = Number(number.dataset.slideIndex);
      this._renderOutlineList();
      list.querySelector(`[data-outline-field="title"][data-slide-index="${this.currentSlideIndex}"]`)?.focus?.();
    };
    list.onchange = (event) => {
      const field = event.target.closest?.("[data-outline-field]");
      if (field) this._commitOutlineField(Number(field.dataset.slideIndex), field.dataset.outlineField, field.value);
    };
    list.onkeydown = (event) => {
      const field = event.target.closest?.("[data-outline-field]");
      if (!field) return;
      const index = Number(field.dataset.slideIndex);
      if (event.key === "Enter" && event.ctrlKey) {
        event.preventDefault();
        this._commitOutlineField(index, field.dataset.outlineField, field.value);
        this.addNewSlide();
        this._renderOutlineList();
        list.querySelector(`[data-outline-field="title"][data-slide-index="${index + 1}"]`)?.focus?.();
      } else if (event.key === "Enter" && field.dataset.outlineField === "title") {
        const body = list.querySelector(`[data-outline-field="body"][data-slide-index="${index}"]`);
        if (body) { event.preventDefault(); body.focus(); }
      }
    };
  }

  _commitOutlineField(index, key, value) {
    const slide = this.slides[index];
    if (!slide) return false;
    const next = String(value ?? "").normalize("NFC");
    if ((slide[key] || "") === next) return false;
    const htmlKey = key === "title" ? "titleHtml" : "bodyHtml";
    const before = { [key]: slide[key], [htmlKey]: slide[htmlKey] };
    slide[key] = next;
    delete slide[htmlKey]; // chữ đã đổi: bỏ bản HTML cũ để không hiện lại nội dung cũ
    const after = { [key]: slide[key], [htmlKey]: undefined };
    this.undoStack.push({ type: "slide-props", slideIndex: index, before, after });
    this.redoStack = [];
    this._syncUndoRedoState?.();
    this._renderThumbnails?.();
    this.options.onDocumentChange?.();
    return true;
  }

  openSlideSorter() {
    if (this.slideSorterOverlay || typeof document === "undefined") return false;
    this._slideSorterPreviousFocused = document.activeElement;
    const overlay = document.createElement("div");
    overlay.className = "vno-slide-sorter-overlay";
    // Keep shared dialogs (z-index 1000) interactive when opened from the sorter.
    overlay.style.zIndex = "900";
    overlay.setAttribute?.("role", "dialog");
    overlay.setAttribute?.("aria-modal", "true");
    overlay.setAttribute?.("aria-label", "Bộ sắp xếp trang chiếu");
    overlay.innerHTML = `
      <header class="vno-slide-sorter-header">
        <div><strong>Bộ sắp xếp trang chiếu</strong><span>Kéo và thả để thay đổi thứ tự</span></div>
        <button type="button" class="vno-slide-sorter-close" aria-label="Đóng bộ sắp xếp" title="Đóng (Esc)">×</button>
      </header>
      <main class="vno-slide-sorter-grid" aria-live="polite"></main>
    `;
    overlay.querySelector(".vno-slide-sorter-close")?.addEventListener("click", () => this.closeSlideSorter());
    this._slideSorterKeyHandler = (event) => {
      if (event.key === "Escape") {
        event.preventDefault();
        this.closeSlideSorter();
      } else if (event.key === "Tab") {
        trapFocus(overlay, event);
      }
    };
    document.addEventListener("keydown", this._slideSorterKeyHandler);
    document.body.appendChild(overlay);
    this.slideSorterOverlay = overlay;
    this.presentationView = "slideSorter";
    this._syncCommandStates();
    this._renderSlideSorterGrid();
    overlay.querySelector(".vno-slide-sorter-close")?.focus?.();
    return true;
  }

  closeSlideSorter() {
    if (!this.slideSorterOverlay) return false;
    if (this._slideSorterKeyHandler && typeof document !== "undefined") {
      document.removeEventListener("keydown", this._slideSorterKeyHandler);
    }
    this.slideSorterOverlay.remove();
    this.slideSorterOverlay = null;
    this._slideSorterKeyHandler = null;
    this.presentationView = "normal";
    this._syncCommandStates();
    if (this._slideSorterPreviousFocused && typeof this._slideSorterPreviousFocused.focus === "function") {
      try { this._slideSorterPreviousFocused.focus(); } catch (_) {}
      this._slideSorterPreviousFocused = null;
    }
    return true;
  }

  _renderSlideSorterGrid() {
    const grid = this.slideSorterOverlay?.querySelector(".vno-slide-sorter-grid");
    if (!grid) return;
    grid.innerHTML = "";
    const theme = this.masterTheme || {};
    const escapeHtml = (value) => String(value || "")
      .replaceAll("&", "&amp;")
      .replaceAll("<", "&lt;")
      .replaceAll(">", "&gt;")
      .replaceAll('"', "&quot;")
      .replaceAll("'", "&#39;");
    this.slides.forEach((slide, index) => {
      if (this._isSectionStart(index)) {
        const section = this._sectionAtSlide(index);
        if (section) grid.appendChild(this._createSectionHeaderEl(section, "sorter"));
      }
      if (slide.sectionId && this.collapsedSectionIds.has(slide.sectionId)) return;
      const item = document.createElement("article");
      item.className = `vno-slide-sorter-item ${index === this.currentSlideIndex ? "is-current" : ""}${slide.hidden ? " is-hidden" : ""}`;
      item.draggable = true;
      item.dataset.slideIndex = String(index);
      item.dataset.hidden = slide.hidden ? "true" : "false";
      item.tabIndex = 0;
      const hiddenAria = slide.hidden ? `, ${t("slidesDialogs.hiddenSlideAria", "Trang chiếu ẩn")}` : "";
      item.setAttribute?.("aria-label", `Trang chiếu ${index + 1}: ${slide.title || "Không có tiêu đề"}${hiddenAria}`);
      const timingLabel = typeof slide.rehearsedDuration === "number"
        ? `<div class="vno-slide-sorter-timing" title="Thời gian tập dượt đã lưu">⏱ ${Math.round(slide.rehearsedDuration)}s</div>`
        : "";
      const commentBadge = (slide.comments || []).length > 0
        ? `<div class="vno-slide-sorter-comments" title="${slide.comments.length} nhận xét">💬 ${slide.comments.length}</div>`
        : "";
      item.innerHTML = `
        <div class="vno-slide-sorter-number${slide.hidden ? " is-hidden-number" : ""}">${index + 1}${slide.hidden ? `<span class="vno-slide-sorter-hidden-mark" title="${t("slidesDialogs.hiddenSlideBadge", "Ẩn")}">⊘</span>` : ""}</div>
        ${timingLabel}
        ${commentBadge}
        <div class="vno-slide-sorter-preview" style="${this._slideSurfaceInlineStyle(slide)};font-family:${theme.fontFamily || "sans-serif"}">
          <div class="vno-slide-sorter-accent" style="background:${theme.accentColor || "#b53818"}"></div>
          <div class="vno-slide-sorter-title" style="color:${theme.titleColor || "#0f172a"}">${escapeHtml(slide.title || "Trang chiếu trống")}</div>
          <div class="vno-slide-sorter-body" style="color:${theme.bodyColor || "#475569"}">${escapeHtml(slide.body)}</div>
          ${(slide.shapes || []).map(shape => this._shapeSorterHtml(shape)).join("")}
        </div>
        <div class="vno-slide-sorter-actions">
          <button type="button" data-action="duplicate" title="Nhân đôi trang chiếu ${index + 1}" aria-label="Nhân đôi trang chiếu ${index + 1}">Nhân đôi</button>
          <button type="button" data-action="delete" title="Xóa trang chiếu ${index + 1}" aria-label="Xóa trang chiếu ${index + 1}" ${this.slides.length <= 1 ? "disabled" : ""}>Xóa</button>
        </div>`;

      item.addEventListener("keydown", (event) => {
        if (event.key === "Enter" || event.key === " ") {
          event.preventDefault();
          this.selectSlide(index);
          this.closeSlideSorter();
        } else if (event.key === "Delete" || event.key === "Backspace") {
          event.preventDefault();
          if (this.slides.length > 1) {
            this.selectSlide(index);
            this.deleteCurrentSlide(true, true);
            this._renderSlideSorterGrid();
            const nextIdx = Math.min(index, this.slides.length - 1);
            grid.querySelector(`[data-slide-index="${nextIdx}"]`)?.focus?.();
          }
        } else if ((event.ctrlKey || event.metaKey) && (event.key === "d" || event.key === "D")) {
          event.preventDefault();
          this.selectSlide(index);
          this.duplicateCurrentSlide(true, true);
          this._renderSlideSorterGrid();
          grid.querySelector(`[data-slide-index="${index + 1}"]`)?.focus?.();
        } else if ((event.ctrlKey || event.metaKey) && (event.key === "ArrowLeft" || event.key === "ArrowUp") && index > 0) {
          event.preventDefault();
          this.moveSlide(index, index - 1, true, this.slides[index - 1]?.sectionId || null);
          this._renderSlideSorterGrid();
          grid.querySelector(`[data-slide-index="${index - 1}"]`)?.focus?.();
        } else if ((event.ctrlKey || event.metaKey) && (event.key === "ArrowRight" || event.key === "ArrowDown") && index < this.slides.length - 1) {
          event.preventDefault();
          this.moveSlide(index, index + 1, true, this.slides[index + 1]?.sectionId || null);
          this._renderSlideSorterGrid();
          grid.querySelector(`[data-slide-index="${index + 1}"]`)?.focus?.();
        } else if (event.key === "ArrowLeft" && index > 0) {
          event.preventDefault();
          this.selectSlide(index - 1);
          grid.querySelector(`[data-slide-index="${index - 1}"]`)?.focus?.();
        } else if (event.key === "ArrowRight" && index < this.slides.length - 1) {
          event.preventDefault();
          this.selectSlide(index + 1);
          grid.querySelector(`[data-slide-index="${index + 1}"]`)?.focus?.();
        } else if (event.key === "Home" && this.slides.length > 0) {
          event.preventDefault();
          this.selectSlide(0);
          grid.querySelector('[data-slide-index="0"]')?.focus?.();
        } else if (event.key === "End" && this.slides.length > 0) {
          event.preventDefault();
          const lastIdx = this.slides.length - 1;
          this.selectSlide(lastIdx);
          grid.querySelector(`[data-slide-index="${lastIdx}"]`)?.focus?.();
        } else if (event.key === "ContextMenu" || (event.shiftKey && event.key === "F10")) {
          event.preventDefault();
          const rect = item.getBoundingClientRect?.() || { left: 100, top: 100 };
          this._openSlideSectionMenu(index, (rect.left || 0) + 24, (rect.top || 0) + 24);
        }
      });
      item.addEventListener("dragstart", (event) => {
        event.dataTransfer?.setData("text/plain", String(index));
        if (event.dataTransfer) event.dataTransfer.effectAllowed = "move";
        item.classList.add("is-dragging");
      });
      item.addEventListener("dragend", () => item.classList.remove("is-dragging"));
      item.addEventListener("contextmenu", (event) => {
        event.preventDefault();
        this._openSlideSectionMenu(index, event.clientX || 0, event.clientY || 0);
      });
      item.addEventListener("dragover", (event) => {
        event.preventDefault();
        if (event.dataTransfer) event.dataTransfer.dropEffect = "move";
      });
      item.addEventListener("drop", (event) => {
        event.preventDefault();
        const fromIndex = Number(event.dataTransfer?.getData("text/plain"));
        this.moveSlide(fromIndex, index, true, slide.sectionId || null);
      });
      item.addEventListener("dblclick", () => {
        this.selectSlide(index);
        this.closeSlideSorter();
      });
      item.querySelector('[data-action="duplicate"]')?.addEventListener("click", (event) => {
        event.stopPropagation();
        this.selectSlide(index);
        this.duplicateCurrentSlide(true, true);
        this._renderSlideSorterGrid();
      });
      item.querySelector('[data-action="delete"]')?.addEventListener("click", (event) => {
        event.stopPropagation();
        this.selectSlide(index);
        this.deleteCurrentSlide(true, true);
        this._renderSlideSorterGrid();
      });
      grid.appendChild(item);
    });
  }

  undo() {
    const activeEl = typeof document !== "undefined" ? document.activeElement : null;
    if (activeEl) {
      if ((activeEl === this.titleEl || this.titleEl?.contains?.(activeEl)) && this._titleNormalizer?._handleCtrlZ?.()) {
        this._syncEditableFieldsFromDom();
        this.options.onDocumentChange?.();
        this._renderThumbnails();
        return true;
      }
      if ((activeEl === this.bodyEl || this.bodyEl?.contains?.(activeEl)) && this._bodyNormalizer?._handleCtrlZ?.()) {
        this._syncEditableFieldsFromDom();
        this.options.onDocumentChange?.();
        this._renderThumbnails();
        return true;
      }
      if ((activeEl === this.body2El || this.body2El?.contains?.(activeEl)) && this._body2Normalizer?._handleCtrlZ?.()) {
        this._syncEditableFieldsFromDom();
        this.options.onDocumentChange?.();
        this._renderThumbnails();
        return true;
      }
      if ((activeEl === this.notesTextarea) && this._notesNormalizer?._handleCtrlZ?.()) {
        const s = this.slides[this.currentSlideIndex];
        if (s) {
          s.notes = this.notesTextarea.value.normalize("NFC");
          this._updateNotesCharCount();
        }
        return true;
      }
      const shapeTextEl = activeEl.closest?.("[data-shape-text-id]") || (activeEl.isContentEditable ? activeEl : null);
      if (shapeTextEl?._vnoNormalizer?._handleCtrlZ?.()) {
        return true;
      }
    }

    const result = this._undoImpl();
    this._syncUndoRedoState();
    return result;
  }

  _undoImpl() {
    if (this.undoStack.length === 0) return false;
    const action = this.undoStack.pop();
    if (action.type === "shape-action") {
      const shape = this.slides[action.slideIndex]?.shapes?.find(item => String(item.id) === String(action.shapeId));
      if (!shape) return false;
      for (const key of ["action", "href"]) {
        if (Object.prototype.hasOwnProperty.call(action.before, key)) shape[key] = action.before[key]; else delete shape[key];
      }
      this.redoStack.push(action);
      this._renderShapesLayer();
      return true;
    }
    if (action.type === "add") {
      const [removed] = this.slides.splice(action.index, 1);
      this.redoStack.push({ type: "delete", index: action.index, slide: removed });
      this.selectSlide(Math.max(0, action.index - 1));
      return true;
    } else if (action.type === "delete") {
      this.slides.splice(action.index, 0, action.slide);
      this.redoStack.push({ type: "add", index: action.index, slide: action.slide });
      this.selectSlide(action.index);
      return true;
    } else if (action.type === "layout") {
      const s = this.slides[action.index];
      if (s) {
        s.layoutType = action.oldLayout;
        this.redoStack.push({
          type: "layout",
          index: action.index,
          oldLayout: action.oldLayout,
          newLayout: action.newLayout
        });
        this.selectSlide(action.index);
        return true;
      }
    } else if (action.type === "move") {
      this.moveSlide(action.toIndex, action.fromIndex, false, action.oldSectionId);
      this.redoStack.push(action);
      return true;
    } else if (action.type === "comment-add" || action.type === "comment-delete" || action.type === "comment-resolve") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      slide.comments ||= [];
      if (action.type === "comment-resolve") {
        const comment = slide.comments.find(item => item.id === action.commentId);
        if (comment) comment.resolved = action.before;
      } else if (action.type === "comment-add") {
        const idx = slide.comments.findIndex(comment => comment.id === action.comment.id);
        if (idx >= 0) slide.comments.splice(idx, 1);
      } else {
        slide.comments.splice(Math.min(action.commentIndex, slide.comments.length), 0, { ...action.comment });
      }
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderCommentsUi();
      return true;
    } else if (action.type === "diagram-insert") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      const ids = new Set(action.shapes.map(shape => String(shape.id)));
      slide.shapes = (slide.shapes || []).filter(shape => !ids.has(String(shape.id)));
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "placeholder-text-edit") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      if (action.field === "title") {
        slide.title = action.before;
        if (action.beforeHtml) slide.titleHtml = action.beforeHtml;
        else delete slide.titleHtml;
      } else if (action.field === "body") {
        slide.body = action.before;
        if (action.beforeHtml) slide.bodyHtml = action.beforeHtml;
        else delete slide.bodyHtml;
      } else if (action.field === "body2") {
        slide.body2 = action.before;
        if (action.beforeHtml) slide.body2Html = action.beforeHtml;
        else delete slide.body2Html;
      }
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderThumbnails();
      this.options.onDocumentChange?.();
      return true;
    } else if (action.type === "shape-text-edit") {
      const shape = this.slides[action.slideIndex]?.shapes?.find(item => String(item.id) === String(action.shapeId));
      if (!shape) return false;
      shape.text = action.before;
      this.redoStack.push(action); this.selectSlide(action.slideIndex); this._renderShapesLayer(); return true;
    } else if (action.type === "shape-hyperlink") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      if (action.target === "title") {
        slide.titleHyperlink = action.before?.hyperlink;
        if (action.before?.text !== undefined) {
          slide.title = action.before.text;
          if (this.titleEl) this.titleEl.innerText = action.before.text;
        }
      } else {
        const shape = slide.shapes?.find(item => String(item.id) === String(action.shapeId));
        if (shape) {
          shape.hyperlink = action.before?.hyperlink;
          if (action.before?.text !== undefined) shape.text = action.before.text;
        }
      }
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      this._renderThumbnails?.();
      return true;
    } else if (action.type === "shape-format") {
      const shape = this.slides[action.slideIndex]?.shapes?.find(item => String(item.id) === String(action.shapeId));
      if (!shape) return false;
      for (const [key, value] of Object.entries(action.before || {})) { if (value === undefined) delete shape[key]; else shape[key] = value; }
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "text-format") {
      this.currentSlideIndex = action.slideIndex;
      this._restoreTextField(action.field, action.before, action.shapeId);
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "chart-edit") {
      const shape = this.slides[action.slideIndex]?.shapes?.find(item => String(item.id) === String(action.shapeId));
      if (!shape) return false;
      delete shape.series;
      Object.assign(shape, this._cloneShapes([action.before])[0]);
      this.redoStack.push(action); this.selectSlide(action.slideIndex); this._renderShapesLayer(); return true;
    } else if (action.type === "diagram-node-move") {
      const shape = this.slides[action.slideIndex]?.shapes?.find(item => String(item.id) === String(action.shapeId));
      if (!shape) return false;
      shape.x = action.from.x; shape.y = action.from.y;
      this.currentSlideIndex = action.slideIndex;
      this._updateDiagramConnectorsForNode(shape);
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "diagram-node-delete") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      slide.shapes ||= [];
      for (const item of [...action.shapes].sort((a, b) => a.index - b.index)) {
        slide.shapes.splice(Math.min(item.index, slide.shapes.length), 0, this._cloneShapes([item.shape])[0]);
      }
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "diagram-group-move") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      for (const item of action.shapes || []) {
        const shape = slide.shapes?.find(s => String(s.id) === String(item.id));
        if (shape) this._applyShapeGeometry(shape, item.from);
      }
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this.selectDiagramGroup(action.diagramGroupId);
      return true;
    } else if (action.type === "diagram-group-delete") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      slide.shapes ||= [];
      for (const item of [...action.shapes].sort((a, b) => a.index - b.index)) {
        slide.shapes.splice(Math.min(item.index, slide.shapes.length), 0, this._cloneShapes([item.shape])[0]);
      }
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this.selectDiagramGroup(action.diagramGroupId);
      return true;
    } else if (action.type === "shape-add" || action.type === "shape-delete") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      if (action.type === "shape-add") {
        const idx = slide.shapes.findIndex((sh) => String(sh.id) === String(action.shape.id));
        if (idx >= 0) slide.shapes.splice(idx, 1);
      } else {
        slide.shapes.push({ ...action.shape });
      }
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "master-theme") {
      this.applySlideMaster(action.before, false);
      this.redoStack.push(action);
      return true;
    } else if (action.type === "shape-move") {
      const shape = this.slides[action.slideIndex]?.shapes?.find(item => String(item.id) === String(action.shapeId));
      if (!shape) return false;
      shape.x = action.from.x; shape.y = action.from.y;
      this.currentSlideIndex = action.slideIndex;
      if (shape.diagramRole === "node") this._updateDiagramConnectorsForNode(shape);
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "shapes-move") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      action.moves.forEach(m => {
        const s = slide.shapes?.find(item => String(item.id) === String(m.shapeId));
        if (s) {
          s.x = m.from.x; s.y = m.from.y;
          if (s.diagramRole === "node") this._updateDiagramConnectorsForNode(s);
        }
      });
      this.redoStack.push(action);
      const prevSelected = new Set(this.selectedShapeIds || []);
      this.selectSlide(action.slideIndex);
      const restored = prevSelected.size > 0 ? prevSelected : new Set(action.moves.map(m => String(m.shapeId)));
      this.selectedShapeIds = restored;
      this.selectedTarget = Array.from(restored)[0] || null;
      this._updateSelectionUi();
      this._renderShapesLayer();
      return true;
    } else if (action.type === "shapes-text-style") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      action.changes.forEach(c => {
        const s = slide.shapes?.find(item => String(item.id) === String(c.shapeId));
        if (s) Object.assign(s, c.before);
      });
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "shapes-transform") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      for (const entry of action.entries || []) {
        const shape = slide.shapes?.find(item => String(item.id) === String(entry.shapeId));
        if (!shape) continue;
        const { shapeId: _shapeId, ...beforeGeometry } = entry.before;
        Object.assign(shape, beforeGeometry);
        const el = this.shapesLayer?.querySelector(`[data-shape-id="${shape.id}"]`);
        if (el) {
          el.style.left = `${shape.x}px`; el.style.top = `${shape.y}px`;
          el.style.width = `${shape.w}px`; el.style.height = `${shape.h}px`;
          el.style.transform = this._shapeTransformCss(shape);
        }
      }
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "shape-resize") {
      const shape = this.slides[action.slideIndex]?.shapes?.find(item => String(item.id) === String(action.shapeId));
      if (!shape) return false;
      shape.x = action.from.x; shape.y = action.from.y; shape.w = action.from.w; shape.h = action.from.h;
      this.currentSlideIndex = action.slideIndex;
      if (shape.diagramRole === "node") this._updateDiagramConnectorsForNode(shape);
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "shape-rotate") {
      const shape = this.slides[action.slideIndex]?.shapes?.find(item => String(item.id) === String(action.shapeId));
      if (!shape) return false;
      if (action.from !== undefined && action.from !== null) {
        shape.rotation = action.from;
      } else {
        delete shape.rotation;
      }
      this.currentSlideIndex = action.slideIndex;
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "shape-order") {
      if (!this._applyShapeOrder(action.slideIndex, action.before)) return false;
      this.redoStack.push(action);
      return true;
    } else if (action.type === "shape-meta") {
      if (!this._applyShapeMeta(action.slideIndex, action.shapeId, action.prop, action.from)) return false;
      this.redoStack.push(action);
      return true;
    } else if (action.type === "shapes-delete") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      slide.shapes ||= [];
      slide.shapes.push(...this._cloneShapes(action.shapes));
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "shapes-group") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      action.previousGroups.forEach(pg => {
        const s = slide.shapes?.find(item => String(item.id) === String(pg.shapeId));
        if (s) s.groupId = pg.groupId;
      });
      slide.groups = (slide.groups || []).filter(group => group.id !== action.groupId);
      for (const parent of action.previousGroupParents || []) {
        const group = slide.groups.find(item => item.id === parent.id);
        if (group) group.parentId = parent.parentId;
      }
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "shapes-ungroup") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      action.shapeIds.forEach(id => {
        const s = slide.shapes?.find(item => String(item.id) === String(id));
        if (s) s.groupId = action.groupId;
      });
      slide.groups ||= [];
      if (!slide.groups.some(group => group.id === action.groupId)) slide.groups.push({ id: action.groupId, parentId: null });
      for (const parent of action.previousChildParents || []) {
        const group = slide.groups.find(item => item.id === parent.id);
        if (group) group.parentId = parent.parentId;
      }
      this.redoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "slide-size") {
      this._restoreSlideSize(action.before);
      this.redoStack.push(action);
      return true;
    } else if (action.type === "hidden") {
      const slide = this.slides[action.index];
      if (!slide) return false;
      slide.hidden = action.before;
      this.redoStack.push(action);
      this.selectSlide(action.index);
      this._renderThumbnails();
      if (this.slideSorterOverlay) this._renderSlideSorterGrid();
      return true;
    } else if (action.type === "slide-background") {
      this._restoreSlideBackgrounds(action.before);
      this.redoStack.push(action);
      return true;
    } else if (action.type === "slide-transition") {
      this._restoreSlideTransitions(action.before);
      this.redoStack.push(action);
      return true;
    } else if (action.type === "slide-props") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      for (const [key, value] of Object.entries(action.before)) { if (value === undefined) delete slide[key]; else slide[key] = value; }
      this.redoStack.push(action);
      if (this.outlineOverlay) { this._renderOutlineList(); this._renderThumbnails?.(); }
      else if (this.notesPageOverlay) { this.currentSlideIndex = action.slideIndex; this._renderNotesPage(); }
      else this._selectSlideKeepingSelection(action.slideIndex);
      return true;
    } else if (action.type === "slide-prop") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      if (action.before === undefined) delete slide[action.key]; else slide[action.key] = action.before;
      this.redoStack.push(action);
      this._selectSlideKeepingSelection(action.slideIndex);
      return true;
    } else if (action.type === "shapes-style") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      for (const entry of action.entries) {
        const shape = (slide.shapes || []).find(item => String(item.id) === String(entry.shapeId));
        if (shape) for (const [key, value] of Object.entries(entry.before)) { if (value === undefined) delete shape[key]; else shape[key] = value; }
      }
      this.redoStack.push(action);
      this._renderShapesLayer();
      this._renderThumbnails();
      return true;
    } else if (action.type === "animations") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      this._restoreSlideAnimations(slide, action.before);
      this.redoStack.push(action);
      this._selectSlideKeepingSelection(action.slideIndex);
      this._renderShapesLayer();
      this._renderAnimationPane();
      return true;
    } else if (action.type === "find-replace") {
      this._restoreAllSlideTexts(action.before);
      this.redoStack.push(action);
      return true;
    } else if (action.type === "section-state") {
      this._restoreSectionState(action.before);
      this.redoStack.push(action);
      return true;
    }
    return false;
  }

  redo() {
    const result = this._redoImpl();
    this._syncUndoRedoState();
    return result;
  }

  _redoImpl() {
    if (this.redoStack.length === 0) return false;
    const action = this.redoStack.pop();
    if (action.type === "shape-action") {
      const shape = this.slides[action.slideIndex]?.shapes?.find(item => String(item.id) === String(action.shapeId));
      if (!shape) return false;
      for (const key of ["action", "href"]) {
        if (Object.prototype.hasOwnProperty.call(action.after, key)) shape[key] = action.after[key]; else delete shape[key];
      }
      this.undoStack.push(action);
      this._renderShapesLayer();
      return true;
    }
    if (action.type === "delete") {
      this.slides.splice(action.index, 0, action.slide);
      this.undoStack.push({ type: "add", index: action.index, slide: action.slide });
      this.selectSlide(action.index);
      return true;
    } else if (action.type === "add") {
      const [removed] = this.slides.splice(action.index, 1);
      this.undoStack.push({ type: "delete", index: action.index, slide: removed });
      this.selectSlide(Math.max(0, action.index - 1));
      return true;
    } else if (action.type === "layout") {
      const s = this.slides[action.index];
      if (s) {
        s.layoutType = action.newLayout;
        this.undoStack.push({
          type: "layout",
          index: action.index,
          oldLayout: action.oldLayout,
          newLayout: action.newLayout
        });
        this.selectSlide(action.index);
        return true;
      }
    } else if (action.type === "move") {
      this.moveSlide(action.fromIndex, action.toIndex, false, action.newSectionId);
      this.undoStack.push(action);
      return true;
    } else if (action.type === "comment-add" || action.type === "comment-delete" || action.type === "comment-resolve") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      slide.comments ||= [];
      if (action.type === "comment-resolve") {
        const comment = slide.comments.find(item => item.id === action.commentId);
        if (comment) comment.resolved = action.after;
      } else if (action.type === "comment-add") {
        slide.comments.splice(Math.min(action.commentIndex, slide.comments.length), 0, { ...action.comment });
      } else {
        const idx = slide.comments.findIndex(comment => comment.id === action.comment.id);
        if (idx >= 0) slide.comments.splice(idx, 1);
      }
      this.undoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderCommentsUi();
      return true;
    } else if (action.type === "diagram-insert") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      const existing = new Set((slide.shapes || []).map(shape => String(shape.id)));
      slide.shapes ||= [];
      slide.shapes.push(...this._cloneShapes(action.shapes.filter(shape => !existing.has(String(shape.id)))));
      this.undoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "placeholder-text-edit") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      if (action.field === "title") {
        slide.title = action.after;
        if (action.afterHtml) slide.titleHtml = action.afterHtml;
        else delete slide.titleHtml;
      } else if (action.field === "body") {
        slide.body = action.after;
        if (action.afterHtml) slide.bodyHtml = action.afterHtml;
        else delete slide.bodyHtml;
      } else if (action.field === "body2") {
        slide.body2 = action.after;
        if (action.afterHtml) slide.body2Html = action.afterHtml;
        else delete slide.body2Html;
      }
      this.undoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderThumbnails();
      this.options.onDocumentChange?.();
      return true;
    } else if (action.type === "shape-text-edit") {
      const shape = this.slides[action.slideIndex]?.shapes?.find(item => String(item.id) === String(action.shapeId));
      if (!shape) return false;
      shape.text = action.after;
      this.undoStack.push(action); this.selectSlide(action.slideIndex); this._renderShapesLayer(); return true;
    } else if (action.type === "shape-hyperlink") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      if (action.target === "title") {
        slide.titleHyperlink = action.after?.hyperlink;
        if (action.after?.text !== undefined) {
          slide.title = action.after.text;
          if (this.titleEl) this.titleEl.innerText = action.after.text;
        }
      } else {
        const shape = slide.shapes?.find(item => String(item.id) === String(action.shapeId));
        if (shape) {
          shape.hyperlink = action.after?.hyperlink;
          if (action.after?.text !== undefined) shape.text = action.after.text;
        }
      }
      this.undoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      this._renderThumbnails?.();
      return true;
    } else if (action.type === "shape-format") {
      const shape = this.slides[action.slideIndex]?.shapes?.find(item => String(item.id) === String(action.shapeId));
      if (!shape) return false;
      for (const [key, value] of Object.entries(action.after || {})) { if (value === undefined) delete shape[key]; else shape[key] = value; }
      this.undoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "text-format") {
      this.currentSlideIndex = action.slideIndex;
      this._restoreTextField(action.field, action.after, action.shapeId);
      this.undoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "chart-edit") {
      const shape = this.slides[action.slideIndex]?.shapes?.find(item => String(item.id) === String(action.shapeId));
      if (!shape) return false;
      delete shape.series;
      Object.assign(shape, this._cloneShapes([action.after])[0]);
      this.undoStack.push(action); this.selectSlide(action.slideIndex); this._renderShapesLayer(); return true;
    } else if (action.type === "diagram-node-move") {
      const shape = this.slides[action.slideIndex]?.shapes?.find(item => String(item.id) === String(action.shapeId));
      if (!shape) return false;
      shape.x = action.to.x; shape.y = action.to.y;
      this.currentSlideIndex = action.slideIndex;
      this._updateDiagramConnectorsForNode(shape);
      this.undoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "diagram-node-delete") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      const ids = new Set(action.shapes.map(item => String(item.shape.id)));
      slide.shapes = (slide.shapes || []).filter(item => !ids.has(String(item.id)));
      this.undoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "diagram-group-move") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      for (const item of action.shapes || []) {
        const shape = slide.shapes?.find(s => String(s.id) === String(item.id));
        if (shape) this._applyShapeGeometry(shape, item.to);
      }
      this.undoStack.push(action);
      this.selectSlide(action.slideIndex);
      this.selectDiagramGroup(action.diagramGroupId);
      return true;
    } else if (action.type === "diagram-group-delete") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      const ids = new Set(action.shapes.map(item => String(item.shape.id)));
      slide.shapes = (slide.shapes || []).filter(item => !ids.has(String(item.id)));
      this.undoStack.push(action);
      this.diagramGroupSelectionId = null;
      this.selectedShapeIds = new Set();
      this.selectedTarget = null;
      this.selectSlide(action.slideIndex);
      return true;
    } else if (action.type === "shape-add" || action.type === "shape-delete") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      if (action.type === "shape-add") {
        slide.shapes.push({ ...action.shape });
      } else {
        const idx = slide.shapes.findIndex((sh) => String(sh.id) === String(action.shape.id));
        if (idx >= 0) slide.shapes.splice(idx, 1);
      }
      this.undoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "master-theme") {
      this.applySlideMaster(action.after, false);
      this.undoStack.push(action);
      return true;
    } else if (action.type === "shape-move") {
      const shape = this.slides[action.slideIndex]?.shapes?.find(item => String(item.id) === String(action.shapeId));
      if (!shape) return false;
      shape.x = action.to.x; shape.y = action.to.y;
      this.currentSlideIndex = action.slideIndex;
      if (shape.diagramRole === "node") this._updateDiagramConnectorsForNode(shape);
      this.undoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "shapes-move") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      action.moves.forEach(m => {
        const s = slide.shapes?.find(item => String(item.id) === String(m.shapeId));
        if (s) {
          s.x = m.to.x; s.y = m.to.y;
          if (s.diagramRole === "node") this._updateDiagramConnectorsForNode(s);
        }
      });
      this.undoStack.push(action);
      const prevSelected = new Set(this.selectedShapeIds || []);
      this.selectSlide(action.slideIndex);
      const restored = prevSelected.size > 0 ? prevSelected : new Set(action.moves.map(m => String(m.shapeId)));
      this.selectedShapeIds = restored;
      this.selectedTarget = Array.from(restored)[0] || null;
      this._updateSelectionUi();
      this._renderShapesLayer();
      return true;
    } else if (action.type === "shapes-text-style") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      action.changes.forEach(c => {
        const s = slide.shapes?.find(item => String(item.id) === String(c.shapeId));
        if (s) Object.assign(s, c.after);
      });
      this.undoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "shapes-transform") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      for (const entry of action.entries || []) {
        const shape = slide.shapes?.find(item => String(item.id) === String(entry.shapeId));
        if (!shape) continue;
        const { shapeId: _shapeId, ...afterGeometry } = entry.after;
        Object.assign(shape, afterGeometry);
        const el = this.shapesLayer?.querySelector(`[data-shape-id="${shape.id}"]`);
        if (el) {
          el.style.left = `${shape.x}px`; el.style.top = `${shape.y}px`;
          el.style.width = `${shape.w}px`; el.style.height = `${shape.h}px`;
          el.style.transform = this._shapeTransformCss(shape);
        }
      }
      this.undoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "shape-resize") {
      const shape = this.slides[action.slideIndex]?.shapes?.find(item => String(item.id) === String(action.shapeId));
      if (!shape) return false;
      shape.x = action.to.x; shape.y = action.to.y; shape.w = action.to.w; shape.h = action.to.h;
      this.currentSlideIndex = action.slideIndex;
      if (shape.diagramRole === "node") this._updateDiagramConnectorsForNode(shape);
      this.undoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "shape-rotate") {
      const shape = this.slides[action.slideIndex]?.shapes?.find(item => String(item.id) === String(action.shapeId));
      if (!shape) return false;
      if (action.to !== undefined && action.to !== null) {
        shape.rotation = action.to;
      } else {
        delete shape.rotation;
      }
      this.currentSlideIndex = action.slideIndex;
      this.undoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "shape-order") {
      if (!this._applyShapeOrder(action.slideIndex, action.after)) return false;
      this.undoStack.push(action);
      return true;
    } else if (action.type === "shape-meta") {
      if (!this._applyShapeMeta(action.slideIndex, action.shapeId, action.prop, action.to)) return false;
      this.undoStack.push(action);
      return true;
    } else if (action.type === "shapes-delete") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      const ids = new Set(action.shapes.map(s => String(s.id)));
      slide.shapes = (slide.shapes || []).filter(s => !ids.has(String(s.id)));
      this.undoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "shapes-group") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      slide.groups ||= [];
      for (const parent of action.previousGroupParents || []) {
        const group = slide.groups.find(item => item.id === parent.id);
        if (group) group.parentId = action.groupId;
      }
      if (!slide.groups.some(group => group.id === action.groupId)) slide.groups.push({ id: action.groupId, parentId: null });
      action.newShapeIds?.forEach(id => {
        const shape = slide.shapes?.find(item => String(item.id) === String(id));
        if (shape) shape.groupId = action.groupId;
      });
      action.previousGroups.forEach(pg => {
        const s = slide.shapes?.find(item => String(item.id) === String(pg.shapeId));
        if (s && pg.groupId) s.groupId = pg.groupId;
      });
      this.undoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "shapes-ungroup") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      action.shapeIds.forEach(id => {
        const s = slide.shapes?.find(item => String(item.id) === String(id));
        if (s) s.groupId = null;
      });
      for (const group of slide.groups || []) {
        if (group.parentId === action.groupId) group.parentId = null;
      }
      slide.groups = (slide.groups || []).filter(group => group.id !== action.groupId);
      this.undoStack.push(action);
      this.selectSlide(action.slideIndex);
      this._renderShapesLayer();
      return true;
    } else if (action.type === "slide-size") {
      this._restoreSlideSize(action.after);
      this.undoStack.push(action);
      return true;
    } else if (action.type === "hidden") {
      const slide = this.slides[action.index];
      if (!slide) return false;
      slide.hidden = action.after;
      this.undoStack.push(action);
      this.selectSlide(action.index);
      this._renderThumbnails();
      if (this.slideSorterOverlay) this._renderSlideSorterGrid();
      return true;
    } else if (action.type === "slide-background") {
      this._restoreSlideBackgrounds(action.after);
      this.undoStack.push(action);
      return true;
    } else if (action.type === "slide-transition") {
      this._restoreSlideTransitions(action.after);
      this.undoStack.push(action);
      return true;
    } else if (action.type === "slide-props") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      for (const [key, value] of Object.entries(action.after)) { if (value === undefined) delete slide[key]; else slide[key] = value; }
      this.undoStack.push(action);
      if (this.outlineOverlay) { this._renderOutlineList(); this._renderThumbnails?.(); }
      else if (this.notesPageOverlay) { this.currentSlideIndex = action.slideIndex; this._renderNotesPage(); }
      else this._selectSlideKeepingSelection(action.slideIndex);
      return true;
    } else if (action.type === "slide-prop") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      if (action.after === undefined) delete slide[action.key]; else slide[action.key] = action.after;
      this.undoStack.push(action);
      this._selectSlideKeepingSelection(action.slideIndex);
      return true;
    } else if (action.type === "shapes-style") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      for (const entry of action.entries) {
        const shape = (slide.shapes || []).find(item => String(item.id) === String(entry.shapeId));
        if (shape) for (const [key, value] of Object.entries(entry.after)) { if (value === undefined) delete shape[key]; else shape[key] = value; }
      }
      this.undoStack.push(action);
      this._renderShapesLayer();
      this._renderThumbnails();
      return true;
    } else if (action.type === "animations") {
      const slide = this.slides[action.slideIndex];
      if (!slide) return false;
      this._restoreSlideAnimations(slide, action.after);
      this.undoStack.push(action);
      this._selectSlideKeepingSelection(action.slideIndex);
      this._renderShapesLayer();
      this._renderAnimationPane();
      return true;
    } else if (action.type === "find-replace") {
      this._restoreAllSlideTexts(action.after);
      this.undoStack.push(action);
      return true;
    } else if (action.type === "section-state") {
      this._restoreSectionState(action.after);
      this.undoStack.push(action);
      return true;
    }
    return false;
  }

  _createCommentsPanel(stage) {
    const panel = document.createElement("aside");
    panel.className = "vno-slide-comments-panel";
    panel.hidden = true;
    panel.setAttribute?.("role", "region");
    panel.setAttribute?.("aria-label", t("slidesDialogs.commentsLabel"));
    panel.innerHTML = `
      <header><strong>${t("slidesDialogs.commentsLabel")}</strong><button type="button" data-comment-close aria-label="${t("slidesDialogs.close")}">×</button></header>
      <div class="vno-slide-comments-list" aria-live="polite"></div>
      <label class="vno-slide-comment-compose">${t("slidesDialogs.newComment")}
        <textarea rows="3" placeholder="${t("slidesDialogs.commentPlaceholder")}" aria-label="${t("slidesDialogs.newComment")}"></textarea>
      </label>
      <button type="button" class="vno-slide-comment-add">${t("slidesDialogs.addComment")}</button>`;
    panel.querySelector("[data-comment-close]")?.addEventListener("click", () => this.closeCommentsPanel());
    panel.querySelector(".vno-slide-comment-add")?.addEventListener("click", () => {
      const input = panel.querySelector("textarea");
      if (this.addComment(input?.value || "")) input.value = "";
    });
    panel.querySelector("textarea")?.addEventListener("keydown", event => {
      if ((event.ctrlKey || event.metaKey) && event.key === "Enter") {
        event.preventDefault();
        panel.querySelector(".vno-slide-comment-add")?.click();
      }
    });
    stage.appendChild(panel);
    this.commentPanelEl = panel;
  }

  openCommentsPanel(focusInput = true) {
    if (!this.commentPanelEl) return false;
    this._commentsPreviousFocused = document.activeElement;
    this.commentPanelEl.hidden = false;
    try { globalCommandBus.updateState("slides.review.toggleComments", { checked: true }); } catch (_) { /* chưa có bus */ }
    this._renderCommentsUi();
    if (focusInput) this.commentPanelEl.querySelector("textarea")?.focus?.();
    if (!this._commentsEscapeHandler && typeof document !== "undefined") {
      this._commentsEscapeHandler = (event) => {
        if (event.key === "Escape" && this.commentPanelEl && !this.commentPanelEl.hidden) {
          event.preventDefault();
          this.closeCommentsPanel();
        }
      };
      document.addEventListener("keydown", this._commentsEscapeHandler);
    }
    return true;
  }

  closeCommentsPanel() {
    if (!this.commentPanelEl) return false;
    this.commentPanelEl.hidden = true;
    try { globalCommandBus.updateState("slides.review.toggleComments", { checked: false }); } catch (_) { /* chưa có bus */ }
    if (this._commentsEscapeHandler && typeof document !== "undefined") {
      document.removeEventListener("keydown", this._commentsEscapeHandler);
      this._commentsEscapeHandler = null;
    }
    if (this._commentsPreviousFocused && typeof this._commentsPreviousFocused.focus === "function") {
      try { this._commentsPreviousFocused.focus(); } catch (_) {}
      this._commentsPreviousFocused = null;
    }
    return true;
  }

  addComment(text, author = "Người dùng") {
    const cleanText = String(text || "").trim();
    const slide = this.slides[this.currentSlideIndex];
    if (!slide || !cleanText) return false;
    slide.comments ||= [];
    const comment = {
      id: `comment-${Date.now()}-${Math.random().toString(36).slice(2, 8)}`,
      text: cleanText,
      author: String(author || "Người dùng"),
      timestamp: new Date().toISOString()
    };
    const commentIndex = slide.comments.length;
    slide.comments.push(comment);
    this.undoStack.push({ type: "comment-add", slideIndex: this.currentSlideIndex, comment: { ...comment }, commentIndex });
    this.redoStack = [];
    this._syncUndoRedoState();
    this._renderCommentsUi();
    return comment;
  }

  deleteComment(commentId) {
    const slide = this.slides[this.currentSlideIndex];
    const commentIndex = (slide?.comments || []).findIndex(comment => comment.id === commentId);
    if (!slide || commentIndex < 0) return false;
    const [comment] = slide.comments.splice(commentIndex, 1);
    this.undoStack.push({ type: "comment-delete", slideIndex: this.currentSlideIndex, comment: { ...comment }, commentIndex });
    this.redoStack = [];
    this._syncUndoRedoState();
    this._renderCommentsUi();
    return true;
  }

  _listComments() {
    return this.slides.flatMap((slide, slideIndex) => (slide.comments || []).map(comment => ({ slideIndex, comment })));
  }

  focusComment(entry) {
    if (!entry) return false;
    this.selectSlide(entry.slideIndex);
    this.activeCommentId = entry.comment.id;
    this.openCommentsPanel(false);
    this._renderCommentsUi();
    this.commentPanelEl?.querySelector?.(`[data-comment-id="${entry.comment.id}"]`)?.scrollIntoView?.({ block: "nearest" });
    return entry.comment;
  }

  nextComment() {
    const comments = this._listComments();
    if (!comments.length) return false;
    const index = comments.findIndex(entry => entry.comment.id === this.activeCommentId);
    return this.focusComment(comments[(index + 1) % comments.length]);
  }

  previousComment() {
    const comments = this._listComments();
    if (!comments.length) return false;
    const index = comments.findIndex(entry => entry.comment.id === this.activeCommentId);
    return this.focusComment(comments[index <= 0 ? comments.length - 1 : index - 1]);
  }

  deleteActiveComment() {
    const entry = this._listComments().find(item => item.comment.id === this.activeCommentId) || this._listComments()[0];
    if (!entry) return false;
    if (entry.slideIndex !== this.currentSlideIndex) this.selectSlide(entry.slideIndex);
    return this.deleteComment(entry.comment.id);
  }

  toggleActiveCommentResolved() {
    const entry = this._listComments().find(item => item.comment.id === this.activeCommentId) || this._listComments()[0];
    if (!entry) return false;
    const before = !!entry.comment.resolved;
    entry.comment.resolved = !before;
    this.activeCommentId = entry.comment.id;
    this.undoStack.push({ type: "comment-resolve", slideIndex: entry.slideIndex, commentId: entry.comment.id, before, after: !before });
    this.redoStack = [];
    this._syncUndoRedoState();
    this.focusComment(entry);
    return true;
  }

  _renderCommentsUi() {
    const comments = this.slides[this.currentSlideIndex]?.comments || [];
    if (this.commentButtonEl) {
      this.commentButtonEl.hidden = comments.length === 0;
      const count = this.commentButtonEl.querySelector("strong");
      if (count) count.textContent = String(comments.length);
    }
    const list = this.commentPanelEl?.querySelector(".vno-slide-comments-list");
    if (list) {
      list.innerHTML = "";
      if (!comments.length) {
        const empty = document.createElement("p");
        empty.className = "vno-slide-comments-empty";
        empty.textContent = "Trang chiếu này chưa có nhận xét.";
        list.appendChild(empty);
      }
      comments.forEach(comment => {
        const item = document.createElement("article");
        item.className = `vno-slide-comment-item${comment.id === this.activeCommentId ? " is-active" : ""}${comment.resolved ? " is-resolved" : ""}`;
        item.dataset.commentId = comment.id;
        item.tabIndex = 0;
        item.addEventListener("click", () => { this.activeCommentId = comment.id; this._renderCommentsUi(); });
        const meta = document.createElement("div");
        meta.className = "vno-slide-comment-meta";
        const identity = document.createElement("span");
        identity.textContent = `${comment.author} · ${new Date(comment.timestamp).toLocaleString("vi-VN")}`;
        const remove = document.createElement("button");
        remove.type = "button";
        remove.textContent = "Xóa";
        remove.setAttribute?.("aria-label", `Xóa nhận xét của ${comment.author}`);
        remove.addEventListener("click", () => this.deleteComment(comment.id));
        meta.append(identity, remove);
        const body = document.createElement("p");
        body.textContent = comment.text;
        item.append(meta, body);
        list.appendChild(item);
      });
    }
    this._renderThumbnails();
    this._renderSlideSorterGrid();
    this._syncCommandStates();
  }

  /** Biến thể chủ đề (Thiết kế > Biến thể): đổi riêng bảng màu hoặc phông của chủ đề hiện tại, hoàn tác được. */
  applyThemeVariant(kind, id) {
    const colors = {
      blue: { titleColor: "#1e3a8a", bodyColor: "#334155", accentColor: "#2563eb", bgColor: "#f8fafc" },
      green: { titleColor: "#14532d", bodyColor: "#1f2937", accentColor: "#16a34a", bgColor: "#f0fdf4" },
      orange: { titleColor: "#9a3412", bodyColor: "#431407", accentColor: "#f97316", bgColor: "#fff7ed" },
      purple: { titleColor: "#581c87", bodyColor: "#3b0764", accentColor: "#9333ea", bgColor: "#faf5ff" },
      red: { titleColor: "#7f1d1d", bodyColor: "#450a0a", accentColor: "#dc2626", bgColor: "#fef2f2" },
      slate: { titleColor: "#0f172a", bodyColor: "#334155", accentColor: "#64748b", bgColor: "#f1f5f9" },
      dark: { titleColor: "#f8fafc", bodyColor: "#e2e8f0", accentColor: "#38bdf8", bgColor: "#0f172a" }
    };
    const fonts = {
      segoe: "'Segoe UI', sans-serif", arial: "Arial, sans-serif", times: "'Times New Roman', serif",
      georgia: "Georgia, serif", verdana: "Verdana, sans-serif", tahoma: "Tahoma, sans-serif"
    };
    const patch = kind === "colors" ? colors[id] : (kind === "fonts" && fonts[id] ? { fontFamily: fonts[id] } : null);
    if (!patch) return false;
    return this.applySlideMaster(patch, true);
  }

  applySlideMaster(themeConfig, recordHistory = false) {
    if (!themeConfig) return false;
    if (typeof themeConfig === "string") {
      const found = SLIDE_MASTER_THEMES.find(t => t.id === themeConfig);
      if (found) themeConfig = found;
      else return false;
    }
    if (themeConfig.id && !themeConfig.themeId) {
      themeConfig = { ...themeConfig, themeId: themeConfig.id };
    }
    // SLIDES-2-3110 a: chủ đề đọc lại từ tệp PPTX do 3T lưu chỉ mang tên (ID hoặc tên hiển thị) + bảng màu →
    // nhận lại đúng chủ đề VN để thư viện Thiết kế đánh dấu đúng ô (không trộn logo/phông của chủ đề mẫu).
    if (!themeConfig.themeId && themeConfig.name) {
      const known = SLIDE_MASTER_THEMES.find(t => t.id === themeConfig.name || t.name === themeConfig.name);
      if (known) themeConfig = { ...themeConfig, themeId: known.id };
    }

    // Có chủ đề được nạp từ tệp hoặc do người dùng chọn: từ giờ chủ đề này mới được ghi vào tệp khi lưu.
    this._masterThemeTouched = true;
    const previousTheme = { ...this.masterTheme };
    this.masterTheme = { ...this.masterTheme, ...themeConfig };
    if (recordHistory && JSON.stringify(previousTheme) !== JSON.stringify(this.masterTheme)) {
      this.undoStack.push({ type: "master-theme", before: previousTheme, after: { ...this.masterTheme } });
      this.redoStack = [];
      this._syncUndoRedoState();
    }

    if (this.canvasEl) {
      this.canvasEl.style.fontFamily = this.masterTheme.fontFamily;
      this.canvasEl.style.backgroundColor = this.masterTheme.bgColor;
      this._applySlideSurface();
    }
    if (this.titleEl) {
      this.titleEl.style.color = this.masterTheme.titleColor;
      this.titleEl.style.fontFamily = this.masterTheme.fontFamily;
    }
    if (this.bodyEl) {
      this.bodyEl.style.color = this.masterTheme.bodyColor || "#334155";
      this.bodyEl.style.fontFamily = this.masterTheme.fontFamily;
    }
    if (this.body2El) {
      this.body2El.style.color = this.masterTheme.bodyColor || "#334155";
      this.body2El.style.fontFamily = this.masterTheme.fontFamily;
    }
    if (this.masterAccentEl) {
      this.masterAccentEl.style.background = this.masterTheme.accentColor;
    }
    if (this.masterLogoEl) {
      this.masterLogoEl.textContent = this.masterTheme.logoText || "";
      this.masterLogoEl.style.color = this.masterTheme.accentColor;
    }
    if (this.masterFooterEl) {
      this.masterFooterEl.style.color = this.masterTheme.bodyColor || "#64748b";
    }
    this._renderHeaderFooter();

    this._renderThumbnails();
    this._renderSlideSorterGrid();
    return true;
  }

  _cloneBackground(background) {
    if (!background) return null;
    try { return JSON.parse(JSON.stringify(background)); } catch { return { ...background }; }
  }

  _slideSurfaceCss(slide) {
    const isImported = Boolean(this.imported || slide?.imported);
    const theme = this.masterTheme || {};
    const fallback = (!isImported && theme.bgColor) ? theme.bgColor : "#ffffff";
    const bg = slide?.background;
    if (!bg || bg.type === "none") {
      return { backgroundColor: fallback, backgroundImage: "none", backgroundSize: "", backgroundPosition: "", backgroundRepeat: "" };
    }
    if (bg.type === "solid") {
      return { backgroundColor: bg.color || fallback, backgroundImage: "none", backgroundSize: "", backgroundPosition: "", backgroundRepeat: "" };
    }
    if (bg.type === "gradient") {
      const from = bg.gradient?.from || "#1e3a8a";
      const to = bg.gradient?.to || "#ffffff";
      const angle = bg.gradient?.direction === "vertical" ? 180 : 90;
      return { backgroundColor: from, backgroundImage: `linear-gradient(${angle}deg, ${from}, ${to})`, backgroundSize: "", backgroundPosition: "", backgroundRepeat: "" };
    }
    if (bg.type === "picture" && bg.picture) {
      return { backgroundColor: fallback, backgroundImage: `url("${bg.picture}")`, backgroundSize: "cover", backgroundPosition: "center", backgroundRepeat: "no-repeat" };
    }
    return { backgroundColor: fallback, backgroundImage: "none", backgroundSize: "", backgroundPosition: "", backgroundRepeat: "" };
  }

  _slideSurfaceInlineStyle(slide) {
    const css = this._slideSurfaceCss(slide);
    const parts = [`background-color:${css.backgroundColor}`];
    if (css.backgroundImage && css.backgroundImage !== "none") {
      parts.push(`background-image:${css.backgroundImage}`);
      if (css.backgroundSize) parts.push(`background-size:${css.backgroundSize}`);
      if (css.backgroundPosition) parts.push(`background-position:${css.backgroundPosition}`);
      if (css.backgroundRepeat) parts.push(`background-repeat:${css.backgroundRepeat}`);
    }
    return parts.join(";");
  }

  _applySurfaceToElement(el, slide) {
    if (!el?.style) return;
    const css = this._slideSurfaceCss(slide);
    el.style.backgroundColor = css.backgroundColor;
    el.style.backgroundImage = css.backgroundImage;
    el.style.backgroundSize = css.backgroundSize || "";
    el.style.backgroundPosition = css.backgroundPosition || "";
    el.style.backgroundRepeat = css.backgroundRepeat || "";
  }

  _applySlideSurface() {
    this._applySurfaceToElement(this.canvasEl, this.slides[this.currentSlideIndex]);
  }

  _restoreSlideBackgrounds(entries) {
    for (const item of entries || []) {
      const slide = this.slides[item.index];
      if (!slide) continue;
      if (item.background) slide.background = this._cloneBackground(item.background);
      else delete slide.background;
    }
    this._applySlideSurface();
    this._renderThumbnails();
    if (this.slideSorterOverlay) this._renderSlideSorterGrid();
  }

  applySlideBackground(background, { applyAll = false, recordUndo = true } = {}) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    const next = background && background.type && background.type !== "none" ? this._cloneBackground(background) : null;
    const indices = applyAll ? this.slides.map((_, index) => index) : [this.currentSlideIndex];
    const before = indices.map((index) => ({ index, background: this._cloneBackground(this.slides[index]?.background) }));
    for (const index of indices) {
      if (!this.slides[index]) continue;
      if (next) this.slides[index].background = this._cloneBackground(next);
      else delete this.slides[index].background;
    }
    const after = indices.map((index) => ({ index, background: this._cloneBackground(this.slides[index]?.background) }));
    if (recordUndo) {
      this.undoStack.push({ type: "slide-background", before, after });
      this.redoStack = [];
      this._syncUndoRedoState();
    }
    this._applySlideSurface();
    this._renderThumbnails();
    if (this.slideSorterOverlay) this._renderSlideSorterGrid();
    return true;
  }

  showFormatBackgroundDialog() {
    if (typeof document === "undefined" || !document.createElement) return Promise.resolve(false);
    return new Promise((resolve) => {
      const previousFocused = document.activeElement;
      const current = this._cloneBackground(this.slides[this.currentSlideIndex]?.background) || {
        type: "solid",
        color: this.masterTheme?.bgColor || "#f8fafc"
      };
      const overlay = document.createElement("div");
      overlay.className = "vno-dialog-overlay vno-format-background-dialog";
      overlay.dataset.dialog = "slides-format-background";
      const solidColor = current.type === "solid" ? (current.color || "#1e3a8a") : "#1e3a8a";
      const from = current.gradient?.from || "#1e3a8a";
      const to = current.gradient?.to || "#ffffff";
      const direction = current.gradient?.direction === "vertical" ? "vertical" : "horizontal";
      overlay.innerHTML = `
        <div class="vno-dialog-box" style="width:520px; max-width: calc(100vw - 32px);" role="dialog" aria-modal="true" aria-labelledby="vno-format-bg-title">
          <div class="vno-dialog-header">
            <span id="vno-format-bg-title">${t("slidesDialogs.formatBackgroundTitle", "Định dạng nền")}</span>
            <button type="button" class="vno-btn vno-dialog-close-btn" aria-label="${t("slidesDialogs.close")}">&times;</button>
          </div>
          <div class="vno-dialog-body" style="display:flex;flex-direction:column;gap:12px;">
            <p style="margin:0;font-size:12px;color:var(--vno-text-secondary)">${t("slidesDialogs.formatBackgroundHint")}</p>
            <div role="radiogroup" aria-label="${t("slidesDialogs.formatBackgroundTitle")}" style="display:flex;gap:8px;flex-wrap:wrap;">
              <label><input type="radio" name="vno-bg-type" value="solid" ${current.type !== "gradient" && current.type !== "picture" ? "checked" : ""}> ${t("slidesDialogs.formatBackgroundSolid")}</label>
              <label><input type="radio" name="vno-bg-type" value="gradient" ${current.type === "gradient" ? "checked" : ""}> ${t("slidesDialogs.formatBackgroundGradient")}</label>
              <label><input type="radio" name="vno-bg-type" value="picture" ${current.type === "picture" ? "checked" : ""}> ${t("slidesDialogs.formatBackgroundPicture")}</label>
            </div>
            <div data-bg-panel="solid" style="display:flex;align-items:center;gap:8px;">
              <label for="vno-bg-solid">${t("slidesDialogs.formatBackgroundColor")}</label>
              <input id="vno-bg-solid" type="color" value="${this._escapeHtml(solidColor)}" aria-label="${t("slidesDialogs.formatBackgroundColor")}">
            </div>
            <div data-bg-panel="gradient" style="display:flex;flex-wrap:wrap;gap:10px;align-items:center;">
              <label>${t("slidesDialogs.formatBackgroundFrom")} <input id="vno-bg-from" type="color" value="${this._escapeHtml(from)}" aria-label="${t("slidesDialogs.formatBackgroundFrom")}"></label>
              <label>${t("slidesDialogs.formatBackgroundTo")} <input id="vno-bg-to" type="color" value="${this._escapeHtml(to)}" aria-label="${t("slidesDialogs.formatBackgroundTo")}"></label>
              <label>${t("slidesDialogs.formatBackgroundDirection")}
                <select id="vno-bg-dir" class="vno-select" aria-label="${t("slidesDialogs.formatBackgroundDirection")}">
                  <option value="horizontal" ${direction === "horizontal" ? "selected" : ""}>${t("slidesDialogs.formatBackgroundHorizontal")}</option>
                  <option value="vertical" ${direction === "vertical" ? "selected" : ""}>${t("slidesDialogs.formatBackgroundVertical")}</option>
                </select>
              </label>
            </div>
            <div data-bg-panel="picture" style="display:flex;flex-direction:column;gap:8px;">
              <button type="button" class="vno-btn" id="vno-bg-pick">${t("slidesDialogs.formatBackgroundChoosePicture")}</button>
              <input id="vno-bg-file" type="file" accept="image/*" hidden aria-label="${t("slidesDialogs.formatBackgroundChoosePicture")}">
              <div id="vno-bg-pic-status" style="font-size:12px;color:var(--vno-text-secondary)">${current.type === "picture" && current.picture ? "✓" : ""}</div>
            </div>
            <div id="vno-bg-preview" style="height:72px;border-radius:6px;border:1px solid var(--vno-border-default);" role="img" aria-label="Xem trước màu nền"></div>
            <label><input type="checkbox" id="vno-bg-all" aria-label="${t("slidesDialogs.formatBackgroundApplyAll")}"> ${t("slidesDialogs.formatBackgroundApplyAll")}</label>
          </div>
          <div class="vno-dialog-footer">
            <button type="button" class="vno-btn" id="vno-bg-clear">${t("slidesDialogs.formatBackgroundClear")}</button>
            <button type="button" class="vno-btn" id="vno-bg-cancel">${t("slidesDialogs.cancel")}</button>
            <button type="button" class="vno-btn vno-btn-primary" id="vno-bg-apply">${t("slidesDialogs.formatBackgroundApplyCurrent")}</button>
          </div>
        </div>`;
      document.body.appendChild(overlay);
      const dialogBox = overlay.querySelector(".vno-dialog-box");
      let pictureData = current.type === "picture" ? current.picture : "";
      const typeInputs = () => [...overlay.querySelectorAll('input[name="vno-bg-type"]')];
      const selectedType = () => typeInputs().find((item) => item.checked)?.value || "solid";
      const syncPanels = () => {
        const type = selectedType();
        overlay.querySelectorAll("[data-bg-panel]").forEach((panel) => {
          panel.style.display = panel.getAttribute("data-bg-panel") === type ? "" : "none";
        });
        const preview = overlay.querySelector("#vno-bg-preview");
        const fake = {
          background: type === "solid"
            ? { type: "solid", color: overlay.querySelector("#vno-bg-solid").value }
            : type === "gradient"
              ? { type: "gradient", gradient: { from: overlay.querySelector("#vno-bg-from").value, to: overlay.querySelector("#vno-bg-to").value, direction: overlay.querySelector("#vno-bg-dir").value } }
              : { type: "picture", picture: pictureData }
        };
        this._applySurfaceToElement(preview, fake);
      };
      const readBackground = () => {
        const type = selectedType();
        if (type === "gradient") {
          return { type: "gradient", gradient: { from: overlay.querySelector("#vno-bg-from").value, to: overlay.querySelector("#vno-bg-to").value, direction: overlay.querySelector("#vno-bg-dir").value } };
        }
        if (type === "picture") {
          if (!pictureData) return null;
          return { type: "picture", picture: pictureData };
        }
        return { type: "solid", color: overlay.querySelector("#vno-bg-solid").value };
      };
      let closed = false;
      const close = (value) => {
        if (closed) return;
        closed = true;
        document.removeEventListener("keydown", onKey);
        overlay.remove();
        if (previousFocused && typeof previousFocused.focus === "function") {
          try { previousFocused.focus(); } catch (_) {}
        }
        resolve(value);
      };
      const onKey = (event) => {
        if (event.key === "Escape") {
          event.preventDefault();
          close(false);
        } else if (event.key === "Enter" && event.target?.tagName !== "BUTTON") {
          event.preventDefault();
          const payload = readBackground();
          if (!payload) return;
          const applyAll = overlay.querySelector("#vno-bg-all").checked;
          close(this.applySlideBackground(payload, { applyAll }));
        } else {
          trapFocus(dialogBox, event);
        }
      };
      document.addEventListener("keydown", onKey);
      overlay.addEventListener("click", (event) => { if (event.target === overlay) close(false); });
      overlay.querySelector(".vno-dialog-close-btn")?.addEventListener("click", () => close(false));
      overlay.querySelector("#vno-bg-cancel")?.addEventListener("click", () => close(false));
      typeInputs().forEach((input) => input.addEventListener("change", syncPanels));
      overlay.querySelector("#vno-bg-solid").addEventListener("input", syncPanels);
      overlay.querySelector("#vno-bg-from").addEventListener("input", syncPanels);
      overlay.querySelector("#vno-bg-to").addEventListener("input", syncPanels);
      overlay.querySelector("#vno-bg-dir").addEventListener("change", syncPanels);
      overlay.querySelector("#vno-bg-pick").addEventListener("click", () => overlay.querySelector("#vno-bg-file").click());
      overlay.querySelector("#vno-bg-file").addEventListener("change", (event) => {
        const file = event.target.files?.[0];
        if (!file) return;
        const reader = new FileReader();
        reader.onload = () => {
          pictureData = String(reader.result || "");
          overlay.querySelector("#vno-bg-pic-status").textContent = file.name;
          const pictureRadio = typeInputs().find((item) => item.value === "picture");
          if (pictureRadio) pictureRadio.checked = true;
          syncPanels();
        };
        reader.readAsDataURL(file);
      });
      overlay.querySelector("#vno-bg-apply").addEventListener("click", () => {
        const payload = readBackground();
        if (!payload) return;
        const applyAll = overlay.querySelector("#vno-bg-all").checked;
        close(this.applySlideBackground(payload, { applyAll }));
      });
      overlay.querySelector("#vno-bg-clear").addEventListener("click", () => {
        const applyAll = overlay.querySelector("#vno-bg-all").checked;
        close(this.applySlideBackground(null, { applyAll }));
      });
      overlay.querySelector("#vno-bg-all").addEventListener("change", (event) => {
        overlay.querySelector("#vno-bg-apply").textContent = event.target.checked
          ? t("slidesDialogs.formatBackgroundApplyAll")
          : t("slidesDialogs.formatBackgroundApplyCurrent");
      });
      syncPanels();
      overlay.querySelector("#vno-bg-apply")?.focus?.();
    });
  }

  /**
   * P19: transform: scale() không đổi hộp bố cục, nên trước đây ở 50 % trang vẫn chiếm 1280×720 px — sân khấu cuộn và
   * hình đã thu nhỏ nằm lệch xuống dưới-phải. Bù lề âm/dương để hộp bố cục đúng bằng kích thước nhìn thấy
   * (gốc biến đổi "top center": bù đều hai bên, bù toàn bộ chiều cao ở lề dưới); ngăn ghi chú rộng theo trang đã thu phóng.
   */
  _applyZoomFootprint() {
    const zoom = Number(this.zoomLevel) || 1;
    const w = this.slideSize?.width || 960;
    const h = this.slideSize?.height || 540;
    if (this.canvasEl?.style) {
      const dx = Math.round(((zoom - 1) * w) / 2 * 100) / 100;
      const dy = Math.round((zoom - 1) * h * 100) / 100;
      this.canvasEl.style.marginLeft = `${dx}px`;
      this.canvasEl.style.marginRight = `${dx}px`;
      this.canvasEl.style.marginTop = "0px";
      this.canvasEl.style.marginBottom = `${dy}px`;
    }
    if (this.notesPanelEl?.style) this.notesPanelEl.style.width = `${Math.max(360, Math.round(w * zoom))}px`;
  }

  _applySlideSizeToDom() {
    if (!this.canvasEl) return;
    this.canvasEl.style.width = `${this.slideSize.width}px`;
    this.canvasEl.style.height = `${this.slideSize.height}px`;
    this.canvasEl.dataset.slideSize = this.slideSize.preset;
    this.container?.style?.setProperty?.("--vno-slide-aspect", `${this.slideSize.width} / ${this.slideSize.height}`);
    this._applyZoomFootprint();
    if (this._zoomFitMode) this._refitIfFitMode();
    if (this.rulerVisible) {
      this._renderRulerH?.();
      this._renderRulerV?.();
    }
  }

  _captureSlideGeometry() {
    return this.slides.map(slide => (slide.shapes || []).map(shape => ({
      id: shape.id, x: shape.x, y: shape.y, w: shape.w, h: shape.h,
      x1: shape.x1, y1: shape.y1, x2: shape.x2, y2: shape.y2
    })));
  }

  _restoreSlideSize(snapshot) {
    this.slideSize = { ...snapshot.size };
    snapshot.geometry.forEach((geometry, slideIndex) => geometry.forEach(saved => {
      const shape = this.slides[slideIndex]?.shapes?.find(item => String(item.id) === String(saved.id));
      if (!shape) return;
      for (const key of ["x", "y", "w", "h", "x1", "y1", "x2", "y2"]) if (Number.isFinite(saved[key])) shape[key] = saved[key];
    }));
    this._applySlideSizeToDom();
    this.selectSlide(this.currentSlideIndex);
    this._renderThumbnails();
    this._renderSlideSorterGrid();
    return true;
  }

  setSlideSize(options, recordHistory = true) {
    options = options || {};
    // Khổ đúng preset PowerPoint 2013+: Widescreen 13,333 × 7,5 in = 960 × 540 pt, Standard (4:3)
    // 10 × 7,5 in = 720 × 540 pt; quy ra px theo đơn vị của tài liệu (bản mới 1 px = 1 pt,
    // tệp mở từ ngoài 0,75 pt/px) để PowerPoint mở ra đúng «Widescreen» / «Standard (4:3)».
    const ptPerPx = Number(this.ptPerPx) > 0 ? Number(this.ptPerPx) : 1;
    const presets = {
      wide: { preset: "wide", width: Math.round(960 / ptPerPx), height: Math.round(540 / ptPerPx) },
      standard: { preset: "standard", width: Math.round(720 / ptPerPx), height: Math.round(540 / ptPerPx) }
    };
    // Có width/height tường minh (khổ thật của file mở) thì ưu tiên hơn preset.
    let next = (options && options.width && options.height) ? null : (presets[options.preset || options] || null);
    if (!next && options && options.width && options.height) {
      if (options.preset === "custom") {
        // Kích thước người dùng đặt riêng (cm đã đổi ra px): giữ nhãn "custom", không đoán 4:3 / 16:9.
        next = { preset: "custom", width: Math.round(options.width), height: Math.round(options.height) };
      } else {
        const isStd = Math.abs((options.width / options.height) - (4 / 3)) < 0.15;
        next = { preset: isStd ? "standard" : "wide", width: options.width, height: options.height };
      }
    }
    // So cả kích thước thật, không chỉ preset: file 28×15.75cm (1058×595px) cũng là "wide"
    // nhưng khác 960×540 — nếu bỏ qua, canvas giữ 960×540 trong khi toạ độ hình theo
    // 1058×595 -> mọi hình lệch xuống/phải ~5% so với PowerPoint (đo trên sample-slides.pptx).
    if (!next || (next.preset === this.slideSize.preset && next.width === this.slideSize.width && next.height === this.slideSize.height)) return false;
    const before = { size: { ...this.slideSize }, geometry: this._captureSlideGeometry() };
    const scaleX = next.width / this.slideSize.width;
    const scaleY = next.height / this.slideSize.height;
    for (const slide of this.slides) for (const shape of slide.shapes || []) {
      for (const key of ["x", "w", "x1", "x2"]) if (Number.isFinite(shape[key])) shape[key] = Math.round(shape[key] * scaleX * 100) / 100;
      for (const key of ["y", "h", "y1", "y2"]) if (Number.isFinite(shape[key])) shape[key] = Math.round(shape[key] * scaleY * 100) / 100;
    }
    this.slideSize = { ...next };
    this._applySlideSizeToDom();
    this.selectSlide(this.currentSlideIndex);
    this._renderThumbnails();
    this._renderSlideSorterGrid();
    if (recordHistory) {
      this.undoStack.push({ type: "slide-size", before, after: { size: { ...this.slideSize }, geometry: this._captureSlideGeometry() } });
      this.redoStack = [];
      this._syncUndoRedoState();
    }
    return true;
  }

  showSlideSizeDialog() {
    if (typeof document === "undefined" || !document.createElement) return Promise.resolve(false);
    return new Promise(resolve => {
      const previousFocused = document.activeElement;
      const overlay = document.createElement("div");
      overlay.className = "vno-dialog-overlay vno-slide-size-dialog";
      overlay.innerHTML = `<div class="vno-dialog-box" style="width:480px" role="dialog" aria-modal="true" aria-labelledby="vno-slide-size-title">
        <div class="vno-dialog-header"><span id="vno-slide-size-title">${t("slidesDialogs.slideSizeTitle")}</span><button type="button" class="vno-btn vno-dialog-close-btn" aria-label="${t("slidesDialogs.close")}">&times;</button></div>
        <div class="vno-dialog-body"><p class="vno-slide-size-hint">${t("slidesDialogs.slideSizeHint")}</p><div style="display:grid;grid-template-columns:1fr 1fr;gap:14px" role="radiogroup" aria-labelledby="vno-slide-size-title">
          <button type="button" role="radio" class="vno-theme-card" data-slide-size="wide" aria-checked="${this.slideSize.preset === "wide"}" aria-pressed="${this.slideSize.preset === "wide"}"><span style="display:block;aspect-ratio:16/9;background:#dbeafe;border:2px solid #2563eb" aria-hidden="true"></span><strong>${t("slidesDialogs.slideSizeWide")}</strong><small>16:9 · 33,867 × 19,05 cm</small></button>
          <button type="button" role="radio" class="vno-theme-card" data-slide-size="standard" aria-checked="${this.slideSize.preset === "standard"}" aria-pressed="${this.slideSize.preset === "standard"}"><span style="display:block;aspect-ratio:4/3;background:#ffedd5;border:2px solid #f97316" aria-hidden="true"></span><strong>${t("slidesDialogs.slideSizeStandard")}</strong><small>4:3 · 25,4 × 19,05 cm</small></button>
        </div>
        <fieldset class="vno-slide-size-custom" style="border:1px solid #cbd5e1;border-radius:6px;margin:14px 0 0;padding:10px 12px">
          <legend style="font-weight:600;padding:0 6px">${t("slidesDialogs.slideSizeCustom")}</legend>
          <div style="display:grid;grid-template-columns:1fr 1fr auto;gap:10px;align-items:end">
            <label style="display:grid;gap:4px;font-weight:600">${t("slidesDialogs.slideSizeWidthCm")}<input class="vno-input" type="text" inputmode="decimal" id="vno-slide-size-w" value="${String(pxToCm(this.slideSize.width, this.ptPerPx)).replace(".", ",")}" autocomplete="off"></label>
            <label style="display:grid;gap:4px;font-weight:600">${t("slidesDialogs.slideSizeHeightCm")}<input class="vno-input" type="text" inputmode="decimal" id="vno-slide-size-h" value="${String(pxToCm(this.slideSize.height, this.ptPerPx)).replace(".", ",")}" autocomplete="off"></label>
            <button type="button" class="vno-btn vno-btn-primary" id="vno-slide-size-apply">${t("slidesDialogs.slideSizeApply")}</button>
          </div>
          <p id="vno-slide-size-error" role="alert" style="margin:8px 0 0;font-size:12px;color:#b91c1c;min-height:16px"></p>
        </fieldset></div></div>`;
      document.body.appendChild(overlay);
      const dialogBox = overlay.querySelector(".vno-dialog-box");
      let closed = false;
      const close = value => {
        if (closed) return;
        closed = true;
        document.removeEventListener("keydown", onKey);
        overlay.remove();
        if (previousFocused && typeof previousFocused.focus === "function") {
          try { previousFocused.focus(); } catch (_) {}
        }
        resolve(value);
      };
      const onKey = event => {
        if (event.key === "Escape") {
          event.preventDefault();
          close(false);
        } else if (event.key === "Tab") {
          trapFocus(dialogBox, event);
        }
      };
      document.addEventListener("keydown", onKey);
      overlay.addEventListener("click", e => { if (e.target === overlay) close(false); });
      overlay.querySelector(".vno-dialog-close-btn")?.addEventListener("click", () => close(false));
      overlay.querySelectorAll("[data-slide-size]").forEach(button => button.addEventListener("click", () => close(this.setSlideSize({ preset: button.dataset.slideSize }))));
      const applyCustom = () => {
        const result = customSlideSize(overlay.querySelector("#vno-slide-size-w")?.value, overlay.querySelector("#vno-slide-size-h")?.value, this.ptPerPx);
        const errorEl = overlay.querySelector("#vno-slide-size-error");
        if (!result.ok) {
          if (errorEl) errorEl.textContent = result.error === "range" ? t("slidesDialogs.slideSizeRangeError") : t("slidesDialogs.slideSizeFormatError");
          return;
        }
        close(this.setSlideSize({ preset: "custom", width: result.width, height: result.height }));
      };
      overlay.querySelector("#vno-slide-size-apply")?.addEventListener("click", applyCustom);
      overlay.querySelectorAll("#vno-slide-size-w, #vno-slide-size-h").forEach(input => input.addEventListener("keydown", event => {
        if (event.key === "Enter") { event.preventDefault(); applyCustom(); }
      }));
      const activeBtn = overlay.querySelector('[data-slide-size][aria-checked="true"]') || overlay.querySelector("[data-slide-size]");
      activeBtn?.focus?.();
    });
  }

  showThemeGalleryDialog() {
    if (typeof document === "undefined" || !document.createElement) return Promise.resolve(false);
    return new Promise((resolve) => {
      const previousFocused = document.activeElement;
      const overlay = document.createElement("div");
      overlay.className = "vno-dialog-overlay vno-theme-gallery-dialog";
      const selectedId = this.masterTheme.themeId || "modern-blue";
      overlay.innerHTML = `
        <div class="vno-dialog-box" style="width:720px;max-width:calc(100vw - 32px)" role="dialog" aria-modal="true" aria-labelledby="vno-theme-gallery-title">
          <div class="vno-dialog-header"><span id="vno-theme-gallery-title">${t("slidesDialogs.themeGalleryTitle")}</span><button type="button" class="vno-btn vno-dialog-close-btn" aria-label="${t("slidesDialogs.close")}">&times;</button></div>
          <div class="vno-dialog-body">
            <p style="font-size:12px;color:#475569;margin:0 0 12px">${t("slidesDialogs.themeGalleryHint")}</p>
            <div class="vno-theme-gallery-grid" role="radiogroup" aria-labelledby="vno-theme-gallery-title" style="display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:12px">
              ${SLIDE_MASTER_THEMES.map(theme => `
                <button type="button" role="radio" class="vno-theme-card ${theme.id === selectedId ? "is-selected" : ""}" data-theme-id="${theme.id}" aria-checked="${theme.id === selectedId}" aria-pressed="${theme.id === selectedId}" style="background:${theme.bgColor};text-align:left;min-height:112px">
                  <span style="display:block;height:7px;background:${theme.accentColor};border-radius:3px" aria-hidden="true"></span>
                  <strong style="display:block;margin:11px 0 6px;color:${theme.titleColor};font-family:${theme.fontFamily}">${t(theme.nameKey)}</strong>
                  <span style="display:block;color:${theme.bodyColor};font:11px ${theme.fontFamily}">${t("slidesDialogs.themePreviewTitle")}</span>
                  <span style="display:block;margin-top:13px;color:${theme.accentColor};font:9px ${theme.fontFamily}">${theme.logoText}</span>
                </button>`).join("")}
            </div>
          </div>
        </div>`;
      document.body.appendChild(overlay);
      const dialogBox = overlay.querySelector(".vno-dialog-box");
      let closed = false;
      const close = (value) => {
        if (closed) return;
        closed = true;
        document.removeEventListener("keydown", onKey);
        overlay.remove();
        if (previousFocused && typeof previousFocused.focus === "function") {
          try { previousFocused.focus(); } catch (_) {}
        }
        resolve(value);
      };
      const onKey = event => {
        if (event.key === "Escape") {
          event.preventDefault();
          close(false);
        } else if (event.key === "Tab") {
          trapFocus(dialogBox, event);
        }
      };
      document.addEventListener("keydown", onKey);
      overlay.addEventListener("click", e => { if (e.target === overlay) close(false); });
      overlay.querySelector(".vno-dialog-close-btn")?.addEventListener("click", () => close(false));
      overlay.querySelectorAll("[data-theme-id]").forEach(card => card.addEventListener("click", () => {
        const theme = SLIDE_MASTER_THEMES.find(item => item.id === card.dataset.themeId);
        if (!theme) return;
        this.applySlideMaster({ ...theme, themeId: theme.id }, true);
        close(true);
      }));
      const activeCard = overlay.querySelector(".vno-theme-card.is-selected") || overlay.querySelector("[data-theme-id]");
      activeCard?.focus?.();
    });
  }

  showSlideMasterDialog() {
    if (typeof document === "undefined" || !document.createElement) return Promise.resolve(false);
    return new Promise((resolve) => {
      const previousFocused = document.activeElement;
      const overlay = document.createElement("div");
      overlay.className = "vno-dialog-overlay";

      let selectedId = this.masterTheme.themeId || "modern-blue";

      overlay.innerHTML = `
        <div class="vno-dialog-box" style="width: 540px;" role="dialog" aria-modal="true" aria-labelledby="vno-master-dialog-title">
          <div class="vno-dialog-header">
            <span id="vno-master-dialog-title">${t("slidesDialogs.masterTitle")}</span>
            <button type="button" class="vno-btn vno-dialog-close-btn" aria-label="${t("slidesDialogs.close")}" style="font-size:16px;">&times;</button>
          </div>
          <div class="vno-dialog-body" style="display:flex;flex-direction:column;gap:12px;">
            <p style="font-size:12px;color:#475569;margin:0;">${t("slidesDialogs.masterHint", "Chọn một mẫu phong cách để đồng bộ màu sắc, phông chữ và logo cho tất cả các trang chiếu:")}</p>
            <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;" id="vno-master-themes-grid" role="radiogroup" aria-labelledby="vno-master-dialog-title">
              ${SLIDE_MASTER_THEMES.map(theme => `
                <button type="button" role="radio" class="vno-theme-card ${theme.id === selectedId ? "is-selected" : ""}" data-theme-id="${theme.id}" aria-checked="${theme.id === selectedId}" aria-pressed="${theme.id === selectedId}" style="background:${theme.bgColor};text-align:left;border:2px solid ${theme.id === selectedId ? "#b53818" : "#cbd5e1"};border-radius:6px;padding:8px;cursor:pointer;">
                  <div style="height:4px;background:${theme.accentColor};border-radius:2px;" aria-hidden="true"></div>
                  <div style="font-weight:bold;font-size:12px;color:${theme.titleColor};font-family:${theme.fontFamily};margin-top:6px;">${t(theme.nameKey, theme.name)}</div>
                  <div style="font-size:10px;color:${theme.bodyColor};opacity:0.85;">Logo: ${theme.logoText}</div>
                </button>
              `).join("")}
            </div>
            <div style="display:flex;flex-direction:column;gap:4px;margin-top:4px;">
              <label for="vno-master-logo-input" style="font-size:11px;font-weight:600;color:#334155;">${t("slidesDialogs.masterLogoLabel", "Tên đơn vị / Logo chữ góc trang:")}</label>
              <input type="text" class="vno-input" id="vno-master-logo-input" value="${this.masterTheme.logoText || "3T OFFICE"}" aria-label="${t("slidesDialogs.masterLogoAria", "Tên đơn vị hoặc logo chữ góc trang")}" style="padding:4px 8px;font-size:12px;" />
            </div>
          </div>
          <div class="vno-dialog-footer">
            <button type="button" class="vno-btn" id="vno-master-cancel">${t("slidesDialogs.cancel")}</button>
            <button type="button" class="vno-btn vno-btn-primary" id="vno-master-apply">${t("slidesDialogs.applyMaster")}</button>
          </div>
        </div>
      `;

      document.body.appendChild(overlay);
      const dialogBox = overlay.querySelector(".vno-dialog-box");

      const cards = overlay.querySelectorAll(".vno-theme-card");
      cards.forEach(c => {
        c.addEventListener("click", () => {
          cards.forEach(x => {
            x.classList.remove("is-selected");
            x.setAttribute("aria-checked", "false");
            x.setAttribute("aria-pressed", "false");
            x.style.borderColor = "#cbd5e1";
          });
          c.classList.add("is-selected");
          c.setAttribute("aria-checked", "true");
          c.setAttribute("aria-pressed", "true");
          c.style.borderColor = "#b53818";
          selectedId = c.dataset.themeId;
          const found = SLIDE_MASTER_THEMES.find(t => t.id === selectedId);
          if (found) {
            const logoInp = overlay.querySelector("#vno-master-logo-input");
            if (logoInp) logoInp.value = found.logoText;
          }
        });
      });

      let closed = false;
      const close = () => {
        if (closed) return;
        closed = true;
        document.removeEventListener("keydown", onKey);
        if (overlay.parentNode) overlay.parentNode.removeChild(overlay);
        if (previousFocused && typeof previousFocused.focus === "function") {
          try { previousFocused.focus(); } catch (_) {}
        }
      };
      const onKey = (e) => {
        if (e.key === "Escape") {
          e.preventDefault();
          close();
          resolve(false);
        } else if (e.key === "Tab") {
          trapFocus(dialogBox, e);
        }
      };
      document.addEventListener("keydown", onKey);
      overlay.addEventListener("click", e => { if (e.target === overlay) { close(); resolve(false); } });
      overlay.querySelector(".vno-dialog-close-btn")?.addEventListener("click", () => { close(); resolve(false); });
      overlay.querySelector("#vno-master-cancel")?.addEventListener("click", () => { close(); resolve(false); });

      overlay.querySelector("#vno-master-apply")?.addEventListener("click", () => {
        const logoInp = overlay.querySelector("#vno-master-logo-input");
        const logoVal = logoInp ? logoInp.value : "3T OFFICE";
        const found = SLIDE_MASTER_THEMES.find(t => t.id === selectedId);
        if (found) {
          this.applySlideMaster({ ...found, themeId: selectedId, logoText: logoVal });
        }
        close();
        resolve(true);
      });

      const activeCard = overlay.querySelector(".vno-theme-card.is-selected") || overlay.querySelector(".vno-theme-card");
      activeCard?.focus?.();
    });
  }

  showDiagramDialog() {
    if (typeof document === "undefined" || !document.createElement) return Promise.resolve(false);
    return new Promise((resolve) => {
      const previousFocused = document.activeElement;
      const overlay = document.createElement("div");
      overlay.className = "vno-dialog-overlay vno-diagram-dialog";
      const types = [
        ["process", "diagramProcess", "1 → 2 → 3"],
        ["cycle", "diagramCycle", "↻"],
        ["hierarchy", "diagramHierarchy", "1\n└ 2  3"],
        ["list", "diagramList", "1\n  2\n    3"]
      ];
      overlay.innerHTML = `
        <div class="vno-dialog-box" style="width:620px; max-width: calc(100vw - 32px);" role="dialog" aria-modal="true" aria-labelledby="vno-diagram-title">
          <div class="vno-dialog-header"><span id="vno-diagram-title">${t("slidesDialogs.diagramTitle")}</span><button type="button" class="vno-btn vno-dialog-close-btn" aria-label="${t("slidesDialogs.close")}">&times;</button></div>
          <div class="vno-dialog-body">
            <p class="vno-diagram-hint" style="color:var(--vno-text-secondary, #475569);">${t("slidesDialogs.diagramHint")}</p>
            <div class="vno-diagram-type-grid" role="radiogroup" aria-labelledby="vno-diagram-title">${types.map(([id, key, preview], index) => `<button type="button" role="radio" class="vno-diagram-type ${index === 0 ? "is-selected" : ""}" data-diagram-type="${id}" aria-checked="${index === 0}" aria-pressed="${index === 0}" tabindex="${index === 0 ? "0" : "-1"}"><span class="vno-diagram-type-preview" aria-hidden="true">${preview.replace(/\n/g, "<br>")}</span><strong>${t(`slidesDialogs.${key}`)}</strong></button>`).join("")}</div>
            <label class="vno-diagram-count" for="vno-diagram-count">${t("slidesDialogs.diagramNodeCount")}<input id="vno-diagram-count" aria-label="${t("slidesDialogs.diagramNodeCount")}" type="number" min="3" max="6" step="1" required value="4" /></label>
            <p id="vno-diagram-count-error" class="vno-rule-error" role="alert" aria-live="polite" hidden></p>
          </div>
          <div class="vno-dialog-footer"><button type="button" class="vno-btn" id="vno-diagram-cancel">${t("slidesDialogs.cancel")}</button><button type="button" class="vno-btn vno-btn-primary" id="vno-diagram-insert">${t("slidesDialogs.diagramInsert")}</button></div>
        </div>`;
      document.body.appendChild(overlay);
      const dialogBox = overlay.querySelector(".vno-dialog-box");
      const countInput = overlay.querySelector("#vno-diagram-count");
      const countError = overlay.querySelector("#vno-diagram-count-error");
      const insertButton = overlay.querySelector("#vno-diagram-insert");
      const syncCountValidity = () => {
        const rawCount = String(countInput.value ?? "4").trim();
        const numericCount = Number(rawCount);
        const nativeValid = typeof countInput.checkValidity === "function"
          ? countInput.checkValidity()
          : countInput.validity ? countInput.validity.valid : true;
        const valid = rawCount !== "" && Number.isInteger(numericCount) && numericCount >= 3 && numericCount <= 6 && nativeValid;
        insertButton.disabled = !valid;
        insertButton.setAttribute("aria-disabled", String(!valid));
        insertButton.setAttribute("aria-describedby", countError.id);
        countInput.setAttribute("aria-invalid", String(!valid));
        countError.textContent = valid ? "" : t("slidesDialogs.diagram.countError", "Vui lòng nhập số nguyên từ 3 đến 6.");
        countError.hidden = valid;
        return valid;
      };
      const commitDiagram = () => {
        if (!syncCountValidity()) return false;
        close(!!this.insertDiagram(selectedType, Number(countInput.value)));
        return true;
      };
      countInput.addEventListener("input", syncCountValidity);
      syncCountValidity();
      let selectedType = "process";
      const cards = overlay.querySelectorAll(".vno-diagram-type");
      const selectCard = (card) => {
        cards.forEach(item => {
          const isTarget = item === card;
          item.classList.toggle("is-selected", isTarget);
          item.setAttribute("aria-checked", String(isTarget));
          item.setAttribute("aria-pressed", String(isTarget));
          item.setAttribute("tabindex", isTarget ? "0" : "-1");
        });
        selectedType = card.dataset.diagramType;
      };
      cards.forEach(card => card.addEventListener("click", () => selectCard(card)));

      const typeGrid = overlay.querySelector(".vno-diagram-type-grid");
      typeGrid?.addEventListener("keydown", (e) => {
        if (["ArrowRight", "ArrowDown", "ArrowLeft", "ArrowUp"].includes(e.key)) {
          e.preventDefault();
          const cardList = Array.from(cards);
          const curIdx = cardList.indexOf(document.activeElement);
          let nextIdx = 0;
          if (e.key === "ArrowRight" || e.key === "ArrowDown") {
            nextIdx = curIdx === -1 ? 0 : (curIdx + 1) % cardList.length;
          } else {
            nextIdx = curIdx === -1 ? cardList.length - 1 : (curIdx - 1 + cardList.length) % cardList.length;
          }
          selectCard(cardList[nextIdx]);
          cardList[nextIdx]?.focus();
        }
      });

      let closed = false;
      const close = (value) => {
        if (closed) return;
        closed = true;
        document.removeEventListener("keydown", onKey);
        overlay.remove();
        if (previousFocused && typeof previousFocused.focus === "function") {
          try { previousFocused.focus(); } catch (_) {}
        }
        resolve(value);
      };
      const onKey = (e) => {
        if (e.key === "Escape") {
          e.preventDefault();
          close(false);
        } else if (e.key === "Enter" && e.target?.id !== "vno-diagram-cancel") {
          e.preventDefault();
          commitDiagram();
        } else if (e.key === "Tab") {
          trapFocus(dialogBox, e);
        }
      };
      document.addEventListener("keydown", onKey);
      overlay.addEventListener("click", e => { if (e.target === overlay) close(false); });
      overlay.querySelector(".vno-dialog-close-btn")?.addEventListener("click", () => close(false));
      overlay.querySelector("#vno-diagram-cancel")?.addEventListener("click", () => close(false));
      overlay.querySelector("#vno-diagram-insert")?.addEventListener("click", commitDiagram);
      const activeCard = overlay.querySelector(".vno-diagram-type.is-selected") || overlay.querySelector(".vno-diagram-type");
      activeCard?.focus?.();
    });
  }

  showLayoutDialog() {
    if (typeof document === "undefined" || !document.createElement) return Promise.resolve(false);
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return Promise.resolve(false);

    return new Promise((resolve) => {
      const previousFocused = document.activeElement;
      const overlay = document.createElement("div");
      overlay.className = "vno-dialog-overlay";

      let selectedId = slide.layoutType || "title-content";

      overlay.innerHTML = `
        <div class="vno-dialog-box" style="width: 560px;" role="dialog" aria-modal="true" aria-labelledby="vno-layout-dialog-title">
          <div class="vno-dialog-header">
            <span id="vno-layout-dialog-title">${t("slidesDialogs.layoutTitle")}</span>
            <button type="button" class="vno-btn vno-dialog-close-btn" aria-label="${t("slidesDialogs.close")}" style="font-size:16px;">&times;</button>
          </div>
          <div class="vno-dialog-body" style="display:flex;flex-direction:column;gap:14px;">
            <p style="font-size:12px;color:#475569;margin:0;">
              ${t("slidesDialogs.layoutHint", "Chọn một bố cục chuẩn để định hình lại cấu trúc nội dung trang chiếu hiện tại:")}
            </p>
            <div class="vno-layouts-grid" id="vno-layouts-grid" role="radiogroup" aria-labelledby="vno-layout-dialog-title">
              ${SLIDE_LAYOUT_TYPES.map(layout => {
                const isSelected = layout.id === selectedId;
                return `
                <button type="button" role="radio" aria-checked="${isSelected}" aria-pressed="${isSelected}" tabindex="${isSelected ? "0" : "-1"}" class="vno-layout-card ${isSelected ? "is-selected" : ""}" data-layout-id="${layout.id}" style="text-align:left;">
                  <div class="vno-layout-card-preview" aria-hidden="true">
                    ${layout.previewSvg}
                  </div>
                  <div class="vno-layout-card-header">
                    <span class="vno-layout-card-name">${getLocale() === "en" ? (layout.nameEn || layout.name) : layout.name}</span>
                    <span class="vno-layout-card-badge">${getLocale() === "en" ? (layout.badgeEn || layout.badge) : layout.badge}</span>
                  </div>
                  <div class="vno-layout-card-desc">${getLocale() === "en" ? (layout.descEn || layout.description) : layout.description}</div>
                </button>
              `;}).join("")}
            </div>
          </div>
          <div class="vno-dialog-footer" style="display:flex;justify-content:space-between;">
            <button type="button" class="vno-btn" id="vno-layout-cancel">${t("slidesDialogs.cancel")}</button>
            <div style="display:flex;gap:8px;">
              <button type="button" class="vno-btn" id="vno-layout-apply-all">${t("slidesDialogs.applyLayoutAll", "Áp dụng cho tất cả")}</button>
              <button type="button" class="vno-btn vno-btn-primary" id="vno-layout-apply-current">${t("slidesDialogs.applyLayoutCurrent", "Áp dụng")}</button>
            </div>
          </div>
        </div>
      `;

      document.body.appendChild(overlay);
      const dialogBox = overlay.querySelector(".vno-dialog-box");

      const cards = Array.from(overlay.querySelectorAll(".vno-layout-card"));
      const selectCardByIndex = (idx, shouldFocus = false) => {
        if (!cards.length) return;
        const clamped = Math.max(0, Math.min(idx, cards.length - 1));
        cards.forEach((c, i) => {
          const isSel = i === clamped;
          c.classList[isSel ? "add" : "remove"]("is-selected");
          c.setAttribute("aria-checked", isSel ? "true" : "false");
          c.setAttribute("aria-pressed", isSel ? "true" : "false");
          c.setAttribute("tabindex", isSel ? "0" : "-1");
          if (isSel) {
            selectedId = c.dataset.layoutId;
            if (shouldFocus) c.focus?.();
          }
        });
      };

      cards.forEach((card, idx) => {
        card.addEventListener("click", () => {
          selectCardByIndex(idx, false);
        });
        card.addEventListener("dblclick", () => {
          selectedId = card.dataset.layoutId;
          this.applySlideLayout(selectedId, true);
          close();
          resolve(true);
        });
        card.addEventListener("keydown", (e) => {
          const currentIdx = cards.indexOf(card);
          if (e.key === "ArrowRight" || e.key === "ArrowDown") {
            e.preventDefault();
            e.stopPropagation();
            selectCardByIndex(currentIdx + 1, true);
          } else if (e.key === "ArrowLeft" || e.key === "ArrowUp") {
            e.preventDefault();
            e.stopPropagation();
            selectCardByIndex(currentIdx - 1, true);
          } else if (e.key === "Home") {
            e.preventDefault();
            e.stopPropagation();
            selectCardByIndex(0, true);
          } else if (e.key === "End") {
            e.preventDefault();
            e.stopPropagation();
            selectCardByIndex(cards.length - 1, true);
          } else if (e.key === "Enter" || e.key === " ") {
            e.preventDefault();
            e.stopPropagation();
            selectedId = card.dataset.layoutId;
            this.applySlideLayout(selectedId, true);
            close();
            resolve(true);
          }
        });
      });

      let closed = false;
      const close = () => {
        if (closed) return;
        closed = true;
        document.removeEventListener("keydown", onKey);
        if (overlay.parentNode) overlay.parentNode.removeChild(overlay);
        if (previousFocused && typeof previousFocused.focus === "function" && previousFocused.isConnected !== false && previousFocused !== document.body) {
          try { previousFocused.focus(); } catch (_) {}
        } else {
          document.querySelector?.('[data-command-id="slides.layout.apply"]')?.focus?.();
        }
      };
      const onKey = (e) => {
        if (e.key === "Escape") {
          e.preventDefault();
          close();
          resolve(false);
        } else if (e.key === "Tab") {
          trapFocus(dialogBox, e);
        }
      };
      document.addEventListener("keydown", onKey);
      overlay.addEventListener("click", e => { if (e.target === overlay) { close(); resolve(false); } });

      overlay.querySelector(".vno-dialog-close-btn")?.addEventListener("click", () => {
        close();
        resolve(false);
      });
      overlay.querySelector("#vno-layout-cancel")?.addEventListener("click", () => {
        close();
        resolve(false);
      });

      overlay.querySelector("#vno-layout-apply-current")?.addEventListener("click", () => {
        this.applySlideLayout(selectedId, true);
        close();
        resolve(true);
      });

      overlay.querySelector("#vno-layout-apply-all")?.addEventListener("click", () => {
        this.slides.forEach((s) => {
          s.layoutType = selectedId;
          if (selectedId === "two-content" && s.body2 === undefined) {
            s.body2 = "";
          }
        });
        this.selectSlide(this.currentSlideIndex);
        close();
        resolve(true);
      });

      const activeLayout = overlay.querySelector(".vno-layout-card.is-selected") || overlay.querySelector(".vno-layout-card");
      activeLayout?.focus?.();
    });
  }

  _captureSlideTransitions() {
    return this.slides.map(slide => (slide.transition ? { ...slide.transition } : null));
  }

  _restoreSlideTransitions(list) {
    (list || []).forEach((transition, index) => {
      const slide = this.slides[index];
      if (!slide) return;
      if (transition) slide.transition = { ...transition };
      else delete slide.transition;
    });
    this._renderThumbnails?.();
    this._syncUndoRedoState?.();
  }

  /**
   * Đặt chuyển tiếp. `timing` = { advanceOnClick, advanceAfter (ms) } (Chuyển tiếp > Thời gian); bỏ trống thì giữ cách
   * chuyển trang hiện có của trang. type "custom" = giữ nguyên hiệu ứng gốc của PowerPoint (khối p:transition đã nạp).
   */
  setTransition(type = "fade", duration = 500, applyToAll = true, timing = null, direction = null) {
    const current = this.slides[this.currentSlideIndex]?.transition || {};
    const keepSource = type === "custom" && !!current.sourceXml;
    const before = this._captureSlideTransitions();
    const config = { type: keepSource ? "custom" : (type === "custom" ? "fade" : type), duration: parseInt(duration, 10) || 500 };
    if (config.type !== "custom") config.direction = ["left", "right", "top", "bottom"].includes(direction) ? direction : (current.direction || "left");
    const resolved = timing || { advanceOnClick: current.advanceOnClick !== false, advanceAfter: current.advanceAfter };
    if (resolved.advanceOnClick === false) config.advanceOnClick = false;
    if (Number.isFinite(resolved.advanceAfter) && resolved.advanceAfter > 0) config.advanceAfter = Math.round(resolved.advanceAfter);
    if (keepSource) config.sourceXml = current.sourceXml;
    this.transitionConfig = { type: keepSource ? "fade" : config.type, duration: config.duration };
    if (applyToAll && !keepSource) {
      this.slides.forEach(s => {
        s.transition = { ...config };
      });
    } else if (this.slides[this.currentSlideIndex]) {
      this.slides[this.currentSlideIndex].transition = { ...config };
    }
    const after = this._captureSlideTransitions();
    this.undoStack.push({ type: "slide-transition", before, after });
    this.redoStack = [];
    this._syncUndoRedoState?.();
    this._renderThumbnails?.();
    return true;
  }

  _pushTransitionUndo(before) {
    this.undoStack.push({ type: "slide-transition", before, after: this._captureSlideTransitions() });
    this.redoStack = [];
    this._syncUndoRedoState?.();
    this._renderThumbnails?.();
  }

  /** Tab Chuyển tiếp > Hiệu ứng: đặt kiểu chuyển trang cho trang đang chọn ("none" = bỏ hiệu ứng). */
  setCurrentTransitionType(type) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    if (type === "none") {
      if (!slide.transition) return true;
      const before = this._captureSlideTransitions();
      delete slide.transition;
      this._pushTransitionUndo(before);
      return true;
    }
    const current = slide.transition || {};
    return this.setTransition(type, current.duration || 500, false, null, current.direction);
  }

  /** Sửa riêng thời lượng / cách chuyển trang của trang đang chọn; cần có hiệu ứng trước. */
  updateCurrentTransition(patch) {
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return false;
    if (!slide.transition) {
      return false;
    }
    const before = this._captureSlideTransitions();
    const next = { ...slide.transition };
    if (patch.duration !== undefined) next.duration = patch.duration;
    if (patch.direction !== undefined && ["left", "right", "top", "bottom"].includes(patch.direction)) next.direction = patch.direction;
    if (patch.advanceOnClick !== undefined) {
      if (patch.advanceOnClick) delete next.advanceOnClick; else next.advanceOnClick = false;
    }
    if (patch.advanceAfter !== undefined) {
      if (patch.advanceAfter) next.advanceAfter = patch.advanceAfter; else delete next.advanceAfter;
    }
    slide.transition = next;
    this._pushTransitionUndo(before);
    return true;
  }

  /** Tab Chuyển tiếp > Áp dụng cho tất cả. */
  applyTransitionToAll() {
    const source = this.slides[this.currentSlideIndex]?.transition;
    if (!source) return false;
    const before = this._captureSlideTransitions();
    this.slides.forEach((slide) => { slide.transition = { ...source }; });
    this._pushTransitionUndo(before);
    return true;
  }

  /** Tab Chuyển tiếp > Xem trước: chạy hiệu ứng của trang hiện tại trên khung soạn thảo. */
  previewTransition() {
    const transition = this.slides[this.currentSlideIndex]?.transition;
    const el = this.stageEl;
    if (!transition || !el) return false;
    const type = (transition.type === "morph" || transition.type === "custom" || transition.type === "push" || transition.type === "fan") ? "slide" : transition.type;
    const name = `vnoTransition${String(type).charAt(0).toUpperCase()}${String(type).slice(1)}`;
    el.style.animation = "none";
    const vectors = { left: ["-100%", "0"], right: ["100%", "0"], top: ["0", "-100%"], bottom: ["0", "100%"] };
    const [x, y] = vectors[transition.direction] || vectors.right;
    el.style.setProperty?.("--vno-transition-x", x);
    el.style.setProperty?.("--vno-transition-y", y);
    void el.offsetWidth;
    el.style.animation = `${name} ${Math.max(Number(transition.duration) || 500, 100)}ms ease-out`;
    return true;
  }

  showTransitionDialog() {
    if (typeof document === "undefined" || !document.createElement) return Promise.resolve(false);
    return new Promise((resolve) => {
      const previousFocused = document.activeElement;
      const overlay = document.createElement("div");
      overlay.className = "vno-dialog-overlay";

      const slideTransition = this.slides[this.currentSlideIndex]?.transition || null;
      // Slide mang hiệu ứng gốc của tệp (Wipe, Cover, Cut...): mặc định giữ nguyên, tránh đổi nhầm sang kiểu gần giống của VN.
      const currentType = slideTransition?.sourceXml ? "custom" : (slideTransition?.type || this.transitionConfig.type || "fade");
      const currentDuration = slideTransition?.duration || this.transitionConfig.duration || 500;
      const currentDirection = slideTransition?.direction || "left";
      const currentAdvanceClick = slideTransition?.advanceOnClick !== false;
      const currentAdvanceAfter = Number.isFinite(slideTransition?.advanceAfter) && slideTransition.advanceAfter > 0 ? slideTransition.advanceAfter / 1000 : null;

      overlay.innerHTML = `
        <div class="vno-dialog-box" style="width: 460px; max-width: calc(100vw - 32px);" role="dialog" aria-modal="true" aria-labelledby="vno-trans-dialog-title">
          <div class="vno-dialog-header">
            <span id="vno-trans-dialog-title">${t("slidesDialogs.transitionTitle")}</span>
            <button type="button" class="vno-btn vno-dialog-close-btn" aria-label="${t("slidesDialogs.close")}" style="font-size:16px;">&times;</button>
          </div>
          <div class="vno-dialog-body" style="display:flex;flex-direction:column;gap:12px;">
            <div style="display:flex;flex-direction:column;gap:4px;">
              <label for="vno-trans-type-select" style="font-size:12px;font-weight:600;color:var(--vno-text-secondary, #475569);">${t("slidesDialogs.transitionTypeLabel", "Kiểu chuyển trang:")}</label>
              <select class="vno-select" id="vno-trans-type-select" aria-label="${t("slidesDialogs.transitionTypeLabel", "Kiểu chuyển trang:")}">
                <option value="fade" ${currentType === "fade" ? "selected" : ""}>${t("slidesDialogs.transFade", "Mờ dần (Fade)")}</option>
                <option value="slide" ${currentType === "slide" ? "selected" : ""}>${t("slidesDialogs.transSlide", "Trượt ngang (Slide)")}</option>
                <option value="push" ${currentType === "push" ? "selected" : ""}>${t("slidesDialogs.transPush", "Đẩy")}</option>
                <option value="wipe" ${currentType === "wipe" ? "selected" : ""}>${t("slidesDialogs.transWipe", "Quét")}</option>
                <option value="split" ${currentType === "split" ? "selected" : ""}>${t("slidesDialogs.transSplit", "Chia")}</option>
                <option value="cover" ${currentType === "cover" ? "selected" : ""}>${t("slidesDialogs.transCover", "Che phủ")}</option>
                <option value="fan" ${currentType === "fan" ? "selected" : ""}>${t("slidesDialogs.transFan", "Quạt")}</option>
                <option value="zoom" ${currentType === "zoom" ? "selected" : ""}>${t("slidesDialogs.transZoom", "Thu phóng (Zoom)")}</option>
                <option value="morph" ${currentType === "morph" ? "selected" : ""}>Morph</option>
                ${currentType === "custom" ? `<option value="custom" selected>${t("slidesDialogs.transCustomKeep", "Giữ nguyên hiệu ứng gốc của tệp")}</option>` : ""}
              </select>
            </div>
            <div style="display:flex;flex-direction:column;gap:4px;">
              <label for="vno-trans-direction-select" style="font-size:12px;font-weight:600;color:var(--vno-text-secondary, #475569);">${t("slidesDialogs.transitionDirection", "Hướng chuyển tiếp")}</label>
              <select class="vno-select" id="vno-trans-direction-select" aria-label="${t("slidesDialogs.transitionDirection", "Hướng chuyển tiếp")}">
                <option value="right" ${currentDirection === "right" ? "selected" : ""}>${t("slidesDialogs.directionRight", "Từ phải")}</option>
                <option value="left" ${currentDirection === "left" ? "selected" : ""}>${t("slidesDialogs.directionLeft", "Từ trái")}</option>
                <option value="top" ${currentDirection === "top" ? "selected" : ""}>${t("slidesDialogs.directionTop", "Từ trên")}</option>
                <option value="bottom" ${currentDirection === "bottom" ? "selected" : ""}>${t("slidesDialogs.directionBottom", "Từ dưới")}</option>
              </select>
            </div>
            <div style="display:flex;flex-direction:column;gap:4px;">
              <label for="vno-trans-duration-select" style="font-size:12px;font-weight:600;color:var(--vno-text-secondary, #475569);">${t("slidesDialogs.animationDuration", "Thời gian hiệu ứng:")}</label>
              <select class="vno-select" id="vno-trans-duration-select" aria-label="${t("slidesDialogs.animationDuration", "Thời gian hiệu ứng:")}">
                <option value="300" ${currentDuration === 300 ? "selected" : ""}>${t("slidesDialogs.durationFast", "Nhanh (0.3 giây)")}</option>
                <option value="500" ${currentDuration === 500 ? "selected" : ""}>${t("slidesDialogs.durationNormal", "Tiêu chuẩn (0.5 giây)")}</option>
                <option value="800" ${currentDuration === 800 ? "selected" : ""}>${t("slidesDialogs.durationSlow", "Chậm (0.8 giây)")}</option>
                <option value="1000" ${currentDuration === 1000 ? "selected" : ""}>${t("slidesDialogs.durationVerySlow", "Rất chậm (1.0 giây)")}</option>
              </select>
            </div>
            <fieldset style="border:1px solid var(--vno-border-default, #cbd5e1);border-radius:6px;padding:8px 12px;margin:0;display:flex;flex-direction:column;gap:8px;">
              <legend style="font-size:12px;font-weight:600;color:var(--vno-text-secondary, #475569);">${t("slidesDialogs.transAdvanceLegend", "Chuyển trang")}</legend>
              <label style="display:flex;align-items:center;gap:8px;font-size:13px;"><input type="checkbox" id="vno-trans-advance-click" ${currentAdvanceClick ? "checked" : ""}> ${t("slidesDialogs.transAdvanceClick", "Khi nhấp chuột")}</label>
              <label style="display:flex;align-items:center;gap:8px;font-size:13px;"><input type="checkbox" id="vno-trans-advance-after-on" ${currentAdvanceAfter ? "checked" : ""}> ${t("slidesDialogs.transAdvanceAfter", "Tự động sau")}
                <input type="number" id="vno-trans-advance-after" class="vno-dialog-input" min="0" max="3600" step="0.5" value="${currentAdvanceAfter ?? 5}" style="width:80px;" aria-label="${t("slidesDialogs.transAdvanceAfterSeconds", "Số giây tự chuyển trang")}"> ${t("slidesDialogs.transSecondsUnit", "giây")}</label>
            </fieldset>
            <div style="padding:16px;background:var(--vno-bg-muted, #f8fafc);border:1px dashed var(--vno-border-default, #cbd5e1);border-radius:4px;text-align:center;overflow:hidden;">
              <div id="vno-trans-preview-box" style="font-size:16px;font-weight:bold;color:var(--vno-slides-primary, #b53818);padding:12px;background:var(--vno-bg-surface, #ffffff);border:1px solid var(--vno-border-default, #cbd5e1);border-radius:4px;box-shadow:0 2px 4px rgba(0,0,0,0.1);">
                ${t("slidesDialogs.sampleSlide", "Trang Chiếu Mẫu")}
              </div>
              <button type="button" class="vno-btn" id="vno-trans-preview-btn" style="margin-top:8px;font-size:11px;">${t("slidesDialogs.previewTransition", "▶ Xem thử hiệu ứng")}</button>
            </div>
          </div>
          <div class="vno-dialog-footer" style="display:flex;justify-content:space-between;">
              <button type="button" class="vno-btn" id="vno-trans-cancel">${t("slidesDialogs.cancel")}</button>
            <div style="display:flex;gap:6px;">
              <button type="button" class="vno-btn" id="vno-trans-apply-current">${t("slidesDialogs.applyTransitionCurrent", "Áp dụng")}</button>
              <button type="button" class="vno-btn vno-btn-primary" id="vno-trans-apply-all">${t("slidesDialogs.applyTransitionAll", "Áp dụng cho tất cả")}</button>
            </div>
          </div>
        </div>
      `;

      document.body.appendChild(overlay);
      const dialogBox = overlay.querySelector(".vno-dialog-box");

      const previewBox = overlay.querySelector("#vno-trans-preview-box");
      const typeSelect = overlay.querySelector("#vno-trans-type-select");
      const durationSelect = overlay.querySelector("#vno-trans-duration-select");
      const directionSelect = overlay.querySelector("#vno-trans-direction-select");
      const readTiming = () => {
        const afterOn = overlay.querySelector("#vno-trans-advance-after-on")?.checked;
        const seconds = Number(overlay.querySelector("#vno-trans-advance-after")?.value);
        return {
          advanceOnClick: overlay.querySelector("#vno-trans-advance-click")?.checked !== false,
          advanceAfter: afterOn && Number.isFinite(seconds) && seconds > 0 ? Math.round(seconds * 1000) : undefined
        };
      };

      const runPreview = () => {
        if (!previewBox || !typeSelect || !durationSelect) return;
        const type = typeSelect.value;
        const dur = durationSelect.value;
        // Dialog preview has no adjacent-slide shape pair, so Morph previews its documented crossfade fallback.
        const previewType = (type === "morph" || type === "custom") ? "fade" : (["push", "fan"].includes(type) ? "slide" : type);
        const animName = `vnoTransition${previewType.charAt(0).toUpperCase() + previewType.slice(1)}`;
        previewBox.style.animation = "none";
        const vectors = { left: ["-100%", "0"], right: ["100%", "0"], top: ["0", "-100%"], bottom: ["0", "100%"] };
        const [x, y] = vectors[directionSelect?.value] || vectors.right;
        previewBox.style.setProperty?.("--vno-transition-x", x);
        previewBox.style.setProperty?.("--vno-transition-y", y);
        void previewBox.offsetWidth;
        previewBox.style.animation = `${animName} ${dur}ms ease-out forwards`;
      };

      overlay.querySelector("#vno-trans-preview-btn")?.addEventListener("click", runPreview);
      typeSelect?.addEventListener("change", runPreview);

      let closed = false;
      const close = () => {
        if (closed) return;
        closed = true;
        if (overlay.parentNode) overlay.parentNode.removeChild(overlay);
        document.removeEventListener("keydown", onKeyDown);
        if (previousFocused && typeof previousFocused.focus === "function" && previousFocused.isConnected !== false && previousFocused !== document.body) {
          try { previousFocused.focus(); } catch (_) {}
        } else {
          document.querySelector?.('[data-command-id="slides.transition.apply"]')?.focus?.();
        }
      };
      const onKeyDown = (e) => {
        if (e.key === "Escape") {
          e.preventDefault();
          close();
          resolve(false);
        } else if (e.key === "Enter" && e.target?.id !== "vno-trans-cancel") {
          e.preventDefault();
          this.setTransition(typeSelect.value, durationSelect.value, true, readTiming(), directionSelect?.value);
          close();
          resolve(true);
        } else if (e.key === "Tab") {
          trapFocus(dialogBox, e);
        }
      };
      document.addEventListener("keydown", onKeyDown);
      overlay.addEventListener("click", e => { if (e.target === overlay) { close(); resolve(false); } });
      overlay.querySelector(".vno-dialog-close-btn")?.addEventListener("click", () => { close(); resolve(false); });
      overlay.querySelector("#vno-trans-cancel")?.addEventListener("click", () => { close(); resolve(false); });

      overlay.querySelector("#vno-trans-apply-current")?.addEventListener("click", () => {
        this.setTransition(typeSelect.value, durationSelect.value, false, readTiming(), directionSelect?.value);
        close();
        resolve(true);
      });

      overlay.querySelector("#vno-trans-apply-all")?.addEventListener("click", () => {
        this.setTransition(typeSelect.value, durationSelect.value, true, readTiming(), directionSelect?.value);
        close();
        resolve(true);
      });

      typeSelect?.focus?.();
    });
  }

  showAnimationDialog() {
    if (typeof document === "undefined" || !document.createElement) return Promise.resolve(false);
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return Promise.resolve(false);

    return new Promise((resolve) => {
      const previousFocused = document.activeElement;
      const overlay = document.createElement("div");
      overlay.className = "vno-dialog-overlay";

      const targetOptions = [];
      const layout = slide.layoutType || "title-content";
      if (layout !== "blank") {
        targetOptions.push({ id: "title", label: `${t("slidesDialogs.targetTitle", "Tiêu đề")} ("${(slide.title || "").substring(0, 20)}...")` });
      }
      if (layout !== "blank" && layout !== "title-only") {
        targetOptions.push({ id: "body", label: layout === "two-content" ? `${t("slidesDialogs.targetCol1", "Nội dung cột 1")} ("${(slide.body || "").substring(0, 20)}...")` : `${t("slidesDialogs.targetBody", "Nội dung")} ("${(slide.body || "").substring(0, 20)}...")` });
      }
      if (layout === "two-content") {
        targetOptions.push({ id: "body2", label: `${t("slidesDialogs.targetCol2", "Nội dung cột 2")} ("${(slide.body2 || "").substring(0, 20)}...")` });
      }
      (slide.shapes || []).forEach((sh, idx) => {
        const typeName = sh.type === "image" ? t("slidesDialogs.shapeImage", "Hình ảnh") : (sh.type === "ellipse" ? t("slidesDialogs.shapeEllipse", "Hình elip") : t("slidesDialogs.shapeRectangle", "Hình chữ nhật"));
        targetOptions.push({ id: String(sh.id), label: `${typeName} #${idx + 1}` });
      });
      if (targetOptions.length === 0) {
        targetOptions.push({ id: "title", label: t("slidesDialogs.targetTitle", "Tiêu đề") });
      }

      let initialTarget = "title";
      if (this.selectedTarget) {
        if (targetOptions.some(t => t.id === String(this.selectedTarget))) {
          initialTarget = String(this.selectedTarget);
        }
      }
      let currentAnim = this.getObjectAnimation(initialTarget);

      overlay.innerHTML = `
        <div class="vno-dialog-box" style="width: 500px;" role="dialog" aria-modal="true" aria-labelledby="vno-anim-dialog-title">
          <div class="vno-dialog-header">
            <span id="vno-anim-dialog-title">${t("slidesDialogs.animationTitle")}</span>
            <button type="button" class="vno-btn vno-dialog-close-btn" aria-label="${t("slidesDialogs.close")}" style="font-size:16px;">&times;</button>
          </div>
          <div class="vno-dialog-body" style="display:flex;flex-direction:column;gap:12px;">
            <div style="display:flex;flex-direction:column;gap:4px;">
              <label for="vno-anim-target-select" style="font-size:12px;font-weight:600;color:#334155;">${t("slidesDialogs.animationTarget")}</label>
              <select class="vno-select" id="vno-anim-target-select" aria-label="${t("slidesDialogs.animationTarget")}">
                ${targetOptions.map(t => `<option value="${t.id}" ${t.id === initialTarget ? "selected" : ""}>${t.label}</option>`).join("")}
              </select>
            </div>
            <div style="display:flex;flex-direction:column;gap:4px;">
              <label for="vno-anim-type-select" style="font-size:12px;font-weight:600;color:#334155;">${t("slidesDialogs.animationType")}</label>
              <select class="vno-select" id="vno-anim-type-select" aria-label="${t("slidesDialogs.animationType")}">
                <option value="none" ${currentAnim.type === "none" ? "selected" : ""}>${t("slidesDialogs.noAnimation")}</option>
                ${this._animationTypeOptionsHtml(currentAnim.type)}
              </select>
            </div>
            <div style="display:flex;flex-direction:column;gap:4px;">
              <label for="vno-anim-direction-select" style="font-size:12px;font-weight:600;color:#334155;">${t("slidesDialogs.animationDirection", "Hướng hiệu ứng")}</label>
              <select class="vno-select" id="vno-anim-direction-select" aria-label="${t("slidesDialogs.animationDirection", "Hướng hiệu ứng")}">
                <option value="bottom" ${(currentAnim.direction || "bottom") === "bottom" ? "selected" : ""}>${t("slidesDialogs.directionBottom", "Từ dưới")}</option>
                <option value="left" ${currentAnim.direction === "left" ? "selected" : ""}>${t("slidesDialogs.directionLeft", "Từ trái")}</option>
                <option value="right" ${currentAnim.direction === "right" ? "selected" : ""}>${t("slidesDialogs.directionRight", "Từ phải")}</option>
                <option value="top" ${currentAnim.direction === "top" ? "selected" : ""}>${t("slidesDialogs.directionTop", "Từ trên")}</option>
              </select>
            </div>
            <div style="display:grid;grid-template-columns:1fr 1fr;gap:12px;">
              <div style="display:flex;flex-direction:column;gap:4px;">
                <label for="vno-anim-duration-select" style="font-size:12px;font-weight:600;color:#334155;">${t("slidesDialogs.animationDuration")}</label>
                <select class="vno-select" id="vno-anim-duration-select" aria-label="${t("slidesDialogs.animationDuration")}">
                  <option value="300" ${currentAnim.duration === 300 ? "selected" : ""}>${t("slidesDialogs.durationVeryFast", "Rất nhanh (0.3s)")}</option>
                  <option value="500" ${currentAnim.duration === 500 ? "selected" : ""}>${t("slidesDialogs.durationNormal", "Tiêu chuẩn (0.5s)")}</option>
                  <option value="800" ${currentAnim.duration === 800 ? "selected" : ""}>${t("slidesDialogs.durationSlow", "Chậm (0.8s)")}</option>
                  <option value="1000" ${currentAnim.duration === 1000 ? "selected" : ""}>${t("slidesDialogs.duration1s", "1.0 giây")}</option>
                </select>
              </div>
              <div style="display:flex;flex-direction:column;gap:4px;">
                <label for="vno-anim-delay-select" style="font-size:12px;font-weight:600;color:#334155;">${t("slidesDialogs.animationDelay")}</label>
                <select class="vno-select" id="vno-anim-delay-select" aria-label="${t("slidesDialogs.animationDelay")}">
                  <option value="0" ${currentAnim.delay === 0 ? "selected" : ""}>${t("slidesDialogs.immediate")}</option>
                  <option value="200" ${currentAnim.delay === 200 ? "selected" : ""}>${t("slidesDialogs.delay200", "Sau 0.2s")}</option>
                  <option value="500" ${currentAnim.delay === 500 ? "selected" : ""}>${t("slidesDialogs.delay500", "Sau 0.5s")}</option>
                  <option value="1000" ${currentAnim.delay === 1000 ? "selected" : ""}>${t("slidesDialogs.delay1000", "Sau 1.0s")}</option>
                </select>
              </div>
            </div>
            <div style="padding:16px;background:#f8fafc;border:1px dashed #cbd5e1;border-radius:4px;text-align:center;overflow:hidden;">
              <div id="vno-anim-preview-box" style="font-size:15px;font-weight:bold;color:#2563eb;padding:12px;background:#ffffff;border-radius:4px;box-shadow:0 2px 4px rgba(0,0,0,0.1);display:inline-block;min-width:180px;">
                ${t("slidesDialogs.previewObject")}
              </div>
              <div>
                <button type="button" class="vno-btn" id="vno-anim-preview-btn" style="margin-top:10px;font-size:11px;">${t("slidesDialogs.previewAnimation")}</button>
              </div>
            </div>
          </div>
          <div class="vno-dialog-footer" style="display:flex;justify-content:space-between;">
            <button type="button" class="vno-btn" id="vno-anim-cancel">${t("slidesDialogs.cancel")}</button>
            <div style="display:flex;gap:6px;">
              <button type="button" class="vno-btn" id="vno-anim-clear" style="color:#ef4444;">${t("slidesDialogs.removeAnimation")}</button>
              <button type="button" class="vno-btn vno-btn-primary" id="vno-anim-apply">${t("slidesDialogs.applyAnimation")}</button>
            </div>
          </div>
        </div>
      `;

      document.body.appendChild(overlay);
      const dialogBox = overlay.querySelector(".vno-dialog-box");

      const targetSelect = overlay.querySelector("#vno-anim-target-select");
      const typeSelect = overlay.querySelector("#vno-anim-type-select");
      const durSelect = overlay.querySelector("#vno-anim-duration-select");
      const delaySelect = overlay.querySelector("#vno-anim-delay-select");
      const directionSelect = overlay.querySelector("#vno-anim-direction-select");
      const previewBox = overlay.querySelector("#vno-anim-preview-box");

      const runPreview = () => {
        if (!previewBox || !typeSelect || !durSelect || !delaySelect) return;
        const type = typeSelect.value;
        const dur = parseInt(durSelect.value, 10) || 500;
        const del = parseInt(delaySelect.value, 10) || 0;
        if (type === "none") {
          previewBox.style.animation = "none";
          previewBox.style.opacity = "1";
          previewBox.style.transform = "none";
          return;
        }
        previewBox.style.animation = "none";
        previewBox.style.opacity = animationClassOf(type) === "entrance" ? "0" : "1";
        void previewBox.offsetWidth;
        previewBox.style.cssText += ";" + animationInlineCss(type, dur, del, directionSelect?.value);
      };

      targetSelect?.addEventListener("change", () => {
        const conf = this.getObjectAnimation(targetSelect.value);
        typeSelect.value = conf.type || "none";
        durSelect.value = String(conf.duration || 500);
        delaySelect.value = String(conf.delay || 0);
        directionSelect.value = conf.direction || "bottom";
        runPreview();
      });

      typeSelect?.addEventListener("change", runPreview);
      durSelect?.addEventListener("change", runPreview);
      delaySelect?.addEventListener("change", runPreview);
      directionSelect?.addEventListener("change", runPreview);
      overlay.querySelector("#vno-anim-preview-btn")?.addEventListener("click", runPreview);

      let closed = false;
      const close = () => {
        if (closed) return;
        closed = true;
        if (overlay.parentNode) overlay.parentNode.removeChild(overlay);
        document.removeEventListener("keydown", onKeyDown);
        if (previousFocused && typeof previousFocused.focus === "function") {
          try { previousFocused.focus(); } catch (_) {}
        }
      };
      const onKeyDown = (e) => {
        if (e.key === "Escape") {
          e.preventDefault();
          close();
          resolve(false);
        } else if (e.key === "Tab") {
          trapFocus(dialogBox, e);
        }
      };
      document.addEventListener("keydown", onKeyDown);
      overlay.addEventListener("click", e => { if (e.target === overlay) { close(); resolve(false); } });
      overlay.querySelector(".vno-dialog-close-btn")?.addEventListener("click", () => { close(); resolve(false); });
      overlay.querySelector("#vno-anim-cancel")?.addEventListener("click", () => { close(); resolve(false); });

      overlay.querySelector("#vno-anim-clear")?.addEventListener("click", () => {
        this.setObjectAnimation(targetSelect.value, { type: "none", duration: 500, delay: 0 });
        close();
        resolve(true);
      });

      overlay.querySelector("#vno-anim-apply")?.addEventListener("click", () => {
        this.setObjectAnimation(targetSelect.value, {
          type: typeSelect.value,
          duration: parseInt(durSelect.value, 10) || 500,
          delay: parseInt(delaySelect.value, 10) || 0,
          direction: directionSelect?.value || "bottom"
        });
        close();
        resolve(true);
      });

      targetSelect?.focus?.();
    });
  }

  showSetupShowDialog() {
    if (typeof document === "undefined" || !document.createElement) return Promise.resolve(false);
    return new Promise((resolve) => {
      const previousFocused = document.activeElement;
      const current = this.getSlideShowSettings();
      const overlay = document.createElement("div");
      overlay.className = "vno-dialog-overlay";
      overlay.innerHTML = `
        <div class="vno-dialog-box" style="width: 460px; max-width: calc(100vw - 32px);" role="dialog" aria-modal="true" aria-labelledby="vno-setup-show-title">
          <div class="vno-dialog-header">
            <span id="vno-setup-show-title">${t("slidesDialogs.setupShowTitle", "Thiết lập trình chiếu")}</span>
            <button type="button" class="vno-btn vno-btn-icon-only vno-dialog-close-btn" title="${t("slidesDialogs.close", "Đóng")}" aria-label="${t("slidesDialogs.close", "Đóng")}" style="font-size:16px;">&times;</button>
          </div>
          <div class="vno-dialog-body" style="display:flex;flex-direction:column;gap:14px;">
            <p style="margin:0;font-size:12px;color:var(--vno-text-secondary);">${t("slidesDialogs.setupShowHint", "Tùy chọn trình chiếu cho bản này. Lặp liên tục áp dụng ngay khi F5. Màu bút vẽ và con trỏ laser mặc định khi trình chiếu (bật bằng Ctrl+P, Ctrl+L).")}</p>
            <label class="vno-setup-show-check" style="display:flex;align-items:flex-start;gap:8px;font-size:13px;">
              <input type="checkbox" id="vno-setup-loop" ${current.loopUntilEsc ? "checked" : ""}>
              <span>${t("slidesDialogs.setupShowLoop", "Lặp lại liên tục cho đến khi nhấn Esc")}</span>
            </label>
            <label class="vno-setup-show-check" style="display:flex;align-items:flex-start;gap:8px;font-size:13px;">
              <input type="checkbox" id="vno-setup-use-timings" ${current.useTimings !== false ? "checked" : ""}>
              <span>${t("slidesDialogs.setupShowUseTimings", "Dùng thời gian đã đặt để tự chuyển trang")}</span>
            </label>
            <label class="vno-setup-show-check" style="display:flex;align-items:flex-start;gap:8px;font-size:13px;">
              <input type="checkbox" id="vno-setup-narration" ${current.showWithoutNarration ? "checked" : ""}>
              <span>${t("slidesDialogs.setupShowNoNarration", "Trình chiếu không có thuyết minh")}</span>
            </label>
            <p style="margin:0 0 0 24px;font-size:11px;color:var(--vno-text-muted);">${t("slidesDialogs.setupShowNoNarrationHint", "Chưa có thuyết minh/audio narration trong Slide — tùy chọn này chỉ lưu cờ, chưa ẩn hay tắt âm thanh nào.")}</p>
            <div style="display:flex;flex-direction:column;gap:6px;">
              <label for="vno-setup-pointer-color" style="font-size:12px;font-weight:600;color:var(--vno-text-primary);">${t("slidesDialogs.setupShowPointerColor", "Màu con trỏ bút / laser")}</label>
              <div style="display:flex;align-items:center;gap:10px;flex-wrap:wrap;">
                <input type="color" id="vno-setup-pointer-color" value="${this._escapeShapeText(current.pointerColor)}" aria-label="${t("slidesDialogs.setupShowPointerColor", "Màu con trỏ bút / laser")}" style="width:44px;height:32px;padding:0;border:1px solid var(--vno-border-default);border-radius:4px;background:var(--vno-bg-surface);cursor:pointer;">
                <span id="vno-setup-pointer-hex" style="font-size:12px;color:var(--vno-text-secondary);">${this._escapeShapeText(current.pointerColor)}</span>
                <div class="vno-setup-color-swatches" style="display:flex;align-items:center;gap:6px;margin-left:8px;">
                  <button type="button" class="vno-btn vno-btn-sm vno-color-preset" data-color="#DC2626" title="Đỏ" aria-label="Màu đỏ" style="width:24px;height:24px;min-width:24px;padding:0;background:#DC2626;border-radius:3px;border:1px solid #cbd5e1;cursor:pointer;"></button>
                  <button type="button" class="vno-btn vno-btn-sm vno-color-preset" data-color="#2563EB" title="Xanh lam" aria-label="Màu xanh lam" style="width:24px;height:24px;min-width:24px;padding:0;background:#2563EB;border-radius:3px;border:1px solid #cbd5e1;cursor:pointer;"></button>
                  <button type="button" class="vno-btn vno-btn-sm vno-color-preset" data-color="#EAB308" title="Vàng" aria-label="Màu vàng" style="width:24px;height:24px;min-width:24px;padding:0;background:#EAB308;border-radius:3px;border:1px solid #cbd5e1;cursor:pointer;"></button>
                  <button type="button" class="vno-btn vno-btn-sm vno-color-preset" data-color="#16A34A" title="Xanh lá" aria-label="Màu xanh lá" style="width:24px;height:24px;min-width:24px;padding:0;background:#16A34A;border-radius:3px;border:1px solid #cbd5e1;cursor:pointer;"></button>
                  <button type="button" class="vno-btn vno-btn-sm vno-color-preset" data-color="#000000" title="Đen" aria-label="Màu đen" style="width:24px;height:24px;min-width:24px;padding:0;background:#000000;border-radius:3px;border:1px solid #cbd5e1;cursor:pointer;"></button>
                </div>
              </div>
            </div>
          </div>
          <div class="vno-dialog-footer" style="display:flex;justify-content:flex-end;gap:8px;">
            <button type="button" class="vno-btn" id="vno-setup-cancel">${t("slidesDialogs.cancel", "Hủy bỏ")}</button>
            <button type="button" class="vno-btn vno-btn-primary" id="vno-setup-ok">${t("slidesDialogs.apply", "Áp dụng")}</button>
          </div>
        </div>
      `;
      document.body.appendChild(overlay);
      const dialogBox = overlay.querySelector(".vno-dialog-box");
      const loopEl = overlay.querySelector("#vno-setup-loop");
      const narrationEl = overlay.querySelector("#vno-setup-narration");
      const useTimingsEl = overlay.querySelector("#vno-setup-use-timings");
      const colorEl = overlay.querySelector("#vno-setup-pointer-color");
      const hexEl = overlay.querySelector("#vno-setup-pointer-hex");
      colorEl?.addEventListener("input", () => {
        if (hexEl) hexEl.textContent = colorEl.value;
      });
      overlay.querySelectorAll(".vno-color-preset").forEach((btn) => {
        btn.addEventListener("click", () => {
          const c = btn.getAttribute("data-color");
          if (colorEl && c) {
            colorEl.value = c;
            if (hexEl) hexEl.textContent = c;
          }
        });
      });

      let closed = false;
      const close = (applied) => {
        if (closed) return;
        closed = true;
        if (overlay.parentNode) overlay.parentNode.removeChild(overlay);
        document.removeEventListener("keydown", onKeyDown);
        if (previousFocused && typeof previousFocused.focus === "function") {
          try { previousFocused.focus(); } catch (_) {}
        }
        resolve(!!applied);
      };
      const onKeyDown = (e) => {
        if (e.key === "Escape") {
          e.preventDefault();
          close(false);
        } else if (e.key === "Enter") {
          e.preventDefault();
          overlay.querySelector("#vno-setup-ok")?.click();
        } else if (e.key === "Tab") {
          trapFocus(dialogBox, e);
        }
      };
      document.addEventListener("keydown", onKeyDown);
      overlay.addEventListener("click", (e) => { if (e.target === overlay) close(false); });
      overlay.querySelector(".vno-dialog-close-btn")?.addEventListener("click", () => close(false));
      overlay.querySelector("#vno-setup-cancel")?.addEventListener("click", () => close(false));
      overlay.querySelector("#vno-setup-ok")?.addEventListener("click", () => {
        this.applySlideShowSettings({
          loopUntilEsc: !!loopEl?.checked,
          showWithoutNarration: !!narrationEl?.checked,
          useTimings: useTimingsEl ? !!useTimingsEl.checked : true,
          pointerColor: colorEl?.value || "#DC2626"
        });
        close(true);
      });
      loopEl?.focus?.();
    });
  }

  startSlideShow(startIndex, options = {}) {
    if (typeof document === "undefined" || !document.createElement) return false;
    options = options || {};
    const previousFocused = document.activeElement;
    const rehearsing = !!options.rehearsal;
    const idx = startIndex !== undefined ? startIndex : this.currentSlideIndex;
    let currentShowIdx = this._resolveShowStartIndex(idx);
    let autoAdvanceTimer = null;
    let controlsHideTimer = null;
    let showNumberBuffer = "";
    let showNumberTimer = null;
    let showControlsEl = null;
    let showCounterEl = null;
    let revealShowControls = () => {};

    const overlay = document.createElement("div");
    overlay.className = "vno-slideshow-overlay";
    overlay.setAttribute?.("role", "dialog");
    overlay.setAttribute?.("aria-modal", "true");
    overlay.setAttribute?.("aria-label", rehearsing ? t("slidesDialogs.rehearseTitle", "Tập dượt thời gian trình chiếu") : t("slidesDialogs.slideshowTitle", "Trình chiếu trang chiếu"));
    overlay.setAttribute?.("tabindex", "-1");

    const content = document.createElement("div");
    content.className = "vno-slideshow-content";
    content.style.height = `${this.slideSize.height / this.slideSize.width * 100}vw`;
    content.style.maxWidth = `${this.slideSize.width / this.slideSize.height * 100}vh`;

    const theme = this.masterTheme || {};

    // === Pen & Laser Pointer State ===
    let pointerMode = options.pointerMode || "arrow";
    let penColor = options.penColor || this.getSlideShowSettings().pointerColor || "#DC2626";
    const penWidth = options.penWidth || 3;
    const slideInks = {};
    let isDrawing = false;
    let currentStroke = null;
    let activePathEl = null;
    let inkOverlayEl = null;
    let contextMenuEl = null;

    // Nét vẽ/lớp mực phải tạo trong namespace SVG, nếu không trình duyệt không vẽ ra gì (kích thước 0).
    const makeSvgEl = (tag) => (typeof document.createElementNS === "function" ? document.createElementNS("http://www.w3.org/2000/svg", tag) : document.createElement(tag));
    const laserDotEl = document.createElement("div");
    laserDotEl.className = "vno-slideshow-laser-dot";
    laserDotEl.style.cssText = `position:fixed;width:14px;height:14px;border-radius:50%;background:${penColor};box-shadow:0 0 8px 2px ${penColor}, 0 0 16px 4px ${penColor};pointer-events:none;z-index:10000;display:none;transform:translate(-50%,-50%);`;
    let rehearseTimerBox = null;
    let rehearseInterval = null;
    let rehearseTotalStart = 0;
    let rehearseSlideStart = 0;
    const rehearseTimings = [];

    const formatSeconds = (secs) => {
      const m = String(Math.floor(secs / 60)).padStart(2, "0");
      const s = String(Math.floor(secs % 60)).padStart(2, "0");
      return `${m}:${s}`;
    };

    const updateRehearseClock = () => {
      if (!rehearseTimerBox) return;
      const totalElapsed = (performance.now() - rehearseTotalStart) / 1000;
      const slideElapsed = (performance.now() - rehearseSlideStart) / 1000;
      rehearseTimerBox.innerHTML = `<span>${t("slidesDialogs.slideElapsed", "Trang")}: ${formatSeconds(slideElapsed)}</span> <span style="opacity:0.7;margin-left:10px;">${t("slidesDialogs.totalElapsed", "Tổng")}: ${formatSeconds(totalElapsed)}</span>`;
    };

    const captureSlideTiming = () => {
      const elapsed = Math.max(0, (performance.now() - rehearseSlideStart) / 1000);
      rehearseTimings[currentShowIdx] = (rehearseTimings[currentShowIdx] || 0) + elapsed;
    };

    if (rehearsing) {
      rehearseTimerBox = document.createElement("div");
      rehearseTimerBox.className = "vno-rehearse-timer-box";
      rehearseTimerBox.setAttribute?.("role", "timer");
      rehearseTimerBox.setAttribute?.("aria-live", "off");
      rehearseTimerBox.setAttribute?.("aria-label", t("slidesDialogs.rehearseClockAria", "Đồng hồ tập dượt thời gian"));
      overlay.appendChild(rehearseTimerBox);
      rehearseTotalStart = performance.now();
      rehearseSlideStart = performance.now();
      rehearseInterval = setInterval(updateRehearseClock, 250);
    }

    const finishRehearsal = () => {
      captureSlideTiming();
      if (rehearseInterval) clearInterval(rehearseInterval);
      const totalSeconds = Math.round((performance.now() - rehearseTotalStart) / 1000);
      const shouldSave = typeof window !== "undefined" && typeof window.confirm === "function"
        ? window.confirm(t("slidesDialogs.rehearsalConfirm", { time: formatSeconds(totalSeconds) }))
        : true;
      if (shouldSave) {
        this.slideTimings = rehearseTimings.map((v) => Math.round(v * 10) / 10);
        this.slides.forEach((slide, i) => {
          if (rehearseTimings[i] !== undefined) slide.rehearsedDuration = Math.round(rehearseTimings[i] * 10) / 10;
        });
        if (typeof this._renderSlideSorterGrid === "function") this._renderSlideSorterGrid();
      }
      return shouldSave;
    };

    const renderEmptyShow = () => {
      content.style.fontFamily = theme.fontFamily || "sans-serif";
      content.style.backgroundColor = theme.bgColor || "#ffffff";
      content.innerHTML = `
        <div class="vno-slideshow-empty-hidden" style="flex:1;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center;padding:48px;gap:12px;">
          <h1 style="font-size:32px;font-weight:800;color:${theme.titleColor || "#0f172a"};margin:0;">${this._escapeHtml(t("slidesDialogs.allHiddenTitle", "Không có trang chiếu để trình chiếu"))}</h1>
          <p style="font-size:18px;line-height:1.6;color:${theme.bodyColor || "#334155"};max-width:36em;margin:0;">${this._escapeHtml(t("slidesDialogs.allHiddenMessage", "Tất cả trang chiếu đang bị ẩn. Hiện ít nhất một trang rồi thử lại."))}</p>
        </div>
      `;
    };

    const renderShow = (previousSlide = null) => {
      const s = this.slides[currentShowIdx];
      if (!s) {
        renderEmptyShow();
        return;
      }
      const activeSection = this.sections.find(section => section.id === s.sectionId);
      const transition = s.transition || this.transitionConfig || { type: "fade", duration: 500 };
      const isMorph = transition.type === "morph";
      const timelineMap = this._timelineByTarget(s);
      const triggeredMap = this._triggeredAnimationsByTarget(s);
      const shapesHtml = (s.shapes || []).map(shape => this._shapePresentationHtml(shape, { suppressAnimation: isMorph, timeline: timelineMap, triggered: triggeredMap })).join("");
      const animAttr = (target) => {
        const item = timelineMap.get(String(target));
        if (!item) return "";
        return ` data-vno-anim-target="${this._escapeShapeText(String(target))}" data-vno-anim-order="${item.index}" data-vno-anim-delay="${item.playDelay}" data-vno-anim-type="${this._escapeShapeText(item.type)}"`;
      };
      const titleItem = timelineMap.get("title");
      const bodyItem = timelineMap.get("body");
      const body2Item = timelineMap.get("body2");
      const titleAnimStyle = titleItem ? this._timelineItemStyle(titleItem) : "";
      const bodyAnimStyle = bodyItem ? this._timelineItemStyle(bodyItem) : "";
      const body2AnimStyle = body2Item ? this._timelineItemStyle(body2Item) : "";
      const titleAnimAttrs = animAttr("title");
      const bodyAnimAttrs = animAttr("body");
      const body2AnimAttrs = animAttr("body2");

      content.style.fontFamily = theme.fontFamily || "sans-serif";
      this._applySurfaceToElement(content, s);

      const layout = s.layoutType || "title-content";
      let layoutHtml = "";

      if (layout === "blank") {
        layoutHtml = `
          <div style="position:relative;flex:1;padding-top:20px;">
            ${shapesHtml}
          </div>
        `;
      } else if (layout === "title-only") {
        layoutHtml = `
          <div style="position:relative;flex:1;display:flex;align-items:center;justify-content:center;text-align:center;">
            <h1${titleAnimAttrs} style="font-size:52px;font-weight:800;color:${theme.titleColor || "#0f172a"};margin:0;${titleAnimStyle}">${this._escapeShapeText(s.title)}</h1>
            ${shapesHtml}
          </div>
        `;
      } else if (layout === "two-content") {
        layoutHtml = `
          <div style="position:relative;flex:1;display:flex;flex-direction:column;padding-top:20px;">
            <h1${titleAnimAttrs} style="font-size:44px;font-weight:800;color:${theme.titleColor || "#0f172a"};margin-bottom:28px;${titleAnimStyle}">${this._escapeShapeText(s.title)}</h1>
            <div style="display:flex;gap:40px;flex:1;">
              <div${bodyAnimAttrs} style="flex:1;font-size:24px;line-height:1.7;color:${theme.bodyColor || "#334155"};white-space:pre-line;${bodyAnimStyle}">${this._escapeShapeText(s.body)}</div>
              <div${body2AnimAttrs} style="flex:1;font-size:24px;line-height:1.7;color:${theme.bodyColor || "#334155"};white-space:pre-line;${body2AnimStyle}">${s.body2 || ""}</div>
            </div>
            ${shapesHtml}
          </div>
        `;
      } else {
        // title-content (default)
        layoutHtml = `
          <div style="position:relative;flex:1;padding-top:20px;">
            <h1${titleAnimAttrs} style="font-size:44px;font-weight:800;color:${theme.titleColor || "#0f172a"};margin-bottom:36px;${titleAnimStyle}">${this._escapeShapeText(s.title)}</h1>
            <div${bodyAnimAttrs} style="font-size:26px;line-height:1.7;color:${theme.bodyColor || "#334155"};white-space:pre-line;${bodyAnimStyle}">${this._escapeShapeText(s.body)}</div>
            ${shapesHtml}
          </div>
        `;
      }

      // Màn chiếu chỉ hiện đúng những gì có trên trang (như PowerPoint): logo / chân trang của
      // mẫu chủ đạo chỉ khi mẫu thật sự bật và có chữ — không tự chèn chữ «3T OFFICE» hay
      // «Tài liệu thuyết trình 3T Office» vào bài của người dùng.
      const showLogo = theme.showLogo !== false && !!theme.logoText;
      const showFooter = theme.showFooter !== false && !!theme.footerText;
      content.innerHTML = `
        <div class="vno-slide-master-accent" style="background:${theme.accentColor || "#b53818"};"></div>
        ${activeSection ? `<div class="vno-slideshow-section" style="position:absolute;top:18px;left:32px;z-index:4;padding:5px 10px;border-radius:4px;background:rgba(15,23,42,.78);color:#fff;font-size:14px;font-weight:700">${String(activeSection.name).replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;")}</div>` : ""}
        ${showLogo ? `<div class="vno-slide-master-logo" style="color:${theme.accentColor || "#b53818"};">${this._escapeHtml(theme.logoText)}</div>` : ""}
        ${layoutHtml}
        <div class="vno-slide-master-footer" style="color:${theme.bodyColor || "#475569"};">
          <span>${showFooter ? this._escapeHtml(theme.footerText) : ""}</span>
          <span>${t("slidesDialogs.slideCounter", { current: currentShowIdx + 1, total: this.slides.length })}</span>
          <span>${t("slidesDialogs.slideshowHint")}</span>
        </div>
      `;
      if (showCounterEl) showCounterEl.textContent = t("slidesDialogs.slideCounter", { current: currentShowIdx + 1, total: this.slides.length });

      inkOverlayEl = makeSvgEl("svg");
      if (typeof inkOverlayEl.setAttribute === "function") inkOverlayEl.setAttribute("class", "vno-slideshow-ink-overlay"); else inkOverlayEl.className = "vno-slideshow-ink-overlay";
      inkOverlayEl.setAttribute?.("viewBox", `0 0 ${this.slideSize.width} ${this.slideSize.height}`);
      inkOverlayEl.style.cssText = "position:absolute;inset:0;width:100%;height:100%;pointer-events:none;z-index:50;overflow:visible;";
      content.appendChild(inkOverlayEl);
      const existingStrokes = slideInks[currentShowIdx] || [];
      for (const st of existingStrokes) {
        const pEl = makeSvgEl("path");
        pEl.setAttribute?.("d", st.d);
        pEl.setAttribute?.("stroke", st.color || penColor);
        pEl.setAttribute?.("stroke-width", String(st.width || 3));
        pEl.setAttribute?.("fill", "none");
        pEl.setAttribute?.("stroke-linecap", "round");
        pEl.setAttribute?.("stroke-linejoin", "round");
        inkOverlayEl.appendChild(pEl);
      }

      // Áp dụng Transition Animation thật
      content.style.animation = "none";
      void content.offsetWidth;
      if (transition.type === "morph" && this._applyMorphTransition(content, previousSlide, s, transition.duration)) {
        if (content.dataset) content.dataset.vnoTransition = "morph";
        else content.setAttribute?.("data-vno-transition", "morph");
      } else {
        // Safe Morph fallback: without a clear same-id shape match, crossfade instead of freezing or failing.
        const fallbackType = (transition.type === "morph" || transition.type === "custom") ? "fade" : (["push", "fan"].includes(transition.type) ? "slide" : transition.type);
        const animName = `vnoTransition${fallbackType.charAt(0).toUpperCase() + fallbackType.slice(1)}`;
        const transitionState = transition.type === "morph" ? "morph-fallback-fade" : fallbackType;
        if (content.dataset) content.dataset.vnoTransition = transitionState;
        else content.setAttribute?.("data-vno-transition", transitionState);
        const vectors = { left: ["-100%", "0"], right: ["100%", "0"], top: ["0", "-100%"], bottom: ["0", "100%"] };
        const [x, y] = vectors[transition.direction] || vectors.right;
        content.style.setProperty?.("--vno-transition-x", x);
        content.style.setProperty?.("--vno-transition-y", y);
        content.style.animation = `${animName} ${transition.duration}ms ease-out forwards`;
      }
      // Tự chuyển trang sau N giây (Chuyển tiếp > Thời gian > Sau).
      if (autoAdvanceTimer) { clearTimeout(autoAdvanceTimer); autoAdvanceTimer = null; }
      const afterMs = Number(s.transition?.advanceAfter);
      if (Number.isFinite(afterMs) && afterMs > 0 && this.getSlideShowSettings().useTimings) {
        autoAdvanceTimer = setTimeout(() => { autoAdvanceTimer = null; advanceShow(); }, afterMs);
      }
    };

    if (currentShowIdx < 0) renderEmptyShow();
    else renderShow();
    overlay.appendChild(content);
    overlay.appendChild(laserDotEl);
    document.body.appendChild(overlay);

    const setPointerMode = (mode) => {
      if (mode !== "arrow" && mode !== "pen" && mode !== "laser") return;
      pointerMode = mode;
      if (mode === "laser") {
        overlay.style.cursor = "none";
        if (laserDotEl) {
          laserDotEl.style.display = "block";
          laserDotEl.style.backgroundColor = penColor;
          laserDotEl.style.boxShadow = `0 0 8px 2px ${penColor}, 0 0 16px 4px ${penColor}`;
        }
      } else if (mode === "pen") {
        overlay.style.cursor = "crosshair";
        if (laserDotEl) laserDotEl.style.display = "none";
      } else {
        overlay.style.cursor = "default";
        if (laserDotEl) laserDotEl.style.display = "none";
        if (showControlsEl?.classList?.contains?.("is-visible")) overlay.classList?.remove?.("vno-slideshow-cursor-idle");
        else overlay.classList?.add?.("vno-slideshow-cursor-idle");
      }
      if (contextMenuEl) closeContextMenu();
    };

    const setPenColor = (color) => {
      if (!color) return;
      penColor = String(color);
      if (laserDotEl) {
        laserDotEl.style.backgroundColor = penColor;
        laserDotEl.style.boxShadow = `0 0 8px 2px ${penColor}, 0 0 16px 4px ${penColor}`;
      }
    };

    const getSlideCoords = (e) => {
      const rect = content.getBoundingClientRect?.() || { left: 0, top: 0, width: this.slideSize.width, height: this.slideSize.height };
      const rw = rect.width || this.slideSize.width;
      const rh = rect.height || this.slideSize.height;
      const clientX = e.clientX !== undefined ? e.clientX : (e.x !== undefined ? e.x : 0);
      const clientY = e.clientY !== undefined ? e.clientY : (e.y !== undefined ? e.y : 0);
      const x = Math.max(0, Math.min(this.slideSize.width, (clientX - rect.left) * (this.slideSize.width / rw)));
      const y = Math.max(0, Math.min(this.slideSize.height, (clientY - rect.top) * (this.slideSize.height / rh)));
      return { x: Math.round(x * 10) / 10, y: Math.round(y * 10) / 10 };
    };

    const onPointerMove = (e) => {
      const cx = e.clientX !== undefined ? e.clientX : (e.x !== undefined ? e.x : 0);
      const cy = e.clientY !== undefined ? e.clientY : (e.y !== undefined ? e.y : 0);
      if (pointerMode === "laser" && laserDotEl) {
        laserDotEl.style.left = `${cx}px`;
        laserDotEl.style.top = `${cy}px`;
        laserDotEl.style.display = "block";
      }
      if (isDrawing && currentStroke && activePathEl) {
        const pt = getSlideCoords(e);
        currentStroke.points.push(pt);
        currentStroke.d += ` L ${pt.x} ${pt.y}`;
        activePathEl.setAttribute?.("d", currentStroke.d);
      }
      if (showControlsEl && !showControlsEl.contains(e.target)) revealShowControls();
    };

    const onPointerDown = (e) => {
      if (contextMenuEl) closeContextMenu();
      if (e.button !== undefined && e.button !== 0) return;
      // pointerdown và mousedown cùng bắn cho một lần bấm: chỉ bắt đầu một nét.
      if (isDrawing) return;
      if (pointerMode === "pen") {
        isDrawing = true;
        const pt = getSlideCoords(e);
        currentStroke = { color: penColor, width: penWidth, points: [pt], d: `M ${pt.x} ${pt.y}` };
        activePathEl = makeSvgEl("path");
        activePathEl.setAttribute?.("d", currentStroke.d);
        activePathEl.setAttribute?.("stroke", currentStroke.color);
        activePathEl.setAttribute?.("stroke-width", String(currentStroke.width));
        activePathEl.setAttribute?.("fill", "none");
        activePathEl.setAttribute?.("stroke-linecap", "round");
        activePathEl.setAttribute?.("stroke-linejoin", "round");
        if (inkOverlayEl) inkOverlayEl.appendChild(activePathEl);
      }
    };

    const onPointerUp = (e) => {
      if (isDrawing && currentStroke) {
        if (currentStroke.points.length === 1) {
          const pt0 = currentStroke.points[0];
          currentStroke.d += ` L ${Math.round((pt0.x + 0.2) * 10) / 10} ${Math.round((pt0.y + 0.2) * 10) / 10}`;
          if (activePathEl) activePathEl.setAttribute?.("d", currentStroke.d);
        }
        if (!slideInks[currentShowIdx]) slideInks[currentShowIdx] = [];
        slideInks[currentShowIdx].push(currentStroke);
        isDrawing = false;
        currentStroke = null;
        activePathEl = null;
      }
    };

    overlay.addEventListener("pointermove", onPointerMove);
    overlay.addEventListener("pointerdown", onPointerDown);
    overlay.addEventListener("pointerup", onPointerUp);
    overlay.addEventListener("mousemove", onPointerMove);
    overlay.addEventListener("mousedown", onPointerDown);
    overlay.addEventListener("mouseup", onPointerUp);

    const drawStroke = (points, color = penColor, width = penWidth) => {
      if (!Array.isArray(points) || points.length === 0) return;
      const pts = points.map(p => ({ x: Math.round(p.x * 10) / 10, y: Math.round(p.y * 10) / 10 }));
      if (pts.length === 1) {
        pts.push({ x: Math.round((pts[0].x + 0.2) * 10) / 10, y: Math.round((pts[0].y + 0.2) * 10) / 10 });
      }
      const d = pts.map((p, i) => `${i === 0 ? "M" : "L"} ${p.x} ${p.y}`).join(" ");
      const stroke = { color: color || penColor, width: width || 3, points: pts, d };
      if (!slideInks[currentShowIdx]) slideInks[currentShowIdx] = [];
      slideInks[currentShowIdx].push(stroke);
      if (inkOverlayEl) {
        const pEl = makeSvgEl("path");
        pEl.setAttribute?.("d", stroke.d);
        pEl.setAttribute?.("stroke", stroke.color);
        pEl.setAttribute?.("stroke-width", String(stroke.width));
        pEl.setAttribute?.("fill", "none");
        pEl.setAttribute?.("stroke-linecap", "round");
        pEl.setAttribute?.("stroke-linejoin", "round");
        inkOverlayEl.appendChild(pEl);
      }
      return stroke;
    };

    const eraseInkOnCurrentSlide = () => {
      slideInks[currentShowIdx] = [];
      if (inkOverlayEl) {
        inkOverlayEl.innerHTML = "";
      }
    };

    const saveInkAsShapes = () => {
      for (const [idxStr, strokes] of Object.entries(slideInks)) {
        const sIdx = Number(idxStr);
        const slide = this.slides[sIdx];
        if (!slide || !Array.isArray(strokes) || strokes.length === 0) continue;
        if (!Array.isArray(slide.shapes)) slide.shapes = [];
        for (const st of strokes) {
          if (!st.points || st.points.length === 0) continue;
          const xs = st.points.map(p => p.x);
          const ys = st.points.map(p => p.y);
          const minX = Math.min(...xs);
          const maxX = Math.max(...xs);
          const minY = Math.min(...ys);
          const maxY = Math.max(...ys);
          const w = Math.max(2, Math.round((maxX - minX) * 10) / 10);
          const h = Math.max(2, Math.round((maxY - minY) * 10) / 10);
          const x = Math.round(minX * 10) / 10;
          const y = Math.round(minY * 10) / 10;
          const relD = st.points.map((p, i) => `${i === 0 ? "M" : "L"} ${Math.round((p.x - minX) * 10) / 10} ${Math.round((p.y - minY) * 10) / 10}`).join(" ");
          const inkShape = {
            id: "ink-" + Date.now() + "-" + Math.random().toString(36).slice(2, 7),
            type: "ink",
            x,
            y,
            w,
            h,
            color: st.color || penColor,
            stroke: st.color || penColor,
            strokeWidth: st.width || 3,
            fill: "none",
            d: relD,
            viewBox: `0 0 ${w} ${h}`
          };
          slide.shapes.push(inkShape);
        }
      }
      if (typeof this._renderShapesLayer === "function") this._renderShapesLayer();
      if (typeof this._renderSlideSorterGrid === "function") this._renderSlideSorterGrid();
    };

    const closeContextMenu = () => {
      if (contextMenuEl && contextMenuEl.parentNode) {
        contextMenuEl.parentNode.removeChild(contextMenuEl);
      }
      contextMenuEl = null;
    };

    const showContextMenu = (clientX, clientY) => {
      closeContextMenu();
      const menu = document.createElement("div");
      menu.className = "vno-slideshow-context-menu";
      menu.setAttribute?.("role", "menu");
      menu.setAttribute?.("aria-label", t("slidesDialogs.slideshowContextMenu", "Trình đơn trình chiếu"));
      menu.style.cssText = `position:fixed;left:${clientX}px;top:${clientY}px;background:var(--vno-bg-surface, #ffffff);color:var(--vno-text-primary, #0f172a);border:1px solid var(--vno-border-default, #cbd5e1);border-radius:6px;box-shadow:0 8px 24px rgba(0,0,0,0.25);padding:6px 0;min-width:200px;z-index:10001;font-size:13px;font-family:sans-serif;`;

      const createItem = (label, shortcut, onClick, checked = false) => {
        const item = document.createElement("div");
        item.className = "vno-slideshow-menu-item";
        item.setAttribute?.("role", "menuitem");
        item.setAttribute?.("tabindex", "0");
        item.style.cssText = "display:flex;align-items:center;justify-content:space-between;padding:6px 14px;cursor:pointer;user-select:none;gap:12px;";
        const checkMark = checked ? "✓ " : "  ";
        item.innerHTML = `<span>${checkMark}${label}</span><span style="opacity:0.6;font-size:11px;">${shortcut || ""}</span>`;
        item.addEventListener?.("mouseenter", () => { item.style.backgroundColor = "var(--vno-bg-hover, #f1f5f9)"; });
        item.addEventListener?.("mouseleave", () => { item.style.backgroundColor = "transparent"; });
        item.addEventListener?.("click", (e) => {
          e?.stopPropagation?.();
          closeContextMenu();
          onClick();
        });
        item.addEventListener?.("keydown", (e) => {
          if (e.key === "Enter" || e.key === " ") {
            e.preventDefault?.();
            e.stopPropagation?.();
            closeContextMenu();
            onClick();
          }
        });
        return item;
      };

      const createSep = () => {
        const sep = document.createElement("div");
        sep.style.cssText = "height:1px;background:var(--vno-border-default, #e2e8f0);margin:4px 0;";
        return sep;
      };

      menu.appendChild(createItem(t("slidesDialogs.slideshowNext", "Tiếp theo"), "Space", () => advanceShow()));
      menu.appendChild(createItem(t("slidesDialogs.slideshowPrev", "Quay lại"), "Backspace", () => rewindShow()));
      menu.appendChild(createSep());

      const pointerHeader = document.createElement("div");
      pointerHeader.style.cssText = "padding:4px 14px;font-size:11px;font-weight:700;opacity:0.6;text-transform:uppercase;";
      pointerHeader.textContent = t("slidesDialogs.slideshowPointerOptions", "Tùy chọn con trỏ");
      menu.appendChild(pointerHeader);

      menu.appendChild(createItem(t("slidesDialogs.slideshowArrow", "Mũi tên"), "Ctrl+A", () => setPointerMode("arrow"), pointerMode === "arrow"));
      menu.appendChild(createItem(t("slidesDialogs.slideshowPen", "Bút vẽ"), "Ctrl+P", () => setPointerMode("pen"), pointerMode === "pen"));
      menu.appendChild(createItem(t("slidesDialogs.slideshowLaser", "Con trỏ laser"), "Ctrl+L", () => setPointerMode("laser"), pointerMode === "laser"));
      menu.appendChild(createSep());

      const colorHeader = document.createElement("div");
      colorHeader.style.cssText = "padding:4px 14px;font-size:11px;font-weight:700;opacity:0.6;text-transform:uppercase;";
      colorHeader.textContent = t("slidesDialogs.slideshowPenColor", "Màu bút");
      menu.appendChild(colorHeader);

      const colors = [
        { label: t("slidesDialogs.colorRed", "Đỏ"), hex: "#DC2626" },
        { label: t("slidesDialogs.colorBlue", "Xanh lam"), hex: "#2563EB" },
        { label: t("slidesDialogs.colorYellow", "Vàng"), hex: "#EAB308" },
        { label: t("slidesDialogs.colorGreen", "Xanh lá"), hex: "#16A34A" },
        { label: t("slidesDialogs.colorBlack", "Đen"), hex: "#000000" }
      ];
      colors.forEach((c) => {
        const isSelected = penColor.toUpperCase() === c.hex.toUpperCase();
        const colorItem = createItem(c.label, "", () => {
          setPenColor(c.hex);
          setPointerMode("pen");
        }, isSelected);
        menu.appendChild(colorItem);
      });

      menu.appendChild(createSep());
      menu.appendChild(createItem(t("slidesDialogs.slideshowEraseInk", "Xóa nét vẽ trên trang"), "E", () => eraseInkOnCurrentSlide()));
      menu.appendChild(createSep());
      menu.appendChild(createItem(t("slidesDialogs.slideshowEndShow", "Thoát trình chiếu"), "Esc", () => closeShow()));

      overlay.appendChild(menu);
      contextMenuEl = menu;
    };

    overlay.addEventListener?.("contextmenu", (e) => {
      e?.preventDefault?.();
      showContextMenu(e.clientX || 100, e.clientY || 100);
    });

    const goToSlide = (nextIdx) => {
      if (nextIdx < 0) return;
      if (rehearsing) {
        captureSlideTiming();
        rehearseSlideStart = performance.now();
      }
      closeContextMenu();
      const previousSlide = this.slides[currentShowIdx];
      currentShowIdx = nextIdx;
      renderShow(previousSlide);
    };

    const nextVisible = () => this._findVisibleSlideIndex(currentShowIdx + 1, 1);
    const prevVisible = () => this._findVisibleSlideIndex(currentShowIdx - 1, -1);

    const closeShow = (discardRehearsal = false, keepInk = undefined) => {
      let saved;
      const totalInkCount = Object.values(slideInks).reduce((sum, list) => sum + (list ? list.length : 0), 0);

      const finishClose = () => {
        if (autoAdvanceTimer) { clearTimeout(autoAdvanceTimer); autoAdvanceTimer = null; }
        if (controlsHideTimer) { clearTimeout(controlsHideTimer); controlsHideTimer = null; }
        if (showNumberTimer) { clearTimeout(showNumberTimer); showNumberTimer = null; }
        if (rehearsing && discardRehearsal) {
          if (rehearseInterval) clearInterval(rehearseInterval);
        } else {
          saved = rehearsing ? finishRehearsal() : undefined;
        }
        keyTarget.removeEventListener("keydown", keyHandler, true);
        if (globalShortcutManager.getActiveScope?.() === "slides-show") {
          globalShortcutManager.setActiveScope?.(previousShortcutScope);
        }
        closeContextMenu();
        if (overlay.parentNode) overlay.parentNode.removeChild(overlay);
        if (previousFocused && typeof previousFocused.focus === "function") {
          try { previousFocused.focus(); } catch (_) {}
        }
        if (this._activeShowCleanup === cleanupShow) this._activeShowCleanup = null;
        return saved;
      };

      if (totalInkCount > 0 && !discardRehearsal) {
        if (keepInk === true) {
          saveInkAsShapes();
          return finishClose();
        } else if (keepInk === false) {
          return finishClose();
        } else {
          const inkOverlay = document.createElement("div");
          inkOverlay.className = "vno-dialog-overlay vno-ink-dialog";
          inkOverlay.setAttribute?.("role", "dialog");
          inkOverlay.setAttribute?.("aria-modal", "true");
          inkOverlay.style.cssText = "position:fixed;inset:0;background:rgba(0,0,0,0.5);display:flex;align-items:center;justify-content:center;z-index:10002;";
          inkOverlay.innerHTML = `
            <div class="vno-dialog-box" style="width:380px;background:var(--vno-bg-surface, #fff);border-radius:8px;padding:20px;box-shadow:0 12px 32px rgba(0,0,0,0.3);color:var(--vno-text-primary, #0f172a);" role="dialog" aria-modal="true">
              <h3 style="margin:0 0 10px;font-size:16px;font-weight:700;">${t("slidesDialogs.keepInkTitle", "Slide")}</h3>
              <p style="margin:0 0 20px;font-size:13px;line-height:1.5;">${t("slidesDialogs.keepInkPrompt", "Bạn có muốn giữ lại các chú thích bằng nét vẽ không?")}</p>
              <div style="display:flex;justify-content:flex-end;gap:10px;">
                <button type="button" class="vno-btn vno-btn-primary" id="vno-ink-keep-btn" style="padding:6px 16px;">${t("slidesDialogs.keepInkKeep", "Giữ")}</button>
                <button type="button" class="vno-btn" id="vno-ink-discard-btn" style="padding:6px 16px;">${t("slidesDialogs.keepInkDiscard", "Bỏ")}</button>
              </div>
            </div>
          `;
          document.body.appendChild(inkOverlay);
          const keepBtn = inkOverlay.querySelector("#vno-ink-keep-btn");
          const discardBtn = inkOverlay.querySelector("#vno-ink-discard-btn");
          const onInkKey = (ke) => {
            if (ke.key === "Escape") {
              ke.preventDefault?.();
              document.removeEventListener("keydown", onInkKey);
              if (inkOverlay.parentNode) inkOverlay.parentNode.removeChild(inkOverlay);
              finishClose();
            } else if (ke.key === "Enter") {
              ke.preventDefault?.();
              document.removeEventListener("keydown", onInkKey);
              if (inkOverlay.parentNode) inkOverlay.parentNode.removeChild(inkOverlay);
              saveInkAsShapes();
              finishClose();
            }
          };
          document.addEventListener("keydown", onInkKey);
          keepBtn?.addEventListener?.("click", () => {
            document.removeEventListener("keydown", onInkKey);
            if (inkOverlay.parentNode) inkOverlay.parentNode.removeChild(inkOverlay);
            saveInkAsShapes();
            finishClose();
          });
          discardBtn?.addEventListener?.("click", () => {
            document.removeEventListener("keydown", onInkKey);
            if (inkOverlay.parentNode) inkOverlay.parentNode.removeChild(inkOverlay);
            finishClose();
          });
          keepBtn?.focus?.();
          return saved;
        }
      }

      return finishClose();
    };
    const cleanupShow = () => closeShow(true, false);

    const advanceShow = () => {
      if (currentShowIdx < 0) {
        closeShow();
        return;
      }
      const n = nextVisible();
      if (n >= 0) {
        goToSlide(n);
        return;
      }
      if (this.getSlideShowSettings().loopUntilEsc) {
        const first = this._firstVisibleSlideIndex();
        if (first >= 0) goToSlide(first);
        return;
      }
      closeShow();
    };

    const rewindShow = () => {
      if (currentShowIdx < 0) return;
      const n = prevVisible();
      if (n >= 0) goToSlide(n);
    };

    const keyHandler = (e) => {
      if (contextMenuEl && e.key === "Escape") {
        e.preventDefault?.();
        closeContextMenu();
        return;
      }
      if (e.ctrlKey || e.metaKey) {
        const k = (e.key || "").toLowerCase();
        if (k === "p") {
          e.preventDefault?.();
          e.stopPropagation?.();
          e.stopImmediatePropagation?.();
          setPointerMode("pen");
          return;
        } else if (k === "l") {
          e.preventDefault?.();
          e.stopPropagation?.();
          e.stopImmediatePropagation?.();
          setPointerMode("laser");
          return;
        } else if (k === "a") {
          e.preventDefault?.();
          e.stopPropagation?.();
          e.stopImmediatePropagation?.();
          setPointerMode("arrow");
          return;
        }
        return;
      }
      if (e.altKey) return;
      const k = e.key;
      if (/^\d$/.test(k)) {
        e.preventDefault?.();
        showNumberBuffer = `${showNumberBuffer}${k}`.slice(-3);
        if (showNumberTimer) clearTimeout(showNumberTimer);
        showNumberTimer = setTimeout(() => { showNumberBuffer = ""; showNumberTimer = null; }, 2000);
        revealShowControls();
        return;
      }
      if (k === "e" || k === "E") {
        e.preventDefault?.();
        eraseInkOnCurrentSlide();
        return;
      }
      if (k === "Escape") {
        e.preventDefault?.();
        if (pointerMode === "pen") {
          setPointerMode("arrow");
          return;
        }
        closeShow();
      } else if (k === "Enter" && showNumberBuffer) {
        e.preventDefault?.();
        const requested = Number(showNumberBuffer);
        showNumberBuffer = "";
        if (showNumberTimer) { clearTimeout(showNumberTimer); showNumberTimer = null; }
        if (requested >= 1 && requested <= this.slides.length) {
          const target = this._findVisibleSlideIndex(requested - 1, 1);
          if (target >= 0) goToSlide(target);
        }
      } else if (k === " " || k === "ArrowRight" || k === "ArrowDown" || k === "PageDown" || k === "Enter" || k === "n" || k === "N") {
        e.preventDefault?.();
        advanceShow();
      } else if (k === "ArrowLeft" || k === "ArrowUp" || k === "PageUp" || k === "Backspace" || k === "p" || k === "P") {
        e.preventDefault?.();
        rewindShow();
      } else if (k === "Home") {
        e.preventDefault?.();
        const first = this._firstVisibleSlideIndex();
        if (first >= 0 && first !== currentShowIdx) goToSlide(first);
      } else if (k === "End") {
        e.preventDefault?.();
        const last = this._findVisibleSlideIndex(this.slides.length - 1, -1);
        if (last >= 0 && last !== currentShowIdx) goToSlide(last);
      } else if (k === "Tab") {
        trapFocus(overlay, e);
      }
    };

    showControlsEl = document.createElement("div");
    showControlsEl.className = "vno-slideshow-controls";
    if (showControlsEl.dataset) showControlsEl.dataset.visible = "false";
    showControlsEl.setAttribute?.("role", "toolbar");
    showControlsEl.setAttribute?.("aria-label", t("slidesDialogs.showControls", "Điều khiển trình chiếu"));
    showControlsEl.innerHTML = `
      <button type="button" data-show-control="previous" title="${this._escapeHtml(t("slidesDialogs.showPrevious", "Trang trước (←)"))}" aria-label="${this._escapeHtml(t("slidesDialogs.showPrevious", "Trang trước (←)"))}">◀</button>
      <span class="vno-slideshow-control-counter" role="status" aria-live="polite"></span>
      <button type="button" data-show-control="next" title="${this._escapeHtml(t("slidesDialogs.showNext", "Trang tiếp (Space hoặc →)"))}" aria-label="${this._escapeHtml(t("slidesDialogs.showNext", "Trang tiếp (Space hoặc →)"))}">▶</button>
      <button type="button" data-show-control="pen" title="${this._escapeHtml(t("slidesDialogs.showPen", "Bút vẽ (Ctrl+P)"))}" aria-label="${this._escapeHtml(t("slidesDialogs.showPen", "Bút vẽ (Ctrl+P)"))}">${this._escapeHtml(t("slidesDialogs.showPenShort", "Bút"))}</button>
      <button type="button" data-show-control="laser" title="${this._escapeHtml(t("slidesDialogs.showLaser", "Con trỏ laser (Ctrl+L)"))}" aria-label="${this._escapeHtml(t("slidesDialogs.showLaser", "Con trỏ laser (Ctrl+L)"))}">${this._escapeHtml(t("slidesDialogs.showLaserShort", "Laser"))}</button>
      <button type="button" data-show-control="exit" title="${this._escapeHtml(t("slidesDialogs.showExit", "Kết thúc (Esc)"))}" aria-label="${this._escapeHtml(t("slidesDialogs.showExit", "Kết thúc (Esc)"))}">${this._escapeHtml(t("slidesDialogs.showExitShort", "Kết thúc"))}</button>`;
    showCounterEl = showControlsEl.querySelector?.(".vno-slideshow-control-counter") || null;
    if (showCounterEl) showCounterEl.textContent = t("slidesDialogs.slideCounter", { current: currentShowIdx + 1, total: this.slides.length });
    showControlsEl.addEventListener("click", (event) => {
      const control = event.target?.closest?.("[data-show-control]");
      if (!control) return;
      event.preventDefault?.();
      event.stopPropagation?.();
      event.stopImmediatePropagation?.();
      const action = control.dataset.showControl;
      if (action === "previous") rewindShow();
      else if (action === "next") advanceShow();
      else if (action === "pen") setPointerMode("pen");
      else if (action === "laser") setPointerMode("laser");
      else if (action === "exit") closeShow();
    });
    overlay.appendChild(showControlsEl);
    const hideShowControls = () => {
      showControlsEl.classList?.remove?.("is-visible");
      if (showControlsEl.dataset) showControlsEl.dataset.visible = "false";
      overlay.classList?.remove?.("vno-slideshow-controls-visible");
      if (pointerMode === "arrow") overlay.classList?.add?.("vno-slideshow-cursor-idle");
      controlsHideTimer = null;
    };
    revealShowControls = () => {
      if (!showControlsEl) return;
      showControlsEl.classList?.add?.("is-visible");
      if (showControlsEl.dataset) showControlsEl.dataset.visible = "true";
      overlay.classList?.add?.("vno-slideshow-controls-visible");
      overlay.classList?.remove?.("vno-slideshow-cursor-idle");
      if (controlsHideTimer) clearTimeout(controlsHideTimer);
      controlsHideTimer = setTimeout(hideShowControls, 2000);
    };
    showControlsEl.addEventListener("focusin", revealShowControls);
    overlay.classList?.add?.("vno-slideshow-cursor-idle");

    const previousShortcutScope = globalShortcutManager.getActiveScope?.() ?? "slides";
    globalShortcutManager.setActiveScope?.("slides-show");
    const keyTarget = typeof window !== "undefined" && window.addEventListener
      && window.document?.defaultView === window && window.document === document
      ? window
      : document;
    keyTarget.addEventListener("keydown", keyHandler, true);
    this._activeShowCleanup?.();
    this._activeShowCleanup = cleanupShow;
    overlay.addEventListener?.("click", (e) => {
      if (e.target && e.target.closest && e.target.closest("video, audio, .vno-rehearse-timer-box, .vno-slideshow-context-menu, .vno-slideshow-controls, .vno-ink-dialog")) return;
      if (pointerMode !== "arrow") return;
      // Kích hoạt: bấm vào hình nào thì chạy hiệu ứng gắn với hình đó (và không chuyển trang).
      const hitIds = new Set();
      for (let node = e.target; node && node !== overlay; node = node.parentNode) {
        const sid = node.getAttribute?.("data-vno-shape-id");
        if (sid != null) hitIds.add(String(sid));
      }
      if (hitIds.size) {
        let fired = false;
        content.querySelectorAll?.("[data-vno-anim-triggers]")?.forEach?.((el) => {
          let groups = [];
          try { groups = JSON.parse(el.getAttribute("data-vno-anim-triggers") || "[]"); } catch (_) { groups = []; }
          for (const group of groups) {
            if (!hitIds.has(String(group.id))) continue;
            el.style.animation = "none";
            void el.offsetWidth;
            el.style.cssText += `;${group.css}`;
            fired = true;
          }
        });
        if (fired) { e.preventDefault?.(); e.stopPropagation?.(); return; }
      }
      const actionEl = e.target?.closest?.("[data-vno-action]");
      if (actionEl) {
        const shapeId = actionEl.getAttribute?.("data-vno-shape-id");
        const shape = this.slides[currentShowIdx]?.shapes?.find(item => String(item.id) === String(shapeId));
        let action = shape?.action;
        if (typeof action === "string" || typeof action === "number") action = { action: action };
        action ||= {};
        const href = action.href || shape?.href || (typeof shape?.action === "string" && /^https?:/i.test(shape.action) ? shape.action : "");
        if (href && /^https?:\/\//i.test(href)) {
          e.preventDefault?.(); e.stopPropagation?.();
          globalThis.window?.open?.(href, "_blank", "noopener");
          return;
        }
        const kind = String(action.action || "").toLowerCase();
        if (["next-page", "nextslide", "1"].includes(kind)) { e.preventDefault?.(); e.stopPropagation?.(); advanceShow(); return; }
        if (["previous-page", "previousslide", "2"].includes(kind)) { e.preventDefault?.(); e.stopPropagation?.(); rewindShow(); return; }
        if (["first-page", "firstslide", "3"].includes(kind)) { e.preventDefault?.(); e.stopPropagation?.(); const first = this._firstVisibleSlideIndex(); if (first >= 0) goToSlide(first); return; }
        if (["last-page", "lastslide", "4"].includes(kind)) { e.preventDefault?.(); e.stopPropagation?.(); const last = this._findVisibleSlideIndex(this.slides.length - 1, -1); if (last >= 0) goToSlide(last); return; }
        if (kind === "show-page" || kind === "specific-slide") {
          const pageId = String(href || "").replace(/^#/, "");
          const index = this.slides.findIndex(item => String(item.id) === pageId);
          if (index >= 0) { e.preventDefault?.(); e.stopPropagation?.(); goToSlide(index); return; }
        }
        if (["stop", "end-show"].includes(kind)) { e.preventDefault?.(); e.stopPropagation?.(); closeShow(); return; }
      }
      // «Khi nhấp chuột» tắt trong Chuyển tiếp > Thời gian: nhấp chuột không chuyển trang (phím vẫn chuyển được).
      if (this.slides[currentShowIdx]?.transition?.advanceOnClick === false) return;
      advanceShow();
    });

    overlay.focus?.();

    const handle = {
      close: (keepInk) => closeShow(false, keepInk),
      next: advanceShow,
      prev: rewindShow,
      getIndex: () => currentShowIdx,
      getTitle: () => this.slides[currentShowIdx]?.title || "",
      getTimeline: () => this.getAnimationTimeline(this.slides[currentShowIdx]),
      isEmpty: currentShowIdx < 0,
      getPointerMode: () => pointerMode,
      setPointerMode,
      getPenColor: () => penColor,
      setPenColor,
      drawStroke,
      getStrokes: () => (slideInks[currentShowIdx] || []).slice(),
      getAllStrokes: () => ({ ...slideInks }),
      eraseInk: eraseInkOnCurrentSlide,
      overlay
    };
    if (rehearsing) handle.getTimings = () => rehearseTimings.slice();
    return handle;
  }

  /**
   * Bắt đầu Tập dượt hẹn giờ (PowerPoint Rehearse Timings) — trình chiếu toàn màn hình thật
   * với đồng hồ đếm thời gian thật (performance.now()), ghi thời gian thật đã dừng ở mỗi
   * slide, và hỏi lưu/hủy khi kết thúc (Esc hoặc slide cuối).
   */
  startRehearseTimings(startIndex) {
    return this.startSlideShow(startIndex, { rehearsal: true });
  }

  exitSlideShow(discardRehearsal = true) {
    if (typeof this._activeShowCleanup === "function") {
      this._activeShowCleanup(discardRehearsal);
      this._activeShowCleanup = null;
      return true;
    }
    const overlay = typeof document !== "undefined" ? document.querySelector(".vno-slideshow-overlay") : null;
    if (overlay) {
      overlay.remove();
      return true;
    }
    return false;
  }

  startPresenterMode(startIndex) {
    if (typeof document === "undefined" || !document.createElement) return false;
    const previousFocused = document.activeElement;
    const idx = startIndex !== undefined ? startIndex : this.currentSlideIndex;
    let currentShowIdx = this._resolveShowStartIndex(idx);
    let secondsElapsed = 0;
    let timerInterval = null;

    const overlay = document.createElement("div");
    overlay.className = "vno-presenter-overlay";
    overlay.setAttribute?.("role", "dialog");
    overlay.setAttribute?.("aria-modal", "true");
    overlay.setAttribute?.("aria-label", t("slidesDialogs.presenterTitle", "Chế độ người thuyết trình"));
    overlay.setAttribute?.("tabindex", "-1");

    const formatTime = (secs) => {
      const h = String(Math.floor(secs / 3600)).padStart(2, "0");
      const m = String(Math.floor((secs % 3600) / 60)).padStart(2, "0");
      const s = String(secs % 60).padStart(2, "0");
      return `${h}:${m}:${s}`;
    };

    const getClockTime = () => {
      const now = new Date();
      return now.toLocaleTimeString("vi-VN", { hour12: false });
    };

    overlay.innerHTML = `
      <div class="vno-presenter-header">
        <div class="vno-presenter-brand">
          <strong>${t("slidesDialogs.presenterHeader", "CHẾ ĐỘ NGƯỜI THUYẾT TRÌNH (PRESENTER VIEW)")}</strong>
          <span style="font-size:11px;opacity:0.7;margin-left:8px;">• Slide</span>
        </div>
        <div class="vno-presenter-clocks">
          <div class="vno-presenter-timer-box" title="${t("slidesDialogs.elapsedTime", "Thời gian thuyết trình")}" role="timer" aria-label="${t("slidesDialogs.elapsedTime", "Thời gian thuyết trình")}">
            <span style="font-size:11px;opacity:0.7;">${t("slidesDialogs.elapsedLabel", "ĐÃ THUYẾT TRÌNH:")}</span>
            <strong id="vno-presenter-timer">00:00:00</strong>
          </div>
          <div class="vno-presenter-clock-box" title="${t("slidesDialogs.actualClock", "Đồng hồ thực tế")}" role="timer" aria-label="${t("slidesDialogs.actualClock", "Đồng hồ thực tế")}">
            <span style="font-size:11px;opacity:0.7;">${t("slidesDialogs.clockLabel", "ĐỒNG HỒ:")}</span>
            <strong id="vno-presenter-clock">${getClockTime()}</strong>
          </div>
        </div>
        <button type="button" class="vno-btn vno-btn-sm vno-presenter-exit-btn" id="vno-presenter-close" aria-label="${t("slidesDialogs.exitPresenterAria", "Thoát chế độ người thuyết trình (Esc)")}">${t("slidesDialogs.presenterExit", "✕ Thoát (Esc)")}</button>
      </div>

      <div class="vno-presenter-body">
        <!-- Cột trái: Slide hiện tại & Điều hướng -->
        <div class="vno-presenter-left-col">
          <div class="vno-presenter-slide-viewport" id="vno-presenter-slide-view"></div>
          <div class="vno-presenter-nav-bar">
            <button type="button" class="vno-btn" id="vno-presenter-prev" title="${t("slidesDialogs.prevSlideTitle", "Trang trước (←)")}" aria-label="${t("slidesDialogs.prevSlideTitle", "Trang trước (←)")}">${t("slidesDialogs.prevSlide", "◄ Trang trước")}</button>
            <span class="vno-presenter-counter" id="vno-presenter-counter">${t("slidesDialogs.slideCounter", { current: currentShowIdx + 1, total: this.slides.length })}</span>
            <button type="button" class="vno-btn vno-btn-primary" id="vno-presenter-next" title="${t("slidesDialogs.nextSlideTitle", "Trang tiếp (Space hoặc →)")}" aria-label="${t("slidesDialogs.nextSlideTitle", "Trang tiếp (Space hoặc →)")}">${t("slidesDialogs.nextSlide", "Trang tiếp ►")}</button>
          </div>
        </div>

        <!-- Cột phải: Ghi chú thuyết trình & Trang kế tiếp -->
        <div class="vno-presenter-right-col">
          <!-- Ghi chú -->
          <div class="vno-presenter-notes-box">
            <div class="vno-presenter-box-header">
              <span>${t("slidesDialogs.speakerNotesTitle", "📝 Ghi chú người thuyết trình")}</span>
              <div class="vno-presenter-font-controls">
                <button type="button" class="vno-btn vno-btn-sm" id="vno-notes-font-dec" title="${t("slidesDialogs.notesFontDecTitle", "Thu nhỏ chữ")}" aria-label="${t("slidesDialogs.notesFontDec", "Thu nhỏ cỡ chữ ghi chú")}">A-</button>
                <button type="button" class="vno-btn vno-btn-sm" id="vno-notes-font-inc" title="${t("slidesDialogs.notesFontIncTitle", "Phóng to chữ")}" aria-label="${t("slidesDialogs.notesFontInc", "Phóng to cỡ chữ ghi chú")}">A+</button>
              </div>
            </div>
            <div class="vno-presenter-notes-text" id="vno-presenter-notes-text"></div>
          </div>

          <!-- Trang kế tiếp -->
          <div class="vno-presenter-next-box">
            <div class="vno-presenter-box-header">
              <span>${t("slidesDialogs.nextSlideTitle", "⏭ Trang tiếp theo")}</span>
            </div>
            <div class="vno-presenter-next-preview" id="vno-presenter-next-preview"></div>
          </div>
        </div>
      </div>
    `;

    document.body.appendChild(overlay);

    const slideViewEl = overlay.querySelector("#vno-presenter-slide-view");
    const counterEl = overlay.querySelector("#vno-presenter-counter");
    const notesTextEl = overlay.querySelector("#vno-presenter-notes-text");
    const nextPreviewEl = overlay.querySelector("#vno-presenter-next-preview");
    const timerEl = overlay.querySelector("#vno-presenter-timer");
    const clockEl = overlay.querySelector("#vno-presenter-clock");

    let notesFontSize = 16;

    const renderPresenterState = () => {
      const s = this.slides[currentShowIdx];
      const theme = this.masterTheme || {};
      if (!s) {
        if (slideViewEl) {
          slideViewEl.innerHTML = `<div class="vno-slideshow-empty-hidden" style="padding:32px;text-align:center;">${this._escapeHtml(t("slidesDialogs.allHiddenMessage", "Tất cả trang chiếu đang bị ẩn."))}</div>`;
        }
        if (counterEl) counterEl.textContent = t("slidesDialogs.slideCounter", { current: 0, total: this.slides.length });
        if (nextPreviewEl) nextPreviewEl.innerHTML = "";
        return;
      }

      const shapesHtml = (s.shapes || []).map((shape) => {
        const pos = `position:absolute;left:${shape.x * 0.7}px;top:${shape.y * 0.7}px;width:${shape.w * 0.7}px;height:${shape.h * 0.7}px;`;
        if (shape.type === "image" && shape.src) {
          const cropInfo = this._computeImageCropStyles(shape);
          if (cropInfo) {
            return `<div style="${pos}overflow:hidden;"><img src="${shape.src}" style="position:absolute;width:${cropInfo.wPct}%;height:${cropInfo.hPct}%;left:-${cropInfo.leftPct}%;top:-${cropInfo.topPct}%;max-width:none;max-height:none;object-fit:fill;" /></div>`;
          }
          return `<img src="${shape.src}" style="${pos}object-fit:contain;" />`;
        }
        const isDiagramNode = !!(shape.diagramGroupId || shape.diagramRole === "node");
        const radius = shape.type === "ellipse" ? "50%" : (isDiagramNode ? "4px" : "0px");
        const border = (shape.stroke || shape.strokeColor) ? `border:1px solid ${shape.stroke || shape.strokeColor};box-sizing:border-box;` : "";
        return `<div style="${pos}background:${shape.fill || shape.color || "#3b82f6"};border-radius:${radius};${border}"></div>`;
      }).join("");

      const layout = s.layoutType || "title-content";
      let cardBodyHtml = "";
      if (layout === "blank") {
        cardBodyHtml = `
          <div style="position:relative;flex:1;min-height:120px;">${shapesHtml}</div>
        `;
      } else if (layout === "title-only") {
        cardBodyHtml = `
          <div style="flex:1;display:flex;align-items:center;justify-content:center;text-align:center;padding:12px;">
            <h2 style="font-size:26px;font-weight:800;color:${theme.titleColor || "#0f172a"};margin:0;">${this._escapeShapeText(s.title)}</h2>
          </div>
          <div style="position:relative;min-height:40px;">${shapesHtml}</div>
        `;
      } else if (layout === "two-content") {
        cardBodyHtml = `
          <h2 style="font-size:22px;font-weight:800;color:${theme.titleColor || "#0f172a"};margin-bottom:12px;">${this._escapeShapeText(s.title)}</h2>
          <div style="display:flex;gap:14px;flex:1;font-size:12px;line-height:1.5;color:${theme.bodyColor || "#334155"};">
            <div style="flex:1;white-space:pre-line;">${this._escapeShapeText(s.body)}</div>
            <div style="flex:1;white-space:pre-line;border-left:1px dashed #cbd5e1;padding-left:8px;">${s.body2 || ""}</div>
          </div>
          <div style="position:relative;min-height:40px;">${shapesHtml}</div>
        `;
      } else {
        // title-content
        cardBodyHtml = `
          <h2 style="font-size:24px;font-weight:800;color:${theme.titleColor || "#0f172a"};margin-bottom:14px;">${this._escapeShapeText(s.title)}</h2>
          <div style="font-size:14px;line-height:1.6;color:${theme.bodyColor || "#334155"};white-space:pre-line;">${this._escapeShapeText(s.body)}</div>
          <div style="position:relative;flex:1;min-height:120px;">${shapesHtml}</div>
        `;
      }

      if (slideViewEl) {
        slideViewEl.innerHTML = `
          <div class="vno-presenter-slide-card" style="font-family:${theme.fontFamily || "sans-serif"};background:${theme.bgColor || "#ffffff"};display:flex;flex-direction:column;">
            <div class="vno-slide-master-accent" style="background:${theme.accentColor || "#b53818"};"></div>
            <div style="font-size:10px;font-weight:700;color:${theme.accentColor || "#b53818"};margin-bottom:8px;">${theme.logoText || "3T OFFICE"}</div>
            ${cardBodyHtml}
            <div style="font-size:9px;color:${theme.bodyColor || "#475569"};display:flex;justify-content:space-between;border-top:1px solid #e2e8f0;padding-top:4px;margin-top:auto;">
              <span>${theme.footerText || t("slidesDialogs.footerDoc", "Tài liệu thuyết trình")}</span>
              <span>${t("slidesDialogs.slideCounter", { current: currentShowIdx + 1, total: this.slides.length })}</span>
            </div>
          </div>
        `;
      }

      if (counterEl) {
        counterEl.textContent = t("slidesDialogs.slideCounter", { current: currentShowIdx + 1, total: this.slides.length });
      }

      if (notesTextEl) {
        if (s.notes && s.notes.trim()) {
          notesTextEl.textContent = s.notes;
          notesTextEl.style.fontStyle = "normal";
          notesTextEl.style.color = "#f1f5f9";
        } else {
          notesTextEl.textContent = t("slidesDialogs.noNotes", "(Chưa có ghi chú cho trang chiếu này. Bạn có thể nhập ghi chú ở bảng Ghi chú dưới canvas khi biên tập).");
          notesTextEl.style.fontStyle = "italic";
          notesTextEl.style.color = "#94a3b8";
        }
        notesTextEl.style.fontSize = `${notesFontSize}px`;
      }

      if (nextPreviewEl) {
        const nextIdx = this._findVisibleSlideIndex(currentShowIdx + 1, 1);
        if (nextIdx >= 0) {
          const nextSlide = this.slides[nextIdx];
          nextPreviewEl.innerHTML = `
            <div style="font-weight:700;font-size:13px;color:#38bdf8;margin-bottom:4px;">${t("slidesDialogs.slideElapsed", "Trang")} ${nextIdx + 1}: ${this._escapeShapeText(nextSlide.title)}</div>
            <div style="font-size:11px;color:#cbd5e1;line-height:1.4;white-space:pre-line;">${this._escapeShapeText((nextSlide.body || "").substring(0, 120))}...</div>
          `;
        } else {
          nextPreviewEl.innerHTML = `
            <div style="font-size:12px;color:#94a3b8;font-style:italic;padding:12px 0;">
              ${t("slidesDialogs.endOfShow", "Đây là trang chiếu cuối cùng.")}
            </div>
          `;
        }
      }
    };

    renderPresenterState();

    timerInterval = setInterval(() => {
      secondsElapsed++;
      if (timerEl) timerEl.textContent = formatTime(secondsElapsed);
      if (clockEl) clockEl.textContent = getClockTime();
    }, 1000);

    const closePresenter = () => {
      if (timerInterval) clearInterval(timerInterval);
      document.removeEventListener("keydown", keyHandler);
      if (globalShortcutManager.getActiveScope?.() === "slides-show") {
        globalShortcutManager.setActiveScope?.(previousPresenterScope);
      }
      if (overlay.parentNode) overlay.parentNode.removeChild(overlay);
      if (previousFocused && typeof previousFocused.focus === "function") {
        try { previousFocused.focus(); } catch (_) {}
      }
      if (this._activePresenterCleanup === closePresenter) this._activePresenterCleanup = null;
    };

    const nextSlide = () => {
      const n = this._findVisibleSlideIndex(currentShowIdx + 1, 1);
      if (n >= 0) {
        currentShowIdx = n;
        renderPresenterState();
        return;
      }
      if (this.getSlideShowSettings().loopUntilEsc) {
        const first = this._firstVisibleSlideIndex();
        if (first >= 0) {
          currentShowIdx = first;
          renderPresenterState();
        }
      }
    };

    const prevSlide = () => {
      const n = this._findVisibleSlideIndex(currentShowIdx - 1, -1);
      if (n >= 0) {
        currentShowIdx = n;
        renderPresenterState();
      }
    };

    overlay.querySelector("#vno-presenter-close")?.addEventListener("click", closePresenter);
    overlay.querySelector("#vno-presenter-next")?.addEventListener("click", nextSlide);
    overlay.querySelector("#vno-presenter-prev")?.addEventListener("click", prevSlide);

    overlay.querySelector("#vno-notes-font-inc")?.addEventListener("click", () => {
      if (notesFontSize < 28) {
        notesFontSize += 2;
        if (notesTextEl) notesTextEl.style.fontSize = `${notesFontSize}px`;
      }
    });

    overlay.querySelector("#vno-notes-font-dec")?.addEventListener("click", () => {
      if (notesFontSize > 12) {
        notesFontSize -= 2;
        if (notesTextEl) notesTextEl.style.fontSize = `${notesFontSize}px`;
      }
    });

    const keyHandler = (e) => {
      if (e.ctrlKey || e.altKey || e.metaKey) return;
      const k = e.key;
      if (k === "Escape") {
        closePresenter();
      } else if (k === " " || k === "ArrowRight" || k === "ArrowDown" || k === "PageDown" || k === "Enter" || k === "n" || k === "N") {
        if (k === "Enter" && e.target?.closest?.("button")) return;
        e.preventDefault();
        nextSlide();
      } else if (k === "ArrowLeft" || k === "ArrowUp" || k === "PageUp" || k === "Backspace" || k === "p" || k === "P") {
        e.preventDefault();
        prevSlide();
      } else if (k === "Tab") {
        trapFocus(overlay, e);
      }
    };

    // Như màn chiếu F5: tạm tắt phím tắt soạn thảo (Page Down/Delete/F5…) trong lúc thuyết trình.
    const previousPresenterScope = globalShortcutManager.getActiveScope?.() ?? "slides";
    globalShortcutManager.setActiveScope?.("slides-show");
    document.addEventListener("keydown", keyHandler);
    this._activePresenterCleanup?.();
    this._activePresenterCleanup = closePresenter;
    overlay.querySelector("#vno-presenter-next")?.focus?.();
    return {
      close: closePresenter,
      next: nextSlide,
      prev: prevSlide,
      getIndex: () => currentShowIdx,
      getTitle: () => this.slides[currentShowIdx]?.title || "",
      isEmpty: currentShowIdx < 0,
      overlay
    };
  }

  destroy() {
    this.closeSlideSorter();
    this._activeShowCleanup?.();
    this._activePresenterCleanup?.();
    this._activeShowCleanup = null;
    this._activePresenterCleanup = null;
    if (typeof window !== "undefined" && this._windowKeyHandler) {
      window.removeEventListener("keydown", this._windowKeyHandler);
      this._windowKeyHandler = null;
    }
  }

  /**
   * Đặt lại bản trình chiếu về trạng thái trang trắng ban đầu (1 slide duy nhất).
   * @param {string} [defaultTitle]
   */
  resetToBlank(defaultTitle = "") {
    this.cancelFormatPainter();
    this.closeSlideSorter();
    this._activeShowCleanup?.();
    this._activePresenterCleanup?.();
    this._activeShowCleanup = null;
    this._activePresenterCleanup = null;

    this.slides = [
      {
        id: 1,
        title: defaultTitle,
        body: "",
        layoutType: "title-content",
        shapes: [],
        comments: [],
        notes: "",
        titleAnimation: { type: "none", duration: 500, delay: 0 },
        hidden: false
      }
    ];
    this.currentSlideIndex = 0;
    this.sections = [];
    this.collapsedSectionIds = new Set();
    this.undoStack = [];
    this.redoStack = [];
    this.selectedTarget = null;
    this.slideShowSettings = {
      loopUntilEsc: false,
      showWithoutNarration: false,
      useTimings: true,
      pointerColor: "#DC2626"
    };
    this.toggleAnimationPane(false);
    this.masterTheme = {
      themeId: "modern-blue",
      fontFamily: "Inter, 'Segoe UI', sans-serif",
      titleColor: "#1e3a8a",
      bodyColor: "#334155",
      accentColor: "#2563eb",
      bgColor: "#f8fafc",
      logoText: "",
      footerText: "",
      showLogo: false,
      showFooter: false
    };
    // Bản mới = khổ Widescreen PowerPoint (960 × 540 pt) với 1 px canvas = 1 pt; không còn là tệp mở từ ngoài.
    this.imported = false;
    this.ptPerPx = 1;
    this.slideSize = { preset: "wide", width: 960, height: 540 };
    this.headerFooter = {
      showDate: false,
      showSlideNumber: false,
      showFooter: false,
      footerText: this.masterTheme.footerText,
      dateFormat: "dd/MM/yyyy",
      applyToAll: true
    };
    this.transitionConfig = {
      type: "fade",
      duration: 500
    };

    if (this.canvasEl) {
      this._applySlideSizeToDom();
      this.selectSlide(0);
      this._renderThumbnails();
      this.applySlideMaster(this.masterTheme);
      this._syncUndoRedoState();
      this._applyViewState();
      this._syncCommandStates();
    }
  }

  // =========================================================================
  // VIEW TAB METHODS (Chế độ xem, Hiển thị, Thu phóng, Cửa sổ mới)
  // =========================================================================

  _escapeHtml(value) {
    if (value === undefined || value === null) return "";
    return String(value)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#39;");
  }

  _syncCommandStates() {
    if (typeof globalCommandBus === "undefined" || !globalCommandBus?.updateState) return;
    this._syncUndoRedoState();
    globalCommandBus.updateState("slides.view.normal", { checked: this.presentationView === "normal" });
    globalCommandBus.updateState("slides.view.slideSorter", { checked: this.presentationView === "slideSorter" });
    globalCommandBus.updateState("slides.view.reading", { checked: this.presentationView === "reading" });
    globalCommandBus.updateState("slides.notes.toggle", { checked: !!this.isNotesVisible });
    globalCommandBus.updateState("slides.view.ruler", { checked: !!this.rulerVisible });
    globalCommandBus.updateState("slides.view.gridlines", { checked: !!this.gridlinesVisible });
    globalCommandBus.updateState("slides.view.guides", { checked: !!this.guidesVisible });
    globalCommandBus.updateState("slides.slide.toggleHidden", {
      checked: !!this.slides[this.currentSlideIndex]?.hidden
    });
    const hasComments = this._listComments().length > 0;
    globalCommandBus.updateState("slides.review.commentDelete", { enabled: hasComments });
    globalCommandBus.updateState("slides.review.commentPrevious", { enabled: hasComments });
    globalCommandBus.updateState("slides.review.commentNext", { enabled: hasComments });
    globalCommandBus.updateState("slides.review.commentResolve", { enabled: hasComments });
    globalCommandBus.updateState("slides.animation.pane", { checked: !!this.isAnimationPaneVisible });
    globalCommandBus.updateState("slides.arrange.alignToSlide", { checked: !!this.alignToSlideMode });

    const slide = this.slides ? this.slides[this.currentSlideIndex] : null;
    let selectedShape = null;
    if (slide && Array.isArray(slide.shapes)) {
      if (this.selectedTarget != null) {
        selectedShape = slide.shapes.find(s => String(s.id) === String(this.selectedTarget)) || null;
      }
      if (!selectedShape && this.selectedShapeIds && this.selectedShapeIds.size > 0) {
        const firstId = this.selectedShapeIds.values().next().value;
        selectedShape = slide.shapes.find(s => String(s.id) === String(firstId)) || null;
      }
    }
    const hasShape = !!selectedShape;
    const currentVAlign = hasShape ? (selectedShape.textVAlign || "middle") : null;
    const currentDirection = hasShape ? (selectedShape.textDirection || "horizontal") : null;

    globalCommandBus.updateState("slides.text.vAlignTop", { checked: hasShape && currentVAlign === "top" });
    globalCommandBus.updateState("slides.text.vAlignMiddle", { checked: hasShape && currentVAlign === "middle" });
    globalCommandBus.updateState("slides.text.vAlignBottom", { checked: hasShape && currentVAlign === "bottom" });
    globalCommandBus.updateState("slides.text.directionHorizontal", { checked: hasShape && currentDirection === "horizontal" });
    globalCommandBus.updateState("slides.text.directionVertical", { checked: hasShape && currentDirection === "vertical" });
    globalCommandBus.updateState("slides.text.directionVertical270", { checked: hasShape && currentDirection === "vertical270" });
    globalCommandBus.updateState("slides.text.directionStacked", { checked: hasShape && currentDirection === "stacked" });

    const currentSection = this._sectionAtSlide(this.currentSlideIndex);
    const ordered = this._orderedSectionRanges();
    const sectionPos = currentSection ? ordered.findIndex(item => item.section.id === currentSection.id) : -1;
    globalCommandBus.updateState("slides.section.add", { enabled: this.slides.length > 0 });
    globalCommandBus.updateState("slides.section.rename", { enabled: !!currentSection });
    globalCommandBus.updateState("slides.section.remove", { enabled: !!currentSection });
    globalCommandBus.updateState("slides.section.moveUp", { enabled: sectionPos > 0 });
    globalCommandBus.updateState("slides.section.moveDown", {
      enabled: sectionPos >= 0 && sectionPos < ordered.length - 1
    });
  }

  _applyViewState() {
    if (this.canvasEl?.style) {
      this.canvasEl.style.transform = `scale(${this.zoomLevel})`;
      // Cùng gốc với AppShell.setZoom (thanh trượt) để hai đường thu phóng không lệch nhau.
      this.canvasEl.style.transformOrigin = "top center";
      if (this.canvasEl.dataset) {
        this.canvasEl.dataset.zoom = String(this.zoomLevel);
      }
    }
    this._applyZoomFootprint();
    if (this.rulerCornerEl?.style) {
      this.rulerCornerEl.style.display = this.rulerVisible ? "block" : "none";
    }
    if (this.rulerHEl?.style) {
      this.rulerHEl.style.display = this.rulerVisible ? "block" : "none";
      if (this.rulerVisible) this._renderRulerH();
    }
    if (this.rulerVEl?.style) {
      this.rulerVEl.style.display = this.rulerVisible ? "block" : "none";
      if (this.rulerVisible) this._renderRulerV();
    }
    if (this.gridlinesLayer?.style) {
      this.gridlinesLayer.style.display = this.gridlinesVisible ? "block" : "none";
    }
    if (this.guidesLayer?.style) {
      this.guidesLayer.style.display = this.guidesVisible ? "block" : "none";
      if (this.guidesVisible) this._renderGuidesLayer();
    }
    if (this.container?.classList?.toggle) {
      this.container.classList.toggle("vno-slides-ruler-visible", !!this.rulerVisible);
      this.container.classList.toggle("vno-slides-gridlines-visible", !!this.gridlinesVisible);
      this.container.classList.toggle("vno-slides-guides-visible", !!this.guidesVisible);
    }
  }

  _renderRulerH() {
    if (!this.rulerHEl || typeof document === "undefined") return;
    const w = this.slideSize?.width || 960;
    let ticks = "";
    for (let x = 0; x <= w; x += 10) {
      if (x % 100 === 0) {
        ticks += `<line x1="${x}" y1="8" x2="${x}" y2="20" stroke="#94a3b8" stroke-width="1"/>`;
        ticks += `<text x="${x + 2}" y="7" font-size="8" fill="#475569" font-family="monospace">${x}</text>`;
      } else if (x % 50 === 0) {
        ticks += `<line x1="${x}" y1="12" x2="${x}" y2="20" stroke="#cbd5e1" stroke-width="1"/>`;
      } else {
        ticks += `<line x1="${x}" y1="16" x2="${x}" y2="20" stroke="#e2e8f0" stroke-width="1"/>`;
      }
    }
    this.rulerHEl.innerHTML = `
      <svg width="${w}" height="20" viewBox="0 0 ${w} 20" style="display:block;">
        <rect width="${w}" height="20" fill="#f8fafc"/>
        ${ticks}
      </svg>
    `;
  }

  _renderRulerV() {
    if (!this.rulerVEl || typeof document === "undefined") return;
    const h = this.slideSize?.height || 540;
    let ticks = "";
    for (let y = 0; y <= h; y += 10) {
      if (y % 100 === 0) {
        ticks += `<line x1="8" y1="${y}" x2="20" y2="${y}" stroke="#94a3b8" stroke-width="1"/>`;
        ticks += `<text x="2" y="${y + 8}" font-size="8" fill="#475569" font-family="monospace">${y}</text>`;
      } else if (y % 50 === 0) {
        ticks += `<line x1="12" y1="${y}" x2="20" y2="${y}" stroke="#cbd5e1" stroke-width="1"/>`;
      } else {
        ticks += `<line x1="16" y1="${y}" x2="20" y2="${y}" stroke="#e2e8f0" stroke-width="1"/>`;
      }
    }
    this.rulerVEl.innerHTML = `
      <svg width="20" height="${h}" viewBox="0 0 20 ${h}" style="display:block;">
        <rect width="20" height="${h}" fill="#f8fafc"/>
        ${ticks}
      </svg>
    `;
  }

  toggleRuler() {
    this.rulerVisible = !this.rulerVisible;
    this._applyViewState();
    this._syncCommandStates();
    this.options?.shell?.setStatus?.(this.rulerVisible ? "Đã hiện thước đo." : "Đã ẩn thước đo.");
    return true;
  }

  toggleGridlines() {
    this.gridlinesVisible = !this.gridlinesVisible;
    this._applyViewState();
    this._syncCommandStates();
    this.options?.shell?.setStatus?.(this.gridlinesVisible ? "Đã hiện đường lưới." : "Đã ẩn đường lưới.");
    return true;
  }

  _renderGuidesLayer() {
    if (!this.guidesLayer || typeof document === "undefined") return;
    this.guidesLayer.innerHTML = `
      <div class="vno-slide-guide vno-slide-guide-v" style="left: ${this.guideCoords.x}px;">
        <div class="vno-slide-guide-handle" title="Kéo để chỉnh đường gióng dọc"></div>
        <div class="vno-slide-guide-tooltip">X: ${this.guideCoords.x}px</div>
      </div>
      <div class="vno-slide-guide vno-slide-guide-h" style="top: ${this.guideCoords.y}px;">
        <div class="vno-slide-guide-handle" title="Kéo để chỉnh đường gióng ngang"></div>
        <div class="vno-slide-guide-tooltip">Y: ${this.guideCoords.y}px</div>
      </div>
    `;
    this._setupGuidesDrag();
  }

  _setupGuidesDrag() {
    if (!this.guidesLayer || typeof document === "undefined") return;
    const vGuide = this.guidesLayer.querySelector(".vno-slide-guide-v");
    const hGuide = this.guidesLayer.querySelector(".vno-slide-guide-h");
    const vTooltip = vGuide?.querySelector(".vno-slide-guide-tooltip");
    const hTooltip = hGuide?.querySelector(".vno-slide-guide-tooltip");

    if (vGuide) {
      const onMousedownV = (e) => {
        e.preventDefault();
        e.stopPropagation();
        if (vTooltip) vTooltip.style.display = "block";
        const onMousemoveV = (moveEvt) => {
          if (!this.canvasEl) return;
          const rect = this.canvasEl.getBoundingClientRect?.() || { left: 0, width: 960 };
          const scale = this.zoomLevel || 1.0;
          let newX = Math.round((moveEvt.clientX - (rect.left || 0)) / scale);
          const maxW = this.slideSize?.width || 960;
          newX = Math.max(0, Math.min(newX, maxW));
          this.guideCoords.x = newX;
          vGuide.style.left = `${newX}px`;
          if (vTooltip) vTooltip.textContent = `X: ${newX}px`;
        };
        const onMouseupV = () => {
          if (vTooltip) vTooltip.style.display = "none";
          window.removeEventListener("mousemove", onMousemoveV);
          window.removeEventListener("mouseup", onMouseupV);
        };
        window.addEventListener("mousemove", onMousemoveV);
        window.addEventListener("mouseup", onMouseupV);
      };
      vGuide.addEventListener("mousedown", onMousedownV);
    }

    if (hGuide) {
      const onMousedownH = (e) => {
        e.preventDefault();
        e.stopPropagation();
        if (hTooltip) hTooltip.style.display = "block";
        const onMousemoveH = (moveEvt) => {
          if (!this.canvasEl) return;
          const rect = this.canvasEl.getBoundingClientRect?.() || { top: 0, height: 540 };
          const scale = this.zoomLevel || 1.0;
          let newY = Math.round((moveEvt.clientY - (rect.top || 0)) / scale);
          const maxH = this.slideSize?.height || 540;
          newY = Math.max(0, Math.min(newY, maxH));
          this.guideCoords.y = newY;
          hGuide.style.top = `${newY}px`;
          if (hTooltip) hTooltip.textContent = `Y: ${newY}px`;
        };
        const onMouseupH = () => {
          if (hTooltip) hTooltip.style.display = "none";
          window.removeEventListener("mousemove", onMousemoveH);
          window.removeEventListener("mouseup", onMouseupH);
        };
        window.addEventListener("mousemove", onMousemoveH);
        window.addEventListener("mouseup", onMouseupH);
      };
      hGuide.addEventListener("mousedown", onMousedownH);
    }
  }

  toggleGuides() {
    this.guidesVisible = !this.guidesVisible;
    this._applyViewState();
    this._syncCommandStates();
    this.options?.shell?.setStatus?.(this.guidesVisible ? "Đã hiện đường gióng." : "Đã ẩn đường gióng.");
    return true;
  }

  setNormalView() {
    if (this.slideSorterOverlay) {
      this.closeSlideSorter();
    }
    if (this.isReadingView) {
      this.exitReadingView();
    }
    this.presentationView = "normal";
    this._applyViewState();
    this._syncCommandStates();
    return "normal";
  }

  enterReadingView() {
    if (this.isReadingView || typeof document === "undefined" || typeof document.createElement !== "function") return false;
    if (this.slideSorterOverlay) {
      this.closeSlideSorter();
    }
    this.isReadingView = true;
    this.presentationView = "reading";

    const overlay = document.createElement("div");
    overlay.className = "vno-slides-reading-mode";
    overlay.setAttribute?.("role", "dialog");
    overlay.setAttribute?.("aria-modal", "true");
    overlay.setAttribute?.("aria-label", t("slidesDialogs.readingViewTitle", "Dạng xem Đọc (Reading View)"));

    overlay.innerHTML = `
      <div class="vno-slides-reading-stage">
        <div class="vno-slides-reading-slide-container" id="vno-reading-slide-host"></div>
      </div>
      <div class="vno-slides-reading-bar" role="toolbar" aria-label="${t("slidesDialogs.readingToolbar", "Thanh điều hướng Đọc")}">
        <button type="button" class="vno-slides-reading-btn" id="vno-reading-prev" aria-label="${t("slidesDialogs.prevSlideShort", "Trang trước")}" title="${t("slidesDialogs.prevSlideReadingTitle", "Trang trước (Mũi tên trái)")}">‹</button>
        <span class="vno-slides-reading-counter" id="vno-reading-counter">${t("slidesDialogs.slideCounter", { current: this.currentSlideIndex + 1, total: this.slides.length })}</span>
        <button type="button" class="vno-slides-reading-btn" id="vno-reading-next" aria-label="${t("slidesDialogs.nextSlideShort", "Trang tiếp")}" title="${t("slidesDialogs.nextSlideReadingTitle", "Trang tiếp (Mũi tên phải)")}">›</button>
        <div style="flex:1;"></div>
        <button type="button" class="vno-slides-reading-close-btn" id="vno-reading-close" aria-label="${t("slidesDialogs.readingClose", "Thoát chế độ đọc")}" title="${t("slidesDialogs.exitReadingTitle", "Thoát chế độ đọc (Esc)")}">✕ ${t("slidesDialogs.close", "Thoát")}</button>
      </div>
    `;

    document.body?.appendChild?.(overlay);
    this.readingOverlay = overlay;

    this._renderReadingSlide();

    overlay.querySelector("#vno-reading-prev")?.addEventListener("click", () => {
      if (this.currentSlideIndex > 0) {
        this.selectSlide(this.currentSlideIndex - 1);
        this._renderReadingSlide();
      }
    });
    overlay.querySelector("#vno-reading-next")?.addEventListener("click", () => {
      if (this.currentSlideIndex < this.slides.length - 1) {
        this.selectSlide(this.currentSlideIndex + 1);
        this._renderReadingSlide();
      }
    });
    overlay.querySelector("#vno-reading-close")?.addEventListener("click", () => {
      this.exitReadingView();
    });

    this._readingKeyHandler = (e) => {
      if (e.key === "Escape") {
        e.preventDefault();
        this.exitReadingView();
      } else if (e.key === "ArrowLeft" || e.key === "PageUp") {
        e.preventDefault();
        if (this.currentSlideIndex > 0) {
          this.selectSlide(this.currentSlideIndex - 1);
          this._renderReadingSlide();
        }
      } else if (e.key === "ArrowRight" || e.key === "PageDown" || e.key === " ") {
        e.preventDefault();
        if (this.currentSlideIndex < this.slides.length - 1) {
          this.selectSlide(this.currentSlideIndex + 1);
          this._renderReadingSlide();
        }
      }
    };
    document.addEventListener("keydown", this._readingKeyHandler);

    this._applyViewState();
    this._syncCommandStates();
    return true;
  }

  exitReadingView() {
    if (!this.isReadingView) return false;
    this.isReadingView = false;
    this.presentationView = "normal";
    if (this._readingKeyHandler && typeof document !== "undefined") {
      document.removeEventListener("keydown", this._readingKeyHandler);
      this._readingKeyHandler = null;
    }
    if (this.readingOverlay) {
      this.readingOverlay.remove?.();
      this.readingOverlay = null;
    }
    this._applyViewState();
    this._syncCommandStates();
    return true;
  }

  toggleReadingView() {
    return this.isReadingView ? this.exitReadingView() : this.enterReadingView();
  }

  _renderReadingSlide() {
    if (!this.readingOverlay || typeof document === "undefined") return;
    const host = this.readingOverlay.querySelector("#vno-reading-slide-host");
    const counter = this.readingOverlay.querySelector("#vno-reading-counter");
    if (counter) {
      counter.textContent = t("slidesDialogs.slideCounter", { current: this.currentSlideIndex + 1, total: this.slides.length });
    }
    if (!host) return;
    const slide = this.slides[this.currentSlideIndex];
    if (!slide) return;

    const slideW = this.slideSize?.width || 960;
    const slideH = this.slideSize?.height || 540;
    const theme = this.masterTheme || {};
    host.innerHTML = `
      <div class="vno-slides-reading-card" style="
        width: ${slideW}px;
        height: ${slideH}px;
        background-color: ${theme.bgColor || "#ffffff"};
        color: ${theme.bodyColor || "#334155"};
        font-family: ${theme.fontFamily || "sans-serif"};
      ">
        <h2 style="color:${theme.titleColor || "#1e3a8a"};margin-bottom:20px;font-size:26px;">${this._escapeHtml(slide.title)}</h2>
        <div style="font-size:16px;white-space:pre-wrap;line-height:1.6;">${this._escapeHtml(slide.body)}</div>
      </div>
    `;
  }

  /**
   * P19: mọi thay đổi thu phóng do người dùng chọn (thanh trượt, Ctrl+lăn, hộp thoại, 100 %) tắt chế độ "vừa cửa sổ";
   * chỉ fitToWindow()/mở tệp bật lại (truyền { fit: true }). Sàn 10 % như PowerPoint để cửa sổ thấp vẫn thấy trọn trang.
   */
  setZoom(level, { fit = false } = {}) {
    const next = Math.min(2.0, Math.max(0.1, Math.round(Number(level) * 100) / 100));
    if (!Number.isFinite(next)) return false;
    this.zoomLevel = next;
    this._zoomFitMode = !!fit;
    this._applyViewState();
    this._syncCommandStates();
    this.options.onZoomChange?.(this.zoomLevel);
    return this.zoomLevel;
  }

  async openZoomDialog() {
    const choice = await showSlidesZoomDialog(Math.round(this.zoomLevel * 100));
    if (!choice) return false;
    if (choice.fit) return this.fitToWindow();
    return this.setZoom(choice.zoom / 100);
  }

  zoomIn() { return this.setZoom(this.zoomLevel + 0.1); }
  zoomOut() { return this.setZoom(this.zoomLevel - 0.1); }
  zoomReset() { return this.setZoom(1.0); }

  /**
   * P19: vùng trống thật cho trang trong sân khấu (px). Có layout thật thì đo đệm sân khấu, ngăn ghi chú và thước;
   * môi trường giả (không có getComputedStyle) dùng biên cũ 64 / 80 (200 khi mở ghi chú). null khi chưa có layout.
   */
  _fitAvailableArea() {
    const stage = this.stageEl;
    const stageW = Number(stage?.offsetWidth) || Number(stage?.clientWidth) || 0;
    const stageH = Number(stage?.offsetHeight) || Number(stage?.clientHeight) || 0;
    if (stageW <= 0 || stageH <= 0) return null;
    let reserveW = 64;
    let reserveH = this.isNotesVisible ? 200 : 80;
    if (typeof getComputedStyle === "function" && typeof Element !== "undefined" && stage instanceof Element) {
      const px = (value) => Number.parseFloat(value) || 0;
      const cs = getComputedStyle(stage);
      const gap = 16; // khoảng thở quanh trang như PowerPoint
      reserveW = px(cs.paddingLeft) + px(cs.paddingRight) + gap;
      reserveH = px(cs.paddingTop) + px(cs.paddingBottom) + gap;
      const notes = this.notesPanelEl;
      if (notes instanceof Element && notes.parentElement === stage) {
        const ns = getComputedStyle(notes);
        if (ns.display !== "none") reserveH += notes.offsetHeight + px(ns.marginTop) + px(ns.marginBottom);
      }
      if (this.rulerVisible) {
        reserveW += this.rulerVEl?.offsetWidth || 20;
        reserveH += this.rulerHEl?.offsetHeight || 20;
      }
    }
    const width = stageW - reserveW;
    const height = stageH - reserveH;
    return width > 0 && height > 0 ? { width, height } : null;
  }

  /** Thu phóng cho cả trang vừa vùng soạn (Chế độ xem → Vừa cửa sổ). Bật chế độ tự vừa khi đổi kích thước cửa sổ. */
  fitToWindow({ maxZoom = 2.0 } = {}) {
    if (!this.stageEl || !this.canvasEl) return this.setZoom(1.0);
    const area = this._fitAvailableArea();
    if (!area) return this.setZoom(1.0);
    const canvasW = this.slideSize?.width || 960;
    const canvasH = this.slideSize?.height || 540;
    const raw = Math.min(area.width / canvasW, area.height / canvasH);
    const scale = Math.min(maxZoom, 2.0, Math.max(0.1, Math.floor(raw * 100) / 100));
    this._zoomFitMax = maxZoom;
    return this.setZoom(scale, { fit: true });
  }

  /**
   * SLIDES-2-3110 b + P19: sau khi mở tệp, hiển thị "vừa cửa sổ" như PowerPoint — trang nằm giữa vùng soạn và thấy
   * trọn (tệp mở tính 0,75 pt/px nên trang 16:9 là 1280×720 px). Không phóng to quá 100 %; chưa có layout thật
   * (clientWidth 0) thì giữ thu phóng nhưng vẫn bật chế độ vừa cửa sổ để lần đổi kích thước đầu tiên tự khớp.
   */
  fitToWindowIfOverflowing() {
    this._zoomFitMode = true;
    this._zoomFitMax = 1.0;
    if (!this.canvasEl || !this._fitAvailableArea()) return false;
    const before = this.zoomLevel;
    this.fitToWindow({ maxZoom: 1.0 });
    return this.zoomLevel !== before;
  }

  /** P19: đang ở chế độ vừa cửa sổ mà vùng soạn đổi kích thước (cửa sổ, ngăn ghi chú, thước) → khớp lại. */
  _refitIfFitMode() {
    if (!this._zoomFitMode || !this._fitAvailableArea()) return false;
    const max = this._zoomFitMax || 1.0;
    const before = this.zoomLevel;
    this.fitToWindow({ maxZoom: max });
    return this.zoomLevel !== before;
  }

  _watchStageResize() {
    if (typeof ResizeObserver === "undefined" || !this.stageEl || this._stageResizeObserver) return;
    let pending = false;
    this._stageResizeObserver = new ResizeObserver(() => {
      if (pending) return;
      pending = true;
      const run = () => { pending = false; this._refitIfFitMode(); };
      if (typeof requestAnimationFrame === "function") requestAnimationFrame(run); else run();
    });
    this._stageResizeObserver.observe(this.stageEl);
  }

  newWindow() {
    if (typeof window === "undefined") return false;
    const opened = window.open?.(window.location.href, "_blank");
    if (!opened) {
      this.options?.shell?.setStatus?.("Trình duyệt đã chặn cửa sổ mới. Hãy cho phép pop-up cho 3T Office.");
      return false;
    }
    try { opened.opener = null; } catch (_) {}
    return true;
  }

  destroy() {
    if (this.isReadingView) {
      this.exitReadingView();
    }
    if (this.slideSorterOverlay) {
      this.closeSlideSorter();
    }
    this._activeShowCleanup?.();
    this._activePresenterCleanup?.();
    this._activeShowCleanup = null;
    this._activePresenterCleanup = null;
    this._stageResizeObserver?.disconnect?.();
    this._stageResizeObserver = null;
    if (this._thumbBlobUrls && typeof URL !== "undefined" && typeof URL.revokeObjectURL === "function") {
      for (const url of this._thumbBlobUrls.values()) URL.revokeObjectURL(url);
    }
    this._thumbBlobUrls = null;
    if (typeof window !== "undefined" && this._windowKeyHandler) {
      window.removeEventListener("keydown", this._windowKeyHandler);
      this._windowKeyHandler = null;
    }
    this.cancelFormatPainter();
    this._closeSpellcheckDialog();
    this.spellcheckController?.destroy();
    this.spellcheckController = null;
    this.spellcheckChecker = null;
    if (typeof document !== "undefined" && this._onSpellcheckMenuClick) {
      document.removeEventListener("click", this._onSpellcheckMenuClick);
      this._onSpellcheckMenuClick = null;
    }
  }
}
