/**
 * Unit Tests — Host tài liệu di động (iOS/iPadOS): chuyển OOXML → định dạng nhập của app, cổng lưu
 * (IOS-SAVE-ENABLE-2811: cổng MỞ, lưu thật), dựng delta lưu (save-model), khớp danh sách phương thức của preload.
 */

import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { SheetAdapter } from "../../adapters/libreoffice/sheet/sheet-adapter.js";
import { SlidesAdapter } from "../../adapters/libreoffice/slides/slides-adapter.js";
import { docReadToHtml, sheetsToFods, slidesToFodp, parseCellRef } from "../../platform/mobile/ooxml-view-model.js";
import { evaluateSaveGate, EDIT_KINDS } from "../../platform/mobile/save-gate.js";
import { buildSaveDelta, parseFods, parseDocBlocks, parseFodp } from "../../platform/mobile/save-model.js";
import { createMobileDocumentHost } from "../../platform/mobile/mobile-document-host.js";

const root = new URL("../../", import.meta.url);
const gateConfig = JSON.parse(readFileSync(fileURLToPath(new URL("platform/mobile/save-gate.json", root)), "utf8"));

class MockGrid {
  constructor() { this.resetToBlank(); this.cols = ["A", "B", "C", "D"]; this.rowCount = 10; }
  get cellsData() { return this.sheetsData[this.activeSheet]; }
  resetToBlank(name = "Trang tính 1") { this.sheets = [name]; this.activeSheet = name; this.sheetsData = { [name]: new Map() }; }
  addSheet(name) { if (!this.sheets.includes(name)) this.sheets.push(name); this.sheetsData[name] ||= new Map(); this.activeSheet = name; return name; }
  switchSheet(name) { return this.addSheet(name), true; }
  setCellValue(col, row, val) { this.cellsData.set(`${col}${row}`, { val, formula: "", style: {} }); }
  selectCell() {}
  updateStatus() {}
}

function fakeEngine({ commits, saves }) {
  const docs = {
    "/docs/Báo cáo.docx": { kind: "docx" },
    "/docs/Bảng.xlsx": { kind: "xlsx", sheets: [{ name: "Dữ liệu", kind: "worksheet", state: "visible" }] },
    "/docs/Trình bày.pptx": { kind: "pptx", slides: 1 }
  };
  return async (handler, payload) => {
    if (handler === "mobileFiles") {
      if (payload.op === "saveCommit" || payload.op === "saveAsCommit") { commits.push(payload); return { ok: true, path: payload.path || "/docs/new.docx", backup: (payload.path || "") + ".bak" }; }
      if (payload.op === "discardStage") return { ok: true };
      if (payload.op === "pending") return { ok: true, path: "/docs/Báo cáo.docx" };
      return { ok: true };
    }
    const { op, args } = payload;
    if (op === "open") return { ok: true, result: { handle: "h1", ...docs[args.path] } };
    if (op === "doc.read") return { ok: true, result: { total: 1, tables: [], paragraphs: [{ index: 0, text: "Xin chào Việt Nam", runs: [{ text: "Xin chào Việt Nam", bold: true }] }] } };
    if (op === "sheet.readRows") return { ok: true, result: { cells: [{ ref: "A1", value: { t: "s", v: "Tên" } }, { ref: "B2", value: { t: "n", v: 42 } }] } };
    if (op === "slide.read") return { ok: true, result: { index: 0, title: "Kế hoạch 2027", notes: "Ghi chú gốc", shapes: [{ name: "T", kind: "shape", placeholder: "title", text: "Kế hoạch 2027" }] } };
    if (op === "docx.save" || op === "xlsx.save" || op === "pptx.save") { saves.push({ op, args }); return { ok: true, result: { ok: true, changedParts: ["word/document.xml"], unsupported: [] } }; }
    if (op === "close") return { ok: true, result: {} };
    return { ok: false, error: { code: "op", message: op } };
  };
}

