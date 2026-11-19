// Vì sao Redo của NGẮT MỤC/NGẮT CỘT bị coi là không tái lập được trạng thái?
//
// Giả thuyết: Redo khôi phục HTML nhưng KHÔNG chạy lại phân trang, nên ảnh chụp ngay
// sau Redo khác ảnh chụp sau khi áp dụng. Nếu chờ thêm một nhịp mà khớp thì đó là
// chuyện chờ bố cục; nếu chờ bao lâu cũng không khớp thì là lỗi thật, người dùng nhìn
// thấy tài liệu sai bố cục sau Ctrl+Y.
//
//   node --experimental-websocket tests/live/cdp/claude-undo-pagebreak-probe.desktop.mjs
import { launchApp } from "./session.mjs";
import { insertText, press } from "./actions.mjs";

const LENH = process.env.LENH
  ? process.env.LENH.split(",")
  : ["writer.section.continuous", "writer.section.nextPage", "writer.break.column", "writer.section.evenPage"];

const CHUP = `(() => {
  const body = document.querySelector('.vno-writer-body');
  if (!body) return JSON.stringify({ html: "", trang: 0 });
  const clone = body.cloneNode(true);
  clone.querySelectorAll('[class*="vno-spelling-"]').forEach(el => {
    while (el.firstChild) el.parentNode.insertBefore(el.firstChild, el);
    el.remove();
  });
  clone.querySelectorAll('[class*="vno-caret"]').forEach(el => el.remove());
  clone.querySelectorAll('.vno-heading-collapse-btn').forEach(el => el.remove());
  clone.querySelectorAll('[data-vno-auto-page-gap]').forEach(el => el.remove());
  // So ĐÚNG những trường mà bộ ma trận so, không chỉ HTML: lỗi có thể nằm ở trạng thái
  // bên lề (mục, đầu/chân trang, cột) chứ không ở nội dung.
  const a = window.__vnoAppInstance?.adapter;
  return JSON.stringify({
    html: clone.innerHTML.trim(),
    trang: document.querySelectorAll('.vno-writer-page').length,
    dai: clone.innerHTML.trim().length,
    columns: a?.columns ? JSON.stringify(a.columns) : null,
    pageSetup: a?.pageSetup ? JSON.stringify(a.pageSetup) : null,
    sectionHeadersFooters: a?.sectionHeadersFooters ? JSON.stringify(a.sectionHeadersFooters) : '{}',
    sectionPageSetups: a?.sectionPageSetups ? JSON.stringify(a.sectionPageSetups) : '{}',
    activeSectionId: a?.activeSectionId || null,
    conTro: (() => {
      const sel = window.getSelection();
      if (!sel || !sel.anchorNode || !body.contains(sel.anchorNode)) return "ngoai than bai";
      const r = document.createRange();
      r.selectNodeContents(body);
      r.setEnd(sel.anchorNode, sel.anchorOffset);
      const truoc = r.toString().length;
      let node = sel.anchorNode.nodeType === 3 ? sel.anchorNode.parentElement : sel.anchorNode;
      const sec = node?.closest?.('.vno-section-content');
      return 'offset=' + truoc + ' trongMuc=' + (sec && sec.getAttribute('data-vno-section-id') || '-');
    })(),
    headerHtml: a?.headerDom ? a.headerDom.innerHTML : null,
    footerHtml: a?.footerDom ? a.footerDom.innerHTML : null
  });
})()`;

const TRUONG = ["html", "columns", "pageSetup", "sectionHeadersFooters", "sectionPageSetups",
  "activeSectionId", "headerHtml", "footerHtml"];

function lechO(a, b) {
  return TRUONG.filter(k => JSON.stringify(a?.[k]) !== JSON.stringify(b?.[k]));
}

const session = await launchApp("writer", { startTimeoutMilliseconds: 300000, readyTimeoutMilliseconds: 300000 });
const nghi = ms => new Promise(r => setTimeout(r, ms));

