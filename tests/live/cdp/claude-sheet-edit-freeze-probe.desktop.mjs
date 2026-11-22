// Sửa MỘT ô trong bảng tính rồi theo dõi giao diện có đứng không, đứng bao lâu, lúc nào.
//
//   OPEN_FILE=... PHUT=4 node --experimental-websocket tests/live/cdp/claude-sheet-edit-freeze-probe.desktop.mjs
//
// Cách đo: cài một đồng hồ trong trang ghi lại KHOẢNG CÁCH giữa hai nhịp vẽ liên tiếp.
// Luồng giao diện bị chiếm thì nhịp vẽ ngừng, khoảng cách phình ra đúng bằng thời gian
// người dùng thấy app "đơ". Không đoán theo cảm giác.
import { launchApp } from "./session.mjs";
import { insertText } from "./actions.mjs";

const file = process.env.OPEN_FILE || String.raw`E:\VN OFice\file test\lan\lan01.xlsx`;
const phut = Number(process.env.PHUT || 4);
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
  console.log("mo hinh day du xong");

  // Đồng hồ theo dõi nhịp vẽ.
  await session.cdp.evaluate(`(() => {
    window.__vnoDoDung = { batDau: performance.now(), khoangCach: [], truoc: performance.now() };
    const nhip = () => {
      const bay_gio = performance.now();
      const cach = bay_gio - window.__vnoDoDung.truoc;
      if (cach > 400) window.__vnoDoDung.khoangCach.push({ giay: Math.round((bay_gio - window.__vnoDoDung.batDau) / 100) / 10, dung: Math.round(cach) });
      window.__vnoDoDung.truoc = bay_gio;
      requestAnimationFrame(nhip);
    };
    requestAnimationFrame(nhip);
    return true;
  })()`);

  // Sửa đúng MỘT ô, bằng đường của giao diện (không gọi thẳng API lưu).
  const truocKhiSua = await session.cdp.evaluate(`(() => {
    const a = window.__vnoAppInstance?.adapter;
    return JSON.stringify({ isDirty: !!a?.isDirty, soSheet: a?.grid?.sheets?.length || 0 });
  })()`);
  console.log("truoc khi sua:", truocKhiSua);

  // Sửa ô qua ĐÚNG hàm mà giao diện gọi khi người dùng gõ xong rồi Enter.
  // Bản đầu của tôi gọi `selectCell` rồi gõ phím — không vào được ô nên `isDirty` vẫn
  // false, và phép đo thành vô nghĩa (không có gì bẩn thì tự động phục hồi bỏ qua).
  const t0 = Date.now();
  await session.cdp.evaluate(`(() => {
    const g = window.__vnoAppInstance?.adapter?.grid;
    g?.selectCell?.('B', 2);
    g?.setCellValue?.('B', 2, '123');
    return true;
  })()`);
  await nghi(500);
  const sauKhiSua = await session.cdp.evaluate(`(() => {
    const a = window.__vnoAppInstance?.adapter;
    return JSON.stringify({ isDirty: !!a?.isDirty, msSuaXong: ${Date.now() - t0} });
  })()`);
  console.log("sau khi sua :", sauKhiSua);

  for (let i = 1; i <= phut; i++) {
    await nghi(60000);
    // Trang đang treo thì chính lệnh đọc này cũng phải xếp hàng chờ — cho nó hạn dài,
    // nếu không bài thử chết trước khi đo được cú đứng (đã vấp đúng thế với lan14).
    const bao = await session.cdp.evaluate(`JSON.stringify({
      lanDung: window.__vnoDoDung.khoangCach,
      lauNhat: window.__vnoDoDung.khoangCach.reduce((m, x) => Math.max(m, x.dung), 0),
      chiPhiChup: window.__vnoAppInstance?.autoRecoverManager?._chiPhiChupMs ?? null,
      nhipMs: window.__vnoAppInstance?.autoRecoverManager?._nhipHienTaiMs ?? null
    })`, { timeoutMilliseconds: 300000 });
    const d = JSON.parse(bao);
    console.log(`phut ${i}: so lan dung >0,4 s = ${d.lanDung.length}, lau nhat = ${d.lauNhat} ms`
      + `, chi phi chup = ${d.chiPhiChup} ms, nhip = ${d.nhipMs} ms`);
    if (d.lanDung.length) {
      console.log("   " + d.lanDung.map(x => `giay ${x.giay}: dung ${x.dung} ms`).join(" | "));
    }
  }
} catch (error) {
  console.log("LOI:", String(error?.message || error).slice(0, 300));
} finally {
  await session.close();
}
