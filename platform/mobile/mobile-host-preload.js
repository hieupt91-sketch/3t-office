/*
 * Preload của vỏ di động (classic script, chèn lúc documentStart bởi native). Đặt ngay một host tài liệu đồng bộ
 * để UnoBridge.init() thấy được dù module thật chưa tải xong; mỗi phương thức chuyển tiếp sang
 * mobile-document-host.js. Danh sách phương thức phải trùng khóa của createMobileDocumentHost()
 * (test tests/unit/mobile-document-host.test.js kiểm).
 */
(function () {
  "use strict";
  if (globalThis.__VNO_DOCUMENT_HOST__) return;
  var METHODS = [
    "engine_status", "open_document_dialog", "save_document_in_place", "save_document_dialog",
    "acknowledge_external_change", "export_pdf_dialog", "prepare_print_document", "print_document",
    "get_print_preview_page", "get_installed_printers", "get_print_engine_status", "cancel_print_document",
    "create_new_document_window", "open_file_in_new_window", "set_window_title", "close_current_window",
    "open_mail_merge_data_dialog", "open_writer_reference_document", "set_document_password",
    "read_clipboard_data", "write_clipboard_data", "report_frontend_error", "get_sheet_open_fallback",
    "get_latest_sheet_open_fallback", "release_sheet_open_fallback", "sheet_view_window",
    "sheet_xlsx_preview_window", "sheet_view_close", "get_autorecover_settings", "set_autorecover_settings",
    "list_autorecover_snapshots", "read_autorecover_snapshot", "write_autorecover_snapshot",
    "delete_autorecover_snapshot", "delete_autorecover_document", "get_performance_log_settings"
  ];
  var ready = null;
  function load() {
    if (!ready) {
      // User script không có URL gốc của trang: dựng URL tuyệt đối từ địa chỉ trang (vno://app/…).
      ready = import(new URL("platform/mobile/mobile-document-host.js", location.href).href).then(function (m) {
        return m.installMobileDocumentHost();
      });
    }
    return ready;
  }
  var stub = { isMobileDocumentHost: true, methods: METHODS.slice() };
  METHODS.forEach(function (name) {
    stub[name] = function () {
      var args = arguments;
      return load().then(function (host) { return host[name].apply(host, args); });
    };
  });
  globalThis.__VNO_DOCUMENT_HOST__ = stub;
  load().then(function (host) { globalThis.__VNO_DOCUMENT_HOST__ = stub; globalThis.__VNO_MOBILE_HOST_IMPL__ = host; })
    .catch(function (error) { document.documentElement.dataset.vnoError = "Không tải được host di động: " + (error && error.message || error); });
})();
