/**
 * VN Writer — P20: lỗi tìm được khi kiểm thử như người dùng thật (chuột + bàn phím qua CDP, 21/11/2026).
 * Mỗi ca tái hiện đúng lỗi đã thấy trên app desktop; trước khi sửa các ca này FAIL.
 */
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, "../..");
const load = rel => import(new URL(`../../${rel}`, import.meta.url).href);

/* ---------- DOM tối giản đủ cho các ca dưới đây ---------- */
class MiniClassList {
  constructor(owner) { this.owner = owner; this.set = new Set(); }
  add(...n) { n.forEach(x => this.set.add(x)); }
  remove(...n) { n.forEach(x => this.set.delete(x)); }
  contains(n) { return this.set.has(n); }
  toggle(n, f) { const on = f === undefined ? !this.set.has(n) : !!f; if (on) this.set.add(n); else this.set.delete(n); return on; }
}
class MiniEl {
  constructor(tag) {
    this.tagName = tag.toUpperCase(); this.nodeType = 1; this.childNodes = []; this.parentElement = null;
    this.attributes = []; this.style = {}; this.classList = new MiniClassList(this); this.listeners = {}; this.dataset = {};
  }
  get firstChild() { return this.childNodes[0] || null; }
  get parentNode() { return this.parentElement; }
  appendChild(child) { child.parentElement?._remove(child); child.parentElement = this; this.childNodes.push(child); return child; }
  _remove(child) { this.childNodes = this.childNodes.filter(c => c !== child); child.parentElement = null; }
  replaceWith(node) { const p = this.parentElement; const i = p.childNodes.indexOf(this); node.parentElement?._remove(node); p.childNodes[i] = node; node.parentElement = p; this.parentElement = null; }
  contains(node) { for (let n = node; n; n = n.parentElement) if (n === this) return true; return false; }
  closest(selector) {
    const tags = selector.split(",").map(s => s.trim().toUpperCase());
    for (let n = this; n; n = n.parentElement) if (n.nodeType === 1 && tags.includes(n.tagName)) return n;
    return null;
  }
  addEventListener(type, fn) { (this.listeners[type] ||= []).push(fn); }
  dispatch(type, event) { for (const fn of this.listeners[type] || []) fn(event); }
  focus() { MiniEl.focused = this; }
  querySelector() { return null; }
  querySelectorAll() { return []; }
}
class MiniText { constructor(t) { this.nodeType = 3; this.textContent = t; this.parentElement = null; } }

function withGlobals(globals, fn) {
  const saved = {};
  for (const key of Object.keys(globals)) { saved[key] = globalThis[key]; globalThis[key] = globals[key]; }
  const restore = () => { for (const key of Object.keys(globals)) { if (saved[key] === undefined) delete globalThis[key]; else globalThis[key] = saved[key]; } };
  try {
    const out = fn();
    if (out && typeof out.then === "function") return out.finally(restore);
    restore();
    return out;
  } catch (error) { restore(); throw error; }
}

function selectionMock() {
  return {
    rangeCount: 0, anchorNode: null, isCollapsed: true, range: null,
    removeAllRanges() { this.rangeCount = 0; this.range = null; },
    addRange(r) { this.range = r; this.rangeCount = 1; this.anchorNode = r.startContainer; },
    getRangeAt() { return this.range; }
  };
}
function rangeFactory() {
  return {
    startContainer: null, startOffset: 0,
    setStart(node, offset) { this.startContainer = node; this.startOffset = offset; },
    collapse() {},
    cloneRange() { return { ...this }; }
  };
}

