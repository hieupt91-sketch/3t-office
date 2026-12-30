/**
 * W3: lưu XLSX qua OOXML engine bằng danh sách ô đã đổi (cờ VNO_OOXML_ENGINE=1, mặc định tắt).
 *
 * Lúc mở (và sau mỗi lần lưu) chụp nội dung từng ô cùng "phần khung" — mọi thứ `serializeToFods` ghi ra ngoài các
 * ô: hàng/cột, ô gộp, biểu đồ, ghi chú, vùng in, định dạng có điều kiện… Lúc lưu, nếu khung còn y nguyên và mọi ô
 * đổi đều là thay đổi NỘI DUNG thì trả danh sách ô cho engine; khác đi thì trả lý do để lưu bằng LibreOffice như cũ.
 * So khung bằng chính `serializeToFods` nên tính năng mới nào được lưu qua FODS cũng tự được canh, không cần khai báo.
 */

import { formatPatch, numberFormatCode } from "./sheet-engine-style.js";

const COORD = /^[A-Z]{1,3}[1-9]\d*$/;
const EXCEL_ERROR = /^#(?:NULL!|DIV\/0!|VALUE!|REF!|NAME\?|NUM!|N\/A|SPILL!|CALC!)$/;
const MAX_STRING = 32767;
/** Vượt số ô này thì không chụp: bộ nhớ và thời gian mở quan trọng hơn. */
export const SAVE_BASELINE_MAX_CELLS = 1500000;

const isBlank = value => value === "" || value === undefined || value === null;

function sheetCells(grid, name) {
  return grid.sheetsData?.[name] || new Map();
}

/** Khung tài liệu = FODS của đúng sổ này khi mọi ô đều trống và mọi cột rộng mặc định (độ rộng cột được so riêng). */
export function documentFrame(adapter) {
  const grid = adapter.grid;
  const original = grid.sheetsData;
  const blank = {};
  for (const name of Object.keys(original || {})) blank[name] = new Map();
  grid.sheetsData = blank;
  const widths = grid.colWidthsBySheet;
  grid.colWidthsBySheet = {};
  try {
    return adapter.serializeToFods()
      .replace("<!-- vno-pristine-xlsx-source -->\n", "")
      .replace(/<config:config-item config:name="ActiveTable"[^>]*>[^<]*<\/config:config-item>/, "");
  } finally {
    grid.sheetsData = original;
    grid.colWidthsBySheet = widths;
  }
}

const columnWidths = grid => new Map(Object.entries(grid.colWidthsBySheet || {}).map(([name, widths]) => [name, new Map(widths || [])]));

/** Cột đã đổi độ rộng; null khi không chắc bề rộng đang hiện. Lưới bỏ mục của cột rộng đúng bằng mặc định của lưới. */
function changedColumns(grid, baseline) {
  const columns = [];
  for (const sheet of grid.sheets) {
    const before = baseline.widths?.get(sheet) || new Map();
    const now = grid.colWidthsBySheet?.[sheet] || new Map();
    for (const col of before.keys()) if (!now.has(col)) {
      if (!(grid.defaultColWidth > 0)) return null;
      columns.push({ sheet, col, px: grid.defaultColWidth });
    }
    for (const [col, px] of now) if (before.get(col) !== px) columns.push({ sheet, col, px });
  }
  return columns;
}

function captureCell(adapter, item) {
  const style = item.style || {};
  const xf = style.origXf ?? null;
  const entry = { v: item.val, f: item.formula || "", xf };
  // Ô không mang chỉ số định dạng gốc thì giữ dấu vân tay để biết định dạng có bị đổi không.
  if (xf === null || style.styleHashAtImport !== adapter._computeStyleHash(style)) entry.h = adapter._computeStyleHash(style);
  if (item.richText) entry.rt = item.richText;
  if (item.format) entry.fm = JSON.stringify(item.format);
  if (item.hyperlink) entry.hl = item.hyperlink;
  if (item.externalLink) entry.ex = true;
  if (item.isArrayFormula) entry.ar = item.arrayRange || true;
  if (item.sparkline) entry.sp = JSON.stringify(item.sparkline);
  return entry;
}

/** @returns baseline hoặc null khi sổ quá lớn. `fromDisk`: ô mang đúng chỉ số định dạng của tệp trên đĩa. */
export function captureSaveBaseline(adapter, { fromDisk = true } = {}) {
  const grid = adapter?.grid;
  if (!grid?.sheetsData) return null;
  let total = 0;
  for (const name of grid.sheets) total += sheetCells(grid, name).size;
  if (total > SAVE_BASELINE_MAX_CELLS) return null;
  const sheets = new Map();
  const formats = new Map(); // chỉ số định dạng trong tệp → dấu vân tay lúc mở
  for (const name of grid.sheets) {
    const cells = new Map();
    for (const [coord, item] of sheetCells(grid, name)) {
      if (!item) continue;
      cells.set(coord, captureCell(adapter, item));
      const { origXf, styleHashAtImport } = item.style || {};
      if (origXf != null && styleHashAtImport !== undefined && !formats.has(origXf)) formats.set(origXf, styleHashAtImport);
    }
    sheets.set(name, cells);
  }
  return { path: adapter.sourceFilePath || null, structure: grid.structureRevision || 0, frame: documentFrame(adapter), widths: columnWidths(grid), sheets, formats, fromDisk };
}

