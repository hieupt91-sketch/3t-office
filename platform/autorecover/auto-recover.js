import { globalUnoBridge } from "../../adapters/libreoffice/common/uno-bridge.js";
import { t } from "../i18n/i18n.js";
import { RecoveryDialog } from "./recovery-dialog.js";

const APP_NAMES = { writer: "Doc", sheet: "Sheet", slides: "Slide" };
const DEFAULT_SETTINGS = Object.freeze({ enabled: true, interval_minutes: 2 });
//: Trên ngưỡng này thì một lần chụp phục hồi khiến app đứng hàng phút (đo 19/11: 1,65
//: triệu ô → chuỗi 321 MB → treo quá 5 phút). 400 nghìn ô ứng với chuỗi cỡ 80 MB, vẫn
//: nặng nhưng còn trong tầm vài giây; trên mức đó thì thà tắt và báo người dùng.
const MAX_CELLS_FOR_SNAPSHOT = 400000;
const MIN_INTERVAL_MINUTES = 1;
const MAX_INTERVAL_MINUTES = 60;

function makeId() {
  if (globalThis.crypto?.randomUUID) return globalThis.crypto.randomUUID();
  return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g, (char) => {
    const random = Math.floor(Math.random() * 16);
    return (char === "x" ? random : (random & 3) | 8).toString(16);
  });
}

function normalizedSettings(settings = {}) {
  const minutes = Number.parseInt(settings.interval_minutes, 10);
  return {
    enabled: settings.enabled !== false,
    interval_minutes: Math.min(MAX_INTERVAL_MINUTES, Math.max(MIN_INTERVAL_MINUTES, Number.isFinite(minutes) ? minutes : DEFAULT_SETTINGS.interval_minutes))
  };
}

export class AutoRecoverManager {
  constructor({ bridge = globalUnoBridge, timers = globalThis, idleScheduler = null, documentRef = globalThis.document } = {}) {
    this.bridge = bridge;
    this.timers = timers;
    this.document = documentRef;
    this.idleScheduler = idleScheduler || ((callback) => {
      if (typeof globalThis.requestIdleCallback === "function") {
        const id = globalThis.requestIdleCallback(callback, { timeout: 2000 });
        return () => globalThis.cancelIdleCallback?.(id);
      }
      const id = this.timers.setTimeout(callback, 400);
      return () => this.timers.clearTimeout(id);
    });
    this.settings = { ...DEFAULT_SETTINGS };
    this.context = null;
    this.timerId = null;
    this.cancelIdle = null;
    this.snapshotInFlight = false;
    this.snapshotTask = null;
    this.settingsLoaded = false;
    this.leftoversLoaded = false;
    this.leftovers = [];
    this.dialog = null;
    this._settingsPanels = new WeakSet();
    this._wrappedAdapters = new WeakSet();
    // Chụp bản phục hồi phải TUẦN TỰ HÓA cả tài liệu, và việc đó chạy thẳng trên luồng
    // giao diện — app đứng im đúng bằng thời gian đó. Đo trên máy thật 19/11: bảng tính
    // 6,9 MB đứng 415 ms ở nhịp chụp đầu tiên sau khi sửa MỘT ô; sổ 1,65 triệu ô mất
    // 13 giây chỉ để dựng chuỗi. Hai biến dưới đây để (1) không chụp khi người dùng đang
    // gõ và (2) giãn nhịp ra khi tài liệu nặng, thay vì cứ 2 phút lại treo một lần.
    this._lanGoCuoi = 0;
    this._chiPhiChupMs = 0;
    this._nhipHienTaiMs = 0;
    this._daBaoCham = false;
  }

  /**
   * Cần người dùng ngừng gõ bao lâu thì mới được chụp.
   *
   * Tỉ lệ với chi phí chụp, vì chụp càng lâu thì cướp luồng càng lâu: tài liệu nhỏ chỉ cần
   * ngơi 2,5 giây, sổ hàng triệu ô (13 giây/lần chụp) phải đợi người dùng rời tay hẳn.
   * Lần đầu chưa biết chi phí thì chờ 10 giây — đủ để cú đứng đầu tiên không rơi vào giữa
   * lúc đang gõ.
   */
  _canNgoiBaoLau() {
    if (!this._chiPhiChupMs) return 10000;
    return Math.min(30000, Math.max(2500, Math.round(this._chiPhiChupMs / 2)));
  }

