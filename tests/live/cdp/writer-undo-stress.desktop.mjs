// Thu DAI hoan tac/lam lai Writer tren MOT tai lieu lon, nhieu cau truc.
//
// Vi sao bai nay ton tai: cac bai hoan tac truoc day chi dung doan van phang ngan roi doi
// sang bai khac, nen khong cham tới danh sach nhieu cap, bang co ham =SUM, kieu chu tron
// trong mot doan, truong (TOC/DATE/REF), chu thich cuoi trang, ghi chu, anh nhung. Ban sua
// Q82C vá `outerHTML` cua KHOI chua doan, nen rui ro thuc nam o dung nhung cau truc do.
//
// Ban co dinh: tests/fixtures/writer-stress/stress-writer-full.docx
//   2899 doan, 24 bang, 24 chu thich, 24 ghi chu, 123 truong, 2 anh, 1 muc luc, 62 trang.
//   Sinh lai bang: scripts/audit-0610/make-stress-writer-doc.ps1
//
// Hop dong duoc kiem (manh hon "dem so bai PASS"):
//   1. Moi buoc sua PHAI lam tai lieu doi (buoc khong doi gi = bao loi, khong bo qua).
//   2. Bam Ctrl+Z lien tiep phai di qua DUNG tung trang thai da ghi, theo thu tu nguoc.
//   3. Khong duoc xuat hien trang thai LA (khong khop trang thai nao da ghi) -> vá lech.
//   4. Bam Ctrl+Y lien tiep phai quay lai dung chuoi trang thai theo thu tu xuoi.
//
// Chay: $env:VNO_APP_ROOT='<cay>'; $env:VNO_CDP_LOCALAPPDATA='<ho so rieng>';
//       node --experimental-websocket tests/live/cdp/writer-undo-stress.desktop.mjs
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { launchApp } from "./session.mjs";
import { press, insertText, sleep } from "./actions.mjs";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = process.env.VNO_APP_ROOT || path.resolve(HERE, "../../..");
// VNO_STRESS_FIXTURE de chay cung ban co dinh nay tren MOT CAY MA KHAC (so truoc/sau).
const FIXTURE = process.env.VNO_STRESS_FIXTURE
  || path.join(ROOT, "tests/fixtures/writer-stress/stress-writer-full.docx");
// Phai lon hon `_typingDebounceMs` (600 ms) de moi buoc chot thanh vung lich su rieng.
const SETTLE = 800;

const results = [];
const check = (name, ok, detail = "") => {
  results.push({ name, ok: Boolean(ok) });
  console.log(`${ok ? "PASS" : "FAIL"} | ${name}${detail ? " | " + detail : ""}`);
};

const session = await launchApp("writer", {
  filePath: FIXTURE,
  localAppData: process.env.VNO_CDP_LOCALAPPDATA,
  startTimeoutMilliseconds: 600000,
  readyTimeoutMilliseconds: 600000
});
const { cdp } = session;
const ev = (expression, ms = 180000) => cdp.evaluate(expression, { awaitPromise: true, timeoutMilliseconds: ms });

// --- Chup anh GIAO DIEN: so sanh gia tri DOM khong bat duoc ke o tran, chu bi cat, de
// chong nhau. Chu du an yeu cau xem anh moi man hinh khi test, co 1366x768.
const SHOT_DIR = process.env.VNO_STRESS_SHOTS
  || path.join(process.env.TMP || process.env.TEMP || ".", "q82c-stress-shots");
fs.mkdirSync(SHOT_DIR, { recursive: true });
let shotCount = 0;
const shots = [];
async function shot(label) {
  const r = await cdp.send("Page.captureScreenshot", { format: "png", captureBeyondViewport: false });
  const name = String(++shotCount).padStart(2, "0") + "-" + label.replace(/[^\w.-]+/g, "_").slice(0, 60) + ".png";
  const file = path.join(SHOT_DIR, name);
  fs.writeFileSync(file, Buffer.from(r.result.data, "base64"));
  shots.push(file);
  return file;
}

