// Phần 141 ms mỗi lần gõ ô trên sổ lớn nằm ở ĐÂU? Tách bạch bằng cách TẮT TẠM từng khâu
// ngay trong cùng một phiên, trên cùng một tài liệu — không so giữa hai lần chạy khác nhau
// (máy, bộ nhớ đệm, trạng thái cửa sổ đều khác nhau giữa hai lần chạy).
//
//   OPEN_FILE=... node --experimental-websocket tests/live/cdp/claude-sheet-edit-attribution.desktop.mjs
//
// Đây là BÀI CHẨN ĐOÁN, không phải bản sửa: nó thay hàm bằng hàm rỗng để đo trần, rồi trả
// lại nguyên trạng. Con số nó cho biết "nếu bỏ hẳn khâu này thì nhanh tới đâu" — tức mức
// trần mà một bản tối ưu khâu đó có thể đạt, chứ không phải đề xuất bỏ khâu đó.
import { launchApp } from "./session.mjs";

const file = process.env.OPEN_FILE || String.raw`E:\VN OFice\file test\lan\lan14.xlsx`;
const soO = Number(process.env.SO_O || 6);
const nghi = ms => new Promise(r => setTimeout(r, ms));

function thongKe(ten, mang) {
  if (!mang.length) return `${ten}: khong co so lieu`;
  const s = [...mang].sort((a, b) => a - b);
  const p = q => Math.round(s[Math.min(s.length - 1, Math.floor(s.length * q))]);
  return `${ten.padEnd(34)} p50 ${String(p(0.5)).padStart(5)} ms | max ${String(Math.round(s[s.length - 1])).padStart(5)} ms`;
}

const session = await launchApp("sheet", {
  filePath: file, startTimeoutMilliseconds: 600000, readyTimeoutMilliseconds: 600000,
});
try {
  const mongDoi = file.replace(/\\/g, "/").toLowerCase();
  await session.cdp.waitFor(
    "(() => { const a = window.__vnoAppInstance?.adapter;"
    + " const p = String(a?._sourcePath || a?.sourceFilePath || '').replace(/\\\\/g, '/').toLowerCase();"
    + " return p === " + JSON.stringify(mongDoi) + " && !!a?.grid?.sheets?.length; })()",
    { timeoutMilliseconds: 900000, intervalMilliseconds: 500 },
  );
  const thongTin = await session.cdp.evaluate(`(() => {
    const g = window.__vnoAppInstance.adapter.grid;
    const sheet = g.activeSheet;
    return JSON.stringify({
      o: Object.values(g.sheetsData || {}).reduce((t, b) => t + (b?.size || 0), 0),
      soQuyTacCF: (g.conditionalFormattingBySheet?.[sheet] || []).length,
      soKiemTraDL: (g.dataValidationsBySheet?.[sheet] || []).length,
      soBieuDo: (g.chartsBySheet?.[sheet] || []).length,
      oDangHien: document.querySelectorAll('.vno-grid-cell[data-coord]').length
    });
  })()`);
  console.log(`tep: ${file}`);
  console.log(`  ${thongTin}`);

  await session.cdp.evaluate(`(() => {
    window.__vnoDo = (ma) => new Promise(xong => {
      const t0 = performance.now();
      let loi = null;
      try { (new Function(ma))(); } catch (e) { loi = String(e && e.message || e); }
      const tSync = performance.now() - t0;
      requestAnimationFrame(() => requestAnimationFrame(() => {
        xong(JSON.stringify({ tSync: Math.round(tSync * 100) / 100, loi }));
      }));
    });
    return true;
  })()`);

  let hang = 2;
  async function doGo(nhan) {
    const ms = [];
    const loi = [];
    for (let i = 0; i < soO; i++) {
      const r = JSON.parse(await session.cdp.evaluate(
        `window.__vnoDo(${JSON.stringify(`const g = window.__vnoAppInstance.adapter.grid;`
          + ` g.selectCell('B', ${hang}); g.setCellValue('B', ${hang}, '${2000 + hang}');`)})`,
        { awaitPromise: true, timeoutMilliseconds: 300000 }));
      if (r.loi) loi.push(r.loi);
      ms.push(r.tSync);
      hang += 1;
      await nghi(120);
    }
    console.log(thongKe(nhan, ms) + (loi.length ? `  LOI: ${[...new Set(loi)][0]}` : ""));
    return ms;
  }

  // Mốc: nguyên trạng.
  await doGo("1. nguyen trang");

  // Tắt bước vẽ lại quy tắc cho MỌI ô đang hiện (chạy cuối mỗi lần tính lại công thức).
  await session.cdp.evaluate(`(() => {
    const g = window.__vnoAppInstance.adapter.grid;
    g.__gocRefreshRule = g._refreshVisibleRuleVisuals;
    g._refreshVisibleRuleVisuals = () => {};
    return true;
  })()`);
  await doGo("2. tat ve lai quy tac");

  // Tắt luôn việc tính lại công thức.
  await session.cdp.evaluate(`(() => {
    const g = window.__vnoAppInstance.adapter.grid;
    g.__gocRecalc = g._recalculateAllFormulas;
    g._recalculateAllFormulas = () => {};
    return true;
  })()`);
  await doGo("3. tat them tinh lai cong thuc");

  // Tắt thêm việc vẽ lại chính ô vừa sửa.
  await session.cdp.evaluate(`(() => {
    const g = window.__vnoAppInstance.adapter.grid;
    g.__gocRenderCell = g._renderCellVisual;
    g._renderCellVisual = () => {};
    return true;
  })()`);
  await doGo("4. tat them ve lai o vua sua");

  // Trả lại nguyên trạng để phiên không để lại trạng thái sai.
  await session.cdp.evaluate(`(() => {
    const g = window.__vnoAppInstance.adapter.grid;
    if (g.__gocRefreshRule) g._refreshVisibleRuleVisuals = g.__gocRefreshRule;
    if (g.__gocRecalc) g._recalculateAllFormulas = g.__gocRecalc;
    if (g.__gocRenderCell) g._renderCellVisual = g.__gocRenderCell;
    return true;
  })()`);
  await doGo("5. tra lai nguyen trang (kiem chung)");
} catch (error) {
  console.log("LOI:", String(error?.message || error).slice(0, 400));
} finally {
  await session.close();
}
