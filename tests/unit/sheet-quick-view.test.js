import {
  ViewWindowCache,
  captureQuickViewState,
  formatQuickViewDisplay,
  mapFormatBlocks,
  mapMergeSpans,
  mapNumFmtBlocks,
  quickViewColumnLabel,
  restoreQuickViewState,
  SheetQuickView,
  viewFormatToStyle
} from "../../apps/sheet/sheet-quick-view.js";

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

function equal(actual, expected, message) {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    throw new Error(`${message}: expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`);
  }
}

export async function runSheetQuickViewTests() {
  const results = [];
  const test = async (name, fn) => {
    try {
      await fn();
      results.push({ name, pass: true });
    } catch (error) {
      results.push({ name, pass: false, error: error.message });
    }
  };

  await test("P8 quick view ánh xạ chỉ số cột sang nhãn Excel", () => {
    equal([0, 25, 26, 701, 16383].map(quickViewColumnLabel), ["A", "Z", "AA", "ZZ", "XFD"], "column labels");
  });

  await test("P8 quick view ánh xạ block định dạng UNO sang CSS", () => {
    const style = viewFormatToStyle({
      font: "Arial", size: 12.5, weight: 150, posture: "ITALIC", underline: 1,
      strike: 1, color: 0x123456, bg: 0xfef3c7, halign: "CENTER", valign: "BOTTOM", wrap: true
    });
    equal(style, {
      fontFamily: "Arial", fontSize: "12.5pt", fontWeight: "700", fontStyle: "italic",
      color: "#123456", backgroundColor: "#fef3c7", textAlign: "center",
      verticalAlign: "bottom", whiteSpace: "pre-wrap", textDecoration: "underline line-through"
    }, "format style");
  });

  await test("XV3 quick view đổi viền ô của XLSX sang border CSS", () => {
    const khung = viewFormatToStyle({
      border: { t: "thin|#000000", r: "medium|#4472c4", b: "double|#ff0000", l: "dotted|#888888" }
    });
    equal([khung.borderTop, khung.borderRight, khung.borderBottom, khung.borderLeft], [
      "1px solid #000000", "2px solid #4472c4", "3px double #ff0000", "1px dotted #888888"
    ], "border edges");

    // Cạnh không khai PHẢI vắng mặt để ô giữ lưới xám mặc định, không bị xóa đường kẻ.
    const chiDuoi = viewFormatToStyle({ border: { b: "thick|#000000" } });
    equal(chiDuoi.borderBottom, "3px solid #000000", "bottom only");
    assert(!("borderTop" in chiDuoi) && !("borderLeft" in chiDuoi) && !("borderRight" in chiDuoi),
      "cạnh không khai không được sinh style");
    assert(!("borderTop" in viewFormatToStyle({})), "ô không viền không sinh border nào");

    // Kiểu lạ/chuỗi rác không được biến thành viền sai; màu thiếu thì vẽ đen như Excel.
    const la = viewFormatToStyle({ border: { t: "khongcokieunay|#000000", b: "hair", l: "dashDot|#000000" } });
    assert(!("borderTop" in la), "kiểu viền lạ phải bị bỏ");
    equal(la.borderBottom, "1px solid #000000", "hair không màu -> đen");
    equal(la.borderLeft, "1px dashed #000000", "dashDot -> dashed");
  });

  await test("XV3 quick view chia viền sang ô kề để lưới xám không che cạnh trái/trên", () => {
    const mapped = mapFormatBlocks([
      { r0: 1, c0: 1, r1: 1, c1: 1, border: { t: "thin|#000000", l: "thin|#000000" } }
    ], 3, 3);
    equal(mapped[1][1].borderTop, "1px solid #000000", "ô gốc giữ viền trên");
    equal(mapped[0][1].borderBottom, "1px solid #000000", "ô trên nhận viền dưới cùng màu");
    equal(mapped[1][0].borderRight, "1px solid #000000", "ô bên trái nhận viền phải cùng màu");
    assert(mapped[0][0] === null, "ô không kề cạnh nào thì vẫn không có style");
    assert(!("borderTop" in mapped[0][1]), "không được thêm cạnh mà tài liệu không khai");

    const giu = mapFormatBlocks([
      { r0: 0, c0: 0, r1: 0, c1: 0, border: { r: "thick|#ff0000" } },
      { r0: 0, c0: 1, r1: 0, c1: 1, border: { l: "thin|#000000" } }
    ], 1, 2);
    equal(giu[0][0].borderRight, "3px solid #ff0000", "cạnh ô kề đã tự khai thì không bị ghi đè");
  });

  await test("P8 quick view block định dạng phủ đúng vùng tương đối", () => {
    const mapped = mapFormatBlocks([
      { r0: 0, c0: 0, r1: 1, c1: 0, weight: 150 },
      { r0: 0, c0: 1, r1: 1, c1: 2, bg: 255 }
    ], 2, 3);
    assert(mapped[0][0].fontWeight === "700" && mapped[1][0].fontWeight === "700", "bold block must cover first column");
    assert(mapped[0][1].backgroundColor === "#0000ff" && mapped[1][2].backgroundColor === "#0000ff", "background block must cover rectangle");
  });

  await test("P8 quick view cache gộp hai yêu cầu cửa sổ đang chạy", async () => {
    const cache = new ViewWindowCache(3);
    let calls = 0;
    const loader = async () => { calls += 1; return { values: [["A1"]] }; };
    const [a, b] = await Promise.all([cache.getOrLoad("0:0:0", loader), cache.getOrLoad("0:0:0", loader)]);
    assert(calls === 1, `loader called ${calls} times`);
    assert(a === b && a.values[0][0] === "A1", "both callers must share the same window");
  });

  await test("P8 quick view cache giới hạn LRU, không giữ toàn workbook", () => {
    const cache = new ViewWindowCache(2);
    cache.set("a", 1); cache.set("b", 2); cache.get("a"); cache.set("c", 3);
    assert(cache.get("b") === undefined, "least-recent window must be evicted");
    assert(cache.get("a") === 1 && cache.get("c") === 3, "recent windows must remain");
  });

  await test("P8 quick view cache bỏ lỗi để cuộn có thể thử lại", async () => {
    const cache = new ViewWindowCache(2);
    let calls = 0;
    try { await cache.getOrLoad("x", async () => { calls += 1; throw new Error("UNO tạm bận"); }); } catch {}
    const value = await cache.getOrLoad("x", async () => { calls += 1; return 42; });
    assert(calls === 2 && value === 42, "failed request must not poison the cache");
  });

  await test("P1 quick view nhận kích thước sheet lười từ cửa sổ đầu tiên", () => {
    const view = new SheetQuickView();
    view.sheets = [{ name: "Chi tiết", rows: 1, cols: 1, dimensions_known: false }];
    assert(view._applyWindowDimensions({ sheet_rows: 1200, sheet_cols: 24 }), "first window supplies used dimensions");
    assert(view.sheets[0].rows === 1200 && view.sheets[0].cols === 24 && view.sheets[0].dimensions_known, "sheet can scroll using its discovered range");
  });

  await test("P1 local XLSX preview gắn UNO mà giữ sheet đang chọn", async () => {
    const calls = [];
    const view = new SheetQuickView({
      bridge: { sheetViewWindow: async (...args) => {
        calls.push(args);
        return { ok: true, values: [["UNO"]], formulas: [[""]], strings: [["UNO"]], formats: [], col_widths: [2646], row_heights: [529], col_hidden: [false], row_hidden: [false], sheet_rows: 20, sheet_cols: 10 };
      } },
      timers: { setTimeout, clearTimeout }
    });
    view.active = true;
    view.docId = "xlsx-preview-local";
    view.viewport = { scrollTop: 0, scrollLeft: 0 };
    view.sheets = [{ name: "Sheet1", rows: 42, cols: 3 }, { name: "Sheet2", rows: 1, cols: 1 }];
    view.activeSheet = 1;

    const attached = await view.attachEngine({
      doc_id: "uno-doc-1", sourcePath: "E:\\sample.xlsx", sheet: 0,
      sheets: [{ name: "Sheet1", rows: 42, cols: 3 }, { name: "Sheet2", rows: 1, cols: 1, dimensions_known: false }],
      r0: 0, c0: 0,
      window: { ok: true, values: [["FIRST"]], formulas: [[""]], strings: [["FIRST"]], formats: [], col_widths: [2646], row_heights: [529], col_hidden: [false], row_hidden: [false] }
    });

    assert(attached && view.docId === "uno-doc-1", "the UNO session replaces the preview session id");
    assert(view.activeSheet === 1 && view.sheets[view.activeSheet].name === "Sheet2", "the sheet selected during preview is retained by name");
    equal(calls[0], ["uno-doc-1", 1, 0, 0, 0, 0, true, true], "the newly selected sheet receives its first UNO query");
    assert(view.sheets[1].rows === 20 && view.sheets[1].cols === 10, "the attached sheet dimensions enable scrolling");
  });

  await test("P1 quick view lấy viewport từ XLSX trước UNO và chuyển sang UNO sau attach", async () => {
    const calls = [];
    const view = new SheetQuickView({
      bridge: {
        sheetXlsxPreviewWindow: async (...args) => { calls.push(["xlsx", ...args]); return { ok: true, values: [["LOCAL"]], sheet_rows: 1000, sheet_cols: 50 }; },
        sheetViewWindow: async (...args) => { calls.push(["uno", ...args]); return { ok: true, values: [["UNO"]] }; }
      },
      timers: { setTimeout, clearTimeout }
    });
    view.active = true;
    view.docId = "xlsx-preview-local";
    view.sourcePath = "E:\\sample.xlsx";
    view.sheets = [{ name: "Sheet1", rows: 1000, cols: 50 }];
    view.viewport = { scrollTop: 2000, scrollLeft: 2100 };
    await view._requestVisibleWindow();
    equal(calls[0], ["xlsx", "E:\\sample.xlsx", 0, 40, 20, 79, 39], "early scroll reads its local XLSX viewport");

    view.docId = "view1_123";
    view.cache.clear();
    await view._requestVisibleWindow();
    equal(calls[1], ["uno", "view1_123", 0, 40, 20, 79, 39, true, true], "the attached view switches to the UNO bridge");
  });

  await test("P1 click trong quick view không để grid nền chiếm focus bàn phím", () => {
    const cell = { dataset: { row: "41", col: "2" }, classList: { add() {} } };
    let stopped = false;
    const view = new SheetQuickView();
    view.active = true;
    view.sheets = [{ name: "Sheet1", rows: 100, cols: 10 }];
    view.root = {
      focus() {},
      querySelectorAll: () => []
    };
    view._handleClick({
      stopPropagation() { stopped = true; },
      target: { closest: selector => selector === ".vno-sheet-quick-cell" ? cell : null }
    });
    assert(stopped && view.selected.row === 41 && view.selected.col === 2, "quick view handles the click without bubbling to SheetGrid");
  });

  await test("P1 quick view giữ sửa ô và Ctrl+Z/Ctrl+Y trong journal", () => {
    const view = new SheetQuickView({ timers: { setTimeout, clearTimeout } });
    view.active = true;
    const cell = { dataset: { row: "1", col: "0", value: "before" }, style: {} };
    view.root = { querySelectorAll: () => [cell] };
    view.sheets = [{ name: "Sheet1", rows: 10, cols: 5 }];
    view.selected = { row: 1, col: 0 };
    view._queueValueEdit(1, 0, "TEST123");
    assert(view.valueOverrides.get("0:1:0") === "TEST123", "typed value must appear in the quick model");
    assert(view._undoPendingEdit() && view.valueOverrides.get("0:1:0") === "before", "undo restores the original value");
    assert(view._redoPendingEdit() && view.valueOverrides.get("0:1:0") === "TEST123", "redo restores the typed value");
  });

  await test("P1 delete and cell formatting remain undoable while hydration is pending", () => {
    const view = new SheetQuickView({ timers: { setTimeout, clearTimeout } });
    view.active = true;
    const cell = { dataset: { row: "1", col: "0", value: "existing" }, style: { fontWeight: "normal" } };
    view.root = { querySelectorAll: () => [cell] };
    view.sheets = [{ name: "Sheet1", rows: 10, cols: 5 }];
    view.selected = { row: 1, col: 0 };
    view._queueValueEdit(1, 0, "");
    assert(view.valueOverrides.get("0:1:0") === "", "delete is visible in the quick view");
    assert(view._undoPendingEdit() && view.valueOverrides.get("0:1:0") === "existing", "undo restores a deleted value");
    assert(view._redoPendingEdit() && view.valueOverrides.get("0:1:0") === "", "redo clears the value again");
    view._toggleQuickStyle("fontWeight", "bold", "normal");
    assert(view.styleOverrides.get("0:1:0")?.fontWeight === "bold", "format command changes the quick style");
    assert(view._undoPendingEdit() && view.styleOverrides.get("0:1:0")?.fontWeight === "normal", "undo restores the original style");
    assert(view._redoPendingEdit() && view.styleOverrides.get("0:1:0")?.fontWeight === "bold", "redo reapplies cell formatting");
  });

  await test("P1 paste is one undoable group and replays only applied edits into the full grid", () => {
    const view = new SheetQuickView({ timers: { setTimeout, clearTimeout } });
    view.active = true;
    view.root = { querySelectorAll: () => [] };
    view.sheets = [{ name: "Sheet1", rows: 10, cols: 5 }];
    view.selected = { row: 1, col: 0 };
    view._pasteText("a\tb\nc\td");
    assert(view.pendingHistory.length === 1 && view.pendingHistory[0].edits.length === 4, "a 2x2 paste is one history group");
    view._undoPendingEdit();
    const grid = {
      activeSheet: "Sheet1", cellsData: new Map(), undoStack: [], redoStack: [],
      setCellValue(col, row, value) { this.cellsData.set(`${col}${row}`, { val: value, formula: "", style: {} }); },
      _recordHistory(action) { this.undoStack.push(action); this.redoStack = []; },
      undo() {
        const action = this.undoStack.pop(); if (!action) return false;
        for (const [key, value] of Object.entries(action.before)) value ? this.cellsData.set(key, value) : this.cellsData.delete(key);
        this.redoStack.push(action); return true;
      },
      redo() {
        const action = this.redoStack.pop(); if (!action) return false;
        for (const [key, value] of Object.entries(action.after)) value ? this.cellsData.set(key, value) : this.cellsData.delete(key);
        this.undoStack.push(action); return true;
      },
      selectCell() {}, _renderVirtualRows() {}
    };
    assert(view.applyPendingEditsToGrid(grid), "journal must replay once after hydration");
    assert(!grid.cellsData.has("A1") && !grid.cellsData.has("B1"), "undone paste must restore absent cells as absent");
    assert(grid.undoStack.length === 0 && grid.redoStack.length === 1, "hydration keeps the undone paste available for redo");
    assert(grid.redo() && grid.cellsData.get("A1")?.val === "a" && grid.cellsData.get("B2")?.val === "d", "redo after hydration reapplies the full paste");
  });

  await test("P8 quick view chụp sheet, ô chọn và neo cuộn", () => {
    equal(captureQuickViewState({
      sheets: [{ name: "Tổng hợp" }, { name: "Chi tiết" }], activeSheet: 1,
      selected: { row: 20003, col: 4 }, anchorRow: 19998, anchorCol: 2
    }), {
      sheetName: "Chi tiết", sheetIndex: 1, selectedRow: 20003, selectedCol: 4,
      anchorRow: 19998, anchorCol: 2
    }, "captured state");
  });

  await test("P8 chuyển sang lưới thật giữ sheet, ô chọn và vị trí cuộn", () => {
    const calls = [];
    const grid = {
      sheets: ["Tổng hợp", "Chi tiết"], activeSheet: "Tổng hợp", rowHeight: 26, defaultColWidth: 100,
      viewport: { scrollTop: 0, scrollLeft: 0 },
      switchSheet(name, options) { calls.push(["sheet", name, options]); this.activeSheet = name; },
      selectCell(col, row) { calls.push(["cell", col, row]); },
      _rowTop(row) { return (row - 1) * 30; },
      _colLeft(col) { return (col - 1) * 90; },
      _onViewportScroll() { calls.push(["scroll"]); }
    };
    const restored = restoreQuickViewState(grid, {
      sheetName: "Chi tiết", sheetIndex: 1, selectedRow: 20003, selectedCol: 4,
      anchorRow: 19998, anchorCol: 2
    });
    assert(restored, "restore should succeed");
    equal(calls[0], ["sheet", "Chi tiết", { skipSave: true }], "sheet transition");
    equal(calls[1], ["cell", "E", 20003], "selected cell transition");
    assert(grid.viewport.scrollTop === 599910 && grid.viewport.scrollLeft === 180, "scroll anchor transition");
  });

  await test("P8 quick view failure retry reopens source once and keeps the preview readable", async () => {
    const { SheetQuickView } = await import("../../apps/sheet/sheet-quick-view.js");
    const makeElement = () => ({ attrs: {}, listeners: {}, children: [], classList: { add() {}, remove() {} }, setAttribute(n, v) { this.attrs[n] = v; }, addEventListener(n, fn) { this.listeners[n] = fn; }, appendChild(child) { this.children.push(child); }, remove() {} });
    const status = makeElement();
    let opens = 0, closes = 0, openedPath = null;
    const view = new SheetQuickView({
      documentRef: { createElement: makeElement },
      getSourceFilePath: () => "E:\\báo cáo.xlsx",
      reopenFile: async path => { opens += 1; openedPath = path; return { status: "ok" }; },
      grid: { container: { classList: { remove() {} } } },
      bridge: { sheetViewClose: async () => { closes += 1; } }
    });
    view.active = true; view.docId = "doc"; view.root = makeElement(); view.status = status;
    await view.failFullLoad();
    const retry = status.children[0];
    assert(retry?.textContent === "Thử lại" && retry.attrs["aria-label"], "failure exposes accessible retry");
    await retry.listeners.click();
    assert(opens === 1 && openedPath === "E:\\báo cáo.xlsx", "retry reopens the source once");
    assert(closes === 0 && view.active === true, "the readable preview stays until the user closes the window");
    assert(/Đã mở bản gốc/.test(status.textContent) && /chép lại/.test(status.textContent), `success message expected: ${status.textContent}`);
  });

  await test("P8 quick view retry: a Python error result is shown again with the button, never treated as success", async () => {
    const { SheetQuickView } = await import("../../apps/sheet/sheet-quick-view.js");
    const makeElement = () => ({ attrs: {}, listeners: {}, children: [], classList: { add() {}, remove() {} }, setAttribute(n, v) { this.attrs[n] = v; }, addEventListener(n, fn) { this.listeners[n] = fn; }, appendChild(child) { this.children.push(child); }, remove() {} });
    const status = makeElement();
    let opens = 0;
    const view = new SheetQuickView({
      documentRef: { createElement: makeElement },
      getSourceFilePath: () => "E:\\x.xlsx",
      reopenFile: async () => { opens += 1; return { status: "error", message: "Tệp đang bị khóa" }; },
      grid: { container: { classList: { remove() {} } } },
      bridge: { sheetViewClose: async () => {} }
    });
    view.active = true; view.docId = "doc"; view.root = makeElement(); view.status = status;
    await view.failFullLoad();
    const retry = status.children[0];
    const first = await retry.listeners.click();
    assert(opens === 1 && /Tệp đang bị khóa/.test(status.textContent), `error text expected: ${status.textContent}`);
    assert(retry.disabled === false && status.children.includes(retry), "button is available again for another attempt");
    assert(first === undefined || first === false, "not reported as success");
    view._retrying = false;
    await view.retryFullLoad();
    assert(opens === 2, "a second attempt is possible after a failure");
  });

  await test("P8 quick view without a reopen callback keeps the preview readable and shows no button", async () => {
    const { SheetQuickView } = await import("../../apps/sheet/sheet-quick-view.js");
    const makeElement = () => ({ attrs: {}, children: [], classList: { add() {}, remove() {} }, setAttribute() {}, addEventListener() {}, appendChild(child) { this.children.push(child); }, remove() {} });
    const status = makeElement();
    const view = new SheetQuickView({ documentRef: { createElement: makeElement }, grid: { container: { classList: { remove() {} } } }, bridge: {} });
    view.active = true; view.docId = "doc"; view.root = makeElement(); view.status = status;
    await view.failFullLoad();
    assert(status.children.length === 0 && /chép lại nội dung sửa/.test(status.textContent), "no button, preserve temporary edits before reopening");
  });

  await test("P8 quick view reports 100 percent after full model load", () => {
    let shellStatus = "";
    const view = new SheetQuickView({ shell: { setStatus: text => { shellStatus = text; } } });
    view.active = true;
    view.root = {};
    view.status = { textContent: "" };
    view.updateProgress("Đã nạp đầy đủ", 100);
    assert(view.status.textContent === "Đã nạp đầy đủ 100%", `quick-view status: ${view.status.textContent}`);
    assert(shellStatus === "Đã nạp đầy đủ 100%", `application status: ${shellStatus}`);
  });

  await test("Xem nhanh đổi serial ngày Excel thành chuỗi ngày khi có numFmt", () => {
    const first = formatQuickViewDisplay(43773, "43773", "dd/mm/yyyy", { useLocalNumFmt: true });
    assert(first.display === "04/11/2019", `Excel serial 43773 is 4/11/2019, got ${first.display}`);
    const brief = formatQuickViewDisplay(43788, "43788", "dd/mm/yyyy", { useLocalNumFmt: true });
    assert(brief.display === "19/11/2019", `Excel serial 43788 is 19/11/2019, got ${brief.display}`);
  });

  await test("Xem nhanh áp dụng #,##0 thành số có dấu phân cách", () => {
    const { display } = formatQuickViewDisplay(1234, "1234", "#,##0", { useLocalNumFmt: true });
    assert(display === "1,234", `thousands format, got ${display}`);
  });

  await test("Xem nhanh không có numFmt giữ nguyên hành vi cũ", () => {
    const number = formatQuickViewDisplay(43773, "43773", "", { useLocalNumFmt: true });
    assert(number.display === "43773" && number.value === 43773, "missing numFmt keeps the raw formatted string");
    const uno = formatQuickViewDisplay(43773, "19/11/2019", "dd/mm/yyyy", { useLocalNumFmt: false });
    assert(uno.display === "19/11/2019", "UNO strings stay authoritative after attachEngine");
    const text = formatQuickViewDisplay("0000088", "ignored", "0000000", { useLocalNumFmt: true });
    assert(text.display === "0000088", "string cells keep their stored text");
  });

  await test("Xem nhanh ô gộp: ô trên-trái trải, ô bị phủ không vẽ", () => {
    const { skip, span } = mapMergeSpans([{ r0: 0, c0: 0, r1: 0, c1: 5 }, { r0: 1, c0: 0, r1: 1, c1: 1 }], 3, 6);
    assert(span[0][0].colSpan === 6 && span[0][0].rowSpan === 1, "A1:F1 spans six columns");
    assert(skip[0][1] && skip[0][5] && !skip[0][0], "covered cells of the first merge are skipped");
    assert(span[1][0].colSpan === 2 && skip[1][1] && !skip[1][0], "A2:B2 spans two columns");
    assert(!skip[2][0] && span[2][0] == null, "unmerged cells stay as single cells");
    const empty = mapMergeSpans([], 2, 2);
    assert(!empty.skip[0][0] && empty.span[0][0] == null, "no merges keeps the old grid");
  });

  await test("Xem nhanh mapNumFmtBlocks ghi mã lên đúng ô", () => {
    const mapped = mapNumFmtBlocks([{ r0: 0, c0: 4, r1: 0, c1: 4, numFmt: "dd/mm/yyyy" }, { r0: 0, c0: 0, r1: 0, c1: 0, numFmt: "General" }], 1, 5);
    assert(mapped[0][4] === "dd/mm/yyyy", "date format lands on column E");
    assert(mapped[0][0] === "", "General does not replace the old display path");
  });

  await test("Xem nhanh vẽ colspan cho ô gộp trên đường XLSX cục bộ", async () => {
    const created = [];
    const spacer = { style: {} };
    const doc = {
      createElement(tag) {
        const el = {
          tagName: tag, children: [], style: {}, dataset: {}, className: "", textContent: "",
          classList: { add() {}, remove() {} },
          setAttribute() {},
          appendChild(child) { this.children.push(child); return child; }
        };
        Object.defineProperty(el, "colSpan", {
          configurable: true,
          get() { return this._cs || 1; },
          set(value) { this._cs = value; }
        });
        Object.defineProperty(el, "rowSpan", {
          configurable: true,
          get() { return this._rs || 1; },
          set(value) { this._rs = value; }
        });
        created.push(el);
        return el;
      }
    };
    const layer = { child: null, replaceChildren(node) { this.child = node; } };
    const view = new SheetQuickView({ documentRef: doc, timers: { setTimeout, clearTimeout } });
    view.docId = "xlsx-preview-local";
    view.layer = layer;
    view.viewport = { clientWidth: 800, clientHeight: 400 };
    view.root = { querySelector: () => spacer };
    view.sheets = [{ name: "Data", rows: 10, cols: 10 }];
    await view._renderWindow(0, 0, {
      values: [["Bảng Nhập VAT", "", "x"], ["hint", "", ""], ["1", "2", 43773]],
      strings: [["Bảng Nhập VAT", "", "x"], ["hint", "", ""], ["1", "2", "43773"]],
      formulas: [["", "", ""], ["", "", ""], ["", "", ""]],
      formats: [{ r0: 2, c0: 2, r1: 2, c1: 2, numFmt: "dd/mm/yyyy" }],
      merges: [{ r0: 0, c0: 0, r1: 0, c1: 1 }],
      col_widths: [2646, 2646, 2646],
      row_heights: [529, 529, 529],
      col_hidden: [false, false, false],
      row_hidden: [false, false, false]
    });
    const tds = created.filter(el => el.className === "vno-sheet-quick-cell");
    assert(tds[0].textContent === "Bảng Nhập VAT" && tds[0].colSpan === 2, "origin cell spans the merge");
    const dateCell = tds.find(el => el.dataset.row === "3" && el.dataset.col === "2");
    assert(dateCell?.textContent === "04/11/2019", `local numFmt formats the date, got ${dateCell?.textContent}`);
    const row1Cells = tds.filter(el => el.dataset.row === "1");
    assert(row1Cells.length === 2, `merged row omits the covered cell, got ${row1Cells.length}`);
  });

  await test("Xem nhanh đặt tên tệp thật lên tab ngay, không để 'Bảng tính 1.xlsx'", () => {
    const goi = [];
    const view = new SheetQuickView({
      shell: {
        documentName: "Bảng tính 1.xlsx",
        resetDocumentChrome: (...args) => { goi.push(args); },
      },
    });
    view.sourcePath = "E:\\VN OFice\\file test\\lan\\lan06.xlsx";
    assert(view._applyDocumentName(), "tên tệp được đặt lên tab");
    equal(goi[0], ["lan06.xlsx", "", false], "không kéo ribbon về Trang đầu và không ghi Tệp gần đây");

    // Đã đúng tên rồi thì không gọi lại — resetDocumentChrome xóa thông báo đang hiện.
    goi.length = 0;
    view.shell.documentName = "lan06.xlsx";
    assert(!view._applyDocumentName() && goi.length === 0, "không gọi lại khi tên đã đúng");

    // Không có shell (web/test) thì im lặng bỏ qua, không được ném lỗi.
    const khongShell = new SheetQuickView();
    khongShell.sourcePath = "E:\\a.xlsx";
    assert(!khongShell._applyDocumentName(), "không có shell thì bỏ qua");
  });

  await test("XV2: chữ tràn ĐÚNG số ô trống rồi cắt, không đè lên dữ liệu thật", () => {
    const view = new SheetQuickView();
    const data = {
      values: [["Trường Đại học Kinh tế Quốc dân", "", "", "Có chữ", "Sát bên"]],
      strings: [["Trường Đại học Kinh tế Quốc dân", "", "", "Có chữ", "Sát bên"]],
      col_widths: [2646, 2646, 2646, 2646, 2646]
    };
    assert(view._oTrong(data, 0, 1, 5) && view._oTrong(data, 0, 2, 5), "B và C trống");
    assert(!view._oTrong(data, 0, 3, 5), "D có chữ");
    assert(!view._oTrong(data, 0, 9, 5), "ô ngoài cửa sổ coi như không trống");
    assert(view._demOTrong(data, 0, 0, 5, 1) === 2, "A có đúng 2 ô trống bên phải rồi dừng");
    assert(view._demOTrong(data, 0, 4, 5, -1) === 0, "E bị D chặn ngay");

    // Số 0 là GIÁ TRỊ, không phải ô trống — lỗi kinh điển khi kiểm bằng falsy.
    const coSoKhong = { values: [["dài", 0]], strings: [["dài", "0"]] };
    assert(!view._oTrong(coSoKhong, 0, 1, 2), "ô chứa số 0 không phải ô trống");

    // Bề rộng lớp chữ = ô của mình + đúng phần trống, không hơn.
    const taoTd = () => {
      const td = { className: "", classList: { add() {} }, style: {}, children: [],
        textContent: "Trường Đại học Kinh tế Quốc dân",
        appendChild(child) { this.children.push(child); } };
      return td;
    };
    const doc = {
      createElement: () => ({
        className: "", style: {}, textContent: "", children: [],
        appendChild(child) { this.children.push(child); }
      })
    };
    view.document = doc;
    const td = taoTd();
    assert(view._choChuTran(td, data, 0, 0, 5), "A được tràn");
    const px = Math.round(2646 * 96 / 2540);
    assert(td.children[0].style.width === `${px * 3}px`,
      `lớp ngoài rộng 3 cột (A + B + C), nhận ${td.children[0].style.width}`);
    assert(td.children[0].style.left === "0px", "không lấn sang trái");
    // Lớp TRONG phải rộng đúng MỘT ô. Thiếu nó thì chữ căn giữa bị căn giữa trong cả dải
    // tràn rồi văng khỏi màn hình — đúng lỗi làm "mất" tiêu đề của lan06.
    const trong = td.children[0].children[0];
    assert(trong && trong.style.width === `${px}px`,
      `lớp trong rộng đúng một ô, nhận ${trong && trong.style.width}`);
    assert(trong.style.marginLeft === "0px", "lớp trong bắt đầu tại mép trái của ô");
    assert(String(trong.textContent).startsWith("Trường"), "chữ nằm ở lớp trong");

    const tdKhongTran = taoTd();
    assert(!view._choChuTran(tdKhongTran, data, 0, 4, 5), "E hai bên đều kín thì không tràn");
    assert(tdKhongTran.children.length === 0, "không bọc lớp chữ khi không tràn");
  });

  await test("XV2: hai ô không cùng tràn vào một ô trống, và tràn theo căn lề", () => {
    const view = new SheetQuickView();
    view.document = {
      createElement: () => ({
        className: "", style: {}, textContent: "", children: [],
        appendChild(child) { this.children.push(child); }
      })
    };
    const taoTd = () => ({ className: "", classList: { add() {} }, style: {}, children: [],
      textContent: "dài", appendChild(child) { this.children.push(child); } });
    // A có chữ, B trống, C có chữ — đúng tình huống làm chữ chồng nhau trên lan14.
    const data = { values: [["Phòng thi:", "", "DEC.TXLLNL1105.004"]],
      strings: [["Phòng thi:", "", "DEC.TXLLNL1105.004"]], col_widths: [2646, 2646, 2646] };
    const daChiem = [false, false, false];

    const tdA = taoTd();
    assert(view._choChuTran(tdA, data, 0, 0, 3, daChiem, "left"), "A căn trái tràn sang B");
    assert(daChiem[1] === true, "B đã bị A chiếm");

    const tdC = taoTd();
    assert(!view._choChuTran(tdC, data, 0, 2, 3, daChiem, "right"),
      "C căn phải KHÔNG được tràn vào B vì A đã chiếm");
    assert(tdC.children.length === 0, "C giữ nguyên, không chồng chữ lên A");

    // Căn trái thì không bao giờ tràn ngược sang trái.
    const data2 = { values: [["", "giữa", ""]], strings: [["", "giữa", ""]],
      col_widths: [2646, 2646, 2646] };
    const tdTrai = taoTd();
    view._choChuTran(tdTrai, data2, 0, 1, 3, [false, false, false], "left");
    assert(tdTrai.children[0].style.left === "0px", "căn trái: không lấn sang trái");
    const tdPhai = taoTd();
    view._choChuTran(tdPhai, data2, 0, 1, 3, [false, false, false], "right");
    assert(tdPhai.children[0].style.left === `${-Math.round(2646 * 96 / 2540)}px`,
      "căn phải: lấn sang trái đúng một cột");
  });

  await test("XV2: ô gộp đến sau được vá vào lưới đang hiển thị", async () => {
    let soLanVe = 0;
    const view = new SheetQuickView();
    view.active = true;
    view.activeSheet = 0;
    view._renderWindow = async (r0, c0, data) => {
      soLanVe++;
      view._cuaSoDangVe = { r0, c0, data };
    };
    const data = { values: [["x"]], merges: [], merges_pending: true };
    view._cuaSoDangVe = { r0: 0, c0: 0, data };

    assert(!(await view.applyMerges({ merges: [] })), "không có ô gộp thì bỏ qua");
    assert(!(await view.applyMerges({ sheet: 3, merges: [{ r0: 0, c0: 0, r1: 0, c1: 2 }] })),
      "ô gộp của sheet khác thì bỏ qua");
    assert(!(await view.applyMerges({ r0: 40, merges: [{ r0: 0, c0: 0, r1: 0, c1: 2 }] })),
      "cửa sổ đã cuộn đi chỗ khác thì bỏ qua");
    assert(soLanVe === 0, "chưa vẽ lại lần nào ở các trường hợp trên");

    assert(await view.applyMerges({ sheet: 0, r0: 0, c0: 0, merges: [{ r0: 0, c0: 0, r1: 0, c1: 2 }] }),
      "đúng sheet và đúng cửa sổ thì vá vào");
    assert(soLanVe === 1, "vẽ lại đúng một lần");
    equal(view._cuaSoDangVe.data.merges, [{ r0: 0, c0: 0, r1: 0, c1: 2 }], "ô gộp đã vào dữ liệu");
    assert(view._cuaSoDangVe.data.merges_pending === false, "hết trạng thái chờ");

    // Đang gõ trong ô thì không được vẽ lại dưới tay người dùng.
    view.editor = {};
    assert(!(await view.applyMerges({ merges: [{ r0: 1, c0: 0, r1: 1, c1: 1 }] })),
      "đang sửa ô thì hoãn");
    assert(soLanVe === 1, "không vẽ lại khi đang gõ");
  });

  return results;
}

