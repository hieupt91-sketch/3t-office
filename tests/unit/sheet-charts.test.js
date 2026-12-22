/** Behavioral tests — real Sheet chart data, rendering, refresh and sheet isolation. */
import { SheetGridController } from "../../apps/sheet/sheet-grid.js";
import { createSheetGridWithSheets } from "./sheet-test-fixtures.js";
import { SheetChartBuilder } from "../../apps/sheet/sheet-chart.js";

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

function container() {
  return {
    querySelector() { return null; },
    querySelectorAll() { return []; },
    addEventListener() {},
    classList: { add() {}, remove() {} }
  };
}

class FakePanel {
  constructor() {
    this.dataset = {};
    this.style = {};
    this.className = "";
    this._innerHTML = "";
    this.deleteHandler = null;
    this.listeners = new Map();
    this.resizeHandles = [];
    this.attributes = {};
  }
  set innerHTML(value) {
    this._innerHTML = String(value);
    this.resizeHandles = Array.from(this._innerHTML.matchAll(/data-chart-resize="([^"]+)"/g), match => {
      const handle = {
        dataset: { chartResize: match[1] },
        listeners: new Map(),
        addEventListener: (event, handler) => handle.listeners.set(event, handler),
        dispatch: (event, payload = {}) => handle.listeners.get(event)?.(eventPayload(payload, handle)),
        setPointerCapture() {},
        releasePointerCapture() {}
      };
      return handle;
    });
  }
  get innerHTML() { return this._innerHTML; }
  setAttribute(name, value) { this.attributes[name] = String(value); }
  addEventListener(event, handler) { this.listeners.set(event, handler); }
  dispatch(event, payload = {}) { this.listeners.get(event)?.(eventPayload(payload, payload.target || this)); }
  setPointerCapture() {}
  releasePointerCapture() {}
  querySelector(selector) {
    if (selector !== "[data-chart-delete]") return null;
    return { addEventListener: (_event, handler) => { this.deleteHandler = handler; } };
  }
  querySelectorAll(selector) {
    if (selector === "[data-chart-resize]") return this.resizeHandles;
    return [];
  }
  focus() {}
  classList = {
    add: (...names) => { for (const name of names) if (!this.className.includes(name)) this.className += ` ${name}`; },
    remove: (...names) => { for (const name of names) this.className = this.className.split(" ").filter(item => !names.includes(item)).join(" "); },
    toggle: (name, force) => { if (force) this.classList.add(name); else this.classList.remove(name); }
  };
}

function eventPayload(payload, target) {
  return {
    ...payload,
    target,
    preventDefault() {},
    stopPropagation() {}
  };
}

function chartLayer() {
  return {
    children: [],
    set innerHTML(_value) { this.children = []; },
    appendChild(child) { this.children.push(child); return child; }
  };
}

