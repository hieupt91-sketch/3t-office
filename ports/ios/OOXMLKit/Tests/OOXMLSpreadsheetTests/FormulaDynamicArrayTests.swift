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
        XCTAssertEqual(calc(e, "=SEQUENCE(0)"), .error("#VALUE!"))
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

    func testFilterNonBooleanIncludeIsValueError() {
        let e = filterEngine()
        e.setValue(.number(1), sheet: "Data", at: "D1")
        XCTAssertEqual(calc(e, "=FILTER(A1:B4,D1:D4)"), .error("#VALUE!"))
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
        let e = engine()
        XCTAssertEqual(calc(e, "=MAP(A1:B2, A1:A2, LAMBDA(a,b,a+b))"), .error("#VALUE!"),
                       "2x2 với 2x1 lệch kích thước")
        XCTAssertEqual(calc(e, "=MAP({1,2;3,4},{1,2,3}, LAMBDA(a,b,a+b))"), .error("#VALUE!"),
                       "2x2 với 1x3 lệch kích thước")
        XCTAssertEqual(calc(e, "=MAP(A1:B2, A1, LAMBDA(a,b,a+b))"), .error("#VALUE!"),
                       "mảng 2x2 với ô đơn: ô đơn không được phát như trong phép toán theo phần tử")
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

    func testByRowLambdaReturnsArrayIsValueError() {
        XCTAssertEqual(calc(engine(), "=BYROW(A1:B2, LAMBDA(r, r))"), .error("#VALUE!"),
                       "lambda trả nguyên hàng (mảng 1x2) thì mỗi hàng phải là một giá trị đơn")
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

    func testByColLambdaReturnsArrayIsValueError() {
        XCTAssertEqual(calc(engine(), "=BYCOL(A1:B2, LAMBDA(c, c))"), .error("#VALUE!"),
                       "lambda trả nguyên cột (mảng 2x1) thì mỗi cột phải là một giá trị đơn")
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
        XCTAssertEqual(calc(engine(), "=EXPAND(A1,2000,2000)"), .error("#CALC!"),
                       "2000x2000 = 4.000.000 ô vượt giới hạn 1.000.000 phần tử")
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
        XCTAssertEqual(calc(e, "=@D1#"), .number(1), "@ trên tràn → góc trên-trái")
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
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT(A1:B2)"), .string("{1,2;3,4}"),
                       "phẩy ngăn cột, chấm phẩy ngăn hàng")
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT(A1:B2,1)"), .string("{1,2;3,4}"), "số không đổi ở strict")
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT({1,2,3})"), .string("{1,2,3}"), "1 hàng")
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT({1;2;3})"), .string("{1;2;3}"), "1 cột")
    }

    func testArrayToTextStrings() {
        let e = engine()
        e.setValue(.string("a"), sheet: "Data", at: "C1")
        e.setValue(.string("b"), sheet: "Data", at: "C2")
        XCTAssertEqual(calc(e, "=ARRAYTOTEXT(A1:C2)"), .string("{1,2,a;3,4,b}"))
        XCTAssertEqual(calc(e, "=ARRAYTOTEXT(A1:C2,1)"), .string("{1,2,\"a\";3,4,\"b\"}"))
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT({\"a\",\"b\";\"c\",1})"), .string("{a,b;c,1}"))
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT({\"a\",\"b\";\"c\",1},1)"), .string("{\"a\",\"b\";\"c\",1}"))
    }

    func testArrayToTextSingle() {
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT(5)"), .string("5"), "1 ô không ngoặc nhọn")
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT(\"x\",1)"), .string("\"x\""))
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT({9})"), .string("9"))
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT(A1)"), .string("1"))
    }

    func testArrayToTextEmptyCells() {
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT(A1:C1)"), .string("{1,2,}"),
                       "ô trống concise → rỗng giữa hai dấu phẩy")
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT(A1:C1,1)"), .string("{1,2,\"\"}"),
                       "ô trống strict → \"\"")
    }

    func testArrayToTextBoolAndError() {
        XCTAssertEqual(calc(engine(), "=ARRAYTOTEXT({TRUE,FALSE})"), .string("{TRUE,FALSE}"))
        let e = engine()
        e.setFormula("=1/0", sheet: "Data", at: "C1")
        XCTAssertEqual(calc(e, "=ARRAYTOTEXT(A1:C1)"), .string("{1,2,#DIV/0!}"),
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
        XCTAssertEqual(calc(e4, "=D2"), .empty, "o rong khong co tran")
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
}
