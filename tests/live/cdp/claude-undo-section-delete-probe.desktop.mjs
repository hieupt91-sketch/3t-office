/**
 * Vé P3 — bài thử hẹp: vì sao `writer.section.delete` bị ma trận hoàn tác chấm
 * "Undo (Ctrl+Z) không khôi phục trạng thái ban đầu".
 *
 * Sao y ĐÚNG thiết lập của `writer-undo-matrix-full.desktop.mjs` cho lệnh này
 * (`SPECIAL_SETUP["writer.section.delete"]`: initialHtml + select + initSection) và in
 * NGUYÊN VĂN mọi trường lệch giữa "trước lệnh" và "sau Undo".
 *
 * Chạy: node --experimental-websocket tests/live/cdp/claude-undo-section-delete-probe.desktop.mjs
 */

import { launchApp } from "./session.mjs";
import { press, sleep } from "./actions.mjs";

const INITIAL_HTML = '<p>Doan 1</p><div class="vno-section-break" data-vno-section-break="nextPage" data-vno-section-id="section-2"></div><p>Doan 2</p>';
const SELECT = "p:last-of-type";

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
    // Ngoài những trường ma trận so, in thêm phần nội bộ của mục để thấy ảnh chụp giữ gì
    _activeSectionId: adapter?.activeSectionId ?? null,
    _sectionPageSetups: JSON.stringify(adapter?.sectionPageSetups || {}),
    _sectionSequence: adapter?._sectionSequence ?? null,
    _lastKnownSectionId: adapter?._lastKnownSectionId ?? null
  });
})()`;

const KHOA_MA_TRAN = ["html", "pageColor", "watermark", "pageBorder", "columns", "lineNumbers",
  "comments", "theme", "pageSetup", "sectionHeadersFooters", "headerHtml", "footerHtml", "shapes"];
const KHOA_NOI_BO = ["_activeSectionId", "_sectionPageSetups", "_sectionSequence", "_lastKnownSectionId"];

function truongLech(a, b, khoa) {
  return khoa.filter(k => JSON.stringify(a[k]) !== JSON.stringify(b[k]));
}

async function chup(cdp) {
  // Chờ dàn trang ổn định (trường NUMPAGES là giá trị suy ra theo debounce — vé P2)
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

function inLech(ten, a, b, khoa) {
  const lech = truongLech(a, b, khoa);
  if (!lech.length) {
    console.log(`   ${ten}: KHỚP toàn bộ`);
    return lech;
  }
  console.log(`   ${ten}: LỆCH ở ${lech.join(", ")}`);
  for (const k of lech) {
    console.log(`      ${k} | A = ${JSON.stringify(String(a[k] ?? "(null)"))}`);
    console.log(`      ${k} | B = ${JSON.stringify(String(b[k] ?? "(null)"))}`);
  }
  return lech;
}

async function main() {
  const session = await launchApp("writer", { localAppData: process.env.VNO_CDP_LOCALAPPDATA });
  try {
    const { cdp } = session;
    await sleep(2000);

    // NGỮ CẢNH SỐNG CÒN: ma trận chạy `writer.footer.insert` (lệnh 216) TRƯỚC lệnh này (221)
    // và không bao giờ xoá `footerDom`, nên chân trang luôn có trường `NUMPAGES`. Không có
    // bước này thì chân trang rỗng, không có trường nào để lệch, và bài thử ĐẠT giả.
    await cdp.evaluate(`window.__vnoGlobalCommandBus.execute("writer.footer.insert", null)`);
    await sleep(800);

    // Reset adapter giống hệt ma trận
    await cdp.evaluate(`(() => {
      const adapter = window.__vnoAppInstance?.adapter;
      if (!adapter) return;
      adapter.columns = { count: 1, gap: 10, rule: false };
      adapter.sectionPageSetups = {};
      adapter.sectionHeadersFooters = {};
      adapter.activeSectionId = "section-1";
      adapter._sectionSequence = 1;
      adapter.watermark = null;
      adapter.pageColor = "transparent";
      adapter.pageBorder = { enabled: false };
      adapter.lineNumbers = { enabled: false, countBy: 1, restart: "continuous" };
      adapter.comments = [];
      adapter.citationSources = [];
      adapter.citationStyle = "apa";
      adapter.mailMergeData = null;
      adapter._applyPageSetup?.();
      adapter._applyColumnsCore?.();
    })()`);

    // Chuẩn bị tài liệu mẫu: y hệt nhánh `setup.initialHtml` + `initSection` của ma trận
    await cdp.evaluate(`(() => {
      const body = document.querySelector('.vno-writer-body');
      body.focus();
      body.innerHTML = ${JSON.stringify(INITIAL_HTML)};
      const adapter = window.__vnoAppInstance?.adapter;
      if (adapter) {
        adapter.sectionPageSetups = {
          "section-1": JSON.parse(JSON.stringify(adapter.pageSetup || {})),
          "section-2": JSON.parse(JSON.stringify(adapter.pageSetup || {}))
        };
        adapter.activeSectionId = "section-2";
        adapter._applyColumns?.();
      }
      const target = body.querySelector(${JSON.stringify(SELECT)}) || body;
      const range = document.createRange();
      range.selectNodeContents(target);
      const sel = window.getSelection();
      sel.removeAllRanges();
      sel.addRange(range);
      // Đúng việc ứng dụng làm khi nạp tài liệu (xem DAN_TRANG_CHO_TAI_LIEU_MOI trong ma trận).
      // Đặt BO_DAN_TRANG=1 để bỏ dòng này và tái hiện lại lỗi phép đo cũ ("trước lệnh" giữ
      // số trang của tài liệu thuộc lệnh trước).
      ${process.env.BO_DAN_TRANG ? "" : "window.__vnoAppInstance?.adapter?._recomputeLivePagination?.();"}
      window.__vnoAppInstance?.adapter?.clearUndoRedo?.();
    })()`);
    await sleep(150);

    const truocLenh = await chup(cdp);
    // Ảnh chụp mà clearUndoRedo() vừa chốt làm mốc hoàn tác
    const mocHoanTac = await cdp.evaluate(`(() => {
      const s = window.__vnoAppInstance?.adapter?._lastSnapshot;
      if (!s) return "(khong co _lastSnapshot)";
      return JSON.stringify({
        description: s.description,
        activeSectionId: s.activeSectionId,
        sectionPageSetups: Object.keys(s.sectionPageSetups || {}),
        sectionHeadersFooters: Object.keys(s.sectionHeadersFooters || {}),
        sectionSequence: s.sectionSequence,
        bodyHtml: s.bodyHtml
      });
    })()`);

    const busRes = await cdp.evaluate(`window.__vnoGlobalCommandBus.execute("writer.section.delete", null)`);
    await sleep(250);
    const sauApDung = await chup(cdp);

    await cdp.evaluate("document.querySelector('.vno-writer-body').focus()");
    await press(cdp, "z", { ctrl: true });
    await sleep(300);
    const sauUndo = await chup(cdp);

    await cdp.evaluate("document.querySelector('.vno-writer-body').focus()");
    await press(cdp, "y", { ctrl: true });
    await sleep(300);
    const sauRedo = await chup(cdp);

    console.log("CommandBus trả về:", JSON.stringify(busRes));
    console.log("");
    console.log("_lastSnapshot ngay sau clearUndoRedo():");
    console.log("   " + mocHoanTac);
    console.log("");
    console.log("--- Các trường MA TRẬN so sánh ---");
    inLech("trước lệnh (A) vs sau áp dụng (B)", truocLenh, sauApDung, KHOA_MA_TRAN);
    console.log("");
    inLech("trước lệnh (A) vs sau UNDO (B)   <<< chỗ ma trận chấm FAIL", truocLenh, sauUndo, KHOA_MA_TRAN);
    console.log("");
    inLech("sau áp dụng (A) vs sau REDO (B)", sauApDung, sauRedo, KHOA_MA_TRAN);
    console.log("");
    console.log("--- Trạng thái NỘI BỘ của mục (ma trận không so, in để chẩn đoán) ---");
    for (const [ten, s] of [["trước lệnh", truocLenh], ["sau áp dụng", sauApDung], ["sau Undo", sauUndo], ["sau Redo", sauRedo]]) {
      console.log(`   ${ten.padEnd(12)} ` + KHOA_NOI_BO.map(k => `${k}=${JSON.stringify(s[k])}`).join(" | "));
    }
    console.log("");
    console.log("--- Con trỏ ---");
    for (const [ten, s] of [["trước lệnh", truocLenh], ["sau áp dụng", sauApDung], ["sau Undo", sauUndo], ["sau Redo", sauRedo]]) {
      console.log(`   ${ten.padEnd(12)} inBody=${s.inBody} offset=${s.offset}`);
    }
  } finally {
    await session.close();
  }
}

main().catch(err => { console.error(err); process.exit(1); });
