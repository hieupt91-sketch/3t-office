/**
 * Dựng "delta" lưu cho vỏ di động: so NỘI DUNG GỐC (chụp lúc mở, theo view-model) với NỘI DUNG HIỆN TẠI
 * (chuỗi app xuất khi người dùng chạm Lưu) rồi sinh ra đối tượng delta khai báo cho engine OOXMLKit
 * (`xlsx.save` / `docx.save` / `pptx.save`). Engine áp delta trên bản gốc trên đĩa (giữ nguyên byte các phần
 * KHÔNG đụng tới) rồi tự mở lại kiểm chứng.
 *
 * TRUNG THỰC VỀ ĐỘ PHỦ (xem bảng trong docs/ios/HANDOFF-IOS-SAVE-2811.md):
 *  - XLSX: sửa GIÁ TRỊ ô (số/chuỗi/bool) và CÔNG THỨC lưu đúng. Ô ngày và định dạng ô (màu/viền/kiểu) KHÔNG
 *    biểu diễn được qua view-model tối giản → báo "dropped", không lưu phần đó.
 *  - DOCX: sửa CHỮ của đoạn văn (và ô bảng) lưu đúng NỘI DUNG CHỮ; định dạng run bên trong đoạn bị sửa co về
 *    một run (giới hạn của setText). Thêm/xóa đoạn (đổi số đoạn) chưa hỗ trợ → báo "dropped".
 *  - PPTX: sửa TIÊU ĐỀ và GHI CHÚ slide lưu đúng; sửa chữ trong khung nội dung (nhiều shape gộp) chưa map được
 *    về từng shape → báo "dropped".
 *
 * Thuần dữ liệu: không DOM, không mạng — test được bằng Node.
 */

/* ----------------------------- tiện ích chung ----------------------------- */

function decodeEntities(s) {
  return String(s ?? "")
    .replace(/<br\s*\/?>(?=)/gi, "\n")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&apos;/g, "'")
    .replace(/&amp;/g, "&");
}

/** Bỏ mọi thẻ, chuyển <br> thành \n, giải mã thực thể, chuẩn hoá khoảng trắng cuối/đầu dòng. */
function elementText(innerHtml) {
  const withBreaks = String(innerHtml ?? "")
    .replace(/<br\s*\/?>/gi, "\n")
    .replace(/<\/(p|div|li|tr)>/gi, "\n")
    .replace(/<[^>]+>/g, "");
  return decodeEntities(withBreaks).replace(/ /g, " ").replace(/[ \t]+\n/g, "\n").replace(/\n{3,}/g, "\n\n").trim();
}

function attr(tag, name) {
  const m = new RegExp(`${name}\\s*=\\s*"([^"]*)"`, "i").exec(tag);
  return m ? decodeEntities(m[1]) : null;
}

/** "A1" ↔ {col,row}; số cột 1-based → chữ cột. */
function colLetter(col) {
  let s = "";
  let n = col;
  while (n > 0) { const r = (n - 1) % 26; s = String.fromCharCode(65 + r) + s; n = Math.floor((n - 1) / 26); }
  return s;
}

/* ------------------------------- SHEET / XLSX ------------------------------ */

