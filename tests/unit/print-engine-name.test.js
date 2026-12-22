// Kiem tra nhan bo dung trang in khong lo ten thu vien ben trong.
import { engineDisplayName, preparePrintSource, startPrintDialogLoading, waitForScreenPrintReady } from "../../platform/print/print-dialog.js";

export async function runPrintEngineNameTests() {
  const results = [];
  const check = (name, condition, detail = "") => results.push({ name, pass: Boolean(condition), error: condition ? "" : detail });
  const banned = /libre\s?office|soffice|openoffice|microsoft|powerpoint|\bwps\b|(?<![-\w])(?:word|excel)(?![-\w])/i;

  for (const id of ["LibreOffice", "libreoffice", "soffice.bin", "OpenOffice"]) {
    const shown = engineDisplayName(id);
    check(
      `Bộ dựng nội bộ "${id}" hiển thị trung tính, không lộ tên thư viện`,
      !banned.test(shown) && shown.includes("3T Office"),
      shown
    );
  }
  for (const id of ["Microsoft Office", "WPS", "Microsoft Word", "Kingsoft WPS"]) {
    const shown = engineDisplayName(id);
    check(
      `Bộ dựng ngoài "${id}" hiển thị trung tính, không nêu tên hãng`,
      !banned.test(shown),
      shown
    );
  }
  check("Chưa biết bộ dựng thì báo đang kiểm tra", engineDisplayName("") === "đang kiểm tra…", engineDisplayName(""));

  const source = await (await import("node:fs/promises")).readFile(
    new URL("../../platform/print/print-dialog.js", import.meta.url), "utf-8"
  );
  const visible = source.match(/(?:textContent\s*=|<span>|<p[^>]*>)[^\n]*/g) || [];
  const leaking = visible.filter(line => banned.test(line) && !line.includes("banned") && !line.includes("engineDisplayName"));
  check(
    "Hộp thoại In không in thẳng tên thư viện ra giao diện",
    leaking.length === 0,
    leaking.slice(0, 2).join(" | ")
  );

  let attempts = 0;
  const readySource = { pageCount: 1, marker: "print-only-dom-ready" };
  const readySourceResult = await waitForScreenPrintReady(
    () => (attempts++ === 0 ? null : readySource),
    { maxWaitMs: 50, pollIntervalMs: 0 },
  );
  check(
    "Screen-render in lại được chọn khi nguồn Sheet/Slides sẵn sàng sau lần kiểm tra đầu",
    readySourceResult === readySource && attempts >= 2,
    `source=${readySourceResult?.marker || "null"}, attempts=${attempts}`
  );
  let prepareCalls = 0;
  const engine = { preparePrintDocument: async () => { prepareCalls++; return { status: "ok", sessionId: "pdf" }; } };
  const prepareOffice = () => engine.preparePrintDocument();
  const instant = await preparePrintSource({ useOffice: false, getScreenSource: () => readySource, maxWaitMs: 0, prepareOffice });
  check("Nguồn màn hình sẵn sàng không gọi preparePrintDocument", instant.screenSource === readySource && prepareCalls === 0);
  let delayedAttempts = 0;
  const delayed = await preparePrintSource({ useOffice: false, getScreenSource: () => delayedAttempts++ ? readySource : null, maxWaitMs: 50, prepareOffice });
  check("Nguồn màn hình đến trễ không gọi preparePrintDocument", delayed.screenSource === readySource && prepareCalls === 0);
  const fallback = await preparePrintSource({ useOffice: false, getScreenSource: () => null, maxWaitMs: 0, prepareOffice });
  check("Không có nguồn màn hình thì tạo PDF", fallback.prepared?.sessionId === "pdf" && prepareCalls === 1);
  const office = await preparePrintSource({ useOffice: true, getScreenSource: () => readySource, maxWaitMs: 0, prepareOffice });
  check("Chọn phần mềm văn phòng thì tạo PDF", office.prepared?.sessionId === "pdf" && !office.screenSource && prepareCalls === 2);
  let resolveOffice, resolvePrinters;
  const pendingOffice = new Promise((resolve) => { resolveOffice = resolve; });
  const pendingPrinters = new Promise((resolve) => { resolvePrinters = resolve; });
  const calls = [];
  const preview = startPrintDialogLoading({
    preparePreview: async (useOffice) => { calls.push(`preview:${useOffice}`); return "visible"; },
    loadOffice: async () => { calls.push("office"); await pendingOffice; calls.push("office done"); },
    loadPrinters: async () => { calls.push("printers"); await pendingPrinters; calls.push("printers done"); },
  });
  const previewResult = await preview;
  check("Preview mặc định hoàn tất khi dò Office và máy in vẫn đang chờ",
    previewResult === "visible" && calls[0] === "preview:false" && calls.includes("office") && calls.includes("printers") && !calls.includes("office done") && !calls.includes("printers done"), calls.join(", "));
  resolveOffice();
  resolvePrinters();
  return results;
}
