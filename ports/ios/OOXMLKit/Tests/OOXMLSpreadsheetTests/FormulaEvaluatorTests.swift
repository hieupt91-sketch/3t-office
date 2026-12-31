import XCTest
@testable import OOXMLSpreadsheet

final class FormulaEvaluatorTests: XCTestCase {
    /// Tính một công thức tại Sheet1!Z99 với dữ liệu mẫu.
    func calc(_ formula: String, _ cells: [String: CellValue] = [:], other: [String: CellValue] = [:]) -> CellValue {
        let e = FormulaEngine()
        e.addSheet("Sheet1"); e.addSheet("Dữ liệu")
        for (k, v) in cells { e.setValue(v, sheet: "Sheet1", at: k) }
        for (k, v) in other { e.setValue(v, sheet: "Dữ liệu", at: k) }
        e.setFormula(formula, sheet: "Sheet1", at: "Z99")
        e.recalculate()
        return e.value(sheet: "Sheet1", at: "Z99")
    }
    let data: [String: CellValue] = [
        "A1": .number(1), "A2": .number(2), "A3": .number(3), "A4": .string("chữ"),
        "A5": .bool(true), "A6": .empty, "B1": .number(10), "B2": .string("5"),
    ]
    let err = { (s: String) in CellValue.error(s) }

    func testArithmetic() {
        XCTAssertEqual(calc("1+2*3"), .number(7))
        XCTAssertEqual(calc("(1+2)*3-4/2"), .number(7))
        XCTAssertEqual(calc("2^10"), .number(1024))
        XCTAssertEqual(calc("-2^2"), .number(4))
        XCTAssertEqual(calc("50%"), .number(0.5))
        XCTAssertEqual(calc("200*10%"), .number(20))
        XCTAssertEqual(calc("A1+A2", data), .number(3))
        XCTAssertEqual(calc("B2*2", data), .number(10), "chuỗi số được ép")
        XCTAssertEqual(calc("A5+1", data), .number(2), "TRUE = 1")
        XCTAssertEqual(calc("A6+1", data), .number(1), "ô rỗng = 0")
    }

    func testSumproduct() {
        let d: [String: CellValue] = [
            "A1": .number(1), "A2": .number(2), "A3": .number(3),
            "B1": .number(10), "B2": .number(20), "B3": .number(30),
            "C1": .number(5), "C2": .string("chữ"), "C3": .empty,
        ]
        XCTAssertEqual(calc("SUMPRODUCT(A1:A3,B1:B3)", d), .number(140), "1*10+2*20+3*30")
        XCTAssertEqual(calc("SUMPRODUCT(A1:A3)", d), .number(6), "một mảng = tổng tích đơn")
        XCTAssertEqual(calc("SUMPRODUCT(A1:A3,C1:C3)", d), .number(5), "chữ/rỗng trong mảng tính 0")
        XCTAssertEqual(calc("SUMPRODUCT(A1:A3,B1:B2)", d), err("#VALUE!"), "lệch kích thước")
        XCTAssertEqual(calc("SUMPRODUCT(2,3)"), .number(6), "toàn scalar")
        XCTAssertEqual(calc("SUMPRODUCT(A1:B1)", d), .number(11), "một mảng ngang: cộng từng ô 1 + 10")
    }

    // M7 lát 90: PRODUCT — nhân tất cả số; chữ/logic/rỗng trong vùng bị bỏ qua;
    // viết thẳng thì ép như SUM; vùng không có số nào → 0; thiếu đối số → #VALUE!.
    func testProduct() {
        let d: [String: CellValue] = [
            "A1": .number(2), "A2": .number(3), "A3": .number(4),
            "B1": .number(5), "B2": .string("chữ"), "B3": .empty,
            "C1": .string("x"), "C2": .bool(true),
        ]
        XCTAssertEqual(calc("PRODUCT(2,3)", d), .number(6))
        XCTAssertEqual(calc("PRODUCT(A1:A3)", d), .number(24), "2*3*4")
        XCTAssertEqual(calc("PRODUCT(A1:A3,B1)", d), .number(120), "2*3*4*5")
        XCTAssertEqual(calc("PRODUCT(B1:B3)", d), .number(5), "chữ/rỗng trong vùng bị bỏ qua")
        XCTAssertEqual(calc("PRODUCT(C1:C2)", d), .number(0), "vùng không có số → 0")
        XCTAssertEqual(calc("PRODUCT(\"3\",2)", d), .number(6), "chuỗi số viết thẳng được ép")
        XCTAssertEqual(calc("PRODUCT(TRUE,2)", d), .number(2), "TRUE viết thẳng = 1")
        XCTAssertEqual(calc("PRODUCT()", d), err("#VALUE!"), "thiếu đối số")
        XCTAssertEqual(calc("PRODUCT(\"x\")", d), err("#VALUE!"), "chuỗi không phải số viết thẳng")
        XCTAssertEqual(calc("PRODUCT(A1:A3,2)", d), .number(48), "vùng + scalar")
    }

    func testXlookup() {
        let d: [String: CellValue] = [
            "A1": .number(1), "A2": .number(2), "A3": .number(3),
            "B1": .number(10), "B2": .number(20), "B3": .number(30),
            "E1": .string("táo"), "E2": .string("cam"), "E3": .string("xoài"),
            "F1": .number(7), "F2": .number(7), "F3": .number(9),
            "G1": .number(100), "G2": .number(200), "G3": .number(300),
        ]
        XCTAssertEqual(calc("XLOOKUP(2,A1:A3,B1:B3)", d), .number(20), "khớp đúng")
        XCTAssertEqual(calc("XLOOKUP(4,A1:A3,B1:B3)", d), err("#N/A"), "không thấy, không có if_not_found")
        XCTAssertEqual(calc("XLOOKUP(4,A1:A3,B1:B3,\"không có\")", d), .string("không có"), "if_not_found")
        XCTAssertEqual(calc("XLOOKUP(2.5,A1:A3,B1:B3,,-1)", d), .number(20), "match -1: nhỏ hơn gần nhất (tham số trống ở giữa)")
        XCTAssertEqual(calc("XLOOKUP(2.5,A1:A3,B1:B3,,1)", d), .number(30), "match 1: lớn hơn gần nhất")
        XCTAssertEqual(calc("XLOOKUP(7,F1:F3,G1:G3,,0,-1)", d), .number(200), "search -1: lấy khớp cuối")
        XCTAssertEqual(calc("XLOOKUP(\"c*\",E1:E3,B1:B3,,2)", d), .number(20), "match 2: ký tự đại diện")
        XCTAssertEqual(calc("XLOOKUP(10,A1:B1,A2:B2)", d), .number(20), "mảng ngang")
        XCTAssertEqual(calc("XLOOKUP(1,A1:A3,B1:B3)", d), .number(10), "đầu mảng")
    }

    // M7 lát 110: XLOOKUP trả cả hàng/cột khi return_array là 2D (Excel 365).
    // LO 24.2 chưa có XLOOKUP (probe-lat110 toàn #NAME?) nên đối chiếu theo
    // tài liệu Microsoft: lookup dọc → hàng khớp, lookup ngang → cột khớp.
    func testXlookupLat110() {
        let d: [String: CellValue] = [
            "A1": .string("a"), "A2": .string("b"), "A3": .string("c"), "A4": .string("d"),
            "B1": .number(10), "C1": .number(11), "D1": .number(12),
            "B2": .number(20), "C2": .number(21),
            "B3": .number(30), "C3": .number(31), "D3": .number(32),
            "B4": .number(40), "C4": .number(41), "D4": .number(42),
            "A6": .number(1), "B6": .number(2), "C6": .number(3), "D6": .number(4),
            "A7": .number(11), "B7": .number(12), "C7": .number(13), "D7": .number(14),
            "A8": .number(21), "B8": .number(22), "C8": .number(23), "D8": .number(24),
            "A9": .number(31), "B9": .number(32), "C9": .number(33), "D9": .number(34),
        ]
        // Lookup dọc → hàng khớp 1×3 (D2 trống → 0).
        XCTAssertEqual(calc("INDEX(XLOOKUP(\"b\",A1:A4,B1:D4),1,1)", d), .number(20))
        XCTAssertEqual(calc("INDEX(XLOOKUP(\"b\",A1:A4,B1:D4),1,2)", d), .number(21))
        XCTAssertEqual(calc("INDEX(XLOOKUP(\"b\",A1:A4,B1:D4),1,3)", d), .number(0), "ô rỗng trong hàng trả về → 0")
        XCTAssertEqual(calc("SUM(XLOOKUP(\"c\",A1:A4,B1:D4))", d), .number(93))
        XCTAssertEqual(calc("ROWS(XLOOKUP(\"b\",A1:A4,B1:D4))", d), .number(1))
        XCTAssertEqual(calc("COLUMNS(XLOOKUP(\"b\",A1:A4,B1:D4))", d), .number(3))
        XCTAssertEqual(calc("XLOOKUP(\"b\",A1:A4,B1:D4)", d), .number(20), "ô đơn lấy góc trên-trái")
        // Lookup ngang → cột khớp 3×1.
        XCTAssertEqual(calc("INDEX(XLOOKUP(3,A6:D6,A7:D9),2,1)", d), .number(23))
        XCTAssertEqual(calc("SUM(XLOOKUP(3,A6:D6,A7:D9))", d), .number(69))
        XCTAssertEqual(calc("ROWS(XLOOKUP(3,A6:D6,A7:D9))", d), .number(3))
        XCTAssertEqual(calc("COLUMNS(XLOOKUP(3,A6:D6,A7:D9))", d), .number(1))
        // Không thấy / lệch kích thước / hồi quy vector.
        XCTAssertEqual(calc("XLOOKUP(\"z\",A1:A4,B1:D4,\"NF\")", d), .string("NF"))
        XCTAssertEqual(calc("XLOOKUP(\"z\",A1:A4,B1:D4)", d), err("#N/A"))
        XCTAssertEqual(calc("XLOOKUP(\"b\",A1:A4,B1:D3)", d), err("#VALUE!"), "return ít hàng hơn lookup")
        XCTAssertEqual(calc("INDEX(XLOOKUP(\"b\",A1:A4,B1:C4),1,2)", d), .number(21), "return 4×2: hàng khớp 1×2")
        XCTAssertEqual(calc("COLUMNS(XLOOKUP(\"b\",A1:A4,B1:C4))", d), .number(2))
        XCTAssertEqual(calc("XLOOKUP(\"b\",A1:A4,B1:B4)", d), .number(20), "return vector giữ nguyên")
        // match_mode / search_mode với return 2D.
        XCTAssertEqual(calc("INDEX(XLOOKUP(\"c\",A1:A4,B1:D4,,1),1,3)", d), .number(32), "match 1")
        XCTAssertEqual(calc("INDEX(XLOOKUP(\"d\",A1:A4,B1:D4,,0,-1),1,1)", d), .number(40), "search -1")
        XCTAssertEqual(calc("INDEX(XLOOKUP(\"c*\",A1:A4,B1:D4,,2),1,1)", d), .number(30), "match 2: ký tự đại diện")
    }

    func testXmatch() {
        let d: [String: CellValue] = [
            "A1": .number(1), "A2": .number(2), "A3": .number(3),
            "B1": .number(10), "B2": .number(20), "B3": .number(30),
            "E1": .string("táo"), "E2": .string("cam"), "E3": .string("xoài"),
            "F1": .number(7), "F2": .number(7), "F3": .number(9),
            "H1": .number(3), "H2": .number(2), "H3": .number(1),
        ]
        XCTAssertEqual(calc("XMATCH(2,A1:A3)", d), .number(2), "khớp đúng")
        XCTAssertEqual(calc("XMATCH(4,A1:A3)", d), err("#N/A"), "không thấy")
        XCTAssertEqual(calc("XMATCH(2.5,A1:A3,-1)", d), .number(2), "match -1: nhỏ hơn gần nhất")
        XCTAssertEqual(calc("XMATCH(0.5,A1:A3,-1)", d), err("#N/A"), "match -1: không có gì nhỏ hơn")
        XCTAssertEqual(calc("XMATCH(2.5,A1:A3,1)", d), .number(3), "match 1: lớn hơn gần nhất")
        XCTAssertEqual(calc("XMATCH(4,A1:A3,1)", d), err("#N/A"), "match 1: không có gì lớn hơn")
        XCTAssertEqual(calc("XMATCH(\"c*\",E1:E3,2)", d), .number(2), "match 2: ký tự đại diện *")
        XCTAssertEqual(calc("XMATCH(\"t?o\",E1:E3,2)", d), .number(1), "match 2: ký tự đại diện ?")
        XCTAssertEqual(calc("XMATCH(\"TÁO\",E1:E3)", d), .number(1), "khớp chuỗi không phân biệt hoa thường")
        XCTAssertEqual(calc("XMATCH(7,F1:F3,0,-1)", d), .number(2), "search -1: lấy khớp cuối")
        XCTAssertEqual(calc("XMATCH(10,A1:B1)", d), .number(2), "mảng ngang")
        XCTAssertEqual(calc("XMATCH(2,A1:A3,0,2)", d), .number(2), "nhị phân tăng dần: khớp đúng")
        XCTAssertEqual(calc("XMATCH(2.5,A1:A3,-1,2)", d), .number(2), "nhị phân tăng dần: nhỏ hơn gần nhất")
        XCTAssertEqual(calc("XMATCH(2.5,A1:A3,1,2)", d), .number(3), "nhị phân tăng dần: lớn hơn gần nhất")
        XCTAssertEqual(calc("XMATCH(2,H1:H3,0,-2)", d), .number(2), "nhị phân giảm dần: khớp đúng")
        XCTAssertEqual(calc("XMATCH(2.5,H1:H3,-1,-2)", d), .number(2), "nhị phân giảm dần: nhỏ hơn gần nhất")
        XCTAssertEqual(calc("XMATCH(2.5,H1:H3,1,-2)", d), .number(1), "nhị phân giảm dần: lớn hơn gần nhất")
        XCTAssertEqual(calc("XMATCH(0.5,H1:H3,1,-2)", d), .number(3), "nhị phân giảm dần: lớn hơn gần nhất ở cuối")
        XCTAssertEqual(calc("XMATCH(2,A1:A3,3)", d), err("#VALUE!"), "match_mode ngoài miền")
        XCTAssertEqual(calc("XMATCH(2,A1:A3,0,3)", d), err("#VALUE!"), "search_mode ngoài miền")
        XCTAssertEqual(calc("XMATCH(2,A1:B2)", d), err("#VALUE!"), "lookup_array không phải vector")
        XCTAssertEqual(calc("XMATCH(\"c*\",E1:E3,2,2)", d), err("#VALUE!"), "ký tự đại diện + tìm nhị phân")
        XCTAssertEqual(calc("XMATCH(1/0,A1:A3)", d), err("#DIV/0!"), "lỗi trong khóa lan ra")
        XCTAssertEqual(calc("XMATCH(2,A1:A3,)", d), .number(2), "match_mode trống -> 0 = khớp đúng")
        XCTAssertEqual(calc("XMATCH(2,A1:A3,,)", d), err("#VALUE!"), "search_mode trống -> 0, ngoài miền (quy ước: đối số trống ép về 0 như XLOOKUP)")
    }

