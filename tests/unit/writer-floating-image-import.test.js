import { WriterAdapter } from "../../adapters/libreoffice/writer/writer-adapter.js";

const HTML = `<body><p>Neo ảnh<span class="sd-abs-pos" style="position: absolute; top: 7.41cm; left: 3.39cm; width: 528px"><img src="data:image/png;base64,iVBOR" width="528" height="492"></span><span id="textbox2" style="position:absolute;top:-2.54cm;left:1.94cm;width:12.71cm;height:3cm;border:none;background:#fff"><p>Nội dung hộp <span style="font-weight:bold">đậm</span></p></span></p><p>Sau khung</p></body>`;
const OOXML = `<w:document><w:body><w:p><w:r><w:drawing><wp:anchor behindDoc="1"><wp:positionH relativeFrom="page"><wp:posOffset>1</wp:posOffset></wp:positionH><wp:positionV relativeFrom="page"><wp:posOffset>2</wp:posOffset></wp:positionV><wp:wrapNone/></wp:anchor></w:drawing></w:r></w:p><w:p><w:r><w:drawing><wp:anchor behindDoc="0"><wp:positionH relativeFrom="paragraph"/><wp:positionV relativeFrom="paragraph"/><wp:wrapSquare/></wp:anchor></w:drawing></w:r></w:p></w:body></w:document>`;

function check(value, message) { if (!value) throw new Error(message); }

