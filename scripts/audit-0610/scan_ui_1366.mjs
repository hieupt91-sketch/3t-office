import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { launchApp } from "../../tests/live/cdp/session.mjs";
import { sleep } from "../../tests/live/cdp/client.mjs";

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../..");
const proofDir = path.join(repoRoot, "docs", "audit-u1-proofs", "ui-scan-1366");

async function capture(cdp, filePath) {
  const shot = await cdp.send("Page.captureScreenshot", { format: "png" });
  const data = shot.result?.data || shot.data;
  await fs.writeFile(filePath, Buffer.from(data, "base64"));
}

async function setViewport(cdp, width = 1366, height = 768) {
  await cdp.send("Emulation.setDeviceMetricsOverride", {
    width,
    height,
    deviceScaleFactor: 1,
    mobile: false,
  });
}

async function waitForSource(session, inputPath) {
  const expected = (await fs.realpath(inputPath)).replace(/\\/g, "/").toLowerCase();
  await session.cdp.waitFor(
    "(() => { const a = window.__vnoAppInstance?.adapter;"
    + " const p = a?._sourcePath || a?.sourceFilePath || '';"
    + " const norm = value => String(value || '').replace(/\\\\/g, '/').toLowerCase();"
    + " const loaded = norm(p) === " + JSON.stringify(expected) + ";"
    + " if (!loaded) return false;"
    + " if (" + JSON.stringify(session.app) + " === 'writer') return !!document.querySelector('.vno-writer-body') && !!a._contentForExport?.();"
    + " if (" + JSON.stringify(session.app) + " === 'sheet') return !!a.grid?.sheets?.length;"
    + " return !!a.canvas?.slides?.length; })()",
    { timeoutMilliseconds: 900000, intervalMilliseconds: 500 },
  );
}

function getLuminance(r, g, b) {
  const [rs, gs, bs] = [r, g, b].map(c => {
    c = c / 255;
    return c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
  });
  return 0.2126 * rs + 0.7152 * gs + 0.0722 * bs;
}

