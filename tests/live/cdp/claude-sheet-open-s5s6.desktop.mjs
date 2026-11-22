// Do thoi gian mo THAT trong app desktop (WebView2 + CDP) truoc/sau S5+S6, va chup anh
// man hinh dau de bat loi hien thi. Dung cho tep XLSX hang rong (lan01, lan06).
//
//   OPEN_FILE=... VNO_CDP_LOCALAPPDATA=<ho so rieng> SHOT=<duong-dan.png> \
//     node tests/live/cdp/claude-sheet-open-s5s6.desktop.mjs
//
// Tat S5/S6 bang VNO_XLSX_TRIM_BEFORE_OVERLAY=0 va VNO_XLSX_OVERLAY_SKIP_STYLE_ONLY=0
// (truyen qua moi truong; main.py doc truc tiep). Moi cau hinh MOT HO SO LOCALAPPDATA
// rieng va chay hai lan, lay lan thu hai (ho so da am) — ho so lanh lam sai so do.
import { writeFile, mkdir } from "node:fs/promises";
import path from "node:path";
import { launchApp } from "./session.mjs";

const file = process.env.OPEN_FILE;
if (!file) throw new Error("Can OPEN_FILE");
const shot = process.env.SHOT || "";

const t0 = Date.now();
const session = await launchApp("sheet", {
  filePath: file,
  startTimeoutMilliseconds: 600000,
  readyTimeoutMilliseconds: 600000,
});
const tReady = Date.now() - t0;
try {
  // Cho den khi co DU LIEU THAT. Dieu kien dau cua toi ("co >20 o") sai: luoi rong
  // cua so tinh moi cung thoa, anh chup cho thay toast "Dang mo tai lieu..." van con.
  // Phai doi: toast bao mo tai lieu BIEN MAT va co it nhat 5 o CO CHU.
  await session.cdp.waitFor(
    `(() => {
       const body = document.body ? document.body.innerText || '' : '';
       if (body.includes('Đang mở tài liệu')) return false;
       const cells = document.querySelectorAll('.vno-sheet-container .vno-cell, .vno-sheet-container td');
       let n = 0;
       for (const el of cells) if ((el.textContent || '').trim()) { n++; if (n >= 5) return true; }
       return false;
     })()`,
    { timeoutMilliseconds: 600000, intervalMilliseconds: 100 },
  );
  const tCells = Date.now() - t0;

  // Man hinh dau den tu duong XEM NHANH (source=xlsx-zip). Duong FODS day du — cho
  // S5 (trim_before_overlay) va S6 (native_overlay) — chay sau, nen phai doi den khi
  // chang build_compact_payload xuat hien trong nhat ky thi moi do duoc S5+S6.
  const hanChot = Date.now() + 900000;
  while (Date.now() < hanChot && !session.output.includes("phase=build_compact_payload")) {
    await new Promise(r => setTimeout(r, 200));
  }
  const tDayDu = session.output.includes("phase=build_compact_payload") ? Date.now() - t0 : null;

  const info = await session.cdp.evaluate(`(() => {
    const c = document.querySelector('.vno-sheet-container');
    const cells = document.querySelectorAll('.vno-sheet-container .vno-cell, .vno-sheet-container td');
    let coNoiDung = 0;
    for (const el of cells) if ((el.textContent || '').trim()) coNoiDung++;
    const tabs = [...document.querySelectorAll('.vno-sheet-tab, [data-sheet-tab]')].map(e => (e.textContent || '').trim());
    return JSON.stringify({
      soO: cells.length,
      oCoNoiDung: coNoiDung,
      tabs: tabs.slice(0, 12),
      loiHienThi: !!document.querySelector('.vno-error, .vno-dialog-error'),
      rong: c ? c.scrollWidth : 0,
      cao: c ? c.scrollHeight : 0,
    });
  })()`);

  if (shot) {
    await mkdir(path.dirname(shot), { recursive: true });
    const png = await session.cdp.send("Page.captureScreenshot", { format: "png", captureBeyondViewport: false });
    await writeFile(shot, Buffer.from((png.result || png).data, "base64"));
  }

  const perf = session.output
    .split(/\r?\n/)
    .filter(line => line.includes("[VNO Open Perf]"))
    .map(line => line.replace(/^.*\[VNO Open Perf\]\s*/, "  "));

  console.log("KET_QUA " + JSON.stringify({
    tep: path.basename(file),
    ms_den_khi_san_sang: tReady,
    ms_den_khi_co_o: tCells,
    ms_den_khi_xong_fods: tDayDu,
    s5: process.env.VNO_XLSX_TRIM_BEFORE_OVERLAY ?? "(mac dinh bat)",
    s6: process.env.VNO_XLSX_OVERLAY_SKIP_STYLE_ONLY ?? "(mac dinh bat)",
    man_hinh: JSON.parse(info),
  }));
  if (perf.length) console.log("CHANG:\n" + perf.join("\n"));
} finally {
  await session.close();
}
