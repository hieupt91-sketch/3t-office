// Chụp MÀN HÌNH ĐẦU (đường xem nhanh) của nhiều tệp XLSX liên tiếp, mỗi tệp một lần
// mở app thật, để rà lỗi hiển thị bằng mắt.
//
//   FILES="C:\a.xlsx;C:\b.xlsx" SHOT_DIR=... VNO_CDP_LOCALAPPDATA=<hồ sơ riêng> \
//     node --experimental-websocket tests/live/cdp/claude-sheet-shots-batch.desktop.mjs
//
// Chỉ chờ tới lúc có dữ liệu thật trên lưới rồi chụp — KHÔNG chờ mô hình đầy đủ, vì
// mục tiêu là soi đúng cái người dùng nhìn thấy trong những giây đầu.
import { writeFile, mkdir } from "node:fs/promises";
import path from "node:path";
import { launchApp } from "./session.mjs";

const files = String(process.env.FILES || "").split(";").map(s => s.trim()).filter(Boolean);
const shotDir = process.env.SHOT_DIR || "";
if (!files.length || !shotDir) throw new Error("Cần FILES và SHOT_DIR");
await mkdir(shotDir, { recursive: true });

const SAN_SANG = `(() => {
  const body = document.body ? document.body.innerText || '' : '';
  if (body.includes('Đang mở tài liệu')) return false;
  const cells = document.querySelectorAll('.vno-sheet-container .vno-cell, .vno-sheet-container td');
  let n = 0;
  for (const el of cells) if ((el.textContent || '').trim()) { n++; if (n >= 5) return true; }
  return false;
})()`;

for (const file of files) {
  const ten = path.basename(file, path.extname(file));
  const t0 = Date.now();
  let session = null;
  try {
    session = await launchApp("sheet", {
      filePath: file, startTimeoutMilliseconds: 300000, readyTimeoutMilliseconds: 300000,
    });
    await session.cdp.waitFor(SAN_SANG, { timeoutMilliseconds: 240000, intervalMilliseconds: 100 });
    const tin = await session.cdp.evaluate(`(() => {
      const cells = [...document.querySelectorAll('.vno-sheet-container .vno-cell, .vno-sheet-container td')];
      const coChu = cells.filter(el => (el.textContent || '').trim());
      const tran = document.querySelectorAll('.vno-sheet-quick-spill').length;
      const gop = cells.filter(el => Number(el.colSpan) > 1 || Number(el.rowSpan) > 1).length;
      const nen = coChu.filter(el => {
        const bg = getComputedStyle(el).backgroundColor;
        return bg && bg !== 'rgba(0, 0, 0, 0)' && bg !== 'transparent';
      }).length;
      return JSON.stringify({ oCoChu: coChu.length, oTran: tran, oGop: gop, oCoNen: nen,
        loi: !!document.querySelector('.vno-error, .vno-dialog-error') });
    })()`);
    const png = await session.cdp.send("Page.captureScreenshot", { format: "png", captureBeyondViewport: false });
    await writeFile(path.join(shotDir, `${ten}.png`), Buffer.from((png.result || png).data, "base64"));
    console.log(`OK ${ten} ${Date.now() - t0}ms ${tin}`);
  } catch (error) {
    console.log(`LOI ${ten} ${Date.now() - t0}ms ${String(error.message || error).slice(0, 160)}`);
  } finally {
    try { await session?.close(); } catch { /* đóng được tới đâu hay tới đó */ }
  }
}
