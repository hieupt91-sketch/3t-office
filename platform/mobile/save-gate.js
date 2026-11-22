/**
 * Cổng lưu của vỏ di động (quyết định chủ INBOX-MAC #16): tệp đã sửa chỉ được ghi khi CẢ Q77B lẫn M2b đạt
 * và loại sửa nằm trong danh sách đã qua Q77B (`clearedEditKinds`). Cấu hình duy nhất: save-gate.json
 * (phía native Swift đọc CÙNG tệp và tự chặn ghi lần nữa).
 */

export const EDIT_KINDS = Object.freeze({
  writer: "docx.paragraphText",
  sheet: "xlsx.cellValue",
  slides: "pptx.shapeText"
});

export const VIEW_ONLY_TITLE = "Chế độ chỉ xem";

export function viewOnlyMessage(fileName = "") {
  const name = fileName ? `«${fileName}» ` : "Tài liệu ";
  return `${name}đang mở ở chế độ chỉ xem trên thiết bị di động. Bạn có thể xem và thử sửa trong phiên này, ` +
    "nhưng thay đổi CHƯA được ghi vào tệp: tính năng lưu trên iPhone/iPad chỉ được bật sau khi tệp lưu ra " +
    "được kiểm tra mở lại đúng trong các bộ ứng dụng văn phòng khác. Tệp gốc được giữ nguyên. " +
    "Xem Trợ giúp › «Chế độ chỉ xem trên di động».";
}

/**
 * @param {object} config nội dung save-gate.json
 * @param {string} editKind một giá trị trong EDIT_KINDS
 * @returns {{ allowed: boolean, reason: string }}
 */
export function evaluateSaveGate(config, editKind) {
  const gates = config?.gates || {};
  const pending = ["Q77B", "M2b"].filter((name) => gates[name]?.status !== "PASS");
  if (pending.length) return { allowed: false, reason: `Cổng chưa đạt: ${pending.join(", ")}` };
  const cleared = Array.isArray(config?.clearedEditKinds) ? config.clearedEditKinds : [];
  if (!cleared.includes(editKind)) return { allowed: false, reason: `Loại sửa chưa qua Q77B: ${editKind}` };
  return { allowed: true, reason: "" };
}
