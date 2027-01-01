/**
 * Sửa cấu trúc ngẫu nhiên (chèn, xóa hàng cột, sắp xếp, đổi tên, thêm, chép, dời trang...) rồi lưu hai lần, mở lại và so
 * với màn hình trước khi lưu. Dùng đường lưu theo VNO_OOXML_ENGINE (mặc định 0: LibreOffice).
 *   node scripts/ooxml-e2e/sheet-structure-fuzz.mjs <hạt giống đầu> <số lượt> tep1.xlsx [tep2.xlsx ...]
 */
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { differences, snapshot } from "./grid-model.mjs";
import { openFile, startApp } from "./harness.mjs";

const [first, count, ...files] = process.argv.slice(2);
const work = fs.mkdtempSync(path.join(os.tmpdir(), "vno-structure-"));

/** Chạy trong trang: thao tác bằng đúng các hàm mà nút lệnh gọi. */
async function mutate(seed) {
  const { grid } = window.__vnoAppInstance.adapter;
  let state = seed * 2654435761 >>> 0;
  const random = n => { state = (state + 0x6D2B79F5) >>> 0; let t = Math.imul(state ^ state >>> 15, 1 | state); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) % n; };
  const pick = list => list[random(list.length)];
  const column = () => pick(["A", "B", "C", "D", "E"]), row = () => 1 + random(30);
  const visible = () => grid.sheets.filter(name => (grid.sheetVisibilityBySheet?.[name] || "visible") === "visible");
  const log = [];
  const actions = {
    insertRow: () => { const r = row(); grid.insertRow(r); return r; },
    deleteRow: () => { const r = row(); grid.deleteRow(r); return r; },
    insertColumn: () => { const c = column(); grid.insertColumn(c); return c; },
    deleteColumn: () => { const c = column(); grid.deleteColumn(c); return c; },
    renameSheet: () => { const name = pick(visible()), next = `Trang ${random(100)} & "mới"`; grid.renameSheet(name, next); return `${name} → ${next}`; },
    addSheet: () => grid.addSheet(`Thêm ${random(1000)}`),
    copySheet: () => { const name = pick(visible()); grid.copySheet(name); return name; },
    moveSheet: () => { const name = pick(visible()), before = pick(visible()); grid.moveSheet(name, before); return `${name} trước ${before}`; },
    switchSheet: () => { const name = pick(visible()); grid.switchSheet(name); return name; },
    hideRows: () => { const r = row(); grid.hideRows([r]); return r; },
    hideColumns: () => { const c = column(); grid.hideColumns([c]); return c; },
    value: () => { const c = column(), r = row(), v = pick(["12", "=SUM(A1:A9)", "chữ", ""]); grid.setCellValue(c, r, v); return `${c}${r}=${v}`; },
    unhideRows: () => { const rows = [...(grid.userHiddenRowsBySheet[grid.activeSheet] || [])]; if (rows.length) grid.unhideRows([pick(rows)]); return rows.length; },
    groupRows: () => { const r = row(); grid.groupRows(r, r + 3); return r; },
    chart: () => { const r = row(); grid.insertChart("bar", { start: { c: "A", r }, end: { c: "C", r: r + 4 } }); return r; },
    name: () => { const r = row(); grid.saveNamedRange({ name: `Ten${r}`, ref: `B${r}:C${r + 3}` }); return r; },
    printArea: () => { grid.setPrintArea?.({ start: { c: "A", r: 1 }, end: { c: "D", r: 20 } }); },
    undo: () => grid.undo(),
  };
  for (let step = 2 + random(5); step > 0; step--) {
    const name = pick(Object.keys(actions));
    log.push(`${name} ${await actions[name]() ?? ""}`);
  }
  return log;
}