    func testWeekdayWeeknumNetworkdaysWorkday() {
        // Golden Excel 2016: batch13-common D1=45000 (2023-03-15 Thứ Tư), D2=45100;
        // batch4-misc: WEEKNUM các loại return_type.
        let d: [String: CellValue] = [
            "D1": .number(45000), "D2": .number(45100),
            "H1": .number(45293), "H2": .number(45294), // 2024-01-02, 2024-01-03
            "H3": .string("không phải ngày"), "H4": .empty,
        ]
        // WEEKDAY — golden: WEEKDAY(D1)=4, WEEKDAY(D1,2)=3
        XCTAssertEqual(calc("WEEKDAY(D1)", d), .number(4), "golden batch13: Thứ Tư, loại 1")
        XCTAssertEqual(calc("WEEKDAY(D1,2)", d), .number(3), "golden batch13: Thứ Tư, loại 2")
        XCTAssertEqual(calc("WEEKDAY(DATE(2024,1,1))"), .number(2), "2024-01-01 Thứ Hai, loại 1")
        XCTAssertEqual(calc("WEEKDAY(DATE(2024,1,1),2)"), .number(1), "loại 2: Thứ Hai = 1")
        XCTAssertEqual(calc("WEEKDAY(DATE(2024,1,1),3)"), .number(0), "loại 3: Thứ Hai = 0")
        XCTAssertEqual(calc("WEEKDAY(DATE(2024,1,7))"), .number(1), "Chủ nhật, loại 1")
        XCTAssertEqual(calc("WEEKDAY(DATE(2024,1,7),2)"), .number(7), "Chủ nhật, loại 2 = 7")
        XCTAssertEqual(calc("WEEKDAY(45000.9)", d), .number(4), "serial lẻ cắt phần thập phân")
        XCTAssertEqual(calc("WEEKDAY(0)"), .number(7), "serial 0 = Thứ Bảy theo cách đếm Excel")
        XCTAssertEqual(calc("WEEKDAY(60)"), .number(4), "serial 60 (29/02/1900 giả) = Thứ Tư")
        XCTAssertEqual(calc("WEEKDAY(\"2024-03-05\")"), .number(3), "chuỗi ngày hợp lệ")
        XCTAssertEqual(calc("WEEKDAY(DATE(2024,1,1),4)"), err("#NUM!"), "return_type ngoài miền")
        XCTAssertEqual(calc("WEEKDAY(\"không phải ngày\")"), err("#VALUE!"), "chuỗi không phải ngày")
        XCTAssertEqual(calc("WEEKDAY(-1)"), err("#NUM!"), "serial âm")
        // WEEKNUM — golden batch4
        XCTAssertEqual(calc("WEEKNUM(DATE(2024,1,1))"), .number(1), "golden: 2024-01-01 loại 1")
        XCTAssertEqual(calc("WEEKNUM(DATE(2024,1,1),2)"), .number(1), "golden: 2024-01-01 loại 2")
        XCTAssertEqual(calc("WEEKNUM(DATE(2024,12,31))"), .number(53), "golden: 2024-12-31 loại 1")
        XCTAssertEqual(calc("WEEKNUM(DATE(2024,12,31),2)"), .number(53), "golden: 2024-12-31 loại 2")
        XCTAssertEqual(calc("WEEKNUM(DATE(2023,1,1),2)"), .number(1), "golden: 2023-01-01 loại 2")
        XCTAssertEqual(calc("WEEKNUM(DATE(2024,3,5),11)"), .number(10), "golden: loại 11 (tuần bắt đầu Thứ Hai)")
        XCTAssertEqual(calc("WEEKNUM(DATE(2024,3,5),12)"), .number(11), "golden: loại 12 (Thứ Ba)")
        XCTAssertEqual(calc("WEEKNUM(DATE(2024,3,5),16)"), .number(10), "golden: loại 16 (Thứ Bảy)")
        XCTAssertEqual(calc("WEEKNUM(DATE(2024,3,5),17)"), .number(10), "golden: loại 17 (Chủ nhật)")
        XCTAssertEqual(calc("WEEKNUM(DATE(2024,3,5),21)"), .number(10), "golden: loại 21 (ISO)")
        XCTAssertEqual(calc("WEEKNUM(DATE(2024,3,5),3)"), err("#NUM!"), "golden: loại 3 ngoài miền")
        XCTAssertEqual(calc("WEEKNUM(DATE(2024,3,5),0)"), err("#NUM!"), "golden: loại 0 ngoài miền")
        XCTAssertEqual(calc("WEEKNUM(DATE(2023,1,1),21)"), .number(52), "ISO: 2023-01-01 thuộc tuần 52 của 2022")
        XCTAssertEqual(calc("WEEKNUM(DATE(2024,12,29),21)"), .number(52), "ISO: 2024-12-29 Chủ nhật = tuần 52")
        XCTAssertEqual(calc("WEEKNUM(DATE(2024,12,30),21)"), .number(1), "ISO: 2024-12-30 Thứ Hai = tuần 1 của 2025")
        XCTAssertEqual(calc("WEEKNUM(0)"), err("#NUM!"), "serial 0 không có tuần")
        XCTAssertEqual(calc("WEEKNUM(DATE(2024,3,5),22)"), err("#NUM!"), "loại 22 ngoài miền")
        // NETWORKDAYS — golden: NETWORKDAYS(D1,D2)=73
        XCTAssertEqual(calc("NETWORKDAYS(D1,D2)", d), .number(73), "golden batch13")
        XCTAssertEqual(calc("NETWORKDAYS(D2,D1)", d), .number(-73), "đảo đầu: đếm âm")
        XCTAssertEqual(calc("NETWORKDAYS(DATE(2024,1,1),DATE(2024,1,1))"), .number(1), "cùng ngày làm việc = 1")
        XCTAssertEqual(calc("NETWORKDAYS(DATE(2024,1,6),DATE(2024,1,6))"), .number(0), "cùng ngày Thứ Bảy = 0")
        XCTAssertEqual(calc("NETWORKDAYS(DATE(2024,1,1),DATE(2024,1,5),DATE(2024,1,1))"), .number(4), "lễ rơi vào ngày làm việc thì trừ")
        XCTAssertEqual(calc("NETWORKDAYS(DATE(2024,1,1),DATE(2024,1,5),H1:H2)", d), .number(3), "lễ theo vùng: trừ 2 ngày")
        XCTAssertEqual(calc("NETWORKDAYS(DATE(2024,1,1),DATE(2024,1,5),H3:H4)", d), .number(5), "lễ là chữ/rỗng: bỏ qua")
        // WORKDAY — golden: WORKDAY(D1,10)=45014
        XCTAssertEqual(calc("WORKDAY(D1,10)", d), .number(45014), "golden batch13")
        XCTAssertEqual(calc("WORKDAY(D1,0)", d), .number(45000), "days = 0: giữ nguyên start")
        XCTAssertEqual(calc("WORKDAY(D1,-1)", d), .number(44999), "lùi 1 ngày làm việc")
        XCTAssertEqual(calc("WORKDAY(DATE(2024,1,6),1)"), .number(45299), "Thứ Bảy +1 = Thứ Hai 2024-01-08")
        XCTAssertEqual(calc("WORKDAY(DATE(2024,1,6),0)"), .number(45297), "Thứ Bảy +0 = giữ nguyên Thứ Bảy")
        XCTAssertEqual(calc("WORKDAY(DATE(2024,1,1),1,DATE(2024,1,2))"), .number(45294), "bỏ qua lễ 2024-01-02")
        XCTAssertEqual(calc("WORKDAY(DATE(2024,1,1),2,H1:H2)", d), .number(45296), "lễ theo vùng: 01-01 +2 = 01-05")
        XCTAssertEqual(calc("WORKDAY(DATE(2024,1,1),10.9)"), .number(45306), "days lẻ cắt phần thập phân")
        XCTAssertEqual(calc("WORKDAY(\"không phải ngày\",1)"), err("#VALUE!"), "start không phải ngày")
        XCTAssertEqual(calc("WORKDAY(DATE(2024,1,1),\"x\")"), err("#VALUE!"), "days không phải số")
    }

    func testFinancialPmtFvPvNpvIrrRateNperIpmtPpmt() {
        // M7 lát 23: hàm tài chính. Giá trị đối chiếu tính độc lập bằng Python
        // (cùng công thức Excel); sai số cho phép 0,005 (tiền) / 1e-5 (lãi suất).
        func fin(_ formula: String, _ expected: Double, tol: Double = 0.005, cells: [String: CellValue] = [:], msg: String = "", _ file: StaticString = #filePath, _ line: UInt = #line) {
            let v = calc(formula, cells)
            guard case .number(let d) = v else {
                XCTFail("\(formula) trả \(v), mong số ≈ \(expected) \(msg)", file: file, line: line)
                return
            }
            XCTAssertEqual(d, expected, accuracy: tol, "\(formula) \(msg)", file: file, line: line)
        }
        let cash: [String: CellValue] = [
            "A1": .number(100), "A2": .number(200), "A3": .number(300), "A4": .string("chữ"),
            "B1": .number(-1000), "B2": .number(300), "B3": .number(400), "B4": .number(500),
            "C1": .number(-100), "C2": .number(110),
            "D1": .number(-100), "D2": .number(39), "D3": .number(59), "D4": .number(55), "D5": .number(20),
            "E1": .number(100), "E2": .number(200),
        ]
        // PMT — trả góp 10.000 trong 12 tháng, 8%/năm
        fin("PMT(0.08/12,12,10000)", -869.88)
        fin("PMT(0.1,10,100000)", -16274.54)
        fin("PMT(0,10,1000)", -100)
        fin("PMT(0.1,10,100000,0,1)", -14795.04, msg: "type = 1: trả đầu kỳ")
        fin("PMT(0.1,10,1000,0,)", -162.75, msg: "type trống -> 0")
        XCTAssertEqual(calc("PMT(0.1,0,1000)"), err("#NUM!"), "nper = 0")
        XCTAssertEqual(calc("PMT(-1,10,1000)"), err("#NUM!"), "rate = -1")
        XCTAssertEqual(calc("PMT(0.1,10,1000,0,2)"), err("#NUM!"), "type ngoài miền")
        XCTAssertEqual(calc("PMT(\"x\",10,1000)"), err("#VALUE!"), "rate không phải số")
        // FV
        fin("FV(0.05,10,-100,-1000)", 2886.68)
        fin("FV(0,10,-100)", 1000)
        fin("FV(0.05,10,-100)", 1257.79, "pv mặc định 0")
        XCTAssertEqual(calc("FV(-1,10,-100)"), err("#NUM!"), "rate = -1")
        // PV
        fin("PV(0.08,20,-1000)", 9818.15)
        fin("PV(0,10,-100)", 1000)
        fin("PV(0.1,10,-16274.54)", 100000, tol: 0.05, msg: "nghịch đảo PMT (PMT đã làm tròn 2 chữ số)")
        // NPV
        fin("NPV(0.1,100,200,300)", 481.59)
        fin("NPV(0.1,A1:A3)", 481.59, cells: cash, msg: "vùng")
        fin("NPV(0.1,A1:A4)", 481.59, cells: cash, msg: "chữ trong vùng bị bỏ qua")
        fin("NPV(0.1,-1000,300,400,500)", -19.12)
        XCTAssertEqual(calc("NPV(-1,100)"), err("#DIV/0!"), "rate = -1")
        XCTAssertEqual(calc("NPV(0.1,\"x\")"), err("#VALUE!"), "giá trị trực tiếp không phải số")
        // IRR
        fin("IRR(B1:B4)", 0.088963, tol: 0.00001, cells: cash)
        fin("IRR(B1:B4,0.5)", 0.088963, tol: 0.00001, cells: cash, msg: "guess khác vẫn cùng nghiệm")
        fin("IRR(C1:C2)", 0.1, tol: 0.000001, cells: cash, msg: "IRR(-100,110) = 10%")
        fin("IRR(D1:D5)", 0.280948, tol: 0.00001, cells: cash)
        XCTAssertEqual(calc("IRR(E1:E2)", cash), err("#NUM!"), "toàn dương: không có nghiệm")
        XCTAssertEqual(calc("IRR(B1)", cash), err("#NUM!"), "một giá trị")
        // RATE
        fin("RATE(12,-100,1000)", 0.029229, tol: 0.00001)
        fin("RATE(10,-16274.54,100000)", 0.1, tol: 0.00001, msg: "nghịch đảo PMT")
        fin("RATE(12,-100,1000,0,0,0.5)", 0.029229, tol: 0.00001, msg: "guess khác vẫn cùng nghiệm")
        XCTAssertEqual(calc("RATE(0,-100,1000)"), err("#NUM!"), "nper = 0")
        // NPER
        fin("NPER(0.1,-200,1000)", 7.27)
        fin("NPER(0,-100,1000)", 10)
        fin("NPER(0.05/12,-200,10000)", 56.18)
        XCTAssertEqual(calc("NPER(0.1,-100,1000)"), err("#NUM!"), "trả đúng bằng lãi: không bao giờ hết nợ")
        XCTAssertEqual(calc("NPER(0,0,1000)"), err("#NUM!"), "rate = 0, pmt = 0")
        // IPMT / PPMT — khoản vay 1.000, 10%/năm, 3 kỳ: PMT = -402,11
        fin("IPMT(0.1,1,3,1000)", -100)
        fin("IPMT(0.1,2,3,1000)", -69.79)
        fin("IPMT(0.1,3,3,1000)", -36.56)
        fin("IPMT(0,1,3,1000)", 0, msg: "rate = 0: không có lãi")
        XCTAssertEqual(calc("IPMT(0.1,0,3,1000)"), err("#NUM!"), "per = 0")
        XCTAssertEqual(calc("IPMT(0.1,4,3,1000)"), err("#NUM!"), "per > nper")
        fin("PPMT(0.1,1,3,1000)", -302.11)
        fin("PPMT(0.1,2,3,1000)", -332.33)
        fin("PPMT(0.1,3,3,1000)", -365.56)
        fin("PPMT(0.1,2,3,1000)+IPMT(0.1,2,3,1000)", -402.11, msg: "gốc + lãi = PMT")
    }

    func testEmptyArguments() {
        XCTAssertEqual(calc("SUM(1,,2)"), .number(3), "tham số trống ở giữa bị bỏ qua như Excel")
        XCTAssertEqual(calc("SUM(,1,2)"), .number(3), "tham số trống ở đầu")
        XCTAssertEqual(calc("IF(FALSE,,7)"), .number(7), "nhánh không chọn không bị ảnh hưởng")
        let d: [String: CellValue] = ["A1": .number(1), "B1": .number(10)]
        // M7 lát 348: if_not_found BỎ TRỐNG (`,,`) = không cung cấp → #N/A
        // như khi không có đối số này (Microsoft: "if [if_not_found] is
        // missing, #N/A is returned"; LO 24.8+ cũng vậy). Test này trước
        // đây khóa nhầm thành 0 (snapshot L8). Ô trống thật làm
        // if_not_found (tham chiếu tới ô trống C1) vẫn → 0 như Excel.
        XCTAssertEqual(calc("XLOOKUP(9,A1:A1,B1:B1,,0)", d), err("#N/A"), "if_not_found bo trong -> #N/A khi khong khop (lat 348)")
        XCTAssertEqual(calc("XLOOKUP(9,A1:A1,B1:B1,C1,0)", d), .number(0), "if_not_found la o trong -> 0 khi khong khop (lat 348)")
    }

    func testLet() {
        XCTAssertEqual(calc("LET(x,5,x*2)"), .number(10), "gán một biến")
        XCTAssertEqual(calc("LET(x,5,y,x+3,y*2)"), .number(16), "biến sau dùng biến trước")
        XCTAssertEqual(calc("LET(X,5,x+1)"), .number(6), "tên không phân biệt hoa thường")
        XCTAssertEqual(calc("LET(x,2,LET(x,3,x))"), .number(3), "LET lồng: biến trong che biến ngoài")
        XCTAssertEqual(calc("LET(a,A1,a+B1)", data), .number(11), "giá trị từ ô")
        XCTAssertEqual(calc("LET(x,1/0,x)"), err("#DIV/0!"), "lỗi trong giá trị lan ra")
        XCTAssertEqual(calc("LET(x,5)"), err("#VALUE!"), "thiếu biểu thức cuối")
        XCTAssertEqual(calc("LET(1,2,3)"), err("#VALUE!"), "tên biến không phải định danh")
        XCTAssertEqual(calc("LET(x,5,y)"), err("#NAME?"), "dùng biến chưa gán")
    }

