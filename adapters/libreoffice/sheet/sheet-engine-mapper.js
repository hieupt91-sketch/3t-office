/**
 * S3-2: map payload của OOXML engine (bridge `sheet.readRows`/`sheet.layout`/
 * `workbook.styles`, truyền qua `sheet_engine_window` của S3-1) sang model UI
 * mà `_commitWorkbook` nhận — cùng hình dạng với `buildSheetPayloadModel`
 * (đường FODS/payload). Hàm thuần: không chạm DOM, không chạm lưới; adapter
 * truyền `_computeStyleHash` + `numberFormatFromExcelCode` của chính nó để
 * hình dạng ô/style chỉ có một nguồn sự thật (§5 bản chi tiết S3).
 */

export const ENGINE_STYLE_ONLY_MAX_COLUMN_REPEAT = 64;
export const ENGINE_STYLE_ONLY_MAX_ROW_REPEAT = 32;
export const ENGINE_DEFAULT_COL_LIMIT = 256;

const MAX_COLUMN = 16384;
const MAX_ROW = 1048576;

export function engineColumnLabel(column) {
  let value = Math.max(1, Math.min(MAX_COLUMN, Math.trunc(Number(column) || 1)));
  let label = "";
  while (value > 0) {
    value -= 1;
    label = String.fromCharCode(65 + (value % 26)) + label;
    value = Math.floor(value / 26);
  }
  return label;
}

export function engineColumnNumber(label) {
  const text = String(label || "").trim().toUpperCase();
  if (!/^[A-Z]{1,3}$/.test(text)) return 0;
  let value = 0;
  for (const ch of text) value = value * 26 + (ch.charCodeAt(0) - 64);
  return value >= 1 && value <= MAX_COLUMN ? value : 0;
}

export function parseEngineCellRef(ref) {
  const match = /^\$?([A-Za-z]{1,3})\$?(\d{1,7})$/.exec(String(ref || "").trim());
  if (!match) return null;
  const column = engineColumnNumber(match[1]);
  const row = Number(match[2]);
  if (!column || row < 1 || row > MAX_ROW) return null;
  return { column, row, c: engineColumnLabel(column), r: row, coord: `${engineColumnLabel(column)}${row}` };
}

export function parseEngineRangeRef(ref) {
  const text = String(ref || "").trim().replace(/\$/g, "");
  if (!text) return null;
  const [startText, endText = startText] = text.split(":");
  const start = parseEngineCellRef(startText);
  const end = parseEngineCellRef(endText);
  if (!start || !end) return null;
  const c1 = Math.min(start.column, end.column);
  const c2 = Math.max(start.column, end.column);
  const r1 = Math.min(start.row, end.row);
  const r2 = Math.max(start.row, end.row);
  return {
    start: { c: engineColumnLabel(c1), r: r1 },
    end: { c: engineColumnLabel(c2), r: r2 },
    c1, c2, r1, r2,
    ref: c1 === c2 && r1 === r2
      ? `${engineColumnLabel(c1)}${r1}`
      : `${engineColumnLabel(c1)}${r1}:${engineColumnLabel(c2)}${r2}`,
  };
}

/** Giá trị bridge `{t,v}` (hoặc giá trị thô của fixture cũ) → giá trị model. */
export function normalizeEngineValue(value) {
  if (value === null || value === undefined) return "";
  if (typeof value === "number" || typeof value === "boolean" || typeof value === "string") return value;
  if (typeof value === "object") {
    const type = String(value.t || "empty");
    if (type === "n") {
      const numeric = Number(value.v);
      return Number.isFinite(numeric) ? numeric : "";
    }
    if (type === "s") return String(value.v ?? "");
    if (type === "b") return value.v === true;
    if (type === "e") return String(value.v || "#VALUE!");
    return "";
  }
  return "";
}

function isErrorValue(value) {
  return typeof value === "string" && /^#[A-Z0-9/]+[!?]?$/.test(value);
}

function rgbToCss(color) {
  if (!color || typeof color !== "object" || color.auto === true) return "";
  const rgb = String(color.rgb || "").trim();
  const match = /^(?:[0-9A-Fa-f]{2})?([0-9A-Fa-f]{6})$/.exec(rgb);
  return match ? `#${match[1].toLowerCase()}` : "";
}

function borderEdgeToCss(edge) {
  if (!edge || typeof edge !== "object") return "";
  const rawStyle = String(edge.style || "").trim();
  if (!rawStyle || rawStyle === "none") return "";
  const widths = {
    hair: 1, thin: 1, medium: 2, thick: 3, double: 3,
    dotted: 1, dashed: 1, dashDot: 1, dashDotDot: 1,
    mediumDashed: 2, mediumDashDot: 2, mediumDashDotDot: 2, slantDashDot: 2,
  };
  const width = widths[rawStyle] || 1;
  let cssStyle = "solid";
  if (rawStyle === "double") cssStyle = "double";
  else if (/dotted|dashDotDot|mediumDashDotDot/i.test(rawStyle)) cssStyle = "dotted";
  else if (/dash/i.test(rawStyle)) cssStyle = "dashed";
  const color = rgbToCss(edge.color) || "#000000";
  return `${width}px ${cssStyle} ${color}`;
}

