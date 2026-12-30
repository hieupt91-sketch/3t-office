/** Small dependency-free chart data normalization for 3T Slide. */

export const SLIDES_CHART_TYPES = ["bar", "line", "pie", "area"];

function numeric(value) {
  if (typeof value === "number") return Number.isFinite(value) ? value : 0;
  const parsed = Number(String(value ?? "").trim().replace(/\s/g, "").replace(/[₫%]/g, "").replace(/\.(?=\d{3}(?:\D|$))/g, "").replace(",", ".").replace(/[^\d.+-]/g, ""));
  return Number.isFinite(parsed) ? parsed : 0;
}

export function normalizeSlidesChart(chart = {}) {
  const type = SLIDES_CHART_TYPES.includes(chart.chartType || chart.type) ? (chart.chartType || chart.type) : "bar";
  const labels = Array.isArray(chart.labels) ? chart.labels.map((item, index) => String(item || `Mục ${index + 1}`)) : [];
  // Từ hai dãy số trở lên thì có `series`; `data` luôn là dãy đầu để phần chỉ biết một dãy vẫn chạy.
  const series = Array.isArray(chart.series) && chart.series.length > 1
    ? chart.series.map((item, index) => ({ name: String(item?.name || `Dãy ${index + 1}`), data: Array.isArray(item?.data) ? item.data.map(numeric) : [] }))
    : null;
  const data = series ? series[0].data : Array.isArray(chart.data) ? chart.data.map(numeric) : [];
  const length = Math.max(labels.length, data.length, ...(series || []).map(item => item.data.length));
  const filled = values => Array.from({ length }, (_, index) => values[index] ?? 0);
  return {
    chartType: type,
    title: String(chart.title || "Biểu đồ dữ liệu"),
    labels: Array.from({ length }, (_, index) => labels[index] || `Mục ${index + 1}`),
    data: filled(data),
    ...(series ? { series: series.map(item => ({ name: item.name, data: filled(item.data) })) } : {})
  };
}