/** Thêm các ô vừa nạp theo cửa sổ (đường mở qua engine) vào baseline: đó là dữ liệu của tệp, không phải sửa đổi. */
export function extendSaveBaseline(adapter, baseline, sheetName, coords) {
  const cells = baseline?.sheets.get(sheetName);
  if (!cells) return;
  const current = sheetCells(adapter.grid, sheetName);
  for (const coord of coords) {
    const item = current.get(coord);
    if (!item || cells.has(coord)) continue;
    cells.set(coord, captureCell(adapter, item));
    const { origXf, styleHashAtImport } = item.style || {};
    if (origXf != null && styleHashAtImport !== undefined && !baseline.formats.has(origXf)) baseline.formats.set(origXf, styleHashAtImport);
  }
}

function typedValue(value) {
  if (typeof value === "number") return Number.isFinite(value) ? { value, type: "number" } : null;
  if (typeof value === "boolean") return { value, type: "bool" };
  if (typeof value !== "string") return null;
  const text = value.replace(/\r\n?/g, "\n");
  return text.length <= MAX_STRING ? { value: text, type: "string" } : null;
}

/** Định dạng gốc trong tệp của một ô đã đổi định dạng: { base: chỉ số, hash: dấu vân tay lúc mở } hoặc null. */
function sourceFormat(baseline, base, style, unstyled) {
  if (!baseline.fromDisk || !baseline.formats) return null;
  const xf = style.origXf ?? null;
  if (xf !== null) return style.styleHashAtImport === undefined ? null : { base: xf, hash: style.styleHashAtImport };
  if (!base) return { base: 0, hash: unstyled };
  return base.xf !== null && baseline.formats.has(base.xf) ? { base: base.xf, hash: baseline.formats.get(base.xf) } : null;
}

const refuse = reason => ({ ok: false, reason });

