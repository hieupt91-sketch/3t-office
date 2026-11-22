// Đo ĐỘ MƯỢT thật khi dùng bảng tính: gõ ô liên tiếp, di chuyển con trỏ, cuộn.
//
//   OPEN_FILE=... node --experimental-websocket tests/live/cdp/claude-sheet-smoothness-probe.desktop.mjs
//
// Vì sao đo thế này: "đơ" mà người dùng cảm nhận chính là thời gian LUỒNG GIAO DIỆN bị
// một tác vụ đồng bộ chiếm. Nên mỗi động tác được đo hai số:
//   - tSync : thời gian hàm xử lý chạy đồng bộ (luồng bị chiếm, trang không vẽ, không nhận phím)
//   - tVe   : tới lúc trang vẽ xong nhịp kế tiếp (người dùng thấy kết quả)
// Kèm PerformanceObserver('longtask') để bắt mọi tác vụ > 50 ms, kể cả của bộ đếm nền.
//
// Ngưỡng tham chiếu (Excel 2016 trên cùng máy, cảm nhận "mượt"): mỗi động tác tSync < 50 ms,
// cuộn < 16 ms. Bài thử KHÔNG tự chấm PASS/FAIL — nó in số để người đọc tự kết luận.
import { launchApp } from "./session.mjs";

const file = process.env.OPEN_FILE || String.raw`E:\VN OFice\file test\lan\lan01.xlsx`;
const soO = Number(process.env.SO_O || 15);
const soCuon = Number(process.env.SO_CUON || 20);
const nghi = ms => new Promise(r => setTimeout(r, ms));

function thongKe(ten, mang) {
  if (!mang.length) return `${ten}: khong co so lieu`;
  const s = [...mang].sort((a, b) => a - b);
  const p = q => Math.round(s[Math.min(s.length - 1, Math.floor(s.length * q))]);
  const tong = Math.round(s.reduce((a, b) => a + b, 0));
  return `${ten}: n=${s.length} | p50 ${p(0.5)} ms | p95 ${p(0.95)} ms | max ${Math.round(s[s.length - 1])} ms | tong ${tong} ms`;
}