function normalizeFontFamily(value) {
  const text = String(value || "").trim();
  const wrapped = /^([\"'])([\s\S]*)\1$/.exec(text);
  return wrapped ? wrapped[2].trim() : text;
}

function numberFormatHelper(adapter, options) {
  return options?.numberFormatFromExcelCode
    || adapter?.numberFormatFromExcelCode
    || ((code) => {
      const text = String(code || "").trim();
      return !text || /^general$/i.test(text)
        ? { category: "general" }
        : { category: "custom", code: text, customPattern: text };
    });
}

function styleHash(adapter, style) {
  return typeof adapter?._computeStyleHash === "function"
    ? adapter._computeStyleHash(style)
    : JSON.stringify(style || {});
}

/**
 * Một phần tử `workbook.styles.formats[s]` → object style của lưới, cùng
 * trường với `_cellFromFodsAttributes`/`_parseCellVisualStyles` sinh ra.
 */
export function mapEngineStyle(styleIndex, styles, adapter, options = {}) {
  const index = Math.max(0, Math.trunc(Number(styleIndex) || 0));
  const formats = Array.isArray(styles?.formats) ? styles.formats : (Array.isArray(styles) ? styles : []);
  const format = formats[index] || {};
  const style = {};

  const code = String(format.numberFormat || "").trim();
  if (code && !/^general$/i.test(code)) {
    const parsed = numberFormatHelper(adapter, options)(code) || { category: "general" };
    style.numberFormat = { ...parsed };
    if (!style.numberFormat.excelCode) style.numberFormat.excelCode = code;
  }

  const font = format.font || {};
  const fontFamily = normalizeFontFamily(font.name);
  if (fontFamily) style.fontFamily = fontFamily;
  const fontSize = Number(font.size);
  if (Number.isFinite(fontSize) && fontSize > 0) {
    style.fontSize = `${Math.round(fontSize * (96 / 72) * 100) / 100}px`;
  }
  // Đường FODS: style có phông riêng (khác phông mặc định xf0) luôn mang
  // fo:font-weight/fo:font-style tường minh ("normal" khi không đậm/nghiêng);
  // style dùng phông mặc định thì không có hai trường này. Map theo đúng
  // hình dạng đó để hash style khớp model FODS.
  const defaultFont = formats[0]?.font || {};
  const fontIsCustom = ["name", "size", "bold", "italic", "strike", "underline"].some(
    key => String(font[key] ?? "") !== String(defaultFont[key] ?? "")
  ) || JSON.stringify(font.color ?? null) !== JSON.stringify(defaultFont.color ?? null);
  if (fontIsCustom) {
    style.fontWeight = font.bold === true ? "bold" : "normal";
    style.fontStyle = font.italic === true ? "italic" : "normal";
  }
  const decorations = [];
  const underline = String(font.underline || "").trim();
  if (underline && underline !== "none") {
    decorations.push("underline");
    style.fontUnderline = underline;
  }
  if (font.strike === true) decorations.push("line-through");
  if (decorations.length) style.textDecoration = decorations.join(" ");
  const fontColor = rgbToCss(font.color);
  if (fontColor) style.color = fontColor;

  const fill = format.fill || {};
  const pattern = String(fill.pattern || "").trim();
  if (pattern && pattern !== "none") {
    const foreground = rgbToCss(fill.foreground);
    const background = rgbToCss(fill.background);
    if (foreground) style.backgroundColor = foreground;
    if (pattern !== "solid") {
      style.fillPattern = pattern;
      if (background) style.fillPatternColor = background;
    }
  }

  const border = format.border || {};
  const left = borderEdgeToCss(border.left);
  const right = borderEdgeToCss(border.right);
  const top = borderEdgeToCss(border.top);
  const bottom = borderEdgeToCss(border.bottom);
  if (left) style.borderLeft = left;
  if (right) style.borderRight = right;
  if (top) style.borderTop = top;
  if (bottom) style.borderBottom = bottom;
  const diagonal = borderEdgeToCss(border.diagonal);
  if (diagonal) {
    // Bản engine cũ không cho biết hướng nét chéo (thiếu hai khóa này): vẽ cả hai để không mất nét.
    const known = typeof border.diagonalUp === "boolean" || typeof border.diagonalDown === "boolean";
    if (!known || border.diagonalUp) style.borderDiagonalUp = diagonal;
    if (!known || border.diagonalDown) style.borderDiagonalDown = diagonal;
  }

  if (format.protection?.locked === false) style.locked = false;
  if (format.protection?.formulaHidden === true) style.formulaHidden = true;

  const alignment = format.alignment || {};
  const horizontal = String(alignment.horizontal || "").trim();
  if (horizontal && horizontal !== "general") {
    style.horizontalAlignment = horizontal;
    const textAlign = { left: "left", center: "center", right: "right", justify: "justify", distributed: "justify" }[horizontal];
    if (textAlign) style.textAlign = textAlign;
  }
  const vertical = String(alignment.vertical || "").trim();
  if (vertical) style.verticalAlignment = vertical === "center" ? "middle" : vertical;
  // Model FODS luôn có verticalAlign (mặc định "bottom" của LibreOffice);
  // map mặc định đó để hash style khớp đường FODS.
  style.verticalAlign = { top: "top", center: "middle", bottom: "bottom", justify: "middle", distributed: "middle" }[vertical] || "bottom";
  if (alignment.wrapText === true) style.whiteSpace = "normal"; // như đường FODS và nút Ngắt dòng
  const indent = Number(alignment.indent);
  if (Number.isFinite(indent) && indent > 0) style.indentLevel = Math.trunc(indent);
  const rotation = Number(alignment.rotation);
  if (Number.isFinite(rotation) && rotation !== 0) {
    // OOXML: 1..90 xoay lên, 91..180 = xoay xuống (90 - n) độ, 255 = chữ xếp dọc (lưới cũng dùng 255).
    style.textRotation = rotation > 90 && rotation <= 180 ? 90 - rotation : rotation;
  }
  if (alignment.shrinkToFit === true) style.shrinkToFit = true;

  style.origXf = index;
  style.styleHashAtImport = styleHash(adapter, style);
  return style;
}

/** Nhóm hàng (Dữ liệu > Nhóm) từ `outlineLevel` của từng hàng: mỗi cấp là các đoạn hàng liền nhau; nhóm trong đứng trước nhóm ngoài. */
export function engineRowOutlineGroups(rows) {
  const byRow = new Map((rows || []).filter(row => row.outlineLevel > 0).map(row => [Number(row.r), row]));
  const numbers = [...byRow.keys()].sort((a, b) => a - b);
  const groups = [];
  const open = [];
  const close = (level, end) => {
    while (open.length > level) {
      const { start, hidden } = open.pop();
      if (end > start) groups.push({ axis: "row", start, end, collapsed: hidden });
    }
  };
  let previous = 0;
  for (const r of numbers) {
    const { outlineLevel, hidden } = byRow.get(r);
    close(r === previous + 1 ? outlineLevel : 0, previous);
    while (open.length < outlineLevel) open.push({ start: r, hidden: true });
    for (const group of open) group.hidden &&= Boolean(hidden);
    previous = r;
  }
  close(0, previous);
  return groups;
}

/** Style có ý nghĩa hiển thị ngoài mặc định (để quyết định vật chất hóa ô rỗng). */
export function engineStyleIsMeaningful(style, styleIndex) {
  if (!style || typeof style !== "object") return false;
  if (Number(styleIndex) > 0) {
    // xf khác 0 nhưng có thể chỉ khác ở thuộc tính không vẽ; vẫn coi là có
    // định dạng riêng như đường FODS (ô có table:style-name riêng).
    return true;
  }
  return Boolean(
    style.numberFormat || style.backgroundColor || style.borderLeft || style.borderRight
    || style.borderTop || style.borderBottom || style.borderDiagonalUp || style.borderDiagonalDown
    || style.fillPattern || style.fontWeight || style.fontStyle || style.textDecoration
    || style.whiteSpace || style.shrinkToFit || style.textRotation || style.indentLevel
  );
}

export function engineStyleHasBorder(style) {
  return Boolean(style?.borderLeft || style?.borderRight || style?.borderTop || style?.borderBottom
    || style?.borderDiagonalUp || style?.borderDiagonalDown);
}

function cloneStyle(style) {
  return {
    ...style,
    ...(style?.numberFormat ? { numberFormat: { ...style.numberFormat } } : {}),
  };
}

/**
 * Một ô bridge → item model `{val, formula, style}` hoặc null khi ô không
 * đáng vật chất hóa theo §5.1 (ô rỗng style mặc định, ô bị gộp che…).
 * `context`: {covered:Set<coord>, rowStyle, columnStyle, materializeStyleOnly:boolean}
 */
export function mapEngineCell(engineCell, styles, adapter, options = {}) {
  if (!engineCell || typeof engineCell !== "object") return null;
  const parsed = parseEngineCellRef(engineCell.ref);
  if (!parsed) return null;
  const context = options.context || {};
  const value = normalizeEngineValue(engineCell.value);
  let formula = "";
  if (typeof engineCell.formula === "string" && engineCell.formula.trim()) {
    const raw = engineCell.formula.trim();
    formula = raw.startsWith("=") ? raw : `=${raw}`;
  }
  const hasContent = formula !== "" || value !== "";
  const covered = context.covered?.has?.(parsed.coord) === true;
  if (covered && !(formula && isErrorValue(value))) return null;

  let styleIndex = Math.max(0, Math.trunc(Number(engineCell.style) || 0));
  if (styleIndex === 0) {
    const inherited = context.rowStyle ?? context.columnStyle;
    if (Number.isFinite(Number(inherited)) && Number(inherited) > 0) styleIndex = Math.trunc(Number(inherited));
  }
  const style = context.styleCache?.get(styleIndex) || mapEngineStyle(styleIndex, styles, adapter, options);
  context.styleCache?.set(styleIndex, style);

  if (!hasContent) {
    if (context.materializeStyleOnly === false) return null;
    if (!engineStyleIsMeaningful(style, styleIndex)) return null;
  }
  return { val: value, formula, style: cloneStyle(style) };
}

/** MDW của font mặc định — cùng bảng với overlay FODS phía Python (S30c). */
export function engineDigitWidth(fontName, fontSize, options = {}) {
  if (Number.isFinite(Number(options.mdw)) && Number(options.mdw) > 0) return Number(options.mdw);
  const name = String(fontName || "").toLowerCase();
  const size = Number(fontSize) || 11;
  if (name.includes("arial")) return size >= 11 ? 8 : 7;
  if (name.includes("times")) return size >= 12 ? 8 : 7;
  if (name.includes("calibri")) return size >= 12 ? 8 : 7;
  return 7;
}

/** px Excel thật của một bề rộng cột (công thức trunc của Excel, S30c). */
export function engineColumnWidthPx(widthChars, mdw) {
  const width = Number(widthChars);
  const digit = Number(mdw) || 7;
  if (!Number.isFinite(width) || width < 0) return null;
  return Math.floor(((256 * width + Math.floor(128 / digit)) / 256) * digit + 1e-6);
}

export function engineDefaultColumnPx(layout, mdw) {
  const digit = Number(mdw) || 7;
  const dcw = Number(layout?.defaultColumnWidth);
  if (Number.isFinite(dcw) && dcw > 0) return engineColumnWidthPx(dcw, digit);
  // layout của engine không mang baseColWidth; Excel mặc định base=8.
  return 8 * digit + 8;
}

export function engineRowHeightPx(heightPt) {
  const height = Number(heightPt);
  return Number.isFinite(height) && height >= 0 ? Math.round(height * (96 / 72)) : null;
}

function splitDefinedNameText(text) {
  const raw = String(text || "").trim();
  const match = /^(?:'((?:[^']|'')+)'|([^'!]+))!(.+)$/.exec(raw);
  if (!match) return { sheet: "", ref: raw };
  return {
    sheet: match[1] !== undefined ? match[1].replace(/''/g, "'") : match[2].trim(),
    ref: match[3].trim(),
  };
}

