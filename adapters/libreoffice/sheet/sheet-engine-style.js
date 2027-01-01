/**
 * W3: đổi định dạng ô khi lưu qua OOXML engine.
 *
 * So dấu vân tay định dạng lúc mở với hiện tại và chỉ gửi những thuộc tính đã đổi; phía Python chép định dạng gốc
 * trong tệp rồi sửa đúng các thuộc tính đó, nên màu theme, họ phông và mọi thứ giao diện không biết vẫn còn nguyên.
 * Trả null khi có bất kỳ điều gì chưa diễn đạt được chính xác: lần lưu đó đi LibreOffice như cũ.
 */

const HEX = /^#([0-9a-f]{6})$/i;
const UNSUPPORTED = ["textDirection", "fontPosition", "fillPattern", "fillPatternColor", "fillGradient", "borderDiagonalUp", "borderDiagonalDown"];
const SIDES = { left: "borderLeft", right: "borderRight", top: "borderTop", bottom: "borderBottom" };
const HORIZONTAL = { "": null, start: null, general: null, left: "left", center: "center", right: "right", justify: "justify", fill: "fill", centerContinuous: "centerContinuous", distributed: "distributed" };
const VERTICAL = { "": "bottom", bottom: "bottom", middle: "center", center: "center", top: "top", justify: "justify", distributed: "distributed" };
const UNDERLINES = new Set(["single", "double", "singleAccounting", "doubleAccounting"]);

class Unsupported extends Error {}
const no = () => { throw new Unsupported(); };

function color(value) {
  if (!value || value === "transparent") return null;
  return HEX.exec(value)?.[1].toUpperCase() ?? no();
}

