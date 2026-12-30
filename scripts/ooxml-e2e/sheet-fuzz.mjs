/**
 * Sửa ngẫu nhiên (có hạt giống) rồi lưu cùng một chuỗi thao tác bằng hai đường: LibreOffice và ooxml-engine; mở lại hai
 * tệp bằng cùng một cách và so mô hình lưới. Chỗ nào hai tệp khác nhau thì tệp của engine phải đúng như màn hình trước khi lưu.
 * LOSS=1 in thêm những chỗ đường LibreOffice làm sai khác màn hình.
 *   OOXML_ENGINE_PATH=... node scripts/ooxml-e2e/sheet-fuzz.mjs <hạt giống đầu> <số lượt> tep1.xlsx [tep2.xlsx ...]
 */
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { differences, snapshot } from "./grid-model.mjs";
import { openFile, startApp } from "./harness.mjs";

const [first, count, ...files] = process.argv.slice(2);
const work = fs.mkdtempSync(path.join(os.tmpdir(), "vno-fuzz-"));

/** Chạy trong trang: vài thao tác ngẫu nhiên bằng đúng các hàm mà nút lệnh gọi. */
async function mutate(seed) {
  const { grid } = window.__vnoAppInstance.adapter;
  let state = seed * 2654435761 >>> 0;
  const random = n => { state = (state + 0x6D2B79F5) >>> 0; let t = Math.imul(state ^ state >>> 15, 1 | state); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) % n; };
  const pick = list => list[random(list.length)];
  const log = [];
  const columns = ["A", "B", "C", "D", "E", "G"];
  const area = () => { const c = random(5), r = 1 + random(45); return { start: { c: columns[c], r }, end: { c: columns[Math.min(5, c + random(2))], r: r + random(3) } }; };
  const at = range => { grid.selectedCoord = { ...range.start }; grid.selectionRange = range; };
  const actions = {
    value: range => grid.setCellValue(range.start.c, range.start.r, pick(["12", "3,5", "chữ", "'007", "", "15.000 ₫", "25%", "15/03/2026", "=B2*2", "=SUM(B1:B5)", "TRUE"])),
    bold: () => grid.toggleStyle("fontWeight", "bold", "normal"),
    italic: () => grid.toggleStyle("fontStyle", "italic", "normal"),
    border: () => grid.setStyle(pick(["borderBottom", "borderTop", "borderRight"]), pick(["1px solid #000000", "2px solid #ff0000", "none"])),
    color: () => grid.setStyle("color", pick(["#ff0000", "#0070c0", "#000000"])),
    fill: () => grid.setStyle("backgroundColor", pick(["#ffff00", "#92d050"])),
    size: () => grid.setStyle("fontSize", pick(["16px", "24px"])),
    font: () => grid.setStyle("fontFamily", pick(["Arial", "Times New Roman"])),
    align: () => grid.setStyle("textAlign", pick(["left", "center", "right"])),
    wrap: () => grid.setStyle("whiteSpace", "pre-wrap"),
    number: () => grid.applyNumberFormat(pick([{ category: "number", decimals: 2, useThousands: true }, { category: "percentage", decimals: 1 }, { category: "currency", decimals: 0, currencySymbol: "₫" }, { category: "date", dateFormat: "dd/mm/yyyy" }, { category: "text" }])),
    decimals: () => grid.adjustDecimalPlaces(pick([1, -1])),
    clearFormats: range => grid.clearFormats(range),
    clearAll: range => grid.clearAll(range),
    width: range => grid.setColumnWidths(40 + random(200), [range.start.c], true),
    height: range => grid.setRowHeights(20 + random(60), [range.start.r], true),
    merge: range => grid.mergeCells(pick(["mergeCells", "mergeCenter"]), range, { confirmDataLoss: false }),
    unmerge: range => grid.unmergeCells(range),
    undo: () => grid.undo(),
    redo: () => grid.redo(),
    sheet: () => grid.switchSheet(pick(grid.sheets.filter(name => (grid.sheetVisibilityBySheet?.[name] || "visible") === "visible"))),
  };
  for (let step = 2 + random(9); step > 0; step--) {
    const name = pick(Object.keys(actions)), range = area();
    if (name !== "sheet") at(range);
    log.push(`${name} ${range.start.c}${range.start.r}:${range.end.c}${range.end.r}`);
    await actions[name](range);
  }
  return log;
}

