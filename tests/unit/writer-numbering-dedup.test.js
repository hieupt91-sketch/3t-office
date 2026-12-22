/**
 * Test Suite: dedup numbering Writer DOC-S01 (tests/test_writer_numbering_dedup.py chạy trong npm test).
 * Lưu lặp tài liệu có danh sách KHÔNG được phình word/numbering.xml (chống hỏng file, mất dữ liệu).
 *
 * Khác slides-group-roundtrip.test.js: test Python này import "from adapters.libreoffice..."
 * nên KHÔNG dùng cờ -I (sẽ mất repo root khỏi sys.path); thay vào đó truyền PYTHONPATH = gốc repo.
 */
import { spawnSync } from "node:child_process";
import path from "node:path";

export async function runWriterNumberingDedupTests() {
  const repoRoot = path.resolve(".");
  const run = spawnSync(process.env.PYTHON || (process.platform === "win32" ? "python" : "python3"), ["-m", "unittest", "discover", "-s", "tests", "-p", "test_writer_numbering_dedup.py", "-v"], {
    cwd: repoRoot,
    env: { ...process.env, PYTHONPATH: repoRoot },
    encoding: "utf8",
    timeout: 120000,
  });
  const output = `${run.stdout || ""}${run.stderr || ""}`;
  const lines = output.split(/\r?\n/).filter(line => /\.\.\. (ok|FAIL|ERROR)$/.test(line));
  if (!lines.length) return [{ name: "Dedup numbering Writer (DOC-S01): chạy được bộ kiểm Python", pass: false, error: output.slice(-400) }];
  return lines.map(line => {
    const match = /^(test_\w+) \((?:[\w.]+\.)?(\w+)\.\w+\)(?:\n.*)? \.\.\. (ok|FAIL|ERROR)$/.exec(line) || /^(test_\w+).*\.\.\. (ok|FAIL|ERROR)$/.exec(line);
    const name = (match ? match[1] : line).replace(/_/g, " ");
    return { name: `Dedup numbering Writer (DOC-S01): ${name}`, pass: /\.\.\. ok$/.test(line), error: /\.\.\. ok$/.test(line) ? undefined : line };
  });
}