function parseRgb(colorStr) {
  const m = String(colorStr || "").match(/rgba?\((\d+),\s*(\d+),\s*(\d+)/);
  if (!m) return [255, 255, 255];
  return [parseInt(m[1], 10), parseInt(m[2], 10), parseInt(m[3], 10)];
}

function contrastRatio(rgb1, rgb2) {
  const l1 = getLuminance(rgb1[0], rgb1[1], rgb1[2]);
  const l2 = getLuminance(rgb2[0], rgb2[1], rgb2[2]);
  const lighter = Math.max(l1, l2);
  const darker = Math.min(l1, l2);
  return Number(((lighter + 0.05) / (darker + 0.05)).toFixed(2));
}

async function scanCommonUi(cdp, appName) {
  return await cdp.evaluate(`(() => {
    const results = {
      app: "${appName}",
      viewport: { innerWidth: window.innerWidth, innerHeight: window.innerHeight },
      ribbon: null,
      statusBar: null,
      clippedElements: [],
      englishLabels: []
    };

    const ribbonEl = document.querySelector('.vno-ribbon') || document.querySelector('.vno-ribbon-bar');
    if (ribbonEl) {
      const r = ribbonEl.getBoundingClientRect();
      results.ribbon = { width: r.width, height: r.height, top: r.top, bottom: r.bottom };
    }

    const statusEl = document.querySelector('.vno-status-bar') || document.querySelector('.vno-statusbar');
    if (statusEl) {
      const r = statusEl.getBoundingClientRect();
      results.statusBar = { width: r.width, height: r.height, top: r.top, bottom: r.bottom };
    }

    // Check clipped text in chrome controls
    const selectors = ['button:not(.vno-sheet-tab-btn)', '.vno-ribbon-button', '.vno-ribbon-tab', '.vno-tab', '.vno-status-item', 'label'];
    for (const sel of selectors) {
      document.querySelectorAll(sel).forEach(el => {
        if (el.offsetParent === null) return;
        if (el.closest('.vno-writer-body') || el.closest('.vno-grid-canvas') || el.closest('.vno-slide-canvas')) return;
        if (el.scrollWidth > el.clientWidth + 3 && el.clientWidth > 0) {
          results.clippedElements.push({
            text: el.innerText.trim().slice(0, 50),
            tag: el.tagName,
            className: el.className,
            scrollWidth: el.scrollWidth,
            clientWidth: el.clientWidth,
            overflow: el.scrollWidth - el.clientWidth
          });
        }
      });
    }

    // Check untranslated English labels in chrome
    const englishWords = ['File', 'Home', 'Insert', 'Page Layout', 'References', 'Mailings', 'Review', 'View', 'Help', 'Formulas', 'Data', 'Animations', 'Slide Show', 'Transitions', 'Design'];
    document.querySelectorAll('.vno-ribbon-tab, .vno-ribbon-button-label, .vno-menu-item').forEach(el => {
      if (el.offsetParent === null) return;
      const txt = el.innerText.trim();
      if (englishWords.includes(txt)) {
        results.englishLabels.push({ text: txt, className: el.className });
      }
    });

    return results;
  })()`);
}

async function auditWriter(session, fixturePath) {
  const cdp = session.cdp;
  console.log("Waiting for Writer document to load...");
  await waitForSource(session, fixturePath);
  console.log("Writer loaded. Auditing at 1366x768...");
  await setViewport(cdp, 1366, 768);
  await sleep(1500);

  // Capture light mode
  await capture(cdp, path.join(proofDir, "writer-1366-light.png"));

  // Check all 24 tables in the document
  const tablesAudit = await cdp.evaluate(`(() => {
    const body = document.querySelector('.vno-writer-body');
    const bodyWidth = body ? body.getBoundingClientRect().width : 0;
    const tables = Array.from(document.querySelectorAll('.vno-writer-body table'));
    const details = tables.map((tbl, i) => {
      const tr = tbl.getBoundingClientRect();
      const cols = Array.from(tbl.querySelectorAll('col')).map(c => ({
        widthAttr: c.getAttribute('width'),
        styleW: c.style.width,
        clientW: c.clientWidth
      }));
      const row0Spans = Array.from(tbl.rows[0]?.cells || []).map(c => c.colSpan);
      return {
        index: i,
        width: tr.width,
        bodyWidth: bodyWidth,
        overflow: tr.width - bodyWidth,
        colCount: cols.length,
        cols: cols,
        row0Spans: row0Spans,
        exceedsBody: tr.width > bodyWidth + 1
      };
    });

    // Scroll to first table
    if (tables[0]) tables[0].scrollIntoView({ block: 'center' });

    return {
      totalTables: tables.length,
      bodyWidth,
      tablesExceedingBody: details.filter(t => t.exceedsBody).length,
      firstTable: details[0] || null,
      maxTableWidth: Math.max(...details.map(t => t.width)),
      allPassed: details.every(t => !t.exceedsBody)
    };
  })()`);
  await sleep(600);
  await capture(cdp, path.join(proofDir, "writer-1366-table-rendered.png"));

  // Open Font Dialog
  const fontDlgMetrics = await cdp.evaluate(`(() => {
    const launcher = document.querySelector('[data-command="writer.format.fontDialog"]');
    if (launcher) launcher.click();
    const box = document.querySelector('.vno-dialog-box');
    if (!box) return null;
    const r = box.getBoundingClientRect();
    return {
      name: "Font Dialog",
      width: r.width,
      height: r.height,
      top: r.top,
      bottom: r.bottom,
      viewportHeight: window.innerHeight,
      fitsInViewport: r.height <= window.innerHeight && r.bottom <= window.innerHeight
    };
  })()`);
  if (fontDlgMetrics) {
    await sleep(400);
    await capture(cdp, path.join(proofDir, "writer-1366-font-dialog.png"));
    await cdp.evaluate(`(() => {
      const closeBtn = document.querySelector('.vno-dialog-close-btn') || document.querySelector('.vno-dialog-footer .vno-btn');
      if (closeBtn) closeBtn.click();
    })()`);
    await sleep(400);
  }

  // Open Paragraph Dialog
  const paraDlgMetrics = await cdp.evaluate(`(() => {
    const launcher = document.querySelector('[data-command="writer.format.paragraphDialog"]');
    if (launcher) launcher.click();
    const box = document.querySelector('.vno-dialog-box');
    if (!box) return null;
    const r = box.getBoundingClientRect();
    return {
      name: "Paragraph Dialog",
      width: r.width,
      height: r.height,
      top: r.top,
      bottom: r.bottom,
      viewportHeight: window.innerHeight,
      fitsInViewport: r.height <= window.innerHeight && r.bottom <= window.innerHeight
    };
  })()`);
  if (paraDlgMetrics) {
    await sleep(400);
    await capture(cdp, path.join(proofDir, "writer-1366-paragraph-dialog.png"));
    await cdp.evaluate(`(() => {
      const closeBtn = document.querySelector('.vno-dialog-close-btn') || document.querySelector('.vno-dialog-footer .vno-btn');
      if (closeBtn) closeBtn.click();
    })()`);
    await sleep(400);
  }

  // Switch to Dark Theme
  await cdp.evaluate(`(() => {
    document.documentElement.setAttribute('data-theme', 'dark');
    if (window.__vnoAppInstance?.themeManager) {
      window.__vnoAppInstance.themeManager.setTheme('dark');
    }
  })()`);
  await sleep(1000);

  const darkMetricsRaw = await cdp.evaluate(`(() => {
    const bodyBg = window.getComputedStyle(document.body).backgroundColor;
    const ribbon = document.querySelector('.vno-ribbon');
    const ribbonBg = ribbon ? window.getComputedStyle(ribbon).backgroundColor : null;
    const tab = document.querySelector('.vno-ribbon-tab.is-active') || document.querySelector('.vno-ribbon-tab');
    const tabColor = tab ? window.getComputedStyle(tab).color : null;
    const tabBg = tab ? window.getComputedStyle(tab).backgroundColor : null;
    const docPage = document.querySelector('.vno-writer-page') || document.querySelector('.vno-writer-body');
    const docPageBg = docPage ? window.getComputedStyle(docPage).backgroundColor : null;
    const docPageColor = docPage ? window.getComputedStyle(docPage).color : null;
    return { bodyBg, ribbonBg, tabColor, tabBg, docPageBg, docPageColor };
  })()`);

  const darkContrast = {
    ...darkMetricsRaw,
    tabContrastRatio: contrastRatio(parseRgb(darkMetricsRaw.tabColor), parseRgb(darkMetricsRaw.tabBg || darkMetricsRaw.ribbonBg)),
    docPageContrastRatio: contrastRatio(parseRgb(darkMetricsRaw.docPageColor), parseRgb(darkMetricsRaw.docPageBg))
  };

  await capture(cdp, path.join(proofDir, "writer-1366-dark.png"));

  // Restore Light Theme
  await cdp.evaluate(`document.documentElement.setAttribute('data-theme', 'light');`);

  const common = await scanCommonUi(cdp, "writer");
  return {
    app: "writer",
    tablesAudit,
    dialogs: [fontDlgMetrics, paraDlgMetrics].filter(Boolean),
    darkContrast,
    common
  };
}

async function auditSheet(session, fixturePath) {
  const cdp = session.cdp;
  console.log("Waiting for Sheet document to load...");
  await waitForSource(session, fixturePath);
  console.log("Sheet loaded. Auditing at 1366x768...");
  await setViewport(cdp, 1366, 768);
  await sleep(1500);

  await capture(cdp, path.join(proofDir, "sheet-1366-light.png"));

  // Check Format Cells Dialog
  const formatDlgMetrics = await cdp.evaluate(`(() => {
    const launcher = document.querySelector('.vno-ribbon-dialog-launcher');
    if (launcher) launcher.click();
    const box = document.querySelector('.vno-dialog-box');
    if (!box) return null;
    const r = box.getBoundingClientRect();
    return {
      name: "Format Cells Dialog",
      width: r.width,
      height: r.height,
      top: r.top,
      bottom: r.bottom,
      viewportHeight: window.innerHeight,
      fitsInViewport: r.height <= window.innerHeight && r.bottom <= window.innerHeight
    };
  })()`);
  if (formatDlgMetrics) {
    await sleep(400);
    await capture(cdp, path.join(proofDir, "sheet-1366-format-dialog.png"));
    await cdp.evaluate(`(() => {
      const closeBtn = document.querySelector('.vno-dialog-close-btn') || document.querySelector('.vno-dialog-footer .vno-btn');
      if (closeBtn) closeBtn.click();
    })()`);
    await sleep(400);
  }

  // Toggle Dark theme
  await cdp.evaluate(`(() => {
    document.documentElement.setAttribute('data-theme', 'dark');
    if (window.__vnoAppInstance?.themeManager) {
      window.__vnoAppInstance.themeManager.setTheme('dark');
    }
  })()`);
  await sleep(1000);

  const darkMetricsRaw = await cdp.evaluate(`(() => {
    const bodyBg = window.getComputedStyle(document.body).backgroundColor;
    const ribbon = document.querySelector('.vno-ribbon');
    const ribbonBg = ribbon ? window.getComputedStyle(ribbon).backgroundColor : null;
    const tab = document.querySelector('.vno-ribbon-tab.is-active') || document.querySelector('.vno-ribbon-tab');
    const tabColor = tab ? window.getComputedStyle(tab).color : null;
    const tabBg = tab ? window.getComputedStyle(tab).backgroundColor : null;
    return { bodyBg, ribbonBg, tabColor, tabBg };
  })()`);

  const darkContrast = {
    ...darkMetricsRaw,
    tabContrastRatio: contrastRatio(parseRgb(darkMetricsRaw.tabColor), parseRgb(darkMetricsRaw.tabBg || darkMetricsRaw.ribbonBg))
  };

  await capture(cdp, path.join(proofDir, "sheet-1366-dark.png"));

  // Restore Light theme
  await cdp.evaluate(`document.documentElement.setAttribute('data-theme', 'light');`);

  const common = await scanCommonUi(cdp, "sheet");
  return {
    app: "sheet",
    dialogs: [formatDlgMetrics].filter(Boolean),
    darkContrast,
    common
  };
}

async function auditSlides(session, fixturePath) {
  const cdp = session.cdp;
  console.log("Waiting for Slides document to load...");
  await waitForSource(session, fixturePath);
  console.log("Slides loaded. Auditing at 1366x768...");
  await setViewport(cdp, 1366, 768);
  await sleep(1500);

  await capture(cdp, path.join(proofDir, "slides-1366-light.png"));

  // Toggle Dark theme
  await cdp.evaluate(`(() => {
    document.documentElement.setAttribute('data-theme', 'dark');
    if (window.__vnoAppInstance?.themeManager) {
      window.__vnoAppInstance.themeManager.setTheme('dark');
    }
  })()`);
  await sleep(1000);

  const darkMetricsRaw = await cdp.evaluate(`(() => {
    const bodyBg = window.getComputedStyle(document.body).backgroundColor;
    const ribbon = document.querySelector('.vno-ribbon');
    const ribbonBg = ribbon ? window.getComputedStyle(ribbon).backgroundColor : null;
    const tab = document.querySelector('.vno-ribbon-tab.is-active') || document.querySelector('.vno-ribbon-tab');
    const tabColor = tab ? window.getComputedStyle(tab).color : null;
    const tabBg = tab ? window.getComputedStyle(tab).backgroundColor : null;
    const canvas = document.querySelector('.vno-slide-canvas') || document.querySelector('canvas');
    const canvasBg = canvas ? window.getComputedStyle(canvas).backgroundColor : null;
    return { bodyBg, ribbonBg, tabColor, tabBg, canvasBg };
  })()`);

  const darkContrast = {
    ...darkMetricsRaw,
    tabContrastRatio: contrastRatio(parseRgb(darkMetricsRaw.tabColor), parseRgb(darkMetricsRaw.tabBg || darkMetricsRaw.ribbonBg))
  };

  await capture(cdp, path.join(proofDir, "slides-1366-dark.png"));

  // Restore Light theme
  await cdp.evaluate(`document.documentElement.setAttribute('data-theme', 'light');`);

  const common = await scanCommonUi(cdp, "slides");
  return {
    app: "slides",
    darkContrast,
    common
  };
}

async function main() {
  await fs.mkdir(proofDir, { recursive: true });
  const results = {};

  // 1. Writer
  const writerFixture = path.join(repoRoot, "tests", "fixtures", "writer-stress", "stress-writer-full.docx");
  console.log("Launching Writer with fixture:", writerFixture);
  const writerSession = await launchApp("writer", { filePath: writerFixture, startTimeoutMilliseconds: 90000 });
  try {
    results.writer = await auditWriter(writerSession, writerFixture);
  } finally {
    console.log("Closing Writer...");
    await writerSession.close();
  }

  // 2. Sheet
  const sheetFixture = path.join(repoRoot, "tests", "fixtures", "ton-kho-3t.xlsx");
  console.log("Launching Sheet with fixture:", sheetFixture);
  const sheetSession = await launchApp("sheet", { filePath: sheetFixture, startTimeoutMilliseconds: 90000 });
  try {
    results.sheet = await auditSheet(sheetSession, sheetFixture);
  } finally {
    console.log("Closing Sheet...");
    await sheetSession.close();
  }

  // 3. Slides
  const slidesFixture = path.join(repoRoot, "tests", "fixtures", "real-office-samples", "sample-slides.pptx");
  console.log("Launching Slides with fixture:", slidesFixture);
  const slidesSession = await launchApp("slides", { filePath: slidesFixture, startTimeoutMilliseconds: 90000 });
  try {
    results.slides = await auditSlides(slidesSession, slidesFixture);
  } finally {
    console.log("Closing Slides...");
    await slidesSession.close();
  }

  await fs.writeFile(
    path.join(proofDir, "ui_scan_report.json"),
    JSON.stringify(results, null, 2),
    "utf-8"
  );
  console.log("SYSTEMATIC 1366x768 UI AUDIT COMPLETE. Report saved to", proofDir);
}

main().catch(err => {
  console.error("FATAL ERROR IN UI SCAN:", err);
  process.exit(1);
});
