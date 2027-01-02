/**
 * Kiểm ứng dụng ĐÃ CÀI, cửa sổ thật (WebView2 trên Windows, QtWebEngine trên macOS): khởi động kèm tệp, sửa một ô, lưu, so tệp.
 *   python scripts/ooxml-e2e/make_fixtures.py <thư mục>
 *   node scripts/ooxml-e2e/installed-app.mjs <thư mục> <chương trình> [đối số...]      ví dụ: ... Sheet.exe
 * Không đặt VNO_OOXML_ENGINE*: bật hay tắt engine là do vnoffice-config.json của bản cài, trừ lượt ép tắt.
 */
import { execFileSync, spawn } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { connectToPort, findFreePort, sleep } from "../../tests/live/cdp/client.mjs";
import { buildCdpEnvironment } from "../../tests/live/cdp/session.mjs";

const here = path.dirname(fileURLToPath(import.meta.url));
const dir = path.resolve(process.argv[2]);
const [command, ...commandArgs] = process.argv.slice(3);
const off = { VNO_OOXML_ENGINE: "0", VNO_OOXML_ENGINE_OPEN: "0" };
const cases = [
  { name: "tệp thường: mở và lưu bằng engine", file: "plain.xlsx", open: true, save: true, sum: 9180 },
  { name: "tệp có biểu đồ: LibreOffice mở, engine lưu", file: "base.xlsx", open: false, save: true, sum: 9180 },
  { name: "ép tắt engine: đi đường LibreOffice như cũ", file: "plain.xlsx", open: false, save: false, sum: 9180, env: off },
];

/** Tiến trình của ứng dụng và LibreOffice đang chạy, kèm tuổi: mở kẹt thì thấy kẹt ở tiến trình nào. */
function processes() {
  const [tool, args] = process.platform === "win32"
    ? ["powershell", ["-NoProfile", "-Command", "Get-CimInstance Win32_Process | Where-Object { $_.Name -match '^(python|soffice|ooxml)' } | ForEach-Object { '{0} cha {1}, {2:n0} giây: {3}' -f $_.ProcessId, $_.ParentProcessId, ((Get-Date) - $_.CreationDate).TotalSeconds, $_.CommandLine }"]]
    : ["sh", ["-c", "ps -eo pid,ppid,etime,args | grep -E 'main.py|soffice|ooxml-engine' | grep -vE 'grep|installed-app|QtWebEngineProcess'"]];
  try { return execFileSync(tool, args, { encoding: "utf8", timeout: 30000 }); } catch (error) { return String(error); }
}

