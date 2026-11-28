# Agent Handoff
TASK: EDIT-ORACLE-2811 — đo TRUNG THỰC op sửa nào của OOXMLKit engine lưu-và-đọc-lại được, để biết an toàn bật gì cho SỬA trên iOS.
AGENT/ROLE: Claude / iOS edit-fidelity oracle (chỉ đọc đối với thư viện — KHÔNG sửa `Sources/` OOXMLKit).
BRANCH: mac/edit-oracle-2811 (từ origin/vn-main 91a822a9).
WORKTREE: /Volumes/Data/Worktrees/mac-edit-oracle-2811.
OBJECTIVE: Với DOCX/XLSX/PPTX, liệt kê op sửa thực tế của người dùng di động và kiểm round-trip đầy đủ qua API công khai của engine: sửa → lưu (delta) → mở lại bằng tiến trình engine MỚI → đọc lại giá trị → kiểm cấu trúc (zip testzip, mọi part XML parse, [Content_Types] phủ hết part, mọi rels resolve) → mở lại trong LibreOffice pilot. Dựng harness tái lập + fixtures generator + ma trận coverage + handoff + đề xuất INBOX-WIN cho chủ thư viện.
FINDINGS: Đường lưu di động là **delta save** `xlsx.save`/`docx.save`/`pptx.save` (§7 ENGINE-PROTOCOL — "cơ chế then chốt" lưu không cần LibreOffice). Delta có schema CỐ ĐỊNH: XLSX `cells/cleared_cells/structural_ops` (ô chỉ nhận value/type, formula/cached/cachedType, styleIndex); DOCX `paragraphs/cells/stories`; PPTX `slides` (setTitle/replaceText/setNotes/rename/add/delete). **Không op định dạng ký tự (đậm/nghiêng) nào trong delta của cả ba định dạng.** Guardrail đúng: op ngoài schema → `ok:false`, liệt kê `unsupported`, **không ghi tệp đích** (đã probe X7/D9/P5 + styleIndex=99). Năng lực định dạng CÓ ở đường tương tác + full `save`: XLSX `sheet.format(bold/italic/...)`, DOCX `doc.setRunEffect(bold/italic/...)`; **PPTX KHÔNG có API định dạng run ở bất kỳ đâu.** `doc.read` không lộ chữ header/footer (D7 phải kiểm part `word/header1.xml`).
IMPLEMENTATION SUMMARY: Harness thuần thư viện chuẩn Python (không thêm dep). `make_oracle_fixtures.py` sinh 3 fixture synthetic nội dung biết trước (tái dùng `ports/ios/OOXMLKit/scripts/fixtures/ooxml_common.py`, không copy-paste): XLSX 1 sheet + xf đậm ở index 1; DOCX 4 đoạn + bảng + header; PPTX 2 slide + ghi chú + đủ master/layout/theme. `edit_oracle.py` lái engine qua stdio JSON: mỗi op → lưu (delta hoặc full) → MỞ LẠI bằng tiến trình engine MỚI đọc lại khẳng định → `structural_check` (zip testzip, ET.parse mọi part, [Content_Types] phủ hết, rels resolve) → `libreoffice_check` (soffice headless → PDF). `run.sh` build release + sinh fixture + chạy + dọn build. KHÔNG sửa `Sources/` OOXMLKit.
FILES CHANGED: tests/ios/edit-oracle/make_oracle_fixtures.py; tests/ios/edit-oracle/edit_oracle.py; tests/ios/edit-oracle/run.sh; tests/ios/edit-oracle/fixtures/{oracle-sheet.xlsx,oracle-word.docx,oracle-deck.pptx}; tests/ios/edit-oracle/results.json; docs/ios/EDIT-FIDELITY-ORACLE-2811.md; docs/ios/HANDOFF-EDIT-ORACLE-2811.md.
COMMANDS RUN: build release `ooxml-engine` qua heavy-lock (exit 0); sinh fixture + smoke open/read 3 fixture; chạy `edit_oracle.py` không-LibreOffice (18/18 struct); probe thủ công op ngoài schema (xác nhận từ chối an toàn, không ghi tệp); smoke LibreOffice 1 tệp qua heavy-lock; chạy `edit_oracle.py` đầy đủ + LibreOffice qua heavy-lock; `swift test --scratch-path <scratch>` qua heavy-lock; dọn scratch build.
BUILD RESULT: PASS — `swift build -c release --product ooxml-engine` exit 0 (Linking ooxml-engine complete 42.03s).
TEST RESULTS: PASS — oracle 21 op: **18 SAFE · 0 DEGRADES · 3 UNSUPPORTED**, LibreOffice ON toàn bộ (mọi tệp SAFE mở sạch → PDF). SAFE delta: X1–X5 (XLSX ô chuỗi/số/công thức/xóa/style có sẵn), D1–D7 (DOCX chữ đoạn/thay/chèn/thêm/căn lề/ô bảng/header), P1–P4 (PPTX tiêu đề/nội dung/ghi chú/đổi tên shape); SAFE full-save: X6 (bold ô ad-hoc), D8 (bold run). UNSUPPORTED (từ chối an toàn, không ghi tệp): X7/D9 (đậm qua delta), P5 (đậm run slide — không có API). `swift test` (toàn suite OOXMLKit): PASS — Executed 711 tests, with 0 failures (0 unexpected) in 157.866s (TEST_EXIT=0).
KNOWN FAILURES: Không có op DEGRADES. Office COM trên Windows CHƯA chạy (COM không có trên macOS) — còn nợ xác minh Word/Excel/PowerPoint thật mở tệp đã lưu. Fixture là synthetic; chưa đo trên tệp khách thật (ngoài scope, read-only tránh dữ liệu khách).
RISKS: Verdict dựa trên fixture synthetic + LibreOffice (không phải Office thật). Delta XLSX đường "patch" vs "dom": mọi case ô ở đây đi đường patch; tệp lớn/công thức chia sẻ/mảng có thể rơi đường dom (đã có test riêng của thư viện). In đậm/nghiêng qua delta cho di động hiện BẤT KHẢ (xem đề xuất INBOX-WIN).
DEPENDENCIES/BLOCKERS: None cho phiếu này. Mục UNSUPPORTED cần chủ thư viện OOXMLKit bổ sung (dưới đây) — không sửa ở phiếu này.
NEXT ACTION: Review harness + ma trận. Gửi INBOX-WIN (dưới) cho chủ thư viện. UI iOS: bật SỬA-LƯU cho các op SAFE delta; nút Đậm/Nghiêng tạm chưa bật cho đường delta tới khi thư viện bổ sung. Không push/force từ phiếu này.

