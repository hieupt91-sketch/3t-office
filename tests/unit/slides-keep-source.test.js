/**
 * Unit tests — lưu PPTX giữ phần chưa sửa: hình nào đứng yên thì báo để bước lưu trả lại XML gốc; lưu xong phải trỏ
 * lại đúng slide trong tệp mới (đổi thứ tự rồi lưu hai lần từng làm tráo nội dung các trang).
 */
import { SlidesAdapter } from "../../adapters/libreoffice/slides/slides-adapter.js";
import { SlidesCanvasController } from "../../apps/slides/slides-canvas.js";

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

function opened() {
  const shape = (id, name, extra = {}) => ({ id, name, type: "textbox", x: 10, y: 20, w: 100, h: 50, text: name, ...extra });
  const canvas = {
    imported: true,
    slideSize: { width: 960, height: 540 },
    slides: [1, 2, 3].map(n => ({
      id: n, title: "", body: "", layoutType: "blank", notes: "", srcSlide: `ppt/slides/slide${n}.xml`,
      shapes: [shape(n * 10, `Chữ ${n}`), shape(n * 10 + 1, `Biểu đồ ${n}`, { type: "chart", data: [1, 2], labels: ["a", "b"] })]
    }))
  };
  const adapter = new SlidesAdapter(canvas);
  adapter._srcVer = 1;
  for (const slide of canvas.slides) {
    slide._srcVer = 1;
    slide._srcFp = adapter._slideFingerprint(slide);
    for (const item of slide.shapes) {
      item._src = {
        ver: 1, slide: slide.srcSlide, name: item.name, size: JSON.stringify(canvas.slideSize), layout: "blank",
        box: adapter._shapeBox(item), turn: adapter._shapeTurn(item), fp: adapter._shapeFingerprint(item)
      };
    }
  }
  return { adapter, canvas };
}

const pageAttr = (fodp, attr) => [...fodp.matchAll(/<draw:page\b(?![-\w])([^>]*)>/g)].map(m => m[1].match(new RegExp(`${attr}="([^"]*)"`))?.[1]?.replace(/&quot;/g, '"') ?? null);

