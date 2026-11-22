/**
 * VN Office — Unit Tests: mở tệp Sheet KHÔNG được tuần tự hóa cả sổ đang mở
 *
 * VÌ SAO CÓ BÀI NÀY
 * `_applyOpenedWorkbookResult()` từng mở đầu bằng `previous = { content: this.serializeToFods() }`
 * để có bản lùi nếu việc mở thất bại. Nghĩa là MỖI LẦN mở tệp, app tuần tự hóa CẢ sổ đang
 * mở ra chuỗi FODS ngay trên luồng giao diện — với sổ 1,65 triệu ô (lan14) là hàng chục
 * giây đến vài phút app đứng im, mà đường thành công không bao giờ dùng tới bản lùi đó.
 *
 * Nay dùng `_snapshotGridForOpen()` (chụp theo tham chiếu, gần như miễn phí) — đúng cơ chế
 * mà `_commitWorkbook()` vốn đã tin cho giai đoạn dựng mô hình.
 *
 * Hai điều bài này khóa lại:
 *   1. Mở tệp THÀNH CÔNG không gọi `serializeToFods()` lần nào.
 *   2. Cặp chụp/khôi phục theo tham chiếu lùi lại được ĐẦY ĐỦ: khóa bị thay giá trị, khóa
 *      mới thêm vào, và khóa bị xóa đều trở về đúng như trước.
 */

import { SheetAdapter } from "../../adapters/libreoffice/sheet/sheet-adapter.js";

export async function runSheetOpenRollbackTests() {
  const results = [];
  // Bộ chạy chung (tests/run-tests.js) đọc đúng hai khóa `pass` và `error`.
  const test = (name, fn) => {
    try {
      fn();
      results.push({ name, pass: true });
    } catch (error) {
      results.push({ name, pass: false, error: String(error?.message || error) });
    }
  };
  const asyncTest = async (name, fn) => {
    try {
      await fn();
      results.push({ name, pass: true });
    } catch (error) {
      results.push({ name, pass: false, error: String(error?.message || error) });
    }
  };

  await asyncTest("Mở tệp thành công KHÔNG gọi serializeToFods (không đơ sổ lớn)", async () => {
    const adapter = Object.create(SheetAdapter.prototype);
    let soLanSerialize = 0;
    let soLanChupNhanh = 0;
    const grid = { sheets: ["Sheet1"], sheetsData: { Sheet1: new Map([["A1", { v: 1 }]]) } };
    Object.assign(adapter, {
      grid,
      sourceFileName: "cu",
      sourceFilePath: "C:\\docs\\cu.xlsx",
      isDirty: false,
      documentProperties: {},
      isFinal: false
    });
    adapter.serializeToFods = () => { soLanSerialize += 1; return "<fods/>"; };
    const chupThat = SheetAdapter.prototype._snapshotGridForOpen;
    adapter._snapshotGridForOpen = function (...args) { soLanChupNhanh += 1; return chupThat.apply(this, args); };
    adapter.loadFromFods = () => true;
    adapter.shell = {
      setStatus() {},
      resetDocumentChrome() {},
      clearNotification() {}
    };

    const ok = await adapter._applyOpenedWorkbookResult(
      { status: "ok", content: "<office:document/>", fileName: "moi.xlsx", sourcePath: "C:\\docs\\moi.xlsx" },
      () => {}
    );

    if (ok !== true) throw new Error("mở tệp phải trả về true");
    if (soLanSerialize !== 0) {
      throw new Error(`serializeToFods bị gọi ${soLanSerialize} lần trên đường mở tệp — đây đúng là nguyên nhân đơ`);
    }
    if (soLanChupNhanh !== 1) {
      throw new Error(`phải chụp theo tham chiếu đúng 1 lần, thực tế ${soLanChupNhanh}`);
    }
    if (adapter.sourceFilePath !== "C:\\docs\\moi.xlsx" || adapter.isDirty !== false) {
      throw new Error("trạng thái tệp mới chưa được đặt đúng");
    }
  });

  test("Chụp/khôi phục theo tham chiếu lùi lại đầy đủ (thay, thêm, xóa khóa)", () => {
    const adapter = Object.create(SheetAdapter.prototype);
    const duLieuCu = new Map([["A1", { v: "cu" }]]);
    const grid = {
      sheets: ["Sheet1"],
      sheetsData: { Sheet1: duLieuCu },
      activeSheet: "Sheet1",
      seSoiXoa: "con day",
      _renderSheetTabs() {},
      switchSheet() {},
      updateStatus() {}
    };
    adapter.grid = grid;

    const anhChup = adapter._snapshotGridForOpen();

    // Giả lập đúng kiểu thay đổi mà `_commitWorkbook()` gây ra: GÁN đối tượng mới, thêm
    // khóa mới, và xóa một khóa cũ.
    grid.sheets = ["Moi"];
    grid.sheetsData = { Moi: new Map([["B2", { v: "moi" }]]) };
    grid.activeSheet = "Moi";
    grid.khoaMoiToanhThem = 123;
    delete grid.seSoiXoa;

    adapter._restoreGridAfterFailedOpen(anhChup);

    if (grid.sheets.length !== 1 || grid.sheets[0] !== "Sheet1") throw new Error("danh sách sheet chưa lùi lại");
    if (grid.sheetsData.Sheet1 !== duLieuCu) throw new Error("dữ liệu sheet không còn là ĐÚNG đối tượng cũ");
    if (grid.sheetsData.Moi !== undefined) throw new Error("sheet của tệp mở lỗi vẫn còn");
    if (grid.activeSheet !== "Sheet1") throw new Error("sheet đang mở chưa lùi lại");
    if (grid.seSoiXoa !== "con day") throw new Error("khóa bị xóa chưa được đặt lại");
    if ("khoaMoiToanhThem" in grid) throw new Error("khóa mới thêm chưa bị dọn");
  });

  return results;
}
