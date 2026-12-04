import { spawnSync } from "node:child_process";
import path from "node:path";

/** RT-DOC-01: float-image DOCX save must keep DrawingML XML namespace bindings. */
export async function runWriterFloatImageXmlnsTests() {
  const python = process.env.PYTHON || (process.platform === "win32" ? "python" : "python3");
  const code = [
    "import os,sys,unittest",
    "sys.path.insert(0, os.getcwd())",
    "suite=unittest.defaultTestLoader.loadTestsFromName(sys.argv[1])",
    "result=unittest.TextTestRunner(verbosity=2).run(suite)",
    "raise SystemExit(not result.wasSuccessful())",
  ].join(";");
  const run = spawnSync(python, ["-I", "-c", code, "tests.test_writer_created_image_layout"], {
    cwd: path.resolve("."), encoding: "utf8", timeout: 120000,
  });
  const output = `${run.stdout || ""}${run.stderr || ""}`;
  const lines = output.split(/\r?\n/).filter(line => /\.\.\. (ok|FAIL|ERROR)$/.test(line));
  if (!lines.length) {
    return [{ name: "RT-DOC-01 float image XML namespace guard", pass: false, error: output.slice(-600) }];
  }
  return lines.map(line => ({
    name: `RT-DOC-01: ${line.replace(/\.\.\. (ok|FAIL|ERROR)$/, "").replace(/_/g, " ")}`,
    pass: /\.\.\. ok$/.test(line),
    error: /\.\.\. ok$/.test(line) ? undefined : line,
  }));
}
