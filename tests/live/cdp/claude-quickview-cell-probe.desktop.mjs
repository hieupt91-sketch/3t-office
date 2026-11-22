// Soi đúng một hàng của lưới xem nhanh: ô nào có chữ, chữ nằm đâu, bị cắt chỗ nào.
//   OPEN_FILE=... HANG=1 node --experimental-websocket tests/live/cdp/claude-quickview-cell-probe.desktop.mjs
import { launchApp } from "./session.mjs";

const file = process.env.OPEN_FILE || String.raw`E:\VN OFice\file test\lan\lan06.xlsx`;
const hang = Number(process.env.HANG || 1);

const session = await launchApp("sheet", {
  filePath: file, startTimeoutMilliseconds: 300000, readyTimeoutMilliseconds: 300000,
});
try {
  await session.cdp.waitFor(
    `(() => {
       const body = document.body ? document.body.innerText || '' : '';
       if (body.includes('Đang mở tài liệu')) return false;
       const cells = document.querySelectorAll('.vno-sheet-quick-cell');
       let n = 0;
       for (const el of cells) if ((el.textContent || '').trim()) { n++; if (n >= 5) return true; }
       return false;
     })()`,
    { timeoutMilliseconds: 300000, intervalMilliseconds: 100 },
  );
  const ket = await session.cdp.evaluate(`(() => {
    const o = [...document.querySelectorAll('.vno-sheet-quick-cell')]
      .filter(td => Number(td.dataset.row) === ${hang});
    return JSON.stringify(o.map(td => {
      const cs = getComputedStyle(td);
      const span = td.querySelector('.vno-sheet-quick-spill');
      const r = td.getBoundingClientRect();
      return {
        cot: td.dataset.col,
        chu: (td.textContent || '').trim().slice(0, 40),
        colSpan: td.colSpan, rowSpan: td.rowSpan,
        rong: Math.round(r.width), cao: Math.round(r.height),
        overflow: cs.overflow, canLe: cs.textAlign, xuongDong: cs.whiteSpace,
        nen: cs.backgroundColor,
        span: span ? {
          rong: span.style.width, trai: span.style.left,
          hienThi: getComputedStyle(span).display,
          caoThat: Math.round(span.getBoundingClientRect().height),
          rongThat: Math.round(span.getBoundingClientRect().width)
        } : null
      };
    }));
  })()`);
  console.log(JSON.stringify(JSON.parse(ket), null, 1));
} finally {
  await session.close();
}
