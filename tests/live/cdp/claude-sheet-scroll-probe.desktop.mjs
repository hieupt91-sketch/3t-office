// Đo độ mượt khi CUỘN lưới VN Sheet trên tệp lớn (bánh xe chuột thật qua CDP).
//
//   OPEN_FILE=... VNO_CDP_LOCALAPPDATA=E:\profile LAP=2 SO_CUON=50 SHOT_DIR=... \
//     node --experimental-websocket tests/live/cdp/claude-sheet-scroll-probe.desktop.mjs
//
// Mỗi lượt: đưa lưới về đầu, phát SO_CUON sự kiện `mouseWheel` (Input.dispatchMouseEvent,
// không giả lập chuột hệ điều hành) mỗi lần ~1 trang, cách nhau NGHI_MS. Trong lúc đó đo:
//   - khoảng cách giữa các khung hình (requestAnimationFrame) -> p50/p95/max
//   - PerformanceObserver('longtask')
//   - (tuỳ chọn PROFILE=1) CPU profile, in các hàm tốn thời gian tự thân nhiều nhất.
// Cuối cùng chụp "dấu vân tay" DOM các ô đang hiển thị tại vài vị trí cố định (để so trước/sau)
// và ảnh chụp màn hình vào SHOT_DIR (chỉ để xem, KHÔNG commit — có thể chứa dữ liệu khách hàng).
import { writeFile, mkdir } from "node:fs/promises";
import path from "node:path";
import crypto from "node:crypto";
import { launchApp } from "./session.mjs";

const file = process.env.OPEN_FILE || String.raw`E:\VN OFice\file test\lan\lan14.xlsx`;
const soLap = Number(process.env.LAP || 2);
const soCuon = Number(process.env.SO_CUON || 50);
const nghiMs = Number(process.env.NGHI_MS || 120);
const profile = process.env.PROFILE === "1";
const shotDir = process.env.SHOT_DIR || "";
const nghi = ms => new Promise(r => setTimeout(r, ms));

function thongKe(ten, mang) {
  if (!mang.length) return `${ten}: khong co so lieu`;
  const s = [...mang].sort((a, b) => a - b);
  const p = q => (s[Math.min(s.length - 1, Math.floor(s.length * q))]).toFixed(1);
  return `${ten}: n=${s.length} | p50 ${p(0.5)} | p95 ${p(0.95)} | p99 ${p(0.99)} | max ${s[s.length - 1].toFixed(1)} ms`;
}

