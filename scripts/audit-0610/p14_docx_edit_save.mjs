// P14: mo .docx trong app desktop that (CDP), sua theo kich ban, luu qua duong that saveRealFileInPlace.
// Kich ban: a = go vao 2 doan, b = go vao MOI doan co chu (bo doan rong). Dau go: " ZQ" cuoi doan.
// Chay: node scripts/audit-0610/p14_docx_edit_save.mjs <a|b|0> <out-dir> <src1.docx> [src2.docx ...]
// (0 = mo roi luu, khong sua). Chi CDP, khong gia lap ban phim/chuot he dieu hanh.
import fs from "node:fs/promises";
import path from "node:path";
import { launchApp } from "../../tests/live/cdp/session.mjs";

const [mode, outDir, ...sources] = process.argv.slice(2);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
await fs.mkdir(outDir, { recursive: true });
const localAppData = process.env.VNO_CDP_LOCALAPPDATA || "E:\\VNOffice-profiles\\p14\\localappdata";

const EDIT_JS = (which) => `(() => {
  const body = document.querySelector('.vno-writer-body'); if (!body) return -1;
  body.focus();
  const blocks = [...body.querySelectorAll('p,h1,h2,h3,h4,h5,h6,li')].filter((el) =>
    !el.querySelector('p,h1,h2,h3,h4,h5,h6,li,table') && !el.closest('[contenteditable="false"]')
    && (el.textContent || '').replace(/\\s+/g, '').length > 0);
  let targets = blocks;
  if (${JSON.stringify(which)} === 'a') {
    const longOnes = blocks.filter((el) => (el.textContent || '').trim().length > 12 && !el.closest('table'));
    const pool = longOnes.length >= 2 ? longOnes : blocks;
    targets = [pool[Math.min(1, pool.length - 1)], pool[Math.floor(pool.length / 2)]].filter(Boolean);
    targets = [...new Set(targets)];
  }
  let n = 0;
  for (const el of targets) {
    const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
    let last = null, node;
    while ((node = walker.nextNode())) if (node.textContent.trim()) last = node;
    if (!last) continue;
    const r = document.createRange(); r.setStart(last, last.textContent.length); r.collapse(true);
    const s = getSelection(); s.removeAllRanges(); s.addRange(r);
    if (document.execCommand('insertText', false, ' ZQ')) n += 1;
  }
  return n;
})()`;

for (const src of sources) {
  const name = path.basename(src);
  const out = path.join(outDir, name);
  const started = Date.now();
  let session;
  try {
    session = await launchApp("writer", { filePath: src, localAppData, startTimeoutMilliseconds: 300000, readyTimeoutMilliseconds: 300000 });
    const ev = (e, t = 1500000) => session.cdp.evaluate(e, { awaitPromise: true, timeoutMilliseconds: t });
    await session.cdp.waitFor("(() => { const a = window.__vnoAppInstance?.adapter; return !!a?._sourcePath && (document.querySelector('.vno-writer-body')?.innerText || '').length > 0 && !!a._contentForExport?.(); })()", { timeoutMilliseconds: 900000, intervalMilliseconds: 1000 });
    await sleep(5000);
    let edited = 0;
    if (mode !== "0") { edited = await ev(EDIT_JS(mode), 300000); await sleep(1500); }
    const html = await ev(`(() => { const a = window.__vnoAppInstance.adapter; ${mode !== "0" ? "a.isDirty = true;" : ""} window.__p14Html = a._contentForExport(); return window.__p14Html; })()`);
    if (process.env.P14_KEEP_HTML) await fs.writeFile(out.replace(/\.docx$/i, ".html"), html, "utf8");
    const saved = await ev(`(async () => { const r = await globalThis.globalUnoBridge.saveRealFileInPlace('writer', window.__p14Html, ${JSON.stringify(out)}, ${JSON.stringify(src)}); return r && r.status; })()`);
    console.log(`${saved === "ok" ? "OK  " : "FAIL"} | ${name} | mode=${mode} edited=${edited} | ${Math.round((Date.now() - started) / 1000)}s | ${saved}`);
  } catch (error) {
    console.log(`FAIL | ${name} | ${String(error).slice(0, 200)}`);
  } finally {
    try { await session?.close(); } catch { /* da dong */ }
  }
}
