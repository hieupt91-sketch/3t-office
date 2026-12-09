/** Shared update notification and Help controls for Writer, Sheet, and Slides. */

import { showAlertDialog, showConfirmDialog } from "../ui-kit/dialogs.js";
import { t } from "../i18n/i18n.js";
import { globalCommandBus } from "../commands/command-bus.js";

let activeApp = null;
let eventBound = false;
let restartRequestBound = false;
const notifiedVersions = new WeakMap();
let bridgeRetryPending = false;
let interactiveCheckPromise = null;

const UPDATE_POLL_INTERVAL_MS = 150;
const UPDATE_POLL_TIMEOUT_MS = 120000;

function getBridge() {
  return typeof window !== "undefined" ? window.pywebview?.api : null;
}

function escapeHtml(value) {
  return String(value ?? "").replace(/[&<>"']/g, (character) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
  }[character]));
}

function updateHelpSection(app) {
  const panel = app?.helpPanel;
  const root = panel?.root;
  if (!root || !root.querySelector || !root.querySelector(".vno-help-body")) return null;
  let section = root.querySelector("[data-vno-update-section]");
  if (!section) {
    section = document.createElement("section");
    section.className = "vno-help-update-section";
    section.setAttribute("data-vno-update-section", "1");
    section.setAttribute("aria-label", "Cập nhật 3T Office");
    section.innerHTML = `
      <div class="vno-help-update-heading">Cập nhật 3T Office</div>
      <p data-vno-update-version>Đang đọc phiên bản…</p>
      <p data-vno-update-status role="status" aria-live="polite">Có thể kiểm tra bản cập nhật khi kết nối được nguồn nội bộ.</p>
      <button type="button" class="vno-btn" data-vno-update-check>${t("updater.checkButton", "Kiểm tra bản cập nhật")}</button>
    `;
    (root.querySelector(".vno-help-article") || root).appendChild(section);
    section.querySelector("[data-vno-update-check]").addEventListener("click", () => {
      void checkForUpdatesInteractive(activeApp);
    });
  }
  return section;
}

function setHelpState(state) {
  const section = updateHelpSection(activeApp);
  if (!section) return;
  const version = section.querySelector("[data-vno-update-version]");
  const status = section.querySelector("[data-vno-update-status]");
  const checkButton = section.querySelector("[data-vno-update-check]");
  if (version) version.textContent = `Phiên bản hiện tại: ${state.current_version || "không xác định"}`;
  if (!status) return;
  if (state.ready && state.available_version) {
    const count = Number(state.changed_files || 0);
    const bytes = Number(state.bytes_downloaded || 0);
    status.textContent = `Đã tải bản ${state.available_version}: ${count} tệp thay đổi, ${bytes.toLocaleString("vi-VN")} byte. Khởi động lại để áp dụng.`;
  } else if (state.status === "disabled") {
    status.textContent = "Nguồn cập nhật chưa được cấu hình trên máy này.";
  } else if (state.status === "checking") {
    status.textContent = "Đang kiểm tra bản cập nhật…";
  } else if (state.status === "up-to-date") {
    status.textContent = "3T Office đang ở phiên bản mới nhất của kênh này.";
  } else if (state.status === "unavailable") {
    status.textContent = "Chưa kiểm tra được nguồn cập nhật. 3T Office vẫn dùng bình thường.";
  } else if (state.status === "update-ready") {
    status.textContent = `Có bản cập nhật ${state.available_version}.`;
  } else {
    status.textContent = "Có thể kiểm tra bản cập nhật khi kết nối được nguồn nội bộ.";
  }
  if (checkButton) checkButton.disabled = state.status === "checking";
}

function showReleaseNotes(state) {
  const notes = String(state.release_notes || "").trim();
  const safeNotes = escapeHtml(notes).replace(/\r?\n/g, "<br>");
  return showAlertDialog({
    title: `Có gì mới trong 3T Office ${state.available_version || ""}`.trim(),
    message: safeNotes || "Bản cập nhật này không có ghi chú phát hành.",
    type: "info"
  });
}

export async function restartWithSaveCheck(app, api = getBridge()) {
  if (!api?.request_update_restart) return false;
  const result = await api.request_update_restart();
  if (result?.cancelled) return false;
  if (!result?.started) {
    await showAlertDialog({
      title: "Chưa thể khởi động lại để cập nhật",
      message: escapeHtml(result?.error || "3T Office chưa chuẩn bị xong bản cập nhật."),
      type: "warning"
    });
    return false;
  }
  return true;
}

