import Foundation
import XCTest
@testable import OOXMLSpreadsheet
import OOXMLTestSupport

/// `Bang[@Cot]` là cách Excel hiển thị; trong tệp phải là `Bang[[#This Row],[Cot]]`.
final class FormulaFileTextTests: XCTestCase {
    func testThisRowShorthandBecomesTheFileForm() {
        let cases = [
            "=Bang1[@Gia]*2": "Bang1[[#This Row],[Gia]]*2",
            "Bảng[@[Đơn giá]]+Bảng[@SL]": "Bảng[[#This Row],[Đơn giá]]+Bảng[[#This Row],[SL]]",
            "SUM(T[@[A]:[B]])": "SUM(T[[#This Row],[A]:[B]])",
            "ROWS(T[@])": "ROWS(T[#This Row])",
            "T[@[Mã '[1']]]": "T[[#This Row],[Mã '[1']]]",
        ]
        for (typed, file) in cases { XCTAssertEqual(FormulaRewriter.fileText(of: typed), file) }
    }

    func testEverythingElseIsKeptVerbatim() {
        for text in ["\"T[@Gia]\"&A1", "'T[@Gia]'!A1", "T[Gia]", "T[[#This Row],[Gia]]", "[1]Sheet1!A1", "\"a\"\"[@b]\"",
                     "[@Gia]", "T[@Gia", "SUM(A1:B2)", ""] {
            XCTAssertEqual(FormulaRewriter.fileText(of: text), text)
        }
    }

    func testBothWritePathsStoreTheFileForm() throws {
        let data = try Fixtures.data("xlsx/table-structured-ref.xlsx")
        let dom = try Workbook(data: data)
        try dom.worksheet(named: "Data").setFormula("=Bang1[@Gia]*2", at: "D2", cachedValue: .number(4))
        XCTAssertEqual(try Workbook(data: dom.save()).worksheet(named: "Data").cell("D2")?.formula, "Bang1[[#This Row],[Gia]]*2")

        let lazy = try Workbook(data: data, deferValidation: true, lazyModel: true)
        let patcher = try lazy.patcher(forSheetNamed: "Data")
        try patcher.setFormula("=Bang1[@Gia]*3", cachedValue: .number(6), at: "D2")
        try patcher.commit()
        XCTAssertEqual(try Workbook(data: lazy.save()).worksheet(named: "Data").cell("D2")?.formula, "Bang1[[#This Row],[Gia]]*3")
    }
}
