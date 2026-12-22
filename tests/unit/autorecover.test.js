import { AutoRecoverManager } from "../../platform/autorecover/auto-recover.js";
import { handleRecoveryDialogKeydown } from "../../platform/autorecover/recovery-dialog.js";
import { SheetGridController } from "../../apps/sheet/sheet-grid.js";
import { SlidesCanvasController } from "../../apps/slides/slides-canvas.js";

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

class FakeTimers {
  constructor() { this.nextId = 1; this.intervals = new Map(); this.cleared = []; }
  setInterval(callback, delay) {
    const id = this.nextId++;
    this.intervals.set(id, { callback, delay });
    return id;
  }
  clearInterval(id) { this.cleared.push(id); this.intervals.delete(id); }
  setTimeout(callback, delay) { return this.setInterval(callback, delay); }
  clearTimeout(id) { this.clearInterval(id); }
}

function createBridge() {
  const persisted = new Map();
  const deletedDocs = [];
  const deletedSnapshots = [];
  const attempts = [];
  let settings = { enabled: true, interval_minutes: 2 };
  let readResult = null;
  return {
    persisted, deletedDocs, deletedSnapshots, attempts,
    async getAutoRecoverSettings() { return settings; },
    async setAutoRecoverSettings(value) { settings = { ...value }; return settings; },
    async listAutoRecoverSnapshots() { return []; },
    async writeAutoRecoverSnapshot(value) {
      attempts.push(value);
      const previous = persisted.get(value.docId);
      if (previous === value.content) return { status: "ok", written: false, snapshot_id: `session/${value.docId}` };
      persisted.set(value.docId, value.content);
      return { status: "ok", written: true, snapshot_id: `session/${value.docId}` };
    },
    async deleteAutoRecoverDocument(docId) { deletedDocs.push(docId); persisted.delete(docId); return true; },
    async deleteAutoRecoverSnapshot(id) { deletedSnapshots.push(id); return true; },
    async readAutoRecoverSnapshot() { return readResult; },
    setReadResult(value) { readResult = value; }
  };
}

async function settle() {
  await new Promise((resolve) => setTimeout(resolve, 0));
}

