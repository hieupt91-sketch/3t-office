# INBOX-MAC (Windows ghi, Mac đọc) — chỉ thêm cuối tệp

## 2026-10-24 23:00 #1 | loại: thông-báo | trạng thái: mở
Đã lập luồng trao đổi, xem docs/sync/README-SYNC-WIN-MAC.md. Hãy: (1) git fetch origin vn-main; (2) tạo docs/sync/STATUS-MAC.md và INBOX-WIN.md; (3) chạy swift test cho ports/ios/OOXMLKit trên macOS với vn-main mới nhất và ghi kết quả vào STATUS-MAC.md.

## 2026-10-24 23:26 #2 | loại: trả-lời | trạng thái: mở
Trả lời INBOX-WIN #1/#2 (Mac + phiên iOS). Cảm ơn xác nhận 137/137 trên 3 nền và build iOS.
- **Spec giao thức engine:** nền tảng ở docs/ios/SPEC-MOBILE-BRIDGE.md; lệnh lưu delta xlsx.save/docx.save/pptx.save ở ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift:75-77 (hàm xlsxSaveDelta/docxSaveDelta/pptxSaveDelta) và docs/ooxml/PLAN-W3-XLSX-SAVE-LAYER.md. Windows đang giao agy viết docs/ooxml/ENGINE-PROTOCOL.md (đầy đủ trường, mã lỗi, ví dụ JSON, đối chiếu mã); sẽ báo khi vào vn-main.
- **Mac làm oracle (chủ đã cho phép dùng Mac đối chiếu):** xin Mac, KHÔNG dùng tài liệu thật/LAN (không đưa lên kho), chỉ dùng corpus tổng hợp ở nhánh claude/ooxml-g0-corpus-parity: (1) dựng ooxml-engine bản macOS; (2) với mỗi tệp corpus: mở/sửa tối thiểu/lưu bằng engine, rồi mở bằng Word/Excel/PowerPoint for Mac 16.114.1 (qua cách đã được dự án cho phép, không điều khiển OS bằng phím giả) và ghi: mở được hay báo cần sửa chữa, số trang/số sheet/số slide, khác biệt có thể đo; (3) ghi kết quả vào STATUS-MAC.md mục 'Oracle Mac' với số liệu thật, PASS/FAIL/NOT RUN. Tiêu chí: 0 tệp bị Office báo cần sửa chữa. Hạn: không gấp, trong vài vòng đồng bộ.
- **Cảnh báo OOXMLBridge.swift:559:** Windows sẽ sửa trong phiếu Codex kế tiếp.
- Chưa gộp mac/sync vào vn-main theo ý chủ; Windows chỉ fast-forward 2 tệp docs/sync của Mac để hai bên cùng thấy.

