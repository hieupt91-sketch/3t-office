/**
 * Chuyển kết quả đọc của engine OOXMLKit (giao thức docs/ooxml/ENGINE-PROTOCOL.md) sang đúng các định dạng
 * nhập mà adapter Doc/Sheet/Slide đã hiểu sẵn trên desktop: HTML cho Doc, FODS tối thiểu cho Sheet,
 * FODP tối thiểu cho Slide. Dùng lại đường nạp hiện có (REUSE BEFORE REWRITE), không đụng mô hình của app.
 *
 * Giới hạn Phase 1 (ghi rõ trong Trợ giúp): Doc giữ chữ, đậm/nghiêng, màu, cỡ chữ, căn lề, tiêu đề, bảng chữ
 * (bảng đặt sau thân bài); Sheet giữ giá trị + công thức của tối đa MAX_SHEET_ROWS hàng mỗi sheet; Slide giữ
 * tiêu đề, chữ các khung, ghi chú. Hình ảnh, bố cục trang và định dạng nâng cao chưa hiển thị.
 *
 * Thuần dữ liệu: không DOM, không mạng — test được bằng Node.
 */

export const MAX_SHEET_ROWS = 2000;

export function escapeXml(value) {
  return String(value ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F]/g, "");
}

const HEADING_RE = /^(?:heading|title|tieude|tiêuđề)\s*([1-6])?$/i;
const ALIGN = { center: "center", right: "right", end: "right", both: "justify", justify: "justify", left: "left", start: "left" };

function runToHtml(run) {
  let html = escapeXml(run?.text ?? "").replace(/\n/g, "<br>").replace(/\t/g, "&emsp;");
  if (!html) return "";
  const styles = [];
  if (typeof run.color === "string" && /^[0-9a-f]{6}$/i.test(run.color)) styles.push(`color:#${run.color}`);
  if (Number.isFinite(run.fontSize) && run.fontSize > 0) styles.push(`font-size:${run.fontSize}pt`);
  if (run.strike || run.doubleStrike) styles.push("text-decoration:line-through");
  if (run.caps) styles.push("text-transform:uppercase");
  if (run.smallCaps) styles.push("font-variant:small-caps");
  if (styles.length) html = `<span style="${styles.join(";")}">${html}</span>`;
  if (run.italic) html = `<em>${html}</em>`;
  if (run.bold) html = `<strong>${html}</strong>`;
  return html;
}

/** `doc.read` → HTML mà WriterAdapter._normalizeImportedHtml nhận như bản HTML của desktop. */
export function docReadToHtml(read) {
  const parts = [];
  for (const p of read?.paragraphs || []) {
    const runs = Array.isArray(p.runs) && p.runs.length ? p.runs.filter((r) => !r.vanish) : [{ text: p.text }];
    const inner = runs.map(runToHtml).join("") || "<br>";
    const heading = HEADING_RE.exec(String(p.style || "").replace(/\s+/g, ""));
    const tag = heading ? `h${Math.min(3, Number(heading[1] || 1))}` : "p";
    const align = ALIGN[String(p.alignment || "").toLowerCase()];
    const attrs = [`data-vno-ooxml-index="${Number(p.index) || 0}"`];
    if (align && align !== "left") attrs.push(`style="text-align:${align}"`);
    parts.push(`<${tag} ${attrs.join(" ")}>${inner}</${tag}>`);
  }
  for (const table of read?.tables || []) {
    const rows = (table || []).map((row) => `<tr>${(row || []).map((cell) => `<td>${escapeXml(cell).replace(/\n/g, "<br>") || "<br>"}</td>`).join("")}</tr>`);
    if (rows.length) parts.push(`<table border="1" style="border-collapse:collapse">${rows.join("")}</table>`);
  }
  if (!parts.length) parts.push("<p><br></p>");
  return `<!DOCTYPE html><html><head><meta charset="utf-8"></head><body>${parts.join("\n")}</body></html>`;
}

/** "AB12" → { col: 28, row: 12 } (1-based). */
export function parseCellRef(ref) {
  const m = /^\$?([A-Z]{1,3})\$?(\d+)$/i.exec(String(ref || ""));
  if (!m) return null;
  let col = 0;
  for (const ch of m[1].toUpperCase()) col = col * 26 + (ch.charCodeAt(0) - 64);
  return { col, row: Number(m[2]) };
}

/** Số sê-ri ngày kiểu Excel (hệ 1900) → "YYYY-MM-DD" hoặc "YYYY-MM-DDTHH:MM:SS" khi có phần giờ. */
export function excelSerialToIsoDate(serial) {
  if (!Number.isFinite(serial) || serial < 0 || serial > 2958465) return null;
  const ms = Math.round((serial - 25569) * 86400000); // 25569 = 1970-01-01; Excel coi 1900 là năm nhuận (giữ như Excel)
  const iso = new Date(ms).toISOString();
  return serial % 1 === 0 ? iso.slice(0, 10) : iso.slice(0, 19);
}