async function run(item, index) {
  const source = path.join(dir, item.file);
  const work = path.join(dir, `đã cài ${index}.xlsx`);
  fs.copyFileSync(source, work);
  const data = path.join(dir, `data-${index}`);
  fs.mkdirSync(path.join(data, "home"), { recursive: true });
  const port = await findFreePort();
  const base = buildCdpEnvironment({ debugPort: port, localAppData: data });
  base.VNO_STARTUP_TRACE_FILE = path.join(data, "trace.jsonl");
  delete base.VNO_OOXML_ENGINE;
  delete base.VNO_OOXML_ENGINE_OPEN;
  const leftovers = processes().trim();
  if (leftovers && !leftovers.startsWith("Error")) console.log(`(còn tiến trình của lượt trước)\n${leftovers}`);
  let output = "";
  const started = Date.now();
  const child = spawn(command, [...commandArgs, work], { env: { ...base, ...item.env }, stdio: ["ignore", "pipe", "pipe"] });
  for (const stream of [child.stdout, child.stderr]) stream.on("data", text => { output = (output + text).slice(-6000); });
  child.on("error", error => { output += String(error); });
  let cdp;
  try {
    cdp = await connectToPort(port, { timeoutMilliseconds: 45000 });
    // Đủ dữ liệu và hết chế độ xem nhanh (chỉ đọc) thì người dùng mới sửa được.
    await cdp.waitFor(`(() => { const a = window.__vnoAppInstance?.adapter;
      return Boolean(a?.sourceFilePath && a.grid?.cellsData?.get("B2") && !window.__vnoSheetQuickViewController?.active); })()`, { timeoutMilliseconds: 90000 });
    const openMs = Date.now() - started;
    const result = await cdp.evaluate(`(async () => {
      const adapter = window.__vnoAppInstance.adapter;
      const openedByEngine = Boolean(adapter._openedThroughEngine);
      const api = window.pywebview.api, real = api.save_document_in_place;
      let slow = 0;
      api.save_document_in_place = (...args) => { slow++; return real(...args); };
      adapter.grid.setCellValue("B", 2, "1000");
      const from = performance.now();
      const saved = await adapter.save();
      return { openedByEngine, saved, savedByEngine: saved && slow === 0, reason: adapter._engineSaveReason || "", ms: Math.round(performance.now() - from) };
    })()`, { timeoutMilliseconds: 120000 });
    const problems = [];
    if (!result.saved) problems.push("lưu không thành");
    if (result.openedByEngine !== item.open) problems.push(`mở bằng ${result.openedByEngine ? "engine" : "LibreOffice"}, chờ ngược lại`);
    if (result.savedByEngine !== item.save) problems.push(`lưu bằng ${result.savedByEngine ? "engine" : "LibreOffice"} (${result.reason}), chờ ngược lại`);
    const code = "import sys,openpyxl;w=openpyxl.load_workbook(sys.argv[1],data_only=True);s=w['Dữ liệu'];print(s['B2'].value,s['F1'].value,w['Tổng hợp']['A1'].value,len(s._charts))";
    const env = { ...process.env, PYTHONUTF8: "1" };
    const read = file => execFileSync(process.env.PYTHON || "python3", ["-c", code, file], { encoding: "utf8", env }).trim();
    const charts = read(source).split(" ")[3];
    const wanted = `1000 ${item.sum} ${item.sum + 1} ${charts}`;
    if (read(work) !== wanted) problems.push(`tệp đã lưu có "${read(work)}", chờ "${wanted}"`);
    console.log(`${problems.length ? "FAIL" : "PASS"}  ${item.name} [mở ${openMs} ms kể cả khởi động, lưu ${result.ms} ms]`);
    for (const problem of problems) console.log("      ", problem);
    const marks = fs.existsSync(base.VNO_STARTUP_TRACE_FILE) ? fs.readFileSync(base.VNO_STARTUP_TRACE_FILE, "utf8").trim().split("\n").map(line => JSON.parse(line)) : [];
    console.log("       mốc (ms):", marks.map(mark => `${mark.stage} ${Math.round(mark.elapsed_ms)}`).join(", "));
    return !problems.length;
  } catch (error) {
    console.log(`--- lúc hỏng, sau ${Date.now() - started} ms\n${processes()}`);
    if (fs.existsSync(base.VNO_STARTUP_TRACE_FILE)) console.log(fs.readFileSync(base.VNO_STARTUP_TRACE_FILE, "utf8"));
    const screen = await cdp?.evaluate("document.body.innerText.slice(-150)").catch(() => "");
    console.log(`FAIL  ${item.name}: ${error.message}\n${screen || ""}\n${output}`);
    return false;
  } finally {
    await cdp?.evaluate("window.pywebview?.api?.close_current_window?.()", { timeoutMilliseconds: 5000 }).catch(() => {});
    await cdp?.close();
    // Chờ ứng dụng tự thoát: bản sau dùng chung khóa một-phiên và LibreOffice.
    for (let i = 0; i < 40 && await fetch(`http://127.0.0.1:${port}/json/version`).then(() => true, () => false); i++) await sleep(500);
    child.kill();
  }
}

let passed = 0;
// E2E_CASES=0,2: chỉ chạy vài bài khi dò lỗi.
const chosen = (process.env.E2E_CASES || cases.map((_, index) => index).join()).split(",").map(Number);
for (const index of chosen) if (await run(cases[index], index)) passed++;
console.log(`${passed}/${chosen.length} đạt`);
process.exit(passed === chosen.length ? 0 : 1);