function waitForUpdatePoll() {
  return new Promise((resolve) => setTimeout(resolve, UPDATE_POLL_INTERVAL_MS));
}

function isFinishedUpdateState(state) {
  return Boolean(state?.ready && state.available_version)
    || ["up-to-date", "disabled", "unavailable"].includes(state?.status);
}

async function showInteractiveUpdateResult(app, state, api) {
  if (state?.ready && state.available_version) {
    const shouldRestart = await showConfirmDialog({
      title: t("updater.updateAvailableTitle", "Đã có bản cập nhật"),
      message: t("updater.updateAvailableMessage", {
        version: escapeHtml(state.available_version)
      }),
      confirmText: t("updater.updateNow", "Cập nhật ngay"),
      cancelText: t("updater.postpone", "Tạm hoãn")
    });
    if (shouldRestart) return restartWithSaveCheck(app, api);
    return false;
  }

  if (state?.status === "up-to-date") {
    await showAlertDialog({
      title: t("updater.upToDateTitle", "Đã kiểm tra bản cập nhật"),
      message: t("updater.upToDateMessage", {
        version: escapeHtml(state.current_version || "không xác định")
      }),
      type: "info"
    });
    return false;
  }

  if (state?.status === "disabled") {
    await showAlertDialog({
      title: t("updater.sourceUnavailableTitle", "Chưa thể kiểm tra bản cập nhật"),
      message: t("updater.sourceNotConfigured", "Nguồn cập nhật chưa được cấu hình."),
      type: "warning"
    });
    return false;
  }

  const error = state?.error_message || t("updater.sourceUnavailable", "Không thể kết nối tới nguồn cập nhật đã cấu hình.");
  await showAlertDialog({
    title: t("updater.sourceUnavailableTitle", "Chưa thể kiểm tra bản cập nhật"),
    message: t("updater.checkFailedMessage", {
      error: escapeHtml(error)
    }),
    type: "warning"
  });
  return false;
}

/** Kiểm tra cập nhật theo yêu cầu người dùng, dùng nguyên bridge/updater hiện có. */
export async function checkForUpdatesInteractive(app = activeApp, api = getBridge()) {
  if (interactiveCheckPromise) return interactiveCheckPromise;

  interactiveCheckPromise = (async () => {
    if (!api?.check_for_updates || !api?.get_update_status) {
      await showAlertDialog({
        title: t("updater.sourceUnavailableTitle", "Chưa thể kiểm tra bản cập nhật"),
        message: t("updater.bridgeUnavailable", "Cầu nối cập nhật chưa sẵn sàng. Hãy thử lại sau."),
        type: "warning"
      });
      return false;
    }

    setHelpState({ current_version: "đang kiểm tra", status: "checking" });
    try {
      const request = await api.check_for_updates();
      let state = request?.state || {};
      const deadline = Date.now() + UPDATE_POLL_TIMEOUT_MS;

      while (!isFinishedUpdateState(state) && Date.now() < deadline) {
        await waitForUpdatePoll();
        state = await api.get_update_status();
        setHelpState(state || {});
        renderUpdateNotification(app, state, api);
      }

      if (!isFinishedUpdateState(state)) {
        await showAlertDialog({
          title: t("updater.sourceUnavailableTitle", "Chưa thể kiểm tra bản cập nhật"),
          message: t("updater.checkTimeout", "Kiểm tra bản cập nhật mất quá nhiều thời gian. Ứng dụng vẫn hoạt động bình thường."),
          type: "warning"
        });
        return false;
      }
      return showInteractiveUpdateResult(app, state, api);
    } catch (error) {
      await showAlertDialog({
        title: t("updater.sourceUnavailableTitle", "Chưa thể kiểm tra bản cập nhật"),
        message: t("updater.checkFailedMessage", {
          error: escapeHtml(error?.message || "lỗi không xác định")
        }),
        type: "warning"
      });
      return false;
    } finally {
      interactiveCheckPromise = null;
    }
  })();

  return interactiveCheckPromise;
}

function bindUpdaterCommand(app) {
  globalCommandBus.bindHandler("common.help.checkUpdate", () => checkForUpdatesInteractive(app));
}

