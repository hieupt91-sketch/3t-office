# Agent Handoff — Screen-render print path for Sheet + Slides

TASK: IN — Nối screen-render cho Sheet + Slides
AGENT/ROLE: Codex / print fidelity UI
BRANCH: codex/print-fidelity-ui
WORKTREE: E:\VNOffice-print-fid2

OBJECTIVE: Route Sheet active-sheet printing and Slides slide printing through the existing screen-render print-only DOM, so preview and `window.print()` use the same rendered pages as the on-screen document. Keep Writer behavior and native PDF fallbacks intact.

IMPLEMENTATION SUMMARY:

- SheetAdapter and SlidesAdapter now pass a screen-print factory to the shared print dialog. The factory calls `_syncSheetPrintOnlyDom()` or `_syncSlidesPrintOnlyDom()` while preparing the dialog, so the DOM is refreshed from the current in-memory model/deck.
- `print-dialog.js` accepts either the existing Writer source object or a factory, validates that real page nodes exist, sets `state.screenPrintActive`, clones those pages for preview, and uses `window.print()` for the supported screen-print scopes. Other Sheet/Slides scopes continue to fall back to the native PDF route.
- Shared print CSS explicitly exposes `#vno-sheet-print-only` and `#vno-slides-print-only` under `html[data-vno-screen-print="1"]`; Writer selectors are unchanged.
- Existing Vietnamese Help entries for Sheet/Slides print preview remain in place and were not replaced with placeholders.

FILES CHANGED:

- `adapters/libreoffice/sheet/sheet-adapter.js`
- `adapters/libreoffice/slides/slides-adapter.js`
- `platform/print/print-dialog.js`
- `platform/print/print-dialog.css`
- `tests/unit/sheet-print-preview.test.js`
- `tests/unit/slides-print-preview.test.js`

TEST RESULTS:

- PASS — focused Sheet/Slides print-preview unit tests; new assertions confirm Sheet print-only DOM contains `Nội dung Sheet thật`, and Slides contains three non-hidden pages with real content.
- PASS — `node scripts/audit-0610/i18n_parity.mjs`: VI=3313, EN=3313, missing=0.
- PASS with baseline failures — `node tests/run-tests.js` second run: 4041/4049 PASS, 8 FAIL; the same 8 headless/browser mount/render failures reproduced from the first run (first run was 4039/4047 before the two new tests). No new failure appeared in the Sheet/Slides print tests.
- BLOCKED — live Playwright Sheet/Slides scripts could not start because `C:\Users\3T Computer\AppData\Local\Temp\vno-playwright-tools\node_modules\playwright-core\index.mjs` is missing. No dependency was installed.
- PASS — `git diff --check`.

BUILD RESULT: NOT RUN — no build system or production backend changed.
BACKEND: Not changed; no `main.py`, `print_pipeline.py`, or `soffice_uno_worker.py` changes.
CORE PATCH ID: None.
KNOWN BLOCKERS: Live CDP/Playwright verification requires the missing local Playwright tool bundle; rebuild and verify all three apps in the owner environment.
NEXT ACTION: Build the app, run Sheet and Slides CDP print checks with real content, and confirm the dialog label says `renderer màn hình (bản xem trước = bản in)` and the print-only DOM text is not just the page counter.
