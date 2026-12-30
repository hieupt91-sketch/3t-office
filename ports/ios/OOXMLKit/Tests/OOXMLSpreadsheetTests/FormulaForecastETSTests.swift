import XCTest
@testable import OOXMLSpreadsheet

/// M7 lát 82: FORECAST.ETS / FORECAST.ETS.SEASONALITY / FORECAST.ETS.CONFINT /
/// FORECAST.ETS.STAT — ETS AAA dạng không gian trạng thái, tối ưu cả tham số
/// làm mịn lẫn trạng thái khởi tạo theo SSE (INBOX-MAC #17).
///
/// Giá trị vàng = đầu ra tất định của engine (tối ưu Nelder–Mead đa điểm khởi
/// đầu + tinh chỉnh toạ độ; đã đối chiếu độc lập bằng scipy: SSE chuỗi quý
/// 9,6667 khớp cả hai phía). LibreOffice 24.2.7.2 trên cùng dữ liệu cho dự báo
/// gần nhưng không đồng nhất (tối ưu khác nhau): quý +1 163,9255 so với
/// engine 163,8333 (lệch tương đối 5,6e-4); xem probe lát 82. Các ca dự báo
/// KHÔNG đưa vào cases.txt nghiêm ngặt (ngưỡng 1e-9) vì lý do này.
final class FormulaForecastETSTests: XCTestCase {
    func n(_ d: Double) -> CellValue { .number(d) }
    func err(_ e: String) -> CellValue { .error(e) }

    func calc(_ formula: String, _ cells: [String: CellValue] = [:]) -> CellValue {
        let e = FormulaEngine()
        e.addSheet("Sheet1")
        for (k, v) in cells { e.setValue(v, sheet: "Sheet1", at: k) }
        e.setFormula(formula, sheet: "Sheet1", at: "Z99")
        e.recalculate()
        return e.value(sheet: "Sheet1", at: "Z99")
    }

    func num(_ formula: String, _ cells: [String: CellValue] = [:]) -> Double {
        if case .number(let d) = calc(formula, cells) { return d }
        XCTFail("mong số, nhận \(calc(formula, cells)) cho \(formula)")
        return .nan
    }

    /// Chuỗi quý 16 điểm, mùa 4 (timeline bước 90 ngày từ 44927 = 2023-01-01).
    var quarterly: [String: CellValue] {
        let q: [Double] = [120, 135, 150, 140, 130, 148, 162, 151, 141, 160, 175, 163, 152, 172, 188, 175]
        var d: [String: CellValue] = [:]
        for (i, v) in q.enumerated() {
            d["A\(i + 1)"] = n(44927 + Double(i) * 90)
            d["B\(i + 1)"] = n(v)
        }
        return d
    }

    /// Chuỗi tháng 24 điểm, mùa 12 (bước 30 ngày).
    var monthly: [String: CellValue] {
        var d: [String: CellValue] = [:]
        for i in 0..<24 {
            let v = 100 + 8 * sin(2 * Double.pi * Double(i) / 12) + 2 * Double(i) + (i % 5 == 0 ? 3 : 0)
            d["D\(i + 1)"] = n(44927 + Double(i) * 30)
            d["E\(i + 1)"] = n(v)
        }
        return d
    }

    /// Chuỗi 10 điểm chỉ có xu hướng, không mùa.
    var noseason: [String: CellValue] {
        let s: [Double] = [5, 7, 6, 8, 9, 8, 10, 11, 10, 12]
        var d: [String: CellValue] = [:]
        for (i, v) in s.enumerated() {
            d["G\(i + 1)"] = n(44927 + Double(i) * 30)
            d["H\(i + 1)"] = n(v)
        }
        return d
    }

    func testETSQuarterlyManual() {
        let q = quarterly
        XCTAssertEqual(num("FORECAST.ETS(44927+16*90,B1:B16,A1:A16,4)", q), 163.833333357, accuracy: 1e-6)
        XCTAssertEqual(num("FORECAST.ETS(44927+17*90,B1:B16,A1:A16,4)", q), 183.833333357, accuracy: 1e-6)
        // 0 = không mùa (tuyến tính): khác hẳn dự báo có mùa.
        XCTAssertEqual(num("FORECAST.ETS(44927+16*90,B1:B16,A1:A16,0)", q), 181.55, accuracy: 1e-6)
    }