export async function runMobileDocumentHostTests() {
  const results = [];
  const test = async (name, fn) => {
    try { await fn(); results.push({ name, pass: true }); } catch (err) { results.push({ name, pass: false, error: err.message }); }
  };

  await test("Mobile: docReadToHtml giữ tiếng Việt, đậm, tiêu đề, căn giữa và escape XML", () => {
    const html = docReadToHtml({
      paragraphs: [
        { index: 0, text: "BÁO CÁO", style: "Heading1", alignment: "center", runs: [{ text: "BÁO CÁO", bold: true }] },
        { index: 1, text: "a < b & c", runs: [{ text: "a < b & c", italic: true, color: "FF0000", fontSize: 14 }] }
      ],
      tables: [[["Ô 1", "Ô 2"]]]
    });
    if (!html.includes('<h1 data-vno-ooxml-index="0" style="text-align:center"><strong>BÁO CÁO</strong></h1>')) throw new Error(html);
    if (!html.includes("<em><span style=\"color:#FF0000;font-size:14pt\">a &lt; b &amp; c</span></em>")) throw new Error(html);
    if (!html.includes("<td>Ô 1</td><td>Ô 2</td>")) throw new Error("mất bảng");
  });

  await test("Mobile: sheetsToFods nạp được bằng SheetAdapter.loadFromFods (2 sheet, chuỗi, số, ô cách quãng)", () => {
    const fods = sheetsToFods([
      { name: "Dữ liệu", cells: [{ ref: "A1", value: { t: "s", v: "Tên hàng" } }, { ref: "C3", value: { t: "n", v: 1250.5 } }] },
      { name: "Tổng hợp", cells: [{ ref: "B2", value: { t: "s", v: "Nguyễn Văn An" } }] }
    ]);
    const grid = new MockGrid();
    if (!new SheetAdapter(grid).loadFromFods(fods)) throw new Error("loadFromFods trả false");
    if (grid.sheets.join("|") !== "Dữ liệu|Tổng hợp") throw new Error(`sheet: ${grid.sheets.join("|")}`);
    const first = grid.sheetsData["Dữ liệu"];
    if (first.get("A1")?.val !== "Tên hàng") throw new Error(`A1=${first.get("A1")?.val}`);
    if (Number(first.get("C3")?.val) !== 1250.5) throw new Error(`C3=${first.get("C3")?.val}`);
    if (first.has("B1") && first.get("B1").val !== "") throw new Error("ô trống bị lệch");
    if (grid.sheetsData["Tổng hợp"].get("B2")?.val !== "Nguyễn Văn An") throw new Error("sheet 2 sai");
    if (parseCellRef("AB12").col !== 28) throw new Error("parseCellRef sai");
    const dated = sheetsToFods([{ name: "N", cells: [{ ref: "A1", isDate: true, value: { t: "n", v: 46318 } }] }]);
    if (!dated.includes('office:date-value="2026-10-23"')) throw new Error("ô ngày không thành date");
  });

  await test("Mobile: slidesToFodp nạp được bằng SlidesAdapter.parseFodp (tiêu đề, thân, ghi chú)", () => {
    const fodp = slidesToFodp([
      { index: 0, title: "Kế hoạch", notes: "Chào mừng quý vị", shapes: [
        { name: "Tiêu đề 1", placeholder: "ctrTitle", text: "Kế hoạch kinh doanh 2027" },
        { name: "Phụ đề 2", placeholder: "subTitle", text: "Công ty TNHH 3T\nTháng 10/2026" }
      ] },
      { index: 1, shapes: [{ name: "Bảng", table: [["A", "B"]] }] }
    ]);
    const parsed = new SlidesAdapter(null).parseFodp(fodp);
    if (parsed.length !== 2) throw new Error(`số slide ${parsed.length}`);
    if (parsed[0].title !== "Kế hoạch kinh doanh 2027") throw new Error(`title ${parsed[0].title}`);
    if (!parsed[0].body.includes("Công ty TNHH 3T") || !parsed[0].body.includes("Tháng 10/2026")) throw new Error(`body ${parsed[0].body}`);
    if (!String(parsed[0].notes || "").includes("Chào mừng quý vị")) throw new Error(`notes ${parsed[0].notes}`);
    if (!`${parsed[1].title}\n${parsed[1].body}`.includes("A\tB")) throw new Error("bảng slide 2 mất chữ");
  });

  await test("Mobile: cổng lưu theo save-gate.json hiện tại MỞ cho 3 loại sửa đã bật (IOS-SAVE-ENABLE-2811)", () => {
    for (const kind of Object.values(EDIT_KINDS)) {
      const d = evaluateSaveGate(gateConfig, kind);
      if (!d.allowed) throw new Error(`cổng đóng cho ${kind}: ${d.reason}`);
    }
    if (gateConfig.gates.Q77B.status !== "PASS" || gateConfig.gates.M2b.status !== "PASS") throw new Error("save-gate.json chưa ghi PASS");
    if (gateConfig.sizeLimitBytes !== 0) throw new Error("vẫn còn giới hạn kích thước");
  });

  await test("Mobile: cổng từ chối loại sửa không nằm trong clearedEditKinds hoặc thiếu PASS", () => {
    const both = { gates: { Q77B: { status: "PASS" }, M2b: { status: "PASS" } }, clearedEditKinds: ["xlsx.cellValue"] };
    if (!evaluateSaveGate(both, "xlsx.cellValue").allowed) throw new Error("đáng lẽ mở");
    if (evaluateSaveGate(both, "docx.paragraphText").allowed) throw new Error("loại chưa bật vẫn mở");
    if (evaluateSaveGate({ ...both, gates: { Q77B: { status: "PASS" } } }, "xlsx.cellValue").allowed) throw new Error("thiếu M2b vẫn mở");
    if (evaluateSaveGate(null, "xlsx.cellValue").allowed) throw new Error("không có cấu hình vẫn mở");
  });

  await test("Mobile: host mở DOCX/XLSX/PPTX qua engine và trả định dạng nhập của từng app", async () => {
    const host = createMobileDocumentHost({ native: fakeEngine({ commits: [], saves: [] }), gateConfig, onStatus: () => {} });
    const doc = await host.open_document_dialog("writer");
    if (doc.status !== "ok" || !doc.content.includes("<strong>Xin chào Việt Nam</strong>") || doc.fileName !== "Báo cáo.docx") throw new Error(JSON.stringify(doc).slice(0, 200));
    if (doc.viewOnly !== false) throw new Error("không còn chỉ-xem");
    const sheet = await host.open_document_dialog("sheet", "/docs/Bảng.xlsx");
    if (sheet.status !== "ok" || !sheet.content.includes('table:name="Dữ liệu"') || !sheet.content.includes('office:value="42"')) throw new Error("xlsx sai");
    const slides = await host.open_document_dialog("slides", "/docs/Trình bày.pptx");
    if (slides.status !== "ok" || !slides.content.includes("Kế hoạch 2027")) throw new Error("pptx sai");
    const wrong = await host.open_document_dialog("writer", "/docs/Bảng.xlsx");
    if (wrong.status !== "error" || !wrong.message.includes("Sheet")) throw new Error("sai loại tệp không báo lỗi");
  });

  await test("Mobile: Lưu ô Sheet đã sửa → gọi engine xlsx.save + saveCommit, báo changedParts", async () => {
    const commits = [], saves = [];
    const host = createMobileDocumentHost({ native: fakeEngine({ commits, saves }), gateConfig, onStatus: () => {} });
    const sheet = await host.open_document_dialog("sheet", "/docs/Bảng.xlsx");
    const edited = sheet.content.replace('office:value="42"', 'office:value="99"').replace(">42<", ">99<");
    const r = await host.save_document_in_place(edited, "sheet", "/docs/Bảng.xlsx");
    if (r.status !== "ok") throw new Error(JSON.stringify(r));
    if (saves[0]?.op !== "xlsx.save") throw new Error("không gọi xlsx.save");
    const cells = saves[0].args.delta.cells || [];
    if (!cells.some((c) => c.ref === "B2" && Number(c.value) === 99)) throw new Error("delta thiếu B2=99: " + JSON.stringify(cells));
    if (!commits.length) throw new Error("không gọi saveCommit");
    if (!(r.changedParts || []).length) throw new Error("thiếu changedParts");
  });

  await test("Mobile: lưu không có thay đổi → không gọi engine, báo noChange", async () => {
    const commits = [], saves = [];
    const host = createMobileDocumentHost({ native: fakeEngine({ commits, saves }), gateConfig, onStatus: () => {} });
    const sheet = await host.open_document_dialog("sheet", "/docs/Bảng.xlsx");
    const r = await host.save_document_in_place(sheet.content, "sheet", "/docs/Bảng.xlsx");
    if (r.status !== "ok" || !r.noChange) throw new Error(JSON.stringify(r));
    if (saves.length || commits.length) throw new Error("đáng lẽ không ghi gì");
  });

  await test("Mobile: sửa chữ KHUNG NỘI DUNG slide → báo dropped, KHÔNG ghi (trung thực)", async () => {
    const commits = [], saves = [];
    const host = createMobileDocumentHost({ native: fakeEngine({ commits, saves }), gateConfig, onStatus: () => {} });
    const slides = await host.open_document_dialog("slides", "/docs/Trình bày.pptx");
    // Slide mẫu không có khung nội dung → thêm chữ vào text-box thứ 2 (body) để mô phỏng sửa body.
    const edited = slides.content.replace("<draw:text-box><text:p></text:p></draw:text-box>", "<draw:text-box><text:p>Nội dung mới</text:p></draw:text-box>");
    const r = await host.save_document_in_place(edited, "slides", "/docs/Trình bày.pptx");
    if (r.status !== "error" || !/khung nội dung/.test(r.message)) throw new Error(JSON.stringify(r));
    if (saves.length || commits.length) throw new Error("đáng lẽ không ghi gì khi chỉ có thay đổi dropped");
  });

  await test("Mobile: save-model dựng đúng delta cho 3 định dạng", () => {
    // XLSX: giá trị + công thức.
    const baseFods = sheetsToFods([{ name: "S1", cells: [{ ref: "A1", value: { t: "s", v: "x" } }, { ref: "B1", value: { t: "n", v: 1 } }] }]);
    const curFods = baseFods.replace(">x<", ">y<").replace('office:value-type="string"><text:p>x', 'office:value-type="string"><text:p>y');
    const xd = buildSaveDelta("sheet", baseFods, curFods);
    if (!xd.delta.cells?.some((c) => c.ref === "A1" && c.value === "y")) throw new Error("xlsx delta sai: " + JSON.stringify(xd));
    if (parseFods(baseFods).byName.get("S1").get("B1").value !== 1) throw new Error("parseFods số sai");
    // DOCX: chữ đoạn.
    const baseHtml = docReadToHtml({ paragraphs: [{ index: 0, text: "Alpha" }, { index: 1, text: "Beta" }], tables: [] });
    const curHtml = baseHtml.replace("Beta", "Beta sửa");
    const dd = buildSaveDelta("writer", baseHtml, curHtml);
    if (!dd.delta.paragraphs?.some((p) => p.index === 1 && p.text === "Beta sửa")) throw new Error("docx delta sai: " + JSON.stringify(dd));
    if (parseDocBlocks(baseHtml).length !== 2) throw new Error("parseDocBlocks sai");
    // DOCX thêm đoạn → dropped, không có op đoạn.
    const added = baseHtml.replace("</body>", "<p>Gamma</p></body>");
    const da = buildSaveDelta("writer", baseHtml, added);
    if (da.changeCount !== 0 || !da.dropped.some((d) => d.kind === "docx.paragraphCount")) throw new Error("thêm đoạn phải dropped: " + JSON.stringify(da));
    // PPTX: tiêu đề + ghi chú.
    const baseFodp = slidesToFodp([{ index: 0, title: "T1", notes: "N1", shapes: [{ name: "x", placeholder: "title", text: "T1" }] }]);
    const curFodp = baseFodp.replace("T1", "T2").replace("N1", "N2");
    const pd = buildSaveDelta("slides", baseFodp, curFodp);
    if (!pd.delta.slides?.some((s) => s.op === "slide.setTitle" && s.text === "T2")) throw new Error("pptx title sai: " + JSON.stringify(pd));
    if (!pd.delta.slides?.some((s) => s.op === "slide.setNotes" && s.text === "N2")) throw new Error("pptx notes sai");
    if (parseFodp(baseFodp).length !== 1) throw new Error("parseFodp sai");
  });

  await test("Mobile: preload liệt kê đúng mọi phương thức của host (không thiếu, không thừa)", () => {
    const preload = readFileSync(fileURLToPath(new URL("platform/mobile/mobile-host-preload.js", root)), "utf8");
    const listed = JSON.parse(`[${/var METHODS = \[([\s\S]*?)\];/.exec(preload)[1]}]`).sort();
    const host = createMobileDocumentHost({ native: async () => ({}), gateConfig });
    const actual = Object.keys(host).filter((k) => typeof host[k] === "function").sort();
    if (listed.join(",") !== actual.join(",")) throw new Error(`lệch: preload=${listed.length} host=${actual.length}`);
  });

  await test("Mobile: Trợ giúp di động có đủ mục tiếng Việt (mở, sửa+lưu, phạm vi lưu), mỗi mục có bước cụ thể", () => {
    const entries = JSON.parse(readFileSync(fileURLToPath(new URL("platform/mobile/mobile-help.json", root)), "utf8"));
    const ids = entries.map((e) => e.id);
    for (const id of ["common.mobile.openFiles", "common.mobile.editSave", "common.mobile.saveCoverage", "common.mobile.viewLimits"]) {
      if (!ids.includes(id)) throw new Error(`thiếu ${id}`);
    }
    for (const e of entries) {
      if (e.app !== "common" || !e.title || !e.summary || !Array.isArray(e.steps) || e.steps.length < 3) throw new Error(`mục ${e.id} thiếu nội dung`);
    }
  });

  return results;
}