    func testWholeColumnAndRowRefs() {
        XCTAssertEqual(calc("SUM(A:A)", data), .number(6), "cả cột A: 1+2+3, chữ/bool trong vùng bị bỏ qua")
        XCTAssertEqual(calc("SUM(1:1)", data), .number(11), "cả hàng 1: A1 + B1")
        XCTAssertEqual(calc("SUM(A:B)", data), .number(16), "hai cột A:B")
        XCTAssertEqual(calc("AVERAGE(A:A)", data), .number(2), "trung bình cả cột")
        XCTAssertEqual(calc("COUNT(A:A)", data), .number(3), "đếm số trong cả cột")
        XCTAssertEqual(calc("SUM('Dữ liệu'!B:B)", [:], other: ["B1": .number(5), "B2": .number(7)]), .number(12), "cả cột ở sheet khác")
        XCTAssertEqual(calc("SUM($A:$A)", data), .number(6), "cột tuyệt đối")
    }

    func testArrayConstants() {
        XCTAssertEqual(calc("SUM({1,2,3})"), .number(6), "tổng hằng mảng ngang")
        XCTAssertEqual(calc("SUM({1;2;3})"), .number(6), "tổng hằng mảng dọc")
        XCTAssertEqual(calc("SUMPRODUCT({1,2,3},{4,5,6})"), .number(32), "SUMPRODUCT trên hằng: 4+10+18")
        XCTAssertEqual(calc("SUMPRODUCT({1,2},{3,4})"), .number(11), "1*3+2*4")
        XCTAssertEqual(calc("{1,2;3,4}"), .number(1), "hằng 2D ở ô đơn → góc trên-trái (M7 lát 90, như SEQUENCE)")
        XCTAssertEqual(calc("{5}"), .number(5), "hằng 1x1 tự mở")
    }

    func testArrayConstantExcelSemantics() {
        // M7 lát 91 (golden-batch15-array-constants.json, Excel 2016): phần tử
        // hằng mảng xử sự như trong vùng — chữ/logic bị bỏ qua, không ép số.
        XCTAssertEqual(calc("SUM({1,\"x\",TRUE})"), .number(1), "SUM bỏ chữ/logic trong hằng mảng")
        XCTAssertEqual(calc("COUNT({1,\"a\",TRUE,\"\"})"), .number(1), "COUNT chỉ đếm số")
        XCTAssertEqual(calc("COUNT({1,2,3}>1)"), .number(0), "COUNT không đếm logic từ so sánh mảng")
        XCTAssertEqual(calc("AVERAGE({1,\"x\"})"), .number(1), "AVERAGE bỏ chữ trong hằng mảng")
        XCTAssertEqual(calc("MAX({1,\"x\",TRUE})"), .number(1), "MAX bỏ chữ/logic trong hằng mảng")
        // Đối số trực tiếp vẫn ép số như cũ (không đổi).
        XCTAssertEqual(calc("SUM(\"5\")"), .number(5), "chuỗi số trực tiếp vẫn ép")
        XCTAssertEqual(calc("SUM(TRUE)"), .number(1), "logic trực tiếp vẫn ép")
        XCTAssertEqual(calc("COUNT(TRUE)"), .number(1), "COUNT(TRUE) trực tiếp = 1")
        XCTAssertEqual(calc("COUNT(\"5\")"), .number(1), "COUNT(\"5\") trực tiếp = 1")
        // Họ *IF(S) và RANK đòi vùng thật — hằng mảng → #VALUE!.
        XCTAssertEqual(calc("COUNTIF({1,2,2,3},2)"), err("#VALUE!"), "COUNTIF không nhận hằng mảng")
        XCTAssertEqual(calc("COUNTIF({1,2,2,3},\">1\")"), err("#VALUE!"))
        XCTAssertEqual(calc("SUMIF({1,2,3},\">1\")"), err("#VALUE!"), "SUMIF không nhận hằng mảng")
        XCTAssertEqual(calc("SUMIF({1,2,3},\">1\",{10,20,30})"), err("#VALUE!"), "vùng cộng cũng phải là vùng")
        XCTAssertEqual(calc("COUNTIFS({1,2,3},\">1\")"), err("#VALUE!"), "COUNTIFS không nhận hằng mảng")
        XCTAssertEqual(calc("AVERAGEIF({1,2,3},\">1\")"), err("#VALUE!"), "AVERAGEIF không nhận hằng mảng")
        XCTAssertEqual(calc("RANK(2,{3,2,1})"), err("#VALUE!"), "RANK không nhận hằng mảng")
        XCTAssertEqual(calc("RANK.AVG(2,{3,2,1})"), err("#VALUE!"), "RANK.AVG không nhận hằng mảng")
        // Vùng thật vẫn chạy như cũ.
        XCTAssertEqual(calc("COUNTIF(A1:A3,2)", ["A1": .number(1), "A2": .number(2), "A3": .number(2)]), .number(2))
        XCTAssertEqual(calc("RANK(2,A1:A3)", ["A1": .number(3), "A2": .number(2), "A3": .number(1)]), .number(2))
        // INDEX trên hằng mảng với hàng/cột 0 → cả cột/hàng (ô đơn lấy góc trên-trái).
        XCTAssertEqual(calc("INDEX({1,2;3,4},0,2)"), .number(2), "cột 2 của hằng 2D: [2,4] → 2")
        XCTAssertEqual(calc("INDEX({1,2;3,4},2,0)"), .number(3), "hàng 2 của hằng 2D: [3,4] → 3")
        XCTAssertEqual(calc("INDEX({1,2;3,4},0,0)"), .number(1), "cả hằng 2D → góc trên-trái")
        XCTAssertEqual(calc("SUM(INDEX({1,2;3,4},0,2))"), .number(6), "SUM cả cột 2: 2+4")
        XCTAssertEqual(calc("SUM(INDEX({1,2;3,4},2,0))"), .number(7), "SUM cả hàng 2: 3+4")
        XCTAssertEqual(calc("INDEX({10,20,30},1,3)"), .number(30), "vector ngang: hàng 1, cột 3")
    }

    func testScalarTextLiftsOverArrays() {
        // M7 lát 92 (Excel 365): hàm vô hướng văn bản nâng theo từng phần tử
        // trên hằng mảng / mảng trả về — không lấy phần tử đầu như trước.
        XCTAssertEqual(calc("INDEX(UPPER({\"a\",\"b\"}),2)"), .string("B"), "UPPER nâng từng phần tử")
        XCTAssertEqual(calc("INDEX(LOWER({\"A\",\"B\"}),1)"), .string("a"))
        XCTAssertEqual(calc("SUM(LEN({\"ab\",\"cde\"}))"), .number(5), "LEN nâng: 2+3")
        XCTAssertEqual(calc("SUM(LEN({\"ab\",\"cd\";\"e\",\"fgh\"}))"), .number(8), "LEN nâng trên hằng 2D: 2+2+1+3")
        XCTAssertEqual(calc("INDEX(PROPER({\"john doe\",\"MARY\"}),2)"), .string("Mary"))
        XCTAssertEqual(calc("INDEX(TRIM({\"  a  \",\"b \"}),1)"), .string("a"))
        XCTAssertEqual(calc("INDEX(T({\"a\",1}),2)"), .string(""), "T nâng: số → \"\"")
        XCTAssertEqual(calc("INDEX(T({\"a\",1}),1)"), .string("a"))
        XCTAssertEqual(calc("INDEX(CHAR({65,66}),2)"), .string("B"))
        XCTAssertEqual(calc("SUM(CODE({\"A\",\"B\"}))"), .number(131), "CODE nâng: 65+66")
        XCTAssertEqual(calc("INDEX(ENCODEURL({\"a b\",\"c\"}),1)"), .string("a%20b"))
        XCTAssertEqual(calc("INDEX(ASC({\"ａｂｃ\",\"１２３\"}),1)"), .string("abc"), "ASC nâng: toàn giác → bán giác")
        XCTAssertEqual(calc("INDEX(LENB({\"a\",\"ab\"}),2)"), .number(2))
        // Hai đối số: đối số vô hướng phát theo, mảng phát theo từng phần tử.
        XCTAssertEqual(calc("INDEX(LEFT({\"abc\",\"de\"},2),2)"), .string("de"))
        XCTAssertEqual(calc("INDEX(RIGHT({\"abc\",\"de\"},1),1)"), .string("c"))
        XCTAssertEqual(calc("INDEX(REPT({\"a\",\"b\"},2),2)"), .string("bb"))
        XCTAssertEqual(calc("INDEX(LEFT({\"abc\",\"def\"},{1,2}),2)"), .string("de"), "cả hai đối số đều là mảng cùng kích thước")
        XCTAssertEqual(calc("INDEX(EXACT({\"a\",\"A\"},{\"a\",\"a\"}),1)"), .bool(true))
        XCTAssertEqual(calc("INDEX(EXACT({\"a\",\"A\"},{\"a\",\"a\"}),2)"), .bool(false))
        XCTAssertEqual(calc("INDEX(FIND(\"a\",{\"xay\",\"zzz\"}),1)"), .number(2), "FIND nâng đối số thứ hai")
        XCTAssertEqual(calc("INDEX(SEARCH({\"a\",\"b\"},\"xayb\"),1)"), .number(2), "SEARCH nâng đối số thứ nhất")
        // Ba đối số trở lên.
        XCTAssertEqual(calc("INDEX(MID({\"abcdef\",\"xy\"},2,2),1)"), .string("bc"))
        XCTAssertEqual(calc("INDEX(SUBSTITUTE({\"aaa\",\"bbb\"},\"a\",\"x\"),1)"), .string("xxx"))
        XCTAssertEqual(calc("INDEX(REPLACE({\"abc\",\"def\"},2,1,\"X\"),2)"), .string("dXf"))
        XCTAssertEqual(calc("INDEX(TEXT({1,2},\"0\"),2)"), .string("2"))
        XCTAssertEqual(calc("INDEX(DOLLAR({1.5,2},0),2)"), .string("$2"))
        XCTAssertEqual(calc("INDEX(FIXED({1234.5,6},1),1)"), .string("1,234.5"))
        XCTAssertEqual(calc("SUM(NUMBERVALUE({\"1,234\",\"5.5\"}))"), .number(1239.5))
        XCTAssertEqual(calc("INDEX(TEXTBEFORE({\"a-b\",\"c-d\"},\"-\"),2)"), .string("c"))
        // Mảng trả về từ hàm khác cũng nâng (không chỉ hằng mảng).
        XCTAssertEqual(calc("SUM(LEN(TEXTSPLIT(\"ab,cd\",\",\")))"), .number(4), "LEN trên TEXTSPLIT")
        XCTAssertEqual(calc("INDEX(UPPER(TEXTSPLIT(\"a,b\",CHAR(44))),2)"), .string("B"))
        // Lỗi trong phần tử đi qua nguyên vẹn tại phần tử đó.
        XCTAssertEqual(calc("INDEX(UPPER(IF({TRUE,FALSE},\"a\",NA())),2)"), err("#N/A"))
        XCTAssertEqual(calc("INDEX(UPPER(IF({TRUE,FALSE},\"a\",NA())),1)"), .string("A"))
        // Kích thước mảng không khớp → #VALUE! toàn bộ.
        XCTAssertEqual(calc("LEFT({\"a\",\"b\"},{\"x\";\"y\";\"z\"})"), err("#VALUE!"), "1×2 với 3×1 → #VALUE!")
        // Mảng 1×1 phát theo toàn bộ.
        XCTAssertEqual(calc("INDEX(LEFT({\"abc\",\"def\"},{\"x\"}),1)"), err("#VALUE!"), "đối số số không phải số → #VALUE! từng phần tử")
        // Vùng tham chiếu KHÔNG nâng — giữ giao nhau ngầm như cũ.
        XCTAssertEqual(calc("UPPER(A1:A2)", ["A1": .string("a"), "A2": .string("b")]), err("#VALUE!"), "vùng nhiều ô vẫn #VALUE!")
        XCTAssertEqual(calc("SUM(LEN(A1:A2))", ["A1": .string("ab"), "A2": .string("cde")]), .number(5), "lat 428 sua khoa cu: SUM ep mang nhu Excel — LEN nang theo o trong SUM (2+3)")
        // Vô hướng giữ nguyên hành vi cũ.
        XCTAssertEqual(calc("UPPER(\"a\")"), .string("A"))
        XCTAssertEqual(calc("LEN(\"abc\")"), .number(3))
        XCTAssertEqual(calc("TEXT(1,\"0\")"), .string("1"))
    }

