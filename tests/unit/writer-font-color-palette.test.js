/**
 * Unit & Behavioral Tests — U-L2: Bảng chọn Màu chữ (Split Color Picker) cho VN Writer
 */

import assert from "node:assert/strict";
import { WRITER_RIBBON_TABS } from "../../apps/writer/writer-ribbon.js";
import { registerAllStandardCommands } from "../../platform/commands/command-definitions.js";
import { globalCommandBus } from "../../platform/commands/command-bus.js";
import { RibbonHost } from "../../platform/ribbon/ribbon-host.js";
import { closeActiveColorPicker, getThemeColorMatrix, normalizeHexColor } from "../../platform/ui-kit/color-picker.js";
import { WriterAdapter } from "../../adapters/libreoffice/writer/writer-adapter.js";
import { globalUnoBridge } from "../../adapters/libreoffice/common/uno-bridge.js";
import { WRITER_HELP_ENTRIES } from "../../platform/help/entries-writer.js";
import { viStrings } from "../../platform/i18n/strings-vi.js";
import { enStrings } from "../../platform/i18n/strings-en.js";

function parseHtmlAttributes(raw) {
  const attrs = {};
  const re = /([a-zA-Z_:][\w:.-]*)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+)))?/g;
  let match;
  while ((match = re.exec(raw))) {
    attrs[match[1]] = match[2] ?? match[3] ?? match[4] ?? "";
  }
  return attrs;
}