function parseDefinedNames(payload, sheets) {
  const namedRangesWorkbook = [];
  const namedRangesBySheet = {};
  const printAreaBySheet = {};
  for (const sheet of sheets) {
    namedRangesBySheet[sheet] = [];
    printAreaBySheet[sheet] = null;
  }
  const defined = Array.isArray(payload?.workbookMeta?.definedNames) ? payload.workbookMeta.definedNames : [];
  let workbookIndex = 0;
  const localIndexes = new Map();
  for (const item of defined) {
    const name = String(item?.name || "").trim();
    if (!name) continue;
    const localSheetId = item?.localSheetId;
    const localSheet = Number.isInteger(localSheetId) ? sheets[localSheetId] : "";
    const { sheet: textSheet, ref: rawRef } = splitDefinedNameText(item?.text);
    const sheet = localSheet || textSheet;
    const range = parseEngineRangeRef(rawRef);
    if (/^_xlnm\.Print_Area$/i.test(name)) {
      if (sheet && range && Object.prototype.hasOwnProperty.call(printAreaBySheet, sheet)) {
        printAreaBySheet[sheet] = range.ref;
      }
      continue;
    }
    if (/^_xlnm\./i.test(name)) continue;
    if (!range || !sheet || !sheets.includes(sheet)) continue;
    if (localSheet) {
      const index = (localIndexes.get(localSheet) || 0) + 1;
      localIndexes.set(localSheet, index);
      namedRangesBySheet[localSheet].push({
        id: `name-import-sheet-${index}`, name, ref: range.ref, scope: "sheet", sheet,
      });
    } else {
      workbookIndex += 1;
      namedRangesWorkbook.push({
        id: `name-import-workbook-${workbookIndex}`, name, ref: range.ref, scope: "workbook", sheet,
      });
    }
  }
  return { namedRangesWorkbook, namedRangesBySheet, printAreaBySheet };
}