async function handleRestartSaveRequest(event) {
  const requestId = event?.detail?.requestId;
  const bridge = getBridge();
  if (!requestId || !bridge?.confirm_update_restart) return;
  const adapter = activeApp?.adapter;
  let saved = true;
  if (adapter?.isDirty === true) {
    const shouldSave = await showConfirmDialog({
      title: "Lưu tài liệu trước khi khởi động lại?",
      message: "Tài liệu đang có thay đổi chưa lưu. Hãy lưu trước khi 3T Office đóng để áp dụng bản cập nhật.",
      confirmText: "Lưu tài liệu",
      cancelText: "Hủy khởi động lại"
    });
    if (!shouldSave) {
      saved = false;
    } else if (typeof adapter.save !== "function") {
      saved = false;
      await showAlertDialog({
        title: "Không thể lưu tài liệu",
        message: "Ứng dụng hiện tại chưa cung cấp thao tác lưu. Bản cập nhật chưa được áp dụng.",
        type: "error"
      });
    } else {
      try {
        const result = await adapter.save();
        saved = result === true && adapter.isDirty !== true;
        if (!saved) {
          await showAlertDialog({
            title: "Tài liệu chưa được lưu",
            message: "Hãy lưu xong tài liệu ở tất cả cửa sổ rồi thử khởi động lại để cập nhật.",
            type: "warning"
          });
        }
      } catch {
        saved = false;
        await showAlertDialog({
          title: "Không thể lưu tài liệu",
          message: "3T Office chưa áp dụng bản cập nhật. Hãy kiểm tra tài liệu rồi thử lại.",
          type: "error"
        });
      }
    }
  }
  try {
    await bridge.confirm_update_restart(requestId, saved);
  } catch {
    // The app remains open if a window cannot acknowledge its save decision.
  }
}

export function renderUpdateNotification(app, state, api = getBridge()) {
  if (!state?.ready || !state.available_version || !app?.shell?.showNotification) return null;
  if (notifiedVersions.get(app.shell) === state.available_version) return app.shell.activeNotificationBar || null;
  notifiedVersions.set(app.shell, state.available_version);
  const version = state.available_version;
  return app.shell.showNotification({
    type: "info",
    message: `Có bản cập nhật 3T Office ${version}. Khởi động lại để áp dụng.`,
    dismissible: true,
    actions: [
      {
        label: "Khởi động lại ngay",
        ariaLabel: `Lưu tài liệu và khởi động lại để cài 3T Office ${version}`,
        onClick: () => restartWithSaveCheck(app, api)
      },
      { label: "Để sau", ariaLabel: "Để cài bản cập nhật sau", onClick: () => app.shell.clearNotification() },
      { label: "Xem thay đổi", ariaLabel: `Xem ghi chú 3T Office ${version}`, onClick: () => showReleaseNotes(state) }
    ]
  });
}

function handleUpdateState(event) {
  const state = event?.detail || {};
  setHelpState(state);
  renderUpdateNotification(activeApp, state);
}

export async function connectUpdaterUi(app) {
  activeApp = app || null;
  bindUpdaterCommand(activeApp);
  if (typeof window === "undefined") return false;
  updateHelpSection(activeApp);
  if (!eventBound) {
    window.addEventListener("vno-office-update-state", handleUpdateState);
    eventBound = true;
  }
  if (!restartRequestBound) {
    window.addEventListener("vno-office-update-restart-request", handleRestartSaveRequest);
    restartRequestBound = true;
  }
  const bridge = getBridge();
  if (!bridge?.get_update_status) {
    setHelpState({ current_version: "không xác định", status: "unavailable" });
    if (!bridgeRetryPending) {
      bridgeRetryPending = true;
      window.addEventListener("pywebviewready", () => {
        bridgeRetryPending = false;
        connectUpdaterUi(activeApp);
      }, { once: true });
      // The bridge-ready event may have fired while app.init() was still awaiting startup.
      window.setTimeout?.(() => {
        if (getBridge()?.get_update_status) {
          bridgeRetryPending = false;
          connectUpdaterUi(activeApp);
        }
      }, 250);
    }
    return false;
  }
  try {
    const state = await bridge.get_update_status();
    if (bridge.confirm_update_health) {
      try {
        const health = await bridge.confirm_update_health();
        if (health?.pending && health.healthy !== true) console.warn("3T Office could not confirm the update startup health marker.");
      } catch (error) {
        console.warn("3T Office could not confirm the update startup health marker.", error);
      }
    }
    setHelpState(state || {});
    renderUpdateNotification(activeApp, state, bridge);
    if (bridge.consume_update_failure) {
      const failure = await bridge.consume_update_failure();
      if (failure?.message) {
        await showAlertDialog({
          title: "Cập nhật chưa hoàn tất",
          message: escapeHtml(failure.message),
          type: "warning"
        });
      }
    }
    if (bridge.start_update_checks) await bridge.start_update_checks();
    return true;
  } catch {
    setHelpState({ current_version: "đang chạy", status: "unavailable" });
    return false;
  }
}
