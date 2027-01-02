// Do thao tac chuot that: chon tieu de dong -> chuot phai -> Xoa; keo tay nam dien cong thuc.
import { launchApp } from "../../tests/live/cdp/session.mjs";
import { mouseClick, mouseRightClick, mouseDrag } from "../../tests/live/cdp/actions.mjs";
const [lad, file] = process.argv.slice(2);
const sleep = ms => new Promise(r => setTimeout(r, ms));
const session = await launchApp("sheet", { localAppData: lad, filePath: file, startTimeoutMilliseconds: 600000, readyTimeoutMilliseconds: 600000 });
const ev = (e, ms = 900000) => session.cdp.evaluate(e, { awaitPromise: true, timeoutMilliseconds: ms });
const out = {};
try {
  await session.cdp.waitFor(`(() => [...document.querySelectorAll('.vno-grid-cell')].some(c => c.getBoundingClientRect().width > 0 && /\\d/.test(c.textContent)))()`, { timeoutMilliseconds: 600000, intervalMilliseconds: 500 });
  await sleep(5000);
  await ev(`window.__lt=[]; try { new PerformanceObserver(l => { for (const e of l.getEntries()) window.__lt.push([Math.round(e.startTime), Math.round(e.duration)]); }).observe({ entryTypes: ['longtask'] }); } catch (e) {} 0`);
  const rh = JSON.parse(await ev(`JSON.stringify((() => { const h=[...document.querySelectorAll('.vno-row-header')].filter(x=>x.getBoundingClientRect().width>0); const e=h.find(x=>x.textContent.trim()==='8')||h[7]; const r=e.getBoundingClientRect(); return { x:r.x+r.width/2, y:r.y+r.height/2, text:e.textContent.trim(), n:h.length }; })())`));
  out.rowHeader = rh;
  let t = Date.now(); await mouseClick(session.cdp, rh.x, rh.y); out.clickRowHeader = Date.now() - t;
  const rc0 = await ev(`window.__vnoAppInstance.grid.rowCount`);
  t = Date.now(); await mouseRightClick(session.cdp, rh.x, rh.y); await sleep(50); out.rightClick = Date.now() - t;
  const menu = JSON.parse(await ev(`JSON.stringify([...document.querySelectorAll('body *')].filter(e=>e.children.length===0 && e.getBoundingClientRect().width>0 && /^(Xóa|Xoá|Chèn|Dán|Sao chép|Cắt|Delete|Insert)/i.test(e.textContent.trim())).map(e=>({t:e.textContent.trim(), x:Math.round(e.getBoundingClientRect().x+e.getBoundingClientRect().width/2), y:Math.round(e.getBoundingClientRect().y+e.getBoundingClientRect().height/2)})).filter(e=>e.t))`));
  out.menu = menu.map(m => m.t).slice(0, 25);
  const del = menu.find(m => /^(Xóa|Xoá)( dòng| hàng)?$/i.test(m.t)) || menu.find(m => /^Xo[áa]/i.test(m.t));
  if (del) {
    t = Date.now(); await mouseClick(session.cdp, del.x, del.y);
    await session.cdp.waitFor(`window.__vnoAppInstance.grid.rowCount !== ${rc0}`, { timeoutMilliseconds: 60000, intervalMilliseconds: 20 }).catch(() => {});
    out.deleteRowClickToDone = Date.now() - t; out.rowCountAfter = await ev(`window.__vnoAppInstance.grid.rowCount`); out.rowCountBefore = rc0;
  }
  await sleep(1500);
  // keo tay nam dien tu o co cong thuc
  const fill = JSON.parse(await ev(`JSON.stringify((() => { const g=window.__vnoAppInstance.grid; const m=g.sheetsData[g.activeSheet]; for (const [k,v] of m) { if (v && v.formula) { const td=document.querySelector('.vno-grid-cell[data-coord="'+k+'"]'); if (td && td.getBoundingClientRect().width>0) { td.click(); const h=td.querySelector('.vno-cell-autofill-handle'); const r=(h||td).getBoundingClientRect(); return { coord:k, x:r.x+r.width/2, y:r.y+r.height/2, hasHandle:!!h, h:td.getBoundingClientRect().height }; } } } return null; })())`));
  out.fill = fill;
  if (fill) {
    await sleep(300);
    const hp = JSON.parse(await ev(`JSON.stringify((() => { const h=document.querySelector('.vno-cell-autofill-handle'); if(!h) return null; const r=h.getBoundingClientRect(); return {x:r.x+r.width/2,y:r.y+r.height/2}; })())`));
    if (hp) { t = Date.now(); await mouseDrag(session.cdp, hp.x, hp.y, hp.x, hp.y + fill.h * 3, { steps: 6 }); out.fillDrag = Date.now() - t; }
  }
  await sleep(1500);
  const lt = JSON.parse(await ev(`JSON.stringify(window.__lt)`));
  out.longTasks = lt.length; out.longTasksMs = lt.reduce((a, b) => a + b[1], 0); out.worst = lt.map(x => x[1]).sort((a, b) => b - a).slice(0, 6);
  console.log(JSON.stringify(out));
} finally { try { await session.close(); } catch {} }
