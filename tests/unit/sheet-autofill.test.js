import { SheetGridController } from "../../apps/sheet/sheet-grid.js";

const assert = (condition, message) => { if (!condition) throw new Error(message); };
const mockContainer = () => ({ querySelector: () => null, querySelectorAll: () => [], focus() {} });

export async function runSheetAutoFillTests() {
  const results = [];
  const test = (name, fn) => {
    try { fn(); results.push({ name, pass: true }); }
    catch (error) { results.push({ name, pass: false, error: error.message }); }
  };
  const fillDown = (values, endRow = values.length + 2, fillType) => {
    const grid = new SheetGridController(mockContainer());
    values.forEach((value, index) => {
      grid.cellsData.set(`A${index + 1}`, { val: value, formula: "", style: {} });
    });
    grid._executeAutofill(
      { start: { c: "A", r: 1 }, end: { c: "A", r: values.length } },
      { direction: "down", startCol: "A", endCol: "A", startRow: values.length + 1, endRow, fillType }
    );
    return { grid, values: Array.from({ length: endRow - values.length }, (_, index) => grid.cellsData.get(`A${values.length + index + 1}`)?.val) };
  };

  test("AutoFill nhận thứ viết tắt T2 và giữ dạng chuẩn", () => {
    assert(fillDown(["T2"], 3).values.join(",") === "T3,T4", "T2 phải tiếp tục thành T3, T4");
  });

  test("AutoFill nhận thứ tiếng Việt dạng chữ và không phân biệt hoa thường", () => {
    assert(fillDown(["Thu Hai"], 3).values.join(",") === "Thứ Ba,Thứ Tư", "Thu Hai phải tiếp tục theo tên chuẩn tiếng Việt");
    assert(fillDown(["THU HAI"], 2).values[0] === "Thứ Ba", "Tên thứ tiếng Việt phải khớp không phân biệt hoa thường");
    assert(fillDown(["Chu Nhat"], 2).values[0] === "Thứ Hai", "Chủ Nhật phải xoay về Thứ Hai theo danh sách dạng chữ");
  });

  test("AutoFill nhận thứ tiếng Anh viết tắt", () => {
    assert(fillDown(["Mon"], 3).values.join(",") === "Tue,Wed", "Mon phải tiếp tục thành Tue, Wed");
  });

  test("AutoFill nhận thứ tiếng Anh đầy đủ", () => {
    assert(fillDown(["Monday"], 3).values.join(",") === "Tuesday,Wednesday", "Monday phải tiếp tục thành Tuesday, Wednesday");
  });

  test("AutoFill nhận tháng tiếng Anh đầy đủ", () => {
    assert(fillDown(["January"], 3).values.join(",") === "February,March", "January phải tiếp tục thành February, March");
  });

  test("AutoFill nhiều ô cùng danh sách dùng bước chỉ số", () => {
    assert(fillDown(["Thứ 2", "Thứ 4"], 6).values.join(",") === "Thứ 6,Chủ nhật,Thứ 3,Thứ 5",
      "Thứ 2, Thứ 4 phải tiếp tục theo bước 2 và xoay vòng");
  });

  test("AutoFill vẫn tăng số khi ép kiểu chuỗi số", () => {
    assert(fillDown([1], 3, "series").values.join(",") === "2,3", "Chuỗi số đơn phải tiếp tục 2, 3 khi chọn series");
  });

  test("AutoFill vẫn tăng chuỗi có số ở cuối", () => {
    assert(fillDown(["Item 1"], 3).values.join(",") === "Item 2,Item 3", "Item 1 phải tiếp tục thành Item 2, Item 3");
  });

  test("AutoFill continues dd/mm/yyyy dates across month and year boundaries", () => {
    const grid = new SheetGridController(mockContainer());
    grid.cellsData.set("A1", { val: "31/12/2026", formula: "", style: {} });
    grid.cellsData.set("A2", { val: "01/01/2027", formula: "", style: {} });
    grid._executeAutofill(
      { start: { c: "A", r: 1 }, end: { c: "A", r: 2 } },
      { direction: "down", startCol: "A", endCol: "A", startRow: 3, endRow: 5 }
    );
    assert([3, 4, 5].map(row => grid.cellsData.get(`A${row}`)?.val).join(",") === "02/01/2027,03/01/2027,04/01/2027",
      "Date fill should add one day and preserve dd/mm/yyyy text format");
  });

  test("Double-click AutoFill fills to adjacent contiguous data and is one Undo step", () => {
    const grid = new SheetGridController(mockContainer());
    grid.cellsData.set("G1", { val: "1", formula: "", style: {} });
    grid.cellsData.set("G2", { val: "2", formula: "", style: {} });
    for (let row = 1; row <= 6; row++) grid.cellsData.set(`H${row}`, { val: `row${row}`, formula: "", style: {} });
    grid.selectionRange = { start: { c: "G", r: 1 }, end: { c: "G", r: 2 } };

    assert(grid._autofillDownToAdjacentData() === true, "Adjacent data should give double-click AutoFill a target");
    assert([3, 4, 5, 6].map(row => grid.cellsData.get(`G${row}`)?.val).join(",") === "3,4,5,6",
      "Double-click AutoFill should continue the two-value number series");
    grid.undo();
    assert([3, 4, 5, 6].every(row => {
      const cell = grid.cellsData.get(`G${row}`);
      return !cell || cell.val === "";
    }), "One Undo should remove the entire fill");
  });

  test("Double-click AutoFill does nothing without adjacent contiguous data", () => {
    const grid = new SheetGridController(mockContainer());
    grid.cellsData.set("A1", { val: "source", formula: "", style: {} });
    grid.selectionRange = { start: { c: "A", r: 1 }, end: { c: "A", r: 1 } };
    assert(grid._autofillDownToAdjacentData() === false, "No adjacent data should leave fill unchanged");
    assert(!grid.cellsData.has("A2"), "No target cell should be created");
  });

  return results;
}
