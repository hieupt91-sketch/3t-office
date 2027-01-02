/** Mở giao diện thật trong Chromium, nối với scripts/ooxml-e2e/app_bridge.py. Chỉ dùng cho kiểm thử. */
import { spawn } from "node:child_process";
import { createRequire } from "node:module";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../..");

export async function startApp({ app = "sheet", port = 20000 + Math.floor(Math.random() * 20000), env = {}, log = false } = {}) {
  const child = spawn(process.env.PYTHON || "python3", [path.join(root, "scripts/ooxml-e2e/app_bridge.py"), "--app", app, "--port", String(port)], {
    cwd: root, env: { ...process.env, ...env }, stdio: ["ignore", "pipe", "pipe"],
  });
  let errorText = "";
  child.stderr.on("data", data => { errorText = (errorText + data).slice(-12000); if (log) process.stderr.write(data); });
  await new Promise((resolve, reject) => {
    // Phải hủy khi đã sẵn sàng, nếu không cầu nối bị tắt ở giây 120 giữa lúc đang thử.
    const giveUp = setTimeout(() => { child.kill(); reject(new Error(`app_bridge chưa sẵn sàng sau 120 giây. ${errorText}`)); }, 120000);
    child.stdout.on("data", data => { if (String(data).includes("READY")) { clearTimeout(giveUp); resolve(); } });
    child.on("exit", code => { clearTimeout(giveUp); reject(new Error(`app_bridge thoát với mã ${code}. ${errorText}`)); });
  });
  let stopping = false;
  child.on("exit", (code, signal) => { if (!stopping) console.log(`[cầu nối] thoát giữa chừng, mã ${code}, tín hiệu ${signal}\n${errorText}`); });
  const progress = text => { if (process.env.CI) console.log(`[khởi động] ${text}`); };
  progress("cầu nối sẵn sàng");
  const { chromium } = createRequire(import.meta.url)("playwright");
  const browser = await chromium.launch();
  progress("Chromium đã chạy");
  const page = await browser.newPage({ viewport: { width: 1366, height: 820 } });
  const errors = [];
  page.on("crash", () => errors.push("trang hết bộ nhớ hoặc bị sập"));
  page.on("pageerror", error => errors.push(String(error)));
  page.on("console", message => { if (log) console.log("[trang]", message.text().slice(0, 300)); });
  await page.addInitScript(() => {
    const call = async (name, args) => {
      const response = await fetch(`/__api/${name}`, { method: "POST", body: JSON.stringify(args) });
      const body = await response.json();
      if (body.missing) throw new Error(`API không có: ${name}`);
      if (body.error) throw new Error(body.error);
      return body.result;
    };
    window.__apiCalls = [];
    window.pywebview = { api: new Proxy({}, {
      get: (_target, name) => (typeof name !== "string" || name === "then") ? undefined
        : (...args) => { window.__apiCalls.push(name); return call(name, args); },
    }) };
  });
  // Cầu nối hỏi engine_status() sau khi có pywebview; mở tệp trước lúc đó chỉ ra hộp báo lỗi.
  const connected = page.waitForEvent("console", { predicate: message => message.text().includes("Đã kết nối Python Desktop Bridge"), timeout: 30000 });
  await page.goto(`http://127.0.0.1:${port}/?app=${app}&singleApp=1&numberDecimal=,&numberThousands=.`);
  await page.waitForFunction(() => window.__vnoAppInstance?.adapter);
  await page.evaluate(() => window.dispatchEvent(new Event("pywebviewready")));
  await connected;
  progress("giao diện đã nối");
  // Lưu/mở lỗi thì ứng dụng hiện hộp thoại chờ bấm: không có hạn giờ thì bài kiểm treo câm thay vì báo lỗi.
  const evaluate = page.evaluate.bind(page);
  page.evaluate = (...args) => withTimeout({ page: { evaluate } }, evaluate(...args), Number(process.env.E2E_TIMEOUT_MS) || 90000, "chạy lệnh trong ứng dụng", () => errorText);
  return {
    page, errors,
    queueDialog: (...answers) => page.evaluate(list => fetch("/__api/__queue_dialog", { method: "POST", body: JSON.stringify(list) }).then(() => true), answers),
    details: () => errorText,
    // Trình duyệt có lúc không chịu đóng khi trang đang kẹt; không được để bài kiểm treo theo.
    stop: async () => {
      stopping = true;
      await Promise.race([browser.close().catch(() => {}), new Promise(resolve => setTimeout(resolve, 15000))]);
      child.kill();
    },
  };
}

/** Mở một tệp qua đúng lệnh Mở của ứng dụng rồi chờ nạp xong. */
export async function openFile(session, file, timeoutMs = 60000) {
  await session.queueDialog([file]);
  const opening = session.page.evaluate(async () => {
    const adapter = window.__vnoAppInstance.adapter;
    const started = performance.now();
    const ok = await adapter.open();
    await adapter._backgroundSheetOpen;
    return { ok, ms: Math.round(performance.now() - started), engine: Boolean(adapter._openedThroughEngine), path: adapter.sourceFilePath };
  });
  return await withTimeout(session, opening, timeoutMs, `mở ${path.basename(file)}`, session.details);
}

/** Hộp thoại chờ bấm sẽ treo mãi; báo ra chữ đang hiện thay vì treo theo. */
export async function withTimeout(session, work, timeoutMs, label, details = () => "") {
  let timer;
  const late = new Promise((_resolve, reject) => {
    timer = setTimeout(async () => {
      const text = await Promise.race([
        session.page.evaluate(() => document.body.innerText.slice(-300)).catch(() => ""),
        new Promise(resolve => setTimeout(() => resolve("(trang không trả lời)"), 5000)),
      ]);
      reject(new Error(`Quá ${timeoutMs} ms khi ${label}. Trên màn hình: ${text} ${details()}`));
    }, timeoutMs);
  });
  try { return await Promise.race([work, late]); } finally { clearTimeout(timer); }
}
