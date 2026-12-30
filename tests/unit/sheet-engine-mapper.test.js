/** S3-2: mapper payload engine → model UI (hàm thuần, không cần lưới thật). */

import { SheetAdapter, numberFormatFromExcelCode } from "../../adapters/libreoffice/sheet/sheet-adapter.js";
import {
  applyEngineWindow,
  buildEngineWorkbook,
  engineColumnWidthPx,
  engineDefaultColumnPx,
  engineMissingRanges,
  engineRowOutlineGroups,
  engineRangeIsLoaded,
  mapEngineCell,
  mapEngineStyle,
  mergeEngineLoadedRange,
  normalizeEngineValue,
  parseEngineRangeRef,
} from "../../adapters/libreoffice/sheet/sheet-engine-mapper.js";

function assert(condition, message) {
  if (!condition) throw new Error(message);
}
function assertEqual(actual, expected, message) {
  if (actual !== expected) throw new Error(`${message}: nhận ${JSON.stringify(actual)}, chờ ${JSON.stringify(expected)}`);
}

const STYLES = {
  count: 4,
  formats: [
    {
      numberFormatId: 0, numberFormat: "General",
      font: { name: "Calibri", size: 11, bold: false, italic: false, underline: null, strike: false, color: { auto: true } },
      fill: { pattern: "none", foreground: null, background: null },
      border: { left: null, right: null, top: null, bottom: null, diagonal: null },
      alignment: { horizontal: null, vertical: null, wrapText: false, indent: 0, rotation: null, shrinkToFit: false },
    },
    {
      numberFormatId: 164, numberFormat: "#,##0.00",
      font: { name: "Calibri", size: 11, bold: true, italic: false, underline: "single", strike: false, color: { auto: false, rgb: "FFFF0000" } },
      fill: { pattern: "solid", foreground: { auto: false, rgb: "FFFFFF00" }, background: null },
      border: {
        left: { style: "thin", color: { auto: false, rgb: "FF0000FF" } },
        right: { style: "medium", color: { auto: true } },
        top: { style: "dashed", color: null },
        bottom: null,
        diagonal: { style: "hair", color: null },
      },
      alignment: { horizontal: "center", vertical: "center", wrapText: true, indent: 2, rotation: 45, shrinkToFit: true },
    },
    {
      numberFormatId: 14, numberFormat: "dd/mm/yyyy",
      font: { name: "Arial", size: 10, bold: false, italic: true, underline: null, strike: true, color: { auto: false, rgb: "FF008000" } },
      fill: { pattern: "gray125", foreground: { auto: false, rgb: "FF112233" }, background: { auto: false, rgb: "FF445566" } },
      border: { left: null, right: null, top: null, bottom: null, diagonal: null },
      alignment: { horizontal: "right", vertical: "top", wrapText: false, indent: 0, rotation: 255, shrinkToFit: false },
    },
    {
      numberFormatId: 0, numberFormat: "General",
      font: { name: "Calibri", size: 11, bold: false, italic: false, underline: null, strike: false, color: { auto: true } },
      fill: { pattern: "none", foreground: null, background: null },
      border: { left: { style: "thin", color: null }, right: { style: "thin", color: null }, top: { style: "thin", color: null }, bottom: { style: "thin", color: null }, diagonal: null },
      alignment: { horizontal: null, vertical: null, wrapText: false, indent: 0, rotation: null, shrinkToFit: false },
    },
  ],
};

