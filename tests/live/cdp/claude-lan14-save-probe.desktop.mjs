// lan14 (33.642 hàng) có LƯU được trong app thật không, và mất bao lâu?
//
// Bộ rà hàng loạt báo FAIL hai kiểu khác nhau: lần đầu "globalUnoBridge undefined" sau
// 306 s, lần sau lưu ra tệp 6,9 MB rồi treo. Bài này tách riêng từng bước để biết bước
// nào hỏng, không qua bộ rà.
//
//   OUT=<đường dẫn .xlsx> node --experimental-websocket tests/live/cdp/claude-lan14-save-probe.desktop.mjs
import { stat } from "node:fs/promises";
import { launchApp } from "./session.mjs";

const input = process.env.IN || String.raw`E:\VN OFice\file test\lan\lan14.xlsx`;
const output = process.env.OUT || String.raw`C:\Windows\Temp\lan14-probe.xlsx`;
const moc = Date.now();
const ghi = (buoc, extra = "") => console.log(`[${String(Date.now() - moc).padStart(7)} ms] ${buoc}${extra ? " " + extra : ""}`);

const session = await launchApp("sheet", {
  filePath: input, startTimeoutMilliseconds: 600000, readyTimeoutMilliseconds: 600000,
});
ghi("app san sang");
try {
  // Phải đợi ĐÚNG tệp: điều kiện đầu của tôi chỉ hỏi "có sheet nào chưa" nên sổ trắng
  // mặc định cũng thỏa, và bài thử đo nhầm tài liệu rỗng.
  const mongDoi = input.replace(/\\/g, "/").toLowerCase();
  await session.cdp.waitFor(
    "(() => { const a = window.__vnoAppInstance?.adapter;"
    + " const p = String(a?._sourcePath || a?.sourceFilePath || '').replace(/\\\\/g, '/').toLowerCase();"
    + " return p === " + JSON.stringify(mongDoi) + " && !!a?.grid?.sheets?.length; })()",
    { timeoutMilliseconds: 900000, intervalMilliseconds: 500 },
  );
  const trangThai = await session.cdp.evaluate(`(() => {
    const a = window.__vnoAppInstance?.adapter;
    return JSON.stringify({
      soSheet: a?.grid?.sheets?.length || 0,
      sheetDangMo: a?.grid?.activeSheet || null,
      duongDan: a?._sourcePath || a?.sourceFilePath || "",
      coBridge: typeof globalThis.globalUnoBridge,
      coHamLuu: typeof globalThis.globalUnoBridge?.saveRealFileInPlace
    });
  })()`);
  ghi("mo hinh day du xong", trangThai);

  // Đánh dấu đã sửa để đi ĐÚNG đường lưu thật, không phải chép lại gói nguồn.
  await session.cdp.evaluate("(() => { const a = window.__vnoAppInstance?.adapter; if (a) a.isDirty = true; return true; })()");

  const t0 = Date.now();
  // Đúng hàm mà bộ rà dùng. Bản đầu của tôi gọi `contentForExport` không tồn tại nên
  // nội dung rỗng và tệp lưu ra chỉ 0,5 MB — số liệu vô nghĩa.
  const noiDung = await session.cdp.evaluate(
    "(() => { window.__vnoAuditContent = window.__vnoAppInstance.adapter.serializeToFods();"
    + " if (typeof window.__vnoAuditContent !== 'string' || !window.__vnoAuditContent.trim()) throw new Error('noi dung rong');"
    + " return window.__vnoAuditContent.length; })()",
    { timeoutMilliseconds: 1800000 },
  );
  ghi("dung noi dung de luu", `${noiDung} ky tu, ${Date.now() - t0} ms`);

  const conBridge = await session.cdp.evaluate("typeof globalThis.globalUnoBridge?.saveRealFileInPlace");
  ghi("kiem lai bridge truoc khi luu", String(conBridge));

  const t1 = Date.now();
  const ketQua = await session.cdp.evaluate(
    "globalThis.globalUnoBridge.saveRealFileInPlace('sheet', window.__vnoAuditContent, "
    + JSON.stringify(output) + ", " + JSON.stringify(input) + ")",
    { timeoutMilliseconds: 1800000 },
  );
  ghi("luu xong", JSON.stringify(ketQua)?.slice(0, 300));
  const st = await stat(output).catch(() => null);
  ghi("tep ket qua", st ? `${(st.size / 1048576).toFixed(1)} MB` : "KHONG CO");
} catch (error) {
  ghi("LOI", String(error?.message || error).slice(0, 400));
} finally {
  await session.close();
  ghi("dong app");
}