const session = await launchApp("sheet", {
  filePath: file, startTimeoutMilliseconds: 600000, readyTimeoutMilliseconds: 600000,
});
try {
  // So theo tên tệp: đường dẫn có thể đi qua junction và được chuẩn hoá thành đường dẫn thật.
  const mongDoi = path.basename(file).toLowerCase();
  await session.cdp.waitFor(
    "(() => { const a = window.__vnoAppInstance?.adapter;"
    + " const p = String(a?._sourcePath || a?.sourceFilePath || '').replace(/\\\\/g, '/').toLowerCase();"
    + " return p.endsWith('/' + " + JSON.stringify(mongDoi) + ") && !!a?.grid?.sheets?.length && !!a?.grid?.viewport; })()",
    { timeoutMilliseconds: 900000, intervalMilliseconds: 500 },
  );
  await session.cdp.waitFor("!document.querySelector('.vno-quick-view-active')",
    { timeoutMilliseconds: 900000, intervalMilliseconds: 500 });
  await nghi(4000);
  const info = JSON.parse(await session.cdp.evaluate(`JSON.stringify((() => {
    const g = window.__vnoAppInstance.adapter.grid; const v = g.viewport; const r = v.getBoundingClientRect();
    return { sheet: g.activeSheet, rows: g.rowCount, cols: g.cols?.length, sh: v.scrollHeight, ch: v.clientHeight,
      x: r.left + r.width / 2, y: r.top + r.height / 2, trs: g.tbody?.children?.length };
  })())`));
  console.log(`tep: ${path.basename(file)} | sheet hang=${info.rows} cot=${info.cols} | scrollHeight=${info.sh} clientHeight=${info.ch} | tr=${info.trs}`);

  for (let lap = 1; lap <= soLap; lap += 1) {
    await session.cdp.evaluate(`(() => { const v = window.__vnoAppInstance.adapter.grid.viewport; v.scrollTop = 0; return true; })()`);
    await nghi(1500);
    await session.cdp.evaluate(`(() => {
      const M = window.__vnoCuon = { frames: [], longtask: [], chay: true };
      let last = performance.now();
      const loop = (t) => { M.frames.push(t - last); last = t; if (M.chay) requestAnimationFrame(loop); };
      requestAnimationFrame((t) => { last = t; requestAnimationFrame(loop); });
      try { M.obs = new PerformanceObserver(l => { for (const e of l.getEntries()) M.longtask.push(e.duration); });
        M.obs.observe({ entryTypes: ['longtask'] }); } catch (_) {}
      return true;
    })()`);
    if (profile) {
      await session.cdp.send("Profiler.enable");
      await session.cdp.send("Profiler.setSamplingInterval", { interval: 200 });
      await session.cdp.send("Profiler.start");
    }
    const t0 = Date.now();
    // Vùng cuộn có thể ngắn (sheet lọc/ẩn nhiều hàng): chạm đáy/đỉnh thì đổi chiều, để cả
    // SO_CUON lần đều là cuộn thật.
    let chieu = 1;
    let truoc = 0;
    let soLanThat = 0;
    for (let i = 0; i < soCuon; i++) {
      await session.cdp.send("Input.dispatchMouseEvent", {
        type: "mouseWheel", x: info.x, y: info.y, deltaX: 0, deltaY: chieu * Math.max(100, info.ch - 40),
      });
      await nghi(nghiMs);
      const [sau, sh] = JSON.parse(await session.cdp.evaluate(
        "(() => { const v = window.__vnoAppInstance.adapter.grid.viewport; return JSON.stringify([v.scrollTop, v.scrollHeight]); })()"));
      if (sau !== truoc) soLanThat += 1;
      if (sau === truoc || (chieu > 0 && sau >= sh - info.ch - 1) || (chieu < 0 && sau <= 0)) chieu = -chieu;
      truoc = sau;
    }
    console.log(`  so lan cuon co dich chuyen that: ${soLanThat}/${soCuon}`);
    await nghi(800);
    const tong = Date.now() - t0;
    let prof = null;
    if (profile) {
      prof = (await session.cdp.send("Profiler.stop", {}, 60000)).result?.profile;
    }
    const bao = JSON.parse(await session.cdp.evaluate(`JSON.stringify((() => {
      const M = window.__vnoCuon; M.chay = false; try { M.obs.disconnect(); } catch (_) {}
      const v = window.__vnoAppInstance.adapter.grid.viewport;
      return { frames: M.frames.slice(1), longtask: M.longtask, top: v.scrollTop };
    })())`));
    console.log(`\n--- LUOT ${lap} (${soCuon} lan cuon, ${tong} ms, scrollTop cuoi=${Math.round(bao.top)}) ---`);
    console.log(thongKe("  khoang cach khung hinh", bao.frames));
    console.log(`  khung > 50 ms: ${bao.frames.filter(x => x > 50).length} | > 100 ms: ${bao.frames.filter(x => x > 100).length}`);
    console.log(thongKe("  longtask", bao.longtask) + ` | tong longtask ${Math.round(bao.longtask.reduce((a, b) => a + b, 0))} ms`);
    if (prof) {
      const self = new Map();
      const dt = prof.timeDeltas || [];
      const byId = new Map(prof.nodes.map(n => [n.id, n]));
      for (let i = 0; i < prof.samples.length; i++) {
        const n = byId.get(prof.samples[i]);
        const cf = n.callFrame;
        const key = `${cf.functionName || "(anon)"} ${path.basename(cf.url || "")}:${cf.lineNumber + 1}`;
        self.set(key, (self.get(key) || 0) + (dt[i] || 0) / 1000);
      }
      const top = [...self.entries()].sort((a, b) => b[1] - a[1]).slice(0, 30);
      console.log("  CPU tu than (ms):");
      for (const [k, ms] of top) console.log(`    ${ms.toFixed(1).padStart(8)}  ${k}`);
      if (shotDir) {
        await mkdir(shotDir, { recursive: true });
        await writeFile(path.join(shotDir, `scroll-lap${lap}.cpuprofile`), JSON.stringify(prof));
      }
    }
  }

  // Dấu vân tay DOM các ô hiển thị tại vài vị trí cố định.
  // Vị trí theo tỉ lệ chiều cao cuộn (0, 1/4, 1/2, đáy) để dùng được cho mọi tệp.
  for (const tiLe of [0, 0.25, 0.5, 1]) {
    const top = Number(await session.cdp.evaluate(`(() => { const v = window.__vnoAppInstance.adapter.grid.viewport;
      v.scrollTop = Math.round((v.scrollHeight - v.clientHeight) * ${tiLe}); return v.scrollTop; })()`));
    await nghi(1500);
    const dom = await session.cdp.evaluate(`(() => {
      const g = window.__vnoAppInstance.adapter.grid; const v = g.viewport; const vr = v.getBoundingClientRect();
      const out = [];
      for (const tr of g.tbody.querySelectorAll('tr')) {
        const r = tr.getBoundingClientRect(); if (r.bottom < vr.top || r.top > vr.bottom) continue;
        for (const td of tr.children) {
          const cs = getComputedStyle(td);
          out.push([tr.dataset.row || '', td.dataset.col || '', td.className, td.textContent, td.getAttribute('style') || '',
            cs.backgroundColor, cs.color, cs.fontWeight, cs.borderBottom, Math.round(r.height)].join('|'));
        }
      }
      return out.join('\\n');
    })()`);
    const hash = crypto.createHash("sha256").update(dom).digest("hex").slice(0, 16);
    console.log(`DOM @scrollTop=${top}: ${dom.split("\n").length} o, sha256=${hash}`);
    if (shotDir) {
      await mkdir(shotDir, { recursive: true });
      await writeFile(path.join(shotDir, `dom-${top}.txt`), dom);
      const shot = await session.cdp.send("Page.captureScreenshot", { format: "png" }, 60000);
      if (shot.result?.data) await writeFile(path.join(shotDir, `shot-${top}.png`), Buffer.from(shot.result.data, "base64"));
    }
  }
} catch (error) {
  console.log("LOI:", String(error?.message || error).slice(0, 600));
} finally {
  await session.close();
}