function fixturePayload() {
  return {
    openId: "open-test-1",
    styles: STYLES,
    sheets: [
      { name: "Data", state: "visible", kind: "sheet" },
      { name: "Phụ", state: "hidden", kind: "sheet" },
    ],
    activeSheet: "Data",
    layouts: {
      Data: {
        showGridLines: true,
        columns: [
          { min: 1, max: 1, width: 20, hidden: false, customWidth: true, style: 2 },
          { min: 3, max: 3, width: 8.43, hidden: true, customWidth: false },
        ],
        merges: ["B2:C2"],
        frozenRows: 1,
        frozenColumns: 1,
        rows: [],
        defaultColumnWidth: 12.625,
        defaultRowHeight: 15,
        autoFilter: "A1:C5",
        contentBounds: { lastRow: 300, lastColumn: 3 },
        tabColor: { rgb: "FF00B050" },
        unsupportedViewFeatures: [],
      },
      "Phụ": {
        columns: [], merges: [], frozenRows: 0, frozenColumns: 0, rows: [],
        defaultRowHeight: 15, contentBounds: { lastRow: 5, lastColumn: 2 }, unsupportedViewFeatures: [],
      },
    },
    contentBoundsBySheet: { Data: { lastRow: 300, lastColumn: 3 }, "Phụ": { lastRow: 5, lastColumn: 2 } },
    workbookMeta: {
      activeTab: 0,
      sheets: [{ name: "Data", state: "visible" }, { name: "Phụ", state: "hidden" }],
      calcPr: { calcMode: "manual", iterate: "1", iterateCount: "50", iterateDelta: "0.01", fullCalcOnLoad: "1" },
      definedNames: [
        { name: "VungDuLieu", localSheetId: null, hidden: false, text: "Data!$A$1:$C$5" },
        { name: "_xlnm.Print_Area", localSheetId: 0, hidden: false, text: "Data!$A$1:$B$3" },
        { name: "_xlnm.Print_Titles", localSheetId: 0, hidden: false, text: "Data!$1:$1" },
        { name: "TenCucBo", localSheetId: 1, hidden: false, text: "'Phụ'!$B$2" },
        { name: "HangSo", localSheetId: null, hidden: false, text: "42" },
      ],
    },
    firstWindow: {
      sheet: "Data", r0: 1, r1: 200,
      cells: [
        { ref: "A1", value: { t: "s", v: "Tiêu đề" }, style: 1 },
        { ref: "B1", value: { t: "n", v: 1234.5 }, style: 1 },
        { ref: "C1", value: { t: "n", v: 45000 }, style: 2 },
        { ref: "A2", value: { t: "n", v: 3 }, formula: "SUM(B1:B1)", style: 0 },
        { ref: "B2", value: { t: "s", v: "Gộp" }, style: 0 },
        { ref: "C2", value: { t: "e", v: "#DIV/0!" }, formula: "1/0", style: 0 },
        { ref: "A3", value: { t: "empty" }, style: 1 },
        { ref: "B3", value: { t: "empty" }, style: 0 },
        { ref: "A4", value: { t: "b", v: true }, style: 0 },
        { ref: "C4", value: { t: "s", v: "xa" }, formula: "_xlfn.XLOOKUP(A1,A1:A3,B1:B3)", style: 0 },
      ],
      styleRuns: [
        { r: 5, c1: 4, c2: 6, style: 3 },
        { r: 6, c1: 4, c2: 100, style: 3 },
      ],
      rows: [
        { r: 2, hidden: false, customHeight: true, height: 30, outlineLevel: 0 },
        { r: 3, hidden: true, customHeight: false, height: 15, outlineLevel: 0, style: 1 },
        { r: 4, hidden: false, customHeight: false, height: 22.5, outlineLevel: 0 },
      ],
      clippedAtColumn: 3,
      styleRunsThroughColumn: 67,
    },
  };
}