/** Phân tích một chuỗi FODS → Map<tên-sheet, Map<A1, {type,value,formula,raw}>>. Giữ thứ tự sheet. */
export function parseFods(fods) {
  const sheets = [];
  const tableRe = /<table:table\b([^>]*)>([\s\S]*?)<\/table:table>/gi;
  let tm;
  while ((tm = tableRe.exec(fods))) {
    const name = attr(tm[1], "table:name") || `Sheet${sheets.length + 1}`;
    const cells = new Map();
    const body = tm[2];
    // Khớp thẻ TỰ ĐÓNG trước (nếu để thẻ cặp trước, `[\s\S]*?` sẽ nuốt sang ô/hàng kế tiếp).
    const rowRe = /<table:table-row\b([^>]*?)\/>|<table:table-row\b([^>]*?)>([\s\S]*?)<\/table:table-row>/gi;
    let rm;
    let row = 0;
    while ((rm = rowRe.exec(body))) {
      const rowAttrs = rm[1] || rm[2] || "";
      const repeat = Math.max(1, Number(attr(rowAttrs, "table:number-rows-repeated") || 1));
      const inner = rm[3] || "";
      // Chỉ khai triển lặp cho hàng có nội dung; hàng rỗng lặp lớn (nén) bỏ qua để không nổ bộ nhớ.
      const hasContent = /<table:table-cell[^>]*>[\s\S]*?<\/table:table-cell>/i.test(inner);
      const times = hasContent ? repeat : 1;
      for (let t = 0; t < times; t++) {
        row += 1;
        let col = 0;
        const cellRe = /<table:table-cell\b([^>]*?)\/>|<table:table-cell\b([^>]*?)>([\s\S]*?)<\/table:table-cell>/gi;
        let cm;
        while ((cm = cellRe.exec(inner))) {
          const cAttrs = cm[1] || cm[2] || "";
          const cRepeat = Math.max(1, Number(attr(cAttrs, "table:number-columns-repeated") || 1));
          const cInner = cm[3] || "";
          const parsed = parseFodsCell(cAttrs, cInner);
          for (let c = 0; c < cRepeat; c++) {
            col += 1;
            if (parsed) cells.set(`${colLetter(col)}${row}`, parsed);
          }
        }
      }
      if (!hasContent && repeat > 1) row += repeat - 1;
    }
    sheets.push({ name, cells });
  }
  const map = new Map();
  for (const s of sheets) map.set(s.name, s.cells);
  return { order: sheets.map((s) => s.name), byName: map };
}

function parseFodsCell(cAttrs, cInner) {
  const valueType = attr(cAttrs, "office:value-type");
  const formulaRaw = attr(cAttrs, "table:formula");
  const formula = formulaRaw ? formulaRaw.replace(/^of:/, "").replace(/^=/, "") : null;
  const text = elementText(cInner);
  if (!valueType && !formula && !text) return null;
  if (valueType === "float") return { type: "number", value: Number(attr(cAttrs, "office:value")), formula, raw: text };
  if (valueType === "boolean") return { type: "bool", value: attr(cAttrs, "office:boolean-value") === "true", formula, raw: text };
  if (valueType === "date") return { type: "date", value: attr(cAttrs, "office:date-value"), formula, raw: text };
  if (valueType === "string" || text || formula) return { type: "string", value: text, formula, raw: text };
  return null;
}

function cellValueEqual(a, b) {
  if (!a && !b) return true;
  if (!a || !b) return false;
  if (a.formula || b.formula) return (a.formula || "") === (b.formula || "");
  if (a.type !== b.type) return false;
  if (a.type === "number") return Number(a.value) === Number(b.value);
  if (a.type === "bool") return Boolean(a.value) === Boolean(b.value);
  if (a.type === "date") return String(a.value) === String(b.value);
  return String(a.value ?? "") === String(b.value ?? "");
}

function buildXlsxDelta(baseFods, curFods) {
  const base = parseFods(baseFods);
  const cur = parseFods(curFods);
  const cells = [];
  const dropped = [];
  for (const name of cur.order) {
    const baseCells = base.byName.get(name) || new Map();
    const curCells = cur.byName.get(name) || new Map();
    const refs = new Set([...baseCells.keys(), ...curCells.keys()]);
    for (const ref of refs) {
      const b = baseCells.get(ref) || null;
      const c = curCells.get(ref) || null;
      if (cellValueEqual(b, c)) continue;
      if (c && c.type === "date") {
        dropped.push({ kind: "xlsx.dateCell", detail: `Ô ngày ${name}!${ref} đã sửa — lưu ô ngày chưa được hỗ trợ.` });
        continue;
      }
      if (!c) {
        // Ô bị xoá nội dung.
        cells.push({ __clear: true, sheet: name, ref });
        continue;
      }
      if (c.formula) { cells.push({ sheet: name, ref, formula: c.formula }); continue; }
      cells.push({ sheet: name, ref, type: c.type, value: c.value });
    }
  }
  const clearedRefs = cells.filter((c) => c.__clear);
  const writeCells = cells.filter((c) => !c.__clear);
  const delta = {};
  if (writeCells.length) delta.cells = writeCells;
  if (clearedRefs.length) {
    delta.cleared_cells = clearedRefs.map((c) => ({ sheet: c.sheet, range: `${c.ref}:${c.ref}` }));
  }
  return { opName: "xlsx.save", delta, changeCount: writeCells.length + clearedRefs.length, dropped };
}

