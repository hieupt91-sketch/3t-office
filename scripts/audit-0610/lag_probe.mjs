// Do do tre thao tac sua o tren ban cai dat that: click o, go 2 ky tu, Enter, mui ten, cuon. In long tasks.
// Chay: VNO_APP_ROOT=<thu muc app> VNO_PYTHON=<python> node --experimental-websocket lag_probe.mjs <LOCALAPPDATA> <tep.xlsx>
import { launchApp } from "../../tests/live/cdp/session.mjs";
import { mouseClick, press } from "../../tests/live/cdp/actions.mjs";
const [lad, file] = process.argv.slice(2);
const sleep = ms => new Promise(r => setTimeout(r, ms));
const t0 = Date.now();
const session = await launchApp("sheet", { localAppData: lad, filePath: file, startTimeoutMilliseconds: 600000, readyTimeoutMilliseconds: 600000 });
const ev = (e, ms = 900000) => session.cdp.evaluate(e, { awaitPromise: true, timeoutMilliseconds: ms });
const rec = {};
const time = async (name, fn) => { const t = Date.now(); await fn(); rec[name] = Date.now() - t; };
try {
  await session.cdp.waitFor(`(() => { const g=window.__vnoAppInstance?.grid; return Boolean(g && g.sheets && g.sheets.length && document.querySelector('.vno-grid-cell')); })()`, { timeoutMilliseconds: 900000, intervalMilliseconds: 500 });
  rec.readyAfterMs = Date.now() - t0;
  await session.cdp.waitFor(`(() => [...document.querySelectorAll('.vno-grid-cell')].some(c => c.getBoundingClientRect().width > 0 && /\\d/.test(c.textContent)))()`, { timeoutMilliseconds: 300000, intervalMilliseconds: 500 });
  const tq = Date.now();
  try { await session.cdp.waitFor(`(() => { const q = window.__vnoSheetQuickViewController; return !q || !q.active; })()`, { timeoutMilliseconds: 900000, intervalMilliseconds: 1000 }); } catch {}
  rec.fullLoadAfterQuickMs = Date.now() - tq;
  await sleep(3000);
  const info = JSON.parse(await ev(`JSON.stringify((() => { const g=window.__vnoAppInstance.grid; const m=g.sheetsData[g.activeSheet]; return { sheet:g.activeSheet, cells:m?m.size:0, formulas:m?[...m.values()].filter(x=>x&&x.formula).length:0, sheets:g.sheets.length }; })())`));
  const point = JSON.parse(await ev(`JSON.stringify((() => { const cells=[...document.querySelectorAll('.vno-grid-cell')].filter(c=>c.getBoundingClientRect().width>0 && c.textContent.trim()!=='' ); const c=cells[Math.floor(cells.length/2)]; const r=c.getBoundingClientRect(); return { x:r.x+r.width/2, y:r.y+r.height/2, coord:c.dataset.coord }; })())`));
  await ev(`window.__lt=[]; try { new PerformanceObserver(l => { for (const e of l.getEntries()) window.__lt.push([Math.round(e.startTime), Math.round(e.duration)]); }).observe({ entryTypes: ['longtask'] }); } catch (e) {} 0`);
  await time("click", () => mouseClick(session.cdp, point.x, point.y));
  await time("key1", () => press(session.cdp, "1", {}, 20));
  await time("key2", () => press(session.cdp, "2", {}, 20));
  await time("Enter", () => press(session.cdp, "Enter", {}, 20));
  const typed = "=SUM(F6:F9)*2"; for (let i = 0; i < typed.length; i++) { const ch = typed[i]; await time("f" + i + ch, () => press(session.cdp, ch, ch === "(" || ch === "*" || ch === "=" || ch === ")" || ch === ":" ? { shift: true } : {}, 20)); }
  await time("EnterFormula", () => press(session.cdp, "Enter", {}, 20));
  await time("ArrowDown", () => press(session.cdp, "ArrowDown", {}, 20));
  await time("ArrowRight", () => press(session.cdp, "ArrowRight", {}, 20));
  await time("CtrlZ", () => press(session.cdp, "z", { ctrl: true }, 20));
  if (process.env.LAG_SAVE) { const ts = Date.now(); await press(session.cdp, "s", { ctrl: true }, 20); try { await session.cdp.waitFor(`!document.querySelector(".vno-saving, [data-saving=true]")`, { timeoutMilliseconds: 120000, intervalMilliseconds: 100 }); } catch {} await sleep(500); rec.saveCtrlS = Date.now() - ts; }
  await sleep(2000);
  const lt = JSON.parse(await ev(`JSON.stringify(window.__lt)`));
  console.log(JSON.stringify({ file, info, point, rec, longTasks: lt.length, longTasksMs: lt.reduce((a, b) => a + b[1], 0), worst: lt.map(x => x[1]).sort((a, b) => b - a).slice(0, 6) }));
} finally { try { await session.close(); } catch {} }
