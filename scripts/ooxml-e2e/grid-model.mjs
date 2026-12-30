/** Mô hình lưới dùng để so hai lần mở hoặc hai đường lưu của cùng một tệp. */

/** Chạy trong trang: rút phần của mô hình mà người dùng thấy hoặc phép lưu dùng tới. */
export function snapshot(firstRow, lastRow) {
  const { grid } = window.__vnoAppInstance.adapter;
  const plain = map => map instanceof Map ? Object.fromEntries(map) : map instanceof Set ? [...map].sort((a, b) => typeof a === "number" ? a - b : String(a).localeCompare(String(b))) : map;
  const drop = new Set(["odf", "styleHashAtImport", "excelCodeInferred"]);
  const clean = value => {
    if (!value || typeof value !== "object") return value;
    if (Array.isArray(value)) return value.map(clean);
    return Object.fromEntries(Object.keys(value).filter(key => !drop.has(key) && value[key] !== undefined && value[key] !== "").sort()
      .map(key => [key, clean(value[key])]));
  };
  // Hai đường ghi cùng một mặc định theo hai kiểu: một bên ghi rõ "none"/"normal", một bên bỏ trống.
  const defaults = { locked: true, formulaHidden: false, whiteSpace: "nowrap", verticalAlignment: "bottom", verticalAlign: "bottom", fontStyle: "normal", fontWeight: "normal" };
  const styleOf = style => Object.fromEntries(Object.entries(clean(style || {})).filter(([key, value]) =>
    !(defaults[key] === value || (key.startsWith("border") && value === "none")
      || (key === "numberFormat" && (value.category === "general" || value.excelCode === "0;0;0;@")))));
  const sheets = {};
  for (const name of grid.sheets) {
    const cells = {};
    for (const [ref, item] of grid.sheetsData[name]) {
      const row = Number(ref.replace(/^[A-Z]+/, ""));
      if (row < firstRow || row > lastRow) continue;
      cells[ref] = { val: item.val ?? "", formula: item.formula || "", ...styleOf(item.style) };
    }
    const state = grid.sheetStates?.[name] || {};
    sheets[name] = {
      cells,
      layout: {
        merges: (grid.mergedRangesBySheet[name] || []).map(m => `${m.start.c}${m.start.r}:${m.end.c}${m.end.r}`).sort(),
        rowHeights: plain(grid.rowHeightsBySheet[name]), colWidths: plain(grid.colWidthsBySheet[name]),
        hiddenRows: plain(grid.userHiddenRowsBySheet[name]), hiddenCols: plain(grid.userHiddenColsBySheet[name]),
        frozen: [state.frozenRows || 0, state.frozenCols || 0], filter: state.filterRange || "",
        pageSetup: grid.pageSetupBySheet?.[name], printArea: grid.printAreaBySheet?.[name] || "",
        rules: grid.conditionalFormattingBySheet?.[name] || [], validations: grid.dataValidationsBySheet?.[name] || [],
        tables: grid.tablesBySheet?.[name] || [], scenarios: grid.scenariosBySheet?.[name] || [], breaks: grid.pageBreaksBySheet?.[name],
        outline: grid.outlineGroupsBySheet?.[name] || [], tabColor: String(state.tabColor || "").toLowerCase(),
        split: [state.splitRow || 0, state.splitCol || 0], comments: grid.commentsBySheet?.[name] || {}, visibility: grid.sheetVisibilityBySheet?.[name] || "visible",
      },
    };
  }
  return { sheets, active: grid.activeSheet, themeId: grid.workbookThemeExplicit ? grid.workbookTheme : "",
    calc: [grid.calculationMode, grid.iterativeCalculation, grid.maxIterations, grid.precisionAsDisplayed, grid.date1904], cellCount: Object.values(grid.sheetsData).reduce((sum, map) => sum + map.size, 0),
    lastRow: Math.max(1, ...grid.sheets.map(name => { let last = 1; for (const ref of grid.sheetsData[name].keys()) last = Math.max(last, Number(ref.replace(/^[A-Z]+/, ""))); return last; })), names: (grid.namedRangesWorkbook || []).map(item => `${item.name}=${item.sheet}!${item.ref}`).sort(),
    charts: Object.fromEntries(grid.sheets.map(name => [name, (grid.chartsBySheet?.[name] || []).map(chart => [chart.type, chart.range, chart.data])])) };
}

export function* differences(a, b, at = "") {
  if (a && b && typeof a === "object" && typeof b === "object") {
    for (const key of new Set([...Object.keys(a), ...Object.keys(b)])) yield* differences(a[key], b[key], `${at}/${key}`);
  } else if (JSON.stringify(a) !== JSON.stringify(b)
    && !(typeof a === "number" && typeof b === "number" && Math.abs(a - b) <= Math.max(1e-9 * Math.abs(a), 1e-12))) {
    yield [at, a, b];
  }
}
