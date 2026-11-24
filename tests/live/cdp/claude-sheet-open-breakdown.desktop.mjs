// MỞ TỆP ĐỂ CHỈNH SỬA mất bao lâu, và thời gian đó tiêu vào chặng nào?
//
//   OPEN_FILE=... LAP=3 node --experimental-websocket tests/live/cdp/claude-sheet-open-breakdown.desktop.mjs
//
// Vì sao viết riêng bài này:
//  - App khởi động KHÔNG kèm tệp, nên cài được hai lớp đo TRƯỚC khi việc mở bắt đầu:
//      * phía Python: `VNO_PERF_DEBUG=1` làm `main.py` in các dòng `[VNO Open Perf] <chặng>`;
//      * phía JS: `window.__vnoPerfDebug = true` + `window.__vnoPerfReport` thu các chặng của
//        `parseFods` / `buildSheetPayloadModel` / `_commitWorkbook` / lần vẽ lưới đầu.
//    Nếu mở tệp ngay lúc khởi động (truyền filePath) thì việc mở đã chạy xong trước khi CDP
//    nối được, và `__vnoPerfReport` bị chặn bởi cờ chưa bật → KHÔNG thu được gì.
//  - Mở tệp qua `pywebview.api.open_document_dialog(kind, path)` — hàm này NHẬN đường dẫn nên
//    không cần hộp thoại hệ điều hành (không SendKeys, không điều khiển chuột ngoài CDP).
//  - Chạy NHIỀU LƯỢT trên CÙNG một profile: lượt 1 là khởi động lạnh của LibreOffice (từng
//    làm một đợt đo trước đây sai hẳn — xem ghi chú "warm profile" trong bộ nhớ dự án), các
//    lượt sau mới là con số người dùng gặp hằng ngày.
import { launchApp } from "./session.mjs";

const file = process.env.OPEN_FILE || String.raw`E:\VN OFice\file test\lan\lan01.xlsx`;
const soLap = Number(process.env.LAP || 3);
const nghi = ms => new Promise(r => setTimeout(r, ms));

process.env.VNO_PERF_DEBUG = "1";

const session = await launchApp("sheet", {
  startTimeoutMilliseconds: 300000, readyTimeoutMilliseconds: 300000,
});
try {
  await session.cdp.waitFor(
    "!!window.pywebview?.api?.open_document_dialog && !!window.globalUnoBridge && !!window.__vnoAppInstance?.adapter",
    { timeoutMilliseconds: 120000 },
  );
  console.log(`tep: ${file}`);
  let daDoc = String(session.output || "").length;

  for (let lap = 1; lap <= soLap; lap += 1) {
    // Cài hai lớp đo TRƯỚC khi mở.
    await session.cdp.evaluate(`(() => {
      window.__vnoPerfDebug = true;
      window.__vnoPerfLog = [];
      window.__vnoPerfReport = (ten, ms) => window.__vnoPerfLog.push({ ten, ms: Math.round(ms) });
      window.__moMoc = null;
      window.__moXong = null;
      window.__apiXong = null;
      const bridge = window.globalUnoBridge;
      if (!bridge.__goc_openRealFile) bridge.__goc_openRealFile = bridge.openRealFile;
      bridge.openRealFile = async (kind) => {
        window.__moMoc = performance.now();
        const ket = await window.pywebview.api.open_document_dialog(kind, ${JSON.stringify(file)});
        window.__apiXong = performance.now();
        return ket;
      };
      window.addEventListener("vno:sheet-full-model-ready", () => { window.__moXong = performance.now(); }, { once: true });
      return true;
    })()`);

    const t0 = Date.now();
    // Gọi đúng đường của giao diện (adapter.open) để đi qua mọi bước thật.
    await session.cdp.evaluate("window.__vnoAppInstance.adapter.open()", { timeoutMilliseconds: 1800000 });
    await session.cdp.waitFor("window.__moXong !== null", { timeoutMilliseconds: 1800000, intervalMilliseconds: 250 });
    const tuong = Date.now() - t0;

    const bao = JSON.parse(await session.cdp.evaluate(`JSON.stringify({
      apiMs: Math.round(window.__apiXong - window.__moMoc),
      tongMs: Math.round(window.__moXong - window.__moMoc),
      o: Object.values(window.__vnoAppInstance.adapter.grid?.sheetsData || {}).reduce((t, b) => t + (b?.size || 0), 0),
      sheet: window.__vnoAppInstance.adapter.grid?.sheets?.length || 0,
      chang: window.__vnoPerfLog
    })`, { timeoutMilliseconds: 300000 }));

    console.log(`\n--- LUOT ${lap}${lap === 1 ? " (khoi dong lanh, chi de tham khao)" : ""} ---`);
    console.log(`  tong tu luc bam Mo den khi mo hinh day du xong: ${(bao.tongMs / 1000).toFixed(2)} s`
      + `  (do ngoai: ${(tuong / 1000).toFixed(2)} s)`);
    console.log(`  trong do phia Python (doc tep + soffice + hau xu ly): ${(bao.apiMs / 1000).toFixed(2)} s`
      + `  -> phia JS: ${((bao.tongMs - bao.apiMs) / 1000).toFixed(2)} s`);
    console.log(`  ket qua: ${bao.sheet} sheet, ${bao.o} o co du lieu`);
    // Các chặng phía Python của ĐÚNG lượt này: `session.output` chỉ giữ 30.000 ký tự cuối,
    // nên phải cắt ngay sau mỗi lượt, không để tới cuối mới đọc (lần đầu tôi đọc ở cuối và
    // dòng `soffice_convert` của các lượt trước đã bị trôi ra khỏi bộ đệm).
    const moi = String(session.output || "").slice(daDoc);
    daDoc = String(session.output || "").length;
    // In MỌI dòng chặng của lượt này. Bộ lọc danh sách trắng trước đây giấu mất những chặng
    // CÓ ghi nhật ký nhưng không nằm trong danh sách (`trim_before_overlay`,
    // `build_compact_payload`…), làm tổng các chặng hụt so với tổng thật mà không rõ vì sao.
    const changPython = moi.split(/\r?\n/)
      .filter(l => l.includes("[VNO Open Perf]"))
      .map(l => l.trim());
    if (changPython.length) {
      console.log("  cac chang phia Python trong luot nay:");
      for (const l of changPython) console.log("    " + l.replace("[VNO Open Perf] ", ""));
    }
    if (bao.chang.length) {
      console.log("  cac chang phia JS (chi nhung chang >= 50 ms):");
      for (const c of bao.chang.filter(x => x.ms >= 50).sort((a, b) => b.ms - a.ms)) {
        console.log(`    ${String(c.ms).padStart(7)} ms  ${c.ten}`);
      }
    } else {
      console.log("  (khong thu duoc chang JS nao)");
    }
    await nghi(1500);
  }

  // Các dòng chặng của Python đi qua stdout của tiến trình app.
  const dong = String(session.output || "").split(/\r?\n/).filter(l => l.includes("[VNO Open Perf]"));
  console.log(`\n--- CAC CHANG PHIA PYTHON (${dong.length} dong cuoi cung con trong bo dem) ---`);
  for (const l of dong.slice(-40)) console.log("  " + l.trim());
} catch (error) {
  console.log("LOI:", String(error?.message || error).slice(0, 500));
} finally {
  await session.close();
}