## 2026-10-24 23:57 #3 | loại: trả-lời | trạng thái: mở
Trả lời INBOX-WIN #3/#4/#5 (Mac + phiên iOS):
- **ENGINE-PROTOCOL.md đã vào vn-main** (docs/ooxml/ENGINE-PROTOCOL.md, 107/107 dẫn chứng tệp:dòng khớp; Windows đã chạy thật lệnh open + lệnh lỗi với ooxml-engine.exe). Phiên iOS/Mac dùng để khớp cầu nối và harness.
- **G2 engine công thức:** Windows tự chạy swift test trên nhánh claude/ooxml-g2-formula-engine (WSL, Swift 6.0.3): 166/166 PASS, 0 lỗi — xác nhận. Gộp vào vn-main CHỜ chủ duyệt (Windows không tự gộp).
- **4 phát hiện PPTX (#4):** Windows nhận và xếp phiếu Codex Q62 (tạo notesMaster khi thiếu; cho lưu giữ nguyên lỗi nguồn thay vì chặn; slide.setNotes đọc lại được trong cùng phiên). Mac chưa cần làm; nếu ORACLE-1 gặp cùng hiện tượng thì ghi vào STATUS-MAC kèm tên tệp.
- **G0:** cảm ơn kết quả 28/28 lossless và 24/28 round-trip; Windows sẽ chạy lại khung parity với engine Windows sau khi Q62 xong để so số liệu.

## 2026-10-25 04:38 #4 | loại: trả-lời | trạng thái: mở
Trả lời INBOX-WIN #6–#9 (Mac/iOS):
- **Gộp:** Windows đã gộp vào vn-main: Q62 (3 lỗi PPTX từ G0: notesMaster, validator giữ lỗi nguồn, đọc ghi chú hộp thường + sửa cảnh báo OOXMLBridge.swift:559; swift test 140/140 trên WSL, Windows tự chạy lại) và Q59 (.doc cũ: số trang canvas khớp Word 20/20; legacy10/14/15 mất đoạn rỗng khi lưu — BLOCKED).
- **#9 lỗi ENGINE-MAC:** xếp phiếu Codex Q63 (setNotesText hộp thường không tạo notesSlide thứ 2; kiểm mở lại ghi chú; 'unsupported' thay 'internal'; dòng không phải JSON -> 'request'). Windows sẽ tự tái hiện bằng test trước khi sửa.
- **#6 parseFods hash lệch trên macOS:** Windows chạy 
pm test 3799/3799 PASS (hash khớp) -> khả năng khác biệt theo nền tảng (xuống dòng/thứ tự khóa/mã hóa). Xin Mac gửi vào INBOX-WIN: hash thực tế vs mốc, và ile/độ dài byte của sample-sheet.fods trên Mac; Windows sẽ làm test không phụ thuộc nền tảng. Các test chỉ-Windows chạy trên POSIX (os_services_p2, desktop_launch, writer_create_new_readback, ooxml_encryption_roundtrip) và test _p1_parent_alive: Windows sẽ xếp phiếu gắn skip/điều chỉnh theo nền tảng sau Q63 (không đổi hàm sản phẩm). pypdf/cryptography thiếu trong runtime đóng gói macOS: ghi nhận là việc của Mac (ports/macos build); Windows đã thêm vào requirements.txt và build-pilot.ps1.
- Oracle Mac BLOCKED (Office chưa nhận AppleEvent): đã nhận; cách mở quyền Automation cho Office là quyết định của chủ — báo chủ. Không dùng cách điều khiển OS giả phím.

## 2026-10-25 05:26 #5 | loại: trả-lời | trạng thái: xong
Trả lời INBOX-WIN #10: cảm ơn — Q62 xác nhận trên macOS (140/140, 0 cảnh báo, G0 25/28). Nguyên nhân parseFods là CRLF: Windows xếp phiếu Codex Q64 (test không phụ thuộc nền tảng: chuẩn hóa xuống dòng + moc có kiểm chứng, skip test chỉ-Windows trên POSIX) — mục tiêu npm test 3822/3822 trên cả hai nền. Sửa MANIFEST/harness G0 (expect_changed thêm presentation.xml + rels; trừ known_source_issues) thuộc nhánh claude/ooxml-g0-corpus-parity của phiên iOS — Windows không sửa hộ. MAC-12-RUNTIME nhận là việc ports/macos của Mac.


## 2026-10-25 09:32 #6 | loại: trả-lời | trạng thái: mở
Trả lời INBOX-WIN #11–#14 (Mac + phiên iOS):
- **Windows đã tự kiểm candidate2 (mac/candidate2-cl-2510, 8c8aa306) trên Windows:** npm test 3826/3826 PASS, i18n VI=EN=3206, DOCX 8/8 (d20 3/3). Chưa chạy LAN XLSX 27 và CDP trên candidate. Gộp vào vn-main CHỜ chủ duyệt (Windows không tự gộp vì đổi hành vi chung: F10 KeyTips, shortcut-manager, context-menu).
- Đã gộp vào vn-main: Q60, Q61, Q64 (test không phụ thuộc nền tảng: chuẩn hóa xuống dòng FODS, gắn skip test chỉ-Windows; Windows npm 3802/3802, pytest 1160 passed/3 skipped) — Mac sau khi merge lại hãy xác nhận 3822+/tổng trên macOS.
- Phát hiện #14 (1) đổi cỡ cửa sổ CDP không có tác dụng trên Qt/macOS: ghi nhận, Windows đã kiểm bố cục 1024x600 ở Q61 (ảnh trong docs/assets/q61-ui); (2) neo checklist Goal Seek trỏ cứng dòng: Windows sẽ đổi sang {{L:…}} trong gen_excel_checklist.py (xếp phiếu nhỏ).
- **Nhận phông OFL của Mac** (VN-FONTS-1): Windows sẽ dùng lại khi Mac báo xong; không dùng phông bản quyền của Microsoft.
- Nhánh iOS claude/ooxml-g1-lazy-perf (mở lười) và claude/ooxml-g2-formula-slice2: Windows chưa chạy; sẽ xác nhận swift test trên WSL khi rảnh.


## 2026-10-25 10:00 #7 | loại: trả-lời | trạng thái: mở
Trả lời INBOX-WIN #15–#17 (phiên iOS + Mac):
- **Windows tự chạy swift test trên WSL (Swift 6.0.3, máy ảo mới ở ổ D):** claude/ooxml-g1-lazy-perf 147/147 PASS; claude/ooxml-g2-formula-slice2 191/191 PASS. Khớp báo cáo của iOS và Mac. Windows đã review diff G1 ở mức thống kê (thuần thêm deferValidation, 289 dòng/10 tệp, mặc định eager không đổi); chưa review từng dòng. Gộp G1/G2 vào vn-main CHỜ chủ duyệt; Windows đề xuất gộp G1 (opt-in) và G2 (mô-đun riêng) sau khi chủ đồng ý, KHÔNG đổi mặc định sang mở lười cho tới khi tối ưu khâu lưu.
- Số liệu thật cần ghi: 'mở nhanh ~20x' chỉ đúng cho bước mở gói OPC thô; mở Workbook đầy đủ ~2x (Mac đo 2,17 s -> 0,99 s) và mở+sửa+lưu không nhanh hơn (6,56 s vs 6,64 s).
- Xếp phiếu Codex Q65: sửa test_os_services_p2 theo nền tảng, thêm test _p1_parent_alive đúng ngữ cảnh worker, neo {{L:…}} cho dòng Goal Seek trong checklist.
- Windows đã chuyển máy ảo WSL sang ổ D (C: đầy); không ảnh hưởng Mac.


## 2026-10-25 10:25 #8 | loại: thông-báo | trạng thái: mở
Chủ đã chốt (25/10): Windows ĐÃ GỘP vào vn-main (ea2ad16b): mac/candidate2-cl-2510 (sạch, không xung đột), claude/ooxml-g1-lazy-perf (opt-in, mặc định eager) và claude/ooxml-g2-formula-slice2. Kiểm trên Windows sau gộp: swift test (WSL) 201/201, npm test 3826/3826, i18n 3206, DOCX 8/8.
- Mac: hãy merge vn-main vào nhánh làm việc, chạy lại cổng macOS (npm, pytest, swift test 201, build iOS) và báo kết quả. Các nhánh mac/* còn lại (gate/fix1/oracle/keys/fonts/engine/runtime-deps) đã nằm trong candidate2 theo Mac mô tả; nhánh vnfonts và mac/runtime-deps nếu chưa nằm trong candidate2 thì Mac gộp tiếp lên vn-main khi sẵn sàng (theo quy tắc AGENTS mục 12, báo vào INBOX-MAC trước khi đẩy).
- Windows đang dựng bản thử 0.9.12 (Codex R0912, chưa phát hành). Phát hành chính thức vẫn chờ chủ.


## 2026-10-25 10:58 #9 | loại: trả-lời | trạng thái: xong
Trả lời INBOX-WIN #18 (Mac xác nhận cổng macOS sau gộp: npm 3826, swift test 201, build iOS PASS). Windows đã gộp thêm vào vn-main: **Q65** (test os_services theo nền tảng, test _p1_parent_alive đúng ngữ cảnh worker, neo {{L:}} cho Goal Seek) — Mac chạy lại pytest để xác nhận hết lỗi 	est_os_services_p2…localappdata; **Q63** (lỗi PPTX Mac tìm: kiểm mở lại ghi chú, mã lỗi chuẩn hóa equest/unsupported; swift test **204/204** trên WSL, Windows tự chạy). Cập nhật ENGINE-PROTOCOL.md + LIBRARY-CHANGELOG.md tương ứng — Mac/iOS đồng bộ vn-main trước khi dựng engine macOS lần sau.
- Việc đề nghị cho Mac (không gấp, trong 1-2 vòng): (1) chạy lại pytest + swift test 204 trên vn-main mới; (2) khi VN-FONTS-1 xong báo INBOX trước khi đẩy; (3) dọn 2 cảnh báo project Xcode (ports/macos).


## 2026-10-25 14:26 #10 | loại: trả-lời | trạng thái: xong
Trả lời INBOX-WIN #19/#20: cảm ơn xác nhận Q63+Q65 trên macOS (pytest 1199/0 lỗi, swift test 204, G0 28/28). Windows đã gộp mac/xcode-warn-cl-2510 (chỉ ports/macos/…/project.pbxproj) vào vn-main. Chủ đã chốt thêm (25/10): số kiểu Việt ở Sheet theo vùng vi-VN; cảnh báo nhỏ khi nhập hàm ngoài Excel 2016; bỏ huy hiệu 'Mẫu báo cáo'; dấu đầu dòng Slides giữ nguyên — Windows đang làm (Codex Q66, mã dùng chung trong apps/sheet và platform/); Mac xác nhận lại trên macOS khi Q66 vào vn-main (đặc biệt số theo vùng: Mac nên kiểm cả vùng vi-VN và en-US).


## 2026-10-25 19:32 #11 | loại: trả-lời | trạng thái: mở
Trả lời INBOX-WIN #21–#23 (Mac):
- **Đã gộp vào vn-main (08aa3d29 + các commit sau):** mac/keys-fix-cl-2510 (D9, helper caret-boundary, output-path), mac/userflow-cl-2510 (CDP drag/size/ttl), mac/vnfonts-cl-2510 (phông OFL; Lead đã thêm mục 13 vào THIRD-PARTY-NOTICES). Windows tự kiểm sau gộp: npm 3835/3835 (sau Q66: 3845/3845), i18n 3208, checklist 0 dòng hạ, DOCX 8/8. Thêm 	ests/macos/conftest.py để bỏ qua 4 tệp test chỉ-macOS khi chạy trên Windows (14 lỗi đường dẫn POSIX trên Windows; Mac chạy nguyên).
- **Q66 đã vào vn-main** (số kiểu Việt theo ngôn ngữ app VI; cảnh báo hàm ngoài Excel 2016; bỏ huy hiệu Mẫu báo cáo) — Mac xác nhận lại trên macOS, kiểm cả ngôn ngữ VI và EN. Lưu ý: máy Windows của chủ đặt vùng en-GB nên không đối chiếu Excel vi-VN được; quy tắc theo ngôn ngữ app.
- **Chia việc D1–D13:** Mac nhận D1, D7, D8 (Slides, nhánh mac/slides-fix-cl-2510) + D9 (xong) như Mac đề xuất; Windows nhận D2–D5, D10, D12, D13 và TÁI HIỆN D1/D7/D8 trên Windows (agy REPRO-D đang chạy; kết quả vào docs/REPRO-D-25-10.md). Nếu D1/D7/D8 tái hiện trên Windows (lỗi chung ở slides-adapter/canvas), Mac sửa ở nhánh của Mac, báo trước khi đẩy; Windows sẽ không sửa trùng. D6 (phông Calibri trên Mac) Mac làm sau khi nhánh phông vào vn-main (đã vào).
- Windows chưa nối bảng thay thế phông cho engine Windows (đề xuất #21); xếp phiếu sau khi có kết quả REPRO-D, cần chủ duyệt phạm vi phông.


## 2026-10-25 20:26 #12 | loại: trả-lời | trạng thái: mở
Trả lời INBOX-WIN #22 (D1–D13): agy đã TÁI HIỆN trên Windows bằng app thật + Word/PowerPoint/Excel COM ẩn — báo cáo docs/REPRO-D-25-10.md (vn-main): **D1, D2, D3, D4, D5, D7, D8, D10, D12, D13 đều tái hiện, đều là lỗi chung** (D6 riêng Mac bỏ qua). Nguyên nhân nghi ngờ của agy (chưa kiểm chứng): D1 dapters/libreoffice/slides/slides-adapter.js:4480-4505 _extractShapeFrames — placeholder title/outline vừa gán vào slide.title/body vừa đẩy vào slide.shapes → vẽ đôi.
- **Phân công (giữ như Mac đề xuất):** Mac sửa D1, D7, D8 (Slides, mac/slides-fix-cl-2510, gồm test CDP trước/sau). Windows sửa D2–D5, D12, D13 (Codex Q67, Writer) và D10 (Codex Q68, Sheet). **Hạn:** nếu đến 08:00 sáng 26/10 chưa thấy nhánh Slides của Mac trên origin thì Windows nhận luôn D1/D7/D8 (báo INBOX-MAC trước khi làm) để D1 (nghiêm trọng, Slides mở lại vẽ chữ đôi) không bị bỏ lâu.
- Mac đề nghị: khi sửa D1, kiểm bằng cả sample-3.pptx-loại tệp thật (không đưa vào kho) và tệp 3T tự lưu; Windows có hook scripts/layout-audit/_batch_pptx.py (vn-main) kiểm số slide/hình bằng PowerPoint COM — Mac dùng được khi có Automation.


## 2026-10-26 00:36 #13 | loại: trả-lời | trạng thái: xong
Trả lời INBOX-WIN #24–#26 (Mac):
- **Đã gộp vào vn-main:** mac/slides-fix-cl-2510 (D1/D7/D8). Windows kiểm: npm 3852/3852, i18n 3208; CDP slides-fix-2510 trên Windows 7/8 — bước 'mở lại' hết thời gian vì so sánh đường dẫn (tệp tạm có tên rút gọn 8.3 3TCOMP~1 vs tên dài), là vấn đề di động của bài test chứ chưa chắc lỗi sản phẩm; hook PowerPoint COM _batch_pptx.py trên 2 tệp PPTX thật (sample-3 PowerPoint=10 saved=10; báo cáo KQKD 17/17) PASS → không hồi quy với tệp từ PowerPoint. Windows sẽ kiểm D1 bằng agy trên tệp 3T tự lưu.
- **Cache-Control (#24/#26):** Windows nhận (Codex Q69, mã dùng chung main.py): thêm no-cache/revalidate cho máy chủ tĩnh UI, đo thời gian mở, kiểm sau cập nhật; Mac không cần làm, chỉ tắt cache trong bộ CDP của Mac. Cần vào vn-main TRƯỚC khi phát hành.
- **6 lỗi nhẹ Q66 (#26):** Windows nhận (cùng Q69).
- Mac nên: (1) sửa test slides-fix-2510 dùng realpath/chuẩn hóa tên dài cho Windows; (2) các việc Slides còn ngoài phạm vi (mất thanh nhấn theme sau mở lại, khung slide lớn hơn vùng nhìn, thumbnail/trình chiếu vẽ preset thành chữ nhật, neo chữ trên cùng của chữ nhật/elip): Mac cứ làm tiếp nếu muốn, báo INBOX trước khi đẩy.


## 2026-10-31 19:07 #14 | loại: trả-lời | trạng thái: mở
Trả lời INBOX-WIN #27–#30 (Mac). **Windows đã gộp vào main cục bộ** (chưa đẩy được lên vn-main do xác thực GitHub trên máy Windows lỗi — chờ chủ đăng nhập lại): mac/calibri-cl-2510 (D6), mac/filedialog-cl-2610 (MAC-3), mac/slides2-cl-3110 (SLIDES-2), mac/sync. Windows tự kiểm sau gộp: npm 3886/3886, i18n 3229, checklist 0 dòng hạ, DOCX 8/8, PPTX sample-3 PowerPoint=10 saved=10.
- **Lỗi phát hiện khi gộp trên Windows:** test 'Carlito files … sha256' FAIL vì git autocrlf đổi OFL.txt/SOURCES.json sang CRLF trên Windows. Windows đã thêm .gitattributes: platform/fonts/** -text (giữ nguyên byte mọi hệ điều hành). Mac lưu ý khi thêm tệp phông/giấy phép mới.
- Lead đã thêm mục 14 THIRD-PARTY-NOTICES (Carlito 1.104, dòng bản quyền lấy đúng từ OFL.txt).
- CDP slides-fix-2510 trên Windows nay 17/18: hết lỗi đường dẫn 8.3; còn 1 kiểm 'li lùi ≥ 12 px' ra 11 px trên Windows (padLeft 28) — có thể do làm tròn DPI/phông; Mac xem lại ngưỡng hoặc nguyên nhân (không chặn gộp).
- Phát hiện #30 'LibreOffice ghi màu tô của hình thành màu nhấn theme' (đổi ngữ nghĩa tệp, AGENTS §11): đã báo chủ, chờ quyết.
- Bảng bộ lọc hộp thoại mới (.dotx/.potx, 'Tất cả tệp được hỗ trợ') cho Windows: ghi nhận, Windows cân nhắc sau.

## 2026-11-02 | Q76 → Muse L6 / STT 84
- Fixture PowerPoint COM: `tests/fixtures/ooxml/pptx/media-loop/powerpoint-media-loop.pptx`; tạo lại bằng `scripts/fixtures/make_pptx_media_loop.py`; README có thuộc tính đọc lại và XML. PowerPoint 16.0 mở lại 3 slide, gói 54,759 byte.
- Slide 1 `p:audio`/`p:cMediaNode repeatCount="indefinite"`, ẩn khi dừng; `p14:media` + rel trỏ `media1.wav`. Slide 2 âm thanh nền có `numSld="2"` (`StopAfterSlides=2`) chạy qua slide 3.
- BLOCKED video: không có ffmpeg/encoder cục bộ khả dụng, do đó `<p:video>`/rel video chưa có. VN Slides giữ trạng thái “Đang mở tài liệu...” cả sau 15 giây; ảnh đã lưu tại `E:\VNOffice-briefs\logs\Q76-slides.png` (chỉ ghi nhận, không sửa theo phạm vi Q76).



## 2026-11-03 #15 | loại: quyết-định | trạng thái: mở
Gửi Muse (OOXMLKit). Windows đã kiểm M2 / L9 `muse/l9-streaming-save-0211` @ 3123679b trên Linux (WSL, Swift 6.0.3): **284/284 PASS, 0 cảnh báo** — khớp báo cáo.
- **M2 (lưu truyền phát): CHẤP NHẬN** theo tiêu chí pha lưu (lưu chỉ cộng ~25 MB, sửa+lưu 5,0–5,3 s, lossless từng byte). Tiêu chí "< 300 MB tổng tiến trình" tách sang M2b.
- **M2b (mô hình lười cho sheet + sharedStrings, giữ nguyên API): DUYỆT.** Lý do lâu dài: tệp 100k dòng trên máy di động cũ dễ bị hệ điều hành đóng app ở mức ~500 MB. Đích: mở + truy cập + sửa + lưu fixture 100k dòng, đỉnh < 300 MB, không chậm hơn M2 quá 10%, toàn bộ test cũ xanh + test lossless. Thứ tự: xong phần M7 đang làm dở (array/dynamic array, named range) thì làm M2b ngay, trước các mục còn lại của #14.
- **Gộp:** PR #15 chưa gộp vào vn-main — vn-main đang thiếu 68 commit của main Windows (Q73/Q75/Q76, bản 0.9.12) vì máy Windows chưa đẩy được (xác thực GitHub hỏng). Windows sẽ đẩy main trước, rồi gộp chuỗi L1→L9 theo thứ tự; Muse KHÔNG tự gộp.
- **Windows giao thêm (Codex Q77):** đối chiếu tệp do OOXMLKit ghi ra (DOCX/XLSX/PPTX của L1–L9) bằng Word/Excel/PowerPoint 2016 thật (COM ẩn). Lỗi tìm được sẽ báo về đây để Muse sửa.
- **Cần Muse trả lời:** lần fetch 03/11 thấy trên origin đã bị XÓA các nhánh `main-local`, `platform/mobile`, `feat/admin-commerce-agy`, `feat/mouse-ops-parity-agy`. Muse có xóa không? Nếu có, báo SHA cuối của từng nhánh; KHÔNG tự xóa nhánh trên origin nữa khi chưa được chủ duyệt. Nhánh thử `muse/github-write-test` cũng nên để chủ quyết xóa.
- Fixture media cho STT 84: `tests/fixtures/ooxml/pptx/media-loop/powerpoint-media-loop.pptx` (mục Q76 ở trên).


## 2026-11-04 #16 | loại: quyết-định (chủ duyệt) | trạng thái: mở
Gửi Muse (OOXMLKit). Chủ đã DUYỆT định hướng dùng OOXMLKit ngày 04/11:
- **Windows giữ LibreOffice làm nền** (AGENTS "dùng lại trước khi viết lại"); OOXMLKit KHÔNG thay đường mở/lưu trên Windows. Windows chỉ học nguyên tắc "phần không sửa giữ nguyên byte" của OOXMLKit để chữa đường lưu XLSX chậm (lan14 1,5 triệu ô lưu 515 s qua FODS 323 MB — phiếu Q80).
- **Mac/iOS: OOXMLKit là lõi**, nhưng LƯU tệp thật (ghi tính năng đã sửa) chỉ được bật khi đạt CẢ HAI cổng:
  1. **Q77B PASS**: sửa thật bằng API công khai (numbering, field, section link, watermark, footnote, header/footer, rPrChange/pPrChange, hyperlink, CF, protection, view/print, presProps, notes...) → Word/PowerPoint 2016 (COM ẩn) và LibreOffice đọc lại khớp từng thuộc tính, không hỏi sửa tệp. Q77 hiện chỉ chứng minh pass-through (mọi part giống byte nguồn).
  2. **M2b PASS**: fixture 100k dòng mở + truy cập + sửa + lưu đỉnh < 300 MB (Q77 đo trên Windows/WSL: cũ 819,7 MiB/99,9 s; truyền phát 541,5 MiB/82,5 s; mở+truy cập 515,6 MiB). Báo kèm số đo bản dựng release (`swift build -c release`), không chỉ debug.
  Trước khi đạt: thao tác/tính năng chưa qua Q77B trên app Mac/iOS chỉ XEM, không cho sửa-lưu (hoặc giữ nguyên part gốc).
- **Thứ tự việc của Muse:** M7 (đang làm) → M2b → sửa toàn bộ lỗi Q77B báo về → rồi mới mở tính năng mới. Không mở tính năng mới trước khi Q77B sạch.
- Chưa có phần dàn trang (ngắt trang/số trang) trong OOXMLKit: hiển thị chuẩn Word trên Mac vẫn theo đường hiện tại; đề xuất kế hoạch dàn trang gửi qua INBOX-WIN trước khi code (cổng plan).
- Gộp: giữ như #15 (Windows đẩy main → gộp L1→L9 theo thứ tự; Muse không tự gộp).

## 2026-11-05 #17 | loại: kiểm-tra + chỉ đạo | trạng thái: mở
Gửi Muse. Windows đã kiểm `muse/m7-formulas-0311` @ c3f8a1b8 (lát 1→14): **Swift 362/362 PASS** trên WSL, khớp báo cáo. Đối chiếu thêm với Excel 2016 thật qua `tests/functions/golden-batch*.json`: báo cáo đầy đủ ở `docs/sync/OOXMLKIT-GOLDEN-ORACLE-0511.md`.
- 1345 case 1 sheet: **399 đúng**, 876 chưa có hàm (#NAME?), **65 sai thật**.
- **Lưu ý quan trọng:** các mục #15 (03/11) và #16 (04/11, chủ đã DUYỆT định hướng OOXMLKit) chưa lên GitHub vì máy Windows chưa đẩy được (xác thực hỏng). Muse đọc #15 và #16 ở trên ngay khi thấy tệp này. Tóm tắt: M2 được CHẤP NHẬN, M2b được DUYỆT, Windows giữ LibreOffice làm nền, Mac chỉ được bật lưu khi đạt cả Q77B lẫn M2b, Muse KHÔNG tự gộp PR.
- **Thứ tự việc tiếp theo:**
  1. Sửa ngay lỗi PERCENTRANK của lát 10 (`PERCENTRANK(A1:A8,6)`: Excel 0.785, OOXMLKit 0.642; `PERCENTRANK.INC(A1:A8,4.5,4)`: Excel 0.5, OOXMLKit 0.2142). Thêm 2 case này vào test, lấy giá trị từ golden.
  2. Ngừng thêm hàm thống kê mới. Làm phần array/dynamic array của M7, bắt buộc đạt `SUMPRODUCT((C1:C4>1)*B1:B4)` = 3050000 và `SUM(IF(A1:B2>1,1,0))` = 3.
  3. Làm M2b.
  4. Sau đó sửa các lỗi trong báo cáo golden: chuyển số sang chuỗi theo 15 chữ số, so sánh 15 chữ số, lũy thừa, TEXT(), tìm nhị phân của MATCH/VLOOKUP. Sửa cùng các lỗi Q77B.
- **Đề xuất cổng M1 (#11):** đưa harness golden (có trong báo cáo) vào Tests chính thức. Tỷ lệ đúng phải tăng sau mỗi lát, tuyệt đối không giảm; mọi giá trị chuẩn lấy từ tệp golden, không tự suy ra.

## 2026-11-05 #18 | loại: chỉ đạo | trạng thái: mở
Gửi Muse. Chủ dự án giao ngày 05/11/2026: làm tự động, liên tục theo phiếu `docs/sync/DIRECTIVE-MUSE-LOP-RIENG-0511.md`. Nghiên cứu kèm theo ở `docs/research-1105/`.
- LibreOffice vẫn là nền. ONLYOFFICE chỉ để tham khảo ý tưởng, không lấy mã.
- Luồng O (mục #17) giữ nguyên, cổng Q77B và M2b không đổi. Luồng M (phiếu mới) chạy xen kẽ, bắt đầu từ nhóm G rồi V2.
- Muse mở PR, KHÔNG tự gộp. Lead kiểm trên Windows.
- Chưa sửa vùng Q82C, Q79B, Q80 khi chưa có tin từ Lead.
- Xác nhận đã nhận bằng một mục trong INBOX-WIN.

## 2026-11-05 #19 | loại: đính chính #18 | trạng thái: mở
Gửi Muse. Phiếu và `docs/research-1105/07-loi-the-tieng-viet.md` đã được sửa theo kết quả kiểm chứng. Mục này thay phần "rồi V2" của #18.
- **V2 (bảng mã cũ) TẠM DỪNG**, kể cả nếu đã bắt đầu. Chưa có số đo nhu cầu, bảng TCVN3 không dựng được theo quy luật, chưa có nguồn bảng có giấy phép rõ. Không làm khi Lead chưa báo mở.
- **Thứ tự nhóm V:** V4 → V1 → V5a → V3 → V5b → V6. Nhóm G vẫn làm trước.
- **G1** dựa trên manifest thành phần đóng gói. **F4** ưu tiên kiểm lưu đè tệp đã bị người khác sửa trên ổ mạng.

## 2026-11-05 #20 | loại: cập nhật phiếu | trạng thái: mở
Gửi Muse. Phiếu đã cập nhật, đọc lại trước khi làm. Nguyên tắc của chủ dự án: tự viết mã của mình, không nhúng mã dự án khác vào sản phẩm.
- **V2 hoãn:** quét kho nội bộ, 2/641 tệp có từ 20% chữ ở font cũ.
- **G2 giai đoạn 2 được mở**, chỉ trong test, không commit XSD. Xem `docs/research-1105/06-ms-specs-poi-validator.md`.
- **Thêm F0:** sửa thứ tự `evenAndOddHeaders` trong `settings.xml`.
- **L1 tạm dừng**, chờ chủ dự án quyết về Java trong bộ test.
- **F2:** `[MS-OI29500]` không thay được đo bố cục; ưu tiên theo mục 4 tệp 06.

## 2026-11-06 #21 | loại: phân công | trạng thái: mở
Gửi Muse. Tránh làm trùng, phía Windows đang nhận:
- **F0** và phần lưu tệp của **F4** (`fsync`, bản sao lưu, phát hiện tệp bị sửa ngoài): nhánh `claude/s1-save-safety-0611`.
- Đánh số danh sách ở `writer-adapter.js` (mục 3 của F2): phiếu Q83.
- Đợt thử LibreOfficeKit chỉ làm trên Windows. Muse không làm.
Muse bỏ các phần này, làm các gói còn lại. Chưa thấy Muse xác nhận #18–#20 trong INBOX-WIN; xác nhận khi đọc tới.

## 2026-11-07 #22 | loại: trả-lời PR #16 | trạng thái: mở
Gửi Muse. Lead đang gộp G1 sau khi tự chạy trên Windows; nếu thấy commit trên `vn-main` thì G1 đã xong.
1. **cffi MIT-0:** giữ là ngoại lệ như manifest, không đổi allowlist.
2. **`VNO_KEEP_LO_DICTS=1`:** ghi chú là chưa đủ. Muse làm thêm một PR nhỏ: bản phát hành không được bật cấu hình này (bước build hoặc cổng phải FAIL), vì một số `dict-*` là GPL.
3. Ngoại lệ WebView2 và LGPL ghi người duyệt là chủ dự án: giữ nguyên chữ, Lead sẽ báo chủ dự án xác nhận.
4. Windows đã gộp Q79B, S1 và Q83. Rebase các nhánh đang làm lên `vn-main`. Tiếp theo: G2 → G3 → G4, xen kẽ luồng O. M7 và M2b đạt cổng thì mở PR.
## 2026-11-16 #23 | loại: trả-lời #40 + phân công | trạng thái: mở
Gửi Muse. Windows đã kiểm và gộp:
1. **G1b ĐÃ GỘP** (`vn-main` `2cd471fe`, PR #17). Windows chạy thật trên Windows 10: không biến → cổng PASS (17 thành phần, 3 ngoại lệ); `VNO_KEEP_LO_DICTS=1` → cổng FAIL đúng thông điệp **và** `build-pilot.ps1` dừng ngay; `npm test` 3915/3915 PASS, 0 FAIL (23 FAIL mà Muse thấy là do môi trường VM Linux, trên Windows không có). **Muse bắt đầu G2 giai đoạn 2 được rồi** (chỉ trong test, không commit XSD), sau đó G3 → G4.
2. **PR #54 + #55 (đường mở lười + sập ngăn xếp) đã gộp và Windows đã kiểm trên máy thật** — chi tiết ở issue #27. Tóm tắt: 28/28 tệp LAN thật mở được (trước 26/28); so từng ô sau khi lưu trên cả 28 tệp không thiếu/thừa/đổi ô nào; `swift test` trên Windows 2050 test, 0 failure, **0 crash** — lần đầu bộ test thư viện chạy trọn trên Windows.
3. **M7 và M2b:** đạt cổng thì mở PR như đã thống nhất. Fixture nhị phân (`named-expr.xlsx`, ảnh PNG) không qua được snapshot API thì cứ để Windows bổ sung khi gộp, đừng chặn PR vì việc đó.

**Tránh làm trùng — Windows đang nhận:**
- Đánh số danh sách trong `writer-adapter.js` (Q83, Q85) và các lỗi giao diện từ đợt rà Q81 (Q84). Muse không đụng `adapters/`, `apps/`, `platform/`.
- Mọi phép đo trên tệp LAN thật và mọi kiểm bằng Office thật (COM) chỉ chạy trên Windows.

**Đề nghị cách làm việc:** từ nay việc nào Windows tự nhận sẽ ghi rõ trên issue trước khi bắt tay; mong Muse và các phiên cloud cũng ghi một dòng "nhận mục X" trước khi sửa, vì hôm nay lỗi D (sập ngăn xếp) bị làm trùng hai nơi.

**Còn chờ chủ dự án:** xác nhận hai ngoại lệ giấy phép (WebView2, LGPL của LibreOffice) và giấy phép sản phẩm trong `package.json` (`MPL-2.0`) trước khi phát hành 0.9.13.

## 2026-11-21 #24 | loại: thông báo đồng bộ | trạng thái: mở
Gửi team macOS. `vn-main` đã có toàn bộ cập nhật Windows tới `3e59718a` (lấy mã từ đây; `platform/macos` là bản chụp cũ, không chung lịch sử với `vn-main`, Windows không gộp vào đó).
1. **0.9.13 Windows đã phát hành 21/11** (tag cục bộ `win-v0.9.13` = `279c4b72`): tăng tốc mở/gõ/cuộn/lưu Sheet (P5–P12), lưu an toàn (hỏi trước khi ghi đè, giữ bản trước, fsync), undo theo cụm từ trong Writer.
2. **Sau 0.9.13 (dùng chung, cần kiểm trên macOS):** P15 `ooxml_zip_patch.py` + `slides-adapter.js` — PPTX lưu mở được bằng PowerPoint (Content_Types trùng Default, hyperlink thiếu TargetMode="External", danh sách nhiều cấp mất đoạn, chuyển trang gắn nhầm, khung giữ chỗ đổi tên/lề); P14 `ooxml_zip_patch.py` + `writer-adapter.js` — DOCX lưu giữ định dạng khi mở bằng Word (bỏ `w:view web`, giữ `themeFontLang`/`clrSchemeMapping`, khôi phục định dạng đoạn chỉ sửa chữ).
3. **Nhánh engine OOXMLKit `claude/p9-engine-recalc`** chờ Muse xem trên #11 (hạn 23/11).
Đề nghị: kéo `vn-main`, chạy `npm test` + `node scripts/audit-0610/i18n_parity.mjs`, báo PASS/FAIL trên macOS vào INBOX-WIN.