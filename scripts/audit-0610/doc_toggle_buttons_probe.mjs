// Nut BAT/TAT (Che do doc, Thuoc, Duong luoi, Kiem tra chinh ta, Theo doi thay doi, So trang...) tren tai lieu dai:
// bam lan 1 -> trang thai phai DOI (nut sang/tat + hieu ung that), bam lan 2 -> tro ve ban dau. In cac tin hieu do duoc.
import { launchApp } from "../../tests/live/cdp/session.mjs";
const file = process.argv.slice(2).find((a) => !a.startsWith("--")) || "E:\\VN OFice\\file test\\landocx\\d13.docx";
const ids = ["writer.view.readMode", "writer.view.printLayout", "writer.view.webLayout", "writer.view.ruler", "writer.view.gridlines",
  "writer.review.toggleSpellCheck", "ai.assistant.grammarCheck", "writer.trackChanges.toggle"];
const session = await launchApp("writer", { filePath: file, startTimeoutMilliseconds: 180000, readyTimeoutMilliseconds: 180000 });
const ev = (e) => session.cdp.evaluate(e);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const SNAP = (id) => `(() => {
  const btn = [...document.querySelectorAll('[data-command-id="${id}"]')].find(x => x.offsetParent !== null) || document.querySelector('[data-command-id="${id}"]');
  const page = document.querySelector('.vno-writer-page'); const body = document.querySelector('.vno-writer-body');
  const vis = (s) => { const e = document.querySelector(s); return e ? (e.offsetParent !== null && getComputedStyle(e).display !== 'none') : null; };
  const anc = []; for (let e = page; e && e !== document.body && anc.length < 5; e = e.parentElement) anc.push(e.className.toString().replace(/\s+/g, ' ').slice(0, 80));
  const rulers = [...document.querySelectorAll('[class*="ruler"]')].filter(e => e.className.toString().match(/vno-(?:writer-)?ruler(?:-vertical)?$|vno-ruler(?: |$)/)).slice(0, 3).map(e => (e.className.toString().split(' ')[0]) + ':' + (e.hidden ? 'hidden' : 'shown'));
  return { checked: btn ? btn.classList.contains('is-checked') : 'NO-BUTTON', ariaPressed: btn ? btn.getAttribute('aria-pressed') : null,
    ancestorsClass: anc.join(' | '), rulers, bodyClass: body ? body.className.toString().slice(0, 100) : null, shellClass: document.body.className.toString().slice(0, 80),
    rootReadMode: !!document.querySelector('.vno-writer-read-mode'), ribbonVisible: vis('.vno-ribbon'), spelling: document.querySelectorAll('.vno-spelling-error,.vno-spelling-uncertain').length,
    grammar: document.querySelectorAll('[class*="grammar"]').length, pageW: page ? Math.round(page.getBoundingClientRect().width) : null,
    spellAttr: body ? body.getAttribute('spellcheck') : null,
    tracking: (() => { const a = window.__vnoAppInstance && window.__vnoAppInstance.adapter; return a ? !!a.trackChangesEnabled : null; })() };
})()`;
const diff = (a, b) => Object.keys(a).filter((k) => JSON.stringify(a[k]) !== JSON.stringify(b[k])).map((k) => `${k}: ${JSON.stringify(a[k])} -> ${JSON.stringify(b[k])}`);
try {
  await session.cdp.waitFor("!!document.querySelector('.vno-writer-body') && document.querySelector('.vno-writer-body').textContent.length > 300", { timeoutMilliseconds: 180000, intervalMilliseconds: 500 });
  await sleep(6000);
  for (const tab of ["view", "review"]) {
    await ev(`(() => { const t = document.getElementById('vno-ribbon-tab-${tab}'); if (t) { t.hidden = false; t.click(); } return true; })()`);
    await sleep(400);
    for (const id of ids.filter((i) => (tab === "view" ? i.startsWith("writer.view") : !i.startsWith("writer.view")))) {
      const s0 = await ev(SNAP(id));
      await ev(`(() => { const e = [...document.querySelectorAll('.vno-ribbon-content [data-command-id="${id}"]')].find(x => x.offsetParent !== null); e && e.click(); return !!e; })()`);
      await sleep(900);
      const s1 = await ev(SNAP(id));
      if (id === "writer.view.readMode") {
        // Che do doc an ribbon: thoat bang nut 'Thoat' hoac phim Esc nhu huong dan tren thanh che do doc.
        const exitBtn = await ev(`!!document.querySelector('.vno-writer-read-toolbar button')`);
        console.log(`   (che do doc: co nut Thoat tren thanh che do doc = ${exitBtn})`);
        await ev(`(() => { document.querySelector('.vno-writer-read-toolbar button')?.click(); return true; })()`);
      } else {
        await ev(`(() => { const e = [...document.querySelectorAll('.vno-ribbon-content [data-command-id="${id}"]')].find(x => x.offsetParent !== null); e && e.click(); return !!e; })()`);
      }
      await sleep(900);
      const s2 = await ev(SNAP(id));
      const first = diff(s0, s1); const back = diff(s0, s2);
      console.log(`## ${id}\n   bam 1: ${first.length ? first.join(" ; ") : "KHONG DOI GI"}\n   bam 2 so voi goc: ${back.length ? "CON LECH " + back.join(" ; ") : "tro ve nhu cu"}`);
    }
  }
} finally { await session.close(); }
