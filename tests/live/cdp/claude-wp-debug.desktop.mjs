import { launchApp } from "./session.mjs";
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const template = "E:\\VNOffice-profiles\\claude-wordpar\\template.docx";
const session = await launchApp("writer", { filePath: template, startTimeoutMilliseconds: 180000, readyTimeoutMilliseconds: 180000 });
try {
  await sleep(25000);
  console.log(await session.cdp.evaluate(`(() => { const a=window.__vnoAppInstance&&window.__vnoAppInstance.adapter; return JSON.stringify({src:a&&(a._sourcePath||a.sourceFilePath), keys:a?Object.keys(a).filter(k=>/source|path|file/i.test(k)):null, body:(document.querySelector('.vno-writer-body')||{}).textContent}); })()`));
} finally { await session.close(); }