function calcSettings(payload) {
  const calcPr = payload?.workbookMeta?.calcPr || {};
  const workbook = {};
  const mode = String(calcPr.calcMode || "").trim().toLowerCase();
  if (mode === "manual") workbook.calculationMode = "manual";
  else if (mode === "autonotable") workbook.calculationMode = "autoNoTable";
  else if (mode === "auto") workbook.calculationMode = "automatic";
  if (calcPr.iterate !== undefined) {
    workbook.iteration = ["1", "true"].includes(String(calcPr.iterate).toLowerCase());
    const maxIterations = Number(calcPr.iterateCount);
    if (Number.isFinite(maxIterations) && maxIterations > 0) workbook.maxIterations = Math.trunc(maxIterations);
    const maxChange = Number(calcPr.iterateDelta);
    if (Number.isFinite(maxChange)) workbook.maxChange = maxChange;
  }
  if (calcPr.fullCalcOnLoad !== undefined) {
    workbook.calculateBeforeSave = ["1", "true"].includes(String(calcPr.fullCalcOnLoad).toLowerCase());
  }
  return workbook;
}

function layoutFor(payload, sheet) {
  return payload?.layouts?.[sheet] || {};
}

function contentBoundsFor(payload, sheet) {
  const bounds = payload?.contentBoundsBySheet?.[sheet] || layoutFor(payload, sheet).contentBounds || {};
  return {
    lastRow: Math.max(0, Math.trunc(Number(bounds.lastRow) || 0)),
    lastColumn: Math.max(0, Math.trunc(Number(bounds.lastColumn) || 0)),
  };
}

function coveredCellsFor(layout) {
  const covered = new Set();
  const merges = [];
  for (const ref of Array.isArray(layout?.merges) ? layout.merges : []) {
    const range = parseEngineRangeRef(ref);
    if (!range) continue;
    merges.push({ start: range.start, end: range.end });
    for (let r = range.r1; r <= range.r2; r++) {
      for (let c = range.c1; c <= range.c2; c++) {
        if (r === range.r1 && c === range.c1) continue;
        covered.add(`${engineColumnLabel(c)}${r}`);
      }
    }
  }
  return { covered, merges };
}

function columnStylesFor(layout) {
  const styles = new Map();
  for (const column of Array.isArray(layout?.columns) ? layout.columns : []) {
    const style = Number(column?.style);
    if (!Number.isFinite(style) || style <= 0) continue;
    const min = Math.max(1, Math.trunc(Number(column.min) || 0));
    const max = Math.min(MAX_COLUMN, Math.trunc(Number(column.max) || min));
    for (let c = min; c <= max; c++) styles.set(c, Math.trunc(style));
  }
  return styles;
}