export async function runSheetChartTests() {
  const results = [];
  const test = async (name, callback) => {
    try {
      await callback();
      results.push({ name, pass: true });
    } catch (error) {
      results.push({ name, pass: false, error: error.message });
    }
  };
  const originalDocument = globalThis.document;
  const originalWindow = globalThis.window;
  const pointerTarget = {
    listeners: new Map(),
    addEventListener(event, handler) { this.listeners.set(event, handler); },
    removeEventListener(event, handler) { if (this.listeners.get(event) === handler) this.listeners.delete(event); },
    dispatch(event, payload = {}) { this.listeners.get(event)?.({ ...payload }); }
  };
  globalThis.document = { createElement: () => new FakePanel() };
  globalThis.window = pointerTarget;

  try {
    await test("Sheet Charts: openChartBuilder dùng dữ liệu thật của vùng chọn", async () => {
      const grid = createSheetGridWithSheets(container(), ["Dự toán chi phí", "Kế hoạch Q3", "Nhân sự"]);
      await grid.initializeOptionalDocumentFeatures();
      grid.setCellValue("A", 1, "Tháng 1");
      grid.setCellValue("B", 1, 125);
      grid.setCellValue("A", 2, "Tháng 2");
      grid.setCellValue("B", 2, 260);
      grid.selectionRange = { start: { c: "A", r: 1 }, end: { c: "B", r: 2 } };

      const originalModal = SheetChartBuilder.showChartModal;
      let receivedItems;
      try {
        SheetChartBuilder.showChartModal = (items, onInsert, options) => {
          receivedItems = items;
          assert(options.rangeLabel === "A1:B2", "Dialog phải hiển thị đúng nhãn vùng chọn A1:B2");
          onInsert("line");
          return { opened: true };
        };
        await grid.openChartBuilder();
      } finally {
        SheetChartBuilder.showChartModal = originalModal;
      }

      assert(JSON.stringify(receivedItems) === JSON.stringify([
        { label: "Tháng 1", value: 125 },
        { label: "Tháng 2", value: 260 }
      ]), `Dialog nhận sai dữ liệu thật: ${JSON.stringify(receivedItems)}`);
      const chart = grid.getCharts()[0];
      assert(chart?.type === "line", "Callback Chèn phải lưu chart loại line vào state");
      assert(chart.range.start.c === "A" && chart.range.end.c === "B", "Chart phải lưu vùng nguồn A1:B2");
    });

    await test("Sheet Charts: insert render SVG và tự cập nhật khi ô nguồn đổi", async () => {
      const grid = createSheetGridWithSheets(container(), ["Dự toán chi phí", "Kế hoạch Q3", "Nhân sự"]);
      await grid.initializeOptionalDocumentFeatures();
      grid.chartLayer = chartLayer();
      grid.setCellValue("A", 4, "Doanh thu");
      grid.setCellValue("B", 4, 100);
      const chart = grid.insertChart("bar", { start: { c: "A", r: 4 }, end: { c: "B", r: 4 } });
      assert(grid.chartLayer.children.length === 1, "Phải render đúng một chart panel vào DOM");
      assert(grid.chartLayer.children[0].innerHTML.includes('<svg data-chart-type="bar"'), "Chart panel phải chứa SVG bar thật");
      assert(grid.chartLayer.children[0].innerHTML.includes('data-value="100"'), "SVG phải chứa giá trị nguồn 100");

      grid.setCellValue("B", 4, 375);
      assert(chart.data[0] === 375, "State chart phải cập nhật thành 375 khi ô nguồn đổi");
      assert(grid.chartLayer.children[0].innerHTML.includes('data-value="375"'), "SVG phải được vẽ lại với giá trị 375");
      assert(!grid.chartLayer.children[0].innerHTML.includes('data-value="100"'), "SVG cũ không được giữ giá trị 100");
    });

    await test("Sheet Charts: chart overlay dùng nền theo giao diện, không ép nền trắng", async () => {
      const grid = createSheetGridWithSheets(container(), ["Dự toán chi phí"]);
      await grid.initializeOptionalDocumentFeatures();
      grid.chartLayer = chartLayer();
      grid.setCellValue("A", 1, "Doanh thu");
      grid.setCellValue("B", 1, 100);
      grid.insertChart("bar", { start: { c: "A", r: 1 }, end: { c: "B", r: 1 } });
      const panel = grid.chartLayer.children[0];
      assert(!panel.style.cssText.includes("background:#fff"), panel.style.cssText);
      assert(panel.innerHTML.includes('style="background:transparent"'), "SVG phải để nền panel theo theme");
    });

    await test("Sheet Charts: vị trí đã import dùng anchor thay vì vùng dữ liệu", async () => {
      const grid = createSheetGridWithSheets(container(), ["Dự toán chi phí"]);
      await grid.initializeOptionalDocumentFeatures();
      grid.chartLayer = chartLayer();
      grid.setCellValue("A", 1, "Doanh thu");
      grid.setCellValue("B", 1, 100);
      const chart = grid.insertChart("bar", { start: { c: "A", r: 1 }, end: { c: "B", r: 1 } });
      chart.x = 961;
      chart.y = 22;
      grid.renderCharts();
      const panel = grid.chartLayer.children[0];
      assert(panel.style.cssText.includes("left:961px") && panel.style.cssText.includes("top:22px"), panel.style.cssText);
    });

    await test("Sheet Charts: chọn, kéo và resize cập nhật model + hoàn tác được", async () => {
      const grid = createSheetGridWithSheets(container(), ["Dữ liệu"]);
      await grid.initializeOptionalDocumentFeatures();
      grid.chartLayer = chartLayer();
      grid.setCellValue("A", 1, "Doanh thu");
      grid.setCellValue("B", 1, 100);
      const chart = grid.insertChart("bar", { start: { c: "A", r: 1 }, end: { c: "B", r: 1 } });
      const original = { x: chart.x, y: chart.y, w: chart.w, h: chart.h };
      let panel = grid.chartLayer.children[0];

      panel.dispatch("pointerdown", { button: 0, clientX: 100, clientY: 80, pointerId: 1 });
      pointerTarget.dispatch("pointermove", { clientX: 135, clientY: 120, pointerId: 1 });
      pointerTarget.dispatch("pointerup", { clientX: 135, clientY: 120, pointerId: 1 });
      assert(grid.selectedChartId === chart.id, "Nhấn chart phải chọn đúng chart");
      assert(chart.x === original.x + 35 && chart.y === original.y + 40, JSON.stringify(chart));

      panel = grid.chartLayer.children[0];
      const seHandle = panel.querySelectorAll("[data-chart-resize]").find(handle => handle.dataset.chartResize === "se");
      seHandle.dispatch("pointerdown", { clientX: 200, clientY: 200, pointerId: 2 });
      pointerTarget.dispatch("pointermove", { clientX: 260, clientY: 245, pointerId: 2 });
      pointerTarget.dispatch("pointerup", { clientX: 260, clientY: 245, pointerId: 2 });
      assert(chart.w === original.w + 60 && chart.h === original.h + 45, JSON.stringify(chart));
      assert(grid.chartLayer.children[0].style.cssText.includes(`width:${chart.w}px`) && grid.chartLayer.children[0].style.cssText.includes(`height:${chart.h}px`), grid.chartLayer.children[0].style.cssText);

      grid.undo();
      assert(chart.w === original.w && chart.h === original.h, "Ctrl+Z phải hoàn tác kích thước chart");
      grid.undo();
      assert(chart.x === original.x && chart.y === original.y, "Ctrl+Z phải hoàn tác vị trí chart");
    });

    await test("Sheet Charts D10: vị trí chèn được ghi vào model để giữ anchor khi lưu", async () => {
      const grid = createSheetGridWithSheets(container(), ["Dự toán chi phí"]);
      await grid.initializeOptionalDocumentFeatures();
      grid.chartLayer = chartLayer();
      grid.setCellValue("B", 1, "Tên hàng");
      grid.setCellValue("C", 1, "Số lượng");
      grid.setCellValue("B", 2, "Bút bi");
      grid.setCellValue("C", 2, 120);
      const chart = grid.insertChart("bar", { start: { c: "B", r: 1 }, end: { c: "C", r: 2 } });
      assert(chart.x === 346 && chart.y === 28, `Anchor model=${JSON.stringify({ x: chart.x, y: chart.y })}`);
      assert(grid.chartLayer.children[0].style.cssText.includes("left:346px") && grid.chartLayer.children[0].style.cssText.includes("top:28px"), grid.chartLayer.children[0].style.cssText);
    });

    await test("Sheet Charts: sửa riêng tiêu đề trục X/Y, render SVG và hoàn tác được", async () => {
      const grid = createSheetGridWithSheets(container(), ["Dự toán chi phí", "Kế hoạch Q3", "Nhân sự"]);
      await grid.initializeOptionalDocumentFeatures();
      grid.chartLayer = chartLayer();
      grid.setCellValue("A", 1, "Tháng");
      grid.setCellValue("B", 1, 10);
      const chart = grid.insertChart("bar", { start: { c: "A", r: 1 }, end: { c: "B", r: 1 } });
      grid.updateChartAxisTitles(chart.id, { title: "Doanh thu theo tháng", xAxisTitle: "Tháng", yAxisTitle: "Doanh thu" });
      assert(chart.title === "Doanh thu theo tháng", `Tiêu đề biểu đồ phải được cập nhật qua hộp thoại trục: ${chart.title}`);
      assert(chart.xAxisTitle === "Tháng" && chart.yAxisTitle === "Doanh thu", JSON.stringify(chart));
      const svg = grid.chartLayer.children[0].innerHTML;
      assert(svg.includes('data-chart-title') && svg.includes(">Doanh thu theo tháng</text>"), svg);
      assert(svg.includes('data-axis-title="x"') && svg.includes(">Tháng</text>"), svg);
      assert(svg.includes('data-axis-title="y"') && svg.includes(">Doanh thu</text>"), svg);
      grid.undo();
      assert(chart.title.startsWith("Biểu đồ ") && !chart.xAxisTitle && !chart.yAxisTitle, "Ctrl+Z phải trả tiêu đề biểu đồ và hai trục về trạng thái trước");
    });

    await test("Sheet Charts G3: đủ loại, nhiều chuỗi, nhãn, chuyển hàng/cột và xu hướng đều hoạt động", async () => {
      const grid = createSheetGridWithSheets(container(), ["Dữ liệu", "Trang 2"]);
      await grid.initializeOptionalDocumentFeatures();
      grid.chartLayer = chartLayer();
      [["A", 1, "Tháng"], ["B", 1, "Thực hiện"], ["C", 1, "Kế hoạch"], ["D", 1, "Quy mô"],
        ["A", 2, "T1"], ["B", 2, 10], ["C", 2, 15], ["D", 2, 5],
        ["A", 3, "T2"], ["B", 3, 20], ["C", 3, 18], ["D", 3, 9]].forEach(([c, r, value]) => grid.setCellValue(c, r, value));
      const range = { start: { c: "A", r: 1 }, end: { c: "D", r: 3 } };
      for (const type of ["bar-horizontal", "column-stacked", "column-stacked-100", "scatter", "combo", "radar", "bubble"]) {
        const chart = grid.insertChart(type, range);
        assert(chart?.series?.length === 3, `${type}: phải giữ 3 chuỗi số`);
        assert(SheetChartBuilder.generateSvg(chart).includes(`data-chart-type="${type}"`), `${type}: SVG không đúng loại`);
        grid.deleteChart(chart.id);
      }
      const chart = grid.insertChart("combo", range);
      grid.toggleChartDataLabels(chart.id);
      grid.toggleChartTrendline(chart.id);
      let svg = SheetChartBuilder.generateSvg(chart);
      assert(chart.dataLabels && svg.includes("data-chart-label"), "Nhãn dữ liệu phải hiện thật trên SVG");
      assert(chart.trendline && svg.includes("data-chart-trendline"), "Đường xu hướng phải hiện thật trên SVG");
      assert(svg.includes('data-axis="secondary-value"') && svg.includes('data-series-type="bar"') && svg.includes('data-series-type="line"'), "Combo phải dựng cột và chuỗi đường trên trục phụ");
      grid.switchChartRowsColumns(chart.id);
      assert(chart.switchRowsColumns && chart.series.length === 2 && chart.series[0].values.length === 3, JSON.stringify(chart.series));
      svg = SheetChartBuilder.generateSvg(chart);
      assert(svg.includes('data-series-index="1"'), "Chuyển hàng/cột phải vẽ lại nhiều chuỗi");
    });

    await test("Sheet Charts: state và DOM không rò rỉ chéo sheet", async () => {
      const grid = createSheetGridWithSheets(container(), ["Dự toán chi phí", "Kế hoạch Q3", "Nhân sự"]);
      await grid.initializeOptionalDocumentFeatures();
      grid.chartLayer = chartLayer();
      grid.setCellValue("A", 1, "Sheet một");
      grid.setCellValue("B", 1, 10);
      grid.insertChart("pie", { start: { c: "A", r: 1 }, end: { c: "B", r: 1 } });
      const firstSheet = grid.activeSheet;

      grid.switchSheet("Kế hoạch Q3");
      assert(grid.getCharts().length === 0, "Sheet thứ hai phải có chart state riêng rỗng");
      assert(grid.chartLayer.children.length === 0, "Chart của sheet đầu không được hiện trên sheet thứ hai");
      grid.setCellValue("A", 1, "Sheet hai");
      grid.setCellValue("B", 1, 99);
      grid.insertChart("area", { start: { c: "A", r: 1 }, end: { c: "B", r: 1 } });

      grid.switchSheet(firstSheet);
      assert(grid.getCharts().length === 1 && grid.getCharts()[0].type === "pie", "Quay lại phải khôi phục đúng chart sheet đầu");
      assert(grid.chartLayer.children.length === 1 && grid.chartLayer.children[0].dataset.sheet === firstSheet, "DOM chỉ được render chart của active sheet");
      assert(grid.chartLayer.children[0].innerHTML.includes('data-value="10"'), "Chart sheet đầu phải giữ dữ liệu riêng 10");
    });

    await test("Sheet Charts: xóa chart loại bỏ state và SVG", async () => {
      const grid = createSheetGridWithSheets(container(), ["Dự toán chi phí", "Kế hoạch Q3", "Nhân sự"]);
      await grid.initializeOptionalDocumentFeatures();
      grid.chartLayer = chartLayer();
      grid.setCellValue("A", 3, 42);
      const chart = grid.insertChart("bar", { start: { c: "A", r: 3 }, end: { c: "A", r: 3 } });
      const panel = grid.chartLayer.children[0];
      assert(panel.dataset.chartId === chart.id && typeof panel.deleteHandler === "function", "Chart render phải có nút xóa gắn đúng id");
      panel.deleteHandler();
      assert(grid.getCharts().length === 0, "Chart đã xóa không được còn trong state");
      assert(grid.chartLayer.children.length === 0, "Chart đã xóa không được còn trong DOM");
    });
  } finally {
    globalThis.document = originalDocument;
    globalThis.window = originalWindow;
  }

  return results;
}