function createDomEnvironment() {
  const docListeners = new Map();
  const execCalls = [];
  const selectionRange = {
    startContainer: { isConnected: true },
    startOffset: 0,
    endContainer: { isConnected: true },
    endOffset: 5,
    commonAncestorContainer: null,
    cloneRange() {
      return { ...this };
    }
  };
  let currentRanges = [selectionRange];

  function createNode(tagName) {
    return new MockEl(tagName);
  }

  class MockEl {
    constructor(tagName) {
      this.tagName = tagName.toUpperCase();
      this.children = [];
      this.parentNode = null;
      this.style = {};
      this.attributes = new Map();
      this.listeners = new Map();
      this.disabled = false;
      this.hidden = false;
      this.tabIndex = 0;
      this.value = "";
      this.textContent = "";
      this._dataset = null;
      this._rect = { left: 100, top: 80, right: 136, bottom: 104, width: 36, height: 24 };
    }
    get isConnected() {
      let cur = this;
      while (cur) {
        if (cur === doc.body || cur === doc.documentElement) return true;
        cur = cur.parentNode;
      }
      return false;
    }
    get className() {
      return this.attributes.get("class") || "";
    }
    set className(val) {
      this.attributes.set("class", String(val || ""));
    }
    get id() {
      return this.attributes.get("id") || "";
    }
    set id(val) {
      this.attributes.set("id", String(val || ""));
    }
    get classList() {
      const self = this;
      return {
        contains: (c) => self.className.split(/\s+/).filter(Boolean).includes(c),
        add: (...cs) => {
          const list = self.className.split(/\s+/).filter(Boolean);
          for (const c of cs) if (!list.includes(c)) list.push(c);
          self.className = list.join(" ");
        },
        remove: (...cs) => {
          const list = self.className.split(/\s+/).filter(Boolean).filter((x) => !cs.includes(x));
          self.className = list.join(" ");
        },
        toggle: (c, force) => {
          const has = self.classList.contains(c);
          const next = force === undefined ? !has : Boolean(force);
          if (next) self.classList.add(c);
          else self.classList.remove(c);
          return next;
        }
      };
    }
    get dataset() {
      if (!this._dataset) {
        const self = this;
        this._dataset = new Proxy({}, {
          get(_, prop) {
            const attr = "data-" + String(prop).replace(/[A-Z]/g, (m) => "-" + m.toLowerCase());
            return self.attributes.get(attr);
          },
          set(_, prop, val) {
            const attr = "data-" + String(prop).replace(/[A-Z]/g, (m) => "-" + m.toLowerCase());
            self.attributes.set(attr, String(val));
            return true;
          }
        });
      }
      return this._dataset;
    }
    setAttribute(k, v) {
      this.attributes.set(k, String(v));
      if (k === "value") this.value = String(v);
      if (k === "tabindex") this.tabIndex = Number(v);
    }
    getAttribute(k) {
      return this.attributes.has(k) ? this.attributes.get(k) : null;
    }
    hasAttribute(k) {
      return this.attributes.has(k);
    }
    removeAttribute(k) {
      this.attributes.delete(k);
    }
    appendChild(child) {
      if (!child) return null;
      if (child.parentNode) child.parentNode.removeChild(child);
      child.parentNode = this;
      this.children.push(child);
      return child;
    }
    append(...nodes) {
      for (const n of nodes) this.appendChild(n);
    }
    removeChild(child) {
      const idx = this.children.indexOf(child);
      if (idx !== -1) {
        this.children.splice(idx, 1);
        child.parentNode = null;
      }
      return child;
    }
    remove() {
      this.parentNode?.removeChild(this);
    }
    getBoundingClientRect() {
      return this._rect;
    }
    focus() {
      doc.activeElement = this;
    }
    scrollIntoView() {}
    select() {}
    contains(node) {
      let cur = node;
      while (cur) {
        if (cur === this) return true;
        cur = cur.parentNode;
      }
      return false;
    }
    matchesSingle(part) {
      let rest = part.trim();
      if (!rest) return false;
      const tagMatch = rest.match(/^([a-zA-Z0-9_-]+)/);
      if (tagMatch) {
        if (this.tagName.toLowerCase() !== tagMatch[1].toLowerCase()) return false;
        rest = rest.slice(tagMatch[1].length);
      }
      while (rest.length > 0) {
        if (rest.startsWith("#")) {
          const m = rest.match(/^#([a-zA-Z0-9_-]+)/);
          if (!m || this.id !== m[1]) return false;
          rest = rest.slice(m[0].length);
        } else if (rest.startsWith(".")) {
          const m = rest.match(/^\.([a-zA-Z0-9_-]+)/);
          if (!m || !this.classList.contains(m[1])) return false;
          rest = rest.slice(m[0].length);
        } else if (rest.startsWith("[")) {
          const m = rest.match(/^\[([a-zA-Z0-9_:-]+)(?:=(?:"([^"]*)"|'([^']*)'|([^\]]*)))?\]/);
          if (!m) return false;
          const attrName = m[1];
          const expected = m[2] ?? m[3] ?? m[4];
          if (!this.hasAttribute(attrName)) return false;
          if (expected !== undefined && this.getAttribute(attrName) !== expected) return false;
          rest = rest.slice(m[0].length);
        } else {
          return false;
        }
      }
      return true;
    }
    matches(selector) {
      return selector.split(",").some((group) => {
        const parts = group.trim().split(/\s+/);
        if (!this.matchesSingle(parts[parts.length - 1])) return false;
        let cur = this.parentNode;
        for (let i = parts.length - 2; i >= 0; i--) {
          while (cur && !cur.matchesSingle(parts[i])) cur = cur.parentNode;
          if (!cur) return false;
          cur = cur.parentNode;
        }
        return true;
      });
    }
    closest(selector) {
      let cur = this;
      while (cur) {
        if (cur.matches?.(selector)) return cur;
        cur = cur.parentNode;
      }
      return null;
    }
    querySelectorAll(selector) {
      const out = [];
      const walk = (node) => {
        for (const child of node.children) {
          if (child.matches(selector)) out.push(child);
          walk(child);
        }
      };
      walk(this);
      return out;
    }
    querySelector(selector) {
      return this.querySelectorAll(selector)[0] || null;
    }
    addEventListener(type, fn) {
      if (!this.listeners.has(type)) this.listeners.set(type, []);
      this.listeners.get(type).push(fn);
    }
    removeEventListener(type, fn) {
      if (this.listeners.has(type)) {
        this.listeners.set(type, this.listeners.get(type).filter((f) => f !== fn));
      }
    }
    dispatchEvent(event) {
      const evt = {
        ...event,
        target: event.target || this,
        currentTarget: this,
        defaultPrevented: false,
        preventDefault() { this.defaultPrevented = true; },
        stopPropagation() { this.propagationStopped = true; },
        stopImmediatePropagation() { this.propagationStopped = true; }
      };
      for (const fn of [...(this.listeners.get(evt.type) || [])]) {
        fn(evt);
      }
      return !evt.defaultPrevented;
    }
    click() {
      this.dispatchEvent({ type: "click", button: 0, detail: 1 });
    }
    set innerHTML(html) {
      this.children = [];
      this._rawHtml = String(html || "");
      const stack = [this];
      const tokenRe = /<(\/)?([a-zA-Z0-9_-]+)([^>]*?)(\/)?>|([^<]+)/g;
      let m;
      while ((m = tokenRe.exec(this._rawHtml))) {
        if (m[5]) {
          const text = m[5].trim();
          if (text && stack[stack.length - 1]) {
            stack[stack.length - 1].textContent += (stack[stack.length - 1].textContent ? " " : "") + text;
          }
          continue;
        }
        const isClose = Boolean(m[1]);
        const tag = m[2];
        const attrRaw = m[3] || "";
        const selfClosing = Boolean(m[4]) || tag.toLowerCase() === "input";
        if (isClose) {
          if (stack.length > 1) stack.pop();
        } else {
          const el = createNode(tag);
          const parsed = parseHtmlAttributes(attrRaw);
          for (const [k, v] of Object.entries(parsed)) el.setAttribute(k, v);
          stack[stack.length - 1].appendChild(el);
          if (!selfClosing) stack.push(el);
        }
      }
    }
    get innerHTML() {
      return this._rawHtml || "";
    }
  }

  const doc = {
    documentElement: createNode("html"),
    body: createNode("body"),
    activeElement: null,
    createElement: createNode,
    querySelector: (sel) => doc.body.querySelector(sel),
    querySelectorAll: (sel) => doc.body.querySelectorAll(sel),
    getElementById: (id) => doc.body.querySelector(`#${id}`),
    addEventListener: (type, fn, capture = false) => {
      if (!docListeners.has(type)) docListeners.set(type, []);
      docListeners.get(type).push({ fn, capture });
    },
    removeEventListener: (type, fn) => {
      if (docListeners.has(type)) {
        docListeners.set(type, docListeners.get(type).filter((entry) => entry.fn !== fn));
      }
    },
    dispatchEvent: (event) => {
      const evt = {
        ...event,
        defaultPrevented: false,
        preventDefault() { this.defaultPrevented = true; },
        stopPropagation() {},
        stopImmediatePropagation() {}
      };
      for (const entry of [...(docListeners.get(evt.type) || [])]) {
        entry.fn(evt);
      }
      return evt;
    },
    execCommand(command, _ui, value) {
      execCalls.push({ command, value });
      return true;
    },
    queryCommandState() {
      return false;
    }
  };
  doc.documentElement.appendChild(doc.body);

  const win = {
    innerWidth: 1280,
    innerHeight: 800,
    addEventListener() {},
    removeEventListener() {},
    getSelection: () => ({
      rangeCount: currentRanges.length,
      isCollapsed: false,
      anchorNode: selectionRange.commonAncestorContainer,
      getRangeAt: (i) => currentRanges[i],
      removeAllRanges: () => { currentRanges = []; },
      addRange: (r) => { currentRanges = [r]; }
    }),
    getComputedStyle: () => ({ color: "rgb(30, 41, 59)", backgroundColor: "transparent" })
  };

  return { doc, win, execCalls, selectionRange };
}

export async function runWriterFontColorPaletteTests() {
  const results = [];
  const test = async (name, fn) => {
    try {
      await fn();
      results.push({ name, pass: true });
    } catch (error) {
      results.push({ name, pass: false, error: error.stack || error.message });
    }
  };

  const prevDocument = globalThis.document;
  const prevWindow = globalThis.window;
  const prevRaf = globalThis.requestAnimationFrame;
  const prevColorState = globalCommandBus.getState("writer.color.text");
  const prevColorHandler = globalCommandBus._handlers.get("writer.color.text");
  const prevActiveDoc = globalUnoBridge.activeDocument;

  try {
    const { doc, win, execCalls, selectionRange } = createDomEnvironment();
    globalThis.document = doc;
    globalThis.window = win;
    globalThis.requestAnimationFrame = (cb) => cb();

    if (!globalCommandBus.getDefinition("writer.color.text")) {
      registerAllStandardCommands(globalCommandBus);
    }
    globalUnoBridge._bindAllStandardCommands();

    const pageEl = doc.createElement("div");
    pageEl.className = "vno-writer-page";
    const bodyEl = doc.createElement("div");
    bodyEl.className = "vno-writer-body";
    bodyEl.setAttribute("contenteditable", "true");
    pageEl.appendChild(bodyEl);
    doc.body.appendChild(pageEl);
    selectionRange.commonAncestorContainer = bodyEl;
    selectionRange.startContainer = bodyEl;
    selectionRange.endContainer = bodyEl;

    const adapter = new WriterAdapter(pageEl);
    adapter.attach();

    const ribbonContainer = doc.createElement("div");
    doc.body.appendChild(ribbonContainer);
    const ribbonHost = new RibbonHost(ribbonContainer);
    ribbonHost.setStructure(WRITER_RIBBON_TABS, "home");

    await test("U-L2 Ribbon: writer.color.text là splitButton ở tab Trang đầu > Phông chữ", () => {
      const home = WRITER_RIBBON_TABS.find((tab) => tab.id === "home");
      const fontGroup = home?.groups?.find((g) => g.id === "font");
      const items = (fontGroup?.items || []).flatMap((item) => item.items || [item]).flatMap((sub) => sub.items || [sub]);
      const fontColorItem = items.find((item) => item.commandId === "writer.color.text");
      assert.ok(fontColorItem, "Phải có writer.color.text trong nhóm Phông chữ");
      assert.equal(fontColorItem.type, "splitButton");
      assert.ok(items.some((item) => item.commandId === "writer.color.highlight"), "Vẫn giữ nút highlight");
    });

    await test("U-L2 Split Button DOM: có nút chính và nút mũi tên mở bảng màu, bấm chính áp màu hiện tại", async () => {
      const splitWrap = ribbonContainer.querySelector('[data-split-command-id="writer.color.text"]');
      const mainBtn = ribbonContainer.querySelector('button[data-command-id="writer.color.text"]');
      const arrowBtn = ribbonContainer.querySelector('button[data-split-arrow="writer.color.text"]');
      assert.ok(splitWrap, "Phải render wrapper split button");
      assert.ok(mainBtn && mainBtn.classList.contains("vno-split-btn-main"), "Phải có phần nút chính");
      assert.ok(arrowBtn && arrowBtn.classList.contains("vno-split-btn-arrow"), "Phải có phần mũi tên");
      assert.equal(arrowBtn.getAttribute("aria-haspopup"), "dialog");

      execCalls.length = 0;
      mainBtn.click();
      await Promise.resolve();
      const last = execCalls.at(-1);
      assert.equal(last?.command, "foreColor");
      assert.equal(last?.value.toLowerCase(), "#dc2626");
    });

    await test("U-L2 Popover: mở bảng màu có Tự động, 60 màu chủ đề (10x6), 10 màu chuẩn và Màu khác…", () => {
      const arrowBtn = ribbonContainer.querySelector('button[data-split-arrow="writer.color.text"]');
      arrowBtn.click();
      const popover = doc.body.querySelector('[data-color-picker-popover="writer.color.text"]');
      assert.ok(popover, "Nhấp mũi tên phải mở popover bảng màu");
      assert.ok(popover.querySelector('[data-color-value="auto"]'), "Phải có nút Tự động");
      const themeSwatches = popover.querySelectorAll(".vno-color-theme-grid .vno-color-swatch");
      const standardSwatches = popover.querySelectorAll(".vno-color-standard-grid .vno-color-swatch");
      assert.equal(themeSwatches.length, 60, "Bảng màu chủ đề phải có 6 hàng x 10 cột = 60 ô màu");
      assert.equal(standardSwatches.length, 10, "Hàng màu chuẩn phải có 10 ô màu");
      assert.ok(popover.querySelector('[data-action="more-colors"]'), "Phải có mục Màu khác…");
      assert.equal(getThemeColorMatrix().length, 6);
      closeActiveColorPicker();
    });

    await test("U-L2 Chọn swatch: áp màu cho vùng chọn, cập nhật vạch màu icon và nhớ cho lần bấm nút chính sau", async () => {
      const mainBtn = ribbonContainer.querySelector('button[data-command-id="writer.color.text"]');
      const arrowBtn = ribbonContainer.querySelector('button[data-split-arrow="writer.color.text"]');
      arrowBtn.click();
      const popover = doc.body.querySelector('[data-color-picker-popover="writer.color.text"]');
      const blueSwatch = popover.querySelector('[data-color-swatch="#0070C0"]');
      assert.ok(blueSwatch, "Phải có swatch xanh dương #0070C0");

      execCalls.length = 0;
      blueSwatch.click();
      await Promise.resolve();

      assert.equal(doc.body.querySelector('[data-color-picker-popover]'), null, "Chọn xong phải đóng popover");
      assert.equal(execCalls.at(-1)?.command, "foreColor");
      assert.equal(execCalls.at(-1)?.value, "#0070C0");

      const indicator = mainBtn.querySelector('[data-color-indicator="true"]');
      assert.equal(indicator?.getAttribute("fill"), "#0070C0", "Vạch màu dưới chữ A phải cập nhật sang #0070C0");
      assert.equal(globalCommandBus.getState("writer.color.text")?.currentColor, "#0070C0");

      // Bấm lại phần chính phải áp dụng đúng màu vừa nhớ (#0070C0)
      execCalls.length = 0;
      mainBtn.click();
      await Promise.resolve();
      assert.equal(execCalls.at(-1)?.command, "foreColor");
      assert.equal(execCalls.at(-1)?.value, "#0070C0");
    });

    await test("U-L2 Màu khác… (Custom Hex): kiểm tra hex sai, áp dụng hex hợp lệ và nhớ làm màu hiện tại", async () => {
      const arrowBtn = ribbonContainer.querySelector('button[data-split-arrow="writer.color.text"]');
      const mainBtn = ribbonContainer.querySelector('button[data-command-id="writer.color.text"]');
      arrowBtn.click();
      const popover = doc.body.querySelector('[data-color-picker-popover="writer.color.text"]');
      popover.querySelector('[data-action="more-colors"]').click();

      const dialog = doc.body.querySelector("#vno-custom-color-dialog-overlay");
      assert.ok(dialog, "Phải mở hộp thoại Màu tùy chỉnh");

      const hexInput = dialog.querySelector("[data-color-hex]");
      const applyBtn = dialog.querySelector('[data-action="apply"]');
      const errorEl = dialog.querySelector("[data-color-error]");

      // Nhập sai -> báo lỗi và giữ hộp thoại mở
      hexInput.value = "xyz";
      applyBtn.click();
      assert.ok(doc.body.querySelector("#vno-custom-color-dialog-overlay"), "Mã hex sai không được đóng hộp thoại");
      assert.ok(errorEl.textContent.length > 0, "Phải hiện thông báo lỗi khi mã hex không hợp lệ");

      // Nhập hex hợp lệ -> áp dụng & nhớ
      execCalls.length = 0;
      hexInput.value = "#1e88e5";
      hexInput.dispatchEvent({ type: "input" });
      applyBtn.click();
      await Promise.resolve();

      assert.equal(doc.body.querySelector("#vno-custom-color-dialog-overlay"), null, "Áp dụng xong phải đóng hộp thoại");
      assert.equal(execCalls.at(-1)?.command, "foreColor");
      assert.equal(execCalls.at(-1)?.value, "#1E88E5");
      assert.equal(mainBtn.querySelector('[data-color-indicator="true"]')?.getAttribute("fill"), "#1E88E5");
      assert.equal(normalizeHexColor("#abc"), "#AABBCC");
    });

    await test("U-L2 Bàn phím & Tự động: ArrowDown mở bảng màu, Arrow di chuyển ô, Escape đóng trả focus, Tự động đặt về màu mặc định", async () => {
      const mainBtn = ribbonContainer.querySelector('button[data-command-id="writer.color.text"]');
      const arrowBtn = ribbonContainer.querySelector('button[data-split-arrow="writer.color.text"]');

      mainBtn.focus();
      mainBtn.dispatchEvent({ type: "keydown", key: "ArrowDown" });
      const popover = doc.body.querySelector('[data-color-picker-popover="writer.color.text"]');
      assert.ok(popover, "ArrowDown trên nút chính phải mở bảng chọn màu");

      const firstFocus = doc.activeElement;
      doc.dispatchEvent({ type: "keydown", key: "ArrowRight" });
      assert.notEqual(doc.activeElement, firstFocus, "ArrowRight phải di chuyển focus sang ô màu kế tiếp");

      doc.dispatchEvent({ type: "keydown", key: "Escape" });
      assert.equal(doc.body.querySelector('[data-color-picker-popover]'), null, "Escape phải đóng popover");
      assert.equal(doc.activeElement, arrowBtn, "Escape phải trả focus về nút mũi tên");

      // Chọn Tự động
      arrowBtn.click();
      const pop2 = doc.body.querySelector('[data-color-picker-popover="writer.color.text"]');
      execCalls.length = 0;
      pop2.querySelector('[data-color-value="auto"]').click();
      await Promise.resolve();
      assert.equal(execCalls.at(-1)?.command, "foreColor");
      assert.equal(execCalls.at(-1)?.value, "rgb(30, 41, 59)");
      assert.equal(mainBtn.querySelector('[data-color-indicator="true"]')?.getAttribute("fill"), "#000000");
    });

    await test("U-L2 Help & i18n: có hướng dẫn tiếng Việt cụ thể và đủ khóa VI/EN", () => {
      const helpEntry = WRITER_HELP_ENTRIES.find((entry) => entry.id === "writer.text.basicFormat");
      const helpText = [helpEntry?.summary, ...(helpEntry?.steps || [])].join(" ");
      assert.ok(helpText.includes("Màu chữ") && helpText.includes("Màu khác…") && helpText.includes("Trang đầu"), "Help tiếng Việt phải mô tả nút tách đôi Màu chữ và Màu khác…");
      assert.ok(viStrings.colorPicker?.moreColors && enStrings.colorPicker?.moreColors, "Thiếu khóa i18n colorPicker");
    });
  } finally {
    closeActiveColorPicker();
    globalUnoBridge.activeDocument = prevActiveDoc;
    globalThis.document = prevDocument;
    globalThis.window = prevWindow;
    globalThis.requestAnimationFrame = prevRaf;
    if (prevColorHandler) globalCommandBus.bindHandler("writer.color.text", prevColorHandler);
    if (prevColorState) globalCommandBus.updateState("writer.color.text", prevColorState);
  }

  return results;
}
