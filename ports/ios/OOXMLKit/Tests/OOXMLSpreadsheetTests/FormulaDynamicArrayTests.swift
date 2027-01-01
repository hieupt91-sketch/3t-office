import XCTest
@testable import OOXMLSpreadsheet

/// M7 lát 18: hàm mảng động TRANSPOSE + SEQUENCE (INBOX-MAC #17).
/// M7 lát 19: SORT + FILTER + UNIQUE (INBOX-MAC #17).
/// M7 lát 20: SORTBY (INBOX-MAC #17).
/// M7 lát 24: TAKE / DROP / CHOOSEROWS / CHOOSECOLS (INBOX-MAC #17).
/// M7 lát 25: TOCOL / TOROW / HSTACK / VSTACK (INBOX-MAC #17).
/// M7 lát 26: RANDARRAY / WRAPROWS / WRAPCOLS (INBOX-MAC #17).
/// M7 lát 27: TEXTSPLIT / TEXTBEFORE / TEXTAFTER (INBOX-MAC #17).
/// M7 lát 28: LAMBDA — giá trị hàm, gọi trực tiếp, qua LET, qua tên định nghĩa (đệ quy).
/// M7 lát 29: MAP / BYROW / BYCOL / SCAN / REDUCE / MAKEARRAY (INBOX-MAC #17).
/// M7 lát 34: MMULT / MUNIT (INBOX-MAC #17).
/// M7 lát 35: EXPAND (INBOX-MAC #17).
/// M7 lát 36: toán tử giao ngầm "@" (INBOX-MAC #17).
/// M7 lát 37: toán tử tràn "#" (INBOX-MAC #17).
/// M7 lát 38: GROUPBY (INBOX-MAC #17).
/// M7 lát 39: PIVOTBY (INBOX-MAC #17).
/// M7 lát 40: ARRAYTOTEXT / VALUETOTEXT (INBOX-MAC #17).
/// M7 lát 41: INDIRECT (INBOX-MAC #17).
/// M7 lát 42: MAXIFS / MINIFS / AVERAGEIFS (INBOX-MAC #17).
/// M7 lát 43: FREQUENCY (INBOX-MAC #17).
/// Giá trị kỳ vọng theo Excel: SEQUENCE cắt phần lẻ hàng/cột về nguyên,
/// TRANSPOSE đổi hàng ↔ cột, ô lỗi đi qua nguyên vẹn; SORT ổn định, rỗng
/// luôn cuối; FILTER cần bao_gồm logic đúng hình; UNIQUE so trùng không
/// phân biệt hoa/thường với chuỗi, theo giá trị với số; SORTBY sắp hàng
/// theo một hoặc nhiều cột khóa, thứ_tự chỉ nhận ±1.
final class FormulaDynamicArrayTests: XCTestCase {
    private func engine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        for (k, v) in ["A1": 1.0, "B1": 2.0, "A2": 3.0, "B2": 4.0] {
            e.setValue(.number(v), sheet: "Data", at: k)
        }
        return e
    }

    private func calc(_ e: FormulaEngine, _ formula: String, at: String = "Z99") -> CellValue {
        e.setFormula(formula, sheet: "Data", at: at)
        e.recalculate()
        return e.value(sheet: "Data", at: at)
    }

    /// Đặt công thức mảng (CSE) lên vùng rồi đọc toàn bộ giá trị theo thứ tự hàng.
    private func cse(_ e: FormulaEngine, _ formula: String, _ range: String) -> [CellValue] {
        let r = CellRange(range)!
        e.setArrayFormula(formula, sheet: "Data", range: r)
        e.recalculate()
        var out: [CellValue] = []
        for row in r.start.row...r.end.row {
            for col in r.start.column...r.end.column {
                out.append(e.value(sheet: "Data", at: CellReference(column: col, row: row).a1))
            }
        }
        return out
    }

    // MARK: TRANSPOSE

    func testTransposeRangeViaCSE() {
        let e = engine()
        XCTAssertEqual(cse(e, "=TRANSPOSE(A1:B2)", "D1:E2"),
                       [.number(1), .number(3), .number(2), .number(4)],
                       "2x2 chuyển vị: hàng 1 = 1,3; hàng 2 = 2,4")
    }

    func testTransposeRectangularRange() {
        let e = engine()
        e.setValue(.number(5), sheet: "Data", at: "C1")
        e.setValue(.number(6), sheet: "Data", at: "C2")
        XCTAssertEqual(cse(e, "=TRANSPOSE(A1:C2)", "D1:E3"),
                       [.number(1), .number(3), .number(2), .number(4), .number(5), .number(6)],
                       "2 hàng x 3 cột thành 3 hàng x 2 cột")
    }

    func testTransposeArrayConstant() {
        let e = engine()
        XCTAssertEqual(cse(e, "=TRANSPOSE({1,2;3,4})", "D1:E2"),
                       [.number(1), .number(3), .number(2), .number(4)])
    }

    func testTransposeSingleCell() {
        XCTAssertEqual(calc(engine(), "=TRANSPOSE(A1)"), .number(1), "ô đơn chuyển vị ra chính nó")
    }

    func testTransposeInSum() {
        XCTAssertEqual(calc(engine(), "=SUM(TRANSPOSE(A1:B2))"), .number(10), "1+2+3+4")
    }

    func testTransposeWrongArgCount() {
        let e = engine()
        XCTAssertEqual(calc(e, "=TRANSPOSE(A1:B2,A1)"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=TRANSPOSE()"), .error("#VALUE!"))
    }

    func testTransposePropagatesErrorCell() {
        let e = engine()
        e.setFormula("=1/0", sheet: "Data", at: "A1")
        XCTAssertEqual(calc(e, "=SUM(TRANSPOSE(A1:B2))"), .error("#DIV/0!"),
                       "ô lỗi trong vùng chuyển vị lan ra nguyên vẹn")
    }

    // MARK: SEQUENCE

    func testSequenceDefaults() {
        XCTAssertEqual(calc(engine(), "=SUM(SEQUENCE(3))"), .number(6), "1+2+3")
    }

    func testSequenceShapeAndStepViaCSE() {
        let e = engine()
        XCTAssertEqual(cse(e, "=SEQUENCE(2,3,10,5)", "D1:F2"),
                       [.number(10), .number(15), .number(20),
                        .number(25), .number(30), .number(35)],
                       "bắt đầu 10, bước 5, điền theo hàng")
    }

    func testSequenceFractionalStep() {
        let e = engine()
        XCTAssertEqual(cse(e, "=SEQUENCE(2,2,0,0.5)", "D1:E2"),
                       [.number(0), .number(0.5), .number(1), .number(1.5)])
    }

    func testSequenceTruncatesFractionalRows() {
        XCTAssertEqual(calc(engine(), "=SUM(SEQUENCE(2.9,1))"), .number(3),
                       "2.9 hàng cắt về 2: 1+2")
    }

    func testSequenceZeroOrNegativeIsValueError() {
        let e = engine()
        // M7 lat 431: SEQUENCE(0) la mang rong -> #CALC! nhu Excel
        // (khoa cu #VALUE! sua co chung cu; P1 cho Windows xac nhan).
        XCTAssertEqual(calc(e, "=SEQUENCE(0)"), .error("#CALC!"))
        XCTAssertEqual(calc(e, "=SEQUENCE(2,-1)"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=SEQUENCE(-3)"), .error("#VALUE!"))
    }

    func testSequenceTextArgIsValueError() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SEQUENCE(\"x\")"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=SEQUENCE(2,2,1,\"a\")"), .error("#VALUE!"))
    }

    func testSequenceTooManyArgsIsValueError() {
        XCTAssertEqual(calc(engine(), "=SEQUENCE(1,1,1,1,1)"), .error("#VALUE!"))
    }

    func testSequenceOversizeIsCalcError() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SEQUENCE(2000,2000)"), .error("#CALC!"),
                       "4.000.000 ô vượt giới hạn 1.000.000 phần tử")
        XCTAssertEqual(calc(e, "=SEQUENCE(1000000,2)"), .error("#CALC!"))
    }

    func testSequenceOverflowStepIsCalcError() {
        XCTAssertEqual(calc(engine(), "=SEQUENCE(3,1,1e308,1e308)"), .error("#CALC!"),
                       "bước làm tràn Double")
    }

    func testSequenceErrorArgPropagates() {
        let e = engine()
        e.setFormula("=1/0", sheet: "Data", at: "A1")
        XCTAssertEqual(calc(e, "=SEQUENCE(A1)"), .error("#DIV/0!"))
    }

    func testSequenceInSingleCellIsTopLeft() {
        // M7 lát 90: ô thường chứa mảng nhiều ô nhận phần tử góc trên-trái
        // (mỏ neo của mảng tràn), như Application.Evaluate của Excel 2016
        // (golden batch16: MMULT/MINVERSE/... so phần tử đầu) và Excel 365.
        // Trước đây trả #VALUE! (hành vi Excel 2016 không CSE).
        XCTAssertEqual(calc(engine(), "=SEQUENCE(2,2)"), .number(1),
                       "mảng nhiều ô ở ô thường → góc trên-trái")
    }

    // M7 lát 90: hàm mảng trong ô đơn → góc trên-trái (golden batch16).
    func testArrayFunctionInSingleCellIsTopLeft() {
        let e = engine()
        e.setValue(.number(1), sheet: "Data", at: "A1")
        e.setValue(.number(2), sheet: "Data", at: "B1")
        e.setValue(.number(3), sheet: "Data", at: "A2")
        e.setValue(.number(4), sheet: "Data", at: "B2")
        e.setValue(.number(5), sheet: "Data", at: "C1")
        e.setValue(.number(6), sheet: "Data", at: "D1")
        e.setValue(.number(7), sheet: "Data", at: "C2")
        e.setValue(.number(8), sheet: "Data", at: "D2")
        XCTAssertEqual(calc(e, "=MMULT(Data!A1:B2,Data!C1:D2)"), .number(19),
                       "MMULT 2x2: góc trên-trái 1*5+2*7")
        XCTAssertEqual(calc(e, "=TRANSPOSE(Data!A1:B2)"), .number(1), "chuyển vị: góc là A1")
        XCTAssertEqual(calc(e, "=MUNIT(3)"), .number(1), "ma trận đơn vị: góc là 1")
        if case .number(let d) = calc(e, "=MINVERSE(Data!A1:B2)") {
            XCTAssertEqual(d, -2, accuracy: 1e-12, "nghịch đảo: góc -2 (golden -1.9999999999999998)")
        } else {
            XCTFail("MINVERSE phải trả số ở ô đơn")
        }
        XCTAssertEqual(calc(e, "=SUM(MMULT(Data!A1:B2,Data!C1:D2))"), .number(134),
                       "SUM trên mảng vẫn dùng toàn bộ lưới, không chỉ góc")
    }

    // MARK: Kết hợp

    func testTransposeOfSequence() {
        let e = engine()
        XCTAssertEqual(cse(e, "=TRANSPOSE(SEQUENCE(2,3))", "D1:E3"),
                       [.number(1), .number(4), .number(2), .number(5), .number(3), .number(6)],
                       "SEQUENCE 2x3 chuyển vị thành 3x2")
    }

    func testSequenceInsideSumWithTranspose() {
        XCTAssertEqual(calc(engine(), "=SUM(TRANSPOSE(SEQUENCE(3,2)))"), .number(21),
                       "1..6 = 21, không phụ thuộc thứ tự chuyển vị")
    }

    // MARK: SORT (lát 19)

    /// Lưới 4x3 cho SORT/UNIQUE: hàng 1 và 3 trùng nhau hoàn toàn.
    private func gridEngine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        let rows: [(Double, String, Bool)] = [(3, "b", true), (1, "a", false), (3, "b", true), (2, "c", true)]
        for (i, r) in rows.enumerated() {
            let row = i + 1
            e.setValue(.number(r.0), sheet: "Data", at: "A\(row)")
            e.setValue(.string(r.1), sheet: "Data", at: "B\(row)")
            e.setValue(.bool(r.2), sheet: "Data", at: "C\(row)")
        }
        return e
    }

    func testSortAscendingByFirstColumnStable() {
        let e = gridEngine()
        XCTAssertEqual(cse(e, "=SORT(A1:C4)", "E1:G4"),
                       [.number(1), .string("a"), .bool(false),
                        .number(2), .string("c"), .bool(true),
                        .number(3), .string("b"), .bool(true),
                        .number(3), .string("b"), .bool(true)],
                       "tăng dần theo cột 1; hai hàng 3 giữ nguyên thứ tự (ổn định)")
    }

    func testSortDescendingByFirstColumn() {
        let e = gridEngine()
        XCTAssertEqual(cse(e, "=SORT(A1:C4,1,-1)", "E1:G4"),
                       [.number(3), .string("b"), .bool(true),
                        .number(3), .string("b"), .bool(true),
                        .number(2), .string("c"), .bool(true),
                        .number(1), .string("a"), .bool(false)])
    }

    func testSortByTextColumn() {
        let e = gridEngine()
        XCTAssertEqual(cse(e, "=SORT(A1:C4,2)", "E1:G4"),
                       [.number(1), .string("a"), .bool(false),
                        .number(3), .string("b"), .bool(true),
                        .number(3), .string("b"), .bool(true),
                        .number(2), .string("c"), .bool(true)],
                       "sắp theo cột chuỗi: a < b < c")
    }

    func testSortByColumn() {
        let e = FormulaEngine()
        e.addSheet("Data")
        for (k, v) in ["A1": 3.0, "B1": 1.0, "C1": 2.0] {
            e.setValue(.number(v), sheet: "Data", at: k)
        }
        for (k, v) in ["A2": "c", "B2": "a", "C2": "b"] {
            e.setValue(.string(v), sheet: "Data", at: k)
        }
        XCTAssertEqual(cse(e, "=SORT(A1:C2,1,1,TRUE)", "E1:G2"),
                       [.number(1), .number(2), .number(3), .string("a"), .string("b"), .string("c")],
                       "theo_cột=TRUE: sắp cột theo hàng khóa 1 (đọc theo hàng: 1,2,3 / a,b,c)")
    }

    func testSortBlanksAlwaysLast() {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.setValue(.number(2), sheet: "Data", at: "A1")
        e.setValue(.string("x"), sheet: "Data", at: "B1")
        e.setValue(.string("y"), sheet: "Data", at: "B2")
        e.setValue(.number(1), sheet: "Data", at: "A3")
        e.setValue(.string("z"), sheet: "Data", at: "B3")
        XCTAssertEqual(cse(e, "=SORT(A1:B3)", "D1:E3"),
                       [.number(1), .string("z"), .number(2), .string("x"), .empty, .string("y")],
                       "tăng dần: rỗng cuối")
        XCTAssertEqual(cse(e, "=SORT(A1:B3,1,-1)", "D1:E3"),
                       [.number(2), .string("x"), .number(1), .string("z"), .empty, .string("y")],
                       "giảm dần: rỗng vẫn cuối")
    }

    func testSortBadArgsAreValueError() {
        let e = gridEngine()
        XCTAssertEqual(calc(e, "=SORT(A1:C4,5)"), .error("#VALUE!"), "chỉ mục vượt số cột")
        XCTAssertEqual(calc(e, "=SORT(A1:C4,0)"), .error("#VALUE!"), "chỉ mục 0")
        XCTAssertEqual(calc(e, "=SORT(A1:C4,1,2)"), .error("#VALUE!"), "thứ tự khác ±1")
        XCTAssertEqual(calc(e, "=SORT(A1:C4,1.5)"), .error("#VALUE!"), "chỉ mục không nguyên")
        XCTAssertEqual(calc(e, "=SORT(A1:C4,\"x\")"), .error("#VALUE!"), "chỉ mục không phải số")
    }

    func testSortInsideSum() {
        XCTAssertEqual(calc(engine(), "=SUM(SORT(A1:B2))"), .number(10), "1+2+3+4")
    }

    // MARK: FILTER (lát 19)

    /// A1:B4 dữ liệu, D1:D4 cờ lọc.
    private func filterEngine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        for (i, v) in [(10.0, "a"), (20.0, "b"), (30.0, "c"), (40.0, "d")].enumerated() {
            e.setValue(.number(v.0), sheet: "Data", at: "A\(i + 1)")
            e.setValue(.string(v.1), sheet: "Data", at: "B\(i + 1)")
        }
        for (i, f) in [true, false, true, false].enumerated() {
            e.setValue(.bool(f), sheet: "Data", at: "D\(i + 1)")
        }
        return e
    }

    func testFilterRowsByBooleanColumn() {
        let e = filterEngine()
        XCTAssertEqual(cse(e, "=FILTER(A1:B4,D1:D4)", "F1:G2"),
                       [.number(10), .string("a"), .number(30), .string("c")])
    }

    func testFilterNoMatchIsCalcError() {
        let e = filterEngine()
        for i in 1...4 { e.setValue(.bool(false), sheet: "Data", at: "D\(i)") }
        XCTAssertEqual(calc(e, "=FILTER(A1:B4,D1:D4)"), .error("#CALC!"),
                       "không còn hàng nào và không có nếu_rỗng")
    }

    func testFilterNoMatchUsesIfEmpty() {
        let e = filterEngine()
        for i in 1...4 { e.setValue(.bool(false), sheet: "Data", at: "D\(i)") }
        XCTAssertEqual(calc(e, "=FILTER(A1:B4,D1:D4,\"none\")"), .string("none"))
    }

    func testFilterColumnsByBooleanRow() {
        let e = filterEngine()
        e.setValue(.bool(true), sheet: "Data", at: "E1")
        e.setValue(.bool(false), sheet: "Data", at: "F1")
        XCTAssertEqual(cse(e, "=FILTER(A1:B2,E1:F1)", "H1:H2"),
                       [.number(10), .number(20)],
                       "bao_gồm là hàng logic → giữ cột A (10, 20)")
    }

    func testFilterNumericIncludeCoercesTextIsValueError() {
        // M7 lat 428 sua khoa cu: Excel nhan include so (tich hai so
        // sanh (a<>x)*(a<>"") ra 0/1 la mau dung pho bien): khac 0
        // = TRUE, 0/trong = FALSE; chu trong include moi #VALUE!.
        let e = filterEngine()
        e.setValue(.number(1), sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=FILTER(A1:B4,D1:D4)"), .number(10),
                       "include so 1 giu hang 1, trong bo hang con lai")
        e.setValue(.string("x"), sheet: "Data", at: "D2")
        XCTAssertEqual(calc(e, "=FILTER(A1:B4,D1:D4)"), .error("#VALUE!"),
                       "chu trong include -> #VALUE!")
    }

    func testFilterWrongShapeIncludeIsValueError() {
        let e = filterEngine()
        XCTAssertEqual(calc(e, "=FILTER(A1:B4,D1:D3)"), .error("#VALUE!"),
                       "bao_gồm 3 hàng, mảng 4 hàng")
        XCTAssertEqual(calc(e, "=FILTER(A1:B4,D1:E4)"), .error("#VALUE!"),
                       "bao_gồm 2D cùng hình nhưng không phải 1 hàng/1 cột")
    }

    func testFilterErrorIncludePropagates() {
        let e = filterEngine()
        e.setFormula("=1/0", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=FILTER(A1:B4,D1:D4)"), .error("#DIV/0!"))
    }

    func testFilterKeepsErrorCells() {
        let e = filterEngine()
        e.setFormula("=1/0", sheet: "Data", at: "A1")
        XCTAssertEqual(cse(e, "=FILTER(A1:B2,D1:D2)", "F1:G1"),
                       [.error("#DIV/0!"), .string("a")],
                       "ô lỗi trong mảng lọc đi qua nguyên vẹn")
    }

    func testFilterInsideSum() {
        XCTAssertEqual(calc(filterEngine(), "=SUM(FILTER(A1:A4,D1:D4))"), .number(40), "10+30")
    }

    // MARK: UNIQUE (lát 19)

    func testUniqueRowsKeepsFirstOccurrence() {
        let e = gridEngine()
        XCTAssertEqual(cse(e, "=UNIQUE(A1:C4)", "E1:G3"),
                       [.number(3), .string("b"), .bool(true),
                        .number(1), .string("a"), .bool(false),
                        .number(2), .string("c"), .bool(true)],
                       "hàng 3 trùng hàng 1 nên bị bỏ")
    }

    func testUniqueExactlyOnce() {
        let e = gridEngine()
        XCTAssertEqual(cse(e, "=UNIQUE(A1:C4,FALSE,TRUE)", "E1:G2"),
                       [.number(1), .string("a"), .bool(false),
                        .number(2), .string("c"), .bool(true)],
                       "chỉ giữ hàng xuất hiện đúng một lần")
    }

    func testUniqueByColumn() {
        let e = FormulaEngine()
        e.addSheet("Data")
        for (k, v) in ["A1": 1.0, "B1": 2.0, "C1": 1.0] {
            e.setValue(.number(v), sheet: "Data", at: k)
        }
        for (k, v) in ["A2": "x", "B2": "y", "C2": "x"] {
            e.setValue(.string(v), sheet: "Data", at: k)
        }
        XCTAssertEqual(cse(e, "=UNIQUE(A1:C2,TRUE)", "E1:F2"),
                       [.number(1), .number(2), .string("x"), .string("y")],
                       "cột 3 trùng cột 1 nên bị bỏ (đọc theo hàng: 1,2 / x,y)")
    }

    func testUniqueTextCaseInsensitive() {
        let e = FormulaEngine()
        e.addSheet("Data")
        for (i, v) in ["An", "an", "Binh"].enumerated() {
            e.setValue(.string(v), sheet: "Data", at: "A\(i + 1)")
        }
        XCTAssertEqual(cse(e, "=UNIQUE(A1:A3)", "C1:C2"),
                       [.string("An"), .string("Binh")],
                       "\"an\" trùng \"An\"")
    }

    func testUniqueNumbersAndEmpty() {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.setValue(.number(1), sheet: "Data", at: "A2")
        e.setValue(.number(0), sheet: "Data", at: "A4")
        XCTAssertEqual(cse(e, "=UNIQUE(A1:A4)", "C1:C3"),
                       [.empty, .number(1), .number(0)],
                       "rỗng trùng rỗng; 0 khác rỗng nên giữ lại")
        let e2 = FormulaEngine()
        e2.addSheet("Data")
        e2.setValue(.number(0), sheet: "Data", at: "A1")
        e2.setValue(.number(-0.0), sheet: "Data", at: "A2")
        e2.setValue(.number(1), sheet: "Data", at: "A3")
        XCTAssertEqual(cse(e2, "=UNIQUE(A1:A3)", "C1:C2"),
                       [.number(0), .number(1)], "-0 trùng 0")
    }

    func testUniqueBadArgsAreValueError() {
        let e = gridEngine()
        XCTAssertEqual(calc(e, "=UNIQUE(A1:C4,1,2,3)"), .error("#VALUE!"), "thừa đối số")
        XCTAssertEqual(calc(e, "=UNIQUE(A1:C4,\"x\")"), .error("#VALUE!"), "theo_cột không phải logic")
    }

    // MARK: SORTBY (lát 20)

    /// A1:C4 như gridEngine; D1:D4 khóa số, E1:E4 khóa chuỗi.
    private func sortByEngine() -> FormulaEngine {
        let e = gridEngine()
        for (i, v) in [20.0, 10.0, 30.0, 40.0].enumerated() {
            e.setValue(.number(v), sheet: "Data", at: "D\(i + 1)")
        }
        for (i, v) in ["b", "a", "d", "c"].enumerated() {
            e.setValue(.string(v), sheet: "Data", at: "E\(i + 1)")
        }
        return e
    }

    func testSortBySingleKeyAscending() {
        let e = sortByEngine()
        XCTAssertEqual(cse(e, "=SORTBY(A1:C4,D1:D4)", "G1:I4"),
                       [.number(1), .string("a"), .bool(false),
                        .number(3), .string("b"), .bool(true),
                        .number(3), .string("b"), .bool(true),
                        .number(2), .string("c"), .bool(true)],
                       "khóa D tăng: 10,20,30,40 → hàng 2,1,3,4")
    }

    func testSortBySingleKeyDescending() {
        let e = sortByEngine()
        XCTAssertEqual(cse(e, "=SORTBY(A1:C4,D1:D4,-1)", "G1:I4"),
                       [.number(2), .string("c"), .bool(true),
                        .number(3), .string("b"), .bool(true),
                        .number(3), .string("b"), .bool(true),
                        .number(1), .string("a"), .bool(false)],
                       "khóa D giảm: 40,30,20,10 → hàng 4,3,1,2")
    }

    func testSortByTwoKeys() {
        let e = sortByEngine()
        // Khóa 1: D theo cặp bằng nhau (20,20 / 10,10...) — dùng khóa mới:
        // ghi đè D thành 2,2,1,1 để khóa 1 có hòa, khóa 2 (E) phá hòa.
        for (i, v) in [2.0, 2.0, 1.0, 1.0].enumerated() {
            e.setValue(.number(v), sheet: "Data", at: "D\(i + 1)")
        }
        XCTAssertEqual(cse(e, "=SORTBY(A1:C4,D1:D4,1,E1:E4,1)", "G1:I4"),
                       [.number(2), .string("c"), .bool(true),
                        .number(3), .string("b"), .bool(true),
                        .number(1), .string("a"), .bool(false),
                        .number(3), .string("b"), .bool(true)],
                       "D tăng rồi E tăng: nhóm D=1 (c<d) → hàng 4,3; nhóm D=2 (a<b) → hàng 2,1")
    }

    func testSortByMixedOrders() {
        let e = sortByEngine()
        for (i, v) in [2.0, 2.0, 1.0, 1.0].enumerated() {
            e.setValue(.number(v), sheet: "Data", at: "D\(i + 1)")
        }
        XCTAssertEqual(cse(e, "=SORTBY(A1:C4,D1:D4,1,E1:E4,-1)", "G1:I4"),
                       [.number(3), .string("b"), .bool(true),
                        .number(2), .string("c"), .bool(true),
                        .number(3), .string("b"), .bool(true),
                        .number(1), .string("a"), .bool(false)],
                       "D tăng, E giảm: nhóm D=1 (d>c) → hàng 3,4; nhóm D=2 (b>a) → hàng 1,2")
    }

    func testSortBySecondKeyDefaultOrder() {
        let e = sortByEngine()
        for (i, v) in [2.0, 2.0, 1.0, 1.0].enumerated() {
            e.setValue(.number(v), sheet: "Data", at: "D\(i + 1)")
        }
        XCTAssertEqual(cse(e, "=SORTBY(A1:C4,D1:D4,1,E1:E4)", "G1:I4"),
                       [.number(2), .string("c"), .bool(true),
                        .number(3), .string("b"), .bool(true),
                        .number(1), .string("a"), .bool(false),
                        .number(3), .string("b"), .bool(true)],
                       "thứ_tự cặp cuối bỏ được, mặc định tăng")
    }

    func testSortByStableOnEqualKeys() {
        let e = sortByEngine()
        for i in 1...4 { e.setValue(.number(5), sheet: "Data", at: "D\(i)") }
        XCTAssertEqual(cse(e, "=SORTBY(A1:C4,D1:D4)", "G1:I4"),
                       [.number(3), .string("b"), .bool(true),
                        .number(1), .string("a"), .bool(false),
                        .number(3), .string("b"), .bool(true),
                        .number(2), .string("c"), .bool(true)],
                       "khóa bằng nhau hết → giữ nguyên thứ tự hàng")
    }

    func testSortByBlanksAlwaysLast() {
        let e = gridEngine()
        e.setValue(.number(2), sheet: "Data", at: "D2")
        e.setValue(.number(1), sheet: "Data", at: "D3")
        XCTAssertEqual(cse(e, "=SORTBY(A1:C4,D1:D4)", "G1:I4"),
                       [.number(3), .string("b"), .bool(true),
                        .number(1), .string("a"), .bool(false),
                        .number(3), .string("b"), .bool(true),
                        .number(2), .string("c"), .bool(true)],
                       "khóa tăng: 1,2 rồi rỗng (hàng 1,4 giữ thứ tự)")
        XCTAssertEqual(cse(e, "=SORTBY(A1:C4,D1:D4,-1)", "G1:I4"),
                       [.number(1), .string("a"), .bool(false),
                        .number(3), .string("b"), .bool(true),
                        .number(3), .string("b"), .bool(true),
                        .number(2), .string("c"), .bool(true)],
                       "khóa giảm: 2,1 rồi rỗng vẫn cuối")
    }

    func testSortByBadArgsAreValueError() {
        let e = sortByEngine()
        XCTAssertEqual(calc(e, "=SORTBY(A1:C4)"), .error("#VALUE!"), "thiếu theo_mảng")
        XCTAssertEqual(calc(e, "=SORTBY(A1:C4,D1:D3)"), .error("#VALUE!"), "khóa 3 hàng, mảng 4 hàng")
        XCTAssertEqual(calc(e, "=SORTBY(A1:C4,D1:E4)"), .error("#VALUE!"), "khóa 2 cột, không phải cột đơn")
        XCTAssertEqual(calc(e, "=SORTBY(A1:C4,D1:G1)"), .error("#VALUE!"), "khóa là hàng ngang 1x4")
        XCTAssertEqual(calc(e, "=SORTBY(A1:C4,D1:D4,2)"), .error("#VALUE!"), "thứ_tự khác ±1")
        XCTAssertEqual(calc(e, "=SORTBY(A1:C4,D1:D4,\"x\")"), .error("#VALUE!"), "thứ_tự không phải số")
        XCTAssertEqual(calc(e, "=SORTBY(A1:C4,D1:D4,1,E1:E4,0)"), .error("#VALUE!"), "thứ_tự cặp 2 bằng 0")
    }

    func testSortByErrorKeySortsAsValue() {
        let e = sortByEngine()
        e.setFormula("=1/0", sheet: "Data", at: "D1")
        XCTAssertEqual(cse(e, "=SORTBY(A1:C4,D1:D4)", "G1:I4"),
                       [.number(1), .string("a"), .bool(false),
                        .number(3), .string("b"), .bool(true),
                        .number(2), .string("c"), .bool(true),
                        .number(3), .string("b"), .bool(true)],
                       "ô lỗi trong cột khóa được sắp như giá trị (sau số), như SORT")
    }

    func testSortByErrorArgPropagates() {
        let e = sortByEngine()
        XCTAssertEqual(calc(e, "=SORTBY(A1:C4,1/0)"), .error("#DIV/0!"),
                       "theo_mảng là biểu thức lỗi → lan truyền")
    }

    func testSortByInsideSum() {
        let e = engine()
        e.setValue(.number(20), sheet: "Data", at: "D1")
        e.setValue(.number(10), sheet: "Data", at: "D2")
        XCTAssertEqual(calc(e, "=SUM(SORTBY(A1:B2,D1:D2))"), .number(10), "1+2+3+4")
    }

    // MARK: Kết hợp (lát 19)

    func testSortOfUnique() {
        let e = gridEngine()
        XCTAssertEqual(cse(e, "=SORT(UNIQUE(A1:C4))", "E1:G3"),
                       [.number(1), .string("a"), .bool(false),
                        .number(2), .string("c"), .bool(true),
                        .number(3), .string("b"), .bool(true)])
    }

    func testFilterOfSort() {
        let e = filterEngine()
        XCTAssertEqual(cse(e, "=FILTER(SORT(A1:B4,1,-1),D1:D4)", "F1:G2"),
                       [.number(40), .string("d"), .number(20), .string("b")],
                       "sắp giảm dần (40,30,20,10) rồi lọc theo cờ D1:D4: giữ vị trí 1 và 3")
    }

    // MARK: TAKE / DROP / CHOOSEROWS / CHOOSECOLS (M7 lát 24, INBOX-MAC #17)

    // TAKE: lấy đầu/cuối; bỏ trống trục = lấy hết trục đó; 0 → #CALC!;
    // vượt kích thước → kẹp về toàn bộ trục (không lỗi).

    func testTakeFirstRow() {
        XCTAssertEqual(cse(engine(), "=TAKE(A1:B2,1)", "D1:E1"),
                       [.number(1), .number(2)])
    }

    func testTakeLastRow() {
        XCTAssertEqual(cse(engine(), "=TAKE(A1:B2,-1)", "D1:E1"),
                       [.number(3), .number(4)])
    }

    func testTakeFirstColumnOnly() {
        XCTAssertEqual(cse(engine(), "=TAKE(A1:B2,,1)", "D1:D2"),
                       [.number(1), .number(3)], "hàng bỏ trống = lấy hết hàng")
    }

    func testTakeLastColumnOnly() {
        XCTAssertEqual(cse(engine(), "=TAKE(A1:B2,,-1)", "D1:D2"),
                       [.number(2), .number(4)])
    }

    func testTakeRowsAndCols() {
        XCTAssertEqual(cse(engine(), "=TAKE(A1:B2,-1,-1)", "D1"),
                       [.number(4)], "hàng cuối + cột cuối = ô 4")
    }

    func testTakeClampsOversize() {
        let e = engine()
        XCTAssertEqual(cse(e, "=TAKE(A1:B2,5)", "D1:E2"),
                       [.number(1), .number(2), .number(3), .number(4)],
                       "xin 5 hàng trên 2 hàng có → trả hết, không lỗi")
        XCTAssertEqual(cse(e, "=TAKE(A1:B2,-9,9)", "D1:E2"),
                       [.number(1), .number(2), .number(3), .number(4)],
                       "âm vượt và cột vượt đều kẹp về toàn bộ")
    }

    func testTakeTruncatesFraction() {
        XCTAssertEqual(cse(engine(), "=TAKE(A1:B2,1.9)", "D1:E1"),
                       [.number(1), .number(2)], "1.9 cắt về 1")
    }

    func testTakeZeroIsCalcError() {
        XCTAssertEqual(calc(engine(), "=TAKE(A1:B2,0)"), .error("#CALC!"))
        XCTAssertEqual(calc(engine(), "=TAKE(A1:B2,1,0)"), .error("#CALC!"))
    }

    func testTakeNoAxisIsValueError() {
        XCTAssertEqual(calc(engine(), "=TAKE(A1:B2)"), .error("#VALUE!"),
                       "phải cho ít nhất một trục")
        XCTAssertEqual(calc(engine(), "=TAKE(A1:B2,,)"), .error("#VALUE!"))
    }

    func testTakeWrongArgCount() {
        XCTAssertEqual(calc(engine(), "=TAKE(A1:B2,1,1,1)"), .error("#VALUE!"))
    }

    func testTakeNonNumericIsValueError() {
        XCTAssertEqual(calc(engine(), "=TAKE(A1:B2,\"x\")"), .error("#VALUE!"))
    }

    func testTakeErrorArgPropagates() {
        XCTAssertEqual(calc(engine(), "=TAKE(A1:B2,1/0)"), .error("#DIV/0!"))
    }

    func testTakeInsideSum() {
        XCTAssertEqual(calc(engine(), "=SUM(TAKE(A1:B2,1))"), .number(3), "1+2")
    }

    func testTakeArrayConstant() {
        XCTAssertEqual(cse(engine(), "=TAKE({1,2;3,4},-1)", "D1:E1"),
                       [.number(3), .number(4)])
    }

    // DROP: bỏ đầu/cuối; không đối số = nguyên mảng; 0 tường minh hoặc bỏ
    // hết/vượt kích thước → #CALC!.

    func testDropFirstRow() {
        XCTAssertEqual(cse(engine(), "=DROP(A1:B2,1)", "D1:E1"),
                       [.number(3), .number(4)])
    }

    func testDropLastRow() {
        XCTAssertEqual(cse(engine(), "=DROP(A1:B2,-1)", "D1:E1"),
                       [.number(1), .number(2)])
    }

    func testDropFirstColumnOnly() {
        XCTAssertEqual(cse(engine(), "=DROP(A1:B2,,1)", "D1:D2"),
                       [.number(2), .number(4)], "hàng bỏ trống = giữ hết hàng")
    }

    func testDropRowsAndCols() {
        XCTAssertEqual(cse(engine(), "=DROP(A1:B2,1,-1)", "D1"),
                       [.number(3)], "bỏ hàng đầu + cột cuối = ô 3")
    }

    func testDropNoArgsReturnsWholeArray() {
        XCTAssertEqual(cse(engine(), "=DROP(A1:B2)", "D1:E2"),
                       [.number(1), .number(2), .number(3), .number(4)])
    }

    func testDropZeroIsCalcError() {
        XCTAssertEqual(calc(engine(), "=DROP(A1:B2,0)"), .error("#CALC!"))
        XCTAssertEqual(calc(engine(), "=DROP(A1:B2,1,0)"), .error("#CALC!"))
    }

    func testDropAllOrMoreIsCalcError() {
        let e = engine()
        XCTAssertEqual(calc(e, "=DROP(A1:B2,2)"), .error("#CALC!"), "bỏ hết 2 hàng")
        XCTAssertEqual(calc(e, "=DROP(A1:B2,3)"), .error("#CALC!"), "bỏ hơn số hàng có")
        XCTAssertEqual(calc(e, "=DROP(A1:B2,0,2)"), .error("#CALC!"), "bỏ hết 2 cột")
    }

    func testDropNonNumericIsValueError() {
        XCTAssertEqual(calc(engine(), "=DROP(A1:B2,\"x\")"), .error("#VALUE!"))
    }

    func testDropWrongArgCount() {
        XCTAssertEqual(calc(engine(), "=DROP(A1:B2,1,1,1)"), .error("#VALUE!"))
    }

    func testDropErrorArgPropagates() {
        XCTAssertEqual(calc(engine(), "=DROP(A1:B2,1/0)"), .error("#DIV/0!"))
    }

    func testDropTruncatesFraction() {
        XCTAssertEqual(cse(engine(), "=DROP(A1:B2,1.9)", "D1:E1"),
                       [.number(3), .number(4)], "1.9 cắt về 1")
    }

    // CHOOSEROWS / CHOOSECOLS: chỉ mục 1-based, âm đếm từ cuối; 0 hoặc
    // vượt kích thước → #VALUE!; giữ thứ tự đối số, cho trùng.

    func testChooseRowsReorders() {
        XCTAssertEqual(cse(engine(), "=CHOOSEROWS(A1:B2,2,1)", "D1:E2"),
                       [.number(3), .number(4), .number(1), .number(2)])
    }

    func testChooseRowsNegativeAndDuplicate() {
        XCTAssertEqual(cse(engine(), "=CHOOSEROWS(A1:B2,-1,1,1)", "D1:E3"),
                       [.number(3), .number(4), .number(1), .number(2),
                        .number(1), .number(2)])
    }

    func testChooseRowsBadIndexIsValueError() {
        let e = engine()
        XCTAssertEqual(calc(e, "=CHOOSEROWS(A1:B2,0)"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=CHOOSEROWS(A1:B2,3)"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=CHOOSEROWS(A1:B2,-3)"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=CHOOSEROWS(A1:B2,1.9,0)"), .error("#VALUE!"),
                       "1.9 cắt về 1 nhưng 0 vẫn lỗi")
    }

    func testChooseRowsNoIndexIsValueError() {
        XCTAssertEqual(calc(engine(), "=CHOOSEROWS(A1:B2)"), .error("#VALUE!"))
    }

    func testChooseRowsErrorArgPropagates() {
        XCTAssertEqual(calc(engine(), "=CHOOSEROWS(A1:B2,1/0)"), .error("#DIV/0!"))
    }

    func testChooseColsReorders() {
        XCTAssertEqual(cse(engine(), "=CHOOSECOLS(A1:B2,2,1)", "D1:E2"),
                       [.number(2), .number(1), .number(4), .number(3)])
    }

    func testChooseColsNegativeAndDuplicate() {
        XCTAssertEqual(cse(engine(), "=CHOOSECOLS(A1:B2,-1,1,1)", "D1:F2"),
                       [.number(2), .number(1), .number(1),
                        .number(4), .number(3), .number(3)])
    }

    func testChooseColsBadIndexIsValueError() {
        let e = engine()
        XCTAssertEqual(calc(e, "=CHOOSECOLS(A1:B2,0)"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=CHOOSECOLS(A1:B2,3)"), .error("#VALUE!"))
    }

    func testChooseColsInsideSum() {
        XCTAssertEqual(calc(engine(), "=SUM(CHOOSECOLS(A1:B2,2))"), .number(6), "2+4")
    }

    // Kết hợp lát 24 với lát 19/20.

    func testTakeOfSort() {
        let e = gridEngine()
        XCTAssertEqual(cse(e, "=TAKE(SORT(A1:C4,1,1),2)", "E1:G2"),
                       [.number(1), .string("a"), .bool(false),
                        .number(2), .string("c"), .bool(true)])
    }

    func testChooseRowsOfFilter() {
        let e = filterEngine()
        XCTAssertEqual(cse(e, "=CHOOSEROWS(FILTER(A1:B4,D1:D4),2)", "F1:G1"),
                       [.number(30), .string("c")],
                       "lọc giữ (10,a),(30,c) rồi lấy hàng 2")
    }

    // MARK: TOCOL / TOROW (M7 lát 25, INBOX-MAC #17)

    // TOCOL: trải thành một cột; mặc định duyệt theo hàng; bỏ_qua 0 giữ tất
    // cả, 1 bỏ trống, 2 bỏ lỗi, 3 bỏ cả hai; quét_theo_cột TRUE duyệt theo cột.

    func testTocolDefaultRowScan() {
        XCTAssertEqual(cse(engine(), "=TOCOL(A1:B2)", "D1:D4"),
                       [.number(1), .number(2), .number(3), .number(4)],
                       "duyệt theo hàng: 1,2 rồi 3,4")
    }

    func testTocolScanByColumn() {
        XCTAssertEqual(cse(engine(), "=TOCOL(A1:B2,,TRUE)", "D1:D4"),
                       [.number(1), .number(3), .number(2), .number(4)],
                       "duyệt theo cột: 1,3 rồi 2,4")
    }

    func testTocolIgnoreBlanks() {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.setValue(.number(1), sheet: "Data", at: "A1")
        e.setValue(.number(3), sheet: "Data", at: "A2")
        e.setValue(.number(4), sheet: "Data", at: "B2")
        XCTAssertEqual(cse(e, "=TOCOL(A1:B2,1)", "D1:D3"),
                       [.number(1), .number(3), .number(4)], "B1 trống bị bỏ")
        XCTAssertEqual(cse(e, "=TOCOL(A1:B2,1.9)", "D1:D3"),
                       [.number(1), .number(3), .number(4)], "1.9 cắt về 1")
    }

    func testTocolIgnoreErrors() {
        let e = engine()
        e.setFormula("=1/0", sheet: "Data", at: "A1")
        XCTAssertEqual(cse(e, "=TOCOL(A1:B2,2)", "D1:D3"),
                       [.number(2), .number(3), .number(4)], "ô lỗi A1 bị bỏ")
    }

    func testTocolIgnoreBlanksAndErrors() {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.setFormula("=1/0", sheet: "Data", at: "A1")
        e.setValue(.number(3), sheet: "Data", at: "A2")
        e.setValue(.number(4), sheet: "Data", at: "B2")
        XCTAssertEqual(cse(e, "=TOCOL(A1:B2,3)", "D1:D2"),
                       [.number(3), .number(4)], "B1 trống + A1 lỗi đều bị bỏ")
    }

    func testTocolKeepsErrorByDefault() {
        let e = engine()
        e.setFormula("=1/0", sheet: "Data", at: "A1")
        XCTAssertEqual(calc(e, "=SUM(TOCOL(A1:B2))"), .error("#DIV/0!"),
                       "mặc định giữ ô lỗi, SUM lan lỗi")
    }

    func testTocolAllFilteredIsCalcError() {
        let e = FormulaEngine()
        e.addSheet("Data")
        XCTAssertEqual(calc(e, "=TOCOL(C1:C2,1)"), .error("#CALC!"),
                       "toàn ô trống, lọc hết → mảng rỗng")
        e.setFormula("=1/0", sheet: "Data", at: "C1")
        XCTAssertEqual(calc(e, "=TOCOL(C1,2)"), .error("#CALC!"),
                       "ô lỗi duy nhất bị lọc hết → mảng rỗng")
    }

    func testTocolBadIgnoreIsValueError() {
        let e = engine()
        XCTAssertEqual(calc(e, "=TOCOL(A1:B2,4)"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=TOCOL(A1:B2,-1)"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=TOCOL(A1:B2,\"x\")"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=TOCOL(A1:B2,,\"x\")"), .error("#VALUE!"),
                       "quét_theo_cột không phải logic")
    }

    func testTocolWrongArgCount() {
        XCTAssertEqual(calc(engine(), "=TOCOL()"), .error("#VALUE!"))
        XCTAssertEqual(calc(engine(), "=TOCOL(A1:B2,1,TRUE,1)"), .error("#VALUE!"))
    }

    func testTocolErrorArgPropagates() {
        XCTAssertEqual(calc(engine(), "=TOCOL(A1:B2,1/0)"), .error("#DIV/0!"))
        XCTAssertEqual(calc(engine(), "=TOCOL(A1:B2,0,1/0)"), .error("#DIV/0!"))
    }

    func testTocolInSum() {
        XCTAssertEqual(calc(engine(), "=SUM(TOCOL(A1:B2))"), .number(10), "1+2+3+4")
        XCTAssertEqual(calc(engine(), "=SUM(TOCOL(A1:B2,,TRUE))"), .number(10))
    }

    func testTocolArrayConstant() {
        XCTAssertEqual(cse(engine(), "=TOCOL({1,2;3,4},,TRUE)", "D1:D4"),
                       [.number(1), .number(3), .number(2), .number(4)])
    }

    // TOROW: như TOCOL nhưng ra một hàng.

    func testTorowDefaultRowScan() {
        XCTAssertEqual(cse(engine(), "=TOROW(A1:B2)", "D1:G1"),
                       [.number(1), .number(2), .number(3), .number(4)])
    }

    func testTorowScanByColumn() {
        XCTAssertEqual(cse(engine(), "=TOROW(A1:B2,,TRUE)", "D1:G1"),
                       [.number(1), .number(3), .number(2), .number(4)])
    }

    func testTorowIgnoreBlanks() {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.setValue(.number(1), sheet: "Data", at: "A1")
        e.setValue(.number(3), sheet: "Data", at: "A2")
        e.setValue(.number(4), sheet: "Data", at: "B2")
        XCTAssertEqual(cse(e, "=TOROW(A1:B2,1)", "D1:F1"),
                       [.number(1), .number(3), .number(4)])
    }

    func testTorowAllFilteredIsCalcError() {
        XCTAssertEqual(calc(engine(), "=TOROW(C1:C2,1)"), .error("#CALC!"))
    }

    func testTorowBadIgnoreIsValueError() {
        XCTAssertEqual(calc(engine(), "=TOROW(A1:B2,5)"), .error("#VALUE!"))
        XCTAssertEqual(calc(engine(), "=TOROW()"), .error("#VALUE!"))
    }

    // MARK: HSTACK / VSTACK (M7 lát 25, INBOX-MAC #17)

    // Xếp nhiều mảng; mảng ngắn/hẹp hơn được đệm #N/A; đối số đơn coi là 1x1.

    func testHstackTwoRanges() {
        XCTAssertEqual(cse(engine(), "=HSTACK(A1:A2,B1:B2)", "D1:E2"),
                       [.number(1), .number(2), .number(3), .number(4)])
    }

    func testHstackPadsShorterWithNA() {
        let e = engine()
        e.setValue(.number(5), sheet: "Data", at: "C1")
        XCTAssertEqual(cse(e, "=HSTACK(A1:B2,C1)", "D1:F2"),
                       [.number(1), .number(2), .number(5),
                        .number(3), .number(4), .error("#N/A")],
                       "C1 chỉ 1 hàng nên hàng 2 đệm #N/A")
    }

    func testHstackScalarArg() {
        XCTAssertEqual(cse(engine(), "=HSTACK(A1:B2,9)", "D1:F2"),
                       [.number(1), .number(2), .number(9),
                        .number(3), .number(4), .error("#N/A")])
    }

    func testHstackSingleArg() {
        XCTAssertEqual(cse(engine(), "=HSTACK(A1:B2)", "D1:E2"),
                       [.number(1), .number(2), .number(3), .number(4)])
    }

    func testHstackNoArgsIsValueError() {
        XCTAssertEqual(calc(engine(), "=HSTACK()"), .error("#VALUE!"))
    }

    func testHstackErrorArgPropagates() {
        XCTAssertEqual(calc(engine(), "=HSTACK(A1:B2,1/0)"), .error("#DIV/0!"))
    }

    func testHstackKeepsErrorCell() {
        let e = engine()
        e.setFormula("=1/0", sheet: "Data", at: "A1")
        XCTAssertEqual(calc(e, "=SUM(HSTACK(A1:B2))"), .error("#DIV/0!"))
    }

    func testVstackTwoRanges() {
        XCTAssertEqual(cse(engine(), "=VSTACK(A1:B1,A2:B2)", "D1:E2"),
                       [.number(1), .number(2), .number(3), .number(4)])
    }

    func testVstackPadsNarrowerWithNA() {
        let e = engine()
        e.setValue(.number(5), sheet: "Data", at: "C1")
        XCTAssertEqual(cse(e, "=VSTACK(A1:B2,C1)", "D1:E3"),
                       [.number(1), .number(2),
                        .number(3), .number(4),
                        .number(5), .error("#N/A")],
                       "C1 chỉ 1 cột nên cột 2 đệm #N/A")
    }

    func testVstackScalarArg() {
        XCTAssertEqual(cse(engine(), "=VSTACK(A1:B2,9)", "D1:E3"),
                       [.number(1), .number(2),
                        .number(3), .number(4),
                        .number(9), .error("#N/A")])
    }

    func testVstackSingleArg() {
        XCTAssertEqual(cse(engine(), "=VSTACK(A1:B2)", "D1:E2"),
                       [.number(1), .number(2), .number(3), .number(4)])
    }

    func testVstackNoArgsIsValueError() {
        XCTAssertEqual(calc(engine(), "=VSTACK()"), .error("#VALUE!"))
    }

    func testVstackErrorArgPropagates() {
        XCTAssertEqual(calc(engine(), "=VSTACK(A1:B2,1/0)"), .error("#DIV/0!"))
    }

    // Kết hợp lát 25 với các lát trước.

    func testTocolOfHstack() {
        XCTAssertEqual(cse(engine(), "=TOCOL(HSTACK(A1:A2,B1:B2))", "D1:D4"),
                       [.number(1), .number(2), .number(3), .number(4)],
                       "HSTACK ra [[1,2],[3,4]] rồi TOCOL duyệt theo hàng")
    }

    func testVstackOfTorow() {
        XCTAssertEqual(cse(engine(), "=VSTACK(TOROW(A1:B2),TOROW(A1:B2))", "D1:G2"),
                       [.number(1), .number(2), .number(3), .number(4),
                        .number(1), .number(2), .number(3), .number(4)])
    }

    // MARK: RANDARRAY (M7 lát 26, INBOX-MAC #17)

    /// RANDARRAY sinh số ngẫu nhiên nên chỉ kiểm hình, khoảng giá trị và
    /// tính nguyên — không kiểm giá trị cụ thể (trừ khi nhỏ_nhất == lớn_nhất).
    private func numbersInRange(_ values: [CellValue], _ lo: Double, _ hi: Double, hiInclusive: Bool = false) -> Bool {
        values.allSatisfy {
            guard case .number(let d) = $0 else { return false }
            return hiInclusive ? (d >= lo && d <= hi) : (d >= lo && d < hi)
        }
    }

    private func allIntegers(_ values: [CellValue]) -> Bool {
        values.allSatisfy {
            guard case .number(let d) = $0 else { return false }
            return d == d.rounded()
        }
    }

    func testRandArrayDefaultSingleCell() {
        let v = calc(engine(), "=RANDARRAY()")
        XCTAssertTrue(numbersInRange([v], 0, 1), "mặc định 1 ô trong [0,1): \(v)")
    }

    func testRandArrayShapeAndBounds() {
        let v = cse(engine(), "=RANDARRAY(2,3)", "D1:F2")
        XCTAssertEqual(v.count, 6)
        XCTAssertTrue(numbersInRange(v, 0, 1), "2x3, mọi ô trong [0,1)")
    }

    func testRandArrayMinMax() {
        let v = cse(engine(), "=RANDARRAY(2,2,5,10)", "D1:E2")
        XCTAssertTrue(numbersInRange(v, 5, 10), "mọi ô trong [5,10)")
    }

    func testRandArrayMinEqualsMaxDecimal() {
        XCTAssertEqual(cse(engine(), "=RANDARRAY(2,2,5,5)", "D1:E2"),
                       [.number(5), .number(5), .number(5), .number(5)],
                       "nhỏ_nhất == lớn_nhất → toàn bộ bằng 5")
    }

    func testRandArrayInteger() {
        let v = cse(engine(), "=RANDARRAY(3,3,1,10,TRUE)", "D1:F3")
        XCTAssertTrue(allIntegers(v), "nguyên=TRUE → toàn số nguyên")
        XCTAssertTrue(numbersInRange(v, 1, 10, hiInclusive: true), "mọi ô trong [1,10]")
    }

    func testRandArrayIntegerMinEqualsMax() {
        XCTAssertEqual(calc(engine(), "=SUM(RANDARRAY(2,2,7,7,TRUE))"), .number(28),
                       "nguyên, nhỏ_nhất == lớn_nhất = 7 → tổng 4x7")
    }

    func testRandArrayIntegerNegativeRange() {
        let v = cse(engine(), "=RANDARRAY(2,2,-5,-1,TRUE)", "D1:E2")
        XCTAssertTrue(allIntegers(v))
        XCTAssertTrue(numbersInRange(v, -5, -1, hiInclusive: true), "mọi ô trong [-5,-1]")
    }

    func testRandArrayTruncatesFractionalRows() {
        XCTAssertEqual(calc(engine(), "=SUM(RANDARRAY(2.9,1,5,5))"), .number(10),
                       "2.9 hàng cắt về 2, mỗi ô = 5")
    }

    func testRandArrayZeroOrNegativeIsValueError() {
        let e = engine()
        XCTAssertEqual(calc(e, "=RANDARRAY(0)"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=RANDARRAY(2,0)"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=RANDARRAY(-3)"), .error("#VALUE!"))
    }

    func testRandArrayMinGreaterThanMaxIsValueError() {
        XCTAssertEqual(calc(engine(), "=RANDARRAY(1,1,10,5)"), .error("#VALUE!"))
    }

    func testRandArrayNonNumericIsValueError() {
        let e = engine()
        XCTAssertEqual(calc(e, "=RANDARRAY(\"x\")"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=RANDARRAY(1,1,\"x\",2)"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=RANDARRAY(1,1,0,1,\"x\")"), .error("#VALUE!"))
    }

    func testRandArrayErrorArgPropagates() {
        let e = engine()
        XCTAssertEqual(calc(e, "=RANDARRAY(1/0)"), .error("#DIV/0!"))
        XCTAssertEqual(calc(e, "=RANDARRAY(1,1,1/0,2)"), .error("#DIV/0!"))
        XCTAssertEqual(calc(e, "=RANDARRAY(1,1,0,1,1/0)"), .error("#DIV/0!"))
    }

    func testRandArrayWrongArgCount() {
        XCTAssertEqual(calc(engine(), "=RANDARRAY(1,1,0,1,TRUE,2)"), .error("#VALUE!"))
    }

    func testRandArrayInSum() {
        XCTAssertEqual(calc(engine(), "=SUM(RANDARRAY(2,2,5,5))"), .number(20))
    }

    // MARK: WRAPROWS (M7 lát 26, INBOX-MAC #17)

    func testWrapRowsBasic() {
        XCTAssertEqual(cse(engine(), "=WRAPROWS({1,2,3,4,5},2)", "D1:E3"),
                       [.number(1), .number(2), .number(3), .number(4), .number(5), .error("#N/A")],
                       "nhóm cuối thiếu 1 ô đệm #N/A")
    }

    func testWrapRowsColumnVector() {
        XCTAssertEqual(cse(engine(), "=WRAPROWS({1;2;3;4;5},2)", "D1:E3"),
                       [.number(1), .number(2), .number(3), .number(4), .number(5), .error("#N/A")],
                       "vectơ cột gói giống vectơ hàng")
    }

    func testWrapRowsPadWith() {
        XCTAssertEqual(cse(engine(), "=WRAPROWS({1,2,3},2,\"x\")", "D1:E2"),
                       [.number(1), .number(2), .number(3), .string("x")])
    }

    func testWrapRowsExactFit() {
        XCTAssertEqual(cse(engine(), "=WRAPROWS({1,2,3,4},2)", "D1:E2"),
                       [.number(1), .number(2), .number(3), .number(4)])
    }

    func testWrapRowsWrapOne() {
        XCTAssertEqual(cse(engine(), "=WRAPROWS({1,2,3},1)", "D1:D3"),
                       [.number(1), .number(2), .number(3)],
                       "số_gói = 1 → thành cột")
    }

    func testWrapRowsWrapMoreThanLength() {
        XCTAssertEqual(cse(engine(), "=WRAPROWS({1,2},5)", "D1:H1"),
                       [.number(1), .number(2), .error("#N/A"), .error("#N/A"), .error("#N/A")])
    }

    func testWrapRowsTwoDimensionalIsValueError() {
        XCTAssertEqual(calc(engine(), "=WRAPROWS(A1:B2,2)"), .error("#VALUE!"))
    }

    func testWrapRowsBadWrapIsValueError() {
        let e = engine()
        XCTAssertEqual(calc(e, "=WRAPROWS({1,2},0)"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=WRAPROWS({1,2},-1)"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=WRAPROWS({1,2},\"x\")"), .error("#VALUE!"))
    }

    func testWrapRowsErrorArgPropagates() {
        let e = engine()
        // M7 lát 129: lỗi vô hướng ở đầu vào lan nguyên vẹn dạng scalar
        // (như Excel) — trước đây nó bị coi là vectơ 1 phần tử rồi đệm #N/A.
        XCTAssertEqual(cse(e, "=WRAPROWS(1/0,2)", "D1:E1"),
                       [.error("#DIV/0!"), .error("#DIV/0!")],
                       "loi vo huong dau vao lan dang scalar (CSE doc ca 2 o)")
        XCTAssertEqual(calc(e, "=WRAPROWS({1,2},1/0)"), .error("#DIV/0!"),
                       "lỗi ở đối số số_gói lan truyền dạng scalar")
    }

    func testWrapRowsPadErrorPropagates() {
        XCTAssertEqual(calc(engine(), "=WRAPROWS({1,2,3},2,1/0)"), .error("#DIV/0!"))
    }

    func testWrapRowsWrongArgCount() {
        let e = engine()
        XCTAssertEqual(calc(e, "=WRAPROWS({1,2})"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=WRAPROWS({1,2},2,0,1)"), .error("#VALUE!"))
    }

    func testWrapRowsInSum() {
        XCTAssertEqual(calc(engine(), "=SUM(WRAPROWS({1,2,3,4},2))"), .number(10))
    }

    // MARK: WRAPCOLS (M7 lát 26, INBOX-MAC #17)

    func testWrapColsBasic() {
        XCTAssertEqual(cse(engine(), "=WRAPCOLS({1,2,3,4,5},2)", "D1:F2"),
                       [.number(1), .number(3), .number(5),
                        .number(2), .number(4), .error("#N/A")],
                       "gói theo cột: cột 1 = 1,2; cột 2 = 3,4; cột 3 = 5,#N/A")
    }

    func testWrapColsPadWith() {
        XCTAssertEqual(cse(engine(), "=WRAPCOLS({1,2,3},2,\"x\")", "D1:E2"),
                       [.number(1), .number(3), .number(2), .string("x")])
    }

    func testWrapColsExactFit() {
        XCTAssertEqual(cse(engine(), "=WRAPCOLS({1,2,3,4},2)", "D1:E2"),
                       [.number(1), .number(3), .number(2), .number(4)])
    }

    func testWrapColsTwoDimensionalIsValueError() {
        XCTAssertEqual(calc(engine(), "=WRAPCOLS(A1:B2,2)"), .error("#VALUE!"))
    }

    func testWrapColsBadWrapIsValueError() {
        let e = engine()
        XCTAssertEqual(calc(e, "=WRAPCOLS({1,2},0)"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=WRAPCOLS({1,2},-1)"), .error("#VALUE!"))
    }

    func testWrapColsInSum() {
        XCTAssertEqual(calc(engine(), "=SUM(WRAPCOLS({1,2,3,4},2))"), .number(10))
    }


    func testWrapColsOfWrapRows() {
        XCTAssertEqual(calc(engine(), "=WRAPCOLS(WRAPROWS({1,2,3,4},2),2)"), .error("#VALUE!"),
                       "WRAPROWS trả mảng 2 chiều nên WRAPCOLS từ chối đúng")
        XCTAssertEqual(cse(engine(), "=WRAPCOLS(TOCOL({1,2;3,4}),2)", "D1:E2"),
                       [.number(1), .number(3), .number(2), .number(4)],
                       "TOCOL thành vectơ cột rồi WRAPCOLS gói lại")
    }

    // MARK: TEXTBEFORE / TEXTAFTER (M7 lát 27, INBOX-MAC #17)

    func testTextBeforeBasic() {
        let e = engine()
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"a,b,c\",\",\")"), .string("a"))
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"a,b,c\",\",\",2)"), .string("a,b"))
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"a,b,c\",\",\",-1)"), .string("a,b"))
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"a,b,c\",\",\",-2)"), .string("a"))
    }

    func testTextAfterBasic() {
        let e = engine()
        XCTAssertEqual(calc(e, "=TEXTAFTER(\"a,b,c\",\",\")"), .string("b,c"))
        XCTAssertEqual(calc(e, "=TEXTAFTER(\"a,b,c\",\",\",2)"), .string("c"))
        XCTAssertEqual(calc(e, "=TEXTAFTER(\"a,b,c\",\",\",-1)"), .string("c"))
        XCTAssertEqual(calc(e, "=TEXTAFTER(\"a,b,c\",\",\",-2)"), .string("b,c"))
    }

    func testTextBeforeAfterMultiCharDelimiter() {
        let e = engine()
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"hello world\",\"o w\")"), .string("hell"))
        XCTAssertEqual(calc(e, "=TEXTAFTER(\"hello world\",\"o w\")"), .string("orld"))
    }

    func testTextBeforeAfterNotFound() {
        let e = engine()
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"abc\",\",\")"), .error("#N/A"))
        XCTAssertEqual(calc(e, "=TEXTAFTER(\"abc\",\",\")"), .error("#N/A"))
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"abc\",\",\",1,0,0,\"none\")"), .string("none"))
        XCTAssertEqual(calc(e, "=TEXTAFTER(\"abc\",\",\",1,0,0,42)"), .number(42),
                       "nếu_không_tìm_thấy nhận cả số")
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"a,b\",\",\",5)"), .error("#N/A"),
                       "lần vượt số lần xuất hiện → #N/A")
    }

    func testTextBeforeAfterMatchEnd() {
        let e = engine()
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"a,b\",\",\",2,0,1)"), .string("a,b"),
                       "khớp_cuối=1: cuối văn bản tính như lần thứ 2")
        XCTAssertEqual(calc(e, "=TEXTAFTER(\"a,b\",\",\",2,0,1)"), .string(""),
                       "sau cuối văn bản là chuỗi rỗng")
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"a,b\",\",\",2)"), .error("#N/A"),
                       "không khớp_cuối → #N/A")
        XCTAssertEqual(calc(e, "=TEXTAFTER(\"a,b\",\",\",-2,0,1)"), .string("a,b"),
                       "lần âm + khớp_cuối=1: đầu văn bản tính như một lần xuất hiện")
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"a,b\",\",\",-2,0,1)"), .string(""),
                       "trước đầu văn bản là chuỗi rỗng")
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"a,b\",\",\",3,0,1)"), .error("#N/A"),
                       "khớp_cuối chỉ thêm đúng một lần xuất hiện")
    }

    func testTextBeforeAfterCaseMode() {
        let e = engine()
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"aXbXc\",\"x\")"), .error("#N/A"),
                       "mặc định phân biệt hoa/thường")
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"aXbXc\",\"x\",1,1)"), .string("a"))
        XCTAssertEqual(calc(e, "=TEXTAFTER(\"aXbXc\",\"x\",1,1)"), .string("bXc"))
        XCTAssertEqual(calc(e, "=TEXTAFTER(\"aXbXc\",\"x\",2,1)"), .string("c"))
    }

    func testTextBeforeAfterBadArgs() {
        let e = engine()
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"a,b\",\",\",0)"), .error("#VALUE!"), "lần = 0")
        XCTAssertEqual(calc(e, "=TEXTAFTER(\"a,b\",\",\",0)"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"a,b\",\",\",1,2)"), .error("#VALUE!"), "chế_độ_khớp khác 0/1")
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"a,b\",\",\",1,0,2)"), .error("#VALUE!"), "khớp_cuối khác 0/1")
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"abc\",\"\")"), .error("#VALUE!"), "phân_cách rỗng")
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"a\")"), .error("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"\",\",\")"), .error("#N/A"), "văn_bản rỗng → không tìm thấy")
    }

    func testTextBeforeAfterNumberText() {
        let e = engine()
        XCTAssertEqual(calc(e, "=TEXTBEFORE(12345,\"3\")"), .string("12"), "số ép sang chuỗi")
        XCTAssertEqual(calc(e, "=TEXTAFTER(12345,\"3\")"), .string("45"))
    }

    func testTextBeforeAfterErrorArgPropagates() {
        let e = engine()
        XCTAssertEqual(calc(e, "=TEXTBEFORE(1/0,\",\")"), .error("#DIV/0!"))
        XCTAssertEqual(calc(e, "=TEXTBEFORE(\"a,b\",1/0)"), .error("#DIV/0!"))
        XCTAssertEqual(calc(e, "=TEXTAFTER(\"a,b\",\",\",1/0)"), .error("#DIV/0!"))
    }

    func testTextBeforeAfterTruncatesInstance() {
        XCTAssertEqual(calc(engine(), "=TEXTBEFORE(\"a,b,c\",\",\",1.9)"), .string("a"),
                       "lần 1.9 cắt về 1")
    }

    // MARK: INDIRECT (M7 lát 41, INBOX-MAC #17)

    func testIndirectSingleCell() {
        let e = engine()
        XCTAssertEqual(calc(e, "=INDIRECT(\"A1\")"), .number(1))
        XCTAssertEqual(calc(e, "=INDIRECT(\"B2\")"), .number(4))
        XCTAssertEqual(calc(e, "=INDIRECT(\"Data!B1\")"), .number(2))
        XCTAssertEqual(calc(e, "=INDIRECT(\"$A$1\")"), .number(1), "dấu $ bỏ qua")
        XCTAssertEqual(calc(e, "=INDIRECT(\"a1\")"), .number(1), "không phân biệt hoa/thường")
    }

    func testIndirectQuotedSheet() {
        let e = engine()
        e.addSheet("Du lieu")
        e.setValue(.number(7), sheet: "Du lieu", at: "A1")
        XCTAssertEqual(calc(e, "=INDIRECT(\"'Du lieu'!A1\")"), .number(7))
    }

    func testIndirectRangeAsFunctionArg() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"A1:B2\"))"), .number(10))
        XCTAssertEqual(calc(e, "=AVERAGE(INDIRECT(\"A1:A2\"))"), .number(2))
        XCTAssertEqual(calc(e, "=INDIRECT(\"A1:B2\")"), .error("#VALUE!"),
                       "vùng nhiều ô ở vị trí scalar → #VALUE!")
    }

    func testIndirectRangeViaCSE() {
        XCTAssertEqual(cse(engine(), "=INDIRECT(\"A1:B2\")", "D1:E2"),
                       [.number(1), .number(2), .number(3), .number(4)])
    }

    func testPlainRangeCSEMapsByOffset() {
        // Hồi quy cho sửa scalar() lát 41: vùng thường trong CSE cũng ánh xạ
        // theo độ lệch gốc vùng mảng (trước đây trả #VALUE! ở cả 4 ô).
        XCTAssertEqual(cse(engine(), "=A1:B2", "D1:E2"),
                       [.number(1), .number(2), .number(3), .number(4)])
    }

    func testIndirectR1C1Absolute() {
        let e = engine()
        XCTAssertEqual(calc(e, "=INDIRECT(\"R1C1\",FALSE)"), .number(1))
        XCTAssertEqual(calc(e, "=INDIRECT(\"R2C2\",FALSE)"), .number(4))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"R1C1:R2C2\",FALSE))"), .number(10))
        XCTAssertEqual(calc(e, "=INDIRECT(\"r2c1\",FALSE)"), .number(3), "R/C không phân biệt hoa/thường")
    }

    func testIndirectR1C1Relative() {
        let e = engine()
        e.setValue(.number(42), sheet: "Data", at: "D4")
        XCTAssertEqual(calc(e, "=INDIRECT(\"R[-1]C[-1]\",FALSE)", at: "E5"), .number(42),
                       "tương đối so với ô công thức E5 → D4")
        XCTAssertEqual(calc(e, "=INDIRECT(\"R1C[-4]\",FALSE)", at: "E5"), .number(1),
                       "hàng tuyệt đối + cột tương đối → A1")
    }

    func testIndirectDefinedName() {
        let e = engine()
        e.defineName("Tong", sheet: "Data", range: CellRange(CellReference(column: 1, row: 1), CellReference(column: 1, row: 2)))
        e.defineName("Gia", sheet: "Data", range: CellRange(CellReference(column: 2, row: 1), CellReference(column: 2, row: 1)))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"Tong\"))"), .number(4))
        XCTAssertEqual(calc(e, "=INDIRECT(\"Gia\")"), .number(2), "tên trỏ một ô → giá trị ô")
        XCTAssertEqual(calc(e, "=INDIRECT(\"tong\")"), .error("#VALUE!"),
                       "tên vùng nhiều ô ở vị trí scalar → #VALUE!")
    }

    func testIndirectInvalid() {
        let e = engine()
        XCTAssertEqual(calc(e, "=INDIRECT(\"Xyz\")"), .error("#REF!"), "tên không tồn tại")
        XCTAssertEqual(calc(e, "=INDIRECT(\"1+1\")"), .error("#REF!"), "không phải tham chiếu")
        XCTAssertEqual(calc(e, "=INDIRECT(\"SUM(A1)\")"), .error("#REF!"), "không tính biểu thức")
        XCTAssertEqual(calc(e, "=INDIRECT(123)"), .error("#REF!"), "số → chuỗi không phải tham chiếu")
        XCTAssertEqual(calc(e, "=INDIRECT(\"\")"), .error("#REF!"), "chuỗi rỗng")
        XCTAssertEqual(calc(e, "=INDIRECT(\"NoSheet!A1\")"), .error("#REF!"), "sheet không tồn tại")
        XCTAssertEqual(calc(e, "=INDIRECT(\"A1\",FALSE)"), .error("#REF!"), "\"A1\" không phải R1C1")
        XCTAssertEqual(calc(e, "=INDIRECT(\"R0C1\",FALSE)"), .error("#REF!"), "hàng 0")
        XCTAssertEqual(calc(e, "=INDIRECT(\"R1C99999\",FALSE)"), .error("#REF!"), "cột vượt XFD")
        XCTAssertEqual(calc(e, "=INDIRECT(\"B:B\")"), .error("#VALUE!"), "cả cột ở vị trí scalar")
        XCTAssertEqual(calc(e, "=INDIRECT(\"2:2\")"), .error("#VALUE!"), "cả hàng ở vị trí scalar")
    }

    func testIndirectErrorPropagationAndBadArgs() {
        let e = engine()
        XCTAssertEqual(calc(e, "=INDIRECT(1/0)"), .error("#DIV/0!"))
        XCTAssertEqual(calc(e, "=INDIRECT(\"A1\",\"x\")"), .error("#VALUE!"), "a1 không ép được bool")
        XCTAssertEqual(calc(e, "=INDIRECT()"), .error("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc(e, "=INDIRECT(\"A1\",TRUE,1)"), .error("#VALUE!"), "thừa đối số")
        XCTAssertEqual(calc(e, "=INDIRECT(\"A1\",0)"), .error("#REF!"), "a1=0 → kiểu R1C1, \"A1\" sai")
    }

    // MARK: TEXTSPLIT (M7 lát 27, INBOX-MAC #17)

    func testTextSplitBasicColumns() {
        XCTAssertEqual(cse(engine(), "=TEXTSPLIT(\"a,b,c\",\",\")", "D1:F1"),
                       [.string("a"), .string("b"), .string("c")])
    }

    func testTextSplitRowsOnly() {
        XCTAssertEqual(cse(engine(), "=TEXTSPLIT(\"a;b;c\",,\";\")", "D1:D3"),
                       [.string("a"), .string("b"), .string("c")],
                       "chỉ phân_cách_hàng → một cột")
    }

    func testTextSplitGrid() {
        XCTAssertEqual(cse(engine(), "=TEXTSPLIT(\"a,b;c,d\",\",\",\";\")", "D1:E2"),
                       [.string("a"), .string("b"), .string("c"), .string("d")])
    }

    func testTextSplitKeepsEmptyByDefault() {
        XCTAssertEqual(cse(engine(), "=TEXTSPLIT(\"a,,b\",\",\")", "D1:F1"),
                       [.string("a"), .string(""), .string("b")])
        XCTAssertEqual(cse(engine(), "=TEXTSPLIT(\",a,\",\",\")", "D1:F1"),
                       [.string(""), .string("a"), .string("")],
                       "phân cách ở đầu/cuối tạo đoạn rỗng")
    }

    func testTextSplitIgnoreEmpty() {
        XCTAssertEqual(cse(engine(), "=TEXTSPLIT(\"a,,b\",\",\",,TRUE)", "D1:E1"),
                       [.string("a"), .string("b")])
        XCTAssertEqual(cse(engine(), "=TEXTSPLIT(\"a,,b;c\",\",\",\";\",TRUE)", "D1:E2"),
                       [.string("a"), .string("b"), .string("c"), .error("#N/A")],
                       "hàng 2 ngắn hơn → đệm #N/A mặc định")
    }

    func testTextSplitMultipleDelimiters() {
        XCTAssertEqual(cse(engine(), "=TEXTSPLIT(\"a,b;c\",{\",\",\";\"})", "D1:F1"),
                       [.string("a"), .string("b"), .string("c")],
                       "phân_cách là hằng mảng nhiều phân cách")
    }

    func testTextSplitMatchMode() {
        let e = engine()
        XCTAssertEqual(cse(e, "=TEXTSPLIT(\"aXbYc\",\"x\",,FALSE,1)", "D1:E1"),
                       [.string("a"), .string("bYc")],
                       "chế_độ_khớp=1: x khớp X")
        XCTAssertEqual(calc(e, "=TEXTSPLIT(\"aXbYc\",\"x\")"), .string("aXbYc"),
                       "phân biệt hoa/thường: không tách, mảng 1x1")
    }

    func testTextSplitPadWith() {
        XCTAssertEqual(cse(engine(), "=TEXTSPLIT(\"a,b;c,d,e\",\",\",\";\")", "D1:F2"),
                       [.string("a"), .string("b"), .error("#N/A"),
                        .string("c"), .string("d"), .string("e")],
                       "mặc định đệm #N/A")
        XCTAssertEqual(cse(engine(), "=TEXTSPLIT(\"a,b;c,d,e\",\",\",\";\",FALSE,0,\"-\")", "D1:F2"),
                       [.string("a"), .string("b"), .string("-"),
                        .string("c"), .string("d"), .string("e")])
    }

    func testTextSplitSingleCell() {
        let e = engine()
        XCTAssertEqual(calc(e, "=TEXTSPLIT(\"abc\",\",\")"), .string("abc"), "mảng 1x1")
        XCTAssertEqual(calc(e, "=TEXTSPLIT(\"a,b\",\",\")"), .string("a"),
                       "mảng nhiều ô trong ô đơn → góc trên-trái (M7 lát 90, như SEQUENCE)")
    }

    func testTextSplitBadArgs() {
        let e = engine()
        XCTAssertEqual(calc(e, "=TEXTSPLIT(\"\",\",\")"), .error("#VALUE!"), "văn_bản rỗng")
        XCTAssertEqual(calc(e, "=TEXTSPLIT(\"abc\")"), .error("#VALUE!"), "không có phân cách nào")
        XCTAssertEqual(calc(e, "=TEXTSPLIT(\"abc\",,)"), .error("#VALUE!"), "cả hai phân cách đều bỏ trống")
        XCTAssertEqual(calc(e, "=TEXTSPLIT(\"a,b\",\"\")"), .error("#VALUE!"), "phân_cách rỗng")
        XCTAssertEqual(calc(e, "=TEXTSPLIT(\"a,b\",\",\",,FALSE,2)"), .error("#VALUE!"), "chế_độ_khớp khác 0/1")
        XCTAssertEqual(calc(e, "=TEXTSPLIT(\"a,b\",\",\",,\"x\")"), .error("#VALUE!"), "bỏ_rỗng không phải logic")
    }

    func testTextSplitNumberArgs() {
        XCTAssertEqual(cse(engine(), "=TEXTSPLIT(123,\"2\")", "D1:E1"),
                       [.string("1"), .string("3")], "văn_bản là số")
        XCTAssertEqual(cse(engine(), "=TEXTSPLIT(\"a1b2c\",1)", "D1:E1"),
                       [.string("a"), .string("b2c")], "phân_cách là số")
    }

    func testTextSplitErrorArgPropagates() {
        let e = engine()
        XCTAssertEqual(calc(e, "=TEXTSPLIT(1/0,\",\")"), .error("#DIV/0!"))
        XCTAssertEqual(calc(e, "=TEXTSPLIT(\"a,b\",1/0)"), .error("#DIV/0!"))
        XCTAssertEqual(calc(e, "=TEXTSPLIT(\"a,b;c,d,e\",\",\",\";\",FALSE,0,1/0)"), .error("#DIV/0!"),
                       "lỗi ở đệm lan truyền")
    }

    func testTextSplitIgnoreEmptyAllEmptyIsValueError() {
        XCTAssertEqual(calc(engine(), "=TEXTSPLIT(\",,,\",\",\",,TRUE)"), .error("#VALUE!"),
                       "bỏ rỗng hết → không còn kết quả")
    }

    /// TEXTSPLIT trả mảng CHUỖI nên SUM bỏ qua hết → 0 (Excel 365, exceljet
    /// "Sum numbers in single cell": `=SUM(TEXTSPLIT(B5,",")) // returns 0`;
    /// cùng quy tắc với golden-batch15 SUM({1,"x",TRUE}) = 1; probe
    /// LibreOffice 24.2: SUM({"1","2","3"}) = 0). Muốn cộng phải ép số
    /// bằng VALUE() hoặc +0. M7 lát 91 sửa kỳ vọng cũ (= 6) vốn sai theo Excel.
    func testTextSplitInSum() {
        XCTAssertEqual(calc(engine(), "=SUM(TEXTSPLIT(\"1,2,3\",\",\"))"), .number(0),
                       "TEXTSPLIT trả chuỗi → SUM bỏ qua → 0 (Excel)")
        XCTAssertEqual(calc(engine(), "=SUM(VALUE(TEXTSPLIT(\"1,2,3\",\",\")))"), .number(6),
                       "VALUE ép chuỗi thành số rồi mới cộng")
        XCTAssertEqual(calc(engine(), "=SUM(TEXTSPLIT(\"1,2,3\",\",\")+0)"), .number(6),
                       "+0 ép kiểu như Excel")
        XCTAssertEqual(calc(engine(), "=SUM(VALUE({\"1\",\"x\"}))"), .error("#VALUE!"),
                       "phần tử không ép được → #VALUE! lan truyền")
    }

    // MARK: LAMBDA (lát 28)

    /// Hành vi kỳ vọng theo Excel 365: LAMBDA tạo giá trị hàm, gọi trực tiếp bằng
    /// `(…)` sau biểu thức; hàm trần trong ô → #VALUE!; tham số không phân biệt hoa/thường.
    func testLambdaDirectCall() {
        let e = engine()
        XCTAssertEqual(calc(e, "=LAMBDA(x, x+1)(5)"), .number(6))
        XCTAssertEqual(calc(e, "=LAMBDA(x, y, x+y)(3,4)"), .number(7))
        XCTAssertEqual(calc(e, "=LAMBDA(5)()"), .number(5), "không tham số: thân là hằng")
        XCTAssertEqual(calc(e, "=LAMBDA(X, X+1)(5)"), .number(6), "tên tham số không phân biệt hoa/thường")
        XCTAssertEqual(calc(e, "=LAMBDA(x, x*2)(A1)"), .number(2), "đối số từ ô")
        XCTAssertEqual(calc(e, "=LAMBDA(x, x+1)(A1+B1)"), .number(4), "đối số là biểu thức")
        XCTAssertEqual(calc(e, "=SUM(LAMBDA(x, x+1)(5))"), .number(6), "kết quả scalar dùng trong SUM")
        XCTAssertEqual(calc(e, "=LAMBDA(x, LAMBDA(y, x+y))(10)(5)"), .number(15),
                       "lambda lồng: lambda trong trả về lambda ngoài")
        XCTAssertEqual(calc(e, "=LET(x, 100, LAMBDA(x, x+1)(5))"), .number(6),
                       "tham số che biến LET cùng tên")
    }

    func testLambdaBareIsValueError() {
        let e = engine()
        XCTAssertEqual(calc(e, "=LAMBDA(x, x+1)"), .error("#VALUE!"), "hàm trần trong ô")
        XCTAssertEqual(calc(e, "=LAMBDA(1)"), .error("#VALUE!"), "không tham số, thân là hằng, vẫn là hàm trần")
        XCTAssertEqual(calc(e, "=SUM(LAMBDA(x, x+1))"), .error("#VALUE!"), "hàm trần làm đối số")
    }

    func testLambdaViaLet() {
        let e = engine()
        XCTAssertEqual(calc(e, "=LET(f, LAMBDA(x, x*2), f(21))"), .number(42))
        XCTAssertEqual(calc(e, "=LET(f, LAMBDA(x, x+1), f(1)+f(2))"), .number(5), "gọi nhiều lần")
        XCTAssertEqual(calc(e, "=LET(a, 10, LAMBDA(x, x+a)(5))"), .number(15),
                       "lambda chụp biến LET đã gán trước nó")
        XCTAssertEqual(calc(e, "=LET(a, 1, LET(f, LAMBDA(x, x+a), LET(a, 2, f(5))))"), .number(6),
                       "phạm vi từ vựng: thân thấy a lúc định nghĩa, không phải lúc gọi")
        XCTAssertEqual(calc(e, "=LET(f, LAMBDA(x, x+1), LET(g, LAMBDA(y, f(y)*2), g(5)))"), .number(12),
                       "lambda gọi lambda khác qua LET")
        XCTAssertEqual(calc(e, "=LET(f, LAMBDA(x, x+1), LET(y, 7, f(y)))"), .number(8),
                       "đối số tính ở nơi gọi: y gán sau khi f định nghĩa vẫn thấy khi gọi")
    }

    func testLambdaArgErrors() {
        let e = engine()
        XCTAssertEqual(calc(e, "=LAMBDA(x, x+1)(1,2)"), .error("#VALUE!"), "thừa đối số")
        XCTAssertEqual(calc(e, "=LAMBDA(x, x+1)()"), .error("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc(e, "=LAMBDA(x, y, x+y)(1)"), .error("#VALUE!"), "thiếu một trong hai đối số")
        XCTAssertEqual(calc(e, "=LAMBDA()"), .error("#VALUE!"), "không có cả thân")
        XCTAssertEqual(calc(e, "=LAMBDA(1, 2)"), .error("#VALUE!"), "tham số không phải tên")
        XCTAssertEqual(calc(e, "=LAMBDA(A1, A1+1)(5)"), .error("#VALUE!"), "tham số trông như ô")
        XCTAssertEqual(calc(e, "=LAMBDA(x, x, x+1)(1)"), .error("#VALUE!"), "tham số trùng tên")
        XCTAssertEqual(calc(e, "=LAMBDA(X, x, 1)(1,2)"), .error("#VALUE!"), "trùng tên không phân biệt hoa/thường")
        XCTAssertEqual(calc(e, "=LAMBDA(x, 1/0)(5)"), .error("#DIV/0!"), "lỗi trong thân lan ra")
        XCTAssertEqual(calc(e, "=LAMBDA(x, x+1)(1/0)"), .error("#DIV/0!"), "lỗi trong đối số lan ra")
        XCTAssertEqual(calc(e, "=LAMBDA(x, x+1)(1,)"), .error("#VALUE!"), "đối số bỏ trống vẫn tính là đối số")
    }

    func testLambdaCallNonFunction() {
        let e = engine()
        XCTAssertEqual(calc(e, "=(5)(3)"), .error("#VALUE!"), "gọi một số")
        XCTAssertEqual(calc(e, "=SUM(1)(2)"), .error("#VALUE!"), "gọi kết quả hàm scalar")
        XCTAssertEqual(calc(e, "=LET(x, 5, x(1))"), .error("#VALUE!"), "gọi biến không phải hàm")
        XCTAssertEqual(calc(e, "=LET(x, A1:B2, x(1))"), .error("#VALUE!"), "gọi biến vùng")
    }

    func testLambdaReturnsArray() {
        let e = engine()
        XCTAssertEqual(cse(e, "=LAMBDA(x, SEQUENCE(x))(3)", "D1:D3"),
                       [.number(1), .number(2), .number(3)], "lambda trả mảng, trải qua CSE")
        XCTAssertEqual(calc(e, "=SUM(LAMBDA(a, a)(A1:A3))"), .number(4),
                       "lambda trả nguyên vùng, SUM trải phẳng: A1+A2=1+3")
        XCTAssertEqual(calc(e, "=SUM(LAMBDA(x, x+1)(A1:A2))"), .number(6),
                       "đối số vùng: (1+1)+(3+1)=6")
    }

    func testLambdaRecursiveDefinedName() throws {
        let e = engine()
        e.defineNameExpression("FACT", expr: try FormulaParser.parse("LAMBDA(n, IF(n<=1, 1, n*FACT(n-1)))"))
        XCTAssertEqual(calc(e, "=FACT(5)"), .number(120), "đệ quy qua tên định nghĩa")
        XCTAssertEqual(calc(e, "=FACT(0)"), .number(1), "điều kiện dừng")
        e.defineNameExpression("DOWN", expr: try FormulaParser.parse("LAMBDA(n, IF(n<=0, 0, n+DOWN(n-1)))"))
        XCTAssertEqual(calc(e, "=DOWN(100)"), .number(5050), "đệ quy sâu 100 vẫn chạy")
        e.defineNameExpression("LOOP", expr: try FormulaParser.parse("LAMBDA(x, LOOP(x+1))"))
        XCTAssertEqual(calc(e, "=LOOP(1)"), .error("#VALUE!"),
                       "đệ quy vô hạn dừng ở giới hạn của engine (512), không tràn ngăn xếp")
    }

    func testLambdaDefinedNameNotFunction() throws {
        let e = engine()
        e.defineNameExpression("K", expr: try FormulaParser.parse("5+1"))
        XCTAssertEqual(calc(e, "=K(2)"), .error("#VALUE!"), "tên hằng mà bị gọi như hàm")
        XCTAssertEqual(calc(e, "=K"), .number(6), "dùng như tên thường vẫn đúng")
    }

    // MARK: MAP / BYROW / BYCOL / SCAN / REDUCE / MAKEARRAY (lát 29)

    /// Hành vi kỳ vọng theo Excel 365: MAP áp lambda cho từng phần tử (đa mảng
    /// cùng kích thước); BYROW/BYCOL gom từng hàng/cột thành một giá trị;
    /// SCAN/REDUCE cộng dồn theo hàng; MAKEARRAY sinh lưới từ chỉ số 1-based.
    func testMapSingleArrayBasic() {
        let e = engine()
        XCTAssertEqual(cse(e, "=MAP(A1:B2, LAMBDA(x, x*2))", "D1:E2"),
                       [.number(2), .number(4), .number(6), .number(8)])
        XCTAssertEqual(cse(e, "=MAP({1,2;3,4}, LAMBDA(x, x+10))", "D1:E2"),
                       [.number(11), .number(12), .number(13), .number(14)],
                       "hằng mảng 2x2")
        XCTAssertEqual(calc(e, "=SUM(MAP(A1:B2, LAMBDA(x, x+1)))"), .number(14),
                       "(1+1)+(2+1)+(3+1)+(4+1)")
    }

    func testMapSingleCellIsTopLeft() {
        // M7 lát 90: mảng nhiều ô ở ô đơn → góc trên-trái (mỏ neo tràn),
        // như SEQUENCE/TEXTSPLIT; MAP(A1:B2, identity) = [1,2;3,4] → 1.
        XCTAssertEqual(calc(engine(), "=MAP(A1:B2, LAMBDA(x, x))"), .number(1))
    }

    func testMapMultiArray() {
        let e = engine()
        XCTAssertEqual(cse(e, "=MAP({1,2},{10,20}, LAMBDA(a,b,a+b))", "D1:E1"),
                       [.number(11), .number(22)])
        XCTAssertEqual(cse(e, "=MAP(A1:B2, {10,20;30,40}, LAMBDA(a,b,a+b))", "D1:E2"),
                       [.number(11), .number(22), .number(33), .number(44)],
                       "1+10, 2+20, 3+30, 4+40")
        XCTAssertEqual(cse(e, "=MAP(A1:B2, A1:B2, A1:B2, LAMBDA(a,b,c,a+b+c))", "D1:E2"),
                       [.number(3), .number(6), .number(9), .number(12)],
                       "ba mảng 2x2: a+b+c theo từng ô")
    }

    func testMapShapeMismatchIsValueError() {
        // M7 lát 403: mảng lệch kích thước đệm #N/A như Excel
        // (trước đây khóa #VALUE! toàn bộ — sửa theo Excel).
        let e = engine()
        XCTAssertEqual(cse(e, "=MAP(A1:B2, A1:A2, LAMBDA(a,b,a+b))", "D1:E2"),
                       [.number(2), .error("#N/A"), .number(6), .error("#N/A")],
                       "2x2 với 2x1 đệm #N/A cột thiếu")
        XCTAssertEqual(cse(e, "=MAP({1,2;3,4},{1,2,3}, LAMBDA(a,b,a+b))", "D1:F2"),
                       [.number(2), .number(4), .error("#N/A"), .error("#N/A"), .error("#N/A"), .error("#N/A")],
                       "2x2 với 1x3 đệm #N/A hình max 2x3")
        XCTAssertEqual(cse(e, "=MAP(A1:B2, A1, LAMBDA(a,b,a+b))", "D1:E2"),
                       [.number(2), .error("#N/A"), .error("#N/A"), .error("#N/A")],
                       "mảng 2x2 với ô đơn 1x1 đệm #N/A, không phát scalar")
    }

    func testMapWrongArgCount() {
        let e = engine()
        XCTAssertEqual(calc(e, "=MAP(A1)"), .error("#VALUE!"), "thiếu lambda")
        XCTAssertEqual(calc(e, "=MAP()"), .error("#VALUE!"), "không có đối số")
    }

    func testMapNotLambdaIsValueError() {
        let e = engine()
        XCTAssertEqual(calc(e, "=MAP(A1:B2, 5)"), .error("#VALUE!"), "đối số lambda là số")
        XCTAssertEqual(calc(e, "=MAP(A1:B2, A1)"), .error("#VALUE!"), "đối số lambda là giá trị ô")
        XCTAssertEqual(calc(e, "=MAP(A1:B2, \"x\")"), .error("#VALUE!"), "đối số lambda là chuỗi")
        XCTAssertEqual(calc(e, "=MAP(A1:B2, 1/0)"), .error("#DIV/0!"), "đối số lambda là lỗi → lan nguyên vẹn")
    }

    func testMapLambdaParamMismatchIsValueError() {
        let e = engine()
        XCTAssertEqual(calc(e, "=MAP(A1:B2, LAMBDA(x,y,x+y))"), .error("#VALUE!"),
                       "lambda 2 tham số cho 1 mảng")
        XCTAssertEqual(calc(e, "=MAP(A1:B2, A1:B2, LAMBDA(x, x))"), .error("#VALUE!"),
                       "lambda 1 tham số cho 2 mảng")
        // MAP khớp tham số ở ô đơn → góc trên-trái (lát 90); chỉ hai ca sai
        // tham số trên mới #VALUE!.
        XCTAssertEqual(calc(e, "=MAP(A1:B2, LAMBDA(x, x))"), .number(1))
    }

    func testMapErrorElementPropagates() {
        let e = engine()
        e.setFormula("=1/0", sheet: "Data", at: "A1")
        XCTAssertEqual(calc(e, "=MAP(A1:B2, LAMBDA(x, x+1))"), .error("#DIV/0!"),
                       "phần tử mảng là lỗi thì lỗi lan ra nguyên vẹn")
    }

    func testMapLambdaReturnsErrorKeptInCell() {
        let e = engine()
        XCTAssertEqual(cse(e, "=MAP({1,-1}, LAMBDA(x, IF(x>0, x, NA())))", "D1:E1"),
                       [.number(1), .error("#N/A")],
                       "lỗi do thân lambda trả về ở lại đúng ô đó trong lưới")
    }

    func testMapViaLetAndNestedCall() {
        let e = engine()
        XCTAssertEqual(cse(e, "=LET(f, LAMBDA(x, x*3), MAP(A1:B2, f))", "D1:E2"),
                       [.number(3), .number(6), .number(9), .number(12)],
                       "lambda qua LET")
        XCTAssertEqual(cse(e, "=MAP(A1:B2, LAMBDA(x, ABS(x-3)))", "D1:E2"),
                       [.number(2), .number(1), .number(0), .number(1)],
                       "lambda gọi hàm khác bên trong")
        XCTAssertEqual(cse(e, "=MAP(A1:B2, LAMBDA(x, SUM(x, 10)))", "D1:E2"),
                       [.number(11), .number(12), .number(13), .number(14)],
                       "lambda gọi SUM với đối số phần tử")
    }

    func testMapLambdaViaDefinedName() throws {
        let e = engine()
        e.defineNameExpression("DOUBLE", expr: try FormulaParser.parse("LAMBDA(x, x*2)"))
        XCTAssertEqual(cse(e, "=MAP(A1:B2, DOUBLE)", "D1:E2"),
                       [.number(2), .number(4), .number(6), .number(8)],
                       "lambda qua tên định nghĩa làm đối số MAP")
    }

    // MARK: BYROW

    func testByRowBasic() {
        let e = engine()
        XCTAssertEqual(cse(e, "=BYROW(A1:B2, LAMBDA(r, SUM(r)))", "D1:D2"),
                       [.number(3), .number(7)], "hàng 1: 1+2; hàng 2: 3+4")
        XCTAssertEqual(cse(e, "=BYROW(A1:B2, LAMBDA(r, MAX(r)))", "D1:D2"),
                       [.number(2), .number(4)], "giá trị lớn nhất mỗi hàng")
        XCTAssertEqual(calc(e, "=BYROW({1,2,3}, LAMBDA(r, SUM(r)))"), .number(6),
                       "một hàng duy nhất → kết quả 1x1")
    }

    func testByRowWrongArgs() {
        let e = engine()
        XCTAssertEqual(calc(e, "=BYROW(A1:B2)"), .error("#VALUE!"), "thiếu lambda")
        XCTAssertEqual(calc(e, "=BYROW(A1:B2, LAMBDA(x,y,x))"), .error("#VALUE!"),
                       "lambda 2 tham số, BYROW chỉ cho 1")
        XCTAssertEqual(calc(e, "=BYROW(A1:B2, 5)"), .error("#VALUE!"), "không phải lambda")
        XCTAssertEqual(calc(e, "=BYROW(A1:B2, LAMBDA(r, SUM(r)), 1)"), .error("#VALUE!"),
                       "thừa đối số")
    }

    func testByRowLambdaReturnsArrayIsCalcError() {
        XCTAssertEqual(calc(engine(), "=BYROW(A1:B2, LAMBDA(r, r))"), .error("#CALC!"),
                       "lambda trả nguyên hàng (mảng 1x2) thì mỗi hàng phải là một giá trị đơn — Excel #CALC! (lát 395 sửa khóa #VALUE! chưa kiểm chứng)")
    }

    func testByRowViaLet() {
        let e = engine()
        XCTAssertEqual(cse(e, "=LET(f, LAMBDA(r, MAX(r)), BYROW(A1:B2, f))", "D1:D2"),
                       [.number(2), .number(4)], "lambda qua LET")
    }

    func testByRowErrorCellInRow() {
        let e = engine()
        e.setFormula("=1/0", sheet: "Data", at: "B1")
        XCTAssertEqual(cse(e, "=BYROW(A1:B2, LAMBDA(r, SUM(r)))", "D1:D2"),
                       [.error("#DIV/0!"), .number(7)],
                       "ô lỗi trong hàng lan vào kết quả của đúng hàng đó")
    }

    // MARK: BYCOL

    func testByColBasic() {
        let e = engine()
        XCTAssertEqual(cse(e, "=BYCOL(A1:B2, LAMBDA(c, SUM(c)))", "D1:E1"),
                       [.number(4), .number(6)], "cột 1: 1+3; cột 2: 2+4")
        XCTAssertEqual(cse(e, "=BYCOL(A1:B2, LAMBDA(c, MIN(c)))", "D1:E1"),
                       [.number(1), .number(2)], "giá trị nhỏ nhất mỗi cột")
        XCTAssertEqual(calc(e, "=BYCOL({1;2;3}, LAMBDA(c, SUM(c)))"), .number(6),
                       "một cột duy nhất → kết quả 1x1")
    }

    func testByColWrongArgs() {
        let e = engine()
        XCTAssertEqual(calc(e, "=BYCOL(A1:B2)"), .error("#VALUE!"), "thiếu lambda")
        XCTAssertEqual(calc(e, "=BYCOL(A1:B2, LAMBDA(x,y,x))"), .error("#VALUE!"),
                       "lambda 2 tham số, BYCOL chỉ cho 1")
        XCTAssertEqual(calc(e, "=BYCOL(A1:B2, \"x\")"), .error("#VALUE!"), "không phải lambda")
    }

    func testByColLambdaReturnsArrayIsCalcError() {
        XCTAssertEqual(calc(engine(), "=BYCOL(A1:B2, LAMBDA(c, c))"), .error("#CALC!"),
                       "lambda trả nguyên cột (mảng 2x1) thì mỗi cột phải là một giá trị đơn — Excel #CALC! (lát 395 sửa khóa #VALUE! chưa kiểm chứng)")
    }

    // MARK: SCAN

    func testScanBasic() {
        let e = engine()
        XCTAssertEqual(cse(e, "=SCAN(0, {1,2,3,4}, LAMBDA(a,v,a+v))", "D1:G1"),
                       [.number(1), .number(3), .number(6), .number(10)],
                       "cộng dồn 1, 1+2, +3, +4")
        XCTAssertEqual(cse(e, "=SCAN(0, A1:B2, LAMBDA(a,v,a+v))", "D1:E2"),
                       [.number(1), .number(3), .number(6), .number(10)],
                       "duyệt theo hàng trên mảng 2x2")
        XCTAssertEqual(cse(e, "=SCAN(10, {1,2}, LAMBDA(a,v,a+v))", "D1:E1"),
                       [.number(11), .number(13)], "giá trị đầu 10")
    }

    func testScanConcat() {
        let e = engine()
        XCTAssertEqual(cse(e, "=SCAN(\"\", {\"a\",\"b\"}, LAMBDA(a,v,a&v))", "D1:E1"),
                       [.string("a"), .string("ab")], "acc là chuỗi, nối dồn")
    }

    func testScanWrongArgs() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SCAN(0, A1:B2)"), .error("#VALUE!"), "thiếu lambda")
        XCTAssertEqual(calc(e, "=SCAN(0, A1:B2, LAMBDA(x, x))"), .error("#VALUE!"),
                       "lambda 1 tham số, SCAN cần 2")
        XCTAssertEqual(calc(e, "=SCAN(0, A1:B2, 5)"), .error("#VALUE!"), "không phải lambda")
        XCTAssertEqual(calc(e, "=SCAN(0, A1:B2, LAMBDA(a,v,a+v), 1)"), .error("#VALUE!"),
                       "thừa đối số")
        XCTAssertEqual(calc(e, "=SCAN(1/0, A1:B2, LAMBDA(a,v,a+v))"), .error("#DIV/0!"),
                       "giá trị đầu là lỗi → lan nguyên vẹn")
    }

    func testScanErrorPropagates() {
        let e = engine()
        e.setFormula("=1/0", sheet: "Data", at: "A1")
        XCTAssertEqual(calc(e, "=SCAN(0, A1:B2, LAMBDA(a,v,a+v))"), .error("#DIV/0!"),
                       "phần tử mảng là lỗi thì lỗi lan ra")
        XCTAssertEqual(calc(engine(), "=SCAN(0, A1:B2, LAMBDA(a,v,1/0))"), .error("#DIV/0!"),
                       "thân lambda lỗi ở bước đầu thì lan ra")
    }

    // MARK: REDUCE

    func testReduceBasic() {
        let e = engine()
        XCTAssertEqual(calc(e, "=REDUCE(0, A1:B2, LAMBDA(a,v,a+v))"), .number(10), "1+2+3+4")
        XCTAssertEqual(calc(e, "=REDUCE(1, {1,2,3,4}, LAMBDA(a,v,a*v))"), .number(24),
                       "tích dồn 1*1*2*3*4")
        XCTAssertEqual(calc(e, "=REDUCE(10, {1,2}, LAMBDA(a,v,a-v))"), .number(7),
                       "10-1-2")
    }

    func testReduceWrongArgs() {
        let e = engine()
        XCTAssertEqual(calc(e, "=REDUCE(0, A1:B2)"), .error("#VALUE!"), "thiếu lambda")
        XCTAssertEqual(calc(e, "=REDUCE(0, A1:B2, LAMBDA(x, x))"), .error("#VALUE!"),
                       "lambda 1 tham số, REDUCE cần 2")
        XCTAssertEqual(calc(e, "=REDUCE(0, A1:B2, \"x\")"), .error("#VALUE!"), "không phải lambda")
        XCTAssertEqual(calc(e, "=REDUCE(1/0, A1:B2, LAMBDA(a,v,a+v))"), .error("#DIV/0!"),
                       "giá trị đầu là lỗi → lan nguyên vẹn")
    }

    func testReduceReturnsArray() {
        let e = engine()
        XCTAssertEqual(cse(e, "=REDUCE({10,20}, {1}, LAMBDA(a,v,a))", "D1:E1"),
                       [.number(10), .number(20)],
                       "acc cuối là mảng thì trả nguyên mảng để tràn")
    }

    func testReduceErrorElementPropagates() {
        let e = engine()
        e.setFormula("=1/0", sheet: "Data", at: "A1")
        XCTAssertEqual(calc(e, "=REDUCE(0, A1:B2, LAMBDA(a,v,a+v))"), .error("#DIV/0!"),
                       "phần tử mảng là lỗi thì lỗi lan ra")
    }

    // MARK: MAKEARRAY

    func testMakeArrayBasic() {
        let e = engine()
        XCTAssertEqual(cse(e, "=MAKEARRAY(2,3,LAMBDA(r,c,r*10+c))", "D1:F2"),
                       [.number(11), .number(12), .number(13),
                        .number(21), .number(22), .number(23)],
                       "chỉ số 1-based: hàng 1 → 11,12,13; hàng 2 → 21,22,23")
        XCTAssertEqual(calc(e, "=MAKEARRAY(1,1,LAMBDA(r,c,42))"), .number(42),
                       "mảng 1x1 → giá trị đơn")
        XCTAssertEqual(calc(e, "=SUM(MAKEARRAY(2,2,LAMBDA(r,c,1)))"), .number(4),
                       "mảng toàn 1, tổng 4")
        XCTAssertEqual(cse(e, "=MAKEARRAY(3,1,LAMBDA(r,c,r*r))", "D1:D3"),
                       [.number(1), .number(4), .number(9)], "một cột: bình phương chỉ số hàng")
    }

    func testMakeArrayBadDimsIsValueError() {
        let e = engine()
        XCTAssertEqual(calc(e, "=MAKEARRAY(0,2,LAMBDA(r,c,1))"), .error("#VALUE!"), "0 hàng")
        XCTAssertEqual(calc(e, "=MAKEARRAY(2,0,LAMBDA(r,c,1))"), .error("#VALUE!"), "0 cột")
        XCTAssertEqual(calc(e, "=MAKEARRAY(-1,2,LAMBDA(r,c,1))"), .error("#VALUE!"), "âm")
        XCTAssertEqual(calc(e, "=MAKEARRAY(2,-3,LAMBDA(r,c,1))"), .error("#VALUE!"), "cột âm")
        XCTAssertEqual(calc(e, "=MAKEARRAY(2.5,2,LAMBDA(r,c,1))"), .error("#VALUE!"),
                       "không nguyên: lát 29 chốt nghiêm ngặt, không cắt phần lẻ")
        XCTAssertEqual(calc(e, "=MAKEARRAY(2,2.9,LAMBDA(r,c,1))"), .error("#VALUE!"), "cột không nguyên")
        XCTAssertEqual(calc(e, "=MAKEARRAY(\"x\",2,LAMBDA(r,c,1))"), .error("#VALUE!"), "không phải số")
    }

    func testMakeArrayWrongArgs() {
        let e = engine()
        XCTAssertEqual(calc(e, "=MAKEARRAY(2,2)"), .error("#VALUE!"), "thiếu lambda")
        XCTAssertEqual(calc(e, "=MAKEARRAY()"), .error("#VALUE!"), "không có đối số")
        XCTAssertEqual(calc(e, "=MAKEARRAY(2,2,5)"), .error("#VALUE!"), "không phải lambda")
        XCTAssertEqual(calc(e, "=MAKEARRAY(2,2,LAMBDA(x,x))"), .error("#VALUE!"),
                       "lambda 1 tham số, MAKEARRAY cần 2")
        XCTAssertEqual(calc(e, "=MAKEARRAY(2,2,LAMBDA(r,c,r),1)"), .error("#VALUE!"), "thừa đối số")
    }

    func testMakeArrayErrorArgPropagates() {
        XCTAssertEqual(calc(engine(), "=MAKEARRAY(1/0,2,LAMBDA(r,c,1))"), .error("#DIV/0!"),
                       "hàng là lỗi → lan nguyên vẹn")
        XCTAssertEqual(calc(engine(), "=MAKEARRAY(2,1/0,LAMBDA(r,c,1))"), .error("#DIV/0!"),
                       "cột là lỗi → lan nguyên vẹn")
        XCTAssertEqual(calc(engine(), "=MAKEARRAY(2,2,1/0)"), .error("#DIV/0!"),
                       "lambda là lỗi → lan nguyên vẹn")
    }

    func testMakeArrayOversizeIsCalcError() {
        XCTAssertEqual(calc(engine(), "=MAKEARRAY(2000,2000,LAMBDA(r,c,1))"), .error("#CALC!"),
                       "4.000.000 ô vượt giới hạn 1.000.000 phần tử")
    }

    // MARK: MMULT / MUNIT (lát 34)

    func testMmultSquareViaCSE() {
        let e = engine()
        e.setValue(.number(5), sheet: "Data", at: "C1")
        e.setValue(.number(6), sheet: "Data", at: "D1")
        e.setValue(.number(7), sheet: "Data", at: "C2")
        e.setValue(.number(8), sheet: "Data", at: "D2")
        XCTAssertEqual(cse(e, "=MMULT(A1:B2,C1:D2)", "F1:G2"),
                       [.number(19), .number(22), .number(43), .number(50)],
                       "1*5+2*7=19, 1*6+2*8=22, 3*5+4*7=43, 3*6+4*8=50")
    }

    func testMmultRectangularViaCSE() {
        XCTAssertEqual(cse(engine(), "=MMULT({1,2,3;4,5,6},{7,8;9,10;11,12})", "D1:E2"),
                       [.number(58), .number(64), .number(139), .number(154)],
                       "2x3 · 3x2 = 2x2")
    }

    func testMmultVectorAndScalar() {
        XCTAssertEqual(calc(engine(), "=MMULT({1,2,3},{4;5;6})"), .number(32),
                       "1*4+2*5+3*6=32, tích vô hướng ra 1x1")
        XCTAssertEqual(calc(engine(), "=MMULT(2,3)"), .number(6), "vô hướng coi như 1x1")
    }

    func testMmultInSum() {
        let e = engine()
        e.setValue(.number(5), sheet: "Data", at: "C1")
        e.setValue(.number(6), sheet: "Data", at: "D1")
        e.setValue(.number(7), sheet: "Data", at: "C2")
        e.setValue(.number(8), sheet: "Data", at: "D2")
        XCTAssertEqual(calc(e, "=SUM(MMULT(A1:B2,C1:D2))"), .number(134), "19+22+43+50")
    }

    func testMmultDimensionMismatchAndArgCount() {
        XCTAssertEqual(calc(engine(), "=MMULT(A1:B2,A1:C1)"), .error("#VALUE!"),
                       "2 cột ≠ 1 hàng")
        XCTAssertEqual(calc(engine(), "=MMULT(A1:B2)"), .error("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc(engine(), "=MMULT(A1:B2,C1:D2,A1)"), .error("#VALUE!"), "thừa đối số")
        XCTAssertEqual(calc(engine(), "=MMULT({1e308,1e308},{1e308;1e308})"), .error("#NUM!"),
                       "tràn số → #NUM!")
    }

    func testMmultTextAndEmptyAreValueError() {
        let e = engine()
        e.setValue(.string("x"), sheet: "Data", at: "C1")
        e.setValue(.number(6), sheet: "Data", at: "D1")
        e.setValue(.number(7), sheet: "Data", at: "C2")
        e.setValue(.number(8), sheet: "Data", at: "D2")
        XCTAssertEqual(calc(e, "=MMULT(A1:B2,C1:D2)"), .error("#VALUE!"), "ô chữ → #VALUE!")
        XCTAssertEqual(calc(engine(), "=MMULT(A1:B2,A1:C2)"), .error("#VALUE!"),
                       "C1:C2 rỗng → #VALUE! (2x2 · 2x3, khớp chiều nhưng có ô rỗng)")
        let e3 = engine()
        e3.setValue(.string("3"), sheet: "Data", at: "C1")
        e3.setValue(.number(6), sheet: "Data", at: "D1")
        e3.setValue(.number(7), sheet: "Data", at: "C2")
        e3.setValue(.number(8), sheet: "Data", at: "D2")
        XCTAssertEqual(calc(e3, "=MMULT(A1:B2,C1:D2)"), .error("#VALUE!"),
                       "chuỗi số vẫn là chuỗi → #VALUE!")
    }

    func testMmultBoolCoercedAndErrorPropagates() {
        let e = engine()
        e.setValue(.bool(true), sheet: "Data", at: "C1")
        e.setValue(.number(2), sheet: "Data", at: "D1")
        e.setValue(.number(3), sheet: "Data", at: "C2")
        e.setValue(.number(4), sheet: "Data", at: "C3")
        XCTAssertEqual(calc(e, "=MMULT(C1:D1,C2:C3)"), .number(11),
                       "TRUE→1: 1*3+2*4=11")
        let e2 = engine()
        e2.setFormula("=1/0", sheet: "Data", at: "C1")
        e2.setValue(.number(6), sheet: "Data", at: "D1")
        e2.setValue(.number(7), sheet: "Data", at: "C2")
        e2.setValue(.number(8), sheet: "Data", at: "D2")
        XCTAssertEqual(calc(e2, "=MMULT(A1:B2,C1:D2)"), .error("#DIV/0!"),
                       "ô lỗi trong mảng → lan nguyên vẹn")
    }

    func testMunitBasic() {
        XCTAssertEqual(cse(engine(), "=MUNIT(2)", "D1:E2"),
                       [.number(1), .number(0), .number(0), .number(1)])
        XCTAssertEqual(cse(engine(), "=MUNIT(3)", "D1:F3"),
                       [.number(1), .number(0), .number(0),
                        .number(0), .number(1), .number(0),
                        .number(0), .number(0), .number(1)])
        XCTAssertEqual(calc(engine(), "=MUNIT(1)"), .number(1), "cấp 1 ra 1x1")
    }

    func testMunitTruncatesAndRejects() {
        XCTAssertEqual(cse(engine(), "=MUNIT(2.7)", "D1:E2"),
                       [.number(1), .number(0), .number(0), .number(1)],
                       "2.7 cắt về 2 như SEQUENCE")
        XCTAssertEqual(calc(engine(), "=MUNIT(0)"), .error("#VALUE!"))
        XCTAssertEqual(calc(engine(), "=MUNIT(-2)"), .error("#VALUE!"))
        XCTAssertEqual(calc(engine(), "=MUNIT(\"x\")"), .error("#VALUE!"))
        XCTAssertEqual(calc(engine(), "=MUNIT()"), .error("#VALUE!"))
        XCTAssertEqual(calc(engine(), "=MUNIT(2,2)"), .error("#VALUE!"))
        XCTAssertEqual(calc(engine(), "=MUNIT(1/0)"), .error("#DIV/0!"), "lỗi lan nguyên vẹn")
    }

    func testMunitOversizeIsCalcError() {
        XCTAssertEqual(calc(engine(), "=MUNIT(2000)"), .error("#CALC!"),
                       "2000² = 4.000.000 ô vượt giới hạn 1.000.000 phần tử")
    }

    func testMmultIdentityProperty() {
        XCTAssertEqual(cse(engine(), "=MMULT(MUNIT(2),A1:B2)", "D1:E2"),
                       [.number(1), .number(2), .number(3), .number(4)],
                       "đơn vị nhân vào giữ nguyên ma trận")
        XCTAssertEqual(calc(engine(), "=SUM(MMULT(A1:B2,MUNIT(2)))"), .number(10),
                       "nhân phải cũng giữ nguyên: 1+2+3+4")
    }

    // MARK: EXPAND (lát 35)

    func testExpandBasicViaCSE() {
        XCTAssertEqual(cse(engine(), "=EXPAND(A1:B2,3,3)", "D1:F3"),
                       [.number(1), .number(2), .error("#N/A"),
                        .number(3), .number(4), .error("#N/A"),
                        .error("#N/A"), .error("#N/A"), .error("#N/A")],
                       "2x2 mở thành 3x3, ô mới đệm #N/A mặc định")
    }

    func testExpandWithPadValue() {
        XCTAssertEqual(cse(engine(), "=EXPAND(A1:B2,3,3,0)", "D1:F3"),
                       [.number(1), .number(2), .number(0),
                        .number(3), .number(4), .number(0),
                        .number(0), .number(0), .number(0)],
                       "đệm 0 thay cho #N/A")
        XCTAssertEqual(cse(engine(), "=EXPAND(A1:B2,2,3,\"x\")", "D1:F2"),
                       [.number(1), .number(2), .string("x"),
                        .number(3), .number(4), .string("x")],
                       "đệm chuỗi cũng được")
    }

    func testExpandRowsOnlyKeepsColumns() {
        XCTAssertEqual(cse(engine(), "=EXPAND(A1:B2,4)", "D1:E4"),
                       [.number(1), .number(2),
                        .number(3), .number(4),
                        .error("#N/A"), .error("#N/A"),
                        .error("#N/A"), .error("#N/A")],
                       "chỉ cho hàng: giữ nguyên 2 cột")
        XCTAssertEqual(cse(engine(), "=EXPAND(A1:B2,2,2)", "D1:E2"),
                       [.number(1), .number(2), .number(3), .number(4)],
                       "cùng kích thước giữ nguyên mảng")
    }

    func testExpandTruncatesAndRejects() {
        XCTAssertEqual(cse(engine(), "=EXPAND(A1:B2,2.7,2.9)", "D1:E2"),
                       [.number(1), .number(2), .number(3), .number(4)],
                       "2.7/2.9 cắt về 2 như SEQUENCE")
        XCTAssertEqual(calc(engine(), "=EXPAND(A1:B2,1,2)"), .error("#VALUE!"),
                       "hàng nhỏ hơn gốc")
        XCTAssertEqual(calc(engine(), "=EXPAND(A1:B2,2,1)"), .error("#VALUE!"),
                       "cột nhỏ hơn gốc")
        XCTAssertEqual(calc(engine(), "=EXPAND(A1:B2,0,2)"), .error("#VALUE!"),
                       "hàng 0")
        XCTAssertEqual(calc(engine(), "=EXPAND(A1:B2,\"x\",2)"), .error("#VALUE!"),
                       "hàng không phải số")
        XCTAssertEqual(calc(engine(), "=EXPAND(A1:B2)"), .error("#VALUE!"),
                       "thiếu đối số")
        XCTAssertEqual(calc(engine(), "=EXPAND(A1:B2,3,3,0,0)"), .error("#VALUE!"),
                       "thừa đối số")
    }

    func testExpandErrorPropagatesAndSourcePassesThrough() {
        XCTAssertEqual(calc(engine(), "=EXPAND(A1:B2,1/0,2)"), .error("#DIV/0!"),
                       "lỗi trong đối số hàng lan nguyên vẹn")
        XCTAssertEqual(calc(engine(), "=EXPAND(A1:B2,3,3,1/0)"), .error("#DIV/0!"),
                       "lỗi trong đối số đệm lan nguyên vẹn")
        let e = engine()
        e.setFormula("=1/0", sheet: "Data", at: "C1")
        e.setValue(.number(6), sheet: "Data", at: "D1")
        XCTAssertEqual(cse(e, "=EXPAND(C1:D1,2,2)", "F1:G2"),
                       [.error("#DIV/0!"), .number(6),
                        .error("#N/A"), .error("#N/A")],
                       "ô lỗi trong mảng nguồn đi qua nguyên vẹn")
    }

    func testExpandOversizeIsCalcError() {
        // M7 lat 431: tran phan tu cua ham mang dong la 4.000.000 (nang tu
        // 1.000.000 o lat 429 cho hop nhat toan cot xep chong) — 2000x2000
        // = dung tran nen hop le, 2001x2000 vuot tran -> #CALC!. Khoa cu
        // (2000x2000 -> #CALC! theo tran 1M) sua co chung cu; bien tran
        // tren Excel that hoi P1 cau 92.
        XCTAssertEqual(calc(engine(), "=INDEX(EXPAND(A1,2000,2000),2000,2000)"), .error("#N/A"),
                       "2000x2000 = 4.000.000 o dung tran, o cuoi la dem #N/A (lat 431)")
        XCTAssertEqual(calc(engine(), "=EXPAND(A1,2001,2000)"), .error("#CALC!"),
                       "2001x2000 = 4.002.000 o vuot tran 4.000.000 phan tu (lat 431)")
    }

    func testExpandCombined() {
        XCTAssertEqual(calc(engine(), "=SUM(EXPAND(A1:B2,3,3,0))"), .number(10),
                       "1+2+3+4, đệm 0 không đổi tổng")
        XCTAssertEqual(cse(engine(), "=EXPAND(SEQUENCE(2,2),3,3,9)", "D1:F3"),
                       [.number(1), .number(2), .number(9),
                        .number(3), .number(4), .number(9),
                        .number(9), .number(9), .number(9)],
                       "SEQUENCE {1,2;3,4} mở thành 3x3 đệm 9")
    }

    // MARK: Toán tử giao ngầm "@" (M7 lát 36, INBOX-MAC #17)
    /// Quy tắc Excel: vùng 1 cột lấy ô cùng hàng, vùng 1 hàng lấy ô cùng cột,
    /// vùng nhiều hàng × nhiều cột lấy chính ô công thức (phải nằm trong vùng),
    /// mảng tràn lấy phần tử góc trên-trái; ngoài vùng → #VALUE!;
    /// giao nhau tại chính ô công thức → tham chiếu vòng → #REF!.

    func testAtSingleColumnRangePicksRow() {
        let e = engine()
        XCTAssertEqual(calc(e, "=@A1:A2", at: "B2"), .number(3), "cột A, hàng 2 → A2 = 3")
        XCTAssertEqual(calc(e, "=@A1:A2", at: "B1"), .number(1), "cột A, hàng 1 → A1 = 1")
        XCTAssertEqual(calc(e, "=@A1:A2", at: "B5"), .error("#VALUE!"), "hàng 5 ngoài vùng")
    }

    func testAtSingleRowRangePicksColumn() {
        let e = engine()
        XCTAssertEqual(calc(e, "=@A1:B1", at: "B2"), .number(2), "hàng 1, cột B → B1 = 2")
        XCTAssertEqual(calc(e, "=@A1:B1", at: "A2"), .number(1), "hàng 1, cột A → A1 = 1")
        XCTAssertEqual(calc(e, "=@A1:B1", at: "C1"), .error("#VALUE!"), "cột C ngoài vùng")
    }

    func testAtRectangularRangeSelfIntersectIsCircular() {
        XCTAssertEqual(calc(engine(), "=@A1:B2", at: "B2"), .error("#REF!"),
                       "giao nhau tại chính ô công thức B2 → tham chiếu vòng")
        XCTAssertEqual(calc(engine(), "=@A1:B2", at: "A1"), .error("#REF!"),
                       "A1 cũng tự tham chiếu")
        XCTAssertEqual(calc(engine(), "=@A1:B2", at: "A3"), .error("#VALUE!"), "hàng 3 ngoài vùng")
        XCTAssertEqual(calc(engine(), "=@A1:B2", at: "C2"), .error("#VALUE!"), "cột C ngoài vùng")
    }

    func testAtSingleCellScalarAndDouble() {
        XCTAssertEqual(calc(engine(), "=@A1"), .number(1), "vùng 1 ô → chính nó")
        XCTAssertEqual(calc(engine(), "=@5"), .number(5), "scalar giữ nguyên")
        XCTAssertEqual(calc(engine(), "=@@A1"), .number(1), "@ kép vô hại")
        XCTAssertEqual(calc(engine(), "=@"), .error("#NAME?"), "@ trơ trọi → lỗi cú pháp")
    }

    func testAtSpilledFunctionReturnsTopLeft() {
        XCTAssertEqual(calc(engine(), "=@SEQUENCE(3)"), .number(1), "mảng tràn: mỏ neo là ô công thức → phần tử đầu")
        XCTAssertEqual(calc(engine(), "=@SORT({3;1;2})"), .number(1), "SORT {1;2;3} → góc trên-trái = 1")
        XCTAssertEqual(calc(engine(), "=@{10,20;30,40}"), .number(10), "hằng mảng 2x2 → 10")
    }

    func testAtWholeColumnAndRow() {
        let e = engine()
        e.setValue(.number(9), sheet: "Data", at: "A3")
        XCTAssertEqual(calc(e, "=@A:A", at: "B3"), .number(9), "cả cột A, hàng 3 → A3 = 9")
        XCTAssertEqual(calc(e, "=@1:1", at: "B2"), .number(2), "cả hàng 1, cột B → B1 = 2")
    }

    func testAtCrossSheet() {
        let e = engine()
        e.addSheet("Other")
        e.setFormula("=@Data!A1:B2", sheet: "Other", at: "B2")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Other", at: "B2"), .number(4),
                       "giao ngầm dùng hàng/cột ô công thức dù vùng ở sheet khác")
    }

    func testAtPropagatesErrorCell() {
        let e = engine()
        e.setFormula("=1/0", sheet: "Data", at: "A1")
        XCTAssertEqual(calc(e, "=@A1:A2", at: "B1"), .error("#DIV/0!"), "ô giao nhau bị lỗi lan nguyên vẹn")
    }

    func testAtInsideFunctionAndBinary() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(@A1:A2)", at: "B2"), .number(3), "@ trong đối số hàm → SUM(3)")
        XCTAssertEqual(calc(e, "=@A1:A2+10", at: "B1"), .number(11), "1 + 10")
        XCTAssertEqual(calc(e, "=@A1:A2+1", at: "Z99"), .error("#VALUE!"), "không giao nhau → lỗi lan qua phép +")
    }

    func testAtRecalculatesOnDependencyChange() {
        let e = engine()
        e.setFormula("=6*7", sheet: "Data", at: "B2")
        XCTAssertEqual(calc(e, "=@B1:B3", at: "A2"), .number(42),
                       "B2 là ô công thức xếp sau A2: chỉ tính đúng khi cạnh phụ thuộc @ được theo dõi")
        e.setFormula("=6*8", sheet: "Data", at: "B2")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "A2"), .number(48), "đổi B2 → @B1:B3 tại A2 tính lại")
    }

    func testAtInsideCSE() {
        let e = engine()
        XCTAssertEqual(cse(e, "=@A1:A2", "D1:D2"), [.number(1), .number(3)],
                       "CSE: mỗi ô lấy hàng của chính nó trong cột A")
        XCTAssertEqual(cse(e, "=@SEQUENCE(2,2)", "D1:E2"),
                       [.number(1), .number(2), .number(3), .number(4)],
                       "CSE: @ trên mảng lấy theo vị trí từng ô")
    }

    // MARK: Toán tử tràn "#" (M7 lát 37)

    func testSpillSumSequence() {
        // M7 lát 111: neo tràn đặt ở D1 (vùng D1:D3 trống) — neo ở A1 sẽ
        // #SPILL! vì fixture engine() đã có A2 = 3, đúng như Excel thật.
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(D1#)"), .number(6), "SEQUENCE(3) = 1+2+3")
        XCTAssertEqual(calc(e, "=COUNT(D1#)"), .number(3))
        XCTAssertEqual(calc(e, "=SUM(D1#*2)"), .number(12), "tràn * 2 theo từng phần tử")
    }

    func testSpillMatrixAndRow() {
        // M7 lát 111: neo tràn ở D1 như trên (A1:A2 có dữ liệu fixture).
        let e = engine()
        e.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(D1#)"), .number(10), "1+2+3+4")
        e.setFormula("=TRANSPOSE({1,2,3})", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(D1#)"), .number(6), "hàng tràn 1x3")
    }

    func testSpillSingleCellResult() {
        let e = engine()
        e.setFormula("=SEQUENCE(1)", sheet: "Data", at: "A1")
        XCTAssertEqual(calc(e, "=A1#"), .number(1), "tràn 1 ô → chính giá trị đó")
        XCTAssertEqual(calc(e, "=SUM(A1#)"), .number(1))
    }

    func testSpillBareFormulaIsTopLeft() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        // M7 lát 90: D1# là mảng tràn [1,2,3] → ô đơn lấy góc trên-trái 1.
        // Engine chưa tràn giá trị sang ô kề — chỉ giá trị mỏ neo là đúng.
        // (M7 lát 111: neo ở D1 vì A2 = 3 trong fixture sẽ chặn tràn ở A1.)
        XCTAssertEqual(calc(e, "=D1#"), .number(1))
    }

    func testSpillAnchorNotFormula() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(A1#)"), .error("#VALUE!"), "A1 là hằng 1, không tràn")
        XCTAssertEqual(calc(e, "=SUM(C9#)"), .error("#VALUE!"), "ô trống không tràn")
        e.setFormula("=6*7", sheet: "Data", at: "A1")
        XCTAssertEqual(calc(e, "=SUM(A1#)"), .error("#VALUE!"), "công thức scalar không tràn")
        e.setFormula("=1/0", sheet: "Data", at: "A1")
        XCTAssertEqual(calc(e, "=SUM(A1#)"), .error("#VALUE!"), "công thức lỗi không tràn")
    }

    func testSpillAnchorRangeFormula() {
        let e = engine()
        e.setValue(.number(6), sheet: "Data", at: "B3")
        e.setFormula("=B1:B3", sheet: "Data", at: "A1")
        XCTAssertEqual(calc(e, "=SUM(A1#)"), .number(12), "B1:B3 = 2+4+6")
    }

    func testSpillInvalidAnchors() {
        XCTAssertEqual(calc(engine(), "=SUM(A1:B2#)"), .error("#VALUE!"), "neo phải là một ô")
        XCTAssertEqual(calc(engine(), "=SUM(SEQUENCE(3)#)"), .error("#VALUE!"), "hàm trần không phải tham chiếu")
        XCTAssertEqual(calc(engine(), "=SUM({1,2}#)"), .error("#VALUE!"), "hằng mảng không phải tham chiếu")
        XCTAssertEqual(calc(engine(), "=SUM(NoSheet!A1#)"), .error("#REF!"), "sheet không còn → #REF!")
        XCTAssertEqual(calc(engine(), "=SUM(BadName#)"), .error("#NAME?"), "tên lạ → #NAME?")
    }

    func testSpillCrossSheetAndCase() {
        let e = engine()
        e.addSheet("Other")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.setFormula("=SUM(Data!D1#)", sheet: "Other", at: "B2")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Other", at: "B2"), .number(6))
        XCTAssertEqual(calc(e, "=SUM(d1#)"), .number(6), "chữ thường vẫn nhận")
        XCTAssertEqual(calc(e, "=SUM($D$1#)"), .number(6), "$ tuyệt đối vẫn nhận")
    }

    func testSpillChain() {
        // M7 lát 111: neo ở D1, mắt xích ở E1 (B1:B3 chứa B2 = 4 của fixture).
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.setFormula("=D1#", sheet: "Data", at: "E1")
        XCTAssertEqual(calc(e, "=SUM(E1#)"), .number(6), "chuỗi tràn E1# → D1# → SEQUENCE")
    }

    func testSpillCircularIsRef() {
        let e = engine()
        e.setFormula("=A1#", sheet: "Data", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "A1"), .error("#REF!"), "tự tham chiếu tràn → vòng")
        e.setFormula("=SUM(B1#)", sheet: "Data", at: "A1")
        e.setFormula("=SUM(A1#)", sheet: "Data", at: "B1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "A1"), .error("#REF!"), "vòng chéo qua tràn")
        XCTAssertEqual(e.value(sheet: "Data", at: "B1"), .error("#REF!"))
    }

    func testSpillCSEAnchorIsValueError() {
        let e = engine()
        XCTAssertEqual(cse(e, "=TRANSPOSE(A1:B2)", "D1:E2"),
                       [.number(1), .number(3), .number(2), .number(4)])
        XCTAssertEqual(calc(e, "=SUM(D1#)"), .error("#VALUE!"), "CSE không tràn")
    }

    func testSpillWithAtAndNamedRange() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        // M7 lát 266: `@` trên tràn là giao ngầm theo hàng (MS Support:
        // range → ô cùng hàng/cột với ô công thức), không phải góc trên-trái
        // như kỳ vọng cũ. Ô công thức mặc định Z99 (hàng 99 ngoài D1:D3)
        // → #VALUE!; đặt ở hàng 2 thì lấy đúng ô D2 = 2.
        XCTAssertEqual(calc(e, "=@D1#"), .error("#VALUE!"), "@ trên tràn, hàng 99 ngoài D1:D3 → #VALUE!")
        XCTAssertEqual(calc(e, "=@D1#", at: "A2"), .number(2), "@ trên tràn, hàng 2 → D2 = 2")
        e.defineName("SpillSrc", sheet: "Data", range: CellRange("D1:D1")!)
        XCTAssertEqual(calc(e, "=SUM(SpillSrc#)"), .number(6), "tên vùng 1 ô neo tràn")
    }

    func testSpillRecalculatesOnDependencyChange() {
        let e = engine()
        e.setFormula("=SEQUENCE(B1)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(D1#)"), .number(3), "SEQUENCE(2) = 1+2")
        e.setValue(.number(3), sheet: "Data", at: "B1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z99"), .number(6), "đổi B1 → SEQUENCE(3) → SUM 6")
    }

    // MARK: Kết hợp (lát 29)

    func testLambdaHelpersCombined() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(MAP(BYROW(A1:B2,LAMBDA(r,SUM(r))),LAMBDA(x,x*2)))"),
                       .number(20), "BYROW {3;7} → MAP {6;14} → SUM 20")
        XCTAssertEqual(calc(e, "=SUM(MAP(SCAN(0,{1,2,3},LAMBDA(a,v,a+v)),LAMBDA(x,x+1)))"),
                       .number(13), "SCAN {1,3,6} → MAP {2,4,7} → SUM 13")
        XCTAssertEqual(calc(e, "=REDUCE(0, BYCOL(A1:B2,LAMBDA(c,SUM(c))), LAMBDA(a,v,a+v))"),
                       .number(10), "BYCOL {4,6} → REDUCE cộng dồn 10")
        XCTAssertEqual(cse(e, "=MAP(MAKEARRAY(2,2,LAMBDA(r,c,r+c)), LAMBDA(x, x*10))", "D1:E2"),
                       [.number(20), .number(30), .number(30), .number(40)],
                       "MAKEARRAY {2,3;3,4} → MAP x10")
    }

    // MARK: GROUPBY (M7 lát 38, INBOX-MAC #17)

    /// Dữ liệu nhóm: A = mặt hàng, B = khu vực, C = doanh số.
    /// Cable = 30+20+25 = 75; Hub = 40+10 = 50; Stand = 50; tổng chung 175.
    private func groupEngine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.setValue(.string("Item"), sheet: "Data", at: "A1")
        e.setValue(.string("Region"), sheet: "Data", at: "B1")
        e.setValue(.string("Amount"), sheet: "Data", at: "C1")
        let keys = ["Cable", "Hub", "Cable", "Stand", "Hub", "Cable"]
        let regions = ["North", "North", "South", "North", "South", "South"]
        let amounts = [30.0, 40.0, 20.0, 50.0, 10.0, 25.0]
        for i in 0..<6 {
            e.setValue(.string(keys[i]), sheet: "Data", at: "A\(i + 2)")
            e.setValue(.string(regions[i]), sheet: "Data", at: "B\(i + 2)")
            e.setValue(.number(amounts[i]), sheet: "Data", at: "C\(i + 2)")
        }
        return e
    }

    func testGroupBySumDefault() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A7,C2:C7,SUM,0,0)", "D1:E3"),
                       [.string("Cable"), .number(75), .string("Hub"), .number(50),
                        .string("Stand"), .number(50)],
                       "SUM theo mặt hàng, mặc định sắp tăng dần theo khóa")
    }

    func testGroupBySumGrandTotalDefault() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A7,C2:C7,SUM,0)", "D1:E4"),
                       [.string("Cable"), .number(75), .string("Hub"), .number(50),
                        .string("Stand"), .number(50), .string("Total"), .number(175)],
                       "total_depth bỏ trống = 1: tổng chung cuối")
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A7,C2:C7,SUM)", "D1:E4"),
                       [.string("Cable"), .number(75), .string("Hub"), .number(50),
                        .string("Stand"), .number(50), .string("Total"), .number(175)],
                       "mọi đối số tùy chọn bỏ trống vẫn có tổng chung")
    }

    func testGroupByGrandTotalTop() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A7,C2:C7,SUM,0,-1)", "D1:E4"),
                       [.string("Total"), .number(175), .string("Cable"), .number(75),
                        .string("Hub"), .number(50), .string("Stand"), .number(50)],
                       "total_depth -1: tổng chung đầu")
    }

    func testGroupByHeadersShow() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(A1:A7,C1:C7,SUM,3,0)", "D1:E4"),
                       [.string("Item"), .string("Amount"),
                        .string("Cable"), .number(75), .string("Hub"), .number(50),
                        .string("Stand"), .number(50)],
                       "field_headers 3: hiện tiêu đề nguồn")
    }

    func testGroupByHeadersHidden() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(A1:A7,C1:C7,SUM,1,0)", "D1:E3"),
                       [.string("Cable"), .number(75), .string("Hub"), .number(50),
                        .string("Stand"), .number(50)],
                       "field_headers 1: có tiêu đề nhưng không hiện, hàng 1 không thành nhóm")
    }

    func testGroupByHeadersGenerated() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A7,C2:C7,SUM,2,0)", "D1:E4"),
                       [.string("Row Field 1"), .string("Value 1"),
                        .string("Cable"), .number(75), .string("Hub"), .number(50),
                        .string("Stand"), .number(50)],
                       "field_headers 2: sinh tiêu đề chung")
    }

    func testGroupByHeadersAuto() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(A1:A7,C1:C7,SUM,,0)", "D1:E3"),
                       [.string("Cable"), .number(75), .string("Hub"), .number(50),
                        .string("Stand"), .number(50)],
                       "tự đoán: C1 chữ + C2 số → có tiêu đề nhưng 1 cột khóa nên không hiện")
        XCTAssertEqual(cse(e, "=GROUPBY(A1:B7,C1:C7,SUM,,0)", "D1:F6"),
                       [.string("Item"), .string("Region"), .string("Amount"),
                        .string("Cable"), .string("North"), .number(30),
                        .string("Cable"), .string("South"), .number(45),
                        .string("Hub"), .string("North"), .number(40),
                        .string("Hub"), .string("South"), .number(10),
                        .string("Stand"), .string("North"), .number(50)],
                       "tự đoán + 2 cột khóa → hiện tiêu đề nguồn")
    }

    func testGroupByMultiKey() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(A2:B7,C2:C7,SUM,0,0)", "D1:F5"),
                       [.string("Cable"), .string("North"), .number(30),
                        .string("Cable"), .string("South"), .number(45),
                        .string("Hub"), .string("North"), .number(40),
                        .string("Hub"), .string("South"), .number(10),
                        .string("Stand"), .string("North"), .number(50)],
                       "nhóm 2 cột khóa, sắp theo khóa 1 rồi khóa 2")
    }

    func testGroupBySubtotals() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(A2:B7,C2:C7,SUM,0,2)", "D1:F9"),
                       [.string("Cable"), .string("North"), .number(30),
                        .string("Cable"), .string("South"), .number(45),
                        .string("Cable"), .empty, .number(75),
                        .string("Hub"), .string("North"), .number(40),
                        .string("Hub"), .string("South"), .number(10),
                        .string("Hub"), .empty, .number(50),
                        .string("Stand"), .string("North"), .number(50),
                        .string("Stand"), .empty, .number(50),
                        .string("Total"), .empty, .number(175)],
                       "total_depth 2: tổng phụ sau mỗi nhóm tiền tố, cột khóa sâu để trống")
    }

    func testGroupBySubtotalsTop() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(A2:B7,C2:C7,SUM,0,-2)", "D1:F9"),
                       [.string("Total"), .empty, .number(175),
                        .string("Cable"), .empty, .number(75),
                        .string("Cable"), .string("North"), .number(30),
                        .string("Cable"), .string("South"), .number(45),
                        .string("Hub"), .empty, .number(50),
                        .string("Hub"), .string("North"), .number(40),
                        .string("Hub"), .string("South"), .number(10),
                        .string("Stand"), .empty, .number(50),
                        .string("Stand"), .string("North"), .number(50)],
                       "total_depth -2: tổng chung đầu, tổng phụ trước mỗi khối")
    }

    func testGroupByAverageCount() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A7,C2:C7,AVERAGE,0,0)", "D1:E3"),
                       [.string("Cable"), .number(25), .string("Hub"), .number(25),
                        .string("Stand"), .number(50)],
                       "AVERAGE: Cable (30+20+25)/3 = 25")
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A7,C2:C7,COUNT,0,0)", "D1:E3"),
                       [.string("Cable"), .number(3), .string("Hub"), .number(2),
                        .string("Stand"), .number(1)],
                       "COUNT đếm số")
    }

    func testGroupByCountaTextValues() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(B2:B7,A2:A7,COUNTA,0,0)", "D1:E2"),
                       [.string("North"), .number(3), .string("South"), .number(3)],
                       "COUNTA đếm cả chữ")
    }

    func testGroupByMedianMax() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A7,C2:C7,MEDIAN,0,0)", "D1:E3"),
                       [.string("Cable"), .number(25), .string("Hub"), .number(25),
                        .string("Stand"), .number(50)],
                       "MEDIAN: Cable {20,25,30} → 25; Hub {10,40} → 25")
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A7,C2:C7,MAX,0,0)", "D1:E3"),
                       [.string("Cable"), .number(30), .string("Hub"), .number(40),
                        .string("Stand"), .number(50)])
    }

    func testGroupByStdevPerCellError() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A7,C2:C7,STDEV,0,0)", "D1:E3"),
                       [.string("Cable"), .number(5),
                        .string("Hub"), .number(450.0.squareRoot()),
                        .string("Stand"), .error("#DIV/0!")],
                       "STDEV mẫu: Cable 5; Hub √450; Stand 1 giá trị → #DIV/0! chỉ ở ô đó")
    }

    func testGroupByPercentOf() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A7,C2:C7,PERCENTOF,0,0)", "D1:E3"),
                       [.string("Cable"), .number(75.0 / 175.0),
                        .string("Hub"), .number(50.0 / 175.0),
                        .string("Stand"), .number(50.0 / 175.0)],
                       "PERCENTOF: tỉ lệ trên tổng chung 175")
    }

    func testGroupBySortByValueDesc() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A7,C2:C7,SUM,0,0,-2)", "D1:E3"),
                       [.string("Cable"), .number(75), .string("Hub"), .number(50),
                        .string("Stand"), .number(50)],
                       "sort_order -2: giảm dần theo cột giá trị; hòa 50 giữ thứ tự xuất hiện")
    }

    func testGroupBySortVector() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(A2:B7,C2:C7,SUM,0,0,{-1,2})", "D1:F5"),
                       [.string("Stand"), .string("North"), .number(50),
                        .string("Hub"), .string("North"), .number(40),
                        .string("Hub"), .string("South"), .number(10),
                        .string("Cable"), .string("North"), .number(30),
                        .string("Cable"), .string("South"), .number(45)],
                       "sort vector {-1,2}: khóa 1 giảm dần, khóa 2 tăng dần")
    }

    func testGroupByFilter() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A7,C2:C7,SUM,0,0,,B2:B7=\"North\")", "D1:E3"),
                       [.string("Cable"), .number(30), .string("Hub"), .number(40),
                        .string("Stand"), .number(50)],
                       "filter chỉ giữ hàng North")
    }

    func testGroupByLambda() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A7,C2:C7,LAMBDA(x,SUM(x)*2),0,0)", "D1:E3"),
                       [.string("Cable"), .number(150), .string("Hub"), .number(100),
                        .string("Stand"), .number(100)],
                       "lambda nhận cột giá trị của nhóm")
    }

    func testGroupByLambdaDefinedName() throws {
        let e = groupEngine()
        e.defineNameExpression("DOUBLE_SUM", expr: try FormulaParser.parse("LAMBDA(x, SUM(x)*2)"))
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A7,C2:C7,DOUBLE_SUM,0,0)", "D1:E3"),
                       [.string("Cable"), .number(150), .string("Hub"), .number(100),
                        .string("Stand"), .number(100)],
                       "tên định nghĩa chứa lambda dùng làm hàm tổng hợp")
    }

    func testGroupByCaseSensitiveKeys() {
        let e = FormulaEngine()
        e.addSheet("Data")
        for (i, k) in ["Apple", "apple", "Apple"].enumerated() {
            e.setValue(.string(k), sheet: "Data", at: "A\(i + 2)")
            e.setValue(.number(Double(i + 1)), sheet: "Data", at: "B\(i + 2)")
        }
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A4,B2:B4,SUM,0,0)", "D1:E2"),
                       [.string("Apple"), .number(4), .string("apple"), .number(2)],
                       "GROUPBY phân biệt hoa/thường: Apple ≠ apple (khác UNIQUE)")
    }

    func testGroupByValueErrorPerCell() {
        let e = groupEngine()
        e.setFormula("=1/0", sheet: "Data", at: "C4")
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A7,C2:C7,SUM,0,0)", "D1:E3"),
                       [.string("Cable"), .error("#DIV/0!"), .string("Hub"), .number(50),
                        .string("Stand"), .number(50)],
                       "lỗi trong giá trị chỉ nằm ở ô tổng hợp của nhóm đó")
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A7,C2:C7,COUNT,0,0)", "D1:E3"),
                       [.string("Cable"), .number(2), .string("Hub"), .number(2),
                        .string("Stand"), .number(1)],
                       "COUNT bỏ qua ô lỗi")
        XCTAssertEqual(cse(e, "=GROUPBY(A2:A7,C2:C7,COUNTA,0,0)", "D1:E3"),
                       [.string("Cable"), .number(3), .string("Hub"), .number(2),
                        .string("Stand"), .number(1)],
                       "COUNTA đếm cả ô lỗi")
    }

    func testGroupByErrors() {
        let e = groupEngine()
        XCTAssertEqual(calc(e, "=GROUPBY(A2:A7,C2:C7)"), .error("#VALUE!"), "thiếu function")
        XCTAssertEqual(calc(e, "=GROUPBY(A2:A7,C2:C7,SUM,0,0,0,0,0,0)"), .error("#VALUE!"),
                       "thừa đối số")
        XCTAssertEqual(calc(e, "=GROUPBY(A2:A6,C2:C7,SUM)"), .error("#VALUE!"),
                       "lệch số hàng row_fields/values")
        XCTAssertEqual(calc(e, "=GROUPBY(A2:A7,C2:C7,FOO)"), .error("#NAME?"),
                       "tên hàm lạ → #NAME? như Excel")
        XCTAssertEqual(calc(e, "=GROUPBY(A2:A7,C2:C7,SUM,9)"), .error("#VALUE!"),
                       "field_headers ngoài 0-3")
        XCTAssertEqual(calc(e, "=GROUPBY(A2:A7,C2:C7,SUM,0,3)"), .error("#VALUE!"),
                       "total_depth |n| > 2")
        XCTAssertEqual(calc(e, "=GROUPBY(A2:A7,C2:C7,SUM,0,2)"), .error("#VALUE!"),
                       "total_depth 2 với 1 cột khóa → #VALUE!")
        XCTAssertEqual(calc(e, "=GROUPBY(A2:A7,C2:C7,SUM,0,0,5)"), .error("#VALUE!"),
                       "sort_order vượt số cột kết quả")
        XCTAssertEqual(calc(e, "=GROUPBY(A2:A7,C2:C7,SUM,0,0,0,B2:B6=\"North\")"),
                       .error("#VALUE!"), "filter sai dài")
        XCTAssertEqual(calc(e, "=GROUPBY(A2:A7,C2:C7,SUM,0,0,0,0,1)"), .error("#VALUE!"),
                       "field_relationship 1 (Table) chưa hỗ trợ")
        XCTAssertEqual(calc(e, "=GROUPBY(A2:A7,C2:C7,LAMBDA(x,y,x),0,0)"), .error("#VALUE!"),
                       "lambda tổng hợp phải nhận đúng 1 tham số")
        XCTAssertEqual(calc(e, "=GROUPBY(A2:A7,C2:C7,SUM,0,0,,B2:B7=\"West\")"),
                       .error("#CALC!"), "không hàng nào khớp → #CALC!")
    }

    // MARK: PIVOTBY (M7 lát 39, INBOX-MAC #17)

    /// Fixture PIVOTBY: A = mặt hàng, B = vùng, C = số tiền, D = năm.
    private func pivotEngine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        for (col, name) in ["A": "Item", "B": "Region", "C": "Amount", "D": "Year"] {
            e.setValue(.string(name), sheet: "Data", at: "\(col)1")
        }
        let keys = ["Cable", "Hub", "Cable", "Stand", "Hub", "Cable"]
        let regions = ["North", "North", "South", "North", "South", "South"]
        let amounts = [30.0, 40.0, 20.0, 50.0, 10.0, 25.0]
        let years = [2024.0, 2024.0, 2025.0, 2024.0, 2025.0, 2025.0]
        for i in 0..<6 {
            e.setValue(.string(keys[i]), sheet: "Data", at: "A\(i + 2)")
            e.setValue(.string(regions[i]), sheet: "Data", at: "B\(i + 2)")
            e.setValue(.number(amounts[i]), sheet: "Data", at: "C\(i + 2)")
            e.setValue(.number(years[i]), sheet: "Data", at: "D\(i + 2)")
        }
        return e
    }

    /// Fixture PIVOTBY 2 cột khóa cột: A = mặt hàng, B = vùng, C = năm, D = số tiền.
    private func pivotEngine2() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        for (col, name) in ["A": "Item", "B": "Region", "C": "Year", "D": "Amount"] {
            e.setValue(.string(name), sheet: "Data", at: "\(col)1")
        }
        let keys = ["Cable", "Hub", "Cable", "Stand", "Hub", "Cable"]
        let regions = ["North", "North", "South", "North", "South", "South"]
        let years = [2024.0, 2024.0, 2025.0, 2024.0, 2025.0, 2025.0]
        let amounts = [30.0, 40.0, 20.0, 50.0, 10.0, 25.0]
        for i in 0..<6 {
            e.setValue(.string(keys[i]), sheet: "Data", at: "A\(i + 2)")
            e.setValue(.string(regions[i]), sheet: "Data", at: "B\(i + 2)")
            e.setValue(.number(years[i]), sheet: "Data", at: "C\(i + 2)")
            e.setValue(.number(amounts[i]), sheet: "Data", at: "D\(i + 2)")
        }
        return e
    }

    func testPivotBySumDefault() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,SUM)", "D1:G4"),
                       [.string("Cable"), .number(30), .number(45), .number(75),
                        .string("Hub"), .number(40), .number(10), .number(50),
                        .string("Stand"), .number(50), .number(0), .number(50),
                        .string("Total"), .number(120), .number(55), .number(175)],
                       "mặc định: function SUM, tổng chung cả 2 trục; ô giao rỗng = 0")
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7)", "D1:G4"),
                       [.string("Cable"), .number(30), .number(45), .number(75),
                        .string("Hub"), .number(40), .number(10), .number(50),
                        .string("Stand"), .number(50), .number(0), .number(50),
                        .string("Total"), .number(120), .number(55), .number(175)],
                       "function bỏ trống = SUM")
    }

    func testPivotByNoTotals() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,SUM,0,0,,0)", "D1:F3"),
                       [.string("Cable"), .number(30), .number(45),
                        .string("Hub"), .number(40), .number(10),
                        .string("Stand"), .number(50), .number(0)],
                       "row_total_depth 0 + col_total_depth 0: không hàng/cột tổng")
    }

    func testPivotByRowTotalTop() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,SUM,0,-1)", "D1:G4"),
                       [.string("Total"), .number(120), .number(55), .number(175),
                        .string("Cable"), .number(30), .number(45), .number(75),
                        .string("Hub"), .number(40), .number(10), .number(50),
                        .string("Stand"), .number(50), .number(0), .number(50)],
                       "row_total_depth -1: hàng tổng chung lên đầu")
    }

    func testPivotByHeadersShow() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=PIVOTBY(A1:A7,B1:B7,C1:C7,SUM,3,0,,0)", "D1:F5"),
                       [.string("Item"), .string("North"), .string("South"),
                        .string("Item"), .string("Amount"), .string("Amount"),
                        .string("Cable"), .number(30), .number(45),
                        .string("Hub"), .number(40), .number(10),
                        .string("Stand"), .number(50), .number(0)],
                       "field_headers 3: hàng mức khóa cột + hàng tên giá trị")
    }

    func testPivotByHeadersGenerated() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,SUM,2,0,,0)", "D1:F5"),
                       [.string("Row Field 1"), .string("North"), .string("South"),
                        .string("Row Field 1"), .string("Value 1"), .string("Value 1"),
                        .string("Cable"), .number(30), .number(45),
                        .string("Hub"), .number(40), .number(10),
                        .string("Stand"), .number(50), .number(0)],
                       "field_headers 2: sinh \"Row Field 1\"/\"Value 1\"")
    }

    func testPivotByHeadersAuto() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=PIVOTBY(A1:A7,B1:B7,C1:C7,SUM,,0,,0)", "D1:F3"),
                       [.string("Cable"), .number(30), .number(45),
                        .string("Hub"), .number(40), .number(10),
                        .string("Stand"), .number(50), .number(0)],
                       "tự đoán: 1 cột khóa mỗi trục → có tiêu đề nhưng không hiện")
        let e2 = pivotEngine()
        XCTAssertEqual(cse(e2, "=PIVOTBY(A1:B7,D1:D7,C1:C7,SUM)", "F1:J8"),
                       [.string("Item"), .string("Region"), .number(2024), .number(2025), .empty,
                        .string("Item"), .string("Region"), .string("Amount"), .string("Amount"), .string("Total"),
                        .string("Cable"), .string("North"), .number(30), .number(0), .number(30),
                        .string("Cable"), .string("South"), .number(0), .number(45), .number(45),
                        .string("Hub"), .string("North"), .number(40), .number(0), .number(40),
                        .string("Hub"), .string("South"), .number(0), .number(10), .number(10),
                        .string("Stand"), .string("North"), .number(50), .number(0), .number(50),
                        .string("Total"), .empty, .number(120), .number(55), .number(175)],
                       "tự đoán: 2 cột khóa hàng → hiện tiêu đề, cột tổng ghi \"Total\"")
    }

    func testPivotByMultiKeyRows() {
        let e = pivotEngine()
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:B7,D2:D7,C2:C7,SUM,0)", "F1:J6"),
                       [.string("Cable"), .string("North"), .number(30), .number(0), .number(30),
                        .string("Cable"), .string("South"), .number(0), .number(45), .number(45),
                        .string("Hub"), .string("North"), .number(40), .number(0), .number(40),
                        .string("Hub"), .string("South"), .number(0), .number(10), .number(10),
                        .string("Stand"), .string("North"), .number(50), .number(0), .number(50),
                        .string("Total"), .empty, .number(120), .number(55), .number(175)],
                       "2 cột khóa hàng (Item, Region) × cột khóa năm")
    }

    func testPivotBySubtotalsRow() {
        let e = pivotEngine()
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:B7,D2:D7,C2:C7,SUM,0,2)", "F1:J9"),
                       [.string("Cable"), .string("North"), .number(30), .number(0), .number(30),
                        .string("Cable"), .string("South"), .number(0), .number(45), .number(45),
                        .string("Cable"), .empty, .number(30), .number(45), .number(75),
                        .string("Hub"), .string("North"), .number(40), .number(0), .number(40),
                        .string("Hub"), .string("South"), .number(0), .number(10), .number(10),
                        .string("Hub"), .empty, .number(40), .number(10), .number(50),
                        .string("Stand"), .string("North"), .number(50), .number(0), .number(50),
                        .string("Stand"), .empty, .number(50), .number(0), .number(50),
                        .string("Total"), .empty, .number(120), .number(55), .number(175)],
                       "row_total_depth 2: tổng phụ sau mỗi khối tiền tố (cột khóa sâu để trống)")
    }

    func testPivotBySubtotalsCol() {
        let e = pivotEngine2()
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A7,B2:C7,D2:D7,SUM,0,0,,2)", "F1:K3"),
                       [.string("Cable"), .number(30), .number(30), .number(45), .number(45), .number(75),
                        .string("Hub"), .number(40), .number(40), .number(10), .number(10), .number(50),
                        .string("Stand"), .number(50), .number(50), .number(0), .number(0), .number(50)],
                       "col_total_depth 2: chỉ nhóm cột quan sát được ((North,2024), (South,2025)) mới thành cột; cột tổng phụ sau mỗi khối tiền tố vùng + cột tổng chung")
    }

    func testPivotByAverageCount() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,AVERAGE,0,0,,0)", "D1:F3"),
                       [.string("Cable"), .number(30), .number(22.5),
                        .string("Hub"), .number(40), .number(10),
                        .string("Stand"), .number(50), .error("#DIV/0!")],
                       "AVERAGE: giao rỗng → #DIV/0! chỉ ở ô đó")
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,COUNT,0,0,,0)", "D1:F3"),
                       [.string("Cable"), .number(1), .number(2),
                        .string("Hub"), .number(1), .number(1),
                        .string("Stand"), .number(1), .number(0)],
                       "COUNT: giao rỗng = 0")
    }

    func testPivotByPercentOfGrand() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,PERCENTOF,0,0)", "D1:G3"),
                       [.string("Cable"), .number(30.0 / 175.0), .number(45.0 / 175.0), .number(75.0 / 175.0),
                        .string("Hub"), .number(40.0 / 175.0), .number(10.0 / 175.0), .number(50.0 / 175.0),
                        .string("Stand"), .number(50.0 / 175.0), .number(0), .number(50.0 / 175.0)],
                       "PERCENTOF mặc định (relative_to 0): tỉ lệ trên tổng chung 175; row_depth 0 nên không có hàng Total")
    }

    func testPivotByPercentOfRow() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,PERCENTOF,0,0,,,,,1)", "D1:G3"),
                       [.string("Cable"), .number(30.0 / 75.0), .number(45.0 / 75.0), .number(1),
                        .string("Hub"), .number(40.0 / 50.0), .number(10.0 / 50.0), .number(1),
                        .string("Stand"), .number(1), .number(0), .number(1)],
                       "PERCENTOF relative_to 1: tỉ lệ trên tổng hàng; row_depth 0 nên không có hàng Total")
    }

    func testPivotByPercentOfCol() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,PERCENTOF,0,0,,,,,2)", "D1:G3"),
                       [.string("Cable"), .number(30.0 / 120.0), .number(45.0 / 55.0), .number(75.0 / 175.0),
                        .string("Hub"), .number(40.0 / 120.0), .number(10.0 / 55.0), .number(50.0 / 175.0),
                        .string("Stand"), .number(50.0 / 120.0), .number(0), .number(50.0 / 175.0)],
                       "PERCENTOF relative_to 2: tỉ lệ trên tổng cột; row_depth 0 nên không có hàng Total")
    }

    func testPivotBySortOrders() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,SUM,0,,,,-1)", "D1:G4"),
                       [.string("Cable"), .number(45), .number(30), .number(75),
                        .string("Hub"), .number(10), .number(40), .number(50),
                        .string("Stand"), .number(0), .number(50), .number(50),
                        .string("Total"), .number(55), .number(120), .number(175)],
                       "col_sort_order -1: cột South trước North")
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,SUM,0,,-1)", "D1:G4"),
                       [.string("Stand"), .number(50), .number(0), .number(50),
                        .string("Hub"), .number(40), .number(10), .number(50),
                        .string("Cable"), .number(30), .number(45), .number(75),
                        .string("Total"), .number(120), .number(55), .number(175)],
                       "row_sort_order -1: hàng Stand, Hub, Cable")
    }

    func testPivotByFilter() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,SUM,0,0,,,,B2:B7=\"North\")", "D1:F3"),
                       [.string("Cable"), .number(30), .number(30),
                        .string("Hub"), .number(40), .number(40),
                        .string("Stand"), .number(50), .number(50)],
                       "filter chỉ giữ hàng North: nhóm cột South biến mất; row_depth 0 nên không có hàng Total")
    }

    func testPivotByLambda() {
        let e = groupEngine()
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,LAMBDA(x,SUM(x)*2),0,0,,0)", "D1:F3"),
                       [.string("Cable"), .number(60), .number(90),
                        .string("Hub"), .number(80), .number(20),
                        .string("Stand"), .number(100), .number(0)],
                       "lambda nhận cột giá trị của từng ô giao")
    }

    func testPivotByLambdaDefinedName() throws {
        let e = groupEngine()
        e.defineNameExpression("DOUBLE_SUM", expr: try FormulaParser.parse("LAMBDA(x, SUM(x)*2)"))
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,DOUBLE_SUM,0,0,,0)", "D1:F3"),
                       [.string("Cable"), .number(60), .number(90),
                        .string("Hub"), .number(80), .number(20),
                        .string("Stand"), .number(100), .number(0)],
                       "tên định nghĩa chứa lambda dùng làm hàm tổng hợp")
    }

    func testPivotByCaseSensitiveKeys() {
        let e = FormulaEngine()
        e.addSheet("Data")
        for (i, k) in ["Apple", "apple", "Apple"].enumerated() {
            e.setValue(.string(k), sheet: "Data", at: "A\(i + 2)")
            e.setValue(.string("North"), sheet: "Data", at: "B\(i + 2)")
            e.setValue(.number(Double(i + 1)), sheet: "Data", at: "C\(i + 2)")
        }
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A4,B2:B4,C2:C4,SUM,0,0)", "D1:F2"),
                       [.string("Apple"), .number(4), .number(4),
                        .string("apple"), .number(2), .number(2)],
                       "PIVOTBY phân biệt hoa/thường: Apple ≠ apple (như GROUPBY); row_depth 0 nên không có hàng Total")
    }

    func testPivotByValueErrorPerCell() {
        let e = groupEngine()
        e.setFormula("=1/0", sheet: "Data", at: "C4")
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,SUM,0,0,,0)", "D1:F3"),
                       [.string("Cable"), .number(30), .error("#DIV/0!"),
                        .string("Hub"), .number(40), .number(10),
                        .string("Stand"), .number(50), .number(0)],
                       "lỗi trong giá trị chỉ nằm ở ô giao của nhóm đó")
        XCTAssertEqual(cse(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,SUM)", "D1:G4"),
                       [.string("Cable"), .number(30), .error("#DIV/0!"), .error("#DIV/0!"),
                        .string("Hub"), .number(40), .number(10), .number(50),
                        .string("Stand"), .number(50), .number(0), .number(50),
                        .string("Total"), .number(120), .error("#DIV/0!"), .error("#DIV/0!")],
                       "lỗi lan sang cột tổng của hàng đó và hàng tổng của cột đó, không phá cả bảng")
    }

    func testPivotByErrors() {
        let e = groupEngine()
        XCTAssertEqual(calc(e, "=PIVOTBY(A2:A7,B2:B7)"), .error("#VALUE!"), "thiếu values")
        XCTAssertEqual(calc(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,SUM,0,0,0,0,0,0,0,0)"), .error("#VALUE!"),
                       "thừa đối số (12)")
        XCTAssertEqual(calc(e, "=PIVOTBY(A2:A6,B2:B7,C2:C7,SUM)"), .error("#VALUE!"),
                       "lệch số hàng row_fields/values")
        XCTAssertEqual(calc(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,FOO)"), .error("#NAME?"),
                       "tên hàm lạ → #NAME? như Excel")
        XCTAssertEqual(calc(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,SUM,9)"), .error("#VALUE!"),
                       "field_headers ngoài 0-3")
        XCTAssertEqual(calc(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,SUM,0,3)"), .error("#VALUE!"),
                       "row_total_depth |n| > 2")
        XCTAssertEqual(calc(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,SUM,0,2)"), .error("#VALUE!"),
                       "row_total_depth 2 với 1 cột khóa hàng → #VALUE!")
        XCTAssertEqual(calc(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,SUM,0,0,,2)"), .error("#VALUE!"),
                       "col_total_depth 2 với 1 cột khóa cột → #VALUE!")
        XCTAssertEqual(calc(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,SUM,0,0,5)"), .error("#VALUE!"),
                       "row_sort_order vượt số cột khóa hàng")
        XCTAssertEqual(calc(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,SUM,0,0,,,,B2:B6=\"North\")"),
                       .error("#VALUE!"), "filter sai dài")
        XCTAssertEqual(calc(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,PERCENTOF,0,0,,,,,3)"),
                       .error("#VALUE!"), "relative_to ngoài 0-2")
        XCTAssertEqual(calc(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,LAMBDA(x,y,x),0,0)"), .error("#VALUE!"),
                       "lambda tổng hợp phải nhận đúng 1 tham số")
        XCTAssertEqual(calc(e, "=PIVOTBY(,B2:B7,C2:C7,SUM)"), .error("#VALUE!"),
                       "row_fields rỗng chưa hỗ trợ")
        XCTAssertEqual(calc(e, "=PIVOTBY(A2:A7,B2:B7,C2:C7,SUM,0,0,,,,B2:B7=\"West\")"),
                       .error("#CALC!"), "không hàng nào khớp → #CALC!")
    }

    // MARK: ARRAYTOTEXT / VALUETOTEXT (M7 lát 40)

    func testValueToTextNumber() {
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(42)"), .string("42"))
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(1.5)"), .string("1.5"))
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(0)"), .string("0"))
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(-7)"), .string("-7"))
    }

    func testValueToTextGeneral15Digits() {
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(123456789012345)"), .string("123456789012345"),
                       "15 chữ số giữ dạng thường")
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(1234567890123456)"), .string("1234567890123450"),
                       "16 chữ số: tokenizer cắt về 15 chữ số đầu rồi đệm 0, KHÔNG làm tròn lên (lát 30)")
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(100000000000000000000)"), .string("1E+20"),
                       "vượt 20 ký tự dạng thường → khoa học")
    }

    func testValueToTextString() {
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(\"abc\")"), .string("abc"), "concise giữ nguyên chuỗi")
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(\"abc\",1)"), .string("\"abc\""), "strict đặt trong ngoặc kép")
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(\"a\"\"b\",1)"), .string("\"a\"\"b\""),
                       "strict nhân đôi dấu ngoặc kép bên trong")
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(\"abc\",0)"), .string("abc"))
    }

    func testValueToTextBoolAndError() {
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(TRUE)"), .string("TRUE"))
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(FALSE,1)"), .string("FALSE"))
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(1/0)"), .error("#DIV/0!"), "lỗi lan truyền nguyên vẹn")
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(1,1/0)"), .error("#DIV/0!"), "lỗi ở định_dạng lan truyền")
    }

    func testValueToTextEmptyAndRange() {
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(Z1)"), .string(""), "ô trống → chuỗi rỗng")
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(Z1,1)"), .string("\"\""), "ô trống ở strict → \"\"")
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(A1)"), .string("1"), "vùng 1 ô")
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(A1:B2)"), .error("#VALUE!"),
                       "vùng nhiều ô ngoài CSE → #VALUE!")
    }

    func testValueToTextBadFormat() {
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(1,2)"), .error("#VALUE!"), "định_dạng chỉ nhận 0/1")
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(1,-1)"), .error("#VALUE!"))
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(1,\"x\")"), .error("#VALUE!"), "định_dạng không phải số")
        XCTAssertEqual(calc(engine(), "=VALUETOTEXT(1,TRUE)"), .string("1"),
                       "TRUE ép về 1 → strict; số không thêm ngoặc kép ở strict")
    }

    func testArrayToTextNumbers() {
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT(A1:B2)"), .string("1, 2, 3, 4"),
                       "phẩy ngăn cột, chấm phẩy ngăn hàng")
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT(A1:B2,1)"), .string("{1,2;3,4}"), "số không đổi ở strict")
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT({1,2,3})"), .string("1, 2, 3"), "1 hàng")
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT({1;2;3})"), .string("1, 2, 3"), "1 cột")
    }

    func testArrayToTextStrings() {
        let e = engine()
        e.setValue(.string("a"), sheet: "Data", at: "C1")
        e.setValue(.string("b"), sheet: "Data", at: "C2")
        XCTAssertEqual(calc(e, "=ARRAYTOTEXT(A1:C2)"), .string("1, 2, a, 3, 4, b"))
        XCTAssertEqual(calc(e, "=ARRAYTOTEXT(A1:C2,1)"), .string("{1,2,\"a\";3,4,\"b\"}"))
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT({\"a\",\"b\";\"c\",1})"), .string("a, b, c, 1"))
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT({\"a\",\"b\";\"c\",1},1)"), .string("{\"a\",\"b\";\"c\",1}"))
    }

    func testArrayToTextSingle() {
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT(5)"), .string("5"), "1 ô không ngoặc nhọn")
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT(\"x\",1)"), .string("{\"x\"}"))
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT({9})"), .string("9"))
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT(A1)"), .string("1"))
    }

    func testArrayToTextEmptyCells() {
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT(A1:C1)"), .string("1, 2, "),
                       "ô trống concise → rỗng giữa hai dấu phẩy")
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT(A1:C1,1)"), .string("{1,2,\"\"}"),
                       "ô trống strict → \"\"")
    }

    func testArrayToTextBoolAndError() {
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT({TRUE,FALSE})"), .string("TRUE, FALSE"))
        let e = engine()
        e.setFormula("=1/0", sheet: "Data", at: "C1")
        XCTAssertEqual(calc(e, "=ARRAYTOTEXT(A1:C1)"), .string("1, 2, #DIV/0!"),
                       "ô lỗi trong mảng giữ nguyên mã")
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT(1/0)"), .error("#DIV/0!"), "lỗi scalar lan truyền")
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT(LAMBDA(x,x+1))"), .error("#VALUE!"), "lambda trần")
    }

    func testArrayToTextBadFormat() {
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT(A1:B2,2)"), .error("#VALUE!"))
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT(A1:B2,\"x\")"), .error("#VALUE!"))
    }

    // MARK: FREQUENCY (M7 lát 43)

    func testFrequencyBasic() {
        XCTAssertEqual(cse(engine(), "=FREQUENCY({1,2,3,4,5,6,7,8,9,10},{3,6,9})", "D1:D4"),
                       [.number(3), .number(3), .number(3), .number(1)],
                       "≤3: 1,2,3; (3,6]: 4,5,6; (6,9]: 7,8,9; >9: 10")
    }

    func testFrequencyRange() {
        XCTAssertEqual(cse(engine(), "=FREQUENCY(A1:B2,{2,3})", "D1:D3"),
                       [.number(2), .number(1), .number(1)],
                       "≤2: 1,2; (2,3]: 3; >3: 4")
    }

    func testFrequencyIgnoresTextBlankBool() {
        let e = engine()
        e.setValue(.string("x"), sheet: "Data", at: "A3")
        e.setValue(.bool(true), sheet: "Data", at: "B3")
        e.setValue(.number(5), sheet: "Data", at: "A4")
        e.setValue(.number(6), sheet: "Data", at: "B4")
        // A1:B4 = 1,2,3,4,"x",TRUE,5,6 — chữ/logic bị bỏ qua; cột C trống cũng vậy.
        XCTAssertEqual(cse(e, "=FREQUENCY(A1:B4,{4,5})", "D1:D3"),
                       [.number(4), .number(1), .number(1)],
                       "≤4: 1,2,3,4; (4,5]: 5; >5: 6")
        XCTAssertEqual(cse(e, "=FREQUENCY(A1:C4,{4,5})", "D1:D3"),
                       [.number(4), .number(1), .number(1)], "ô trống trong vùng bị bỏ qua")
    }

    func testFrequencyEmptyBins() {
        // Không có khoảng nào → mảng 1 phần tử = số giá trị số trong dữ liệu.
        XCTAssertEqual(calc(engine(), "=FREQUENCY(A1:B2,D10)"), .number(4))
    }

    func testFrequencyEmptyData() {
        // Không có giá trị số nào → toàn 0.
        XCTAssertEqual(cse(engine(), "=FREQUENCY(D10,{1,2})", "D1:D3"),
                       [.number(0), .number(0), .number(0)])
    }

    func testFrequencyBinBoundaryInclusive() {
        // Giá trị đúng bằng giới hạn khoảng thuộc về khoảng đó.
        XCTAssertEqual(cse(engine(), "=FREQUENCY({5,10,15},{5,10,15})", "D1:D4"),
                       [.number(1), .number(1), .number(1), .number(0)])
    }

    func testFrequencyErrorPropagates() {
        let e = engine()
        e.setFormula("=1/0", sheet: "Data", at: "A3")
        XCTAssertEqual(calc(e, "=FREQUENCY(A1:A3,{2})"), .error("#DIV/0!"), "lỗi trong dữ liệu lan truyền")
        let e2 = engine()
        e2.setFormula("=1/0", sheet: "Data", at: "C1")
        XCTAssertEqual(calc(e2, "=FREQUENCY(A1:B2,C1)"), .error("#DIV/0!"), "lỗi trong khoảng lan truyền")
    }

    func testFrequencyWrongArgCount() {
        XCTAssertEqual(calc(engine(), "=FREQUENCY(A1:B2)"), .error("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc(engine(), "=FREQUENCY(A1:B2,{1},2)"), .error("#VALUE!"), "thừa đối số")
    }

    func testFrequencyThroughScalarConsumer() {
        XCTAssertEqual(calc(engine(), "=SUM(FREQUENCY({1,2,3,4,5},{2,4}))"), .number(5),
                       "2+2+1 qua SUM")
        XCTAssertEqual(calc(engine(), "=FREQUENCY({1,2,3},{2})"), .number(2),
                       "FREQUENCY trả [2,1] → ô đơn lấy góc trên-trái (lát 90)")
    }

    // MARK: MODE.MULT (M7 lát 69)

    func testModeMultTwoModes() {
        let e = engine()
        for (r, v) in [(1, 1.0), (2, 2.0), (3, 2.0), (4, 3.0), (5, 3.0), (6, 4.0)] {
            e.setValue(.number(v), sheet: "Data", at: "A\(r)")
        }
        XCTAssertEqual(cse(e, "=MODE.MULT(A1:A6)", "D1:D2"),
                       [.number(2), .number(3)], "2 và 3 đều xuất hiện 2 lần")
    }

    func testModeMultOrderIsFirstOccurrence() {
        // Không sắp xếp theo giá trị: mode nào xuất hiện trước trong dữ liệu đứng trước.
        XCTAssertEqual(cse(engine(), "=MODE.MULT({3,3,1,1,2})", "D1:D2"),
                       [.number(3), .number(1)])
        XCTAssertEqual(cse(engine(), "=MODE.MULT({5,5,5,2,2,9,9,9})", "D1:D2"),
                       [.number(5), .number(9)], "5 và 9 cùng 3 lần, 5 gặp trước")
    }

    func testModeMultSingleMode() {
        XCTAssertEqual(cse(engine(), "=MODE.MULT({1,1,2,3})", "D1:D1"), [.number(1)])
        XCTAssertEqual(calc(engine(), "=MODE.MULT({1,1,2,3})"), .number(1),
                       "một mode duy nhất thì ô đơn lấy được")
        XCTAssertEqual(calc(engine(), "=MODE.MULT(A1:B2)"), .error("#N/A"),
                       "A1:B2 = 1,2,3,4 không lặp → #N/A")
    }

    func testModeMultMultiModeInSingleCellIsTopLeft() {
        // M7 lát 90: MODE.MULT trả [2,3] → ô đơn lấy góc trên-trái 2.
        XCTAssertEqual(calc(engine(), "=MODE.MULT({1,2,2,3,3})"), .number(2))
    }

    func testModeMultNoRepeat() {
        XCTAssertEqual(calc(engine(), "=MODE.MULT({1,2,3})"), .error("#N/A"))
        XCTAssertEqual(calc(engine(), "=MODE.MULT(7)"), .error("#N/A"), "một giá trị duy nhất")
        XCTAssertEqual(cse(engine(), "=MODE.MULT({1,2,3})", "D1:D2"),
                       [.error("#N/A"), .error("#N/A")], "CSE cũng lan #N/A")
    }

    func testModeMultIgnoresTextBlankBoolInRange() {
        let e = engine()
        e.setValue(.string("x"), sheet: "Data", at: "A3")
        e.setValue(.bool(true), sheet: "Data", at: "B3")
        e.setValue(.number(2), sheet: "Data", at: "A4")
        e.setValue(.number(2), sheet: "Data", at: "B4")
        // A1:B4 = 1,2,3,4,"x",TRUE,2,2 — chữ/logic trong vùng bị bỏ qua.
        XCTAssertEqual(cse(e, "=MODE.MULT(A1:B4)", "D1:D1"), [.number(2)])
    }

    func testModeMultDirectTextAndBoolCount() {
        // Đối số trực tiếp: "2" → 2, TRUE → 1, như MODE.SNGL qua flatten.
        XCTAssertEqual(calc(engine(), "=MODE.MULT(1,\"2\",2)"), .number(2))
        XCTAssertEqual(calc(engine(), "=MODE.MULT(TRUE,1,2)"), .number(1))
        XCTAssertEqual(calc(engine(), "=MODE.MULT(\"x\",1,1)"), .error("#VALUE!"),
                       "chữ trực tiếp không đổi được sang số")
    }

    func testModeMultMultipleArgs() {
        XCTAssertEqual(cse(engine(), "=MODE.MULT(A1:A2,2,2)", "D1:D1"), [.number(2)],
                       "A1:A2 = 1,2 cộng 2,2 → 2 xuất hiện 3 lần")
        XCTAssertEqual(cse(engine(), "=MODE.MULT({1,2,3},{2,3})", "D1:D2"),
                       [.number(2), .number(3)],
                       "{1,2,3} + {2,3} → 2,3 cùng 2 lần, 2 gặp trước")
    }

    func testModeMultZeroCounts() {
        XCTAssertEqual(calc(engine(), "=MODE.MULT({0,0,1})"), .number(0), "0 là giá trị hợp lệ")
        XCTAssertEqual(calc(engine(), "=MODE.MULT({0,1,1,-0})"), .number(0),
                       "0 và -0 là một giá trị, hòa 1 với 2 lần → ô đơn lấy mode đầu (lát 90)")
        XCTAssertEqual(cse(engine(), "=MODE.MULT({0,1,1,-0})", "D1:D2"),
                       [.number(0), .number(1)], "0 gặp trước 1")
    }

    func testModeMultErrorPropagates() {
        let e = engine()
        e.setFormula("=1/0", sheet: "Data", at: "A3")
        XCTAssertEqual(calc(e, "=MODE.MULT(A1:A3)"), .error("#DIV/0!"), "lỗi trong dữ liệu lan truyền")
    }

    func testModeMultWrongArgCount() {
        XCTAssertEqual(calc(engine(), "=MODE.MULT()"), .error("#VALUE!"), "không đối số")
    }

    func testModeMultThroughScalarConsumer() {
        XCTAssertEqual(calc(engine(), "=SUM(MODE.MULT({1,2,2,3,3}))"), .number(5),
                       "2+3 qua SUM")
        XCTAssertEqual(calc(engine(), "=COUNT(MODE.MULT({1,2,2,3,3}))"), .number(2),
                       "đếm được 2 mode")
    }

    // MARK: CSE vượt mảng (M7 lát 70)

    /// Ô CSE nằm ngoài kết quả mảng → #N/A (Excel/LO); hàng/cột chỉ có 1 thì
    /// lặp lại (phát) theo chiều đó. Căn cứ: probe LO 24.2.7.2 probe-lat70*.
    private func modeMultEngine() -> FormulaEngine {
        let e = engine()
        for (r, v) in [(1, 1.0), (2, 2.0), (3, 2.0), (4, 3.0), (5, 3.0), (6, 4.0)] {
            e.setValue(.number(v), sheet: "Data", at: "A\(r)")
        }
        return e
    }

    func testCSEOverflowArrayGivesNA() {
        XCTAssertEqual(cse(modeMultEngine(), "=MODE.MULT(A1:A6)", "D1:D3"),
                       [.number(2), .number(3), .error("#N/A")],
                       "o thua ngoai 2 mode -> #N/A, khong lap lai phan tu dau")
        XCTAssertEqual(cse(engine(), "={1,2}", "D1:F1"),
                       [.number(1), .number(2), .error("#N/A")], "vuot cot -> #N/A")
        XCTAssertEqual(cse(engine(), "=TRANSPOSE({1,2;3,4})", "D1:F3"),
                       [.number(1), .number(3), .error("#N/A"),
                        .number(2), .number(4), .error("#N/A"),
                        .error("#N/A"), .error("#N/A"), .error("#N/A")],
                       "vuot ca hang lan cot -> #N/A")
    }

    func testCSESingleColumnRepeatsAcross() {
        XCTAssertEqual(cse(modeMultEngine(), "=MODE.MULT(A1:A6)", "D1:E2"),
                       [.number(2), .number(2), .number(3), .number(3)],
                       "ket qua 2x1 lap lai theo cot")
        XCTAssertEqual(cse(modeMultEngine(), "=FREQUENCY(A1:A6,{2,3})", "D1:E4"),
                       [.number(3), .number(3), .number(2), .number(2),
                        .number(1), .number(1), .error("#N/A"), .error("#N/A")],
                       "cot don lap lai; vuot hang -> #N/A")
    }

    func testCSESingleRowRepeatsDown() {
        XCTAssertEqual(cse(engine(), "=TRANSPOSE({1;2})", "D1:F3"),
                       [.number(1), .number(2), .error("#N/A"),
                        .number(1), .number(2), .error("#N/A"),
                        .number(1), .number(2), .error("#N/A")],
                       "hang don lap lai xuong duoi; vuot cot -> #N/A")
    }

    func testCSERefOverflowGivesNA() {
        // engine(): A1:B2 = [[1,2],[3,4]].
        XCTAssertEqual(cse(engine(), "=A1:B2", "D1:F3"),
                       [.number(1), .number(2), .error("#N/A"),
                        .number(3), .number(4), .error("#N/A"),
                        .error("#N/A"), .error("#N/A"), .error("#N/A")],
                       "tham chieu vung vuot ca 2 chieu -> #N/A")
        XCTAssertEqual(cse(engine(), "=A1:A2", "D1:E4"),
                       [.number(1), .number(1), .number(3), .number(3),
                        .error("#N/A"), .error("#N/A"), .error("#N/A"), .error("#N/A")],
                       "cot don lap lai theo cot; vuot hang -> #N/A")
        XCTAssertEqual(cse(engine(), "=A1:B1", "D1:F2"),
                       [.number(1), .number(2), .error("#N/A"),
                        .number(1), .number(2), .error("#N/A")],
                       "hang don lap lai xuong duoi")
    }

    func testCSEScalarResultRepeatsEverywhere() {
        // engine(): SUM(A1:A2) = 1+3 = 4.
        XCTAssertEqual(cse(engine(), "=SUM(A1:A2)", "D1:D3"),
                       [.number(4), .number(4), .number(4)], "vo huong lap moi o CSE")
        XCTAssertEqual(cse(engine(), "={7}", "D1:F2"),
                       [.number(7), .number(7), .number(7),
                        .number(7), .number(7), .number(7)], "mang 1x1 lap khap vung")
    }

    func testCSEOverflowViaAtOperatorGivesNA() {
        XCTAssertEqual(cse(modeMultEngine(), "=@MODE.MULT(A1:A6)", "D1:D3"),
                       [.number(2), .number(3), .error("#N/A")],
                       "toan tu @ trong CSE: o thua -> #N/A nhu scalar()")
    }

    func testCSEOverflowIsNAInInfoFunctions() {
        // Trong o CSE thua, ISNA cua mang tran phai la TRUE (mang da rut ve #N/A),
        // khong phai #VALUE! do giao ngam that bai.
        XCTAssertEqual(cse(modeMultEngine(), "=ISNA(MODE.MULT(A1:A6))", "D1:D3"),
                       [.bool(false), .bool(false), .bool(true)])
    }

    func testSingleCellMultiElementIsTopLeft() {
        // M7 lát 90: ô đơn lấy góc trên-trái của mảng tràn (MODE.MULT [2,3],
        // TRANSPOSE [1,2], hằng mảng {1,2}).
        XCTAssertEqual(calc(engine(), "=MODE.MULT({1,2,2,3,3})"), .number(2))
        XCTAssertEqual(calc(engine(), "=TRANSPOSE({1,2})"), .number(1))
        XCTAssertEqual(calc(engine(), "={1,2}"), .number(1))
    }

    // MARK: M7 lát 111: #SPILL! khi vùng tràn bị chặn (Excel 365).
    // LO 24.2.7.2 không làm oracle được: không có SEQUENCE/SORT, hằng mảng /
    // TRANSPOSE không tràn khi chuyển đổi XLSX (chỉ giữ góc trên-trái) —
    // xem probe_lat111.py + probe_lat111b.py. Kỳ vọng theo tài liệu Microsoft.

    func testSpillBlockedByValue() {
        let e = engine()
        e.setValue(.number(99), sheet: "Data", at: "D2")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D1"), .error("#SPILL!"), "D2 = 99 chan vung tran D1:D3")
        XCTAssertEqual(e.value(sheet: "Data", at: "D2"), .number(99), "o chan giu nguyen gia tri")
    }

    // MARK: M7 lát 132 — danh sách neo tràn bị chặn (để cầu nối phủ #SPILL! lên neo).
    func testSpillBlockedAnchorsListsBlockedAnchor() {
        let e = engine()
        e.setValue(.number(99), sheet: "Data", at: "D2")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.setFormula("=SEQUENCE(2)", sheet: "Data", at: "F1")
        e.recalculate()
        XCTAssertEqual(e.spillBlockedAnchors(sheet: "Data"),
                       [CellReference(column: 4, row: 1): .error("#SPILL!")],
                       "chi neo bi chan D1 vao danh sach; tran tu do F1 khong vao")
        XCTAssertTrue(e.spillBlockedAnchors(sheet: "Khác").isEmpty, "sheet khong ton tai → rong")
        // Xóa ô chặn rồi tính lại → danh sách rỗng (không dùng bản ghi cũ).
        e.clear(sheet: "Data", at: "D2")
        e.recalculate()
        XCTAssertTrue(e.spillBlockedAnchors(sheet: "Data").isEmpty, "het chan thi het #SPILL!")
        XCTAssertEqual(e.value(sheet: "Data", at: "D1"), .number(1), "neo het chan lai la goc tren-trai")
    }

    func testSpillFreeReturnsTopLeft() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D11")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D11"), .number(1), "tran tu do: neo = goc tren-trai")
    }

    func testSpillBlockedHorizontalAtLastColumn() {
        let e = engine()
        e.setValue(.string("x"), sheet: "Data", at: "F21")
        e.setFormula("=SEQUENCE(1,3)", sheet: "Data", at: "D21")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D21"), .error("#SPILL!"), "F21 chan goc phai cua tran ngang")
    }

    func testSpillFreeHorizontal() {
        let e = engine()
        e.setFormula("=SEQUENCE(1,3)", sheet: "Data", at: "D31")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D31"), .number(1))
    }

    func testSpillBlockedByFormula() {
        let e = engine()
        e.setFormula("=1+1", sheet: "Data", at: "D42")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D41")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D41"), .error("#SPILL!"), "o cong thuc trong vung tran chan du ket qua so")
        XCTAssertEqual(e.value(sheet: "Data", at: "D42"), .number(2), "o chan van tinh binh thuong")
    }

    func testSpillBlockedByEmptyStringFormula() {
        let e = engine()
        e.setFormula("=\"\"", sheet: "Data", at: "D52")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D51")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D51"), .error("#SPILL!"), "cong thuc tra \"\" van chan tran (co noi dung)")
    }

    func testSpillBlockedAtBottomRightCorner() {
        let e = engine()
        e.setValue(.number(7), sheet: "Data", at: "E62")
        e.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D61")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D61"), .error("#SPILL!"), "E62 chan goc duoi-phai cua tran 2x2")
    }

    func testSpillNotBlockedOutsideRange() {
        let e = engine()
        e.setValue(.number(5), sheet: "Data", at: "D74")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D71")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D71"), .number(1), "D74 nam ngoai vung tran D71:D73")
    }

    func testSpillBlockedByOtherSpillFormula() {
        let e = engine()
        e.setFormula("=SEQUENCE(2)", sheet: "Data", at: "D92")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D91")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D91"), .error("#SPILL!"), "D92 la cong thuc tran khac -> chan")
        XCTAssertEqual(e.value(sheet: "Data", at: "D92"), .number(1), "cong thuc chan tu tran binh thuong")
    }

    func testSpillSingleCellNeverBlocked() {
        let e = engine()
        e.setValue(.number(9), sheet: "Data", at: "D2")
        e.setFormula("=SEQUENCE(1,1)", sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D1"), .number(1), "mang 1x1 khong tran nen khong bi chan")
    }

    func testSpillDoesNotApplyToCSE() {
        // CSE chiem vung theo thiet ke: cac o thanh vien mang cong thuc nen
        // khong duoc coi la "chan" lan nhau.
        XCTAssertEqual(cse(engine(), "=SEQUENCE(3)", "D1:D3"),
                       [.number(1), .number(2), .number(3)], "CSE SEQUENCE(3) tinh theo tung o")
    }

    func testSpillErrorPropagatesThroughSpillOperator() {
        let e = engine()
        e.setValue(.number(99), sheet: "Data", at: "D2")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.setFormula("=SUM(D1#)", sheet: "Data", at: "F1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D1"), .error("#SPILL!"))
        XCTAssertEqual(e.value(sheet: "Data", at: "F1"), .error("#SPILL!"), "D1# lan #SPILL! cua neo")
    }

    func testSpillErrorTypeCode() {
        let e = engine()
        e.setValue(.number(99), sheet: "Data", at: "D2")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.setFormula("=ERROR.TYPE(D1)", sheet: "Data", at: "F1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "F1"), .number(9), "ERROR.TYPE(#SPILL!) = 9")
    }

    func testSpillBeyondSheetEdge() {
        let e = engine()
        e.setFormula("=SEQUENCE(2)", sheet: "Data", at: "A1048576")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "A1048576"), .error("#SPILL!"), "tran vuot hang cuoi 1048576")
        let e2 = engine()
        e2.setFormula("=SEQUENCE(1,2)", sheet: "Data", at: "XFD1")
        e2.recalculate()
        XCTAssertEqual(e2.value(sheet: "Data", at: "XFD1"), .error("#SPILL!"), "tran vuot cot cuoi XFD")
    }

    // MARK: M7 lát 112 — INDIRECT("D1#"): tham chiếu vùng tràn qua chuỗi văn bản.
    // Kỳ vọng theo Excel 365 (LO 24.2 không làm oracle được — probe_lat112.py:
    // LO không có SEQUENCE/SORT nên neo luôn #NAME?, và INDIRECT("...#") nào
    // LO cũng trả #REF!, không phân biệt neo tràn được hay không):
    // - "D1#" → vùng tràn của neo D1 (dùng được như mọi tham chiếu: SUM/COUNT/
    //   ROWS/COLUMNS, ô đơn lấy góc trên-trái — engine chưa tràn giá trị sang
    //   ô kề, như lát 90);
    // - neo không tràn (hằng, công thức vô hướng/lỗi, ô trống, CSE) → #REF!
    //   theo hợp đồng của INDIRECT ("A1# ... is #REF! where A1 does not spill");
    // - "#" sau vùng/hàng/cột, hoặc giữa chỗ nối vùng → #REF!;
    // - neo bị chặn tràn → #SPILL! lan qua (như toán tử "#" trực tiếp, lát 111).

    func testIndirectSpillVertical() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"D1#\"))"), .number(6), "1+2+3")
        XCTAssertEqual(calc(e, "=COUNT(INDIRECT(\"D1#\"))"), .number(3))
        XCTAssertEqual(calc(e, "=ROWS(INDIRECT(\"D1#\"))"), .number(3))
        XCTAssertEqual(calc(e, "=COLUMNS(INDIRECT(\"D1#\"))"), .number(1))
        XCTAssertEqual(calc(e, "=INDIRECT(\"D1#\")"), .number(1), "o don lay goc tren-trai")
    }

    func testIndirectSpillHorizontal() {
        let e = engine()
        e.setFormula("=SEQUENCE(1,3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"D1#\"))"), .number(6))
        XCTAssertEqual(calc(e, "=ROWS(INDIRECT(\"D1#\"))"), .number(1))
        XCTAssertEqual(calc(e, "=COLUMNS(INDIRECT(\"D1#\"))"), .number(3))
    }

    func testIndirectSpillMatrix() {
        let e = engine()
        e.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"D1#\"))"), .number(10), "1+2+3+4")
        XCTAssertEqual(calc(e, "=ROWS(INDIRECT(\"D1#\"))"), .number(2))
        XCTAssertEqual(calc(e, "=COLUMNS(INDIRECT(\"D1#\"))"), .number(2))
    }

    func testIndirectSpillSheetQualified() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"Data!D1#\"))"), .number(6))
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"'Data'!D1#\"))"), .number(6))
    }

    func testIndirectSpillAbsoluteAndCase() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"$D$1#\"))"), .number(6), "$ tuyet doi van nhan")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"d1#\"))"), .number(6), "chu thuong van nhan")
    }

    func testIndirectSpillChained() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "E1")
        e.setFormula("=E1#", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"D1#\"))"), .number(6), "chuoi tran D1# -> E1# -> SEQUENCE")
    }

    func testIndirectSpillRefFormula() {
        let e = engine()
        e.setValue(.number(6), sheet: "Data", at: "B3")
        e.setFormula("=B1:B3", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"D1#\"))"), .number(12), "B1:B3 = 2+4+6, vung tran la D1:D3")
    }

    func testIndirectSpillNamedAnchor() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.defineName("SpillSrc", sheet: "Data", range: CellRange("D1:D1")!)
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"SpillSrc#\"))"), .number(6), "ten vung 1 o neo tran")
    }

    func testIndirectSpillBlockedPropagates() {
        let e = engine()
        e.setValue(.number(99), sheet: "Data", at: "D2")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.setFormula("=SUM(INDIRECT(\"D1#\"))", sheet: "Data", at: "F1")
        e.setFormula("=INDIRECT(\"D1#\")", sheet: "Data", at: "F2")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D1"), .error("#SPILL!"))
        XCTAssertEqual(e.value(sheet: "Data", at: "F1"), .error("#SPILL!"), "INDIRECT lan #SPILL! cua neo")
        XCTAssertEqual(e.value(sheet: "Data", at: "F2"), .error("#SPILL!"))
    }

    func testIndirectSpillConstantAnchor() {
        let e = engine()
        e.setValue(.number(5), sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"D1#\"))"), .error("#REF!"), "neo la hang -> khong co vung tran")
        XCTAssertEqual(calc(e, "=INDIRECT(\"D1#\")"), .error("#REF!"))
    }

    func testIndirectSpillScalarOrEmptyAnchor() {
        let e = engine()
        e.setFormula("=1+1", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"D1#\"))"), .error("#REF!"), "cong thuc vo huong khong tran")
        e.setFormula("=1/0", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"D1#\"))"), .error("#REF!"), "cong thuc loi khong tran")
        XCTAssertEqual(calc(engine(), "=SUM(INDIRECT(\"D9#\"))"), .error("#REF!"), "o trong khong tran")
    }

    func testIndirectSpillInvalidHashPositions() {
        XCTAssertEqual(calc(engine(), "=SUM(INDIRECT(\"D1:D3#\"))"), .error("#REF!"), "# sau vung")
        XCTAssertEqual(calc(engine(), "=SUM(INDIRECT(\"D:D#\"))"), .error("#REF!"), "# sau cot nguyen")
        XCTAssertEqual(calc(engine(), "=SUM(INDIRECT(\"1:1#\"))"), .error("#REF!"), "# sau hang nguyen")
        XCTAssertEqual(calc(engine(), "=SUM(INDIRECT(\"D1#:D3\"))"), .error("#REF!"), "# giua cho noi vung")
    }

    func testIndirectSpillUnknownSheet() {
        XCTAssertEqual(calc(engine(), "=SUM(INDIRECT(\"Nope!D1#\"))"), .error("#REF!"), "sheet khong ton tai")
    }

    func testIndirectSpillR1C1() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"R1C4#\",FALSE))"), .number(6), "R1C4# = D1#")
        XCTAssertEqual(calc(e, "=ROWS(INDIRECT(\"R1C4#\",FALSE))"), .number(3))
    }

    func testIndirectSpillR1C1Invalid() {
        XCTAssertEqual(calc(engine(), "=SUM(INDIRECT(\"R1C4:R3C4#\",FALSE))"), .error("#REF!"), "# sau vung R1C1")
        XCTAssertEqual(calc(engine(), "=SUM(INDIRECT(\"R3#\",FALSE))"), .error("#REF!"), "# sau hang R1C1")
        XCTAssertEqual(calc(engine(), "=SUM(INDIRECT(\"C4#\",FALSE))"), .error("#REF!"), "# sau cot R1C1")
    }

    func testIndirectSpillCSEAnchor() {
        let e = engine()
        XCTAssertEqual(cse(e, "=SEQUENCE(3)", "D1:D3"),
                       [.number(1), .number(2), .number(3)])
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"D1#\"))"), .error("#REF!"), "CSE khong tran")
    }

    // MARK: M7 lát 113 — OFFSET trên vùng tràn D1# (Excel 365).
    // Kỳ vọng theo Microsoft Support "OFFSET function" (tham chiếu đầu tiên
    // nhận mọi tham chiếu, kể cả vùng tràn) + hành vi Excel đã quan sát; LO
    // 24.2 không làm oracle được (probe_lat113.py: SEQUENCE → #NAME?,
    // OFFSET(D1#...) → #VALUE!, INDIRECT("D81#") → #REF!; chỉ 2/21 ô khớp
    // Excel, đều là ca #VALUE! trùng hợp):
    // - OFFSET(D1#, hàng, cột, [cao], [rộng]) dịch/kích thước trên lưới tràn;
    //   cao/rộng mặc định = kích thước tràn; ngoài lưới tràn đọc giá trị ô
    //   thật (kể cả hằng trên/dưới neo); vượt lưới thì đệm ô trống;
    // - engine chưa lưu giá trị tràn vào ô kề (lát 90/112) nên trả `.array`
    //   thay vì `.ref` — giá trị đúng, chỉ khác kiểu (SUM/ROWS/... dùng được);
    // - neo không tràn (hằng, công thức vô hướng, ô trống, CSE) → #VALUE!
    //   (như chính toán tử "#" — lát 37); neo bị chặn → #SPILL! lan qua;
    // - cao/rộng ≤ 0 → #VALUE!; dịch ra khỏi bảng → #REF!;
    // - GIỚI HẠN ĐÃ BIẾT (ĐÃ XONG ở lát 116): OFFSET(INDIRECT("D1#"),...)
    //   nay dịch trên lưới tràn qua `indirectSpillInner` (cả kiểu A1, R1C1,
    //   chuỗi động, tên neo, tên có công thức là INDIRECT("D1#")); OFFSET
    //   trên hằng mảng vẫn #VALUE! như Excel (OFFSET đòi tham chiếu).

    func testOffsetSpillVertical() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=OFFSET(D1#,0,0)"), .number(1), "o don lay goc tren-trai")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,0,0))"), .number(6), "1+2+3")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(D1#,0,0))"), .number(3))
        XCTAssertEqual(calc(e, "=COLUMNS(OFFSET(D1#,0,0))"), .number(1))
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,1,0))"), .number(5), "2+3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,0,0,2,1))"), .number(3), "1+2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,0,0,1,1))"), .number(1))
    }

    func testOffsetSpillHorizontal() {
        let e = engine()
        e.setFormula("=SEQUENCE(1,3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,0,1))"), .number(5), "2+3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,0,0,1,2))"), .number(3), "1+2")
        XCTAssertEqual(calc(e, "=COLUMNS(OFFSET(D1#,0,0))"), .number(3))
    }

    func testOffsetSpillMatrix() {
        let e = engine()
        e.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,1,1))"), .number(4))
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,0,0,1,2))"), .number(3), "1+2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,0,1,2,1))"), .number(6), "2+4")
    }

    func testOffsetSpillOutsideGridReadsRealCells() {
        let e = engine()
        e.setValue(.number(99), sheet: "Data", at: "D4")
        e.setFormula("=SEQUENCE(2)", sheet: "Data", at: "D5")
        e.setValue(.number(50), sheet: "Data", at: "D7")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D5#,-1,0,3,1))"), .number(102), "99+1+2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D5#,0,0,3,1))"), .number(53), "1+2+50")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D5#,0,0,1,1))"), .number(1))
    }

    func testOffsetSpillSheetQualified() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Data!D1#,1,0))"), .number(5), "2+3")
        e.addSheet("Other")
        e.setFormula("=SUM(OFFSET(Data!D1#,0,0))", sheet: "Other", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Other", at: "A1"), .number(6), "neo tren sheet khac")
    }

    func testOffsetSpillNamedAnchor() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.defineName("SpillSrc", sheet: "Data", range: CellRange("D1:D1")!)
        XCTAssertEqual(calc(e, "=SUM(OFFSET(SpillSrc#,0,0,2,1))"), .number(3), "ten vung 1 o neo tran")
    }

    func testOffsetSpillChained() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "E1")
        e.setFormula("=E1#", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,1,0))"), .number(5), "chuoi tran D1# -> E1#")
    }

    func testOffsetSpillRefFormulaAnchor() {
        let e = engine()
        e.setValue(.number(6), sheet: "Data", at: "B3")
        e.setFormula("=B1:B3", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,0,0))"), .number(12), "2+4+6")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,1,0))"), .number(10), "4+6")
    }

    func testOffsetSpillBlockedPropagates() {
        let e = engine()
        e.setValue(.number(99), sheet: "Data", at: "D2")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.setFormula("=SUM(OFFSET(D1#,0,0))", sheet: "Data", at: "F1")
        e.setFormula("=OFFSET(D1#,0,0)", sheet: "Data", at: "F2")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D1"), .error("#SPILL!"))
        XCTAssertEqual(e.value(sheet: "Data", at: "F1"), .error("#SPILL!"), "OFFSET lan #SPILL! cua neo")
        XCTAssertEqual(e.value(sheet: "Data", at: "F2"), .error("#SPILL!"))
    }

    func testOffsetSpillNonSpillingAnchor() {
        let e = engine()
        e.setValue(.number(5), sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=OFFSET(D1#,0,0)"), .error("#VALUE!"), "neo la hang")
        e.setFormula("=1+1", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=OFFSET(D1#,0,0)"), .error("#VALUE!"), "cong thuc vo huong khong tran")
        XCTAssertEqual(calc(engine(), "=OFFSET(D9#,0,0)"), .error("#VALUE!"), "o trong khong tran")
        let e2 = engine()
        XCTAssertEqual(cse(e2, "=SEQUENCE(3)", "D1:D3"),
                       [.number(1), .number(2), .number(3)])
        XCTAssertEqual(calc(e2, "=OFFSET(D1#,0,0)"), .error("#VALUE!"), "CSE khong tran")
    }

    func testOffsetSpillErrors() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,0,0,0,1))"), .error("#VALUE!"), "cao = 0")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,0,0,1,0))"), .error("#VALUE!"), "rong = 0")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,-1,0))"), .error("#REF!"), "dich len hang 0")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,0,0,5,1))"), .number(6), "vuot luoi dem o trong")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(D1#,0,0,5,1))"), .number(5))
    }

    // MARK: M7 lát 114 — OFFSET trên biến tràn của LET/LAMBDA (Excel 365).
    // Kỳ vọng theo Microsoft Support "LET function" (biến LET giữ được tham
    // chiếu vùng, không chỉ giá trị) + "OFFSET function" (tham chiếu đầu tiên
    // nhận mọi tham chiếu) + "LAMBDA function" (tham số giữ giá trị/tham
    // chiếu đối số); hành vi Excel đã quan sát ở lát 37/111–113. LO 24.2
    // không làm oracle được (probe_lat114.py: SEQUENCE → #NAME? như lát 113).
    // Trước lát này LET/LAMBDA chỉ lưu giá trị `.array` của `D1#` vào `env`
    // nên OFFSET chỉ thấy mảng, không thấy neo tràn → #VALUE! (probe:
    // 8 test, 11 lỗi — LET 3, LAMBDA 3, lỗi #REF! 1, tên =D1# 2).
    // Lát này ghi neo tràn (sheet + ô) song song với `env` rồi OFFSET dùng
    // lại neo đó qua `offsetSpillAnchor` (lát 113) — giá trị, lỗi #SPILL!,
    // #REF!, #VALUE! đi qua đúng như OFFSET(D1#,...) trực tiếp.
    // ĐÃ XONG ở lát 115: OFFSET qua tên có công thức là `=D1#`
    // (defineNameExpression "Alias") nay dịch trên lưới tràn như
    // OFFSET(D1#,...) — theo biểu thức đích của tên. ĐÃ XONG ở lát 116:
    // OFFSET(INDIRECT("D1#"),...) dịch trên lưới tràn qua `indirectSpillInner`.

    func testLetSpillOffset() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=LET(s,D1#,SUM(OFFSET(s,1,0)))"), .number(5), "bien LET tran dich 1: 2+3")
        XCTAssertEqual(calc(e, "=LET(s,D1#,SUM(OFFSET(s,0,0,2,1)))"), .number(3), "bien LET tran, cao 2: 1+2")
        XCTAssertEqual(calc(e, "=LET(s,D1#,SUM(OFFSET(s,0,0)))"), .number(6), "bien LET tran giu nguyen: 1+2+3")
        XCTAssertEqual(calc(e, "=LET(s,D1#,ROWS(OFFSET(s,0,0)))"), .number(3))
    }

    func testLetSpillOffsetMatrix() {
        let e = engine()
        e.setFormula("=SEQUENCE(1,3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=LET(s,D1#,SUM(OFFSET(s,0,1)))"), .number(5), "ngang: 2+3")
        e.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=LET(s,D1#,SUM(OFFSET(s,1,1)))"), .number(4), "ma tran 2x2 dich (1,1)")
        XCTAssertEqual(calc(e, "=LET(s,D1#,SUM(OFFSET(s,0,0,1,2)))"), .number(3), "ma tran, hang 1: 1+2")
    }

    func testLetSpillOffsetCrossSheet() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.addSheet("Other")
        e.setFormula("=LET(s,Data!D1#,SUM(OFFSET(s,1,0)))", sheet: "Other", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Other", at: "A1"), .number(5), "bien tran neo tren sheet khac")
    }

    func testLambdaSpillOffset() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=LAMBDA(x,SUM(OFFSET(x,1,0)))(D1#)"), .number(5),
                       "OFFSET tren tham so LAMBDA tran: 2+3")
        XCTAssertEqual(calc(e, "=LET(s,D1#,LAMBDA(x,SUM(OFFSET(x,1,0)))(s))"), .number(5),
                       "LET -> LAMBDA: bien tran qua doi so")
        XCTAssertEqual(calc(e, "=LET(s,D1#,LET(t,s,SUM(OFFSET(t,1,0))))"), .number(5),
                       "LET long nhau: bien tran truyen qua ten")
        XCTAssertEqual(calc(e, "=LET(s,D1#,LAMBDA(s,SUM(OFFSET(s,1,0)))(5))"), .error("#VALUE!"),
                       "tham so che bien tran: OFFSET(5) -> #VALUE!")
    }

    func testLambdaSpillCapturedVar() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        // Lambda tạo trong LET, chụp biến tràn s, gọi sau trong cùng phạm vi.
        XCTAssertEqual(calc(e, "=LET(s,D1#,LET(f,LAMBDA(x,SUM(OFFSET(s,1,0))),f(0)))"), .number(5),
                       "lambda chup bien tran cua LET bao ngoai")
        // Lambda tạo TRƯỚC khi s tồn tại: thân không thấy s (phạm vi từ vựng).
        XCTAssertEqual(calc(e, "=LET(f,LAMBDA(x,SUM(OFFSET(s,1,0))),LET(s,D1#,f(0)))"), .error("#NAME?"),
                       "lambda khong chup bien LET tao sau no")
    }

    func testLetSpillOffsetErrors() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=LET(s,D1#,SUM(OFFSET(s,-1,0)))"), .error("#REF!"), "dich len khoi bang")
        XCTAssertEqual(calc(e, "=LET(s,D1#,SUM(OFFSET(s,0,0,0,1)))"), .error("#VALUE!"), "cao = 0")
        XCTAssertEqual(calc(e, "=LET(s,5,SUM(OFFSET(s,0,0)))"), .error("#VALUE!"), "bien vo huong khong phai tham chieu")
        XCTAssertEqual(calc(e, "=LET(s,D1#,SUM(OFFSET(s,0,0,5,1)))"), .number(6), "vuot luoi dem o trong")
    }

    func testLetSpillOffsetBlocked() {
        let e = engine()
        e.setValue(.number(99), sheet: "Data", at: "D2")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=LET(s,D1#,SUM(s))"), .error("#SPILL!"), "neo bi chan: LET lan #SPILL!")
        XCTAssertEqual(calc(e, "=LET(s,D1#,SUM(OFFSET(s,0,0)))"), .error("#SPILL!"), "neo bi chan: OFFSET lan #SPILL!")
    }

    func testLetSpillOffsetControls() {
        // Đối chứng đã đúng trước lát 114 (không hồi quy).
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=LET(s,D1#,SUM(s))"), .number(6), "LET giu mang tran: SUM = 6")
        XCTAssertEqual(calc(e, "=LET(s,D1#,ROWS(s))"), .number(3), "ROWS tren bien tran")
        XCTAssertEqual(calc(e, "=LET(r,A1:B2,SUM(OFFSET(r,1,0)))"), .number(7), "LET giu vung thuong (3+4)")
    }

    func testOffsetSpillIndirectNowRef() {
        // ĐÃ XONG ở lát 116: INDIRECT("D1#") nay được OFFSET nhận như tham
        // chiếu tràn (Excel trả 6); trước đó trả #VALUE! vì INDIRECT chỉ
        // trả `.array` (giới hạn đã biết lát 112/113).
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"D1#\"),0,0))"), .number(6))
        XCTAssertEqual(calc(e, "=SUM(OFFSET({1,2;3,4},0,0))"), .error("#VALUE!"), "hang mang khong phai tham chieu")
    }

    // MARK: M7 lát 115 — OFFSET qua tên có công thức là `=D1#` (Excel 365).
    // Kỳ vọng theo Microsoft Support "Define and use names in formulas"
    // (tên giữ được tham chiếu, kể cả tham chiếu tràn) + "OFFSET function"
    // (tham chiếu đầu tiên nhận mọi tham chiếu). Trước lát này tên `=D1#`
    // chỉ trả `.array` qua `spillValue` nên OFFSET thấy mảng, không thấy
    // neo tràn → #VALUE! (probe lat114: SUM(Alias)=6 đúng, OFFSET Alias=
    // #VALUE! trong khi Excel được cho là trả 6 — chưa kiểm bằng Excel
    // thật). Lát này OFFSET theo biểu thức đích của tên: đích là `D1#`
    // thì dịch trên lưới tràn như OFFSET(D1#,...) trực tiếp (lát 113).
    // LO 24.2 không làm oracle được (không có SEQUENCE/toán tử "#",
    // như lát 113/114) nên không chạy probe LO cho lát này.
    // GIỚI HẠN ĐÃ BIẾT (ĐÃ XONG ở lát 123): tên có công thức là
    // OFFSET(D1#,...) nay dùng được như tham chiếu tràn đã dịch
    // (`testOffsetSpillNamedFormula`).

    func testOffsetThroughSpillName() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.defineNameExpression("Alias", expr: .spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 1))))
        XCTAssertEqual(calc(e, "=SUM(Alias)"), .number(6), "ten =D1# giu gia tri tran")
        XCTAssertEqual(calc(e, "=OFFSET(Alias,0,0)"), .number(1), "o don lay goc tren-trai")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Alias,0,0))"), .number(6), "1+2+3")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(Alias,0,0))"), .number(3))
        XCTAssertEqual(calc(e, "=COLUMNS(OFFSET(Alias,0,0))"), .number(1))
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Alias,1,0))"), .number(5), "2+3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Alias,0,0,2,1))"), .number(3), "1+2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Alias,0,0,1,1))"), .number(1))
        // Neo là công thức tham chiếu vùng (lát 113): D1 = B1:B3.
        let e2 = engine()
        e2.setValue(.number(6), sheet: "Data", at: "B3")
        e2.setFormula("=B1:B3", sheet: "Data", at: "D1")
        e2.defineNameExpression("Alias", expr: .spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 1))))
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(Alias,0,0))"), .number(12), "2+4+6")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(Alias,1,0))"), .number(10), "4+6")
    }

    func testOffsetThroughSpillNameHorizontalMatrix() {
        let e = engine()
        e.setFormula("=SEQUENCE(1,3)", sheet: "Data", at: "D1")
        e.defineNameExpression("Alias", expr: .spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 1))))
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Alias,0,1))"), .number(5), "ngang: 2+3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Alias,0,0,1,2))"), .number(3), "1+2")
        XCTAssertEqual(calc(e, "=COLUMNS(OFFSET(Alias,0,0))"), .number(3))
        e.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Alias,1,1))"), .number(4), "ma tran 2x2 dich (1,1)")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Alias,0,0,1,2))"), .number(3), "ma tran, hang 1: 1+2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Alias,0,1,2,1))"), .number(6), "ma tran, cot 2: 2+4")
    }

    func testOffsetThroughSpillNameChainedAndQualified() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.defineNameExpression("Alias", expr: .spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 1))))
        e.defineNameExpression("Alias2", expr: .name("Alias"))
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Alias2,1,0))"), .number(5), "chuoi ten Alias2 -> Alias -> D1#")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Data!Alias,1,0))"), .number(5), "ten tran qua dinh ro sheet")
        e.addSheet("Other")
        e.setFormula("=SUM(OFFSET(Alias,1,0))", sheet: "Other", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Other", at: "A1"), .number(5), "ten tran dung tu sheet khac")
    }

    func testOffsetThroughSpillNameOutsideGrid() {
        let e = engine()
        e.setValue(.number(99), sheet: "Data", at: "D4")
        e.setFormula("=SEQUENCE(2)", sheet: "Data", at: "D5")
        e.setValue(.number(50), sheet: "Data", at: "D7")
        e.defineNameExpression("Alias", expr: .spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 5))))
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Alias,-1,0,3,1))"), .number(102), "99+1+2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Alias,0,0,3,1))"), .number(53), "1+2+50")
    }

    func testOffsetThroughSpillNameErrors() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.defineNameExpression("Alias", expr: .spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 1))))
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Alias,0,0,0,1))"), .error("#VALUE!"), "cao = 0")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Alias,0,0,1,0))"), .error("#VALUE!"), "rong = 0")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Alias,-1,0))"), .error("#REF!"), "dich len hang 0")
        // Neo bị chặn tràn → #SPILL! lan qua tên.
        let e2 = engine()
        e2.setValue(.number(99), sheet: "Data", at: "D2")
        e2.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e2.defineNameExpression("Alias", expr: .spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 1))))
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(Alias,0,0))"), .error("#SPILL!"), "neo bi chan: OFFSET lan #SPILL!")
        // Neo không tràn (hằng) → #VALUE! như chính toán tử "#".
        let e3 = engine()
        e3.setValue(.number(5), sheet: "Data", at: "D1")
        e3.defineNameExpression("Alias", expr: .spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 1))))
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(Alias,0,0))"), .error("#VALUE!"), "neo la hang")
        // Vòng tên → #REF! (lát 17), không đệ quy vô hạn.
        let e4 = engine()
        e4.defineNameExpression("A", expr: .name("B"))
        e4.defineNameExpression("B", expr: .name("A"))
        XCTAssertEqual(calc(e4, "=SUM(OFFSET(A,0,0))"), .error("#REF!"), "vong ten A->B->A")
    }

    func testOffsetThroughSpillNameControls() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        // Tên có công thức là SEQUENCE: chỉ trả mảng, không phải tham chiếu
        // nên OFFSET vẫn #VALUE! như Excel (đối chứng, không hồi quy).
        e.defineNameExpression("Seq", expr: .call("SEQUENCE", [.number(3)]))
        XCTAssertEqual(calc(e, "=SUM(Seq)"), .number(6), "ten SEQUENCE giu gia tri")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Seq,0,0))"), .error("#VALUE!"), "SEQUENCE khong phai tham chieu")
        // Tên có công thức là ô thường: đã đúng trước lát 115 (qua .ref).
        e.defineNameExpression("Cell1", expr: .cell(sheet: "Data", ref: CellReference(column: 1, row: 1)))
        XCTAssertEqual(calc(e, "=OFFSET(Cell1,0,0)"), .number(1))
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Cell1,1,0))"), .number(3), "A2")
        // Biến LET che tên định nghĩa: OFFSET thấy biến, không thấy tên.
        e.defineNameExpression("Alias", expr: .spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 1))))
        XCTAssertEqual(calc(e, "=LET(Alias,5,SUM(OFFSET(Alias,0,0)))"), .error("#VALUE!"),
                       "bien LET vo huong che ten tran")
        XCTAssertEqual(calc(e, "=LET(Alias,D1#,SUM(OFFSET(Alias,1,0)))"), .number(5),
                       "bien LET tran van dung neo cua no, khong dung ten")
    }

    // MARK: M7 lát 116 — OFFSET(INDIRECT("D1#"),...) (Excel 365).
    // Kỳ vọng theo Microsoft Support "OFFSET function" (tham chiếu đầu tiên
    // nhận mọi tham chiếu, kể cả vùng tràn) + "INDIRECT function" (INDIRECT
    // trả về tham chiếu nên INDIRECT("D1#") là tham chiếu tràn). Trước lát
    // này INDIRECT("D1#") chỉ trả `.array` qua `indirectSpill` nên OFFSET
    // thấy mảng, không thấy neo tràn → #VALUE! (giới hạn đã biết lát 112/
    // 113). Lát này OFFSET nhận dạng chuỗi tràn của INDIRECT rồi dịch trên
    // lưới tràn như OFFSET(D1#,...) trực tiếp (lát 113) — cả kiểu A1, R1C1,
    // chuỗi động, tên neo, và qua tên có công thức là INDIRECT("D1#").
    // LO 24.2 không làm oracle được (không có SEQUENCE/toán tử "#",
    // như lát 113/114/115) nên không chạy probe LO cho lát này.

    func testOffsetIndirectSpillVertical() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=OFFSET(INDIRECT(\"D1#\"),0,0)"), .number(1), "o don lay goc tren-trai")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"D1#\"),0,0))"), .number(6), "1+2+3")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(INDIRECT(\"D1#\"),0,0))"), .number(3))
        XCTAssertEqual(calc(e, "=COLUMNS(OFFSET(INDIRECT(\"D1#\"),0,0))"), .number(1))
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"D1#\"),1,0))"), .number(5), "2+3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"D1#\"),0,0,2,1))"), .number(3), "1+2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"D1#\"),0,0,1,1))"), .number(1))
    }

    func testOffsetIndirectSpillMatrix() {
        let e = engine()
        e.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"D1#\"),1,1))"), .number(4))
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"D1#\"),0,1,2,1))"), .number(6), "2+4")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"D1#\"),0,0,1,2))"), .number(3), "1+2")
    }

    func testOffsetIndirectSpillSheetQualifiedAndDynamic() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"Data!D1#\"),1,0))"), .number(5), "ten sheet dinh ro")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"'Data'!D1#\"),1,0))"), .number(5), "ten sheet trong nhay don")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"d1#\"),1,0))"), .number(5), "chu thuong")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"D\"&\"1#\"),1,0))"), .number(5), "chuoi dong noi chuoi")
        e.addSheet("Other")
        e.setFormula("=SUM(OFFSET(INDIRECT(\"Data!D1#\"),0,0))", sheet: "Other", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Other", at: "A1"), .number(6), "neo tren sheet khac")
    }

    func testOffsetIndirectSpillR1C1() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"R1C4#\",FALSE),0,0))"), .number(6), "R1C4# = D1#")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"R1C4#\",FALSE),1,0))"), .number(5), "2+3")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(INDIRECT(\"R1C4#\",FALSE),0,0))"), .number(3))
    }

    func testOffsetIndirectSpillChainedNamedAndViaName() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "E1")
        e.setFormula("=E1#", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"D1#\"),1,0))"), .number(5), "chuoi tran D1# -> E1#")
        e.defineName("SpillSrc", sheet: "Data", range: CellRange("D1:D1")!)
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"SpillSrc#\"),0,0,2,1))"), .number(3), "ten vung 1 o neo tran")
        // Tên có công thức là INDIRECT("D1#") — OFFSET theo chuỗi INDIRECT tới neo.
        e.defineNameExpression("ViaIndirect", expr: .call("INDIRECT", [.string("D1#")]))
        XCTAssertEqual(calc(e, "=SUM(ViaIndirect)"), .number(6), "ten INDIRECT giu gia tri tran")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(ViaIndirect,1,0))"), .number(5), "OFFSET qua ten INDIRECT")
    }

    func testOffsetIndirectSpillErrors() {
        // Neo không tràn → #REF! (như chính INDIRECT, lát 112), không phải #VALUE!.
        let e = engine()
        e.setValue(.number(5), sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"D1#\"),0,0))"), .error("#REF!"), "neo la hang")
        e.setFormula("=1+1", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"D1#\"),0,0))"), .error("#REF!"), "cong thuc vo huong khong tran")
        XCTAssertEqual(calc(engine(), "=SUM(OFFSET(INDIRECT(\"D9#\"),0,0))"), .error("#REF!"), "o trong khong tran")
        // "#" sai vị trí / sheet lạ → #REF! như INDIRECT.
        XCTAssertEqual(calc(engine(), "=SUM(OFFSET(INDIRECT(\"D1:D3#\"),0,0))"), .error("#REF!"), "# sau vung")
        XCTAssertEqual(calc(engine(), "=SUM(OFFSET(INDIRECT(\"Nope!D1#\"),0,0))"), .error("#REF!"), "sheet khong ton tai")
        XCTAssertEqual(calc(engine(), "=SUM(OFFSET(INDIRECT(\"R1C4:R3C4#\",FALSE),0,0))"), .error("#REF!"), "# sau vung R1C1")
        // Neo bị chặn tràn → #SPILL! lan qua INDIRECT.
        let e2 = engine()
        e2.setValue(.number(99), sheet: "Data", at: "D2")
        e2.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(INDIRECT(\"D1#\"),0,0))"), .error("#SPILL!"), "neo bi chan")
        // Lỗi kích thước/dịch của OFFSET giữ nguyên.
        let e3 = engine()
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(INDIRECT(\"D1#\"),0,0,0,1))"), .error("#VALUE!"), "cao = 0")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(INDIRECT(\"D1#\"),-1,0))"), .error("#REF!"), "dich len hang 0")
    }

    func testOffsetIndirectSpillControls() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        // INDIRECT không "#" vẫn trả `.ref` như trước (đối chứng, không hồi quy).
        e.setValue(.number(5), sheet: "Data", at: "A1")
        e.setValue(.number(7), sheet: "Data", at: "A2")
        XCTAssertEqual(calc(e, "=OFFSET(INDIRECT(\"A1\"),0,0)"), .number(5), "INDIRECT thuong van la tham chieu")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"A1:A2\"),1,0))"), .number(7))
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"Nope\"),0,0))"), .error("#REF!"), "ten la qua INDIRECT")
        // INDIRECT("D1#") đứng một mình vẫn trả mảng như lát 112 (không hồi quy).
        XCTAssertEqual(calc(e, "=SUM(INDIRECT(\"D1#\"))"), .number(6))
        XCTAssertEqual(calc(e, "=INDIRECT(\"D1#\")"), .number(1), "o don lay goc tren-trai")
    }

    // MARK: M7 lát 117 — IF với điều kiện vô hướng trả nguyên nhánh mảng/vùng tràn (Excel 365).
    // Kỳ vọng theo Microsoft Support "IF function" (Excel 365: IF trả mảng khi
    // nhánh được chọn là mảng/vùng — dynamic arrays) + "Dynamic array formulas"
    // (một công thức trả mảng sẽ tràn). Trước lát này đường scalar của IF ép
    // nhánh qua `scalar()`: nhánh tràn D1# chỉ còn phần tử góc trên-trái (1),
    // nhánh vùng A1:B2 → #VALUE! (không giao ngầm được ngoài CSE). Lát này IF
    // với điều kiện vô hướng trả nguyên giá trị nhánh (mảng giữ nguyên, vùng/
    // hợp nhất trải thành mảng qua `materialize`) để tràn như Excel 365; điều
    // kiện mảng nhiều ô vẫn đi đường `ifArray` như cũ; trong CSE, `scalar()`
    // ở tầng trên vẫn lấy đúng phần tử theo vị trí từng ô (như mọi hàm trả
    // mảng khác). Golden Excel 2016 không có ca IF điều kiện vô hướng +
    // nhánh mảng/vùng (2016 chưa có mảng động; các ca IF trong golden đều có
    // nhánh vô hướng hoặc điều kiện mảng) nên bộ golden không đổi. LO 24.2
    // không làm oracle được cho nhánh tràn (không có SEQUENCE/toán tử "#");
    // 6 ca nhánh vùng A1:B2 đi vào oracle, LO 24.2.7.2 khớp 6/6 (trả mảng
    // trong ngữ cảnh SUM như Excel 365) nên không cần mục đã biết.
    // GIỚI HẠN ĐÃ BIẾT: OFFSET(CHOOSE(1,D1#),...) ĐÃ XONG ở lát 118
    // (CHOOSE trả `.array`, OFFSET nay theo CHOOSE tới neo tràn);
    // INDEX(...):INDEX(...) ĐÃ XONG ở lát 119 (toán tử vùng `:`).

    func testIfScalarCondSpillBranch() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,D1#,0))"), .number(6), "nhanh tran giu nguyen: 1+2+3")
        XCTAssertEqual(calc(e, "=SUM(IF(FALSE,D1#,0))"), .number(0), "nhanh else vo huong")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,D1#,10))"), .number(6), "nhanh else bi bo qua")
        XCTAssertEqual(calc(e, "=IF(FALSE,D1#,5)"), .number(5), "else vo huong tra thang")
        XCTAssertEqual(calc(e, "=IF(TRUE,5,D1#)"), .number(5), "nhanh then vo huong tra thang")
        XCTAssertEqual(calc(e, "=IF(TRUE,D1#,0)"), .number(1), "o don lay goc tren-trai")
        XCTAssertEqual(calc(e, "=LET(s,D1#,SUM(IF(TRUE,s,0)))"), .number(6), "IF tren bien LET tran")
    }

    func testIfScalarCondRangeBranch() {
        XCTAssertEqual(calc(engine(), "=SUM(IF(TRUE,A1:B2,0))"), .number(10), "nhanh vung tran thanh mang: 1+2+3+4")
        XCTAssertEqual(calc(engine(), "=SUM(IF(FALSE,A1:B2,0))"), .number(0))
        XCTAssertEqual(calc(engine(), "=IF(TRUE,A1,0)"), .number(1), "vung 1 o tra gia tri o")
        XCTAssertEqual(calc(engine(), "=IF(FALSE,A1:B2,7)"), .number(7), "else vo huong")
        XCTAssertEqual(calc(engine(), "=SUM(IF(1,A1:B2,0))"), .number(10), "dieu kien so 1 = TRUE")
        XCTAssertEqual(calc(engine(), "=SUM(IF(0,A1:B2,9))"), .number(9), "dieu kien so 0 = FALSE")
        // Trong CSE, IF vẫn lấy đúng phần tử theo vị trí từng ô (không hồi quy).
        let e = engine()
        XCTAssertEqual(cse(e, "=IF(TRUE,A1:B2,0)", "D1:E2"),
                       [.number(1), .number(2), .number(3), .number(4)])
        XCTAssertEqual(cse(e, "=IF(FALSE,A1:B2,0)", "D1:E2"),
                       [.number(0), .number(0), .number(0), .number(0)])
    }

    func testIfScalarCondErrors() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(IF(1/0,D1#,0))"), .error("#DIV/0!"), "loi dieu kien lan ra")
        XCTAssertEqual(calc(e, "=SUM(IF(\"x\",D1#,0))"), .error("#VALUE!"), "dieu kien khong phai logic")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,D1#))"), .number(6), "IF 2 doi so, dieu kien dung -> nhanh tran")
        XCTAssertEqual(calc(e, "=SUM(IF(FALSE,D1#))"), .number(0), "IF 2 doi so, dieu kien sai -> FALSE, SUM=0")
        // Nhánh lỗi lan nguyên vẹn.
        let e2 = engine()
        e2.setFormula("=1/0", sheet: "Data", at: "A1")
        XCTAssertEqual(calc(e2, "=IF(TRUE,A1,0)"), .error("#DIV/0!"), "nhanh then la o loi")
        XCTAssertEqual(calc(e2, "=SUM(IF(FALSE,0,A1))"), .error("#DIV/0!"), "nhanh else la o loi")
        // Neo bị chặn tràn → #SPILL! lan qua IF.
        let e3 = engine()
        e3.setValue(.number(99), sheet: "Data", at: "D2")
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e3, "=SUM(IF(TRUE,D1#,0))"), .error("#SPILL!"), "neo bi chan")
        XCTAssertEqual(calc(e3, "=IF(TRUE,D1#,0)"), .error("#SPILL!"), "neo bi chan, o don")
    }

    func testIfScalarCondControls() {
        // Đối chứng đã đúng trước lát 117 (không hồi quy).
        XCTAssertEqual(calc(engine(), "=IF(TRUE,5,6)"), .number(5))
        XCTAssertEqual(calc(engine(), "=IF(FALSE,5,6)"), .number(6))
        XCTAssertEqual(calc(engine(), "=IF(1,\"y\",\"n\")"), .string("y"))
        XCTAssertEqual(calc(engine(), "=IF(0,\"y\")"), .bool(false), "khong co nhanh else -> FALSE")
        XCTAssertEqual(calc(engine(), "=IF(TRUE,A1,0)"), .number(1), "nhanh then la o don")
        // Điều kiện mảng nhiều ô vẫn đi đường ifArray như cũ.
        XCTAssertEqual(calc(engine(), "=SUM(IF(A1:B2>1,10,20))"), .number(50), "{20,10;10,10}")
        XCTAssertEqual(calc(engine(), "=SUM(IF(A1:B2>1,D1#,0))"), .error("#VALUE!"), "dieu kien mang, nhanh tran lech hinh")
    }

    // MARK: M7 lát 118 — OFFSET(CHOOSE(1,D1#),...) (Excel 365).
    // Kỳ vọng theo Microsoft Support "CHOOSE function" (CHOOSE trả giá trị
    // của đối số được chọn — kể cả khi đó là tham chiếu tràn) + "OFFSET
    // function" (tham chiếu đầu tiên nhận mọi tham chiếu, kể cả vùng tràn).
    // Trước lát này CHOOSE trả `.array` nên OFFSET chỉ thấy mảng, không thấy
    // neo tràn → #VALUE! (giới hạn đã biết lát 117). Lát này OFFSET theo
    // CHOOSE tới neo tràn qua `chooseSpillInner` rồi dịch trên lưới tràn như
    // OFFSET(D1#,...) trực tiếp (lát 113), theo đúng mẫu lát 116 (INDIRECT).
    // LO 24.2 không làm oracle được cho phần tràn (không có SEQUENCE/toán
    // tử "#", như lát 113/114/115); phần vùng thường (CHOOSE(1,A1:B2)) đi
    // vào oracle làm đối chứng.
    // GIỚI HẠN ĐÃ BIẾT: INDEX(...):INDEX(...) ĐÃ XONG ở lát 119
    // (toán tử vùng `:` giữa hai biểu thức trả tham chiếu); OFFSET trên
    // vùng tràn làm đầu mút `:` vẫn #VALUE! (OFFSET(D1#,...) trả mảng giá
    // trị, chưa giữ tham chiếu — việc lát sau).

    func testOffsetChooseSpill() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1,D1#),0,0))"), .number(6), "1+2+3")
        XCTAssertEqual(calc(e, "=OFFSET(CHOOSE(1,D1#),0,0)"), .number(1), "o don lay goc tren-trai")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1,D1#),1,0))"), .number(5), "dich 1: 2+3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1,D1#),0,0,2,1))"), .number(3), "cao 2: 1+2")
        XCTAssertEqual(calc(e, "=ROWS(OFFSET(CHOOSE(1,D1#),0,0))"), .number(3))
        XCTAssertEqual(calc(e, "=COLUMNS(OFFSET(CHOOSE(1,D1#),0,0))"), .number(1))
        // Lưới ngang + ma trận.
        let e2 = engine()
        e2.setFormula("=SEQUENCE(1,3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(CHOOSE(1,D1#),0,1))"), .number(5), "ngang: 2+3")
        let e3 = engine()
        e3.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(CHOOSE(1,D1#),1,1))"), .number(4), "ma tran dich (1,1)")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(CHOOSE(1,D1#),0,0,1,2))"), .number(3), "ma tran, hang 1: 1+2")
        // Neo trên sheet khác.
        let e4 = engine()
        e4.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e4.addSheet("Other")
        e4.setFormula("=SUM(OFFSET(CHOOSE(1,Data!D1#),1,0))", sheet: "Other", at: "A1")
        e4.recalculate()
        XCTAssertEqual(e4.value(sheet: "Other", at: "A1"), .number(5), "neo tran sheet khac")
    }

    func testOffsetChooseSpillIndex() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.setFormula("=SEQUENCE(3,1,10,1)", sheet: "Data", at: "E1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(2,D1#,E1#),0,0))"), .number(33), "chon nhanh 2: 10+11+12")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1+0,D1#),0,0))"), .number(6), "chi so la bieu thuc")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1.9,D1#),0,0))"), .number(6), "chi so cat ve nguyen")
        // CHOOSE lồng nhau + CHOOSE qua INDIRECT.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1,CHOOSE(1,D1#)),0,0))"), .number(6), "CHOOSE long nhau")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1,INDIRECT(\"D1#\")),0,0))"), .number(6), "CHOOSE qua INDIRECT")
        // Chỉ số ngoài phạm vi / không phải số → #VALUE! như CHOOSE trực tiếp.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(0,D1#),0,0))"), .error("#VALUE!"), "chi so 0")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(2,D1#),0,0))"), .error("#VALUE!"), "chi so vuot")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(\"x\",D1#),0,0))"), .error("#VALUE!"), "chi so chuoi")
    }

    func testOffsetChooseSpillName() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.defineNameExpression("Alias", expr: .spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 1))))
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1,Alias),0,0))"), .number(6), "CHOOSE qua ten =D1#")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1,Alias),1,0))"), .number(5), "dich 1: 2+3")
        // Tên có công thức là CHOOSE(1,D1#) — OFFSET theo chuỗi tên qua `spillExpr`.
        let e2 = engine()
        e2.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e2.defineNameExpression("Ch", expr: .call("CHOOSE", [.number(1), .spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 1)))]))
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(Ch,0,0))"), .number(6), "ten =CHOOSE(1,D1#)")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(Ch,1,0))"), .number(5), "dich 1: 2+3")
        // Biến LET giữ tràn (lát 114): CHOOSE qua biến cũng theo được neo.
        let e3 = engine()
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e3, "=LET(s,D1#,SUM(OFFSET(CHOOSE(1,s),1,0)))"), .number(5), "CHOOSE qua bien LET tran")
    }

    func testOffsetChooseSpillErrors() {
        // Neo không tràn (công thức vô hướng) → #VALUE! như OFFSET(D1#).
        let e = engine()
        e.setFormula("=5", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(CHOOSE(1,D1#),0,0))"), .error("#VALUE!"), "neo khong tran")
        // Neo bị chặn tràn → #SPILL! lan qua.
        let e2 = engine()
        e2.setValue(.number(99), sheet: "Data", at: "D2")
        e2.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(CHOOSE(1,D1#),0,0))"), .error("#SPILL!"), "neo bi chan")
        // Hằng mảng không phải tham chiếu → #VALUE!.
        let e3 = engine()
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(CHOOSE(1,{1,2;3,4}),0,0))"), .error("#VALUE!"), "hang mang")
        // Vùng thường qua CHOOSE vẫn là tham chiếu (đối chứng, không hồi quy).
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(CHOOSE(1,A1:B2),1,0))"), .number(7), "CHOOSE(1,A1:B2) dich 1: 3+4")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(CHOOSE(1,A1:B2),0,0))"), .number(10), "CHOOSE(1,A1:B2) giu nguyen")
        // Lỗi trong nhánh được chọn lan nguyên vẹn.
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(CHOOSE(1,1/0),0,0))"), .error("#DIV/0!"), "nhanh loi")
        // Lỗi kích thước/dịch của OFFSET giữ nguyên.
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(CHOOSE(1,D1#),0,0,0,1))"), .error("#VALUE!"), "cao = 0")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(CHOOSE(1,D1#),-1,0))"), .error("#REF!"), "dich len hang 0")
    }

    func testOffsetChooseSpillControls() {
        // Đối chứng đã đúng trước lát 118 (không hồi quy).
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,0,0))"), .number(6), "OFFSET(D1#) truc tiep")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,D1#))"), .number(6), "CHOOSE rieng van tra mang")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,D1#,0))"), .number(6), "IF lat 117 khong doi")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDIRECT(\"D1#\"),0,0))"), .number(6), "INDIRECT lat 116 khong doi")
    }

    // MARK: M7 lát 119 — toán tử vùng `:` giữa hai biểu thức trả tham chiếu:
    // `INDEX(...):INDEX(...)` (Excel 365, Microsoft Support "INDEX function"
    // trả tham chiếu + "Calculation operators" — toán tử `:` nối hai tham
    // chiếu thành một vùng). Trước lát này parser không nhận `:` sau lời gọi
    // hàm nên mọi công thức dạng này đều #NAME? (giới hạn đã biết lát 118).
    // Lát này parser dựng `.rangeOp`, tầng engine phân giải mỗi đầu mút
    // thành tham chiếu (vùng thường qua `eval`, vùng tràn qua `spillRange`
    // kèm lưới để trải giá trị — ô tràn không lưu giá trị vào lưới ô nên
    // `.ref` đọc ra rỗng) rồi nối thành hộp bao cả hai đầu mút. Số nguyên
    // viết thẳng làm đầu mút = cả hàng đó (như `A1:2`, `2:A1`); số tính ra
    // (vd. `INDEX({1,2},1)`) không phải tham chiếu nên vẫn #VALUE! như Excel.
    // Phần không tràn đi vào oracle làm đối chứng (LO 24.2.7.2); phần tràn
    // D1# thì LO không làm được (không có SEQUENCE/toán tử "#").
    // GIỚI HẠN ĐÃ BIẾT (cập nhật lát 122): `Sheet!A1:Sheet!B2` ĐÃ XONG
    // (cùng sheet → vùng thường, khác sheet → 3D); `OFFSET(D1#,...):...`
    // cũng ĐÃ XONG ở lát 120 (giữ tham chiếu đã dịch qua offsetSpillEndpoint).

    func testIndexRangeOp() {
        let e = engine()
        e.setValue(.number(5), sheet: "Data", at: "A3")
        e.setValue(.number(6), sheet: "Data", at: "B3")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:B3,1,1):INDEX(A1:B3,3,2))"), .number(21), "A1:B3")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:B3,3,2):INDEX(A1:B3,1,1))"), .number(21), "dao dau")
        XCTAssertEqual(calc(e, "=INDEX(A1:B3,2,2)"), .number(4), "o don")
        XCTAssertEqual(calc(e, "=SUM(A1:INDEX(A1:B3,3,2))"), .number(21), "o : INDEX")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:B3,1,2):B3)"), .number(12), "INDEX : o")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(A1,1,0):OFFSET(A1,2,0))"), .number(8), "OFFSET:OFFSET")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:B3,1,1):INDEX(A1:B3,1,1))"), .number(1), "cung o")
        XCTAssertEqual(calc(e, "=SUM((INDEX(A1:B3,1,1):INDEX(A1:B3,2,2)))"), .number(10), "trong ngoac")
        XCTAssertEqual(calc(e, "=SUM(A1:2)"), .number(10), "A1 : hang 2 = 1+2+3+4")
        XCTAssertEqual(calc(e, "=SUM(2:A1)"), .number(10), "hang 2 : A1")
        XCTAssertEqual(calc(e, "=SUM(INDEX(INDEX(A1:B3,1,1),1):INDEX(A1:B3,2,2))"), .number(10), "INDEX long nhau")
        // Hộp bao cả hai đầu mút (oracle LO 24.2.7.2 phân xử, lát 119):
        // INDEX(...,0) là cả cột nên `:INDEX(...,2)` vẫn bao cả cột.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:A3,0):INDEX(A1:A3,2))"), .number(9), "hop bao: A1:A3 = 1+3+5")
        XCTAssertEqual(calc(e, "=SUM(B2:B3:A1)"), .number(21), "hop bao: A1:B3")
    }

    func testIndexRangeOpErrors() {
        let e = engine()
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:B2,3,1):INDEX(A1:B2,3,1))"), .error("#REF!"), "ngoai pham vi")
        XCTAssertEqual(calc(e, "=SUM(INDEX({1,2},1):INDEX({1,2},2))"), .error("#VALUE!"), "hang mang khong phai tham chieu")
        XCTAssertEqual(calc(e, "=SUM(INDEX(SEQUENCE(3),1):INDEX(SEQUENCE(3),2))"), .error("#VALUE!"), "ket qua ham khong phai tham chieu")
        let e2 = engine()
        e2.addSheet("Other")
        // Đặt ở Z99 (lát 122): công thức ở Other!A1 sẽ tự tham chiếu qua
        // Other!A1:B2 (nay `:` đã có cạnh phụ thuộc) → #REF! vì vòng,
        // không còn đo được ý định của ca này là hai sheet khác nhau.
        e2.setFormula("=SUM(INDEX(Data!A1:B2,1,1):INDEX(Other!A1:B2,1,1))", sheet: "Other", at: "Z99")
        e2.recalculate()
        XCTAssertEqual(e2.value(sheet: "Other", at: "Z99"), .error("#VALUE!"), "hai sheet khac nhau")
    }

    func testIndexSpillRangeOp() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(INDEX(D1#,2):INDEX(D1#,3))"), .number(5), "2+3")
        XCTAssertEqual(calc(e, "=INDEX(D1#,2)"), .number(2), "o don tran")
        XCTAssertEqual(calc(e, "=SUM(INDEX(D1#,0))"), .number(6), "ca cot tran")
        XCTAssertEqual(calc(e, "=SUM(INDEX(D1#,1):INDEX(D1#,3))"), .number(6), "ca tran")
        XCTAssertEqual(calc(e, "=SUM(INDEX(D1#,3):INDEX(D1#,1))"), .number(6), "dao dau tran")
        let e2 = engine()
        e2.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(D1#,1,1):INDEX(D1#,2,2))"), .number(10), "ma tran 1+2+3+4")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(D1#,2,1):INDEX(D1#,2,2))"), .number(7), "hang 2 tran: 3+4")
        let e3 = engine()
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e3, "=LET(s,D1#,SUM(INDEX(s,2):INDEX(s,3)))"), .number(5), "bien LET tran")
        let e4 = engine()
        e4.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e4.defineNameExpression("Alias", expr: .spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 1))))
        XCTAssertEqual(calc(e4, "=SUM(INDEX(Alias,2):INDEX(Alias,3))"), .number(5), "ten =D1#")
        let e5 = engine()
        e5.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e5, "=SUM(INDEX(INDIRECT(\"D1#\"),2):INDEX(INDIRECT(\"D1#\"),3))"), .number(5), "INDIRECT tran")
        let e6 = engine()
        e6.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e6, "=SUM(INDEX(CHOOSE(1,D1#),2):INDEX(CHOOSE(1,D1#),3))"), .number(5), "CHOOSE tran")
        XCTAssertEqual(calc(e6, "=SUM(D1#:INDEX(D1#,2))"), .number(6), "hop bao: ca tran 1+2+3")
        XCTAssertEqual(calc(e6, "=SUM(INDEX(D1#,2):D1#)"), .number(6), "hop bao: ca tran 1+2+3")
    }

    func testIndexSpillRangeOpErrors() {
        let e = engine()
        e.setValue(.number(99), sheet: "Data", at: "D2")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(INDEX(D1#,2):INDEX(D1#,3))"), .error("#SPILL!"), "neo bi chan")
        let e2 = engine()
        e2.setFormula("=5", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e2, "=SUM(INDEX(D1#,1):INDEX(D1#,2))"), .error("#VALUE!"), "neo khong tran")
    }

    /// M7 lát 120: `OFFSET(D1#,...):...` — toán tử vùng `:` với đầu mút là
    /// OFFSET trên vùng tràn. OFFSET trên tràn trả mảng giá trị (lát 113)
    /// nên `:` trước đây thấy `.array` → #VALUE!; nay đầu mút giữ tham
    /// chiếu đã dịch + lưới tràn đã dịch, `:` trải giá trị như lát 119.
    func testOffsetSpillRangeOp() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,0,0):D5)"), .number(6), "tran : o = 1+2+3")
        XCTAssertEqual(calc(e, "=SUM(D1:OFFSET(D1#,0,0))"), .number(6), "o : tran")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,1,0):D5)"), .number(5), "dich 1 hang: 2+3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,0,0,2,1):D5)"), .number(6), "cao 2: 1+2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,0,0):OFFSET(D1#,2,0))"), .number(6), "OFFSET tran : OFFSET tran")
        let e2 = engine()
        e2.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(D1#,0,1):E2)"), .number(6), "dich 1 cot: 2+4")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(D1#,1,1):F3)"), .number(4), "dich cheo: chi E2=4")
        let e3 = engine()
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e3, "=LET(s,D1#,SUM(OFFSET(s,0,0):D5))"), .number(6), "bien LET tran")
        let e4 = engine()
        e4.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e4.defineNameExpression("Alias", expr: .spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 1))))
        XCTAssertEqual(calc(e4, "=SUM(OFFSET(Alias,0,0):D5)"), .number(6), "ten =D1#")
        let e5 = engine()
        e5.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e5, "=SUM(OFFSET(INDIRECT(\"D1#\"),0,0):D5)"), .number(6), "INDIRECT tran")
        let e6 = engine()
        e6.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e6, "=SUM(OFFSET(CHOOSE(1,D1#),0,0):D5)"), .number(6), "CHOOSE tran")
        XCTAssertEqual(calc(e6, "=SUM(INDEX(OFFSET(D1#,0,0),2):INDEX(OFFSET(D1#,0,0),3))"), .number(5), "INDEX tren OFFSET tran: 2+3")
    }

    func testOffsetSpillRangeOpErrors() {
        let e = engine()
        e.setValue(.number(99), sheet: "Data", at: "D2")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,0,0):D5)"), .error("#SPILL!"), "neo bi chan")
        let e2 = engine()
        e2.setFormula("=5", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(D1#,0,0):D5)"), .error("#VALUE!"), "neo khong tran")
        let e3 = engine()
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(D1#,-1,0):D5)"), .error("#REF!"), "dich khoi bang")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(D1#,0,0,0,1):D5)"), .error("#VALUE!"), "cao 0")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(D1#,0,0,1,0):D5)"), .error("#VALUE!"), "rong 0")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(SEQUENCE(3),0,0):D5)"), .error("#VALUE!"), "OFFSET tren hang mang")
    }

    func testIndexRangeOpControls() {
        let e = engine()
        XCTAssertEqual(calc(e, "=INDEX(A1:B2,2,1)"), .number(3), "INDEX thuong khong doi")
        XCTAssertEqual(calc(e, "=INDEX({1,2;3,4},2,2)"), .number(4), "INDEX hang mang khong doi")
        XCTAssertEqual(calc(e, "=SUM(INDEX({1,2;3,4},0,2))"), .number(6), "SUM INDEX hang 0 khong doi")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(INDEX(D1#,0))"), .number(6), "SUM INDEX tran 0 khong doi")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(D1#,0,0))"), .number(6), "OFFSET tran lat 113 khong doi")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,D1#))"), .number(6), "CHOOSE tran lat 118 khong doi")
        e.setValue(.number(5), sheet: "Data", at: "A3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(A1,1,0):OFFSET(A1,2,0))"), .number(8), "OFFSET thuong : OFFSET thuong lat 119 khong doi")
        e.setValue(.number(6), sheet: "Data", at: "B3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(A1:B2,1,0),0,1))"), .number(10), "OFFSET long nhau vung thuong khong doi")
    }

    /// M7 lát 121: OFFSET lồng nhau trên vùng tràn — `OFFSET(OFFSET(D1#,...),...)`.
    /// OFFSET trong trả tham chiếu (như Excel) nên OFFSET ngoài dịch tiếp trên
    /// cùng lưới tràn: dịch gộp, cao/rộng ngoài ưu tiên rồi trong, mặc định
    /// kích thước tràn. Trước đây OFFSET trong trả mảng giá trị (lát 113) nên
    /// OFFSET ngoài chỉ thấy mảng → #VALUE!.
    func testNestedOffsetSpill() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(D1#,0,0,2,1),1,0))"), .number(5), "trong {1,2} dich 1 hang -> {2,3}")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(D1#,0,0,2,1),0,0))"), .number(3), "khong dich ngoai -> {1,2}")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(D1#,1,0),0,0))"), .number(5), "dich trong 1 hang -> {2,3}")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(D1#,0,0),1,0,1,1))"), .number(2), "ngoai kich thuoc 1x1 tai D2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(D1#,0,0,3,1),0,0,2,1))"), .number(3), "ngoai cao 2 ghi de trong 3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(D1#,0,0,2,1),1,0,1,1))"), .number(2), "gop dich + kich thuoc -> D2")
        XCTAssertEqual(calc(e, "=INDEX(OFFSET(OFFSET(D1#,0,0,2,1),1,0),2)"), .number(3), "mang gop: phan tu 2 = 3")
        let e2 = engine()
        e2.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(D1#,0,1),0,0))"), .number(6), "2D dich cot trong: {2,4}")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(D1#,0,0,2,2),1,1))"), .number(4), "2D dich cheo: chi E2=4")
        let e3 = engine()
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(OFFSET(OFFSET(D1#,0,0,2,1),1,0),0,0))"), .number(5), "long 3 lop: {2,3}")
        let e4 = engine()
        e4.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e4, "=LET(s,D1#,SUM(OFFSET(OFFSET(s,0,0,2,1),1,0)))"), .number(5), "bien LET tran")
        let e5 = engine()
        e5.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e5.defineNameExpression("Alias", expr: .spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 1))))
        XCTAssertEqual(calc(e5, "=SUM(OFFSET(OFFSET(Alias,0,0,2,1),1,0))"), .number(5), "ten =D1#")
        let e6 = engine()
        e6.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e6, "=SUM(OFFSET(OFFSET(INDIRECT(\"D1#\"),0,0,2,1),1,0))"), .number(5), "INDIRECT tran")
        let e7 = engine()
        e7.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e7, "=SUM(OFFSET(OFFSET(CHOOSE(1,D1#),0,0,2,1),1,0))"), .number(5), "CHOOSE tran")
    }

    func testNestedOffsetSpillErrors() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(D1#,-1,0),0,0))"), .error("#REF!"), "loi trong lan: dich khoi bang")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(D1#,0,0,0,1),0,0))"), .error("#VALUE!"), "loi trong lan: cao 0")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(SEQUENCE(3),0,0),0,0))"), .error("#VALUE!"), "loi trong lan: hang mang")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(D1#,0,0,2,1),-2,0))"), .error("#REF!"), "loi ngoai: dich khoi bang")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(D1#,0,0,2,1),0,0,0,1))"), .error("#VALUE!"), "loi ngoai: cao 0")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(D1#,0,0,2,1),0,0,100000,100))"), .error("#CALC!"), "loi ngoai: vuot 4M o")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(D1#,1048575,0),-1048575,0))"), .error("#REF!"), "trong vuot bien du gop ve dung")
        let e2 = engine()
        e2.setValue(.number(99), sheet: "Data", at: "D2")
        e2.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OFFSET(D1#,0,0),0,0))"), .error("#SPILL!"), "neo bi chan")
        let e3 = engine()
        e3.setFormula("=5", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(OFFSET(D1#,0,0),0,0))"), .error("#VALUE!"), "neo khong tran")
    }

    /// M7 lát 121: `:` với đầu mút là OFFSET lồng nhau trên tràn — đầu mút
    /// giữ tham chiếu đã dịch gộp + lưới neo như lát 120.
    func testNestedOffsetSpillRangeOp() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(D1#,0,0,2,1),1,0):D5)"), .number(5), "long nhau : o = 2+3")
        XCTAssertEqual(calc(e, "=SUM(D1:OFFSET(OFFSET(D1#,0,0,2,1),1,0))"), .number(6), "o : long nhau = 1+2+3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(D1#,0,0,2,1),1,0):OFFSET(D1#,2,0))"), .number(5), "long nhau : OFFSET tran")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(D1#,-1,0),0,0):D5)"), .error("#REF!"), "loi trong lan")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(OFFSET(D1#,0,0,2,1),1,0),0,0):D5)"), .number(5), "long 3 lop : o")
    }

    // MARK: M7 lát 122 — toán tử vùng `:` với đầu mút có định rõ sheet:
    // `Sheet!A1:Sheet!B2` (Excel, "Calculation operators" — `:` nối hai
    // tham chiếu thành một vùng; hai đầu có thể cùng ghi tên sheet).
    // Trước lát này parser từ chối tên sheet ở đầu phải của `:` → #NAME!.
    // Cùng sheet → vùng thường trên sheet đó; khác sheet → tham chiếu 3D
    // (`Sheet1!A1:Sheet2!B2` = A1:B2 trên mọi sheet từ Sheet1 tới Sheet2,
    // như dạng `S1:S3!A1` ở lát 106 — thứ tự theo workbook, đảo đầu vẫn
    // cùng hộp bao). Đầu trái không ghi sheet = sheet chứa công thức.
    // Phần không tràn đi vào oracle làm đối chứng (LO 24.2.7.2).

    private func engine3Sheets() -> FormulaEngine {
        let e = engine()
        e.addSheet("Other")
        for (k, v) in ["A1": 100.0, "B1": 200.0, "A2": 300.0, "B2": 400.0] {
            e.setValue(.number(v), sheet: "Other", at: k)
        }
        e.addSheet("Third")
        for (k, v) in ["A1": 10000.0, "B1": 20000.0, "A2": 30000.0, "B2": 40000.0] {
            e.setValue(.number(v), sheet: "Third", at: k)
        }
        e.addSheet("My Sheet")
        for (k, v) in ["A1": 5.0, "B1": 6.0, "A2": 7.0, "B2": 8.0] {
            e.setValue(.number(v), sheet: "My Sheet", at: k)
        }
        return e
    }

    func testQualifiedSheetRangeOp() {
        let e = engine3Sheets()
        XCTAssertEqual(calc(e, "=SUM(Data!A1:Data!B2)"), .number(10), "cung sheet: 1+2+3+4")
        XCTAssertEqual(calc(e, "=SUM(Data!B2:Data!A1)"), .number(10), "dao dau cung sheet")
        XCTAssertEqual(calc(e, "=SUM(Other!A1:Other!B2)"), .number(1000), "sheet khac: 100+200+300+400")
        XCTAssertEqual(calc(e, "=SUM(Data!A1:Other!B2)"), .number(1010), "3D Data..Other: 10+1000")
        XCTAssertEqual(calc(e, "=SUM(Other!B2:Data!A1)"), .error("#REF!"), "3D dao thu tu sheet -> #REF! (lat 106)")
        XCTAssertEqual(calc(e, "=SUM(Data!A1:Third!B2)"), .number(101010), "3D Data..Third: 10+1000+100000")
        XCTAssertEqual(calc(e, "=SUM(Third!B2:Data!A1)"), .error("#REF!"), "3D 3 sheet dao thu tu -> #REF! (lat 106)")
        XCTAssertEqual(calc(e, "=SUM(Data!A1:Other!A1)"), .number(101), "3D o don: 1+100")
        XCTAssertEqual(calc(e, "=SUM(A1:Other!B2)"), .number(1010), "trai khong ghi sheet = sheet cong thuc")
        XCTAssertEqual(calc(e, "=SUM(Data!A1:B2)"), .number(10), "chi trai ghi sheet (doi chung)")
        XCTAssertEqual(calc(e, "=SUM(A1:Data!B2)"), .number(10), "chi phai ghi sheet, cung sheet")
        XCTAssertEqual(calc(e, "=SUM('My Sheet'!A1:'My Sheet'!B2)"), .number(26), "ten sheet co khoang trang: 5+6+7+8")
        XCTAssertEqual(calc(e, "=SUM(Data!A:A:Data!B:B)"), .number(10), "cot nguyen co dinh ro sheet")
        XCTAssertEqual(calc(e, "=AVERAGE(Data!A1:Data!B2)"), .number(2.5), "AVERAGE tren vung ghi sheet")
        XCTAssertEqual(calc(e, "=COUNT(Data!A1:Other!B2)"), .number(8), "COUNT tren 3D: 4 o x 2 sheet")
        XCTAssertEqual(calc(e, "=SUM(Data!A:A:Other!A:A)"), .number(404), "3D cot nguyen: (1+3)+(100+300)")
        XCTAssertEqual(calc(e, "=COUNT(Data!A:A:Other!A:A)"), .number(4), "COUNT tren 3D cot nguyen")
    }

    func testQualifiedSheetRangeOpErrors() {
        let e = engine3Sheets()
        XCTAssertEqual(calc(e, "=SUM(Nope!A1:Nope!B2)"), .error("#REF!"), "sheet khong co")
        XCTAssertEqual(calc(e, "=SUM(Data!A1:Nope!B2)"), .error("#REF!"), "sheet phai khong co")
        XCTAssertEqual(calc(e, "=SUM(Nope!A1:Data!B2)"), .error("#REF!"), "sheet trai khong co")
        XCTAssertEqual(calc(e, "=SUM(Data!A1:Other!B2)"), .number(1010), "3D hop le (doi chung khong loi)")
    }

    func testQualifiedSheetRangeOpControls() {
        // Đối chứng đã đúng trước lát 122 (không hồi quy).
        let e = engine3Sheets()
        XCTAssertEqual(calc(e, "=SUM(A1:B2)"), .number(10), "vung thuong khong ghi sheet")
        XCTAssertEqual(calc(e, "=SUM(Data!A1:B2)"), .number(10), "chi trai ghi sheet")
        XCTAssertEqual(calc(e, "=SUM(INDEX(Data!A1:B2,1,1):INDEX(Other!A1:B2,1,1))"), .error("#VALUE!"), "INDEX hai sheet khac nhau van #VALUE! (lat 119)")
        XCTAssertEqual(calc(e, "=SUM(Data!A1:Other!B2)"), .number(1010), "3D moi khong lam hong vung thuong")
    }

    func testQualifiedSheetRangeOpDependencies() {
        // Cạnh phụ thuộc của `:` 3D (lát 122): công thức ở Data phụ thuộc
        // vào ô công thức ở Third (sheet sau) — tính lại phải thấy giá trị
        // mới, không đọc ô Third!A1 khi nó chưa tính (giá trị cũ = rỗng).
        let e = engine3Sheets()
        e.setFormula("=10000", sheet: "Third", at: "A1")
        XCTAssertEqual(calc(e, "=SUM(Data!A1:Third!B2)"), .number(101010), "3D thay tien de la cong thuc o sheet sau")
        // Đổi giá trị tiền đề rồi tính lại: tổng đổi theo.
        e.setFormula("=20000", sheet: "Third", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z99"), .number(111010), "tinh lai sau khi doi Third!A1")
        // Dạng `A1:Other!B2` (ô trái không ghi sheet) cũng có cạnh phụ thuộc.
        let e2 = engine3Sheets()
        e2.setFormula("=100", sheet: "Other", at: "A1")
        XCTAssertEqual(calc(e2, "=SUM(A1:Other!B2)"), .number(1010), "A1:Other!B2 thay tien de la cong thuc")
    }

    /// M7 lát 123: tên có công thức là `OFFSET(D1#,...)` — dùng được như
    /// tham chiếu tràn đã dịch (giới hạn đã biết từ lát 113/115: tên như
    /// vậy chỉ trả `.array` nên OFFSET/`:` trên tên vẫn #VALUE!).
    /// D1 = SEQUENCE(3) → 1,2,3; Off = OFFSET(D1#,1,0) = D2:D4 = 2,3,∅.
    private func spillOffsetNameExpr(_ dRows: Double = 1, _ dCols: Double = 0) -> FormulaExpr {
        .call("OFFSET", [.spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 1))),
                         .number(dRows), .number(dCols)])
    }

    func testOffsetSpillNamedFormula() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.defineNameExpression("Off", expr: spillOffsetNameExpr())
        XCTAssertEqual(calc(e, "=SUM(Off)"), .number(5), "ten OFFSET tran: 2+3 (doi chung)")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Off,1,0))"), .number(3), "dich tiep 1: D3:D5 = 3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Off,0,0,2,1))"), .number(5), "cao 2: D2:D3 = 2+3")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Off,0,1))"), .number(0), "dich sang cot E: rong")
        XCTAssertEqual(calc(e, "=SUM(Off:D5)"), .number(5), "ten lam dau mut ':' = D2:D5 = 2+3")
        XCTAssertEqual(calc(e, "=INDEX(Off,2)"), .number(3), "INDEX tren ten OFFSET tran")
        XCTAssertEqual(calc(e, "=SUM(INDEX(Off,1):INDEX(Off,2))"), .number(5), "INDEX ten : INDEX ten")
        XCTAssertEqual(calc(e, "=SUM(INDEX(Off,0))"), .number(5), "INDEX(ten,0) = ca vung dich")
        // Tên chuỗi tên: OffB = Off.
        let e2 = engine()
        e2.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e2.defineNameExpression("Off", expr: spillOffsetNameExpr())
        e2.defineNameExpression("OffB", expr: .name("Off"))
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(OffB,1,0))"), .number(3), "ten chuoi ten dich tiep")
        XCTAssertEqual(calc(e2, "=SUM(OffB:D5)"), .number(5), "ten chuoi ten lam dau mut ':'")
        // Tên có công thức là OFFSET lồng nhau qua tên: OffC = OFFSET(Off,1,0).
        let e3 = engine()
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e3.defineNameExpression("Off", expr: spillOffsetNameExpr())
        e3.defineNameExpression("OffC", expr: .call("OFFSET", [.name("Off"), .number(1), .number(0)]))
        XCTAssertEqual(calc(e3, "=SUM(OffC)"), .number(3), "ten OFFSET qua ten: D3:D5 = 3")
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(OffC,1,0))"), .number(0), "dich tiep: D4:D6 rong")
        // OFFSET lồng nhau trực tiếp qua tên: OFFSET(OFFSET(Off,1,0),1,0).
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(OFFSET(Off,1,0),1,0))"), .number(0), "OFFSET long qua ten: D4:D6 rong")
        // Neo qua INDIRECT / CHOOSE trong công thức tên.
        let e4 = engine()
        e4.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e4.defineNameExpression("OffI", expr: .call("OFFSET", [.call("INDIRECT", [.string("D1#")]), .number(1), .number(0)]))
        XCTAssertEqual(calc(e4, "=SUM(OFFSET(OffI,1,0))"), .number(3), "ten OFFSET(INDIRECT tran)")
        let e5 = engine()
        e5.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e5.defineNameExpression("OffCh", expr: .call("OFFSET", [.call("CHOOSE", [.number(1), .spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 1)))]), .number(1), .number(0)]))
        XCTAssertEqual(calc(e5, "=SUM(OFFSET(OffCh,1,0))"), .number(3), "ten OFFSET(CHOOSE tran)")
        // Tên có định rõ sheet: Data!Off.
        let e6 = engine()
        e6.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e6.defineNameExpression("OffQ", localSheet: "Data", expr: spillOffsetNameExpr())
        XCTAssertEqual(calc(e6, "=SUM(OFFSET(Data!OffQ,1,0))"), .number(3), "ten dinh ro sheet dich tiep")
        XCTAssertEqual(calc(e6, "=SUM(Data!OffQ:D5)"), .number(5), "ten dinh ro sheet lam dau mut ':'")
        // Tràn 2D: SEQUENCE(2,2) → 1,2;3,4; Off = D2:E3 = 3,4,∅,∅.
        let e7 = engine()
        e7.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        e7.defineNameExpression("Off", expr: spillOffsetNameExpr())
        XCTAssertEqual(calc(e7, "=SUM(Off)"), .number(7), "ten OFFSET tran 2D: 3+4")
        XCTAssertEqual(calc(e7, "=SUM(OFFSET(Off,0,1))"), .number(4), "dich sang cot E: 4")
    }

    func testOffsetSpillNamedFormulaErrors() {
        // Neo bị chặn → #SPILL! lan qua.
        let e = engine()
        e.setValue(.number(99), sheet: "Data", at: "D2")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.defineNameExpression("Off", expr: spillOffsetNameExpr())
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Off,1,0))"), .error("#SPILL!"), "neo bi chan")
        XCTAssertEqual(calc(e, "=SUM(Off:D5)"), .error("#SPILL!"), "neo bi chan qua ':'")
        // Neo không tràn → #VALUE! như chính toán tử `#`.
        let e2 = engine()
        e2.setFormula("=5", sheet: "Data", at: "D1")
        e2.defineNameExpression("Off", expr: spillOffsetNameExpr())
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(Off,1,0))"), .error("#VALUE!"), "neo khong tran")
        XCTAssertEqual(calc(e2, "=SUM(Off:D5)"), .error("#VALUE!"), "neo khong tran qua ':'")
        // Dịch khỏi bảng → #REF!.
        let e3 = engine()
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e3.defineNameExpression("Off", expr: spillOffsetNameExpr(-1, 0))
        XCTAssertEqual(calc(e3, "=SUM(OFFSET(Off,1,0))"), .error("#REF!"), "dich khoi bang")
        XCTAssertEqual(calc(e3, "=SUM(Off:D5)"), .error("#REF!"), "dich khoi bang qua ':'")
        // Cao/rộng 0 → #VALUE!.
        let e4 = engine()
        e4.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e4.defineNameExpression("Off", expr: .call("OFFSET", [.spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 1))), .number(1), .number(0), .number(0), .number(1)]))
        XCTAssertEqual(calc(e4, "=SUM(OFFSET(Off,1,0))"), .error("#VALUE!"), "cao 0")
        XCTAssertEqual(calc(e4, "=SUM(Off:D5)"), .error("#VALUE!"), "cao 0 qua ':'")
        // Vòng tên OFFSET qua nhau → #REF! (nameStack của eval).
        let e5 = engine()
        e5.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e5.defineNameExpression("OffA", expr: .call("OFFSET", [.name("OffB"), .number(1), .number(0)]))
        e5.defineNameExpression("OffB", expr: .call("OFFSET", [.name("OffA"), .number(1), .number(0)]))
        XCTAssertEqual(calc(e5, "=SUM(OFFSET(OffA,1,0))"), .error("#REF!"), "vong ten OFFSET")
        XCTAssertEqual(calc(e5, "=SUM(OffA:D5)"), .error("#REF!"), "vong ten OFFSET qua ':'")
    }

    func testOffsetSpillNamedFormulaDependencies() {
        // Cạnh phụ thuộc qua tên OFFSET-tràn: đổi công thức neo thì công
        // thức dùng tên phải tính lại, không đọc giá trị cũ.
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.defineNameExpression("Off", expr: spillOffsetNameExpr())
        XCTAssertEqual(calc(e, "=SUM(Off:D5)"), .number(5), "truoc khi doi neo: 2+3")
        e.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z99"), .number(50), "sau khi doi neo: 20+30")
        let e2 = engine()
        e2.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e2.defineNameExpression("Off", expr: spillOffsetNameExpr())
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(Off,1,0))"), .number(3), "truoc khi doi neo: 3")
        e2.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "D1")
        e2.recalculate()
        XCTAssertEqual(e2.value(sheet: "Data", at: "Z99"), .number(30), "sau khi doi neo: 30")
    }

    // MARK: M7 lát 124 — tràn làm đầu mút PHẢI của `:` (`D5:D1#`,
    // `A1:D1#`, `D5:Data!D1#`). Trước lát này parser gộp `D5:D1` thành
    // vùng rồi mới gắn `#` lên cả vùng (`.spill(.range(...))` → #VALUE!),
    // và nhánh 3D `S1:S3!A1` nhận nhầm `D5:Data!...` thành sheet "D5".
    // Excel: `#` gắn chặt hơn `:` nên `D5:D1#` = `D5:(D1#)` — hộp bao
    // hai đầu mút, như đầu trái đã làm từ lát 119.
    func testSpillRightEndpoint() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "E1")
        XCTAssertEqual(calc(e, "=SUM(D5:D1#)"), .number(6), "D1:D5 = 1+2+3")
        XCTAssertEqual(calc(e, "=SUM(A1:D1#)"), .number(16), "A1:D3: 1+2+1, 3+4+2, 3")
        XCTAssertEqual(calc(e, "=SUM(D1#:D1#)"), .number(6), "hai dau cung tran")
        XCTAssertEqual(calc(e, "=SUM(D1#:E1#)"), .number(66), "hai tran khac cot: 6+60")
        XCTAssertEqual(calc(e, "=SUM(Data!D5:Data!D1#)"), .number(6), "dinh ro sheet hai dau")
        XCTAssertEqual(calc(e, "=SUM(D5:Data!D1#)"), .number(6), "dau phai dinh ro sheet")
        XCTAssertEqual(calc(e, "=SUM(D1#:D5)"), .number(6), "tran lam dau trai (doi chung)")
        XCTAssertEqual(calc(e, "=SUM(D5:INDEX(D1#,2))"), .number(5), "INDEX dau phai (doi chung)")
        XCTAssertEqual(calc(e, "=SUM(D5:OFFSET(D1#,1,0))"), .number(5), "OFFSET dau phai (doi chung)")
        e.defineNameExpression("Sp", expr: .spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 1))))
        XCTAssertEqual(calc(e, "=SUM(D5:Sp)"), .number(6), "ten tran dau phai (doi chung)")
        XCTAssertEqual(calc(e, "=ROWS(D5:D1#)"), .number(5), "hang cua D1:D5")
        XCTAssertEqual(calc(e, "=COLUMNS(D5:D1#)"), .number(1), "cot cua D1:D5")
        // M7 lát 125: hai kỳ vọng đối chứng của lát 124 đổi 1 → 6 — vùng
        // thường nay đọc cả giá trị tràn của neo trong vùng (như Excel),
        // không còn chỉ đọc giá trị neo (giới hạn đã ghi ở lát 119).
        XCTAssertEqual(calc(e, "=SUM(D5:D1)"), .number(6), "vung thuong dao dau: doc ca tran 1+2+3 (lat 125)")
        XCTAssertEqual(calc(e, "=SUM(D1:D5)"), .number(6), "vung thuong xuoi tren tran: doc ca tran 1+2+3 (lat 125)")
        XCTAssertEqual(calc(e, "=SUM(A1:B2)"), .number(10), "vung thuong (doi chung)")
        // Tràn 2D: SEQUENCE(2,2) → 1,2;3,4.
        let e2 = engine()
        e2.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e2, "=SUM(F5:D1#)"), .number(10), "hop bao D1:F5 = 1+2+3+4")
        XCTAssertEqual(calc(e2, "=SUM(D1#:F5)"), .number(10), "tran trai + o phai xa")
        // 3D không hồi quy (lát 106/122).
        let e3 = engine3Sheets()
        XCTAssertEqual(calc(e3, "=SUM(Data!A1:Other!B2)"), .number(1010), "3D Data..Other")
        XCTAssertEqual(calc(e3, "=SUM(A1:Other!B2)"), .number(1010), "trai khong ghi sheet + 3D")
        XCTAssertEqual(calc(e3, "=SUM(Data!A1:Data!B2)"), .number(10), "cung sheet dinh ro")
    }

    func testSpillRightEndpointErrors() {
        // Neo không tràn → #VALUE! như chính toán tử `#`.
        let e = engine()
        e.setFormula("=5", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(D5:D1#)"), .error("#VALUE!"), "neo khong tran")
        XCTAssertEqual(calc(e, "=SUM(A1:D1#)"), .error("#VALUE!"), "neo khong tran, trai rong")
        // Neo không có công thức (ô trống) → #VALUE!.
        let e2 = engine()
        XCTAssertEqual(calc(e2, "=SUM(D5:D1#)"), .error("#VALUE!"), "neo rong")
        // Neo bị chặn → #SPILL! lan qua.
        let e3 = engine()
        e3.setValue(.number(99), sheet: "Data", at: "D2")
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e3, "=SUM(D5:D1#)"), .error("#SPILL!"), "neo bi chan")
        XCTAssertEqual(calc(e3, "=SUM(D5:Data!D1#)"), .error("#SPILL!"), "neo bi chan, dinh ro sheet")
        // Tên sheet không có → #REF! (đường thường).
        let e4 = engine3Sheets()
        XCTAssertEqual(calc(e4, "=SUM(D5:Nope!D1#)"), .error("#REF!"), "sheet phai khong co")
    }

    func testSpillRightEndpointDependencies() {
        // Cạnh phụ thuộc qua đầu phải tràn: đổi công thức neo thì công thức
        // dùng vùng phải tính lại, không đọc giá trị cũ.
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(D5:D1#)"), .number(6), "truoc khi doi neo: 1+2+3")
        e.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z99"), .number(60), "sau khi doi neo: 10+20+30")
    }

    // MARK: M7 lát 125 — vùng thường bao ô neo tràn đọc cả vùng tràn
    // (`SUM(D1:D5)` khi D1 tràn). Trước lát này `.ref` chỉ đọc giá trị đã
    // lưu vào lưới ô, mà ô tràn không lưu giá trị nên D2/D3 đọc ra rỗng:
    // SUM(D1:D5) = 1, INDEX(D1:D5,2) rỗng, `=D2` rỗng. Nay `flatten` /
    // `materialize` / `grid` / `scalar` phủ lưới tràn của neo nằm trong vùng
    // lên trên giá trị đã lưu (qua `spillOverlay`/`valueAt`, như `:` đã làm
    // từ lát 119 qua `spillGrid`).
    func testPlainRangeOverSpill() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(D1:D5)"), .number(6), "1+2+3, o rong bo qua")
        XCTAssertEqual(calc(e, "=SUM(D1:D3)"), .number(6), "dung pham vi tran")
        XCTAssertEqual(calc(e, "=SUM(A1:D3)"), .number(16), "tran trong vung lon hon")
        XCTAssertEqual(calc(e, "=SUM(Data!D1:D5)"), .number(6), "dinh ro sheet")
        XCTAssertEqual(calc(e, "=COUNT(D1:D5)"), .number(3), "3 o tran")
        XCTAssertEqual(calc(e, "=AVERAGE(D1:D5)"), .number(2), "(1+2+3)/3")
        XCTAssertEqual(calc(e, "=MIN(D1:D5)"), .number(1), "min tran")
        XCTAssertEqual(calc(e, "=MAX(D1:D5)"), .number(3), "max tran")
        XCTAssertEqual(calc(e, "=INDEX(D1:D5,2)"), .number(2), "INDEX tren vung thuong")
        XCTAssertEqual(calc(e, "=INDEX(D1:D5,3)"), .number(3), "INDEX phan tu cuoi tran")
        XCTAssertEqual(calc(e, "=D2"), .number(2), "doc truc tiep o tran")
        XCTAssertEqual(calc(e, "=D2+0"), .number(2), "o tran trong phep tinh")
        XCTAssertEqual(calc(e, "=@D2"), .number(2), "giao ngam tren o tran")
        XCTAssertEqual(calc(e, "=SUM((D1:D3)+10)"), .number(36), "tinh theo tung phan tu tren tran")
        XCTAssertEqual(calc(e, "=SUBTOTAL(109,D1:D5)"), .number(6), "SUBTOTAL tren tran")
        XCTAssertEqual(calc(e, "=SUMIF(D1:D5,\">1\")"), .number(5), "SUMIF tren tran: 2+3")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\",\",TRUE,D1:D5)"), .string("1,2,3"), "TEXTJOIN dung thu tu")
        // Tràn 2D: SEQUENCE(2,2) → 1,2;3,4.
        let e2 = engine()
        e2.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e2, "=SUM(D1:E2)"), .number(10), "tran 2D dung pham vi")
        XCTAssertEqual(calc(e2, "=SUM(D1:F5)"), .number(10), "tran 2D trong vung lon hon")
        XCTAssertEqual(calc(e2, "=INDEX(D1:E2,2,2)"), .number(4), "INDEX 2D tren tran")
        // Neo + ô thường trong cùng vùng.
        let e3 = engine()
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e3.setValue(.number(9), sheet: "Data", at: "D5")
        XCTAssertEqual(calc(e3, "=SUM(D1:D5)"), .number(15), "tran + o thuong: 6+9")
        XCTAssertEqual(calc(e3, "=TEXTJOIN(\",\",TRUE,D1:D5)"), .string("1,2,3,9"), "TEXTJOIN tran + o thuong")
        // Neo không tràn → vùng thường như cũ.
        let e4 = engine()
        e4.setFormula("=5", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e4, "=SUM(D1:D5)"), .number(5), "neo vo huong")
        XCTAssertEqual(calc(e4, "=D2"), .number(0), "o rong khong co tran: o cong thuc thuong tham chieu o trong hien 0 nhu Excel (#11 loi 3)")
        // Tràn từ tên =D1# qua vùng thường (lát 115 + 125).
        let e5 = engine()
        e5.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e5.defineNameExpression("Sp", expr: .spill(.cell(sheet: "Data", ref: CellReference(column: 4, row: 1))))
        XCTAssertEqual(calc(e5, "=SUM(Sp)"), .number(6), "ten tran truc tiep (doi chung)")
    }

    // M7 lát 125 (sửa treo): neo đọc ô trống kề tràn không được tính lại
    // tràn của chính nó vô hạn — `spillInProgress` chặn vòng vào lại.
    // Không có chặn này, SUM(A1:B2) dưới đây phình theo cấp số nhân
    // (mỗi spillCellValue đánh giá lại cả hai neo) và treo.
    func testSpillAnchorReadingEmptyNeighbourTerminates() {
        // Dung D/E: engine() dat san A1=1, B1=2, A2=3, B2=4 nen B1/B2
        // khong rong — E1/E2 moi rong that su.
        let e = engine()
        e.setFormula("=E1+1", sheet: "Data", at: "D1")
        e.setFormula("=E2+1", sheet: "Data", at: "D2")
        XCTAssertEqual(calc(e, "=SUM(D1:E2)"), .number(2), "D1=1, D2=1, E1/E2 rong = 0")
        XCTAssertEqual(calc(e, "=D1"), .number(1), "neo doc o trong rong")
    }

    func testPlainRangeOverSpillErrors() {
        // Neo bị chặn → #SPILL! lan qua vùng thường (ô neo giữ lỗi đó).
        let e = engine()
        e.setValue(.number(99), sheet: "Data", at: "D2")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(D1:D5)"), .error("#SPILL!"), "neo bi chan")
        XCTAssertEqual(calc(e, "=D2"), .number(99), "o chan giu gia tri cua no")
        // COUNT bỏ qua lỗi trong vùng tham chiếu (như Excel): #SPILL! ở D1
        // bị bỏ, chỉ đếm D2=99 → 1.
        XCTAssertEqual(calc(e, "=COUNT(D1:D5)"), .number(1), "COUNT bo loi, dem o chan")
        // Neo không có công thức (ô trống) → vùng thường = 0.
        let e2 = engine()
        XCTAssertEqual(calc(e2, "=SUM(D1:D5)"), .number(0), "vung toan o rong")
        XCTAssertEqual(calc(e2, "=AVERAGE(D1:D5)"), .error("#DIV/0!"), "AVERAGE vung rong")
        // Neo lỗi vô hướng → lỗi lan qua vùng thường như cũ.
        let e3 = engine()
        e3.setFormula("=1/0", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e3, "=SUM(D1:D5)"), .error("#DIV/0!"), "neo loi")
    }

    func testPlainRangeOverSpillDependencies() {
        // Cạnh phụ thuộc: neo nằm trong vùng → đổi công thức neo thì công
        // thức dùng vùng phải tính lại, không đọc giá trị cũ.
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(D1:D5)"), .number(6), "truoc khi doi neo: 1+2+3")
        e.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z99"), .number(60), "sau khi doi neo: 10+20+30")
        // Lát 126 đã đóng: neo ngoài vùng mà tràn tràn vào (SUM(D2:D5)
        // khi D1 tràn) nay đọc được giá trị tràn — xem
        // testPlainRangeStartingInsideSpill*. Giới hạn còn lại: `value()`
        // đọc trực tiếp ô tràn vẫn rỗng — cần chỉ mục tràn ở tầng engine.
        let e2 = engine()
        e2.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(e2.value(sheet: "Data", at: "D2"), .empty, "gioi han: value() truc tiep o tran")
    }

    // M7 lát 126: vùng thường bắt đầu GIỮA vùng tràn đọc được giá trị tràn —
    // neo nằm TRÊN-TRÁI vùng (ngoài vùng) mà tràn tràn vào vùng.
    // Trước lát này `spillOverlay` chỉ xét neo NẰM TRONG vùng nên
    // SUM(D2:D5) = 0 dù D1 tràn 1,2,3 xuống D2/D3; nay quét cửa sổ
    // A1..góc dưới-phải của vùng để tìm neo trên-trái.
    func testPlainRangeStartingInsideSpill() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(D2:D5)"), .number(5), "2+3, D4/D5 rong")
        XCTAssertEqual(calc(e, "=SUM(D2:D3)"), .number(5), "dung pham vi tran con lai")
        XCTAssertEqual(calc(e, "=SUM(D3:D5)"), .number(3), "chi D3")
        XCTAssertEqual(calc(e, "=SUM(D2:D2)"), .number(2), "mot o tran giua tran")
        XCTAssertEqual(calc(e, "=COUNT(D2:D5)"), .number(2), "2 o tran")
        XCTAssertEqual(calc(e, "=AVERAGE(D2:D5)"), .number(2.5), "(2+3)/2")
        XCTAssertEqual(calc(e, "=MIN(D2:D5)"), .number(2), "min tran con lai")
        XCTAssertEqual(calc(e, "=MAX(D2:D5)"), .number(3), "max tran con lai")
        XCTAssertEqual(calc(e, "=INDEX(D2:D5,1)"), .number(2), "INDEX phan tu dau vung")
        XCTAssertEqual(calc(e, "=INDEX(D2:D5,2)"), .number(3), "INDEX phan tu thu hai")
        XCTAssertEqual(calc(e, "=D3"), .number(3), "doc truc tiep o tran (doi chung lat 125)")
        XCTAssertEqual(calc(e, "=SUM(Data!D2:D5)"), .number(5), "dinh ro sheet")
        // Tràn 2D: SEQUENCE(2,2) → 1,2;3,4 — vùng bắt đầu giữa tràn.
        let e2 = engine()
        e2.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e2, "=SUM(E1:F2)"), .number(6), "2+4: cot E cua tran 2D")
        XCTAssertEqual(calc(e2, "=SUM(D2:E2)"), .number(7), "3+4: hang 2 cua tran 2D")
        XCTAssertEqual(calc(e2, "=SUM(E2:F2)"), .number(4), "mot o tran 2D")
        // Neo + ô thường: vùng bắt đầu giữa tràn, kéo dài qua ô thường.
        let e3 = engine()
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e3.setValue(.number(9), sheet: "Data", at: "D5")
        XCTAssertEqual(calc(e3, "=SUM(D2:D5)"), .number(14), "tran con lai + o thuong: 2+3+9")
        XCTAssertEqual(calc(e3, "=TEXTJOIN(\",\",TRUE,D2:D5)"), .string("2,3,9"), "TEXTJOIN tran con lai + o thuong")
        // Vùng không chạm tràn → 0 như cũ.
        let e4 = engine()
        e4.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e4, "=SUM(D4:D6)"), .number(0), "vung duoi tran")
        XCTAssertEqual(calc(e4, "=SUM(F1:F3)"), .number(0), "vung ben phai tran")
        // Neo không tràn (vô hướng) → vùng đọc giá trị thường.
        let e5 = engine()
        e5.setFormula("=5", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e5, "=SUM(D2:D5)"), .number(0), "neo vo huong, D2:D5 rong")
    }

    func testPlainRangeStartingInsideSpillErrors() {
        // Neo bị chặn → lỗi #SPILL! ở D1 (ngoài vùng), D2 giữ giá trị chặn
        // nên SUM(D2:D5) = 99, không lan lỗi qua vùng như khi neo trong vùng.
        let e = engine()
        e.setValue(.number(99), sheet: "Data", at: "D2")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(D2:D5)"), .number(99), "neo bi chan: loi o ngoai vung")
        XCTAssertEqual(calc(e, "=COUNT(D2:D5)"), .number(1), "COUNT dem o chan")
        // Neo lỗi vô hướng → lỗi ở D1 ngoài vùng, SUM(D2:D5) = 0.
        let e2 = engine()
        e2.setFormula("=1/0", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e2, "=SUM(D2:D5)"), .number(0), "neo loi ngoai vung")
        // Tràn 1x1 không lan sang ô kề.
        let e3 = engine()
        e3.setFormula("=SEQUENCE(1)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e3, "=SUM(D2:D5)"), .number(0), "tran 1x1 khong lan")
    }

    func testPlainRangeStartingInsideSpillDependencies() {
        // Cạnh phụ thuộc: neo nằm ngoài vùng nhưng tràn tràn vào vùng →
        // đổi công thức neo thì công thức dùng vùng phải tính lại.
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(D2:D5)"), .number(5), "truoc khi doi neo: 2+3")
        e.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z99"), .number(50), "sau khi doi neo: 20+30")
        // OFFSET thường trả tham chiếu đã dịch nên cũng rơi vào trường hợp
        // này: OFFSET(D1:D5,1,0) = D2:D6, neo D1 nằm ngoài vùng đã dịch.
        let e2 = engine()
        e2.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e2, "=SUM(OFFSET(D1:D5,1,0))"), .number(5), "OFFSET dich: D2:D6 doc tran")
        e2.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "D1")
        e2.recalculate()
        XCTAssertEqual(e2.value(sheet: "Data", at: "Z99"), .number(50), "OFFSET dich sau khi doi neo: 20+30")
        // M7 lát 127: `value()` đọc trực tiếp ô tràn qua chỉ mục tràn —
        // SEQUENCE(3,1,10,10) → D2 = 20.
        XCTAssertEqual(e2.value(sheet: "Data", at: "D2"), .number(20), "lat 127: value() doc o tran")
    }

    // MARK: M7 lát 127 — value() đọc trực tiếp ô tràn (chỉ mục tràn ở tầng engine)

    func testEngineValueReadsSpillCells() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D1"), .number(1), "neo giu gia tri dau tran")
        XCTAssertEqual(e.value(sheet: "Data", at: "D2"), .number(2), "o tran thu hai")
        XCTAssertEqual(e.value(sheet: "Data", at: "D3"), .number(3), "o tran thu ba")
        XCTAssertEqual(e.value(sheet: "Data", at: "D4"), .empty, "ngoai vung tran")
        // Tràn 2D: SEQUENCE(2,2) → 1,2;3,4.
        let e2 = engine()
        e2.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        e2.recalculate()
        XCTAssertEqual(e2.value(sheet: "Data", at: "D1"), .number(1))
        XCTAssertEqual(e2.value(sheet: "Data", at: "E1"), .number(2))
        XCTAssertEqual(e2.value(sheet: "Data", at: "D2"), .number(3))
        XCTAssertEqual(e2.value(sheet: "Data", at: "E2"), .number(4))
        XCTAssertEqual(e2.value(sheet: "Data", at: "F2"), .empty, "ngoai vung tran 2D")
        // Tràn nối tiếp: F1 =D1# tràn 1,2,3 (cột F trống — engine() đã
        // điền B2 = 4 nên neo ở B1 sẽ bị chặn, xem testEngineValueSpillErrors).
        let e3 = engine()
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e3.setFormula("=D1#", sheet: "Data", at: "F1")
        e3.recalculate()
        XCTAssertEqual(e3.value(sheet: "Data", at: "F1"), .number(1), "neo noi tiep")
        XCTAssertEqual(e3.value(sheet: "Data", at: "F2"), .number(2), "tran noi tiep")
        XCTAssertEqual(e3.value(sheet: "Data", at: "F3"), .number(3), "tran noi tiep")
        // Công thức thường đọc ô tràn vẫn đúng như cũ (đối chứng lát 125).
        let e4 = engine()
        e4.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e4, "=D2"), .number(2), "cong thuc doc o tran")
        XCTAssertEqual(e4.value(sheet: "Data", at: "D2"), .number(2), "value() cung doc duoc o tran")
    }

    func testEngineValueSpillErrors() {
        // Neo bị chặn: D2 giữ 99, D3 rỗng; neo báo #SPILL!.
        let e = engine()
        e.setValue(.number(99), sheet: "Data", at: "D2")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D1"), .error("#SPILL!"), "neo bi chan")
        XCTAssertEqual(e.value(sheet: "Data", at: "D2"), .number(99), "o chan giu gia tri")
        XCTAssertEqual(e.value(sheet: "Data", at: "D3"), .empty, "tran bi chan khong lan")
        // Ô công thức trong vùng tràn cũng chặn.
        let e2 = engine()
        e2.setFormula("=99", sheet: "Data", at: "D2")
        e2.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e2.recalculate()
        XCTAssertEqual(e2.value(sheet: "Data", at: "D1"), .error("#SPILL!"), "o cong thuc chan")
        XCTAssertEqual(e2.value(sheet: "Data", at: "D2"), .number(99), "o chan van tinh binh thuong")
        XCTAssertEqual(e2.value(sheet: "Data", at: "D3"), .empty, "tran bi chan khong lan")
        // Neo lỗi vô hướng → không có tràn, ô kề rỗng.
        let e3 = engine()
        e3.setFormula("=1/0", sheet: "Data", at: "D1")
        e3.recalculate()
        XCTAssertEqual(e3.value(sheet: "Data", at: "D1"), .error("#DIV/0!"), "neo loi")
        XCTAssertEqual(e3.value(sheet: "Data", at: "D2"), .empty, "neo loi khong tran")
        // Tràn 1x1 không lan.
        let e4 = engine()
        e4.setFormula("=SEQUENCE(1)", sheet: "Data", at: "D1")
        e4.recalculate()
        XCTAssertEqual(e4.value(sheet: "Data", at: "D1"), .number(1))
        XCTAssertEqual(e4.value(sheet: "Data", at: "D2"), .empty, "tran 1x1 khong lan")
    }

    func testEngineValueSpillDependencies() {
        // Đổi công thức neo → chỉ mục tràn xây lại theo lần tính mới.
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D2"), .number(2), "truoc khi doi neo")
        e.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D2"), .number(20), "sau khi doi neo: 20")
        XCTAssertEqual(e.value(sheet: "Data", at: "D3"), .number(30), "sau khi doi neo: 30")
        // Đổi độ dài tràn: SEQUENCE(5) mở rộng, SEQUENCE(2) thu lại.
        e.setFormula("=SEQUENCE(5)", sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D5"), .number(5), "tran dai ra")
        e.setFormula("=SEQUENCE(2)", sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D3"), .empty, "tran thu lai: D3 rong tro lai")
        XCTAssertEqual(e.value(sheet: "Data", at: "D2"), .number(2), "tran thu lai: D2 con")
        // Sửa neo mà chưa tính lại → chỉ mục cũ đã xóa (như ô công thức
        // trả .empty sau mutate cho tới lần tính lại).
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(e.value(sheet: "Data", at: "D2"), .empty, "chua tinh lai: chi muc da xoa")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D2"), .number(2), "tinh lai: tran tro lai")
        // Xóa neo (đặt hằng) → không còn tràn sau lần tính lại.
        e.setValue(.number(7), sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D1"), .number(7), "neo thanh hang")
        XCTAssertEqual(e.value(sheet: "Data", at: "D2"), .empty, "khong con tran")
    }

    // MARK: M7 lát 128 — spillCells(sheet:) cho cầu nối readRows

    func testSpillCellsListsOnlySpilledEmptyCells() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.recalculate()
        let got = e.spillCells(sheet: "Data")
        XCTAssertEqual(got, [CellReference("D2"): .number(2), CellReference("D3"): .number(3)],
                       "chi o tran (khong neo, khong o co san)")
        // Tràn 2D: SEQUENCE(2,2) tại F1 → E1 không nằm trong tràn; F2/G1/G2 mới là ô tràn.
        let e2 = engine()
        e2.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "F1")
        e2.recalculate()
        XCTAssertEqual(e2.spillCells(sheet: "Data"),
                       [CellReference("G1"): .number(2), CellReference("F2"): .number(3),
                        CellReference("G2"): .number(4)])
        // Neo bị chặn / neo lỗi / tràn 1x1 → không có mục nào.
        let e3 = engine()
        e3.setValue(.number(99), sheet: "Data", at: "D2")
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e3.recalculate()
        XCTAssertTrue(e3.spillCells(sheet: "Data").isEmpty, "tran bi chan: khong co o tran")
        let e4 = engine()
        e4.setFormula("=SEQUENCE(1)", sheet: "Data", at: "D1")
        e4.recalculate()
        XCTAssertTrue(e4.spillCells(sheet: "Data").isEmpty, "tran 1x1 khong lan")
        // Sheet lạ → rỗng; sheet khác không lẫn vào.
        XCTAssertTrue(e.spillCells(sheet: "Khong co").isEmpty)
        e.addSheet("Khac")
        e.setFormula("=SEQUENCE(2)", sheet: "Khac", at: "A1")
        e.recalculate()
        XCTAssertEqual(e.spillCells(sheet: "Khac"), [CellReference("A2"): .number(2)])
        XCTAssertEqual(e.spillCells(sheet: "Data").count, 2,
                       "tran sheet Data khong doi khi them sheet khac")
    }

    // MARK: M7 lát 129 — hàm tạo hình mảng nhận tràn `#` làm đầu vào
    // (TAKE / DROP / TOCOL / TOROW / CHOOSEROWS / CHOOSECOLS / HSTACK /
    // VSTACK / WRAPROWS / WRAPCOLS). Các lát 24–26 chỉ kiểm các hàm này
    // trên vùng thường và hằng mảng; Excel 365 cho tràn `#` vào như một
    // mảng bình thường. D1 = SEQUENCE(3) → 1,2,3; E1 = SEQUENCE(3,1,10,10).

    func testShapingFunctionsOnSpill() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "E1")
        XCTAssertEqual(calc(e, "=SUM(TAKE(D1#,2))"), .number(3), "TAKE dau 2: 1+2")
        XCTAssertEqual(calc(e, "=SUM(TAKE(D1#,-1))"), .number(3), "TAKE cuoi 1: 3")
        XCTAssertEqual(calc(e, "=SUM(TAKE(D1#,2,1))"), .number(3), "TAKE 2 hang 1 cot")
        XCTAssertEqual(calc(e, "=SUM(DROP(D1#,1))"), .number(5), "DROP dau 1: 2+3")
        XCTAssertEqual(calc(e, "=SUM(DROP(D1#,-1))"), .number(3), "DROP cuoi 1: 1+2")
        XCTAssertEqual(calc(e, "=SUM(TOCOL(D1#))"), .number(6), "TOCOL tran doc")
        XCTAssertEqual(calc(e, "=SUM(TOROW(D1#))"), .number(6), "TOROW tran doc")
        XCTAssertEqual(calc(e, "=SUM(CHOOSEROWS(D1#,2))"), .number(2), "CHOOSEROWS hang 2")
        XCTAssertEqual(calc(e, "=SUM(CHOOSEROWS(D1#,1,3))"), .number(4), "CHOOSEROWS hang 1+3")
        XCTAssertEqual(calc(e, "=SUM(CHOOSEROWS(D1#,-1))"), .number(3), "CHOOSEROWS hang cuoi")
        XCTAssertEqual(calc(e, "=SUM(CHOOSECOLS(E1#,1))"), .number(60), "CHOOSECOLS cot 1 cua tran doc")
        XCTAssertEqual(calc(e, "=SUM(HSTACK(D1#,E1#))"), .number(66), "HSTACK hai tran doc")
        XCTAssertEqual(calc(e, "=SUM(VSTACK(D1#,E1#))"), .number(66), "VSTACK hai tran doc")
        // WRAPROWS/WRAPCOLS đệm #N/A theo mặc định (như Excel) nên SUM lan
        // #N/A; đệm 0 tường minh thì cộng được.
        XCTAssertEqual(calc(e, "=SUM(WRAPROWS(D1#,2))"), .error("#N/A"), "WRAPROWS dem #N/A mac dinh")
        XCTAssertEqual(calc(e, "=SUM(WRAPCOLS(D1#,2))"), .error("#N/A"), "WRAPCOLS dem #N/A mac dinh")
        XCTAssertEqual(calc(e, "=SUM(WRAPROWS(D1#,2,0))"), .number(6), "WRAPROWS dem 0: 1+2+3")
        XCTAssertEqual(calc(e, "=SUM(WRAPCOLS(D1#,2,0))"), .number(6), "WRAPCOLS dem 0: 1+2+3")
        // Tràn 2D: SEQUENCE(2,2) → 1,2;3,4.
        let e2 = engine()
        e2.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e2, "=SUM(TAKE(D1#,1))"), .number(3), "TAKE hang dau tran 2D: 1+2")
        XCTAssertEqual(calc(e2, "=SUM(DROP(D1#,1,1))"), .number(4), "DROP 1 hang 1 cot tran 2D: 4")
        XCTAssertEqual(calc(e2, "=SUM(DROP(D1#,0,1))"), .error("#CALC!"), "DROP 0 tuong minh tren tran (doi chung lat 24)")
        XCTAssertEqual(calc(e2, "=SUM(TOCOL(D1#))"), .number(10), "TOCOL tran 2D")
        XCTAssertEqual(calc(e2, "=SUM(TOROW(D1#))"), .number(10), "TOROW tran 2D")
        XCTAssertEqual(calc(e2, "=SUM(CHOOSEROWS(D1#,2))"), .number(7), "CHOOSEROWS hang 2 tran 2D: 3+4")
        XCTAssertEqual(calc(e2, "=SUM(CHOOSECOLS(D1#,2))"), .number(6), "CHOOSECOLS cot 2 tran 2D: 2+4")
        XCTAssertEqual(calc(e2, "=SUM(TAKE(D1#,0))"), .error("#CALC!"), "TAKE 0 tren tran")
        // Tràn nối tiếp: F1 =D1# rồi tạo hình trên F1#.
        let e3 = engine()
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e3.setFormula("=D1#", sheet: "Data", at: "F1")
        XCTAssertEqual(calc(e3, "=SUM(TAKE(F1#,2))"), .number(3), "TAKE tren tran noi tiep")
        XCTAssertEqual(calc(e3, "=SUM(DROP(F1#,2))"), .number(3), "DROP tren tran noi tiep")
    }

    func testShapingFunctionsOnSpillShapesViaCSE() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "E1")
        XCTAssertEqual(cse(e, "=TAKE(D1#,2)", "G1:G2"), [.number(1), .number(2)],
                       "TAKE tran ra 2 hang")
        XCTAssertEqual(cse(e, "=DROP(D1#,1)", "G1:G2"), [.number(2), .number(3)],
                       "DROP tran ra 2 hang")
        XCTAssertEqual(cse(e, "=HSTACK(D1#,E1#)", "G1:H3"),
                       [.number(1), .number(10), .number(2), .number(20),
                        .number(3), .number(30)], "HSTACK hai tran doc")
        XCTAssertEqual(cse(e, "=VSTACK(D1#,E1#)", "G1:G6"),
                       [.number(1), .number(2), .number(3),
                        .number(10), .number(20), .number(30)], "VSTACK hai tran doc")
        XCTAssertEqual(cse(e, "=TOROW(D1#)", "G1:I1"),
                       [.number(1), .number(2), .number(3)], "TOROW tran doc ra 1 hang")
        XCTAssertEqual(cse(e, "=WRAPROWS(D1#,2)", "G1:H2"),
                       [.number(1), .number(2), .number(3), .error("#N/A")],
                       "WRAPROWS tran doc 2 cot, o dem #N/A mac dinh")
        // Tràn 2D qua TOCOL rồi TOROW (mặc định quét theo hàng).
        let e2 = engine()
        e2.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        XCTAssertEqual(cse(e2, "=TOCOL(D1#)", "G1:G4"),
                       [.number(1), .number(2), .number(3), .number(4)],
                       "TOCOL tran 2D quet theo hang (mac dinh)")
        XCTAssertEqual(cse(e2, "=TOCOL(D1#,0,TRUE)", "G1:G4"),
                       [.number(1), .number(3), .number(2), .number(4)],
                       "TOCOL tran 2D quet theo cot")
        XCTAssertEqual(cse(e2, "=TOROW(D1#)", "G1:J1"),
                       [.number(1), .number(2), .number(3), .number(4)],
                       "TOROW tran 2D theo hang")
    }

    func testShapingFunctionsOnSpillErrors() {
        // Neo bị chặn → #SPILL! lan qua hàm tạo hình.
        let e = engine()
        e.setValue(.number(99), sheet: "Data", at: "D2")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(TAKE(D1#,2))"), .error("#SPILL!"), "neo bi chan qua TAKE")
        XCTAssertEqual(calc(e, "=SUM(DROP(D1#,1))"), .error("#SPILL!"), "neo bi chan qua DROP")
        XCTAssertEqual(calc(e, "=SUM(TOCOL(D1#))"), .error("#SPILL!"), "neo bi chan qua TOCOL")
        XCTAssertEqual(calc(e, "=SUM(HSTACK(D1#,E1#))"), .error("#SPILL!"), "neo bi chan qua HSTACK")
        // Neo không tràn → #VALUE! như chính toán tử `#`.
        let e2 = engine()
        e2.setFormula("=5", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e2, "=SUM(TAKE(D1#,2))"), .error("#VALUE!"), "neo khong tran qua TAKE")
        XCTAssertEqual(calc(e2, "=SUM(VSTACK(D1#,E1#))"), .error("#VALUE!"), "neo khong tran qua VSTACK")
        // Neo trống → #VALUE!.
        let e3 = engine()
        XCTAssertEqual(calc(e3, "=SUM(TAKE(D1#,2))"), .error("#VALUE!"), "neo rong qua TAKE")
        // Lỗi trong lưới tràn đi qua nguyên vẹn: neo =IF(SEQUENCE(3)>1,1/0,1)
        // tràn {1;#DIV/0!;#DIV/0!} (D2/D3 trống nên không bị chặn).
        let e4 = engine()
        e4.setFormula("=IF(SEQUENCE(3)>1,1/0,1)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e4, "=SUM(TAKE(D1#,2))"), .error("#DIV/0!"), "loi trong tran lan qua TAKE")
        XCTAssertEqual(calc(e4, "=SUM(DROP(D1#,1))"), .error("#DIV/0!"), "loi trong tran lan qua DROP")
    }

    func testShapingFunctionsOnSpillDependencies() {
        // Đổi công thức neo → hàm tạo hình trên tràn phải tính lại.
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(TAKE(D1#,2))"), .number(3), "truoc khi doi neo: 1+2")
        e.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z99"), .number(30), "sau khi doi neo: 10+20")
        // Tràn định rõ sheet khác: công thức ở sheet Other dùng Data!D1#.
        let e2 = engine()
        e2.addSheet("Other")
        e2.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e2.setFormula("=SUM(TAKE(Data!D1#,2))", sheet: "Other", at: "A1")
        e2.recalculate()
        XCTAssertEqual(e2.value(sheet: "Other", at: "A1"), .number(3), "TAKE tren tran dinh ro sheet")
        e2.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "D1")
        e2.recalculate()
        XCTAssertEqual(e2.value(sheet: "Other", at: "A1"), .number(30), "doi neo sheet khac: 10+20")
    }

    // MARK: M7 lát 130 — SORT / FILTER / UNIQUE / SORTBY / XLOOKUP / XMATCH trên tràn "#"

    func testSortFilterUniqueSortByOnSpill() {
        let e = engine()
        e.setFormula("=SEQUENCE(3,1,3,-1)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(SORT(D1#))"), .number(6), "SORT tran 3,2,1: tong 6")
        XCTAssertEqual(calc(e, "=SUM(SORT(D1#,1,-1))"), .number(6), "SORT giam dan: tong 6")
        XCTAssertEqual(calc(e, "=SUM(SORT(D1#,1,1))"), .number(6), "SORT tang dan: tong 6")
        // FILTER: bao_gồm từ chính tràn (D1#>1) và từ tràn logic khác (E1#).
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(FILTER(D1#,D1#>1))"), .number(5), "FILTER tran >1: 2+3")
        XCTAssertEqual(calc(e, "=SUM(FILTER(D1#,D1#>9))"), .error("#CALC!"), "FILTER tran khong con hang")
        XCTAssertEqual(calc(e, "=FILTER(D1#,D1#>9,\"none\")"), .string("none"), "FILTER tran if_empty")
        e.setFormula("=SEQUENCE(3)>1", sheet: "Data", at: "E1")
        XCTAssertEqual(calc(e, "=SUM(FILTER(D1#,E1#))"), .number(5), "FILTER tran, bao_gom la tran logic")
        // UNIQUE: D1 = IF(SEQUENCE(3)>1,2,1) → {1;2;2}.
        let e2 = engine()
        e2.setFormula("=IF(SEQUENCE(3)>1,2,1)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e2, "=SUM(UNIQUE(D1#))"), .number(3), "UNIQUE tran {1;2;2}: 1+2")
        XCTAssertEqual(calc(e2, "=SUM(UNIQUE(D1#,FALSE,TRUE))"), .number(1), "UNIQUE chi-mot-lan tran: 1")
        XCTAssertEqual(calc(e2, "=SUM(UNIQUE(D1#,FALSE,FALSE))"), .number(3), "UNIQUE mac dinh tran")
        // SORTBY: khóa là tràn E1#.
        let e3 = engine()
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e3.setFormula("=SEQUENCE(3,1,3,-1)", sheet: "Data", at: "E1")
        XCTAssertEqual(calc(e3, "=SUM(SORTBY(D1#,E1#,1))"), .number(6), "SORTBY tran theo khoa tang: tong 6")
        XCTAssertEqual(calc(e3, "=SUM(SORTBY(D1#,E1#,-1))"), .number(6), "SORTBY tran theo khoa giam: tong 6")
        // XLOOKUP / XMATCH: bảng tra và bảng đích đều là tràn.
        let e4 = engine()
        e4.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e4.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "E1")
        XCTAssertEqual(calc(e4, "=XLOOKUP(2,D1#,E1#)"), .number(20), "XLOOKUP tren tran: 2 → 20")
        XCTAssertEqual(calc(e4, "=XMATCH(2,D1#)"), .number(2), "XMATCH tren tran: 2 o vi tri 2")
        XCTAssertEqual(calc(e4, "=XLOOKUP(9,D1#,E1#,\"none\")"), .string("none"), "XLOOKUP tran khong thay + if_not_found")
        XCTAssertEqual(calc(e4, "=XMATCH(9,D1#)"), .error("#N/A"), "XMATCH tran khong thay")
        // XLOOKUP trả cả hàng khi return_array là tràn 2D (lát 110, nay trên tràn).
        let e5 = engine()
        e5.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e5.setFormula("=SEQUENCE(3,2,10,10)", sheet: "Data", at: "E1")
        XCTAssertEqual(calc(e5, "=XLOOKUP(2,D1#,E1#)"), .number(30), "XLOOKUP tran 2D: goc tren-trai hang 2 = 30")
        // Tràn 2D qua SORT: SEQUENCE(2,2) → 1,2;3,4; sắp theo cột 2 giảm.
        let e6 = engine()
        e6.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e6, "=SUM(SORT(D1#,2,-1))"), .number(10), "SORT tran 2D theo cot 2 giam: tong 10")
        XCTAssertEqual(calc(e6, "=SUM(UNIQUE(D1#))"), .number(10), "UNIQUE tran 2D khong trung: tong 10")
    }

    func testSortFilterUniqueSortByOnSpillShapesViaCSE() {
        let e = engine()
        e.setFormula("=SEQUENCE(3,1,3,-1)", sheet: "Data", at: "D1")
        XCTAssertEqual(cse(e, "=SORT(D1#)", "G1:G3"), [.number(1), .number(2), .number(3)],
                       "SORT tran ra 1,2,3")
        XCTAssertEqual(cse(e, "=SORT(D1#,1,-1)", "G1:G3"), [.number(3), .number(2), .number(1)],
                       "SORT tran giam dan ra 3,2,1")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(cse(e, "=FILTER(D1#,D1#>1)", "G1:G2"), [.number(2), .number(3)],
                       "FILTER tran >1 ra 2,3")
        let e2 = engine()
        e2.setFormula("=IF(SEQUENCE(3)>1,2,1)", sheet: "Data", at: "D1")
        XCTAssertEqual(cse(e2, "=UNIQUE(D1#)", "G1:G2"), [.number(1), .number(2)],
                       "UNIQUE tran {1;2;2} ra 1,2")
        let e3 = engine()
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e3.setFormula("=SEQUENCE(3,1,3,-1)", sheet: "Data", at: "E1")
        XCTAssertEqual(cse(e3, "=SORTBY(D1#,E1#,1)", "G1:G3"), [.number(3), .number(2), .number(1)],
                       "SORTBY tran theo khoa 3,2,1 tang ra 3,2,1")
        XCTAssertEqual(cse(e3, "=SORTBY(D1#,E1#,-1)", "G1:G3"), [.number(1), .number(2), .number(3)],
                       "SORTBY tran theo khoa giam ra 1,2,3")
        let e4 = engine()
        e4.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e4.setFormula("=SEQUENCE(3,2,10,10)", sheet: "Data", at: "E1")
        XCTAssertEqual(cse(e4, "=XLOOKUP(2,D1#,E1#)", "G1:H1"), [.number(30), .number(40)],
                       "XLOOKUP tran 2D tra hang 2: 30,40")
        let e5 = engine()
        e5.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "D1")
        XCTAssertEqual(cse(e5, "=SORT(D1#,2,-1)", "G1:H2"),
                       [.number(3), .number(4), .number(1), .number(2)],
                       "SORT tran 2D theo cot 2 giam: hang (3,4) truoc (1,2)")
    }

    func testSortFilterUniqueSortByOnSpillErrors() {
        // Neo bị chặn → #SPILL! lan qua cả 6 hàm.
        let e = engine()
        e.setValue(.number(99), sheet: "Data", at: "D2")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "E1")
        XCTAssertEqual(calc(e, "=SUM(SORT(D1#))"), .error("#SPILL!"), "neo bi chan qua SORT")
        XCTAssertEqual(calc(e, "=SUM(FILTER(D1#,D1#>1))"), .error("#SPILL!"), "neo bi chan qua FILTER")
        XCTAssertEqual(calc(e, "=SUM(UNIQUE(D1#))"), .error("#SPILL!"), "neo bi chan qua UNIQUE")
        XCTAssertEqual(calc(e, "=SUM(SORTBY(D1#,E1#))"), .error("#SPILL!"), "neo bi chan qua SORTBY")
        XCTAssertEqual(calc(e, "=XLOOKUP(2,D1#,E1#)"), .error("#SPILL!"), "neo bi chan qua XLOOKUP")
        XCTAssertEqual(calc(e, "=XMATCH(2,D1#)"), .error("#SPILL!"), "neo bi chan qua XMATCH")
        // Neo không tràn → #VALUE! như chính toán tử `#`.
        let e2 = engine()
        e2.setFormula("=5", sheet: "Data", at: "D1")
        e2.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "E1")
        XCTAssertEqual(calc(e2, "=SUM(SORT(D1#))"), .error("#VALUE!"), "neo khong tran qua SORT")
        XCTAssertEqual(calc(e2, "=SUM(FILTER(D1#,D1#>1))"), .error("#VALUE!"), "neo khong tran qua FILTER")
        XCTAssertEqual(calc(e2, "=SUM(UNIQUE(D1#))"), .error("#VALUE!"), "neo khong tran qua UNIQUE")
        XCTAssertEqual(calc(e2, "=XLOOKUP(2,D1#,E1#)"), .error("#VALUE!"), "neo khong tran qua XLOOKUP")
        XCTAssertEqual(calc(e2, "=XMATCH(2,D1#)"), .error("#VALUE!"), "neo khong tran qua XMATCH")
        // Neo trống → #VALUE!.
        let e3 = engine()
        XCTAssertEqual(calc(e3, "=SUM(SORT(D1#))"), .error("#VALUE!"), "neo rong qua SORT")
        // Lỗi trong lưới tràn lan nguyên vẹn: neo =IF(SEQUENCE(3)>1,1/0,1)
        // tràn {1;#DIV/0!;#DIV/0!}.
        let e4 = engine()
        e4.setFormula("=IF(SEQUENCE(3)>1,1/0,1)", sheet: "Data", at: "D1")
        e4.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "E1")
        XCTAssertEqual(calc(e4, "=SUM(SORT(D1#))"), .error("#DIV/0!"), "loi trong tran lan qua SORT")
        XCTAssertEqual(calc(e4, "=SUM(FILTER(D1#,D1#>1))"), .error("#DIV/0!"), "loi trong tran lan qua FILTER")
        XCTAssertEqual(calc(e4, "=SUM(UNIQUE(D1#))"), .error("#DIV/0!"), "loi trong tran lan qua UNIQUE")
        XCTAssertEqual(calc(e4, "=XLOOKUP(1,D1#,E1#)"), .number(10), "XLOOKUP thay 1 truoc loi trong tran")
        XCTAssertEqual(calc(e4, "=XMATCH(1,D1#)"), .number(1), "XMATCH thay 1 truoc loi trong tran")
        XCTAssertEqual(calc(e4, "=XMATCH(2,D1#)"), .error("#N/A"), "XMATCH khong thay trong tran co loi")
        // Tràn đích/khóa/bao_gồm bị chặn cũng lan #SPILL! (không chỉ tràn đầu vào).
        let e5 = engine()
        e5.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e5.setValue(.number(99), sheet: "Data", at: "E2")
        e5.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "E1")
        XCTAssertEqual(calc(e5, "=XLOOKUP(2,D1#,E1#)"), .error("#SPILL!"), "bang dich bi chan qua XLOOKUP")
        XCTAssertEqual(calc(e5, "=SUM(SORTBY(D1#,E1#))"), .error("#SPILL!"), "khoa bi chan qua SORTBY")
        let e6 = engine()
        e6.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e6.setValue(.number(99), sheet: "Data", at: "E2")
        e6.setFormula("=SEQUENCE(3)>1", sheet: "Data", at: "E1")
        XCTAssertEqual(calc(e6, "=SUM(FILTER(D1#,E1#))"), .error("#SPILL!"), "bao_gom bi chan qua FILTER")
    }

    func testSortFilterUniqueSortByOnSpillDependencies() {
        // Đổi công thức neo → hàm trên tràn phải tính lại.
        let e = engine()
        e.setFormula("=SEQUENCE(3,1,3,-1)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=SUM(SORT(D1#))"), .number(6), "truoc khi doi neo: SORT 3,2,1 tong 6")
        e.setFormula("=SEQUENCE(3,1,30,-10)", sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z99"), .number(60), "sau khi doi neo: SORT 30,20,10 tong 60")
        // XLOOKUP: đổi bảng đích E1# → kết quả đổi theo.
        let e2 = engine()
        e2.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e2.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "E1")
        XCTAssertEqual(calc(e2, "=XLOOKUP(2,D1#,E1#)"), .number(20), "truoc khi doi bang dich: 20")
        e2.setFormula("=SEQUENCE(3,1,100,100)", sheet: "Data", at: "E1")
        e2.recalculate()
        XCTAssertEqual(e2.value(sheet: "Data", at: "Z99"), .number(200), "sau khi doi bang dich: 200")
        // FILTER: đổi neo → bao_gồm D1#>1 tính lại theo.
        let e3 = engine()
        e3.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e3, "=SUM(FILTER(D1#,D1#>1))"), .number(5), "truoc khi doi neo: FILTER 2+3")
        e3.setFormula("=SEQUENCE(3,1,10,10)", sheet: "Data", at: "D1")
        e3.recalculate()
        XCTAssertEqual(e3.value(sheet: "Data", at: "Z99"), .number(60), "sau khi doi neo: FILTER 10,20,30 deu >1 → 60")
    }

    // MARK: M7 lát 160 — IFS/SWITCH với điều kiện/khóa là mảng/vùng (Excel 365).
    // Kỳ vọng theo Microsoft Support "IFS function" / "SWITCH function"
    // (điều kiện/khóa mảng được nâng theo từng phần tử, như IF — dynamic
    // arrays) + "Dynamic array formulas" (một công thức trả mảng sẽ tràn).
    // Trước lát này `ifsBranchValue`/`switchBranchValue` (lát 159) chỉ nhận
    // điều kiện/khóa vô hướng và trả nil khi gặp mảng → đường scalar cũ trả
    // #VALUE! trong ngữ cảnh mảng (SUM/LET/LAMBDA/...); chỉ trong CSE mới
    // xanh nhờ `scalar()` lấy theo vị trí từng ô. Lát này `ifsArray`/
    // `switchArray` mới (mẫu `ifArray`): mỗi ô quét các cặp theo thứ tự,
    // lấy nhánh ở cặp đầu tiên thỏa; không cặp nào thỏa → #N/A cho ô đó;
    // điều kiện/nhánh phải cùng hình hoặc 1x1, sai hình → #VALUE! cho cả
    // lần gọi. Golden Excel 2016 không có ca IFS/SWITCH điều kiện mảng
    // (2016 chưa có mảng động) nên bộ golden không đổi. LO 24.2 có IFS/
    // SWITCH nhưng không nâng điều kiện mảng theo từng phần tử như Excel
    // 365 nên không làm oracle được cho lát này (như SEQUENCE/toán tử "#").
    // GIỚI HẠN ĐÃ BIẾT: khóa vô hướng + ứng viên là mảng vẫn đi đường
    // scalar cũ → #VALUE! (chỉ khóa mảng mới nâng); OFFSET với cao/rộng
    // tường minh trên cửa sổ tên-nhánh vẫn bỏ qua cao/rộng (việc lát 161).

    private func ifsArrayEngine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.setValue(.bool(true), sheet: "Data", at: "A1")
        e.setValue(.bool(false), sheet: "Data", at: "A2")
        e.setValue(.bool(true), sheet: "Data", at: "A3")
        e.setValue(.number(10), sheet: "Data", at: "B1")
        e.setValue(.number(20), sheet: "Data", at: "B2")
        e.setValue(.number(30), sheet: "Data", at: "B3")
        e.setValue(.number(1), sheet: "Data", at: "C1")
        e.setValue(.number(2), sheet: "Data", at: "C2")
        e.setValue(.number(1), sheet: "Data", at: "C3")
        e.setValue(.number(1), sheet: "Data", at: "E1")
        e.setValue(.number(3), sheet: "Data", at: "E2")
        e.setValue(.number(2), sheet: "Data", at: "E3")
        e.setValue(.string("a"), sheet: "Data", at: "F1")
        e.setValue(.string("b"), sheet: "Data", at: "F2")
        e.setValue(.string("a"), sheet: "Data", at: "F3")
        e.setValue(.bool(true), sheet: "Data", at: "M1")
        e.setValue(.bool(false), sheet: "Data", at: "N1")
        e.setValue(.bool(false), sheet: "Data", at: "M2")
        e.setValue(.bool(true), sheet: "Data", at: "N2")
        e.setValue(.number(1), sheet: "Data", at: "O1")
        e.setValue(.number(2), sheet: "Data", at: "P1")
        e.setValue(.number(3), sheet: "Data", at: "O2")
        e.setValue(.number(4), sheet: "Data", at: "P2")
        return e
    }

    func testIfsSwitchArrayConditions() {
        let e = ifsArrayEngine()
        XCTAssertEqual(cse(e, "=IFS(A1:A3,B1:B3,TRUE,0)", "AA1:AA3"),
                       [.number(10), .number(0), .number(30)], "IFS dieu kien mang qua CSE: [10,0,30]")
        XCTAssertEqual(calc(e, "=SUM(IFS(A1:A3,B1:B3,TRUE,0))"), .number(40), "IFS dieu kien mang trong SUM: 10+0+30")
        XCTAssertEqual(calc(e, "=IFS(A1:A3,B1:B3,TRUE,0)"), .number(10), "IFS mang o don lay goc tren-trai")
        XCTAssertEqual(calc(e, "=ROWS(IFS(A1:A3,B1:B3,TRUE,0))"), .number(3), "ROWS cua IFS mang: 3 hang")
        XCTAssertEqual(calc(e, "=COLUMNS(IFS(A1:A3,B1:B3,TRUE,0))"), .number(1), "COLUMNS cua IFS mang: 1 cot")
        XCTAssertEqual(cse(e, "=SWITCH(C1:C3,1,100,2,200,0)", "AA1:AA3"),
                       [.number(100), .number(200), .number(100)], "SWITCH khoa mang qua CSE: [100,200,100]")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(C1:C3,1,100,2,200,0))"), .number(400), "SWITCH khoa mang trong SUM: 100+200+100")
        XCTAssertEqual(cse(e, "=IFS(A1:A3,B1:B3,TRUE,B1:B3)", "AA1:AA3"),
                       [.number(10), .number(20), .number(30)], "IFS mang: nhanh gia tri la vung")
        XCTAssertEqual(cse(e, "=SWITCH(C1:C3,1,B1:B3,2,B1:B3,0)", "AA1:AA3"),
                       [.number(10), .number(20), .number(30)], "SWITCH mang: nhanh gia tri la vung, lay theo vi tri tung o")
        XCTAssertEqual(cse(e, "=SWITCH(E1:E3,1,100,2,200,0)", "AA1:AA3"),
                       [.number(100), .number(0), .number(200)], "SWITCH mang co khoa roi vao mac dinh: [100,0,200]")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(E1:E3,1,100,2,200,0))"), .number(300), "SWITCH mang co mac dinh trong SUM")
        XCTAssertEqual(cse(e, "=IFS(M1:N2,O1:P2,TRUE,0)", "AA1:AB2"),
                       [.number(1), .number(0), .number(0), .number(4)], "IFS 2 chieu: dieu kien 2x2, nhanh 2x2")
        XCTAssertEqual(calc(e, "=SUM(IFS(A1:A3,10,TRUE,20))"), .number(40), "IFS mang: nhanh vo huong phat cho moi o")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(F1:F3,\"a\",1,\"b\",2,0))"), .number(4), "SWITCH mang khoa chu: a=1, b=2, a=1")
        XCTAssertEqual(calc(e, "=LET(dk,A1:A3,SUM(IFS(dk,B1:B3,TRUE,0)))"), .number(40), "IFS mang qua bien LET")
        XCTAssertEqual(calc(e, "=LAMBDA(dk,SUM(IFS(dk,B1:B3,TRUE,0)))(A1:A3)"), .number(40), "IFS mang qua tham so LAMBDA")
        XCTAssertEqual(calc(e, "=LAMBDA(k,SUM(SWITCH(k,1,100,2,200,0)))(C1:C3)"), .number(400), "SWITCH mang qua tham so LAMBDA")
    }

    func testIfsSwitchArrayConditionsErrors() {
        let e = ifsArrayEngine()
        // Không cặp nào thỏa, không có mặc định → #N/A từng ô.
        XCTAssertEqual(cse(e, "=IFS(A1:A3,B1:B3)", "AA1:AA3"),
                       [.number(10), .error("#N/A"), .number(30)], "IFS mang khong cap nao thoa o giua: #N/A")
        XCTAssertEqual(calc(e, "=SUM(IFS(A1:A3,B1:B3))"), .error("#N/A"), "SUM lan #N/A cua IFS mang")
        XCTAssertEqual(cse(e, "=SWITCH(E1:E3,1,100,2,200)", "AA1:AA3"),
                       [.number(100), .error("#N/A"), .number(200)], "SWITCH mang khong khop, khong mac dinh: #N/A")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(E1:E3,1,100,2,200))"), .error("#N/A"), "SUM lan #N/A cua SWITCH mang")
        // Điều kiện/khóa lỗi ở một ô chỉ lan cho ô đó.
        let e2 = ifsArrayEngine()
        e2.setValue(.bool(true), sheet: "Data", at: "D1")
        e2.setFormula("=1/0", sheet: "Data", at: "D2")
        e2.setValue(.bool(true), sheet: "Data", at: "D3")
        XCTAssertEqual(cse(e2, "=IFS(D1:D3,B1:B3,TRUE,0)", "AA1:AA3"),
                       [.number(10), .error("#DIV/0!"), .number(30)], "IFS mang: dieu kien loi chi lan o do")
        let e3 = ifsArrayEngine()
        e3.setValue(.number(1), sheet: "Data", at: "K1")
        e3.setFormula("=1/0", sheet: "Data", at: "K2")
        e3.setValue(.number(2), sheet: "Data", at: "K3")
        XCTAssertEqual(cse(e3, "=SWITCH(K1:K3,1,100,2,200,0)", "AA1:AA3"),
                       [.number(100), .error("#DIV/0!"), .number(200)], "SWITCH mang: khoa loi chi lan o do")
        // Điều kiện không ép được bool → #VALUE! từng ô.
        let e4 = ifsArrayEngine()
        e4.setValue(.bool(true), sheet: "Data", at: "H1")
        e4.setValue(.string("x"), sheet: "Data", at: "H2")
        e4.setValue(.bool(true), sheet: "Data", at: "H3")
        XCTAssertEqual(cse(e4, "=IFS(H1:H3,B1:B3,TRUE,0)", "AA1:AA3"),
                       [.number(10), .error("#VALUE!"), .number(30)], "IFS mang: dieu kien khong phai logic")
        // Ứng viên lỗi ở cặp sau không lan khi ô đã khớp cặp trước.
        let e5 = ifsArrayEngine()
        e5.setValue(.number(1), sheet: "Data", at: "L1")
        e5.setFormula("=1/0", sheet: "Data", at: "L2")
        e5.setValue(.number(1), sheet: "Data", at: "L3")
        XCTAssertEqual(cse(e5, "=SWITCH(C1:C3,L1:L3,100,2,200,0)", "AA1:AA3"),
                       [.number(100), .error("#DIV/0!"), .number(100)], "SWITCH mang: ung vien loi chi lan khi quet toi")
        // Sai hình → #VALUE! cho cả lần gọi.
        XCTAssertEqual(calc(e, "=SUM(IFS(A1:A3,B1:B2,TRUE,0))"), .error("#VALUE!"), "IFS mang: nhanh gia tri lech hinh")
        XCTAssertEqual(calc(e, "=SUM(IFS(A1:A2,B1:B2,C1:C3,B1:B3))"), .error("#VALUE!"), "IFS mang: dieu kien lech hinh nhau")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(C1:C3,1,B1:B2,2,200,0))"), .error("#VALUE!"), "SWITCH mang: nhanh gia tri lech hinh")
        // Sai số lượng đối số → #VALUE! như đường vô hướng.
        XCTAssertEqual(calc(e, "=IFS(A1:A3)"), .error("#VALUE!"), "IFS mang: le doi so")
        XCTAssertEqual(calc(e, "=SWITCH(C1:C3,1)"), .error("#VALUE!"), "SWITCH mang: thieu doi so")
    }

    func testIfsSwitchArrayConditionsControls() {
        let e = ifsArrayEngine()
        // Đường vô hướng không hồi quy (lười như Excel: lỗi ở nhánh không
        // được chọn không lan).
        XCTAssertEqual(calc(e, "=IFS(TRUE,5,TRUE,6)"), .number(5), "IFS vo huong: cap dau tien dung")
        XCTAssertEqual(calc(e, "=IFS(FALSE,5,TRUE,6)"), .number(6), "IFS vo huong: cap thu hai dung")
        XCTAssertEqual(calc(e, "=IFS(FALSE,5)"), .error("#N/A"), "IFS vo huong: khong cap nao dung")
        XCTAssertEqual(calc(e, "=IFS(TRUE,1/0,TRUE,2)"), .error("#DIV/0!"), "IFS vo huong: loi o nhanh duoc chon lan ra")
        XCTAssertEqual(calc(e, "=IFS(FALSE,1/0,TRUE,2)"), .number(2), "IFS vo huong: loi o nhanh khong duoc chon khong lan")
        XCTAssertEqual(calc(e, "=SWITCH(2,1,\"a\",2,\"b\")"), .string("b"), "SWITCH vo huong: khop cap hai")
        XCTAssertEqual(calc(e, "=SWITCH(3,1,\"a\",2,\"b\",\"z\")"), .string("z"), "SWITCH vo huong: mac dinh")
        XCTAssertEqual(calc(e, "=SWITCH(3,1,\"a\",2,\"b\")"), .error("#N/A"), "SWITCH vo huong: khong khop, khong mac dinh")
        // IF với điều kiện mảng vẫn đi đường ifArray như cũ (không hồi quy).
        XCTAssertEqual(calc(e, "=SUM(IF(A1:A3,10,20))"), .number(40), "IF mang: {10,20,10}")
        XCTAssertEqual(cse(e, "=IF(A1:A3,B1:B3,0)", "AA1:AA3"),
                       [.number(10), .number(0), .number(30)], "IF mang qua CSE khong doi")
    }

    // MARK: M7 lát 162 — SWITCH với khóa vô hướng + ứng viên là mảng/vùng (Excel 365).
    // Kỳ vọng theo Microsoft Support "SWITCH function" + "Dynamic array
    // formulas" (một đối số mảng làm cả lần gọi nâng theo từng phần tử, như
    // IF/IFS — điều kiện/khóa mảng đã làm ở lát 160). Trước lát này
    // `switchArray` (lát 160) chỉ nhận khóa là mảng, `switchBranchValue`
    // (lát 159) trả nil khi gặp ứng viên mảng → đường scalar cũ trả #VALUE!
    // trong ngữ cảnh mảng (SUM/LET/LAMBDA/...); chỉ trong CSE mới xanh nhờ
    // `scalar()` lấy theo vị trí từng ô. Lát này `switchCandidateArray`
    // mới: khóa vô hướng phát cho mọi ô, mỗi ô quét các cặp theo thứ tự,
    // lấy nhánh ở cặp đầu tiên khớp; không khớp mà có mặc định thì lấy mặc
    // định, không thì #N/A cho ô đó; ứng viên/nhánh/mặc định phải cùng hình
    // với nhau hoặc 1x1, sai hình → #VALUE! cho cả lần gọi. Golden Excel
    // 2016 không có ca SWITCH ứng viên mảng (2016 chưa có mảng động) nên
    // bộ golden không đổi. LO 24.2 có SWITCH nhưng không nâng ứng viên mảng
    // theo từng phần tử như Excel 365 nên không làm oracle được cho lát này
    // (như SEQUENCE/toán tử "#").
    // GIỚI HẠN ĐÃ BIẾT: CHOOSE với chỉ số vô hướng + ứng viên là mảng/vùng
    // ĐÃ XANH SẴN (probe lát 162, 5 khẳng định, 0 lỗi: `CHOOSE(1,C1:C3)`
    // trả nguyên vùng qua `callReference`/`choose`, SUM = 4, CSE = [1,2,1],
    // ROWS = 3) nên không phải việc lát sau; INDEX vượt lưới một sheet thì
    // biến chỉ giữ vô hướng nên `vung:vung` vẫn #VALUE!; chỉ mục tràn chỉ
    // xây ở cuối `recalculate()` (từ lát 127); ô tràn tổng hợp chưa kế thừa
    // định dạng của neo (`style: 0`, từ lát 128).

    private func switchCandArrayEngine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.setValue(.number(10), sheet: "Data", at: "B1")
        e.setValue(.number(20), sheet: "Data", at: "B2")
        e.setValue(.number(30), sheet: "Data", at: "B3")
        e.setValue(.number(1), sheet: "Data", at: "C1")
        e.setValue(.number(2), sheet: "Data", at: "C2")
        e.setValue(.number(1), sheet: "Data", at: "C3")
        e.setValue(.number(100), sheet: "Data", at: "D1")
        e.setValue(.number(200), sheet: "Data", at: "D2")
        e.setValue(.number(300), sheet: "Data", at: "D3")
        e.setValue(.number(1), sheet: "Data", at: "E1")
        e.setValue(.number(3), sheet: "Data", at: "E2")
        e.setValue(.number(2), sheet: "Data", at: "E3")
        e.setValue(.string("a"), sheet: "Data", at: "F1")
        e.setValue(.string("b"), sheet: "Data", at: "F2")
        e.setValue(.string("a"), sheet: "Data", at: "F3")
        e.setValue(.number(2), sheet: "Data", at: "G1")
        e.setValue(.number(1), sheet: "Data", at: "G2")
        e.setValue(.number(2), sheet: "Data", at: "G3")
        e.setValue(.number(7), sheet: "Data", at: "H1")
        e.setValue(.number(8), sheet: "Data", at: "H2")
        e.setValue(.number(9), sheet: "Data", at: "H3")
        e.setValue(.number(1), sheet: "Data", at: "I1")
        e.setValue(.number(2), sheet: "Data", at: "J1")
        e.setValue(.number(2), sheet: "Data", at: "I2")
        e.setValue(.number(1), sheet: "Data", at: "J2")
        e.setValue(.number(10), sheet: "Data", at: "K1")
        e.setValue(.number(20), sheet: "Data", at: "L1")
        e.setValue(.number(30), sheet: "Data", at: "K2")
        e.setValue(.number(40), sheet: "Data", at: "L2")
        e.setValue(.number(2), sheet: "Data", at: "Q1")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "S1")
        return e
    }

    func testSwitchScalarKeyArrayCandidates() {
        let e = switchCandArrayEngine()
        // Ứng viên mảng ở cặp đầu, cặp sau vô hướng.
        XCTAssertEqual(cse(e, "=SWITCH(2,C1:C3,100,1,200,0)", "AA1:AA3"),
                       [.number(0), .number(100), .number(0)], "SWITCH khoa vo huong, ung vien mang cap dau: [0,100,0]")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(2,C1:C3,100,1,200,0))"), .number(100), "SUM: chi o giua khop")
        // Nhánh giá trị là vùng, lấy theo vị trí từng ô.
        XCTAssertEqual(cse(e, "=SWITCH(1,C1:C3,B1:B3,0)", "AA1:AA3"),
                       [.number(10), .number(0), .number(30)], "SWITCH ung vien mang, nhanh vung: [10,0,30]")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,C1:C3,B1:B3,0))"), .number(40), "SUM: 10+0+30")
        // Không có mặc định → #N/A từng ô không khớp.
        XCTAssertEqual(cse(e, "=SWITCH(1,C1:C3,B1:B3)", "AA1:AA3"),
                       [.number(10), .error("#N/A"), .number(30)], "SWITCH ung vien mang khong mac dinh: [10,#N/A,30]")
        // Ứng viên + nhánh đều là vùng khác cột.
        XCTAssertEqual(cse(e, "=SWITCH(2,G1:G3,H1:H3,0)", "AA1:AA3"),
                       [.number(7), .number(0), .number(9)], "SWITCH ung vien/nhanh vung khac: [7,0,9]")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(2,G1:G3,H1:H3,0))"), .number(16), "SUM: 7+0+9")
        // Hai chiều.
        XCTAssertEqual(cse(e, "=SWITCH(2,I1:J2,K1:L2,0)", "AA1:AB2"),
                       [.number(0), .number(20), .number(30), .number(0)], "SWITCH 2 chieu: [0,20,30,0]")
        XCTAssertEqual(calc(e, "=ROWS(SWITCH(2,G1:G3,H1:H3,0))"), .number(3), "ROWS cua SWITCH ung vien mang: 3 hang")
        XCTAssertEqual(calc(e, "=SWITCH(2,G1:G3,H1:H3,0)"), .number(7), "SWITCH mang o don lay goc tren-trai")
        // Mặc định là mảng, phát theo vị trí từng ô.
        XCTAssertEqual(cse(e, "=SWITCH(2,C1:C3,B1:B3,D1:D3)", "AA1:AA3"),
                       [.number(100), .number(20), .number(300)], "SWITCH ung vien mang, mac dinh mang: [100,20,300]")
        // Ứng viên mảng ở cặp sau (cặp đầu vô hướng).
        XCTAssertEqual(cse(e, "=SWITCH(2,9,100,C1:C3,B1:B3,0)", "AA1:AA3"),
                       [.number(0), .number(20), .number(0)], "SWITCH ung vien mang cap sau: [0,20,0]")
        // Khóa chữ, ứng viên mảng chữ.
        XCTAssertEqual(cse(e, "=SWITCH(\"b\",F1:F3,B1:B3,0)", "AA1:AA3"),
                       [.number(0), .number(20), .number(0)], "SWITCH khoa chu, ung vien mang chu: [0,20,0]")
        // Ứng viên là tràn (S1# = SEQUENCE(3) = {1,2,3}).
        XCTAssertEqual(cse(e, "=SWITCH(2,S1#,B1:B3,0)", "AA1:AA3"),
                       [.number(0), .number(20), .number(0)], "SWITCH ung vien la tran: [0,20,0]")
        // Khóa lấy từ ô, hằng mảng dọc làm ứng viên.
        XCTAssertEqual(cse(e, "=SWITCH(Q1,C1:C3,B1:B3,0)", "AA1:AA3"),
                       [.number(0), .number(20), .number(0)], "SWITCH khoa tu o, ung vien mang: [0,20,0]")
        XCTAssertEqual(cse(e, "=SWITCH(2,{1;2;3},B1:B3,0)", "AA1:AA3"),
                       [.number(0), .number(20), .number(0)], "SWITCH ung vien la hang mang doc: [0,20,0]")
        // Qua LET/LAMBDA giữ nguyên.
        XCTAssertEqual(calc(e, "=LET(k,1,SUM(SWITCH(k,C1:C3,B1:B3,0)))"), .number(40), "SWITCH ung vien mang qua bien LET")
        XCTAssertEqual(calc(e, "=LAMBDA(k,SUM(SWITCH(k,C1:C3,B1:B3,0)))(1)"), .number(40), "SWITCH ung vien mang qua tham so LAMBDA")
    }

    func testSwitchScalarKeyArrayCandidatesErrors() {
        let e = switchCandArrayEngine()
        // Sai hình → #VALUE! cho cả lần gọi.
        XCTAssertEqual(calc(e, "=SUM(SWITCH(2,C1:C3,B1:B2,0))"), .error("#VALUE!"), "SWITCH ung vien mang: nhanh gia tri lech hinh")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(2,C1:C3,100,C1:C2,200,0))"), .error("#VALUE!"), "SWITCH ung vien mang: hai ung vien lech hinh nhau")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(2,C1:C3,B1:B3,D1:D2))"), .error("#VALUE!"), "SWITCH ung vien mang: mac dinh lech hinh")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(2,I1:J2,K1:K2,0))"), .error("#VALUE!"), "SWITCH ung vien mang 2 chieu: nhanh lech hinh")
        // Khóa lỗi lan nguyên vẹn cho cả lần gọi.
        XCTAssertEqual(calc(e, "=SWITCH(1/0,C1:C3,B1:B3,0)"), .error("#DIV/0!"), "SWITCH ung vien mang: khoa loi lan ra")
        // Ứng viên lỗi ở một ô chỉ lan cho ô đó.
        let e5 = switchCandArrayEngine()
        e5.setValue(.number(1), sheet: "Data", at: "L1")
        e5.setFormula("=1/0", sheet: "Data", at: "L2")
        e5.setValue(.number(1), sheet: "Data", at: "L3")
        XCTAssertEqual(cse(e5, "=SWITCH(1,L1:L3,B1:B3,0)", "AA1:AA3"),
                       [.number(10), .error("#DIV/0!"), .number(30)], "SWITCH ung vien mang: ung vien loi chi lan o do")
        // Ứng viên lỗi ở cặp sau không lan khi ô đã khớp cặp trước.
        XCTAssertEqual(cse(e5, "=SWITCH(1,C1:C3,B1:B3,L1:L3,999,0)", "AA1:AA3"),
                       [.number(10), .error("#DIV/0!"), .number(30)], "SWITCH ung vien mang: cap sau chi quet khi chua khop")
        // Nhánh lỗi chỉ lan khi ô đó chọn đúng cặp đó.
        let e6 = switchCandArrayEngine()
        e6.setFormula("=1/0", sheet: "Data", at: "R1")
        e6.setValue(.number(20), sheet: "Data", at: "R2")
        e6.setValue(.number(30), sheet: "Data", at: "R3")
        XCTAssertEqual(cse(e6, "=SWITCH(1,C1:C3,R1:R3,0)", "AA1:AA3"),
                       [.error("#DIV/0!"), .number(0), .number(30)], "SWITCH ung vien mang: nhanh loi chi lan khi duoc chon")
        // Sai số lượng đối số → #VALUE! như đường vô hướng.
        XCTAssertEqual(calc(e, "=SWITCH(2,C1:C3)"), .error("#VALUE!"), "SWITCH ung vien mang: thieu doi so")
    }

    func testSwitchScalarKeyArrayCandidatesControls() {
        let e = switchCandArrayEngine()
        // Đường vô hướng không hồi quy.
        XCTAssertEqual(calc(e, "=SWITCH(2,1,\"a\",2,\"b\")"), .string("b"), "SWITCH vo huong: khop cap hai")
        XCTAssertEqual(calc(e, "=SWITCH(3,1,\"a\",2,\"b\",\"z\")"), .string("z"), "SWITCH vo huong: mac dinh")
        XCTAssertEqual(calc(e, "=SWITCH(3,1,\"a\",2,\"b\")"), .error("#N/A"), "SWITCH vo huong: khong khop, khong mac dinh")
        // Khóa mảng (lát 160) không hồi quy.
        XCTAssertEqual(calc(e, "=SUM(SWITCH(C1:C3,1,100,2,200,0))"), .number(400), "SWITCH khoa mang (lat 160): 100+200+100")
        // Khóa vô hướng + nhánh là mảng (lát 159): trả nguyên nhánh, không
        // nâng theo từng phần tử — ứng viên vẫn vô hướng nên không vào đường mới.
        XCTAssertEqual(calc(e, "=SWITCH(2,1,B1:B3,2,100,0)"), .number(100), "SWITCH vo huong: nhanh mang o cap khong khop khong anh huong")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(2,1,100,2,B1:B3,0))"), .number(60), "SWITCH vo huong: nhanh mang tra nguyen roi SUM")
    }

    // MARK: CHOOSE với chỉ số là mảng/vùng (M7 lát 164)

    func testChooseArrayIndex() {
        let e = switchCandArrayEngine()
        // Chỉ số C1:C3 = {1,2,1}: ô 1 lấy B1, ô 2 lấy D2, ô 3 lấy B3.
        XCTAssertEqual(cse(e, "=CHOOSE(C1:C3,B1:B3,D1:D3)", "AA1:AA3"),
                       [.number(10), .number(200), .number(30)], "CHOOSE chi so mang: [10,200,30]")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(C1:C3,B1:B3,D1:D3))"), .number(240), "SUM CHOOSE chi so mang: 10+200+30")
        XCTAssertEqual(calc(e, "=CHOOSE(C1:C3,B1:B3,D1:D3)"), .number(10), "CHOOSE mang o don lay goc tren-trai")
        XCTAssertEqual(calc(e, "=ROWS(CHOOSE(C1:C3,B1:B3,D1:D3))"), .number(3), "ROWS cua CHOOSE chi so mang: 3 hang")
        XCTAssertEqual(calc(e, "=COLUMNS(CHOOSE(C1:C3,B1:B3,D1:D3))"), .number(1), "COLUMNS cua CHOOSE chi so mang: 1 cot")
        // Nhánh vô hướng phát cho mọi ô.
        XCTAssertEqual(cse(e, "=CHOOSE(C1:C3,100,200)", "AA1:AA3"),
                       [.number(100), .number(200), .number(100)], "CHOOSE chi so mang, nhanh vo huong: [100,200,100]")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(C1:C3,100,200))"), .number(400), "SUM CHOOSE chi so mang, nhanh vo huong")
        // Nhánh là hằng mảng dọc.
        XCTAssertEqual(cse(e, "=CHOOSE(C1:C3,{10;20;30},{100;200;300})", "AA1:AA3"),
                       [.number(10), .number(200), .number(30)], "CHOOSE chi so mang, nhanh hang mang: [10,200,30]")
        // Chỉ số E1:E3 = {1,3,2}: ô 2 lấy nhánh 3 (vô hướng 100).
        XCTAssertEqual(cse(e, "=CHOOSE(E1:E3,B1:B3,D1:D3,100)", "AA1:AA3"),
                       [.number(10), .number(100), .number(300)], "CHOOSE chi so mang 3 nhanh: [10,100,300]")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(E1:E3,B1:B3,D1:D3,100))"), .number(410), "SUM CHOOSE chi so mang 3 nhanh: 10+100+300")
        // Hai chiều: chỉ số I1:J2 = {1,2;2,1}, nhánh 1 là vùng K1:L2.
        XCTAssertEqual(cse(e, "=CHOOSE(I1:J2,K1:L2,100)", "AA1:AB2"),
                       [.number(10), .number(100), .number(100), .number(40)], "CHOOSE chi so mang 2 chieu: [10,100,100,40]")
        // Chỉ số là hằng mảng dọc.
        XCTAssertEqual(cse(e, "=CHOOSE({1;2;1},B1:B3,D1:D3)", "AA1:AA3"),
                       [.number(10), .number(200), .number(30)], "CHOOSE chi so hang mang doc: [10,200,30]")
        // Chỉ số là tràn (S1# = SEQUENCE(3) = {1,2,3}; nhánh 3 là vô hướng 100).
        XCTAssertEqual(cse(e, "=CHOOSE(S1#,B1:B3,D1:D3,100)", "AA1:AA3"),
                       [.number(10), .number(200), .number(100)], "CHOOSE chi so la tran: [10,200,100]")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(S1#,B1:B3,D1:D3,100))"), .number(310), "SUM CHOOSE chi so la tran: 10+200+100")
        // Chỉ số cắt phần lẻ về 0 như đường vô hướng.
        XCTAssertEqual(cse(e, "=CHOOSE({1.9;2.1;1},B1:B3,D1:D3)", "AA1:AA3"),
                       [.number(10), .number(200), .number(30)], "CHOOSE chi so cat phan le: [10,200,30]")
        // Qua LET/LAMBDA giữ nguyên.
        XCTAssertEqual(calc(e, "=LET(ix,C1:C3,SUM(CHOOSE(ix,B1:B3,D1:D3)))"), .number(240), "CHOOSE chi so mang qua bien LET")
        XCTAssertEqual(calc(e, "=LAMBDA(ix,SUM(CHOOSE(ix,B1:B3,D1:D3)))(C1:C3)"), .number(240), "CHOOSE chi so mang qua tham so LAMBDA")
    }

    func testChooseArrayIndexErrors() {
        let e = switchCandArrayEngine()
        // Sai hình → #VALUE! cho cả lần gọi.
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(C1:C3,B1:B2,D1:D3))"), .error("#VALUE!"), "CHOOSE chi so mang: nhanh lech hinh")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(C1:C3,B1:B3,D1:D2))"), .error("#VALUE!"), "CHOOSE chi so mang: nhanh hai lech hinh")
        // Lát 171: chỉ số 2x1 + hai nhánh cùng hình khối 3x1 -> lồng khối
        // 6x1 [10,20,30,100,200,300], SUM 660 (trước lát 171: #VALUE!).
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(C1:C2,B1:B3,D1:D3))"), .number(660), "CHOOSE chi so mang (lat 171): chi so 2x1 + nhanh khoi 3x1 long khoi 6x1")
        // Chỉ số vượt số nhánh → #VALUE! chỉ ô đó.
        XCTAssertEqual(cse(e, "=CHOOSE(E1:E3,B1:B3,D1:D3)", "AA1:AA3"),
                       [.number(10), .error("#VALUE!"), .number(300)], "CHOOSE chi so mang: chi so 3 vuot 2 nhanh")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(E1:E3,B1:B3,D1:D3))"), .error("#VALUE!"), "SUM lan #VALUE! cua CHOOSE chi so vuot nhanh")
        // Chỉ số 0 → #VALUE! chỉ ô đó.
        XCTAssertEqual(cse(e, "=CHOOSE({0;1;2},B1:B3,D1:D3)", "AA1:AA3"),
                       [.error("#VALUE!"), .number(20), .number(300)], "CHOOSE chi so mang: chi so 0")
        // Chỉ số không phải số → #VALUE! từng ô.
        XCTAssertEqual(cse(e, "=CHOOSE(F1:F3,B1:B3,D1:D3)", "AA1:AA3"),
                       [.error("#VALUE!"), .error("#VALUE!"), .error("#VALUE!")], "CHOOSE chi so mang: chi so chu")
        // Chỉ số lỗi ở một ô chỉ lan cho ô đó.
        let e2 = switchCandArrayEngine()
        e2.setValue(.number(1), sheet: "Data", at: "L1")
        e2.setFormula("=1/0", sheet: "Data", at: "L2")
        e2.setValue(.number(1), sheet: "Data", at: "L3")
        XCTAssertEqual(cse(e2, "=CHOOSE(L1:L3,B1:B3,D1:D3)", "AA1:AA3"),
                       [.number(10), .error("#DIV/0!"), .number(30)], "CHOOSE chi so mang: chi so loi chi lan o do")
        // Lỗi ở nhánh chỉ lan khi ô đó chọn đúng nhánh đó.
        let e3 = switchCandArrayEngine()
        e3.setFormula("=1/0", sheet: "Data", at: "R1")
        e3.setValue(.number(20), sheet: "Data", at: "R2")
        e3.setValue(.number(30), sheet: "Data", at: "R3")
        XCTAssertEqual(cse(e3, "=CHOOSE(G1:G3,B1:B3,R1:R3)", "AA1:AA3"),
                       [.error("#DIV/0!"), .number(20), .number(30)], "CHOOSE chi so mang: nhanh loi chi lan khi duoc chon")
        XCTAssertEqual(cse(e3, "=CHOOSE(C1:C3,B1:B3,R1:R3)", "AA1:AA3"),
                       [.number(10), .number(20), .number(30)], "CHOOSE chi so mang: nhanh loi khong duoc chon thi khong lan")
        // Sai số lượng đối số → #VALUE! như đường vô hướng.
        XCTAssertEqual(calc(e, "=CHOOSE(C1:C3)"), .error("#VALUE!"), "CHOOSE chi so mang: thieu doi so")
    }

    func testChooseArrayIndexControls() {
        let e = switchCandArrayEngine()
        // Đường vô hướng không hồi quy: chỉ số vô hướng + nhánh vùng trả nguyên vùng.
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(2,B1:B3,D1:D3))"), .number(600), "CHOOSE vo huong: nhanh vung tra nguyen roi SUM")
        XCTAssertEqual(calc(e, "=ROWS(CHOOSE(1,C1:C3))"), .number(3), "CHOOSE vo huong: nhanh vung ROWS = 3")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,C1:C3))"), .number(4), "CHOOSE vo huong: nhanh vung SUM = 1+2+1")
        XCTAssertEqual(calc(e, "=CHOOSE(2,100,200)"), .number(200), "CHOOSE vo huong: nhanh vo huong")
        // Chỉ số là vùng 1 ô → đường vô hướng như cũ.
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(Q1,B1:B3,D1:D3))"), .number(600), "CHOOSE chi so 1 o: duong vo huong")
        // IFS/SWITCH nâng mảng (lát 160/162) không hồi quy.
        XCTAssertEqual(calc(e, "=SUM(SWITCH(C1:C3,1,100,2,200,0))"), .number(400), "SWITCH khoa mang (lat 160): 100+200+100")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(2,C1:C3,100,1,200,0))"), .number(100), "SWITCH ung vien mang (lat 162): chi o giua khop")
        let e2 = ifsArrayEngine()
        XCTAssertEqual(calc(e2, "=SUM(IFS(A1:A3,B1:B3,TRUE,0))"), .number(40), "IFS dieu kien mang (lat 160): 10+0+30")
    }

    // MARK: CHOOSE với nhánh là vùng/mảng nhiều ô: lồng cả khối vào lưới tràn (M7 lát 171)

    private func chooseBlockEngine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        // Hai khối 2x2 làm nhánh.
        e.setValue(.number(10), sheet: "Data", at: "K1")
        e.setValue(.number(20), sheet: "Data", at: "L1")
        e.setValue(.number(30), sheet: "Data", at: "K2")
        e.setValue(.number(40), sheet: "Data", at: "L2")
        e.setValue(.number(100), sheet: "Data", at: "M1")
        e.setValue(.number(200), sheet: "Data", at: "N1")
        e.setValue(.number(300), sheet: "Data", at: "M2")
        e.setValue(.number(400), sheet: "Data", at: "N2")
        // Vùng 1 chiều cho chế độ từng phần tử (khóa hồi quy lát 164).
        e.setValue(.number(10), sheet: "Data", at: "B1")
        e.setValue(.number(20), sheet: "Data", at: "B2")
        e.setValue(.number(30), sheet: "Data", at: "B3")
        e.setValue(.number(100), sheet: "Data", at: "D1")
        e.setValue(.number(200), sheet: "Data", at: "D2")
        e.setValue(.number(300), sheet: "Data", at: "D3")
        // Chỉ số.
        e.setValue(.number(1), sheet: "Data", at: "C1")
        e.setValue(.number(2), sheet: "Data", at: "C2")
        e.setValue(.number(1), sheet: "Data", at: "C3")
        e.setValue(.number(1), sheet: "Data", at: "E1")
        e.setValue(.number(3), sheet: "Data", at: "E2")
        e.setValue(.number(2), sheet: "Data", at: "E3")
        e.setValue(.string("a"), sheet: "Data", at: "F1")
        e.setValue(.string("b"), sheet: "Data", at: "F2")
        e.setValue(.number(1), sheet: "Data", at: "I1")
        e.setValue(.number(2), sheet: "Data", at: "J1")
        e.setValue(.number(2), sheet: "Data", at: "I2")
        e.setValue(.number(1), sheet: "Data", at: "J2")
        e.setValue(.number(1), sheet: "Data", at: "O1")
        e.setValue(.number(2), sheet: "Data", at: "P1")
        e.setValue(.number(2), sheet: "Data", at: "Q1")
        e.setFormula("=SEQUENCE(2)", sheet: "Data", at: "S1")
        // Khối có một ô lỗi.
        e.setFormula("=1/0", sheet: "Data", at: "T1")
        e.setValue(.number(200), sheet: "Data", at: "U1")
        e.setValue(.number(300), sheet: "Data", at: "T2")
        e.setValue(.number(400), sheet: "Data", at: "U2")
        return e
    }

    func testChooseBlockRanges() {
        let e = chooseBlockEngine()
        // Chỉ số dọc {1;2}: hai khối 2x2 xếp chồng -> 4x2.
        XCTAssertEqual(cse(e, "=CHOOSE({1;2},K1:L2,M1:N2)", "AA1:AB4"),
                       [.number(10), .number(20), .number(30), .number(40),
                        .number(100), .number(200), .number(300), .number(400)],
                       "CHOOSE khoi doc: [K,M] xep chong 4x2")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE({1;2},K1:L2,M1:N2))"), .number(1100), "SUM CHOOSE khoi doc: 100+1000")
        XCTAssertEqual(calc(e, "=ROWS(CHOOSE({1;2},K1:L2,M1:N2))"), .number(4), "ROWS CHOOSE khoi doc")
        XCTAssertEqual(calc(e, "=COLUMNS(CHOOSE({1;2},K1:L2,M1:N2))"), .number(2), "COLUMNS CHOOSE khoi doc")
        XCTAssertEqual(calc(e, "=CHOOSE({1;2},K1:L2,M1:N2)"), .number(10), "CHOOSE khoi o don lay goc tren-trai")
        XCTAssertEqual(calc(e, "=INDEX(CHOOSE({1;2},K1:L2,M1:N2),3,2)"), .number(200), "INDEX long ghim o (3,2) tran 4x2 khoi")
        XCTAssertEqual(calc(e, "=INDEX(CHOOSE({1;2},K1:L2,M1:N2),4,1)"), .number(300), "INDEX long ghim o (4,1) tran 4x2 khoi")
        // Chỉ số ngang {1,2}: hai khối xếp cạnh nhau -> 2x4.
        XCTAssertEqual(cse(e, "=CHOOSE({1,2},K1:L2,M1:N2)", "AA1:AD2"),
                       [.number(10), .number(20), .number(100), .number(200),
                        .number(30), .number(40), .number(300), .number(400)],
                       "CHOOSE khoi ngang: [K|M] 2x4")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE({1,2},K1:L2,M1:N2))"), .number(1100), "SUM CHOOSE khoi ngang")
        XCTAssertEqual(calc(e, "=ROWS(CHOOSE({1,2},K1:L2,M1:N2))"), .number(2), "ROWS CHOOSE khoi ngang")
        XCTAssertEqual(calc(e, "=COLUMNS(CHOOSE({1,2},K1:L2,M1:N2))"), .number(4), "COLUMNS CHOOSE khoi ngang")
        // Chỉ số dạng vùng C1:C3 = {1,2,1} -> khối K,M,K xếp chồng 6x2.
        XCTAssertEqual(cse(e, "=CHOOSE(C1:C3,K1:L2,M1:N2)", "AA1:AB6"),
                       [.number(10), .number(20), .number(30), .number(40),
                        .number(100), .number(200), .number(300), .number(400),
                        .number(10), .number(20), .number(30), .number(40)],
                       "CHOOSE khoi chi so vung: [K,M,K] 6x2")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(C1:C3,K1:L2,M1:N2))"), .number(1200), "SUM CHOOSE khoi chi so vung: 100+1000+100")
        // Chỉ số 2 chiều I1:J2 = {1,2;2,1} với khối 1x2 -> 2x4
        // [[K1:L1, M1:N1],[M1:N1, K1:L1]] (khối khác hình chỉ số nên lồng khối).
        XCTAssertEqual(cse(e, "=CHOOSE(I1:J2,K1:L1,M1:N1)", "AA1:AD2"),
                       [.number(10), .number(20), .number(100), .number(200),
                        .number(100), .number(200), .number(10), .number(20)],
                       "CHOOSE khoi chi so 2 chieu: [[K,M],[M,K]] 2x4")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(I1:J2,K1:L1,M1:N1))"), .number(660), "SUM CHOOSE khoi chi so 2 chieu: 330x2")
        XCTAssertEqual(calc(e, "=ROWS(CHOOSE(I1:J2,K1:L1,M1:N1))"), .number(2), "ROWS CHOOSE khoi chi so 2 chieu")
        XCTAssertEqual(calc(e, "=COLUMNS(CHOOSE(I1:J2,K1:L1,M1:N1))"), .number(4), "COLUMNS CHOOSE khoi chi so 2 chieu")
        // Nhánh vô hướng phát đầy khối.
        XCTAssertEqual(cse(e, "=CHOOSE({1;2},K1:L2,999)", "AA1:AB4"),
                       [.number(10), .number(20), .number(30), .number(40),
                        .number(999), .number(999), .number(999), .number(999)],
                       "CHOOSE khoi, nhanh vo huong phat day khoi")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE({1;2},K1:L2,999))"), .number(4096), "SUM CHOOSE khoi, nhanh vo huong: 100+3996")
        // Nhánh là hằng mảng 2x2.
        XCTAssertEqual(cse(e, "=CHOOSE({1;2},{10,20;30,40},{100,200;300,400})", "AA1:AB4"),
                       [.number(10), .number(20), .number(30), .number(40),
                        .number(100), .number(200), .number(300), .number(400)],
                       "CHOOSE khoi, nhanh hang mang 2x2")
        // Chỉ số là tràn (S1# = SEQUENCE(2) = {1;2}).
        XCTAssertEqual(cse(e, "=CHOOSE(S1#,K1:L2,M1:N2)", "AA1:AB4"),
                       [.number(10), .number(20), .number(30), .number(40),
                        .number(100), .number(200), .number(300), .number(400)],
                       "CHOOSE khoi chi so la tran")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(S1#,K1:L2,M1:N2))"), .number(1100), "SUM CHOOSE khoi chi so la tran")
        // Chỉ số ngang dạng vùng O1:P1 = {1,2}.
        XCTAssertEqual(cse(e, "=CHOOSE(O1:P1,K1:L2,M1:N2)", "AA1:AD2"),
                       [.number(10), .number(20), .number(100), .number(200),
                        .number(30), .number(40), .number(300), .number(400)],
                       "CHOOSE khoi chi so ngang dang vung")
        // Khối 1x2: {1;2} x (K1:L1, M1:N1) -> 2x2.
        XCTAssertEqual(cse(e, "=CHOOSE({1;2},K1:L1,M1:N1)", "AA1:AB2"),
                       [.number(10), .number(20), .number(100), .number(200)],
                       "CHOOSE khoi 1x2: 2x2")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE({1;2},K1:L1,M1:N1))"), .number(330), "SUM CHOOSE khoi 1x2")
        // Qua LET/LAMBDA giữ nguyên.
        XCTAssertEqual(calc(e, "=LET(ix,C1:C2,SUM(CHOOSE(ix,K1:L2,M1:N2)))"), .number(1100), "CHOOSE khoi qua bien LET")
        XCTAssertEqual(calc(e, "=LAMBDA(ix,SUM(CHOOSE(ix,K1:L2,M1:N2)))(C1:C2)"), .number(1100), "CHOOSE khoi qua tham so LAMBDA")
    }

    func testChooseBlockRangesErrors() {
        let e = chooseBlockEngine()
        // Khối khác hình nhau -> #VALUE! cho cả lần gọi.
        XCTAssertEqual(calc(e, "=SUM(CHOOSE({1;2},K1:L2,B1:B3))"), .error("#VALUE!"), "CHOOSE khoi: nhanh 2x2 vs 3x1 lech hinh")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE({1;2},K1:L2,K1:L3))"), .error("#VALUE!"), "CHOOSE khoi: nhanh 2x2 vs 3x2 lech hinh")
        // Chỉ số vượt số nhánh -> #VALUE! lấp đầy khối đó.
        XCTAssertEqual(cse(e, "=CHOOSE(E1:E3,K1:L2,M1:N2)", "AA1:AB6"),
                       [.number(10), .number(20), .number(30), .number(40),
                        .error("#VALUE!"), .error("#VALUE!"), .error("#VALUE!"), .error("#VALUE!"),
                        .number(100), .number(200), .number(300), .number(400)],
                       "CHOOSE khoi: chi so 3 vuot 2 nhanh, khoi giua #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(E1:E3,K1:L2,M1:N2))"), .error("#VALUE!"), "SUM lan #VALUE! cua CHOOSE khoi vuot nhanh")
        // Chỉ số 0 -> #VALUE! lấp đầy khối đó.
        XCTAssertEqual(cse(e, "=CHOOSE({0;2},K1:L2,M1:N2)", "AA1:AB4"),
                       [.error("#VALUE!"), .error("#VALUE!"), .error("#VALUE!"), .error("#VALUE!"),
                        .number(100), .number(200), .number(300), .number(400)],
                       "CHOOSE khoi: chi so 0, khoi dau #VALUE!")
        // Chỉ số không phải số -> #VALUE! từng khối.
        XCTAssertEqual(cse(e, "=CHOOSE(F1:F2,K1:L2,M1:N2)", "AA1:AB4"),
                       [.error("#VALUE!"), .error("#VALUE!"), .error("#VALUE!"), .error("#VALUE!"),
                        .error("#VALUE!"), .error("#VALUE!"), .error("#VALUE!"), .error("#VALUE!")],
                       "CHOOSE khoi: chi so chu, moi khoi #VALUE!")
        // Chỉ số lỗi ở một ô chỉ lấp đầy khối đó (V1:V2 tránh đè khối K1:L2).
        let e2 = chooseBlockEngine()
        e2.setValue(.number(1), sheet: "Data", at: "V1")
        e2.setFormula("=1/0", sheet: "Data", at: "V2")
        XCTAssertEqual(cse(e2, "=CHOOSE(V1:V2,K1:L2,M1:N2)", "AA1:AB4"),
                       [.number(10), .number(20), .number(30), .number(40),
                        .error("#DIV/0!"), .error("#DIV/0!"), .error("#DIV/0!"), .error("#DIV/0!")],
                       "CHOOSE khoi: chi so loi chi lap day khoi do")
        // Lỗi trong khối chỉ lan khi khối đó được chọn, giữ đúng vị trí trong khối.
        XCTAssertEqual(cse(e, "=CHOOSE({1;2},T1:U2,M1:N2)", "AA1:AB4"),
                       [.error("#DIV/0!"), .number(200), .number(300), .number(400),
                        .number(100), .number(200), .number(300), .number(400)],
                       "CHOOSE khoi: o loi trong khoi duoc chon lan dung vi tri")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE({1;2},T1:U2,M1:N2))"), .error("#DIV/0!"), "SUM lan #DIV/0! cua khoi loi")
        XCTAssertEqual(cse(e, "=CHOOSE({2;2},T1:U2,M1:N2)", "AA1:AB4"),
                       [.number(100), .number(200), .number(300), .number(400),
                        .number(100), .number(200), .number(300), .number(400)],
                       "CHOOSE khoi: khoi loi khong duoc chon thi khong lan")
        // Chỉ số cắt phần lẻ về nguyên như đường vô hướng.
        XCTAssertEqual(cse(e, "=CHOOSE({1.9;2.1},K1:L2,M1:N2)", "AA1:AB4"),
                       [.number(10), .number(20), .number(30), .number(40),
                        .number(100), .number(200), .number(300), .number(400)],
                       "CHOOSE khoi: chi so cat phan le")
        // Sai số lượng đối số -> #VALUE! như đường vô hướng.
        XCTAssertEqual(calc(e, "=CHOOSE({1;2})"), .error("#VALUE!"), "CHOOSE khoi: thieu doi so")
    }

    func testChooseBlockRangesControls() {
        let e = chooseBlockEngine()
        // Đường vô hướng không hồi quy: chỉ số vô hướng + nhánh vùng trả nguyên vùng.
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(2,K1:L2,M1:N2))"), .number(1000), "CHOOSE vo huong: nhanh vung tra nguyen roi SUM")
        XCTAssertEqual(calc(e, "=ROWS(CHOOSE(1,K1:L2))"), .number(2), "CHOOSE vo huong: nhanh vung ROWS = 2")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,K1:L2))"), .number(100), "CHOOSE vo huong: nhanh vung SUM = 10+20+30+40")
        // Chỉ số là vùng 1 ô -> đường vô hướng như cũ.
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(Q1,K1:L2,M1:N2))"), .number(1000), "CHOOSE chi so 1 o: duong vo huong")
        // Chế độ từng phần tử lát 164 không hồi quy: khối cùng hình với
        // chỉ số thì lấy từng ô (không lồng khối).
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(C1:C3,B1:B3,D1:D3))"), .number(240), "CHOOSE chi so mang (lat 164): 10+200+30")
        XCTAssertEqual(cse(e, "=CHOOSE(C1:C3,B1:B3,D1:D3)", "AA1:AA3"),
                       [.number(10), .number(200), .number(30)], "CHOOSE chi so mang (lat 164): [10,200,30]")
        XCTAssertEqual(cse(e, "=CHOOSE(I1:J2,K1:L2,100)", "AA1:AB2"),
                       [.number(10), .number(100), .number(100), .number(40)], "CHOOSE chi so mang 2 chieu (lat 164): [10,100,100,40]")
        // Khối 2x2 cùng hình với chỉ số 2x2 -> từng phần tử, KHÔNG lồng khối
        // (như CHOOSE({1,2},B2:B8,A2:A8) lồng khối vì khối 7x1 khác hình
        // chỉ số 1x2; khối cùng hình thì một giá trị cho mỗi ô chỉ số).
        XCTAssertEqual(cse(e, "=CHOOSE(I1:J2,K1:L2,M1:N2)", "AA1:AB2"),
                       [.number(10), .number(200), .number(300), .number(40)],
                       "CHOOSE khoi cung hinh chi so 2 chieu: tung phan tu [[10,200],[300,40]]")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(I1:J2,K1:L2,M1:N2))"), .number(550), "SUM CHOOSE khoi cung hinh chi so 2 chieu")
    }

    // MARK: IFERROR/IFNA với giá trị đầu là mảng/vùng (M7 lát 165)

    private func ifErrorArrayEngine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        e.setValue(.number(10), sheet: "Data", at: "B1")
        e.setValue(.number(20), sheet: "Data", at: "B2")
        e.setValue(.number(30), sheet: "Data", at: "B3")
        e.setValue(.number(1), sheet: "Data", at: "C1")
        e.setValue(.number(2), sheet: "Data", at: "C2")
        e.setValue(.number(1), sheet: "Data", at: "C3")
        e.setValue(.number(100), sheet: "Data", at: "D1")
        e.setValue(.number(200), sheet: "Data", at: "D2")
        e.setValue(.number(300), sheet: "Data", at: "D3")
        e.setFormula("=1/0", sheet: "Data", at: "R1")
        e.setValue(.number(20), sheet: "Data", at: "R2")
        e.setValue(.number(30), sheet: "Data", at: "R3")
        e.setValue(.number(40), sheet: "Data", at: "S1")
        e.setValue(.number(50), sheet: "Data", at: "S2")
        e.setFormula("=NA()", sheet: "Data", at: "N1")
        e.setValue(.number(5), sheet: "Data", at: "N2")
        e.setFormula("=NA()", sheet: "Data", at: "N3")
        e.setValue(.number(7), sheet: "Data", at: "T1")
        e.setValue(.number(8), sheet: "Data", at: "T2")
        e.setValue(.number(9), sheet: "Data", at: "T3")
        e.setValue(.number(1), sheet: "Data", at: "U1")
        e.setValue(.number(2), sheet: "Data", at: "U2")
        e.setFormula("=1/0", sheet: "Data", at: "W1")
        e.setValue(.number(8), sheet: "Data", at: "W2")
        e.setValue(.number(9), sheet: "Data", at: "W3")
        e.setFormula("=1/0", sheet: "Data", at: "Q1")
        e.addSheet("S1"); e.addSheet("S2"); e.addSheet("S3")
        e.setValue(.number(10), sheet: "S1", at: "A1")
        e.setValue(.number(1), sheet: "S2", at: "A1")
        e.setValue(.number(100), sheet: "S3", at: "A1")
        return e
    }

    func testIfErrorArray() {
        let e = ifErrorArrayEngine()
        // Giá trị đầu là vùng có lỗi: từng ô lỗi lấy thay thế, ô lành giữ nguyên.
        XCTAssertEqual(cse(e, "=IFERROR(R1:R3,0)", "AA1:AA3"),
                       [.number(0), .number(20), .number(30)], "IFERROR mang: [0,20,30]")
        XCTAssertEqual(calc(e, "=SUM(IFERROR(R1:R3,0))"), .number(50), "SUM IFERROR mang: 0+20+30")
        // Thay thế là vùng cùng hình, lấy theo từng ô.
        XCTAssertEqual(cse(e, "=IFERROR(R1:R3,T1:T3)", "AA1:AA3"),
                       [.number(7), .number(20), .number(30)], "IFERROR mang, thay the vung: [7,20,30]")
        XCTAssertEqual(calc(e, "=SUM(IFERROR(R1:R3,T1:T3))"), .number(57), "SUM IFERROR mang, thay the vung")
        // IFNA chỉ bắt #N/A.
        XCTAssertEqual(cse(e, "=IFNA(N1:N3,0)", "AA1:AA3"),
                       [.number(0), .number(5), .number(0)], "IFNA mang: [0,5,0]")
        XCTAssertEqual(calc(e, "=SUM(IFNA(N1:N3,0))"), .number(5), "SUM IFNA mang: 5")
        XCTAssertEqual(cse(e, "=IFNA(N1:N3,T1:T3)", "AA1:AA3"),
                       [.number(7), .number(5), .number(9)], "IFNA mang, thay the vung: [7,5,9]")
        // Hai chiều: giá trị R1:S2, thay thế T1:U2.
        XCTAssertEqual(cse(e, "=IFERROR(R1:S2,T1:U2)", "AA1:AB2"),
                       [.number(7), .number(40), .number(20), .number(50)], "IFERROR mang 2 chieu: [7,40,20,50]")
        XCTAssertEqual(calc(e, "=SUM(IFERROR(R1:S2,T1:U2))"), .number(117), "SUM IFERROR mang 2 chieu")
        // Giá trị đầu vô hướng lỗi + thay thế là mảng → trả nguyên mảng.
        XCTAssertEqual(cse(e, "=IFERROR(1/0,T1:T3)", "AA1:AA3"),
                       [.number(7), .number(8), .number(9)], "IFERROR vo huong loi, thay the mang: [7,8,9]")
        XCTAssertEqual(calc(e, "=SUM(IFERROR(1/0,T1:T3))"), .number(24), "SUM IFERROR vo huong loi, thay the mang")
        XCTAssertEqual(calc(e, "=IFERROR(1/0,T1:T3)"), .number(7), "IFERROR vo huong loi o don lay goc tren-trai")
        XCTAssertEqual(calc(e, "=ROWS(IFERROR(1/0,T1:T3))"), .number(3), "ROWS cua IFERROR vo huong loi, thay the mang: 3")
        XCTAssertEqual(cse(e, "=IFNA(NA(),T1:T3)", "AA1:AA3"),
                       [.number(7), .number(8), .number(9)], "IFNA vo huong #N/A, thay the mang: [7,8,9]")
        XCTAssertEqual(calc(e, "=SUM(IFNA(NA(),T1:T3))"), .number(24), "SUM IFNA vo huong #N/A, thay the mang")
        // Giá trị đầu là hằng mảng (qua phép hai ngôi): từng ô lỗi lấy thay thế.
        XCTAssertEqual(calc(e, "=SUM(IFERROR(SEQUENCE(3)/0,5))"), .number(15), "SUM IFERROR hang mang loi: 5+5+5")
        // Qua LET/LAMBDA giữ nguyên.
        XCTAssertEqual(calc(e, "=LET(v,R1:R3,SUM(IFERROR(v,0)))"), .number(50), "IFERROR mang qua bien LET")
        XCTAssertEqual(calc(e, "=LAMBDA(v,SUM(IFERROR(v,0)))(R1:R3)"), .number(50), "IFERROR mang qua tham so LAMBDA")
    }

    func testIfErrorArrayErrors() {
        let e = ifErrorArrayEngine()
        // Thay thế sai hình → #VALUE! cho cả lần gọi.
        XCTAssertEqual(calc(e, "=SUM(IFERROR(R1:R3,T1:T2))"), .error("#VALUE!"), "IFERROR mang: thay the lech hinh")
        XCTAssertEqual(calc(e, "=SUM(IFNA(N1:N3,T1:T2))"), .error("#VALUE!"), "IFNA mang: thay the lech hinh")
        // IFNA không bắt #DIV/0!: lỗi đi qua nguyên vẹn từng ô.
        XCTAssertEqual(cse(e, "=IFNA(R1:R3,0)", "AA1:AA3"),
                       [.error("#DIV/0!"), .number(20), .number(30)], "IFNA mang: #DIV/0! khong duoc bat")
        XCTAssertEqual(calc(e, "=SUM(IFNA(R1:R3,0))"), .error("#DIV/0!"), "SUM IFNA mang: #DIV/0! lan ra")
        // Lỗi ở ô thay thế chỉ lan khi ô đó dùng thay thế.
        XCTAssertEqual(cse(e, "=IFERROR(R1:R3,W1:W3)", "AA1:AA3"),
                       [.error("#DIV/0!"), .number(20), .number(30)], "IFERROR mang: loi thay the chi lan khi duoc dung")
        XCTAssertEqual(cse(e, "=IFERROR(B1:B3,W1:W3)", "AA1:AA3"),
                       [.number(10), .number(20), .number(30)], "IFERROR mang: thay the loi khong duoc dung thi khong lan")
        // IFNA vô hướng + thay thế mảng: lỗi không phải #N/A → giữ lỗi, không lấy mảng.
        XCTAssertEqual(calc(e, "=SUM(IFNA(1/0,T1:T3))"), .error("#DIV/0!"), "IFNA vo huong #DIV/0!: khong lay thay the mang")
        // Sai số lượng đối số → #VALUE! như đường vô hướng.
        XCTAssertEqual(calc(e, "=IFERROR(R1:R3)"), .error("#VALUE!"), "IFERROR mang: thieu doi so")
        XCTAssertEqual(calc(e, "=IFERROR(R1:R3,0,1)"), .error("#VALUE!"), "IFERROR mang: thua doi so")
        // Tham chiếu 3D giữ đường vô hướng cũ: scalar() → #VALUE! (lát 108),
        // IFERROR bắt lỗi đó và trả thay thế, IFNA thì không bắt.
        XCTAssertEqual(calc(e, "=SUM(IFERROR(S1:S3!A1,0))"), .number(0), "IFERROR tren tham chieu 3D: bat #VALUE! tra 0")
        XCTAssertEqual(calc(e, "=SUM(IFNA(S1:S3!A1,0))"), .error("#VALUE!"), "IFNA tren tham chieu 3D: #VALUE! khong duoc bat")
    }

    func testIfErrorArrayControls() {
        let e = ifErrorArrayEngine()
        // Đường vô hướng không hồi quy.
        XCTAssertEqual(calc(e, "=IFERROR(1/0,99)"), .number(99), "IFERROR vo huong: loi lay thay the")
        XCTAssertEqual(calc(e, "=IFERROR(5,99)"), .number(5), "IFERROR vo huong: khong loi giu nguyen")
        XCTAssertEqual(calc(e, "=IFNA(NA(),99)"), .number(99), "IFNA vo huong: #N/A lay thay the")
        XCTAssertEqual(calc(e, "=IFNA(1/0,99)"), .error("#DIV/0!"), "IFNA vo huong: #DIV/0! khong duoc bat")
        XCTAssertEqual(calc(e, "=IFNA(5,99)"), .number(5), "IFNA vo huong: khong loi giu nguyen")
        // Giá trị đầu là vùng 1 ô → đường vô hướng như cũ.
        XCTAssertEqual(calc(e, "=IFERROR(Q1,0)"), .number(0), "IFERROR vung 1 o loi: duong vo huong")
        XCTAssertEqual(calc(e, "=SUM(IFERROR(Q1,T1:T3))"), .number(24), "IFERROR vung 1 o loi + thay the mang: SUM 24")
        // IF/IFS/SWITCH/CHOOSE nâng mảng (lát 160/162/164) không hồi quy.
        XCTAssertEqual(calc(e, "=SUM(IF(C1:C3>1,D1:D3,0))"), .number(200), "IF dieu kien mang (lat 160): chi o 2 lay 200")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(C1:C3,1,100,2,200,0))"), .number(400), "SWITCH khoa mang (lat 160): 100+200+100")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(C1:C3,B1:B3,D1:D3))"), .number(240), "CHOOSE chi so mang (lat 164): 10+200+30")
    }

    // MARK: M7 lát 166 — XLOOKUP if_not_found là mảng/vùng nâng theo từng phần tử

    private func xlookupFallbackArrayEngine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        // Bảng tra: khóa K1:K3, giá trị V1:V3.
        e.setValue(.number(1), sheet: "Data", at: "K1")
        e.setValue(.number(2), sheet: "Data", at: "K2")
        e.setValue(.number(3), sheet: "Data", at: "K3")
        e.setValue(.number(100), sheet: "Data", at: "V1")
        e.setValue(.number(200), sheet: "Data", at: "V2")
        e.setValue(.number(300), sheet: "Data", at: "V3")
        // Khóa tra cứu: 2 thấy → 200, 9 trượt → thay thế, 1 thấy → 100.
        e.setValue(.number(2), sheet: "Data", at: "L1")
        e.setValue(.number(9), sheet: "Data", at: "L2")
        e.setValue(.number(1), sheet: "Data", at: "L3")
        // Thay thế theo từng ô.
        e.setValue(.number(7), sheet: "Data", at: "T1")
        e.setValue(.number(8), sheet: "Data", at: "T2")
        e.setValue(.number(9), sheet: "Data", at: "T3")
        e.setValue(.number(10), sheet: "Data", at: "U1")
        e.setValue(.number(11), sheet: "Data", at: "U2")
        e.setValue(.number(12), sheet: "Data", at: "U3")
        // Thay thế có lỗi ở ô 1 (chỉ lan khi ô đó trượt).
        e.setFormula("=1/0", sheet: "Data", at: "W1")
        e.setValue(.number(8), sheet: "Data", at: "W2")
        e.setValue(.number(9), sheet: "Data", at: "W3")
        // Tràn làm thay thế: S1# = [7,8,9].
        e.setFormula("=SEQUENCE(3,1,7,1)", sheet: "Data", at: "S1")
        // Khóa tra cứu 2 chiều P1:Q2.
        e.setValue(.number(2), sheet: "Data", at: "P1")
        e.setValue(.number(9), sheet: "Data", at: "Q1")
        e.setValue(.number(1), sheet: "Data", at: "P2")
        e.setValue(.number(3), sheet: "Data", at: "Q2")
        // Khóa tra cứu có lỗi ở ô giữa.
        e.setValue(.number(2), sheet: "Data", at: "M1")
        e.setFormula("=1/0", sheet: "Data", at: "M2")
        e.setValue(.number(1), sheet: "Data", at: "M3")
        return e
    }

    func testXlookupFallbackArray() {
        let e = xlookupFallbackArrayEngine()
        // Khóa tra cứu là vùng: mỗi ô trượt lấy ô tương ứng của thay thế.
        XCTAssertEqual(cse(e, "=XLOOKUP(L1:L3,K1:K3,V1:V3,T1:T3)", "AA1:AA3"),
                       [.number(200), .number(8), .number(100)], "XLOOKUP khoa mang + thay the vung: [200,8,100]")
        XCTAssertEqual(calc(e, "=SUM(XLOOKUP(L1:L3,K1:K3,V1:V3,T1:T3))"), .number(308), "SUM XLOOKUP khoa mang + thay the vung")
        // Thay thế vô hướng phát cho mọi ô trượt (đã xanh từ liftLookup, khóa lại).
        XCTAssertEqual(cse(e, "=XLOOKUP(L1:L3,K1:K3,V1:V3,0)", "AA1:AA3"),
                       [.number(200), .number(0), .number(100)], "XLOOKUP khoa mang + thay the vo huong: [200,0,100]")
        XCTAssertEqual(calc(e, "=SUM(XLOOKUP(L1:L3,K1:K3,V1:V3,0))"), .number(300), "SUM XLOOKUP khoa mang + thay the vo huong")
        // Thay thế là hằng mảng.
        XCTAssertEqual(cse(e, "=XLOOKUP(L1:L3,K1:K3,V1:V3,{7;8;9})", "AA1:AA3"),
                       [.number(200), .number(8), .number(100)], "XLOOKUP khoa mang + thay the hang mang: [200,8,100]")
        // Thay thế là tràn.
        XCTAssertEqual(cse(e, "=XLOOKUP(L1:L3,K1:K3,V1:V3,S1#)", "AA1:AA3"),
                       [.number(200), .number(8), .number(100)], "XLOOKUP khoa mang + thay the tran: [200,8,100]")
        // Tất cả trượt → toàn thay thế; tất cả thấy → thay thế không dùng.
        XCTAssertEqual(calc(e, "=SUM(XLOOKUP({9;8;7},K1:K3,V1:V3,T1:T3))"), .number(24), "SUM XLOOKUP tat ca truot: 7+8+9")
        XCTAssertEqual(calc(e, "=SUM(XLOOKUP({1;2;3},K1:K3,V1:V3,T1:T3))"), .number(600), "SUM XLOOKUP tat ca thay: 100+200+300")
        // Ô đơn lấy góc trên-trái; ROWS = 3.
        XCTAssertEqual(calc(e, "=XLOOKUP(L1:L3,K1:K3,V1:V3,T1:T3)"), .number(200), "XLOOKUP khoa mang o don lay goc tren-trai")
        XCTAssertEqual(calc(e, "=ROWS(XLOOKUP(L1:L3,K1:K3,V1:V3,T1:T3))"), .number(3), "ROWS cua XLOOKUP khoa mang + thay the vung: 3")
        // Hai chiều.
        XCTAssertEqual(cse(e, "=XLOOKUP(P1:Q2,K1:K3,V1:V3,T1:U2)", "AA1:AB2"),
                       [.number(200), .number(10), .number(100), .number(300)], "XLOOKUP khoa mang 2 chieu: [200,10,100,300]")
        XCTAssertEqual(calc(e, "=SUM(XLOOKUP(P1:Q2,K1:K3,V1:V3,T1:U2))"), .number(610), "SUM XLOOKUP khoa mang 2 chieu")
        // match_mode -1 (khớp chính xác hoặc nhỏ hơn gần nhất): 9 → 3 → 300, không dùng thay thế.
        XCTAssertEqual(calc(e, "=SUM(XLOOKUP(L1:L3,K1:K3,V1:V3,T1:T3,-1))"), .number(600), "SUM XLOOKUP match_mode -1: 200+300+100")
        // Qua LET/LAMBDA giữ nguyên.
        XCTAssertEqual(calc(e, "=LET(v,L1:L3,SUM(XLOOKUP(v,K1:K3,V1:V3,T1:T3)))"), .number(308), "XLOOKUP khoa mang + thay the vung qua bien LET")
        XCTAssertEqual(calc(e, "=LAMBDA(v,SUM(XLOOKUP(v,K1:K3,V1:V3,T1:T3)))(L1:L3)"), .number(308), "XLOOKUP khoa mang + thay the vung qua tham so LAMBDA")
    }

    func testXlookupFallbackArrayErrors() {
        let e = xlookupFallbackArrayEngine()
        // Thay thế sai hình → #VALUE! cho cả lần gọi.
        XCTAssertEqual(calc(e, "=SUM(XLOOKUP(L1:L3,K1:K3,V1:V3,T1:T2))"), .error("#VALUE!"), "XLOOKUP khoa mang: thay the lech hinh")
        XCTAssertEqual(calc(e, "=SUM(XLOOKUP(L1:L3,K1:K3,V1:V3,T1:U3))"), .error("#VALUE!"), "XLOOKUP khoa mang: thay the 3x2 lech hinh")
        // Lỗi ở ô thay thế chỉ lan khi ô đó trượt: ô 1 thấy nên W1 lỗi không lan.
        XCTAssertEqual(cse(e, "=XLOOKUP(L1:L3,K1:K3,V1:V3,W1:W3)", "AA1:AA3"),
                       [.number(200), .number(8), .number(100)], "XLOOKUP thay the co loi o o khong dung: [200,8,100]")
        // Ô trượt lấy đúng ô thay thế lỗi → #DIV/0! chỉ ô đó.
        XCTAssertEqual(cse(e, "=XLOOKUP({9;2;1},K1:K3,V1:V3,W1:W3)", "AA1:AA3"),
                       [.error("#DIV/0!"), .number(200), .number(100)], "XLOOKUP o truot lay thay the loi: [#DIV/0!,200,100]")
        XCTAssertEqual(calc(e, "=SUM(XLOOKUP({9;2;1},K1:K3,V1:V3,W1:W3))"), .error("#DIV/0!"), "SUM XLOOKUP o truot lay thay the loi lan #DIV/0!")
        // Lỗi ở khóa tra cứu lan cho ô đó.
        XCTAssertEqual(calc(e, "=SUM(XLOOKUP(M1:M3,K1:K3,V1:V3,T1:T3))"), .error("#DIV/0!"), "SUM XLOOKUP khoa loi lan #DIV/0!")
        // Sai số lượng đối số → #VALUE! như đường vô hướng.
        XCTAssertEqual(calc(e, "=SUM(XLOOKUP(L1:L3,K1:K3))"), .error("#VALUE!"), "XLOOKUP khoa mang thieu doi so")
    }

    func testXlookupScalarFallbackArray() {
        let e = xlookupFallbackArrayEngine()
        // Khóa vô hướng trượt + thay thế là mảng → trả nguyên mảng thay thế.
        XCTAssertEqual(cse(e, "=XLOOKUP(9,K1:K3,V1:V3,T1:T3)", "AA1:AA3"),
                       [.number(7), .number(8), .number(9)], "XLOOKUP vo huong truot, thay the mang: [7,8,9]")
        XCTAssertEqual(calc(e, "=SUM(XLOOKUP(9,K1:K3,V1:V3,T1:T3))"), .number(24), "SUM XLOOKUP vo huong truot, thay the mang")
        XCTAssertEqual(calc(e, "=XLOOKUP(9,K1:K3,V1:V3,T1:T3)"), .number(7), "XLOOKUP vo huong truot o don lay goc tren-trai")
        XCTAssertEqual(calc(e, "=ROWS(XLOOKUP(9,K1:K3,V1:V3,T1:T3))"), .number(3), "ROWS cua XLOOKUP vo huong truot, thay the mang: 3")
        // Thay thế là tràn.
        XCTAssertEqual(cse(e, "=XLOOKUP(9,K1:K3,V1:V3,S1#)", "AA1:AA3"),
                       [.number(7), .number(8), .number(9)], "XLOOKUP vo huong truot, thay the tran: [7,8,9]")
        // Khóa vô hướng thấy → giá trị thường, thay thế mảng không dùng.
        XCTAssertEqual(calc(e, "=XLOOKUP(2,K1:K3,V1:V3,T1:T3)"), .number(200), "XLOOKUP vo huong thay: 200")
        XCTAssertEqual(calc(e, "=ROWS(XLOOKUP(2,K1:K3,V1:V3,T1:T3))"), .error("#VALUE!"), "ROWS cua XLOOKUP vo huong thay: vo huong nen ROWS #VALUE! nhu Excel")
        // Qua LET giữ nguyên.
        XCTAssertEqual(calc(e, "=LET(k,9,SUM(XLOOKUP(k,K1:K3,V1:V3,T1:T3)))"), .number(24), "XLOOKUP vo huong truot, thay the mang qua bien LET")
    }

    func testXlookupFallbackArrayControls() {
        let e = xlookupFallbackArrayEngine()
        // Đường vô hướng không hồi quy.
        XCTAssertEqual(calc(e, "=XLOOKUP(2,K1:K3,V1:V3)"), .number(200), "XLOOKUP vo huong: 2 → 200")
        XCTAssertEqual(calc(e, "=XLOOKUP(9,K1:K3,V1:V3,\"none\")"), .string("none"), "XLOOKUP vo huong khong thay + if_not_found")
        XCTAssertEqual(calc(e, "=XMATCH(2,K1:K3)"), .number(2), "XMATCH vo huong: 2 o vi tri 2")
        XCTAssertEqual(calc(e, "=XMATCH(9,K1:K3)"), .error("#N/A"), "XMATCH vo huong khong thay")
        // Nâng khóa đã có (lát 97) không hồi quy: khóa mảng + thay thế vô hướng.
        XCTAssertEqual(calc(e, "=SUM(XLOOKUP(L1:L3,K1:K3,V1:V3,0))"), .number(300), "XLOOKUP khoa mang (lat 97): 200+0+100")
        // IFERROR nâng mảng (lát 165) không hồi quy.
        XCTAssertEqual(calc(e, "=SUM(IFERROR(1/0,T1:T3))"), .number(24), "IFERROR vo huong loi + thay the mang (lat 165): 7+8+9")
    }

    // MARK: - M7 lát 167: VLOOKUP/HLOOKUP với chỉ số cột/hàng là mảng/vùng

    private func vlookupColIndexArrayEngine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        // Bảng A1:C3: khóa 1,2,3; cột B 10,20,30; cột C 100,200,300.
        e.setValue(.number(1), sheet: "Data", at: "A1")
        e.setValue(.number(2), sheet: "Data", at: "A2")
        e.setValue(.number(3), sheet: "Data", at: "A3")
        e.setValue(.number(10), sheet: "Data", at: "B1")
        e.setValue(.number(20), sheet: "Data", at: "B2")
        e.setValue(.number(30), sheet: "Data", at: "B3")
        e.setValue(.number(100), sheet: "Data", at: "C1")
        e.setValue(.number(200), sheet: "Data", at: "C2")
        e.setValue(.number(300), sheet: "Data", at: "C3")
        // Chỉ số cột/hàng dạng vùng.
        e.setValue(.number(2), sheet: "Data", at: "E1")
        e.setValue(.number(3), sheet: "Data", at: "E2")
        e.setValue(.number(2), sheet: "Data", at: "E4")
        e.setValue(.number(3), sheet: "Data", at: "E5")
        // Chỉ số cột có lỗi ở ô 1.
        e.setFormula("=1/0", sheet: "Data", at: "W1")
        e.setValue(.number(3), sheet: "Data", at: "W2")
        // Chỉ số hàng dạng vùng (lát 168): G1:G2 = {1;2}.
        e.setValue(.number(1), sheet: "Data", at: "G1")
        e.setValue(.number(2), sheet: "Data", at: "G2")
        // Chỉ số hàng 2 chiều dạng vùng (lát 169): G1:H2 = {1,3;2,1}.
        e.setValue(.number(3), sheet: "Data", at: "H1")
        e.setValue(.number(1), sheet: "Data", at: "H2")
        // Chỉ số hàng 2 chiều có lỗi ở ô góc (lát 169): X1:Y2 = {#DIV/0!,3;2,1}.
        e.setFormula("=1/0", sheet: "Data", at: "X1")
        e.setValue(.number(2), sheet: "Data", at: "X2")
        e.setValue(.number(3), sheet: "Data", at: "Y1")
        e.setValue(.number(1), sheet: "Data", at: "Y2")
        // Bảng ngang cho HLOOKUP: hàng 5 khóa 1,2,3; hàng 6: 10,20,30; hàng 7: 100,200,300.
        e.setValue(.number(1), sheet: "Data", at: "A5")
        e.setValue(.number(2), sheet: "Data", at: "B5")
        e.setValue(.number(3), sheet: "Data", at: "C5")
        e.setValue(.number(10), sheet: "Data", at: "A6")
        e.setValue(.number(20), sheet: "Data", at: "B6")
        e.setValue(.number(30), sheet: "Data", at: "C6")
        e.setValue(.number(100), sheet: "Data", at: "A7")
        e.setValue(.number(200), sheet: "Data", at: "B7")
        e.setValue(.number(300), sheet: "Data", at: "C7")
        // Tràn làm chỉ số cột: S1# = [2,3].
        e.setFormula("=SEQUENCE(2,1,2,1)", sheet: "Data", at: "S1")
        return e
    }

    func testVlookupColIndexArray() {
        let e = vlookupColIndexArrayEngine()
        // Chỉ số cột là hằng mảng ngang.
        XCTAssertEqual(cse(e, "=VLOOKUP(2,A1:C3,{2,3},FALSE)", "AA1:AB1"),
                       [.number(20), .number(200)], "VLOOKUP chi so cot hang mang: [20,200]")
        XCTAssertEqual(calc(e, "=SUM(VLOOKUP(2,A1:C3,{2,3},FALSE))"), .number(220), "SUM VLOOKUP chi so cot hang mang")
        // Chỉ số cột là vùng dọc.
        XCTAssertEqual(cse(e, "=VLOOKUP(2,A1:C3,E1:E2,FALSE)", "AA1:AA2"),
                       [.number(20), .number(200)], "VLOOKUP chi so cot vung doc: [20,200]")
        XCTAssertEqual(calc(e, "=SUM(VLOOKUP(2,A1:C3,E1:E2,FALSE))"), .number(220), "SUM VLOOKUP chi so cot vung ngoai CSE")
        // Chỉ số cột là tràn.
        XCTAssertEqual(calc(e, "=SUM(VLOOKUP(2,A1:C3,S1#,FALSE))"), .number(220), "SUM VLOOKUP chi so cot tran")
        // Chỉ số cột 2 chiều.
        XCTAssertEqual(cse(e, "=VLOOKUP(2,A1:C3,{2,3;3,2},FALSE)", "AA1:AB2"),
                       [.number(20), .number(200), .number(200), .number(20)], "VLOOKUP chi so cot mang 2x2")
        XCTAssertEqual(calc(e, "=SUM(VLOOKUP(2,A1:C3,{2,3;3,2},FALSE))"), .number(440), "SUM VLOOKUP chi so cot mang 2x2")
        // Ô đơn lấy góc trên-trái; ROWS/COLUMNS theo hình chỉ số cột.
        XCTAssertEqual(calc(e, "=VLOOKUP(2,A1:C3,{2,3},FALSE)"), .number(20), "VLOOKUP chi so cot mang o don")
        XCTAssertEqual(calc(e, "=ROWS(VLOOKUP(2,A1:C3,{2,3},FALSE))"), .number(1), "ROWS VLOOKUP chi so cot mang ngang")
        XCTAssertEqual(calc(e, "=COLUMNS(VLOOKUP(2,A1:C3,{2,3},FALSE))"), .number(2), "COLUMNS VLOOKUP chi so cot mang ngang")
        // Qua LET/LAMBDA giữ nguyên.
        XCTAssertEqual(calc(e, "=LET(c,{2,3},SUM(VLOOKUP(2,A1:C3,c,FALSE)))"), .number(220), "VLOOKUP chi so cot mang qua LET")
        XCTAssertEqual(calc(e, "=LAMBDA(c,SUM(VLOOKUP(2,A1:C3,c,FALSE)))({2,3})"), .number(220), "VLOOKUP chi so cot mang qua LAMBDA")
        // HLOOKUP: chỉ số hàng là hằng mảng dọc / vùng dọc.
        XCTAssertEqual(cse(e, "=HLOOKUP(2,A5:C7,{2;3},FALSE)", "AA1:AA2"),
                       [.number(20), .number(200)], "HLOOKUP chi so hang hang mang: [20,200]")
        XCTAssertEqual(calc(e, "=SUM(HLOOKUP(2,A5:C7,{2;3},FALSE))"), .number(220), "SUM HLOOKUP chi so hang hang mang")
        XCTAssertEqual(cse(e, "=HLOOKUP(2,A5:C7,E4:E5,FALSE)", "AA1:AA2"),
                       [.number(20), .number(200)], "HLOOKUP chi so hang vung doc: [20,200]")
        XCTAssertEqual(calc(e, "=SUM(HLOOKUP(2,A5:C7,E4:E5,FALSE))"), .number(220), "SUM HLOOKUP chi so hang vung ngoai CSE")
        XCTAssertEqual(calc(e, "=ROWS(HLOOKUP(2,A5:C7,{2;3},FALSE))"), .number(2), "ROWS HLOOKUP chi so hang mang doc")
        XCTAssertEqual(calc(e, "=HLOOKUP(2,A5:C7,{2;3},FALSE)"), .number(20), "HLOOKUP chi so hang mang o don")
    }

    func testVlookupColIndexArrayErrors() {
        let e = vlookupColIndexArrayEngine()
        // Khóa mảng + chỉ số cột mảng KHÁC hình -> #VALUE! cho cả lần gọi
        // (giới hạn đã biết: chưa hỗ trợ tràn lồng nhau / tràn 2D từ hai lưới 1D).
        XCTAssertEqual(calc(e, "=SUM(VLOOKUP({1;2},A1:C3,{2,3},FALSE))"), .error("#VALUE!"), "SUM VLOOKUP khoa+chi so cot lech hinh")
        // Khóa mảng + chỉ số cột mảng CÙNG hình -> ghép từng phần tử.
        XCTAssertEqual(cse(e, "=VLOOKUP({1;2},A1:C3,E1:E2,FALSE)", "AA1:AA2"),
                       [.number(10), .number(200)], "VLOOKUP khoa+chi so cot cung hinh: [10,200]")
        XCTAssertEqual(calc(e, "=SUM(VLOOKUP({1;2},A1:C3,E1:E2,FALSE))"), .number(210), "SUM VLOOKUP khoa+chi so cot cung hinh")
        // Chỉ số cột 0 -> #VALUE! từng ô; vượt bảng -> #REF! từng ô.
        XCTAssertEqual(calc(e, "=SUM(VLOOKUP(2,A1:C3,{0,3},FALSE))"), .error("#VALUE!"), "SUM VLOOKUP chi so cot 0")
        XCTAssertEqual(calc(e, "=SUM(VLOOKUP(2,A1:C3,{2,4},FALSE))"), .error("#REF!"), "SUM VLOOKUP chi so cot vuot bang")
        XCTAssertEqual(cse(e, "=VLOOKUP(2,A1:C3,{2,4},FALSE)", "AA1:AB1"),
                       [.number(20), .error("#REF!")], "VLOOKUP chi so cot vuot bang tung o: [20,#REF!]")
        // Lỗi ở ô chỉ số cột chỉ lan cho ô đó.
        XCTAssertEqual(cse(e, "=VLOOKUP(2,A1:C3,W1:W2,FALSE)", "AA1:AA2"),
                       [.error("#DIV/0!"), .number(200)], "VLOOKUP chi so cot loi tung o: [#DIV/0!,200]")
        XCTAssertEqual(calc(e, "=SUM(VLOOKUP(2,A1:C3,W1:W2,FALSE))"), .error("#DIV/0!"), "SUM VLOOKUP chi so cot loi lan #DIV/0!")
        // Khóa trượt + chỉ số cột mảng -> #N/A.
        XCTAssertEqual(calc(e, "=SUM(VLOOKUP(9,A1:C3,{2,3},FALSE))"), .error("#N/A"), "SUM VLOOKUP khoa truot chi so cot mang")
        // Sai số lượng đối số -> #VALUE! như đường vô hướng.
        XCTAssertEqual(calc(e, "=SUM(VLOOKUP(2,A1:C3))"), .error("#VALUE!"), "VLOOKUP chi so cot mang thieu doi so")
        // M7 lát 168: INDEX hàng+cột đều mảng, ngoài CSE -> tràn 2D lồng nhau
        // (outer product) — xem testIndexRowColArrayOuterProduct.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},{1,2}))"), .number(33), "SUM INDEX hang+cot mang ngoai CSE (lat 168): 1+10+2+20")
    }

    func testVlookupColIndexArrayControls() {
        let e = vlookupColIndexArrayEngine()
        // Đường vô hướng không hồi quy.
        XCTAssertEqual(calc(e, "=VLOOKUP(2,A1:C3,2,FALSE)"), .number(20), "VLOOKUP vo huong: 2 -> 20")
        XCTAssertEqual(calc(e, "=VLOOKUP(2,A1:C3,3,FALSE)"), .number(200), "VLOOKUP vo huong cot 3: 2 -> 200")
        XCTAssertEqual(calc(e, "=HLOOKUP(2,A5:C7,2,FALSE)"), .number(20), "HLOOKUP vo huong: 2 -> 20")
        // Nâng khóa đã có (lát 97) không hồi quy: khóa mảng + chỉ số cột vô hướng.
        XCTAssertEqual(calc(e, "=SUM(VLOOKUP({1;2},A1:C3,2,FALSE))"), .number(30), "VLOOKUP khoa mang (lat 97): 10+20")
        XCTAssertEqual(calc(e, "=SUM(MATCH({2;3},A1:A3,0))"), .number(5), "MATCH khoa mang (lat 97): 2+3")
        XCTAssertEqual(calc(e, "=SUM(XMATCH({2;3},A1:A3))"), .number(5), "XMATCH khoa mang (lat 97): 2+3")
        // INDEX hàng/cột mảng đơn đã xanh (lát 97) không hồi quy.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},1))"), .number(3), "INDEX hang mang (lat 97): 1+2")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,1,{1,2}))"), .number(11), "INDEX cot mang (lat 97): 1+10")
    }

    // MARK: - M7 lát 168: INDEX với hàng + cột đều là mảng/vùng (tràn 2D lồng nhau)

    func testIndexRowColArrayOuterProduct() {
        let e = vlookupColIndexArrayEngine()
        // Tràn 2D: hàng {1;2} × cột {1,2} -> [[1,10],[2,20]] (outer product,
        // như Excel 365). LibreOffice ghép từng phần tử khi hai lưới cùng
        // hình (SUM 13.9) — engine theo Excel (probe-lat168: LO 36.5 cho ca
        // lệch hình, khớp outer product; ca cùng hình LO 13.9).
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{1;2},{1,2})", "AA1:AB2"),
                       [.number(1), .number(10), .number(2), .number(20)], "INDEX hang+cot mang tran 2x2")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},{1,2}))"), .number(33), "SUM INDEX hang+cot mang: 1+10+2+20")
        XCTAssertEqual(calc(e, "=ROWS(INDEX(A1:C3,{1;2},{1,2}))"), .number(2), "ROWS INDEX tran 2D")
        XCTAssertEqual(calc(e, "=COLUMNS(INDEX(A1:C3,{1;2},{1,2}))"), .number(2), "COLUMNS INDEX tran 2D")
        XCTAssertEqual(calc(e, "=INDEX(A1:C3,{1;2},{1,2})"), .number(1), "INDEX tran 2D o don: goc tren-trai")
        // Cùng hình dọc {1;2} x {1;2}: ngoài CSE là outer product (SUM 33);
        // trong CSE, mỗi mảng ánh xạ theo trục của nó (hàng theo hàng,
        // cột theo hàng vì cả hai đều dọc) nên ô (0,1) lấy (hàng 1, cột 1)
        // = 1 và ô (1,0) lấy (hàng 2, cột 2) = 20 — quy ước CSE có sẵn.
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{1;2},{1;2})", "AA1:AB2"),
                       [.number(1), .number(1), .number(20), .number(20)], "INDEX hang+cot cung hinh doc trong CSE: [1,1,20,20]")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},{1;2}))"), .number(33), "SUM INDEX cung hinh doc")
        // Ngang x ngang trong CSE cũng ghép theo trục: [1,20,1,20].
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{1,2},{1,2})", "AA1:AB2"),
                       [.number(1), .number(20), .number(1), .number(20)], "INDEX hang+cot cung hinh ngang trong CSE: [1,20,1,20]")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1,2},{1,2}))"), .number(33), "SUM INDEX cung hinh ngang")
        // Thứ tự phần tử được giữ: hàng {2;1} x cột {2,1}.
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{2;1},{2,1})", "AA1:AB2"),
                       [.number(20), .number(2), .number(10), .number(1)], "INDEX hang+cot dao thu tu: [20,2,10,1]")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{2;1},{2,1}))"), .number(33), "SUM INDEX dao thu tu")
        // Chỉ số lặp: cột {1,1}.
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{1;2},{1,1})", "AA1:AB2"),
                       [.number(1), .number(1), .number(2), .number(2)], "INDEX cot lap: [1,1,2,2]")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},{1,1}))"), .number(6), "SUM INDEX cot lap")
        // 3 cột: {1;2} x {1,2,3} -> [[1,10,100],[2,20,200]].
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{1;2},{1,2,3})", "AA1:AC2"),
                       [.number(1), .number(10), .number(100), .number(2), .number(20), .number(200)], "INDEX 2 hang x 3 cot")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},{1,2,3}))"), .number(333), "SUM INDEX 2x3")
        // Chỉ số hàng/cột dạng vùng.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,G1:G2,{1,2}))"), .number(33), "SUM INDEX hang vung + cot mang")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},E1:E2))"), .number(330), "SUM INDEX hang mang + cot vung: 10+100+20+200")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,G1:G2,E1:E2))"), .number(330), "SUM INDEX hang vung + cot vung")
        // Chỉ số là tràn: hàng S1# = [2,3], cột SEQUENCE ngang.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,S1#,{1,2}))"), .number(55), "SUM INDEX hang tran + cot mang: 2+20+3+30")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},SEQUENCE(1,2,1,1)))"), .number(33), "SUM INDEX hang mang + cot tran")
        // Qua LET/LAMBDA giữ nguyên.
        XCTAssertEqual(calc(e, "=LET(r,{1;2},SUM(INDEX(A1:C3,r,{1,2})))"), .number(33), "INDEX tran 2D qua LET")
        XCTAssertEqual(calc(e, "=LAMBDA(r,c,SUM(INDEX(A1:C3,r,c)))({1;2},{1,2})"), .number(33), "INDEX tran 2D qua LAMBDA")
        // Hằng mảng làm bảng (không phải tham chiếu) cũng tràn 2D.
        XCTAssertEqual(calc(e, "=SUM(INDEX({1,2;3,4},{1;2},{1,2}))"), .number(10), "SUM INDEX hang mang tren hang 2D")
    }

    func testIndexRowColArrayOuterProductErrors() {
        let e = vlookupColIndexArrayEngine()
        // Hàng vượt bảng -> #REF! từng ô.
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{1;4},{1,2})", "AA1:AB2"),
                       [.number(1), .number(10), .error("#REF!"), .error("#REF!")], "INDEX hang vuot bang tung o")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;4},{1,2}))"), .error("#REF!"), "SUM INDEX hang vuot bang")
        // Cột vượt bảng -> #REF! từng ô.
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{1;2},{1,4})", "AA1:AB2"),
                       [.number(1), .error("#REF!"), .number(2), .error("#REF!")], "INDEX cot vuot bang tung o")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},{1,4}))"), .error("#REF!"), "SUM INDEX cot vuot bang")
        // Chỉ số 0 trong CSE: INDEX(...,0,c) trả cả cột, ô CSE lấy góc
        // trên-trái của kết quả đó (quy ước có sẵn); ngoài CSE (SUM) thì
        // khối 0 mở rộng vào lưới (M7 lát 170 — xem testIndexZero*).
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{0;2},{1,2})", "AA1:AB2"),
                       [.number(1), .number(10), .number(2), .number(20)], "INDEX hang 0 trong CSE: goc tren-trai")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{0;2},{1,2}))"), .number(88), "SUM INDEX hang 0 (lat 170): 66+22")
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{1;2},{0,2})", "AA1:AB2"),
                       [.number(1), .number(10), .number(2), .number(20)], "INDEX cot 0 trong CSE: goc tren-trai")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},{0,2}))"), .number(363), "SUM INDEX cot 0 (lat 170): 121+242")
        // Lỗi ở ô chỉ số chỉ lan cho ô đó.
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,W1:W2,{1,2})", "AA1:AB2"),
                       [.error("#DIV/0!"), .error("#DIV/0!"), .number(3), .number(30)], "INDEX hang loi tung o")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,W1:W2,{1,2}))"), .error("#DIV/0!"), "SUM INDEX hang loi lan #DIV/0!")
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{1;2},W1:W2)", "AA1:AB2"),
                       [.error("#DIV/0!"), .error("#DIV/0!"), .number(200), .number(200)], "INDEX cot loi tung o")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},W1:W2))"), .error("#DIV/0!"), "SUM INDEX cot loi lan #DIV/0!")
        // M7 lát 169: chỉ số 2 chiều đã hỗ trợ — trải phẳng theo thứ tự
        // hàng rồi tràn 2D lồng nhau (xem testIndex2DIndexOuterProduct).
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1,2;3,1},{1,2}))"), .number(77), "SUM INDEX hang 2D (lat 169): 1+10+2+20+3+30+1+10")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},{1,2;2,1}))"), .number(66), "SUM INDEX cot 2D (lat 169): 1+10+10+1+2+20+20+2")
        // Chỉ số âm -> #VALUE! từng ô; chỉ số chữ -> #VALUE! từng ô.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{-1;2},{1,2}))"), .error("#VALUE!"), "SUM INDEX hang am")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{\"a\";2},{1,2}))"), .error("#VALUE!"), "SUM INDEX hang chu")
        // Chỉ số lẻ cắt về nguyên (đường vô hướng).
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1.9;2},{1,2}))"), .number(33), "SUM INDEX hang le cat nguyen")
    }

    func testIndexRowColArrayOuterProductControls() {
        let e = vlookupColIndexArrayEngine()
        // Đường vô hướng không hồi quy.
        XCTAssertEqual(calc(e, "=INDEX(A1:C3,2,2)"), .number(20), "INDEX vo huong: 2,2 -> 20")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,2))"), .number(222), "SUM INDEX 2 doi so vo huong: ca hang 2")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,0,2))"), .number(60), "SUM INDEX hang 0 vo huong: ca cot 2")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,2,0))"), .number(222), "SUM INDEX cot 0 vo huong: ca hang 2")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,2,{1,2}))"), .number(22), "INDEX cot mang mot hang (lat 97): 2+20")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},2))"), .number(30), "INDEX hang mang mot cot (lat 97): 10+20")
    }

    // MARK: - M7 lát 169: INDEX với chỉ số 2 chiều (trải phẳng rồi tràn 2D lồng nhau)

    func testIndex2DIndexOuterProduct() {
        let e = vlookupColIndexArrayEngine()
        // Hàng 2D {1,2;3,1} trải phẳng [1,2,3,1] × cột {1,2} -> 4×2
        // (ánh xạ hàng -> hàng kết quả, cột -> cột kết quả, không phụ thuộc
        // hướng của mảng chỉ số — như lát 168; LibreOffice ghép từng phần
        // tử khi hai lưới cùng hình, engine theo Excel). Lưới tràn xác minh
        // qua SUM + ROWS/COLUMNS + ô đơn + INDEX lồng ghim từng ô; CSE có
        // quy ước lấy mẫu riêng (xem testIndex2DIndexSingleControls).
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1,2;3,1},{1,2}))"), .number(77), "SUM INDEX hang 2D")
        XCTAssertEqual(calc(e, "=ROWS(INDEX(A1:C3,{1,2;3,1},{1,2}))"), .number(4), "ROWS INDEX hang 2D")
        XCTAssertEqual(calc(e, "=COLUMNS(INDEX(A1:C3,{1,2;3,1},{1,2}))"), .number(2), "COLUMNS INDEX hang 2D")
        XCTAssertEqual(calc(e, "=INDEX(A1:C3,{1,2;3,1},{1,2})"), .number(1), "INDEX hang 2D o don: goc tren-trai")
        XCTAssertEqual(calc(e, "=INDEX(INDEX(A1:C3,{1,2;3,1},{1,2}),3,2)"), .number(30), "INDEX long ghim o (3,2) tran 4x2")
        XCTAssertEqual(calc(e, "=INDEX(INDEX(A1:C3,{1,2;3,1},{1,2}),4,1)"), .number(1), "INDEX long ghim o (4,1) tran 4x2")
        // Cột 2D {1,2;2,1} trải phẳng [1,2,2,1] × hàng {1;2} -> 2×4.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},{1,2;2,1}))"), .number(66), "SUM INDEX cot 2D")
        XCTAssertEqual(calc(e, "=ROWS(INDEX(A1:C3,{1;2},{1,2;2,1}))"), .number(2), "ROWS INDEX cot 2D")
        XCTAssertEqual(calc(e, "=COLUMNS(INDEX(A1:C3,{1;2},{1,2;2,1}))"), .number(4), "COLUMNS INDEX cot 2D")
        XCTAssertEqual(calc(e, "=INDEX(INDEX(A1:C3,{1;2},{1,2;2,1}),2,3)"), .number(20), "INDEX long ghim o (2,3) tran 2x4")
        // Cả hai đều 2D: 4×4.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1,2;3,1},{1,2;2,1}))"), .number(154), "SUM INDEX hang+cot deu 2D")
        XCTAssertEqual(calc(e, "=ROWS(INDEX(A1:C3,{1,2;3,1},{1,2;2,1}))"), .number(4), "ROWS INDEX hang+cot deu 2D")
        XCTAssertEqual(calc(e, "=COLUMNS(INDEX(A1:C3,{1,2;3,1},{1,2;2,1}))"), .number(4), "COLUMNS INDEX hang+cot deu 2D")
        XCTAssertEqual(calc(e, "=INDEX(INDEX(A1:C3,{1,2;3,1},{1,2;2,1}),3,4)"), .number(3), "INDEX long ghim o (3,4) tran 4x4")
        // Chỉ số hàng 2D dạng vùng G1:H2 = {1,3;2,1} -> [1,3,2,1] × {1,2}.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,G1:H2,{1,2}))"), .number(77), "SUM INDEX hang 2D vung")
        XCTAssertEqual(calc(e, "=INDEX(INDEX(A1:C3,G1:H2,{1,2}),2,1)"), .number(3), "INDEX long ghim o (2,1) hang 2D vung")
        // Chỉ số hàng là tràn 2D: SEQUENCE(2,2,1,0) = [[1,1],[1,1]].
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,SEQUENCE(2,2,1,0),{1,2}))"), .number(44), "SUM INDEX hang tran 2D")
        // Qua LET/LAMBDA giữ nguyên.
        XCTAssertEqual(calc(e, "=LET(r,{1,2;3,1},SUM(INDEX(A1:C3,r,{1,2})))"), .number(77), "INDEX hang 2D qua LET")
        XCTAssertEqual(calc(e, "=LAMBDA(r,c,SUM(INDEX(A1:C3,r,c)))({1,2;3,1},{1,2})"), .number(77), "INDEX hang 2D qua LAMBDA")
        // Hằng mảng làm bảng (không phải tham chiếu) cũng tràn 2D.
        XCTAssertEqual(calc(e, "=SUM(INDEX({1,2;3,4},{1,2;2,1},{1,2}))"), .number(20), "SUM INDEX hang 2D tren hang 2D")
        XCTAssertEqual(calc(e, "=INDEX(INDEX({1,2;3,4},{1,2;2,1},{1,2}),2,2)"), .number(4), "INDEX long ghim o (2,2) tran 4x2 tren hang 2D")
    }

    func testIndex2DIndexOuterProductErrors() {
        let e = vlookupColIndexArrayEngine()
        // Hàng vượt bảng -> #REF! từng ô (SUM lan #REF!; CSE lấy mẫu tại ô).
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1,2;4,1},{1,2}))"), .error("#REF!"), "SUM INDEX hang 2D vuot bang")
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{1,2;4,1},{1,2})", "AA1:AB2"),
                       [.number(1), .number(20), .error("#REF!"), .number(10)],
                       "INDEX hang 2D vuot bang trong CSE: lay mau tai o")
        // Cột vượt bảng -> #REF! từng ô.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},{1,2;4,1}))"), .error("#REF!"), "SUM INDEX cot 2D vuot bang")
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{1;2},{1,2;4,1})", "AA1:AB2"),
                       [.number(1), .number(10), .error("#REF!"), .number(2)],
                       "INDEX cot 2D vuot bang trong CSE: lay mau tai o")
        // Chỉ số 0 lồng vào lưới từ lát 170 (khối 0 mở rộng); trong CSE,
        // INDEX(...,0,c) trả cả cột, ô CSE lấy góc trên-trái (quy ước cũ).
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{0,2;3,1},{1,2}))"), .number(132), "SUM INDEX hang 2D co 0 (lat 170): 66+22+33+11")
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{0,2;3,1},{1,2})", "AA1:AB2"),
                       [.number(1), .number(20), .number(3), .number(10)],
                       "INDEX hang 2D co 0 trong CSE: goc tren-trai")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},{0,2;2,1}))"), .number(396), "SUM INDEX cot 2D co 0 (lat 170): 132+264")
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{1;2},{0,2;2,1})", "AA1:AB2"),
                       [.number(1), .number(10), .number(20), .number(2)],
                       "INDEX cot 2D co 0 trong CSE: goc tren-trai")
        // Lỗi ở ô chỉ số chỉ lan cho ô đó (X1:Y2 = {#DIV/0!,3;2,1}).
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,X1:Y2,{1,2}))"), .error("#DIV/0!"), "SUM INDEX hang 2D loi lan #DIV/0!")
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,X1:Y2,{1,2})", "AA1:AB2"),
                       [.error("#DIV/0!"), .number(30), .number(2), .number(10)],
                       "INDEX hang 2D loi trong CSE: lay mau tai o")
        // Chỉ số âm / chữ -> #VALUE! từng ô; chỉ số lẻ cắt về nguyên.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{-1,2;3,1},{1,2}))"), .error("#VALUE!"), "SUM INDEX hang 2D am")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{\"a\",2;3,1},{1,2}))"), .error("#VALUE!"), "SUM INDEX hang 2D chu")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1.9,2;3,1},{1,2}))"), .number(77), "SUM INDEX hang 2D le cat nguyen")
    }

    func testIndex2DIndexSingleControls() {
        let e = vlookupColIndexArrayEngine()
        // Một chỉ số 2D + chỉ số kia vô hướng: đường chung giữ hình lưới
        // (đã xanh từ trước lát 169 — khóa bằng test).
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{1,2;3,1},2)", "AA1:AB2"),
                       [.number(10), .number(20), .number(30), .number(10)], "INDEX hang 2D mot cot: giu hinh 2x2")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1,2;3,1},2))"), .number(70), "SUM INDEX hang 2D mot cot")
        XCTAssertEqual(calc(e, "=ROWS(INDEX(A1:C3,{1,2;3,1},2))"), .number(2), "ROWS INDEX hang 2D mot cot")
        XCTAssertEqual(calc(e, "=COLUMNS(INDEX(A1:C3,{1,2;3,1},2))"), .number(2), "COLUMNS INDEX hang 2D mot cot")
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,2,{1,2;2,1})", "AA1:AB2"),
                       [.number(2), .number(20), .number(20), .number(2)], "INDEX cot 2D mot hang: giu hinh 2x2")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,2,{1,2;2,1}))"), .number(44), "SUM INDEX cot 2D mot hang")
        // CSE với cả hai chỉ số đều mảng: quy ước CSE có sẵn — mỗi lưới lấy
        // mẫu tại vị trí ô ra (probe lát 169: hang 2D [1,20,3,10]).
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{1,2;3,1},{1,2})", "AA1:AB2"),
                       [.number(1), .number(20), .number(3), .number(10)], "INDEX hang 2D trong CSE: lay mau tai o")
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{1;2},{1,2;2,1})", "AA1:AB2"),
                       [.number(1), .number(10), .number(20), .number(2)], "INDEX cot 2D trong CSE: lay mau tai o")
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{1,2;3,1},{1,2;2,1})", "AA1:AB2"),
                       [.number(1), .number(20), .number(30), .number(1)], "INDEX hang+cot deu 2D trong CSE: lay mau tai o")
        // Đường vô hướng không hồi quy.
        XCTAssertEqual(calc(e, "=INDEX(A1:C3,2,2)"), .number(20), "INDEX vo huong: 2,2 -> 20")
    }

    // MARK: - M7 lát 170: INDEX với chỉ số 0 lồng vào lưới tràn (mở rộng cả hàng/cột)

    func testIndexZeroOuterProduct() {
        let e = vlookupColIndexArrayEngine()
        // Hàng 0 -> cả cột: {0;2} x {1,2} -> 4x2 [[1,10],[2,20],[3,30],[2,20]]
        // (khối hàng 0 cao 3, khối hàng 2 cao 1 — như Excel 365: chỉ số 0
        // trả cả cột rồi xếp chồng vào lưới tràn).
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{0;2},{1,2}))"), .number(88), "SUM INDEX hang 0 tran 2D: 66+22")
        XCTAssertEqual(calc(e, "=ROWS(INDEX(A1:C3,{0;2},{1,2}))"), .number(4), "ROWS INDEX hang 0 tran 2D")
        XCTAssertEqual(calc(e, "=COLUMNS(INDEX(A1:C3,{0;2},{1,2}))"), .number(2), "COLUMNS INDEX hang 0 tran 2D")
        XCTAssertEqual(calc(e, "=INDEX(A1:C3,{0;2},{1,2})"), .number(1), "INDEX hang 0 tran 2D o don: goc tren-trai")
        XCTAssertEqual(calc(e, "=INDEX(INDEX(A1:C3,{0;2},{1,2}),3,2)"), .number(30), "INDEX long ghim o (3,2) tran 4x2 co 0")
        XCTAssertEqual(calc(e, "=INDEX(INDEX(A1:C3,{0;2},{1,2}),4,1)"), .number(2), "INDEX long ghim o (4,1) tran 4x2 co 0")
        // Trong CSE, INDEX(...,0,c) trả cả cột, ô CSE lấy góc trên-trái
        // (quy ước có sẵn từ lát 168 — không đổi).
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{0;2},{1,2})", "AA1:AB2"),
                       [.number(1), .number(10), .number(2), .number(20)], "INDEX hang 0 trong CSE: goc tren-trai")
        // Cột 0 -> cả hàng: {1;2} x {0,2} -> 2x4 [[1,10,100,10],[2,20,200,20]].
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},{0,2}))"), .number(363), "SUM INDEX cot 0 tran 2D: 121+242")
        XCTAssertEqual(calc(e, "=ROWS(INDEX(A1:C3,{1;2},{0,2}))"), .number(2), "ROWS INDEX cot 0 tran 2D")
        XCTAssertEqual(calc(e, "=COLUMNS(INDEX(A1:C3,{1;2},{0,2}))"), .number(4), "COLUMNS INDEX cot 0 tran 2D")
        XCTAssertEqual(calc(e, "=INDEX(INDEX(A1:C3,{1;2},{0,2}),1,3)"), .number(100), "INDEX long ghim o (1,3) tran 2x4 co 0")
        XCTAssertEqual(calc(e, "=INDEX(INDEX(A1:C3,{1;2},{0,2}),2,4)"), .number(20), "INDEX long ghim o (2,4) tran 2x4 co 0")
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{1;2},{0,2})", "AA1:AB2"),
                       [.number(1), .number(10), .number(2), .number(20)], "INDEX cot 0 trong CSE: goc tren-trai")
        // Cả hai đều 0: {0;1} x {0,2} -> 4x4 (khối (0,0) là cả bảng 3x3).
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{0;1},{0,2}))"), .number(847), "SUM INDEX hang+cot deu 0: 666+60+111+10")
        XCTAssertEqual(calc(e, "=ROWS(INDEX(A1:C3,{0;1},{0,2}))"), .number(4), "ROWS INDEX hang+cot deu 0")
        XCTAssertEqual(calc(e, "=COLUMNS(INDEX(A1:C3,{0;1},{0,2}))"), .number(4), "COLUMNS INDEX hang+cot deu 0")
        XCTAssertEqual(calc(e, "=INDEX(INDEX(A1:C3,{0;1},{0,2}),4,4)"), .number(10), "INDEX long ghim o (4,4) tran 4x4 co 0")
        XCTAssertEqual(calc(e, "=INDEX(INDEX(A1:C3,{0;1},{0,2}),2,4)"), .number(20), "INDEX long ghim o (2,4) tran 4x4 co 0")
        XCTAssertEqual(calc(e, "=INDEX(INDEX(A1:C3,{0;1},{0,2}),4,1)"), .number(1), "INDEX long ghim o (4,1) tran 4x4 co 0")
        // Chỉ số dạng vùng: hàng G1:G2 = {1;2} + cột 0; cột E1:E2 = {2;3} + hàng 0.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{0;2},E1:E2))"), .number(880), "SUM INDEX hang 0 + cot vung: 660+220")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,G1:G2,{0,2}))"), .number(363), "SUM INDEX hang vung + cot 0: 121+242")
        // Qua LET/LAMBDA giữ nguyên.
        XCTAssertEqual(calc(e, "=LET(r,{0;2},SUM(INDEX(A1:C3,r,{1,2})))"), .number(88), "INDEX hang 0 tran 2D qua LET")
        XCTAssertEqual(calc(e, "=LAMBDA(r,c,SUM(INDEX(A1:C3,r,c)))({0;2},{1,2})"), .number(88), "INDEX hang 0 tran 2D qua LAMBDA")
        // Hằng mảng làm bảng cũng mở rộng cả hàng/cột.
        XCTAssertEqual(calc(e, "=SUM(INDEX({1,2;3,4},{0;2},{1,2}))"), .number(17), "SUM INDEX hang 0 tren hang 2D: 10+7")
        XCTAssertEqual(calc(e, "=ROWS(INDEX({1,2;3,4},{0;2},{1,2}))"), .number(3), "ROWS INDEX hang 0 tren hang 2D")
    }

    func testIndexZeroOuterProductErrors() {
        let e = vlookupColIndexArrayEngine()
        // Cột vượt bảng -> #REF! từng ô; khối hàng 0 vẫn cao 3 (lỗi lặp đủ khối).
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{0;2},{1,4}))"), .error("#REF!"), "SUM INDEX hang 0 + cot vuot bang")
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{0;2},{1,4})", "AA1:AB2"),
                       [.number(1), .error("#REF!"), .number(2), .error("#REF!")], "INDEX hang 0 + cot vuot bang trong CSE")
        // Hàng vượt bảng -> #REF! từng ô.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{0;4},{1,2}))"), .error("#REF!"), "SUM INDEX hang 0 + hang vuot bang")
        // Lỗi ở ô chỉ số cột chỉ lan cho ô đó (W1:W2 = {#DIV/0!;3}).
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{0;2},W1:W2))"), .error("#DIV/0!"), "SUM INDEX hang 0 + cot loi lan #DIV/0!")
        XCTAssertEqual(cse(e, "=INDEX(A1:C3,{0;2},W1:W2)", "AA1:AB2"),
                       [.error("#DIV/0!"), .error("#DIV/0!"), .number(200), .number(200)], "INDEX hang 0 + cot loi trong CSE")
        // Chỉ số âm / chữ -> #VALUE! từng ô; chỉ số lẻ cắt về nguyên.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{-1;2},{0,2}))"), .error("#VALUE!"), "SUM INDEX hang am + cot 0")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},{\"a\",2}))"), .error("#VALUE!"), "SUM INDEX cot chu + hang thuong")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{0;2.9},{1,2}))"), .number(88), "SUM INDEX hang 0 + hang le cat nguyen")
    }

    func testIndexZeroSingleGrid() {
        let e = vlookupColIndexArrayEngine()
        // Một chỉ số là lưới + chỉ số kia là 0 vô hướng: khối 0 mở rộng
        // theo chiều còn lại (hàng 0 + cột mảng -> 3x2; cột 0 + hàng mảng -> 2x3).
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,0,{1,2}))"), .number(66), "SUM INDEX hang 0 + cot mang: 1+10+2+20+3+30")
        XCTAssertEqual(calc(e, "=ROWS(INDEX(A1:C3,0,{1,2}))"), .number(3), "ROWS INDEX hang 0 + cot mang")
        XCTAssertEqual(calc(e, "=COLUMNS(INDEX(A1:C3,0,{1,2}))"), .number(2), "COLUMNS INDEX hang 0 + cot mang")
        XCTAssertEqual(calc(e, "=INDEX(INDEX(A1:C3,0,{1,2}),3,2)"), .number(30), "INDEX long ghim o (3,2) tran 3x2 co 0")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},0))"), .number(333), "SUM INDEX hang mang + cot 0: 111+222")
        XCTAssertEqual(calc(e, "=ROWS(INDEX(A1:C3,{1;2},0))"), .number(2), "ROWS INDEX hang mang + cot 0")
        XCTAssertEqual(calc(e, "=COLUMNS(INDEX(A1:C3,{1;2},0))"), .number(3), "COLUMNS INDEX hang mang + cot 0")
        XCTAssertEqual(calc(e, "=INDEX(INDEX(A1:C3,{1;2},0),2,3)"), .number(200), "INDEX long ghim o (2,3) tran 2x3 co 0")
        // Hàng vô hướng + cột mảng có 0: INDEX(A1:C3,2,{0,2}) -> 1x4 [2,20,200,20].
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,2,{0,2}))"), .number(242), "SUM INDEX hang vo huong + cot 0: 2+20+200+20")
        XCTAssertEqual(calc(e, "=ROWS(INDEX(A1:C3,2,{0,2}))"), .number(1), "ROWS INDEX hang vo huong + cot 0")
        XCTAssertEqual(calc(e, "=COLUMNS(INDEX(A1:C3,2,{0,2}))"), .number(4), "COLUMNS INDEX hang vo huong + cot 0")
        // Chỉ số 2 chiều + chỉ số kia là 0: giữ hình lưới (quy ước lát 169),
        // mỗi ô mở rộng thành khối — {1,2;3,1} x cột 0 -> 2x6.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1,2;3,1},0))"), .number(777), "SUM INDEX hang 2D + cot 0: 111+222+333+111")
        XCTAssertEqual(calc(e, "=ROWS(INDEX(A1:C3,{1,2;3,1},0))"), .number(2), "ROWS INDEX hang 2D + cot 0")
        XCTAssertEqual(calc(e, "=COLUMNS(INDEX(A1:C3,{1,2;3,1},0))"), .number(6), "COLUMNS INDEX hang 2D + cot 0")
        XCTAssertEqual(calc(e, "=INDEX(INDEX(A1:C3,{1,2;3,1},0),2,4)"), .number(1), "INDEX long ghim o (2,4) tran 2x6 co 0: hang 2 khoi thu hai [1,10,100]")
        // Cột 2 chiều + hàng 0: mỗi ô mở rộng thành cột 3 ô -> 6x2.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,0,{1,2;2,1}))"), .number(132), "SUM INDEX hang 0 + cot 2D: 66+66")
        XCTAssertEqual(calc(e, "=ROWS(INDEX(A1:C3,0,{1,2;2,1}))"), .number(6), "ROWS INDEX hang 0 + cot 2D")
        XCTAssertEqual(calc(e, "=COLUMNS(INDEX(A1:C3,0,{1,2;2,1}))"), .number(2), "COLUMNS INDEX hang 0 + cot 2D")
        XCTAssertEqual(calc(e, "=INDEX(INDEX(A1:C3,0,{1,2;2,1}),5,1)"), .number(20), "INDEX long ghim o (5,1) tran 6x2 co 0")
        XCTAssertEqual(calc(e, "=INDEX(INDEX(A1:C3,0,{1,2;2,1}),4,2)"), .number(1), "INDEX long ghim o (4,2) tran 6x2 co 0")
        // Dạng 2 đối số (bỏ trống cột): mỗi hàng là cả hàng -> xếp chồng.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2}))"), .number(333), "SUM INDEX 2 doi so hang mang: 111+222")
        XCTAssertEqual(calc(e, "=ROWS(INDEX(A1:C3,{1;2}))"), .number(2), "ROWS INDEX 2 doi so hang mang")
        XCTAssertEqual(calc(e, "=COLUMNS(INDEX(A1:C3,{1;2}))"), .number(3), "COLUMNS INDEX 2 doi so hang mang")
        XCTAssertEqual(calc(e, "=INDEX(INDEX(A1:C3,{1;2}),2,3)"), .number(200), "INDEX long ghim o (2,3) tran 2x3 dang 2 doi so")
        // Dạng 2 đối số với hàng 0: khối 0 là cả bảng.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{0;1}))"), .number(777), "SUM INDEX 2 doi so hang 0: 666+111")
        XCTAssertEqual(calc(e, "=ROWS(INDEX(A1:C3,{0;1}))"), .number(4), "ROWS INDEX 2 doi so hang 0")
        XCTAssertEqual(calc(e, "=COLUMNS(INDEX(A1:C3,{0;1}))"), .number(3), "COLUMNS INDEX 2 doi so hang 0")
        // Chỉ số 0 + vùng/tràn: cột E1:E2 = {2;3}, hàng G1:G2 = {1;2}, S1# = [2,3].
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,0,E1:E2))"), .number(660), "SUM INDEX hang 0 + cot vung")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,G1:G2,0))"), .number(333), "SUM INDEX hang vung + cot 0")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,0,S1#))"), .number(660), "SUM INDEX hang 0 + cot tran")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,S1#,0))"), .number(555), "SUM INDEX hang tran + cot 0: 222+333")
        // Hằng mảng làm bảng, một chỉ số 0.
        XCTAssertEqual(calc(e, "=SUM(INDEX({1,2;3,4},0,{1,2}))"), .number(10), "SUM INDEX hang 0 tren hang 2D mot cot mang")
        XCTAssertEqual(calc(e, "=SUM(INDEX({1,2;3,4},{1;2},0))"), .number(10), "SUM INDEX hang mang + cot 0 tren hang 2D")
        // Qua LET/LAMBDA giữ nguyên.
        XCTAssertEqual(calc(e, "=LET(c,{1,2},SUM(INDEX(A1:C3,0,c)))"), .number(66), "INDEX hang 0 + cot mang qua LET")
        XCTAssertEqual(calc(e, "=LAMBDA(r,SUM(INDEX(A1:C3,r,0)))({1;2})"), .number(333), "INDEX hang mang + cot 0 qua LAMBDA")
    }

    func testIndexZeroSingleGridControls() {
        let e = vlookupColIndexArrayEngine()
        // Đường vô hướng không hồi quy (chỉ số 0 vô hướng đã xanh từ trước).
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,0,2))"), .number(60), "SUM INDEX hang 0 vo huong: ca cot 2")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,2,0))"), .number(222), "SUM INDEX cot 0 vo huong: ca hang 2")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,0,0))"), .number(666), "SUM INDEX hang+cot 0 vo huong: ca bang")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,0))"), .number(666), "SUM INDEX 2 doi so hang 0 vo huong: ca bang")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,2))"), .number(222), "SUM INDEX 2 doi so vo huong: ca hang 2")
        // Nâng mảng đã có (lát 97/168/169) không hồi quy.
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},1))"), .number(3), "INDEX hang mang (lat 97): 1+2")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,1,{1,2}))"), .number(11), "INDEX cot mang (lat 97): 1+10")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1;2},{1,2}))"), .number(33), "INDEX tran 2D (lat 168)")
        XCTAssertEqual(calc(e, "=SUM(INDEX(A1:C3,{1,2;3,1},{1,2}))"), .number(77), "INDEX hang 2D (lat 169)")
    }

    // MARK: M7 lát 172: neo tràn có kích thước phụ thuộc ô công thức

    /// Neo Z1 = SEQUENCE(Y1), Y1 là công thức (=1+2). Công thức D1 đọc vùng
    /// tràn Z2:Z4 (không chứa chính neo Z1): Excel cho 2+3 = 5. Trước lát
    /// này, đo extent tràn khi dựng cạnh phụ thuộc chạy lúc `computed` còn
    /// rỗng nên SEQUENCE(Y1) lỗi → mất cạnh D1→Z1 → D1 tính trước Z1/Y1 và
    /// cho 0. Lát 172 đánh giá theo yêu cầu (demand) ô công thức chưa tính
    /// khi đọc giữa lượt, nên extent đo đúng và thứ tự topo đúng.
    func testLat172SpillExtentDependsOnFormulaCell() {
        let e = engine()
        e.setFormula("=1+2", sheet: "Data", at: "Y1")
        e.setFormula("=SEQUENCE(Y1)", sheet: "Data", at: "Z1")
        e.setFormula("=SUM(Z2:Z4)", sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Y1"), .number(3), "Y1 = 3")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(1), "Z1 = 1 (goc tran)")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z2"), .number(2), "Z2 = 2 (o tran)")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z3"), .number(3), "Z3 = 3 (o tran)")
        XCTAssertEqual(e.value(sheet: "Data", at: "D1"), .number(5), "SUM(Z2:Z4) = 2+3")
    }

    /// Extent 2 chiều phụ thuộc 2 ô công thức: SEQUENCE(Y1,Y2) với Y1=2,
    /// Y2=3 tràn 2 hàng x 3 cột (1..6); đọc vùng tràn không chứa neo qua 2
    /// cột khác nhau đều đúng.
    func testLat172SpillExtent2DDependsOnFormulaCells() {
        let e = engine()
        e.setFormula("=1+1", sheet: "Data", at: "Y1")
        e.setFormula("=1+2", sheet: "Data", at: "Y2")
        e.setFormula("=SEQUENCE(Y1,Y2)", sheet: "Data", at: "Z1")
        e.setFormula("=SUM(Z2:Z4)", sheet: "Data", at: "D1")
        e.setFormula("=SUM(AA1:AA3)", sheet: "Data", at: "E1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z2"), .number(4), "Z2 = 4 (hang 2, cot 1)")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA2"), .number(5), "AA2 = 5 (hang 2, cot 2)")
        XCTAssertEqual(e.value(sheet: "Data", at: "D1"), .number(4), "SUM(Z2:Z4) = 4")
        XCTAssertEqual(e.value(sheet: "Data", at: "E1"), .number(7), "SUM(AA1:AA3) = 2+5")
    }

    /// Kích thước tràn qua hàm đếm trên vùng ô công thức: SEQUENCE(COUNT)
    /// với A1:A3 là công thức — COUNT phải thấy 3 thì SEQUENCE mới tràn 3.
    func testLat172SpillExtentViaCountOverFormulaCells() {
        let e = engine()
        e.setFormula("=1+0", sheet: "Data", at: "A1")
        e.setFormula("=2", sheet: "Data", at: "A2")
        e.setFormula("=3", sheet: "Data", at: "A3")
        e.setFormula("=SEQUENCE(COUNT(A1:A3))", sheet: "Data", at: "Z1")
        e.setFormula("=SUM(Z2:Z4)", sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z3"), .number(3), "Z3 = 3 (tran 3 hang)")
        XCTAssertEqual(e.value(sheet: "Data", at: "D1"), .number(5), "SUM(Z2:Z4) = 2+3")
    }

    /// Toán tử `#` qua neo có kích thước phụ thuộc ô công thức (hồi quy).
    func testLat172SpillOperatorWithFormulaDrivenExtent() {
        let e = engine()
        e.setFormula("=1+2", sheet: "Data", at: "Y1")
        e.setFormula("=SEQUENCE(Y1)", sheet: "Data", at: "Z1")
        e.setFormula("=SUM(Z1#)", sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D1"), .number(6), "SUM(Z1#) = 1+2+3")
    }

    /// Chuỗi demand tự tham chiếu không treo, không vỡ vòng: Y1=D1,
    /// D1=SUM(Z2:Z4), Z1=SEQUENCE(Y1) — đồ thị không thấy vòng qua extent
    /// (SEQUENCE(Y1) chưa đo được), nhưng recalculate phải kết thúc và D1/Y1
    /// về 0 như khi đọc ô chưa tính; ô vòng thật A1↔B1 vẫn #REF!.
    func testLat172DemandEvaluationCycleSafety() {
        let e = engine()
        e.setFormula("=D1", sheet: "Data", at: "Y1")
        e.setFormula("=SEQUENCE(Y1)", sheet: "Data", at: "Z1")
        e.setFormula("=SUM(Z2:Z4)", sheet: "Data", at: "D1")
        e.setFormula("=B1+1", sheet: "Data", at: "A1")
        e.setFormula("=A1+1", sheet: "Data", at: "B1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "D1"), .number(0), "D1 = 0 (chuoi demand gap lai chinh no)")
        XCTAssertEqual(e.value(sheet: "Data", at: "Y1"), .number(0), "Y1 = 0")
        XCTAssertEqual(e.value(sheet: "Data", at: "A1"), .error("#REF!"), "A1 trong vong -> #REF!")
        XCTAssertEqual(e.value(sheet: "Data", at: "B1"), .error("#REF!"), "B1 trong vong -> #REF!")
        XCTAssertTrue(e.circularCells.contains(CellAddress(sheet: "Data", ref: CellReference("A1"))),
                      "A1 duoc liet ke vong")
    }

    // MARK: M7 lát 173 — spillAnchors(sheet:): ô tràn → neo của nó

    /// SEQUENCE(3) tại D1 → D2/D3 trỏ về neo D1; chính neo không có trong
    /// bản đồ; sheet không có tràn → rỗng.
    func testLat173SpillAnchorsMapBasic() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.recalculate()
        XCTAssertEqual(e.spillAnchors(sheet: "Data"),
                       [CellReference("D2"): CellReference("D1"),
                        CellReference("D3"): CellReference("D1")],
                       "o tran D2/D3 tro ve neo D1; chinh neo khong co trong ban do")
        XCTAssertTrue(e.spillAnchors(sheet: "Khac").isEmpty, "sheet khong co tran -> rong")
    }

    /// Tràn 2D: SEQUENCE(2,2) tại F1 → cả ba ô tràn còn lại đều trỏ về F1.
    func testLat173SpillAnchorsMap2D() {
        let e = engine()
        e.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "F1")
        e.recalculate()
        XCTAssertEqual(e.spillAnchors(sheet: "Data"),
                       [CellReference("G1"): CellReference("F1"),
                        CellReference("F2"): CellReference("F1"),
                        CellReference("G2"): CellReference("F1")],
                       "moi o tran 2D deu tro ve neo F1")
    }

    /// Tràn bị chặn và tràn 1x1 không có mục nào; xóa ô chặn rồi tính lại
    /// thì bản đồ xuất hiện (chỉ mục cũ hết hiệu lực sau mutate).
    func testLat173SpillAnchorsEmptyWhenBlockedOr1x1() {
        let e = engine()
        e.setValue(.number(99), sheet: "Data", at: "D2")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.setFormula("=SEQUENCE(1)", sheet: "Data", at: "H1")
        e.recalculate()
        XCTAssertTrue(e.spillAnchors(sheet: "Data").isEmpty,
                      "tran bi chan + tran 1x1 -> khong co muc nao")
        e.clear(sheet: "Data", at: "D2")
        e.recalculate()
        XCTAssertEqual(e.spillAnchors(sheet: "Data"),
                       [CellReference("D2"): CellReference("D1"),
                        CellReference("D3"): CellReference("D1")],
                       "het chan: ban do xuat hien lai sau khi tinh lai")
    }

    // MARK: M7 lát 175 — SUMIF/COUNTIF/AVERAGEIF tiêu chí là mảng/vùng

    private func ifsCriteriaArrayEngine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        // A1:A5: x,y,x,z,y; B1:B5: 10,20,30,40,50.
        for (i, s) in ["x", "y", "x", "z", "y"].enumerated() {
            e.setValue(.string(s), sheet: "Data", at: "A\(i + 1)")
        }
        for (i, d) in [10.0, 20.0, 30.0, 40.0, 50.0].enumerated() {
            e.setValue(.number(d), sheet: "Data", at: "B\(i + 1)")
        }
        // Tiêu chí dạng vùng D1:D2.
        e.setValue(.string("x"), sheet: "Data", at: "D1")
        e.setValue(.string("y"), sheet: "Data", at: "D2")
        return e
    }

    func testIfsCriteriaArray() {
        let e = ifsCriteriaArrayEngine()
        // COUNTIF: tiêu chí hằng mảng ngang/dọc/2 chiều (Excel 365 tràn).
        XCTAssertEqual(cse(e, "=COUNTIF(A1:A5,{\"x\",\"y\"})", "AA1:AB1"),
                       [.number(2), .number(2)], "COUNTIF tieu chi mang ngang: [2,2]")
        XCTAssertEqual(cse(e, "=COUNTIF(A1:A5,{\"x\";\"y\"})", "AA1:AA2"),
                       [.number(2), .number(2)], "COUNTIF tieu chi mang doc: [2,2]")
        XCTAssertEqual(cse(e, "=COUNTIF(A1:A5,{\"x\",\"y\";\"z\",\"w\"})", "AA1:AB2"),
                       [.number(2), .number(2), .number(1), .number(0)],
                       "COUNTIF tieu chi mang 2x2: [2,2,1,0]")
        XCTAssertEqual(calc(e, "=SUM(COUNTIF(A1:A5,{\"x\",\"y\"}))"), .number(4),
                       "SUM COUNTIF tieu chi mang: 2+2")
        XCTAssertEqual(calc(e, "=ROWS(COUNTIF(A1:A5,{\"x\";\"y\"}))"), .number(2),
                       "ROWS COUNTIF tieu chi mang doc")
        XCTAssertEqual(calc(e, "=COLUMNS(COUNTIF(A1:A5,{\"x\",\"y\"}))"), .number(2),
                       "COLUMNS COUNTIF tieu chi mang ngang")
        XCTAssertEqual(calc(e, "=COUNTIF(A1:A5,{\"x\",\"y\"})"), .number(2),
                       "COUNTIF tieu chi mang o don: goc tren-trai")
        // SUMIF/AVERAGEIF với vùng tổng.
        XCTAssertEqual(cse(e, "=SUMIF(A1:A5,{\"x\",\"y\"},B1:B5)", "AA1:AB1"),
                       [.number(40), .number(70)], "SUMIF tieu chi mang: [40,70]")
        XCTAssertEqual(calc(e, "=SUM(SUMIF(A1:A5,{\"x\",\"y\"},B1:B5))"), .number(110),
                       "SUM SUMIF tieu chi mang: 40+70")
        XCTAssertEqual(cse(e, "=AVERAGEIF(A1:A5,{\"x\",\"y\"},B1:B5)", "AA1:AB1"),
                       [.number(20), .number(35)], "AVERAGEIF tieu chi mang: [20,35]")
        // Tiêu chí toán tử + ký tự đại diện, từng phần tử.
        XCTAssertEqual(cse(e, "=SUMIF(B1:B5,{\">20\",\">40\"})", "AA1:AB1"),
                       [.number(120), .number(50)], "SUMIF tieu chi toan tu: [120,50]")
        XCTAssertEqual(cse(e, "=COUNTIF(A1:A5,{\"x*\",\"?\"})", "AA1:AB1"),
                       [.number(2), .number(5)], "COUNTIF tieu chi dai dien: [2,5]")
        XCTAssertEqual(cse(e, "=COUNTIF(A1:A5,{\"X\",\"Y\"})", "AA1:AB1"),
                       [.number(2), .number(2)], "COUNTIF khong phan biet hoa/thuong")
        // Tiêu chí hỗn hợp kiểu: số không khớp chuỗi.
        XCTAssertEqual(cse(e, "=COUNTIF(A1:A5,{\"x\",1})", "AA1:AB1"),
                       [.number(2), .number(0)], "COUNTIF tieu chi hon hop: [2,0]")
        // SUMIF 2 đối số: tổng trên chính vùng tiêu chí.
        XCTAssertEqual(cse(e, "=SUMIF(B1:B5,{\">20\",\"<=20\"})", "AA1:AB1"),
                       [.number(120), .number(30)], "SUMIF 2 doi so tieu chi mang: [120,30]")
        // Tiêu chí là vùng.
        XCTAssertEqual(cse(e, "=COUNTIF(A1:A5,D1:D2)", "AA1:AA2"),
                       [.number(2), .number(2)], "COUNTIF tieu chi vung doc: [2,2]")
        XCTAssertEqual(calc(e, "=SUM(COUNTIF(A1:A5,D1:D2))"), .number(4),
                       "SUM COUNTIF tieu chi vung")
        XCTAssertEqual(cse(e, "=SUMIF(A1:A5,D1:D2,B1:B5)", "AA1:AA2"),
                       [.number(40), .number(70)], "SUMIF tieu chi vung: [40,70]")
        // Tiêu chí là tràn (neo F1#).
        e.setFormula("={\"x\";\"y\"}", sheet: "Data", at: "F1")
        XCTAssertEqual(calc(e, "=SUM(COUNTIF(A1:A5,F1#))"), .number(4),
                       "SUM COUNTIF tieu chi tran")
        XCTAssertEqual(cse(e, "=COUNTIF(A1:A5,F1#)", "AA1:AA2"),
                       [.number(2), .number(2)], "COUNTIF tieu chi tran: [2,2]")
        // Qua LET/LAMBDA giữ nguyên.
        XCTAssertEqual(calc(e, "=LET(c,{\"x\",\"y\"},SUM(COUNTIF(A1:A5,c)))"), .number(4),
                       "COUNTIF tieu chi mang qua LET")
        XCTAssertEqual(calc(e, "=LAMBDA(c,SUM(COUNTIF(A1:A5,c)))({\"x\",\"y\"})"), .number(4),
                       "COUNTIF tieu chi mang qua LAMBDA")
    }

    func testIfsCriteriaArrayErrors() {
        let e = ifsCriteriaArrayEngine()
        // Lỗi chỉ ở phần tử đó, không lan cả lần gọi: "w" không khớp ô nào.
        XCTAssertEqual(cse(e, "=AVERAGEIF(A1:A5,{\"x\",\"w\"},B1:B5)", "AA1:AB1"),
                       [.number(20), .error("#DIV/0!")],
                       "AVERAGEIF tieu chi khong khop: [20,#DIV/0!]")
        XCTAssertEqual(calc(e, "=SUM(AVERAGEIF(A1:A5,{\"x\",\"w\"},B1:B5))"),
                       .error("#DIV/0!"), "SUM AVERAGEIF lan loi phan tu")
        // Vùng tổng có lỗi ở ô được khớp thì lan cho phần tử đó.
        e.setValue(.error("#N/A"), sheet: "Data", at: "B3")
        XCTAssertEqual(cse(e, "=SUMIF(A1:A5,{\"x\",\"y\"},B1:B5)", "AA1:AB1"),
                       [.error("#N/A"), .number(70)],
                       "SUMIF o tong loi: [#N/A,70]")
        XCTAssertEqual(cse(e, "=COUNTIF(A1:A5,{\"x\",\"y\"})", "AA1:AB1"),
                       [.number(2), .number(2)], "COUNTIF khong dung vung tong nen khong lan loi")
        // Thiếu/thừa đối số -> #VALUE! như đường vô hướng.
        XCTAssertEqual(calc(e, "=COUNTIF(A1:A5)"), .error("#VALUE!"), "COUNTIF thieu doi so")
        XCTAssertEqual(calc(e, "=SUMIF(A1:A5)"), .error("#VALUE!"), "SUMIF thieu doi so")
        XCTAssertEqual(calc(e, "=COUNTIF(A1:A5,{\"x\",\"y\"},1)"), .error("#VALUE!"),
                       "COUNTIF thua doi so")
        // Tiêu chí là giá trị lỗi (lát 175: từng crash ở wildcard! khi khớp
        // ô chuỗi — nay so sánh chuỗi thường, không crash).
        XCTAssertEqual(calc(e, "=COUNTIF(A1:A5,NA())"), .number(0),
                       "COUNTIF tieu chi NA() khong khop o nao")
        XCTAssertEqual(calc(e, "=COUNTIF(A1:A5,1/0)"), .number(0),
                       "COUNTIF tieu chi 1/0 khong khop o nao")
        e.setValue(.error("#N/A"), sheet: "Data", at: "A5")
        XCTAssertEqual(calc(e, "=COUNTIF(A1:A5,NA())"), .number(1),
                       "COUNTIF tieu chi NA() khop o loi #N/A")
        XCTAssertEqual(cse(e, "=COUNTIF(A1:A5,{\"#N/A\",\"x\"})", "AA1:AB1"),
                       [.number(1), .number(2)], "COUNTIF tieu chi loi + chuoi: [1,2]")
    }

    func testIfsCriteriaArrayControls() {
        let e = ifsCriteriaArrayEngine()
        // Tiêu chí vô hướng giữ nguyên hành vi cũ.
        XCTAssertEqual(calc(e, "=COUNTIF(A1:A5,\"x\")"), .number(2), "COUNTIF vo huong")
        XCTAssertEqual(calc(e, "=SUMIF(A1:A5,\"x\",B1:B5)"), .number(40), "SUMIF vo huong")
        XCTAssertEqual(calc(e, "=AVERAGEIF(A1:A5,\"x\",B1:B5)"), .number(20), "AVERAGEIF vo huong")
        XCTAssertEqual(calc(e, "=SUMIF(B1:B5,\">20\")"), .number(120), "SUMIF toan tu vo huong")
        // Tiêu chí mảng 1x1 -> đường vô hướng cũ.
        XCTAssertEqual(calc(e, "=COUNTIF(A1:A5,{\"x\"})"), .number(2), "COUNTIF tieu chi mang 1x1")
        XCTAssertEqual(calc(e, "=SUMIF(A1:A5,{\"x\"},B1:B5)"), .number(40), "SUMIF tieu chi mang 1x1")
        // Trong CSE, mỗi ô ánh xạ một phần tử tiêu chí (quy ước CSE có sẵn).
        XCTAssertEqual(cse(e, "=COUNTIF(A1:A5,{\"x\",\"y\"})", "AA1:AB1"),
                       [.number(2), .number(2)], "COUNTIF tieu chi mang trong CSE: [2,2]")
        XCTAssertEqual(cse(e, "=COUNTIF(A1:A5,D1:D2)", "AA1:AA2"),
                       [.number(2), .number(2)], "COUNTIF tieu chi vung trong CSE: [2,2]")
        XCTAssertEqual(cse(e, "=SUMIF(A1:A5,{\"x\",\"y\"},B1:B5)", "AA1:AB1"),
                       [.number(40), .number(70)], "SUMIF tieu chi mang trong CSE: [40,70]")
        // Tiêu chí là hằng mảng rỗng chuỗi: không ô rỗng trong A1:A5.
        XCTAssertEqual(cse(e, "=COUNTIF(A1:A5,{\"\",\"x\"})", "AA1:AB1"),
                       [.number(0), .number(2)], "COUNTIF tieu chi chuoi rong: [0,2]")
    }

    // MARK: M7 lát 176 — SUMIFS/COUNTIFS/MAXIFS/MINIFS/AVERAGEIFS
    // tiêu chí là mảng/vùng (một hoặc nhiều tiêu chí).

    private func ifsMultiCriteriaArrayEngine() -> FormulaEngine {
        let e = ifsCriteriaArrayEngine()
        // C1:C5: 5,25,15,35,45 — vùng tiêu chí thứ hai (toán tử so sánh).
        for (i, d) in [5.0, 25.0, 15.0, 35.0, 45.0].enumerated() {
            e.setValue(.number(d), sheet: "Data", at: "C\(i + 1)")
        }
        // E1:E3: tiêu chí dạng vùng 3x1 — dùng cho ca lệch hình broadcast.
        for (i, s) in [">10", ">30", ">0"].enumerated() {
            e.setValue(.string(s), sheet: "Data", at: "E\(i + 1)")
        }
        return e
    }

    func testIfsMultiCriteriaArray() {
        let e = ifsMultiCriteriaArrayEngine()
        // Hai tiêu chí mảng 1x2, ghép theo từng phần tử (Excel 365 tràn).
        // x&>10: hàng 3 (C=15) -> 1; y&>30: hàng 5 (C=45) -> 1.
        XCTAssertEqual(cse(e, "=COUNTIFS(A1:A5,{\"x\",\"y\"},C1:C5,{\">10\",\">30\"})", "AA1:AB1"),
                       [.number(1), .number(1)], "COUNTIFS 2 tieu chi mang: [1,1]")
        XCTAssertEqual(cse(e, "=SUMIFS(B1:B5,A1:A5,{\"x\",\"y\"},C1:C5,{\">10\",\">30\"})", "AA1:AB1"),
                       [.number(30), .number(50)], "SUMIFS 2 tieu chi mang: [30,50]")
        XCTAssertEqual(calc(e, "=SUM(SUMIFS(B1:B5,A1:A5,{\"x\",\"y\"},C1:C5,{\">10\",\">30\"}))"), .number(80),
                       "SUM SUMIFS 2 tieu chi mang: 30+50")
        // MAXIFS/MINIFS/AVERAGEIFS: x&>0 -> B {10,30}; y&>10 -> B {20,50}.
        XCTAssertEqual(cse(e, "=MAXIFS(B1:B5,A1:A5,{\"x\",\"y\"},C1:C5,{\">0\",\">10\"})", "AA1:AB1"),
                       [.number(30), .number(50)], "MAXIFS 2 tieu chi mang: [30,50]")
        XCTAssertEqual(cse(e, "=MINIFS(B1:B5,A1:A5,{\"x\",\"y\"},C1:C5,{\">0\",\">10\"})", "AA1:AB1"),
                       [.number(10), .number(20)], "MINIFS 2 tieu chi mang: [10,20]")
        XCTAssertEqual(cse(e, "=AVERAGEIFS(B1:B5,A1:A5,{\"x\",\"y\"},C1:C5,{\">0\",\">10\"})", "AA1:AB1"),
                       [.number(20), .number(35)], "AVERAGEIFS 2 tieu chi mang: [20,35]")
        // Broadcast: tiêu chí 1 1x2, tiêu chí 2 2x1 -> lưới 2x2 (hàng: tiêu chí 2).
        // (x,>10)=1,(y,>10)=2,(x,>30)=0,(y,>30)=1.
        XCTAssertEqual(cse(e, "=COUNTIFS(A1:A5,{\"x\",\"y\"},C1:C5,{\">10\";\">30\"})", "AA1:AB2"),
                       [.number(1), .number(2), .number(0), .number(1)],
                       "COUNTIFS broadcast 1x2 x 2x1: [[1,2],[0,1]]")
        XCTAssertEqual(cse(e, "=SUMIFS(B1:B5,A1:A5,{\"x\",\"y\"},C1:C5,{\">10\";\">30\"})", "AA1:AB2"),
                       [.number(30), .number(70), .number(0), .number(50)],
                       "SUMIFS broadcast 1x2 x 2x1: [[30,70],[0,50]]")
        XCTAssertEqual(calc(e, "=SUMIFS(B1:B5,A1:A5,{\"x\",\"y\"},C1:C5,{\">10\";\">30\"})"), .number(30),
                       "SUMIFS broadcast o don: goc tren-trai")
        // Chỉ một tiêu chí là mảng, tiêu chí còn lại vô hướng.
        XCTAssertEqual(cse(e, "=COUNTIFS(A1:A5,{\"x\",\"y\"},C1:C5,\">10\")", "AA1:AB1"),
                       [.number(1), .number(2)], "COUNTIFS 1 tieu chi mang + 1 vo huong: [1,2]")
        XCTAssertEqual(cse(e, "=SUMIFS(B1:B5,A1:A5,\"x\",C1:C5,{\">10\",\">30\"})", "AA1:AB1"),
                       [.number(30), .number(0)], "SUMIFS 1 vo huong + 1 tieu chi mang: [30,0]")
        // Tiêu chí 2 chiều 2x2, tiêu chí còn lại vô hướng.
        XCTAssertEqual(cse(e, "=COUNTIFS(A1:A5,{\"x\",\"y\";\"z\",\"w\"},C1:C5,\">0\")", "AA1:AB2"),
                       [.number(2), .number(2), .number(1), .number(0)],
                       "COUNTIFS tieu chi mang 2x2: [[2,2],[1,0]]")
        // Tiêu chí là vùng (D1:D2) + hằng mảng: D1:D2 dọc 2x1, hằng ngang
        // 1x2 -> broadcast 2x2 (x/>10, x/>30, y/>10, y/>30): COUNTIFS
        // {1,0;2,1} tổng 4; SUMIFS {30,0;70,50} tổng 150.
        XCTAssertEqual(calc(e, "=SUM(COUNTIFS(A1:A5,D1:D2,C1:C5,{\">10\",\">30\"}))"), .number(4),
                       "SUM COUNTIFS tieu chi vung + mang: 1+0+2+1")
        XCTAssertEqual(calc(e, "=SUM(SUMIFS(B1:B5,A1:A5,D1:D2,C1:C5,{\">10\",\">30\"}))"), .number(150),
                       "SUM SUMIFS tieu chi vung + mang: 30+0+70+50")
        // Trong CSE, vùng dọc ánh xạ theo ô còn hằng ngang 1x2 gập về góc
        // trên-trái ở hàng 2 (quy ước CSE có sẵn) -> [1,2] / [30,70].
        XCTAssertEqual(cse(e, "=COUNTIFS(A1:A5,D1:D2,C1:C5,{\">10\",\">30\"})", "AA1:AA2"),
                       [.number(1), .number(2)], "COUNTIFS tieu chi vung + mang trong CSE: [1,2]")
        XCTAssertEqual(cse(e, "=SUMIFS(B1:B5,A1:A5,D1:D2,C1:C5,{\">10\",\">30\"})", "AA1:AA2"),
                       [.number(30), .number(70)], "SUMIFS tieu chi vung + mang trong CSE: [30,70]")
        // Tiêu chí là tràn (neo F1#).
        e.setFormula("={\"x\";\"y\"}", sheet: "Data", at: "F1")
        XCTAssertEqual(cse(e, "=COUNTIFS(A1:A5,F1#,C1:C5,\">0\")", "AA1:AA2"),
                       [.number(2), .number(2)], "COUNTIFS tieu chi tran: [2,2]")
        XCTAssertEqual(calc(e, "=SUM(COUNTIFS(A1:A5,F1#,C1:C5,\">0\"))"), .number(4),
                       "SUM COUNTIFS tieu chi tran")
        // Ký tự đại diện + không phân biệt hoa/thường, từng phần tử.
        XCTAssertEqual(cse(e, "=COUNTIFS(A1:A5,{\"x*\",\"?\"},C1:C5,{\">0\",\">0\"})", "AA1:AB1"),
                       [.number(2), .number(5)], "COUNTIFS tieu chi dai dien: [2,5]")
        XCTAssertEqual(cse(e, "=COUNTIFS(A1:A5,{\"X\",\"Y\"},C1:C5,{\">10\",\">30\"})", "AA1:AB1"),
                       [.number(1), .number(1)], "COUNTIFS khong phan biet hoa/thuong")
        // Qua LET/LAMBDA giữ nguyên.
        XCTAssertEqual(calc(e, "=LET(c,{\"x\",\"y\"},SUM(COUNTIFS(A1:A5,c,C1:C5,{\">10\",\">30\"})))"), .number(2),
                       "COUNTIFS tieu chi mang qua LET")
        XCTAssertEqual(calc(e, "=LAMBDA(c,SUM(COUNTIFS(A1:A5,c,C1:C5,{\">10\",\">30\"})))({\"x\",\"y\"})"), .number(2),
                       "COUNTIFS tieu chi mang qua LAMBDA")
    }

    func testIfsMultiCriteriaArrayErrors() {
        let e = ifsMultiCriteriaArrayEngine()
        // Lỗi chỉ ở phần tử đó: "w" không khớp ô nào.
        XCTAssertEqual(cse(e, "=AVERAGEIFS(B1:B5,A1:A5,{\"x\",\"w\"},C1:C5,{\">0\",\">0\"})", "AA1:AB1"),
                       [.number(20), .error("#DIV/0!")], "AVERAGEIFS tieu chi khong khop: [20,#DIV/0!]")
        XCTAssertEqual(cse(e, "=MAXIFS(B1:B5,A1:A5,{\"x\",\"w\"},C1:C5,{\">0\",\">0\"})", "AA1:AB1"),
                       [.number(30), .number(0)], "MAXIFS tieu chi khong khop: [30,0]")
        XCTAssertEqual(calc(e, "=SUM(AVERAGEIFS(B1:B5,A1:A5,{\"x\",\"w\"},C1:C5,{\">0\",\">0\"}))"),
                       .error("#DIV/0!"), "SUM AVERAGEIFS lan loi phan tu")
        // Vùng tổng có lỗi ở ô được khớp thì lan cho phần tử đó.
        e.setValue(.error("#N/A"), sheet: "Data", at: "B3")
        XCTAssertEqual(cse(e, "=SUMIFS(B1:B5,A1:A5,{\"x\",\"y\"},C1:C5,{\">10\",\">30\"})", "AA1:AB1"),
                       [.error("#N/A"), .number(50)], "SUMIFS o tong loi: [#N/A,50]")
        XCTAssertEqual(cse(e, "=COUNTIFS(A1:A5,{\"x\",\"y\"},C1:C5,{\">10\",\">30\"})", "AA1:AB1"),
                       [.number(1), .number(1)], "COUNTIFS khong dung vung tong nen khong lan loi")
        // Thiếu/thừa đối số -> #VALUE! như đường vô hướng.
        XCTAssertEqual(calc(e, "=COUNTIFS(A1:A5)"), .error("#VALUE!"), "COUNTIFS thieu doi so")
        XCTAssertEqual(calc(e, "=COUNTIFS(A1:A5,\"x\",B1:B5)"), .error("#VALUE!"), "COUNTIFS cap le")
        XCTAssertEqual(calc(e, "=SUMIFS(B1:B5)"), .error("#VALUE!"), "SUMIFS thieu doi so")
        XCTAssertEqual(calc(e, "=SUMIFS(B1:B5,A1:A5)"), .error("#VALUE!"), "SUMIFS thieu cap tieu chi")
        XCTAssertEqual(calc(e, "=MAXIFS(B1:B5,A1:A5,\"x\",C1:C5)"), .error("#VALUE!"), "MAXIFS cap le")
        // Hai tiêu chí mảng lệch hình không broadcast được (2x1 vs 3x1) -> #VALUE!.
        XCTAssertEqual(calc(e, "=COUNTIFS(A1:A5,D1:D2,C1:C5,E1:E3)"), .error("#VALUE!"),
                       "COUNTIFS tieu chi lech hinh: #VALUE!")
        XCTAssertEqual(calc(e, "=SUMIFS(B1:B5,A1:A5,D1:D2,C1:C5,E1:E3)"), .error("#VALUE!"),
                       "SUMIFS tieu chi lech hinh: #VALUE!")
        // Tiêu chí là giá trị lỗi (chuỗi "#N/A" khớp ô lỗi; hằng mảng không
        // chứa được lời gọi hàm như NA()): không ô lỗi trong A1:A5.
        XCTAssertEqual(cse(e, "=COUNTIFS(A1:A5,{\"x\",\"#N/A\"},C1:C5,{\">0\",\">0\"})", "AA1:AB1"),
                       [.number(2), .number(0)], "COUNTIFS tieu chi loi: [2,0]")
    }

    func testIfsMultiCriteriaArrayControls() {
        let e = ifsMultiCriteriaArrayEngine()
        // Tiêu chí vô hướng giữ nguyên hành vi cũ.
        XCTAssertEqual(calc(e, "=COUNTIFS(A1:A5,\"x\",C1:C5,\">10\")"), .number(1), "COUNTIFS vo huong")
        XCTAssertEqual(calc(e, "=SUMIFS(B1:B5,A1:A5,\"x\",C1:C5,\">10\")"), .number(30), "SUMIFS vo huong")
        XCTAssertEqual(calc(e, "=MAXIFS(B1:B5,A1:A5,\"y\",C1:C5,\">10\")"), .number(50), "MAXIFS vo huong")
        XCTAssertEqual(calc(e, "=MINIFS(B1:B5,A1:A5,\"y\",C1:C5,\">10\")"), .number(20), "MINIFS vo huong")
        XCTAssertEqual(calc(e, "=AVERAGEIFS(B1:B5,A1:A5,\"x\",C1:C5,\">0\")"), .number(20), "AVERAGEIFS vo huong")
        // Tiêu chí mảng 1x1 -> đường vô hướng cũ.
        XCTAssertEqual(calc(e, "=COUNTIFS(A1:A5,{\"x\"},C1:C5,\">10\")"), .number(1), "COUNTIFS tieu chi mang 1x1")
        XCTAssertEqual(calc(e, "=SUMIFS(B1:B5,A1:A5,{\"x\"},C1:C5,\">10\")"), .number(30), "SUMIFS tieu chi mang 1x1")
        // Trong CSE, mỗi ô ánh xạ một phần tử tiêu chí (quy ước CSE có sẵn).
        XCTAssertEqual(cse(e, "=COUNTIFS(A1:A5,{\"x\",\"y\"},C1:C5,{\">10\",\">30\"})", "AA1:AB1"),
                       [.number(1), .number(1)], "COUNTIFS tieu chi mang trong CSE: [1,1]")
        XCTAssertEqual(cse(e, "=SUMIFS(B1:B5,A1:A5,{\"x\",\"y\"},C1:C5,{\">10\";\">30\"})", "AA1:AB2"),
                       [.number(30), .number(70), .number(0), .number(50)],
                       "SUMIFS broadcast trong CSE: [[30,70],[0,50]]")
    }

    // MARK: M7 lát 177 — họ D* với field là mảng/vùng/tràn (Excel 365 tràn)
    // + tiêu chí là mảng (hằng mảng đã chạy qua grid — khóa hồi quy) / vùng tràn.

    /// Bảng database dùng chung cho nhóm D* (khớp fixture golden batch 8):
    /// A1:E8 Tree/Height/Age/Yield/Profit; hàng Apple 2,5,7; Pear 3,6,8;
    /// Cherry 4. Tiêu chí: G1:G2 Tree=Apple; G4:G6 Tree=Pear/Cherry;
    /// J1:K3 Tree/Height Apple/>15, Pear/<10; G8:H9 Height/Age >12/<20.
    private func dbArrayEngine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        let cells: [String: CellValue] = [
            "A1": .string("Tree"), "B1": .string("Height"), "C1": .string("Age"),
            "D1": .string("Yield"), "E1": .string("Profit"),
            "G1": .string("Tree"), "H1": .string("Height"),
            "J1": .string("Tree"), "K1": .string("Height"),
            "M1": .string("Tree"), "P1": .string("Tree"),
            "A2": .string("Apple"), "B2": .number(18), "C2": .number(20),
            "D2": .number(14), "E2": .number(105),
            "G2": .string("Apple"), "H2": .string(">10"),
            "J2": .string("Apple"), "K2": .string(">15"),
            "M2": .string("A*"), "P2": .string("="),
            "A3": .string("Pear"), "B3": .number(12), "C3": .number(12),
            "D3": .number(10), "E3": .number(96),
            "J3": .string("Pear"), "K3": .string("<10"),
            "A4": .string("Cherry"), "B4": .number(13), "C4": .number(14),
            "D4": .number(9), "E4": .number(105),
            "G4": .string("Tree"), "G5": .string("Pear"), "G6": .string("Cherry"),
            "A5": .string("Apple"), "B5": .number(14), "C5": .number(15),
            "D5": .number(10), "E5": .number(75),
            "A6": .string("Pear"), "B6": .number(9), "C6": .number(8),
            "D6": .number(8), "E6": .number(77),
            "A7": .string("Apple"), "B7": .number(8), "C7": .number(9),
            "D7": .number(6), "E7": .number(45),
            "A8": .string("Pear"), "B8": .number(9), "C8": .number(8),
            "D8": .number(7), "E8": .number(50),
            "G8": .string("Height"), "H8": .string("Age"),
            "G9": .string(">12"), "H9": .string("<20"),
            // Vùng field: Z1:Z2 tên cột; W1:W2 chỉ số cột; Y1:Y2 có ô lỗi.
            "Z1": .string("Yield"), "Z2": .string("Profit"),
            "W1": .number(4), "W2": .number(5),
            "Y1": .string("Yield"), "Y2": .error("#N/A"),
        ]
        for (k, v) in cells { e.setValue(v, sheet: "Data", at: k) }
        // Neo tràn: F1 = bảng tiêu chí {"Tree";"Apple"}; T1 = field {"Yield","Profit"}
        // (đặt ở cột T vì neo tràn I1:J1 sẽ chặn bởi J1="Tree" -> #SPILL!).
        e.setFormula("={\"Tree\";\"Apple\"}", sheet: "Data", at: "F1")
        e.setFormula("={\"Yield\",\"Profit\"}", sheet: "Data", at: "T1")
        return e
    }

    func testDbFieldArray() {
        let e = dbArrayEngine()
        // Field là hằng mảng ngang: Apple Yield {14,10,6}, Profit {105,75,45}.
        XCTAssertEqual(cse(e, "=DSUM(A1:E8,{\"Yield\",\"Profit\"},G1:G2)", "AA1:AB1"),
                       [.number(30), .number(225)], "DSUM field mang: [30,225]")
        XCTAssertEqual(cse(e, "=DSUM(A1:E8,{4,5},G1:G2)", "AA1:AB1"),
                       [.number(30), .number(225)], "DSUM field mang so: [30,225]")
        XCTAssertEqual(cse(e, "=DCOUNT(A1:E8,{\"Yield\",\"Profit\"},G1:G2)", "AA1:AB1"),
                       [.number(3), .number(3)], "DCOUNT field mang: [3,3]")
        XCTAssertEqual(cse(e, "=DCOUNTA(A1:E8,{\"Yield\",\"Profit\"},G1:G2)", "AA1:AB1"),
                       [.number(3), .number(3)], "DCOUNTA field mang: [3,3]")
        XCTAssertEqual(cse(e, "=DAVERAGE(A1:E8,{\"Yield\",\"Profit\"},G1:G2)", "AA1:AB1"),
                       [.number(10), .number(75)], "DAVERAGE field mang: [10,75]")
        XCTAssertEqual(cse(e, "=DMAX(A1:E8,{\"Yield\",\"Profit\"},G1:G2)", "AA1:AB1"),
                       [.number(14), .number(105)], "DMAX field mang: [14,105]")
        XCTAssertEqual(cse(e, "=DMIN(A1:E8,{\"Yield\",\"Profit\"},G1:G2)", "AA1:AB1"),
                       [.number(6), .number(45)], "DMIN field mang: [6,45]")
        XCTAssertEqual(cse(e, "=DPRODUCT(A1:E8,{\"Yield\",\"Profit\"},G1:G2)", "AA1:AB1"),
                       [.number(840), .number(354375)], "DPRODUCT field mang: [840,354375]")
        XCTAssertEqual(cse(e, "=DVAR(A1:E8,{\"Yield\",\"Profit\"},G1:G2)", "AA1:AB1"),
                       [.number(16), .number(900)], "DVAR field mang: [16,900]")
        XCTAssertEqual(cse(e, "=DVARP(A1:E8,{\"Yield\",\"Profit\"},G1:G2)", "AA1:AB1"),
                       [.number(32.0 / 3.0), .number(600)], "DVARP field mang: [32/3,600]")
        XCTAssertEqual(cse(e, "=DSTDEV(A1:E8,{\"Yield\",\"Profit\"},G1:G2)", "AA1:AB1"),
                       [.number(4), .number(30)], "DSTDEV field mang: [4,30]")
        XCTAssertEqual(cse(e, "=DSTDEVP(A1:E8,{\"Yield\",\"Profit\"},G1:G2)", "AA1:AB1"),
                       [.number((32.0 / 3.0).squareRoot()), .number(600.0.squareRoot())],
                       "DSTDEVP field mang")
        // DGET: tiêu chí chỉ khớp 1 hàng (Cherry, Height>10) -> {9,105}.
        XCTAssertEqual(cse(e, "=DGET(A1:E8,{\"Yield\",\"Profit\"},{\"Tree\",\"Height\";\"Cherry\",\">10\"})", "AA1:AB1"),
                       [.number(9), .number(105)], "DGET field mang 1 hang: [9,105]")
        // Field là vùng (dọc) / vùng số / tràn ngang.
        XCTAssertEqual(cse(e, "=DSUM(A1:E8,Z1:Z2,G1:G2)", "AA1:AA2"),
                       [.number(30), .number(225)], "DSUM field vung doc: [30,225]")
        XCTAssertEqual(cse(e, "=DSUM(A1:E8,W1:W2,G1:G2)", "AA1:AA2"),
                       [.number(30), .number(225)], "DSUM field vung so: [30,225]")
        XCTAssertEqual(cse(e, "=DSUM(A1:E8,T1#,G1:G2)", "AA1:AB1"),
                       [.number(30), .number(225)], "DSUM field tran: [30,225]")
        XCTAssertEqual(cse(e, "=DSUM(A1:E8,TRANSPOSE({\"Yield\",\"Profit\"}),G1:G2)", "AA1:AA2"),
                       [.number(30), .number(225)], "DSUM field TRANSPOSE: [30,225]")
        // Field mảng 2x2 -> lưới 2x2 (hàng: Yield/Profit rồi Age/Height).
        XCTAssertEqual(cse(e, "=DSUM(A1:E8,{\"Yield\",\"Profit\";\"Age\",\"Height\"},G1:G2)", "AA1:AB2"),
                       [.number(30), .number(225), .number(44), .number(40)],
                       "DSUM field mang 2x2: [[30,225],[44,40]]")
        XCTAssertEqual(calc(e, "=SUM(DSUM(A1:E8,{\"Yield\",\"Profit\"},G1:G2))"), .number(255),
                       "SUM DSUM field mang: 30+225")
        XCTAssertEqual(calc(e, "=SUM(DSUM(A1:E8,{\"Yield\",\"Profit\";\"Age\",\"Height\"},G1:G2))"), .number(339),
                       "SUM DSUM field mang 2x2")
        XCTAssertEqual(calc(e, "=ROWS(DSUM(A1:E8,{\"Yield\",\"Profit\";\"Age\",\"Height\"},G1:G2))"), .number(2),
                       "ROWS DSUM field mang 2x2")
        XCTAssertEqual(calc(e, "=COLUMNS(DSUM(A1:E8,{\"Yield\",\"Profit\"},G1:G2))"), .number(2),
                       "COLUMNS DSUM field mang ngang")
        XCTAssertEqual(calc(e, "=DSUM(A1:E8,{\"Yield\",\"Profit\"},G1:G2)"), .number(30),
                       "DSUM field mang o don: goc tren-trai")
        // Không phân biệt hoa/thường ở tên cột field.
        XCTAssertEqual(cse(e, "=DSUM(A1:E8,{\"yield\",\"PROFIT\"},G1:G2)", "AA1:AB1"),
                       [.number(30), .number(225)], "DSUM field mang khong phan biet hoa/thuong")
        // Tiêu chí khác nhau vẫn tính theo từng field.
        XCTAssertEqual(cse(e, "=DSUM(A1:E8,{\"Yield\",\"Profit\"},J1:K3)", "AA1:AB1"),
                       [.number(29), .number(232)], "DSUM field mang tieu chi J1:K3: [29,232]")
        XCTAssertEqual(cse(e, "=DSUM(A1:E8,{\"Yield\",\"Age\"},G8:H9)", "AA1:AB1"),
                       [.number(19), .number(29)], "DSUM field mang tieu chi G8:H9: [19,29]")
        // Qua LET/LAMBDA giữ nguyên.
        XCTAssertEqual(calc(e, "=LET(f,{\"Yield\",\"Profit\"},SUM(DSUM(A1:E8,f,G1:G2)))"), .number(255),
                       "DSUM field mang qua LET")
        XCTAssertEqual(calc(e, "=LAMBDA(f,SUM(DSUM(A1:E8,f,G1:G2)))({\"Yield\",\"Profit\"})"), .number(255),
                       "DSUM field mang qua LAMBDA")
    }

    func testDbFieldArrayErrors() {
        let e = dbArrayEngine()
        // Lỗi chỉ ở phần tử đó: tên cột không có / chỉ số ngoài khoảng / 0.
        XCTAssertEqual(cse(e, "=DSUM(A1:E8,{\"Yield\",\"Nope\"},G1:G2)", "AA1:AB1"),
                       [.number(30), .error("#VALUE!")], "DSUM field ten la: [30,#VALUE!]")
        XCTAssertEqual(cse(e, "=DSUM(A1:E8,{4,99},G1:G2)", "AA1:AB1"),
                       [.number(30), .error("#VALUE!")], "DSUM field chi so ngoai khoang: [30,#VALUE!]")
        XCTAssertEqual(cse(e, "=DSUM(A1:E8,{0,4},G1:G2)", "AA1:AB1"),
                       [.error("#VALUE!"), .number(30)], "DSUM field chi so 0: [#VALUE!,30]")
        XCTAssertEqual(calc(e, "=SUM(DSUM(A1:E8,{\"Yield\",\"Nope\"},G1:G2))"), .error("#VALUE!"),
                       "SUM DSUM field loi lan truyen")
        // Lỗi trong vùng field lan nguyên vẹn cho phần tử đó.
        XCTAssertEqual(cse(e, "=DSUM(A1:E8,Y1:Y2,G1:G2)", "AA1:AA2"),
                       [.number(30), .error("#N/A")], "DSUM field vung co loi: [30,#N/A]")
        // DGET: nhiều hàng khớp -> #NUM! từng phần tử; không hàng nào -> #VALUE!.
        XCTAssertEqual(cse(e, "=DGET(A1:E8,{\"Yield\",\"Profit\"},G1:G2)", "AA1:AB1"),
                       [.error("#NUM!"), .error("#NUM!")], "DGET field mang nhieu hang: [#NUM!,#NUM!]")
        XCTAssertEqual(calc(e, "=SUM(DGET(A1:E8,{\"Yield\",\"Profit\"},G1:G2))"), .error("#NUM!"),
                       "SUM DGET field mang nhieu hang")
        XCTAssertEqual(cse(e, "=DGET(A1:E8,{\"Yield\",\"Profit\"},{\"Tree\";\"Zz\"})", "AA1:AB1"),
                       [.error("#VALUE!"), .error("#VALUE!")], "DGET field mang 0 hang: [#VALUE!,#VALUE!]")
        // DAVERAGE không có số nào khớp -> #DIV/0! từng phần tử.
        XCTAssertEqual(cse(e, "=DAVERAGE(A1:E8,{\"Yield\",\"Profit\"},{\"Tree\";\"Zz\"})", "AA1:AB1"),
                       [.error("#DIV/0!"), .error("#DIV/0!")], "DAVERAGE field mang 0 hang: [#DIV/0!,#DIV/0!]")
        // DVAR mẫu chỉ 1 hàng khớp -> #DIV/0! (DGET 1 hàng vẫn có giá trị).
        XCTAssertEqual(cse(e, "=DVAR(A1:E8,{\"Yield\",\"Profit\"},{\"Tree\",\"Height\";\"Cherry\",\">10\"})", "AA1:AB1"),
                       [.error("#DIV/0!"), .error("#DIV/0!")], "DVAR field mang 1 hang: [#DIV/0!,#DIV/0!]")
        XCTAssertEqual(cse(e, "=DVARP(A1:E8,{\"Yield\",\"Profit\"},{\"Tree\",\"Height\";\"Cherry\",\">10\"})", "AA1:AB1"),
                       [.number(0), .number(0)], "DVARP field mang 1 hang: [0,0]")
        // Thiếu/thừa đối số -> #VALUE! như đường vô hướng.
        XCTAssertEqual(calc(e, "=DSUM(A1:E8,\"Yield\")"), .error("#VALUE!"), "DSUM thieu doi so")
        XCTAssertEqual(calc(e, "=DSUM(A1:E8,\"Yield\",G1:G2,1)"), .error("#VALUE!"), "DSUM thua doi so")
        XCTAssertEqual(calc(e, "=DGET(A1:E8)"), .error("#VALUE!"), "DGET thieu doi so")
    }

    func testDbFieldArrayControls() {
        let e = dbArrayEngine()
        // Field vô hướng giữ nguyên hành vi cũ.
        XCTAssertEqual(calc(e, "=DSUM(A1:E8,\"Yield\",G1:G2)"), .number(30), "DSUM vo huong")
        XCTAssertEqual(calc(e, "=DSUM(A1:E8,4,G1:G2)"), .number(30), "DSUM field so vo huong")
        XCTAssertEqual(calc(e, "=DGET(A1:E8,\"Yield\",{\"Tree\",\"Height\";\"Cherry\",\">10\"})"), .number(9),
                       "DGET tieu chi mang vo huong")
        // Field mảng 1x1 -> đường vô hướng cũ.
        XCTAssertEqual(calc(e, "=DSUM(A1:E8,{\"Yield\"},G1:G2)"), .number(30), "DSUM field mang 1x1")
        // Tiêu chí là hằng mảng (đã chạy qua grid — khóa hồi quy, khớp probe LO).
        XCTAssertEqual(calc(e, "=DSUM(A1:E8,\"Yield\",{\"Tree\";\"Apple\"})"), .number(30),
                       "DSUM tieu chi hang mang 1 cot")
        XCTAssertEqual(calc(e, "=DSUM(A1:E8,\"Yield\",{\"Tree\";\"Apple\";\"Pear\"})"), .number(55),
                       "DSUM tieu chi hang mang OR")
        XCTAssertEqual(calc(e, "=DSUM(A1:E8,\"Profit\",{\"Tree\",\"Height\";\"Apple\",\">10\"})"), .number(180),
                       "DSUM tieu chi hang mang 2 cot")
        XCTAssertEqual(calc(e, "=DCOUNT(A1:E8,\"Yield\",{\"Tree\";\"Apple\"})"), .number(3),
                       "DCOUNT tieu chi hang mang")
        XCTAssertEqual(calc(e, "=DAVERAGE(A1:E8,\"Yield\",{\"Tree\";\"Apple\"})"), .number(10),
                       "DAVERAGE tieu chi hang mang")
        // Tiêu chí là vùng tràn (neo F1#) và kết quả hàm mảng động.
        XCTAssertEqual(calc(e, "=DSUM(A1:E8,\"Yield\",F1#)"), .number(30), "DSUM tieu chi tran F1#")
        XCTAssertEqual(calc(e, "=DSUM(A1:E8,\"Yield\",TRANSPOSE({\"Tree\",\"Apple\"}))"), .number(30),
                       "DSUM tieu chi TRANSPOSE")
        // Field mảng + tiêu chí mảng cùng lúc.
        XCTAssertEqual(cse(e, "=DSUM(A1:E8,{\"Yield\",\"Profit\"},{\"Tree\";\"Apple\"})", "AA1:AB1"),
                       [.number(30), .number(225)], "DSUM field mang + tieu chi mang")
        // Trong CSE, field mảng ánh xạ theo ô (đường cũ), tiêu chí mảng giữ nguyên bảng.
        XCTAssertEqual(cse(e, "=DSUM(A1:E8,{\"Yield\",\"Profit\"},G1:G2)", "AA1:AB1"),
                       [.number(30), .number(225)], "DSUM field mang trong CSE: [30,225]")
        XCTAssertEqual(cse(e, "=DSUM(A1:E8,{\"Yield\",\"Profit\";\"Age\",\"Height\"},G1:G2)", "AA1:AB2"),
                       [.number(30), .number(225), .number(44), .number(40)],
                       "DSUM field mang 2x2 trong CSE")
        XCTAssertEqual(cse(e, "=DSUM(A1:E8,\"Yield\",{\"Tree\";\"Apple\"})", "AA1:AA2"),
                       [.number(30), .number(30)], "DSUM tieu chi mang trong CSE: [30,30]")
    }

    // MARK: M7 lát 179 — LARGE/SMALL/PERCENTILE/QUARTILE với k/quart là
    // mảng/vùng/tràn (Excel 365 tràn). Dữ liệu A1:A8 = 5,3,9,1,7,4,8,2
    // (đã sắp: 1,2,3,4,5,7,8,9); k vùng B1:B3 = 1,2,3; k phân vị
    // C1:C3 = 0.25,0.5,0.75; D1:D2 = 2,#N/A; F1 neo tràn ={1,2,3};
    // A9/A10 là chữ/logic trong vùng dữ liệu (bị bỏ qua như Excel).

    /// Dữ liệu dùng chung cho nhóm thống kê thứ hạng k/quart mảng.
    private func orderStatsKEngine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        for (i, v) in [5.0, 3, 9, 1, 7, 4, 8, 2].enumerated() {
            e.setValue(.number(v), sheet: "Data", at: "A\(i + 1)")
        }
        e.setValue(.number(1), sheet: "Data", at: "B1")
        e.setValue(.number(2), sheet: "Data", at: "B2")
        e.setValue(.number(3), sheet: "Data", at: "B3")
        e.setValue(.number(0.25), sheet: "Data", at: "C1")
        e.setValue(.number(0.5), sheet: "Data", at: "C2")
        e.setValue(.number(0.75), sheet: "Data", at: "C3")
        e.setValue(.number(2), sheet: "Data", at: "D1")
        e.setValue(.error("#N/A"), sheet: "Data", at: "D2")
        e.setValue(.string("x"), sheet: "Data", at: "A9")
        e.setValue(.bool(true), sheet: "Data", at: "A10")
        e.setFormula("={1,2,3}", sheet: "Data", at: "F1")
        return e
    }

    func testOrderStatsKArray() {
        let e = orderStatsKEngine()
        // SMALL/LARGE với k là hằng mảng ngang.
        XCTAssertEqual(cse(e, "=SMALL(A1:A8,{1,2,3})", "AA1:AC1"),
                       [.number(1), .number(2), .number(3)], "SMALL k mang: [1,2,3]")
        XCTAssertEqual(cse(e, "=LARGE(A1:A8,{1,2,3})", "AA1:AC1"),
                       [.number(9), .number(8), .number(7)], "LARGE k mang: [9,8,7]")
        // k là vùng (dọc) / neo tràn / TRANSPOSE.
        XCTAssertEqual(cse(e, "=SMALL(A1:A8,B1:B3)", "AA1:AA3"),
                       [.number(1), .number(2), .number(3)], "SMALL k vung doc: [1,2,3]")
        XCTAssertEqual(cse(e, "=LARGE(A1:A8,B1:B3)", "AA1:AA3"),
                       [.number(9), .number(8), .number(7)], "LARGE k vung doc: [9,8,7]")
        XCTAssertEqual(cse(e, "=SMALL(A1:A8,F1#)", "AA1:AC1"),
                       [.number(1), .number(2), .number(3)], "SMALL k tran F1#: [1,2,3]")
        XCTAssertEqual(cse(e, "=LARGE(A1:A8,TRANSPOSE({1,2,3}))", "AA1:AA3"),
                       [.number(9), .number(8), .number(7)], "LARGE k TRANSPOSE: [9,8,7]")
        // k mảng 2x2 -> lưới 2x2.
        XCTAssertEqual(cse(e, "=SMALL(A1:A8,{1,2;3,4})", "AA1:AB2"),
                       [.number(1), .number(2), .number(3), .number(4)],
                       "SMALL k mang 2x2: [[1,2],[3,4]]")
        XCTAssertEqual(cse(e, "=LARGE(A1:A8,{1,2;3,4})", "AA1:AB2"),
                       [.number(9), .number(8), .number(7), .number(5)],
                       "LARGE k mang 2x2: [[9,8],[7,5]]")
        // PERCENTILE/QUARTILE với k/quart là mảng.
        XCTAssertEqual(cse(e, "=PERCENTILE.INC(A1:A8,{0,0.5,1})", "AA1:AC1"),
                       [.number(1), .number(4.5), .number(9)],
                       "PERCENTILE.INC k mang: [1,4.5,9]")
        XCTAssertEqual(cse(e, "=PERCENTILE(A1:A8,{0,0.5,1})", "AA1:AC1"),
                       [.number(1), .number(4.5), .number(9)],
                       "PERCENTILE k mang: [1,4.5,9]")
        XCTAssertEqual(cse(e, "=PERCENTILE.EXC(A1:A8,{0.25,0.5})", "AA1:AB1"),
                       [.number(2.25), .number(4.5)],
                       "PERCENTILE.EXC k mang: [2.25,4.5]")
        XCTAssertEqual(cse(e, "=PERCENTILE.EXC(A1:A8,C1:C3)", "AA1:AA3"),
                       [.number(2.25), .number(4.5), .number(7.75)],
                       "PERCENTILE.EXC k vung: [2.25,4.5,7.75]")
        XCTAssertEqual(cse(e, "=QUARTILE.INC(A1:A8,{0,1,2,3,4})", "AA1:AE1"),
                       [.number(1), .number(2.75), .number(4.5), .number(7.25), .number(9)],
                       "QUARTILE.INC quart mang: [1,2.75,4.5,7.25,9]")
        XCTAssertEqual(cse(e, "=QUARTILE(A1:A8,{0,1,2,3,4})", "AA1:AE1"),
                       [.number(1), .number(2.75), .number(4.5), .number(7.25), .number(9)],
                       "QUARTILE quart mang: [1,2.75,4.5,7.25,9]")
        XCTAssertEqual(cse(e, "=QUARTILE.EXC(A1:A8,{1,2,3})", "AA1:AC1"),
                       [.number(2.25), .number(4.5), .number(7.75)],
                       "QUARTILE.EXC quart mang: [2.25,4.5,7.75]")
        // Tiêu thụ cả mảng tràn: SUM / ROWS / COLUMNS.
        XCTAssertEqual(calc(e, "=SUM(SMALL(A1:A8,{1,2,3}))"), .number(6),
                       "SUM SMALL k mang: 1+2+3")
        XCTAssertEqual(calc(e, "=SUM(LARGE(A1:A8,{1,2,3}))"), .number(24),
                       "SUM LARGE k mang: 9+8+7")
        XCTAssertEqual(calc(e, "=SUM(PERCENTILE.INC(A1:A8,{0,0.5,1}))"), .number(14.5),
                       "SUM PERCENTILE.INC k mang: 1+4.5+9")
        XCTAssertEqual(calc(e, "=ROWS(SMALL(A1:A8,{1,2;3,4}))"), .number(2),
                       "ROWS SMALL k mang 2x2")
        XCTAssertEqual(calc(e, "=COLUMNS(SMALL(A1:A8,{1,2;3,4}))"), .number(2),
                       "COLUMNS SMALL k mang 2x2")
        XCTAssertEqual(calc(e, "=ROWS(PERCENTILE.INC(A1:A8,{0,0.5,1}))"), .number(1),
                       "ROWS PERCENTILE.INC k mang")
        XCTAssertEqual(calc(e, "=COLUMNS(QUARTILE.INC(A1:A8,{0,1,2,3,4}))"), .number(5),
                       "COLUMNS QUARTILE.INC quart mang")
        // Ô đơn nhận góc trên-trái của mảng tràn.
        XCTAssertEqual(calc(e, "=SMALL(A1:A8,{1,2,3})"), .number(1),
                       "SMALL k mang o don: goc tren-trai")
        // Qua LET/LAMBDA giữ nguyên.
        XCTAssertEqual(calc(e, "=LET(k,{1,2,3},SUM(SMALL(A1:A8,k)))"), .number(6),
                       "SMALL k mang qua LET")
        XCTAssertEqual(calc(e, "=LAMBDA(k,SUM(SMALL(A1:A8,k)))({1,2,3})"), .number(6),
                       "SMALL k mang qua LAMBDA")
    }

    func testOrderStatsKArrayErrors() {
        let e = orderStatsKEngine()
        // Lỗi chỉ ở phần tử đó: k ngoài khoảng -> #NUM! từng phần tử.
        XCTAssertEqual(cse(e, "=SMALL(A1:A8,{0,2,9})", "AA1:AC1"),
                       [.error("#NUM!"), .number(2), .error("#NUM!")],
                       "SMALL k ngoai khoang: [#NUM!,2,#NUM!]")
        XCTAssertEqual(cse(e, "=LARGE(A1:A8,{0,2,9})", "AA1:AC1"),
                       [.error("#NUM!"), .number(8), .error("#NUM!")],
                       "LARGE k ngoai khoang: [#NUM!,8,#NUM!]")
        XCTAssertEqual(cse(e, "=PERCENTILE.INC(A1:A8,{-0.1,0.5,1.5})", "AA1:AC1"),
                       [.error("#NUM!"), .number(4.5), .error("#NUM!")],
                       "PERCENTILE.INC k ngoai [0,1]: [#NUM!,4.5,#NUM!]")
        XCTAssertEqual(cse(e, "=PERCENTILE.EXC(A1:A8,{0,0.5,1})", "AA1:AC1"),
                       [.error("#NUM!"), .number(4.5), .error("#NUM!")],
                       "PERCENTILE.EXC k 0/1 bi loai: [#NUM!,4.5,#NUM!]")
        XCTAssertEqual(cse(e, "=QUARTILE.INC(A1:A8,{5,2})", "AA1:AB1"),
                       [.error("#NUM!"), .number(4.5)],
                       "QUARTILE.INC quart ngoai 0...4: [#NUM!,4.5]")
        XCTAssertEqual(cse(e, "=QUARTILE.EXC(A1:A8,{0,2,4})", "AA1:AC1"),
                       [.error("#NUM!"), .number(4.5), .error("#NUM!")],
                       "QUARTILE.EXC quart 0/4 bi loai: [#NUM!,4.5,#NUM!]")
        // k là chữ -> #VALUE! phần tử đó; k là ô lỗi -> lan nguyên vẹn.
        XCTAssertEqual(cse(e, "=SMALL(A1:A8,{\"x\",2})", "AA1:AB1"),
                       [.error("#VALUE!"), .number(2)],
                       "SMALL k chu: [#VALUE!,2]")
        XCTAssertEqual(cse(e, "=SMALL(A1:A8,D1:D2)", "AA1:AA2"),
                       [.number(2), .error("#N/A")],
                       "SMALL k vung co loi: [2,#N/A]")
        // Lỗi trong mảng lan qua hàm tiêu thụ.
        XCTAssertEqual(calc(e, "=SUM(SMALL(A1:A8,{0,2,9}))"), .error("#NUM!"),
                       "SUM SMALL k loi lan truyen")
        XCTAssertEqual(calc(e, "=SUM(PERCENTILE.INC(A1:A8,{-0.1,0.5}))"), .error("#NUM!"),
                       "SUM PERCENTILE.INC k loi lan truyen")
        // Thiếu/thừa đối số -> #VALUE! như đường vô hướng.
        XCTAssertEqual(calc(e, "=SMALL(A1:A8)"), .error("#VALUE!"), "SMALL thieu doi so")
        XCTAssertEqual(calc(e, "=SMALL(A1:A8,{1},1)"), .error("#VALUE!"), "SMALL thua doi so")
        XCTAssertEqual(calc(e, "=PERCENTILE.INC(A1:A8)"), .error("#VALUE!"),
                       "PERCENTILE.INC thieu doi so")
    }

    func testOrderStatsKArrayControls() {
        let e = orderStatsKEngine()
        // k vô hướng giữ nguyên hành vi cũ.
        XCTAssertEqual(calc(e, "=SMALL(A1:A8,2)"), .number(2), "SMALL vo huong")
        XCTAssertEqual(calc(e, "=LARGE(A1:A8,1)"), .number(9), "LARGE vo huong")
        XCTAssertEqual(calc(e, "=PERCENTILE.INC(A1:A8,0.5)"), .number(4.5),
                       "PERCENTILE.INC vo huong")
        XCTAssertEqual(calc(e, "=QUARTILE.INC(A1:A8,2)"), .number(4.5), "QUARTILE.INC vo huong")
        XCTAssertEqual(calc(e, "=QUARTILE.EXC(A1:A8,2)"), .number(4.5), "QUARTILE.EXC vo huong")
        // k mảng/vùng 1x1 -> đường vô hướng cũ.
        XCTAssertEqual(calc(e, "=SMALL(A1:A8,{2})"), .number(2), "SMALL k mang 1x1")
        XCTAssertEqual(calc(e, "=SMALL(A1:A8,B1)"), .number(1), "SMALL k vung 1x1")
        // Chữ/logic trong vùng dữ liệu bị bỏ qua (8 số như cũ).
        XCTAssertEqual(cse(e, "=SMALL(A1:A10,{1,8})", "AA1:AB1"),
                       [.number(1), .number(9)], "SMALL k mang, du lieu co chu/logic: [1,9]")
        // Trong CSE, k mảng ánh xạ theo ô (đường cũ).
        XCTAssertEqual(cse(e, "=SMALL(A1:A8,{1,2,3})", "AA1:AC1"),
                       [.number(1), .number(2), .number(3)], "SMALL k mang trong CSE: [1,2,3]")
        XCTAssertEqual(cse(e, "=LARGE(A1:A8,{1,2,3})", "AA1:AC1"),
                       [.number(9), .number(8), .number(7)], "LARGE k mang trong CSE: [9,8,7]")
        XCTAssertEqual(cse(e, "=PERCENTILE.INC(A1:A8,{0,0.5,1})", "AA1:AC1"),
                       [.number(1), .number(4.5), .number(9)],
                       "PERCENTILE.INC k mang trong CSE: [1,4.5,9]")
        XCTAssertEqual(cse(e, "=QUARTILE.INC(A1:A8,{0,1,2,3,4})", "AA1:AE1"),
                       [.number(1), .number(2.75), .number(4.5), .number(7.25), .number(9)],
                       "QUARTILE.INC quart mang trong CSE")
        // k vô hướng ngoài khoảng -> #NUM! như cũ.
        XCTAssertEqual(calc(e, "=SMALL(A1:A8,9)"), .error("#NUM!"), "SMALL k=9 vo huong: #NUM!")
        XCTAssertEqual(calc(e, "=PERCENTILE.INC(A1:A8,1.5)"), .error("#NUM!"),
                       "PERCENTILE.INC k=1.5 vo huong: #NUM!")
    }

    // MARK: M7 lát 180 — RANK/RANK.AVG/PERCENTRANK/FORECAST với đối số
    // giá trị là mảng/vùng/tràn (Excel 365 tràn). Dữ liệu A1:A8 =
    // 5,3,9,1,7,4,8,2 (đã sắp: 1,2,3,4,5,7,8,9); B1:B3 giá trị cần
    // xếp hạng = 9,5,1; C1:C6 dữ liệu trùng = 3,3,5,5,5,1; D1:D2 =
    // 9,#N/A (vùng giá trị có ô lỗi); E1:E4 known_x = 1,2,3,4;
    // F1:F4 known_y = 2,4,6,8 (đường y = 2x); G1:G2 x dự báo = 5,6;
    // H1 neo tràn ={9,5,1}; L1:L2 = 5,"x"; K1:K2 = 5,6; A9/A10 là
    // chữ/logic trong vùng dữ liệu (bị bỏ qua như Excel).

    /// Dữ liệu dùng chung cho nhóm RANK/PERCENTRANK/FORECAST mảng.
    private func rankForecastEngine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        for (i, v) in [5.0, 3, 9, 1, 7, 4, 8, 2].enumerated() {
            e.setValue(.number(v), sheet: "Data", at: "A\(i + 1)")
        }
        e.setValue(.string("x"), sheet: "Data", at: "A9")
        e.setValue(.bool(true), sheet: "Data", at: "A10")
        e.setValue(.number(9), sheet: "Data", at: "B1")
        e.setValue(.number(5), sheet: "Data", at: "B2")
        e.setValue(.number(1), sheet: "Data", at: "B3")
        for (i, v) in [3.0, 3, 5, 5, 5, 1].enumerated() {
            e.setValue(.number(v), sheet: "Data", at: "C\(i + 1)")
        }
        e.setValue(.number(9), sheet: "Data", at: "D1")
        e.setValue(.error("#N/A"), sheet: "Data", at: "D2")
        for (i, v) in [1.0, 2, 3, 4].enumerated() {
            e.setValue(.number(v), sheet: "Data", at: "E\(i + 1)")
        }
        for (i, v) in [2.0, 4, 6, 8].enumerated() {
            e.setValue(.number(v), sheet: "Data", at: "F\(i + 1)")
        }
        e.setValue(.number(5), sheet: "Data", at: "G1")
        e.setValue(.number(6), sheet: "Data", at: "G2")
        e.setFormula("={9,5,1}", sheet: "Data", at: "H1")
        // J1:J2 tránh dùng: neo H1 tràn ngang H1:J1 nên J1 có giá trị sẽ
        // chặn tràn (#SPILL!) — xem isSpillBlocked.
        e.setValue(.number(5), sheet: "Data", at: "L1")
        e.setValue(.string("x"), sheet: "Data", at: "L2")
        e.setValue(.number(5), sheet: "Data", at: "K1")
        e.setValue(.number(6), sheet: "Data", at: "K2")
        return e
    }

    func testRankPercentRankForecastArray() {
        let e = rankForecastEngine()
        // RANK với number là hằng mảng ngang / bí danh RANK.EQ.
        XCTAssertEqual(cse(e, "=RANK({9,5,1},A1:A8)", "AA1:AC1"),
                       [.number(1), .number(4), .number(8)],
                       "RANK number mang: [1,4,8]")
        XCTAssertEqual(cse(e, "=RANK.EQ({9,5,1},A1:A8)", "AA1:AC1"),
                       [.number(1), .number(4), .number(8)],
                       "RANK.EQ number mang: [1,4,8]")
        // order = 1: tăng dần.
        XCTAssertEqual(cse(e, "=RANK({9,5,1},A1:A8,1)", "AA1:AC1"),
                       [.number(8), .number(5), .number(1)],
                       "RANK number mang tang dan: [8,5,1]")
        // number là vùng (dọc) / neo tràn.
        XCTAssertEqual(cse(e, "=RANK(B1:B3,A1:A8)", "AA1:AA3"),
                       [.number(1), .number(4), .number(8)],
                       "RANK number vung doc: [1,4,8]")
        XCTAssertEqual(cse(e, "=RANK(H1#,A1:A8)", "AA1:AC1"),
                       [.number(1), .number(4), .number(8)],
                       "RANK number tran H1#: [1,4,8]")
        // number mảng 2x2 -> lưới 2x2.
        XCTAssertEqual(cse(e, "=RANK({9,5;1,3},A1:A8)", "AA1:AB2"),
                       [.number(1), .number(4), .number(8), .number(6)],
                       "RANK number mang 2x2: [[1,4],[8,6]]")
        // RANK.AVG với dữ liệu trùng: 5 chiếm hạng 1,2,3 (tb 2); 3 chiếm
        // hạng 4,5 (tb 4.5); tăng dần: 5 chiếm 4,5,6 (tb 5), 3 chiếm 2,3
        // (tb 2.5). RANK thường lấy hạng cao nhất trong nhóm bằng nhau.
        XCTAssertEqual(cse(e, "=RANK.AVG({5,3},C1:C6)", "AA1:AB1"),
                       [.number(2), .number(4.5)],
                       "RANK.AVG trung: [2,4.5]")
        XCTAssertEqual(cse(e, "=RANK({5,3},C1:C6)", "AA1:AB1"),
                       [.number(1), .number(4)],
                       "RANK trung: [1,4]")
        XCTAssertEqual(cse(e, "=RANK.AVG({5,3},C1:C6,1)", "AA1:AB1"),
                       [.number(5), .number(2.5)],
                       "RANK.AVG trung tang dan: [5,2.5]")
        // PERCENTRANK nâng x: dữ liệu A1:A8 đã sắp 1,2,3,4,5,7,8,9 (n=8).
        XCTAssertEqual(cse(e, "=PERCENTRANK.INC(A1:A8,{5,4.5,6})", "AA1:AC1"),
                       [.number(0.571), .number(0.5), .number(0.642)],
                       "PERCENTRANK.INC x mang: [0.571,0.5,0.642]")
        XCTAssertEqual(cse(e, "=PERCENTRANK(A1:A8,{5,4.5,6})", "AA1:AC1"),
                       [.number(0.571), .number(0.5), .number(0.642)],
                       "PERCENTRANK x mang: [0.571,0.5,0.642]")
        XCTAssertEqual(cse(e, "=PERCENTRANK.EXC(A1:A8,{5,6})", "AA1:AB1"),
                       [.number(0.555), .number(0.611)],
                       "PERCENTRANK.EXC x mang: [0.555,0.611]")
        XCTAssertEqual(cse(e, "=PERCENTRANK.INC(A1:A8,K1:K2)", "AA1:AA2"),
                       [.number(0.571), .number(0.642)],
                       "PERCENTRANK.INC x vung: [0.571,0.642]")
        XCTAssertEqual(cse(e, "=PERCENTRANK.INC(A1:A8,{5,6},4)", "AA1:AB1"),
                       [.number(0.5714), .number(0.6428)],
                       "PERCENTRANK.INC x mang sig 4: [0.5714,0.6428]")
        // FORECAST nâng x: đường y = 2x (known_y F1:F4, known_x E1:E4).
        XCTAssertEqual(cse(e, "=FORECAST({5,6},F1:F4,E1:E4)", "AA1:AB1"),
                       [.number(10), .number(12)],
                       "FORECAST x mang: [10,12]")
        XCTAssertEqual(cse(e, "=FORECAST.LINEAR({5,6},F1:F4,E1:E4)", "AA1:AB1"),
                       [.number(10), .number(12)],
                       "FORECAST.LINEAR x mang: [10,12]")
        XCTAssertEqual(cse(e, "=FORECAST(G1:G2,F1:F4,E1:E4)", "AA1:AA2"),
                       [.number(10), .number(12)],
                       "FORECAST x vung: [10,12]")
        XCTAssertEqual(cse(e, "=FORECAST({5,6;7,8},F1:F4,E1:E4)", "AA1:AB2"),
                       [.number(10), .number(12), .number(14), .number(16)],
                       "FORECAST x mang 2x2: [[10,12],[14,16]]")
        // Tiêu thụ cả mảng tràn: SUM / ROWS / COLUMNS.
        XCTAssertEqual(calc(e, "=SUM(RANK({9,5,1},A1:A8))"), .number(13),
                       "SUM RANK number mang: 1+4+8")
        XCTAssertEqual(calc(e, "=SUM(FORECAST({5,6},F1:F4,E1:E4))"), .number(22),
                       "SUM FORECAST x mang: 10+12")
        XCTAssertEqual(calc(e, "=SUM(PERCENTRANK.INC(A1:A8,{5,6}))"), .number(1.213),
                       "SUM PERCENTRANK.INC x mang: 0.571+0.642")
        XCTAssertEqual(calc(e, "=ROWS(RANK({9,5;1,3},A1:A8))"), .number(2),
                       "ROWS RANK number mang 2x2")
        XCTAssertEqual(calc(e, "=COLUMNS(RANK({9,5;1,3},A1:A8))"), .number(2),
                       "COLUMNS RANK number mang 2x2")
        XCTAssertEqual(calc(e, "=ROWS(FORECAST({5,6;7,8},F1:F4,E1:E4))"), .number(2),
                       "ROWS FORECAST x mang 2x2")
        // Ô đơn nhận góc trên-trái của mảng tràn.
        XCTAssertEqual(calc(e, "=RANK({9,5,1},A1:A8)"), .number(1),
                       "RANK number mang o don: goc tren-trai")
        XCTAssertEqual(calc(e, "=FORECAST({5,6},F1:F4,E1:E4)"), .number(10),
                       "FORECAST x mang o don: goc tren-trai")
        // Qua LET/LAMBDA giữ nguyên.
        XCTAssertEqual(calc(e, "=LET(v,{9,5,1},SUM(RANK(v,A1:A8)))"), .number(13),
                       "RANK number mang qua LET")
        XCTAssertEqual(calc(e, "=LAMBDA(v,SUM(RANK(v,A1:A8)))({9,5,1})"), .number(13),
                       "RANK number mang qua LAMBDA")
        XCTAssertEqual(calc(e, "=LET(x,{5,6},SUM(FORECAST(x,F1:F4,E1:E4)))"), .number(22),
                       "FORECAST x mang qua LET")
    }

    func testRankPercentRankForecastArrayErrors() {
        let e = rankForecastEngine()
        // Lỗi chỉ ở phần tử đó: giá trị không có trong danh sách -> #N/A.
        XCTAssertEqual(cse(e, "=RANK({9,10,1},A1:A8)", "AA1:AC1"),
                       [.number(1), .error("#N/A"), .number(8)],
                       "RANK gia tri ngoai danh sach: [1,#N/A,8]")
        XCTAssertEqual(cse(e, "=RANK.AVG({5,4},C1:C6)", "AA1:AB1"),
                       [.number(2), .error("#N/A")],
                       "RANK.AVG gia tri ngoai danh sach: [2,#N/A]")
        // number là chữ -> #VALUE! phần tử đó; number là ô lỗi -> lan.
        XCTAssertEqual(cse(e, "=RANK({\"x\",5},A1:A8)", "AA1:AB1"),
                       [.error("#VALUE!"), .number(4)],
                       "RANK number chu: [#VALUE!,4]")
        XCTAssertEqual(cse(e, "=RANK(D1:D2,A1:A8)", "AA1:AA2"),
                       [.number(1), .error("#N/A")],
                       "RANK number vung co loi: [1,#N/A]")
        // x ngoài [min, max] -> #N/A từng phần tử.
        XCTAssertEqual(cse(e, "=PERCENTRANK.INC(A1:A8,{5,0,10})", "AA1:AC1"),
                       [.number(0.571), .error("#N/A"), .error("#N/A")],
                       "PERCENTRANK.INC x ngoai [min,max]: [0.571,#N/A,#N/A]")
        XCTAssertEqual(cse(e, "=PERCENTRANK.EXC(A1:A8,{0,5})", "AA1:AB1"),
                       [.error("#N/A"), .number(0.555)],
                       "PERCENTRANK.EXC x ngoai [min,max]: [#N/A,0.555]")
        // significance < 1 (vô hướng, chung cho mọi phần tử) -> #NUM!.
        XCTAssertEqual(cse(e, "=PERCENTRANK.INC(A1:A8,{5,6},0)", "AA1:AB1"),
                       [.error("#NUM!"), .error("#NUM!")],
                       "PERCENTRANK.INC sig 0: [#NUM!,#NUM!]")
        // x dự báo là chữ -> #VALUE! phần tử đó.
        XCTAssertEqual(cse(e, "=FORECAST({5,\"x\"},F1:F4,E1:E4)", "AA1:AB1"),
                       [.number(10), .error("#VALUE!")],
                       "FORECAST x chu: [10,#VALUE!]")
        XCTAssertEqual(cse(e, "=FORECAST(L1:L2,F1:F4,E1:E4)", "AA1:AA2"),
                       [.number(10), .error("#VALUE!")],
                       "FORECAST x vung co chu: [10,#VALUE!]")
        // Lỗi trong mảng lan qua hàm tiêu thụ.
        XCTAssertEqual(calc(e, "=SUM(RANK({9,10},A1:A8))"), .error("#N/A"),
                       "SUM RANK number loi lan truyen")
        XCTAssertEqual(calc(e, "=SUM(PERCENTRANK.INC(A1:A8,{0,5}))"), .error("#N/A"),
                       "SUM PERCENTRANK.INC x loi lan truyen")
        XCTAssertEqual(calc(e, "=SUM(FORECAST({5,\"x\"},F1:F4,E1:E4))"), .error("#VALUE!"),
                       "SUM FORECAST x loi lan truyen")
        // Thiếu/thừa đối số -> #VALUE! như đường vô hướng.
        XCTAssertEqual(calc(e, "=RANK(A1:A8)"), .error("#VALUE!"), "RANK thieu doi so")
        XCTAssertEqual(calc(e, "=RANK(5,A1:A8,1,2)"), .error("#VALUE!"), "RANK thua doi so")
        XCTAssertEqual(calc(e, "=PERCENTRANK.INC(A1:A8)"), .error("#VALUE!"),
                       "PERCENTRANK.INC thieu doi so")
        XCTAssertEqual(calc(e, "=FORECAST(5,F1:F4)"), .error("#VALUE!"), "FORECAST thieu doi so")
    }

    func testRankPercentRankForecastArrayControls() {
        let e = rankForecastEngine()
        // Đối số giá trị vô hướng giữ nguyên hành vi cũ.
        XCTAssertEqual(calc(e, "=RANK(5,A1:A8)"), .number(4), "RANK vo huong")
        XCTAssertEqual(calc(e, "=RANK(9,A1:A8,1)"), .number(8), "RANK vo huong tang dan")
        XCTAssertEqual(calc(e, "=RANK.EQ(5,A1:A8)"), .number(4), "RANK.EQ vo huong")
        XCTAssertEqual(calc(e, "=RANK.AVG(5,C1:C6)"), .number(2), "RANK.AVG vo huong")
        XCTAssertEqual(calc(e, "=RANK.AVG(3,C1:C6)"), .number(4.5), "RANK.AVG trung vo huong")
        XCTAssertEqual(calc(e, "=RANK.AVG(3,C1:C6,1)"), .number(2.5),
                       "RANK.AVG trung vo huong tang dan")
        XCTAssertEqual(calc(e, "=PERCENTRANK.INC(A1:A8,5)"), .number(0.571),
                       "PERCENTRANK.INC vo huong")
        XCTAssertEqual(calc(e, "=PERCENTRANK(A1:A8,5)"), .number(0.571),
                       "PERCENTRANK vo huong")
        XCTAssertEqual(calc(e, "=PERCENTRANK.EXC(A1:A8,5)"), .number(0.555),
                       "PERCENTRANK.EXC vo huong")
        XCTAssertEqual(calc(e, "=PERCENTRANK.INC(A1:A8,4.5,4)"), .number(0.5),
                       "PERCENTRANK.INC vo huong sig 4")
        XCTAssertEqual(calc(e, "=FORECAST(5,F1:F4,E1:E4)"), .number(10), "FORECAST vo huong")
        XCTAssertEqual(calc(e, "=FORECAST.LINEAR(6,F1:F4,E1:E4)"), .number(12),
                       "FORECAST.LINEAR vo huong")
        // Đối số giá trị mảng/vùng 1x1 -> đường vô hướng cũ.
        XCTAssertEqual(calc(e, "=RANK({9},A1:A8)"), .number(1), "RANK number mang 1x1")
        XCTAssertEqual(calc(e, "=RANK(B1,A1:A8)"), .number(1), "RANK number vung 1x1")
        XCTAssertEqual(calc(e, "=PERCENTRANK.INC(A1:A8,{5})"), .number(0.571),
                       "PERCENTRANK.INC x mang 1x1")
        XCTAssertEqual(calc(e, "=FORECAST({5},F1:F4,E1:E4)"), .number(10),
                       "FORECAST x mang 1x1")
        // Chữ/logic trong vùng dữ liệu bị bỏ qua (8 số như cũ).
        XCTAssertEqual(calc(e, "=RANK(5,A1:A10)"), .number(4),
                       "RANK vo huong, du lieu co chu/logic")
        XCTAssertEqual(cse(e, "=RANK({9,5},A1:A10)", "AA1:AB1"),
                       [.number(1), .number(4)],
                       "RANK number mang, du lieu co chu/logic: [1,4]")
        // ref là hằng mảng vẫn #VALUE! (quy tắc lát 91, khóa lại).
        XCTAssertEqual(calc(e, "=RANK(2,{3,2,1})"), .error("#VALUE!"),
                       "RANK ref hang mang: #VALUE!")
        // Trong CSE, đối số mảng ánh xạ theo ô (đường cũ).
        XCTAssertEqual(cse(e, "=RANK({9,5,1},A1:A8)", "AA1:AC1"),
                       [.number(1), .number(4), .number(8)],
                       "RANK number mang trong CSE: [1,4,8]")
        XCTAssertEqual(cse(e, "=PERCENTRANK.INC(A1:A8,{5,4.5,6})", "AA1:AC1"),
                       [.number(0.571), .number(0.5), .number(0.642)],
                       "PERCENTRANK.INC x mang trong CSE: [0.571,0.5,0.642]")
        XCTAssertEqual(cse(e, "=FORECAST({5,6},F1:F4,E1:E4)", "AA1:AB1"),
                       [.number(10), .number(12)],
                       "FORECAST x mang trong CSE: [10,12]")
        // Giá trị vô hướng ngoài danh sách / ngoài [min, max] -> #N/A như cũ.
        XCTAssertEqual(calc(e, "=RANK(10,A1:A8)"), .error("#N/A"), "RANK vo huong ngoai danh sach")
        XCTAssertEqual(calc(e, "=PERCENTRANK.INC(A1:A8,0)"), .error("#N/A"),
                       "PERCENTRANK.INC vo huong ngoai [min,max]")
    }

    // MARK: M7 lát 181 — PROB với lower/upper là mảng/vùng/tràn
    // (Excel 365 tràn). Phân phối B1:B4 = 1,2,3,4 với C1:C4 = 0.1,0.2,
    // 0.3,0.4 (tổng 1): P(X=2)=0.2, P(X=3)=0.3, P(X=4)=0.4,
    // P(2≤X≤3)=0.5, P(2≤X≤4)=0.9, P(3≤X≤4)=0.7, P(1≤X≤2)=0.3.
    // D1:D2 = 2,3 (lower vùng dọc); E1:E2 = 3,4 (upper vùng dọc);
    // F1 neo tràn ={2,3} (tràn ngang F1:G1 — giữ G1 trống);
    // K1:K2 = 2,#N/A (lower vùng có ô lỗi); M1:M4 = 0.5,0.25,0.25,0.25
    // (tổng 1.25, sai — để khóa #NUM! từng phần tử).

    /// Dữ liệu dùng chung cho nhóm PROB lower/upper mảng.
    private func probEngine() -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Data")
        for (i, v) in [1.0, 2, 3, 4].enumerated() {
            e.setValue(.number(v), sheet: "Data", at: "B\(i + 1)")
        }
        for (i, v) in [0.1, 0.2, 0.3, 0.4].enumerated() {
            e.setValue(.number(v), sheet: "Data", at: "C\(i + 1)")
        }
        e.setValue(.number(2), sheet: "Data", at: "D1")
        e.setValue(.number(3), sheet: "Data", at: "D2")
        e.setValue(.number(3), sheet: "Data", at: "E1")
        e.setValue(.number(4), sheet: "Data", at: "E2")
        e.setFormula("={2,3}", sheet: "Data", at: "F1")
        e.setValue(.number(2), sheet: "Data", at: "K1")
        e.setValue(.error("#N/A"), sheet: "Data", at: "K2")
        for (i, v) in [0.5, 0.25, 0.25, 0.25].enumerated() {
            e.setValue(.number(v), sheet: "Data", at: "M\(i + 1)")
        }
        return e
    }

    func testProbLowerUpperArray() {
        let e = probEngine()
        // Lower là hằng mảng ngang, upper vô hướng.
        XCTAssertEqual(cse(e, "=PROB(B1:B4,C1:C4,{2,3},3)", "AA1:AB1"),
                       [.number(0.5), .number(0.3)],
                       "PROB lower mang: [0.5,0.3]")
        // Chỉ lower là mảng (không upper): P(X = lower).
        XCTAssertEqual(cse(e, "=PROB(B1:B4,C1:C4,{2,3})", "AA1:AB1"),
                       [.number(0.2), .number(0.3)],
                       "PROB lower mang khong upper: [0.2,0.3]")
        // Upper là hằng mảng ngang, lower vô hướng.
        XCTAssertEqual(cse(e, "=PROB(B1:B4,C1:C4,2,{3,4})", "AA1:AB1"),
                       [.number(0.5), .number(0.9)],
                       "PROB upper mang: [0.5,0.9]")
        // Cả lower và upper là mảng cùng hình.
        XCTAssertEqual(cse(e, "=PROB(B1:B4,C1:C4,{2,3},{3,4})", "AA1:AB1"),
                       [.number(0.5), .number(0.7)],
                       "PROB lower+upper mang: [0.5,0.7]")
        // Cả hai là mảng 2x2 -> lưới 2x2 (tránh 0.1+0.2 = 0.30000000000000004
        // theo số học IEEE — mọi tổng ở đây đều biểu diễn chính xác).
        XCTAssertEqual(cse(e, "=PROB(B1:B4,C1:C4,{2,3;3,4},{3,4;4,4})", "AA1:AB2"),
                       [.number(0.5), .number(0.7), .number(0.7), .number(0.4)],
                       "PROB lower+upper mang 2x2: [[0.5,0.7],[0.7,0.4]]")
        // Lower là vùng dọc / upper là vùng dọc.
        XCTAssertEqual(cse(e, "=PROB(B1:B4,C1:C4,D1:D2,3)", "AA1:AA2"),
                       [.number(0.5), .number(0.3)],
                       "PROB lower vung doc: [0.5,0.3]")
        XCTAssertEqual(cse(e, "=PROB(B1:B4,C1:C4,2,E1:E2)", "AA1:AA2"),
                       [.number(0.5), .number(0.9)],
                       "PROB upper vung doc: [0.5,0.9]")
        // Lower là neo tràn.
        XCTAssertEqual(cse(e, "=PROB(B1:B4,C1:C4,F1#,3)", "AA1:AB1"),
                       [.number(0.5), .number(0.3)],
                       "PROB lower tran F1#: [0.5,0.3]")
        // Phát lower dọc 2x1 với upper ngang 1x2 -> lưới 2x2.
        XCTAssertEqual(cse(e, "=PROB(B1:B4,C1:C4,{2;3},{3,4})", "AA1:AB2"),
                       [.number(0.5), .number(0.9), .number(0.3), .number(0.7)],
                       "PROB lower doc + upper ngang: [[0.5,0.9],[0.3,0.7]]")
        // Tiêu thụ cả mảng tràn: SUM / ROWS / COLUMNS.
        XCTAssertEqual(calc(e, "=SUM(PROB(B1:B4,C1:C4,{2,3},3))"), .number(0.8),
                       "SUM PROB lower mang: 0.5+0.3")
        XCTAssertEqual(calc(e, "=SUM(PROB(B1:B4,C1:C4,{2,3}))"), .number(0.5),
                       "SUM PROB lower mang khong upper: 0.2+0.3")
        XCTAssertEqual(calc(e, "=SUM(PROB(B1:B4,C1:C4,{2,3},{3,4}))"), .number(1.2),
                       "SUM PROB lower+upper mang: 0.5+0.7")
        XCTAssertEqual(calc(e, "=ROWS(PROB(B1:B4,C1:C4,{2,3;3,4},{3,4;4,4}))"), .number(2),
                       "ROWS PROB mang 2x2")
        XCTAssertEqual(calc(e, "=COLUMNS(PROB(B1:B4,C1:C4,{2,3;3,4},{3,4;4,4}))"), .number(2),
                       "COLUMNS PROB mang 2x2")
        // Ô đơn nhận góc trên-trái của mảng tràn.
        XCTAssertEqual(calc(e, "=PROB(B1:B4,C1:C4,{2,3},3)"), .number(0.5),
                       "PROB lower mang o don: goc tren-trai")
        // Qua LET/LAMBDA giữ nguyên.
        XCTAssertEqual(calc(e, "=LET(lo,{2,3},SUM(PROB(B1:B4,C1:C4,lo,3)))"), .number(0.8),
                       "PROB lower mang qua LET")
        XCTAssertEqual(calc(e, "=LAMBDA(lo,SUM(PROB(B1:B4,C1:C4,lo,3)))({2,3})"), .number(0.8),
                       "PROB lower mang qua LAMBDA")
    }

    func testProbLowerUpperArrayErrors() {
        let e = probEngine()
        // Lỗi chỉ ở phần tử đó: lower > upper -> #NUM! phần tử đó.
        XCTAssertEqual(cse(e, "=PROB(B1:B4,C1:C4,{3,2},2)", "AA1:AB1"),
                       [.error("#NUM!"), .number(0.2)],
                       "PROB lower > upper: [#NUM!,0.2]")
        // Lower là chữ -> #VALUE! phần tử đó.
        XCTAssertEqual(cse(e, "=PROB(B1:B4,C1:C4,{2,\"x\"},3)", "AA1:AB1"),
                       [.number(0.5), .error("#VALUE!")],
                       "PROB lower chu: [0.5,#VALUE!]")
        // Upper là chữ -> #VALUE! phần tử đó.
        XCTAssertEqual(cse(e, "=PROB(B1:B4,C1:C4,{2,3},{3,\"x\"})", "AA1:AB1"),
                       [.number(0.5), .error("#VALUE!")],
                       "PROB upper chu: [0.5,#VALUE!]")
        // Lower là vùng có ô lỗi -> lan nguyên vẹn phần tử đó.
        XCTAssertEqual(cse(e, "=PROB(B1:B4,C1:C4,K1:K2,3)", "AA1:AA2"),
                       [.number(0.5), .error("#N/A")],
                       "PROB lower vung co loi: [0.5,#N/A]")
        // Tổng xác suất sai -> #NUM! từng phần tử.
        XCTAssertEqual(cse(e, "=PROB(B1:B4,M1:M4,{2,3},3)", "AA1:AB1"),
                       [.error("#NUM!"), .error("#NUM!")],
                       "PROB tong xac suat sai: [#NUM!,#NUM!]")
        // Lỗi trong mảng lan qua hàm tiêu thụ.
        XCTAssertEqual(calc(e, "=SUM(PROB(B1:B4,C1:C4,{3,2},2))"), .error("#NUM!"),
                       "SUM PROB lower > upper lan truyen")
        // Lệch hình không phát được -> #VALUE! toàn bộ.
        XCTAssertEqual(calc(e, "=PROB(B1:B4,C1:C4,{2,3},{3,4,5})"), .error("#VALUE!"),
                       "PROB lech hinh 1x2 vs 1x3: #VALUE!")
        XCTAssertEqual(calc(e, "=PROB(B1:B4,C1:C4,{2,3;3,4},{3,4,5})"), .error("#VALUE!"),
                       "PROB lech hinh 2x2 vs 1x3: #VALUE!")
        // Cột 3x1 phát với hàng 1x2 -> lưới 3x2 (quy tắc phát của Excel);
        // ô (lower=4, upper=3) lower > upper -> #NUM! chỉ ô đó.
        XCTAssertEqual(cse(e, "=PROB(B1:B4,C1:C4,{2;3;4},{3,4})", "AA1:AB3"),
                       [.number(0.5), .number(0.9), .number(0.3),
                        .number(0.7), .error("#NUM!"), .number(0.4)],
                       "PROB lower cot + upper hang: [[0.5,0.9],[0.3,0.7],[#NUM!,0.4]]")
        // Thiếu/thừa đối số -> #VALUE! như đường vô hướng.
        XCTAssertEqual(calc(e, "=PROB(B1:B4)"), .error("#VALUE!"), "PROB thieu doi so")
        XCTAssertEqual(calc(e, "=PROB(B1:B4,C1:C4,2,3,4)"), .error("#VALUE!"),
                       "PROB thua doi so")
    }

    func testProbLowerUpperArrayControls() {
        let e = probEngine()
        // Lower/upper vô hướng giữ nguyên hành vi cũ.
        XCTAssertEqual(calc(e, "=PROB(B1:B4,C1:C4,2,3)"), .number(0.5), "PROB vo huong")
        XCTAssertEqual(calc(e, "=PROB(B1:B4,C1:C4,2)"), .number(0.2), "PROB vo huong khong upper")
        XCTAssertEqual(calc(e, "=PROB(B1:B4,C1:C4,1,4)"), .number(1), "PROB vo huong toan mien")
        XCTAssertEqual(calc(e, "=PROB(B1:B4,C1:C4,5)"), .number(0), "PROB vo huong gia tri vang mat")
        // Lower/upper mảng/vùng 1x1 -> đường vô hướng cũ.
        XCTAssertEqual(calc(e, "=PROB(B1:B4,C1:C4,{2},3)"), .number(0.5), "PROB lower mang 1x1")
        XCTAssertEqual(calc(e, "=PROB(B1:B4,C1:C4,2,{3})"), .number(0.5), "PROB upper mang 1x1")
        XCTAssertEqual(calc(e, "=PROB(B1:B4,C1:C4,D1,3)"), .number(0.5), "PROB lower vung 1x1")
        // Trong CSE, đối số mảng ánh xạ theo ô (đường cũ).
        XCTAssertEqual(cse(e, "=PROB(B1:B4,C1:C4,{2,3},3)", "AA1:AB1"),
                       [.number(0.5), .number(0.3)],
                       "PROB lower mang trong CSE: [0.5,0.3]")
        XCTAssertEqual(cse(e, "=PROB(B1:B4,C1:C4,2,{3,4})", "AA1:AB1"),
                       [.number(0.5), .number(0.9)],
                       "PROB upper mang trong CSE: [0.5,0.9]")
    }

    // MARK: M7 lát 182 — rà soát nhóm hàm gộp còn lại với đối số hằng mảng
    // (Excel 365). Kết quả rà soát: KHÔNG sửa engine — mọi hàm gộp đã nhận
    // hằng mảng qua flatten()/grid() đúng như Excel (SUMSQ/SUMPRODUCT/GCD/
    // LCM/MULTINOMIAL/AVEDEV/DEVSQ/GEOMEAN/HARMEAN/TRIMMEAN/SKEW/KURT/
    // STDEVA/VARA/AVERAGEA/MAXA/MINA/SLOPE/INTERCEPT/RSQ/CORREL/PEARSON/
    // COVARIANCE/STEYX/Z.TEST/T.TEST/F.TEST/CHISQ.TEST/NPV/IRR/MIRR/XNPV/
    // XIRR/SUBTOTAL/AGGREGATE/FORECAST.ETS*/TRIMRANGE/AND/OR/COUNT/COUNTA/
    // TEXTJOIN/CONCAT). Các ca đỏ ban đầu đều là kỳ vọng sai của probe,
    // đã đính chính bằng tính tay + LO probe_lat182 (33 ca: 30 khớp, 3 lệch
    // đã giải thích — CHISQ.TEST 1 hàng #NUM! theo Excel, TRIMRANGE LO 24.2
    // chưa có hàm, CONFINT dư ETS 7.2e-9). Hai đính chính chữ ký: T.TEST cặp
    // giống hệt → #DIV/0! (sd hiệu = 0, LO khớp); FORECAST.ETS.STAT KHÔNG
    // có target_date (values, timeline, statistic_type, ...) theo Microsoft
    // Learn + LO — chữ ký engine đúng, không sửa.
    func testSlice182AggregateArrayArgs() {
        let e = engine()
        // SUMSQ / SUMPRODUCT / SUMX* — tổng trên mảng.
        XCTAssertEqual(calc(e, "=SUMSQ({1,2,3})"), .number(14), "SUMSQ mang")
        XCTAssertEqual(calc(e, "=SUMPRODUCT({1,2},{3,4})"), .number(11), "SUMPRODUCT mang")
        XCTAssertEqual(calc(e, "=SUMPRODUCT({1,2,3},{4,5,6})"), .number(32), "SUMPRODUCT mang 3")
        XCTAssertEqual(calc(e, "=SUMX2MY2({1,2},{3,4})"), .number(-20), "SUMX2MY2 mang")
        XCTAssertEqual(calc(e, "=SUMX2PY2({1,2},{3,4})"), .number(30), "SUMX2PY2 mang")
        XCTAssertEqual(calc(e, "=SUMXMY2({1,2},{3,4})"), .number(8), "SUMXMY2 mang")
        // GCD / LCM / MULTINOMIAL — trải phẳng mảng.
        XCTAssertEqual(calc(e, "=GCD({6,10})"), .number(2), "GCD mang")
        XCTAssertEqual(calc(e, "=GCD(12,{6,10})"), .number(2), "GCD hon hop")
        XCTAssertEqual(calc(e, "=LCM({4,6})"), .number(12), "LCM mang")
        XCTAssertEqual(calc(e, "=MULTINOMIAL({1,2,3})"), .number(60), "MULTINOMIAL mang")
        // Thống kê mô tả — trải phẳng mảng.
        XCTAssertEqual(calc(e, "=AVEDEV({1,2,3,4})"), .number(1), "AVEDEV mang")
        XCTAssertEqual(calc(e, "=DEVSQ({1,2,3})"), .number(2), "DEVSQ mang")
        XCTAssertEqual(calc(e, "=TRIMMEAN({1,2,3,4,5},0.2)"), .number(3), "TRIMMEAN mang")
        XCTAssertEqual(calc(e, "=SKEW({1,2,3,4,5})"), .number(0), "SKEW mang")
        XCTAssertEqual(calc(e, "=KURT({1,2,3,4,5})"), .number(-1.1999999999999993), "KURT mang (dung -1.2, sai so 1 ulp)")
        XCTAssertEqual(calc(e, "=STDEVA({1,2,3})"), .number(1), "STDEVA mang")
        XCTAssertEqual(calc(e, "=VARA({1,2,3})"), .number(1), "VARA mang")
        XCTAssertEqual(calc(e, "=AVERAGEA({1,2,3})"), .number(2), "AVERAGEA mang")
        XCTAssertEqual(calc(e, "=MAXA({1,2})"), .number(2), "MAXA mang")
        XCTAssertEqual(calc(e, "=MINA({1,2})"), .number(1), "MINA mang")
        XCTAssertEqual(calc(e, "=GEOMEAN({1,2,3,4})"), .number(2.213363839400643), "GEOMEAN mang (pow-path, 1 ulp so voi exp-path)")
        XCTAssertEqual(calc(e, "=HARMEAN({1,2,4})"), .number(1.7142857142857142), "HARMEAN mang")
        // Hồi quy / tương quan — hai khối mảng.
        XCTAssertEqual(calc(e, "=SLOPE({1,2,3},{1,2,3})"), .number(1), "SLOPE mang")
        XCTAssertEqual(calc(e, "=INTERCEPT({1,2,3},{1,2,3})"), .number(0), "INTERCEPT mang")
        XCTAssertEqual(calc(e, "=RSQ({1,2,3},{1,2,3})"), .number(1), "RSQ mang")
        XCTAssertEqual(calc(e, "=CORREL({1,2,3},{1,2,3})"), .number(1), "CORREL mang")
        XCTAssertEqual(calc(e, "=PEARSON({1,2,3},{1,2,3})"), .number(1), "PEARSON mang")
        XCTAssertEqual(calc(e, "=COVARIANCE.P({1,2,3},{1,2,3})"), .number(0.6666666666666666), "COVAR.P mang")
        XCTAssertEqual(calc(e, "=COVARIANCE.S({1,2,3},{1,2,3})"), .number(1), "COVAR.S mang")
        XCTAssertEqual(calc(e, "=STEYX({1,2,3},{1,2,3})"), .number(0), "STEYX mang")
        XCTAssertEqual(calc(e, "=SLOPE({1,2},{1,2,3})"), .error("#N/A"), "SLOPE lech do dai")
        // Kiểm định — hai khối mảng. Cặp giống hệt nhau: sd hiệu = 0
        // → #DIV/0! (quy ước lát 68 theo tài liệu Microsoft).
        XCTAssertEqual(calc(e, "=Z.TEST({1,2,3},2)"), .number(0.5), "Z.TEST mang")
        XCTAssertEqual(calc(e, "=T.TEST({1,2,3},{1,2,3},2,1)"), .error("#DIV/0!"), "T.TEST cap giong het: sd hieu 0")
        XCTAssertEqual(calc(e, "=T.TEST({1,2,3},{1,2,3},2,2)"), .number(1), "T.TEST 2 mau giong het: t=0")
        XCTAssertEqual(calc(e, "=T.TEST({1,2,3},{4,5,6},2,2)"), .number(0.02131164112875673), "T.TEST 2 mau")
        XCTAssertEqual(calc(e, "=T.TEST({1,2,3},{4,5,6},2,3)"), .number(0.02131164112875673), "T.TEST Welch")
        XCTAssertEqual(calc(e, "=F.TEST({1,2,3},{1,2,3})"), .number(1), "F.TEST mang")
        // CHISQ.TEST bảng 1 hàng: df = 0 → #NUM! (quy ước lát 68 theo
        // Excel; LO làm goodness-of-fit nên khác — đã ghi nhận).
        XCTAssertEqual(calc(e, "=CHISQ.TEST({2,4},{2,4})"), .error("#NUM!"), "CHISQ.TEST 1 hang: df=0")
        XCTAssertEqual(calc(e, "=CHISQ.TEST({10,20;30,40},{10,20;30,40})"), .number(1), "CHISQ.TEST 2x2 giong het: chi2=0")
        XCTAssertEqual(calc(e, "=CHISQ.TEST({10,20;30,40},{15,15;35,35})"), .number(0.029096331741251768), "CHISQ.TEST 2x2 (dung 0.0290963317, 2 ulp)")
        // Tài chính — values là khối mảng.
        XCTAssertEqual(calc(e, "=NPV(0.1,{100,100})"), .number(173.55371900826447), "NPV mang")
        XCTAssertEqual(calc(e, "=NPV(0.1,A1:A2)"), .number(3.3884297520661155), "NPV vung (1/1.1+3/1.21, 1 ulp)")
        XCTAssertEqual(calc(e, "=IRR({-100,110})"), .number(0.09999999999999985), "IRR mang (Newton, 1 ulp)")
        XCTAssertEqual(calc(e, "=IRR({-100,110},0.5)"), .number(0.10000000000000005), "IRR mang + guess (Newton tu 0.5, 1 ulp)")
        XCTAssertEqual(calc(e, "=MIRR({-100,110},0.1,0.1)"), .number(0.10000000000000009), "MIRR mang (1 ulp)")
        // SUBTOTAL / AGGREGATE — ref là khối mảng.
        XCTAssertEqual(calc(e, "=SUBTOTAL(9,{1,2,3})"), .number(6), "SUBTOTAL mang")
        XCTAssertEqual(calc(e, "=SUBTOTAL(1,{1,2,3})"), .number(2), "SUBTOTAL avg mang")
        XCTAssertEqual(calc(e, "=AGGREGATE(9,6,{1,2,3})"), .number(6), "AGGREGATE mang")
        // PERCENTILE dữ liệu là hằng mảng (đối chứng).
        XCTAssertEqual(calc(e, "=PERCENTILE({1,2,3,4},0.5)"), .number(2.5), "PERCENTILE mang")
        // FORECAST.ETS — values/timeline là khối mảng (dư ETS 1.2e-9).
        XCTAssertEqual(calc(e, "=FORECAST.ETS(4,{2,4,6},{1,2,3})"), .number(8.00000000117577), "FORECAST.ETS mang")
        // TRIMRANGE — vùng không có ô trống thì giữ nguyên vùng.
        XCTAssertEqual(calc(e, "=SUM(TRIMRANGE(A1:B2))"), .number(10), "TRIMRANGE sum")
        XCTAssertEqual(calc(e, "=ROWS(TRIMRANGE(A1:B2))"), .number(2), "TRIMRANGE rows")
        XCTAssertEqual(calc(e, "=COLUMNS(TRIMRANGE(A1:B2))"), .number(2), "TRIMRANGE cols")
        // TRIMRANGE cắt hàng trống ở rìa: A1:A5 chỉ có A1=1, A2=3.
        XCTAssertEqual(calc(e, "=SUM(TRIMRANGE(A1:A5))"), .number(4), "TRIMRANGE cat hang trong")
        XCTAssertEqual(calc(e, "=ROWS(TRIMRANGE(A1:A5))"), .number(2), "TRIMRANGE rows sau cat")
        // SUMPRODUCT: lệch hình → #VALUE!; vùng + mảng CÙNG hình; mảng 2D;
        // chữ/logic/rỗng trong mảng tính là 0 (theo Excel, như chú thích
        // trong sumproduct); A1:A2 (2x1) với {3,4} (1x2) lệch hình → #VALUE!.
        XCTAssertEqual(calc(e, "=SUMPRODUCT({1,2},{3,4,5})"), .error("#VALUE!"), "SUMPRODUCT lech hinh")
        XCTAssertEqual(calc(e, "=SUMPRODUCT(A1:B1,{3,4})"), .number(11), "SUMPRODUCT vung ngang+mang")
        XCTAssertEqual(calc(e, "=SUMPRODUCT(A1:A2,{3;4})"), .number(15), "SUMPRODUCT vung doc+mang doc")
        XCTAssertEqual(calc(e, "=SUMPRODUCT(A1:A2,{3,4})"), .error("#VALUE!"), "SUMPRODUCT vung doc+mang ngang: lech hinh")
        XCTAssertEqual(calc(e, "=SUMPRODUCT({1,2;3,4},{5,6;7,8})"), .number(70), "SUMPRODUCT 2D")
        XCTAssertEqual(calc(e, "=SUMPRODUCT({1,\"x\"},{3,4})"), .number(3), "SUMPRODUCT chu tinh 0")
        // GCD/LCM với vùng và mảng 2D.
        XCTAssertEqual(calc(e, "=GCD(A1:A2)"), .number(1), "GCD vung (1,3)")
        XCTAssertEqual(calc(e, "=GCD({6,10;15,25})"), .number(1), "GCD mang 2D")
        XCTAssertEqual(calc(e, "=LCM(A1:A2)"), .number(3), "LCM vung (1,3)")
        // AGGREGATE bỏ qua lỗi (option 6); logic/đếm với hằng mảng.
        XCTAssertEqual(calc(e, "=AGGREGATE(1,6,{1,2,3})"), .number(2), "AGGREGATE avg mang")
        XCTAssertEqual(calc(e, "=AND({TRUE,TRUE})"), .bool(true), "AND mang")
        XCTAssertEqual(calc(e, "=AND({TRUE,FALSE})"), .bool(false), "AND mang co FALSE")
        XCTAssertEqual(calc(e, "=OR({FALSE,FALSE})"), .bool(false), "OR mang")
        XCTAssertEqual(calc(e, "=COUNT({1,\"x\",2})"), .number(2), "COUNT mang")
        XCTAssertEqual(calc(e, "=COUNTA({1,\"x\"})"), .number(2), "COUNTA mang")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\",\",TRUE,{1,2})"), .string("1,2"), "TEXTJOIN mang")
        XCTAssertEqual(calc(e, "=CONCAT({1,2})"), .string("12"), "CONCAT mang")
        // SUBTOTAL 109 (SUM, bỏ qua hàng ẩn) với hằng mảng → 6.
        XCTAssertEqual(calc(e, "=SUBTOTAL(109,{1,2,3})"), .number(6), "SUBTOTAL 109 mang")
    }
    func testSlice182AggregateArrayArgsErrors() {
        let e = engine()
        e.setValue(.error("#DIV/0!"), sheet: "Data", at: "A3")
        // AGGREGATE option 6 bỏ qua lỗi; option 0 không bỏ qua → lan truyền.
        XCTAssertEqual(calc(e, "=AGGREGATE(9,6,A1:A3)"), .number(4), "AGGREGATE bo qua loi")
        XCTAssertEqual(calc(e, "=AGGREGATE(9,0,A1:A3)"), .error("#DIV/0!"), "AGGREGATE khong bo qua loi")
        // SUMPRODUCT lan truyền lỗi trong vùng.
        XCTAssertEqual(calc(e, "=SUMPRODUCT(A1:A3,{3;4;5})"), .error("#DIV/0!"), "SUMPRODUCT lan truyen loi")
        // SUMPRODUCT bỏ qua lỗi? Không — lỗi lan truyền (đối chứng).
        XCTAssertEqual(calc(e, "=SUM(A1:A3)"), .error("#DIV/0!"), "SUM lan truyen loi")
    }
    func testSlice182AggregateArrayArgsLegacyAndA() {
        let e = engine()
        // Tên legacy.
        XCTAssertEqual(calc(e, "=ZTEST({1,2,3},2)"), .number(0.5), "ZTEST legacy")
        XCTAssertEqual(calc(e, "=TTEST({1,2,3},{4,5,6},2,2)"), .number(0.02131164112875673), "TTEST legacy")
        XCTAssertEqual(calc(e, "=FTEST({1,2,3},{1,2,3})"), .number(1), "FTEST legacy")
        XCTAssertEqual(calc(e, "=CHITEST({10,20;30,40},{10,20;30,40})"), .number(1), "CHITEST legacy")
        XCTAssertEqual(calc(e, "=COVAR({1,2,3},{1,2,3})"), .number(0.6666666666666666), "COVAR legacy")
        XCTAssertEqual(calc(e, "=SKEW.P({1,2,3,4,5})"), .number(0), "SKEW.P mang")
        // Phiên bản A: chữ → 0, TRUE → 1 trong hằng mảng.
        XCTAssertEqual(calc(e, "=STDEVPA({1,\"x\",TRUE})"), .number(0.4714045207910317), "STDEVPA mang (chu 0, TRUE 1)")
        XCTAssertEqual(calc(e, "=VARPA({1,\"x\",TRUE})"), .number(0.22222222222222224), "VARPA mang")
        XCTAssertEqual(calc(e, "=AVERAGEA({1,\"x\",TRUE})"), .number(0.6666666666666666), "AVERAGEA mang chu/TRUE")
        // MODE/MEDIAN với hằng mảng.
        XCTAssertEqual(calc(e, "=MODE.SNGL({1,2,2,3})"), .number(2), "MODE.SNGL mang")
        XCTAssertEqual(calc(e, "=MEDIAN({1,2,3,4})"), .number(2.5), "MEDIAN mang")
        XCTAssertEqual(calc(e, "=MODE({1,2,2,3})"), .number(2), "MODE mang")
        // XNPV với values là hằng mảng, dates là vùng (serial ngày Excel).
        e.setValue(.number(46023), sheet: "Data", at: "B3") // 2026-01-01
        e.setValue(.number(46204), sheet: "Data", at: "B4") // 2026-07-01
        XCTAssertEqual(calc(e, "=XNPV(0.1,{100,200},B3:B4)"), .number(290.7672240055283), "XNPV mang")
        // FORECAST.ETS.SEASONALITY trên dữ liệu tuyến tính → 1 (không mùa vụ).
        XCTAssertEqual(calc(e, "=FORECAST.ETS.SEASONALITY({2,4,6,8},{1,2,3,4})"), .number(1), "FORECAST.ETS.SEASONALITY mang")
        // FORECAST.ETS.STAT: chữ ký Excel KHÔNG có target_date
        // (values, timeline, statistic_type, ...) — đã đối chiếu Microsoft
        // Learn + LO: STAT({2,4,6},{1,2,3},1) → alpha; dạng có target
        // đầu → #VALUE! ở LO. Chuỗi làm statistic_type → #VALUE!.
        XCTAssertEqual(calc(e, "=FORECAST.ETS.STAT({2,4,6},{1,2,3},1)"), .number(0.10666250338164955), "FORECAST.ETS.STAT alpha")
        XCTAssertEqual(calc(e, "=FORECAST.ETS.STAT({2,4,6},{1,2,3},8)"), .number(1), "FORECAST.ETS.STAT step")
        XCTAssertEqual(calc(e, "=FORECAST.ETS.STAT({2,4,6},{1,2,3},\"alpha\")"), .error("#VALUE!"), "FORECAST.ETS.STAT chu")
        // XIRR với values là hằng mảng, dates là vùng (Newton dừng khi
        // |NPV| ~3e-8 — nghiệm đúng 0.2119129799, sai số 7e-10).
        XCTAssertEqual(calc(e, "=XIRR({-100,110},B3:B4)"), .number(0.21191298067569736), "XIRR mang")
        // SUMPRODUCT 1 đối số.
        XCTAssertEqual(calc(e, "=SUMPRODUCT({1,2,3})"), .number(6), "SUMPRODUCT 1 doi so")
    }

    // MARK: M7 lát 186 — rà soát nhóm hàm gộp logic / nối chuỗi còn lại
    // (AND/OR/XOR/CONCAT/TEXTJOIN) với đối số mảng/vùng/tràn (Excel 365).
    // Đính chính lát 182: lát 182 chỉ kiểm TEXTJOIN(",",TRUE,{1,2})
    // (đối số văn bản là mảng — đã gộp đúng) và AND({TRUE,FALSE}); chưa
    // kiểm phân cách / bỏ-qua-trống của TEXTJOIN khi là mảng — đó mới là
    // khoảng trống. Kết quả rà soát (probe_lat186, 64 ca: LO khớp 40, lệch
    // đã giải thích 24 — LO không ép chữ viết thẳng thành logic, không
    // nối TRUE thành "TRUE", không tràn TEXTJOIN theo phân cách mảng):
    // - AND/OR: gộp qua flatten() đã đúng Excel — khóa bằng test, không sửa.
    // - CONCAT: trải phẳng qua grid() đã đúng Excel — khóa bằng test, không sửa.
    // - XOR: gộp qua grid() đã đúng, NHƯNG chuỗi viết thẳng bị ném #VALUE!
    //   (XOR("TRUE") phải TRUE như AND/OR — ép "TRUE"/"FALSE" trực tiếp,
    //   "abc" → #VALUE!); sửa xor() sang flatten() như logical().
    // - TEXTJOIN: phân cách (đối số 1) và bỏ-qua-trống (đối số 2) là mảng/
    //   vùng/tràn nhiều ô thì Excel 365 nâng theo từng phần tử (tràn);
    //   engine cũ chỉ lấy phần tử góc trên-trái (phân cách mảng) hoặc
    //   #VALUE! (phân cách là vùng); thêm liftTextJoin theo mẫu liftProb
    //   (lát 181): phát broadcast, lỗi chỉ ở phần tử đó, lệch hình → #VALUE!.

    /// Engine dùng chung cho nhóm TEXTJOIN lát 186: F1="," F2=";" (vùng phân
    /// cách); G1=TRUE G2=FALSE (vùng bỏ-qua-trống); H1={",",";"} neo tràn;
    /// K1=TRUE, K2=1/0 (vùng có ô lỗi).
    private func textJoinEngine() -> FormulaEngine {
        let e = engine()
        e.setValue(.string(","), sheet: "Data", at: "F1")
        e.setValue(.string(";"), sheet: "Data", at: "F2")
        e.setValue(.bool(true), sheet: "Data", at: "G1")
        e.setValue(.bool(false), sheet: "Data", at: "G2")
        e.setFormula("={\",\",\";\"}", sheet: "Data", at: "H1")
        e.setValue(.bool(true), sheet: "Data", at: "K1")
        e.setFormula("=1/0", sheet: "Data", at: "K2")
        return e
    }

    func testSlice186LogicalArrayAggregate() {
        let e = engine()
        // Hằng mảng: gộp toàn bộ thành một giá trị logic.
        XCTAssertEqual(calc(e, "=AND({TRUE,FALSE})"), .bool(false), "AND mang")
        XCTAssertEqual(calc(e, "=AND({TRUE,TRUE})"), .bool(true), "AND mang toan TRUE")
        XCTAssertEqual(calc(e, "=OR({FALSE,FALSE})"), .bool(false), "OR mang")
        XCTAssertEqual(calc(e, "=OR({TRUE,FALSE})"), .bool(true), "OR mang co TRUE")
        XCTAssertEqual(calc(e, "=XOR({TRUE,FALSE})"), .bool(true), "XOR mang le")
        XCTAssertEqual(calc(e, "=XOR({TRUE,TRUE})"), .bool(false), "XOR mang chan")
        XCTAssertEqual(calc(e, "=XOR({TRUE,FALSE,TRUE})"), .bool(false), "XOR mang 2 TRUE")
        // Chữ trong mảng bị bỏ qua (LO #VALUE! — Excel bỏ qua, đã giải thích).
        XCTAssertEqual(calc(e, "=AND({TRUE,\"x\"})"), .bool(true), "AND mang co chu")
        XCTAssertEqual(calc(e, "=XOR({TRUE,\"x\"})"), .bool(true), "XOR mang co chu")
        // Số ép thành logic (khác 0 → TRUE).
        XCTAssertEqual(calc(e, "=AND({1,0})"), .bool(false), "AND mang so")
        XCTAssertEqual(calc(e, "=XOR({1,0})"), .bool(true), "XOR mang so")
        XCTAssertEqual(calc(e, "=XOR(1,1)"), .bool(false), "XOR(1,1)")
        XCTAssertEqual(calc(e, "=XOR(1,0,0)"), .bool(true), "XOR(1,0,0)")
        // Giá trị lỗi trong hằng mảng lan truyền (LO #N/A — khác biệt đã biết).
        XCTAssertEqual(calc(e, "=AND({TRUE,#DIV/0!})"), .error("#DIV/0!"), "AND mang co loi")
        XCTAssertEqual(calc(e, "=XOR({TRUE,#DIV/0!})"), .error("#DIV/0!"), "XOR mang co loi")
        // Chuỗi viết thẳng ép trực tiếp (LO #VALUE! — Excel ép, đã giải thích).
        XCTAssertEqual(calc(e, "=AND(\"TRUE\")"), .bool(true), "AND chu TRUE")
        XCTAssertEqual(calc(e, "=OR(\"FALSE\")"), .bool(false), "OR chu FALSE")
        XCTAssertEqual(calc(e, "=XOR(\"TRUE\")"), .bool(true), "XOR chu TRUE")
        XCTAssertEqual(calc(e, "=XOR(\"FALSE\")"), .bool(false), "XOR chu FALSE")
        XCTAssertEqual(calc(e, "=XOR(\"abc\")"), .error("#VALUE!"), "XOR chu khong ep duoc")
        XCTAssertEqual(calc(e, "=AND(TRUE,\"x\")"), .error("#VALUE!"), "AND chu khong ep duoc")
        XCTAssertEqual(calc(e, "=XOR(TRUE,\"x\")"), .error("#VALUE!"), "XOR chu khong ep duoc")
        // Không có giá trị logic nào → #VALUE!.
        XCTAssertEqual(calc(e, "=AND({\"x\",\"y\"})"), .error("#VALUE!"), "AND toan chu")
        XCTAssertEqual(calc(e, "=XOR({\"x\"})"), .error("#VALUE!"), "XOR toan chu")
        XCTAssertEqual(calc(e, "=AND({\"\"})"), .error("#VALUE!"), "AND chu rong")
        // Sai số lượng đối số.
        XCTAssertEqual(calc(e, "=AND()"), .error("#VALUE!"), "AND 0 doi so")
        XCTAssertEqual(calc(e, "=XOR()"), .error("#VALUE!"), "XOR 0 doi so")
        XCTAssertEqual(calc(e, "=AND(TRUE)"), .bool(true), "AND 1 doi so")
        // Vùng: chữ/ô trống bị bỏ qua, số ép logic, lỗi lan truyền.
        e.setValue(.bool(true), sheet: "Data", at: "E1")
        e.setValue(.bool(false), sheet: "Data", at: "E2")
        e.setValue(.bool(true), sheet: "Data", at: "E3")
        XCTAssertEqual(calc(e, "=AND(E1:E3)"), .bool(false), "AND vung logic")
        XCTAssertEqual(calc(e, "=OR(E1:E3)"), .bool(true), "OR vung logic")
        XCTAssertEqual(calc(e, "=XOR(E1:E3)"), .bool(false), "XOR vung logic 2 TRUE")
        XCTAssertEqual(calc(e, "=AND(A1:B2)"), .bool(true), "AND vung so")
        XCTAssertEqual(calc(e, "=XOR(A1:B2)"), .bool(false), "XOR vung so 4 so khac 0")
        e.setValue(.bool(true), sheet: "Data", at: "K1")
        e.setFormula("=1/0", sheet: "Data", at: "K2")
        XCTAssertEqual(calc(e, "=AND(K1:K2)"), .error("#DIV/0!"), "AND vung co loi")
        XCTAssertEqual(calc(e, "=XOR(K1:K2)"), .error("#DIV/0!"), "XOR vung co loi")
        // Tham chiếu tràn (LO không có toán tử # — chỉ có giá trị engine).
        // Neo ở M1 để không chặn bởi E1/K1 đã có giá trị.
        e.setFormula("={TRUE,FALSE}", sheet: "Data", at: "M1")
        XCTAssertEqual(calc(e, "=AND(M1#)"), .bool(false), "AND tran")
        XCTAssertEqual(calc(e, "=XOR(M1#)"), .bool(true), "XOR tran")
        XCTAssertEqual(calc(e, "=SUM(AND(M1#))"), .number(0), "AND tran qua SUM")
    }

    func testSlice186ConcatArrayArgs() {
        let e = engine()
        XCTAssertEqual(calc(e, "=CONCAT({1,2})"), .string("12"), "CONCAT mang ngang")
        XCTAssertEqual(calc(e, "=CONCAT({1,2;3,4})"), .string("1234"), "CONCAT mang 2x2")
        XCTAssertEqual(calc(e, "=CONCAT(\"a\",{\"b\",\"c\"})"), .string("abc"), "CONCAT hon hop")
        XCTAssertEqual(calc(e, "=CONCAT(A1:B2)"), .string("1234"), "CONCAT vung")
        XCTAssertEqual(calc(e, "=CONCAT(TRUE,1,\"x\")"), .string("TRUE1x"), "CONCAT logic/so/chu")
        XCTAssertEqual(calc(e, "=CONCAT({1,2},3)"), .string("123"), "CONCAT mang + vo huong")
        XCTAssertEqual(calc(e, "=CONCAT(1/0)"), .error("#DIV/0!"), "CONCAT loi lan truyen")
        XCTAssertEqual(calc(e, "=CONCAT(\"\")"), .string(""), "CONCAT chu rong")
        XCTAssertEqual(calc(e, "=CONCAT({\"\";\"x\"})"), .string("x"), "CONCAT mang co rong")
        XCTAssertEqual(calc(e, "=CONCAT(A1:B2,C1)"), .string("1234"), "CONCAT vung + o rong")
        XCTAssertEqual(calc(e, "=CONCAT()"), .error("#VALUE!"), "CONCAT 0 doi so")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=CONCAT(D1#)"), .string("123"), "CONCAT tran")
        XCTAssertEqual(calc(e, "=CONCAT(D1#,\"x\")"), .string("123x"), "CONCAT tran + chu")
        // CONCAT trong CSE vẫn gộp toàn bộ (không nâng theo ô — như SUM
        // trong CSE: mỗi ô đều nhận chuỗi nối của cả mảng).
        XCTAssertEqual(cse(e, "=CONCAT({1,2})", "AA1:AB1"),
                       [.string("12"), .string("12")],
                       "CONCAT mang trong CSE: moi o deu nhan chuoi gop")
    }

    func testSlice186TextJoinLift() {
        let e = textJoinEngine()
        // Phân cách là hằng mảng ngang → tràn ngang.
        e.setFormula("=TEXTJOIN({\",\",\";\"},TRUE,\"a\",\"b\")", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .string("a,b"), "TEXTJOIN phan cach mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .string("a;b"), "TEXTJOIN phan cach mang [2]")
        // Bỏ-qua-trống là hằng mảng ngang → tràn ngang.
        e.setFormula("=TEXTJOIN(\",\",{TRUE,FALSE},\"a\",\"\",\"b\")", sheet: "Data", at: "Z3")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z3"), .string("a,b"), "TEXTJOIN bo-trong mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA3"), .string("a,,b"), "TEXTJOIN bo-trong mang [2]")
        // Cả hai là mảng cùng hình → nâng theo từng phần tử.
        e.setFormula("=TEXTJOIN({\",\",\";\"},{TRUE,FALSE},\"a\",\"\",\"b\")", sheet: "Data", at: "Z5")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z5"), .string("a,b"), "TEXTJOIN ca hai mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA5"), .string("a;;b"), "TEXTJOIN ca hai mang [2]")
        // Phân cách là vùng dọc → tràn dọc.
        e.setFormula("=TEXTJOIN(F1:F2,TRUE,\"a\",\"b\")", sheet: "Data", at: "Z7")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z7"), .string("a,b"), "TEXTJOIN phan cach vung [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z8"), .string("a;b"), "TEXTJOIN phan cach vung [2]")
        // Phân cách là neo tràn.
        e.setFormula("=TEXTJOIN(H1#,TRUE,\"a\",\"b\")", sheet: "Data", at: "Z10")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z10"), .string("a,b"), "TEXTJOIN phan cach tran [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA10"), .string("a;b"), "TEXTJOIN phan cach tran [2]")
        // Phân cách 2x2 → lưới 2x2.
        e.setFormula("=TEXTJOIN({\",\",\";\";\":\",\"|\"},TRUE,\"a\",\"b\")", sheet: "Data", at: "Z12")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z12"), .string("a,b"), "TEXTJOIN phan cach 2x2 [1,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA12"), .string("a;b"), "TEXTJOIN phan cach 2x2 [1,2]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z13"), .string("a:b"), "TEXTJOIN phan cach 2x2 [2,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA13"), .string("a|b"), "TEXTJOIN phan cach 2x2 [2,2]")
        // Phát broadcast: phân cách ngang 1x2 với bỏ-qua-trống dọc 3x1 → 3x2.
        e.setFormula("=TEXTJOIN({\",\",\";\"},{TRUE;FALSE;TRUE},\"a\",\"\",\"b\")", sheet: "Data", at: "Z15")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z15"), .string("a,b"), "TEXTJOIN phat [1,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA15"), .string("a;b"), "TEXTJOIN phat [1,2]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z16"), .string("a,,b"), "TEXTJOIN phat [2,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA16"), .string("a;;b"), "TEXTJOIN phat [2,2]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z17"), .string("a,b"), "TEXTJOIN phat [3,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA17"), .string("a;b"), "TEXTJOIN phat [3,2]")
        // Lỗi chỉ ở phần tử đó.
        e.setFormula("=TEXTJOIN({\",\",\";\"},TRUE,1/0)", sheet: "Data", at: "Z19")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z19"), .error("#DIV/0!"), "TEXTJOIN loi phan tu [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA19"), .error("#DIV/0!"), "TEXTJOIN loi phan tu [2]")
        // Lệch hình không phát được → #VALUE! toàn bộ.
        XCTAssertEqual(calc(e, "=TEXTJOIN({\",\",\";\";\":\",\"|\"},{TRUE,FALSE,TRUE},\"a\",\"\",\"b\")"),
                       .error("#VALUE!"), "TEXTJOIN lech hinh 2x2 vs 1x3")
        // Tiêu thụ mảng tràn: INDEX / COLUMNS / LET.
        XCTAssertEqual(calc(e, "=INDEX(TEXTJOIN({\",\",\";\"},TRUE,\"a\",\"b\"),1,2)"), .string("a;b"),
                       "INDEX TEXTJOIN nang")
        XCTAssertEqual(calc(e, "=COLUMNS(TEXTJOIN({\",\",\";\"},TRUE,\"a\",\"b\"))"), .number(2),
                       "COLUMNS TEXTJOIN nang")
        XCTAssertEqual(calc(e, "=LET(d,{\",\",\";\"},INDEX(TEXTJOIN(d,TRUE,\"a\",\"b\"),1,2))"), .string("a;b"),
                       "TEXTJOIN nang qua LET")
    }

    func testSlice186TextJoinControls() {
        let e = textJoinEngine()
        // Vô hướng giữ nguyên hành vi cũ.
        XCTAssertEqual(calc(e, "=TEXTJOIN(\",\",TRUE,\"a\",\"b\")"), .string("a,b"), "TEXTJOIN vo huong")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\",\",TRUE,{\"a\",\"b\"},{\"c\",\"d\"})"), .string("a,b,c,d"),
                       "TEXTJOIN van ban mang")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\",\",TRUE,A1:B2)"), .string("1,2,3,4"), "TEXTJOIN van ban vung")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\",\",FALSE,\"a\",\"\",\"b\")"), .string("a,,b"), "TEXTJOIN giu rong")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\",\",TRUE,\"a\",\"\",\"b\")"), .string("a,b"), "TEXTJOIN bo rong")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\",\",TRUE,{\"a\",\"\";\"b\",\"c\"})"), .string("a,b,c"),
                       "TEXTJOIN van ban mang 2D")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\"\",TRUE,\"a\",\"b\")"), .string("ab"), "TEXTJOIN phan cach rong")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\",\",TRUE,\"a\")"), .string("a"), "TEXTJOIN 1 chuoi")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\",\",TRUE,1/0)"), .error("#DIV/0!"), "TEXTJOIN van ban loi")
        XCTAssertEqual(calc(e, "=TEXTJOIN(1/0,TRUE,\"a\")"), .error("#DIV/0!"), "TEXTJOIN phan cach loi")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\",\",TRUE)"), .error("#VALUE!"), "TEXTJOIN thieu doi so")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\",\",TRUE,\"a\",\"b\",\"c\")"), .string("a,b,c"), "TEXTJOIN nhieu chuoi")
        // Phân cách / bỏ-qua-trống 1x1 → đường vô hướng cũ.
        XCTAssertEqual(calc(e, "=TEXTJOIN({\",\"},TRUE,\"a\",\"b\")"), .string("a,b"), "TEXTJOIN phan cach 1x1")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\",\",{TRUE},\"a\",\"\",\"b\")"), .string("a,b"), "TEXTJOIN bo-trong 1x1")
        XCTAssertEqual(calc(e, "=TEXTJOIN(F1,TRUE,\"a\",\"b\")"), .string("a,b"), "TEXTJOIN phan cach vung 1x1")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\",\",G1,\"a\",\"\",\"b\")"), .string("a,b"), "TEXTJOIN bo-trong vung 1x1")
        // Phân cách là số → ép thành chuỗi; bỏ-qua-trống là số → ép logic.
        XCTAssertEqual(calc(e, "=TEXTJOIN(1,TRUE,\"a\",\"b\")"), .string("a1b"), "TEXTJOIN phan cach so")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\",\",1,\"a\",\"\",\"b\")"), .string("a,b"), "TEXTJOIN bo-trong so 1")
        XCTAssertEqual(calc(e, "=TEXTJOIN(\",\",0,\"a\",\"\",\"b\")"), .string("a,,b"), "TEXTJOIN bo-trong so 0")
        // Bỏ-qua-trống là chữ không ép được → #VALUE! từng phần tử.
        e.setFormula("=TEXTJOIN({\",\",\";\"},\"x\",\"a\",\"b\")", sheet: "Data", at: "Z21")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z21"), .error("#VALUE!"), "TEXTJOIN bo-trong chu [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA21"), .error("#VALUE!"), "TEXTJOIN bo-trong chu [2]")
        // Trong CSE, phân cách mảng ánh xạ theo ô (đường cũ) — cùng giá trị.
        XCTAssertEqual(cse(e, "=TEXTJOIN({\",\",\";\"},TRUE,\"a\",\"b\")", "AA1:AB1"),
                       [.string("a,b"), .string("a;b")],
                       "TEXTJOIN phan cach mang trong CSE")
        XCTAssertEqual(cse(e, "=TEXTJOIN(F1:F2,TRUE,\"a\",\"b\")", "AA1:AA2"),
                       [.string("a,b"), .string("a;b")],
                       "TEXTJOIN phan cach vung trong CSE")
    }

    // MARK: M7 lát 183 — ROW/COLUMN/ADDRESS với đối số mảng/vùng/tràn.

    func testSlice183RowColumnRangeSpill() {
        let e = engine()
        // ROW/COLUMN của vùng nhiều ô tràn theo Excel 365.
        XCTAssertEqual(calc(e, "=SUM(ROW(A1:A3))"), .number(6), "ROW(A1:A3) = {1;2;3}")
        XCTAssertEqual(calc(e, "=SUM(COLUMN(A1:C1))"), .number(6), "COLUMN(A1:C1) = {1,2,3}")
        XCTAssertEqual(calc(e, "=SUM(ROW(A1:B2))"), .number(3), "ROW(A1:B2) = {1;2}")
        XCTAssertEqual(calc(e, "=SUM(COLUMN(A1:B2))"), .number(3), "COLUMN(A1:B2) = {1,2}")
        // Đọc trực tiếp lưới tràn: neo G1 tràn xuống G1:G3 / sang G5:I5.
        e.setFormula("=ROW(A1:A3)", sheet: "Data", at: "G1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "G1"), .number(1))
        XCTAssertEqual(e.value(sheet: "Data", at: "G2"), .number(2))
        XCTAssertEqual(e.value(sheet: "Data", at: "G3"), .number(3))
        e.setFormula("=COLUMN(A1:C1)", sheet: "Data", at: "G5")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "G5"), .number(1))
        XCTAssertEqual(e.value(sheet: "Data", at: "H5"), .number(2))
        XCTAssertEqual(e.value(sheet: "Data", at: "I5"), .number(3))
        // Ô đơn và không đối số giữ vô hướng như cũ.
        XCTAssertEqual(calc(e, "=ROW(A1)"), .number(1))
        XCTAssertEqual(calc(e, "=COLUMN(B2)"), .number(2))
        XCTAssertEqual(calc(e, "=ROW()"), .number(99), "o cong thuc Z99")
        XCTAssertEqual(calc(e, "=COLUMN()"), .number(26))
        // INDEX đọc phần tử của lưới tràn.
        XCTAssertEqual(calc(e, "=INDEX(ROW(A1:A3),2)"), .number(2))
        XCTAssertEqual(calc(e, "=INDEX(COLUMN(A1:C1),3)"), .number(3))
    }

    func testSlice183RowColumnArrayErrors() {
        let e = engine()
        // Hằng mảng / kết quả hàm trả mảng KHÔNG phải tham chiếu → #VALUE! (Excel).
        XCTAssertEqual(calc(e, "=ROW({1,2})"), .error("#VALUE!"), "hang mang khong phai tham chieu")
        XCTAssertEqual(calc(e, "=COLUMN({1;2})"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=ROW(SEQUENCE(3))"), .error("#VALUE!"), "SEQUENCE tra mang, khong phai tham chieu")
        XCTAssertEqual(calc(e, "=ROW(\"A1\")"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=ROW(5)"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=ROW(#DIV/0!)"), .error("#DIV/0!"), "loi lan truyen")
    }

    func testSlice183RowColumnSpillRef() {
        let e = engine()
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.setFormula("=SEQUENCE(2,2)", sheet: "Data", at: "F1")
        XCTAssertEqual(calc(e, "=SUM(ROW(D1#))"), .number(6), "ROW tran D1:D3 = {1;2;3}")
        XCTAssertEqual(calc(e, "=SUM(COLUMN(F1#))"), .number(13), "COLUMN tran F1:G2 = {6,7}")
        XCTAssertEqual(calc(e, "=ROW(D1#)"), .number(1), "neo")
        XCTAssertEqual(calc(e, "=COLUMN(F1#)"), .number(6), "neo")
        XCTAssertEqual(calc(e, "=INDEX(ROW(D1#),3)"), .number(3))
        XCTAssertEqual(calc(e, "=INDEX(COLUMN(F1#),2)"), .number(7))
        // Biến LET giữ tràn.
        XCTAssertEqual(calc(e, "=LET(t,D1#,SUM(ROW(t)))"), .number(6), "bien LET giu neo tran")
    }

    func testSlice183RowColumnCSE() {
        let e = engine()
        // Trong CSE, ROW/COLUMN ánh xạ theo vị trí từng ô như scalar().
        XCTAssertEqual(cse(e, "=ROW(A1:A3)", "D1:D3"),
                       [.number(1), .number(2), .number(3)])
        XCTAssertEqual(cse(e, "=COLUMN(A1:C1)", "D1:F1"),
                       [.number(1), .number(2), .number(3)])
        XCTAssertEqual(cse(e, "=ROW(A1:B2)", "D1:D2"),
                       [.number(1), .number(2)])
        XCTAssertEqual(cse(e, "=COLUMN(A1:B2)", "D1:E1"),
                       [.number(1), .number(2)])
    }

    func testSlice183AddressArrayArgs() {
        let e = engine()
        // Một đối số là mảng/vùng → nâng theo từng phần tử.
        XCTAssertEqual(calc(e, "=INDEX(ADDRESS({1,2},1),2)"), .string("$A$2"))
        XCTAssertEqual(calc(e, "=INDEX(ADDRESS(1,{1,2}),2)"), .string("$B$1"))
        XCTAssertEqual(calc(e, "=INDEX(ADDRESS({1,2},1,4),2)"), .string("A2"))
        XCTAssertEqual(calc(e, "=INDEX(ADDRESS({1,2},1,1,TRUE,\"Data\"),2)"), .string("Data!$A$2"))
        // Đọc trực tiếp lưới tràn.
        e.setFormula("=ADDRESS({1,2},1)", sheet: "Data", at: "G1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "G1"), .string("$A$1"))
        XCTAssertEqual(e.value(sheet: "Data", at: "H1"), .string("$A$2"))
        // Vùng làm đối số: giá trị từng ô làm hàng/cột (LO ca 26/27 trả
        // #VALUE! — khác biệt đã biết của oracle, engine theo Excel).
        XCTAssertEqual(calc(e, "=INDEX(ADDRESS(A1:A2,1),2)"), .string("$A$3"), "A1:A2 = {1;3}")
        // Hai lưới: phát broadcast như liftProb (lát 181) — cùng hình thì
        // từng phần tử, một chiều 1 thì phát; LO đối chứng ca 24/25.
        XCTAssertEqual(calc(e, "=INDEX(ADDRESS({1,2},{1,2}),1,2)"), .string("$B$2"), "cung hinh 1x2")
        XCTAssertEqual(calc(e, "=INDEX(ADDRESS({1,2},{1,2}),2,1)"), .error("#REF!"), "chi 1 hang")
        XCTAssertEqual(calc(e, "=INDEX(ADDRESS({1;2},{1,2}),2,2)"), .string("$B$2"), "2x1 x 1x2 -> 2x2")
        XCTAssertEqual(calc(e, "=INDEX(ADDRESS({1;2},{1,2}),1,1)"), .string("$A$1"))
        // Lệch hình không phát được → #VALUE! toàn bộ.
        XCTAssertEqual(calc(e, "=ADDRESS({1,2},{1,2,3})"), .error("#VALUE!"), "1x2 vs 1x3")
        // Lỗi theo từng phần tử.
        XCTAssertEqual(calc(e, "=INDEX(ADDRESS({1,0},1),2)"), .error("#VALUE!"), "hang 0")
        XCTAssertEqual(calc(e, "=ADDRESS({1,2},0)"), .error("#VALUE!"), "cot 0 lan ca luoi")
        // Vô hướng giữ nguyên đường cũ.
        XCTAssertEqual(calc(e, "=ADDRESS(1,1)"), .string("$A$1"))
        XCTAssertEqual(calc(e, "=ADDRESS(0,1)"), .error("#VALUE!"))
    }

    func testSlice183ReferenceLockIns() {
        let e = engine()
        XCTAssertEqual(calc(e, "=ROWS({1,2;3,4})"), .number(2))
        XCTAssertEqual(calc(e, "=COLUMNS({1,2;3,4})"), .number(2))
        XCTAssertEqual(calc(e, "=ROWS(A1:B2)"), .number(2))
        XCTAssertEqual(calc(e, "=AREAS({1,2})"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=FORMULATEXT(A1:B2)"), .error("#VALUE!"))
        XCTAssertEqual(calc(e, "=ROW((A1:B2,C3:D4))"), .error("#VALUE!"), "hop nhat khong phai tham chieu don")
    }

    // MARK: M7 lát 187 — SERIESSUM + NETWORKDAYS/WORKDAY (+INTL) với đối số
    // mảng/vùng/tràn (Excel 365): nâng các đối số GIÁ TRỊ theo từng phần
    // tử — x/n/m của SERIESSUM; start/end của NETWORKDAYS, start/days của
    // WORKDAY — còn các đối số KHỐI giữ nguyên cả khối: hệ số của SERIESSUM
    // (lấy qua grid() theo thiết kế), holidays (vùng lấy làm một khối),
    // weekend của INTL (mã cuối tuần vô hướng). Theo mẫu liftProb (lát 181):
    // phát broadcast, lỗi chỉ ở phần tử đó, lệch hình → #VALUE! toàn bộ;
    // trong CSE trả nil để đường vô hướng cũ ánh xạ theo ô. Giới hạn:
    // weekend là mảng/vùng → #VALUE! từng phần tử (không nâng); n/m của
    // SERIESSUM là mảng thì nâng như x (cùng quy tắc nâng đối số vô hướng).
    // Serial ngày: 45292 = 2024-01-01 (Thứ 2), 45296 = 2024-01-05 (Thứ 6),
    // 45297 = 2024-01-06 (Thứ 7), 45299 = 2024-01-08 (Thứ 2),
    // 45300 = 2024-01-09 (Thứ 3), 45303 = 2024-01-12 (Thứ 6).

    /// Engine dùng chung cho lát 187: C1:C3 = 1,2,3 (hệ số SERIESSUM);
    /// D1 = SEQUENCE(3) neo tràn {1;2;3}; E1:E2 = 1,2 (vùng x);
    /// F1:F2 = 45292,45299 (vùng ngày bắt đầu); G1:G2 = 1,2 (vùng số ngày);
    /// H1:H2 = 45293,45294 (vùng ngày lễ 2024-01-02/03);
    /// M1 = {45292;45299} neo tràn ngày bắt đầu.
    private func seriesDateEngine() -> FormulaEngine {
        let e = engine()
        e.setValue(.number(1), sheet: "Data", at: "C1")
        e.setValue(.number(2), sheet: "Data", at: "C2")
        e.setValue(.number(3), sheet: "Data", at: "C3")
        e.setFormula("=SEQUENCE(3)", sheet: "Data", at: "D1")
        e.setValue(.number(1), sheet: "Data", at: "E1")
        e.setValue(.number(2), sheet: "Data", at: "E2")
        e.setValue(.number(45292), sheet: "Data", at: "F1")
        e.setValue(.number(45299), sheet: "Data", at: "F2")
        e.setValue(.number(1), sheet: "Data", at: "G1")
        e.setValue(.number(2), sheet: "Data", at: "G2")
        e.setValue(.number(45293), sheet: "Data", at: "H1")
        e.setValue(.number(45294), sheet: "Data", at: "H2")
        e.setFormula("={45292;45299}", sheet: "Data", at: "M1")
        return e
    }

    func testSlice187SeriesSumLift() {
        let e = seriesDateEngine()
        // x là hằng mảng ngang → tràn ngang.
        e.setFormula("=SERIESSUM({1,2},0,1,{1,1})", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(2), "SERIESSUM x mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(3), "SERIESSUM x mang [2]")
        // n là hằng mảng ngang → tràn ngang.
        e.setFormula("=SERIESSUM(2,{0,1},1,{1,1})", sheet: "Data", at: "Z3")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z3"), .number(3), "SERIESSUM n mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA3"), .number(6), "SERIESSUM n mang [2]")
        // x và n cùng hình → nâng theo từng phần tử.
        e.setFormula("=SERIESSUM({1,2},{0,1},1,{1,1})", sheet: "Data", at: "Z5")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z5"), .number(2), "SERIESSUM x+n mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA5"), .number(6), "SERIESSUM x+n mang [2]")
        // x là vùng dọc → tràn dọc; hệ số là vùng giữ nguyên cả khối.
        e.setFormula("=SERIESSUM(E1:E2,0,1,C1:C2)", sheet: "Data", at: "Z7")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z7"), .number(3), "SERIESSUM x vung [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z8"), .number(5), "SERIESSUM x vung [2]")
        // Hệ số là vùng 3 ô giữ nguyên cả khối cho từng x.
        e.setFormula("=SERIESSUM({1,2},0,1,C1:C3)", sheet: "Data", at: "Z10")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z10"), .number(6), "SERIESSUM he-so vung [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA10"), .number(17), "SERIESSUM he-so vung [2]")
        // m là hằng mảng ngang → tràn ngang.
        e.setFormula("=SERIESSUM(2,0,{1,2},{1,1})", sheet: "Data", at: "Z12")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z12"), .number(3), "SERIESSUM m mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA12"), .number(5), "SERIESSUM m mang [2]")
        // Phát broadcast: x ngang 1x2 với n dọc 2x1 → 2x2.
        e.setFormula("=SERIESSUM({1,2},{0;1},1,{1,1})", sheet: "Data", at: "Z14")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z14"), .number(2), "SERIESSUM phat [1,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA14"), .number(3), "SERIESSUM phat [1,2]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z15"), .number(2), "SERIESSUM phat [2,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA15"), .number(6), "SERIESSUM phat [2,2]")
        // x là neo tràn.
        e.setFormula("=SERIESSUM(D1#,0,1,{1,1})", sheet: "Data", at: "Z17")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z17"), .number(2), "SERIESSUM x tran [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z18"), .number(3), "SERIESSUM x tran [2]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z19"), .number(4), "SERIESSUM x tran [3]")
        // Lỗi chỉ ở phần tử đó.
        e.setFormula("=SERIESSUM({1,\"x\"},0,1,{1,1})", sheet: "Data", at: "Z21")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z21"), .number(2), "SERIESSUM loi phan tu [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA21"), .error("#VALUE!"), "SERIESSUM loi phan tu [2]")
        // Lệch hình không phát được → #VALUE! toàn bộ.
        XCTAssertEqual(calc(e, "=SERIESSUM({1,2},{0,1,2},1,{1,1})"),
                       .error("#VALUE!"), "SERIESSUM lech hinh 1x2 vs 1x3")
        // Tiêu thụ mảng tràn: SUM / INDEX / LET.
        XCTAssertEqual(calc(e, "=SUM(SERIESSUM({1,2},0,1,{1,1}))"), .number(5),
                       "SUM SERIESSUM nang")
        XCTAssertEqual(calc(e, "=INDEX(SERIESSUM({1,2},0,1,{1,1}),1,2)"), .number(3),
                       "INDEX SERIESSUM nang")
        XCTAssertEqual(calc(e, "=LET(x,{1,2},INDEX(SERIESSUM(x,0,1,{1,1}),1,2))"), .number(3),
                       "SERIESSUM nang qua LET")
    }

    func testSlice187NetworkdaysWorkdayLift() {
        let e = seriesDateEngine()
        // NETWORKDAYS: start là hằng mảng ngang → tràn ngang (start > end đếm âm).
        e.setFormula("=NETWORKDAYS({45292,45299},45296)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(5), "NETWORKDAYS start mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(-2), "NETWORKDAYS start mang [2]")
        // NETWORKDAYS: end là hằng mảng ngang → tràn ngang.
        e.setFormula("=NETWORKDAYS(45292,{45296,45299})", sheet: "Data", at: "Z3")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z3"), .number(5), "NETWORKDAYS end mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA3"), .number(6), "NETWORKDAYS end mang [2]")
        // NETWORKDAYS: start là vùng dọc → tràn dọc.
        e.setFormula("=NETWORKDAYS(F1:F2,45296)", sheet: "Data", at: "Z5")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z5"), .number(5), "NETWORKDAYS start vung [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z6"), .number(-2), "NETWORKDAYS start vung [2]")
        // NETWORKDAYS: holidays là vùng giữ nguyên cả khối cho từng cặp.
        e.setFormula("=NETWORKDAYS({45292,45299},45296,H1:H2)", sheet: "Data", at: "Z8")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z8"), .number(3), "NETWORKDAYS le vung [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA8"), .number(-2), "NETWORKDAYS le vung [2]")
        // NETWORKDAYS: phát broadcast start ngang 1x2 với end dọc 2x1 → 2x2.
        e.setFormula("=NETWORKDAYS({45292,45299},{45296;45303})", sheet: "Data", at: "Z10")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z10"), .number(5), "NETWORKDAYS phat [1,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA10"), .number(-2), "NETWORKDAYS phat [1,2]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z11"), .number(10), "NETWORKDAYS phat [2,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA11"), .number(5), "NETWORKDAYS phat [2,2]")
        // NETWORKDAYS: lỗi chỉ ở phần tử đó.
        e.setFormula("=NETWORKDAYS({\"x\",45292},45296)", sheet: "Data", at: "Z13")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z13"), .error("#VALUE!"), "NETWORKDAYS loi phan tu [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA13"), .number(5), "NETWORKDAYS loi phan tu [2]")
        // NETWORKDAYS: lệch hình → #VALUE! toàn bộ.
        XCTAssertEqual(calc(e, "=NETWORKDAYS({45292,45299},{45296,45299,45303})"),
                       .error("#VALUE!"), "NETWORKDAYS lech hinh 1x2 vs 1x3")
        // NETWORKDAYS: start là neo tràn.
        e.setFormula("=NETWORKDAYS(M1#,45296)", sheet: "Data", at: "Z15")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z15"), .number(5), "NETWORKDAYS start tran [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z16"), .number(-2), "NETWORKDAYS start tran [2]")
        // WORKDAY: start là hằng mảng ngang → tràn ngang.
        e.setFormula("=WORKDAY({45292,45297},1)", sheet: "Data", at: "Z18")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z18"), .number(45293), "WORKDAY start mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA18"), .number(45299), "WORKDAY start mang [2]")
        // WORKDAY: days là hằng mảng ngang → tràn ngang.
        e.setFormula("=WORKDAY(45292,{1,2})", sheet: "Data", at: "Z20")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z20"), .number(45293), "WORKDAY days mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA20"), .number(45294), "WORKDAY days mang [2]")
        // WORKDAY: cả hai là mảng cùng hình → nâng theo từng phần tử.
        e.setFormula("=WORKDAY({45292,45297},{1,2})", sheet: "Data", at: "Z22")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z22"), .number(45293), "WORKDAY ca hai mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA22"), .number(45300), "WORKDAY ca hai mang [2]")
        // WORKDAY: start là vùng dọc → tràn dọc.
        e.setFormula("=WORKDAY(F1:F2,1)", sheet: "Data", at: "Z24")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z24"), .number(45293), "WORKDAY start vung [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z25"), .number(45300), "WORKDAY start vung [2]")
        // WORKDAY: holidays là vùng giữ nguyên cả khối cho từng cặp.
        e.setFormula("=WORKDAY({45292,45297},1,H1:H2)", sheet: "Data", at: "Z27")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z27"), .number(45295), "WORKDAY le vung [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA27"), .number(45299), "WORKDAY le vung [2]")
        // WORKDAY: phát broadcast start dọc 2x1 với days ngang 1x2 → 2x2.
        e.setFormula("=WORKDAY({45292;45297},{1,2})", sheet: "Data", at: "Z29")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z29"), .number(45293), "WORKDAY phat [1,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA29"), .number(45294), "WORKDAY phat [1,2]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z30"), .number(45299), "WORKDAY phat [2,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA30"), .number(45300), "WORKDAY phat [2,2]")
        // WORKDAY: lỗi chỉ ở phần tử đó.
        e.setFormula("=WORKDAY({\"x\",45292},1)", sheet: "Data", at: "Z32")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z32"), .error("#VALUE!"), "WORKDAY loi phan tu [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA32"), .number(45293), "WORKDAY loi phan tu [2]")
        // WORKDAY: start là neo tràn.
        e.setFormula("=WORKDAY(M1#,1)", sheet: "Data", at: "Z34")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z34"), .number(45293), "WORKDAY start tran [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z35"), .number(45300), "WORKDAY start tran [2]")
        // Trong CSE, mảng ánh xạ theo ô (đường vô hướng cũ).
        XCTAssertEqual(cse(e, "=NETWORKDAYS({45292,45299},45296)", "AB1:AC1"),
                       [.number(5), .number(-2)],
                       "NETWORKDAYS mang trong CSE")
        XCTAssertEqual(cse(e, "=WORKDAY({45292,45297},1)", "AB3:AC3"),
                       [.number(45293), .number(45299)],
                       "WORKDAY mang trong CSE")
        XCTAssertEqual(cse(e, "=SERIESSUM({1,2},0,1,{1,1})", "AB5:AC5"),
                       [.number(2), .number(3)],
                       "SERIESSUM mang trong CSE")
    }

    func testSlice187IntlLift() {
        let e = seriesDateEngine()
        // NETWORKDAYS.INTL: start là mảng, weekend = 1 (T7+CN) giữ nguyên.
        e.setFormula("=NETWORKDAYS.INTL({45292,45299},45296,1)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(5), "NETWORKDAYS.INTL start mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(-2), "NETWORKDAYS.INTL start mang [2]")
        // NETWORKDAYS.INTL: end là mảng, weekend = 7 (T6+T7).
        e.setFormula("=NETWORKDAYS.INTL(45292,{45296,45299},7)", sheet: "Data", at: "Z3")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z3"), .number(4), "NETWORKDAYS.INTL weekend 7 [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA3"), .number(6), "NETWORKDAYS.INTL weekend 7 [2]")
        // NETWORKDAYS.INTL: holidays là vùng giữ nguyên cả khối.
        e.setFormula("=NETWORKDAYS.INTL({45292,45299},45296,1,H1:H2)", sheet: "Data", at: "Z5")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z5"), .number(3), "NETWORKDAYS.INTL le vung [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA5"), .number(-2), "NETWORKDAYS.INTL le vung [2]")
        // WORKDAY.INTL: start là mảng, weekend = 11 (chỉ Chủ nhật).
        e.setFormula("=WORKDAY.INTL({45292,45297},1,11)", sheet: "Data", at: "Z7")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z7"), .number(45293), "WORKDAY.INTL start mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA7"), .number(45299), "WORKDAY.INTL start mang [2]")
        // WORKDAY.INTL: days là mảng, weekend = 1 giữ nguyên.
        e.setFormula("=WORKDAY.INTL(45292,{1,2},1)", sheet: "Data", at: "Z9")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z9"), .number(45293), "WORKDAY.INTL days mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA9"), .number(45294), "WORKDAY.INTL days mang [2]")
        // WORKDAY.INTL: holidays là vùng giữ nguyên cả khối.
        e.setFormula("=WORKDAY.INTL({45292,45297},1,11,H1:H2)", sheet: "Data", at: "Z11")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z11"), .number(45295), "WORKDAY.INTL le vung [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA11"), .number(45299), "WORKDAY.INTL le vung [2]")
        // WORKDAY.INTL: start là vùng dọc → tràn dọc.
        e.setFormula("=WORKDAY.INTL(F1:F2,1,1)", sheet: "Data", at: "Z13")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z13"), .number(45293), "WORKDAY.INTL start vung [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z14"), .number(45300), "WORKDAY.INTL start vung [2]")
        // Trong CSE, mảng ánh xạ theo ô (đường vô hướng cũ).
        XCTAssertEqual(cse(e, "=NETWORKDAYS.INTL({45292,45299},45296,1)", "AB1:AC1"),
                       [.number(5), .number(-2)],
                       "NETWORKDAYS.INTL mang trong CSE")
    }

    func testSlice187SeriesDateControls() {
        let e = seriesDateEngine()
        // Vô hướng giữ nguyên hành vi cũ.
        XCTAssertEqual(calc(e, "=SERIESSUM(2,0,1,{1,1})"), .number(3), "SERIESSUM vo huong")
        XCTAssertEqual(calc(e, "=SERIESSUM(2,0,1,C1:C3)"), .number(17), "SERIESSUM he-so vung vo huong")
        XCTAssertEqual(calc(e, "=NETWORKDAYS(45292,45296)"), .number(5), "NETWORKDAYS vo huong")
        XCTAssertEqual(calc(e, "=NETWORKDAYS(45292,45296,H1:H2)"), .number(3), "NETWORKDAYS le vo huong")
        XCTAssertEqual(calc(e, "=WORKDAY(45292,1)"), .number(45293), "WORKDAY vo huong")
        XCTAssertEqual(calc(e, "=WORKDAY(45292,0)"), .number(45292), "WORKDAY days 0")
        XCTAssertEqual(calc(e, "=NETWORKDAYS.INTL(45292,45296,\"0000011\")"), .number(5),
                       "NETWORKDAYS.INTL weekend chuoi")
        XCTAssertEqual(calc(e, "=WORKDAY.INTL(45292,1,11)"), .number(45293), "WORKDAY.INTL vo huong")
        // Đối số nâng 1x1 → đường vô hướng cũ.
        XCTAssertEqual(calc(e, "=SERIESSUM({2},0,1,{1,1})"), .number(3), "SERIESSUM x 1x1")
        XCTAssertEqual(calc(e, "=NETWORKDAYS({45292},45296)"), .number(5), "NETWORKDAYS start 1x1")
        XCTAssertEqual(calc(e, "=WORKDAY({45292},{1})"), .number(45293), "WORKDAY 1x1")
        // Lỗi vô hướng cũ: 0^0 → #NUM!; start không phải ngày → #VALUE!.
        XCTAssertEqual(calc(e, "=SERIESSUM(0,0,1,{1,1})"), .error("#NUM!"), "SERIESSUM 0^0")
        XCTAssertEqual(calc(e, "=WORKDAY(\"x\",1)"), .error("#VALUE!"), "WORKDAY start chu")
        XCTAssertEqual(calc(e, "=SERIESSUM(2,0,1,{1,\"x\"})"), .error("#VALUE!"), "SERIESSUM he-so chu")
        // 0^0 chỉ ở phần tử đó khi x là mảng.
        e.setFormula("=SERIESSUM({0,1},0,1,{1,1})", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .error("#NUM!"), "SERIESSUM 0^0 phan tu [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(2), "SERIESSUM 0^0 phan tu [2]")
    }

    // MARK: M7 lát 188 — IMSUM/IMPRODUCT (gộp, trải phẳng) + IMSUB/IMDIV
    // (nâng theo từng phần tử) với đối số hằng mảng/vùng/tràn (Excel 365).
    // CONCAT đã đúng sẵn + đã khóa ở lát 186 (testSlice186ConcatArrayArgs,
    // 16 khẳng định: trải phẳng qua grid()) nên lát này không sửa CONCAT;
    // hàm kề chưa nâng tiếp theo trong cùng nhóm gộp nhiều đối số là
    // IMSUM/IMSUB/IMPRODUCT/IMDIV (chú thích lát 98). Kết quả rà soát
    // (probe_lat188, 56 ca: LO khớp 28, lệch đã giải thích 28 — LO không
    // có toán tử #/SEQUENCE, gom #NUM! về #VALUE! khi xuất XLSX, cộng
    // logic trong vùng/mảng như SUM(D!E1:E2), không nâng IMSUB/IMDIV
    // theo từng phần tử):
    // - IMSUM/IMPRODUCT: gộp — trải phẳng mọi đối số (hằng mảng/vùng/
    //   tràn/union/3D) rồi cộng/nhân các số phức; engine cũ chỉ lấy phần
    //   tử góc trên-trái của hằng mảng/tràn (IMSUM({"1+2i","3+4i"}) =
    //   "1+2i") hoặc #VALUE! với vùng (IMSUM(C1:C2)); sửa imSum/imProduct
    //   sang flattenComplex (flatten() như họ SUM).
    // - IMSUB/IMDIV: nhị phân vô hướng — nâng theo từng phần tử qua
    //   liftValueArgs [0,1] (mẫu lát 187); engine cũ chỉ lấy góc trên-trái
    //   của hằng mảng/tràn hoặc #VALUE! với vùng.
    // - cx(): logic viết thẳng ép thành 1/0 (LO IMSUM(TRUE)=1,
    //   IMSUB(TRUE,"1")=0, IMREAL(TRUE)=1; Excel ép đối số trực tiếp như
    //   SUM(TRUE)=1). Logic trong vùng/mảng vẫn bị bỏ qua (quy tắc họ SUM;
    //   LO cộng là lệch đã biết). Chuỗi không ép được → #NUM! (golden
    //   batch6: IMREAL("abc") → #NUM!; LO #VALUE! là gom mã lỗi).
    // - Không có số phức nào sau khi trải phẳng → IMSUM/IMPRODUCT "0"
    //   (LO IMSUM/IMPRODUCT trên vùng toàn trống = 0).

    /// Engine dùng chung cho nhóm IM* lát 188: C1="1+2i" C2="3+4i" (vùng
    /// phức dạng chữ, C3 trống); D1={"1+2i","3+4i"} neo tràn ngang D1:E1;
    /// F1="13+4i" F2="5+3i" (vùng trừ/chia); G1=TRUE (logic trong vùng),
    /// G2="abc" (chữ không phải phức); K2=1/0 (ô lỗi); M1={"5+3i","2+i"}
    /// neo tràn ngang M1:N1.
    private func imEngine() -> FormulaEngine {
        let e = engine()
        e.setValue(.string("1+2i"), sheet: "Data", at: "C1")
        e.setValue(.string("3+4i"), sheet: "Data", at: "C2")
        e.setFormula("={\"1+2i\",\"3+4i\"}", sheet: "Data", at: "D1")
        e.setValue(.string("13+4i"), sheet: "Data", at: "F1")
        e.setValue(.string("5+3i"), sheet: "Data", at: "F2")
        e.setValue(.bool(true), sheet: "Data", at: "G1")
        e.setValue(.string("abc"), sheet: "Data", at: "G2")
        e.setFormula("=1/0", sheet: "Data", at: "K2")
        e.setFormula("={\"5+3i\",\"2+i\"}", sheet: "Data", at: "M1")
        return e
    }

    func testSlice188ImSumImProductArrayArgs() {
        let e = imEngine()
        // Hằng mảng: gộp toàn bộ thành một số phức.
        XCTAssertEqual(calc(e, "=IMSUM({\"1+2i\",\"3+4i\"})"), .string("4+6i"), "IMSUM mang ngang")
        XCTAssertEqual(calc(e, "=IMSUM({\"1+2i\";\"3+4i\"})"), .string("4+6i"), "IMSUM mang doc")
        XCTAssertEqual(calc(e, "=IMSUM({1,2,3})"), .string("6"), "IMSUM mang so")
        XCTAssertEqual(calc(e, "=IMSUM({\"1+2i\",\"3+4i\";\"5+6i\",\"7+8i\"})"), .string("16+20i"), "IMSUM mang 2x2")
        XCTAssertEqual(calc(e, "=IMSUM(\"1+2i\",{\"3+4i\",\"5+6i\"})"), .string("9+12i"), "IMSUM hon hop")
        XCTAssertEqual(calc(e, "=IMSUM({\"1+2i\",\"x\"})"), .error("#NUM!"), "IMSUM mang co chu khong ep duoc")
        // Logic/chuỗi rỗng trong mảng: logic bỏ qua (quy tắc họ SUM — LO
        // cộng TRUE là lệch đã biết), "" bỏ qua (LO đồng ý).
        XCTAssertEqual(calc(e, "=IMSUM({TRUE})"), .string("0"), "IMSUM mang chi TRUE")
        XCTAssertEqual(calc(e, "=IMSUM({\"\",\"1+2i\"})"), .string("1+2i"), "IMSUM mang co chu rong")
        // Vùng: chữ phức trong ô được ép, ô trống bỏ qua, lỗi lan truyền.
        XCTAssertEqual(calc(e, "=IMSUM(C1:C2)"), .string("4+6i"), "IMSUM vung chu phuc")
        XCTAssertEqual(calc(e, "=IMSUM(C1:C3)"), .string("4+6i"), "IMSUM vung co o trong")
        XCTAssertEqual(calc(e, "=IMSUM(C1:C2,\"1+i\")"), .string("5+7i"), "IMSUM vung + chu")
        XCTAssertEqual(calc(e, "=IMSUM(G1:G2)"), .error("#NUM!"), "IMSUM vung TRUE bo qua + abc -> #NUM!")
        XCTAssertEqual(calc(e, "=IMSUM(C1:C2,K2)"), .error("#DIV/0!"), "IMSUM lan truyen loi o")
        XCTAssertEqual(calc(e, "=IMSUM(K2)"), .error("#DIV/0!"), "IMSUM o loi truc tiep")
        // Vùng toàn trống / chỉ logic → "0".
        XCTAssertEqual(calc(e, "=IMSUM(H1:H2)"), .string("0"), "IMSUM vung toan trong")
        XCTAssertEqual(calc(e, "=IMSUM(G1:G1)"), .string("0"), "IMSUM vung chi TRUE")
        // Tham chiếu tràn (LO không có toán tử # — chỉ có giá trị engine).
        XCTAssertEqual(calc(e, "=IMSUM(D1#)"), .string("4+6i"), "IMSUM tran")
        XCTAssertEqual(calc(e, "=IMSUM(D1#,\"1+i\")"), .string("5+7i"), "IMSUM tran + chu")
        XCTAssertEqual(calc(e, "=IMSUM(D1#,C1:C2)"), .string("8+12i"), "IMSUM tran + vung")
        // Vô hướng giữ nguyên (khóa): logic viết thẳng ép 1/0 (cx lát 188),
        // "" viết thẳng → #NUM!, "abc" → #NUM! (golden batch6), 0 đối số.
        XCTAssertEqual(calc(e, "=IMSUM(TRUE)"), .string("1"), "IMSUM TRUE truc tiep")
        XCTAssertEqual(calc(e, "=IMSUM(\"\")"), .error("#NUM!"), "IMSUM chu rong truc tiep")
        XCTAssertEqual(calc(e, "=IMSUM(\"abc\")"), .error("#NUM!"), "IMSUM chu khong ep duoc")
        XCTAssertEqual(calc(e, "=IMSUM()"), .error("#VALUE!"), "IMSUM 0 doi so")
        XCTAssertEqual(calc(e, "=IMREAL(TRUE)"), .number(1), "IMREAL TRUE truc tiep (cx)")
        // IMPRODUCT — gộp bằng phép nhân.
        XCTAssertEqual(calc(e, "=IMPRODUCT({\"1+2i\",\"3+4i\"})"), .string("-5+10i"), "IMPRODUCT mang ngang")
        XCTAssertEqual(calc(e, "=IMPRODUCT({2,3,4})"), .string("24"), "IMPRODUCT mang so")
        XCTAssertEqual(calc(e, "=IMPRODUCT({\"1+2i\",\"3+4i\";\"5+6i\",\"7+8i\"})"), .string("-755-540i"), "IMPRODUCT mang 2x2")
        XCTAssertEqual(calc(e, "=IMPRODUCT(C1:C2)"), .string("-5+10i"), "IMPRODUCT vung")
        XCTAssertEqual(calc(e, "=IMPRODUCT(C1:C3)"), .string("-5+10i"), "IMPRODUCT vung co o trong")
        XCTAssertEqual(calc(e, "=IMPRODUCT(D1#)"), .string("-5+10i"), "IMPRODUCT tran")
        XCTAssertEqual(calc(e, "=IMPRODUCT({\"1+2i\",\"x\"})"), .error("#NUM!"), "IMPRODUCT mang co chu khong ep duoc")
        XCTAssertEqual(calc(e, "=IMPRODUCT({TRUE})"), .string("0"), "IMPRODUCT mang chi TRUE")
        XCTAssertEqual(calc(e, "=IMPRODUCT(H1:H2)"), .string("0"), "IMPRODUCT vung toan trong")
        XCTAssertEqual(calc(e, "=IMPRODUCT(\"3+4i\",\"5-3i\")"), .string("27+11i"), "IMPRODUCT vo huong")
        XCTAssertEqual(calc(e, "=IMPRODUCT(2,3)"), .string("6"), "IMPRODUCT vo huong so")
        // IMSUM trong CSE vẫn gộp toàn bộ (không nâng theo ô — như CONCAT
        // trong CSE: mỗi ô đều nhận chuỗi gộp của cả mảng).
        XCTAssertEqual(cse(e, "=IMSUM({\"1+2i\",\"3+4i\"})", "AA1:AB1"),
                       [.string("4+6i"), .string("4+6i")],
                       "IMSUM mang trong CSE: moi o deu nhan tong gop")
    }

    func testSlice188ImSubImDivLift() {
        let e = imEngine()
        // Vô hướng giữ nguyên hành vi cũ.
        XCTAssertEqual(calc(e, "=IMSUB(\"13+4i\",\"5+3i\")"), .string("8+i"), "IMSUB vo huong")
        XCTAssertEqual(calc(e, "=IMSUB(\"1\")"), .error("#VALUE!"), "IMSUB 1 doi so")
        XCTAssertEqual(calc(e, "=IMSUB(\"1\",\"2\",\"3\")"), .error("#VALUE!"), "IMSUB 3 doi so")
        XCTAssertEqual(calc(e, "=IMSUB(TRUE,\"1\")"), .string("0"), "IMSUB TRUE truc tiep (cx)")
        XCTAssertEqual(calc(e, "=IMDIV(\"10+10i\",\"2\")"), .string("5+5i"), "IMDIV vo huong")
        XCTAssertEqual(calc(e, "=IMDIV(\"1\",\"0\")"), .error("#NUM!"), "IMDIV chia 0")
        XCTAssertEqual(calc(e, "=IMDIV(\"1\")"), .error("#VALUE!"), "IMDIV 1 doi so")
        // Hằng mảng ngang → tràn ngang.
        e.setFormula("=IMSUB({\"13+4i\",\"5+3i\"},\"5+3i\")", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .string("8+i"), "IMSUB mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .string("0"), "IMSUB mang [2]")
        e.setFormula("=IMSUB(\"13+4i\",{\"5+3i\",\"1+i\"})", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .string("8+i"), "IMSUB doi so 2 mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .string("12+3i"), "IMSUB doi so 2 mang [2]")
        // Vùng → tràn dọc; tràn → tràn.
        e.setFormula("=IMSUB(F1:F2,\"1+i\")", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .string("12+3i"), "IMSUB vung [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z2"), .string("4+2i"), "IMSUB vung [2]")
        e.setFormula("=IMSUB(M1#,\"1+i\")", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .string("4+2i"), "IMSUB tran [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .string("1"), "IMSUB tran [2]")
        // Mảng 2D → tràn 2x2; phát broadcast (cột × hàng).
        e.setFormula("=IMSUB({\"13+4i\",\"5+3i\";\"1+i\",\"2+2i\"},\"1\")", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .string("12+4i"), "IMSUB 2x2 [1,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .string("4+3i"), "IMSUB 2x2 [1,2]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z2"), .string("i"), "IMSUB 2x2 [2,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA2"), .string("1+2i"), "IMSUB 2x2 [2,2]")
        e.setFormula("=IMSUB({\"13+4i\";\"5+3i\"},{\"1+i\",\"2+2i\"})", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .string("12+3i"), "IMSUB phat [1,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .string("11+2i"), "IMSUB phat [1,2]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z2"), .string("4+2i"), "IMSUB phat [2,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA2"), .string("3+i"), "IMSUB phat [2,2]")
        // Lệch hình → #VALUE! toàn bộ; lỗi chỉ ở phần tử đó.
        e.setFormula("=IMSUB({\"13+4i\",\"5+3i\"},{\"1+i\",\"2+2i\",\"3+3i\"})", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .error("#VALUE!"), "IMSUB lech hinh")
        e.setFormula("=IMSUB({\"13+4i\",\"x\"},\"1+i\")", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .string("12+3i"), "IMSUB loi phan tu [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .error("#NUM!"), "IMSUB loi phan tu [2]")
        // IMDIV — nâng tương tự.
        e.setFormula("=IMDIV({\"10+10i\",\"6+8i\"},\"2\")", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .string("5+5i"), "IMDIV mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .string("3+4i"), "IMDIV mang [2]")
        e.setFormula("=IMDIV(F1:F2,\"2\")", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .string("6.5+2i"), "IMDIV vung [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z2"), .string("2.5+1.5i"), "IMDIV vung [2]")
        e.setFormula("=IMDIV({\"4\",\"6\"},{\"2\",\"0\"})", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .string("2"), "IMDIV chia 0 phan tu [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .error("#NUM!"), "IMDIV chia 0 phan tu [2]")
        e.setFormula("=IMDIV(M1#,\"1+i\")", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .string("4-i"), "IMDIV tran [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .string("1.5-0.5i"), "IMDIV tran [2]")
        // Trong CSE vẫn ánh xạ theo ô (đường cũ, như các hàm nâng khác).
        XCTAssertEqual(cse(e, "=IMSUB({\"13+4i\",\"5+3i\"},\"5+3i\")", "AA1:AB1"),
                       [.string("8+i"), .string("0")],
                       "IMSUB mang trong CSE: moi o mot phan tu")
        XCTAssertEqual(cse(e, "=IMDIV({\"10+10i\",\"6+8i\"},\"2\")", "AA1:AB1"),
                       [.string("5+5i"), .string("3+4i")],
                       "IMDIV mang trong CSE: moi o mot phan tu")
    }

    // MARK: M7 lát 189 — FORECAST.ETS / FORECAST.ETS.CONFINT: target_date
    // (đối số 1) là hằng mảng/vùng/tràn nhiều ô thì nâng theo từng phần tử
    // (Excel 365 tràn) qua liftValueArgs [0] (mẫu lát 187/188); values/
    // timeline giữ nguyên là khối — ETS fit tính lại cho mỗi mục tiêu
    // (tối ưu tất định nên khớp vô hướng từng phần tử). SEASONALITY/STAT
    // không có target_date nên không nâng ở lát này. Kết quả rà soát
    // (probe_lat189, 31 ca: LO khớp 3 ca tuyến tính, lệch đã giải thích
    // 28 — LO tối ưu ETS khác engine (quý +1: LO 163,9255 vs engine
    // 163,8333, lệch tương đối 5,6e-4 như lát 82; CONFINT LO 1,0502 vs
    // engine 1,5234 do RMSE khác; LO không tràn ETS, không có #):
    // - Engine cũ: target mảng → đường vô hướng lấy góc trên-trái
    //   (FORECAST.ETS({4,5},...) = 8,0...), target vùng → #VALUE!,
    //   target tràn G1# → góc trên-trái.
    // - Lỗi chỉ ở phần tử đó: target = điểm cuối timeline → #NUM!
    //   (h = 0); ô lỗi trong vùng target → lỗi đó (#DIV/0!).
    // - Hằng mảng trong tệp chỉ chứa chữ số (theo ngữ pháp Excel):
    //   {44927+16*90,...} (biểu thức trong {}) → #NAME! khi nạp từ
    //   tệp — không thuộc phạm vi lát này.

    /// Engine dùng chung cho nhóm ETS lát 189: A1:A16 timeline quý
    /// (44927 + (i-1)*90), B1:B16 giá trị quý; D1:D3 = 1,2,3,
    /// E1:E3 = 2,4,6 (tuyến tính); G1 neo tràn SEQUENCE(2,1,46367,90)
    /// → G1:G2 = 46367, 46457; H1:H2 = 46367, 46457 (vùng mục tiêu);
    /// J1 = 46367, J2 = 1/0 (ô lỗi).
    private func etsEngine() -> FormulaEngine {
        let e = engine()
        let q: [Double] = [120, 135, 150, 140, 130, 148, 162, 151, 141, 160, 175, 163, 152, 172, 188, 175]
        for (i, v) in q.enumerated() {
            e.setValue(.number(44927 + Double(i) * 90), sheet: "Data", at: "A\(i + 1)")
            e.setValue(.number(v), sheet: "Data", at: "B\(i + 1)")
        }
        e.setValue(.number(1), sheet: "Data", at: "D1")
        e.setValue(.number(2), sheet: "Data", at: "D2")
        e.setValue(.number(3), sheet: "Data", at: "D3")
        e.setValue(.number(2), sheet: "Data", at: "E1")
        e.setValue(.number(4), sheet: "Data", at: "E2")
        e.setValue(.number(6), sheet: "Data", at: "E3")
        e.setFormula("=SEQUENCE(2,1,46367,90)", sheet: "Data", at: "G1")
        e.setValue(.number(46367), sheet: "Data", at: "H1")
        e.setValue(.number(46457), sheet: "Data", at: "H2")
        e.setValue(.number(46367), sheet: "Data", at: "J1")
        e.setFormula("=1/0", sheet: "Data", at: "J2")
        return e
    }

    func testSlice189ForecastETSTargetDateArray() {
        let e = etsEngine()
        // Vô hướng giữ nguyên (khóa vàng lát 82 + probe_lat189).
        XCTAssertEqual(calc(e, "=FORECAST.ETS(46367,B1:B16,A1:A16,4)"), .number(163.83333335697844), "ETS vo huong +1 quy")
        XCTAssertEqual(calc(e, "=FORECAST.ETS(46457,B1:B16,A1:A16,4)"), .number(183.83333335697856), "ETS vo huong +2 quy")
        XCTAssertEqual(calc(e, "=FORECAST.ETS(4,E1:E3,D1:D3)"), .number(8.0000000011757706), "ETS tuyen tinh h=1")
        XCTAssertEqual(calc(e, "=FORECAST.ETS(46277,B1:B16,A1:A16,4)"), .error("#NUM!"), "ETS target = diem cuoi timeline")
        XCTAssertEqual(calc(e, "=FORECAST.ETS.CONFINT(46367,B1:B16,A1:A16,0.95,4)"), .number(1.5234439178507255), "CONFINT vo huong")
        // Hằng mảng ngang → tràn ngang.
        e.setFormula("=FORECAST.ETS({46367,46457},B1:B16,A1:A16,4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(163.83333335697844), "ETS mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(183.83333335697856), "ETS mang [2]")
        // Hằng mảng dọc → tràn dọc.
        e.setFormula("=FORECAST.ETS({46367;46457},B1:B16,A1:A16,4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(163.83333335697844), "ETS mang doc [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z2"), .number(183.83333335697856), "ETS mang doc [2]")
        // Tuyến tính: {4,5} → {8,0..., 10,0...}; 2x2 → 4 dự báo.
        e.setFormula("=FORECAST.ETS({4,5},E1:E3,D1:D3)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(8.0000000011757706), "ETS tuyen tinh mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(10.000000003208498), "ETS tuyen tinh mang [2]")
        e.setFormula("=FORECAST.ETS({4,5;6,7},E1:E3,D1:D3)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(8.0000000011757706), "ETS 2x2 [1,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(10.000000003208498), "ETS 2x2 [1,2]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z2"), .number(12.000000005241223), "ETS 2x2 [2,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA2"), .number(14.00000000727395), "ETS 2x2 [2,2]")
        // Target mảng + values/timeline là khối mảng: phần tử target bằng
        // điểm cuối timeline → #NUM! chỉ ở phần tử đó.
        e.setFormula("=FORECAST.ETS({4,5},{2,4,6,8},{1,2,3,4})", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .error("#NUM!"), "ETS khoi mang target = cuoi timeline [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(10.000000001672245), "ETS khoi mang [2]")
        // Mùa 0 (không mùa vụ) cũng nâng theo target.
        e.setFormula("=FORECAST.ETS({46367,46457},B1:B16,A1:A16,0)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(181.55000013835115), "ETS mua 0 mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(184.80588251255563), "ETS mua 0 mang [2]")
        // Vùng mục tiêu → tràn dọc; tràn dọc (SEQUENCE 2x1) → tràn dọc.
        e.setFormula("=FORECAST.ETS(H1:H2,B1:B16,A1:A16,4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(163.83333335697844), "ETS vung muc tieu [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z2"), .number(183.83333335697856), "ETS vung muc tieu [2]")
        e.setFormula("=FORECAST.ETS(G1#,B1:B16,A1:A16,4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(163.83333335697844), "ETS tran muc tieu [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z2"), .number(183.83333335697856), "ETS tran muc tieu [2]")
        // Lỗi chỉ ở phần tử đó: ô lỗi trong vùng; target trước cuối timeline.
        e.setFormula("=FORECAST.ETS(J1:J2,B1:B16,A1:A16,4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(163.83333335697844), "ETS vung co o loi [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z2"), .error("#DIV/0!"), "ETS vung co o loi [2]")
        e.setFormula("=FORECAST.ETS({46367,46277},B1:B16,A1:A16,4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(163.83333335697844), "ETS mang co target som [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .error("#NUM!"), "ETS mang co target som [2]")
        // 1x1 → đường vô hướng cũ.
        XCTAssertEqual(calc(e, "=FORECAST.ETS({46367},B1:B16,A1:A16,4)"), .number(163.83333335697844), "ETS mang 1x1")
        // CONFINT — nâng target_date tương tự.
        e.setFormula("=FORECAST.ETS.CONFINT({46367,46457},B1:B16,A1:A16,0.95,4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(1.5234439178507255), "CONFINT mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(1.5234439178507255), "CONFINT mang [2]")
        e.setFormula("=FORECAST.ETS.CONFINT(H1:H2,B1:B16,A1:A16)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(1.5234439178507255), "CONFINT vung mac dinh [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z2"), .number(1.5234439178507255), "CONFINT vung mac dinh [2]")
        e.setFormula("=FORECAST.ETS.CONFINT({4,5},E1:E3,D1:D3)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(7.2325721449655648e-09), "CONFINT tuyen tinh mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(7.3876670885528496e-09), "CONFINT tuyen tinh mang [2]")
        e.setFormula("=FORECAST.ETS.CONFINT(G1#,B1:B16,A1:A16,0.95,4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(1.5234439178507255), "CONFINT tran [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z2"), .number(1.5234439178507255), "CONFINT tran [2]")
        e.setFormula("=FORECAST.ETS.CONFINT({46367,46277},B1:B16,A1:A16,0.95,4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(1.5234439178507255), "CONFINT mang co target som [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .error("#NUM!"), "CONFINT mang co target som [2]")
        // Trong CSE vẫn ánh xạ theo ô (đường cũ, như các hàm nâng khác).
        XCTAssertEqual(cse(e, "=FORECAST.ETS({4,5},E1:E3,D1:D3)", "AA1:AB1"),
                       [.number(8.0000000011757706), .number(10.000000003208498)],
                       "ETS mang trong CSE: moi o mot phan tu")
    }

    // MARK: M7 lát 190 — FORECAST.ETS.STAT: statistic_type (đối số 3)
    // là hằng mảng/vùng/tràn nhiều ô thì nâng theo từng phần tử
    // (Excel 365 tràn) qua liftValueArgs [2] (mẫu lát 187/189);
    // values/timeline giữ nguyên là khối — ETS fit tính lại cho mỗi
    // loại thống kê (tối ưu tất định nên khớp vô hướng từng phần tử);
    // seasonality/data_completion/aggregation giữ nguyên vô hướng.
    // Đối chứng (probe_lat190, 30 ca): LO có FORECAST.ETS.STAT nhưng
    // tối ưu ETS khác engine (alpha LO 0,0371 vs engine ~0; beta LO 1
    // vs engine 0,0005; MASE LO 0,0368 vs engine 0,0458 — lệch đã biết
    // từ lát 82/189); step khớp tuyệt đối (90 / 1); LO không tràn
    // STAT với statistic_type mảng (ô đơn chỉ lấy phần tử đầu), không
    // có toán tử # — phần tràn khóa bằng test đọc lưới trực tiếp.
    // - Engine cũ: statistic_type mảng → đường vô hướng lấy góc trên-
    //   trái (STAT(...,{1,2,3},4) = alpha), vùng → #VALUE!, tràn M1#
    //   → góc trên-trái; {1.5,2} → #VALUE! cả lần gọi.
    // - Lỗi chỉ ở phần tử đó: loại ngoài 1...8 / không nguyên / chữ
    //   → #VALUE! tại phần tử đó.
    // - SEASONALITY không có statistic_type nên không nâng ở lát này.

    /// Bổ sung cho etsEngine() lát 189: K1:K3 = 1,2,3 (vùng loại),
    /// L1:L2 = 1,9 (vùng có loại lỗi), M1 neo tràn SEQUENCE(1,3,1,1)
    /// → M1:O1 = 1,2,3.
    private func statTypeEngine() -> FormulaEngine {
        let e = etsEngine()
        e.setValue(.number(1), sheet: "Data", at: "K1")
        e.setValue(.number(2), sheet: "Data", at: "K2")
        e.setValue(.number(3), sheet: "Data", at: "K3")
        e.setValue(.number(1), sheet: "Data", at: "L1")
        e.setValue(.number(9), sheet: "Data", at: "L2")
        e.setFormula("=SEQUENCE(1,3,1,1)", sheet: "Data", at: "M1")
        return e
    }

    func testSlice190ForecastETSStatTypeArray() {
        let e = statTypeEngine()
        // Vô hướng giữ nguyên (khóa vàng lát 82 + probe_lat190).
        XCTAssertEqual(calc(e, "=FORECAST.ETS.STAT(B1:B16,A1:A16,1,4)"), .number(2.7074198835862181e-13), "STAT vo huong alpha")
        XCTAssertEqual(calc(e, "=FORECAST.ETS.STAT(B1:B16,A1:A16,2,4)"), .number(0.00050929605700989606), "STAT vo huong beta")
        XCTAssertEqual(calc(e, "=FORECAST.ETS.STAT(B1:B16,A1:A16,3,4)"), .number(0.99999999999990652), "STAT vo huong gamma")
        XCTAssertEqual(calc(e, "=FORECAST.ETS.STAT(B1:B16,A1:A16,4,4)"), .number(0.045774649665490615), "STAT vo huong MASE")
        XCTAssertEqual(calc(e, "=FORECAST.ETS.STAT(B1:B16,A1:A16,5,4)"), .number(0.003544531731462791), "STAT vo huong SMAPE")
        XCTAssertEqual(calc(e, "=FORECAST.ETS.STAT(B1:B16,A1:A16,6,4)"), .number(0.54166668770830562), "STAT vo huong MAE")
        XCTAssertEqual(calc(e, "=FORECAST.ETS.STAT(B1:B16,A1:A16,7,4)"), .number(0.77728158775745726), "STAT vo huong RMSE")
        XCTAssertEqual(calc(e, "=FORECAST.ETS.STAT(B1:B16,A1:A16,8,4)"), .number(90), "STAT vo huong step")
        XCTAssertEqual(calc(e, "=FORECAST.ETS.STAT({2,4,6},{1,2,3},1)"), .number(0.10666250338164955), "STAT tuyen tinh alpha")
        XCTAssertEqual(calc(e, "=FORECAST.ETS.STAT({2,4,6},{1,2,3},7)"), .number(3.6901556365398402e-09), "STAT tuyen tinh RMSE")
        XCTAssertEqual(calc(e, "=FORECAST.ETS.STAT({2,4,6},{1,2,3},8)"), .number(1), "STAT tuyen tinh step")
        // Hằng mảng ngang → tràn ngang.
        e.setFormula("=FORECAST.ETS.STAT(B1:B16,A1:A16,{1,2,3},4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(2.7074198835862181e-13), "STAT mang [1] alpha")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(0.00050929605700989606), "STAT mang [2] beta")
        XCTAssertEqual(e.value(sheet: "Data", at: "AB1"), .number(0.99999999999990652), "STAT mang [3] gamma")
        // Hằng mảng dọc → tràn dọc.
        e.setFormula("=FORECAST.ETS.STAT(B1:B16,A1:A16,{1;2;3},4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(2.7074198835862181e-13), "STAT mang doc [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z2"), .number(0.00050929605700989606), "STAT mang doc [2]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z3"), .number(0.99999999999990652), "STAT mang doc [3]")
        // Cả 8 loại → tràn ngang 8 ô.
        e.setFormula("=FORECAST.ETS.STAT(B1:B16,A1:A16,{1,2,3,4,5,6,7,8},4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(2.7074198835862181e-13), "STAT 8 loai [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(0.00050929605700989606), "STAT 8 loai [2]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AB1"), .number(0.99999999999990652), "STAT 8 loai [3]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AC1"), .number(0.045774649665490615), "STAT 8 loai [4]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AD1"), .number(0.003544531731462791), "STAT 8 loai [5]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AE1"), .number(0.54166668770830562), "STAT 8 loai [6]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AF1"), .number(0.77728158775745726), "STAT 8 loai [7]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AG1"), .number(90), "STAT 8 loai [8]")
        // Tuyến tính: {1,7,8} → {alpha, RMSE, step}.
        e.setFormula("=FORECAST.ETS.STAT({2,4,6},{1,2,3},{1,7,8})", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(0.10666250338164955), "STAT tuyen tinh mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(3.6901556365398402e-09), "STAT tuyen tinh mang [2]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AB1"), .number(1), "STAT tuyen tinh mang [3]")
        // Lỗi chỉ ở phần tử đó: loại ngoài 1...8 / không nguyên / chữ.
        e.setFormula("=FORECAST.ETS.STAT(B1:B16,A1:A16,{1,9},4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(2.7074198835862181e-13), "STAT mang co loai 9 [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .error("#VALUE!"), "STAT mang co loai 9 [2]")
        e.setFormula("=FORECAST.ETS.STAT(B1:B16,A1:A16,{0,1},4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .error("#VALUE!"), "STAT mang co loai 0 [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(2.7074198835862181e-13), "STAT mang co loai 0 [2]")
        e.setFormula("=FORECAST.ETS.STAT(B1:B16,A1:A16,{1.5,2},4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .error("#VALUE!"), "STAT mang loai khong nguyen [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(0.00050929605700989606), "STAT mang loai khong nguyen [2]")
        e.setFormula("=FORECAST.ETS.STAT(B1:B16,A1:A16,{\"a\",1},4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .error("#VALUE!"), "STAT mang loai chu [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(2.7074198835862181e-13), "STAT mang loai chu [2]")
        // Mùa 0 và mùa mặc định cũng nâng theo loại.
        e.setFormula("=FORECAST.ETS.STAT(B1:B16,A1:A16,{1,2},0)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(9.3576229688392989e-14), "STAT mua 0 mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(6.8581261117203354e-06), "STAT mua 0 mang [2]")
        e.setFormula("=FORECAST.ETS.STAT(B1:B16,A1:A16,{1,2})", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(2.7074198835862181e-13), "STAT mac dinh mua mang [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(0.00050929605700989606), "STAT mac dinh mua mang [2]")
        // Vùng loại (dọc K1:K3) → tràn dọc; tràn loại ngang (M1#) → tràn ngang.
        e.setFormula("=FORECAST.ETS.STAT(B1:B16,A1:A16,K1:K3,4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(2.7074198835862181e-13), "STAT vung loai [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z2"), .number(0.00050929605700989606), "STAT vung loai [2]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z3"), .number(0.99999999999990652), "STAT vung loai [3]")
        e.setFormula("=FORECAST.ETS.STAT(B1:B16,A1:A16,M1#,4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(2.7074198835862181e-13), "STAT tran loai [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(0.00050929605700989606), "STAT tran loai [2]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AB1"), .number(0.99999999999990652), "STAT tran loai [3]")
        // Vùng dọc có loại lỗi → lỗi chỉ ở phần tử đó (tràn dọc).
        e.setFormula("=FORECAST.ETS.STAT(B1:B16,A1:A16,L1:L2,4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(2.7074198835862181e-13), "STAT vung co loai loi [1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z2"), .error("#VALUE!"), "STAT vung co loai loi [2]")
        // 1x1 → đường vô hướng cũ; 2x2 → lưới 2x2.
        XCTAssertEqual(calc(e, "=FORECAST.ETS.STAT(B1:B16,A1:A16,{1},4)"), .number(2.7074198835862181e-13), "STAT mang 1x1")
        e.setFormula("=FORECAST.ETS.STAT(B1:B16,A1:A16,{1,2;3,4},4)", sheet: "Data", at: "Z1")
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Data", at: "Z1"), .number(2.7074198835862181e-13), "STAT 2x2 [1,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA1"), .number(0.00050929605700989606), "STAT 2x2 [1,2]")
        XCTAssertEqual(e.value(sheet: "Data", at: "Z2"), .number(0.99999999999990652), "STAT 2x2 [2,1]")
        XCTAssertEqual(e.value(sheet: "Data", at: "AA2"), .number(0.045774649665490615), "STAT 2x2 [2,2]")
        // Trong CSE vẫn ánh xạ theo ô (đường cũ, như các hàm nâng khác).
        XCTAssertEqual(cse(e, "=FORECAST.ETS.STAT(B1:B16,A1:A16,{1,2,3},4)", "AA1:AC1"),
                       [.number(2.7074198835862181e-13), .number(0.00050929605700989606), .number(0.99999999999990652)],
                       "STAT mang trong CSE: moi o mot phan tu")
    }

    // MARK: M7 lát 191 — TREND / GROWTH: new_x, known_y, known_x là
    // tham chiếu tràn (D1#) hoặc kết quả hàm trả mảng (SEQUENCE).
    // Excel 365: tham chiếu tràn LÀ một tham chiếu vùng — TREND/GROWTH
    // tính trên toàn bộ lưới tràn; ô chữ/rỗng trong known_y/known_x
    // dạng vùng bị bỏ cùng quan sát (như vùng thường, lát 71); new_x
    // có chữ → #VALUE! cả lần gọi (như vùng thường).
    // Đối chứng: LO 24.2 không có toán tử # nên new_x/known_* dạng
    // tràn chỉ khóa bằng test đọc lưới trực tiếp (probe_lat191: LO
    // tính TREND/GROWTH trên vùng thường tương đương để đối chiếu
    // giá trị — xem probe_lat191.py).
    // - Engine cũ: new_x tràn đã chạy (predictionRows materialize
    //   lưới .array); known_y/known_x tràn số cũng chạy; NHƯNG
    //   known_y/known_x tràn có chữ → #VALUE! cả lần gọi vì
    //   regressionData chỉ coi .ref là vùng (yIsRef/xIsRef=false
    //   với .array từ spillValue) — khác Excel, cần sửa.
    // - LINEST/LOGEST dùng chung regressionData nên cũng được khóa.

    /// Bổ sung cho engine() lát 191: A1:A5 = 1..5, B1:B5 = 2,4,5,4,5
    /// (slope 0.6, chặn 2.2); C1:C5 = 1..5, D1:D5 = 2,4,8,16,32 (2^x);
    /// E1:E5 = 1..5, F1:F5 = 1,3,2,5,4, G1:G5 = 6,14,13,24,23
    /// (y = 2x1 + 3x2 + 1); M1 = SEQUENCE(3,1,6,1) → 6,7,8 dọc;
    /// N1 = SEQUENCE(1,3,6,1) → 6,7,8 ngang; R1 = SEQUENCE(5,1,2,1)
    /// → 2..6 dọc (known_y tràn: slope 1, chặn 1); S1 = SEQUENCE(5,1,1,1)
    /// → 1..5 dọc (known_x tràn); T1 = SEQUENCE(2,2,1,1) → [[1,2],[3,4]]
    /// (new_x 2 biến); AA1 = {2;4;8;16;32} → known_y GROWTH tràn;
    /// AB1 = {"6";"x";8} → new_x tràn có chữ; AC1 = {2;4;"t";4;5} →
    /// known_y tràn có chữ; AD1 = SEQUENCE(1,1,6,1) → new_x tràn 1 ô;
    /// AE1 = B1:B5 → known_y tràn trỏ vùng; AF1 = {1;2;"t";4;5} →
    /// known_x tràn có chữ.
    private func trendSpillEngine() -> FormulaEngine {
        let e = engine()
        for (k, v) in ["A1": 1.0, "A2": 2.0, "A3": 3.0, "A4": 4.0, "A5": 5.0,
                       "B1": 2.0, "B2": 4.0, "B3": 5.0, "B4": 4.0, "B5": 5.0,
                       "C1": 1.0, "C2": 2.0, "C3": 3.0, "C4": 4.0, "C5": 5.0,
                       "D1": 2.0, "D2": 4.0, "D3": 8.0, "D4": 16.0, "D5": 32.0,
                       "E1": 1.0, "E2": 2.0, "E3": 3.0, "E4": 4.0, "E5": 5.0,
                       "F1": 1.0, "F2": 3.0, "F3": 2.0, "F4": 5.0, "F5": 4.0,
                       "G1": 6.0, "G2": 14.0, "G3": 13.0, "G4": 24.0, "G5": 23.0] {
            e.setValue(.number(v), sheet: "Data", at: k)
        }
        e.setFormula("=SEQUENCE(3,1,6,1)", sheet: "Data", at: "M1")
        e.setFormula("=SEQUENCE(1,3,6,1)", sheet: "Data", at: "N1")
        e.setFormula("=SEQUENCE(5,1,2,1)", sheet: "Data", at: "R1")
        e.setFormula("=SEQUENCE(5,1,1,1)", sheet: "Data", at: "S1")
        e.setFormula("=SEQUENCE(2,2,1,1)", sheet: "Data", at: "T1")
        e.setFormula("={2;4;8;16;32}", sheet: "Data", at: "AA1")
        e.setFormula("={\"6\";\"x\";8}", sheet: "Data", at: "AB1")
        e.setFormula("={2;4;\"t\";4;5}", sheet: "Data", at: "AC1")
        e.setFormula("=SEQUENCE(1,1,6,1)", sheet: "Data", at: "AD1")
        e.setFormula("=B1:B5", sheet: "Data", at: "AE1")
        e.setFormula("={1;2;\"t\";4;5}", sheet: "Data", at: "AF1")
        return e
    }

    func testSlice191TrendGrowthSpillRefs() {
        let e = trendSpillEngine()
        func near(_ got: CellValue, _ want: Double, _ msg: String) {
            if case .number(let d) = got {
                XCTAssertEqual(d, want, accuracy: 1e-9, msg)
            } else {
                XCTFail("mong số \(want), nhận \(got) — \(msg)")
            }
        }
        func checkNums(_ got: [CellValue], _ want: [Double], _ msg: String) {
            XCTAssertEqual(got.count, want.count, "số ô khác nhau: \(got) vs \(want) — \(msg)")
            for (g, w) in zip(got, want) {
                if case .number(let d) = g { XCTAssertEqual(d, w, accuracy: 1e-9, msg) }
                else { XCTFail("mong số \(w), nhận \(g) — \(msg)") }
            }
        }
        // new_x tràn dọc → tràn dọc; tràn ngang → tràn ngang.
        e.setFormula("=TREND(B1:B5,A1:A5,M1#)", sheet: "Data", at: "Z1")
        e.recalculate()
        near(e.value(sheet: "Data", at: "Z1"), 5.8, "TREND new_x tran doc [1]")
        near(e.value(sheet: "Data", at: "Z2"), 6.4, "TREND new_x tran doc [2]")
        near(e.value(sheet: "Data", at: "Z3"), 7.0, "TREND new_x tran doc [3]")
        // new_x tràn ngang → tràn ngang (neo Z10: AA1/AB1 đã có neo tràn).
        e.setFormula("=TREND(B1:B5,A1:A5,N1#)", sheet: "Data", at: "Z10")
        e.recalculate()
        near(e.value(sheet: "Data", at: "Z10"), 5.8, "TREND new_x tran ngang [1]")
        near(e.value(sheet: "Data", at: "AA10"), 6.4, "TREND new_x tran ngang [2]")
        near(e.value(sheet: "Data", at: "AB10"), 7.0, "TREND new_x tran ngang [3]")
        // new_x là kết quả hàm trực tiếp.
        e.setFormula("=TREND(B1:B5,A1:A5,SEQUENCE(3,1,6,1))", sheet: "Data", at: "Z1")
        e.recalculate()
        near(e.value(sheet: "Data", at: "Z1"), 5.8, "TREND new_x SEQUENCE [1]")
        near(e.value(sheet: "Data", at: "Z2"), 6.4, "TREND new_x SEQUENCE [2]")
        near(e.value(sheet: "Data", at: "Z3"), 7.0, "TREND new_x SEQUENCE [3]")
        // GROWTH new_x tràn dọc/ngang.
        e.setFormula("=GROWTH(D1:D5,C1:C5,M1#)", sheet: "Data", at: "Z1")
        e.recalculate()
        near(e.value(sheet: "Data", at: "Z1"), 64, "GROWTH new_x tran doc [1]")
        near(e.value(sheet: "Data", at: "Z2"), 128, "GROWTH new_x tran doc [2]")
        near(e.value(sheet: "Data", at: "Z3"), 256, "GROWTH new_x tran doc [3]")
        e.setFormula("=GROWTH(D1:D5,C1:C5,N1#)", sheet: "Data", at: "Z10")
        e.recalculate()
        near(e.value(sheet: "Data", at: "Z10"), 64, "GROWTH new_x tran ngang [1]")
        near(e.value(sheet: "Data", at: "AA10"), 128, "GROWTH new_x tran ngang [2]")
        near(e.value(sheet: "Data", at: "AB10"), 256, "GROWTH new_x tran ngang [3]")
        // known_y / known_x tràn (số): khớp đường vùng thường.
        checkNums(cse(e, "=TREND(R1#,A1:A5)", "H1:H5"), [2, 3, 4, 5, 6],
                  "TREND known_y tran: y = x + 1")
        checkNums(cse(e, "=TREND(B1:B5,S1#)", "H1:H5"), [2.8, 3.4, 4, 4.6, 5.2],
                  "TREND known_x tran")
        checkNums(cse(e, "=TREND(R1#,S1#)", "H1:H5"), [2, 3, 4, 5, 6],
                  "TREND ca hai tran")
        // new_x tràn 2 biến: 2*1+3*2+1 = 9; 2*3+3*4+1 = 19.
        e.setFormula("=TREND(G1:G5,E1:F5,T1#)", sheet: "Data", at: "Z1")
        e.recalculate()
        near(e.value(sheet: "Data", at: "Z1"), 9, "TREND new_x tran 2 bien [1]")
        near(e.value(sheet: "Data", at: "Z2"), 19, "TREND new_x tran 2 bien [2]")
        // known_y tràn cho GROWTH + LINEST/LOGEST dùng chung regressionData.
        e.setFormula("=GROWTH(AA1#,C1:C5,M1#)", sheet: "Data", at: "Z1")
        e.recalculate()
        near(e.value(sheet: "Data", at: "Z1"), 64, "GROWTH known_y tran [1]")
        near(e.value(sheet: "Data", at: "Z2"), 128, "GROWTH known_y tran [2]")
        near(e.value(sheet: "Data", at: "Z3"), 256, "GROWTH known_y tran [3]")
        checkNums(cse(e, "=LINEST(R1#,A1:A5)", "H1:I1"), [1, 1],
                  "LINEST known_y tran: slope, chan")
        checkNums(cse(e, "=LOGEST(AA1#,C1:C5)", "H1:I1"), [2, 1],
                  "LOGEST known_y tran: m, b")
        // new_x tràn 1 ô → 1 giá trị.
        near(calc(e, "=TREND(B1:B5,A1:A5,AD1#)"), 5.8, "TREND new_x tran 1 o")
        // known_y tràn trỏ vùng (=B1:B5): như vùng thường.
        checkNums(cse(e, "=TREND(AE1#,A1:A5)", "H1:H5"), [2.8, 3.4, 4, 4.6, 5.2],
                  "TREND known_y tran tro vung")
        // new_x tràn có chữ → #VALUE! cả lần gọi (như vùng thường).
        XCTAssertEqual(calc(e, "=TREND(B1:B5,A1:A5,AB1#)"), .error("#VALUE!"),
                       "TREND new_x tran co chu")
        // known_y / known_x tràn có chữ → bỏ cặp như vùng thường
        // (bỏ (5,3): slope 0.6, chặn 1.95 → 2.55, 3.15, 4.35, 4.95).
        checkNums(cse(e, "=TREND(AC1#,A1:A5)", "H1:H4"), [2.55, 3.15, 4.35, 4.95],
                  "TREND known_y tran co chu: bo cap nhu vung")
        checkNums(cse(e, "=TREND(B1:B5,AF1#)", "H1:H4"), [2.55, 3.15, 4.35, 4.95],
                  "TREND known_x tran co chu: bo cap nhu vung")
        // Trong CSE vẫn ánh xạ theo ô (đường cũ, như các hàm nâng khác).
        checkNums(cse(e, "=TREND(B1:B5,A1:A5,M1#)", "H1:H3"), [5.8, 6.4, 7.0],
                  "TREND new_x tran trong CSE")
    }

    // MARK: M7 lát 192 — SLOPE / INTERCEPT / RSQ / CORREL / STEYX /
    // COVARIANCE / FORECAST / PROB: known_y / known_x là tham chiếu tràn
    // (D1#) hoặc tên LET giữ neo tràn.
    // Excel 365: tham chiếu tràn LÀ một tham chiếu vùng — ô chữ/rỗng
    // trong lưới tràn bị bỏ cùng cặp (như vùng thường, lát 71); hằng
    // mảng trực tiếp vẫn ép sang số (chữ → #VALUE!). Engine cũ:
    // pairedNumbers chỉ coi .ref là vùng (yg.sheet != nil) nên tràn
    // có chữ → #VALUE! cả lần gọi — cùng khoảng trống lát 191 đã sửa
    // ở regressionData (TREND/GROWTH/LINEST/LOGEST). Lát này sửa chung
    // một chỗ pairedNumbers nên cả họ dùng chung (SLOPE/INTERCEPT/RSQ/
    // CORREL/STEYX/COVARIANCE/FORECAST/PROB/T.TEST) đều được khóa.
    // Đối chứng: LO 24.2 không có toán tử # nên tràn chỉ khóa bằng
    // test đọc lưới trực tiếp (probe_lat192: LO tính trên vùng thường
    // tương đương để đối chiếu giá trị — xem probe_lat192.py).
    // Dữ liệu (từ trendSpillEngine lát 191): A1:A5 = 1..5,
    // B1:B5 = 2,4,5,4,5 (slope 0.6, chặn 2.2); R1 = SEQUENCE(5,1,2,1)
    // → 2..6 (slope 1, chặn 1); AC1 = {2;4;"t";4;5} → bỏ cặp (5,3):
    // slope 0.6, chặn 1.95; AF1 = {1;2;"t";4;5} → known_x tràn có chữ.
    func testSlice192SlopeInterceptForecastSpillRefs() {
        let e = trendSpillEngine()
        e.setFormula("={0;1;\"t\";2}", sheet: "Data", at: "AG1")
        e.setFormula("={0.2;0.3;0.4;0.5}", sheet: "Data", at: "AH1")
        func near(_ got: CellValue, _ want: Double, _ msg: String) {
            if case .number(let d) = got {
                XCTAssertEqual(d, want, accuracy: 1e-9, msg)
            } else {
                XCTFail("mong số \(want), nhận \(got) — \(msg)")
            }
        }
        // Đối chứng vùng thường (đường cũ, không đổi).
        near(calc(e, "=SLOPE(B1:B5,A1:A5)"), 0.6, "SLOPE vung thuong")
        near(calc(e, "=INTERCEPT(B1:B5,A1:A5)"), 2.2, "INTERCEPT vung thuong")
        // known_y / known_x tràn số: khớp đường vùng thường.
        near(calc(e, "=SLOPE(R1#,A1:A5)"), 1.0, "SLOPE known_y tran so")
        near(calc(e, "=INTERCEPT(R1#,A1:A5)"), 1.0, "INTERCEPT known_y tran so")
        near(calc(e, "=SLOPE(B1:B5,S1#)"), 0.6, "SLOPE known_x tran so")
        near(calc(e, "=INTERCEPT(B1:B5,S1#)"), 2.2, "INTERCEPT known_x tran so")
        // known_y / known_x tràn có chữ → bỏ cặp như vùng thường
        // (slope 0.6, chặn 1.95 — cùng đáp số lát 191).
        near(calc(e, "=SLOPE(AC1#,A1:A5)"), 0.6, "SLOPE known_y tran co chu")
        near(calc(e, "=INTERCEPT(AC1#,A1:A5)"), 1.95, "INTERCEPT known_y tran co chu")
        near(calc(e, "=SLOPE(B1:B5,AF1#)"), 0.6, "SLOPE known_x tran co chu")
        near(calc(e, "=INTERCEPT(B1:B5,AF1#)"), 1.95, "INTERCEPT known_x tran co chu")
        near(calc(e, "=SLOPE(AC1#,AF1#)"), 0.6, "SLOPE ca hai tran co chu")
        // Cả họ dùng chung pairedNumbers.
        near(calc(e, "=RSQ(AC1#,A1:A5)"), 0.7578947368421053, "RSQ known_y tran co chu")
        near(calc(e, "=CORREL(AC1#,A1:A5)"), 0.870571500132014, "CORREL known_y tran co chu")
        near(calc(e, "=FORECAST(6,AC1#,A1:A5)"), 5.55, "FORECAST known_y tran co chu")
        near(calc(e, "=FORECAST(6,B1:B5,AF1#)"), 5.55, "FORECAST known_x tran co chu")
        near(calc(e, "=STEYX(AC1#,A1:A5)"), 0.7582875444051552, "STEYX known_y tran co chu")
        near(calc(e, "=COVARIANCE.P(AC1#,A1:A5)"), 1.5, "COVARIANCE.P known_y tran co chu")
        near(calc(e, "=COVARIANCE.S(AC1#,A1:A5)"), 2.0, "COVARIANCE.S known_y tran co chu")
        near(calc(e, "=PROB(AG1#,AH1#,1)"), 0.3, "PROB x/prob tran co chu: bo cap roi tong = 1")
        // Tên LET giữ neo tràn → cũng là tham chiếu vùng.
        near(calc(e, "=LET(v,AC1#,SLOPE(v,A1:A5))"), 0.6, "SLOPE LET giu neo tran co chu")
        near(calc(e, "=LET(v,AF1#,INTERCEPT(B1:B5,v))"), 1.95, "INTERCEPT LET giu neo tran co chu")
        // known_y tràn trỏ vùng (=B1:B5): như vùng thường.
        near(calc(e, "=SLOPE(AE1#,A1:A5)"), 0.6, "SLOPE known_y tran tro vung")
        // Hằng mảng trực tiếp KHÔNG đổi: chữ vẫn ép → #VALUE!;
        // số vẫn tính (đối chứng SLOPE({2;4;4;5},A1:A4) = 0.9).
        XCTAssertEqual(calc(e, "=SLOPE({2;4;\"t\";4;5},A1:A5)"), .error("#VALUE!"),
                       "SLOPE hang mang truc tiep co chu")
        near(calc(e, "=SLOPE({2;4;4;5},A1:A4)"), 0.9, "SLOPE hang mang truc tiep so")
        XCTAssertEqual(calc(e, "=FORECAST(6,{2;4;\"t\";4;5},A1:A5)"), .error("#VALUE!"),
                       "FORECAST hang mang truc tiep co chu")
    }

    // MARK: M7 lát 193 — T.TEST với tham chiếu tràn (D1#): loại 1 (cặp,
    // qua pairedNumbers đã sửa lát 192), loại 2/3 (qua orderStatsNumbers
    // → flatten: phần tử tràn là .array nên direct=false, chữ bị bỏ
    // như vùng thường). Excel 365: tham chiếu tràn LÀ một tham chiếu
    // vùng. Kỳ vọng lấy từ scipy 1.11.4 (ttest_rel / ttest_ind) và từ
    // các giá trị đã khóa ở FormulaInferenceTests (lát 68) cho vùng
    // thường tương đương. Dữ liệu: trendSpillEngine — A1:A5 = 1..5,
    // B1:B5 = 2,4,5,4,5; AA1# = {2;4;8;16;32} (= D1:D5);
    // AC1# = {2;4;"t";4;5} → bỏ cặp (5,3) còn {2,4,4,5}/{1,2,4,5};
    // AF1# = {1;2;"t";4;5}; AE1# = B1:B5; M1# = {6;7;8}; R1# = 2..6,
    // S1# = 1..5 (hiệu hằng 1 → sd = 0).
    func testSlice193TTestSpillRefs() {
        let e = trendSpillEngine()
        func near(_ got: CellValue, _ want: Double, _ msg: String) {
            if case .number(let d) = got {
                XCTAssertEqual(d, want, accuracy: 1e-9, msg)
            } else {
                XCTFail("mong số \(want), nhận \(got) — \(msg)")
            }
        }
        // Đối chứng vùng thường (lát 68, không đổi): B1:B5 ở đây =
        // 2,4,5,4,5 — tức D của lát 68 — nên đối chứng là
        // T.TEST(D1:D5,C1:C5,...) của lát 68, KHÔNG phải B/A ở đó
        // (B ở lát 68 là 3,5,7,9,11).
        near(calc(e, "=T.TEST(B1:B5,A1:A5,2,1)"), 0.08900934250008564, "T.TEST loai 1 vung thuong")
        near(calc(e, "=T.TEST(B1:B5,A1:A5,2,2)"), 0.2959993049157026, "T.TEST loai 2 vung thuong")
        near(calc(e, "=T.TEST(B1:B5,A1:A5,2,3)"), 0.29795168786685805, "T.TEST loai 3 vung thuong")
        // Loại 1 — cặp: tràn số khớp vùng thường tương đương (D1:D5).
        near(calc(e, "=T.TEST(AA1#,A1:A5,2,1)"), 0.12190588293401196, "T.TEST loai 1 tran so")
        near(calc(e, "=T.TEST(AA1#,A1:A5,1,1)"), 0.06095294146700598, "T.TEST loai 1 tran so 1 phia")
        // Loại 1 — tràn có chữ → bỏ cặp như vùng thường.
        near(calc(e, "=T.TEST(AC1#,A1:A5,2,1)"), 0.21516994256954994, "T.TEST loai 1 tran co chu")
        near(calc(e, "=T.TEST(AC1#,A1:A5,1,1)"), 0.10758497128477497, "T.TEST loai 1 tran co chu 1 phia")
        near(calc(e, "=T.TEST(B1:B5,AF1#,2,1)"), 0.21516994256954994, "T.TEST loai 1 known_x tran co chu")
        near(calc(e, "=T.TEST(AC1#,AF1#,2,1)"), 0.21516994256954994, "T.TEST loai 1 ca hai tran co chu")
        // Tên LET giữ neo tràn → cũng là tham chiếu vùng.
        near(calc(e, "=LET(v,AC1#,T.TEST(v,A1:A5,2,1))"), 0.21516994256954994, "T.TEST loai 1 LET giu neo tran")
        // Tràn trỏ vùng (=B1:B5): như vùng thường (0.0890093...).
        near(calc(e, "=T.TEST(AE1#,A1:A5,2,1)"), 0.08900934250008564, "T.TEST loai 1 tran tro vung")
        // Lỗi: hiệu hằng → sd = 0; khác cỡ → #N/A; hằng mảng trực tiếp
        // có chữ → #VALUE! (pairedNumbers ép trực tiếp, như SLOPE lát 192).
        XCTAssertEqual(calc(e, "=T.TEST(R1#,S1#,2,1)"), .error("#DIV/0!"), "T.TEST loai 1 hieu hang")
        XCTAssertEqual(calc(e, "=T.TEST(M1#,A1:A5,2,1)"), .error("#N/A"), "T.TEST loai 1 khac co")
        XCTAssertEqual(calc(e, "=T.TEST({2;4;\"t\";4;5},A1:A5,2,1)"), .error("#VALUE!"),
                       "T.TEST loai 1 hang mang truc tiep co chu")
        // Loại 2 — hai mẫu, phương sai bằng: tràn số + tràn có chữ (bỏ chữ).
        near(calc(e, "=T.TEST(AA1#,A1:A5,2,2)"), 0.12586282946183208, "T.TEST loai 2 tran so")
        near(calc(e, "=T.TEST(AC1#,A1:A5,2,2)"), 0.4663698700541665, "T.TEST loai 2 tran co chu")
        near(calc(e, "=T.TEST(B1:B5,AF1#,2,2)"), 0.35697375730657804, "T.TEST loai 2 known_x tran co chu")
        near(calc(e, "=T.TEST(AC1#,AF1#,2,2)"), 0.5239419527681133, "T.TEST loai 2 ca hai tran co chu")
        near(calc(e, "=LET(v,AC1#,T.TEST(v,A1:A5,2,2))"), 0.4663698700541665, "T.TEST loai 2 LET giu neo tran")
        // Loại 3 — Welch: cùng các cặp tràn như loại 2.
        near(calc(e, "=T.TEST(AA1#,A1:A5,2,3)"), 0.16033731749367217, "T.TEST loai 3 tran so")
        near(calc(e, "=T.TEST(AC1#,A1:A5,2,3)"), 0.454154719116585, "T.TEST loai 3 tran co chu")
        near(calc(e, "=T.TEST(B1:B5,AF1#,2,3)"), 0.39022177591620394, "T.TEST loai 3 known_x tran co chu")
        near(calc(e, "=T.TEST(AC1#,AF1#,2,3)"), 0.527002104249867, "T.TEST loai 3 ca hai tran co chu")
        // LƯU Ý (không đổi lát này): hằng mảng trực tiếp qua loại 2/3
        // đi flatten → phần tử mảng direct=false nên chữ bị BỎ
        // (0.4663...), khác loại 1 (#VALUE!) — hai helper chung
        // (pairedNumbers vs orderStatsNumbers) chưa thống nhất; cần
        // Excel thật (#11) chốt trước khi đổi quy ước.
        near(calc(e, "=T.TEST({2;4;\"t\";4;5},A1:A5,2,2)"), 0.4663698700541665,
             "T.TEST loai 2 hang mang truc tiep co chu: bo chu")
    }

    // MARK: M7 lát 194 — F.TEST / Z.TEST / CHISQ.TEST với tham chiếu tràn (D1#).
    // F.TEST và Z.TEST qua orderStatsNumbers → flatten (đã sửa lát 192/193:
    // phần tử tràn là .array nên direct=false, chữ bị bỏ như vùng thường).
    // CHISQ.TEST qua grid() → eval(D1#) trả .array nên lưới tràn đi thẳng
    // vào nhánh .array. Kỳ vọng lấy từ scipy 1.11.4 (stats.f/norm/chi2) và
    // đối chứng vùng thường tương đương. Dữ liệu: trendSpillEngine —
    // A1:A5 = 1..5, B1:B5 = 2,4,5,4,5; AA1# = {2;4;8;16;32} (= D1:D5);
    // AC1# = {2;4;"t";4;5} → {2,4,4,5}; AF1# = {1;2;"t";4;5} → {1,2,4,5};
    // AE1# = B1:B5; M1# = {6;7;8}; R1# = 2..6, S1# = 1..5; AD1# = {6};
    // T1# = SEQUENCE(2,2,1,1) = [[1,2],[3,4]]. Neo phụ đặt trong test:
    // H1# = SEQUENCE(2,2,10,5) = [[10,15],[20,25]];
    // J1# = {15,15;15,"t"} (chữ bị bỏ khi tính); AG1# = {0,15;20,25};
    // đối chứng vùng thường G11:H12 = [[1,2],[3,4]], I11:J12 = [[10,15],[20,25]].
    func testSlice194FZChisqTestSpillRefs() {
        let e = trendSpillEngine()
        e.setFormula("=SEQUENCE(2,2,10,5)", sheet: "Data", at: "H1")
        e.setFormula("={15,15;15,\"t\"}", sheet: "Data", at: "J1")
        e.setFormula("={0,15;20,25}", sheet: "Data", at: "AG1")
        for (k, v) in ["G11": 1.0, "H11": 2.0, "G12": 3.0, "H12": 4.0,
                       "I11": 10.0, "J11": 15.0, "I12": 20.0, "J12": 25.0] {
            e.setValue(.number(v), sheet: "Data", at: k)
        }
        func near(_ got: CellValue, _ want: Double, _ msg: String) {
            if case .number(let d) = got {
                XCTAssertEqual(d, want, accuracy: 1e-9, msg)
            } else {
                XCTFail("mong số \(want), nhận \(got) — \(msg)")
            }
        }
        // F.TEST — tràn số khớp vùng thường tương đương (D1:D5).
        near(calc(e, "=F.TEST(AA1#,A1:A5)"), 0.0016201037763945436, "F.TEST tran so")
        near(calc(e, "=F.TEST(D1:D5,A1:A5)"), 0.0016201037763945436, "F.TEST vung thuong doi chung")
        // F.TEST — tràn có chữ → bỏ chữ như vùng thường.
        near(calc(e, "=F.TEST(AC1#,A1:A5)"), 0.7371864252086695, "F.TEST tran co chu")
        near(calc(e, "=F.TEST(B1:B5,AF1#)"), 0.45591911124590867, "F.TEST doi so 2 tran co chu")
        near(calc(e, "=F.TEST(AA1#,AC1#)"), 0.0035056604235819133, "F.TEST ca hai tran")
        // Tràn trỏ vùng (=B1:B5): như vùng thường (0.6328125 = F.TEST(D,C) lát 68).
        near(calc(e, "=F.TEST(AE1#,A1:A5)"), 0.6328125, "F.TEST tran tro vung")
        near(calc(e, "=F.TEST(R1#,S1#)"), 1.0, "F.TEST phuong sai bang nhau")
        near(calc(e, "=LET(v,AC1#,F.TEST(v,A1:A5))"), 0.7371864252086695, "F.TEST LET giu neo tran")
        XCTAssertEqual(calc(e, "=F.TEST(AD1#,A1:A5)"), .error("#DIV/0!"), "F.TEST 1 diem")
        // Hằng mảng trực tiếp có chữ qua orderStatsNumbers → bỏ chữ như loại 2/3
        // của T.TEST (lát 193), KHÔNG #VALUE! như pairedNumbers loại 1.
        near(calc(e, "=F.TEST({2;4;\"t\";4;5},A1:A5)"), 0.7371864252086695,
             "F.TEST hang mang truc tiep co chu: bo chu")
        // Z.TEST — tràn số: trung bình = x → 0.5; sigma cho trước.
        near(calc(e, "=Z.TEST(AA1#,12.4)"), 0.5, "Z.TEST tran so, x = trung binh")
        near(calc(e, "=Z.TEST(AA1#,4)"), 0.061805201184117586, "Z.TEST tran so")
        near(calc(e, "=Z.TEST(AA1#,4,5)"), 8.612072669378357e-05, "Z.TEST tran so, sigma cho truoc")
        near(calc(e, "=Z.TEST(AC1#,4)"), 0.6544488880775786, "Z.TEST tran co chu")
        near(calc(e, "=Z.TEST(AE1#,4)"), 0.5, "Z.TEST tran tro vung")
        near(calc(e, "=Z.TEST(M1#,7)"), 0.5, "Z.TEST tran 3 diem, x = trung binh")
        near(calc(e, "=LET(v,AC1#,Z.TEST(v,4))"), 0.6544488880775786, "Z.TEST LET giu neo tran")
        XCTAssertEqual(calc(e, "=Z.TEST(AD1#,1)"), .error("#DIV/0!"), "Z.TEST 1 diem, khong sigma")
        near(calc(e, "=Z.TEST(AD1#,6,2)"), 0.5, "Z.TEST 1 diem, co sigma")
        // CHISQ.TEST — tràn 2 chiều qua grid(): T1# vs H1#.
        near(calc(e, "=CHISQ.TEST(T1#,H1#)"), 7.319500324302134e-13, "CHISQ.TEST tran 2 chieu")
        near(calc(e, "=CHISQ.TEST(G11:H12,I11:J12)"), 7.319500324302134e-13,
             "CHISQ.TEST vung thuong doi chung")
        near(calc(e, "=CHISQ.TEST(T1#,J1#)"), 5.70331537701557e-09, "CHISQ.TEST tran ky vong co chu")
        near(calc(e, "=LET(v,T1#,CHISQ.TEST(v,H1#))"), 7.319500324302134e-13,
             "CHISQ.TEST LET giu neo tran")
        near(calc(e, "=CHISQ.TEST(T1#,T1#)"), 1.0, "CHISQ.TEST thuc te = ky vong")
        near(calc(e, "=CHISQ.TEST(T1#, {10,15;20,25})"), 7.319500324302134e-13,
             "CHISQ.TEST hang mang truc tiep")
        XCTAssertEqual(calc(e, "=CHISQ.TEST(T1#,AG1#)"), .error("#DIV/0!"), "CHISQ.TEST ky vong = 0")
        XCTAssertEqual(calc(e, "=CHISQ.TEST(AC1#,A1:A5)"), .error("#NUM!"), "CHISQ.TEST 1 hang, df = 0")
        XCTAssertEqual(calc(e, "=CHISQ.TEST(M1#,A1:A5)"), .error("#N/A"), "CHISQ.TEST khac co")
    }

    // MARK: M7 lát 195 — CONFIDENCE.NORM / CONFIDENCE.T với đối số mảng:
    // tham chiếu tràn (D1#) ở alpha, sd hoặc size; tên LET giữ neo tràn;
    // tràn trỏ vùng (=B1:B5); tràn 1 ô làm vô hướng; tràn ngang; hằng mảng
    // trực tiếp. CONFIDENCE.NORM/T đi qua liftScalar (lát 95) nên nâng
    // theo từng phần tử — lát này khóa hành vi tràn + lỗi từng phần tử.
    // Kỳ vọng lấy từ scipy 1.11.4 (stats.norm/t.ppf) và đối chứng vùng
    // thường tương đương. Dữ liệu: trendSpillEngine — A1:A5 = 1..5,
    // B1:B5 = 2,4,5,4,5; AE1# = B1:B5; AD1# = {6}. Neo phụ đặt trong test:
    // AH1# = {0.05;0.1;0.01} (alpha); AI1# = {100;25;16} (size);
    // AJ1# = {2;1.5;5} (sd); AK1# = {0.05;"t";0.1} (alpha có chữ);
    // AP1# = {0.05,0.1} (alpha ngang); AN1# = {0;0.05;2} (alpha ngoài
    // miền); AO1# = {1;25;16} (size, phần tử đầu < 2 cho CONFIDENCE.T).
    func testSlice195ConfidenceSpillArgs() {
        let e = trendSpillEngine()
        e.setFormula("={0.05;0.1;0.01}", sheet: "Data", at: "AH1")
        e.setFormula("={100;25;16}", sheet: "Data", at: "AI1")
        e.setFormula("={2;1.5;5}", sheet: "Data", at: "AJ1")
        e.setFormula("={0.05;\"t\";0.1}", sheet: "Data", at: "AK1")
        e.setFormula("={0.05,0.1}", sheet: "Data", at: "AP1")
        e.setFormula("={0;0.05;2}", sheet: "Data", at: "AN1")
        e.setFormula("={1;25;16}", sheet: "Data", at: "AO1")
        func spill(_ formula: String, at anchor: String = "Z1", _ cells: [String]) -> [CellValue] {
            e.setFormula(formula, sheet: "Data", at: anchor)
            e.recalculate()
            return cells.map { e.value(sheet: "Data", at: $0) }
        }
        func near(_ got: CellValue, _ want: Double, _ msg: String) {
            if case .number(let d) = got {
                XCTAssertEqual(d, want, accuracy: 1e-9, msg)
            } else {
                XCTFail("mong số \(want), nhận \(got) — \(msg)")
            }
        }
        func checkCells(_ got: [CellValue], _ want: [CellValue], _ msg: String) {            XCTAssertEqual(got.count, want.count, "số ô khác nhau: \(got) vs \(want) — \(msg)")
            for (g, w) in zip(got, want) {
                switch (g, w) {
                case (.number(let d), .number(let x)):
                    XCTAssertEqual(d, x, accuracy: 1e-9, msg)
                default:
                    XCTAssertEqual(g, w, msg)
                }
            }
        }
        // CONFIDENCE.NORM — alpha tràn.
        checkCells(spill("=CONFIDENCE.NORM(AH1#,1,100)", ["Z1", "Z2", "Z3"]),
                   [.number(0.1959963984540054), .number(0.1644853626951472),
                    .number(0.25758293035489005)], "NORM alpha tran")
        // CONFIDENCE.NORM — sd tràn / size tràn.
        checkCells(spill("=CONFIDENCE.NORM(0.05,AJ1#,100)", ["Z1", "Z2", "Z3"]),
                   [.number(0.3919927969080108), .number(0.2939945976810081),
                    .number(0.9799819922700269)], "NORM sd tran")
        checkCells(spill("=CONFIDENCE.NORM(0.05,1,AI1#)", ["Z1", "Z2", "Z3"]),
                   [.number(0.1959963984540054), .number(0.3919927969080108),
                    .number(0.4899909961350135)], "NORM size tran")
        // CONFIDENCE.NORM — cả ba đối số tràn, tính theo từng phần tử.
        checkCells(spill("=CONFIDENCE.NORM(AH1#,AJ1#,AI1#)", ["Z1", "Z2", "Z3"]),
                   [.number(0.3919927969080108), .number(0.4934560880854416),
                    .number(3.2197866294361255)], "NORM ca ba tran")
        // CONFIDENCE.T — alpha / size / cả ba tràn.
        checkCells(spill("=CONFIDENCE.T(AH1#,1,100)", ["Z1", "Z2", "Z3"]),
                   [.number(0.19842169515086827), .number(0.16603911559963896),
                    .number(0.2626405456385186)], "T alpha tran")
        checkCells(spill("=CONFIDENCE.T(0.05,1,AI1#)", ["Z1", "Z2", "Z3"]),
                   [.number(0.19842169515086827), .number(0.4127797123256041),
                    .number(0.5328623863898307)], "T size tran")
        checkCells(spill("=CONFIDENCE.T(AH1#,AJ1#,AI1#)", ["Z1", "Z2", "Z3"]),
                   [.number(0.39684339030173654), .number(0.5132646239728282),
                    .number(3.6833911041732685)], "T ca ba tran")
        // LET giữ neo tràn.
        checkCells(spill("=LET(v,AH1#,CONFIDENCE.NORM(v,1,100))", ["Z1", "Z2", "Z3"]),
                   [.number(0.1959963984540054), .number(0.1644853626951472),
                    .number(0.25758293035489005)], "NORM LET giu neo tran")
        checkCells(spill("=LET(v,AI1#,CONFIDENCE.T(0.05,1,v))", ["Z1", "Z2", "Z3"]),
                   [.number(0.19842169515086827), .number(0.4127797123256041),
                    .number(0.5328623863898307)], "T LET giu neo tran size")
        // Tràn trỏ vùng (=B1:B5) làm sd: như vùng thường.
        checkCells(spill("=CONFIDENCE.NORM(0.05,AE1#,100)",
                         ["Z1", "Z2", "Z3", "Z4", "Z5"]),
                   [.number(0.3919927969080108), .number(0.7839855938160216),
                    .number(0.9799819922700269), .number(0.7839855938160216),
                    .number(0.9799819922700269)], "NORM sd tran tro vung")
        // Tràn 1 ô làm vô hướng (size = 6).
        near(calc(e, "=CONFIDENCE.NORM(0.05,2,AD1#)"), 1.6003038921184367,
             "NORM size tran 1 o")
        near(calc(e, "=CONFIDENCE.T(0.05,2,AD1#)"), 2.0988712805908496,
             "T size tran 1 o")
        // Tràn ngang (neo Z10: AA1 đã có neo tràn ở hàng 1).
        checkCells(spill("=CONFIDENCE.NORM(AP1#,1,100)", at: "Z10", ["Z10", "AA10"]),
                   [.number(0.1959963984540054), .number(0.1644853626951472)],
                   "NORM alpha tran ngang")
        // Bí danh cũ CONFIDENCE với alpha tràn.
        checkCells(spill("=CONFIDENCE(AH1#,1,100)", ["Z1", "Z2", "Z3"]),
                   [.number(0.1959963984540054), .number(0.1644853626951472),
                    .number(0.25758293035489005)], "CONFIDENCE cu alpha tran")
        // Chữ trong alpha tràn → #VALUE! chỉ ở phần tử đó.
        checkCells(spill("=CONFIDENCE.NORM(AK1#,1,100)", ["Z1", "Z2", "Z3"]),
                   [.number(0.1959963984540054), .error("#VALUE!"),
                    .number(0.1644853626951472)], "NORM alpha tran co chu")
        // Alpha ngoài miền → #NUM! chỉ ở phần tử đó.
        checkCells(spill("=CONFIDENCE.NORM(AN1#,1,100)", ["Z1", "Z2", "Z3"]),
                   [.error("#NUM!"), .number(0.1959963984540054), .error("#NUM!")],
                   "NORM alpha tran ngoai mien")
        // CONFIDENCE.T size < 2 → #NUM! chỉ ở phần tử đó.
        checkCells(spill("=CONFIDENCE.T(0.05,1,AO1#)", ["Z1", "Z2", "Z3"]),
                   [.error("#NUM!"), .number(0.4127797123256041),
                    .number(0.5328623863898307)], "T size tran < 2")
        // Lệch kích thước giữa hai tràn → #VALUE! cả lần gọi.
        XCTAssertEqual(calc(e, "=CONFIDENCE.NORM(AH1#,AA1#,100)"), .error("#VALUE!"),
                       "NORM hai tran lech kich thuoc")
        // Hằng mảng trực tiếp.
        checkCells(spill("=CONFIDENCE.NORM({0.05;0.1},1,100)", ["Z1", "Z2"]),
                   [.number(0.1959963984540054), .number(0.1644853626951472)],
                   "NORM hang mang truc tiep")
        checkCells(spill("=CONFIDENCE.T({0.05;0.1},1,100)", ["Z1", "Z2"]),
                   [.number(0.19842169515086827), .number(0.16603911559963896)],
                   "T hang mang truc tiep")
        // Trong CSE vẫn ánh xạ theo ô (đường cũ, như các hàm nâng khác).
        checkCells(cse(e, "=CONFIDENCE.NORM(AH1#,1,100)", "H1:H3"),
                   [.number(0.1959963984540054), .number(0.1644853626951472),
                    .number(0.25758293035489005)], "NORM alpha tran trong CSE")
    }

    // MARK: M7 lát 196 — Rà soát nhóm hàm còn lại trong callArray chưa nâng:
    // khóa bí danh cũ + PEARSON/COVAR/COVARIANCE với tham chiếu tràn (D1#).
    // Rà soát (trích case của callArray/callScalar/dispatch, lát 196):
    // 96 tên chỉ có ở đường vô hướng (không qua callArray) — phân loại:
    // (a) gộp trên vùng, đúng là không nâng: SUM/AVERAGE/COUNT/MAX/MIN/
    // PRODUCT/MEDIAN/MODE/STDEV/VAR/SKEW/KURT/GEOMEAN/HARMEAN/TRIMMEAN/
    // AVEDEV/DEVSQ/SUMSQ/SUMPRODUCT/SUMX*/GCD/LCM/MULTINOMIAL/AGGREGATE/
    // SUBTOTAL/CONCAT/IMSUM/IMPRODUCT/NPV/IRR/MIRR/XNPV/XIRR/FVSCHEDULE/
    // FORECAST.ETS.SEASONALITY (53 tên);
    // (b) lười rẽ nhánh: IF/IFS/SWITCH/IFERROR/IFNA;
    // (c) gộp logic: AND/OR/XOR;
    // (d) biến động/0 đối số: RAND/RANDBETWEEN/TODAY/NOW/PI/NA/TRUE/FALSE;
    // (e) dựa trên tham chiếu: ROWS/COLUMNS/AREAS/FORMULATEXT/COUNTBLANK/
    // TYPE/SHEETS/ISOMITTED/TRIMRANGE;
    // (f) đã nâng trong dispatch (không qua callArray) và đã khóa ở các
    // lát 192–195: SLOPE/INTERCEPT/RSQ/CORREL/STEYX/COVARIANCE.P/.S,
    // T.TEST/F.TEST/Z.TEST/CHISQ.TEST (11 tên).
    // Chỉ còn 7 bí danh chung implementation với nhóm (f) mà chưa có test
    // tràn: TTEST/FTEST/ZTEST/CHITEST (→ tTest/fTest/zTest/chisqTest,
    // lát 193/194), PEARSON (→ correl, lát 192), COVAR/COVARIANCE
    // (→ covariance(sample:false), lát 192). Lát này KHÔNG sửa engine,
    // chỉ khóa: bí danh phải cho cùng đáp số với tên có dấu chấm trên
    // cùng tham chiếu tràn. Kỳ vọng lấy từ các lát 192–194 đã khóa
    // (scipy 1.11.4) + tính tay cho vùng thường. Dữ liệu: trendSpillEngine
    // — A1:A5 = 1..5, B1:B5 = 2,4,5,4,5; AA1# = {2;4;8;16;32};
    // AC1# = {2;4;"t";4;5} → {2,4,4,5}; AF1# = {1;2;"t";4;5};
    // AE1# = B1:B5; M1# = {6;7;8}; AD1# = {6};
    // T1# = SEQUENCE(2,2,1,1) = [[1,2],[3,4]]. Neo phụ đặt trong test:
    // H1# = SEQUENCE(2,2,10,5) = [[10,15],[20,25]];
    // J1# = {15,15;15,"t"}; đối chứng vùng thường G11:H12 = [[1,2],[3,4]],
    // I11:J12 = [[10,15],[20,25]].
    func testSlice196LegacyAliasSpillRefs() {
        let e = trendSpillEngine()
        e.setFormula("=SEQUENCE(2,2,10,5)", sheet: "Data", at: "H1")
        e.setFormula("={15,15;15,\"t\"}", sheet: "Data", at: "J1")
        for (k, v) in ["G11": 1.0, "H11": 2.0, "G12": 3.0, "H12": 4.0,
                       "I11": 10.0, "J11": 15.0, "I12": 20.0, "J12": 25.0] {
            e.setValue(.number(v), sheet: "Data", at: k)
        }
        func near(_ got: CellValue, _ want: Double, _ msg: String) {
            if case .number(let d) = got {
                XCTAssertEqual(d, want, accuracy: 1e-9, msg)
            } else {
                XCTFail("mong số \(want), nhận \(got) — \(msg)")
            }
        }
        // PEARSON — cùng correl() với CORREL (lát 192).
        near(calc(e, "=PEARSON(B1:B5,A1:A5)"), 0.7745966692414834, "PEARSON vung thuong")
        near(calc(e, "=PEARSON(AC1#,A1:A5)"), 0.870571500132014, "PEARSON tran co chu")
        near(calc(e, "=PEARSON(B1:B5,AF1#)"), 0.870571500132014, "PEARSON doi so 2 tran co chu")
        near(calc(e, "=LET(v,AC1#,PEARSON(v,A1:A5))"), 0.870571500132014, "PEARSON LET giu neo tran")
        near(calc(e, "=PEARSON(AE1#,A1:A5)"), 0.7745966692414834, "PEARSON tran tro vung")
        XCTAssertEqual(calc(e, "=PEARSON({2;4;\"t\";4;5},A1:A5)"), .error("#VALUE!"),
                       "PEARSON hang mang truc tiep co chu")
        // COVAR / COVARIANCE — cùng covariance(sample:false) với COVARIANCE.P.
        near(calc(e, "=COVAR(B1:B5,A1:A5)"), 1.2, "COVAR vung thuong")
        near(calc(e, "=COVAR(AC1#,A1:A5)"), 1.5, "COVAR tran co chu")
        near(calc(e, "=COVARIANCE(B1:B5,A1:A5)"), 1.2, "COVARIANCE vung thuong")
        near(calc(e, "=COVARIANCE(AC1#,A1:A5)"), 1.5, "COVARIANCE tran co chu")
        near(calc(e, "=COVARIANCE(B1:B5,AF1#)"), 1.5, "COVARIANCE doi so 2 tran co chu")
        near(calc(e, "=LET(v,AC1#,COVAR(v,A1:A5))"), 1.5, "COVAR LET giu neo tran")
        near(calc(e, "=COVAR(AE1#,A1:A5)"), 1.2, "COVAR tran tro vung")
        XCTAssertEqual(calc(e, "=COVAR({2;4;\"t\";4;5},A1:A5)"), .error("#VALUE!"),
                       "COVAR hang mang truc tiep co chu")
        // TTEST — cùng tTest() với T.TEST (lát 193): loại 1/2/3.
        near(calc(e, "=TTEST(B1:B5,A1:A5,2,1)"), 0.08900934250008564, "TTEST loai 1 vung thuong")
        near(calc(e, "=TTEST(AA1#,A1:A5,2,1)"), 0.12190588293401196, "TTEST loai 1 tran so")
        near(calc(e, "=TTEST(AC1#,A1:A5,2,1)"), 0.21516994256954994, "TTEST loai 1 tran co chu")
        near(calc(e, "=TTEST(B1:B5,AF1#,2,1)"), 0.21516994256954994, "TTEST loai 1 known_x tran co chu")
        near(calc(e, "=LET(v,AC1#,TTEST(v,A1:A5,2,1))"), 0.21516994256954994, "TTEST loai 1 LET giu neo tran")
        near(calc(e, "=TTEST(AE1#,A1:A5,2,1)"), 0.08900934250008564, "TTEST loai 1 tran tro vung")
        near(calc(e, "=TTEST(AA1#,A1:A5,2,2)"), 0.12586282946183208, "TTEST loai 2 tran so")
        near(calc(e, "=TTEST(AC1#,A1:A5,2,2)"), 0.4663698700541665, "TTEST loai 2 tran co chu")
        near(calc(e, "=TTEST(AA1#,A1:A5,2,3)"), 0.16033731749367217, "TTEST loai 3 tran so")
        near(calc(e, "=TTEST(AC1#,A1:A5,2,3)"), 0.454154719116585, "TTEST loai 3 tran co chu")
        XCTAssertEqual(calc(e, "=TTEST(M1#,A1:A5,2,1)"), .error("#N/A"), "TTEST khac co")
        XCTAssertEqual(calc(e, "=TTEST({2;4;\"t\";4;5},A1:A5,2,1)"), .error("#VALUE!"),
                       "TTEST loai 1 hang mang truc tiep co chu")
        near(calc(e, "=TTEST({2;4;\"t\";4;5},A1:A5,2,2)"), 0.4663698700541665,
             "TTEST loai 2 hang mang truc tiep co chu: bo chu")
        // FTEST — cùng fTest() với F.TEST (lát 194).
        near(calc(e, "=FTEST(AA1#,A1:A5)"), 0.0016201037763945436, "FTEST tran so")
        near(calc(e, "=FTEST(AC1#,A1:A5)"), 0.7371864252086695, "FTEST tran co chu")
        near(calc(e, "=FTEST(B1:B5,AF1#)"), 0.45591911124590867, "FTEST doi so 2 tran co chu")
        near(calc(e, "=FTEST(AE1#,A1:A5)"), 0.6328125, "FTEST tran tro vung")
        near(calc(e, "=LET(v,AC1#,FTEST(v,A1:A5))"), 0.7371864252086695, "FTEST LET giu neo tran")
        XCTAssertEqual(calc(e, "=FTEST(AD1#,A1:A5)"), .error("#DIV/0!"), "FTEST 1 diem")
        near(calc(e, "=FTEST({2;4;\"t\";4;5},A1:A5)"), 0.7371864252086695,
             "FTEST hang mang truc tiep co chu: bo chu")
        // ZTEST — cùng zTest() với Z.TEST (lát 194).
        near(calc(e, "=ZTEST(AA1#,12.4)"), 0.5, "ZTEST tran so, x = trung binh")
        near(calc(e, "=ZTEST(AA1#,4)"), 0.061805201184117586, "ZTEST tran so")
        near(calc(e, "=ZTEST(AA1#,4,5)"), 8.612072669378357e-05, "ZTEST tran so, sigma cho truoc")
        near(calc(e, "=ZTEST(AC1#,4)"), 0.6544488880775786, "ZTEST tran co chu")
        near(calc(e, "=ZTEST(AE1#,4)"), 0.5, "ZTEST tran tro vung")
        near(calc(e, "=LET(v,AC1#,ZTEST(v,4))"), 0.6544488880775786, "ZTEST LET giu neo tran")
        XCTAssertEqual(calc(e, "=ZTEST(AD1#,1)"), .error("#DIV/0!"), "ZTEST 1 diem, khong sigma")
        // CHITEST — cùng chisqTest() với CHISQ.TEST (lát 194): tràn 2 chiều.
        near(calc(e, "=CHITEST(T1#,H1#)"), 7.319500324302134e-13, "CHITEST tran 2 chieu")
        near(calc(e, "=CHITEST(G11:H12,I11:J12)"), 7.319500324302134e-13,
             "CHITEST vung thuong doi chung")
        near(calc(e, "=CHITEST(T1#,J1#)"), 5.70331537701557e-09, "CHITEST tran ky vong co chu")
        near(calc(e, "=LET(v,T1#,CHITEST(v,H1#))"), 7.319500324302134e-13, "CHITEST LET giu neo tran")
        near(calc(e, "=CHITEST(T1#,T1#)"), 1.0, "CHITEST thuc te = ky vong")
        XCTAssertEqual(calc(e, "=CHITEST(M1#,A1:A5)"), .error("#N/A"), "CHITEST khac co")
    }

    // MARK: M7 lát 197 — INDIRECT("D1#") làm known_y/known_x có chữ trong
    // họ hồi quy: TREND/GROWTH/LINEST/LOGEST (regressionData) và
    // SLOPE/INTERCEPT/RSQ/CORREL/STEYX/COVARIANCE/FORECAST/T.TEST loại 1
    // (pairedNumbers). Excel 365: INDIRECT("D1#") LÀ một tham chiếu vùng
    // nên ô chữ/rỗng trong lưới tràn bị bỏ cùng cặp như D1# trực tiếp
    // (lát 191/192); engine cũ: eval(INDIRECT) trả .array (không phải
    // .ref) và spillAnchor(of:) không nhận .call INDIRECT nên
    // yIsRef/xIsRef = false → chữ ép trực tiếp → #VALUE! cả lần gọi.
    // Lát này nhận INDIRECT("...#") là tham chiếu tràn ở hai nơi đọc dữ
    // liệu (qua indirectSpillInner — tự kiểm chứng neo thật sự tràn như
    // lát 112/185); không đổi spillAnchor(of:) để không chạm
    // OFFSET/ROW/SHEET/... (mỗi họ có đường INDIRECT riêng). Kỳ vọng =
    // đáp số đã khóa ở lát 191/192/193/196 cho cùng lưới tràn trực tiếp.
    // Dữ liệu: trendSpillEngine — A1:A5 = 1..5, B1:B5 = 2,4,5,4,5;
    // R1# = 2..6; AC1# = {2;4;"t";4;5} → bỏ cặp (5,3) còn
    // {2,4,4,5}/{1,2,4,5}; AF1# = {1;2;"t";4;5}; AA1# = {2;4;8;16;32};
    // AE1# = B1:B5; M1# = {6;7;8}; A1 là ô thường, không tràn.
    func testSlice197IndirectSpillRefsInRegression() {
        let e = trendSpillEngine()
        func near(_ got: CellValue, _ want: Double, _ msg: String) {
            if case .number(let d) = got {
                XCTAssertEqual(d, want, accuracy: 1e-9, msg)
            } else {
                XCTFail("mong số \(want), nhận \(got) — \(msg)")
            }
        }
        func checkNums(_ got: [CellValue], _ want: [Double], _ msg: String) {
            XCTAssertEqual(got.count, want.count, "số ô khác nhau: \(got) vs \(want) — \(msg)")
            for (g, w) in zip(got, want) {
                if case .number(let d) = g { XCTAssertEqual(d, w, accuracy: 1e-9, msg) }
                else { XCTFail("mong số \(w), nhận \(g) — \(msg)") }
            }
        }
        // TREND — known_y / known_x qua INDIRECT, có chữ → bỏ cặp
        // như tràn trực tiếp (lát 191: [2.55, 3.15, 4.35, 4.95]).
        checkNums(cse(e, "=TREND(INDIRECT(\"AC1#\"),A1:A5)", "H1:H4"), [2.55, 3.15, 4.35, 4.95],
                  "TREND known_y INDIRECT co chu")
        checkNums(cse(e, "=TREND(B1:B5,INDIRECT(\"AF1#\"))", "H1:H4"), [2.55, 3.15, 4.35, 4.95],
                  "TREND known_x INDIRECT co chu")
        checkNums(cse(e, "=TREND(INDIRECT(\"R1#\"),A1:A5)", "H1:H5"), [2, 3, 4, 5, 6],
                  "TREND known_y INDIRECT so")
        checkNums(cse(e, "=TREND(INDIRECT(\"AC1#\"),INDIRECT(\"AF1#\"))", "H1:H4"), [2.55, 3.15, 4.35, 4.95],
                  "TREND ca hai INDIRECT co chu")
        // GROWTH / LINEST / LOGEST — cùng regressionData.
        e.setFormula("=GROWTH(INDIRECT(\"AA1#\"),C1:C5,M1#)", sheet: "Data", at: "Z1")
        e.recalculate()
        near(e.value(sheet: "Data", at: "Z1"), 64, "GROWTH known_y INDIRECT [1]")
        near(e.value(sheet: "Data", at: "Z2"), 128, "GROWTH known_y INDIRECT [2]")
        near(e.value(sheet: "Data", at: "Z3"), 256, "GROWTH known_y INDIRECT [3]")
        checkNums(cse(e, "=LINEST(INDIRECT(\"R1#\"),A1:A5)", "H1:I1"), [1, 1],
                  "LINEST known_y INDIRECT")
        checkNums(cse(e, "=LOGEST(INDIRECT(\"AA1#\"),C1:C5)", "H1:I1"), [2, 1],
                  "LOGEST known_y INDIRECT")
        // Họ pairedNumbers — cùng đáp số lát 192/196 cho tràn trực tiếp.
        near(calc(e, "=SLOPE(INDIRECT(\"AC1#\"),A1:A5)"), 0.6, "SLOPE known_y INDIRECT co chu")
        near(calc(e, "=INTERCEPT(INDIRECT(\"AC1#\"),A1:A5)"), 1.95, "INTERCEPT known_y INDIRECT co chu")
        near(calc(e, "=SLOPE(B1:B5,INDIRECT(\"AF1#\"))"), 0.6, "SLOPE known_x INDIRECT co chu")
        near(calc(e, "=INTERCEPT(B1:B5,INDIRECT(\"AF1#\"))"), 1.95, "INTERCEPT known_x INDIRECT co chu")
        near(calc(e, "=SLOPE(INDIRECT(\"R1#\"),A1:A5)"), 1.0, "SLOPE known_y INDIRECT so")
        near(calc(e, "=RSQ(INDIRECT(\"AC1#\"),A1:A5)"), 0.7578947368421053, "RSQ known_y INDIRECT co chu")
        near(calc(e, "=CORREL(INDIRECT(\"AC1#\"),A1:A5)"), 0.870571500132014, "CORREL known_y INDIRECT co chu")
        near(calc(e, "=FORECAST(6,INDIRECT(\"AC1#\"),A1:A5)"), 5.55, "FORECAST known_y INDIRECT co chu")
        near(calc(e, "=STEYX(INDIRECT(\"AC1#\"),A1:A5)"), 0.7582875444051552, "STEYX known_y INDIRECT co chu")
        near(calc(e, "=COVARIANCE.P(INDIRECT(\"AC1#\"),A1:A5)"), 1.5, "COVARIANCE.P known_y INDIRECT co chu")
        near(calc(e, "=COVARIANCE.S(INDIRECT(\"AC1#\"),A1:A5)"), 2.0, "COVARIANCE.S known_y INDIRECT co chu")
        near(calc(e, "=T.TEST(INDIRECT(\"AC1#\"),A1:A5,2,1)"), 0.21516994256954994, "T.TEST loai 1 INDIRECT co chu")
        near(calc(e, "=T.TEST(INDIRECT(\"AC1#\"),A1:A5,2,2)"), 0.4663698700541665, "T.TEST loai 2 INDIRECT co chu")
        near(calc(e, "=T.TEST(INDIRECT(\"AC1#\"),A1:A5,2,3)"), 0.454154719116585, "T.TEST loai 3 INDIRECT co chu")
        near(calc(e, "=FTEST(INDIRECT(\"AC1#\"),A1:A5)"), 0.7371864252086695, "FTEST INDIRECT co chu")
        near(calc(e, "=ZTEST(INDIRECT(\"AC1#\"),4)"), 0.6544488880775786, "ZTEST INDIRECT co chu")
        // Kiểu R1C1 và tiền tố sheet — cùng đường indirectSpillInner.
        near(calc(e, "=SLOPE(INDIRECT(\"R1C18#\",FALSE),A1:A5)"), 1.0, "SLOPE INDIRECT R1C18 tran so (R1 = cot 18)")
        near(calc(e, "=SLOPE(INDIRECT(\"Data!AC1#\"),A1:A5)"), 0.6, "SLOPE INDIRECT co sheet, co chu")
        // Lỗi: neo không tràn → #REF! (hợp đồng INDIRECT, lát 112);
        // lệch cỡ → #REF! ở TREND, #N/A ở T.TEST (như tràn trực tiếp).
        XCTAssertEqual(calc(e, "=TREND(INDIRECT(\"A1#\"),A1:A5)"), .error("#REF!"),
                       "TREND INDIRECT neo khong tran")
        XCTAssertEqual(calc(e, "=SLOPE(INDIRECT(\"A1#\"),A1:A5)"), .error("#REF!"),
                       "SLOPE INDIRECT neo khong tran")
        XCTAssertEqual(calc(e, "=TREND(INDIRECT(\"M1#\"),A1:A5)"), .error("#REF!"),
                       "TREND INDIRECT lech co")
        XCTAssertEqual(calc(e, "=T.TEST(INDIRECT(\"M1#\"),A1:A5,2,1)"), .error("#N/A"),
                       "T.TEST INDIRECT lech co")
        // Neo bị chặn tràn → #SPILL! lan qua (như D1# trực tiếp, lát 111).
        e.setFormula("=SEQUENCE(3,1,6,1)", sheet: "Data", at: "AH1")
        e.setValue(.number(99), sheet: "Data", at: "AH2")
        XCTAssertEqual(calc(e, "=SLOPE(INDIRECT(\"AH1#\"),A1:A5)"), .error("#SPILL!"),
                       "SLOPE INDIRECT neo bi chan")
    }

    // MARK: M7 lát 198 — LET(v, INDIRECT("D1#"), ...) giữ neo tràn: Excel
    // 365: INDIRECT("D1#") LÀ một tham chiếu vùng nên biến LET ràng buộc nó
    // phải giữ neo tràn như LET(v, D1#, ...) trực tiếp (lát 114) — biến
    // sau đó là tham chiếu vùng cho họ hồi quy (bỏ cặp có chữ/rỗng như
    // vùng thường, lát 191/192/197) và cho OFFSET (dịch trên lưới tràn,
    // lát 113). Engine cũ: letCall chỉ ghi neo qua spillAnchor(of:) —
    // không nhận .call INDIRECT — nên v chỉ là mảng: chữ ép trực tiếp →
    // #VALUE! cả lần gọi, OFFSET(v,...) cũng #VALUE!.
    // Lát này ghi neo cho INDIRECT("...#") trong letCall (qua
    // indirectSpillInner — tự kiểm chứng neo thật sự tràn như lát
    // 112/116/197); không đổi spillAnchor(of:) để không chạm
    // OFFSET/ROW/SHEET/... (mỗi họ có đường INDIRECT riêng).
    // Kỳ vọng = đáp số đã khóa ở lát 191/192/193/196/197 cho cùng lưới
    // tràn trực tiếp. Dữ liệu: trendSpillEngine — A1:A5 = 1..5,
    // B1:B5 = 2,4,5,4,5; R1# = 2..6; AC1# = {2;4;"t";4;5} → bỏ cặp
    // (5,3) còn {2,4,4,5}/{1,2,4,5}; AF1# = {1;2;"t";4;5};
    // M1# = {6;7;8}; A1 là ô thường, không tràn.
    func testSlice198LetKeepsIndirectSpillAnchor() {
        let e = trendSpillEngine()
        func near(_ got: CellValue, _ want: Double, _ msg: String) {
            if case .number(let d) = got {
                XCTAssertEqual(d, want, accuracy: 1e-9, msg)
            } else {
                XCTFail("mong số \(want), nhận \(got) — \(msg)")
            }
        }
        func checkNums(_ got: [CellValue], _ want: [Double], _ msg: String) {
            XCTAssertEqual(got.count, want.count, "số ô khác nhau: \(got) vs \(want) — \(msg)")
            for (g, w) in zip(got, want) {
                if case .number(let d) = g { XCTAssertEqual(d, w, accuracy: 1e-9, msg) }
                else { XCTFail("mong số \(w), nhận \(g) — \(msg)") }
            }
        }
        // Đối chứng: LET với tràn trực tiếp đã giữ neo từ lát 114.
        near(calc(e, "=LET(v,R1#,SLOPE(v,A1:A5))"), 1.0, "doi chung LET tran truc tiep")
        near(calc(e, "=LET(v,INDIRECT(\"AC1#\"),SLOPE(v,A1:A5))"), 0.6, "SLOPE LET INDIRECT known_y co chu")
        near(calc(e, "=LET(v,INDIRECT(\"AC1#\"),INTERCEPT(v,A1:A5))"), 1.95, "INTERCEPT LET INDIRECT co chu")
        near(calc(e, "=LET(v,INDIRECT(\"AF1#\"),SLOPE(B1:B5,v))"), 0.6, "SLOPE LET INDIRECT known_x co chu")
        near(calc(e, "=LET(v,INDIRECT(\"AC1#\"),RSQ(v,A1:A5))"), 0.7578947368421053, "RSQ LET INDIRECT co chu")
        near(calc(e, "=LET(v,INDIRECT(\"R1#\"),SLOPE(v,A1:A5))"), 1.0, "SLOPE LET INDIRECT so")
        checkNums(cse(e, "=LET(y,INDIRECT(\"AC1#\"),TREND(y,A1:A5))", "H1:H4"), [2.55, 3.15, 4.35, 4.95],
                  "TREND LET INDIRECT co chu")
        // OFFSET trên biến LET giữ neo: dịch trên lưới tràn như OFFSET(D1#,...).
        checkNums(cse(e, "=LET(v,INDIRECT(\"R1#\"),OFFSET(v,1,0))", "H1:H4"), [3, 4, 5, 6],
                  "OFFSET LET INDIRECT dich 1 hang")
        // LET lồng nhau: biến trong kế thừa neo qua nhánh .name.
        near(calc(e, "=LET(v,INDIRECT(\"AC1#\"),LET(w,v,SLOPE(w,A1:A5)))"), 0.6,
             "SLOPE LET long nhau ke thua neo")
        // Kiểu R1C1 và tiền tố sheet — cùng đường indirectSpillInner.
        near(calc(e, "=LET(v,INDIRECT(\"R1C18#\",FALSE),SLOPE(v,A1:A5))"), 1.0,
             "SLOPE LET INDIRECT R1C18 tran so (R1 = cot 18)")
        near(calc(e, "=LET(v,INDIRECT(\"Data!AC1#\"),SLOPE(v,A1:A5))"), 0.6,
             "SLOPE LET INDIRECT co sheet, co chu")
        // Gán lại bằng hằng mảng có chữ → xóa neo cũ: chữ ép trực tiếp → #VALUE!.
        XCTAssertEqual(calc(e, "=LET(v,INDIRECT(\"AC1#\"),LET(v,{2;4;\"t\";4;5},SLOPE(v,A1:A5)))"),
                       .error("#VALUE!"), "gan lai hang mang xoa neo")
        // Lỗi: neo không tràn → #REF! (hợp đồng INDIRECT, lát 112);
        // lệch cỡ → #N/A (như tràn trực tiếp, lát 197).
        XCTAssertEqual(calc(e, "=LET(v,INDIRECT(\"A1#\"),SLOPE(v,A1:A5))"), .error("#REF!"),
                       "LET INDIRECT neo khong tran")
        XCTAssertEqual(calc(e, "=LET(v,INDIRECT(\"M1#\"),SLOPE(v,A1:A5))"), .error("#N/A"),
                       "LET INDIRECT lech co")
        XCTAssertEqual(calc(e, "=LET(v,INDIRECT(\"M1#\"),T.TEST(v,A1:A5,2,1))"), .error("#N/A"),
                       "T.TEST LET INDIRECT lech co")
        // Neo bị chặn tràn → #SPILL! lan qua (như D1# trực tiếp, lát 111).
        e.setFormula("=SEQUENCE(3,1,6,1)", sheet: "Data", at: "AH1")
        e.setValue(.number(99), sheet: "Data", at: "AH2")
        XCTAssertEqual(calc(e, "=LET(v,INDIRECT(\"AH1#\"),SLOPE(v,A1:A5))"), .error("#SPILL!"),
                       "LET INDIRECT neo bi chan")
    }

    // MARK: M7 lát 199 — LAMBDA(v, ...)(INDIRECT("D1#")) giữ neo tràn:
    // Excel 365: INDIRECT("D1#") LÀ một tham chiếu vùng nên tham số
    // LAMBDA ràng buộc nó phải giữ neo tràn như LAMBDA(v, ...)(D1#)
    // trực tiếp (lát 114) và như LET ở lát 198 — tham số sau đó là
    // tham chiếu vùng cho họ hồi quy (bỏ cặp có chữ/rỗng như vùng
    // thường, lát 191/192/197) và cho OFFSET (dịch trên lưới tràn,
    // lát 113). Engine cũ: applyLambdaValue chỉ ghi neo qua
    // spillAnchor(of:) — không nhận .call INDIRECT — nên v chỉ là
    // mảng: chữ ép trực tiếp → #VALUE! cả lần gọi, OFFSET(v,...)
    // cũng #VALUE!.
    // Lát này ghi neo cho INDIRECT("...#") trong applyLambdaValue
    // (qua indirectSpillAnchor, đúng mẫu lát 198); không đổi
    // spillAnchor(of:) để không chạm OFFSET/ROW/SHEET/... (mỗi họ
    // có đường INDIRECT riêng). Tràn 3D vẫn đi nhánh
    // threeDSpillAnchor sau.
    // Kỳ vọng = đáp số đã khóa ở lát 191/192/193/196/197/198 cho
    // cùng lưới tràn trực tiếp và LET. Dữ liệu: trendSpillEngine —
    // A1:A5 = 1..5, B1:B5 = 2,4,5,4,5; R1# = 2..6;
    // AC1# = {2;4;"t";4;5} → bỏ cặp (5,3) còn {2,4,4,5}/{1,2,4,5};
    // AF1# = {1;2;"t";4;5}; M1# = {6;7;8}; A1 là ô thường, không tràn.
    func testSlice199LambdaKeepsIndirectSpillAnchor() {
        let e = trendSpillEngine()
        func near(_ got: CellValue, _ want: Double, _ msg: String) {
            if case .number(let d) = got {
                XCTAssertEqual(d, want, accuracy: 1e-9, msg)
            } else {
                XCTFail("mong số \(want), nhận \(got) — \(msg)")
            }
        }
        func checkNums(_ got: [CellValue], _ want: [Double], _ msg: String) {
            XCTAssertEqual(got.count, want.count, "số ô khác nhau: \(got) vs \(want) — \(msg)")
            for (g, w) in zip(got, want) {
                if case .number(let d) = g { XCTAssertEqual(d, w, accuracy: 1e-9, msg) }
                else { XCTFail("mong số \(w), nhận \(g) — \(msg)") }
            }
        }
        // Đối chứng: LAMBDA với tràn trực tiếp đã giữ neo từ lát 114.
        near(calc(e, "=LAMBDA(v,SLOPE(v,A1:A5))(R1#)"), 1.0, "doi chung LAMBDA tran truc tiep")
        near(calc(e, "=LAMBDA(v,SLOPE(v,A1:A5))(INDIRECT(\"AC1#\"))"), 0.6, "SLOPE LAMBDA INDIRECT known_y co chu")
        near(calc(e, "=LAMBDA(v,INTERCEPT(v,A1:A5))(INDIRECT(\"AC1#\"))"), 1.95, "INTERCEPT LAMBDA INDIRECT co chu")
        near(calc(e, "=LAMBDA(v,SLOPE(B1:B5,v))(INDIRECT(\"AF1#\"))"), 0.6, "SLOPE LAMBDA INDIRECT known_x co chu")
        near(calc(e, "=LAMBDA(v,RSQ(v,A1:A5))(INDIRECT(\"AC1#\"))"), 0.7578947368421053, "RSQ LAMBDA INDIRECT co chu")
        near(calc(e, "=LAMBDA(v,SLOPE(v,A1:A5))(INDIRECT(\"R1#\"))"), 1.0, "SLOPE LAMBDA INDIRECT so")
        // Hai tham số: một INDIRECT tràn, một vùng thường.
        near(calc(e, "=LAMBDA(y,x,SLOPE(y,x))(INDIRECT(\"AC1#\"),A1:A5)"), 0.6, "SLOPE LAMBDA 2 tham so INDIRECT + vung")
        checkNums(cse(e, "=LAMBDA(y,TREND(y,A1:A5))(INDIRECT(\"AC1#\"))", "H1:H4"), [2.55, 3.15, 4.35, 4.95],
                  "TREND LAMBDA INDIRECT co chu")
        // OFFSET trên tham số LAMBDA giữ neo: dịch trên lưới tràn như OFFSET(D1#,...).
        checkNums(cse(e, "=LAMBDA(v,OFFSET(v,1,0))(INDIRECT(\"R1#\"))", "H1:H4"), [3, 4, 5, 6],
                  "OFFSET LAMBDA INDIRECT dich 1 hang")
        // LAMBDA lồng nhau: tham số trong kế thừa neo qua nhánh .name.
        near(calc(e, "=LAMBDA(v,LAMBDA(w,SLOPE(w,A1:A5))(v))(INDIRECT(\"AC1#\"))"), 0.6,
             "SLOPE LAMBDA long nhau ke thua neo")
        // LAMBDA gắn qua LET rồi gọi tên: đi đường call → applyLambdaValue.
        near(calc(e, "=LET(f,LAMBDA(v,SLOPE(v,A1:A5)),f(INDIRECT(\"AC1#\")))"), 0.6,
             "SLOPE LET-bound LAMBDA INDIRECT co chu")
        // Kiểu R1C1 và tiền tố sheet — cùng đường indirectSpillInner.
        near(calc(e, "=LAMBDA(v,SLOPE(v,A1:A5))(INDIRECT(\"R1C18#\",FALSE))"), 1.0,
             "SLOPE LAMBDA INDIRECT R1C18 tran so (R1 = cot 18)")
        near(calc(e, "=LAMBDA(v,SLOPE(v,A1:A5))(INDIRECT(\"Data!AC1#\"))"), 0.6,
             "SLOPE LAMBDA INDIRECT co sheet, co chu")
        // Gán lại bằng hằng mảng có chữ trong thân → xóa neo cũ: chữ ép trực tiếp → #VALUE!.
        XCTAssertEqual(calc(e, "=LAMBDA(v,LET(v,{2;4;\"t\";4;5},SLOPE(v,A1:A5)))(INDIRECT(\"AC1#\"))"),
                       .error("#VALUE!"), "gan lai hang mang xoa neo")
        // Lỗi: neo không tràn → #REF! (hợp đồng INDIRECT, lát 112);
        // lệch cỡ → #N/A (như tràn trực tiếp, lát 197).
        XCTAssertEqual(calc(e, "=LAMBDA(v,SLOPE(v,A1:A5))(INDIRECT(\"A1#\"))"), .error("#REF!"),
                       "LAMBDA INDIRECT neo khong tran")
        XCTAssertEqual(calc(e, "=LAMBDA(v,SLOPE(v,A1:A5))(INDIRECT(\"M1#\"))"), .error("#N/A"),
                       "LAMBDA INDIRECT lech co")
        XCTAssertEqual(calc(e, "=LAMBDA(v,T.TEST(v,A1:A5,2,1))(INDIRECT(\"M1#\"))"), .error("#N/A"),
                       "T.TEST LAMBDA INDIRECT lech co")
        // Neo bị chặn tràn → #SPILL! lan qua (như D1# trực tiếp, lát 111).
        e.setFormula("=SEQUENCE(3,1,6,1)", sheet: "Data", at: "AH1")
        e.setValue(.number(99), sheet: "Data", at: "AH2")
        XCTAssertEqual(calc(e, "=LAMBDA(v,SLOPE(v,A1:A5))(INDIRECT(\"AH1#\"))"), .error("#SPILL!"),
                       "LAMBDA INDIRECT neo bi chan")
    }

    // MARK: M7 lát 200 — LET/LAMBDA giữ neo tràn một sheet qua
    // IF/IFS/SWITCH/CHOOSE chọn nhánh tràn:
    // Excel 365: IF(TRUE, D1#, ...) / CHOOSE(1, D1#) / IFS(TRUE, D1#) /
    // SWITCH(1, 1, D1#, ...) trả về chính tham chiếu tràn của nhánh được
    // chọn, nên biến LET / tham số LAMBDA ràng buộc nó phải giữ neo tràn
    // như gán trực tiếp D1# (lát 114), như INDIRECT("D1#") (lát 198/199).
    // Engine cũ: letCall/applyLambdaValue chỉ ghi neo qua spillAnchor
    // (tràn trực tiếp), indirectSpillAnchor (INDIRECT trực tiếp) và
    // threeDSpillAnchor (tràn 3D, kể cả qua IF/CHOOSE — lát 150/153) nên
    // nhánh IF/CHOOSE một sheet chỉ còn là mảng: chữ ép trực tiếp →
    // #VALUE! cả lần gọi hồi quy, OFFSET(v,...) cũng #VALUE!.
    // Lát này thêm branchSpillAnchor — chọn nhánh như threeDSpillAnchors
    // (lát 153) rồi đệ quy vào neo một sheet của nhánh đó (tràn trực
    // tiếp / INDIRECT / tên giữ tràn / lồng IF/CHOOSE); điều kiện/khóa
    // lỗi, mảng/vùng, không có nhánh khớp → nil (giá trị đã tính xong
    // trước khi ghi neo nên đường thường đã trả lỗi đúng hợp đồng).
    // Không đổi spillAnchor(of:) để không chạm OFFSET/ROW/SHEET/...
    // Giới hạn còn lại: đối số hồi quy trực tiếp qua IF/CHOOSE/OFFSET
    // (vd. SLOPE(IF(TRUE,INDIRECT("AC1#"),0),...) hay
    // SLOPE(OFFSET(AC1#,1,0),...)) vẫn #VALUE! — pairedNumbers /
    // regressionData chưa nhận các dạng đó là tham chiếu (probe lat200
    // ca 1/3/4/24/25, lat200-offset ca 1); đó là đường đọc dữ liệu hồi
    // quy, khác đường ghi neo LET/LAMBDA ở đây — để lát sau.
    // Kỳ vọng = đáp số đã khóa ở lát 191/192/193/196/197/198/199 cho
    // cùng lưới tràn trực tiếp và LET/LAMBDA qua INDIRECT; đối chứng LO
    // 24.2.7.2 cho nhánh chọn vùng thường: SLOPE(IF/IFS/SWITCH(...K1:K5...))
    // = 0.6, CHOOSE = 0.6 (probe lat200). Dữ liệu: trendSpillEngine —
    // A1:A5 = 1..5, B1:B5 = 2,4,5,4,5; R1# = 2..6;
    // AC1# = {2;4;"t";4;5} → bỏ cặp (5,3) còn {2,4,4,5}/{1,2,4,5};
    // AF1# = {1;2;"t";4;5}; M1# = {6;7;8}; A1 là ô thường, không tràn.
    func testSlice200LetLambdaKeepBranchSpillAnchor() {
        let e = trendSpillEngine()
        func near(_ got: CellValue, _ want: Double, _ msg: String) {
            if case .number(let d) = got {
                XCTAssertEqual(d, want, accuracy: 1e-9, msg)
            } else {
                XCTFail("mong số \(want), nhận \(got) — \(msg)")
            }
        }
        func checkNums(_ got: [CellValue], _ want: [Double], _ msg: String) {
            XCTAssertEqual(got.count, want.count, "số ô khác nhau: \(got) vs \(want) — \(msg)")
            for (g, w) in zip(got, want) {
                if case .number(let d) = g { XCTAssertEqual(d, w, accuracy: 1e-9, msg) }
                else { XCTFail("mong số \(w), nhận \(g) — \(msg)") }
            }
        }
        // Đối chứng: nhánh chọn vùng thường đã đúng từ trước.
        near(calc(e, "=SLOPE(IF(TRUE,B1:B5,A1:A5),A1:A5)"), 0.6, "doi chung IF vung thuong")
        // LET qua IF/IFS/SWITCH/CHOOSE chọn INDIRECT tràn có chữ.
        near(calc(e, "=LET(v,IF(TRUE,INDIRECT(\"AC1#\"),A1:A5),SLOPE(v,A1:A5))"), 0.6, "SLOPE LET IF INDIRECT co chu")
        near(calc(e, "=LET(v,IF(FALSE,A1:A5,INDIRECT(\"AC1#\")),SLOPE(v,A1:A5))"), 0.6, "SLOPE LET IF nhanh else INDIRECT co chu")
        near(calc(e, "=LET(v,CHOOSE(1,INDIRECT(\"AC1#\"),A1:A5),SLOPE(v,A1:A5))"), 0.6, "SLOPE LET CHOOSE 1 INDIRECT co chu")
        near(calc(e, "=LET(v,CHOOSE(2,A1:A5,INDIRECT(\"AC1#\")),SLOPE(v,A1:A5))"), 0.6, "SLOPE LET CHOOSE 2 INDIRECT co chu")
        near(calc(e, "=LET(v,IFS(TRUE,INDIRECT(\"AC1#\")),SLOPE(v,A1:A5))"), 0.6, "SLOPE LET IFS INDIRECT co chu")
        near(calc(e, "=LET(v,IFS(FALSE,0,TRUE,INDIRECT(\"AC1#\")),SLOPE(v,A1:A5))"), 0.6, "SLOPE LET IFS nhanh 2 INDIRECT co chu")
        near(calc(e, "=LET(v,SWITCH(1,1,INDIRECT(\"AC1#\"),A1:A5),SLOPE(v,A1:A5))"), 0.6, "SLOPE LET SWITCH INDIRECT co chu")
        near(calc(e, "=LET(v,SWITCH(2,1,A1:A5,INDIRECT(\"AC1#\")),SLOPE(v,A1:A5))"), 0.6, "SLOPE LET SWITCH mac dinh INDIRECT co chu")
        near(calc(e, "=LET(v,IF(TRUE,INDIRECT(\"AC1#\"),A1:A5),INTERCEPT(v,A1:A5))"), 1.95, "INTERCEPT LET IF INDIRECT co chu")
        near(calc(e, "=LET(v,IF(TRUE,INDIRECT(\"AC1#\"),A1:A5),RSQ(v,A1:A5))"), 0.7578947368421053, "RSQ LET IF INDIRECT co chu")
        near(calc(e, "=LET(v,IF(TRUE,INDIRECT(\"R1#\"),0),SLOPE(v,A1:A5))"), 1.0, "SLOPE LET IF INDIRECT so")
        // Nhánh là tràn trực tiếp (không INDIRECT).
        near(calc(e, "=LET(v,IF(TRUE,AC1#,A1:A5),SLOPE(v,A1:A5))"), 0.6, "SLOPE LET IF tran truc tiep co chu")
        near(calc(e, "=LET(v,CHOOSE(1,AC1#),SLOPE(v,A1:A5))"), 0.6, "SLOPE LET CHOOSE tran truc tiep co chu")
        near(calc(e, "=LET(v,IFS(TRUE,AC1#),SLOPE(v,A1:A5))"), 0.6, "SLOPE LET IFS tran truc tiep co chu")
        // Lồng nhau: IF chọn CHOOSE chọn INDIRECT tràn.
        near(calc(e, "=LET(v,IF(TRUE,CHOOSE(1,INDIRECT(\"AC1#\")),0),SLOPE(v,A1:A5))"), 0.6, "SLOPE LET IF long CHOOSE INDIRECT")
        // Nhánh không tràn được chọn: v là vùng thường → SLOPE = 1.0.
        near(calc(e, "=LET(v,IF(FALSE,INDIRECT(\"AC1#\"),A1:A5),SLOPE(v,A1:A5))"), 1.0, "SLOPE LET IF chon vung thuong")
        // OFFSET trên biến LET giữ neo qua nhánh IF: dịch trên lưới tràn
        // như OFFSET(R1#,1,0) → {3;4;5;6} (đọc qua CSE như lát 199;
        // SLOPE(OFFSET(tràn),...) là khoảng trống có sẵn khác — probe
        // lat200-offset: cả OFFSET(AC1#,1,0) trực tiếp cũng #VALUE!,
        // pairedNumbers chưa nhận OFFSET(tràn) là tham chiếu — để lát sau).
        checkNums(cse(e, "=LET(v,IF(TRUE,INDIRECT(\"R1#\"),0),OFFSET(v,1,0))", "H1:H4"), [3, 4, 5, 6],
                  "OFFSET LET IF INDIRECT dich 1 hang")
        checkNums(cse(e, "=LET(v,IF(TRUE,INDIRECT(\"AC1#\"),0),TREND(v,A1:A5))", "H1:H4"), [2.55, 3.15, 4.35, 4.95],
                  "TREND LET IF INDIRECT co chu")
        // LAMBDA: đối số là IF/CHOOSE/IFS/SWITCH chọn INDIRECT tràn.
        near(calc(e, "=LAMBDA(v,SLOPE(v,A1:A5))(IF(TRUE,INDIRECT(\"AC1#\"),0))"), 0.6, "SLOPE LAMBDA IF INDIRECT co chu")
        near(calc(e, "=LAMBDA(v,SLOPE(v,A1:A5))(CHOOSE(1,INDIRECT(\"AC1#\")))"), 0.6, "SLOPE LAMBDA CHOOSE INDIRECT co chu")
        near(calc(e, "=LAMBDA(v,SLOPE(v,A1:A5))(IFS(TRUE,INDIRECT(\"AC1#\")))"), 0.6, "SLOPE LAMBDA IFS INDIRECT co chu")
        near(calc(e, "=LAMBDA(v,SLOPE(v,A1:A5))(SWITCH(1,1,INDIRECT(\"AC1#\")))"), 0.6, "SLOPE LAMBDA SWITCH INDIRECT co chu")
        near(calc(e, "=LAMBDA(v,SLOPE(v,A1:A5))(IF(TRUE,AC1#,0))"), 0.6, "SLOPE LAMBDA IF tran truc tiep co chu")
        checkNums(cse(e, "=LAMBDA(v,OFFSET(v,1,0))(IF(TRUE,INDIRECT(\"R1#\"),0))", "H1:H4"), [3, 4, 5, 6], "OFFSET LAMBDA IF INDIRECT dich 1 hang")
        // LAMBDA lồng nhau qua IF: tham số trong kế thừa neo.
        near(calc(e, "=LAMBDA(v,LAMBDA(w,SLOPE(w,A1:A5))(v))(IF(TRUE,INDIRECT(\"AC1#\"),0))"), 0.6,
             "SLOPE LAMBDA long nhau ke thua neo qua IF")
        // Lỗi: neo không tràn → #REF!; lệch cỡ → #N/A; điều kiện lỗi →
        // lỗi lan ra; không nhánh nào khớp → #N/A; CHOOSE chỉ số 0 → #VALUE!.
        XCTAssertEqual(calc(e, "=LET(v,IF(TRUE,INDIRECT(\"A1#\"),0),SLOPE(v,A1:A5))"), .error("#REF!"), "LET IF INDIRECT neo khong tran")
        XCTAssertEqual(calc(e, "=LET(v,IF(TRUE,INDIRECT(\"M1#\"),0),SLOPE(v,A1:A5))"), .error("#N/A"), "LET IF INDIRECT lech co")
        XCTAssertEqual(calc(e, "=LET(v,CHOOSE(1,INDIRECT(\"M1#\")),SLOPE(v,A1:A5))"), .error("#N/A"), "LET CHOOSE INDIRECT lech co")
        XCTAssertEqual(calc(e, "=LET(v,IF(1/0,INDIRECT(\"AC1#\"),0),SLOPE(v,A1:A5))"), .error("#DIV/0!"), "LET IF dieu kien loi lan ra")
        XCTAssertEqual(calc(e, "=LET(v,IFS(FALSE,INDIRECT(\"AC1#\")),SLOPE(v,A1:A5))"), .error("#N/A"), "LET IFS khong nhanh nao khop")
        XCTAssertEqual(calc(e, "=LET(v,SWITCH(2,1,INDIRECT(\"AC1#\")),SLOPE(v,A1:A5))"), .error("#N/A"), "LET SWITCH khong khop khong mac dinh")
        XCTAssertEqual(calc(e, "=LET(v,CHOOSE(0,INDIRECT(\"AC1#\")),SLOPE(v,A1:A5))"), .error("#VALUE!"), "LET CHOOSE chi so 0")
        // Gán lại bằng hằng mảng có chữ trong thân → xóa neo cũ: chữ ép trực tiếp → #VALUE!.
        XCTAssertEqual(calc(e, "=LET(v,IF(TRUE,INDIRECT(\"AC1#\"),0),LET(v,{2;4;\"t\";4;5},SLOPE(v,A1:A5)))"),
                       .error("#VALUE!"), "gan lai hang mang xoa neo")
        // Neo bị chặn tràn → #SPILL! lan qua (như D1# trực tiếp, lát 111).
        e.setFormula("=SEQUENCE(3,1,6,1)", sheet: "Data", at: "AH1")
        e.setValue(.number(99), sheet: "Data", at: "AH2")
        XCTAssertEqual(calc(e, "=LET(v,IF(TRUE,INDIRECT(\"AH1#\"),0),SLOPE(v,A1:A5))"), .error("#SPILL!"),
                       "LET IF INDIRECT neo bi chan")
    }

    // MARK: M7 lát 201 — đối số hồi quy trực tiếp qua IF/IFS/SWITCH/
    // CHOOSE chọn tràn và OFFSET trên tràn:
    // Excel 365: IF(TRUE, D1#, ...)/CHOOSE(1, D1#)/IFS/SWITCH chọn nhánh
    // tràn và OFFSET(D1#,1,0) trả về chính tham chiếu (cửa sổ) của lưới
    // tràn, nên SLOPE/INTERCEPT/RSQ/CORREL/TREND/... nhận chúng như vùng
    // thường: ô chữ/logic/rỗng trong lưới bị bỏ cùng cặp (lát 191/192)
    // thay vì #VALUE!. Engine cũ: pairedNumbers/regressionData chỉ nhận
    // vùng thường (grid.sheet), tràn trực tiếp / tên LET giữ neo /
    // INDIRECT("D1#") (isSpillRefExpr, lát 191/197) nên các dạng này còn
    // là mảng: chữ ép trực tiếp → #VALUE! (probe lat200 ca 1/3/4/24/25,
    // lat200-offset ca 1). Lát này thêm isRegressionRefExpr — nhánh
    // IF/IFS/SWITCH/CHOOSE chọn tràn (branchSpillAnchor, lát 200) và
    // OFFSET trên tràn (offsetSpillEndpoint, lát 120/121; kể cả OFFSET
    // trên nhánh IF chọn tràn) cũng là tham chiếu vùng; chỉ dùng ở hai
    // nơi đọc dữ liệu hồi quy, không đổi spillAnchor(of:).
    // OFFSET trên tràn (OFFSET giữ nguyên cỡ vùng: OFFSET(AC1#,1,0) là
    // 5 hàng AC2:AC6 = {4;"t";4;5;∅}, ghép A1:A5 rồi bỏ cặp chữ/rỗng).
    // Đối chứng LO 24.2.7.2 (probe_lat201): LO chưa hỗ trợ tràn kiểu
    // Excel ở các dạng này (#VALUE!/#REF! hầu hết các ca) nên đáp số
    // khóa theo ngữ nghĩa Excel đã khóa ở lát 191/192/193/196/197/198/
    // 199/200 cho cùng lưới tràn trực tiếp + tính tay: OFFSET(AC1#,1,0)
    // ghép A1:A5 → bỏ cặp (3,"t") và (5,∅) còn y={4,4,5}/x={1,3,4}
    // → SLOPE 2/7, INTERCEPT 25/7; OFFSET(R1#,1,0) = {3;4;5;6;∅} → 1.0.
    // Dữ liệu: trendSpillEngine — A1:A5 = 1..5; AC1# = {2;4;"t";4;5};
    // AF1# = {1;2;"t";4;5}; R1# = 2..6; M1# = {6;7;8}.
    // Giới hạn còn lại: OFFSET lồng trên nhánh IF qua tên định nghĩa
    // (tên =OFFSET(IF(...))) và INDEX(...,0,...) trên tràn vẫn #VALUE!
    // — spillRange chưa theo nhánh IF, để lát sau.
    func testSlice201RegressionArgsViaBranchAndOffsetOnSpill() {
        let e = trendSpillEngine()
        func near(_ got: CellValue, _ want: Double, _ msg: String) {
            if case .number(let d) = got {
                XCTAssertEqual(d, want, accuracy: 1e-9, msg)
            } else {
                XCTFail("mong số \(want), nhận \(got) — \(msg)")
            }
        }
        func checkNums(_ got: [CellValue], _ want: [Double], _ msg: String) {
            XCTAssertEqual(got.count, want.count, "số ô khác nhau: \(got) vs \(want) — \(msg)")
            for (g, w) in zip(got, want) {
                if case .number(let d) = g { XCTAssertEqual(d, w, accuracy: 1e-9, msg) }
                else { XCTFail("mong số \(w), nhận \(g) — \(msg)") }
            }
        }
        // Nhánh chọn tràn qua INDIRECT/tràn trực tiếp, cả hai phía.
        near(calc(e, "=SLOPE(IF(TRUE,INDIRECT(\"AC1#\"),0),A1:A5)"), 0.6, "SLOPE IF INDIRECT co chu truc tiep")
        near(calc(e, "=SLOPE(IF(FALSE,A1:A5,INDIRECT(\"AC1#\")),A1:A5)"), 0.6, "SLOPE IF nhanh else INDIRECT co chu truc tiep")
        near(calc(e, "=SLOPE(CHOOSE(1,AC1#),A1:A5)"), 0.6, "SLOPE CHOOSE tran truc tiep co chu")
        near(calc(e, "=SLOPE(CHOOSE(2,A1:A5,AC1#),A1:A5)"), 0.6, "SLOPE CHOOSE 2 tran truc tiep co chu")
        near(calc(e, "=SLOPE(IFS(TRUE,AC1#),A1:A5)"), 0.6, "SLOPE IFS tran truc tiep co chu")
        near(calc(e, "=SLOPE(IFS(FALSE,0,TRUE,INDIRECT(\"AC1#\")),A1:A5)"), 0.6, "SLOPE IFS nhanh 2 INDIRECT co chu truc tiep")
        near(calc(e, "=SLOPE(SWITCH(1,1,AC1#),A1:A5)"), 0.6, "SLOPE SWITCH tran truc tiep co chu")
        near(calc(e, "=SLOPE(SWITCH(2,1,A1:A5,INDIRECT(\"AC1#\")),A1:A5)"), 0.6, "SLOPE SWITCH mac dinh INDIRECT co chu truc tiep")
        near(calc(e, "=SLOPE(IF(TRUE,AC1#,0),A1:A5)"), 0.6, "SLOPE IF tran truc tiep co chu truc tiep")
        near(calc(e, "=SLOPE(A1:A5,IF(TRUE,AF1#,0))"), 1.0, "SLOPE chu o phia known_x qua IF")
        near(calc(e, "=INTERCEPT(IF(TRUE,INDIRECT(\"AC1#\"),0),A1:A5)"), 1.95, "INTERCEPT IF INDIRECT co chu truc tiep")
        near(calc(e, "=RSQ(CHOOSE(1,AC1#),A1:A5)"), 0.7578947368421053, "RSQ CHOOSE tran truc tiep co chu")
        near(calc(e, "=CORREL(IF(TRUE,INDIRECT(\"AC1#\"),0),A1:A5)"), 0.870571500132014, "CORREL IF INDIRECT co chu truc tiep")
        // Nhánh chọn vùng thường vẫn đúng như trước (đối chứng).
        near(calc(e, "=SLOPE(IF(TRUE,B1:B5,A1:A5),A1:A5)"), 0.6, "doi chung IF vung thuong")
        // OFFSET trên tràn: dịch trên lưới tràn rồi ghép cặp, bỏ cặp có chữ.
        near(calc(e, "=SLOPE(OFFSET(AC1#,1,0),A1:A5)"), 0.2857142857142857, "SLOPE OFFSET tran co chu dich 1 hang")
        near(calc(e, "=SLOPE(OFFSET(R1#,1,0),A1:A5)"), 1.0, "SLOPE OFFSET tran so dich 1 hang")
        near(calc(e, "=SLOPE(OFFSET(INDIRECT(\"AC1#\"),1,0),A1:A5)"), 0.2857142857142857, "SLOPE OFFSET INDIRECT tran co chu dich 1 hang")
        near(calc(e, "=INTERCEPT(OFFSET(AC1#,1,0),A1:A5)"), 3.5714285714285716, "INTERCEPT OFFSET tran co chu dich 1 hang")
        near(calc(e, "=SLOPE(OFFSET(IF(TRUE,AC1#,0),1,0),A1:A5)"), 0.2857142857142857, "SLOPE OFFSET tren nhanh IF chon tran")
        near(calc(e, "=SLOPE(OFFSET(CHOOSE(1,AC1#),1,0),A1:A5)"), 0.2857142857142857, "SLOPE OFFSET tren nhanh CHOOSE chon tran")
        // regressionData: TREND qua nhánh IF chọn tràn có chữ.
        checkNums(cse(e, "=TREND(IF(TRUE,INDIRECT(\"AC1#\"),0),A1:A5)", "H1:H4"), [2.55, 3.15, 4.35, 4.95],
                  "TREND IF INDIRECT co chu truc tiep")
        checkNums(cse(e, "=TREND(OFFSET(AC1#,1,0),A1:A5)", "H1:H3"),
                  [3.857142857142857, 4.428571428571429, 4.714285714285714],
                  "TREND OFFSET tran co chu dich 1 hang")
        // Lỗi: nhánh chọn là hằng mảng có chữ → vẫn #VALUE! (không phải tham chiếu).
        XCTAssertEqual(calc(e, "=SLOPE(IF(TRUE,{2;4;\"t\";4;5},0),A1:A5)"), .error("#VALUE!"), "IF nhanh hang mang co chu van VALUE")
        // Lệch cỡ qua nhánh/OFFSET → #N/A; điều kiện lỗi → lỗi lan ra;
        // CHOOSE chỉ số 0 → #VALUE!; OFFSET ra khỏi bảng → #REF!.
        XCTAssertEqual(calc(e, "=SLOPE(IF(TRUE,INDIRECT(\"M1#\"),0),A1:A5)"), .error("#N/A"), "IF INDIRECT lech co")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(AC1#,1,0),A1:A4)"), .error("#N/A"), "OFFSET tran lech co")
        XCTAssertEqual(calc(e, "=SLOPE(IF(1/0,INDIRECT(\"AC1#\"),0),A1:A5)"), .error("#DIV/0!"), "IF dieu kien loi lan ra")
        XCTAssertEqual(calc(e, "=SLOPE(CHOOSE(0,AC1#),A1:A5)"), .error("#VALUE!"), "CHOOSE chi so 0")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(AC1#,-1,0),A1:A5)"), .error("#REF!"), "OFFSET tran dich ra khoi bang")
        // Neo bị chặn tràn → #SPILL! lan qua nhánh IF.
        e.setFormula("=SEQUENCE(3,1,6,1)", sheet: "Data", at: "AH1")
        e.setValue(.number(99), sheet: "Data", at: "AH2")
        XCTAssertEqual(calc(e, "=SLOPE(IF(TRUE,INDIRECT(\"AH1#\"),0),A1:A5)"), .error("#SPILL!"),
                       "IF INDIRECT neo bi chan")
    }

    // MARK: M7 lát 202 — tên định nghĩa có công thức là nhánh IF/IFS/
    // SWITCH/CHOOSE trên tràn (qua OFFSET hoặc INDEX) làm đối số hồi quy,
    // và INDEX(...,0,...) trực tiếp trên tràn:
    // Excel 365: tên =OFFSET(IF(TRUE,AC1#,0),1,0) là vùng đã dịch của
    // lưới tràn, tên =INDEX(IF(TRUE,AC1#,0),0,1) là cả cột của lưới tràn,
    // INDEX(AC1#,0,1) là tham chiếu cả cột của tràn — nên SLOPE/... nhận
    // chúng như vùng thường: ô chữ/rỗng trong lưới bị bỏ cùng cặp (lát
    // 191/192) thay vì #VALUE!. Engine cũ: `spillRange` chỉ theo tràn
    // trực tiếp / INDIRECT / CHOOSE (lát 119), chưa theo nhánh IF/IFS/
    // SWITCH — nên OFFSET(IF(...)) qua tên (nameOffsetFormula →
    // offsetSpillEndpoint → spillRange(IF...)) trả nil; và
    // `isRegressionRefExpr` không nhận tên có công thức OFFSET/INDEX/
    // nhánh, cũng không nhận INDEX(...,0,...) trên tràn (index() trả
    // mảng, lát 91) — cả hai đều rơi đường mảng: chữ ép trực tiếp →
    // #VALUE!. Lát này dạy `spillRange` theo nhánh IF/IFS/SWITCH qua
    // `branchSpillAnchor` (lát 200), `isRegressionRefExpr` theo tên
    // (spillRange của tên / INDEX qua tên / nhánh qua tên) và INDEX
    // trực tiếp trên tràn (qua `rangeEndpoint`), `rangeEndpoint` theo
    // tên INDEX để `:` lập được vùng qua tên. Dữ liệu: trendSpillEngine
    // — A1:A5 = 1..5; AC1# = {2;4;"t";4;5}; AF1# = {1;2;"t";4;5};
    // R1# = 2..6. Tính tay: OFFSET(IF,1,0) = {4;"t";4;5;∅} ghép A1:A5
    // bỏ cặp ("t",3) và (∅,5) còn y={4,4,5}/x={1,3,4} → SLOPE 2/7,
    // INTERCEPT 25/7; INDEX(IF,0,1) = {2;4;"t";4;5} → SLOPE 0.6,
    // INTERCEPT 1.95; SUM(OffIF:OffIF) = 4+4+5 = 13;
    // SUM(IdxIF:IdxIF) = 2+4+4+5 = 15.
    // Giới hạn còn lại: nhánh IF mà nhánh được chọn là OFFSET trên tràn
    // (IF(TRUE,OFFSET(D1#,1,0),0)) — `branchSpillAnchor` chỉ trả neo
    // tràn, chưa gộp OFFSET trong nhánh; để lát sau.
    func testSlice202NamesBranchSpillRegressionAndIndexZero() throws {
        let e = trendSpillEngine()
        func near(_ got: CellValue, _ want: Double, _ msg: String) {
            if case .number(let d) = got {
                XCTAssertEqual(d, want, accuracy: 1e-9, msg)
            } else {
                XCTFail("mong số \(want), nhận \(got) — \(msg)")
            }
        }
        func checkNums(_ got: [CellValue], _ want: [Double], _ msg: String) {
            XCTAssertEqual(got.count, want.count, "số ô khác nhau: \(got) vs \(want) — \(msg)")
            for (g, w) in zip(got, want) {
                if case .number(let d) = g { XCTAssertEqual(d, w, accuracy: 1e-9, msg) }
                else { XCTFail("mong số \(w), nhận \(g) — \(msg)") }
            }
        }
        e.defineNameExpression("OffIF", expr: try FormulaParser.parse("OFFSET(IF(TRUE,AC1#,0),1,0)"))
        e.defineNameExpression("IdxIF", expr: try FormulaParser.parse("INDEX(IF(TRUE,AC1#,0),0,1)"))
        e.defineNameExpression("BrIF", expr: try FormulaParser.parse("IF(TRUE,AC1#,0)"))
        e.defineNameExpression("ChIF", expr: try FormulaParser.parse("CHOOSE(1,AC1#)"))
        e.defineNameExpression("IfsIF", expr: try FormulaParser.parse("IFS(TRUE,AC1#)"))
        e.defineNameExpression("SwIF", expr: try FormulaParser.parse("SWITCH(1,1,AC1#)"))
        e.defineNameExpression("IdxAF", expr: try FormulaParser.parse("INDEX(IF(TRUE,AF1#,0),0,1)"))
        e.defineNameExpression("OffNoSpill", expr: try FormulaParser.parse("OFFSET(IF(FALSE,AC1#,0),1,0)"))
        e.defineNameExpression("IdxBad", expr: try FormulaParser.parse("INDEX(IF(TRUE,AC1#,0),9,1)"))
        // Tên OFFSET(IF...) làm đối số hồi quy, cả hai phía qua TREND.
        near(calc(e, "=SLOPE(OffIF,A1:A5)"), 0.2857142857142857, "SLOPE ten OFFSET(IF tran co chu)")
        near(calc(e, "=INTERCEPT(OffIF,A1:A5)"), 3.5714285714285716, "INTERCEPT ten OFFSET(IF tran co chu)")
        checkNums(cse(e, "=TREND(OffIF,A1:A5)", "H1:H3"),
                  [3.857142857142857, 4.428571428571429, 4.714285714285714],
                  "TREND ten OFFSET(IF tran co chu)")
        // Tên INDEX(IF...,0,1) và tên là nhánh IF/CHOOSE/IFS/SWITCH.
        near(calc(e, "=SLOPE(IdxIF,A1:A5)"), 0.6, "SLOPE ten INDEX(IF tran co chu,0,1)")
        near(calc(e, "=INTERCEPT(IdxIF,A1:A5)"), 1.95, "INTERCEPT ten INDEX(IF tran co chu,0,1)")
        near(calc(e, "=SLOPE(BrIF,A1:A5)"), 0.6, "SLOPE ten la nhanh IF chon tran")
        near(calc(e, "=SLOPE(ChIF,A1:A5)"), 0.6, "SLOPE ten la CHOOSE chon tran")
        near(calc(e, "=SLOPE(IfsIF,A1:A5)"), 0.6, "SLOPE ten la IFS chon tran")
        near(calc(e, "=SLOPE(SwIF,A1:A5)"), 0.6, "SLOPE ten la SWITCH chon tran")
        near(calc(e, "=SLOPE(A1:A5,IdxAF)"), 1.0, "SLOPE chu o phia known_x qua ten INDEX(IF)")
        // INDEX(...,0,...) trực tiếp trên tràn (không qua tên).
        near(calc(e, "=SLOPE(INDEX(AC1#,0,1),A1:A5)"), 0.6, "SLOPE INDEX tran truc tiep 0,1")
        near(calc(e, "=SLOPE(INDEX(AC1#,0),A1:A5)"), 0.6, "SLOPE INDEX tran truc tiep 0")
        near(calc(e, "=SLOPE(INDEX(IF(TRUE,AC1#,0),0,1),A1:A5)"), 0.6, "SLOPE INDEX tren nhanh IF 0,1")
        near(calc(e, "=SLOPE(INDEX(R1#,0,1),A1:A5)"), 1.0, "SLOPE INDEX tran so 0,1")
        near(calc(e, "=RSQ(IdxIF,A1:A5)"), 0.7578947368421053, "RSQ ten INDEX(IF tran co chu)")
        // Đầu mút `:` qua tên OFFSET/INDEX trên nhánh IF.
        XCTAssertEqual(calc(e, "=SUM(OffIF:OffIF)"), .number(13), "SUM OffIF:OffIF")
        XCTAssertEqual(calc(e, "=SUM(IdxIF:IdxIF)"), .number(15), "SUM IdxIF:IdxIF")
        // Lỗi: nhánh chọn không phải tràn → #VALUE!; INDEX vượt → #REF!.
        XCTAssertEqual(calc(e, "=SLOPE(OffNoSpill,A1:A5)"), .error("#VALUE!"), "ten OFFSET nhanh khong tran")
        XCTAssertEqual(calc(e, "=SLOPE(IdxBad,A1:A5)"), .error("#REF!"), "ten INDEX vuot tran")
        // Neo bị chặn tràn → #SPILL! lan qua tên OFFSET(IF(INDIRECT...)).
        e.defineNameExpression("OffBlk", expr: try FormulaParser.parse("OFFSET(IF(TRUE,INDIRECT(\"AH1#\"),0),1,0)"))
        e.setFormula("=SEQUENCE(3,1,6,1)", sheet: "Data", at: "AH1")
        e.setValue(.number(99), sheet: "Data", at: "AH2")
        XCTAssertEqual(calc(e, "=SLOPE(OffBlk,A1:A5)"), .error("#SPILL!"),
                       "ten OFFSET(IF INDIRECT neo bi chan)")
    }
    // MARK: M7 lát 203 — OFFSET nằm TRONG nhánh được chọn của IF/IFS/
    // SWITCH/CHOOSE làm đối số hồi quy/vùng: Excel 365: IF(TRUE,
    // OFFSET(D1#,1,0),0) là vùng đã dịch của lưới tràn, nên SLOPE/...
    // nhận nó như vùng thường: ô chữ/rỗng trong lưới bị bỏ cùng cặp
    // (lát 191/192) thay vì #VALUE!. Engine cũ: `branchSpillAnchor`
    // (lát 200) đệ quy vào nhánh được chọn nhưng nhánh mặc định chỉ
    // theo `spillAnchor`/`indirectSpillAnchor`, không theo OFFSET trên
    // tràn — nên IF có nhánh OFFSET rơi đường mảng (chữ ép trực tiếp →
    // #VALUE!); `spillRange` theo nhánh (lát 202) cũng bỏ lỡ nên đầu
    // mút `:` qua nhánh OFFSET → #VALUE!; tên có công thức là IF với
    // nhánh OFFSET và biến LET/LAMBDA giữ cửa sổ cũng vậy. Lát này
    // dạy `spillRange`/`isRegressionRefExpr` theo cửa sổ OFFSET của
    // nhánh được chọn (qua `offsetSpillEndpoint`, lát 113/120) và giữ
    // cửa sổ đó cho biến LET/LAMBDA. Dữ liệu: trendSpillEngine —
    // A1:A5 = 1..5; AC1# = {2;4;"t";4;5}; AJ1# = {2;4;"t";4;5} với
    // AK1:AK5 = 10;20;"t";40;50 (ô thật kề tràn); AM5# = {2;4;6}.
    // Tính tay: OFFSET(AC1#,1,0) = {4;"t";4;5;∅} (giữ cao 5 hàng)
    // ghép A1:A5 bỏ cặp ("t",3) và (∅,5) còn (1,4),(3,4),(4,5) →
    // SLOPE 2/7, INTERCEPT 25/7, RSQ 4/7, TREND = 27/7;31/7;33/7
    // (3 giá trị vừa tại x = 1,3,4 như lát 202). OFFSET(AJ1#,0,1) =
    // {10;20;"t";40;50} ghép A1:A5 bỏ ("t",3) → SLOPE 10,
    // INTERCEPT 0. OFFSET(AC1#,0,0,2,2) = {2,6;4,∅} → SUM 12,
    // COUNT 3, SLOPE vs A1:A4 = 1, INTERCEPT 2. OFFSET(AM5#,-1,0) =
    // {∅;2;4} ghép A1:A3 bỏ (∅,1) → SLOPE 2, INTERCEPT -2.
    // Lát 204 đã xử lý giới hạn này: OFFSET ngoài bọc nhánh OFFSET
    // (OFFSET(IF(TRUE,OFFSET(AC1#,1,0),0),0,1)) nay gộp dịch ngoài
    // vào cửa sổ nhánh như OFFSET lồng nhau (lát 121).
    func testSlice203OffsetInSelectedBranch() throws {
        let e = trendSpillEngine()
        func near(_ got: CellValue, _ want: Double, _ msg: String) {
            if case .number(let d) = got {
                XCTAssertEqual(d, want, accuracy: 1e-9, msg)
            } else {
                XCTFail("mong số \(want), nhận \(got) — \(msg)")
            }
        }
        func checkNums(_ got: [CellValue], _ want: [Double], _ msg: String) {
            XCTAssertEqual(got.count, want.count, "số ô khác nhau: \(got) vs \(want) — \(msg)")
            for (g, w) in zip(got, want) {
                if case .number(let d) = g { XCTAssertEqual(d, w, accuracy: 1e-9, msg) }
                else { XCTFail("mong số \(w), nhận \(g) — \(msg)") }
            }
        }
        e.setFormula("={2;4;\"t\";4;5}", sheet: "Data", at: "AJ1")
        for (k, v) in ["AK1": 10.0, "AK2": 20.0, "AK4": 40.0, "AK5": 50.0] {
            e.setValue(.number(v), sheet: "Data", at: k)
        }
        e.setValue(.string("t"), sheet: "Data", at: "AK3")
        e.setFormula("={2;4;6}", sheet: "Data", at: "AM5")
        // Hồi quy trực tiếp qua IF/IFS/SWITCH/CHOOSE chọn nhánh OFFSET.
        near(calc(e, "=SLOPE(IF(TRUE,OFFSET(AC1#,1,0),0),A1:A5)"), 0.2857142857142857,
             "SLOPE IF TRUE nhanh OFFSET tran co chu")
        near(calc(e, "=INTERCEPT(IF(TRUE,OFFSET(AC1#,1,0),0),A1:A5)"), 3.5714285714285716,
             "INTERCEPT IF TRUE nhanh OFFSET tran co chu")
        checkNums(cse(e, "=TREND(IF(TRUE,OFFSET(AC1#,1,0),0),A1:A5)", "H1:H3"),
                  [3.857142857142857, 4.428571428571429, 4.714285714285714],
                  "TREND IF TRUE nhanh OFFSET tran co chu")
        near(calc(e, "=RSQ(IF(TRUE,OFFSET(AC1#,1,0),0),A1:A5)"), 0.5714285714285714,
             "RSQ IF TRUE nhanh OFFSET tran co chu")
        near(calc(e, "=SLOPE(IFS(TRUE,OFFSET(AC1#,1,0)),A1:A5)"), 0.2857142857142857,
             "SLOPE IFS nhanh OFFSET tran co chu")
        near(calc(e, "=SLOPE(SWITCH(1,1,OFFSET(AC1#,1,0)),A1:A5)"), 0.2857142857142857,
             "SLOPE SWITCH nhanh OFFSET tran co chu")
        near(calc(e, "=SLOPE(CHOOSE(2,0,OFFSET(AC1#,1,0)),A1:A5)"), 0.2857142857142857,
             "SLOPE CHOOSE nhanh OFFSET tran co chu")
        near(calc(e, "=SLOPE(IF(FALSE,0,OFFSET(AC1#,1,0)),A1:A5)"), 0.2857142857142857,
             "SLOPE IF FALSE nhanh OFFSET tran co chu")
        // INDEX(...,0,1) trên cửa sổ của nhánh OFFSET = cả cột cửa sổ.
        near(calc(e, "=SLOPE(INDEX(IF(TRUE,OFFSET(AC1#,1,0),0),0,1),A1:A5)"), 0.2857142857142857,
             "SLOPE INDEX 0,1 tren cua so nhanh OFFSET")
        // Cửa sổ OFFSET nằm ở phía known_x.
        near(calc(e, "=SLOPE(A1:A5,IF(TRUE,OFFSET(AC1#,1,0),0))"), 2.0,
             "SLOPE nhanh OFFSET o phia known_x")
        near(calc(e, "=INTERCEPT(A1:A5,IF(TRUE,OFFSET(AC1#,1,0),0))"), -6.0,
             "INTERCEPT nhanh OFFSET o phia known_x")
        // Dịch cột sang ô thật kề tràn, cửa sổ 2x2, dịch lùi.
        near(calc(e, "=SLOPE(IF(TRUE,OFFSET(AJ1#,0,1),0),A1:A5)"), 10.0,
             "SLOPE IF nhanh OFFSET dich cot sang o that")
        near(calc(e, "=INTERCEPT(IF(TRUE,OFFSET(AJ1#,0,1),0),A1:A5)"), 0.0,
             "INTERCEPT IF nhanh OFFSET dich cot sang o that")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OFFSET(AC1#,0,0,2,2),0))"), .number(12),
                       "SUM IF nhanh OFFSET cua so 2x2")
        XCTAssertEqual(calc(e, "=COUNT(IF(TRUE,OFFSET(AC1#,0,0,2,2),0))"), .number(3),
                       "COUNT IF nhanh OFFSET cua so 2x2")
        near(calc(e, "=SLOPE(IF(TRUE,OFFSET(AC1#,0,0,2,2),0),A1:A4)"), 1.0,
             "SLOPE IF nhanh OFFSET cua so 2x2")
        near(calc(e, "=INTERCEPT(IF(TRUE,OFFSET(AC1#,0,0,2,2),0),A1:A4)"), 2.0,
             "INTERCEPT IF nhanh OFFSET cua so 2x2")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OFFSET(AC1#,0,1),0))"), .number(6),
                       "SUM IF nhanh OFFSET dich cot (AD1=6)")
        XCTAssertEqual(calc(e, "=COUNT(IF(TRUE,OFFSET(AC1#,0,1),0))"), .number(1),
                       "COUNT IF nhanh OFFSET dich cot (AD1=6)")
        near(calc(e, "=SLOPE(IF(TRUE,OFFSET(AM5#,-1,0),0),A1:A3)"), 2.0,
             "SLOPE IF nhanh OFFSET lui hang")
        near(calc(e, "=INTERCEPT(IF(TRUE,OFFSET(AM5#,-1,0),0),A1:A3)"), -2.0,
             "INTERCEPT IF nhanh OFFSET lui hang")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OFFSET(AM5#,-1,0),0))"), .number(6),
                       "SUM IF nhanh OFFSET lui hang")
        // Đầu mút `:` qua nhánh OFFSET.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OFFSET(AC1#,1,0),0):IF(TRUE,OFFSET(AC1#,1,0),0))"),
                       .number(13), "SUM nhanh OFFSET : nhanh OFFSET")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OFFSET(AC1#,1,0),0):AC5)"), .number(13),
                       "SUM nhanh OFFSET : o tran")
        // Qua biến LET/LAMBDA giữ cửa sổ.
        near(calc(e, "=LET(x,IF(TRUE,OFFSET(AC1#,1,0),0),SLOPE(x,A1:A5))"), 0.2857142857142857,
             "SLOPE LET giu nhanh OFFSET")
        near(calc(e, "=LET(x,OFFSET(AC1#,1,0),SLOPE(x,A1:A5))"), 0.2857142857142857,
             "SLOPE LET giu OFFSET truc tiep")
        near(calc(e, "=LET(x,IF(FALSE,0,OFFSET(AC1#,1,0)),SLOPE(x,A1:A5))"), 0.2857142857142857,
             "SLOPE LET giu nhanh FALSE OFFSET")
        near(calc(e, "=LAMBDA(x,SLOPE(x,A1:A5))(IF(TRUE,OFFSET(AC1#,1,0),0))"), 0.2857142857142857,
             "SLOPE LAMBDA nhan nhanh OFFSET")
        // Đầu mút `:` và OFFSET tiếp trên biến giữ cửa sổ.
        // (Tên biến `mywin` — `x:x` sẽ bị phân tích thành cột X:X.)
        XCTAssertEqual(calc(e, "=LET(mywin,IF(TRUE,OFFSET(AC1#,1,0),0),SUM(mywin:mywin))"), .number(13),
                       "SUM LET giu nhanh OFFSET : bien")
        XCTAssertEqual(calc(e, "=LET(x,IF(TRUE,OFFSET(AC1#,0,0,2,2),0),SUM(OFFSET(x,0,1,1,1)))"), .number(6),
                       "SUM OFFSET tren bien giu cua so 2x2 dich cot 1 o (AD1=6)")
        // Qua tên định nghĩa có công thức là IF với nhánh OFFSET.
        e.defineNameExpression("OffBrIF", expr: try FormulaParser.parse("IF(TRUE,OFFSET(AC1#,1,0),0)"))
        e.defineNameExpression("IfsOffBr", expr: try FormulaParser.parse("IFS(TRUE,OFFSET(AC1#,1,0))"))
        e.defineNameExpression("OffBrAK", expr: try FormulaParser.parse("IF(TRUE,OFFSET(AJ1#,0,1),0)"))
        e.defineNameExpression("ChOffBr", expr: try FormulaParser.parse("CHOOSE(2,0,OFFSET(AC1#,1,0))"))
        near(calc(e, "=SLOPE(OffBrIF,A1:A5)"), 0.2857142857142857, "SLOPE ten IF nhanh OFFSET")
        XCTAssertEqual(calc(e, "=SUM(OffBrIF:OffBrIF)"), .number(13), "SUM ten IF nhanh OFFSET : ten")
        near(calc(e, "=SLOPE(IfsOffBr,A1:A5)"), 0.2857142857142857, "SLOPE ten IFS nhanh OFFSET")
        near(calc(e, "=SLOPE(OffBrAK,A1:A5)"), 10.0, "SLOPE ten IF nhanh OFFSET dich cot")
        near(calc(e, "=SLOPE(ChOffBr,A1:A5)"), 0.2857142857142857, "SLOPE ten CHOOSE nhanh OFFSET")
        // Lỗi giữ đúng hợp đồng.
        XCTAssertEqual(calc(e, "=SLOPE(IF(TRUE,OFFSET(D1#,1,0),0),A1:A5)"), .error("#VALUE!"),
                       "neo khong tran qua nhanh OFFSET (nhu OFFSET(D1#,0,0) truc tiep, lat 113)")
        e.setFormula("=SEQUENCE(3,1,6,1)", sheet: "Data", at: "AH1")
        e.setValue(.number(99), sheet: "Data", at: "AH2")
        XCTAssertEqual(calc(e, "=SLOPE(IF(TRUE,OFFSET(AH1#,1,0),0),A1:A3)"), .error("#SPILL!"),
                       "neo bi chan qua nhanh OFFSET")
        XCTAssertEqual(calc(e, "=SLOPE(IF(TRUE,OFFSET(AC1#,-1,0),0),A1:A4)"), .error("#REF!"),
                       "OFFSET vuot bien qua nhanh")
        XCTAssertEqual(calc(e, "=SLOPE(IF(1/0,OFFSET(AC1#,1,0),0),A1:A5)"), .error("#DIV/0!"),
                       "dieu kien loi lan qua nhanh OFFSET")
        XCTAssertEqual(calc(e, "=SLOPE(IF(\"x\",OFFSET(AC1#,1,0),0),A1:A5)"), .error("#VALUE!"),
                       "dieu kien khong logic qua nhanh OFFSET")
        XCTAssertEqual(calc(e, "=SLOPE(IFS(FALSE,OFFSET(AC1#,1,0)),A1:A5)"), .error("#N/A"),
                       "IFS khong nhanh nao khop qua nhanh OFFSET")
        XCTAssertEqual(calc(e, "=SLOPE(IF(TRUE,0,OFFSET(AC1#,1,0)),A1:A5)"), .error("#N/A"),
                       "nhanh duoc chon la vo huong 0")
    }
    // MARK: M7 lát 204 — OFFSET NGOÀI bọc nhánh IF/IFS/SWITCH/CHOOSE mà
    // nhánh được chọn là OFFSET trên tràn: Excel 365: OFFSET(IF(TRUE,
    // OFFSET(AC1#,1,0),0),-1,0) là vùng AC1:AC5 đã dịch ngược của cửa sổ
    // AC2:AC6, nên SLOPE/SUM/... nhận nó như vùng thường. Engine cũ:
    // `offset()` chỉ gộp OFFSET lồng nhau trực tiếp (lát 121) và OFFSET
    // trên nhánh tràn trực tiếp (lát 201); OFFSET ngoài bọc nhánh OFFSET
    // rơi đường mảng (nhánh trả `.array`) → #VALUE!. Lát này dạy
    // `offset()` gộp dịch ngoài vào cửa sổ đã dịch của nhánh được chọn
    // (qua `branchOffsetWindow`, lát 203) rồi dịch như OFFSET trên cửa
    // sổ LET (`offsetWindowValue`, lát 203). Dữ liệu: trendSpillEngine —
    // A1:A5 = 1..5; AC1# = {2;4;"t";4;5}; AJ1# = {2;4;"t";4;5} với
    // AK1:AK5 = 10;20;"t";40;50; AM5# = {2;4;6}; AD1 = 6.
    // Tính tay: OFFSET(AC1#,1,0) = AC2:AC6 {4;"t";4;5;∅}; dịch -1 hàng
    // → AC1:AC5 {2;4;"t";4;5} ghép A1:A5 bỏ ("t",3) còn (1,2),(2,4),
    // (4,4),(5,5) → SLOPE 0.6, INTERCEPT 1.95, TREND tại x = 1,2,4,5 →
    // 2.55;3.15;4.35;4.95, SUM 15, COUNT 4. OFFSET(AJ1#,0,1) = AK1:AK5
    // {10;20;"t";40;50} → SLOPE 10, INTERCEPT 0, SUM 120, COUNT 4.
    // Dịch cột +1 từ AC2:AC6 → AD2:AD6 toàn rỗng → SUM 0, COUNT 0.
    // Cửa sổ 2x2 OFFSET(AC1#,0,0,2,2) = {2,6;4,∅} dịch +1 hàng →
    // AC2:AD3 {4,∅;"t",∅} → SUM 4, COUNT 1; cao 2 rộng 1 từ AC2:AC6 →
    // AC2:AC3 {4;"t"} → SUM 4, COUNT 1.
    func testSlice204OuterOffsetAroundBranchOffset() throws {
        let e = trendSpillEngine()
        func near(_ got: CellValue, _ want: Double, _ msg: String) {
            if case .number(let d) = got {
                XCTAssertEqual(d, want, accuracy: 1e-9, msg)
            } else {
                XCTFail("mong số \(want), nhận \(got) — \(msg)")
            }
        }
        func checkNums(_ got: [CellValue], _ want: [Double], _ msg: String) {
            XCTAssertEqual(got.count, want.count, "số ô khác nhau: \(got) vs \(want) — \(msg)")
            for (g, w) in zip(got, want) {
                if case .number(let d) = g { XCTAssertEqual(d, w, accuracy: 1e-9, msg) }
                else { XCTFail("mong số \(w), nhận \(g) — \(msg)") }
            }
        }
        e.setFormula("={2;4;\"t\";4;5}", sheet: "Data", at: "AJ1")
        for (k, v) in ["AK1": 10.0, "AK2": 20.0, "AK4": 40.0, "AK5": 50.0] {
            e.setValue(.number(v), sheet: "Data", at: k)
        }
        e.setValue(.string("t"), sheet: "Data", at: "AK3")
        e.setFormula("={2;4;6}", sheet: "Data", at: "AM5")
        // Hồi quy + SUM/COUNT qua OFFSET ngoài bọc nhánh OFFSET.
        near(calc(e, "=SLOPE(OFFSET(IF(TRUE,OFFSET(AC1#,1,0),0),-1,0),A1:A5)"), 0.6,
             "SLOPE OFFSET ngoai boc IF nhanh OFFSET dich lui")
        near(calc(e, "=INTERCEPT(OFFSET(IF(TRUE,OFFSET(AC1#,1,0),0),-1,0),A1:A5)"), 1.95,
             "INTERCEPT OFFSET ngoai boc IF nhanh OFFSET dich lui")
        checkNums(cse(e, "=TREND(OFFSET(IF(TRUE,OFFSET(AC1#,1,0),0),-1,0),A1:A5)", "H1:H4"),
                  [2.55, 3.15, 4.35, 4.95],
                  "TREND OFFSET ngoai boc IF nhanh OFFSET dich lui")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IF(TRUE,OFFSET(AC1#,1,0),0),-1,0))"), .number(15),
                       "SUM OFFSET ngoai boc IF nhanh OFFSET dich lui")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(IF(TRUE,OFFSET(AC1#,1,0),0),-1,0))"), .number(4),
                       "COUNT OFFSET ngoai boc IF nhanh OFFSET dich lui")
        near(calc(e, "=SLOPE(OFFSET(IF(TRUE,OFFSET(AJ1#,0,1),0),0,0),A1:A5)"), 10.0,
             "SLOPE OFFSET ngoai boc IF nhanh OFFSET dich cot sang o that")
        near(calc(e, "=INTERCEPT(OFFSET(IF(TRUE,OFFSET(AJ1#,0,1),0),0,0),A1:A5)"), 0.0,
             "INTERCEPT OFFSET ngoai boc IF nhanh OFFSET dich cot sang o that")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IF(TRUE,OFFSET(AJ1#,0,1),0),0,0))"), .number(120),
                       "SUM OFFSET ngoai boc IF nhanh OFFSET dich cot")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(IF(TRUE,OFFSET(AJ1#,0,1),0),0,0))"), .number(4),
                       "COUNT OFFSET ngoai boc IF nhanh OFFSET dich cot")
        // Dịch ra vùng toàn rỗng; cửa sổ 2x2; cao/rộng tường minh.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IF(TRUE,OFFSET(AC1#,1,0),0),0,1))"), .number(0),
                       "SUM OFFSET ngoai boc nhanh OFFSET dich cot toan rong")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(IF(TRUE,OFFSET(AC1#,1,0),0),0,1))"), .number(0),
                       "COUNT OFFSET ngoai boc nhanh OFFSET dich cot toan rong")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IF(TRUE,OFFSET(AC1#,0,0,2,2),0),1,0))"), .number(4),
                       "SUM OFFSET ngoai boc cua so 2x2 dich hang")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(IF(TRUE,OFFSET(AC1#,0,0,2,2),0),1,0))"), .number(1),
                       "COUNT OFFSET ngoai boc cua so 2x2 dich hang")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IF(TRUE,OFFSET(AC1#,1,0),0),0,0,2,1))"), .number(4),
                       "SUM OFFSET ngoai boc nhanh OFFSET cao 2 rong 1")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(IF(TRUE,OFFSET(AC1#,1,0),0),0,0,2,1))"), .number(1),
                       "COUNT OFFSET ngoai boc nhanh OFFSET cao 2 rong 1")
        // IFS/SWITCH/CHOOSE, nhánh FALSE, nhánh IF lồng nhau.
        near(calc(e, "=SLOPE(OFFSET(IFS(TRUE,OFFSET(AC1#,1,0)),-1,0),A1:A5)"), 0.6,
             "SLOPE OFFSET ngoai boc IFS nhanh OFFSET")
        near(calc(e, "=SLOPE(OFFSET(SWITCH(1,1,OFFSET(AC1#,1,0)),-1,0),A1:A5)"), 0.6,
             "SLOPE OFFSET ngoai boc SWITCH nhanh OFFSET")
        near(calc(e, "=SLOPE(OFFSET(CHOOSE(2,0,OFFSET(AC1#,1,0)),-1,0),A1:A5)"), 0.6,
             "SLOPE OFFSET ngoai boc CHOOSE nhanh OFFSET")
        near(calc(e, "=SLOPE(OFFSET(IF(FALSE,0,OFFSET(AC1#,1,0)),-1,0),A1:A5)"), 0.6,
             "SLOPE OFFSET ngoai boc IF FALSE nhanh OFFSET")
        near(calc(e, "=SLOPE(OFFSET(IF(TRUE,IF(TRUE,OFFSET(AC1#,1,0),0),0),-1,0),A1:A5)"), 0.6,
             "SLOPE OFFSET ngoai boc IF long nhau nhanh OFFSET")
        // Đầu mút `:` qua OFFSET ngoài; LET giữ OFFSET ngoài; tên định nghĩa.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IF(TRUE,OFFSET(AC1#,1,0),0),-1,0):OFFSET(IF(TRUE,OFFSET(AC1#,1,0),0),-1,0))"),
                       .number(15), "SUM OFFSET ngoai boc nhanh OFFSET : OFFSET ngoai")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IF(TRUE,OFFSET(AC1#,1,0),0),-1,0):AC5)"),
                       .number(15), "SUM OFFSET ngoai boc nhanh OFFSET : o tran")
        near(calc(e, "=LET(x,OFFSET(IF(TRUE,OFFSET(AC1#,1,0),0),-1,0),SLOPE(x,A1:A5))"), 0.6,
             "SLOPE LET giu OFFSET ngoai boc nhanh OFFSET")
        checkNums(cse(e, "=OFFSET(IF(TRUE,OFFSET(AM5#,0,0),0),0,0)", "H1:H3"),
                  [2, 4, 6], "CSE OFFSET ngoai boc IF nhanh OFFSET tran so")
        e.defineNameExpression("OffBrOut", expr: try FormulaParser.parse("OFFSET(IF(TRUE,OFFSET(AC1#,1,0),0),-1,0)"))
        near(calc(e, "=SLOPE(OffBrOut,A1:A5)"), 0.6, "SLOPE ten OFFSET ngoai boc nhanh OFFSET")
        XCTAssertEqual(calc(e, "=SUM(OffBrOut:OffBrOut)"), .number(15), "SUM ten OFFSET ngoai : ten")
        // Lỗi giữ đúng hợp đồng.
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(IF(TRUE,OFFSET(AC1#,-1,0),0),0,0),A1:A4)"), .error("#REF!"),
                       "OFFSET trong vuot bien qua nhanh OFFSET ngoai")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(IF(TRUE,OFFSET(AC1#,1,0),0),-2,0),A1:A5)"), .error("#REF!"),
                       "OFFSET ngoai dich vuot bien qua nhanh OFFSET")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(IF(TRUE,OFFSET(D1#,1,0),0),0,0),A1:A5)"), .error("#VALUE!"),
                       "neo khong tran qua nhanh OFFSET ngoai")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(IF(TRUE,0,OFFSET(AC1#,1,0)),0,0),A1:A5)"), .error("#VALUE!"),
                       "nhanh duoc chon la vo huong 0 qua OFFSET ngoai")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(IF(1/0,OFFSET(AC1#,1,0),0),0,0),A1:A5)"), .error("#DIV/0!"),
                       "dieu kien loi lan qua OFFSET ngoai boc nhanh")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(IF(\"x\",OFFSET(AC1#,1,0),0),0,0),A1:A5)"), .error("#VALUE!"),
                       "dieu kien khong logic qua OFFSET ngoai boc nhanh")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(IFS(FALSE,OFFSET(AC1#,1,0)),0,0),A1:A5)"), .error("#N/A"),
                       "IFS khong nhanh nao khop qua OFFSET ngoai boc nhanh")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IF(TRUE,OFFSET(AC1#,1,0),0),0,0,0,1))"), .error("#VALUE!"),
                       "OFFSET ngoai cao 0 qua nhanh OFFSET")
        e.setFormula("=SEQUENCE(3,1,6,1)", sheet: "Data", at: "AH1")
        e.setValue(.number(99), sheet: "Data", at: "AH2")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(IF(TRUE,OFFSET(AH1#,1,0),0),0,0),A1:A3)"), .error("#SPILL!"),
                       "neo bi chan qua OFFSET ngoai boc nhanh")
    }
    // MARK: M7 lát 205 — OFFSET trên INDEX của tràn (trực tiếp, qua nhánh
    // IF/IFS/SWITCH/CHOOSE được chọn, qua tên, qua biến LET): Excel 365:
    // INDEX(tràn,0,1) là tham chiếu cả cột của lưới tràn (lát 202 khóa
    // làm đối số hồi quy) nên OFFSET nhận nó như mọi tham chiếu khác.
    // Engine cũ: `index()` trên tràn trả `.array` (lát 91) nên OFFSET
    // trực tiếp chỉ thấy mảng → #VALUE!; qua nhánh IF thì
    // `branchOffsetWindow` (lát 203/204) chỉ theo nhánh OFFSET, còn
    // nhánh INDEX → nil, đường thường cho #VALUE!. Lát này dạy
    // `offset()` dịch cửa sổ INDEX đã chọn (qua `branchIndexEndpoint` /
    // `rangeEndpoint`, lát 119/202) rồi đọc lưới như OFFSET trên cửa sổ
    // (`offsetWindowValue`, lát 203); `:` qua OFFSET(INDEX) theo
    // `offsetSpillEndpoint`; biến LET/LAMBDA giữ INDEX qua `spillWindow`.
    // Dữ liệu: trendSpillEngine — A1:A5 = 1..5; AC1# = {2;4;"t";4;5};
    // AJ1# = {2;4;"t";4;5} với AK1:AK5 = 10;20;"t";40;50; AM5# = {2;4;6};
    // T1# = SEQUENCE(2,2,1,1) = {1,2;3,4}; AD1 = 6.
    // Tính tay: INDEX(AC1#,0,1) = AC1:AC5 → SLOPE 0.6, INTERCEPT 1.95,
    // TREND 2.55;3.15;4.35;4.95, SUM 15, COUNT 4. Dịch +1 hàng →
    // AC2:AC6 {4;"t";4;5;∅} → SLOPE 2/7, INTERCEPT 25/7. Dịch +1 cột →
    // AD1:AD5 {6;∅;∅;∅;∅} → SUM 6, COUNT 1. Cửa sổ 2x2 → {2,6;4,∅} →
    // SUM 12, COUNT 3; cao 2 rộng 1 → {2;4} → SUM 6, COUNT 2.
    // INDEX(T1#,1,0) = T1:U1 {1,2} → SLOPE vs A1:A2 = 1, SUM 3; dịch
    // xuống → {3,4} SUM 7; dịch cột → {2;∅} SUM 2. INDEX(T1#,0,2) =
    // U1:U2 {2;4} → SLOPE vs A1:A2 = 2, SUM 6. INDEX(T1#,0,0) = cả
    // lưới → SUM 10, COUNT 4.
    func testSlice205OuterOffsetAroundBranchIndex() throws {
        let e = trendSpillEngine()
        func near(_ got: CellValue, _ want: Double, _ msg: String) {
            if case .number(let d) = got {
                XCTAssertEqual(d, want, accuracy: 1e-9, msg)
            } else {
                XCTFail("mong số \(want), nhận \(got) — \(msg)")
            }
        }
        func checkNums(_ got: [CellValue], _ want: [Double], _ msg: String) {
            XCTAssertEqual(got.count, want.count, "số ô khác nhau: \(got) vs \(want) — \(msg)")
            for (g, w) in zip(got, want) {
                if case .number(let d) = g { XCTAssertEqual(d, w, accuracy: 1e-9, msg) }
                else { XCTFail("mong số \(w), nhận \(g) — \(msg)") }
            }
        }
        e.setFormula("={2;4;\"t\";4;5}", sheet: "Data", at: "AJ1")
        for (k, v) in ["AK1": 10.0, "AK2": 20.0, "AK4": 40.0, "AK5": 50.0] {
            e.setValue(.number(v), sheet: "Data", at: k)
        }
        e.setValue(.string("t"), sheet: "Data", at: "AK3")
        e.setFormula("={2;4;6}", sheet: "Data", at: "AM5")
        // OFFSET trực tiếp trên INDEX(...,0,1) của tràn.
        near(calc(e, "=SLOPE(OFFSET(INDEX(AC1#,0,1),0,0),A1:A5)"), 0.6,
             "SLOPE OFFSET tren INDEX tran truc tiep 0,1")
        near(calc(e, "=INTERCEPT(OFFSET(INDEX(AC1#,0,1),0,0),A1:A5)"), 1.95,
             "INTERCEPT OFFSET tren INDEX tran truc tiep 0,1")
        checkNums(cse(e, "=TREND(OFFSET(INDEX(AC1#,0,1),0,0),A1:A5)", "H1:H4"),
                  [2.55, 3.15, 4.35, 4.95],
                  "TREND OFFSET tren INDEX tran truc tiep 0,1")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(AC1#,0,1),0,0))"), .number(15),
                       "SUM OFFSET tren INDEX tran truc tiep 0,1")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(INDEX(AC1#,0,1),0,0))"), .number(4),
                       "COUNT OFFSET tren INDEX tran truc tiep 0,1")
        near(calc(e, "=SLOPE(OFFSET(INDEX(AC1#,0,1),1,0),A1:A5)"), 0.2857142857142857,
             "SLOPE OFFSET tren INDEX tran dich hang")
        near(calc(e, "=INTERCEPT(OFFSET(INDEX(AC1#,0,1),1,0),A1:A5)"), 3.5714285714285716,
             "INTERCEPT OFFSET tren INDEX tran dich hang")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(AC1#,0,1),0,1))"), .number(6),
                       "SUM OFFSET tren INDEX tran dich cot (AD1=6)")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(INDEX(AC1#,0,1),0,1))"), .number(1),
                       "COUNT OFFSET tren INDEX tran dich cot (AD1=6)")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(AC1#,0,1),0,0,2,2))"), .number(12),
                       "SUM OFFSET tren INDEX tran cua so 2x2")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(INDEX(AC1#,0,1),0,0,2,2))"), .number(3),
                       "COUNT OFFSET tren INDEX tran cua so 2x2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(AC1#,0,1),0,0,2,1))"), .number(6),
                       "SUM OFFSET tren INDEX tran cao 2 rong 1")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(INDEX(AC1#,0,1),0,0,2,1))"), .number(2),
                       "COUNT OFFSET tren INDEX tran cao 2 rong 1")
        near(calc(e, "=SLOPE(OFFSET(INDEX(AC1#,0,0),0,0),A1:A5)"), 0.6,
             "SLOPE OFFSET tren INDEX tran ca hai 0")
        // INDEX chọn một ô / cả hàng / cả cột trên tràn 2x2.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(AC1#,2,1),0,0))"), .number(4),
                       "SUM OFFSET tren INDEX tran 1 o")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(INDEX(AC1#,2,1),0,0))"), .number(1),
                       "COUNT OFFSET tren INDEX tran 1 o")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(INDEX(AC1#,2,1),0,0),A1:A5)"), .error("#N/A"),
                       "SLOPE OFFSET tren INDEX tran 1 o lech co")
        XCTAssertEqual(cse(e, "=OFFSET(INDEX(AC1#,2,1),0,0)", "H1"), [.number(4)],
                       "CSE OFFSET tren INDEX tran 1 o")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(AC1#,2,1),0,1))"), .number(0),
                       "SUM OFFSET tren INDEX tran 1 o dich cot rong")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(INDEX(AC1#,2,1),0,1))"), .number(0),
                       "COUNT OFFSET tren INDEX tran 1 o dich cot rong")
        XCTAssertEqual(cse(e, "=OFFSET(INDEX(AC1#,2,1),1,0)", "H1"), [.string("t")],
                       "CSE OFFSET tren INDEX tran 1 o dich xuong o chu")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(INDEX(AC1#,2,1),1,0))"), .number(0),
                       "COUNT OFFSET tren INDEX tran 1 o dich xuong o chu")
        near(calc(e, "=SLOPE(OFFSET(INDEX(T1#,1,0),0,0),A1:A2)"), 1.0,
             "SLOPE OFFSET tren INDEX hang tran 2x2")
        near(calc(e, "=INTERCEPT(OFFSET(INDEX(T1#,1,0),0,0),A1:A2)"), 0.0,
             "INTERCEPT OFFSET tren INDEX hang tran 2x2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(T1#,1,0),0,0))"), .number(3),
                       "SUM OFFSET tren INDEX hang tran 2x2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(T1#,1,0),1,0))"), .number(7),
                       "SUM OFFSET tren INDEX hang tran dich xuong")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(T1#,1,0),0,1))"), .number(2),
                       "SUM OFFSET tren INDEX hang tran dich cot")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(INDEX(T1#,1,0),0,1))"), .number(1),
                       "COUNT OFFSET tren INDEX hang tran dich cot")
        near(calc(e, "=SLOPE(OFFSET(INDEX(T1#,0,2),0,0),A1:A2)"), 2.0,
             "SLOPE OFFSET tren INDEX cot tran 2x2")
        near(calc(e, "=INTERCEPT(OFFSET(INDEX(T1#,0,2),0,0),A1:A2)"), 0.0,
             "INTERCEPT OFFSET tren INDEX cot tran 2x2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(T1#,0,2),0,0))"), .number(6),
                       "SUM OFFSET tren INDEX cot tran 2x2")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(T1#,0,0),0,0))"), .number(10),
                       "SUM OFFSET tren INDEX ca luoi tran 2x2")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(INDEX(T1#,0,0),0,0))"), .number(4),
                       "COUNT OFFSET tren INDEX ca luoi tran 2x2")
        // INDEX lồng nhau; INDEX trên cửa sổ OFFSET.
        near(calc(e, "=SLOPE(OFFSET(INDEX(INDEX(AC1#,0,1),0,1),0,0),A1:A5)"), 0.6,
             "SLOPE OFFSET tren INDEX long nhau")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(INDEX(T1#,0,2),2,1),0,0))"), .number(4),
                       "SUM OFFSET tren INDEX long nhau 1 o")
        near(calc(e, "=SLOPE(OFFSET(INDEX(OFFSET(AC1#,1,0),0,1),0,0),A1:A5)"), 0.2857142857142857,
             "SLOPE OFFSET tren INDEX tren cua so OFFSET")
        near(calc(e, "=SLOPE(OFFSET(INDEX(OFFSET(AC1#,1,0),0,1),-1,0),A1:A5)"), 0.6,
             "SLOPE OFFSET tren INDEX tren cua so OFFSET dich lui")
        // OFFSET ngoài bọc nhánh IF/IFS/SWITCH/CHOOSE mà nhánh được chọn là INDEX.
        near(calc(e, "=SLOPE(OFFSET(IF(TRUE,INDEX(AC1#,0,1),0),0,0),A1:A5)"), 0.6,
             "SLOPE OFFSET ngoai boc IF nhanh INDEX")
        near(calc(e, "=INTERCEPT(OFFSET(IF(TRUE,INDEX(AC1#,0,1),0),0,0),A1:A5)"), 1.95,
             "INTERCEPT OFFSET ngoai boc IF nhanh INDEX")
        checkNums(cse(e, "=TREND(OFFSET(IF(TRUE,INDEX(AC1#,0,1),0),0,0),A1:A5)", "H1:H4"),
                  [2.55, 3.15, 4.35, 4.95],
                  "TREND OFFSET ngoai boc IF nhanh INDEX")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IF(TRUE,INDEX(AC1#,0,1),0),0,0))"), .number(15),
                       "SUM OFFSET ngoai boc IF nhanh INDEX")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(IF(TRUE,INDEX(AC1#,0,1),0),0,0))"), .number(4),
                       "COUNT OFFSET ngoai boc IF nhanh INDEX")
        near(calc(e, "=SLOPE(OFFSET(IFS(TRUE,INDEX(AC1#,0,1)),0,0),A1:A5)"), 0.6,
             "SLOPE OFFSET ngoai boc IFS nhanh INDEX")
        near(calc(e, "=SLOPE(OFFSET(SWITCH(1,1,INDEX(AC1#,0,1)),0,0),A1:A5)"), 0.6,
             "SLOPE OFFSET ngoai boc SWITCH nhanh INDEX")
        near(calc(e, "=SLOPE(OFFSET(CHOOSE(2,0,INDEX(AC1#,0,1)),0,0),A1:A5)"), 0.6,
             "SLOPE OFFSET ngoai boc CHOOSE nhanh INDEX")
        near(calc(e, "=SLOPE(OFFSET(IF(FALSE,0,INDEX(AC1#,0,1)),0,0),A1:A5)"), 0.6,
             "SLOPE OFFSET ngoai boc IF FALSE nhanh INDEX")
        near(calc(e, "=SLOPE(OFFSET(IF(TRUE,IF(TRUE,INDEX(AC1#,0,1),0),0),0,0),A1:A5)"), 0.6,
             "SLOPE OFFSET ngoai boc IF long nhau nhanh INDEX")
        near(calc(e, "=SLOPE(OFFSET(IF(TRUE,INDEX(AC1#,0,1),0),1,0),A1:A5)"), 0.2857142857142857,
             "SLOPE OFFSET ngoai boc IF nhanh INDEX dich hang")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IF(TRUE,INDEX(AC1#,0,1),0),0,1))"), .number(6),
                       "SUM OFFSET ngoai boc IF nhanh INDEX dich cot")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IF(TRUE,INDEX(T1#,1,0),0),1,0))"), .number(7),
                       "SUM OFFSET ngoai boc IF nhanh INDEX hang dich xuong")
        // Đầu mút `:` qua OFFSET(INDEX) và qua nhánh INDEX.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(AC1#,0,1),0,0):OFFSET(INDEX(AC1#,0,1),0,0))"),
                       .number(15), "SUM OFFSET tren INDEX : OFFSET tren INDEX")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(AC1#,0,1),0,0):AC5)"),
                       .number(15), "SUM OFFSET tren INDEX : o tran")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IF(TRUE,INDEX(AC1#,0,1),0),0,0):AC5)"),
                       .number(15), "SUM OFFSET ngoai boc IF nhanh INDEX : o tran")
        XCTAssertEqual(calc(e, "=SUM(INDEX(AC1#,0,1):INDEX(AC1#,0,1))"),
                       .number(15), "SUM INDEX tran : INDEX tran (doi chung)")
        // Qua tên định nghĩa có công thức là INDEX / nhánh chọn INDEX.
        e.defineNameExpression("IdxCol", expr: try FormulaParser.parse("INDEX(AC1#,0,1)"))
        e.defineNameExpression("BrIdx", expr: try FormulaParser.parse("IF(TRUE,INDEX(AC1#,0,1),0)"))
        near(calc(e, "=SLOPE(OFFSET(IdxCol,0,0),A1:A5)"), 0.6, "SLOPE OFFSET tren ten INDEX")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IdxCol,0,0))"), .number(15), "SUM OFFSET tren ten INDEX")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(IdxCol,0,0):AC5)"), .number(15),
                       "SUM OFFSET tren ten INDEX : o tran")
        near(calc(e, "=SLOPE(OFFSET(BrIdx,0,0),A1:A5)"), 0.6, "SLOPE OFFSET tren ten nhanh INDEX")
        XCTAssertEqual(calc(e, "=SUM(IdxCol:IdxCol)"), .number(15), "SUM ten INDEX : ten INDEX")
        // Qua biến LET/LAMBDA giữ cửa sổ INDEX.
        near(calc(e, "=LET(x,INDEX(AC1#,0,1),SLOPE(OFFSET(x,0,0),A1:A5))"), 0.6,
             "SLOPE OFFSET tren bien LET giu INDEX")
        near(calc(e, "=LET(x,INDEX(AC1#,0,1),SLOPE(x,A1:A5))"), 0.6,
             "SLOPE bien LET giu INDEX lam doi so hoi quy")
        XCTAssertEqual(calc(e, "=LET(idxw,INDEX(AC1#,0,1),SUM(idxw:idxw))"), .number(15),
                       "SUM bien LET giu INDEX : bien (ten x:x bi phan tich thanh cot X:X)")
        near(calc(e, "=LET(x,IF(TRUE,INDEX(AC1#,0,1),0),SLOPE(OFFSET(x,0,0),A1:A5))"), 0.6,
             "SLOPE OFFSET tren bien LET giu nhanh INDEX")
        near(calc(e, "=LAMBDA(x,SLOPE(OFFSET(x,0,0),A1:A5))(INDEX(AC1#,0,1))"), 0.6,
             "SLOPE OFFSET tren tham so LAMBDA giu INDEX")
        // Lỗi giữ đúng hợp đồng.
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(INDEX(AC1#,9,1),0,0),A1:A5)"), .error("#REF!"),
                       "INDEX vuot hang qua OFFSET tren INDEX")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(INDEX(AC1#,0,9),0,0),A1:A5)"), .error("#REF!"),
                       "INDEX vuot cot qua OFFSET tren INDEX")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(INDEX(AC1#,0,1),-1,0),A1:A5)"), .error("#REF!"),
                       "OFFSET tren INDEX dich vuot bien")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(AC1#,0,1),0,0,0,1))"), .error("#VALUE!"),
                       "OFFSET tren INDEX cao 0")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(INDEX(D1#,0,1),0,0),A1:A5)"), .error("#VALUE!"),
                       "neo khong tran qua OFFSET tren INDEX")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(INDEX({1;2;3},0,1),0,0),A1:A3)"), .error("#VALUE!"),
                       "INDEX tren mang truc tiep qua OFFSET")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(IF(TRUE,0,INDEX(AC1#,0,1)),0,0),A1:A5)"), .error("#VALUE!"),
                       "nhanh duoc chon la vo huong 0 qua OFFSET tren INDEX")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(IF(1/0,INDEX(AC1#,0,1),0),0,0),A1:A5)"), .error("#DIV/0!"),
                       "dieu kien loi lan qua OFFSET tren INDEX")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(IF(\"x\",INDEX(AC1#,0,1),0),0,0),A1:A5)"), .error("#VALUE!"),
                       "dieu kien khong logic qua OFFSET tren INDEX")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(IFS(FALSE,INDEX(AC1#,0,1)),0,0),A1:A5)"), .error("#N/A"),
                       "IFS khong nhanh nao khop qua OFFSET tren INDEX")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(IF(TRUE,INDEX(AC1#,9,1),0),0,0),A1:A5)"), .error("#REF!"),
                       "INDEX trong nhanh vuot luoi qua OFFSET ngoai")
        e.setFormula("=SEQUENCE(3,1,6,1)", sheet: "Data", at: "AH1")
        e.setValue(.number(99), sheet: "Data", at: "AH2")
        XCTAssertEqual(calc(e, "=SLOPE(OFFSET(IF(TRUE,INDEX(AH1#,0,1),0),0,0),A1:A3)"), .error("#SPILL!"),
                       "neo bi chan qua OFFSET ngoai boc nhanh INDEX")
    }

    // MARK: M7 lát 206 — OFFSET ngoài trên tên có công thức là
    // OFFSET(INDEX(...)) trên tràn + OFFSET lồng nhau trực tiếp trên
    // OFFSET(INDEX(...)). Excel 365: OFFSET nhận tham chiếu nên OFFSET
    // ngoài dịch tiếp cửa sổ đã dịch như mọi tham chiếu khác.
    // Engine cũ: `flattenNestedSpillOffset` (lát 121/123) không gộp
    // được vì neo trong là INDEX (`spillOffsetAnchorExpr` không theo
    // INDEX) nên OFFSET ngoài chỉ thấy mảng → #VALUE!; `:` qua
    // OFFSET(tên) đã chạy từ trước nhờ `offsetSpillEndpoint` +
    // `spillRange` theo tên (lát 120/123), giữ làm mốc hồi quy. Lát
    // này dạy `offset` dịch cửa sổ đã dịch qua `offsetCallWindow` /
    // `offsetWindowValue` (như OFFSET trên nhánh INDEX, lát 205):
    // tên OFFSET(INDEX), tên có định rõ sheet, tên nối chuỗi, và
    // OFFSET lồng trực tiếp; lỗi của OFFSET trong lan nguyên vẹn.
    // Dữ liệu: trendSpillEngine — AC1# = {2;4;"t";4;5}; AD1 = 6;
    // A1:A5 = 1..5; T1# = SEQUENCE(2,2,1,1) = {1,2;3,4}.
    // Tính tay: OffIdx = OFFSET(INDEX(AC1#,0,1),0,0) = AC1:AC5 →
    // SUM 15, COUNT 4; dịch +1 hàng → AC2:AC6 {4;"t";4;5;∅} → SUM 13,
    // COUNT 3; dịch +1 cột → AD1:AD5 {6;∅;∅;∅;∅} → SUM 6, COUNT 1;
    // cửa sổ 2x2 → {2,6;4,∅} → SUM 12, COUNT 3. SLOPE vs A1:A5 = 0.6,
    // INTERCEPT 1.95. OffIdx:AD5 = AC1:AD5 → SUM 21, COUNT 5.
    // OffRow = OFFSET(INDEX(T1#,1,0),0,0) = T1:U1 {1,2} → SUM 3;
    // dịch xuống → T2:U2 {3,4} → SUM 7.
    func testSlice206NameOffsetIndex() throws {
        let e = trendSpillEngine()
        func near(_ got: CellValue, _ want: Double, _ msg: String) {
            if case .number(let d) = got {
                XCTAssertEqual(d, want, accuracy: 1e-9, msg)
            } else {
                XCTFail("mong số \(want), nhận \(got) — \(msg)")
            }
        }
        e.defineNameExpression("OffIdx", expr: try FormulaParser.parse("OFFSET(INDEX(AC1#,0,1),0,0)"))
        e.defineNameExpression("OffRow", expr: try FormulaParser.parse("OFFSET(INDEX(T1#,1,0),0,0)"))
        e.defineNameExpression("OffBad", expr: try FormulaParser.parse("OFFSET(INDEX(AC1#,9,1),0,0)"))
        e.defineNameExpression("OffQ", localSheet: "Data", expr: try FormulaParser.parse("OFFSET(INDEX(AC1#,0,1),0,0)"))
        // Tên OFFSET(INDEX) dùng trực tiếp.
        XCTAssertEqual(calc(e, "=SUM(OffIdx)"), .number(15), "SUM ten OFFSET(INDEX) truc tiep")
        XCTAssertEqual(calc(e, "=COUNT(OffIdx)"), .number(4), "COUNT ten OFFSET(INDEX) truc tiep")
        // OFFSET ngoài trên tên OFFSET(INDEX).
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OffIdx,1,0))"), .number(13), "SUM OFFSET ten OFFSET(INDEX) dich hang")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(OffIdx,1,0))"), .number(3), "COUNT OFFSET ten OFFSET(INDEX) dich hang")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OffIdx,0,1))"), .number(6), "SUM OFFSET ten OFFSET(INDEX) dich cot")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(OffIdx,0,1))"), .number(1), "COUNT OFFSET ten OFFSET(INDEX) dich cot")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OffIdx,0,0,2,2))"), .number(12), "SUM OFFSET ten OFFSET(INDEX) cua so 2x2")
        near(calc(e, "=SLOPE(OFFSET(OffIdx,0,0),A1:A5)"), 0.6, "SLOPE OFFSET ten OFFSET(INDEX)")
        near(calc(e, "=INTERCEPT(OFFSET(OffIdx,0,0),A1:A5)"), 1.95, "INTERCEPT OFFSET ten OFFSET(INDEX)")
        XCTAssertEqual(cse(e, "=OFFSET(OffIdx,0,0)", "H1:H5"), [.number(2), .number(4), .string("t"), .number(4), .number(5)],
                       "CSE OFFSET ten OFFSET(INDEX)")
        // `:` qua tên OFFSET(INDEX).
        XCTAssertEqual(calc(e, "=SUM(OffIdx:AD5)"), .number(21), "SUM ten OFFSET(INDEX) dau mut trai cua :")
        XCTAssertEqual(calc(e, "=COUNT(OffIdx:AD5)"), .number(5), "COUNT ten OFFSET(INDEX) dau mut trai cua :")
        // OFFSET lồng nhau trực tiếp trên OFFSET(INDEX).
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(INDEX(AC1#,0,1),0,0),1,0))"), .number(13),
                       "SUM OFFSET long truc tiep tren OFFSET(INDEX) dich hang")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(INDEX(AC1#,0,1),0,0),0,1))"), .number(6),
                       "SUM OFFSET long truc tiep tren OFFSET(INDEX) dich cot")
        // Tên OFFSET(INDEX) trên tràn 2x2 (chọn hàng).
        XCTAssertEqual(calc(e, "=SUM(OffRow)"), .number(3), "SUM ten OFFSET(INDEX hang tran 2x2)")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OffRow,1,0))"), .number(7), "SUM OFFSET ten OFFSET(INDEX hang) dich xuong")
        XCTAssertEqual(calc(e, "=SUM(OffRow:U2)"), .number(10), "SUM ten OFFSET(INDEX hang) dau mut trai cua :")
        // Biến LET giữ tên OFFSET(INDEX).
        XCTAssertEqual(calc(e, "=LET(x,OffIdx,SUM(OFFSET(x,1,0)))"), .number(13), "LET giu ten OFFSET(INDEX) roi OFFSET dich hang")
        XCTAssertEqual(calc(e, "=LET(x,OffIdx,SUM(x))"), .number(15), "LET giu ten OFFSET(INDEX) SUM truc tiep")
        // Tên có định rõ sheet.
        XCTAssertEqual(calc(e, "=SUM(Data!OffQ)"), .number(15), "SUM ten dinh ro sheet OFFSET(INDEX)")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(Data!OffQ,1,0))"), .number(13), "SUM OFFSET ten dinh ro sheet OFFSET(INDEX) dich hang")
        // Lỗi của INDEX trong tên lan nguyên vẹn.
        XCTAssertEqual(calc(e, "=SUM(OffBad)"), .error("#REF!"), "SUM ten OFFSET(INDEX vuot luoi) #REF!")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OffIdx,-1,0))"), .error("#REF!"), "SUM OFFSET ten OFFSET(INDEX) dich ra khoi bang #REF!")
        // `:` mà đầu mút trái là OFFSET trên tên OFFSET(INDEX)
        // (hộp AC2:AD6: AC2:AC6 = 13, AD2:AD6 rỗng); mốc hồi quy cho
        // `:` qua OFFSET(INDEX) trực tiếp và OFFSET tràn trực tiếp.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OffIdx,1,0):AD6)"), .number(13), "SUM OFFSET ten OFFSET(INDEX) dau mut trai cua :")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(OffIdx,1,0):AD6)"), .number(3), "COUNT OFFSET ten OFFSET(INDEX) dau mut trai cua :")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(AC1#,0,1),1,0):AD6)"), .number(13), "SUM : OFFSET(INDEX) truc tiep dich hang")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(INDEX(AC1#,0,1),0,0):AD5)"), .number(21), "SUM : OFFSET(INDEX) truc tiep khong dich")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(AC1#,1,0):AD6)"), .number(13), "SUM : OFFSET tran truc tiep dich hang (doi chieu)")
        // Dịch ra rồi dịch về: cửa sổ gộp phải đọc lại đúng ô tràn gốc.
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(INDEX(AC1#,0,1),9,0),-9,0))"), .number(15),
                       "SUM OFFSET long OFFSET(INDEX) dich ra roi dich ve")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OFFSET(OffIdx,9,0),-9,0))"), .number(15),
                       "SUM OFFSET long ten OFFSET(INDEX) dich ra roi dich ve")
        // Tên nối chuỗi: OffA2 = OFFSET(OffIdx,1,0) = AC2:AC6.
        e.defineNameExpression("OffA2", expr: try FormulaParser.parse("OFFSET(OffIdx,1,0)"))
        XCTAssertEqual(calc(e, "=SUM(OffA2)"), .number(13), "SUM ten noi chuoi OFFSET(ten OFFSET(INDEX))")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(OffA2,1,0))"), .number(9), "SUM OFFSET ten noi chuoi dich hang")
        XCTAssertEqual(calc(e, "=COUNT(OFFSET(OffA2,1,0))"), .number(2), "COUNT OFFSET ten noi chuoi dich hang")
    }

    // MARK: M7 lát 207 — `:` qua IF-nhanh-INDEX trực tiếp: đầu mút `:`
    // là IF/IFS/SWITCH/CHOOSE mà nhánh được chọn là INDEX trên tràn
    // (trực tiếp, lồng IF, hay qua tên có công thức INDEX).
    // Excel 365: trong ngữ cảnh tham chiếu, IF trả nguyên tham chiếu của
    // nhánh được chọn nên `:` lập được vùng như INDEX trần.
    // Engine cũ: `ifScalarCond` (lát 117, "IF-nhanh") trải `.ref` của
    // INDEX thành `.array` nên `rangeEndpoint` ở đường `eval` cuối
    // không thấy tham chiếu → #VALUE!; `spillRange` cũng nil vì
    // `branchSpillAnchor` không theo INDEX, `branchOffsetWindow` chỉ
    // theo nhánh OFFSET. Lát này dạy `rangeEndpoint` theo đầu mút
    // INDEX qua nhánh được chọn bằng `branchIndexEndpoint` (lát 205).
    // Dữ liệu: trendSpillEngine — AC1# = {2;4;"t";4;5}; AD1 = 6;
    // A1:A5 = 1..5; B1:B5 = {2;4;5;4;5}; T1# = SEQUENCE(2,2,1,1).
    // Tính tay: IF(TRUE,INDEX(AC1#,0,1),0) = AC1:AC5 → hộp AC1:AD5
    // SUM 21, COUNT 5; INDEX(AC1#,2,1) = AC2 → hộp AC2:AD5 SUM 13,
    // COUNT 3; A1:IF(TRUE,INDEX(AC1#,2,1),0) = hộp A1:AC2 (hàng 1–2,
    // cột A–AC: hàng 1 = 51, hàng 2 = 58) SUM 109, COUNT 31;
    // INDEX(T1#,1,0) = T1:U1 {1,2} → hộp T1:V1 SUM 3;
    // IF(TRUE,INDEX(A1:A5,2),0) = A2 → hộp A2:B2 SUM 6, COUNT 2;
    // `:AD1#` vẫn lấy hộp bao cả đầu trái AC1:AC5 → AC1:AD5 SUM 21.
    func testSlice207ColonThroughFastIfIndex() throws {
        let e = trendSpillEngine()
        e.defineNameExpression("IdxCol", expr: try FormulaParser.parse("INDEX(AC1#,0,1)"))
        // Đầu mút trái là IF(TRUE, INDEX(tràn), 0).
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,INDEX(AC1#,0,1),0):AD5)"), .number(21),
                       "SUM : IF-nhanh INDEX tran dau mut trai")
        XCTAssertEqual(calc(e, "=COUNT(IF(TRUE,INDEX(AC1#,0,1),0):AD5)"), .number(5),
                       "COUNT : IF-nhanh INDEX tran dau mut trai")
        // Nhánh FALSE được chọn.
        XCTAssertEqual(calc(e, "=SUM(IF(FALSE,0,INDEX(AC1#,0,1)):AD5)"), .number(21),
                       "SUM : IF-nhanh INDEX tran nhanh FALSE")
        // IFS / SWITCH / CHOOSE chọn INDEX.
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,INDEX(AC1#,0,1)):AD5)"), .number(21),
                       "SUM : IFS chon INDEX tran dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1,INDEX(AC1#,0,1),0):AD5)"), .number(21),
                       "SUM : SWITCH chon INDEX tran dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,INDEX(AC1#,0,1),0):AD5)"), .number(21),
                       "SUM : CHOOSE chon INDEX tran dau mut trai")
        // IF lồng nhau.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,IF(TRUE,INDEX(AC1#,0,1),0),0):AD5)"), .number(21),
                       "SUM : IF long nhau chon INDEX tran")
        // Nhánh là tên có công thức INDEX trên tràn.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,IdxCol,0):AD5)"), .number(21),
                       "SUM : IF-nhanh ten INDEX tran dau mut trai")
        // INDEX chọn một ô / một hàng của tràn.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,INDEX(AC1#,2,1),0):AD5)"), .number(13),
                       "SUM : IF-nhanh INDEX chon mot o cua tran")
        XCTAssertEqual(calc(e, "=COUNT(IF(TRUE,INDEX(AC1#,2,1),0):AD5)"), .number(3),
                       "COUNT : IF-nhanh INDEX chon mot o cua tran")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,INDEX(T1#,1,0),0):V1)"), .number(3),
                       "SUM : IF-nhanh INDEX chon hang tran 2x2")
        // Đầu mút phải là IF-nhanh-INDEX (hộp A1:AC2: hàng 1 = 51,
        // hàng 2 = 58; 17 + 14 số — N2 rỗng vì N1# chỉ có 1 hàng).
        XCTAssertEqual(calc(e, "=SUM(A1:IF(TRUE,INDEX(AC1#,2,1),0))"), .number(109),
                       "SUM : IF-nhanh INDEX tran dau mut phai")
        XCTAssertEqual(calc(e, "=COUNT(A1:IF(TRUE,INDEX(AC1#,2,1),0))"), .number(31),
                       "COUNT : IF-nhanh INDEX tran dau mut phai")
        // Đối chiếu: cùng hộp qua đầu mút viết thẳng phải cho cùng số.
        XCTAssertEqual(calc(e, "=SUM(A1:AC2)"), .number(109), "SUM : doi chieu hop A1:AC2 viet thang")
        XCTAssertEqual(calc(e, "=COUNT(A1:AC2)"), .number(31), "COUNT : doi chieu hop A1:AC2 viet thang")
        // IF-nhanh-INDEX trên vùng thường (không tràn).
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,INDEX(A1:A5,2),0):B2)"), .number(6),
                       "SUM : IF-nhanh INDEX vung thuong dau mut trai")
        XCTAssertEqual(calc(e, "=COUNT(IF(TRUE,INDEX(A1:A5,2),0):B2)"), .number(2),
                       "COUNT : IF-nhanh INDEX vung thuong dau mut trai")
        // Đầu mút phải là tràn 1 ô (AD1# = {6}) — hộp bao vẫn lấy cả
        // đầu trái AC1:AC5 nên hộp là AC1:AD5 (SUM 21), không phải AC1:AD1.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,INDEX(AC1#,0,1),0):AD1#)"), .number(21),
                       "SUM : IF-nhanh INDEX tran den tran 1 o")
        // CSE: hộp AC1:AD5 trải đúng giá trị tràn.
        XCTAssertEqual(cse(e, "=IF(TRUE,INDEX(AC1#,0,1),0):AD5", "H1:I5"),
                       [.number(2), .number(6), .number(4), .empty, .string("t"), .empty,
                        .number(4), .empty, .number(5), .empty],
                       "CSE : IF-nhanh INDEX tran")
        // Lỗi lan nguyên vẹn: INDEX vượt lưới → #REF!; điều kiện lỗi →
        // #DIV/0!; IF 2 đối số FALSE → FALSE, không phải tham chiếu → #VALUE!.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,INDEX(AC1#,9,1),0):AD5)"), .error("#REF!"),
                       "SUM : IF-nhanh INDEX vuot luoi #REF!")
        XCTAssertEqual(calc(e, "=SUM(IF(1/0,INDEX(AC1#,0,1),0):AD5)"), .error("#DIV/0!"),
                       "SUM : IF-nhanh dieu kien loi #DIV/0!")
        XCTAssertEqual(calc(e, "=SUM(IF(FALSE,INDEX(AC1#,0,1)):AD5)"), .error("#VALUE!"),
                       "SUM : IF-nhanh khong nhanh FALSE #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,INDEX(AC1#,0,1),\"x\"):AD5)"), .number(21),
                       "SUM : IF-nhanh nhanh kia khong duoc cham")
    }

    // MARK: M7 lát 208 — `:` qua IF-nhanh-OFFSET trực tiếp: đầu mút `:`
    // là IF/IFS/SWITCH/CHOOSE mà nhánh được chọn là OFFSET trên vùng
    // thường (trực tiếp, lồng IF, hay qua tên có công thức OFFSET /
    // nhánh IF-OFFSET).
    // Excel 365: trong ngữ cảnh tham chiếu, IF trả nguyên tham chiếu của
    // nhánh được chọn nên `:` lập được vùng như OFFSET trần.
    // Engine cũ: `ifScalarCond` (lát 117, "IF-nhanh") trải `.ref` của
    // OFFSET thành `.array` nên `rangeEndpoint` ở đường `eval` cuối
    // không thấy tham chiếu → #VALUE!; `spillRange` cũng nil vì
    // `branchOffsetWindow` chỉ theo OFFSET trên tràn. Lát này dạy
    // `rangeEndpoint` theo đầu mút OFFSET của nhánh được chọn qua
    // `branchOffsetEndpoint` (mới): OFFSET trên vùng thường đi đường
    // `eval` thường (trả `.ref`), OFFSET trên tràn đã bắt ở `spillRange`
    // trên nên nhánh này chỉ chạy khi đường đó nil.
    // Dữ liệu: trendSpillEngine — AC1# = {2;4;"t";4;5}; AD1 = 6;
    // A1:A5 = 1..5; B1:B5 = {2;4;5;4;5}; C1:C5 = 1..5.
    // Tính tay: OFFSET(A1:A5,1,0) = A2:A6 → hộp A2:B6 SUM 32, COUNT 8;
    // OFFSET(A1:A5,1,0,1,1) = A2 → hộp A2:B2 SUM 6, COUNT 2;
    // OFFSET(A1:A5,0,1,3,1) = B1:B3 → hộp B1:C3 SUM 17, COUNT 6;
    // A1:OFFSET(A1:A5,1,0) = hộp A1:A6 SUM 15, COUNT 5;
    // A1:OFFSET(B1:B5,1,0,2,1) = hộp A1:B3 SUM 17, COUNT 6;
    // OFFSET(B2:B5,-1,0) = B1:B4 → hộp B1:C4 SUM 25, COUNT 8;
    // OFFSET(AC1#,1,0) = AC2:AC5 → hộp AC2:AD5 SUM 13, COUNT 3.
    func testSlice208ColonThroughFastIfOffset() throws {
        let e = trendSpillEngine()
        e.defineNameExpression("OffPlain", expr: try FormulaParser.parse("OFFSET(A1:A5,1,0)"))
        e.defineNameExpression("OffIf", expr: try FormulaParser.parse("IF(TRUE,OFFSET(A1:A5,1,0),0)"))
        // Đầu mút trái là IF(TRUE, OFFSET(vùng thường), 0).
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OFFSET(A1:A5,1,0),0):B2)"), .number(32),
                       "SUM : IF-nhanh OFFSET vung thuong dau mut trai")
        XCTAssertEqual(calc(e, "=COUNT(IF(TRUE,OFFSET(A1:A5,1,0),0):B2)"), .number(8),
                       "COUNT : IF-nhanh OFFSET vung thuong dau mut trai")
        // Nhánh FALSE được chọn.
        XCTAssertEqual(calc(e, "=SUM(IF(FALSE,0,OFFSET(A1:A5,1,0)):B2)"), .number(32),
                       "SUM : IF-nhanh OFFSET vung thuong nhanh FALSE")
        // IFS / SWITCH / CHOOSE chọn OFFSET.
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,OFFSET(A1:A5,1,0)):B2)"), .number(32),
                       "SUM : IFS chon OFFSET vung thuong dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1,OFFSET(A1:A5,1,0),0):B2)"), .number(32),
                       "SUM : SWITCH chon OFFSET vung thuong dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,OFFSET(A1:A5,1,0),0):B2)"), .number(32),
                       "SUM : CHOOSE chon OFFSET vung thuong dau mut trai")
        // IF lồng nhau.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,IF(TRUE,OFFSET(A1:A5,1,0),0),0):B2)"), .number(32),
                       "SUM : IF long nhau chon OFFSET vung thuong")
        // Nhánh là tên có công thức OFFSET trên vùng thường.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OffPlain,0):B2)"), .number(32),
                       "SUM : IF-nhanh ten OFFSET vung thuong dau mut trai")
        // Nhánh là tên có công thức là IF-nhanh-OFFSET.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OffIf,0):B2)"), .number(32),
                       "SUM : IF-nhanh ten IF-OFFSET dau mut trai")
        // Tên có công thức IF-nhanh-OFFSET làm đầu mút trần.
        XCTAssertEqual(calc(e, "=SUM(OffIf:B2)"), .number(32),
                       "SUM : ten IF-OFFSET lam dau mut trai")
        // OFFSET chọn một ô / cửa sổ hẹp của vùng thường.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OFFSET(A1:A5,1,0,1,1),0):B2)"), .number(6),
                       "SUM : IF-nhanh OFFSET chon mot o vung thuong")
        XCTAssertEqual(calc(e, "=COUNT(IF(TRUE,OFFSET(A1:A5,1,0,1,1),0):B2)"), .number(2),
                       "COUNT : IF-nhanh OFFSET chon mot o vung thuong")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OFFSET(A1:A5,0,1,3,1),0):C3)"), .number(17),
                       "SUM : IF-nhanh OFFSET cua so hep vung thuong")
        XCTAssertEqual(calc(e, "=COUNT(IF(TRUE,OFFSET(A1:A5,0,1,3,1),0):C3)"), .number(6),
                       "COUNT : IF-nhanh OFFSET cua so hep vung thuong")
        // Đầu mút phải là IF-nhanh-OFFSET.
        XCTAssertEqual(calc(e, "=SUM(A1:IF(TRUE,OFFSET(A1:A5,1,0),0))"), .number(15),
                       "SUM : IF-nhanh OFFSET vung thuong dau mut phai")
        XCTAssertEqual(calc(e, "=COUNT(A1:IF(TRUE,OFFSET(A1:A5,1,0),0))"), .number(5),
                       "COUNT : IF-nhanh OFFSET vung thuong dau mut phai")
        XCTAssertEqual(calc(e, "=SUM(A1:IF(TRUE,OFFSET(B1:B5,1,0,2,1),0))"), .number(17),
                       "SUM : IF-nhanh OFFSET hep dau mut phai")
        XCTAssertEqual(calc(e, "=COUNT(A1:IF(TRUE,OFFSET(B1:B5,1,0,2,1),0))"), .number(6),
                       "COUNT : IF-nhanh OFFSET hep dau mut phai")
        // OFFSET dịch ngược (âm) trên vùng thường.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OFFSET(B2:B5,-1,0),0):C2)"), .number(25),
                       "SUM : IF-nhanh OFFSET dich am vung thuong")
        XCTAssertEqual(calc(e, "=COUNT(IF(TRUE,OFFSET(B2:B5,-1,0),0):C2)"), .number(8),
                       "COUNT : IF-nhanh OFFSET dich am vung thuong")
        // CSE: hộp A2:B6 trải đúng giá trị vùng thường.
        XCTAssertEqual(cse(e, "=IF(TRUE,OFFSET(A1:A5,1,0),0):B2", "H1:I5"),
                       [.number(2), .number(4), .number(3), .number(5), .number(4), .number(4),
                        .number(5), .number(5), .empty, .empty],
                       "CSE : IF-nhanh OFFSET vung thuong")
        // Bảo vệ: OFFSET trên tràn qua nhánh IF vẫn đi đường spillRange
        // cũ (lát 203) — hộp AC2:AD5 SUM 13, COUNT 3.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OFFSET(AC1#,1,0),0):AD5)"), .number(13),
                       "SUM : IF-nhanh OFFSET tran bao ve duong cu")
        XCTAssertEqual(calc(e, "=COUNT(IF(TRUE,OFFSET(AC1#,1,0),0):AD5)"), .number(3),
                       "COUNT : IF-nhanh OFFSET tran bao ve duong cu")
        // Lỗi lan nguyên vẹn: OFFSET dịch ra khỏi bảng → #REF!; điều kiện
        // lỗi → #DIV/0!; cao 0 → #VALUE!; IF 2 đối số FALSE → FALSE, không
        // phải tham chiếu → #VALUE!; CHOOSE vượt chỉ số → #VALUE!.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OFFSET(A1:A5,0,-1),0):B2)"), .error("#REF!"),
                       "SUM : IF-nhanh OFFSET dich ra khoi bang #REF!")
        XCTAssertEqual(calc(e, "=SUM(IF(1/0,OFFSET(A1:A5,1,0),0):B2)"), .error("#DIV/0!"),
                       "SUM : IF-nhanh dieu kien loi #DIV/0!")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OFFSET(A1:A5,1,0,0,1),0):B2)"), .error("#VALUE!"),
                       "SUM : IF-nhanh OFFSET cao 0 #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(IF(FALSE,OFFSET(A1:A5,1,0)):B2)"), .error("#VALUE!"),
                       "SUM : IF-nhanh khong nhanh FALSE #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(3,OFFSET(A1:A5,1,0),0):B2)"), .error("#VALUE!"),
                       "SUM : CHOOSE vuot chi so #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OFFSET(A1:A5,1,0),1/0):B2)"), .number(32),
                       "SUM : IF-nhanh nhanh kia khong duoc cham")
    }

    // MARK: M7 lát 209 — `:` qua IF-nhanh-VÙNG-TRỰC-TIẾP: đầu mút `:`
    // là IF/IFS/SWITCH/CHOOSE mà nhánh được chọn là một vùng viết
    // thẳng (A2:A6), một ô (A2), hay một tên/biến giữ tham chiếu
    // (tên = vùng trần, tên = IF-nhánh-vùng, biến LET/LAMBDA giữ
    // OFFSET/vùng trên vùng thường).
    // Excel 365: trong ngữ cảnh tham chiếu, IF trả nguyên tham chiếu của
    // nhánh được chọn nên `:` lập được vùng như vùng viết thẳng.
    // Engine cũ: `ifScalarCond` (lát 117, "IF-nhanh") trải `.ref` của
    // nhánh thành `.array` nên `rangeEndpoint` ở đường `eval` cuối
    // không thấy tham chiếu → #VALUE!; `spillRange` cũng nil vì nhánh
    // không phải tràn, `branchIndexEndpoint`/`branchOffsetEndpoint`
    // cũng nil vì nhánh không phải INDEX/OFFSET. Lát này dạy
    // `rangeEndpoint` theo đầu mút vùng của nhánh được chọn qua
    // `branchRangeEndpoint` (mới): vùng/ô viết thẳng đi đường
    // `rangeEndpoint` (đường `eval` cuối trả `.ref`); tên giữ vùng theo
    // qua `context.definedNameExpr`; biến LET/LAMBDA giữ tham chiếu
    // theo qua `env` (giá trị đã tính là `.ref`).
    // Dữ liệu: trendSpillEngine — A1:A5 = 1..5; B1:B5 = {2;4;5;4;5};
    // C1:C5 = 1..5; AC1# = {2;4;"t";4;5}; AD1 = 6.
    // Tính tay: A2:A6 → hộp A2:B6 SUM 32, COUNT 8; A2 → hộp A2:B2
    // SUM 6, COUNT 2; A1:A2:A6 = hộp A1:A6 SUM 15, COUNT 5.
    func testSlice209ColonThroughFastIfRange() throws {
        let e = trendSpillEngine()
        e.defineNameExpression("Rng", expr: try FormulaParser.parse("A2:A6"))
        e.defineNameExpression("RngIf", expr: try FormulaParser.parse("IF(TRUE,A2:A6,0)"))
        e.defineNameExpression("RngLocal", localSheet: "Data", expr: try FormulaParser.parse("A2:A6"))
        // Đầu mút trái là IF(TRUE, vùng viết thẳng, 0).
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,A2:A6,0):B2)"), .number(32),
                       "SUM : IF-nhanh vung thang dau mut trai")
        XCTAssertEqual(calc(e, "=COUNT(IF(TRUE,A2:A6,0):B2)"), .number(8),
                       "COUNT : IF-nhanh vung thang dau mut trai")
        // Nhánh FALSE được chọn.
        XCTAssertEqual(calc(e, "=SUM(IF(FALSE,0,A2:A6):B2)"), .number(32),
                       "SUM : IF-nhanh vung thang nhanh FALSE")
        // IFS / SWITCH / CHOOSE chọn vùng thẳng.
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,A2:A6):B2)"), .number(32),
                       "SUM : IFS chon vung thang dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1,A2:A6,0):B2)"), .number(32),
                       "SUM : SWITCH chon vung thang dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,A2:A6,0):B2)"), .number(32),
                       "SUM : CHOOSE chon vung thang dau mut trai")
        // IF lồng nhau.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,IF(TRUE,A2:A6,0),0):B2)"), .number(32),
                       "SUM : IF long nhau chon vung thang")
        // Nhánh là tên có công thức là vùng trần / IF-nhánh-vùng.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,Rng,0):B2)"), .number(32),
                       "SUM : IF-nhanh ten vung tran dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,RngIf,0):B2)"), .number(32),
                       "SUM : IF-nhanh ten IF-vung dau mut trai")
        // Tên có công thức IF-nhánh-vùng / vùng trần làm đầu mút trần.
        XCTAssertEqual(calc(e, "=SUM(RngIf:B2)"), .number(32),
                       "SUM : ten IF-vung lam dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(Rng:B2)"), .number(32),
                       "SUM : ten vung tran lam dau mut trai")
        // Tên có định rõ sheet giữ vùng trần.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,Data!RngLocal,0):B2)"), .number(32),
                       "SUM : IF-nhanh ten sheet-vung dau mut trai")
        // Nhánh là một ô.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,A2,0):B2)"), .number(6),
                       "SUM : IF-nhanh mot o dau mut trai")
        XCTAssertEqual(calc(e, "=COUNT(IF(TRUE,A2,0):B2)"), .number(2),
                       "COUNT : IF-nhanh mot o dau mut trai")
        // Đầu mút phải là IF-nhanh-vùng / tên vùng.
        XCTAssertEqual(calc(e, "=SUM(A1:IF(TRUE,A2:A6,0))"), .number(15),
                       "SUM : IF-nhanh vung thang dau mut phai")
        XCTAssertEqual(calc(e, "=COUNT(A1:IF(TRUE,A2:A6,0))"), .number(5),
                       "COUNT : IF-nhanh vung thang dau mut phai")
        XCTAssertEqual(calc(e, "=SUM(A1:IF(TRUE,Rng,0))"), .number(15),
                       "SUM : IF-nhanh ten vung dau mut phai")
        // Biến LET giữ OFFSET / vùng trên vùng thường.
        XCTAssertEqual(calc(e, "=SUM(LET(v,OFFSET(A1:A5,1,0),IF(TRUE,v,0)):B2)"), .number(32),
                       "SUM : LET giu OFFSET qua IF-nhanh")
        XCTAssertEqual(calc(e, "=SUM(LET(v,A2:A6,IF(TRUE,v,0)):B2)"), .number(32),
                       "SUM : LET giu vung qua IF-nhanh")
        // Tham số LAMBDA giữ vùng.
        XCTAssertEqual(calc(e, "=SUM(LAMBDA(v,IF(TRUE,v,0):B2)(A2:A6))"), .number(32),
                       "SUM : LAMBDA giu vung qua IF-nhanh")
        // Bảo vệ: IFS/SWITCH/CHOOSE chọn OFFSET trên tràn vẫn đi đường
        // spillRange cũ (lát 203) — hộp AC2:AD5 SUM 13, COUNT 3.
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,OFFSET(AC1#,1,0)):AD5)"), .number(13),
                       "SUM : IFS chon OFFSET tran bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1,OFFSET(AC1#,1,0),0):AD5)"), .number(13),
                       "SUM : SWITCH chon OFFSET tran bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,OFFSET(AC1#,1,0),0):AD5)"), .number(13),
                       "SUM : CHOOSE chon OFFSET tran bao ve duong cu")
        // Hai đầu mút đều là IF-nhanh-OFFSET.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OFFSET(A1:A5,1,0),0):IF(TRUE,OFFSET(B1:B5,1,0),0))"), .number(32),
                       "SUM : hai dau mut IF-nhanh-OFFSET")
        // CSE: hộp A2:B6 trải đúng giá trị vùng thường.
        XCTAssertEqual(cse(e, "=IF(TRUE,A2:A6,0):B2", "H1:I5"),
                       [.number(2), .number(4), .number(3), .number(5), .number(4), .number(4),
                        .number(5), .number(5), .empty, .empty],
                       "CSE : IF-nhanh vung thang")
        // Lỗi lan nguyên vẹn: điều kiện lỗi → #DIV/0!; IF 2 đối số FALSE
        // → FALSE, không phải tham chiếu → #VALUE!; CHOOSE vượt chỉ số →
        // #VALUE!; nhánh được chọn là số → #VALUE!; nhánh kia không được
        // chạm (dù lỗi).
        XCTAssertEqual(calc(e, "=SUM(IF(1/0,A2:A6,0):B2)"), .error("#DIV/0!"),
                       "SUM : IF-nhanh dieu kien loi #DIV/0!")
        XCTAssertEqual(calc(e, "=SUM(IF(FALSE,A2:A6):B2)"), .error("#VALUE!"),
                       "SUM : IF-nhanh khong nhanh FALSE #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(3,A2:A6,0):B2)"), .error("#VALUE!"),
                       "SUM : CHOOSE vuot chi so #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,0,A2:A6):B2)"), .error("#VALUE!"),
                       "SUM : IF-nhanh nhanh duoc chon la so #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,A2:A6,1/0):B2)"), .number(32),
                       "SUM : IF-nhanh nhanh kia khong duoc cham")
    }

    // MARK: M7 lát 210 — `:` mà đầu mút là biến LET/LAMBDA giữ vùng tràn:
    // đầu mút `:` là LET mà biến giữ tràn (trực tiếp, qua IF/IFS/SWITCH/
    // CHOOSE chọn nhánh tràn, qua INDIRECT("AC1#"), hay cửa sổ OFFSET/
    // INDEX trên tràn), hoặc tham số LAMBDA giữ tràn dùng trong thân.
    // Excel 365: biến giữ tham chiếu tràn thì `:` lập được vùng như tràn
    // viết thẳng. Engine cũ: `letEndpoint` (lát 209) chỉ gán `sub.env`
    // mà KHÔNG ghi neo tràn song song như `letCall` (lát 114/200/203)
    // nên `spillRange` của biến trả nil, `eval` của biến trả `.array`
    // chứ không phải `.ref` → #VALUE!. Lát này dạy `letEndpoint` ghi
    // neo/cửa sổ của giá trị gán như `letCall` (spillAnchors,
    // spillWindows, spillAnchors3D...), và dạy `rangeEndpoint` theo
    // LAMBDA gọi trực tiếp làm đầu mút qua `lambdaEndpoint` (mới).
    // Dữ liệu: trendSpillEngine — A1:A5 = 1..5; B1:B5 = {2;4;5;4;5};
    // AC1# = {2;4;"t";4;5}; AD1# = {6} (1 ô); AE1# = =B1:B5.
    // Tính tay: hộp AC1:AD5 SUM 21 (2+4+4+5+6, bỏ "t"), COUNT 5;
    // hộp AC1:AD1 SUM 8, COUNT 2; hộp AC1:AC5 SUM 15, COUNT 4;
    // cửa sổ OFFSET(AC1#,1,0) = AC2:AC5, hộp AC2:AD5 SUM 13, COUNT 3;
    // hộp AE1:AD5 SUM 26, COUNT 6.
    func testSlice210ColonThroughLetLambdaHoldingSpill() throws {
        let e = trendSpillEngine()
        // Đầu mút trái là LET mà biến giữ tràn trực tiếp.
        XCTAssertEqual(calc(e, "=SUM(LET(v,AC1#,v):AD5)"), .number(21),
                       "SUM : LET giu tran dau mut trai")
        XCTAssertEqual(calc(e, "=COUNT(LET(v,AC1#,v):AD5)"), .number(5),
                       "COUNT : LET giu tran dau mut trai")
        // Thân LET là IF/IFS/SWITCH/CHOOSE chọn biến giữ tràn.
        XCTAssertEqual(calc(e, "=SUM(LET(v,AC1#,IF(TRUE,v,0)):AD5)"), .number(21),
                       "SUM : LET giu tran qua IF-nhanh")
        XCTAssertEqual(calc(e, "=SUM(LET(v,AC1#,IF(FALSE,0,v)):AD5)"), .number(21),
                       "SUM : LET giu tran qua IF-nhanh FALSE")
        XCTAssertEqual(calc(e, "=SUM(LET(v,AC1#,IFS(TRUE,v)):AD5)"), .number(21),
                       "SUM : LET giu tran qua IFS")
        XCTAssertEqual(calc(e, "=SUM(LET(v,AC1#,SWITCH(1,1,v,0)):AD5)"), .number(21),
                       "SUM : LET giu tran qua SWITCH")
        XCTAssertEqual(calc(e, "=SUM(LET(v,AC1#,CHOOSE(1,v,0)):AD5)"), .number(21),
                       "SUM : LET giu tran qua CHOOSE")
        XCTAssertEqual(calc(e, "=SUM(LET(v,AC1#,IF(TRUE,IF(TRUE,v,0),0)):AD5)"), .number(21),
                       "SUM : LET giu tran qua IF long nhau")
        // Đầu mút phải là LET giữ tràn.
        XCTAssertEqual(calc(e, "=SUM(AC1:LET(v,AD1#,v))"), .number(8),
                       "SUM : LET giu tran dau mut phai")
        XCTAssertEqual(calc(e, "=COUNT(AC1:LET(v,AD1#,v))"), .number(2),
                       "COUNT : LET giu tran dau mut phai")
        XCTAssertEqual(calc(e, "=SUM(AC1:LET(v,AC1#,v))"), .number(15),
                       "SUM : LET giu tran cung neo dau mut phai")
        // Hai đầu mút đều là LET giữ tràn — hộp bao của AC1:AC5 với AD1
        // là AC1:AD5 (như AC1#:AD1) nên SUM 21, COUNT 5.
        XCTAssertEqual(calc(e, "=SUM(LET(v,AC1#,v):LET(w,AD1#,w))"), .number(21),
                       "SUM : hai dau mut LET giu tran")
        XCTAssertEqual(calc(e, "=COUNT(LET(v,AC1#,v):LET(w,AD1#,w))"), .number(5),
                       "COUNT : hai dau mut LET giu tran")
        // LET giữ cửa sổ OFFSET / INDEX trên tràn.
        XCTAssertEqual(calc(e, "=SUM(LET(v,OFFSET(AC1#,1,0),v):AD5)"), .number(13),
                       "SUM : LET giu OFFSET tren tran")
        XCTAssertEqual(calc(e, "=COUNT(LET(v,OFFSET(AC1#,1,0),v):AD5)"), .number(3),
                       "COUNT : LET giu OFFSET tren tran")
        XCTAssertEqual(calc(e, "=SUM(LET(v,INDEX(AC1#,0,1),v):AD5)"), .number(21),
                       "SUM : LET giu INDEX cot tran")
        // Giá trị gán là nhánh IF chọn tràn / INDIRECT("AC1#").
        XCTAssertEqual(calc(e, "=SUM(LET(v,IF(TRUE,AC1#,0),v):AD5)"), .number(21),
                       "SUM : LET gan IF-nhanh tran")
        XCTAssertEqual(calc(e, "=SUM(LET(v,INDIRECT(\"AC1#\"),v):AD5)"), .number(21),
                       "SUM : LET gan INDIRECT tran")
        // Tràn trỏ vùng thường (=B1:B5) qua LET.
        XCTAssertEqual(calc(e, "=SUM(LET(v,AE1#,v):AD5)"), .number(26),
                       "SUM : LET giu tran tro vung")
        // Tham số LAMBDA giữ tràn dùng trong thân.
        XCTAssertEqual(calc(e, "=SUM(LAMBDA(v,v:AD5)(AC1#))"), .number(21),
                       "SUM : LAMBDA giu tran trong than")
        XCTAssertEqual(calc(e, "=SUM(LAMBDA(v,IF(TRUE,v,0):AD5)(AC1#))"), .number(21),
                       "SUM : LAMBDA giu tran qua IF-nhanh")
        // Lời gọi LAMBDA trả biến giữ tràn làm đầu mút phải.
        XCTAssertEqual(calc(e, "=SUM(AC1:LAMBDA(v,v)(AD1#))"), .number(8),
                       "SUM : LAMBDA tra tran dau mut phai")
        // CSE: hộp AC1:AD5 trải đúng giá trị tràn (kể cả ô chữ "t").
        XCTAssertEqual(cse(e, "=LET(v,AC1#,v):AD5", "H1:I5"),
                       [.number(2), .number(6), .number(4), .empty, .string("t"), .empty,
                        .number(4), .empty, .number(5), .empty],
                       "CSE : LET giu tran")
        // Lỗi lan nguyên vẹn: giá trị gán lỗi → #DIV/0!; điều kiện thân
        // lỗi → #DIV/0!; nhánh được chọn của thân lỗi → #DIV/0!; biến
        // giữ vô hướng → #VALUE!; LET sai số đối số → #VALUE!.
        XCTAssertEqual(calc(e, "=SUM(LET(v,1/0,v):AD5)"), .error("#DIV/0!"),
                       "SUM : LET giu tran gia tri gan loi #DIV/0!")
        XCTAssertEqual(calc(e, "=SUM(LET(v,AC1#,IF(1/0,v,0)):AD5)"), .error("#DIV/0!"),
                       "SUM : LET giu tran dieu kien than loi #DIV/0!")
        XCTAssertEqual(calc(e, "=SUM(LET(v,AC1#,IF(TRUE,1/0,0)):AD5)"), .error("#DIV/0!"),
                       "SUM : LET giu tran nhanh than loi #DIV/0!")
        XCTAssertEqual(calc(e, "=SUM(LET(v,5,v):AD5)"), .error("#VALUE!"),
                       "SUM : LET giu vo huong #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(LET(v,AC1#):AD5)"), .error("#VALUE!"),
                       "SUM : LET sai so doi so #VALUE!")
        // Bảo vệ: LET giữ vùng thường vẫn đi đường cũ (lát 209) —
        // hộp A2:B6 SUM 32; tràn trực tiếp / IF-nhánh-tràn trực tiếp
        // vẫn đi đường spillRange cũ (lát 119/202) — hộp AC1:AD5 SUM 21.
        XCTAssertEqual(calc(e, "=SUM(LET(v,A2:A6,v):B2)"), .number(32),
                       "SUM : LET giu vung thuong bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(AC1#:AD5)"), .number(21),
                       "SUM : tran truc tiep bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,AC1#,0):AD5)"), .number(21),
                       "SUM : IF-nhanh tran truc tiep bao ve duong cu")
    }

    // MARK: M7 lát 211 — `:` qua IF-nhanh-LET/LAMBDA giữ tham chiếu:
    // đầu mút `:` là IF/IFS/SWITCH/CHOOSE mà nhánh được chọn là LET mà
    // biến giữ tràn (trực tiếp, qua tên có công thức tràn, lồng LET,
    // hay thân là nhánh chọn biến), hoặc lời gọi LAMBDA trả tràn; và
    // đầu mút là LET mà giá trị gán là lời gọi LAMBDA trả tràn. Cùng
    // họ: nhánh chọn LET/LAMBDA giữ vùng thường (A2:A6) cũng lập được
    // vùng như vùng viết thẳng.
    // Excel 365: trong ngữ cảnh tham chiếu, IF trả nguyên tham chiếu của
    // nhánh được chọn nên `:` lập được vùng như tràn/vùng viết thẳng.
    // Engine cũ: `branchSpillAnchor` (lát 200) chỉ theo nhánh là tràn
    // trực tiếp / INDIRECT / tên giữ tràn (`spillAnchor` chỉ đọc
    // `spillAnchors`, không theo tên có công thức tràn qua `spillExpr`,
    // không theo LET hay lời gọi LAMBDA) nên `spillRange` của nhánh
    // LET/LAMBDA trả nil, `ifScalarCond` (lát 117, "IF-nhanh") trải
    // `.ref` thành `.array` → #VALUE!; `letEndpoint` (lát 210) gán
    // biến bằng lời gọi LAMBDA cũng ghi neo nil vì cùng hàm; CHOOSE đi
    // đường riêng `chooseSpillInner` (chỉ neo trực tiếp / tên /
    // INDIRECT / CHOOSE lồng nhau) nên CHOOSE chọn LET cũng #VALUE!;
    // `branchRangeEndpoint` (lát 209) cũng không theo LET/LAMBDA nên
    // nhánh chọn LET giữ vùng thường cũng #VALUE!. Lát này dạy
    // `branchSpillAnchor` theo LET (gán biến như `letEndpoint` rồi theo
    // neo của thân) và lời gọi LAMBDA (ràng buộc tham số như
    // `lambdaEndpoint` rồi theo neo của thân), theo tên có công thức
    // tràn qua `spillExpr`/`spillAnchorCell`, và dạy `spillRange`
    // (nhánh CHOOSE) thử neo của nhánh được chọn qua hàm này trước khi
    // rơi xuống cửa sổ OFFSET; dạy `branchRangeEndpoint` theo LET/
    // LAMBDA trả vùng thường theo cùng mẫu.
    // Dữ liệu: trendSpillEngine — A1:A5 = 1..5; B1:B5 = {2;4;5;4;5};
    // AC1# = {2;4;"t";4;5}; AD1# = {6} (1 ô); R1# = {2;3;4;5;6}.
    // Tính tay: hộp AC1:AD5 SUM 21 (2+4+4+5+6, bỏ "t"), COUNT 5;
    // hộp AC1:AD1 SUM 8, COUNT 2; hộp A2:B6 SUM 32, COUNT 8;
    // FILTER(R1#,R1#>3) = {4;5;6} → hộp AG1:AH3 SUM 15.
    // Giới hạn còn lại: nhánh chọn LET giữ CỬA SỔ OFFSET trên tràn
    // (vd. IF(TRUE,LET(v,OFFSET(AC1#,1,0),v),0):AD5 — Excel cho hộp
    // AC2:AD5 SUM 13) vẫn #VALUE! — cửa sổ không có neo đơn nên
    // `branchSpillAnchor` không theo được; để lát sau (đường
    // `branchOffsetWindow` qua LET).
    func testSlice211ColonThroughFastIfLetLambda() throws {
        let e = trendSpillEngine()
        // Đầu mút trái là IF(TRUE, LET giữ tràn, 0).
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,AC1#,v),0):AD5)"), .number(21),
                       "SUM : IF-nhanh LET giu tran dau mut trai")
        XCTAssertEqual(calc(e, "=COUNT(IF(TRUE,LET(v,AC1#,v),0):AD5)"), .number(5),
                       "COUNT : IF-nhanh LET giu tran dau mut trai")
        // Nhánh FALSE được chọn.
        XCTAssertEqual(calc(e, "=SUM(IF(FALSE,0,LET(v,AC1#,v)):AD5)"), .number(21),
                       "SUM : IF-nhanh LET giu tran nhanh FALSE")
        // IFS / SWITCH / CHOOSE chọn LET giữ tràn.
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,LET(v,AC1#,v)):AD5)"), .number(21),
                       "SUM : IFS chon LET giu tran dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1,LET(v,AC1#,v),0):AD5)"), .number(21),
                       "SUM : SWITCH chon LET giu tran dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,LET(v,AC1#,v),0):AD5)"), .number(21),
                       "SUM : CHOOSE chon LET giu tran dau mut trai")
        // Nhánh là lời gọi LAMBDA trả tràn.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LAMBDA(v,v)(AC1#),0):AD5)"), .number(21),
                       "SUM : IF-nhanh LAMBDA tra tran dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,LAMBDA(v,v)(AC1#)):AD5)"), .number(21),
                       "SUM : IFS chon LAMBDA tra tran dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,LAMBDA(v,v)(AC1#),0):AD5)"), .number(21),
                       "SUM : CHOOSE chon LAMBDA tra tran dau mut trai")
        // IF lồng nhau chọn LET giữ tràn.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,IF(TRUE,LET(v,AC1#,v),0),0):AD5)"), .number(21),
                       "SUM : IF long nhau chon LET giu tran")
        // Thân LET là IF-nhánh chọn biến giữ tràn.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,AC1#,IF(TRUE,v,0)),0):AD5)"), .number(21),
                       "SUM : LET than IF-nhanh qua IF-nhanh")
        // Thân LAMBDA là IF-nhánh chọn tham số giữ tràn.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LAMBDA(v,IF(TRUE,v,0))(AC1#),0):AD5)"), .number(21),
                       "SUM : LAMBDA than IF-nhanh qua IF-nhanh")
        // LET lồng nhau: giá trị gán là LET giữ tràn.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,LET(w,AC1#,w),v),0):AD5)"), .number(21),
                       "SUM : IF-nhanh LET long nhau giu tran")
        // LET gán bằng lời gọi LAMBDA trả tràn (trực tiếp / thân IF-nhánh).
        XCTAssertEqual(calc(e, "=SUM(LET(v,LAMBDA(w,w)(AC1#),v):AD5)"), .number(21),
                       "SUM : LET gan LAMBDA tra tran dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(LET(v,LAMBDA(w,w)(AC1#),IF(TRUE,v,0)):AD5)"), .number(21),
                       "SUM : LET gan LAMBDA tra tran than IF-nhanh")
        // LET gán bằng tên có công thức tràn (SpNm =AC1#).
        e.defineNameExpression("SpNm", expr: try FormulaParser.parse("AC1#"))
        XCTAssertEqual(calc(e, "=SUM(LET(v,SpNm,v):AD5)"), .number(21),
                       "SUM : LET gan ten tran dau mut trai")
        // Đầu mút phải là IF-nhanh-LET / CHOOSE-LET giữ tràn.
        XCTAssertEqual(calc(e, "=SUM(AC1:IF(TRUE,LET(v,AD1#,v),0))"), .number(8),
                       "SUM : IF-nhanh LET giu tran dau mut phai")
        XCTAssertEqual(calc(e, "=COUNT(AC1:IF(TRUE,LET(v,AD1#,v),0))"), .number(2),
                       "COUNT : IF-nhanh LET giu tran dau mut phai")
        XCTAssertEqual(calc(e, "=SUM(AC1:CHOOSE(1,LET(v,AD1#,v),0))"), .number(8),
                       "SUM : CHOOSE LET giu tran dau mut phai")
        XCTAssertEqual(calc(e, "=SUM(AC1:LET(v,LAMBDA(w,w)(AD1#),v))"), .number(8),
                       "SUM : LET gan LAMBDA tra tran dau mut phai")
        // Hai đầu mút đều là IF-nhanh-LET giữ tràn.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,AC1#,v),0):IF(TRUE,LET(w,AD1#,w),0))"), .number(21),
                       "SUM : hai dau mut IF-nhanh LET giu tran")
        XCTAssertEqual(calc(e, "=COUNT(IF(TRUE,LET(v,AC1#,v),0):IF(TRUE,LET(w,AD1#,w),0))"), .number(5),
                       "COUNT : hai dau mut IF-nhanh LET giu tran")
        // Nhánh chọn LET/LAMBDA giữ vùng thường.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,A2:A6,v),0):B2)"), .number(32),
                       "SUM : IF-nhanh LET giu vung thuong dau mut trai")
        XCTAssertEqual(calc(e, "=COUNT(IF(TRUE,LET(v,A2:A6,v),0):B2)"), .number(8),
                       "COUNT : IF-nhanh LET giu vung thuong dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LAMBDA(v,v)(A2:A6),0):B2)"), .number(32),
                       "SUM : IF-nhanh LAMBDA tra vung thuong dau mut trai")
        // CSE: hộp AC1:AD5 trải đúng giá trị tràn (kể cả ô chữ "t").
        XCTAssertEqual(cse(e, "=IF(TRUE,LET(v,AC1#,v),0):AD5", "H1:I5"),
                       [.number(2), .number(6), .number(4), .empty, .string("t"), .empty,
                        .number(4), .empty, .number(5), .empty],
                       "CSE : IF-nhanh LET giu tran")
        // Lỗi lan nguyên vẹn: giá trị gán LET lỗi → #DIV/0!; điều kiện
        // nhánh lỗi → #DIV/0!; biến giữ vô hướng → #VALUE!; đối số
        // LAMBDA lỗi → #DIV/0!; LAMBDA thừa đối số → #VALUE!; IF 2 đối
        // số FALSE → FALSE, không phải tham chiếu → #VALUE!; CHOOSE
        // vượt chỉ số → #VALUE!; LET gán LAMBDA lỗi → #DIV/0!; neo bị
        // chặn tràn → #SPILL!.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,1/0,v),0):AD5)"), .error("#DIV/0!"),
                       "SUM : IF-nhanh LET gan loi #DIV/0!")
        XCTAssertEqual(calc(e, "=SUM(IF(1/0,LET(v,AC1#,v),0):AD5)"), .error("#DIV/0!"),
                       "SUM : IF-nhanh dieu kien loi #DIV/0!")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,5,v),0):AD5)"), .error("#VALUE!"),
                       "SUM : IF-nhanh LET giu vo huong #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LAMBDA(v,v)(1/0),0):AD5)"), .error("#DIV/0!"),
                       "SUM : IF-nhanh LAMBDA doi so loi #DIV/0!")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LAMBDA(v,v)(AC1#,AD1#),0):AD5)"), .error("#VALUE!"),
                       "SUM : IF-nhanh LAMBDA thua doi so #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(IF(FALSE,LET(v,AC1#,v)):AD5)"), .error("#VALUE!"),
                       "SUM : IF-nhanh khong nhanh FALSE #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(3,LET(v,AC1#,v),0):AD5)"), .error("#VALUE!"),
                       "SUM : CHOOSE vuot chi so #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(LET(v,LAMBDA(w,w)(1/0),v):AD5)"), .error("#DIV/0!"),
                       "SUM : LET gan LAMBDA doi so loi #DIV/0!")
        e.setFormula("=SEQUENCE(3,1,6,1)", sheet: "Data", at: "AH1")
        e.setValue(.number(99), sheet: "Data", at: "AH2")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,AH1#,v),0):AD5)"), .error("#SPILL!"),
                       "SUM : IF-nhanh LET neo bi chan #SPILL!")
        // Bảo vệ: IFS/SWITCH/CHOOSE chọn tràn trực tiếp vẫn đi đường cũ
        // (lát 119/202) — hộp AC1:AD5 SUM 21; tràn trực tiếp / LET giữ
        // tràn trực tiếp / IF-nhánh-tràn trực tiếp vẫn đúng (lát 210);
        // hàm mảng động trần vẫn #VALUE! như Excel (không phải tham
        // chiếu); neo tràn mà công thức là FILTER vẫn đúng qua neo ô.
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,AC1#):AD5)"), .number(21),
                       "SUM : IFS chon tran truc tiep bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,AC1#):AD5)"), .number(21),
                       "SUM : CHOOSE chon tran truc tiep bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(AC1#:AD5)"), .number(21),
                       "SUM : tran truc tiep bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(LET(v,AC1#,v):AD5)"), .number(21),
                       "SUM : LET giu tran truc tiep bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,AC1#,0):AD5)"), .number(21),
                       "SUM : IF-nhanh tran truc tiep bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(SEQUENCE(2,2,1,1):B2)"), .error("#VALUE!"),
                       "SUM : ham mang dong tran #VALUE! nhu Excel")
        e.setFormula("=FILTER(R1#,R1#>3)", sheet: "Data", at: "AI1")
        XCTAssertEqual(calc(e, "=SUM(AI1#:AJ1)"), .number(15),
                       "SUM : neo tran FILTER bao ve duong cu")
    }

    // MARK: M7 lát 212 — `:` qua IF-nhanh-LET/LAMBDA giữ cửa sổ OFFSET trên tràn.
    // Lát 211 dạy `branchSpillAnchor`/`branchRangeEndpoint` theo qua LET/LAMBDA
    // giữ THAM CHIẾU (tràn trực tiếp / vùng thường) — nhưng cửa sổ OFFSET trên
    // tràn không có neo đơn nên `branchSpillAnchor` không theo được, còn
    // `branchOffsetWindow` (lát 203) chỉ biết nhánh là OFFSET viết thẳng rồi rơi
    // xuống `spillRange(nhánh)` — nhánh là LET/LAMBDA thì `spillRange` trả nil
    // nên `:` cho #VALUE!. Vd. `IF(TRUE,LET(v,OFFSET(AC1#,1,0),v),0):AD5`:
    // Excel cho hộp AC2:AD5 SUM 13, engine cũ #VALUE!. Lát này dạy
    // `branchOffsetWindow` theo qua LET (gán biến như `letEndpoint`/
    // `branchSpillAnchor`, thêm đường `branchOffsetWindow` cho giá trị gán là
    // LET/LAMBDA lồng nhau hay nhánh chọn LET/LAMBDA trả cửa sổ) và qua lời
    // gọi LAMBDA (ràng buộc tham số như `lambdaEndpoint`/`branchSpillAnchor`),
    // kể cả thân là IF-nhánh chọn biến hay OFFSET trên biến đã ràng buộc.
    // Dữ liệu: trendSpillEngine — AC1# = {2;4;"t";4;5}; AD1# = {6} 1 ô;
    // OFFSET(AC1#,1,0) = AC2:AC5 {4;"t";4;5} → hộp AC2:AD5 SUM 13 COUNT 3;
    // OFFSET(AD1#,1,0) = AD2 (rỗng); OFFSET(AD1#,0,0) = AD1 {6}.
    func testSlice212ColonThroughFastIfLetOffsetWindow() throws {
        let e = trendSpillEngine()
        // Đầu mút trái là IF(TRUE, LET giữ cửa sổ OFFSET trên tràn, 0).
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,OFFSET(AC1#,1,0),v),0):AD5)"), .number(13),
                       "SUM : IF-nhanh LET giu cua so OFFSET dau mut trai")
        XCTAssertEqual(calc(e, "=COUNT(IF(TRUE,LET(v,OFFSET(AC1#,1,0),v),0):AD5)"), .number(3),
                       "COUNT : IF-nhanh LET giu cua so OFFSET dau mut trai")
        // Nhánh FALSE được chọn.
        XCTAssertEqual(calc(e, "=SUM(IF(FALSE,0,LET(v,OFFSET(AC1#,1,0),v)):AD5)"), .number(13),
                       "SUM : IF-nhanh LET giu cua so OFFSET nhanh FALSE")
        // IFS / SWITCH / CHOOSE chọn LET giữ cửa sổ OFFSET trên tràn.
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,LET(v,OFFSET(AC1#,1,0),v)):AD5)"), .number(13),
                       "SUM : IFS chon LET giu cua so OFFSET dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(1,1,LET(v,OFFSET(AC1#,1,0),v),0):AD5)"), .number(13),
                       "SUM : SWITCH chon LET giu cua so OFFSET dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,LET(v,OFFSET(AC1#,1,0),v),0):AD5)"), .number(13),
                       "SUM : CHOOSE chon LET giu cua so OFFSET dau mut trai")
        // Nhánh là lời gọi LAMBDA trả cửa sổ OFFSET trên tràn.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LAMBDA(v,v)(OFFSET(AC1#,1,0)),0):AD5)"), .number(13),
                       "SUM : IF-nhanh LAMBDA tra cua so OFFSET dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,LAMBDA(v,v)(OFFSET(AC1#,1,0))):AD5)"), .number(13),
                       "SUM : IFS chon LAMBDA tra cua so OFFSET dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,LAMBDA(v,v)(OFFSET(AC1#,1,0)),0):AD5)"), .number(13),
                       "SUM : CHOOSE chon LAMBDA tra cua so OFFSET dau mut trai")
        // IF lồng nhau chọn LET giữ cửa sổ OFFSET trên tràn.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,IF(TRUE,LET(v,OFFSET(AC1#,1,0),v),0),0):AD5)"), .number(13),
                       "SUM : IF long nhau chon LET giu cua so OFFSET")
        // Thân LET là IF-nhánh chọn biến giữ cửa sổ OFFSET trên tràn.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,OFFSET(AC1#,1,0),IF(TRUE,v,0)),0):AD5)"), .number(13),
                       "SUM : LET than IF-nhanh qua IF-nhanh")
        // Thân LAMBDA là IF-nhánh chọn tham số giữ cửa sổ OFFSET trên tràn.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LAMBDA(v,IF(TRUE,v,0))(OFFSET(AC1#,1,0)),0):AD5)"), .number(13),
                       "SUM : LAMBDA than IF-nhanh qua IF-nhanh")
        // LET lồng nhau: giá trị gán là LET giữ cửa sổ OFFSET trên tràn.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,LET(w,OFFSET(AC1#,1,0),w),v),0):AD5)"), .number(13),
                       "SUM : IF-nhanh LET long nhau giu cua so OFFSET")
        // LET gán bằng lời gọi LAMBDA trả cửa sổ OFFSET trên tràn
        // (trực tiếp / thân IF-nhánh).
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,LAMBDA(w,w)(OFFSET(AC1#,1,0)),v),0):AD5)"), .number(13),
                       "SUM : IF-nhanh LET gan LAMBDA tra cua so OFFSET")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,LAMBDA(w,w)(OFFSET(AC1#,1,0)),IF(TRUE,v,0)),0):AD5)"), .number(13),
                       "SUM : IF-nhanh LET gan LAMBDA tra cua so OFFSET than IF-nhanh")
        // LET gán bằng tên có công thức OFFSET trên tràn (OffNm).
        e.defineNameExpression("OffNm", expr: try FormulaParser.parse("OFFSET(AC1#,1,0)"))
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,OffNm,v),0):AD5)"), .number(13),
                       "SUM : IF-nhanh LET gan ten OFFSET dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OffNm,0):AD5)"), .number(13),
                       "SUM : IF-nhanh ten OFFSET dau mut trai bao ve duong cu")
        // Thân LET/LAMBDA là OFFSET trên biến/tham số đã ràng buộc.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,AC1#,OFFSET(v,1,0)),0):AD5)"), .number(13),
                       "SUM : IF-nhanh LET than OFFSET tren bien giu tran")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LAMBDA(v,OFFSET(v,1,0))(AC1#),0):AD5)"), .number(13),
                       "SUM : IF-nhanh LAMBDA than OFFSET tren tham so giu tran")
        // Đầu mút phải là IF-nhanh-LET giữ cửa sổ OFFSET trên tràn.
        // OFFSET(AD1#,0,0) = AD1 {6}: hộp AC1:AD1 SUM 8 COUNT 2 (AC1 = 2
        // nhờ phủ lưới tràn của neo trong hộp, như lát 211).
        XCTAssertEqual(calc(e, "=SUM(AC1:IF(TRUE,LET(v,OFFSET(AD1#,0,0),v),0))"), .number(8),
                       "SUM : IF-nhanh LET giu cua so OFFSET dau mut phai")
        XCTAssertEqual(calc(e, "=COUNT(AC1:IF(TRUE,LET(v,OFFSET(AD1#,0,0),v),0))"), .number(2),
                       "COUNT : IF-nhanh LET giu cua so OFFSET dau mut phai")
        // OFFSET(AD1#,1,0) = AD2 rỗng: hộp AC1:AD2 SUM 12 COUNT 3.
        XCTAssertEqual(calc(e, "=SUM(AC1:IF(TRUE,LET(v,OFFSET(AD1#,1,0),v),0))"), .number(12),
                       "SUM : IF-nhanh LET giu cua so OFFSET dich xuong dau mut phai")
        XCTAssertEqual(calc(e, "=COUNT(AC1:IF(TRUE,LET(v,OFFSET(AD1#,1,0),v),0))"), .number(3),
                       "COUNT : IF-nhanh LET giu cua so OFFSET dich xuong dau mut phai")
        XCTAssertEqual(calc(e, "=SUM(AC1:CHOOSE(1,LET(v,OFFSET(AD1#,1,0),v),0))"), .number(12),
                       "SUM : CHOOSE LET giu cua so OFFSET dau mut phai")
        XCTAssertEqual(calc(e, "=SUM(AC1:IF(TRUE,LET(v,LAMBDA(w,w)(OFFSET(AD1#,1,0)),v),0))"), .number(12),
                       "SUM : IF-nhanh LET gan LAMBDA tra cua so OFFSET dau mut phai")
        // Hai đầu mút đều là IF-nhanh-LET giữ cửa sổ OFFSET trên tràn.
        // Trái AC2:AC5 + phải AD1: hộp AC1:AD5 SUM 21 COUNT 5 (AC1 = 2
        // nhờ phủ lưới tràn của neo trong hộp, như lát 211).
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,OFFSET(AC1#,1,0),v),0):IF(TRUE,LET(w,OFFSET(AD1#,0,0),w),0))"), .number(21),
                       "SUM : hai dau mut IF-nhanh LET giu cua so OFFSET")
        XCTAssertEqual(calc(e, "=COUNT(IF(TRUE,LET(v,OFFSET(AC1#,1,0),v),0):IF(TRUE,LET(w,OFFSET(AD1#,0,0),w),0))"), .number(5),
                       "COUNT : hai dau mut IF-nhanh LET giu cua so OFFSET")
        // Hai đầu mút cùng cửa sổ dịch xuống 1: hộp AC2:AD5 SUM 13 COUNT 3.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,OFFSET(AC1#,1,0),v),0):IF(TRUE,LET(w,OFFSET(AD1#,1,0),w),0))"), .number(13),
                       "SUM : hai dau mut IF-nhanh LET giu cua so OFFSET dich xuong")
        XCTAssertEqual(calc(e, "=COUNT(IF(TRUE,LET(v,OFFSET(AC1#,1,0),v),0):IF(TRUE,LET(w,OFFSET(AD1#,1,0),w),0))"), .number(3),
                       "COUNT : hai dau mut IF-nhanh LET giu cua so OFFSET dich xuong")
        // CSE: hộp AC2:AD5 trải đúng giá trị cửa sổ (kể cả ô chữ "t").
        XCTAssertEqual(cse(e, "=IF(TRUE,LET(v,OFFSET(AC1#,1,0),v),0):AD5", "H1:I4"),
                       [.number(4), .empty, .string("t"), .empty,
                        .number(4), .empty, .number(5), .empty],
                       "CSE : IF-nhanh LET giu cua so OFFSET")
        // Lỗi lan nguyên vẹn: OFFSET dịch ra khỏi bảng → #REF!; điều
        // kiện nhánh lỗi → #DIV/0!; cao 0 → #VALUE!; biến giữ vô hướng
        // → #VALUE!; LET sai số đối số → #VALUE!; OFFSET trong đối số
        // LAMBDA lỗi → #REF!; CHOOSE vượt chỉ số → #VALUE!; IFS không
        // nhánh nào khớp → #N/A; SWITCH về mặc định vô hướng → #VALUE!;
        // neo bị chặn tràn → #SPILL!; nhánh kia không được chạm (1/0 ở
        // nhánh không chọn không lan).
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,OFFSET(AC1#,-1,0),v),0):AD5)"), .error("#REF!"),
                       "SUM : IF-nhanh LET OFFSET vuot bien #REF!")
        XCTAssertEqual(calc(e, "=SUM(IF(1/0,LET(v,OFFSET(AC1#,1,0),v),0):AD5)"), .error("#DIV/0!"),
                       "SUM : IF-nhanh dieu kien loi #DIV/0!")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,OFFSET(AC1#,1,0,0),v),0):AD5)"), .error("#VALUE!"),
                       "SUM : IF-nhanh LET OFFSET cao 0 #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,5,v),0):AD5)"), .error("#VALUE!"),
                       "SUM : IF-nhanh LET giu vo huong #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,OFFSET(AC1#,1,0)),0):AD5)"), .error("#VALUE!"),
                       "SUM : IF-nhanh LET sai so doi so #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LAMBDA(v,v)(OFFSET(AC1#,-1,0)),0):AD5)"), .error("#REF!"),
                       "SUM : IF-nhanh LAMBDA OFFSET vuot bien #REF!")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,LAMBDA(w,w)(OFFSET(AC1#,-1,0)),v),0):AD5)"), .error("#REF!"),
                       "SUM : IF-nhanh LET gan LAMBDA OFFSET vuot bien #REF!")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(3,LET(v,OFFSET(AC1#,1,0),v),0):AD5)"), .error("#VALUE!"),
                       "SUM : CHOOSE vuot chi so #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(IFS(FALSE,LET(v,OFFSET(AC1#,1,0),v)):AD5)"), .error("#N/A"),
                       "SUM : IFS khong nhanh nao khop #N/A")
        XCTAssertEqual(calc(e, "=SUM(SWITCH(2,1,LET(v,OFFSET(AC1#,1,0),v),0):AD5)"), .error("#VALUE!"),
                       "SUM : SWITCH ve mac dinh vo huong #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,OFFSET(AC1#,1,0),v),1/0):AD5)"), .number(13),
                       "SUM : nhanh FALSE 1/0 khong duoc cham")
        XCTAssertEqual(calc(e, "=SUM(IF(FALSE,1/0,LET(v,OFFSET(AC1#,1,0),v)):AD5)"), .number(13),
                       "SUM : nhanh TRUE 1/0 khong duoc cham")
        e.setFormula("=SEQUENCE(3,1,6,1)", sheet: "Data", at: "AH1")
        e.setValue(.number(99), sheet: "Data", at: "AH2")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,OFFSET(AH1#,1,0),v),0):AD5)"), .error("#SPILL!"),
                       "SUM : IF-nhanh LET neo bi chan #SPILL!")
        // Bảo vệ: LET giữ vùng thường (lát 209), tràn trực tiếp /
        // IF-nhanh-tràn trực tiếp (lát 119/202), IF-nhanh-OFFSET trên
        // tràn trực tiếp (lát 203), LET giữ cửa sổ OFFSET trực tiếp
        // (không qua IF) vẫn đúng; hàm mảng động trần vẫn #VALUE!.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,A2:A6,v),0):B2)"), .number(32),
                       "SUM : IF-nhanh LET giu vung thuong bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(AC1#:AD5)"), .number(21),
                       "SUM : tran truc tiep bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,AC1#,0):AD5)"), .number(21),
                       "SUM : IF-nhanh tran truc tiep bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,OFFSET(AC1#,1,0),0):AD5)"), .number(13),
                       "SUM : IF-nhanh OFFSET truc tiep bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(LET(v,OFFSET(AC1#,1,0),v):AD5)"), .number(13),
                       "SUM : LET giu cua so OFFSET truc tiep bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(IFS(TRUE,AC1#):AD5)"), .number(21),
                       "SUM : IFS chon tran truc tiep bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(CHOOSE(1,AC1#):AD5)"), .number(21),
                       "SUM : CHOOSE chon tran truc tiep bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(SEQUENCE(2,2,1,1):B2)"), .error("#VALUE!"),
                       "SUM : ham mang dong tran #VALUE! nhu Excel")
    }

    // MARK: M7 lát 213 — `:` qua LET trực tiếp (không qua IF) mà biến gán
    // bằng lời gọi LAMBDA trả cửa sổ OFFSET trên tràn, hay bằng LET lồng
    // nhau giữ cửa sổ OFFSET trên tràn.
    // Lát 212 dạy `branchOffsetWindow` theo qua LET/LAMBDA NHƯNG chỉ khi
    // nhánh IF/IFS/SWITCH/CHOOSE chọn chúng — `letEndpoint` (đầu mút `:`
    // là LET trực tiếp) ghi cửa sổ của giá trị gán qua `spillWindow`,
    // mà `spillWindow` không theo LET/`.apply` nên biến không giữ cửa sổ
    // và `:` cho #VALUE!. Vd. `LET(v,LAMBDA(w,w)(OFFSET(AC1#,1,0)),v):AD5`:
    // Excel cho hộp AC2:AD5 SUM 13, engine cũ #VALUE!. Lát này dạy
    // `spillWindow` theo qua LET (gán biến như `letEndpoint` rồi theo
    // cửa sổ của thân trong bộ đánh giá con) và qua lời gọi LAMBDA
    // (ràng buộc tham số như `lambdaEndpoint` rồi theo cửa sổ của thân),
    // kể cả thân là LET lồng nhau / IF-nhánh chọn biến / OFFSET trên
    // biến-tham số đã ràng buộc (tràn hay cửa sổ).
    // Dữ liệu: trendSpillEngine — AC1# = {2;4;"t";4;5}; AD1# = {6} 1 ô;
    // OFFSET(AC1#,1,0) = AC2:AC5 {4;"t";4;5} → hộp AC2:AD5 SUM 13 COUNT 3;
    // OFFSET(AD1#,0,0) = AD1 {6}; OFFSET(AD1#,1,0) = AD2 (rỗng).
    func testSlice213ColonThroughDirectLetAssignedByLambdaOffsetWindow() throws {
        let e = trendSpillEngine()
        // Đầu mút trái là LET trực tiếp gán bằng lời gọi LAMBDA trả cửa
        // sổ OFFSET trên tràn (danh tính / thân IF-nhánh / thân OFFSET
        // trên tham số giữ tràn / thân OFFSET trên tham số giữ cửa sổ).
        XCTAssertEqual(calc(e, "=SUM(LET(v,LAMBDA(w,w)(OFFSET(AC1#,1,0)),v):AD5)"), .number(13),
                       "SUM : LET gan LAMBDA tra cua so OFFSET dau mut trai")
        XCTAssertEqual(calc(e, "=COUNT(LET(v,LAMBDA(w,w)(OFFSET(AC1#,1,0)),v):AD5)"), .number(3),
                       "COUNT : LET gan LAMBDA tra cua so OFFSET dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(LET(v,LAMBDA(w,IF(TRUE,w,0))(OFFSET(AC1#,1,0)),v):AD5)"), .number(13),
                       "SUM : LET gan LAMBDA than IF-nhanh tra cua so OFFSET")
        XCTAssertEqual(calc(e, "=SUM(LET(v,LAMBDA(w,OFFSET(w,1,0))(AC1#),v):AD5)"), .number(13),
                       "SUM : LET gan LAMBDA than OFFSET tren tham so giu tran")
        XCTAssertEqual(calc(e, "=SUM(LET(v,LAMBDA(w,OFFSET(w,1,0))(OFFSET(AC1#,1,0)),v):AD5)"), .number(9),
                       "SUM : LET gan LAMBDA than OFFSET tren tham so giu cua so")
        XCTAssertEqual(calc(e, "=COUNT(LET(v,LAMBDA(w,OFFSET(w,1,0))(OFFSET(AC1#,1,0)),v):AD5)"), .number(2),
                       "COUNT : LET gan LAMBDA than OFFSET tren tham so giu cua so")
        // Đầu mút trái là LET trực tiếp gán bằng LET lồng nhau giữ cửa
        // sổ OFFSET trên tràn (trực tiếp / qua lời gọi LAMBDA).
        XCTAssertEqual(calc(e, "=SUM(LET(v,LET(w,OFFSET(AC1#,1,0),w),v):AD5)"), .number(13),
                       "SUM : LET gan LET long nhau giu cua so OFFSET dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(LET(v,LET(w,LAMBDA(x,x)(OFFSET(AC1#,1,0)),w),v):AD5)"), .number(13),
                       "SUM : LET gan LET long nhau gan LAMBDA tra cua so OFFSET")
        // Thân LAMBDA là LET giữ cửa sổ OFFSET trên tràn.
        XCTAssertEqual(calc(e, "=SUM(LET(v,LAMBDA(w,LET(x,OFFSET(AC1#,1,0),x))(0),v):AD5)"), .number(13),
                       "SUM : LET gan LAMBDA than LET giu cua so OFFSET")
        // Đầu mút phải là LET trực tiếp gán bằng lời gọi LAMBDA.
        // OFFSET(AD1#,0,0) = AD1 {6}: hộp AC1:AD1 SUM 8 COUNT 2.
        XCTAssertEqual(calc(e, "=SUM(AC1:LET(v,LAMBDA(w,w)(OFFSET(AD1#,0,0)),v))"), .number(8),
                       "SUM : LET gan LAMBDA tra cua so OFFSET dau mut phai")
        XCTAssertEqual(calc(e, "=COUNT(AC1:LET(v,LAMBDA(w,w)(OFFSET(AD1#,0,0)),v))"), .number(2),
                       "COUNT : LET gan LAMBDA tra cua so OFFSET dau mut phai")
        // OFFSET(AD1#,1,0) = AD2 rỗng: hộp AC1:AD2 SUM 12 COUNT 3.
        XCTAssertEqual(calc(e, "=SUM(AC1:LET(v,LAMBDA(w,w)(OFFSET(AD1#,1,0)),v))"), .number(12),
                       "SUM : LET gan LAMBDA tra cua so OFFSET dich xuong dau mut phai")
        // Hai đầu mút đều là LET trực tiếp gán bằng lời gọi LAMBDA.
        // Trái AC2:AC5 + phải AD1: hộp AC1:AD5 SUM 21 COUNT 5.
        XCTAssertEqual(calc(e, "=SUM(LET(v,LAMBDA(w,w)(OFFSET(AC1#,1,0)),v):LET(w,LAMBDA(x,x)(OFFSET(AD1#,0,0)),w))"), .number(21),
                       "SUM : hai dau mut LET gan LAMBDA tra cua so OFFSET")
        XCTAssertEqual(calc(e, "=COUNT(LET(v,LAMBDA(w,w)(OFFSET(AC1#,1,0)),v):LET(w,LAMBDA(x,x)(OFFSET(AD1#,0,0)),w))"), .number(5),
                       "COUNT : hai dau mut LET gan LAMBDA tra cua so OFFSET")
        // CSE: hộp AC2:AD5 trải đúng giá trị cửa sổ (kể cả ô chữ "t").
        XCTAssertEqual(cse(e, "=LET(v,LAMBDA(w,w)(OFFSET(AC1#,1,0)),v):AD5", "H1:I4"),
                       [.number(4), .empty, .string("t"), .empty,
                        .number(4), .empty, .number(5), .empty],
                       "CSE : LET gan LAMBDA tra cua so OFFSET")
        // Lỗi lan nguyên vẹn: OFFSET dịch ra khỏi bảng → #REF!; cao 0
        // → #VALUE!; LAMBDA trả vô hướng → #VALUE!; LET lồng nhau
        // OFFSET vượt biên → #REF!; LET sai số đối số → #VALUE!;
        // neo bị chặn tràn → #SPILL!; nhánh không chọn (1/0) không lan.
        XCTAssertEqual(calc(e, "=SUM(LET(v,LAMBDA(w,w)(OFFSET(AC1#,-1,0)),v):AD5)"), .error("#REF!"),
                       "SUM : LET gan LAMBDA OFFSET vuot bien #REF!")
        XCTAssertEqual(calc(e, "=SUM(LET(v,LAMBDA(w,w)(OFFSET(AC1#,1,0,0)),v):AD5)"), .error("#VALUE!"),
                       "SUM : LET gan LAMBDA OFFSET cao 0 #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(LET(v,LAMBDA(w,w)(5),v):AD5)"), .error("#VALUE!"),
                       "SUM : LET gan LAMBDA tra vo huong #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(LET(v,LET(w,OFFSET(AC1#,-1,0),w),v):AD5)"), .error("#REF!"),
                       "SUM : LET gan LET long nhau OFFSET vuot bien #REF!")
        XCTAssertEqual(calc(e, "=SUM(LET(v,LAMBDA(w,w)(OFFSET(AC1#,1,0))):AD5)"), .error("#VALUE!"),
                       "SUM : LET sai so doi so #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(LET(v,LAMBDA(w,w)(OFFSET(AC1#,1,0)),IF(TRUE,v,1/0)):AD5)"), .number(13),
                       "SUM : LET than IF-nhanh nhanh kia 1/0 khong duoc cham")
        e.setFormula("=SEQUENCE(3,1,6,1)", sheet: "Data", at: "AH1")
        e.setValue(.number(99), sheet: "Data", at: "AH2")
        XCTAssertEqual(calc(e, "=SUM(LET(v,LAMBDA(w,w)(OFFSET(AH1#,1,0)),v):AD5)"), .error("#SPILL!"),
                       "SUM : LET gan LAMBDA neo bi chan #SPILL!")
        // Bảo vệ: LET trực tiếp giữ cửa sổ OFFSET (lát 209/210), LET
        // giữ tràn trực tiếp, lời gọi LAMBDA trực tiếp trả cửa sổ
        // (lát 210), LET gán bằng LAMBDA trả tràn trực tiếp, đường
        // IF-nhanh lát 212, hàm mảng động trần vẫn #VALUE!.
        XCTAssertEqual(calc(e, "=SUM(LET(v,OFFSET(AC1#,1,0),v):AD5)"), .number(13),
                       "SUM : LET giu cua so OFFSET truc tiep bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(LET(v,AC1#,v):AD5)"), .number(21),
                       "SUM : LET giu tran truc tiep bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(LAMBDA(v,v)(OFFSET(AC1#,1,0)):AD5)"), .number(13),
                       "SUM : LAMBDA tra cua so OFFSET truc tiep bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(LET(v,LAMBDA(w,w)(AC1#),v):AD5)"), .number(21),
                       "SUM : LET gan LAMBDA tra tran truc tiep bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,LET(v,LAMBDA(w,w)(OFFSET(AC1#,1,0)),v),0):AD5)"), .number(13),
                       "SUM : IF-nhanh LET gan LAMBDA tra cua so OFFSET bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(SEQUENCE(2,2,1,1):B2)"), .error("#VALUE!"),
                       "SUM : ham mang dong tran #VALUE! nhu Excel")
    }

    // MARK: M7 lát 214 — `:` qua tên định nghĩa có công thức LET/LAMBDA
    // trả cửa sổ OFFSET trên tràn.
    // Lát 213 dạy `spillWindow` theo qua LET/`.apply` trực tiếp, nhưng
    // tên định nghĩa có công thức là LET hay lời gọi LAMBDA thì
    // `spillWindow` (nhánh `.name`/`.qualifiedName`) không theo: nó chỉ
    // theo tên OFFSET (`nameOffsetFormula`) và tên IF/IFS/SWITCH/CHOOSE/
    // INDEX (`nameSpillCallFormula`), nên `WinLet:AD5` cho #VALUE! dù
    // Excel lập được hộp AC2:AD5 SUM 13. Lát này dạy `spillWindow` theo
    // qua tên LET / tên gọi LAMBDA, và `rangeEndpoint` theo đầu mút tên
    // qua `letEndpoint`/`lambdaEndpoint` (như tên IF đã theo qua
    // `branchOffsetEndpoint`/`branchRangeEndpoint` ở lát 208/209).
    // Dữ liệu: trendSpillEngine — AC1# = {2;4;"t";4;5}; AD1# = {6} 1 ô;
    // OFFSET(AC1#,1,0) = AC2:AC5 {4;"t";4;5} → hộp AC2:AD5 SUM 13 COUNT 3.
    func testSlice214ColonThroughDefinedNameLetLambdaOffsetWindow() throws {
        let e = trendSpillEngine()
        e.defineNameExpression("WinLet", expr: try FormulaParser.parse("LET(v,AC1#,OFFSET(v,1,0))"))
        e.defineNameExpression("WinLam", expr: try FormulaParser.parse("LAMBDA(w,w)(OFFSET(AC1#,1,0))"))
        e.defineNameExpression("WinLetLam", expr: try FormulaParser.parse("LET(v,LAMBDA(w,w)(OFFSET(AC1#,1,0)),v)"))
        e.defineNameExpression("WinNest", expr: try FormulaParser.parse("LET(v,LET(w,OFFSET(AC1#,1,0),w),v)"))
        e.defineNameExpression("WinIF", expr: try FormulaParser.parse("IF(TRUE,OFFSET(AC1#,1,0),0)"))
        e.defineNameExpression("WinAD", expr: try FormulaParser.parse("LET(v,AD1#,OFFSET(v,0,0))"))
        e.defineNameExpression("WinAD2", expr: try FormulaParser.parse("LET(v,AD1#,OFFSET(v,1,0))"))
        e.defineNameExpression("WinAlias", expr: .name("WinLet"))
        e.defineNameExpression("WinRef", expr: try FormulaParser.parse("LET(v,AC1#,OFFSET(v,-1,0))"))
        e.defineNameExpression("WinScalar", expr: try FormulaParser.parse("LAMBDA(w,w)(5)"))
        e.defineNameExpression("WinZeroH", expr: try FormulaParser.parse("LET(v,AC1#,OFFSET(v,1,0,0))"))
        e.defineNameExpression("WinScoped", localSheet: "Data", expr: try FormulaParser.parse("LET(v,AC1#,OFFSET(v,1,0))"))
        // Đầu mút trái là tên có công thức LET / gọi LAMBDA / LET gán
        // bằng gọi LAMBDA / LET lồng nhau giữ cửa sổ OFFSET trên tràn.
        XCTAssertEqual(calc(e, "=SUM(WinLet:AD5)"), .number(13),
                       "SUM : ten LET tra cua so OFFSET dau mut trai")
        XCTAssertEqual(calc(e, "=COUNT(WinLet:AD5)"), .number(3),
                       "COUNT : ten LET tra cua so OFFSET dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(WinLam:AD5)"), .number(13),
                       "SUM : ten goi LAMBDA tra cua so OFFSET dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(WinLetLam:AD5)"), .number(13),
                       "SUM : ten LET gan LAMBDA tra cua so OFFSET dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(WinNest:AD5)"), .number(13),
                       "SUM : ten LET long nhau giu cua so OFFSET dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(WinIF:AD5)"), .number(13),
                       "SUM : ten IF chon cua so OFFSET dau mut trai bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(WinAlias:AD5)"), .number(13),
                       "SUM : ten bi danh cua ten LET tra cua so OFFSET dau mut trai")
        XCTAssertEqual(calc(e, "=SUM(Data!WinScoped:AD5)"), .number(13),
                       "SUM : ten LET co pham vi sheet dau mut trai")
        // Đầu mút phải là tên LET (AD1 {6} / AD2 rỗng).
        XCTAssertEqual(calc(e, "=SUM(AC1:WinAD)"), .number(8),
                       "SUM : ten LET tra cua so OFFSET dau mut phai")
        XCTAssertEqual(calc(e, "=COUNT(AC1:WinAD)"), .number(2),
                       "COUNT : ten LET tra cua so OFFSET dau mut phai")
        XCTAssertEqual(calc(e, "=SUM(AC1:WinAD2)"), .number(12),
                       "SUM : ten LET tra cua so OFFSET dich xuong dau mut phai")
        XCTAssertEqual(calc(e, "=COUNT(AC1:WinAD2)"), .number(3),
                       "COUNT : ten LET tra cua so OFFSET dich xuong dau mut phai")
        // Hai đầu mút đều là tên LET: hộp AC1:AD5 SUM 21 COUNT 5.
        XCTAssertEqual(calc(e, "=SUM(WinLet:WinAD)"), .number(21),
                       "SUM : hai dau mut ten LET tra cua so OFFSET")
        XCTAssertEqual(calc(e, "=COUNT(WinLet:WinAD)"), .number(5),
                       "COUNT : hai dau mut ten LET tra cua so OFFSET")
        // CSE: hộp AC2:AD5 trải đúng giá trị cửa sổ (kể cả ô chữ "t").
        XCTAssertEqual(cse(e, "=WinLet:AD5", "H1:I4"),
                       [.number(4), .empty, .string("t"), .empty,
                        .number(4), .empty, .number(5), .empty],
                       "CSE : ten LET tra cua so OFFSET")
        // `spillWindow` theo qua tên: LET gán bằng tên / LAMBDA gọi tên.
        XCTAssertEqual(calc(e, "=SUM(LET(v,WinLet,v):AD5)"), .number(13),
                       "SUM : LET gan bang ten LET tra cua so OFFSET")
        XCTAssertEqual(calc(e, "=SUM(LAMBDA(w,w)(WinLet):AD5)"), .number(13),
                       "SUM : LAMBDA goi ten LET tra cua so OFFSET")
        XCTAssertEqual(calc(e, "=SUM(LET(v,WinLam,v):AD5)"), .number(13),
                       "SUM : LET gan bang ten goi LAMBDA tra cua so OFFSET")
        // Nhánh IF chọn tên LET / OFFSET trên tên LET.
        XCTAssertEqual(calc(e, "=SUM(IF(TRUE,WinLet,0):AD5)"), .number(13),
                       "SUM : IF-nhanh chon ten LET tra cua so OFFSET")
        XCTAssertEqual(calc(e, "=SUM(OFFSET(WinLet,0,0):AD5)"), .number(13),
                       "SUM : OFFSET tren ten LET tra cua so OFFSET")
        // Lỗi lan nguyên vẹn: OFFSET dịch ra khỏi bảng → #REF!; LAMBDA
        // trả vô hướng → #VALUE!; cao 0 → #VALUE! (cả đầu mút phải).
        XCTAssertEqual(calc(e, "=SUM(WinRef:AD5)"), .error("#REF!"),
                       "SUM : ten LET OFFSET vuot bien #REF!")
        XCTAssertEqual(calc(e, "=SUM(WinScalar:AD5)"), .error("#VALUE!"),
                       "SUM : ten goi LAMBDA tra vo huong #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(WinZeroH:AD5)"), .error("#VALUE!"),
                       "SUM : ten LET OFFSET cao 0 #VALUE!")
        XCTAssertEqual(calc(e, "=SUM(AC1:WinRef)"), .error("#REF!"),
                       "SUM : ten LET OFFSET vuot bien dau mut phai #REF!")
        // Bảo vệ: giá trị thường của tên LET vẫn tính đúng; LET trực
        // tiếp giữ cửa sổ OFFSET (lát 209/210); hàm mảng động trần vẫn
        // #VALUE!.
        XCTAssertEqual(calc(e, "=SUM(WinLet)"), .number(13),
                       "SUM : gia tri thuong cua ten LET tra cua so OFFSET")
        XCTAssertEqual(calc(e, "=SUM(LET(v,OFFSET(AC1#,1,0),v):AD5)"), .number(13),
                       "SUM : LET giu cua so OFFSET truc tiep bao ve duong cu")
        XCTAssertEqual(calc(e, "=SUM(SEQUENCE(2,2,1,1):B2)"), .error("#VALUE!"),
                       "SUM : ham mang dong tran #VALUE! nhu Excel")
    }
}
