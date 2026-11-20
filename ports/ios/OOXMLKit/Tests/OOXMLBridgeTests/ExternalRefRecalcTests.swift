import XCTest
@testable import OOXMLBridge

/// issue #11, lỗi 4: công thức trỏ sổ ngoài phải giữ số Excel đã lưu khi tính lại.
final class ExternalRefRecalcTests: XCTestCase {
    func testDetectsExternalWorkbookReferences() {
        XCTAssertTrue(OOXMLBridge.referencesExternalWorkbook("VLOOKUP(A1,[1]ds!N$8:O$7760,2,0)"))
        XCTAssertTrue(OOXMLBridge.referencesExternalWorkbook("'[1]Mẫu 18-Bảng TH'!A591"))
        XCTAssertTrue(OOXMLBridge.referencesExternalWorkbook("SUM([12]S!A1:A3)+1"))
        XCTAssertFalse(OOXMLBridge.referencesExternalWorkbook("SUM(A1:A3)"))
        XCTAssertFalse(OOXMLBridge.referencesExternalWorkbook("\"[1]\"&A1"), "trong chuỗi không tính")
        XCTAssertFalse(OOXMLBridge.referencesExternalWorkbook("Bang[@Cot]"), "tham chiếu bảng có cấu trúc")
        XCTAssertFalse(OOXMLBridge.referencesExternalWorkbook("TEXT(A1,\"[h]:mm\")"))
    }
}