function rowStylesFor(rows) {
  const styles = new Map();
  for (const row of Array.isArray(rows) ? rows : []) {
    const style = Number(row?.style);
    const number = Math.trunc(Number(row?.r) || 0);
    if (number >= 1 && Number.isFinite(style) && style > 0) styles.set(number, Math.trunc(style));
  }
  return styles;
}

/**
 * Biên vật chất hóa ô chỉ-style: trong contentBounds, cộng khối viền gọn
 * (rộng ≤64 cột, cao ≤32 hàng) ngoài biên — cùng quy tắc đường FODS.
 * Trả Set<coord> của các ô viền ngoài biên được phép vật chất hóa.
 */
function compactBorderCoords(cells, styleRuns, styles, adapter, options, bounds) {
  const allowed = new Set();
  const runsByRow = new Map();
  const addRun = (row, c1, c2, styleIndex) => {
    if (!runsByRow.has(row)) runsByRow.set(row, []);
    runsByRow.get(row).push({ c1, c2, styleIndex });
  };
  const styleFor = (styleIndex) => mapEngineStyle(styleIndex, styles, adapter, options);
  for (const run of Array.isArray(styleRuns) ? styleRuns : []) {
    const row = Math.trunc(Number(run?.r) || 0);
    const c1 = Math.trunc(Number(run?.c1) || 0);
    const c2 = Math.trunc(Number(run?.c2) || 0);
    if (row < 1 || c1 < 1 || c2 < c1) continue;
    if (!engineStyleHasBorder(styleFor(run.style))) continue;
    addRun(row, c1, c2, Math.trunc(Number(run.style) || 0));
  }
  const borderCellsByRow = new Map();
  for (const cell of Array.isArray(cells) ? cells : []) {
    const parsed = parseEngineCellRef(cell?.ref);
    if (!parsed) continue;
    if (normalizeEngineValue(cell.value) !== "" || (typeof cell.formula === "string" && cell.formula.trim())) continue;
    if (!engineStyleHasBorder(styleFor(cell.style))) continue;
    if (!borderCellsByRow.has(parsed.row)) borderCellsByRow.set(parsed.row, []);
    borderCellsByRow.get(parsed.row).push({ column: parsed.column, styleIndex: Math.trunc(Number(cell.style) || 0) });
  }
  for (const [row, items] of borderCellsByRow) {
    items.sort((a, b) => a.column - b.column);
    let run = null;
    for (const item of items) {
      if (run && item.column === run.c2 + 1 && item.styleIndex === run.styleIndex) run.c2 = item.column;
      else {
        if (run) addRun(row, run.c1, run.c2, run.styleIndex);
        run = { c1: item.column, c2: item.column, styleIndex: item.styleIndex };
      }
    }
    if (run) addRun(row, run.c1, run.c2, run.styleIndex);
  }
  // Gộp các dải giống hệt ở hàng liên tiếp thành khối; khối gọn mới được qua.
  const blocks = new Map();
  for (const [row, runs] of [...runsByRow.entries()].sort((a, b) => a[0] - b[0])) {
    for (const run of runs) {
      const key = `${run.c1}:${run.c2}:${run.styleIndex}`;
      const block = blocks.get(key);
      if (block && row === block.lastRow + 1) {
        block.lastRow = row;
        block.rows.push(row);
      } else {
        blocks.set(key, { ...run, firstRow: row, lastRow: row, rows: [row] });
      }
    }
  }
  for (const block of blocks.values()) {
    const width = block.c2 - block.c1 + 1;
    const height = block.lastRow - block.firstRow + 1;
    const insideBounds = block.lastRow <= bounds.lastRow && block.c2 <= bounds.lastColumn;
    if (!insideBounds && (width > ENGINE_STYLE_ONLY_MAX_COLUMN_REPEAT || height > ENGINE_STYLE_ONLY_MAX_ROW_REPEAT)) continue;
    for (const row of block.rows) {
      for (let c = block.c1; c <= block.c2; c++) allowed.add(`${engineColumnLabel(c)}${row}`);
    }
  }
  return allowed;
}