  /** Tài liệu vừa có gõ/sửa trong khoảng cần ngơi chưa? */
  _dangGo(ms = null) {
    if (!this._lanGoCuoi) return false;
    const bayGio = typeof performance !== "undefined" && performance.now ? performance.now() : Date.now();
    return bayGio - this._lanGoCuoi < (ms == null ? this._canNgoiBaoLau() : ms);
  }

  _ghiNhanGo() {
    this._lanGoCuoi = typeof performance !== "undefined" && performance.now ? performance.now() : Date.now();
  }

  /**
   * Tài liệu có quá lớn để chụp phục hồi không?
   *
   * Giãn nhịp theo chi phí chỉ cứu được khi đã chụp ĐƯỢC một lần. Với sổ hàng triệu ô thì
   * ngay lần đầu đã hỏng: đo trên máy thật 19/11 với tệp 33.642 hàng × 49 cột, sau khi sửa
   * MỘT ô, app ngừng đáp ứng tới mức chính lệnh đo qua CDP cũng hết giờ sau 5 phút — tuần
   * tự hóa ra chuỗi 321 MB rồi đẩy qua cầu nối. Không ai chấp nhận app treo 5 phút vì một
   * việc chạy ngầm, nên với tài liệu vượt ngưỡng thì TẮT HẲN chụp tự động và NÓI RÕ cho
   * người dùng biết để họ tự lưu — im lặng tắt còn tệ hơn.
   */
  _quaToDeChup(context) {
    if (this._chiPhiChupMs) return false;          // đã chụp được rồi thì không chặn nữa
    if (typeof context.estimateCells !== "function") return false;
    let soO = 0;
    try {
      soO = Number(context.estimateCells()) || 0;
    } catch {
      return false;
    }
    if (soO <= MAX_CELLS_FOR_SNAPSHOT) return false;
    if (!this._daTatVìQuaTo) {
      this._daTatVìQuaTo = true;
      this._stopTimer();
      this._setHelpStatus?.(
        `Tài liệu có khoảng ${Math.round(soO / 1000)} nghìn ô — quá lớn để tạo bản phục hồi tự động `
        + "mà không làm ứng dụng đứng hình. Tự động phục hồi đã tạm tắt cho tệp này; hãy nhấn Lưu khi cần."
      );
    }
    return true;
  }

  /** Lắng nghe gõ phím/nhập liệu một lần duy nhất, để biết lúc nào KHÔNG nên chụp. */
  _theoDoiGo() {
    if (this._daTheoDoiGo || !this.document?.addEventListener) return;
    this._daTheoDoiGo = true;
    const ghi = () => this._ghiNhanGo();
    this.document.addEventListener("keydown", ghi, true);
    this.document.addEventListener("input", ghi, true);
  }

  async register({ appKind, adapter, shell, helpPanel, serialize, restore, estimateCells = null, options = {} }) {
    if (!adapter || !APP_NAMES[appKind]) return false;
    if (this.context?.adapter !== adapter) this._stopTimer();
    this._chiPhiChupMs = 0;
    this._daBaoCham = false;
    this._daTatVìQuaTo = false;
    this.context = {
      appKind, adapter, shell, serialize, restore, estimateCells,
      docId: makeId(),
      identity: this._identity(adapter, shell),
      recoverySnapshotId: null,
      lastError: ""
    };
    this._wrapSave(adapter);
    this._theoDoiGo();
    if (!this.settingsLoaded) {
      try {
        this.settings = normalizedSettings(await this.bridge.getAutoRecoverSettings());
      } catch {
        this.settings = { ...DEFAULT_SETTINGS };
      }
      this.settingsLoaded = true;
    }
    await this._loadLeftovers();
    this.mountSettings(helpPanel);
    const { mountPerformanceOptions } = await import("../performance/performance-options.js");
    mountPerformanceOptions(helpPanel, { bridge: this.bridge, documentRef: this.document });
    this._configureTimer();
    if (options.recoverySnapshotId) this._setHelpStatus("Đang mở bản khôi phục đã chọn…");
    return true;
  }

