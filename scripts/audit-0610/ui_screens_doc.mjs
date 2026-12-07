// Chup anh man hinh app Doc (WebView2 that) o tung tab ribbon va tung hop thoai de DANH GIA TRUC QUAN nhu nguoi dung Word.
// Anh vao E:\VNOffice-profiles\ui-shots\writer\<ten>.png (khong commit). Chay: node --experimental-websocket scripts/audit-0610/ui_screens_doc.mjs [docx] [--w=1366 --h=768]
import { launchApp } from "../../tests/live/cdp/session.mjs";
import { press } from "../../tests/live/cdp/actions.mjs";
import { mkdirSync, writeFileSync } from "node:fs";
import path from "node:path";
const args = process.argv.slice(2);
const file = args.find((a) => !a.startsWith("--")) || "E:\\VN OFice\\file test\\landocx\\d13.docx";
const width = Number((args.find((a) => a.startsWith("--w=")) || "--w=1366").slice(4));
const height = Number((args.find((a) => a.startsWith("--h=")) || "--h=768").slice(4));
const outDir = `E:\\VNOffice-profiles\\ui-shots\\writer-${width}x${height}`; mkdirSync(outDir, { recursive: true });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const session = await launchApp("writer", { filePath: file, startTimeoutMilliseconds: 180000, readyTimeoutMilliseconds: 180000 });
const ev = (e, o) => session.cdp.evaluate(e, o);
async function shot(name) {
  const r = await session.cdp.send("Page.captureScreenshot", { format: "png" });
  writeFileSync(path.join(outDir, name + ".png"), Buffer.from((r.result || r).data, "base64"));
  console.log("shot", name);
}
try {
  await session.cdp.send("Emulation.setDeviceMetricsOverride", { width, height, deviceScaleFactor: 1, mobile: false });
  await session.cdp.waitFor("!!document.querySelector('.vno-writer-body') && document.querySelector('.vno-writer-body').textContent.length > 300", { timeoutMilliseconds: 180000, intervalMilliseconds: 500 });
  await sleep(6000);
  await shot("00-mo-tai-lieu");
  const tabs = await ev(`[...document.querySelectorAll('[id^="vno-ribbon-tab-"]')].map(x => x.id.replace('vno-ribbon-tab-', ''))`);
  for (const tab of tabs) {
    await ev(`(() => { const t = document.getElementById('vno-ribbon-tab-${tab}'); if (t) { t.hidden = false; t.click(); } return true; })()`);
    await sleep(500);
    await shot(`tab-${tab}`);
  }
  // Chon doan chu roi chup (vung chon + trang thai nut)
  await ev(`(() => { document.getElementById('vno-ribbon-tab-home')?.click(); const b = document.querySelector('.vno-writer-body'); b.focus(); const p = [...b.querySelectorAll('p')].filter(x => x.textContent.trim().length > 80)[3]; p.scrollIntoView({ block: 'center' }); const r = document.createRange(); r.selectNodeContents(p); const s = getSelection(); s.removeAllRanges(); s.addRange(r); return true; })()`);
  await sleep(700);
  await shot("home-co-vung-chon");
  const dialogs = [
    ["hop-thoai-phong-chu", "writer.format.fontDialog"], ["hop-thoai-doan-van", "writer.format.paragraphDialog"],
    ["hop-thoai-thiet-lap-trang", "writer.page.margins"], ["hop-thoai-cot", "writer.page.columns"],
    ["hop-thoai-hinh-mo", "writer.page.watermark"], ["hop-thoai-chen-bang-tu-van-ban", "writer.table.fromText"],
    ["hop-thoai-ky-hieu", "writer.insert.symbol"], ["hop-thoai-lien-ket", "common.edit.hyperlink"],
    ["hop-thoai-dem-tu", "writer.review.wordCount"], ["hop-thoai-tim-thay-the", "common.edit.replace"],
  ];
  for (const [name, cmd] of dialogs) {
    await ev(`(async () => { try { const m = await import('/platform/commands/command-bus.js'); m.globalCommandBus.execute(${JSON.stringify(cmd)}, null); } catch (e) {} return true; })()`, { awaitPromise: true });
    await sleep(1100);
    await shot(name);
    await press(session.cdp, "Escape", {}, 400);
    await ev(`(() => { document.querySelectorAll('[data-dialog-action="cancel"], .vno-dialog-close').forEach(b => b.click()); return true; })()`);
    await sleep(300);
  }
} finally { await session.close(); }
console.log("anh luu o", outDir);
