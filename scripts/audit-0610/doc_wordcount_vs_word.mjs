// Dem tu (Danh gia > Dem tu) trong app so voi Word that (ComputeStatistics) tren cung tai lieu.
import { launchApp } from "../../tests/live/cdp/session.mjs";
import { spawnSync } from "node:child_process";
const names = process.argv.slice(2).filter((a) => !a.startsWith("--"));
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
for (const name of names.length ? names : ["d13"]) {
  const file = `E:\\VN OFice\\file test\\landocx\\${name}.docx`;
  const session = await launchApp("writer", { filePath: file, startTimeoutMilliseconds: 180000, readyTimeoutMilliseconds: 180000 });
  let appText = "";
  try {
    await session.cdp.waitFor("!!document.querySelector('.vno-writer-body') && document.querySelector('.vno-writer-body').textContent.length > 300", { timeoutMilliseconds: 180000, intervalMilliseconds: 500 });
    await sleep(5000);
    await session.cdp.evaluate(`(() => { const t = document.getElementById('vno-ribbon-tab-review'); if (t) { t.hidden = false; t.click(); } return true; })()`);
    await sleep(400);
    await session.cdp.evaluate(`(() => { const e = [...document.querySelectorAll('.vno-ribbon-content [data-command-id="writer.review.wordCount"]')].find(x => x.offsetParent !== null); e && e.click(); return !!e; })()`);
    await sleep(1200);
    appText = await session.cdp.evaluate(`(() => { const d = [...document.querySelectorAll('[role=dialog], .vno-dialog-box')].filter(x => x.offsetParent !== null)[0]; return d ? d.innerText.replace(/\\s+/g, ' ').trim() : ''; })()`);
  } finally { await session.close(); }
  const ps = `
$w = New-Object -ComObject Word.Application; $w.Visible = $false; $w.DisplayAlerts = 0
try {
  $d = $w.Documents.Open('${file.replace(/'/g, "''")}', $false, $true)
  $r = [ordered]@{ words = $d.ComputeStatistics(0); lines = $d.ComputeStatistics(1); paragraphs = $d.ComputeStatistics(4); chars_no_space = $d.ComputeStatistics(3); chars_with_space = $d.ComputeStatistics(5) }
  $d.Close($false)
  ($r | ConvertTo-Json -Compress)
} finally { $pid2 = $null; try { $w.Quit() } catch {} }`;
  const out = spawnSync("powershell", ["-NoProfile", "-Command", ps], { encoding: "utf8" });
  console.log(`${name}\n  APP : ${appText.slice(0, 260)}\n  WORD: ${(out.stdout || out.stderr).trim().slice(0, 200)}`);
}