  detach(adapter) {
    if (!this.context || this.context.adapter !== adapter) return;
    this._stopTimer();
    this.context = null;
  }

  _identity(adapter, shell) {
    const source = adapter._sourcePath || adapter.sourceFilePath || "";
    return `${source}\u0000${shell?.documentName || adapter.sourceFileName || adapter.sourceFilePath || ""}`;
  }

  _wrapSave(adapter) {
    if (this._wrappedAdapters.has(adapter)) return;
    this._wrappedAdapters.add(adapter);
    for (const methodName of ["save", "saveAs"]) {
      if (typeof adapter[methodName] !== "function") continue;
      const original = adapter[methodName].bind(adapter);
      adapter[methodName] = async (...args) => {
        const result = await original(...args);
        if (result === true) await this._clearSavedSnapshots(adapter);
        return result;
      };
    }
  }

  async _clearSavedSnapshots(adapter) {
    const context = this.context;
    if (!context || context.adapter !== adapter) return;
    this.cancelIdle?.();
    this.cancelIdle = null;
    if (this.snapshotTask) await this.snapshotTask;
    const ids = [context.recoverySnapshotId];
    try { await this.bridge.deleteAutoRecoverDocument(context.docId); } catch { /* Save already succeeded; stale snapshot is safer than failing Save. */ }
    for (const snapshotId of ids) {
      if (snapshotId) {
        try { await this.bridge.deleteAutoRecoverSnapshot(snapshotId); } catch { /* Save already succeeded. */ }
      }
    }
    context.recoverySnapshotId = null;
    context.docId = makeId();
    context.identity = this._identity(adapter, context.shell);
  }

  _configureTimer() {
    this._stopTimer();
    if (!this.context || !this.settings.enabled || this.bridge.desktopApi === null || typeof this.timers.setInterval !== "function") return;
    const interval = this._nhipThucTe();
    this._nhipHienTaiMs = interval;
    this.timerId = this.timers.setInterval(() => this.tick(), interval);
  }

  /**
   * Nhịp chụp thật sự: nhịp người dùng đặt, nhưng GIÃN RA nếu lần chụp trước quá tốn.
   *
   * Mỗi lần chụp là một lần app đứng im. Tài liệu càng to càng đứng lâu, nên giữ nguyên
   * 2 phút cho sổ 1,65 triệu ô nghĩa là cứ 2 phút treo 13 giây — không dùng được. Quy tắc:
   * thời gian đứng không vượt quá 1/30 thời gian làm việc, tức nhịp ≥ 30 lần chi phí chụp,
   * và không bao giờ vượt trần cài đặt (60 phút).
   */
  _nhipThucTe() {
    const nhipDat = this.settings.interval_minutes * 60 * 1000;
    if (this._chiPhiChupMs <= 1000) return nhipDat;
    const toiThieu = Math.min(MAX_INTERVAL_MINUTES * 60 * 1000, Math.round(this._chiPhiChupMs * 30));
    return Math.max(nhipDat, toiThieu);
  }

  _stopTimer() {
    if (this.timerId != null) this.timers.clearInterval?.(this.timerId);
    this.timerId = null;
    this.cancelIdle?.();
    this.cancelIdle = null;
  }

