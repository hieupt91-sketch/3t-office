/**
 * Mở tệp XLSX ngẫu nhiên (make_random_xlsx.py), so từng ô trên màn hình với giá trị đã ghi vào tệp; sửa một ô, lưu, mở lại, so lần nữa.
 *
 *   node scripts/ooxml-e2e/open-fuzz.mjs <hạt giống đầu> <số tệp>
 *
 * Dùng VNO_OOXML_ENGINE / VNO_OOXML_ENGINE_OPEN / OOXML_ENGINE_PATH như ứng dụng. Mã thoát khác 0 khi có ô sai.
 */
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { openFile, startApp } from "./harness.mjs";

const [first = 1, count = 10] = process.argv.slice(2).map(Number);
const here = path.dirname(fileURLToPath(import.meta.url));
const dir = fs.mkdtempSync(path.join(os.tmpdir(), "vno-open-fuzz-"));

const readGrid = session => session.page.evaluate(() => {
  const grid = window.__vnoAppInstance.adapter.grid;
  return Object.fromEntries(grid.sheets.map(name => [name, Object.fromEntries(
    [...(name === grid.activeSheet ? grid.cellsData : grid.sheetsData[name])].filter(([, cell]) => cell.val !== "" && cell.val != null).map(([at, cell]) => [at, cell.val]))]));
});
const serial = text => {
  const match = /^(\d{1,4})[-/](\d{1,2})[-/](\d{1,4})/.exec(text);
  if (!match) return NaN;
  const [a, b, c] = match.slice(1).map(Number);
  return Math.round((a > 31 ? Date.UTC(a, b - 1, c) : Date.UTC(c, b - 1, a)) / 86400000) + 25569;
};
function equal(want, got) {
  if (typeof want === "number") {
    const value = typeof got === "number" ? got : serial(String(got));
    return Math.abs(value - want) <= 1e-9 * Math.max(1, Math.abs(want));
  }
  if (typeof want === "boolean") return got === want || String(got).toUpperCase() === String(want).toUpperCase();
  return got === want;
}
function differences(want, got) {
  const out = [];
  for (const [sheet, cells] of Object.entries(want)) {
    const actual = got[sheet];
    if (!actual) { out.push(`mất trang ${sheet}`); continue; }
    for (const at of new Set([...Object.keys(cells), ...Object.keys(actual)])) {
      if (!equal(cells[at], actual[at])) out.push(`${sheet}!${at}: tệp ${JSON.stringify(cells[at])?.slice(0, 40)}, màn hình ${JSON.stringify(actual[at])?.slice(0, 40)}`);
    }
  }
  return out;
}

const session = await startApp();
let bad = 0;
try {
  for (let seed = first; seed < first + count; seed++) {
    const file = path.join(dir, `${seed}.xlsx`), truth = path.join(dir, `${seed}.json`);
    execFileSync(process.env.PYTHON || "python3", [path.join(here, "make_random_xlsx.py"), String(seed), file, truth]);
    const want = JSON.parse(fs.readFileSync(truth, "utf8"));
    const report = (step, list) => { if (list.length) { bad++; console.log(`SAI  ${seed} ${step}: ${list.length} ô; ${list.slice(0, 4).join(" | ")}`); } return !list.length; };
    try {
      const opened = await openFile(session, file);
      let fine = report(`mở${opened.engine ? " (engine)" : ""}`, differences(want, await readGrid(session)));
      const sheet = Object.keys(want)[0];
      await session.page.evaluate(name => { const grid = window.__vnoAppInstance.adapter.grid; grid.switchSheet(name); grid.setCellValue("A", 60, "mới"); }, sheet);
      want[sheet].A60 = "mới";
      if (!await session.page.evaluate(() => window.__vnoAppInstance.adapter.save())) fine = report("lưu", ["lưu không được"]);
      await openFile(session, file);
      fine = report("lưu rồi mở lại", differences(want, await readGrid(session))) && fine;
      if (fine) for (const done of [file, truth]) fs.rmSync(done, { force: true });
    } catch (error) { report("lỗi", [String(error.message || error).slice(0, 300)]); }
  }
  if (session.errors.length) { bad++; console.log("lỗi trang:", session.errors.slice(0, 5)); }
} finally { await session.stop(); }
console.log(bad ? `Có sai lệch; tệp giữ ở ${dir}` : `${count}/${count} tệp đúng từng ô`);
process.exit(bad ? 1 : 0);
