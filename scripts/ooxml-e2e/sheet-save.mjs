/**
 * Kiểm đầu-cuối việc lưu XLSX qua ooxml-engine trong ứng dụng thật (VNO_OOXML_ENGINE=1).
 *   python3 scripts/ooxml-e2e/make_fixtures.py /tmp/e2e
 *   OOXML_ENGINE_PATH=... node scripts/ooxml-e2e/sheet-save.mjs /tmp/e2e
 */
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { openFile, startApp } from "./harness.mjs";

const here = path.dirname(fileURLToPath(import.meta.url));
const dir = path.resolve(process.argv[2] || "/tmp/e2e");
const D = "Dữ liệu";

/** edit chạy trong trang; engine: phải đi qua engine hay không; expect: ô được phép đổi (chỉ khi qua engine). */
const cases = [
  { name: "sửa số, chữ, công thức", edit: g => {
    g.setCellValue("B", 2, "1.234,5"); g.setCellValue("A", 45, "  Xin chào \"3T\" & <b>"); g.setCellValue("E", 45, "=SUM(B1:B3)*2");
  }, engine: true, expect: {
    [`${D}!B2`]: { v: 1234.5 }, [`${D}!C2`]: { f: "B2*2", v: 2469 }, [`${D}!A45`]: { v: "  Xin chào \"3T\" & <b>" },
    [`${D}!E45`]: { f: "SUM(B1:B3)*2", v: 2549 }, [`${D}!F1`]: { v: 9414.5 }, [`${D}!F4`]: {}, "Tổng hợp!A1": { v: 9415.5 } } },
  { name: "kết quả công thức đổi sang chữ và lỗi", edit: g => { g.setCellValue("B", 1, "11"); g.setCellValue("B", 40, "0"); },
    engine: true, expect: { [`${D}!B1`]: { v: 11 }, [`${D}!C1`]: { v: 22 }, [`${D}!B40`]: { v: 0 }, [`${D}!C40`]: { v: 0 },
      [`${D}!F1`]: { v: 7801 }, [`${D}!F2`]: { v: "ít" }, [`${D}!F3`]: { v: 1 }, [`${D}!F4`]: {}, "Tổng hợp!A1": { v: 7802 } } },
  { name: "hàm mới có tiền tố _xlfn", edit: g => g.setCellValue("E", 46, "=STDEV.S(B1:B3)"), engine: true,
    expect: { [`${D}!E46`]: { f: "_xlfn.STDEV.S(B1:B3)", v: 10 } } },
  { name: "chữ giống số giữ là chữ", edit: g => g.setCellValue("A", 46, "'00123"), engine: true, expect: { [`${D}!A46`]: { v: "00123" } } },
  { name: "xóa nội dung giữ định dạng", edit: g => { g.setCellValue("A", 3, ""); g.setCellValue("D", 5, ""); }, engine: true,
    expect: { [`${D}!A3`]: { v: null }, [`${D}!D5`]: { v: null } } },
  { name: "sửa rồi hoàn tác thì không đổi ô nào", edit: g => { g.setCellValue("B", 2, "5"); g.undo(); g.setCellValue("A", 47, "x"); }, engine: true,
    expect: { [`${D}!A47`]: { v: "x" } } },
  { name: "sửa ở sheet khác", edit: g => { g.switchSheet("Tổng hợp"); g.setCellValue("A", 2, "đã sửa"); }, engine: true,
    expect: { "Tổng hợp!A2": { v: "đã sửa" }, "@active": "Tổng hợp" } },
  { name: "thay công thức bằng số", edit: g => g.setCellValue("C", 4, "7"), engine: true, expect: { [`${D}!C4`]: { f: "", v: 7 } } },
  { name: "chèn hàng", edit: g => g.insertRow(5), engine: false },
  { name: "chèn hàng rồi hoàn tác", edit: g => { g.insertRow(5); g.undo(); g.setCellValue("A", 47, "x"); }, engine: false },
  { name: "in đậm", edit: g => { g.selectCell("B", 2); g.applyStyle ? g.applyStyle({ fontWeight: "bold" }) : (g.cellsData.get("B2").style.fontWeight = "bold"); }, engine: true,
    expect: { [`${D}!B2`]: { fmt: { bold: true } } } },
  { name: "đổi màu, cỡ chữ, nền và sửa cả nội dung", edit: g => {
    Object.assign(g.cellsData.get("A3").style, { color: "#ff0000", fontSize: "20px" });
    g.setCellValue("A", 47, "mới"); g.cellsData.get("A47").style = { ...g.cellsData.get("A47").style, backgroundColor: "#ffff00" };
  }, engine: true, expect: { [`${D}!A3`]: { fmt: { color: { rgb: "FFFF0000" }, size: 15 } }, [`${D}!A47`]: { v: "mới", fmt: { fill: "FFFFFF00" } } } },
  { name: "đổi định dạng hai lần, lưu hai lần", edit: g => { g.cellsData.get("B2").style.fontWeight = "bold"; },
    again: g => { g.cellsData.get("B2").style.fontStyle = "italic"; g.cellsData.get("B3").style.fontWeight = "bold"; }, engine: true,
    expect: { [`${D}!B2`]: { fmt: { bold: true, italic: true } }, [`${D}!B3`]: { fmt: { bold: true } } } },
  { name: "đổi định dạng, lưu, hoàn tác, lưu", edit: g => { g.selectCell("B", 2); g.toggleStyle ? g.toggleStyle("fontWeight", "bold", "normal") : g.applyStyle({ fontWeight: "bold" }); },
    again: g => { g.undo(); }, engine: true, expect: { [`${D}!B2`]: { fmt: { bold: false } } } },
  { name: "gộp ô", edit: g => { g.setCellValue("A", 50, "gộp"); g.mergeCells("mergeCells", { start: { c: "A", r: 50 }, end: { c: "B", r: 51 } }, { confirmDataLoss: false }); },
    engine: true, expect: { [`${D}!A50`]: { v: "gộp" }, "@merges": { [D]: ["A50:B51"] } } },
  { name: "gộp ô có dữ liệu, lưu, bỏ gộp, lưu", edit: g => g.mergeCells("mergeCells", { start: { c: "A", r: 1 }, end: { c: "B", r: 1 } }, { confirmDataLoss: false }),
    again: g => { g.unmergeCells({ start: { c: "A", r: 1 }, end: { c: "B", r: 1 } }); g.setCellValue("B", 1, "8"); }, engine: true,
    expect: { [`${D}!B1`]: { v: 8, fmt: {} }, [`${D}!C1`]: {}, [`${D}!F1`]: {}, [`${D}!F2`]: {}, [`${D}!F3`]: {}, [`${D}!F4`]: {}, "Tổng hợp!A1": {}, "@merges": { [D]: [] } } },
  { name: "đổi chiều cao hàng", edit: g => g.setRowHeights(44, [2, 60], false), engine: true, expect: { "@rows": { [`${D}!2`]: 33, [`${D}!60`]: 33 } } },
  { name: "đổi rộng cột", edit: g => { g.setColumnWidths(222, ["B"], false); g.setCellValue("A", 47, "x"); }, engine: true,
    expect: { [`${D}!A47`]: { v: "x" }, "@widths": { [`${D}!2`]: 222 / 7 } } },
  { name: "chỉ đổi rộng cột", edit: g => g.setColumnWidths(100, ["A", "D"], false), engine: true,
    expect: { "@widths": { [`${D}!1`]: 100 / 7, [`${D}!4`]: 100 / 7 } } },
  { name: "đổi tên sheet", edit: g => g.renameSheet("Tổng hợp", "Khác"), engine: false },
  { name: "nhập tiền (đổi định dạng số)", edit: g => g.setCellValue("A", 48, "15.000 ₫"), engine: true,
    expect: { [`${D}!A48`]: { v: 15000, fmt: { code: "#,##0 [$₫];-#,##0 [$₫];#,##0 [$₫];@" } } } },
  { name: "công thức mảng ở sheet: ô phụ thuộc", file: "array.xlsx", edit: g => g.setCellValue("A", 1, "5"), engine: false },
  { name: "ghi chú", edit: g => { g.commentsBySheet[g.activeSheet].A1 = { text: "ghi chú", author: "a" }; g.setCellValue("A", 47, "x"); }, engine: false },
  { name: "sửa trong lúc đang lưu không bị mất", edit: g => g.setCellValue("A", 47, "một"), during: g => g.setCellValue("A", 48, "hai"), engine: true,
    expect: { [`${D}!A47`]: { v: "một" }, [`${D}!A48`]: { v: "hai" } } },
];

