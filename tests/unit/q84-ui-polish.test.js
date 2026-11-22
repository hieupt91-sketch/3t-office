// Q84: khóa 4 lỗi giao diện tìm thấy ở đợt rà Q81 (docs/AUDIT-UI-0912.md) để không tái diễn.
// Kiểm tĩnh trên nguồn CSS/JS; số đo tương phản thật lấy bằng CDP trên app desktop khi kiểm thủ công.
import fs from "fs";
import path from "path";
import { fileURLToPath } from "url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "..");
const read = (p) => fs.readFileSync(path.join(ROOT, p), "utf8");

function luminance(hex) {
  const v = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255)
    .map((c) => (c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4));
  return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2];
}
function contrast(a, b) {
  const [x, y] = [luminance(a), luminance(b)].sort((m, n) => n - m);
  return (x + 0.05) / (y + 0.05);
}
function ruleBody(css, selectorPart) {
  const at = css.indexOf(selectorPart);
  if (at < 0) return null;
  const open = css.indexOf("{", at);
  return css.slice(open + 1, css.indexOf("}", open));
}

export async function runQ84UiPolishTests() {
  const results = [];
  const check = (name, fn) => {
    try { fn(); results.push({ name, pass: true }); } catch (error) { results.push({ name, pass: false, error: error.message }); }
  };
  const assert = (cond, message) => { if (!cond) throw new Error(message); };

  const sheetCss = read("apps/sheet/sheet.css");
  const ribbon = read("apps/sheet/sheet-ribbon.js");
  const uiKit = read("platform/ui-kit/ui-kit.css");
  const writerCss = read("apps/writer/writer.css");
  const paragraphDialog = read("apps/writer/paragraph-dialog.js");

  check("Q84: nút Sắp xếp tùy chỉnh không còn bị ép khung 28px làm tràn nhãn", () => {
    const custom = /button\[data-command-id="sheet\.data\.customSort"\]\s*\{[^}]*width:\s*28px/;
    assert(!custom.test(sheetCss), "sheet.css vẫn ép width 28px cho sheet.data.customSort");
  });

  check("Q84: nhóm Sắp xếp & Lọc có Sắp xếp tùy chỉnh là nút lớn, cột nhỏ tối đa 3 nút", () => {
    const at = ribbon.indexOf('id: "sortFilter"');
    assert(at >= 0, "không thấy nhóm sortFilter");
    const next = ribbon.indexOf('labelKey: "sheetRibbon.group.', at + 80);
    const group = ribbon.slice(at, next < 0 ? at + 1500 : next);
    assert(/commandId: "sheet\.data\.customSort", isLarge: true/.test(group), "customSort phải là nút lớn");
    const columnAt = group.indexOf('type: "column"');
    assert(columnAt >= 0, "không thấy cột nút nhỏ");
    const column = group.slice(columnAt, group.indexOf("] }", columnAt));
    const count = (column.match(/commandId:/g) || []).length;
    assert(count > 0 && count <= 3, `cột nhỏ có ${count} nút; quá 3 nút sẽ tràn mép trên ribbon`);
    assert(!column.includes("sheet.data.customSort"), "customSort không được nằm lặp trong cột nhỏ");
  });

  check("Q84: Định dạng ô chế độ tối, mục đang chọn và số âm đỏ đủ tương phản", () => {
    const selected = ruleBody(sheetCss, '[data-theme="dark"] .vno-fc-neg-item.is-selected');
    assert(selected, "thiếu quy tắc dark cho .vno-fc-neg-item.is-selected");
    const selectedColor = (selected.match(/color:\s*(#[0-9a-fA-F]{6})/) || [])[1];
    assert(selectedColor && contrast(selectedColor, "#052e16") >= 4.5, "màu mục đang chọn chưa đạt 4.5:1 trên nền xanh đậm");
    const negative = ruleBody(sheetCss, '[data-theme="dark"] .vno-fc-neg-item span[style*="color"]');
    assert(negative, "thiếu quy tắc dark cho số âm màu đỏ");
    const negativeColor = (negative.match(/color:\s*(#[0-9a-fA-F]{6})\s*!important/) || [])[1];
    assert(negativeColor, "màu số âm phải dùng !important để thắng màu inline");
    assert(contrast(negativeColor, "#252526") >= 4.5 && contrast(negativeColor, "#052e16") >= 4.5, "màu số âm chưa đạt 4.5:1");
  });

  check("Q84: khung xem trước Đoạn văn giữ màu chữ của giấy trắng ở chế độ tối", () => {
    assert(!/vno-para-preview"[^>]*>\s*<div style="color:#94a3b8;"/.test(paragraphDialog), "chữ phụ trong khung xem trước còn #94a3b8 (2.56:1 trên nền trắng)");
    const mutedInline = (paragraphDialog.match(/<div style="color:(#[0-9a-fA-F]{6});">Đoạn văn trước đó/) || [])[1];
    assert(mutedInline && contrast(mutedInline, "#ffffff") >= 4.5, "chữ phụ chưa đạt 4.5:1 trên nền trắng");
    const body = ruleBody(writerCss, '[data-theme="dark"] .vno-dialog-box #vno-para-preview {');
    assert(body && /color:\s*#334155\s*!important/.test(body), "thiếu quy tắc giữ màu chữ chính của khung xem trước ở chế độ tối");
    const muted = ruleBody(writerCss, '[data-theme="dark"] .vno-dialog-box #vno-para-preview > div[style*="color"]');
    const mutedColor = muted && (muted.match(/color:\s*(#[0-9a-fA-F]{6})\s*!important/) || [])[1];
    assert(mutedColor && contrast(mutedColor, "#ffffff") >= 4.5, "chữ phụ ở chế độ tối chưa đạt 4.5:1 trên nền trắng");
  });

  check("Q84: phím tắt trong menu chuột phải đủ sáng khi hover ở chế độ tối", () => {
    const body = ruleBody(uiKit, '[data-theme="dark"] .vno-context-menu-item:hover .vno-context-menu-shortcut');
    assert(body, "thiếu quy tắc dark cho phím tắt khi hover");
    const color = (body.match(/color:\s*(#[0-9a-fA-F]{6})/) || [])[1];
    assert(color && contrast(color, "#1d4ed8") >= 4.5, "phím tắt chưa đạt 4.5:1 trên nền hover #1d4ed8");
    assert(uiKit.includes('[data-theme="dark"] .vno-context-menu-item:focus .vno-context-menu-shortcut'), "thiếu trạng thái focus (bàn phím)");
  });

  return results;
}