  tick() {
    const context = this.context;
    if (!context || !this.settings.enabled || this.snapshotInFlight || !context.adapter.isDirty) return false;
    if (context.identity !== this._identity(context.adapter, context.shell)) {
      context.docId = makeId();
      context.identity = this._identity(context.adapter, context.shell);
      context.recoverySnapshotId = null;
    }
    this.cancelIdle?.();
    this.cancelIdle = this.idleScheduler(() => {
      this.cancelIdle = null;
      // Người dùng vừa gõ xong trong 2,5 giây qua thì HOÃN: chụp lúc này là cướp luồng
      // giao diện ngay giữa lúc họ đang làm việc. Thà chụp trễ vài giây còn hơn làm app
      // đứng dưới tay người đang gõ.
      if (this._dangGo()) {
        this.cancelIdle = this.idleScheduler(() => {
          this.cancelIdle = null;
          this._chayChup(context);
        });
        return;
      }
      this._chayChup(context);
    });
    return true;
  }

  /** @private */
  _chayChup(context) {
    {
      const task = this._takeSnapshot(context);
      this.snapshotTask = task;
      void task.finally(() => {
        if (this.snapshotTask === task) this.snapshotTask = null;
      });
    }
  }

  async _takeSnapshot(context) {
    if (this.context !== context || this.snapshotInFlight || !context.adapter.isDirty || !this.settings.enabled) return false;
    if (this._quaToDeChup(context)) return false;
    this.snapshotInFlight = true;
    try {
      // Đo chi phí tuần tự hóa: đây CHÍNH LÀ thời gian app đứng im, nên nó quyết định
      // nhịp chụp lần sau (xem `_nhipThucTe`).
      const batDau = typeof performance !== "undefined" && performance.now ? performance.now() : Date.now();
      const content = context.serialize();
      const ketThuc = typeof performance !== "undefined" && performance.now ? performance.now() : Date.now();
      this._chiPhiChupMs = Math.max(this._chiPhiChupMs, Math.round(ketThuc - batDau));
      if (this._chiPhiChupMs > 1000 && this._nhipThucTe() !== this._nhipHienTaiMs) {
        this._configureTimer();
        if (!this._daBaoCham) {
          this._daBaoCham = true;
          this._setHelpStatus?.(
            `Tài liệu lớn: mỗi lần tạo bản phục hồi mất khoảng ${Math.round(this._chiPhiChupMs / 100) / 10} giây, `
            + `nên đã giãn nhịp tự động phục hồi thành ${Math.round(this._nhipThucTe() / 60000)} phút để app không bị đứng.`
          );
        }
      }
      if (typeof content !== "string" || !content.length) throw new Error("Bộ tuần tự hóa không trả về nội dung tài liệu.");
      const title = context.shell?.documentName || context.adapter.sourceFileName || "Tài liệu chưa đặt tên";
      const originalPath = context.adapter._sourcePath || context.adapter.sourceFilePath || "";
      const result = await this.bridge.writeAutoRecoverSnapshot({
        docId: context.docId,
        appKind: context.appKind,
        content,
        originalPath,
        title,
        format: { writer: "html", sheet: "fods", slides: "fodp" }[context.appKind]
      });
      if (result?.status !== "ok") throw new Error(result?.message || "Không thể lưu bản khôi phục.");
      if (result.written && context.recoverySnapshotId && context.recoverySnapshotId !== result.snapshot_id) {
        try { await this.bridge.deleteAutoRecoverSnapshot(context.recoverySnapshotId); } catch { /* Retain the previous recovery point if cleanup fails. */ }
      }
      context.recoverySnapshotId = result.snapshot_id || context.recoverySnapshotId;
      context.lastError = "";
      this._setHelpStatus(result.written ? "Đã lưu bản khôi phục trên thiết bị này." : "Tài liệu chưa thay đổi kể từ bản khôi phục gần nhất.");
      return true;
    } catch (error) {
      context.lastError = String(error?.message || error);
      context.shell?.setStatus?.(`AutoRecover: ${context.lastError}`);
      this._setHelpStatus(`Không thể lưu bản khôi phục: ${context.lastError}`);
      return false;
    } finally {
      this.snapshotInFlight = false;
    }
  }