    func testScalarMathLiftsOverArrays() {
        // M7 lát 93 (Excel 365): hàm vô hướng toán học nâng theo từng phần tử
        // trên hằng mảng / mảng trả về — không lấy phần tử đầu như trước.
        // Một đối số.
        XCTAssertEqual(calc("SUM(ABS({-1,2,-3}))"), .number(6), "ABS nâng: 1+2+3")
        XCTAssertEqual(calc("INDEX(SQRT({4,9}),2)"), .number(3))
        XCTAssertEqual(calc("SUM(SQRT({4,9}))"), .number(5), "SQRT nâng: 2+3")
        XCTAssertEqual(calc("INDEX(EXP({0,1}),1)"), .number(1))
        XCTAssertCalcEqual(calc("INDEX(EXP({0,1}),2)"), .number(2.718281828459045))
        XCTAssertCalcEqual(calc("INDEX(LN({1,10}),2)"), .number(2.302585092994046))
        XCTAssertEqual(calc("INDEX(LOG10({100,1000}),2)"), .number(3))
        XCTAssertCalcEqual(calc("INDEX(SIN({0,1.5707963267948966}),1)"), .number(0))
        XCTAssertCalcEqual(calc("INDEX(SIN({0,1.5707963267948966}),2)"), .number(1), "SIN(π/2) = 1 (literal π/2 cắt 15 chữ số vẫn sin = 1)")
        XCTAssertCalcEqual(calc("INDEX(COS({0,1.5707963267948966}),1)"), .number(1))
        XCTAssertEqual(calc("INDEX(SQRTPI({1,4}),1)"), .number(1.7724538509055159))
        XCTAssertEqual(calc("INDEX(DEGREES({0,1}),2)"), .number(57.29577951308232))
        XCTAssertEqual(calc("INDEX(RADIANS({180,90}),1)"), .number(3.141592653589793))
        XCTAssertEqual(calc("SUM(INT({1.9,2.1}))"), .number(3), "INT nâng: 1+2")
        XCTAssertEqual(calc("INDEX(SIGN({-2,0,5}),3)"), .number(1))
        XCTAssertEqual(calc("INDEX(TRUNC({1.9,2.9},0),2)"), .number(2))
        XCTAssertEqual(calc("INDEX(FACT({3,4}),2)"), .number(24))
        XCTAssertEqual(calc("INDEX(EVEN({1,3}),2)"), .number(4))
        XCTAssertEqual(calc("INDEX(ODD({2,4}),2)"), .number(5))
        XCTAssertEqual(calc("INDEX(ROMAN({4,9}),1)"), .string("IV"))
        XCTAssertEqual(calc("INDEX(ARABIC({\"IV\",\"IX\"}),2)"), .number(9))
        XCTAssertEqual(calc("INDEX(BIN2DEC({\"101\",\"111\"}),2)"), .number(7))
        XCTAssertEqual(calc("INDEX(IMREAL({\"1+2i\",\"3+4i\"}),2)"), .number(3))
        XCTAssertEqual(calc("INDEX(IMABS({\"3+4i\",\"5+12i\"}),1)"), .number(5))
        XCTAssertEqual(calc("INDEX(ERF({0,1}),1)"), .number(0))
        // Hai đối số: đối số vô hướng phát theo, mảng phát theo từng phần tử.
        XCTAssertEqual(calc("INDEX(ROUND({1.234,2.567},2),2)"), .number(2.57))
        XCTAssertEqual(calc("INDEX(ROUNDUP({1.11,2.22},1),2)"), .number(2.3))
        XCTAssertEqual(calc("INDEX(ROUNDDOWN({1.99,2.99},1),1)"), .number(1.9))
        XCTAssertEqual(calc("INDEX(MOD({10,20},3),2)"), .number(2))
        XCTAssertEqual(calc("INDEX(POWER({2,3},2),2)"), .number(9))
        XCTAssertEqual(calc("INDEX(POWER(2,{1,2}),2)"), .number(4), "POWER nâng đối số thứ hai")
        XCTAssertEqual(calc("INDEX(QUOTIENT({10,20},3),2)"), .number(6))
        XCTAssertEqual(calc("INDEX(LOG({100,1000},10),1)"), .number(2))
        XCTAssertEqual(calc("INDEX(LOG({8,27},2),1)"), .number(3))
        XCTAssertCalcEqual(calc("INDEX(ATAN2({0,1},{1,0}),1)"), .number(1.5707963267948966))
        XCTAssertEqual(calc("INDEX(MROUND({5,12},5),2)"), .number(10))
        XCTAssertEqual(calc("INDEX(CEILING.MATH({1.2,2.3},1),2)"), .number(3))
        XCTAssertEqual(calc("INDEX(FLOOR({1.9,2.9},1),1)"), .number(1))
        XCTAssertEqual(calc("INDEX(COMBIN({5,6},2),2)"), .number(15))
        XCTAssertEqual(calc("INDEX(BITAND({6,5},3),1)"), .number(2))
        XCTAssertEqual(calc("INDEX(BITAND({6,5},3),2)"), .number(1))
        XCTAssertEqual(calc("INDEX(DELTA({1,2},1),2)"), .number(0))
        XCTAssertEqual(calc("INDEX(GESTEP({-1,2},0),2)"), .number(1))
        XCTAssertEqual(calc("INDEX(BASE({10,255},16),2)"), .string("FF"))
        XCTAssertEqual(calc("INDEX(DECIMAL({\"FF\",\"101\"},16),2)"), .number(257))
        XCTAssertEqual(calc("INDEX(COMPLEX({1,2},{3,4}),2)"), .string("2+4i"))
        // Ba đối số.
        XCTAssertEqual(calc("INDEX(CONVERT({1,2},\"m\",\"cm\"),2)"), .number(200))
        XCTAssertEqual(calc("INDEX(CEILING({1.2,2.3},1),2)"), .number(3))
        // Mảng trả về từ hàm khác cũng nâng (không chỉ hằng mảng).
        XCTAssertEqual(calc("SUM(ABS(IF({TRUE,FALSE},-1,2)))"), .number(3), "ABS trên IF trả mảng")
        // Lỗi trong phần tử đi qua nguyên vẹn tại phần tử đó.
        XCTAssertEqual(calc("INDEX(SQRT({-1,4}),1)"), err("#NUM!"))
        XCTAssertEqual(calc("INDEX(SQRT({-1,4}),2)"), .number(2))
        XCTAssertEqual(calc("INDEX(ABS(IF({TRUE,FALSE},1,NA())),2)"), err("#N/A"))
        XCTAssertEqual(calc("INDEX(ROUND({\"x\",1.5},0),1)"), err("#VALUE!"), "phần tử không phải số → #VALUE! tại phần tử")
        // Kích thước mảng không khớp → #VALUE! toàn bộ.
        XCTAssertEqual(calc("ROUND({1.1,2.2},{1;2;3})"), err("#VALUE!"), "1×2 với 3×1 → #VALUE!")
        // Mảng 1×1 phát theo toàn bộ.
        XCTAssertEqual(calc("INDEX(POWER({2,3},{2}),2)"), .number(9), "đối số 1×1 phát theo")
        // Vùng tham chiếu KHÔNG nâng — giữ giao nhau ngầm như cũ.
        XCTAssertEqual(calc("SQRT(A1:A2)", ["A1": .number(4), "A2": .number(9)]), err("#VALUE!"), "vùng nhiều ô vẫn #VALUE!")
        XCTAssertEqual(calc("SUM(ABS(A1:A2))", ["A1": .number(-1), "A2": .number(2)]), .number(3), "lat 428 sua khoa cu: SUM ep mang nhu Excel — ABS nang theo o trong SUM (1+2); o thuong SQRT(A1:A2) o tren van #VALUE!")
        // Vô hướng giữ nguyên hành vi cũ.
        XCTAssertEqual(calc("ABS(-3)"), .number(3))
        XCTAssertEqual(calc("ROUND(1.234,2)"), .number(1.23))
        XCTAssertEqual(calc("SQRT(16)"), .number(4))
        XCTAssertEqual(calc("POWER(2,10)"), .number(1024))
    }

    func testScalarStatDistLiftsOverArrays() {
        // M7 lát 94 (Excel 365): hàm vô hướng thống kê/phân phối nâng theo
        // từng phần tử trên hằng mảng / mảng trả về. Giá trị đối chiếu tính
        // độc lập bằng Python (math/statistics) và các test vô hướng đã có
        // (Slice2 / ContinuousDist / LognormGammaBeta); dung sai 1e-9 cho
        // giá trị siêu việt, bằng chính xác cho phân số nhị phân.
        func near(_ formula: String, _ expected: Double, _ message: String = "") {
            let v = calc(formula)
            guard case .number(let d) = v else {
                XCTFail("\(formula) không phải số, nhận \(v)"); return
            }
            XCTAssertEqual(d, expected, accuracy: 1e-9, "\(formula) \(message)")
        }
        // Một đối số mảng: phân phối rời rạc. (BINOM/NEGBINOM tính qua
        // lgamma nên lệch ~1e-16 so với phân số nhị phân — so bằng near.)
        near("SUM(BINOM.DIST({3,4},10,0.5,FALSE))", 0.322265625, "0.1171875+0.205078125")
        near("INDEX(BINOM.DIST({3,5},10,0.5,TRUE),2)", 0.623046875)
        near("INDEX(BINOM.DIST.RANGE(10,0.5,{3,5}),2)", 0.24609375)
        XCTAssertEqual(calc("INDEX(BINOM.INV(10,0.5,{0.5,0.95}),2)"), .number(8))
        near("INDEX(POISSON.DIST({3,5},5,FALSE),1)", 0.14037389581428056)
        near("INDEX(POISSON.DIST({3,5},5,TRUE),2)", 0.6159606548330632, "CDF tới 5 với λ=5 — Python độc lập: 0.6159606548330632")
        near("INDEX(HYPGEOM.DIST({2,0},5,10,20,FALSE),1)", 0.348297213622291)
        near("INDEX(HYPGEOM.DIST({2,5},5,10,20,FALSE),2)", 0.0162538699690402)
        near("INDEX(NEGBINOM.DIST({3,0},5,0.5,FALSE),1)", 0.13671875)
        near("INDEX(NEGBINOM.DIST({3,0},5,0.5,FALSE),2)", 0.03125)
        // Chuẩn hóa + phân phối chuẩn.
        XCTAssertEqual(calc("INDEX(STANDARDIZE({10,0},5,2),1)"), .number(2.5))
        XCTAssertEqual(calc("INDEX(STANDARDIZE({10,0},5,2),2)"), .number(-2.5))
        XCTAssertEqual(calc("INDEX(NORM.DIST({-1,0,1},0,1,TRUE),2)"), .number(0.5))
        near("INDEX(NORM.DIST({-1,0,1},0,1,TRUE),3)", 0.8413447460685429)
        near("INDEX(NORM.DIST({0,1},0,1,FALSE),2)", 0.24197072451914337)
        XCTAssertEqual(calc("INDEX(NORM.S.DIST({0,1},TRUE),1)"), .number(0.5))
        near("INDEX(NORM.S.DIST({0,1},TRUE),2)", 0.8413447460685429)
        near("INDEX(NORM.S.INV({0.5,0.975}),2)", 1.959963984540054)
        near("INDEX(NORM.INV({0.5,0.975},0,1),2)", 1.959963984540054)
        // t / chi-square / F.
        XCTAssertEqual(calc("INDEX(T.DIST({0,1},10,TRUE),1)"), .number(0.5))
        near("INDEX(T.DIST({0,1},10,TRUE),2)", 0.82955343384897)
        XCTAssertEqual(calc("INDEX(T.DIST.2T({0,1},10),1)"), .number(1))
        XCTAssertEqual(calc("INDEX(T.DIST.RT({0,1},10),1)"), .number(0.5))
        XCTAssertEqual(calc("INDEX(T.INV({0.5,0.9},10),1)"), .number(0))
        near("INDEX(T.INV(T.DIST({1.7,2.0},8,TRUE),8),1)", 1.7, "đi-về qua mảng")
        XCTAssertEqual(calc("INDEX(CHISQ.DIST({0,5},10,TRUE),1)"), .number(0))
        near("INDEX(CHISQ.DIST({0,5},10,TRUE),2)", 0.10882198108584877)
        XCTAssertEqual(calc("INDEX(CHISQ.DIST.RT({0,5},10),1)"), .number(1))
        near("INDEX(CHISQ.INV(CHISQ.DIST({7,10},9,TRUE),9),1)", 7, "đi-về qua mảng")
        XCTAssertEqual(calc("INDEX(F.DIST({0,1},5,10,TRUE),1)"), .number(0))
        XCTAssertEqual(calc("INDEX(F.DIST.RT({0,1},5,10),1)"), .number(1))
        near("INDEX(F.INV(F.DIST({1,2},5,10,TRUE),5,10),2)", 2, "đi-về qua mảng")
        // Mũ / log-chuẩn / gamma / beta / Weibull.
        XCTAssertEqual(calc("INDEX(EXPON.DIST({0,1},1,TRUE),1)"), .number(0))
        near("INDEX(EXPON.DIST({0,1},1,TRUE),2)", 0.6321205588285577)
        near("INDEX(EXPON.DIST({0,1},1,FALSE),2)", 0.36787944117144233)
        XCTAssertEqual(calc("INDEX(LOGNORM.DIST({1,2},0,1,TRUE),1)"), .number(0.5))
        near("INDEX(LOGNORM.DIST({1,2},0,1,TRUE),2)", 0.7558914042144173)
        near("INDEX(LOGNORM.DIST({1,2},0,1,FALSE),1)", 0.3989422804014327)
        near("INDEX(LOGNORM.INV({0.5,0.7558914042144173},0,1),2)", 2, "đi-về")
        XCTAssertEqual(calc("INDEX(GAMMA.DIST({0,2},3,2,TRUE),1)"), .number(0))
        near("INDEX(GAMMA.DIST({0,2},3,2,TRUE),2)", 0.08030139707139418)
        near("INDEX(GAMMA.DIST({0,2},3,2,FALSE),2)", 0.09196986029286058)
        near("INDEX(GAMMA.INV(GAMMA.DIST({2,5},3,2,TRUE),3,2),2)", 5, "đi-về qua mảng")
        XCTAssertEqual(calc("INDEX(BETA.DIST({0,0.5},2,2,TRUE),1)"), .number(0))
        near("INDEX(BETA.DIST({0,0.5},2,2,TRUE),2)", 0.5, "đối xứng 2,2: CDF(0.5)=0.5; engine 0.5000000000000002, lệch 1 ulp")
        near("INDEX(BETA.INV(BETA.DIST({0.25,0.75},2,3,TRUE),2,3),2)", 0.75, "đi-về qua mảng")
        XCTAssertEqual(calc("INDEX(WEIBULL.DIST({0,1},1,1,TRUE),1)"), .number(0))
        near("INDEX(WEIBULL.DIST({0,1},1,1,FALSE),2)", 0.36787944117144233)
        // Tên tương thích cũ + hàm 1 đối số.
        near("INDEX(NORMDIST({0,1},0,1,TRUE),2)", 0.8413447460685429)
        near("INDEX(NORMSDIST({0,1}),2)", 0.8413447460685429)
        XCTAssertEqual(calc("INDEX(TDIST({0,1},10,2),1)"), .number(1))
        XCTAssertEqual(calc("INDEX(CHIDIST({0,5},10),1)"), .number(1))
        XCTAssertEqual(calc("INDEX(FDIST({0,1},5,10),1)"), .number(1))
        near("INDEX(BINOMDIST({3,5},10,0.5,FALSE),1)", 0.1171875)
        near("INDEX(POISSON({3,5},5,FALSE),1)", 0.14037389581428056)
        near("INDEX(PHI({0,1}),1)", 0.3989422804014327)
        XCTAssertEqual(calc("INDEX(GAUSS({0,1}),1)"), .number(0))
        near("INDEX(GAUSS({0,1}),2)", 0.3413447460685429)
        near("INDEX(FISHER({0,0.5}),2)", 0.5493061443340548)
        near("INDEX(FISHERINV({0,0.5493061443340548}),2)", 0.5)
        XCTAssertEqual(calc("INDEX(GAMMA({1,5}),2)"), .number(24))
        near("INDEX(GAMMA({0.5,1}),1)", 1.7724538509055159)
        XCTAssertEqual(calc("INDEX(GAMMALN({1,2}),1)"), .number(0))
        XCTAssertEqual(calc("INDEX(GAMMALN({1,2}),2)"), .number(0))
        near("INDEX(CONFIDENCE.NORM({0.05,0.1},1,100),1)", 0.19599639845400535)
        near("INDEX(CONFIDENCE({0.05,0.1},1,100),2)", 0.16448536269514722)
        // Mảng 1×1 phát theo + mảng trả về từ hàm khác.
        XCTAssertEqual(calc("INDEX(NORM.DIST({-1,0,1},{0},1,TRUE),2)"), .number(0.5), "đối số 1×1 phát theo")
        near("INDEX(BINOM.DIST({3,4},{10},0.5,FALSE),2)", 0.205078125)
        near("SUM(NORM.S.DIST(IF({TRUE,FALSE},0,1),TRUE))", 1.3413447460685429, "NORM.S.DIST trên IF trả mảng")
        // Lỗi trong phần tử đi qua nguyên vẹn tại phần tử đó.
        XCTAssertEqual(calc("INDEX(POISSON.DIST({3,-1},5,FALSE),2)"), err("#NUM!"), "x < 0 → #NUM! tại phần tử")
        near("INDEX(POISSON.DIST({3,-1},5,FALSE),1)", 0.14037389581428056)
        XCTAssertEqual(calc("INDEX(NORM.DIST({0,1},0,0,TRUE),1)"), err("#NUM!"), "sd = 0 → #NUM!")
        // Kích thước mảng không khớp → #VALUE! toàn bộ.
        XCTAssertEqual(calc("BINOM.DIST({3,4},10,{0.5;0.6;0.7},FALSE)"), err("#VALUE!"), "1×2 với 3×1 → #VALUE!")
        // Vùng tham chiếu KHÔNG nâng — giữ giao nhau ngầm như cũ.
        XCTAssertEqual(calc("NORM.DIST(A1:A2,0,1,TRUE)", ["A1": .number(0), "A2": .number(1)]), err("#VALUE!"), "vùng nhiều ô vẫn #VALUE!")
        // Vô hướng giữ nguyên hành vi cũ.
        near("BINOM.DIST(3,10,0.5,FALSE)", 0.1171875)
        XCTAssertEqual(calc("NORM.DIST(0,0,1,TRUE)"), .number(0.5))
        near("T.DIST(1,10,TRUE)", 0.82955343384897)
    }

