/** Danh sách kiểm tra lấy từ vùng ô, giới hạn là công thức, kiểu bảng Excel chưa có trong ứng dụng. */
import { SheetAdapter } from "../../adapters/libreoffice/sheet/sheet-adapter.js";
import { normalizeValidationConfig, validateDataRule } from "../../apps/sheet/sheet-data-rules.js";
import { createSheetGridWithSheets } from "./sheet-test-fixtures.js";

function container() {
  return { querySelector() { return null; }, querySelectorAll() { return []; }, addEventListener() {}, classList: { add() {}, remove() {}, toggle() {} } };
}
function equal(actual, expected, message) {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) throw new Error(`${message}: ${JSON.stringify(actual)}, chờ ${JSON.stringify(expected)}`);
}
const range = (c1, r1, c2 = c1, r2 = r1) => ({ start: { c: c1, r: r1 }, end: { c: c2, r: r2 } });

function seed() {
  const grid = createSheetGridWithSheets(container(), ["Nhập", "Danh mục"]);
  grid.sheetsData["Danh mục"].set("A1", { val: "Bút", formula: "", style: {} });
  grid.sheetsData["Danh mục"].set("A2", { val: "Vở", formula: "", style: {} });
  grid.sheetsData["Danh mục"].set("A3", { val: "", formula: "", style: {} });
  for (const [row, text] of [[1, "x"], [2, "y"], [3, "z"]]) grid.setCellValue("H", row, text, false);
  return grid;
}
const listRule = (grid, target, source) => grid.addDataValidation(target, { type: "list", values: source }, false);

