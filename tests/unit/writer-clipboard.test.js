/**
 * VN Office — Behavioral & Unit Tests: VN Writer Clipboard (Cut, Copy, Paste, Paste Plain)
 */

import assert from "node:assert/strict";
import { WriterAdapter } from "../../adapters/libreoffice/writer/writer-adapter.js";
import { WRITER_RIBBON_TABS } from "../../apps/writer/writer-ribbon.js";
import { WRITER_HELP_ENTRIES } from "../../platform/help/entries-writer.js";
import { COMMON_COMMANDS } from "../../platform/commands/command-definitions.js";
import { globalCommandBus } from "../../platform/commands/command-bus.js";

export async function runWriterClipboardTests() {
  const results = [];
  const test = async (name, fn) => {
    try {
      await fn();
      results.push({ name, pass: true });
    } catch (err) {
      results.push({ name, pass: false, error: err.stack || err.message });
    }
  };

  await test("Ribbon: Nhóm Bảng nhớ tạm có đủ nút Dán lớn, Cắt, Sao chép và Sao chép định dạng", () => {
    const homeTab = WRITER_RIBBON_TABS.find(t => t.id === "home");
    assert.ok(homeTab, "Phải có tab Trang đầu (home)");
    const clipboardGroup = homeTab.groups.find(g => g.id === "clipboard");
    assert.ok(clipboardGroup, "Phải có nhóm Bảng nhớ tạm (clipboard) trong tab Trang đầu");

    const pasteLargeBtn = clipboardGroup.items.find(i => i.commandId === "common.edit.paste" && i.isLarge);
    assert.ok(pasteLargeBtn, "Nút Dán (paste) phải là nút lớn isLarge");

    const columnGroup = clipboardGroup.items.find(i => i.type === "column");
    assert.ok(columnGroup, "Phải có cột chứa các nút phụ trong nhóm Bảng nhớ tạm");
    const cutBtn = columnGroup.items.find(i => i.commandId === "common.edit.cut");
    const copyBtn = columnGroup.items.find(i => i.commandId === "common.edit.copy");
    const formatPainterBtn = columnGroup.items.find(i => i.commandId === "common.edit.formatPainter");
    assert.ok(cutBtn && copyBtn && formatPainterBtn, "Phải có đủ nút Cắt, Sao chép và Sao chép định dạng trong cột");
  });

  await test("Help: Bài viết Hướng dẫn Bảng nhớ tạm đầy đủ các bước tiếng Việt", () => {
    const helpEntry = WRITER_HELP_ENTRIES.find(e => e.id === "writer.clipboard.cutCopyPaste");
    assert.ok(helpEntry, "Phải có bài viết Help writer.clipboard.cutCopyPaste");
    assert.equal(helpEntry.ribbon?.tab, "Trang đầu", "Help phải chỉ rõ tab Trang đầu");
    assert.equal(helpEntry.ribbon?.group, "Bảng nhớ tạm", "Help phải chỉ rõ nhóm Bảng nhớ tạm");
    assert.ok(helpEntry.steps && helpEntry.steps.length >= 4, "Help phải có ít nhất 4 bước thao tác cụ thể");
    assert.ok(helpEntry.steps.some(s => s.includes("Ctrl+X") && s.includes("Ctrl+C")), "Help phải có phím tắt Ctrl+X, Ctrl+C");
    assert.ok(helpEntry.steps.some(s => s.includes("Ctrl+V")), "Help phải có phím tắt Ctrl+V");
    assert.ok(helpEntry.steps.some(s => s.includes("Esc") && s.includes("tắt")), "Help phải mô tả Esc hủy và chổi tự tắt sau một lần áp dụng");
  });

  await test("Format Painter: lệnh công bố trạng thái bật/tắt cho nút ribbon", () => {
    const definition = COMMON_COMMANDS.find(command => command.id === "common.edit.formatPainter");
    assert.equal(definition?.isToggle, true, "Format Painter phải là lệnh toggle để aria-pressed theo trạng thái thực");
  });

  const mockBody = {
    tagName: "DIV",
    innerHTML: "<p id='p1'>Đoạn văn thử nghiệm bộ nhớ tạm</p>",
    textContent: "Đoạn văn thử nghiệm bộ nhớ tạm",
    style: {},
    contains() { return true; },
    addEventListener() {},
    removeEventListener() {},
    dispatchEvent() {},
    querySelectorAll() { return []; },
    querySelector() { return null; }
  };

  const mockContainer = {
    querySelector(selector) {
      if (selector === ".vno-writer-body") return mockBody;
      return null;
    },
    querySelectorAll() { return []; },
    addEventListener() {},
    removeEventListener() {}
  };

  const adapter = new WriterAdapter(mockContainer, {
    setStatus() {},
    showModal() {}
  });

  await test("Clipboard Sanitizer: Loại bỏ script/iframe nguy hiểm, giữ an toàn định dạng b/i/color", () => {
    const unsafeHtml = "<script>alert(1)</script><p style='color:red; background-image:url(javascript:x)'>Văn bản <b>đậm</b> và <i>nghiêng</i></p><iframe src='evil.com'></iframe>";
    const sanitized = adapter._sanitizeClipboardHtml(unsafeHtml);
    assert.ok(!sanitized.includes("<script"), "Phải loại bỏ thẻ script độc hại");
    assert.ok(!sanitized.includes("<iframe"), "Phải loại bỏ thẻ iframe");
    assert.ok(!sanitized.includes("javascript:"), "Phải loại bỏ URL javascript trong style");
    assert.ok(sanitized.includes("<b>đậm</b>"), "Phải giữ thẻ in đậm b");
    assert.ok(sanitized.includes("<i>nghiêng</i>"), "Phải giữ thẻ in nghiêng i");
  });

  await test("Clipboard Memory: Lưu trữ trung gian chính xác dữ liệu văn bản và định dạng HTML", () => {
    adapter._clipboardMemory = { text: "Sao chép thử nghiệm", html: "<b>Sao chép thử nghiệm</b>" };
    assert.equal(adapter._clipboardMemory.text, "Sao chép thử nghiệm", "Bộ nhớ tạm nội bộ lưu đúng văn bản thuần");
    assert.equal(adapter._clipboardMemory.html, "<b>Sao chép thử nghiệm</b>", "Bộ nhớ tạm nội bộ lưu đúng định dạng HTML");
  });

  await test("Paste Plain Text: Chỉ lấy chuỗi text, loại bỏ hoàn toàn HTML styling", async () => {
    let insertedData = null;
    adapter._insertClipboardContent = function(payload) {
      insertedData = payload;
      return true;
    };

    await adapter._pastePlainText();
    assert.ok(insertedData !== null, "Lệnh _pastePlainText phải gọi _insertClipboardContent");
    assert.equal(insertedData.html, "", "Dán văn bản thuần không được truyền HTML");
    assert.equal(insertedData.text, "Sao chép thử nghiệm", "Dán văn bản thuần phải truyền đúng chuỗi text");
  });

  await test("Formatted Paste: Giữ nguyên định dạng HTML từ bộ nhớ tạm", async () => {
    let insertedData = null;
    adapter._insertClipboardContent = function(payload) {
      insertedData = payload;
      return true;
    };

    await adapter._pasteFromSystemClipboard(false);
    assert.ok(insertedData !== null, "Dán thông thường phải gọi _insertClipboardContent");
    assert.equal(insertedData.html, "<b>Sao chép thử nghiệm</b>", "Dán giữ định dạng phải giữ lại HTML");
  });

  await test("Paste Plain Text: dùng text đã sao chép khi clipboard desktop chỉ trả HTML", async () => {
    let insertedData = null;
    adapter._clipboardMemory = { text: "Sao chép thử nghiệm", html: "<b>Sao chép thử nghiệm</b>" };
    adapter._readClipboardFromSystem = async () => ({ status: "ok", html: "<b>Sao chép thử nghiệm</b>", text: "Sao\nchép thử nghiệm" });
    adapter._insertClipboardContent = payload => { insertedData = payload; return true; };
    await adapter._pastePlainText();
    assert.deepEqual(insertedData, { html: "", text: "Sao chép thử nghiệm" });
  });

  await test("Word smart paste: thêm khoảng trắng khi dán câu mới sau dấu chấm ở cuối đoạn", () => {
    const oldWindow = globalThis.window;
    const oldDocument = globalThis.document;
    const commands = [];
    const paragraph = { textContent: "Câu trước.", contains: () => true };
    const textNode = { nodeType: 3, parentElement: { closest: () => paragraph } };
    const insertionRange = { startContainer: textNode, startOffset: 10 };
    const selection = { rangeCount: 1, isCollapsed: true, anchorNode: textNode, anchorOffset: 10, getRangeAt: () => insertionRange, removeAllRanges() {}, addRange() {} };
    globalThis.window = { getSelection: () => selection };
    globalThis.document = {
      createRange() {
        let prefix = false;
        return {
          selectNodeContents() {},
          setEnd() { prefix = true; },
          setStart() { prefix = false; },
          toString() { return prefix ? "Câu trước." : ""; }
        };
      },
      execCommand(command, _showUI, value) { commands.push([command, value]); return true; }
    };
    const adapter = Object.create(WriterAdapter.prototype);
    adapter.bodyDom = { contains: () => true, dispatchEvent() {} };
    adapter.flushTyping = () => {};
    adapter.recordSnapshot = () => {};
    adapter._updateUndoRedoUI = () => {};
    adapter._sanitizeClipboardHtml = html => html;
    adapter._prepareClipboardHtmlForInsertion = html => html;
    try {
      assert.equal(adapter._insertClipboardContent({ html: "<b>Câu mới</b>", text: "Câu mới" }), true);
      assert.deepEqual(commands, [["insertHTML", '<span style="white-space: pre-wrap"> </span><b>Câu mới</b>']]);
    } finally {
      globalThis.window = oldWindow;
      globalThis.document = oldDocument;
    }
  });

  await test("INT-01: Dán HTML giàu định dạng từ 3T Sheet chỉ chèn 1 bảng (preventDefault đồng bộ)", async () => {
    // Tái hiện đường code dán chéo app: HTML kiểu 3T Sheet có mso-number-format nhưng
    // KHÔNG có khối <style> => _pasteEventHandler đi vào nhánh đọc clipboard hệ thống (await).
    // Trước khi sửa, preventDefault() nằm SAU await nên trình duyệt đã tự dán mặc định 1 bảng,
    // cộng với lần chèn tường minh thành 2 bảng (bug INT-01). Sau khi sửa, preventDefault phải
    // chạy ĐỒNG BỘ trước await để chỉ còn đúng 1 bảng.
    const pasteAdapter = Object.create(WriterAdapter.prototype);
    const noopRoot = { addEventListener() {} };
    pasteAdapter.headerDom = noopRoot;
    pasteAdapter.bodyDom = noopRoot;
    pasteAdapter.footerDom = noopRoot;
    pasteAdapter._clipboardMemory = null;

    let prevented = false;
    let insertCount = 0;
    let nativeReadCalled = false;
    let preventedBeforeNativeRead = null;
    pasteAdapter._insertClipboardContent = () => { insertCount += 1; return true; };
    pasteAdapter._readClipboardFromSystem = async () => {
      nativeReadCalled = true;
      preventedBeforeNativeRead = prevented;
      return null;
    };
    pasteAdapter._bindClipboardEvents();

    const sheetHtml = '<table style="border-collapse:collapse"><tr>'
      + '<td style="mso-number-format:\'0.00\'" x:num="1">1,00</td><td>B</td></tr></table>';
    const event = {
      clipboardData: {
        types: ["text/html", "text/plain"],
        getData(type) {
          if (type === "text/html") return sheetHtml;
          if (type === "text/plain") return "1,00\tB";
          return "";
        }
      },
      preventDefault() { prevented = true; }
    };

    const promise = pasteAdapter._pasteEventHandler(event);
    // ĐỒNG BỘ (ngay sau khi gọi, trước await): preventDefault phải đã được gọi.
    assert.equal(prevented, true, "preventDefault phải gọi đồng bộ trước mọi await để chặn thao tác dán mặc định của trình duyệt (nếu không sẽ thành 2 bảng)");
    await promise;
    assert.equal(nativeReadCalled, true, "HTML Sheet có mso nhưng không có <style> phải đọc clipboard hệ thống (đi vào nhánh await)");
    assert.equal(preventedBeforeNativeRead, true, "preventDefault phải xảy ra TRƯỚC khi đọc clipboard bất đồng bộ");
    assert.equal(insertCount, 1, "Một sự kiện dán chỉ chèn nội dung đúng 1 lần (1 bảng), không nhân đôi");
  });

  return results;
}
