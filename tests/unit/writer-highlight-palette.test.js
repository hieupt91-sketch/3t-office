/**
 * Unit & Behavioral Tests — U-L3: Bảng màu Tô sáng (Text Highlight Palette) cho VN Writer
 */

import assert from "node:assert/strict";
import { WRITER_RIBBON_TABS } from "../../apps/writer/writer-ribbon.js";
import { registerAllStandardCommands } from "../../platform/commands/command-definitions.js";
import { globalCommandBus } from "../../platform/commands/command-bus.js";
import { RibbonHost } from "../../platform/ribbon/ribbon-host.js";
import {
  WORD_HIGHLIGHT_COLORS,
  closeActiveColorPicker,
  resolveWordHighlightColor
} from "../../platform/ui-kit/color-picker.js";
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
    collapsed: false,
    commonAncestorContainer: null,
    cloneRange() {
      return { ...this };
    }
  };
  let currentRanges = [selectionRange];

  class MockText {
    constructor(text) {
      this.nodeType = 3;
      this.nodeValue = String(text || "");
      this.parentNode = null;
    }
    get parentElement() {
      return this.parentNode && this.parentNode.nodeType === 1 ? this.parentNode : null;
    }
    get isConnected() {
      let cur = this.parentNode;
      while (cur) {
        if (cur === doc.body || cur === doc.documentElement) return true;
        cur = cur.parentNode;
      }
      return false;
    }
    splitText(offset) {
      const right = new MockText(this.nodeValue.slice(offset));
      this.nodeValue = this.nodeValue.slice(0, offset);
      if (this.parentNode) {
        const idx = this.parentNode.children.indexOf(this);
        this.parentNode.children.splice(idx + 1, 0, right);
        right.parentNode = this.parentNode;
      }
      return right;
    }
  }

  function createNode(tagName) {
    return new MockEl(tagName);
  }

  class MockEl {
    constructor(tagName) {
      this.nodeType = 1;
      this.tagName = tagName.toUpperCase();
      this.children = [];
      this.parentNode = null;
      this.attributes = new Map();
      this.listeners = new Map();
      this.disabled = false;
      this.hidden = false;
      this.tabIndex = 0;
      this.value = "";
      this._dataset = null;
      this._rect = { left: 100, top: 80, right: 136, bottom: 104, width: 36, height: 24 };
      const self = this;
      this.style = new Proxy({}, {
        set(target, prop, val) {
          if (val === "" || val === null || val === undefined) {
            delete target[prop];
          } else {
            target[prop] = String(val);
          }
          const cssEntries = Object.entries(target).map(([k, v]) => {
            const kebab = k.replace(/[A-Z]/g, (m) => "-" + m.toLowerCase());
            return `${kebab}: ${v}`;
          });
          if (cssEntries.length) self.attributes.set("style", cssEntries.join("; "));
          else self.attributes.delete("style");
          return true;
        },
        get(target, prop) {
          return target[prop] || "";
        }
      });
    }
    get childNodes() {
      return this.children;
    }
    get firstChild() {
      return this.children[0] || null;
    }
    get parentElement() {
      return this.parentNode && this.parentNode.nodeType === 1 ? this.parentNode : null;
    }
    get isConnected() {
      let cur = this;
      while (cur) {
        if (cur === doc.body || cur === doc.documentElement) return true;
        cur = cur.parentNode;
      }
      return false;
    }
    get textContent() {
      return this.children
        .map((c) => (c.nodeType === 3 ? c.nodeValue : c.textContent))
        .join("");
    }
    set textContent(val) {
      this.children = [];
      if (val !== undefined && val !== null && String(val) !== "") {
        this.appendChild(new MockText(String(val)));
      }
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
    insertBefore(newChild, refChild) {
      if (!newChild) return null;
      if (newChild.parentNode) newChild.parentNode.removeChild(newChild);
      newChild.parentNode = this;
      if (!refChild) {
        this.children.push(newChild);
      } else {
        const idx = this.children.indexOf(refChild);
        if (idx === -1) this.children.push(newChild);
        else this.children.splice(idx, 0, newChild);
      }
      return newChild;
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
          if (child.nodeType !== 1) continue;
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
          if (stack[stack.length - 1]) {
            stack[stack.length - 1].appendChild(new MockText(m[5]));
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
      if (this.children.length === 0 && this._rawHtml) return this._rawHtml;
      return this.children.map((c) => {
        if (c.nodeType === 3) return c.nodeValue;
        const attrs = Array.from(c.attributes.entries())
          .map(([k, v]) => ` ${k}="${v}"`)
          .join("");
        const tag = c.tagName.toLowerCase();
        return `<${tag}${attrs}>${c.innerHTML}</${tag}>`;
      }).join("");
    }
  }

  class MockRange {
    constructor() {
      this.startContainer = null;
      this.startOffset = 0;
      this.endContainer = null;
      this.endOffset = 0;
      this.collapsed = false;
    }
    get commonAncestorContainer() {
      let cur = this.startContainer;
      while (cur) {
        if (cur === this.endContainer || cur.contains?.(this.endContainer)) return cur;
        cur = cur.parentNode;
      }
      return this.startContainer;
    }
    setStart(node, offset) {
      this.startContainer = node;
      this.startOffset = offset;
      this.collapsed = this.startContainer === this.endContainer && this.startOffset === this.endOffset;
    }
    setEnd(node, offset) {
      this.endContainer = node;
      this.endOffset = offset;
      this.collapsed = this.startContainer === this.endContainer && this.startOffset === this.endOffset;
    }
    intersectsNode(node) {
      const root = this.commonAncestorContainer;
      return Boolean(root && (root === node || root.contains?.(node)));
    }
    cloneRange() {
      const copy = new MockRange();
      copy.startContainer = this.startContainer;
      copy.startOffset = this.startOffset;
      copy.endContainer = this.endContainer;
      copy.endOffset = this.endOffset;
      copy.collapsed = this.collapsed;
      return copy;
    }
  }

  const doc = {
    documentElement: createNode("html"),
    body: createNode("body"),
    activeElement: null,
    createElement: createNode,
    createTextNode: (txt) => new MockText(txt),
    createRange: () => new MockRange(),
    createTreeWalker(root) {
      const list = [];
      const walk = (n) => {
        for (const c of n.children || []) {
          if (c.nodeType === 3) list.push(c);
          else walk(c);
        }
      };
      walk(root);
      let idx = -1;
      return {
        nextNode: () => {
          idx += 1;
          return list[idx] || null;
        }
      };
    },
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
      isCollapsed: currentRanges[0]?.collapsed ?? false,
      anchorNode: currentRanges[0]?.startContainer || selectionRange.commonAncestorContainer,
      getRangeAt: (i) => currentRanges[i],
      removeAllRanges: () => { currentRanges = []; },
      addRange: (r) => { currentRanges = [r]; }
    }),
    getComputedStyle: () => ({ color: "rgb(30, 41, 59)", backgroundColor: "transparent" })
  };

  return { doc, win, execCalls, selectionRange, setRange: (r) => { currentRanges = [r]; } };
}

