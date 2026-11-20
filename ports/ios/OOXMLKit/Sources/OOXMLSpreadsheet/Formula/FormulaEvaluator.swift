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
}

enum FormulaErrors {
    static let div0 = "#DIV/0!", value = "#VALUE!", ref = "#REF!", name = "#NAME?", na = "#N/A", num = "#NUM!"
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
    case areas([[CellValue]])
    /// Hàm LAMBDA: tham số (đã viết hoa), thân, môi trường đã chụp lúc tạo (bao hàm LET).
    case lambda(params: [String], body: FormulaExpr, env: [String: EvalValue])
    /// Tham số LAMBDA bị bỏ qua ở lần gọi này (M7 lát 87): chỉ ISOMITTED được
    /// đọc nó (→ TRUE); dùng làm giá trị ở đâu cũng thành #VALUE! như Excel.
    case omitted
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
    /// Vị trí ô đang tính + gốc vùng mảng — chỉ đặt cho ô thuộc công thức mảng (CSE);
    /// bật giao ngầm (implicit intersection) trong scalar(). Công thức thường: nil —
    /// mảng nhiều phần tử lấy góc trên-trái (M7 lát 90), vùng nhiều ô vẫn #VALUE!.
    var position: CellReference? = nil
    var arrayOrigin: CellReference? = nil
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
    /// Neo đang được tính tràn trong chuỗi đánh giá hiện tại (M7 lát 125,
    /// sửa treo): `spillCellValue`/`spillOverlay` gọi lại tràn của neo khi
    /// công thức neo đọc ô trống kề tràn — không có tập này, cùng một neo
    /// được tính lại theo cấp số nhân qua các cửa sổ A1:ô (treo ở
    /// testBridgeLoadsWorkbookDefinedNames: B2 ↔ E2 ↔ C2 trên 2 sheet).
    var spillInProgress: Set<CellAddress> = []
    /// Giới hạn của engine (không phải Excel): đệ quy lambda sâu hơn thì #VALUE!.
    private static let maxLambdaDepth = 512
    /// Giới hạn chuỗi tràn lồng nhau (M7 lát 37): sâu hơn thì #VALUE!.
    /// Nội bộ module (không private) để `offsetSpillAnchor` (lát 113, file
    /// khác) dùng chung một giới hạn.
    static let maxSpillDepth = 128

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
        let value = scalar(v)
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
        sub.spillWindowErrors3D = spillWindowErrors3D
        sub.position = position
        sub.arrayOrigin = arrayOrigin
        sub.intersectAnchor = intersectAnchor
        sub.nameStack = nameStack
        sub.spillInProgress = spillInProgress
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
        case .empty: return .scalar(.empty)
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
            guard let parts = t.ranges(sections: sections, columns: columns,
                                       anchorRow: intersectAnchor?.row ?? position?.row) else {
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
            guard let scope = context.resolveSheet(sh) else { return .scalar(.error(FormulaErrors.ref)) }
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
            guard let s = context.resolveSheet(sh) else { return .scalar(.error(FormulaErrors.ref)) }
            return .ref(sheet: s, range: CellRange(r, r))
        case .range(let sh, let r):
            guard let s = context.resolveSheet(sh) else { return .scalar(.error(FormulaErrors.ref)) }
            return .ref(sheet: s, range: r)
        case .range3D(let first, let last, let r):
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
                return .scalar(.error(FormulaErrors.ref))
            }
            if sheets.count == 1 { return .ref(sheet: sheets[0], range: r) }
            return unionValue(sheets.map { .range(sheet: $0, range: r) })
        case .rangeOp(let a, let b):
            return rangeOpValue(a, b)
        case .unary(let op, let x):
            let inner = eval(x)
            // M7 lát 108: toán tử đơn trên tham chiếu nhiều vùng → #VALUE!
            // (như phép hai ngôi — hợp nhất/3D không phải mảng tràn).
            if case .areas = inner { return .scalar(.error(FormulaErrors.value)) }
            // `--(vùng="a")`, `-vùng`: dấu trừ đơn áp lên từng phần tử của mảng/vùng (như Excel).
            if isMulti(inner), let rows = materialize(inner) {
                return .array(rows.map { $0.map { unaryValue(op, $0) } })
            }
            return .scalar(unaryValue(op, scalar(inner)))
        case .percent(let x):
            let v = scalar(eval(x))
            if case .error = v { return .scalar(v) }
            guard let n = number(v) else { return .scalar(.error(FormulaErrors.value)) }
            return .scalar(.number(n / 100))
        case .intersect(let x):
            return .scalar(intersectValue(eval(x)))
        case .spill(let x):
            return spillValue(x)
        case .union(let parts):
            return unionValue(parts)
        case .binary(let op, let a, let b):
            let l = eval(a), r = eval(b)
            if let arr = elementwise(op, l, r) { return arr }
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
            let col = r.start.column == r.end.column ? r.start.column : pos.column
            let row = r.start.row == r.end.row ? r.start.row : pos.row
            let target = CellReference(column: col, row: row)
            if r.contains(target) { return valueAt(sheet: sh, ref: target) }
            // M7 lát 41: công thức mảng (CSE) trỏ vùng không chứa ô công thức —
            // ánh xạ theo độ lệch so với gốc vùng mảng (như nhánh .array).
            // M7 lát 70: áp quy tắc phát 1 hàng/cột; ngoài vùng sau ánh xạ → #N/A.
            if let origin = arrayOrigin {
                let nRows = r.end.row - r.start.row + 1, nCols = r.end.column - r.start.column + 1
                guard let (ri, cj) = cseGridIndex(rowCount: nRows, colCount: nCols, pos: pos, origin: origin) else {
                    return .error(FormulaErrors.na)
                }
                let t = CellReference(column: r.start.column + cj, row: r.start.row + ri)
                if r.contains(t) { return valueAt(sheet: sh, ref: t) }
                return .error(FormulaErrors.na)
            }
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
        case .areas(let rows):
            // M7 lát 108: tham chiếu nhiều vùng không phải mảng tràn — ô thường
            // không có giao ngầm (như nhánh .ref) nên → #VALUE!, KHÔNG lấy góc
            // trên-trái; trong CSE vẫn lấy theo vị trí từng ô như mảng.
            guard let pos = position, let origin = arrayOrigin else {
                return .error(FormulaErrors.value)
            }
            if rows.count == 1, rows[0].count == 1 { return rows[0][0] }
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
        case .areas:
            // M7 lát 108: toán tử @ không giao ngầm được tham chiếu nhiều vùng
            // (hợp nhất/3D) — Excel → #VALUE!.
            return .error(FormulaErrors.value)
        }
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
        sub.spillInProgress.insert(anchorAddr)
        switch sub.eval(expr) {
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
    /// Giới hạn đã biết: ROW/COLUMN/ROWS/COLUMNS từ chối hợp nhất (#VALUE! như
    /// Excel — xem rowColumn/rowsColumns); TRANSPOSE/INDEX trên hợp nhất có thể
    /// khác Excel (Excel coi hợp nhất là nhiều vùng riêng, không phải một lưới).
    private func unionValue(_ parts: [FormulaExpr]) -> EvalValue {
        var grids: [[[CellValue]]] = []
        var maxCols = 0
        var total = 0
        for p in parts {
            let v = eval(p)
            if case .scalar(let c) = v, case .error = c { return v }
            guard let g = materialize(v), !g.isEmpty else {
                return .scalar(.error(FormulaErrors.value))
            }
            // Chỉ vùng/tên vùng trả tham chiếu và mảng từ hợp nhất lồng nhau mới
            // được xếp; hằng vô hướng (vd. tên hằng) không phải tham chiếu.
            switch v {
            case .ref, .array: break
            default: return .scalar(.error(FormulaErrors.value))
            }
            total += g.reduce(0) { $0 + $1.count }
            guard total <= Self.maxElementwiseCells else {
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
        return .areas(out)
    }

    // MARK: Mảng trong công thức thường (M7 lát 16, INBOX-MAC #17)

    /// Giới hạn ô cho phép tính theo từng phần tử (chống vùng cả cột gây phình lưới).
    private static let maxElementwiseCells = 1_000_000

    /// true nếu giá trị là mảng/vùng có hơn 1 ô.
    private func isMulti(_ v: EvalValue) -> Bool {
        switch v {
        case .scalar, .lambda, .omitted: return false
        case .array(let rows), .areas(let rows): return rows.count > 1 || (rows.first?.count ?? 0) > 1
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
        case .array(let rows), .areas(let rows):
            guard rows.reduce(0, { $0 + $1.count }) <= Self.maxElementwiseCells else { return nil }
            return rows
        case .ref(let sh, let r):
            let nr = r.end.row - r.start.row + 1, nc = r.end.column - r.start.column + 1
            guard nr * nc <= Self.maxElementwiseCells else { return nil }
            // M7 lát 125: vùng thường bao neo tràn đọc cả giá trị tràn
            // (ô tràn không lưu vào lưới ô) — phủ lưới tràn lên trên giá
            // trị đã lưu, một lần cho cả vùng.
            let overlay = spillOverlay(sheet: sh, range: r)
            var rows: [[CellValue]] = []
            rows.reserveCapacity(nr)
            for row in r.start.row...r.end.row {
                var line: [CellValue] = []
                line.reserveCapacity(nc)
                for col in r.start.column...r.end.column {
                    let ref = CellReference(column: col, row: row)
                    line.append(overlay[ref] ?? context.cellValue(sheet: sh, ref: ref))
                }
                rows.append(line)
            }
            return rows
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
    /// M7 lát 108: tham chiếu nhiều vùng (.areas — hợp nhất/3D) KHÔNG được tính
    /// theo từng phần tử, kể cả trong đối số hàm (LO #VALUE! cho SUM(S1:S3!A1+1),
    /// probe-lat108 ca 1) — chỉ vùng thường/mảng tràn mới được.
    private func elementwise(_ op: String, _ l: EvalValue, _ r: EvalValue) -> EvalValue? {
        guard isMulti(l) || isMulti(r) else { return nil }
        if case .areas = l { return .scalar(.error(FormulaErrors.value)) }
        if case .areas = r { return .scalar(.error(FormulaErrors.value)) }
        guard let lg = materialize(l), let rg = materialize(r),
              let ln = lg.first?.count, let rn = rg.first?.count else {
            return .scalar(.error(FormulaErrors.value))
        }
        let rows: Int, cols: Int
        if lg.count == rg.count, ln == rn { rows = lg.count; cols = ln }
        else if lg.count == 1, ln == 1 { rows = rg.count; cols = rn }
        else if rg.count == 1, rn == 1 { rows = lg.count; cols = ln }
        else { return .scalar(.error(FormulaErrors.value)) }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                let a = (lg.count == 1 && ln == 1) ? lg[0][0] : lg[i][j]
                let b = (rg.count == 1 && rn == 1) ? rg[0][0] : rg[i][j]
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
    private func branchEvalValue(_ v: EvalValue) -> EvalValue {
        switch v {
        case .scalar: return v
        case .lambda, .omitted: return .scalar(.error(FormulaErrors.value))
        case .array: return v
        case .ref, .areas:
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
            if b { return branchEvalValue(eval(args[i + 1])) }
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
                return branchEvalValue(eval(args[i + 1]))
            }
            i += 2
        }
        if i < args.count { return branchEvalValue(eval(args[i])) }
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
        for i in stride(from: 0, to: args.count, by: 2) { condVals.append(eval(args[i])) }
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
    /// chiếu nhiều vùng/3D (`.areas` — như lát 108, để đường vô hướng cũ
    /// trả #VALUE!) → đường vô hướng như cũ.
    /// - Giá trị đầu vô hướng + thay thế là mảng: lỗi (IFNA: chỉ #N/A) →
    ///   trả nguyên mảng thay thế (như `ifScalarCond` trả nguyên nhánh, lát
    ///   117); không lỗi → nil để đường vô hướng trả giá trị đầu.
    /// - Lỗi ở ô thay thế chỉ lan khi ô đó dùng thay thế (như `chooseArray`).
    private func ifErrorArray(onlyNA: Bool, _ args: [FormulaExpr]) -> EvalValue? {
        guard args.count == 2 else { return nil }
        let valueRaw = eval(args[0])
        if case .areas = valueRaw { return nil }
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
            if case .areas = sub { return nil }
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
        // IMSUM/IMSUB/IMPRODUCT/IMDIV), hàm biến động (RAND/RANDBETWEEN),
        // SERIESSUM (hệ số là mảng theo thiết kế), PI (0 đối số), và nhóm
        // gộp thống kê (MEDIAN/LARGE/SMALL/RANK/PROB/PERCENTILE/QUARTILE/
        // STDEV/VAR/MODE/SKEW/KURT/PERCENTRANK/SLOPE/CORREL/Z.TEST/F.TEST/
        // T.TEST/CHISQ.TEST…) — các hàm này lấy vùng làm một khối, không
        // tính theo từng phần tử.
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
             "CONVERT":
            return liftScalar(name, args)
        // M7 lát 94: hàm vô hướng thống kê/phân phối — nâng lên mảng theo
        // cùng quy tắc (tất cả ở callSlice2). KHÔNG nâng: hàm gộp trên vùng
        // (MEDIAN/LARGE/SMALL/RANK/PROB/PERCENTILE/QUARTILE/STDEV/VAR/MODE/
        // AVEDEV/DEVSQ/GEOMEAN/HARMEAN/TRIMMEAN/SKEW/KURT/PERCENTRANK/SLOPE/
        // INTERCEPT/RSQ/FORECAST/CORREL/COVARIANCE/Z.TEST/F.TEST/T.TEST/
        // CHISQ.TEST/FORECAST.ETS*) — lấy vùng làm một khối, không tính
        // theo từng phần tử.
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
        // M7 lát 95: hàm vô hướng IS*/thông tin + ngày-giờ — nâng lên mảng theo
        // cùng quy tắc (tất cả ở callSlice2). KHÔNG nâng: TYPE (mảng → 64 như
        // Excel, báo loại của cả mảng chứ không tính từng phần tử); TODAY/NOW
        // (0 đối số, không có gì để nâng); NETWORKDAYS/WORKDAY/NETWORKDAYS.INTL/
        // WORKDAY.INTL (đối số holidays là vùng lấy làm một khối — nâng sẽ rút
        // vùng về giao nhau ngầm, sai); ISOMITTED (kiểm tra tên tham số LAMBDA,
        // không tính giá trị); ROW/COLUMN/ROWS/COLUMNS/AREAS/ADDRESS/FORMULATEXT/
        // COUNTBLANK (dựa trên tham chiếu, không phải giá trị); XOR (gộp nhiều
        // đối số/vùng thành một logic).
        case "ISBLANK", "ISNUMBER", "ISTEXT", "ISLOGICAL", "ISERROR", "ISERR", "ISNA",
             "ISEVEN", "ISODD", "ISNONTEXT", "ISTHAIDIGIT",
             "ISREF", "ISFORMULA",
             "N", "T", "ERROR.TYPE",
             "DATE", "YEAR", "MONTH", "DAY",
             "TIME", "HOUR", "MINUTE", "SECOND",
             "WEEKDAY", "WEEKNUM", "ISOWEEKNUM",
             "THAIYEAR", "THAIMONTHOFYEAR", "THAIDAYOFWEEK",
             "EDATE", "EOMONTH", "DATEDIF", "DAYS", "DAYS360", "YEARFRAC",
             "DATEVALUE", "TIMEVALUE":
            return liftScalar(name, args)
        // M7 lát 96: hàm vô hướng tài chính + logic NOT — nâng lên mảng theo
        // cùng quy tắc (tất cả ở callSlice2, NOT ở callScalar). KHÔNG nâng:
        // hàm gộp trên vùng (NPV/IRR/MIRR/XNPV/XIRR/FVSCHEDULE — values /
        // schedule là vùng lấy làm một khối, không tính theo từng phần tử);
        // hàm gộp logic (AND/OR); hàm lười rẽ nhánh (IF/IFS/SWITCH/IFERROR/
        // IFNA — đối số đánh giá có điều kiện, không nâng chung);
        // TRUE/FALSE (0 đối số). M7 lát 100: EUROCONVERT vào nhóm này.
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
        // M7 lát 110: XLOOKUP trả cả hàng/cột khi return_array là 2D (Excel
        // 365) — xem xlookupArray. Khóa là mảng nhiều ô vẫn qua liftLookup
        // bên dưới (nâng khóa như lát 97); return vector giữ đường vô hướng.
        case "XLOOKUP":
            if let v = xlookupArray(args) { return v }
            if let v = liftLookup(name, args) { return v }
            return xlookupScalarFallbackArray(args)
        // M7 lát 175: SUMIF/COUNTIF/AVERAGEIF — tiêu chí là mảng/vùng nhiều
        // ô thì nâng theo từng phần tử (Excel 365 tràn); xem liftCriteria.
        // SUMIFS/COUNTIFS/MAXIFS/MINIFS/AVERAGEIFS (nhiều tiêu chí) chưa
        // nâng — ứng viên lát sau.
        case "SUMIF", "COUNTIF", "AVERAGEIF":
            return liftCriteria(name, args)
        // M7 lát 97: hàm tra cứu/tham chiếu — nâng khóa tra cứu lên mảng theo
        // cùng quy tắc (VLOOKUP/HLOOKUP/MATCH/XMATCH/XLOOKUP/LOOKUP nâng đối
        // số 1; CHOOSE nâng chỉ số; INDEX nâng hàng/cột; INDIRECT nâng chuỗi
        // tham chiếu; OFFSET nâng hàng/cột dịch; HYPERLINK nâng cả địa chỉ
        // lẫn tên hiển thị). M7 lát 167: VLOOKUP/HLOOKUP nâng thêm chỉ số
        // cột/hàng (đối số 3) theo từng phần tử. KHÔNG nâng: CELL/INFO (thông
        // tin toàn cục); ROW/COLUMN/ROWS/COLUMNS/AREAS/ADDRESS/FORMULATEXT/COUNTBLANK (dựa
        // trên tham chiếu, không phải giá trị); chiều cao/rộng của OFFSET và
        // if_not_found/match_mode/search_mode của XLOOKUP/XMATCH (vô hướng,
        // giữ nguyên); range_lookup của VLOOKUP/HLOOKUP (vô hướng, giữ nguyên).
        case "VLOOKUP", "HLOOKUP", "MATCH", "XMATCH", "LOOKUP",
             "CHOOSE", "INDEX", "INDIRECT", "OFFSET", "HYPERLINK":
            return liftLookup(name, args)
        // M7 lát 98: rà soát nhóm chưa nâng còn lại — hàm vô hướng còn sót
        // sau các lát 92–97: BESSEL I/J/K/Y (toán học, sót ở lát 93),
        // CONCATENATE (văn bản, sót ở lát 92), FILTERXML (XML, sót ở
        // lát 92). Tất cả nâng lên mảng qua liftScalar như các nhóm trước.
        // KHÔNG nâng: phần còn lại của danh sách rà soát đều là hàm gộp
        // trên vùng (SUMIF/COUNTIF/AVERAGEIF/SUMPRODUCT/SUMSQ/GCD/LCM/
        // MEDIAN/LARGE/SMALL/RANK/PERCENTILE/QUARTILE/STDEV/VAR/MODE/
        // CORREL/SLOPE/FORECAST*/NPV/IRR/XIRR/…), hàm cơ sở dữ liệu (D*),
        // hàm lười rẽ nhánh (IF/IFS/SWITCH/IFERROR/IFNA), hàm gộp logic
        // (AND/OR/XOR), hàm dựa trên tham chiếu (ROW/COLUMN/ROWS/COLUMNS/
        // AREAS/ADDRESS/FORMULATEXT/COUNTBLANK/TYPE/SHEET/SHEETS), hàm
        // biến động/0 đối số (RAND/RANDBETWEEN/TODAY/NOW/PI/NA/TRUE/FALSE),
        // CONCAT/TEXTJOIN (trải phẳng vùng rồi nối, không tính từng phần
        // tử), IMSUM/IMSUB/IMPRODUCT/IMDIV (gộp nhiều đối số), SERIESSUM
        // (hệ số là mảng theo thiết kế), NETWORKDAYS/WORKDAY (holidays là
        // vùng lấy làm một khối).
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
        if case .array(let rows) = v { return .array(rows.map { $0.map(cell) }) }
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
            case .empty: return .empty
            case .error(let e): return .error(e)
            }
        }
        // Đánh giá mỗi đối số đúng một lần: mảng → lưới phần tử; còn lại →
        // giá trị đơn (vùng → giao nhau ngầm như đường scalar cũ).
        var grids: [[[CellValue]]?] = []
        var scalars: [CellValue] = []
        var shape: (rows: Int, cols: Int)? = nil
        for a in args {
            let v = eval(a)
            switch v {
            case .array(let rows), .areas(let rows):
                let r = rows.count, c = rows.first?.count ?? 0
                guard r > 0, c > 0 else { return .scalar(.error(FormulaErrors.value)) }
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
            default:
                grids.append(nil)
                scalars.append(scalar(v))
            }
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
        switch keyRaw {
        case .array(let rows), .areas(let rows):
            if rows.count != 1 || rows[0].count != 1 { return nil }
        case .ref:
            guard let g = materialize(keyRaw), g.count == 1, g[0].count == 1 else { return nil }
        default: break
        }
        let key = scalar(keyRaw)
        if case .error(let e) = key { return .scalar(.error(e)) }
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
        var lvec = lg.flatMap { $0 }
        var order = Array(0..<n)
        if searchMode < 0 { lvec.reverse(); order.reverse() }
        let hit: Int?
        switch matchMode {
        case -1: hit = approxIndex(key, in: lvec, larger: false)
        case 1: hit = approxIndex(key, in: lvec, larger: true)
        default: hit = lookupIndex(key, in: lvec, mode: 0)
        }
        guard let hit = hit else {
            if args.count >= 4 {
                let v = scalar(eval(args[3]))
                if case .error(let e) = v { return .scalar(.error(e)) }
                return .scalar(v == .empty ? .number(0) : v)
            }
            return .scalar(.error(FormulaErrors.na))
        }
        let orig = order[hit]
        func cell(_ v: CellValue) -> CellValue { v == .empty ? .number(0) : v }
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
        case "INDEX": keyIndices = [1, 2]; arity = 2...3; viaReference = true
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
            case .array(let rows), .areas(let rows):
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
            case .array(let rows), .areas(let rows):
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
                    line.append(Self.elementValue(v, context: context))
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
        case .array(let rows), .areas(let rows):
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
            case .array(let rows), .areas(let rows):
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
        case .array(let rows), .areas(let rows):
            if rows.count == 1, rows[0].count == 1 { return rows[0][0] }
            return .error(FormulaErrors.value)
        }
    }

    /// TRANSPOSE(mảng): đổi hàng ↔ cột. Ô lỗi đi qua nguyên vẹn; đối số sai số lượng
    /// hoặc vùng vượt giới hạn phần tử → #VALUE!.
    private func transpose(_ args: [FormulaExpr]) -> EvalValue {
        guard args.count == 1 else { return .scalar(.error(FormulaErrors.value)) }
        guard let grid = materialize(eval(args[0])), let cols = grid.first?.count, cols > 0 else {
            return .scalar(.error(FormulaErrors.value))
        }
        var out: [[CellValue]] = Array(repeating: [], count: cols)
        for j in 0..<cols {
            var line: [CellValue] = []
            line.reserveCapacity(grid.count)
            for i in 0..<grid.count { line.append(grid[i][j]) }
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
        guard r0 >= 1, c0 >= 1 else { return .scalar(.error(FormulaErrors.value)) }
        guard r0 <= Double(Self.maxElementwiseCells), c0 <= Double(Self.maxElementwiseCells),
              r0 * c0 <= Double(Self.maxElementwiseCells) else {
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
        guard let a = materialize(eval(args[0])), let b = materialize(eval(args[1])),
              !a.isEmpty, !b.isEmpty,
              let aCols = a.first?.count, aCols > 0,
              let bCols = b.first?.count, bCols > 0,
              a.allSatisfy({ $0.count == aCols }), b.allSatisfy({ $0.count == bCols }) else {
            return .scalar(.error(FormulaErrors.value))
        }
        let m = a.count, n = aCols, p = bCols
        guard n == b.count else { return .scalar(.error(FormulaErrors.value)) }
        guard m * p <= Self.maxElementwiseCells else { return .scalar(.error(FormulaErrors.calc)) }
        // Ô lỗi lan truyền nguyên vẹn (quét theo thứ tự hàng rồi cột).
        for grid in [a, b] {
            for line in grid {
                for c in line {
                    if case .error(let e) = c { return .scalar(.error(e)) }
                }
            }
        }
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
        let yIsRef: Bool
        if case .ref = yVal { yIsRef = true } else { yIsRef = false }
        guard let yGrid = materialize(yVal), !yGrid.isEmpty,
              let yCols = yGrid.first?.count, yCols > 0 else { return (nil, FormulaErrors.value) }
        let yIsRow = yGrid.count == 1
        guard yIsRow || yGrid.allSatisfy({ $0.count == 1 }) else { return (nil, FormulaErrors.value) }
        let yCells: [CellValue] = yIsRow ? yGrid[0] : yGrid.map { $0[0] }
        for c in yCells { if case .error(let e) = c { return (nil, e) } }
        let n = yCells.count
        var xGrid: [[CellValue]]? = nil
        var xIsRef = false
        if let xa = xArg {
            let xv = eval(xa)
            if case .ref = xv { xIsRef = true }
            guard let g = materialize(xv), !g.isEmpty else { return (nil, FormulaErrors.value) }
            xGrid = g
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
        guard let grid = materialize(eval(args[0])), !grid.isEmpty,
              let srcCols = grid.first?.count, srcCols > 0,
              grid.allSatisfy({ $0.count == srcCols }) else {
            return .scalar(.error(FormulaErrors.value))
        }
        let srcRows = grid.count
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
        guard Double(rows) * Double(cols) <= Double(Self.maxElementwiseCells) else {
            return .scalar(.error(FormulaErrors.calc))
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                line.append(i < srcRows && j < srcCols ? grid[i][j] : pad)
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
            let s = Self.sampleStdev(nums); return .number(s * s)
        case "VARP", "VAR.P":
            if let e = firstError { return e }
            if directBadValue { return .error(FormulaErrors.value) }
            guard !nums.isEmpty else { return .error(FormulaErrors.div0) }
            let s = Self.populationStdev(nums); return .number(s * s)
        default: return .error(FormulaErrors.value)
        }
    }

    /// Tổng hợp một cột giá trị của một nhóm/tổng trên một tập hàng (dùng cho
    /// GROUPBY). PERCENTOF tính như SUM ở bước này, chia cho tổng chung sau.
    private func groupAggregateColumn(_ agg: GroupAggregate, _ valGrid: [[CellValue]],
                                      _ col: Int, _ rows: [Int]) -> CellValue {
        switch agg {
        case .builtin(let fn):
            let vals = rows.map { valGrid[$0][col] }
            return Self.groupAggregate(fn == "PERCENTOF" ? "SUM" : fn, vals.map { ($0, false) })
        case .lambda(let p, let b, let c):
            let column = rows.map { [valGrid[$0][col]] }
            let r = applyLambdaValues(params: p, body: b, captured: c, values: [.array(column)])
            guard let cell = singleCellValue(r) else { return .error(FormulaErrors.value) }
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
        guard let keyGrid = materialize(eval(args[0])), !keyGrid.isEmpty,
              let keyCols = keyGrid.first?.count, keyCols > 0,
              keyGrid.allSatisfy({ $0.count == keyCols }) else { return bad }
        guard let valGrid = materialize(eval(args[1])), !valGrid.isEmpty,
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
            guard let sg = materialize(eval(args[5])), !sg.isEmpty else { return bad }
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
            guard let fg = materialize(eval(args[6])), !fg.isEmpty else { return bad }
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
                line.append(groupAggregateColumn(agg, valGrid, j, groupRows[g]))
            }
            groupOut.append(line)
        }

        // PERCENTOF: chia mỗi tổng nhóm cho tổng chung của cột đó (lỗi/tổng 0
        // → ô lỗi trong cột, không phá cả công thức).
        if case .builtin("PERCENTOF") = agg {
            for j in 0..<valCols {
                let grand = groupAggregateColumn(agg, valGrid, j, allRows)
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
                    grandRow.append(groupAggregateColumn(agg, valGrid, j, allRows))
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
                        subRow.append(groupAggregateColumn(agg, valGrid, j, blockRows))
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
        guard let rowGrid = materialize(eval(args[0])), !rowGrid.isEmpty,
              let rowCols = rowGrid.first?.count, rowCols > 0,
              rowGrid.allSatisfy({ $0.count == rowCols }) else { return bad }
        guard let colGrid = materialize(eval(args[1])), !colGrid.isEmpty,
              let colCols = colGrid.first?.count, colCols > 0,
              colGrid.allSatisfy({ $0.count == colCols }) else { return bad }
        guard let valGrid = materialize(eval(args[2])), !valGrid.isEmpty,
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
            guard let sg = materialize(eval(args[idx])), !sg.isEmpty else { return (nil, nil) }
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
            guard let fg = materialize(eval(args[9])), !fg.isEmpty else { return bad }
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
        func pivotCell(_ rSeg: Segment, _ cSeg: Segment, _ j: Int) -> CellValue {
            let cSet = Set(cSeg.rows)
            let rows = rSeg.rows.filter { cSet.contains($0) }
            let v = groupAggregateColumn(agg, valGrid, j, rows)
            guard case .builtin("PERCENTOF") = agg else { return v }
            if case .error(let e) = v { return .error(e) }
            let denomRows: [Int]
            switch relativeTo {
            case 1: denomRows = rSeg.rows
            case 2: denomRows = cSeg.rows
            default: denomRows = allRows
            }
            let d = groupAggregateColumn(.builtin("SUM"), valGrid, j, denomRows)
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
                    line.append(pivotCell(rSeg, cSeg, j))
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
    private func sortArray(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard (1...4).contains(args.count) else { return bad }
        // M7 lát 130: lỗi vô hướng của đầu vào (vd. tràn bị chặn → #SPILL!)
        // lan nguyên vẹn, không bị rút thành lưới lỗi 1×1 rồi sắp như thường
        // (cùng mẫu lát 129 cho TAKE/DROP/…).
        let v0 = eval(args[0])
        if case .scalar(let c) = v0, case .error(let e) = c { return .scalar(.error(e)) }
        guard let grid = materialize(v0), !grid.isEmpty,
              let cols = grid.first?.count, cols > 0 else { return bad }
        var sortIndex = 1.0, sortOrder = 1.0, byCol = false
        if args.count >= 2 {
            let v = scalar(eval(args[1]))
            if case .error = v { return .scalar(v) }
            guard let n = number(v), n.isFinite else { return bad }
            sortIndex = n
        }
        if args.count >= 3 {
            let v = scalar(eval(args[2]))
            if case .error = v { return .scalar(v) }
            guard let n = number(v), n.isFinite else { return bad }
            sortOrder = n
        }
        if args.count >= 4 {
            let bv = boolArg(args[3])
            guard case .bool(let b) = bv else { return .scalar(bv) }
            byCol = b
        }
        guard sortOrder == 1 || sortOrder == -1 else { return bad }
        guard sortIndex == sortIndex.rounded(.towardZero), sortIndex >= 1 else { return bad }
        var g = byCol ? Self.transposeGrid(grid) : grid
        let keyIdx = Int(sortIndex) - 1
        guard keyIdx < (g.first?.count ?? 0) else { return bad }
        let ascending = sortOrder == 1
        let sorted = g.enumerated().sorted { a, b in
            let c = Self.compareSortKey(a.element[keyIdx], b.element[keyIdx], ascending: ascending)
            return c != 0 ? c < 0 : a.offset < b.offset
        }.map { $0.element }
        g = sorted
        if byCol { g = Self.transposeGrid(g) }
        return .array(g)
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
        guard let grid = materialize(v0), !grid.isEmpty,
              let cols = grid.first?.count, cols > 0 else { return bad }
        guard let inc = materialize(eval(args[1])), !inc.isEmpty,
              let incCols = inc.first?.count, incCols > 0 else { return bad }
        let rows = grid.count
        let byColumn: Bool
        var flags: [Bool] = []
        if inc.count == rows, incCols == 1 {
            byColumn = false
            for i in 0..<rows {
                switch inc[i][0] {
                case .empty: flags.append(false)
                case .bool(let b): flags.append(b)
                case .error(let e): return .scalar(.error(e))
                default: return bad
                }
            }
        } else if inc.count == 1, incCols == cols {
            byColumn = true
            for j in 0..<cols {
                switch inc[0][j] {
                case .empty: flags.append(false)
                case .bool(let b): flags.append(b)
                case .error(let e): return .scalar(.error(e))
                default: return bad
                }
            }
        } else { return bad }
        var out: [[CellValue]] = []
        if byColumn {
            let kept = (0..<cols).filter { flags[$0] }
            for i in 0..<rows {
                out.append(kept.map { grid[i][$0] })
            }
            if kept.isEmpty { out = [] }
        } else {
            for i in 0..<rows where flags[i] { out.append(grid[i]) }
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
        guard let grid = materialize(v0), !grid.isEmpty,
              let cols = grid.first?.count, cols > 0 else { return bad }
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
        var g = byCol ? Self.transposeGrid(grid) : grid
        var counts: [String: Int] = [:]
        var keys: [String] = []
        keys.reserveCapacity(g.count)
        for row in g {
            let k = row.map { Self.uniqueKey($0) }.joined(separator: "\u{1F}")
            keys.append(k)
            counts[k, default: 0] += 1
        }
        var kept: [[CellValue]] = []
        var seen: Set<String> = []
        for (i, row) in g.enumerated() {
            if exactlyOnce {
                if counts[keys[i]] == 1 { kept.append(row) }
            } else if seen.insert(keys[i]).inserted {
                kept.append(row)
            }
        }
        g = kept
        if byCol { g = Self.transposeGrid(g) }
        return .array(g)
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
        guard let grid = materialize(v0), !grid.isEmpty,
              let cols = grid.first?.count, cols > 0 else { return bad }
        let rows = grid.count
        var keys: [(col: [CellValue], ascending: Bool)] = []
        var i = 1
        while i < args.count {
            let keyEval = eval(args[i])
            if case .scalar(.error(let e)) = keyEval { return .scalar(.error(e)) }
            guard let keyGrid = materialize(keyEval), keyGrid.count == rows,
                  let keyCols = keyGrid.first?.count, keyCols == 1 else { return bad }
            var ascending = true
            if i + 1 < args.count {
                let v = scalar(eval(args[i + 1]))
                if case .error = v { return .scalar(v) }
                guard let n = number(v), n.isFinite, n == 1 || n == -1 else { return bad }
                ascending = n == 1
            }
            keys.append((keyGrid.map { $0[0] }, ascending))
            i += 2
        }
        let sorted = grid.enumerated().sorted { a, b in
            for (key, ascending) in keys {
                let c = Self.compareSortKey(key[a.offset], key[b.offset], ascending: ascending)
                if c != 0 { return c < 0 }
            }
            return a.offset < b.offset
        }.map { $0.element }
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
        guard let grid = materialize(v0), !grid.isEmpty,
              let cols = grid.first?.count, cols > 0 else { return bad }
        let rows = grid.count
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
        let rowRange: Range<Int> = (r ?? rows) >= 0 ? 0..<rn : (rows - rn)..<rows
        let colRange: Range<Int> = (c ?? cols) >= 0 ? 0..<cn : (cols - cn)..<cols
        var out: [[CellValue]] = []
        out.reserveCapacity(rowRange.count)
        for i in rowRange { out.append(Array(grid[i][colRange])) }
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
        guard let grid = materialize(v0), !grid.isEmpty,
              let cols = grid.first?.count, cols > 0 else { return bad }
        let rows = grid.count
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
        if args.count == 1 { return .array(grid) }
        let rowRange: Range<Int> = r >= 0 ? r..<rows : 0..<(rows + r)
        let colRange: Range<Int> = c >= 0 ? c..<cols : 0..<(cols + c)
        guard !rowRange.isEmpty, !colRange.isEmpty else { return empty }
        var out: [[CellValue]] = []
        out.reserveCapacity(rowRange.count)
        for i in rowRange { out.append(Array(grid[i][colRange])) }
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
        guard let grid = materialize(v0), !grid.isEmpty,
              let cols = grid.first?.count, cols > 0 else { return bad }
        let rows = grid.count
        var out: [[CellValue]] = []
        out.reserveCapacity(args.count - 1)
        for k in 1..<args.count {
            let v = scalar(eval(args[k]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = intFromScalar(v), n != 0, abs(n) <= rows else { return bad }
            out.append(grid[n > 0 ? n - 1 : rows + n])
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
        guard let grid = materialize(v0), !grid.isEmpty,
              let cols = grid.first?.count, cols > 0 else { return bad }
        let rows = grid.count
        var picked: [Int] = []
        picked.reserveCapacity(args.count - 1)
        for k in 1..<args.count {
            let v = scalar(eval(args[k]))
            if case .error(let e) = v { return .scalar(.error(e)) }
            guard let n = intFromScalar(v), n != 0, abs(n) <= cols else { return bad }
            picked.append(n > 0 ? n - 1 : cols + n)
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows { out.append(picked.map { grid[i][$0] }) }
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
        guard let grid = materialize(v0), !grid.isEmpty,
              let cols = grid.first?.count, cols > 0 else { return bad }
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
        flat.reserveCapacity(grid.count * cols)
        func keep(_ c: CellValue) -> Bool {
            if dropBlank, case .empty = c { return false }
            if dropError, case .error = c { return false }
            return true
        }
        if byCol {
            for j in 0..<cols {
                for i in 0..<grid.count where keep(grid[i][j]) { flat.append(grid[i][j]) }
            }
        } else {
            for i in 0..<grid.count {
                for j in 0..<cols where keep(grid[i][j]) { flat.append(grid[i][j]) }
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
        var grids: [[[CellValue]]] = []
        grids.reserveCapacity(args.count)
        for a in args {
            let v = eval(a)
            if case .scalar(let c) = v, case .error(let e) = c { return .scalar(.error(e)) }
            guard let g = materialize(v), !g.isEmpty, (g.first?.count ?? 0) > 0 else { return bad }
            grids.append(g)
        }
        let na = CellValue.error(FormulaErrors.na)
        if horizontal {
            let rows = grids.map { $0.count }.max() ?? 0
            let totalCols = grids.reduce(0) { $0 + ($1.first?.count ?? 0) }
            guard rows * totalCols <= Self.maxElementwiseCells else {
                return .scalar(.error(FormulaErrors.calc))
            }
            var out: [[CellValue]] = []
            out.reserveCapacity(rows)
            for i in 0..<rows {
                var line: [CellValue] = []
                line.reserveCapacity(totalCols)
                for g in grids {
                    let cols = g.first?.count ?? 0
                    if i < g.count { line.append(contentsOf: g[i]) }
                    else { line.append(contentsOf: [CellValue](repeating: na, count: cols)) }
                }
                out.append(line)
            }
            return .array(out)
        }
        let cols = grids.map { $0.first?.count ?? 0 }.max() ?? 0
        let totalRows = grids.reduce(0) { $0 + $1.count }
        guard totalRows * cols <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.calc))
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(totalRows)
        for g in grids {
            let w = g.first?.count ?? 0
            for line in g {
                out.append(w == cols ? line : line + [CellValue](repeating: na, count: cols - w))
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
        guard let grid = materialize(v0), !grid.isEmpty,
              let cols = grid.first?.count, cols > 0 else { return bad }
        let rows = grid.count
        guard rows == 1 || cols == 1 else { return bad }
        let flat = grid.flatMap { $0 }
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
        guard groups * w <= Self.maxElementwiseCells else {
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
        let tv = scalar(eval(args[0]))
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
    private func regexTest(_ args: [FormulaExpr]) -> EvalValue {
        let bad = EvalValue.scalar(.error(FormulaErrors.value))
        guard (2...3).contains(args.count) else { return bad }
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

    /// ARRAYTOTEXT(mảng, [định_dạng]): mảng thành "{1,2;3,4}" (dấu phẩy ngăn
    /// cột, chấm phẩy ngăn hàng); mảng 1 ô trả đúng văn bản của ô đó, không
    /// ngoặc nhọn. Lỗi scalar lan truyền; lambda trần → #VALUE!; vượt giới
    /// hạn phần tử → #VALUE!.
    private func arrayToText(_ args: [FormulaExpr]) -> EvalValue {
        guard (1...2).contains(args.count) else { return .scalar(.error(FormulaErrors.value)) }
        let raw = eval(args[0])
        if case .scalar(let c) = raw, case .error(let e) = c { return .scalar(.error(e)) }
        if case .lambda = raw { return .scalar(.error(FormulaErrors.value)) }
        guard let grid = materialize(raw), !grid.isEmpty,
              let cols = grid.first?.count, cols > 0 else {
            return .scalar(.error(FormulaErrors.value))
        }
        let (format, ferr) = arrayTextFormat(args)
        if let e = ferr { return .scalar(e) }
        let strict = format == 1
        if grid.count == 1, cols == 1 {
            return .scalar(.string(Self.textOfCell(grid[0][0], strict: strict)))
        }
        let rows = grid.map { line in
            line.map { Self.textOfCell($0, strict: strict) }.joined(separator: ",")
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
        guard let grid = materialize(eval(args[0])) else { return (nil, FormulaErrors.calc) }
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
        case .array, .areas, .lambda, .omitted:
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
    private func cellFn(_ args: [FormulaExpr]) -> CellValue {
        guard (1...2).contains(args.count) else { return .error(FormulaErrors.value) }
        let t = scalar(eval(args[0]))
        if case .error(let e) = t { return .error(e) }
        guard case .string(let kind) = t else { return .error(FormulaErrors.value) }
        let sheet: String
        let ref: CellReference
        if args.count == 2 {
            guard case .ref(let sh, let r) = eval(args[1]) else { return .error(FormulaErrors.value) }
            sheet = context.resolveSheet(sh) ?? sh
            ref = r.start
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
        case .array(let rows), .areas(let rows):
            guard rows.count == 1, rows[0].count == 1 else { return nil }
            return rows[0][0]
        case .ref(let sh, let r):
            guard r.start == r.end else { return nil }
            // M7 lát 125: ô kề của vùng tràn đọc giá trị tràn.
            return valueAt(sheet: sh, ref: r.start)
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
        var grids: [[[CellValue]]] = []
        grids.reserveCapacity(args.count - 1)
        for a in args.dropLast() {
            guard let g = materialize(eval(a)), !g.isEmpty, (g.first?.count ?? 0) > 0 else { return bad }
            grids.append(g)
        }
        let rows = grids[0].count, cols = grids[0][0].count
        guard grids.allSatisfy({ $0.count == rows && ($0.first?.count ?? 0) == cols }) else { return bad }
        guard rows * cols <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.calc))
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(rows)
        for i in 0..<rows {
            var line: [CellValue] = []
            line.reserveCapacity(cols)
            for j in 0..<cols {
                let vals = grids.map { EvalValue.scalar($0[i][j]) }
                // Phần tử mảng là lỗi scalar → lan ra nguyên vẹn (không gọi
                // thân lambda); lỗi do thân trả về thì ở lại đúng ô đó.
                for v in vals {
                    if case .scalar(let cv) = v, case .error = cv { return .scalar(cv) }
                }
                let r = applyLambdaValues(params: lam.params, body: lam.body, captured: lam.captured, values: vals)
                guard let c = singleCellValue(r) else { return bad }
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
        guard let grid = materialize(eval(args[0])), !grid.isEmpty,
              let cols = grid.first?.count, cols > 0 else { return bad }
        guard grid.count <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.calc))
        }
        var out: [[CellValue]] = []
        out.reserveCapacity(grid.count)
        for row in grid {
            let r = applyLambdaValues(params: lam.params, body: lam.body, captured: lam.captured,
                                      values: [.array([row])])
            guard let c = singleCellValue(r) else { return bad }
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
        guard let grid = materialize(eval(args[0])), !grid.isEmpty,
              let cols = grid.first?.count, cols > 0 else { return bad }
        guard cols <= Self.maxElementwiseCells else {
            return .scalar(.error(FormulaErrors.calc))
        }
        var out: [CellValue] = []
        out.reserveCapacity(cols)
        for j in 0..<cols {
            let col = grid.map { [$0[j]] }
            let r = applyLambdaValues(params: lam.params, body: lam.body, captured: lam.captured,
                                      values: [.array(col)])
            guard let c = singleCellValue(r) else { return bad }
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
        guard let grid = materialize(eval(args[1])), !grid.isEmpty,
              let cols = grid.first?.count, cols > 0 else { return bad }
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
                guard let c = singleCellValue(r) else { return bad }
                if case .error = c { return .scalar(c) }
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
        let initV = eval(args[0])
        if case .scalar(let c) = initV, case .error = c { return .scalar(c) }
        let (lam, lamErr) = lambdaFromArg(args[2])
        if let e = lamErr { return .scalar(e) }
        guard let lam, lam.params.count == 2 else { return bad }
        guard let grid = materialize(eval(args[1])), !grid.isEmpty,
              let cols = grid.first?.count, cols > 0 else { return bad }
        var acc = initV
        for row in grid {
            for cell in row {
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
                guard let c = singleCellValue(r) else { return bad }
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
            guard !t.isEmpty, let d = Double(t), d.isFinite else { return nil }
            return d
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
        for a in args.dropLast() {
            guard case .name(let n) = a else { return .scalar(.error(FormulaErrors.value)) }
            let key = n.uppercased()
            guard !seen.contains(key) else { return .scalar(.error(FormulaErrors.value)) }
            seen.insert(key)
            params.append(key)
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
            let v = eval(a)
            if case .scalar(let cv) = v, case .error = cv { return v }
            values.append(v)
        }
        let anchors = argExprs.map { spillAnchor(of: $0) }
        // M7 lát 150: neo tràn 3D của đối số (nil khi không phải tràn 3D) —
        // tham số nhận `S1:S3!A1#` thì giữ neo để làm đầu mút `:` trong thân.
        let anchors3D = argExprs.map { threeDSpillAnchor(of: $0) }
        // M7 lát 155: cửa sổ tràn 3D của đối số (nil khi không phải
        // OFFSET/INDEX trên tràn 3D) — tham số nhận cửa sổ đã dịch/chọn
        // thì giữ để làm đầu mút `:` / qua OFFSET trong thân.
        let windows3D = argExprs.map { threeDSpillWindows(of: $0) }
        // M7 lát 163: lỗi đầu mút của cửa sổ tràn 3D (nil khi đầu mút
        // không lỗi) — tham số nhận OFFSET/INDEX vượt lưới một sheet thì
        // giữ mã lỗi để làm đầu mút `:` / qua OFFSET trong thân cho cùng
        // lỗi như tên trực tiếp, thay vì rơi về vô hướng rồi #VALUE!.
        let windowErrors3D = argExprs.map { threeDSpillWindowError(of: $0) }
        return applyLambdaValues(params: params, body: body, captured: captured, values: values, anchors: anchors, anchors3D: anchors3D, windows3D: windows3D, windowErrors3D: windowErrors3D)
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
    private func applyLambdaValues(params: [String], body: FormulaExpr, captured: [String: EvalValue], values: [EvalValue], anchors: [(sheet: String, anchor: CellReference)?]? = nil, anchors3D: [[(sheet: String, ref: CellReference)]?]? = nil, windows3D: [[(sheet: String, range: CellRange)]?]? = nil, windowErrors3D: [String?]? = nil) -> EvalValue {
        guard values.count <= params.count else { return .scalar(.error(FormulaErrors.value)) }
        guard lambdaDepth < Self.maxLambdaDepth else { return .scalar(.error(FormulaErrors.value)) }
        for v in values {
            if case .scalar(let cv) = v, case .error = cv { return v }
        }
        var sub = self
        sub.lambdaDepth += 1
        sub.env = captured
        // M7 lát 87: tham số của lambda hiện tại vào phạm vi (hợp với tham số
        // các lambda bao ngoài tại điểm gọi) để ISOMITTED phân biệt được tham
        // số LAMBDA với biến LET/tên khác; tham số thiếu được gắn .omitted.
        sub.lambdaParamNames.formUnion(params)
        let padded = values + Array(repeating: EvalValue.omitted, count: params.count - values.count)
        for (p, v) in zip(params, padded) { sub.env[p] = v }
        let paddedAnchors = (anchors ?? []) + Array(repeating: (sheet: String, anchor: CellReference)?.none, count: params.count - values.count)
        for (p, a) in zip(params, paddedAnchors) {
            if let a = a { sub.spillAnchors[p] = a } else { sub.spillAnchors.removeValue(forKey: p) }
        }
        sub.spillAnchors = sub.spillAnchors.filter { sub.env[$0.key] != nil }
        // M7 lát 150: neo tràn 3D song song — tham số giữ tràn 3D thì ghi,
        // không thì xóa neo cũ (tránh thân dùng nhầm neo 3D của lần gọi
        // trước); neo của nơi gọi mà thân không thấy (không nằm trong môi
        // trường đã chụp + tham số) bị cắt như `spillAnchors`.
        let paddedAnchors3D = (anchors3D ?? []) + Array(repeating: [(sheet: String, ref: CellReference)]?.none, count: params.count - values.count)
        for (p, a) in zip(params, paddedAnchors3D) {
            if let a = a { sub.spillAnchors3D[p] = a } else { sub.spillAnchors3D.removeValue(forKey: p) }
        }
        sub.spillAnchors3D = sub.spillAnchors3D.filter { sub.env[$0.key] != nil }
        // M7 lát 155: cửa sổ tràn 3D song song — tham số giữ cửa sổ đã
        // dịch/chọn thì ghi, không thì xóa cửa sổ cũ; cắt theo `env` như
        // `spillAnchors3D`.
        let paddedWindows3D = (windows3D ?? []) + Array(repeating: [(sheet: String, range: CellRange)]?.none, count: params.count - values.count)
        for (p, w) in zip(params, paddedWindows3D) {
            if let w = w { sub.spillWindows3D[p] = w } else { sub.spillWindows3D.removeValue(forKey: p) }
        }
        sub.spillWindows3D = sub.spillWindows3D.filter { sub.env[$0.key] != nil }
        // M7 lát 163: lỗi đầu mút tràn 3D song song — tham số giữ mã lỗi
        // thì ghi, không thì xóa lỗi cũ; cắt theo `env` như
        // `spillWindows3D`.
        let paddedWindowErrors3D = (windowErrors3D ?? []) + Array(repeating: String?.none, count: params.count - values.count)
        for (p, e) in zip(params, paddedWindowErrors3D) {
            if let e = e { sub.spillWindowErrors3D[p] = e } else { sub.spillWindowErrors3D.removeValue(forKey: p) }
        }
        sub.spillWindowErrors3D = sub.spillWindowErrors3D.filter { sub.env[$0.key] != nil }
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
        sub.spillWindowErrors3D = [:]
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
            if let w = sub.threeDSpillWindows(of: args[i + 1]) {
                sub.spillWindows3D[key] = w
                sub.spillAnchors.removeValue(forKey: key)
                sub.spillAnchors3D.removeValue(forKey: key)
                sub.spillWindowErrors3D.removeValue(forKey: key)
            } else if let a = sub.spillAnchor(of: args[i + 1]) {
                sub.spillAnchors[key] = a
                sub.spillAnchors3D.removeValue(forKey: key)
                sub.spillWindows3D.removeValue(forKey: key)
                sub.spillWindowErrors3D.removeValue(forKey: key)
            } else if let a3 = sub.threeDSpillAnchor(of: args[i + 1]) {
                sub.spillAnchors3D[key] = a3
                sub.spillAnchors.removeValue(forKey: key)
                sub.spillWindows3D.removeValue(forKey: key)
                sub.spillWindowErrors3D.removeValue(forKey: key)
            } else if let e = sub.threeDSpillWindowError(of: args[i + 1]) {
                sub.spillWindowErrors3D[key] = e
                sub.spillAnchors.removeValue(forKey: key)
                sub.spillAnchors3D.removeValue(forKey: key)
                sub.spillWindows3D.removeValue(forKey: key)
            } else {
                sub.spillAnchors.removeValue(forKey: key)
                sub.spillAnchors3D.removeValue(forKey: key)
                sub.spillWindows3D.removeValue(forKey: key)
                sub.spillWindowErrors3D.removeValue(forKey: key)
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
    static func round(_ x: Double, digits: Int) -> Double {
        if let dec = Decimal(string: String(format: "%.15g", x)), abs(digits) < 300 {
            var src = dec, out = Decimal()
            NSDecimalRound(&out, &src, digits, .plain)
            return NSDecimalNumber(decimal: out).doubleValue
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
            if case .union(let parts) = a {
                for p in parts { out += flatten([p]) }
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
            switch eval(a) {
            case .scalar(let v): out.append((v, true))
            case .lambda: out.append((.error(FormulaErrors.value), true))
            case .omitted: out.append((.error(FormulaErrors.value), true))
            case .array(let rows), .areas(let rows): for v in rows.flatMap({ $0 }) { out.append((v, false)) }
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