try {
  await session.cdp.evaluate(`(() => {
    const body = document.querySelector('.vno-writer-body');
    body.focus();
    const sel = window.getSelection();
    const p = body.querySelector('p') || body.firstElementChild || body;
    const range = document.createRange();
    range.selectNodeContents(p);
    range.collapse(false);
    sel.removeAllRanges();
    sel.addRange(range);
    return true;
  })()`);

  for (const lenh of LENH) {
    // Giống hệt bộ ma trận: gõ chữ thật, đặt con trỏ, xóa lịch sử hoàn tác, rồi gọi
    // qua CommandBus. Bản đầu của tôi gọi `adapter.executeCommand` (không có thật) trên
    // tài liệu RỖNG nên không lệnh nào chạy và mọi thứ "khớp" một cách vô nghĩa.
    await session.cdp.evaluate(`(() => {
      const body = document.querySelector('.vno-writer-body');
      body.innerHTML = '<p><br></p>';
      body.focus();
      return true;
    })()`);
    await nghi(150);
    // RONG=1: tài liệu TRỐNG, đúng như bộ ma trận chạy bốn lệnh ngắt mục/ngắt cột (chúng
    // không có SPECIAL_SETUP nên thân bài chỉ là `<p><br></p>`, con trỏ ở đầu). Bài thử
    // trước của tôi gõ chữ trước nên KHÔNG tái hiện được ngữ cảnh thật.
    if (process.env.RONG !== "1") {
      await insertText(session.cdp, "Xin chao the gioi");
      await nghi(200);
    }
    await session.cdp.evaluate(`(() => {
      const body = document.querySelector('.vno-writer-body');
      body.focus();
      const range = document.createRange();
      if (${process.env.RONG === "1"}) {
        const p = body.querySelector('p') || body;
        range.selectNodeContents(p);
        range.collapse(true);
      } else {
        range.selectNodeContents(body);
      }
      const sel = window.getSelection();
      sel.removeAllRanges();
      sel.addRange(range);
      window.__vnoAppInstance?.adapter?.clearUndoRedo?.();
      return true;
    })()`);
    await nghi(200);
    // CHANTRANG=1: đặt sẵn chân trang. Bộ ma trận chạy 257 lệnh liên tiếp nên tới lượt
    // các lệnh ngắt mục thì tài liệu ĐÃ CÓ chân trang từ lệnh trước; bài thử trước của
    // tôi chạy trên chân trang rỗng nên không tái hiện được chỗ lệch `footerHtml`.
    if (process.env.CHANTRANG === "1") {
      await session.cdp.evaluate(`(() => {
        const a = window.__vnoAppInstance?.adapter;
        if (a?.footerDom) a.footerDom.innerHTML = '<p>Chan trang thu nghiem</p>';
        if (a?.headerDom) a.headerDom.innerHTML = '<p>Dau trang thu nghiem</p>';
        a?.recordSnapshot?.('dat chan trang');
        return true;
      })()`);
      await nghi(300);
    }
    const truocKhiChay = JSON.parse(await session.cdp.evaluate(CHUP));
    await session.cdp.evaluate(`window.__vnoGlobalCommandBus.execute(${JSON.stringify(lenh)}, {})`);
    await nghi(800);
    const sauApDung = JSON.parse(await session.cdp.evaluate(CHUP));
    const danhDau = await session.cdp.evaluate(`(() => {
      const a = window.__vnoAppInstance?.adapter;
      return JSON.stringify({
        trongAnhChupCuoi: a?._lastSnapshot?.selection ?? null,
        soBuocHoanTac: a?.undoStack?.length ?? -1,
        soBuocLamLai: a?.redoStack?.length ?? -1
      });
    })()`);
    console.log(`  danh dau con tro trong anh chup: ${danhDau}`);

    // Dùng PHÍM THẬT như bộ ma trận (Ctrl+Z / Ctrl+Y), không gọi hàm trực tiếp: gọi hàm
    // thì đường nào cũng khớp, nên không tái hiện được lỗi bộ ma trận báo.
    await session.cdp.evaluate("document.querySelector('.vno-writer-body').focus()");
    await press(session.cdp, "z", { ctrl: true });
    await nghi(300);
    const sauUndo = JSON.parse(await session.cdp.evaluate(CHUP));

    await session.cdp.evaluate("document.querySelector('.vno-writer-body').focus()");
    await press(session.cdp, "y", { ctrl: true });
    await nghi(300);
    const ngaySauRedo = JSON.parse(await session.cdp.evaluate(CHUP));
    await nghi(1500);
    const choMotNhip = JSON.parse(await session.cdp.evaluate(CHUP));
    await nghi(4000);
    const choLau = JSON.parse(await session.cdp.evaluate(CHUP));

    const khop = (a, b) => lechO(a, b).length === 0;
    console.log(`${lenh}`);
    console.log(`  truoc khi chay: ${truocKhiChay.dai} ky tu, ${truocKhiChay.trang} trang`);
    console.log(`  sau ap dung : ${sauApDung.dai} ky tu, ${sauApDung.trang} trang`
      + `  (lenh co doi gi khong: ${truocKhiChay.html !== sauApDung.html})`);
    console.log(`  sau undo    : ${sauUndo.dai} ky tu, ${sauUndo.trang} trang  (khac ap dung: ${!khop(sauUndo, sauApDung)})`);
    console.log(`  con tro     : ap dung [${sauApDung.conTro}] | redo [${choLau.conTro}]`);
    console.log(`  muc dang chon: ap dung [${sauApDung.activeSectionId}] | redo [${choLau.activeSectionId}]`);
    console.log(`  ngay sau redo: ${ngaySauRedo.dai} ky tu, ${ngaySauRedo.trang} trang  -> khop ap dung? ${khop(ngaySauRedo, sauApDung)}`);
    console.log(`  cho 1,5 giay : ${choMotNhip.dai} ky tu, ${choMotNhip.trang} trang  -> khop ap dung? ${khop(choMotNhip, sauApDung)}`);
    console.log(`  cho 5,5 giay : ${choLau.dai} ky tu, ${choLau.trang} trang  -> khop ap dung? ${khop(choLau, sauApDung)}`);
    const lech = lechO(choLau, sauApDung);
    if (lech.length) {
      console.log(`  TRUONG LECH: ${lech.join(", ")}`);
      for (const k of lech) {
        if (k === "html") continue;
        console.log(`    ${k}:`);
        console.log(`      ap dung: ${String(sauApDung[k]).slice(0, 220)}`);
        console.log(`      redo   : ${String(choLau[k]).slice(0, 220)}`);
      }
    }
    if (lech.includes("html")) {
      const a = sauApDung.html;
      const b = choLau.html;
      let i = 0;
      while (i < a.length && i < b.length && a[i] === b[i]) i++;
      console.log(`  LECH tu ky tu ${i}:`);
      console.log(`    ap dung: ...${a.slice(Math.max(0, i - 60), i + 120)}`);
      console.log(`    redo   : ...${b.slice(Math.max(0, i - 60), i + 120)}`);
    }
    // Dua tai lieu ve trang thai sach truoc lenh sau.
    await session.cdp.evaluate("window.__vnoAppInstance?.adapter?.undo?.()");
    await nghi(600);
  }
} finally {
  await session.close();
}
