/**
 * Vé P3 — CÂU HỎI QUYẾT ĐỊNH: người dùng thật có thấy lỗi không?
 *
 * Ma trận chấm `writer.section.delete` là FAIL ở nhánh Undo. Trước khi kết luận "bộ kiểm sai,
 * app đúng" — con đường ngắn nhất tới một PASS giả — bài này đi ĐÚNG luồng người dùng thật,
 * không dùng bất kỳ lối tắt nào của bộ kiểm (không gán `body.innerHTML`, không đặt tay
 * `sectionPageSetups`, không gọi `_applyColumns()`, không `clearUndoRedo()`):
 *
 *   gõ chữ thật → bấm nút ribbon "Chân trang" → gõ chữ thật → bấm nút ribbon "Ngắt mục —
 *   Trang kế tiếp" → bấm nút ribbon "Xóa ngắt mục" → bấm Ctrl+Z thật
 *
 * rồi so ĐÚNG những trường mà ma trận so, giữa "trước khi xoá" và "sau Ctrl+Z". Có chụp ảnh
 * từng bước để xem bằng mắt (chân trang hiện "Trang 1 / 1" hay "Trang 1 / 2").
 *
 * Chạy: node --experimental-websocket tests/live/cdp/claude-section-delete-user-flow.desktop.mjs
 * Ảnh:  đặt SCREENSHOT_DIR=<thư mục> để lưu ảnh.
 */

import { mkdir, writeFile } from "node:fs/promises";
import path from "node:path";
import { launchApp } from "./session.mjs";
import { insertText, press, sleep } from "./actions.mjs";

const GET_DOC_STATE_EXPR = `(() => {
  const body = document.querySelector('.vno-writer-body');
  if (!body) return JSON.stringify({ html: '', inBody: false, offset: null });
  const clone = body.cloneNode(true);
  clone.querySelectorAll('[class*="vno-spelling-"]').forEach(el => {
    while (el.firstChild) el.parentNode.insertBefore(el.firstChild, el);
    el.remove();
  });
  clone.querySelectorAll('[class*="vno-caret"]').forEach(el => el.remove());
  clone.querySelectorAll('.vno-heading-collapse-btn').forEach(el => el.remove());
  clone.querySelectorAll('[data-vno-auto-page-gap]').forEach(el => el.remove());
  clone.querySelectorAll('span[data-vno-format-mark]').forEach(el => {
    while (el.firstChild) el.parentNode.insertBefore(el.firstChild, el);
    el.remove();
  });
  clone.querySelectorAll('*').forEach(el => {
    Array.from(el.attributes).forEach(attr => {
      if (attr.name.startsWith('data-vno-spelling') || attr.name.startsWith('vno-spelling') || attr.name === 'data-vno-caret') {
        el.removeAttribute(attr.name);
      }
    });
  });
  const sel = window.getSelection();
  const range = sel?.rangeCount ? sel.getRangeAt(0) : null;
  let offset = null;
  const inBody = Boolean(range && body.contains(range.startContainer));
  if (inBody) {
    const prefix = document.createRange();
    prefix.selectNodeContents(body);
    prefix.setEnd(range.startContainer, range.startOffset);
    offset = prefix.toString().length;
  }
  const adapter = window.__vnoAppInstance?.adapter;
  return JSON.stringify({
    html: clone.innerHTML.trim(),
    inBody,
    offset,
    pageColor: adapter?.pageColor || 'transparent',
    watermark: adapter?.watermark || null,
    pageBorder: adapter?.pageBorder ? JSON.stringify(adapter.pageBorder) : null,
    columns: adapter?.columns ? JSON.stringify(adapter.columns) : null,
    lineNumbers: adapter?.lineNumbers ? JSON.stringify(adapter.lineNumbers) : null,
    comments: adapter?.comments ? JSON.stringify(adapter.comments) : '[]',
    theme: adapter?.documentTheme || 'office',
    pageSetup: adapter?.pageSetup ? JSON.stringify(adapter.pageSetup) : null,
    sectionHeadersFooters: adapter?.sectionHeadersFooters ? JSON.stringify(adapter.sectionHeadersFooters) : '{}',
    headerHtml: adapter?.headerDom ? adapter.headerDom.innerHTML : null,
    footerHtml: adapter?.footerDom ? adapter.footerDom.innerHTML : null,
    shapes: adapter?.shapes ? JSON.stringify(adapter.shapes) : '[]',
    _activeSectionId: adapter?.activeSectionId ?? null,
    _sectionPageSetups: JSON.stringify(adapter?.sectionPageSetups || {}),
    _sectionSequence: adapter?._sectionSequence ?? null,
    _livePageCount: adapter?._livePageCount ?? null
  });
})()`;