/* -------------------------------- DOC / DOCX ------------------------------- */

/** Lấy danh sách đoạn văn (p / h1..h6) theo thứ tự trong <body>: {index|null, text}. */
export function parseDocBlocks(html) {
  const body = /<body[^>]*>([\s\S]*?)<\/body>/i.exec(html);
  const scope = body ? body[1] : html;
  const blocks = [];
  const blockRe = /<(p|h[1-6])\b([^>]*)>([\s\S]*?)<\/\1>/gi;
  let m;
  while ((m = blockRe.exec(scope))) {
    const idxAttr = attr(m[2], "data-vno-ooxml-index");
    blocks.push({ index: idxAttr != null ? Number(idxAttr) : null, text: elementText(m[3]) });
  }
  return blocks;
}

/** Lấy các bảng và chữ từng ô theo thứ tự: [[ [cellText,...], ... ], ...]. */
export function parseDocTables(html) {
  const tables = [];
  const tableRe = /<table\b[^>]*>([\s\S]*?)<\/table>/gi;
  let tm;
  while ((tm = tableRe.exec(html))) {
    const rows = [];
    const rowRe = /<tr\b[^>]*>([\s\S]*?)<\/tr>/gi;
    let rm;
    while ((rm = rowRe.exec(tm[1]))) {
      const cells = [];
      const cellRe = /<t[dh]\b[^>]*>([\s\S]*?)<\/t[dh]>/gi;
      let cm;
      while ((cm = cellRe.exec(rm[1]))) cells.push(elementText(cm[1]));
      rows.push(cells);
    }
    tables.push(rows);
  }
  return tables;
}

function buildDocxDelta(baseHtml, curHtml) {
  const base = parseDocBlocks(baseHtml);
  const cur = parseDocBlocks(curHtml);
  const paragraphs = [];
  const dropped = [];
  if (base.length !== cur.length) {
    dropped.push({
      kind: "docx.paragraphCount",
      detail: `Số đoạn văn thay đổi (${base.length} → ${cur.length}) — thêm/xóa đoạn chưa được hỗ trợ lưu; chỉ sửa chữ trong các đoạn sẵn có mới được lưu.`
    });
  } else {
    for (let i = 0; i < cur.length; i++) {
      if (cur[i].text === base[i].text) continue;
      const index = base[i].index != null ? base[i].index : i;
      paragraphs.push({ op: "setText", index, text: cur[i].text });
    }
  }
  // Bảng (view-model đặt sau thân bài). Chỉ xử lý khi số bảng/hàng/cột khớp.
  const cells = [];
  const baseTables = parseDocTables(baseHtml);
  const curTables = parseDocTables(curHtml);
  if (baseTables.length === curTables.length) {
    for (let t = 0; t < curTables.length; t++) {
      const bt = baseTables[t];
      const ct = curTables[t];
      if (bt.length !== ct.length) { dropped.push({ kind: "docx.tableShape", detail: `Bảng ${t + 1} đổi số hàng — chưa hỗ trợ lưu.` }); continue; }
      for (let r = 0; r < ct.length; r++) {
        if (bt[r].length !== ct[r].length) { dropped.push({ kind: "docx.tableShape", detail: `Bảng ${t + 1} hàng ${r + 1} đổi số cột — chưa hỗ trợ lưu.` }); continue; }
        for (let c = 0; c < ct[r].length; c++) {
          if (ct[r][c] !== bt[r][c]) cells.push({ table: t, row: r, column: c, text: ct[r][c] });
        }
      }
    }
  } else if (curTables.length) {
    dropped.push({ kind: "docx.tableCount", detail: "Số bảng thay đổi — chưa hỗ trợ lưu bảng." });
  }
  const delta = {};
  if (paragraphs.length) delta.paragraphs = paragraphs;
  if (cells.length) delta.cells = cells;
  return { opName: "docx.save", delta, changeCount: paragraphs.length + cells.length, dropped };
}