export async function runWriterFloatingImageImportTests() {
  const results = [];
  const test = (name, fn) => { try { fn(); results.push({ name, pass: true }); } catch (error) { results.push({ name, pass: false, error: error.message }); } };

  test("Imported DrawingML shapes render from model but are not emitted again when untouched", () => {
    const adapter = new WriterAdapter(null);
    adapter.shapes = [
      { id: "Rectangle 1", type: "rectangle", imported: true, sourceDocPrName: "Rectangle 1" },
      { id: "shape-native", type: "rectangle" },
    ];
    check(adapter.shapes.length === 2, "Imported shapes must remain available for canvas rendering");
    check(adapter._shapesForExport().length === 1 && adapter._shapesForExport()[0].id === "shape-native", "Untouched imported shape was included in save output");
    check(adapter._shapeMutationMarkerHtml() === "", "Untouched shape created a mutation marker");
  });

  test("Changed or deleted imported DrawingML shapes produce one replacement marker", () => {
    const adapter = new WriterAdapter(null);
    const imported = { id: "Rectangle 1", type: "rectangle", imported: true, importedEdited: true, sourceDocPrName: "Rectangle 1" };
    adapter.shapes = [imported];
    check(adapter._shapesForExport().length === 0, "Imported shape should be updated in its native DrawingML anchor, not re-exported as a duplicate");
    check((adapter._shapeMutationMarkerHtml().match(/VNO_SHAPE_MUTATION_/g) || []).length === 1, "Edited shape must have exactly one source-suppression marker");
    adapter.shapes = [];
    adapter._deletedImportedShapeNames = [{ anchorName: "Rectangle 1", shapeName: "Rectangle 1" }];
    const deletionMarker = adapter._shapeMutationMarkerHtml().match(/VNO_SHAPE_MUTATION_([0-9a-f]+)/)?.[1];
    const deletion = JSON.parse(new TextDecoder().decode(Uint8Array.from(deletionMarker.match(/../g), byte => parseInt(byte, 16))));
    check(deletion.type === "delete" && deletion.anchorName === "Rectangle 1", "Deleted shape did not retain its source anchor");
  });

  test("Moving or deleting an imported shape records the source anchor mutation", () => {
    const adapter = new WriterAdapter(null);
    adapter._renderShapes = () => {};
    adapter.recordSnapshot = () => {};
    adapter.shapes = [{ id: "Rectangle 1", type: "rectangle", imported: true, sourceDocPrName: "Rectangle 1", x: 1, y: 2 }];
    check(adapter.moveShape("Rectangle 1", 31, 42), "Move failed");
    check(adapter.shapes[0].importedEdited === true, "Move did not mark imported shape for replacement");
    const moveMarker = adapter._shapeMutationMarkerHtml().match(/VNO_SHAPE_MUTATION_([0-9a-f]+)/)?.[1];
    const moved = JSON.parse(new TextDecoder().decode(Uint8Array.from(moveMarker.match(/../g), byte => parseInt(byte, 16))));
    check(moved.type === "edit" && moved.anchorName === "Rectangle 1" && moved.dx === 30 && moved.dy === 40, "Move delta was not carried to the source anchor");
    check(adapter.deleteShape("Rectangle 1"), "Delete failed");
    check(adapter.shapes.length === 0 && adapter._shapeMutationMarkerHtml().includes("VNO_SHAPE_MUTATION_"), "Delete would allow the source shape to return on save");
  });

  test("Floating import preserves image geometry and OOXML anchor semantics", () => {
    const adapter = new WriterAdapter(null);
    const body = adapter._normalizeImportedHtml(HTML, OOXML).body;
    check(body.includes('data-vno-float="image"'), "Missing image float marker");
    check(body.includes('data-vno-left="3.39"') && body.includes('data-vno-top="7.41"'), "Image coordinates changed");
    check(body.includes('data-vno-width="13.97"'), "528px width was not normalized to cm");
    check(body.includes('data-vno-relative-h="page"') && body.includes('data-vno-behind="1"'), "OOXML page/behind metadata missing");
  });

  test("Kéo ảnh neo cập nhật offset model và export vẫn giữ anchor metadata", () => {
    const adapter = new WriterAdapter(null);
    adapter._recomputeLivePagination = () => {};
    const floatTarget = {
      style: { left: "3.39cm", top: "7.41cm" },
      dataset: {
        vnoLeft: "3.39",
        vnoTop: "7.41",
        vnoRelativeH: "page",
        vnoRelativeV: "page",
        vnoWrap: "wrapNone",
        vnoBehind: "1"
      },
      closest(selector) { return selector === '[data-vno-float="image"]' ? this : null; }
    };
    const image = {
      style: {},
      closest(selector) { return selector === '[data-vno-float="image"]' ? floatTarget : null; }
    };
    check(adapter.moveImageBy(image, 96, -48), "Move image failed");
    check(floatTarget.dataset.vnoLeft === "5.93" && floatTarget.dataset.vnoTop === "6.14", "Anchor offset model không cập nhật đúng");
    check(floatTarget.dataset.vnoRelativeH === "page" && floatTarget.dataset.vnoRelativeV === "page" && floatTarget.dataset.vnoWrap === "wrapNone" && floatTarget.dataset.vnoBehind === "1", "Move làm mất anchor metadata");
    const exported = adapter._prepareFloatingFramesForExport(`<p><span data-vno-float="image" data-vno-left="${floatTarget.dataset.vnoLeft}" data-vno-top="${floatTarget.dataset.vnoTop}" data-vno-width="13.97" data-vno-height="13"><img src="data:image/png;base64,UE5H"></span></p>`);
    check(/left:5\.93cm;top:6\.14cm/.test(exported), `DOCX export không dùng offset mới: ${exported}`);
  });

  test("Inline DrawingML picture survives blank-break normalization for DOCX save", () => {
    const html = '<body><p><img src="data:image/png;base64,UE5H" width="24" height="24"><br><br></p></body>';
    const xml = '<w:document><w:body><w:p><w:r><w:drawing><wp:anchor><wp:positionH relativeFrom="column"/><wp:positionV relativeFrom="paragraph"/><pic:pic><pic:blipFill><a:blip r:embed="rId7"/></pic:blipFill></pic:pic></wp:anchor></w:drawing></w:r></w:p></w:body></w:document>';
    const body = new WriterAdapter(null)._normalizeImportedHtml(html, xml).body;
    check(body.includes('src="data:image/png;base64,UE5H"'), `DrawingML image data was removed: ${body}`);
    check(body.includes("<br><br>"), `Image paragraph was collapsed as empty whitespace: ${body}`);
  });

  test("Imported spacing repair matches OOXML, preserves real spaces, and supports the VNO fallback", () => {
    const textNode = (value) => ({ nodeType: 3, nodeValue: value });
    const paragraph = (values) => {
      const node = { nodeType: 1, childNodes: values.map(textNode) };
      Object.defineProperty(node, "textContent", { get() { return this.childNodes.map((child) => child.nodeValue || child.textContent || "").join(""); } });
      return node;
    };
    const noSourceSpace = paragraph(["Đ", "\nộc\nlập"]);
    const sourceSpace = paragraph(["T", "\nel"]);
    const root = { querySelectorAll: () => [noSourceSpace, sourceSpace] };
    const xml = '<w:document><w:body><w:p><w:r><w:t>Độc lập</w:t></w:r></w:p><w:p><w:r><w:t>T el</w:t></w:r></w:p></w:body></w:document>';
    const adapter = new WriterAdapter(null);
    adapter._repairImportedTextWhitespaceFromOoxml(root, xml);
    check(noSourceSpace.textContent === "Độc\nlập", `Inserted split was not removed or a real space was lost: ${JSON.stringify(noSourceSpace.textContent)}`);
    check(sourceSpace.textContent === "T\nel", `Source space was changed: ${JSON.stringify(sourceSpace.textContent)}`);

    const previous = globalThis.__VNO_WRITER_REPAIR_FLOAT_WORD_SPACES;
    globalThis.__VNO_WRITER_REPAIR_FLOAT_WORD_SPACES = false;
    try {
      const fallback = paragraph(["Đ", "\nộc\nlập"]);
      adapter._repairImportedTextWhitespaceFromOoxml({ querySelectorAll: () => [fallback] }, xml);
      check(fallback.textContent === "Đ\nộc\nlập", `VNO fallback did not preserve the old path: ${JSON.stringify(fallback.textContent)}`);
    } finally {
      if (previous === undefined) delete globalThis.__VNO_WRITER_REPAIR_FLOAT_WORD_SPACES;
      else globalThis.__VNO_WRITER_REPAIR_FLOAT_WORD_SPACES = previous;
    }
  });

  test("Imported spacing repair preserves OOXML tabs and line breaks while repairing split Vietnamese text", () => {
    const textNode = (value) => ({ nodeType: 3, nodeValue: value });
    const paragraph = (value) => {
      const node = { nodeType: 1, childNodes: [textNode(value)] };
      Object.defineProperty(node, "textContent", { get() { return this.childNodes.map((child) => child.nodeValue || "").join(""); } });
      return node;
    };
    const tabPara = paragraph("Actual ship value\tWhereof\tHull");
    const breakPara = paragraph("Tiêu đề\nNội dung");
    const splitPara = paragraph("Đ\nộc l\nập");
    const root = { querySelectorAll: () => [tabPara, breakPara, splitPara] };
    const xml = '<w:document><w:body><w:p><w:r><w:t>Actual ship value</w:t><w:tab/><w:t>Whereof</w:t><w:tab/><w:t>Hull</w:t></w:r></w:p><w:p><w:r><w:t>Tiêu đề</w:t><w:br/><w:t>Nội dung</w:t></w:r></w:p><w:p><w:r><w:t>Độc lập</w:t></w:r></w:p></w:body></w:document>';
    new WriterAdapter(null)._repairImportedTextWhitespaceFromOoxml(root, xml);
    check(tabPara.textContent === "Actual ship value\tWhereof\tHull", `OOXML tabs changed: ${JSON.stringify(tabPara.textContent)}`);
    check(breakPara.textContent === "Tiêu đề\nNội dung", `OOXML line break changed: ${JSON.stringify(breakPara.textContent)}`);
    check(splitPara.textContent === "Độc lập", `Split Vietnamese text was not repaired: ${JSON.stringify(splitPara.textContent)}`);
  });

  test("Floating import preserves textbox content, negative geometry and wrap", () => {
    const adapter = new WriterAdapter(null);
    const body = adapter._normalizeImportedHtml(HTML, OOXML).body;
    check(body.includes('data-vno-float="textbox"'), "Missing textbox float marker");
    check(body.includes('data-vno-top="-2.54"') && body.includes('data-vno-width="12.71"'), "Textbox geometry changed");
    check(body.includes('data-vno-wrap="wrapSquare"'), "OOXML wrapSquare metadata missing");
    check(body.includes("Nội dung hộp") && body.includes("font-weight:bold"), "Textbox nested content changed");
    check(body.includes("data-vno-float-anchor") && body.includes("position:relative"), "Textbox anchor paragraph was not made a relative container");
  });

  test("Page-relative image uses the page rather than a negatively indented paragraph", () => {
    const html = '<body><p style="margin-left:-2.54cm"><span class="sd-abs-pos" style="position:absolute;left:-2.54cm;top:-2.54cm;width:21cm;height:29.7cm"><img src="cover"></span></p><p>Trang sau</p></body>';
    const xml = '<w:document><w:body><w:p><w:r><w:drawing><wp:anchor behindDoc="1"><wp:positionH relativeFrom="page"/><wp:positionV relativeFrom="page"/><wp:wrapTopAndBottom/></wp:anchor></w:drawing></w:r></w:p></w:body></w:document>';
    const body = new WriterAdapter(null)._normalizeImportedHtml(html, xml).body;
    check(body.includes('data-vno-relative-h="page"'), "Page origin metadata missing");
    check(/data-vno-float-anchor[^>]*style="position:relative;min-height:24\.62cm;/i.test(body), `Page anchor must be position:relative with capped height: ${body}`);
    check(body.includes("left:0cm") && body.includes("top:-2.54cm"), "Negative paragraph margin was not compensated");
  });

  test("Margin-relative image includes imported page margins", () => {
    const adapter = new WriterAdapter(null);
    const normalized = adapter._preserveImportedFloatingFrames(
      '<span class="sd-abs-pos" style="position:absolute;left:1cm;top:2cm;width:3cm;height:4cm"><img src="x"></span>',
      '<wp:anchor><wp:positionH relativeFrom="margin"/><wp:positionV relativeFrom="margin"/><wp:wrapNone/></wp:anchor>',
      { margins: { left: 30, top: 20 } }
    );
    // Đoạn chứa ảnh đã bắt đầu ở lề trái, cộng thêm lề nữa là ảnh lệch phải 3 cm (đo trong app thật so với bản PDF).
    check(normalized.includes("left:1cm") && normalized.includes("top:4cm"), `Margins were not applied: ${normalized}`);
    const fromPage = adapter._preserveImportedFloatingFrames(
      '<span class="sd-abs-pos" style="position:absolute;left:5cm;top:2cm;width:3cm;height:4cm"><img src="x"></span>',
      '<wp:anchor><wp:positionH relativeFrom="page"/><wp:positionV relativeFrom="paragraph"/><wp:wrapNone/></wp:anchor>',
      { margins: { left: 30, top: 20 } }
    );
    check(fromPage.includes("left:2cm"), `Page-relative offset must drop the left margin: ${fromPage}`);
  });

  test("Rasterized OOXML group uses native page geometry instead of LibreOffice HTML geometry", () => {
    const html = '<span class="sd-abs-pos" style="position:absolute;left:-2.54cm;top:-2.54cm;width:10cm;height:10cm"><img src="group-preview"></span>';
    const xml = '<wp:anchor><wp:positionH relativeFrom="page"><wp:posOffset>360000</wp:posOffset></wp:positionH><wp:positionV relativeFrom="page"><wp:posOffset>720000</wp:posOffset></wp:positionV><wp:extent cx="1800000" cy="2160000"/><wp:wrapNone/><wpg:wgp/></wp:anchor>';
    const body = new WriterAdapter(null)._preserveImportedFloatingFrames(html, xml);
    check(body.includes('data-vno-left="1"') && body.includes('data-vno-top="2"'), `Native offsets missing: ${body}`);
    check(body.includes('data-vno-width="5"') && body.includes('data-vno-height="6"'), `Native extent missing: ${body}`);
  });

  test("Repeated full-page behind image is classified as an imported watermark", () => {
    const image = '<span class="sd-abs-pos" style="position:absolute;left:3cm;top:7cm;width:14cm;height:13cm"><img src="same-watermark"></span>';
    const html = `<body><p>${image}</p><p>${image}</p><p>${image}</p></body>`;
    const anchor = '<wp:anchor behindDoc="1"><wp:positionH relativeFrom="page"/><wp:positionV relativeFrom="page"/><wp:wrapNone/></wp:anchor>';
    const body = new WriterAdapter(null)._normalizeImportedHtml(html, `<w:document>${anchor}${anchor}${anchor}</w:document>`).body;
    check((body.match(/data-vno-imported-watermark="1"/g) || []).length === 3, `Repeated watermark markers missing: ${body}`);
  });

  test("OOXML first-row cell widths restore imported table column proportions", () => {
    const html = '<body><table width="625"><colgroup><col width="313"><col width="313"></colgroup><tr><td>A</td><td>B</td></tr></table></body>';
    const xml = '<w:document><w:tbl><w:tr><w:tc><w:tcPr><w:tcW w:w="7130"/></w:tcPr></w:tc><w:tc><w:tcPr><w:tcW w:w="472"/></w:tcPr></w:tc></w:tr></w:tbl></w:document>';
    const body = new WriterAdapter(null)._normalizeImportedHtml(html, xml).body;
    // W30: bề rộng tuyệt đối theo OOXML (twips × 96/1440): 7130 → 475px, 472 → 31px, bảng 506px — không còn co theo
    // bề rộng LibreOffice ghi (625) vì Word vẽ đúng số twips (đo d01: cột 45,5/290,1/80,3/65,7pt).
    check(body.includes('<col width="475" data-vno-lo-width="313">') && body.includes('<col width="31" data-vno-lo-width="313">'), `Native Word column widths were not restored: ${body}`);
    check(/<table width="506" data-vno-lo-width="625" style="width: 506px;">/.test(body), `table width must be the twips sum in px (W30c: kèm width inline để table-layout: fixed có hiệu lực): ${body}`);
    check(body.includes('<td data-vno-lo-width="" width="475">A</td><td data-vno-lo-width="" width="31">B</td>'), `first-row cell widths must follow gridCol: ${body}`);
    // W30b: khi xuất trả lại width LibreOffice ghi (625 / 313) và bỏ width px + marker
    const exported = new WriterAdapter(null)._restoreLibreOfficeTableWidthsForExport(body);
    check(exported.includes('<table width="625"><colgroup><col width="313"><col width="313"></colgroup><tr><td>A</td><td>B</td></tr></table>'), `export must restore LibreOffice widths: ${exported}`);
    check(!/data-vno-lo-width/.test(exported), `marker must be removed on export: ${exported}`);
  });

  test("W30: table width 100% + col percentages from LibreOffice become absolute px from tblGrid/tblW (nested table kept apart)", () => {
    const html = '<body><table width="100%"><colgroup><col width="9"><col width="60"><col width="17"><col width="14"></colgroup>'
      + '<tr><td width="9%">1</td><td width="60%">2<table width="50"><col width="50"><tr><td>n</td></tr></table></td><td width="17%">3</td><td width="14%">4</td></tr></table></body>';
    const xml = '<w:document><w:body><w:tbl><w:tblPr><w:tblW w:w="5000" w:type="pct"/></w:tblPr><w:tblGrid><w:gridCol w:w="910"/><w:gridCol w:w="5802"/><w:gridCol w:w="1606"/><w:gridCol w:w="1314"/></w:tblGrid>'
      + '<w:tr><w:tc><w:p/></w:tc><w:tc><w:tbl><w:tblGrid><w:gridCol w:w="1000"/></w:tblGrid><w:tr><w:tc><w:p/></w:tc></w:tr></w:tbl></w:tc><w:tc><w:p/></w:tc><w:tc><w:p/></w:tc></w:tr></w:tbl>'
      + '<w:sectPr><w:pgSz w:w="11907" w:h="16839"/><w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134"/></w:sectPr></w:body></w:document>';
    const body = new WriterAdapter(null)._applyOoxmlTableColumnGeometry(html, xml);
    // Bề rộng chữ 9639 twips = 642,6px; tỉ lệ gridCol 910/5802/1606/1314 (tổng 9632) → 61/387/107/88px
    check(/<table width="643" data-vno-lo-width="100%" style="width: 643px;">/.test(body), `outer table must be page text width in px: ${body}`);
    check(body.includes('<col width="61" data-vno-lo-width="9"><col width="387" data-vno-lo-width="60"><col width="107" data-vno-lo-width="17"><col width="88" data-vno-lo-width="14">'), `outer cols must be twips → px: ${body}`);
    check(body.includes('<td width="61" data-vno-lo-width="9%">1</td><td width="387" data-vno-lo-width="60%">2<table width="67" data-vno-lo-width="50" style="width: 67px;"><col width="67" data-vno-lo-width="50">'), `outer first-row cells + nested table 1000 twips = 67px: ${body}`);
    const exported = new WriterAdapter(null)._restoreLibreOfficeTableWidthsForExport(body);
    check(exported === html, `export must give back exactly the LibreOffice HTML: ${exported}`);
  });

  test("U1: corrupt LibreOffice colgroup (7 cols with 4355px phantom cols) and bogus colspans are replaced with exact OOXML tblGrid and rowSpans", () => {
    const corruptHtml = '<body><table width="602" cellpadding="7" cellspacing="0">'
      + '<col width="105"/><col width="106"/><col width="106"/><col width="4355"/><col width="106"/><col width="4355"/><col width="105"/>'
      + '<tr valign="top"><td width="105">Cot 1</td><td width="106">Cot 2</td><td colspan="2" width="106">Cot 3</td><td colspan="2" width="106">Cot 4</td><td width="105">Cot 5</td></tr>'
      + '<tr valign="top"><td colspan="2" width="226">Merged 1-2</td><td width="106">Cot 3</td><td colspan="2" width="106">Cot 4</td><td colspan="2" width="105">Cot 5</td></tr>'
      + '</table></body>';
    const ooxml = '<w:document><w:body><w:tbl>'
      + '<w:tblPr><w:tblW w:w="9026" w:type="dxa"/></w:tblPr>'
      + '<w:tblGrid><w:gridCol w:w="1805"/><w:gridCol w:w="1805"/><w:gridCol w:w="1805"/><w:gridCol w:w="1805"/><w:gridCol w:w="1806"/></w:tblGrid>'
      + '<w:tr><w:tc><w:p><w:r><w:t>Cot 1</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>Cot 2</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>Cot 3</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>Cot 4</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>Cot 5</w:t></w:r></w:p></w:tc></w:tr>'
      + '<w:tr><w:tc><w:tcPr><w:gridSpan w:val="2"/><w:tcW w:w="3610"/></w:tcPr><w:p><w:r><w:t>Merged 1-2</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>Cot 3</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>Cot 4</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>Cot 5</w:t></w:r></w:p></w:tc></w:tr>'
      + '</w:tbl></w:body></w:document>';
    const body = new WriterAdapter(null)._applyOoxmlTableColumnGeometry(corruptHtml, ooxml);
    check(!body.includes("4355"), `Corrupt 4355px phantom column leaked into body: ${body}`);
    check(body.includes('<colgroup><col width="120"/><col width="120"/><col width="120"/><col width="120"/><col width="120"/></colgroup>'), `Colgroup must have 5 columns of 120px: ${body}`);
    check(/<table width="600" [^>]*style="[^"]*width:\s*600px;[^"]*"/.test(body), `Table width must be 600px: ${body}`);
    const row0 = body.match(/<tr\b[\s\S]*?<\/tr>/i)?.[0] || "";
    check(!row0.includes('colspan="2"'), `Row 0 cells should not have colspan="2": ${row0}`);
    const row1 = body.match(/<tr\b[\s\S]*?<\/tr>[\s\S]*?(<tr\b[\s\S]*?<\/tr>)/i)?.[1] || "";
    check(row1.includes('<td colspan="2" width="240"'), `Row 1 cell 0 must have colspan="2" width="240": ${row1}`);
    const row1OtherCells = row1.replace(/<td colspan="2"[\s\S]*?<\/td>/, "");
    check(!row1OtherCells.includes('colspan="2"'), `Row 1 trailing cells must not have bogus colspan="2": ${row1OtherCells}`);
  });

  test("Floating export emits absolute img and div while ordinary spans remain sanitized", () => {
    const adapter = new WriterAdapter(null);
    const imported = adapter._normalizeImportedHtml(HTML, OOXML).body;
    const prepared = adapter._prepareFloatingFramesForExport(imported);
    const exported = adapter._sanitizeExportHtmlForWordCompat(`${prepared}<span style="position:absolute;width:5cm">regular</span>`);
    check(/<img[^>]+style="position:absolute;left:3\.39cm;top:7\.41cm;width:13\.97cm;height:13\.018cm;[^"']*"/i.test(exported), "Image was not exported as absolute img");
    check(/<div[^>]*style="position:absolute;left:1\.94cm;top:-2\.54cm;width:12\.71cm;height:3cm;[^"']*">/i.test(exported), `Textbox was not exported as absolute div: ${exported}`);
    check(!/<span style="[^"]*(?:position|width)/i.test(exported), "Ordinary span compatibility sanitization regressed");
  });

  test("Inline images and documents without floating frames are unchanged", () => {
    const adapter = new WriterAdapter(null);
    const plain = `<body><p>Hello</p><img src="x" width="100"><table><tr><td>A</td></tr></table></body>`;
    const body = adapter._normalizeImportedHtml(plain, OOXML).body;
    check(body === `<p>Hello</p><img src="x" width="100"><table><tr><td>A</td></tr></table>`, "Plain content changed");
    check(!body.includes("data-vno-float"), "Invented a floating marker");
  });

  for (const [raw, expected] of [["10mm", 1], ["1in", 2.54], ["96px", 2.54], ["72pt", 2.54], ["-2.5cm", -2.5]]) {
    test(`Floating length conversion preserves ${raw}`, () => {
      check(new WriterAdapter(null)._cssLengthToCm(raw) === expected, `Wrong cm conversion for ${raw}`);
    });
  }

  for (const [needle, label] of [["wrapSquare", "wrap"], ["page", "horizontal origin"], ["paragraph", "vertical origin"], ['"behindDoc":true', "layer"]]) {
    test(`OOXML floating metadata reads ${label}`, () => {
      const metadata = new WriterAdapter(null)._ooxmlFloatingAnchorMetadata(OOXML);
      check(JSON.stringify(metadata).includes(needle), `Missing ${needle}`);
    });
  }

  for (const [needle, label] of [["border:none", "border"], ["background:#fff", "background"], ['data-vno-height="3"', "height"], ['data-vno-relative-v="paragraph"', "relative origin"]]) {
    test(`Floating textbox import preserves ${label}`, () => {
      const body = new WriterAdapter(null)._normalizeImportedHtml(HTML, OOXML).body;
      check(body.includes(needle), `Missing ${needle}`);
    });
  }

  for (const [kind, tag] of [["image", "<img"], ["textbox", "<div"], ["textbox", "position:absolute"]]) {
    test(`Floating ${kind} export includes ${tag}`, () => {
      const adapter = new WriterAdapter(null);
      const exported = adapter._prepareFloatingFramesForExport(adapter._normalizeImportedHtml(HTML, OOXML).body);
      check(exported.includes(tag), `Missing ${tag}`);
    });
  }

  test("Compatibility sanitizer still strips regular absolute span", () => {
    const clean = new WriterAdapter(null)._sanitizeExportHtmlForWordCompat('<span style="position:absolute;left:1cm;width:2cm;color:red">x</span>');
    check(!clean.includes("position:") && !clean.includes("width:"), "Regular span retained frame geometry");
  });

  test("Compatibility sanitizer retains exported absolute div", () => {
    const clean = new WriterAdapter(null)._sanitizeExportHtmlForWordCompat('<div style="position:absolute;left:1cm;width:2cm">x</div>');
    check(clean.includes("position:absolute") && clean.includes("width:2cm"), "Exported div lost frame geometry");
  });

  test("Textbox document converts its float paragraph to a div anchor", () => {
    const body = new WriterAdapter(null)._normalizeImportedHtml(HTML, OOXML).body;
    check(/^<div\b/i.test(body), "Float anchor did not become div");
  });

  test("Image-only document keeps group carrier page break on a real paragraph", () => {
    const html = '<body><p style="page-break-before:always"><span class="sd-abs-pos" style="position:absolute;left:1cm;top:1cm"><img src="x"></span></p></body>';
    const groupedOoxml = OOXML.replace("<wp:wrapNone/>", "<wp:wrapNone/><wpg:wgp/>");
    const body = new WriterAdapter(null)._normalizeImportedHtml(html, groupedOoxml).body;
    check(/^<p\b/i.test(body) && body.includes("page-break-before:always"), "Image-only anchor carrier lost paragraph break semantics");
  });

  test("Whole-editor snapshot detects native textbox and ordinary text edits", () => {
    const editor = {
      innerHTML: '<div class="vno-writer-body"><p>Body</p><div data-vno-float="textbox">Box</div></div>',
      querySelector() { return null; },
      querySelectorAll() { return []; }
    };
    const adapter = new WriterAdapter(editor);
    adapter._openedEditorDomHash = adapter._editorDomFingerprint();
    check(adapter._isOpenedDocumentPristine(), "Unedited editor was not pristine");
    editor.innerHTML = editor.innerHTML.replace("Box", "ZZBox");
    check(!adapter._isOpenedDocumentPristine(), "Textbox edit escaped whole-editor snapshot");
    editor.innerHTML = '<div class="vno-writer-body"><p>ZZBody</p><div data-vno-float="textbox">Box</div></div>';
    check(!adapter._isOpenedDocumentPristine(), "Ordinary text edit escaped whole-editor snapshot");
  });

  test("Whole-editor snapshot ignores accessibility and review-display state", () => {
    const editor = {
      innerHTML: '<div class="vno-writer-header" data-track-display="all"><p>Header</p></div><div class="vno-writer-body"><p>Body</p></div>',
      querySelector() { return null; },
      querySelectorAll() { return []; }
    };
    const adapter = new WriterAdapter(editor);
    adapter._openedEditorDomHash = adapter._editorDomFingerprint();
    editor.innerHTML = editor.innerHTML
      .replace(' data-track-display="all"', "")
      .replace('<div class="vno-writer-body"', '<div class="vno-writer-body" aria-readonly="false"');
    check(adapter._isOpenedDocumentPristine(), "UI-only attributes invalidated the opened-document snapshot");
    editor.innerHTML = editor.innerHTML.replace("Body", "Edited body");
    check(!adapter._isOpenedDocumentPristine(), "A text edit escaped the normalized editor snapshot");
  });

  test("Dirty state overrides an unchanged whole-editor snapshot", () => {
    const editor = { innerHTML: "<p>Body</p>" };
    const adapter = new WriterAdapter(editor);
    adapter._openedEditorDomHash = adapter._editorDomFingerprint();
    adapter.isDirty = true;
    check(!adapter._isOpenedDocumentPristine(), "Dirty document was marked pristine");
  });

  test("Export restores original page-relative geometry without canvas anchor layout", () => {
    const html = '<body><p style="page-break-before:always;margin-left:-2.54cm"><span class="sd-abs-pos" style="position:absolute;left:1cm;top:2cm;width:3cm;height:4cm"><img src="x"></span></p></body>';
    const ooxml = '<w:document><w:body><w:p><w:r><w:drawing><wp:anchor><wp:positionH relativeFrom="page"/><wp:positionV relativeFrom="page"/><wp:wrapTopAndBottom/></wp:anchor></w:drawing></w:r></w:p></w:body></w:document>';
    const adapter = new WriterAdapter(null);
    const imported = adapter._normalizeImportedHtml(html, ooxml).body;
    check(/data-vno-float-anchor[^>]*position:relative/i.test(imported), "Fixture did not exercise canvas-only relative positioning");
    check(/data-vno-float-anchor[^>]*min-height:3\.46cm/i.test(imported), "Fixture did not exercise canvas-only height reservation");
    check(/data-vno-float[^>]*left:3\.54cm/i.test(imported), `Fixture did not exercise negative-margin display compensation: ${imported}`);

    const body = {
      innerHTML: imported,
      querySelector() { return null; },
      querySelectorAll() { return []; }
    };
    const exported = new WriterAdapter(body)._contentForExport();
    check(/<img[^>]*style="[^"]*left:1cm;top:2cm;/i.test(exported), `Export did not restore LibreOffice geometry: ${exported}`);
    check(!/data-vno-float-anchor[^>]*\b(?:min-height|position)\s*:/i.test(exported), `Canvas-only anchor layout leaked into export: ${exported}`);
    check(/data-vno-float-anchor[^>]*\bpage-break-before\s*:\s*always/i.test(exported), "Carrier break metadata was stripped from export");
  });

  test("R2 (a): FrameN with matched text is moved into paragraph containing anchor image k", () => {
    const html = '<body><p><span class="sd-abs-pos" style="position:absolute;left:0cm;top:0cm;width:10cm;height:10cm"><img name="Shape1" src="img1"></span><span id="Frame99" style="position:absolute;top:5cm;left:1cm;width:8cm"><p>Text for anchor 1</p></span></p><p style="page-break-before:always"><span class="sd-abs-pos" style="position:absolute;left:0cm;top:0cm;width:10cm;height:10cm"><img name="Shape2" src="img2"></span></p></body>';
    const ooxml = `<w:document><w:body>
      <w:p><w:r><w:drawing><wp:anchor><wp:positionH relativeFrom="page"/><wp:positionV relativeFrom="page"/><wp:wrapNone/><wpg:wgp><wpg:grpSpPr/></wpg:wgp></wp:anchor></w:drawing></w:r></w:p>
      <w:p><w:r><w:drawing><wp:anchor><wp:positionH relativeFrom="page"/><wp:positionV relativeFrom="page"/><wp:wrapNone/><wpg:wgp><wpg:grpSpPr/>
        <wps:wsp><w:txbxContent><w:p><w:r><w:t>Text for anchor 1</w:t></w:r></w:p></w:txbxContent><a:off x="0" y="0"/><a:ext cx="1000" cy="1000"/></wps:wsp>
      </wpg:wgp></wp:anchor></w:drawing></w:r></w:p>
    </w:body></w:document>`;
    const adapter = new WriterAdapter(null);
    const body = adapter._normalizeImportedHtml(html, ooxml).body;
    const parts = body.split(/page-break-before/i);
    check(parts.length === 2, "Failed to split into two pages by break");
    check(!parts[0].includes("Text for anchor 1"), "Frame99 was not removed from first paragraph");
    check(parts[1].includes("Shape2") && parts[1].includes("Text for anchor 1"), "Frame99 was not moved into paragraph of Shape2");
  });

  test("R2 (b): Page-relative container is position:relative", () => {
    const html = '<body><p><span class="sd-abs-pos" style="position:absolute;left:1cm;top:2cm;width:5cm;height:5cm"><img src="x"></span></p></body>';
    const ooxml = '<w:document><w:body><w:p><w:r><w:drawing><wp:anchor><wp:positionH relativeFrom="page"/><wp:positionV relativeFrom="page"/><wp:wrapTopAndBottom/></wp:anchor></w:drawing></w:r></w:p></w:body></w:document>';
    const adapter = new WriterAdapter(null);
    const body = adapter._normalizeImportedHtml(html, ooxml).body;
    check(/data-vno-float-anchor[^>]*\bstyle="[^"]*position:\s*relative/i.test(body), `Container must be position:relative: ${body}`);
    check(!/position:\s*static/i.test(body), `Container must not be position:static: ${body}`);
  });

  test("R2 (c): Reserve height does not exceed usable content height", () => {
    const html = '<body><p><span class="sd-abs-pos" style="position:absolute;left:0cm;top:0cm;width:21cm;height:40cm"><img src="huge"></span></p></body>';
    const ooxml = '<w:document><w:body><w:p><w:r><w:drawing><wp:anchor><wp:positionH relativeFrom="page"/><wp:positionV relativeFrom="page"/><wp:wrapTopAndBottom/></wp:anchor></w:drawing></w:r></w:p></w:body></w:document>';
    const adapter = new WriterAdapter(null);
    const body = adapter._normalizeImportedHtml(html, ooxml).body;
    const minHeightMatch = body.match(/min-height:\s*([\d.]+)cm/i);
    check(minHeightMatch, "min-height reserve was not generated");
    const minHeightCm = Number(minHeightMatch[1]);
    check(minHeightCm <= 24.62, `Reserve ${minHeightCm}cm exceeded usable content height ~24.62cm`);
  });

  test("R3 (a): Inline group with child textboxes wraps img in data-vno-inline-group and sets relative coordinates", () => {
    const html = '<body><p><span id="Frame1" style="position:absolute;top:0cm;left:0cm;width:2cm"><p>Inline Label</p></span></p><p><img name="Shape8" src="img_inline.png"></p></body>';
    const ooxml = `<w:document><w:body>
      <w:p><w:r><w:drawing><wp:inline>
        <wp:extent cx="3600000" cy="7200000"/>
        <wp:docPr id="1" name="Group 7735"/>
        <wpg:wgp>
          <wpg:grpSpPr>
            <a:chOff x="0" y="0"/><a:chExt cx="3600000" cy="7200000"/>
          </wpg:grpSpPr>
          <wps:wsp>
            <w:txbxContent><w:p><w:r><w:t>Inline Label</w:t></w:r></w:p></w:txbxContent>
            <a:off x="360000" y="720000"/>
            <a:ext cx="1800000" cy="360000"/>
          </wps:wsp>
        </wpg:wgp>
      </wp:inline></w:drawing></w:r></w:p>
    </w:body></w:document>`;
    const adapter = new WriterAdapter(null);
    const body = adapter._normalizeImportedHtml(html, ooxml).body;
    check(body.includes('data-vno-inline-group="0"'), `Missing data-vno-inline-group: ${body}`);
    check(/<span\b[^>]*data-vno-inline-group="0"[^>]*style="[^"]*width:\s*10cm;\s*height:\s*20cm/i.test(body), `Inline group container must have extent width/height: ${body}`);
    check(/data-vno-left="1"[^>]*data-vno-top="2"/i.test(body), `Child textbox must have local coordinates without page margins: ${body}`);
    check(/left:\s*1cm;\s*top:\s*2cm/i.test(body), `Child textbox must have local CSS positioning: ${body}`);
    check(!/top:\s*-2\.54cm/i.test(body), `Child textbox must not have negative margin offset: ${body}`);
    // Check that Frame1 was removed from first paragraph
    const pParts = body.split(/<\/p>/i);
    check(!pParts[0].includes("Inline Label"), `Child textbox was not removed from initial paragraph: ${pParts[0]}`);
    check(pParts[1].includes("data-vno-inline-group") && pParts[1].includes("Inline Label"), `Child textbox was not moved into inline group container: ${pParts[1]}`);
  });

  test("R3 (a2): Plain <img name=ShapeN> with only a wp:anchor group behind it becomes a floating raster, not an inline group", () => {
    // d06.docx 2026-09-15: LibreOffice exports wrapNone anchored groups as bare <img name="Shape2" align="left">
    // (no sd-abs-pos); treating them as inline groups made the carrier 106-216px tall -> canvas 5 pages, Word 3.
    const html = '<body><p>Neo<img name="Shape2" align="left" hspace="1" vspace="1" width="710" height="106" src="g.png"></p><p>Sau</p></body>';
    const ooxml = `<w:document><w:body>
      <w:p><w:r><w:drawing><wp:anchor behindDoc="0">
        <wp:positionH relativeFrom="page"><wp:posOffset>720000</wp:posOffset></wp:positionH>
        <wp:positionV relativeFrom="page"><wp:posOffset>1440000</wp:posOffset></wp:positionV>
        <wp:extent cx="6761000" cy="1011000"/><wp:wrapNone/>
        <wp:docPr id="1" name="Group 368"/>
        <wpg:wgp><wpg:grpSpPr><a:chOff x="0" y="0"/><a:chExt cx="6761000" cy="1011000"/></wpg:grpSpPr></wpg:wgp>
      </wp:anchor></w:drawing></w:r></w:p>
    </w:body></w:document>`;
    const body = new WriterAdapter(null)._normalizeImportedHtml(html, ooxml).body;
    check(!/data-vno-inline-group/.test(body), `Anchored group must not be an inline group: ${body}`);
    check(/<span\b[^>]*data-vno-float="image"[^>]*data-vno-relative-v="page"[^>]*style="position:absolute;/i.test(body), `Anchored group must be an absolute floating raster with page origin: ${body}`);
    check(/name="Shape2"/.test(body), `Raster img must survive: ${body}`);
  });

  test("R3 (b): _alignPageRelativeFloats aligns page-relative floats against their page start top in 2-page DOM", () => {
    // Page 1: block 0 (offsetTop = 0)
    // Gap: auto-gap (offsetTop = 800)
    // Page 2: block 1 (container with data-vno-float-anchor, offsetTop = 880, start = 850)
    const mockFloat = {
      style: { top: "" },
      dataset: { vnoTop: "0.2", vnoRelativeV: "page" },
      getAttribute(k) {
        if (k === "data-vno-top") return this.dataset.vnoTop;
        if (k === "data-vno-relative-v") return this.dataset.vnoRelativeV;
        if (k === "data-vno-float-id") return "7";
        return null;
      },
      closest(sel) { return sel === "[data-vno-float-anchor]" ? mockContainer : null; }
    };
    const mockContainer = {
      offsetTop: 880,
      parentElement: null,
      getAttribute(k) { return k === "data-vno-float-anchor" ? "" : null; }
    };
    const mockBlock0 = {
      offsetTop: 0,
      classList: { contains: () => false },
      getAttribute: () => "",
      parentElement: null
    };
    const mockGap = {
      offsetTop: 800,
      classList: { contains: (c) => c === "vno-page-auto-gap" },
      getAttribute: (k) => k === "data-vno-auto-page-gap" ? "true" : null,
      parentElement: null
    };
    const mockBlock1 = {
      offsetTop: 850,
      classList: { contains: () => false },
      getAttribute: () => "",
      parentElement: null
    };
    mockContainer.parentElement = mockBlock1;

    const mockBody = {
      children: [mockBlock0, mockGap, mockBlock1],
      querySelectorAll(sel) {
        if (sel.includes("[data-vno-float]")) return [mockFloat];
        return [];
      }
    };
    mockBlock0.parentElement = mockBody;
    mockGap.parentElement = mockBody;
    mockBlock1.parentElement = mockBody;

    const adapter = new WriterAdapter(null);
    let appliedCss = null;
    adapter._applyLiveFloatStylesheet = (css) => { appliedCss = css; };
    adapter._alignPageRelativeFloats(mockBody);

    // marginTopCm = 2.0 (default margin: 20mm)
    // wantPx = (0.2 - 2.0) * 96 / 2.54 = -68.03px
    // pageTop for mockBlock1 = 850
    // deltaPx = container.offsetTop (880) - pageTop (850) = 30px
    // expected top = -68.03 - 30 = -98.03px, delivered through a stylesheet
    // rule (never element.style, which would dirty the document).
    check(mockFloat.style.top === "", `element.style must stay untouched, got ${mockFloat.style.top}`);
    check(appliedCss !== null && appliedCss.includes('[data-vno-float-id="7"]{top:-98.03px !important;}'),
      `Expected stylesheet rule for float 7 at -98.03px, got ${appliedCss}`);
  });

  test("R3 (c): _prepareFloatingFramesForExport restores data-vno-top/left and drops the div carrier page break onto an empty paragraph", () => {
    const html = '<body><div data-vno-float-anchor style="position:relative;min-height:5cm;page-break-before:always"><span data-vno-float="textbox" data-vno-float-id="3" data-vno-left="2" data-vno-top="0.2" data-vno-width="5" data-vno-height="3" style="position:absolute;top:-118.44px;left:100px;width:5cm;height:3cm">Hello</span></div></body>';
    const adapter = new WriterAdapter(null);
    const exported = adapter._prepareFloatingFramesForExport(html);
    check(!exported.includes("-118.44px"), `Live-aligned top leaked into export: ${exported}`);
    check(!exported.includes("100px"), `Live-aligned left leaked into export: ${exported}`);
    check(/top:0\.2cm/i.test(exported), `Original data-vno-top was not restored: ${exported}`);
    check(/left:2cm/i.test(exported), `Original data-vno-left was not restored: ${exported}`);
    check(/<p style="page-break-before:always;break-before:page;margin:0;"><\/p><div data-vno-float-anchor style="[^"]*"/.test(exported),
      `Page break must move to an empty paragraph before the div carrier: ${exported}`);
    check(!/<div[^>]*page-break-before/.test(exported), `Div carrier must not keep the page break: ${exported}`);
  });

  test("Text box is placed at its own anchor, and does not cover or split the paragraph", () => {
    const run = (name, text) => `<w:drawing><wp:anchor><wp:positionH relativeFrom="column"><wp:posOffset>3600000</wp:posOffset></wp:positionH><wp:positionV relativeFrom="paragraph"><wp:posOffset>360000</wp:posOffset></wp:positionV><wp:extent cx="1800000" cy="720000"/><wp:wrapNone/><wp:docPr id="1" name="${name}"/><wps:wsp><wps:spPr><a:prstGeom prst="rect"/></wps:spPr><wps:txbx><w:txbxContent><w:p><w:r><w:t>${text}</w:t></w:r></w:p></w:txbxContent></wps:txbx><wps:bodyPr/></wps:wsp></wp:anchor></w:drawing>`;
    const picture = '<w:drawing><wp:anchor><wp:positionH relativeFrom="page"/><wp:positionV relativeFrom="paragraph"/><wp:docPr id="2" name="Logo"/><pic:pic/></wp:anchor></w:drawing>';
    const xml = `<w:body><w:p>${run("Hop 1", "chữ hộp")}</w:p><w:p>${picture}</w:p></w:body>`;
    const html = '<p>Đ<img src="g" name="Shape1" align="left" width="189" height="76">\n<span id="Frame1" dir="ltr" style="float: left; width: 1.97in; border: none; padding: 0in; background: #ffffff"><p>\n\tchữ hộp</p>\n</span>oạn văn</p>'
      + '<p><span class="sd-abs-pos" style="position:absolute;left:5cm;top:1cm;width:3cm"><img src="x" name="Logo"></span>Ảnh</p>';
    const adapter = new WriterAdapter(null);
    const out = adapter._preserveImportedFloatingFrames(html, xml, { margins: { left: 30, top: 20 } });
    const box = out.match(/<span data-vno-float="textbox"[^>]*>/)?.[0] || "";
    check(box.includes('data-vno-source-anchor="0"'), `Box not tied to its anchor: ${box}`);
    check(/style="position:absolute;left:10cm;top:1cm;width:5cm;min-height:2cm;/.test(box), `Box not at its anchor: ${box}`);
    check(box.includes("background:transparent") && !box.includes("#ffffff"), `Box must not cover text: ${box}`);
    check(!/<\/span>\n<span data-vno-float="textbox"/.test(out), "Layout newline left inside a word");
    // Hộp thứ hai trong cùng đoạn: LibreOffice xuống dòng cả trước ảnh nền, ngay giữa từ.
    const frame = (n, text, before = "") => `${before}<img src="g" name="Shape${n}" align="left" width="9" height="9">\n<span id="Frame${n}" style="float: left; width: 1in"><p>\n\t${text}</p>\n</span>`;
    const two = adapter._preserveImportedFloatingFrames(
      `<p>B${frame(1, "hộp một")}áo cáo h${frame(2, "hộp hai", "\n")}ết và\nhết</p>`,
      `<w:body><w:p>${run("A", "hộp một")}<w:r><w:t>Báo cáo </w:t></w:r>${run("B", "hộp hai")}<w:r><w:t>hết và hết</w:t></w:r></w:p></w:body>`,
      { margins: { left: 30, top: 20 } });
    const words = two.replace(/<p>\s*hộp (?:một|hai)<\/p>\s*/g, "").replace(/<[^>]+>/g, "").replace(/\s+/g, " ").trim();
    check(words === "Báo cáo hết và hết", `Words were cut around the boxes: ${words}`);
    check(/data-vno-relative-h="page"[^>]*left:2cm/.test(out), `Named picture took another anchor: ${out}`);
    check(adapter._ooxmlImportedBasicShapes(xml).length === 0, "A text box must not get an extra shape drawn over it");
  });

  test("Imported rectangle without a declared fill stays unfilled", () => {
    const shape = (spPr) => new WriterAdapter(null)._ooxmlImportedBasicShapes(
      `<w:p><wp:anchor><wp:extent cx="1" cy="1"/><wps:wsp><wps:spPr><a:prstGeom prst="rect"/>${spPr}</wps:spPr></wps:wsp></wp:anchor></w:p>`
    )[0];
    check(shape("").fill === "none" && shape("").stroke === "none", "Undeclared fill was painted");
    check(shape("<a:noFill/><a:ln><a:noFill/></a:ln>").fill === "none", "noFill was painted");
    const full = shape('<a:solidFill><a:srgbClr val="FFF2CC"/></a:solidFill><a:ln><a:solidFill><a:srgbClr val="C00000"/></a:solidFill></a:ln>');
    check(full.fill === "#FFF2CC" && full.stroke === "#C00000", `Declared colours lost: ${JSON.stringify(full)}`);
  });

  test("Picture in front of text keeps its column offset when LibreOffice drops it", () => {
    const xml = '<w:body><w:p><wp:anchor><wp:positionH relativeFrom="column"><wp:posOffset>1440000</wp:posOffset></wp:positionH><wp:positionV relativeFrom="paragraph"><wp:posOffset>360000</wp:posOffset></wp:positionV><wp:extent cx="720000" cy="360000"/>WRAP<wp:docPr id="1" name="Ảnh 1"/><pic:pic/></wp:anchor></w:p></w:body>';
    const html = '<p><img src="x" name="Ảnh 1" align="left" width="76" height="38" border="0"/>Chữ</p>';
    const open = (wrap) => new WriterAdapter(null)._preserveImportedFloatingFrames(html, xml.replace("WRAP", wrap), { margins: { left: 30, top: 20 } });
    const free = open("<wp:wrapNone/>");
    check(/data-vno-float="image"[^>]*style="position:absolute;left:4cm;top:1cm;width:2cm;height:1cm;/.test(free), `Offset lost: ${free}`);
    check(!/align=/.test(free), `Alignment hint must go: ${free}`);
    check(open('<wp:wrapSquare wrapText="bothSides"/>') === html, "Text must keep flowing around a square-wrapped picture");
  });

  test("Spaces around an inline picture follow the source, not LibreOffice's line breaks", () => {
    const open = (left, right, html) => new WriterAdapter(null)._preserveImportedFloatingFrames(
      `<p>${html}</p>`,
      `<w:body><w:p><w:r><w:t>nước 8.1${left}</w:t></w:r><w:r><w:drawing><wp:inline><a:x/></wp:inline></w:drawing></w:r><w:r><w:t>${right}thẩm ty</w:t></w:r></w:p></w:body>`,
      { margins: { left: 30, top: 20 } }).replace(/<img[^>]*>/, "[]").replace(/<[^>]+>/g, "");
    const image = '<img src="x" name="Picture 1" align="bottom" width="9" height="9">';
    const cases = [
      ["", "", `nước 8.1\n${image}\nthẩm ty`],
      ["  ", "", `nước 8.1  \n${image}\nthẩm ty`],
      ["", " ", `nước 8.1\n${image}\nthẩm ty`],
      ["  ", "", `<b>nước 8.1 \n</b>\n${image}\nthẩm ty`]
    ];
    for (const [left, right, html] of cases) {
      const out = open(left, right, html);
      check(out === `nước 8.1${left}[]${right}thẩm ty`, `Wrong spaces: ${JSON.stringify([left, right, out])}`);
    }
  });

  test("Text box anchored to a margin keeps its own background picture and anchor", () => {
    const xml = '<w:body><w:p><w:r><w:t>số </w:t></w:r><wp:anchor><wp:positionH relativeFrom="margin"><wp:posOffset>1080000</wp:posOffset></wp:positionH><wp:positionV relativeFrom="paragraph"><wp:posOffset>540000</wp:posOffset></wp:positionV><wp:extent cx="1440000" cy="540000"/><wp:wrapNone/><wp:docPr id="1" name="Hộp 1"/><wps:wsp><wps:spPr/><wps:txbx><w:txbxContent><w:p><w:r><w:t>hộp</w:t></w:r></w:p></w:txbxContent></wps:txbx></wps:wsp></wp:anchor><w:r><w:t>đường</w:t></w:r></w:p></w:body>';
    const html = '<p>số <span class="sd-abs-pos" style="position: absolute; top: 0.59in; left: 1.18in; width: 151px"><img src="g" name="Shape1" align="left" width="151" height="57">\n</span><span id="Frame1" style="position: absolute; top: 0in; left: 0in; width: 1.58in"><p>\n\thộp</p>\n</span>đường\n</p>';
    const out = new WriterAdapter(null)._preserveImportedFloatingFrames(html, xml, { margins: { left: 30, top: 20 } });
    const box = out.match(/<span data-vno-float="textbox"[^>]*>/)?.[0] || "";
    check(/data-vno-source-anchor="0"/.test(box) && /style="position:absolute;left:3cm;top:1.5cm;width:4cm;/.test(box), `Box not at its anchor: ${box}`);
  });

  test("Tabs of imported paragraphs are written as tab characters, layout line breaks as spaces", () => {
    const tab = '<span class="vno-tab-character" data-vno-tab-character="true" style="display:inline-block;width:40px">\t</span>';
    const out = new WriterAdapter(null)._tabCharactersForExport(`<p data-vno-pfx="pst=-">Họ\ntên${tab}Phòng</p><p>không tab</p>`);
    check(/<p[^>]*white-space:\s*pre-wrap[^>]*>Họ tên<span[^>]*>\t<\/span>Phòng<\/p>/.test(out), `Tab lost: ${out}`);
    const tidy = (html) => new WriterAdapter(null)._tabCharactersForExport(html);
    check(tidy("<p><b>một </b>hết.\n</p>") === "<p><b>một </b>hết.</p>", "Layout newline before </p> becomes an extra space");
    check(tidy("<p>hết. <b>x \n</b>\n</p>") === "<p>hết. <b>x </b></p>", "Real trailing space must stay");
    check(tidy('<p data-vno-pfx="pst=-">số 5.0 \nđường\n ba\nhết</p>') === '<p data-vno-pfx="pst=-">số 5.0  đường  ba\nhết</p>', "Two spaces split by a line break must stay two");
    check(tidy("<p><br/>\n\n</p>") === "<p><br/>\n\n</p>", "Empty paragraph must not change");
    check(out.endsWith("<p>không tab</p>") && !out.includes("width:40px"), `Untouched parts changed: ${out}`);
  });

  test("Enter after a paragraph that starts a page does not start another page", () => {
    const element = (style, extra = {}, previousElementSibling = null) => {
      const attrs = { style, ...extra };
      const el = { nodeType: 1, previousElementSibling, attrs, closest: () => el, getAttribute: (n) => attrs[n] ?? null, hasAttribute: (n) => n in attrs, setAttribute: (n, v) => { attrs[n] = v; } };
      return el;
    };
    const run = (extra, previousStyle) => {
      const block = element("margin: 0; page-break-before: always", extra, element(previousStyle));
      const adapter = new WriterAdapter(null);
      adapter.bodyDom = { contains: () => true };
      adapter._dropClonedPageBreak({ anchorNode: block });
      return block.attrs.style;
    };
    check(run({}, "page-break-before: always") === "margin: 0;", "Cloned page break stayed");
    check(run({}, "margin: 0").includes("always"), "A real page break was removed");
    check(run({ "data-vno-flow-page-before": "1" }, "page-break-before: always").includes("always"), "The user's own setting was removed");
  });

  return results;
}
