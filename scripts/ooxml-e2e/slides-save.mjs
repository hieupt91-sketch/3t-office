/**
 * Mở tệp PPTX ngẫu nhiên (slides_random.py), sửa và lưu nhiều lần trong ứng dụng thật, đọc lại bằng python-pptx và so
 * từng chữ, định dạng, bảng, biểu đồ, ghi chú, vị trí với tệp gốc.
 *
 *   node scripts/ooxml-e2e/slides-save.mjs <hạt giống đầu> <số tệp>
 *
 * Cần `pip install python-pptx`. Mã thoát khác 0 khi có tệp sai.
 */
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { startApp } from "./harness.mjs";

const [first = 1, count = 8] = process.argv.slice(2).map(Number);
const dir = fs.mkdtempSync(path.join(os.tmpdir(), "vno-slides-save-"));
const python = (...args) => execFileSync(process.env.PYTHON || "python3", [path.join(path.dirname(fileURLToPath(import.meta.url)), "slides_random.py"), ...args], { encoding: "utf8" }).trim();

const steps = [
  ["thêm một hình vào mỗi trang", canvas => canvas.slides.forEach((_, index) => { canvas.currentSlideIndex = index; canvas.insertShape("rectangle"); }), []],
  ["đưa trang cuối lên đầu", canvas => { canvas.slides.unshift(canvas.slides.pop()); }, ["--first-slide-last"]],
  ["lưu lại lần nữa", () => {}, ["--first-slide-last"]],
  ["kéo mọi hình", canvas => canvas.slides.forEach(slide => slide.shapes.forEach(shape => { shape.x = Number(shape.x) + 4; })), ["--first-slide-last", "--moved"]]
];

const session = await startApp({ app: "slides", log: false });
let bad = 0;
try {
  for (let seed = first; seed < first + count; seed++) {
    const source = path.join(dir, `${seed}.pptx`), work = path.join(dir, `${seed}-luu.pptx`);
    python("make", String(seed), source);
    fs.copyFileSync(source, work);
    let fine = true;
    try {
      await session.queueDialog([work]);
      await session.page.evaluate(() => { const { adapter } = window.__vnoAppInstance; adapter.isDirty = false; return adapter.open(); });
      for (const [title, edit, flags] of steps) {
        const saved = await session.page.evaluate(source => {
          const { adapter } = window.__vnoAppInstance;
          (0, eval)(`(${source})`)(adapter.canvas);
          adapter.isDirty = true;
          return adapter.save();
        }, edit.toString());
        const problems = saved === true ? python("compare", source, work, ...flags) : "không lưu được";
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
