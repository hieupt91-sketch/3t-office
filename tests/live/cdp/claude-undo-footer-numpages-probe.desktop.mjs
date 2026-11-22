/**
 * Vé P2 — bài thử cô lập: vì sao 6 lệnh ngắt mục/ngắt cột lệch ĐÚNG trường `footerHtml`
 * sau Ctrl+Y trong `writer-undo-matrix-full.desktop.mjs`.
 *
 * Tái dựng ĐÚNG ngữ cảnh ma trận còn thiếu ở các bài thử trước: ma trận chạy
 * `writer.footer.insert` (lệnh số 216) TRƯỚC các lệnh ngắt mục (số 283+) và KHÔNG bao giờ
 * xoá `footerDom`, nên từ đó trở đi chân trang luôn chứa trường `data-vno-field="NUMPAGES"`.
 * Giá trị số trong trường đó là SUY RA từ lần dàn trang sống (`_recomputeLivePagination`),
 * vốn chạy trễ theo debounce và CHỈ được hẹn bởi sự kiện `input` trên `bodyDom`.
 *
 * Chạy: node --experimental-websocket tests/live/cdp/claude-undo-footer-numpages-probe.desktop.mjs
 */

import { launchApp } from "./session.mjs";
import { insertText, press, sleep } from "./actions.mjs";

const LENH = [
  "writer.break.column",
  "writer.section.nextPage",
  "writer.section.continuous",
  "writer.section.evenPage",
  "writer.section.oddPage",
  "writer.mailings.envelopes",
  "writer.mailings.labels"
];

const DOI_SO = {
  "writer.mailings.envelopes": { deliveryAddress: "Ha Noi", returnAddress: "TP HCM" },
  "writer.mailings.labels": { content: "Nhan 1" }
};

const DOC_CHAN_TRANG = `(() => {
  const a = window.__vnoAppInstance?.adapter;
  return JSON.stringify({
    footer: a?.footerDom ? a.footerDom.innerHTML : null,
    livePageCount: a?._livePageCount ?? null,
    choDanTrang: Boolean(a?._paginationDebounceTimer)
  });
})()`;

async function docChanTrang(cdp) {
  return JSON.parse(await cdp.evaluate(DOC_CHAN_TRANG));
}

function soNumpages(html) {
  const m = /data-vno-field="NUMPAGES"[^>]*>([^<]*)</.exec(String(html || ""));
  return m ? m[1] : "(không có trường)";
}

async function main() {
  const session = await launchApp("writer", { localAppData: process.env.VNO_CDP_LOCALAPPDATA });
  try {
    const { cdp } = session;
    await sleep(2000);

    // Giống ma trận: chèn chân trang mặc định MỘT LẦN rồi không bao giờ xoá nữa.
    await cdp.evaluate(`window.__vnoGlobalCommandBus.execute("writer.footer.insert", null)`);
    await sleep(600);
    console.log("Chân trang sau writer.footer.insert:", (await docChanTrang(cdp)).footer);
    console.log("");

    for (const id of LENH) {
      // Reset adapter giống hệt ma trận (KHÔNG chạm footerDom)
      await cdp.evaluate(`(() => {
        const adapter = window.__vnoAppInstance?.adapter;
        if (!adapter) return;
        adapter.columns = { count: 1, gap: 10, rule: false };
        adapter.sectionPageSetups = {};
        adapter.sectionHeadersFooters = {};
        adapter.activeSectionId = "section-1";
        adapter._sectionSequence = 1;
        adapter._applyPageSetup?.();
        adapter._applyColumnsCore?.();
      })()`);
      await cdp.evaluate(`(() => {
        const body = document.querySelector('.vno-writer-body');
        body.focus();
        body.innerHTML = '<p><br></p>';
        const p = body.querySelector('p');
        const range = document.createRange();
        range.selectNodeContents(p); range.collapse(true);
        const sel = window.getSelection(); sel.removeAllRanges(); sel.addRange(range);
      })()`);
      await sleep(150);
      await insertText(cdp, "Xin chao the gioi");
      await sleep(150);
      await cdp.evaluate(`(() => {
        const body = document.querySelector('.vno-writer-body');
        body.focus();
        const range = document.createRange();
        range.selectNodeContents(body);
        const sel = window.getSelection(); sel.removeAllRanges(); sel.addRange(range);
        window.__vnoAppInstance?.adapter?.clearUndoRedo?.();
      })()`);
      await sleep(150);

      const truoc = await docChanTrang(cdp);
      await cdp.evaluate(
        `window.__vnoGlobalCommandBus.execute(${JSON.stringify(id)}, ${JSON.stringify(DOI_SO[id] ?? null)})`
      );
      await sleep(250);
      const sauApDung = await docChanTrang(cdp);

      await cdp.evaluate("document.querySelector('.vno-writer-body').focus()");
      await press(cdp, "z", { ctrl: true });
      await sleep(300);
      const sauUndo = await docChanTrang(cdp);

      await cdp.evaluate("document.querySelector('.vno-writer-body').focus()");
      await press(cdp, "y", { ctrl: true });
      await sleep(300);
      const sauRedo = await docChanTrang(cdp);

      const khop = sauRedo.footer === sauApDung.footer;
      console.log(`${khop ? "ĐẠT " : "LỆCH"} ${id}`);
      for (const [ten, s] of [["trước lệnh", truoc], ["sau áp dụng", sauApDung], ["sau Undo", sauUndo], ["sau Redo", sauRedo]]) {
        console.log(`   ${ten.padEnd(12)} NUMPAGES=${soNumpages(s.footer)} | _livePageCount=${s.livePageCount} | đang chờ dàn trang=${s.choDanTrang}`);
      }
      // Trạng thái sau khi dàn trang đã ổn định hẳn
      await sleep(1500);
      const onDinh = await docChanTrang(cdp);
      console.log(`   ${"đã ổn định".padEnd(12)} NUMPAGES=${soNumpages(onDinh.footer)} | _livePageCount=${onDinh.livePageCount}`);
      console.log("");
    }
  } finally {
    await session.close();
  }
}

main().catch(err => { console.error(err); process.exit(1); });
