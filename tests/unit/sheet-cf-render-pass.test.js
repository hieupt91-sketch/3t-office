// Lượt vẽ quy tắc định dạng có điều kiện (`_withConditionalRenderPass`) chỉ là bộ nhớ tạm để
// CUỘN nhanh: kết quả `_conditionalCellVisual()` trong lượt phải GIỐNG HỆT ngoài lượt, và
// bộ nhớ tạm phải được xoá khi lượt kết thúc (kể cả khi lỗi).
import { createSheetGridWithSheets } from "./sheet-test-fixtures.js";

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

function container() {
  return {
    querySelector() { return null; }, querySelectorAll() { return []; }, addEventListener() {},
    classList: { add() {}, remove() {}, contains() { return false; } }
  };
}

const cell = (c, r) => ({ start: { c, r }, end: { c, r } });

function buildGrid() {
  const grid = createSheetGridWithSheets(container(), ["Đối chiếu"]);
  const cols = ["A", "B", "C", "D", "E"];
  for (let r = 1; r <= 12; r++) {
    for (const c of cols) grid.setCellValue(c, r, (r * 7 + c.charCodeAt(0)) % 5 === 0 ? "trùng" : String((r * 3 + c.charCodeAt(0)) % 9));
  }
  // Quy tắc một ô (như tệp lan14), vùng nhiều cột, vùng chồng nhau để thứ tự quy tắc có ý nghĩa.
  for (let r = 1; r <= 12; r += 2) grid.addConditionalFormattingRule(cell("B", r), { type: "textContains", text: "tr", color: "#ff0000" });
  for (let r = 2; r <= 12; r += 3) grid.addConditionalFormattingRule(cell("C", r), { type: "duplicate", color: "#ff00ff" });
  grid.addConditionalFormattingRule({ start: { c: "A", r: 1 }, end: { c: "C", r: 12 } }, { type: "greaterThan", value: 4, color: "#00ff00" });
  grid.addConditionalFormattingRule({ start: { c: "B", r: 3 }, end: { c: "E", r: 8 } }, { type: "lessThan", value: 3, color: "#0000ff" });
  grid.addConditionalFormattingRule({ start: { c: "D", r: 1 }, end: { c: "D", r: 12 } }, { type: "dataBar", color: "#638ec6" });
  grid.addConditionalFormattingRule({ start: { c: "E", r: 1 }, end: { c: "E", r: 12 } }, { type: "colorScale2", colors: ["#f8696b", "#63be7b"] });
  grid.addConditionalFormattingRule({ start: { c: "A", r: 1 }, end: { c: "E", r: 12 } }, { type: "duplicate", color: "#ffff00" });
  return { grid, cols };
}

function snapshot(grid, cols) {
  const out = [];
  for (let r = 1; r <= 12; r++) for (const c of [...cols, "F"]) out.push(`${c}${r}=${JSON.stringify(grid._conditionalCellVisual(c, r))}`);
  return out.join("\n");
}

export async function runSheetCfRenderPassTests() {
  const results = [];
  const test = (name, callback) => {
    try { callback(); results.push({ name, pass: true }); }
    catch (error) { results.push({ name, pass: false, error: error.message }); }
  };

  test("CF render pass: kết quả trong lượt vẽ giống hệt ngoài lượt", () => {
    const { grid, cols } = buildGrid();
    const outside = snapshot(grid, cols);
    const inside = grid._withConditionalRenderPass(() => snapshot(grid, cols));
    const insideNoValues = grid._withConditionalRenderPass(() => snapshot(grid, cols), { cacheValues: false });
    assert(outside.includes("#ff0000") && outside.includes("#00ff00") && outside.includes("dataBar")
      && outside.includes("#0000ff") && outside.includes("#ffff00"),"Dữ liệu thử phải khớp nhiều loại quy tắc");
    assert(inside === outside, "Lượt vẽ (có nhớ giá trị) làm đổi kết quả định dạng có điều kiện");
    assert(insideNoValues === outside, "Lượt vẽ (không nhớ giá trị) làm đổi kết quả định dạng có điều kiện");
  });

  test("CF render pass: xoá bộ nhớ tạm sau lượt, kể cả khi lỗi; lượt lồng không xoá lượt ngoài", () => {
    const { grid } = buildGrid();
    grid._withConditionalRenderPass(() => {
      grid._conditionalCellVisual("B", 1);
      grid._withConditionalRenderPass(() => grid._conditionalCellVisual("C", 2));
      assert(grid._cfPass && grid._cfBoundsCache && grid._cfRenderCache, "Lượt lồng đã xoá bộ nhớ tạm của lượt ngoài");
    });
    assert(grid._cfPass === null && grid._cfBoundsCache === null && grid._cfRenderCache === null, "Bộ nhớ tạm còn sống sau lượt vẽ");
    let threw = false;
    try { grid._withConditionalRenderPass(() => { throw new Error("x"); }); } catch { threw = true; }
    assert(threw, "Lỗi trong lượt phải được ném ra ngoài");
    assert(grid._cfPass === null && grid._cfBoundsCache === null && grid._cfRenderCache === null, "Bộ nhớ tạm còn sống sau lượt lỗi");
  });

  test("CF render pass: quy tắc thêm sau lượt trước được áp ngay ở lượt sau", () => {
    const { grid, cols } = buildGrid();
    grid._withConditionalRenderPass(() => snapshot(grid, cols));
    grid.addConditionalFormattingRule(cell("F", 4), { type: "blank", color: "#123456" });
    const fill = grid._withConditionalRenderPass(() => grid._conditionalCellVisual("F", 4).fill);
    assert(fill === "#123456", `Quy tắc mới không được áp: ${fill}`);
  });

  return results;
}