    func testScalarInfoDateLiftsOverArrays() {
        // M7 lát 95 (Excel 365): hàm vô hướng IS*/thông tin + ngày-giờ nâng theo
        // từng phần tử trên hằng mảng / mảng trả về. Serial ngày đối chiếu độc lập
        // bằng Python (datetime, gốc 1899-12-30): 2024-01-01=45292, 2024-06-15=45458,
        // 2025-01-01=45658, 2024-02-01=45323, 2024-04-01=45383, 2024-02-29=45351,
        // 2024-03-31=45382, 2025-02-15=45703. Hằng mảng chỉ chứa hằng số nên lỗi
        // viết dạng literal (#DIV/0!, #N/A), không viết 1/0 hay NA().
        func near(_ formula: String, _ expected: Double, _ message: String = "") {
            let v = calc(formula)
            guard case .number(let d) = v else {
                XCTFail("\(formula) không phải số, nhận \(v)"); return
            }
            XCTAssertEqual(d, expected, accuracy: 1e-9, "\(formula) \(message)")
        }
        // IS* / thông tin: kiểm tra loại theo từng phần tử.
        XCTAssertEqual(calc("INDEX(ISNUMBER({1,\"a\"}),1)"), .bool(true))
        XCTAssertEqual(calc("INDEX(ISNUMBER({1,\"a\"}),2)"), .bool(false))
        XCTAssertEqual(calc("INDEX(ISTEXT({1,\"a\"}),2)"), .bool(true))
        XCTAssertEqual(calc("INDEX(ISLOGICAL({TRUE,1}),1)"), .bool(true))
        XCTAssertEqual(calc("INDEX(ISLOGICAL({TRUE,1}),2)"), .bool(false))
        XCTAssertEqual(calc("INDEX(ISBLANK({1,\"\"}),1)"), .bool(false), "chuỗi rỗng không phải ô trống")
        XCTAssertEqual(calc("INDEX(ISBLANK({1,\"\"}),2)"), .bool(false))
        XCTAssertEqual(calc("INDEX(ISERROR({#DIV/0!,1}),1)"), .bool(true))
        XCTAssertEqual(calc("INDEX(ISERROR({#DIV/0!,1}),2)"), .bool(false))
        XCTAssertEqual(calc("INDEX(ISERR({#DIV/0!,#N/A}),1)"), .bool(true))
        XCTAssertEqual(calc("INDEX(ISERR({#DIV/0!,#N/A}),2)"), .bool(false), "ISERR loại trừ #N/A")
        XCTAssertEqual(calc("INDEX(ISNA({#N/A,1}),1)"), .bool(true))
        XCTAssertEqual(calc("INDEX(ISNA({#N/A,1}),2)"), .bool(false))
        XCTAssertEqual(calc("INDEX(ISEVEN({2,3}),1)"), .bool(true))
        XCTAssertEqual(calc("INDEX(ISODD({2,3}),2)"), .bool(true))
        XCTAssertEqual(calc("INDEX(ISNONTEXT({1,\"a\"}),1)"), .bool(true))
        XCTAssertEqual(calc("INDEX(ISTHAIDIGIT({\"๑๒๓\",\"123\"}),1)"), .bool(true))
        XCTAssertEqual(calc("INDEX(ISTHAIDIGIT({\"๑๒๓\",\"123\"}),2)"), .bool(false))
        XCTAssertEqual(calc("INDEX(ISREF({1,2}),1)"), .bool(false), "phần tử hằng mảng không phải tham chiếu")
        XCTAssertEqual(calc("INDEX(ISFORMULA({1,2}),1)"), err("#VALUE!"), "ISFORMULA đòi tham chiếu ô")
        XCTAssertEqual(calc("INDEX(N({TRUE,\"5\"}),1)"), .number(1))
        XCTAssertEqual(calc("INDEX(N({TRUE,\"5\"}),2)"), .number(0))
        XCTAssertEqual(calc("INDEX(T({\"a\",1}),1)"), .string("a"))
        XCTAssertEqual(calc("INDEX(T({\"a\",1}),2)"), .string(""))
        XCTAssertEqual(calc("INDEX(ERROR.TYPE({#DIV/0!,#N/A}),1)"), .number(2))
        XCTAssertEqual(calc("INDEX(ERROR.TYPE({#DIV/0!,#N/A}),2)"), .number(7))
        // Trích xuất ngày-giờ.
        XCTAssertEqual(calc("INDEX(YEAR({45292,45658}),1)"), .number(2024))
        XCTAssertEqual(calc("INDEX(YEAR({45292,45658}),2)"), .number(2025))
        XCTAssertEqual(calc("INDEX(MONTH({45292,45458}),2)"), .number(6))
        XCTAssertEqual(calc("INDEX(DAY({45292,45458}),2)"), .number(15))
        XCTAssertEqual(calc("SUM(YEAR({45292,45658}))"), .number(4049))
        XCTAssertEqual(calc("INDEX(HOUR({0.5,0.75}),1)"), .number(12))
        XCTAssertEqual(calc("INDEX(HOUR({0.5,0.75}),2)"), .number(18))
        XCTAssertEqual(calc("INDEX(MINUTE({0.5208333333333334,0.5}),1)"), .number(30))
        XCTAssertEqual(calc("INDEX(SECOND(TIME({1,2},30,45)),1)"), .number(45))
        // Thứ/tuần.
        XCTAssertEqual(calc("INDEX(WEEKDAY({45292,45458}),1)"), .number(2), "1/1/2024 là Thứ hai")
        XCTAssertEqual(calc("INDEX(WEEKDAY({45292,45458}),2)"), .number(7), "15/6/2024 là Thứ bảy")
        XCTAssertEqual(calc("INDEX(WEEKDAY({45292,45458},{1,2}),2)"), .number(6), "loại 2: Thứ bảy = 6")
        XCTAssertEqual(calc("INDEX(WEEKDAY({45292},3),1)"), .number(0), "loại 3: Thứ hai = 0")
        XCTAssertEqual(calc("INDEX(WEEKNUM({45292,45458}),2)"), .number(24))
        XCTAssertEqual(calc("INDEX(WEEKNUM({45292,45458},21),2)"), .number(24))
        XCTAssertEqual(calc("INDEX(ISOWEEKNUM({45292,45458}),1)"), .number(1))
        XCTAssertEqual(calc("INDEX(ISOWEEKNUM({45292,45458}),2)"), .number(24))
        // Lịch Thái.
        XCTAssertEqual(calc("INDEX(THAIYEAR({45292,45458}),1)"), .number(2567))
        XCTAssertEqual(calc("INDEX(THAIMONTHOFYEAR({45292,45458}),2)"), .number(6))
        XCTAssertEqual(calc("INDEX(THAIDAYOFWEEK({45292,45458}),2)"), .number(7))
        // Tạo ngày/giờ từ thành phần.
        XCTAssertEqual(calc("INDEX(DATE({2024,2025},1,15),1)"), .number(45306), "2024-01-15")
        XCTAssertEqual(calc("INDEX(DATE({2024,2025},1,15),2)"), .number(45672), "2025-01-15")
        XCTAssertEqual(calc("INDEX(DATE({2024,2025},{1,2},15),2)"), .number(45703), "2025-02-15")
        near("INDEX(TIME({1,2},30,0),1)", 0.0625)
        near("INDEX(TIME({1,2},30,0),2)", 0.10416666666666667)
        // Dịch tháng / khoảng cách.
        XCTAssertEqual(calc("INDEX(EDATE(45292,{1,3}),1)"), .number(45323))
        XCTAssertEqual(calc("INDEX(EDATE(45292,{1,3}),2)"), .number(45383))
        XCTAssertEqual(calc("INDEX(EOMONTH(45292,{1,2}),1)"), .number(45351), "cuối 2/2024 nhuận")
        XCTAssertEqual(calc("INDEX(EOMONTH(45292,{1,2}),2)"), .number(45382))
        XCTAssertEqual(calc("INDEX(DATEDIF({45292,45458},45658,\"d\"),1)"), .number(366))
        XCTAssertEqual(calc("INDEX(DATEDIF({45292,45458},45658,\"d\"),2)"), .number(200))
        XCTAssertEqual(calc("INDEX(DATEDIF(45292,{45658,45458},\"m\"),2)"), .number(5))
        XCTAssertEqual(calc("INDEX(DAYS(45658,{45292,45458}),1)"), .number(366))
        XCTAssertEqual(calc("INDEX(DAYS(45658,{45292,45458}),2)"), .number(200))
        XCTAssertEqual(calc("INDEX(DAYS360({45292,45458},45658),1)"), .number(360))
        XCTAssertEqual(calc("INDEX(DAYS360({45292,45458},45658),2)"), .number(196))
        near("INDEX(YEARFRAC({45292,45458},45658,3),1)", 1.0027397260273974)
        near("INDEX(YEARFRAC({45292,45458},45658,3),2)", 0.547945205479452)
        // Chuỗi ngày/giờ → serial.
        XCTAssertEqual(calc("INDEX(DATEVALUE({\"2024-01-01\",\"2024-06-15\"}),2)"), .number(45458))
        near("INDEX(TIMEVALUE({\"12:30:00\",\"01:15:00\"}),1)", 0.5208333333333334)
        near("INDEX(TIMEVALUE({\"12:30:00\",\"01:15:00\"}),2)", 0.052083333333333336)
        // Mảng 1×1 phát theo + mảng trả về từ hàm khác + mảng 2 chiều.
        XCTAssertEqual(calc("INDEX(DATE({2024,2025},{1},15),2)"), .number(45672), "tháng 1×1 phát theo: 2025-01-15")
        near("SUM(TIME({1,2},30,0))", 0.16666666666666667, "TIME trên mảng rồi SUM")
        XCTAssertEqual(calc("INDEX(YEAR({45292;45458}),2)"), .number(2024), "mảng dọc 2×1")
        // Lỗi trong phần tử đi qua nguyên vẹn tại phần tử đó.
        XCTAssertEqual(calc("INDEX(YEAR({45292,-1}),2)"), err("#NUM!"), "serial âm → #NUM! tại phần tử")
        XCTAssertEqual(calc("INDEX(YEAR({45292,-1}),1)"), .number(2024))
        XCTAssertEqual(calc("INDEX(DATEVALUE({\"2024-01-01\",\"abc\"}),2)"), err("#VALUE!"))
        // Kích thước mảng không khớp → #VALUE! toàn bộ.
        XCTAssertEqual(calc("DATE({2024,2025},{1,2,3},15)"), err("#VALUE!"), "1×2 với 1×3 → #VALUE!")
        // Vùng tham chiếu KHÔNG nâng — giữ giao nhau ngầm như cũ.
        XCTAssertEqual(calc("YEAR(A1:A2)", ["A1": .number(45292), "A2": .number(45458)]), err("#VALUE!"), "vùng nhiều ô vẫn #VALUE!")
        // Vô hướng giữ nguyên hành vi cũ.
        XCTAssertEqual(calc("YEAR(45292)"), .number(2024))
        XCTAssertEqual(calc("ISNUMBER(1)"), .bool(true))
        XCTAssertEqual(calc("ISBLANK(A6)", ["A6": .empty]), .bool(true))
        XCTAssertEqual(calc("TYPE({1,2})"), .number(64), "TYPE không nâng — mảng trả 64 như Excel")
    }

