import XCTest
import OOXMLTestSupport
@testable import OOXMLSpreadsheet

/// M7 lát 106: tham chiếu 3D — `S1:S3!A1`, `SUM(S1:S3!A1:A2)` (cộng dồn cùng
/// vùng trên các sheet liên tiếp), kèm rà soát các nhóm còn lại.
/// Dữ liệu kiểm: S1 A1=10 A2=20 B1=5; S2 A1=1 A2=2 B1=6; S3 A1=100 A2=200 B1=7.
/// Đối chiếu LibreOffice 24.2.7.2 bằng probe-lat106 (20 ca) + probe-lat106b
/// (5 ca); engine theo Excel ở các điểm LO lệch đã biết:
/// - đảo thứ tự `S3:S1!A1` → #REF! (LO vẫn cộng = 111);
/// - sheet lạ `S1:S4!A1` → #REF! (LO #NAME?);
/// - 3D cột nguyên `SUM(S1:S3!A:A)` = 333 (LO 307 — lệch LO chưa rõ nguyên nhân);
/// - 3D hàng nguyên `SUM(S1:S3!1:1)` = 129 (LO 107 — LO chỉ lấy sheet cuối);
/// - dạng nháy `'S1:S3'!A1` (Excel tự sinh) hợp lệ (LO #NAME? cả hai dạng nháy);
///   `'S1':'S3'!A1` không nhận — tokenizer cũng như LO đều trả #NAME?.
/// Chốt hướng `Data!Bang[Col]` (đã hỏi #11, nay khóa bằng test): tham chiếu có
/// cấu trúc KHÔNG nhận định rõ sheet — trực tiếp #NAME?, qua INDIRECT #REF!
/// (khớp LO qua INDIRECT); tên bảng trần vẫn dùng được không cần sheet.
/// Đã sửa ở M7 lát 108: 3D/hợp nhất trong ngữ cảnh vô hướng (phép hai ngôi,
/// toán tử đơn, %, INDIRECT trần) nay → #VALUE! như Excel, nhờ giá trị
/// `.areas` riêng phân biệt với mảng tràn (xem FormulaScalarMultiRefTests).
/// Hàm ngoài nhóm tổng hợp Excel cho phép (INDEX/COUNTBLANK/...) trên 3D
/// chỉ gần đúng. R1C1 trần đã khóa bằng test ở lát 108 (`SUM(R1C1)`,
/// `R1C1+1` → #NAME?); tham chiếu ngoài `[Sách.xlsx]...` vẫn #NAME? —
/// chưa hỗ trợ, việc lát 107 (chờ chốt hướng mô hình liên kết workbook).
final class FormulaThreeDRefTests: XCTestCase {
    private func engine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.addSheet("S1")
        e.addSheet("S2")
        e.addSheet("S3")
        e.addSheet("KQ")
        e.setValue(.string("Ten"), sheet: "Data", at: "A1")
        e.setValue(.string("Gia"), sheet: "Data", at: "B1")
        e.setValue(.string("a"), sheet: "Data", at: "A2")
        e.setValue(.number(10), sheet: "Data", at: "B2")
        e.setValue(.string("b"), sheet: "Data", at: "A3")
        e.setValue(.number(20), sheet: "Data", at: "B3")
        e.setValue(.string("c"), sheet: "Data", at: "A4")
        e.setValue(.number(30), sheet: "Data", at: "B4")
        e.setValue(.string("Tong"), sheet: "Data", at: "A5")
        e.setValue(.number(60), sheet: "Data", at: "B5")
        e.defineTable(SpreadsheetTable(
            name: "Bang1", sheet: "Data",
            ref: CellRange("A1", "B5"),
            columns: ["Ten", "Gia"], headerRowCount: 1, totalsRowCount: 1))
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

    func testParseThreeDRef() throws {
        let one = CellRange("A1", "A1")
        let two = CellRange("A1", "A2")
        XCTAssertEqual(try FormulaParser.parse("=SUM(S1:S3!A1)"),
                       .call("SUM", [.range3D(firstSheet: "S1", lastSheet: "S3", range: one)]))
        XCTAssertEqual(try FormulaParser.parse("S1:S3!A1"),
                       .range3D(firstSheet: "S1", lastSheet: "S3", range: one))
        XCTAssertEqual(try FormulaParser.parse("S1:S3!A1:A2"),
                       .range3D(firstSheet: "S1", lastSheet: "S3", range: two))
        XCTAssertEqual(try FormulaParser.parse("SUM(S1:S3!A1:B1)"),
                       .call("SUM", [.range3D(firstSheet: "S1", lastSheet: "S3", range: CellRange("A1", "B1"))]))
        XCTAssertEqual(try FormulaParser.parse("SUM('S1:S3'!A1)"),
                       .call("SUM", [.range3D(firstSheet: "S1", lastSheet: "S3", range: one)]))
        XCTAssertEqual(try FormulaParser.parse("SUM(S1:S3!$A$1)"),
                       .call("SUM", [.range3D(firstSheet: "S1", lastSheet: "S3", range: one)]))
        XCTAssertEqual(try FormulaParser.parse("SUM(Data:S3!A1)"),
                       .call("SUM", [.range3D(firstSheet: "Data", lastSheet: "S3", range: one)]))
        let wholeCol = CellRange(CellReference(column: 1, row: 1),
                                 CellReference(column: 1, row: CellReference.maxRow))
        XCTAssertEqual(try FormulaParser.parse("SUM(S1:S3!A:A)"),
                       .call("SUM", [.range3D(firstSheet: "S1", lastSheet: "S3", range: wholeCol)]))
        let wholeRow = CellRange(CellReference(column: 1, row: 1),
                                 CellReference(column: CellReference.maxColumn, row: 1))
        XCTAssertEqual(try FormulaParser.parse("SUM(S1:S3!1:1)"),
                       .call("SUM", [.range3D(firstSheet: "S1", lastSheet: "S3", range: wholeRow)]))
    }