const session = await launchApp("sheet", {
  filePath: file, startTimeoutMilliseconds: 600000, readyTimeoutMilliseconds: 600000,
});
try {
  const mongDoi = file.replace(/\\/g, "/").toLowerCase();
  const tMo = Date.now();
  await session.cdp.waitFor(
    "(() => { const a = window.__vnoAppInstance?.adapter;"
    + " const p = String(a?._sourcePath || a?.sourceFilePath || '').replace(/\\\\/g, '/').toLowerCase();"
    + " return p === " + JSON.stringify(mongDoi) + " && !!a?.grid?.sheets?.length; })()",
    { timeoutMilliseconds: 900000, intervalMilliseconds: 500 },
  );
  console.log(`tep: ${file}`);
  console.log(`mo hinh day du xong sau ${((Date.now() - tMo) / 1000).toFixed(1)} s`);

  // Bộ đo trong trang. `__vnoDo` chạy động tác rồi chờ hai nhịp vẽ để biết lúc người dùng
  // thật sự thấy kết quả.
  await session.cdp.evaluate(`(() => {
    window.__vnoMuot = { longtask: [] };
    try {
      new PerformanceObserver(list => {
        for (const e of list.getEntries()) {
          window.__vnoMuot.longtask.push({ ms: Math.round(e.duration), ten: e.name });
        }
      }).observe({ entryTypes: ["longtask"] });
    } catch (_) { window.__vnoMuot.longtaskKhongHoTro = true; }
    window.__vnoDo = (ma) => new Promise(xong => {
      const t0 = performance.now();
      let loi = null;
      try { (new Function(ma))(); } catch (e) { loi = String(e && e.message || e); }
      const tSync = performance.now() - t0;
      requestAnimationFrame(() => requestAnimationFrame(() => {
        xong(JSON.stringify({ tSync: Math.round(tSync * 100) / 100, tVe: Math.round((performance.now() - t0) * 100) / 100, loi }));
      }));
    });
    return true;
  })()`);

  const soSheet = await session.cdp.evaluate(
    "String(window.__vnoAppInstance?.adapter?.grid?.sheets?.length || 0)");
  const soO_thuc = await session.cdp.evaluate(`String(Object.values(window.__vnoAppInstance?.adapter?.grid?.sheetsData || {}).reduce((t, b) => t + (b?.size || 0), 0))`);
  console.log(`sheet: ${soSheet} | tong o co du lieu: ${soO_thuc}`);

  async function doMot(ma) {
    const raw = await session.cdp.evaluate(`window.__vnoDo(${JSON.stringify(ma)})`,
      { awaitPromise: true, timeoutMilliseconds: 300000 });
    return JSON.parse(raw);
  }

  // 1) GÕ Ô LIÊN TIẾP — đây đúng là việc chủ dự án báo đơ ("chinh 1 o la dung").
  const goSync = [];
  const goVe = [];
  const loiGo = [];
  for (let i = 0; i < soO; i++) {
    const r = await doMot(`const g = window.__vnoAppInstance.adapter.grid;`
      + ` g.selectCell('B', ${2 + i}); g.setCellValue('B', ${2 + i}, '${1000 + i}');`);
    if (r.loi) loiGo.push(r.loi);
    goSync.push(r.tSync);
    goVe.push(r.tVe);
    await nghi(120);
  }
  console.log("\n--- 1) GO O LIEN TIEP ---");
  console.log(thongKe("  chiem luong (tSync)", goSync));
  console.log(thongKe("  toi luc ve xong   ", goVe));
  if (loiGo.length) console.log(`  LOI: ${[...new Set(loiGo)].slice(0, 3).join(" | ")}`);
  console.log(`  tung lan (ms): ${goSync.map(x => Math.round(x)).join(", ")}`);

  // 2) DI CHUYỂN CON TRỎ bằng phím thật (mũi tên xuống) — cảm nhận "rê con trỏ có mượt".
  const diSync = [];
  await session.cdp.evaluate(
    "(() => { const v = window.__vnoAppInstance?.adapter?.grid?.viewport; v && v.focus && v.focus(); return true; })()");
  for (let i = 0; i < 20; i++) {
    const r = await doMot(`const v = window.__vnoAppInstance.adapter.grid.viewport || document.activeElement;`
      + ` v.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowDown', code: 'ArrowDown', bubbles: true, cancelable: true }));`);
    diSync.push(r.tSync);
    await nghi(60);
  }
  console.log("\n--- 2) MUI TEN XUONG (20 lan) ---");
  console.log(thongKe("  chiem luong (tSync)", diSync));

  // 3) CUỘN — mỗi lần một trang màn hình.
  const cuonSync = [];
  const cuonVe = [];
  for (let i = 0; i < soCuon; i++) {
    const r = await doMot(`const v = window.__vnoAppInstance.adapter.grid.viewport;`
      + ` v.scrollTop = v.scrollTop + 600; v.dispatchEvent(new Event('scroll'));`);
    cuonSync.push(r.tSync);
    cuonVe.push(r.tVe);
    await nghi(80);
  }
  console.log("\n--- 3) CUON (moi lan 600 px) ---");
  console.log(thongKe("  chiem luong (tSync)", cuonSync));
  console.log(thongKe("  toi luc ve xong   ", cuonVe));

  // 4) Ngồi im 20 giây: bắt mọi tác vụ dài do việc nền gây ra (tự động phục hồi, kiểm
  //    chính tả, bộ đếm...).
  await nghi(20000);
  const bao = JSON.parse(await session.cdp.evaluate(`JSON.stringify({
    longtask: window.__vnoMuot.longtask.slice(-40),
    tong: window.__vnoMuot.longtask.length,
    khongHoTro: !!window.__vnoMuot.longtaskKhongHoTro,
    chiPhiChup: window.__vnoAppInstance?.autoRecoverManager?._chiPhiChupMs ?? null,
    nhipMs: window.__vnoAppInstance?.autoRecoverManager?._nhipHienTaiMs ?? null,
    daBaoCham: window.__vnoAppInstance?.autoRecoverManager?._daBaoCham ?? null
  })`, { timeoutMilliseconds: 300000 }));
  console.log("\n--- 4) TAC VU DAI (> 50 ms) trong ca phien ---");
  if (bao.khongHoTro) console.log("  PerformanceObserver('longtask') khong duoc ho tro");
  console.log(`  tong so: ${bao.tong}`);
  const lon = bao.longtask.filter(x => x.ms >= 200).map(x => x.ms);
  console.log(`  so tac vu >= 200 ms: ${lon.length}${lon.length ? ` (${lon.join(", ")} ms)` : ""}`);
  console.log(`  tu dong phuc hoi: chi phi chup = ${bao.chiPhiChup} ms, nhip = ${bao.nhipMs} ms, da tat = ${bao.daBaoCham}`);
} catch (error) {
  console.log("LOI:", String(error?.message || error).slice(0, 400));
} finally {
  await session.close();
}