    func testScalarFinancialLogicLiftsOverArrays() {
        // M7 lát 96 (Excel 365): hàm vô hướng tài chính + NOT nâng theo từng
        // phần tử trên hằng mảng. Giá trị kỳ vọng tính độc lập bằng Python
        // (công thức chuẩn numpy-financial / khấu hao / chiết khấu; serial
        // ngày gốc 1899-12-30: 2024-01-01=45292, 2024-04-01=45383,
        // 2024-06-15=45458, 2025-01-01=45658, 2026-01-01=46023).
        // Riêng nhóm trái phiếu/coupon kỳ lẻ/khấu hao Pháp: so sánh nâng
        // với đường vô hướng của chính engine (giá trị vô hướng đã đối
        // chiếu golden batch 7 ở các lát 56–63); phép thử ở đây là tính
        // nâng phải trùng từng phần tử, không phải tính lại giá trị.
        func near(_ formula: String, _ expected: Double, _ message: String = "") {
            let v = calc(formula)
            guard case .number(let d) = v else {
                XCTFail("\(formula) không phải số, nhận \(v)"); return
            }
            XCTAssertEqual(d, expected, accuracy: 1e-9, "\(formula) \(message)")
        }
        // Giá trị thời gian của tiền.
        near("INDEX(PMT({0.01,0.02},12,1000),1)", -88.84878867834166)
        near("INDEX(PMT({0.01,0.02},12,1000),2)", -94.55959662295143)
        near("SUM(PMT({0.01,0.02},12,1000))", -183.4083853012931)
        near("INDEX(PMT(0.01,{12,24},1000),2)", -47.073472223264666, "nper là mảng")
        near("INDEX(FV({0.01,0.02},12,-100,-1000),1)", 2395.075331451668)
        near("INDEX(FV({0.01,0.02},12,-100,-1000),2)", 2609.450767375273)
        near("INDEX(PV({0.01,0.02},12,-100),1)", 1125.5077473484637)
        near("INDEX(PV({0.01,0.02},12,-100),2)", 1057.5341220917187)
        near("INDEX(RATE(12,{-100,-200},1000),1)", 0.029228540769133532)
        near("INDEX(RATE(12,{-100,-200},1000),2)", 0.1694255085796328)
        near("INDEX(NPER({0.01,0.02},-100,1000),1)", 10.58864445942323)
        near("INDEX(NPER({0.01,0.02},-100,1000),2)", 11.268381108059234)
        near("INDEX(IPMT(0.01,{1,12},12,1000),1)", -10)
        near("INDEX(IPMT(0.01,{1,12},12,1000),2)", -0.8796909770132909)
        near("INDEX(PPMT(0.01,{1,12},12,1000),1)", -78.84878867834166)
        near("INDEX(PPMT(0.01,{1,12},12,1000),2)", -87.96909770132837)
        near("INDEX(CUMIPMT({0.01,0.02},12,1000,1,3,0),1)", -27.626651460781915)
        near("INDEX(CUMIPMT({0.01,0.02},12,1000,1,3,0),2)", -55.496600363973734)
        near("INDEX(CUMPRINC({0.01,0.02},12,1000,1,3,0),1)", -238.91971457424307)
        near("INDEX(CUMPRINC({0.01,0.02},12,1000,1,3,0),2)", -228.18218950488057)
        near("INDEX(EFFECT({0.1,0.12},4),1)", 0.10381289062499954)
        near("INDEX(EFFECT({0.1,0.12},4),2)", 0.12550881000000014)
        near("INDEX(NOMINAL({0.103812890625,0.12550881},4),1)", 0.1)
        near("INDEX(NOMINAL({0.103812890625,0.12550881},4),2)", 0.12)
        // ISPMT: công thức Excel pv*rate*(per/nper - 1) — đối chiếu golden
        // batch 5 (Excel 2016): ISPMT(0.1,1,3,8000000)=-533333.33,
        // ISPMT(0.1,0,3,8000000)=-800000, ISPMT(0.1,3,3,8000)=0.
        near("INDEX(ISPMT(0.01,{1,2},12,1000),1)", -9.166666666666666)
        near("INDEX(ISPMT(0.01,{1,2},12,1000),2)", -8.333333333333334)
        near("INDEX(PDURATION(0.05,1000,{2000,4000}),1)", 14.206699082890463)
        near("INDEX(PDURATION(0.05,1000,{2000,4000}),2)", 28.413398165780926)
        near("INDEX(RRI(10,{1000,2000},4000),1)", 0.1486983549970351)
        near("INDEX(RRI(10,{1000,2000},4000),2)", 0.07177346253629313)
        // Khấu hao + đô-la phân số.
        near("INDEX(SLN({10000,20000},1000,5),1)", 1800)
        near("INDEX(SLN({10000,20000},1000,5),2)", 3800)
        near("INDEX(SYD(10000,1000,5,{1,2}),1)", 3000)
        near("INDEX(SYD(10000,1000,5,{1,2}),2)", 2400)
        near("INDEX(DDB(10000,1000,5,{1,2}),1)", 4000)
        near("INDEX(DDB(10000,1000,5,{1,2}),2)", 2400)
        near("INDEX(DB(10000,1000,5,{1,2}),1)", 3690, "tỉ lệ làm tròn 3 chữ số thập phân")
        near("INDEX(DB(10000,1000,5,{1,2}),2)", 2328.39)
        // VDB: Excel tính trên khoảng (start, end] — đối chiếu golden batch 5:
        // VDB(2400,300,10,0,1)=480 (chỉ kỳ 1), VDB(2400,300,10,2,5)=749.568
        // (kỳ 3+4+5). VDB(10000,1000,5,1,2)=2400 (chỉ kỳ 2).
        near("INDEX(VDB(10000,1000,5,1,{2,3}),1)", 2400)
        near("INDEX(VDB(10000,1000,5,1,{2,3}),2)", 3840)
        near("INDEX(DOLLARDE({1.05,1.5},16),1)", 1.3125)
        near("INDEX(DOLLARDE({1.05,1.5},16),2)", 4.125, "1.5 = tử số 50/16 theo Excel")
        near("INDEX(DOLLARFR({1.3125,4.125},16),1)", 1.05)
        near("INDEX(DOLLARFR({1.3125,4.125},16),2)", 4.02, "4.125 → tử số 2/16, viết 4.02")
        // EUROCONVERT (M7 lát 100): vào nhóm tài chính, nâng số tiền lên mảng.
        near("INDEX(EUROCONVERT({100,200},\"EUR\",\"DEM\"),1)", 195.58)
        near("INDEX(EUROCONVERT({100,200},\"EUR\",\"DEM\"),2)", 391.17)
        near("SUM(EUROCONVERT({100,200},\"EUR\",\"DEM\"))", 586.75)
        // Chiết khấu / tín phiếu (settlement 45292, maturity 45383, 91 ngày).
        near("INDEX(DISC(45292,45383,{98,97},100,0),1)", 0.08, "basis 0: DSM 30/360 = 90 ngày")
        near("INDEX(DISC(45292,45383,{98,97},100,0),2)", 0.12)
        near("INDEX(INTRATE(45292,45383,{98,97},100,0),1)", 0.08163265306122448)
        near("INDEX(INTRATE(45292,45383,{98,97},100,0),2)", 0.12371134020618556)
        near("INDEX(TBILLPRICE(45292,45383,{0.05,0.06}),1)", 98.73611111111111)
        near("INDEX(TBILLPRICE(45292,45383,{0.05,0.06}),2)", 98.48333333333333)
        near("INDEX(TBILLYIELD(45292,45383,{98.73611111111111,98.48333333333333}),1)", 0.050640033760022386)
        near("INDEX(TBILLYIELD(45292,45383,{98.73611111111111,98.48333333333333}),2)", 0.06092401421560328)
        near("INDEX(TBILLEQ(45292,45383,{0.05,0.06}),1)", 0.05134336756224504)
        near("INDEX(TBILLEQ(45292,45383,{0.05,0.06}),2)", 0.061770181079708913)
        // Ngày coupon (nửa năm, basis 1 thực/ngày thực; basis 0 dùng 30/360 nên không dùng số ngày thực).
        // Settlement 2024-01-01 trùng đúng ngày coupon → PCD = chính settlement
        // nên COUPDAYS = 182 (kỳ 1/1→1/7), COUPDAYBS = 0.
        XCTAssertEqual(calc("INDEX(COUPNUM(45292,{45658,46023},2,0),1)"), .number(2))
        XCTAssertEqual(calc("INDEX(COUPNUM(45292,{45658,46023},2,0),2)"), .number(4))
        XCTAssertEqual(calc("INDEX(COUPDAYS({45292,45458},45658,2,1),1)"), .number(182))
        XCTAssertEqual(calc("INDEX(COUPDAYS({45292,45458},45658,2,1),2)"), .number(182))
        XCTAssertEqual(calc("INDEX(COUPDAYBS({45292,45458},45658,2,1),1)"), .number(0))
        XCTAssertEqual(calc("INDEX(COUPDAYBS({45292,45458},45658,2,1),2)"), .number(166))
        XCTAssertEqual(calc("INDEX(COUPDAYSNC({45292,45458},45658,2,1),1)"), .number(182))
        XCTAssertEqual(calc("INDEX(COUPDAYSNC({45292,45458},45658,2,1),2)"), .number(16))
        // Trái phiếu / coupon kỳ lẻ / khấu hao Pháp: nâng phải trùng đường vô hướng.
        XCTAssertEqual(calc("INDEX(PRICE({45292,45383},45658,0.05,0.06,100,2,0),1)"), calc("PRICE(45292,45658,0.05,0.06,100,2,0)"))
        XCTAssertEqual(calc("INDEX(PRICE({45292,45383},45658,0.05,0.06,100,2,0),2)"), calc("PRICE(45383,45658,0.05,0.06,100,2,0)"))
        XCTAssertEqual(calc("INDEX(YIELD({45292,45383},45658,0.05,95,100,2,0),1)"), calc("YIELD(45292,45658,0.05,95,100,2,0)"))
        XCTAssertEqual(calc("INDEX(YIELD({45292,45383},45658,0.05,95,100,2,0),2)"), calc("YIELD(45383,45658,0.05,95,100,2,0)"))
        XCTAssertEqual(calc("INDEX(DURATION({45292,45383},45658,0.05,0.06,2,0),1)"), calc("DURATION(45292,45658,0.05,0.06,2,0)"))
        XCTAssertEqual(calc("INDEX(MDURATION({45292,45383},45658,0.05,0.06,2,0),2)"), calc("MDURATION(45383,45658,0.05,0.06,2,0)"))
        XCTAssertEqual(calc("INDEX(ACCRINT({45292,45383},45658,0.05,100,2,0),1)"), calc("ACCRINT(45292,45658,0.05,100,2,0)"))
        XCTAssertEqual(calc("INDEX(COUPNCD({45292,45458},45658,2,0),2)"), calc("COUPNCD(45458,45658,2,0)"))
        XCTAssertEqual(calc("INDEX(COUPPCD({45292,45458},45658,2,0),2)"), calc("COUPPCD(45458,45658,2,0)"))
        XCTAssertEqual(calc("INDEX(ODDFPRICE({45292,45383},45658,44927,45474,0.05,0.06,100,2,0),2)"), calc("ODDFPRICE(45383,45658,44927,45474,0.05,0.06,100,2,0)"))
        XCTAssertEqual(calc("INDEX(ODDLYIELD({45566,45600},45658,45474,0.05,95,100,2,0),1)"), calc("ODDLYIELD(45566,45658,45474,0.05,95,100,2,0)"))
        XCTAssertEqual(calc("INDEX(AMORLINC(10000,{45292,45383},45383,1000,1,0.1,0),2)"), calc("AMORLINC(10000,45383,45383,1000,1,0.1,0)"))
        XCTAssertEqual(calc("INDEX(AMORDEGRC(10000,{45292,45383},45383,1000,1,0.1,0),1)"), calc("AMORDEGRC(10000,45292,45383,1000,1,0.1,0)"))
        XCTAssertEqual(calc("INDEX(RECEIVED(45292,45383,{100,200},0.05,0),2)"), calc("RECEIVED(45292,45383,200,0.05,0)"))
        XCTAssertEqual(calc("INDEX(PRICEDISC(45292,45383,0.05,{98,99},0),1)"), calc("PRICEDISC(45292,45383,0.05,98,0)"))
        XCTAssertEqual(calc("INDEX(YIELDDISC(45292,45383,{98,99},100,0),2)"), calc("YIELDDISC(45292,45383,99,100,0)"))
        XCTAssertEqual(calc("INDEX(ACCRINTM(45292,45383,0.05,{100,200},0),2)"), calc("ACCRINTM(45292,45383,0.05,200,0)"))
        XCTAssertEqual(calc("INDEX(PRICEMAT(45292,45383,0.05,0.06,{100,200},0),1)"), calc("PRICEMAT(45292,45383,0.05,0.06,100,0)"))
        XCTAssertEqual(calc("INDEX(YIELDMAT(45292,45383,0.05,{98,99},100,0),2)"), calc("YIELDMAT(45292,45383,0.05,99,100,0)"))
        // Logic NOT nâng theo từng phần tử.
        XCTAssertEqual(calc("INDEX(NOT({TRUE,FALSE}),1)"), .bool(false))
        XCTAssertEqual(calc("INDEX(NOT({TRUE,FALSE}),2)"), .bool(true))
        XCTAssertEqual(calc("INDEX(NOT({#DIV/0!,TRUE}),1)"), err("#DIV/0!"), "lỗi phần tử đi qua nguyên vẹn")
        XCTAssertEqual(calc("INDEX(NOT({#DIV/0!,TRUE}),2)"), .bool(false))
        // Lỗi trong phần tử + kích thước không khớp.
        XCTAssertEqual(calc("INDEX(IPMT(0.01,{1,13},12,1000),2)"), err("#NUM!"), "kỳ 13 > 12 kỳ")
        XCTAssertEqual(calc("INDEX(IPMT(0.01,{1,13},12,1000),1)"), .number(-10))
        XCTAssertEqual(calc("PMT({0.01,0.02},{12,24,36},1000)"), err("#VALUE!"), "1×2 với 1×3 → #VALUE!")
        // Vùng tham chiếu KHÔNG nâng — giữ giao nhau ngầm như cũ.
        XCTAssertEqual(calc("PMT(0.01,A1:A2,1000)", ["A1": .number(12), "A2": .number(24)]), err("#VALUE!"), "vùng nhiều ô vẫn #VALUE!")
        // Hàm gộp KHÔNG nâng: vẫn tính trên toàn bộ vùng/mảng.
        near("NPV(0.1,{100,200})", 256.19834710743805, "NPV gộp cả mảng, không nâng")
        near("IRR({-1000,1100})", 0.1, "IRR gộp cả mảng, không nâng")
        XCTAssertEqual(calc("AND({TRUE,FALSE})"), .bool(false), "AND gộp, không nâng")
        XCTAssertEqual(calc("OR({TRUE,FALSE})"), .bool(true), "OR gộp, không nâng")
        // Vô hướng giữ nguyên hành vi cũ.
        near("PMT(0.01,12,1000)", -88.84878867834166)
        XCTAssertEqual(calc("NOT(TRUE)"), .bool(false))
    }

    func testScalarLookupReferenceLiftsOverArrays() {
        // M7 lát 97 (Excel 365): hàm tra cứu/tham chiếu nâng khóa tra cứu lên
        // mảng theo từng phần tử — VLOOKUP/HLOOKUP/MATCH/XMATCH/XLOOKUP/
        // LOOKUP nâng đối số 1 (lookup_value); CHOOSE nâng chỉ số; INDEX nâng
        // hàng/cột; INDIRECT nâng chuỗi tham chiếu; OFFSET nâng hàng/cột dịch.
        // Các đối số còn lại (bảng tra, vùng trả về, vùng đích) giữ nguyên —
        // vùng tham chiếu không bị rút về giao nhau ngầm.
        let d: [String: CellValue] = [
            "A1": .number(5), "A2": .number(7), "A3": .number(9),
            "B1": .number(10), "B2": .number(20), "B3": .number(30),
        ]
        // VLOOKUP: khóa là mảng.
        XCTAssertEqual(calc("INDEX(VLOOKUP({2,4},{1,10;2,20;3,30;4,40;5,50},2,FALSE),1)"), .number(20))
        XCTAssertEqual(calc("INDEX(VLOOKUP({2,4},{1,10;2,20;3,30;4,40;5,50},2,FALSE),2)"), .number(40))
        XCTAssertEqual(calc("SUM(VLOOKUP({2,4},{1,10;2,20;3,30;4,40;5,50},2,FALSE))"), .number(60))
        XCTAssertEqual(calc("INDEX(VLOOKUP({2.5,4.5},{1,10;2,20;3,30;4,40},2,TRUE),2)"), .number(40), "khớp gần đúng từng khóa")
        // Phần tử không thấy → #N/A tại phần tử đó, phần tử khác vẫn tính.
        XCTAssertEqual(calc("INDEX(VLOOKUP({2,9},{1,10;2,20;3,30},2,FALSE),1)"), .number(20))
        XCTAssertEqual(calc("INDEX(VLOOKUP({2,9},{1,10;2,20;3,30},2,FALSE),2)"), err("#N/A"))
        // Vùng làm khóa tra cứu cũng nâng (Excel 365: vùng khóa tràn theo từng ô).
        XCTAssertEqual(calc("INDEX(VLOOKUP(A1:A2,{1,10;2,20;3,30;4,40},2,FALSE),2)", ["A1": .number(2), "A2": .number(4)]), .number(40))
        // Khóa mảng dọc 2×1.
        XCTAssertEqual(calc("INDEX(VLOOKUP({2;4},{1,10;2,20;3,30;4,40},2,FALSE),2)"), .number(40))
        // HLOOKUP.
        XCTAssertEqual(calc("INDEX(HLOOKUP({2,3},{1,2,3;10,20,30},2,FALSE),2)"), .number(30))
        // MATCH / XMATCH.
        XCTAssertEqual(calc("INDEX(MATCH({\"b\",\"c\"},{\"a\",\"b\",\"c\"},0),2)"), .number(3))
        XCTAssertEqual(calc("INDEX(MATCH({\"b\",\"z\"},{\"a\",\"b\",\"c\"},0),2)"), err("#N/A"))
        XCTAssertEqual(calc("INDEX(XMATCH({2,4},{1,2,3,4},0),2)"), .number(4))
        // XLOOKUP (+ if_not_found từng phần tử).
        XCTAssertEqual(calc("INDEX(XLOOKUP({\"k2\",\"k4\"},{\"k1\",\"k2\",\"k3\",\"k4\"},{10,20,30,40}),2)"), .number(40))
        XCTAssertEqual(calc("INDEX(XLOOKUP({\"k2\",\"zz\"},{\"k1\",\"k2\"},{10,20},\"không có\"),2)"), .string("không có"))
        // LOOKUP: dạng vector + dạng mảng.
        XCTAssertEqual(calc("INDEX(LOOKUP({2,4},{1,2,3,4,5},{10,20,30,40,50}),2)"), .number(40))
        XCTAssertEqual(calc("INDEX(LOOKUP({2,4},{1,10;2,20;3,30;4,40}),2)"), .number(40))
        // CHOOSE: chỉ số là mảng; giá trị chọn có thể là tham chiếu.
        XCTAssertEqual(calc("INDEX(CHOOSE({1,3},\"a\",\"b\",\"c\"),2)"), .string("c"))
        XCTAssertEqual(calc("SUM(CHOOSE({1,2},10,20,30))"), .number(30))
        XCTAssertEqual(calc("INDEX(CHOOSE({1,2},A1,A2),2)", d), .number(7))
        // INDEX: hàng/cột là mảng (hằng mảng + vùng).
        XCTAssertEqual(calc("INDEX(INDEX({10,20,30},{1,3}),2)"), .number(30))
        XCTAssertEqual(calc("INDEX(INDEX({1,2;3,4},{1,2},2),2)"), .number(4), "hàng là mảng, cột cố định")
        XCTAssertEqual(calc("INDEX(INDEX({1,2;3,4},1,{1,2}),2)"), .number(2), "cột là mảng, hàng cố định")
        XCTAssertEqual(calc("INDEX(INDEX(A1:A3,{1,3}),2)", d), .number(9))
        // INDIRECT / OFFSET: chuỗi tham chiếu / độ dịch là mảng.
        XCTAssertEqual(calc("INDEX(INDIRECT({\"A1\",\"A2\"}),2)", d), .number(7))
        XCTAssertEqual(calc("INDEX(OFFSET(A1,{0,1},0),2)", d), .number(7))
        // HYPERLINK: địa chỉ + tên hiển thị nâng theo từng phần tử.
        XCTAssertEqual(calc("INDEX(HYPERLINK({\"https://a.example\",\"https://b.example\"},{\"A\",\"B\"}),2)"), .string("B"))
        XCTAssertEqual(calc("INDEX(HYPERLINK({\"https://a.example\",\"https://b.example\"}),1)"), .string("https://a.example"))
        // Lỗi trong khóa đi qua nguyên vẹn tại phần tử đó.
        XCTAssertEqual(calc("INDEX(VLOOKUP({#N/A,2},{1,10;2,20},2,FALSE),1)"), err("#N/A"))
        XCTAssertEqual(calc("INDEX(VLOOKUP({#N/A,2},{1,10;2,20},2,FALSE),2)"), .number(20))
        // Kích thước khóa không khớp → #VALUE! toàn bộ (trừ INDEX: lát 168
        // tràn 2D lồng nhau — hàng 1×2 với cột 1×3 tràn 2×3, ô cột 3 #REF!).
        XCTAssertEqual(calc("INDEX({1,2;3,4},{1,2},{1,2,3})"), .number(1), "hàng 1×2 với cột 1×3 tràn 2×3, ô đơn = 1 (lat 168)")
        XCTAssertEqual(calc("ROWS(INDEX({1,2;3,4},{1,2},{1,2,3}))"), .number(2), "ROWS INDEX tran 2x3 (lat 168)")
        XCTAssertEqual(calc("COLUMNS(INDEX({1,2;3,4},{1,2},{1,2,3}))"), .number(3), "COLUMNS INDEX tran 2x3 (lat 168)")
        XCTAssertEqual(calc("SUM(INDEX({1,2;3,4},{1,2},{1,2,3}))"), err("#REF!"), "SUM INDEX tran 2x3: cot 3 vuot bang -> #REF! (lat 168)")
        // M7 lát 170: INDEX hàng/cột 0 lồng được vào lưới — INDEX({1,2;3,4},
        // {1,2},0) tràn 2×2 [[1,2],[3,4]] nên INDEX(...,1) = 1 (trước đây
        // #VALUE! vì kết quả nhiều ô không lồng được — giới hạn đã gỡ).
        XCTAssertEqual(calc("INDEX(INDEX({1,2;3,4},{1,2},0),1)"), .number(1))
        // Sai số lượng đối số → không nâng, đường vô hướng cũ báo #VALUE!.
        XCTAssertEqual(calc("VLOOKUP({1,2})"), err("#VALUE!"))
        XCTAssertEqual(calc("INDEX({1,2})"), err("#VALUE!"))
        // Đối số không phải khóa thì không nâng: chiều cao/rộng của OFFSET vẫn
        // lấy theo đường vô hướng cũ (mảng → phần tử góc trên-trái).
        XCTAssertEqual(calc("OFFSET(A1,0,0,{1,2})", d), .number(5))
        // Vô hướng giữ nguyên hành vi cũ.
        XCTAssertEqual(calc("VLOOKUP(2,{1,10;2,20},2,FALSE)"), .number(20))
        XCTAssertEqual(calc("INDEX({10,20,30},2)"), .number(20))
        XCTAssertEqual(calc("CHOOSE(2,\"a\",\"b\")"), .string("b"))
        XCTAssertEqual(calc("XLOOKUP(2,{1,2},{10,20})"), .number(20))
        XCTAssertEqual(calc("INDIRECT(\"A1\")", d), .number(5))
        XCTAssertEqual(calc("OFFSET(A1,1,0)", d), .number(7))
    }