function cellToFods(cell) {
  const value = cell?.value || { t: "empty" };
  const formula = cell?.formula ? ` table:formula="of:=${escapeXml(cell.formula)}"` : "";
  switch (value.t) {
    case "n": {
      const v = Number(value.v);
      if (!Number.isFinite(v)) return `<table:table-cell${formula}/>`;
      if (cell.isDate) {
        const iso = excelSerialToIsoDate(v);
        if (iso) return `<table:table-cell office:value-type="date" office:date-value="${iso}"${formula}><text:p>${iso.slice(0, 10)}</text:p></table:table-cell>`;
      }
      return `<table:table-cell office:value-type="float" office:value="${v}"${formula}><text:p>${escapeXml(String(v))}</text:p></table:table-cell>`;
    }
    case "b":
      return `<table:table-cell office:value-type="boolean" office:boolean-value="${value.v ? "true" : "false"}"${formula}><text:p>${value.v ? "TRUE" : "FALSE"}</text:p></table:table-cell>`;
    case "s":
    case "e": {
      const lines = String(value.v ?? "").split("\n").map((line) => `<text:p>${escapeXml(line)}</text:p>`).join("");
      return `<table:table-cell office:value-type="string"${formula}>${lines}</table:table-cell>`;
    }
    default:
      return formula ? `<table:table-cell${formula}/>` : "<table:table-cell/>";
  }
}

/**
 * [{name, cells:[{ref,value,formula}]}] (cells từ sheet.readRows) → FODS tối thiểu cho SheetAdapter.loadFromFods.
 * Hàng/cột trống được nén bằng number-rows-repeated / number-columns-repeated.
 */
export function sheetsToFods(sheets) {
  const tables = [];
  for (const sheet of sheets || []) {
    const rows = new Map();
    for (const cell of sheet?.cells || []) {
      const pos = parseCellRef(cell.ref);
      if (!pos) continue;
      if (!rows.has(pos.row)) rows.set(pos.row, new Map());
      rows.get(pos.row).set(pos.col, cell);
    }
    const rowNumbers = [...rows.keys()].sort((a, b) => a - b);
    const xmlRows = [];
    let nextRow = 1;
    for (const r of rowNumbers) {
      if (r > nextRow) xmlRows.push(`<table:table-row table:number-rows-repeated="${r - nextRow}"><table:table-cell/></table:table-row>`);
      const cols = [...rows.get(r).keys()].sort((a, b) => a - b);
      const xmlCells = [];
      let nextCol = 1;
      for (const c of cols) {
        if (c > nextCol) xmlCells.push(`<table:table-cell table:number-columns-repeated="${c - nextCol}"/>`);
        xmlCells.push(cellToFods(rows.get(r).get(c)));
        nextCol = c + 1;
      }
      xmlRows.push(`<table:table-row>${xmlCells.join("")}</table:table-row>`);
      nextRow = r + 1;
    }
    if (!xmlRows.length) xmlRows.push("<table:table-row><table:table-cell/></table:table-row>");
    tables.push(`<table:table table:name="${escapeXml(sheet?.name || `Sheet${tables.length + 1}`)}">${xmlRows.join("")}</table:table>`);
  }
  if (!tables.length) tables.push('<table:table table:name="Sheet1"><table:table-row><table:table-cell/></table:table-row></table:table>');
  return `<?xml version="1.0" encoding="UTF-8"?>
<office:document xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" xmlns:of="urn:oasis:names:tc:opendocument:xmlns:of:1.2" office:version="1.2" office:mimetype="application/vnd.oasis.opendocument.spreadsheet"><office:body><office:spreadsheet>${tables.join("")}</office:spreadsheet></office:body></office:document>`;
}

const TITLE_PLACEHOLDERS = new Set(["title", "ctrTitle"]);

function textBox(text) {
  const lines = String(text ?? "").split("\n").map((line) => `<text:p>${escapeXml(line)}</text:p>`).join("");
  return `<draw:frame><draw:text-box>${lines || "<text:p/>"}</draw:text-box></draw:frame>`;
}

/** slide.read của từng slide → FODP tối thiểu cho SlidesAdapter.parseFodp (khung đầu = tiêu đề). */
export function slidesToFodp(slides) {
  const pages = (slides || []).map((slide, i) => {
    const shapes = (slide?.shapes || []).filter((s) => typeof s.text === "string" || Array.isArray(s.table));
    const titleShape = shapes.find((s) => TITLE_PLACEHOLDERS.has(s.placeholder)) || null;
    const title = titleShape ? titleShape.text : (slide?.title ?? "");
    const bodyTexts = shapes
      .filter((s) => s !== titleShape)
      .map((s) => (Array.isArray(s.table) ? s.table.map((row) => (row || []).join("\t")).join("\n") : s.text))
      .filter((t) => String(t || "").trim() !== "");
    const notes = slide?.notes ? `<presentation:notes><draw:frame presentation:class="notes"><draw:text-box>${String(slide.notes).split("\n").map((l) => `<text:p>${escapeXml(l)}</text:p>`).join("")}</draw:text-box></draw:frame></presentation:notes>` : "";
    return `<draw:page draw:name="page${i + 1}">${textBox(title)}${textBox(bodyTexts.join("\n"))}${notes}</draw:page>`;
  });
  if (!pages.length) pages.push(`<draw:page draw:name="page1">${textBox("")}${textBox("")}</draw:page>`);
  return `<?xml version="1.0" encoding="UTF-8"?>
<office:document xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0" xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" xmlns:presentation="urn:oasis:names:tc:opendocument:xmlns:presentation:1.0" office:version="1.2"><office:body><office:presentation>${pages.join("")}</office:presentation></office:body></office:document>`;
}
