// KIEM DOC LAP ban sua U1 cua agy, tren ung dung desktop that qua CDP.
//
// agy bao: bang tu 9238 px (tran +8636) ve 600 px, 24/24 bang <= 601,69 px, hang 0 colspan "1 1 1 1 1".
// Claude doi chieu truc tiep OOXML cua chinh ban co dinh (doc tu docx, khong qua app):
//   luoi 5 cot 1805/1805/1805/1805/1806 = 9026 twips = 451,3 pt (khop so Word da do)
//   hang 0: 5 o, gridSpan [1,1,1,1,1]  -> KHONG gop, nen colspan o hang 0 dung la ao
//   hang 1: 4 o, gridSpan [2,1,1,1]    -> CO o gop THAT, PHAI con sau khi sua
// agy KHONG kiem hang 1. Day la rui ro chinh: het tran nhung mat o gop that -> con te hon loi cu.
//
// Kiem dong thoi 4 dieu + chup anh de xem bang mat.
import { launchApp } from "./session.mjs";
import { mkdirSync, writeFileSync } from "node:fs";
import path from "node:path";

const FIXTURE = process.env.VNO_U1_FIXTURE
  || path.join(process.cwd(), "tests", "fixtures", "writer-stress", "stress-writer-full.docx");
const SHOTS = process.env.VNO_U1_SHOTS || "E:\\VNOffice-briefs\\tmp\\q87\\u1-verify";
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

mkdirSync(SHOTS, { recursive: true });
const results = [];
const check = (n, ok, d) => {
  results.push(ok);
  console.log((ok ? "PASS" : "FAIL") + " | " + n + (d ? " | " + String(d).slice(0, 300) : ""));
};

const session = await launchApp("writer", {
  filePath: FIXTURE,
  localAppData: path.join(SHOTS, "localappdata"),
  startTimeoutMilliseconds: 240000,
  readyTimeoutMilliseconds: 240000,
});
const ev = (e) => session.cdp.evaluate(e, { awaitPromise: true, timeoutMilliseconds: 120000 });

try {
  await session.cdp.waitFor("!!document.querySelector('.vno-writer-body table')",
    { timeoutMilliseconds: 240000, intervalMilliseconds: 1000 });
  await sleep(6000);

  const r = JSON.parse(await ev(`JSON.stringify((() => {
    const bodyEl = document.querySelector('.vno-writer-page, .vno-page, .vno-writer-body');
    const bodyWidth = Math.round(bodyEl.getBoundingClientRect().width * 100) / 100;
    const tables = [...document.querySelectorAll('.vno-writer-body table')];
    const spanOf = (tr) => [...tr.children]
      .filter((c) => c.tagName === 'TD' || c.tagName === 'TH')
      .map((c) => Number(c.getAttribute('colspan') || 1));
    const rows = tables.map((t, i) => {
      const cols = [...t.querySelectorAll('colgroup > col')];
      const trs = [...t.rows];
      return {
        i,
        width: Math.round(t.getBoundingClientRect().width * 100) / 100,
        colCount: cols.length,
        colWidths: cols.map((c) => Number(c.getAttribute('width') || 0)),
        row0: trs[0] ? spanOf(trs[0]) : [],
        row1: trs[1] ? spanOf(trs[1]) : [],
        rowCount: trs.length
      };
    });
    return { bodyWidth, count: tables.length, rows };
  })())`));

  console.log(`be rong than trang = ${r.bodyWidth} px, so bang = ${r.count}`);
  writeFileSync(path.join(SHOTS, "tables.json"), JSON.stringify(r, null, 2), "utf8");

  check("Tim duoc 24 bang", r.count === 24, `thay ${r.count}`);

  const tran = r.rows.filter((t) => t.width > r.bodyWidth + 1);
  check("Khong bang nao tran than trang", tran.length === 0,
    tran.length ? `tran: ${tran.slice(0, 3).map((t) => `#${t.i}=${t.width}px`).join(", ")}`
      : `bang rong nhat = ${Math.max(...r.rows.map((t) => t.width))}px`);

  const sai5 = r.rows.filter((t) => t.colCount !== 5);
  check("Moi bang dung 5 <col> (OOXML co 5 gridCol)", sai5.length === 0,
    sai5.length ? `sai: ${sai5.slice(0, 4).map((t) => `#${t.i}=${t.colCount}`).join(", ")}` : `${r.count}/${r.count}`);

  const r0sai = r.rows.filter((t) => t.row0.length !== 5 || t.row0.some((v) => v !== 1));
  check("Hang 0 het colspan ao (OOXML: 5 o, [1,1,1,1,1])", r0sai.length === 0,
    r0sai.length ? `sai: ${r0sai.slice(0, 4).map((t) => `#${t.i}=[${t.row0}]`).join(", ")}` : `${r.count}/${r.count}`);

  // Cho agy KHONG kiem: o gop THAT o hang 1 phai con nguyen.
  const r1sai = r.rows.filter((t) => {
    const tong = t.row1.reduce((a, b) => a + b, 0);
    return !(t.row1.length === 4 && t.row1[0] === 2 && tong === 5);
  });
  check("Hang 1 CON o gop that (OOXML: 4 o, [2,1,1,1], tong 5)", r1sai.length === 0,
    r1sai.length ? `sai: ${r1sai.slice(0, 4).map((t) => `#${t.i}=[${t.row1}]`).join(", ")}` : `${r.count}/${r.count}`);

  const t0 = r.rows[0];
  console.log(`bang #0: ${t0.width}px, ${t0.colCount} cot, be rong cot=[${t0.colWidths}], `
    + `hang0=[${t0.row0}], hang1=[${t0.row1}], ${t0.rowCount} hang`);

  const shot = async (name) => {
    const s = await session.cdp.send("Page.captureScreenshot", { format: "png", captureBeyondViewport: false });
    writeFileSync(path.join(SHOTS, name), Buffer.from((s.result || s).data, "base64"));
    console.log("anh: " + path.join(SHOTS, name));
  };
  await ev("document.querySelectorAll('.vno-writer-body table')[0].scrollIntoView({block:'center'})");
  await sleep(1200);
  await shot("u1-verify-bang-dau.png");
  await ev("document.querySelectorAll('.vno-writer-body table')[12].scrollIntoView({block:'center'})");
  await sleep(1200);
  await shot("u1-verify-bang-giua.png");

  console.log(`\nSUMMARY ${results.filter(Boolean).length}/${results.length}`);
  console.log(results.every(Boolean) ? "KET LUAN: DAT" : "KET LUAN: CO CONG KHONG DAT");
} finally {
  await session.close();
}
