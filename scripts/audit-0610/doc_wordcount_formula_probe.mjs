// Thu cong thuc dem DOAN va DONG (theo bo cuc hien thi) trong app va in ra de so voi Word ComputeStatistics.
import { launchApp } from "../../tests/live/cdp/session.mjs";
const names = process.argv.slice(2).filter((a) => !a.startsWith("--"));
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
for (const name of names.length ? names : ["d13"]) {
  const session = await launchApp("writer", { filePath: `E:\\VN OFice\\file test\\landocx\\${name}.docx`, startTimeoutMilliseconds: 180000, readyTimeoutMilliseconds: 180000 });
  try {
    await session.cdp.waitFor("!!document.querySelector('.vno-writer-body') && document.querySelector('.vno-writer-body').textContent.length > 300", { timeoutMilliseconds: 180000, intervalMilliseconds: 500 });
    await sleep(6000);
    const r = await session.cdp.evaluate(`(() => {
      const body = document.querySelector('.vno-writer-body');
      const SEL = 'p,h1,h2,h3,h4,h5,h6,li,blockquote,td > div, th > div';
      const all = [...body.querySelectorAll('p,h1,h2,h3,h4,h5,h6,li,blockquote')].filter(e => !e.closest('[data-vno-auto-page-gap],.vno-toc-block,.vno-tof-block,.vno-writer-footnotes-container,.vno-writer-endnotes-container'));
      const isLeaf = (e) => !e.querySelector('p,h1,h2,h3,h4,h5,h6,li,blockquote');
      const leaves = all.filter(isLeaf);
      const nonEmpty = leaves.filter(e => (e.textContent || '').replace(/\\u00a0/g, ' ').trim().length > 0);
      const linesOf = (e) => {
        const range = document.createRange(); range.selectNodeContents(e);
        const rects = [...range.getClientRects()].filter(q => q.width > 0.5 && q.height > 0.5).map(q => Math.round(q.top));
        const tops = [...new Set(rects.map(t => Math.round(t / 4)))];
        return Math.max(1, tops.length);
      };
      let lines = 0, linesNonEmpty = 0;
      for (const e of leaves) { const n = linesOf(e); lines += n; if ((e.textContent || '').trim()) linesNonEmpty += n; }
      const empties = leaves.filter(e => !(e.textContent || '').replace(/\\u00a0/g, ' ').trim()); const rawNonEmpty = leaves.filter(e => (e.textContent || '').length > 0).length; const hasAnyChar = leaves.filter(e => (e.innerText || '').replace(/[\\r\\n]/g, '').length > 0).length; const emptyInTable = empties.filter(e => e.closest('td,th')).length; const emptyWithMedia = empties.filter(e => e.querySelector('img,svg,canvas,object,[data-vno-float],[data-vno-shape],.vno-equation')).length; const emptyMediaInTable = empties.filter(e => e.closest('td,th') && e.querySelector('img,svg,canvas,object,[data-vno-float],[data-vno-shape],.vno-equation')).length; return { rawNonEmpty, hasAnyChar, emptyWithMedia, emptyMediaInTable, emptyInTable, emptyOutside: empties.length - emptyInTable, leafBlocksAll: leaves.length, leafBlocksNonEmpty: nonEmpty.length, doubleCounted: all.length, linesAllLeaves: lines, linesNonEmptyLeaves: linesNonEmpty };
    })()`);
    console.log(name, JSON.stringify(r));
  } finally { await session.close(); }
}