    func testSumAcrossSheets() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1)"), .number(111))
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1:A2)"), .number(333))
        XCTAssertEqual(calc(e, "=SUM(S2:S3!A1)"), .number(101))
        XCTAssertEqual(calc(e, "=SUM(S1:S1!A1:A2)"), .number(30))
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1,5)"), .number(116))
        XCTAssertEqual(calc(e, "=SUM(S1:S3!B1)"), .number(18))
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1:B1)"), .number(129))
        XCTAssertEqual(calc(e, "=SUM(S1:S3!$A$1)"), .number(111))
        XCTAssertEqual(calc(e, "=SUM(s1:s3!A1)"), .number(111))
        XCTAssertEqual(calc(e, "=SUM('S1:S3'!A1)"), .number(111))
        XCTAssertEqual(calc(e, "=SUM((S1:S2!A1,S3!A1))"), .number(111))
    }

    func testOtherAggregates() {
        let e = engine()
        XCTAssertEqual(calc(e, "=AVERAGE(S1:S3!A1)"), .number(37))
        XCTAssertEqual(calc(e, "=COUNT(S1:S3!A1:A2)"), .number(6))
        XCTAssertEqual(calc(e, "=MIN(S1:S3!A1:A2)"), .number(1))
        XCTAssertEqual(calc(e, "=MAX(S1:S3!A1:A2)"), .number(200))
        XCTAssertEqual(calc(e, "=PRODUCT(S1:S2!A1)"), .number(10))
        XCTAssertEqual(calc(e, "=COUNTA(S1:S3!A1:A2)"), .number(6))
    }

    func testWholeColumnRow() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A:A)"), .number(333))
        XCTAssertEqual(calc(e, "=SUM(S1:S3!B:B)"), .number(18))
        XCTAssertEqual(calc(e, "=SUM(S1:S3!1:1)"), .number(129))
        XCTAssertEqual(calc(e, "=COUNT(S1:S3!A:A)"), .number(6))
    }

    func testInvalidThreeD() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(S3:S1!A1)"), .error("#REF!"))
        XCTAssertEqual(calc(e, "=SUM(S1:S4!A1)"), .error("#REF!"))
        XCTAssertEqual(calc(e, "=SUM(S4:S9!A1)"), .error("#REF!"))
        XCTAssertEqual(calc(e, "=SUM('S1':'S3'!A1)"), .error("#NAME?"))
    }

    func testScalarContext() {
        let e = engine()
        XCTAssertEqual(calc(e, "=S1:S3!A1"), .error("#VALUE!"))
        // M7 lát 108: 3D trong phép hai ngôi cũng #VALUE! như Excel (trước
        // đây lấy góc trên-trái = 11 — giới hạn đã biết của lát 106, nay sửa).
        XCTAssertEqual(calc(e, "=S1:S3!A1+1"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=S1:S1!A1"), .number(10))
    }

    func testRowsColumnsAreas() {
        let e = engine()
        XCTAssertEqual(calc(e, "=ROWS(S1:S3!A1:A2)"), .number(2))
        XCTAssertEqual(calc(e, "=COLUMNS(S1:S3!A1:B2)"), .number(2))
        XCTAssertEqual(calc(e, "=ROWS(S1:S3!A:A)"), .number(1048576))
        XCTAssertEqual(calc(e, "=COLUMNS(S1:S3!1:1)"), .number(16384))
        XCTAssertEqual(calc(e, "=AREAS(S1:S3!A1)"), .number(3))
        XCTAssertEqual(calc(e, "=AREAS(S1:S3!A1:A2)"), .number(3))
        XCTAssertEqual(calc(e, "=AREAS(S1:S1!A1)"), .number(1))
        XCTAssertEqual(calc(e, "=ROWS(S3:S1!A1)"), .error("#REF!"))
        XCTAssertEqual(calc(e, "=AREAS(S3:S1!A1)"), .error("#REF!"))
    }

    func testIndirectThreeD() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"S1:S3!A1\"))"), .number(111))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"S1:S3!A1:A2\"))"), .number(333))
        // M7 lát 108: INDIRECT 3D trần cũng #VALUE! như Excel (trước đây lấy
        // góc trên-trái = 10 — giới hạn đã biết của lát 106, nay sửa).
        XCTAssertEqual(calc(e, "=INDIRECT(\"S1:S3!A1\")"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"S3:S1!A1\"))"), .error("#REF!"))
    }

    func testQualifiedStructuredRefDecision() {
        let e = engine()
        // Chốt hướng #11: tham chiếu có cấu trúc không nhận định rõ sheet.
        XCTAssertEqual(calc(e, "=Data!Bang1[Gia]"), .error("#NAME?"))
        XCTAssertEqual(calc(e, "=SUM(Data!Bang1[Gia])"), .error("#NAME?"))
        XCTAssertEqual(calc(e, "=INDIRECT(\"Data!Bang1[Gia]\")"), .error("#REF!"))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"Data!Bang1[Gia]\"))"), .error("#REF!"))
        // Tên bảng trần vẫn dùng được không cần sheet (lát 103/105).
        XCTAssertEqual(calc(e, "=SUM(Bang1[Gia])"), .number(60))
        XCTAssertEqual(calc(e, "=SUM(Bang1)"), .number(120))
    }

    func testExternalAndR1C1ReviewOnly() {
        let e = engine()
        // Chỉ rà soát, khóa hành vi hiện tại: tham chiếu ngoài chưa hỗ trợ.
        XCTAssertEqual(calc(e, "=SUM([Book2.xlsx]Data!A1:A2)"), .error("#NAME?"))
        XCTAssertEqual(calc(e, "=R1C1"), .error("#NAME?"))
        XCTAssertEqual(calc(e, "=SUM([Book2.xlsx]Data!A1)"), .error("#NAME?"))
    }

    // MARK: - M7 lát 135: SORT/FILTER/UNIQUE/SORTBY/XLOOKUP/XMATCH trên tràn 3D

    /// Tràn 3D 1 cột (cho XLOOKUP/XMATCH — lookup_array phải là vectơ):
    /// S1 A1 = SEQUENCE(3) → 1,2,3; S2 A1 = SEQUENCE(2,1,10,10) → 10,20;
    /// S3 A1 = SEQUENCE(2) → 1,2. Xếp chồng 7×1: 1,2,3,10,20,1,2 (tổng 39).
    /// B1 (bảng đích 2 cột): S1 SEQUENCE(3,1,100,10) → 100,110,120;
    /// S2 SEQUENCE(2,1,200,10) → 200,210; S3 SEQUENCE(2,2,300,10) →
    /// 300,310,320,330. Xếp chồng 7×2.
    private func spill1ColEngine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.addSheet("S1")
        e.addSheet("S2")
        e.addSheet("S3")
        e.addSheet("KQ")
        e.setFormula("=SEQUENCE(3)", sheet: "S1", at: "A1")
        e.setFormula("=SEQUENCE(2,1,10,10)", sheet: "S2", at: "A1")
        e.setFormula("=SEQUENCE(2)", sheet: "S3", at: "A1")
        e.setFormula("=SEQUENCE(3,1,100,10)", sheet: "S1", at: "B1")
        e.setFormula("=SEQUENCE(2,1,200,10)", sheet: "S2", at: "B1")
        e.setFormula("=SEQUENCE(2,2,300,10)", sheet: "S3", at: "B1")
        return e
    }

    /// Đặt công thức mảng (CSE) lên vùng rồi đọc toàn bộ giá trị theo thứ tự hàng.
    private func cse(_ e: FormulaEngine, _ formula: String, _ range: String, sheet: String = "KQ") -> [CellValue] {
        let r = CellRange(range)!
        e.setArrayFormula(formula, sheet: sheet, range: r)
        e.recalculate()
        var out: [CellValue] = []
        for row in r.start.row...r.end.row {
            for col in r.start.column...r.end.column {
                out.append(e.value(sheet: sheet, at: CellReference(column: col, row: row).a1))
            }
        }
        return out
    }

    /// SORT/FILTER/UNIQUE/SORTBY trên tràn 3D 7×2 (lát 134 cho `.array` xếp
    /// chồng nên các hàm này nhận như mảng thường — khóa bằng test; lát 130
    /// đã khóa cùng họ trên tràn một sheet). XLOOKUP/XMATCH trên lưới 7×2
    /// → #VALUE! như Excel vì lookup_array phải là vectơ (1 hàng/1 cột).
    func testDynamicArrayFunctionsOnThreeDSpill() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(SORT(S1:S3!A1#))"), .number(46), "SORT tran 3D: tong 46")
        XCTAssertEqual(calc(e, "=SUM(UNIQUE(S1:S3!A1#))"), .number(46), "UNIQUE tran 3D: 7 hang khac nhau, tong 46")
        XCTAssertEqual(calc(e, "=SUM(FILTER(S1:S3!A1#,INDEX(S1:S3!A1#,0,1)>1))"), .number(42), "FILTER tran 3D cot1>1: 2+3+10+20+3+4")
        XCTAssertEqual(calc(e, "=SUM(SORTBY(S1:S3!A1#,INDEX(S1:S3!A1#,0,1),-1))"), .number(46), "SORTBY tran 3D giam: tong 46")
        XCTAssertEqual(calc(e, "=XLOOKUP(10,S1:S3!A1#,S1:S3!A1#)"), .error("#VALUE!"), "XLOOKUP tran 3D 2D: lookup_array phai la vecto")
        XCTAssertEqual(calc(e, "=XMATCH(10,S1:S3!A1#)"), .error("#VALUE!"), "XMATCH tran 3D 2D: lookup_array phai la vecto")
    }

    func testDynamicArrayShapesOnThreeDSpillViaCSE() {
        let e = spillEngine()
        XCTAssertEqual(cse(e, "=SORT(S1:S3!A1#)", "G1:H7"),
                       [.number(1), .empty, .number(1), .number(2), .number(2), .empty,
                        .number(3), .empty, .number(3), .number(4), .number(10), .empty,
                        .number(20), .empty],
                       "SORT tran 3D tang theo cot 1")
        XCTAssertEqual(cse(e, "=SORTBY(S1:S3!A1#,INDEX(S1:S3!A1#,0,1),-1)", "G1:H7"),
                       [.number(20), .empty, .number(10), .empty, .number(3), .empty,
                        .number(3), .number(4), .number(2), .empty, .number(1), .empty,
                        .number(1), .number(2)],
                       "SORTBY tran 3D giam theo cot 1")
        XCTAssertEqual(cse(e, "=FILTER(S1:S3!A1#,INDEX(S1:S3!A1#,0,1)>1)", "G1:H5"),
                       [.number(2), .empty, .number(3), .empty, .number(10), .empty,
                        .number(20), .empty, .number(3), .number(4)],
                       "FILTER tran 3D cot1>1 ra 5 hang")
    }

    /// XLOOKUP/XMATCH trên tràn 3D 1 cột: lookup 7×1 là vectơ hợp lệ.
    /// XLOOKUP trả hàng khi return_array 2D (góc trên-trái ở ngữ cảnh vô
    /// hướng; ô rỗng trong hàng trả về → 0 theo hợp đồng xlookupArray).
    func testXlookupXmatchOnOneColumnThreeDSpill() {
        let e = spill1ColEngine()
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1#)"), .number(39), "tong tran 3D 1 cot: 1+2+3+10+20+1+2")
        XCTAssertEqual(calc(e, "=XMATCH(10,S1:S3!A1#)"), .number(4), "XMATCH tran 3D 1 cot: vi tri 4")
        XCTAssertEqual(calc(e, "=XMATCH(99,S1:S3!A1#)"), .error("#N/A"), "XMATCH tran 3D 1 cot khong thay")
        XCTAssertEqual(calc(e, "=XLOOKUP(10,S1:S3!A1#,S1:S3!A1#)"), .number(10), "XLOOKUP tran 3D 1 cot: 10")
        XCTAssertEqual(calc(e, "=XLOOKUP(2,S1:S3!A1#,S1:S3!B1#)"), .number(110), "XLOOKUP tran 3D tra 2D: goc tren-trai hang 2 = 110")
        XCTAssertEqual(cse(e, "=XLOOKUP(2,S1:S3!A1#,S1:S3!B1#)", "G1:H1"),
                       [.number(110), .number(0)], "XLOOKUP tran 3D tra hang 2: 110, rong thanh 0")
        XCTAssertEqual(calc(e, "=XLOOKUP(99,S1:S3!A1#,S1:S3!B1#,\"none\")"), .string("none"), "XLOOKUP tran 3D khong thay + if_not_found")
        XCTAssertEqual(calc(e, "=SUM(FILTER(S1:S3!A1#,S1:S3!A1#>1))"), .number(37), "FILTER tran 3D 1 cot >1: 2+3+10+20+2")
        XCTAssertEqual(calc(e, "=SUM(UNIQUE(S1:S3!A1#))"), .number(36), "UNIQUE tran 3D 1 cot: 1+2+3+10+20")
    }

    /// XLOOKUP với khóa tra cứu là tràn 3D 1 cột + if_not_found là vùng
    /// (M7 lát 166): khóa xếp chồng [1,2,3,10,20,1,2]; 10/20 trượt lấy
    /// ô tương ứng của thay thế 7 hàng T1:T7.
    func testXlookupFallbackArrayOnOneColumnThreeDSpill() {
        let e = spill1ColEngine()
        e.setValue(.number(1), sheet: "KQ", at: "K1")
        e.setValue(.number(2), sheet: "KQ", at: "K2")
        e.setValue(.number(3), sheet: "KQ", at: "K3")
        e.setValue(.number(100), sheet: "KQ", at: "V1")
        e.setValue(.number(200), sheet: "KQ", at: "V2")
        e.setValue(.number(300), sheet: "KQ", at: "V3")
        for (i, v) in [7.0, 8.0, 9.0, 10.0, 11.0, 12.0, 13.0].enumerated() {
            e.setValue(.number(v), sheet: "KQ", at: "T\(i + 1)")
        }
        XCTAssertEqual(cse(e, "=XLOOKUP(S1:S3!A1#,K1:K3,V1:V3,T1:T7)", "AA1:AA7"),
                       [.number(100), .number(200), .number(300), .number(10), .number(11), .number(100), .number(200)],
                       "XLOOKUP khoa tran 3D + thay the vung: [100,200,300,10,11,100,200]")
        XCTAssertEqual(calc(e, "=SUM(XLOOKUP(S1:S3!A1#,K1:K3,V1:V3,T1:T7))"), .number(921), "SUM XLOOKUP khoa tran 3D + thay the vung")
    }

    /// IF/IFS/SWITCH/CHOOSE với điều kiện/khóa/chỉ số là tràn 3D 1 cột
    /// (M7 lát 165 — kiểm chứng, đã xanh sẵn vì `S1:S3!A1#` trả `.array`
    /// xếp chồng từ lát 134 nên các đường nâng mảng lát 160/162/164 nhận
    /// như mảng thường; khóa bằng test) + IFERROR trên cùng tràn.
    /// Tràn xếp chồng: 1,2,3,10,20,1,2 (tổng 39).
    func testIfFamilyArrayOnOneColumnThreeDSpill() {
        let e = spill1ColEngine()
        XCTAssertEqual(calc(e, "=SUM(IF(S1:S3!A1#>1,S1:S3!A1#,0))"), .number(37), "IF dieu kien tran 3D: 0+2+3+10+20+0+2")
        XCTAssertEqual(calc(e, "=SUM(IFS(S1:S3!A1#>1,S1:S3!A1#,TRUE,0))"), .number(37), "IFS dieu kien tran 3D: 37")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(S1:S3!A1#,1,100,2,200,0))"), .number(600), "SWITCH khoa tran 3D: 100+200+0+0+0+100+200")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(MOD(S1:S3!A1#,2)+1,100,200))"), .number(1000), "CHOOSE chi so tu tran 3D: 200+100+200+100+100+200+100")
        XCTAssertEqual(cse(e, "=IF(S1:S3!A1#>1,S1:S3!A1#,0)", "AA1:AA7"),
                       [.number(0), .number(2), .number(3), .number(10), .number(20), .number(0), .number(2)],
                       "CSE IF tran 3D: [0,2,3,10,20,0,2]")
        XCTAssertEqual(calc(e, "=SUM(IFERROR(S1:S3!A1#,0))"), .number(39), "IFERROR tren tran 3D khong loi: giu nguyen 39")
    }

    func testDynamicArrayErrorsOnThreeDSpill() {
        let e = spillEngine()
        // Neo bị chặn trên một sheet → #SPILL! lan qua cả 6 hàm (lỗi vô hướng
        // của tràn 3D lan nguyên vẹn như tràn một sheet, lát 130).
        e.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e, "=SUM(SORT(S1:S3!A1#))"), .error("#SPILL!"), "neo bi chan qua SORT 3D")
        XCTAssertEqual(calc(e, "=SUM(UNIQUE(S1:S3!A1#))"), .error("#SPILL!"), "neo bi chan qua UNIQUE 3D")
        XCTAssertEqual(calc(e, "=SUM(FILTER(S1:S3!A1#,INDEX(S1:S3!A1#,0,1)>1))"), .error("#SPILL!"), "neo bi chan qua FILTER 3D")
        XCTAssertEqual(calc(e, "=XLOOKUP(10,S1:S3!A1#,S1:S3!A1#)"), .error("#SPILL!"), "neo bi chan qua XLOOKUP 3D (truoc kiem vecto)")
        XCTAssertEqual(calc(e, "=XMATCH(10,S1:S3!A1#)"), .error("#SPILL!"), "neo bi chan qua XMATCH 3D")
        // Neo không tràn (hằng) → #VALUE! như chính toán tử `#`.
        let e2 = spillEngine()
        e2.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(SORT(S1:S3!A1#))"), .error("#VALUE!"), "neo khong tran qua SORT 3D")
        XCTAssertEqual(calc(e2, "=SUM(UNIQUE(S1:S3!A1#))"), .error("#VALUE!"), "neo khong tran qua UNIQUE 3D")
        XCTAssertEqual(calc(e2, "=XMATCH(10,S1:S3!A1#)"), .error("#VALUE!"), "neo khong tran qua XMATCH 3D")
        // Neo bị chặn qua XLOOKUP/XMATCH trên tràn 3D 1 cột.
        let e3 = spill1ColEngine()
        e3.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e3, "=XLOOKUP(10,S1:S3!A1#,S1:S3!B1#)"), .error("#SPILL!"), "neo bi chan qua XLOOKUP 3D 1 cot")
        XCTAssertEqual(calc(e3, "=XMATCH(10,S1:S3!A1#)"), .error("#SPILL!"), "neo bi chan qua XMATCH 3D 1 cot")
    }

    func testDynamicArrayDependencyOnThreeDSpill() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(SORT(S1:S3!A1#))"), .number(46), "truoc khi doi neo giua")
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(226), "sau khi doi neo giua: SORT tong 226")
        let e2 = spill1ColEngine()
        XCTAssertEqual(calc(e2, "=XMATCH(10,S1:S3!A1#)"), .number(4), "truoc khi doi neo giua: XMATCH 10 o 4")
        e2.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        // Công thức cũ tại Z99 (=XMATCH(10,...)) nay không còn 10 → #N/A là
        // đúng; kiểm tra bằng công thức mới tìm 100.
        XCTAssertEqual(calc(e2, "=XMATCH(100,S1:S3!A1#)"), .number(4), "sau khi doi neo giua: XMATCH 100 o 4")
    }

    /// Công thức `=S1:S3!A1#` tự tràn lưới xếp chồng 7×2 (lát 134 chỉ kiểm
    /// ngữ cảnh vô hướng lấy góc trên-trái = 1; nay khóa cả lưới tràn).
    func testThreeDSpillFormulaSpillsStackedGrid() {
        let e = spillEngine()
        e.setFormula("=S1:S3!A1#", sheet: "KQ", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "A1"), .number(1))
        XCTAssertEqual(e.value(sheet: "KQ", at: "A2"), .number(2))
        XCTAssertEqual(e.value(sheet: "KQ", at: "A3"), .number(3))
        XCTAssertEqual(e.value(sheet: "KQ", at: "A4"), .number(10))
        XCTAssertEqual(e.value(sheet: "KQ", at: "A5"), .number(20))
        XCTAssertEqual(e.value(sheet: "KQ", at: "A6"), .number(1))
        XCTAssertEqual(e.value(sheet: "KQ", at: "A7"), .number(3))
        XCTAssertEqual(e.value(sheet: "KQ", at: "B6"), .number(2))
        XCTAssertEqual(e.value(sheet: "KQ", at: "B7"), .number(4))
    }

    // MARK: - M7 lát 134: tràn 3D `S1:S3!A1#`

    /// Neo tràn trên từng sheet: S1!A1 = SEQUENCE(3) → 1,2,3;
    /// S2!A1 = SEQUENCE(2,1,10,10) → 10,20; S3!A1 = SEQUENCE(2,2) → 1,2,3,4.
    /// Xếp chồng dọc: 7 hàng × 2 cột (3 + 2 + 2 hàng; đệm ô trống tới chiều
    /// rộng lớn nhất), tổng 9 số.
    private func spillEngine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.addSheet("S1")
        e.addSheet("S2")
        e.addSheet("S3")
        e.addSheet("KQ")
        e.setFormula("=SEQUENCE(3)", sheet: "S1", at: "A1")
        e.setFormula("=SEQUENCE(2,1,10,10)", sheet: "S2", at: "A1")
        e.setFormula("=SEQUENCE(2,2)", sheet: "S3", at: "A1")
        return e
    }

    func testThreeDSpillAggregates() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1#)"), .number(46))
        XCTAssertEqual(calc(e, "=COUNT(S1:S3!A1#)"), .number(9))
        XCTAssertEqual(calc(e, "=MIN(S1:S3!A1#)"), .number(1))
        XCTAssertEqual(calc(e, "=MAX(S1:S3!A1#)"), .number(20))
        XCTAssertEqual(calc(e, "=ROWS(S1:S3!A1#)"), .number(7))
        XCTAssertEqual(calc(e, "=COLUMNS(S1:S3!A1#)"), .number(2))
        XCTAssertEqual(calc(e, "=INDEX(S1:S3!A1#,4,1)"), .number(10))
        XCTAssertEqual(calc(e, "=INDEX(S1:S3!A1#,5,1)"), .number(20))
        XCTAssertEqual(calc(e, "=INDEX(S1:S3!A1#,6,2)"), .number(2))
        XCTAssertEqual(calc(e, "=INDEX(S1:S3!A1#,7,2)"), .number(4))
        XCTAssertEqual(calc(e, "=SUM(S2:S2!A1#)"), .number(30))
        XCTAssertEqual(calc(e, "=SUM(S2:S3!A1#)"), .number(40))
        XCTAssertEqual(calc(e, "=SUM(s1:s3!A1#)"), .number(46))
        XCTAssertEqual(calc(e, "=SUM('S1:S3'!A1#)"), .number(46))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"S1:S3!A1#\"))"), .number(46))
        // Ngữ cảnh vô hướng: góc trên-trái của lưới xếp chồng.
        XCTAssertEqual(calc(e, "=S1:S3!A1#"), .number(1))
    }

    func testThreeDSpillErrors() {
        let e = spillEngine()
        // Neo bị chặn trên một sheet → #SPILL! lan qua cả tham chiếu 3D.
        e.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1#)"), .error("#SPILL!"))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"S1:S3!A1#\"))"), .error("#SPILL!"))
        // Neo không tràn (hằng) → #VALUE! như `D1#` một sheet.
        let e2 = spillEngine()
        e2.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(S1:S3!A1#)"), .error("#VALUE!"))
        // Qua INDIRECT, neo không tràn → #REF! theo hợp đồng của INDIRECT (lát 112).
        XCTAssertEqual(calc(e2, "=SUM(INDIRECT(\"S1:S3!A1#\"))"), .error("#REF!"))
        // Đảo thứ tự sheet → #REF! như 3D thường (lát 106).
        XCTAssertEqual(calc(e2, "=SUM(S3:S1!A1#)"), .error("#REF!"))
        // Ô trái không phải tên sheet → vẫn là `:` thường → #VALUE!
        // (đầu mút tràn khác sheet, lát 119).
        XCTAssertEqual(calc(e2, "=SUM(Q9:S3!A1#)"), .error("#VALUE!"))
    }

    func testThreeDSpillDependency() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1#)"), .number(46))
        // Đổi công thức neo trên sheet giữa → tính lại theo.
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1#)"), .number(226))
        // Vòng qua neo sheet giữa → #REF! (sắp topo phát hiện vòng nhờ cạnh
        // phụ thuộc tới S2!A1; không có cạnh này sẽ chỉ còn #VALUE!).
        let e2 = spillEngine()
        e2.setFormula("=KQ!Z99+1", sheet: "S2", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(S1:S3!A1#)"), .error("#REF!"))
    }

    // MARK: - M7 lát 136: TAKE/DROP/CHOOSEROWS/CHOOSECOLS/EXPAND/
    // TOCOL/TOROW/HSTACK/VSTACK trên tràn 3D

    /// Lưới tràn 3D 7×2 (lát 134): cột 1 = 1,2,3,10,20,1,3; cột 2 =
    /// trống×5,2,4; tổng 46, 9 số. Các hàm tạo hình mảng nhận tràn 3D như
    /// mảng thường (lát 135 đã khóa SORT/FILTER/UNIQUE/SORTBY/XLOOKUP/
    /// XMATCH) — nay khóa nốt họ định hình/đổi hình.
    func testTakeDropChooseExpandOnThreeDSpill() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(TAKE(S1:S3!A1#,2))"), .number(3), "TAKE 2 hang dau: 1+2")
        XCTAssertEqual(calc(e, "=SUM(TAKE(S1:S3!A1#,-2))"), .number(10), "TAKE -2 hang cuoi: 1+2+3+4")
        XCTAssertEqual(calc(e, "=SUM(DROP(S1:S3!A1#,2))"), .number(43), "DROP 2 hang dau: 3+10+20+1+2+3+4")
        XCTAssertEqual(calc(e, "=SUM(DROP(S1:S3!A1#,-2))"), .number(36), "DROP -2 hang cuoi: 1+2+3+10+20")
        XCTAssertEqual(calc(e, "=SUM(CHOOSEROWS(S1:S3!A1#,1,7))"), .number(8), "CHOOSEROWS 1,7: 1+3+4")
        XCTAssertEqual(calc(e, "=SUM(CHOOSECOLS(S1:S3!A1#,2))"), .number(6), "CHOOSECOLS 2: 2+4")
        XCTAssertEqual(calc(e, "=ROWS(EXPAND(S1:S3!A1#,8,3,\"x\"))"), .number(8), "EXPAND 8 hang")
        XCTAssertEqual(calc(e, "=COLUMNS(EXPAND(S1:S3!A1#,8,3,\"x\"))"), .number(3), "EXPAND 3 cot")
        XCTAssertEqual(calc(e, "=SUM(EXPAND(S1:S3!A1#,8,3,\"x\"))"), .number(46), "EXPAND dem \"x\": tong khong doi")
        XCTAssertEqual(calc(e, "=INDEX(EXPAND(S1:S3!A1#,8,3,\"x\"),8,3)"), .string("x"), "EXPAND o dem (8,3) = \"x\"")
        XCTAssertEqual(calc(e, "=INDEX(EXPAND(S1:S3!A1#,8,3,\"x\"),7,2)"), .number(4), "EXPAND giu o goc (7,2) = 4")
        XCTAssertEqual(cse(e, "=TAKE(S1:S3!A1#,2)", "G1:H2"),
                       [.number(1), .empty, .number(2), .empty],
                       "TAKE 2 hinh 2x2")
        XCTAssertEqual(cse(e, "=DROP(S1:S3!A1#,2)", "G1:H5"),
                       [.number(3), .empty, .number(10), .empty, .number(20), .empty,
                        .number(1), .number(2), .number(3), .number(4)],
                       "DROP 2 hinh 5x2")
        XCTAssertEqual(cse(e, "=CHOOSEROWS(S1:S3!A1#,1,7)", "G1:H2"),
                       [.number(1), .empty, .number(3), .number(4)],
                       "CHOOSEROWS 1,7 hinh 2x2")
        XCTAssertEqual(cse(e, "=CHOOSECOLS(S1:S3!A1#,2)", "G1:G7"),
                       [.empty, .empty, .empty, .empty, .empty, .number(2), .number(4)],
                       "CHOOSECOLS 2 hinh 7x1")
    }

    /// TOCOL/TOROW mặc định GIỮ ô trống (`ignore` mặc định = 0 như Excel)
    /// nên lưới 7×2 cho 14 phần tử, không phải 9; `ignore=1` mới bỏ trống.
    func testTocolTorowHstackVstackOnThreeDSpill() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(TOCOL(S1:S3!A1#))"), .number(46), "TOCOL tong 46")
        XCTAssertEqual(calc(e, "=ROWS(TOCOL(S1:S3!A1#))"), .number(14), "TOCOL giu o trong: 7x2 = 14")
        XCTAssertEqual(calc(e, "=ROWS(TOCOL(S1:S3!A1#,1))"), .number(9), "TOCOL ignore=1: 9 so")
        XCTAssertEqual(calc(e, "=SUM(TOCOL(S1:S3!A1#,1))"), .number(46), "TOCOL ignore=1 tong 46")
        XCTAssertEqual(calc(e, "=SUM(TOROW(S1:S3!A1#))"), .number(46), "TOROW tong 46")
        XCTAssertEqual(calc(e, "=COLUMNS(TOROW(S1:S3!A1#))"), .number(14), "TOROW giu o trong: 14")
        XCTAssertEqual(calc(e, "=COLUMNS(TOROW(S1:S3!A1#,1))"), .number(9), "TOROW ignore=1: 9 so")
        XCTAssertEqual(cse(e, "=TOCOL(S1:S3!A1#)", "G1:G14"),
                       [.number(1), .empty, .number(2), .empty, .number(3), .empty,
                        .number(10), .empty, .number(20), .empty, .number(1),
                        .number(2), .number(3), .number(4)],
                       "TOCOL quet theo cot, giu trong")
        XCTAssertEqual(cse(e, "=TOROW(S1:S3!A1#)", "G1:T1"),
                       [.number(1), .empty, .number(2), .empty, .number(3), .empty,
                        .number(10), .empty, .number(20), .empty, .number(1),
                        .number(2), .number(3), .number(4)],
                       "TOROW quet theo hang, giu trong")
        XCTAssertEqual(calc(e, "=SUM(HSTACK(S1:S3!A1#,S1:S3!A1#))"), .number(92), "HSTACK tong gap doi")
        XCTAssertEqual(calc(e, "=ROWS(HSTACK(S1:S3!A1#,S1:S3!A1#))"), .number(7), "HSTACK 7 hang")
        XCTAssertEqual(calc(e, "=COLUMNS(HSTACK(S1:S3!A1#,S1:S3!A1#))"), .number(4), "HSTACK 4 cot")
        XCTAssertEqual(calc(e, "=SUM(VSTACK(S1:S3!A1#,S1:S3!A1#))"), .number(92), "VSTACK tong gap doi")
        XCTAssertEqual(calc(e, "=ROWS(VSTACK(S1:S3!A1#,S1:S3!A1#))"), .number(14), "VSTACK 14 hang")
        XCTAssertEqual(calc(e, "=COLUMNS(VSTACK(S1:S3!A1#,S1:S3!A1#))"), .number(2), "VSTACK 2 cot")
        XCTAssertEqual(cse(e, "=HSTACK(S1:S3!A1#,S1:S3!A1#)", "G1:J1"),
                       [.number(1), .empty, .number(1), .empty],
                       "HSTACK hang 1: 1,trong,1,trong")
        XCTAssertEqual(cse(e, "=VSTACK(S1:S3!A1#,S1:S3!A1#)", "G8:H9"),
                       [.number(1), .empty, .number(2), .empty],
                       "VSTACK hang 8-9 = ban sao hang 1-2")
    }

    /// WRAPROWS/WRAPCOLS trên vectơ rút từ tràn 3D (TOCOL): vectơ dài 14
    /// (TOCOL giữ ô trống) nên bọc 3 cho 5 hàng/cột, ô đệm cuối = #N/A
    /// (mặc định Excel) khiến SUM → #N/A; đệm 0 thì tổng vẫn 46.
    func testWrapRowsColsOnThreeDSpill() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(WRAPROWS(TOCOL(S1:S3!A1#),3))"), .error("#N/A"), "WRAPROWS dem #N/A: SUM -> #N/A")
        XCTAssertEqual(calc(e, "=ROWS(WRAPROWS(TOCOL(S1:S3!A1#),3))"), .number(5), "WRAPROWS 14 so / 3 = 5 hang")
        XCTAssertEqual(calc(e, "=COLUMNS(WRAPROWS(TOCOL(S1:S3!A1#),3))"), .number(3), "WRAPROWS 3 cot")
        XCTAssertEqual(calc(e, "=SUM(WRAPCOLS(TOCOL(S1:S3!A1#),3))"), .error("#N/A"), "WRAPCOLS dem #N/A: SUM -> #N/A")
        XCTAssertEqual(calc(e, "=ROWS(WRAPCOLS(TOCOL(S1:S3!A1#),3))"), .number(3), "WRAPCOLS 3 hang")
        XCTAssertEqual(calc(e, "=COLUMNS(WRAPCOLS(TOCOL(S1:S3!A1#),3))"), .number(5), "WRAPCOLS 14 so / 3 = 5 cot")
        XCTAssertEqual(calc(e, "=INDEX(WRAPROWS(TOCOL(S1:S3!A1#),3),5,3)"), .error("#N/A"), "WRAPROWS o dem mac dinh = #N/A")
        XCTAssertEqual(calc(e, "=SUM(WRAPROWS(TOCOL(S1:S3!A1#),3,0))"), .number(46), "WRAPROWS dem 0: tong 46")
        XCTAssertEqual(calc(e, "=INDEX(WRAPROWS(TOCOL(S1:S3!A1#),3,0),5,3)"), .number(0), "WRAPROWS o dem 0")
        XCTAssertEqual(cse(e, "=WRAPROWS(TOCOL(S1:S3!A1#),3)", "G1:I3"),
                       [.number(1), .empty, .number(2), .empty, .number(3), .empty,
                        .number(10), .empty, .number(20)],
                       "WRAPROWS 3 hang dau cua luoi 5x3")
        XCTAssertEqual(cse(e, "=WRAPCOLS(TOCOL(S1:S3!A1#),3)", "G1:I3"),
                       [.number(1), .empty, .number(10), .empty, .number(3), .empty,
                        .number(2), .empty, .number(20)],
                       "WRAPCOLS 3 cot dau cua luoi 3x5")
        XCTAssertEqual(calc(e, "=WRAPROWS(S1:S3!A1#,3)"), .error("#VALUE!"), "WRAPROWS truc tiep luoi 2D -> #VALUE!")
        XCTAssertEqual(calc(e, "=WRAPCOLS(S1:S3!A1#,3)"), .error("#VALUE!"), "WRAPCOLS truc tiep luoi 2D -> #VALUE!")
    }

    func testShapeFunctionsErrorsOnThreeDSpill() {        let e = spillEngine()
        // Neo bị chặn trên một sheet → #SPILL! lan qua các hàm định hình.
        e.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e, "=SUM(TAKE(S1:S3!A1#,2))"), .error("#SPILL!"), "neo bi chan qua TAKE 3D")
        XCTAssertEqual(calc(e, "=SUM(TOCOL(S1:S3!A1#))"), .error("#SPILL!"), "neo bi chan qua TOCOL 3D")
        XCTAssertEqual(calc(e, "=SUM(HSTACK(S1:S3!A1#,S1:S3!A1#))"), .error("#SPILL!"), "neo bi chan qua HSTACK 3D")
        // Neo không tràn (hằng) → #VALUE! như chính toán tử `#`.
        let e2 = spillEngine()
        e2.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(TAKE(S1:S3!A1#,2))"), .error("#VALUE!"), "neo khong tran qua TAKE 3D")
        XCTAssertEqual(calc(e2, "=SUM(TOCOL(S1:S3!A1#))"), .error("#VALUE!"), "neo khong tran qua TOCOL 3D")
    }

    // MARK: - M7 lát 137: họ LAMBDA-helper trên tràn 3D

    /// MAP/BYROW/BYCOL trên tràn 3D 7×2 (lát 134 cho `.array` xếp chồng
    /// nên các hàm nhận như mảng thường — khóa bằng test; lát 29 đã khóa
    /// cùng họ trên vùng thường). Ô trống trong lưới: MAP đưa vào lambda
    /// như 0 (số học trên `.empty` = 0, như Excel); MAP identity giữ
    /// nguyên `.empty`; SUM/MAX của BYROW/BYCOL bỏ qua ô trống.
    func testLambdaHelpersOnThreeDSpill() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=MAP(S1:S3!A1#, LAMBDA(x, x*2))"), .number(2), "MAP vo huong: goc tren-trai 1*2")
        XCTAssertEqual(calc(e, "=SUM(MAP(S1:S3!A1#, LAMBDA(x, x*2)))"), .number(92), "MAP x*2: tong gap doi, trong = 0")
        XCTAssertEqual(cse(e, "=MAP(S1:S3!A1#, LAMBDA(x, x+10))", "G1:H7"),
                       [.number(11), .number(10), .number(12), .number(10), .number(13), .number(10),
                        .number(20), .number(10), .number(30), .number(10), .number(11), .number(12),
                        .number(13), .number(14)],
                       "MAP x+10: trong thanh 10")
        XCTAssertEqual(cse(e, "=MAP(S1:S3!A1#, LAMBDA(x, x))", "G1:H7"),
                       [.number(1), .empty, .number(2), .empty, .number(3), .empty,
                        .number(10), .empty, .number(20), .empty, .number(1), .number(2),
                        .number(3), .number(4)],
                       "MAP identity: giu nguyen o trong")
        XCTAssertEqual(calc(e, "=SUM(MAP(S1:S3!A1#, S1:S3!A1#, LAMBDA(a,b,a+b)))"), .number(92), "MAP 2 mang giong nhau: tong gap doi")
        XCTAssertEqual(cse(e, "=MAP(S1:S3!A1#, S1:S3!A1#, LAMBDA(a,b,a+b))", "G1:H1"),
                       [.number(2), .number(0)], "MAP 2 mang hang 1: 1+1, trong+trong = 0")
        XCTAssertEqual(calc(e, "=MAP(S1:S3!A1#, S1!A1#, LAMBDA(a,b,a+b))"), .error("#VALUE!"), "MAP lech kich thuoc 7x2 voi 3x1")
        XCTAssertEqual(calc(e, "=SUM(BYROW(S1:S3!A1#, LAMBDA(r, SUM(r))))"), .number(46), "BYROW SUM tong 46")
        XCTAssertEqual(cse(e, "=BYROW(S1:S3!A1#, LAMBDA(r, SUM(r)))", "G1:G7"),
                       [.number(1), .number(2), .number(3), .number(10), .number(20), .number(3), .number(7)],
                       "BYROW SUM tung hang")
        XCTAssertEqual(cse(e, "=BYROW(S1:S3!A1#, LAMBDA(r, MAX(r)))", "G1:G7"),
                       [.number(1), .number(2), .number(3), .number(10), .number(20), .number(2), .number(4)],
                       "BYROW MAX tung hang")
        XCTAssertEqual(calc(e, "=SUM(BYCOL(S1:S3!A1#, LAMBDA(c, SUM(c))))"), .number(46), "BYCOL SUM: 40+6")
        XCTAssertEqual(cse(e, "=BYCOL(S1:S3!A1#, LAMBDA(c, SUM(c)))", "G1:H1"),
                       [.number(40), .number(6)], "BYCOL SUM tung cot")
        XCTAssertEqual(cse(e, "=BYCOL(S1:S3!A1#, LAMBDA(c, MAX(c)))", "G1:H1"),
                       [.number(20), .number(4)], "BYCOL MAX tung cot")
        // Tràn 3D 1 cột (tổng 39): MAP/BYROW trên vectơ.
        let e1 = spill1ColEngine()
        XCTAssertEqual(calc(e1, "=SUM(MAP(S1:S3!A1#, LAMBDA(x, x*2)))"), .number(78), "MAP 1 cot x*2: 39*2")
        XCTAssertEqual(cse(e1, "=BYROW(S1:S3!A1#, LAMBDA(r, SUM(r)))", "G1:G7"),
                       [.number(1), .number(2), .number(3), .number(10), .number(20), .number(1), .number(2)],
                       "BYROW 1 cot: dung gia tri")
    }

    /// SCAN cộng dồn theo hàng (ô trống giữ nguyên acc); REDUCE về một giá
    /// trị duy nhất; MAKEARRAY tái tạo lưới tràn qua INDEX (chỉ số 1-based).
    func testScanReduceMakeArrayOnThreeDSpill() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SCAN(0, S1:S3!A1#, LAMBDA(a,b,a+b))"), .number(1), "SCAN vo huong: goc tren-trai")
        XCTAssertEqual(calc(e, "=SUM(SCAN(0, S1:S3!A1#, LAMBDA(a,b,a+b)))"), .number(288), "SCAN cong don theo hang")
        XCTAssertEqual(cse(e, "=SCAN(0, S1:S3!A1#, LAMBDA(a,b,a+b))", "G1:H7"),
                       [.number(1), .number(1), .number(3), .number(3), .number(6), .number(6),
                        .number(16), .number(16), .number(36), .number(36), .number(37), .number(39),
                        .number(42), .number(46)],
                       "SCAN luoi tich luy, trong giu acc")
        XCTAssertEqual(calc(e, "=REDUCE(0, S1:S3!A1#, LAMBDA(a,b,a+b))"), .number(46), "REDUCE tong 46")
        XCTAssertEqual(calc(e, "=REDUCE(0, S1:S3!A1#, LAMBDA(a,b,a+b+1))"), .number(60), "REDUCE +1 moi o: 46 + 14")
        XCTAssertEqual(calc(e, "=REDUCE(100, S1:S3!A1#, LAMBDA(a,b,a+b))"), .number(146), "REDUCE tu 100")
        XCTAssertEqual(calc(e, "=SUM(MAKEARRAY(ROWS(S1:S3!A1#), COLUMNS(S1:S3!A1#), LAMBDA(r,c, INDEX(S1:S3!A1#,r,c))))"), .number(46), "MAKEARRAY tai tao luoi: tong 46")
        XCTAssertEqual(cse(e, "=MAKEARRAY(2, 2, LAMBDA(r,c, INDEX(S1:S3!A1#,r,c)))", "G1:H2"),
                       [.number(1), .empty, .number(2), .empty],
                       "MAKEARRAY 2x2 tu tran 3D")
        XCTAssertEqual(cse(e, "=MAKEARRAY(7, 2, LAMBDA(r,c, INDEX(S1:S3!A1#,r,c)))", "G1:H7"),
                       [.number(1), .empty, .number(2), .empty, .number(3), .empty,
                        .number(10), .empty, .number(20), .empty, .number(1), .number(2),
                        .number(3), .number(4)],
                       "MAKEARRAY 7x2 tai tao dung luoi tran")
    }

    func testLambdaHelpersErrorsOnThreeDSpill() {
        let e = spillEngine()
        // Neo bị chặn trên một sheet → #SPILL! lan qua họ LAMBDA-helper.
        e.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e, "=SUM(MAP(S1:S3!A1#, LAMBDA(x, x*2)))"), .error("#SPILL!"), "neo bi chan qua MAP 3D")
        XCTAssertEqual(calc(e, "=SUM(BYROW(S1:S3!A1#, LAMBDA(r, SUM(r))))"), .error("#SPILL!"), "neo bi chan qua BYROW 3D")
        XCTAssertEqual(calc(e, "=SUM(SCAN(0, S1:S3!A1#, LAMBDA(a,b,a+b)))"), .error("#SPILL!"), "neo bi chan qua SCAN 3D")
        XCTAssertEqual(calc(e, "=REDUCE(0, S1:S3!A1#, LAMBDA(a,b,a+b))"), .error("#SPILL!"), "neo bi chan qua REDUCE 3D")
        XCTAssertEqual(calc(e, "=MAKEARRAY(2, 2, LAMBDA(r,c, INDEX(S1:S3!A1#,r,c)))"), .error("#SPILL!"), "neo bi chan qua MAKEARRAY+INDEX 3D")
    }

    // MARK: - M7 lát 138: OFFSET trên tràn 3D `S1:S3!A1#`

    /// OFFSET trên tràn 3D: dịch neo trên từng sheet rồi xếp chồng (lát 134
    /// cho `.array` xếp chồng; lát 113 đã khóa OFFSET trên tràn một sheet —
    /// nay OFFSET nhận tràn 3D như một tham chiếu: mỗi sheet dịch vùng tràn
    /// của nó, ngoài lưới tràn đọc ô thật như OFFSET(D1#,...)).
    /// Lưới 7×2 (lát 134): S1 [1],[2],[3]; S2 [10],[20]; S3 [1,2],[3,4].
    /// Dịch 1 hàng: S1 [2],[3],[.]; S2 [20],[.]; S3 [3,4],[.,.] → tổng 32.
    func testOffsetOnThreeDSpill() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=OFFSET(S1:S3!A1#,1,0)"), .number(2), "OFFSET 3D vo huong: goc tren-trai cua luoi da dich")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!A1#,0,0))"), .number(46), "OFFSET 3D khong dich: tong 46")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!A1#,1,0))"), .number(32), "OFFSET 3D dich 1 hang: 2+3+20+3+4")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!A1#,0,1))"), .number(6), "OFFSET 3D dich 1 cot: chi S3 co cot 2: 2+4")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(S1:S3!A1#,1,0))"), .number(7), "OFFSET 3D dich 1 hang: 7 hang")
        XCTAssertEqual(calc(e, "=COLUMNS(OFFSET(S1:S3!A1#,1,0))"), .number(2), "OFFSET 3D dich 1 hang: 2 cot")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!A1#,0,0,2,1))"), .number(37), "OFFSET 3D cao 2 rong 1: 1+2+10+20+1+3")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(S1:S3!A1#,0,0,2,1))"), .number(6), "OFFSET 3D cao 2: 3 sheet x 2 hang")
        XCTAssertEqual(calc(e, "=COLUMNS(OFFSET(S1:S3!A1#,0,0,2,1))"), .number(1), "OFFSET 3D rong 1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!A1#,0,0,1,2))"), .number(14), "OFFSET 3D cao 1 rong 2: 1+10+1+2")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(S1:S3!A1#,0,0,1,2))"), .number(3), "OFFSET 3D cao 1: 3 hang (moi sheet 1)")
        XCTAssertEqual(calc(e, "=COLUMNS(OFFSET(S1:S3!A1#,0,0,1,2))"), .number(2), "OFFSET 3D rong 2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!A1#,0,0,5,1))"), .number(40), "OFFSET 3D cao 5 rong 1: 1+2+3+10+20+1+3 (cot 2 cua S3 bi cat)")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(S1:S3!A1#,0,0,5,1))"), .number(15), "OFFSET 3D cao 5: 3 sheet x 5 hang")
        XCTAssertEqual(calc(e, "=INDEX(OFFSET(S1:S3!A1#,1,0),4,1)"), .number(20), "OFFSET 3D dich: hang 4 = S2 hang 1 = 20")
        XCTAssertEqual(calc(e, "=INDEX(OFFSET(S1:S3!A1#,1,0),6,2)"), .number(4), "OFFSET 3D dich: hang 6 cot 2 = 4")
        XCTAssertEqual(calc(e, "=INDEX(OFFSET(S1:S3!A1#,1,0),7,2)"), .empty, "OFFSET 3D dich: hang 7 cot 2 trong")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S2:S2!A1#,1,0))"), .number(20), "OFFSET 3D 1 sheet: S2 dich 1 hang = 20")
        XCTAssertEqual(calc(e, "=SUM(OFFSET('S1:S3'!A1#,1,0))"), .number(32), "OFFSET 3D dang nhay: tong 32")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(s1:s3!A1#,1,0))"), .number(32), "OFFSET 3D khong phan biet hoa/thuong")
        XCTAssertEqual(cse(e, "=OFFSET(S1:S3!A1#,1,0)", "G1:H7"),
                       [.number(2), .empty, .number(3), .empty, .empty, .empty,
                        .number(20), .empty, .empty, .empty, .number(3), .number(4),
                        .empty, .empty],
                       "OFFSET 3D dich 1 hang qua CSE: dung luoi 7x2")
        XCTAssertEqual(cse(e, "=OFFSET(S1:S3!A1#,0,0,2,1)", "G1:G6"),
                       [.number(1), .number(2), .number(10), .number(20), .number(1), .number(3)],
                       "OFFSET 3D cao 2 rong 1 qua CSE: 1,2,10,20,1,3")
    }

    func testOffsetOnThreeDSpillErrors() {
        let e = spillEngine()
        // Neo bị chặn trên một sheet → #SPILL! lan qua OFFSET.
        e.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!A1#,1,0))"), .error("#SPILL!"), "neo bi chan qua OFFSET 3D")
        XCTAssertEqual(calc(e, "=SUM(OFFSET('S1:S3'!A1#,0,0))"), .error("#SPILL!"), "neo bi chan qua OFFSET 3D dang nhay")
        // Neo không tràn (hằng) → #VALUE! như chính toán tử `#`.
        let e2 = spillEngine()
        e2.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S1:S3!A1#,1,0))"), .error("#VALUE!"), "neo khong tran qua OFFSET 3D")
        // Dịch ra khỏi bảng → #REF!; cao 0 → #VALUE!; đảo thứ tự sheet → #REF!.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S1:S3!A1#,-1,0))"), .error("#REF!"), "OFFSET 3D dich len tren hang 1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S1:S3!A1#,0,0,0,1))"), .error("#VALUE!"), "OFFSET 3D cao 0")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S3:S1!A1#,1,0))"), .error("#REF!"), "OFFSET 3D dao thu tu sheet")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(Q9:S3!A1#,1,0))"), .error("#VALUE!"), "OFFSET o trai khong phai ten sheet")
    }

    func testOffsetOnThreeDSpillDependency() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!A1#,1,0))"), .number(32), "truoc khi doi neo giua")
        // Đổi công thức neo trên sheet giữa → tính lại theo (không đặt lại
        // công thức ở KQ!Z99: đọc lại giá trị đã tính).
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(122), "sau khi doi neo giua: 2+3+110+3+4")
    }

    // MARK: - M7 lát 139: tên làm neo tràn 3D `S1:S3!Tong#`

    /// Tên Tong cục bộ trên từng sheet, công thức `=A1#` (neo tràn của sheet
    /// đó); tràn 3D 7×2 như lát 134 (tổng 46, 9 số).
    private func spillNameEngine() throws -> FormulaEngine {
        let e = spillEngine()
        let spillA1 = try FormulaParser.parse("=A1#")
        e.defineNameExpression("Tong", localSheet: "S1", expr: spillA1)
        e.defineNameExpression("Tong", localSheet: "S2", expr: spillA1)
        e.defineNameExpression("Tong", localSheet: "S3", expr: spillA1)
        return e
    }

    func testThreeDSpillViaName() throws {
        // Parser giữ đúng dạng như tràn 3D ô trực tiếp (lát 134), chỉ khác
        // đầu phải là tên có định rõ sheet.
        XCTAssertEqual(try FormulaParser.parse("=SUM(S1:S3!Tong#)"),
                       .call("SUM", [.rangeOp(.cell(sheet: nil, ref: CellReference(column: 19, row: 1)),
                                              .spill(.qualifiedName(sheet: "S3", name: "Tong")))]),
                       "parse S1:S3!Tong#")
        XCTAssertEqual(try FormulaParser.parse("=SUM('S1:S3'!Tong#)"),
                       .call("SUM", [.rangeOp(.cell(sheet: nil, ref: CellReference(column: 19, row: 1)),
                                              .spill(.qualifiedName(sheet: "S3", name: "Tong")))]),
                       "parse dang nhay 'S1:S3'!Tong#")
        let e = try spillNameEngine()
        XCTAssertEqual(calc(e, "=SUM(S1:S3!Tong#)"), .number(46))
        XCTAssertEqual(calc(e, "=COUNT(S1:S3!Tong#)"), .number(9))
        XCTAssertEqual(calc(e, "=MIN(S1:S3!Tong#)"), .number(1))
        XCTAssertEqual(calc(e, "=MAX(S1:S3!Tong#)"), .number(20))
        XCTAssertEqual(calc(e, "=ROWS(S1:S3!Tong#)"), .number(7))
        XCTAssertEqual(calc(e, "=COLUMNS(S1:S3!Tong#)"), .number(2))
        XCTAssertEqual(calc(e, "=INDEX(S1:S3!Tong#,4,1)"), .number(10))
        XCTAssertEqual(calc(e, "=INDEX(S1:S3!Tong#,7,2)"), .number(4))
        XCTAssertEqual(calc(e, "=S1:S3!Tong#"), .number(1), "ngữ cảnh vô hướng: góc trên-trái")
        XCTAssertEqual(calc(e, "=SUM(S2:S2!Tong#)"), .number(30))
        XCTAssertEqual(calc(e, "=SUM(S2:S3!Tong#)"), .number(40))
        XCTAssertEqual(calc(e, "=SUM(s1:s3!tong#)"), .number(46), "không phân biệt hoa/thường")
        XCTAssertEqual(calc(e, "=SUM('S1:S3'!Tong#)"), .number(46), "dạng nháy")
        XCTAssertEqual(cse(e, "=S1:S3!Tong#", "G1:H7"),
                       [.number(1), .empty, .number(2), .empty, .number(3), .empty,
                        .number(10), .empty, .number(20), .empty,
                        .number(1), .number(2), .number(3), .number(4)],
                       "tràn xếp chồng qua CSE: đúng lưới 7x2")
        // Công thức `=S1:S3!Tong#` tự tràn lưới xếp chồng 7×2.
        let e2 = try spillNameEngine()
        e2.setFormula("=S1:S3!Tong#", sheet: "KQ", at: "A1")
        e2.recalculate()
        XCTAssertEqual(e2.value(sheet: "KQ", at: "A1"), .number(1))
        XCTAssertEqual(e2.value(sheet: "KQ", at: "A4"), .number(10))
        XCTAssertEqual(e2.value(sheet: "KQ", at: "A7"), .number(3))
        XCTAssertEqual(e2.value(sheet: "KQ", at: "B6"), .number(2))
        XCTAssertEqual(e2.value(sheet: "KQ", at: "B7"), .number(4))
        // Chuỗi tên: Tong2 = Tong# trên từng sheet.
        let e3 = try spillNameEngine()
        let tong2 = try FormulaParser.parse("=Tong#")
        e3.defineNameExpression("Tong2", localSheet: "S1", expr: tong2)
        e3.defineNameExpression("Tong2", localSheet: "S2", expr: tong2)
        e3.defineNameExpression("Tong2", localSheet: "S3", expr: tong2)
        XCTAssertEqual(calc(e3, "=SUM(S1:S3!Tong2#)"), .number(46), "chuỗi tên Tong2 = Tong#")
    }

    func testThreeDSpillViaNameDifferentAnchors() throws {
        // Neo khác ô trên các sheet: S1 Tong = A1#, S2 Tong = B1#,
        // S3 Tong = A1# — giá trị vẫn xếp chồng theo neo của từng sheet.
        let e = spillEngine()
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "B1")
        e.defineNameExpression("Tong", localSheet: "S1", expr: try FormulaParser.parse("=A1#"))
        e.defineNameExpression("Tong", localSheet: "S2", expr: try FormulaParser.parse("=B1#"))
        e.defineNameExpression("Tong", localSheet: "S3", expr: try FormulaParser.parse("=A1#"))
        XCTAssertEqual(calc(e, "=SUM(S1:S3!Tong#)"), .number(226), "6 + 210 + 10")
        XCTAssertEqual(calc(e, "=COUNT(S1:S3!Tong#)"), .number(9))
        XCTAssertEqual(calc(e, "=INDEX(S1:S3!Tong#,4,1)"), .number(100), "hàng 4 = S2 hàng 1 = 100")
        XCTAssertEqual(calc(e, "=INDEX(S1:S3!Tong#,5,1)"), .number(110))
        XCTAssertEqual(calc(e, "=INDEX(S1:S3!Tong#,6,2)"), .number(2))
        XCTAssertEqual(calc(e, "=ROWS(S1:S3!Tong#)"), .number(7))
    }

    func testThreeDSpillViaNameErrors() throws {
        let e = try spillNameEngine()
        // Neo bị chặn trên một sheet → #SPILL! lan qua cả tham chiếu 3D.
        e.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e, "=SUM(S1:S3!Tong#)"), .error("#SPILL!"), "neo bi chan qua ten")
        XCTAssertEqual(calc(e, "=SUM('S1:S3'!Tong#)"), .error("#SPILL!"), "neo bi chan qua ten dang nhay")
        // Neo không tràn (hằng) → #VALUE! như `D1#` một sheet.
        let e2 = try spillNameEngine()
        e2.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(S1:S3!Tong#)"), .error("#VALUE!"), "neo khong tran qua ten")
        // Tên không phải tràn (công thức vô hướng) → #VALUE!.
        let e3 = try spillNameEngine()
        e3.defineNameExpression("Tong", localSheet: "S3", expr: .number(5))
        XCTAssertEqual(calc(e3, "=SUM(S1:S3!Tong#)"), .error("#VALUE!"), "ten khong phai tran")
        // Tên thiếu trên một sheet → #VALUE! (không có neo để xếp chồng).
        let e4 = spillEngine()
        e4.defineNameExpression("Tong", localSheet: "S1", expr: try FormulaParser.parse("=A1#"))
        e4.defineNameExpression("Tong", localSheet: "S3", expr: try FormulaParser.parse("=A1#"))
        XCTAssertEqual(calc(e4, "=SUM(S1:S3!Tong#)"), .error("#VALUE!"), "ten thieu tren sheet giua")
        // Đảo thứ tự sheet → #REF! như 3D thường (lát 106).
        XCTAssertEqual(calc(e2, "=SUM(S3:S1!Tong#)"), .error("#REF!"), "dao thu tu sheet")
        // Ô trái không phải tên sheet → vẫn là `:` thường → #VALUE!.
        XCTAssertEqual(calc(e2, "=SUM(Q9:S3!Tong#)"), .error("#VALUE!"), "o trai khong phai ten sheet")
    }

    func testThreeDSpillViaNameDependency() throws {
        let e = try spillNameEngine()
        XCTAssertEqual(calc(e, "=SUM(S1:S3!Tong#)"), .number(46), "truoc khi doi neo giua")
        // Đổi công thức neo trên sheet giữa → tính lại theo.
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(226), "sau khi doi neo giua: 6+210+10")
        // Vòng qua neo sheet giữa → #REF! (sắp topo phát hiện vòng nhờ cạnh
        // phụ thuộc tới S2!A1; không có cạnh này sẽ chỉ còn #VALUE!).
        let e2 = try spillNameEngine()
        e2.setFormula("=KQ!Z99+1", sheet: "S2", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(S1:S3!Tong#)"), .error("#REF!"), "vong qua neo sheet giua")
    }

    func testOffsetOnThreeDSpillViaName() throws {
        let e = try spillNameEngine()
        XCTAssertEqual(calc(e, "=OFFSET(S1:S3!Tong#,1,0)"), .number(2), "OFFSET qua ten vo huong: goc tren-trai cua luoi da dich")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!Tong#,1,0))"), .number(32), "OFFSET qua ten dich 1 hang: 2+3+20+3+4")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!Tong#,0,1))"), .number(6), "OFFSET qua ten dich 1 cot: chi S3 co cot 2")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(S1:S3!Tong#,1,0))"), .number(7))
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!Tong#,0,0,2,1))"), .number(37), "OFFSET qua ten cao 2 rong 1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET('S1:S3'!Tong#,1,0))"), .number(32), "OFFSET qua ten dang nhay")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!Tong#,0,0))"), .number(46), "OFFSET qua ten khong dich")
        // Neo bị chặn → #SPILL!; neo không tràn → #VALUE!; dịch khỏi bảng → #REF!.
        let e2 = try spillNameEngine()
        e2.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S1:S3!Tong#,1,0))"), .error("#SPILL!"), "neo bi chan qua OFFSET ten")
        let e3 = try spillNameEngine()
        e3.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(S1:S3!Tong#,1,0))"), .error("#VALUE!"), "neo khong tran qua OFFSET ten")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(S1:S3!Tong#,-1,0))"), .error("#REF!"), "OFFSET ten dich len tren hang 1")
        // Neo khác ô trên các sheet — M7 lát 151: OFFSET nay dịch được
        // neo riêng từng sheet (xem testOffsetOnThreeDSpillDifferentAnchors).
        let e4 = spillEngine()
        e4.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "B1")
        e4.defineNameExpression("Tong", localSheet: "S1", expr: try FormulaParser.parse("=A1#"))
        e4.defineNameExpression("Tong", localSheet: "S2", expr: try FormulaParser.parse("=B1#"))
        e4.defineNameExpression("Tong", localSheet: "S3", expr: try FormulaParser.parse("=A1#"))
        XCTAssertEqual(calc(e4, "=SUM(OFFSET(S1:S3!Tong#,1,0))"), .number(122), "neo khac o: OFFSET dich 1 hang: 5+110+7")
    }

    // MARK: - M7 lát 142: tên làm neo tràn 3D, sheet đầu tên dài `'My Sheet:S3'!Tong#`

    /// Như `spillNameEngine` nhưng sheet đầu tên dài có dấu cách
    /// ("My Sheet" thay S1); tràn 3D 7×2 như lát 134 (tổng 46, 9 số).
    private func longFirstSheetEngine() throws -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.addSheet("My Sheet")
        e.addSheet("S2")
        e.addSheet("S3")
        e.addSheet("KQ")
        e.setFormula("=SEQUENCE(3)", sheet: "My Sheet", at: "A1")
        e.setFormula("=SEQUENCE(2,1,10,10)", sheet: "S2", at: "A1")
        e.setFormula("=SEQUENCE(2,2)", sheet: "S3", at: "A1")
        let spillA1 = try FormulaParser.parse("=A1#")
        e.defineNameExpression("Tong", localSheet: "My Sheet", expr: spillA1)
        e.defineNameExpression("Tong", localSheet: "S2", expr: spillA1)
        e.defineNameExpression("Tong", localSheet: "S3", expr: spillA1)
        return e
    }

    func testThreeDSpillLongFirstSheetName() throws {
        // Parser: tên sheet đầu dài không nhét được vào CellReference
        // (lát 139 chỉ nhận dạng ngắn `S1`) nên mang tên trong trường
        // `sheet` của ô trái (ô A1 giả — tầng tính chỉ dùng tên sheet).
        XCTAssertEqual(try FormulaParser.parse("=SUM('My Sheet:S3'!Tong#)"),
                       .call("SUM", [.rangeOp(.cell(sheet: "My Sheet", ref: CellReference(column: 1, row: 1)),
                                              .spill(.qualifiedName(sheet: "S3", name: "Tong")))]),
                       "parse 'My Sheet:S3'!Tong#")
        let e = try longFirstSheetEngine()
        XCTAssertEqual(calc(e, "=SUM('My Sheet:S3'!Tong#)"), .number(46))
        XCTAssertEqual(calc(e, "=COUNT('My Sheet:S3'!Tong#)"), .number(9))
        XCTAssertEqual(calc(e, "=ROWS('My Sheet:S3'!Tong#)"), .number(7))
        XCTAssertEqual(calc(e, "=COLUMNS('My Sheet:S3'!Tong#)"), .number(2))
        XCTAssertEqual(calc(e, "=INDEX('My Sheet:S3'!Tong#,4,1)"), .number(10))
        XCTAssertEqual(calc(e, "=INDEX('My Sheet:S3'!Tong#,7,2)"), .number(4))
        XCTAssertEqual(calc(e, "='My Sheet:S3'!Tong#"), .number(1), "ngữ cảnh vô hướng: góc trên-trái")
        XCTAssertEqual(calc(e, "=SUM('My Sheet:S2'!Tong#)"), .number(36), "chi My Sheet + S2: 6+30")
        XCTAssertEqual(calc(e, "=SUM('My Sheet:My Sheet'!Tong#)"), .number(6), "mot sheet ten dai")
        XCTAssertEqual(calc(e, "=SUM('My Sheet:S3'!A1#)"), .number(46), "o neo truc tiep, sheet dau ten dai")
        XCTAssertEqual(cse(e, "='My Sheet:S3'!Tong#", "G1:H7"),
                       [.number(1), .empty, .number(2), .empty, .number(3), .empty,
                        .number(10), .empty, .number(20), .empty,
                        .number(1), .number(2), .number(3), .number(4)],
                       "tràn xếp chồng qua CSE: đúng lưới 7x2")
        // OFFSET qua tên, sheet đầu tên dài (đi `threeDSpillRef` dạng mới).
        XCTAssertEqual(calc(e, "=SUM(OFFSET('My Sheet:S3'!Tong#,1,0))"), .number(32), "OFFSET qua ten dich 1 hang")
        XCTAssertEqual(calc(e, "=SUM(OFFSET('My Sheet:S3'!A1#,1,0))"), .number(32), "OFFSET o neo dich 1 hang")
        // `:` giữa hai đầu mút tràn 3D tên dài (đi `threeDSpillRangeOp` dạng mới).
        XCTAssertEqual(calc(e, "=SUM('My Sheet:S3'!A1#:OFFSET('My Sheet:S3'!A1#,1,0))"), .number(46),
                       "tran 3D : OFFSET tren tran 3D ten dai")
        // INDIRECT giữ dạng mới (qua tên — `.rangeOp` đi `threeDSpillValue`).
        // Dạng ô `'My Sheet:S3'!A1#` qua INDIRECT vẫn #REF! (giới hạn đã
        // biết: `.spill(.range3D)` chưa qua được `indirectSpill` — có từ
        // trước, dạng ngắn `'S1:S3'!A1#` qua INDIRECT cũng vậy).
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"'My Sheet:S3'!Tong#\"))"), .number(46), "INDIRECT tran 3D ten dai")
        // Lỗi lan nguyên vẹn: đảo thứ tự sheet → #REF!; sheet đầu không
        // tồn tại → #REF! như `S1:S4!A1` (lát 106) — khác `Q9:S3!...`
        // (#VALUE!): Q9 không phải tên sheet nên là `:` thường.
        XCTAssertEqual(calc(e, "=SUM('S3:My Sheet'!Tong#)"), .error("#REF!"), "dao thu tu sheet ten dai")
        XCTAssertEqual(calc(e, "=SUM('Nope:S3'!Tong#)"), .error("#REF!"), "sheet dau khong ton tai")
        // Dạng không nháy có định rõ sheet hai đầu nay cũng là tràn 3D
        // (như Excel `Sheet1!A1:Sheet3!A1#`; trước lát này → #VALUE!):
        // ô trái chỉ đóng góp tên sheet đầu, ô của nó bị bỏ qua.
        let e2 = spillEngine()
        XCTAssertEqual(calc(e2, "=SUM(S1!A1:S3!A1#)"), .number(46), "S1!A1:S3!A1# la tran 3D")
        XCTAssertEqual(calc(e2, "=SUM(S1!B2:S3!A1#)"), .number(46), "o trai S1!B2 bi bo qua")
        XCTAssertEqual(calc(e2, "=SUM(Data!B2:S3!A1#)"), .error("#VALUE!"), "Data khong co tran tai A1")
    }

    func testThreeDSpillLongFirstSheetNameErrors() throws {
        // Tên không phân giải được trên một sheet → #VALUE! (đường thường).
        let e = try longFirstSheetEngine()
        let e2 = FormulaEngine()
        e2.addSheet("Data")
        e2.addSheet("My Sheet")
        e2.addSheet("S2")
        e2.addSheet("S3")
        e2.addSheet("KQ")
        e2.setFormula("=SEQUENCE(3)", sheet: "My Sheet", at: "A1")
        e2.setFormula("=SEQUENCE(2,1,10,10)", sheet: "S2", at: "A1")
        e2.setFormula("=SEQUENCE(2,2)", sheet: "S3", at: "A1")
        let spillA1 = try FormulaParser.parse("=A1#")
        e2.defineNameExpression("Tong", localSheet: "My Sheet", expr: spillA1)
        e2.defineNameExpression("Tong", localSheet: "S3", expr: spillA1)
        XCTAssertEqual(calc(e2, "=SUM('My Sheet:S3'!Tong#)"), .error("#VALUE!"), "Tong thieu tren S2")
        // Tên không tồn tại → #NAME! như Excel (khác tên thiếu trên một
        // sheet → #VALUE!); dạng ngắn cũng vậy.
        XCTAssertEqual(calc(e, "=SUM('My Sheet:S3'!KhongCo#)"), .error("#NAME?"), "ten khong ton tai")
        let e3 = try spillNameEngine()
        XCTAssertEqual(calc(e3, "=SUM(S1:S3!KhongCo#)"), .error("#NAME?"), "ten khong ton tai: dang ngan cung #NAME?")
    }

    func testThreeDSpillLongFirstSheetNameDependency() throws {
        let e = try longFirstSheetEngine()
        XCTAssertEqual(calc(e, "=SUM('My Sheet:S3'!Tong#)"), .number(46), "truoc khi doi neo giua")
        // Đổi công thức neo trên sheet giữa → tính lại theo.
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(226), "sau khi doi neo giua: 6+210+10")
        // Vòng qua neo sheet giữa → #REF! (cạnh phụ thuộc tới S2!A1
        // qua `rangeOp3DSpillNameSpan` dạng mới).
        let e2 = try longFirstSheetEngine()
        e2.setFormula("=KQ!Z99+1", sheet: "S2", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM('My Sheet:S3'!Tong#)"), .error("#REF!"), "vong qua neo sheet giua")
    }

    // MARK: - M7 lát 140: OFFSET qua INDIRECT/CHOOSE giữ tràn 3D

    /// OFFSET(INDIRECT("S1:S3!A1#"),...) — INDIRECT trả `.array` xếp chồng
    /// nên OFFSET chỉ thấy mảng → #VALUE!; nay theo chuỗi tới tràn 3D rồi
    /// dịch neo trên từng sheet như OFFSET trực tiếp (lát 138).
    func testOffsetOnThreeDSpillViaIndirect() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=OFFSET(INDIRECT(\"S1:S3!A1#\"),1,0)"), .number(2), "OFFSET INDIRECT 3D vo huong: goc tren-trai cua luoi da dich")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"S1:S3!A1#\"),0,0))"), .number(46), "OFFSET INDIRECT 3D khong dich: tong 46")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"S1:S3!A1#\"),1,0))"), .number(32), "OFFSET INDIRECT 3D dich 1 hang: 2+3+20+3+4")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"S1:S3!A1#\"),0,1))"), .number(6), "OFFSET INDIRECT 3D dich 1 cot: chi S3 co cot 2: 2+4")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(INDIRECT(\"S1:S3!A1#\"),1,0))"), .number(7), "OFFSET INDIRECT 3D dich 1 hang: 7 hang")
        XCTAssertEqual(calc(e, "=COLUMNS(OFFSET(INDIRECT(\"S1:S3!A1#\"),1,0))"), .number(2), "OFFSET INDIRECT 3D dich 1 hang: 2 cot")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"S1:S3!A1#\"),0,0,2,1))"), .number(37), "OFFSET INDIRECT 3D cao 2 rong 1: 1+2+10+20+1+3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"'S1:S3'!A1#\"),1,0))"), .number(32), "OFFSET INDIRECT 3D dang nhay")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"s1:s3!a1#\"),1,0))"), .number(32), "OFFSET INDIRECT 3D khong phan biet hoa/thuong")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"S1:S3!A1#\"),0,0,1,2))"), .number(14), "OFFSET INDIRECT 3D cao 1 rong 2: 1+10+1+2")
        XCTAssertEqual(calc(e, "=INDEX(OFFSET(INDIRECT(\"S1:S3!A1#\"),1,0),4,1)"), .number(20), "OFFSET INDIRECT 3D dich: hang 4 = S2 hang 1 = 20")
        XCTAssertEqual(cse(e, "=OFFSET(INDIRECT(\"S1:S3!A1#\"),1,0)", "G1:H7"),
                       [.number(2), .empty, .number(3), .empty, .empty, .empty,
                        .number(20), .empty, .empty, .empty, .number(3), .number(4),
                        .empty, .empty],
                       "OFFSET INDIRECT 3D dich 1 hang qua CSE: dung luoi 7x2")
        // INDIRECT giữ tên làm neo tràn 3D (lát 139).
        let e2 = try! spillNameEngine()
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(INDIRECT(\"S1:S3!Tong#\"),1,0))"), .number(32), "OFFSET INDIRECT 3D qua ten Tong")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(INDIRECT(\"S1:S3!Tong#\"),0,1))"), .number(6), "OFFSET INDIRECT 3D qua ten dich 1 cot")
    }

    /// OFFSET(CHOOSE(1,S1:S3!A1#),...) — CHOOSE trả `.array` nên OFFSET chỉ
    /// thấy mảng → #VALUE!; nay theo nhánh được chọn tới tràn 3D rồi dịch
    /// như OFFSET trực tiếp (lát 138). Cả tên workbook giữ tràn 3D
    /// (Sp3D = S1:S3!A1#) — trực tiếp và qua CHOOSE.
    func testOffsetOnThreeDSpillViaChoose() throws {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1,S1:S3!A1#),1,0))"), .number(32), "OFFSET CHOOSE 3D nhanh 1: tong 32")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(2,S1:S3!A1#,S1:S3!A1#),1,0))"), .number(32), "OFFSET CHOOSE 3D nhanh 2: tong 32")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1,'S1:S3'!A1#),1,0))"), .number(32), "OFFSET CHOOSE 3D dang nhay")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1,INDIRECT(\"S1:S3!A1#\")),1,0))"), .number(32), "OFFSET CHOOSE cua INDIRECT 3D")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(CHOOSE(1,\"S1:S3!A1#\")),1,0))"), .number(32), "OFFSET INDIRECT cua CHOOSE tra chuoi 3D")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1,CHOOSE(1,S1:S3!A1#)),1,0))"), .number(32), "OFFSET CHOOSE long nhau giu tran 3D")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1,S1:S3!A1#),0,0,2,1))"), .number(37), "OFFSET CHOOSE 3D cao 2 rong 1")
        XCTAssertEqual(calc(e, "=OFFSET(CHOOSE(1,S1:S3!A1#),1,0)"), .number(2), "OFFSET CHOOSE 3D vo huong: goc tren-trai")
        XCTAssertEqual(cse(e, "=OFFSET(CHOOSE(1,S1:S3!A1#),1,0)", "G1:H7"),
                       [.number(2), .empty, .number(3), .empty, .empty, .empty,
                        .number(20), .empty, .empty, .empty, .number(3), .number(4),
                        .empty, .empty],
                       "OFFSET CHOOSE 3D dich 1 hang qua CSE: dung luoi 7x2")
        // CHOOSE giữ tên làm neo tràn 3D (lát 139).
        let e2 = try spillNameEngine()
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(CHOOSE(1,S1:S3!Tong#),1,0))"), .number(32), "OFFSET CHOOSE 3D qua ten Tong")
        // Tên workbook giữ tràn 3D: Sp3D = S1:S3!A1# — trực tiếp và qua CHOOSE.
        let e3 = spillEngine()
        e3.defineNameExpression("Sp3D", expr: try FormulaParser.parse("=S1:S3!A1#"))
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(Sp3D,1,0))"), .number(32), "OFFSET qua ten workbook giu tran 3D")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(CHOOSE(1,Sp3D),1,0))"), .number(32), "OFFSET CHOOSE qua ten workbook giu tran 3D")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(Sp3D,0,1))"), .number(6), "OFFSET ten workbook dich 1 cot")
    }

    /// Lỗi lan nguyên vẹn qua OFFSET(INDIRECT/CHOOSE giữ tràn 3D).
    func testOffsetOnThreeDSpillViaIndirectChooseErrors() {
        let e = spillEngine()
        // Neo bị chặn trên một sheet → #SPILL!.
        e.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"S1:S3!A1#\"),1,0))"), .error("#SPILL!"), "neo bi chan qua OFFSET INDIRECT 3D")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1,S1:S3!A1#),1,0))"), .error("#SPILL!"), "neo bi chan qua OFFSET CHOOSE 3D")
        // Neo không tràn (hằng) → #VALUE!.
        let e2 = spillEngine()
        e2.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(INDIRECT(\"S1:S3!A1#\"),1,0))"), .error("#VALUE!"), "neo khong tran qua OFFSET INDIRECT 3D")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(CHOOSE(1,S1:S3!A1#),1,0))"), .error("#VALUE!"), "neo khong tran qua OFFSET CHOOSE 3D")
        // Dịch ra khỏi bảng → #REF!; đảo thứ tự sheet → #REF!.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(INDIRECT(\"S1:S3!A1#\"),-1,0))"), .error("#REF!"), "OFFSET INDIRECT 3D dich len tren hang 1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(INDIRECT(\"S3:S1!A1#\"),1,0))"), .error("#REF!"), "OFFSET INDIRECT 3D dao thu tu sheet")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(CHOOSE(1,S1:S3!A1#),0,0,0,1))"), .error("#VALUE!"), "OFFSET CHOOSE 3D cao 0")
        // CHOOSE: chỉ số ngoài phạm vi → #VALUE!; nhánh không phải tràn 3D → #VALUE!.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(CHOOSE(3,S1:S3!A1#),1,0))"), .error("#VALUE!"), "CHOOSE chi so ngoai pham vi")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(CHOOSE(2,S1:S3!A1#,S1:S3!A1),1,0))"), .error("#VALUE!"), "CHOOSE nhanh 2 la vung 3D khong tran")
        // INDIRECT: chuỗi không có `#` (vùng 3D thường) → #VALUE!;
        // R1C1 (a1=FALSE) không có dạng 3D → #REF!; sheet lạ → #REF!.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(INDIRECT(\"S1:S3!A1\"),1,0))"), .error("#VALUE!"), "INDIRECT vung 3D khong tran")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(INDIRECT(\"S1:S3!A1#\",FALSE),1,0))"), .error("#REF!"), "INDIRECT R1C1 khong co dang 3D")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(INDIRECT(\"KhongCo!A1#\"),1,0))"), .error("#REF!"), "INDIRECT sheet la")
    }

    /// Đổi neo giữa thì tính lại theo — cả ba dạng (recalculate() tính lại
    /// toàn bộ nên INDIRECT động cũng theo; CHOOSE/tên có cạnh phụ thuộc
    /// tĩnh qua `expandedReferences` nên còn phát hiện được vòng).
    func testOffsetOnThreeDSpillViaIndirectChooseDependency() throws {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"S1:S3!A1#\"),1,0))"), .number(32), "INDIRECT truoc khi doi neo giua")
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(122), "INDIRECT sau khi doi neo giua: 2+3+110+3+4")
        let e2 = spillEngine()
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(CHOOSE(1,S1:S3!A1#),1,0))"), .number(32), "CHOOSE truoc khi doi neo giua")
        e2.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e2.recalculate()
        XCTAssertEqual(e2.value(sheet: "KQ", at: "Z99"), .number(122), "CHOOSE sau khi doi neo giua")
        let e3 = spillEngine()
        e3.defineNameExpression("Sp3D", expr: try FormulaParser.parse("=S1:S3!A1#"))
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(Sp3D,1,0))"), .number(32), "ten workbook truoc khi doi neo giua")
        e3.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e3.recalculate()
        XCTAssertEqual(e3.value(sheet: "KQ", at: "Z99"), .number(122), "ten workbook sau khi doi neo giua")
        // Vòng qua neo sheet giữa → #REF! (CHOOSE/tên có cạnh phụ thuộc tĩnh;
        // dạng INDIRECT không có cạnh tĩnh nên không kiểm ở đây).
        let e4 = spillEngine()
        e4.setFormula("=KQ!Z99+1", sheet: "S2", at: "A1")
        XCTAssertEqual(calc(e4, "=SUM(OFFSET(CHOOSE(1,S1:S3!A1#),1,0))"), .error("#REF!"), "vong qua neo giua qua CHOOSE")
        let e5 = spillEngine()
        e5.defineNameExpression("Sp3D", expr: try FormulaParser.parse("=S1:S3!A1#"))
        e5.setFormula("=KQ!Z99+1", sheet: "S2", at: "A1")
        XCTAssertEqual(calc(e5, "=SUM(OFFSET(Sp3D,1,0))"), .error("#REF!"), "vong qua neo giua qua ten workbook")
    }

    // MARK: - M7 lát 141: OFFSET trên tràn 3D làm đầu mút `:`
    //
    // `OFFSET(S1:S3!A1#,r,c[,h,w])` đã trả lưới xếp chồng (lát 138) nhưng
    // làm đầu mút `:` vẫn #VALUE! (lát 140): `rangeEndpoint` chỉ biết tràn
    // một sheet. Nay `:` nhận hai đầu mút là OFFSET trên tràn 3D (trực
    // tiếp / qua INDIRECT / CHOOSE / tên giữ tràn 3D, lát 140) hoặc tràn 3D
    // trực tiếp (`S1:S3!A1#`, `S1:S3!Tong#`): hộp bao trên từng sheet, giá
    // trị tràn phủ lên, xếp chồng dọc như OFFSET 3D (lát 138).
    // Hộp bao tính theo từng sheet (S1 A=[1,2,3], S2 A=[10,20],
    // S3 A=[[1,2],[3,4]] — xem spillEngine; không có tràn cột B):
    // - `OFFSET(...,1,0):OFFSET(...,2,0)` → S1 hàng 2–4 [2,3,–]=5,
    //   S2 hàng 2–4 [20,–,–]=20, S3 hàng 2–4 [[3,4],[–,–],[–,–]]=7 → SUM 32.
    // - `OFFSET(...,0,0):OFFSET(...,1,0)` → S1 [1,2,3,–]=6, S2 [10,20,–,–]=30,
    //   S3 [[1,2],[3,4],[–,–]]=10 → SUM 46.
    // - `OFFSET(...,0,0,2,1):OFFSET(...,0,0,1,2)` → hộp 2 hàng × 2 cột mỗi
    //   sheet: S1 1+2=3, S2 10+20=30, S3 1+2+3+4=10 (cột B trên S1/S2 trống;
    //   cột B trên S3 lấy từ chính lưới tràn 2×2 của neo) → SUM 43.

    func testOffsetOnThreeDSpillAsRangeEndpoint() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=OFFSET(S1:S3!A1#,1,0):OFFSET(S1:S3!A1#,2,0)"), .number(2), "OFFSET 3D lam dau mut : vo huong: goc tren-trai cua luoi xep chong")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!A1#,1,0):OFFSET(S1:S3!A1#,2,0))"), .number(32), "OFFSET 3D : tong 32")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!A1#,0,0):OFFSET(S1:S3!A1#,1,0))"), .number(46), "OFFSET 3D : khong dich toi dich 1 hang: tong 46")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!A1#,0,0,2,1):OFFSET(S1:S3!A1#,0,0,1,2))"), .number(43), "OFFSET 3D : hop 2x2 moi sheet: tong 43")
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1#:OFFSET(S1:S3!A1#,1,0))"), .number(46), "tran 3D truc tiep : OFFSET 3D: tong 46")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(S1:S3!A1#,1,0):OFFSET(S1:S3!A1#,2,0))"), .number(10), "OFFSET 3D : 10 hang (4+3+3)")
        XCTAssertEqual(calc(e, "=COLUMNS(OFFSET(S1:S3!A1#,1,0):OFFSET(S1:S3!A1#,2,0))"), .number(2), "OFFSET 3D : 2 cot (S3 rong 2)")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!A1#,0,1):OFFSET(S1:S3!A1#,0,1))"), .number(6), "OFFSET 3D dich 1 cot : chinh no: chi S3 co cot 2: 2+4")
        XCTAssertEqual(cse(e, "=OFFSET(S1:S3!A1#,1,0):OFFSET(S1:S3!A1#,2,0)", "G1:H10"),
                       [.number(2), .empty, .number(3), .empty, .empty, .empty, .empty, .empty,
                        .number(20), .empty, .empty, .empty, .empty, .empty,
                        .number(3), .number(4), .empty, .empty, .empty, .empty],
                       "OFFSET 3D : qua CSE: dung luoi xep chong 10x2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"S1:S3!A1#\"),1,0):OFFSET(INDIRECT(\"S1:S3!A1#\"),2,0))"), .number(32), "OFFSET INDIRECT 3D : tong 32")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1,S1:S3!A1#),1,0):OFFSET(CHOOSE(1,S1:S3!A1#),2,0))"), .number(32), "OFFSET CHOOSE 3D : tong 32")
        // Tên làm neo tràn 3D (lát 139) + tên workbook giữ tràn 3D (lát 140).
        let e2 = try! spillNameEngine()
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S1:S3!Tong#,1,0):OFFSET(S1:S3!Tong#,2,0))"), .number(32), "OFFSET qua ten Tong 3D : tong 32")
        XCTAssertEqual(calc(e2, "=SUM(S1:S3!Tong#:OFFSET(S1:S3!Tong#,1,0))"), .number(46), "ten Tong 3D : OFFSET qua ten: tong 46")
        let e3 = spillEngine()
        e3.defineNameExpression("Sp3D", expr: try! FormulaParser.parse("=S1:S3!A1#"))
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(Sp3D,1,0):OFFSET(Sp3D,2,0))"), .number(32), "OFFSET qua ten workbook 3D : tong 32")
    }

    /// Lỗi lan nguyên vẹn qua `:` có đầu mút OFFSET trên tràn 3D.
    func testOffsetOnThreeDSpillAsRangeEndpointErrors() {
        let e = spillEngine()
        // Neo bị chặn trên một sheet → #SPILL! lan qua `:`.
        e.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!A1#,1,0):OFFSET(S1:S3!A1#,2,0))"), .error("#SPILL!"), "neo bi chan qua OFFSET 3D :")
        // Neo không tràn (hằng) → #VALUE! như chính toán tử `#`.
        let e2 = spillEngine()
        e2.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S1:S3!A1#,1,0):OFFSET(S1:S3!A1#,2,0))"), .error("#VALUE!"), "neo khong tran qua OFFSET 3D :")
        // Dịch ra khỏi bảng → #REF!; đảo thứ tự sheet → #REF!.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S1:S3!A1#,-1,0):OFFSET(S1:S3!A1#,0,0))"), .error("#REF!"), "OFFSET 3D : dich len tren hang 1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S3:S1!A1#,1,0):OFFSET(S3:S1!A1#,2,0))"), .error("#REF!"), "OFFSET 3D : dao thu tu sheet")
        // Hai đầu mút khác dãy sheet → #VALUE!; một đầu là vùng thường → #VALUE!.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S1:S2!A1#,1,0):OFFSET(S2:S3!A1#,1,0))"), .error("#VALUE!"), "OFFSET 3D : khac day sheet")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S1:S3!A1#,1,0):A1)"), .error("#VALUE!"), "OFFSET 3D : vung thuong")
        // INDEX trên tràn 3D chưa trả tham chiếu 3D nên chưa làm đầu mút `:`
        // (giới hạn đã biết — việc lát sau); nay vẫn #VALUE! như đường thường.
        XCTAssertEqual(calc(e2, "=SUM(INDEX(S1:S3!A1#,1):OFFSET(S1:S3!A1#,1,0))"), .error("#VALUE!"), "INDEX tren tran 3D chua lam dau mut :")
    }

    /// Đổi công thức neo trên sheet giữa → `:` tính lại theo.
    func testOffsetOnThreeDSpillAsRangeEndpointDependency() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!A1#,1,0):OFFSET(S1:S3!A1#,2,0))"), .number(32), "truoc khi doi neo giua")
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(122), "sau khi doi neo giua: 5+110+7")
        // Vòng qua neo sheet giữa → #REF! (qua CHOOSE, như lát 140).
        let e2 = spillEngine()
        e2.setFormula("=KQ!Z99+1", sheet: "S2", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(CHOOSE(1,S1:S3!A1#),1,0):OFFSET(CHOOSE(1,S1:S3!A1#),2,0))"), .error("#REF!"), "vong qua neo giua qua CHOOSE :")
    }

    // MARK: - M7 lát 143: INDIRECT của dạng ô nháy `'S1:S3'!A1#`

    /// INDIRECT("'S1:S3'!A1#") — dạng nháy `.spill(.range3D)` (Excel tự
    /// sinh): trước lát này `indirectSpill` chỉ nhận `.cell`/`.name`/
    /// `.qualifiedName` nên mọi dạng này → #REF!; nay qua `eval` đường
    /// tràn 3D trực tiếp (lát 134) với hợp đồng lỗi của INDIRECT (lát 112).
    func testIndirectOnQuotedThreeDSpillCell() throws {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"'S1:S3'!A1#\"))"), .number(46), "INDIRECT dang nhay tran 3D: tong 46")
        XCTAssertEqual(calc(e, "=COUNT(INDIRECT(\"'S1:S3'!A1#\"))"), .number(9), "INDIRECT dang nhay tran 3D: 9 so")
        XCTAssertEqual(calc(e, "=MIN(INDIRECT(\"'S1:S3'!A1#\"))"), .number(1), "INDIRECT dang nhay tran 3D: MIN 1")
        XCTAssertEqual(calc(e, "=MAX(INDIRECT(\"'S1:S3'!A1#\"))"), .number(20), "INDIRECT dang nhay tran 3D: MAX 20")
        XCTAssertEqual(calc(e, "=ROWS(INDIRECT(\"'S1:S3'!A1#\"))"), .number(7), "INDIRECT dang nhay tran 3D: 7 hang")
        XCTAssertEqual(calc(e, "=COLUMNS(INDIRECT(\"'S1:S3'!A1#\"))"), .number(2), "INDIRECT dang nhay tran 3D: 2 cot")
        XCTAssertEqual(calc(e, "=INDEX(INDIRECT(\"'S1:S3'!A1#\"),4,1)"), .number(10), "INDIRECT dang nhay tran 3D: INDEX 4,1 = 10")
        XCTAssertEqual(calc(e, "=INDEX(INDIRECT(\"'S1:S3'!A1#\"),7,2)"), .number(4), "INDIRECT dang nhay tran 3D: INDEX 7,2 = 4")
        XCTAssertEqual(calc(e, "=INDIRECT(\"'S1:S3'!A1#\")"), .number(1), "INDIRECT dang nhay tran 3D vo huong: goc tren-trai")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"s1:s3!a1#\"))"), .number(46), "INDIRECT dang nhay tran 3D: khong phan biet hoa/thuong")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"'S2:S3'!A1#\"))"), .number(40), "INDIRECT dang nhay tran 3D: S2+S3 = 40")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"'S1:S1'!A1#\"))"), .number(6), "INDIRECT dang nhay tran 3D: mot sheet = 6")
        XCTAssertEqual(cse(e, "=INDIRECT(\"'S1:S3'!A1#\")", "G1:H7"),
                       [.number(1), .empty, .number(2), .empty, .number(3), .empty,
                        .number(10), .empty, .number(20), .empty,
                        .number(1), .number(2), .number(3), .number(4)],
                       "INDIRECT dang nhay tran 3D qua CSE: dung luoi 7x2")
        // Sheet đầu tên dài qua INDIRECT dạng ô nháy.
        let e2 = try longFirstSheetEngine()
        XCTAssertEqual(calc(e2, "=SUM(INDIRECT(\"'My Sheet:S3'!A1#\"))"), .number(46), "INDIRECT dang nhay tran 3D: sheet dau ten dai")
    }

    func testIndirectOnQuotedThreeDSpillErrors() {
        let e = spillEngine()
        // Đảo thứ tự sheet → #REF! như 3D trực tiếp.
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"'S3:S1'!A1#\"))"), .error("#REF!"), "INDIRECT dang nhay tran 3D: dao thu tu sheet")
        // Sheet không tồn tại → #REF!.
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"'Nope:S3'!A1#\"))"), .error("#REF!"), "INDIRECT dang nhay tran 3D: sheet dau khong ton tai")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"'S1:S9'!A1#\"))"), .error("#REF!"), "INDIRECT dang nhay tran 3D: sheet cuoi khong ton tai")
        // Neo không tràn → #REF! theo hợp đồng của INDIRECT (khác #VALUE!
        // của tràn trực tiếp, như lát 112).
        let e2 = spillEngine()
        e2.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(INDIRECT(\"'S1:S3'!A1#\"))"), .error("#REF!"), "INDIRECT dang nhay tran 3D: neo khong tran")
        // Neo bị chặn trên một sheet → #SPILL! lan qua.
        let e3 = spillEngine()
        e3.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e3, "=SUM(INDIRECT(\"'S1:S3'!A1#\"))"), .error("#SPILL!"), "INDIRECT dang nhay tran 3D: neo bi chan")
        // "#" sau vùng nhiều ô → #REF! (chỉ neo một ô mới là tràn 3D).
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"'S1:S3'!A1:B2#\"))"), .error("#REF!"), "INDIRECT dang nhay tran 3D: neo vung nhieu o")
    }

    /// Đổi công thức neo trên sheet giữa → tính lại theo; vòng qua neo
    /// giữa → #REF! (như dạng trực tiếp, lát 134 — INDIRECT không có cạnh
    /// phụ thuộc tĩnh nên vòng chỉ lộ lúc tính: neo giữa đọc lại ô đang
    /// tính thì không tràn được nữa).
    func testIndirectOnQuotedThreeDSpillDependency() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"'S1:S3'!A1#\"))"), .number(46), "truoc khi doi neo giua")
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(226), "sau khi doi neo giua: 6+210+10")
        // Vòng qua neo sheet giữa → #REF!.
        let e2 = spillEngine()
        e2.setFormula("=KQ!Z99+1", sheet: "S2", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(INDIRECT(\"'S1:S3'!A1#\"))"), .error("#REF!"), "vong qua neo giua qua INDIRECT dang nhay")
    }

    // MARK: - M7 lát 144: OFFSET lồng nhau trên tràn 3D

    /// OFFSET(OFFSET(S1:S3!A1#,r1,c1,h1,w1),r2,c2,h2,w2) ≡
    /// OFFSET(S1:S3!A1#,r1+r2,c1+c2,h2 ?? h1,w2 ?? w1) — như OFFSET lồng
    /// nhau trên tràn một sheet (lát 121): OFFSET trong trả tham chiếu nên
    /// OFFSET ngoài dịch tiếp trên cùng lưới tràn từng sheet. Trước lát này
    /// OFFSET ngoài chỉ thấy `.array` xếp chồng → #VALUE!.
    func testOffsetNestedOnThreeDSpill() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=OFFSET(OFFSET(S1:S3!A1#,1,0),1,0)"), .number(3), "OFFSET long 3D vo huong: dich 2 hang, goc tren-trai = 3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(S1:S3!A1#,1,0),1,0))"), .number(3), "OFFSET long 3D dich 2 hang: chi S1 hang 3 = 3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(S1:S3!A1#,1,0),0,1))"), .number(4), "OFFSET long 3D dich 1 hang 1 cot: chi S3 cot 2 = 4")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(OFFSET(S1:S3!A1#,1,0),1,0))"), .number(7), "OFFSET long 3D dich 2 hang: 7 hang")
        XCTAssertEqual(calc(e, "=COLUMNS(OFFSET(OFFSET(S1:S3!A1#,1,0),1,0))"), .number(2), "OFFSET long 3D dich 2 hang: 2 cot")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(S1:S3!A1#,0,0,2,1),1,0))"), .number(28), "OFFSET long 3D ke thua cao/rong trong: 2+3+20+3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(S1:S3!A1#,0,0,2,1),1,0,1,2))"), .number(29), "OFFSET long 3D ngoai ghi de cao/rong: 2+20+3+4")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(S1:S3!A1#,1,0),1,0,2,2))"), .number(3), "OFFSET long 3D cao 2 rong 2: chi S1 hang 3 = 3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(OFFSET(S1:S3!A1#,1,0),1,0),1,0))"), .number(0), "OFFSET long 3D ba lop dich 3 hang: het luoi")
        XCTAssertEqual(calc(e, "=OFFSET(OFFSET(OFFSET(S1:S3!A1#,1,0),1,0),1,0)"), .empty, "OFFSET long 3D ba lop vo huong: trong")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(INDIRECT(\"S1:S3!A1#\"),1,0),1,0))"), .number(3), "OFFSET long 3D qua INDIRECT")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(CHOOSE(1,S1:S3!A1#),1,0),1,0))"), .number(3), "OFFSET long 3D qua CHOOSE")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(INDIRECT(\"'S1:S3'!A1#\"),1,0),1,0))"), .number(3), "OFFSET long 3D dang nhay qua INDIRECT")
        XCTAssertEqual(cse(e, "=OFFSET(OFFSET(S1:S3!A1#,1,0),1,0)", "G1:H7"),
                       [.number(3), .empty, .empty, .empty, .empty, .empty, .empty, .empty,
                        .empty, .empty, .empty, .empty, .empty, .empty],
                       "OFFSET long 3D qua CSE: dung luoi 7x2")
        XCTAssertEqual(calc(e, "=INDEX(OFFSET(OFFSET(S1:S3!A1#,1,0),1,0),1,1)"), .number(3), "INDEX tren OFFSET long 3D: hang 1 cot 1 = 3")
        // Tên làm neo tràn 3D (lát 139) cũng lồng được.
        let e2 = try! spillNameEngine()
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(S1:S3!Tong#,1,0),1,0))"), .number(3), "OFFSET long 3D qua ten Tong")
    }

    /// Lỗi lan nguyên vẹn qua OFFSET lồng nhau trên tràn 3D.
    func testOffsetNestedOnThreeDSpillErrors() {
        let e = spillEngine()
        // Neo bị chặn trên một sheet → #SPILL! lan qua cả hai lớp.
        e.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(S1:S3!A1#,1,0),1,0))"), .error("#SPILL!"), "neo bi chan qua OFFSET long 3D")
        // Neo không tràn (hằng) → #VALUE! như chính toán tử `#`.
        let e2 = spillEngine()
        e2.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(S1:S3!A1#,1,0),1,0))"), .error("#VALUE!"), "neo khong tran qua OFFSET long 3D")
        // Lớp trong dịch ra khỏi bảng → #REF!; gộp hai lớp ra khỏi bảng → #REF!.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(S1:S3!A1#,-1,0),0,0))"), .error("#REF!"), "OFFSET long 3D lop trong dich len tren hang 1")
        // Trên e2 (neo S3 đã hỏng) lỗi neo trong lan trước khi gộp dịch
        // (như lát 121: đánh giá OFFSET trong trước) → #VALUE!, không phải #REF!.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(S1:S3!A1#,1,0),-2,0))"), .error("#VALUE!"), "OFFSET long 3D neo trong hong: loi neo lan truoc khi gop dich")
        // Gộp dịch ra khỏi bảng trên engine sạch → #REF! (1,0) + (-2,0) = (-1,0).
        let e3 = spillEngine()
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(OFFSET(S1:S3!A1#,1,0),-2,0))"), .error("#REF!"), "OFFSET long 3D gop dich len tren hang 1")
        // Đảo thứ tự sheet → #REF!.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(S3:S1!A1#,1,0),1,0))"), .error("#REF!"), "OFFSET long 3D dao thu tu sheet")
        // Cao/rộng ≤ 0 → #VALUE! (lớp ngoài hay lớp trong đều vậy).
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(S1:S3!A1#,1,0),0,0,0,1))"), .error("#VALUE!"), "OFFSET long 3D lop ngoai cao 0")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(S1:S3!A1#,0,0,0,1),1,0))"), .error("#VALUE!"), "OFFSET long 3D lop trong cao 0")
    }

    /// OFFSET lồng nhau trên tràn 3D làm đầu mút `:` (mở rộng lát 141).
    func testOffsetNestedOnThreeDSpillAsRangeEndpoint() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!A1#,1,0):OFFSET(OFFSET(S1:S3!A1#,1,0),1,0))"), .number(32), "OFFSET 3D : OFFSET long 3D: tong 32")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(S1:S3!A1#,1,0),1,0):OFFSET(OFFSET(S1:S3!A1#,1,0),2,0))"), .number(3), "OFFSET long 3D : OFFSET long 3D: tong 3")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(OFFSET(S1:S3!A1#,1,0),1,0):OFFSET(OFFSET(S1:S3!A1#,1,0),2,0))"), .number(10), "OFFSET long 3D : 10 hang (4+3+3)")
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1#:OFFSET(OFFSET(S1:S3!A1#,1,0),1,0))"), .number(46), "tran 3D truc tiep : OFFSET long 3D: tong 46")
        XCTAssertEqual(cse(e, "=OFFSET(S1:S3!A1#,1,0):OFFSET(OFFSET(S1:S3!A1#,1,0),1,0)", "G1:H10"),
                       [.number(2), .empty, .number(3), .empty, .empty, .empty, .empty, .empty,
                        .number(20), .empty, .empty, .empty, .empty, .empty,
                        .number(3), .number(4), .empty, .empty, .empty, .empty],
                       "OFFSET 3D : OFFSET long 3D qua CSE: dung luoi xep chong 10x2")
        // Lỗi lan nguyên vẹn qua `:` có đầu mút OFFSET lồng nhau.
        let e2 = spillEngine()
        e2.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(S1:S3!A1#,1,0),1,0):OFFSET(S1:S3!A1#,2,0))"), .error("#SPILL!"), "neo bi chan qua OFFSET long 3D :")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(S3:S1!A1#,1,0),1,0):OFFSET(S1:S3!A1#,2,0))"), .error("#REF!"), "OFFSET long 3D : dao thu tu sheet")
    }

    /// Đổi công thức neo trên sheet giữa → OFFSET lồng nhau tính lại theo.
    func testOffsetNestedOnThreeDSpillDependency() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(S1:S3!A1#,1,0),0,0))"), .number(32), "truoc khi doi neo giua")
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(122), "sau khi doi neo giua: 2+3+110+3+4")
        // Vòng qua neo sheet giữa → #REF! (qua CHOOSE, như lát 140).
        let e2 = spillEngine()
        e2.setFormula("=KQ!Z99+1", sheet: "S2", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(S1:S3!A1#,1,0),0,0))"), .error("#REF!"), "vong qua neo giua qua OFFSET long 3D")
    }

    // MARK: - M7 lát 145: INDEX trên tràn 3D làm đầu mút `:`

    /// INDEX trên tràn 3D làm đầu mút `:` — chọn trong lưới từng sheet như
    /// `rangeEndpoint` (lát 119) trên một sheet: đệ quy vào đầu trong
    /// (INDEX lồng nhau, INDEX trên OFFSET 3D), rồi `indexInRef` trên từng
    /// sheet. Hàng/cột 0 trả cả cột/hàng; một chỉ số trên lưới 2 chiều trả
    /// cả hàng. Chỉ số là theo từng sheet, KHÔNG phải chỉ số xếp chồng như
    /// INDEX lấy giá trị (lát 134: `INDEX(S1:S3!A1#,4,1)` = 10 là hàng 4
    /// của lưới xếp chồng 7×2) — đầu mút chọn ô (r,c) trong lưới riêng của
    /// mỗi sheet. Trước lát này INDEX chỉ trả giá trị nên `:` cho #VALUE!.
    func testIndexOnThreeDSpillAsRangeEndpoint() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(INDEX(S1:S3!A1#,1,1):INDEX(S1:S3!A1#,2,1))"), .number(37), "INDEX 3D : INDEX 3D: 3+30+4")
        XCTAssertEqual(calc(e, "=SUM(INDEX(S1:S3!A1#,2,1):INDEX(S1:S3!A1#,2,1))"), .number(25), "INDEX 3D mot o: 2+20+3")
        XCTAssertEqual(calc(e, "=SUM(INDEX(S1:S3!A1#,2,1):INDEX(S1:S3!A1#,1,1))"), .number(37), "INDEX 3D dao dau mut: hop bao chuan hoa")
        XCTAssertEqual(calc(e, "=SUM(INDEX(S1:S3!A1#,0,1):INDEX(S1:S3!A1#,1,1))"), .number(40), "INDEX 3D hang 0 = ca cot 1: 6+30+4")
        XCTAssertEqual(calc(e, "=SUM(INDEX(S1:S3!A1#,1,0):INDEX(S1:S3!A1#,1,1))"), .number(14), "INDEX 3D cot 0 = ca hang 1: 1+10+3")
        XCTAssertEqual(calc(e, "=SUM(INDEX(S1:S3!A1#,0,0):INDEX(S1:S3!A1#,1,1))"), .number(46), "INDEX 3D 0,0 = toan luoi: 6+30+10")
        XCTAssertEqual(calc(e, "=SUM(INDEX(S1:S3!A1#,2):INDEX(S1:S3!A1#,2))"), .number(29), "INDEX 3D mot chi so = ca hang 2: 2+20+7")
        XCTAssertEqual(calc(e, "=SUM(INDEX(INDEX(S1:S3!A1#,1,1),1,1):INDEX(S1:S3!A1#,2,1))"), .number(37), "INDEX long tren tran 3D")
        XCTAssertEqual(calc(e, "=SUM(INDEX(OFFSET(S1:S3!A1#,1,0),1,1):INDEX(OFFSET(S1:S3!A1#,1,0),2,1))"), .number(28), "INDEX tren OFFSET 3D: 5+20+3")
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1#:INDEX(S1:S3!A1#,2,1))"), .number(46), "tran 3D truc tiep : INDEX 3D: hop bao la ca tran")
        XCTAssertEqual(calc(e, "=ROWS(INDEX(S1:S3!A1#,1,1):INDEX(S1:S3!A1#,2,1))"), .number(6), "INDEX 3D : 6 hang xep chong")
        XCTAssertEqual(calc(e, "=COLUMNS(INDEX(S1:S3!A1#,1,1):INDEX(S1:S3!A1#,2,1))"), .number(1), "INDEX 3D : 1 cot")
        XCTAssertEqual(cse(e, "=INDEX(S1:S3!A1#,1,1):INDEX(S1:S3!A1#,2,1)", "G1:G6"),
                       [.number(1), .number(2), .number(10), .number(20), .number(1), .number(3)],
                       "INDEX 3D : INDEX 3D qua CSE: dung luoi xep chong 6x1")
    }

    /// Lỗi lan nguyên vẹn qua `:` có đầu mút INDEX trên tràn 3D.
    func testIndexOnThreeDSpillAsRangeEndpointErrors() {
        let e = spillEngine()
        // Vượt lưới một sheet → #REF! (S2 chỉ 2 hàng × 1 cột).
        XCTAssertEqual(calc(e, "=SUM(INDEX(S1:S3!A1#,1,1):INDEX(S1:S3!A1#,3,2))"), .error("#REF!"), "INDEX 3D vuot luoi S2")
        XCTAssertEqual(calc(e, "=SUM(INDEX(S1:S3!A1#,1,1):INDEX(S1:S3!A1#,8,1))"), .error("#REF!"), "INDEX 3D vuot 7 hang xep chong")
        // Chỉ số âm → #VALUE! như INDEX một sheet.
        XCTAssertEqual(calc(e, "=SUM(INDEX(S1:S3!A1#,-1,1):INDEX(S1:S3!A1#,2,1))"), .error("#VALUE!"), "INDEX 3D hang am")
        // Neo bị chặn trên một sheet → #SPILL! lan qua cả `:`.
        let e2 = spillEngine()
        e2.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(S1:S3!A1#,1,1):INDEX(S1:S3!A1#,2,1))"), .error("#SPILL!"), "neo bi chan qua INDEX 3D :")
        // Neo không tràn (hằng) → #VALUE! như chính toán tử `#`.
        let e3 = spillEngine()
        e3.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e3, "=SUM(INDEX(S1:S3!A1#,1,1):INDEX(S1:S3!A1#,2,1))"), .error("#VALUE!"), "neo khong tran qua INDEX 3D :")
    }

    /// Đổi công thức neo trên sheet giữa → INDEX làm đầu mút `:` tính lại theo.
    func testIndexOnThreeDSpillAsRangeEndpointDependency() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(INDEX(S1:S3!A1#,1,1):INDEX(S1:S3!A1#,2,1))"), .number(37), "truoc khi doi neo giua")
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(217), "sau khi doi neo giua: 3+210+4")
        // Vòng qua neo sheet giữa → #REF!.
        let e2 = spillEngine()
        e2.setFormula("=KQ!Z99+1", sheet: "S2", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(S1:S3!A1#,1,1):INDEX(S1:S3!A1#,2,1))"), .error("#REF!"), "vong qua neo giua qua INDEX 3D :")
    }

    // MARK: - M7 lát 146: IF với điều kiện vô hướng trả tràn 3D làm đầu mút `:`

    /// IF với điều kiện vô hướng trả tràn 3D làm đầu mút `:` — chọn nhánh
    /// theo điều kiện (như `ifScalarCond`, lát 117) rồi lấy đầu mút của
    /// nhánh đó (IF lồng nhau, IF trên OFFSET/INDEX/CHOOSE/tràn 3D trực
    /// tiếp). Trước lát này IF chỉ trả mảng xếp chồng (lát 134) nên `:` cho
    /// #VALUE! vì không thấy tham chiếu.
    func testIfOnThreeDSpillAsRangeEndpoint() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,S1:S3!A1#,0):IF(TRUE,S1:S3!A1#,0))"), .number(46), "IF TRUE : IF TRUE: ca tran 46")
        XCTAssertEqual(calc(e, "=SUM(IF(FALSE,0,S1:S3!A1#):IF(FALSE,0,S1:S3!A1#))"), .number(46), "IF FALSE lay nhanh else: ca tran 46")
        XCTAssertEqual(calc(e, "=SUM(IF(1,S1:S3!A1#,0):IF(2,S1:S3!A1#,0))"), .number(46), "IF dieu kien so khac 0 = TRUE")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,IF(FALSE,0,S1:S3!A1#),0):IF(TRUE,S1:S3!A1#,0))"), .number(46), "IF long nhau tren tran 3D")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OFFSET(S1:S3!A1#,1,0),0):IF(TRUE,OFFSET(S1:S3!A1#,1,0),0))"), .number(32), "IF tren OFFSET 3D: 2+3+20+3+4")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,INDEX(S1:S3!A1#,1,1),0):IF(TRUE,INDEX(S1:S3!A1#,2,1),0))"), .number(37), "IF tren INDEX 3D: 3+30+4")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,CHOOSE(1,S1:S3!A1#),0):IF(TRUE,S1:S3!A1#,0))"), .number(46), "IF tren CHOOSE 3D : tran truc tiep")
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1#:IF(TRUE,INDEX(S1:S3!A1#,2,1),0))"), .number(46), "tran truc tiep : IF tren INDEX 3D")
        XCTAssertEqual(calc(e, "=ROWS(IF(TRUE,S1:S3!A1#,0):IF(TRUE,S1:S3!A1#,0))"), .number(7), "IF 3D : 7 hang xep chong")
        XCTAssertEqual(calc(e, "=COLUMNS(IF(TRUE,S1:S3!A1#,0):IF(TRUE,S1:S3!A1#,0))"), .number(2), "IF 3D : 2 cot")
        XCTAssertEqual(cse(e, "=IF(TRUE,S1:S3!A1#,0):IF(TRUE,S1:S3!A1#,0)", "G1:H7"),
                       [.number(1), .empty, .number(2), .empty, .number(3), .empty,
                        .number(10), .empty, .number(20), .empty,
                        .number(1), .number(2), .number(3), .number(4)],
                       "IF 3D : IF 3D qua CSE: dung luoi xep chong 7x2")
    }

    /// Lỗi lan nguyên vẹn qua `:` có đầu mút IF trên tràn 3D.
    func testIfOnThreeDSpillAsRangeEndpointErrors() {
        let e = spillEngine()
        // IF không có nhánh else + điều kiện FALSE → FALSE vô hướng, không phải tham chiếu.
        XCTAssertEqual(calc(e, "=SUM(IF(FALSE,S1:S3!A1#):IF(TRUE,S1:S3!A1#,0))"), .error("#VALUE!"), "IF FALSE khong else : tran 3D")
        // Điều kiện lỗi lan nguyên vẹn.
        XCTAssertEqual(calc(e, "=SUM(IF(1/0,S1:S3!A1#,0):IF(TRUE,S1:S3!A1#,0))"), .error("#DIV/0!"), "IF dieu kien #DIV/0!")
        // Điều kiện không ép được bool → #VALUE!.
        XCTAssertEqual(calc(e, "=SUM(IF(\"x\",S1:S3!A1#,0):IF(TRUE,S1:S3!A1#,0))"), .error("#VALUE!"), "IF dieu kien chuoi khong phai TRUE/FALSE")
        // Điều kiện là vùng nhiều ô → IF mảng, không phải tham chiếu → #VALUE!.
        let eArr = spillEngine()
        eArr.setValue(.bool(true), sheet: "KQ", at: "A1")
        eArr.setValue(.bool(false), sheet: "KQ", at: "A2")
        XCTAssertEqual(calc(eArr, "=SUM(IF(KQ!A1:A2,S1:S3!A1#,0):IF(TRUE,S1:S3!A1#,0))"), .error("#VALUE!"), "IF dieu kien vung nhieu o")
        // Neo bị chặn trên một sheet → #SPILL! lan qua cả `:`.
        let e2 = spillEngine()
        e2.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e2, "=SUM(IF(TRUE,S1:S3!A1#,0):IF(TRUE,S1:S3!A1#,0))"), .error("#SPILL!"), "neo bi chan qua IF 3D :")
        // Neo không tràn (hằng) → #VALUE! như chính toán tử `#`.
        let e3 = spillEngine()
        e3.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e3, "=SUM(IF(TRUE,S1:S3!A1#,0):IF(TRUE,S1:S3!A1#,0))"), .error("#VALUE!"), "neo khong tran qua IF 3D :")
    }

    /// Đổi công thức neo trên sheet giữa → IF làm đầu mút `:` tính lại theo.
    func testIfOnThreeDSpillAsRangeEndpointDependency() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,S1:S3!A1#,0):IF(TRUE,S1:S3!A1#,0))"), .number(46), "truoc khi doi neo giua")
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(226), "sau khi doi neo giua: 46-30+210")
        // Vòng qua neo sheet giữa → #REF!.
        let e2 = spillEngine()
        e2.setFormula("=KQ!Z99+1", sheet: "S2", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(IF(TRUE,S1:S3!A1#,0):IF(TRUE,S1:S3!A1#,0))"), .error("#REF!"), "vong qua neo giua qua IF 3D :")
    }

    // MARK: - M7 lát 147: IFS với điều kiện vô hướng trả tràn 3D làm đầu mút `:`

    /// IFS với điều kiện vô hướng trả tràn 3D làm đầu mút `:` — quét từng
    /// cặp (điều kiện, giá trị) theo thứ tự (như `ifs`), lấy cặp đầu tiên
    /// có điều kiện TRUE rồi lấy đầu mút của giá trị đó (IFS lồng nhau,
    /// IFS trên OFFSET/INDEX/CHOOSE/IF/tràn 3D trực tiếp). Trước lát này
    /// IFS chỉ trả vô hướng (góc trên-trái của lưới xếp chồng) nên `:` cho
    /// #VALUE! vì không thấy tham chiếu.
    func testIfsOnThreeDSpillAsRangeEndpoint() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,S1:S3!A1#,TRUE,0):IFS(TRUE,S1:S3!A1#,TRUE,0))"), .number(46), "IFS TRUE : IFS TRUE: ca tran 46")
        XCTAssertEqual(calc(e, "=SUM(IFS(FALSE,0,TRUE,S1:S3!A1#):IFS(FALSE,0,TRUE,S1:S3!A1#))"), .number(46), "IFS lay cap thu hai: ca tran 46")
        XCTAssertEqual(calc(e, "=SUM(IFS(1,S1:S3!A1#,TRUE,0):IFS(2,S1:S3!A1#,TRUE,0))"), .number(46), "IFS dieu kien so khac 0 = TRUE")
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,IFS(FALSE,0,TRUE,S1:S3!A1#),TRUE,0):IFS(TRUE,S1:S3!A1#,TRUE,0))"), .number(46), "IFS long nhau tren tran 3D")
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,OFFSET(S1:S3!A1#,1,0),TRUE,0):IFS(TRUE,OFFSET(S1:S3!A1#,1,0),TRUE,0))"), .number(32), "IFS tren OFFSET 3D: 2+3+20+3+4")
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,INDEX(S1:S3!A1#,1,1),TRUE,0):IFS(TRUE,INDEX(S1:S3!A1#,2,1),TRUE,0))"), .number(37), "IFS tren INDEX 3D: 3+30+4")
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,CHOOSE(1,S1:S3!A1#),TRUE,0):IFS(TRUE,S1:S3!A1#,TRUE,0))"), .number(46), "IFS tren CHOOSE 3D : tran truc tiep")
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,IF(TRUE,S1:S3!A1#,0),TRUE,0):IFS(TRUE,S1:S3!A1#,TRUE,0))"), .number(46), "IFS tren IF 3D : tran truc tiep")
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1#:IFS(TRUE,INDEX(S1:S3!A1#,2,1),TRUE,0))"), .number(46), "tran truc tiep : IFS tren INDEX 3D")
        XCTAssertEqual(calc(e, "=ROWS(IFS(TRUE,S1:S3!A1#,TRUE,0):IFS(TRUE,S1:S3!A1#,TRUE,0))"), .number(7), "IFS 3D : 7 hang xep chong")
        XCTAssertEqual(calc(e, "=COLUMNS(IFS(TRUE,S1:S3!A1#,TRUE,0):IFS(TRUE,S1:S3!A1#,TRUE,0))"), .number(2), "IFS 3D : 2 cot")
        XCTAssertEqual(cse(e, "=IFS(TRUE,S1:S3!A1#,TRUE,0):IFS(TRUE,S1:S3!A1#,TRUE,0)", "G1:H7"),
                       [.number(1), .empty, .number(2), .empty, .number(3), .empty,
                        .number(10), .empty, .number(20), .empty,
                        .number(1), .number(2), .number(3), .number(4)],
                       "IFS 3D : IFS 3D qua CSE: dung luoi xep chong 7x2")
    }

    /// Lỗi lan nguyên vẹn qua `:` có đầu mút IFS trên tràn 3D.
    func testIfsOnThreeDSpillAsRangeEndpointErrors() {
        let e = spillEngine()
        // Không có điều kiện nào TRUE → IFS trả #N/A, lan qua `:`.
        XCTAssertEqual(calc(e, "=SUM(IFS(FALSE,0,FALSE,S1:S3!A1#):IFS(TRUE,S1:S3!A1#,TRUE,0))"), .error("#N/A"), "IFS khong dieu kien nao TRUE : tran 3D")
        // Số đối số lẻ → IFS tự trả #VALUE!.
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,S1:S3!A1#,TRUE):IFS(TRUE,S1:S3!A1#,TRUE,0))"), .error("#VALUE!"), "IFS le doi so : tran 3D")
        // Điều kiện lỗi lan nguyên vẹn.
        XCTAssertEqual(calc(e, "=SUM(IFS(1/0,S1:S3!A1#,TRUE,0):IFS(TRUE,S1:S3!A1#,TRUE,0))"), .error("#DIV/0!"), "IFS dieu kien #DIV/0!")
        // Điều kiện không ép được bool → #VALUE!.
        XCTAssertEqual(calc(e, "=SUM(IFS(\"x\",S1:S3!A1#,TRUE,0):IFS(TRUE,S1:S3!A1#,TRUE,0))"), .error("#VALUE!"), "IFS dieu kien chuoi khong phai TRUE/FALSE")
        // Điều kiện là vùng nhiều ô → IFS mảng, không phải tham chiếu → #VALUE!.
        let eArr = spillEngine()
        eArr.setValue(.bool(true), sheet: "KQ", at: "A1")
        eArr.setValue(.bool(false), sheet: "KQ", at: "A2")
        XCTAssertEqual(calc(eArr, "=SUM(IFS(KQ!A1:A2,S1:S3!A1#,TRUE,0):IFS(TRUE,S1:S3!A1#,TRUE,0))"), .error("#VALUE!"), "IFS dieu kien vung nhieu o")
        // Neo bị chặn trên một sheet → #SPILL! lan qua cả `:`.
        let e2 = spillEngine()
        e2.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e2, "=SUM(IFS(TRUE,S1:S3!A1#,TRUE,0):IFS(TRUE,S1:S3!A1#,TRUE,0))"), .error("#SPILL!"), "neo bi chan qua IFS 3D :")
        // Neo không tràn (hằng) → #VALUE! như chính toán tử `#`.
        let e3 = spillEngine()
        e3.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e3, "=SUM(IFS(TRUE,S1:S3!A1#,TRUE,0):IFS(TRUE,S1:S3!A1#,TRUE,0))"), .error("#VALUE!"), "neo khong tran qua IFS 3D :")
    }

    /// Đổi công thức neo trên sheet giữa → IFS làm đầu mút `:` tính lại theo.
    func testIfsOnThreeDSpillAsRangeEndpointDependency() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,S1:S3!A1#,TRUE,0):IFS(TRUE,S1:S3!A1#,TRUE,0))"), .number(46), "truoc khi doi neo giua")
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(226), "sau khi doi neo giua: 46-30+210")
        // Vòng qua neo sheet giữa → #REF!.
        let e2 = spillEngine()
        e2.setFormula("=KQ!Z99+1", sheet: "S2", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(IFS(TRUE,S1:S3!A1#,TRUE,0):IFS(TRUE,S1:S3!A1#,TRUE,0))"), .error("#REF!"), "vong qua neo giua qua IFS 3D :")
    }

    // MARK: - M7 lát 148: SWITCH với biểu thức vô hướng trả tràn 3D làm đầu mút `:`

    /// SWITCH với biểu thức vô hướng trả tràn 3D làm đầu mút `:` — quét
    /// từng cặp (giá trị, kết quả) theo thứ tự (như `switchFn`), lấy kết
    /// quả ở cặp đầu tiên khớp khóa (cùng giá trị + cùng loại) rồi lấy đầu
    /// mút của kết quả đó; không cặp nào khớp thì lấy đối số mặc định
    /// (khi số đối số lẻ), SWITCH lồng nhau / trên OFFSET/INDEX/CHOOSE/
    /// IF/IFS/tràn 3D trực tiếp giữ tràn 3D. Trước lát này SWITCH chỉ trả
    /// vô hướng (góc trên-trái của lưới xếp chồng) nên `:` cho #VALUE!
    /// vì không thấy tham chiếu.
    func testSwitchOnThreeDSpillAsRangeEndpoint() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1,S1:S3!A1#,2,0):SWITCH(1,1,S1:S3!A1#,2,0))"), .number(46), "SWITCH khop cap dau: ca tran 46")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(2,1,0,2,S1:S3!A1#):SWITCH(1,1,S1:S3!A1#,2,0))"), .number(46), "SWITCH khop cap thu hai: ca tran 46")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(\"a\",\"a\",S1:S3!A1#,\"b\",0):SWITCH(1,1,S1:S3!A1#,2,0))"), .number(46), "SWITCH khoa chuoi")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(TRUE,TRUE,S1:S3!A1#,FALSE,0):SWITCH(1,1,S1:S3!A1#,2,0))"), .number(46), "SWITCH khoa bool")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(9,1,0,2,0,S1:S3!A1#):SWITCH(1,1,S1:S3!A1#,2,0))"), .number(46), "SWITCH khong khop -> mac dinh tran 3D")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1,SWITCH(2,1,0,2,S1:S3!A1#),2,0):SWITCH(1,1,S1:S3!A1#,2,0))"), .number(46), "SWITCH long nhau tren tran 3D")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1,OFFSET(S1:S3!A1#,1,0),2,0):SWITCH(1,1,OFFSET(S1:S3!A1#,1,0),2,0))"), .number(32), "SWITCH tren OFFSET 3D: 2+3+20+3+4")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1,OFFSET(S1:S3!A1#,1,0),2,0):SWITCH(1,1,S1:S3!A1#,2,0))"), .number(46), "SWITCH tren OFFSET 3D : tran day du: hop bao 46")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1,INDEX(S1:S3!A1#,1,1),2,0):SWITCH(1,1,INDEX(S1:S3!A1#,2,1),2,0))"), .number(37), "SWITCH tren INDEX 3D: 3+30+4")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1,CHOOSE(1,S1:S3!A1#),2,0):SWITCH(1,1,S1:S3!A1#,2,0))"), .number(46), "SWITCH tren CHOOSE 3D : tran truc tiep")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1,IF(TRUE,S1:S3!A1#,0),2,0):SWITCH(1,1,S1:S3!A1#,2,0))"), .number(46), "SWITCH tren IF 3D : tran truc tiep")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1,IFS(TRUE,S1:S3!A1#,TRUE,0),2,0):SWITCH(1,1,S1:S3!A1#,2,0))"), .number(46), "SWITCH tren IFS 3D : tran truc tiep")
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1#:SWITCH(1,1,INDEX(S1:S3!A1#,2,1),2,0))"), .number(46), "tran truc tiep : SWITCH tren INDEX 3D")
        XCTAssertEqual(calc(e, "=ROWS(SWITCH(1,1,S1:S3!A1#,2,0):SWITCH(1,1,S1:S3!A1#,2,0))"), .number(7), "SWITCH 3D : 7 hang xep chong")
        XCTAssertEqual(calc(e, "=COLUMNS(SWITCH(1,1,S1:S3!A1#,2,0):SWITCH(1,1,S1:S3!A1#,2,0))"), .number(2), "SWITCH 3D : 2 cot")
        XCTAssertEqual(cse(e, "=SWITCH(1,1,S1:S3!A1#,2,0):SWITCH(1,1,S1:S3!A1#,2,0)", "G1:H7"),
                       [.number(1), .empty, .number(2), .empty, .number(3), .empty,
                        .number(10), .empty, .number(20), .empty,
                        .number(1), .number(2), .number(3), .number(4)],
                       "SWITCH 3D : SWITCH 3D qua CSE: dung luoi xep chong 7x2")
        // Khác loại không khớp (số 1 vs chuỗi "1") → không có mặc định → #N/A.
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,\"1\",S1:S3!A1#,2,0):SWITCH(1,1,S1:S3!A1#,2,0))"), .error("#N/A"), "SWITCH khoa so vs ung vien chuoi: khong khop")
    }

    /// Lỗi lan nguyên vẹn qua `:` có đầu mút SWITCH trên tràn 3D.
    func testSwitchOnThreeDSpillAsRangeEndpointErrors() {
        let e = spillEngine()
        // Không cặp nào khớp, không có mặc định → SWITCH trả #N/A, lan qua `:`.
        XCTAssertEqual(calc(e, "=SUM(SWITCH(9,1,0,2,0):SWITCH(1,1,S1:S3!A1#,2,0))"), .error("#N/A"), "SWITCH khong khop, khong mac dinh : tran 3D")
        // Ít hơn 3 đối số → SWITCH tự trả #VALUE!.
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1):SWITCH(1,1,S1:S3!A1#,2,0))"), .error("#VALUE!"), "SWITCH 2 doi so : tran 3D")
        // Khóa lỗi lan nguyên vẹn.
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1/0,1,S1:S3!A1#,2,0):SWITCH(1,1,S1:S3!A1#,2,0))"), .error("#DIV/0!"), "SWITCH khoa #DIV/0!")
        // Ứng viên lỗi ở cặp được quét trước khi khớp lan nguyên vẹn.
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1/0,S1:S3!A1#,2,0):SWITCH(1,1,S1:S3!A1#,2,0))"), .error("#DIV/0!"), "SWITCH ung vien #DIV/0! truoc khop")
        // Lỗi ở cặp sau cặp đã khớp không lan (lười như Excel).
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1,S1:S3!A1#,2,1/0):SWITCH(1,1,S1:S3!A1#,2,0))"), .number(46), "SWITCH loi cap sau khop khong lan")
        // Khóa là vùng nhiều ô → SWITCH mảng, không phải tham chiếu → #VALUE!.
        let eArr = spillEngine()
        eArr.setValue(.bool(true), sheet: "KQ", at: "A1")
        eArr.setValue(.bool(false), sheet: "KQ", at: "A2")
        XCTAssertEqual(calc(eArr, "=SUM(SWITCH(KQ!A1:A2,TRUE,S1:S3!A1#,FALSE,0):SWITCH(1,1,S1:S3!A1#,2,0))"), .error("#VALUE!"), "SWITCH khoa vung nhieu o")
        // Neo bị chặn trên một sheet → #SPILL! lan qua cả `:`.
        let e2 = spillEngine()
        e2.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e2, "=SUM(SWITCH(1,1,S1:S3!A1#,2,0):SWITCH(1,1,S1:S3!A1#,2,0))"), .error("#SPILL!"), "neo bi chan qua SWITCH 3D :")
        // Neo không tràn (hằng) → #VALUE! như chính toán tử `#`.
        let e3 = spillEngine()
        e3.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e3, "=SUM(SWITCH(1,1,S1:S3!A1#,2,0):SWITCH(1,1,S1:S3!A1#,2,0))"), .error("#VALUE!"), "neo khong tran qua SWITCH 3D :")
    }

    /// Đổi công thức neo trên sheet giữa → SWITCH làm đầu mút `:` tính lại theo.
    func testSwitchOnThreeDSpillAsRangeEndpointDependency() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1,S1:S3!A1#,2,0):SWITCH(1,1,S1:S3!A1#,2,0))"), .number(46), "truoc khi doi neo giua")
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(226), "sau khi doi neo giua: 46-30+210")
        // Vòng qua neo sheet giữa → #REF!.
        let e2 = spillEngine()
        e2.setFormula("=KQ!Z99+1", sheet: "S2", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(SWITCH(1,1,S1:S3!A1#,2,0):SWITCH(1,1,S1:S3!A1#,2,0))"), .error("#REF!"), "vong qua neo giua qua SWITCH 3D :")
    }

    // MARK: - M7 lát 149: CHOOSE với chỉ số vô hướng trả tràn 3D làm đầu mút `:`

    /// CHOOSE với chỉ số vô hướng trả tràn 3D làm đầu mút `:` — chọn nhánh
    /// theo chỉ số (cắt về nguyên hướng 0 như `choose`), rồi lấy đầu mút
    /// của nhánh đó; CHOOSE lồng nhau / trên OFFSET/INDEX/IF/IFS/SWITCH/
    /// tràn 3D trực tiếp giữ tràn 3D. Trước lát này CHOOSE chỉ trả vô
    /// hướng (góc trên-trái của lưới xếp chồng) nên `:` cho #VALUE! vì
    /// không thấy tham chiếu.
    func testChooseOnThreeDSpillAsRangeEndpoint() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,S1:S3!A1#,0):CHOOSE(1,S1:S3!A1#,0))"), .number(46), "CHOOSE nhanh 1: ca tran 46")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(2,0,S1:S3!A1#):CHOOSE(1,S1:S3!A1#,0))"), .number(46), "CHOOSE nhanh 2: ca tran 46")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1.9,S1:S3!A1#,0):CHOOSE(1,S1:S3!A1#,0))"), .number(46), "CHOOSE 1.9 cat ve 1: ca tran 46")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(TRUE,S1:S3!A1#,0):CHOOSE(1,S1:S3!A1#,0))"), .number(46), "CHOOSE TRUE = 1: ca tran 46")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(2,0,CHOOSE(1,S1:S3!A1#,0)):CHOOSE(1,S1:S3!A1#,0))"), .number(46), "CHOOSE long nhau tren tran 3D")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,OFFSET(S1:S3!A1#,1,0),0):CHOOSE(1,OFFSET(S1:S3!A1#,1,0),0))"), .number(32), "CHOOSE tren OFFSET 3D: 2+3+20+3+4")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,OFFSET(S1:S3!A1#,1,0),0):CHOOSE(1,S1:S3!A1#,0))"), .number(46), "CHOOSE tren OFFSET 3D : tran day du: hop bao 46")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,INDEX(S1:S3!A1#,1,1),0):CHOOSE(1,INDEX(S1:S3!A1#,2,1),0))"), .number(37), "CHOOSE tren INDEX 3D: 3+30+4")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,IF(TRUE,S1:S3!A1#,0),0):CHOOSE(1,S1:S3!A1#,0))"), .number(46), "CHOOSE tren IF 3D : tran truc tiep")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,IFS(TRUE,S1:S3!A1#,TRUE,0),0):CHOOSE(1,S1:S3!A1#,0))"), .number(46), "CHOOSE tren IFS 3D : tran truc tiep")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,SWITCH(1,1,S1:S3!A1#,2,0),0):CHOOSE(1,S1:S3!A1#,0))"), .number(46), "CHOOSE tren SWITCH 3D : tran truc tiep")
        XCTAssertEqual(calc(e, "=SUM(S1:S3!A1#:CHOOSE(1,INDEX(S1:S3!A1#,2,1),0))"), .number(46), "tran truc tiep : CHOOSE tren INDEX 3D")
        XCTAssertEqual(calc(e, "=ROWS(CHOOSE(1,S1:S3!A1#,0):CHOOSE(1,S1:S3!A1#,0))"), .number(7), "CHOOSE 3D : 7 hang xep chong")
        XCTAssertEqual(calc(e, "=COLUMNS(CHOOSE(1,S1:S3!A1#,0):CHOOSE(1,S1:S3!A1#,0))"), .number(2), "CHOOSE 3D : 2 cot")
        XCTAssertEqual(cse(e, "=CHOOSE(1,S1:S3!A1#,0):CHOOSE(1,S1:S3!A1#,0)", "G1:H7"),
                       [.number(1), .empty, .number(2), .empty, .number(3), .empty,
                        .number(10), .empty, .number(20), .empty,
                        .number(1), .number(2), .number(3), .number(4)],
                       "CHOOSE 3D : CHOOSE 3D qua CSE: dung luoi xep chong 7x2")
    }

    /// Lỗi lan nguyên vẹn qua `:` có đầu mút CHOOSE trên tràn 3D.
    func testChooseOnThreeDSpillAsRangeEndpointErrors() {
        let e = spillEngine()
        // Chỉ số 0 → CHOOSE tự trả #VALUE!.
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(0,S1:S3!A1#,0):CHOOSE(1,S1:S3!A1#,0))"), .error("#VALUE!"), "CHOOSE chi so 0 : tran 3D")
        // Chỉ số vượt số nhánh → #VALUE!.
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(3,S1:S3!A1#,0):CHOOSE(1,S1:S3!A1#,0))"), .error("#VALUE!"), "CHOOSE chi so 3 chi co 2 nhanh : tran 3D")
        // Chỉ có 1 đối số → CHOOSE tự trả #VALUE!.
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1):CHOOSE(1,S1:S3!A1#,0))"), .error("#VALUE!"), "CHOOSE 1 doi so : tran 3D")
        // Chỉ số lỗi lan nguyên vẹn.
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1/0,S1:S3!A1#,0):CHOOSE(1,S1:S3!A1#,0))"), .error("#DIV/0!"), "CHOOSE chi so #DIV/0!")
        // Chỉ số không phải số → #VALUE!.
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(\"a\",S1:S3!A1#,0):CHOOSE(1,S1:S3!A1#,0))"), .error("#VALUE!"), "CHOOSE chi so chuoi")
        // Chỉ số là vùng nhiều ô → CHOOSE mảng, không phải tham chiếu → #VALUE!.
        let eArr = spillEngine()
        eArr.setValue(.number(1), sheet: "KQ", at: "A1")
        eArr.setValue(.number(2), sheet: "KQ", at: "A2")
        XCTAssertEqual(calc(eArr, "=SUM(CHOOSE(KQ!A1:A2,S1:S3!A1#,0):CHOOSE(1,S1:S3!A1#,0))"), .error("#VALUE!"), "CHOOSE chi so vung nhieu o")
        // Neo bị chặn trên một sheet → #SPILL! lan qua cả `:`.
        let e2 = spillEngine()
        e2.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e2, "=SUM(CHOOSE(1,S1:S3!A1#,0):CHOOSE(1,S1:S3!A1#,0))"), .error("#SPILL!"), "neo bi chan qua CHOOSE 3D :")
        // Neo không tràn (hằng) → #VALUE! như chính toán tử `#`.
        let e3 = spillEngine()
        e3.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e3, "=SUM(CHOOSE(1,S1:S3!A1#,0):CHOOSE(1,S1:S3!A1#,0))"), .error("#VALUE!"), "neo khong tran qua CHOOSE 3D :")
    }

    /// Đổi công thức neo trên sheet giữa → CHOOSE làm đầu mút `:` tính lại theo.
    func testChooseOnThreeDSpillAsRangeEndpointDependency() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,S1:S3!A1#,0):CHOOSE(1,S1:S3!A1#,0))"), .number(46), "truoc khi doi neo giua")
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(226), "sau khi doi neo giua: 46-30+210")
        // Vòng qua neo sheet giữa → #REF!.
        let e2 = spillEngine()
        e2.setFormula("=KQ!Z99+1", sheet: "S2", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(CHOOSE(1,S1:S3!A1#,0):CHOOSE(1,S1:S3!A1#,0))"), .error("#REF!"), "vong qua neo giua qua CHOOSE 3D :")
    }

    // MARK: - M7 lát 150: LET/LAMBDA ràng buộc tràn 3D làm đầu mút `:`

    /// Biến LET / tham số LAMBDA giữ tràn 3D (`S1:S3!A1#`) làm đầu mút
    /// `:` — neo đã ghi trong `spillAnchors3D` khi gán LET / truyền tham
    /// số LAMBDA (lát 150); biến chỉ giữ một trong hai neo (một sheet /
    /// 3D), gán lại xóa neo cũ.
    /// Tên biến dùng `spill` / `val3d`: tên 1–3 chữ cái như `x`, `v` bị
    /// parser đọc thành cột nguyên (`x:x` = cột X:X, `v:v` = cột V:V) nên
    /// không dùng làm đầu mút `:` được.
    func testLetLambdaOnThreeDSpillAsRangeEndpoint() throws {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=LET(spill,S1:S3!A1#,SUM(spill:spill))"), .number(46), "LET spill = tran 3D: spill:spill tong 46")
        XCTAssertEqual(calc(e, "=LET(spill,S1:S3!A1#,SUM(spill:OFFSET(spill,0,0)))"), .number(46), "LET spill : OFFSET(spill,0,0)")
        XCTAssertEqual(calc(e, "=LET(spill,S1:S3!A1#,SUM(OFFSET(spill,0,0):spill))"), .number(46), "LET OFFSET(spill,0,0) : spill")
        XCTAssertEqual(calc(e, "=LET(spill,S1:S3!A1#,SUM(OFFSET(spill,1,0):OFFSET(spill,1,0)))"), .number(32), "LET OFFSET(spill,1,0) dich 1 hang: 2+3+20+3+4")
        XCTAssertEqual(calc(e, "=LET(spill,S1:S3!A1#,SUM(spill:OFFSET(spill,1,0)))"), .number(46), "LET spill : OFFSET(spill,1,0): hop bao 46")
        XCTAssertEqual(calc(e, "=LET(spill,S1:S3!A1#,SUM(OFFSET(spill,1,0):spill))"), .number(46), "LET OFFSET(spill,1,0) : spill: hop bao 46")
        XCTAssertEqual(calc(e, "=LET(spill,S1:S3!A1#,ROWS(spill:spill))"), .number(7), "LET spill:spill 7 hang xep chong")
        XCTAssertEqual(calc(e, "=LET(spill,S1:S3!A1#,COLUMNS(spill:spill))"), .number(2), "LET spill:spill 2 cot")
        XCTAssertEqual(cse(e, "=LET(spill,S1:S3!A1#,spill:spill)", "G1:H7"),
                       [.number(1), .empty, .number(2), .empty, .number(3), .empty,
                        .number(10), .empty, .number(20), .empty,
                        .number(1), .number(2), .number(3), .number(4)],
                       "LET spill:spill qua CSE: dung luoi xep chong 7x2")
        // LET lồng nhau — biến sau giữ tràn của biến trước.
        XCTAssertEqual(calc(e, "=LET(spill,S1:S3!A1#,LET(inner,spill,SUM(inner:inner)))"), .number(46), "LET long nhau: inner giu tran cua spill")
        // LET qua INDIRECT / CHOOSE / dạng nháy.
        XCTAssertEqual(calc(e, "=LET(spill,INDIRECT(\"S1:S3!A1#\"),SUM(spill:spill))"), .number(46), "LET spill = INDIRECT tran 3D")
        XCTAssertEqual(calc(e, "=LET(spill,CHOOSE(1,S1:S3!A1#,0),SUM(spill:spill))"), .number(46), "LET spill = CHOOSE tran 3D")
        XCTAssertEqual(calc(e, "=LET(spill,'S1:S3'!A1#,SUM(spill:spill))"), .number(46), "LET spill = dang nhay 'S1:S3'!A1#")
        // OFFSET lồng nhau trên biến LET.
        XCTAssertEqual(calc(e, "=LET(spill,S1:S3!A1#,SUM(OFFSET(OFFSET(spill,1,0),0,0):OFFSET(spill,1,0)))"), .number(32), "LET OFFSET long nhau tren bien")
        // LAMBDA trực tiếp, qua LET, qua tên định nghĩa, qua biến LET.
        XCTAssertEqual(calc(e, "=LAMBDA(val3d,SUM(val3d:val3d))(S1:S3!A1#)"), .number(46), "LAMBDA truc tiep: tham so val3d giu tran 3D")
        XCTAssertEqual(calc(e, "=LAMBDA(val3d,SUM(OFFSET(val3d,1,0):OFFSET(val3d,1,0)))(S1:S3!A1#)"), .number(32), "LAMBDA OFFSET tren tham so")
        XCTAssertEqual(calc(e, "=LET(f,LAMBDA(val3d,SUM(val3d:val3d)),f(S1:S3!A1#))"), .number(46), "LET f = LAMBDA: goi f(tran 3D)")
        XCTAssertEqual(calc(e, "=LET(f,LAMBDA(val3d,SUM(val3d:val3d)),LET(spill,S1:S3!A1#,f(spill)))"), .number(46), "tham so LAMBDA nhan bien LET giu tran 3D")
        // LAMBDA đóng kín (closure) trên biến LET ngoài.
        XCTAssertEqual(calc(e, "=LET(spill,S1:S3!A1#,LAMBDA(dummy,SUM(spill:spill))(1))"), .number(46), "LAMBDA dong kin bien LET giu tran 3D")
        let e2 = spillEngine()
        e2.defineNameExpression("F3D", expr: try FormulaParser.parse("LAMBDA(val3d,SUM(val3d:val3d))"))
        XCTAssertEqual(calc(e2, "=F3D(S1:S3!A1#)"), .number(46), "ten dinh nghia = LAMBDA: F3D(tran 3D)")
        // Tên làm neo khác ô trên từng sheet — đầu mút `:` gộp được neo
        // riêng từng sheet (khác OFFSET qua `threeDSpillRef`, lát 139).
        let e3 = spillEngine()
        e3.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "B1")
        e3.defineNameExpression("Tong", localSheet: "S1", expr: try FormulaParser.parse("=A1#"))
        e3.defineNameExpression("Tong", localSheet: "S2", expr: try FormulaParser.parse("=B1#"))
        e3.defineNameExpression("Tong", localSheet: "S3", expr: try FormulaParser.parse("=A1#"))
        XCTAssertEqual(calc(e3, "=LET(spill,S1:S3!Tong#,SUM(spill:spill))"), .number(226), "LET spill = S1:S3!Tong# neo khac o: 6+210+10")
    }

    /// Lỗi lan nguyên vẹn qua `:` có đầu mút là biến LET/LAMBDA giữ tràn 3D.
    func testLetLambdaOnThreeDSpillAsRangeEndpointErrors() {
        // Neo bị chặn trên một sheet → #SPILL! lan qua cả `:`.
        let e = spillEngine()
        e.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e, "=LET(spill,S1:S3!A1#,SUM(spill:spill))"), .error("#SPILL!"), "neo bi chan qua LET 3D :")
        XCTAssertEqual(calc(e, "=LAMBDA(val3d,SUM(val3d:val3d))(S1:S3!A1#)"), .error("#SPILL!"), "neo bi chan qua LAMBDA 3D :")
        // Neo không tràn (hằng) → #VALUE! như chính toán tử `#`.
        let e2 = spillEngine()
        e2.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e2, "=LET(spill,S1:S3!A1#,SUM(spill:spill))"), .error("#VALUE!"), "neo khong tran qua LET 3D :")
        // Biến giữ mảng không có neo ô → #VALUE! (toán tử `:` đòi tham chiếu).
        let e3 = spillEngine()
        XCTAssertEqual(calc(e3, "=LET(spill,SEQUENCE(3),SUM(spill:spill))"), .error("#VALUE!"), "LET spill = mang: spill:spill khong phai tham chieu")
        XCTAssertEqual(calc(e3, "=LET(spill,5,SUM(spill:spill))"), .error("#VALUE!"), "LET spill = vo huong: spill:spill khong phai tham chieu")
        XCTAssertEqual(calc(e3, "=LAMBDA(val3d,SUM(val3d:val3d))(SEQUENCE(3))"), .error("#VALUE!"), "LAMBDA tham so = mang: val3d:val3d khong phai tham chieu")
        // Gán lại xóa neo 3D cũ: biến giữ tràn 3D rồi gán lại bằng mảng → #VALUE!.
        XCTAssertEqual(calc(e3, "=LET(spill,S1:S3!A1#,LET(spill,SEQUENCE(3),SUM(spill:spill)))"), .error("#VALUE!"), "gan lai bang mang xoa neo 3D")
        // Gán lại bằng tràn một sheet → dùng neo một sheet, không dùng
        // nhầm neo 3D cũ: S1!A1# = SEQUENCE(3) → 1+2+3 = 6.
        XCTAssertEqual(calc(e3, "=LET(spill,S1:S3!A1#,LET(spill,S1!A1#,SUM(spill:spill)))"), .number(6), "gan lai bang tran 1 sheet: tong 6, khong dung neo 3D cu")
        // Tham số LAMBDA che biến LET cùng tên: tham số giữ mảng → #VALUE!.
        XCTAssertEqual(calc(e3, "=LET(spill,S1:S3!A1#,LAMBDA(spill,SUM(spill:spill))(SEQUENCE(3)))"), .error("#VALUE!"), "tham so LAMBDA che bien LET: mang → #VALUE!")
        // Biến không tồn tại → #NAME?.
        XCTAssertEqual(calc(e3, "=SUM(spill:spill)"), .error("#NAME?"), "bien khong ton tai: #NAME?")
    }

    /// Đổi công thức neo trên sheet giữa → LET giữ tràn 3D tính lại theo.
    func testLetLambdaOnThreeDSpillAsRangeEndpointDependency() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=LET(spill,S1:S3!A1#,SUM(spill:spill))"), .number(46), "truoc khi doi neo giua")
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(226), "sau khi doi neo giua: 46-30+210")
        // Vòng qua neo sheet giữa → #REF!.
        let e2 = spillEngine()
        e2.setFormula("=KQ!Z99+1", sheet: "S2", at: "A1")
        XCTAssertEqual(calc(e2, "=LET(spill,S1:S3!A1#,SUM(spill:spill))"), .error("#REF!"), "vong qua neo giua qua LET 3D :")
    }

    // MARK: - M7 lát 151: OFFSET trên tràn 3D khi tên neo khác ô trên từng sheet

    /// Tên Tong cục bộ, neo khác ô: S1 Tong = A1# (SEQUENCE(3) → 1,2,3),
    /// S2 Tong = B1# (SEQUENCE(2,1,100,10) → 100,110), S3 Tong = A1#
    /// (SEQUENCE(2,2) → 1,2;3,4). Lưới xếp chồng 7×2, tổng 226.
    /// Trước lát này OFFSET qua tên này → #VALUE! vì `threeDSpillRef`
    /// đòi một ô neo chung (lát 139); nay dịch neo riêng từng sheet.
    private func spillDifferentAnchorNameEngine() throws -> FormulaEngine {
        let e = spillEngine()
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "B1")
        e.defineNameExpression("Tong", localSheet: "S1", expr: try FormulaParser.parse("=A1#"))
        e.defineNameExpression("Tong", localSheet: "S2", expr: try FormulaParser.parse("=B1#"))
        e.defineNameExpression("Tong", localSheet: "S3", expr: try FormulaParser.parse("=A1#"))
        return e
    }

    func testOffsetOnThreeDSpillDifferentAnchors() throws {
        let e = try spillDifferentAnchorNameEngine()
        XCTAssertEqual(calc(e, "=OFFSET(S1:S3!Tong#,1,0)"), .number(2), "OFFSET 3D neo khac o vo huong: goc tren-trai = 2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!Tong#,0,0))"), .number(226), "OFFSET 3D neo khac o khong dich: tong 226")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!Tong#,1,0))"), .number(122), "OFFSET 3D neo khac o dich 1 hang: 5+110+7")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!Tong#,0,1))"), .number(6), "OFFSET 3D neo khac o dich 1 cot: chi S3 co cot 2: 2+4")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(S1:S3!Tong#,1,0))"), .number(7), "OFFSET 3D neo khac o dich 1 hang: 7 hang")
        XCTAssertEqual(calc(e, "=COLUMNS(OFFSET(S1:S3!Tong#,1,0))"), .number(2), "OFFSET 3D neo khac o dich 1 hang: 2 cot")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!Tong#,0,0,2,1))"), .number(217), "OFFSET 3D neo khac o cao 2 rong 1: 3+210+4")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(S1:S3!Tong#,0,0,2,1))"), .number(6), "OFFSET 3D neo khac o cao 2: 3 sheet x 2 hang")
        XCTAssertEqual(calc(e, "=COLUMNS(OFFSET(S1:S3!Tong#,0,0,2,1))"), .number(1), "OFFSET 3D neo khac o rong 1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!Tong#,0,0,1,2))"), .number(104), "OFFSET 3D neo khac o cao 1 rong 2: 1+100+3")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(S1:S3!Tong#,0,0,1,2))"), .number(3), "OFFSET 3D neo khac o cao 1: 3 hang (moi sheet 1)")
        XCTAssertEqual(calc(e, "=COLUMNS(OFFSET(S1:S3!Tong#,0,0,1,2))"), .number(2), "OFFSET 3D neo khac o rong 2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!Tong#,0,0,5,1))"), .number(220), "OFFSET 3D neo khac o cao 5 rong 1: 6+210+4")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(S1:S3!Tong#,0,0,5,1))"), .number(15), "OFFSET 3D neo khac o cao 5: 3 sheet x 5 hang")
        XCTAssertEqual(calc(e, "=INDEX(OFFSET(S1:S3!Tong#,1,0),4,1)"), .number(110), "OFFSET 3D neo khac o dich: hang 4 = S2 hang 1 = 110")
        XCTAssertEqual(calc(e, "=INDEX(OFFSET(S1:S3!Tong#,1,0),6,2)"), .number(4), "OFFSET 3D neo khac o dich: hang 6 cot 2 = 4")
        XCTAssertEqual(calc(e, "=INDEX(OFFSET(S1:S3!Tong#,1,0),7,2)"), .empty, "OFFSET 3D neo khac o dich: hang 7 cot 2 trong")
        XCTAssertEqual(cse(e, "=OFFSET(S1:S3!Tong#,1,0)", "G1:H7"),
                       [.number(2), .empty, .number(3), .empty, .empty, .empty,
                        .number(110), .empty, .empty, .empty, .number(3), .number(4),
                        .empty, .empty],
                       "OFFSET 3D neo khac o dich 1 hang qua CSE: dung luoi 7x2")
        XCTAssertEqual(cse(e, "=OFFSET(S1:S3!Tong#,0,0,2,1)", "G1:G6"),
                       [.number(1), .number(2), .number(100), .number(110), .number(1), .number(3)],
                       "OFFSET 3D neo khac o cao 2 rong 1 qua CSE: 1,2,100,110,1,3")
    }

    func testOffsetOnThreeDSpillDifferentAnchorsErrors() throws {
        let e = try spillDifferentAnchorNameEngine()
        // Neo bị chặn trên một sheet → #SPILL! lan qua OFFSET.
        e.setValue(.number(99), sheet: "S2", at: "B2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!Tong#,1,0))"), .error("#SPILL!"), "neo bi chan qua OFFSET 3D neo khac o")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"S1:S3!Tong#\"),0,0))"), .error("#SPILL!"), "neo bi chan qua OFFSET INDIRECT 3D neo khac o")
        // Neo không tràn (hằng) → #VALUE! như chính toán tử `#`.
        let e2 = try spillDifferentAnchorNameEngine()
        e2.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S1:S3!Tong#,1,0))"), .error("#VALUE!"), "neo khong tran qua OFFSET 3D neo khac o")
        // Dịch ra khỏi bảng → #REF!; cao 0 → #VALUE!.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S1:S3!Tong#,-1,0))"), .error("#REF!"), "OFFSET 3D neo khac o dich len tren hang 1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S1:S3!Tong#,0,-1))"), .error("#REF!"), "OFFSET 3D neo khac o dich sang trai cot 1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S1:S3!Tong#,0,0,0,1))"), .error("#VALUE!"), "OFFSET 3D neo khac o cao 0")
    }

    func testOffsetOnThreeDSpillDifferentAnchorsAsRangeEndpoint() throws {
        let e = try spillDifferentAnchorNameEngine()
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!Tong#,1,0):OFFSET(S1:S3!Tong#,1,0))"), .number(122), "OFFSET neo khac o : OFFSET neo khac o: hop bao = cua so da dich")
        XCTAssertEqual(calc(e, "=SUM(S1:S3!Tong#:OFFSET(S1:S3!Tong#,1,0))"), .number(226), "tran 3D neo khac o : OFFSET: hop bao 226")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!Tong#,1,0):S1:S3!Tong#)"), .number(226), "OFFSET neo khac o : tran 3D neo khac o: hop bao 226")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!Tong#,0,0,2,1):OFFSET(S1:S3!Tong#,0,0,2,1))"), .number(217), "OFFSET neo khac o cao 2 : OFFSET neo khac o cao 2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(S1:S3!Tong#,1,0),1,0):OFFSET(OFFSET(S1:S3!Tong#,1,0),1,0))"), .number(3), "OFFSET long nhau neo khac o lam dau mut `:`: dich 2 hang = 3")
        // INDIRECT trực tiếp làm đầu mút `:` — neo khác ô cũng gộp được.
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"S1:S3!Tong#\"):INDIRECT(\"S1:S3!Tong#\"))"), .number(226), "INDIRECT tran 3D neo khac o : INDIRECT")
        // Lỗi lan qua `:`.
        let e2 = try spillDifferentAnchorNameEngine()
        e2.setValue(.number(99), sheet: "S2", at: "B2")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S1:S3!Tong#,1,0):OFFSET(S1:S3!Tong#,1,0))"), .error("#SPILL!"), "neo bi chan qua OFFSET 3D neo khac o :")
        let e3 = try spillDifferentAnchorNameEngine()
        e3.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(S1:S3!Tong#,1,0):OFFSET(S1:S3!Tong#,1,0))"), .error("#VALUE!"), "neo khong tran qua OFFSET 3D neo khac o :")
    }

    func testOffsetOnThreeDSpillDifferentAnchorsViaLetLambdaIndirectChoose() throws {
        let e = try spillDifferentAnchorNameEngine()
        // Biến LET / tham số LAMBDA giữ tràn 3D neo khác ô.
        XCTAssertEqual(calc(e, "=LET(spill,S1:S3!Tong#,SUM(OFFSET(spill,1,0)))"), .number(122), "LET spill = S1:S3!Tong#: OFFSET(spill,1,0) = 122")
        XCTAssertEqual(calc(e, "=LET(spill,S1:S3!Tong#,SUM(OFFSET(spill,0,0,2,1)))"), .number(217), "LET spill = S1:S3!Tong#: OFFSET(spill,0,0,2,1) = 217")
        XCTAssertEqual(calc(e, "=LET(spill,S1:S3!Tong#,SUM(OFFSET(spill,1,0):OFFSET(spill,1,0)))"), .number(122), "LET spill : OFFSET(spill,1,0) : OFFSET(spill,1,0)")
        XCTAssertEqual(calc(e, "=LAMBDA(val3d,SUM(OFFSET(val3d,1,0)))(S1:S3!Tong#)"), .number(122), "LAMBDA truc tiep: OFFSET tren tham so neo khac o")
        XCTAssertEqual(calc(e, "=LET(spill,INDIRECT(\"S1:S3!Tong#\"),SUM(OFFSET(spill,1,0)))"), .number(122), "LET spill = INDIRECT tran 3D neo khac o: OFFSET(spill,1,0)")
        XCTAssertEqual(calc(e, "=LET(spill,CHOOSE(1,S1:S3!Tong#,0),SUM(OFFSET(spill,1,0)))"), .number(122), "LET spill = CHOOSE tran 3D neo khac o: OFFSET(spill,1,0)")
        // OFFSET qua INDIRECT / CHOOSE trực tiếp.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"S1:S3!Tong#\"),1,0))"), .number(122), "OFFSET INDIRECT tran 3D neo khac o dich 1 hang")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1,S1:S3!Tong#,0),1,0))"), .number(122), "OFFSET CHOOSE tran 3D neo khac o dich 1 hang")
        // OFFSET lồng nhau trên tràn 3D neo khác ô.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(S1:S3!Tong#,1,0),1,0))"), .number(3), "OFFSET long nhau neo khac o: dich 2 hang = 3")
        XCTAssertEqual(cse(e, "=LET(spill,S1:S3!Tong#,OFFSET(spill,1,0))", "G1:H7"),
                       [.number(2), .empty, .number(3), .empty, .empty, .empty,
                        .number(110), .empty, .empty, .empty, .number(3), .number(4),
                        .empty, .empty],
                       "LET spill neo khac o: OFFSET qua CSE dung luoi 7x2")
    }

    func testOffsetOnThreeDSpillDifferentAnchorsDependency() throws {
        let e = try spillDifferentAnchorNameEngine()
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1:S3!Tong#,1,0))"), .number(122), "truoc khi doi neo giua")
        // Đổi công thức neo trên sheet giữa → tính lại theo.
        e.setFormula("=SEQUENCE(2,1,200,10)", sheet: "S2", at: "B1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(222), "sau khi doi neo giua: 5+210+7")
        // Vòng qua neo sheet giữa → #REF!.
        let e2 = try spillDifferentAnchorNameEngine()
        e2.setFormula("=KQ!Z99+1", sheet: "S2", at: "B1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S1:S3!Tong#,1,0))"), .error("#REF!"), "vong qua neo giua qua OFFSET 3D neo khac o")
    }

    // MARK: - M7 lát 152: tên có công thức là OFFSET trên tràn 3D

    /// Dich3D = OFFSET(S1:S3!A1#,1,0) (dịch 1 hàng: S1 2,3,∅; S2 20,∅;
    /// S3 3,4 rồi ∅,∅ — cửa sổ giữ cao tràn mỗi sheet, lưới xếp chồng
    /// 7×2, tổng 32); Dich2x1 = OFFSET(S1:S3!A1#,0,0,2,1) (cao 2 rộng 1:
    /// (tên OFFSET qua tên: dịch 2 hàng = 3); DichB = Dich3D (bí danh);
    /// S1!DichQ = OFFSET(S1:S3!A1#,1,0) (tên có định rõ sheet).
    /// Trước lát này tên như vậy chỉ trả `.array` nên OFFSET/`:` trên
    /// tên vẫn #VALUE! (giới hạn đã biết của lát 141/151 — bản 3D của
    /// lát 123 một sheet).
    private func spillOffsetNameEngine() throws -> FormulaEngine {
        let e = spillEngine()
        e.defineNameExpression("Dich3D", expr: try FormulaParser.parse("=OFFSET(S1:S3!A1#,1,0)"))
        e.defineNameExpression("Dich2x1", expr: try FormulaParser.parse("=OFFSET(S1:S3!A1#,0,0,2,1)"))
        e.defineNameExpression("Dich2", expr: try FormulaParser.parse("=OFFSET(Dich3D,1,0)"))
        e.defineNameExpression("DichB", expr: .name("Dich3D"))
        e.defineNameExpression("DichQ", localSheet: "S1", expr: try FormulaParser.parse("=OFFSET(S1:S3!A1#,1,0)"))
        return e
    }

    /// DichTong = OFFSET(S1:S3!Tong#,1,0) trên fixture neo khác ô của
    /// lát 151 (tổng tràn 226; dịch 1 hàng = 122).
    private func spillOffsetNameDifferentAnchorEngine() throws -> FormulaEngine {
        let e = try spillDifferentAnchorNameEngine()
        e.defineNameExpression("DichTong", expr: try FormulaParser.parse("=OFFSET(S1:S3!Tong#,1,0)"))
        return e
    }

    func testOffsetOnThreeDSpillNamedOffsetFormula() throws {
        let e = try spillOffsetNameEngine()
        // Giá trị trực tiếp qua tên (eval theo công thức tên).
        XCTAssertEqual(calc(e, "=SUM(Dich3D)"), .number(32), "ten OFFSET tran 3D: 2+3+20+3+4")
        XCTAssertEqual(calc(e, "=Dich3D"), .number(2), "ten OFFSET tran 3D vo huong: goc tren-trai = 2")
        XCTAssertEqual(calc(e, "=ROWS(Dich3D)"), .number(7), "ten OFFSET tran 3D: cua so giu cao tran moi sheet: 3+2+2 hang")
        XCTAssertEqual(calc(e, "=COLUMNS(Dich3D)"), .number(2), "ten OFFSET tran 3D: 2 cot")
        // OFFSET qua tên.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Dich3D,1,0))"), .number(3), "OFFSET ten 3D dich tiep 1 hang: chi con 3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Dich3D,0,0))"), .number(32), "OFFSET ten 3D khong dich")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Dich3D,0,0,2,1))"), .number(28), "OFFSET ten 3D cao 2 rong 1: 5+20+3")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(Dich3D,1,0))"), .number(7), "OFFSET ten 3D dich 1 hang: 3+2+2 hang")
        XCTAssertEqual(calc(e, "=COLUMNS(OFFSET(Dich3D,1,0))"), .number(2), "OFFSET ten 3D dich 1 hang: 2 cot")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Dich3D,0,1))"), .number(4), "OFFSET ten 3D dich 1 cot: chi S3 co cot 2: 4")
        // OFFSET lồng nhau trực tiếp qua tên.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(Dich3D,1,0),1,0))"), .number(0), "OFFSET long qua ten 3D: dich 3 hang rong")
        // Tên có cao/rộng tường minh.
        XCTAssertEqual(calc(e, "=SUM(Dich2x1)"), .number(37), "ten OFFSET tran 3D cao 2 rong 1: 3+30+4")
        XCTAssertEqual(calc(e, "=ROWS(Dich2x1)"), .number(6), "ten OFFSET tran 3D cao 2: 3 sheet x 2 hang")
        XCTAssertEqual(calc(e, "=COLUMNS(Dich2x1)"), .number(1), "ten OFFSET tran 3D rong 1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Dich2x1,1,0))"), .number(28), "ten cao 2 dich 1 hang: 5+20+3")
        // Tên OFFSET qua tên + tên bí danh.
        XCTAssertEqual(calc(e, "=SUM(Dich2)"), .number(3), "ten OFFSET qua ten 3D: dich 2 hang = 3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Dich2,1,0))"), .number(0), "ten OFFSET qua ten dich tiep: dich 3 hang rong")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(DichB,1,0))"), .number(3), "ten bi danh dich tiep")
        // Tên có định rõ sheet: S1!DichQ.
        XCTAssertEqual(calc(e, "=SUM(S1!DichQ)"), .number(32), "ten dinh ro sheet: gia tri")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(S1!DichQ,1,0))"), .number(3), "ten dinh ro sheet dich tiep")
        // CSE qua tên (cửa sổ 7×2 như lát 151: S1 2,3,∅; S2 20,∅; S3 3,4 rồi ∅,∅).
        XCTAssertEqual(cse(e, "=Dich3D", "G1:H7"),
                       [.number(2), .empty, .number(3), .empty, .empty, .empty,
                        .number(20), .empty, .empty, .empty, .number(3), .number(4),
                        .empty, .empty],
                       "ten OFFSET tran 3D qua CSE: dung luoi 7x2")
        // Neo khác ô (Tong): DichTong = OFFSET(S1:S3!Tong#,1,0).
        let e2 = try spillOffsetNameDifferentAnchorEngine()
        XCTAssertEqual(calc(e2, "=SUM(DichTong)"), .number(122), "neo khac o: ten OFFSET tran 3D = 122")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(DichTong,1,0))"), .number(3), "neo khac o: OFFSET ten dich tiep = 3")
        XCTAssertEqual(calc(e2, "=ROWS(DichTong)"), .number(7), "neo khac o: ten OFFSET tran 3D 3+2+2 hang")
        XCTAssertEqual(calc(e2, "=COLUMNS(DichTong)"), .number(2), "neo khac o: ten OFFSET tran 3D 2 cot")
    }

    func testOffsetOnThreeDSpillNamedOffsetFormulaAsRangeEndpoint() throws {
        let e = try spillOffsetNameEngine()
        XCTAssertEqual(calc(e, "=SUM(Dich3D:Dich3D)"), .number(32), "ten OFFSET tran 3D : ten")
        XCTAssertEqual(calc(e, "=SUM(Dich3D:Dich2x1)"), .number(46), "ten : ten cao 2: hop bao = tran day du")
        XCTAssertEqual(calc(e, "=SUM(Dich2x1:Dich2x1)"), .number(37), "ten cao 2 : ten cao 2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Dich3D,0,0,1,1):OFFSET(Dich3D,0,0,1,1))"), .number(25), "OFFSET ten 3D 1x1 : OFFSET ten 3D 1x1: 2+20+3")
        XCTAssertEqual(calc(e, "=SUM(INDEX(Dich3D,1,1):INDEX(Dich3D,1,1))"), .number(25), "INDEX ten 3D : INDEX ten 3D")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,Dich3D,0):IF(TRUE,Dich3D,0))"), .number(32), "IF ten 3D : IF ten 3D")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,Dich3D,0):CHOOSE(1,Dich3D,0))"), .number(32), "CHOOSE ten 3D : CHOOSE ten 3D")
        XCTAssertEqual(calc(e, "=SUM(Dich2:Dich2)"), .number(3), "ten OFFSET qua ten 3D lam dau mut ':'")
        XCTAssertEqual(calc(e, "=SUM(DichB:DichB)"), .number(32), "ten bi danh lam dau mut ':'")
        XCTAssertEqual(calc(e, "=SUM(S1!DichQ:S1!DichQ)"), .number(32), "ten dinh ro sheet lam dau mut ':'")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(DichB,1,0):OFFSET(DichB,1,0))"), .number(3), "OFFSET ten bi danh : OFFSET ten bi danh")
        // Neo khác ô.
        let e2 = try spillOffsetNameDifferentAnchorEngine()
        XCTAssertEqual(calc(e2, "=SUM(DichTong:DichTong)"), .number(122), "neo khac o: ten OFFSET tran 3D : ten")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(DichTong,1,0):OFFSET(DichTong,1,0))"), .number(3), "neo khac o: OFFSET ten : OFFSET ten")
    }

    func testOffsetOnThreeDSpillNamedOffsetFormulaErrors() throws {
        // Neo bị chặn trên một sheet → #SPILL!.
        let e = try spillOffsetNameDifferentAnchorEngine()
        e.setValue(.number(99), sheet: "S2", at: "B2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(DichTong,1,0))"), .error("#SPILL!"), "neo bi chan qua OFFSET ten 3D")
        XCTAssertEqual(calc(e, "=SUM(DichTong:DichTong)"), .error("#SPILL!"), "neo bi chan qua ten 3D ':'")
        // Neo không tràn → #VALUE!.
        let e2 = try spillOffsetNameEngine()
        e2.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(Dich3D,1,0))"), .error("#VALUE!"), "neo khong tran qua OFFSET ten 3D")
        XCTAssertEqual(calc(e2, "=SUM(Dich3D:Dich3D)"), .error("#VALUE!"), "neo khong tran qua ten 3D ':'")
        // Dịch khỏi bảng → #REF!.
        let e3 = try spillOffsetNameEngine()
        e3.defineNameExpression("DichUp", expr: try FormulaParser.parse("=OFFSET(S1:S3!A1#,-1,0)"))
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(DichUp,1,0))"), .error("#REF!"), "ten OFFSET dich khoi bang")
        XCTAssertEqual(calc(e3, "=SUM(DichUp:DichUp)"), .error("#REF!"), "ten OFFSET dich khoi bang qua ':'")
        // Cao 0 → #VALUE!.
        let e4 = try spillOffsetNameEngine()
        e4.defineNameExpression("DichH0", expr: try FormulaParser.parse("=OFFSET(S1:S3!A1#,1,0,0,1)"))
        XCTAssertEqual(calc(e4, "=SUM(OFFSET(DichH0,1,0))"), .error("#VALUE!"), "ten OFFSET cao 0")
        XCTAssertEqual(calc(e4, "=SUM(DichH0:DichH0)"), .error("#VALUE!"), "ten OFFSET cao 0 qua ':'")
        // Vòng tên OFFSET qua nhau → #REF! (nameStack của eval).
        let e5 = try spillOffsetNameEngine()
        e5.defineNameExpression("DichA", expr: try FormulaParser.parse("=OFFSET(DichB2,1,0)"))
        e5.defineNameExpression("DichB2", expr: try FormulaParser.parse("=OFFSET(DichA,1,0)"))
        XCTAssertEqual(calc(e5, "=SUM(OFFSET(DichA,1,0))"), .error("#REF!"), "vong ten OFFSET 3D")
        XCTAssertEqual(calc(e5, "=SUM(DichA:DichA)"), .error("#REF!"), "vong ten OFFSET 3D qua ':'")
    }

    func testOffsetOnThreeDSpillNamedOffsetFormulaDependency() throws {
        let e = try spillOffsetNameEngine()
        XCTAssertEqual(calc(e, "=SUM(Dich3D:Dich3D)"), .number(32), "truoc khi doi neo giua")
        // Đổi công thức neo trên sheet giữa → tính lại theo.
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(122), "sau khi doi neo giua: 5+110+7")
        // Vòng qua neo giữa → #REF!.
        let e2 = try spillOffsetNameEngine()
        e2.setFormula("=KQ!Z99+1", sheet: "S2", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(Dich3D,1,0))"), .error("#REF!"), "vong qua neo giua qua OFFSET ten 3D")
    }

    /// Tên có công thức là IF/IFS/SWITCH/CHOOSE trả tràn 3D (M7 lát 153):
    /// ChonIF = IF(TRUE,S1:S3!A1#,0), ChonCH = CHOOSE(1,...),
    /// ChonIFS = IFS(TRUE,...), ChonSW = SWITCH(1,1,...) — tràn 46.
    private func spillBranchNameEngine() throws -> FormulaEngine {
        let e = spillEngine()
        e.defineNameExpression("ChonIF", expr: try FormulaParser.parse("=IF(TRUE,S1:S3!A1#,0)"))
        e.defineNameExpression("ChonCH", expr: try FormulaParser.parse("=CHOOSE(1,S1:S3!A1#,0)"))
        e.defineNameExpression("ChonIFS", expr: try FormulaParser.parse("=IFS(TRUE,S1:S3!A1#)"))
        e.defineNameExpression("ChonSW", expr: try FormulaParser.parse("=SWITCH(1,1,S1:S3!A1#,0)"))
        e.defineNameExpression("ChonIX", expr: try FormulaParser.parse("=INDEX(S1:S3!A1#,1,1)"))
        e.defineNameExpression("ChonIX2", expr: try FormulaParser.parse("=INDEX(S1:S3!A1#,2,1)"))
        e.defineNameExpression("ChonB", expr: .name("ChonIF"))
        e.defineNameExpression("ChonIXB", expr: .name("ChonIX"))
        return e
    }

    func testThreeDSpillNamedBranchFormulaAsRangeEndpoint() throws {
        let e = try spillBranchNameEngine()
        XCTAssertEqual(calc(e, "=SUM(ChonIF:ChonIF)"), .number(46), "ten IF tran 3D : ten")
        XCTAssertEqual(calc(e, "=SUM(ChonCH:ChonCH)"), .number(46), "ten CHOOSE tran 3D : ten")
        XCTAssertEqual(calc(e, "=SUM(ChonIFS:ChonIFS)"), .number(46), "ten IFS tran 3D : ten")
        XCTAssertEqual(calc(e, "=SUM(ChonSW:ChonSW)"), .number(46), "ten SWITCH tran 3D : ten")
        XCTAssertEqual(calc(e, "=SUM(ChonB:ChonB)"), .number(46), "ten bi danh cua ten IF tran 3D : ten")
        XCTAssertEqual(calc(e, "=SUM(ChonIF:ChonCH)"), .number(46), "ten IF : ten CHOOSE tran 3D")
        XCTAssertEqual(calc(e, "=ROWS(ChonIF:ChonIF)"), .number(7), "ten IF tran 3D : 7 hang xep chong")
        XCTAssertEqual(calc(e, "=COLUMNS(ChonIF:ChonIF)"), .number(2), "ten IF tran 3D : 2 cot")
        // Qua OFFSET (theo neo qua threeDSpillAnchors).
        XCTAssertEqual(calc(e, "=SUM(OFFSET(ChonIF,1,0))"), .number(32), "OFFSET ten IF tran 3D dich 1 hang: 2+3+20+3+4")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(ChonCH,0,0,2,1))"), .number(37), "OFFSET ten CHOOSE cao 2 rong 1: 3+30+4")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(ChonIF,1,0))"), .number(7), "OFFSET ten IF dich 1 hang: 3+2+2 hang")
        XCTAssertEqual(calc(e, "=COLUMNS(OFFSET(ChonIF,1,0))"), .number(2), "OFFSET ten IF dich 1 hang: 2 cot")
        // CSE qua ten (luoi 7x2 nhu lat 152).
        XCTAssertEqual(cse(e, "=ChonIF:ChonIF", "G1:H7"),
                       [.number(1), .empty, .number(2), .empty, .number(3), .empty,
                        .number(10), .empty, .number(20), .empty, .number(1), .number(2),
                        .number(3), .number(4)],
                       "ten IF tran 3D : ten qua CSE: dung luoi 7x2")
    }

    func testThreeDSpillNamedIndexFormulaAsRangeEndpoint() throws {
        let e = try spillBranchNameEngine()
        XCTAssertEqual(calc(e, "=SUM(ChonIX:ChonIX)"), .number(12), "ten INDEX tran 3D : ten: 1+10+1")
        XCTAssertEqual(calc(e, "=SUM(ChonIX:ChonIX2)"), .number(37), "ten INDEX 1,1 : ten INDEX 2,1: 3+30+4")
        XCTAssertEqual(calc(e, "=SUM(ChonIX2:ChonIX2)"), .number(25), "ten INDEX 2,1 : ten: 2+20+3")
        XCTAssertEqual(calc(e, "=SUM(ChonIXB:ChonIXB)"), .number(12), "ten bi danh cua ten INDEX tran 3D : ten")
        XCTAssertEqual(calc(e, "=SUM(ChonIX:S1:S3!A1#)"), .number(46), "ten INDEX : tran 3D truc tiep: hop bao la ca tran")
        XCTAssertEqual(calc(e, "=ROWS(ChonIX:ChonIX2)"), .number(6), "ten INDEX : 6 hang xep chong")
        XCTAssertEqual(calc(e, "=COLUMNS(ChonIX:ChonIX2)"), .number(1), "ten INDEX : 1 cot")
        XCTAssertEqual(cse(e, "=ChonIX:ChonIX2", "G1:G6"),
                       [.number(1), .number(2), .number(10), .number(20), .number(1), .number(3)],
                       "ten INDEX tran 3D : ten qua CSE: dung luoi xep chong 6x1")
    }

    func testThreeDSpillLetLambdaBoundToBranchFormulaAsRangeEndpoint() throws {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=LET(vung,IF(TRUE,S1:S3!A1#,0),SUM(vung:vung))"), .number(46), "LET rang buoc IF tran 3D : LET")
        XCTAssertEqual(calc(e, "=LET(vung,CHOOSE(1,S1:S3!A1#,0),SUM(vung:vung))"), .number(46), "LET rang buoc CHOOSE tran 3D : LET")
        XCTAssertEqual(calc(e, "=LET(vung,IFS(TRUE,S1:S3!A1#),SUM(vung:vung))"), .number(46), "LET rang buoc IFS tran 3D : LET")
        XCTAssertEqual(calc(e, "=LET(vung,SWITCH(1,1,S1:S3!A1#,0),SUM(vung:vung))"), .number(46), "LET rang buoc SWITCH tran 3D : LET")
        XCTAssertEqual(calc(e, "=LET(vung,IF(TRUE,S1:S3!A1#,0),SUM(OFFSET(vung,1,0)))"), .number(32), "LET rang buoc IF tran 3D qua OFFSET dich 1 hang")
        XCTAssertEqual(calc(e, "=LET(vung,IF(TRUE,S1:S3!A1#,0),SUM(vung))"), .number(46), "LET rang buoc IF tran 3D: gia tri truc tiep")
        let e2 = try spillBranchNameEngine()
        XCTAssertEqual(calc(e2, "=LET(vung,ChonIF,SUM(vung:vung))"), .number(46), "LET rang buoc ten IF tran 3D : LET")
        XCTAssertEqual(calc(e2, "=LET(vung,ChonCH,SUM(vung:vung))"), .number(46), "LET rang buoc ten CHOOSE tran 3D : LET")
        XCTAssertEqual(calc(e, "=LAMBDA(vung,SUM(vung:vung))(IF(TRUE,S1:S3!A1#,0))"), .number(46), "LAMBDA tham so IF tran 3D : tham so")
        XCTAssertEqual(calc(e, "=LAMBDA(vung,SUM(OFFSET(vung,1,0)))(CHOOSE(1,S1:S3!A1#,0))"), .number(32), "LAMBDA tham so CHOOSE tran 3D qua OFFSET")
    }

    /// M7 lát 163: biến LET/LAMBDA ràng buộc tên INDEX trên tràn 3D mà
    /// INDEX vượt lưới một sheet — `ChonIX3 = INDEX(S1:S3!A1#,3,1)`: hàng
    /// 3 vượt lưới S2/S3 (2 hàng). Đường trực tiếp cho #REF!
    /// (`ChonIX3:ChonIX3`, lát 145), nhưng biến chỉ giữ giá trị vô hướng
    /// của INDEX trên lưới xếp chồng (= 3) nên `vung:vung` vẫn #VALUE!
    /// như đường thường. Nay biến giữ lỗi đầu mút nên dùng làm `:` / qua
    /// OFFSET cho cùng #REF! như tên trực tiếp, còn dùng làm giá trị vẫn
    /// = 3. Tên INDEX trong lưới (ChonIX/ChonIX0) đã xanh từ lát 155 —
    /// khóa lại ở đây.
    func testLetLambdaBoundToIndexBeyondOneSheetGrid() throws {
        let e = try spillBranchNameEngine()
        e.defineNameExpression("ChonIX3", expr: try FormulaParser.parse("=INDEX(S1:S3!A1#,3,1)"))
        e.defineNameExpression("ChonIX0", expr: try FormulaParser.parse("=INDEX(S1:S3!A1#,0,1)"))
        // Đối chứng đường trực tiếp.
        XCTAssertEqual(calc(e, "=SUM(ChonIX3:ChonIX3)"), .error("#REF!"), "ten INDEX hang 3 vuot luoi S2/S3 : ten truc tiep")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(ChonIX3,0,0))"), .error("#REF!"), "OFFSET ten INDEX hang 3 vuot luoi S2/S3 truc tiep")
        XCTAssertEqual(calc(e, "=ChonIX3"), .number(3), "ten INDEX hang 3: gia tri luoi xep chong = 3")
        // Biến ràng buộc tên INDEX vượt lưới: `:` và OFFSET phải cho #REF! như trực tiếp.
        XCTAssertEqual(calc(e, "=LET(vung,ChonIX3,SUM(vung:vung))"), .error("#REF!"), "LET rang buoc ten INDEX vuot luoi : LET")
        XCTAssertEqual(calc(e, "=LET(vung,ChonIX3,ROWS(vung:vung))"), .error("#REF!"), "LET rang buoc ten INDEX vuot luoi : ROWS")
        XCTAssertEqual(calc(e, "=LET(vung,ChonIX3,SUM(OFFSET(vung,0,0)))"), .error("#REF!"), "LET rang buoc ten INDEX vuot luoi qua OFFSET")
        XCTAssertEqual(calc(e, "=LET(vung,ChonIX3,SUM(OFFSET(vung,0,0):OFFSET(vung,0,0)))"), .error("#REF!"), "LET rang buoc ten INDEX vuot luoi : OFFSET doi dau")
        XCTAssertEqual(calc(e, "=LAMBDA(vung,SUM(vung:vung))(ChonIX3)"), .error("#REF!"), "LAMBDA tham so ten INDEX vuot luoi : tham so")
        XCTAssertEqual(calc(e, "=LAMBDA(vung,SUM(OFFSET(vung,1,0)))(ChonIX3)"), .error("#REF!"), "LAMBDA tham so ten INDEX vuot luoi qua OFFSET")
        // INDEX trực tiếp (không qua tên) vượt lưới cũng vậy.
        XCTAssertEqual(calc(e, "=LET(vung,INDEX(S1:S3!A1#,3,1),SUM(vung:vung))"), .error("#REF!"), "LET rang buoc INDEX truc tiep vuot luoi : LET")
        XCTAssertEqual(calc(e, "=LET(vung,INDEX(S1:S3!A1#,3,1),SUM(OFFSET(vung,0,0)))"), .error("#REF!"), "LET rang buoc INDEX truc tiep vuot luoi qua OFFSET")
        // Nhánh IF được chọn là INDEX vượt lưới cũng giữ lỗi.
        XCTAssertEqual(calc(e, "=LET(vung,IF(TRUE,INDEX(S1:S3!A1#,3,1),0),SUM(vung:vung))"), .error("#REF!"), "LET rang buoc IF nhanh INDEX vuot luoi : LET")
        // Biến lồng nhau kế thừa lỗi đầu mút. (Tên biến phải không phải
        // ô/cột — `v1` bị đọc thành ô V1, `vy:vy` thành cả cột VY nên
        // SUM = 0; `vungx` 5 chữ không phải cột nên `:` mới là tên:tên.)
        XCTAssertEqual(calc(e, "=LET(vungx,ChonIX3,LET(vungy,vungx,SUM(vungy:vungy)))"), .error("#REF!"), "LET long nhau ke thua loi dau mut INDEX vuot luoi")
        XCTAssertEqual(calc(e, "=LET(vungx,ChonIX3,LET(vungy,vungx,SUM(OFFSET(vungy,0,0))))"), .error("#REF!"), "LET long nhau ke thua loi dau mut qua OFFSET")
        XCTAssertEqual(calc(e, "=LET(vungx,ChonIX3,LET(vungy,vungx,vungy))"), .number(3), "LET long nhau gia tri xuyen suot = 3")
        // Dùng làm giá trị vẫn là vô hướng lưới xếp chồng — không đổi.
        XCTAssertEqual(calc(e, "=LET(vung,ChonIX3,SUM(vung))"), .number(3), "LET rang buoc ten INDEX vuot luoi: gia tri truc tiep = 3")
        XCTAssertEqual(calc(e, "=LET(vung,ChonIX3,vung)"), .number(3), "LET rang buoc ten INDEX vuot luoi: tra bien = 3")
        // Tên INDEX trong lưới qua biến — đã xanh từ lát 155, khóa lại.
        XCTAssertEqual(calc(e, "=LET(vung,ChonIX,SUM(vung:vung))"), .number(12), "LET rang buoc ten INDEX trong luoi : LET")
        XCTAssertEqual(calc(e, "=LET(vung,ChonIX,SUM(OFFSET(vung,1,0)))"), .number(25), "LET rang buoc ten INDEX trong luoi qua OFFSET dich 1 hang")
        XCTAssertEqual(calc(e, "=LAMBDA(vung,SUM(vung:vung))(ChonIX)"), .number(12), "LAMBDA tham so ten INDEX trong luoi : tham so")
        XCTAssertEqual(calc(e, "=LET(vung,ChonIX0,SUM(vung:vung))"), .number(40), "LET rang buoc ten INDEX hang 0 : LET: 6+30+4")
        XCTAssertEqual(calc(e, "=LET(vung,ChonIX2,SUM(vung:vung))"), .number(25), "LET rang buoc ten INDEX 2,1 : LET")
    }

    func testThreeDSpillNamedBranchFormulaAsRangeEndpointErrors() throws {
        let e = try spillBranchNameEngine()
        // Nhanh FALSE / nhanh so 2 khong phai tran -> #VALUE! nhu duong thuong.
        e.defineNameExpression("ChonIFf", expr: try FormulaParser.parse("=IF(FALSE,S1:S3!A1#,0)"))
        XCTAssertEqual(calc(e, "=SUM(ChonIFf:ChonIFf)"), .error("#VALUE!"), "ten IF nhanh FALSE lam dau mut ':'")
        e.defineNameExpression("ChonCH0", expr: try FormulaParser.parse("=CHOOSE(2,S1:S3!A1#,0)"))
        XCTAssertEqual(calc(e, "=SUM(ChonCH0:ChonCH0)"), .error("#VALUE!"), "ten CHOOSE nhanh 0 lam dau mut ':'")
        XCTAssertEqual(calc(e, "=LET(vung,IF(FALSE,S1:S3!A1#,0),SUM(vung:vung))"), .error("#VALUE!"), "LET rang buoc IF nhanh FALSE lam dau mut ':'")
        // Vong ten IF qua nhau -> #REF!.
        e.defineNameExpression("ChonA", expr: try FormulaParser.parse("=IF(TRUE,ChonB2,0)"))
        e.defineNameExpression("ChonB2", expr: try FormulaParser.parse("=IF(TRUE,ChonA,0)"))
        XCTAssertEqual(calc(e, "=SUM(ChonA:ChonA)"), .error("#REF!"), "vong ten IF tran 3D")
        // Vong ten INDEX qua nhau -> #REF!.
        e.defineNameExpression("IdxA", expr: try FormulaParser.parse("=INDEX(IdxB,1,1)"))
        e.defineNameExpression("IdxB", expr: try FormulaParser.parse("=INDEX(IdxA,1,1)"))
        XCTAssertEqual(calc(e, "=SUM(IdxA:IdxA)"), .error("#REF!"), "vong ten INDEX tran 3D")
        // Neo bi chan tren mot sheet -> #SPILL!.
        let e2 = try spillBranchNameEngine()
        e2.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e2, "=SUM(ChonIF:ChonIF)"), .error("#SPILL!"), "neo bi chan qua ten IF tran 3D ':'")
        XCTAssertEqual(calc(e2, "=SUM(ChonIX:ChonIX)"), .error("#SPILL!"), "neo bi chan qua ten INDEX tran 3D ':'")
        // Neo khong tran -> #VALUE!.
        let e3 = try spillBranchNameEngine()
        e3.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e3, "=SUM(ChonIF:ChonIF)"), .error("#VALUE!"), "neo khong tran qua ten IF tran 3D ':'")
        XCTAssertEqual(calc(e3, "=SUM(ChonIX:ChonIX)"), .error("#VALUE!"), "neo khong tran qua ten INDEX tran 3D ':'")
    }

    /// M7 lát 154: OFFSET trên INDEX của tràn 3D — `OFFSET(INDEX(S1:S3!A1#,r,c),dr,dc[,h[,w]])`
    /// làm giá trị (lưới xếp chồng) và làm đầu mút `:`; INDEX lồng nhau /
    /// INDEX trên OFFSET cũng theo được (đệ quy qua `threeDSpillRangeEndpoint`).
    /// Chỉ số INDEX là theo từng sheet (lát 145): hàng 3 vượt lưới S2/S3 → #REF!.
    func testOffsetOnIndexOfThreeDSpillAsRangeEndpoint() throws {
        let e = spillEngine()
        // Đầu mút `:` — OFFSET(0,0) là đồng nhất nên khớp INDEX trần (lát 145/153).
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(S1:S3!A1#,1,1),0,0):OFFSET(INDEX(S1:S3!A1#,1,1),0,0))"), .number(12), "OFFSET(INDEX 1,1) : OFFSET(INDEX 1,1): 1+10+1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(S1:S3!A1#,1,1),0,0):OFFSET(INDEX(S1:S3!A1#,2,1),0,0))"), .number(37), "OFFSET(INDEX 1,1) : OFFSET(INDEX 2,1): 3+30+4")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(S1:S3!A1#,1,1),1,0):OFFSET(INDEX(S1:S3!A1#,1,1),1,0))"), .number(25), "OFFSET(INDEX 1,1) dich 1 hang: 2+20+3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(S1:S3!A1#,1,1),0,0,2,1):OFFSET(INDEX(S1:S3!A1#,1,1),0,0,2,1))"), .number(37), "OFFSET(INDEX 1,1) cao 2 rong 1 : chinh no")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(S1:S3!A1#,2,1),0,0):OFFSET(INDEX(S1:S3!A1#,1,1),0,0))"), .number(37), "dau mut dao: chuan hoa ve A1:A2 moi sheet")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(INDEX(S1:S3!A1#,1,1),0,0,2,1):OFFSET(INDEX(S1:S3!A1#,1,1),0,0,2,1))"), .number(6), "OFFSET(INDEX) : OFFSET(INDEX): 6 hang xep chong")
        XCTAssertEqual(calc(e, "=COLUMNS(OFFSET(INDEX(S1:S3!A1#,1,1),0,0,2,1):OFFSET(INDEX(S1:S3!A1#,1,1),0,0,2,1))"), .number(1), "OFFSET(INDEX) : OFFSET(INDEX): 1 cot")
        XCTAssertEqual(cse(e, "=OFFSET(INDEX(S1:S3!A1#,1,1),0,0,2,1):OFFSET(INDEX(S1:S3!A1#,2,1),0,0)", "G1:G6"),
                       [.number(1), .number(2), .number(10), .number(20), .number(1), .number(3)],
                       "OFFSET(INDEX) : OFFSET(INDEX) qua CSE: dung luoi xep chong 6x1")
        // INDEX lồng nhau / INDEX trên OFFSET.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(INDEX(S1:S3!A1#,1,1),1,1),0,0):OFFSET(INDEX(INDEX(S1:S3!A1#,1,1),1,1),0,0))"), .number(12), "OFFSET(INDEX long nhau 1,1) : chinh no")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(OFFSET(S1:S3!A1#,1,0),1,1),0,0):OFFSET(INDEX(OFFSET(S1:S3!A1#,1,0),1,1),0,0))"), .number(25), "OFFSET(INDEX(OFFSET dich 1) 1,1) : chinh no: 2+20+3")
        // INDEX hàng 0 / cột 0: cả cột / cả hàng trên từng sheet.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(S1:S3!A1#,0,1),0,0):OFFSET(INDEX(S1:S3!A1#,0,1),0,0))"), .number(40), "OFFSET(INDEX hang 0, cot 1) : chinh no: 6+30+4")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(S1:S3!A1#,1,0),0,0):OFFSET(INDEX(S1:S3!A1#,1,0),0,0))"), .number(14), "OFFSET(INDEX hang 1, cot 0) : chinh no: 1+10+3")
        // Giá trị (không qua `:`): lưới xếp chồng các cửa sổ đã dịch.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(S1:S3!A1#,1,1),0,0))"), .number(12), "SUM OFFSET(INDEX 1,1): 1+10+1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(S1:S3!A1#,1,1),1,0))"), .number(25), "SUM OFFSET(INDEX 1,1) dich 1 hang: 2+20+3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(S1:S3!A1#,1,1),0,0,2,1))"), .number(37), "SUM OFFSET(INDEX 1,1) cao 2 rong 1: 3+30+4")
        XCTAssertEqual(calc(e, "=OFFSET(INDEX(S1:S3!A1#,1,1),0,0)"), .number(1), "OFFSET(INDEX 1,1) vo huong: goc tren-trai")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(S1:S3!A1#,0,1),0,0))"), .number(40), "SUM OFFSET(INDEX hang 0, cot 1): 6+30+4")
        XCTAssertEqual(cse(e, "=OFFSET(INDEX(S1:S3!A1#,1,1),0,0,2,1)", "G1:G6"),
                       [.number(1), .number(2), .number(10), .number(20), .number(1), .number(3)],
                       "OFFSET(INDEX 1,1) cao 2 qua CSE: dung luoi xep chong 6x1")
        // Lỗi.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(S1:S3!A1#,3,1),0,0):OFFSET(INDEX(S1:S3!A1#,3,1),0,0))"), .error("#REF!"), "INDEX hang 3 vuot luoi S2/S3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(S1:S3!A1#,1,2),0,0):OFFSET(INDEX(S1:S3!A1#,1,2),0,0))"), .error("#REF!"), "INDEX cot 2 vuot luoi 1 cot S1/S2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(S1:S3!A1#,1,1),0,0,0,1):OFFSET(INDEX(S1:S3!A1#,1,1),0,0,0,1))"), .error("#VALUE!"), "OFFSET(INDEX) cao 0")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(S1:S3!A1#,1,1),-1,0):OFFSET(INDEX(S1:S3!A1#,1,1),-1,0))"), .error("#REF!"), "OFFSET(INDEX) dich len khoi hang 1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(S1:S3!A1#,\"x\",1),0,0))"), .error("#VALUE!"), "INDEX chi so khong phai so")
        // Neo bị chặn / neo không tràn → lỗi lan nguyên vẹn.
        let e2 = spillEngine()
        e2.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(INDEX(S1:S3!A1#,1,1),0,0))"), .error("#SPILL!"), "neo bi chan qua OFFSET(INDEX 3D)")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(INDEX(S1:S3!A1#,1,1),0,0):OFFSET(INDEX(S1:S3!A1#,1,1),0,0))"), .error("#SPILL!"), "neo bi chan qua OFFSET(INDEX 3D) ':'")
        let e3 = spillEngine()
        e3.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(INDEX(S1:S3!A1#,1,1),0,0))"), .error("#VALUE!"), "neo khong tran qua OFFSET(INDEX 3D)")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(INDEX(S1:S3!A1#,1,1),0,0):OFFSET(INDEX(S1:S3!A1#,1,1),0,0))"), .error("#VALUE!"), "neo khong tran qua OFFSET(INDEX 3D) ':'")
    }

    /// M7 lát 155: biến LET/LAMBDA ràng buộc giá trị OFFSET/INDEX trên tràn
    /// 3D giữ cửa sổ (vùng đã dịch/chọn trên từng sheet) để làm đầu mút `:`
    /// và qua OFFSET — đóng giới hạn đã biết của lát 153/154 (biến ràng buộc
    /// giá trị OFFSET-tràn / tên INDEX-tràn chưa giữ neo). Cửa sổ ghi lúc
    /// gán/truyền tham số (từ đầu mút `:` của biểu thức ràng buộc), lưới đọc
    /// lại theo vùng đã ghi (kể cả ô tràn qua `valueAt`).
    /// OFFSET(S1:S3!A1#,1,0) → cửa sổ 7×2: S1 [2,3,∅], S2 [20,∅], S3 [3,4;∅,∅].
    func testLetLambdaBoundToOffsetOrIndexOfThreeDSpillAsRangeEndpoint() throws {
        let e = spillEngine()
        // Đầu mút `:` qua biến ràng buộc OFFSET-tràn.
        XCTAssertEqual(calc(e, "=LET(vung,OFFSET(S1:S3!A1#,1,0),SUM(vung:vung))"), .number(32), "LET rang buoc OFFSET tran 3D : LET: 2+3+20+3+4")
        XCTAssertEqual(calc(e, "=LET(vung,OFFSET(S1:S3!A1#,1,0),ROWS(vung:vung))"), .number(7), "LET rang buoc OFFSET tran 3D : 7 hang xep chong")
        XCTAssertEqual(calc(e, "=LET(vung,OFFSET(S1:S3!A1#,1,0),COLUMNS(vung:vung))"), .number(2), "LET rang buoc OFFSET tran 3D : 2 cot")
        XCTAssertEqual(cse(e, "=LET(vung,OFFSET(S1:S3!A1#,1,0),vung:vung)", "G1:H7"),
                       [.number(2), .empty, .number(3), .empty, .empty, .empty,
                        .number(20), .empty, .empty, .empty, .number(3), .number(4),
                        .empty, .empty],
                       "LET rang buoc OFFSET tran 3D : LET qua CSE: dung luoi cua so 7x2")
        XCTAssertEqual(calc(e, "=LET(vung,OFFSET(S1:S3!A1#,0,0,2,1),SUM(vung:vung))"), .number(37), "LET rang buoc OFFSET tran 3D cao 2 rong 1 : LET: 3+30+4")
        // OFFSET qua biến ràng buộc OFFSET-tràn + giá trị trực tiếp.
        XCTAssertEqual(calc(e, "=LET(vung,OFFSET(S1:S3!A1#,1,0),SUM(OFFSET(vung,1,0)))"), .number(3), "OFFSET bien OFFSET tran 3D dich tiep 1 hang: chi con 3")
        XCTAssertEqual(calc(e, "=LET(vung,OFFSET(S1:S3!A1#,1,0),SUM(vung))"), .number(32), "LET rang buoc OFFSET tran 3D: gia tri truc tiep")
        XCTAssertEqual(calc(e, "=LET(vung,OFFSET(S1:S3!A1#,1,0),SUM(OFFSET(vung,0,0)))"), .number(32), "OFFSET bien OFFSET tran 3D khong dich")
        // Đầu mút `:` qua biến ràng buộc INDEX-tràn.
        XCTAssertEqual(calc(e, "=LET(vung,INDEX(S1:S3!A1#,1,1),SUM(vung:vung))"), .number(12), "LET rang buoc INDEX tran 3D : LET: 1+10+1")
        XCTAssertEqual(calc(e, "=LET(vung,INDEX(S1:S3!A1#,2,1),SUM(vung:vung))"), .number(25), "LET rang buoc INDEX 2,1 tran 3D : LET: 2+20+3")
        XCTAssertEqual(calc(e, "=LET(vung,INDEX(S1:S3!A1#,0,1),SUM(vung:vung))"), .number(40), "LET rang buoc INDEX hang 0 tran 3D : LET: 6+30+4")
        XCTAssertEqual(calc(e, "=LET(vung,INDEX(S1:S3!A1#,1,0),SUM(vung:vung))"), .number(14), "LET rang buoc INDEX cot 0 tran 3D : LET: 1+10+3")
        XCTAssertEqual(calc(e, "=LET(vung,INDEX(S1:S3!A1#,1,1),vung)"), .number(1), "LET rang buoc INDEX tran 3D: gia tri vo huong giu nguyen")
        XCTAssertEqual(calc(e, "=LET(vung,INDEX(S1:S3!A1#,1,1),SUM(OFFSET(vung,1,0)))"), .number(25), "OFFSET bien INDEX tran 3D dich 1 hang: 2+20+3")
        XCTAssertEqual(calc(e, "=LET(vung,INDEX(S1:S3!A1#,0,1),SUM(OFFSET(vung,0,0,2,1)))"), .number(37), "OFFSET bien INDEX hang 0 tran 3D cao 2 rong 1: 3+30+4")
        // Qua tên có công thức là OFFSET/INDEX trên tràn 3D.
        let e2 = try spillOffsetNameEngine()
        XCTAssertEqual(calc(e2, "=LET(vung,Dich3D,SUM(vung:vung))"), .number(32), "LET rang buoc ten OFFSET tran 3D : LET")
        XCTAssertEqual(calc(e2, "=LET(vung,Dich3D,SUM(OFFSET(vung,1,0)))"), .number(3), "OFFSET bien ten OFFSET tran 3D dich 1 hang")
        let e3 = try spillBranchNameEngine()
        XCTAssertEqual(calc(e3, "=LET(vung,ChonIX,SUM(vung:vung))"), .number(12), "LET rang buoc ten INDEX tran 3D : LET")
        XCTAssertEqual(calc(e3, "=LET(vung,ChonIX2,SUM(vung:vung))"), .number(25), "LET rang buoc ten INDEX 2,1 tran 3D : LET")
        // LAMBDA: tham số + tên định nghĩa là LAMBDA.
        XCTAssertEqual(calc(e, "=LAMBDA(vung,SUM(vung:vung))(OFFSET(S1:S3!A1#,1,0))"), .number(32), "LAMBDA tham so OFFSET tran 3D : tham so")
        XCTAssertEqual(calc(e, "=LAMBDA(vung,SUM(OFFSET(vung,1,0)))(INDEX(S1:S3!A1#,1,1))"), .number(25), "LAMBDA tham so INDEX tran 3D qua OFFSET")
        e.defineNameExpression("FWin", expr: try FormulaParser.parse("=LAMBDA(vung,SUM(vung:vung))"))
        XCTAssertEqual(calc(e, "=FWin(OFFSET(S1:S3!A1#,1,0))"), .number(32), "ten LAMBDA nhan OFFSET tran 3D : tham so")
        // Nối biến: LET trong LET, OFFSET trên biến cửa sổ.
        XCTAssertEqual(calc(e, "=LET(dich,OFFSET(S1:S3!A1#,1,0),LET(dich2,dich,SUM(dich2:dich2)))"), .number(32), "LET long nhau: bien giu cua so cua bien ngoai")
        XCTAssertEqual(calc(e, "=LET(dich,OFFSET(S1:S3!A1#,1,0),LET(dich2,OFFSET(dich,1,0),SUM(dich2:dich2)))"), .number(3), "LET long nhau: OFFSET tren bien cua so dich tiep")
        // Gán lại xóa cửa sổ cũ.
        XCTAssertEqual(calc(e, "=LET(vung,OFFSET(S1:S3!A1#,1,0),LET(vung,5,SUM(vung:vung)))"), .error("#VALUE!"), "gan lai bang vo huong: cua so cu bi xoa")
        XCTAssertEqual(calc(e, "=LET(vung,OFFSET(S1:S3!A1#,1,0),LET(vung,S1:S3!A1#,SUM(vung:vung)))"), .number(46), "gan lai bang tran 3D truc tiep: ve duong neo")
        // Lỗi.
        XCTAssertEqual(calc(e, "=LET(vung,INDEX(S1:S3!A1#,3,1),SUM(vung:vung))"), .error("#REF!"), "INDEX hang 3 vuot luoi S2/S3: bien giu loi dau mut, ':' #REF! (lat 163)")
        XCTAssertEqual(calc(e, "=LET(vung,OFFSET(S1:S3!A1#,1,0,0,1),SUM(vung:vung))"), .error("#VALUE!"), "OFFSET cao 0: gia tri rang buoc loi lan ra")
        // Neo bị chặn / neo không tràn → lỗi lan nguyên vẹn.
        let e4 = spillEngine()
        e4.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e4, "=LET(vung,OFFSET(S1:S3!A1#,1,0),SUM(vung:vung))"), .error("#SPILL!"), "neo bi chan qua LET rang buoc OFFSET tran 3D")
        XCTAssertEqual(calc(e4, "=LET(vung,INDEX(S1:S3!A1#,1,1),SUM(vung:vung))"), .error("#SPILL!"), "neo bi chan qua LET rang buoc INDEX tran 3D")
        let e5 = spillEngine()
        e5.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e5, "=LET(vung,OFFSET(S1:S3!A1#,1,0),SUM(vung:vung))"), .error("#VALUE!"), "neo khong tran qua LET rang buoc OFFSET tran 3D")
        // Phụ thuộc: đổi công thức neo giữa thì tính lại theo.
        XCTAssertEqual(calc(e, "=LET(vung,OFFSET(S1:S3!A1#,1,0),SUM(vung:vung))"), .number(32), "truoc khi doi neo giua")
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(122), "sau khi doi neo giua: cua so tinh lai 122")
    }

    /// M7 lát 156: IF/CHOOSE (cùng IFS/SWITCH — cùng đường chọn nhánh)
    /// mà nhánh được chọn là OFFSET trên tràn 3D phải giữ cửa sổ đã dịch
    /// để dùng làm đầu mút `:` và qua LET/LAMBDA/OFFSET tiếp — đóng giới
    /// hạn đã biết của lát 155 (IF/CHOOSE qua OFFSET chưa giữ cửa sổ).
    /// Đầu mút `:` trực tiếp đã xanh từ lát 146–149 (chỉ khóa lại vài ca);
    /// phần đỏ là LET/LAMBDA ràng buộc, tên có công thức là IF/CHOOSE
    /// trên OFFSET, và OFFSET trực tiếp trên IF/CHOOSE trên OFFSET.
    /// Cửa sổ OFFSET(S1:S3!A1#,1,0) = 32 (7×2: S1 [2,3,∅], S2 [20,∅],
    /// S3 [3,4;∅,∅]); dịch tiếp 1 hàng = 3 (chỉ còn S1 A3 = 3).
    func testIfChooseOnOffsetOfThreeDSpillAsRangeEndpoint() throws {
        let e = spillEngine()
        // Đầu mút `:` trực tiếp qua IF/CHOOSE/IFS/SWITCH trên OFFSET (đã xanh từ lát 146–149).
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OFFSET(S1:S3!A1#,1,0),0):IF(TRUE,OFFSET(S1:S3!A1#,1,0),0))"), .number(32), "IF tren OFFSET 3D : IF tren OFFSET 3D: 2+3+20+3+4")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,OFFSET(S1:S3!A1#,1,0),0):CHOOSE(1,OFFSET(S1:S3!A1#,1,0),0))"), .number(32), "CHOOSE tren OFFSET 3D : CHOOSE tren OFFSET 3D")
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,OFFSET(S1:S3!A1#,1,0),TRUE,0):IFS(TRUE,OFFSET(S1:S3!A1#,1,0),TRUE,0))"), .number(32), "IFS tren OFFSET 3D : IFS tren OFFSET 3D")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1,OFFSET(S1:S3!A1#,1,0),0):SWITCH(1,1,OFFSET(S1:S3!A1#,1,0),0))"), .number(32), "SWITCH tren OFFSET 3D : SWITCH tren OFFSET 3D")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OFFSET(S1:S3!A1#,0,0,2,1),0):IF(TRUE,OFFSET(S1:S3!A1#,0,0,2,1),0))"), .number(37), "IF tren OFFSET 3D cao 2 rong 1 : chinh no: 3+30+4")
        XCTAssertEqual(cse(e, "=IF(TRUE,OFFSET(S1:S3!A1#,1,0),0):IF(TRUE,OFFSET(S1:S3!A1#,1,0),0)", "G1:H7"),
                       [.number(2), .empty, .number(3), .empty, .empty, .empty,
                        .number(20), .empty, .empty, .empty, .number(3), .number(4),
                        .empty, .empty],
                       "IF tren OFFSET 3D : IF tren OFFSET 3D qua CSE: dung luoi cua so 7x2")
        // Đầu mút `:` qua biến LET ràng buộc IF/CHOOSE/IFS/SWITCH trên OFFSET.
        XCTAssertEqual(calc(e, "=LET(vung,IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),SUM(vung:vung))"), .number(32), "LET rang buoc IF tren OFFSET tran 3D : LET")
        XCTAssertEqual(calc(e, "=LET(vung,IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),ROWS(vung:vung))"), .number(7), "LET rang buoc IF tren OFFSET tran 3D : 7 hang xep chong")
        XCTAssertEqual(calc(e, "=LET(vung,IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),COLUMNS(vung:vung))"), .number(2), "LET rang buoc IF tren OFFSET tran 3D : 2 cot")
        XCTAssertEqual(cse(e, "=LET(vung,IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),vung:vung)", "G1:H7"),
                       [.number(2), .empty, .number(3), .empty, .empty, .empty,
                        .number(20), .empty, .empty, .empty, .number(3), .number(4),
                        .empty, .empty],
                       "LET rang buoc IF tren OFFSET tran 3D : LET qua CSE: dung luoi cua so 7x2")
        XCTAssertEqual(calc(e, "=LET(vung,CHOOSE(1,OFFSET(S1:S3!A1#,1,0),0),SUM(vung:vung))"), .number(32), "LET rang buoc CHOOSE tren OFFSET tran 3D : LET")
        XCTAssertEqual(calc(e, "=LET(vung,IFS(TRUE,OFFSET(S1:S3!A1#,1,0),TRUE,0),SUM(vung:vung))"), .number(32), "LET rang buoc IFS tren OFFSET tran 3D : LET")
        XCTAssertEqual(calc(e, "=LET(vung,SWITCH(1,1,OFFSET(S1:S3!A1#,1,0),0),SUM(vung:vung))"), .number(32), "LET rang buoc SWITCH tren OFFSET tran 3D : LET")
        XCTAssertEqual(calc(e, "=LET(vung,IF(TRUE,OFFSET(S1:S3!A1#,0,0,2,1),0),SUM(vung:vung))"), .number(37), "LET rang buoc IF tren OFFSET tran 3D cao 2 rong 1 : LET")
        XCTAssertEqual(calc(e, "=LET(vung,IF(TRUE,INDEX(S1:S3!A1#,1,1),0),SUM(vung:vung))"), .number(12), "LET rang buoc IF tren INDEX tran 3D : LET: 1+10+1")
        XCTAssertEqual(calc(e, "=LET(vung,IF(FALSE,0,OFFSET(S1:S3!A1#,1,0)),SUM(vung:vung))"), .number(32), "LET rang buoc IF lay nhanh else la OFFSET tran 3D : LET")
        // Giá trị trực tiếp + OFFSET qua biến ràng buộc IF trên OFFSET.
        XCTAssertEqual(calc(e, "=LET(vung,IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),SUM(vung))"), .number(32), "LET rang buoc IF tren OFFSET tran 3D: gia tri truc tiep")
        XCTAssertEqual(calc(e, "=LET(vung,IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),SUM(OFFSET(vung,1,0)))"), .number(3), "OFFSET bien IF tren OFFSET tran 3D dich tiep 1 hang: chi con 3")
        XCTAssertEqual(calc(e, "=LET(vung,IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),SUM(OFFSET(vung,0,0)))"), .number(32), "OFFSET bien IF tren OFFSET tran 3D khong dich")
        // LAMBDA: tham số là IF/CHOOSE trên OFFSET.
        XCTAssertEqual(calc(e, "=LAMBDA(vung,SUM(vung:vung))(IF(TRUE,OFFSET(S1:S3!A1#,1,0),0))"), .number(32), "LAMBDA tham so IF tren OFFSET tran 3D : tham so")
        XCTAssertEqual(calc(e, "=LAMBDA(vung,SUM(OFFSET(vung,1,0)))(CHOOSE(1,OFFSET(S1:S3!A1#,1,0),0))"), .number(3), "LAMBDA tham so CHOOSE tren OFFSET tran 3D qua OFFSET")
        // Nối biến: LET trong LET, OFFSET trên biến cửa sổ qua IF.
        XCTAssertEqual(calc(e, "=LET(dich,IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),LET(dich2,dich,SUM(dich2:dich2)))"), .number(32), "LET long nhau: bien giu cua so cua bien IF tren OFFSET")
        XCTAssertEqual(calc(e, "=LET(dich,IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),LET(dich2,OFFSET(dich,1,0),SUM(dich2:dich2)))"), .number(3), "LET long nhau: OFFSET tren bien cua so qua IF dich tiep")
        // Gán lại xóa cửa sổ cũ.
        XCTAssertEqual(calc(e, "=LET(vung,IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),LET(vung,5,SUM(vung:vung)))"), .error("#VALUE!"), "gan lai bang vo huong: cua so IF tren OFFSET bi xoa")
        XCTAssertEqual(calc(e, "=LET(vung,IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),LET(vung,S1:S3!A1#,SUM(vung:vung)))"), .number(46), "gan lai bang tran 3D truc tiep: ve duong neo")
        // Tên có công thức là IF/CHOOSE trên OFFSET.
        let e2 = spillEngine()
        e2.defineNameExpression("ChonOff", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(S1:S3!A1#,1,0),0)"))
        e2.defineNameExpression("ChonOffCH", expr: try FormulaParser.parse("=CHOOSE(1,OFFSET(S1:S3!A1#,1,0),0)"))
        e2.defineNameExpression("ChonOffIX", expr: try FormulaParser.parse("=IF(TRUE,INDEX(S1:S3!A1#,1,1),0)"))
        XCTAssertEqual(calc(e2, "=SUM(ChonOff:ChonOff)"), .number(32), "ten IF tren OFFSET tran 3D : ten")
        XCTAssertEqual(calc(e2, "=SUM(ChonOffCH:ChonOffCH)"), .number(32), "ten CHOOSE tren OFFSET tran 3D : ten")
        XCTAssertEqual(calc(e2, "=LET(vung,ChonOff,SUM(vung:vung))"), .number(32), "LET rang buoc ten IF tren OFFSET tran 3D : LET")
        XCTAssertEqual(calc(e2, "=LET(vung,ChonOffCH,SUM(OFFSET(vung,1,0)))"), .number(3), "OFFSET bien ten CHOOSE tren OFFSET tran 3D dich 1 hang")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,1,0))"), .number(3), "OFFSET ten IF tren OFFSET tran 3D dich 1 hang")
        XCTAssertEqual(calc(e2, "=SUM(ChonOffIX:ChonOffIX)"), .number(12), "ten IF tren INDEX tran 3D : ten: 1+10+1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOffIX,1,0))"), .number(25), "OFFSET ten IF tren INDEX tran 3D dich 1 hang: 2+20+3")
        // OFFSET trực tiếp trên IF/CHOOSE/IFS/SWITCH trên OFFSET (và trên INDEX).
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),1,0))"), .number(3), "OFFSET tren IF tren OFFSET 3D dich 1 hang: chi con 3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1,OFFSET(S1:S3!A1#,1,0),0),1,0))"), .number(3), "OFFSET tren CHOOSE tren OFFSET 3D dich 1 hang")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),1,0):OFFSET(IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),1,0))"), .number(3), "OFFSET tren IF tren OFFSET 3D : chinh no")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IFS(TRUE,OFFSET(S1:S3!A1#,1,0),TRUE,0),1,0))"), .number(3), "OFFSET tren IFS tren OFFSET 3D dich 1 hang")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(SWITCH(1,1,OFFSET(S1:S3!A1#,1,0),0),1,0))"), .number(3), "OFFSET tren SWITCH tren OFFSET 3D dich 1 hang")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IF(TRUE,INDEX(S1:S3!A1#,1,1),0),1,0))"), .number(25), "OFFSET tren IF tren INDEX 3D dich 1 hang: 2+20+3")
    }

    /// Lỗi lan nguyên vẹn qua IF/CHOOSE trên OFFSET của tràn 3D.
    func testIfChooseOnOffsetOfThreeDSpillAsRangeEndpointErrors() throws {
        let e = spillEngine()
        // Nhánh FALSE / CHOOSE sai chỉ số → #VALUE! như đường thường.
        XCTAssertEqual(calc(e, "=LET(vung,IF(FALSE,OFFSET(S1:S3!A1#,1,0),0),SUM(vung:vung))"), .error("#VALUE!"), "LET rang buoc IF nhanh FALSE tren OFFSET lam dau mut ':'")
        XCTAssertEqual(calc(e, "=LET(vung,CHOOSE(2,OFFSET(S1:S3!A1#,1,0),0),SUM(vung:vung))"), .error("#VALUE!"), "LET rang buoc CHOOSE nhanh 0 tren OFFSET lam dau mut ':'")
        XCTAssertEqual(calc(e, "=LET(vung,CHOOSE(0,OFFSET(S1:S3!A1#,1,0),0),SUM(vung:vung))"), .error("#VALUE!"), "LET rang buoc CHOOSE chi so 0 tren OFFSET lam dau mut ':'")
        XCTAssertEqual(calc(e, "=LET(vung,IFS(FALSE,OFFSET(S1:S3!A1#,1,0),FALSE,0),SUM(vung:vung))"), .error("#N/A"), "LET rang buoc IFS khong dieu kien nao TRUE tren OFFSET")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IF(FALSE,OFFSET(S1:S3!A1#,1,0),0),1,0))"), .error("#VALUE!"), "OFFSET tren IF nhanh FALSE tren OFFSET")
        XCTAssertEqual(calc(e, "=SUM(IF(FALSE,OFFSET(S1:S3!A1#,1,0),0):IF(TRUE,OFFSET(S1:S3!A1#,1,0),0))"), .error("#VALUE!"), "IF nhanh FALSE tren OFFSET : IF nhanh TRUE tren OFFSET")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(2,OFFSET(S1:S3!A1#,1,0),0):CHOOSE(1,OFFSET(S1:S3!A1#,1,0),0))"), .error("#VALUE!"), "CHOOSE nhanh 0 tren OFFSET : CHOOSE nhanh 1 tren OFFSET")
        // Điều kiện lỗi lan nguyên vẹn.
        XCTAssertEqual(calc(e, "=LET(vung,IF(1/0,OFFSET(S1:S3!A1#,1,0),0),SUM(vung:vung))"), .error("#DIV/0!"), "LET rang buoc IF dieu kien #DIV/0! tren OFFSET")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IF(1/0,OFFSET(S1:S3!A1#,1,0),0),1,0))"), .error("#DIV/0!"), "OFFSET tren IF dieu kien #DIV/0! tren OFFSET")
        // Vòng tên IF trên OFFSET qua nhau → #REF!.
        let e4 = spillEngine()
        e4.defineNameExpression("ChonOA", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(ChonOB,1,0),0)"))
        e4.defineNameExpression("ChonOB", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(ChonOA,1,0),0)"))
        XCTAssertEqual(calc(e4, "=SUM(ChonOA:ChonOA)"), .error("#REF!"), "vong ten IF tren OFFSET tran 3D")
        // Neo bị chặn trên một sheet → #SPILL! lan qua cả LET, OFFSET, tên.
        let e2 = spillEngine()
        e2.setValue(.number(99), sheet: "S2", at: "A2")
        XCTAssertEqual(calc(e2, "=LET(vung,IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),SUM(vung:vung))"), .error("#SPILL!"), "neo bi chan qua LET rang buoc IF tren OFFSET tran 3D")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),1,0))"), .error("#SPILL!"), "neo bi chan qua OFFSET tren IF tren OFFSET tran 3D")
        e2.defineNameExpression("ChonOff", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(S1:S3!A1#,1,0),0)"))
        XCTAssertEqual(calc(e2, "=SUM(ChonOff:ChonOff)"), .error("#SPILL!"), "neo bi chan qua ten IF tren OFFSET tran 3D ':'")
        // Neo không tràn (hằng) → #VALUE!.
        let e3 = spillEngine()
        e3.setValue(.number(5), sheet: "S3", at: "A1")
        XCTAssertEqual(calc(e3, "=LET(vung,IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),SUM(vung:vung))"), .error("#VALUE!"), "neo khong tran qua LET rang buoc IF tren OFFSET tran 3D")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),1,0))"), .error("#VALUE!"), "neo khong tran qua OFFSET tren IF tren OFFSET tran 3D")
    }

    /// Đổi công thức neo trên sheet giữa → cửa sổ IF trên OFFSET tính lại theo.
    func testIfChooseOnOffsetOfThreeDSpillAsRangeEndpointDependency() {
        let e = spillEngine()
        XCTAssertEqual(calc(e, "=LET(vung,IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),SUM(vung:vung))"), .number(32), "truoc khi doi neo giua")
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(122), "sau khi doi neo giua: cua so IF tren OFFSET tinh lai 122")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),1,0))"), .number(3), "sau khi doi neo giua: OFFSET tren IF tren OFFSET dich tiep: chi con S1 A3 = 3")
    }

    /// M7 lát 157: OFFSET trên tên có công thức là IF/CHOOSE (cùng
    /// IFS/SWITCH — cùng đường chọn nhánh) trên OFFSET/INDEX của tràn 3D
    /// phải giữ cửa sổ đã dịch để dùng làm đầu mút `:` — đóng giới hạn
    /// đã biết của lát 156 (OFFSET qua tên-nhánh làm đầu mút `:` vẫn
    /// #VALUE!). Giá trị OFFSET(ChonOff,1,0) đã xanh từ lát 156 (= 3)
    /// nên đầu mút `:` của nó cũng phải = 3 — cửa sổ ChonOff (= 32) dịch
    /// thêm 1 hàng chỉ còn S1 A3 = 3; 32 là giá trị của ChonOff:ChonOff
    /// (dịch 1 hàng) và của hộp bao khi phối với ChonOff / OFFSET trực
    /// tiếp. Cửa sổ OFFSET(S1:S3!A1#,1,0) = 32 (7×2: S1 [2,3,∅], S2
    /// [20,∅], S3 [3,4;∅,∅]); dịch tiếp 1 hàng = 3 (chỉ còn S1 A3).
    func testOffsetOnNamedBranchFormulaOnThreeDSpillAsRangeEndpoint() throws {
        let e2 = spillEngine()
        e2.defineNameExpression("ChonOff", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(S1:S3!A1#,1,0),0)"))
        e2.defineNameExpression("ChonCh", expr: try FormulaParser.parse("=CHOOSE(1,OFFSET(S1:S3!A1#,1,0),0)"))
        e2.defineNameExpression("ChonIfs", expr: try FormulaParser.parse("=IFS(TRUE,OFFSET(S1:S3!A1#,1,0),TRUE,0)"))
        e2.defineNameExpression("ChonSw", expr: try FormulaParser.parse("=SWITCH(1,1,OFFSET(S1:S3!A1#,1,0),0)"))
        e2.defineNameExpression("ChonIx", expr: try FormulaParser.parse("=IF(TRUE,INDEX(S1:S3!A1#,1,1),0)"))
        // Giá trị OFFSET qua tên-nhánh đã xanh từ lát 156 — khóa lại.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,1,0))"), .number(3), "OFFSET ten IF tren OFFSET tran 3D dich 1 hang: chi con 3")
        // Cả hai đầu đều là OFFSET qua tên-nhánh.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,1,0):OFFSET(ChonOff,1,0))"), .number(3), "OFFSET(ChonOff,1,0):OFFSET(ChonOff,1,0): chi con S1 A3 = 3")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonCh,1,0):OFFSET(ChonCh,1,0))"), .number(3), "OFFSET(ChonCh,1,0):OFFSET(ChonCh,1,0)")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonIfs,1,0):OFFSET(ChonIfs,1,0))"), .number(3), "OFFSET(ChonIfs,1,0):OFFSET(ChonIfs,1,0)")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonSw,1,0):OFFSET(ChonSw,1,0))"), .number(3), "OFFSET(ChonSw,1,0):OFFSET(ChonSw,1,0)")
        XCTAssertEqual(calc(e2, "=ROWS(OFFSET(ChonOff,1,0):OFFSET(ChonOff,1,0))"), .number(7), "ROWS cua X:X: 3+2+2 hang xep chong")
        XCTAssertEqual(calc(e2, "=COLUMNS(OFFSET(ChonOff,1,0):OFFSET(ChonOff,1,0))"), .number(2), "COLUMNS cua X:X: 2 cot")
        XCTAssertEqual(cse(e2, "=OFFSET(ChonOff,1,0):OFFSET(ChonOff,1,0)", "G1:H7"),
                       [.number(3), .empty, .empty, .empty, .empty, .empty,
                        .empty, .empty, .empty, .empty, .empty, .empty,
                        .empty, .empty],
                       "OFFSET(ChonOff,1,0):OFFSET(ChonOff,1,0) qua CSE: dung luoi cua so 7x2")
        // Một đầu OFFSET qua tên-nhánh, một đầu là tên-nhánh / OFFSET trực tiếp / tràn trực tiếp.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,1,0):ChonOff)"), .number(32), "OFFSET(ChonOff,1,0):ChonOff: hop bao ve cua so 32")
        XCTAssertEqual(calc(e2, "=SUM(ChonOff:OFFSET(ChonOff,1,0))"), .number(32), "ChonOff:OFFSET(ChonOff,1,0)")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,1,0):OFFSET(S1:S3!A1#,1,0))"), .number(32), "OFFSET(ChonOff,1,0):OFFSET truc tiep")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S1:S3!A1#,1,0):OFFSET(ChonOff,1,0))"), .number(32), "OFFSET truc tiep:OFFSET(ChonOff,1,0)")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,1,0):S1:S3!A1#)"), .number(46), "OFFSET(ChonOff,1,0):tran truc tiep: hop bao ve toan tran 46")
        XCTAssertEqual(calc(e2, "=ROWS(OFFSET(ChonOff,1,0):S1:S3!A1#)"), .number(13), "ROWS hop bao voi tran truc tiep: 5+4+4")
        XCTAssertEqual(cse(e2, "=OFFSET(ChonOff,1,0):ChonOff", "G1:H10"),
                       [.number(2), .empty, .number(3), .empty, .empty, .empty,
                        .empty, .empty, .number(20), .empty, .empty, .empty,
                        .empty, .empty, .number(3), .number(4), .empty, .empty,
                        .empty, .empty],
                       "OFFSET(ChonOff,1,0):ChonOff qua CSE: dung luoi hop bao 10x2")
        // Tên-nhánh trên INDEX: cửa sổ INDEX dịch 1 hàng = 25.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonIx,1,0):OFFSET(ChonIx,1,0))"), .number(25), "OFFSET(ChonIx,1,0):OFFSET(ChonIx,1,0): 2+20+3")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonIx,1,0):ChonIx)"), .number(37), "OFFSET(ChonIx,1,0):ChonIx: hop bao 3+30+4")
        // OFFSET qua tên-nhánh có cao/rộng tường minh.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,0,0,2,1):OFFSET(ChonOff,0,0,2,1))"), .number(28), "OFFSET(ChonOff,0,0,2,1):chinh no: 2+3+20+3")
        // Qua biến LET/LAMBDA ràng buộc OFFSET qua tên-nhánh.
        XCTAssertEqual(calc(e2, "=LET(vung,OFFSET(ChonOff,1,0),SUM(vung:vung))"), .number(3), "LET rang buoc OFFSET(ChonOff,1,0) : LET")
        XCTAssertEqual(calc(e2, "=LET(vung,OFFSET(ChonOff,1,0),SUM(OFFSET(vung,1,0)))"), .number(0), "OFFSET bien OFFSET(ChonOff,1,0) dich tiep: het so")
        XCTAssertEqual(calc(e2, "=LET(vung,OFFSET(ChonOff,1,0),ROWS(vung:vung))"), .number(7), "LET rang buoc OFFSET(ChonOff,1,0) : 7 hang")
        XCTAssertEqual(calc(e2, "=LAMBDA(vung,SUM(vung:vung))(OFFSET(ChonOff,1,0))"), .number(3), "LAMBDA tham so OFFSET(ChonOff,1,0) : tham so")
        XCTAssertEqual(calc(e2, "=LAMBDA(vung,SUM(vung:vung))(OFFSET(ChonCh,1,0))"), .number(3), "LAMBDA tham so OFFSET(ChonCh,1,0) : tham so")
    }

    /// Lỗi lan nguyên vẹn qua OFFSET trên tên-nhánh của tràn 3D làm đầu mút ':'.
    func testOffsetOnNamedBranchFormulaOnThreeDSpillAsRangeEndpointErrors() throws {
        let e = spillEngine()
        e.defineNameExpression("ChonOffF", expr: try FormulaParser.parse("=IF(FALSE,OFFSET(S1:S3!A1#,1,0),0)"))
        e.defineNameExpression("ChonCh2", expr: try FormulaParser.parse("=CHOOSE(2,OFFSET(S1:S3!A1#,1,0),0)"))
        e.defineNameExpression("ChonCh0", expr: try FormulaParser.parse("=CHOOSE(0,OFFSET(S1:S3!A1#,1,0),0)"))
        e.defineNameExpression("ChonErr", expr: try FormulaParser.parse("=IF(1/0,OFFSET(S1:S3!A1#,1,0),0)"))
        // Nhánh FALSE / CHOOSE sai chỉ số → #VALUE! như đường thường.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(ChonOffF,1,0):OFFSET(ChonOffF,1,0))"), .error("#VALUE!"), "OFFSET ten IF nhanh FALSE tren OFFSET lam dau mut ':'")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(ChonCh2,1,0):OFFSET(ChonCh2,1,0))"), .error("#VALUE!"), "OFFSET ten CHOOSE nhanh 0 tren OFFSET lam dau mut ':'")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(ChonCh0,1,0):OFFSET(ChonCh0,1,0))"), .error("#VALUE!"), "OFFSET ten CHOOSE chi so 0 tren OFFSET lam dau mut ':'")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(ChonOffF,1,0):ChonOffF)"), .error("#VALUE!"), "OFFSET ten IF nhanh FALSE : ten IF nhanh FALSE")
        // Điều kiện lỗi lan nguyên vẹn.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(ChonErr,1,0):OFFSET(ChonErr,1,0))"), .error("#DIV/0!"), "OFFSET ten IF dieu kien #DIV/0! tren OFFSET lam dau mut ':'")
        // Vòng tên IF trên OFFSET qua nhau → #REF!.
        let e4 = spillEngine()
        e4.defineNameExpression("ChonOA", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(ChonOB,1,0),0)"))
        e4.defineNameExpression("ChonOB", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(ChonOA,1,0),0)"))
        XCTAssertEqual(calc(e4, "=SUM(OFFSET(ChonOA,1,0):OFFSET(ChonOA,1,0))"), .error("#REF!"), "vong ten IF tren OFFSET tran 3D qua OFFSET lam dau mut ':'")
        // Vòng tên OFFSET qua nhau vẫn #REF! (hồi quy lát 156 — nhánh mới không được reset nameDepth).
        let e5 = spillEngine()
        e5.defineNameExpression("DichA", expr: try FormulaParser.parse("=OFFSET(DichB2,1,0)"))
        e5.defineNameExpression("DichB2", expr: try FormulaParser.parse("=OFFSET(DichA,1,0)"))
        XCTAssertEqual(calc(e5, "=SUM(OFFSET(DichA,1,0):OFFSET(DichA,1,0))"), .error("#REF!"), "vong ten OFFSET qua nhau qua OFFSET lam dau mut ':'")
        // Neo bị chặn trên một sheet → #SPILL! lan qua cả hai đầu.
        let e2 = spillEngine()
        e2.setValue(.number(99), sheet: "S2", at: "A2")
        e2.defineNameExpression("ChonOff", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(S1:S3!A1#,1,0),0)"))
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,1,0):OFFSET(ChonOff,1,0))"), .error("#SPILL!"), "neo bi chan qua OFFSET ten IF tren OFFSET tran 3D ':'")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,1,0):ChonOff)"), .error("#SPILL!"), "neo bi chan qua OFFSET ten IF tren OFFSET : ten")
        // Neo không tràn (hằng) → #VALUE!.
        let e3 = spillEngine()
        e3.setValue(.number(5), sheet: "S3", at: "A1")
        e3.defineNameExpression("ChonOff", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(S1:S3!A1#,1,0),0)"))
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(ChonOff,1,0):OFFSET(ChonOff,1,0))"), .error("#VALUE!"), "neo khong tran qua OFFSET ten IF tren OFFSET tran 3D ':'")
    }

    /// Đổi công thức neo trên sheet giữa → cửa sổ OFFSET trên tên-nhánh tính lại theo.
    func testOffsetOnNamedBranchFormulaOnThreeDSpillAsRangeEndpointDependency() throws {
        let e = spillEngine()
        e.defineNameExpression("ChonOff", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(S1:S3!A1#,1,0),0)"))
        XCTAssertEqual(calc(e, "=SUM(OFFSET(ChonOff,1,0):ChonOff)"), .number(32), "truoc khi doi neo giua")
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(122), "sau khi doi neo giua: hop bao OFFSET(ChonOff,1,0):ChonOff tinh lai 122")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(ChonOff,1,0):OFFSET(ChonOff,1,0))"), .number(3), "sau khi doi neo giua: OFFSET(ChonOff,1,0):OFFSET(ChonOff,1,0) van 3")
    }

    /// M7 lát 158: OFFSET lồng nhau trên tên có công thức là IF/CHOOSE
    /// (cùng IFS/SWITCH — cùng đường chọn nhánh) trên OFFSET/INDEX của
    /// tràn 3D phải giữ cửa sổ đã dịch để làm giá trị và đầu mút `:` —
    /// đóng giới hạn đã biết của lát 157 (OFFSET(OFFSET(ChonOff,1,0),1,0)
    /// vẫn #VALUE! vì `flattenNestedThreeDSpillOffset` không theo được
    /// tên IF). Cửa sổ W1 = OFFSET(ChonOff,1,0) = 3 (chỉ còn S1 A3);
    /// W2 = OFFSET(W1,1,0) dịch thêm 1 hàng nên hết số (= 0, 7×2 toàn
    /// rỗng); dịch về -1 hàng thì trở lại cửa sổ ChonOff = 32.
    func testOffsetNestedOnNamedBranchFormulaOnThreeDSpillAsRangeEndpoint() throws {
        let e2 = spillEngine()
        e2.defineNameExpression("ChonOff", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(S1:S3!A1#,1,0),0)"))
        e2.defineNameExpression("ChonCh", expr: try FormulaParser.parse("=CHOOSE(1,OFFSET(S1:S3!A1#,1,0),0)"))
        e2.defineNameExpression("ChonIfs", expr: try FormulaParser.parse("=IFS(TRUE,OFFSET(S1:S3!A1#,1,0),TRUE,0)"))
        e2.defineNameExpression("ChonSw", expr: try FormulaParser.parse("=SWITCH(1,1,OFFSET(S1:S3!A1#,1,0),0)"))
        e2.defineNameExpression("ChonIx", expr: try FormulaParser.parse("=IF(TRUE,INDEX(S1:S3!A1#,1,1),0)"))
        // Giá trị OFFSET lồng nhau qua tên-nhánh (IF/CHOOSE/IFS/SWITCH).
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(ChonOff,1,0),1,0))"), .number(0), "OFFSET long nhau qua ten IF dich 2 hang: het so")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(ChonCh,1,0),1,0))"), .number(0), "OFFSET long nhau qua ten CHOOSE dich 2 hang")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(ChonIfs,1,0),1,0))"), .number(0), "OFFSET long nhau qua ten IFS dich 2 hang")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(ChonSw,1,0),1,0))"), .number(0), "OFFSET long nhau qua ten SWITCH dich 2 hang")
        // Cả hai đầu đều là OFFSET lồng nhau qua tên-nhánh.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(ChonOff,1,0),1,0):OFFSET(OFFSET(ChonOff,1,0),1,0))"), .number(0), "W2:W2: het so")
        XCTAssertEqual(calc(e2, "=ROWS(OFFSET(OFFSET(ChonOff,1,0),1,0):OFFSET(OFFSET(ChonOff,1,0),1,0))"), .number(7), "ROWS cua W2:W2: 3+2+2 hang xep chong")
        XCTAssertEqual(calc(e2, "=COLUMNS(OFFSET(OFFSET(ChonOff,1,0),1,0):OFFSET(OFFSET(ChonOff,1,0),1,0))"), .number(2), "COLUMNS cua W2:W2: 2 cot")
        XCTAssertEqual(cse(e2, "=OFFSET(OFFSET(ChonOff,1,0),1,0):OFFSET(OFFSET(ChonOff,1,0),1,0)", "G1:H7"),
                       [.empty, .empty, .empty, .empty, .empty, .empty,
                        .empty, .empty, .empty, .empty, .empty, .empty,
                        .empty, .empty],
                       "W2:W2 qua CSE: luoi 7x2 toan rong")
        // Một đầu OFFSET lồng nhau, một đầu là tên-nhánh / OFFSET trực tiếp / tràn trực tiếp.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(ChonOff,1,0),1,0):ChonOff)"), .number(32), "W2:ChonOff: hop bao ve cua so 32")
        XCTAssertEqual(calc(e2, "=SUM(ChonOff:OFFSET(OFFSET(ChonOff,1,0),1,0))"), .number(32), "ChonOff:W2")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(ChonOff,1,0),1,0):OFFSET(S1:S3!A1#,1,0))"), .number(32), "W2:OFFSET truc tiep")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(ChonOff,1,0),1,0):S1:S3!A1#)"), .number(46), "W2:tran truc tiep: hop bao ve toan tran 46")
        XCTAssertEqual(calc(e2, "=ROWS(OFFSET(OFFSET(ChonOff,1,0),1,0):S1:S3!A1#)"), .number(16), "ROWS hop bao voi tran truc tiep: 6+5+5")
        XCTAssertEqual(cse(e2, "=OFFSET(OFFSET(ChonOff,1,0),1,0):ChonOff", "G1:H13"),
                       [.number(2), .empty, .number(3), .empty, .empty, .empty,
                        .empty, .empty, .empty, .empty, .number(20), .empty,
                        .empty, .empty, .empty, .empty, .empty, .empty,
                        .number(3), .number(4), .empty, .empty, .empty, .empty,
                        .empty, .empty],
                       "W2:ChonOff qua CSE: dung luoi hop bao 13x2")
        // Tên-nhánh trên INDEX: OFFSET lồng nhau dịch tiếp từ ô A2 → A3.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(ChonIx,1,0),1,0))"), .number(3), "OFFSET long nhau qua ten IF tren INDEX: chi con S1 A3 = 3")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(ChonIx,1,0),1,0):OFFSET(OFFSET(ChonIx,1,0),1,0))"), .number(3), "W2ix:W2ix: 3")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(ChonIx,1,0),1,0):ChonIx)"), .number(40), "W2ix:ChonIx: hop bao 6+30+4")
        // Dịch về và cao/rộng tường minh.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(ChonOff,1,0),-1,0))"), .number(32), "OFFSET long nhau dich ve -1 hang: tro lai cua so 32")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(ChonOff,1,0),0,0,2,1))"), .number(3), "OFFSET long nhau cao 2 rong 1: S1 A3:A4 = 3")
        // Lồng ba tầng qua tên-nhánh và trực tiếp (trực tiếp đã xanh từ lát 144 — khóa lại).
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(OFFSET(ChonOff,1,0),1,0),1,0))"), .number(0), "OFFSET long 3 tang qua ten IF: het so")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(OFFSET(S1:S3!A1#,1,0),1,0),1,0))"), .number(0), "OFFSET long 3 tang truc tiep: het so")
        // Qua biến LET/LAMBDA ràng buộc OFFSET lồng nhau / OFFSET qua tên-nhánh.
        XCTAssertEqual(calc(e2, "=LET(vung,OFFSET(OFFSET(ChonOff,1,0),1,0),SUM(vung:vung))"), .number(0), "LET rang buoc OFFSET long nhau : LET")
        XCTAssertEqual(calc(e2, "=LET(vung,OFFSET(ChonOff,1,0),SUM(OFFSET(vung,1,0)))"), .number(0), "OFFSET bien OFFSET(ChonOff,1,0) dich tiep: het so")
        XCTAssertEqual(calc(e2, "=LAMBDA(vung,SUM(vung:vung))(OFFSET(OFFSET(ChonCh,1,0),1,0))"), .number(0), "LAMBDA tham so OFFSET long nhau qua ten CHOOSE")
    }

    /// Lỗi lan nguyên vẹn qua OFFSET lồng nhau trên tên-nhánh của tràn 3D.
    func testOffsetNestedOnNamedBranchFormulaOnThreeDSpillAsRangeEndpointErrors() throws {
        let e = spillEngine()
        e.defineNameExpression("ChonOffF", expr: try FormulaParser.parse("=IF(FALSE,OFFSET(S1:S3!A1#,1,0),0)"))
        e.defineNameExpression("ChonCh2", expr: try FormulaParser.parse("=CHOOSE(2,OFFSET(S1:S3!A1#,1,0),0)"))
        e.defineNameExpression("ChonErr", expr: try FormulaParser.parse("=IF(1/0,OFFSET(S1:S3!A1#,1,0),0)"))
        // Nhánh FALSE / CHOOSE sai chỉ số → #VALUE! như đường thường.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(ChonOffF,1,0),1,0))"), .error("#VALUE!"), "OFFSET long nhau ten IF nhanh FALSE tren OFFSET")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(ChonOffF,1,0),1,0):OFFSET(OFFSET(ChonOffF,1,0),1,0))"), .error("#VALUE!"), "OFFSET long nhau ten IF nhanh FALSE lam dau mut ':'")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(ChonCh2,1,0),1,0))"), .error("#VALUE!"), "OFFSET long nhau ten CHOOSE nhanh 0 tren OFFSET")
        // Điều kiện lỗi lan nguyên vẹn.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(ChonErr,1,0),1,0))"), .error("#DIV/0!"), "OFFSET long nhau ten IF dieu kien #DIV/0! tren OFFSET")
        // Vòng tên IF trên OFFSET qua nhau → #REF!.
        let e4 = spillEngine()
        e4.defineNameExpression("ChonOA", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(ChonOB,1,0),0)"))
        e4.defineNameExpression("ChonOB", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(ChonOA,1,0),0)"))
        XCTAssertEqual(calc(e4, "=SUM(OFFSET(OFFSET(ChonOA,1,0),1,0))"), .error("#REF!"), "vong ten IF tren OFFSET tran 3D qua OFFSET long nhau")
        // Vòng tên OFFSET qua nhau vẫn #REF! (hồi quy lát 156/157).
        let e5 = spillEngine()
        e5.defineNameExpression("DichA", expr: try FormulaParser.parse("=OFFSET(DichB2,1,0)"))
        e5.defineNameExpression("DichB2", expr: try FormulaParser.parse("=OFFSET(DichA,1,0)"))
        XCTAssertEqual(calc(e5, "=SUM(OFFSET(OFFSET(DichA,1,0),1,0))"), .error("#REF!"), "vong ten OFFSET qua nhau qua OFFSET long nhau")
        XCTAssertEqual(calc(e5, "=SUM(OFFSET(OFFSET(DichA,1,0),1,0):OFFSET(OFFSET(DichA,1,0),1,0))"), .error("#REF!"), "vong ten OFFSET qua nhau qua OFFSET long nhau lam dau mut ':'")
        // Neo bị chặn trên một sheet → #SPILL! lan qua cả giá trị lẫn đầu mút ':'.
        let e2 = spillEngine()
        e2.setValue(.number(99), sheet: "S2", at: "A2")
        e2.defineNameExpression("ChonOff", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(S1:S3!A1#,1,0),0)"))
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(ChonOff,1,0),1,0))"), .error("#SPILL!"), "neo bi chan qua OFFSET long nhau ten IF tren OFFSET tran 3D")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(ChonOff,1,0),1,0):OFFSET(OFFSET(ChonOff,1,0),1,0))"), .error("#SPILL!"), "neo bi chan qua OFFSET long nhau ten IF tren OFFSET tran 3D ':'")
        // Neo không tràn (hằng) → #VALUE!.
        let e3 = spillEngine()
        e3.setValue(.number(5), sheet: "S3", at: "A1")
        e3.defineNameExpression("ChonOff", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(S1:S3!A1#,1,0),0)"))
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(OFFSET(ChonOff,1,0),1,0))"), .error("#VALUE!"), "neo khong tran qua OFFSET long nhau ten IF tren OFFSET tran 3D")
        // Dịch khỏi bảng → #REF!: trong dịch -2 khỏi hàng 1, ngoài dịch quá cột cuối.
        let e6 = spillEngine()
        e6.defineNameExpression("ChonOff", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(S1:S3!A1#,1,0),0)"))
        XCTAssertEqual(calc(e6, "=SUM(OFFSET(OFFSET(ChonOff,-2,0),1,0))"), .error("#REF!"), "OFFSET trong dich -2 khoi bang qua OFFSET long nhau")
        XCTAssertEqual(calc(e6, "=SUM(OFFSET(OFFSET(ChonOff,1,0),0,16384))"), .error("#REF!"), "OFFSET long nhau dich qua cot cuoi")
        XCTAssertEqual(calc(e6, "=SUM(OFFSET(OFFSET(ChonOff,1,0),0,16384):OFFSET(OFFSET(ChonOff,1,0),0,16384))"), .error("#REF!"), "OFFSET long nhau dich qua cot cuoi lam dau mut ':'")
    }

    /// Đổi công thức neo trên sheet giữa → cửa sổ OFFSET lồng nhau tính lại theo.
    func testOffsetNestedOnNamedBranchFormulaOnThreeDSpillAsRangeEndpointDependency() throws {
        let e = spillEngine()
        e.defineNameExpression("ChonOff", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(S1:S3!A1#,1,0),0)"))
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(ChonOff,1,0),1,0):ChonOff)"), .number(32), "truoc khi doi neo giua")
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(122), "sau khi doi neo giua: hop bao W2:ChonOff tinh lai 122")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(ChonOff,1,0),1,0))"), .number(0), "sau khi doi neo giua: OFFSET long nhau van 0")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(ChonOff,1,0),-1,0))"), .number(122), "sau khi doi neo giua: OFFSET long nhau dich ve -1 hang = 122")
    }

    /// M7 lát 161: OFFSET với cao/rộng tường minh trên cửa sổ tên-nhánh
    /// (IF/CHOOSE trên INDEX/OFFSET của tràn 3D) — ĐÍNH CHÍNH kỳ vọng
    /// của lát 160: cao/rộng KHÔNG bị bỏ qua, mà áp cho TỪNG SHEET như
    /// đường trực tiếp trên tràn 3D (lát 138), không phải cho lưới xếp
    /// chồng như một khối. `SUM(OFFSET(ChonIxCol,0,0,3,1))` = 28 chứ
    /// không phải 5: mỗi sheet lấy 3 hàng × 1 cột của cửa sổ cột của
    /// nó (S1 2+3+∅ = 5, S2 20+∅+∅ = 20, S3 3+∅+∅ = 3); ca phân biệt
    /// là 1×1 = 25 (2+20+3 — khối sẽ cho 2, bỏ qua sẽ cho 32) và
    /// ROWS(cao 3) = 9 (3 hàng × 3 sheet — khối sẽ cho 3, bỏ qua 7).
    /// Kỳ vọng 5 của lát 160 sai vì coi cửa sổ 3D như mảng 2D thường;
    /// đường `:` với cao/rộng đã khóa đúng theo từng sheet từ lát 157
    /// (`OFFSET(ChonOff,0,0,2,1):...` = 28). Không sửa engine — chỉ
    /// khóa ngữ nghĩa đúng bằng test hồi quy (probe 2 lớp, 43 khẳng
    /// định, 0 lỗi sau khi sửa 3 kỳ vọng probe sai: 1×2 = 29 vì S3 có
    /// cột 2 = 4; tên Off1 bị đọc thành ô OFF1; 5 → 28/25/9).
    func testOffsetExplicitSizeOnNamedBranchWindowOfThreeDSpill() throws {
        let e2 = spillEngine()
        e2.defineNameExpression("ChonOff", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(S1:S3!A1#,1,0),0)"))
        e2.defineNameExpression("ChonIxCol", expr: try FormulaParser.parse("=IF(TRUE,INDEX(OFFSET(S1:S3!A1#,1,0),0,1),0)"))
        e2.defineNameExpression("ChonIxColCH", expr: try FormulaParser.parse("=CHOOSE(1,INDEX(OFFSET(S1:S3!A1#,1,0),0,1),0)"))
        e2.defineNameExpression("Dich3D", expr: try FormulaParser.parse("=OFFSET(S1:S3!A1#,1,0)"))
        // Cửa sổ gốc: ChonOff 7×2 = 32; ChonIxCol 7×1 = 28.
        XCTAssertEqual(calc(e2, "=SUM(ChonOff)"), .number(32), "cua so goc ChonOff")
        XCTAssertEqual(calc(e2, "=SUM(ChonIxCol)"), .number(28), "cua so goc ChonIxCol")
        // Trường hợp lát 160: cao 3 rộng 1 áp theo từng sheet = 28.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonIxCol,0,0,3,1))"), .number(28), "OFFSET(ChonIxCol,0,0,3,1): 5+20+3")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonIxColCH,0,0,3,1))"), .number(28), "OFFSET(ChonIxColCH,0,0,3,1)")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,0,0,3,1))"), .number(28), "OFFSET(ChonOff,0,0,3,1): 5+20+3")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,0,0,2,2))"), .number(32), "OFFSET(ChonOff,0,0,2,2): 5+20+7")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,0,0,7,2))"), .number(32), "OFFSET(ChonOff,0,0,7,2): toan cua so")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,0,0,1,2))"), .number(29), "OFFSET(ChonOff,0,0,1,2): 2+20+7")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,1,0,3,1))"), .number(3), "OFFSET(ChonOff,1,0,3,1): 3+0+0")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,0,0,5,1))"), .number(28), "OFFSET(ChonOff,0,0,5,1): cao vuot cua so moi sheet")
        // Ca phân biệt: 1×1 = 25 và ROWS(cao 3) = 9.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,0,0,1,1))"), .number(25), "OFFSET(ChonOff,0,0,1,1): 2+20+3")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonIxCol,0,0,1,1))"), .number(25), "OFFSET(ChonIxCol,0,0,1,1)")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonIxCol,0,0,2,1))"), .number(28), "OFFSET(ChonIxCol,0,0,2,1)")
        XCTAssertEqual(calc(e2, "=ROWS(OFFSET(ChonOff,0,0,3,1))"), .number(9), "ROWS OFFSET(ChonOff,0,0,3,1): 3 hang x 3 sheet")
        XCTAssertEqual(calc(e2, "=COLUMNS(OFFSET(ChonOff,0,0,3,1))"), .number(1), "COLUMNS OFFSET(ChonOff,0,0,3,1)")
        XCTAssertEqual(cse(e2, "=OFFSET(ChonOff,0,0,3,1)", "G1:G9"),
                       [.number(2), .number(3), .empty,
                        .number(20), .empty, .empty,
                        .number(3), .empty, .empty], "OFFSET(ChonOff,0,0,3,1) qua CSE: luoi 9x1 xep chong")
        // Viết trực tiếp (không qua tên) và qua LET: cùng đường.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(IF(TRUE,INDEX(OFFSET(S1:S3!A1#,1,0),0,1),0),0,0,3,1))"), .number(28), "OFFSET truc tiep tren IF/INDEX cot 3x1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(IF(TRUE,OFFSET(S1:S3!A1#,1,0),0),0,0,3,1))"), .number(28), "OFFSET truc tiep tren IF/OFFSET 3x1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(INDEX(S1:S3!A1#,0,1),0,0,3,1))"), .number(40), "OFFSET tren INDEX cot truc tiep 3x1: 6+30+4")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S1:S3!A1#,0,0,3,1))"), .number(40), "OFFSET truc tiep tran 3D 3x1: 6+30+4")
        XCTAssertEqual(calc(e2, "=LET(vung,ChonOff,SUM(OFFSET(vung,0,0,1,1)))"), .number(25), "OFFSET bien LET giu cua so 1x1")
        // Tên OFFSET trực tiếp trên tràn 3D (đường gộp lát 152).
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(Dich3D,0,0,1,1))"), .number(25), "OFFSET(Dich3D,0,0,1,1)")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(Dich3D,1,0,1,1))"), .number(3), "OFFSET(Dich3D,1,0,1,1)")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(Dich3D,0,0,3,1))"), .number(28), "OFFSET(Dich3D,0,0,3,1)")
        // Đầu mút `:` với cao/rộng tường minh.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,0,0,1,1):OFFSET(ChonOff,0,0,1,1))"), .number(25), "OFFSET(ChonOff,0,0,1,1):chinh no")
        XCTAssertEqual(calc(e2, "=ROWS(OFFSET(ChonOff,0,0,1,1):OFFSET(ChonOff,0,0,1,1))"), .number(3), "ROWS cua X:X 1x1: 1 hang x 3 sheet")
        XCTAssertEqual(calc(e2, "=COLUMNS(OFFSET(ChonOff,0,0,1,1):OFFSET(ChonOff,0,0,1,1))"), .number(1), "COLUMNS cua X:X 1x1")
        // Lỗi: cao/rộng 0 hoặc âm -> #VALUE!.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,0,0,0,1))"), .error("#VALUE!"), "OFFSET(ChonOff,0,0,0,1): cao 0")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,0,0,-1,1))"), .error("#VALUE!"), "OFFSET(ChonOff,0,0,-1,1): cao am")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(ChonOff,0,0,1,0))"), .error("#VALUE!"), "OFFSET(ChonOff,0,0,1,0): rong 0")
        // Tràn một sheet qua tên OFFSET (đường gộp lát 123).
        let e3 = spillEngine()
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e3.defineNameExpression("DichMot", expr: try FormulaParser.parse("=OFFSET(Data!D1#,1,0)"))
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(DichMot,0,0,1,1))"), .number(2), "OFFSET ten OFFSET 1 sheet 1x1")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(DichMot,0,0,2,1))"), .number(5), "OFFSET ten OFFSET 1 sheet 2x1")
    }

    /// M7 lát 159: INDEX lồng nhau trên tên có công thức là IF/CHOOSE
    /// (cùng IFS/SWITCH — cùng đường chọn nhánh) trên OFFSET/INDEX của
    /// tràn 3D phải giữ cửa sổ đã dịch để làm giá trị và đầu mút `:` —
    /// đối xứng với lát 158 (OFFSET lồng nhau qua tên-nhánh). Cửa sổ
    /// ChonOff = OFFSET(S1:S3!A1#,1,0) = 32 (7×2 xếp chồng: S1 [2,3,∅],
    /// S2 [20,∅], S3 [3,4;∅,∅]); INDEX lấy giá trị theo lưới xếp chồng
    /// (lát 134: hàng 4 = 20, hàng 6 cột 2 = 4), làm đầu mút `:` thì
    /// chọn (hàng, cột) trên từng sheet (lát 145: (1,1) mỗi sheet =
    /// 2+20+3 = 25, cột 1 = 28, hàng 1 = 2+20+3+4 = 29).
    func testIndexNestedOnNamedBranchFormulaOnThreeDSpillAsRangeEndpoint() throws {
        let e2 = spillEngine()
        e2.defineNameExpression("ChonOff", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(S1:S3!A1#,1,0),0)"))
        e2.defineNameExpression("ChonCh", expr: try FormulaParser.parse("=CHOOSE(1,OFFSET(S1:S3!A1#,1,0),0)"))
        e2.defineNameExpression("ChonIfs", expr: try FormulaParser.parse("=IFS(TRUE,OFFSET(S1:S3!A1#,1,0),TRUE,0)"))
        e2.defineNameExpression("ChonSw", expr: try FormulaParser.parse("=SWITCH(1,1,OFFSET(S1:S3!A1#,1,0),0)"))
        e2.defineNameExpression("ChonIx", expr: try FormulaParser.parse("=IF(TRUE,INDEX(S1:S3!A1#,1,1),0)"))
        // Giá trị INDEX qua tên-nhánh (IF/CHOOSE/IFS/SWITCH) — theo lưới xếp chồng.
        XCTAssertEqual(calc(e2, "=INDEX(ChonOff,1,1)"), .number(2), "INDEX ten IF tren OFFSET tran 3D (1,1): goc xep chong")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonOff,0,1))"), .number(28), "INDEX ten IF tren OFFSET tran 3D cot 1: 2+3+20+3")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonOff,1,0))"), .number(2), "INDEX ten IF tren OFFSET tran 3D hang 1: chi co 2")
        XCTAssertEqual(calc(e2, "=INDEX(ChonOff,4,1)"), .number(20), "INDEX ten IF tren OFFSET tran 3D (4,1): hang 4 xep chong = S2")
        XCTAssertEqual(calc(e2, "=INDEX(ChonOff,6,2)"), .number(4), "INDEX ten IF tren OFFSET tran 3D (6,2): hang 6 xep chong = S3")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonCh,1,1))"), .number(2), "INDEX ten CHOOSE tren OFFSET tran 3D (1,1)")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonIfs,0,1))"), .number(28), "INDEX ten IFS tren OFFSET tran 3D cot 1")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonSw,0,1))"), .number(28), "INDEX ten SWITCH tren OFFSET tran 3D cot 1: 2+3+20+3")
        XCTAssertEqual(calc(e2, "=ROWS(INDEX(ChonOff,0,1))"), .number(7), "ROWS INDEX ten IF tren OFFSET tran 3D cot 1: 7 hang")
        XCTAssertEqual(calc(e2, "=COLUMNS(INDEX(ChonOff,0,1))"), .number(1), "COLUMNS INDEX ten IF tren OFFSET tran 3D cot 1")
        XCTAssertEqual(calc(e2, "=ROWS(INDEX(ChonOff,1,0))"), .number(1), "ROWS INDEX ten IF tren OFFSET tran 3D hang 1")
        XCTAssertEqual(calc(e2, "=COLUMNS(INDEX(ChonOff,1,0))"), .number(2), "COLUMNS INDEX ten IF tren OFFSET tran 3D hang 1: 2 cot")
        XCTAssertEqual(cse(e2, "=INDEX(ChonOff,0,1)", "G1:G7"),
                       [.number(2), .number(3), .empty, .number(20), .empty, .number(3), .empty],
                       "INDEX ten IF tren OFFSET tran 3D cot 1 qua CSE: dung cot 1 xep chong")
        XCTAssertEqual(cse(e2, "=INDEX(ChonOff,1,0)", "G1:H1"),
                       [.number(2), .empty],
                       "INDEX ten IF tren OFFSET tran 3D hang 1 qua CSE: [2, trong]")
        // Giá trị INDEX lồng nhau qua tên-nhánh.
        XCTAssertEqual(calc(e2, "=INDEX(INDEX(ChonOff,0,1),1,1)"), .number(2), "INDEX long nhau qua ten IF: cot 1 roi (1,1)")
        XCTAssertEqual(calc(e2, "=INDEX(INDEX(ChonOff,1,0),1,1)"), .number(2), "INDEX long nhau qua ten IF: hang 1 roi (1,1)")
        XCTAssertEqual(calc(e2, "=INDEX(INDEX(ChonOff,1,1),1,1)"), .number(2), "INDEX long nhau qua ten IF: vo huong 2 roi (1,1)")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(INDEX(ChonOff,0,1),0,1))"), .number(28), "INDEX long nhau qua ten IF: cot 1 cua cot 1")
        XCTAssertEqual(calc(e2, "=INDEX(INDEX(ChonOff,0,1),4,1)"), .number(20), "INDEX long nhau qua ten IF: (4,1) cua cot 1 = S2")
        XCTAssertEqual(calc(e2, "=INDEX(INDEX(INDEX(ChonOff,0,1),1,1),1,1)"), .number(2), "INDEX long 3 tang qua ten IF")
        // Cả hai đầu đều là INDEX qua tên-nhánh.
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonOff,1,1):INDEX(ChonOff,1,1))"), .number(25), "INDEX(ChonOff,1,1):INDEX(ChonOff,1,1): 2+20+3")
        XCTAssertEqual(calc(e2, "=ROWS(INDEX(ChonOff,1,1):INDEX(ChonOff,1,1))"), .number(3), "ROWS cua X:X: 1 o moi sheet")
        XCTAssertEqual(calc(e2, "=COLUMNS(INDEX(ChonOff,1,1):INDEX(ChonOff,1,1))"), .number(1), "COLUMNS cua X:X: 1 cot")
        XCTAssertEqual(cse(e2, "=INDEX(ChonOff,1,1):INDEX(ChonOff,1,1)", "G1:G3"),
                       [.number(2), .number(20), .number(3)],
                       "INDEX(ChonOff,1,1):INDEX(ChonOff,1,1) qua CSE: [2,20,3]")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonOff,0,1):INDEX(ChonOff,0,1))"), .number(28), "INDEX(ChonOff,0,1):INDEX(ChonOff,0,1): cot 1")
        XCTAssertEqual(calc(e2, "=ROWS(INDEX(ChonOff,0,1):INDEX(ChonOff,0,1))"), .number(7), "ROWS cua cot 1:cot 1: 7 hang")
        XCTAssertEqual(calc(e2, "=COLUMNS(INDEX(ChonOff,0,1):INDEX(ChonOff,0,1))"), .number(1), "COLUMNS cua cot 1:cot 1")
        XCTAssertEqual(cse(e2, "=INDEX(ChonOff,0,1):INDEX(ChonOff,0,1)", "G1:G7"),
                       [.number(2), .number(3), .empty, .number(20), .empty, .number(3), .empty],
                       "INDEX(ChonOff,0,1):INDEX(ChonOff,0,1) qua CSE: dung cot 1")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonOff,1,0):INDEX(ChonOff,1,0))"), .number(29), "INDEX(ChonOff,1,0):INDEX(ChonOff,1,0): 2+20+3+4")
        XCTAssertEqual(calc(e2, "=ROWS(INDEX(ChonOff,1,0):INDEX(ChonOff,1,0))"), .number(3), "ROWS cua hang 1:hang 1: 3 sheet")
        XCTAssertEqual(calc(e2, "=COLUMNS(INDEX(ChonOff,1,0):INDEX(ChonOff,1,0))"), .number(2), "COLUMNS cua hang 1:hang 1: 2 cot")
        XCTAssertEqual(cse(e2, "=INDEX(ChonOff,1,0):INDEX(ChonOff,1,0)", "G1:H3"),
                       [.number(2), .empty, .number(20), .empty, .number(3), .number(4)],
                       "INDEX(ChonOff,1,0):INDEX(ChonOff,1,0) qua CSE: dung hang 1")
        // INDEX lồng nhau làm đầu mút `:`.
        XCTAssertEqual(calc(e2, "=SUM(INDEX(INDEX(ChonOff,0,1),1,1):INDEX(INDEX(ChonOff,0,1),1,1))"), .number(25), "INDEX(INDEX(ChonOff,0,1),1,1):chinh no: 2+20+3")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(INDEX(ChonOff,1,0),1,1):INDEX(INDEX(ChonOff,1,0),1,1))"), .number(25), "INDEX(INDEX(ChonOff,1,0),1,1):chinh no")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(INDEX(ChonOff,1,1),1,1):INDEX(INDEX(ChonOff,1,1),1,1))"), .number(25), "INDEX(INDEX(ChonOff,1,1),1,1):chinh no")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(INDEX(ChonOff,0,1),1,1):INDEX(ChonOff,1,1))"), .number(25), "INDEX long nhau:INDEX don qua ten IF")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(INDEX(ChonOff,0,1),0,1):INDEX(INDEX(ChonOff,0,1),0,1))"), .number(28), "INDEX(INDEX(ChonOff,0,1),0,1):chinh no: cot 1")
        // Một đầu INDEX qua tên-nhánh, một đầu là tên-nhánh / OFFSET trực tiếp / tràn trực tiếp.
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonOff,1,1):ChonOff)"), .number(32), "INDEX(ChonOff,1,1):ChonOff: hop bao ve cua so 32")
        XCTAssertEqual(calc(e2, "=SUM(ChonOff:INDEX(ChonOff,1,1))"), .number(32), "ChonOff:INDEX(ChonOff,1,1)")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonOff,1,1):OFFSET(S1:S3!A1#,1,0))"), .number(32), "INDEX(ChonOff,1,1):OFFSET truc tiep")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(S1:S3!A1#,1,0):INDEX(ChonOff,1,1))"), .number(32), "OFFSET truc tiep:INDEX(ChonOff,1,1)")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonOff,1,1):S1:S3!A1#)"), .number(46), "INDEX(ChonOff,1,1):tran truc tiep: hop bao ve toan tran 46")
        XCTAssertEqual(calc(e2, "=ROWS(INDEX(ChonOff,1,1):S1:S3!A1#)"), .number(7), "ROWS hop bao voi tran truc tiep: hop bao la chinh tran 3+2+2")
        XCTAssertEqual(cse(e2, "=INDEX(ChonOff,1,1):ChonOff", "G1:H7"),
                       [.number(2), .empty, .number(3), .empty, .empty, .empty,
                        .number(20), .empty, .empty, .empty, .number(3), .number(4),
                        .empty, .empty],
                       "INDEX(ChonOff,1,1):ChonOff qua CSE: dung luoi cua so 7x2")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonOff,1,1):INDEX(ChonOff,0,1))"), .number(28), "INDEX(ChonOff,1,1):INDEX(ChonOff,0,1): hop bao la cot 1: 2+3+20+3")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonOff,0,1):INDEX(ChonOff,1,0))"), .number(32), "INDEX(ChonOff,0,1):INDEX(ChonOff,1,0): hop bao ve cua so 32")
        // OFFSET trên INDEX qua tên-nhánh và INDEX trên OFFSET qua tên-nhánh.
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(INDEX(ChonOff,1,1),1,0))"), .number(3), "OFFSET tren INDEX ten IF tren OFFSET tran 3D dich 1 hang: chi con S1 A3 = 3")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(INDEX(ChonOff,1,1),1,0):OFFSET(INDEX(ChonOff,1,1),1,0))"), .number(3), "OFFSET(INDEX(ChonOff,1,1),1,0):chinh no")
        XCTAssertEqual(calc(e2, "=INDEX(OFFSET(ChonOff,1,0),1,1)"), .number(3), "INDEX tren OFFSET ten IF tren OFFSET tran 3D (1,1): chi con 3")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(OFFSET(ChonOff,1,0),1,1):INDEX(OFFSET(ChonOff,1,0),1,1))"), .number(3), "INDEX(OFFSET(ChonOff,1,0),1,1):chinh no")
        // Tên-nhánh trên INDEX: INDEX qua ChonIx (tên IF trên INDEX tràn 3D).
        XCTAssertEqual(calc(e2, "=INDEX(ChonIx,1,1)"), .number(1), "INDEX ten IF tren INDEX tran 3D (1,1): vo huong 1")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonIx,0,1))"), .number(1), "INDEX ten IF tren INDEX tran 3D cot 1: vo huong 1")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonIx,1,0))"), .number(1), "INDEX ten IF tren INDEX tran 3D hang 1: vo huong 1")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonIx,1,1):INDEX(ChonIx,1,1))"), .number(12), "INDEX(ChonIx,1,1):INDEX(ChonIx,1,1): 1+10+1")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(INDEX(ChonIx,1,1),1,1):INDEX(INDEX(ChonIx,1,1),1,1))"), .number(12), "INDEX long nhau qua ten IF tren INDEX: 1+10+1")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonIx,0,1):INDEX(ChonIx,0,1))"), .number(12), "INDEX(ChonIx,0,1):INDEX(ChonIx,0,1): 1+10+1")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonIx,1,0):INDEX(ChonIx,1,0))"), .number(12), "INDEX(ChonIx,1,0):INDEX(ChonIx,1,0): 1+10+1")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonIx,1,1):ChonIx)"), .number(12), "INDEX(ChonIx,1,1):ChonIx: 1+10+1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(INDEX(ChonIx,1,1),1,0))"), .number(25), "OFFSET tren INDEX ten IF tren INDEX tran 3D dich 1 hang: 2+20+3")
        // Qua biến LET/LAMBDA ràng buộc INDEX qua tên-nhánh / tên-nhánh.
        XCTAssertEqual(calc(e2, "=LET(vung,ChonOff,SUM(INDEX(vung,1,1)))"), .number(2), "LET rang buoc ten IF tren OFFSET tran 3D: INDEX bien (1,1)")
        XCTAssertEqual(calc(e2, "=LET(vung,ChonOff,SUM(INDEX(vung,0,1)))"), .number(28), "LET rang buoc ten IF tren OFFSET tran 3D: INDEX bien cot 1")
        XCTAssertEqual(calc(e2, "=LET(vung,ChonOff,SUM(INDEX(vung,1,0)))"), .number(2), "LET rang buoc ten IF tren OFFSET tran 3D: INDEX bien hang 1")
        XCTAssertEqual(calc(e2, "=LET(vung,ChonOff,SUM(INDEX(vung,1,1):INDEX(vung,1,1)))"), .number(25), "LET rang buoc ten IF tren OFFSET tran 3D: INDEX bien lam dau mut ':'")
        XCTAssertEqual(calc(e2, "=LET(vung,INDEX(ChonOff,1,1),SUM(vung:vung))"), .number(25), "LET rang buoc INDEX ten IF tren OFFSET tran 3D : LET: 2+20+3")
        XCTAssertEqual(calc(e2, "=LET(vung,INDEX(ChonOff,0,1),SUM(vung:vung))"), .number(28), "LET rang buoc INDEX ten IF tren OFFSET tran 3D cot 1 : LET")
        XCTAssertEqual(calc(e2, "=LET(vung,INDEX(ChonOff,1,0),SUM(vung:vung))"), .number(29), "LET rang buoc INDEX ten IF tren OFFSET tran 3D hang 1 : LET: 2+20+3+4")
        XCTAssertEqual(calc(e2, "=LET(vung,INDEX(ChonOff,1,1),SUM(INDEX(vung,1,1)))"), .number(2), "LET rang buoc INDEX ten IF: INDEX bien (1,1)")
        XCTAssertEqual(calc(e2, "=LET(vung,ChonOff,SUM(OFFSET(INDEX(vung,1,1),1,0)))"), .number(3), "OFFSET tren INDEX bien ten IF tren OFFSET tran 3D dich 1 hang")
        XCTAssertEqual(calc(e2, "=LAMBDA(vung,SUM(INDEX(vung,1,1)))(ChonOff)"), .number(2), "LAMBDA tham so ten IF tren OFFSET tran 3D: INDEX tham so (1,1)")
        XCTAssertEqual(calc(e2, "=LAMBDA(vung,SUM(vung:vung))(INDEX(ChonOff,1,1))"), .number(25), "LAMBDA tham so INDEX ten IF tren OFFSET tran 3D : tham so")
        XCTAssertEqual(calc(e2, "=LAMBDA(vung,SUM(INDEX(vung,0,1)))(ChonOff)"), .number(28), "LAMBDA tham so ten IF tren OFFSET tran 3D: INDEX tham so cot 1")
        XCTAssertEqual(calc(e2, "=LET(dich,ChonOff,LET(dich2,INDEX(dich,1,1),SUM(dich2:dich2)))"), .number(25), "LET long nhau: bien giu INDEX cua bien ten IF tren OFFSET")
        // Gán lại xóa cửa sổ cũ.
        XCTAssertEqual(calc(e2, "=LET(vung,INDEX(ChonOff,1,1),LET(vung,5,SUM(vung:vung)))"), .error("#VALUE!"), "gan lai bang vo huong: cua so INDEX ten IF bi xoa")
        XCTAssertEqual(calc(e2, "=LET(vung,INDEX(ChonOff,1,1),LET(vung,S1:S3!A1#,SUM(vung:vung)))"), .number(46), "gan lai bang tran 3D truc tiep: ve duong neo")
    }

    /// Lỗi lan nguyên vẹn qua INDEX lồng nhau trên tên-nhánh của tràn 3D.
    func testIndexNestedOnNamedBranchFormulaOnThreeDSpillAsRangeEndpointErrors() throws {
        let e = spillEngine()
        e.defineNameExpression("ChonOff", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(S1:S3!A1#,1,0),0)"))
        e.defineNameExpression("ChonOffF", expr: try FormulaParser.parse("=IF(FALSE,OFFSET(S1:S3!A1#,1,0),0)"))
        e.defineNameExpression("ChonCh2", expr: try FormulaParser.parse("=CHOOSE(2,OFFSET(S1:S3!A1#,1,0),0)"))
        e.defineNameExpression("ChonCh0", expr: try FormulaParser.parse("=CHOOSE(0,OFFSET(S1:S3!A1#,1,0),0)"))
        e.defineNameExpression("ChonErr", expr: try FormulaParser.parse("=IF(1/0,OFFSET(S1:S3!A1#,1,0),0)"))
        // Nhánh FALSE / CHOOSE sai chỉ số: giá trị là vô hướng 0 nên
        // INDEX(0,1,1) = 0 như Excel; làm đầu mút `:` thì #VALUE!.
        XCTAssertEqual(calc(e, "=INDEX(ChonOffF,1,1)"), .number(0), "INDEX ten IF nhanh FALSE tren OFFSET tran 3D: nhanh FALSE tra 0")
        XCTAssertEqual(calc(e, "=SUM(INDEX(ChonOffF,1,1):INDEX(ChonOffF,1,1))"), .error("#VALUE!"), "INDEX ten IF nhanh FALSE tren OFFSET lam dau mut ':'")
        XCTAssertEqual(calc(e, "=INDEX(ChonCh2,1,1)"), .number(0), "INDEX ten CHOOSE nhanh 0 tren OFFSET tran 3D: nhanh 0 tra 0")
        XCTAssertEqual(calc(e, "=SUM(INDEX(ChonCh2,1,1):INDEX(ChonCh2,1,1))"), .error("#VALUE!"), "INDEX ten CHOOSE nhanh 0 tren OFFSET lam dau mut ':'")
        XCTAssertEqual(calc(e, "=SUM(INDEX(ChonCh0,1,1):INDEX(ChonCh0,1,1))"), .error("#VALUE!"), "INDEX ten CHOOSE chi so 0 tren OFFSET lam dau mut ':'")
        // Điều kiện lỗi lan nguyên vẹn.
        XCTAssertEqual(calc(e, "=INDEX(ChonErr,1,1)"), .error("#DIV/0!"), "INDEX ten IF dieu kien #DIV/0! tren OFFSET tran 3D")
        XCTAssertEqual(calc(e, "=SUM(INDEX(ChonErr,1,1):INDEX(ChonErr,1,1))"), .error("#DIV/0!"), "INDEX ten IF dieu kien #DIV/0! tren OFFSET lam dau mut ':'")
        // Vượt lưới xếp chồng (giá trị) → #REF!.
        XCTAssertEqual(calc(e, "=INDEX(ChonOff,8,1)"), .error("#REF!"), "INDEX ten IF tren OFFSET tran 3D hang 8 vuot luoi xep chong 7 hang")
        XCTAssertEqual(calc(e, "=INDEX(ChonOff,1,3)"), .error("#REF!"), "INDEX ten IF tren OFFSET tran 3D cot 3 vuot luoi xep chong 2 cot")
        XCTAssertEqual(calc(e, "=INDEX(ChonOff,0,3)"), .error("#REF!"), "INDEX ten IF tren OFFSET tran 3D cot 0,3 vuot luoi")
        XCTAssertEqual(calc(e, "=INDEX(ChonOff,8,0)"), .error("#REF!"), "INDEX ten IF tren OFFSET tran 3D hang 8, cot 0 vuot luoi")
        // Vượt lưới một sheet (đầu mút `:` chọn theo từng sheet, lát 145) → #REF!.
        XCTAssertEqual(calc(e, "=SUM(INDEX(ChonOff,4,1):INDEX(ChonOff,4,1))"), .error("#REF!"), "INDEX ten IF tren OFFSET tran 3D hang 4 lam dau mut: vuot cua so S1 cao 3")
        XCTAssertEqual(calc(e, "=SUM(INDEX(ChonOff,1,2):INDEX(ChonOff,1,2))"), .error("#REF!"), "INDEX ten IF tren OFFSET tran 3D cot 2 lam dau mut: vuot cua so S1/S2 rong 1")
        XCTAssertEqual(calc(e, "=SUM(INDEX(ChonOff,1,1):INDEX(ChonOff,1,2))"), .error("#REF!"), "INDEX ten IF tren OFFSET tran 3D: mot dau vuot cot S1/S2")
        // Chỉ số âm → #VALUE!.
        XCTAssertEqual(calc(e, "=INDEX(ChonOff,-1,1)"), .error("#VALUE!"), "INDEX ten IF tren OFFSET tran 3D hang -1")
        XCTAssertEqual(calc(e, "=INDEX(ChonOff,1,-1)"), .error("#VALUE!"), "INDEX ten IF tren OFFSET tran 3D cot -1")
        XCTAssertEqual(calc(e, "=SUM(INDEX(ChonOff,-1,1):INDEX(ChonOff,-1,1))"), .error("#VALUE!"), "INDEX ten IF tren OFFSET tran 3D hang -1 lam dau mut ':'")
        // INDEX lồng nhau vượt lưới → #REF!.
        XCTAssertEqual(calc(e, "=INDEX(INDEX(ChonOff,0,1),8,1)"), .error("#REF!"), "INDEX long nhau qua ten IF: (8,1) vuot cot 1 cao 7")
        XCTAssertEqual(calc(e, "=SUM(INDEX(INDEX(ChonOff,0,1),8,1):INDEX(INDEX(ChonOff,0,1),8,1))"), .error("#REF!"), "INDEX long nhau qua ten IF vuot luoi lam dau mut ':'")
        // Vòng tên IF trên INDEX qua nhau → #REF!.
        let e4 = spillEngine()
        e4.defineNameExpression("ChonIA", expr: try FormulaParser.parse("=IF(TRUE,INDEX(ChonIB,1,1),0)"))
        e4.defineNameExpression("ChonIB", expr: try FormulaParser.parse("=IF(TRUE,INDEX(ChonIA,1,1),0)"))
        XCTAssertEqual(calc(e4, "=SUM(INDEX(ChonIA,1,1):INDEX(ChonIA,1,1))"), .error("#REF!"), "vong ten IF tren INDEX tran 3D qua INDEX lam dau mut ':'")
        XCTAssertEqual(calc(e4, "=INDEX(ChonIA,1,1)"), .error("#REF!"), "vong ten IF tren INDEX tran 3D qua INDEX lam gia tri")
        // Vòng tên IF trên OFFSET qua nhau vẫn #REF! (hồi quy lát 158).
        let e5 = spillEngine()
        e5.defineNameExpression("ChonOA", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(ChonOB,1,0),0)"))
        e5.defineNameExpression("ChonOB", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(ChonOA,1,0),0)"))
        XCTAssertEqual(calc(e5, "=SUM(INDEX(ChonOA,1,1):INDEX(ChonOA,1,1))"), .error("#REF!"), "vong ten IF tren OFFSET tran 3D qua INDEX lam dau mut ':'")
        // Neo bị chặn trên một sheet → #SPILL! lan qua cả giá trị lẫn đầu mút ':'.
        let e2 = spillEngine()
        e2.setValue(.number(99), sheet: "S2", at: "A2")
        e2.defineNameExpression("ChonOff", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(S1:S3!A1#,1,0),0)"))
        XCTAssertEqual(calc(e2, "=INDEX(ChonOff,1,1)"), .error("#SPILL!"), "neo bi chan qua INDEX ten IF tren OFFSET tran 3D")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(ChonOff,1,1):INDEX(ChonOff,1,1))"), .error("#SPILL!"), "neo bi chan qua INDEX ten IF tren OFFSET tran 3D ':'")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(INDEX(ChonOff,0,1),1,1):INDEX(INDEX(ChonOff,0,1),1,1))"), .error("#SPILL!"), "neo bi chan qua INDEX long nhau ten IF tren OFFSET tran 3D ':'")
        XCTAssertEqual(calc(e2, "=LET(vung,INDEX(ChonOff,1,1),SUM(vung:vung))"), .error("#SPILL!"), "neo bi chan qua LET rang buoc INDEX ten IF tren OFFSET tran 3D")
        // Neo không tràn (hằng) → #VALUE!.
        let e3 = spillEngine()
        e3.setValue(.number(5), sheet: "S3", at: "A1")
        e3.defineNameExpression("ChonOff", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(S1:S3!A1#,1,0),0)"))
        XCTAssertEqual(calc(e3, "=INDEX(ChonOff,1,1)"), .error("#VALUE!"), "neo khong tran qua INDEX ten IF tren OFFSET tran 3D")
        XCTAssertEqual(calc(e3, "=SUM(INDEX(ChonOff,1,1):INDEX(ChonOff,1,1))"), .error("#VALUE!"), "neo khong tran qua INDEX ten IF tren OFFSET tran 3D ':'")
        // Giới hạn đã biết (lát 155/158) ĐÃ ĐÓNG ở lát 163: INDEX vượt
        // lưới một sheet thì biến LET giữ lỗi đầu mút nên vung:vung cho
        // #REF! như tên trực tiếp, thay vì chỉ giữ vô hướng rồi #VALUE!.
        XCTAssertEqual(calc(e, "=LET(vung,INDEX(ChonOff,4,1),SUM(vung:vung))"), .error("#REF!"), "INDEX hang 4 vuot cua so S1: bien giu loi dau mut, ':' #REF! (lat 163)")
    }

    /// Đổi công thức neo trên sheet giữa → cửa sổ INDEX trên tên-nhánh tính lại theo.
    func testIndexNestedOnNamedBranchFormulaOnThreeDSpillAsRangeEndpointDependency() throws {
        let e = spillEngine()
        e.defineNameExpression("ChonOff", expr: try FormulaParser.parse("=IF(TRUE,OFFSET(S1:S3!A1#,1,0),0)"))
        XCTAssertEqual(calc(e, "=SUM(INDEX(ChonOff,1,1):ChonOff)"), .number(32), "truoc khi doi neo giua")
        e.setFormula("=SEQUENCE(2,1,100,10)", sheet: "S2", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "KQ", at: "Z99"), .number(122), "sau khi doi neo giua: hop bao INDEX(ChonOff,1,1):ChonOff tinh lai 122")
        XCTAssertEqual(calc(e, "=SUM(INDEX(ChonOff,1,1):INDEX(ChonOff,1,1))"), .number(115), "sau khi doi neo giua: INDEX(ChonOff,1,1):INDEX(ChonOff,1,1) = 2+110+3")
        XCTAssertEqual(calc(e, "=INDEX(ChonOff,1,1)"), .number(2), "sau khi doi neo giua: INDEX(ChonOff,1,1) gia tri van 2")
    }
}
