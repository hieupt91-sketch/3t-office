/**
 * Mở tệp DOCX ngẫu nhiên (writer_random.py), sửa chữ và lưu nhiều lần trong ứng dụng thật, rồi so từng đoạn, chữ đậm, hộp
 * chữ, ảnh neo, danh sách, bảng, mục lục và đầu trang với tệp gốc.
 *
 *   node scripts/ooxml-e2e/writer-save.mjs <hạt giống đầu> <số tệp>
 *
 * Cần python-docx và Pillow. Mã thoát khác 0 khi có tệp sai.
 */
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { startApp } from "./harness.mjs";

const [first = 1, count = 8] = process.argv.slice(2).map(Number);
const dir = fs.mkdtempSync(path.join(os.tmpdir(), "vno-writer-save-"));
const python = (...args) => execFileSync(process.env.PYTHON || "python3", [path.join(path.dirname(fileURLToPath(import.meta.url)), "writer_random.py"), ...args], { encoding: "utf8" }).trim();

const type = place => `(body => {
  const paragraphs = [...body.querySelectorAll("p")].filter(p => p.textContent.trim() && !p.closest("table,li,#vno-toc,[id^='Table of']"));
  const texts = document.createTreeWalker(paragraphs[Math.floor((paragraphs.length - 1) * ${place})], NodeFilter.SHOW_TEXT);
  let last = null;
  while (texts.nextNode()) if (texts.currentNode.data.trim()) last = texts.currentNode;
  last.data = last.data.replace(/(\\s*)$/, "SỬA$1");
})`;
const steps = [["sửa chữ giữa tài liệu", type(0.5)], ["sửa đoạn cuối", type(1)], ["lưu lại lần nữa", "(() => {})"]];

const session = await startApp({ app: "writer", log: false });
let bad = 0;
try {
  for (let seed = first; seed < first + count; seed++) {
    const source = path.join(dir, `${seed}.docx`), work = path.join(dir, `${seed}-luu.docx`);
    python("make", String(seed), source);
    fs.copyFileSync(source, work);
    let fine = true;
    try {
      await session.queueDialog([work]);
      await session.page.evaluate(() => { const { adapter } = window.__vnoAppInstance; adapter.isDirty = false; return adapter.open(); });
      for (const [title, edit] of steps) {
        const saved = await session.page.evaluate(source => {
          const { adapter } = window.__vnoAppInstance;
          (0, eval)(`(${source})`)(adapter.bodyDom);
          adapter.isDirty = true;
          return adapter.save();
        }, edit);
        const problems = saved === true ? python("compare", source, work) : "không lưu được";
        if (problems) { fine = false; console.log(`SAI  ${seed} ${title}:\n${problems}`); break; }
      }
    } catch (error) {
      fine = false;
      console.log(`SAI  ${seed}: ${String(error.message).slice(0, 300)}`);
    }
    if (fine) console.log(`ĐÚNG ${seed}`);
    else bad++;
  }
} finally {
  await session.stop();
}
console.log(`${count - bad}/${count} tệp giữ nguyên nội dung qua ${steps.length} lần lưu`);
process.exit(bad ? 1 : 0);
