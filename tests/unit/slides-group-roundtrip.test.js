/**
 * Test Suite: round-trip nhóm shape Slides (tests/test_slides_group_roundtrip.py chạy trong npm test).
 */
import { spawnSync } from "node:child_process";
import path from "node:path";

export async function runSlidesGroupRoundtripTests() {
  const run = spawnSync(process.env.PYTHON || (process.platform === "win32" ? "python" : "python3"), ["-I", "-m", "unittest", "discover", "-s", "tests", "-p", "test_slides_group_roundtrip.py", "-v"], {
    cwd: path.resolve("."), encoding: "utf8", timeout: 120000,
  });
  const output = `${run.stdout || ""}${run.stderr || ""}`;
  const lines = output.split(/\r?\n/).filter(line => /\.\.\. (ok|FAIL|ERROR)$/.test(line));
  if (!lines.length) return [{ name: "Round-trip nhóm shape Slides: chạy được bộ kiểm Python", pass: false, error: output.slice(-400) }];
  return lines.map(line => {
    const match = /^(test_\w+) \((?:[\w.]+\.)?(\w+)\.\w+\)(?:\n.*)? \.\.\. (ok|FAIL|ERROR)$/.exec(line) || /^(test_\w+).*\.\.\. (ok|FAIL|ERROR)$/.exec(line);
    const name = (match ? match[1] : line).replace(/_/g, " ");
    return { name: `Round-trip nhóm shape Slides: ${name}`, pass: /\.\.\. ok$/.test(line), error: /\.\.\. ok$/.test(line) ? undefined : line };
  });
}
