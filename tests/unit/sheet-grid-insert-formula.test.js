import { SheetGridController } from "../../apps/sheet/sheet-grid.js";

const assert = (condition, message) => { if (!condition) throw new Error(message); };

function makeGrid(values) {
  const grid = Object.create(SheetGridController.prototype);
  grid.selectedCoord = { c: "C", r: 7 };
  grid.cellsData = new Map(Object.entries(values).map(([row, val]) => [`C${row}`, { val }]));
  grid.formulaInput = { value: "" };
  grid.setCellValue = (col, row, formula) => {
    grid.written = { col, row, formula };
    return true;
  };
  return grid;
}

export async function runSheetGridInsertFormulaTests() {
  const results = [];
  const test = (name, fn) => {
    try { fn(); results.push({ name, pass: true }); }
    catch (error) { results.push({ name, pass: false, error: error.message }); }
  };

  test("AutoAverage includes the full contiguous numeric range above the active cell", () => {
    const grid = makeGrid({ 1: "Số tiền", 2: 1234.5, 3: 5678.9, 4: 2468, 5: 1357.2, 6: 9876.5 });
    grid.insertFormula("AVERAGE");
    assert(grid.written.formula === "=AVERAGE(C2:C6)", `Formula sai: ${grid.written.formula}`);
    assert(grid.formulaInput.value === "=AVERAGE(C2:C6)", `Formula bar sai: ${grid.formulaInput.value}`);
  });

  test("AutoSum stops at the first blank or nonnumeric cell", () => {
    const grid = makeGrid({ 2: 10, 3: 20, 4: "ghi chú", 5: 50, 6: 60 });
    grid.insertFormula("SUM");
    assert(grid.written.formula === "=SUM(C5:C6)", `Formula sai: ${grid.written.formula}`);
  });

  test("Shrink Font moves down from imported 11 pt despite px rounding", () => {
    const grid = Object.create(SheetGridController.prototype);
    grid.selectedCoord = { c: "B", r: 2 };
    grid.cellsData = new Map([["B2", { style: { fontSize: "14.67px" } }]]);
    grid.setStyle = (prop, value) => { grid.changed = [prop, value]; return true; };
    grid.adjustFontSize(-1);
    assert(JSON.stringify(grid.changed) === JSON.stringify(["fontSize", "13.33px"]), `Font size sai: ${JSON.stringify(grid.changed)}`);
  });

  test("Formula input composition leaves browser value and selection untouched; commit preserves selection", () => {
    const grid = Object.create(SheetGridController.prototype);
    let value = "a\u0301bc", writes = 0, selections = 0;
    grid.formulaInput = { get value() { return value; }, set value(v) { writes++; value = v; },
      selectionStart: 2, selectionEnd: 4, selectionDirection: "backward",
      setSelectionRange(start, end, direction) { selections++; this.selectionStart = start; this.selectionEnd = end; this.selectionDirection = direction; } };
    grid.formulaEntry = { sheet: "other", coord: {}, update(v, caret) { this.value = v; this.caret = caret; } };
    grid.activeSheet = "active"; grid.selectedCoord = { c: "A", r: 1 };
    grid._refreshFormulaEntryVisuals = () => {};
    grid._setFormulaEntryValue(value, 2, { source: "input", composing: true });
    assert(writes === 0 && selections === 0 && grid.formulaInput.selectionEnd === 4, "Composition changed the input or selection");
    grid._setFormulaEntryValue(value, 2, { source: "input" });
    assert(writes === 1 && selections === 1 && grid.formulaInput.selectionStart === 2 && grid.formulaInput.selectionEnd === 4 && grid.formulaInput.selectionDirection === "backward", "Committed selection was not preserved");
    grid._setFormulaEntryValue("=SUM(", 5, { source: "point" });
    assert(value === "=SUM(" && grid.formulaInput.selectionStart === 5 && grid.formulaInput.selectionEnd === 5, "Command caret was not applied");
  });

  return results;
}
