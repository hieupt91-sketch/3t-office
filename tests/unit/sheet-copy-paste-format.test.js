import assert from "node:assert/strict";
import { SheetGridController } from "../../apps/sheet/sheet-grid.js";
import { SheetAdapter } from "../../adapters/libreoffice/sheet/sheet-adapter.js";
import { globalCommandBus } from "../../platform/commands/command-bus.js";

function mockContainer() {
  return {
    style: {},
    className: "",
    classList: { add() {}, remove() {}, toggle() {}, contains: () => false },
    appendChild() {},
    querySelector: () => null,
    querySelectorAll: () => [],
    addEventListener: () => {},
    setAttribute() {},
    removeAttribute() {},
    dataset: {},
    innerHTML: ""
  };
}

export async function runSheetCopyPasteFormatTests() {
  const results = [];
  const test = async (name, fn) => {
    try {
      await fn();
      results.push({ name, pass: true });
    } catch (error) {
      results.push({ name, pass: false, error: error.message });
    }
  };

  await test("CommandBus common.edit.copy -> common.edit.paste preserves formatting attributes (bold, color, alignment, numberFormat)", async () => {
    const container = mockContainer();
    const grid = new SheetGridController(container, { isBlank: true });
    const adapter = new SheetAdapter(grid);
    adapter.attach();
    
    // Prepare A1 with value and formatting
    grid.selectCell("A", 1);
    grid.setCellValue("A", 1, "HelloBold");
    grid.setStyle("fontWeight", "bold");
    grid.setStyle("color", "#123456");
    grid.setStyle("textAlign", "center");
    grid.applyQuickNumberCategory("currency");

    const a1Before = grid.cellsData.get("A1");
    assert.equal(a1Before.val, "HelloBold");
    assert.equal(a1Before.style?.fontWeight, "bold");
    assert.equal(a1Before.style?.color, "#123456");
    assert.equal(a1Before.style?.textAlign, "center");
    assert.equal(a1Before.style?.numberFormat?.category, "currency");

    // Copy A1 via CommandBus
    const copyResult = await globalCommandBus.execute("common.edit.copy");
    assert.equal(copyResult, true, "common.edit.copy must return true");

    // Select C1 and Paste via CommandBus
    grid.selectCell("C", 1);
    const pasteResult = await globalCommandBus.execute("common.edit.paste");
    assert.equal(pasteResult, true, "common.edit.paste must return true");

    const c1Model = grid.cellsData.get("C1");
    assert.ok(c1Model, "Cell C1 must exist in cellsData");
    assert.equal(c1Model.val, "HelloBold", "C1 must have copied value");
    assert.equal(c1Model.style?.fontWeight, "bold", "C1 must retain fontWeight bold");
    assert.equal(c1Model.style?.color, "#123456", "C1 must retain color");
    assert.equal(c1Model.style?.textAlign, "center", "C1 must retain textAlign");
    assert.equal(c1Model.style?.numberFormat?.category, "currency", "C1 must retain numberFormat");
  });

  await test("CommandBus common.edit.cut -> common.edit.paste moves value and formatting attributes", async () => {
    const container = mockContainer();
    const grid = new SheetGridController(container, { isBlank: true });
    const adapter = new SheetAdapter(grid);
    adapter.attach();

    // Prepare B1 with value and bold
    grid.selectCell("B", 1);
    grid.setCellValue("B", 1, "CutVal");
    grid.setStyle("fontWeight", "bold");
    grid.setStyle("backgroundColor", "#ffff00");

    // Cut B1 via CommandBus
    await globalCommandBus.execute("common.edit.cut");

    // Select D1 and Paste
    grid.selectCell("D", 1);
    await globalCommandBus.execute("common.edit.paste");

    const b1After = grid.cellsData.get("B1");
    const d1After = grid.cellsData.get("D1");

    assert.equal(b1After?.val || "", "", "Source B1 value must be cleared on cut");
    assert.deepEqual(b1After?.style || {}, {}, "Source B1 formatting must be cleared on cut");
    assert.equal(d1After?.val, "CutVal", "Destination D1 must receive cut value");
    assert.equal(d1After?.style?.fontWeight, "bold", "Destination D1 must retain fontWeight bold");
    assert.equal(d1After?.style?.backgroundColor, "#ffff00", "Destination D1 must retain background color");
  });

  await test("CommandBus common.edit.pastePlain (Paste Values Only) pastes value only without copying formatting", async () => {
    const container = mockContainer();
    const grid = new SheetGridController(container, { isBlank: true });
    const adapter = new SheetAdapter(grid);
    adapter.attach();

    // Prepare A2 with value and formatting
    grid.selectCell("A", 2);
    grid.setCellValue("A", 2, "PlainVal");
    grid.setStyle("fontWeight", "bold");
    grid.setStyle("color", "#00ff00");

    // Copy A2
    await globalCommandBus.execute("common.edit.copy");

    // Select E2 and Paste Plain
    grid.selectCell("E", 2);
    await globalCommandBus.execute("common.edit.pastePlain");

    const e2Model = grid.cellsData.get("E2");
    assert.ok(e2Model, "Cell E2 must exist in cellsData");
    assert.equal(e2Model.val, "PlainVal", "E2 must receive value");
    assert.notEqual(e2Model.style?.fontWeight, "bold", "E2 must NOT copy fontWeight bold on pastePlain");
    assert.notEqual(e2Model.style?.color, "#00ff00", "E2 must NOT copy color on pastePlain");
  });

  await test("CommandBus copy/paste preserves a merged range through the app-local clipboard cache", async () => {
    const grid = new SheetGridController(mockContainer(), { isBlank: true });
    const adapter = new SheetAdapter(grid);
    adapter.attach();
    grid.setCellValue("A", 1, "Merged");
    grid.selectionRange = { start: { c: "A", r: 1 }, end: { c: "B", r: 2 } };
    grid.selectedCoord = { c: "A", r: 1 };
    grid.mergedRangesBySheet[grid.activeSheet] = [{ start: { c: "A", r: 1 }, end: { c: "B", r: 2 } }];

    await globalCommandBus.execute("common.edit.copy");
    grid.selectCell("D", 3);
    await globalCommandBus.execute("common.edit.paste");

    assert.equal(grid.cellsData.get("D3")?.val, "Merged");
    assert.ok(grid.getMergedRanges().some(range => range.start.c === "D" && range.start.r === 3 && range.end.c === "E" && range.end.r === 4), "D3:E4 must remain merged");
  });

  await test("Internal clipboard model wins over echoed bridge HTML so formulas use the real source range", async () => {
    const grid = new SheetGridController(mockContainer(), { isBlank: true });
    const adapter = new SheetAdapter(grid);
    grid.setCellValue("A", 10, 2);
    grid.setCellValue("B", 10, "=A10*2");
    grid.selectionRange = { start: { c: "A", r: 10 }, end: { c: "B", r: 10 } };
    grid.selectedCoord = { c: "A", r: 10 };
    const payload = adapter._captureSelectedClipboard();
    adapter._rememberClipboard(payload, "copy");
    adapter._readClipboardData = async () => ({ status: "ok", text: payload.text, html: payload.html });

    grid.selectCell("D", 3);
    await adapter._pasteIntoSelectedCell();

    assert.equal(grid.cellsData.get("D3")?.val, 2);
    assert.equal(grid.cellsData.get("E3")?.formula, "=D3*2", "Formula must shift from A10:B10 to D3:E3, not from parsed HTML A1:B1");
  });

  await test("Native paste of a clipboard image inserts it via grid.insertImage at the selected cell", async () => {
    const originalFileReader = globalThis.FileReader;
    globalThis.FileReader = class {
      readAsDataURL(_file) {
        this.result = "data:image/png;base64,iVBORw0KGgo=";
        Promise.resolve().then(() => this.onload?.({ target: { result: this.result } }));
      }
    };
    try {
      const grid = new SheetGridController(mockContainer(), { isBlank: true });
      const adapter = new SheetAdapter(grid);
      adapter._bindNativeClipboardEvents();
      assert.ok(adapter._nativeClipboardHandlers?.paste, "paste handler must be bound");

      let inserted = null;
      grid.insertImage = (src, anchor) => { inserted = { src, anchor }; return { id: "img-paste" }; };
      grid.selectedCoord = { c: "B", r: 3 };

      const imgFile = { type: "image/png", name: "pasted.png" };
      let prevented = false;
      const event = {
        target: { closest: () => null },
        clipboardData: {
          items: [{ kind: "file", type: "image/png", getAsFile: () => imgFile }],
          files: [imgFile],
          types: ["Files"],
          getData: () => ""
        },
        preventDefault() { prevented = true; }
      };

      await adapter._nativeClipboardHandlers.paste(event);

      assert.ok(inserted, "grid.insertImage must be called for a clipboard image");
      assert.ok(String(inserted.src).startsWith("data:image/"), "insertImage must receive a data:image URL");
      assert.equal(inserted.anchor?.c, "B", "image must anchor at the selected column");
      assert.equal(inserted.anchor?.r, 3, "image must anchor at the selected row");
      assert.equal(prevented, true, "image paste must preventDefault");
    } finally {
      if (originalFileReader === undefined) delete globalThis.FileReader;
      else globalThis.FileReader = originalFileReader;
    }
  });

  await test("Keyboard/menu paste inserts a clipboard image from the native bridge (native.image data URL)", async () => {
    const grid = new SheetGridController(mockContainer(), { isBlank: true });
    const adapter = new SheetAdapter(grid);
    const dataUrl = "data:image/bmp;base64,Qk0=";
    adapter._readClipboardData = async () => ({ status: "ok", text: "", html: "", image: dataUrl });

    let inserted = null;
    grid.insertImage = (src, anchor) => { inserted = { src, anchor }; return { id: "img-kbd" }; };
    grid.selectCell("C", 4);

    const result = await adapter._pasteIntoSelectedCell(false);
    assert.equal(result, true, "paste must report success when an image is inserted");
    assert.ok(inserted, "insertImage must be called for a bridge image");
    assert.equal(inserted.src, dataUrl, "insertImage must receive the bridge data URL");
    assert.equal(inserted.anchor?.c, "C", "image must anchor at the selected cell column");
    assert.equal(inserted.anchor?.r, 4, "image must anchor at the selected cell row");
  });

  await test("Keyboard paste of an internal cell copy does NOT insert image even if clipboard also has an image", async () => {
    const grid = new SheetGridController(mockContainer(), { isBlank: true });
    const adapter = new SheetAdapter(grid);
    adapter.attach();
    grid.selectCell("A", 1);
    grid.setCellValue("A", 1, "Keep cells");
    await globalCommandBus.execute("common.edit.copy");
    const internalText = adapter._clipboardText;
    // Bridge echoes the same text (internal copy) but also reports an image.
    adapter._readClipboardData = async () => ({ status: "ok", text: internalText, html: "", image: "data:image/bmp;base64,Qk0=" });

    let imageInserted = false;
    grid.insertImage = () => { imageInserted = true; return { id: "x" }; };

    grid.selectCell("C", 1);
    await adapter._pasteIntoSelectedCell(false);
    assert.equal(imageInserted, false, "internal cell copy must paste cells, not the clipboard image");
    assert.equal(grid.cellsData.get("C1")?.val, "Keep cells", "internal cell copy must still paste the cell value");
  });

  await test("DIB->BMP data URL dimensions are parsed by grid._extractImageDimensions", async () => {
    const grid = new SheetGridController(mockContainer(), { isBlank: true });
    // Build a minimal BMP: FILEHEADER(14) + BITMAPINFOHEADER(40). width=120, height=60.
    const buf = Buffer.alloc(54);
    buf.write("BM", 0, "latin1");
    buf.writeUInt32LE(54, 2);
    buf.writeUInt32LE(54, 10); // pixel offset
    buf.writeUInt32LE(40, 14); // header size
    buf.writeInt32LE(120, 18); // width
    buf.writeInt32LE(60, 22);  // height
    buf.writeUInt16LE(1, 26);
    buf.writeUInt16LE(24, 28);
    const dataUrl = "data:image/bmp;base64," + buf.toString("base64");
    const dims = grid._extractImageDimensions(dataUrl);
    assert.ok(dims, "BMP dimensions must be parsed");
    assert.equal(dims.width, 120, "BMP width must be 120");
    assert.equal(dims.height, 60, "BMP height must be 60");
  });

  await test("Native paste of plain text (no image file) does NOT trigger image insert", async () => {
    const grid = new SheetGridController(mockContainer(), { isBlank: true });
    const adapter = new SheetAdapter(grid);
    adapter._bindNativeClipboardEvents();

    let insertCalled = false;
    grid.insertImage = () => { insertCalled = true; return false; };
    grid.selectedCoord = { c: "A", r: 1 };

    const event = {
      target: { closest: () => null },
      clipboardData: {
        items: [{ kind: "string", type: "text/plain", getAsFile: () => null }],
        files: [],
        types: ["text/plain"],
        getData: type => (type === "text/plain" ? "hello\tworld" : "")
      },
      preventDefault() {}
    };

    await adapter._nativeClipboardHandlers.paste(event);
    assert.equal(insertCalled, false, "plain-text paste must not call insertImage");
    assert.equal(grid.cellsData.get("A1")?.val, "hello", "plain-text paste must still fill cells");
  });

  await test("Copy/paste carries source column widths in the same Undo/Redo history step", async () => {
    const grid = new SheetGridController(mockContainer(), { isBlank: true });
    const adapter = new SheetAdapter(grid);
    adapter.attach();
    grid.setCellValue("A", 1, "Wide");
    grid.setCellValue("B", 1, 2);
    grid.setColumnWidths(111, ["A"], false);
    grid.setColumnWidths(144, ["B"], false);
    grid.selectionRange = { start: { c: "A", r: 1 }, end: { c: "B", r: 1 } };
    grid.selectedCoord = { c: "A", r: 1 };

    await globalCommandBus.execute("common.edit.copy");
    grid.selectCell("D", 1);
    await globalCommandBus.execute("common.edit.paste");
    assert.equal(grid.getColumnWidth("D"), 111);
    assert.equal(grid.getColumnWidth("E"), 144);

    grid.undo();
    assert.equal(grid.cellsData.get("D1")?.val || "", "");
    assert.equal(grid.getColumnWidth("D"), grid.defaultColWidth);
    assert.equal(grid.getColumnWidth("E"), grid.defaultColWidth);

    grid.redo();
    assert.equal(grid.cellsData.get("D1")?.val, "Wide");
    assert.equal(grid.getColumnWidth("D"), 111);
    assert.equal(grid.getColumnWidth("E"), 144);
  });

  return results;
}
