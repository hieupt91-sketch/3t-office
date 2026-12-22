# AUDIT_FUNCTIONS — 3T Office (DOC / SHEET / SLIDE)

> Phase 1 — Khảo sát & lập danh mục tính năng. **Chưa sửa code** (theo chỉ thị QA mục 14).

## Môi trường
- Bản cài thật: `%LOCALAPPDATA%\VNOffice\app-install`, phiên bản **0.9.16**.
- Mã nguồn: worktree `vn-main` @ `91a822a9` (E:\VNOffice-merge-1711).
- Kiểm thử tương tác: qua CDP trên bản cài (chuột/phím thật), KHÔNG dùng API nội bộ để thay thao tác.
- Ngày bắt đầu: 28/11/2026.

## Chú giải trạng thái
`CHUA_TEST` → `PASS` | `FAIL` | `BLOCKED` | `NOT_IMPLEMENTED` | `NOT_APPLICABLE`. Không gộp BLOCKED/NOT_IMPLEMENTED vào PASS.

## Tổng quan danh mục (trích từ định nghĩa ribbon)
| App | Tab | Nhóm | Lệnh ribbon |
|---|---|---|---|
| DOC (Writer) | — | — | xem phụ lục |
| SHEET | — | — | xem phụ lục |
| SLIDE | — | — | xem phụ lục |
| **Tổng** | **38** | **148** | **887** |

Chi tiết phân cấp đầy đủ (tab → nhóm → lệnh, kèm `commandId`): **`_ribbon-catalog.md`** (phụ lục tự sinh từ `extract-ribbon.mjs`).
Ngoài ribbon còn: context menu (chuột phải), hộp thoại (dialog), submenu, thanh công cụ nổi (mini-toolbar), thanh trạng thái — sẽ kiểm kê khi test từng app.

## Định dạng tệp 3T Office tuyên bố hỗ trợ (từ bộ lọc Mở/Lưu trong mã)
- Văn bản: `.docx`, `.doc`, `.odt`, `.rtf`, `.txt`, (xuất `.pdf`)
- Bảng tính: `.xlsx`, `.xls`, `.ods`, `.csv`, (xuất `.pdf`)
- Trình chiếu: `.pptx`, `.ppt`, `.odp`, (xuất `.pdf`)

Mỗi định dạng cần kiểm: mở đúng, lưu đúng, mở lại (round-trip), và **mở ở Office khác không lỗi định dạng** (trọng tâm P16/P18).

## Kế hoạch kiểm thử (điền trạng thái khi chạy)
Mỗi dòng lệnh trong `_ribbon-catalog.md` sẽ được gán trạng thái + (nếu FAIL) mã lỗi `DOC-xxx/SHEET-xxx/SLIDE-xxx` trong `MASTER_FIX_PLAN.md`.

### Khối kiểm thử bắt buộc (theo chỉ thị)
- DOC: tài liệu dài 50–100 trang, nhiều chương/mục/bảng/ảnh/header-footer/mục lục/footnote; soạn–lưu–đóng–mở lại–sửa đầu/giữa/cuối.
- SHEET: workbook ≥10.000 dòng, nhiều sheet, công thức liên sheet, CF, sort/filter/freeze, biểu đồ; đối chiếu kết quả độc lập.
- SLIDE: deck 30–50 slide, nhiều layout, ảnh/bảng/biểu đồ, hiệu ứng; tạo/nhân bản/xóa/sắp xếp/slideshow.
- Tích hợp: cùng một phiên, DOC→SHEET→SLIDE→DOC, kiểm ảnh hưởng chéo.
- Phím tắt: ma trận Ctrl+A/C/X/V/Z/Y/S/O/N/P/F/H, B/I/U, Home/End, điều hướng… theo ngữ cảnh.
- Hiệu năng: thời gian khởi động/mở/lưu/chuyển module, CPU/RAM, console/network.

## Trạng thái Phase 1
- [x] Lập danh mục lệnh ribbon (38 tab / 148 nhóm / 887 lệnh) — `_ribbon-catalog.md`
- [x] Liệt kê định dạng tệp hỗ trợ
- [ ] Kiểm kê context menu / dialog / submenu từng app
- [ ] Phân loại dùng chung vs riêng, điểm trùng lặp
- [ ] (sau đó) chạy kịch bản tương tác thật & điền trạng thái