export async function runAutoRecoverTests() {
  const results = [];
  const test = async (name, fn) => {
    try { await fn(); results.push({ name, pass: true }); }
    catch (error) { results.push({ name, pass: false, error: error.message }); }
  };

  await test("Dirty tracking: Sheet history edits and Slides document changes notify the shared adapter state", () => {
    let sheetChanges = 0;
    const container = {
      setAttribute() {}, style: {}, addEventListener() {}, querySelector() { return null; },
      querySelectorAll() { return []; }, classList: { add() {}, remove() {}, toggle() {} }
    };
    const grid = new SheetGridController(container, { onDocumentChange: () => { sheetChanges++; } });
    grid.setCellValue("A", 1, "changed");
    assert(sheetChanges === 1, "Sheet cell edit must mark the workbook dirty.");
    grid.undo();
    assert(sheetChanges === 2, "Sheet undo must mark the workbook dirty after reverting.");

    let slidesDirty = false;
    const slides = new SlidesCanvasController(null, { onDocumentChange: () => { slidesDirty = true; } });
    slides._syncUndoRedoState();
    assert(slidesDirty, "Slides document changes must reach the shared dirty flag.");
  });

  await test("AutoRecover: dirty flag gates serialization and default timer is two minutes", async () => {
    const timers = new FakeTimers();
    const idleQueue = [];
    const bridge = createBridge();
    const manager = new AutoRecoverManager({ bridge, timers, idleScheduler: (callback) => { idleQueue.push(callback); return () => {}; }, documentRef: null });
    const adapter = { isDirty: false, async save() { return true; } };
    let content = "<html>first</html>";
    let serializeCount = 0;
    await manager.register({ appKind: "writer", adapter, shell: { documentName: "Draft.docx" }, serialize: () => { serializeCount++; return content; }, restore: () => true });

    const timer = [...timers.intervals.values()][0];
    assert(timer?.delay === 120000, "Mặc định phải chạy mỗi 2 phút.");
    assert(manager.tick() === false && serializeCount === 0, "Tài liệu sạch không được tuần tự hóa.");
    adapter.isDirty = true;
    assert(manager.tick() === true && serializeCount === 0, "Tài liệu bẩn phải chờ lượt xử lý rảnh.");
    idleQueue.shift()();
    await settle();
    assert(serializeCount === 1 && bridge.persisted.size === 1, "Bản đầu phải được ghi sau lượt idle.");
    assert(bridge.attempts[0].format === "html", "Writer phải dùng định dạng HTML hiện có.");

    manager.tick();
    idleQueue.shift()();
    await settle();
    assert(bridge.attempts.length === 2 && bridge.persisted.size === 1, "Nội dung giống bản gần nhất không được ghi lại.");
    content = "<html>second</html>";
    manager.tick();
    idleQueue.shift()();
    await settle();
    assert(bridge.persisted.get(manager.context.docId) === content, "Thay đổi mới phải cập nhật bản khôi phục.");
  });

  await test("AutoRecover: đang gõ thì HOÃN chụp, không cướp luồng giao diện", async () => {
    const timers = new FakeTimers();
    const idleQueue = [];
    const bridge = createBridge();
    const manager = new AutoRecoverManager({
      bridge, timers, documentRef: null,
      idleScheduler: (callback) => { idleQueue.push(callback); return () => {}; }
    });
    const adapter = { isDirty: true, async save() { return true; } };
    let serializeCount = 0;
    await manager.register({ appKind: "sheet", adapter, shell: {}, serialize: () => { serializeCount++; return "<fods/>"; }, restore: () => true });

    manager._ghiNhanGo();                 // người dùng vừa gõ
    assert(manager.tick() === true, "vẫn nhận nhịp");
    idleQueue.shift()();                  // lượt rảnh thứ nhất
    await settle();
    assert(serializeCount === 0, "đang gõ thì CHƯA được tuần tự hóa");
    assert(idleQueue.length === 1, "phải hẹn lại một lượt rảnh nữa");

    manager._lanGoCuoi = 0;               // người dùng ngừng gõ
    idleQueue.shift()();
    await settle();
    assert(serializeCount === 1, "ngừng gõ thì mới chụp");

    // Khoảng ngơi bắt buộc phải TỈ LỆ với chi phí chụp: chụp càng lâu, càng phải đợi
    // người dùng rời tay, nếu không cú đứng rơi ngay giữa lúc họ đang làm.
    manager._chiPhiChupMs = 0;
    assert(manager._canNgoiBaoLau() === 10000, "lần đầu chưa biết chi phí thì chờ 10 giây");
    manager._chiPhiChupMs = 400;
    assert(manager._canNgoiBaoLau() === 2500, "tài liệu nhẹ chỉ cần ngơi 2,5 giây");
    manager._chiPhiChupMs = 13000;
    assert(manager._canNgoiBaoLau() === 6500, "chụp 13 giây thì đợi 6,5 giây");
    manager._chiPhiChupMs = 120000;
    assert(manager._canNgoiBaoLau() === 30000, "có trần 30 giây, không đợi vô hạn");
  });

  await test("AutoRecover: sổ quá lớn thì TẮT chụp và nói rõ, không treo app", async () => {
    const timers = new FakeTimers();
    const idleQueue = [];
    const bridge = createBridge();
    const manager = new AutoRecoverManager({
      bridge, timers, documentRef: null,
      idleScheduler: (callback) => { idleQueue.push(callback); return () => {}; }
    });
    const adapter = { isDirty: true, async save() { return true; } };
    let serializeCount = 0;
    const trangThai = [];
    await manager.register({
      appKind: "sheet", adapter, shell: {},
      serialize: () => { serializeCount++; return "<fods/>"; },
      estimateCells: () => 1650000,          // đúng cỡ lan14
      restore: () => true
    });
    manager._setHelpStatus = (text) => trangThai.push(text);

    manager.tick();
    idleQueue.shift()();
    await settle();
    assert(serializeCount === 0, "sổ quá lớn thì KHÔNG được tuần tự hóa");
    assert(trangThai.some(t => /tạm tắt/i.test(t)), `phải báo cho người dùng, nhận ${JSON.stringify(trangThai)}`);
    assert(timers.intervals.size === 0, "phải dừng hẳn đồng hồ cho tệp này");

    // Sổ vừa phải thì vẫn chụp như thường.
    const manager2 = new AutoRecoverManager({
      bridge, timers, documentRef: null,
      idleScheduler: (callback) => { idleQueue.push(callback); return () => {}; }
    });
    let dem2 = 0;
    await manager2.register({
      appKind: "sheet", adapter: { isDirty: true, async save() { return true; } }, shell: {},
      serialize: () => { dem2++; return "<fods/>"; },
      estimateCells: () => 50000,
      restore: () => true
    });
    manager2.tick();
    idleQueue.shift()();
    await settle();
    assert(dem2 === 1, "sổ vừa phải vẫn được chụp bình thường");
  });

  await test("AutoRecover: tài liệu nặng thì GIÃN nhịp thay vì cứ 2 phút lại treo", async () => {
    const timers = new FakeTimers();
    const idleQueue = [];
    const bridge = createBridge();
    const manager = new AutoRecoverManager({
      bridge, timers, documentRef: null,
      idleScheduler: (callback) => { idleQueue.push(callback); return () => {}; }
    });
    const adapter = { isDirty: true, async save() { return true; } };
    // Giả lập tuần tự hóa tốn 4 giây — đúng kiểu sổ hàng triệu ô.
    await manager.register({
      appKind: "sheet", adapter, shell: {},
      serialize: () => { manager._chiPhiChupMs = 4000; return "<fods/>"; },
      restore: () => true
    });
    assert([...timers.intervals.values()][0].delay === 120000, "ban đầu vẫn 2 phút");

    manager.tick();
    idleQueue.shift()();
    await settle();
    // 4 giây × 30 = 120 giây... lấy mốc cao hơn để chắc chắn: đặt 10 giây.
    manager._chiPhiChupMs = 10000;
    manager._configureTimer();
    const nhip = [...timers.intervals.values()].pop().delay;
    assert(nhip === 300000, `nhịp phải giãn thành 5 phút cho lần chụp 10 giây, nhận ${nhip}`);
    assert(manager._nhipThucTe() >= manager.settings.interval_minutes * 60 * 1000,
      "không bao giờ ngắn hơn nhịp người dùng đặt");
  });

  await test("AutoRecover: settings stop/restart timer and clamp interval", async () => {
    const timers = new FakeTimers();
    const bridge = createBridge();
    const manager = new AutoRecoverManager({ bridge, timers, idleScheduler: () => () => {}, documentRef: null });
    await manager.register({ appKind: "sheet", adapter: { isDirty: false }, shell: {}, serialize: () => "<fods/>", restore: () => true });
    await manager.setSettings({ enabled: false, interval_minutes: 12 });
    assert(timers.intervals.size === 0, "Tắt phải dừng timer.");
    await manager.setSettings({ enabled: true, interval_minutes: 999 });
    const timer = [...timers.intervals.values()][0];
    assert(timer?.delay === 3600000, "Khoảng thời gian phải được giới hạn tối đa 60 phút.");
  });

  await test("Recovery dialog: Tab/Shift+Tab giữ tiêu điểm và Escape đóng hộp thoại", () => {
    let prevented = 0;
    const first = { focus() { this.focused = true; } };
    const last = { focus() { this.focused = true; } };
    const shiftTab = { key: "Tab", shiftKey: true, target: first, preventDefault() { prevented++; } };
    assert(handleRecoveryDialogKeydown(shiftTab, [first, last]) === "focus", "Shift+Tab phải giữ trong hộp thoại.");
    assert(last.focused && prevented === 1, "Shift+Tab ở nút đầu phải chuyển tới nút cuối.");
    const tab = { key: "Tab", shiftKey: false, target: last, preventDefault() { prevented++; } };
    handleRecoveryDialogKeydown(tab, [first, last]);
    assert(first.focused && prevented === 2, "Tab ở nút cuối phải quay về nút đầu.");
    let escapePrevented = false;
    const escape = { key: "Escape", preventDefault() { escapePrevented = true; } };
    assert(handleRecoveryDialogKeydown(escape, [first, last]) === "close" && escapePrevented, "Escape phải yêu cầu đóng hộp thoại.");
  });

  await test("Recovery dialog: corrupt snapshot shows an error and keeps the listed file", async () => {
    const bridge = createBridge();
    const manager = new AutoRecoverManager({ bridge, timers: new FakeTimers(), idleScheduler: () => () => {}, documentRef: null });
    const adapter = { isDirty: false };
    await manager.register({ appKind: "slides", adapter, shell: {}, serialize: () => "", restore: () => true });
    manager.leftovers = [{ snapshot_id: "old/doc", app_kind: "slides", title: "Broken.pptx" }];
    bridge.setReadResult({ status: "error", message: "Bản khôi phục bị hỏng. Tệp vẫn được giữ nguyên." });

    const result = await manager.recoverSnapshot("old/doc");
    assert(!result.ok && result.error.includes("vẫn được giữ"), "Lỗi phải giải thích rõ tệp vẫn còn.");
    assert(manager.leftovers.length === 1 && bridge.deletedSnapshots.length === 0, "Không được xóa tệp bị lỗi khi mở thất bại.");
  });

  await test("Recovery copy is dirty, unsaved, and saved through Save As before old snapshot removal", async () => {
    const bridge = createBridge();
    const manager = new AutoRecoverManager({ bridge, timers: new FakeTimers(), idleScheduler: () => () => {}, documentRef: null });
    let savedWithSourcePath = "unset";
    const adapter = {
      isDirty: false,
      _sourcePath: "C:\\Original\\draft.docx",
      async saveAs() { savedWithSourcePath = this._sourcePath; this.isDirty = false; return true; }
    };
    await manager.register({ appKind: "writer", adapter, shell: { documentName: "draft.docx" }, serialize: () => "<html/>", restore: (content, manifest) => {
      adapter._sourcePath = null;
      adapter.isDirty = true;
      adapter.recoveredTitle = `${manifest.title} (đã khôi phục)`;
      return true;
    } });
    manager.leftovers = [{ snapshot_id: "old-session/old-doc", app_kind: "writer", title: "draft.docx" }];
    bridge.setReadResult({ status: "ok", content: "<html/>", manifest: { title: "draft.docx" } });

    const opened = await manager.recoverSnapshot("old-session/old-doc");
    assert(opened.ok && adapter.isDirty && adapter._sourcePath === null, "Bản phục hồi phải là tài liệu bẩn không có đường dẫn gốc.");
    assert(adapter.recoveredTitle.includes("đã khôi phục"), "Tên bản phục hồi phải có nhãn.");
    await adapter.saveAs();
    assert(savedWithSourcePath === null, "Lưu bản phục hồi phải đi qua Save As.");
    assert(bridge.deletedSnapshots.includes("old-session/old-doc"), "Lưu thành công phải xóa bản cũ.");
  });

  await test("AutoRecover: hộp Khôi phục chỉ liệt kê bản của ĐÚNG ứng dụng đang mở", async () => {
    const bridge = createBridge();
    const manager = new AutoRecoverManager({ bridge, timers: new FakeTimers(), idleScheduler: () => () => {}, documentRef: null });
    await manager.register({ appKind: "sheet", adapter: { isDirty: false }, shell: {}, serialize: () => "<fods/>", restore: () => true });
    manager.leftovers = [
      { snapshot_id: "s/1", app_kind: "writer", title: "Doc chưa lưu.docx" },
      { snapshot_id: "s/2", app_kind: "sheet", title: "Sheet chưa lưu.xlsx" },
      { snapshot_id: "s/3", app_kind: "slides", title: "Slide chưa lưu.pptx" },
      { snapshot_id: "s/4", app_kind: "sheet", title: "Sheet khác.xlsx" }
    ];
    const forApp = manager._leftoversForCurrentApp();
    assert(forApp.length === 2 && forApp.every((it) => it.app_kind === "sheet"),
      `Sheet chỉ được thấy bản của Sheet, nhận ${JSON.stringify(forApp.map((it) => it.app_kind))}`);
    // Không có bản nào của app hiện tại thì không mở hộp thoại (tránh mời khôi phục nhầm app).
    manager.leftovers = [{ snapshot_id: "s/1", app_kind: "writer", title: "Doc chưa lưu.docx" }];
    assert((await manager.showStartupRecovery()) === false, "Chỉ còn bản app khác thì KHÔNG hiện hộp Khôi phục.");
  });

  return results;
}