    func testScalarRemainingLiftsOverArrays() {
        // M7 lát 98 (Excel 365): rà soát nhóm chưa nâng còn lại — hàm vô
        // hướng còn sót sau các lát 92–97: BESSEL I/J/K/Y (toán học, sót ở
        // lát 93), CONCATENATE (văn bản, sót ở lát 92), FILTERXML (XML,
        // sót ở lát 92). Tất cả nâng theo từng phần tử qua liftScalar như
        // các nhóm trước. Giá trị Bessel đối chiếu độc lập bằng Python
        // (scipy.special); dung sai 1e-9 cho giá trị siêu việt.
        func near(_ formula: String, _ expected: Double, _ message: String = "") {
            let v = calc(formula)
            guard case .number(let d) = v else {
                XCTFail("\(formula) không phải số, nhận \(v)"); return
            }
            XCTAssertEqual(d, expected, accuracy: 1e-9, "\(formula) \(message)")
        }
        // BESSEL: x là mảng.
        near("INDEX(BESSELI({1,2},0),1)", 1.2660658777520084, "I0(1)")
        near("INDEX(BESSELI({1,2},0),2)", 2.2795853023360673, "I0(2)")
        near("INDEX(BESSELJ({1,2},0),2)", 0.22389077914123562, "J0(2)")
        near("INDEX(BESSELK({1,2},0),1)", 0.42102443824070834, "K0(1)")
        near("INDEX(BESSELY({1,2},1),1)", -0.7812128213002889, "Y1(1)")
        near("INDEX(BESSELY({1,2},1),2)", -0.1070324315409375, "Y1(2)")
        // BESSEL: n là mảng.
        near("INDEX(BESSELI(1,{0,1}),2)", 0.565159103992485, "I1(1)")
        near("INDEX(BESSELJ(2,{0,1}),2)", 0.5767248077568736, "J1(2)")
        // BESSEL: gộp trên mảng đã nâng + mảng 2 chiều.
        near("SUM(BESSELJ({1,2},0))", 0.9890884656992022, "J0(1)+J0(2)")
        near("INDEX(BESSELJ({1,2;3,4},0),2,2)", -0.39714980986384746, "J0(4)")
        // BESSEL: lỗi trong phần tử đi qua nguyên vẹn tại phần tử đó.
        near("INDEX(BESSELK({1,-1},0),1)", 0.42102443824070834, "K0(1) vẫn tính")
        XCTAssertEqual(calc("INDEX(BESSELK({1,-1},0),2)"), err("#NUM!"), "K cần x > 0")
        XCTAssertEqual(calc("INDEX(BESSELI({1,2},-1),1)"), err("#NUM!"), "n < 0")
        // BESSEL: kích thước mảng không khớp → #VALUE! toàn bộ.
        XCTAssertEqual(calc("BESSELI({1,2},{0;1;2})"), err("#VALUE!"), "1×2 với 3×1 → #VALUE!")
        // BESSEL: vô hướng giữ nguyên hành vi cũ.
        near("BESSELI(1,0)", 1.2660658777520084)
        XCTAssertEqual(calc("BESSELK(-1,0)"), err("#NUM!"))
        // CONCATENATE: nối theo từng phần tử.
        XCTAssertEqual(calc("INDEX(CONCATENATE({\"a\",\"b\"},{\"1\",\"2\"}),2)"), .string("b2"))
        XCTAssertEqual(calc("INDEX(CONCATENATE({\"a\",\"b\"},\" - \",{\"1\",\"2\"}),1)"), .string("a - 1"))
        XCTAssertEqual(calc("INDEX(CONCATENATE({1,2},{\"x\",\"y\"}),2)"), .string("2y"), "số được ép thành chữ")
        XCTAssertEqual(calc("INDEX(CONCATENATE({#N/A,\"b\"},\"x\"),1)"), err("#N/A"), "lỗi phần tử đi qua nguyên vẹn")
        XCTAssertEqual(calc("CONCATENATE({\"a\",\"b\"},{\"x\";\"y\";\"z\"})"), err("#VALUE!"), "1×2 với 3×1 → #VALUE!")
        XCTAssertEqual(calc("CONCATENATE(\"a\",\"b\",1)"), .string("ab1"), "vô hướng giữ nguyên")
        XCTAssertEqual(calc("CONCATENATE(A1:A2)", ["A1": .number(1), "A2": .number(2)]), err("#VALUE!"), "vùng nhiều ô vẫn #VALUE! như cũ (không nâng vùng)")
        // FILTERXML: xml là mảng, xpath giữ nguyên.
        XCTAssertEqual(calc("INDEX(FILTERXML({\"<a><b>one</b></a>\",\"<a><b>two</b></a>\"},\"//b\"),2)"), .string("two"))
        XCTAssertEqual(calc("INDEX(FILTERXML({\"<a><b>one</b><c>1</c></a>\",\"<a><b>two</b><c>2</c></a>\"},\"//c\"),2)"), .string("2"))
        XCTAssertEqual(calc("INDEX(FILTERXML({\"<a><b>x</b></a>\",\"<a><c>y</c></a>\"},\"//b\"),2)"), err("#N/A"), "không khớp → #N/A tại phần tử")
        XCTAssertEqual(calc("INDEX(FILTERXML({\"<a><b>x</b></a>\",\"<a><b>\"},\"//b\"),2)"), err("#VALUE!"), "XML hỏng → #VALUE! tại phần tử")
        XCTAssertEqual(calc("FILTERXML(\"<a><b>hi</b></a>\",\"//b\")"), .string("hi"), "vô hướng giữ nguyên")
    }

    func testLiftProgramCloseout() {
        // M7 lát 99 (Excel 365) — kiểm chứng tổng hợp chương trình nâng hàm
        // vô hướng lên mảng (lát 92–98): rà soát hệ thống toàn bộ tên hàm
        // trong FormulaEvaluator + FormulaFunctionsSlice2 cho thấy KHÔNG còn
        // hàm vô hướng nào chưa nâng — mọi tên còn lại đều thuộc nhóm loại
        // trừ đã ghi trong code (gộp trên vùng, D*, lười rẽ nhánh, AND/OR/XOR,
        // dựa trên tham chiếu, biến động/0 đối số, CONCAT/TEXTJOIN trải phẳng,
        // IMSUM/IMSUB/IMPRODUCT/IMDIV gộp nhiều đối số, SERIESSUM,
        // NETWORKDAYS/WORKDAY). Lát này KHÔNG đổi engine, chỉ khóa hành vi
        // bằng một ca đại diện cho mỗi nhóm nâng + các chốt loại trừ.
        func near(_ formula: String, _ expected: Double, _ message: String = "") {
            let v = calc(formula)
            guard case .number(let d) = v else {
                XCTFail("\(formula) không phải số, nhận \(v)"); return
            }
            XCTAssertEqual(d, expected, accuracy: 1e-9, "\(formula) \(message)")
        }
        // Một ca đại diện cho mỗi nhóm nâng (92–98).
        XCTAssertEqual(calc("INDEX(UPPER({\"a\",\"b\"}),2)"), .string("B"), "văn bản 92")
        XCTAssertEqual(calc("SUM(LEN({\"ab\",\"cde\"}))"), .number(5), "văn bản 92 gộp")
        near("INDEX(SQRT({4,9}),2)", 3, "toán 93")
        XCTAssertEqual(calc("SUM(ABS({-1,2}))"), .number(3), "toán 93 gộp")
        near("INDEX(NORM.S.DIST({0,1},TRUE),2)", 0.8413447460685429, "thống kê 94")
        near("INDEX(GAMMA({1,2}),2)", 1, "thống kê 94")
        XCTAssertEqual(calc("INDEX(ISNUMBER({1,\"a\"}),2)"), .bool(false), "IS* 95")
        near("INDEX(YEAR({44927,45658}),2)", 2025, "ngày-giờ 95: 45658 = 2025-01-01")
        XCTAssertEqual(calc("INDEX(NOT({TRUE,FALSE}),2)"), .bool(true), "logic 96")
        near("INDEX(FV({0.01,0.02},12,0,-1000),2)", 1268.2417945625455, "tài chính 96")
        XCTAssertEqual(calc("INDEX(MATCH({2,4},{1,2,3,4,5},0),2)"), .number(4), "tra cứu 97")
        XCTAssertEqual(calc("INDEX(VLOOKUP({2,4},{1,10;2,20;3,30;4,40},2,FALSE),2)"), .number(40), "tra cứu 97")
        near("INDEX(BESSELJ({1,2},0),2)", 0.22389077914123562, "còn sót 98")
        XCTAssertEqual(calc("INDEX(CONCATENATE({\"a\",\"b\"},{\"1\",\"2\"}),2)"), .string("b2"), "còn sót 98")
        // Quy tắc chung của chương trình nâng: 1×1 phát theo, lỗi phần tử đi
        // qua nguyên vẹn, khác kích thước → #VALUE! toàn bộ.
        near("INDEX(ROUND({1.15,2.25},{1}),2)", 2.3, "mảng 1×1 phát theo")
        XCTAssertEqual(calc("INDEX(SQRT({4,-1}),2)"), err("#NUM!"), "lỗi phần tử đi qua nguyên vẹn")
        XCTAssertEqual(calc("ROUND({1.1,2.2},{0;0;0})"), err("#VALUE!"), "1×2 với 3×1 → #VALUE!")
        // Chốt loại trừ — các hàm này KHÔNG nâng, hành vi giữ nguyên:
        // gộp trên vùng vẫn gộp; CONCAT/TEXTJOIN trải phẳng mảng rồi nối
        // thành một chuỗi; TYPE của mảng → 64; AND/OR gộp thành một logic;
        // IMSUM gộp nhiều đối số; vùng tham chiếu vẫn #VALUE! như cũ.
        XCTAssertEqual(calc("SUM({1,2,3})"), .number(6), "SUM vẫn gộp")
        XCTAssertEqual(calc("CONCAT({\"a\",\"b\"})"), .string("ab"), "CONCAT trải phẳng")
        XCTAssertEqual(calc("TEXTJOIN(\",\",TRUE,{\"a\",\"\",\"b\"})"), .string("a,b"), "TEXTJOIN trải phẳng")
        XCTAssertEqual(calc("TYPE({1,2})"), .number(64), "TYPE của mảng → 64")
        XCTAssertEqual(calc("AND({TRUE,TRUE})"), .bool(true), "AND vẫn gộp")
        XCTAssertEqual(calc("AND({TRUE,FALSE})"), .bool(false), "AND vẫn gộp")
        XCTAssertEqual(calc("IMSUM(\"1+2i\",\"3+4i\")"), .string("4+6i"), "IMSUM gộp nhiều đối số")
        XCTAssertEqual(calc("CONCATENATE(A1:A2)", ["A1": .number(1), "A2": .number(2)]), err("#VALUE!"), "vùng nhiều ô vẫn #VALUE! như cũ")
    }