    func testETSAutoSeasonality() {
        let q = quarterly
        // 1 hoặc vắng = tự phát hiện: quý → 4, tháng → 12, không mùa → 1.
        XCTAssertEqual(num("FORECAST.ETS(44927+16*90,B1:B16,A1:A16,1)", q), 163.833333357, accuracy: 1e-6)
        XCTAssertEqual(num("FORECAST.ETS(44927+16*90,B1:B16,A1:A16)", q), 163.833333357, accuracy: 1e-6)
        XCTAssertEqual(num("FORECAST.ETS.SEASONALITY(B1:B16,A1:A16)", q), 4, accuracy: 1e-9)
        XCTAssertEqual(num("FORECAST.ETS.SEASONALITY(E1:E24,D1:D24)", monthly), 12, accuracy: 1e-9)
        XCTAssertEqual(num("FORECAST.ETS.SEASONALITY(H1:H10,G1:G10)", noseason), 1, accuracy: 1e-9)
        XCTAssertEqual(num("FORECAST.ETS(44927+24*30,E1:E24,D1:D24,12)", monthly), 149.125026135, accuracy: 1e-6)
        XCTAssertEqual(num("FORECAST.ETS(44927+26*30,E1:E24,D1:D24,1)", monthly), 158.553228354, accuracy: 1e-6)
        XCTAssertEqual(num("FORECAST.ETS(44927+10*30,H1:H10,G1:G10,1)", noseason), 12.4, accuracy: 1e-6)
        XCTAssertEqual(num("FORECAST.ETS(44927+10*30,H1:H10,G1:G10,0)", noseason), 12.4, accuracy: 1e-6)
    }

    func testETSConfint() {
        let q = quarterly
        // h = 1: nửa khoảng = z·RMSE; 99% rộng hơn 95%; h = 2 bằng h = 1 ở đây
        // vì α ≈ 0 nên ψ_1 ≈ 0 (phương sai dự báo không tăng theo h).
        XCTAssertEqual(num("FORECAST.ETS.CONFINT(44927+16*90,B1:B16,A1:A16,0.95,4)", q), 1.523443918, accuracy: 1e-6)
        XCTAssertEqual(num("FORECAST.ETS.CONFINT(44927+16*90,B1:B16,A1:A16,0.99,4)", q), 2.002144691, accuracy: 1e-6)
        XCTAssertEqual(num("FORECAST.ETS.CONFINT(44927+17*90,B1:B16,A1:A16,0.95,4)", q), 1.523443918, accuracy: 1e-6)
        XCTAssertEqual(num("FORECAST.ETS.CONFINT(44927+16*90,B1:B16,A1:A16)", q), 1.523443918, accuracy: 1e-6, "mức tin cậy mặc định 95%")
    }

    func testETSStat() {
        let q = quarterly
        XCTAssertEqual(num("FORECAST.ETS.STAT(B1:B16,A1:A16,1,4)", q), 0, accuracy: 1e-6, "alpha ≈ 0 (góc tối ưu)")
        XCTAssertEqual(num("FORECAST.ETS.STAT(B1:B16,A1:A16,2,4)", q), 0.000509296, accuracy: 1e-3, "beta ≈ 0")
        XCTAssertEqual(num("FORECAST.ETS.STAT(B1:B16,A1:A16,3,4)", q), 1, accuracy: 1e-9, "gamma = 1")
        XCTAssertEqual(num("FORECAST.ETS.STAT(B1:B16,A1:A16,4,4)", q), 0.04577465, accuracy: 1e-6, "MASE")
        XCTAssertEqual(num("FORECAST.ETS.STAT(B1:B16,A1:A16,5,4)", q), 0.003544532, accuracy: 1e-6, "SMAPE")
        XCTAssertEqual(num("FORECAST.ETS.STAT(B1:B16,A1:A16,6,4)", q), 0.541666688, accuracy: 1e-6, "MAE")
        XCTAssertEqual(num("FORECAST.ETS.STAT(B1:B16,A1:A16,7,4)", q), 0.777281588, accuracy: 1e-6, "RMSE = √(SSE/n), SSE = 9,6667")
        XCTAssertEqual(num("FORECAST.ETS.STAT(B1:B16,A1:A16,8,4)", q), 90, accuracy: 1e-9, "bước timeline (ngày)")
    }