---

## Đề xuất INBOX-WIN (gửi chủ thư viện OOXMLKit)

> **[INBOX-WIN] EDIT-ORACLE-2811 — bổ sung op định dạng ký tự vào tầng delta save (iOS)**
>
> Oracle round-trip (21 op, LibreOffice pilot ON, `docs/ios/EDIT-FIDELITY-ORACLE-2811.md`) xác nhận **18 op SAFE**
> để bật SỬA-LƯU trên iOS ngay. Ba lỗ hổng đều là **định dạng ký tự khi lưu qua ĐƯỜNG DELTA** — hiện engine
> từ chối an toàn (trả `unsupported`, không ghi tệp), nên tính năng chưa có cho di động. Đề nghị bổ sung:
>
> 1. **DOCX — thêm op định dạng run vào `docx.save` delta `paragraphs`.** Năng lực đã có ở `doc.setRunEffect`
>    (bold/italic/underline/strike/caps/…) nhưng chưa có trong schema delta. Đề xuất op kiểu
>    `{op:"runEffect", index, run, effect:"bold"|"italic"|…, on:true}` (hoặc gộp vào `setText` kèm thuộc tính run).
>    Hiện: `docx.save` delta `{paragraphs:[{op:"setBold",…}]}` → `unsupported:["paragraphs[0]: setBold"]`, không ghi tệp.
> 2. **XLSX — cho `xlsx.save` delta `cells` tạo định dạng đậm/nghiêng mới (không chỉ `styleIndex` có sẵn).**
>    Năng lực đã có ở `sheet.format(bold/italic/…)` (luôn tạo xf mới) nhưng delta chỉ nhận `styleIndex` đã tồn tại.
>    Đề xuất cho `cells` nhận `format:{bold,italic,underline,fontColor,fillColor,numberFormat,…}` rồi engine tự sinh xf.
>    Hiện: delta `cells[{…,"bold":true}]` → `unsupported:["cells[0].bold"]`, không ghi tệp.
> 3. **PPTX — thêm API định dạng run cho slide (toàn bộ còn thiếu).** Khác DOCX/XLSX, slide KHÔNG có op định dạng
>    ký tự ở cả đường tương tác lẫn delta. Đề xuất `slide`/`shape` run-effect (bold/italic/size/color) + đưa vào
>    `pptx.save` delta. Hiện: delta `{op:"shape.setBold",…}` → `unsupported:["slides[0]: shape.setBold"]`, không ghi tệp.
>
> Phụ: cân nhắc cho `doc.read`/engine lộ chữ header/footer để client (và oracle) đọc-lại được stories mà không phải
> giải nén part thủ công. Còn nợ chung: xác minh Office COM trên Windows cho tệp đã lưu.
