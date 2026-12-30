/**
 * Dời những thứ KHÔNG phải ô khi chèn hoặc xóa hàng, cột: vùng của bảng, bộ lọc, tên vùng, biểu đồ, nhóm hàng cột, tiêu đề in,
 * công thức trong định dạng có điều kiện, chỗ neo ảnh. Quy tắc dời lấy từ shiftFormulaRefs nên khớp với công thức trong ô.
 */
import { shiftFormulaRefs } from "./formula-ref-shift.js";

const OWN = "trang";
/** Hoán đổi cho một phép chèn (delta = 1) hoặc xóa (delta = -1) tại hàng/cột số `at` của một trang. */
export function createShift(axis, at, delta) {
  /** "A1:B2" → vùng mới, "" nếu cả vùng bị xóa. Nhận cả "1:2", "A:B" và nhiều vùng cách nhau dấu phẩy. */
  const text = ref => String(ref || "").split(",").map(part => {
    const shifted = shiftFormulaRefs(`=${part.trim()}`, { ownerSheet: OWN, targetSheet: OWN, axis, at, delta }).slice(1);
    return shifted.includes("#REF!") ? "" : shifted;
  }).filter(Boolean).join(",");
  /** Vùng { start: {c, r}, end: {c, r} } → vùng mới, null nếu cả vùng bị xóa. */
  const range = value => {
    if (!value?.start || !value?.end) return value;
    const [start, end] = text(`${value.start.c}${value.start.r}:${value.end.c}${value.end.r}`).split(":").map(cell);
    return start && end ? { ...structuredClone(value), start, end } : null;
  };
  const point = value => value?.c ? cell(text(`${value.c}${value.r}`)) : value;
  /** Đoạn hàng/cột theo số: [2, 5] → [2, 6]; null nếu bị xóa hết. */
  const span = (start, end) => {
    const shifted = shiftFormulaRefs(`=${start}:${end}`, { ownerSheet: OWN, targetSheet: OWN, axis: "row", at, delta }).slice(1);
    return shifted.includes("#REF!") ? null : shifted.split(":").map(Number);
  };
  return { axis, at, delta, text, range, point, span };
}

function cell(label) {
  const match = /^([A-Z]+)(\d+)$/.exec(label || "");
  return match ? { c: match[1], r: Number(match[2]) } : null;
}

const decode = text => text.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&amp;/g, "&");
const encode = text => text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");

/**
 * Một quy tắc định dạng có điều kiện sau khi dời; null nếu vùng áp dụng bị xóa hết.
 * Phần gốc của tệp (native*) phải dời cùng, nếu không phép lưu ghi lại công thức và vùng cũ.
 */
export function shiftConditionalRule(rule, shift, sheet) {
  const range = shift.range(rule.range);
  if (!range) return null;
  const formula = value => shiftFormulaRefs(value, { ownerSheet: sheet, targetSheet: sheet, axis: shift.axis, at: shift.at, delta: shift.delta });
  const field = value => typeof value === "string" && value.startsWith("=") ? formula(value) : value;
  const next = { ...rule, range };
  for (const key of ["formula", "value", "value2"]) if (key in next) next[key] = field(next[key]);
  if (typeof rule.nativeRule === "string") {
    next.nativeRule = rule.nativeRule.replace(/(<formula>)([\s\S]*?)(<\/formula>)/g, (_all, open, body, close) => `${open}${encode(formula(`=${decode(body)}`).slice(1))}${close}`);
  }
  if (typeof rule.nativeRef === "string") next.nativeRef = shift.text(rule.nativeRef);
  if (typeof rule.nativeSig === "string") {
    try {
      const signature = JSON.parse(rule.nativeSig);
      let changed = false;
      for (const key of ["formula", "value", "value2"]) {
        const value = field(signature[key]);
        if (value !== signature[key]) { signature[key] = value; changed = true; }
      }
      if (changed) next.nativeSig = JSON.stringify(signature);
    } catch { /* chữ ký lạ: giữ nguyên, phép lưu tự dựng lại quy tắc từ các trường của lưới */ }
  }
  return next;
}
