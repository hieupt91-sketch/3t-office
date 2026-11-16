import XCTest
@testable import OOXMLSpreadsheet

/// Đệ quy lambda sâu không được làm SẬP tiến trình, bất kể kích thước ngăn xếp luồng gọi (Windows báo 16/11: luồng chính 1 MB
/// + bản debug sập ở `=LOOP(1)`; iOS luồng phụ 512 KB). Chạy trên luồng có ngăn xếp NHỎ để sập thì test (và CI) đỏ.
final class FormulaStackSafetyTests: XCTestCase {
    /// Chạy `body` trên một Thread có ngăn xếp `kb` KB và chờ xong.
    private func onSmallStack(_ kb: Int, _ body: @escaping () -> Void) {
        let done = DispatchSemaphore(value: 0)
        let t = Thread { body(); done.signal() }
        t.stackSize = kb * 1024
        t.start()
        done.wait()
    }

    /// `recalculate()` tự chạy trên luồng riêng ngăn xếp lớn nên độc lập luồng gọi: ngăn xếp 256 KB vẫn an toàn,
    /// cả đệ quy vô hạn (dừng ở giới hạn, #VALUE!) lẫn đệ quy hữu hạn sâu (DOWN(100) = 5050).
    func testRecalculateIsIndependentOfCallerStackSize() throws {
        var loop: CellValue = .empty, down: CellValue = .empty
        onSmallStack(256) {
            let e = FormulaEngine(sheets: [(name: "S", cells: [:])])
            e.defineNameExpression("LOOP", expr: try! FormulaParser.parse("LAMBDA(x, LOOP(x+1))"))
            e.defineNameExpression("DOWN", expr: try! FormulaParser.parse("LAMBDA(n, IF(n<=0, 0, n+DOWN(n-1)))"))
            e.setFormula("LOOP(1)", sheet: "S", at: "A1")
            e.setFormula("DOWN(100)", sheet: "S", at: "A2")
            e.recalculate()
            loop = e.value(sheet: "S", at: "A1"); down = e.value(sheet: "S", at: "A2")
        }
        XCTAssertEqual(loop, .error("#VALUE!"))
        XCTAssertEqual(down, .number(5050))
    }

    private struct StubContext: FormulaContext {
        let names: [String: FormulaExpr]
        func resolveSheet(_ name: String?) -> String? { "S" }
        func cellValue(sheet: String, ref: CellReference) -> CellValue { .empty }
        func nonEmptyValues(sheet: String, range: CellRange) -> [CellValue] { [] }
        var nowSerial: Double { 45000 }
        func definedNameTarget(_ name: String) -> (sheet: String, range: CellRange)? { nil }
        func definedNameExpr(_ name: String) -> FormulaExpr? { names[name.uppercased()] }
    }

    /// Dùng thẳng `FormulaEvaluator` (không qua engine) trên ngăn xếp nhỏ: ngân sách ngăn xếp phải dừng đệ quy trước khi tràn.
    func testEvaluatorStackBudgetStopsRunawayRecursionOnSmallStack() throws {
        let loopBody = try FormulaParser.parse("LAMBDA(x, LOOP(x+1))")
        let call = try FormulaParser.parse("LOOP(1)")
        var result: CellValue = .empty
        onSmallStack(512) {
            let ev = FormulaEvaluator(context: StubContext(names: ["LOOP": loopBody]))
            result = ev.evaluate(call)
        }
        XCTAssertEqual(result, .error("#VALUE!"))
    }

    /// Ngân sách không làm hỏng đệ quy hữu hạn ở độ sâu hợp lý khi có đủ ngăn xếp (luồng 32 MB).
    func testBudgetDoesNotBreakModerateRecursionWhenStackIsAmple() throws {
        let body = try FormulaParser.parse("LAMBDA(n, IF(n<=0, 0, n+DOWN(n-1)))")
        let call = try FormulaParser.parse("DOWN(100)")
        var result: CellValue = .empty
        onSmallStack(32 * 1024) {
            var ev = FormulaEvaluator(context: StubContext(names: ["DOWN": body]))
            ev.stackBudget = 24 << 20
            result = ev.evaluate(call)
        }
        XCTAssertEqual(result, .number(5050))
    }
}
