/**
 * Test Suite: G2 — Cổng kiểm tệp OOXML ghi ra, giai đoạn 1 (phiếu #58).
 * Đặc tả: docs/sync/DIRECTIVE-MUSE-LOP-RIENG-0511.md, mục G2.
 * Cổng: scripts/ooxml-check/check_package.py (chỉ dùng thư viện chuẩn
 * Python). Fixture: scripts/ooxml-check/make_fixtures.py dựng gói sạch
 * và gói hỏng có chủ đích vào thư mục tạm (không commit nhị phân).
 * Chạy qua `npm test` (suite 280). Mọi kết quả PASS/FAIL đều từ chạy thật.
 */

import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, "..", "..");
const CHECK_DIR = path.join(ROOT, "scripts", "ooxml-check");
const CHECKER = path.join(CHECK_DIR, "check_package.py");
const FIXTURE_GEN = path.join(CHECK_DIR, "make_fixtures.py");
const BASELINE = path.join(CHECK_DIR, "baseline.json");
const PYTHON =
  process.env.PYTHON ||
  (process.platform === "win32" ? "python" : "python3");

const CLEAN_EXTS = new Set([".docx", ".xlsx", ".pptx"]);
const SKIP_DIRS = new Set(["encrypted", "live-open-payloads"]);

function runPython(args, cwd) {
  return spawnSync(PYTHON, args, { cwd, encoding: "utf8" });
}

function collectCleanCorpus(dir, out) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      if (SKIP_DIRS.has(entry.name)) continue;
      collectCleanCorpus(full, out);
    } else if (entry.isFile() && CLEAN_EXTS.has(path.extname(entry.name))) {
      out.push(full);
    }
  }
  return out;
}

export async function runG2OoxmlCheckTests() {
  const results = [];
  const check = (name, pass, error) => {
    results.push({ name, pass, error: pass ? undefined : error });
  };

  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "g2-ooxml-check-"));
  try {
    // 1. Dựng fixture vào thư mục tạm.
    const gen = runPython([FIXTURE_GEN, tmpDir], ROOT);
    check(
      "G2: make_fixtures.py dựng được fixture (exit 0)",
      gen.status === 0,
      gen.status === null
        ? `make_fixtures bi crash: ${gen.error?.message ?? ""}`
        : `make_fixtures exit ${gen.status}: ${gen.stderr ?? ""}`,
    );
    if (gen.status !== 0) return results;
    const expected = JSON.parse(
      fs.readFileSync(path.join(tmpDir, "expected.json"), "utf8"),
    );

    // 2. Gói sạch phải 0 lỗi; gói hỏng phải bắt đúng mã (và chỉ lỗi đó
    // mới làm exit 1 — không crash).
    for (const [name, codes] of Object.entries(expected)) {
      const file = path.join(tmpDir, name);
      const run = runPython([CHECKER, "--json", file], ROOT);
      if (run.status === null) {
        check(
          `G2: ${name} — checker chay xong khong crash`,
          false,
          `checker bi crash: ${run.error?.message ?? ""}`,
        );
        continue;
      }
      let out;
      try {
        out = JSON.parse(run.stdout);
      } catch {
        check(`G2: ${name} — checker tra JSON doc duoc`, false, run.stdout);
        continue;
      }
      const got = new Set((out.errors ?? []).map((e) => e.code));
      if (codes.length === 0) {
        check(
          `G2: goi sach ${name} khong loi (exit 0)`,
          run.status === 0 && got.size === 0,
          run.status !== 0
            ? `exit ${run.status}, loi: ${[...got].join(", ")}`
            : `loi khong mong doi: ${[...got].join(", ")}`,
        );
      } else {
        check(
          `G2: fixture hong ${name} bi bat dung ma ${codes.join(", ")}`,
          run.status === 1 && codes.every((c) => got.has(c)),
          run.status !== 1
            ? `exit ${run.status} (mong doi 1), loi: ${[...got].join(", ")}`
            : `thieu ma: ${codes.filter((c) => !got.has(c)).join(", ")}; co: ${[...got].join(", ")}`,
        );
      }
    }

    // 3. Tep mau sach trong repo: khong loi moi so voi baseline.
    const corpus = collectCleanCorpus(
      path.join(ROOT, "tests", "fixtures"),
      [],
    );
    check(
      "G2: co it nhat 20 tep mau sach de kiem (khong kiem rong)",
      corpus.length >= 20,
      `chi thay ${corpus.length} tep trong tests/fixtures`,
    );
    const clean = runPython(
      [CHECKER, "--json", "--baseline", BASELINE, ...corpus],
      ROOT,
    );
    check(
      `G2: ${corpus.length} tep mau sach khong loi moi (exit 0, baseline ${path.basename(BASELINE)})`,
      clean.status === 0,
      clean.status === null
        ? `checker bi crash: ${clean.error?.message ?? ""}`
        : (() => {
            try {
              const bad = JSON.parse(clean.stdout).files.filter(
                (f) => !f.ok,
              );
              return bad
                .map(
                  (f) =>
                    `${path.basename(f.path)}: ${f.errors.map((e) => e.code).join(", ")}`,
                )
                .join("; ");
            } catch {
              return clean.stdout || clean.stderr;
            }
          })(),
    );
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
  return results;
}