export async function runSlidesKeepSourceTests() {
  const results = [];
  const test = async (name, fn) => {
    try {
      await fn();
      results.push({ name, pass: true });
    } catch (err) {
      results.push({ name, pass: false, error: err.message });
    }
  };

  await test("Sửa một hình: slide không còn là nguyên gốc nhưng hình kia vẫn được giữ", () => {
    const { adapter, canvas } = opened();
    canvas.slides[0].shapes[0].text = "đã sửa";
    const fodp = adapter.serializeToFodp();
    assert(JSON.stringify(pageAttr(fodp, "vno:src-untouched")) === JSON.stringify([null, "ppt/slides/slide2.xml", "ppt/slides/slide3.xml"]), "slide 2, 3 phải nguyên gốc");
    assert(pageAttr(fodp, "vno:src-shapes")[0] === '[["Biểu đồ 1","Biểu đồ 1",null],["Chữ 1","Chữ 1","box"]]', `giữ biểu đồ, chữ đã sửa chỉ lấy lại khung: ${pageAttr(fodp, "vno:src-shapes")[0]}`);
  });

  await test("Kéo và đổi cỡ biểu đồ: vẫn giữ nội dung gốc, kèm vị trí mới theo EMU", () => {
    const { adapter, canvas } = opened();
    Object.assign(canvas.slides[0].shapes[1], { x: 30, w: 200 });
    const [, moved] = JSON.parse(pageAttr(adapter.serializeToFodp(), "vno:src-shapes")[0]);
    assert(JSON.stringify(moved[2]) === JSON.stringify({ box: [285750, 190500, 1905000, 476250], was: [95250, 190500, 952500, 476250] }), JSON.stringify(moved));
  });

  await test("Đổi chủ đề hoặc khổ trang: không lấy lại hình gốc", () => {
    for (const change of [c => { c._masterThemeTouched = true; }, c => { c.slideSize = { width: 720, height: 540 }; }]) {
      const { adapter, canvas } = opened();
      canvas.slides[0].shapes[0].text = "đã sửa";
      change(canvas);
      assert(adapter._untouchedShapeNames(canvas.slides[0]).length === 0, "không được giữ hình nào");
    }
  });

  await test("Đổi thứ tự rồi lưu: lần lưu sau mỗi slide trỏ về đúng phần trong tệp mới", () => {
    const { adapter, canvas } = opened();
    canvas.slides.unshift(canvas.slides.pop());
    adapter.serializeToFodp();
    adapter._adoptSavedPackage(adapter._captureSavedPackage(), "/tmp/a.pptx");
    const again = pageAttr(adapter.serializeToFodp(), "vno:src-untouched");
    assert(JSON.stringify(again) === JSON.stringify(["ppt/slides/slide1.xml", "ppt/slides/slide2.xml", "ppt/slides/slide3.xml"]), JSON.stringify(again));
    canvas.slides[0].shapes[0].text = "sửa sau khi lưu";
    assert(adapter._untouchedShapeNames(canvas.slides[0]).filter(item => item[2] === null).length === 1, "hình còn nguyên sau lần lưu trước vẫn được giữ");
  });

  await test("Slide xóa trước khi lưu rồi hoàn tác sau khi lưu: dựng lại, không lấy nhầm slide khác", () => {
    const { adapter, canvas } = opened();
    const [removed] = canvas.slides.splice(0, 1);
    adapter.serializeToFodp();
    adapter._adoptSavedPackage(adapter._captureSavedPackage(), "/tmp/a.pptx");
    canvas.slides.unshift(removed);
    const fodp = adapter.serializeToFodp();
    assert(pageAttr(fodp, "vno:src-slide")[0] === null && pageAttr(fodp, "vno:src-untouched")[0] === null, "slide cũ không được trỏ vào tệp mới");
    assert(pageAttr(fodp, "vno:src-untouched")[1] === "ppt/slides/slide1.xml", "slide còn lại trỏ đúng");
  });

  await test("Lưu sang định dạng khác PPTX: thôi trỏ về gói cũ", () => {
    const { adapter, canvas } = opened();
    adapter.serializeToFodp();
    adapter._adoptSavedPackage(adapter._captureSavedPackage(), "/tmp/a.odp");
    assert(canvas.slides.every(slide => !slide.srcSlide && slide.shapes.every(item => !item._src)), "phải bỏ dấu nguồn");
  });

  await test("Dấu cách liền nhau, đầu đoạn và tab ghi bằng thẻ ODF", () => {
    const { adapter } = opened();
    assert(adapter._textParagraphsXml("  a  b\tc d") === '<text:p><text:s text:c="2"/>a <text:s/>b<text:tab/>c d</text:p>', adapter._textParagraphsXml("  a  b\tc d"));
    const spans = adapter._spansToOdf([{ text: "a ", fmt: {} }, { text: " b", fmt: {} }], {}, adapter._newRichTextContext());
    assert(/a <text:s\/>b/.test(spans), `dấu cách nối hai đoạn chữ: ${spans}`);
  });

  await test("Dòng trống giữa các đoạn được đọc, hiện và lưu lại", () => {
    const { adapter } = opened();
    const xml = '<text:p>a</text:p><text:p text:style-name="P1"/><text:p><text:span text:style-name="T1"/></text:p><text:p>b</text:p>';
    assert(adapter._paragraphsFromXml(xml).join("|") === "a|||b", `chữ thuần: ${adapter._paragraphsFromXml(xml).join("|")}`);
    assert(adapter._paragraphsFromXml('<text:p/><text:p text:style-name="P1"></text:p>').length === 0, "khung không có chữ là rỗng");
    const html = adapter._htmlFromOdfXml(xml, { text: new Map(), para: new Map(), list: new Map() });
    assert(html === "<div>a</div><div><br></div><div><br></div><div>b</div>", html);
    const count = source => (adapter._htmlToOdfXml(source, adapter._newRichTextContext()).match(/<text:p\b/g) || []).length;
    assert(count("<div><b>a</b></div><div><br></div><div>b</div>") === 3, "Enter hai lần");
    assert(count("<b>a</b><br><br>b") === 3, "hai <br> liền nhau");
    assert(count("<div><b>a</b><br></div><div>b</div>") === 2, "<br> cuối đoạn không thêm dòng");
    assert(count("<ul><li><b>a</b><br></li><li><br></li><li>c</li></ul>") === 3, "mỗi mục danh sách một đoạn");
  });

  await test("Bộ chuẩn hóa gõ không ghi lại chữ khi người dùng chưa gõ gì", () => {
    const calls = [];
    const host = { _captureEditableHtml: el => el.innerHTML, updateShapeText: (...args) => calls.push(args) };
    const el = { innerHTML: "đoạn 1<br>đoạn 2", innerText: "đoạn 1\nđoạn 2", textContent: "đoạn 1đoạn 2" };
    const commit = SlidesCanvasController.prototype._shapeTextCommitter.call(host, 7, el);
    commit();
    assert(calls.length === 0, "chưa sửa thì không ghi");
    Object.assign(el, { innerHTML: "đoạn 1<br>đoạn 2x", innerText: "đoạn 1\nđoạn 2x" });
    commit();
    assert(calls.length === 1 && calls[0][1] === "đoạn 1\nđoạn 2x", "sửa rồi thì ghi, giữ chỗ ngắt đoạn");
  });

  return results;
}
