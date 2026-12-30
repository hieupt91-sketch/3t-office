import XCTest
import Foundation
@testable import OOXMLSpreadsheet

/// Cổng M1 (#11) — đối chiếu FormulaEngine với Excel 2016 thật qua bộ golden
/// `tests/functions/golden-batch*.json` (Application.Evaluate, KHÔNG sửa giá trị).
/// Đề xuất từ Windows (#17, docs/sync/OOXMLKIT-GOLDEN-ORACLE-0511.md): đưa harness
/// golden vào Tests chính thức. Phạm vi: công thức 1 sheet, chỉ bỏ case tham chiếu
/// liên sheet/3D thật (`Sheet2!A1`, `Sheet1:Sheet3!A1` — tệp golden chỉ có ô của
/// Sheet1 nên không dựng được các sheet kia); hằng mảng `{…}` được tính từ lát 91.
/// So sánh số theo dung sai tương đối 1e-9 (chuẩn 15 chữ số của Excel); case kiểu
/// mảng so phần tử đầu (góc trên-trái của vùng tràn).
///
/// RATCHET (theo #17: "tỷ lệ đúng phải tăng sau mỗi lát, tuyệt đối không giảm"):
/// `goldenBaseline` là số case đúng đã đo được; mỗi lát sửa lỗi phải NÂNG mốc này,
/// không bao giờ hạ. Mốc cuối là `ok == total` (toàn bộ 1.425 case, trừ 75 ca 3D
/// của batch10 chưa dựng được dữ liệu sheet).
final class FormulaGoldenOracleTests: XCTestCase {
    /// M7 lát 89: mốc đo lần đầu sau khi đưa harness vào Tests (Linux Swift 6.0.3).
    /// Đo được 1321/1345 — TEXT() đã khớp Excel (31 case: khoa học, phân số, dấu
    /// phẩy tỉ lệ, section điều kiện/màu, thời gian dồn, giây thập phân, mmmmm,
    /// A/P, '@', từ khóa General, mẫu chữ số xen literal, -0.00).
    /// M7 lát 90: 1343/1345 — sửa FLOOR.MATH (mode đảo), toán tử ^ (căn lẻ của
    /// số âm, 0^âm → #DIV/0!), PRODUCT (hàm mới), NETWORKDAYS.INTL mã ngoài
    /// miền → #NUM!, tra cứu xấp xỉ tìm nhị phân kiểu Excel, LINEST/TREND lệch
    /// kích thước → #REF!, mảng trong ô đơn → góc trên-trái. Còn 2 lệch: XIRR
    /// (engine trả nghiệm đúng 1.4315411281303403; hai giá trị golden của Excel
    /// lệch nhau 8,9e-9 theo guess — Excel tự dừng lặp sớm, không tái tạo được
    /// bằng Newton/secant/bisection chuẩn; xem báo cáo lát 90).
    /// M7 lát 91: bỏ điều kiện bỏ qua `{`/`!` thô — chỉ còn bỏ tham chiếu liên
    /// sheet/3D thật; 80 ca mới vào harness (64 hằng mảng batch15, 6 batch16,
    /// 2 batch11, 1 batch12, 7 batch4 — trước đây bị bỏ oan vì `!` nằm trong
    /// chuỗi hoặc trong mã lỗi `#DIV/0!`, `#REF!`). Sửa 9 lệch lộ ra: phần tử
    /// hằng mảng xử sự như trong vùng (SUM/COUNT/AVERAGE bỏ chữ/logic);
    /// COUNTIF/SUMIF/AVERAGEIF/SUMIFS/COUNTIFS/MAXIFS/MINIFS/AVERAGEIFS và
    /// RANK/RANK.AVG đòi vùng thật (hằng mảng → #VALUE!); INDEX trên hằng
    /// mảng với hàng/cột 0 trả cả cột/hàng. Đo được 1423/1425 (chỉ còn 2 XIRR).
    /// M7 lát 92: hàm vô hướng văn bản nâng lên mảng (UPPER/LOWER/TEXT/…);
    /// golden không đổi 1423/1425 (chỉ còn 2 XIRR) — các ca mảng trong
    /// golden so phần tử đầu nên không bị ảnh hưởng; oracle 929 ca:
    /// 691 khớp, 0 lệch (9/10 ca nâng mới khớp LO, 1 NUMBERVALUE LO
    /// không hỗ trợ).
    /// M7 lát 93: hàm vô hướng toán học nâng lên mảng (ABS/ROUND/SQRT/
    /// POWER/MOD/…); golden không đổi 1423/1425 (chỉ còn 2 XIRR); toàn
    /// suite 1024/1024; oracle 944 ca: 705 khớp, 0 lệch (14/15 ca nâng
    /// mới khớp LO, 1 CEILING.MATH LO #NAME? — LO 24.2 không có hàm này).
    /// M7 lát 94: hàm vô hướng thống kê/phân phối nâng lên mảng
    /// (BINOM/NORM/T/CHISQ/F/EXPON/LOGNORM/GAMMA/BETA/WEIBULL/STANDARDIZE/
    /// CONFIDENCE/PHI/GAUSS/FISHER/GAMMA…); golden không đổi 1423/1425
    /// (chỉ còn 2 XIRR); toàn suite 1025/1025; oracle 960 ca: 708 khớp,
    /// 0 lệch (3/16 ca nâng mới khớp LO, 13 ca LO #NAME? vì LO 24.2
    /// không phân giải _xlfn.*.DIST khi nhập XLSX).
    /// M7 lát 95: hàm vô hướng IS*/thông tin + ngày-giờ nâng lên mảng
    /// (ISBLANK/ISNUMBER/ISTEXT/ISLOGICAL/ISERROR/ISERR/ISNA/ISEVEN/ISODD/
    /// ISNONTEXT/ISTHAIDIGIT/ISREF/ISFORMULA/N/T/ERROR.TYPE + DATE/TIME/
    /// YEAR/MONTH/DAY/HOUR/MINUTE/SECOND/WEEKDAY/WEEKNUM/ISOWEEKNUM/
    /// THAIYEAR/THAIMONTHOFYEAR/THAIDAYOFWEEK/EDATE/EOMONTH/DATEDIF/DAYS/
    /// DAYS360/YEARFRAC/DATEVALUE/TIMEVALUE); golden không đổi 1423/1425
    /// (chỉ còn 2 XIRR); toàn suite 1026/1026; oracle 975 ca: 722 khớp,
    /// 0 lệch (14/15 ca nâng mới khớp LO, 1 ISOWEEKNUM LO #NAME? — LO 24.2
    /// không có hàm này; 3 ca literal lỗi trong hằng mảng chỉ có trong unit
    /// test vì LO trả #N/A cho cả công thức). Guard CSE mới trong
    /// liftScalar: ô CSE tràn → #N/A rồi mới tính IS* (ISNA(#N/A)=TRUE).
    /// M7 lát 96: hàm vô hướng tài chính + NOT nâng lên mảng (PMT/FV/PV/
    /// RATE/NPER/IPMT/PPMT/CUMIPMT/CUMPRINC/EFFECT/NOMINAL/ISPMT/PDURATION/
    /// RRI/DOLLARDE/DOLLARFR/DDB/SYD/VDB/DISC/INTRATE/RECEIVED/PRICEDISC/
    /// YIELDDISC/TBILLPRICE/TBILLYIELD/TBILLEQ/ACCRINTM/PRICEMAT/YIELDMAT/
    /// COUPPCD/COUPNCD/COUPNUM/COUPDAYBS/COUPDAYS/COUPDAYSNC/PRICE/YIELD/
    /// DURATION/MDURATION/ACCRINT/AMORLINC/AMORDEGRC/SLN/ODDFPRICE/ODDFYIELD/
    /// ODDLPRICE/ODDLYIELD/DB + NOT); golden không đổi 1423/1425 (chỉ còn
    /// 2 XIRR); toàn suite 1027/1027; oracle 990 ca: 737 khớp, 0 lệch
    /// (15/15 ca nâng mới khớp LO; 2 ca literal lỗi trong hằng mảng chỉ có
    /// trong unit test vì LO trả #N/A cho cả công thức). KHÔNG nâng:
    /// NPV/IRR/MIRR/XNPV/XIRR/FVSCHEDULE (values/schedule gộp), AND/OR
    /// (gộp logic), IF/IFS/SWITCH/IFERROR/IFNA (lười), TRUE/FALSE (0 đối số).
    /// M7 lát 100: EUROCONVERT — hàm còn thiếu cuối cùng cài được ngoại tuyến
    /// (tỉ giá cố định (EC) 1103/97; probe LO 61 ca + kiểm độc lập Python);
    /// golden không đổi 1423/1425 (EUROCONVERT không có trong bộ golden,
    /// chỉ còn 2 XIRR); các hàm còn lại cần dữ liệu ngoài/macro (STOCKHISTORY/
    /// IMAGE/WEBSERVICE/RTD/CUBE*/GETPIVOTDATA/CALL/…) nằm ngoài phạm vi
    /// engine ngoại tuyến → #NAME?.
    /// M7 lát 101: TRIMRANGE (Excel 365, cắt hàng/cột trống ở rìa vùng/mảng;
    /// probe LO 14 ca: LO 24.2 chưa có hàm → #NAME?, giá trị kỳ vọng theo
    /// tài liệu Microsoft, kiểm bằng testTrimRangeLat101); TRANSLATE /
    /// DETECTLANGUAGE (dịch vụ Microsoft Translator trực tuyến) thêm vào
    /// danh mục ngoài phạm vi → #NAME?; golden không đổi 1423/1425.
    /// M7 lát 109: XIRR tái tạo điểm dừng lặp của Excel 2016 (chia đôi trên
    /// [guess, guess+1] mở rộng gấp đôi bề rộng, dừng khi |f/f'| < 1e-8):
    /// golden 1425/1425 — không còn case lệch nào (2 XIRR cuối đã khớp).
    private let goldenBaseline = 1425