/* ------------------------------- SLIDE / PPTX ----------------------------- */

/** Lấy từng trang chiếu từ FODP: {title, body, notes} theo thứ tự (view-model: frame#1=tiêu đề, frame#2=nội dung). */
export function parseFodp(fodp) {
  const pages = [];
  const pageRe = /<draw:page\b([^>]*)>([\s\S]*?)<\/draw:page>/gi;
  let pm;
  while ((pm = pageRe.exec(fodp))) {
    const content = pm[2];
    const notesMatch = /<presentation:notes\b[^>]*>([\s\S]*?)<\/presentation:notes>/i.exec(content);
    const notes = notesMatch ? textBoxText(notesMatch[1]) : null;
    const beforeNotes = notesMatch ? content.slice(0, notesMatch.index) : content;
    const boxes = [];
    const boxRe = /<draw:text-box\b[^>]*>([\s\S]*?)<\/draw:text-box>/gi;
    let bm;
    while ((bm = boxRe.exec(beforeNotes))) boxes.push(textBoxText(bm[0]));
    pages.push({ title: boxes[0] ?? "", body: boxes[1] ?? "", notes });
  }
  return pages;
}

function textBoxText(xml) {
  const parts = [];
  const pRe = /<text:p\b[^>]*>([\s\S]*?)<\/text:p>|<text:p\b[^>]*\/>/gi;
  let m;
  while ((m = pRe.exec(xml))) parts.push(elementText(m[1] || ""));
  return parts.join("\n");
}

function buildPptxDelta(baseFodp, curFodp) {
  const base = parseFodp(baseFodp);
  const cur = parseFodp(curFodp);
  const slides = [];
  const dropped = [];
  if (base.length !== cur.length) {
    dropped.push({ kind: "pptx.slideCount", detail: `Số slide thay đổi (${base.length} → ${cur.length}) — thêm/xóa slide chưa được hỗ trợ lưu.` });
  }
  const n = Math.min(base.length, cur.length);
  for (let i = 0; i < n; i++) {
    if (cur[i].title !== base[i].title) slides.push({ op: "slide.setTitle", slide: i, text: cur[i].title });
    if ((cur[i].notes || "") !== (base[i].notes || "")) slides.push({ op: "slide.setNotes", slide: i, text: cur[i].notes || "" });
    if (cur[i].body !== base[i].body) {
      dropped.push({ kind: "pptx.bodyText", detail: `Chữ trong khung nội dung slide ${i + 1} đã sửa — chỉ tiêu đề và ghi chú được lưu; chữ khung nội dung chưa map được về từng shape.` });
    }
  }
  const delta = {};
  if (slides.length) delta.slides = slides;
  return { opName: "pptx.save", delta, changeCount: slides.length, dropped };
}

/* --------------------------------- public --------------------------------- */

const BUILDERS = { writer: buildDocxDelta, sheet: buildXlsxDelta, slides: buildPptxDelta };

/**
 * @param {"writer"|"sheet"|"slides"} appKind
 * @param {string} baselineContent nội dung view-model chụp lúc mở
 * @param {string} currentContent  chuỗi app xuất khi Lưu (HTML / FODS / FODP)
 * @returns {{opName:string, delta:object, changeCount:number, dropped:Array<{kind:string,detail:string}>}}
 */
export function buildSaveDelta(appKind, baselineContent, currentContent) {
  const builder = BUILDERS[appKind];
  if (!builder) return { opName: null, delta: {}, changeCount: 0, dropped: [{ kind: "appKind", detail: `Loại ứng dụng không hỗ trợ lưu: ${appKind}` }] };
  return builder(String(baselineContent ?? ""), String(currentContent ?? ""));
}
