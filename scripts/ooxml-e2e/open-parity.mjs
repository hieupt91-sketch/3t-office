/**
 * So mô hình lưới khi mở cùng tệp bằng đường LibreOffice và bằng ooxml-engine (VNO_OOXML_ENGINE_OPEN=1).
 *   OOXML_ENGINE_PATH=... node scripts/ooxml-e2e/open-parity.mjs tep1.xlsx tep2.xlsx ...
 */
import path from "node:path";
import { openFile, startApp } from "./harness.mjs";

/** Chạy trong trang: rút phần của mô hình mà người dùng thấy hoặc phép lưu dùng tới. */
function snapshot(firstRow, lastRow) {
  const { grid } = window.__vnoAppInstance.adapter;
  const plain = map => map instanceof Map ? Object.fromEntries(map) : map instanceof Set ? [...map].sort((a, b) => a - b) : map;
  const drop = new Set(["odf", "styleHashAtImport", "excelCodeInferred"]);
  const clean = value => {
    if (!value || typeof value !== "object") return value;
    if (Array.isArray(value)) return value.map(clean);
    return Object.fromEntries(Object.keys(value).filter(key => !drop.has(key) && value[key] !== undefined && value[key] !== "").sort()
      .map(key => [key, clean(value[key])]));
  };
  // Hai đường ghi cùng một mặc định theo hai kiểu: một bên ghi rõ "none"/"normal", một bên bỏ trống.
  const defaults = { locked: true, formulaHidden: false, whiteSpace: "nowrap", verticalAlignment: "bottom", verticalAlign: "bottom", fontStyle: "normal", fontWeight: "normal" };
  const styleOf = style => Object.fromEntries(Object.entries(clean(style || {})).filter(([key, value]) =>
    !(defaults[key] === value || (key.startsWith("border") && value === "none")
      || (key === "numberFormat" && (value.category === "general" || value.excelCode === "0;0;0;@")))));
  const sheets = {};
  for (const name of grid.sheets) {
    const cells = {};
    for (const [ref, item] of grid.sheetsData[name]) {
      const row = Number(ref.replace(/^[A-Z]+/, ""));
      if (row < firstRow || row > lastRow) continue;
      cells[ref] = { val: item.val ?? "", formula: item.formula || "", ...styleOf(item.style) };
    }
    const state = grid.sheetStates?.[name] || {};
    sheets[name] = {
      cells,
      layout: {
        merges: (grid.mergedRangesBySheet[name] || []).map(m => `${m.start.c}${m.start.r}:${m.end.c}${m.end.r}`).sort(),
        rowHeights: plain(grid.rowHeightsBySheet[name]), colWidths: plain(grid.colWidthsBySheet[name]),
        hiddenRows: plain(grid.userHiddenRowsBySheet[name]), hiddenCols: plain(grid.userHiddenColsBySheet[name]),
        frozen: [state.frozenRows || 0, state.frozenCols || 0], filter: state.filterRange || "",
        pageSetup: grid.pageSetupBySheet?.[name], printArea: grid.printAreaBySheet?.[name] || "",
        rules: grid.conditionalFormattingBySheet?.[name] || [], validations: grid.dataValidationsBySheet?.[name] || [],
        tables: grid.tablesBySheet?.[name] || [], scenarios: grid.scenariosBySheet?.[name] || [], breaks: grid.pageBreaksBySheet?.[name],
        outline: grid.outlineGroupsBySheet?.[name] || [], tabColor: String(state.tabColor || "").toLowerCase(),
        split: [state.splitRow || 0, state.splitCol || 0], comments: grid.commentsBySheet?.[name] || {}, visibility: grid.sheetVisibilityBySheet?.[name] || "visible",
      },
    };
  }
  return { sheets, active: grid.activeSheet, themeId: grid.workbookThemeExplicit ? grid.workbookTheme : "",
    calc: [grid.calculationMode, grid.iterativeCalculation, grid.maxIterations, grid.precisionAsDisplayed, grid.date1904], cellCount: Object.values(grid.sheetsData).reduce((sum, map) => sum + map.size, 0),
    lastRow: Math.max(1, ...grid.sheets.map(name => { let last = 1; for (const ref of grid.sheetsData[name].keys()) last = Math.max(last, Number(ref.replace(/^[A-Z]+/, ""))); return last; })), names: (grid.namedRangesWorkbook || []).map(item => item.name).sort() };
}

function* differences(a, b, at = "") {
  if (a && b && typeof a === "object" && typeof b === "object") {
    for (const key of new Set([...Object.keys(a), ...Object.keys(b)])) yield* differences(a[key], b[key], `${at}/${key}`);
  } else if (JSON.stringify(a) !== JSON.stringify(b)
    && !(typeof a === "number" && typeof b === "number" && Math.abs(a - b) <= Math.max(1e-9 * Math.abs(a), 1e-12))) {
    yield [at, a, b];
  }
}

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
