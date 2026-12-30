import { SheetGridController } from "../../apps/sheet/sheet-grid.js";
import { createShift, shiftConditionalRule } from "../../apps/sheet/structure-shift.js";
import { splitFormulaStrings, shiftFormulaRefs } from "../../apps/sheet/formula-ref-shift.js";

function mockContainer() {
  return {
    setAttribute() {}, style: {}, innerHTML: "", className: "", appendChild() {}, insertBefore() {},
    querySelector() { return null; }, querySelectorAll() { return []; }, addEventListener() {}, dispatchEvent() {},
    classList: { add() {}, remove() {}, toggle() {} }, focus() {}
  };
}
function same(actual, expected, message) {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) throw new Error(`${message}: ${JSON.stringify(actual)} ≠ ${JSON.stringify(expected)}`);
}

/** Trang có bảng Bán ở B3:D8 (tiêu đề hàng 3), dữ liệu số bên dưới. */
function gridWithTable() {
  const grid = new SheetGridController(mockContainer());
  ["Tên", "Số", "Tiền"].forEach((label, index) => grid.setCellValue("BCD"[index], 3, label));
  for (let r = 4; r <= 8; r++) { grid.setCellValue("B", r, `H${r}`); grid.setCellValue("C", r, r); grid.setCellValue("D", r, r * 10); }
  grid.tablesBySheet[grid.activeSheet] = [{ name: "BanHang1", ref: "B3:D8", hasHeaders: true, showTotals: false, showAutoFilter: true, style: "tableBlue" }];
  return grid;
}
const tables = grid => (grid.tablesBySheet[grid.activeSheet] || []).map(table => table.ref);