const session = await startApp({ ...(process.env.PORT ? { port: Number(process.env.PORT) } : {}), log: Boolean(process.env.LOG), env: { VNO_OOXML_ENGINE: "1" } });
let failed = 0;
try {
  for (const [index, item] of cases.entries()) {
    const source = path.join(dir, item.file || "base.xlsx");
    const work = path.join(dir, `case-${index}.xlsx`);
    fs.copyFileSync(source, work);
    const opened = await openFile(session, work);
    const result = await session.page.evaluate(async ([edit, during, again]) => {
      const adapter = window.__vnoAppInstance.adapter;
      const baseline = Boolean(adapter._engineSaveBaseline);
      (0, eval)(`(${edit})`)(adapter.grid);
      const count = () => window.__apiCalls.filter(name => name === "save_document_in_place").length;
      const before = count();
      const started = performance.now();
      const pending = adapter.save();
      if (during) (0, eval)(`(${during})`)(adapter.grid);
      let saved = await pending;
      if (again) { (0, eval)(`(${again})`)(adapter.grid); saved = saved && await adapter.save(); }
      const ms = Math.round(performance.now() - started);
      if (during) saved = saved && await adapter.save();
      return { baseline, saved, ms, engine: count() === before, reason: adapter._engineSaveReason };
    }, [String(item.edit), item.during ? String(item.during) : null, item.again ? String(item.again) : null]);
    const problems = [];
    if (!opened.ok || !result.saved || !result.baseline) problems.push(`mở/lưu không thành: ${JSON.stringify({ opened, result })}`);
    if (result.engine !== item.engine) problems.push(`đi ${result.engine ? "engine" : "LibreOffice"} (${result.reason}), chờ ngược lại`);
    if (item.engine && result.engine) {
      try {
        execFileSync(process.env.PYTHON || "python3", [path.join(here, "compare_saved.py"), source, work, JSON.stringify(item.expect)], { encoding: "utf8" });
      } catch (error) {
        problems.push(error.stdout || String(error));
      }
    }
    if (problems.length) failed++;
    console.log(`${problems.length ? "FAIL" : "PASS"}  ${item.name} [${result.engine ? "engine" : `LibreOffice: ${result.reason}`}, ${result.ms} ms]`);
    for (const problem of problems) console.log("      ", problem.trim());
  }
  if (session.errors.length) { failed++; console.log("Lỗi trong trang:", session.errors); }
} finally {
  await session.stop();
}
console.log(`${cases.length - Math.min(failed, cases.length)}/${cases.length} đạt`);
process.exit(failed ? 1 : 0);
