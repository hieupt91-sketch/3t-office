/** Lưu XLSX qua ooxml-engine: danh sách ô đã đổi (sheet-engine-save.js) và trạng thái công thức khi đổi sổ. */
import { SheetAdapter } from "../../adapters/libreoffice/sheet/sheet-adapter.js";
import { adoptSavedFormats, buildSaveDelta, captureSaveBaseline, extendSaveBaseline } from "../../adapters/libreoffice/sheet/sheet-engine-save.js";
import { SheetGridController } from "../../apps/sheet/sheet-grid.js";

const container = () => ({
  querySelector() { return null; }, querySelectorAll() { return []; }, addEventListener() {},
  classList: { add() {}, remove() {}, toggle() {} },
});

function assertEqual(actual, expected, message) {
  const [a, b] = [JSON.stringify(actual), JSON.stringify(expected)];
  if (a !== b) throw new Error(`${message}: nhận ${a}, chờ ${b}`);
}

/** Sổ như vừa mở từ đĩa: ô nào cũng mang chỉ số định dạng gốc. */
function openedBook(cells, extra = {}) {
  const grid = new SheetGridController(container());
  const adapter = new SheetAdapter(grid);
  adapter.sourceFilePath = "/tmp/so.xlsx";
  for (const [ref, val, formula = ""] of cells) {
    const style = { origXf: 3 };
    style.styleHashAtImport = adapter._computeStyleHash(style);
    grid.cellsData.set(ref, { val, formula, style, ...(extra[ref] || {}) });
  }
  return { grid, adapter, baseline: captureSaveBaseline(adapter) };
}

const base = () => openedBook([["A1", 1], ["A2", 2], ["B1", 3, "=A1+A2"], ["C1", "chữ"]]);
const S = "Sheet1";