function applyWindowIntoData(data, sheet, windowPayload, payload, adapter, options) {
  const styles = payload?.styles || options.styles || {};
  const layout = layoutFor(payload, sheet);
  const bounds = contentBoundsFor(payload, sheet);
  const { covered } = coveredCellsFor(layout);
  const columnStyles = columnStylesFor(layout);
  const rows = Array.isArray(windowPayload?.rows) ? windowPayload.rows : [];
  const rowStyles = rowStylesFor(rows);
  const styleCache = new Map();
  const cells = Array.isArray(windowPayload?.cells) ? windowPayload.cells : [];
  const styleRuns = Array.isArray(windowPayload?.styleRuns) ? windowPayload.styleRuns : [];
  const borderAllowed = compactBorderCoords(cells, styleRuns, styles, adapter, options, bounds);
  const r0 = Math.max(1, Math.trunc(Number(windowPayload?.r0) || 1));
  const r1 = Math.max(r0, Math.trunc(Number(windowPayload?.r1) || r0));
  let added = 0;
  const staleCells = [];

  const materializeStyleOnly = (coord, column, row, style) => {
    if (row <= bounds.lastRow && column <= bounds.lastColumn) return true;
    if (engineStyleHasBorder(style)) return borderAllowed.has(coord);
    return false;
  };

  for (const cell of cells) {
    const parsed = parseEngineCellRef(cell?.ref);
    if (!parsed || parsed.row < r0 || parsed.row > r1) continue;
    const hasContent = normalizeEngineValue(cell.value) !== ""
      || (typeof cell.formula === "string" && cell.formula.trim() !== "");
    const styleIndex = Math.max(0, Math.trunc(Number(cell.style) || 0));
    const style = styleCache.get(styleIndex) || mapEngineStyle(styleIndex, styles, adapter, options);
    styleCache.set(styleIndex, style);
    const item = mapEngineCell(cell, styles, adapter, {
      ...options,
      context: {
        covered,
        rowStyle: rowStyles.get(parsed.row),
        columnStyle: columnStyles.get(parsed.column),
        styleCache,
        materializeStyleOnly: hasContent || materializeStyleOnly(parsed.coord, parsed.column, parsed.row, style),
      },
    });
    if (!item) continue;
    if (!data.has(parsed.coord)) added += 1;
    data.set(parsed.coord, item);
    if (item.formula) staleCells.push(parsed.coord);
  }

  for (const run of styleRuns) {
    const row = Math.trunc(Number(run?.r) || 0);
    const c1 = Math.trunc(Number(run?.c1) || 0);
    const c2 = Math.trunc(Number(run?.c2) || 0);
    if (row < r0 || row > r1 || c1 < 1 || c2 < c1) continue;
    const styleIndex = Math.max(0, Math.trunc(Number(run.style) || 0));
    const style = styleCache.get(styleIndex) || mapEngineStyle(styleIndex, styles, adapter, options);
    styleCache.set(styleIndex, style);
    if (!engineStyleIsMeaningful(style, styleIndex)) continue;
    for (let c = c1; c <= c2; c++) {
      const coord = `${engineColumnLabel(c)}${row}`;
      if (covered.has(coord) || data.has(coord)) continue;
      if (!materializeStyleOnly(coord, c, row, style)) continue;
      data.set(coord, { val: "", formula: "", style: cloneStyle(style) });
      added += 1;
    }
  }

  // Style hàng/cột mặc định cho ô trống trong biên vật chất hóa (§5.2).
  const lastColumn = Math.max(bounds.lastColumn, 0);
  if (lastColumn > 0 && (rowStyles.size || columnStyles.size)) {
    // Style mặc định chỉ vật chất hóa trong biên contentBounds (§5.1/§5.2).
    const styleLastRow = Math.min(r1, bounds.lastRow);
    for (let row = r0; row <= styleLastRow; row++) {
      const rowStyle = rowStyles.get(row);
      for (let c = 1; c <= lastColumn; c++) {
        const styleIndex = rowStyle ?? columnStyles.get(c);
        if (!styleIndex) continue;
        const coord = `${engineColumnLabel(c)}${row}`;
        if (covered.has(coord) || data.has(coord)) continue;
        const style = styleCache.get(styleIndex) || mapEngineStyle(styleIndex, styles, adapter, options);
        styleCache.set(styleIndex, style);
        if (!engineStyleIsMeaningful(style, styleIndex)) continue;
        data.set(coord, { val: "", formula: "", style: cloneStyle(style) });
        added += 1;
      }
    }
  }

  return { added, staleCells };
}

function layoutMapsForSheet(payload, sheet, mdw) {
  const layout = layoutFor(payload, sheet);
  const bounds = contentBoundsFor(payload, sheet);
  const defaultPx = engineDefaultColumnPx(layout, mdw);
  const colWidths = new Map();
  const hiddenCols = new Set();
  let maxExplicitColumn = 0;
  for (const column of Array.isArray(layout.columns) ? layout.columns : []) {
    const min = Math.max(1, Math.trunc(Number(column?.min) || 0));
    const max = Math.min(MAX_COLUMN, Math.trunc(Number(column?.max) || min));
    if (max < min) continue;
    maxExplicitColumn = Math.max(maxExplicitColumn, max);
    const px = column?.width !== undefined && column?.width !== null
      ? engineColumnWidthPx(column.width, mdw)
      : defaultPx;
    for (let c = min; c <= max; c++) {
      const label = engineColumnLabel(c);
      if (px !== null) colWidths.set(label, px);
      if (column?.hidden === true) hiddenCols.add(label);
    }
  }
  // Đường FODS (overlay S30c) ghi px mặc định cho cột tới 256 vì lưới dùng
  // defaultColWidth=100 cho sách nhập; engine làm cùng để hai đường vẽ khớp.
  const defaultLimit = Math.min(
    ENGINE_DEFAULT_COL_LIMIT,
    Math.max(26, bounds.lastColumn, maxExplicitColumn),
  );
  for (let c = 1; c <= defaultLimit; c++) {
    const label = engineColumnLabel(c);
    if (!colWidths.has(label)) colWidths.set(label, defaultPx);
  }
  const { merges } = coveredCellsFor(layout);
  return { colWidths, hiddenCols, merges, defaultPx };
}

function rowLayoutForWindow(rows, defaultRowPx) {
  const rowHeights = new Map();
  const hiddenRows = new Set();
  const autoRows = new Map();
  for (const row of Array.isArray(rows) ? rows : []) {
    const number = Math.trunc(Number(row?.r) || 0);
    if (number < 1) continue;
    if (row?.hidden === true) hiddenRows.add(number);
    const px = engineRowHeightPx(row?.height);
    if (px !== null) {
      rowHeights.set(number, px);
      if (row?.customHeight !== true) autoRows.set(number, px);
    }
  }
  return { rowHeights, hiddenRows, autoRows, defaultRowPx };
}

