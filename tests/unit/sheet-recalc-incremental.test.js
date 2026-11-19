/**
 * VN Office — Unit Tests: tính lại công thức TĂNG DẦN không được quét cả sổ
 *
 * VÌ SAO CÓ BÀI NÀY
 * `_recalculateAllFormulas()` đã có sẵn đồ thị phụ thuộc và `_getDirtyFormulaOrder()`,
 * nhưng danh sách ô "bẩn" chỉ được dùng để HỎI "ô này có trong danh sách không": vòng lặp
 * vẫn chạy `for (const [k, itm] of map.entries())` trên MỌI Ô CỦA MỌI SHEET và
 * `JSON.stringify([sheet, coord])` cho từng ô chỉ để tra.
 *
 * Đo trong app thật, gõ MỘT ô rồi Enter:
 *     lan01     37.598 ô  ->  36 ms chiếm luồng giao diện
 *     lan14  1.490.828 ô  -> 593 ms (lần đầu 2.414 ms)
 * Thời gian nở theo TỔNG SỐ Ô của sổ, không theo số ô phụ thuộc — gõ trong sổ lớn thì mỗi
 * ký tự là hơn nửa giây đứng máy.
 *
 * Bài này khóa lại cả hai chiều, bằng cách đếm số lần `map.entries()` bị gọi:
 *   1. có `incremental`  -> KHÔNG được quét (`entries()` 0 lần), và vẫn tính đúng ô phụ thuộc;
 *   2. không `incremental` -> VẪN quét hết (đường tính lại toàn bộ phải còn nguyên).
 */

import { SheetGridController } from "../../apps/sheet/sheet-grid.js";

/** Map có đếm số lần bị quét tuần tự, để biết vòng lặp có đi hết sổ hay không. */
class MapDemQuet extends Map {
  constructor(entries) {
    super(entries);
    this.soLanEntries = 0;
    this.soLanIterator = 0;
  }
  entries() {
    this.soLanEntries += 1;
    return super.entries();
  }
  [Symbol.iterator]() {
    this.soLanIterator += 1;
    return super[Symbol.iterator]();
  }
}

function dungLuoi(soOThuong) {
  const grid = Object.create(SheetGridController.prototype);
  const o = [];
  for (let i = 1; i <= soOThuong; i++) o.push([`A${i}`, { val: i }]);
  o.push(["B1", { formula: "=A1*2", val: 0 }]);
  const map = new MapDemQuet(o);

  let soLanDanhGia = 0;
  Object.assign(grid, {
    sheets: ["Sheet1"],
    activeSheet: "Sheet1",
    sheetsData: { Sheet1: map },
    container: null,
    calculationMode: "automatic",
    precisionAsDisplayed: false,
    iteration: false,
    dataTablesBySheet: {},
    _formulaDependencyGraph: null,
    formulaEngine: {
      cellsData: null,
      getStaticFormulaReferences: () => ({ safe: true, references: [] }),
      evaluate: () => { soLanDanhGia += 1; return 42; },
      clearCache() {},
      bumpSheetVersion() {}
    }
  });
  // Thay phần máy móc đồ thị bằng bản giả: bài này kiểm ĐÚNG vòng lặp tính lại, không
  // kiểm lại bộ dựng đồ thị (đã có bài riêng cho công thức).
  grid._buildFormulaDependencyGraph = () => ({ formulas: new Map() });
  grid._detectCircularFormulas = () => new Set();
  grid._getDirtyFormulaOrder = () => [{ sheet: "Sheet1", coord: "B1" }];
  grid._refreshVisibleRuleVisuals = () => {};
  grid._updateWatchWindow = () => {};
  grid._refreshDataTables = () => {};
  grid._isExternalLink = () => false;
  return { grid, map, soLanDanhGia: () => soLanDanhGia };
}

export async function runSheetRecalcIncrementalTests() {
  const results = [];
  const test = (name, fn) => {
    try {
      fn();
      results.push({ name, pass: true });
    } catch (error) {
      results.push({ name, pass: false, error: String(error?.message || error) });
    }
  };

  test("Sửa một ô: KHÔNG quét cả sổ, chỉ tính ô phụ thuộc", () => {
    const { grid, map, soLanDanhGia } = dungLuoi(500);
    map.soLanEntries = 0;
    map.soLanIterator = 0;

    grid._recalculateAllFormulas("A1", false, { sheet: "Sheet1", coord: "A1" });

    if (map.soLanEntries !== 0) {
      throw new Error(`đường tăng dần vẫn quét tuần tự cả sổ: entries() bị gọi ${map.soLanEntries} lần`);
    }
    if (soLanDanhGia() !== 1) {
      throw new Error(`phải đánh giá đúng 1 ô công thức, thực tế ${soLanDanhGia()}`);
    }
    if (map.get("B1").val !== 42) throw new Error("ô phụ thuộc chưa được cập nhật giá trị");
  });

  test("Tính lại toàn bộ (không incremental) VẪN quét hết sổ", () => {
    const { grid, map, soLanDanhGia } = dungLuoi(50);
    map.soLanEntries = 0;

    grid._recalculateAllFormulas();

    if (map.soLanEntries < 1) throw new Error("đường tính lại toàn bộ phải quét tuần tự cả sổ");
    if (soLanDanhGia() !== 1) {
      throw new Error(`sổ chỉ có 1 ô công thức nên phải đánh giá 1 lần, thực tế ${soLanDanhGia()}`);
    }
    if (map.get("B1").val !== 42) throw new Error("ô công thức chưa được cập nhật giá trị");
  });

  test("Ô vừa sửa (excludeKey) không bị tự tính lại trên đường tăng dần", () => {
    const { grid, map } = dungLuoi(10);
    // Chính ô B1 là ô người dùng vừa gõ: không được đánh giá lại đè lên thứ vừa nhập.
    grid._getDirtyFormulaOrder = () => [{ sheet: "Sheet1", coord: "B1" }];
    map.get("B1").val = 7;

    grid._recalculateAllFormulas("B1", false, { sheet: "Sheet1", coord: "B1" });

    if (map.get("B1").val !== 7) {
      throw new Error(`ô vừa sửa bị tính lại đè (val=${map.get("B1").val}, đáng ra giữ 7)`);
    }
  });

  test("Ô trong danh sách đã bị xóa thì bỏ qua, không lỗi", () => {
    const { grid } = dungLuoi(10);
    grid._getDirtyFormulaOrder = () => [
      { sheet: "Sheet1", coord: "ZZ999" },      // không tồn tại
      { sheet: "SheetKhongCo", coord: "B1" },   // sheet không tồn tại
      { sheet: "Sheet1", coord: "B1" }
    ];
    grid._recalculateAllFormulas("A1", false, { sheet: "Sheet1", coord: "A1" });
    if (grid.sheetsData.Sheet1.get("B1").val !== 42) {
      throw new Error("ô hợp lệ sau mục không tồn tại phải vẫn được tính");
    }
  });

  return results;
}