export async function runSheetStructureShiftTests() {
  const results = [];
  const test = async (name, fn) => {
    try { await fn(); results.push({ name, pass: true }); } catch (error) { results.push({ name, pass: false, error: error.message }); }
  };

  await test("Vùng dời, co, giãn và biến mất đúng như công thức", () => {
    same(createShift("row", 3, 1).text("A1:B5"), "A1:B6", "Chèn giữa vùng");
    same(createShift("row", 5, -1).text("A1:B5"), "A1:B4", "Xóa hàng cuối của vùng");
    same(createShift("row", 1, -1).text("A1:B1"), "", "Xóa cả vùng");
    same(createShift("col", 1, 1).text("A1:A3,C2"), "B1:B3,D2", "Nhiều vùng");
    same(createShift("row", 2, 1).span(2, 5), [3, 6], "Đoạn hàng");
    same(createShift("row", 2, -1).span(2, 2), null, "Đoạn bị xóa hết");
  });

  await test("Bảng: chèn, xóa hàng làm vùng bảng đổi theo; hoàn tác và làm lại khớp", () => {
    const grid = gridWithTable();
    grid.insertRow(1); same(tables(grid), ["B4:D9"], "Chèn phía trên");
    grid.insertRow(6); same(tables(grid), ["B4:D10"], "Chèn trong bảng");
    grid.deleteRow(10); same(tables(grid), ["B4:D9"], "Xóa hàng cuối bảng");
    grid.undo(); same(tables(grid), ["B4:D10"], "Hoàn tác");
    grid.redo(); same(tables(grid), ["B4:D9"], "Làm lại");
  });

  await test("Bảng: chèn cột trong bảng tạo ô tiêu đề có tên riêng, xóa tiêu đề thì bảng thành không tiêu đề", () => {
    const grid = gridWithTable();
    grid.insertColumn("C");
    same(tables(grid), ["B3:E8"], "Vùng bảng");
    same(grid.cellsData.get("C3")?.val, "Column1", "Ô tiêu đề mới");
    grid.deleteRow(3);
    const table = grid.tablesBySheet[grid.activeSheet][0];
    same([table.ref, table.hasHeaders, table.showAutoFilter], ["B3:E7", false, false], "Xóa hàng tiêu đề");
  });

  await test("Bảng hết dòng dữ liệu thì thành vùng thường", () => {
    const grid = gridWithTable();
    for (let i = 0; i < 5; i++) grid.deleteRow(4);
    same(tables(grid), [], "Bảng phải được bỏ");
  });

  await test("Bộ lọc, tên vùng, nhóm hàng, tiêu đề in, vùng in dời theo", () => {
    const grid = new SheetGridController(mockContainer()), sheet = grid.activeSheet;
    for (let r = 1; r <= 10; r++) grid.setCellValue("A", r, r);
    grid.sheetStates[sheet] = { ...(grid.sheetStates[sheet] || {}), filterRange: "A2:B10" };
    grid.namedRangesWorkbook = [{ name: "Tong", sheet, ref: "A4:A6" }, { name: "Khac", sheet: "Khác", ref: "A4:A6" }];
    grid.outlineGroupsBySheet[sheet] = [{ axis: "row", start: 5, end: 7 }];
    grid.pageSetupBySheet[sheet] = { ...(grid.pageSetupBySheet[sheet] || {}), printTitles: { rows: "2:3" } };
    grid.printAreaBySheet[sheet] = "A1:B10";
    grid.insertRow(2);
    same(grid.sheetStates[sheet].filterRange, "A3:B11", "Vùng lọc");
    same(grid.namedRangesWorkbook.map(item => item.ref), ["A5:A7", "A4:A6"], "Tên vùng của trang này dời, của trang khác giữ");
    same([grid.outlineGroupsBySheet[sheet][0].start, grid.outlineGroupsBySheet[sheet][0].end], [6, 8], "Nhóm hàng");
    same(grid.pageSetupBySheet[sheet].printTitles.rows, "3:4", "Tiêu đề in");
    same(grid.printAreaBySheet[sheet], "A1:B11", "Vùng in");
    grid.undo();
    same([grid.namedRangesWorkbook[0].ref, grid.outlineGroupsBySheet[sheet][0].start], ["A4:A6", 5], "Hoàn tác");
  });

  await test("Biểu đồ: vùng nguồn dời theo ô, xóa hàng cuối của nguồn thì vùng co lại", () => {
    const grid = new SheetGridController(mockContainer()), sheet = grid.activeSheet;
    const chart = { id: "c1", x: 10, y: 400, range: { start: { c: "A", r: 2 }, end: { c: "B", r: 6 } } };
    grid.chartsBySheet[sheet] = [chart];
    grid.insertRow(1);
    same(grid.chartsBySheet[sheet][0].range, { start: { c: "A", r: 3 }, end: { c: "B", r: 7 } }, "Chèn phía trên");
    same(grid.chartsBySheet[sheet][0].y > 400, true, "Biểu đồ đi xuống cùng ô");
    grid.deleteRow(7);
    same(grid.chartsBySheet[sheet][0].range.end.r, 6, "Xóa hàng cuối của nguồn");
  });

  await test("Định dạng có điều kiện: công thức và phần gốc của tệp dời cùng vùng", () => {
    const rule = {
      range: { start: { c: "A", r: 1 }, end: { c: "A", r: 9 } }, type: "formula", formula: "=$B5>1",
      nativeRule: '<cfRule type="expression"><formula>$B5&gt;1</formula></cfRule>', nativeRef: "A1:A9", nativeSig: JSON.stringify({ formula: "=$B5>1" })
    };
    const next = shiftConditionalRule(rule, createShift("row", 3, 1), "Sheet1");
    same([next.formula, next.nativeRef, next.range.end.r], ["=$B6>1", "A1:A10", 10], "Quy tắc sau khi chèn");
    same(next.nativeRule.includes("<formula>$B6&gt;1</formula>"), true, "Công thức gốc");
    same(JSON.parse(next.nativeSig).formula, "=$B6>1", "Chữ ký");
    same(shiftConditionalRule({ ...rule, range: { start: { c: "A", r: 3 }, end: { c: "A", r: 3 } } }, createShift("row", 3, -1), "Sheet1"), null, "Vùng bị xóa hết");
  });

  await test("Dấu nháy kép trong tên trang không mở chuỗi", () => {
    same(splitFormulaStrings(`='B "m"'!A1&"x"`), [`='B "m"'!A1&`, '"x"', ""], "Tách chuỗi");
    same(shiftFormulaRefs(`='B "m"'!A5&"A5"`, { ownerSheet: "S", targetSheet: 'B "m"', axis: "row", at: 1, delta: 1 }), `='B "m"'!A6&"A5"`, "Dời tham chiếu");
  });

  await test("Ghi lại các lần dời ô cho phép lưu, quên khi đã lưu, hoàn tác qua lần lưu thì báo không theo dõi được", () => {
    const grid = new SheetGridController(mockContainer()), sheet = grid.activeSheet;
    grid.setCellValue("A", 1, 1);
    grid.insertRow(1); grid.deleteColumn("C");
    same(grid.cellMovesBySheet[sheet], ["row:1:1", "col:3:-1"], "Danh sách");
    grid.undo();
    same(grid.cellMovesBySheet[sheet], ["row:1:1"], "Hoàn tác bỏ lần dời cuối");
    grid.forgetCellMoves({ [sheet]: 1 });
    same(grid.cellMovesBySheet[sheet] || [], [], "Đã lưu");
    grid.undo();
    same(grid.cellMovesBySheet[sheet], ["any"], "Hoàn tác qua lần lưu");
  });

  await test("Chép trang: bảng của bản chép có tên riêng và công thức trong bản chép trỏ sang bảng đó", () => {
    const grid = gridWithTable(), source = grid.activeSheet;
    grid.cellsData.set("F1", { val: 0, formula: '=SUM(BanHang1[Tiền])&"BanHang1[x]"', style: {} });
    const copy = grid.copySheet(source);
    same(grid.tablesBySheet[copy].map(table => [table.name, table.ref]), [["BanHang2", "B3:D8"]], "Bảng của bản chép");
    same(grid.tablesBySheet[source][0].name, "BanHang1", "Bảng gốc giữ tên");
    same(grid.sheetsData[copy].get("F1").formula, '=SUM(BanHang2[Tiền])&"BanHang1[x]"', "Công thức trong bản chép");
    same(grid.sheetsData[source].get("F1").formula, '=SUM(BanHang1[Tiền])&"BanHang1[x]"', "Công thức gốc");
  });

  return results;
}