// Y HỆT danh sách trường mà `writer-undo-matrix-full.desktop.mjs` so sánh.
const KHOA_MA_TRAN = ["html", "pageColor", "watermark", "pageBorder", "columns", "lineNumbers",
  "comments", "theme", "pageSetup", "sectionHeadersFooters", "headerHtml", "footerHtml", "shapes"];

async function chup(cdp) {
  const moc = Date.now();
  while (Date.now() - moc < 3000) {
    const dangCho = await cdp.evaluate(`(() => {
      const a = window.__vnoAppInstance?.adapter;
      return Boolean(a && (a._paginationDebounceTimer || a._paginating));
    })()`);
    if (!dangCho) break;
    await sleep(60);
  }
  return JSON.parse(await cdp.evaluate(GET_DOC_STATE_EXPR));
}

function soNumpages(html) {
  const m = /data-vno-field="NUMPAGES"[^>]*>([^<]*)</.exec(String(html || ""));
  return m ? m[1] : "(không có trường)";
}

/** Click chuột THẬT (CDP Input) vào giữa phần tử khớp selector. Không SendKeys, không .click(). */
async function clickThat(cdp, sel) {
  const diem = await cdp.evaluate(`(() => {
    const el = document.querySelector(${JSON.stringify(sel)});
    if (!el) return null;
    const r = el.getBoundingClientRect();
    if (!r.width || !r.height) return null;
    return JSON.stringify({ x: r.left + r.width / 2, y: r.top + r.height / 2 });
  })()`);
  if (!diem) return false;
  const { x, y } = JSON.parse(diem);
  await cdp.send("Input.dispatchMouseEvent", { type: "mousePressed", x, y, button: "left", buttons: 1, clickCount: 1 });
  await cdp.send("Input.dispatchMouseEvent", { type: "mouseReleased", x, y, button: "left", buttons: 0, clickCount: 1 });
  await sleep(450);
  return true;
}

/**
 * Bấm đúng nút trên ribbon theo đường người dùng thật: mở tab → (mở dropdown nếu cần) →
 * click bằng chuột thật. `duong` = { tab, dropdown? } lấy từ `apps/writer/writer-ribbon.js`.
 */
async function bamNutRibbon(cdp, commandId, duong) {
  if (!await clickThat(cdp, `.vno-ribbon-tab[data-tab-id="${duong.tab}"]`)) {
    return { cach: "KHONG_MO_DUOC_TAB " + duong.tab, ok: false };
  }
  if (duong.dropdown) {
    if (!await clickThat(cdp, `[data-dropdown-toggle="${duong.dropdown}"]`)) {
      return { cach: "KHONG_MO_DUOC_DROPDOWN " + duong.dropdown, ok: false };
    }
  }
  if (!await clickThat(cdp, `[data-command-id="${commandId}"]`)) {
    return { cach: "KHONG_THAY_NUT " + commandId, ok: false };
  }
  await sleep(300);
  return {
    cach: `tab "${duong.tab}"` + (duong.dropdown ? ` → dropdown "${duong.dropdown}"` : "") + ` → nút "${commandId}" (click chuột thật)`,
    ok: true
  };
}