try {
  await cdp.waitFor(
    `(()=>{const a=window.__vnoAppInstance?.adapter; return !!(a&&a.bodyDom&&a.bodyDom.innerText&&a.bodyDom.innerText.trim().length>200)})()`,
    { timeoutMilliseconds: 600000, intervalMilliseconds: 300 }
  );
  await sleep(6000);
  // Co man hinh chuan de so sanh anh giua cac lan chay (quy tac cua chu du an: 1366x768).
  await cdp.send("Emulation.setDeviceMetricsOverride",
    { width: 1366, height: 768, deviceScaleFactor: 1, mobile: false }).catch(() => {});
  await sleep(1500);

  // --- Bo khung do trong trang: chuan hoa + bam + luu lai de so ---
  // Giu HTML trong trang, chi chuyen ra ngoai ma bam: tai lieu nay vai trieu ky tu.
  await ev(`(() => {
    const a = window.__vnoAppInstance.adapter;
    window.__vnoStress = {
      states: [],
      norm() {
        const body = a.bodyDom.cloneNode(true);
        // Dai ngan trang do dan trang tu chen/xoa, va the kiem chinh ta chay khong dong bo:
        // ca hai khong phai noi dung, phai bo truoc khi so.
        body.querySelectorAll(".vno-page-auto-gap").forEach(n => n.remove());
        body.querySelectorAll('[class*="vno-spelling-"]').forEach(n => n.replaceWith(...n.childNodes));
        return body.innerHTML;
      },
      hash(s) {
        let h = 0x811c9dc5;
        for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = (h * 0x01000193) >>> 0; }
        return h.toString(16) + ":" + s.length;
      },
      snap(label) {
        const html = this.norm();
        const h = this.hash(html);
        this.states.push({ label, hash: h, html });
        return h;
      },
      probe() { const html = this.norm(); return this.hash(html); },
      // Cac vi tri sua: tim theo CAU TRUC va theo CHI SO, de phien sua rai KHAP tai lieu
      // 62 trang chu khong chi quanh may muc dau man hinh.
      pools() {
        const body = a.bodyDom;
        if (this._pools) return this._pools;
        this._pools = {
          para: [...body.querySelectorAll("p")].filter(p => p.innerText.trim().length > 60 && !p.querySelector("img,a,table")),
          li: [...body.querySelectorAll("li")],
          cell: [...body.querySelectorAll("td,th")].filter(c => c.innerText.trim().length > 0),
          heading: [...body.querySelectorAll("h1,h2,h3")],
          imgPara: [...body.querySelectorAll("img")].map(i => i.closest("p,li,div")).filter(Boolean),
          linkPara: [...body.querySelectorAll("a")].map(i => i.closest("p,li,div")).filter(Boolean)
        };
        return this._pools;
      },
      pick(which, index) {
        const pool = this.pools()[which] || [];
        if (!pool.length) return null;
        // Rai deu: lay theo ti le tren ca danh sach, khong lay chum o dau.
        const at = Math.min(pool.length - 1, Math.floor((index * pool.length) / 12) % pool.length);
        return pool[at];
      },
      dem() {
        const p = this.pools();
        return Object.fromEntries(Object.keys(p).map(k => [k, p[k].length]));
      },
      caretIn(which, index = 0, offsetFromEnd = 0) {
        const t = this.pick(which, index);
        if (!t) return "KHONG_TIM_THAY:" + which;
        const walker = document.createTreeWalker(t, NodeFilter.SHOW_TEXT);
        let last = null, first = null;
        while (walker.nextNode()) { if (!first) first = walker.currentNode; last = walker.currentNode; }
        if (!last) return "KHONG_CO_CHU:" + which;
        const node = offsetFromEnd === -1 ? first : last;
        const pos = offsetFromEnd === -1 ? 0 : Math.max(0, last.nodeValue.length - offsetFromEnd);
        const range = document.createRange();
        range.setStart(node, pos); range.collapse(true);
        const sel = getSelection(); sel.removeAllRanges(); sel.addRange(range);
        a.bodyDom.focus();
        t.scrollIntoView({ block: "center" });
        return "OK:" + which + ":" + (t.tagName || "?");
      },
      selectWordsIn(which, count, index = 0) {
        const t = this.pick(which, index);
        if (!t) return "KHONG_TIM_THAY:" + which;
        const walker = document.createTreeWalker(t, NodeFilter.SHOW_TEXT);
        const node = walker.nextNode();
        if (!node) return "KHONG_CO_CHU:" + which;
        const range = document.createRange();
        range.setStart(node, 0);
        range.setEnd(node, Math.min(node.nodeValue.length, count));
        const sel = getSelection(); sel.removeAllRanges(); sel.addRange(range);
        a.bodyDom.focus();
        t.scrollIntoView({ block: "center" });
        return "OK:" + sel.toString().slice(0, 20);
      },
      run(id) {
        return import("/platform/commands/command-bus.js")
          .then(m => m.globalCommandBus.execute(id)).then(() => "OK").catch(e => "LOI:" + e.message);
      }
    };
    return window.__vnoStress.snap("ban dau");
  })()`);

  const snap = (label) => ev(`window.__vnoStress.snap(${JSON.stringify(label)})`);
  const caret = (which, index = 0, offsetFromEnd = 0) =>
    ev(`window.__vnoStress.caretIn(${JSON.stringify(which)}, ${index}, ${offsetFromEnd})`);
  const selectWords = (which, n, index = 0) =>
    ev(`window.__vnoStress.selectWordsIn(${JSON.stringify(which)}, ${n}, ${index})`);
  const command = (id) => ev(`window.__vnoStress.run(${JSON.stringify(id)})`);
  console.log("so vi tri sua co the dung: " + await ev(`JSON.stringify(window.__vnoStress.dem())`));

  // Anh "truoc khi sua" cua tung loai cau truc: ke o bang, danh sach, tieu de, anh nhung.
  for (const [which, label] of [["cell", "bang"], ["li", "danh-sach"], ["heading", "tieu-de"], ["imgPara", "anh-nhung"], ["para", "doan-thuong"]]) {
    const r = await caret(which, 3);
    await sleep(600);
    await shot("truoc-khi-sua-" + label + (String(r).startsWith("OK") ? "" : "-KHONG_TIM_THAY"));
  }

  // ---------------------------------------------------------------------------
  // Chuoi sua DAI tren CUNG mot tai lieu, di qua moi cau truc.
  // ---------------------------------------------------------------------------
  // Phien sua DAI: 8 vong, moi vong lam viec o MOT CHO KHAC trong tai lieu (rai deu tren
  // 62 trang) va di qua moi cau truc. Gioi han so buoc duoi `maxUndoStack` (100) de con
  // kiem duoc "ve dung trang thai ban dau".
  const CAU = [
    " Cộng hòa xã hội chủ nghĩa Việt Nam, độc lập tự do hạnh phúc, năm học mới.",
    " Báo cáo tổng hợp số liệu cuối kỳ của đơn vị trực thuộc, kèm biểu mẫu.",
    " Ủy ban nhân dân phường xã hướng dẫn thực hiện nhiệm vụ chuyên môn.",
    " Nguồn thu lệ phí và ngân sách giao cho trường mầm non tiểu học."
  ];
  const steps = [];
  const VONG = 8;
  for (let v = 0; v < VONG; v++) {
    const cau = CAU[v % CAU.length];
    steps.push([`v${v} doan: go ca cau`,        async () => { await caret("para", v); await insertText(cdp, cau); }]);
    steps.push([`v${v} doan: go tiep cum nua`,  async () => { await insertText(cdp, CAU[(v + 1) % CAU.length]); }]);
    steps.push([`v${v} doan: Backspace nhieu`,  async () => { for (let i = 0; i < 12; i++) await press(cdp, "Backspace", {}, 40); }]);
    steps.push([`v${v} doan: Enter tach doan`,  async () => { await press(cdp, "Enter", {}, 200); }]);
    steps.push([`v${v} doan moi: go ca cau`,    async () => { await insertText(cdp, cau.trim()); }]);
    steps.push([`v${v} chon chu: Dam`,          async () => { await selectWords("para", 14, v); await command("writer.text.bold"); }]);
    steps.push([`v${v} chon chu: Nghieng`,      async () => { await command("writer.text.italic"); }]);
    steps.push([`v${v} danh sach: go ca cau`,   async () => { await caret("li", v); await insertText(cdp, cau.trim()); }]);
    steps.push([`v${v} danh sach: Enter muc`,   async () => { await press(cdp, "Enter", {}, 200); }]);
    steps.push([`v${v} o bang: go ca cau`,      async () => { await caret("cell", v); await insertText(cdp, cau.trim()); }]);
    steps.push([`v${v} o bang: Enter trong o`,  async () => { await press(cdp, "Enter", {}, 200); }]);
    if (v % 2 === 0) {
      steps.push([`v${v} tieu de: go chu`,      async () => { await caret("heading", v); await insertText(cdp, " THÊM"); }]);
    } else {
      steps.push([`v${v} doan co anh: go chu`,  async () => { await caret("imgPara", v); await insertText(cdp, " ẢNH"); }]);
    }
  }
  // Mot vong cuoi cho cac thao tac rieng le kho hon.
  steps.push(["cuoi: chon roi go thay the", async () => { await selectWords("para", 18, 3); await insertText(cdp, "THAY THẾ"); }]);
  steps.push(["cuoi: chon roi Delete",      async () => { await selectWords("para", 10, 5); await press(cdp, "Delete", {}, 200); }]);
  steps.push(["cuoi: chon roi Ctrl+X",      async () => { await selectWords("para", 12, 7); await press(cdp, "x", { ctrl: true }, 300); }]);
  steps.push(["cuoi: dan bang Ctrl+V",      async () => { await press(cdp, "v", { ctrl: true }, 500); }]);

  const hashes = [];
  const firstHash = await ev(`window.__vnoStress.states[0].hash`);
  hashes.push(String(firstHash));
  let khongDoi = 0;
  for (let si = 0; si < steps.length; si++) {
    const [label, action] = steps[si];
    await action();
    await sleep(SETTLE);
    const h = String(await snap(label));
    if (h === hashes[hashes.length - 1]) {
      khongDoi++;
      console.log(`  (!) buoc KHONG lam doi tai lieu: ${label}`);
    }
    hashes.push(h);
    // Chup sau moi vong (12 buoc) ngay tai cho vua sua, de xem ke o / danh sach / tieu de
    // con dung khong sau khi sua nhieu.
    if ((si + 1) % 12 === 0) await shot("sau-vong-" + String((si + 1) / 12) + "-" + label);
  }
  check(`Moi buoc sua deu lam tai lieu doi (${steps.length} buoc)`, khongDoi === 0,
    `so buoc khong doi=${khongDoi}`);

  // --- Hoan tac: phai di qua DUNG tung trang thai, theo thu tu nguoc ---
  // Buoc nao khong lam doi tai lieu thi khong the co buoc hoan tac rieng -> bo khoi ky vong
  // (da bao rieng o phep kiem tren). Neu khong, mot buoc rong bi dem thanh "nhay qua" hai lan.
  const labels = ["ban dau", ...steps.map(s => s[0])];
  const expect = [];
  const expectLabels = [];
  const quayLai = [];
  const daCo = new Set();
  for (let i = 0; i < hashes.length; i++) {
    if (i > 0 && hashes[i] === hashes[i - 1]) continue;
    if (daCo.has(hashes[i])) {
      // Buoc nay dua tai lieu VE trang thai da tung co (vd: ap Tieu de 2 roi ap lai Thuong).
      // Khi do chuoi hoan tac khong the phan biet hai lan, nen khong dua vao ky vong co thu tu.
      quayLai.push(labels[i]);
      continue;
    }
    daCo.add(hashes[i]);
    expect.push(hashes[i]);
    expectLabels.push(labels[i]);
  }
  if (quayLai.length) console.log(`  (i) buoc dua tai lieu ve trang thai da tung co: ${quayLai.join(", ")}`);
  const known = new Map();
  for (let i = 0; i < expect.length; i++) if (!known.has(expect[i])) known.set(expect[i], i);

  const visited = [];
  const unknown = [];
  // 100 buoc sua, moi buoc co the sinh hon mot muc lich su; de du cho ca phan bam khong doi.
  const MAX_UNDO = 900;
  for (let i = 0; i < MAX_UNDO; i++) {
    await press(cdp, "z", { ctrl: true }, 120);
    const h = String(await ev(`window.__vnoStress.probe()`));
    if (visited.length && visited[visited.length - 1] === h) continue;  // bam nhung khong doi
    visited.push(h);
    if (!known.has(h)) unknown.push({ sau: visited.length, hash: h });
    if (h === expect[0]) break;
  }

  // Lich su bi GIOI HAN (`maxUndoStack`, mac dinh 100 muc) va moi cau go sinh mot delta cho
  // MOI ranh gioi tu, nen mot phien 100 buoc day ra nhieu hon 100 muc: cac muc cu nhat bi
  // day ra khoi chong. Vi vay khong doi "ve duoc trang thai dau tien", ma doi dung hon:
  // nhung trang thai con trong tam lich su phai duoc di qua DU va DUNG THU TU, thanh mot
  // doan lien tuc tinh tu cuoi.
  const cap = Number(await ev(`window.__vnoAppInstance.adapter.maxUndoStack`)) || 100;
  let firstReached = -1;
  for (let i = 0; i < expect.length; i++) { if (visited.includes(expect[i])) { firstReached = i; break; } }
  const bikhongtoi = [];
  let cursor = 0;
  for (let i = expect.length - 2; i >= Math.max(0, firstReached); i--) {
    const found = visited.indexOf(expect[i], cursor);
    if (found < 0) {
      const coOChoKhac = visited.includes(expect[i]);
      bikhongtoi.push(`sau buoc "${expectLabels[i]}"${coOChoKhac ? " (co nhung sai thu tu)" : " (khong he toi)"}`);
    } else cursor = found + 1;
  }
  const ngoaiTam = Math.max(0, firstReached);
  check("Ctrl+Z di qua dung tung trang thai trong tam lich su, theo thu tu nguoc",
    bikhongtoi.length === 0,
    `bi nhay qua: ${bikhongtoi.length}${bikhongtoi.length ? " -> " + bikhongtoi.slice(0, 6).join(", ") : ""}` +
    `; ngoai tam lich su (gioi han ${cap} muc): ${ngoaiTam} buoc dau`);
  check("Ctrl+Z khong tao ra trang thai LA (khong khop trang thai nao da ghi)",
    unknown.length === 0, `so trang thai la=${unknown.length}${unknown.length ? " (lan dau sau " + unknown[0].sau + " lan bam)" : ""}`);
  check("Ctrl+Z lui het tam lich su, dung o trang thai xa nhat con giu duoc",
    visited[visited.length - 1] === expect[ngoaiTam],
    `cuoi=${visited[visited.length - 1]} mong doi=${expect[ngoaiTam]} (buoc "${expectLabels[ngoaiTam]}") so lan doi=${visited.length}`);
  await shot("sau-khi-hoan-tac-het");

  // --- Lam lai: phai quay lai theo thu tu XUOI ---
  const visitedRedo = [];
  for (let i = 0; i < MAX_UNDO; i++) {
    await press(cdp, "y", { ctrl: true }, 120);
    const h = String(await ev(`window.__vnoStress.probe()`));
    if (visitedRedo.length && visitedRedo[visitedRedo.length - 1] === h) continue;
    visitedRedo.push(h);
    if (h === expect[expect.length - 1]) break;
  }
  const redoThieu = [];
  let rc = 0;
  for (let i = ngoaiTam + 1; i < expect.length; i++) {
    const found = visitedRedo.indexOf(expect[i], rc);
    if (found < 0) {
      redoThieu.push(expectLabels[i] + (visitedRedo.includes(expect[i]) ? " (co nhung sai thu tu)" : " (khong he toi)"));
    } else rc = found + 1;
  }
  check("Ctrl+Y quay lai dung chuoi trang thai theo thu tu xuoi",
    redoThieu.length === 0, `bi nhay qua: ${redoThieu.length}${redoThieu.length ? " -> " + redoThieu.slice(0, 6).join(", ") : ""}`);
  check("Ctrl+Y ve duoc trang thai cuoi", visitedRedo[visitedRedo.length - 1] === expect[expect.length - 1],
    `cuoi=${visitedRedo[visitedRedo.length - 1]} mong doi=${expect[expect.length - 1]}`);

  await shot("sau-khi-lam-lai-het");
  // Anh "sau khi sua" cua tung cau truc, de doi chieu voi anh "truoc khi sua" o dau bai.
  for (const [which, label] of [["cell", "bang"], ["li", "danh-sach"], ["heading", "tieu-de"], ["imgPara", "anh-nhung"], ["para", "doan-thuong"]]) {
    await caret(which, 3);
    await sleep(600);
    await shot("sau-khi-sua-" + label);
  }
  console.log("ANH GIAO DIEN (" + shots.length + " tep) o: " + SHOT_DIR);
  for (const f of shots) console.log("   " + f);
  console.log(`SUMMARY ${results.filter(r => r.ok).length}/${results.length}`);
  if (results.some(r => !r.ok)) process.exitCode = 1;
} finally {
  await session.close().catch(() => {});
}
process.exit(process.exitCode || 0);