export async function runWriterP20UserTestTests() {
  const results = [];
  const test = async (name, fn) => {
    try { await fn(); results.push({ name, pass: true }); } catch (error) { results.push({ name, pass: false, error: error.stack || error.message }); }
  };
  const { WriterAdapter } = await load("adapters/libreoffice/writer/writer-adapter.js");

  await test("P20-1 Enter trên mục danh sách rỗng (thoát danh sách) tạo đoạn <p> Bình thường, không phải <div> trần", async () => {
    const body = new MiniEl("div");
    const ul = body.appendChild(new MiniEl("ul"));
    const li = ul.appendChild(new MiniEl("li"));
    const selection = selectionMock();
    selection.anchorNode = li; selection.rangeCount = 1;
    await withGlobals({
      window: { getSelection: () => selection },
      document: { createElement: tag => new MiniEl(tag), createRange: rangeFactory, execCommand() { return true; } }
    }, () => {
      const adapter = { bodyDom: body, headerDom: null, footerDom: null, _promoteBareDivAfterListExit: WriterAdapter.prototype._promoteBareDivAfterListExit };
      WriterAdapter.prototype._bindContinuousEditingWorkflow.call(adapter);
      body.dispatch("beforeinput", { inputType: "insertParagraph" });
      // Chromium thoát danh sách: bỏ <li> rỗng, chèn <div><br></div> ngay dưới vùng soạn thảo.
      ul._remove(li);
      const div = body.appendChild(new MiniEl("div"));
      div.appendChild(new MiniEl("br"));
      selection.anchorNode = div;
      body.dispatch("input", { inputType: "insertParagraph" });
      const last = body.childNodes[body.childNodes.length - 1];
      assert.equal(last.tagName, "P", "khối mới sau khi thoát danh sách phải là <p>");
      assert.equal(selection.range?.startContainer, last, "con trỏ nằm trong đoạn mới");
    });
  });

  await test("P20-2 Kéo đường biên cột: chỉ hai cột kề nhau đổi, tổng độ rộng giữ nguyên (như Word)", async () => {
    const { WriterTableController } = await load("apps/writer/writer-table.js");
    const widths = [72, 271, 113, 167];
    const table = { rows: [] };
    for (let r = 0; r < 2; r++) {
      const row = { rowIndex: r, cells: [] };
      let left = 0;
      widths.forEach((w, i) => {
        const cell = {
          colSpan: 1, cellIndex: i, offsetWidth: w, style: {}, parentElement: row,
          rect: { left, right: left + w, top: r * 40, bottom: r * 40 + 40 },
          getBoundingClientRect() { return this.rect; },
          closest(sel) { return sel.includes("table") ? table : this; },
          classList: new MiniClassList()
        };
        left += w;
        row.cells.push(cell);
      });
      table.rows.push(row);
    }
    await withGlobals({ document: { body: { style: {} } } }, () => {
      const controller = new WriterTableController({ body: { contains: () => true } });
      const border = table.rows[0].cells[1].rect.right;
      controller._handlePointerDown({ target: table.rows[0].cells[1], clientX: border, clientY: 20, preventDefault() {} });
      controller._handleDocMouseMove({ clientX: border - 80, clientY: 20 });
      for (const row of table.rows) {
        assert.equal(row.cells[1].style.width, "191px", "cột kéo hẹp lại 80px");
        assert.equal(row.cells[2].style.width, "193px", "cột kề phải rộng thêm đúng 80px");
        assert.equal(row.cells[0].style.width, "72px", "cột khác giữ nguyên độ rộng (được chốt)");
        assert.equal(row.cells[3].style.width, "167px", "cột khác giữ nguyên độ rộng (được chốt)");
      }
    });
  });

  await test("P20-3 Bỏ chọn ô xoá cả lớp 'đang chọn' do Hoàn tác dựng lại DOM bảng", async () => {
    const { WriterTableController } = await load("apps/writer/writer-table.js");
    const stale = { classList: new MiniClassList() };
    stale.classList.add("is-vno-cell-selected");
    const controller = new WriterTableController({ body: { contains: () => true, querySelectorAll: sel => (sel.includes("is-vno-cell-selected") && stale.classList.contains("is-vno-cell-selected") ? [stale] : []) } });
    controller.clearCellSelection();
    assert.equal(stale.classList.contains("is-vno-cell-selected"), false);
  });

  await test("P20-4 Thu phóng: AppShell ↔ Writer không đệ quy vô hạn (thanh trượt/Ctrl+lăn/hộp thoại)", async () => {
    const { WriterViewController } = await load("apps/writer/writer-view-controller.js");
    const errors = [];
    const listeners = new Set();
    // Mô phỏng đúng AppShell: setZoomLevel → setZoom → onZoomChange (bắt lỗi như app-shell.js) → listeners.
    const shell = {
      zoomLevel: 100,
      setZoomLimits() {},
      subscribeZoom(fn) { listeners.add(fn); return () => listeners.delete(fn); },
      setZoom(value) {
        this.zoomLevel = value;
        try { this.onZoomChange?.(value); } catch (error) { errors.push(error); }
        for (const fn of [...listeners]) fn(value);
      },
      setZoomLevel(value) { this.setZoom(value); },
      setZoomDisplay(value) { this.zoomLevel = value; }
    };
    const viewport = { clientWidth: 900, clientHeight: 800, style: { setProperty() {} }, addEventListener() {}, removeEventListener() {} };
    const classes = new Set();
    const container = { classList: { contains: n => classes.has(n), toggle(n, on) { if (on) classes.add(n); else classes.delete(n); }, add(...n) { n.forEach(x => classes.add(x)); }, remove(...n) { n.forEach(x => classes.delete(x)); } } };
    await withGlobals({ window: { addEventListener() {}, removeEventListener() {} }, document: { addEventListener() {}, removeEventListener() {} } }, () => {
      const controller = new WriterViewController({ container, viewport, page: { style: {}, dataset: {}, offsetWidth: 794, offsetHeight: 1123, scrollHeight: 1123 }, ruler: {}, shell });
      shell.onZoomChange = percent => controller.setZoom(percent / 100);
      controller.attach();
      let applies = 0;
      const original = controller._applyViewState.bind(controller);
      controller._applyViewState = () => { applies++; return original(); };
      shell.setZoom(120);
      assert.equal(errors.length, 0, `không được có lỗi tràn ngăn xếp: ${errors[0]?.message || ""}`);
      assert.equal(controller.zoomLevel, 1.2);
      assert.ok(applies <= 3, `dựng lại bố cục tối đa vài lần cho một bước thu phóng (đã ${applies})`);
      controller.destroy();
    });
  });

  await test("P20-5 Sao chép/Cắt: HTML clipboard mang cỡ chữ Bình thường của tài liệu (14pt), không ép 13pt", async () => {
    const body = { innerHTML: "<p>Điều 10. Nội dung</p>", textContent: "Điều 10. Nội dung" };
    await withGlobals({
      window: { getComputedStyle: () => ({ fontSize: "18.6667px", fontFamily: "\"Times New Roman\", Times, serif" }) }
    }, () => {
      const { html } = WriterAdapter.prototype._serializeSelectionForClipboard.call({ bodyDom: body }, null);
      assert.match(html, /font-size:14pt/, html);
      assert.doesNotMatch(html, /13pt/);
      assert.doesNotMatch(html, /^<div[^>]*>\n/, "không chèn dòng trống đầu nội dung (thân văn bản dùng pre-wrap)");
    });
  });

  await test("P20-6 Ô Phông chữ hiện đúng phông dưới con trỏ kể cả phông không có sẵn trong danh sách (Calibri Light)", async () => {
    const makeSelect = values => {
      const select = {
        options: values.map(v => ({ value: v, textContent: v, dataset: {}, remove() { select.options = select.options.filter(o => o !== this); } })),
        value: values[0],
        get firstChild() { return this.options[0]; },
        insertBefore(option, ref) { option.remove = () => { select.options = select.options.filter(o => o !== option); }; const i = ref ? this.options.indexOf(ref) : -1; if (i < 0) this.options.push(option); else this.options.splice(i, 0, option); },
        querySelectorAll() { return this.options.filter(o => o.dataset?.vnoDynamic); }
      };
      return select;
    };
    const family = makeSelect(["Times New Roman", "Calibri", "Arial"]);
    const size = makeSelect(["12", "14", "16"]);
    const span = { nodeType: 1 };
    await withGlobals({
      window: { getComputedStyle: () => ({ fontFamily: "\"Calibri Light\", Calibri, sans-serif", fontSize: "16px" }) },
      document: {
        activeElement: null,
        querySelector: sel => (sel.includes("writer.font.family") ? family : sel.includes("writer.font.size") ? size : null),
        createElement: () => ({ dataset: {} })
      }
    }, () => {
      WriterAdapter.prototype._syncFontBoxes.call({ bodyDom: { contains: () => true } }, { anchorNode: { nodeType: 3, parentElement: span } });
      assert.equal(family.value, "Calibri Light");
      WriterAdapter.prototype._syncFontBoxes.call({ bodyDom: { contains: () => true } }, { anchorNode: span });
      assert.equal(family.options.filter(o => o.value === "Calibri Light").length, 1, "không thêm trùng tuỳ chọn tạm");
    });
  });

  await test("P20-7 Thanh công cụ nổi không bật lại khi nhả chuột mà vùng chọn không đổi (kéo biên cột bảng)", async () => {
    const { WriterMiniToolbar } = await load("apps/writer/writer-mini-toolbar.js");
    const textNode = new MiniText("Máy chủ");
    const range = { startContainer: textNode, startOffset: 0, endContainer: textNode, endOffset: 7, commonAncestorContainer: { nodeType: 1 } };
    const selection = { rangeCount: 1, isCollapsed: false, getRangeAt: () => range, toString: () => "Máy chủ" };
    await withGlobals({ window: { getSelection: () => selection } }, async () => {
      const toolbar = new WriterMiniToolbar({ body: { contains: () => true } });
      let shown = 0;
      toolbar.show = () => { shown++; };
      const target = {};
      toolbar._onMouseDown({ button: 0, target });
      toolbar._onMouseUp({ button: 0, target, clientX: 10, clientY: 10 });
      await new Promise(resolve => setTimeout(resolve, 5));
      assert.equal(shown, 0, "vùng chọn cũ giữ nguyên → không hiện thanh nổi");
      toolbar._onMouseDown({ button: 0, target });
      range.endOffset = 3; // người dùng kéo chọn mới
      toolbar._onMouseUp({ button: 0, target, clientX: 10, clientY: 10 });
      await new Promise(resolve => setTimeout(resolve, 5));
      assert.equal(shown, 1, "kéo chọn mới bằng chuột vẫn hiện thanh nổi như Word");
    });
  });

  await test("P20-8 Esc trong Đầu trang/Chân trang quay về thân văn bản đúng vị trí cũ", async () => {
    const body = new MiniEl("div");
    const p = body.appendChild(new MiniEl("p"));
    const header = new MiniEl("div");
    const footer = new MiniEl("div");
    const selection = selectionMock();
    const saved = { startContainer: p, startOffset: 3, cloneRange() { return { ...this }; } };
    selection.addRange(saved);
    MiniEl.focused = null;
    await withGlobals({
      window: { getSelection: () => selection },
      document: { createElement: tag => new MiniEl(tag), createRange: rangeFactory, execCommand() { return true; } }
    }, () => {
      const adapter = Object.create(WriterAdapter.prototype);
      Object.assign(adapter, { bodyDom: body, headerDom: header, footerDom: footer, _tabEditableRoots: null });
      adapter._workflowBeforeInputHandler = null;
      WriterAdapter.prototype._bindContinuousEditingWorkflow.call(adapter);
      if (typeof adapter._rememberBodyRangeBeforeZone === "function") adapter._rememberBodyRangeBeforeZone();
      selection.addRange({ startContainer: footer, startOffset: 0 });
      let prevented = false;
      footer.dispatch("keydown", { key: "Escape", currentTarget: footer, target: footer, preventDefault() { prevented = true; }, stopPropagation() {} });
      assert.equal(prevented, true, "Esc được xử lý trong chân trang");
      assert.equal(MiniEl.focused, body, "con trỏ trở lại thân văn bản");
      assert.equal(selection.range?.startContainer, p);
      assert.equal(selection.range?.startOffset, 3);
    });
  });

  await test("P20-9 Danh sách tạo bằng nút ribbon thụt 1,27 cm mỗi cấp như Word và như tệp đã lưu", async () => {
    const css = fs.readFileSync(path.join(root, "apps/writer/writer.css"), "utf8");
    const rule = css.match(/\.vno-writer-body :is\(ul, ol\)[^{]*\{\s*padding-left:\s*([\d.]+)cm/);
    assert.ok(rule, "writer.css phải có thụt lề mặc định cho ul/ol trong vùng soạn thảo (reset * { padding: 0 } của shell xoá mất)");
    assert.equal(Number(rule[1]), 1.27);
    assert.match(rule[0], /:has\(> li\[style\*="margin-left"\]/, "không cộng dồn với danh sách DOCX đã có margin-left trên <li>");
  });

  return results;
}

if (process.argv[1] && fileURLToPath(import.meta.url) === path.resolve(process.argv[1])) {
  const results = await runWriterP20UserTestTests();
  for (const r of results) console.log(`${r.pass ? "PASS" : "FAIL"} ${r.name}${r.pass ? "" : `\n  ${r.error}`}`);
  if (results.some(r => !r.pass)) process.exitCode = 1;
}