    func testETSErrors() {
        let q = quarterly
        XCTAssertEqual(calc("FORECAST.ETS(44927+15*90,B1:B16,A1:A16,4)", q), err("#NUM!"), "target trước cuối timeline")
        XCTAssertEqual(calc("FORECAST.ETS(44927+16*90,B1:B16,A1:A16,9000)", q), err("#NUM!"), "mùa > 8760")
        XCTAssertEqual(calc("FORECAST.ETS(44927+16*90,B1:B16,A1:A16,4.5)", q), err("#NUM!"), "mùa không nguyên")
        XCTAssertEqual(calc("FORECAST.ETS.STAT(B1:B16,A1:A16,9,4)", q), err("#VALUE!"), "loại thống kê ngoài 1...8")
        XCTAssertEqual(calc("FORECAST.ETS.STAT(B1:B16,A1:A16,0,4)", q), err("#VALUE!"), "loại thống kê 0")
        XCTAssertEqual(calc("FORECAST.ETS(44927+16*90,B1:B15,A1:A16,4)", q), err("#N/A"), "values/timeline khác cỡ")
        XCTAssertEqual(calc("FORECAST.ETS.CONFINT(44927+16*90,B1:B16,A1:A16,1.5,4)", q), err("#NUM!"), "mức tin cậy ngoài (0,1)")
        XCTAssertEqual(calc("FORECAST.ETS(44927+3*90,B1:B2,A1:A2,1)", q), err("#VALUE!"), "ít hơn 3 điểm")
        XCTAssertEqual(calc("FORECAST.ETS(44927+16*90,B1:B16,A1:A16,4)", quarterly.merging(["B3": CellValue.string("x")]) { _, new in new }), err("#VALUE!"), "ô chữ trong values")
    }

    func testETSGapAndAggregation() {
        // Thiếu 1 điểm giữa (timeline nhảy 180 ngày): nội suy (1) khôi phục gần
        // như đủ điểm; coi là 0 (0) lệch rõ. Trùng timeline: gộp trung bình/tổng đổi kết quả.
        var gap: [String: CellValue] = [:]
        let qv: [Double] = [120, 135, 150, 140, 130, 148, 162, 141, 160, 175, 163, 152, 172, 188, 175]
        for (i, v) in qv.enumerated() {
            gap["A\(i + 1)"] = n(44927 + Double(i < 7 ? i : i + 1) * 90)
            gap["B\(i + 1)"] = n(v)
        }
        XCTAssertEqual(num("FORECAST.ETS(44927+16*90,B1:B15,A1:A15,4,1)", gap), 163.833333354, accuracy: 1e-6)
        XCTAssertEqual(num("FORECAST.ETS(44927+16*90,B1:B15,A1:A15,4,0)", gap), 174.812498804, accuracy: 1e-6)
        XCTAssertEqual(num("FORECAST.ETS.SEASONALITY(B1:B15,A1:A15,1)", gap), 4, accuracy: 1e-9)
        var dup = quarterly
        dup["A17"] = n(44927 + 15 * 90); dup["B17"] = n(185)
        XCTAssertEqual(num("FORECAST.ETS(44927+16*90,B1:B17,A1:A17,4,1,0)", dup), 169.6666666, accuracy: 1e-6, "gộp trung bình (175+185)/2")
        XCTAssertEqual(num("FORECAST.ETS(44927+16*90,B1:B17,A1:A17,4,1,1)", dup), 434.699414, accuracy: 1e-6, "gộp tổng 175+185")
    }
}
