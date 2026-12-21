import Foundation

/// Nguồn dữ liệu ô cho evaluator.
protocol FormulaContext {
    /// Tên sheet chuẩn hóa; nil nếu sheet không tồn tại. `name == nil` = sheet hiện tại.
    func resolveSheet(_ name: String?) -> String?
    func cellValue(sheet: String, ref: CellReference) -> CellValue
    /// Các giá trị KHÔNG rỗng trong vùng (theo thứ tự hàng rồi cột).
    func nonEmptyValues(sheet: String, range: CellRange) -> [CellValue]
    /// Các ô KHÔNG rỗng trong vùng kèm vị trí (M7 lát 125): để `flatten` gộp
    /// giá trị tràn theo đúng thứ tự hàng/cột với giá trị đã lưu.
    func nonEmptyCells(sheet: String, range: CellRange) -> [(CellReference, CellValue)]
    /// Các ô có công thức thường trong vùng (M7 lát 125): để vùng thường tìm
    /// neo tràn nằm trong vùng và đọc cả giá trị tràn của nó.
    func formulaCells(sheet: String, range: CellRange) -> [CellReference]
    /// Số serial ngày giờ Excel của "bây giờ" (đã quy về múi giờ của engine) — cho TODAY/NOW.
    var nowSerial: Double { get }
    /// Đích của tên vùng (M7): (tên sheet như đã đăng ký, vùng). Sheet cục bộ của sheet hiện
    /// tại ưu tiên hơn phạm vi workbook. nil nếu tên không tồn tại.
    func definedNameTarget(_ name: String) -> (sheet: String, range: CellRange)?
    /// Biểu thức đích của tên hằng/công thức (M7 lát 17). nil nếu tên không tồn tại
    /// hoặc tên đó là tên vùng (đích là ô/vùng, xem `definedNameTarget`).
    func definedNameExpr(_ name: String) -> FormulaExpr?
    /// Đích của tên vùng với phạm vi chỉ định (M7 lát 102, cho `Sheet!Tên`):
    /// tên cục bộ của `scopeSheet` trước, tên workbook sau. `scopeSheet` là
    /// tên sheet chuẩn hóa. nil nếu tên không tồn tại.
    func definedNameTarget(scopeSheet: String, name: String) -> (sheet: String, range: CellRange)?
    /// Biểu thức đích của tên hằng/công thức với phạm vi chỉ định (M7 lát 102).
    func definedNameExpr(scopeSheet: String, name: String) -> FormulaExpr?
    /// Bảng (ListObject) theo tên (M7 lát 103); nil nếu chưa đăng ký.
    func table(named name: String) -> SpreadsheetTable?
    /// Ngữ cảnh như hiện tại nhưng với sheet hiện tại là `sheet` (M7 lát 102:
    /// biểu thức đích của tên có định rõ sheet tính trong ngữ cảnh sheet đó,
    /// như Excel — tham chiếu không định rõ trong đó thuộc về sheet đó).
    func rebased(to sheet: String) -> FormulaContext
    /// Biểu thức công thức đặt tại ô (M7 lát 37, toán tử tràn `#`): nil nếu ô không
    /// chứa công thức thường (ô hằng, ô trống, ô thuộc công thức mảng CSE).
    func formulaExpr(sheet: String, ref: CellReference) -> FormulaExpr?
    /// Chuỗi công thức gốc của ô, kèm dấu "=" ở đầu (M7 lát 75, FORMULATEXT):
    /// nil nếu ô không chứa công thức (ô hằng, ô trống). Ô thuộc công thức mảng
    /// CSE vẫn trả chuỗi công thức mảng của nó, như Excel.
    func formulaText(sheet: String, ref: CellReference) -> String?
    /// Hàng có đang bị ẩn tay không (M7 lát 72: SUBTOTAL 101–111 / AGGREGATE bỏ
    /// hàng ẩn). Hàng ẩn do lọc không tính ở đây (engine chưa đánh giá bộ lọc).
    func isRowHidden(sheet: String, row: Int) -> Bool
    /// Vùng tràn RxC neo tại `anchor` trên `sheet` có bị chặn không (M7 lát 111,
    /// #SPILL!): ô có nội dung trong vùng tràn, hoặc tràn khỏi biên sheet.
    func isSpillBlocked(sheet: String, anchor: CellReference, rows: Int, cols: Int) -> Bool
    /// Danh sách tên sheet của workbook, theo thứ tự (M7 lát 77: SHEET/SHEETS/INFO).
    var sheetNames: [String] { get }
    /// Tên sheet chứa ô đang tính (M7 lát 77: SHEET()/CELL() mặc định).
    var currentSheet: String { get }
    /// Hàng/cột lớn nhất có ô (giá trị hoặc công thức) trên sheet; nil = không biết.
    /// Dùng để cắt vùng cả cột (A:E) theo dữ liệu thật thay vì dựng 1 048 576 hàng.
    /// (p9, thay cho `usedRange` của M7 lát 230 — cùng mục đích, có bộ nhớ đệm theo sheet.)
    func usedExtent(sheet: String) -> (maxRow: Int, maxColumn: Int)?
    /// Bộ nhớ đệm dùng chung trong một lượt tính lại (nil = không dùng). PHẢI là yêu cầu của protocol:
    /// chỉ có trong extension thì lời gọi qua `FormulaContext` luôn ra bản mặc định nil.
    var aggregateCache: FormulaAggregateCache? { get }
    var cycleEvents: Int { get }
}

extension FormulaContext {
    /// Mặc định: ngữ cảnh không biết trạng thái hàng (vd. engine chỉ nạp giá trị).
    /// Engine thật ghi đè bằng dữ liệu workbook (M7 lát 72).
    func isRowHidden(sheet: String, row: Int) -> Bool { false }
    /// Mặc định: ngữ cảnh không biết vị trí ô không rỗng / ô công thức
    /// (M7 lát 125) — engine thật ghi đè bằng dữ liệu workbook.
    func nonEmptyCells(sheet: String, range: CellRange) -> [(CellReference, CellValue)] { [] }
    func formulaCells(sheet: String, range: CellRange) -> [CellReference] { [] }
    /// Mặc định: ngữ cảnh không lưu chuỗi công thức gốc (M7 lát 75, FORMULATEXT).
    func formulaText(sheet: String, ref: CellReference) -> String? { nil }
    /// Mặc định: ngữ cảnh không biết biểu thức công thức đặt tại ô (M7 lát 37, toán tử `#`).
    /// Engine thật ghi đè bằng dữ liệu workbook; nil = ô không chứa công thức thường.
    func formulaExpr(sheet: String, ref: CellReference) -> FormulaExpr? { nil }
    /// Mặc định: ngữ cảnh không biết danh sách sheet. Engine thật ghi đè bằng
    /// danh sách sheet của workbook (M7 lát 77, SHEET/SHEETS/INFO).
    var sheetNames: [String] { [] }
    /// Mặc định: ngữ cảnh không biết sheet hiện tại. Engine thật ghi đè (M7 lát 77).
    var currentSheet: String { "" }
    /// Mặc định: ngữ cảnh không biết tên có định rõ sheet (M7 lát 102) — engine thật ghi đè.
    func definedNameTarget(scopeSheet: String, name: String) -> (sheet: String, range: CellRange)? { nil }
    func definedNameExpr(scopeSheet: String, name: String) -> FormulaExpr? { nil }
    /// Mặc định: ngữ cảnh không biết bảng (M7 lát 103) — engine thật ghi đè.
    func table(named name: String) -> SpreadsheetTable? { nil }
    /// Mặc định: ngữ cảnh không biết vùng tràn có bị chặn không (M7 lát 111) —
    /// engine thật ghi đè bằng dữ liệu ô của workbook.
    func isSpillBlocked(sheet: String, anchor: CellReference, rows: Int, cols: Int) -> Bool { false }
    func rebased(to sheet: String) -> FormulaContext { self }
    func usedExtent(sheet: String) -> (maxRow: Int, maxColumn: Int)? { nil }
    var aggregateCache: FormulaAggregateCache? { nil }
    var cycleEvents: Int { 0 }
}

extension FormulaEvaluator {
    /// Tên sheet của sổ ngoài (`[1]...`, `[Book.xlsx]...` — M7 lát 230,
    /// #11 lỗi 4): tên sheet Excel không bao giờ chứa `[`/`]` nên mọi tên
    /// bắt đầu bằng `[` đều là liên kết ngoài, engine không hỗ trợ → #NAME?
    /// (cầu nối giữ giá trị đệm + recalcError); sheet nội bộ thiếu → #REF!.
    static func isExternalSheet(_ name: String?) -> Bool {
        name?.hasPrefix("[") ?? false
    }
    /// Lỗi khi không phân giải được sheet (lát 230, #11 lỗi 4): sổ ngoài →
    /// #NAME?, sheet nội bộ thiếu → #REF!. Cố ý là MỘT lời gọi hàm (không
    /// toán tử ba ngôi tại chỗ gọi trong `eval`): đệ quy lambda sâu 512 cấp
    /// đã sát giới hạn ngăn xếp 8 MB ở bản debug, thêm toán tử ba ngôi vào
    /// `eval` làm khung của nó phình và `testLambdaRecursiveDefinedName` sập
    /// (đã đo: dạng ba ngôi sập, dạng gọi hàm này chạy).
    static func missingSheetError(_ name: String?) -> String {
        isExternalSheet(name) ? FormulaErrors.name : FormulaErrors.ref
    }
    /// Một trong hai đầu 3D là sổ ngoài (lát 230, #11 lỗi 4) — cùng lý do
    /// khung ngăn xếp như trên: một lời gọi thay cho `||` tại chỗ trong `eval`.
    static func isExternalSheetPair(_ first: String?, _ last: String?) -> Bool {
        isExternalSheet(first) || isExternalSheet(last)
    }

}

/// Bộ nhớ đệm dùng chung trong MỘT lượt tính lại theo thứ tự topo (issue #11: 854 SUMIF cùng một cặp
/// vùng 24 000 ô → 17 s). Chỉ hợp lệ khi mọi ô công thức trong vùng đã có giá trị cuối — đúng trong
/// pha topo (vùng tham chiếu là phụ thuộc), KHÔNG đúng trong pha tính lười (engine trả nil ở đó).
final class FormulaAggregateCache {
    struct Bucket { var sum = 0.0; var count = 0; var firstError: String? }
    /// Chỉ mục một cặp vùng: khoá văn bản (chữ thường, byte UTF-8) và khoá số.
    struct Index { var text: [[UInt8]: Bucket] = [:]; var number: [Double: Bucket] = [:] }
    /// khoá vùng → chỉ mục.
    var sumif: [String: Index] = [:]
}

enum FormulaErrors {
    static let div0 = "#DIV/0!", value = "#VALUE!", ref = "#REF!", name = "#NAME?", na = "#N/A", num = "#NUM!"
    /// Không giao nhau / khác sheet ở toán tử giao bằng khoảng trắng (M7 lát 312).
    static let null = "#NULL!"
    /// Mảng quá lớn / tràn số khi sinh mảng động (M7 lát 18).
    static let calc = "#CALC!"
    /// Vùng tràn của mảng động bị chặn (M7 lát 111).
    static let spill = "#SPILL!"
}

/// Giá trị trung gian: số liệu đơn hoặc tham chiếu vùng (chưa trải phẳng).
/// M7 lát 28: thêm giá trị hàm `.lambda` (đệ quy qua môi trường đã chụp nên enum là indirect).
indirect enum EvalValue {
    case scalar(CellValue)
    case ref(sheet: String, range: CellRange)
    case array([[CellValue]])
    /// Tham chiếu nhiều vùng xếp chồng (hợp nhất `(A1,B2)` hoặc 3D nhiều
    /// sheet `S1:S3!A1` — M7 lát 108): cùng lưới như `.array`, nhưng KHÔNG
    /// phải mảng tràn — `scalar()` ở ô thường từ chối (#VALUE!, không lấy
    /// góc trên-trái), `elementwise`/toán tử đơn từ chối, còn các hàm tổng
    /// hợp (`flatten`/`materialize`) vẫn trải như mảng để SUM/COUNT/... đúng.
    /// `plain3D` (M7 lát 374): true khi `.areas` là tham chiếu 3D thường
    /// (`S1:S3!A1`, giao còn nhiều sheet) — IFERROR/IFNA/VALUE giữ đường
    /// vô hướng cũ (#VALUE! bị bắt như lát 108); false khi là hợp nhất
    /// trần/giao hợp nhất/tràn 3D — các hàm đó nâng theo từng phần tử.
    case areas([[CellValue]], plain3D: Bool)
    /// Hàm LAMBDA: tham số (đã viết hoa), thân, môi trường đã chụp lúc tạo (bao hàm LET).
    case lambda(params: [String], body: FormulaExpr, env: [String: EvalValue])
    /// Tham số LAMBDA bị bỏ qua ở lần gọi này (M7 lát 87): chỉ ISOMITTED được
    /// đọc nó (→ TRUE); dùng làm giá trị ở đâu cũng thành #VALUE! như Excel.
    case omitted
}

/// Mô tả một tham chiếu (một sheet hoặc 3D nhiều sheet) để giao nhau
/// bằng khoảng trắng dùng mà không cần eval (M7 lát 313 — xem
/// `FormulaEvaluator.referenceDescriptor`).
/// M7 lát 314: thêm `.union` — hợp nhất nhiều vùng (mỗi phần là
/// `.single`/`.multi`, đã làm phẳng hợp nhất lồng nhau lúc trích mô tả),
/// để giao nhau phân phối qua từng vùng: `(A,B) C = (A∩C) ∪ (B∩C)`.
/// M7 lát 319: thêm `.spill3D` — cửa sổ tràn 3D, mỗi sheet một cửa sổ
/// riêng (kích thước tràn có thể khác nhau từng sheet) nên không vừa
/// `.multi` (một hộp chung); thứ tự workbook, không rỗng.
enum ReferenceDescriptor {
    case single(sheet: String, range: CellRange)
    case multi(sheets: [String], range: CellRange)
    case union([ReferenceDescriptor])
    case spill3D(windows: [(sheet: String, range: CellRange)])

    /// Hộp vùng của mô tả — chỉ có nghĩa với `.single`/`.multi`;
    /// `.union` không có một hộp duy nhất nên trả nil (nơi dùng phải
    /// `switch` trước, xem `rowsColumns`); `.spill3D` cũng vậy — mỗi
    /// sheet một hộp riêng (lát 319).
    var range: CellRange? {
        switch self {
        case .single(_, let r), .multi(_, let r): return r
        case .union, .spill3D: return nil
        }
    }

    /// Hộp của vùng đầu tiên (M7 lát 322): `.single`/`.multi` → hộp
    /// chung; `.spill3D` → cửa sổ đầu (thứ tự workbook); `.union` →
    /// nil — hợp nhất giữ #VALUE! như lát 84, không lấy vùng đầu.
    /// Dùng cho ROW/COLUMN/ROWS/COLUMNS trên tham chiếu đa vùng
    /// (quy tắc vùng đầu tiên, MS Learn Range.Rows/Columns).
    var firstAreaRange: CellRange? {
        switch self {
        case .single(_, let r), .multi(_, let r): return r
        case .spill3D(let windows): return windows.first?.range
        case .union: return nil
        }
    }

    /// (sheet, hộp) của vùng đầu tiên (M7 lát 323): `.single` → chính
    /// nó; `.multi` → sheet đầu + hộp chung; `.spill3D` → cửa sổ đầu
    /// (thứ tự workbook); `.union` → nil — CELL trên hợp nhất giữ
    /// đường `firstUnionAnchor` (lát 275), không lấy vùng đầu ở đây.
    /// Dùng cho CELL trên tham chiếu đa vùng (quy tắc vùng đầu tiên).
    var firstArea: (sheet: String, range: CellRange)? {
        switch self {
        case .single(let s, let r): return (s, r)
        case .multi(let sheets, let r): return sheets.first.map { ($0, r) }
        case .spill3D(let windows): return windows.first
        case .union: return nil
        }
    }

    /// (sheet, hộp) của vùng đầu tiên, kể cả khi mô tả là hợp nhất
    /// (M7 lát 358): giao của hợp nhất cho mô tả `.union` — mỗi phần
    /// đã giao — nên `firstArea` nil; CELL vẫn lấy neo phần đầu theo
    /// quy tắc vùng đầu tiên (lát 323/275). Chỉ dùng trong `cellFn`:
    /// hợp nhất trần vẫn giữ đường `firstUnionAnchor` (lát 275) vì
    /// mô tả của nó có thể thiếu phần (OFFSET...) mà AST còn theo được.
    var firstAreaIncludingUnion: (sheet: String, range: CellRange)? {
        if case .union(let parts) = self, let first = parts.first { return first.firstArea }
        return firstArea
    }

    /// Số vùng của mô tả (cho AREAS — M7 lát 314): một sheet = 1, 3D =
    /// số sheet (quy ước lát 106), hợp nhất = tổng các phần; tràn 3D =
    /// số cửa sổ (một mỗi sheet, lát 319).
    var areaCount: Int {
        switch self {
        case .single: return 1
        case .multi(let sheets, _): return sheets.count
        case .union(let parts): return parts.reduce(0) { $0 + $1.areaCount }
        case .spill3D(let windows): return windows.count
        }
    }

    /// Mở rộng mô tả thành các biểu thức `.range` một sheet (3D tách
    /// từng sheet, hợp nhất mở từng phần) để `unionValue` xếp lưới
    /// `.areas` từ các vùng đã giao (M7 lát 314); tràn 3D mở từng cửa
    /// sổ (lát 319).
    func rangeExprs() -> [FormulaExpr] {
        switch self {
        case .single(let s, let r): return [.range(sheet: s, range: r)]
        case .multi(let sheets, let r): return sheets.map { .range(sheet: $0, range: r) }
        case .union(let parts): return parts.flatMap { $0.rangeExprs() }
        case .spill3D(let windows): return windows.map { .range(sheet: $0.sheet, range: $0.range) }
        }
    }

    /// Giao của cửa sổ tràn 3D với một mô tả khác, theo từng sheet:
    /// chỉ giữ cửa sổ có sheet chung và hộp giao không rỗng. Hợp nhất
    /// phân phối qua từng phần (phần trùng sheet có thể đếm trùng —
    /// như giao hợp nhất ở lát 314, Excel cũng đếm trùng phần giao
    /// nhau của hợp nhất).
    private func spill3DIntersectionHits(windows: [(sheet: String, range: CellRange)],
                                         with o: ReferenceDescriptor) -> [(sheet: String, range: CellRange)] {
        switch o {
        case .single(let s, let r):
            return windows.compactMap { w in
                guard w.sheet.caseInsensitiveCompare(s) == .orderedSame,
                      let box = w.range.intersection(r) else { return nil }
                return (w.sheet, box)
            }
        case .multi(let sheets, let r):
            return windows.compactMap { w in
                guard sheets.contains(where: { $0.caseInsensitiveCompare(w.sheet) == .orderedSame }),
                      let box = w.range.intersection(r) else { return nil }
                return (w.sheet, box)
            }
        case .union(let parts):
            return parts.flatMap { spill3DIntersectionHits(windows: windows, with: $0) }
        case .spill3D(let other):
            return windows.compactMap { w in
                guard let ow = other.first(where: { $0.sheet.caseInsensitiveCompare(w.sheet) == .orderedSame }),
                      let box = w.range.intersection(ow.range) else { return nil }
                return (w.sheet, box)
            }
        }
    }

    /// Thu gọn các cửa sổ còn lại sau giao: rỗng → nil (tầng gọi dịch
    /// thành #NULL!); một cửa sổ → `.single`; nhiều cửa sổ cùng hộp →
    /// `.multi`; còn lại giữ `.spill3D`.
    private static func collapseSpill3D(_ hits: [(sheet: String, range: CellRange)]) -> ReferenceDescriptor? {
        guard !hits.isEmpty else { return nil }
        if hits.count == 1 { return .single(sheet: hits[0].sheet, range: hits[0].range) }
        if hits.allSatisfy({ $0.range == hits[0].range }) {
            return .multi(sheets: hits.map { $0.sheet }, range: hits[0].range)
        }
        return .spill3D(windows: hits)
    }

    /// Giao của hai mô tả: tập sheet chung (giữ thứ tự workbook) + hộp
    /// giao của hai vùng; nil khi không giao nhau (tập sheet rỗng hoặc
    /// vùng không chồng lấn) — tầng gọi dịch thành #NULL!.
    /// M7 lát 314: phân phối qua hợp nhất — hợp nhất giao X = hợp nhất
    /// từng phần giao X (phần không giao bị bỏ); còn đúng một phần thì
    /// suy về chính phần đó, không bọc `.union`.
    /// M7 lát 319: tràn 3D giao X = các cửa sổ còn lại sau giao theo
    /// từng sheet (thu gọn qua `collapseSpill3D`); một sheet giao X =
    /// giao đối xứng (nhờ `o.intersection(self)`).
    func intersection(_ o: ReferenceDescriptor) -> ReferenceDescriptor? {
        switch self {
        case .union(let parts):
            let hits = parts.compactMap { $0.intersection(o) }
            guard !hits.isEmpty else { return nil }
            if hits.count == 1 { return hits[0] }
            return .union(hits)
        case .spill3D(let windows):
            return Self.collapseSpill3D(spill3DIntersectionHits(windows: windows, with: o))
        case .single, .multi:
            switch o {
            case .union(let parts):
                let hits = parts.compactMap { self.intersection($0) }
                guard !hits.isEmpty else { return nil }
                if hits.count == 1 { return hits[0] }
                return .union(hits)
            case .spill3D:
                return o.intersection(self)
            case .single, .multi:
                let aSheets: [String]
                switch self {
                case .single(let s, _): aSheets = [s]
                case .multi(let ss, _): aSheets = ss
                case .union: return nil // không tới được (đã rẽ nhánh trên)
                case .spill3D: return nil // không tới được (đã rẽ nhánh trên)
                }
                let bSheets: [String]
                switch o {
                case .single(let s, _): bSheets = [s]
                case .multi(let ss, _): bSheets = ss
                case .union: return nil // không tới được (đã rẽ nhánh trên)
                case .spill3D: return nil // không tới được (đã rẽ nhánh trên)
                }
                let common = aSheets.filter { s in
                    bSheets.contains { $0.caseInsensitiveCompare(s) == .orderedSame }
                }
                guard !common.isEmpty,
                      let aBox = range, let bBox = o.range,
                      let box = aBox.intersection(bBox) else { return nil }
                if common.count == 1 { return .single(sheet: common[0], range: box) }
                return .multi(sheets: common, range: box)
            }
        }
    }
}

/// Hộp tham chiếu giữ tập ô đang được `spillCellValue` dò tràn (M7 lát 230):
/// `FormulaEvaluator` là struct nên `var sub = self` sao chép mọi trường giá
/// trị — hộp này phải là tham chiếu để các phạm vi con cùng thấy một tập đang
/// dò (như `spillInProgress` được chép tay ở các điểm tạo phạm vi mới).
final class SpillProbeBox {
    var cells: Set<CellAddress> = []
}

/// Bộ tính giá trị cho AST. Không có hiệu ứng phụ; mọi lỗi trở thành `.error("#...")`.
struct FormulaEvaluator {
    let context: FormulaContext
    /// Biến cục bộ của LET (khóa đã viết hoa); rỗng ngoài LET.
    var env: [String: EvalValue] = [:]
    /// Neo tràn của biến LET/LAMBDA giữ vùng tràn (M7 lát 114): khóa đã viết
    /// hoa → (tên sheet chuẩn hóa, ô neo của `D1#`). Chỉ ghi khi giá trị gán
    /// đến từ biểu thức tràn (`.spill` hoặc tên đã giữ neo); gán lại bằng giá
    /// trị khác thì xóa — nếu không OFFSET sẽ dùng nhầm neo cũ. Đồng bộ với
    /// `env` ở letCall/applyLambdaValues; xóa khi `env` bị đặt lại
    /// (definedNameCall) để tên ngoài phạm vi không lọt vào.
    var spillAnchors: [String: (sheet: String, anchor: CellReference)] = [:]
    /// Neo tràn 3D của biến LET/LAMBDA giữ tràn 3D (M7 lát 150): khóa đã
    /// viết hoa → neo riêng từng sheet của `S1:S3!A1#` (cùng ô neo trên mọi
    /// sheet, hoặc khác ô khi neo là tên — như `S1:S3!Tong#`, lát 139).
    /// Song song với `spillAnchors` (một sheet): biến chỉ giữ một trong
    /// hai — gán lại bằng giá trị khác thì xóa cả hai, tránh dùng nhầm neo
    /// cũ; đồng bộ với `env` ở letCall/applyLambdaValues; xóa khi `env` bị
    /// đặt lại (definedNameCall/rebasedEvaluator giữ nguyên phạm vi).
    var spillAnchors3D: [String: [(sheet: String, ref: CellReference)]] = [:]
    /// Cửa sổ tràn 3D của biến LET/LAMBDA ràng buộc giá trị OFFSET/INDEX
    /// trên tràn 3D (M7 lát 155): khóa đã viết hoa → vùng đã dịch/chọn
    /// trên từng sheet của `OFFSET(S1:S3!A1#,r,c[,h[,w]])` /
    /// `INDEX(S1:S3!A1#,r,c)` (trực tiếp, qua tên có công thức OFFSET/
    /// INDEX, hoặc qua biến đã giữ cửa sổ). Song song với
    /// `spillAnchors3D` (tràn neo tại một ô): biến chỉ giữ một trong ba
    /// — gán lại bằng giá trị khác thì xóa cả ba, tránh dùng nhầm cửa sổ
    /// cũ; đồng bộ với `env` ở letCall/applyLambdaValues; xóa khi `env`
    /// bị đặt lại (definedNameCall/rebasedEvaluator giữ nguyên phạm vi).
    /// Lưới đọc lại theo vùng đã ghi (kể cả ô tràn qua `valueAt`) nên
    /// đổi công thức neo giữa thì tính lại theo.
    var spillWindows3D: [String: [(sheet: String, range: CellRange)]] = [:]
    /// Cửa sổ một sheet của biến LET/LAMBDA ràng buộc giá trị OFFSET
    /// trên tràn (M7 lát 203): khóa đã viết hoa → vùng đã dịch của
    /// `OFFSET(D1#,r,c[,h[,w]])` (trực tiếp, qua nhánh IF/IFS/SWITCH/
    /// CHOOSE được chọn, qua tên có công thức OFFSET/IF-nhánh-OFFSET,
    /// hoặc qua biến đã giữ cửa sổ). Song song với `spillAnchors`
    /// (tràn neo tại một ô): biến chỉ giữ một trong năm — gán lại bằng
    /// giá trị khác thì xóa cả năm, tránh dùng nhầm cửa sổ cũ; đồng bộ
    /// với `env` ở letCall/applyLambdaValues; xóa khi `env` bị đặt lại
    /// (definedNameCall/rebasedEvaluator giữ nguyên phạm vi). Lưới là
    /// giá trị mảng đã gán trong `env` nên đổi công thức neo giữa thì
    /// tính lại theo.
    var spillWindows: [String: (sheet: String, range: CellRange)] = [:]
    /// Lỗi đầu mút của cửa sổ tràn 3D mà biến LET/LAMBDA ràng buộc (M7
    /// lát 163): khóa đã viết hoa → mã lỗi (`#REF!`...) của đầu mút
    /// OFFSET/INDEX trên tràn 3D khi gán — vd. `INDEX(S1:S3!A1#,3,1)`
    /// vượt lưới S2/S3 (2 hàng) nên đầu mút ném #REF!, nhưng giá trị
    /// vô hướng của INDEX trên lưới xếp chồng (= 3) vẫn tính được nên
    /// `threeDSpillWindows` trả nil mà không ghi cửa sổ; biến khi đó
    /// chỉ giữ vô hướng và `vung:vung` cho #VALUE! thay vì #REF! như
    /// tên trực tiếp. Ghi lỗi song song với `spillWindows3D`: biến chỉ
    /// giữ một trong bốn — gán lại bằng giá trị khác thì xóa cả bốn;
    /// dùng biến làm đầu mút `:` / qua OFFSET thì ném lại mã đã ghi,
    /// dùng làm giá trị thì vẫn là vô hướng như cũ. Đồng bộ với `env`
    /// ở letCall/applyLambdaValues; xóa khi `env` bị đặt lại
    /// (definedNameCall/rebasedEvaluator giữ nguyên phạm vi).
    var spillWindowErrors3D: [String: String] = [:]
    /// Vùng thường một sheet của biến LET/LAMBDA ràng buộc giá trị là
    /// nhánh IF/IFS/SWITCH/CHOOSE chọn vùng, lời gọi LAMBDA trả vùng,
    /// hay LET lồng nhau giữ vùng (M7 lát 309): khóa đã viết hoa →
    /// vùng (sheet đã chuẩn hóa, range) của `plainRangeRef`. Song song
    /// với năm neo tràn/cửa sổ — biến chỉ giữ một trong sáu: gán lại
    /// bằng giá trị khác thì xóa cả sáu, tránh dùng nhầm vùng cũ.
    /// `eval` của nhánh IF trải `.ref` thành `.array` (`ifScalarCond`,
    /// lát 117) nên `env` chỉ giữ mảng giá trị — bản đồ này giữ lại
    /// tham chiếu để OFFSET/CELL/ROW/COLUMN/AREAS/`:` dùng như vùng
    /// thường. Giá trị trong `env` KHÔNG ĐỔI nên ngữ cảnh giá trị giữ
    /// nguyên (lát 308 mục (h)/(i)). Đồng bộ với `env` ở
    /// letCall/applyLambdaValues/letEndpoint/lambdaEndpoint; xóa khi
    /// `env` bị đặt lại (definedNameCall) để tên ngoài phạm vi
    /// không lọt.
    var plainRefs: [String: (sheet: String, range: CellRange)] = [:]
    /// Mô tả tham chiếu của biến LET/LAMBDA ràng buộc giá trị là tham
    /// chiếu vùng 3D thường (`S1:S3!A2:B3`), giao nhau, hợp nhất hay
    /// tràn một sheet (M7 lát 322): khóa đã viết hoa → mô tả của biểu
    /// thức gán (qua `referenceDescriptor` khi gán — không qua eval
    /// `.areas` vì eval đã xếp lưới, mất ranh giới vùng). Song song với
    /// sáu bản đồ neo/cửa sổ/vùng thường — biến chỉ giữ một trong bảy:
    /// gán lại bằng giá trị khác thì xóa cả bảy, tránh dùng nhầm mô tả
    /// cũ. Chỉ `referenceDescriptor` (mô tả) đọc bản đồ này; giá trị
    /// vẫn đi qua `env` như cũ. Đồng bộ với `env` ở
    /// letCall/applyLambdaValues; xóa khi `env` bị đặt lại
    /// (definedNameCall) để tên ngoài phạm vi không lọt.
    var descriptorRefs: [String: ReferenceDescriptor] = [:]
    /// Biến LET/LAMBDA ràng buộc giá trị là tham chiếu cấu trúc của
    /// bảng (M7 lát 401): khóa đã viết hoa. Song song với bảy bản đồ
    /// trên nhưng độc lập (biến giữ vùng thường/mô tả vẫn có thể là
    /// gốc cấu trúc): họ hồi quy cặp (pairedNumbers) và hồi quy
    /// (regressionData) phải nhận tham chiếu cấu trúc là tham chiếu
    /// vùng như Excel — ô chữ/logic/rỗng bị bỏ cùng cặp/quan sát
    /// thay vì ép #VALUE! như mảng. Đồng bộ với `env` ở
    /// letCall/applyLambdaValues; xóa khi `env` bị đặt lại
    /// (definedNameCall) như `descriptorRefs`.
    var structuredRefs: Set<String> = []
    /// Biến LET/LAMBDA ràng buộc giá trị là giao khoảng trắng của
    /// các tham chiếu (M7 lát 408): khóa đã viết hoa. Song song với
    /// `structuredRefs` (lát 401) nhưng cho gốc giao: họ hồi quy
    /// cặp (pairedNumbers) và hồi quy (regressionData) phải nhận
    /// giao là tham chiếu vùng như Excel — ô chữ/logic/rỗng bị bỏ
    /// cùng cặp/quan sát thay vì ép #VALUE! như mảng, kể cả giao
    /// da vùng chứa cột chữ qua biến/tham số. Đồng bộ với `env` ở
    /// letCall/applyLambdaValues; xóa khi `env` bị đặt lại
    /// (definedNameCall) như `structuredRefs`.
    var intersectRefs: Set<String> = []
    /// Vị trí ô đang tính + gốc vùng mảng — chỉ đặt cho ô thuộc công thức mảng (CSE);
    /// bật giao ngầm (implicit intersection) trong scalar(). Công thức thường: nil —
    /// mảng nhiều phần tử lấy góc trên-trái (M7 lát 90), vùng nhiều ô vẫn #VALUE!.
    var position: CellReference? = nil
    var arrayOrigin: CellReference? = nil
    /// M7 lat 427: do sau ngu canh ep mang (SUMPRODUCT/INDEX doi so
    /// mang qua grid()/index()) — trong ngu canh nay ham vo huong
    /// nang tren vung thuong nhu Excel (SUMPRODUCT(--ISNUMBER(B:B))
    /// dem so trong cot); o thuong khong ep mang van giao ngam/
    /// #VALUE! nhu khoa lat 321/90.
    var arrayForcedDepth: Int = 0

    /// Danh gia bieu thuc trong ngu canh ep mang (lat 427).
    func evalForced(_ e: FormulaExpr) -> EvalValue {
        var sub = self
        sub.arrayForcedDepth += 1
        return sub.eval(e)
    }
    /// Vị trí ô chứa công thức thường — chỉ dùng cho toán tử "@" (M7 lát 36);
    /// engine đặt luôn (khác `position` chỉ đặt cho công thức mảng CSE).
    var intersectAnchor: CellReference? = nil
    /// Tên hằng/công thức đang được mở (M7 lát 17): chặn vòng tên A→B→A thành #REF!.
    var nameStack: Set<String> = []
    /// Độ sâu lồng gọi lambda đang chạy (M7 lát 28): chặn đệ quy vô hạn tràn ngăn xếp.
    var lambdaDepth: Int = 0
    /// Tên tham số LAMBDA đang trong phạm vi (M7 lát 87, cho ISOMITTED): hợp
    /// của tham số các lambda bao ngoài tại điểm gọi + tham số lambda hiện tại.
    /// Biến LET không nằm trong tập này → ISOMITTED(biến LET) = #VALUE!.
    var lambdaParamNames: Set<String> = []
    /// Độ sâu lồng toán tử tràn "#" đang chạy (M7 lát 37): chuỗi tràn A1#→B1#→…
    /// luôn hữu hạn nhờ sắp topo ở tầng engine, đây chỉ là đai an toàn.
    var spillDepth: Int = 0
    /// Cờ phạm vi cho `threeDSpillRangeEndpoint` (M7 lát 229): chỉ đường
    /// `:` 3D (`threeDSpillRangeOp`) mới nhận vùng 3D thường (`.range3D`)
    /// làm đầu mút; các đường OFFSET/INDEX/... qua cùng hàm chỉ nhận đầu
    /// mút tràn — vùng thường ở đó vẫn #VALUE! như các test đã khóa (vd.
    /// `OFFSET(CHOOSE(2,tran-3D,vung-3D-thuong),1,0)`). Mặc định false;
    /// `var sub = self` mang cờ theo qua LET/`.apply` nên mọi đệ quy
    /// trong `:` vẫn thấy; bản sao dùng riêng trong `threeDSpillRangeOp`
    /// nên cờ không lọt sang `offset()` hay các đường khác.
    var allowPlain3DRangeEndpoint = false
    /// Neo đang được tính tràn trong chuỗi đánh giá hiện tại (M7 lát 125,
    /// sửa treo): `spillCellValue`/`spillOverlay` gọi lại tràn của neo khi
    /// công thức neo đọc ô trống kề tràn — không có tập này, cùng một neo
    /// được tính lại theo cấp số nhân qua các cửa sổ A1:ô (treo ở
    /// testBridgeLoadsWorkbookDefinedNames: B2 ↔ E2 ↔ C2 trên 2 sheet).
    var spillInProgress: Set<CellAddress> = []
    /// Ô đang được `spillCellValue` dò tràn (M7 lát 230, #11 lỗi 3): cùng một ô
    /// trống được nhiều neo cùng tham chiếu (vd. 9 công thức cùng đọc Z9) thì
    /// cây đánh giá phình theo cấp số nhân qua các neo KHÁC nhau — `spillInProgress`
    /// (lát 125) chỉ chặn cùng một neo nên không cắt được vòng này (treo ở
    /// probe lát 230: `=Z9` + 8 công thức khác cùng đọc Z9). Hộp tham chiếu để
    /// `var sub = self` chia sẻ qua mọi phạm vi con; ô đang dò thì lần dò lồng
    /// trả nil ngay (coi như không phải ô tràn — đúng xấp xỉ vì neo phụ thuộc
    /// chính ô đó không thể là nguồn tràn của nó trong cùng lượt dò).
    var spillProbe = SpillProbeBox()
    /// Giới hạn của engine (không phải Excel): đệ quy lambda sâu hơn thì #VALUE!.
    /// M7 lát 230: bản debug khung ngăn xếp lớn gấp ~2 lần bản release nên giới
    /// hạn 512 (an toàn ở release) tràn ngăn xếp 8 MB ở debug
    /// (`testLambdaRecursiveDefinedName` sập — đã đo: dùng 8,0–8,5 MB ở 512 cấp,
    /// 256 cấp chỉ ~4,2 MB). Giới hạn debug 256 giữ đúng mục đích của nó
    /// (chặn đệ quy vô hạn tràn ngăn xếp) ở cả hai cấu hình; test sâu nhất
    /// hiện chỉ tới 100 cấp (DOWN(100)), bản release vẫn giữ 512 như cũ.
    #if DEBUG
    private static let maxLambdaDepth = 256
    #else
    private static let maxLambdaDepth = 512
    #endif
    /// Giới hạn chuỗi tràn lồng nhau (M7 lát 37): sâu hơn thì #VALUE!.
    /// Nội bộ module (không private) để `offsetSpillAnchor` (lát 113, file
    /// khác) dùng chung một giới hạn.
    static let maxSpillDepth = 128
    /// Ngân sách ngăn xếp (byte) cho đệ quy lambda, tính từ lần gọi lambda ngoài cùng. Độ sâu 512 cần ~0,4 MB ở bản release nhưng
    /// 2–4 MB ở bản debug (đo trên Linux; luồng chính Windows chỉ có 1 MB, luồng phụ iOS 512 KB) nên giới hạn độ sâu một mình
    /// KHÔNG đủ chặn tràn ngăn xếp: dùng hết ngân sách thì #VALUE! như khi quá độ sâu. Mặc định thận trọng cho luồng nhỏ;
    /// `FormulaEngine.recalculate()` chạy trên luồng riêng có ngăn xếp lớn và nâng ngân sách tương ứng.
    public static let defaultLambdaStackBudget = 192 * 1024
    var stackBudget: Int = FormulaEvaluator.defaultLambdaStackBudget
    var lambdaStackBase: UInt = 0

    /// Địa chỉ gần đỉnh ngăn xếp hiện tại (ngăn xếp mọc xuống trên mọi nền tảng được hỗ trợ: x86-64, arm64).
    @inline(never)
    static func stackAddress() -> UInt {
        var marker: UInt8 = 0
        return withUnsafeMutablePointer(to: &marker) { UInt(bitPattern: $0) }
    }

    func evaluate(_ expr: FormulaExpr) -> CellValue {
        evaluateWithSpillShape(expr).value
    }

    /// Kết quả kèm hình dạng tràn (M7 lát 111): công thức thường trả mảng
    /// nhiều ô thì (số hàng, số cột) để tầng engine kiểm tra vùng tràn bị
    /// chặn → #SPILL!. Trong CSE (position/arrayOrigin có) hoặc kết quả
    /// không phải mảng tràn thì hình dạng là nil.
    /// M7 lát 127: trả thêm `spillGrid` (lưới tràn đầy đủ) để tầng engine
    /// xây chỉ mục tràn cho `value()` đọc trực tiếp ô tràn; nil khi
    /// không tràn (cùng điều kiện như hình dạng).
    func evaluateWithSpillShape(_ expr: FormulaExpr) -> (value: CellValue, spillRows: Int?, spillCols: Int?, spillGrid: [[CellValue]]?) {
        let v = eval(expr)
        // M7 lát 90: hợp nhất (A1,B2) là tham chiếu nhiều vùng, không phải mảng
        // tràn — ở ô đơn (không CSE) nó giữ #VALUE! như nhánh .ref, không lấy
        // góc trên-trái; giao nhau ngầm cho hợp nhất là việc lát sau (LO cũng
        // trả #VALUE! cho =(A1,B2) ở mọi hàng — probe-lat90).
        // M7 lát 106: tham chiếu 3D cũng vậy — nhiều vùng, không phải mảng tràn.
        if position == nil, arrayOrigin == nil, isMulti(v) {
            switch expr {
            case .union, .range3D: return (.error(FormulaErrors.value), nil, nil, nil)
            default: break
            }
        }
        var value = scalar(v)
        // M7 lát 230 (#11 lỗi 3, Windows 20/11): công thức trả thẳng tham chiếu
        // tới ô trống (hoặc ô chứa "") thì Excel hiện 0, không phải rỗng —
        // `=Z9` (Z9 trống) = 0, `=H1` (H1="") = 0. Chỉ ép ở kết quả cuối của
        // ô công thức THƯỜNG (position/arrayOrigin nil): bên trong biểu thức,
        // ô trống vẫn là `.empty` (nên `=Z9&"x"` = "x" chứ không phải "0x",
        // ISBLANK(Z9) vẫn TRUE); ô tràn/CSE cũng giữ `.empty` (hàng tổng phụ
        // GROUPBY/PIVOTBY, `:` qua tràn, vùng thường phủ tràn — các test đã
        // khóa đều chờ `.empty` ở đó; ép cả lưới làm 83 test hỏng).
        if position == nil, arrayOrigin == nil {
            if value == .empty {
                value = .number(0)
            } else if case .ref(_, let r) = v, r.start == r.end, value == .string("") {
                // Tham chiếu trần tới ô chứa "" (vd. `=H1`, H1=`""`) cũng hiện 0
                // như Excel (quy ước `=IF(A1="","",A1)` tồn tại vì thế); giá trị ""
                // đi qua hàm (`=IF(TRUE,"",1)`) thì giữ "" — chỉ `.ref` mới ép.
                value = .number(0)
            }
        }
        // Chỉ mảng thật (.array) mới tràn; vùng nhiều ô (.ref) và hợp nhất
        // (.areas) ở ô thường đã → #VALUE! như cũ, không có hình tràn.
        guard position == nil, arrayOrigin == nil,
              case .array(let rows) = v,
              rows.count > 1 || (rows.first?.count ?? 0) > 1 else {
            return (value, nil, nil, nil)
        }
        return (value, rows.count, rows.first?.count ?? 0, rows)
    }

    /// Các sheet trong khoảng 3D (đã chuẩn hóa, theo thứ tự workbook); nil nếu
    /// sheet không tồn tại hoặc thứ tự đảo (Excel → #REF!, M7 lát 106).
    /// Không `private` để FormulaFunctionsSlice2 dùng chung.
    func threeDSheets(first: String, last: String) -> [String]? {
        guard let f = context.resolveSheet(first), let l = context.resolveSheet(last),
              let i = context.sheetNames.firstIndex(where: { $0.caseInsensitiveCompare(f) == .orderedSame }),
              let j = context.sheetNames.firstIndex(where: { $0.caseInsensitiveCompare(l) == .orderedSame }),
              i <= j else { return nil }
        return Array(context.sheetNames[i...j])
    }

    /// Mở rộng `:` giữa hai ô/vùng viết thẳng có định rõ sheet khác nhau thành
    /// tham chiếu 3D (M7 lát 122): (sheet theo thứ tự workbook, hộp bao hai đầu
    /// mút). Nil khi không phải dạng 3D — cùng sheet, đầu mút là biểu thức
    /// (INDEX/OFFSET/...), có tràn, hoặc sheet không tồn tại (đường thường sẽ
    /// trả #REF!/#VALUE! đúng). Thứ tự sheet đảo → nil (đường thường trả #REF!
    /// qua `threeDSheets` ở `rangeOpValue`, như lát 106). Dùng trong `flatten`
    /// để hàm tổng hợp trải thưa từng sheet như `.range3D` (lát 106), tránh
    /// trải lưới khi cột/hàng nguyên 3D.
    func rangeOp3DExpansion(_ a: FormulaExpr, _ b: FormulaExpr) -> (sheets: [String], box: CellRange)? {
        func endpoint(_ e: FormulaExpr) -> (sheet: String, range: CellRange)? {
            switch e {
            case .cell(let sh, let r):
                guard let s = context.resolveSheet(sh) else { return nil }
                return (s, CellRange(r, r))
            case .range(let sh, let r):
                guard let s = context.resolveSheet(sh) else { return nil }
                return (s, r)
            default:
                return nil
            }
        }
        guard let l = endpoint(a), let r = endpoint(b),
              l.sheet.caseInsensitiveCompare(r.sheet) != .orderedSame,
              let sheets = threeDSheets(first: l.sheet, last: r.sheet) else { return nil }
        let box = CellRange(
            CellReference(column: min(l.range.start.column, r.range.start.column),
                          row: min(l.range.start.row, r.range.start.row)),
            CellReference(column: max(l.range.end.column, r.range.end.column),
                          row: max(l.range.end.row, r.range.end.row)))
        return (sheets, box)
    }

    /// Bản sao của evaluator với sheet hiện tại đổi sang `sheet` (M7 lát 102):
    /// giữ nguyên biến LET/LAMBDA, vị trí giao ngầm/tràn và ngăn xếp tên; chỉ
    /// đổi sheet dùng để phân giải tham chiếu không định rõ trong biểu thức đích
    /// của tên có định rõ sheet.
    private func rebasedEvaluator(to sheet: String) -> FormulaEvaluator {
        var sub = FormulaEvaluator(context: context.rebased(to: sheet))
        sub.env = env
        sub.spillAnchors = spillAnchors
        sub.spillAnchors3D = spillAnchors3D
        sub.spillWindows3D = spillWindows3D
        sub.spillWindows = spillWindows
        sub.spillWindowErrors3D = spillWindowErrors3D
        sub.descriptorRefs = descriptorRefs
        sub.structuredRefs = structuredRefs
        sub.intersectRefs = intersectRefs
        sub.position = position
        sub.arrayOrigin = arrayOrigin
        sub.intersectAnchor = intersectAnchor
        sub.nameStack = nameStack
        sub.spillInProgress = spillInProgress
        sub.spillProbe = spillProbe
        sub.lambdaDepth = lambdaDepth
        sub.lambdaParamNames = lambdaParamNames
        sub.spillDepth = spillDepth
        return sub
    }

    // MARK: Cốt lõi

    func eval(_ e: FormulaExpr) -> EvalValue {
        switch e {
        case .number(let d): return .scalar(.number(d))
        case .string(let s): return .scalar(.string(s))
        case .bool(let b): return .scalar(.bool(b))
        case .error(let s): return .scalar(.error(s))
        case .empty, .emptyValue: return .scalar(.empty)
        case .array(let rows): return .array(rows)
        case .name(let n):
            if let v = env[n.uppercased()] { return v }
            // M7: tên vùng — cục bộ sheet rồi workbook; sheet đích không còn → #REF!.
            if let (sh, r) = context.definedNameTarget(n) {
                guard let s = context.resolveSheet(sh) else { return .scalar(.error(FormulaErrors.ref)) }
                return .ref(sheet: s, range: r)
            }
            // M7 lát 103: tên bảng trần = toàn bảng [#All] (probe-lat103:
            // SUM(Bang1)=120 gồm cả hàng tổng; chưa kiểm bằng Excel thật — #11).
            if let t = context.table(named: n) {
                guard let s = context.resolveSheet(t.sheet) else { return .scalar(.error(FormulaErrors.ref)) }
                return .ref(sheet: s, range: t.ref)
            }
            // M7 lát 17: tên hằng/công thức — tính biểu thức đích; vòng tên → #REF!.
            if let ex = context.definedNameExpr(n) {
                let key = n.uppercased()
                guard !nameStack.contains(key) else { return .scalar(.error(FormulaErrors.ref)) }
                var sub = self
                sub.nameStack.insert(key)
                return sub.eval(ex)
            }
            return .scalar(.error(FormulaErrors.name))
        case .structuredRef(let tableName, let sections, let columns):
            // M7 lát 103: bảng lạ / cột lạ → #REF! (Excel; LO trả #VALUE! /
            // #NAME? — khác biệt đã biết, probe-lat103); `#This Row` ngoài
            // vùng dữ liệu → #VALUE!; vùng rỗng → ô trống (SUM = 0).
            guard let t = context.table(named: tableName) else { return .scalar(.error(FormulaErrors.ref)) }
            guard let sheet = context.resolveSheet(t.sheet) else { return .scalar(.error(FormulaErrors.ref)) }
            // M7 lát 396: `#This Row` chỉ hợp lệ khi ô công thức nằm
            // trên cùng sheet với bảng (Excel → #VALUE! từ sheet
            // khác); trước đây chỉ kiểm hàng nên sheet khác cùng hàng
            // vẫn trả giá trị của bảng.
            let anchorRow = context.currentSheet.caseInsensitiveCompare(sheet) == .orderedSame
                ? (intersectAnchor?.row ?? position?.row) : nil
            guard let parts = t.ranges(sections: sections, columns: columns,
                                       anchorRow: anchorRow) else {
                return .scalar(.error(FormulaErrors.ref))
            }
            if parts.isEmpty {
                if sections.contains(.thisRow) { return .scalar(.error(FormulaErrors.value)) }
                return .scalar(.empty)
            }
            if parts.count == 1 { return .ref(sheet: sheet, range: parts[0]) }
            let merged = mergeRanges(parts)
            if merged.count == 1 { return .ref(sheet: sheet, range: merged[0]) }
            return unionValue(merged.map { .range(sheet: sheet, range: $0) })
        case .qualifiedName(let sh, let n):
            // M7 lát 102: tên có định rõ sheet — sheet không còn → #REF!;
            // cục bộ trước, workbook sau (Excel; LibreOffice chỉ tìm cục bộ —
            // khác biệt đã biết của oracle, probe-lat102); tên lạ → #NAME?.
            // Biểu thức đích tính trong ngữ cảnh sheet được định rõ.
            // M7 lát 230 (#11 lỗi 4): tên trên sổ ngoài → #NAME? (giữ đệm).
            guard let scope = context.resolveSheet(sh) else {
                return .scalar(.error(FormulaEvaluator.missingSheetError(sh)))
            }
            if let (tsh, r) = context.definedNameTarget(scopeSheet: scope, name: n) {
                guard let s = context.resolveSheet(tsh) else { return .scalar(.error(FormulaErrors.ref)) }
                return .ref(sheet: s, range: r)
            }
            if let ex = context.definedNameExpr(scopeSheet: scope, name: n) {
                let key = "\(scope.uppercased())!\(n.uppercased())"
                guard !nameStack.contains(key) else { return .scalar(.error(FormulaErrors.ref)) }
                var sub = rebasedEvaluator(to: scope)
                sub.nameStack.insert(key)
                return sub.eval(ex)
            }
            return .scalar(.error(FormulaErrors.name))
        case .cell(let sh, let r):
            // M7 lát 230 (#11 lỗi 4): sổ ngoài → #NAME? (giữ giá trị đệm),
            // sheet nội bộ không tồn tại → #REF! như cũ.
            guard let s = context.resolveSheet(sh) else {
                return .scalar(.error(FormulaEvaluator.missingSheetError(sh)))
            }
            return .ref(sheet: s, range: CellRange(r, r))
        case .range(let sh, let r):
            guard let s = context.resolveSheet(sh) else {
                return .scalar(.error(FormulaEvaluator.missingSheetError(sh)))
            }
            return .ref(sheet: s, range: r)
        case .range3D(let first, let last, let r):
            // M7 lát 230 (#11 lỗi 4): tham chiếu 3D sang sổ ngoài → #NAME?.
            if FormulaEvaluator.isExternalSheetPair(first, last) {
                return .scalar(.error(FormulaErrors.name))
            }

            // M7 lát 106: cùng vùng trên các sheet liên tiếp; một sheet =
            // tham chiếu thường; nhiều sheet = xếp chồng như hợp nhất (các
            // hàm tổng hợp dùng flatten nên vẫn đi đường thưa, không trải lưới).
            guard let sheets = threeDSheets(first: first, last: last) else {
                // M7 lát 122: `A1:Other!B2` bị heuristic 3D ở parser (lát 106)
                // xếp thành `.range3D(firstSheet: "A1")` vì "A1" trông như tên
                // sheet (parser không biết tên sheet). Khi `first` không phải
                // tên sheet mà là một ô, đây thực chất là `:` giữa ô trên sheet
                // hiện tại và vùng có định rõ sheet → đi đường `rangeOp`
                // (thành 3D từ sheet hiện tại, hoặc vùng thường nếu cùng sheet).
                // Góc hẹp: dạng nháy `'S1:S3'!A1` với S1 không tồn tại cũng rơi
                // vào đây (thay vì #REF! như Excel) — chấp nhận, vì AST không
                // ghi lại dạng nháy; tệp hợp lệ luôn có đủ sheet.
                if let cell = CellReference(first),
                   context.resolveSheet(last) != nil {
                    return rangeOpValue(.cell(sheet: nil, ref: cell),
                                        .range(sheet: last, range: r))
                }
                // M7 lát 221: `Tên:S1!B3` bị heuristic 3D ở parser (lát 106)
                // xếp thành `.range3D(firstSheet: "Tên")` vì "Tên" trông như
                // tên sheet (parser không biết tên sheet/tên định nghĩa).
                // Khi `first` không phải tên sheet mà là tên định nghĩa
                // (vùng/công thức/bảng), đây thực chất là `:` giữa tên và
                // vùng có định rõ sheet → đi đường `rangeOp` như fallback
                // ô ở trên (lát 122). Tên lạ (không phải sheet, không phải
                // tên định nghĩa) vẫn #REF! như cũ.
                if context.resolveSheet(first) == nil,
                   context.resolveSheet(last) != nil,
                   context.definedNameTarget(first) != nil || context.definedNameExpr(first) != nil || context.table(named: first) != nil {
                    return rangeOpValue(.name(first), .range(sheet: last, range: r))
                }
                return .scalar(.error(FormulaErrors.ref))
            }
            if sheets.count == 1 { return .ref(sheet: sheets[0], range: r) }
            return unionValue(sheets.map { .range(sheet: $0, range: r) }, plain3D: true)
        case .rangeOp(let a, let b):
            return rangeOpValue(a, b)
        case .spaceIntersect(let a, let b):
            return spaceIntersectValue(a, b)
        case .unary(let op, let x):
            let inner = eval(x)
            // M7 lát 108: toán tử đơn trên tham chiếu 3D thường → #VALUE!
            // (như phép hai ngôi — 3D không phải mảng tràn). M7 lat 413:
            // hop nhat tran (`.areas` plain3D=false) ap theo tung o luoi
            // xep chong nhu `.array` (cung duong liftScalar lat 374/377).
            if case .areas = inner, isPlain3DBlocked(inner, x) {
                return .scalar(.error(FormulaErrors.value))
            }
            // `--(vùng="a")`, `-vùng`: dấu trừ đơn áp lên từng phần tử của mảng/vùng (như Excel).
            if isMulti(inner), let rows = materialize(inner) {
                return .array(rows.map { $0.map { unaryValue(op, $0) } })
            }
            return .scalar(unaryValue(op, scalar(inner)))
        case .percent(let x):
            // M7 lat 413: % ap theo tung o nhu toan tu don (hop nhat tran
            // xep chong nhu `.array`; 3D thuong -> #VALUE! nhu lat 108).
            let inner = eval(x)
            if case .areas = inner, isPlain3DBlocked(inner, x) {
                return .scalar(.error(FormulaErrors.value))
            }
            func pct(_ c: CellValue) -> CellValue {
                if case .error = c { return c }
                guard let n = number(c) else { return .error(FormulaErrors.value) }
                return .number(n / 100)
            }
            if isMulti(inner), let rows = materialize(inner) {
                return .array(rows.map { $0.map(pct) })
            }
            return .scalar(pct(scalar(inner)))
        case .intersect(let x):
            // M7 lát 266: `@` trên cửa sổ tràn — cửa sổ là tham chiếu vùng
            // (MS Support: range → ô cùng hàng/cột với ô công thức), không
            // phải mảng giá trị (mảng → góc trên-trái, lát 36). Đường thường
            // vật chất hoá cửa sổ thành `.array` nên `@` luôn lấy góc
            // trên-trái; nay giao ngầm qua (sheet, range) của cửa sổ như `.ref`.
            if let v = liftIntersectWindow(x) { return v }
            // M7 lat 413: @ tren hop nhat tran (mo ta `.union` mot sheet
            // moi vung) — giao ngam tung vung theo hang/cot o cong thuc
            // nhu `.ref` (lat 36); vung dau tien chua o giao thang, khong
            // vung nao chua -> #VALUE!. 3D thuong/tran 3D giu #VALUE!
            // cua intersectValue (lat 108/266). Trong CSE, @ anh xa theo
            // o luoi xep chong (intersectValue `.areas`) nen chi ap o
            // thuong (arrayOrigin nil).
            if arrayOrigin == nil, let d = multiAreaDescriptor(of: x) {
                func flatAreas(_ d: ReferenceDescriptor) -> [(sheet: String, range: CellRange)]? {
                    switch d {
                    case .single(let s, let rg): return [(s, rg)]
                    case .union(let parts):
                        var out: [(sheet: String, range: CellRange)] = []
                        for p in parts {
                            guard let sub = flatAreas(p) else { return nil }
                            out += sub
                        }
                        return out
                    case .multi, .spill3D: return nil
                    }
                }
                if let areas = flatAreas(d), areas.count > 1 {
                    // Loi vo huong cua toan hang (vd. cot la #REF! qua
                    // mo ta nil da loai; vung giao rong trong hop nhat
                    // lam mo ta nil) lan nguyen ven truoc khi giao.
                    if case .scalar(let cv) = eval(x), case .error = cv {
                        return .scalar(cv)
                    }
                    guard let anchor = intersectAnchor else {
                        return .scalar(.error(FormulaErrors.value))
                    }
                    for a in areas {
                        let r = a.range
                        let target: CellReference
                        if r.start.column == r.end.column {
                            target = CellReference(column: r.start.column, row: anchor.row)
                        } else if r.start.row == r.end.row {
                            target = CellReference(column: anchor.column, row: r.start.row)
                        } else {
                            target = anchor
                        }
                        if r.contains(target) {
                            return .scalar(valueAt(sheet: a.sheet, ref: target))
                        }
                    }
                    return .scalar(.error(FormulaErrors.value))
                }
            }
            return .scalar(intersectValue(eval(x)))
        case .spill(let x):
            return spillValue(x)
        case .union(let parts):
            return unionValue(parts)
        case .binary(let op, let a, let b):
            let l = eval(a), r = eval(b)
            if let arr = elementwise(op, l, r, a, b) { return arr }
            return .scalar(binary(op, scalar(l), scalar(r)))
        case .apply(let callee, let args):
            let v = eval(callee)
            guard case .lambda(let params, let body, let captured) = v else {
                return .scalar(.error(FormulaErrors.value))
            }
            return applyLambdaValue(params: params, body: body, captured: captured, argExprs: args)
        case .call(let name, let args):
            return call(name, args)
        }
    }

    private func unaryValue(_ op: String, _ v: CellValue) -> CellValue {
        if case .error = v { return v }
        if op == "+" { return v }
        guard let n = number(v) else { return .error(FormulaErrors.value) }
        return .number(-n)
    }

    /// Ép về giá trị đơn. Vùng 1 ô → giá trị ô. Vùng nhiều ô/hằng nhiều phần tử: giao ngầm theo vị trí
    /// ô đang tính nếu đang trong công thức mảng (position != nil); ngoài công thức mảng, mảng nhiều
    /// phần tử → phần tử góc trên-trái (mỏ neo của mảng tràn, như Application.Evaluate và Excel 365 —
    /// M7 lát 90, golden batch16); vùng nhiều ô ngoài CSE vẫn → #VALUE!.
    ///
    /// Quy tắc CSE vượt mảng (M7 lát 70, INBOX-MAC #17 — probe LO 24.2.7.2):
    /// ô CSE nằm ngoài lưới kết quả → #N/A; lưới chỉ có 1 hàng/cột thì hàng/cột
    /// đó lặp lại (phát) theo chiều vượt.
    func scalar(_ v: EvalValue) -> CellValue {
        switch v {
        case .scalar(let c): return c
        // Hàm lambda trần trong ô → #VALUE! như Excel (chỉ có nghĩa khi được gọi).
        case .lambda: return .error(FormulaErrors.value)
        // Tham số LAMBDA bị bỏ qua → #VALUE! khi dùng làm giá trị (M7 lát 87).
        case .omitted: return .error(FormulaErrors.value)
        case .ref(let sh, let r):
            // M7 lát 125: đọc qua `valueAt` để ô kề của vùng tràn (vd. `=D2`,
            // `INDEX(D1:D5,2)`) trả giá trị tràn thay vì rỗng.
            if r.start == r.end { return valueAt(sheet: sh, ref: r.start) }
            guard let pos = position else { return .error(FormulaErrors.value) }
            // M7 lát 320: trong CSE (`position` + `arrayOrigin` đều có),
            // `.ref` nhiều ô ánh xạ theo ĐỘ LỆCH từ gốc vùng CSE — như
            // nhánh `.array`/`.areas` (lát 70/108) — TRƯỚC nhánh giao
            // ngầm tuyệt đối. Nhánh tuyệt đối cũ chạy trước nên ô CSE
            // thứ hai trở đi đọc sai ô khi vùng CSE không trùng
            // hàng/cột với vùng kết quả (lát 312: `=B2:B3` trong CSE
            // G1:G2 cho [5,5] thay vì [5,8]; lát 315: giao `A1# A2:A3`
            // cho [2,2] thay vì [2,3]) — LO 24.2 cho [5,8] ở cả hai ca,
            // Apiary (đo trên Excel 16.114/16.115 cho Mac): CSE "fitting
            // the result to the stored range: broadcast, truncate, or
            // pad with #N/A". Quy tắc phát 1 hàng/cột + ngoài vùng →
            // #N/A như cũ (lát 41/70).
            if let origin = arrayOrigin {
                let nRows = r.end.row - r.start.row + 1, nCols = r.end.column - r.start.column + 1
                guard let (ri, cj) = cseGridIndex(rowCount: nRows, colCount: nCols, pos: pos, origin: origin) else {
                    return .error(FormulaErrors.na)
                }
                let t = CellReference(column: r.start.column + cj, row: r.start.row + ri)
                if r.contains(t) { return valueAt(sheet: sh, ref: t) }
                return .error(FormulaErrors.na)
            }
            // Không có `arrayOrigin`: giao ngầm tuyệt đối theo hàng/cột
            // ô công thức như cũ; ngoài vùng → #VALUE!.
            let col = r.start.column == r.end.column ? r.start.column : pos.column
            let row = r.start.row == r.end.row ? r.start.row : pos.row
            let target = CellReference(column: col, row: row)
            if r.contains(target) { return valueAt(sheet: sh, ref: target) }
            return .error(FormulaErrors.value)
        case .array(let rows):
            if rows.count == 1, rows[0].count == 1 { return rows[0][0] }
            guard let pos = position, let origin = arrayOrigin else {
                // M7 lát 90: không có vị trí CSE — ô thường nhận phần tử góc
                // trên-trái (mỏ neo của mảng tràn), như Application.Evaluate
                // của Excel 2016 (golden batch16) và Excel 365; vùng nhiều ô
                // (nhánh .ref) ngoài CSE vẫn → #VALUE! như cũ.
                guard let first = rows.first?.first else { return .error(FormulaErrors.value) }
                return first
            }
            let nCols = rows.first?.count ?? 0
            guard let (ri, cj) = cseGridIndex(rowCount: rows.count, colCount: nCols, pos: pos, origin: origin),
                  rows.indices.contains(ri), rows[ri].indices.contains(cj) else {
                return .error(FormulaErrors.na)
            }
            return rows[ri][cj]
        case .areas(let rows, _):
            // M7 lát 108: tham chiếu nhiều vùng không phải mảng tràn — ô thường
            // không có giao ngầm (như nhánh .ref) nên → #VALUE!, KHÔNG lấy góc
            // trên-trái; trong CSE vẫn lấy theo vị trí từng ô như mảng.
            // M7 lat 413: luoi xep chong 1x1 (hop nhat con mot o) la vo
            // huong that nhu `.array` 1x1 — tra o do o moi ngu canh.
            if rows.count == 1, rows[0].count == 1 { return rows[0][0] }
            guard let pos = position, let origin = arrayOrigin else {
                return .error(FormulaErrors.value)
            }
            let nCols = rows.first?.count ?? 0
            guard let (ri, cj) = cseGridIndex(rowCount: rows.count, colCount: nCols, pos: pos, origin: origin),
                  rows.indices.contains(ri), rows[ri].indices.contains(cj) else {
                return .error(FormulaErrors.na)
            }
            return rows[ri][cj]
        }
    }

    /// Chỉ số (hàng, cột) của ô CSE đang tính trong một lưới RxC, theo quy tắc
    /// phát của Excel: hàng/cột chỉ có 1 thì lặp lại (chỉ số 0); vượt ra ngoài
    /// thì nil. Chỉ dùng khi position và arrayOrigin đều có (ô thuộc CSE).
    private func cseGridIndex(rowCount: Int, colCount: Int, pos: CellReference, origin: CellReference) -> (row: Int, col: Int)? {
        let i = pos.row - origin.row, j = pos.column - origin.column
        let ri = rowCount == 1 ? 0 : i
        let cj = colCount == 1 ? 0 : j
        guard ri >= 0, cj >= 0, ri < rowCount, cj < colCount else { return nil }
        return (ri, cj)
    }

    /// Ép một giá trị mảng/vùng về một ô theo vị trí ô công thức (toán tử "@",
    /// M7 lát 36, INBOX-MAC #17). Quy tắc Excel:
    /// - scalar giữ nguyên; lambda trần → #VALUE!.
    /// - vùng 1 ô → giá trị ô đó; vùng 1 cột → ô cùng hàng với ô công thức;
    ///   vùng 1 hàng → ô cùng cột; vùng nhiều hàng × nhiều cột → chính ô công
    ///   thức nếu nằm trong vùng; ngoài vùng → #VALUE!.
    /// - mảng hằng/kết quả hàm: 1 ô → giá trị đó; nhiều ô → phần tử góc trên-trái
    ///   (mỏ neo của mảng tràn chính là ô công thức), trừ công thức mảng CSE thì
    ///   lấy theo vị trí từng ô như scalar().
    /// - không có vị trí ô công thức (dùng evaluator trực tiếp): vùng/mảng
    ///   nhiều ô → #VALUE!, như scalar().
    func intersectValue(_ v: EvalValue) -> CellValue {
        switch v {
        case .scalar(let c): return c
        case .lambda: return .error(FormulaErrors.value)
        // Tham số LAMBDA bị bỏ qua → #VALUE! khi dùng làm giá trị (M7 lát 87).
        case .omitted: return .error(FormulaErrors.value)
        case .ref(let sh, let r):
            // M7 lát 125: giao ngầm trên ô kề của vùng tràn đọc giá trị tràn.
            if r.start == r.end { return valueAt(sheet: sh, ref: r.start) }
            guard let anchor = intersectAnchor else { return .error(FormulaErrors.value) }
            let target: CellReference
            if r.start.column == r.end.column {
                target = CellReference(column: r.start.column, row: anchor.row)
            } else if r.start.row == r.end.row {
                target = CellReference(column: anchor.column, row: r.start.row)
            } else {
                target = anchor
            }
            guard r.contains(target) else { return .error(FormulaErrors.value) }
            return valueAt(sheet: sh, ref: target)
        case .array(let rows):
            if rows.count == 1, rows[0].count == 1 { return rows[0][0] }
            if let pos = position, let origin = arrayOrigin {
                // M7 lát 70: trong CSE, @ lấy theo vị trí từng ô như scalar() —
                // ô vượt mảng → #N/A, hàng/cột đơn lặp lại (phát).
                let nCols = rows.first?.count ?? 0
                guard let (ri, cj) = cseGridIndex(rowCount: rows.count, colCount: nCols, pos: pos, origin: origin),
                      rows.indices.contains(ri), rows[ri].indices.contains(cj) else {
                    return .error(FormulaErrors.na)
                }
                return rows[ri][cj]
            }
            guard intersectAnchor != nil else { return .error(FormulaErrors.value) }
            return rows[0][0]
        case .areas(let rows, _):
            // M7 lát 108: toán tử @ không giao ngầm được tham chiếu nhiều vùng
            // (hợp nhất/3D) ở ô thường — Excel → #VALUE! (hop nhat tran o
            // o thuong di duong mo ta trong eval `.intersect`, lat 413:
            // vung dau tien chua hang/cot o cong thuc thang). Trong CSE,
            // @ anh xa theo tung o luoi xep chong nhu `.array` (lat 70).
            if rows.count == 1, rows[0].count == 1 { return rows[0][0] }
            if let pos = position, let origin = arrayOrigin {
                let nCols = rows.first?.count ?? 0
                guard let (ri, cj) = cseGridIndex(rowCount: rows.count, colCount: nCols, pos: pos, origin: origin),
                      rows.indices.contains(ri), rows[ri].indices.contains(cj) else {
                    return .error(FormulaErrors.na)
                }
                return rows[ri][cj]
            }
            return .error(FormulaErrors.value)
        }
    }

    /// Giao ngầm `@` trên cửa sổ tràn (M7 lát 266): trả `.scalar` đã giao
    /// ngầm, hoặc nil để đường thường xử lý (không phải cửa sổ — tham chiếu
    /// thường đã giao ngầm đúng từ lát 36, mảng giá trị lấy góc trên-trái).
    /// Cấu trúc 5 bước như `liftFormulaText` (lát 265).
    private func liftIntersectWindow(_ x: FormulaExpr) -> EvalValue? {
        // (1) Cửa sổ một sheet qua các đường đã có (OFFSET/INDEX/TRIMRANGE/
        // nhánh/LET/tên LAMBDA...). Đánh giá trước để lỗi lan nguyên vẹn.
        if let w = spillWindow(of: x) {
            switch eval(x) {
            case .scalar(let cv):
                if case .error = cv { return .scalar(cv) }
                return nil
            case .array:
                return .scalar(intersectValue(.ref(sheet: w.sheet, range: w.range)))
            default:
                return nil
            }
        }
        // (2) Cửa sổ tràn 3D đã dịch/chọn → #VALUE! (như ISFORMULA lát 247).
        if threeDSpillWindows(of: x) != nil {
            return .scalar(.error(FormulaErrors.value))
        }
        // (3) Tràn 3D trực tiếp — chỉ tới đây khi threeDSpillWindows nil.
        if threeDSpillAnchors(of: x) != nil {
            switch eval(x) {
            case .array, .areas:
                return .scalar(.error(FormulaErrors.value))
            case .scalar(let cv):
                if case .error(let e) = cv { return .scalar(.error(e)) }
                return nil
            default:
                return nil
            }
        }
        // (4) Biến LET/LAMBDA hay tên giữ tràn trực tiếp: spillWindow không
        // theo `.spill` khi gán (chỉ ghi neo) nên lấy neo qua
        // branchSpillAnchor rồi tính lưới tràn từ ô neo. Neo phải thật sự
        // tràn (có công thức tại neo) — nếu không, rơi xuống đường thường
        // để trả lỗi đúng hợp đồng (vd. Z99# → #VALUE!).
        if let a = branchSpillAnchor(of: x),
           context.formulaExpr(sheet: a.sheet, ref: a.anchor) != nil {
            switch spillValue(.cell(sheet: a.sheet, ref: a.anchor)) {
            case .array(let rows):
                let r = CellRange(a.anchor, CellReference(
                    column: a.anchor.column + (rows.first?.count ?? 1) - 1,
                    row: a.anchor.row + rows.count - 1))
                return .scalar(intersectValue(.ref(sheet: a.sheet, range: r)))
            case .scalar(let cv):
                if case .error(let e) = cv { return .scalar(.error(e)) }
                return nil
            default:
                return nil
            }
        }
        // (5) Tràn trực tiếp `A1#` (spillWindow không có nhánh `.spill`).
        if case .spill(let inner) = x {
            // Tràn 3D viết trực tiếp — chỉ tới đây khi threeDSpillAnchors
            // nil (vd. đảo thứ tự sheet → #REF!): lỗi lan như spillValue.
            if case .range3D = inner {
                switch spillValue(inner) {
                case .array:
                    return .scalar(.error(FormulaErrors.value))
                case .scalar(let cv):
                    if case .error(let e) = cv { return .scalar(.error(e)) }
                    return nil
                default:
                    return nil
                }
            }
            switch spillValue(inner) {
            case .array(let rows):
                guard case .ref(let sh, let r) = eval(inner), r.start == r.end else {
                    return .scalar(.error(FormulaErrors.value))
                }
                let range = CellRange(r.start, CellReference(
                    column: r.start.column + (rows.first?.count ?? 1) - 1,
                    row: r.start.row + rows.count - 1))
                return .scalar(intersectValue(.ref(sheet: sh, range: range)))
            case .scalar(let cv):
                if case .error(let e) = cv { return .scalar(.error(e)) }
                return nil
            default:
                return nil
            }
        }
        return nil
    }

    /// Lưới tràn xếp chồng của cùng một neo trên nhiều sheet (M7 lát 134):
    /// mỗi sheet đóng góp lưới tràn của neo (`.spill` của ô đó); xếp chồng dọc,
    /// đệm tới chiều rộng lớn nhất như hợp nhất (lát 84). Trả `.array` khi mọi
    /// neo đều tràn; lỗi của một neo lan nguyên vẹn (#SPILL! khi bị chặn,
    /// #VALUE! khi neo không tràn — như `D1#` một sheet, lát 37/111).
    /// Vượt `maxElementwiseCells` → #VALUE! như hợp nhất.
    /// Nội bộ module (không private) để `threeDSpillValue` (lát 134, file khác)
    /// dùng chung cho đường `:` (`S1:S3!A1#`).
    func stackedSpillGrids(sheets: [String], anchor: CellReference) -> EvalValue {
        var grids: [[[CellValue]]] = []
        var maxCols = 0
        var total = 0
        for sh in sheets {
            let v = eval(.spill(.cell(sheet: sh, ref: anchor)))
            if case .scalar(let cv) = v, case .error = cv { return .scalar(cv) }
            guard case .array(let rows) = v, !rows.isEmpty else {
                return .scalar(.error(FormulaErrors.value))
            }
            total += rows.reduce(0) { $0 + $1.count }
            guard total <= Self.maxElementwiseCells else {
                return .scalar(.error(FormulaErrors.value))
            }
            maxCols = max(maxCols, rows.first?.count ?? 0)
            grids.append(rows)
        }
        var out: [[CellValue]] = []
        for g in grids {
            for row in g {
                var line = row
                while line.count < maxCols { line.append(.empty) }
                out.append(line)
            }
        }
        return .array(out)
    }

    /// Lưới tràn xếp chồng khi neo khác ô trên mỗi sheet (M7 lát 139): như
    /// `stackedSpillGrids(sheets:anchor:)` nhưng mỗi sheet dùng neo riêng
    /// của nó (tên cục bộ `S1:S3!Tong#` có thể trỏ ô khác nhau trên từng
    /// sheet — neo lấy theo sheet của tên, không theo sheet đang xếp).
    /// Lỗi của một neo lan nguyên vẹn như bản một neo.
    func stackedSpillGrids(anchors: [(sheet: String, ref: CellReference)]) -> EvalValue {
        var grids: [[[CellValue]]] = []
        var maxCols = 0
        var total = 0
        for an in anchors {
            let v = eval(.spill(.cell(sheet: an.sheet, ref: an.ref)))
            if case .scalar(let cv) = v, case .error = cv { return .scalar(cv) }
            guard case .array(let rows) = v, !rows.isEmpty else {
                return .scalar(.error(FormulaErrors.value))
            }
            total += rows.reduce(0) { $0 + $1.count }
            guard total <= Self.maxElementwiseCells else {
                return .scalar(.error(FormulaErrors.value))
            }
            maxCols = max(maxCols, rows.first?.count ?? 0)
            grids.append(rows)
        }
        var out: [[CellValue]] = []
        for g in grids {
            for row in g {
                var line = row
                while line.count < maxCols { line.append(.empty) }
                out.append(line)
            }
        }
        return .array(out)
    }

    /// Toán tử tràn "#" (M7 lát 37, INBOX-MAC #17): `A1#` = toàn bộ vùng tràn của
    /// công thức mảng động neo tại A1. Quy tắc Excel:
    /// - neo phải là một ô duy nhất; vùng nhiều ô, hằng, hàm trần → #VALUE!.
    /// - ô neo không chứa công thức thường (hằng, trống, CSE) → #VALUE!.
    /// - công thức neo trả mảng → lưới đó (lỗi trong lưới đi qua nguyên vẹn);
    ///   trả vùng nhiều ô (ví dụ `=B1:B3`) → lưới vùng đó; trả đơn/lỗi → #VALUE!.
    /// - chuỗi tràn (A1# mà A1 lại chứa B1#...) tính đệ quy qua công thức neo;
    ///   vòng (kể cả tự tham chiếu) đã bị chặn ở tầng engine (sắp topo → #REF!).
    private func spillValue(_ x: FormulaExpr) -> EvalValue {
        // M7 lát 134: tràn 3D `'S1:S3'!A1#` — parser cho `.spill(.range3D(...))`
        // (dạng nháy, Excel tự sinh — lát 106); tràn của neo trên từng sheet,
        // xếp chồng dọc. Chỉ neo một ô; vùng nhiều ô vẫn #VALUE! như tràn thường.
        // Đảo thứ tự → #REF! như 3D thường (lát 106); sheet không tồn tại thì
        // rơi xuống đường thường (eval `.range3D` → #REF!).
        if case .range3D(let first, let last, let r) = x, r.start == r.end,
           let f = context.resolveSheet(first), let l = context.resolveSheet(last) {
            guard let sheets = threeDSheets(first: f, last: l) else {
                return .scalar(.error(FormulaErrors.ref))
            }
            return stackedSpillGrids(sheets: sheets, anchor: r.start)
        }
        let inner = eval(x)
        // Lỗi của chính tham chiếu neo (sheet không còn → #REF!, tên lạ → #NAME?)
        // lan nguyên vẹn như mọi tham chiếu khác.
        if case .scalar(let c) = inner, case .error = c { return inner }
        guard case .ref(let sh, let r) = inner, r.start == r.end,
              let expr = context.formulaExpr(sheet: sh, ref: r.start),
              spillDepth < Self.maxSpillDepth else {
            return .scalar(.error(FormulaErrors.value))
        }
        // M7 lát 125 (sửa treo): neo đang được tính tràn trong chuỗi này thì
        // bỏ qua — nếu không, `spillCellValue` gọi lại chính neo đó qua ô trống
        // kề tràn và cây đánh giá phình theo cấp số nhân (treo ở
        // testBridgeLoadsWorkbookDefinedNames).
        let anchorAddr = CellAddress(sheet: sh, ref: r.start)
        guard !spillInProgress.contains(anchorAddr) else {
            return .scalar(.error(FormulaErrors.value))
        }
        // Tính lại công thức neo trong phạm vi riêng: "@" bên trong lấy neo làm
        // vị trí ô công thức; biến LET/LAMBDA ngoài không lọt vào.
        // M7 lát 125 (sửa treo): đánh giá công thức neo trên SHEET CỦA NEO —
        // trước đây `sub` giữ sheet hiện tại của công thức ngoài, nên tham chiếu
        // không định rõ trong công thức neo (vd. C2*D2 của E2 trên 'Dữ liệu')
        // bị đọc nhầm sang sheet ngoài ('Tổng hợp'), toàn ô trống → vòng
        // spillCellValue ↔ spill(B2) vô hạn.
        var sub = FormulaEvaluator(context: context.rebased(to: sh))
        sub.intersectAnchor = r.start
        sub.spillDepth = spillDepth + 1
        sub.spillInProgress = spillInProgress
        sub.spillProbe = spillProbe
        sub.spillInProgress.insert(anchorAddr)
        switch sub.eval(expr) {
        case .scalar(.error(let e)) where e == FormulaErrors.calc:
            // M7 lat 419: neo la ham dong tra mang rong (#CALC!, vd
            // FILTER khong khop) thi tham chieu tran lan #CALC! nhu
            // Excel (SUM(AB10#) = #CALC!); truoc day roi xuong default
            // thanh #VALUE!. Loi vo huong khac cua neo (vd =1/0) van
            // #VALUE! vi neo khong tran.
            return .scalar(.error(e))
        case .array(let rows):
            // M7 lát 111: neo bị chặn tràn → #SPILL! lan qua toán tử "#"
            // (như Excel: SUM(D1#) = #SPILL! khi D1 đang #SPILL!).
            if rows.count > 1 || (rows.first?.count ?? 0) > 1,
               context.isSpillBlocked(sheet: sh, anchor: r.start, rows: rows.count, cols: rows.first?.count ?? 0) {
                return .scalar(.error(FormulaErrors.spill))
            }
            return .array(rows)
        case .ref(let sh2, let r2) where r2.start != r2.end:
            guard let grid = sub.materialize(.ref(sheet: sh2, range: r2)) else {
                return .scalar(.error(FormulaErrors.value))
            }
            return .array(grid)
        default:
            return .scalar(.error(FormulaErrors.value))
        }
    }

    /// Hợp nhất tham chiếu "(A1:B2,C3:D4)" (M7 lát 84): xếp các vùng chồng lên nhau
    /// theo chiều dọc thành một mảng, đệm ô trống tới chiều rộng lớn nhất. Nhờ đó
    /// các hàm tổng hợp (SUM/COUNT/AVERAGE/MIN/MAX...) tính đúng như Excel vì chúng
    /// bỏ qua ô trống. AREAS đếm số vùng từ AST nên không phụ thuộc cách xếp này.
    /// Lỗi trong một vùng lan truyền nguyên vẹn; phần không phải tham chiếu (tên
    /// hằng, mảng, giá trị) → #VALUE!; tổng số ô vượt giới hạn → #VALUE!.
    /// M7 lát 275: thành viên là lời gọi trả tham chiếu/cửa sổ (OFFSET/INDEX/
    /// INDIRECT hay tên LAMBDA trả cửa sổ) cũng hợp lệ như Excel; lời gọi trả
    /// giá trị vô hướng → #NAME? (khóa lát 84), trả mảng giá trị (SEQUENCE,
    /// SORT, ...) → #VALUE!.
    /// Giới hạn đã biết: ROW/COLUMN/ROWS/COLUMNS từ chối hợp nhất (#VALUE! như
    /// Excel — xem rowColumn/rowsColumns); TRANSPOSE/INDEX trên hợp nhất có thể
    /// khác Excel (Excel coi hợp nhất là nhiều vùng riêng, không phải một lưới).
    /// Lỗi của một thành viên hợp nhất là lời gọi (M7 lát 275), nil nếu hợp lệ.
    /// Dùng chung cho `unionValue`, `flatten` và `collectAggregateValues`
    /// (hợp nhất được trải ở nhiều đường, không chỉ `eval(.union)`):
    /// - Lời gọi trả lỗi → chính lỗi đó (lan nguyên vẹn).
    /// - Lời gọi trả giá trị vô hướng → #NAME? (khóa lát 84).
    /// - Lời gọi trả mảng giá trị (SEQUENCE/SORT/...) → #VALUE! như Excel.
    /// - Trả tham chiếu (`.ref`) hay cửa sổ (`.array` có `spillWindow`/
    ///   `threeDSpillWindows`) → nil.
    /// Không `private` để `FormulaFunctionsSlice2.swift` dùng chung.
    func unionCallPartError(_ p: FormulaExpr) -> String? {
        guard p.isUnionableCall else { return nil }
        switch eval(p) {
        case .scalar(let c):
            if case .error(let e) = c { return e }
            return FormulaErrors.name
        case .array:
            return spillWindow(of: p) != nil || threeDSpillWindows(of: p) != nil ? nil : FormulaErrors.value
        case .ref: return nil
        default: return FormulaErrors.value
        }
    }

    /// Giao nhau bằng khoảng trắng (M7 lát 312): hai toán hạng phải là
    /// tham chiếu một sheet (`.ref` — kể cả qua tên vùng/OFFSET/INDEX/
    /// INDIRECT, vì `eval` của chúng đã trả `.ref`); khác sheet hoặc
    /// không giao nhau → #NULL!; toán hạng không phải tham chiếu (vô
    /// hướng, mảng — eval ra `.array`) → #VALUE!; lỗi vô hướng lan
    /// trước khi kiểm kiểu, như mọi phép hai ngôi. Lát 313: thêm đường 3D
    /// — ít nhất một bên là tham chiếu 3D thì trích mô tả từ AST (xem
    /// `spaceOperandDescriptor`), vì eval của 3D nhiều sheet trả `.areas`
    /// nên mất (tập sheet, vùng). Lát 314: hợp nhất cũng trích mô tả từ
    /// AST (`.union`) — giao phân phối qua từng vùng; hợp nhất chứa lời
    /// gọi trả tham chiếu (OFFSET/INDIRECT) vẫn → #VALUE! vì eval mất
    /// ranh giới vùng. Lát 315: tràn một sheet (`A1#`) là tham chiếu
    /// vùng (cửa sổ tràn) nên giao được như vùng thường — mô tả qua
    /// `spillRange` (đường nhanh + `spaceOperandDescriptor`); tràn 3D
    /// vẫn → #VALUE! vì cửa sổ khác nhau từng sheet. Lát 317: INDEX
    /// trên tràn (`INDEX(A1#,2)`, cả hàng/cột 0, lồng nhau, qua tên/
    /// nhánh/LET giữ tràn) cũng là tham chiếu vùng — mô tả qua
    /// `spillWindow` trong `referenceDescriptor`. Lát 319: tràn 3D
    /// (`S1:S3!A1#`) cũng là tham chiếu vùng — mô tả `.spill3D` qua
    /// `threeDSpillWindowList` (mỗi sheet một cửa sổ riêng), giao theo
    /// từng sheet rồi thu gọn (một cửa sổ → `.single`, cùng hộp →
    /// `.multi`, còn lại → `.spill3D`).
    private func spaceIntersectValue(_ a: FormulaExpr, _ b: FormulaExpr) -> EvalValue {
        // Đường nhanh theo mô tả (lát 313): cả hai toán hạng là tham chiếu
        // viết thẳng (ô/vùng/3D/tên vùng/hợp nhất/giao lồng nhau/tràn —
        // lát 315) thì giao nhau từ AST, KHÔNG eval toán hạng trước — eval
        // của 3D cột/hàng nguyên trải lưới và vấp giới hạn 1M ô dù hộp
        // giao chỉ còn vài ô (vd. `S1:S2!A:A S1:S2!1:2` → A1:A2). Mô tả
        // chỉ tồn tại khi toán hạng là tham chiếu viết thẳng nên eval của
        // chúng không thể mang lỗi vô hướng khác (sheet lạ/đảo thứ tự →
        // mô tả nil; lỗi trong tên/biểu thức → mô tả nil) — các ca đó
        // rơi xuống đường eval dưới. Ngoại lệ: toán hạng tràn phải tính
        // công thức neo mới biết cửa sổ (`spillRange` eval neo) — neo
        // lỗi thì mô tả nil để đường eval lan lỗi đúng hợp đồng.
        if let lDesc = referenceDescriptor(of: a),
           let rDesc = referenceDescriptor(of: b) {
            guard let hit = lDesc.intersection(rDesc) else {
                return .scalar(.error(FormulaErrors.null))
            }
            switch hit {
            case .single(let s, let rg): return .ref(sheet: s, range: rg)
            case .multi(let sheets, let rg):
                return unionValue(sheets.map { .range(sheet: $0, range: rg) }, plain3D: true)
            case .union(let parts):
                // M7 lát 314: giao với hợp nhất còn nhiều vùng → xếp
                // chồng như hợp nhất trần (`.areas`, lát 108).
                return unionValue(parts.flatMap { $0.rangeExprs() })
            case .spill3D(let windows):
                // M7 lát 319: giao tràn 3D còn nhiều cửa sổ khác hộp →
                // xếp chồng từng cửa sổ như hợp nhất trần (`.areas`).
                return unionValue(windows.map { .range(sheet: $0.sheet, range: $0.range) })
            }
        }
        // Đường eval (lát 312): toán hạng qua hàm/tên giữ `.ref`
        // (OFFSET/INDEX/INDIRECT/...) hoặc lỗi vô hướng cần lan.
        let l = eval(a)
        if case .scalar(let c) = l, case .error = c { return l }
        let r = eval(b)
        if case .scalar(let c) = r, case .error = c { return r }
        // Đường cũ (lát 312): cả hai là `.ref` một sheet.
        if case .ref(let lSheet, let lRange) = l,
           case .ref(let rSheet, let rRange) = r {
            guard lSheet.caseInsensitiveCompare(rSheet) == .orderedSame else {
                return .scalar(.error(FormulaErrors.null))
            }
            guard let box = lRange.intersection(rRange) else {
                return .scalar(.error(FormulaErrors.null))
            }
            return .ref(sheet: lSheet, range: box)
        }
        // Đường 3D (lát 313): ít nhất một bên là tham chiếu 3D. Một bên
        // không phải tham chiếu → #VALUE!; không giao nhau (tập sheet
        // rỗng hoặc vùng không chồng lấn) → #NULL!; suy về một sheet →
        // `.ref`; còn nhiều sheet → xếp chồng như tham chiếu 3D (`.areas`,
        // như đường `.range3D` — hàm tổng hợp trải qua `flatten`, ô
        // thường → #VALUE!, CSE phân phối theo lưới xếp chồng, lát 108).
        guard let lDesc = spaceOperandDescriptor(of: a, eval: l),
              let rDesc = spaceOperandDescriptor(of: b, eval: r) else {
            return .scalar(.error(FormulaErrors.value))
        }
        guard let hit = lDesc.intersection(rDesc) else {
            return .scalar(.error(FormulaErrors.null))
        }
        switch hit {
        case .single(let s, let rg): return .ref(sheet: s, range: rg)
        case .multi(let sheets, let rg):
            return unionValue(sheets.map { .range(sheet: $0, range: rg) }, plain3D: true)
        case .union(let parts):
            // M7 lát 314: giao với hợp nhất còn nhiều vùng → xếp chồng
            // như hợp nhất trần (`.areas`, lát 108).
            return unionValue(parts.flatMap { $0.rangeExprs() })
        case .spill3D(let windows):
            // M7 lát 319: như đường nhanh trên.
            return unionValue(windows.map { .range(sheet: $0.sheet, range: $0.range) })
        }
    }

    /// Mô tả một tham chiếu (một sheet hoặc 3D nhiều sheet) trích từ AST
    /// mà không cần eval — dùng cho giao nhau bằng khoảng trắng (M7 lát
    /// 313): eval của tham chiếu 3D nhiều sheet trả `.areas` (lưới xếp
    /// chồng) nên mất (tập sheet, vùng); trích từ AST giữ lại được cả hai.
    /// Không `private` để FormulaFunctionsSlice2 dùng chung (AREAS/ROWS/
    /// COLUMNS trên giao 3D), như `threeDSheets`.
    func referenceDescriptor(of e: FormulaExpr, seenNames: Set<String> = []) -> ReferenceDescriptor? {
        switch e {
        case .cell(let sh, let r):
            guard let s = context.resolveSheet(sh) else { return nil }
            return .single(sheet: s, range: CellRange(r, r))
        case .range(let sh, let r):
            guard let s = context.resolveSheet(sh) else { return nil }
            return .single(sheet: s, range: r)
        case .range3D(let first, let last, let r):
            guard let sheets = threeDSheets(first: first, last: last) else { return nil }
            if sheets.count == 1 { return .single(sheet: sheets[0], range: r) }
            return .multi(sheets: sheets, range: r)
        case .structuredRef(let tableName, let sections, let columns):
            // M7 lát 396: tham chiếu cấu trúc là tham chiếu thật —
            // mô tả từ các vùng đã gộp (như `eval`): một vùng →
            // `.single`, nhiều vùng rời (cột không kề, #Headers+#Totals)
            // → `.union` để AREAS/ROWS/ROW/INDEX(area)/CELL đi cùng
            // đường hợp nhất thường (lát 84/275/322/324); bảng/cột lạ
            // hay vùng rỗng → nil để đường eval trả #REF!/#VALUE!
            // đúng hợp đồng cũ.
            guard let t = context.table(named: tableName),
                  let sheet = context.resolveSheet(t.sheet),
                  let parts = t.ranges(sections: sections, columns: columns,
                                       anchorRow: context.currentSheet.caseInsensitiveCompare(sheet) == .orderedSame
                                           ? (intersectAnchor?.row ?? position?.row) : nil),
                  !parts.isEmpty else { return nil }
            let merged = mergeRanges(parts)
            if merged.count == 1 { return .single(sheet: sheet, range: merged[0]) }
            return .union(merged.map { .single(sheet: sheet, range: $0) })
        case .rangeOp(let a, let b):
            // `:` qua sheet (lát 122) — mở rộng 3D; `:` cùng sheet trả
            // nil (đường eval đã cho `.ref` nên không tới đây).
            // M7 lát 319: `:` với một đầu là tràn (`S1:S3!A1#` — dạng
            // không nháy, parser cho `.rangeOp(.cell, .spill)` chứ
            // không phải `.spill(.range3D)` như dạng nháy) cũng là tham
            // chiếu tràn 3D — mô tả `.spill3D` qua
            // `threeDSpillWindowList` (như case `.spill`); đầu mút
            // không phải tràn 3D → nil như cũ. Chỉ khi `:` thật sự qua
            // nhiều sheet (sheet đầu ≠ sheet cuối) — `:` cùng sheet có
            // đầu tràn giữ đường eval cũ, không đổi hành vi.
            if let exp = rangeOp3DExpansion(a, b) {
                if exp.sheets.count == 1 { return .single(sheet: exp.sheets[0], range: exp.box) }
                return .multi(sheets: exp.sheets, range: exp.box)
            }
            if case .spill(let inner) = b,
               case .cell(let bSheet, _) = inner,
               let lastName = bSheet,
               case .cell(let aSheet, let aRef) = a,
               (aSheet ?? aRef.a1).caseInsensitiveCompare(lastName) != .orderedSame,
               let w = threeDSpillWindowList(of: e) {
                return .spill3D(windows: w)
            }
            return nil
        case .spaceIntersect(let x, let y):
            // Giao lồng nhau (`A B C` kết hợp trái — lát 313): mô tả của
            // giao trong giao với mô tả còn lại; giao trong rỗng → nil
            // (đường eval sẽ lan #NULL! như lỗi vô hướng).
            guard let dx = referenceDescriptor(of: x, seenNames: seenNames),
                  let dy = referenceDescriptor(of: y, seenNames: seenNames),
                  let hit = dx.intersection(dy) else { return nil }
            return hit
        case .union(let parts):
            // M7 lát 314: hợp nhất nhiều vùng — mỗi phần trích mô tả
            // riêng rồi làm phẳng hợp nhất lồng nhau; phần nào không
            // phải tham chiếu (lời gọi hàm trả tham chiếu như OFFSET —
            // `.call` không mang (sheet, vùng)) thì toàn bộ mô tả nil
            // (đường eval sẽ trả #VALUE! vì mất ranh giới vùng).
            var out: [ReferenceDescriptor] = []
            for p in parts {
                guard let d = referenceDescriptor(of: p, seenNames: seenNames) else { return nil }
                switch d {
                case .union(let inner): out += inner
                default: out.append(d)
                }
            }
            return .union(out)
        case .call(let fname, _)
            where ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()):
            // M7 lát 316: nhánh được chọn là tham chiếu — mô tả của
            // nhánh đó (tránh eval trải lưới cả cột/hàng nguyên như
            // đường 3D ở lát 313); điều kiện/khóa lỗi → nil để đường
            // eval lan lỗi đúng hợp đồng.
            guard let b = selectedBranch(of: e) else { return nil }
            return referenceDescriptor(of: b, seenNames: seenNames)
        case .call(let fname, let fargs) where fname.uppercased() == "LET":
            // M7 lát 322: LET giữ tham chiếu — mô tả của thân trong bộ
            // đánh giá con đã ràng buộc biến (như threeDSpillWindows/
            // letCall): gán biến qua cùng chuỗi ghi neo/cửa sổ/vùng
            // thường/mô tả — cửa sổ OFFSET/INDEX trên tràn 3D, neo tràn
            // 3D, vùng thường một sheet, mô tả tham chiếu (vùng 3D
            // thường/giao/hợp nhất/tràn một sheet); một biến chỉ giữ
            // một trong bảy (xem letCall), còn lại xóa. Chỉ ghi bốn
            // bản đồ mà mô tả đọc (spillWindows3D/spillAnchors3D/
            // plainRefs/descriptorRefs); ba neo tràn một sheet không
            // dùng cho mô tả nên không ghi ở đây. Giá trị gán lỗi /
            // số đối số sai / tên gán không phải `.name` → nil để đường
            // eval lan lỗi đúng hợp đồng. Đệ quy LET lồng nhau chặn
            // bởi chính cây AST hữu hạn (mỗi lần đệ quy tiêu một nút LET).
            guard fargs.count >= 3, fargs.count % 2 == 1 else { return nil }
            var sub = self
            var i = 0
            while i < fargs.count - 1 {
                guard case .name(let n) = fargs[i] else { return nil }
                let v = sub.eval(fargs[i + 1])
                if case .scalar(let cv) = v, case .error = cv { return nil }
                let key = n.uppercased()
                if let w = sub.threeDSpillWindows(of: fargs[i + 1]) {
                    sub.spillWindows3D[key] = w
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.plainRefs.removeValue(forKey: key)
                    sub.descriptorRefs.removeValue(forKey: key)
                } else if let a3 = sub.threeDSpillAnchor(of: fargs[i + 1]) {
                    sub.spillAnchors3D[key] = a3
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.plainRefs.removeValue(forKey: key)
                    sub.descriptorRefs.removeValue(forKey: key)
                } else if let pr = sub.plainRangeRef(of: fargs[i + 1]) {
                    sub.plainRefs[key] = pr
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.descriptorRefs.removeValue(forKey: key)
                } else if let d = sub.referenceDescriptor(of: fargs[i + 1], seenNames: seenNames) {
                    // Truyền `seenNames` xuống để tên vòng qua LET
                    // (tên có công thức là LET mà gán lại chính tên đó)
                    // bị chặn như ở case `.name`, không đệ quy vô hạn.
                    sub.descriptorRefs[key] = d
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.plainRefs.removeValue(forKey: key)
                } else {
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.plainRefs.removeValue(forKey: key)
                    sub.descriptorRefs.removeValue(forKey: key)
                }
                sub.env[key] = v
                i += 2
            }
            return sub.referenceDescriptor(of: fargs[fargs.count - 1], seenNames: seenNames)
        case .apply(let callee, let argExprs):
            // M7 lát 349: lời gọi LAMBDA trả tham chiếu đa vùng (giao nhau
            // với tràn 3D, hợp nhất chứa 3D, vùng 3D thường — eval ra
            // `.areas` nhưng đã xếp lưới, mất ranh giới vùng; trước đây
            // AREAS/ISREF/ROW/CELL trên lời gọi đều #VALUE!/FALSE vì mô
            // tả không nhìn xuyên lời gọi, dù giá trị/lưới vẫn đúng).
            // Mô tả của thân trong bộ đánh giá con đã ràng buộc tham số
            // (như `threeDSpillWindows` (.apply) / `lambdaEndpoint`,
            // lát 215/227): đối số tính TRƯỚC ở nơi gọi, rồi ghi bốn
            // bản đồ mà mô tả đọc (spillWindows3D/spillAnchors3D/
            // plainRefs/descriptorRefs) với cùng thứ tự ưu tiên như
            // case LET ở trên (một tham số chỉ giữ một trong bốn).
            // Callee không phải lambda / thừa đối số / đối số lỗi → nil
            // để đường thường trả lỗi đúng hợp đồng; thân không phải
            // tham chiếu → nil. Đệ quy lambda lồng nhau chặn bởi cây
            // AST hữu hạn (mỗi lần đệ quy tiêu một nút .apply; gọi đệ
            // quy qua tên bị chặn bởi `seenNames` ở case .call dưới).
            guard case .lambda(let params, let body, let captured) = eval(callee) else { return nil }
            guard argExprs.count <= params.count else { return nil }
            var values: [EvalValue] = []
            values.reserveCapacity(argExprs.count)
            for a in argExprs {
                // M7 lát 395: đối số trống tường minh -> omitted (như
                // applyLambdaValue).
                let v = a == .empty ? EvalValue.omitted : eval(a)
                if case .scalar(let cv) = v, case .error = cv { return nil }
                values.append(v)
            }
            let windows3D = argExprs.map { threeDSpillWindows(of: $0) }
            let anchors3D = argExprs.map { threeDSpillAnchor(of: $0) }
            let plains = argExprs.map { plainRangeRef(of: $0) }
            let descs = argExprs.map { referenceDescriptor(of: $0, seenNames: seenNames) }
            var sub = self
            sub.lambdaDepth += 1
            sub.env = captured
            let plainParams = params.map { $0.hasSuffix("?") ? String($0.dropLast()) : $0 }
            sub.lambdaParamNames.formUnion(plainParams)
            let padded = values + Array(repeating: EvalValue.omitted, count: params.count - values.count)
            for (p, v) in zip(plainParams, padded) { sub.env[p] = v }
            for (i, p) in plainParams.enumerated() {
                if let w = i < windows3D.count ? windows3D[i] : nil {
                    sub.spillWindows3D[p] = w
                    sub.spillAnchors3D.removeValue(forKey: p)
                    sub.plainRefs.removeValue(forKey: p)
                    sub.descriptorRefs.removeValue(forKey: p)
                } else if let a3 = i < anchors3D.count ? anchors3D[i] : nil {
                    sub.spillAnchors3D[p] = a3
                    sub.spillWindows3D.removeValue(forKey: p)
                    sub.plainRefs.removeValue(forKey: p)
                    sub.descriptorRefs.removeValue(forKey: p)
                } else if let pr = i < plains.count ? plains[i] : nil {
                    sub.plainRefs[p] = pr
                    sub.spillWindows3D.removeValue(forKey: p)
                    sub.spillAnchors3D.removeValue(forKey: p)
                    sub.descriptorRefs.removeValue(forKey: p)
                } else if let d = i < descs.count ? descs[i] : nil {
                    sub.descriptorRefs[p] = d
                    sub.spillWindows3D.removeValue(forKey: p)
                    sub.spillAnchors3D.removeValue(forKey: p)
                    sub.plainRefs.removeValue(forKey: p)
                } else {
                    sub.spillWindows3D.removeValue(forKey: p)
                    sub.spillAnchors3D.removeValue(forKey: p)
                    sub.plainRefs.removeValue(forKey: p)
                    sub.descriptorRefs.removeValue(forKey: p)
                }
            }
            sub.spillWindows3D = sub.spillWindows3D.filter { sub.env[$0.key] != nil }
            sub.spillAnchors3D = sub.spillAnchors3D.filter { sub.env[$0.key] != nil }
            sub.plainRefs = sub.plainRefs.filter { sub.env[$0.key] != nil }
            sub.descriptorRefs = sub.descriptorRefs.filter { sub.env[$0.key] != nil }
            return sub.referenceDescriptor(of: body, seenNames: seenNames)
        case .call(let fname, _) where fname.uppercased() == "INDEX":
            // M7 lát 317: INDEX trên tràn làm toán hạng giao — mô tả là
            // ô/hàng/cột INDEX chọn trong cửa sổ tràn (qua `spillWindow`,
            // như đầu mút `:` ở `rangeEndpoint`: trực tiếp, qua tên,
            // nhánh được chọn, LET giữ tràn/cửa sổ OFFSET, INDEX lồng
            // nhau). INDEX trên vùng thường đã trả `.ref` qua eval nên
            // không cần mô tả ở đây (`spillWindow` nil vì `spillGrid`
            // nil); chỉ số lỗi / vượt lưới / neo không tràn → nil để
            // đường eval lan lỗi đúng hợp đồng (#REF!/#VALUE!/#N/A...).
            guard let w = spillWindow(of: e) else { return nil }
            return .single(sheet: w.sheet, range: w.range)
        case .call(let fname, let fargs) where fname.uppercased() == "INDIRECT":
            // M7 lát 385: INDIRECT trả tham chiếu — mô tả của biểu thức
            // đã phân tích từ chuỗi (A1), gồm hợp nhất đa vùng
            // INDIRECT("(A1:A2,B1:B2)") như Excel; chuỗi không phải
            // tham chiếu, dạng R1C1, hoặc đối số lỗi → nil để đường
            // eval lan lỗi đúng hợp đồng (#REF!).
            guard fargs.count >= 1, case .string(let text) = scalar(eval(fargs[0])) else { return nil }
            if fargs.count > 1 {
                let a1Flag = scalar(eval(fargs[1]))
                if a1Flag == .bool(false) || a1Flag == .number(0) { return nil }
            }
            guard let parsed = try? FormulaParser.parse(text) else { return nil }
            // M7 lat 432: chuoi 3D thuong qua INDIRECT -> #REF! o
            // duong eval (INDIRECT khong nhan 3D nhu Excel) nen mo
            // ta cung nil de duong mo ta khong tinh truoc (ROWS/
            // SUM qua INDIRECT 3D phai ra #REF!).
            guard let d = referenceDescriptor(of: parsed, seenNames: seenNames),
                  !descriptorHasPlain3D(d) else { return nil }
            return d
        case .call(let fname, _):
            // M7 lát 349: lời gọi LAMBDA qua tên giữ lambda (`LamGiao(...)`
            // → `.call`) — chuẩn hoá về `.apply` để case `.apply` ở trên
            // theo được mô tả của thân đã ràng buộc tham số (như
            // `threeDSpillWindows` / `lambdaEndpoint`, lát 227/228).
            // Tên đệ quy qua chính nó bị chặn bởi `seenNames` (như case
            // `.name`); không phải lambda → `lambdaCallForm` nil nên rơi
            // xuống `default` như cũ.
            guard !seenNames.contains(fname.uppercased()),
                  let f = lambdaCallForm(e) else { return nil }
            return referenceDescriptor(of: f, seenNames: seenNames.union([fname.uppercased()]))
        case .name(let n):
            // M7 lát 316: biến LET/LAMBDA giữ vùng thường qua nhánh
            // (`plainRefs`, lát 309) — kiểm trước tên định nghĩa vì
            // biến cục bộ che tên ngoài (như `plainRangeRef`).
            if let r = plainRefs[n.uppercased()] {
                return .single(sheet: r.sheet, range: r.range)
            }
            // M7 lát 322: biến LET/LAMBDA giữ tràn 3D / vùng 3D —
            // mô tả đã ghi khi gán (spillWindows3D/spillAnchors3D/
            // descriptorRefs); biến cục bộ che tên ngoài như trên.
            // Chỉ đọc khi biến còn trong phạm vi (`env` còn giữ) để
            // bản đồ cũ không lọt qua `definedNameCall`/rebase.
            // Neo không tràn / bị chặn → `threeDSpillWindowList` nil
            // nên rơi xuống đường eval lan lỗi đúng hợp đồng, như
            // case `.spill`.
            let key322 = n.uppercased()
            if env[key322] != nil {
                if let w = spillWindows3D[key322] { return .spill3D(windows: w) }
                if spillAnchors3D[key322] != nil, let w = threeDSpillWindowList(of: e) {
                    return .spill3D(windows: w)
                }
                if let d = descriptorRefs[key322] { return d }
            }
            if let (sh, r) = context.definedNameTarget(n) {
                guard let s = context.resolveSheet(sh) else { return nil }
                return .single(sheet: s, range: r)
            }
            let key = n.uppercased()
            guard !seenNames.contains(key),
                  let ex = context.definedNameExpr(n) else { return nil }
            return referenceDescriptor(of: ex, seenNames: seenNames.union([key]))
        case .qualifiedName(let sh, let n):
            // Như eval (lát 102): biểu thức đích tính trong ngữ cảnh
            // sheet được định rõ; chống vòng tên bằng khóa `SCOPE!TÊN`.
            guard let scope = context.resolveSheet(sh) else { return nil }
            if let (tsh, r) = context.definedNameTarget(scopeSheet: scope, name: n) {
                guard let s = context.resolveSheet(tsh) else { return nil }
                return .single(sheet: s, range: r)
            }
            let key = "\(scope.uppercased())!\(n.uppercased())"
            guard !seenNames.contains(key),
                  let ex = context.definedNameExpr(scopeSheet: scope, name: n) else { return nil }
            let sub = rebasedEvaluator(to: scope)
            return sub.referenceDescriptor(of: ex, seenNames: seenNames.union([key]))
        case .spill:
            // M7 lát 315: giao nhau với tràn một sheet (`A1#`) — mô tả
            // là cửa sổ tràn (sheet, vùng) qua `spillRange` (theo được
            // tràn trực tiếp, tên `=A1#`, INDIRECT("A1#"), nhánh
            // CHOOSE/IF chọn tràn, cửa sổ OFFSET trên tràn...). Neo
            // không tràn / bị chặn → `spillRange` ném lỗi → nil để
            // đường eval lan lỗi đúng hợp đồng (#VALUE!/#SPILL!).
            // M7 lát 319: tràn 3D (`S1:S3!A1#`) có cửa sổ khác nhau
            // từng sheet nên `spillRange` nil — mô tả là `.spill3D`
            // qua `threeDSpillWindowList` (tràn trực tiếp, tên,
            // INDIRECT("S1:S3!A1#"), nhánh chọn tràn, OFFSET/INDEX/
            // TRIMRANGE trên tràn 3D, biến LET/LAMBDA giữ tràn/cửa sổ
            // 3D). Neo không tràn / bị chặn / lỗi neo → nil để đường
            // eval lan lỗi đúng hợp đồng như tràn một sheet.
            if let r = try? spillRange(e) {
                return .single(sheet: r.sheet, range: r.range)
            }
            if let w = threeDSpillWindowList(of: e) {
                return .spill3D(windows: w)
            }
            return nil
        default:
            // Vô hướng, mảng, lời gọi hàm (kể cả OFFSET/INDIRECT trả
            // tham chiếu — `.call` không mang (sheet, vùng); các đường
            // đó đi qua eval `.ref` ở `spaceOperandDescriptor`).
            // Hợp nhất đã có case riêng ở trên (lát 314); tràn đã có
            // case `.spill` riêng ở trên (lát 315).
            return nil
        }
    }

    /// Mô tả tham chiếu của một toán hạng giao nhau: eval ra `.ref` thì
    /// dùng thẳng (qua được OFFSET/INDEX/INDIRECT/`:` cùng sheet/bảng/
    /// tên giữ `.ref`); ngược lại trích từ AST (giữ được tập sheet 3D
    /// mà eval đã xếp thành `.areas`). Nil khi toán hạng không phải tham
    /// chiếu. Không lan lỗi vô hướng — tầng gọi eval trước và lan lỗi
    /// như `spaceIntersectValue`. Không `private` để
    /// FormulaFunctionsSlice2 dùng chung (lát 313).
    func spaceOperandDescriptor(of e: FormulaExpr, eval v: EvalValue) -> ReferenceDescriptor? {
        if case .ref(let s, let rg) = v { return .single(sheet: s, range: rg) }
        // M7 lát 315: toán hạng tràn — eval ra `.array` (lưới tràn)
        // nên nhánh `.ref` trên không bắt được; cửa sổ qua
        // `spillRange` (theo được biến LET/LAMBDA giữ tràn hay cửa sổ
        // OFFSET trên tràn, tên `=A1#`, INDIRECT("A1#"), nhánh
        // CHOOSE/IF chọn tràn...). Chỉ khi eval là mảng (tràn thật sự
        // tính được — lỗi đã lan ở tầng gọi trước khi tới đây); mảng
        // hằng / kết quả hàm → `spillRange` nil.
        if case .array = v, let r = try? spillRange(e) {
            return .single(sheet: r.sheet, range: r.range)
        }
        // M7 lát 319: toán hạng tràn 3D — eval ra `.array` (lưới tràn
        // xếp chồng, `stackedSpillGrids`) hay `.areas` (qua đường `:`)
        // nên nhánh `.ref` trên và nhánh tràn một sheet đều không bắt
        // được; cửa sổ theo từng sheet qua `threeDSpillWindowList`
        // (tràn trực tiếp, tên, INDIRECT, nhánh chọn tràn, OFFSET/
        // INDEX/TRIMRANGE trên tràn 3D, biến LET/LAMBDA giữ tràn/cửa
        // sổ 3D). Chỉ khi eval là mảng/vùng xếp chồng (tràn thật sự
        // tính được — lỗi đã lan ở tầng gọi trước khi tới đây); mảng
        // hằng / kết quả hàm → `threeDSpillWindowList` nil nên vẫn
        // #VALUE! như cũ.
        if case .array = v, let w = threeDSpillWindowList(of: e) {
            return .spill3D(windows: w)
        }
        if case .areas = v, let w = threeDSpillWindowList(of: e) {
            return .spill3D(windows: w)
        }
        // M7 lát 316: vùng thường qua nhánh IF/IFS/SWITCH/CHOOSE —
        // trực tiếp, qua biến LET/LAMBDA (`plainRefs`), qua lời gọi
        // LAMBDA có tên hay tên có công thức là nhánh — `eval` trải
        // `.ref` thành `.array` (ifScalarCond, lát 117) nên theo vùng
        // qua `plainRangeRef` (lát 309). Chỉ khi eval là mảng (vùng
        // thật sự tính được — lỗi đã lan ở tầng gọi trước khi tới
        // đây); mảng hằng / kết quả hàm → `plainRangeRef` nil nên
        // vẫn #VALUE!.
        if case .array = v, let r = plainRangeRef(of: e) {
            return .single(sheet: r.sheet, range: r.range)
        }
        // M7 lát 318: toán hạng là kết quả INDEX 1 ô trên tràn — eval
        // là vô hướng nên hai nhánh `.array` trên không bắt được; cửa
        // sổ qua `spillWindow` (theo được INDEX trực tiếp, biến
        // LET/LAMBDA giữ kết quả INDEX, LET/lời gọi LAMBDA trả kết quả
        // INDEX — như đầu mút `:` ở `rangeEndpoint`). Lỗi vô hướng đã
        // lan ở tầng gọi trước khi tới đây nên chỉ vô hướng không lỗi
        // mới tra cửa sổ; chỉ số lỗi / vượt lưới → `spillWindow` nil
        // nên rơi xuống `referenceDescriptor` rồi #VALUE! như cũ.
        if case .scalar(let cv) = v {
            if case .error = cv { /* lỗi đã lan — không mô tả */ }
            else if let w = spillWindow(of: e) {
                return .single(sheet: w.sheet, range: w.range)
            }
        }
        return referenceDescriptor(of: e)
    }

    /// Mô tả tham chiếu của một biểu thức đa vùng (M7 lát 322) — dùng
    /// cho ROW/COLUMN/ROWS/COLUMNS khi eval ra `.areas` (tham chiếu 3D,
    /// giao tràn 3D, LET/IF/tên bọc giao/vùng 3D): giao nhau dùng mô tả
    /// của hai toán hạng (như nhánh nhanh của `rowsColumns`, theo được
    /// OFFSET/INDIRECT qua eval); còn lại dùng `referenceDescriptor`
    /// (nay theo được LET). Trả nil khi không phải tham chiếu đa vùng
    /// (hằng/mảng/lỗi) — nơi gọi rơi xuống đường eval thường. Tràn 3D
    /// trần eval ra `.array` nên không về đây.
    func multiAreaDescriptor(of e: FormulaExpr) -> ReferenceDescriptor? {
        switch e {
        case .spaceIntersect(let x, let y):
            guard let lDesc = spaceOperandDescriptor(of: x, eval: eval(x)),
                  let rDesc = spaceOperandDescriptor(of: y, eval: eval(y)),
                  let hit = lDesc.intersection(rDesc) else { return nil }
            return hit
        default:
            return referenceDescriptor(of: e)
        }
    }

    private func unionValue(_ parts: [FormulaExpr], plain3D: Bool = false) -> EvalValue {
        // M7 lat 429: trong ngu canh ep mang ngoai CSE, hop nhat hai
        // toan cot xep chong 2097152 o phai dung duoc nhu Excel (tran
        // 4M nhu materialize lat 428); tran 1M cu lam CORREL hop nhat
        // toan cot -> #VALUE!.
        let cap = (arrayForcedDepth > 0 && position == nil) ? 4_000_000 : Self.maxElementwiseCells
        var grids: [[[CellValue]]] = []
        var maxCols = 0
        var total = 0
        for p in parts {
            let v = eval(p)
            if let err = unionCallPartError(p) { return .scalar(.error(err)) }
            // M7 lat 413: phan tham chieu tra loi vo huong (giao rong
            // #NULL!, cot/bang la #REF!, This Row ngoai bang #VALUE!)
            // dong gop mot o loi vao luoi xep chong tai vi tri vung do
            // (CSE thay [#NULL!,2,...], o thuong lay o dau luoi nhu
            // moi hop nhat tran lat 374); phan tham chieu rong (cot
            // cau truc 0 hang — eval tra `.scalar(.empty)`, lat 103)
            // dong gop 0 hang. Truoc day ca hai lam ca hop nhat thanh
            // loi vo huong/#VALUE!. Loi cua loi goi tra gia tri giu
            // nguyen qua unionCallPartError o tren (lat 275).
            // Ngoai le: phan tran (`.spill`/`#`, mo ta spill3D, loi
            // #SPILL!) va phan 3D thuong (mo ta `.multi` nhieu sheet,
            // nut `.range3D` ke ca dao thu tu sheet -> #REF!) giu lan
            // loi vo huong nhu cu — trang thai tran/3D khong phai gia
            // tri o de xep vao luoi (neo bi chan lam ca hop nhat
            // #SPILL! vo huong, CSE toan #SPILL! nhu lat 373).
            if case .scalar(let c) = v, p.isReference {
                if case .error(let code) = c {
                    if code == FormulaErrors.spill || unionPartIsSpillOr3D(p) {
                        return .scalar(c)
                    }
                    grids.append([[c]])
                    maxCols = max(maxCols, 1)
                    total += 1
                    guard total <= cap else {
                        return .scalar(.error(FormulaErrors.value))
                    }
                    continue
                }
                if case .empty = c {
                    grids.append([])
                    continue
                }
            }
            guard let g = materialize(v) else {
                return .scalar(.error(FormulaErrors.value))
            }
            if g.isEmpty {
                // Luoi 0 hang tu phan tham chieu (vd. hop nhat long
                // nhau toan vung rong) — dong gop 0 hang nhu tren.
                if p.isReference || p.isUnionableCall {
                    grids.append([])
                    continue
                }
                return .scalar(.error(FormulaErrors.value))
            }
            // Chỉ vùng/tên vùng trả tham chiếu và mảng từ hợp nhất lồng nhau mới
            // được xếp; hằng vô hướng (vd. tên hằng) không phải tham chiếu.
            // M7 lát 324: `.areas` cũng là tham chiếu — chỉ sinh từ hợp
            // nhất lồng nhau hay tham chiếu 3D xếp chồng (như `S1:S3!A2:B3`
            // hay tràn 3D `S1:S3!A1#`), nên xếp lưới như `.ref`/`.array`
            // (`materialize` đã xử lý `.areas`); trước đây phần 3D bị
            // loại khiến `eval` của hợp nhất chứa 3D thành #VALUE! vô
            // hướng, rồi `letCall`/`applyLambdaValues` lan lỗi ngay nên
            // LET/LAMBDA giữ hợp nhất `(tràn 3D, vùng 3D)` không dùng
            // được làm toán hạng giao nhau. Hằng vô hướng vẫn #VALUE!
            // như cũ (chỉ `.areas` từ tham chiếu mới tới được đây).
            switch v {
            case .ref, .array, .areas: break
            default: return .scalar(.error(FormulaErrors.value))
            }
            total += g.reduce(0) { $0 + $1.count }
            guard total <= cap else {
                return .scalar(.error(FormulaErrors.value))
            }
            maxCols = max(maxCols, g.first?.count ?? 0)
            grids.append(g)
        }
        var out: [[CellValue]] = []
        for g in grids {
            for row in g {
                var line = row
                while line.count < maxCols { line.append(.empty) }
                out.append(line)
            }
        }
        // M7 lát 108: giữ dấu "nhiều vùng" (.areas) thay vì .array — scalar()
        // ở ô thường phải từ chối, không lấy góc trên-trái như mảng tràn.
        return .areas(out, plain3D: plain3D)
    }

    /// M7 lat 430: loi THAM CHIEU cua mot phan hop nhat (giao rong
    /// #NULL!, cot/bang la #REF!...) — cung dieu kien dong gop o loi
    /// cua unionValue lat 413 (phan tham chieu tra loi vo huong,
    /// khong phai tran/3D, vi phan tran/3D da lan loi vo huong o
    /// unionValue). pairedNumbers dung de lan loi nay truoc kiem
    /// lech kich thuoc #N/A (tien le MDETERM lat 418).
    func unionPartReferenceError(_ e: FormulaExpr) -> String? {
        switch e {
        case .union(let parts):
            for p in parts {
                if let err = unionPartReferenceError(p) { return err }
                let v = eval(p)
                if case .scalar(let c) = v, p.isReference, case .error(let code) = c,
                   code != FormulaErrors.spill, !unionPartIsSpillOr3D(p) {
                    return code
                }
            }
            return nil
        case .name(let n):
            if let expr = context.definedNameExpr(n) { return unionPartReferenceError(expr) }
            return nil
        default:
            return nil
        }
    }

    /// M7 lat 431 (sua hoi quy B2 structured): loi phan hop nhat lan
    /// toan-lan-goi trong ham mang dong chi khi phan loi la tham
    /// chieu thuong khong cau truc (giao rong toan cot
    /// Data!W:W Data!X:X lan #NULL!), hoac tham chieu cau truc
    /// khong phan giai duoc ten (bang/cot la — #REF! lan), hoac hop
    /// nhat chua vung toan cot/toan hang (truc lat 431: totals vang
    /// mat cung toan cot lan #REF!). Phan cau truc phan giai duoc
    /// nhung rong (giao rong Tbl[Gia] Data!D2:D3, #Totals vang mat
    /// tren truc cau truc lat 413/415) dong gop hang loi vao luoi
    /// xep chong nhu unionValue: SORT xep loi cuoi, DROP bo hang
    /// loi, TOCOL ignore_errors bo loi, CHOOSEROWS hang 2 lay duoc.
    func dynamicUnionPartError(_ e: FormulaExpr) -> String? {
        guard let (code, part) = unionErrorPart(e) else { return nil }
        if structuredPartResolvable(part), !unionTouchesSheetEdge(e) { return nil }
        return code
    }

    /// Phan hop nhat dau tien tra loi vo huong (cung dieu kien
    /// unionPartReferenceError lat 430) kem bieu thuc phan do.
    private func unionErrorPart(_ e: FormulaExpr) -> (code: String, part: FormulaExpr)? {
        switch e {
        case .union(let parts):
            for p in parts {
                if let hit = unionErrorPart(p) { return hit }
                let v = eval(p)
                if case .scalar(let c) = v, p.isReference, case .error(let code) = c,
                   code != FormulaErrors.spill, !unionPartIsSpillOr3D(p) {
                    return (code, p)
                }
            }
            return nil
        case .name(let n):
            if let expr = context.definedNameExpr(n) { return unionErrorPart(expr) }
            return nil
        default:
            return nil
        }
    }

    /// Cay bieu thuc co nut structuredRef phan giai duoc ten khong:
    /// true khi co it nhat mot structuredRef va MOI structuredRef
    /// trong cay (ke ca qua ten dinh nghia) deu co bang ton tai +
    /// moi cot duoc neu (ke ca hai dau khoang cot) deu ton tai
    /// trong bang. Bang/cot la -> false (loi khong phan giai duoc
    /// ten, lan toan-lan-goi). #Totals/#Headers vang mat van phan
    /// giai duoc (muc ton tai, vung rong) — xep hang loi lat 415.
    private func structuredPartResolvable(_ e: FormulaExpr) -> Bool {
        var found = false
        var allResolvable = true
        func walk(_ x: FormulaExpr, _ seen: Set<String>) {
            switch x {
            case .structuredRef(let tname, _, let cols):
                found = true
                guard let t = context.table(named: tname) else { allResolvable = false; return }
                for c in cols {
                    for end in c.split(separator: ":", omittingEmptySubsequences: false) {
                        if !t.columns.contains(where: { $0.caseInsensitiveCompare(String(end)) == .orderedSame }) {
                            allResolvable = false
                        }
                    }
                }
            case .name(let n):
                let key = n.uppercased()
                if !seen.contains(key), let ex = context.definedNameExpr(n) { walk(ex, seen.union([key])) }
            case .union(let parts):
                for p in parts { walk(p, seen) }
            case .spaceIntersect(let a, let b), .rangeOp(let a, let b), .binary(_, let a, let b):
                walk(a, seen); walk(b, seen)
            case .unary(_, let a), .intersect(let a), .spill(let a), .percent(let a):
                walk(a, seen)
            case .call(_, let args):
                for a in args { walk(a, seen) }
            case .apply(let f, let args):
                walk(f, seen); for a in args { walk(a, seen) }
            default:
                break
            }
        }
        walk(e, [])
        return found && allResolvable
    }

    /// Hop nhat (ke ca qua ten dinh nghia) co chua vung toan
    /// cot/toan hang (span tron chieu sheet) khong — truc lat 431.
    private func unionTouchesSheetEdge(_ e: FormulaExpr) -> Bool {
        var hit = false
        func walk(_ x: FormulaExpr, _ seen: Set<String>) {
            if hit { return }
            switch x {
            case .range(_, let r), .range3D(_, _, let r):
                if (r.start.row == 1 && r.end.row == CellReference.maxRow)
                    || (r.start.column == 1 && r.end.column == CellReference.maxColumn) { hit = true }
            case .name(let n):
                let key = n.uppercased()
                if !seen.contains(key), let ex = context.definedNameExpr(n) { walk(ex, seen.union([key])) }
            case .union(let parts):
                for p in parts { walk(p, seen) }
            case .spaceIntersect(let a, let b), .rangeOp(let a, let b), .binary(_, let a, let b):
                walk(a, seen); walk(b, seen)
            case .unary(_, let a), .intersect(let a), .spill(let a), .percent(let a):
                walk(a, seen)
            case .call(_, let args):
                for a in args { walk(a, seen) }
            case .apply(let f, let args):
                walk(f, seen); for a in args { walk(a, seen) }
            default:
                break
            }
        }
        walk(e, [])
        return hit
    }

    /// Phần hợp nhất có phải tham chiếu tràn hay 3D thường không (M7
    /// lat 413): mô tả chứa `.spill3D` hay `.multi` nhiều sheet (kể
    /// cả qua tên/LET/nhánh IF-CHOOSE mà `referenceDescriptor` theo
    /// được), hoặc cây biểu thức chứa nút `.spill`/`.range3D` (3D
    /// đảo thứ tự sheet cho mô tả nil nhưng vẫn là 3D — lỗi #REF!
    /// của nó lan vô hướng như cũ, không đóng góp ô lỗi).
    private func unionPartIsSpillOr3D(_ p: FormulaExpr) -> Bool {
        if let d = referenceDescriptor(of: p) {
            func has(_ d: ReferenceDescriptor) -> Bool {
                switch d {
                case .spill3D: return true
                case .multi(let sheets, _): return sheets.count > 1
                case .union(let parts): return parts.contains(where: has)
                case .single: return false
                }
            }
            if has(d) { return true }
        }
        func walk(_ e: FormulaExpr) -> Bool {
            switch e {
            case .spill, .range3D: return true
            case .union(let parts): return parts.contains(where: walk)
            case .spaceIntersect(let x, let y), .rangeOp(let x, let y):
                return walk(x) || walk(y)
            case .unary(_, let x), .percent(let x), .intersect(let x):
                return walk(x)
            default: return false
            }
        }
        return walk(p)
    }

    // MARK: Mảng trong công thức thường (M7 lát 16, INBOX-MAC #17)

    /// Giới hạn ô cho phép tính theo từng phần tử (chống vùng cả cột gây phình lưới).
    private static let maxElementwiseCells = 1_000_000

    /// true nếu giá trị là mảng/vùng có hơn 1 ô.
    private func isMulti(_ v: EvalValue) -> Bool {
        switch v {
        case .scalar, .lambda, .omitted: return false
        case .array(let rows), .areas(let rows, _): return rows.count > 1 || (rows.first?.count ?? 0) > 1
        case .ref(_, let r): return r.start != r.end
        }
    }

    /// Giá trị tràn tại các ô trong `range` (M7 lát 125–126): vùng thường
    /// (`.range`) chứa neo tràn phải đọc cả giá trị tràn của neo, không chỉ
    /// giá trị neo — ô tràn không lưu giá trị vào lưới ô nên `.ref` đọc ra
    /// rỗng. Lát 126: neo có thể nằm TRÊN-TRÁI vùng (tràn tràn vào vùng) —
    /// quét cửa sổ A1..góc dưới-phải của vùng, chỉ phủ các ô TRONG vùng
    /// (giữ `range.contains` khi ghi lưới).
    /// - Neo không tràn / bị chặn (#SPILL!) / lỗi → bỏ qua: ô neo tự đọc
    ///   giá trị đã tính như thường (lỗi lan qua đó), ô kề của tràn bị chặn
    ///   vẫn trống như Excel.
    /// - Lưới chỉ lấy khi tràn thật (>1 ô); tràn 1x1 bằng chính giá trị neo.
    func spillOverlay(sheet: String, range: CellRange) -> [CellReference: CellValue] {
        var out: [CellReference: CellValue] = [:]
        // M7 lát 126: neo trên-trái vùng (tràn tràn vào) — cửa sổ quét từ
        // A1 tới góc dưới-phải của vùng, như `spillCellValue` làm với ô đơn.
        let window = CellRange(CellReference(column: 1, row: 1), range.end)
        for anchor in context.formulaCells(sheet: sheet, range: window) {
            let v = eval(.spill(.cell(sheet: sheet, ref: anchor)))
            guard case .array(let grid) = v, grid.count > 1 || (grid.first?.count ?? 0) > 1 else { continue }
            for (ri, row) in grid.enumerated() {
                for (ci, val) in row.enumerated() {
                    if case .empty = val { continue }
                    let ref = CellReference(column: anchor.column + ci, row: anchor.row + ri)
                    guard range.contains(ref) else { continue }
                    out[ref] = val
                }
            }
        }
        return out
    }

    /// Giá trị tràn tại MỘT ô (M7 lát 125): ô kề của neo tràn (không phải
    /// chính neo) — cho `=D2`, `INDEX(D1:D5,2)`, giao ngầm. Neo phải ở
    /// trên-trái ô vì tràn chỉ đi xuống/phải. Trả nil khi ô không nằm trong
    /// vùng tràn nào (để đường thường đọc giá trị đã lưu).
    func spillCellValue(sheet: String, ref: CellReference) -> CellValue? {
        // M7 lát 230: ô đang được dò thì lần dò lồng trả nil ngay — nếu không,
        // nhiều neo cùng tham chiếu ô trống này sẽ đánh giá lẫn nhau theo cấp
        // số nhân (treo: probe lát 230, 9 công thức cùng đọc Z9).
        let addr = CellAddress(sheet: sheet, ref: ref)
        guard !spillProbe.cells.contains(addr) else { return nil }
        spillProbe.cells.insert(addr)
        defer { spillProbe.cells.remove(addr) }
        let window = CellRange(CellReference(column: 1, row: 1), ref)
        for anchor in context.formulaCells(sheet: sheet, range: window) {
            if anchor == ref { continue }
            let v = eval(.spill(.cell(sheet: sheet, ref: anchor)))
            guard case .array(let grid) = v else { continue }
            let dr = ref.row - anchor.row, dc = ref.column - anchor.column
            guard dr >= 0, dc >= 0, dr < grid.count, dc < (grid.first?.count ?? 0) else { continue }
            let val = grid[dr][dc]
            if case .empty = val { continue }
            return val
        }
        return nil
    }

    /// Đọc một ô, kể cả ô kề của vùng tràn (M7 lát 125): ô tràn không lưu
    /// giá trị vào lưới ô. Chỉ tra tràn khi giá trị đã lưu rỗng — ô neo và
    /// ô thường giữ nguyên giá trị đã tính.
    func valueAt(sheet: String, ref: CellReference) -> CellValue {
        let stored = context.cellValue(sheet: sheet, ref: ref)
        if case .empty = stored, let sp = spillCellValue(sheet: sheet, ref: ref) { return sp }
        return stored
    }

    /// Trải một giá trị thành lưới; nil nếu vượt giới hạn.
    private func materialize(_ v: EvalValue) -> [[CellValue]]? {
        switch v {
        case .scalar(let c): return [[c]]
        // Hàm lambda dùng như mảng → lưới chứa lỗi, lỗi lan ra qua hàm gọi nó.
        case .lambda: return [[.error(FormulaErrors.value)]]
        // Tham số LAMBDA bị bỏ qua dùng như mảng → lưới chứa #VALUE! (M7 lát 87).
        case .omitted: return [[.error(FormulaErrors.value)]]
        case .array(let rows), .areas(let rows, _):
            // M7 lat 426: mang toan cot (ROW(B:B) = 1048576 o) phai
            // materialize duoc cho TAKE/DROP/toan tu phan tu nhu Excel;
            // tran cu 1000000 lam TAKE(ROW(B:B),524288) -> #VALUE!.
            // Tran moi = chieu cao sheet (toan cot); mang lon hon van nil.
            // M7 lat 429: hop nhat toan cot xep chong 2097152 o trong
            // ngu canh ep mang phai materialize duoc (tran 4M nhu tren).
            let areaCap = (arrayForcedDepth > 0 && position == nil) ? 8_388_608 : CellReference.maxRow
            guard rows.reduce(0, { $0 + $1.count }) <= areaCap else { return nil }
            return rows
        case .ref(let sh, let r):
            // M7 lát 125: vùng thường bao neo tràn đọc cả giá trị tràn
            // (ô tràn không lưu vào lưới ô) — phủ lưới tràn lên trên giá
            // trị đã lưu, một lần cho cả vùng.
            let overlay = spillOverlay(sheet: sh, range: r)
            var eff = r
            var nr = eff.end.row - eff.start.row + 1, nc = eff.end.column - eff.start.column + 1
            // M7 lat 428: trong ngu canh ep mang ngoai CSE (SUM/
            // SUMPRODUCT qua flatten/grid), nang vo huong tren tham
            // chieu cham canh sheet phai thay du 1048576 o nhu Excel
            // — o trong sau vung dung van dong gop qua ham nang
            // (YEAR(o trong)=1899, SUMPRODUCT(--(YEAR(AA:AA)=1899))
            // dem du 1048571), cat theo vung dung lam sai tong/dem.
            // CSE giu cat + cua so lat 427 (chi doc toi o CSE dang
            // tinh); tran nang len 4M nhu tran luoi grid().
            let forcedFull = arrayForcedDepth > 0 && position == nil
            let cap = forcedFull ? 4_000_000 : Self.maxElementwiseCells
            if !forcedFull, nr * nc > Self.maxElementwiseCells, let ext = context.usedExtent(sheet: sh) {
                // M7 lat 426: tham chieu cham canh sheet (toan cot B:B,
                // toan hang 12:12, vung mo B2:B1048576) vuot gioi han
                // luoi thi cat theo vung dung + 1 o trong guard (giu ca
                // o tran ngoai vung dung qua overlay) nhu Excel toi uu
                // tham chieu toan cot theo vung dung trong ham mang
                // dong/tra cuu; ROWS/COUNTBLANK khong di duong nay nen
                // van dem du 1048576. Vung lon that (vung dung cung
                // vuot gioi han) van nil nhu cu.
                var endRow = eff.end.row, endCol = eff.end.column
                if eff.end.row == CellReference.maxRow {
                    var last = ext.maxRow
                    for ref in overlay.keys where eff.contains(ref) { last = max(last, ref.row) }
                    endRow = min(endRow, max(last + 1, eff.start.row))
                }
                if eff.end.column == CellReference.maxColumn {
                    var last = ext.maxColumn
                    for ref in overlay.keys where eff.contains(ref) { last = max(last, ref.column) }
                    endCol = min(endCol, max(last + 1, eff.start.column))
                }
                eff = CellRange(eff.start, CellReference(column: endCol, row: endRow))
                nr = eff.end.row - eff.start.row + 1
                nc = eff.end.column - eff.start.column + 1
            }
            guard nr * nc <= cap else { return nil }
            var rows: [[CellValue]] = []
            rows.reserveCapacity(nr)
            for row in eff.start.row...eff.end.row {
                var line: [CellValue] = []
                line.reserveCapacity(nc)
                for col in eff.start.column...eff.end.column {
                    let ref = CellReference(column: col, row: row)
                    line.append(overlay[ref] ?? context.cellValue(sheet: sh, ref: ref))
                }
                rows.append(line)
            }
            return rows
        }
    }

    /// M7 lat 431: luoi logic cua mot gia tri mang — kich thuoc LOGIC
    /// day du (toan cot 1048576 hang, toan hang 16384 cot, hop nhat
    /// xep chong cong don) kem luoi cat theo vung dung + 1 o guard
    /// (nhu materialize) de cac ham mang dong nhay kich thuoc
    /// (SORT/TAKE/DROP/CHOOSEROWS/UNIQUE/TOCOL/WRAP/EXPAND/HSTACK/
    /// VSTACK/TRANSPOSE/FILTER) giu dung kich thuoc Excel thay vi
    /// kich thuoc cat 62 hang: ROWS(SORT(A:A)) = 1048576,
    /// TAKE(A:A,-2) la hai hang cuoi trong, CHOOSEROWS(A:A,6) = 0,
    /// UNIQUE(A:A) gom o trong phan biet. O ngoai luoi cat doc la
    /// trong. Hop nhat/3D xep chong giu tung phan de doc dung o
    /// cua phan sau (CHOOSEROWS hop nhat chi so vao phan hai).
    private struct LogicalGrid {
        var parts: [(grid: [[CellValue]], rows: Int, cols: Int)]
        var rows: Int
        var cols: Int
        var cutRowCount: Int { parts.reduce(0) { $0 + $1.grid.count } }
        var blankRow: [CellValue] { Array(repeating: .empty, count: cols) }
        /// Cac hang cat cua moi phan, dem cot trong toi `cols`.
        var cutGrid: [[CellValue]] {
            var out: [[CellValue]] = []
            out.reserveCapacity(cutRowCount)
            for p in parts {
                for r in p.grid {
                    out.append(r.count == cols ? r : r + Array(repeating: .empty, count: cols - r.count))
                }
            }
            return out
        }
        /// Chi so logic cua hang cat thu t (0-based) trong cutGrid.
        func logicalRowIndex(ofCutRow t: Int) -> Int {
            var rest = t, base = 0
            for p in parts {
                if rest < p.grid.count { return base + rest }
                rest -= p.grid.count
                base += p.rows
            }
            return base + rest
        }
        func cell(_ i: Int, _ j: Int) -> CellValue {
            var rest = i
            for p in parts {
                if rest < p.rows {
                    return rest < p.grid.count && j < (p.grid.first?.count ?? 0) ? p.grid[rest][j] : .empty
                }
                rest -= p.rows
            }
            return .empty
        }
        func row(_ i: Int) -> [CellValue] {
            var rest = i
            for p in parts {
                if rest < p.rows {
                    if rest < p.grid.count {
                        let r = p.grid[rest]
                        return r.count == cols ? r : r + Array(repeating: .empty, count: cols - r.count)
                    }
                    return blankRow
                }
                rest -= p.rows
            }
            return blankRow
        }
        /// Luoi cat dem hang trong toi kich thuoc logic (hang dem
        /// dung chung bo nho qua Array(repeating:) — re).
        func paddedRows() -> [[CellValue]] {
            var out = cutGrid
            if out.count < rows { out += Array(repeating: blankRow, count: rows - out.count) }
            return out
        }
    }

    /// Dung LogicalGrid tu mot EvalValue; `expr` (bieu thuc nguon)
    /// de lay mo ta da vung cho hop nhat/3D xep chong. nil khi luoi
    /// cat vuot tran 4M o (nhu materialize ep mang).
    private func logicalGrid(_ v: EvalValue, _ expr: FormulaExpr? = nil) -> LogicalGrid? {
        switch v {
        case .scalar(let c):
            return LogicalGrid(parts: [(grid: [[c]], rows: 1, cols: 1)], rows: 1, cols: 1)
        case .lambda:
            return LogicalGrid(parts: [(grid: [[.error(FormulaErrors.value)]], rows: 1, cols: 1)], rows: 1, cols: 1)
        case .omitted:
            return LogicalGrid(parts: [(grid: [[.error(FormulaErrors.value)]], rows: 1, cols: 1)], rows: 1, cols: 1)
        case .array(let rows):
            guard !rows.isEmpty, let c = rows.first?.count, c > 0 else { return nil }
            return LogicalGrid(parts: [(grid: rows, rows: rows.count, cols: c)], rows: rows.count, cols: c)
        case .areas(let rows, _):
            guard !rows.isEmpty, let c = rows.first?.count, c > 0 else { return nil }
            if let expr, let d = multiAreaDescriptor(of: expr) {
                func flatten(_ d: ReferenceDescriptor) -> [(sheet: String, range: CellRange)] {
                    switch d {
                    case .single(let s, let rg): return [(s, rg)]
                    case .multi(let sheets, let rg): return sheets.map { ($0, rg) }
                    case .union(let parts): return parts.flatMap(flatten)
                    case .spill3D(let windows): return windows
                    }
                }
                let areas = flatten(d)
                if areas.count > 1 {
                    var parts: [(grid: [[CellValue]], rows: Int, cols: Int)] = []
                    var totalRows = 0, maxCols = c
                    for a in areas {
                        guard let part = logicalGrid(.ref(sheet: a.sheet, range: a.range)) else { return nil }
                        parts.append(contentsOf: part.parts)
                        totalRows += part.rows
                        maxCols = max(maxCols, part.cols)
                    }
                    return LogicalGrid(parts: parts, rows: max(totalRows, rows.count), cols: maxCols)
                }
            }
            return LogicalGrid(parts: [(grid: rows, rows: rows.count, cols: c)], rows: rows.count, cols: c)
        case .ref(let sh, let r):
            let overlay = spillOverlay(sheet: sh, range: r)
            var endRow = r.end.row, endCol = r.end.column
            if r.end.row == CellReference.maxRow || r.end.column == CellReference.maxColumn,
               let ext = context.usedExtent(sheet: sh) {
                if r.end.row == CellReference.maxRow {
                    var last = ext.maxRow
                    for ref in overlay.keys where r.contains(ref) { last = max(last, ref.row) }
                    endRow = min(endRow, max(last + 1, r.start.row))
                }
                if r.end.column == CellReference.maxColumn {
                    var last = ext.maxColumn
                    for ref in overlay.keys where r.contains(ref) { last = max(last, ref.column) }
                    endCol = min(endCol, max(last + 1, r.start.column))
                }
            }
            let nr = endRow - r.start.row + 1, nc = endCol - r.start.column + 1
            guard nr * nc <= 4_000_000 else { return nil }
            var grid: [[CellValue]] = []
            grid.reserveCapacity(nr)
            for row in r.start.row...endRow {
                var line: [CellValue] = []
                line.reserveCapacity(nc)
                for col in r.start.column...endCol {
                    let ref = CellReference(column: col, row: row)
                    line.append(overlay[ref] ?? context.cellValue(sheet: sh, ref: ref))
                }
                grid.append(line)
            }
            return LogicalGrid(parts: [(grid: grid, rows: r.end.row - r.start.row + 1,
                                        cols: r.end.column - r.start.column + 1)],
                               rows: r.end.row - r.start.row + 1,
                               cols: r.end.column - r.start.column + 1)
        }
    }

    /// M7 lat 431: kich thuoc logic suy tu mo ta tham chieu (hop
    /// nhat/3D xep chong cong hang, cot lay max nhu unionValue).
    private func descriptorDims(_ d: ReferenceDescriptor) -> (rows: Int, cols: Int) {
        switch d {
        case .single(_, let r):
            return (r.end.row - r.start.row + 1, r.end.column - r.start.column + 1)
        case .multi(let sheets, let r):
            return (sheets.count * (r.end.row - r.start.row + 1), r.end.column - r.start.column + 1)
        case .union(let parts):
            var rows = 0, cols = 0
            for p in parts { let dd = descriptorDims(p); rows += dd.rows; cols = max(cols, dd.cols) }
            return (rows, cols)
        case .spill3D(let windows):
            var rows = 0, cols = 0
            for w in windows {
                rows += w.range.end.row - w.range.start.row + 1
                cols = max(cols, w.range.end.column - w.range.start.column + 1)
            }
            return (rows, cols)
        }
    }

    /// M7 lat 431: kich thuoc logic suy tu CAU TRUC bieu thuc, khong
    /// can materialize du 1048576 hang — phep so sanh/toan tu tren
    /// tham chieu cham canh sheet cat luoi theo vung dung khi tinh
    /// (CSE) nen mang ket qua chi co so hang cat, nhung hinh logic
    /// cua no van la toan cot (FILTER(A:A,A:A>25) hop le, khong
    /// #VALUE! lech hang). Mang da tinh that (FILTER/SORT/TAKE...)
    /// tra nil de lay kich thuoc mang da tinh. INDEX(...,0,cot)/
    /// INDEX(...,hang,0) lay truc tu kich thuoc logic cua mang nguon.
    private func structuralDims(of e: FormulaExpr) -> (rows: Int, cols: Int)? {
        switch e {
        case .number, .string, .bool, .error, .empty, .emptyValue, .intersect:
            return (1, 1)
        case .cell:
            return (1, 1)
        case .range(_, let r):
            return (r.end.row - r.start.row + 1, r.end.column - r.start.column + 1)
        case .array(let rows):
            return (rows.count, rows.first?.count ?? 0)
        case .unary(_, let sub), .percent(let sub):
            return structuralDims(of: sub)
        case .binary(_, let l, let r):
            guard let ld = structuralDims(of: l), let rd = structuralDims(of: r) else { return nil }
            return (max(ld.rows, rd.rows), max(ld.cols, rd.cols))
        case .call(let name, let cargs):
            switch name {
            case "INDEX":
                guard cargs.count >= 2, let ad = structuralDims(of: cargs[0]) ?? dimsViaEval(cargs[0]) else { return nil }
                let rn = intFromScalar(scalar(eval(cargs[1]))) ?? -1
                if cargs.count >= 3 {
                    let cn = intFromScalar(scalar(eval(cargs[2]))) ?? -1
                    return (rn == 0 ? ad.rows : 1, cn == 0 ? ad.cols : 1)
                }
                return rn == 0 ? ad : (1, 1)
            case "TRANSPOSE":
                guard let ad = cargs.first.flatMap({ structuralDims(of: $0) ?? dimsViaEval($0) }) else { return nil }
                return (ad.cols, ad.rows)
            case "ROW":
                guard let ad = cargs.first.flatMap({ structuralDims(of: $0) ?? dimsViaEval($0) }) else { return nil }
                return (ad.rows, 1)
            case "COLUMN":
                guard let ad = cargs.first.flatMap({ structuralDims(of: $0) ?? dimsViaEval($0) }) else { return nil }
                return (1, ad.cols)
            case "OFFSET":
                guard cargs.count >= 3, let ad = structuralDims(of: cargs[0]) ?? dimsViaEval(cargs[0]) else { return nil }
                let h = cargs.count >= 4 ? intFromScalar(scalar(eval(cargs[3]))) : nil
                let w = cargs.count >= 5 ? intFromScalar(scalar(eval(cargs[4]))) : nil
                return (h ?? ad.rows, w ?? ad.cols)
            case "IF":
                if cargs.count >= 2, let d = structuralDims(of: cargs[1]) { return d }
                if cargs.count >= 3 { return structuralDims(of: cargs[2]) }
                return nil
            case "INDIRECT":
                return dimsViaEval(e)
            default:
                return nil
            }
        default:
            if let d = referenceDescriptor(of: e) { return descriptorDims(d) }
            return nil
        }
    }

    /// Kich thuoc logic qua eval (chi dung khi cau truc khong suy
    /// duoc, vd. INDIRECT chuoi toan cot tra .ref).
    private func dimsViaEval(_ e: FormulaExpr) -> (rows: Int, cols: Int)? {
        let v = eval(e)
        if case .ref = v, let g = logicalGrid(v, e) { return (g.rows, g.cols) }
        return nil
    }

    /// Kich thuoc logic cua mot gia tri mang kem bieu thuc nguon:
    /// mang da tinh lay kich thuoc that, tru khi cau truc bieu thuc
    /// cho kich thuoc logic lon hon (luoi cat cua phep nang tren
    /// tham chieu cham canh sheet).
    private func logicalDims(of e: FormulaExpr, _ v: EvalValue) -> (rows: Int, cols: Int) {
        switch v {
        case .scalar, .lambda, .omitted:
            return (1, 1)
        case .ref:
            if let g = logicalGrid(v, e) { return (g.rows, g.cols) }
            return (1, 1)
        case .array(let rows), .areas(let rows, _):
            let base = (rows: rows.count, cols: rows.first?.count ?? 0)
            if let sd = structuralDims(of: e) {
                return (max(base.rows, sd.rows), max(base.cols, sd.cols))
            }
            return base
        }
    }

    /// Gộp các hình chữ nhật kề nhau thành một vùng (M7 lát 103): cùng cột +
    /// hàng kề/chồng, hoặc cùng hàng + cột kề/chồng. Dùng cho tham chiếu có
    /// cấu trúc nhiều mục/cột, vd. `[[#Headers],[#Data],[Gia]]` → một vùng.
    /// Vùng không kề được giữ nguyên để `unionValue` xếp chồng (SUM đúng,
    /// hình dạng chỉ gần đúng với Excel khi nhiều vùng rời — giới hạn đã biết).
    private func mergeRanges(_ ranges: [CellRange]) -> [CellRange] {
        var out = ranges
        var changed = true
        while changed {
            changed = false
            outer: for i in out.indices {
                for j in out.indices where j > i {
                    if let m = mergedPair(out[i], out[j]) {
                        out.remove(at: j)
                        out[i] = m
                        changed = true
                        break outer
                    }
                }
            }
        }
        return out
    }

    private func mergedPair(_ a: CellRange, _ b: CellRange) -> CellRange? {
        if a.start.column == b.start.column, a.end.column == b.end.column,
           a.start.row <= b.end.row + 1, b.start.row <= a.end.row + 1 {
            return CellRange(CellReference(column: a.start.column, row: min(a.start.row, b.start.row)),
                             CellReference(column: a.end.column, row: max(a.end.row, b.end.row)))
        }
        if a.start.row == b.start.row, a.end.row == b.end.row,
           a.start.column <= b.end.column + 1, b.start.column <= a.end.column + 1 {
            return CellRange(CellReference(column: min(a.start.column, b.start.column), row: a.start.row),
                             CellReference(column: max(a.end.column, b.end.column), row: a.end.row))
        }
        return nil
    }

    /// Tính toán tử hai ngôi theo từng phần tử khi ít nhất một vế là mảng/vùng nhiều ô.
    /// nil = cả hai vế đều đơn → dùng đường scalar như cũ. Lệch hình (trừ vế 1x1) → #VALUE!.
    /// M7 lát 108: tham chiếu 3D thường (.areas plain3D) KHÔNG được tính
    /// theo từng phần tử, kể cả trong đối số hàm (LO #VALUE! cho SUM(S1:S3!A1+1),
    /// probe-lat108 ca 1). M7 lat 413: hop nhat tran (`.areas`
    /// plain3D=false, khong chua phan 3D thuong — `isPlain3DBlocked`)
    /// tinh theo tung o luoi xep chong nhu `.array`, cung duong
    /// liftScalar (lat 374/377): o thuong lay o dau luoi qua scalar(),
    /// CSE anh xa theo tung o; truoc day moi `.areas` deu #VALUE! nen
    /// `(hop nhat)-25`, `(hop nhat)&""`, `(hop nhat)>25` hong ca o
    /// thuong lan CSE.
    private func elementwise(_ op: String, _ l: EvalValue, _ r: EvalValue,
                             _ lExpr: FormulaExpr, _ rExpr: FormulaExpr) -> EvalValue? {
        guard isMulti(l) || isMulti(r) else { return nil }
        if case .areas = l, isPlain3DBlocked(l, lExpr) { return .scalar(.error(FormulaErrors.value)) }
        if case .areas = r, isPlain3DBlocked(r, rExpr) { return .scalar(.error(FormulaErrors.value)) }
        guard let lg = materialize(l), let rg = materialize(r),
              let ln = lg.first?.count, let rn = rg.first?.count else {
            return .scalar(.error(FormulaErrors.value))
        }
        // M7 lát 395: phát sóng từng chiều như Excel — chiều nào bằng
        // nhau hoặc một phía bằng 1 thì phát (1x2 với 5x1 -> 5x2;
        // trước đây chỉ phát ô 1x1 nên BYCOL*BYROW ra #VALUE!, Excel
        // cho lưới 5x2). Hai chiều đều >1 mà khác nhau vẫn #VALUE!.
        let rows: Int, cols: Int
        if lg.count == rg.count { rows = lg.count }
        else if lg.count == 1 { rows = rg.count }
        else if rg.count == 1 { rows = lg.count }
        else { return .scalar(.error(FormulaErrors.value)) }
        if ln == rn { cols = ln }
        else if ln == 1 { cols = rn }
        else if rn == 1 { cols = ln }
        else { return .scalar(.error(FormulaErrors.value)) }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                let a = lg[min(i, lg.count - 1)][min(j, ln - 1)]
                let b = rg[min(i, rg.count - 1)][min(j, rn - 1)]
                line.append(binary(op, a, b))
            }
            out.append(line)
        }
        return .array(out)
    }

    /// IF với điều kiện là mảng/vùng nhiều ô: trả về mảng kết quả theo từng phần tử.
    /// nil = điều kiện đơn → dùng đường scalar như cũ. Nhánh 1x1 được phát cho mọi ô;
    /// nhánh mảng phải cùng hình với điều kiện, nếu không → #VALUE!.
    private func ifArray(_ args: [FormulaExpr]) -> EvalValue? {
        guard (2...3).contains(args.count) else { return nil }
        let cond = eval(args[0])
        // M7 lát 383: điều kiện là 3D thường không nâng — cùng cổng
        // liftScalar (lát 377): Excel chỉ nhận 3D ở họ tổng hợp, điều
        // kiện 3D thường -> #VALUE! qua đường vô hướng (trong CSE ánh
        // xạ theo ô qua scalar()). Trước đây materialize xếp chồng
        // nên IF(S1:S3!A1,...) nâng như lưới tràn. Ngoại lệ giao có
        // nguồn tràn 3D thu gọn (lát 326) giữ nguyên.
        if case .areas(_, true) = cond, !isSpillIntersectDerived(args[0]) { return nil }
        guard isMulti(cond), let cg = materialize(cond), let cols = cg.first?.count else { return nil }
        guard let tg = materialize(eval(args[1])),
              let eg = args.count == 3 ? materialize(eval(args[2])) : [[CellValue.bool(false)]],
              let tn = tg.first?.count, let en = eg.first?.count else {
            return .scalar(.error(FormulaErrors.value))
        }
        let rows = cg.count
        guard (tg.count == rows && tn == cols) || (tg.count == 1 && tn == 1),
              (eg.count == rows && en == cols) || (eg.count == 1 && en == 1) else {
            return .scalar(.error(FormulaErrors.value))
        }
        func pick(_ g: [[CellValue]], _ n: Int, _ i: Int, _ j: Int) -> CellValue {
            (g.count == 1 && n == 1) ? g[0][0] : g[i][j]
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                let c = cg[i][j]
                if case .error(let e) = c { line.append(.error(e)); continue }
                guard let b = bool(c) else { line.append(.error(FormulaErrors.value)); continue }
                line.append(b ? pick(tg, tn, i, j) : pick(eg, en, i, j))
            }
            out.append(line)
        }
        return .array(out)
    }

    /// IF với điều kiện vô hướng (M7 lát 117): trả nguyên nhánh được chọn —
    /// mảng/vùng tràn giữ nguyên để tràn như Excel 365, thay vì ép về một ô
    /// qua `scalar()` như đường scalar cũ (Excel 2016: IF(TRUE,A1:B2,0) chỉ
    /// lấy góc trên-trái, IF(TRUE,D1#,0) chỉ lấy phần tử đầu của lưới tràn).
    /// nil = sai số lượng đối số → đường scalar cũ trả #VALUE!.
    /// - Điều kiện lỗi lan nguyên vẹn; điều kiện không ép được bool → #VALUE!.
    /// - Nhánh vô hướng giữ nguyên; lambda trần/bị bỏ qua → #VALUE! (như cũ).
    /// - Nhánh vùng/hợp nhất trải thành mảng qua `materialize` để tràn đúng
    ///   (vùng quá lớn → #VALUE!); trong CSE, `scalar()` ở tầng trên vẫn lấy
    ///   đúng phần tử theo vị trí từng ô (như mọi hàm trả mảng khác).
    private func ifScalarCond(_ args: [FormulaExpr]) -> EvalValue? {
        guard (2...3).contains(args.count) else { return nil }
        let c = scalar(eval(args[0]))
        if case .error = c { return .scalar(c) }
        guard let b = bool(c) else { return .scalar(.error(FormulaErrors.value)) }
        guard let branch = b ? args[1] : (args.count == 3 ? args[2] : nil) else {
            return .scalar(.bool(false))
        }
        let v = eval(branch)
        switch v {
        case .scalar(let c): return .scalar(c)
        case .lambda, .omitted: return .scalar(.error(FormulaErrors.value))
        case .array: return v
        case .ref, .areas:
            // M7 lát 383: nhánh là 3D thường -> #VALUE! ngoài CSE
            // (Excel không nhận 3D làm giá trị nhánh; trước đây
            // materialize xếp chồng). Trong CSE giữ lưới xếp chồng
            // để phân phối theo ô như scalar() (lát 108); giao có
            // nguồn tràn 3D thu gọn (lát 326) giữ nguyên.
            if case .areas(_, true) = v, arrayOrigin == nil,
               !isSpillIntersectDerived(branch) {
                return .scalar(.error(FormulaErrors.value))
            }
            guard let grid = materialize(v) else {
                return .scalar(.error(FormulaErrors.value))
            }
            return .array(grid)
        }
    }

    /// Giá trị của nhánh được chọn (dùng chung cho IF/IFS/SWITCH): vô hướng
    /// giữ nguyên; mảng giữ nguyên để tràn như Excel 365 (như
    /// `ifScalarCond`, lát 117); vùng/hợp nhất trải thành mảng qua
    /// `materialize`; lambda trần/bị bỏ qua → #VALUE!.
    private func branchEvalValue(_ v: EvalValue, expr: FormulaExpr? = nil) -> EvalValue {
        switch v {
        case .scalar: return v
        case .lambda, .omitted: return .scalar(.error(FormulaErrors.value))
        case .array: return v
        case .ref, .areas:
            // M7 lát 383: nhánh 3D thường -> #VALUE! ngoài CSE như
            // ifScalarCond (trong CSE giữ lưới xếp chồng để phân phối
            // theo ô; giao tràn 3D thu gọn lát 326 giữ nguyên).
            if case .areas(_, true) = v, arrayOrigin == nil,
               !(expr.map { isSpillIntersectDerived($0) } ?? false) {
                return .scalar(.error(FormulaErrors.value))
            }
            guard let grid = materialize(v) else {
                return .scalar(.error(FormulaErrors.value))
            }
            return .array(grid)
        }
    }

    /// IFS với điều kiện vô hướng (M7 lát 159): trả nguyên nhánh được chọn
    /// — mảng/vùng tràn giữ nguyên để tràn như Excel 365, thay vì ép về
    /// một ô qua `scalar()` như đường `callScalar` cũ (vd. IFS trên
    /// OFFSET của tràn 3D chỉ còn góc trên-trái). Quét từng cặp (điều
    /// kiện, giá trị) theo thứ tự như `ifs` rồi trả nhánh ở cặp đầu tiên
    /// có điều kiện TRUE; chỉ cặp được chọn mới đánh giá giá trị nên lỗi
    /// ở cặp sau không lan (lười như Excel). nil = sai số lượng đối số,
    /// điều kiện là mảng/vùng nhiều ô, hoặc không có điều kiện nào TRUE —
    /// để đường scalar cũ trả #VALUE!/#N/A đúng hợp đồng.
    private func ifsBranchValue(_ args: [FormulaExpr]) -> EvalValue? {
        guard args.count >= 2, args.count % 2 == 0 else { return nil }
        var i = 0
        while i < args.count {
            let cond = eval(args[i])
            if isMulti(cond) { return nil }
            let c = scalar(cond)
            if case .error = c { return .scalar(c) }
            guard let b = bool(c) else { return .scalar(.error(FormulaErrors.value)) }
            if b { return branchEvalValue(eval(args[i + 1]), expr: args[i + 1]) }
            i += 2
        }
        return nil
    }

    /// SWITCH với biểu thức/khóa vô hướng (M7 lát 159): trả nguyên kết quả
    /// ở cặp đầu tiên khớp khóa (cùng giá trị + cùng loại qua `compare`/
    /// `sameKind`), hoặc đối số mặc định (số đối số lẻ) — mảng/vùng tràn
    /// giữ nguyên như `ifScalarCond`, thay vì ép về một ô qua `scalar()`
    /// như đường `callScalar` cũ. nil = <3 đối số, khóa/ứng viên là
    /// mảng/vùng nhiều ô, hoặc không cặp nào khớp và không có mặc định —
    /// để đường scalar cũ trả #VALUE!/#N/A đúng hợp đồng.
    private func switchBranchValue(_ args: [FormulaExpr]) -> EvalValue? {
        guard args.count >= 3 else { return nil }
        let keyRaw = eval(args[0])
        if isMulti(keyRaw) { return nil }
        let key = scalar(keyRaw)
        if case .error = key { return .scalar(key) }
        var i = 1
        while i + 1 < args.count {
            let candRaw = eval(args[i])
            if isMulti(candRaw) { return nil }
            let cand = scalar(candRaw)
            if case .error = cand { return .scalar(cand) }
            if FormulaEvaluator.compare(key, cand) == 0, FormulaEvaluator.sameKind(key, cand) {
                return branchEvalValue(eval(args[i + 1]), expr: args[i + 1])
            }
            i += 2
        }
        if i < args.count { return branchEvalValue(eval(args[i]), expr: args[i]) }
        return nil
    }

    /// IFS với ít nhất một điều kiện là mảng/vùng nhiều ô (M7 lát 160):
    /// nâng theo từng phần tử như `ifArray` — mỗi ô quét các cặp (điều
    /// kiện, giá trị) theo thứ tự, lấy nhánh ở cặp đầu tiên có điều kiện
    /// TRUE; không cặp nào TRUE → #N/A cho ô đó (như Excel). Điều kiện và
    /// nhánh giá trị phải cùng hình với nhau hoặc 1x1 (phát cho mọi ô),
    /// sai hình → #VALUE! cho cả lần gọi. nil = không có điều kiện nào là
    /// mảng → đường vô hướng như cũ.
    /// - Điều kiện lỗi ở một ô lan cho ô đó khi quét tới cặp đó; điều kiện
    ///   không ép được bool → #VALUE! cho ô đó; lỗi ở nhánh không được chọn
    ///   không lan (chỉ lấy ô của nhánh đã chọn, như `ifArray`).
    private func ifsArray(_ args: [FormulaExpr]) -> EvalValue? {
        guard args.count >= 2, args.count % 2 == 0 else { return nil }
        var condVals: [EvalValue] = []
        condVals.reserveCapacity(args.count / 2)
        for i in stride(from: 0, to: args.count, by: 2) {
            let c = eval(args[i])
            // M7 lát 383: điều kiện 3D thường không nâng (cùng cổng
            // ifArray) — để đường vô hướng trả #VALUE!/ánh xạ CSE.
            if case .areas(_, true) = c, !isSpillIntersectDerived(args[i]) { return nil }
            condVals.append(c)
        }
        guard condVals.contains(where: isMulti) else { return nil }
        var rows = 0, cols = 0
        var condGrids: [[[CellValue]]] = []
        for c in condVals {
            guard let g = materialize(c) else { return .scalar(.error(FormulaErrors.value)) }
            if isMulti(c) {
                if rows == 0 { rows = g.count; cols = g.first?.count ?? 0 }
                else if g.count != rows || (g.first?.count ?? 0) != cols {
                    return .scalar(.error(FormulaErrors.value))
                }
            }
            condGrids.append(g)
        }
        var valueGrids: [[[CellValue]]] = []
        for i in stride(from: 1, to: args.count, by: 2) {
            guard let g = materialize(eval(args[i])) else { return .scalar(.error(FormulaErrors.value)) }
            if (g.count != 1 || (g.first?.count ?? 0) != 1)
                && (g.count != rows || (g.first?.count ?? 0) != cols) {
                return .scalar(.error(FormulaErrors.value))
            }
            valueGrids.append(g)
        }
        func pick(_ g: [[CellValue]], _ i: Int, _ j: Int) -> CellValue {
            (g.count == 1 && (g.first?.count ?? 0) == 1) ? g[0][0] : g[i][j]
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                var cell: CellValue = .error(FormulaErrors.na)
                for p in condGrids.indices {
                    let c = pick(condGrids[p], i, j)
                    if case .error(let e) = c { cell = .error(e); break }
                    guard let b = bool(c) else { cell = .error(FormulaErrors.value); break }
                    if b { cell = pick(valueGrids[p], i, j); break }
                }
                line.append(cell)
            }
            out.append(line)
        }
        return .array(out)
    }

    /// SWITCH với khóa là mảng/vùng nhiều ô (M7 lát 160): nâng theo từng
    /// phần tử như `ifArray` — mỗi ô so khóa với từng ứng viên theo thứ tự
    /// (cùng giá trị + cùng loại qua `compare`/`sameKind`, như đường vô
    /// hướng), lấy nhánh ở cặp đầu tiên khớp; không khớp mà có mặc định thì
    /// lấy mặc định, không thì #N/A cho ô đó. Ứng viên/nhánh/mặc định phải
    /// cùng hình với khóa hoặc 1x1, sai hình → #VALUE! cho cả lần gọi.
    /// nil = khóa không phải mảng → đường vô hướng như cũ.
    /// - Khóa/ứng viên lỗi ở một ô lan cho ô đó khi quét tới; ứng viên ở
    ///   cặp sau không được xét khi ô đã khớp cặp trước (như đường vô hướng).
    private func switchArray(_ args: [FormulaExpr]) -> EvalValue? {
        guard args.count >= 3 else { return nil }
        let keyRaw = eval(args[0])
        // M7 lát 383: khóa 3D thường không nâng (cùng cổng ifArray).
        if case .areas(_, true) = keyRaw, !isSpillIntersectDerived(args[0]) { return nil }
        guard isMulti(keyRaw), let keyGrid = materialize(keyRaw) else { return nil }
        let rows = keyGrid.count, cols = keyGrid.first?.count ?? 0
        func shapeOK(_ g: [[CellValue]]) -> Bool {
            (g.count == 1 && (g.first?.count ?? 0) == 1)
                || (g.count == rows && (g.first?.count ?? 0) == cols)
        }
        var pairGrids: [(cand: [[CellValue]], val: [[CellValue]])] = []
        var i = 1
        while i + 1 < args.count {
            guard let cand = materialize(eval(args[i])), shapeOK(cand) else {
                return .scalar(.error(FormulaErrors.value))
            }
            guard let val = materialize(eval(args[i + 1])), shapeOK(val) else {
                return .scalar(.error(FormulaErrors.value))
            }
            pairGrids.append((cand, val))
            i += 2
        }
        var defaultGrid: [[CellValue]]? = nil
        if i < args.count {
            guard let d = materialize(eval(args[i])), shapeOK(d) else {
                return .scalar(.error(FormulaErrors.value))
            }
            defaultGrid = d
        }
        func pick(_ g: [[CellValue]], _ i: Int, _ j: Int) -> CellValue {
            (g.count == 1 && (g.first?.count ?? 0) == 1) ? g[0][0] : g[i][j]
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                let key = keyGrid[i][j]
                var cell: CellValue = .error(FormulaErrors.na)
                if case .error(let e) = key {
                    cell = .error(e)
                } else {
                    var done = false
                    for p in pairGrids {
                        let cand = pick(p.cand, i, j)
                        if case .error(let e) = cand { cell = .error(e); done = true; break }
                        if FormulaEvaluator.compare(key, cand) == 0, FormulaEvaluator.sameKind(key, cand) {
                            cell = pick(p.val, i, j); done = true; break
                        }
                    }
                    if !done, let d = defaultGrid { cell = pick(d, i, j) }
                }
                line.append(cell)
            }
            out.append(line)
        }
        return .array(out)
    }

    /// SWITCH với khóa vô hướng + ít nhất một ứng viên là mảng/vùng nhiều ô
    /// (M7 lát 162): nâng theo từng phần tử như `switchArray` — khóa vô
    /// hướng phát cho mọi ô, mỗi ô so khóa với từng ứng viên theo thứ tự
    /// (cùng giá trị + cùng loại qua `compare`/`sameKind`, như đường vô
    /// hướng), lấy nhánh ở cặp đầu tiên khớp; không khớp mà có mặc định thì
    /// lấy mặc định, không thì #N/A cho ô đó. Ứng viên/nhánh/mặc định phải
    /// cùng hình với nhau hoặc 1x1, sai hình → #VALUE! cho cả lần gọi.
    /// nil = <3 đối số, khóa là mảng (đường `switchArray`), hoặc không có
    /// ứng viên nào là mảng → đường vô hướng như cũ (kể cả nhánh/mặc định
    /// là mảng — `switchBranchValue` trả nguyên nhánh đó, lát 159).
    /// - Khóa lỗi lan nguyên vẹn cho cả lần gọi; ứng viên/nhánh lỗi ở một ô
    ///   chỉ lan cho ô đó khi quét tới (cặp sau không được xét khi ô đã khớp
    ///   cặp trước, như đường vô hướng).
    private func switchCandidateArray(_ args: [FormulaExpr]) -> EvalValue? {
        guard args.count >= 3 else { return nil }
        let keyRaw = eval(args[0])
        if isMulti(keyRaw) { return nil }
        let key = scalar(keyRaw)
        if case .error = key { return .scalar(key) }
        var pairGrids: [(cand: [[CellValue]], val: [[CellValue]])] = []
        var hasMultiCand = false
        var i = 1
        while i + 1 < args.count {
            let candRaw = eval(args[i])
            // M7 lát 383: ứng viên 3D thường không nâng (cùng cổng
            // switchArray) — để đường vô hướng trả #VALUE!/ánh xạ CSE.
            if case .areas(_, true) = candRaw, !isSpillIntersectDerived(args[i]) { return nil }
            if isMulti(candRaw) { hasMultiCand = true }
            guard let cand = materialize(candRaw) else {
                return .scalar(.error(FormulaErrors.value))
            }
            guard let val = materialize(eval(args[i + 1])) else {
                return .scalar(.error(FormulaErrors.value))
            }
            pairGrids.append((cand, val))
            i += 2
        }
        var defaultGrid: [[CellValue]]? = nil
        if i < args.count {
            guard let d = materialize(eval(args[i])) else {
                return .scalar(.error(FormulaErrors.value))
            }
            defaultGrid = d
        }
        guard hasMultiCand else { return nil }
        // Hình điều khiển: lưới đa ô đầu tiên trong các ứng viên/nhánh/mặc
        // định; mọi lưới khác phải 1x1 (phát) hoặc cùng hình, nếu không
        // → #VALUE! cho cả lần gọi (như `switchArray`).
        var rows = 0, cols = 0
        func shapeOK(_ g: [[CellValue]]) -> Bool {
            if g.count == 1 && (g.first?.count ?? 0) == 1 { return true }
            if rows == 0 { rows = g.count; cols = g.first?.count ?? 0; return true }
            return g.count == rows && (g.first?.count ?? 0) == cols
        }
        for p in pairGrids {
            guard shapeOK(p.cand), shapeOK(p.val) else {
                return .scalar(.error(FormulaErrors.value))
            }
        }
        if let d = defaultGrid, !shapeOK(d) {
            return .scalar(.error(FormulaErrors.value))
        }
        func pick(_ g: [[CellValue]], _ i: Int, _ j: Int) -> CellValue {
            (g.count == 1 && (g.first?.count ?? 0) == 1) ? g[0][0] : g[i][j]
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                var cell: CellValue = .error(FormulaErrors.na)
                var done = false
                for p in pairGrids {
                    let cand = pick(p.cand, i, j)
                    if case .error(let e) = cand { cell = .error(e); done = true; break }
                    if FormulaEvaluator.compare(key, cand) == 0, FormulaEvaluator.sameKind(key, cand) {
                        cell = pick(p.val, i, j); done = true; break
                    }
                }
                if !done, let d = defaultGrid { cell = pick(d, i, j) }
                line.append(cell)
            }
            out.append(line)
        }
        return .array(out)
    }

    /// CHOOSE với chỉ số là mảng/vùng nhiều ô (M7 lát 164): nâng theo từng
    /// phần tử như `switchArray` — mỗi ô lấy nhánh ở vị trí chỉ số của ô
    /// đó; nhánh phải cùng hình với chỉ số hoặc 1x1 (phát), sai hình →
    /// #VALUE! cho cả lần gọi. nil = <2 đối số hoặc chỉ số không phải mảng
    /// → đường vô hướng như cũ (kể cả nhánh là mảng — `callReference` trả
    /// nguyên nhánh đó, lát 162).
    /// - Chỉ số ép số như đường vô hướng (`number`, cắt phần lẻ về 0);
    ///   không ép được, <1 hoặc > số nhánh → #VALUE! cho ô đó; lỗi ở ô
    ///   chỉ số lan cho ô đó; lỗi ở nhánh chỉ lan khi ô đó chọn đúng
    ///   nhánh đó (nhánh không được chọn không tính, như đường vô hướng).
    /// - M7 lát 171: nhánh là vùng/mảng nhiều ô KHÁC hình với lưới chỉ số
    ///   thì lồng cả khối vào lưới tràn (như INDEX chỉ số 0, lát 170): mỗi
    ///   ô chỉ số cho một khối, các khối xếp kề nhau theo thứ tự chỉ số
    ///   (hàng -> hàng kết quả, cột -> cột kết quả); mọi nhánh nhiều ô phải
    ///   cùng một hình khối, nhánh 1x1 phát đầy khối; khối khác hình nhau
    ///   → #VALUE! cho cả lần gọi; tổng số ô vượt maxElementwiseCells →
    ///   #VALUE! cho cả lần gọi; lỗi ở ô chỉ số hoặc chỉ số không hợp lệ
    ///   lấp đầy khối đó bằng lỗi. Khối CÙNG hình với lưới chỉ số giữ chế
    ///   độ từng phần tử cũ (lát 164) — không lồng khối.
    private func chooseArray(_ args: [FormulaExpr]) -> EvalValue? {
        guard args.count >= 2 else { return nil }
        let indexRaw = eval(args[0])
        // M7 lát 383: chỉ số 3D thường không nâng (cùng cổng
        // ifArray) — trước đây materialize xếp chồng nên
        // CHOOSE(S1:S3!A1,...) lấy góc trên-trái của lưới xếp chồng.
        if case .areas(_, true) = indexRaw, !isSpillIntersectDerived(args[0]) { return nil }
        guard isMulti(indexRaw), let indexGrid = materialize(indexRaw) else { return nil }
        let rows = indexGrid.count, cols = indexGrid.first?.count ?? 0
        var branchGrids: [[[CellValue]]] = []
        branchGrids.reserveCapacity(args.count - 1)
        // Hình khối chung của các nhánh nhiều ô (0 = mọi nhánh đều 1x1).
        var blockRows = 0, blockCols = 0
        for a in args.dropFirst() {
            guard let g = materialize(eval(a)) else {
                return .scalar(.error(FormulaErrors.value))
            }
            let gr = g.count, gc = g.first?.count ?? 0
            guard gr > 0, gc > 0 else {
                return .scalar(.error(FormulaErrors.value))
            }
            if gr == 1, gc == 1 {
                // Nhánh vô hướng: phát, không định hình khối.
            } else if blockRows == 0 {
                blockRows = gr; blockCols = gc
            } else if gr != blockRows || gc != blockCols {
                return .scalar(.error(FormulaErrors.value))
            }
            branchGrids.append(g)
        }
        func pick(_ g: [[CellValue]], _ i: Int, _ j: Int) -> CellValue {
            (g.count == 1 && (g.first?.count ?? 0) == 1) ? g[0][0] : g[i][j]
        }
        // Mọi nhánh 1x1, hoặc khối cùng hình với lưới chỉ số → chế độ từng
        // phần tử như lát 164 (mỗi ô chỉ số lấy đúng ô đó của nhánh).
        if blockRows == 0 || (blockRows == rows && blockCols == cols) {
            var out: [[CellValue]] = []
            out.reserveCapacity(rows)
            for i in 0..<rows {
                var line: [CellValue] = []
                line.reserveCapacity(cols)
                for j in 0..<cols {
                    let idxCell = indexGrid[i][j]
                    var cell: CellValue
                    if case .error(let e) = idxCell {
                        cell = .error(e)
                    } else if let d = number(idxCell) {
                        let k = Int(d.rounded(.towardZero))
                        if k >= 1, k <= branchGrids.count {
                            cell = pick(branchGrids[k - 1], i, j)
                        } else {
                            cell = .error(FormulaErrors.value)
                        }
                    } else {
                        cell = .error(FormulaErrors.value)
                    }
                    line.append(cell)
                }
                out.append(line)
            }
            return .array(out)
        }
        // Khối khác hình với lưới chỉ số → lồng khối: mỗi ô chỉ số cho một
        // khối, xếp kề nhau theo thứ tự chỉ số.
        guard rows * cols * blockRows * blockCols <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.value))
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows * blockRows)
        for i in 0..<rows {
            // Phân giải nhánh cho hàng chỉ số i một lần, dùng chung cho mọi
            // hàng khối: (lưới nhánh | lỗi lấp đầy khối).
            var picks: [(grid: [[CellValue]]?, error: CellValue?)] = []
            picks.reserveCapacity(cols)
            for j in 0..<cols {
                let idxCell = indexGrid[i][j]
                if case .error(let e) = idxCell {
                    picks.append((nil, .error(e)))
                } else if let d = number(idxCell) {
                    let k = Int(d.rounded(.towardZero))
                    if k >= 1, k <= branchGrids.count {
                        picks.append((branchGrids[k - 1], nil))
                    } else {
                        picks.append((nil, .error(FormulaErrors.value)))
                    }
                } else {
                    picks.append((nil, .error(FormulaErrors.value)))
                }
            }
            for bi in 0..<blockRows {
                var line: [CellValue] = []
                line.reserveCapacity(cols * blockCols)
                for j in 0..<cols {
                    if let err = picks[j].error {
                        for _ in 0..<blockCols { line.append(err) }
                    } else if let g = picks[j].grid {
                        for bj in 0..<blockCols { line.append(pick(g, bi, bj)) }
                    }
                }
                out.append(line)
            }
        }
        return .array(out)
    }

    /// IFERROR/IFNA với giá trị đầu là mảng/vùng nhiều ô (M7 lát 165): nâng
    /// theo từng phần tử như `ifArray` — mỗi ô lỗi lấy ô tương ứng của đối
    /// số thay thế (IFERROR: mọi lỗi; IFNA: chỉ #N/A), ô không lỗi giữ
    /// nguyên; đối số thay thế phải cùng hình với giá trị đầu hoặc 1x1
    /// (phát cho mọi ô), sai hình → #VALUE! cho cả lần gọi. nil = sai số
    /// lượng đối số, giá trị đầu không phải mảng, hoặc giá trị đầu là tham
    /// chiếu 3D thường (`.areas` plain3D — như lát 108, để đường vô hướng
    /// cũ trả #VALUE!) → đường vô hướng như cũ. Hợp nhất trần (lát 374)
    /// nâng theo từng phần tử như tràn.
    /// - Giá trị đầu vô hướng + thay thế là mảng: lỗi (IFNA: chỉ #N/A) →
    ///   trả nguyên mảng thay thế (như `ifScalarCond` trả nguyên nhánh, lát
    ///   117); không lỗi → nil để đường vô hướng trả giá trị đầu.
    /// - Lỗi ở ô thay thế chỉ lan khi ô đó dùng thay thế (như `chooseArray`).
    private func ifErrorArray(onlyNA: Bool, _ args: [FormulaExpr]) -> EvalValue? {
        guard args.count == 2 else { return nil }
        let valueRaw = eval(args[0])
        // M7 lát 374: hợp nhất trần (`.areas` không phải 3D thường)
        // nâng theo từng phần tử như tràn `.array` (materialize trải
        // lưới xếp chồng); trước đây mọi `.areas` rơi về đường vô
        // hướng nên SUM(IFERROR(hợp nhất,0)) = 0 thay vì tổng phần
        // không lỗi. Tham chiếu 3D thường (`plain3D`, lát 108) giữ
        // đường vô hướng: scalar() → #VALUE! để IFERROR bắt, IFNA
        // không bắt (khóa FormulaDynamicArrayTests).
        if case .areas(_, true) = valueRaw { return nil }
        if isMulti(valueRaw) {
            guard let vg = materialize(valueRaw) else {
                return .scalar(.error(FormulaErrors.value))
            }
            guard let sg = materialize(eval(args[1])) else {
                return .scalar(.error(FormulaErrors.value))
            }
            let rows = vg.count, cols = vg.first?.count ?? 0
            guard (sg.count == 1 && (sg.first?.count ?? 0) == 1)
                || (sg.count == rows && (sg.first?.count ?? 0) == cols) else {
                return .scalar(.error(FormulaErrors.value))
            }
            func pick(_ g: [[CellValue]], _ i: Int, _ j: Int) -> CellValue {
                (g.count == 1 && (g.first?.count ?? 0) == 1) ? g[0][0] : g[i][j]
            }
            var out: [[CellValue]] = []
            out.reserveCapacity(rows)
            for i in 0..<rows {
                var line: [CellValue] = []
                line.reserveCapacity(cols)
                for j in 0..<cols {
                    let c = vg[i][j]
                    if case .error(let e) = c, !onlyNA || e == FormulaErrors.na {
                        line.append(pick(sg, i, j))
                    } else {
                        line.append(c)
                    }
                }
                out.append(line)
            }
            return .array(out)
        }
        let v = scalar(valueRaw)
        if case .error(let e) = v, !onlyNA || e == FormulaErrors.na {
            let sub = eval(args[1])
            // M7 lát 374: thay thế là hợp nhất trần cũng trải thành
            // mảng như tràn (isMulti/materialize đã nhận `.areas`);
            // thay thế là 3D thường giữ đường vô hướng như lát 108.
            if case .areas(_, true) = sub { return nil }
            if isMulti(sub) {
                guard let sg = materialize(sub) else {
                    return .scalar(.error(FormulaErrors.value))
                }
                return .array(sg)
            }
        }
        return nil
    }

    // MARK: Hàm mảng động (M7 lát 18, INBOX-MAC #17)

    /// Hàm trả về mảng: TRANSPOSE, SEQUENCE, SORT, FILTER, UNIQUE, SORTBY.
    /// nil = không phải hàm mảng → đường scalar như cũ.
    private func callArray(_ name: String, _ args: [FormulaExpr]) -> EvalValue? {
        switch name {
        case "TRANSPOSE": return transpose(args)
        case "SEQUENCE": return sequence(args)
        case "SORT": return sortArray(args)
        case "FILTER": return filterArray(args)
        case "UNIQUE": return uniqueArray(args)
        case "SORTBY": return sortByArray(args)
        case "TAKE": return takeArray(args)
        case "DROP": return dropArray(args)
        case "CHOOSEROWS": return chooseRowsArray(args)
        case "CHOOSECOLS": return chooseColsArray(args)
        case "TOCOL": return tocolRow(args, asColumn: true)
        case "TOROW": return tocolRow(args, asColumn: false)
        case "HSTACK": return stackArrays(args, horizontal: true)
        case "VSTACK": return stackArrays(args, horizontal: false)
        case "RANDARRAY": return randArray(args)
        case "WRAPROWS": return wrapVector(args, byRow: true)
        case "WRAPCOLS": return wrapVector(args, byRow: false)
        case "TEXTSPLIT": return textSplit(args)
        case "REGEXTEST": return regexTest(args)
        case "REGEXEXTRACT": return regexExtract(args)
        case "REGEXREPLACE": return regexReplace(args)
        case "MAP": return mapArray(args)
        case "BYROW": return byRowArray(args)
        case "BYCOL": return byColArray(args)
        case "SCAN": return scanArray(args)
        case "REDUCE": return reduceArray(args)
        case "MAKEARRAY": return makeArray(args)
        case "MMULT": return mmult(args)
        case "MUNIT": return munit(args)
        case "FREQUENCY": return frequency(args)
        case "MODE.MULT": return modeMult(args)
        case "TREND": return trendGrowth(args, growth: false)
        case "GROWTH": return trendGrowth(args, growth: true)
        case "LINEST": return linestLogest(args, log: false)
        case "LOGEST": return linestLogest(args, log: true)
        case "EXPAND": return expandArray(args)
        case "GROUPBY": return groupBy(args)
        case "PIVOTBY": return pivotBy(args)
        case "ARRAYTOTEXT": return arrayToText(args)
        case "VALUETOTEXT": return valueToText(args)
        case "MDETERM": return mdeterm(args)
        case "MINVERSE": return minverse(args)
        case "VALUE": return valueArray(args)
        // M7 lát 183: ROW/COLUMN — vùng nhiều ô tràn theo từng hàng/cột
        // (Excel 365); hằng mảng/kết quả hàm → #VALUE! (không phải tham
        // chiếu); tham chiếu tràn (D1#) lấy hàng/cột của vùng tràn.
        // ADDRESS — hàng/cột là mảng/vùng/tràn thì nâng theo từng phần tử
        // (phát broadcast như liftProb, lát 181); xem rowColumnArray /
        // liftAddress.
        case "ROW", "COLUMN":
            return rowColumnArray(name == "ROW", args)
        case "ADDRESS":
            return liftAddress(args)
        // M7 lát 184: CELL/INFO — loại_thông_tin là mảng/vùng/tràn thì
        // nâng theo từng phần tử; SHEET — tên sheet là mảng hằng thì nâng
        // theo từng phần tử, tham chiếu tràn lấy sheet của neo. SHEETS
        // KHÔNG nâng: đối số phải là tham chiếu, mảng hằng chữ không phải
        // tham chiếu → #VALUE! cả lần gọi (đường cũ).
        case "CELL":
            return liftCell(args)
        case "INFO":
            return liftInfo(args)
        case "SHEET":
            return liftSheetName(name, args)
        // M7 lát 92: hàm vô hướng văn bản — nâng lên mảng khi có đối số mảng.
        case "UPPER", "LOWER", "PROPER", "TRIM", "CLEAN", "LEN", "LENB",
             "T", "CHAR", "CODE", "UNICODE", "UNICHAR", "ENCODEURL",
             "JIS", "ASC", "BAHTTEXT",
             "THAIDIGIT", "THAINUMSOUND", "THAINUMSTRING", "THAISTRINGLENGTH",
             "PHONETIC",
             "LEFT", "RIGHT", "LEFTB", "RIGHTB", "REPT", "EXACT",
             "FIND", "SEARCH", "FINDB", "SEARCHB",
             "MID", "MIDB", "SUBSTITUTE", "REPLACE", "REPLACEB",
             "TEXT", "DOLLAR", "FIXED", "NUMBERVALUE",
             "TEXTBEFORE", "TEXTAFTER":
            return liftScalar(name, args)
        // M7 lát 93: hàm vô hướng toán học — nâng lên mảng theo cùng quy tắc
        // (ABS/ROUND ở callScalar; còn lại ở callSlice2). KHÔNG nâng: hàm
        // gộp trên nhiều đối số/vùng (GCD/LCM/MULTINOMIAL, SUMSQ/SUMX*,
        // IMSUM/IMPRODUCT — gộp qua flattenComplex, lát 188), hàm biến động 0 đối số (RAND),
        // PI (0 đối số), và nhóm
        // gộp thống kê (MEDIAN/STDEV/VAR/MODE/SKEW/KURT/SLOPE/CORREL/
        // Z.TEST/F.TEST/T.TEST/CHISQ.TEST…) — các hàm này lấy vùng làm một
        // khối, không tính theo từng phần tử. M7 lát 179: LARGE/SMALL/
        // PERCENTILE/QUARTILE nâng k/quart; lát 180: RANK/PERCENTRANK/
        // FORECAST nâng đối số giá trị; lát 181: PROB nâng lower/upper;
        // lát 187: SERIESSUM nâng x/n/m —
        // xem các case riêng bên dưới.
        case "ABS", "ROUND",
             "ROUNDUP", "ROUNDDOWN", "ROUNDBAHTDOWN", "ROUNDBAHTUP", "MROUND",
             "CEILING", "FLOOR", "CEILING.MATH", "FLOOR.MATH",
             "CEILING.PRECISE", "ISO.CEILING", "FLOOR.PRECISE",
             "TRUNC", "EVEN", "ODD", "SIGN", "QUOTIENT",
             "FACT", "FACTDOUBLE", "COMBIN", "COMBINA", "PERMUT", "PERMUTATIONA",
             "INT", "MOD", "POWER", "EXP", "LN", "LOG10", "LOG", "SQRT",
             "ACOS", "ASIN", "ATAN", "COS", "SIN", "TAN",
             "ACOSH", "ASINH", "ATANH", "COSH", "SINH", "TANH",
             "ACOT", "ACOTH", "COT", "COTH", "CSC", "CSCH", "SEC", "SECH",
             "DEGREES", "RADIANS", "SQRTPI", "ATAN2",
             "ROMAN", "ARABIC", "BASE", "DECIMAL",
             "BIN2DEC", "OCT2DEC", "HEX2DEC", "DEC2BIN", "DEC2OCT", "DEC2HEX",
             "BIN2HEX", "BIN2OCT", "HEX2BIN", "HEX2OCT", "OCT2BIN", "OCT2HEX",
             "BITAND", "BITOR", "BITXOR", "BITLSHIFT", "BITRSHIFT",
             "DELTA", "GESTEP", "ERF", "ERF.PRECISE", "ERFC", "ERFC.PRECISE",
             "COMPLEX", "IMREAL", "IMAGINARY", "IMABS", "IMARGUMENT",
             "IMCONJUGATE", "IMEXP", "IMLN", "IMLOG10", "IMLOG2", "IMSQRT",
             "IMPOWER", "IMSIN", "IMCOS", "IMTAN", "IMSINH", "IMCOSH", "IMTANH",
             "IMSEC", "IMCSC", "IMCOT", "IMSECH", "IMCSCH",
             // M7 lat 413: RANDBETWEEN nang theo tung o nhu ham vo
             // huong khac (Excel 365 tran theo mang; tren hop nhat
             // tran o thuong lay o dau luoi xep chong — ca tat dinh
             // RANDBETWEEN(hop nhat,hop nhat) = 10 khoa lat 413);
             // vung thuong nhieu o giu #VALUE! qua scalar() nhu lat 397.
             "RANDBETWEEN",
             "CONVERT":
            return liftScalar(name, args)
        // M7 lát 94: hàm vô hướng thống kê/phân phối — nâng lên mảng theo
        // cùng quy tắc (tất cả ở callSlice2). KHÔNG nâng: hàm gộp trên vùng
        // (MEDIAN/STDEV/VAR/MODE/AVEDEV/DEVSQ/GEOMEAN/HARMEAN/TRIMMEAN/
        // SKEW/KURT/SLOPE/INTERCEPT/RSQ/CORREL/COVARIANCE/Z.TEST/F.TEST/
        // T.TEST/CHISQ.TEST/FORECAST.ETS.SEASONALITY) —
        // lấy vùng làm một khối, không tính theo từng phần tử. M7 lát 179: LARGE/SMALL/PERCENTILE/
        // QUARTILE nâng k/quart; lát 180: RANK/PERCENTRANK/FORECAST nâng
        // đối số giá trị; lát 181: PROB nâng lower/upper; lát 190:
        // FORECAST.ETS.STAT nâng statistic_type — xem case riêng bên dưới.
        case "STANDARDIZE",
             "NORM.S.DIST", "NORM.DIST", "NORM.S.INV", "NORM.INV",
             "BINOM.DIST", "BINOM.DIST.RANGE", "BINOM.INV",
             "POISSON.DIST", "HYPGEOM.DIST", "NEGBINOM.DIST",
             "T.DIST", "T.DIST.2T", "T.DIST.RT", "T.INV", "T.INV.2T",
             "CHISQ.DIST", "CHISQ.DIST.RT", "CHISQ.INV", "CHISQ.INV.RT",
             "F.DIST", "F.DIST.RT", "F.INV", "F.INV.RT",
             "EXPON.DIST",
             "LOGNORM.DIST", "LOGNORM.INV", "GAMMA.DIST", "GAMMA.INV",
             "BETA.DIST", "BETA.INV", "WEIBULL.DIST",
             "NORMDIST", "NORMSDIST", "NORMINV", "NORMSINV",
             "LOGNORMDIST", "LOGINV", "EXPONDIST", "WEIBULL",
             "GAMMADIST", "GAMMAINV", "BETADIST", "BETAINV",
             "CHIDIST", "CHIINV", "FDIST", "FINV", "TDIST", "TINV",
             "BINOMDIST", "CRITBINOM", "POISSON",
             "NEGBINOMDIST", "HYPGEOMDIST",
             "GAMMALN", "GAMMALN.PRECISE",
             "CONFIDENCE", "CONFIDENCE.NORM", "CONFIDENCE.T",
             "PHI", "GAUSS", "FISHER", "FISHERINV", "GAMMA":
            return liftScalar(name, args)
        // M7 lát 247: ISREF/ISFORMULA tách khỏi nhóm liftScalar dưới —
        // cửa sổ tràn phải giữ provenance tham chiếu (xem liftIsRefFormula);
        // còn lại vẫn qua liftScalar như cũ.
        case "ISREF", "ISFORMULA":
            if let v = liftIsRefFormula(name, args) { return v }
            return liftScalar(name, args)
        // M7 lát 265: FORMULATEXT trên cửa sổ tràn — nâng theo từng ô như
        // Excel 365 (MS Support: range → giá trị ô góc trên-trái; Exceljet:
        // 365 tràn từng ô; ô không có công thức → #N/A). Không phải cửa sổ
        // thì nil để đường thường (formulaText) xử lý như cũ.
        case "FORMULATEXT":
            if let v = liftFormulaText(args) { return v }
            return nil
        // M7 lát 95: hàm vô hướng IS*/thông tin + ngày-giờ — nâng lên mảng theo
        // cùng quy tắc (tất cả ở callSlice2). KHÔNG nâng: TYPE (mảng → 64 như
        // Excel, báo loại của cả mảng chứ không tính từng phần tử); TODAY/NOW
        // (0 đối số, không có gì để nâng); ISOMITTED (kiểm tra tên tham số
        // LAMBDA, không tính giá trị); M7 lát 187: NETWORKDAYS/WORKDAY/
        // NETWORKDAYS.INTL/WORKDAY.INTL nâng start/end hoặc start/days
        // (holidays và weekend giữ nguyên là khối) — xem liftValueArgs;
        // ROWS/COLUMNS/AREAS/FORMULATEXT/COUNTBLANK (dựa trên tham chiếu,
        // không phải giá trị — ROW/COLUMN/ADDRESS nâng riêng ở lát 183,
        // xem rowColumnArray/liftAddress); XOR (gộp nhiều
        // đối số/vùng thành một logic).
        case "ISBLANK", "ISNUMBER", "ISTEXT", "ISLOGICAL", "ISERROR", "ISERR", "ISNA",
             "ISEVEN", "ISODD", "ISNONTEXT", "ISTHAIDIGIT",
             "N", "T", "ERROR.TYPE",
             "DATE", "YEAR", "MONTH", "DAY",
             "TIME", "HOUR", "MINUTE", "SECOND",
             "WEEKDAY", "WEEKNUM", "ISOWEEKNUM",
             "THAIYEAR", "THAIMONTHOFYEAR", "THAIDAYOFWEEK",
             "EDATE", "EOMONTH", "DATEDIF", "DAYS", "DAYS360", "YEARFRAC",
             "DATEVALUE", "TIMEVALUE":
            // M7 lát 310: họ IS* (+ N/T/ERROR.TYPE) trên vùng thường
            // trong CSE — nâng theo từng ô (xem liftIsFamilyPlainRange);
            // tên khác trong nhóm (DATE/...) trả nil ở đó nên không đổi.
            if let v = liftIsFamilyPlainRange(name, args) { return v }
            return liftScalar(name, args)
        // M7 lát 96: hàm vô hướng tài chính + logic NOT — nâng lên mảng theo
        // cùng quy tắc (tất cả ở callSlice2, NOT ở callScalar). KHÔNG nâng
        // phần KHỐI của hàm gộp trên vùng (NPV/IRR/MIRR/XNPV/XIRR/
        // FVSCHEDULE — values/dates/schedule lấy làm một khối); M7 lat 414:
        // đối số VÔ HƯỚNG của họ này (rate/guess/finance_rate/
        // reinvest_rate/principal) nâng theo từng phần tử qua
        // liftValueArgs (mẫu lát 187: NETWORKDAYS nâng start/end,
        // holidays giữ khối) — Excel 365 tràn theo đối số vô hướng,
        // ô thường lấy góc trên-trái lưới nâng (mô hình nâng hợp nhất
        // lát 413), CSE ánh xạ theo ô. Hàm gộp logic (AND/OR); hàm lười
        // rẽ nhánh (IF/IFS/SWITCH/IFERROR/IFNA — đối số đánh giá có điều
        // kiện, không nâng chung); TRUE/FALSE (0 đối số). M7 lát 100:
        // EUROCONVERT vào nhóm này.
        case "PMT", "FV", "PV", "RATE", "NPER", "IPMT", "PPMT",
             "CUMIPMT", "CUMPRINC", "EFFECT", "NOMINAL", "ISPMT",
             "PDURATION", "RRI", "DOLLARDE", "DOLLARFR", "EUROCONVERT",
             "DDB", "SYD", "VDB", "DISC", "INTRATE", "RECEIVED",
             "PRICEDISC", "YIELDDISC", "TBILLPRICE", "TBILLYIELD", "TBILLEQ",
             "ACCRINTM", "PRICEMAT", "YIELDMAT",
             "COUPPCD", "COUPNCD", "COUPNUM", "COUPDAYBS", "COUPDAYS", "COUPDAYSNC",
             "PRICE", "YIELD", "DURATION", "MDURATION", "ACCRINT",
             "AMORLINC", "AMORDEGRC",
             "SLN", "ODDFPRICE", "ODDFYIELD", "ODDLPRICE", "ODDLYIELD",
             "DB",
             "NOT":
            return liftScalar(name, args)
        // M7 lat 414: ho gop tai chinh NPV/IRR/MIRR/XNPV/XIRR/
        // FVSCHEDULE — chi nang doi so VO HUONG (rate cua NPV/XNPV,
        // guess cua IRR/XIRR, finance/reinvest cua MIRR, principal
        // cua FVSCHEDULE) qua liftValueArgs (mau lat 187); values/
        // dates/schedule giu nguyen la khoi. Truoc day doi so vo
        // huong la hop nhat/mang nhieu o roi ve scalar() -> #VALUE!
        // o moi ngu canh, trai mo hinh nang lat 413 (ham vo huong o
        // thuong lay goc tren-trai luoi nang, CSE anh xa theo o) va
        // Excel 365 tran theo doi so vo huong. Thieu guess (IRR 1
        // doi so, XIRR 2 doi so) -> liftValueArgs tra nil, duong vo
        // huong cu xu ly.
        case "NPV":
            return liftValueArgs(name, args, lift: [0])
        case "IRR":
            return liftValueArgs(name, args, lift: [1])
        case "MIRR":
            return liftValueArgs(name, args, lift: [1, 2])
        case "XNPV":
            return liftValueArgs(name, args, lift: [0])
        case "XIRR":
            return liftValueArgs(name, args, lift: [2])
        case "FVSCHEDULE":
            return liftValueArgs(name, args, lift: [0])
        // M7 lát 110: XLOOKUP trả cả hàng/cột khi return_array là 2D (Excel
        // 365) — xem xlookupArray. Khóa là mảng nhiều ô vẫn qua liftLookup
        // bên dưới (nâng khóa như lát 97); return vector giữ đường vô hướng.
        case "XLOOKUP":
            if let v = xlookupArray(args) { return v }
            if let v = liftLookup(name, args) { return v }
            return xlookupScalarFallbackArray(args)
        // M7 lát 175: SUMIF/COUNTIF/AVERAGEIF — tiêu chí là mảng/vùng nhiều
        // ô thì nâng theo từng phần tử (Excel 365 tràn); xem liftCriteria.
        // M7 lát 176: SUMIFS/COUNTIFS/MAXIFS/MINIFS/AVERAGEIFS (nhiều tiêu
        // chí) nâng tương tự; xem liftIfsCriteria.
        // M7 lát 177: họ D* — field là mảng/vùng/tràn nhiều ô thì nâng theo
        // từng phần tử (Excel 365 tràn); xem liftDbField. Tiêu chí giữ nguyên
        // là một bảng (hằng mảng/vùng/tràn đã chạy qua grid ở dbSelect).
        case "SUMIF", "COUNTIF", "AVERAGEIF":
            return liftCriteria(name, args)
        case "SUMIFS", "COUNTIFS", "MAXIFS", "MINIFS", "AVERAGEIFS":
            return liftIfsCriteria(name, args)
        case "DSUM", "DAVERAGE", "DCOUNT", "DCOUNTA", "DMAX", "DMIN",
             "DPRODUCT", "DVAR", "DVARP", "DSTDEV", "DSTDEVP", "DGET":
            return liftDbField(name, args)
        // M7 lát 179: thống kê thứ hạng — k/quart (đối số 2) là mảng/vùng/
        // tràn nhiều ô thì nâng theo từng phần tử (Excel 365 tràn); xem
        // liftOrderStatsK. Dữ liệu (đối số 1) giữ nguyên là một khối.
        case "LARGE", "SMALL",
             "PERCENTILE", "PERCENTILE.INC", "PERCENTILE.EXC",
             "QUARTILE", "QUARTILE.INC", "QUARTILE.EXC":
            return liftOrderStatsK(name, args)
        // M7 lát 180: RANK/RANK.EQ/RANK.AVG — number (đối số 1) là mảng/vùng/
        // tràn nhiều ô thì nâng theo từng phần tử (Excel 365 tràn); ref giữ
        // nguyên là một khối. PERCENTRANK[.INC/.EXC] — x (đối số 2) nâng theo
        // từng phần tử; dữ liệu (đối số 1) giữ nguyên là một khối (nâng dữ
        // liệu theo từng phần tử sẽ cho #N/A vì n = 1 — trái Excel).
        // FORECAST/FORECAST.LINEAR — x (đối số 1) nâng theo từng phần tử;
        // known_y/known_x giữ nguyên là khối. Xem liftRankValue.
        case "RANK", "RANK.EQ", "RANK.AVG",
             "PERCENTRANK", "PERCENTRANK.INC", "PERCENTRANK.EXC",
             "FORECAST", "FORECAST.LINEAR":
            return liftRankValue(name, args)
        // M7 lát 181: PROB — lower (đối số 3) và upper (đối số 4, tùy
        // chọn) là mảng/vùng/tràn nhiều ô thì nâng theo từng phần tử
        // (Excel 365 tràn); x_range/prob_range giữ nguyên là khối.
        // Xem liftProb.
        case "PROB":
            return liftProb(name, args)
        // M7 lát 186: TEXTJOIN — phân cách (đối số 1) và bỏ-qua-trống
        // (đối số 2) là mảng/vùng/tràn nhiều ô thì nâng theo từng phần tử
        // (Excel 365 tràn); xem liftTextJoin. Đối số văn bản (từ đối số 3)
        // giữ nguyên trải phẳng rồi nối như đường vô hướng.
        case "TEXTJOIN":
            return liftTextJoin(args)
        // M7 lát 187: SERIESSUM — x/n/m (đối số 1–3) là mảng/vùng/tràn
        // nhiều ô thì nâng theo từng phần tử (Excel 365 tràn); hệ số
        // (đối số 4) giữ nguyên là khối. NETWORKDAYS/WORKDAY (+INTL) —
        // start/end (NETWORKDAYS) hoặc start/days (WORKDAY) là mảng/vùng/
        // tràn nhiều ô thì nâng theo từng phần tử; holidays và weekend
        // giữ nguyên là khối. Xem liftValueArgs.
        case "SERIESSUM":
            return liftValueArgs(name, args, lift: [0, 1, 2])
        case "NETWORKDAYS", "WORKDAY", "NETWORKDAYS.INTL", "WORKDAY.INTL":
            return liftValueArgs(name, args, lift: [0, 1])
        // M7 lát 188: IMSUB/IMDIV — trừ/chia hai số phức, nâng theo từng
        // phần tử (Excel 365 tràn) qua liftValueArgs [0,1] (mẫu lát 187):
        // IMSUB({"13+4i","5+3i"},"5+3i") = {"8+i","0"}; IMSUB(F1:F2,"1+i")
        // tràn theo vùng; lỗi chỉ ở phần tử đó; lệch hình → #VALUE!;
        // 1×1 → đường cũ; trong CSE → đường cũ. IMSUM/IMPRODUCT KHÔNG
        // nâng theo từng phần tử: chúng gộp — trải phẳng mọi đối số qua
        // flattenComplex trong imSum/imProduct (xem
        // FormulaFunctionsSlice2.swift).
        case "IMSUB", "IMDIV":
            return liftValueArgs(name, args, lift: [0, 1])
        // M7 lát 189: FORECAST.ETS / FORECAST.ETS.CONFINT — target_date
        // (đối số 1) là hằng mảng/vùng/tràn nhiều ô thì nâng theo từng
        // phần tử (Excel 365 tràn) qua liftValueArgs [0] (mẫu lát 187):
        // values/timeline giữ nguyên là khối — ETS fit (tối ưu tất định)
        // tính lại cho mỗi mục tiêu; seasonality/confidence_level/
        // data_completion/aggregation giữ nguyên vô hướng. Lỗi chỉ ở phần
        // tử đó (target ≤ điểm cuối timeline → #NUM!; ô lỗi trong vùng
        // target → lỗi đó); 1×1 → đường cũ; trong CSE → đường cũ.
        // SEASONALITY không có target_date nên không nâng (STAT nâng
        // statistic_type ở lát 190 — xem case riêng bên dưới).
        case "FORECAST.ETS", "FORECAST.ETS.CONFINT":
            return liftValueArgs(name, args, lift: [0])
        // M7 lát 190: FORECAST.ETS.STAT — statistic_type (đối số 3)
        // là hằng mảng/vùng/tràn nhiều ô thì nâng theo từng phần tử
        // (Excel 365 tràn) qua liftValueArgs [2] (mẫu lát 187/189):
        // values/timeline giữ nguyên là khối — ETS fit (tối ưu tất định)
        // tính lại cho mỗi loại thống kê; seasonality/data_completion/
        // aggregation giữ nguyên vô hướng. Lỗi chỉ ở phần tử đó (loại
        // ngoài 1...8 / không nguyên / chữ → #VALUE!); 1×1 → đường cũ;
        // trong CSE → đường cũ. SEASONALITY không có statistic_type
        // nên không nâng.
        case "FORECAST.ETS.STAT":
            return liftValueArgs(name, args, lift: [2])
        // M7 lát 97: hàm tra cứu/tham chiếu — nâng khóa tra cứu lên mảng theo
        // cùng quy tắc (VLOOKUP/HLOOKUP/MATCH/XMATCH/XLOOKUP/LOOKUP nâng đối
        // số 1; CHOOSE nâng chỉ số; INDEX nâng hàng/cột; INDIRECT nâng chuỗi
        // tham chiếu; OFFSET nâng hàng/cột dịch; HYPERLINK nâng cả địa chỉ
        // lẫn tên hiển thị). M7 lát 167: VLOOKUP/HLOOKUP nâng thêm chỉ số
        // cột/hàng (đối số 3) theo từng phần tử. M7 lát 183: ROW/COLUMN/
        // ADDRESS nâng riêng (xem rowColumnArray/liftAddress). M7 lát 281:
        // chiều cao/rộng của OFFSET nâng riêng qua liftOffsetSize (móc ở
        // call() trước callArray, vì mỗi phần tử trả một khối xếp chồng
        // dọc chứ không phải một ô như liftLookup). KHÔNG nâng:
        // CELL/INFO (thông tin toàn cục); ROWS/COLUMNS/AREAS/FORMULATEXT/
        // COUNTBLANK (dựa trên tham chiếu, không phải giá trị);
        // if_not_found/match_mode/search_mode của XLOOKUP/
        // XMATCH (vô hướng, giữ nguyên); range_lookup của VLOOKUP/HLOOKUP
        // (vô hướng, giữ nguyên).
        case "VLOOKUP", "HLOOKUP", "MATCH", "XMATCH", "LOOKUP",
             "CHOOSE", "INDEX", "INDIRECT", "OFFSET", "HYPERLINK":
            return liftLookup(name, args)
        // M7 lát 98: rà soát nhóm chưa nâng còn lại — hàm vô hướng còn sót
        // sau các lát 92–97: BESSEL I/J/K/Y (toán học, sót ở lát 93),
        // CONCATENATE (văn bản, sót ở lát 92), FILTERXML (XML, sót ở
        // lát 92). Tất cả nâng lên mảng qua liftScalar như các nhóm trước.
        // KHÔNG nâng: phần còn lại của danh sách rà soát đều là hàm gộp
        // trên vùng (SUMIF/COUNTIF/AVERAGEIF/SUMPRODUCT/SUMSQ/GCD/LCM/
        // MEDIAN/STDEV/VAR/MODE/
        // CORREL/SLOPE/NPV/IRR/XIRR/… — LARGE/SMALL/PERCENTILE/
        // QUARTILE nâng k/quart ở lát 179; RANK/PERCENTRANK/FORECAST nâng
        // đối số giá trị ở lát 180; PROB nâng lower/upper ở lát 181;
        // FORECAST.ETS/CONFINT nâng target_date ở lát 189; dữ liệu giữ
        // nguyên là khối),
        // hàm cơ sở dữ liệu (D* — field nâng ở lát 177; database/tiêu chí
        // giữ nguyên là khối),
        // hàm lười rẽ nhánh (IF/IFS/SWITCH/IFERROR/IFNA), hàm gộp logic
        // (AND/OR/XOR), hàm dựa trên tham chiếu (ROW/COLUMN/ROWS/COLUMNS/
        // AREAS/ADDRESS/FORMULATEXT/COUNTBLANK/TYPE/SHEET/SHEETS), hàm
        // biến động/0 đối số (RAND/RANDBETWEEN/TODAY/NOW/PI/NA/TRUE/FALSE),
        // CONCAT/TEXTJOIN (trải phẳng vùng rồi nối, không tính từng phần
        // tử), IMSUM/IMPRODUCT (gộp nhiều đối số — trải phẳng qua
        // flattenComplex, lát 188; IMSUB/IMDIV nâng theo từng phần tử qua
        // liftValueArgs, lát 188 — xem case riêng bên dưới). M7 lát 187:
        // SERIESSUM nâng x/n/m (hệ số giữ nguyên là khối), NETWORKDAYS/
        // WORKDAY (+INTL) nâng start/end hoặc start/days (holidays và
        // weekend giữ nguyên là khối) — xem các case riêng bên dưới.
        case "BESSELI", "BESSELJ", "BESSELK", "BESSELY",
             "CONCATENATE", "FILTERXML":
            return liftScalar(name, args)
        default: return nil
        }
    }

    /// VALUE trên mảng (Excel 365, M7 lát 91): nâng theo từng phần tử —
    /// VALUE({"1","2"}) = {1,2}; phần tử không ép được → #VALUE! tại phần tử
    /// đó (SUM sau đó lan truyền lỗi). Vô hướng giữ nguyên hành vi cũ: số → số,
    /// rỗng → 0, logic → #VALUE!, chuỗi → parse (số, "12%", "1,234.5", ngày
    /// ISO, giờ); vùng lấy giao nhau ngầm như đường scalar cũ.
    private func valueArray(_ args: [FormulaExpr]) -> EvalValue {
        guard args.count == 1 else { return .scalar(.error(FormulaErrors.value)) }
        func cell(_ v: CellValue) -> CellValue {
            switch v {
            case .number(let d): return .number(d)
            case .empty: return .number(0)
            case .bool: return .error(FormulaErrors.value)
            case .string(let s):
                guard let d = Self.parseValue(s) else { return .error(FormulaErrors.value) }
                return .number(d)
            case .error(let e): return .error(e)
            }
        }
        let v = eval(args[0])
        // M7 lát 374: hợp nhất trần (`.areas`) nâng như `.array` — cùng
        // đường liftScalar của họ hàm vô hướng (Excel 365 tràn VALUE
        // trên lưới xếp chồng); trước đây `.areas` rơi về scalar →
        // #VALUE! ở mọi ngữ cảnh. Vùng thường (`.ref`) giữ nguyên
        // #VALUE! như đã khóa.
        if case .array(let rows) = v { return .array(rows.map { $0.map(cell) }) }
        // 3D thường (`plain3D`) không nâng: VALUE(S1:S3!A1) → #VALUE!
        // như Excel (tham chiếu 3D không hợp lệ ở VALUE).
        if case .areas(let rows, false) = v { return .array(rows.map { $0.map(cell) }) }
        return .scalar(cell(scalar(v)))
    }

    /// Nâng hàm vô hướng lên mảng (Excel 365; M7 lát 92 văn bản, lát 93 toán
    /// học, lát 94 thống kê/phân phối, lát 95 IS*/ngày-giờ, lát 96 tài chính/NOT,
    /// lát 98 BESSEL/CONCATENATE/FILTERXML còn sót): khi một đối số là hằng mảng / mảng
    /// phần tử — UPPER({"a","b"}) = {"A","B"}, SUM(ABS({-1,2})) = 3,
    /// SQRT({4,9}) = {2,3}. Vùng tham chiếu giữ nguyên đường scalar cũ (giao
    /// nhau ngầm, không nâng). Các mảng phải cùng kích thước (mảng 1×1 phát
    /// theo toàn bộ); khác kích thước → #VALUE! toàn bộ. Không có đối số
    /// mảng → nil để đường scalar cũ xử lý. Lỗi trong phần tử đi qua nguyên
    /// vẹn tại phần tử đó; đối số lambda/bị bỏ qua thì trả nil để đường cũ
    /// báo #VALUE! như trước.
    private func liftScalar(_ name: String, _ args: [FormulaExpr]) -> EvalValue? {
        // M7 lát 95: trong ô CSE, đường scalar cũ phải xử lý — scalar() ánh xạ
        // mảng theo từng ô (ô tràn → #N/A) rồi hàm mới tính; nâng trước sẽ làm
        // IS*/ERROR.TYPE mất ô tràn (ISNA(#N/A) phải TRUE, ERROR.TYPE(#N/A)
        // phải 7 — chứ không phải #N/A do ánh xạ mảng). Spill thường (mỏ neo
        // mảng động) không thuộc arrayMembership nên arrayOrigin nil, không
        // bị ảnh hưởng. Các hàm 92–94 cho kết quả trùng hai đường trong CSE
        // (lỗi lan truyền như nhau) nên guard này không đổi hành vi của chúng.
        if arrayOrigin != nil { return nil }
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            // M7 lát 380: phần tử trống đã tính -> `.emptyValue`, không
            // phải đối số bỏ trống cú pháp `.empty` — mặc định "bỏ trống"
            // (par ACCRINTM, factor DDB/VDB, month DB) chỉ áp cho đối số
            // bỏ trống thật trong công thức; phần tử đệm ép số thành 0.
            case .empty: return .emptyValue
            case .error(let e): return .error(e)
            }
        }
        // Đánh giá mỗi đối số đúng một lần: mảng → lưới phần tử; còn lại →
        // giá trị đơn (vùng → giao nhau ngầm như đường scalar cũ).
        var grids: [[[CellValue]]?] = []
        var scalars: [CellValue] = []
        var shape: (rows: Int, cols: Int)? = nil
        // M7 lat 414: luoi 0 hang (hop nhat toan vung rong) — ham
        // phan tu anh xa tren luoi rong cho luoi rong (SUM(YEAR(
        // luoi 0 hang)) = 0 nhu SUM tren chinh luoi do, lat 412;
        // o thuong scalar() cua luoi rong van #VALUE!, CSE van
        // #N/A). Rieng ham KIEM LOI (ISERROR/ISERR/ISNA/
        // ERROR.TYPE) nhan gia tri loi #VALUE! vo huong cua luoi
        // 0 hang (khoa lat 413: ISERROR = TRUE, ERROR.TYPE = 3)
        // nen giu duong vo huong cu cho nhom nay.
        let errorInspector = ["ISERROR", "ISERR", "ISNA", "ERROR.TYPE"].contains(name)
        var sawEmptyGrid = false
        for a in args {
            let v = eval(a)
            switch v {
            // M7 lát 377: tham chiếu 3D thường (`.areas` plain3D) không
            // nâng — như VALUE/IFERROR (lát 374) và giới hạn còn lại của
            // lát 108: Excel chỉ nhận 3D ở họ tổng hợp, hàm vô hướng
            // nhận 3D thường → #VALUE! qua đường vô hướng (scalar()).
            // Trước đây liftScalar nâng cả plain3D nên ABS(S1:S3!A1)
            // lấy góc trên-trái của lưới xếp chồng, trái lát 108/374.
            // Ngoại lệ giữ nguyên khóa lát 326: giao có nguồn tràn 3D
            // thu gọn `.multi` (vd. S1:S3!A1# S1:S3!A1:A2) vẫn nâng
            // như lưới xếp chồng của tràn — xem isSpillIntersectDerived.
            case .areas(_, true) where !isSpillIntersectDerived(a):
                return nil
            // M7 lát 395: hợp nhất chứa phần 3D thường cũng không nâng.
            case .areas where isPlain3DBlocked(v, a):
                return nil
            case .array(let rows), .areas(let rows, _):
                let r = rows.count, c = rows.first?.count ?? 0
                // M7 lat 413: luoi 0 hang (hop nhat toan vung rong,
                // vd. (T3[Gia],T3[Ten])) la gia tri loi #VALUE! vo
                // huong — ISERROR phai TRUE, ERROR.TYPE phai 3; tra
                // thang #VALUE! o day lam IS*/ERROR.TYPE mat loi goc.
                // M7 lat 414: ham phan tu (khong kiem loi) anh xa
                // tren luoi 0 hang cho luoi 0 hang (xem sawEmptyGrid
                // o cuoi vong lap) thay vi loi vo huong lan vao ham
                // tong hop bao ngoai (SUM(YEAR(luoi 0 hang)) = 0).
                guard r > 0, c > 0 else {
                    if !errorInspector { sawEmptyGrid = true }
                    grids.append(nil)
                    scalars.append(.error(FormulaErrors.value))
                    continue
                }
                if r == 1, c == 1 {
                    grids.append(nil)
                    scalars.append(rows[0][0])
                    continue
                }
                if let s = shape, s.rows != r || s.cols != c {
                    return .scalar(.error(FormulaErrors.value))
                }
                shape = (r, c)
                grids.append(rows)
                scalars.append(.empty) // không dùng khi grids[k] != nil
            case .lambda, .omitted:
                return nil
            case .ref where arrayForcedDepth > 0:
                // M7 lat 427: trong ngu canh ep mang (SUMPRODUCT/
                // INDEX), vung thuong nhieu o duoc materialize
                // (toan cot cat theo vung dung + 1 nhu lat 426) roi
                // nang theo tung o nhu mang — Excel ep mang doi so
                // cua SUMPRODUCT/INDEX ke ca qua loi goi ham vo
                // huong (SUMPRODUCT(--ISNUMBER(B:B)) = COUNT(B:B)).
                // Ngoai ngu canh ep mang giu giao ngam cu.
                guard let rows = materialize(v), !rows.isEmpty, !rows[0].isEmpty else {
                    return .scalar(.error(FormulaErrors.value))
                }
                let r = rows.count, c = rows[0].count
                if r == 1, c == 1 {
                    grids.append(nil)
                    scalars.append(rows[0][0])
                    continue
                }
                if let s = shape, s.rows != r || s.cols != c {
                    return .scalar(.error(FormulaErrors.value))
                }
                shape = (r, c)
                grids.append(rows)
                scalars.append(.empty)
            default:
                grids.append(nil)
                scalars.append(scalar(v))
            }
        }
        // M7 lat 414: co doi so luoi 0 hang (ham phan tu): ket qua
        // la luoi 0 hang khi khong doi so luoi nao khac dinh hinh;
        // doi so luoi that khac cung xuat hien thi lech hinh ->
        // #VALUE! nhu cac lech hinh khac.
        if sawEmptyGrid {
            return shape == nil ? .array([]) : .scalar(.error(FormulaErrors.value))
        }
        guard let shape else { return nil }
        var out: [[CellValue]] = []
        out.reserveCapacity(shape.rows)
        for i in 0..<shape.rows {
            var line: [CellValue] = []
            line.reserveCapacity(shape.cols)
            for j in 0..<shape.cols {
                var elementArgs: [FormulaExpr] = []
                elementArgs.reserveCapacity(args.count)
                for k in args.indices {
                    if let g = grids[k] {
                        elementArgs.append(literal(g[i][j]))
                    } else if args[k] == .empty {
                        // Đối số bỏ trống cú pháp giữ nguyên `.empty` để
                        // mặc định của hàm áp dụng (M7 lát 380).
                        elementArgs.append(.empty)
                    } else {
                        elementArgs.append(literal(scalars[k]))
                    }
                }
                line.append(callScalar(name, elementArgs))
            }
            out.append(line)
        }
        return .array(out)
    }

    /// M7 lát 377: đối số có phải giao nhau (khoảng trắng) với nguồn
    /// tràn 3D thu gọn `.multi` không — giao tràn 3D với vùng/3D
    /// thường (kể cả giao lồng nhau và nhánh IF/IFS/SWITCH/CHOOSE
    /// được chọn chứa giao như vậy). Giao hai vùng 3D thường, 3D
    /// viết thẳng, và 3D qua tên/LET không tính là có nguồn tràn.
    /// M7 lat 384: gia tri da danh gia co phai tham chieu 3D thuong bi
    /// chan khong (`.areas` plain3D, tru ngoai le giao tran lat 326) —
    /// cong dung chung cho cac duong materialize cua lat 384 (MAP/
    /// BYROW/BYCOL/SCAN/REDUCE/GROUPBY/PIVOTBY/TRIMRANGE/ETS/REGEX):
    /// Excel chi nhan 3D o ho tong hop, cac ham nay tren 3D thuong ->
    /// #VALUE! (hop nhat tran plain3D=false van xep chong nhu truoc).
    func isPlain3DBlocked(_ v: EvalValue, _ e: FormulaExpr) -> Bool {
        if isSpillIntersectDerived(e) { return false }
        if case .areas(_, true) = v { return true }
        // M7 lát 395: hợp nhất chứa phần 3D thường (vd (S1:S3!A1,S2!A1))
        // eval ra `.areas` plain3D=false nên lọt cổng trên — Excel chỉ
        // nhận 3D ở họ tổng hợp, phần 3D trong hợp nhất vẫn -> #VALUE!
        // ở các hàm này. Mô tả `.multi` nhiều sheet = 3D thường (3D một
        // sheet S1:S1! là tham chiếu thường, không chặn).
        if let d = referenceDescriptor(of: e), descriptorHasPlain3D(d) { return true }
        return false
    }

    private func descriptorHasPlain3D(_ d: ReferenceDescriptor) -> Bool {
        switch d {
        case .multi(let sheets, _): return sheets.count > 1
        case .union(let parts): return parts.contains(where: descriptorHasPlain3D)
        case .single, .spill3D: return false
        }
    }

    private func isSpillIntersectDerived(_ e: FormulaExpr, seen: Set<String> = []) -> Bool {
        switch e {
        case .spaceIntersect(let x, let y):
            return descriptorHasSpill3D(x) || descriptorHasSpill3D(y)
                || isSpillIntersectDerived(x, seen: seen) || isSpillIntersectDerived(y, seen: seen)
        case .call(let fname, _)
            where ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()):
            guard let b = selectedBranch(of: e) else { return false }
            return isSpillIntersectDerived(b, seen: seen)
        case .name(let n):
            // M7 lat 432: ten dinh nghia chua giao co nguon tran 3D
            // (GiaoVE lat 349) — nhin xuyen ten nhu mo ta tham chieu;
            // truoc day cong plain3D lat 432 chan nham XMATCH/
            // XLOOKUP tren ten giao tran 3D.
            let key = n.uppercased()
            guard !seen.contains(key), let ex = context.definedNameExpr(n) else { return false }
            return isSpillIntersectDerived(ex, seen: seen.union([key]))
        case .call(let fname, let fargs) where fname.uppercased() == "LET":
            // M7 lat 432: LET(x, <giao tran 3D>, x) — than la bien
            // thi theo bieu thuc rang buoc cua bien do.
            guard fargs.count >= 3, case .name(let v) = fargs[fargs.count - 1] else { return false }
            var i = 0
            while i + 1 < fargs.count - 1 {
                if case .name(let bn) = fargs[i], bn.uppercased() == v.uppercased() {
                    return isSpillIntersectDerived(fargs[i + 1], seen: seen)
                }
                i += 2
            }
            return false
        default:
            return false
        }
    }

    /// Mô tả tham chiếu của biểu thức có chứa cửa sổ tràn 3D không
    /// (`.spill3D`, hoặc hợp nhất chứa phần tràn 3D).
    private func descriptorHasSpill3D(_ e: FormulaExpr) -> Bool {
        guard let d = referenceDescriptor(of: e) else { return false }
        func has(_ d: ReferenceDescriptor) -> Bool {
            switch d {
            case .spill3D: return true
            case .union(let parts): return parts.contains(where: has)
            case .single, .multi: return false
            }
        }
        return has(d)
    }

    /// XLOOKUP trả cả hàng/cột khi return_array là 2D (Excel 365; M7 lát 110):
    /// lookup dọc (1 cột) + return n hàng → hàng khớp (1 × số cột của return);
    /// lookup ngang (1 hàng) + return n cột → cột khớp (số hàng của return × 1).
    /// return là vector (1 hàng/cột, cùng chiều dài lookup) → nil để đường vô
    /// hướng cũ (lát 97 + callSlice2) xử lý, giữ nguyên hành vi. Lệch kích thước
    /// → #VALUE!; không thấy → if_not_found (mặc định #N/A), y hệt đường cũ.
    /// Khóa là mảng/vùng nhiều ô → nil để liftLookup nâng khóa như cũ (lát 97).
    /// Ô rỗng trong hàng/cột trả về → 0 như đường vô hướng. LO 24.2 chưa có
    /// XLOOKUP (probe-lat110 toàn #NAME?, kể cả ca vector) nên đối chiếu theo
    /// tài liệu Microsoft; if_not_found là mảng nhiều ô thì lấy góc trên-trái
    /// như đường vô hướng (giới hạn đã biết, Excel 365 tràn cả mảng đó).
    private func xlookupArray(_ args: [FormulaExpr]) -> EvalValue? {
        guard (3...6).contains(args.count) else { return nil }
        let keyRaw = eval(args[0])
        // M7 lát 269: khóa là vectơ (nhiều ô, một hàng/cột) + return_array
        // 2D thì nâng theo từng khóa ở nhánh dưới; khóa 2 chiều → nil để
        // liftLookup xử lý như cũ (lát 166); khóa 1 ô đi đường vô hướng cũ.
        var keyVector: [CellValue]? = nil
        switch keyRaw {
        case .array(let rows), .areas(let rows, _):
            if rows.count == 1, rows[0].count == 1 { break }
            guard rows.count == 1 || rows[0].count == 1 else { return nil }
            keyVector = rows.flatMap { $0 }
        case .ref:
            guard let g = materialize(keyRaw), !g.isEmpty, !g[0].isEmpty else { return nil }
            if g.count == 1, g[0].count == 1 { break }
            guard g.count == 1 || g[0].count == 1 else { return nil }
            keyVector = g.flatMap { $0 }
        default: break
        }
        let key = scalar(keyRaw)
        if keyVector == nil, case .error(let e) = key { return .scalar(.error(e)) }
        // M7 lát 130: lỗi vô hướng của bảng tra / bảng đích (vd. tràn bị chặn
        // → #SPILL!) lan nguyên vẹn — trước đây tràn bị chặn rút thành lưới
        // lỗi 1×1 nên kiểm hình (3×1 ≠ 1×1) trả #VALUE!.
        let lRaw = eval(args[1])
        if case .scalar(let c) = lRaw, case .error(let e) = c { return .scalar(.error(e)) }
        let rRaw = eval(args[2])
        if case .scalar(let c) = rRaw, case .error(let e) = c { return .scalar(.error(e)) }
        guard let lg = materialize(lRaw), !lg.isEmpty, !lg[0].isEmpty,
              lg.allSatisfy({ $0.count == lg[0].count }),
              let rg = materialize(rRaw), !rg.isEmpty, !rg[0].isEmpty,
              rg.allSatisfy({ $0.count == rg[0].count }) else {
            return .scalar(.error(FormulaErrors.value))
        }
        let lRows = lg.count, lCols = lg[0].count
        guard lRows == 1 || lCols == 1 else { return .scalar(.error(FormulaErrors.value)) }
        let horizontal = lRows == 1 && lCols > 1
        let n = horizontal ? lCols : lRows
        let rRows = rg.count, rCols = rg[0].count
        // return là vector cùng chiều dài lookup → đường vô hướng cũ.
        if (rRows == 1 && rCols == n) || (rCols == 1 && rRows == n) { return nil }
        // return 2D: chiều khớp phải bằng độ dài lookup, chiều còn lại ≥ 2
        // (1×1 cũng là vector 1 ô — đã trả nil ở trên).
        if horizontal {
            guard rCols == n, rRows > 1 else { return .scalar(.error(FormulaErrors.value)) }
        } else {
            guard rRows == n, rCols > 1 else { return .scalar(.error(FormulaErrors.value)) }
        }
        // match_mode / search_mode như đường vô hướng (trống → 0 / 1);
        // lỗi trong đối số lan truyền nguyên vẹn.
        for i in [4, 5] where args.count > i {
            if case .error(let e) = scalar(eval(args[i])) { return .scalar(.error(e)) }
        }
        func numArg(_ i: Int, _ dflt: Double) -> Double? {
            guard args.count > i else { return dflt }
            return number(scalar(eval(args[i])))
        }
        guard let mm = numArg(4, 0), let sm = numArg(5, 1) else {
            return .scalar(.error(FormulaErrors.value))
        }
        let matchMode = Int(mm.rounded(.towardZero))
        let searchMode = Int(sm.rounded(.towardZero))
        // M7 lát 348: match_mode/search_mode ngoài miền → #VALUE! như
        // XMATCH (Excel: match_mode chỉ -1/0/1/2, search_mode chỉ
        // -2/-1/1/2; wildcard + tìm nhị phân → #VALUE!). Trước đây
        // XLOOKUP bỏ qua kiểm này nên match_mode 3/search_mode 5 vẫn
        // tra cứu như khớp đúng/từ đầu.
        guard [-1, 0, 1, 2].contains(matchMode), [-2, -1, 1, 2].contains(searchMode),
              !(matchMode == 2 && (searchMode == 2 || searchMode == -2)) else {
            return .scalar(.error(FormulaErrors.value))
        }
        var lvec = lg.flatMap { $0 }
        var order = Array(0..<n)
        if searchMode < 0 { lvec.reverse(); order.reverse() }
        func cell(_ v: CellValue) -> CellValue { v == .empty ? .number(0) : v }
        // M7 lát 269: khóa là vectơ + return_array 2D — một hàng (tra dọc)
        // hoặc một cột (tra ngang) kết quả cho mỗi khóa, xếp chồng như
        // Excel 365. Trước đây nhánh này rơi về liftLookup → callScalar
        // từng phần tử, mà xlookup vô hướng từ chối return 2D nên toàn
        // #VALUE! (khóa mảng + return vùng thường cũng vậy — DIAG6).
        // Thay thế khi trượt theo đúng quy tắc lát 166: 1×1 phát cho mọi
        // khóa, cùng hình với khóa thì lấy theo từng khóa, sai hình →
        // #VALUE! cho cả lần gọi; khóa là lỗi → lỗi đó lan cả hàng/cột.
        if let keys = keyVector {
            var fbGrid: [[CellValue]]? = nil
            // M7 lát 348: if_not_found BỎ TRỐNG (đối số `.empty`) thì
            // không phải thay thế — trượt phải #N/A như khi không có đối
            // số này; trước đây eval ra .empty rồi missFill trả 0.
            if args.count >= 4, args[3] != .empty {
                let fbRaw = eval(args[3])
                if case .scalar(let c) = fbRaw, case .error(let e) = c { return .scalar(.error(e)) }
                guard let g = materialize(fbRaw), !g.isEmpty, !g[0].isEmpty else {
                    return .scalar(.error(FormulaErrors.value))
                }
                fbGrid = g
            }
            func missFill(_ idx: Int) -> EvalValue? {
                guard let fb = fbGrid else { return nil }
                if fb.count == 1, fb[0].count == 1 { return .scalar(fb[0][0] == .empty ? .number(0) : fb[0][0]) }
                if fb.count == keys.count, fb[0].count == 1 { return .scalar(fb[idx][0] == .empty ? .number(0) : fb[idx][0]) }
                if fb.count == 1, fb[0].count == keys.count { return .scalar(fb[0][idx] == .empty ? .number(0) : fb[0][idx]) }
                return .scalar(.error(FormulaErrors.value))
            }
            func hitIndex(_ k: CellValue) -> Int? {
                switch matchMode {
                case -1: return approxIndex(k, in: lvec, larger: false)
                case 1: return approxIndex(k, in: lvec, larger: true)
                default: return lookupIndex(k, in: lvec, mode: 0)
                }
            }
            var out: [[CellValue]] = []
            if horizontal {
                var cols: [[CellValue]] = []
                for (idx, k) in keys.enumerated() {
                    if case .error(let e) = k { cols.append(Array(repeating: .error(e), count: rRows)); continue }
                    guard let hit = hitIndex(k) else {
                        if let fill = missFill(idx) {
                            if case .scalar(let c) = fill, case .error(let e) = c { return .scalar(.error(e)) }
                            if case .scalar(let c) = fill { cols.append(Array(repeating: c, count: rRows)); continue }
                            return .scalar(.error(FormulaErrors.value))
                        }
                        cols.append(Array(repeating: .error(FormulaErrors.na), count: rRows))
                        continue
                    }
                    cols.append(rg.map { cell($0[order[hit]]) })
                }
                for r in 0..<rRows { out.append(cols.map { $0[r] }) }
            } else {
                for (idx, k) in keys.enumerated() {
                    if case .error(let e) = k { out.append(Array(repeating: .error(e), count: rCols)); continue }
                    guard let hit = hitIndex(k) else {
                        if let fill = missFill(idx) {
                            if case .scalar(let c) = fill, case .error(let e) = c { return .scalar(.error(e)) }
                            if case .scalar(let c) = fill { out.append(Array(repeating: c, count: rCols)); continue }
                            return .scalar(.error(FormulaErrors.value))
                        }
                        out.append(Array(repeating: .error(FormulaErrors.na), count: rCols))
                        continue
                    }
                    out.append(rg[order[hit]].map(cell))
                }
            }
            return .array(out)
        }
        let hit: Int?
        switch matchMode {
        case -1: hit = approxIndex(key, in: lvec, larger: false)
        case 1: hit = approxIndex(key, in: lvec, larger: true)
        default: hit = lookupIndex(key, in: lvec, mode: 0)
        }
        guard let hit = hit else {
            // M7 lát 348: if_not_found BỎ TRỐNG (đối số `.empty`) thì
            // không phải thay thế — trượt phải #N/A; chỉ ô/biểu thức rỗng
            // thật (vd. tham chiếu tới ô trống) mới trả 0 như trước.
            if args.count >= 4, args[3] != .empty {
                let v = scalar(eval(args[3]))
                if case .error(let e) = v { return .scalar(.error(e)) }
                return .scalar(v == .empty ? .number(0) : v)
            }
            return .scalar(.error(FormulaErrors.na))
        }
        let orig = order[hit]
        if horizontal {
            return .array(rg.map { [cell($0[orig])] })
        }
        return .array([rg[orig].map(cell)])
    }

    /// Nâng hàm tra cứu/tham chiếu lên mảng (Excel 365; M7 lát 97): chỉ nâng
    /// (các) đối số khóa — VLOOKUP/HLOOKUP/MATCH/XMATCH/XLOOKUP/LOOKUP: đối
    /// số 1; CHOOSE: chỉ số; INDEX: hàng/cột; INDIRECT: chuỗi tham chiếu;
    /// OFFSET: hàng/cột dịch; HYPERLINK: địa chỉ + tên hiển thị. M7 lát 167:
    /// VLOOKUP/HLOOKUP nâng thêm chỉ số cột/hàng (đối số 3) — khóa vô hướng +
    /// chỉ số mảng thì lưới kết quả theo hình chỉ số; khóa mảng + chỉ số mảng
    /// cùng hình thì ghép từng phần tử; khác hình → #VALUE! cho cả lần gọi
    /// (chưa hỗ trợ tràn 2D từ hai lưới 1D). M7 lát 168: INDEX là ngoại lệ
    /// của quy tắc cùng hình — hàng + cột đều mảng thì tràn 2D lồng nhau
    /// (outer product), kể cả khi hai lưới cùng hình. M7 lát 169: chỉ số
    /// 2 chiều cũng trải phẳng theo thứ tự hàng rồi tràn như chỉ số 1 chiều
    /// (hàng -> hàng kết quả, cột -> cột kết quả). Các đối số còn lại giữ nguyên
    /// bảng tra/vùng đích vẫn là tham chiếu, không bị rút về giao nhau ngầm
    /// như khi qua liftScalar. Mỗi phần tử gọi lại đúng đường vô hướng cũ:
    /// callScalar (nhóm callSlice2) hoặc callReference (nhóm trả tham chiếu).
    /// Vùng làm khóa cũng nâng (tràn theo từng ô, như Excel 365); mảng 1×1
    /// phát theo toàn bộ; khóa khác kích thước → #VALUE! toàn bộ; sai số
    /// lượng đối số → nil để đường cũ báo #VALUE! vô hướng; trong ô CSE →
    /// nil (đường cũ ánh xạ từng ô). Lỗi trong khóa đi qua nguyên vẹn tại
    /// phần tử đó. M7 lát 170: INDEX với chỉ số 0 (hoặc bỏ trống) lồng được
    /// vào lưới — mỗi phần tử là một khối (cả hàng/cột/bảng) xếp kề nhau
    /// theo thứ tự chỉ số; vượt maxElementwiseCells → #VALUE! cho cả lần
    /// gọi. M7 lát 171: CHOOSE với nhánh là vùng/mảng nhiều ô cũng lồng
    /// được cả khối vào lưới tràn (mỗi ô chỉ số cho một khối, xếp kề nhau
    /// theo thứ tự chỉ số). Giới hạn còn lại: chỉ mục tràn chỉ xây ở cuối
    /// `recalculate()` (từ lát 127); ô tràn tổng hợp chưa kế thừa định dạng
    /// của neo (`style: 0`, từ lát 128).
    /// TAKE/DROP/CHOOSEROWS/CHOOSECOLS — số lượng/chỉ số là mảng/vùng/tràn
    /// nhiều ô thì nâng theo từng phần tử (Excel 365; M7 lát 279):
    /// mỗi phần tử gọi lại hàm gốc với số vô hướng đó, các khối kết quả
    /// XẾP CHỒNG DỌC (như VSTACK: khối hẹp hơn đệm #N/A bên phải);
    /// hai cửa sổ ghép theo từng phần tử (không tích ngoài, khác INDEX
    /// lát 169/278); lệch hình → #VALUE!; phần tử lỗi/0/vượt giới hạn →
    /// lỗi đó cho CẢ lần gọi (khối không mang lỗi từng ô). Đối số mảng
    /// nguồn (0) KHÔNG nâng — giữ nguyên là khối. Trong ô CSE → nil
    /// (đường cũ ánh xạ từng ô theo vị trí qua scalar(), như các hàm
    /// nâng khác). 1×1 → nil để đường vô hướng cũ xử lý. Cách gộp khối
    /// + lỗi lan cả lần gọi là HỢP ĐỒNG ENGINE (tài liệu công khai chỉ
    /// chốt quy tắc nâng từng phần tử, không chốt cách gộp khối của
    /// TAKE/DROP — ghi UNVERIFIED cho Windows xác nhận qua #11).
    /// M7 lát 280: mở rộng sang bốn hàm tạo hình còn lại —
    /// SEQUENCE (hàng/cột), WRAPROWS/WRAPCOLS (số gói), EXPAND
    /// (hàng/cột). Quy tắc vô hướng theo hành vi đã khóa: SEQUENCE
    /// hàng/cột < 1 → #VALUE!, WRAPROWS/WRAPCOLS số gói < 1 →
    /// #VALUE!, EXPAND hàng/cột < nguồn → #VALUE!. M7 lát 415: nâng
    /// thêm bắt đầu/bước (SEQUENCE) và đệm (WRAPROWS/WRAPCOLS/EXPAND)
    /// như mọi đối số vô hướng khác (Excel 365 nâng đối số vô hướng
    /// theo từng phần tử; CSE đã nâng qua đường chéo từ trước, lát
    /// 280 bỏ sót đường ngữ cảnh mảng nên SUM(SEQUENCE(2,2,hợp
    /// nhất,hợp nhất)) ra #VALUE! trong khi CSE ra số đúng).
    private func liftShapingCount(_ name: String, _ args: [FormulaExpr]) -> EvalValue? {
        if arrayOrigin != nil { return nil }
        let countIndices: [Int]
        let arity: ClosedRange<Int>
        switch name {
        case "TAKE": countIndices = [1, 2]; arity = 2...3
        case "DROP": countIndices = [1, 2]; arity = 2...3
        case "CHOOSEROWS": countIndices = Array(1..<args.count); arity = 2...Int.max
        case "CHOOSECOLS": countIndices = Array(1..<args.count); arity = 2...Int.max
        case "SEQUENCE": countIndices = [0, 1, 2, 3]; arity = 1...4
        case "WRAPROWS": countIndices = [1, 2]; arity = 2...3
        case "WRAPCOLS": countIndices = [1, 2]; arity = 2...3
        case "EXPAND": countIndices = [1, 2, 3]; arity = 2...4
        default: return nil
        }
        guard arity.contains(args.count) else { return nil }
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            // M7 lat 431: phan tu trong cua luoi nang la gia tri 0
            // (o trong trong ngu canh so), KHONG phai doi so bo
            // trong — truoc day .empty lam TAKE(A:A,B:B) o phan tu
            // trong ra #VALUE! (thieu truc) thay vi #CALC! (so luong
            // 0) va SEQUENCE(A:A) ra #VALUE! thay vi #CALC!.
            case .empty: return .number(0)
            case .error(let e): return .error(e)
            }
        }
        // Đánh giá từng đối số số lượng đúng một lần: hằng mảng / vùng
        // nhiều ô → lưới phần tử; mảng/vùng 1 ô → giá trị đơn; đối số bỏ
        // trống (.empty/.omitted) giữ nguyên biểu thức gốc.
        // M7 lat 431: luoi tham chieu giu kich thuoc LOGIC (toan cot
        // 1048576 phan tu, phan tu ngoai luoi cat la trong -> 0) de
        // nang dung nhu Excel ca ngoai ngu canh ep mang.
        var grids: [Int: LogicalGrid] = [:]
        var scalars: [Int: CellValue] = [:]
        // M7 lát 415: phát sóng (broadcast) như liftValueArgs — mỗi
        // chiều của lưới đối số phải là 1 hoặc bằng chiều lớn nhất;
        // lưới 1 hàng/1 cột lặp lại theo chiều còn lại. Trước đây
        // đòi mọi lưới cùng hình dạng nên EXPAND(Win,{4;3},{3;2},
        // {4,5}) ra #VALUE! thay vì phát sóng 2×2 như Excel.
        var shapeRows = 1, shapeCols = 1
        var anyGrid = false
        for k in countIndices where k < args.count {
            if args[k] == .empty { continue }
            let v = eval(args[k])
            switch v {
            case .lambda:
                return nil
            case .omitted:
                continue
            case .array, .areas, .ref:
                guard let g = logicalGrid(v, args[k]), g.rows > 0, g.cols > 0 else {
                    return .scalar(.error(FormulaErrors.value))
                }
                let r = g.rows, c = g.cols
                if r == 1, c == 1 { scalars[k] = g.cell(0, 0); continue }
                if (r != 1 && r != shapeRows && shapeRows != 1)
                    || (c != 1 && c != shapeCols && shapeCols != 1) {
                    return .scalar(.error(FormulaErrors.value))
                }
                shapeRows = max(shapeRows, r); shapeCols = max(shapeCols, c)
                grids[k] = g
                anyGrid = true
            default:
                scalars[k] = scalar(v)
            }
        }
        guard anyGrid else { return nil }
        let shape = (rows: shapeRows, cols: shapeCols)
        // Lỗi vô hướng ở một đối số số lượng (vd. neo không tràn →
        // #VALUE!, tràn bị chặn → #SPILL!) lan nguyên vẹn cho cả lần gọi.
        for k in countIndices where k < args.count {
            if let s = scalars[k], case .error(let e) = s {
                return .scalar(.error(e))
            }
        }
        // M7 lat 431: quet loi phan tu RE truoc vong chinh — loi cua
        // mot phan tu (so goi 0 -> #VALUE!, so luong 0 -> #CALC!, o
        // loi lan nguyen) thang tran tong 4M o nhu Excel: nang toan
        // cot WRAPROWS(W:W,X:X,0) phai ra #VALUE! o phan tu trong
        // (so goi 0) chu khong phai #CALC! vi tran, trong khi
        // SEQUENCE(2,2,W:W,X:X) (4 o x 1048576 phan tu) va
        // EXPAND(...,W:W dem) (7 o x 1048576) vuot tran 4M -> #CALC!
        // Quet chi doc o luoi + kiem vo huong guong dung tung ham
        // (khong dung khoi), thu tu loi: loi nguon hang so truoc
        // (nhu lan goi phan tu dau), roi loi phan tu theo thu tu
        // (i,j) va thu tu doi so trong tung ham.
        var srcDims: (rows: Int, cols: Int)? = nil
        if name != "SEQUENCE" {
            let v0 = eval(args[0])
            if case .scalar(let c) = v0, case .error(let e) = c { return .scalar(.error(e)) }
            if isEmptyStructuredArrayInput(v0, args[0]) { return .scalar(.error(FormulaErrors.calc)) }
            if let uerr = dynamicUnionPartError(args[0]) { return .scalar(.error(uerr)) }
            guard let lg0 = logicalGrid(v0, args[0]), lg0.rows > 0, lg0.cols > 0 else {
                return .scalar(.error(FormulaErrors.value))
            }
            if (name == "WRAPROWS" || name == "WRAPCOLS"), lg0.rows > 1, lg0.cols > 1 {
                return .scalar(.error(FormulaErrors.value))
            }
            if (name == "WRAPROWS" || name == "WRAPCOLS"), lg0.rows * lg0.cols > 4_000_000 {
                return .scalar(.error(FormulaErrors.calc))
            }
            srcDims = (lg0.rows, lg0.cols)
        }
        var constVals: [Int: CellValue] = [:]
        for k in countIndices where k < args.count && grids[k] == nil {
            constVals[k] = scalars[k] ?? scalar(eval(args[k]))
        }
        func cv(_ k: Int, _ i: Int, _ j: Int) -> CellValue {
            if let g = grids[k] {
                let c = g.cell(g.rows == 1 ? 0 : i, g.cols == 1 ? 0 : j)
                return c == .empty ? .number(0) : c
            }
            if let s = scalars[k] { return s == .empty ? .number(0) : s }
            return constVals[k] ?? .empty
        }
        func elementError(_ i: Int, _ j: Int) -> String? {
            switch name {
            case "SEQUENCE":
                var nums: [Double] = [1, 1, 1, 1]
                for k in 0..<args.count {
                    let v = cv(k, i, j)
                    if case .error(let e) = v { return e }
                    guard let n = number(v), n.isFinite else { return FormulaErrors.value }
                    nums[k] = n
                }
                let r0 = nums[0].rounded(.towardZero), c0 = nums[1].rounded(.towardZero)
                if r0 == 0 || c0 == 0 { return FormulaErrors.calc }
                guard r0 >= 1, c0 >= 1 else { return FormulaErrors.value }
                guard r0 <= Double(CellReference.maxRow), c0 <= Double(CellReference.maxColumn),
                      r0 * c0 <= Double(CellReference.maxRow) else { return FormulaErrors.calc }
                let last = nums[2] + (r0 * c0 - 1) * nums[3]
                return last.isFinite ? nil : FormulaErrors.calc
            case "EXPAND":
                let rv = cv(1, i, j)
                if case .error(let e) = rv { return e }
                guard let rows = intFromScalar(rv), rows >= 1 else { return FormulaErrors.value }
                var cols = srcDims?.cols ?? 1
                if args.count >= 3, args[2] != .empty {
                    let c = cv(2, i, j)
                    if case .error(let e) = c { return e }
                    guard let cc = intFromScalar(c), cc >= 1 else { return FormulaErrors.value }
                    cols = cc
                }
                if args.count == 4, args[3] != .empty {
                    let p = cv(3, i, j)
                    if case .error(let e) = p { return e }
                }
                if let sd = srcDims {
                    guard rows >= sd.rows, cols >= sd.cols else { return FormulaErrors.value }
                }
                return Double(rows) * Double(cols) <= 4_000_000 ? nil : FormulaErrors.calc
            case "TAKE":
                var r: Int? = nil, c: Int? = nil
                if args.count >= 2, args[1] != .empty {
                    let v = cv(1, i, j)
                    if case .error(let e) = v { return e }
                    guard let n = intFromScalar(v) else { return FormulaErrors.value }
                    if n == 0 { return FormulaErrors.calc }
                    r = n
                }
                if args.count == 3, args[2] != .empty {
                    let v = cv(2, i, j)
                    if case .error(let e) = v { return e }
                    guard let n = intFromScalar(v) else { return FormulaErrors.value }
                    if n == 0 { return FormulaErrors.calc }
                    c = n
                }
                guard r != nil || c != nil else { return FormulaErrors.value }
                if let sd = srcDims {
                    let rn = r.map { min(Int(min($0.magnitude, UInt(sd.rows))), sd.rows) } ?? sd.rows
                    let cn = c.map { min(Int(min($0.magnitude, UInt(sd.cols))), sd.cols) } ?? sd.cols
                    guard rn * cn <= 4_000_000 else { return FormulaErrors.calc }
                }
                return nil
            case "DROP":
                var r = 0, c = 0
                if args.count >= 2, args[1] != .empty {
                    let v = cv(1, i, j)
                    if case .error(let e) = v { return e }
                    guard let n = intFromScalar(v) else { return FormulaErrors.value }
                    if n == 0 { return FormulaErrors.calc }
                    if let sd = srcDims, n.magnitude >= UInt(sd.rows) { return FormulaErrors.calc }
                    r = n
                }
                if args.count == 3, args[2] != .empty {
                    let v = cv(2, i, j)
                    if case .error(let e) = v { return e }
                    guard let n = intFromScalar(v) else { return FormulaErrors.value }
                    if n == 0 { return FormulaErrors.calc }
                    if let sd = srcDims, n.magnitude >= UInt(sd.cols) { return FormulaErrors.calc }
                    c = n
                }
                if let sd = srcDims, args.count > 1 {
                    let rc = r >= 0 ? sd.rows - r : sd.rows + r
                    let cc = c >= 0 ? sd.cols - c : sd.cols + c
                    guard rc > 0, cc > 0, rc * cc <= 4_000_000 else { return FormulaErrors.calc }
                }
                return nil
            case "CHOOSEROWS", "CHOOSECOLS":
                let lim = name == "CHOOSEROWS" ? srcDims?.rows : srcDims?.cols
                for k in 1..<args.count {
                    let v = cv(k, i, j)
                    if case .error(let e) = v { return e }
                    guard let n = intFromScalar(v), n != 0 else { return FormulaErrors.value }
                    if let lim, n.magnitude > UInt(lim) { return FormulaErrors.value }
                }
                if name == "CHOOSECOLS", let sd = srcDims, sd.rows * (args.count - 1) > 4_000_000 {
                    return FormulaErrors.calc
                }
                return nil
            default: // WRAPROWS / WRAPCOLS
                let wv = cv(1, i, j)
                if case .error(let e) = wv { return e }
                guard let w = intFromScalar(wv), w >= 1 else { return FormulaErrors.value }
                if args.count == 3, args[2] != .empty {
                    let p = cv(2, i, j)
                    if case .error(let e) = p { return e }
                }
                if let sd = srcDims {
                    let n = sd.rows * sd.cols
                    let groups = (n + w - 1) / w
                    guard groups * w <= 4_000_000 else { return FormulaErrors.calc }
                }
                return nil
            }
        }
        for i in 0..<shape.rows {
            for j in 0..<shape.cols {
                if let e = elementError(i, j) { return .scalar(.error(e)) }
            }
        }
        var out: [[CellValue]] = []
        var totalCells = 0
        for i in 0..<shape.rows {
            for j in 0..<shape.cols {
                var elementArgs = args
                for k in countIndices where k < args.count {
                    if let g = grids[k] {
                        elementArgs[k] = literal(g.cell(g.rows == 1 ? 0 : i, g.cols == 1 ? 0 : j))
                    } else if let s = scalars[k] {
                        elementArgs[k] = literal(s)
                    }
                }
                let v: EvalValue
                switch name {
                case "TAKE": v = takeArray(elementArgs)
                case "DROP": v = dropArray(elementArgs)
                case "CHOOSEROWS": v = chooseRowsArray(elementArgs)
                case "CHOOSECOLS": v = chooseColsArray(elementArgs)
                case "SEQUENCE": v = sequence(elementArgs)
                case "WRAPROWS": v = wrapVector(elementArgs, byRow: true)
                case "WRAPCOLS": v = wrapVector(elementArgs, byRow: false)
                default: v = expandArray(elementArgs)
                }
                switch v {
                case .scalar(let c):
                    if case .error(let e) = c { return .scalar(.error(e)) }
                    // Bốn hàm này không trả vô hướng không lỗi; giữ làm
                    // khối 1×1 phòng thủ thay vì nuốt mất giá trị.
                    totalCells += 1
                    // M7 lat 431: tran tong khoi nang 4M o nhu tran
                    // luoi grid()/materialize; loi phan tu da quet
                    // truoc nen tran khong che loi (WRAPROWS toan cot
                    // ra #VALUE! o phan tu trong, SEQUENCE/EXPAND
                    // nang toan cot vuot tran ra #CALC!).
                    guard totalCells <= 4_000_000 else {
                        return .scalar(.error(FormulaErrors.calc))
                    }
                    out.append([c])
                case .array(let block):
                    guard !block.isEmpty, !(block.first?.isEmpty ?? true) else { continue }
                    totalCells += block.count * (block.first?.count ?? 0)
                    guard totalCells <= 4_000_000 else {
                        return .scalar(.error(FormulaErrors.calc))
                    }
                    out.append(contentsOf: block)
                default:
                    guard let block = materialize(v), !block.isEmpty,
                          !(block.first?.isEmpty ?? true) else {
                        return .scalar(.error(FormulaErrors.value))
                    }
                    totalCells += block.count * (block.first?.count ?? 0)
                    guard totalCells <= 4_000_000 else {
                        return .scalar(.error(FormulaErrors.calc))
                    }
                    out.append(contentsOf: block)
                }
            }
        }
        // Đệm #N/A cho các hàng hẹp hơn (như VSTACK).
        let width = out.map { $0.count }.max() ?? 0
        guard width > 0 else { return .scalar(.error(FormulaErrors.calc)) }
        let na = CellValue.error(FormulaErrors.na)
        return .array(out.map { $0.count == width ? $0 : $0 + [CellValue](repeating: na, count: width - $0.count) })
    }

    /// OFFSET — chiều cao/rộng là mảng/vùng/tràn nhiều ô thì nâng theo từng
    /// phần tử (Excel 365; M7 lát 281): mỗi phần tử gọi lại OFFSET gốc với
    /// cao/rộng vô hướng đó, các khối kết quả XẾP CHỒNG DỌC (khối hẹp hơn
    /// đệm #N/A bên phải như VSTACK); hàng/cột dịch cũng là cửa sổ thì ghép
    /// theo từng phần tử (không tích ngoài, khác INDEX lát 169/278); lệch
    /// hình → #VALUE!; phần tử lỗi/0/âm/vượt giới hạn → lỗi đó cho CẢ lần
    /// gọi (khối không mang lỗi từng ô). Đối số tham chiếu (0) KHÔNG nâng —
    /// giữ nguyên là tham chiếu (kể cả cửa sổ qua tên LAMBDA, OFFSET tự
    /// dịch qua các nhánh tràn của nó trong từng lần gọi phần tử). Cao/rộng
    /// vô hướng giữ đường cũ (liftLookup nâng hàng/cột dịch; tham chiếu
    /// nhiều ô + cao/rộng vô hướng → #VALUE! từng phần tử như lát 278
    /// mục (n)). Trong ô CSE → nil (đường cũ ánh xạ từng ô theo vị trí qua
    /// scalar(), như các hàm nâng khác). 1×1 → nil để đường vô hướng cũ xử
    /// lý. Cách gộp khối là HỢP ĐỒNG ENGINE (tài liệu công khai chỉ chốt
    /// quy tắc nâng từng phần tử, không chốt cách gộp khối của OFFSET —
    /// ghi UNVERIFIED cho Windows xác nhận qua #11).
    private func liftOffsetSize(_ args: [FormulaExpr]) -> EvalValue? {
        if arrayOrigin != nil { return nil }
        guard args.count >= 4 else { return nil }
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .empty: return .empty
            case .error(let e): return .error(e)
            }
        }
        // Đánh giá hàng/cột dịch + cao/rộng đúng một lần: hằng mảng / vùng
        // nhiều ô → lưới phần tử; mảng/vùng 1 ô → giá trị đơn; đối số bỏ
        // trống (.empty/.omitted) giữ nguyên biểu thức gốc.
        var grids: [Int: [[CellValue]]] = [:]
        var scalars: [Int: CellValue] = [:]
        var shape: (rows: Int, cols: Int)? = nil
        for k in 1..<args.count {
            if args[k] == .empty { continue }
            let v = eval(args[k])
            switch v {
            case .lambda:
                return nil
            case .omitted:
                continue
            case .array(let rows), .areas(let rows, _):
                guard !rows.isEmpty, !(rows.first?.isEmpty ?? true) else {
                    return .scalar(.error(FormulaErrors.value))
                }
                let r = rows.count, c = rows.first?.count ?? 0
                if r == 1, c == 1 { scalars[k] = rows[0][0]; continue }
                if let s = shape, s.rows != r || s.cols != c {
                    return .scalar(.error(FormulaErrors.value))
                }
                shape = (r, c)
                grids[k] = rows
            case .ref:
                guard let g = materialize(v) else {
                    return .scalar(.error(FormulaErrors.value))
                }
                let r = g.count, c = g.first?.count ?? 0
                if r == 1, c == 1 { scalars[k] = g[0][0]; continue }
                if let s = shape, s.rows != r || s.cols != c {
                    return .scalar(.error(FormulaErrors.value))
                }
                shape = (r, c)
                grids[k] = g
            default:
                scalars[k] = scalar(v)
            }
        }
        // Chỉ nâng khi cao (3) hoặc rộng (4) là lưới nhiều ô; còn lại để
        // đường cũ xử lý (liftLookup nâng hàng/cột dịch, OFFSET vô hướng).
        guard grids[3] != nil || grids[4] != nil, let shape else { return nil }
        // Lỗi vô hướng ở một đối số (vd. neo không tràn → #VALUE!, tràn bị
        // chặn → #SPILL!) lan nguyên vẹn cho cả lần gọi.
        for k in 1..<args.count {
            if let s = scalars[k], case .error(let e) = s {
                return .scalar(.error(e))
            }
        }
        var out: [[CellValue]] = []
        var totalCells = 0
        for i in 0..<shape.rows {
            for j in 0..<shape.cols {
                var elementArgs = args
                for k in 1..<args.count {
                    if let g = grids[k] {
                        elementArgs[k] = literal(g[i][j])
                    } else if let s = scalars[k] {
                        elementArgs[k] = literal(s)
                    }
                }
                guard let v = callReference("OFFSET", elementArgs) else {
                    return .scalar(.error(FormulaErrors.value))
                }
                switch v {
                case .scalar(let c):
                    if case .error(let e) = c { return .scalar(.error(e)) }
                    // OFFSET không trả vô hướng không lỗi; giữ làm khối 1×1
                    // phòng thủ thay vì nuốt mất giá trị.
                    totalCells += 1
                    // M7 lat 431: tran tong khoi nang 4M o nhu tran
                    // luoi grid()/materialize; loi phan tu da quet
                    // truoc nen tran khong che loi (WRAPROWS toan cot
                    // ra #VALUE! o phan tu trong, SEQUENCE/EXPAND
                    // nang toan cot vuot tran ra #CALC!).
                    guard totalCells <= 8_388_608 else {
                        return .scalar(.error(FormulaErrors.calc))
                    }
                    out.append([c])
                case .array(let block):
                    guard !block.isEmpty, !(block.first?.isEmpty ?? true) else { continue }
                    totalCells += block.count * (block.first?.count ?? 0)
                    guard totalCells <= 8_388_608 else {
                        return .scalar(.error(FormulaErrors.calc))
                    }
                    out.append(contentsOf: block)
                default:
                    guard let block = materialize(v), !block.isEmpty,
                          !(block.first?.isEmpty ?? true) else {
                        return .scalar(.error(FormulaErrors.value))
                    }
                    totalCells += block.count * (block.first?.count ?? 0)
                    guard totalCells <= 8_388_608 else {
                        return .scalar(.error(FormulaErrors.calc))
                    }
                    out.append(contentsOf: block)
                }
            }
        }
        // Đệm #N/A cho các hàng hẹp hơn (như VSTACK).
        let width = out.map { $0.count }.max() ?? 0
        guard width > 0 else { return .scalar(.error(FormulaErrors.calc)) }
        let na = CellValue.error(FormulaErrors.na)
        return .array(out.map { $0.count == width ? $0 : $0 + [CellValue](repeating: na, count: width - $0.count) })
    }

    private func liftLookup(_ name: String, _ args: [FormulaExpr]) -> EvalValue? {
        if arrayOrigin != nil { return nil }
        let keyIndices: [Int]
        let arity: ClosedRange<Int>
        let viaReference: Bool
        switch name {
        case "VLOOKUP", "HLOOKUP": keyIndices = [0, 2]; arity = 3...4; viaReference = false
        case "MATCH": keyIndices = [0]; arity = 2...3; viaReference = false
        case "XMATCH": keyIndices = [0]; arity = 2...4; viaReference = false
        case "XLOOKUP": keyIndices = [0]; arity = 3...6; viaReference = false
        case "LOOKUP": keyIndices = [0]; arity = 2...3; viaReference = false
        case "CHOOSE": keyIndices = [0]; arity = 2...Int.max; viaReference = true
        case "INDEX": keyIndices = [1, 2]; arity = 2...4; viaReference = true
        case "INDIRECT": keyIndices = [0]; arity = 1...2; viaReference = true
        case "OFFSET": keyIndices = [1, 2]; arity = 3...5; viaReference = true
        case "HYPERLINK": keyIndices = [0, 1]; arity = 1...2; viaReference = false
        default: return nil
        }
        guard arity.contains(args.count) else { return nil }
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .empty: return .empty
            case .error(let e): return .error(e)
            }
        }
        // Đánh giá từng đối số khóa đúng một lần: hằng mảng / vùng nhiều ô →
        // lưới phần tử; mảng/vùng 1 ô → giá trị đơn; còn lại → giá trị đơn.
        var grids: [Int: [[CellValue]]] = [:]
        var scalars: [Int: CellValue] = [:]
        var shape: (rows: Int, cols: Int)? = nil
        for k in keyIndices where k < args.count {
            let v = eval(args[k])
            let grid: [[CellValue]]?
            switch v {
            case .lambda, .omitted:
                return nil
            // M7 lát 383: khóa là 3D thường (`.areas` plain3D) không
            // nâng — cùng cổng liftScalar (lát 377) và
            // liftOrderStatsK/liftRankValue (lát 382): Excel chỉ nhận
            // 3D ở họ tổng hợp, khóa tra cứu 3D thường -> #VALUE! qua
            // đường vô hướng (trong CSE ánh xạ theo ô). Trước đây
            // INDEX(A1:A20,S1:S3!A1)/INDIRECT(S1:S3!A1) nâng lưới xếp
            // chồng. Ngoại lệ giao có nguồn tràn 3D thu gọn (lát 326)
            // giữ nguyên qua isSpillIntersectDerived.
            case .areas(_, true) where !isSpillIntersectDerived(args[k]):
                return nil
            case .array(let rows), .areas(let rows, _):
                guard !rows.isEmpty, !(rows.first?.isEmpty ?? true) else {
                    return .scalar(.error(FormulaErrors.value))
                }
                grid = rows
            case .ref:
                guard let g = materialize(v) else {
                    return .scalar(.error(FormulaErrors.value))
                }
                grid = g
            default:
                grid = nil
                scalars[k] = scalar(v)
            }
            guard let g = grid else { continue }
            let r = g.count, c = g.first?.count ?? 0
            if r == 1, c == 1 { scalars[k] = g[0][0]; continue }
            // M7 lát 168: INDEX không ép hai lưới khóa cùng hình — hàng và
            // cột đều mảng thì tràn 2D lồng nhau (outer product) ở nhánh dưới.
            if name != "INDEX", let s = shape, s.rows != r || s.cols != c {
                return .scalar(.error(FormulaErrors.value))
            }
            shape = (r, c)
            grids[k] = g
        }
        guard let shape else { return nil }
        // M7 lát 166: XLOOKUP if_not_found là mảng/vùng — nâng theo từng phần
        // tử như khóa: cùng hình với lưới khóa hoặc 1×1 (phát cho mọi ô),
        // sai hình → #VALUE! cho cả lần gọi. Lỗi ở ô thay thế chỉ lan khi ô
        // đó trượt (đường vô hướng chỉ dùng if_not_found khi không thấy).
        // Vô hướng giữ nguyên (truyền biểu thức gốc, như các đối số khác).
        if name == "XLOOKUP", args.count >= 4 {
            let fb = eval(args[3])
            switch fb {
            case .lambda, .omitted:
                return nil
            // M7 lát 383: if_not_found là 3D thường cũng không nâng
            // (cùng cổng khóa ở trên) — để đường vô hướng xử lý.
            case .areas(_, true) where !isSpillIntersectDerived(args[3]):
                return nil
            case .array(let rows), .areas(let rows, _):
                guard !rows.isEmpty, !(rows.first?.isEmpty ?? true) else {
                    return .scalar(.error(FormulaErrors.value))
                }
                let r = rows.count, c = rows.first?.count ?? 0
                if r == 1, c == 1 { scalars[3] = rows[0][0] }
                else if r == shape.rows, c == shape.cols { grids[3] = rows }
                else { return .scalar(.error(FormulaErrors.value)) }
            case .ref:
                guard let g = materialize(fb) else {
                    return .scalar(.error(FormulaErrors.value))
                }
                let r = g.count, c = g.first?.count ?? 0
                if r == 1, c == 1 { scalars[3] = g[0][0] }
                else if r == shape.rows, c == shape.cols { grids[3] = g }
                else { return .scalar(.error(FormulaErrors.value)) }
            default:
                scalars[3] = scalar(fb)
            }
        }
        // M7 lát 170: INDEX với chỉ số 0 (hoặc bỏ trống) lồng vào lưới
        // tràn — xem indexLift: mỗi phần tử là một khối (chỉ số 0 trả cả
        // hàng/cột/bảng), xếp kề nhau theo thứ tự chỉ số; hai lưới thì trải
        // phẳng rồi lồng nhau (lát 169), một lưới thì giữ hình lưới.
        if name == "INDEX", grids[1] != nil || grids[2] != nil {
            if let v = indexLift(args, grids: grids, scalars: scalars) { return v }
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(shape.rows)
        for i in 0..<shape.rows {
            var line: [CellValue] = []
            line.reserveCapacity(shape.cols)
            for j in 0..<shape.cols {
                var elementArgs: [FormulaExpr] = []
                elementArgs.reserveCapacity(args.count)
                for k in args.indices {
                    if let g = grids[k] {
                        elementArgs.append(literal(g[i][j]))
                    } else if let s = scalars[k] {
                        elementArgs.append(literal(s))
                    } else {
                        elementArgs.append(args[k])
                    }
                }
                if viaReference {
                    let v = callReference(name, elementArgs) ?? .scalar(.error(FormulaErrors.value))
                    line.append(liftElementValue(v))
                } else {
                    line.append(callScalar(name, elementArgs))
                }
            }
            out.append(line)
        }
        return .array(out)
    }

    /// SUMIF/COUNTIF/AVERAGEIF — tiêu chí là mảng/vùng nhiều ô thì nâng
    /// theo từng phần tử (Excel 365; M7 lát 175): COUNTIF(A1:A5,{"x","y"})
    /// = {2,2} tràn; SUMIF/AVERAGEIF tương tự, vùng tổng giữ nguyên.
    /// Tiêu chí 1×1 → nil để đường vô hướng cũ xử lý; tiêu chí là vùng →
    /// materialize (kể cả neo tràn `F1#`); hằng mảng → lưới. Chỉ một lưới
    /// tiêu chí nên không có lệch hình; vượt maxElementwiseCells →
    /// #VALUE! cho cả lần gọi. Trong ô CSE → nil (đường cũ ánh xạ từng ô
    /// lấy phần tử tiêu chí theo vị trí, như các hàm nâng khác). Lỗi ở ô
    /// tiêu chí đi qua FormulaCriterion như đường vô hướng (khớp đúng ô lỗi
    /// đó); lỗi ở vùng tổng được khớp thì lan cho phần tử đó vì mỗi phần tử
    /// tính độc lập qua đường vô hướng.
    private func liftCriteria(_ name: String, _ args: [FormulaExpr]) -> EvalValue? {
        if arrayOrigin != nil { return nil }
        guard (2...3).contains(args.count) else { return nil }
        let v = eval(args[1])
        let grid: [[CellValue]]?
        switch v {
        case .lambda, .omitted:
            return nil
        case .array(let rows), .areas(let rows, _):
            guard !rows.isEmpty, !(rows.first?.isEmpty ?? true) else {
                return .scalar(.error(FormulaErrors.value))
            }
            grid = rows
        case .ref:
            guard let g = materialize(v) else {
                return .scalar(.error(FormulaErrors.value))
            }
            grid = g
        default:
            return nil
        }
        guard let grid else { return nil }
        let r = grid.count, c = grid.first?.count ?? 0
        if r == 1, c == 1 { return nil }
        guard r * c <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.value))
        }
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .empty: return .empty
            case .error(let e): return .error(e)
            }
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(r)
        for i in 0..<r {
            var line: [CellValue] = []
            line.reserveCapacity(c)
            for j in 0..<c {
                var elementArgs = args
                elementArgs[1] = literal(grid[i][j])
                line.append(callScalar(name, elementArgs))
            }
            out.append(line)
        }
        return .array(out)
    }

    /// SUMIFS/COUNTIFS/MAXIFS/MINIFS/AVERAGEIFS — một hoặc nhiều tiêu chí
    /// là mảng/vùng nhiều ô thì nâng theo từng phần tử (Excel 365; M7 lát
    /// 176): COUNTIFS(A1:A5,{"x","y"},C1:C5,{">10",">30"}) = {1,1} tràn.
    /// Vị trí tiêu chí: COUNTIFS cặp (vùng, tiêu chí) từ đối số 0; họ
    /// SUMIFS vùng giá trị ở đối số 0, cặp từ đối số 1. Các lưới tiêu chí
    /// được broadcast theo quy tắc mảng động (chiều 1 trải ra; hai chiều
    /// đều khác 1 và khác nhau -> #VALUE! cho cả lần gọi). Tiêu chí 1×1
    /// -> giữ nguyên để đường vô hướng cũ xử lý; tiêu chí là vùng ->
    /// materialize (kể cả neo tràn `F1#`); hằng mảng -> lưới. Trong ô CSE
    /// -> nil (đường cũ ánh xạ từng ô theo vị trí, như các hàm nâng khác).
    /// Vượt maxElementwiseCells -> #VALUE!. Lỗi ở phần tử tiêu chí hoặc
    /// vùng tổng được khớp thì lan cho phần tử đó vì mỗi phần tử tính độc
    /// lập qua đường vô hướng.
    private func liftIfsCriteria(_ name: String, _ args: [FormulaExpr]) -> EvalValue? {
        if arrayOrigin != nil { return nil }
        let isCountifs = name == "COUNTIFS"
        // Số đối số: COUNTIFS chẵn >= 2; họ SUMIFS lẻ >= 3 (vùng giá trị
        // + >= 1 cặp). Sai số đối số -> nil để đường vô hướng báo #VALUE!.
        if isCountifs {
            guard args.count >= 2, args.count % 2 == 0 else { return nil }
        } else {
            guard args.count >= 3, args.count % 2 == 1 else { return nil }
        }
        let firstCriteria = isCountifs ? 1 : 2
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .empty: return .empty
            case .error(let e): return .error(e)
            }
        }
        // Đánh giá mỗi tiêu chí đúng một lần: mảng/vùng nhiều ô -> lưới;
        // vô hướng/1×1/lambda/bỏ trống -> giữ nguyên trong args.
        var grids: [[[CellValue]]?] = Array(repeating: nil, count: args.count)
        var rows = 1, cols = 1
        var anyGrid = false
        var k = firstCriteria
        while k < args.count {
            let v = eval(args[k])
            switch v {
            case .lambda, .omitted:
                return nil
            case .array(let r), .areas(let r, _):
                guard !r.isEmpty, !(r.first?.isEmpty ?? true) else {
                    return .scalar(.error(FormulaErrors.value))
                }
                let gr = r.count, gc = r.first?.count ?? 0
                if gr == 1, gc == 1 { break }
                if (gr != 1 && gr != rows && rows != 1)
                    || (gc != 1 && gc != cols && cols != 1) {
                    return .scalar(.error(FormulaErrors.value))
                }
                rows = max(rows, gr); cols = max(cols, gc)
                grids[k] = r
                anyGrid = true
            case .ref:
                guard let g = materialize(v) else {
                    return .scalar(.error(FormulaErrors.value))
                }
                let gr = g.count, gc = g.first?.count ?? 0
                if gr == 1, gc == 1 { break }
                if (gr != 1 && gr != rows && rows != 1)
                    || (gc != 1 && gc != cols && cols != 1) {
                    return .scalar(.error(FormulaErrors.value))
                }
                rows = max(rows, gr); cols = max(cols, gc)
                grids[k] = g
                anyGrid = true
            default:
                break
            }
            k += 2
        }
        guard anyGrid else { return nil }
        guard rows * cols <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.value))
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                var elementArgs = args
                for (idx, g) in grids.enumerated() where g != nil {
                    let gr = g!.count, gc = g!.first?.count ?? 0
                    elementArgs[idx] = literal(g![gr == 1 ? 0 : i][gc == 1 ? 0 : j])
                }
                line.append(callScalar(name, elementArgs))
            }
            out.append(line)
        }
        return .array(out)
    }

    /// TEXTJOIN — phân cách (đối số 1) và bỏ-qua-trống (đối số 2) là mảng/vùng/
    /// tràn nhiều ô thì nâng theo từng phần tử (Excel 365; M7 lát 186):
    /// TEXTJOIN({",",";"},TRUE,"a","b") = {"a,b","a;b"} tràn;
    /// TEXTJOIN(",",{TRUE,FALSE},"a","","b") = {"a,b","a,,b"};
    /// TEXTJOIN(F1:F2,TRUE,"a","b") = {"a,b","a;b"} (phân cách là vùng);
    /// TEXTJOIN(H1#,TRUE,"a","b") tương tự (neo tràn). Hai lưới phát theo
    /// quy tắc của liftProb (lát 181): vô hướng/1×1 giữ nguyên, một chiều 1
    /// phát theo chiều còn lại, lệch hình không phát được -> #VALUE! toàn bộ;
    /// trong ô CSE -> nil; sai số đối số -> nil để đường vô hướng báo #VALUE!;
    /// vượt maxElementwiseCells -> #VALUE!; lỗi chỉ ở phần tử đó (phân cách/
    /// bỏ-qua-trống/văn bản lỗi -> lỗi phần tử đó) vì mỗi phần tử tính độc
    /// lập qua đường vô hướng. Đối số văn bản (từ đối số 3) giữ nguyên trải
    /// phẳng rồi nối như đường vô hướng.
    private func liftTextJoin(_ args: [FormulaExpr]) -> EvalValue? {
        if arrayOrigin != nil { return nil }
        guard args.count >= 3 else { return nil }
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .empty: return .empty
            case .error(let e): return .error(e)
            }
        }
        // Đánh giá phân cách (chỉ số 0) và bỏ-qua-trống (chỉ số 1) đúng một
        // lần: mảng/vùng nhiều ô -> lưới; vô hướng/1×1/lambda/bỏ trống ->
        // giữ nguyên trong args.
        var grids: [[[CellValue]]?] = Array(repeating: nil, count: 2)
        var rows = 1, cols = 1
        var anyGrid = false
        for k in 0..<2 {
            let v = eval(args[k])
            switch v {
            case .lambda, .omitted:
                return nil
            case .array(let r), .areas(let r, _):
                guard !r.isEmpty, !(r.first?.isEmpty ?? true) else {
                    return .scalar(.error(FormulaErrors.value))
                }
                let gr = r.count, gc = r.first?.count ?? 0
                if gr == 1, gc == 1 { break }
                if (gr != 1 && gr != rows && rows != 1)
                    || (gc != 1 && gc != cols && cols != 1) {
                    return .scalar(.error(FormulaErrors.value))
                }
                rows = max(rows, gr); cols = max(cols, gc)
                grids[k] = r
                anyGrid = true
            case .ref:
                guard let g = materialize(v) else {
                    return .scalar(.error(FormulaErrors.value))
                }
                let gr = g.count, gc = g.first?.count ?? 0
                if gr == 1, gc == 1 { break }
                if (gr != 1 && gr != rows && rows != 1)
                    || (gc != 1 && gc != cols && cols != 1) {
                    return .scalar(.error(FormulaErrors.value))
                }
                rows = max(rows, gr); cols = max(cols, gc)
                grids[k] = g
                anyGrid = true
            default:
                break
            }
        }
        guard anyGrid else { return nil }
        guard rows * cols <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.value))
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                var elementArgs = args
                for (idx, g) in grids.enumerated() where g != nil {
                    let gr = g!.count, gc = g!.first?.count ?? 0
                    elementArgs[idx] = literal(g![gr == 1 ? 0 : i][gc == 1 ? 0 : j])
                }
                line.append(callScalar("TEXTJOIN", elementArgs))
            }
            out.append(line)
        }
        return .array(out)
    }

    /// M7 lát 187: SERIESSUM + NETWORKDAYS/WORKDAY (+INTL) — nâng các đối
    /// số GIÁ TRỊ theo từng phần tử (x/n/m của SERIESSUM; start/end của
    /// NETWORKDAYS, start/days của WORKDAY; INTL cũng chỉ nâng start/end
    /// hoặc start/days), còn các đối số KHỐI giữ nguyên cả khối: hệ số của
    /// SERIESSUM (lấy qua grid() theo thiết kế), holidays (vùng lấy làm một
    /// khối), weekend của INTL (mã cuối tuần vô hướng). Theo mẫu liftProb
    /// (lát 181) / liftTextJoin (lát 186): mảng/vùng/tràn nhiều ô ở các chỉ
    /// số cần nâng -> lưới, phát broadcast, lỗi chỉ ở phần tử đó, lệch hình
    /// -> #VALUE! toàn bộ; 1×1/vô hướng/lambda/bỏ trống -> giữ nguyên;
    /// trong CSE trả nil để đường vô hướng cũ ánh xạ theo ô; vượt
    /// maxElementwiseCells -> #VALUE!. Sai số đối số -> nil để đường vô
    /// hướng báo #VALUE!. weekend là mảng/vùng -> #VALUE! từng phần tử
    /// (không nâng — giới hạn đã biết của lát này).
    private func liftValueArgs(_ name: String, _ args: [FormulaExpr], lift liftIndices: [Int]) -> EvalValue? {
        if arrayOrigin != nil { return nil }
        guard liftIndices.allSatisfy({ $0 < args.count }) else { return nil }
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .empty: return .empty
            case .error(let e): return .error(e)
            }
        }
        // Đánh giá các đối số cần nâng đúng một lần: mảng/vùng nhiều ô ->
        // lưới; vô hướng/1×1/lambda/bỏ trống -> giữ nguyên trong args.
        var grids: [[[CellValue]]?] = Array(repeating: nil, count: args.count)
        var rows = 1, cols = 1
        var anyGrid = false
        for k in liftIndices {
            let v = eval(args[k])
            switch v {
            case .lambda, .omitted:
                return nil
            // M7 lát 378: cùng cổng plain3D như liftScalar (lát 377) —
            // tham chiếu 3D thường không nâng theo từng phần tử, rơi về
            // đường vô hướng → #VALUE! (IMSUB(S1:S3!A1,1) trước đây lấy
            // góc trên-trái của lưới xếp chồng). Giao có nguồn tràn 3D
            // thu gọn (lát 326) vẫn nâng như lưới tràn.
            case .areas(_, true) where !isSpillIntersectDerived(args[k]):
                return nil
            // M7 lát 395: hợp nhất chứa phần 3D thường cũng không nâng.
            case .areas where isPlain3DBlocked(v, args[k]):
                return nil
            case .array(let r), .areas(let r, _):
                // M7 lat 414: doi so nang la luoi 0 hang (hop nhat
                // toan vung rong) -> ket qua luoi 0 hang nhu
                // liftScalar (o thuong scalar() van #VALUE!, ham
                // tong hop bao ngoai thay luoi rong).
                guard !r.isEmpty, !(r.first?.isEmpty ?? true) else {
                    return .array([])
                }
                let gr = r.count, gc = r.first?.count ?? 0
                if gr == 1, gc == 1 { break }
                if (gr != 1 && gr != rows && rows != 1)
                    || (gc != 1 && gc != cols && cols != 1) {
                    return .scalar(.error(FormulaErrors.value))
                }
                rows = max(rows, gr); cols = max(cols, gc)
                grids[k] = r
                anyGrid = true
            case .ref:
                guard let g = materialize(v) else {
                    return .scalar(.error(FormulaErrors.value))
                }
                let gr = g.count, gc = g.first?.count ?? 0
                if gr == 1, gc == 1 { break }
                if (gr != 1 && gr != rows && rows != 1)
                    || (gc != 1 && gc != cols && cols != 1) {
                    return .scalar(.error(FormulaErrors.value))
                }
                rows = max(rows, gr); cols = max(cols, gc)
                grids[k] = g
                anyGrid = true
            default:
                break
            }
        }
        guard anyGrid else { return nil }
        // M7 lat 430: trong ngu canh ep mang ngoai CSE tran nang la
        // 4M nhu materialize/unionValue (lat 428/429) — luoi toan cot
        // 1048576 o qua liftValueArgs (IMDIV(COMPLEX(A:A,A:A),0) trong
        // INDEX) truoc day vut tran 1M thanh #VALUE! thay #NUM!.
        let liftCap = (arrayForcedDepth > 0 && position == nil) ? 4_000_000 : Self.maxElementwiseCells
        guard rows * cols <= liftCap else {
            return .scalar(.error(FormulaErrors.value))
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                var elementArgs = args
                for (idx, g) in grids.enumerated() where g != nil {
                    let gr = g!.count, gc = g!.first?.count ?? 0
                    elementArgs[idx] = literal(g![gr == 1 ? 0 : i][gc == 1 ? 0 : j])
                }
                line.append(callScalar(name, elementArgs))
            }
            out.append(line)
        }
        return .array(out)
    }

    /// Họ D* (DSUM/DAVERAGE/DCOUNT/DCOUNTA/DMAX/DMIN/DPRODUCT/DVAR/DVARP/
    /// DSTDEV/DSTDEVP/DGET) — field (đối số 1) là mảng/vùng/tràn nhiều ô thì
    /// nâng theo từng phần tử (Excel 365; M7 lát 177):
    /// DSUM(A1:E8,{"Yield","Profit"},G1:G2) = {30,225} tràn.
    /// Database và tiêu chí KHÔNG nâng: chúng là khối (bảng) theo thiết kế
    /// của D* — tiêu chí hằng mảng/vùng/tràn đã chạy qua grid() ở dbSelect.
    /// Field 1×1 -> giữ nguyên để đường vô hướng cũ xử lý; field là vùng ->
    /// materialize (kể cả neo tràn `I1#`); hằng mảng -> lưới. Trong ô CSE ->
    /// nil (đường cũ ánh xạ từng ô theo vị trí qua scalar(), như các hàm
    /// nâng khác). Sai số đối số -> nil để đường vô hướng báo #VALUE!.
    /// Vượt maxElementwiseCells -> #VALUE!. Lỗi ở phần tử field lan cho
    /// phần tử đó vì mỗi phần tử tính độc lập qua đường vô hướng.
    private func liftDbField(_ name: String, _ args: [FormulaExpr]) -> EvalValue? {
        if arrayOrigin != nil { return nil }
        guard args.count == 3 else { return nil }
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .empty: return .empty
            case .error(let e): return .error(e)
            }
        }
        let fieldGrid: [[CellValue]]
        switch eval(args[1]) {
        case .lambda, .omitted:
            return nil
        // M7 lát 381: field là tham chiếu 3D thường (`.areas` plain3D)
        // không nâng — như liftScalar (lát 377): Excel chỉ nhận 3D ở họ
        // tổng hợp, field của D* là vô hướng (số/nhãn) nên 3D thường
        // -> #VALUE! qua đường vô hướng (scalar()); trong CSE đường
        // vô hướng vẫn ánh xạ theo ô. Ngoại lệ giao có nguồn tràn 3D
        // thu gọn giữ nguyên như lát 377.
        case .areas(_, true) where !isSpillIntersectDerived(args[1]):
            return nil
        case .array(let r), .areas(let r, _):
            guard !r.isEmpty, !(r.first?.isEmpty ?? true) else {
                return .scalar(.error(FormulaErrors.value))
            }
            if r.count == 1, r.first?.count == 1 { return nil }
            fieldGrid = r
        case .ref:
            guard let g = materialize(eval(args[1])) else {
                return .scalar(.error(FormulaErrors.value))
            }
            if g.count == 1, g.first?.count == 1 { return nil }
            fieldGrid = g
        default:
            return nil
        }
        let rows = fieldGrid.count, cols = fieldGrid.first?.count ?? 0
        guard rows * cols <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.value))
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                var elementArgs = args
                elementArgs[1] = literal(fieldGrid[i][j])
                line.append(callScalar(name, elementArgs))
            }
            out.append(line)
        }
        return .array(out)
    }

    /// Thống kê thứ hạng (LARGE/SMALL/PERCENTILE[.INC/.EXC]/QUARTILE
    /// [.INC/.EXC]) — k/quart (đối số 2) là mảng/vùng/tràn nhiều ô thì nâng
    /// theo từng phần tử (Excel 365; M7 lát 179):
    /// SMALL(A1:A8,{1,2,3}) = {1,2,3} tràn; PERCENTILE.INC(A1:A8,{0,0.5,1})
    /// = {min, trung vị, max}. Dữ liệu (đối số 1) KHÔNG nâng: nó là khối
    /// (vùng/hằng mảng) theo thiết kế của các hàm này — mỗi phần tử k tính
    /// trên toàn bộ dữ liệu qua đường vô hướng. k 1×1 -> giữ nguyên để đường
    /// vô hướng cũ xử lý; k là vùng -> materialize (kể cả neo tràn `F1#`);
    /// hằng mảng -> lưới. Trong ô CSE -> nil (đường cũ ánh xạ từng ô theo
    /// vị trí qua scalar(), như các hàm nâng khác). Sai số đối số -> nil để
    /// đường vô hướng báo #VALUE!. Vượt maxElementwiseCells -> #VALUE!.
    /// Lỗi ở phần tử k lan cho phần tử đó (k ngoài khoảng -> #NUM!, k là
    /// chữ -> #VALUE!, k là ô lỗi -> lan nguyên vẹn) vì mỗi phần tử tính
    /// độc lập qua đường vô hướng.
    private func liftOrderStatsK(_ name: String, _ args: [FormulaExpr]) -> EvalValue? {
        if arrayOrigin != nil { return nil }
        guard args.count == 2 else { return nil }
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .empty: return .empty
            case .error(let e): return .error(e)
            }
        }
        let kGrid: [[CellValue]]
        switch eval(args[1]) {
        case .lambda, .omitted:
            return nil
        // M7 lat 382: cung cong plain3D nhu liftScalar (lat 377) —
        // k/quart la tham chieu 3D thuong khong nang theo tung phan
        // tu, roi ve duong vo huong -> #VALUE! (PERCENTILE(A1:A8,
        // S1:S3!A1) truoc day nang luoi xep chong va lay goc tren-
        // trai). Giao co nguon tran 3D thu gon (lat 326) van nang.
        case .areas(_, true) where !isSpillIntersectDerived(args[1]):
            return nil
        case .array(let r), .areas(let r, _):
            guard !r.isEmpty, !(r.first?.isEmpty ?? true) else {
                return .scalar(.error(FormulaErrors.value))
            }
            if r.count == 1, r.first?.count == 1 { return nil }
            kGrid = r
        case .ref:
            guard let g = materialize(eval(args[1])) else {
                return .scalar(.error(FormulaErrors.value))
            }
            if g.count == 1, g.first?.count == 1 { return nil }
            kGrid = g
        default:
            return nil
        }
        let rows = kGrid.count, cols = kGrid.first?.count ?? 0
        guard rows * cols <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.value))
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                var elementArgs = args
                elementArgs[1] = literal(kGrid[i][j])
                line.append(callScalar(name, elementArgs))
            }
            out.append(line)
        }
        return .array(out)
    }

    /// RANK/RANK.AVG/PERCENTRANK/FORECAST nâng đối số giá trị lên mảng
    /// (Excel 365; M7 lát 180): RANK({9,5,1},A1:A8) = {1,4,8},
    /// PERCENTRANK.INC(A1:A8,{5,4.5,6}) = {0.571,0.5,0.642},
    /// FORECAST({5,6},F1:F4,E1:E4) = {10,12}. Đối số được nâng: RANK/
    /// RANK.EQ/RANK.AVG → number (chỉ số 0); PERCENTRANK[.INC/.EXC] → x
    /// (chỉ số 1 — dữ liệu ở chỉ số 0 giữ nguyên là một khối, như lát
    /// 179); FORECAST/FORECAST.LINEAR → x (chỉ số 0). Các đối số khối còn
    /// lại (ref, dữ liệu, known_y/known_x, significance, order) giữ nguyên.
    /// Theo mẫu liftOrderStatsK: mảng/vùng/tràn nhiều ô → lưới; 1×1 →
    /// nil để đường vô hướng cũ xử lý; trong ô CSE → nil; lỗi chỉ ở phần
    /// tử đó; vượt maxElementwiseCells → #VALUE! toàn bộ.
    private func liftRankValue(_ name: String, _ args: [FormulaExpr]) -> EvalValue? {
        if arrayOrigin != nil { return nil }
        let liftedIndex: Int
        switch name {
        case "RANK", "RANK.EQ", "RANK.AVG":
            guard (2...3).contains(args.count) else { return nil }
            liftedIndex = 0
        case "PERCENTRANK", "PERCENTRANK.INC", "PERCENTRANK.EXC":
            guard (2...3).contains(args.count) else { return nil }
            liftedIndex = 1
        case "FORECAST", "FORECAST.LINEAR":
            guard args.count == 3 else { return nil }
            liftedIndex = 0
        default:
            return nil
        }
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .empty: return .empty
            case .error(let e): return .error(e)
            }
        }
        let valueGrid: [[CellValue]]
        switch eval(args[liftedIndex]) {
        case .lambda, .omitted:
            return nil
        // M7 lat 382: cung cong plain3D nhu liftScalar (lat 377) —
        // number/x la tham chieu 3D thuong khong nang theo tung
        // phan tu, roi ve duong vo huong -> #VALUE! (RANK(S1:S3!A1,
        // ref) / PERCENTRANK(data, S1:S3!A1) truoc day nang luoi
        // xep chong). Giao co nguon tran 3D thu gon (lat 326) van
        // nang nhu luoi tran.
        case .areas(_, true) where !isSpillIntersectDerived(args[liftedIndex]):
            return nil
        case .array(let r), .areas(let r, _):
            guard !r.isEmpty, !(r.first?.isEmpty ?? true) else {
                return .scalar(.error(FormulaErrors.value))
            }
            if r.count == 1, r.first?.count == 1 { return nil }
            valueGrid = r
        case .ref:
            guard let g = materialize(eval(args[liftedIndex])) else {
                return .scalar(.error(FormulaErrors.value))
            }
            if g.count == 1, g.first?.count == 1 { return nil }
            valueGrid = g
        default:
            return nil
        }
        let rows = valueGrid.count, cols = valueGrid.first?.count ?? 0
        guard rows * cols <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.value))
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                var elementArgs = args
                elementArgs[liftedIndex] = literal(valueGrid[i][j])
                line.append(callScalar(name, elementArgs))
            }
            out.append(line)
        }
        return .array(out)
    }

    /// PROB — lower (đối số 3) và upper (đối số 4, tùy chọn) là mảng/vùng/
    /// tràn nhiều ô thì nâng theo từng phần tử (Excel 365; M7 lát 181):
    /// PROB(B1:B4,C1:C4,{2,3},3) = {0.5,0.3} tràn;
    /// PROB(B1:B4,C1:C4,2,{3,4}) = {0.5,0.9};
    /// PROB(B1:B4,C1:C4,{2,3}) = {0.2,0.3} (không upper: P(X = lower)).
    /// x_range/prob_range (đối số 1/2) giữ nguyên là khối. Hai lưới
    /// lower/upper phát theo quy tắc của liftIfsCriteria (lát 176):
    /// vô hướng/1×1 giữ nguyên, một chiều 1 phát theo chiều còn lại,
    /// lệch hình không phát được -> #VALUE! toàn bộ; trong ô CSE ->
    /// nil; sai số đối số -> nil để đường vô hướng báo #VALUE!; vượt
    /// maxElementwiseCells -> #VALUE!; lỗi chỉ ở phần tử đó (lower >
    /// upper -> #NUM!, lower/upper là chữ -> #VALUE!, ô lỗi -> lan
    /// nguyên vẹn, tổng xác suất sai -> #NUM!) vì mỗi phần tử tính độc
    /// lập qua đường vô hướng.
    private func liftProb(_ name: String, _ args: [FormulaExpr]) -> EvalValue? {
        if arrayOrigin != nil { return nil }
        guard (3...4).contains(args.count) else { return nil }
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .empty: return .empty
            case .error(let e): return .error(e)
            }
        }
        // Đánh giá lower (chỉ số 2) và upper (chỉ số 3, nếu có) đúng một
        // lần: mảng/vùng nhiều ô -> lưới; vô hướng/1×1/lambda/bỏ trống ->
        // giữ nguyên trong args.
        var grids: [[[CellValue]]?] = Array(repeating: nil, count: args.count)
        var rows = 1, cols = 1
        var anyGrid = false
        for k in 2..<args.count {
            let v = eval(args[k])
            switch v {
            case .lambda, .omitted:
                return nil
            case .array(let r), .areas(let r, _):
                guard !r.isEmpty, !(r.first?.isEmpty ?? true) else {
                    return .scalar(.error(FormulaErrors.value))
                }
                let gr = r.count, gc = r.first?.count ?? 0
                if gr == 1, gc == 1 { break }
                if (gr != 1 && gr != rows && rows != 1)
                    || (gc != 1 && gc != cols && cols != 1) {
                    return .scalar(.error(FormulaErrors.value))
                }
                rows = max(rows, gr); cols = max(cols, gc)
                grids[k] = r
                anyGrid = true
            case .ref:
                guard let g = materialize(v) else {
                    return .scalar(.error(FormulaErrors.value))
                }
                let gr = g.count, gc = g.first?.count ?? 0
                if gr == 1, gc == 1 { break }
                if (gr != 1 && gr != rows && rows != 1)
                    || (gc != 1 && gc != cols && cols != 1) {
                    return .scalar(.error(FormulaErrors.value))
                }
                rows = max(rows, gr); cols = max(cols, gc)
                grids[k] = g
                anyGrid = true
            default:
                break
            }
        }
        guard anyGrid else { return nil }
        guard rows * cols <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.value))
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                var elementArgs = args
                for (idx, g) in grids.enumerated() where g != nil {
                    let gr = g!.count, gc = g!.first?.count ?? 0
                    elementArgs[idx] = literal(g![gr == 1 ? 0 : i][gc == 1 ? 0 : j])
                }
                line.append(callScalar(name, elementArgs))
            }
            out.append(line)
        }
        return .array(out)
    }

    /// ROW/COLUMN — vùng nhiều ô tràn theo từng hàng/cột (Excel 365;
    /// M7 lát 183): ROW(A1:A3) = {1;2;3}, COLUMN(A1:C1) = {1,2,3},
    /// ROW(A1:B2) = {1;2}, COLUMN(A1:B2) = {1,2}. Hằng mảng hoặc kết quả
    /// hàm trả mảng (SEQUENCE) KHÔNG phải tham chiếu → #VALUE! (đính chính
    /// kỳ vọng cũ lát 45: ROW(SEQUENCE(3)) từng trả 1). Tham chiếu tràn
    /// (D1#, biến LET giữ tràn) → hàng/cột của vùng tràn theo neo. Ô đơn /
    /// không đối số / vô hướng / hợp nhất / 3D → nil để đường vô hướng cũ
    /// xử lý (giữ ROW(A1:B3) = 1 ở ô neo, ROW() = hàng ô công thức).
    /// Trong ô CSE → ánh xạ theo vị trí từng ô như scalar() (lát 70).
    /// M7 lat 426: ROW(A:A)/COLUMN(1:1) sinh day du toi canh sheet nhu
    /// Excel (truoc day vuot maxElementwiseCells -> #VALUE!).
    private func rowColumnArray(_ isRow: Bool, _ args: [FormulaExpr]) -> EvalValue? {
        guard args.count == 1 else { return nil }
        switch eval(args[0]) {
        case .lambda, .omitted:
            return nil
        case .ref(_, let r):
            let nRows = r.end.row - r.start.row + 1
            let nCols = r.end.column - r.start.column + 1
            if nRows == 1, nCols == 1 { return nil }
            // M7 lat 426: trong CSE chi can cua so dich nen xet vi tri
            // CSE truoc gioi han kich thuoc (ROW(B:B) trong CSE 3 o cho
            // 1,2,3 nhu Excel); ngoai CSE day ROW/COLUMN toan cot/hang
            // duoc sinh du toi canh sheet (1048576/16384) nhu Excel
            // tran day so — gioi han maxElementwiseCells van ap o cac
            // duong materialize khac.
            if let pos = position, let origin = arrayOrigin {
                guard let (ri, cj) = cseGridIndex(rowCount: nRows, colCount: nCols, pos: pos, origin: origin) else {
                    return .scalar(.error(FormulaErrors.na))
                }
                let n = isRow ? r.start.row + ri : r.start.column + cj
                return .scalar(.number(Double(n)))
            }
            guard (isRow ? nRows : nCols) <= (isRow ? CellReference.maxRow : CellReference.maxColumn) else {
                return .scalar(.error(FormulaErrors.value))
            }
            if isRow {
                return .array((r.start.row...r.end.row).map { [.number(Double($0))] })
            }
            return .array([(r.start.column...r.end.column).map { .number(Double($0)) }])
        case .array(let rows):
            // Tham chiếu tràn (D1# / biến LET giữ tràn) mới có neo ô;
            // mảng thường (hằng mảng, SEQUENCE) → #VALUE!.
            // M7 lát 243: cửa sổ qua tên LAMBDA (`LamRow(S1!P22#)`) —
            // `spillAnchor` chỉ nhận tràn trực tiếp/biến LET nên nil;
            // lấy neo qua `spillWindow` (vùng OFFSET, đã theo được lời
            // gọi LAMBDA qua tên), góc trên-trái của vùng là neo.
            // M7 lát 309: vùng thường qua nhánh IF / ràng buộc LAMBDA/
            // LET — lấy neo qua `plainRangeRef` như CELL (lát 309).
            // M7 lát 322: tràn 3D (`S1:S3!A1#`, cửa sổ OFFSET/INDEX
            // trên tràn 3D) — lưới xếp chồng bắt đầu ở cửa sổ sheet
            // đầu nên neo là góc trên-trái của cửa sổ đầu (qua
            // `threeDSpillWindowList`, như `spillWindow` một sheet).
            guard let anchor = spillAnchor(of: args[0])
                ?? spillWindow(of: args[0]).map({ (sheet: $0.sheet, anchor: $0.range.start) })
                ?? plainRangeRef(of: args[0]).map({ (sheet: $0.sheet, anchor: $0.range.start) })
                ?? threeDSpillWindowList(of: args[0]).flatMap({ $0.first }).map({ (sheet: $0.sheet, anchor: $0.range.start) }) else {
                return .scalar(.error(FormulaErrors.value))
            }
            let nRows = rows.count, nCols = rows.first?.count ?? 0
            guard nRows > 0, nCols > 0,
                  (isRow ? nRows : nCols) <= Self.maxElementwiseCells else {
                return .scalar(.error(FormulaErrors.value))
            }
            if nRows == 1, nCols == 1 {
                return .scalar(.number(Double(isRow ? anchor.anchor.row : anchor.anchor.column)))
            }
            if let pos = position, let origin = arrayOrigin {
                guard let (ri, cj) = cseGridIndex(rowCount: nRows, colCount: nCols, pos: pos, origin: origin) else {
                    return .scalar(.error(FormulaErrors.na))
                }
                let n = isRow ? anchor.anchor.row + ri : anchor.anchor.column + cj
                return .scalar(.number(Double(n)))
            }
            if isRow {
                return .array((0..<nRows).map { [.number(Double(anchor.anchor.row + $0))] })
            }
            return .array([(0..<nCols).map { .number(Double(anchor.anchor.column + $0)) }])
        case .areas:
            // M7 lát 322: giao tràn 3D / tham chiếu 3D trong CSE — ROW/
            // COLUMN nâng theo từng hàng/cột của VÙNG ĐẦU TIÊN (như vùng
            // thường một sheet, case `.ref` trên), không phải 1 cứng của
            // đường vô hướng; hợp nhất → #VALUE! từng ô (như đường vô
            // hướng, lát 84); biểu thức không mô tả được → nil để đường
            // vô hướng xử lý (giữ 1 như trước cho các ca khác).
            guard let desc = multiAreaDescriptor(of: args[0]) else { return nil }
            guard let r = desc.firstAreaRange else {
                return .scalar(.error(FormulaErrors.value))
            }
            let nRows = r.end.row - r.start.row + 1
            let nCols = r.end.column - r.start.column + 1
            if nRows == 1, nCols == 1 { return nil }
            // M7 lat 426: cung quy tac cua so CSE + day toi canh sheet
            // nhu nhanh .ref o tren.
            if let pos = position, let origin = arrayOrigin {
                guard let (ri, cj) = cseGridIndex(rowCount: nRows, colCount: nCols, pos: pos, origin: origin) else {
                    return .scalar(.error(FormulaErrors.na))
                }
                let n = isRow ? r.start.row + ri : r.start.column + cj
                return .scalar(.number(Double(n)))
            }
            guard (isRow ? nRows : nCols) <= (isRow ? CellReference.maxRow : CellReference.maxColumn) else {
                return .scalar(.error(FormulaErrors.value))
            }
            if isRow {
                return .array((r.start.row...r.end.row).map { [.number(Double($0))] })
            }
            return .array([(r.start.column...r.end.column).map { .number(Double($0)) }])
        default:
            return nil
        }
    }

    /// ISREF/ISFORMULA trên cửa sổ tràn (M7 lát 247): liftScalar đánh giá
    /// đối số thành lưới giá trị nên tính "tham chiếu" bị mất — ISREF(cửa
    /// sổ) thành FALSE, ISFORMULA(cửa sổ) thành #VALUE! (chênh lệch đã ghi
    /// ở lát 242). Excel: ISREF(A1#) = TRUE; ISFORMULA(A1#) tràn mảng bool
    /// theo từng ô (neo có công thức → TRUE, ô tràn → FALSE).
    /// - Cửa sổ một sheet (qua tên LAMBDA / OFFSET / INDEX / LET / nhánh
    ///   IF...): ISREF → TRUE; ISFORMULA → mảng bool theo từng ô.
    /// - Biến LET/LAMBDA hay tên giữ tràn trực tiếp: theo neo qua
    ///   branchSpillAnchor rồi tính lưới từ ô neo (spillWindow không theo
    ///   `.spill` khi gán, chỉ ghi neo).
    /// - Tràn 3D: ISREF → TRUE (vẫn là tham chiếu); ISFORMULA → #VALUE!
    ///   (Excel không hỗ trợ tham chiếu 3D trong ISFORMULA). Cả hai dạng
    ///   parser: rangeOp `S1:S3!A1#` và `.spill(.range3D)` `'S1:S3'!A1#`.
    /// - Tràn trực tiếp `A1#`: như trên; neo không tràn → lỗi #VALUE!
    ///   lan như cũ (ISREF FALSE, ISFORMULA #VALUE!).
    /// - Còn lại → nil để liftScalar/đường vô hướng cũ xử lý (hằng mảng,
    ///   vùng thường nhiều ô ngoài CSE vẫn #VALUE! như đã khóa, ô đơn như
    ///   cũ; vùng thường nhiều ô TRONG CSE nâng theo từng ô, lát 305).
    /// Trong ô CSE (M7 lát 304): lift VẪN CHẠY — mảng/vô hướng trả về
    /// được phân phối theo từng ô CSE như mọi kết quả mảng (lát 303):
    /// ISREF → TRUE mọi ô (vô hướng lặp), ISFORMULA → bool theo từng ô,
    /// lỗi vô hướng (#VALUE!/#SPILL!) lặp khắp vùng. Trước lát 304 lift
    /// bị chặn trong CSE nên đường thường trả ISREF=FALSE / ISFORMULA=
    /// #VALUE! từng ô (đã khóa lát 265/274, lệch Excel — xem ghi chú
    /// ở testProbeLat292).
    /// Giới hạn đã biết: tràn bị chặn (#SPILL!) chưa xử lý riêng — cửa sổ
    /// vẫn tính theo vùng đã giải, không lan #SPILL!.
    /// Tham chiếu vùng thường một sheet giữ qua LET/LAMBDA/nhánh
    /// IF/IFS/SWITCH/CHOOSE hay tên có công thức là các dạng đó (M7 lát
    /// 306). `eval` trải `.ref` của nhánh IF thành giá trị vô hướng
    /// (ifScalarCond, lát 117) nên nhánh (6) của lift không thấy tham
    /// chiếu — theo nhánh được chọn qua `selectedBranch` rồi đệ quy.
    /// LET/LAMBDA: gán biến/tham số như `letCall`/`lambdaEndpoint` (bộ
    /// đánh giá con mang `env`) nhưng giữ thêm bản đồ vùng-thường của
    /// từng biến — giá trị gán là nhánh trả vùng thì `eval` cũng mất
    /// `.ref`. Tên có công thức là LET/nhánh/lời gọi thì theo công thức
    /// tên qua `context.definedNameExpr` (tên vùng thường / tên bảng đã
    /// có `.ref` ở đường cuối). Hết 8 lớp → nil để đường thường trả lỗi
    /// đúng hợp đồng (điều kiện/khóa lỗi → nil nhờ `selectedBranch`;
    /// gán/đối số lỗi → nil). Chỉ vùng thường một sheet: tràn/3D đã có
    /// nhánh (1)-(5) của lift chạy trước; hằng mảng/hợp nhất/lỗi đối số
    /// không khớp `.ref` nên rơi xuống đường thường như cũ.
    /// M7 lát 309: hàm này là internal (không còn private) để
    /// `letEndpoint`/`lambdaEndpoint`/`offset`/`cellFn` ở Slice2 dùng
    /// chung; tên trần còn tra bản đồ `plainRefs` của ràng buộc thật
    /// (biến LET/LAMBDA giữ vùng qua nhánh IF — `env` chỉ giữ mảng
    /// nên đường cuối `eval` không thấy `.ref`).
    func plainRangeRef(of expr: FormulaExpr, depth: Int = 0, refs: [String: (sheet: String, range: CellRange)] = [:]) -> (sheet: String, range: CellRange)? {
        guard depth < 8 else { return nil }
        // Nhánh được chọn — IF/IFS/SWITCH/CHOOSE đều qua selectedBranch.
        if case .call(let fname, _) = expr, ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()) {
            guard let b = selectedBranch(of: expr) else { return nil }
            return plainRangeRef(of: b, depth: depth + 1, refs: refs)
        }
        // LET — gán từng biến như letCall (giá trị vào env của bộ đánh
        // giá con) + ghi vùng-thường của biến vào refs để thân `.name`
        // theo được cả khi giá trị gán là nhánh (eval mất .ref).
        if case .call(let fname, let fargs) = expr, fname.uppercased() == "LET" {
            guard fargs.count >= 3, fargs.count % 2 == 1 else { return nil }
            var sub = self
            var newRefs = refs
            var i = 0
            while i < fargs.count - 1 {
                guard case .name(let n) = fargs[i] else { return nil }
                let v = sub.eval(fargs[i + 1])
                if case .scalar(let cv) = v, case .error = cv { return nil }
                let key = n.uppercased()
                if let r = sub.plainRangeRef(of: fargs[i + 1], depth: depth + 1, refs: newRefs) {
                    newRefs[key] = r
                    sub.plainRefs[key] = r
                } else {
                    newRefs.removeValue(forKey: key)
                    sub.plainRefs.removeValue(forKey: key)
                }
                sub.env[key] = v
                i += 2
            }
            return sub.plainRangeRef(of: fargs[fargs.count - 1], depth: depth + 1, refs: newRefs)
        }
        // Lời gọi LAMBDA có tên — tokenizer xếp thành `.call` (lát 227)
        // nên chuẩn hoá về `.apply` qua `lambdaCallForm` (Slice2) rồi
        // đệ quy như lời gọi trực tiếp; tên hàm có sẵn không lọt vì
        // `lambdaCallForm` chỉ nhận tên thật sự giữ lambda (tên định
        // nghĩa có công thức là LAMBDA / biến đã gắn giá trị lambda).
        // (M7 lát 307: LamId(IF(...)) trong CSE.)
        if case .call = expr, let f = lambdaCallForm(expr) {
            return plainRangeRef(of: f, depth: depth + 1, refs: refs)
        }
        // Lời gọi LAMBDA — ràng buộc tham số như lambdaEndpoint (giá trị
        // vào env captured + tham số) + ghi vùng-thường của tham số vào
        // refs để thân theo được cả khi đối số là nhánh.
        if case .apply(let callee, let argExprs) = expr {
            guard case .lambda(let params, let body, let captured) = eval(callee) else { return nil }
            guard argExprs.count <= params.count else { return nil }
            var values: [EvalValue] = []
            values.reserveCapacity(argExprs.count)
            var argRefs: [(sheet: String, range: CellRange)?] = []
            argRefs.reserveCapacity(argExprs.count)
            for a in argExprs {
                let v = eval(a)
                if case .scalar(let cv) = v, case .error = cv { return nil }
                values.append(v)
                argRefs.append(plainRangeRef(of: a, depth: depth + 1, refs: refs))
            }
            var sub = self
            sub.lambdaDepth += 1
            sub.env = captured
            let plainParams = params.map { $0.hasSuffix("?") ? String($0.dropLast()) : $0 }
            sub.lambdaParamNames.formUnion(plainParams)
            let padded = values + Array(repeating: EvalValue.omitted, count: params.count - values.count)
            for (p, v) in zip(plainParams, padded) { sub.env[p] = v }
            var newRefs = refs
            let paddedRefs = argRefs + Array(repeating: (sheet: String, range: CellRange)?.none, count: params.count - values.count)
            for (p, r) in zip(plainParams, paddedRefs) {
                if let r = r { newRefs[p] = r } else { newRefs.removeValue(forKey: p) }
            }
            // M7 lát 309: đồng bộ `plainRefs` của bộ đánh giá con với
            // refs (tham số giữ vùng qua nhánh IF) + cắt các ràng buộc
            // của nơi gọi mà thân không thấy (env đã đặt lại bằng
            // captured + tham số) như `applyLambdaValues` cắt các neo.
            for (p, r) in zip(params, paddedRefs) {
                if let r = r { sub.plainRefs[p] = r } else { sub.plainRefs.removeValue(forKey: p) }
            }
            sub.plainRefs = sub.plainRefs.filter { sub.env[$0.key] != nil }
            return sub.plainRangeRef(of: body, depth: depth + 1, refs: newRefs)
        }
        // Tên giữ vùng qua biến LET/tham số LAMBDA (refs) — kiểm trước
        // env vì env có thể chỉ giữ giá trị đã trải (gán = nhánh).
        if case .name(let n) = expr, let r = refs[n.uppercased()] { return r }
        // Tên giữ vùng qua ràng buộc thật (M7 lát 309): biến LET/LAMBDA
        // đã ghi vùng vào `plainRefs` khi gán (letCall/applyLambdaValue)
        // — kiểm sau refs (ràng buộc trong của biểu thức đang theo che
        // ràng buộc ngoài) và trước tên có công thức (biến che tên).
        if case .name(let n) = expr, let r = plainRefs[n.uppercased()] { return r }
        // Tên có công thức là LET/nhánh/lời gọi — theo công thức tên
        // (tên vùng thường / tên bảng không tới đây: đường cuối trả
        // `.ref`); biến LET che tên ngoài nên chỉ theo khi env không có
        // tên; vòng tên → nil nhờ nameStack + chặn depth.
        if case .name(let n) = expr, env[n.uppercased()] == nil,
           let ex = context.definedNameExpr(n) {
            let key = n.uppercased()
            guard !nameStack.contains(key) else { return nil }
            var sub = self
            sub.nameStack.insert(key)
            return sub.plainRangeRef(of: ex, depth: depth + 1, refs: refs)
        }
        if case .qualifiedName(let sh, let n) = expr, env[n.uppercased()] == nil,
           let scope = context.resolveSheet(sh),
           let ex = context.definedNameExpr(scopeSheet: scope, name: n) {
            let key = n.uppercased()
            guard !nameStack.contains(key) else { return nil }
            var sub = self
            sub.nameStack.insert(key)
            return sub.plainRangeRef(of: ex, depth: depth + 1, refs: refs)
        }
        // Cuối: đường thường — vùng trực tiếp / INDIRECT / OFFSET / INDEX /
        // TRIMRANGE / tên vùng / tên bảng / biến LET giữ `.ref` / lời gọi
        // LAMBDA (kể cả qua tên) đều trả `.ref`.
        if case .ref(let sh, let r) = eval(expr) { return (sh, r) }
        return nil
    }

    /// O cua luoi tham chieu xep chong (M7 lat 418): o nguon that, o loi
    /// (vung loi trong hop nhat, vd. giao rong #NULL!), hoac o dem trong
    /// (cot vuot chieu rong vung chua hang).
    enum StackedRefCell {
        case cell(sheet: String, ref: CellReference)
        case error(String)
        case pad
    }

    /// Luoi o nguon cua tham chieu da vung (hop nhat / cau truc nhieu
    /// vung roi) xep chong doc dem .pad toi chieu rong lon nhat — cung
    /// hinh voi luoi gia tri `.areas`. Phan loi vo huong (giao rong, cot
    /// la) thanh mot hang o loi; phan 0 hang (bang khong du lieu) khong
    /// dong nao. nil khi mot phan khong phai tham chieu truy duoc (giu
    /// duong cu). Dung cho ISFORMULA/FORMULATEXT nang theo o trong CSE.
    func stackedRefGrid(of e: FormulaExpr) -> [[StackedRefCell]]? {
        func flatten(_ d: ReferenceDescriptor) -> [(sheet: String, range: CellRange)] {
            switch d {
            case .single(let s, let rg): return [(s, rg)]
            case .multi(let sheets, let rg): return sheets.map { ($0, rg) }
            case .union(let parts): return parts.flatMap(flatten)
            case .spill3D(let windows): return windows
            }
        }
        func areaRows(sheet: String, range: CellRange) -> [[StackedRefCell]] {
            (range.start.row...range.end.row).map { row in
                (range.start.column...range.end.column).map {
                    .cell(sheet: sheet, ref: CellReference(column: $0, row: row))
                }
            }
        }
        func partRows(_ p: FormulaExpr) -> [[StackedRefCell]]? {
            if let d = multiAreaDescriptor(of: p) {
                return flatten(d).flatMap { areaRows(sheet: $0.sheet, range: $0.range) }
            }
            switch eval(p) {
            case .ref(let sh, let r):
                return areaRows(sheet: sh, range: r)
            case .scalar(let cv):
                if case .error(let err) = cv { return [[.error(err)]] }
                // M7 lat 418: phan cau truc 0 hang du lieu danh gia ra
                // o trong vo huong — la vung 0 hang trong luoi xep
                // chong, khong phai phan khong truy duoc.
                if case .empty = cv, case .structuredRef = p { return [] }
                return nil
            case .areas(let rows, _):
                return rows.isEmpty ? [] : nil
            default:
                return nil
            }
        }
        let parts: [FormulaExpr]
        if case .union(let ps) = e { parts = ps } else { parts = [e] }
        var rows: [[StackedRefCell]] = []
        for p in parts {
            guard let pr = partRows(p) else { return nil }
            rows += pr
        }
        let w = rows.map(\.count).max() ?? 0
        guard w > 0, rows.count * w <= Self.maxElementwiseCells else { return nil }
        return rows.map { $0 + Array(repeating: .pad, count: w - $0.count) }
    }

    /// Loi tham chieu vo huong dau tien trong luoi xep chong (M7 lat
    /// 418): phan hop nhat khong phai vung that (giao rong #NULL!,
    /// cot la #REF!) thanh o `.error` trong luoi — phan biet voi o
    /// loi du lieu nam trong vung that (o `.cell`). Ham can mot
    /// mang/vung nguyen ven (GROUPBY/PIVOTBY/TRIMRANGE) lan loi nay
    /// thay vi nhom/cat tren luoi chua hang loi.
    func firstStackedRefError(of e: FormulaExpr) -> String? {
        guard let grid = stackedRefGrid(of: e) else { return nil }
        for row in grid {
            for c in row {
                if case .error(let err) = c { return err }
            }
        }
        return nil
    }

    /// Danh gia doi so duoc tieu thu nhu mot mang nguyen ven (M7 lat
    /// 418): bo neo CSE de INDEX voi chi so mang nang ca luoi thay
    /// vi anh xa theo o CSE dang tinh — HSTACK/MMULT/MDETERM/
    /// MINVERSE doc toan bo doi so, ke ca trong CSE.
    func evalWholeArray(_ e: FormulaExpr) -> EvalValue {
        var sub = self
        sub.arrayOrigin = nil
        return sub.eval(e)
    }

    /// O giao cua `@` tren tran/vung (M7 lat 425, dung chung CELL +
    /// ISREF/ISFORMULA/FORMULATEXT; cung cach giai o giao nhu
    /// TRIMRANGE lat 425 / lat 413): vung mot cot -> hang o cong thuc,
    /// mot hang -> cot o cong thuc, hai chieu -> o cong thuc. O giao
    /// ngoai vung -> nil (duong eval lan #VALUE! nhu Excel).
    func intersectTargetCell(of expr: FormulaExpr) -> (sheet: String, ref: CellReference)? {
        guard case .intersect(let inner) = expr, let anchor = intersectAnchor else { return nil }
        let single: (sheet: String, range: CellRange)?
        if let d = multiAreaDescriptor(of: inner), case .single(let s0, let rg0) = d {
            single = (s0, rg0)
        } else if let sr = try? spillRange(inner) {
            single = (sr.sheet, sr.range)
        } else if let pr = plainRangeRef(of: inner) {
            single = (pr.sheet, pr.range)
        } else { single = nil }
        guard let (sh0, rg) = single else { return nil }
        let target: CellReference
        if rg.start.column == rg.end.column {
            target = CellReference(column: rg.start.column, row: anchor.row)
        } else if rg.start.row == rg.end.row {
            target = CellReference(column: anchor.column, row: rg.start.row)
        } else {
            target = anchor
        }
        guard rg.contains(target) else { return nil }
        return (sh0, target)
    }

    /// Hop nhat ma moi phan deu la tham chieu (M7 lat 425): phan giao
    /// rong tren tran lam eval hop nhat tra loi vo huong #NULL! thay
    /// vi `.areas` nhu giao cau truc (lat 418), nhung hop nhat van la
    /// tham chieu da vung — ISREF TRUE, ISFORMULA/FORMULATEXT #VALUE!
    /// nhu khoa lat 418. Phan khong phai tham chieu (cot la, loi goi
    /// tra gia tri) -> false de loi lan nguyen ven.
    func unionPartsReferenceShaped(_ expr: FormulaExpr) -> Bool {
        guard case .union(let parts) = expr, !parts.isEmpty else { return false }
        for p in parts {
            if referenceDescriptor(of: p) != nil { continue }
            if case .spaceIntersect(let x, let y) = p,
               referenceDescriptor(of: x) != nil, referenceDescriptor(of: y) != nil { continue }
            if (try? spillRange(p)) != nil { continue }
            switch eval(p) {
            case .areas, .ref, .array: continue
            default: return false
            }
        }
        return true
    }

    private func liftIsRefFormula(_ name: String, _ args: [FormulaExpr]) -> EvalValue? {
        guard args.count == 1 else { return nil }
        let isRef = name == "ISREF"
        // Mảng bool ISFORMULA cho một cửa sổ một sheet (dùng chung cho
        // nhánh cửa sổ trực tiếp + neo giữ tràn): ô có công thức → TRUE,
        // ô tràn còn lại không có công thức riêng → FALSE.
        func formulaGrid(sheet: String, anchor: CellReference, rows: [[CellValue]]) -> EvalValue? {
            guard rows.count * (rows.first?.count ?? 0) <= Self.maxElementwiseCells else {
                return .scalar(.error(FormulaErrors.value))
            }
            var out: [[CellValue]] = []
            out.reserveCapacity(rows.count)
            for (i, row) in rows.enumerated() {
                var line: [CellValue] = []
                line.reserveCapacity(row.count)
                for j in row.indices {
                    let ref = CellReference(column: anchor.column + j, row: anchor.row + i)
                    line.append(.bool(context.formulaExpr(sheet: sheet, ref: ref) != nil))
                }
                out.append(line)
            }
            return .array(out)
        }
        // M7 lat 425: `@` tren tran/vung la tham chieu mot o (o giao)
        // — ISREF TRUE, ISFORMULA theo o giao (o neo TRUE, o tran con
        // FALSE). `@` ngoai vung -> eval loi vo huong: ISREF FALSE,
        // ISFORMULA lan loi (nhu giao rong lat 404/411).
        if case .intersect = args[0] {
            if let (sh, target) = intersectTargetCell(of: args[0]) {
                return isRef ? .scalar(.bool(true))
                    : .scalar(.bool(context.formulaExpr(sheet: sh, ref: target) != nil))
            }
            if case .scalar(let cv) = eval(args[0]), case .error(let e) = cv {
                return isRef ? .scalar(.bool(false)) : .scalar(.error(e))
            }
            return nil
        }
        // M7 lát 275: hợp nhất là tham chiếu — ISREF → TRUE, ISFORMULA →
        // #VALUE! (không phải ô đơn, như vùng nhiều ô); thành viên lỗi thì
        // eval trả lỗi vô hướng: ISREF → FALSE (như neo không tràn),
        // ISFORMULA → lan lỗi.
        if case .union = args[0] {
            switch eval(args[0]) {
            case .areas:
                // M7 lat 418: giu #VALUE! ca trong CSE nhu khoa lat
                // 275/305/394 (tham chieu da vung khong phai o don) —
                // nang theo o luoi xep chong da thu va pha 13 khoa
                // lat 305-394; hanh vi Excel that cho ISFORMULA CSE
                // tren hop nhat cau truc dua vao phieu P1 cau 51.
                return isRef ? .scalar(.bool(true)) : .scalar(.error(FormulaErrors.value))
            case .scalar(let cv):
                if case .error(let e) = cv {
                    // M7 lat 425: hop nhat chua giao rong tren tran —
                    // eval tra #NULL! vo huong (giao tran khong ra
                    // `.areas` nhu giao cau truc lat 418) nhung hop
                    // nhat van la tham chieu: ISREF TRUE, ISFORMULA
                    // #VALUE! nhu khoa lat 418.
                    if e == FormulaErrors.null, unionPartsReferenceShaped(args[0]) {
                        return isRef ? .scalar(.bool(true)) : .scalar(.error(FormulaErrors.value))
                    }
                    return isRef ? .scalar(.bool(false)) : .scalar(.error(e))
                }
                return nil
            default:
                return nil
            }
        }
        // M7 lát 313: giao nhau bằng khoảng trắng là tham chiếu — ISREF →
        // TRUE, ISFORMULA → #VALUE! (không phải ô đơn, như vùng nhiều
        // ô); giao 3D nhiều sheet eval ra `.areas` nên đường thường
        // (liftScalar) sẽ nâng theo từng phần tử và trả FALSE sai — chặn
        // ở đây như hợp nhất (lát 275). Thành viên lỗi thì eval trả lỗi
        // vô hướng: ISREF → FALSE, ISFORMULA → lan lỗi. Giao suy về một
        // sheet (eval ra `.ref`) cũng TRUE qua đây, như nhánh (7).
        if case .spaceIntersect = args[0] {
            let v = eval(args[0])
            switch v {
            case .areas, .ref:
                // M7 lát 321: ISFORMULA trên giao trong CSE — giao suy về
                // một sheet (eval ra `.ref`) nâng theo từng ô như vùng
                // thường (lát 305, nhánh (6)): lưới bool theo từng ô của
                // chính vùng giao (có công thức → TRUE). Giao 1 ô trả vô
                // hướng (lặp khắp vùng CSE như mọi vô hướng, lát 303).
                // Ngoài CSE giữ #VALUE! như đã khóa (lát 313/319); giao
                // nhiều cửa sổ (`.areas`) giữ #VALUE! như cửa sổ 3D
                // (lát 304 (e)). ISREF không đổi.
                // M7 lát 411: giao suy về đúng MỘT ô là tham chiếu một ô
                // như mọi tham chiếu một ô (FORMULATEXT đã nhận, ISREF
                // TRUE) — ISFORMULA trả TRUE/FALSE cả ngoài CSE; giao
                // nhiều ô ngoài CSE giữ #VALUE! như lát 321.
                if !isRef, case .ref(let sh, let r) = v, r.start == r.end {
                    return .scalar(.bool(context.formulaExpr(sheet: sh, ref: r.start) != nil))
                }
                if !isRef, arrayOrigin != nil, case .ref(let sh, let r) = v {
                    let nRows = r.end.row - r.start.row + 1
                    let nCols = r.end.column - r.start.column + 1
                    guard nRows > 0, nCols > 0, nRows * nCols <= Self.maxElementwiseCells else {
                        return .scalar(.error(FormulaErrors.value))
                    }
                    var out: [[CellValue]] = []
                    out.reserveCapacity(nRows)
                    for row in r.start.row...r.end.row {
                        var line: [CellValue] = []
                        line.reserveCapacity(nCols)
                        for col in r.start.column...r.end.column {
                            line.append(.bool(context.formulaExpr(sheet: sh, ref: CellReference(column: col, row: row)) != nil))
                        }
                        out.append(line)
                    }
                    return .array(out)
                }
                return isRef ? .scalar(.bool(true)) : .scalar(.error(FormulaErrors.value))
            case .scalar(let cv):
                if case .error(let e) = cv {
                    return isRef ? .scalar(.bool(false)) : .scalar(.error(e))
                }
                return nil
            default:
                return nil
            }
        }
        // M7 lát 396: tham chiếu đa vùng còn lại (tham chiếu cấu trúc
        // nhiều vùng rời, LET/IF giữ đa vùng...) — eval ra `.areas`
        // nhưng không khớp AST hợp nhất/giao ở trên nên trước đây rơi
        // xuống liftScalar nâng từng phần tử (ISREF → FALSE sai).
        // `.areas` chỉ sinh từ tham chiếu (hợp nhất/3D/cấu trúc) nên
        // ISREF → TRUE, ISFORMULA → #VALUE! (không phải ô đơn), như
        // hợp nhất lát 275.
        if case .areas = eval(args[0]) {
            // M7 lat 418: giu #VALUE! ca trong CSE nhu khoa lat
            // 396/305 (xem nhanh hop nhat o tren; P1 cau 51).
            return isRef ? .scalar(.bool(true)) : .scalar(.error(FormulaErrors.value))
        }
        // (1) Cửa sổ một sheet qua các đường đã có (spillWindow theo được
        // tên LAMBDA/OFFSET/INDEX/LET/nhánh IF...).
        if let w = spillWindow(of: args[0]) {
            if isRef { return .scalar(.bool(true)) }
            let sh = w.sheet, r = w.range
            let nRows = r.end.row - r.start.row + 1
            let nCols = r.end.column - r.start.column + 1
            guard nRows > 0, nCols > 0, nRows * nCols <= Self.maxElementwiseCells else {
                return .scalar(.error(FormulaErrors.value))
            }
            var out: [[CellValue]] = []
            out.reserveCapacity(nRows)
            for row in r.start.row...r.end.row {
                var line: [CellValue] = []
                line.reserveCapacity(nCols)
                for col in r.start.column...r.end.column {
                    let ref = CellReference(column: col, row: row)
                    line.append(.bool(context.formulaExpr(sheet: sh, ref: ref) != nil))
                }
                out.append(line)
            }
            return .array(out)
        }
        // (2) Cửa sổ tràn 3D đã dịch/chọn: ISREF → TRUE; ISFORMULA → #VALUE!.
        if threeDSpillWindows(of: args[0]) != nil {
            return isRef ? .scalar(.bool(true)) : .scalar(.error(FormulaErrors.value))
        }
        // (3) Tràn 3D trực tiếp — cả hai dạng parser: `S1:S3!A1#` là
        // rangeOp(cell S1, spill(cell S3!A1)), `'S1:S3'!A1#` là
        // `.spill(.range3D)` (kể cả qua LET/INDIRECT/CHOOSE/IF giữ tràn).
        // Chỉ là tham chiếu khi tràn thật sự tính được — neo không tràn
        // hoặc bị chặn thì lỗi lan như đường thường.
        if threeDSpillAnchors(of: args[0]) != nil {
            switch eval(args[0]) {
            case .array, .areas:
                return isRef ? .scalar(.bool(true)) : .scalar(.error(FormulaErrors.value))
            case .scalar(let cv):
                if case .error(let e) = cv {
                    return isRef ? .scalar(.bool(false)) : .scalar(.error(e))
                }
                return nil
            default:
                return nil
            }
        }
        // (4) Biến LET/LAMBDA hay tên giữ tràn trực tiếp: spillWindow
        // không theo `.spill` khi gán (chỉ ghi neo) nên lấy neo qua
        // branchSpillAnchor rồi tính lưới tràn từ ô neo. Neo phải thật sự
        // tràn (có công thức tại neo) — nếu không, rơi xuống đường thường
        // để trả lỗi đúng hợp đồng (vd. Z99# → #VALUE!).
        if let a = branchSpillAnchor(of: args[0]),
           context.formulaExpr(sheet: a.sheet, ref: a.anchor) != nil {
            if isRef { return .scalar(.bool(true)) }
            switch spillValue(.cell(sheet: a.sheet, ref: a.anchor)) {
            case .array(let rows):
                return formulaGrid(sheet: a.sheet, anchor: a.anchor, rows: rows)
            case .scalar(let cv):
                if case .error(let e) = cv { return .scalar(.error(e)) }
                return nil
            default:
                return nil
            }
        }
        // (5) Tràn trực tiếp `A1#` (spillWindow không có nhánh `.spill`).
        if case .spill(let inner) = args[0] {
            // Tràn 3D viết trực tiếp — chỉ tới đây khi threeDSpillAnchors
            // nil (vd. đảo thứ tự sheet → #REF!): lỗi lan như spillValue.
            if case .range3D = inner {
                switch spillValue(inner) {
                case .array:
                    return isRef ? .scalar(.bool(true)) : .scalar(.error(FormulaErrors.value))
                case .scalar(let cv):
                    if case .error(let e) = cv {
                        return isRef ? .scalar(.bool(false)) : .scalar(.error(e))
                    }
                    return nil
                default:
                    return nil
                }
            }
            switch spillValue(inner) {
            case .array(let rows):
                if isRef { return .scalar(.bool(true)) }
                // Lưới tràn bắt đầu tại neo: ô neo có công thức → TRUE,
                // các ô tràn còn lại không có công thức riêng → FALSE.
                guard case .ref(let sh, let r) = eval(inner), r.start == r.end else {
                    return .scalar(.error(FormulaErrors.value))
                }
                return formulaGrid(sheet: sh, anchor: r.start, rows: rows)
            case .scalar(let cv):
                if case .error(let e) = cv {
                    return isRef ? .scalar(.bool(false)) : .scalar(.error(e))
                }
                return nil
            default:
                return nil
            }
        }
        // (6) Vùng thường một sheet trong CSE (M7 lát 305, chỉ ISFORMULA —
        // ISREF không cần: đường thường đã trả TRUE cho `.ref`): Excel/LO
        // đánh giá theo từng ô (đo trực tiếp bằng LibreOffice 24.2,
        // probe_lat304b_lo.py: ISFORMULA(A1:A3) = [TRUE,FALSE,TRUE]) nên
        // trả lưới bool theo từng ô để phân phối CSE như mọi kết quả mảng
        // (lát 303). Chỉ trong CSE (arrayOrigin != nil): ngoài CSE → nil
        // để đường thường giữ #VALUE! như đã khóa (lát 265). Vùng 3D /
        // hợp nhất / hằng mảng không tới đây (eval không trả `.ref` một
        // sheet); ô đơn cũng không (đường thường đã đúng, vô hướng lặp).
        // Lỗi trong đối số (sheet không tồn tại → #REF!) không khớp `.ref`
        // nên rơi xuống đường thường, lan nguyên vẹn. M7 lát 306: theo
        // vùng qua LET/LAMBDA/nhánh/tên bằng `plainRangeRef` thay vì
        // `eval` thẳng (nhánh IF làm mất `.ref`).
        if !isRef, arrayOrigin != nil, let (sh, r) = plainRangeRef(of: args[0]), r.start != r.end {
            let nRows = r.end.row - r.start.row + 1
            let nCols = r.end.column - r.start.column + 1
            guard nRows > 0, nCols > 0, nRows * nCols <= Self.maxElementwiseCells else {
                return .scalar(.error(FormulaErrors.value))
            }
            var out: [[CellValue]] = []
            out.reserveCapacity(nRows)
            for row in r.start.row...r.end.row {
                var line: [CellValue] = []
                line.reserveCapacity(nCols)
                for col in r.start.column...r.end.column {
                    line.append(.bool(context.formulaExpr(sheet: sh, ref: CellReference(column: col, row: row)) != nil))
                }
                out.append(line)
            }
            return .array(out)
        }
        // (7) Vùng thường một sheet qua LET/LAMBDA/nhánh/tên — CHỈ ISREF
        // (M7 lát 308; ISFORMULA đã có nhánh (6)): `eval` của nhánh
        // IF/IFS/SWITCH/CHOOSE trải `.ref` thành `.array` (`ifScalarCond`,
        // lát 117 — đúng cho IF đứng một mình để tràn) nên đường thường
        // của ISREF không thấy `.ref`, kể cả nhánh IF trực tiếp không qua
        // LAMBDA (`ISREF(IF(TRUE,A1:A3,B1:B3))` cũng FALSE — probe đỏ) và
        // thân LAMBDA là nhánh IF (`LamIf(A1:A3)`). Theo vùng tĩnh bằng
        // `plainRangeRef` như nhánh (6): điều kiện/khóa/lỗi đã được
        // `selectedBranch` đánh giá thật nên không đoán sai (nhánh không
        // else / nhánh vô hướng / nhánh lỗi sheet → nil → đường thường
        // trả FALSE như đã khóa); ô đơn cũng TRUE (đường thường chỉ đúng
        // khi `eval` trả `.ref` thẳng, nhánh IF làm mất cả ô đơn). Trả vô
        // hướng TRUE — trong CSE lặp từng ô như mọi vô hướng (lát 303);
        // ngoài CSE cũng TRUE như Excel. Chỉ chạy khi các nhánh (1)–(5)
        // đã trượt (tràn/hợp nhất/3D giữ đường riêng).
        if isRef, plainRangeRef(of: args[0]) != nil {
            return .scalar(.bool(true))
        }
        // (8) M7 lát 324: tham chiếu đa vùng bọc trong LET/IF/CHOOSE/tên/
        // lời gọi LAMBDA (giao nhau với tràn 3D, hợp nhất chứa 3D, vùng
        // 3D thường — eval ra `.areas`/`.ref` nhưng các nhánh (1)–(7)
        // không theo được vì chúng chỉ nhìn tràn/tràn 3D/vùng thường
        // một sheet): mô tả qua `multiAreaDescriptor` (theo được LET/
        // LAMBDA qua `descriptorRefs`, như ROWS ở lát 322). Là tham
        // chiếu nên ISREF → TRUE — kể cả vùng 3D thường `S1:S3!A2:B3`
        // (trước đây `liftScalar` trải `.areas` thành từng phần tử nên
        // trả FALSE sai, chênh Excel). ISFORMULA → #VALUE! khi nhiều
        // vùng (như giao trực tiếp, lát 313/321); suy về một sheet
        // trong CSE → lưới bool theo từng ô (như nhánh giao, lát 321);
        // ô đơn → nil để đường thường trả bool đúng hợp đồng. Lỗi vô
        // hướng lan như nhánh giao trực tiếp. Đặt cuối để không đổi
        // hành vi các nhánh trước (tràn trực tiếp, hợp nhất trần, vùng
        // thường đã có đường riêng).
        if let desc = multiAreaDescriptor(of: args[0]) {
            switch eval(args[0]) {
            case .areas:
                return isRef ? .scalar(.bool(true)) : .scalar(.error(FormulaErrors.value))
            case .array:
                // M7 lát 324: nhánh IF/IFS/SWITCH/CHOOSE trải kết quả
                // giao/hợp nhất/3D (`.areas`) thành lưới thường (`.array`,
                // `ifScalarCond` lát 117) nên `eval` mất dấu tham chiếu,
                // nhưng mô tả vẫn còn qua `selectedBranch` — là tham
                // chiếu nên ISREF → TRUE; ISFORMULA → #VALUE! khi nhiều
                // vùng; suy về một sheet → nil để đường thường giữ hành
                // vi IF-trải hiện tại (nhánh (6) đã lo CSE).
                if isRef { return .scalar(.bool(true)) }
                if case .single = desc { return nil }
                return .scalar(.error(FormulaErrors.value))
            case .ref(let sh, let r):
                if !isRef, arrayOrigin != nil, r.start != r.end {
                    let nRows = r.end.row - r.start.row + 1
                    let nCols = r.end.column - r.start.column + 1
                    guard nRows > 0, nCols > 0, nRows * nCols <= Self.maxElementwiseCells else {
                        return .scalar(.error(FormulaErrors.value))
                    }
                    var out: [[CellValue]] = []
                    out.reserveCapacity(nRows)
                    for row in r.start.row...r.end.row {
                        var line: [CellValue] = []
                        line.reserveCapacity(nCols)
                        for col in r.start.column...r.end.column {
                            line.append(.bool(context.formulaExpr(sheet: sh, ref: CellReference(column: col, row: row)) != nil))
                        }
                        out.append(line)
                    }
                    return .array(out)
                }
                if isRef { return .scalar(.bool(true)) }
                return nil
            case .scalar(let cv):
                if case .error(let e) = cv {
                    return isRef ? .scalar(.bool(false)) : .scalar(.error(e))
                }
                return nil
            default:
                return nil
            }
        }
        return nil
    }

    /// FORMULATEXT trên cửa sổ tràn (M7 lát 265): nâng theo từng ô như
    /// Excel 365 — MS Support: range → giá trị ô góc trên-trái; Exceljet:
    /// 365 tràn từng ô; ô không chứa công thức → #N/A. Gương liftIsRefFormula
    /// (lát 247): (1) cửa sổ một sheet qua spillWindow (tên LAMBDA / OFFSET /
    /// INDEX / LET / nhánh IF...), (2) cửa sổ 3D đã dịch/chọn → #VALUE!,
    /// (3) neo tràn 3D trực tiếp → #VALUE! (lỗi lan nguyên vẹn), (4) biến
    /// LET/LAMBDA giữ tràn trực tiếp qua branchSpillAnchor, (5) tràn trực
    /// tiếp `A1#`. Không phải cửa sổ → nil để đường thường xử lý (ô đơn →
    /// chuỗi công thức; vùng thường/mảng hằng ngoài CSE → #VALUE! như đã khóa;
    /// vùng thường nhiều ô TRONG CSE nâng theo từng ô, lát 305).
    /// Trong ô CSE (M7 lát 304): lift VẪN CHẠY như liftIsRefFormula —
    /// mảng chuỗi trả về phân phối theo từng ô CSE (neo → chuỗi công thức,
    /// ô tràn còn lại → #N/A); lỗi vô hướng lặp khắp vùng.
    private func liftFormulaText(_ args: [FormulaExpr]) -> EvalValue? {
        guard args.count == 1 else { return nil }
        // Chuỗi công thức hiển thị của một ô (lược tiền tố _xlfn./_xlws.
        // chỉ có trong tệp XLSX, như formulaText); ô không có công thức → #N/A.
        func textOf(sheet: String, ref: CellReference) -> CellValue {
            guard let f = context.formulaText(sheet: sheet, ref: ref) else {
                return .error(FormulaErrors.na)
            }
            return .string(f.replacingOccurrences(of: "_xlfn.", with: "", options: .caseInsensitive)
                .replacingOccurrences(of: "_xlws.", with: "", options: .caseInsensitive))
        }
        // Lưới chuỗi công thức cho một cửa sổ một sheet từ ô neo.
        func textGrid(sheet: String, anchor: CellReference, rows: [[CellValue]]) -> EvalValue? {
            guard rows.count * (rows.first?.count ?? 0) <= Self.maxElementwiseCells else {
                return .scalar(.error(FormulaErrors.value))
            }
            var out: [[CellValue]] = []
            out.reserveCapacity(rows.count)
            for (i, row) in rows.enumerated() {
                var line: [CellValue] = []
                line.reserveCapacity(row.count)
                for j in row.indices {
                    line.append(textOf(sheet: sheet, ref: CellReference(column: anchor.column + j, row: anchor.row + i)))
                }
                out.append(line)
            }
            return .array(out)
        }
        // M7 lat 425: `@` tren tran/vung — FORMULATEXT cua o giao
        // (chuoi cong thuc neu o giao la o neo, #N/A neu o tran con);
        // `@` ngoai vung lan loi vo huong nhu duong thuong.
        if case .intersect = args[0] {
            if let (sh, target) = intersectTargetCell(of: args[0]) {
                return .scalar(textOf(sheet: sh, ref: target))
            }
            if case .scalar(let cv) = eval(args[0]), case .error(let e) = cv {
                return .scalar(.error(e))
            }
            return nil
        }
        // M7 lat 425: hop nhat — #VALUE! (da vung, khoa lat 325/418);
        // hop nhat chua giao rong tren tran eval tra #NULL! vo huong
        // nhung van #VALUE! nhu giao cau truc lat 418 (xem
        // liftIsRefFormula); loi khac lan nguyen ven.
        if case .union = args[0] {
            switch eval(args[0]) {
            case .areas:
                return .scalar(.error(FormulaErrors.value))
            case .scalar(let cv):
                if case .error(let e) = cv {
                    if e == FormulaErrors.null, unionPartsReferenceShaped(args[0]) {
                        return .scalar(.error(FormulaErrors.value))
                    }
                    return .scalar(.error(e))
                }
                return nil
            default:
                return nil
            }
        }
        // (1) Cửa sổ một sheet qua các đường đã có.
        if let w = spillWindow(of: args[0]) {
            let sh = w.sheet, r = w.range
            let nRows = r.end.row - r.start.row + 1
            let nCols = r.end.column - r.start.column + 1
            guard nRows > 0, nCols > 0, nRows * nCols <= Self.maxElementwiseCells else {
                return .scalar(.error(FormulaErrors.value))
            }
            var out: [[CellValue]] = []
            out.reserveCapacity(nRows)
            for row in r.start.row...r.end.row {
                var line: [CellValue] = []
                line.reserveCapacity(nCols)
                for col in r.start.column...r.end.column {
                    line.append(textOf(sheet: sh, ref: CellReference(column: col, row: row)))
                }
                out.append(line)
            }
            return .array(out)
        }
        // M7 lat 418: tham chieu da vung trong CSE giu #VALUE! nhu
        // khoa lat 325/383/394 (nang theo o luoi xep chong da thu va
        // pha khoa cu; hanh vi Excel that dua vao phieu P1 cau 52) —
        // roi xuong duong thuong ben duoi.
        // (2) Cửa sổ tràn 3D đã dịch/chọn → #VALUE! (như ISFORMULA lát 247).
        if threeDSpillWindows(of: args[0]) != nil {
            return .scalar(.error(FormulaErrors.value))
        }
        // (3) Tràn 3D trực tiếp — chỉ tới đây khi threeDSpillWindows nil.
        if threeDSpillAnchors(of: args[0]) != nil {
            switch eval(args[0]) {
            case .array, .areas:
                return .scalar(.error(FormulaErrors.value))
            case .scalar(let cv):
                if case .error(let e) = cv { return .scalar(.error(e)) }
                return nil
            default:
                return nil
            }
        }
        // (4) Biến LET/LAMBDA hay tên giữ tràn trực tiếp: spillWindow không
        // theo `.spill` khi gán (chỉ ghi neo) nên lấy neo qua
        // branchSpillAnchor rồi tính lưới tràn từ ô neo. Neo phải thật sự
        // tràn (có công thức tại neo) — nếu không, rơi xuống đường thường
        // để trả lỗi đúng hợp đồng (vd. Z99# → #VALUE!).
        if let a = branchSpillAnchor(of: args[0]),
           context.formulaExpr(sheet: a.sheet, ref: a.anchor) != nil {
            switch spillValue(.cell(sheet: a.sheet, ref: a.anchor)) {
            case .array(let rows):
                return textGrid(sheet: a.sheet, anchor: a.anchor, rows: rows)
            case .scalar(let cv):
                if case .error(let e) = cv { return .scalar(.error(e)) }
                return nil
            default:
                return nil
            }
        }
        // (5) Tràn trực tiếp `A1#` (spillWindow không có nhánh `.spill`).
        if case .spill(let inner) = args[0] {
            // Tràn 3D viết trực tiếp — chỉ tới đây khi threeDSpillAnchors
            // nil (vd. đảo thứ tự sheet → #REF!): lỗi lan như spillValue.
            if case .range3D = inner {
                switch spillValue(inner) {
                case .array:
                    return .scalar(.error(FormulaErrors.value))
                case .scalar(let cv):
                    if case .error(let e) = cv { return .scalar(.error(e)) }
                    return nil
                default:
                    return nil
                }
            }
            switch spillValue(inner) {
            case .array(let rows):
                guard case .ref(let sh, let r) = eval(inner), r.start == r.end else {
                    return .scalar(.error(FormulaErrors.value))
                }
                return textGrid(sheet: sh, anchor: r.start, rows: rows)
            case .scalar(let cv):
                if case .error(let e) = cv { return .scalar(.error(e)) }
                return nil
            default:
                return nil
            }
        }
        // (6) Vùng thường một sheet trong CSE (M7 lát 305): như
        // liftIsRefFormula — Excel/LO đánh giá theo từng ô (đo trực tiếp
        // bằng LibreOffice 24.2, probe_lat304b_lo.py: FORMULATEXT(A1:A3)
        // = ["=1+1",#N/A,"=\"t\"&\"x\""]) nên trả lưới chuỗi công thức theo
        // từng ô (không công thức → #N/A) để phân phối CSE như mọi kết quả
        // mảng (lát 303). Chỉ trong CSE: ngoài CSE → nil để đường thường
        // giữ #VALUE! như đã khóa (lát 265). Ô đơn không qua đây (đường
        // thường đã đúng); vùng 3D/hợp nhất/hằng mảng/lỗi đối số không khớp
        // `.ref` nên rơi xuống đường thường như cũ. M7 lát 306: theo vùng
        // qua LET/LAMBDA/nhánh/tên bằng `plainRangeRef` thay vì `eval`
        // thẳng (nhánh IF làm mất `.ref`).
        if arrayOrigin != nil, let (sh, r) = plainRangeRef(of: args[0]), r.start != r.end {
            let nRows = r.end.row - r.start.row + 1
            let nCols = r.end.column - r.start.column + 1
            guard nRows > 0, nCols > 0, nRows * nCols <= Self.maxElementwiseCells else {
                return .scalar(.error(FormulaErrors.value))
            }
            var out: [[CellValue]] = []
            out.reserveCapacity(nRows)
            for row in r.start.row...r.end.row {
                var line: [CellValue] = []
                line.reserveCapacity(nCols)
                for col in r.start.column...r.end.column {
                    line.append(textOf(sheet: sh, ref: CellReference(column: col, row: row)))
                }
                out.append(line)
            }
            return .array(out)
        }
        return nil
    }

    /// Họ IS* (+ N/T/ERROR.TYPE) trên vùng thường trong CSE (M7 lát 310):
    /// gương nhánh (6) của `liftIsRefFormula` — chỉ trong CSE
    /// (`arrayOrigin != nil`), vùng thường một sheet qua `plainRangeRef`
    /// (trực tiếp / LET / LAMBDA / nhánh / tên, lát 306–309) thì tính
    /// theo từng ô rồi trả lưới để phân phối CSE như mọi kết quả mảng
    /// (lát 303). Cần thiết vì đường vô hướng `info()` nuốt lỗi #N/A
    /// của ô CSE vượt vùng (lát 70) thành FALSE — vùng CSE lớn hơn vùng
    /// đối số phải #N/A ở ô vượt, còn đường `scalar()` ánh xạ từng ô
    /// (lát 41) làm các ô trong vùng đúng sẵn nên probe chỉ đỏ đúng ca
    /// đó. Ô đơn không qua đây (đường thường đã đúng, vô hướng lặp khắp
    /// vùng — lát 303). Tràn/hợp nhất/3D không khớp `plainRangeRef`
    /// (plainRefs chỉ ghi khi không có neo tràn nào — lát 309) nên giữ
    /// đường cũ, bảo vệ spill trong CSE (lát 95: ISNA(#N/A) trong tràn
    /// vẫn TRUE). Ngoài CSE → nil để giữ giao ngầm cũ. Mỗi ô tính qua
    /// `callScalar` với giá trị chữ như `liftScalar` (lát 95) nên ngữ
    /// nghĩa từng ô — kể cả ISEVEN/ISODD ném #VALUE! trên chuỗi, N/T
    /// lan lỗi — giữ nguyên đường vô hướng.
    private func liftIsFamilyPlainRange(_ name: String, _ args: [FormulaExpr]) -> EvalValue? {
        guard args.count == 1, arrayOrigin != nil,
              ["ISBLANK", "ISNUMBER", "ISTEXT", "ISLOGICAL", "ISERROR", "ISERR", "ISNA",
               "ISEVEN", "ISODD", "ISNONTEXT", "ISTHAIDIGIT", "N", "T", "ERROR.TYPE"].contains(name)
        else { return nil }
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .empty: return .empty
            case .error(let e): return .error(e)
            }
        }
        func gridResult(_ rows: [[CellValue]]) -> EvalValue? {
            let nRows = rows.count
            let nCols = rows.first?.count ?? 0
            guard nRows > 0, nCols > 0 else { return nil }
            guard nRows * nCols <= Self.maxElementwiseCells else {
                return .scalar(.error(FormulaErrors.value))
            }
            return .array(rows.map { line in line.map { callScalar(name, [literal($0)]) } })
        }
        if let (sh, r) = plainRangeRef(of: args[0]), r.start != r.end {
            var nRows = r.end.row - r.start.row + 1
            var nCols = r.end.column - r.start.column + 1
            guard nRows > 0, nCols > 0 else {
                return .scalar(.error(FormulaErrors.value))
            }
            if nRows * nCols > Self.maxElementwiseCells {
                // M7 lat 427: vung cham canh sheet (toan cot B:B =
                // 1048576 o, toan hang 12:12) vuot tran luoi — CSE
                // danh gia theo tung o nen luoi chi can phan tu toi
                // o CSE dang tinh (do lech tu goc vung CSE); o CSE
                // sau vung dung doc o trong that (ISNUMBER = FALSE)
                // nhu Excel, khong #VALUE! ca luoi. Do lech vuot
                // tran thi giu #VALUE! nhu cu.
                guard let pos = position, let origin = arrayOrigin else {
                    return .scalar(.error(FormulaErrors.value))
                }
                nRows = min(nRows, pos.row - origin.row + 1)
                nCols = min(nCols, pos.column - origin.column + 1)
                guard nRows > 0, nCols > 0, nRows * nCols <= Self.maxElementwiseCells else {
                    return .scalar(.error(FormulaErrors.value))
                }
            }
            var rows: [[CellValue]] = []
            rows.reserveCapacity(nRows)
            for row in r.start.row...(r.start.row + nRows - 1) {
                var line: [CellValue] = []
                line.reserveCapacity(nCols)
                for col in r.start.column...(r.start.column + nCols - 1) {
                    line.append(valueAt(sheet: sh, ref: CellReference(column: col, row: row)))
                }
                rows.append(line)
            }
            return gridResult(rows)
        }
        // M7 lát 394: đối số là hợp nhất thường/tràn (`.areas`
        // plain3D=false, không phải giao có nguồn tràn) trong CSE —
        // cùng lý do như vùng thường ở trên: đường vô hướng nuốt #N/A
        // của ô CSE vượt lưới thành FALSE/0, trong khi Excel đệm #N/A
        // cho ô vượt kết quả mảng (lát 310 đã sửa cho vùng thường, hợp
        // nhất còn sót: ISTHAIDIGIT((A1:A2,B1:B2)) trong CSE 5 ô cho
        // FALSE ở ô thứ 5 thay vì #N/A). Trả lưới theo từng phần tử
        // để phân phối CSE đệm/phát như mọi kết quả mảng; phần tử
        // trong lưới giữ nguyên ngữ nghĩa callScalar (ISNA(#N/A trong
        // lưới) vẫn TRUE như lát 95). Lưới 1x1 giữ đường cũ (vô hướng
        // lặp khắp vùng, lát 303); `.array` (cửa sổ tràn) không qua
        // đây. Đối số giao có nguồn tràn 3D và 3D thường giữ đường cũ
        // (ô vượt lưới nhận #N/A làm giá trị rồi IS* tính trên đó —
        // khóa lát 326/358, chờ Excel thật xác nhận qua #11).
        if case .areas(let rows, false) = eval(args[0]),
           !isSpillIntersectDerived(args[0]),
           !(rows.count == 1 && (rows.first?.count ?? 0) == 1) {
            return gridResult(rows)
        }
        return nil
    }

    /// ADDRESS — hàng (đối số 1) và cột (đối số 2) là mảng/vùng/tràn nhiều
    /// ô thì nâng theo từng phần tử (Excel 365; M7 lát 183): ADDRESS({1,2},1)
    /// = {"$A$1","$A$2"}, ADDRESS(1,{1,2}) = {"$A$1","$B$1"},
    /// ADDRESS(A1:A2,1) = {"$A$1","$A$3"} (vùng lấy giá trị từng ô).
    /// Hai lưới phát theo quy tắc broadcast của liftProb (lát 181): cùng
    /// hình → từng phần tử, một chiều 1 → phát theo chiều còn lại, lệch
    /// hình không phát được → #VALUE! toàn bộ (LO đối chứng lát 183 ca
    /// 24/25: ADDRESS({1,2},{1,2}) = {"$A$1","$B$2"} 1x2). Các đối số còn
    /// lại (abs_num/a1/sheet_text) giữ vô hướng như đường cũ. Vùng làm đối
    /// số lấy giá trị từng ô (LO trả #VALUE! ở ca 26/27 — khác biệt đã biết
    /// của oracle, engine theo Excel: vùng nâng như mảng). Trong ô CSE →
    /// nil (đường cũ ánh xạ từng ô qua nm()); sai số lượng đối số → nil;
    /// vượt maxElementwiseCells → #VALUE!; lỗi ở ô hàng/cột chỉ lan cho ô
    /// đó (địa chỉ 0/vượt bảng → #VALUE! từng ô).
    private func liftAddress(_ args: [FormulaExpr]) -> EvalValue? {
        if arrayOrigin != nil { return nil }
        guard (2...5).contains(args.count) else { return nil }
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .empty: return .empty
            case .error(let e): return .error(e)
            }
        }
        var grids: [[[CellValue]]?] = Array(repeating: nil, count: args.count)
        var rows = 1, cols = 1
        var anyGrid = false
        for k in 0..<2 {
            let v = eval(args[k])
            switch v {
            case .lambda, .omitted:
                return nil
            // M7 lát 383: hợp nhất trần (`.areas` plain3D=false) nâng
            // như `.array` — cùng đường VALUE/IFERROR (lát 374) và
            // liftScalar (lát 377); trước đây mọi `.areas` đều
            // #VALUE! cả lần gọi nên ADDRESS((S1:S3!A1#,S1:S3!B1#),1)
            // hỏng toàn bộ. 3D thường (plain3D) giữ #VALUE! như lát
            // 377, trừ giao có nguồn tràn 3D thu gọn (lát 326).
            case .areas(_, true) where !isSpillIntersectDerived(args[k]):
                return .scalar(.error(FormulaErrors.value))
            case .array(let r), .areas(let r, _):
                guard !r.isEmpty, !(r.first?.isEmpty ?? true) else {
                    return .scalar(.error(FormulaErrors.value))
                }
                let gr = r.count, gc = r.first?.count ?? 0
                if gr == 1, gc == 1 { break }
                if (gr != 1 && gr != rows && rows != 1)
                    || (gc != 1 && gc != cols && cols != 1) {
                    return .scalar(.error(FormulaErrors.value))
                }
                rows = max(rows, gr); cols = max(cols, gc)
                grids[k] = r
                anyGrid = true
            case .ref:
                guard let g = materialize(v) else {
                    return .scalar(.error(FormulaErrors.value))
                }
                let gr = g.count, gc = g.first?.count ?? 0
                if gr == 1, gc == 1 { break }
                if (gr != 1 && gr != rows && rows != 1)
                    || (gc != 1 && gc != cols && cols != 1) {
                    return .scalar(.error(FormulaErrors.value))
                }
                rows = max(rows, gr); cols = max(cols, gc)
                grids[k] = g
                anyGrid = true
            case .scalar(let cv):
                if case .error = cv { return .scalar(cv) }
            }
        }
        guard anyGrid else { return nil }
        guard rows * cols <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.value))
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                var elementArgs = args
                for (idx, g) in grids.enumerated() where g != nil {
                    let gr = g!.count, gc = g!.first?.count ?? 0
                    elementArgs[idx] = literal(g![gr == 1 ? 0 : i][gc == 1 ? 0 : j])
                }
                line.append(callScalar("ADDRESS", elementArgs))
            }
            out.append(line)
        }
        return .array(out)
    }

    /// Lưới giá trị của một đối số loại_thông_tin (CELL/INFO) khi nó là
    /// mảng/vùng nhiều ô: `.none` = vô hướng, vùng 1 ô, mảng 1x1, lambda,
    /// bỏ trống hoặc 3D thường (để đường cũ xử lý — scalar() đã ép
    /// 1x1/CSE và trả #VALUE! cho 3D thường; hợp nhất trần là lưới từ
    /// lát 383); `.some(nil)` = vượt
    /// maxElementwiseCells → #VALUE! cho cả lần gọi; còn lại là lưới.
    private func infoTypeGrid(_ expr: FormulaExpr) -> [[CellValue]]?? {
        let v = eval(expr)
        switch v {
        case .scalar, .lambda, .omitted:
            return .some(nil)
        // M7 lát 383: hợp nhất trần (`.areas` plain3D=false) là lưới
        // như `.array` — INFO/CELL trên hợp nhất tràn nâng theo từng
        // phần tử như Excel 365; trước đây `.areas` rơi về đường vô
        // hướng nên INFO((S1:S3!E1#,S1:S3!E1#)) -> #VALUE!. 3D thường
        // (plain3D) giữ đường vô hướng như lát 377, trừ giao có nguồn
        // tràn 3D thu gọn (lát 326).
        case .areas(_, true) where !isSpillIntersectDerived(expr):
            return .some(nil)
        case .array(let rows), .areas(let rows, _):
            guard !rows.isEmpty, !(rows.first?.isEmpty ?? true) else { return nil }
            guard !(rows.count == 1 && (rows.first?.count ?? 0) == 1) else { return .some(nil) }
            guard rows.reduce(0, { $0 + $1.count }) <= Self.maxElementwiseCells else { return nil }
            return .some(rows)
        case .ref:
            guard let g = materialize(v) else { return nil }
            guard !(g.count == 1 && (g.first?.count ?? 0) == 1) else { return .some(nil) }
            return .some(g)
        }
    }

    /// CELL — loại_thông_tin (đối số 1) là mảng/vùng/tràn nhiều ô thì nâng
    /// theo từng phần tử (Excel 365; M7 lát 184): CELL({"row","col"},A1)
    /// = {1,1}, CELL({"row";"col"},B2) = {2;2}, CELL(D1:D2,A1) = {1;1}
    /// (vùng lấy giá trị từng ô). Tham chiếu (đối số 2) giữ nguyên cho mọi
    /// phần tử và vẫn lấy ô góc trên-trái như đường cũ; tham chiếu tràn
    /// (D1#) lấy ô neo (xem cellFn). Trong ô CSE → nil (đường cũ ánh xạ
    /// từng ô qua scalar()); sai số lượng đối số → nil; vượt
    /// maxElementwiseCells → #VALUE!; lỗi ở ô loại chỉ lan cho ô đó
    /// ("nosuch" → #VALUE! từng ô).
    private func liftCell(_ args: [FormulaExpr]) -> EvalValue? {
        if arrayOrigin != nil { return nil }
        guard (1...2).contains(args.count) else { return nil }
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .empty: return .empty
            case .error(let e): return .error(e)
            }
        }
        guard let gridOpt = infoTypeGrid(args[0]) else {
            return .scalar(.error(FormulaErrors.value))
        }
        guard let grid = gridOpt else { return nil }
        return .array(grid.map { line in
            line.map { elem in
                var elementArgs = [literal(elem)]
                if args.count == 2 { elementArgs.append(args[1]) }
                return callScalar("CELL", elementArgs)
            }
        })
    }

    /// INFO — loại_thông_tin là mảng/vùng/tràn nhiều ô thì nâng theo từng
    /// phần tử (Excel 365; M7 lát 184): INFO({"release","system"}) =
    /// {"16.0","mac"}, INFO({"numfile","recalc"}) = {2,"Automatic"},
    /// INFO(D3:D4) = {"16.0";2}. Trong ô CSE → nil (đường cũ ánh xạ từng
    /// ô qua scalar()); sai số lượng đối số → nil; vượt
    /// maxElementwiseCells → #VALUE!; lỗi ở ô loại chỉ lan cho ô đó.
    private func liftInfo(_ args: [FormulaExpr]) -> EvalValue? {
        if arrayOrigin != nil { return nil }
        guard args.count == 1 else { return nil }
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .empty: return .empty
            case .error(let e): return .error(e)
            }
        }
        guard let gridOpt = infoTypeGrid(args[0]) else {
            return .scalar(.error(FormulaErrors.value))
        }
        guard let grid = gridOpt else { return nil }
        return .array(grid.map { line in
            line.map { elem in callScalar("INFO", [literal(elem)]) }
        })
    }

    /// SHEET — đối số là mảng hằng/kết quả hàm nhiều ô thì nâng theo từng
    /// phần tử (Excel 365; M7 lát 184): SHEET({"Data","Cases"}) = {1,2}.
    /// Vùng tham chiếu KHÔNG nâng (SHEET(A1:B2) = số sheet của vùng đó,
    /// đường cũ); tham chiếu tràn (D1# / biến LET giữ tràn) là một tham
    /// chiếu → số sheet của neo (đường cũ trong sheetFn xử lý). Mảng 1x1
    /// để đường cũ xử lý (ép về phần tử duy nhất). Trong ô CSE → nil
    /// (đường cũ ánh xạ từng ô qua scalar()); không đối số → nil; vượt
    /// maxElementwiseCells → #VALUE!; lỗi ở ô tên chỉ lan cho ô đó (tên
    /// không có → #REF! từng ô, số → #VALUE! từng ô).
    private func liftSheetName(_ name: String, _ args: [FormulaExpr]) -> EvalValue? {
        if arrayOrigin != nil { return nil }
        guard args.count == 1 else { return nil }
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .empty: return .empty
            case .error(let e): return .error(e)
            }
        }
        guard case .array(let rows) = eval(args[0]) else { return nil }
        if spillAnchor(of: args[0]) != nil { return nil }
        // M7 lát 255: cửa sổ qua tên LAMBDA (LamRow(S1!G1#) → .call) cũng
        // là tham chiếu tràn — không nâng theo từng phần tử mà để sheetFn
        // trả số sheet của neo (như .spill trực tiếp); spillAnchor(of:)
        // chỉ thấy .spill/.name nên hỏi thêm spillWindow/threeDSpillWindows.
        if spillWindow(of: args[0]) != nil || threeDSpillWindows(of: args[0]) != nil { return nil }
        guard !(rows.count == 1 && (rows.first?.count ?? 0) == 1) else { return nil }
        guard rows.reduce(0, { $0 + $1.count }) <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.value))
        }
        return .array(rows.map { line in
            line.map { elem in callScalar(name, [literal(elem)]) }
        })
    }

    /// INDEX nâng lên mảng với chỉ số 0 (hoặc bỏ trống) lồng vào lưới tràn
    /// (Excel 365; M7 lát 170). Chỉ số 0 trả cả hàng/cột/bảng nên mỗi phần
    /// tử của lưới nâng là một khối, không phải một ô: khối hàng 0 cao bằng
    /// số hàng của bảng, khối cột 0 rộng bằng số cột của bảng, khối (0,0)
    /// là cả bảng; dạng 2 đối số (bỏ trống cột) thì mỗi hàng là cả hàng.
    /// Các khối xếp kề nhau theo đúng thứ tự chỉ số (hàng -> hàng kết quả,
    /// cột -> cột kết quả): hai lưới chỉ số thì trải phẳng theo thứ tự hàng
    /// rồi lồng nhau như lát 169; một lưới thì giữ nguyên hình lưới đó
    /// (quy ước lát 169 — vd. INDEX(A1:C3,0,{1,2;2,1}) tràn 6×2, không
    /// phải 3×4). Mỗi phần tử gọi đúng đường vô hướng callReference rồi lấy
    /// hình của kết quả (tham chiếu -> kích thước vùng, mảng -> kích thước
    /// lưới, vô hướng/lỗi -> 1×1) trước khi trải giá trị, nên tổng số ô
    /// được chặn trước bằng maxElementwiseCells -> #VALUE! cho cả lần gọi;
    /// vượt bảng -> #REF! từng ô; lỗi ở ô chỉ số chỉ lan cho ô đó (khối
    /// 1×1 chứa lỗi được lặp đủ khối). Trong ô CSE -> nil (liftLookup đã
    /// chặn từ đầu, đường cũ ánh xạ từng ô lấy góc trên-trái như trước).
    /// nil = không có lưới chỉ số nào (để đường chung xử lý).
    private func indexLift(_ args: [FormulaExpr], grids: [Int: [[CellValue]]], scalars: [Int: CellValue]) -> EvalValue? {
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .empty: return .empty
            case .error(let e): return .error(e)
            }
        }
        // Đặc tả từng phần tử: (hàng, cột); nil = đối số đó bị bỏ trống
        // (dạng 2 đối số — chỉ cột mới bỏ trống được).
        typealias Spec = (row: CellValue?, col: CellValue?)
        var specs: [[Spec]] = []
        if let rowGrid = grids[1], let colGrid = grids[2] {
            let rowElems = rowGrid.flatMap { $0 }
            let colElems = colGrid.flatMap { $0 }
            specs = rowElems.map { r in colElems.map { c in (r, c) } }
        } else if let rowGrid = grids[1] {
            let col: CellValue? = args.count >= 3 ? scalars[2] : nil
            specs = rowGrid.map { line in line.map { r in (r, col) } }
        } else if let colGrid = grids[2] {
            guard let row = scalars[1] else { return nil }
            specs = colGrid.map { line in line.map { c in (row, c) } }
        } else {
            return nil
        }
        // Lượt 1 (rẻ): gọi đúng đường vô hướng từng phần tử, chỉ lấy hình
        // của kết quả — chưa trải giá trị — để chặn tổng số ô trước.
        func shape(of v: EvalValue) -> (rows: Int, cols: Int) {
            switch v {
            case .scalar, .lambda, .omitted: return (1, 1)
            case .array(let rows), .areas(let rows, _):
                return (rows.count, rows.first?.count ?? 1)
            case .ref(_, let r):
                return (r.end.row - r.start.row + 1, r.end.column - r.start.column + 1)
            }
        }
        var values: [[EvalValue]] = []
        values.reserveCapacity(specs.count)
        for line in specs {
            var vline: [EvalValue] = []
            vline.reserveCapacity(line.count)
            for spec in line {
                var elementArgs: [FormulaExpr] = []
                elementArgs.reserveCapacity(args.count)
                for k in args.indices {
                    if k == 1, let r = spec.row { elementArgs.append(literal(r)) }
                    else if k == 2, let c = spec.col { elementArgs.append(literal(c)) }
                    else if let s = scalars[k] { elementArgs.append(literal(s)) }
                    else { elementArgs.append(args[k]) }
                }
                vline.append(callReference("INDEX", elementArgs) ?? .scalar(.error(FormulaErrors.value)))
            }
            values.append(vline)
        }
        let nBlockRows = values.count
        guard nBlockRows > 0, let nBlockCols = values.first?.count, nBlockCols > 0 else { return nil }
        var heights: [Int] = []
        heights.reserveCapacity(nBlockRows)
        for i in 0..<nBlockRows {
            heights.append(values[i].map { shape(of: $0).rows }.max() ?? 1)
        }
        var widths: [Int] = []
        widths.reserveCapacity(nBlockCols)
        for j in 0..<nBlockCols {
            widths.append(values.map { shape(of: $0[j]).cols }.max() ?? 1)
        }
        let totalRows = heights.reduce(0, +)
        let totalCols = widths.reduce(0, +)
        guard totalRows > 0, totalCols > 0,
              totalRows * totalCols <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.value))
        }
        // Lượt 2: trải giá trị từng khối rồi xếp kề nhau; khối 1×1 (lỗi
        // hoặc ô đơn) được lặp đủ khối, phần còn lại thiếu (không xảy ra
        // với INDEX — phòng thủ) thì #VALUE!.
        var rowOffsets: [Int] = []
        var acc = 0
        for h in heights { rowOffsets.append(acc); acc += h }
        var colOffsets: [Int] = []
        acc = 0
        for w in widths { colOffsets.append(acc); acc += w }
        var out: [[CellValue]] = Array(
            repeating: Array(repeating: .empty, count: totalCols), count: totalRows)
        for i in 0..<nBlockRows {
            for j in 0..<nBlockCols {
                let g: [[CellValue]]
                if let m = materialize(values[i][j]) { g = m }
                else { g = [[Self.elementValue(values[i][j], context: context)]] }
                let fill: CellValue? = (g.count == 1 && g[0].count == 1) ? g[0][0] : nil
                for di in 0..<heights[i] {
                    for dj in 0..<widths[j] {
                        let v: CellValue
                        if di < g.count, dj < g[di].count { v = g[di][dj] }
                        else if let f = fill { v = f }
                        else { v = .error(FormulaErrors.value) }
                        out[rowOffsets[i] + di][colOffsets[j] + dj] = v
                    }
                }
            }
        }
        return .array(out)
    }

    /// XLOOKUP với khóa vô hướng trượt + if_not_found là mảng/vùng (M7 lát
    /// 166): trả nguyên mảng thay thế (như `ifScalarCond`/`ifErrorArray` trả
    /// nguyên nhánh/thay thế, lát 117/165), thay vì ép về một ô qua
    /// `scalar()` như đường vô hướng cũ (`sc()` của vùng nhiều ô → #VALUE!).
    /// nil = không có if_not_found, thay thế không phải mảng nhiều ô, khóa
    /// là mảng (đường liftLookup), trong ô CSE (đường cũ ánh xạ từng ô),
    /// hoặc tra cứu thấy / lỗi khác #N/A — để đường cũ xử lý.
    private func xlookupScalarFallbackArray(_ args: [FormulaExpr]) -> EvalValue? {
        if arrayOrigin != nil { return nil }
        guard (4...6).contains(args.count) else { return nil }
        let keyRaw = eval(args[0])
        if isMulti(keyRaw) { return nil }
        let fbRaw = eval(args[3])
        guard let fb = materialize(fbRaw) else { return nil }
        guard fb.count > 1 || (fb.first?.count ?? 0) > 1 else { return nil }
        // Thử tra cứu không có if_not_found (giữ match_mode/search_mode):
        // chỉ khi trượt (#N/A) mới trả nguyên mảng thay thế.
        var probe = Array(args[0...2])
        if args.count >= 5 { probe.append(args[4]) }
        if args.count >= 6 { probe.append(args[5]) }
        let hit = callScalar("XLOOKUP", probe)
        guard case .error(let e) = hit, e == FormulaErrors.na else { return nil }
        return .array(fb)
    }

    /// Giá trị của một ô trong kết quả nâng tra cứu/tham chiếu, đọc qua
    /// `valueAt` để thấy cả ô tràn (M7 lát 243): `elementValue` tĩnh chỉ
    /// đọc `context.cellValue` nên ô tràn chưa vào `spillIndex` trong lượt
    /// tính đọc thành trống (0) — vd. `INDIRECT({"S1!A1","S1!A2"})` trả
    /// {1,0} thay {1,2} khi A2 là ô tràn của SEQUENCE. Các trường hợp còn
    /// lại giữ đúng hợp đồng của `elementValue` (tham chiếu/mảng nhiều ô
    /// → #VALUE! tại phần tử).
    private func liftElementValue(_ v: EvalValue) -> CellValue {
        if case .ref(let sh, let r) = v, r.start == r.end {
            return valueAt(sheet: sh, ref: r.start)
        }
        return Self.elementValue(v, context: context)
    }

    /// Giá trị của một ô trong kết quả nâng tra cứu/tham chiếu: vô hướng →
    /// giữ nguyên; tham chiếu/mảng 1 ô → giá trị ô đó; tham chiếu/mảng nhiều
    /// ô → #VALUE! tại phần tử (không lồng được vào lưới); lambda/bị bỏ qua
    /// → #VALUE!.
    private static func elementValue(_ v: EvalValue, context: FormulaContext) -> CellValue {
        switch v {
        case .scalar(let c): return c
        case .lambda, .omitted: return .error(FormulaErrors.value)
        case .ref(let sh, let r):
            if r.start == r.end { return context.cellValue(sheet: sh, ref: r.start) }
            return .error(FormulaErrors.value)
        case .array(let rows), .areas(let rows, _):
            if rows.count == 1, rows[0].count == 1 { return rows[0][0] }
            return .error(FormulaErrors.value)
        }
    }

    /// TRANSPOSE(mảng): đổi hàng ↔ cột. Ô lỗi đi qua nguyên vẹn; đối số sai số lượng
    /// hoặc vùng vượt giới hạn phần tử → #VALUE!.
    private func transpose(_ args: [FormulaExpr]) -> EvalValue {
        guard args.count == 1 else { return .scalar(.error(FormulaErrors.value)) }
        // M7 lat 431: kich thuoc LOGIC — TRANSPOSE(A:A) la 1x1048576.
        let v0 = eval(args[0])
        if case .scalar(let c) = v0, case .error(let e) = c { return .scalar(.error(e)) }
        if let uerr = dynamicUnionPartError(args[0]) { return .scalar(.error(uerr)) }
        guard let lg = logicalGrid(v0, args[0]), lg.rows > 0, lg.cols > 0 else {
            return .scalar(.error(FormulaErrors.value))
        }
        guard lg.rows * lg.cols <= 4_000_000 else { return .scalar(.error(FormulaErrors.calc)) }
        var out: [[CellValue]] = Array(repeating: [], count: lg.cols)
        for j in 0..<lg.cols {
            var line: [CellValue] = []
            line.reserveCapacity(lg.rows)
            for i in 0..<lg.rows { line.append(lg.cell(i, j)) }
            out[j] = line
        }
        return .array(out)
    }

    /// SEQUENCE(hàng, [cột=1], [bắt đầu=1], [bước=1]): sinh lưới số. Hàng/cột cắt phần lẻ
    /// về số nguyên như Excel, phải ≥ 1 nếu không → #VALUE!; đối số không phải số → #VALUE!;
    /// lỗi trong đối số lan truyền nguyên vẹn; lưới vượt giới hạn phần tử hoặc tràn số → #CALC!.
    private func sequence(_ args: [FormulaExpr]) -> EvalValue {
        guard (1...4).contains(args.count) else { return .scalar(.error(FormulaErrors.value)) }
        var nums: [Double] = [1, 1, 1, 1]
        for i in 0..<args.count {
            let v = scalar(eval(args[i]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = number(v), n.isFinite else { return .scalar(.error(FormulaErrors.value)) }
            nums[i] = n
        }
        let r0 = nums[0].rounded(.towardZero), c0 = nums[1].rounded(.towardZero)
        // M7 lat 431: hang/cot = 0 la mang rong -> #CALC! nhu Excel
        // (cung quy uoc TAKE 0/DROP het/FILTER rong); am -> #VALUE!.
        // Khoa cu SEQUENCE(0) = #VALUE! (lat 340/407) duoc sua co
        // chung cu, cau hoi P1 cho Windows xac nhan tren Excel that.
        if r0 == 0 || c0 == 0 { return .scalar(.error(FormulaErrors.calc)) }
        guard r0 >= 1, c0 >= 1 else { return .scalar(.error(FormulaErrors.value)) }
        // M7 lat 426: SEQUENCE du mot cot (1048576 hang) hop le nhu Excel;
        // tran tong = chieu cao sheet giu khoa cu SEQUENCE(1000000,2)
        // (2 trieu o) -> #CALC!.
        guard r0 <= Double(CellReference.maxRow), c0 <= Double(CellReference.maxColumn),
              r0 * c0 <= Double(CellReference.maxRow) else {
            return .scalar(.error(FormulaErrors.calc))
        }
        let rows = Int(r0), cols = Int(c0)
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                let v = nums[2] + Double(i * cols + j) * nums[3]
                guard v.isFinite else { return .scalar(.error(FormulaErrors.calc)) }
                line.append(.number(v))
            }
            out.append(line)
        }
        return .array(out)
    }

    // MARK: Hàm ma trận — MMULT / MUNIT (M7 lát 34, INBOX-MAC #17)

    /// MMULT(mảng1, mảng2): tích ma trận m×n · n×p = m×p. Số cột mảng1 phải
    /// bằng số hàng mảng2, nếu không → #VALUE!; ô rỗng hoặc chuỗi (kể cả
    /// chuỗi số) → #VALUE!; logic TRUE→1, FALSE→0; ô lỗi lan truyền nguyên
    /// vẹn; kết quả vượt giới hạn phần tử → #CALC!, tràn số → #NUM!.
    private func mmult(_ args: [FormulaExpr]) -> EvalValue {
        guard args.count == 2 else { return .scalar(.error(FormulaErrors.value)) }
        guard let a = materialize(evalWholeArray(args[0])), let b = materialize(evalWholeArray(args[1])),
              !a.isEmpty, !b.isEmpty,
              let aCols = a.first?.count, aCols > 0,
              let bCols = b.first?.count, bCols > 0,
              a.allSatisfy({ $0.count == aCols }), b.allSatisfy({ $0.count == bCols }) else {
            return .scalar(.error(FormulaErrors.value))
        }
        let m = a.count, n = aCols, p = bCols
        // Ô lỗi lan truyền nguyên vẹn (quét theo thứ tự hàng rồi cột)
        // TRƯỚC khi kiểm chiều: đối số chứa lỗi (kể cả #SPILL! từ hợp
        // nhất tràn bị chặn, lát 376) lan lỗi đó như Excel, không bị
        // #VALUE! lệch chiều che mất.
        for grid in [a, b] {
            for line in grid {
                for c in line {
                    if case .error(let e) = c { return .scalar(.error(e)) }
                }
            }
        }
        guard n == b.count else { return .scalar(.error(FormulaErrors.value)) }
        guard m * p <= Self.maxElementwiseCells else { return .scalar(.error(FormulaErrors.calc)) }
        func numbers(_ grid: [[CellValue]]) -> [[Double]]? {
            var out: [[Double]] = []
            out.reserveCapacity(grid.count)
            for line in grid {
                var row: [Double] = []
                row.reserveCapacity(line.count)
                for c in line {
                    switch c {
                    case .number(let d): row.append(d)
                    case .bool(let b): row.append(b ? 1 : 0)
                    default: return nil
                    }
                }
                out.append(row)
            }
            return out
        }
        guard let an = numbers(a), let bn = numbers(b) else {
            return .scalar(.error(FormulaErrors.value))
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(m)
        for i in 0..<m {
            var line: [CellValue] = []
            line.reserveCapacity(p)
            for j in 0..<p {
                var sum = 0.0
                for k in 0..<n { sum += an[i][k] * bn[k][j] }
                guard sum.isFinite else { return .scalar(.error(FormulaErrors.num)) }
                line.append(.number(sum))
            }
            out.append(line)
        }
        return .array(out)
    }

    /// MUNIT(cấp): ma trận đơn vị cấp n. Cấp cắt phần lẻ về nguyên như
    /// SEQUENCE, phải ≥ 1 nếu không → #VALUE!; đối số không phải số
    /// → #VALUE!; lỗi trong đối số lan truyền nguyên vẹn; cấp quá lớn
    /// (n² vượt giới hạn phần tử) → #CALC!.
    private func munit(_ args: [FormulaExpr]) -> EvalValue {
        guard args.count == 1 else { return .scalar(.error(FormulaErrors.value)) }
        let v = scalar(eval(args[0]))
        if case .error(let e) = v { return .scalar(.error(e)) }
        guard let d = number(v), d.isFinite else { return .scalar(.error(FormulaErrors.value)) }
        let n0 = d.rounded(.towardZero)
        guard n0 >= 1 else { return .scalar(.error(FormulaErrors.value)) }
        guard n0 <= Double(Self.maxElementwiseCells),
              n0 * n0 <= Double(Self.maxElementwiseCells) else {
            return .scalar(.error(FormulaErrors.calc))
        }
        let n = Int(n0)
        var out: [[CellValue]] = []
        out.reserveCapacity(n)
        for i in 0..<n {
            var line: [CellValue] = Array(repeating: .number(0), count: n)
            line[i] = .number(1)
            out.append(line)
        }
        return .array(out)
    }

    /// FREQUENCY(dữ_liệu, khoảng): phân phối tần suất — mảng dọc có số
    /// phần tử = số khoảng + 1 (phần tử cuối đếm các giá trị vượt khoảng
    /// cao nhất). Khoảng i đếm các giá trị ≤ khoảng[i], trừ các giá trị
    /// đã đếm ở khoảng trước (Microsoft Learn, WorksheetFunction.Frequency:
    /// "counts ... up to and including the bin value, but excludes the
    /// values already counted in the previous bins"); khoảng phải tăng
    /// dần, nếu không kết quả sai lệch như Excel. Ô rỗng/chữ/logic trong
    /// cả hai đối số bị bỏ qua (logic trong hằng mảng cũng bị bỏ qua như
    /// họ SUMIFS — không phân biệt được nguồn sau khi trải lưới);
    /// không có giá trị số nào trong dữ liệu → toàn 0; không có khoảng
    /// nào → mảng 1 phần tử bằng số giá trị số trong dữ liệu. Ô lỗi lan
    /// truyền nguyên vẹn; sai số lượng đối số hoặc vùng vượt giới hạn →
    /// #VALUE!; kết quả vượt giới hạn phần tử → #CALC!. Đối chiếu COM
    /// thật là việc của Windows ở cổng M1 (#11).
    private func frequency(_ args: [FormulaExpr]) -> EvalValue {
        guard args.count == 2 else { return .scalar(.error(FormulaErrors.value)) }
        guard let data = materialize(eval(args[0])),
              let binsGrid = materialize(eval(args[1])) else {
            return .scalar(.error(FormulaErrors.value))
        }
        var values: [Double] = []
        for line in data {
            for c in line {
                switch c {
                case .number(let d): values.append(d)
                case .error(let e): return .scalar(.error(e))
                default: break
                }
            }
        }
        var bins: [Double] = []
        for line in binsGrid {
            for c in line {
                switch c {
                case .number(let d): bins.append(d)
                case .error(let e): return .scalar(.error(e))
                default: break
                }
            }
        }
        guard bins.count + 1 <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.calc))
        }
        values.sort()
        var counts: [Double] = []
        counts.reserveCapacity(bins.count + 1)
        var prev = 0
        for b in bins {
            // Số giá trị ≤ b (tìm kiếm nhị phân trên mảng đã sắp).
            var lo = 0, hi = values.count
            while lo < hi {
                let mid = (lo + hi) / 2
                if values[mid] <= b { lo = mid + 1 } else { hi = mid }
            }
            counts.append(Double(lo - prev))
            prev = lo
        }
        counts.append(Double(values.count - prev))
        return .array(counts.map { [.number($0)] })
    }

    /// MODE.MULT(số1, [số2], …) (M7 lát 69, INBOX-MAC #17): mảng dọc mọi giá
    /// trị xuất hiện nhiều nhất (hòa nhau lấy hết), theo thứ tự xuất hiện lần
    /// đầu trong dữ liệu. Ngữ nghĩa gom số y hệt MODE/MODE.SNGL (qua
    /// flatten): chữ/logic trong vùng bị bỏ qua; chữ/logic trực tiếp được đổi
    /// sang số (không đổi được → #VALUE!); ô lỗi lan truyền nguyên vẹn; không
    /// có giá trị nào lặp → #N/A. 0 đối số hoặc > 255 → #VALUE!; số mode vượt
    /// giới hạn phần tử → #CALC!.
    private func modeMult(_ args: [FormulaExpr]) -> EvalValue {
        guard (1...255).contains(args.count) else { return .scalar(.error(FormulaErrors.value)) }
        var counts: [Double: Int] = [:]
        var firstSeen: [Double: Int] = [:]
        var order = 0
        for (v, direct) in flatten(args) {
            switch v {
            case .error(let e): return .scalar(.error(e))
            case .number(let d):
                counts[d, default: 0] += 1
                if firstSeen[d] == nil { firstSeen[d] = order }
                order += 1
            case .bool, .string:
                if direct {
                    guard let n = number(v) else { return .scalar(.error(FormulaErrors.value)) }
                    counts[n, default: 0] += 1
                    if firstSeen[n] == nil { firstSeen[n] = order }
                    order += 1
                }
            case .empty: break
            }
        }
        guard let best = counts.values.max(), best > 1 else {
            return .scalar(.error(FormulaErrors.na))
        }
        let modes = counts.filter { $0.value == best }.keys
            .sorted { (firstSeen[$0] ?? 0) < (firstSeen[$1] ?? 0) }
        guard modes.count <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.calc))
        }
        return .array(modes.map { [.number($0)] })
    }

    // MARK: Hồi quy tuyến tính / logarit — TREND, GROWTH, LINEST, LOGEST (M7 lát 71)

    /// Dữ liệu hồi quy đã lọc: y (đã lấy ln nếu khớp log) + X (mỗi hàng = 1 quan sát).
    private struct RegressionData {
        var ys: [Double]
        var xs: [[Double]]
        var yIsRow: Bool
    }

    /// Kết quả bình phương tối thiểu qua phương trình chuẩn.
    /// `beta` theo thứ tự cột x gốc + hệ số chặn cuối (nếu const).
    private struct LinFit {
        var beta: [Double]
        var invDiag: [Double]
        var sse: Double
        var sst: Double
        var n: Int
        var k: Int
        var const: Bool
        var p: Int { k + (const ? 1 : 0) }
        var df: Int { n - p }
    }

    /// Đọc known_y/known_x thành các quan sát (y, x...). logY: khớp trên ln(y) (GROWTH/LOGEST).
    /// y phải là 1 hàng hoặc 1 cột; x có số quan sát khớp y (hàng khi y là cột,
    /// cột khi y là hàng). Ô chữ/logic/rỗng trong VÙNG bị bỏ cùng quan sát
    /// (như pairedNumbers của SLOPE); đối số trực tiếp được ép sang số,
    /// ép không được → #VALUE!; y ≤ 0 với logY → #NUM! (Excel; LO cho
    /// #VALUE! ở probe-lat71); lệch số quan sát → #N/A (như SLOPE; LO cho
    /// #VALUE! ở probe-lat71); lỗi lan truyền nguyên vẹn.
    private func regressionData(yArg: FormulaExpr, xArg: FormulaExpr?, logY: Bool) -> (RegressionData?, String?) {
        let yVal = eval(yArg)
        // M7 lát 191: tham chiếu tràn (D1#) LÀ một tham chiếu vùng —
        // ô chữ/logic/rỗng trong lưới tràn bị bỏ cùng quan sát như
        // vùng thường (Excel); chỉ .array từ hằng mảng/kết quả hàm
        // mới ép trực tiếp (chữ → #VALUE!). spillAnchor(of:) bắt
        // cả .spill(.ref) lẫn tên LET giữ neo tràn; M7 lát 197:
        // INDIRECT("D1#") cũng là tham chiếu tràn (isSpillRefExpr).
        // M7 lát 201: nhánh IF/IFS/SWITCH/CHOOSE chọn tràn và OFFSET
        // trên tràn cũng vậy (isRegressionRefExpr).
        let yIsRef = { if case .ref = yVal { return true }; return isRegressionRefExpr(yArg) }()
        guard var yGrid = materialize(yVal), !yGrid.isEmpty,
              let yCols = yGrid.first?.count, yCols > 0 else { return (nil, FormulaErrors.value) }
        // M7 lát 238: cửa sổ qua tên LAMBDA tràn 3D trải thành lưới nhiều
        // cột (7×2) — dẹt theo hàng thành một cột như các hàm hồi quy cặp
        // (pairedNumbers qua grid.flat); chỉ khi giá trị là cửa sổ
        // (.array/.areas + isRegressionRefExpr), vùng thường nhiều cột
        // vẫn #VALUE! như Excel, hằng mảng/kết quả hàm cũng vậy.
        if yIsRef, yGrid.count > 1, yGrid.contains(where: { $0.count > 1 }),
           { if case .array = yVal { return true }; if case .areas = yVal { return true }; return false }() {
            yGrid = yGrid.flatMap({ $0 }).map({ [$0] })
        }
        let yIsRow = yGrid.count == 1
        guard yIsRow || yGrid.allSatisfy({ $0.count == 1 }) else { return (nil, FormulaErrors.value) }
        let yCells: [CellValue] = yIsRow ? yGrid[0] : yGrid.map { $0[0] }
        for c in yCells { if case .error(let e) = c { return (nil, e) } }
        let n = yCells.count
        var xGrid: [[CellValue]]? = nil
        var xIsRef = false
        if let xa = xArg {
            let xv = eval(xa)
            // M7 lát 191: known_x tràn cũng là tham chiếu vùng (như known_y).
            // M7 lát 197: INDIRECT("D1#") cũng vậy (isSpillRefExpr).
            // M7 lát 201: nhánh chọn tràn / OFFSET trên tràn cũng vậy.
            if case .ref = xv { xIsRef = true } else if isRegressionRefExpr(xa) { xIsRef = true }
            guard let g = materialize(xv), !g.isEmpty else { return (nil, FormulaErrors.value) }
            // M7 lát 238: như phía y — cửa sổ tràn 3D dẹt theo hàng thành
            // một cột; chỉ khi giá trị là cửa sổ và y không phải hàng (y
            // hàng thì x giữ dạng hàng×cột như cũ, cho hồi quy nhiều biến).
            // M7 lat 416: chi det khi so hang x khac so quan sat y ma
            // tong so o bang so quan sat (cua so tran 3D lat 238); x
            // nhieu cot co so hang bang y la hoi quy nhieu bien that
            // (hop nhat (Tbl[[Gia]:[SL]],Tbl[[Gia]:[SL]]) 10x2 voi y 10
            // quan sat) — det vo dieu kien lam x thanh 20x1 -> #REF!
            // sai so Excel (LINEST/LOGEST/TREND nhieu bien tren hop nhat).
            if xIsRef, !yIsRow, g.count > 1, g.contains(where: { $0.count > 1 }),
               { if case .array = xv { return true }; if case .areas = xv { return true }; return false }(),
               g.count != n, g.reduce(0, { $0 + $1.count }) == n {
                xGrid = g.flatMap({ $0 }).map({ [$0] })
            } else {
                xGrid = g
            }
            for line in g { for c in line { if case .error(let e) = c { return (nil, e) } } }
        }
        var k = 1
        var xCellAt: (Int, Int) -> CellValue = { obs, _ in .number(Double(obs + 1)) }
        if let xg = xGrid {
            if yIsRow {
                // M7 lát 90: known_x/known_y lệch số điểm → #REF! (Excel;
                // golden batch16: LINEST(F1:F3,G1:G4), TREND(F1:F4,G1:G3)).
                // Chỉ dùng cho LINEST/LOGEST/TREND/GROWTH (hai nơi gọi duy
                // nhất); FORECAST/INTERCEPT/... có đường dữ liệu riêng (#N/A).
                guard let cols = xg.first?.count, cols == n else { return (nil, FormulaErrors.ref) }
                k = xg.count
                xCellAt = { xg[$1][$0] }
            } else {
                guard xg.count == n else { return (nil, FormulaErrors.ref) }
                guard let cols = xg.first?.count, cols > 0 else { return (nil, FormulaErrors.value) }
                k = cols
                xCellAt = { xg[$0][$1] }
            }
        }
        var ys: [Double] = [], xs: [[Double]] = []
        for i in 0..<n {
            var drop = false
            var yNum: Double?
            switch yCells[i] {
            case .number(let d): yNum = d
            case .error(let e): return (nil, e)
            case .empty, .string, .bool:
                if yIsRef { drop = true }
                else if let d = number(yCells[i]) { yNum = d }
                else { return (nil, FormulaErrors.value) }
            }
            var row: [Double] = []
            for j in 0..<k {
                switch xCellAt(i, j) {
                case .number(let d): row.append(d)
                case .error(let e): return (nil, e)
                case .empty, .string, .bool:
                    if xIsRef { drop = true }
                    else if let d = number(xCellAt(i, j)) { row.append(d) }
                    else { return (nil, FormulaErrors.value) }
                }
            }
            if drop { continue }
            guard let y = yNum else { continue }
            if logY {
                guard y > 0 else { return (nil, FormulaErrors.num) }
                ys.append(log(y))
            } else { ys.append(y) }
            xs.append(row)
        }
        guard !ys.isEmpty else { return (nil, FormulaErrors.na) }
        return (RegressionData(ys: ys, xs: xs, yIsRow: yIsRow), nil)
    }

    /// Giải hệ phương trình chuẩn (X'X)β = X'y bằng Gauss-Jordan có chọn trụ
    /// một phần; trả về β + đường chéo của (X'X)⁻¹ (cho sai số chuẩn).
    /// Ma trận suy biến (trụ tương đối < 1e-12) → nil.
    private func solveNormalEquations(ata: [[Double]], aty: [Double]) -> (beta: [Double], invDiag: [Double])? {
        let p = aty.count
        guard p > 0, ata.count == p, ata.allSatisfy({ $0.count == p }) else { return nil }
        var scale = 0.0
        for row in ata { for v in row { scale = max(scale, abs(v)) } }
        guard scale > 0, scale.isFinite else { return nil }
        let tol = 1e-12 * scale
        var aug: [[Double]] = ata
        for i in 0..<p {
            aug[i] += (0..<p).map { $0 == i ? 1.0 : 0.0 }
            aug[i].append(aty[i])
        }
        for col in 0..<p {
            var piv = col
            var best = abs(aug[col][col])
            for r in (col + 1)..<p where abs(aug[r][col]) > best {
                best = abs(aug[r][col]); piv = r
            }
            guard best > tol else { return nil }
            if piv != col { aug.swapAt(piv, col) }
            let d = aug[col][col]
            for j in col..<(2 * p + 1) { aug[col][j] /= d }
            for r in 0..<p where r != col {
                let f = aug[r][col]
                guard f != 0 else { continue }
                for j in col..<(2 * p + 1) { aug[r][j] -= f * aug[col][j] }
            }
        }
        var beta: [Double] = [], invDiag: [Double] = []
        for i in 0..<p {
            beta.append(aug[i][2 * p])
            invDiag.append(aug[i][p + i])
        }
        return (beta, invDiag)
    }

    /// Bình phương tối thiểu: khớp y ≈ Xβ (+ chặn nếu const). SSE tính trực
    /// tiếp từ phần dư (hai lượt qua ŷ) để khớp LO ở dữ liệu vừa hoàn hảo.
    private func leastSquares(ys: [Double], xs: [[Double]], const: Bool) -> LinFit? {
        let n = ys.count
        guard n > 0, let k = xs.first?.count, k > 0, xs.allSatisfy({ $0.count == k }) else { return nil }
        let p = k + (const ? 1 : 0)
        var ata = [[Double]](repeating: [Double](repeating: 0, count: p), count: p)
        var aty = [Double](repeating: 0, count: p)
        let meanY = ys.reduce(0, +) / Double(n)
        var sst = 0.0
        for y in ys { let d = y - meanY; sst += d * d }
        for i in 0..<n {
            var row = xs[i]
            if const { row.append(1) }
            for a in 0..<p {
                aty[a] += row[a] * ys[i]
                for b in 0..<p { ata[a][b] += row[a] * row[b] }
            }
        }
        guard let solved = solveNormalEquations(ata: ata, aty: aty) else { return nil }
        var sse = 0.0
        for i in 0..<n {
            var row = xs[i]
            if const { row.append(1) }
            var pred = 0.0
            for a in 0..<p { pred += row[a] * solved.beta[a] }
            let r = ys[i] - pred
            sse += r * r
        }
        return LinFit(beta: solved.beta, invDiag: solved.invDiag, sse: sse, sst: sst, n: n, k: k, const: const)
    }

    /// Đọc đối số logic const/stats: bỏ trống → mặc định; lỗi lan truyền; không phải logic → #VALUE!.
    private func boolFlag(_ args: [FormulaExpr], _ idx: Int, `default`: Bool) -> (Bool?, String?) {
        guard args.count > idx, args[idx] != .empty else { return (`default`, nil) }
        let v = scalar(eval(args[idx]))
        if case .error(let e) = v { return (nil, e) }
        guard let b = bool(v) else { return (nil, FormulaErrors.value) }
        return (b, nil)
    }

    /// Đọc new_x thành các hàng dự báo (m hàng × k cột) + cờ hàng.
    /// nil new_x → dùng lại known_x. Quy ước hướng như known: y là cột thì
    /// new_x có k cột (hàng = quan sát); y là hàng thì new_x có k hàng
    /// (cột = quan sát). Ngoại lệ 1 biến: new_x 1 hàng × m cột = m điểm dự
    /// báo dạng hàng. Lệch số biến → #VALUE!; ô không phải số → #VALUE!;
    /// lỗi lan truyền nguyên vẹn.
    private func predictionRows(newXArg: FormulaExpr?, data: RegressionData) -> ([[Double]]?, Bool, String?) {
        guard let xa = newXArg else { return (data.xs, data.yIsRow, nil) }
        guard let g = materialize(eval(xa)), !g.isEmpty,
              let cols = g.first?.count, cols > 0 else { return (nil, false, FormulaErrors.value) }
        for line in g { for c in line { if case .error(let e) = c { return (nil, false, e) } } }
        let k = data.xs.first?.count ?? 1
        if data.yIsRow {
            guard g.count == k else { return (nil, false, FormulaErrors.value) }
            var rows: [[Double]] = []
            for j in 0..<cols {
                var row: [Double] = []
                for i in 0..<k {
                    guard let d = number(g[i][j]) else { return (nil, false, FormulaErrors.value) }
                    row.append(d)
                }
                rows.append(row)
            }
            return (rows, true, nil)
        }
        if g.count == 1, k == 1 {
            var rows: [[Double]] = []
            for c in g[0] {
                guard let d = number(c) else { return (nil, false, FormulaErrors.value) }
                rows.append([d])
            }
            return (rows, true, nil)
        }
        guard cols == k else { return (nil, false, FormulaErrors.value) }
        var rows: [[Double]] = []
        for line in g {
            var row: [Double] = []
            for c in line {
                guard let d = number(c) else { return (nil, false, FormulaErrors.value) }
                row.append(d)
            }
            rows.append(row)
        }
        return (rows, false, nil)
    }

    /// M7: TREND / GROWTH — giá trị dự báo tại new_x trên đường hồi quy
    /// (GROWTH khớp trên ln(y) rồi lấy exp). known_y, [known_x], [new_x],
    /// [const=TRUE]. x hằng với 1 biến → #DIV/0! (như SLOPE); nhiều biến
    /// suy biến → #VALUE! (như LINEST); dự báo tràn (GROWTH) → #NUM!.
    private func trendGrowth(_ args: [FormulaExpr], growth: Bool) -> EvalValue {
        guard (1...4).contains(args.count) else { return .scalar(.error(FormulaErrors.value)) }
        let (data, dataErr) = regressionData(yArg: args[0],
                                             xArg: args.count >= 2 && args[1] != .empty ? args[1] : nil,
                                             logY: growth)
        guard let data else { return .scalar(.error(dataErr ?? FormulaErrors.value)) }
        let (constOpt, constErr) = boolFlag(args, 3, default: true)
        guard let const = constOpt else { return .scalar(.error(constErr ?? FormulaErrors.value)) }
        guard let fit = leastSquares(ys: data.ys, xs: data.xs, const: const) else {
            return .scalar(.error(data.xs.first?.count == 1 ? FormulaErrors.div0 : FormulaErrors.value))
        }
        let (rows, isRow, rowsErr) = predictionRows(
            newXArg: args.count >= 3 && args[2] != .empty ? args[2] : nil, data: data)
        guard let rows else { return .scalar(.error(rowsErr ?? FormulaErrors.value)) }
        guard rows.count <= Self.maxElementwiseCells else { return .scalar(.error(FormulaErrors.calc)) }
        func predict(_ xrow: [Double]) -> Double? {
            var row = xrow
            if const { row.append(1) }
            var s = 0.0
            for a in 0..<fit.beta.count { s += row[a] * fit.beta[a] }
            let v = growth ? exp(s) : s
            return v.isFinite ? v : nil
        }
        var out: [[CellValue]] = []
        if isRow {
            var line: [CellValue] = []
            for r in rows {
                guard let v = predict(r) else { return .scalar(.error(FormulaErrors.num)) }
                line.append(.number(v))
            }
            out.append(line)
        } else {
            for r in rows {
                guard let v = predict(r) else { return .scalar(.error(FormulaErrors.num)) }
                out.append([.number(v)])
            }
        }
        return .array(out)
    }

    /// M7: LINEST / LOGEST — hệ số hồi quy (LOGEST khớp trên ln(y), hệ số
    /// trả về đã lấy exp; sai số chuẩn và các thống kê vẫn ở thang log như
    /// Excel/LO). known_y, [known_x], [const=TRUE], [stats=FALSE].
    /// Hệ số trả về đảo thứ tự cột x (cột x cuối đứng trước) + hệ số chặn
    /// cuối (0 nếu const=FALSE) — khớp Excel và probe-lat71b. stats=TRUE:
    /// 5 hàng × (k+1) cột; hàng 2 sai số chuẩn, hàng 3 R² + SE_y, hàng 4
    /// F + df, hàng 5 SSreg + SSresid; ô thừa ở hàng 3–5 là #N/A.
    /// Ma trận suy biến → #VALUE! (khớp LO probe-lat71); y ≤ 0 với
    /// LOGEST → #NUM! (Excel; LO cho #VALUE!).
    private func linestLogest(_ args: [FormulaExpr], log: Bool) -> EvalValue {
        guard (1...4).contains(args.count) else { return .scalar(.error(FormulaErrors.value)) }
        let (data, dataErr) = regressionData(yArg: args[0],
                                             xArg: args.count >= 2 && args[1] != .empty ? args[1] : nil,
                                             logY: log)
        guard let data else { return .scalar(.error(dataErr ?? FormulaErrors.value)) }
        let (constOpt, constErr) = boolFlag(args, 2, default: true)
        guard let const = constOpt else { return .scalar(.error(constErr ?? FormulaErrors.value)) }
        let (statsOpt, statsErr) = boolFlag(args, 3, default: false)
        guard let stats = statsOpt else { return .scalar(.error(statsErr ?? FormulaErrors.value)) }
        guard let fit = leastSquares(ys: data.ys, xs: data.xs, const: const) else {
            return .scalar(.error(FormulaErrors.value))
        }
        let k = fit.k
        func coefCell(_ v: Double) -> CellValue {
            let x = log ? exp(v) : v
            return x.isFinite ? .number(x) : .error(FormulaErrors.num)
        }
        var coef: [CellValue] = []
        for j in (0..<k).reversed() { coef.append(coefCell(fit.beta[j])) }
        coef.append(const ? coefCell(fit.beta[k]) : .number(0))
        guard stats else { return .array([coef]) }
        let df = fit.df
        let s2: Double? = df > 0 ? fit.sse / Double(df) : nil
        func seCell(_ idx: Int) -> CellValue {
            guard let s2 else { return .error(FormulaErrors.div0) }
            return .number((max(0, fit.invDiag[idx]) * s2).squareRoot())
        }
        var seRow: [CellValue] = []
        for j in (0..<k).reversed() { seRow.append(seCell(j)) }
        seRow.append(const ? seCell(k) : .number(0))
        let seY: CellValue = s2.map { .number($0.squareRoot()) } ?? .error(FormulaErrors.div0)
        let r2: Double = fit.sst == 0 ? (fit.sse == 0 ? 1 : 0) : 1 - fit.sse / fit.sst
        let ssReg = fit.sst - fit.sse
        let fCell: CellValue
        if let s2, fit.sse > 0, fit.k > 0 {
            fCell = .number((ssReg / Double(fit.k)) / s2)
        } else { fCell = .error(FormulaErrors.div0) }
        var r3: [CellValue] = [.number(r2), seY]
        var r4: [CellValue] = [fCell, .number(Double(df))]
        var r5: [CellValue] = [.number(ssReg), .number(fit.sse)]
        for _ in 0..<(k - 1) {
            r3.append(.error(FormulaErrors.na))
            r4.append(.error(FormulaErrors.na))
            r5.append(.error(FormulaErrors.na))
        }
        return .array([coef, seRow, r3, r4, r5])
    }

    /// EXPAND(mảng, hàng, [cột], [đệm]): mở rộng mảng tới hàng×cột, ô mới
    /// đệm bằng đệm (mặc định #N/A); cột bỏ trống giữ nguyên số cột gốc.
    /// Hàng/cột phải ≥ kích thước hiện tại, nếu không → #VALUE!; cắt phần
    /// lẻ về nguyên như SEQUENCE; đối số không phải số → #VALUE!; lỗi
    /// trong đối số lan truyền nguyên vẹn; ô nguồn (kể cả ô lỗi, ô rỗng)
    /// đi qua nguyên vẹn; kết quả vượt giới hạn phần tử → #CALC!.
    private func expandArray(_ args: [FormulaExpr]) -> EvalValue {
        guard (2...4).contains(args.count) else { return .scalar(.error(FormulaErrors.value)) }
        // M7 lát 347: lỗi vô hướng của đầu vào (vd. giao rỗng → #NULL!,
        // tràn bị chặn → #SPILL!) lan nguyên vẹn — như các hàm định hình
        // lại khác (lát 129); trước đây materialize biến lỗi vô hướng
        // thành lưới 1×1 chứa lỗi rồi EXPAND đệm #N/A xung quanh nên
        // ô CSE thứ hai trở đi nhận #N/A thay vì lỗi gốc.
        let v0 = eval(args[0])
        if case .scalar(let c) = v0, case .error(let e) = c { return .scalar(.error(e)) }
        // M7 lat 419: mang rong tu tham chieu cau truc 0 hang -> #CALC! nhu Excel.
        if isEmptyStructuredArrayInput(v0, args[0]) { return .scalar(.error(FormulaErrors.calc)) }
        // M7 lat 431: loi tham chieu cua phan hop nhat (giao rong
        // #NULL!, cot/bang la #REF!) lan ca lan goi nhu Excel —
        // hop nhat chua giao rong khong phai mang co o loi de sap
        // xep/loc (tien le lat 418/430 + guong lat 422 tran).
        if let uerr = dynamicUnionPartError(args[0]) { return .scalar(.error(uerr)) }
        // M7 lat 431: kich thuoc nguon LOGIC — EXPAND(A:A,3) thu hep
        // so voi 1048576 hang nen #VALUE!.
        guard let lg = logicalGrid(v0, args[0]), lg.rows > 0, lg.cols > 0 else {
            return .scalar(.error(FormulaErrors.value))
        }
        let srcRows = lg.rows, srcCols = lg.cols
        let rv = scalar(eval(args[1]))
        if case .error(let e) = rv { return .scalar(.error(e)) }
        guard let rows = intFromScalar(rv), rows >= 1 else {
            return .scalar(.error(FormulaErrors.value))
        }
        var cols = srcCols
        if args.count >= 3, args[2] != .empty {
            let cv = scalar(eval(args[2]))
            if case .error(let e) = cv { return .scalar(.error(e)) }
            guard let c = intFromScalar(cv), c >= 1 else {
                return .scalar(.error(FormulaErrors.value))
            }
            cols = c
        }
        var pad: CellValue = .error(FormulaErrors.na)
        if args.count == 4, args[3] != .empty {
            let pv = scalar(eval(args[3]))
            if case .error(let e) = pv { return .scalar(.error(e)) }
            pad = pv
        }
        guard rows >= srcRows, cols >= srcCols else {
            return .scalar(.error(FormulaErrors.value))
        }
        guard Double(rows) * Double(cols) <= 4_000_000 else {
            return .scalar(.error(FormulaErrors.calc))
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                line.append(i < srcRows && j < srcCols ? lg.cell(i, j) : pad)
            }
            out.append(line)
        }
        return .array(out)
    }

    // MARK: Hàm mảng động — GROUPBY (M7 lát 38, INBOX-MAC #17)

    /// Hàm tổng hợp của GROUPBY: tên hàm có sẵn (eta-reduced lambda như SUM)
    /// hoặc lambda 1 tham số nhận cột giá trị của nhóm.
    private enum GroupAggregate {
        case builtin(String)
        case lambda(params: [String], body: FormulaExpr, captured: [String: EvalValue])
    }

    /// Tên hàm tổng hợp có sẵn của GROUPBY (Microsoft Support, "GROUPBY
    /// function"): tên viết hoa → tên chuẩn. STDEV/VAR chấp nhận cả dạng rút
    /// gọn (STDEV = STDEV.S, VAR = VAR.S).
    private static let groupAggregates: [String: String] = [
        "SUM": "SUM", "AVERAGE": "AVERAGE", "COUNT": "COUNT", "COUNTA": "COUNTA",
        "MAX": "MAX", "MIN": "MIN", "PRODUCT": "PRODUCT", "MEDIAN": "MEDIAN",
        "PERCENTOF": "PERCENTOF",
        "STDEV": "STDEV", "STDEV.S": "STDEV", "STDEVP": "STDEVP", "STDEV.P": "STDEVP",
        "VAR": "VAR", "VAR.S": "VAR", "VARP": "VARP", "VAR.P": "VARP",
    ]

    /// Khóa nhóm của GROUPBY: như uniqueKey nhưng chuỗi PHÂN BIỆT hoa/thường
    /// (Excel: "Cable" và "cable" là hai nhóm khác nhau — khác UNIQUE).
    private static func groupKey(_ v: CellValue) -> String {
        switch v {
        case .empty: return "E"
        case .number(let d): return "N\(d == 0 ? 0 : d)"
        case .string(let s): return "S\(s)"
        case .bool(let b): return "B\(b)"
        case .error(let e): return "X\(e)"
        }
    }

    private static func sampleStdev(_ xs: [Double]) -> Double {
        let mean = xs.reduce(0, +) / Double(xs.count)
        let ss = xs.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }
        return (ss / Double(xs.count - 1)).squareRoot()
    }

    private static func populationStdev(_ xs: [Double]) -> Double {
        let mean = xs.reduce(0, +) / Double(xs.count)
        let ss = xs.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }
        return (ss / Double(xs.count)).squareRoot()
    }

    /// M7 lát 237: phương sai tính trực tiếp hai lượt (trung bình rồi tổng
    /// bình phương độ lệch), cùng công thức với VAR.S/VAR.P — tránh nhiễu
    /// 1 ulp của đường căn-bậc-hai-rồi-bình-phương (SUBTOTAL(10,[2,3]) đã
    /// trả 0.5000000000000001 thay vì 0.5).
    private static func sampleVariance(_ xs: [Double]) -> Double {
        let mean = xs.reduce(0, +) / Double(xs.count)
        let ss = xs.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }
        return ss / Double(xs.count - 1)
    }

    private static func populationVariance(_ xs: [Double]) -> Double {
        let mean = xs.reduce(0, +) / Double(xs.count)
        let ss = xs.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }
        return ss / Double(xs.count)
    }

    /// Tổng hợp một cột giá trị của GROUPBY (ngữ nghĩa như aggregate() với
    /// đối số từ vùng: chữ/logic/rỗng bị bỏ qua, trừ COUNT/COUNTA; lỗi trong
    /// giá trị trả về như ô lỗi để tầng trên giữ nguyên trong lưới). PERCENTOF
    /// không xử lý ở đây (cần tổng chung, xem groupBy).
    /// Tổng hợp dùng chung cho GROUPBY và cho SUBTOTAL/AGGREGATE (M7 lát 72).
    /// `vals` kèm cờ "đối số trực tiếp": chữ/logic trực tiếp được ép số (không ép
    /// được thì hàm dùng số trả #VALUE!), chữ/logic trong vùng thì bỏ qua (trừ
    /// COUNTA vẫn đếm). Lỗi trong vùng lan truyền (trừ COUNT/COUNTA).
    static func groupAggregate(_ fn: String, _ vals: [(CellValue, Bool)]) -> CellValue {
        var nums: [Double] = []
        var nonEmpty = 0
        var firstError: CellValue? = nil
        var directBadValue = false
        for (v, direct) in vals {
            switch v {
            case .error:
                if firstError == nil { firstError = v }
                nonEmpty += 1
            case .number(let d): nums.append(d); nonEmpty += 1
            case .bool(let b):
                nonEmpty += 1
                if direct { nums.append(b ? 1 : 0) }
            case .string(let s):
                nonEmpty += 1
                if direct {
                    let t = s.trimmingCharacters(in: .whitespaces)
                    if let d = Double(t), d.isFinite { nums.append(d) } else { directBadValue = true }
                }
            case .empty: break
            }
        }
        switch fn {
        case "SUM":
            if let e = firstError { return e }
            if directBadValue { return .error(FormulaErrors.value) }
            return .number(nums.reduce(0, +))
        case "AVERAGE":
            if let e = firstError { return e }
            if directBadValue { return .error(FormulaErrors.value) }
            guard !nums.isEmpty else { return .error(FormulaErrors.div0) }
            return .number(nums.reduce(0, +) / Double(nums.count))
        case "COUNT": return .number(Double(nums.count))
        case "COUNTA": return .number(Double(nonEmpty))
        case "MAX":
            if let e = firstError { return e }
            if directBadValue { return .error(FormulaErrors.value) }
            return .number(nums.max() ?? 0)
        case "MIN":
            if let e = firstError { return e }
            if directBadValue { return .error(FormulaErrors.value) }
            return .number(nums.min() ?? 0)
        case "PRODUCT":
            if let e = firstError { return e }
            if directBadValue { return .error(FormulaErrors.value) }
            return .number(nums.reduce(1, *))
        case "MEDIAN":
            if let e = firstError { return e }
            if directBadValue { return .error(FormulaErrors.value) }
            guard !nums.isEmpty else { return .error(FormulaErrors.num) }
            let s = nums.sorted()
            let m = s.count / 2
            return .number(s.count % 2 == 1 ? s[m] : (s[m - 1] + s[m]) / 2)
        case "MODE", "MODE.SNGL":
            if let e = firstError { return e }
            if directBadValue { return .error(FormulaErrors.value) }
            var counts: [Double: Int] = [:]
            var firstSeen: [Double: Int] = [:]
            for (i, v) in nums.enumerated() {
                counts[v, default: 0] += 1
                if firstSeen[v] == nil { firstSeen[v] = i }
            }
            guard let best = counts.max(by: { x, y in
                if x.value != y.value { return x.value < y.value }
                return (firstSeen[x.key] ?? 0) > (firstSeen[y.key] ?? 0)
            }), best.value > 1 else { return .error(FormulaErrors.na) }
            return .number(best.key)
        case "STDEV", "STDEV.S":
            if let e = firstError { return e }
            if directBadValue { return .error(FormulaErrors.value) }
            guard nums.count >= 2 else { return .error(FormulaErrors.div0) }
            return .number(Self.sampleStdev(nums))
        case "STDEVP", "STDEV.P":
            if let e = firstError { return e }
            if directBadValue { return .error(FormulaErrors.value) }
            guard !nums.isEmpty else { return .error(FormulaErrors.div0) }
            return .number(Self.populationStdev(nums))
        case "VAR", "VAR.S":
            if let e = firstError { return e }
            if directBadValue { return .error(FormulaErrors.value) }
            guard nums.count >= 2 else { return .error(FormulaErrors.div0) }
            return .number(Self.sampleVariance(nums))
        case "VARP", "VAR.P":
            if let e = firstError { return e }
            if directBadValue { return .error(FormulaErrors.value) }
            guard !nums.isEmpty else { return .error(FormulaErrors.div0) }
            return .number(Self.populationVariance(nums))
        default: return .error(FormulaErrors.value)
        }
    }

    /// Tổng hợp một cột giá trị của một nhóm/tổng trên một tập hàng (dùng cho
    /// GROUPBY). PERCENTOF tính như SUM ở bước này, chia cho tổng chung sau.
    /// M7 lát 395: trả nil khi LAMBDA tổng hợp trả MẢNG nhiều ô — tầng trên
    /// trả #CALC! cho toàn bộ GROUPBY/PIVOTBY như Excel (mảng lồng nhau),
    /// thay vì #VALUE! từng ô như trước.
    private func groupAggregateColumn(_ agg: GroupAggregate, _ valGrid: [[CellValue]],
                                      _ col: Int, _ rows: [Int]) -> CellValue? {
        switch agg {
        case .builtin(let fn):
            let vals = rows.map { valGrid[$0][col] }
            return Self.groupAggregate(fn == "PERCENTOF" ? "SUM" : fn, vals.map { ($0, false) })
        case .lambda(let p, let b, let c):
            let column = rows.map { [valGrid[$0][col]] }
            let r = applyLambdaValues(params: p, body: b, captured: c, values: [.array(column)])
            guard let cell = singleCellValue(r) else {
                if case .error(let e) = lambdaStructureError(r), e == FormulaErrors.calc { return nil }
                return lambdaStructureError(r)
            }
            return cell
        }
    }

    /// Phân tích đối số function của GROUPBY/PIVOTBY (M7 lát 39, INBOX-MAC #17):
    /// tên trần, biến LET/tên định nghĩa chứa lambda, hoặc biểu thức LAMBDA.
    /// Trả (nil, lỗi) khi lỗi cần lan truyền nguyên vẹn (tên lạ → #NAME? như
    /// Excel, qua eval); (nil, nil) = đối số không dùng được → #VALUE!.
    private func parseGroupAggregate(_ expr: FormulaExpr) -> (agg: GroupAggregate?, error: CellValue?) {
        if case .name(let n) = expr {
            let key = n.uppercased()
            if let v = env[key] {
                guard case .lambda(let p, let b, let c) = v else { return (nil, nil) }
                return (.lambda(params: p, body: b, captured: c), nil)
            } else if let canon = Self.groupAggregates[key] {
                return (.builtin(canon), nil)
            } else {
                let v = eval(expr)
                if case .scalar(let c) = v, case .error = c { return (nil, c) }
                guard case .lambda(let p, let b, let c) = v else { return (nil, nil) }
                return (.lambda(params: p, body: b, captured: c), nil)
            }
        } else {
            let (lam, lamErr) = lambdaFromArg(expr)
            if let e = lamErr { return (nil, e) }
            guard let lam, lam.params.count == 1 else { return (nil, nil) }
            return (.lambda(params: lam.params, body: lam.body, captured: lam.captured), nil)
        }
    }

    /// GROUPBY(row_fields, values, function, [field_headers], [total_depth],
    /// [sort_order], [filter_array], [field_relationship]) — tóm tắt dữ liệu theo
    /// nhóm (ngữ nghĩa theo Microsoft Support "GROUPBY function" + Ablebits/
    /// Exceljet; đối chiếu COM thật là việc của Windows ở cổng M1 #11):
    /// - function: tên hàm tổng hợp trần (SUM, AVERAGE, COUNT, COUNTA, MAX, MIN,
    ///   PRODUCT, MEDIAN, PERCENTOF, STDEV/STDEV.S, STDEVP/STDEV.P, VAR/VAR.S,
    ///   VARP/VAR.P) hoặc LAMBDA 1 tham số nhận cột giá trị của nhóm. Tên lạ
    ///   → #NAME? như Excel; vector nhiều hàm (HSTACK(SUM, AVERAGE)) → #VALUE!
    ///   (lát sau — cần lambda sống được trong mảng).
    /// - field_headers: bỏ trống = tự đoán (giá trị đầu là chữ và giá trị thứ
    ///   hai là số → có tiêu đề; tiêu đề chỉ hiện khi có ≥ 2 cột khóa); 0 =
    ///   không tiêu đề; 1 = có, không hiện; 2 = không có, sinh "Row Field i"/
    ///   "Value j"; 3 = có, hiện.
    /// - total_depth: bỏ trống = 1 (tổng chung cuối); 0 = không tổng; 1 = tổng
    ///   chung cuối ("Total"); -1 = tổng chung đầu; 2/-2 = thêm tổng phụ sau/
    ///   trước mỗi nhóm tiền tố (cần ≥ 2 cột khóa, không thì #VALUE!; cột khóa
    ///   sâu hơn để trống). Độ sâu |n| > 2 → #VALUE! (lát sau).
    /// - sort_order: bỏ trống = tăng dần theo các cột khóa; số = cột kết quả
    ///   (khóa rồi giá trị), âm = giảm dần; mảng 1 chiều = sắp nhiều cột khóa.
    /// - filter_array: mảng logic 1 chiều dài bằng số hàng của row_fields
    ///   (kể cả hàng tiêu đề nếu có — cờ của hàng tiêu đề bị bỏ qua); rỗng =
    ///   FALSE; lỗi lan ra; sai hình/dài → #VALUE!; lọc hết hàng → #CALC!.
    /// - field_relationship: chỉ nhận 0/bỏ trống (Hierarchy); 1 (Table) →
    ///   #VALUE! (lát sau).
    /// Nhóm theo đúng giá trị khóa (chuỗi phân biệt hoa/thường); khóa lỗi giữ
    /// nguyên ô lỗi trong kết quả; lỗi trong cột giá trị chỉ nằm ở ô tổng hợp
    /// của nhóm đó (như MAP giữ lỗi theo ô), không phá cả công thức; lệch số
    /// hàng giữa row_fields và values → #VALUE!.
    private func groupBy(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard (3...8).contains(args.count) else { return bad }
        let keyV = eval(args[0])
        // M7 lát 403: đối số lỗi vô hướng (vd. tham chiếu cấu trúc
        // cột lạ #REF!) lan nguyên vẹn như Excel, không bị ép thành
        // lưới 1 ô rồi #VALUE! lệch hàng.
        if case .scalar(let kc) = keyV, case .error(let e) = kc { return .scalar(.error(e)) }
        // M7 lat 418: hop nhat chua phan loi tham chieu (giao rong
        // #NULL!, cot la #REF!) lan loi do — nhu doi so vo huong o
        // tren; o loi du lieu trong vung that van nhom theo o.
        if let e = firstStackedRefError(of: args[0]) { return .scalar(.error(e)) }
        if isPlain3DBlocked(keyV, args[0]) { return bad }
        guard let keyGrid = materialize(keyV), !keyGrid.isEmpty,
              let keyCols = keyGrid.first?.count, keyCols > 0,
              keyGrid.allSatisfy({ $0.count == keyCols }) else { return bad }
        let valV = eval(args[1])
        if case .scalar(let vc) = valV, case .error(let e) = vc { return .scalar(.error(e)) }
        if let e = firstStackedRefError(of: args[1]) { return .scalar(.error(e)) }
        if isPlain3DBlocked(valV, args[1]) { return bad }
        guard let valGrid = materialize(valV), !valGrid.isEmpty,
              let valCols = valGrid.first?.count, valCols > 0,
              valGrid.allSatisfy({ $0.count == valCols }) else { return bad }
        guard keyGrid.count == valGrid.count else { return bad }

        // Đối số function: tên trần, biến LET/tên định nghĩa chứa lambda, hoặc LAMBDA.
        let (aggOpt, aggErr) = parseGroupAggregate(args[2])
        if let e = aggErr { return .scalar(e) }
        guard let agg = aggOpt else { return bad }

        // field_headers.
        var hasHeaders = false, showHeaders = false
        if args.count >= 4, args[3] != .empty {
            let v = scalar(eval(args[3]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = number(v), n.isFinite, n == n.rounded(.towardZero),
                  (0...3).contains(Int(n)) else { return bad }
            switch Int(n) {
            case 1: hasHeaders = true
            case 2: showHeaders = true
            case 3: hasHeaders = true; showHeaders = true
            default: break
            }
        } else if valGrid.count >= 2, case .string = valGrid[0][0], case .number = valGrid[1][0] {
            hasHeaders = true
            showHeaders = keyCols >= 2
        }

        // total_depth.
        var totalDepth = 1
        if args.count >= 5, args[4] != .empty {
            let v = scalar(eval(args[4]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = number(v), n.isFinite, n == n.rounded(.towardZero),
                  [-2, -1, 0, 1, 2].contains(Int(n)) else { return bad }
            totalDepth = Int(n)
        }
        if abs(totalDepth) == 2, keyCols < 2 { return bad }

        // sort_order.
        var sortKeys: [(col: Int, ascending: Bool)] = []
        if args.count >= 6, args[5] != .empty {
            let sortV = eval(args[5])
            if isPlain3DBlocked(sortV, args[5]) { return bad }
            guard let sg = materialize(sortV), !sg.isEmpty else { return bad }
            let flat: [CellValue]
            if sg.count == 1 { flat = sg[0] }
            else if sg[0].count == 1 { flat = sg.map { $0[0] } }
            else { return bad }
            guard !flat.isEmpty else { return bad }
            let totalCols = keyCols + valCols
            for c in flat {
                if case .error(let e) = c { return .scalar(.error(e)) }
                guard let n = number(c), n.isFinite, n == n.rounded(.towardZero),
                      n != 0, abs(n) <= Double(totalCols) else { return bad }
                let col = Int(abs(n))
                if flat.count > 1, col > keyCols { return bad }
                sortKeys.append((col: col - 1, ascending: n > 0))
            }
        } else {
            sortKeys = (0..<keyCols).map { ($0, true) }
        }

        // field_relationship (chỉ Hierarchy).
        if args.count == 8, args[7] != .empty {
            let v = scalar(eval(args[7]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = number(v), n == 0 else { return bad }
        }

        // Dữ liệu (bỏ hàng tiêu đề nếu có) + filter.
        let dataStart = hasHeaders ? 1 : 0
        guard keyGrid.count > dataStart else { return .scalar(.error(FormulaErrors.calc)) }
        let dataRows = keyGrid.count - dataStart
        var rowFlags = [Bool](repeating: true, count: dataRows)
        if args.count >= 7, args[6] != .empty {
            let filtV = eval(args[6])
            if isPlain3DBlocked(filtV, args[6]) { return bad }
            guard let fg = materialize(filtV), !fg.isEmpty else { return bad }
            let flags: [CellValue]
            if fg.count == 1 { flags = fg[0] }
            else if fg[0].count == 1 { flags = fg.map { $0[0] } }
            else { return bad }
            guard flags.count == keyGrid.count else { return bad }
            for i in 0..<dataRows {
                switch flags[dataStart + i] {
                case .bool(let b): rowFlags[i] = b
                case .empty: rowFlags[i] = false
                case .error(let e): return .scalar(.error(e))
                default: return bad
                }
            }
        }

        // Nhóm theo khóa (giữ thứ tự xuất hiện đầu tiên).
        var groupKeys: [[CellValue]] = []
        var groupRows: [[Int]] = []
        var groupIndex: [String: Int] = [:]
        for i in 0..<dataRows where rowFlags[i] {
            let r = dataStart + i
            let sig = keyGrid[r].map { Self.groupKey($0) }.joined(separator: "\u{1F}")
            if let gi = groupIndex[sig] {
                groupRows[gi].append(r)
            } else {
                groupIndex[sig] = groupKeys.count
                groupKeys.append(keyGrid[r])
                groupRows.append([r])
            }
        }
        guard !groupKeys.isEmpty else { return .scalar(.error(FormulaErrors.calc)) }
        let allRows = groupRows.flatMap { $0 }

        // Tổng hợp từng nhóm.
        var groupOut: [[CellValue]] = []
        groupOut.reserveCapacity(groupKeys.count)
        for g in groupKeys.indices {
            var line = groupKeys[g]
            for j in 0..<valCols {
                // M7 lát 395: LAMBDA trả mảng -> #CALC! toàn bộ như Excel.
                guard let cell = groupAggregateColumn(agg, valGrid, j, groupRows[g]) else {
                    return .scalar(.error(FormulaErrors.calc))
                }
                line.append(cell)
            }
            groupOut.append(line)
        }

        // PERCENTOF: chia mỗi tổng nhóm cho tổng chung của cột đó (lỗi/tổng 0
        // → ô lỗi trong cột, không phá cả công thức).
        if case .builtin("PERCENTOF") = agg {
            for j in 0..<valCols {
                let grand = groupAggregateColumn(agg, valGrid, j, allRows) ?? .error(FormulaErrors.calc)
                if case .error(let e) = grand {
                    for g in groupOut.indices { groupOut[g][keyCols + j] = .error(e) }
                    continue
                }
                guard case .number(let total) = grand, total != 0 else {
                    for g in groupOut.indices {
                        groupOut[g][keyCols + j] = .error(FormulaErrors.div0)
                    }
                    continue
                }
                for g in groupOut.indices {
                    if case .number(let s) = groupOut[g][keyCols + j] {
                        groupOut[g][keyCols + j] = .number(s / total)
                    }
                }
            }
        }

        // Sắp xếp các nhóm (ổn định); tổng/tổng phụ không tham gia sắp.
        let order = groupOut.indices.sorted { a, b in
            for (col, asc) in sortKeys {
                let c = Self.compareSortKey(groupOut[a][col], groupOut[b][col], ascending: asc)
                if c != 0 { return c < 0 }
            }
            return a < b
        }
        let sortedOut = order.map { groupOut[$0] }
        let sortedRows = order.map { groupRows[$0] }

        // Hàng tổng chung (chỉ tính khi cần).
        var grandRow: [CellValue] = []
        if totalDepth != 0 {
            grandRow = [.string("Total")] + [CellValue](repeating: .empty, count: keyCols - 1)
            for j in 0..<valCols {
                if case .builtin("PERCENTOF") = agg {
                    grandRow.append(.number(1))
                } else {
                    guard let cell = groupAggregateColumn(agg, valGrid, j, allRows) else {
                        return .scalar(.error(FormulaErrors.calc))
                    }
                    grandRow.append(cell)
                }
            }
        }

        // Lắp kết quả: tiêu đề, tổng đầu/cuối, nhóm + tổng phụ.
        var out: [[CellValue]] = []
        if showHeaders {
            if hasHeaders {
                out.append(keyGrid[0] + valGrid[0])
            } else {
                out.append((1...keyCols).map { CellValue.string("Row Field \($0)") }
                    + (1...valCols).map { CellValue.string("Value \($0)") })
            }
        }
        if totalDepth < 0 { out.append(grandRow) }
        if abs(totalDepth) == 2 {
            // Tổng phụ sau (2) / trước (-2) mỗi khối cùng tiền tố khóa.
            var i = 0
            while i < sortedOut.count {
                var k = i + 1
                while k < sortedOut.count,
                      sortedOut[k].prefix(keyCols - 1).map({ Self.groupKey($0) })
                        == sortedOut[i].prefix(keyCols - 1).map({ Self.groupKey($0) }) {
                    k += 1
                }
                var subRow: [CellValue] = Array(sortedOut[i].prefix(keyCols - 1))
                subRow.append(.empty)
                let blockRows = sortedRows[i..<k].flatMap { $0 }
                for j in 0..<valCols {
                    if case .builtin("PERCENTOF") = agg {
                        var sum = 0.0
                        var err: CellValue? = nil
                        for row in sortedOut[i..<k] {
                            switch row[keyCols + j] {
                            case .number(let d): sum += d
                            case .error(let e): if err == nil { err = .error(e) }
                            default: break
                            }
                        }
                        subRow.append(err ?? .number(sum))
                    } else {
                        guard let cell = groupAggregateColumn(agg, valGrid, j, blockRows) else {
                            return .scalar(.error(FormulaErrors.calc))
                        }
                        subRow.append(cell)
                    }
                }
                if totalDepth == -2 { out.append(subRow) }
                out.append(contentsOf: sortedOut[i..<k])
                if totalDepth == 2 { out.append(subRow) }
                i = k
            }
        } else {
            out.append(contentsOf: sortedOut)
        }
        if totalDepth > 0 { out.append(grandRow) }
        guard out.count * (keyCols + valCols) <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.calc))
        }
        return .array(out)
    }

    /// PIVOTBY(row_fields, col_fields, values, [function], [field_headers],
    /// [row_total_depth], [row_sort_order], [col_total_depth], [col_sort_order],
    /// [filter_array], [relative_to]) — bảng tổng hợp 2 chiều (ngữ nghĩa theo
    /// Microsoft Support "PIVOTBY function"; đối chiếu COM thật là việc của
    /// Windows ở cổng M1 #11). Dùng chung máy tổng hợp với GROUPBY (lát 38):
    /// cùng tập hàm (SUM…VARP, PERCENTOF, LAMBDA 1 tham số), cùng field_headers
    /// 0/1/2/3 + tự đoán, cùng filter_array, cùng quy tắc lỗi theo ô.
    /// - function bỏ trống = SUM. Tên lạ → #NAME? như Excel.
    /// - row_total_depth / col_total_depth: 0 = không tổng; ±1 = tổng chung
    ///   (cuối/đầu); ±2 = thêm tổng phụ sau/trước mỗi khối tiền tố (cần ≥ 2 cột
    ///   khóa trên trục đó, không thì #VALUE!); |n| > 2 → #VALUE!. Mặc định 1/1.
    /// - row_sort_order / col_sort_order: bỏ trống = tăng dần theo các cột khóa
    ///   của trục; số = cột khóa (âm = giảm dần); mảng 1 chiều = sắp nhiều cột
    ///   khóa; số ngoài phạm vi cột khóa → #VALUE!.
    /// - filter_array: như GROUPBY (dài bằng số hàng của row_fields, kể cả hàng
    ///   tiêu đề nếu có; lọc hết hàng → #CALC!).
    /// - relative_to: chỉ có nghĩa với PERCENTOF: 0/bỏ trống = theo tổng chung,
    ///   1 = theo tổng hàng, 2 = theo tổng cột; khác → #VALUE!; hàm khác bỏ qua.
    /// Bố cục kết quả (tự định nghĩa, ghi rõ để đối chiếu COM sau):
    /// - Cột: [cột khóa hàng] + [mỗi nhóm cột × mỗi cột giá trị] + [tổng phụ cột
    ///   (nếu |col_total_depth| = 2)] + [cột tổng chung (nếu col_total_depth ≠ 0)].
    /// - Hàng: [hàng tiêu đề (nếu hiện)] + [mỗi nhóm hàng] + [hàng tổng phụ
    ///   (nếu |row_total_depth| = 2)] + [hàng tổng chung (nếu row_total_depth ≠ 0)].
    /// - Hàng tiêu đề (khi hiện): colCols hàng mức khóa cột (ô góc chỉ ghi tên
    ///   trường hàng ở hàng mức đầu, các mức sau để trống; mỗi nhóm cột ghi giá
    ///   trị khóa mức đó ở ô giá trị đầu, các ô giá trị còn lại để trống) + 1 hàng
    ///   tên giá trị (ô góc = tên trường hàng, mỗi nhóm cột lặp tên cột giá trị,
    ///   cột tổng/tổng phụ = "Total").
    /// - Hàng tổng chung: "Total" ở cột khóa hàng đầu, trống ở các cột khóa còn
    ///   lại. Cột tổng chung: tổng theo hàng. Góc tổng chung = tổng toàn bộ.
    /// - Lát này chưa hỗ trợ row_fields/col_fields rỗng (cần ít nhất 1 cột khóa
    ///   mỗi trục) — trả #VALUE!.
    private func pivotBy(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard (3...11).contains(args.count) else { return bad }
        guard args[0] != .empty, args[1] != .empty else { return bad }
        let rowV = eval(args[0])
        // M7 lát 403: đối số lỗi vô hướng lan nguyên vẹn (như GROUPBY).
        if case .scalar(let rc) = rowV, case .error(let e) = rc { return .scalar(.error(e)) }
        // M7 lat 418: hop nhat chua phan loi tham chieu lan loi do
        // (nhu GROUPBY lat 418).
        if let e = firstStackedRefError(of: args[0]) { return .scalar(.error(e)) }
        if isPlain3DBlocked(rowV, args[0]) { return bad }
        guard let rowGrid = materialize(rowV), !rowGrid.isEmpty,
              let rowCols = rowGrid.first?.count, rowCols > 0,
              rowGrid.allSatisfy({ $0.count == rowCols }) else { return bad }
        let colV = eval(args[1])
        if case .scalar(let cc) = colV, case .error(let e) = cc { return .scalar(.error(e)) }
        if let e = firstStackedRefError(of: args[1]) { return .scalar(.error(e)) }
        if isPlain3DBlocked(colV, args[1]) { return bad }
        guard let colGrid = materialize(colV), !colGrid.isEmpty,
              let colCols = colGrid.first?.count, colCols > 0,
              colGrid.allSatisfy({ $0.count == colCols }) else { return bad }
        let valV = eval(args[2])
        if case .scalar(let vc) = valV, case .error(let e) = vc { return .scalar(.error(e)) }
        if let e = firstStackedRefError(of: args[2]) { return .scalar(.error(e)) }
        if isPlain3DBlocked(valV, args[2]) { return bad }
        guard let valGrid = materialize(valV), !valGrid.isEmpty,
              let valCols = valGrid.first?.count, valCols > 0,
              valGrid.allSatisfy({ $0.count == valCols }) else { return bad }
        guard rowGrid.count == colGrid.count, rowGrid.count == valGrid.count else { return bad }

        // function: bỏ trống = SUM.
        let agg: GroupAggregate
        if args.count >= 4, args[3] != .empty {
            let (aggOpt, aggErr) = parseGroupAggregate(args[3])
            if let e = aggErr { return .scalar(e) }
            guard let aggOpt else { return bad }
            agg = aggOpt
        } else {
            agg = .builtin("SUM")
        }

        // field_headers (như GROUPBY, tự đoán trên valGrid; chỉ hiện khi ≥ 2 cột khóa).
        var hasHeaders = false, showHeaders = false
        if args.count >= 5, args[4] != .empty {
            let v = scalar(eval(args[4]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = number(v), n.isFinite, n == n.rounded(.towardZero),
                  (0...3).contains(Int(n)) else { return bad }
            switch Int(n) {
            case 1: hasHeaders = true
            case 2: showHeaders = true
            case 3: hasHeaders = true; showHeaders = true
            default: break
            }
        } else if valGrid.count >= 2, case .string = valGrid[0][0], case .number = valGrid[1][0] {
            hasHeaders = true
            showHeaders = rowCols >= 2 || colCols >= 2
        }

        // row_total_depth / col_total_depth (mặc định 1).
        var rowDepth = 1
        if args.count >= 6, args[5] != .empty {
            let v = scalar(eval(args[5]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = number(v), n.isFinite, n == n.rounded(.towardZero),
                  [-2, -1, 0, 1, 2].contains(Int(n)) else { return bad }
            rowDepth = Int(n)
        }
        if abs(rowDepth) == 2, rowCols < 2 { return bad }
        var colDepth = 1
        if args.count >= 8, args[7] != .empty {
            let v = scalar(eval(args[7]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = number(v), n.isFinite, n == n.rounded(.towardZero),
                  [-2, -1, 0, 1, 2].contains(Int(n)) else { return bad }
            colDepth = Int(n)
        }
        if abs(colDepth) == 2, colCols < 2 { return bad }

        // sort_order cho một trục: số = cột khóa (âm = giảm dần), mảng 1 chiều
        // = sắp nhiều cột khóa; bỏ trống = tăng dần theo mọi cột khóa.
        func parseSort(_ idx: Int, _ keyCols: Int) -> (keys: [(col: Int, ascending: Bool)]?, error: CellValue?) {
            if args.count <= idx || args[idx] == .empty {
                return ((0..<keyCols).map { ($0, true) }, nil)
            }
            let sortV = eval(args[idx])
            if isPlain3DBlocked(sortV, args[idx]) { return (nil, nil) }
            guard let sg = materialize(sortV), !sg.isEmpty else { return (nil, nil) }
            let flat: [CellValue]
            if sg.count == 1 { flat = sg[0] }
            else if sg[0].count == 1 { flat = sg.map { $0[0] } }
            else { return (nil, nil) }
            guard !flat.isEmpty else { return (nil, nil) }
            var keys: [(col: Int, ascending: Bool)] = []
            for c in flat {
                if case .error(let e) = c { return (nil, .error(e)) }
                guard let n = number(c), n.isFinite, n == n.rounded(.towardZero),
                      n != 0, abs(n) <= Double(keyCols) else { return (nil, nil) }
                keys.append((col: Int(abs(n)) - 1, ascending: n > 0))
            }
            return (keys, nil)
        }
        let (rowSort, rowSortErr) = parseSort(6, rowCols)
        if let e = rowSortErr { return .scalar(e) }
        guard let rowSort else { return bad }
        let (colSort, colSortErr) = parseSort(8, colCols)
        if let e = colSortErr { return .scalar(e) }
        guard let colSort else { return bad }

        // Dữ liệu (bỏ hàng tiêu đề nếu có) + filter (như GROUPBY).
        let dataStart = hasHeaders ? 1 : 0
        guard rowGrid.count > dataStart else { return .scalar(.error(FormulaErrors.calc)) }
        let dataRows = rowGrid.count - dataStart
        var rowFlags = [Bool](repeating: true, count: dataRows)
        if args.count >= 10, args[9] != .empty {
            let filtV = eval(args[9])
            if isPlain3DBlocked(filtV, args[9]) { return bad }
            guard let fg = materialize(filtV), !fg.isEmpty else { return bad }
            let flags: [CellValue]
            if fg.count == 1 { flags = fg[0] }
            else if fg[0].count == 1 { flags = fg.map { $0[0] } }
            else { return bad }
            guard flags.count == rowGrid.count else { return bad }
            for i in 0..<dataRows {
                switch flags[dataStart + i] {
                case .bool(let b): rowFlags[i] = b
                case .empty: rowFlags[i] = false
                case .error(let e): return .scalar(.error(e))
                default: return bad
                }
            }
        }

        // relative_to (chỉ có nghĩa với PERCENTOF).
        var relativeTo = 0
        if args.count >= 11, args[10] != .empty {
            let v = scalar(eval(args[10]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = number(v), n.isFinite, n == n.rounded(.towardZero),
                  (0...2).contains(Int(n)) else { return bad }
            relativeTo = Int(n)
        }

        // Nhóm theo khóa trên một trục (giữ thứ tự xuất hiện đầu tiên).
        func groupAxis(_ grid: [[CellValue]]) -> (keys: [[CellValue]], rows: [[Int]]) {
            var keys: [[CellValue]] = []
            var rows: [[Int]] = []
            var index: [String: Int] = [:]
            for i in 0..<dataRows where rowFlags[i] {
                let r = dataStart + i
                let sig = grid[r].map { Self.groupKey($0) }.joined(separator: "\u{1F}")
                if let gi = index[sig] {
                    rows[gi].append(r)
                } else {
                    index[sig] = keys.count
                    keys.append(grid[r])
                    rows.append([r])
                }
            }
            return (keys, rows)
        }
        let (rowKeysRaw, rowRowsRaw) = groupAxis(rowGrid)
        let (colKeysRaw, colRowsRaw) = groupAxis(colGrid)
        guard !rowKeysRaw.isEmpty, !colKeysRaw.isEmpty else { return .scalar(.error(FormulaErrors.calc)) }

        // Sắp xếp các nhóm (ổn định).
        func sortedGroups(_ keys: [[CellValue]], _ rows: [[Int]],
                          _ sortKeys: [(col: Int, ascending: Bool)]) -> (keys: [[CellValue]], rows: [[Int]]) {
            let order = keys.indices.sorted { a, b in
                for (col, asc) in sortKeys {
                    let c = Self.compareSortKey(keys[a][col], keys[b][col], ascending: asc)
                    if c != 0 { return c < 0 }
                }
                return a < b
            }
            return (order.map { keys[$0] }, order.map { rows[$0] })
        }
        let (rowKeys, rowRows) = sortedGroups(rowKeysRaw, rowRowsRaw, rowSort)
        let (colKeys, colRows) = sortedGroups(colKeysRaw, colRowsRaw, colSort)
        let allRows = rowRows.flatMap { $0 }

        // Đoạn hàng/cột: (nhãn, hàng nguồn, tổng phụ?, tổng chung?).
        typealias Segment = (label: [CellValue], rows: [Int], isSubtotal: Bool, isGrand: Bool)
        func buildSegments(_ keys: [[CellValue]], _ rows: [[Int]], _ keyCols: Int, _ depth: Int) -> [Segment] {
            var segs: [Segment] = []
            if abs(depth) == 2 {
                var i = 0
                while i < keys.count {
                    var k = i + 1
                    while k < keys.count,
                          keys[k].prefix(keyCols - 1).map({ Self.groupKey($0) })
                            == keys[i].prefix(keyCols - 1).map({ Self.groupKey($0) }) {
                        k += 1
                    }
                    let blockRows = rows[i..<k].flatMap { $0 }
                    let sub: Segment = (label: Array(keys[i].prefix(keyCols - 1)) + [.empty],
                                        rows: blockRows, isSubtotal: true, isGrand: false)
                    if depth == -2 { segs.append(sub) }
                    for g in i..<k { segs.append((label: keys[g], rows: rows[g], isSubtotal: false, isGrand: false)) }
                    if depth == 2 { segs.append(sub) }
                    i = k
                }
            } else {
                for g in keys.indices {
                    segs.append((label: keys[g], rows: rows[g], isSubtotal: false, isGrand: false))
                }
            }
            if depth != 0 {
                let grand: Segment = (label: [.string("Total")] + [CellValue](repeating: .empty, count: keyCols - 1),
                                      rows: rows.flatMap { $0 }, isSubtotal: false, isGrand: true)
                if depth < 0 { segs.insert(grand, at: 0) } else { segs.append(grand) }
            }
            return segs
        }
        let rowSegs = buildSegments(rowKeys, rowRows, rowCols, rowDepth)
        let colSegs = buildSegments(colKeys, colRows, colCols, colDepth)

        // Tổng hợp một ô: giao của hàng nguồn của đoạn hàng và đoạn cột.
        // PERCENTOF tính như SUM rồi chia cho mẫu số theo relative_to.
        func pivotCell(_ rSeg: Segment, _ cSeg: Segment, _ j: Int) -> CellValue? {
            let cSet = Set(cSeg.rows)
            let rows = rSeg.rows.filter { cSet.contains($0) }
            // M7 lát 395: LAMBDA trả mảng -> nil -> #CALC! toàn bộ như Excel.
            guard let v = groupAggregateColumn(agg, valGrid, j, rows) else { return nil }
            guard case .builtin("PERCENTOF") = agg else { return v }
            if case .error(let e) = v { return .error(e) }
            let denomRows: [Int]
            switch relativeTo {
            case 1: denomRows = rSeg.rows
            case 2: denomRows = cSeg.rows
            default: denomRows = allRows
            }
            let d = groupAggregateColumn(.builtin("SUM"), valGrid, j, denomRows) ?? .error(FormulaErrors.calc)
            if case .error(let e) = d { return .error(e) }
            guard case .number(let total) = d, total != 0 else { return .error(FormulaErrors.div0) }
            guard case .number(let s) = v else { return .error(FormulaErrors.div0) }
            return .number(s / total)
        }

        let rowHeaderNames: [CellValue] = hasHeaders ? rowGrid[0]
            : (1...rowCols).map { CellValue.string("Row Field \($0)") }
        let valHeaderNames: [CellValue] = hasHeaders ? valGrid[0]
            : (1...valCols).map { CellValue.string("Value \($0)") }

        // Lắp kết quả.
        var out: [[CellValue]] = []
        if showHeaders {
            for h in 0..<colCols {
                var line: [CellValue] = h == 0 ? rowHeaderNames
                    : [CellValue](repeating: .empty, count: rowCols)
                for cSeg in colSegs {
                    line.append(cSeg.isGrand ? .empty : cSeg.label[h])
                    line.append(contentsOf: [CellValue](repeating: .empty, count: valCols - 1))
                }
                out.append(line)
            }
            var line: [CellValue] = rowHeaderNames
            for cSeg in colSegs {
                if cSeg.isGrand || cSeg.isSubtotal {
                    line.append(contentsOf: [CellValue](repeating: .string("Total"), count: valCols))
                } else {
                    line.append(contentsOf: valHeaderNames)
                }
            }
            out.append(line)
        }
        for rSeg in rowSegs {
            var line: [CellValue] = rSeg.label
            for cSeg in colSegs {
                for j in 0..<valCols {
                    guard let cell = pivotCell(rSeg, cSeg, j) else {
                        return .scalar(.error(FormulaErrors.calc))
                    }
                    line.append(cell)
                }
            }
            out.append(line)
        }
        guard out.count * (rowCols + colSegs.count * valCols) <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.calc))
        }
        return .array(out)
    }

    // MARK: Hàm mảng động — SORT / FILTER / UNIQUE (M7 lát 19, INBOX-MAC #17)

    /// Chuyển vị một lưới (dùng cho by_col của SORT/UNIQUE).
    private static func transposeGrid(_ grid: [[CellValue]]) -> [[CellValue]] {
        guard let cols = grid.first?.count, cols > 0 else { return grid }
        var out: [[CellValue]] = Array(repeating: [], count: cols)
        for j in 0..<cols {
            var line: [CellValue] = []
            line.reserveCapacity(grid.count)
            for i in 0..<grid.count { line.append(grid[i][j]) }
            out[j] = line
        }
        return out
    }

    /// Thứ tự sắp xếp của Excel: số < chuỗi < logic < lỗi < rỗng (rỗng luôn cuối,
    /// cả khi giảm dần — thứ tự giảm chỉ đảo chiều các hạng còn lại).
    private static func sortRank(_ v: CellValue) -> Int {
        switch v {
        case .number: return 0
        case .string: return 1
        case .bool: return 2
        case .error: return 3
        case .empty: return 4
        }
    }

    /// So sánh hai khóa sắp xếp: <0 nếu a trước b, 0 nếu bằng, >0 nếu a sau b.
    private static func compareSortKey(_ a: CellValue, _ b: CellValue, ascending: Bool) -> Int {
        if case .empty = a, case .empty = b { return 0 }
        if case .empty = a { return 1 }
        if case .empty = b { return -1 }
        let ra = sortRank(a), rb = sortRank(b)
        var c: Int
        if ra != rb { c = ra < rb ? -1 : 1 }
        else if case (.error(let x), .error(let y)) = (a, b) {
            c = x.compare(y, options: [.caseInsensitive]) == .orderedAscending ? -1
                : (x.compare(y, options: [.caseInsensitive]) == .orderedDescending ? 1 : 0)
        } else { c = compare(a, b) }
        return ascending ? c : -c
    }

    /// Đọc một đối số logic (TRUE/FALSE, số ≠ 0 → TRUE như IF); trả .error nếu
    /// đối số đã là lỗi hoặc không đổi được sang logic.
    private func boolArg(_ expr: FormulaExpr) -> CellValue {
        let v = scalar(eval(expr))
        if case .error = v { return v }
        guard let b = bool(v) else { return .error(FormulaErrors.value) }
        return .bool(b)
    }

    /// SORT(mảng, [chỉ_mục_sắp=1], [thứ_tự=1], [theo_cột=FALSE]): sắp xếp hàng theo
    /// cột khóa (hoặc cột theo hàng khóa khi theo_cột=TRUE), ổn định. Chỉ mục ngoài
    /// phạm vi, không phải số nguyên ≥ 1, thứ tự khác ±1 → #VALUE!; lỗi trong đối
    /// số lan truyền nguyên vẹn.
    /// M7 lat 419: tham chieu cau truc 0 hang du lieu danh gia ra o
    /// trong vo huong (lat 103: SUM = 0) nhung lam doi so mang cho ham
    /// dong thi la mang rong -> Excel #CALC! (SORT/UNIQUE/TAKE... tren
    /// bang khong co hang du lieu); materialize rut o trong thanh luoi
    /// 1x1 nen phai bat truoc khi materialize. `.areas` rong (hop nhat
    /// toan phan rong) cung la mang rong.
    private func isEmptyStructuredArrayInput(_ v: EvalValue, _ e: FormulaExpr) -> Bool {
        // Chi tham chieu cau truc truc tiep 0 hang: hop nhat da vung
        // (.areas) giu #VALUE! nhu khoa lat 415 (ham dong tu choi tham
        // chieu da vung), khong doi thanh #CALC!.
        guard case .scalar(.empty) = v, case .structuredRef = e else { return false }
        return true
    }

    private func sortArray(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard (1...4).contains(args.count) else { return bad }
        // M7 lát 130: lỗi vô hướng của đầu vào (vd. tràn bị chặn → #SPILL!)
        // lan nguyên vẹn, không bị rút thành lưới lỗi 1×1 rồi sắp như thường
        // (cùng mẫu lát 129 cho TAKE/DROP/…).
        let v0 = eval(args[0])
        if case .scalar(let c) = v0, case .error(let e) = c { return .scalar(.error(e)) }
        // M7 lat 419: mang rong tu tham chieu cau truc 0 hang -> #CALC! nhu Excel.
        if isEmptyStructuredArrayInput(v0, args[0]) { return .scalar(.error(FormulaErrors.calc)) }
        // M7 lat 431: loi tham chieu cua phan hop nhat (giao rong
        // #NULL!, cot/bang la #REF!) lan ca lan goi nhu Excel —
        // hop nhat chua giao rong khong phai mang co o loi de sap
        // xep/loc (tien le lat 418/430 + guong lat 422 tran).
        if let uerr = dynamicUnionPartError(args[0]) { return .scalar(.error(uerr)) }
        // M7 lat 431: kich thuoc logic day du (toan cot 1048576 hang)
        // — sap luoi cat roi dem hang trong (o trong luon cuoi ca hai
        // chieu nhu compareSortKey) toi kich thuoc logic.
        guard let lg = logicalGrid(v0, args[0]), lg.rows > 0, lg.cols > 0 else { return bad }
        var sortIndex = 1.0, sortOrder = 1.0, byCol = false
        // M7 lát 287: đối số bỏ trống (SORT(mảng,,,TRUE)) lấy mặc định như
        // Excel — trước đây .empty rơi vào number() → #VALUE!.
        if args.count >= 2, args[1] != .empty {
            let v = scalar(eval(args[1]))
            if case .error = v { return .scalar(v) }
            guard let n = number(v), n.isFinite else { return bad }
            sortIndex = n
        }
        if args.count >= 3, args[2] != .empty {
            let v = scalar(eval(args[2]))
            if case .error = v { return .scalar(v) }
            guard let n = number(v), n.isFinite else { return bad }
            sortOrder = n
        }
        if args.count >= 4, args[3] != .empty {
            let bv = boolArg(args[3])
            guard case .bool(let b) = bv else { return .scalar(bv) }
            byCol = b
        }
        guard sortOrder == 1 || sortOrder == -1 else { return bad }
        guard sortIndex == sortIndex.rounded(.towardZero), sortIndex >= 1 else { return bad }
        let keyIdx = Int(sortIndex) - 1
        let ascending = sortOrder == 1
        if byCol {
            // Sap theo cot: khoa la hang sortIndex; cot ngoai luoi cat
            // la cot trong (khoa trong -> cuoi). Tran 4M o nhu cac ham
            // dinh hinh khac.
            guard keyIdx < lg.rows else { return bad }
            guard lg.rows * lg.cols <= 4_000_000 else { return .scalar(.error(FormulaErrors.calc)) }
            let cut = lg.cutGrid
            var colsArr: [[CellValue]] = []
            colsArr.reserveCapacity(lg.cols)
            for j in 0..<lg.cols {
                var col: [CellValue] = []
                col.reserveCapacity(lg.rows)
                for i in 0..<cut.count { col.append(cut[i][j]) }
                if col.count < lg.rows { col += Array(repeating: .empty, count: lg.rows - col.count) }
                colsArr.append(col)
            }
            let sortedCols = colsArr.enumerated().sorted { a, b in
                let c = Self.compareSortKey(a.element[keyIdx], b.element[keyIdx], ascending: ascending)
                return c != 0 ? c < 0 : a.offset < b.offset
            }.map { $0.element }
            var out: [[CellValue]] = []
            out.reserveCapacity(lg.rows)
            for i in 0..<lg.rows { out.append(sortedCols.map { $0[i] }) }
            return .array(out)
        }
        guard keyIdx < lg.cols else { return bad }
        var sorted = lg.cutGrid.enumerated().sorted { a, b in
            let c = Self.compareSortKey(a.element[keyIdx], b.element[keyIdx], ascending: ascending)
            return c != 0 ? c < 0 : a.offset < b.offset
        }.map { $0.element }
        if sorted.count < lg.rows {
            sorted += Array(repeating: lg.blankRow, count: lg.rows - sorted.count)
        }
        return .array(sorted)
    }

    /// FILTER(mảng, bao_gồm, [nếu_rỗng]): giữ hàng (bao_gồm là cột logic) hoặc giữ
    /// cột (bao_gồm là hàng logic). Ô rỗng trong bao_gồm = FALSE; giá trị không
    /// phải logic → #VALUE!; lỗi trong bao_gồm lan truyền; hình bao_gồm khác →
    /// #VALUE!; không còn hàng/cột nào: trả nếu_rỗng nếu có, không thì #CALC!.
    private func filterArray(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard (2...3).contains(args.count) else { return bad }
        // M7 lát 130: lỗi vô hướng của đầu vào lan nguyên vẹn (như sortArray).
        let v0 = eval(args[0])
        if case .scalar(let c) = v0, case .error(let e) = c { return .scalar(.error(e)) }
        // M7 lat 419: mang rong tu tham chieu cau truc 0 hang -> #CALC! nhu Excel.
        if isEmptyStructuredArrayInput(v0, args[0]) { return .scalar(.error(FormulaErrors.calc)) }
        // M7 lat 431: loi tham chieu cua phan hop nhat (giao rong
        // #NULL!, cot/bang la #REF!) lan ca lan goi nhu Excel —
        // hop nhat chua giao rong khong phai mang co o loi de sap
        // xep/loc (tien le lat 418/430 + guong lat 422 tran).
        if let uerr = dynamicUnionPartError(args[0]) { return .scalar(.error(uerr)) }
        // M7 lat 431: hinh bao_gom doi chieu kich thuoc LOGIC (toan
        // cot 1048576 hang) — truoc day materialize 4 toan cot
        // (4194304 o) vuot tran 4M trong ngu canh ep mang nen
        // SUM(FILTER(DI:DL,...)) ra #VALUE!; hang ngoai luoi cat co
        // bao_gom trong = FALSE nen chi can quet hang cat.
        guard let lg = logicalGrid(v0, args[0]), lg.rows > 0, lg.cols > 0 else { return bad }
        let incEval = eval(args[1])
        guard let inc = logicalGrid(incEval, args[1]), inc.rows > 0, inc.cols > 0 else { return bad }
        // M7 lat 431: doi chieu hinh bao_gom theo kich thuoc LOGIC
        // suy tu cau truc bieu thuc (A:A>25 la 1048576 hang du luoi
        // da tinh chi co hang cat); mang da tinh that (FILTER long)
        // giu kich thuoc that nen lech hang van #VALUE!.
        let incDims = logicalDims(of: args[1], incEval)
        let cut = lg.cutGrid
        let byColumn: Bool
        var flags: [Bool] = []
        if incDims.rows == lg.rows, incDims.cols == 1 {
            byColumn = false
            for t in 0..<cut.count {
                switch inc.cell(lg.logicalRowIndex(ofCutRow: t), 0) {
                case .empty: flags.append(false)
                case .bool(let b): flags.append(b)
                // M7 lat 428: include so khac 0 la TRUE nhu Excel
                // (dieu kien tich hai so sanh (a<>x)*(a<>"") ra so
                // 0/1) — truoc day #VALUE!.
                case .number(let d): flags.append(d != 0)
                case .error(let e): return .scalar(.error(e))
                default: return bad
                }
            }
        } else if incDims.rows == 1, incDims.cols == lg.cols {
            byColumn = true
            for j in 0..<lg.cols {
                switch inc.cell(0, j) {
                case .empty: flags.append(false)
                case .bool(let b): flags.append(b)
                case .number(let d): flags.append(d != 0)
                case .error(let e): return .scalar(.error(e))
                default: return bad
                }
            }
        } else { return bad }
        var out: [[CellValue]] = []
        if byColumn {
            let kept = (0..<lg.cols).filter { flags[$0] }
            for i in 0..<cut.count {
                out.append(kept.map { cut[i][$0] })
            }
            if kept.isEmpty { out = [] }
            else if out.count < lg.rows {
                out += Array(repeating: Array(repeating: .empty, count: kept.count),
                             count: lg.rows - out.count)
            }
        } else {
            for i in 0..<cut.count where flags[i] { out.append(cut[i]) }
        }
        if out.isEmpty {
            if args.count == 3 {
                guard let repl = materialize(eval(args[2])) else { return bad }
                return .array(repl)
            }
            return .scalar(.error(FormulaErrors.calc))
        }
        return .array(out)
    }

    /// Khóa so trùng của UNIQUE: số theo giá trị (-0 = 0), chuỗi không phân biệt
    /// hoa/thường, logic, lỗi theo mã, rỗng riêng một hạng.
    private static func uniqueKey(_ v: CellValue) -> String {
        switch v {
        case .empty: return "E"
        case .number(let d): return "N\(d == 0 ? 0 : d)"
        case .string(let s): return "S\(s.lowercased())"
        case .bool(let b): return "B\(b)"
        case .error(let e): return "X\(e)"
        }
    }

    /// UNIQUE(mảng, [theo_cột=FALSE], [chỉ_một_lần=FALSE]): giữ hàng (hoặc cột)
    /// phân biệt đầu tiên; chỉ_một_lần=TRUE chỉ giữ hạng xuất hiện đúng một lần.
    private func uniqueArray(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard (1...3).contains(args.count) else { return bad }
        // M7 lát 130: lỗi vô hướng của đầu vào lan nguyên vẹn (như sortArray).
        let v0 = eval(args[0])
        if case .scalar(let c) = v0, case .error(let e) = c { return .scalar(.error(e)) }
        // M7 lat 419: mang rong tu tham chieu cau truc 0 hang -> #CALC! nhu Excel.
        if isEmptyStructuredArrayInput(v0, args[0]) { return .scalar(.error(FormulaErrors.calc)) }
        // M7 lat 431: loi tham chieu cua phan hop nhat (giao rong
        // #NULL!, cot/bang la #REF!) lan ca lan goi nhu Excel —
        // hop nhat chua giao rong khong phai mang co o loi de sap
        // xep/loc (tien le lat 418/430 + guong lat 422 tran).
        if let uerr = dynamicUnionPartError(args[0]) { return .scalar(.error(uerr)) }
        // M7 lat 431: kich thuoc logic — hang/cot trong ngoai luoi
        // cat la mot hang/cot trong phan biet (UNIQUE(A:A) gom o
        // trong; chi-mot-lan dem ca hang trong logic).
        guard let lg = logicalGrid(v0, args[0]), lg.rows > 0, lg.cols > 0 else { return bad }
        var byCol = false, exactlyOnce = false
        if args.count >= 2 {
            let bv = boolArg(args[1])
            guard case .bool(let b) = bv else { return .scalar(bv) }
            byCol = b
        }
        if args.count >= 3 {
            let bv = boolArg(args[2])
            guard case .bool(let b) = bv else { return .scalar(bv) }
            exactlyOnce = b
        }
        let cut = lg.cutGrid
        if byCol {
            // Cot phan biet theo khoa cot tren hang cat (cot ngoai
            // luoi cat la cot trong, da co trong cutGrid dem cot);
            // ket qua giu du hang logic.
            var counts: [String: Int] = [:]
            var keys: [String] = []
            keys.reserveCapacity(lg.cols)
            for j in 0..<lg.cols {
                let k = cut.map { Self.uniqueKey($0[j]) }.joined(separator: "\u{1F}")
                keys.append(k)
                counts[k, default: 0] += 1
            }
            var keptCols: [Int] = []
            var seen: Set<String> = []
            for j in 0..<lg.cols {
                if exactlyOnce {
                    if counts[keys[j]] == 1 { keptCols.append(j) }
                } else if seen.insert(keys[j]).inserted {
                    keptCols.append(j)
                }
            }
            guard !keptCols.isEmpty else { return .scalar(.error(FormulaErrors.calc)) }
            var out = cut.map { row in keptCols.map { row[$0] } }
            if out.count < lg.rows {
                out += Array(repeating: Array(repeating: .empty, count: keptCols.count),
                             count: lg.rows - out.count)
            }
            return .array(out)
        }
        var counts: [String: Int] = [:]
        var keys: [String] = []
        keys.reserveCapacity(cut.count)
        for row in cut {
            let k = row.map { Self.uniqueKey($0) }.joined(separator: "\u{1F}")
            keys.append(k)
            counts[k, default: 0] += 1
        }
        let blankKey = lg.blankRow.map { Self.uniqueKey($0) }.joined(separator: "\u{1F}")
        let padRows = lg.rows - cut.count
        if padRows > 0 { counts[blankKey, default: 0] += padRows }
        var kept: [[CellValue]] = []
        var seen: Set<String> = []
        for (i, row) in cut.enumerated() {
            if exactlyOnce {
                if counts[keys[i]] == 1 { kept.append(row) }
            } else if seen.insert(keys[i]).inserted {
                kept.append(row)
            }
        }
        if padRows > 0, !seen.contains(blankKey) {
            if exactlyOnce {
                if counts[blankKey] == 1 { kept.append(lg.blankRow) }
            } else {
                kept.append(lg.blankRow)
            }
        }
        // M7 lát 246: không còn hạng nào (vd. chỉ-một-lần mà mọi hạng đều
        // lặp) → #CALC! như FILTER rỗng và như Excel; trước đây trả mảng
        // rỗng rồi bề mặt hóa thành #VALUE! sai.
        guard !kept.isEmpty else { return .scalar(.error(FormulaErrors.calc)) }
        return .array(kept)
    }

    /// SORTBY(mảng, theo_mảng1, [thứ_tự1=1], [theo_mảng2], [thứ_tự2], ...):
    /// sắp hàng của mảng theo một hoặc nhiều cột khóa. Đối số đi theo cặp vị
    /// trí (theo_mảng, thứ_tự): thứ_tự của cặp cuối có thể bỏ (mặc định 1).
    /// Mỗi theo_mảng phải là cột đơn có đúng số hàng bằng mảng; thứ_tự chỉ
    /// nhận ±1. So khóa bằng compareSortKey như SORT (số < chuỗi < logic <
    /// lỗi < rỗng luôn cuối, ổn định, khóa sau chỉ phá hòa khóa trước).
    /// Thứ_tự khác ±1, theo_mảng sai hình/không phải cột đơn, thiếu theo_mảng
    /// → #VALUE!; lỗi scalar trong theo_mảng/thứ_tự lan truyền nguyên vẹn;
    /// ô lỗi trong cột khóa được sắp như giá trị (sau số), như SORT.
    private func sortByArray(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard args.count >= 2 else { return bad }
        // M7 lát 130: lỗi vô hướng của đầu vào lan nguyên vẹn — trước đây
        // tràn bị chặn rút thành lưới lỗi 1×1 nên kiểm số hàng của khóa
        // (3 ≠ 1) trả #VALUE! thay vì #SPILL!.
        let v0 = eval(args[0])
        if case .scalar(let c) = v0, case .error(let e) = c { return .scalar(.error(e)) }
        // M7 lat 419: mang rong tu tham chieu cau truc 0 hang -> #CALC! nhu Excel.
        if isEmptyStructuredArrayInput(v0, args[0]) { return .scalar(.error(FormulaErrors.calc)) }
        // M7 lat 431: loi tham chieu cua phan hop nhat (giao rong
        // #NULL!, cot/bang la #REF!) lan ca lan goi nhu Excel —
        // hop nhat chua giao rong khong phai mang co o loi de sap
        // xep/loc (tien le lat 418/430 + guong lat 422 tran).
        if let uerr = dynamicUnionPartError(args[0]) { return .scalar(.error(uerr)) }
        // M7 lat 431: khoa doi chieu so hang LOGIC; sap hang cat theo
        // khoa tai chi so logic cua hang, dem hang trong (khoa trong
        // luon cuoi) toi kich thuoc logic.
        guard let lg = logicalGrid(v0, args[0]), lg.rows > 0, lg.cols > 0 else { return bad }
        // M7 lat 431: khoa hang (1 x so cot logic) sap theo COT nhu
        // Excel (SORTBY toan hang 51:51 theo khoa hang 54:54); khoa
        // cot sap theo hang nhu cu; khoa 1x1 phat song hang so (khong
        // doi thu tu); tron khoa hang + khoa cot -> #VALUE!.
        var rowKeys: [(grid: LogicalGrid, ascending: Bool)] = []
        var colKeys: [(grid: LogicalGrid, ascending: Bool)] = []
        var i = 1
        while i < args.count {
            let keyEval = eval(args[i])
            if case .scalar(.error(let e)) = keyEval { return .scalar(.error(e)) }
            let keyDims = logicalDims(of: args[i], keyEval)
            guard let keyGrid = logicalGrid(keyEval, args[i]) else { return bad }
            let isRowKey = keyDims.cols == 1 && keyDims.rows == lg.rows && !(keyDims.rows == 1 && lg.cols > 1)
            let isColKey = keyDims.rows == 1 && keyDims.cols == lg.cols && keyDims.cols > 1
            let isConstKey = keyDims.rows == 1 && keyDims.cols == 1
            guard isRowKey || isColKey || isConstKey else { return bad }
            var ascending = true
            if i + 1 < args.count {
                let v = scalar(eval(args[i + 1]))
                if case .error = v { return .scalar(v) }
                guard let n = number(v), n.isFinite, n == 1 || n == -1 else { return bad }
                ascending = n == 1
            }
            if isColKey { colKeys.append((keyGrid, ascending)) }
            else if isRowKey { rowKeys.append((keyGrid, ascending)) }
            i += 2
        }
        guard rowKeys.isEmpty || colKeys.isEmpty else { return bad }
        if !colKeys.isEmpty {
            guard lg.rows * lg.cols <= 4_000_000 else { return .scalar(.error(FormulaErrors.calc)) }
            let cut = lg.cutGrid
            var colsArr: [[CellValue]] = []
            colsArr.reserveCapacity(lg.cols)
            for j in 0..<lg.cols {
                var col: [CellValue] = []
                col.reserveCapacity(lg.rows)
                for r in 0..<cut.count { col.append(cut[r][j]) }
                if col.count < lg.rows { col += Array(repeating: .empty, count: lg.rows - col.count) }
                colsArr.append(col)
            }
            let sortedCols = colsArr.enumerated().sorted { a, b in
                for (key, ascending) in colKeys {
                    let c = Self.compareSortKey(key.cell(0, a.offset), key.cell(0, b.offset), ascending: ascending)
                    if c != 0 { return c < 0 }
                }
                return a.offset < b.offset
            }.map { $0.element }
            var out: [[CellValue]] = []
            out.reserveCapacity(lg.rows)
            for r in 0..<lg.rows { out.append(sortedCols.map { $0[r] }) }
            return .array(out)
        }
        let cut = lg.cutGrid
        var sorted = cut.enumerated().sorted { a, b in
            let la = lg.logicalRowIndex(ofCutRow: a.offset), lb = lg.logicalRowIndex(ofCutRow: b.offset)
            for (key, ascending) in rowKeys {
                let c = Self.compareSortKey(key.cell(la, 0), key.cell(lb, 0), ascending: ascending)
                if c != 0 { return c < 0 }
            }
            return a.offset < b.offset
        }.map { $0.element }
        if sorted.count < lg.rows {
            sorted += Array(repeating: lg.blankRow, count: lg.rows - sorted.count)
        }
        return .array(sorted)
    }

    // MARK: Hàm mảng động — TAKE / DROP / CHOOSEROWS / CHOOSECOLS (M7 lát 24, INBOX-MAC #17)

    /// Đọc một đối số số nguyên từ giá trị scalar đã tính (cắt phần lẻ về 0
    /// như SEQUENCE): không phải số hoặc tràn → nil. Lỗi phải kiểm trước.
    private func intFromScalar(_ v: CellValue) -> Int? {
        guard let n = number(v), n.isFinite else { return nil }
        let t = n.rounded(.towardZero)
        guard t >= Double(Int.min), t <= Double(Int.max) else { return nil }
        return Int(t)
    }

    /// TAKE(mảng, [hàng], [cột]): lấy N hàng/cột đầu (dương) hoặc cuối (âm).
    /// Hàng/cột bỏ trống = lấy hết trục đó; phải cho ít nhất một trục nếu không
    /// → #VALUE!. Hàng/cột = 0 → #CALC! (mảng rỗng); |N| vượt kích thước → kẹp
    /// về toàn bộ trục đó (không lỗi); không phải số → #VALUE!; lỗi lan truyền.
    private func takeArray(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        let empty = EvalValue.scalar(.error(FormulaErrors.calc))
        guard (1...3).contains(args.count) else { return bad }
        // M7 lát 129: lỗi vô hướng của đầu vào (vd. tràn bị chặn → #SPILL!)
        // lan nguyên vẹn, không bị tạo hình nuốt mất.
        let v0 = eval(args[0])
        if case .scalar(let c) = v0, case .error(let e) = c { return .scalar(.error(e)) }
        // M7 lat 419: mang rong tu tham chieu cau truc 0 hang -> #CALC! nhu Excel.
        if isEmptyStructuredArrayInput(v0, args[0]) { return .scalar(.error(FormulaErrors.calc)) }
        // M7 lat 431: loi tham chieu cua phan hop nhat (giao rong
        // #NULL!, cot/bang la #REF!) lan ca lan goi nhu Excel —
        // hop nhat chua giao rong khong phai mang co o loi de sap
        // xep/loc (tien le lat 418/430 + guong lat 422 tran).
        if let uerr = dynamicUnionPartError(args[0]) { return .scalar(.error(uerr)) }
        // M7 lat 431: kep chi so theo kich thuoc LOGIC — TAKE(A:A,-2)
        // la hai hang cuoi trong, TAKE(A:A,6) du 6 hang.
        guard let lg = logicalGrid(v0, args[0]), lg.rows > 0, lg.cols > 0 else { return bad }
        let rows = lg.rows, cols = lg.cols
        var r: Int? = nil, c: Int? = nil
        if args.count >= 2, args[1] != .empty {
            let rv = scalar(eval(args[1]))
            if case .error(let e) = rv { return .scalar(.error(e)) }
            guard let n = intFromScalar(rv) else { return bad }
            if n == 0 { return empty }
            r = n
        }
        if args.count == 3, args[2] != .empty {
            let cv = scalar(eval(args[2]))
            if case .error(let e) = cv { return .scalar(.error(e)) }
            guard let n = intFromScalar(cv) else { return bad }
            if n == 0 { return empty }
            c = n
        }
        guard r != nil || c != nil else { return bad }
        let rn = min(abs(r ?? rows), rows), cn = min(abs(c ?? cols), cols)
        guard rn * cn <= 4_000_000 else { return empty }
        let rowRange: Range<Int> = (r ?? rows) >= 0 ? 0..<rn : (rows - rn)..<rows
        let colRange: Range<Int> = (c ?? cols) >= 0 ? 0..<cn : (cols - cn)..<cols
        var out: [[CellValue]] = []
        out.reserveCapacity(rowRange.count)
        for i in rowRange { out.append(colRange.map { lg.cell(i, $0) }) }
        return .array(out)
    }

    /// DROP(mảng, [hàng], [cột]): bỏ N hàng/cột đầu (dương) hoặc cuối (âm).
    /// Bỏ trống một trục = giữ nguyên trục đó; không đối số nào = trả nguyên mảng.
    /// Đối số cho tường minh = 0, hoặc |N| ≥ kích thước trục (bỏ hết hoặc hơn)
    /// → #CALC! (mảng rỗng); không phải số → #VALUE!; lỗi lan truyền.
    private func dropArray(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        let empty = EvalValue.scalar(.error(FormulaErrors.calc))
        guard (1...3).contains(args.count) else { return bad }
        // M7 lát 129: lỗi vô hướng của đầu vào lan nguyên vẹn — trước đây
        // DROP biến #SPILL! (lưới 1×1) thành #CALC! vì bỏ mất hàng duy nhất.
        let v0 = eval(args[0])
        if case .scalar(let c) = v0, case .error(let e) = c { return .scalar(.error(e)) }
        // M7 lat 419: mang rong tu tham chieu cau truc 0 hang -> #CALC! nhu Excel.
        if isEmptyStructuredArrayInput(v0, args[0]) { return .scalar(.error(FormulaErrors.calc)) }
        // M7 lat 431: loi tham chieu cua phan hop nhat (giao rong
        // #NULL!, cot/bang la #REF!) lan ca lan goi nhu Excel —
        // hop nhat chua giao rong khong phai mang co o loi de sap
        // xep/loc (tien le lat 418/430 + guong lat 422 tran).
        if let uerr = dynamicUnionPartError(args[0]) { return .scalar(.error(uerr)) }
        // M7 lat 431: gioi han bo theo kich thuoc LOGIC — DROP(A:A,5)
        // con 1048571 hang, DROP(A:A,1048576) moi #CALC!.
        guard let lg = logicalGrid(v0, args[0]), lg.rows > 0, lg.cols > 0 else { return bad }
        let rows = lg.rows, cols = lg.cols
        var r = 0, c = 0
        if args.count >= 2, args[1] != .empty {
            let v = scalar(eval(args[1]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = intFromScalar(v) else { return bad }
            if n == 0 || abs(n) >= rows { return empty }
            r = n
        }
        if args.count == 3, args[2] != .empty {
            let v = scalar(eval(args[2]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = intFromScalar(v) else { return bad }
            if n == 0 || abs(n) >= cols { return empty }
            c = n
        }
        if args.count == 1 { return .array(lg.paddedRows()) }
        let rowRange: Range<Int> = r >= 0 ? r..<rows : 0..<(rows + r)
        let colRange: Range<Int> = c >= 0 ? c..<cols : 0..<(cols + c)
        guard !rowRange.isEmpty, !colRange.isEmpty else { return empty }
        guard rowRange.count * colRange.count <= 4_000_000 else { return empty }
        var out: [[CellValue]] = []
        out.reserveCapacity(rowRange.count)
        for i in rowRange { out.append(colRange.map { lg.cell(i, $0) }) }
        return .array(out)
    }

    /// CHOOSEROWS(mảng, hàng1, [hàng2], ...): lấy các hàng theo chỉ mục 1-based,
    /// âm đếm từ cuối; giữ đúng thứ tự đối số, cho trùng. Chỉ mục 0 hoặc
    /// |chỉ mục| > số hàng, không phải số → #VALUE!; lỗi lan truyền.
    private func chooseRowsArray(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard args.count >= 2 else { return bad }
        // M7 lát 129: lỗi vô hướng của đầu vào lan nguyên vẹn.
        let v0 = eval(args[0])
        if case .scalar(let c) = v0, case .error(let e) = c { return .scalar(.error(e)) }
        // M7 lat 419: mang rong tu tham chieu cau truc 0 hang -> #CALC! nhu Excel.
        if isEmptyStructuredArrayInput(v0, args[0]) { return .scalar(.error(FormulaErrors.calc)) }
        // M7 lat 431: loi tham chieu cua phan hop nhat (giao rong
        // #NULL!, cot/bang la #REF!) lan ca lan goi nhu Excel —
        // hop nhat chua giao rong khong phai mang co o loi de sap
        // xep/loc (tien le lat 418/430 + guong lat 422 tran).
        if let uerr = dynamicUnionPartError(args[0]) { return .scalar(.error(uerr)) }
        // M7 lat 431: chi so theo so hang LOGIC — hang 6 cua toan cot
        // la hang trong (0), hang 1048577 moi #VALUE!.
        guard let lg = logicalGrid(v0, args[0]), lg.rows > 0, lg.cols > 0 else { return bad }
        let rows = lg.rows
        var out: [[CellValue]] = []
        out.reserveCapacity(args.count - 1)
        for k in 1..<args.count {
            let v = scalar(eval(args[k]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = intFromScalar(v), n != 0, abs(n) <= rows else { return bad }
            out.append(lg.row(n > 0 ? n - 1 : rows + n))
        }
        return .array(out)
    }

    /// CHOOSECOLS(mảng, cột1, [cột2], ...): như CHOOSEROWS nhưng theo cột.
    private func chooseColsArray(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard args.count >= 2 else { return bad }
        // M7 lát 129: lỗi vô hướng của đầu vào lan nguyên vẹn.
        let v0 = eval(args[0])
        if case .scalar(let c) = v0, case .error(let e) = c { return .scalar(.error(e)) }
        // M7 lat 419: mang rong tu tham chieu cau truc 0 hang -> #CALC! nhu Excel.
        if isEmptyStructuredArrayInput(v0, args[0]) { return .scalar(.error(FormulaErrors.calc)) }
        // M7 lat 431: loi tham chieu cua phan hop nhat (giao rong
        // #NULL!, cot/bang la #REF!) lan ca lan goi nhu Excel —
        // hop nhat chua giao rong khong phai mang co o loi de sap
        // xep/loc (tien le lat 418/430 + guong lat 422 tran).
        if let uerr = dynamicUnionPartError(args[0]) { return .scalar(.error(uerr)) }
        // M7 lat 431: chi so theo so cot LOGIC, ket qua du hang logic.
        guard let lg = logicalGrid(v0, args[0]), lg.rows > 0, lg.cols > 0 else { return bad }
        let rows = lg.rows, cols = lg.cols
        var picked: [Int] = []
        picked.reserveCapacity(args.count - 1)
        for k in 1..<args.count {
            let v = scalar(eval(args[k]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = intFromScalar(v), n != 0, abs(n) <= cols else { return bad }
            picked.append(n > 0 ? n - 1 : cols + n)
        }
        guard rows * picked.count <= 4_000_000 else { return .scalar(.error(FormulaErrors.calc)) }
        let cut = lg.cutGrid
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<cut.count { out.append(picked.map { cut[i][$0] }) }
        if out.count < rows {
            out += Array(repeating: Array(repeating: .empty, count: picked.count),
                         count: rows - out.count)
        }
        return .array(out)
    }

    // MARK: Hàm mảng động — TOCOL / TOROW / HSTACK / VSTACK (M7 lát 25, INBOX-MAC #17)

    /// TOCOL(mảng, [bỏ_qua], [quét_theo_cột]) / TOROW(...): trải mảng thành
    /// một cột / một hàng. bỏ_qua: 0 giữ tất cả (mặc định), 1 bỏ ô trống,
    /// 2 bỏ ô lỗi, 3 bỏ cả hai; ngoài 0...3 → #VALUE!. quét_theo_cột TRUE
    /// = duyệt theo cột, FALSE (mặc định) = duyệt theo hàng; không ép được
    /// sang logic → #VALUE!. Kết quả rỗng sau khi lọc → #CALC!; lỗi trong
    /// đối số lan truyền; ô lỗi trong mảng chỉ bị bỏ khi bỏ_qua yêu cầu.
    private func tocolRow(_ args: [FormulaExpr], asColumn: Bool) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard (1...3).contains(args.count) else { return bad }
        // M7 lát 129: lỗi vô hướng của đầu vào lan nguyên vẹn.
        let v0 = eval(args[0])
        if case .scalar(let c) = v0, case .error(let e) = c { return .scalar(.error(e)) }
        // M7 lat 419: mang rong tu tham chieu cau truc 0 hang -> #CALC! nhu Excel.
        if isEmptyStructuredArrayInput(v0, args[0]) { return .scalar(.error(FormulaErrors.calc)) }
        // M7 lat 431: loi tham chieu cua phan hop nhat (giao rong
        // #NULL!, cot/bang la #REF!) lan ca lan goi nhu Excel —
        // hop nhat chua giao rong khong phai mang co o loi de sap
        // xep/loc (tien le lat 418/430 + guong lat 422 tran).
        if let uerr = dynamicUnionPartError(args[0]) { return .scalar(.error(uerr)) }
        // M7 lat 431: quet du o LOGIC (toan cot 1048576 o, toan hang
        // 16384 o) — o trong ngoai luoi cat chi bi bo khi bo_qua yeu
        // cau; tran 4M o logic nhu cac ham dinh hinh khac.
        guard let lg = logicalGrid(v0, args[0]), lg.rows > 0, lg.cols > 0 else { return bad }
        guard lg.rows * lg.cols <= 4_000_000 else { return .scalar(.error(FormulaErrors.calc)) }
        var ignore = 0
        if args.count >= 2, args[1] != .empty {
            let v = scalar(eval(args[1]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = intFromScalar(v), (0...3).contains(n) else { return bad }
            ignore = n
        }
        var byCol = false
        if args.count == 3, args[2] != .empty {
            let v = scalar(eval(args[2]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let b = bool(v) else { return bad }
            byCol = b
        }
        let dropBlank = (ignore & 1) == 1, dropError = (ignore & 2) == 2
        var flat: [CellValue] = []
        flat.reserveCapacity(min(lg.rows * lg.cols, 1_000_000))
        func keep(_ c: CellValue) -> Bool {
            if dropBlank, case .empty = c { return false }
            if dropError, case .error = c { return false }
            return true
        }
        if byCol {
            for j in 0..<lg.cols {
                for i in 0..<lg.rows where keep(lg.cell(i, j)) { flat.append(lg.cell(i, j)) }
            }
        } else {
            for i in 0..<lg.rows {
                for j in 0..<lg.cols where keep(lg.cell(i, j)) { flat.append(lg.cell(i, j)) }
            }
        }
        guard !flat.isEmpty else { return .scalar(.error(FormulaErrors.calc)) }
        return asColumn ? .array(flat.map { [$0] }) : .array([flat])
    }

    /// HSTACK(mảng1, [mảng2], ...) / VSTACK(...): xếp nhiều mảng theo chiều
    /// ngang / dọc. Mảng ngắn hơn (ít hàng với HSTACK, ít cột với VSTACK)
    /// được đệm #N/A. Ít nhất 1 đối số; đối số là lỗi scalar → lan truyền;
    /// vùng vượt giới hạn phần tử → #VALUE!; tổng số ô vượt giới hạn → #CALC!.
    private func stackArrays(_ args: [FormulaExpr], horizontal: Bool) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard !args.isEmpty else { return bad }
        // M7 lat 431: kich thuoc LOGIC cua tung mang (HSTACK hai toan
        // cot du 1048576 hang; VSTACK cong don hang logic); tran tong
        // 4M o nhu tran luoi ep mang lat 429.
        var grids: [LogicalGrid] = []
        grids.reserveCapacity(args.count)
        for a in args {
            let v = evalWholeArray(a)
            if case .scalar(let c) = v, case .error(let e) = c { return .scalar(.error(e)) }
            if let uerr = dynamicUnionPartError(a) { return .scalar(.error(uerr)) }
            guard let g = logicalGrid(v, a), g.rows > 0, g.cols > 0 else { return bad }
            grids.append(g)
        }
        let na = CellValue.error(FormulaErrors.na)
        if horizontal {
            let rows = grids.map { $0.rows }.max() ?? 0
            let totalCols = grids.reduce(0) { $0 + $1.cols }
            // M7 lat 431: tran 8.388.608 o — hai toan cot xep chong
            // 2097152 hang x 2 cot = 4194304 o hop le nhu Excel
            // (hang dem dung chung bo nho); tran 4M cu tra #CALC!
            // thay vi dem #N/A lan.
            guard rows * totalCols <= 8_388_608 else {
                return .scalar(.error(FormulaErrors.calc))
            }
            var out: [[CellValue]] = []
            out.reserveCapacity(rows)
            for i in 0..<rows {
                var line: [CellValue] = []
                line.reserveCapacity(totalCols)
                for g in grids {
                    if i < g.rows { line.append(contentsOf: g.row(i)) }
                    else { line.append(contentsOf: [CellValue](repeating: na, count: g.cols)) }
                }
                out.append(line)
            }
            return .array(out)
        }
        let cols = grids.map { $0.cols }.max() ?? 0
        let totalRows = grids.reduce(0) { $0 + $1.rows }
        guard totalRows * cols <= 8_388_608 else {
            return .scalar(.error(FormulaErrors.calc))
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(totalRows)
        for g in grids {
            let cut = g.cutGrid
            for line in cut {
                out.append(g.cols == cols ? line : line + [CellValue](repeating: na, count: cols - g.cols))
            }
            if cut.count < g.rows {
                let padRow = Array(repeating: .empty, count: g.cols)
                    + [CellValue](repeating: na, count: cols - g.cols)
                out += Array(repeating: padRow, count: g.rows - cut.count)
            }
        }
        return .array(out)
    }

    // MARK: Hàm mảng động — RANDARRAY / WRAPROWS / WRAPCOLS (M7 lát 26, INBOX-MAC #17)

    /// RANDARRAY([hàng=1], [cột=1], [nhỏ_nhất=0], [lớn_nhất=1], [nguyên=FALSE]):
    /// sinh lưới số ngẫu nhiên. Hàng/cột cắt phần lẻ về nguyên, phải ≥ 1 nếu
    /// không → #VALUE!; nhỏ_nhất/lớn_nhất phải là số hữu hạn, nhỏ_nhất >
    /// lớn_nhất → #VALUE!; nguyên=TRUE → số nguyên trong [nhỏ_nhất, lớn_nhất]
    /// (cận cắt phần lẻ về nguyên trước), FALSE → số thập phân trong
    /// [nhỏ_nhất, lớn_nhất); nhỏ_nhất == lớn_nhất → toàn bộ bằng giá trị đó
    /// ở cả hai chế độ; lưới vượt giới hạn phần tử → #CALC!; lỗi trong đối
    /// số lan truyền nguyên vẹn. (Hàm biến thiên: mỗi lần tính lại sinh số mới.)
    private func randArray(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard args.count <= 5 else { return bad }
        var nums: [Double] = [1, 1, 0, 1]
        for i in 0..<min(args.count, 4) {
            guard args[i] != .empty else { continue }
            let v = scalar(eval(args[i]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = number(v), n.isFinite else { return bad }
            nums[i] = n
        }
        var integer = false
        if args.count == 5, args[4] != .empty {
            let v = scalar(eval(args[4]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let b = bool(v) else { return bad }
            integer = b
        }
        let r0 = nums[0].rounded(.towardZero), c0 = nums[1].rounded(.towardZero)
        guard r0 >= 1, c0 >= 1, r0 <= Double(Self.maxElementwiseCells),
              c0 <= Double(Self.maxElementwiseCells) else { return bad }
        let rows = Int(r0), cols = Int(c0)
        let lo = nums[2], hi = nums[3]
        guard lo <= hi else { return bad }
        guard rows * cols <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.calc))
        }
        if integer {
            let a = lo.rounded(.towardZero), b = hi.rounded(.towardZero)
            guard a <= b, a >= Double(Int.min), b <= Double(Int.max) else { return bad }
            let loI = Int(a), hiI = Int(b)
            var out: [[CellValue]] = []
            out.reserveCapacity(rows)
            for _ in 0..<rows {
                var line: [CellValue] = []
                line.reserveCapacity(cols)
                for _ in 0..<cols { line.append(.number(Double(Int.random(in: loI...hiI)))) }
                out.append(line)
            }
            return .array(out)
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for _ in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for _ in 0..<cols {
                line.append(.number(lo == hi ? lo : Double.random(in: lo..<hi)))
            }
            out.append(line)
        }
        return .array(out)
    }

    /// WRAPROWS(vectơ, số_gói, [đệm]) / WRAPCOLS(...): gói một vectơ một chiều
    /// thành nhiều hàng / cột, mỗi hàng/cột dài số_gói ô; nhóm cuối thiếu được
    /// đệm bằng đệm (mặc định #N/A). Vectơ phải là đúng một hàng hoặc một cột,
    /// nếu không → #VALUE!; số_gói cắt phần lẻ về nguyên, phải ≥ 1 nếu không
    /// → #VALUE!; tổng số ô vượt giới hạn → #CALC!; đệm là lỗi → lỗi đó lan
    /// truyền làm kết quả; ô trống trong vectơ đi qua nguyên vẹn như các hàm
    /// mảng khác của engine.
    private func wrapVector(_ args: [FormulaExpr], byRow: Bool) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard (2...3).contains(args.count) else { return bad }
        // M7 lát 129: lỗi vô hướng của đầu vào lan nguyên vẹn.
        let v0 = eval(args[0])
        if case .scalar(let c) = v0, case .error(let e) = c { return .scalar(.error(e)) }
        // M7 lat 419: mang rong tu tham chieu cau truc 0 hang -> #CALC! nhu Excel.
        if isEmptyStructuredArrayInput(v0, args[0]) { return .scalar(.error(FormulaErrors.calc)) }
        // M7 lat 431: loi tham chieu cua phan hop nhat (giao rong
        // #NULL!, cot/bang la #REF!) lan ca lan goi nhu Excel —
        // hop nhat chua giao rong khong phai mang co o loi de sap
        // xep/loc (tien le lat 418/430 + guong lat 422 tran).
        if let uerr = dynamicUnionPartError(args[0]) { return .scalar(.error(uerr)) }
        // M7 lat 431: vecto theo kich thuoc LOGIC (toan cot la vecto
        // 1048576 o; o trong ngoai luoi cat di qua nhu o trong thuong,
        // dem chi ap cho nhom cuoi thieu o logic).
        guard let lg = logicalGrid(v0, args[0]), lg.rows > 0, lg.cols > 0 else { return bad }
        guard lg.rows == 1 || lg.cols == 1 else { return bad }
        guard lg.rows * lg.cols <= 4_000_000 else { return .scalar(.error(FormulaErrors.calc)) }
        let flat: [CellValue] = lg.cols == 1
            ? (0..<lg.rows).map { lg.cell($0, 0) }
            : (0..<lg.cols).map { lg.cell(0, $0) }
        let wv = scalar(eval(args[1]))
        if case .error(let e) = wv { return .scalar(.error(e)) }
        guard let w = intFromScalar(wv), w >= 1 else { return bad }
        var pad: CellValue = .error(FormulaErrors.na)
        if args.count == 3, args[2] != .empty {
            let pv = scalar(eval(args[2]))
            if case .error(let e) = pv { return .scalar(.error(e)) }
            pad = pv
        }
        let n = flat.count
        let groups = (n + w - 1) / w
        guard groups * w <= 4_000_000 else {
            return .scalar(.error(FormulaErrors.calc))
        }
        if byRow {
            var out: [[CellValue]] = []
            out.reserveCapacity(groups)
            for g in 0..<groups {
                var line: [CellValue] = []
                line.reserveCapacity(w)
                for j in 0..<w {
                    let idx = g * w + j
                    line.append(idx < n ? flat[idx] : pad)
                }
                out.append(line)
            }
            return .array(out)
        }
        var out: [[CellValue]] = Array(repeating: [], count: w)
        for r in 0..<w {
            var line: [CellValue] = []
            line.reserveCapacity(groups)
            for g in 0..<groups {
                let idx = g * w + r
                line.append(idx < n ? flat[idx] : pad)
            }
            out[r] = line
        }
        return .array(out)
    }

    // MARK: Hàm mảng động — TEXTSPLIT (M7 lát 27, INBOX-MAC #17)

    /// Chuỗi từ một dãy scalar (dùng chung cho TEXTSPLIT).
    static func stringFromScalars(_ s: [Unicode.Scalar]) -> String {
        var v = String.UnicodeScalarView()
        v.append(contentsOf: s)
        return String(v)
    }

    /// So sánh hai dãy scalar; caseInsensitive = so không phân biệt hoa/thường
    /// theo từng scalar (tránh lỗi lệch chỉ số khi lowercased() đổi độ dài chuỗi).
    static func scalarsEqual(_ a: [Unicode.Scalar], _ b: [Unicode.Scalar], caseInsensitive: Bool) -> Bool {
        guard a.count == b.count else { return false }
        if !caseInsensitive { return a == b }
        for (x, y) in zip(a, b) {
            if x == y { continue }
            if Self.stringFromScalars([x]).lowercased() != Self.stringFromScalars([y]).lowercased() { return false }
        }
        return true
    }

    /// Vị trí bắt đầu (chỉ số scalar) của mọi lần xuất hiện KHÔNG chồng lấp của
    /// delimiter trong text; [] nếu delimiter rỗng hoặc dài hơn text. Dùng chung
    /// cho TEXTBEFORE/TEXTAFTER (slice-2).
    static func findOccurrences(in text: [Unicode.Scalar], delimiter: [Unicode.Scalar], caseInsensitive: Bool) -> [Int] {
        guard !delimiter.isEmpty, delimiter.count <= text.count else { return [] }
        var out: [Int] = []
        var i = 0
        while i + delimiter.count <= text.count {
            if scalarsEqual(Array(text[i..<(i + delimiter.count)]), delimiter, caseInsensitive: caseInsensitive) {
                out.append(i)
                i += delimiter.count
            } else { i += 1 }
        }
        return out
    }

    /// Tách một dãy scalar theo danh sách phân cách (không chồng lấp; tại mỗi vị
    /// trí thử các phân cách theo thứ tự danh sách, phân cách đầu khớp sẽ thắng).
    /// Không có phân cách → nguyên dãy. Đoạn rỗng được giữ (bỏ rỗng do tầng trên).
    private static func splitSegments(_ s: [Unicode.Scalar], by delims: [[Unicode.Scalar]], caseInsensitive: Bool) -> [[Unicode.Scalar]] {
        guard !delims.isEmpty else { return [s] }
        var out: [[Unicode.Scalar]] = []
        var start = 0, i = 0
        while i < s.count {
            var matched: Int? = nil
            for d in delims where i + d.count <= s.count {
                if scalarsEqual(Array(s[i..<(i + d.count)]), d, caseInsensitive: caseInsensitive) { matched = d.count; break }
            }
            if let len = matched {
                out.append(Array(s[start..<i]))
                i += len; start = i
            } else { i += 1 }
        }
        out.append(Array(s[start...]))
        return out
    }

    /// Đọc một đối số phân cách của TEXTSPLIT: nil = bỏ trống (đối số .empty,
    /// hoặc vùng phân cách toàn ô trống); lỗi → (nil, lỗi). Mỗi phần tử ép sang
    /// chuỗi (số → chuỗi như Excel); phần tử chuỗi rỗng → #VALUE! (phân cách
    /// rỗng không hợp lệ); ô lỗi trong vùng → lan truyền.
    private func splitDelimiters(_ expr: FormulaExpr) -> ([[Unicode.Scalar]]?, CellValue?) {
        if expr == .empty { return (nil, nil) }
        let v = eval(expr)
        if case .scalar(let c) = v, case .error(let e) = c { return (nil, .error(e)) }
        guard let grid = materialize(v), !grid.isEmpty else { return (nil, .error(FormulaErrors.value)) }
        var out: [[Unicode.Scalar]] = []
        for cell in grid.flatMap({ $0 }) {
            switch cell {
            case .empty: continue
            case .error(let e): return (nil, .error(e))
            default:
                let s = Array(FormulaEvaluator.text(cell).unicodeScalars)
                guard !s.isEmpty else { return (nil, .error(FormulaErrors.value)) }
                out.append(s)
            }
        }
        return (out.isEmpty ? nil : out, nil)
    }

    /// TEXTSPLIT(văn_bản, [phân_cách_cột], [phân_cách_hàng], [bỏ_rỗng=FALSE],
    /// [chế_độ_khớp=0], [đệm]): tách văn bản thành mảng. Tách hàng trước bằng
    /// phân_cách_hàng, rồi từng hàng tách cột bằng phân_cách_cột; phân cách là
    /// chuỗi đơn, hằng mảng hoặc vùng (mỗi phần tử một phân cách). Ít nhất một
    /// trục phải có phân cách, nếu không → #VALUE!; văn_bản rỗng → #VALUE!;
    /// bỏ_rỗng=TRUE bỏ đoạn rỗng (hàng thành toàn rỗng thì bỏ cả hàng), kết
    /// quả rỗng sau lọc → #VALUE!; hàng ngắn được đệm bằng đệm (mặc định #N/A);
    /// chế_độ_khớp chỉ 0/1 (1 = không phân biệt hoa/thường); tổng số ô vượt
    /// giới hạn → #CALC!; lỗi trong đối số lan truyền nguyên vẹn.
    private func textSplit(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard (2...6).contains(args.count) else { return bad }
        let rawText = eval(args[0])
        // M7 lat 431: van ban la mang nhieu o (tran .array) hoac
        // tham chieu toan cot/toan hang (DV:DV) o o thuong nang
        // theo tung phan tu nhu Excel 365 — khoi tach cua tung o
        // xep chong doc, khoi hep hon dem pad; truoc day scalar()
        // tren .ref toan cot tra #VALUE! ca lan goi. Hop nhat/giao
        // nhieu vung (.areas, va .ref giao co gioi han
        // T5[Ma] Data!W2:W3) giu #VALUE! o o thuong nhu khoa lat
        // 407/415 (scalar() tu choi .areas/.ref nhieu o); vung
        // thuong co gioi han (Tbl[Ten] khoa lat 397) cung #VALUE!.
        // Trong CSE giu duong scalar anh xa theo o nhu cu.
        if arrayOrigin == nil {
            let liftGrid: [[CellValue]]?
            switch rawText {
            case .array(let r):
                liftGrid = r.count * (r.first?.count ?? 0) > 1 ? r : nil
            case .ref(_, let range):
                let spansSheet = (range.start.row == 1 && range.end.row == CellReference.maxRow)
                    || (range.start.column == 1 && range.end.column == CellReference.maxColumn)
                if spansSheet, let g = materialize(rawText), g.count * (g.first?.count ?? 0) > 1 {
                    liftGrid = g
                } else {
                    liftGrid = nil
                }
            default:
                liftGrid = nil
            }
            if let grid = liftGrid {
                func literal(_ v: CellValue) -> FormulaExpr {
                    switch v {
                    case .number(let d): return .number(d)
                    case .string(let s): return .string(s)
                    case .bool(let b): return .bool(b)
                    case .empty: return .emptyValue
                    case .error(let e): return .error(e)
                    }
                }
                var padCell: CellValue = .error(FormulaErrors.na)
                if args.count == 6, args[5] != .empty {
                    let pv = scalar(eval(args[5]))
                    if case .error(let e) = pv { return .scalar(.error(e)) }
                    padCell = pv
                }
                var blocks: [[[CellValue]]] = []
                var totalCells = 0
                for line in grid {
                    for elem in line {
                        var elementArgs = args
                        elementArgs[0] = literal(elem)
                        let block: [[CellValue]]
                        switch textSplit(elementArgs) {
                        case .array(let rows): block = rows
                        case .scalar(let c): block = [[c]]
                        default: block = [[.error(FormulaErrors.value)]]
                        }
                        totalCells += block.count * (block.first?.count ?? 0)
                        guard totalCells <= 8_388_608 else {
                            return .scalar(.error(FormulaErrors.calc))
                        }
                        blocks.append(block)
                    }
                }
                let width = blocks.map { $0.first?.count ?? 0 }.max() ?? 0
                guard width > 0 else { return bad }
                var out: [[CellValue]] = []
                for block in blocks {
                    for row in block {
                        out.append(row.count == width ? row
                            : row + [CellValue](repeating: padCell, count: width - row.count))
                    }
                }
                return .array(out)
            }
        }
        var tv = scalar(rawText)
        // M7 lat 413: van ban la luoi xep chong/mang nhieu o o o
        // thuong — scalar() che loi that o o dau luoi thanh #VALUE!
        // (hop nhat chua vung giao rong: o dau la #NULL! phai lan
        // nguyen ven); o dau khong loi giu #VALUE! nhu cu.
        if arrayOrigin == nil, case .error(let e) = tv, e == FormulaErrors.value {
            switch rawText {
            case .array(let rows), .areas(let rows, _):
                if let first = rows.first?.first, case .error = first { tv = first }
            default: break
            }
        }
        if case .error(let e) = tv { return .scalar(.error(e)) }
        let textScalars = Array(FormulaEvaluator.text(tv).unicodeScalars)
        guard !textScalars.isEmpty else { return bad }
        let (colDelims, colErr) = splitDelimiters(args[1])
        if let e = colErr { return .scalar(e) }
        var rowDelims: [[Unicode.Scalar]]? = nil
        if args.count >= 3 {
            let (rd, rErr) = splitDelimiters(args[2])
            if let e = rErr { return .scalar(e) }
            rowDelims = rd
        }
        guard colDelims != nil || rowDelims != nil else { return bad }
        var ignoreEmpty = false
        if args.count >= 4, args[3] != .empty {
            let v = scalar(eval(args[3]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let b = bool(v) else { return bad }
            ignoreEmpty = b
        }
        var caseInsensitive = false
        if args.count >= 5, args[4] != .empty {
            let v = scalar(eval(args[4]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = number(v), n.isFinite else { return bad }
            let m = n.rounded(.towardZero)
            guard m == 0 || m == 1 else { return bad }
            caseInsensitive = m == 1
        }
        var pad: CellValue = .error(FormulaErrors.na)
        if args.count == 6, args[5] != .empty {
            let v = scalar(eval(args[5]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            pad = v
        }
        let rowStrings: [[Unicode.Scalar]] = rowDelims.map {
            Self.splitSegments(textScalars, by: $0, caseInsensitive: caseInsensitive)
        } ?? [textScalars]
        var rows: [[[Unicode.Scalar]]] = []
        rows.reserveCapacity(rowStrings.count)
        for rs in rowStrings {
            rows.append(colDelims.map {
                Self.splitSegments(rs, by: $0, caseInsensitive: caseInsensitive)
            } ?? [rs])
        }
        if ignoreEmpty {
            rows = rows.map { $0.filter { !$0.isEmpty } }.filter { !$0.isEmpty }
        }
        guard !rows.isEmpty else { return bad }
        let maxCols = rows.map { $0.count }.max() ?? 0
        guard rows.count * maxCols <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.calc))
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows.count)
        for r in rows {
            var line: [CellValue] = r.map { .string(Self.stringFromScalars($0)) }
            while line.count < maxCols { line.append(pad) }
            out.append(line)
        }
        return .array(out)
    }

    // MARK: REGEXTEST / REGEXEXTRACT / REGEXREPLACE (M7 lát 88, INBOX-MAC #17)

    /// Biên dịch mẫu regex theo vị Excel (PCRE2, Microsoft 365): ICU của
    /// NSRegularExpression đủ gần cho mẫu thường dùng (lớp ký tự, lượng từ,
    /// nhóm, neo, xen kẽ, nhìn trước/sau, nhóm có tên); cờ nội tuyến (?i)…
    /// Excel không hỗ trợ → nil; (?P<tên>…) dịch sang (?<tên>…) cho ICU;
    /// \K của PCRE2 không có trong ICU → nil; mẫu rỗng / mẫu sai → nil.
    /// Khác biệt đã biết với Excel (kiểm bằng Excel thật, #11): dấu `.` của
    /// ICU khớp 1 đơn vị UTF-16 nên không khớp ký tự ngoài BMP (vd. emoji);
    /// mẫu rỗng Excel chấp nhận, ICU trên Linux từ chối.
    private static func regexCompile(_ pattern: String, caseInsensitive: Bool) -> NSRegularExpression? {
        let chars = Array(pattern)
        var out = ""
        out.reserveCapacity(pattern.count)
        var i = 0
        var inClass = false
        while i < chars.count {
            let c = chars[i]
            if c == "\\", i + 1 < chars.count {
                if chars[i + 1] == "K" { return nil }
                out.append(c); out.append(chars[i + 1]); i += 2; continue
            }
            if c == "[" { inClass = true }
            if c == "]" { inClass = false }
            if c == "(", !inClass, i + 1 < chars.count, chars[i + 1] == "?" {
                if i + 2 < chars.count {
                    let n = chars[i + 2]
                    if n == "P", i + 3 < chars.count, chars[i + 3] == "<" {
                        out += "(?<"; i += 4; continue
                    }
                    if n == "<" { out += "(?<"; i += 3; continue } // (?<tên>…), (?<=…), (?<!…)
                    if n == "=" || n == "!" || n == ":" {
                        out += "(?"; out.append(n); i += 3; continue
                    }
                    if n.isLetter || n == "-" { return nil } // cờ nội tuyến (?i), (?i:…), (?-i)…
                }
                out += "(?"; i += 2; continue
            }
            out.append(c); i += 1
        }
        do {
            return try NSRegularExpression(pattern: out, options: caseInsensitive ? [.caseInsensitive] : [])
        } catch { return nil }
    }

    /// Cắt chuỗi theo NSRange UTF-16 của NSRegularExpression (an toàn với ký
    /// tự ngoài BMP nhờ NSString).
    private static func regexSubstring(_ text: String, _ range: NSRange) -> String {
        guard range.location != NSNotFound,
              range.location >= 0, range.location + range.length <= text.utf16.count else { return "" }
        return (text as NSString).substring(with: range)
    }

    /// Đọc đối số cờ phân biệt hoa/thường (mặc định 0 = phân biệt); chỉ nhận 0/1.
    private func regexCaseFlag(_ args: [FormulaExpr], _ idx: Int) -> (Bool?, CellValue?) {
        guard args.count > idx, args[idx] != .empty else { return (false, nil) }
        let v = scalar(eval(args[idx]))
        if case .error(let e) = v { return (nil, .error(e)) }
        guard let n = number(v), n.isFinite else { return (nil, .error(FormulaErrors.value)) }
        let m = n.rounded(.towardZero)
        guard m == 0 || m == 1 else { return (nil, .error(FormulaErrors.value)) }
        return (m == 1, nil)
    }

    /// Đọc văn bản + mẫu (cả hai ép sang chuỗi như Excel); lỗi lan truyền.
    private func regexTextPattern(_ args: [FormulaExpr]) -> (String, String, CellValue?) {
        let tv = scalar(eval(args[0]))
        if case .error(let e) = tv { return ("", "", .error(e)) }
        let pv = scalar(eval(args[1]))
        if case .error(let e) = pv { return ("", "", .error(e)) }
        return (FormulaEvaluator.text(tv), FormulaEvaluator.text(pv), nil)
    }

    /// REGEXTEST(văn_bản, mẫu, [phân_biệt_hoa_thường=0]): TRUE nếu mẫu khớp
    /// một phần văn bản, FALSE nếu không; mẫu sai / cờ sai / sai số đối số
    /// → #VALUE!; lỗi trong đối số lan truyền.
    /// M7 lat 384: nang REGEX* theo tung phan tu khi text/pattern/
    /// replacement/flag la mang hoac hop nhat tran (Excel 365 tran
    /// dong; truoc day scalar() o o thuong -> #VALUE! ca lan goi).
    /// Phat broadcast nhu liftScalar; 3D thuong -> #VALUE! ca lan
    /// goi; trong CSE (arrayOrigin) giu duong scalar anh xa theo o.
    /// Tra nil = khong co luoi nhieu o de nang (duong scalar cu).
    private func regexLift(_ args: [FormulaExpr], _ indices: [Int],
                           _ core: ([FormulaExpr]) -> EvalValue) -> EvalValue? {
        if arrayOrigin != nil { return nil }
        func literal(_ v: CellValue) -> FormulaExpr {
            switch v {
            case .number(let d): return .number(d)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .empty: return .emptyValue
            case .error(let e): return .error(e)
            }
        }
        var grids: [Int: [[CellValue]]] = [:]
        var shape: (rows: Int, cols: Int)? = nil
        for k in indices where k < args.count {
            if args[k] == .empty { continue }
            let v = eval(args[k])
            if isPlain3DBlocked(v, args[k]) { return .scalar(.error(FormulaErrors.value)) }
            let grid: [[CellValue]]?
            switch v {
            case .array(let rows), .areas(let rows, _): grid = rows
            case .ref: grid = materialize(v)
            case .scalar, .lambda, .omitted: grid = nil
            }
            guard let g = grid else { continue }
            let r = g.count, c = g.first?.count ?? 0
            guard r > 0, c > 0 else { return .scalar(.error(FormulaErrors.value)) }
            if r == 1, c == 1 { continue }
            if let s = shape, s.rows != r || s.cols != c {
                return .scalar(.error(FormulaErrors.value))
            }
            shape = (r, c)
            grids[k] = g
        }
        guard let shape else { return nil }
        var out: [[CellValue]] = []
        out.reserveCapacity(shape.rows)
        for i in 0..<shape.rows {
            var line: [CellValue] = []
            line.reserveCapacity(shape.cols)
            for j in 0..<shape.cols {
                var elementArgs = args
                for (k, g) in grids { elementArgs[k] = literal(g[i][j]) }
                let r = core(elementArgs)
                switch r {
                case .scalar(let c): line.append(c)
                case .array, .areas:
                    // Ket qua mot phan tu la mang (REGEXEXTRACT mode
                    // 1/2 tren text nhieu o, ke ca mang 1x1) -> #CALC!
                    // (mang cua mang, nhu lambda tra mang trong MAP).
                    return .scalar(.error(FormulaErrors.calc))
                case .ref(let sh, let rr):
                    guard rr.start == rr.end else {
                        return .scalar(.error(FormulaErrors.calc))
                    }
                    line.append(valueAt(sheet: sh, ref: rr.start))
                case .lambda, .omitted:
                    return .scalar(.error(FormulaErrors.calc))
                }
            }
            out.append(line)
        }
        return .array(out)
    }

    private func regexTest(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard (2...3).contains(args.count) else { return bad }
        if let lifted = regexLift(args, [0, 1, 2], { self.regexTest($0) }) { return lifted }
        let (text, pattern, err) = regexTextPattern(args)
        if let e = err { return .scalar(e) }
        let (ci, cerr) = regexCaseFlag(args, 2)
        if let e = cerr { return .scalar(e) }
        guard let rx = Self.regexCompile(pattern, caseInsensitive: ci ?? false) else { return bad }
        let range = NSRange(text.startIndex..., in: text)
        return .scalar(.bool(rx.firstMatch(in: text, options: [], range: range) != nil))
    }

    /// REGEXEXTRACT(văn_bản, mẫu, [chế_độ_trả=0], [phân_biệt_hoa_thường=0]):
    /// 0 = lần khớp đầu; 1 = mọi lần khớp (tràn xuống theo hàng); 2 = các
    /// nhóm bắt của lần khớp đầu (tràn xuống theo hàng; nhóm không tham gia
    /// → ""; mẫu không có nhóm → cả lần khớp). Không khớp → #N/A; chế độ
    /// trả / cờ sai / mẫu sai → #VALUE!.
    private func regexExtract(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard (2...4).contains(args.count) else { return bad }
        if let lifted = regexLift(args, [0, 1, 2, 3], { self.regexExtract($0) }) { return lifted }
        let (text, pattern, err) = regexTextPattern(args)
        if let e = err { return .scalar(e) }
        var mode = 0.0
        if args.count >= 3, args[2] != .empty {
            let v = scalar(eval(args[2]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = number(v), n.isFinite else { return bad }
            let m = n.rounded(.towardZero)
            guard (0...2).contains(m) else { return bad }
            mode = m
        }
        let (ci, cerr) = regexCaseFlag(args, 3)
        if let e = cerr { return .scalar(e) }
        guard let rx = Self.regexCompile(pattern, caseInsensitive: ci ?? false) else { return bad }
        let range = NSRange(text.startIndex..., in: text)
        let matches = rx.matches(in: text, options: [], range: range)
        guard !matches.isEmpty else { return .scalar(.error(FormulaErrors.na)) }
        guard matches.count <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.calc))
        }
        switch mode {
        case 0:
            return .scalar(.string(Self.regexSubstring(text, matches[0].range)))
        case 1:
            return .array(matches.map { [.string(Self.regexSubstring(text, $0.range))] })
        default:
            let m0 = matches[0]
            guard m0.numberOfRanges > 1 else {
                return .array([[.string(Self.regexSubstring(text, m0.range))]])
            }
            var out: [[CellValue]] = []
            out.reserveCapacity(m0.numberOfRanges - 1)
            for g in 1..<m0.numberOfRanges {
                let r = m0.range(at: g)
                out.append([.string(r.location == NSNotFound ? "" : Self.regexSubstring(text, r))])
            }
            return .array(out)
        }
    }

    /// Mở rộng mẫu thay thế theo vị Excel: $$ → "$"; $n → nhóm n (lấy tiền
    /// tố dài nhất còn là số nhóm hợp lệ, như ICU: "$10" với 2 nhóm = nhóm 1
    /// + "0"); $0 → cả lần khớp; ${tên} → nhóm có tên; "$" lẻ → "$" nguyên
    /// dạng; dấu \ không có nghĩa đặc biệt (giữ nguyên, khác ICU).
    /// Tự mở rộng thay vì dùng template của NSRegularExpression: bản Linux
    /// không thu "$$" thành "$" và không mở ${tên}.
    private static func regexExpandTemplate(_ template: String, match: NSTextCheckingResult,
                                            in text: String) -> String {
        let chars = Array(template)
        var out = ""
        var i = 0
        while i < chars.count {
            let c = chars[i]
            guard c == "$" else { out.append(c); i += 1; continue }
            if i + 1 < chars.count, chars[i + 1] == "$" { out.append("$"); i += 2; continue }
            if i + 1 < chars.count, chars[i + 1] == "{" {
                if let close = chars[(i + 2)...].firstIndex(of: "}") {
                    let name = String(chars[(i + 2)..<close])
                    let r = match.range(withName: name)
                    if r.location != NSNotFound { out += regexSubstring(text, r) }
                    else { out += String(chars[i...close]) }
                    i = chars.index(after: close); continue
                }
                out.append(c); i += 1; continue
            }
            if i + 1 < chars.count, chars[i + 1].isNumber {
                var j = i + 1
                while j < chars.count, chars[j].isNumber { j += 1 }
                let digits = String(chars[(i + 1)..<j])
                var used = 0
                for len in (1...digits.count).reversed() {
                    if let g = Int(digits.prefix(len)), g <= match.numberOfRanges - 1 { used = len; break }
                }
                if used > 0, let g = Int(digits.prefix(used)) {
                    let r = match.range(at: g)
                    if r.location != NSNotFound { out += regexSubstring(text, r) }
                    out += String(digits.dropFirst(used))
                    i += 1 + digits.count; continue
                }
                out.append(c); i += 1; continue
            }
            out.append(c); i += 1
        }
        return out
    }

    /// REGEXREPLACE(văn_bản, mẫu, thay_thế, [lần=0], [phân_biệt_hoa_thường=0]):
    /// lần = 0 thay mọi lần khớp; lần dương thay đúng lần đó; lần âm đếm từ
    /// cuối; lần vượt số lần khớp → giữ nguyên văn bản; không khớp → giữ
    /// nguyên văn bản; mẫu sai / cờ sai → #VALUE!.
    private func regexReplace(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard (3...5).contains(args.count) else { return bad }
        if let lifted = regexLift(args, [0, 1, 2, 3, 4], { self.regexReplace($0) }) { return lifted }
        let (text, pattern, err) = regexTextPattern(args)
        if let e = err { return .scalar(e) }
        let rv = scalar(eval(args[2]))
        if case .error(let e) = rv { return .scalar(.error(e)) }
        let replacement = FormulaEvaluator.text(rv)
        var occurrence = 0.0
        if args.count >= 4, args[3] != .empty {
            let v = scalar(eval(args[3]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = number(v), n.isFinite else { return bad }
            occurrence = n.rounded(.towardZero)
        }
        let (ci, cerr) = regexCaseFlag(args, 4)
        if let e = cerr { return .scalar(e) }
        guard let rx = Self.regexCompile(pattern, caseInsensitive: ci ?? false) else { return bad }
        let range = NSRange(text.startIndex..., in: text)
        let matches = rx.matches(in: text, options: [], range: range)
        guard !matches.isEmpty else { return .scalar(.string(text)) }
        if occurrence == 0 {
            var out = ""
            var cursor = 0
            for m in matches {
                out += Self.regexSubstring(text, NSRange(location: cursor, length: m.range.location - cursor))
                out += Self.regexExpandTemplate(replacement, match: m, in: text)
                cursor = m.range.location + m.range.length
            }
            out += Self.regexSubstring(text, NSRange(location: cursor, length: text.utf16.count - cursor))
            return .scalar(.string(out))
        }
        let idx: Int
        if occurrence > 0 {
            guard occurrence <= Double(matches.count) else { return .scalar(.string(text)) }
            idx = Int(occurrence) - 1
        } else {
            guard -occurrence <= Double(matches.count) else { return .scalar(.string(text)) }
            idx = matches.count + Int(occurrence)
        }
        let m = matches[idx]
        let head = Self.regexSubstring(text, NSRange(location: 0, length: m.range.location))
        let tail = Self.regexSubstring(text, NSRange(location: m.range.location + m.range.length,
                                                     length: text.utf16.count - (m.range.location + m.range.length)))
        return .scalar(.string(head + Self.regexExpandTemplate(replacement, match: m, in: text) + tail))
    }

    // MARK: ARRAYTOTEXT / VALUETOTEXT (M7 lát 40, INBOX-MAC #17)

    /// Một ô thành văn bản theo Excel: concise (0) giữ nguyên chuỗi, strict (1)
    /// đặt chuỗi trong dấu ngoặc kép (nhân đôi " bên trong); số theo General
    /// 15 chữ số (lát 30), TRUE/FALSE nguyên dạng, lỗi giữ nguyên mã, ô trống
    /// → "" ở strict và rỗng ở concise.
    private static func textOfCell(_ v: CellValue, strict: Bool) -> String {
        switch v {
        case .empty: return strict ? "\"\"" : ""
        case .string(let s):
            return strict ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
        case .number(let d): return generalNumberString(d)
        case .bool(let b): return b ? "TRUE" : "FALSE"
        case .error(let e): return e
        }
    }

    /// Đọc đối số định_dạng (thứ 2, tùy chọn): bỏ trống → 0; phải là số hữu
    /// hạn, cắt phần lẻ về nguyên, chỉ nhận 0/1, còn lại → #VALUE!. Lỗi
    /// trong đối số lan truyền nguyên vẹn.
    private func arrayTextFormat(_ args: [FormulaExpr]) -> (format: Int?, error: CellValue?) {
        guard args.count >= 2, args[1] != .empty else { return (0, nil) }
        let v = scalar(eval(args[1]))
        if case .error(let e) = v { return (nil, .error(e)) }
        guard let n = number(v), n.isFinite else { return (nil, .error(FormulaErrors.value)) }
        let m = n.rounded(.towardZero)
        guard m == 0 || m == 1 else { return (nil, .error(FormulaErrors.value)) }
        return (Int(m), nil)
    }

    /// ARRAYTOTEXT(mảng, [định_dạng]): concise (0, mặc định) trả danh
    /// sách phẳng ngăn ", " theo thứ tự hàng, không ngoặc; strict (1)
    /// trả cú pháp hằng mảng "{1,2;3,4}" (phẩy ngăn cột, chấm phẩy
    /// ngăn hàng, chuỗi trong ngoặc kép, mảng 1 ô vẫn có ngoặc).
    /// Lỗi scalar lan truyền; lambda trần → #VALUE!; vượt giới hạn
    /// phần tử → #VALUE!.
    private func arrayToText(_ args: [FormulaExpr]) -> EvalValue {
        guard (1...2).contains(args.count) else { return .scalar(.error(FormulaErrors.value)) }
        let raw = eval(args[0])
        if case .scalar(let c) = raw, case .error(let e) = c { return .scalar(.error(e)) }
        if case .lambda = raw { return .scalar(.error(FormulaErrors.value)) }
        // M7 lát 383: 3D thường (`.areas` plain3D) -> #VALUE! như
        // Excel — ARRAYTOTEXT không phải hàm gộp nên không xếp chồng
        // 3D như SUM; trước đây materialize xếp chồng cho
        // "{1;10;1}". Hợp nhất trần (plain3D=false) và giao có nguồn
        // tràn 3D thu gọn (lát 326) giữ nguyên qua materialize.
        if case .areas(_, true) = raw, !isSpillIntersectDerived(args[0]) {
            return .scalar(.error(FormulaErrors.value))
        }
        guard let grid = materialize(raw), !grid.isEmpty,
              let cols = grid.first?.count, cols > 0 else {
            return .scalar(.error(FormulaErrors.value))
        }
        let (format, ferr) = arrayTextFormat(args)
        if let e = ferr { return .scalar(e) }
        let strict = format == 1
        // M7 lát 403: định dạng concise (0) của Excel là danh sách
        // phẳng ngăn ", " theo thứ tự hàng, KHÔNG ngoặc nhọn và
        // không phân biệt hàng/cột; strict (1) mới là cú pháp hằng
        // mảng {…;…} (kể cả mảng 1 ô: {5}). Trước đây cả hai định
        // dạng đều trả dạng ngoặc — sai số Excel (tài liệu Microsoft
        // + ví dụ đối chiếu Excel thật).
        if !strict {
            let flat = grid.flatMap { line in line.map { Self.textOfCell($0, strict: false) } }
            return .scalar(.string(flat.joined(separator: ", ")))
        }
        let rows = grid.map { line in
            line.map { Self.textOfCell($0, strict: true) }.joined(separator: ",")
        }
        return .scalar(.string("{" + rows.joined(separator: ";") + "}"))
    }

    /// VALUETOTEXT(giá_trị, [định_dạng]): một giá trị thành văn bản. Dùng
    /// scalar() như các hàm scalar khác: vùng nhiều ô ngoài công thức mảng
    /// → #VALUE!, trong CSE giao ngầm theo vị trí.
    private func valueToText(_ args: [FormulaExpr]) -> EvalValue {
        guard (1...2).contains(args.count) else { return .scalar(.error(FormulaErrors.value)) }
        let v = scalar(eval(args[0]))
        if case .error(let e) = v { return .scalar(.error(e)) }
        let (format, ferr) = arrayTextFormat(args)
        if let e = ferr { return .scalar(e) }
        return .scalar(.string(Self.textOfCell(v, strict: format == 1)))
    }

    // MARK: Ma trận + thông tin (M7 lát 77, INBOX-MAC #17)

    /// Ma trận số vuông từ đối số duy nhất: trải phẳng qua materialize;
    /// không vuông, không phải 1 đối số → #VALUE!; ô rỗng/chuỗi/logic →
    /// #VALUE! (như Excel: MDETERM/MINVERSE không chấp nhận ô trống hay
    /// chuỗi trong ma trận); ô lỗi lan truyền nguyên vẹn; vượt giới hạn
    /// phần tử → #CALC!.
    private func squareNumericMatrix(_ args: [FormulaExpr]) -> (matrix: [[Double]]?, error: String?) {
        guard args.count == 1 else { return (nil, FormulaErrors.value) }
        guard let grid = materialize(evalWholeArray(args[0])) else { return (nil, FormulaErrors.calc) }
        // M7 lat 418: phan loi THAM CHIEU cua hop nhat (giao rong
        // #NULL!, cot la #REF!) lan nguyen ven truoc kiem chieu —
        // MDETERM/MINVERSE tren hop nhat chua vung loi cho dung loi
        // do thay vi #VALUE!. O loi DU LIEU trong vung that giu thu
        // tu khoa lat 403: kiem vuong truoc, roi quet o theo thu tu
        // (o trong/chu -> #VALUE!, o loi -> lan loi do).
        if let e = firstStackedRefError(of: args[0]) { return (nil, e) }
        guard !grid.isEmpty, let n = grid.first?.count, n > 0, grid.count == n,
              grid.allSatisfy({ $0.count == n }) else { return (nil, FormulaErrors.value) }
        var m: [[Double]] = []
        m.reserveCapacity(n)
        for row in grid {
            var line: [Double] = []
            line.reserveCapacity(n)
            for c in row {
                switch c {
                case .number(let d): line.append(d)
                case .error(let e): return (nil, e)
                default: return (nil, FormulaErrors.value)
                }
            }
            m.append(line)
        }
        return (m, nil)
    }

    /// MDETERM(ma_trận): định thức bằng khử Gauss có chọn trụ từng phần.
    /// Ma trận suy biến → 0 (không phải lỗi, như Excel).
    private func mdeterm(_ args: [FormulaExpr]) -> EvalValue {
        let (m, err) = squareNumericMatrix(args)
        if let err { return .scalar(.error(err)) }
        var a = m!
        let n = a.count
        var det = 1.0, sign = 1.0
        for k in 0..<n {
            var p = k, best = abs(a[k][k])
            for i in (k + 1)..<n where abs(a[i][k]) > best { best = abs(a[i][k]); p = i }
            if best == 0 { return .scalar(.number(0)) }
            if p != k { a.swapAt(p, k); sign = -sign }
            let pivot = a[k][k]
            det *= pivot
            for i in (k + 1)..<n {
                let f = a[i][k] / pivot
                if f == 0 { continue }
                for j in k..<n { a[i][j] -= f * a[k][j] }
            }
        }
        return .scalar(.number(det * sign))
    }

    /// MINVERSE(ma_trận): ma trận nghịch đảo bằng Gauss-Jordan có chọn trụ
    /// từng phần. Ma trận suy biến (trụ ≤ 1e-12 × thang) → #NUM!.
    private func minverse(_ args: [FormulaExpr]) -> EvalValue {
        let (m, err) = squareNumericMatrix(args)
        if let err { return .scalar(.error(err)) }
        var a = m!
        let n = a.count
        var inv: [[Double]] = (0..<n).map { i in (0..<n).map { j in i == j ? 1.0 : 0.0 } }
        let scale = a.flatMap { $0 }.map(abs).max() ?? 0
        let tol = 1e-12 * max(1.0, scale)
        for k in 0..<n {
            var p = k, best = abs(a[k][k])
            for i in (k + 1)..<n where abs(a[i][k]) > best { best = abs(a[i][k]); p = i }
            if best <= tol { return .scalar(.error(FormulaErrors.num)) }
            if p != k { a.swapAt(p, k); inv.swapAt(p, k) }
            let pivot = a[k][k]
            for j in 0..<n { a[k][j] /= pivot; inv[k][j] /= pivot }
            for i in 0..<n where i != k {
                let f = a[i][k]
                if f == 0 { continue }
                for j in 0..<n { a[i][j] -= f * a[k][j]; inv[i][j] -= f * inv[k][j] }
            }
        }
        return .array(inv.map { $0.map { .number($0) } })
    }

    /// SHEET([tham_chiếu]): số thứ tự sheet (1-based). Không đối số → sheet
    /// chứa công thức; tham chiếu → sheet của vùng đó; chuỗi tên sheet →
    /// sheet có tên đó (không phân biệt hoa/thường); tên không có → #REF!;
    /// đối số khác → #VALUE!.
    private func sheetFn(_ args: [FormulaExpr]) -> CellValue {
        guard args.count <= 1 else { return .error(FormulaErrors.value) }
        let names = context.sheetNames
        if args.isEmpty {
            guard let idx = names.firstIndex(of: context.currentSheet) else { return .error(FormulaErrors.ref) }
            return .number(Double(idx + 1))
        }
        switch eval(args[0]) {
        case .ref(let sh, _):
            guard let canon = context.resolveSheet(sh),
                  let idx = names.firstIndex(of: canon) else { return .error(FormulaErrors.ref) }
            return .number(Double(idx + 1))
        case .scalar(let c):
            if case .error(let e) = c { return .error(e) }
            guard case .string(let s) = c else { return .error(FormulaErrors.value) }
            guard let canon = context.resolveSheet(s),
                  let idx = names.firstIndex(of: canon) else { return .error(FormulaErrors.ref) }
            return .number(Double(idx + 1))
        case .array(let rows):
            // M7 lát 184: tham chiếu tràn (D1# / biến LET giữ tràn) là một
            // tham chiếu → số sheet của neo; mảng 1x1 ép về phần tử duy
            // nhất; trong CSE lấy tên sheet theo vị trí từng ô.
            if let (sh, _) = spillAnchor(of: args[0]) {
                guard let canon = context.resolveSheet(sh),
                      let idx = names.firstIndex(of: canon) else { return .error(FormulaErrors.ref) }
                return .number(Double(idx + 1))
            }
            // M7 lát 255: cửa sổ qua tên LAMBDA (LamRow(S1!G1#) → .call)
            // cũng là tham chiếu tràn — spillAnchor(of:) chỉ thấy
            // .spill/.name nên hỏi thêm spillWindow (một sheet) và
            // threeDSpillWindows (tràn 3D → sheet đầu tiên, S1).
            if let w = spillWindow(of: args[0]) {
                guard let canon = context.resolveSheet(w.sheet),
                      let idx = names.firstIndex(of: canon) else { return .error(FormulaErrors.ref) }
                return .number(Double(idx + 1))
            }
            if let ws = threeDSpillWindows(of: args[0]), let first = ws.first {
                guard let canon = context.resolveSheet(first.sheet),
                      let idx = names.firstIndex(of: canon) else { return .error(FormulaErrors.ref) }
                return .number(Double(idx + 1))
            }
            let c: CellValue
            if rows.count == 1, rows[0].count == 1 {
                c = rows[0][0]
            } else if arrayOrigin != nil {
                c = scalar(eval(args[0]))
            } else {
                return .error(FormulaErrors.value)
            }
            if case .error(let e) = c { return .error(e) }
            guard case .string(let s) = c else { return .error(FormulaErrors.value) }
            guard let canon = context.resolveSheet(s),
                  let idx = names.firstIndex(of: canon) else { return .error(FormulaErrors.ref) }
            return .number(Double(idx + 1))
        case .areas, .lambda, .omitted:
            return .error(FormulaErrors.value)
        }
    }

    /// SHEETS([tham_chiếu]): số sheet trong workbook (không đối số) hoặc 1
    /// khi đối số là tham chiếu một sheet (tham chiếu 3D chưa hỗ trợ);
    /// đối số khác → #VALUE!.
    private func sheetsFn(_ args: [FormulaExpr]) -> CellValue {
        guard args.count <= 1 else { return .error(FormulaErrors.value) }
        if args.isEmpty { return .number(Double(context.sheetNames.count)) }
        let v = eval(args[0])
        if case .scalar(let c) = v, case .error(let e) = c { return .error(e) }
        // M7 lát 184: tham chiếu tràn (D1# / biến LET giữ tràn) là một
        // tham chiếu → 1; mảng hằng chữ không phải tham chiếu → #VALUE!
        // (SHEETS không nâng như SHEET vì đối số phải là tham chiếu).
        if case .array = v, spillAnchor(of: args[0]) != nil { return .number(1) }
        // M7 lát 255: cửa sổ qua tên LAMBDA cũng là tham chiếu tràn —
        // spillAnchor(of:) chỉ thấy .spill/.name nên hỏi thêm
        // spillWindow/threeDSpillWindows như sheetFn.
        if case .array = v, spillWindow(of: args[0]) != nil || threeDSpillWindows(of: args[0]) != nil { return .number(1) }
        guard case .ref = v else { return .error(FormulaErrors.value) }
        return .number(1)
    }

    /// Tên sheet trong kết quả CELL("address"): như ADDRESS — giữ nguyên khi
    /// chỉ gồm chữ/số/_/./$, còn lại trích dẫn '...' (nhân đôi dấu ').
    private func quoteSheetName77(_ s: String) -> String {
        var plain = !s.isEmpty
        if plain, let first = s.unicodeScalars.first, first.value >= 48, first.value <= 57 { plain = false }
        if plain {
            for u in s.unicodeScalars {
                let v = u.value
                let ok = (v >= 65 && v <= 90) || (v >= 97 && v <= 122) || (v >= 48 && v <= 57)
                      || v == 95 || v == 46 || v == 36
                if !ok { plain = false; break }
            }
        }
        if plain, CellReference(s) != nil { plain = false }
        if plain { return s }
        return "'" + s.replacingOccurrences(of: "'", with: "''") + "'"
    }

    /// CELL(loại_thông_tin, [tham_chiếu]): chỉ các loại engine biết —
    /// address (tuyệt đối, kèm tên sheet khi khác sheet công thức), col, row,
    /// type (b = trống, l = chuỗi, v = còn lại), contents (trống → 0),
    /// filename ("" — engine không giữ đường dẫn tệp), format ("G" — engine
    /// không lưu định dạng số), width (8,43 — rộng cột mặc định của Excel).
    /// Loại khác → #VALUE!. Không tham chiếu → ô chứa công thức.
    /// Neo (sheet, ô) của vùng đầu tiên trong một hợp nhất (M7 lát 275):
    /// CELL trên hợp nhất lấy thông tin vùng 1 như Excel. Đệ quy qua hợp
    /// nhất lồng nhau; thành viên là ô/vùng/3D/tràn trực tiếp/tên/cửa sổ
    /// (tên LAMBDA/OFFSET/INDEX/TRIMRANGE/IF/LET trên tràn).
    private func firstUnionAnchor(_ e: FormulaExpr) -> (sheet: String, anchor: CellReference)? {
        switch e {
        case .union(let parts):
            guard let first = parts.first else { return nil }
            return firstUnionAnchor(first)
        case .cell(let sh, let r):
            return (context.resolveSheet(sh) ?? context.currentSheet, r)
        case .range(let sh, let r):
            return (context.resolveSheet(sh) ?? context.currentSheet, r.start)
        case .range3D(let first, _, let r):
            return (first, r.start)
        case .spill:
            return spillAnchor(of: e)
        case .name(let n):
            if let (sh, r) = context.definedNameTarget(n) { return (sh, r.start) }
            return spillAnchor(of: e)
        default:
            if let w = spillWindow(of: e) { return (w.sheet, w.range.start) }
            if let w = threeDSpillWindows(of: e)?.first { return (w.sheet, w.range.start) }
            return nil
        }
    }

    /// Loi vo huong cua vung dau tien trong hop nhat (M7 lat 418, cho
    /// CELL): phan dau (de quy qua hop nhat long nhau) danh gia ra loi
    /// vo huong thi tra loi do; phan dau la tham chieu/vung that thi nil
    /// de duong neo vung dau nhu cu.
    private func firstUnionPartError(_ e: FormulaExpr) -> String? {
        switch e {
        case .union(let parts):
            guard let first = parts.first else { return nil }
            return firstUnionPartError(first)
        default:
            if case .scalar(let cv) = eval(e), case .error(let err) = cv { return err }
            return nil
        }
    }

    private func cellFn(_ args: [FormulaExpr]) -> CellValue {
        guard (1...2).contains(args.count) else { return .error(FormulaErrors.value) }
        let t = scalar(eval(args[0]))
        if case .error(let e) = t { return .error(e) }
        guard case .string(let kind) = t else { return .error(FormulaErrors.value) }
        let sheet: String
        let ref: CellReference
        if args.count == 2 {
            switch eval(args[1]) {
            case .ref(let sh, let r):
                sheet = context.resolveSheet(sh) ?? sh
                ref = r.start
            case .array:
                // M7 lát 184: tham chiếu tràn (D1# / biến LET giữ tràn)
                // lấy ô neo; mảng hằng/kết quả hàm không phải tham chiếu.
                // M7 lát 243: cửa sổ qua tên LAMBDA — như rowColumnArray,
                // lấy neo qua spillWindow khi spillAnchor nil.
                // M7 lát 309: vùng thường qua nhánh IF / ràng buộc
                // LAMBDA/LET — lấy ô neo qua `plainRangeRef` (vùng của
                // biến đã ghi trong `plainRefs`, hoặc theo biểu thức).
                guard let (sh, anchor) = spillAnchor(of: args[1])
                    ?? spillWindow(of: args[1]).map({ (sheet: $0.sheet, anchor: $0.range.start) })
                    ?? plainRangeRef(of: args[1]).map({ (sheet: $0.sheet, anchor: $0.range.start) })
                    // M7 lat 425: ten giu tran truc tiep (GiaDiemTran =
                    // BA60#) va INDIRECT("BA60#") — neo qua
                    // branchSpillAnchor/indirectSpillAnchor nhu
                    // ISFORMULA (lat 247), truoc day #VALUE!.
                    ?? branchSpillAnchor(of: args[1])
                    ?? indirectSpillAnchor(of: args[1]) else { return .error(FormulaErrors.value) }
                sheet = context.resolveSheet(sh) ?? sh
                ref = anchor
            case .areas:
                // M7 lát 323: giao nhau bằng khoảng trắng với vùng tràn
                // 3D nhiều cửa sổ — CELL lấy neo vùng đầu tiên (quy tắc
                // vùng đầu tiên, MS Learn; như CELL trên hợp nhất, lát
                // 275). Mô tả qua `multiAreaDescriptor` theo được
                // LET/LAMBDA/INDIRECT/CHOOSE/IF/OFFSET giữ tràn 3D và
                // vùng 3D thường (như ROW ở lát 322); hợp nhất → mô tả
                // nil nên vẫn rơi xuống `firstUnionAnchor` như cũ.
                // M7 lát 358: giao CỦA hợp nhất cho mô tả `.union`
                // (mỗi phần đã giao) nên `firstArea` nil — lấy neo
                // phần đầu qua `firstAreaIncludingUnion` (quy tắc vùng
                // đầu tiên, như trên); hợp nhất trần vẫn giữ đường
                // `firstUnionAnchor` như cũ.
                if let desc = multiAreaDescriptor(of: args[1]), let (sh, box) = desc.firstAreaIncludingUnion {
                    sheet = context.resolveSheet(sh) ?? sh
                    ref = box.start
                } else if let e = firstUnionPartError(args[1]) {
                    // M7 lat 418: vung dau cua hop nhat la loi vo huong
                    // (giao rong #NULL!, cot la #REF!, bang 0 hang
                    // #VALUE!) thi CELL lan loi do (quy tac vung dau
                    // tien cua Excel) thay vi #VALUE! chung.
                    return .error(e)
                } else {
                    guard let (sh, anchor) = firstUnionAnchor(args[1]) else { return .error(FormulaErrors.value) }
                    sheet = context.resolveSheet(sh) ?? sh
                    ref = anchor
                }
            case .scalar(let v):
                // M7 lát 323: lỗi vô hướng của đối số tham chiếu lan
                // nguyên vẹn (#NULL! khi giao không chồng lấn, #REF!
                // của INDIRECT lạ, ...); giá trị thường → #VALUE!.
                if case .error(let e) = v { return .error(e) }
                // M7 lat 425: `@` tren tran/vung eval ra vo huong cua
                // o giao — CELL lay chinh o giao (dia chi/row/col/
                // contents cua o do), khong phai #VALUE!.
                if let (sh0, target) = intersectTargetCell(of: args[1]) {
                    sheet = context.resolveSheet(sh0) ?? sh0
                    ref = target
                    break
                }
                return .error(FormulaErrors.value)
            default:
                return .error(FormulaErrors.value)
            }
        } else {
            guard let anchor = intersectAnchor ?? position else { return .error(FormulaErrors.value) }
            sheet = context.currentSheet
            ref = anchor
        }
        switch kind.lowercased() {
        case "address":
            let body = "$" + CellReference.columnName(ref.column) + "$" + String(ref.row)
            if sheet == context.currentSheet { return .string(body) }
            return .string(quoteSheetName77(sheet) + "!" + body)
        case "col": return .number(Double(ref.column))
        case "row": return .number(Double(ref.row))
        case "type":
            // M7 lát 125: ô kề của vùng tràn có kiểu giá trị tràn, không phải trống.
            switch valueAt(sheet: sheet, ref: ref) {
            case .empty: return .string("b")
            case .string: return .string("l")
            default: return .string("v")
            }
        case "contents":
            // M7 lát 125: CELL("contents") trên ô kề của vùng tràn trả giá trị tràn.
            let v = valueAt(sheet: sheet, ref: ref)
            if case .empty = v { return .number(0) }
            return v
        case "filename": return .string("")
        case "format": return .string("G")
        case "width": return .number(8.43)
        // M7 lát 411: engine không lưu định dạng/khóa ô nên bốn loại còn
        // lại trả mặc định của ô chưa định dạng như Excel (khóa = 1,
        // ngoặc âm = 0, tiền tố = "", màu âm = 0).
        case "protect": return .number(1)
        case "parentheses": return .number(0)
        case "prefix": return .string("")
        case "color": return .number(0)
        default: return .error(FormulaErrors.value)
        }
    }

    /// INFO(loại_thông_tin): release ("16.0"), system ("mac"), recalc
    /// ("Automatic"), numfile (số sheet của workbook), origin ("$A$1" —
    /// engine không có cửa sổ cuộn), directory ("" — engine không giữ thư
    /// mục), osversion (chuỗi hệ điều hành của máy chạy — phụ thuộc môi
    /// trường, không kiểm giá trị cụ thể). memavail/memused/totmem và loại
    /// lạ → #VALUE!.
    private func infoFn(_ args: [FormulaExpr]) -> CellValue {
        guard args.count == 1 else { return .error(FormulaErrors.value) }
        let t = scalar(eval(args[0]))
        if case .error(let e) = t { return .error(e) }
        guard case .string(let kind) = t else { return .error(FormulaErrors.value) }
        switch kind.lowercased() {
        case "directory": return .string("")
        case "numfile": return .number(Double(context.sheetNames.count))
        case "origin": return .string("$A$1")
        case "osversion": return .string(ProcessInfo.processInfo.operatingSystemVersionString)
        case "recalc": return .string("Automatic")
        case "release": return .string("16.0")
        case "system": return .string("mac")
        default: return .error(FormulaErrors.value)
        }
    }

    // MARK: Hàm trợ giúp LAMBDA — MAP / BYROW / BYCOL / SCAN / REDUCE / MAKEARRAY (M7 lát 29, INBOX-MAC #17)

    /// Lấy lambda từ một biểu thức đối số (tính bằng eval() để giữ nguyên
    /// EvalValue.lambda — không đi qua scalar() vì nó biến lambda trần thành
    /// #VALUE!). Trả (lambda, lỗi): lỗi != nil khi đối số tự nó là lỗi scalar
    /// (lan truyền nguyên vẹn như các hàm khác); lambda == nil và lỗi == nil
    /// khi đối số không phải lambda → #VALUE!.
    private func lambdaFromArg(_ expr: FormulaExpr) -> (lambda: (params: [String], body: FormulaExpr, captured: [String: EvalValue])?, error: CellValue?) {
        let v = eval(expr)
        if case .scalar(let c) = v, case .error = c { return (nil, c) }
        guard case .lambda(let params, let body, let captured) = v else { return (nil, nil) }
        return ((params, body, captured), nil)
    }

    /// Ép kết quả trả về của lambda về một ô: scalar giữ nguyên (kể cả ô lỗi —
    /// tầng trên giữ nó trong lưới như Excel); mảng/vùng đúng 1 ô lấy ô đó;
    /// mảng nhiều ô hoặc giá trị hàm → nil (lỗi cấu trúc, tầng trên trả
    /// #VALUE!). Không dùng giao ngầm theo vị trí như scalar().
    private func singleCellValue(_ v: EvalValue) -> CellValue? {
        switch v {
        case .scalar(let c): return c
        case .lambda, .omitted: return nil
        case .array(let rows), .areas(let rows, _):
            guard rows.count == 1, rows[0].count == 1 else { return nil }
            return rows[0][0]
        case .ref(let sh, let r):
            guard r.start == r.end else { return nil }
            // M7 lát 125: ô kề của vùng tràn đọc giá trị tràn.
            return valueAt(sheet: sh, ref: r.start)
        }
    }

    /// M7 lát 395: lỗi cấu trúc khi lambda của MAP/BYROW/BYCOL/SCAN/
    /// MAKEARRAY (và LAMBDA tổng hợp của GROUPBY/PIVOTBY) trả kết quả
    /// không ép được về một ô. Excel trả #CALC! khi lambda trả MẢNG
    /// nhiều ô (mảng lồng nhau không được hỗ trợ — Exceljet/Microsoft
    /// ghi #CALC!; engine trước đây khóa #VALUE! UNVERIFIED từ lát
    /// 28/261, nay sửa theo Excel); lambda trả lambda/tham số bị bỏ
    /// qua giữ #VALUE!.
    private func lambdaStructureError(_ v: EvalValue) -> CellValue {
        switch v {
        case .array, .areas:
            return .error(FormulaErrors.calc)
        case .ref(_, let r) where r.start != r.end:
            return .error(FormulaErrors.calc)
        default:
            return .error(FormulaErrors.value)
        }
    }

    /// MAP(mảng1, [mảng2, ...], lambda): áp lambda cho từng phần tử; lambda
    /// nhận đúng số đối số bằng số mảng; các mảng phải cùng kích thước, lệch
    /// → #VALUE!. Phần tử mảng là lỗi scalar → lan ra nguyên vẹn (qua
    /// applyLambdaValues, như lát 28); lambda trả lỗi cho một phần tử thì lỗi
    /// đó ở lại đúng ô đó trong lưới như Excel.
    private func mapArray(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard args.count >= 2 else { return bad }
        let (lam, lamErr) = lambdaFromArg(args[args.count - 1])
        if let e = lamErr { return .scalar(e) }
        guard let lam, lam.params.count == args.count - 1 else { return bad }
        // M7 lat 431: luoi LOGIC (toan cot 1048576 hang) thay
        // materialize ep du — materialize trong ngu canh ep mang
        // dung du 1048576 hang roi tran maxElementwiseCells 1M
        // tra #CALC! cho MAP(A:A,...) hop le nhu Excel; tran
        // 8.388.608 o nhu cac ham dinh hinh lat 431.
        var grids: [LogicalGrid] = []
        grids.reserveCapacity(args.count - 1)
        for a in args.dropLast() {
            let v = eval(a)
            // M7 lat 384: mang la 3D thuong -> #VALUE! (cong plain3D).
            if isPlain3DBlocked(v, a) { return bad }
            guard let g = logicalGrid(v, a) else {
                // M7 lat 431: logicalGrid tra nil cho mang/hop nhat 0
                // hang (hop nhat toan phan rong, vd. (T3[Gia],T3[Ten]))
                // — mang rong -> #CALC! nhu Excel (khoa lat 395/418;
                // materialize cu tra luoi [] roi guard duoi cho CALC).
                // Nil vi luoi cat vuot tran 4M giu #VALUE! nhu cu.
                switch v {
                case .array(let rows), .areas(let rows, _):
                    if rows.isEmpty || (rows.first?.count ?? 0) == 0 {
                        return .scalar(.error(FormulaErrors.calc))
                    }
                default: break
                }
                return bad
            }
            // M7 lát 395: mảng rỗng (0 hàng/0 cột) -> #CALC! như Excel.
            guard g.rows > 0, g.cols > 0 else {
                return .scalar(.error(FormulaErrors.calc))
            }
            grids.append(g)
        }
        // M7 lát 403: mảng lệch kích thước đệm #N/A như Excel
        // (MAP({1,2,3},{10,20},LAMBDA(a,b,a+b)) -> {11,22,#N/A});
        // trước đây trả #VALUE! toàn bộ. Hình kết quả là max theo
        // từng chiều; ô thiếu phần tử nhận #N/A làm giá trị vào
        // lambda như đệm mảng động.
        let rows = grids.map { $0.rows }.max() ?? 0
        let cols = grids.map { $0.cols }.max() ?? 0
        guard rows * cols <= 8_388_608 else {
            return .scalar(.error(FormulaErrors.calc))
        }
        // M7 lat 431: hang duoi vung dung cua moi luoi deu trong —
        // lambda thuan (than khong chua loi goi nao) cho cung mot
        // ket qua tren bo gia tri toan trong, nho lai de MAP toan
        // cot khong goi lambda 1048576 lan.
        func bodyHasCall(_ e: FormulaExpr) -> Bool {
            switch e {
            case .call, .apply: return true
            case .binary(_, let a, let b), .rangeOp(let a, let b), .spaceIntersect(let a, let b):
                return bodyHasCall(a) || bodyHasCall(b)
            case .unary(_, let a), .percent(let a), .intersect(let a), .spill(let a):
                return bodyHasCall(a)
            case .union(let parts):
                return parts.contains(where: bodyHasCall)
            default:
                return false
            }
        }
        let memoBlank = !bodyHasCall(lam.body)
        var blankResult: CellValue? = nil
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                let vals = grids.map { g -> EvalValue in
                    if i < g.rows, j < g.cols { return .scalar(g.cell(i, j)) }
                    return .scalar(.error(FormulaErrors.na))
                }
                let allBlank = vals.allSatisfy { v in
                    if case .scalar(.empty) = v { return true }
                    return false
                }
                if allBlank, memoBlank, let c = blankResult {
                    line.append(c)
                    continue
                }
                // M7 lat 384: phan tu loi duoc dua vao lambda nhu gia tri
                // (Excel: x*2 -> loi dung o do, IFERROR(x*2,0) -> 0);
                // truoc day MAP tra loi ca lan goi khi gap phan tu loi.
                let r = applyLambdaValues(params: lam.params, body: lam.body, captured: lam.captured, values: vals)
                guard let c = singleCellValue(r) else { return .scalar(lambdaStructureError(r)) }
                if allBlank, memoBlank { blankResult = c }
                line.append(c)
            }
            out.append(line)
        }
        return .array(out)
    }

    /// BYROW(mảng, lambda): lambda nhận 1 đối số là một hàng (mảng 1×n);
    /// trả về cột n×1 (một kết quả mỗi hàng). Lambda phải nhận đúng 1 tham số
    /// và trả một giá trị đơn mỗi hàng, nếu không → #VALUE!.
    private func byRowArray(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard args.count == 2 else { return bad }
        let (lam, lamErr) = lambdaFromArg(args[1])
        if let e = lamErr { return .scalar(e) }
        guard let lam, lam.params.count == 1 else { return bad }
        let arrV = eval(args[0])
        if isPlain3DBlocked(arrV, args[0]) { return bad }
        guard let grid = materialize(arrV) else { return bad }
        // M7 lát 395: mảng rỗng -> #CALC! như Excel.
        guard !grid.isEmpty, let cols = grid.first?.count, cols > 0 else {
            return .scalar(.error(FormulaErrors.calc))
        }
        guard grid.count <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.calc))
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(grid.count)
        for row in grid {
            let r = applyLambdaValues(params: lam.params, body: lam.body, captured: lam.captured,
                                      values: [.array([row])])
            guard let c = singleCellValue(r) else { return .scalar(lambdaStructureError(r)) }
            out.append([c])
        }
        return .array(out)
    }

    /// BYCOL(mảng, lambda): lambda nhận 1 đối số là một cột (mảng n×1);
    /// trả về hàng 1×m (một kết quả mỗi cột).
    private func byColArray(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard args.count == 2 else { return bad }
        let (lam, lamErr) = lambdaFromArg(args[1])
        if let e = lamErr { return .scalar(e) }
        guard let lam, lam.params.count == 1 else { return bad }
        let arrV = eval(args[0])
        if isPlain3DBlocked(arrV, args[0]) { return bad }
        guard let grid = materialize(arrV) else { return bad }
        // M7 lát 395: mảng rỗng -> #CALC! như Excel.
        guard !grid.isEmpty, let cols = grid.first?.count, cols > 0 else {
            return .scalar(.error(FormulaErrors.calc))
        }
        guard cols <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.calc))
        }
        var out: [CellValue] = []
        out.reserveCapacity(cols)
        for j in 0..<cols {
            let col = grid.map { [$0[j]] }
            let r = applyLambdaValues(params: lam.params, body: lam.body, captured: lam.captured,
                                      values: [.array(col)])
            guard let c = singleCellValue(r) else { return .scalar(lambdaStructureError(r)) }
            out.append(c)
        }
        return .array([out])
    }

    /// SCAN(giá_trị_đầu, mảng, lambda): lambda(acc, giá_trị) → acc mới; trả
    /// về mảng cùng kích thước chứa các giá trị tích lũy từng bước (duyệt theo
    /// hàng). Acc giữa chừng là lỗi scalar → lan ra nguyên vẹn (theo đúng
    /// cách applyLambdaValues lan lỗi đối số scalar); acc là mảng nhiều ô
    /// → #VALUE!.
    private func scanArray(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard args.count == 3 else { return bad }
        let initV = eval(args[0])
        if case .scalar(let c) = initV, case .error = c { return .scalar(c) }
        let (lam, lamErr) = lambdaFromArg(args[2])
        if let e = lamErr { return .scalar(e) }
        guard let lam, lam.params.count == 2 else { return bad }
        let arrV = eval(args[1])
        if isPlain3DBlocked(arrV, args[1]) { return bad }
        guard let grid = materialize(arrV) else { return bad }
        // M7 lát 395: mảng rỗng -> #CALC! như Excel.
        guard !grid.isEmpty, let cols = grid.first?.count, cols > 0 else {
            return .scalar(.error(FormulaErrors.calc))
        }
        guard grid.count * cols <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.calc))
        }
        var acc = initV
        var out: [[CellValue]] = []
        out.reserveCapacity(grid.count)
        for row in grid {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for cell in row {
                let r = applyLambdaValues(params: lam.params, body: lam.body, captured: lam.captured,
                                          values: [acc, .scalar(cell)])
                guard let c = singleCellValue(r) else { return .scalar(lambdaStructureError(r)) }
                // M7 lat 384: acc loi o lai dung o do va tiep tuc (cac o
                // sau nhan acc loi; IFERROR trong lambda hoi phuc duoc)
                // nhu Excel — truoc day SCAN tra loi ca lan goi.
                line.append(c)
                acc = .scalar(c)
            }
            out.append(line)
        }
        return .array(out)
    }

    /// REDUCE(giá_trị_đầu, mảng, lambda): lambda(acc, giá_trị) → acc; trả về
    /// một giá trị duy nhất — scalar, hoặc mảng nếu acc cuối là mảng (trả
    /// nguyên EvalValue cuối để tràn như mảng động). Acc giữa chừng là lỗi
    /// scalar → lan ra nguyên vẹn.
    private func reduceArray(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard args.count == 3 else { return bad }
        // M7 lát 395: initial_value bỏ trống (REDUCE(,mảng,lambda)) —
        // Excel lấy phần tử đầu làm acc khởi tạo và gọi lambda từ phần
        // tử thứ hai; mảng rỗng + không init -> #CALC!; mảng rỗng +
        // có init -> trả init (Microsoft REDUCE).
        let initOmitted = args[0] == .empty
        let initV = eval(args[0])
        if !initOmitted, case .scalar(let c) = initV, case .error = c { return .scalar(c) }
        let (lam, lamErr) = lambdaFromArg(args[2])
        if let e = lamErr { return .scalar(e) }
        guard let lam, lam.params.count == 2 else { return bad }
        let arrV = eval(args[1])
        if isPlain3DBlocked(arrV, args[1]) { return bad }
        guard let grid = materialize(arrV) else { return bad }
        guard !grid.isEmpty, let cols = grid.first?.count, cols > 0 else {
            return initOmitted ? .scalar(.error(FormulaErrors.calc)) : initV
        }
        var acc = initV
        var flatIndex = 0
        for row in grid {
            for cell in row {
                if initOmitted, flatIndex == 0 {
                    acc = .scalar(cell)
                    flatIndex += 1
                    continue
                }
                flatIndex += 1
                let r = applyLambdaValues(params: lam.params, body: lam.body, captured: lam.captured,
                                          values: [acc, .scalar(cell)])
                if case .scalar(let c) = r, case .error = c { return .scalar(c) }
                acc = r
            }
        }
        return acc
    }

    /// MAKEARRAY(hàng, cột, lambda): lambda(hàng, cột) → giá trị, chỉ số
    /// 1-based; hàng/cột phải là số nguyên dương (không nguyên, âm, 0, không
    /// phải số → #VALUE!); lambda phải nhận đúng 2 tham số; lưới vượt giới
    /// hạn phần tử → #CALC! (theo đúng ngưỡng của SEQUENCE).
    private func makeArray(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard args.count == 3 else { return bad }
        let rv = scalar(eval(args[0]))
        if case .error(let e) = rv { return .scalar(.error(e)) }
        let cv = scalar(eval(args[1]))
        if case .error(let e) = cv { return .scalar(.error(e)) }
        guard let rn = number(rv), rn.isFinite, rn == rn.rounded(.towardZero), rn >= 1,
              rn <= Double(Self.maxElementwiseCells) else { return bad }
        guard let cn = number(cv), cn.isFinite, cn == cn.rounded(.towardZero), cn >= 1,
              cn <= Double(Self.maxElementwiseCells) else { return bad }
        guard rn * cn <= Double(Self.maxElementwiseCells) else {
            return .scalar(.error(FormulaErrors.calc))
        }
        let (lam, lamErr) = lambdaFromArg(args[2])
        if let e = lamErr { return .scalar(e) }
        guard let lam, lam.params.count == 2 else { return bad }
        let rows = Int(rn), cols = Int(cn)
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                let r = applyLambdaValues(params: lam.params, body: lam.body, captured: lam.captured,
                                          values: [.scalar(.number(Double(i + 1))),
                                                   .scalar(.number(Double(j + 1)))])
                guard let c = singleCellValue(r) else { return .scalar(lambdaStructureError(r)) }
                line.append(c)
            }
            out.append(line)
        }
        return .array(out)
    }

    // MARK: Ép kiểu

    /// nil nếu không đổi được sang số (chuỗi không phải số). Lỗi phải được xử lý trước.
    func number(_ v: CellValue) -> Double? {
        switch v {
        case .empty: return 0
        case .number(let d): return d
        case .bool(let b): return b ? 1 : 0
        case .string(let s):
            let t = s.trimmingCharacters(in: .whitespaces)
            guard !t.isEmpty else { return nil }
            if let d = Double(t), d.isFinite { return d }
            // M7 lat 413: ep chuoi so nhu Excel trong phep toan/doi so
            // so — phan tram ("7%"+0 = 0,07), dau phan cach ngan va
            // ngay/gio dang chuoi cung ep duoc nhu VALUE (parseValue
            // lat 91); truoc day chi Double tran nen (hop nhat)+0 hong
            // o o "7%". So sanh giu nguyen thu tu kieu (compare()).
            return Self.parseValue(t)
        case .error: return nil
        }
    }

    func bool(_ v: CellValue) -> Bool? {
        switch v {
        case .empty: return false
        case .bool(let b): return b
        case .number(let d): return d != 0
        case .string(let s):
            switch s.uppercased() { case "TRUE": return true; case "FALSE": return false; default: return nil }
        case .error: return nil
        }
    }

    static func text(_ v: CellValue) -> String {
        switch v {
        case .empty: return ""
        case .string(let s): return s
        case .bool(let b): return b ? "TRUE" : "FALSE"
        case .error(let e): return e
        case .number(let d):
            return FormulaEvaluator.generalNumberString(d)
        }
    }

    /// Định dạng số theo General của Excel, 15 chữ số có nghĩa (M7 lát 30,
    /// golden-batch13/14): dạng thường nếu viết thường ≤ 20 ký tự, còn lại
    /// dạng khoa học với "E" hoa, mũ có dấu và ít nhất 2 chữ số
    /// ("1E+20", "9.5367431640625E-07", "1.18059162071741E+21").
    static func generalNumberString(_ d: Double) -> String {
        if d == 0 { return "0" }
        if !d.isFinite { return String(d) }
        let sign = d < 0 ? "-" : ""
        // "%.14e" cho 15 chữ số có nghĩa đã làm tròn: "-1.234567890123457e+17".
        let sci = String(format: "%.14e", abs(d))
        guard let ePos = sci.firstIndex(of: "e") else { return String(d) }
        let exp = Int(sci[sci.index(after: ePos)...]) ?? 0
        var digits = String(sci[..<ePos]).replacingOccurrences(of: ".", with: "")
        while digits.count > 1, digits.hasSuffix("0") { digits.removeLast() }
        let s = digits.count
        let plainLen: Int
        if exp >= 0 {
            plainLen = s <= exp + 1 ? exp + 1 : s + 1
        } else {
            plainLen = s - exp + 1
        }
        if plainLen <= 20 {
            if exp >= 0 {
                if s <= exp + 1 {
                    return sign + digits + String(repeating: "0", count: exp + 1 - s)
                }
                let idx = digits.index(digits.startIndex, offsetBy: exp + 1)
                return sign + digits[..<idx] + "." + digits[idx...]
            }
            return sign + "0." + String(repeating: "0", count: -exp - 1) + digits
        }
        let mantissa = s == 1 ? digits : String(digits.prefix(1)) + "." + String(digits.dropFirst())
        let expText = (exp >= 0 ? "+" : "-") + String(format: "%02d", abs(exp))
        return sign + mantissa + "E" + expText
    }

    // MARK: Toán tử

    private func binary(_ op: String, _ l: CellValue, _ r: CellValue) -> CellValue {
        if case .error = l { return l }
        if case .error = r { return r }
        switch op {
        case "&":
            return .string(FormulaEvaluator.text(l) + FormulaEvaluator.text(r))
        case "=", "<>", "<", ">", "<=", ">=":
            let c = FormulaEvaluator.compare(l, r)
            switch op {
            case "=": return .bool(c == 0)
            case "<>": return .bool(c != 0)
            case "<": return .bool(c < 0)
            case ">": return .bool(c > 0)
            case "<=": return .bool(c <= 0)
            default: return .bool(c >= 0)
            }
        default:
            guard let a = number(l), let b = number(r) else { return .error(FormulaErrors.value) }
            let res: Double
            switch op {
            case "+": res = a + b
            case "-": res = a - b
            case "*": res = a * b
            case "/":
                if b == 0 { return .error(FormulaErrors.div0) }
                res = a / b
            default: // ^
                if a == 0 && b == 0 { return .error(FormulaErrors.num) }
                if a == 0 && b < 0 { return .error(FormulaErrors.div0) }
                if a < 0 && b != b.rounded() {
                    // M7 lát 90: căn lẻ của số âm — (-8)^(1/3) = -2 (Excel;
                    // golden batch11: -1.9999999999999998, trong dung sai 1e-9).
                    // Chỉ khi 1/b là số nguyên lẻ (1/3, 1/5, ...); còn lại
                    // (1/2, 2/3, ...) → #NUM! như Excel và LibreOffice.
                    // POWER() giữ #NUM! (xem power() ở Slice2) — chỉ toán
                    // tử ^ mới có quy tắc căn lẻ này.
                    let inv = 1 / b
                    let r = inv.rounded()
                    if abs(inv - r) < 1e-9, abs(r) >= 1, abs(r) < 1e15, Int(r) % 2 != 0 {
                        res = -pow(-a, b)
                    } else {
                        return .error(FormulaErrors.num)
                    }
                } else {
                    res = pow(a, b)
                }
            }
            return res.isFinite ? .number(res) : .error(FormulaErrors.num)
        }
    }

    /// Thứ tự của Excel: số < chuỗi < logic; chuỗi so không phân biệt hoa/thường; ô rỗng theo kiểu của vế kia.
    static func compare(_ l: CellValue, _ r: CellValue) -> Int {
        func rank(_ v: CellValue) -> Int {
            switch v { case .number: return 0; case .string: return 1; case .bool: return 2; default: return 0 }
        }
        var a = l, b = r
        if case .empty = a { a = emptyLike(b) }
        if case .empty = b { b = emptyLike(a) }
        let ra = rank(a), rb = rank(b)
        if ra != rb { return ra < rb ? -1 : 1 }
        switch (a, b) {
        case (.number(let x), .number(let y)):
            if numbersEqualToExcelPrecision(x, y) { return 0 }
            return x < y ? -1 : 1
        case (.string(let x), .string(let y)):
            let o = x.compare(y, options: [.caseInsensitive])
            return o == .orderedAscending ? -1 : (o == .orderedDescending ? 1 : 0)
        case (.bool(let x), .bool(let y)): return x == y ? 0 : (!x ? -1 : 1)
        default: return 0
        }
    }

    /// Excel coi hai số bằng nhau khi chúng trùng nhau ở 15 chữ số có nghĩa: `0.1+0.2=0.3` là TRUE
    /// dù hai vế khác nhau ở bit cuối.
    static func numbersEqualToExcelPrecision(_ x: Double, _ y: Double) -> Bool {
        if x == y { return true }
        guard x.isFinite, y.isFinite else { return false }
        // Đường nhanh: hai số làm tròn 15 chữ số về cùng giá trị thì chênh nhau tương đối < ~1e-14.
        if abs(x - y) >= 1.1e-14 * max(abs(x), abs(y)) { return false }
        return String(format: "%.14e", x) == String(format: "%.14e", y)
    }

    private static func emptyLike(_ other: CellValue) -> CellValue {
        switch other {
        case .string: return .string("")
        case .bool: return .bool(false)
        default: return .number(0)
        }
    }

    // MARK: Hàm

    /// M7 lat 432: ham Excel khong nhan tham chieu 3D thuong
    /// (nhom tong hop ngoai danh sach 3D cua Microsoft + tra cuu
    /// cua lat 426) — doi so 3D thuong -> #VALUE!.
    private static let plain3DRejectFunctions: Set<String> = [
        "COUNTBLANK", "SUMPRODUCT", "SUMSQ", "SUMXMY2", "SUMX2MY2",
        "SUMX2PY2", "MEDIAN", "MODE", "MODE.SNGL", "MODE.MULT",
        "LARGE", "SMALL", "PERCENTILE", "PERCENTILE.INC",
        "PERCENTILE.EXC", "QUARTILE", "QUARTILE.INC", "QUARTILE.EXC",
        "PERCENTRANK", "PERCENTRANK.INC", "PERCENTRANK.EXC", "RANK",
        "RANK.EQ", "RANK.AVG", "GEOMEAN", "HARMEAN", "TRIMMEAN",
        "DEVSQ", "AVEDEV", "KURT", "SKEW", "SKEW.P", "MATCH",
        "XMATCH", "VLOOKUP", "HLOOKUP", "LOOKUP", "XLOOKUP",
    ]

    func call(_ name: String, _ args: [FormulaExpr]) -> EvalValue {
        // M7 lát 28: biến LET chứa lambda thì gọi nó (biến che cả tên hàm trùng tên,
        // như Excel); biến không phải hàm mà bị gọi → #VALUE!.
        if let v = env[name.uppercased()] {
            if case .lambda(let params, let body, let captured) = v {
                return applyLambdaValue(params: params, body: body, captured: captured, argExprs: args)
            }
            return .scalar(.error(FormulaErrors.value))
        }
        if name == "LET" { return letCall(args) }
        if name == "IF", let v = ifArray(args) { return v }
        if name == "IF", let v = ifScalarCond(args) { return v }
        if name == "IFS", let v = ifsArray(args) { return v }
        if name == "IFS", let v = ifsBranchValue(args) { return v }
        if name == "SWITCH", let v = switchArray(args) { return v }
        if name == "SWITCH", let v = switchCandidateArray(args) { return v }
        if name == "SWITCH", let v = switchBranchValue(args) { return v }
        if name == "CHOOSE", let v = chooseArray(args) { return v }
        if name == "IFERROR", let v = ifErrorArray(onlyNA: false, args) { return v }
        if name == "IFNA", let v = ifErrorArray(onlyNA: true, args) { return v }
        // M7 lat 432: Excel chi nhan tham chieu 3D thuong o ho tong
        // hop liet ke (SUM/AVERAGE/COUNT/COUNTA/MAX/MIN/PRODUCT/
        // STDEV/VAR + ho A, SUBTOTAL) — nhom tong hop con lai cua
        // lat 426 (COUNTBLANK, SUMPRODUCT/SUMSQ/SUMX*, trung tam/
        // phan tan/thu tu) va tra cuu (MATCH/XMATCH/VLOOKUP/
        // HLOOKUP/LOOKUP/XLOOKUP) tren 3D thuong -> #VALUE! nhu
        // Excel, ke ca 3D qua ten/hop nhat chua phan 3D (cong
        // isPlain3DBlocked lat 374/395). Truoc day cac ham nay tinh
        // tren luoi xep chong. Tran 3D (S1:S3!A1#) khong bi chan.
        if Self.plain3DRejectFunctions.contains(name.uppercased()) {
            for a in args {
                if isPlain3DBlocked(eval(a), a) {
                    return .scalar(.error(FormulaErrors.value))
                }
            }
        }
        if let v = liftShapingCount(name, args) { return v }
        if name == "OFFSET", let v = liftOffsetSize(args) { return v }
        if let v = callArray(name, args) { return v }
        if let v = callReference(name, args) { return v }
        if name == "LAMBDA" { return lambdaCall(args) }
        // Tên định nghĩa chứa LAMBDA thì gọi được bằng tên (đệ quy qua tên, lát 28).
        if let ex = context.definedNameExpr(name) { return definedNameCall(name, ex, args) }
        return .scalar(callScalar(name, args))
    }

    // MARK: LAMBDA (M7 lát 28, INBOX-MAC #17)

    /// LAMBDA(tham_số…, thân): tham số phải là tên, không trùng nhau (không phân biệt
    /// hoa/thường); ít nhất một đối số (thân). Trả về giá trị hàm chụp môi trường hiện tại.
    private func lambdaCall(_ args: [FormulaExpr]) -> EvalValue {
        guard !args.isEmpty else { return .scalar(.error(FormulaErrors.value)) }
        var params: [String] = []
        var seen = Set<String>()
        var seenOptional = false
        for a in args.dropLast() {
            guard case .name(let n) = a else { return .scalar(.error(FormulaErrors.value)) }
            // M7 lát 403: tham số tùy chọn viết `[y]` (Excel) — lưu
            // kèm dấu "?" cuối tên; tham số bắt buộc sau tham số tùy
            // chọn là không hợp lệ như Excel.
            var raw = n
            var optional = false
            if raw.hasPrefix("["), raw.hasSuffix("]"), raw.count > 2 {
                optional = true
                raw = String(raw.dropFirst().dropLast())
            }
            if optional { seenOptional = true }
            else if seenOptional { return .scalar(.error(FormulaErrors.value)) }
            let key = raw.uppercased()
            guard !seen.contains(key) else { return .scalar(.error(FormulaErrors.value)) }
            seen.insert(key)
            params.append(optional ? key + "?" : key)
        }
        return .lambda(params: params, body: args[args.count - 1], env: env)
    }

    /// Gọi lambda với các biểu thức đối số: đối số tính TRƯỚC ở nơi gọi (môi trường
    /// hiện tại — ví dụ biến LET của nơi gọi), rồi mới gắn vào môi trường đã chụp của
    /// lambda; lỗi scalar trong đối số lan ra; thừa đối số → #VALUE!; thiếu đối số
    /// thì tham số còn lại bị bỏ qua (M7 lát 87, cho ISOMITTED — như Excel);
    /// thân tính trong môi trường đã chụp + tham số đã gắn (phạm vi từ vựng, như Excel).
    /// Đệ quy sâu quá giới hạn engine thì #VALUE!.
    /// M7 lát 114: neo tràn của đối số (vd. `D1#`, biến LET giữ tràn) đi kèm
    /// tham số để OFFSET trong thân dùng được.
    private func applyLambdaValue(params: [String], body: FormulaExpr, captured: [String: EvalValue], argExprs: [FormulaExpr]) -> EvalValue {
        guard argExprs.count <= params.count else { return .scalar(.error(FormulaErrors.value)) }
        var values: [EvalValue] = []
        values.reserveCapacity(argExprs.count)
        for a in argExprs {
            // M7 lat 384: loi doi so duoc dua vao lambda nhu gia tri
            // (nhu applyLambdaValues) — than dung toi thi lan, IF lam
            // bieng/IFERROR xu ly duoc; truoc day tra loi ngay tai day.
            // M7 lát 395: đối số trống tường minh `f(5,)` là BỎ QUA
            // như Excel (ISOMITTED -> TRUE; trước đây ràng thành giá
            // trị rỗng nên ISOMITTED ra FALSE — giả định chưa kiểm
            // chứng của lát 87).
            values.append(a == .empty ? .omitted : eval(a))
        }
        // M7 lát 200: tham số ràng buộc IF/IFS/SWITCH/CHOOSE chọn nhánh
        // tràn giữ neo tràn một sheet như tràn trực tiếp (lát 114) và
        // như INDIRECT("D1#") (lát 199); branchSpillAnchor gộp cả ba
        // đường; tràn 3D vẫn đi nhánh threeDSpillAnchor sau.
        let anchors = argExprs.map { branchSpillAnchor(of: $0) }
        // M7 lát 150: neo tràn 3D của đối số (nil khi không phải tràn 3D) —
        // tham số nhận `S1:S3!A1#` thì giữ neo để làm đầu mút `:` trong thân.
        let anchors3D = argExprs.map { threeDSpillAnchor(of: $0) }
        // M7 lát 155: cửa sổ tràn 3D của đối số (nil khi không phải
        // OFFSET/INDEX trên tràn 3D) — tham số nhận cửa sổ đã dịch/chọn
        // thì giữ để làm đầu mút `:` / qua OFFSET trong thân.
        let windows3D = argExprs.map { threeDSpillWindows(of: $0) }
        // M7 lát 203: cửa sổ một sheet của đối số (nil khi không phải
        // OFFSET/nhánh-OFFSET trên tràn) — tham số nhận cửa sổ đã dịch
        // thì giữ để làm đối số hồi quy / đầu mút `:` trong thân.
        let windows = argExprs.map { spillWindow(of: $0) }
        // M7 lát 163: lỗi đầu mút của cửa sổ tràn 3D (nil khi đầu mút
        // không lỗi) — tham số nhận OFFSET/INDEX vượt lưới một sheet thì
        // giữ mã lỗi để làm đầu mút `:` / qua OFFSET trong thân cho cùng
        // lỗi như tên trực tiếp, thay vì rơi về vô hướng rồi #VALUE!.
        let windowErrors3D = argExprs.map { threeDSpillWindowError(of: $0) }
        // M7 lát 309: vùng thường của đối số (nil khi không phải vùng
        // thường — qua nhánh IF/LET/lời gọi cũng theo như `plainRangeRef`).
        let plains = argExprs.map { plainRangeRef(of: $0) }
        // M7 lát 322: mô tả tham chiếu của đối số (nil khi không phải
        // tham chiếu vùng 3D/giao/hợp nhất — như `referenceDescriptor`
        // ở letCall; exclusivity với sáu bản đồ trên do
        // `applyLambdaValues` kiểm khi ghi, như `plainRefs`).
        let descs = argExprs.map { referenceDescriptor(of: $0) }
        // M7 lát 401: gốc cấu trúc của đối số (tham chiếu cấu trúc
        // trực tiếp/qua tên/nhánh/LET) — tham số nhận thì giữ để họ
        // hồi quy trong thân bỏ cặp chữ/rỗng như tham chiếu vùng.
        let structured = argExprs.map { isStructuredRefExpr($0) }
        // M7 lát 408: gốc giao của đối số (giao trực tiếp/qua
        // tên/nhánh/LET) — tham số nhận thì giữ để họ hồi quy trong
        // thân bỏ cặp chữ/rỗng như tham chiếu vùng.
        let intersected = argExprs.map { isIntersectRefExpr($0) }
        return applyLambdaValues(params: params, body: body, captured: captured, values: values, anchors: anchors, anchors3D: anchors3D, windows3D: windows3D, windows: windows, windowErrors3D: windowErrors3D, plains: plains, descs: descs, structured: structured, intersected: intersected)
    }

    /// Gọi lambda với các giá trị đối số đã tính sẵn (dùng cho MAP/BYROW/BYCOL/
    /// SCAN/REDUCE/MAKEARRAY, lát 29): đối số là giá trị phần tử/mảng đã
    /// materialize; lỗi scalar trong đối số lan ra; thừa đối số → #VALUE!;
    /// thiếu đối số thì tham số còn lại bị bỏ qua (M7 lát 87, cho ISOMITTED);
    /// đệ quy sâu quá giới hạn engine thì #VALUE!.
    /// M7 lát 114: `anchors[i]` là neo tràn của đối số thứ i (nil khi gọi từ
    /// MAP/... — giá trị đã tính sẵn, không còn biểu thức); neo chỉ sống khi
    /// tham số còn trong `env`, và neo của nơi gọi mà thân không thấy (không
    /// nằm trong môi trường đã chụp + tham số) bị cắt để giữ phạm vi từ vựng.
    private func applyLambdaValues(params: [String], body: FormulaExpr, captured: [String: EvalValue], values: [EvalValue], anchors: [(sheet: String, anchor: CellReference)?]? = nil, anchors3D: [[(sheet: String, ref: CellReference)]?]? = nil, windows3D: [[(sheet: String, range: CellRange)]?]? = nil, windows: [(sheet: String, range: CellRange)?]? = nil, windowErrors3D: [String?]? = nil, plains: [(sheet: String, range: CellRange)?]? = nil, descs: [ReferenceDescriptor?]? = nil, structured: [Bool]? = nil, intersected: [Bool]? = nil) -> EvalValue {
        guard values.count <= params.count else { return .scalar(.error(FormulaErrors.value)) }
        guard lambdaDepth < Self.maxLambdaDepth else { return .scalar(.error(FormulaErrors.value)) }
        let sp = Self.stackAddress()
        if lambdaDepth > 0, lambdaStackBase > sp, Int(lambdaStackBase - sp) > stackBudget {
            return .scalar(.error(FormulaErrors.value)) // hết ngân sách ngăn xếp: dừng thay vì tràn
        }
        // M7 lat 384: khong chan loi doi so vo huong nua — Excel dua loi
        // vao lambda nhu gia tri: than dung toi thi lan loi (x+1 voi
        // x=#DIV/0! -> #DIV/0!), IF lam bieng khong cham thi khong lan,
        // IFERROR/ISERROR bat duoc. Truoc day (lat 28) moi loi doi so
        // deu tra ngay, sai ca ba truong hop sau.
        var sub = self
        if lambdaDepth == 0 { sub.lambdaStackBase = sp }
        sub.lambdaDepth += 1
        sub.env = captured
        // M7 lát 403: tham số tùy chọn mang dấu "?" cuối tên (lát
        // 403 lambdaCall) — tên trần dùng để ràng; tham số bắt buộc
        // bị bỏ qua (thiếu hoặc đối số trống tường minh) -> #VALUE!
        // như Excel (trước đây mọi tham số đều bỏ qua được).
        let plainParams = params.map { $0.hasSuffix("?") ? String($0.dropLast()) : $0 }
        let padded = values + Array(repeating: EvalValue.omitted, count: params.count - values.count)
        for (p, v) in zip(params, padded) where !p.hasSuffix("?") {
            if case .omitted = v { return .scalar(.error(FormulaErrors.value)) }
        }
        // M7 lát 87: tham số của lambda hiện tại vào phạm vi (hợp với tham số
        // các lambda bao ngoài tại điểm gọi) để ISOMITTED phân biệt được tham
        // số LAMBDA với biến LET/tên khác; tham số thiếu được gắn .omitted.
        sub.lambdaParamNames.formUnion(plainParams)
        for (p, v) in zip(plainParams, padded) { sub.env[p] = v }
        let paddedAnchors = (anchors ?? []) + Array(repeating: (sheet: String, anchor: CellReference)?.none, count: params.count - values.count)
        for (p, a) in zip(plainParams, paddedAnchors) {
            if let a = a { sub.spillAnchors[p] = a } else { sub.spillAnchors.removeValue(forKey: p) }
        }
        sub.spillAnchors = sub.spillAnchors.filter { sub.env[$0.key] != nil }
        // M7 lát 150: neo tràn 3D song song — tham số giữ tràn 3D thì ghi,
        // không thì xóa neo cũ (tránh thân dùng nhầm neo 3D của lần gọi
        // trước); neo của nơi gọi mà thân không thấy (không nằm trong môi
        // trường đã chụp + tham số) bị cắt như `spillAnchors`.
        let paddedAnchors3D = (anchors3D ?? []) + Array(repeating: [(sheet: String, ref: CellReference)]?.none, count: params.count - values.count)
        for (p, a) in zip(plainParams, paddedAnchors3D) {
            if let a = a { sub.spillAnchors3D[p] = a } else { sub.spillAnchors3D.removeValue(forKey: p) }
        }
        sub.spillAnchors3D = sub.spillAnchors3D.filter { sub.env[$0.key] != nil }
        // M7 lát 155: cửa sổ tràn 3D song song — tham số giữ cửa sổ đã
        // dịch/chọn thì ghi, không thì xóa cửa sổ cũ; cắt theo `env` như
        // `spillAnchors3D`.
        let paddedWindows3D = (windows3D ?? []) + Array(repeating: [(sheet: String, range: CellRange)]?.none, count: params.count - values.count)
        for (p, w) in zip(plainParams, paddedWindows3D) {
            if let w = w { sub.spillWindows3D[p] = w } else { sub.spillWindows3D.removeValue(forKey: p) }
        }
        sub.spillWindows3D = sub.spillWindows3D.filter { sub.env[$0.key] != nil }
        // M7 lát 203: cửa sổ một sheet song song — tham số giữ cửa sổ đã
        // dịch thì ghi, không thì xóa cửa sổ cũ; cắt theo `env` như
        // `spillWindows3D`.
        let paddedWindows = (windows ?? []) + Array(repeating: (sheet: String, range: CellRange)?.none, count: params.count - values.count)
        for (p, w) in zip(plainParams, paddedWindows) {
            if let w = w { sub.spillWindows[p] = w } else { sub.spillWindows.removeValue(forKey: p) }
        }
        sub.spillWindows = sub.spillWindows.filter { sub.env[$0.key] != nil }
        // M7 lát 163: lỗi đầu mút tràn 3D song song — tham số giữ mã lỗi
        // thì ghi, không thì xóa lỗi cũ; cắt theo `env` như
        // `spillWindows3D`.
        let paddedWindowErrors3D = (windowErrors3D ?? []) + Array(repeating: String?.none, count: params.count - values.count)
        for (p, e) in zip(plainParams, paddedWindowErrors3D) {
            if let e = e { sub.spillWindowErrors3D[p] = e } else { sub.spillWindowErrors3D.removeValue(forKey: p) }
        }
        sub.spillWindowErrors3D = sub.spillWindowErrors3D.filter { sub.env[$0.key] != nil }
        // M7 lát 309: vùng thường song song — tham số giữ vùng thì ghi,
        // không thì xóa vùng cũ; cắt theo `env` như các neo trên.
        let paddedPlains = (plains ?? []) + Array(repeating: (sheet: String, range: CellRange)?.none, count: params.count - values.count)
        for (p, r) in zip(plainParams, paddedPlains) {
            if let r = r { sub.plainRefs[p] = r } else { sub.plainRefs.removeValue(forKey: p) }
        }
        sub.plainRefs = sub.plainRefs.filter { sub.env[$0.key] != nil }
        // M7 lát 322: mô tả tham chiếu song song (bản đồ thứ bảy) —
        // chỉ ghi khi không neo/cửa sổ/vùng thường nào được ghi cho
        // tham số đó (một tham số chỉ giữ một trong bảy, như letCall);
        // cắt theo `env` như các bản đồ trên.
        let paddedDescs = (descs ?? []) + Array(repeating: ReferenceDescriptor?.none, count: params.count - values.count)
        for (p, d) in zip(plainParams, paddedDescs) {
            if let d = d, sub.spillWindows3D[p] == nil, sub.spillWindows[p] == nil,
               sub.spillAnchors[p] == nil, sub.spillAnchors3D[p] == nil,
               sub.spillWindowErrors3D[p] == nil, sub.plainRefs[p] == nil {
                sub.descriptorRefs[p] = d
            } else {
                sub.descriptorRefs.removeValue(forKey: p)
            }
        }
        sub.descriptorRefs = sub.descriptorRefs.filter { sub.env[$0.key] != nil }
        // M7 lát 401: gốc cấu trúc song song — tham số nhận tham
        // chiếu cấu trúc thì ghi, không thì xóa dấu cũ; cắt theo
        // `env` như các bản đồ trên.
        let paddedStructured = (structured ?? []) + Array(repeating: false, count: params.count - values.count)
        for (p, s) in zip(plainParams, paddedStructured) {
            if s { sub.structuredRefs.insert(p) } else { sub.structuredRefs.remove(p) }
        }
        sub.structuredRefs = sub.structuredRefs.filter { sub.env[$0] != nil }
        // M7 lát 408: gốc giao song song — tham số nhận giao thì
        // ghi, không thì xóa dấu cũ; cắt theo `env` như trên.
        let paddedIntersected = (intersected ?? []) + Array(repeating: false, count: params.count - values.count)
        for (p, s) in zip(plainParams, paddedIntersected) {
            if s { sub.intersectRefs.insert(p) } else { sub.intersectRefs.remove(p) }
        }
        sub.intersectRefs = sub.intersectRefs.filter { sub.env[$0] != nil }
        return sub.eval(body)
    }

    /// Gọi tên định nghĩa: chỉ tính biểu thức đích (không chạy thân) với môi trường
    /// rỗng rồi áp dụng nếu nó là lambda; tên không phải lambda mà bị gọi → #VALUE!.
    /// Vòng tên trong lúc tính biểu thức đích → #REF! (qua nameStack); đệ quy thật
    /// qua tên vẫn chạy vì mỗi lần gọi lại kiểm tra độ sâu lambda riêng.
    private func definedNameCall(_ name: String, _ ex: FormulaExpr, _ args: [FormulaExpr]) -> EvalValue {
        let key = name.uppercased()
        guard !nameStack.contains(key) else { return .scalar(.error(FormulaErrors.ref)) }
        var sub = self
        sub.env = [:]
        sub.spillAnchors = [:]
        sub.spillAnchors3D = [:]
        sub.spillWindows3D = [:]
        sub.spillWindows = [:]
        sub.spillWindowErrors3D = [:]
        sub.plainRefs = [:]
        sub.descriptorRefs = [:]
        sub.structuredRefs = []
        sub.intersectRefs = []
        sub.nameStack.insert(key)
        let v = sub.eval(ex)
        guard case .lambda(let params, let body, let captured) = v else {
            return .scalar(.error(FormulaErrors.value))
        }
        return applyLambdaValue(params: params, body: body, captured: captured, argExprs: args)
    }

    /// Biểu thức neo tràn của một tên có công thức là `=D1#` (M7 lát 115):
    /// tên giữ tham chiếu tràn nên OFFSET(Tên,...) dịch trên lưới tràn như
    /// OFFSET(D1#,...) trực tiếp (lát 113). Theo chuỗi tên trần (Tên2 =
    /// Tên1 = D1#), tối đa 8 bước; vòng tên → nil (eval sau đó trả #REF!
    /// như lát 17). Tên có công thức khác (vd. =SEQUENCE(3)) chỉ trả mảng
    /// nên OFFSET vẫn #VALUE! như Excel. Phạm vi đi kèm tên qua mọi bước
    /// chuỗi, khớp cách `eval` tính biểu thức đích của tên có định rõ sheet.
    func spillExpr(ofName name: String, scopeSheet: String? = nil) -> FormulaExpr? {
        var seen: Set<String> = []
        var current = name.uppercased()
        let scope = scopeSheet
        for _ in 0..<8 {
            guard seen.insert(current).inserted else { return nil }
            let ex: FormulaExpr?
            if let s = scope { ex = context.definedNameExpr(scopeSheet: s, name: current) }
            else { ex = context.definedNameExpr(current) }
            guard let e = ex else { return nil }
            switch e {
            case .spill(let inner): return inner
            case .name(let n):
                current = n.uppercased()
                continue
            case .call(let fname, let fargs) where fname.uppercased() == "INDIRECT":
                // M7 lát 116: tên có công thức là INDIRECT("D1#") — theo
                // chuỗi INDIRECT tới neo tràn; chuỗi không tràn/lỗi → nil
                // (đường thường cho INDIRECT tự trả lỗi đúng hợp đồng).
                if let inner = try? indirectSpillInner(fargs) { return inner }
                return nil
            case .call(let fname, let fargs) where fname.uppercased() == "CHOOSE":
                // M7 lát 118: tên có công thức là CHOOSE(1,D1#) — theo
                // CHOOSE tới neo tràn; không tràn/lỗi → nil (đường thường
                // cho CHOOSE tự trả lỗi đúng hợp đồng).
                if let inner = try? chooseSpillInner(fargs) { return inner }
                return nil
            default: return nil
            }
        }
        return nil
    }

    /// Neo tràn (sheet + ô) của một biểu thức gán cho biến LET/tham số
    /// LAMBDA (M7 lát 114): `.spill` → ô neo của nó (vd. `D1#` → D1, kể cả
    /// neo là tên vùng 1 ô); `.name` → neo đã ghi của biến đó (truyền qua
    /// LET lồng nhau, vd. `LET(t,s,...)` khi s giữ tràn); còn lại → nil —
    /// vd. `SEQUENCE(3)` trả mảng nhưng không có neo ô nên OFFSET trên biến
    /// đó vẫn #VALUE! như Excel (OFFSET đòi tham chiếu).
    func spillAnchor(of expr: FormulaExpr) -> (sheet: String, anchor: CellReference)? {
        switch expr {
        case .spill(let inner):
            guard case .ref(let sh, let r) = eval(inner), r.start == r.end else { return nil }
            return (sh, r.start)
        case .name(let n):
            return spillAnchors[n.uppercased()]
        default:
            return nil
        }
    }

    /// Một biểu thức có phải tham chiếu tràn không (M7 lát 197):
    /// `.spill` trực tiếp, biến LET giữ neo tràn, hoặc `INDIRECT("D1#")`
    /// — INDIRECT trỏ vùng tràn LÀ một tham chiếu vùng (Excel) nên ô
    /// chữ/rỗng trong lưới tràn bị bỏ cùng quan sát như vùng thường ở
    /// regressionData / pairedNumbers. `indirectSpillInner` tự kiểm chứng
    /// neo thật sự tràn (không tràn → nil để đường thường trả #REF!,
    /// bị chặn → nil để đường thường trả #SPILL!). Chỉ dùng ở hai nơi
    /// đọc dữ liệu hồi quy; không đổi spillAnchor(of:) để không chạm
    /// OFFSET/ROW/SHEET/... (mỗi họ có đường INDIRECT riêng, lát 112/116).
    func isSpillRefExpr(_ expr: FormulaExpr) -> Bool {
        if spillAnchor(of: expr) != nil { return true }
        if case .call(let fname, let fargs) = expr, fname.uppercased() == "INDIRECT",
           (try? indirectSpillInner(fargs)) != nil { return true }
        return false
    }

    /// Neo tràn một sheet của `INDIRECT("D1#")` gán cho biến LET (M7 lát 198)
    /// hay tham số LAMBDA (M7 lát 199):
    /// `indirectSpillInner` kiểm chứng neo thật sự tràn (không tràn → nil,
    /// bị chặn → nil — đường thường đã trả #REF!/#SPILL! khi tính giá trị);
    /// `eval(inner)` lấy sheet + ô neo theo cùng mẫu nhánh `.spill` trong
    /// `spillAnchor(of:)` (inner chỉ là `.cell`/`.name`/`.qualifiedName`).
    /// Trả nil khi không phải INDIRECT tràn một sheet (INDIRECT thường,
    /// tràn 3D — nhánh `threeDSpillAnchor` trong letCall/applyLambdaValue
    /// lo, tên, vùng...) để các nhánh khác xử lý. Dùng qua
    /// `branchSpillAnchor` (lát 200) trong letCall và applyLambdaValue —
    /// không đổi `spillAnchor(of:)` để không chạm OFFSET/ROW/SHEET/...
    /// (mỗi họ có đường INDIRECT riêng, lát 112/116/197).
    func indirectSpillAnchor(of expr: FormulaExpr) -> (sheet: String, anchor: CellReference)? {
        guard case .call(let fname, let fargs) = expr, fname.uppercased() == "INDIRECT",
              let inner = try? indirectSpillInner(fargs) else { return nil }
        guard case .ref(let sh, let r) = eval(inner), r.start == r.end else { return nil }
        return (sh, r.start)
    }

    /// LET(name1, value1, ..., calculation): gán lần lượt (giá trị sau dùng được biến trước,
    /// lỗi trong giá trị lan ra ngay), rồi tính biểu thức cuối trong môi trường đã gán.
    /// M7 lát 114: biến giữ tràn thì ghi neo tràn song song với giá trị để
    /// OFFSET trong thân dùng được; gán lại bằng giá trị không tràn thì xóa
    /// neo cũ (nếu không OFFSET sẽ dùng nhầm neo của lần gán trước).
    private func letCall(_ args: [FormulaExpr]) -> EvalValue {
        guard args.count >= 3, args.count % 2 == 1 else { return .scalar(.error(FormulaErrors.value)) }
        var sub = self
        var i = 0
        while i < args.count - 1 {
            guard case .name(let n) = args[i] else { return .scalar(.error(FormulaErrors.value)) }
            let v = sub.eval(args[i + 1])
            if case .scalar(let cv) = v, case .error = cv { return v }
            let key = n.uppercased()
            // M7 lát 150: biến chỉ giữ một trong hai neo — tràn một sheet
            // thì ghi `spillAnchors` + xóa `spillAnchors3D`, tràn 3D thì
            // ngược lại, còn lại xóa cả hai (tránh dùng nhầm neo cũ).
            // M7 lát 155: biến chỉ giữ một trong ba — cửa sổ OFFSET/INDEX
            // trên tràn 3D thì ghi `spillWindows3D` + xóa hai neo còn lại.
            // M7 lát 163: biến chỉ giữ một trong bốn — cửa sổ có đầu mút
            // lỗi (INDEX/OFFSET vượt lưới một sheet) thì ghi mã lỗi vào
            // `spillWindowErrors3D` + xóa ba còn lại.
            // M7 lát 203: biến chỉ giữ một trong năm — cửa sổ OFFSET trên
            // tràn một sheet (trực tiếp, qua nhánh IF/IFS/SWITCH/CHOOSE
            // được chọn, qua tên) thì ghi `spillWindows` + xóa bốn còn lại.
            // M7 lát 309: biến chỉ giữ một trong sáu — giá trị gán là
            // vùng thường (trực tiếp, qua nhánh IF/IFS/SWITCH/CHOOSE
            // được chọn, qua tên, qua lời gọi LAMBDA trả vùng) thì ghi
            // `plainRefs` + xóa năm neo kia (khối dưới, sau chuỗi).
            if let w = sub.threeDSpillWindows(of: args[i + 1]) {
                sub.spillWindows3D[key] = w
                sub.spillAnchors.removeValue(forKey: key)
                sub.spillAnchors3D.removeValue(forKey: key)
                sub.spillWindows.removeValue(forKey: key)
                sub.spillWindowErrors3D.removeValue(forKey: key)
            } else if let w = sub.spillWindow(of: args[i + 1]) {
                // M7 lát 203: LET(x, OFFSET(D1#,...) / IF(...OFFSET...),
                // ...) giữ cửa sổ đã dịch như LET(x, D1#, ...) giữ neo
                // tràn (lát 114) — để SLOPE(x,...) / `mywin:mywin`
                // trong thân nhận biến như vùng thường thay vì mảng
                // (chữ → #VALUE!); tên biến dài để `:` không bị đọc
                // thành cột (vd. `x:x` là cột X:X).
                sub.spillWindows[key] = w
                sub.spillAnchors.removeValue(forKey: key)
                sub.spillAnchors3D.removeValue(forKey: key)
                sub.spillWindows3D.removeValue(forKey: key)
                sub.spillWindowErrors3D.removeValue(forKey: key)
            } else if let a = sub.branchSpillAnchor(of: args[i + 1]) {
                // M7 lát 200: LET(v, IF/IFS/SWITCH/CHOOSE chọn nhánh tràn,
                // ...) giữ neo tràn một sheet như LET(v, D1#, ...) (lát
                // 114) và như LET(v, INDIRECT("D1#"), ...) (lát 198) —
                // branchSpillAnchor gộp cả tràn trực tiếp, INDIRECT và
                // nhánh được chọn; tràn 3D vẫn đi nhánh threeDSpillAnchor
                // sau.
                sub.spillAnchors[key] = a
                sub.spillAnchors3D.removeValue(forKey: key)
                sub.spillWindows3D.removeValue(forKey: key)
                sub.spillWindows.removeValue(forKey: key)
                sub.spillWindowErrors3D.removeValue(forKey: key)
            } else if let a3 = sub.threeDSpillAnchor(of: args[i + 1]) {
                sub.spillAnchors3D[key] = a3
                sub.spillAnchors.removeValue(forKey: key)
                sub.spillWindows3D.removeValue(forKey: key)
                sub.spillWindows.removeValue(forKey: key)
                sub.spillWindowErrors3D.removeValue(forKey: key)
            } else if let e = sub.threeDSpillWindowError(of: args[i + 1]) {
                sub.spillWindowErrors3D[key] = e
                sub.spillAnchors.removeValue(forKey: key)
                sub.spillAnchors3D.removeValue(forKey: key)
                sub.spillWindows3D.removeValue(forKey: key)
                sub.spillWindows.removeValue(forKey: key)
            } else {
                sub.spillAnchors.removeValue(forKey: key)
                sub.spillAnchors3D.removeValue(forKey: key)
                sub.spillWindows3D.removeValue(forKey: key)
                sub.spillWindowErrors3D.removeValue(forKey: key)
            }
            // M7 lát 309: vùng thường song song với năm neo trên — chỉ
            // ghi khi không neo nào được ghi (chuỗi trên ghi đúng một
            // trong năm, hoặc xóa cả năm); `plainRangeRef` theo vùng
            // như các neo trên (điều kiện/khóa/lỗi → nil nhờ
            // `selectedBranch`); giá trị không phải vùng → xóa vùng cũ.
            if sub.spillWindows3D[key] == nil, sub.spillWindows[key] == nil,
               sub.spillAnchors[key] == nil, sub.spillAnchors3D[key] == nil,
               sub.spillWindowErrors3D[key] == nil {
                if let pr = sub.plainRangeRef(of: args[i + 1]) {
                    sub.plainRefs[key] = pr
                } else {
                    sub.plainRefs.removeValue(forKey: key)
                }
            } else {
                sub.plainRefs.removeValue(forKey: key)
            }
            // M7 lát 322: mô tả tham chiếu song song (bản đồ thứ bảy) —
            // chỉ ghi khi không neo/cửa sổ/vùng thường nào được ghi
            // (chuỗi trên ghi đúng một trong sáu, hoặc xóa cả sáu):
            // vùng 3D thường / giao / hợp nhất qua `referenceDescriptor`
            // (không qua eval `.areas` vì eval đã xếp lưới, mất ranh
            // giới vùng); giá trị không phải tham chiếu → xóa mô tả cũ.
            // Tràn 3D/tràn một sheet đã có neo nên không ghi ở đây.
            if sub.spillWindows3D[key] == nil, sub.spillWindows[key] == nil,
               sub.spillAnchors[key] == nil, sub.spillAnchors3D[key] == nil,
               sub.spillWindowErrors3D[key] == nil, sub.plainRefs[key] == nil {
                if let d = sub.referenceDescriptor(of: args[i + 1]) {
                    sub.descriptorRefs[key] = d
                } else {
                    sub.descriptorRefs.removeValue(forKey: key)
                }
            } else {
                sub.descriptorRefs.removeValue(forKey: key)
            }
            // M7 lát 401: gốc cấu trúc song song (độc lập với bảy
            // bản đồ trên) — biến gán tham chiếu cấu trúc (trực
            // tiếp/qua tên/nhánh/biến trước) thì ghi để họ hồi quy
            // trong thân bỏ cặp chữ/rỗng như tham chiếu vùng.
            if sub.isStructuredRefExpr(args[i + 1]) {
                sub.structuredRefs.insert(key)
            } else {
                sub.structuredRefs.remove(key)
            }
            // M7 lát 408: gốc giao song song (độc lập với các bản
            // đồ trên) — biến gán giao (trực tiếp/qua tên/nhánh/
            // biến trước) thì ghi để họ hồi quy trong thân bỏ cặp
            // chữ/rỗng như tham chiếu vùng.
            if sub.isIntersectRefExpr(args[i + 1]) {
                sub.intersectRefs.insert(key)
            } else {
                sub.intersectRefs.remove(key)
            }
            sub.env[key] = v
            i += 2
        }
        return sub.eval(args[args.count - 1])
    }

    private func callScalar(_ name: String, _ args: [FormulaExpr]) -> CellValue {
        let bad = CellValue.error(FormulaErrors.value)
        switch name {
        case "SUM", "AVERAGE", "MIN", "MAX", "PRODUCT": return aggregate(name, args)
        case "COUNT": return count(args, nonEmptyOnly: false)
        case "COUNTA": return count(args, nonEmptyOnly: true)
        case "IF":
            guard (2...3).contains(args.count) else { return bad }
            let c = scalar(eval(args[0]))
            if case .error = c { return c }
            guard let b = bool(c) else { return bad }
            if b { return scalar(eval(args[1])) }
            return args.count == 3 ? scalar(eval(args[2])) : .bool(false)
        case "AND", "OR": return logical(name == "AND", args)
        case "NOT":
            guard args.count == 1 else { return bad }
            let v = scalar(eval(args[0]))
            if case .error = v { return v }
            guard let b = bool(v) else { return bad }
            return .bool(!b)
        case "ABS":
            guard args.count == 1 else { return bad }
            let v = scalar(eval(args[0]))
            if case .error = v { return v }
            guard let n = number(v) else { return bad }
            return .number(abs(n))
        case "ROUND":
            guard args.count == 2 else { return bad }
            let v = scalar(eval(args[0])), d = scalar(eval(args[1]))
            if case .error = v { return v }
            if case .error = d { return d }
            guard let n = number(v), let digits = number(d) else { return bad }
            return .number(FormulaEvaluator.round(n, digits: Int(digits.rounded(.towardZero))))
        case "CONCATENATE":
            guard !args.isEmpty else { return bad }
            var s = ""
            for a in args {
                let ev = eval(a)
                if case .ref(_, let r) = ev, r.start != r.end { return bad }
                let v = scalar(ev)
                if case .error = v { return v }
                s += FormulaEvaluator.text(v)
            }
            return .string(s)
        case "NA":
            return args.isEmpty ? .error(FormulaErrors.na) : bad
        case "SHEET": return sheetFn(args)
        case "SHEETS": return sheetsFn(args)
        case "CELL": return cellFn(args)
        case "INFO": return infoFn(args)
        case "TRUE":
            return args.isEmpty ? .bool(true) : bad
        case "FALSE":
            return args.isEmpty ? .bool(false) : bad
        default:
            return callSlice2(name, args) ?? .error(FormulaErrors.name)
        }
    }

    /// Làm tròn nửa ra xa số 0 như Excel, dựa trên biểu diễn thập phân 15 chữ số có nghĩa.
    /// M7 lát 286: chuyển Decimal → Double phải qua Double("\(out)") (phân tích
    /// chuỗi thập phân, làm tròn đúng) — NSDecimalNumber.doubleValue trên Linux
    /// lệch 1 ulp (ROUND(EXP(1),6) ra 2.7182820000000003 thay vì 2.718282).
    static func round(_ x: Double, digits: Int) -> Double {
        if let dec = Decimal(string: String(format: "%.15g", x)), abs(digits) < 300 {
            var src = dec, out = Decimal()
            NSDecimalRound(&out, &src, digits, .plain)
            return Double("\(out)") ?? NSDecimalNumber(decimal: out).doubleValue
        }
        let f = pow(10.0, Double(digits))
        return (x * f).rounded(.toNearestOrAwayFromZero) / f
    }


    /// Trải phẳng đối số: (giá trị, có phải đối số trực tiếp (không từ vùng/ô) không).
    /// Một tham chiếu ô đơn cũng coi như vùng (Excel bỏ qua chữ/logic trong ô tham chiếu).
    /// M7 lát 91: phần tử của hằng mảng / mảng trả về cũng như trong vùng — chữ/logic
    /// bị bỏ qua (SUM({1,"x",TRUE}) = 1, COUNT({1,2,3}>1) = 0), KHÔNG ép số như
    /// đối số trực tiếp (SUM("5") = 5, SUM(TRUE) = 1 vẫn giữ nguyên).
    func flatten(_ args: [FormulaExpr]) -> [(CellValue, Bool)] {
        var out: [(CellValue, Bool)] = []
        for a in args {
            // M7 lát 84: hợp nhất "(A1:B2,C3:D4)" trải thành từng vùng như tham
            // chiếu (chữ/logic trong vùng bị bỏ qua, như SUM trên vùng thường).
            // M7 lát 275: thành viên là lời gọi trả giá trị → lỗi của nó
            // (#NAME? cho vô hướng, #VALUE! cho mảng giá trị) thay vì trải
            // như giá trị thường.
            if case .union(let parts) = a {
                for p in parts {
                    if let err = unionCallPartError(p) {
                        out.append((.error(err), true))
                        continue
                    }
                    out += flatten([p])
                }
                continue
            }
            // M7 lát 106: tham chiếu 3D trải thành từng sheet như hợp nhất —
            // giữ đường thưa (nonEmptyValues) cho cột/hàng nguyên.
            if case .range3D(let first, let last, let r) = a {
                guard let sheets = threeDSheets(first: first, last: last) else {
                    // M7 lát 122: `A1:Other!B2` bị heuristic 3D ở parser xếp
                    // thành `.range3D(firstSheet: "A1")` — như fallback ở
                    // `eval`, đây là `:` giữa ô trên sheet hiện tại và vùng
                    // có định rõ sheet; trải lại qua đường `rangeOp`.
                    if let cell = CellReference(first), context.resolveSheet(last) != nil {
                        out += flatten([.rangeOp(.cell(sheet: nil, ref: cell),
                                                 .range(sheet: last, range: r))])
                        continue
                    }
                    // M7 lát 221: `Tên:S1!B3` bị heuristic 3D ở parser xếp
                    // thành `.range3D(firstSheet: "Tên")` — như fallback ở
                    // `eval`, khi `first` là tên định nghĩa thì đây là `:`
                    // giữa tên và vùng có định rõ sheet; trải lại qua
                    // đường `rangeOp`.
                    if context.resolveSheet(first) == nil,
                       context.resolveSheet(last) != nil,
                       context.definedNameTarget(first) != nil || context.definedNameExpr(first) != nil || context.table(named: first) != nil {
                        out += flatten([.rangeOp(.name(first), .range(sheet: last, range: r))])
                        continue
                    }
                    out.append((.error(FormulaErrors.ref), true))
                    continue
                }
                for s in sheets { out += flatten([.range(sheet: s, range: r)]) }
                continue
            }
            // M7 lát 122: `:` giữa hai ô/vùng viết thẳng có định rõ sheet khác
            // nhau là tham chiếu 3D — trải thưa từng sheet như trên.
            if case .rangeOp(let a2, let b2) = a, let (sheets, box) = rangeOp3DExpansion(a2, b2) {
                for s in sheets { out += flatten([.range(sheet: s, range: box)]) }
                continue
            }
            // M7 lát 313: giao nhau bằng khoảng trắng trên tham chiếu viết
            // thẳng — trải thưa từng sheet của hộp giao như `.range3D`
            // (tránh trải lưới `.areas` khi hộp giao lớn, vd. cả cột);
            // giao suy về một sheet đi đường `.ref` dưới. M7 lát 314:
            // giao với hợp nhất trải thưa từng vùng (mỗi phần là một
            // sheet hoặc 3D tách từng sheet, qua `rangeExprs()`).
            // Toán hạng không phải tham chiếu / không giao nhau rơi xuống
            // `switch eval` dưới (lỗi vô hướng lan, #NULL! khi không giao).
            if case .spaceIntersect(let x, let y) = a,
               let lDesc = referenceDescriptor(of: x),
               let rDesc = referenceDescriptor(of: y),
               let hit = lDesc.intersection(rDesc) {
                for expr in hit.rangeExprs() { out += flatten([expr]) }
                continue
            }
            // M7 lat 428: flatten la ngu canh ep mang nhu grid() (lat
            // 427) — ham tong hop SUM/COUNT/AVERAGE ep nang vo huong
            // tren vung thuong nhu Excel (SUM(YEAR(AA:AA)) nang tung
            // o cot, o trong = 1899); truoc day eval thuong giao ngam
            // thanh #VALUE!. Tham chieu tran tra .ref nhu cu nen
            // duong thưa nonEmptyCells khong doi.
            switch evalForced(a) {
            case .scalar(let v): out.append((v, true))
            case .lambda: out.append((.error(FormulaErrors.value), true))
            case .omitted: out.append((.error(FormulaErrors.value), true))
            case .array(let rows), .areas(let rows, _): for v in rows.flatMap({ $0 }) { out.append((v, false)) }
            case .ref(let sh, let r):
                // M7 lát 125: vùng thường bao neo tràn đọc cả giá trị tràn —
                // gộp giá trị đã lưu + lưới tràn theo đúng thứ tự hàng/cột
                // (TEXTJOIN...); ô đã lưu thắng khi trùng (giá trị neo =
                // góc lưới tràn). Ô đơn rỗng bị bỏ qua cũng như trong vùng.
                var merged = spillOverlay(sheet: sh, range: r)
                for (ref, v) in context.nonEmptyCells(sheet: sh, range: r) { merged[ref] = v }
                for ref in merged.keys.sorted() { out.append((merged[ref]!, false)) }
            }
        }
        return out
    }

    private func aggregate(_ fn: String, _ args: [FormulaExpr]) -> CellValue {
        guard !args.isEmpty else { return .error(FormulaErrors.value) }
        var nums: [Double] = []
        for (v, direct) in flatten(args) {
            switch v {
            case .error: return v
            case .number(let d): nums.append(d)
            case .bool, .string:
                if direct {
                    guard let n = number(v) else { return .error(FormulaErrors.value) }
                    nums.append(n)
                }
            case .empty: break
            }
        }
        switch fn {
        case "SUM": return .number(nums.reduce(0, +))
        case "PRODUCT": return .number(nums.isEmpty ? 0 : nums.reduce(1, *))
        case "AVERAGE":
            guard !nums.isEmpty else { return .error(FormulaErrors.div0) }
            return .number(nums.reduce(0, +) / Double(nums.count))
        case "MIN": return .number(nums.min() ?? 0)
        default: return .number(nums.max() ?? 0)
        }
    }

    private func count(_ args: [FormulaExpr], nonEmptyOnly: Bool) -> CellValue {
        guard !args.isEmpty else { return .error(FormulaErrors.value) }
        // M7 lat 419: doi so la tham chieu tran ma neo loi (#CALC!/
        // #SPILL!/#VALUE! khong tran) thi tham chieu khong hop le ->
        // lan loi do nhu Excel (COUNT(AB10#) = #CALC!), khac o loi
        // trong vung that (COUNT bo qua). flatten rut loi vo huong
        // thanh mot gia tri loi roi COUNT bo qua -> 0 sai.
        for a in args {
            do { _ = try spillRange(a) } catch {
                if case .scalar(.error(let e)) = eval(a) { return .error(e) }
            }
        }
        var n = 0
        for (v, direct) in flatten(args) {
            if nonEmptyOnly {
                if case .empty = v { continue }
                n += 1
            } else {
                switch v {
                case .number: n += 1
                case .bool, .string: if direct, number(v) != nil { n += 1 }
                default: break
                }
            }
        }
        return .number(Double(n))
    }

    private func logical(_ isAnd: Bool, _ args: [FormulaExpr]) -> CellValue {
        guard !args.isEmpty else { return .error(FormulaErrors.value) }
        var seen = false
        var result = isAnd
        for (v, direct) in flatten(args) {
            switch v {
            case .error: return v
            case .empty: continue
            case .string:
                if !direct { continue }
                guard let b = bool(v) else { return .error(FormulaErrors.value) }
                seen = true; result = isAnd ? (result && b) : (result || b)
            default:
                guard let b = bool(v) else { continue }
                seen = true; result = isAnd ? (result && b) : (result || b)
            }
        }
        return seen ? .bool(result) : .error(FormulaErrors.value)
    }
}
