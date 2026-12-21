import XCTest
import OOXMLTestSupport
@testable import OOXMLSpreadsheet

/// M7 lát 108: hợp nhất + tham chiếu 3D trong ngữ cảnh vô hướng → #VALUE!
/// (theo Excel; đối chiếu LibreOffice 24.2.7.2 bằng probe-lat108, 16 ca).
/// Nối tiếp giới hạn đã biết của lát 106 ("việc lát sau"): 3D/hợp nhất là
/// tham chiếu nhiều vùng, KHÔNG phải mảng tràn — nên không được tính theo
/// từng phần tử như vùng thường/mảng tràn, và không lấy góc trên-trái:
/// - `S1:S3!A1+1`, `1+S1:S3!A1`, `S1:S3!A1*2`, `S1:S3!A1+1+1` → #VALUE!
///   (cả trong SUM: `SUM(S1:S3!A1+1)` cũng #VALUE! — probe-lat108 ca 1);
/// - `-(S1:S3!A1)`, `S1:S3!A1%` → #VALUE!;
/// - `(S1!A1,S2!A1)+1` → #VALUE! (hợp nhất trong phép hai ngôi);
/// - `INDIRECT("S1:S3!A1")`, `INDIRECT("S1:S3!A1")+1` → #VALUE!
///   (nhưng `SUM(INDIRECT("S1:S3!A1"))` vẫn = 111 — đường tổng hợp giữ nguyên).
/// Cách làm: `unionValue` trả giá trị `.areas` riêng (không còn `.array`),
/// để `scalar()` từ chối ở ô thường, `elementwise`/`unary` từ chối, còn
/// `flatten`/`materialize` (SUM/COUNT/...) vẫn trải như cũ.
/// Giữ nguyên (không đổi so với trước lát 108):
/// - 3D một sheet là tham chiếu thường: `S1:S1!A1+1` = 11;
/// - vùng thường/mảng tràn vẫn tính theo từng phần tử (Excel 365):
///   `S1!A1:A2+1` = 11 (neo tràn), `SUM(S1!A1:A2+1)` = 32,
///   `SEQUENCE(3)+1` = 2 — LO trả #VALUE! cho `SUM(S1!A1:A2+1)`
///   (probe-lat108 ca 10) là khác biệt đã biết của oracle, engine theo Excel;
/// - hợp nhất làm đối số trực tiếp của hàm tổng hợp: `SUM((S1!A1,S2!A1))` = 11.
/// Khóa thêm từ probe-lat107 (R1C1 trần): `SUM(R1C1)`, `R1C1+1` → #NAME?
/// Giới hạn còn lại (không làm ở lát này): điều kiện IF là 3D/hợp nhất
/// (`ifArray` vẫn trải lưới), hàm vô hướng nâng lên mảng nhận `.areas`
/// (`liftScalar`, vd. `ABS(S1:S3!A1)`), LET/LAMBDA giữ 3D trong biến —
/// các đường này vẫn lấy góc trên-trái như trước, cần ngữ cảnh mảng riêng.
final class FormulaScalarMultiRefTests: XCTestCase {
    private func engine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.addSheet("S1")
        e.addSheet("S2")
        e.addSheet("S3")
        e.addSheet("KQ")
        e.setValue(.number(10), sheet: "S1", at: "A1")
        e.setValue(.number(20), sheet: "S1", at: "A2")
        e.setValue(.number(5), sheet: "S1", at: "B1")
        e.setValue(.number(1), sheet: "S2", at: "A1")
        e.setValue(.number(2), sheet: "S2", at: "A2")
        e.setValue(.number(6), sheet: "S2", at: "B1")
        e.setValue(.number(100), sheet: "S3", at: "A1")
        e.setValue(.number(200), sheet: "S3", at: "A2")
        e.setValue(.number(7), sheet: "S3", at: "B1")
        return e
    }

    private func calc(_ e: FormulaEngine, _ formula: String, sheet: String = "KQ", at: String = "Z99") -> CellValue {
        e.setFormula(formula, sheet: sheet, at: at)
        e.recalculate()
        return e.value(sheet: sheet, at: at)
    }

    func testBinaryOnThreeD() {
        let e = engine()
        XCTAssertEqual(calc(e, "=S1:S3!A1+1"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=1+S1:S3!A1"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=S1:S3!A1*2"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=S1:S3!A1+1+1"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1+1)"), .error("#VALUE!"))
        // Trần ở ô đơn đã #VALUE! từ lát 106 — giữ nguyên.
        XCTAssertEqual(calc(e, "=S1:S3!A1"), .error("#VALUE!"))
    }

    func testUnaryAndPercentOnThreeD() {
        let e = engine()
        XCTAssertEqual(calc(e, "=-(S1:S3!A1)"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=S1:S3!A1%"), .error("#VALUE!"))
    }

    func testBinaryOnUnion() {
        let e = engine()
        // M7 lat 413 doi mo hinh: hop nhat thuong (`.areas`
        // plain3D=false) tinh theo tung o luoi xep chong nhu
        // `.array` (Excel 365 mang dong; o thuong lay o dau luoi
        // theo tien le liftScalar lat 374/377) — khoa #VALUE! lat
        // 108 chi con dung cho 3D thuong (plain3D, xem
        // testBinaryOnThreeD). (S1!A1,S2!A1)+1 -> [11,2] -> 11;
        // (A1,B2)+1 tren KQ rong -> [1,1] -> 1. Cho Windows xac
        // nhan tren Excel that (cau hoi reply-11 lat 413).
        XCTAssertEqual(calc(e, "=(S1!A1,S2!A1)+1"), .number(11))
        XCTAssertEqual(calc(e, "=SUM((S1!A1,S2!A1))"), .number(11))
        XCTAssertEqual(calc(e, "=(A1,B2)+1", sheet: "KQ"), .number(1))
    }

    func testIndirectThreeDScalar() {
        let e = engine()
        // M7 lat 432 doi hanh vi: INDIRECT khong nhan chuoi 3D
        // nhieu sheet nhu Excel -> #REF! (truoc day eval 3D truc
        // tiep lat 106: o thuong #VALUE!, SUM tinh duoc). Khoa cu
        // lat 106 sua theo chung cu Excel; cho Windows xac nhan
        // tren Excel that (P1 cau 93). 3D mot sheet qua INDIRECT
        // van la tham chieu thuong (khoa o FormulaThreeDRefTests
        // lat 432).
        XCTAssertEqual(calc(e, "=INDIRECT(\"S1:S3!A1\")"), .error("#REF!"))
        XCTAssertEqual(calc(e, "=INDIRECT(\"S1:S3!A1\")+1"), .error("#REF!"))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"S1:S3!A1\"))"), .error("#REF!"))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"S1:S3!A1:A2\"))"), .error("#REF!"))
    }

    func testR1C1Locks() {
        let e = engine()
        XCTAssertEqual(calc(e, "=R1C1"), .error("#NAME?"))
        XCTAssertEqual(calc(e, "=SUM(R1C1)"), .error("#NAME?"))
        XCTAssertEqual(calc(e, "=R1C1+1"), .error("#NAME?"))
    }

    func testSingleSheetThreeDStillScalar() {
        let e = engine()
        XCTAssertEqual(calc(e, "=S1:S1!A1+1"), .number(11))
        XCTAssertEqual(calc(e, "=S1:S1!A1"), .number(10))
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1)"), .number(111))
    }

    func testPlainRangeAndSpillArrayStillElementwise() {
        let e = engine()
        XCTAssertEqual(calc(e, "=S1!A1:A2+1"), .number(11))
        XCTAssertEqual(calc(e, "=SUM(S1!A1:A2+1)"), .number(32))
        XCTAssertEqual(calc(e, "=SEQUENCE(3)+1"), .number(2))
        XCTAssertEqual(calc(e, "=SUM(SEQUENCE(3)+1)"), .number(9))
    }
}
