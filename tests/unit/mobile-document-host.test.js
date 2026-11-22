/**
 * Unit Tests — Host tài liệu di động (iOS/iPadOS, IOS-1): chuyển OOXML → định dạng nhập của app, cổng lưu
 * (INBOX-MAC #16: chưa đạt Q77B + M2b thì không ghi tệp), khớp danh sách phương thức của preload.
 */

import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { SheetAdapter } from "../../adapters/libreoffice/sheet/sheet-adapter.js";
import { SlidesAdapter } from "../../adapters/libreoffice/slides/slides-adapter.js";
import { docReadToHtml, sheetsToFods, slidesToFodp, parseCellRef } from "../../platform/mobile/ooxml-view-model.js";
import { evaluateSaveGate, EDIT_KINDS } from "../../platform/mobile/save-gate.js";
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

function fakeEngine({ writes }) {
  const docs = {
    "/docs/Báo cáo.docx": { kind: "docx" },
    "/docs/Bảng.xlsx": { kind: "xlsx", sheets: [{ name: "Dữ liệu", kind: "worksheet", state: "visible" }] },
    "/docs/Trình bày.pptx": { kind: "pptx", slides: 1 }
  };
  return async (handler, payload) => {
    if (handler === "mobileFiles") {
      if (payload.op === "write") writes.push(payload);
      if (payload.op === "pending") return { ok: true, path: "/docs/Báo cáo.docx" };
      return { ok: true };
    }
    const { op, args } = payload;
    if (op === "open") return { ok: true, result: { handle: "h1", ...docs[args.path] } };
    if (op === "doc.read") return { ok: true, result: { total: 1, tables: [], paragraphs: [{ index: 0, text: "Xin chào Việt Nam", runs: [{ text: "Xin chào Việt Nam", bold: true }] }] } };
    if (op === "sheet.readRows") return { ok: true, result: { cells: [{ ref: "A1", value: { t: "s", v: "Tên" } }, { ref: "B2", value: { t: "n", v: 42 } }] } };
    if (op === "slide.read") return { ok: true, result: { index: 0, shapes: [{ name: "T", kind: "shape", placeholder: "title", text: "Kế hoạch 2027" }] } };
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

  await test("Mobile: cổng lưu theo save-gate.json hiện tại ĐÓNG cho mọi loại sửa (Q77B, M2b chưa PASS)", () => {
    for (const kind of Object.values(EDIT_KINDS)) {
      const d = evaluateSaveGate(gateConfig, kind);
      if (d.allowed) throw new Error(`cổng mở cho ${kind}`);
    }
    if (gateConfig.gates.Q77B.status === "PASS" || gateConfig.gates.M2b.status === "PASS") throw new Error("save-gate.json ghi PASS — cần bằng chứng");
  });

  await test("Mobile: cổng chỉ mở khi CẢ HAI cổng PASS và loại sửa đã qua Q77B", () => {
    const both = { gates: { Q77B: { status: "PASS" }, M2b: { status: "PASS" } }, clearedEditKinds: ["xlsx.cellValue"] };
    if (!evaluateSaveGate(both, "xlsx.cellValue").allowed) throw new Error("đáng lẽ mở");
    if (evaluateSaveGate(both, "docx.paragraphText").allowed) throw new Error("loại chưa qua Q77B vẫn mở");
    if (evaluateSaveGate({ ...both, gates: { Q77B: { status: "PASS" } } }, "xlsx.cellValue").allowed) throw new Error("thiếu M2b vẫn mở");
    if (evaluateSaveGate(null, "xlsx.cellValue").allowed) throw new Error("không có cấu hình vẫn mở");
  });

  await test("Mobile: host mở DOCX/XLSX/PPTX qua engine và trả định dạng nhập của từng app", async () => {
    const writes = [];
    const host = createMobileDocumentHost({ native: fakeEngine({ writes }), gateConfig, onViewOnly: () => {} });
    const doc = await host.open_document_dialog("writer");
    if (doc.status !== "ok" || !doc.content.includes("<strong>Xin chào Việt Nam</strong>") || doc.fileName !== "Báo cáo.docx") throw new Error(JSON.stringify(doc).slice(0, 200));
    const sheet = await host.open_document_dialog("sheet", "/docs/Bảng.xlsx");
    if (sheet.status !== "ok" || !sheet.content.includes('table:name="Dữ liệu"') || !sheet.content.includes('office:value="42"')) throw new Error("xlsx sai");
    const slides = await host.open_document_dialog("slides", "/docs/Trình bày.pptx");
    if (slides.status !== "ok" || !slides.content.includes("Kế hoạch 2027")) throw new Error("pptx sai");
    const wrong = await host.open_document_dialog("writer", "/docs/Bảng.xlsx");
    if (wrong.status !== "error" || !wrong.message.includes("Sheet")) throw new Error("sai loại tệp không báo lỗi");
  });

  await test("Mobile: Lưu / Lưu thành bị từ chối với thông báo chỉ xem, không gửi lệnh ghi xuống native", async () => {
    const writes = [];
    const seen = [];
    const host = createMobileDocumentHost({ native: fakeEngine({ writes }), gateConfig, onViewOnly: (s) => seen.push(s) });
    for (const appKind of ["writer", "sheet", "slides"]) {
      const inPlace = await host.save_document_in_place("<p>đã sửa</p>", appKind, "/docs/Báo cáo.docx");
      if (inPlace.status !== "error" || !inPlace.viewOnly || !inPlace.message.includes("chế độ chỉ xem")) throw new Error(JSON.stringify(inPlace));
      const saveAs = await host.save_document_dialog("x", appKind, "docx", "Bản sao.docx", null);
      if (saveAs.status !== "error" || !saveAs.viewOnly) throw new Error("Lưu thành không bị chặn");
    }
    if (writes.length) throw new Error(`có ${writes.length} lệnh ghi xuống native`);
    if (!seen.some((s) => s.saveAttempted)) throw new Error("thanh chỉ xem không được cập nhật");
  });

  await test("Mobile: preload liệt kê đúng mọi phương thức của host (không thiếu, không thừa)", () => {
    const preload = readFileSync(fileURLToPath(new URL("platform/mobile/mobile-host-preload.js", root)), "utf8");
    const listed = JSON.parse(`[${/var METHODS = \[([\s\S]*?)\];/.exec(preload)[1]}]`).sort();
    const host = createMobileDocumentHost({ native: async () => ({}), gateConfig });
    const actual = Object.keys(host).filter((k) => typeof host[k] === "function").sort();
    if (listed.join(",") !== actual.join(",")) throw new Error(`lệch: preload=${listed.length} host=${actual.length}`);
  });

  await test("Mobile: Trợ giúp di động có đủ 3 mục tiếng Việt, mỗi mục có bước cụ thể", () => {
    const entries = JSON.parse(readFileSync(fileURLToPath(new URL("platform/mobile/mobile-help.json", root)), "utf8"));
    const ids = entries.map((e) => e.id);
    for (const id of ["common.mobile.openFiles", "common.mobile.viewOnly", "common.mobile.viewLimits"]) {
      if (!ids.includes(id)) throw new Error(`thiếu ${id}`);
    }
    for (const e of entries) {
      if (e.app !== "common" || !e.title || !e.summary || !Array.isArray(e.steps) || e.steps.length < 3) throw new Error(`mục ${e.id} thiếu nội dung`);
    }
  });

  return results;
}
