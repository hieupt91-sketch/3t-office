// Lấy CPU profile THẬT của luồng giao diện trong lúc gõ ô, để biết 36 ms mỗi lần gõ
// (đo được ở claude-sheet-smoothness-probe) tiêu vào hàm nào.
//
//   OPEN_FILE=... node --experimental-websocket tests/live/cdp/claude-sheet-edit-cpuprofile.desktop.mjs
//
// Dùng CDP Profiler (lấy mẫu 100 µs) thay vì tự bọc hàm: không phải đoán trước nghi phạm,
// và không làm sai lệch số bằng chính lớp đo.
import { launchApp } from "./session.mjs";

const file = process.env.OPEN_FILE || String.raw`E:\VN OFice\file test\lan\lan01.xlsx`;
const soO = Number(process.env.SO_O || 15);
const viec = process.env.VIEC || "go";   // go | cuon
const nghi = ms => new Promise(r => setTimeout(r, ms));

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
  const soOcoDL = await session.cdp.evaluate(
    "String(Object.values(window.__vnoAppInstance?.adapter?.grid?.sheetsData || {}).reduce((t, b) => t + (b?.size || 0), 0))");
  console.log(`tep: ${file} | o co du lieu: ${soOcoDL} | viec: ${viec}`);

  await session.cdp.send("Profiler.enable", {}, 60000);
  await session.cdp.send("Profiler.setSamplingInterval", { interval: 100 }, 60000);
  await session.cdp.send("Profiler.start", {}, 60000);

  for (let i = 0; i < soO; i++) {
    if (viec === "cuon") {
      await session.cdp.evaluate(`(() => { const v = window.__vnoAppInstance.adapter.grid.viewport;`
        + ` v.scrollTop = v.scrollTop + 600; v.dispatchEvent(new Event('scroll')); return true; })()`);
    } else {
      await session.cdp.evaluate(`(() => { const g = window.__vnoAppInstance.adapter.grid;`
        + ` g.selectCell('B', ${2 + i}); g.setCellValue('B', ${2 + i}, '${1000 + i}'); return true; })()`,
        { timeoutMilliseconds: 120000 });
    }
    await nghi(120);
  }

  const res = await session.cdp.send("Profiler.stop", {}, 120000);
  const profile = res?.result?.profile || res?.profile;
  if (!profile) { console.log("khong lay duoc profile"); }
  else {
    const khoang = 0.1; // ms moi mau (100 µs)
    const theo = new Map();
    for (const node of profile.nodes) {
      if (!node.hitCount) continue;
      const f = node.callFrame || {};
      const ten = `${f.functionName || "(vo danh)"}  ${String(f.url || "").split("/").slice(-1)[0]}:${(f.lineNumber ?? -1) + 1}`;
      theo.set(ten, (theo.get(ten) || 0) + node.hitCount * khoang);
    }
    const tongMs = [...theo.values()].reduce((a, b) => a + b, 0);
    console.log(`\ntong thoi gian CPU luong giao dien: ${tongMs.toFixed(0)} ms cho ${soO} dong tac`
      + ` (${(tongMs / soO).toFixed(1)} ms moi dong tac)`);
    console.log("\n=== TOP ham theo SELF TIME ===");
    for (const [ten, ms] of [...theo.entries()].sort((a, b) => b[1] - a[1]).slice(0, 25)) {
      if (ms < tongMs * 0.005) break;
      console.log(`${ms.toFixed(0).padStart(7)} ms  ${(ms / tongMs * 100).toFixed(1).padStart(5)}%  ${ten}`);
    }
  }
} catch (error) {
  console.log("LOI:", String(error?.message || error).slice(0, 400));
} finally {
  await session.close();
}
