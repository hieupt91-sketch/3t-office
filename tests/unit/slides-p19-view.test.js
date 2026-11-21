/**
 * Unit tests — P19 (lỗi bản cài 0.9.13, mở PPTX 16:9 ở cửa sổ 1366×705):
 * 1. Trang không vừa khung: transform: scale() giữ hộp bố cục 1280×720 nên trang thu nhỏ lệch xuống dưới-phải và
 *    sân khấu cuộn; sàn thu phóng 50 % làm cửa sổ thấp không thấy trọn trang; không tự khớp lại khi đổi cỡ cửa sổ.
 * 2. Ảnh thu nhỏ trang nhập từ tệp là thẻ tóm tắt (tiêu đề cắt 32 ký tự + "N đối tượng"), thiếu ảnh và màu chữ.
 * 3. Tên tệp dài làm tab tên tệp trên thanh tiêu đề có thanh cuộn ngang.
 * Dữ liệu tổng hợp, không dùng tệp người dùng.
 */
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { SlidesCanvasController } from "../../apps/slides/slides-canvas.js";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../..");

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

class FakeElement {
  constructor(tag = "div") { this.tagName = tag.toUpperCase(); this.children = []; this.style = {}; this.dataset = {}; this.attributes = {}; this.className = ""; this._html = ""; this.classList = { add() {}, remove() {}, contains: () => false, toggle() {} }; }
  set innerHTML(value) { this._html = String(value); this.children = []; }
  get innerHTML() { return this._html; }
  appendChild(child) { this.children.push(child); return child; }
  setAttribute(name, value) { this.attributes[name] = String(value); }
  getAttribute(name) { return this.attributes[name]; }
  addEventListener() {}
  querySelector() { return null; }
  querySelectorAll() { return []; }
}

function newCanvas({ stage = { clientWidth: 1146, clientHeight: 500 } } = {}) {
  const canvas = new SlidesCanvasController({ innerHTML: "", className: "", appendChild() {} });
  canvas.slides = [{ id: 1, title: "Một", body: "", layoutType: "title-content", shapes: [], notes: "" }];
  canvas.currentSlideIndex = 0;
  canvas.slideSize = { width: 1280, height: 720, preset: "widescreen" };
  canvas.stageEl = { ...stage };
  canvas.canvasEl = { style: {}, dataset: {} };
  return canvas;
}

const px = (value) => Number.parseFloat(String(value));