export async function runSheetValidationSourceTests() {
  const results = [];
  const test = async (name, callback) => {
    try { await callback(); results.push({ name, pass: true }); }
    catch (error) { results.push({ name, pass: false, error: error.message }); }
  };

  await test("Danh sách lấy từ vùng ô: đọc giá trị hiện có, trang khác, cả cột, và chặn giá trị lạ", () => {
    const grid = seed();
    const rule = listRule(grid, range("B", 2, "B", 9), "=$H$1:$H$3");
    equal([rule.source, rule.values], ["=$H$1:$H$3", []], "quy tắc giữ nguồn");
    equal(grid.validationListValues(rule, "B", 5), ["x", "y", "z"], "giá trị cùng trang");
    equal([grid.validateCellValue("B", 3, "y").valid, grid.validateCellValue("B", 3, "q").valid], [true, false], "kiểm tra giá trị");
    grid.setCellValue("H", 3, "mới", false);
    equal(grid.validateCellValue("B", 3, "mới").valid, true, "đổi ô nguồn thì danh sách đổi theo");
    equal(grid.validationListValues(listRule(grid, range("C", 2), "='Danh mục'!$A$1:$A$3")), ["Bút", "Vở"], "trang khác, bỏ ô trống");
    equal(grid.validationListValues(listRule(grid, range("D", 2), "='Danh mục'!$A:$A")), ["Bút", "Vở"], "cả cột");
    listRule(grid, range("E", 2), "=INDIRECT(A1)");
    equal(grid.validateCellValue("E", 2, "bất kỳ").valid, true, "nguồn không tính được thì không chặn");
  });

  await test("Tham chiếu tương đối trong quy tắc tính theo ô đang xét", () => {
    const grid = seed();
    const rule = listRule(grid, range("B", 1, "B", 3), "=H1:I1");
    equal(grid.validationListValues(rule, "B", 2), ["y"], "hàng 2 đọc H2:I2");
    grid.addDataValidation(range("C", 1, "C", 3), { type: "custom", formula1: "=LEN(H1)=1" }, false);
    grid.setCellValue("H", 3, "dài", false);
    equal([grid.validateCellValue("C", 1, "1").valid, grid.validateCellValue("C", 3, "1").valid], [true, false], "công thức tùy chỉnh");
  });

  await test("Chèn hàng, đổi tên trang và hoàn tác giữ đúng nguồn của quy tắc", () => {
    const grid = seed();
    const source = () => grid.dataValidationsBySheet["Nhập"].map(rule => rule.source);
    listRule(grid, range("B", 5), "=$H$1:$H$3");
    listRule(grid, range("C", 5), "='Danh mục'!$A$1:$A$2");
    grid.insertRow(2);
    equal(source(), ["=$H$1:$H$4", "='Danh mục'!$A$1:$A$2"], "chèn ở chính trang");
    grid.undo();
    equal(source(), ["=$H$1:$H$3", "='Danh mục'!$A$1:$A$2"], "hoàn tác");
    grid.switchSheet("Danh mục");
    grid.insertRow(1);
    equal(source()[1], "='Danh mục'!$A$2:$A$3", "chèn ở trang nguồn");
    grid.undo();
    equal(source()[1], "='Danh mục'!$A$1:$A$2", "hoàn tác ở trang nguồn");
    grid.renameSheet("Danh mục", "Kho");
    equal(source()[1].replace(/'/g, ""), "=Kho!$A$1:$A$2", "đổi tên trang nguồn");
  });

  await test("Giới hạn là công thức: tính được thì so, không tính được thì không chặn", () => {
    const rule = { type: "whole", operator: "lessThanOrEqual", formula1: "=$A$1" };
    equal(validateDataRule(rule, "5", () => 10).valid, true, "5 <= 10");
    equal(validateDataRule(rule, "15", () => 10).valid, false, "15 <= 10");
    equal(validateDataRule(rule, "15", () => "#NAME?").valid, true, "giới hạn lỗi");
    equal(normalizeValidationConfig({ type: "list", values: "=" }), null, "nguồn rỗng");
  });

  await test("FODS: nguồn vùng ô đi và về đúng, kể cả khi LibreOffice đã bỏ phần mở rộng", () => {
    const grid = seed();
    listRule(grid, range("B", 2, "B", 4), "='Danh mục'!$A$1:$A$2");
    const xml = new SheetAdapter(grid).serializeToFods();
    if (!/table:condition="of:cell-content-is-in-list\(\[\$&apos;Danh mục&apos;\.\$A\$1:/.test(xml)) throw new Error(`điều kiện ODF phải là tham chiếu vùng: ${xml.match(/table:condition="[^"]*"/)}`);
    const read = text => new SheetAdapter(null).parseFods(text).dataValidationsBySheet["Nhập"].map(rule => [rule.source.replace(/'/g, ""), rule.range]);
    equal(read(xml), [["=Danh mục!$A$1:$A$2", range("B", 2, "B", 4)]], "bản của ứng dụng");
    equal(read(xml.replace(/ vno:validation-(?:json|sheet|range)="[^"]*"/g, "")), [["=Danh mục!$A$1:$A$2", range("B", 2, "B", 4)]], "bản ODF thường");
  });

  await test("FODS: quy tắc đọc từ XLSX dùng đúng vùng và ô gốc của tham chiếu", () => {
    const rule = { type: "custom", operator: "equal", formula1: "=LEN(B2)=3", base: "B2" };
    const tag = `<table:content-validations><table:content-validation table:name="v" table:condition="" vno:validation-sheet="T" vno:validation-range="D5:D6" vno:validation-json="${JSON.stringify(rule).replace(/"/g, "&quot;")}"/></table:content-validations>`;
    const xml = `<office:document xmlns:office="o" xmlns:table="t" xmlns:vno="v"><office:body><office:spreadsheet>${tag}<table:table table:name="T"><table:table-row><table:table-cell/></table:table-row></table:table></office:spreadsheet></office:body></office:document>`;
    const [read] = new SheetAdapter(null).parseFods(xml).dataValidationsBySheet.T;
    equal([read.formula1, read.range, read.base], ["=LEN(D5)=3", range("D", 5, "D", 6), undefined], "vùng thứ hai của sqref");
  });

  await test("Kiểu bảng Excel mà ứng dụng chưa vẽ được giữ đúng tên khi lưu", () => {
    const xml = `<office:document xmlns:office="o" xmlns:table="t" xmlns:vno="v"><office:body><office:spreadsheet><table:table table:name="T"><table:table-row><table:table-cell/></table:table-row></table:table><table:database-ranges><table:database-range table:name="B" table:target-range-address="T.A1:T.B3" vno:table-name="B" vno:table-style="TableStyleMedium9"/></table:database-ranges></office:spreadsheet></office:body></office:document>`;
    const workbook = new SheetAdapter(null).parseFods(xml);
    equal(workbook.tablesBySheet.T[0].excelStyle, "TableStyleMedium9", "đọc");
    const grid = seed();
    grid.tablesBySheet["Nhập"] = [{ ...workbook.tablesBySheet.T[0], ref: "A1:B3" }];
    if (!new SheetAdapter(grid).serializeToFods().includes('vno:table-style="TableStyleMedium9"')) throw new Error("ghi phải giữ TableStyleMedium9");
  });

  return results;
}