  async setSettings(value) {
    const requested = normalizedSettings(value);
    try {
      const saved = await this.bridge.setAutoRecoverSettings(requested);
      if (saved?.status === "error") throw new Error(saved.message || "Không thể ghi cài đặt.");
      this.settings = normalizedSettings(saved);
      this._configureTimer();
      this._setHelpStatus(this.settings.enabled
        ? `AutoRecover đang bật — mỗi ${this.settings.interval_minutes} phút.`
        : "AutoRecover đang tắt. Bản đã lưu vẫn còn cho đến khi lưu tài liệu hoặc đóng ứng dụng bình thường.");
      this._syncSettingsControls();
      return this.settings;
    } catch (error) {
      this._setHelpStatus(`Không thể lưu cài đặt AutoRecover: ${error?.message || error}`);
      return null;
    }
  }

  mountSettings(helpPanel) {
    const root = helpPanel?.root;
    if (!root || this._settingsPanels.has(root) || !this.document?.createElement) return;
    const section = this.document.createElement("section");
    section.className = "vno-autorecover-settings";
    section.setAttribute("aria-labelledby", "vno-autorecover-settings-title");
    section.innerHTML = `
      <h3 id="vno-autorecover-settings-title">${t("autoRecover.settingsTitle")}</h3>
      <label class="vno-autorecover-toggle"><input type="checkbox" class="vno-autorecover-enabled"><span>${t("autoRecover.enabled")}</span></label>
      <label class="vno-autorecover-interval-label" for="vno-autorecover-interval">${t("autoRecover.saveEvery")}</label>
      <div class="vno-autorecover-interval-row"><input type="number" id="vno-autorecover-interval" class="vno-autorecover-interval" min="1" max="60" step="1"><span>${t("autoRecover.minuteRange")}</span></div>
      <div class="vno-autorecover-actions"><button type="button" class="vno-btn vno-autorecover-show">${t("autoRecover.showSaved")}</button></div>
      <p class="vno-autorecover-status" role="status" aria-live="polite"></p>`;
    (root.querySelector(".vno-help-article") || root).appendChild(section);
    this._settingsPanels.add(root);
    const enabled = section.querySelector(".vno-autorecover-enabled");
    const interval = section.querySelector(".vno-autorecover-interval");
    enabled.checked = this.settings.enabled;
    interval.value = String(this.settings.interval_minutes);
    enabled.addEventListener("change", () => void this.setSettings({ enabled: enabled.checked, interval_minutes: interval.value }));
    interval.addEventListener("change", () => void this.setSettings({ enabled: enabled.checked, interval_minutes: interval.value }));
    section.querySelector(".vno-autorecover-show").addEventListener("click", () => void this.showRecoveryDialog());
    if (!this.bridge.desktopApi) {
      enabled.disabled = true;
      interval.disabled = true;
      this._setHelpStatus("Tự động khôi phục khả dụng trong ứng dụng 3T Office Desktop.");
    } else {
      this._setHelpStatus(this.settings.enabled ? `Đang bật — mỗi ${this.settings.interval_minutes} phút.` : "Đang tắt.");
    }
  }

  _syncSettingsControls() {
    this.document?.querySelectorAll?.(".vno-autorecover-settings").forEach((section) => {
      const enabled = section.querySelector(".vno-autorecover-enabled");
      const interval = section.querySelector(".vno-autorecover-interval");
      if (enabled) enabled.checked = this.settings.enabled;
      if (interval) interval.value = String(this.settings.interval_minutes);
    });
  }

  _setHelpStatus(message) {
    const section = this.document?.querySelector?.(".vno-autorecover-settings");
    const status = section?.querySelector?.(".vno-autorecover-status");
    if (status) status.textContent = message;
  }

  async _loadLeftovers() {
    if (this.leftoversLoaded) return this.leftovers;
    try {
      this.leftovers = await this.bridge.listAutoRecoverSnapshots() || [];
    } catch {
      this.leftovers = [];
    }
    this.leftoversLoaded = true;
    return this.leftovers;
  }