let failed = 0;
const session = await startApp({ env: { VNO_OOXML_ENGINE: process.env.VNO_OOXML_ENGINE || "0", VNO_OOXML_ENGINE_OPEN: "0", VNO_VIEW_FIRST: "0" } });
try {
  for (let seed = Number(first); seed < Number(first) + Number(count); seed++) {
    const source = files[seed % files.length], copy = path.join(work, `${seed}.xlsx`);
    fs.copyFileSync(source, copy);
    await openFile(session, copy);
    const log = await session.page.evaluate(`(${mutate})(${seed})`);
    const ok = await session.page.evaluate(async () => {
      const { adapter } = window.__vnoAppInstance;
      const once = await adapter.save();
      adapter.grid.setCellValue("G", 40, "77");
      return once && await adapter.save();
    });
    const screen = await session.page.evaluate(`(${snapshot})(1, 100000)`);
    const size = await session.page.evaluate(() => { const { grid } = window.__vnoAppInstance.adapter; return { row: grid.rowHeight, column: grid.defaultColWidth }; });
    await openFile(session, copy);
    const model = await session.page.evaluate(`(${snapshot})(1, 100000)`);
    const blank = value => value === undefined || value === "" || value === null || (typeof value === "object" && !Object.keys(value).length);
    const plainCell = cell => cell && blank(cell.val) && !cell.formula;
    const found = [];
    const rule = text => typeof text === "string" ? (text.replace(/ dxfId="\d+"/, "").match(/[\w:]+="[^"]*"|<[^>\s]+|[^<>\s]+/g) || []).sort().join(" ") : text;
    for (let [at, wanted, got] of differences(screen, model)) {
      // Khác cách ghi, không khác nội dung: màu chữ mặc định, mã số quy tắc, thứ tự thuộc tính, cỡ hàng cột mặc định.
      if (/\/color$/.test(at) && (wanted ?? "#000000") === (got ?? "#000000")) continue;
      if (/\/(validations|rules|tables|outline)\/\d+\/(id|priority|native(Sig|Group|Dxf|Ref))$/.test(at) || /\/outline\/\d+\/collapsed$/.test(at)) continue;
      if (/nativeRule$/.test(at) && rule(wanted) === rule(got)) continue;
      if (/\/(rowHeights|colWidths)\//.test(at) && (wanted == null || got == null)) continue;
      if (/\/origXf$|^\/cellCount$|^\/lastRow$|\/font(Family|Size)$/.test(at) || (blank(wanted) && blank(got))) continue;
      if (/\/(rowHeights|colWidths)\//.test(at)) {
        const base = /rowHeights/.test(at) ? size.row : size.column;
        if (Math.abs((wanted ?? base) - (got ?? base)) <= 2) continue;
      }
      if (/\/cells\/[A-Z]+\d+$/.test(at) && (wanted === undefined ? plainCell(got) : got === undefined && plainCell(wanted))) continue; // ô trống chỉ có định dạng
      found.push([at, wanted, got]);
    }
    if (ok && !found.length) continue;
    failed++;
    console.log(`KHÁC  hạt giống ${seed} ${path.basename(source)}${ok ? "" : " LƯU HỎNG"} | ${log.join("; ")}`);
    const groups = new Map();
    for (const item of found) {
      const key = item[0].replace(/\/sheets\/[^/]*/, "").replace(/(cells|colWidths|rowHeights)\/[A-Z]*\d*/, "$1");
      groups.set(key, [...(groups.get(key) || []), item]);
    }
    for (const [key, items] of [...groups].slice(0, 8)) console.log(`       ${key} ×${items.length} [chỗ, màn hình, mở lại] ${JSON.stringify(items[0]).slice(0, 260)}`);
  }
  if (session.errors.length) { failed++; console.log("Lỗi trong trang:", session.errors); }
} finally {
  await session.stop();
  if (!failed) fs.rmSync(work, { recursive: true, force: true }); else console.log(`Tệp giữ ở ${work}`);
}
console.log(`${Number(count) - failed}/${count} lượt khớp màn hình`);
process.exit(failed ? 1 : 0);
