// Do thoi gian JS cua cac thao tac cau truc tren grid that: xoa dong, chen dong, nhap cong thuc, Ctrl+Z.
import { launchApp } from "../../tests/live/cdp/session.mjs";
const [lad, file] = process.argv.slice(2);
const sleep = ms => new Promise(r => setTimeout(r, ms));
const session = await launchApp("sheet", { localAppData: lad, filePath: file, startTimeoutMilliseconds: 600000, readyTimeoutMilliseconds: 600000 });
const ev = (e, ms = 900000) => session.cdp.evaluate(e, { awaitPromise: true, timeoutMilliseconds: ms });
try {
  await session.cdp.waitFor(`(() => [...document.querySelectorAll('.vno-grid-cell')].some(c => c.getBoundingClientRect().width > 0 && /\\d/.test(c.textContent)))()`, { timeoutMilliseconds: 600000, intervalMilliseconds: 500 });
  await sleep(5000);
  const out = await ev(`(async () => {
    const g = window.__vnoAppInstance.grid; const res = { rowCount: g.rowCount, cols: g.cols.length, cells: g.cellsData.size, merges: (g.mergedRanges||g.merges||[]).length };
    const t = (name, fn) => { const s = performance.now(); let r; try { r = fn(); } catch (e) { r = 'ERR ' + e.message; } res[name] = Math.round(performance.now() - s); return r; };
    t('deleteRow8', () => g.deleteRow(8));
    t('undoDelete', () => g.undo && g.undo());
    t('insertRow8', () => g.insertRow && g.insertRow(8));
    t('undoInsert', () => g.undo && g.undo());
    t('recalcAll', () => g._recalculateAllFormulas());
    t('deleteCol3', () => g.deleteColumn(3));
    t('undoDeleteCol', () => g.undo && g.undo());
    const series = []; for (let i = 0; i < 40; i++) { const s = performance.now(); g.selectCell('B', 7 + (i % 5)); g.deleteRow(8 + (i % 4)); g.insertRow(8 + (i % 4)); g.setCellValue ? g.setCellValue('H' + (7 + i % 5), '=SUM(F6:F9)*' + i) : 0; series.push(Math.round(performance.now() - s)); }
    res.series = series;
    res.methods = ['setCellValue','setCell','commitCellEdit','_commitEdit','fillDown','autoFill'].filter(m => typeof g[m] === 'function');
    return JSON.stringify(res);
  })()`);
  console.log(out);
} finally { try { await session.close(); } catch {} }