  /**
   * Bản khôi phục của ĐÚNG ứng dụng đang mở.
   *
   * Trên bản desktop mỗi ứng dụng (Doc/Sheet/Slide) là một cửa sổ/tiến trình riêng, không có
   * `onSwitchApp` để nhảy qua lại. Nếu hộp Khôi phục liệt kê cả bản của app khác thì bấm Khôi phục
   * sẽ kẹt ở nhánh "hãy mở đúng ứng dụng" — giống Word chỉ khôi phục tài liệu Word, Excel chỉ
   * khôi phục bảng tính. Vì vậy chỉ hiển thị bản trùng `appKind` hiện tại.
   */
  _leftoversForCurrentApp() {
    const appKind = this.context?.appKind;
    if (!appKind) return [];
    return this.leftovers.filter((item) => item.app_kind === appKind);
  }

  async showStartupRecovery() {
    await this._loadLeftovers();
    if (!this.context) return false;
    const items = this._leftoversForCurrentApp();
    if (!items.length) return false;
    this.dialog = new RecoveryDialog({
      items,
      onRecover: (id) => this.recoverSnapshot(id),
      onDelete: (id) => this.deleteSnapshot(id)
    });
    return this.dialog.mount();
  }

  async showRecoveryDialog() {
    await this._loadLeftovers();
    if (!this._leftoversForCurrentApp().length) {
      this._setHelpStatus("Không có bản khôi phục từ phiên trước.");
      return false;
    }
    return this.showStartupRecovery();
  }

  async deleteSnapshot(snapshotId) {
    const deleted = await this.bridge.deleteAutoRecoverSnapshot(snapshotId);
    if (!deleted) return { ok: false, error: "Không xóa được bản khôi phục. Tệp vẫn được giữ nguyên." };
    this.leftovers = this.leftovers.filter((item) => item.snapshot_id !== snapshotId);
    return { ok: true, deleted: true };
  }

  async recoverSnapshot(snapshotId) {
    const item = this.leftovers.find((candidate) => candidate.snapshot_id === snapshotId);
    if (!item) return { ok: false, error: "Không tìm thấy mục khôi phục. Tệp vẫn được giữ nguyên." };
    if (!this.context) return { ok: false, error: "Ứng dụng chưa sẵn sàng để khôi phục." };
    if (item.app_kind !== this.context.appKind) {
      const switchApp = this.context.shell?.onSwitchApp || globalThis.__vnoAppInstance?.shell?.onSwitchApp;
      if (typeof switchApp !== "function" || !APP_NAMES[item.app_kind]) {
        return { ok: false, error: "Hãy mở đúng ứng dụng để khôi phục tài liệu này. Bản khôi phục vẫn được giữ nguyên." };
      }
      const switched = await switchApp(item.app_kind, { templateId: "blank", recoverySnapshotId: snapshotId });
      if (!switched || !this.context || this.context.appKind !== item.app_kind) {
        return { ok: false, error: "Không thể chuyển sang ứng dụng phù hợp. Bản khôi phục vẫn được giữ nguyên." };
      }
    }
    const context = this.context;
    const loaded = await this.bridge.readAutoRecoverSnapshot(snapshotId);
    if (loaded?.status !== "ok") {
      return { ok: false, error: loaded?.message || "Bản khôi phục bị hỏng hoặc không tương thích. Tệp vẫn được giữ nguyên." };
    }
    try {
      const restored = await context.restore(loaded.content, loaded.manifest, item);
      if (restored === false) throw new Error("Không thể nạp nội dung vào tài liệu.");
      context.recoverySnapshotId = snapshotId;
      context.docId = makeId();
      context.identity = this._identity(context.adapter, context.shell);
      this._setHelpStatus("Đã mở bản khôi phục dưới dạng tài liệu chưa lưu. Dùng Tệp → Lưu hoặc Ctrl+S để chọn nơi lưu bản này.");
      return { ok: true };
    } catch (error) {
      return { ok: false, error: `Không thể mở bản khôi phục: ${error?.message || error}. Tệp vẫn được giữ nguyên.` };
    }
  }
}

export const autoRecoverManager = new AutoRecoverManager();