/** Danh sách ô đã đổi so với baseline, hoặc lý do phải lưu bằng LibreOffice. */
export function buildSaveDelta(adapter, baseline) {
  const grid = adapter?.grid;
  if (!baseline || !grid) return refuse("no_baseline");
  if (baseline.path !== adapter.sourceFilePath || !/\.xlsx$/i.test(String(baseline.path || ""))) return refuse("path");
  if ((grid.structureRevision || 0) !== baseline.structure) return refuse("structure");
  if (grid.sheets.length !== baseline.sheets.size || !grid.sheets.every(name => baseline.sheets.has(name))) return refuse("sheets");

  const cells = [], recalculated = [], cleared = [], styled = [], formats = [];
  const formatIndex = new Map();
  const unstyled = adapter._computeStyleHash({});
  for (const sheet of grid.sheets) {
    const before = baseline.sheets.get(sheet);
    const now = sheetCells(grid, sheet);
    for (const [ref, item] of now) {
      if (!item) continue;
      const base = before.get(ref);
      const style = item.style || {};
      const xf = style.origXf ?? null;
      const hash = adapter._computeStyleHash(style);
      const pristineStyle = xf !== null && style.styleHashAtImport === hash;
      let styleIndex, format;
      if (base && base.xf === xf && (base.h === undefined ? pristineStyle : base.h === adapter._computeStyleHash(style))) {
        styleIndex = undefined;
      } else if (pristineStyle && baseline.fromDisk) {
        styleIndex = xf; // ô được chuyển chỗ (sắp xếp, cắt dán) mang theo định dạng gốc
      } else if (!base && xf === null && hash === unstyled && !item.format) {
        styleIndex = undefined; // ô mới, chưa định dạng
      } else {
        const source = sourceFormat(baseline, base, style, unstyled);
        const set = source && formatPatch(adapter, source.hash, style);
        if (!set) return refuse("style");
        if (hash === unstyled) {
          styleIndex = 0; // Xóa định dạng: về đúng định dạng mặc định của tệp
        } else if (!Object.keys(set).length) {
          styleIndex = source.base;
        } else {
          const key = `${source.base}|${JSON.stringify(set)}`;
          if (!formatIndex.has(key)) { formatIndex.set(key, formats.length); formats.push({ base: source.base, set }); }
          format = formatIndex.get(key);
        }
        styled.push({ sheet, ref, item, ...(format === undefined ? { styleIndex } : { format }) });
      }
      const formula = item.formula && String(item.formula).startsWith("=") ? String(item.formula) : "";
      const baseFormula = base?.f || "";
      const sameContent = base ? base.v === item.val && baseFormula === (item.formula || "") : isBlank(item.val) && !formula;
      if (base && (base.fm || "") !== (item.format ? JSON.stringify(item.format) : "")) return refuse("style");
      if ((base?.hl || "") !== (item.hyperlink || "")) return refuse("hyperlink");
      if ((base?.sp || "") !== (item.sparkline ? JSON.stringify(item.sparkline) : "")) return refuse("sparkline");
      if (Boolean(base?.ar) !== Boolean(item.isArrayFormula)) return refuse("array");
      if (item.richText && item.richText !== base?.rt) return refuse("rich_text");
      if (sameContent) {
        if (base?.rt && !item.richText) return refuse("rich_text");
        if (styleIndex === undefined && format === undefined) continue;
        if (!COORD.test(ref)) return refuse("reference");
        cells.push({ sheet, ref, styleOnly: true, ...(format === undefined ? { styleIndex } : { format }) });
        continue;
      }
      if (!COORD.test(ref)) return refuse("reference");
      if (item.isArrayFormula) return refuse("array");
      if (item.externalLink || base?.ex) return refuse("external_link");
      const xfPart = format !== undefined ? { format } : styleIndex === undefined ? {} : { styleIndex };
      if (!formula) {
        if (isBlank(item.val)) {
          if (Object.keys(xfPart).length) cells.push({ sheet, ref, styleOnly: true, ...xfPart });
          if (baseFormula || !isBlank(base?.v)) cleared.push({ sheet, range: ref });
          continue;
        }
        const typed = typedValue(item.val);
        if (!typed) return refuse("value");
        cells.push({ sheet, ref, ...typed, ...xfPart });
        continue;
      }
      const cached = isBlank(item.val) ? { value: "", type: "string" } : typedValue(item.val);
      if (!cached) return refuse("value");
      const cachedType = EXCEL_ERROR.test(String(cached.value)) ? "error" : cached.type;
      if (formula === baseFormula) {
        recalculated.push({ sheet, ref, cached: cached.value, cachedType, ...xfPart });
        continue;
      }
      const fileFormula = adapter.formulaForXlsxFile(formula, sheet, ref);
      if (!fileFormula) return refuse("formula");
      cells.push({ sheet, ref, formula: fileFormula, cached: cached.value, cachedType, ...xfPart });
    }
    for (const [ref, base] of before) {
      if (now.get(ref)) continue;
      if (base.ar) return refuse("array");
      if (base.hl) return refuse("hyperlink");
      if (base.sp) return refuse("sparkline");
      if (base.f || !isBlank(base.v)) cleared.push({ sheet, range: ref });
    }
  }
  const columns = changedColumns(grid, baseline);
  if (!columns) return refuse("columns");
  if (!cells.length && !recalculated.length && !cleared.length && !columns.length) return refuse("nothing_changed");
  if (documentFrame(adapter) !== baseline.frame) return refuse("document_frame");
  return {
    ok: true, styled,
    delta: { cells, recalculated, cleared_cells: cleared, ...(formats.length ? { formats } : {}), ...(columns.length ? { columns } : {}), activeSheet: grid.activeSheet },
  };
}

/**
 * Sau khi lưu xong: ô đã đổi định dạng mang chỉ số định dạng mới trong tệp, để lần lưu sau vẫn đi engine và đường
 * LibreOffice vẫn khôi phục đúng. `captured` là baseline chụp trước khi ghi; ô bị sửa tiếp trong lúc ghi thì để nguyên.
 */
export function adoptSavedFormats(adapter, captured, styled, indexes) {
  const known = new Map();
  for (const { sheet, ref, item, styleIndex, format } of styled) {
    const entry = captured?.sheets.get(sheet)?.get(ref);
    const index = format === undefined ? styleIndex : indexes?.[format];
    if (!entry || !Number.isInteger(index)) continue;
    const live = sheetCells(adapter.grid, sheet).get(ref);
    const style = live?.style || {};
    if (live !== item || entry.h !== adapter._computeStyleHash(style)) {
      delete entry.h;
      entry.xf = index;
      continue;
    }
    const next = { ...style };
    if (next.numberFormat && !next.numberFormat.excelCode) {
      let excelCode = "";
      try { excelCode = numberFormatCode(adapter, next.numberFormat); } catch { /* mã không đổi trong lần lưu này: giữ như cũ */ }
      if (excelCode) next.numberFormat = { ...next.numberFormat, excelCode };
    }
    next.origXf = index;
    next.styleHashAtImport = adapter._computeStyleHash(next);
    live.style = next;
    entry.xf = index;
    delete entry.h;
    if (!known.has(index)) known.set(index, next.styleHashAtImport);
  }
  for (const [index, hash] of known) if (!captured.formats.has(index)) captured.formats.set(index, hash);
}