    private enum JSONScalar: Decodable, CustomStringConvertible {
        case bool(Bool), number(Double), string(String)
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let b = try? c.decode(Bool.self) { self = .bool(b); return }
            if let n = try? c.decode(Double.self) { self = .number(n); return }
            self = .string(try c.decode(String.self))
        }

        var description: String {
            switch self {
            case .bool(let b): return b ? "TRUE" : "FALSE"
            case .number(let n): return String(n)
            case .string(let s): return "\"\(s)\""
            }
        }
    }

    private enum ExcelValue: Decodable, CustomStringConvertible {
        case scalar(JSONScalar), array([Double])
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let a = try? c.decode([Double].self) { self = .array(a); return }
            self = .scalar(try JSONScalar(from: decoder))
        }

        var description: String {
            switch self {
            case .scalar(let s): return s.description
            case .array(let a): return "[" + a.map { String($0) }.joined(separator: ", ") + "]"
            }
        }
    }

    private struct GoldenCase: Decodable {
        let formula: String
        let excel: ExcelValue
        let type: String
    }

    private struct GoldenFile: Decodable {
        let cells: [String: JSONScalar]
        let cases: [GoldenCase]
    }

    private func engine(with cells: [String: JSONScalar]) -> FormulaEngine {
        let e = FormulaEngine()
        e.addSheet("Sheet1")
        for (k, v) in cells {
            if k.contains("!") { continue }
            switch v {
            case .bool(let b): e.setValue(.bool(b), sheet: "Sheet1", at: k)
            case .number(let n): e.setValue(.number(n), sheet: "Sheet1", at: k)
            case .string(let s):
                if s.isEmpty { continue } // ô trống: không đặt giá trị
                else if s.hasPrefix("#") { e.setValue(.error(s), sheet: "Sheet1", at: k) }
                else { e.setValue(.string(s), sheet: "Sheet1", at: k) }
            }
        }
        return e
    }

    private func matches(_ got: CellValue, expected: JSONScalar, type: String) -> Bool {
        switch got {
        case .number(let d):
            if case .number(let x) = expected, type != "boolean" {
                if x.isInfinite || d.isInfinite { return d == x }
                return abs(d - x) <= max(1e-9, abs(x) * 1e-9)
            }
            return false
        case .string(let s):
            if case .string(let x) = expected { return s == x && type != "error" }
            return false
        case .bool(let b):
            if case .bool(let x) = expected { return (type == "boolean" || type == "bool") && b == x }
            return false
        case .error(let s):
            if case .string(let x) = expected { return type == "error" && s == x }
            return false
        case .empty:
            return false
        }
    }

    /// Chỉ bỏ case tham chiếu liên sheet/3D thật (`Sheet2!A1`, `Sheet1:Sheet3!A1`):
    /// tệp golden chỉ có ô của Sheet1 nên không dựng được các sheet kia.
    /// KHÔNG bỏ: `!` trong chuỗi (`"!"`), mã lỗi (`#DIV/0!`, `#REF!`…),
    /// hằng mảng `{…}` (parser đã hỗ trợ).
    private func hasCrossSheetRef(_ formula: String) -> Bool {
        // Bỏ chuỗi trong dấu ngoặc kép ("" = dấu ngoặc kép thoát trong chuỗi).
        var stripped = ""
        var inString = false
        var idx = formula.startIndex
        while idx < formula.endIndex {
            let ch = formula[idx]
            if ch == "\"" {
                if inString, formula.index(after: idx) < formula.endIndex,
                   formula[formula.index(after: idx)] == "\"" {
                    idx = formula.index(idx, offsetBy: 2)
                    continue
                }
                inString.toggle()
                idx = formula.index(after: idx)
                continue
            }
            if !inString { stripped.append(ch) }
            idx = formula.index(after: idx)
        }
        // Bỏ mã lỗi dạng #…! (không phải tham chiếu sheet).
        var noErrors = stripped
        for lit in ["#NULL!", "#DIV/0!", "#VALUE!", "#REF!", "#NUM!", "#N/A"] {
            noErrors = noErrors.replacingOccurrences(of: lit, with: "")
        }
        return noErrors.contains("!")
    }

    func testGoldenOracleExcel2016() throws {
        let here = URL(fileURLWithPath: #filePath)
        let root = here
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let dir = root.appendingPathComponent("tests/functions")
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasPrefix("golden-batch") && $0.hasSuffix(".json") }.sorted()
        XCTAssertFalse(names.isEmpty, "không tìm thấy tests/functions/golden-batch*.json từ \(dir.path)")

        var total = 0, ok = 0
        var lines: [String] = []
        var perFile: [String] = []
        for name in names {
            let data = try Data(contentsOf: dir.appendingPathComponent(name))
            let file = try JSONDecoder().decode(GoldenFile.self, from: data)
            var fileOk = 0, fileTotal = 0
            for c in file.cases {
                var f = c.formula
                if f.hasPrefix("=") { f.removeFirst() }
                if hasCrossSheetRef(f) { continue }
                let e = engine(with: file.cells)
                e.setFormula(f, sheet: "Sheet1", at: "ZZ999")
                _ = e.recalculate()
                let got = e.value(sheet: "Sheet1", at: "ZZ999")
                let pass: Bool
                switch c.excel {
                case .scalar(let s):
                    pass = matches(got, expected: s, type: c.type)
                case .array(let a):
                    // So phần tử đầu (góc trên-trái của vùng tràn).
                    pass = a.first.map { matches(got, expected: .number($0), type: "number") } ?? false
                }
                fileTotal += 1
                if pass { fileOk += 1 } else {
                    lines.append("  MISMATCH \(name) =\(f) excel=\(c.excel) (\(c.type)) ooxmlkit=\(got)")
                }
            }
            total += fileTotal; ok += fileOk
            perFile.append("\(name): \(fileOk)/\(fileTotal)")
        }
        print("GOLDEN-ORACLE " + perFile.joined(separator: ", "))
        print("GOLDEN-ORACLE TOTAL \(ok)/\(total)")
        for line in lines.prefix(200) { print(line) }
        // Ratchet: số case lệch không được tăng; lát nào sửa lỗi phải NÂNG
        // goldenBaseline trong cùng commit (kèm số đo), không bao giờ hạ.
        XCTAssertEqual(total - ok, total - goldenBaseline,
            "số case lệch Excel thay đổi (còn \(total - ok), mốc \(total - goldenBaseline)): xem log GOLDEN-ORACLE ở trên")
    }
}