export async function runSheetEngineSaveTests() {
  const results = [];
  const test = async (name, callback) => {
    try { await callback(); results.push({ name, pass: true }); }
    catch (error) { results.push({ name, pass: false, error: error.message }); }
  };
  const refused = (name, edit, reason, make = base) => test(`Lưu qua engine: ${name} thì lưu bằng LibreOffice`, () => {
    const book = make();
    edit(book);
    assertEqual(buildSaveDelta(book.adapter, book.baseline), { ok: false, reason }, name);
  });

  await test("Lưu qua engine: sửa một số chỉ gửi ô đó và kết quả công thức phụ thuộc", () => {
    const { grid, adapter, baseline } = base();
    grid.setCellValue("A", 1, "10");
    const built = buildSaveDelta(adapter, baseline);
    assertEqual(built.ok, true, "được đi engine");
    assertEqual(built.delta, {
      cells: [{ sheet: S, ref: "A1", value: 10, type: "number" }],
      recalculated: [{ sheet: S, ref: "B1", cached: 12, cachedType: "number" }],
      cleared_cells: [],
      activeSheet: S,
    }, "delta");
  });

  await test("Lưu qua engine: xóa nội dung, thêm ô mới, đổi công thức", () => {
    const { grid, adapter, baseline } = base();
    grid.setCellValue("C", 1, "");
    grid.setCellValue("D", 9, "mới");
    grid.setCellValue("B", 1, "=A1*5");
    const { ok, delta } = buildSaveDelta(adapter, baseline);
    assertEqual(ok, true, "được đi engine");
    assertEqual(delta.cleared_cells, [{ sheet: S, range: "C1" }], "ô xóa");
    assertEqual(delta.cells.find(cell => cell.ref === "D9"), { sheet: S, ref: "D9", value: "mới", type: "string" }, "ô mới");
    assertEqual(delta.cells.find(cell => cell.ref === "B1"), { sheet: S, ref: "B1", formula: "A1*5", cached: 5, cachedType: "number" }, "công thức");
  });

  await test("Lưu qua engine: ô nạp thêm từ tệp không bị coi là sửa đổi", () => {
    const { grid, adapter, baseline } = base();
    const style = { origXf: 1 };
    style.styleHashAtImport = adapter._computeStyleHash(style);
    grid.cellsData.set("A50", { val: 7, formula: "", style });
    extendSaveBaseline(adapter, baseline, S, ["A50"]);
    grid.setCellValue("A", 1, "4");
    assertEqual(buildSaveDelta(adapter, baseline).delta.cells.map(cell => cell.ref), ["A1"], "ô gửi đi");
  });

  await refused("không sửa gì", () => {}, "nothing_changed");
  await refused("đổi sang nền chuyển màu", ({ grid }) => { grid.cellsData.get("A1").style.fillGradient = { type: "linear" }; }, "style");
  await refused("chọn hai phông trong một ô", ({ grid }) => { grid.cellsData.get("A1").style.fontFamily = "Arial, sans-serif"; }, "style");
  await refused("thêm sheet", ({ grid }) => grid.addSheet("Mới", false), "sheets");
  await refused("chèn hàng", ({ grid }) => grid.insertRow(1), "structure");
  await refused("gộp ô", ({ grid }) => { grid.mergedRangesBySheet[S].push({ start: { c: "A", r: 9 }, end: { c: "B", r: 9 } }); grid.setCellValue("A", 1, "4"); }, "document_frame");

  const delta = (name, edit, expected, make = base) => test(`Lưu qua engine: ${name}`, () => {
    const book = make();
    edit(book);
    const built = buildSaveDelta(book.adapter, book.baseline);
    assertEqual({ reason: built.reason, cells: built.delta?.cells, formats: built.delta?.formats, columns: built.delta?.columns }, expected, name);
  });
  await delta("đổi định dạng chỉ gửi thuộc tính đã đổi, hai ô cùng kiểu dùng chung một định dạng", ({ grid }) => {
    for (const ref of ["A1", "C1"]) Object.assign(grid.cellsData.get(ref).style, { fontWeight: "bold", color: "#ff0000", fontSize: "20px" });
  }, {
    cells: [{ sheet: S, ref: "A1", styleOnly: true, format: 0 }, { sheet: S, ref: "C1", styleOnly: true, format: 0 }],
    formats: [{ base: 3, set: { bold: true, color: "FF0000", size: 15 } }],
  });
  await delta("gõ tiền vào ô chưa định dạng gửi cả số và mã định dạng", ({ grid }) => grid.setCellValue("D", 9, "15.000 ₫"), {
    cells: [{ sheet: S, ref: "D9", value: 15000, type: "number", format: 0 }],
    formats: [{ base: 0, set: { numberFormat: "#,##0 [$₫];-#,##0 [$₫];#,##0 [$₫];@" } }],
  });
  await delta("đổi độ rộng cột chỉ gửi các cột đã đổi", ({ grid }) => grid.setColumnWidths(222, ["B"], false),
    { cells: [], columns: [{ sheet: S, col: "B", px: 222 }] });
  await delta("cột kéo về đúng độ rộng mặc định vẫn được gửi", ({ grid }) => grid.setColumnWidths(grid.defaultColWidth, ["B"], false),
    { cells: [], columns: [{ sheet: S, col: "B", px: 64 }] }, () => {
      const book = base();
      book.grid.setColumnWidths(150, ["B"], false);
      book.baseline = captureSaveBaseline(book.adapter);
      return book;
    });

  await test("Lưu qua engine: lưu xong thì định dạng mới thành định dạng gốc, lần sau không gửi lại", () => {
    const { grid, adapter, baseline } = base();
    grid.cellsData.get("A1").style.fontWeight = "bold";
    const built = buildSaveDelta(adapter, baseline);
    const captured = captureSaveBaseline(adapter);
    adoptSavedFormats(adapter, captured, built.styled, [12]);
    assertEqual(grid.cellsData.get("A1").style.origXf, 12, "chỉ số mới");
    assertEqual(buildSaveDelta(adapter, captured).reason, "nothing_changed", "lần lưu sau");
    delete grid.cellsData.get("A1").style.fontWeight;
    assertEqual(buildSaveDelta(adapter, captured).delta.formats, [{ base: 12, set: { bold: false } }], "bỏ đậm");
  });
  await refused("sửa ô nguồn của công thức mảng", ({ grid }) => grid.setCellValue("A", 1, "4"), "array",
    () => openedBook([["A1", 1], ["B1", 2, "=A1:A1*2"]], { B1: { isArrayFormula: true, arrayRange: "B1:B1" } }));
  await refused("tệp không phải .xlsx", ({ grid, adapter, baseline }) => { adapter.sourceFilePath = baseline.path = "/tmp/a.ods"; grid.setCellValue("A", 1, "4"); }, "path");

  await test("Mở sổ khác: sửa ô đầu tiên tính lại công thức, không dùng dữ liệu của sổ trước", () => {
    const { grid, adapter } = base();
    grid.setCellValue("A", 1, "10"); // dựng đồ thị phụ thuộc và bộ đệm của sổ thứ nhất
    const cells = new Map([
      ["A1", { val: 100, formula: "", style: {} }], ["A2", { val: 200, formula: "", style: {} }],
      ["E5", { val: 300, formula: "=SUM(A1:A2)", style: {} }],
    ]);
    const xml = adapter.serializeToFods();
    const workbook = adapter.parseFods(xml);
    workbook.sheetsData[workbook.sheets[0]] = cells;
    adapter._commitWorkbook(workbook);
    grid.setCellValue("A", 1, "1");
    assertEqual(grid.cellsData.get("E5").val, 201, "SUM ở sổ thứ hai");
  });

  return results;
}