/** Gộp một khoảng vào sổ đăng ký vùng đã nạp (§5.4). */
export function mergeEngineLoadedRange(registry, sheet, r0, r1) {
  const start = Math.max(1, Math.trunc(Number(r0) || 1));
  const end = Math.max(start, Math.trunc(Number(r1) || start));
  const ranges = [...(registry.get(sheet) || []), [start, end]].sort((a, b) => a[0] - b[0]);
  const merged = [];
  for (const range of ranges) {
    const last = merged[merged.length - 1];
    if (last && range[0] <= last[1] + 1) last[1] = Math.max(last[1], range[1]);
    else merged.push([...range]);
  }
  registry.set(sheet, merged);
  return merged;
}

export function engineRangeIsLoaded(registry, sheet, r0, r1) {
  const start = Math.max(1, Math.trunc(Number(r0) || 1));
  const end = Math.max(start, Math.trunc(Number(r1) || start));
  return (registry?.get?.(sheet) || []).some(([a, b]) => a <= start && b >= end);
}

export function engineMissingRanges(registry, sheet, r0, r1) {
  const start = Math.max(1, Math.trunc(Number(r0) || 1));
  const end = Math.max(start, Math.trunc(Number(r1) || start));
  const missing = [];
  let cursor = start;
  for (const [a, b] of registry?.get?.(sheet) || []) {
    if (b < cursor) continue;
    if (a > end) break;
    if (a > cursor) missing.push([cursor, Math.min(a - 1, end)]);
    cursor = Math.max(cursor, b + 1);
    if (cursor > end) break;
  }
  if (cursor <= end) missing.push([cursor, end]);
  return missing;
}

/**
 * Payload engine → workbook model đầy đủ metadata, sheetsData chỉ có cửa sổ
 * đầu của sheet active (§2 phương án B+).
 */
export function buildEngineWorkbook(enginePayload, adapter, options = {}) {
  const payload = enginePayload || {};
  const sheetInfos = Array.isArray(payload.sheets) ? payload.sheets : [];
  const sheets = sheetInfos.map(sheet => String(sheet?.name || "")).filter(Boolean);
  const effectiveSheets = sheets.length ? sheets : Object.keys(payload.layouts || {});
  if (!effectiveSheets.length) throw new Error("Payload engine không có sheet nào.");
  const activeSheet = effectiveSheets.includes(payload.activeSheet)
    ? payload.activeSheet
    : (sheetInfos.find(sheet => String(sheet?.state || "visible") === "visible")?.name || effectiveSheets[0]);
  const styles = payload.styles || {};
  const defaultFormat = Array.isArray(styles.formats) ? styles.formats[0] || {} : {};
  const mdw = engineDigitWidth(defaultFormat.font?.name, defaultFormat.font?.size, options);

  const workbook = {
    sheets: [...effectiveSheets],
    sheetsData: {},
    activeSheet,
    commentsBySheet: {},
    mergedRangesBySheet: {},
    namedRangesWorkbook: [],
    namedRangesBySheet: {},
    printAreaBySheet: {},
    pageSetupBySheet: {},
    validationHits: [],
    rowHeightsBySheet: {},
    colWidthsBySheet: {},
    userHiddenRowsBySheet: {},
    userHiddenColsBySheet: {},
    imagesAtOpenBySheet: {},
    imagesBySheet: {},
    tablesBySheet: {},
    slicersBySheet: {},
    scenariosBySheet: {},
    conditionalFormattingBySheet: {},
    dataValidationsBySheet: {},
    pivotTablesBySheet: {},
    chartsBySheet: {},
    textBoxesBySheet: {},
    shapesBySheet: {},
    drawingOrderBySheet: {},
    groupsBySheet: {},
    pageBreaksBySheet: {},
    outlineGroupsBySheet: {},
    autoRowsAtImportBySheet: {},
    freezePanesBySheet: {},
    autoFilterBySheet: {},
    sheetVisibilityBySheet: {},
    tabColors: {},
    contentBoundsBySheet: {},
    engineDefaultRowHeights: {},
    engineLoadedRanges: new Map(),
    engineMaterializedSheets: new Set(),
    ...calcSettings(payload),
  };

  const defined = parseDefinedNames(payload, effectiveSheets);
  workbook.namedRangesWorkbook = defined.namedRangesWorkbook;
  workbook.namedRangesBySheet = defined.namedRangesBySheet;
  workbook.printAreaBySheet = defined.printAreaBySheet;

  for (const sheet of effectiveSheets) {
    const layout = layoutFor(payload, sheet);
    const bounds = contentBoundsFor(payload, sheet);
    workbook.contentBoundsBySheet[sheet] = bounds;
    workbook.sheetsData[sheet] = new Map();
    workbook.commentsBySheet[sheet] = {};
    workbook.imagesAtOpenBySheet[sheet] = 0;
    workbook.imagesBySheet[sheet] = [];
    workbook.tablesBySheet[sheet] = [];
    workbook.slicersBySheet[sheet] = [];
    workbook.scenariosBySheet[sheet] = [];
    workbook.conditionalFormattingBySheet[sheet] = [];
    workbook.dataValidationsBySheet[sheet] = [];
    workbook.pivotTablesBySheet[sheet] = [];
    workbook.chartsBySheet[sheet] = [];
    workbook.textBoxesBySheet[sheet] = [];
    workbook.shapesBySheet[sheet] = [];
    workbook.drawingOrderBySheet[sheet] = [];
    workbook.groupsBySheet[sheet] = [];
    workbook.pageBreaksBySheet[sheet] = { rows: [], cols: [] };
    workbook.outlineGroupsBySheet[sheet] = [];
    workbook.freezePanesBySheet[sheet] = {
      rows: Math.max(0, Math.trunc(Number(layout.frozenRows) || 0)),
      cols: Math.max(0, Math.trunc(Number(layout.frozenColumns) || 0)),
    };
    if (layout.autoFilter) workbook.autoFilterBySheet[sheet] = String(layout.autoFilter);
    const { colWidths, hiddenCols, merges } = layoutMapsForSheet(payload, sheet, mdw);
    workbook.colWidthsBySheet[sheet] = colWidths;
    workbook.userHiddenColsBySheet[sheet] = hiddenCols;
    workbook.mergedRangesBySheet[sheet] = merges;
    const defaultRowPx = engineRowHeightPx(layout.defaultRowHeight) ?? 20;
    workbook.engineDefaultRowHeights[sheet] = defaultRowPx;
    workbook.rowHeightsBySheet[sheet] = new Map();
    workbook.userHiddenRowsBySheet[sheet] = new Set();
    workbook.autoRowsAtImportBySheet[sheet] = new Map();
    const state = String(sheetInfos.find(item => item?.name === sheet)?.state || "visible");
    if (state !== "visible") workbook.sheetVisibilityBySheet[sheet] = state;
    const tabColor = rgbToCss(layout.tabColor);
    if (tabColor) workbook.tabColors[sheet] = tabColor;
  }

  const firstWindow = payload.firstWindow || { sheet: activeSheet, r0: 1, r1: 200, cells: [], styleRuns: [], rows: [] };
  const firstSheet = effectiveSheets.includes(firstWindow.sheet) ? firstWindow.sheet : activeSheet;
  const firstResult = applyWindowIntoData(
    workbook.sheetsData[firstSheet], firstSheet, firstWindow, payload, adapter, options,
  );
  const firstRows = rowLayoutForWindow(firstWindow.rows, workbook.engineDefaultRowHeights[firstSheet]);
  workbook.rowHeightsBySheet[firstSheet] = firstRows.rowHeights;
  workbook.userHiddenRowsBySheet[firstSheet] = firstRows.hiddenRows;
  workbook.autoRowsAtImportBySheet[firstSheet] = firstRows.autoRows;
  mergeEngineLoadedRange(workbook.engineLoadedRanges, firstSheet, firstWindow.r0, firstWindow.r1);
  workbook.engineFirstWindowStaleCells = firstResult.staleCells;
  workbook.rowCountHint = Math.max(200, workbook.contentBoundsBySheet[activeSheet]?.lastRow || 0);
  return workbook;
}