export async function runSlidesP19ViewTests() {
  const results = [];
  const test = async (name, fn) => {
    try {
      await fn();
      results.push({ name, pass: true });
    } catch (err) {
      results.push({ name, pass: false, error: err.message });
    }
  };

  await test("1a Thu phóng 50 %: hộp bố cục của trang co đúng bằng kích thước nhìn thấy (không lệch, không cuộn)", () => {
    const canvas = newCanvas();
    canvas.setZoom(0.5);
    const s = canvas.canvasEl.style;
    assert(s.transformOrigin === "top center", `gốc thu phóng phải là top center (cùng AppShell), nhận ${s.transformOrigin}`);
    assert(px(s.marginLeft) === -320 && px(s.marginRight) === -320, `lề ngang phải bù -320px, nhận ${s.marginLeft}/${s.marginRight}`);
    assert(px(s.marginBottom) === -360 && px(s.marginTop || 0) === 0, `lề dưới phải bù -360px, nhận ${s.marginTop}/${s.marginBottom}`);
    canvas.setZoom(1.5);
    assert(px(canvas.canvasEl.style.marginLeft) === 320 && px(canvas.canvasEl.style.marginBottom) === 360, "phóng to 150 % phải nới hộp bố cục tương ứng");
  });

  await test("1b Mở tệp ở vùng soạn thấp (900×400): trang thấy trọn — thu phóng được xuống dưới 50 %", () => {
    const canvas = newCanvas({ stage: { clientWidth: 900, clientHeight: 400 } });
    canvas.fitToWindowIfOverflowing();
    const visibleW = 1280 * canvas.zoomLevel;
    const visibleH = 720 * canvas.zoomLevel;
    assert(visibleW <= 900 - 64 && visibleH <= 400 - 80, `trang ${visibleW}×${visibleH} (thu phóng ${canvas.zoomLevel}) phải nằm gọn vùng ${900 - 64}×${400 - 80}`);
    assert(canvas.zoomLevel >= 0.4, `không thu nhỏ quá tay: ${canvas.zoomLevel}`);
  });

  await test("1c Chế độ vừa cửa sổ: đổi cỡ cửa sổ thì tự khớp lại; người dùng tự chọn thu phóng thì giữ nguyên", () => {
    const canvas = newCanvas({ stage: { clientWidth: 1146, clientHeight: 500 } });
    canvas.fitToWindowIfOverflowing();
    const small = canvas.zoomLevel;
    canvas.stageEl.clientWidth = 1700;
    canvas.stageEl.clientHeight = 875;
    assert(typeof canvas._refitIfFitMode === "function", "thiếu cơ chế khớp lại khi đổi kích thước");
    canvas._refitIfFitMode();
    assert(canvas.zoomLevel > small && canvas.zoomLevel <= 1, `cửa sổ lớn hơn phải phóng theo (≤100 %): ${small} → ${canvas.zoomLevel}`);
    canvas.setZoom(0.8);
    canvas.stageEl.clientWidth = 900;
    canvas._refitIfFitMode();
    assert(canvas.zoomLevel === 0.8, `thu phóng người dùng chọn không bị ghi đè, nhận ${canvas.zoomLevel}`);
    canvas.fitToWindow();
    assert(canvas._zoomFitMode === true, "Vừa cửa sổ phải bật lại chế độ tự khớp");
  });

  await test("2 Ảnh thu nhỏ trang nhập từ tệp: có ảnh, chữ giữ màu/cỡ, không còn thẻ tóm tắt \"N đối tượng\"", () => {
    const realDoc = globalThis.document;
    globalThis.document = { createElement: (tag) => new FakeElement(tag) };
    try {
      const canvas = newCanvas();
      canvas.imported = true;
      const longTitle = "TIÊU ĐỀ RẤT DÀI CỦA TRANG CHIẾU MỞ ĐẦU BÁO CÁO TỔNG HỢP";
      canvas.slides = [{
        id: 1, title: longTitle, body: "", layoutType: "blank", imported: true, notes: "",
        background: { type: "solid", color: "#ffffff" },
        shapes: [
          { id: "t1", type: "textbox", x: 130, y: 554, w: 1104, h: 139, color: "transparent", text: longTitle, textVAlign: "middle",
            textHtml: `<div style="text-align:center"><span style="color:#ff0000;font-size:44pt">${longTitle}</span></div>` },
          { id: "p1", type: "image", x: 399, y: 183, w: 451, h: 287, src: "data:image/png;base64,iVBORw0KGgo=", color: "transparent" }
        ]
      }];
      canvas.slideListContainer = new FakeElement();
      canvas._renderThumbnails();
      const html = canvas.slideListContainer.children.map((item) => item.innerHTML).join("");
      assert(html.includes('src="data:image/png;base64,iVBORw0KGgo="'), "ảnh thu nhỏ phải có ảnh của trang");
      assert(html.includes("color:#ff0000") && html.includes("font-size:44pt"), "chữ trong ảnh thu nhỏ phải giữ màu và cỡ chữ của tệp");
      assert(html.includes(longTitle), "tiêu đề không được cắt cụt");
      assert(!html.includes("đối tượng"), "không còn thẻ tóm tắt \"N đối tượng\"");
      assert(/viewBox="0 0 1280 720"/.test(html), "trang vẽ ở kích thước thật rồi co theo khung (viewBox 1280×720)");
    } finally {
      globalThis.document = realDoc;
    }
  });

  await test("3 Tab tên tệp: cắt bằng dấu … thay vì thanh cuộn ngang, có tooltip tên đầy đủ", () => {
    const css = fs.readFileSync(path.join(ROOT, "platform/shell/shell.css"), "utf8");
    const tabs = css.match(/\.vno-doc-tabs\s*\{([^}]*)\}/)?.[1] || "";
    assert(!/overflow-x:\s*auto/.test(tabs) && /overflow:\s*hidden/.test(tabs), `.vno-doc-tabs không được cuộn ngang: ${tabs.trim()}`);
    const span = css.match(/\.vno-doc-tab > span\s*\{([^}]*)\}/)?.[1] || "";
    assert(/text-overflow:\s*ellipsis/.test(span) && /min-width:\s*0/.test(span), "tên tệp trên tab phải cắt bằng dấu …");
    const shell = fs.readFileSync(path.join(ROOT, "platform/shell/app-shell.js"), "utf8");
    const fn = shell.slice(shell.indexOf("_updateDocumentTitle() {"), shell.indexOf("_updateDocumentTitle() {") + 600);
    assert(/\.vno-doc-tab span/.test(fn) && /setAttribute\("title"/.test(fn), "tab tên tệp phải có tooltip tên đầy đủ");
  });

  return results;
}