function borderSide(css) {
  if (!css || css === "none") return null;
  const match = /^([\d.]+)px (solid|dashed|dotted|double) (#[0-9a-f]{6})$/i.exec(css) || no();
  const width = Number(match[1]), kind = match[2].toLowerCase();
  const heavy = width >= 2;
  const style = kind === "double" ? "double"
    : kind === "solid" ? (width >= 3 ? "thick" : heavy ? "medium" : "thin")
      : kind === "dashed" ? (heavy ? "mediumDashed" : "dashed") : heavy ? no() : "dotted";
  return { style, color: match[3].slice(1).toUpperCase() };
}

function pointSize(css) {
  if (!css) return null;
  const match = /^([\d.]+)(px|pt)$/.exec(css) || no();
  const points = Math.round(Number(match[1]) * (match[2] === "px" ? 0.75 : 1) * 100) / 100;
  return points >= 1 && points <= 409 ? points : no();
}

function fontName(value) {
  const name = String(value || "").trim().replace(/^(["'])(.*)\1$/, "$2").trim();
  if (/[,"<>&]/.test(name) || name.length > 31) no();
  return name || null;
}

/** Hai trường cùng nói về căn lề (CSS và OOXML): lệch nhau thì không đoán. */
function alignment(native, css, table, loose = {}) {
  const pick = value => (Object.hasOwn(table, value || "") ? table[value || ""] : no());
  if (!native) return pick(css);
  const result = pick(native);
  if (css && pick(css) !== result && loose[result] !== css) no();
  return result;
}

const isBold = weight => /^(bold|bolder|[6-9]00)$/i.test(String(weight || ""));

function underline(props) {
  if (!/underline/i.test(props.textDecoration || "")) return null;
  const kind = props.fontUnderline || "single";
  return UNDERLINES.has(kind) ? kind : no();
}

function rotation(value) {
  const angle = Number(value) || 0;
  if (angle === 255) return 255;
  if (!Number.isInteger(angle) || angle < -90 || angle > 90) no();
  return angle >= 0 ? angle : 90 - angle;
}

/** Thuộc tính trong tệp: [các trường của lưới tạo nên nó, cách đọc]. */
const PROPERTIES = {
  bold: [["fontWeight"], props => isBold(props.fontWeight)],
  italic: [["fontStyle"], props => /^(italic|oblique)$/i.test(props.fontStyle || "")],
  strike: [["textDecoration"], props => /line-through/i.test(props.textDecoration || "")],
  underline: [["textDecoration", "fontUnderline"], underline],
  color: [["color"], props => color(props.color)],
  size: [["fontSize"], props => pointSize(props.fontSize)],
  font: [["fontFamily"], props => fontName(props.fontFamily)],
  fill: [["backgroundColor"], props => color(props.backgroundColor)],
  ...Object.fromEntries(Object.entries(SIDES).map(([side, key]) => [side, [[key, "border"], props => borderSide(props[key] || props.border)]])),
  horizontal: [["horizontalAlignment", "textAlign"], props => alignment(props.horizontalAlignment, props.textAlign, HORIZONTAL, { distributed: "justify" })],
  vertical: [["verticalAlignment", "verticalAlign"], props => alignment(props.verticalAlignment, props.verticalAlign, VERTICAL, { justify: "middle", distributed: "middle" })],
  wrap: [["whiteSpace"], props => ["normal", "pre-wrap", "pre-line", "break-spaces"].includes(props.whiteSpace)],
  indent: [["indentLevel"], props => Math.max(0, Math.min(250, Math.trunc(Number(props.indentLevel) || 0)))],
  rotation: [["textRotation"], props => rotation(props.textRotation)],
  shrink: [["shrinkToFit"], props => Boolean(props.shrinkToFit)],
  locked: [["locked"], props => props.locked !== false],
  hidden: [["formulaHidden"], props => Boolean(props.formulaHidden)],
};

/** Mã định dạng số ghi vào tệp cho cấu hình `numberFormat` của lưới. */
export function numberFormatCode(adapter, format) {
  const category = format?.category || "general";
  if (category === "general") return "General";
  if (category === "text") return "@";
  if (format.excelCodeInferred) return no();
  if (format.excelCode) return String(format.excelCode);
  const decimals = Math.max(0, Math.min(30, Number(format.decimals ?? (["currency", "accounting", "percentage", "scientific"].includes(category) ? 2 : 0)) || 0));
  const fraction = decimals ? `.${"0".repeat(decimals)}` : "";
  if (category === "percentage") return `0${fraction}%`;
  if (category === "scientific") return `0${fraction}E+00`;
  if (category === "date") return String(format.dateFormat || "dd/mm/yyyy");
  if (category === "time") return String(format.timeFormat || "hh:mm");
  if (category === "number") {
    const number = `${format.useThousands ? "#,##" : ""}0${fraction}`;
    // Bốn kiểu số âm của hộp thoại Định dạng ô: -1,2; 1,2 đỏ; (1,2); (1,2) đỏ.
    return [number, `${number};[Red]${number}`, `${number}_);(${number})`, `${number}_);[Red](${number})`][Number(format.negativeStyle) || 0] ?? no();
  }
  const isDong = String(format.currencySymbol || "₫") === "₫" && !(Number(format.negativeStyle) || 0);
  if (category === "accounting" || (category === "currency" && isDong)) return adapter._excelCodeForNewNumberFormat({ ...format, decimals });
  return no();
}

/**
 * Thuộc tính đã đổi từ `importedHash` (dấu vân tay lúc mở) tới `style`; {} khi chỉ khác cách viết; null khi không
 * diễn đạt được.
 */
export function formatPatch(adapter, importedHash, style) {
  try {
    const before = JSON.parse(importedHash || "{}");
    const after = JSON.parse(adapter._computeStyleHash(style) || "{}");
    const changed = key => JSON.stringify(before[key] || "") !== JSON.stringify(after[key] || "");
    if (UNSUPPORTED.some(changed)) return null;
    if (changed("backgroundColor") && (after.fillPattern || after.fillGradient)) return null;
    const patch = {};
    for (const [name, [keys, read]] of Object.entries(PROPERTIES)) {
      if (!keys.some(changed) && !(name === "locked" && before.locked !== after.locked)) continue;
      const value = read(after);
      let old;
      try { old = read(before); } catch { old = undefined; } // giá trị gốc lạ: chỉ cần biết giá trị mới
      if (JSON.stringify(value) !== JSON.stringify(old)) patch[name] = value;
    }
    const code = changed("numberFormat") ? numberFormatCode(adapter, style.numberFormat) : "";
    if (code && code !== (before.numberFormat || "General")) patch.numberFormat = code;
    return patch;
  } catch (error) {
    if (error instanceof Unsupported || error instanceof SyntaxError) return null;
    throw error;
  }
}
