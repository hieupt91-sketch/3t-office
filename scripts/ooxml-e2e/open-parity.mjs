/**
 * So mô hình lưới khi mở cùng tệp bằng đường LibreOffice và bằng ooxml-engine (VNO_OOXML_ENGINE_OPEN=1).
 *   OOXML_ENGINE_PATH=... node scripts/ooxml-e2e/open-parity.mjs tep1.xlsx tep2.xlsx ...
 */
import path from "node:path";
import { differences, snapshot } from "./grid-model.mjs";
import { openFile, startApp } from "./harness.mjs";

/** Tệp lớn không chuyển hết một lần được (trang hết bộ nhớ), nên lấy từng khúc hàng. */
const ROWS_PER_SLICE = 10000;
const slice = (session, first, last) => session.page.evaluate(`(${snapshot})(${first}, ${last})`);

const sessions = [];
let failed = 0;
try {
  for (const flag of ["0", "1"]) sessions.push(await startApp({ log: false, env: { VNO_OOXML_ENGINE_OPEN: flag, VNO_VIEW_FIRST: "0" } }));
  for (const file of process.argv.slice(2)) {
    const results = [];
    for (const session of sessions) {
      const calls = await session.page.evaluate(() => window.__apiCalls.length);
      const opened = await openFile(session, path.resolve(file), Number(process.env.OPEN_TIMEOUT) || 170000);
      results.push({
        opened, model: await slice(session, 1, ROWS_PER_SLICE),
        engine: await session.page.evaluate(from => window.__apiCalls.slice(from).includes("sheet_engine_release"), calls),
      });
    }
    const [lo, engine] = results;
    if (!engine.engine) { console.log(`LO    ${path.basename(file)} (ngoài phạm vi engine) ${lo.opened.ms} ms`); continue; }
    const all = [...differences(lo.model, engine.model)];
    for (let first = ROWS_PER_SLICE + 1; first <= Math.max(lo.model.lastRow, engine.model.lastRow) && all.length < 5000; first += ROWS_PER_SLICE) {
      const [a, b] = await Promise.all(sessions.map(session => slice(session, first, first + ROWS_PER_SLICE - 1)));
      all.push(...differences(a.sheets, b.sheets, "/sheets"));
    }
    const groups = new Map();
    for (const item of all) {
      const key = item[0].replace(/\/cells\/[A-Z]+\d+/, "/cells/*").replace(/(rowHeights|colWidths)\/.*/, "$1");
      groups.set(key, [...(groups.get(key) || []), item]);
    }
    if (all.length) failed++;
    console.log(`${all.length ? "KHÁC " : "GIỐNG"} ${path.basename(file)} LibreOffice ${lo.opened.ms} ms, engine ${engine.opened.ms} ms, ${engine.model.cellCount} ô`);
    for (const [key, items] of groups) console.log(`       ${key} ×${items.length}: ${JSON.stringify(items[0]).slice(0, 260)}`);
  }
  for (const session of sessions) if (session.errors.length) { failed++; console.log("Lỗi trong trang:", session.errors); }
} finally {
  for (const session of sessions) await session.stop();
}
process.exit(failed ? 1 : 0);