async function main() {
  const session = await launchApp("writer", { localAppData: process.env.VNO_CDP_LOCALAPPDATA });
  const anhDir = process.env.SCREENSHOT_DIR;
  if (anhDir) await mkdir(anhDir, { recursive: true });
  const chupAnh = async (ten) => {
    if (!anhDir) return;
    const png = await session.cdp.send("Page.captureScreenshot", { format: "png", captureBeyondViewport: false });
    await writeFile(path.join(anhDir, ten + ".png"), Buffer.from((png.result || png).data, "base64"));
  };

  try {
    const { cdp } = session;
    await sleep(2000);

    // 1) Gõ chữ thật vào tài liệu trắng
    await cdp.evaluate("document.querySelector('.vno-writer-body').focus()");
    await insertText(cdp, "Doan mot cua tai lieu.");
    await sleep(400);

    // 2) Bấm nút ribbon "Chân trang" (chèn chân trang có trường Trang X / N)
    const nutChanTrang = await bamNutRibbon(cdp, "writer.footer.insert", { tab: "insert" });
    console.log("Chèn chân trang:", nutChanTrang.cach);
    await sleep(800);
    const sauChanTrang = await chup(cdp);
    console.log("   chân trang:", sauChanTrang.footerHtml);
    await chupAnh("1-sau-chen-chan-trang");

    // 3) Quay lại thân bài, gõ thêm chữ thật
    await cdp.evaluate(`(() => {
      const body = document.querySelector('.vno-writer-body');
      body.focus();
      const last = body.lastElementChild || body;
      const r = document.createRange();
      r.selectNodeContents(last);
      r.collapse(false);
      const s = window.getSelection(); s.removeAllRanges(); s.addRange(r);
    })()`);
    await sleep(200);
    await insertText(cdp, " Them chu truoc khi ngat muc.");
    await sleep(400);

    // 4) Bấm nút ribbon "Ngắt mục — Trang kế tiếp"
    const nutNgatMuc = await bamNutRibbon(cdp, "writer.section.nextPage", { tab: "layout", dropdown: "writer.layout.breaks" });
    console.log("Chèn ngắt mục:", nutNgatMuc.cach);
    await sleep(800);
    // CỐ Ý không gõ thêm sau dấu ngắt mục: sau khi bấm nút ribbon tiêu điểm còn ở nút, nên
    // `Input.insertText` rơi vào một text node trần ngoài mọi khối và tự tạo ra một lệch DOM
    // của riêng bài thử (đã vấp một lần). Dấu ngắt mục tự sinh mục rỗng là đủ cho phép thử.

    const truocKhiXoa = await chup(cdp);
    await chupAnh("2-truoc-khi-xoa-ngat-muc");
    console.log("");
    console.log("TRƯỚC KHI XOÁ: số trang =", truocKhiXoa._livePageCount,
      "| NUMPAGES trên chân trang =", soNumpages(truocKhiXoa.footerHtml));
    console.log("   mục:", truocKhiXoa._activeSectionId, "| các mục:", Object.keys(JSON.parse(truocKhiXoa._sectionPageSetups)).join(", "));

    // 5) Bấm nút ribbon "Xóa ngắt mục"
    const nutXoa = await bamNutRibbon(cdp, "writer.section.delete", { tab: "layout", dropdown: "writer.layout.sectionOptions" });
    console.log("Xoá ngắt mục:", nutXoa.cach);
    await sleep(800);
    const sauKhiXoa = await chup(cdp);
    await chupAnh("3-sau-khi-xoa-ngat-muc");
    console.log("SAU KHI XOÁ : số trang =", sauKhiXoa._livePageCount,
      "| NUMPAGES =", soNumpages(sauKhiXoa.footerHtml));

    // 6) Bấm Ctrl+Z THẬT
    await cdp.evaluate("document.querySelector('.vno-writer-body').focus()");
    await press(cdp, "z", { ctrl: true });
    await sleep(800);
    const sauUndo = await chup(cdp);
    await chupAnh("4-sau-ctrl-z");
    console.log("SAU CTRL+Z  : số trang =", sauUndo._livePageCount,
      "| NUMPAGES =", soNumpages(sauUndo.footerHtml));
    console.log("   mục:", sauUndo._activeSectionId, "| các mục:", Object.keys(JSON.parse(sauUndo._sectionPageSetups)).join(", "));

    // 7) So ĐÚNG những trường ma trận so, giữa "trước khi xoá" và "sau Ctrl+Z"
    console.log("");
    console.log("=== KẾT LUẬN: so 13 trường ma trận, 'trước khi xoá' vs 'sau Ctrl+Z' ===");
    const lech = KHOA_MA_TRAN.filter(k => JSON.stringify(truocKhiXoa[k]) !== JSON.stringify(sauUndo[k]));
    if (!lech.length) {
      console.log("KHỚP TOÀN BỘ 13/13 trường — người dùng thật KHÔNG thấy lỗi ở luồng này.");
    } else {
      console.log("LỆCH ở: " + lech.join(", ") + " — người dùng thật CÓ thấy lỗi.");
      for (const k of lech) {
        console.log(`   ${k} | trước khi xoá = ${JSON.stringify(String(truocKhiXoa[k] ?? "(null)"))}`);
        console.log(`   ${k} | sau Ctrl+Z    = ${JSON.stringify(String(sauUndo[k] ?? "(null)"))}`);
      }
    }
    if (anhDir) {
      await writeFile(path.join(anhDir, "trang-thai-day-du.json"),
        JSON.stringify({ truocKhiXoa, sauKhiXoa, sauUndo }, null, 1), "utf8");
    }
    // Ctrl+Y để trọn chu trình
    await cdp.evaluate("document.querySelector('.vno-writer-body').focus()");
    await press(cdp, "y", { ctrl: true });
    await sleep(800);
    const sauRedo = await chup(cdp);
    await chupAnh("5-sau-ctrl-y");
    const lechRedo = KHOA_MA_TRAN.filter(k => JSON.stringify(sauKhiXoa[k]) !== JSON.stringify(sauRedo[k]));
    console.log("Ctrl+Y: " + (lechRedo.length ? "LỆCH ở " + lechRedo.join(", ") : "KHỚP TOÀN BỘ 13/13"));
  } finally {
    await session.close();
  }
}

main().catch(err => { console.error(err); process.exit(1); });