    func testArrayFormulaCSE() {
        let e = FormulaEngine()
        e.addSheet("Sheet1")
        for (k, v) in data { e.setValue(v, sheet: "Sheet1", at: k) }
        e.setValue(.number(20), sheet: "Sheet1", at: "B2")
        e.setValue(.number(30), sheet: "Sheet1", at: "B3")
        e.setArrayFormula("A1:A3*B1:B3", sheet: "Sheet1", range: CellRange("C1:C3")!)
        e.setFormula("C2+1", sheet: "Sheet1", at: "D1")
        e.setArrayFormula("SUM(A1:A3)*B1:B2", sheet: "Sheet1", range: CellRange("E1:E2")!)
        e.setArrayFormula("{1;2;3}*10", sheet: "Sheet1", range: CellRange("F1:F3")!)
        e.recalculate()
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "C1"), .number(10), "CSE từng ô: A1*B1")
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "C2"), .number(40), "CSE từng ô: A2*B2")
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "C3"), .number(90), "CSE từng ô: A3*B3")
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "D1"), .number(41), "ô thường đọc được ô mảng")
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "E1"), .number(60), "hàm tổng hợp trong CSE không bị giao: SUM=6 * B1")
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "E2"), .number(120), "SUM=6 * B2")
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "F1"), .number(10), "hằng dọc trong CSE: phần tử 1")
        XCTAssertEqual(e.value(sheet: "Sheet1", at: "F3"), .number(30), "hằng dọc trong CSE: phần tử 3")
    }

    func testArrayFormulasInNormalContext() {
        // M7 lát 16 (INBOX-MAC #17): mảng trong công thức thường, giá trị từ golden Excel 2016.
        // golden-batch12-typical.json: B1:B4 / C1:C4.
        let d12: [String: CellValue] = [
            "B1": .number(1200000), "B2": .number(3500000), "B3": .number(1800000), "B4": .number(50000),
            "C1": .number(4), "C2": .number(1), "C3": .number(2), "C4": .number(100),
        ]
        XCTAssertEqual(calc("SUMPRODUCT((C1:C4>1)*B1:B4)", d12), .number(3050000),
                       "golden batch12: (C>1) -> 1200000 + 1800000 + 50000")
        XCTAssertEqual(calc("SUMPRODUCT((C1:C4>1)*1)", d12), .number(3),
                       "3 trong 4 ô C > 1")
        XCTAssertEqual(calc("SUM((C1:C4>1)*B1:B4)", d12), .number(3050000),
                       "SUM trên mảng so sánh cũng ra 3050000")
        // golden-batch16-array-functions.json: A1=1, B1=2, A2=3, B2=4.
        let d16: [String: CellValue] = [
            "A1": .number(1), "B1": .number(2), "A2": .number(3), "B2": .number(4),
        ]
        XCTAssertEqual(calc("SUM(IF(A1:B2>1,1,0))", d16), .number(3),
                       "golden batch16: 3 trong 4 ô > 1")
        XCTAssertEqual(calc("SUM(IF(A1:B2>1,A1:B2,0))", d16), .number(9),
                       "IF mảng với nhánh mảng: 2+3+4")
        XCTAssertEqual(calc("SUM(IF(A1:A2>1,10,0))", d16), .number(10),
                       "IF mảng dọc, nhánh scalar phát cho mọi ô")
        XCTAssertEqual(calc("COUNT(IF(A1:B2>1,1,0))", d16), .number(4),
                       "IF mảng trả 4 ô, COUNT đếm cả 0")
        XCTAssertEqual(calc("SUM((A1:A3>1)*B1:B3)", [
            "A1": .number(1), "A2": .number(2), "A3": .number(3),
            "B1": .number(10), "B2": .number(20), "B3": .number(30),
        ]), .number(50), "so sánh mảng * vùng: 0*10 + 1*20 + 1*30")
        XCTAssertEqual(calc("SUMPRODUCT(A1:A3,B1:B2)", [
            "A1": .number(1), "A2": .number(2), "A3": .number(3),
            "B1": .number(10), "B2": .number(20),
        ]), err("#VALUE!"), "lệch hình vẫn #VALUE!")
        XCTAssertEqual(calc("IF(A1>1,1,0)", d16), .number(0), "IF điều kiện đơn giữ đường cũ")
    }

    func testArithmeticErrors() {
        XCTAssertEqual(calc("1/0"), err("#DIV/0!"))
        XCTAssertEqual(calc("A1/A6", data), err("#DIV/0!"))
        XCTAssertEqual(calc("A4+1", data), err("#VALUE!"))
        XCTAssertEqual(calc("\"x\"*2"), err("#VALUE!"))
        XCTAssertEqual(calc("0^0"), err("#NUM!"))
        XCTAssertEqual(calc("(-8)^0.5"), err("#NUM!"))
        XCTAssertEqual(calc("A1:A3+1", data), .number(2), "vùng nhiều ô ở ngữ cảnh đơn → góc trên-trái của mảng tràn [2,3,4] (lát 90)")
        XCTAssertEqual(calc("#N/A+1"), err("#N/A"))
        XCTAssertEqual(calc("1+#REF!"), err("#REF!"))
        XCTAssertEqual(calc("-#DIV/0!"), err("#DIV/0!"))
        XCTAssertEqual(calc("#N/A%"), err("#N/A"))
        XCTAssertEqual(calc("-\"abc\""), err("#VALUE!"))
        XCTAssertEqual(calc("\"abc\"%"), err("#VALUE!"))
    }

    func testComparisonAndConcat() {
        XCTAssertEqual(calc("1<2"), .bool(true))
        XCTAssertEqual(calc("2<=2"), .bool(true))
        XCTAssertEqual(calc("3>4"), .bool(false))
        XCTAssertEqual(calc("3>=4"), .bool(false))
        XCTAssertEqual(calc("3<>4"), .bool(true))
        XCTAssertEqual(calc("3=3"), .bool(true))
        XCTAssertEqual(calc("\"ABC\"=\"abc\""), .bool(true), "không phân biệt hoa thường")
        XCTAssertEqual(calc("\"a\"<\"b\""), .bool(true))
        XCTAssertEqual(calc("\"a\">5"), .bool(true), "chuỗi > số")
        XCTAssertEqual(calc("TRUE>\"z\""), .bool(true), "logic > chuỗi")
        XCTAssertEqual(calc("A6=0", data), .bool(true))
        XCTAssertEqual(calc("A6=\"\"", data), .bool(true))
        XCTAssertEqual(calc("A6=FALSE", data), .bool(true))
        XCTAssertEqual(calc("\"a\"&\"b\"&1&TRUE"), .string("abTRUE".replacingOccurrences(of: "ab", with: "ab1")))
        XCTAssertEqual(calc("1.5&\"\""), .string("1.5"))
        XCTAssertEqual(calc("1/3&\"\""), .string("0.333333333333333"))
        XCTAssertEqual(calc("#N/A&\"x\""), err("#N/A"))
        XCTAssertEqual(calc("#N/A=1"), err("#N/A"))
    }

    func testSum() {
        XCTAssertEqual(calc("SUM(A1:A3)", data), .number(6))
        XCTAssertEqual(calc("SUM(A1:A6)", data), .number(6), "bỏ chữ/logic/rỗng trong vùng")
        XCTAssertEqual(calc("SUM(A1,A2,10)", data), .number(13))
        XCTAssertEqual(calc("SUM(A4)", data), .number(0), "ô tham chiếu chữ bị bỏ qua")
        XCTAssertEqual(calc("SUM(TRUE,\"3\")"), .number(4), "đối số trực tiếp được ép")
        XCTAssertEqual(calc("SUM(\"abc\")"), err("#VALUE!"))
        XCTAssertEqual(calc("SUM()"), err("#VALUE!"))
        XCTAssertEqual(calc("SUM(A1:A2,#N/A)"), err("#N/A"))
        XCTAssertEqual(calc("SUM(A1:B1)", ["A1": .error("#DIV/0!"), "B1": .number(1)]), err("#DIV/0!"))
        XCTAssertEqual(calc("SUM('Dữ liệu'!A1:A2)", other: ["A1": .number(4), "A2": .number(5)]), .number(9))
        XCTAssertEqual(calc("SUM(Khong!A1)"), err("#REF!"))
        XCTAssertEqual(calc("sum(1,2)"), .number(3), "tên hàm không phân biệt hoa thường")
    }

    func testWholeColumnAndRowRanges() {
        // M7 lát 33: vùng cả cột / cả hàng — parser đã có wholeColumnPair/wholeRowPair,
        // SUM/AVERAGE/MIN/MAX/COUNT đi qua nonEmptyValues (chỉ duyệt ô không rỗng).
        let col: [String: CellValue] = [
            "B1": .number(10), "B2": .number(20), "B3": .number(30),
            "B4": .string("chữ"), "B5": .empty,
        ]
        XCTAssertEqual(calc("SUM(B:B)", col), .number(60))
        XCTAssertEqual(calc("SUM($B:$B)", col), .number(60))
        XCTAssertEqual(calc("SUM(Sheet1!B:B)", col), .number(60), "vùng cả cột có tên sheet")
        XCTAssertEqual(calc("AVERAGE(B:B)", col), .number(20))
        XCTAssertEqual(calc("COUNT(B:B)", col), .number(3), "chuỗi/rỗng không đếm")
        XCTAssertEqual(calc("MIN(B:B)", col), .number(10))
        XCTAssertEqual(calc("MAX(B:B)", col), .number(30))
        XCTAssertEqual(calc("COUNTA(B:B)", col), .number(4), "chuỗi vẫn đếm, rỗng không")
        let row: [String: CellValue] = [
            "A1": .number(1), "B1": .number(10), "A2": .number(2), "B2": .number(20),
        ]
        XCTAssertEqual(calc("SUM(1:1)", row), .number(11))
        XCTAssertEqual(calc("SUM($1:$1)", row), .number(11), "'$' trước số hàng cũng là vùng cả hàng")
        XCTAssertEqual(calc("SUM(2:2)", row), .number(22))
        XCTAssertEqual(calc("AVERAGE(1:1)", row), .number(5.5))
        XCTAssertEqual(calc("COUNT(1:1)", row), .number(2))
        XCTAssertEqual(calc("SUM(Sheet1!1:1)", row), .number(11), "vùng cả hàng có tên sheet")
        XCTAssertEqual(calc("SUM(Sheet1!$1:$1)", row), .number(11), "vùng cả hàng có tên sheet + '$'")
    }

    func testAverageMinMax() {
        XCTAssertEqual(calc("AVERAGE(A1:A3)", data), .number(2))
        XCTAssertEqual(calc("AVERAGE(A1:A6)", data), .number(2))
        XCTAssertEqual(calc("AVERAGE(A4:A6)", data), err("#DIV/0!"))
        XCTAssertEqual(calc("AVERAGE(1,\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("AVERAGE()"), err("#VALUE!"))
        XCTAssertEqual(calc("MIN(A1:A3,0.5)", data), .number(0.5))
        XCTAssertEqual(calc("MAX(A1:A3,B1)", data), .number(10))
        XCTAssertEqual(calc("MIN(A4:A6)", data), .number(0), "không có số → 0")
        XCTAssertEqual(calc("MAX(A4)", data), .number(0))
        XCTAssertEqual(calc("MAX(-5,-2)"), .number(-2))
        XCTAssertEqual(calc("MIN(#REF!,1)"), err("#REF!"))
        XCTAssertEqual(calc("MAX(\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("MIN()"), err("#VALUE!"))
        XCTAssertEqual(calc("MAX()"), err("#VALUE!"))
    }

    func testCountAndCountA() {
        XCTAssertEqual(calc("COUNT(A1:A6)", data), .number(3))
        XCTAssertEqual(calc("COUNT(A1:B2)", data), .number(3), "chuỗi số trong ô không đếm")
        XCTAssertEqual(calc("COUNT(1,\"3\",\"x\",TRUE)"), .number(3), "đối số trực tiếp: số, chuỗi số, logic")
        XCTAssertEqual(calc("COUNT(A1:A2,#N/A)", data), .number(2), "lỗi không đếm, không lan")
        XCTAssertEqual(calc("COUNT()"), err("#VALUE!"))
        XCTAssertEqual(calc("COUNTA(A1:A6)", data), .number(5))
        XCTAssertEqual(calc("COUNTA(A1:A2,1,\"\")", data), .number(4))
        XCTAssertEqual(calc("COUNTA(A1)", ["A1": .error("#N/A")]), .number(1), "lỗi vẫn đếm")
        XCTAssertEqual(calc("COUNTA()"), err("#VALUE!"))
    }

    func testIf() {
        XCTAssertEqual(calc("IF(A1>0,\"dương\",\"âm\")", data), .string("dương"))
        XCTAssertEqual(calc("IF(A1>5,1,2)", data), .number(2))
        XCTAssertEqual(calc("IF(FALSE,1)"), .bool(false))
        XCTAssertEqual(calc("IF(1,A2,A3)", data), .number(2), "trả về giá trị ô")
        XCTAssertEqual(calc("IF(\"TRUE\",1,2)"), .number(1))
        XCTAssertEqual(calc("IF(\"abc\",1,2)"), err("#VALUE!"))
        XCTAssertEqual(calc("IF(#N/A,1,2)"), err("#N/A"))
        XCTAssertEqual(calc("IF(TRUE,1,1/0)"), .number(1), "nhánh không chọn không tính")
        XCTAssertEqual(calc("IF(FALSE,1/0,7)"), .number(7))
        XCTAssertEqual(calc("IF(TRUE,1/0,7)"), err("#DIV/0!"))
        XCTAssertEqual(calc("IF(TRUE)"), err("#VALUE!"))
        XCTAssertEqual(calc("IF(1,2,3,4)"), err("#VALUE!"))
        XCTAssertEqual(calc("IF(A6,1,2)", data), .number(2), "ô rỗng = FALSE")
    }

    func testLogical() {
        XCTAssertEqual(calc("AND(TRUE,1,A1>0)", data), .bool(true))
        XCTAssertEqual(calc("AND(TRUE,0)"), .bool(false))
        XCTAssertEqual(calc("AND(A1:A3)", data), .bool(true))
        XCTAssertEqual(calc("AND(A1:A6)", data), .bool(true), "bỏ chữ/rỗng trong vùng")
        XCTAssertEqual(calc("AND(A4:A4)", data), err("#VALUE!"), "không có giá trị logic")
        XCTAssertEqual(calc("AND(\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("AND(\"TRUE\")"), .bool(true))
        XCTAssertEqual(calc("AND(TRUE,#N/A)"), err("#N/A"))
        XCTAssertEqual(calc("AND()"), err("#VALUE!"))
        XCTAssertEqual(calc("OR(FALSE,0)"), .bool(false))
        XCTAssertEqual(calc("OR(FALSE,A2)", data), .bool(true))
        XCTAssertEqual(calc("OR(A6:A6)", data), err("#VALUE!"))
        XCTAssertEqual(calc("OR(#REF!)"), err("#REF!"))
        XCTAssertEqual(calc("OR()"), err("#VALUE!"))
        XCTAssertEqual(calc("NOT(TRUE)"), .bool(false))
        XCTAssertEqual(calc("NOT(0)"), .bool(true))
        XCTAssertEqual(calc("NOT(\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("NOT(#N/A)"), err("#N/A"))
        XCTAssertEqual(calc("NOT(1,2)"), err("#VALUE!"))
    }

    func testRoundAbs() {
        XCTAssertEqual(calc("ROUND(2.5,0)"), .number(3))
        XCTAssertEqual(calc("ROUND(-2.5,0)"), .number(-3))
        XCTAssertEqual(calc("ROUND(2.675,2)"), .number(2.68), "như Excel (không dính lỗi nhị phân)")
        XCTAssertEqual(calc("ROUND(1234.567,-2)"), .number(1200))
        XCTAssertEqual(calc("ROUND(3.14159,3)"), .number(3.142))
        XCTAssertEqual(calc("ROUND(3.9,0.9)"), .number(4), "chữ số bị cắt về 0")
        XCTAssertEqual(calc("ROUND(\"x\",1)"), err("#VALUE!"))
        XCTAssertEqual(calc("ROUND(1,\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("ROUND(#N/A,1)"), err("#N/A"))
        XCTAssertEqual(calc("ROUND(1,#REF!)"), err("#REF!"))
        XCTAssertEqual(calc("ROUND(1)"), err("#VALUE!"))
        XCTAssertEqual(calc("ABS(-3.5)"), .number(3.5))
        XCTAssertEqual(calc("ABS(A1-5)", data), .number(4))
        XCTAssertEqual(calc("ABS(\"x\")"), err("#VALUE!"))
        XCTAssertEqual(calc("ABS(#DIV/0!)"), err("#DIV/0!"))
        XCTAssertEqual(calc("ABS()"), err("#VALUE!"))
    }

    func testConcatenate() {
        XCTAssertEqual(calc("CONCATENATE(\"a\",1,TRUE,A4)", data), .string("a1TRUEchữ"))
        XCTAssertEqual(calc("CONCATENATE(A1)", data), .string("1"))
        XCTAssertEqual(calc("CONCATENATE(A1:A2)", data), err("#VALUE!"))
        XCTAssertEqual(calc("CONCATENATE(\"a\",#N/A)"), err("#N/A"))
        XCTAssertEqual(calc("CONCATENATE()"), err("#VALUE!"))
        XCTAssertEqual(calc("A4&\" \"&A1", data), .string("chữ 1"))
    }

    func testNamesAndUnknowns() {
        XCTAssertEqual(calc("FOO(1)"), err("#NAME?"))
        XCTAssertEqual(calc("TongDoanhThu+1"), err("#NAME?"))
        XCTAssertEqual(calc("NA()"), err("#N/A"))
        XCTAssertEqual(calc("NA(1)"), err("#VALUE!"))
        XCTAssertEqual(calc("1+"), err("#NAME?"), "cú pháp sai")
    }

    func testRoundHelperFallbackAndFormat() {
        XCTAssertEqual(FormulaEvaluator.round(1e20, digits: 0), 1e20)
        // M7 lát 30: Excel General viết "1E+20" (E hoa, mũ có dấu) — golden-batch14.
        XCTAssertEqual(FormulaEvaluator.text(.number(1e20)), "1E+20")
        XCTAssertEqual(FormulaEvaluator.text(.number(-3)), "-3")
        XCTAssertEqual(FormulaEvaluator.text(.empty), "")
        XCTAssertEqual(FormulaEvaluator.text(.error("#N/A")), "#N/A")
    }
}
