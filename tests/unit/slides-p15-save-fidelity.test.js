/**
 * Unit tests — P15 (21/11/2026): độ trung thực khi LƯU PPTX từ VN Slides, đo bằng PowerPoint thật (COM ẩn).
 * L1: danh sách nhiều cấp (soffice ghi text:list lồng nhau) mất cấp + mất đoạn đứng sau danh sách con.
 * L2: slide không có chuyển trang bị gắn «Mờ dần 0,5 s» vì lấy nhầm bộ lọc của hiệu ứng xuất hiện của hình.
 * FODP dưới đây mô phỏng đúng cấu trúc soffice trả về khi mở PPTX (nội dung tổng hợp, không dùng tệp người dùng).
 */
import { SlidesCanvasController } from "../../apps/slides/slides-canvas.js";
import { SlidesAdapter } from "../../adapters/libreoffice/slides/slides-adapter.js";

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

function newAdapter() {
  const canvas = new SlidesCanvasController({ innerHTML: "", className: "", appendChild() {} });
  canvas.slides = [{ id: 1, title: "", body: "", layoutType: "blank", shapes: [], notes: "" }];
  canvas.currentSlideIndex = 0;
  return new SlidesAdapter(canvas);
}

const maps = () => ({ text: new Map(), para: new Map([["P51", { align: "center" }]]), list: new Map([["L11", "bullet"], ["L12", "bullet"], ["L13", "bullet"]]) });

// Đúng cấu trúc soffice: mỗi đoạn một text:list, cấp 2/3 lồng thêm text:list; đoạn cuối nằm cùng danh sách với cấp 3.
const NESTED = `<text:list text:style-name="L11"><text:list-item><text:p text:style-name="P50"><text:span text:style-name="T22">Muc mot</text:span></text:p></text:list-item></text:list>
<text:list text:style-name="L12"><text:list-item><text:list><text:list-item><text:p text:style-name="P50"><text:span text:style-name="T23">Muc con</text:span></text:p></text:list-item></text:list></text:list-item></text:list>
<text:list text:style-name="L13"><text:list-item><text:list><text:list-item><text:list><text:list-item><text:p text:style-name="P50"><text:span text:style-name="T24">Muc chau</text:span></text:p></text:list-item></text:list></text:list-item></text:list></text:list-item>
<text:list-item><text:p text:style-name="P51"><text:span text:style-name="T25">Muc hai can giua</text:span></text:p></text:list-item></text:list>`;

export async function runSlidesP15SaveFidelityTests() {
  const results = [];
  const test = async (name, fn) => {
    try {
      await fn();
      results.push({ name, pass: true });
    } catch (err) {
      results.push({ name, pass: false, error: err.message });
    }
  };

  await test("L1 Mở: danh sách lồng nhau giữ đủ 4 đoạn, không sinh <li> rỗng, cấp 2/3 thành lề 36pt/72pt", () => {
    const html = newAdapter()._htmlFromOdfXml(NESTED, maps());
    const items = [...html.matchAll(/<li\b([^>]*)>([\s\S]*?)<\/li>/g)];
    const texts = items.map((m) => m[2].replace(/<[^>]+>/g, ""));
    assert(JSON.stringify(texts) === JSON.stringify(["Muc mot", "Muc con", "Muc chau", "Muc hai can giua"]), `đoạn sai: ${JSON.stringify(texts)} | ${html}`);
    assert(!/<li[^>]*><\/li>/.test(html), `không được có <li> rỗng: ${html}`);
    assert(!/margin-left/.test(items[0][1]), `cấp 1 không có lề: ${items[0][1]}`);
    assert(/margin-left:36pt/.test(items[1][1]), `cấp 2 phải có lề 36pt: ${items[1][1]}`);
    assert(/margin-left:72pt/.test(items[2][1]), `cấp 3 phải có lề 72pt: ${items[2][1]}`);
    assert(/text-align:center/.test(items[3][1]) && !/margin-left/.test(items[3][1]), `đoạn cuối cấp 1, căn giữa: ${items[3][1]}`);
  });

  await test("L1 Lưu: HTML đã mở ghi lại FODP đủ 4 đoạn, cấp 2/3 mang lề trái 36pt/72pt (Python đổi thành lvl)", () => {
    const adapter = newAdapter();
    const html = adapter._htmlFromOdfXml(NESTED, maps());
    const ctx = { textStyles: [], paraStyles: [], listStyles: [] };
    const xml = adapter._htmlToOdfXml(html, ctx);
    const paras = [...xml.matchAll(/<text:p\b([^>]*)>([\s\S]*?)<\/text:p>/g)].map((m) => m[2].replace(/<[^>]+>/g, ""));
    assert(paras.length === 4 && paras[3] === "Muc hai can giua", `FODP phải có 4 đoạn: ${JSON.stringify(paras)}`);
    const indents = ctx.paraStyles.map((item) => item.key).join(" ; ");
    assert(/36pt/.test(indents) && /72pt/.test(indents), `kiểu đoạn phải mang lề 36pt và 72pt: ${indents}`);
  });

  await test("L1 Đoạn ngoài danh sách giữ nguyên; đoạn rỗng <text:p/> thành dòng trống, không nuốt danh sách theo sau", () => {
    const html = newAdapter()._htmlFromOdfXml(`<text:p text:style-name="P51">Tieu de</text:p><text:p/><text:list text:style-name="L11"><text:list-item><text:p>A</text:p></text:list-item><text:list-item><text:p>B</text:p></text:list-item></text:list><text:p>Sau</text:p>`, maps());
    assert(html === `<div style="text-align:center">Tieu de</div><div><br></div><ul><li>A</li><li>B</li></ul><div>Sau</div>`, `HTML: ${html}`);
  });

  await test("L2 Hiệu ứng xuất hiện Mờ dần của hình KHÔNG thành chuyển trang của slide", () => {
    const page = `<anim:par presentation:node-type="timing-root"><anim:seq presentation:node-type="main-sequence"><anim:par smil:begin="next"><anim:par smil:begin="0s"><anim:par smil:begin="0s" smil:fill="hold" presentation:node-type="on-click" presentation:preset-class="entrance" presentation:preset-id="ooo-entrance-fade"><anim:set smil:begin="0s" smil:dur="0.001s" smil:fill="hold" smil:targetElement="id1" smil:attributeName="visibility" smil:to="visible"/><anim:transitionFilter smil:dur="0.5s" smil:targetElement="id1" smil:type="fade" smil:subtype="crossfade"/></anim:par></anim:par></anim:par></anim:seq></anim:par>`;
    const transition = newAdapter()._parsePageTransition(`draw:style-name="dp1"`, page, new Map());
    assert(!transition, `không được có chuyển trang, nhận ${JSON.stringify(transition)}`);
  });

  await test("L2 Chuyển trang thật (không có targetElement) vẫn được đọc", () => {
    const page = `<anim:par presentation:node-type="timing-root"><anim:par smil:begin="idPage2.begin"><anim:transitionFilter smil:dur="2s" smil:type="pushWipe" smil:subtype="fromLeft"/></anim:par><anim:seq presentation:node-type="main-sequence"><anim:transitionFilter smil:dur="0.5s" smil:targetElement="id1" smil:type="fade" smil:subtype="crossfade"/></anim:seq></anim:par>`;
    const transition = newAdapter()._parsePageTransition(`draw:style-name="dp1"`, page, new Map());
    assert(transition && transition.type && transition.type !== "fade" && transition.duration === 2000, `phải là đẩy 2 s, nhận ${JSON.stringify(transition)}`);
  });

  return results;
}