export async function runWriterHighlightPaletteTests() {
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
  const prevHlState = globalCommandBus.getState("writer.color.highlight");
  const prevHlHandler = globalCommandBus._handlers.get("writer.color.highlight");
  const prevActiveDoc = globalUnoBridge.activeDocument;

  try {
    const { doc, win, execCalls, setRange } = createDomEnvironment();
    globalThis.document = doc;
    globalThis.window = win;
    globalThis.requestAnimationFrame = (cb) => cb();

    if (!globalCommandBus.getDefinition("writer.color.highlight")) {
      registerAllStandardCommands(globalCommandBus);
    }
    globalUnoBridge._bindAllStandardCommands();

    const pageEl = doc.createElement("div");
    pageEl.className = "vno-writer-page";
    const bodyEl = doc.createElement("div");
    bodyEl.className = "vno-writer-body";
    bodyEl.setAttribute("contenteditable", "true");
    const pEl = doc.createElement("p");
    const textNode = doc.createTextNode("Doan van mau");
    pEl.appendChild(textNode);
    bodyEl.appendChild(pEl);
    pageEl.appendChild(bodyEl);
    doc.body.appendChild(pageEl);

    const runRange = doc.createRange();
    runRange.setStart(textNode, 0);
    runRange.setEnd(textNode, textNode.nodeValue.length);
    setRange(runRange);

    const adapter = new WriterAdapter(pageEl);
    adapter.attach();

    const ribbonContainer = doc.createElement("div");
    doc.body.appendChild(ribbonContainer);
    const ribbonHost = new RibbonHost(ribbonContainer);
    ribbonHost.setStructure(WRITER_RIBBON_TABS, "home");

    await test("U-L3 Ribbon: writer.color.highlight là splitButton mode highlight cạnh writer.color.text", () => {
      const home = WRITER_RIBBON_TABS.find((tab) => tab.id === "home");
      const fontGroup = home?.groups?.find((g) => g.id === "font");
      const items = (fontGroup?.items || []).flatMap((item) => item.items || [item]).flatMap((sub) => sub.items || [sub]);
      const hlIdx = items.findIndex((item) => item.commandId === "writer.color.highlight");
      const textIdx = items.findIndex((item) => item.commandId === "writer.color.text");
      assert.ok(hlIdx >= 0 && textIdx >= 0, "Phải có cả writer.color.highlight và writer.color.text");
      assert.equal(hlIdx + 1, textIdx, "Nút Tô sáng phải nằm ngay bên cạnh nút Màu chữ");
      assert.equal(items[hlIdx].type, "splitButton");
      assert.equal(items[hlIdx].mode, "highlight");
      assert.equal(items[hlIdx].defaultColor, "yellow");
    });

    await test("U-L3 Popover: chỉ hiện 15 swatch màu Word cố định + Không tô màu (none), không có Màu chủ đề / Màu khác RGB", () => {
      const arrowBtn = ribbonContainer.querySelector('button[data-split-arrow="writer.color.highlight"]');
      assert.ok(arrowBtn && arrowBtn.classList.contains("vno-split-btn-arrow"), "Phải có nút mũi tên split highlight");
      arrowBtn.click();

      const popover = doc.body.querySelector('[data-color-picker-popover="writer.color.highlight"]');
      assert.ok(popover, "Nhấp mũi tên phải mở popover tô sáng");

      const swatches = popover.querySelectorAll(".vno-color-highlight-grid .vno-color-swatch");
      assert.equal(swatches.length, 15, "Bảng tô sáng phải có đúng 15 ô màu chuẩn Word");
      assert.deepEqual(
        swatches.map((el) => el.dataset.colorSwatch),
        WORD_HIGHLIGHT_COLORS.map((c) => c.name),
        "15 ô phải dùng đúng tên màu w:highlight cố định"
      );
      assert.ok(popover.querySelector('[data-color-value="none"]'), "Phải có nút Không tô màu (none)");
      assert.equal(popover.querySelector('[data-color-value="auto"]'), null, "Không được có nút Tự động");
      assert.equal(popover.querySelector(".vno-color-theme-grid"), null, "Không được có bảng Màu chủ đề");
      assert.equal(popover.querySelector(".vno-color-standard-grid"), null, "Không được có hàng Màu chuẩn");
      assert.equal(popover.querySelector('[data-action="more-colors"]'), null, "Không được có Màu khác… RGB");
      closeActiveColorPicker();
    });

    await test("U-L3 Áp & gỡ highlight: chọn yellow -> run có w:highlight=yellow; chọn none -> gỡ highlight", async () => {
      const mainBtn = ribbonContainer.querySelector('button[data-command-id="writer.color.highlight"]');
      const arrowBtn = ribbonContainer.querySelector('button[data-split-arrow="writer.color.highlight"]');

      // Chọn màu xanh lá sáng (green), rồi chọn vàng (yellow) qua popover
      arrowBtn.click();
      const pop = doc.body.querySelector('[data-color-picker-popover="writer.color.highlight"]');
      execCalls.length = 0;
      pop.querySelector('[data-color-swatch="yellow"]').click();
      await Promise.resolve();

      assert.equal(execCalls.at(-1)?.command, "hiliteColor");
      assert.equal(execCalls.at(-1)?.value, "#FFFF00");
      assert.equal(globalCommandBus.getState("writer.color.highlight")?.currentColor, "yellow");
      assert.equal(mainBtn.querySelector('[data-color-indicator="true"]')?.getAttribute("fill"), "#FFFF00");

      const fxSpan = pEl.querySelector("[data-vno-fx]");
      assert.ok(fxSpan, "Run được tô sáng phải mang data-vno-fx");
      assert.ok(fxSpan.getAttribute("data-vno-fx").includes("hl=yellow"), "Model phải ghi nhận w:highlight=yellow");
      assert.equal(fxSpan.style.backgroundColor, "#FFFF00");

      // Chọn Không tô màu (none) -> gỡ highlight
      arrowBtn.click();
      const pop2 = doc.body.querySelector('[data-color-picker-popover="writer.color.highlight"]');
      execCalls.length = 0;
      pop2.querySelector('[data-color-value="none"]').click();
      await Promise.resolve();

      assert.equal(execCalls.at(-1)?.command, "hiliteColor");
      assert.equal(execCalls.at(-1)?.value, "transparent");
      assert.equal(globalCommandBus.getState("writer.color.highlight")?.currentColor, "none");
      assert.equal(mainBtn.querySelector('[data-color-indicator="true"]')?.getAttribute("fill"), "transparent");
      assert.equal(pEl.querySelector("[data-vno-fx]"), null, "Chọn none phải gỡ thuộc tính hl= khỏi run");
      assert.equal(pEl.textContent, "Doan van mau");

      // Bấm nút chính khi đang nhớ 'none' rồi đổi lại sang 'darkCyan' và bấm nút chính để áp lại
      arrowBtn.click();
      const pop3 = doc.body.querySelector('[data-color-picker-popover="writer.color.highlight"]');
      pop3.querySelector('[data-color-swatch="darkCyan"]').click();
      await Promise.resolve();
      assert.equal(pEl.querySelector("[data-vno-fx]")?.getAttribute("data-vno-fx"), "hl=darkCyan");

      execCalls.length = 0;
      mainBtn.click();
      await Promise.resolve();
      assert.equal(execCalls.at(-1)?.value, "#008080");
    });

    await test("U-L3 Chuẩn hóa màu & Bàn phím: nhận đủ 16 tên màu Word + none + điều hướng phím", () => {
      for (const expected of [
        ["yellow", "#FFFF00"], ["green", "#00FF00"], ["cyan", "#00FFFF"], ["magenta", "#FF00FF"],
        ["blue", "#0000FF"], ["red", "#FF0000"], ["darkBlue", "#000080"], ["darkCyan", "#008080"],
        ["darkGreen", "#008000"], ["darkMagenta", "#800080"], ["darkRed", "#800000"], ["darkYellow", "#808000"],
        ["lightGray", "#C0C0C0"], ["darkGray", "#808080"], ["black", "#000000"], ["white", "#FFFFFF"]
      ]) {
        const res = resolveWordHighlightColor(expected[0]);
        assert.equal(res.name, expected[0]);
        assert.equal(res.hex, expected[1]);
        assert.equal(res.isNone, false);
      }
      assert.equal(resolveWordHighlightColor("none").isNone, true);
      assert.equal(resolveWordHighlightColor("#FFCD00").name, "yellow");

      const mainBtn = ribbonContainer.querySelector('button[data-command-id="writer.color.highlight"]');
      const arrowBtn = ribbonContainer.querySelector('button[data-split-arrow="writer.color.highlight"]');
      mainBtn.focus();
      mainBtn.dispatchEvent({ type: "keydown", key: "ArrowDown" });
      const popover = doc.body.querySelector('[data-color-picker-popover="writer.color.highlight"]');
      assert.ok(popover, "ArrowDown phải mở popover highlight");
      const firstFocus = doc.activeElement;
      doc.dispatchEvent({ type: "keydown", key: "ArrowRight" });
      assert.notEqual(doc.activeElement, firstFocus, "ArrowRight phải chuyển ô focus");
      doc.dispatchEvent({ type: "keydown", key: "Escape" });
      assert.equal(doc.body.querySelector('[data-color-picker-popover]'), null);
      assert.equal(doc.activeElement, arrowBtn, "Escape phải trả focus về nút mũi tên");
    });

    await test("U-L3 Help & i18n: có hướng dẫn tiếng Việt cụ thể và đủ khóa VI/EN cho 16 màu + Không tô màu", () => {
      const helpEntry = WRITER_HELP_ENTRIES.find((entry) => entry.id === "writer.text.basicFormat");
      const helpText = [helpEntry?.summary, ...(helpEntry?.steps || [])].join(" ");
      assert.ok(
        helpText.includes("Tô sáng") && helpText.includes("Không tô màu") && helpText.includes("Trang đầu") && helpText.includes("Phông chữ"),
        "Help tiếng Việt phải hướng dẫn cụ thể tab/nhóm, 15 màu tô sáng và Không tô màu"
      );
      assert.ok(viStrings.colorPicker?.noHighlight && enStrings.colorPicker?.noHighlight, "Thiếu khóa i18n noHighlight");
      for (const name of [...WORD_HIGHLIGHT_COLORS.map((c) => c.name), "white"]) {
        assert.ok(viStrings.colorPicker?.highlightColors?.[name], `Thiếu VI highlightColors.${name}`);
        assert.ok(enStrings.colorPicker?.highlightColors?.[name], `Thiếu EN highlightColors.${name}`);
      }
    });
  } finally {
    closeActiveColorPicker();
    globalUnoBridge.activeDocument = prevActiveDoc;
    globalThis.document = prevDocument;
    globalThis.window = prevWindow;
    globalThis.requestAnimationFrame = prevRaf;
    if (prevHlHandler) globalCommandBus.bindHandler("writer.color.highlight", prevHlHandler);
    if (prevHlState) globalCommandBus.updateState("writer.color.highlight", prevHlState);
  }

  return results;
}