/**
 * Điền một cửa sổ engine vào workbook model hoặc lưới đang sống.
 * Trả {added, staleCells, rowsUpdated} — staleCells là ô công thức vừa điền
 * (móc 3/tính lại là S3-3; lát này chỉ báo danh sách).
 */
export function applyEngineWindow(workbookOrGrid, sheet, windowPayload, adapter, options = {}) {
  const target = workbookOrGrid || {};
  const payload = options.payload || target.__vnoEnginePayload || {};
  if (!target.sheetsData) target.sheetsData = {};
  if (!target.sheetsData[sheet]) target.sheetsData[sheet] = new Map();
  const data = target.sheetsData[sheet];
  const result = applyWindowIntoData(data, sheet, windowPayload, payload, adapter, options);

  const defaultRowPx = target.engineDefaultRowHeights?.[sheet]
    ?? target.__vnoEngineDefaultRowHeights?.[sheet]
    ?? engineRowHeightPx(layoutFor(payload, sheet).defaultRowHeight)
    ?? 20;
  const rowLayout = rowLayoutForWindow(windowPayload?.rows, defaultRowPx);
  if (!target.rowHeightsBySheet) target.rowHeightsBySheet = {};
  if (!target.userHiddenRowsBySheet) target.userHiddenRowsBySheet = {};
  if (!target.autoRowsAtImportBySheet) target.autoRowsAtImportBySheet = {};
  const rowHeights = target.rowHeightsBySheet[sheet] instanceof Map
    ? target.rowHeightsBySheet[sheet]
    : new Map(Object.entries(target.rowHeightsBySheet[sheet] || {}).map(([k, v]) => [Number(k), v]));
  const hiddenRows = target.userHiddenRowsBySheet[sheet] instanceof Set
    ? target.userHiddenRowsBySheet[sheet]
    : new Set(target.userHiddenRowsBySheet[sheet] || []);
  const autoRows = target.autoRowsAtImportBySheet[sheet] instanceof Map
    ? target.autoRowsAtImportBySheet[sheet]
    : new Map();
  let rowsUpdated = 0;
  for (const [row, px] of rowLayout.rowHeights) {
    if (rowHeights.get(row) !== px) rowsUpdated += 1;
    rowHeights.set(row, px);
  }
  for (const row of rowLayout.hiddenRows) hiddenRows.add(row);
  for (const [row, px] of rowLayout.autoRows) autoRows.set(row, px);
  target.rowHeightsBySheet[sheet] = rowHeights;
  target.userHiddenRowsBySheet[sheet] = hiddenRows;
  target.autoRowsAtImportBySheet[sheet] = autoRows;

  const registry = target.engineLoadedRanges || target.__vnoEngineLoadedRanges;
  if (registry instanceof Map) mergeEngineLoadedRange(registry, sheet, windowPayload?.r0, windowPayload?.r1);
  return { added: result.added, staleCells: result.staleCells, rowsUpdated };
}