export async function runSheetEngineMapperTests() {
  const results = [];
  const test = async (name, callback) => {
    try { await callback(); results.push({ name, pass: true }); }
    catch (error) { results.push({ name, pass: false, error: error.message }); }
  };
  const adapter = new SheetAdapter(null);
  const options = { numberFormatFromExcelCode };

  await test("S3-2 mapper: giá trị bridge {t,v} và giá trị thô", () => {
    assertEqual(normalizeEngineValue({ t: "n", v: 2.5 }), 2.5, "số");
    assertEqual(normalizeEngineValue({ t: "s", v: "chữ" }), "chữ", "chuỗi");
    assertEqual(normalizeEngineValue({ t: "b", v: true }), true, "bool");
    assertEqual(normalizeEngineValue({ t: "e", v: "#N/A" }), "#N/A", "lỗi");
    assertEqual(normalizeEngineValue({ t: "empty" }), "", "rỗng");
    assertEqual(normalizeEngineValue(7), 7, "thô số");
    assertEqual(normalizeEngineValue("x"), "x", "thô chuỗi");
    assertEqual(parseEngineRangeRef("$B$2:$A$5").ref, "A2:B5", "chuẩn hóa vùng");
  });

  await test("S3-2 mapper: style khớp trường của đường FODS + origXf/hash", () => {
    const style = mapEngineStyle(1, STYLES, adapter, options);
    assertEqual(style.numberFormat.excelCode, "#,##0.00", "excelCode giữ mã gốc");
    assertEqual(style.numberFormat.category, "number", "category số");
    assertEqual(style.fontFamily, "Calibri", "font");
    assertEqual(style.fontSize, "14.67px", "11pt → px");
    assertEqual(style.fontWeight, "bold", "đậm");
    assertEqual(style.fontUnderline, "single", "gạch chân gốc");
    assertEqual(style.textDecoration, "underline", "textDecoration");
    assertEqual(style.color, "#ff0000", "màu chữ");
    assertEqual(style.backgroundColor, "#ffff00", "nền đặc");
    assertEqual(style.borderLeft, "1px solid #0000ff", "viền trái thin");
    assertEqual(style.borderRight, "2px solid #000000", "viền phải medium màu tự động");
    assertEqual(style.borderTop, "1px dashed #000000", "viền trên dashed");
    assertEqual(style.borderDiagonalUp, "1px solid #000000", "chéo lên");
    assertEqual(style.textAlign, "center", "căn ngang");
    assertEqual(style.verticalAlign, "middle", "căn dọc");
    assertEqual(style.whiteSpace, "normal", "bọc chữ");
    assertEqual(style.indentLevel, 2, "thụt lề");
    assertEqual(style.textRotation, 45, "xoay chữ");
    assertEqual(style.shrinkToFit, true, "co vừa ô");
    assertEqual(style.fontStyle, "normal", "phông riêng: font-style tường minh như FODS");
    const defaultStyle = mapEngineStyle(0, STYLES, adapter, options);
    assertEqual(defaultStyle.fontWeight, undefined, "phông mặc định: không fontWeight");
    assertEqual(defaultStyle.fontStyle, undefined, "phông mặc định: không fontStyle");
    assertEqual(defaultStyle.verticalAlign, "bottom", "căn dọc mặc định bottom như FODS");
    assertEqual(style.origXf, 1, "origXf");
    assertEqual(style.styleHashAtImport, adapter._computeStyleHash(style), "hash cùng hàm FODS");
    const rotated = mapEngineStyle(2, STYLES, adapter, options);
    assertEqual(rotated.textRotation, 255, "rotation 255 = chữ dọc");
    assertEqual(rotated.fillPattern, "gray125", "pattern không đặc");
    assertEqual(rotated.fillPatternColor, "#445566", "màu pattern");
    assertEqual(rotated.textDecoration, "line-through", "gạch ngang");
  });

  await test("S3-2 mapper: ô công thức, ô che bởi gộp, ô chỉ-style", () => {
    const covered = new Set(["C2"]);
    const formula = mapEngineCell(
      { ref: "A2", value: { t: "n", v: 3 }, formula: "SUM(B1:B1)", style: 0 },
      STYLES, adapter, { ...options, context: { covered } },
    );
    assertEqual(formula.formula, "=SUM(B1:B1)", "thêm dấu =");
    const coveredError = mapEngineCell(
      { ref: "C2", value: { t: "e", v: "#DIV/0!" }, formula: "1/0", style: 0 },
      STYLES, adapter, { ...options, context: { covered } },
    );
    assert(coveredError && coveredError.val === "#DIV/0!", "ô che có công thức lỗi được giữ");
    const coveredPlain = mapEngineCell(
      { ref: "C2", value: { t: "s", v: "ẩn" }, style: 0 },
      STYLES, adapter, { ...options, context: { covered } },
    );
    assertEqual(coveredPlain, null, "ô che thường bị bỏ");
    const styleOnly = mapEngineCell(
      { ref: "A3", value: { t: "empty" }, style: 1 },
      STYLES, adapter, { ...options, context: {} },
    );
    assert(styleOnly && styleOnly.val === "" && styleOnly.style.origXf === 1, "ô rỗng có style thành item");
    const plainEmpty = mapEngineCell(
      { ref: "B3", value: { t: "empty" }, style: 0 },
      STYLES, adapter, { ...options, context: {} },
    );
    assertEqual(plainEmpty, null, "ô rỗng style mặc định không thành item");
  });

  await test("S3-2 mapper: buildEngineWorkbook metadata đầy đủ, dữ liệu chỉ cửa sổ đầu", () => {
    const workbook = buildEngineWorkbook(fixturePayload(), adapter, options);
    assertEqual(workbook.sheets.join(","), "Data,Phụ", "thứ tự sheet");
    assertEqual(workbook.activeSheet, "Data", "sheet active");
    assertEqual(workbook.rowCountHint, 300, "rowCountHint từ contentBounds");
    assertEqual(workbook.calculationMode, "manual", "calcMode");
    assertEqual(workbook.iteration, true, "iteration");
    assertEqual(workbook.maxIterations, 50, "maxIterations");
    assertEqual(workbook.sheetVisibilityBySheet["Phụ"], "hidden", "sheet ẩn");
    assertEqual(workbook.tabColors.Data, "#00b050", "màu tab");
    assertEqual(workbook.freezePanesBySheet.Data.rows, 1, "freeze hàng");
    assertEqual(workbook.freezePanesBySheet.Data.cols, 1, "freeze cột");
    assertEqual(workbook.autoFilterBySheet.Data, "A1:C5", "autoFilter nguyên văn");
    assertEqual(workbook.mergedRangesBySheet.Data[0].start.c, "B", "gộp bắt đầu");
    assertEqual(workbook.mergedRangesBySheet.Data[0].end.c, "C", "gộp kết thúc");
    assertEqual(workbook.printAreaBySheet.Data, "A1:B3", "Print_Area");
    assertEqual(workbook.namedRangesWorkbook.length, 1, "tên workbook (hằng số bị bỏ)");
    assertEqual(workbook.namedRangesWorkbook[0].ref, "A1:C5", "ref tên workbook");
    assertEqual(workbook.namedRangesBySheet["Phụ"][0].ref, "B2", "tên cục bộ sheet ẩn");
    const data = workbook.sheetsData.Data;
    assertEqual(data.get("A1").val, "Tiêu đề", "A1");
    assertEqual(data.get("A2").formula, "=SUM(B1:B1)", "công thức A2");
    assert(data.has("C2"), "ô che công thức lỗi có mặt");
    assert(data.has("A3"), "ô chỉ-style trong biên có mặt");
    assert(!data.has("B3") || data.get("B3").style.origXf === 1, "B3 chỉ có item nhờ style hàng");
    assertEqual(data.get("C4").formula, "=_xlfn.XLOOKUP(A1,A1:A3,B1:B3)", "giữ _xlfn.");
    assertEqual(workbook.sheetsData["Phụ"].size, 0, "sheet khác chưa nạp dữ liệu");
    assert(engineRangeIsLoaded(workbook.engineLoadedRanges, "Data", 1, 200), "sổ đăng ký cửa sổ đầu");
    assert(!engineRangeIsLoaded(workbook.engineLoadedRanges, "Data", 201, 300), "ngoài cửa sổ chưa nạp");
    assertEqual(workbook.rowHeightsBySheet.Data.get(2), 40, "hàng custom 30pt → 40px");
    assert(workbook.userHiddenRowsBySheet.Data.has(3), "hàng ẩn");
    assertEqual(workbook.autoRowsAtImportBySheet.Data.get(4), 30, "hàng auto 22.5pt → 30px");
    assert(workbook.userHiddenColsBySheet.Data.has("C"), "cột ẩn");
    assert(data.has("D5") && data.has("F5"), "styleRuns viền gọn ngoài biên được bung");
    assert(!data.has("D6"), "styleRuns rộng 97 cột bị bỏ như FODS");
  });

  await test("S3-2 mapper: px cột theo công thức Excel + MDW font mặc định", () => {
    // Calibri 11 → MDW 7; công thức trunc của Excel (S30c).
    assertEqual(engineColumnWidthPx(20, 7), 140, "20 ký tự → 140px");
    assertEqual(engineColumnWidthPx(14.296875, 7), 100, "dcw lan11 s3 → 100px");
    assertEqual(engineDefaultColumnPx({ defaultColumnWidth: 12.625 }, 7), 88, "dcw 12.625 → 88px");
    assertEqual(engineDefaultColumnPx({}, 7), 64, "không dcw, MDW7 → 64px");
    assertEqual(engineDefaultColumnPx({}, 8), 72, "không dcw, MDW8 → 72px");
    const workbook = buildEngineWorkbook(fixturePayload(), adapter, options);
    assertEqual(workbook.colWidthsBySheet.Data.get("A"), 140, "cột A 20 ký tự");
    assertEqual(workbook.colWidthsBySheet.Data.get("B"), 88, "cột B mặc định dcw");
  });

  await test("S3-2 mapper: applyEngineWindow điền cửa sổ sâu + sổ đăng ký gộp khoảng", () => {
    const payload = fixturePayload();
    const workbook = buildEngineWorkbook(payload, adapter, options);
    const result = applyEngineWindow(workbook, "Data", {
      ok: true, sheet: "Data", r0: 201, r1: 400,
      cells: [
        { ref: "A250", value: { t: "s", v: "sâu" }, style: 1 },
        { ref: "B250", value: { t: "n", v: 9 }, formula: "A250&\"\"", style: 0 },
      ],
      styleRuns: [],
      rows: [{ r: 250, hidden: false, customHeight: true, height: 45, outlineLevel: 0 }],
    }, adapter, { ...options, payload });
    // Cột A có style mặc định (xf 2): hàng 201–300 trong contentBounds tạo
    // thêm 99 ô chỉ-style cột A + 2 ô nội dung = 101; hàng 301–400 ngoài
    // biên không vật chất hóa.
    assertEqual(result.added, 101, "ô mới gồm style cột mặc định trong biên");
    assert(result.staleCells.includes("B250"), "ô công thức vừa điền vào danh sách stale");
    assertEqual(workbook.sheetsData.Data.get("A250").val, "sâu", "ô sâu có mặt");
    assert(workbook.sheetsData.Data.has("A300") && !workbook.sheetsData.Data.has("A301"), "style cột dừng ở biên contentBounds");
    assertEqual(workbook.rowHeightsBySheet.Data.get(250), 60, "hàng sâu 45pt → 60px");
    assert(engineRangeIsLoaded(workbook.engineLoadedRanges, "Data", 1, 400), "khoảng gộp liền 1–400");
    const registry = new Map();
    mergeEngineLoadedRange(registry, "S", 10, 20);
    mergeEngineLoadedRange(registry, "S", 30, 40);
    assertEqual(JSON.stringify(engineMissingRanges(registry, "S", 5, 45)), JSON.stringify([[5, 9], [21, 29], [41, 45]]), "khoảng thiếu");
  });

  await test("S3-2 adapter: ensureEngineWindow nạp theo khối 200 và gộp trùng lặp", async () => {
    const payload = fixturePayload();
    const calls = [];
    const fakeGrid = {
      sheets: ["Data", "Phụ"],
      activeSheet: "Data",
      rowCount: 350,
      currentStartRow: 240,
      currentEndRow: 260,
      sheetsData: { Data: new Map(), "Phụ": new Map() },
      rowHeightsBySheet: { Data: new Map() },
      userHiddenRowsBySheet: { Data: new Set() },
      autoRowsAtImportBySheet: { Data: new Map() },
      contentBoundsBySheet: payload.contentBoundsBySheet,
      __vnoEngineLoadedRanges: new Map([["Data", [[1, 200]]]]),
      __vnoEngineStaleCells: new Set(),
      _invalidateRowTopsCache() {},
      _renderVirtualRows() { this.rendered = (this.rendered || 0) + 1; },
      _updateRangeSelectionVisuals() {},
      updateStatus() {},
    };
    const localAdapter = new SheetAdapter(fakeGrid, {
      sheetEngineWindow: async (openId, sheet, r0, r1) => {
        calls.push([openId, sheet, r0, r1]);
        return {
          ok: true, sheet, r0, r1,
          cells: [{ ref: `A${r0}`, value: { t: "s", v: `hàng ${r0}` }, style: 0 }],
          styleRuns: [], rows: [],
        };
      },
    });
    localAdapter._enginePayload = payload;
    localAdapter._engineOpenId = payload.openId;
    localAdapter._engineLoadedRanges = fakeGrid.__vnoEngineLoadedRanges;
    localAdapter._engineMaterializedSheets = new Set();
    const [first, second] = await Promise.all([
      localAdapter.ensureEngineWindow("Data", 240, 260),
      localAdapter.ensureEngineWindow("Data", 245, 255),
    ]);
    assert(first && second, "cả hai lần xin đều đủ dữ liệu");
    assertEqual(calls.length, 1, "một lần gọi engine cho cùng khối");
    assertEqual(calls[0][2], 201, "khối bắt đầu 201");
    assertEqual(calls[0][3], 350, "khối kẹp theo rowCount");
    assertEqual(fakeGrid.sheetsData.Data.get("A201").val, "hàng 201", "ô khối mới có mặt");
    assert(fakeGrid.rendered >= 1, "vẽ lại sau khi điền");
    const again = await localAdapter.ensureEngineWindow("Data", 240, 260);
    assert(again && calls.length === 1, "đã nạp thì không gọi lại");
  });

  await test("S3-2 mapper: hướng viền chéo và khóa ô theo tệp; engine cũ không báo hướng thì vẽ cả hai", () => {
    const base = STYLES.formats[1];
    const styled = extra => mapEngineStyle(1, { count: 2, formats: [STYLES.formats[0], { ...base, ...extra }] }, adapter, options);
    const up = styled({ border: { ...base.border, diagonalUp: true, diagonalDown: false }, protection: { locked: false, formulaHidden: true } });
    assertEqual(up.borderDiagonalUp, "1px solid #000000", "chéo lên");
    assertEqual(up.borderDiagonalDown, undefined, "không vẽ chéo xuống");
    assertEqual(up.locked, false, "ô mở khóa");
    assertEqual(up.formulaHidden, true, "ẩn công thức");
    const old = styled({});
    assert(old.borderDiagonalUp && old.borderDiagonalDown, "bản engine cũ: cả hai nét");
    assertEqual(old.locked, undefined, "mặc định khóa thì không ghi");
  });

  const fullLoad = (failAt = null) => {
    const payload = fixturePayload();
    payload.contentBoundsBySheet.Data.lastRow = 2300;
    payload.loadBoundsBySheet = { Data: { lastRow: 2350, lastColumn: 3 }, "Phụ": { lastRow: 5, lastColumn: 2 } };
    payload.xlsxLayouts = { Data: { columns: {}, rows: {} } };
    const calls = [];
    const committed = [];
    let running = 0;
    const localAdapter = new SheetAdapter({ sheets: [], sheetsData: {} }, {
      sheetEngineWindow: async (openId, sheet, r0, r1) => {
        assertEqual(++running, 1, "không gọi engine song song");
        calls.push([sheet, r0, r1]);
        await new Promise(resolve => setTimeout(resolve, 0));
        running--;
        if (failAt === calls.length) return { ok: false, error: "hỏng" };
        return { ok: true, sheet, r0, r1, styleRuns: [], rows: [],
          cells: [r0, r1].map(row => ({ ref: `A${row}`, value: { t: "n", v: row }, style: 0 })) };
      },
    });
    localAdapter._commitWorkbook = workbook => { committed.push(workbook); return true; };
    return { payload, calls, committed, localAdapter };
  };

  await test("S3-3 adapter: loadFromEngineFully nạp đủ mọi hàng, mọi trang trước khi commit", async () => {
    const { payload, calls, committed, localAdapter } = fullLoad();
    assertEqual(await localAdapter.loadFromEngineFully({ enginePayload: payload }), true, "nạp thành công");
    assertEqual(JSON.stringify(calls), JSON.stringify([["Data", 201, 1200], ["Data", 1201, 2200], ["Data", 2201, 2350], ["Phụ", 1, 5]]), "các khối đã đọc");
    assertEqual(committed.length, 1, "chỉ commit một lần, sau cùng");
    const [workbook] = committed;
    for (const row of [201, 1200, 1201, 2200, 2201, 2350]) assertEqual(workbook.sheetsData.Data.get(`A${row}`).val, row, `ô A${row}`);
    assertEqual(workbook.sheetsData["Phụ"].get("A5").val, 5, "trang ẩn cũng đủ");
    assertEqual(workbook.engineLoadedRanges, null, "lưới không còn sổ đăng ký vùng thiếu");
  });

  await test("S3-3 adapter: một khối đọc lỗi thì không commit sổ thiếu dữ liệu", async () => {
    const { payload, committed, localAdapter } = fullLoad(2);
    let message = "";
    try { await localAdapter.loadFromEngineFully({ enginePayload: payload }); } catch (error) { message = error.message; }
    assertEqual(message, "hỏng", "lỗi được đẩy ra để rơi về LibreOffice");
    assertEqual(committed.length, 0, "không commit");
  });

  await test("S3-3: nhóm hàng dựng từ outlineLevel, nhóm trong trước nhóm ngoài", () => {
    const rows = [[2, 1], [3, 2], [4, 2], [5, 1], [8, 1, true], [9, 1, true], [12, 1]].map(([r, outlineLevel, hidden]) => ({ r, outlineLevel, hidden }));
    assertEqual(JSON.stringify(engineRowOutlineGroups([...rows.slice(3), ...rows.slice(0, 3)])), JSON.stringify([
      { axis: "row", start: 3, end: 4, collapsed: false }, { axis: "row", start: 2, end: 5, collapsed: false },
      { axis: "row", start: 8, end: 9, collapsed: true },
    ]), "nhóm");
  });

  await test("S3-3 adapter: phần không phải ô (trang in, quy tắc, bảng, ngắt trang) lấy từ head", async () => {
    const { payload, committed, localAdapter } = fullLoad();
    const rules = JSON.stringify([{ type: "greaterThan", value: 1, range: { start: { c: "A", r: 1 }, end: { c: "A", r: 2 } } }]).replace(/"/g, "&quot;");
    const footer = JSON.stringify({ footer: { center: "" } }).replace(/"/g, "&quot;");
    payload.head = {
      fods: `<office:document xmlns:office="o" xmlns:table="t" xmlns:vno="v"><office:body><office:spreadsheet><table:table table:name="Data" vno:page-header-footer="${footer}" vno:conditional-formatting="${rules}"><table:table-column/><table:table-row><table:table-cell/></table:table-row></table:table><table:table table:name="Phụ"><table:table-column/><table:table-row><table:table-cell/></table:table-row></table:table><table:database-ranges><table:database-range table:name="B" table:target-range-address="Data.A1:Data.A3" table:display-filter-buttons="true" vno:table-name="B" vno:table-style="TableStyleMedium2"/></table:database-ranges></office:spreadsheet></office:body></office:document>`,
      pageBreaks: { Data: { rows: [5], cols: [3] } },
    };
    await localAdapter.loadFromEngineFully({ enginePayload: payload });
    const [workbook] = committed;
    assertEqual(workbook.conditionalFormattingBySheet.Data.length, 1, "định dạng có điều kiện");
    assertEqual(workbook.pageSetupBySheet.Data.headerFooter.footer.center, "", "không tự thêm số trang ở chân trang");
    assertEqual(JSON.stringify(workbook.pageBreaksBySheet), JSON.stringify({ Data: { rows: [5], cols: ["C"] }, "Phụ": { rows: [], cols: [] } }), "ngắt trang");
    assertEqual(workbook.tablesBySheet.Data[0].ref, "A1:A3", "bảng");
    assertEqual(workbook.autoFilterBySheet.Data, "A1:A3", "nút lọc của bảng");
    assertEqual(workbook.sheetsData.Data.get("A1").style._fromTable, true, "màu kiểu bảng phủ lên ô");
    assertEqual(workbook.sheetsData.Data.get("A2350").val, 2350, "dữ liệu ô vẫn từ engine");
  });

  return results;
}