let failed = 0, byEngine = 0;
const reasons = new Map();
const sessions = [];
try {
  for (const flag of ["0", "1"]) sessions.push(await startApp({ env: { VNO_OOXML_ENGINE: flag, VNO_OOXML_ENGINE_OPEN: "0", VNO_VIEW_FIRST: "0" } }));
  for (let seed = Number(first); seed < Number(first) + Number(count); seed++) {
    const source = files[seed % files.length];
    const runs = [];
    for (const [index, session] of sessions.entries()) { // lần lượt: hai tiến trình LibreOffice cùng lúc tranh nhau hồ sơ
      const copy = path.join(work, `${seed}-${index}.xlsx`);
      fs.copyFileSync(source, copy);
      await openFile(session, copy);
      const log = await session.page.evaluate(`(${mutate})(${seed})`);
      // Lưu hai lần: lần sau dựa trên trạng thái mà lần đầu để lại.
      const saved = await session.page.evaluate(async () => {
        const { adapter } = window.__vnoAppInstance, from = window.__apiCalls.length;
        const ok = await adapter.save();
        const reason = adapter._engineSaveReason;
        adapter.grid.setCellValue("E", 47, "77");
        const again = await adapter.save();
        return { ok: ok && again, reason, engine: !window.__apiCalls.slice(from).includes("save_document_in_place") };
      });
      const screen = await session.page.evaluate(`(${snapshot})(1, 100000)`);
      const size = await session.page.evaluate(() => { const { grid } = window.__vnoAppInstance.adapter; return { row: grid.rowHeight, column: grid.defaultColWidth }; });
      await openFile(session, copy);
      runs.push({ log, saved, screen, size, model: await session.page.evaluate(`(${snapshot})(1, 100000)`) });
    }
    const [lo, engine] = runs;
    const read = (model, at) => at.split("/").slice(1).reduce((value, key) => value?.[key], model);
    const same = (a, b) => ![...differences({ a }, { a: b })].length;
    const blank = value => value === undefined || value === "" || value === "transparent" || (value && typeof value === "object" && !Object.keys(value).length);
    const all = [], loss = [];
    for (const item of differences(lo.model, engine.model)) {
      if (/\/origXf$/.test(item[0]) || item[0] === "/cellCount" || item[0] === "/lastRow") continue; // chỉ số nội bộ của tệp
      let wanted = read(engine.screen, item[0]);
      if (wanted === undefined) { // lưới không giữ mục của hàng, cột đúng bằng cỡ mặc định của nó
        if (/\/rowHeights\/\d+$/.test(item[0])) wanted = engine.size.row;
        if (/\/colWidths\/[A-Z]+$/.test(item[0])) wanted = engine.size.column;
      }
      // Lưới dùng số điểm ảnh nguyên; phông của ô trống có định dạng: màn hình không đặt, tệp ghi phông mặc định của sổ.
      const close = typeof item[2] === "number" && Math.abs(item[2] - wanted) < 0.05;
      const autoRow = /\/rowHeights\/\d+$/.test(item[0]) && (Math.abs(item[2] - wanted) <= 2 || Math.abs(item[2] - item[1]) <= 2); // hàng tự động: viền dày thêm 1, 2 điểm
      const plainFont = wanted === undefined && /\/font(Family|Size)$/.test(item[0]);
      // Ô trống có định dạng: đường mở không dựng lại định dạng số của nó, nên chỉ cần tệp còn giữ đúng chỉ số định dạng.
      const keptEmpty = item[1] == null && item[2]?.origXf !== undefined && item[2].origXf === wanted?.origXf;
      const plainEmpty = item[2] === undefined && blank(wanted?.val) && !wanted?.formula && (wanted?.origXf === 0 || Object.keys(wanted || {}).every(key => ["val", "formula", "origXf"].includes(key)));
      // Tệp ghi viền theo ba cỡ mảnh, vừa, dày; mở lại mỗi cỡ thành một số điểm ảnh cố định.
      const line = value => { const match = /^([\d.]+)px (.*)$/.exec(value || ""); return match && `${Number(match[1]) >= 3 ? 3 : Number(match[1]) >= 2 ? 2 : 1} ${match[2]}`; };
      const sameLine = /\/border\w+$/.test(item[0]) && line(item[2]) && line(item[2]) === line(wanted);
      (autoRow || keptEmpty || plainEmpty || sameLine || close || plainFont || same(item[2], wanted) || (blank(item[2]) && blank(wanted)) ? loss : all).push([...item, wanted]);
    }
    if (process.env.LOSS && loss.length) console.log(`LibreOffice lệch màn hình, hạt giống ${seed}: ${loss.length} chỗ: ${[...new Map(loss.map(item => [item[0].replace(/.*\/(cells|layout)\/[A-Z]*\d*/, "$1").replace(/\d+$/, "*"), item])).values()].slice(0, 6).map(item => JSON.stringify(item).slice(0, 180)).join("\n       ")}`);
    if (engine.saved.engine) byEngine++;
    else reasons.set(engine.saved.reason, (reasons.get(engine.saved.reason) || 0) + 1);
    if (!all.length && lo.saved.ok && engine.saved.ok) continue;
    failed++;
    console.log(`KHÁC  hạt giống ${seed} ${path.basename(source)} [${engine.saved.engine ? "engine" : `LibreOffice: ${engine.saved.reason}`}] ${engine.log.join("; ")}`);
    for (const item of all.slice(0, 6)) console.log(`       [chỗ, LibreOffice, engine, màn hình] ${JSON.stringify(item).slice(0, 300)}`);
  }
  for (const session of sessions) if (session.errors.length) { failed++; console.log("Lỗi trong trang:", session.errors); }
} finally {
  for (const session of sessions) await session.stop();
  if (!failed) fs.rmSync(work, { recursive: true, force: true });
}
console.log(`${Number(count) - failed}/${count} lượt giống nhau; ${byEngine} lượt lưu hoàn toàn qua engine; về LibreOffice: ${JSON.stringify(Object.fromEntries(reasons))}`);
process.exit(failed ? 1 : 0);
