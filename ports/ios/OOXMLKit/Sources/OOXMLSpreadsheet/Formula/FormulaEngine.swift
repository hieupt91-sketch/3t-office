import Foundation

/// Địa chỉ ô đầy đủ (sheet + ô). `sheet` là tên chuẩn của sheet.
public struct CellAddress: Hashable, CustomStringConvertible, Sendable {
    public let sheet: String
    public let ref: CellReference
    public init(sheet: String, ref: CellReference) { self.sheet = sheet; self.ref = ref }
    public var description: String { "\(sheet)!\(ref.a1)" }
}

/// Nội dung đầu vào của một ô: hằng số hoặc công thức.
public struct FormulaCellInput: Equatable, Sendable {
    public var value: CellValue
    public var formula: String?
    public init(value: CellValue = .empty, formula: String? = nil) { self.value = value; self.formula = formula }
}

/// Bảng Excel (ListObject) — M7 lát 103. `ref` là toàn vùng bảng (gồm hàng
/// tiêu đề + vùng dữ liệu + hàng tổng, nếu có); `columns` là tên các cột theo
/// thứ tự trái → phải; `headerRowCount`/`totalsRowCount` là 0 hoặc 1.
public struct SpreadsheetTable: Equatable, Sendable {
    public let name: String
    public let sheet: String
    public let ref: CellRange
    public let columns: [String]
    public let headerRowCount: Int
    public let totalsRowCount: Int

    public init(name: String, sheet: String, ref: CellRange, columns: [String],
                headerRowCount: Int = 1, totalsRowCount: Int = 0) {
        self.name = name
        self.sheet = sheet
        self.ref = ref
        self.columns = columns
        self.headerRowCount = headerRowCount
        self.totalsRowCount = totalsRowCount
    }

    /// Hàng đầu / cuối của vùng dữ liệu (không tính tiêu đề/tổng).
    public var firstDataRow: Int { ref.start.row + headerRowCount }
    public var lastDataRow: Int { ref.end.row - totalsRowCount }

    /// Các vùng mà tham chiếu có cấu trúc trỏ tới (mỗi mục × mỗi cột).
    /// `anchorRow` = hàng của ô công thức (cho `#This Row`); nil = không tính
    /// được hàng này. Trả nil khi tên cột lạ; trả [] khi vùng rỗng (vùng dữ
    /// liệu 0 hàng, hoặc `#This Row` ngoài vùng dữ liệu — evaluator dịch []
    /// của `#This Row` thành #VALUE!, còn [] của mục khác thành ô trống).
    public func ranges(sections: [StructuredRefSection], columns columnNames: [String],
                       anchorRow: Int?) -> [CellRange]? {
        var colSpans: [(Int, Int)] = []
        if columnNames.isEmpty {
            colSpans = [(ref.start.column, ref.end.column)]
        } else {
            for name in columnNames {
                // M7 lát 396: khoảng cột "Gia:SL" (parser lát 396) —
                // dải cột liên tục từ cột đầu tới cột cuối (thứ tự
                // ngược vẫn mở thành cùng dải, như vùng thường).
                if name.contains(":") {
                    let ends = name.split(separator: ":", omittingEmptySubsequences: false)
                    guard ends.count == 2,
                          let i1 = columns.firstIndex(where: { $0.caseInsensitiveCompare(String(ends[0])) == .orderedSame }),
                          let i2 = columns.firstIndex(where: { $0.caseInsensitiveCompare(String(ends[1])) == .orderedSame }) else {
                        return nil
                    }
                    colSpans.append((ref.start.column + min(i1, i2), ref.start.column + max(i1, i2)))
                    continue
                }
                guard let idx = columns.firstIndex(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else {
                    return nil
                }
                colSpans.append((ref.start.column + idx, ref.start.column + idx))
            }
        }
        // M7 lát 396: mục vắng mặt (#Headers khi bảng không có hàng
        // tiêu đề, #Totals khi không có hàng tổng) → nil (#REF! như
        // Excel/LO probe-lat396), kể cả khi đi cùng mục khác; trước
        // đây bỏ qua mục vắng nên SUM trả 0.
        if sections.contains(.headers), headerRowCount == 0 { return nil }
        if sections.contains(.totals), totalsRowCount == 0 { return nil }
        var out: [CellRange] = []
        func add(rowStart: Int, rowEnd: Int, colStart: Int, colEnd: Int) {
            guard rowStart <= rowEnd, colStart <= colEnd else { return }
            out.append(CellRange(CellReference(column: colStart, row: rowStart),
                                 CellReference(column: colEnd, row: rowEnd)))
        }
        for (cs, ce) in colSpans {
            for section in sections {
                switch section {
                case .all:
                    add(rowStart: ref.start.row, rowEnd: ref.end.row, colStart: cs, colEnd: ce)
                case .data:
                    add(rowStart: firstDataRow, rowEnd: lastDataRow, colStart: cs, colEnd: ce)
                case .headers:
                    add(rowStart: ref.start.row, rowEnd: ref.start.row + headerRowCount - 1,
                        colStart: cs, colEnd: ce)
                case .totals:
                    add(rowStart: ref.end.row - totalsRowCount + 1, rowEnd: ref.end.row,
                        colStart: cs, colEnd: ce)
                case .thisRow:
                    // Chỉ hợp lệ trong vùng dữ liệu; ngoài vùng → [] (evaluator
                    // dịch thành #VALUE! như Excel — probe-lat103 ca 23).
                    guard let a = anchorRow, (firstDataRow...lastDataRow).contains(a) else { return [] }
                    add(rowStart: a, rowEnd: a, colStart: cs, colEnd: ce)
                }
            }
        }
        return out
    }
}

/// Engine tính công thức trong bộ nhớ: dựng đồ thị phụ thuộc, tính lại theo thứ tự topo,
/// phát hiện vòng lặp. Không đọc/ghi tệp; không mạng.
///
/// Quy ước lỗi: công thức sai cú pháp → `#NAME?`; ô nằm trong hoặc phụ thuộc vòng lặp → `#REF!`
/// (và liệt kê trong `circularCells` nếu chính nó thuộc vòng).
public final class FormulaEngine {
    private var sheetNames: [String] = []
    private var canonical: [String: String] = [:]         // lowercase → tên chuẩn
    private var inputs: [String: [CellReference: FormulaCellInput]] = [:] {
        didSet { columnIndexCache = [:]; usedExtentCache = [:]; spillCandidateCache = [:] }
    }
    /// Ô công thức có thể tràn của từng sheet, đã sắp xếp (xem `FormulaExpr.isAlwaysSingleValue`); hủy khi đầu vào đổi.
    private var spillCandidateCache: [String: [CellReference]] = [:]

    private func spillCandidates(for sheet: String) -> [CellReference] {
        if let cached = spillCandidateCache[sheet] { return cached }
        var out: [CellReference] = []
        for (ref, cell) in inputs[sheet] ?? [:] {
            guard let formula = cell.formula else { continue }
            let addr = CellAddress(sheet: sheet, ref: ref)
            // Công thức mảng CSE giữ nguyên là ứng viên; công thức sai cú pháp chỉ trả #NAME?.
            if arrayMembership[addr] == nil {
                guard let expr = activeNodes?[addr]?.expr ?? (try? FormulaParser.parse(formula)),
                      !expr.isAlwaysSingleValue else { continue }
            }
            out.append(ref)
        }
        out.sort()
        spillCandidateCache[sheet] = out
        return out
    }
    /// Hàng/cột lớn nhất có ô của từng sheet — hủy cùng lúc với `columnIndexCache`. Sheet có 2,7 triệu ô
    /// trống mang định dạng trên 16 000 cột (lan01) từng bị duyệt lại ở MỖI SUMIF (issue #11).
    private var usedExtentCache: [String: (maxRow: Int, maxColumn: Int)] = [:]

    fileprivate func usedExtent(for sheet: String) -> (maxRow: Int, maxColumn: Int) {
        if let cached = usedExtentCache[sheet] { return cached }
        var maxRow = 0, maxColumn = 0
        for (column, rows) in columnIndex(for: sheet) {
            guard let last = rows.last else { continue }
            maxColumn = max(maxColumn, column); maxRow = max(maxRow, last)
        }
        usedExtentCache[sheet] = (maxRow, maxColumn)
        return (maxRow, maxColumn)
    }
    /// Chỉ mục (sheet → cột → hàng đã sắp xếp) của MỌI ô đầu vào, dựng lười và hủy khi đầu vào đổi. Đọc một vùng
    /// bằng tìm nhị phân thay vì quét mọi ô của sheet (trước đây mỗi lần đọc vùng tốn O(số ô) ⇒ O(F²) khi tính lại).
    private var columnIndexCache: [String: [Int: [Int]]] = [:]

    fileprivate func columnIndex(for sheet: String) -> [Int: [Int]] {
        if let cached = columnIndexCache[sheet] { return cached }
        var cols: [Int: [Int]] = [:]
        for ref in (inputs[sheet] ?? [:]).keys { cols[ref.column, default: []].append(ref.row) }
        for c in cols.keys { cols[c]!.sort() }
        columnIndexCache[sheet] = cols
        return cols
    }
    /// Hàng đang ẩn tay theo sheet (tên chuẩn) — M7 lát 72 (SUBTOTAL 101–111 /
    /// AGGREGATE bỏ hàng ẩn). Hàng ẩn do lọc chưa được theo dõi (xem Context).
    private var hiddenRows: [String: Set<Int>] = [:]
    private var computed: [CellAddress: CellValue] = [:]  // giá trị của ô công thức
    /// Chỉ mục tràn (M7 lát 127): ô tràn → giá trị tràn, xây ở cuối mỗi
    /// `recalculate()` từ lưới tràn của neo; `value()` đọc trực tiếp ô tràn
    /// qua đây. Chỉ giữ ô TRỐNG trong lưới ô — ô có nội dung/công thức giữ
    /// giá trị của nó (tràn như vậy vốn đã bị chặn → neo #SPILL!).
    private var spillIndex: [CellAddress: CellValue] = [:]
    /// Neo của từng ô tràn (M7 lát 173): ô tràn → neo, xây cùng chỉ mục
    /// tràn ở cuối mỗi `recalculate()`; dùng để lớp cầu nối cho ô tràn
    /// tổng hợp kế thừa định dạng số của neo (Excel áp định dạng của neo
    /// cho cả vùng tràn).
    private var spillAnchorByCell: [CellAddress: CellAddress] = [:]
    /// Neo tràn bị chặn (M7 lát 132): neo có `computed` là `#SPILL!`, ghi ở
    /// `evaluate()` khi vùng tràn bị chặn; dùng để lớp cầu nối phủ lỗi lên
    /// chính neo khi đọc với `spill: true`.
    private var spillBlocked: Set<CellAddress> = []
    /// Lưới tràn của từng neo (M7 lát 127): để xây chỉ mục tràn sau vòng tính; pha lười cũng ghi
    /// vào đây (ô kẹt sau topo mà tràn được vẫn có lưới). Xóa ở đầu mỗi `recalculateOnCurrentThread()`.
    private var spillGrids: [CellAddress: [[CellValue]]] = [:]
    /// Nút công thức của lần `recalculate()` đang chạy (M7 lát 172): chỉ
    /// có trong lúc tính, để `currentValue` đánh giá theo yêu cầu một ô công
    /// thức chưa tính khi đo extent tràn (dựng cạnh phụ thuộc) hoặc khi đọc
    /// tràn giữa lượt; ngoài lúc tính thì nil và `currentValue` giữ hành vi
    /// cũ (ô công thức chưa tính → `.empty`).
    private var activeNodes: [CellAddress: Node]?
    /// Chặn vòng khi đánh giá theo yêu cầu (M7 lát 172): ô đang được tính
    /// trong chuỗi demand mà đọc lại chính nó → trả `.empty` như khi chưa
    /// tính; vòng vẫn bị ghi `#REF!` ở cuối `recalculate()` như thường.
    fileprivate var demandEvaluating: Set<CellAddress> = []
    private var arrayMembership: [CellAddress: CellRange] = [:] { // ô -> vùng công thức mảng của nó
        didSet { spillCandidateCache = [:] }
    }
    /// Tên vùng M7: khóa (phạm vi cục bộ — tên chuẩn của sheet, hoặc nil = workbook, tên viết hoa).
    private var definedNames: [(scope: String?, name: String, sheet: String, range: CellRange)] = []
    /// Tên định nghĩa hằng/công thức M7 lát 17: đích là biểu thức (không phải vùng/ô).
    /// Cùng (phạm vi, tên) chỉ tồn tại một trong hai dạng: đăng ký dạng này ghi đè dạng kia.
    private var definedNameExprs: [(scope: String?, name: String, expr: FormulaExpr)] = []
    /// Bảng Excel (ListObject) M7 lát 103: khóa tên viết hoa. Đăng ký lại cùng tên ghi đè.
    private var tables: [String: SpreadsheetTable] = [:]

    /// Đồng hồ cho TODAY()/NOW(); test có thể thay bằng giờ cố định.
    public var clock: () -> Date = { Date() }
    /// Múi giờ quy đổi "bây giờ" sang số serial ngày.
    public var timeZone: TimeZone = .current

    public private(set) var circularCells: [CellAddress] = []
    /// Thứ tự đã tính ở lần `recalculate()` gần nhất (chỉ ô công thức không bị vòng).
    public private(set) var evaluationOrder: [CellAddress] = []

    public init(sheets: [(name: String, cells: [CellReference: FormulaCellInput])] = []) {
        for s in sheets {
            addSheet(s.name)
            inputs[canonicalName(s.name)!] = s.cells
        }
    }

    public func addSheet(_ name: String) {
        guard canonical[name.lowercased()] == nil else { return }
        canonical[name.lowercased()] = name
        sheetNames.append(name)
        inputs[name] = [:]
    }

    /// Đánh dấu một hàng đang ẩn tay (M7 lát 72). Sheet chưa có → bỏ qua.
    public func setRowHidden(sheet: String, row: Int, hidden: Bool) {
        guard let s = canonicalName(sheet), (1...CellReference.maxRow).contains(row) else { return }
        if hidden { hiddenRows[s, default: []].insert(row) } else { hiddenRows[s]?.remove(row) }
    }

    public var sheets: [String] { sheetNames }

    func canonicalName(_ name: String) -> String? { canonical[name.lowercased()] }

    // MARK: Nhập liệu

    public func setValue(_ v: CellValue, sheet: String, at a1: String) {
        mutate(sheet: sheet, a1: a1) { $0 = FormulaCellInput(value: v, formula: nil) }
    }

    public func setFormula(_ f: String, sheet: String, at a1: String) {
        let text = f.hasPrefix("=") ? String(f.dropFirst()) : f
        mutate(sheet: sheet, a1: a1) { $0 = FormulaCellInput(value: .empty, formula: text) }
    }

    /// Đăng ký công thức mảng (CSE) cho cả vùng: mọi ô trong vùng mang cùng công thức,
    /// evaluator giao ngầm theo vị trí từng ô. Vùng quá lớn (> 100.000 ô) chỉ đăng ký ô chủ.
    public func setArrayFormula(_ f: String, sheet: String, range: CellRange) {
        guard let s = canonicalName(sheet) else { return }
        let text = f.hasPrefix("=") ? String(f.dropFirst()) : f
        let count = (range.end.row - range.start.row + 1) * (range.end.column - range.start.column + 1)
        guard count <= 100_000 else { setFormula(text, sheet: s, at: range.start.a1); return }
        for row in range.start.row...range.end.row {
            for col in range.start.column...range.end.column {
                let ref = CellReference(column: col, row: row)
                inputs[s]?[ref] = FormulaCellInput(value: .empty, formula: text)
                let addr = CellAddress(sheet: s, ref: ref)
                arrayMembership[addr] = range
                computed[addr] = nil
            }
        }
        spillIndex.removeAll() // M7 lát 127: như mutate — chỉ mục cũ hết hiệu lực.
        spillAnchorByCell.removeAll() // M7 lát 173: cùng chỉ mục tràn.
        spillBlocked.removeAll() // M7 lát 132: cùng chỉ mục tràn.
    }

    public func clear(sheet: String, at a1: String) {
        guard let s = canonicalName(sheet), let r = CellReference(a1) else { return }
        inputs[s]?[r] = nil
        computed[CellAddress(sheet: s, ref: r)] = nil
        arrayMembership[CellAddress(sheet: s, ref: r)] = nil
        spillIndex.removeAll() // M7 lát 127: như mutate — chỉ mục cũ hết hiệu lực.
        spillAnchorByCell.removeAll() // M7 lát 173: cùng chỉ mục tràn.
        spillBlocked.removeAll() // M7 lát 132: cùng chỉ mục tràn.
    }

    // MARK: Tên vùng (M7, lát 1: chỉ đích là vùng/ô)

    /// Đăng ký tên vùng. `localSheet == nil` = phạm vi workbook; ngược lại chỉ có hiệu lực
    /// trên sheet đó và ưu tiên hơn tên workbook cùng tên. Tên không phân biệt hoa/thường.
    /// Sheet cục bộ không tồn tại → bỏ qua; sheet đích lưu nguyên tên, lúc tính mới chuẩn hóa
    /// (sheet đích không còn → #REF! như Excel). Đăng ký lại cùng (phạm vi, tên) sẽ ghi đè.
    public func defineName(_ name: String, localSheet: String? = nil, sheet: String, range: CellRange) {
        let scope: String?
        if let ls = localSheet {
            guard let s = canonicalName(ls) else { return }
            scope = s
        } else {
            scope = nil
        }
        let key = name.uppercased()
        definedNames.removeAll { $0.scope == scope && $0.name == key }
        definedNameExprs.removeAll { $0.scope == scope && $0.name == key }
        definedNames.append((scope: scope, name: key, sheet: sheet, range: range))
    }

    /// Đăng ký tên định nghĩa hằng/công thức (M7 lát 17): đích là biểu thức tùy ý —
    /// hằng số (`0.1`, `"Giấy A4"`, `TRUE`), biểu thức dùng ô (`Data!A1+Data!A2`),
    /// hoặc dùng tên khác (`Tong2*2`). Ghi đè tên vùng cùng (phạm vi, tên).
    public func defineNameExpression(_ name: String, localSheet: String? = nil, expr: FormulaExpr) {
        let scope: String?
        if let ls = localSheet {
            guard let s = canonicalName(ls) else { return }
            scope = s
        } else {
            scope = nil
        }
        let key = name.uppercased()
        definedNames.removeAll { $0.scope == scope && $0.name == key }
        definedNameExprs.removeAll { $0.scope == scope && $0.name == key }
        definedNameExprs.append((scope: scope, name: key, expr: expr))
    }

    /// Đích của tên vùng cho sheet hiện tại: cục bộ trước, workbook sau.
    func resolveDefinedName(_ name: String, currentSheet: String) -> (sheet: String, range: CellRange)? {
        resolveDefinedName(name, scopeSheet: currentSheet)
    }

    /// Đích của tên vùng với phạm vi chỉ định (M7 lát 102, cho `Sheet!Tên`):
    /// tên cục bộ của sheet đó trước, tên workbook sau (ngữ nghĩa Excel;
    /// LibreOffice chỉ tìm cục bộ — khác biệt đã biết của oracle, probe-lat102).
    /// `scopeSheet` phải là tên sheet chuẩn hóa.
    func resolveDefinedName(_ name: String, scopeSheet: String) -> (sheet: String, range: CellRange)? {
        let key = name.uppercased()
        if let local = definedNames.first(where: { $0.scope == scopeSheet && $0.name == key }) {
            return (local.sheet, local.range)
        }
        if let global = definedNames.first(where: { $0.scope == nil && $0.name == key }) {
            return (global.sheet, global.range)
        }
        return nil
    }

    /// Biểu thức đích của tên hằng/công thức cho sheet hiện tại: cục bộ trước, workbook sau.
    func resolveDefinedNameExpr(_ name: String, currentSheet: String) -> FormulaExpr? {
        resolveDefinedNameExpr(name, scopeSheet: currentSheet)
    }

    /// Biểu thức đích của tên hằng/công thức với phạm vi chỉ định (M7 lát 102).
    func resolveDefinedNameExpr(_ name: String, scopeSheet: String) -> FormulaExpr? {
        let key = name.uppercased()
        if let local = definedNameExprs.first(where: { $0.scope == scopeSheet && $0.name == key }) {
            return local.expr
        }
        if let global = definedNameExprs.first(where: { $0.scope == nil && $0.name == key }) {
            return global.expr
        }
        return nil
    }

    // MARK: Bảng (ListObject) — M7 lát 103

    /// Đăng ký một bảng Excel (tên duy nhất trong workbook, không phân biệt
    /// hoa/thường). Sheet đích lưu nguyên tên, lúc tính mới chuẩn hóa (sheet
    /// đích không còn → #REF! như Excel). Đăng ký lại cùng tên sẽ ghi đè.
    /// Nạp từ tệp (.xlsx `tableParts`) qua `FormulaEngine(workbook:)` — M7 lát 104.
    public func defineTable(_ table: SpreadsheetTable) {
        tables[table.name.uppercased()] = table
    }

    /// Bảng theo tên (không phân biệt hoa/thường); nil nếu chưa đăng ký.
    func resolveTable(_ name: String) -> SpreadsheetTable? {
        tables[name.uppercased()]
    }

    private func mutate(sheet: String, a1: String, _ body: (inout FormulaCellInput) -> Void) {
        guard let s = canonicalName(sheet), let r = CellReference(a1) else { return }
        var cell = inputs[s]?[r] ?? FormulaCellInput()
        body(&cell)
        inputs[s]?[r] = cell
        computed[CellAddress(sheet: s, ref: r)] = nil
        arrayMembership[CellAddress(sheet: s, ref: r)] = nil
        // M7 lát 127: nội dung đổi → chỉ mục tràn cũ hết hiệu lực cho tới
        // lần tính lại (như ô công thức trả .empty sau mutate).
        spillIndex.removeAll()
        spillAnchorByCell.removeAll() // M7 lát 173: cùng chỉ mục tràn.
        spillBlocked.removeAll() // M7 lát 132: cùng chỉ mục tràn.
    }

    // MARK: Đọc kết quả

    /// Giá trị ô sau lần tính gần nhất (ô công thức → kết quả; ô hằng → hằng; thiếu → .empty).
    /// M7 lát 127: ô trống nằm trong vùng tràn đọc giá trị tràn qua chỉ mục
    /// tràn (ô tràn không lưu giá trị vào lưới ô).
    public func value(sheet: String, at a1: String) -> CellValue {
        guard let s = canonicalName(sheet), let r = CellReference(a1) else { return .error(FormulaErrors.ref) }
        return currentValue(CellAddress(sheet: s, ref: r))
    }

    /// Các ô tràn của một sheet sau lần tính gần nhất (M7 lát 128): ánh xạ ref → giá trị tràn.
    /// Chỉ gồm ô trống trong lưới ô (neo giữ giá trị riêng; ô có nội dung/công thức không vào
    /// đây — xem `buildSpillIndex`); tràn 1x1 và neo bị chặn/lỗi không có mục nào. Dùng để lớp
    /// cầu nối phủ giá trị tràn lên kết quả đọc theo cửa sổ hàng (`sheet.readRows`), nơi ô
    /// tràn không có giá trị lưu trong tệp.
    public func spillCells(sheet: String) -> [CellReference: CellValue] {
        guard let s = canonicalName(sheet) else { return [:] }
        var out: [CellReference: CellValue] = [:]
        for (addr, v) in spillIndex where addr.sheet == s { out[addr.ref] = v }
        return out
    }

    /// Neo của từng ô tràn của một sheet sau lần tính gần nhất (M7 lát 173):
    /// ánh xạ ô tràn → neo. Cùng phạm vi với `spillCells` (chỉ ô trống trong
    /// lưới ô; tràn 1x1 và neo bị chặn/lỗi không có mục nào). Dùng để lớp cầu
    /// nối cho ô tràn tổng hợp kế thừa định dạng số của neo khi đọc với
    /// `spill: true`.
    public func spillAnchors(sheet: String) -> [CellReference: CellReference] {
        guard let s = canonicalName(sheet) else { return [:] }
        var out: [CellReference: CellReference] = [:]
        for (addr, anchor) in spillAnchorByCell where addr.sheet == s { out[addr.ref] = anchor.ref }
        return out
    }

    /// Các neo tràn bị chặn của một sheet sau lần tính gần nhất (M7 lát 132):
    /// ref → `#SPILL!`. Chỉ gồm neo mà vùng tràn bị chặn (ô có nội dung) hoặc
    /// tràn khỏi biên sheet — xem `evaluate()`; neo không tràn / tràn 1x1 /
    /// tràn tự do không có mục nào. Dùng để lớp cầu nối phủ lỗi lên chính neo
    /// khi đọc với `spill: true` (ô neo lưu giá trị rỗng trong tệp nên mặc
    /// định không thấy lỗi).
    public func spillBlockedAnchors(sheet: String) -> [CellReference: CellValue] {
        guard let s = canonicalName(sheet) else { return [:] }
        var out: [CellReference: CellValue] = [:]
        for addr in spillBlocked where addr.sheet == s { out[addr.ref] = .error(FormulaErrors.spill) }
        return out
    }

    private func currentValue(_ a: CellAddress) -> CellValue {
        guard let cell = inputs[a.sheet]?[a.ref] else { return spillIndex[a] ?? .empty }
        if cell.formula != nil {
            if let v = computed[a] { return v }
            // p9 (pha lười): ô còn kẹt sau topo được tính theo nhu cầu kèm phát hiện vòng thật;
            // kiểm tra trước demand để pha lười không bị demand đánh giá vòng qua mặt.
            if lazyNodes[a] != nil { return lazyValue(a) }
            // M7 lát 172: ô công thức chưa tính trong lần recalculate() đang
            // chạy — đánh giá theo yêu cầu rồi ghi nhớ vào computed (lần đọc
            // sau khỏi tính lại). Chỉ dùng khi đo extent tràn / tham chiếu
            // động trong lượt topo; ô nằm trong vòng sẽ được pha lười tính
            // lại (giá trị demand bị xóa trước pha đó) nên không giữ giá trị
            // tạm này làm kết quả cuối.
            if let node = activeNodes?[a], !demandEvaluating.contains(a) {
                demandEvaluating.insert(a)
                let (v, _) = evaluate(a, node: node)
                demandEvaluating.remove(a)
                computed[a] = v
                return v
            }
            return .empty
        }
        if case .empty = cell.value { return spillIndex[a] ?? .empty }
        return cell.value
    }

    // MARK: Tính lười cho ô kẹt sau sắp xếp topo (issue #11, lan06)
    //
    // Phụ thuộc được dựng theo VÙNG (VLOOKUP(x,'Kho'!A:G) phụ thuộc mọi ô công thức trong A:G), nên hai
    // sheet tra chéo nhau tạo "vòng" tĩnh dù khi tính thật không ô nào cần lại chính nó. Excel/LibreOffice
    // tính lười theo nhu cầu và chỉ báo vòng khi thật sự quay lại ô đang tính — làm giống vậy ở đây.

    /// Chỉ có giá trị trong pha topo của `recalculateOnCurrentThread` (xem FormulaAggregateCache).
    fileprivate var aggregateCache: FormulaAggregateCache?
    /// Số lần phát hiện vòng trong pha lười (để biết chỉ mục dựng giữa chừng có đáng tin không).
    fileprivate var cycleEvents = 0
    private var lazyNodes: [CellAddress: Node] = [:]
    private var lazyInProgress: [CellAddress] = []
    private var lazyInProgressSet: Set<CellAddress> = []
    private var lazyCycle: Set<CellAddress> = []
    /// Trần độ sâu đệ quy (luồng tính có ngăn xếp 32 MB); vượt trần thì coi như vòng như hành vi cũ.
    private static let lazyMaxDepth = 1_000

    private func lazyValue(_ a: CellAddress) -> CellValue {
        if let v = computed[a] { return v }
        guard let node = lazyNodes[a] else { return .empty }
        if lazyInProgressSet.contains(a) || lazyInProgress.count >= FormulaEngine.lazyMaxDepth {
            cycleEvents += 1
            // Vòng thật: đoạn đường tính từ lần gặp trước của `a` tới đỉnh là vòng; các ô trước đoạn đó chỉ
            // PHỤ THUỘC vòng và tự nhận #REF! qua giá trị đọc được. Quá sâu: coi cả đường là vòng (hành vi cũ).
            if let i = lazyInProgress.firstIndex(of: a) {
                lazyCycle.formUnion(lazyInProgress[i...])
            } else {
                lazyCycle.formUnion(lazyInProgress)
                lazyCycle.insert(a)
            }
            return .error(FormulaErrors.ref)
        }
        lazyInProgress.append(a); lazyInProgressSet.insert(a)
        let (v, grid) = evaluate(a, node: node)
        if let grid { spillGrids[a] = grid }
        lazyInProgress.removeLast(); lazyInProgressSet.remove(a)
        let out: CellValue = lazyCycle.contains(a) ? .error(FormulaErrors.ref) : v
        computed[a] = out
        evaluationOrder.append(a)
        return out
    }

    // MARK: Tính lại

    /// Vùng được nhiều công thức cùng tham chiếu (bảng danh mục của VLOOKUP, cột của SUMIF) là MỘT nút chung: N công
    /// thức × M ô chỉ tốn N + M cạnh thay vì N × M (5.000 hàng tra bảng 200 hàng từng tốn 9 s và 550 MB).
    private struct DependencyGroups {
        struct Key: Hashable { let sheet: String; let range: CellRange }
        static let minimumCells = 8
        var index: [Key: Int?] = [:]        // nil = vùng quá ít ô công thức, nối thẳng
        var members: [[CellAddress]] = []
        var pending: [Int] = []             // số ô chưa tính của từng vùng
        var dependents: [[CellAddress]] = []
        var ofCell: [CellAddress: [Int]] = [:]

        mutating func add(_ cells: [CellAddress]) -> Int {
            for cell in cells { ofCell[cell, default: []].append(members.count) }
            members.append(cells); pending.append(cells.count); dependents.append([])
            return members.count - 1
        }
    }

    private struct Node {
        var expr: FormulaExpr?
        var syntaxError: Bool
        var deps: Set<CellAddress> = []   // các ô công thức mà nó phụ thuộc
        var groups: [Int] = []            // các vùng dùng chung mà nó phụ thuộc (chỉ số trong DependencyGroups)
    }

    /// Ngân sách ngăn xếp cho đệ quy lambda của lần tính hiện tại (xem `FormulaEvaluator.defaultLambdaStackBudget`).
    private var lambdaStackBudget = FormulaEvaluator.defaultLambdaStackBudget

    /// Kích thước ngăn xếp của luồng tính (đủ cho độ sâu lambda 512 kể cả bản debug: ~4 MB) và phần dành cho đệ quy lambda.
    private static let calcStackSize = 32 << 20
    private static let calcLambdaBudget = 24 << 20

    private final class ResultBox: @unchecked Sendable { var value: [CellAddress: CellValue] = [:] }

    /// Tính lại toàn bộ theo thứ tự topo (thuật toán Kahn).
    ///
    /// Chạy trên một `Thread` riêng có ngăn xếp lớn: kích thước ngăn xếp luồng gọi khác nhau theo nền tảng (luồng chính Windows
    /// 1 MB, luồng phụ iOS 512 KB) nên công thức đệ quy sâu (lambda đệ quy qua tên, tên lồng nhau) có thể làm SẬP tiến trình.
    /// Độc lập với luồng gọi; chi phí tạo luồng ~vài chục µs mỗi lần tính lại.
    @discardableResult
    public func recalculate() -> [CellAddress: CellValue] {
        let box = ResultBox()
        let done = DispatchSemaphore(value: 0)
        let thread = Thread { [self] in
            lambdaStackBudget = FormulaEngine.calcLambdaBudget
            box.value = recalculateOnCurrentThread()
            lambdaStackBudget = FormulaEvaluator.defaultLambdaStackBudget
            done.signal()
        }
        thread.stackSize = FormulaEngine.calcStackSize
        thread.start()
        done.wait()
        return box.value
    }

    private func recalculateOnCurrentThread() -> [CellAddress: CellValue] {
        computed.removeAll()
        spillIndex.removeAll() // M7 lát 127: xây lại ở cuối lượt tính.
        spillAnchorByCell.removeAll() // M7 lát 173: xây lại cùng chỉ mục tràn.
        spillBlocked.removeAll() // M7 lát 132: ghi lại ở evaluate() khi neo bị chặn.
        spillGrids = [:] // Xóa lưới tràn cũ (lát 127): xây lại ở cuối lượt tính.
        circularCells = []
        evaluationOrder = []

        var nodes: [CellAddress: Node] = [:]
        var formulaCells: [String: [CellReference]] = [:]
        for sheet in sheetNames {
            for (ref, cell) in inputs[sheet] ?? [:] {
                guard let f = cell.formula else { continue }
                let addr = CellAddress(sheet: sheet, ref: ref)
                if let e = try? FormulaParser.parse(f) {
                    nodes[addr] = Node(expr: e, syntaxError: false)
                } else {
                    nodes[addr] = Node(expr: nil, syntaxError: true)
                }
                formulaCells[sheet, default: []].append(ref)
            }
        }

        // M7 lát 172: mở cửa sổ demand cho cả lần tính này (đo extent tràn
        // khi dựng cạnh phụ thuộc + đọc tràn giữa lượt); đóng khi xong.
        activeNodes = nodes
        defer { activeNodes = nil; demandEvaluating.removeAll() }

        // Cạnh phụ thuộc: ô công thức nằm trong vùng được tham chiếu (kể cả qua tên vùng M7).
        // M7 lát 126: neo tràn nằm TRÊN-TRÁI vùng mà tràn tràn vào vùng cũng
        // là cạnh phụ thuộc (đo hình tràn bằng evaluator tạm, ghi nhớ theo
        // từng lần recalculate để không tính lại cùng neo nhiều lần).
        var spillExtents: [CellAddress: (rows: Int, cols: Int)?] = [:]
        // Chỉ mục ô công thức theo (sheet, cột) → danh sách hàng đã sắp xếp: tìm ô công thức trong một vùng bằng
        // tìm nhị phân thay vì quét mọi ô công thức của sheet cho từng công thức (trước đây O(F²) trên sheet lớn).
        var columnIndex: [String: [Int: [Int]]] = [:]
        for (sheet, refs) in formulaCells {
            var cols: [Int: [Int]] = [:]
            for r in refs { cols[r.column, default: []].append(r.row) }
            for c in cols.keys { cols[c]!.sort() }
            columnIndex[sheet] = cols
        }
        var groups = DependencyGroups()
        for (addr, node) in nodes {
            guard let e = node.expr else { continue }
            var deps: Set<CellAddress> = []
            var nodeGroups: Set<Int> = []
            for (shName, range) in expandedReferences(e, currentSheet: addr.sheet, bound: [], anchorRow: addr.ref.row) {
                guard let sh = shName == nil ? addr.sheet : canonicalName(shName!) else { continue }
                // p9: ô công thức trong vùng — tìm bằng chỉ mục theo cột (tìm nhị phân theo hàng).
                let key = DependencyGroups.Key(sheet: sh, range: range)
                if let known = groups.index[key], let group = known {
                    nodeGroups.insert(group)
                } else if let cols = columnIndex[sh] {
                    var found: [CellAddress] = []
                    for (column, rows) in cols where column >= range.start.column && column <= range.end.column {
                        // Hàng đầu tiên >= range.start.row.
                        var lo = 0, hi = rows.count
                        while lo < hi { let mid = (lo + hi) / 2; if rows[mid] < range.start.row { lo = mid + 1 } else { hi = mid } }
                        var k = lo
                        while k < rows.count, rows[k] <= range.end.row {
                            found.append(CellAddress(sheet: sh, ref: CellReference(column: column, row: rows[k])))
                            k += 1
                        }
                    }
                    // Vùng lặp lại lần thứ hai mới lập nút chung: cửa sổ trượt (mỗi hàng một vùng) nối thẳng như cũ.
                    if found.count >= DependencyGroups.minimumCells, groups.index[key] != nil {
                        let group = groups.add(found)
                        groups.index[key] = .some(.some(group))
                        nodeGroups.insert(group)
                    } else {
                        if found.count >= DependencyGroups.minimumCells { groups.index[key] = .some(.none) }
                        deps.formUnion(found)
                    }
                }
                // M7 lát 126: neo tràn nằm TRÊN-TRÁI vùng (không trong vùng) mà tràn tràn vào vùng
                let candidates = spillCandidates(for: sh)
                let window = CellRange(CellReference(column: 1, row: 1), range.end)
                for c in candidates where !range.contains(c) && window.contains(c) {
                    let anchorAddr = CellAddress(sheet: sh, ref: c)
                    let ext: (rows: Int, cols: Int)?
                    if let cached = spillExtents[anchorAddr] {
                        ext = cached
                    } else {
                        ext = spillExtent(sheet: sh, anchor: c)
                        spillExtents[anchorAddr] = ext
                    }
                    guard let ext else { continue }
                    let spillBox = CellRange(c, CellReference(column: c.column + ext.cols - 1,
                                                              row: c.row + ext.rows - 1))
                    if spillBox.intersects(range) { deps.insert(anchorAddr) }
                }
            }
            nodes[addr]!.deps = deps
            nodes[addr]!.groups = Array(nodeGroups)
        }

        var indegree: [CellAddress: Int] = [:]
        var dependents: [CellAddress: [CellAddress]] = [:]
        for (addr, node) in nodes {
            indegree[addr] = node.deps.count + node.groups.count
            for g in node.groups { groups.dependents[g].append(addr) }
            for d in node.deps { dependents[d, default: []].append(addr) }
        }
        // Thứ tự khởi đầu tất định.
        func less(_ a: CellAddress, _ b: CellAddress) -> Bool {
            let ia = sheetNames.firstIndex(of: a.sheet) ?? 0, ib = sheetNames.firstIndex(of: b.sheet) ?? 0
            return ia != ib ? ia < ib : a.ref < b.ref
        }
        var queue = nodes.keys.filter { indegree[$0] == 0 }.sorted(by: less)
        var head = 0
        aggregateCache = FormulaAggregateCache()
        defer { aggregateCache = nil }
        while head < queue.count {
            let a = queue[head]; head += 1
            evaluationOrder.append(a)
            let (val, grid) = evaluate(a, node: nodes[a]!)
            computed[a] = val
            if let grid { spillGrids[a] = grid }
            var next: [CellAddress] = []
            for d in dependents[a] ?? [] {
                indegree[d]! -= 1
                if indegree[d]! == 0 { next.append(d) }
            }
            for g in groups.ofCell[a] ?? [] {
                groups.pending[g] -= 1
                guard groups.pending[g] == 0 else { continue }
                for d in groups.dependents[g] {
                    indegree[d]! -= 1
                    if indegree[d]! == 0 { next.append(d) }
                }
            }
            queue.append(contentsOf: next.sorted(by: less))
        }

        // Còn lại = nằm trong vòng hoặc phụ thuộc vào vòng.
        // M7 lát 172: tiêu chí là "vòng lặp topo chưa từng tính", không phải
        // "computed còn rỗng" — một ô có thể đã có giá trị demand (đánh giá
        // theo yêu cầu khi đo extent tràn) mà vẫn nằm trong vòng.
        let evaluated = Set(evaluationOrder)
        let remaining = nodes.keys.filter { !evaluated.contains($0) }.sorted(by: less)
        // p9: tính lười theo nhu cầu; chỉ ô thật sự quay lại chính nó mới là vòng (lan06: VLOOKUP
        // qua vùng tạo "vòng" tĩnh giả vì phụ thuộc theo vùng — tính lười chỉ đọc ô thật sự cần
        // nên không vòng). Ô phụ thuộc vòng nhưng không thuộc vòng vẫn được tính (IFERROR bắt #REF!).
        if !remaining.isEmpty {
            // Pha lười vẫn dùng chỉ mục: dựng chỉ mục là đọc cả vùng → mọi ô trong vùng được tính xong (và
            // không đổi nữa). Ngoại lệ duy nhất là gặp ô đang tính dở = phát hiện vòng → `cycleEvents` tăng
            // và chỉ mục dựng trong lúc đó bị bỏ (FormulaFunctionsSlice2.sumifSingle).
            aggregateCache = FormulaAggregateCache()
            lazyNodes = [:]
            // Xóa giá trị demand tạm (đo extent tràn có thể đã đánh giá ô vòng với ô đang tính đọc ra
            // .empty) để pha lười tính lại tươi kèm phát hiện vòng.
            for a in remaining { lazyNodes[a] = nodes[a]; computed[a] = nil }
            lazyCycle = []
            for a in remaining { _ = lazyValue(a) }
            // M7: vòng qua tràn (`#`) mà pha lười không thấy được — đọc tràn (`A1#`) không qua
            // `currentValue` nên không quay lại ô đang tính, pha lười trả #VALUE! thay vì #REF!.
            // Chỉ kiểm tra tĩnh các ô có `#` trong công thức: vòng giả theo vùng (lan06, VLOOKUP
            // qua A:G) không có `#` nên không bị bắt lại thành vòng.
            let remainingSet = Set(remaining)
            for a in remaining where !lazyCycle.contains(a) {
                if let expr = nodes[a]?.expr, expr.containsSpill,
                   reaches(a, from: a, nodes: nodes, groups: groups, within: remainingSet) {
                    computed[a] = .error(FormulaErrors.ref)
                    lazyCycle.insert(a)
                }
            }
            circularCells = remaining.filter { lazyCycle.contains($0) }
            lazyNodes = [:]; lazyCycle = []; lazyInProgress = []; lazyInProgressSet = []
        }
        // M7 lát 127: chỉ mục tràn — xây sau khi mọi ô đã tính (lưới neo là
        // cuối cùng; ô vòng đã thành lỗi, không có lưới).
        buildSpillIndex(from: spillGrids)
        return computed
    }

    /// Khoảng sheet + hộp bao của `:` 3D (M7 lát 122): hai đầu mút là ô/vùng
    /// viết thẳng có định rõ sheet khác nhau → (chỉ số sheet đầu, chỉ số sheet
    /// cuối theo thứ tự workbook, hộp bao). Nil khi không phải dạng 3D —
    /// cùng sheet, đầu mút là biểu thức, sheet không tồn tại, thứ tự đảo
    /// (lúc tính trả #REF! như lát 106).
    private func rangeOp3DSpan(_ a: FormulaExpr, _ b: FormulaExpr, currentSheet: String) -> (Int, Int, CellRange)? {
        func endpoint(_ e: FormulaExpr) -> (sheet: String, range: CellRange)? {
            switch e {
            case .cell(let sh, let r):
                let s = sh == nil ? currentSheet : canonicalName(sh!)
                guard let s else { return nil }
                return (s, CellRange(r, r))
            case .range(let sh, let r):
                let s = sh == nil ? currentSheet : canonicalName(sh!)
                guard let s else { return nil }
                return (s, r)
            default:
                return nil
            }
        }
        guard let l = endpoint(a), let r = endpoint(b),
              l.sheet.caseInsensitiveCompare(r.sheet) != .orderedSame,
              let i = sheetNames.firstIndex(of: l.sheet),
              let j = sheetNames.firstIndex(of: r.sheet), i <= j else { return nil }
        let box = CellRange(
            CellReference(column: min(l.range.start.column, r.range.start.column),
                          row: min(l.range.start.row, r.range.start.row)),
            CellReference(column: max(l.range.end.column, r.range.end.column),
                          row: max(l.range.end.row, r.range.end.row)))
        return (i, j, box)
    }

    /// Khoảng sheet của tham chiếu tràn 3D qua `:` (M7 lát 134): `S1:S3!A1#`
    /// — parser giữ dạng `.rangeOp(.cell(S1), .spill(S3!A1))` (lát 124); ô trái
    /// trùng tên sheet thật + đầu phải là tràn của một ô duy nhất → (chỉ số
    /// sheet đầu, chỉ số sheet cuối, vùng neo một ô). Nil khi không khớp mẫu
    /// (đường thường xử lý) hoặc khoảng không hợp lệ (lúc tính trả #REF!).
    private func rangeOp3DSpillSpan(_ a: FormulaExpr, _ b: FormulaExpr) -> (Int, Int, CellRange)? {
        guard case .cell(let aSheet, let aRef) = a,
              case .spill(let inner) = b,
              case .cell(let bSheet, let bRef) = inner,
              let bSheetName = bSheet,
              let first = canonicalName(aSheet ?? aRef.a1),
              let last = canonicalName(bSheetName),
              let i = sheetNames.firstIndex(of: first),
              let j = sheetNames.firstIndex(of: last), i <= j else { return nil }
        return (i, j, CellRange(bRef, bRef))
    }

    /// Khoảng sheet của tham chiếu tràn 3D qua tên (M7 lát 139): `S1:S3!Tong#`
    /// — neo có thể khác ô trên mỗi sheet nên trả từng (sheet, vùng neo một ô).
    /// Nil khi không khớp mẫu hoặc tên không phân giải được trên một sheet
    /// (lúc tính trả #VALUE! như khi neo không tràn).
    private func rangeOp3DSpillNameSpan(_ a: FormulaExpr, _ b: FormulaExpr) -> [(sheet: String, range: CellRange)]? {
        guard case .cell(let aSheet, let aRef) = a,
              case .spill(let inner) = b,
              case .qualifiedName(let bSheet, let name) = inner,
              let first = canonicalName(aSheet ?? aRef.a1),
              let last = canonicalName(bSheet),
              let i = sheetNames.firstIndex(of: first),
              let j = sheetNames.firstIndex(of: last), i <= j else { return nil }
        var out: [(sheet: String, range: CellRange)] = []
        for sh in sheetNames[i...j] {
            guard let an = spillNameAnchor(name: name, scopeSheet: sh) else { return nil }
            out.append((an.sheet, CellRange(an.ref, an.ref)))
        }
        return out
    }

    /// Ô neo tràn của một tên trên một sheet (M7 lát 139, bản tầng engine cho
    /// đồ thị phụ thuộc — song song với `threeDSpillNameAnchor` ở tầng tính):
    /// theo chuỗi tên qua biểu thức đích đã đăng ký (tối đa 8 bước); ô không
    /// định rõ sheet = ô trên sheet của tên. Nil khi tên không phải tràn.
    private func spillNameAnchor(name: String, scopeSheet: String, depth: Int = 0) -> (sheet: String, ref: CellReference)? {
        guard depth < 8, let ex = resolveDefinedNameExpr(name, scopeSheet: scopeSheet) else { return nil }
        switch ex {
        case .spill(let inner):
            return spillNameAnchorInner(inner, scopeSheet: scopeSheet, depth: depth)
        case .name(let n):
            return spillNameAnchor(name: n, scopeSheet: scopeSheet, depth: depth + 1)
        default:
            return nil
        }
    }

    private func spillNameAnchorInner(_ inner: FormulaExpr, scopeSheet: String, depth: Int) -> (sheet: String, ref: CellReference)? {
        switch inner {
        case .cell(let sh, let ref):
            if let sh {
                guard let s = canonicalName(sh) else { return nil }
                return (s, ref)
            }
            return (scopeSheet, ref)
        case .name(let n):
            return spillNameAnchor(name: n, scopeSheet: scopeSheet, depth: depth + 1)
        case .qualifiedName(let sh, let n):
            guard let scope = canonicalName(sh) else { return nil }
            return spillNameAnchor(name: n, scopeSheet: scope, depth: depth + 1)
        default:
            return nil
        }
    }

    /// Mọi tham chiếu ô/vùng trong biểu thức, mở rộng tên vùng M7 thành đích của chúng.
    /// Tên bị LET ràng buộc trong phạm vi đó không mở rộng (đó là biến cục bộ, không phải tên vùng).
    /// Tên hằng/công thức (lát 17) mở rộng đệ quy theo biểu thức đích; `expanding` chặn vòng tên.
    /// `anchorRow` = hàng của ô công thức đang xét (cho `#This Row` của tham chiếu
    /// có cấu trúc, lát 103); nil = không tính được hàng này.
    private func expandedReferences(_ e: FormulaExpr, currentSheet: String, bound: Set<String>, expanding: Set<String> = [], anchorRow: Int? = nil) -> [(sheet: String?, range: CellRange)] {
        switch e {
        case .cell(let s, let r): return [(s, CellRange(r, r))]
        case .range(let s, let r): return [(s, r)]
        case .range3D(let first, let last, let r):
            // M7 lát 106: mở rộng thành từng sheet trong khoảng (theo thứ tự
            // workbook); khoảng không hợp lệ → không có cạnh phụ thuộc
            // (lúc tính trả #REF!).
            if let f = canonicalName(first), let l = canonicalName(last),
               let i = sheetNames.firstIndex(of: f),
               let j = sheetNames.firstIndex(of: l), i <= j {
                return sheetNames[i...j].map { ($0, r) }
            }
            // M7 lát 122: `A1:Other!B2` — `first` là ô, không phải sheet (xem
            // fallback ở `eval`/`flatten`): phụ thuộc vào ô đó trên sheet hiện
            // tại + hộp bao (first..r.end) trên mọi sheet từ sheet hiện tại
            // tới `last`; thứ tự đảo → không có cạnh (lúc tính trả #REF!).
            if let cell = CellReference(first), let l = canonicalName(last),
               let i = sheetNames.firstIndex(of: currentSheet),
               let j = sheetNames.firstIndex(of: l), i <= j {
                let box = CellRange(
                    CellReference(column: min(cell.column, r.start.column),
                                  row: min(cell.row, r.start.row)),
                    CellReference(column: max(cell.column, r.end.column),
                                  row: max(cell.row, r.end.row)))
                return sheetNames[i...j].map { ($0, box) }
            }
            return []
        case .structuredRef(let table, let sections, let columns):
            // M7 lát 103: bảng chưa đăng ký / cột lạ → không có cạnh phụ thuộc
            // (lúc tính trả #REF!); `#This Row` lấy hàng của ô công thức.
            guard let t = resolveTable(table),
                  let ranges = t.ranges(sections: sections, columns: columns, anchorRow: anchorRow) else { return [] }
            return ranges.map { (t.sheet, $0) }
        case .rangeOp(let a, let b):
            // M7 lát 122: `:` có định rõ sheet khác nhau là 3D → phụ thuộc
            // vào hộp bao trên mọi sheet trong khoảng; cùng sheet hoặc đầu
            // mút là biểu thức → đệ quy hai đầu mút như thường (lát 119
            // chưa có nhánh này — mọi `:` đều rơi về `default: []`).
            if let (i, j, box) = rangeOp3DSpan(a, b, currentSheet: currentSheet) {
                return sheetNames[i...j].map { ($0, box) }
            }
            // M7 lát 134: `S1:S3!A1#` — tràn 3D qua `:`: phụ thuộc vào ô neo
            // trên mọi sheet trong khoảng (để sắp topo/phát hiện vòng qua
            // sheet giữa — không có cạnh này, vòng qua S2!A1 chỉ còn #VALUE!).
            if let (i, j, anchor) = rangeOp3DSpillSpan(a, b) {
                return sheetNames[i...j].map { ($0, anchor) }
            }
            // M7 lát 139: `S1:S3!Tong#` — tên làm neo tràn 3D: phụ thuộc
            // vào ô neo (có thể khác ô) trên mọi sheet trong khoảng.
            if let spans = rangeOp3DSpillNameSpan(a, b) {
                return spans.map { ($0.sheet, $0.range) }
            }
            return expandedReferences(a, currentSheet: currentSheet, bound: bound, expanding: expanding, anchorRow: anchorRow)
                + expandedReferences(b, currentSheet: currentSheet, bound: bound, expanding: expanding, anchorRow: anchorRow)
        case .union(let parts):
            return parts.flatMap { expandedReferences($0, currentSheet: currentSheet, bound: bound, expanding: expanding, anchorRow: anchorRow) }
        case .unary(_, let x), .percent(let x), .intersect(let x), .spill(let x):
            return expandedReferences(x, currentSheet: currentSheet, bound: bound, expanding: expanding, anchorRow: anchorRow)
        case .binary(_, let a, let b), .spaceIntersect(let a, let b):
            return expandedReferences(a, currentSheet: currentSheet, bound: bound, expanding: expanding, anchorRow: anchorRow)
                + expandedReferences(b, currentSheet: currentSheet, bound: bound, expanding: expanding, anchorRow: anchorRow)
        case .name(let n):
            guard !bound.contains(n.uppercased()) else { return [] }
            if let (sh, r) = resolveDefinedName(n, currentSheet: currentSheet) { return [(sh, r)] }
            // M7 lát 103: tên bảng trần = toàn bảng [#All] (probe-lat103).
            if let t = resolveTable(n) { return [(t.sheet, t.ref)] }
            guard let ex = resolveDefinedNameExpr(n, currentSheet: currentSheet) else { return [] }
            let key = n.uppercased()
            guard !expanding.contains(key) else { return [] }
            return expandedReferences(ex, currentSheet: currentSheet, bound: bound, expanding: expanding.union([key]), anchorRow: anchorRow)
        case .qualifiedName(let sh, let n):
            // M7 lát 102: tên có định rõ sheet — sheet không còn thì không có
            // cạnh phụ thuộc (lúc tính trả #REF!); biểu thức đích mở rộng trong
            // ngữ cảnh sheet được định rõ, như lúc tính.
            guard let scope = canonicalName(sh) else { return [] }
            if let (tsh, r) = resolveDefinedName(n, scopeSheet: scope) { return [(tsh, r)] }
            guard let ex = resolveDefinedNameExpr(n, scopeSheet: scope) else { return [] }
            let key = "\(scope.uppercased())!\(n.uppercased())"
            guard !expanding.contains(key) else { return [] }
            return expandedReferences(ex, currentSheet: scope, bound: bound, expanding: expanding.union([key]), anchorRow: anchorRow)
        case .apply(let c, let args):
            return expandedReferences(c, currentSheet: currentSheet, bound: bound, expanding: expanding, anchorRow: anchorRow)
                + args.flatMap { expandedReferences($0, currentSheet: currentSheet, bound: bound, expanding: expanding, anchorRow: anchorRow) }
        case .call(let name, let args):
            if name == "LAMBDA" {
                // Tham số là biến cục bộ của thân, không mở rộng thành tên vùng.
                var b = bound
                for a in args.dropLast() {
                    if case .name(let n) = a { b.insert(n.uppercased()) }
                }
                guard let last = args.last else { return [] }
                return expandedReferences(last, currentSheet: currentSheet, bound: b, expanding: expanding, anchorRow: anchorRow)
            }
            if name == "LET" {
                var out: [(sheet: String?, range: CellRange)] = []
                var b = bound
                var i = 0
                while i < args.count - 1 {
                    if case .name(let n) = args[i] {
                        out += expandedReferences(args[i + 1], currentSheet: currentSheet, bound: b, expanding: expanding, anchorRow: anchorRow)
                        b.insert(n.uppercased())
                    } else {
                        out += expandedReferences(args[i], currentSheet: currentSheet, bound: b, expanding: expanding, anchorRow: anchorRow)
                    }
                    i += 2
                }
                if let last = args.last { out += expandedReferences(last, currentSheet: currentSheet, bound: b, expanding: expanding, anchorRow: anchorRow) }
                return out
            }
            // M7 lát 28: tên định nghĩa chứa LAMBDA gọi như hàm — thân của nó cũng
            // có thể dùng ô (mở rộng đệ quy, chặn vòng bằng `expanding`).
            var out = args.flatMap { expandedReferences($0, currentSheet: currentSheet, bound: bound, expanding: expanding, anchorRow: anchorRow) }
            if let ex = resolveDefinedNameExpr(name, currentSheet: currentSheet) {
                let key = name.uppercased()
                if !expanding.contains(key) {
                    out += expandedReferences(ex, currentSheet: currentSheet, bound: bound, expanding: expanding.union([key]), anchorRow: anchorRow)
                }
            }
            return out
        default: return []
        }
    }


    /// `target` có đến được chính nó qua cạnh phụ thuộc (trong tập còn lại) không?
    /// Chỉ dùng cho vòng qua tràn (`#`) mà pha lười không thấy (xem C6) — vòng giả theo vùng
    /// (lan06) KHÔNG dùng hàm này.
    private func reaches(_ target: CellAddress, from start: CellAddress, nodes: [CellAddress: Node], groups: DependencyGroups, within set: Set<CellAddress>) -> Bool {
        func next(_ a: CellAddress) -> [CellAddress] {
            let node = nodes[a]!
            return (Array(node.deps) + node.groups.flatMap { groups.members[$0] }).filter { set.contains($0) }
        }
        var stack = next(start)
        var seen = Set<CellAddress>()
        while let n = stack.popLast() {
            if n == target { return true }
            if !seen.insert(n).inserted { continue }
            stack.append(contentsOf: next(n))
        }
        return false
    }

    private func evaluate(_ addr: CellAddress, node: Node) -> (value: CellValue, spillGrid: [[CellValue]]?) {
        guard let expr = node.expr else { return (.error(FormulaErrors.name), nil) }
        var ev = FormulaEvaluator(context: Context(engine: self, current: addr.sheet))
        ev.intersectAnchor = addr.ref // M7 lát 36: toán tử "@" dùng vị trí ô công thức
        ev.stackBudget = lambdaStackBudget // p9: ngân sách ngăn xếp cho đệ quy lambda
        if let arr = arrayMembership[addr] { ev.position = addr.ref; ev.arrayOrigin = arr.start }
        let (value, spillRows, spillCols, spillGrid) = ev.evaluateWithSpillShape(expr)
        // M7 lát 111: mảng tràn nhiều ô mà vùng tràn bị chặn (ô có nội dung)
        // hoặc tràn khỏi biên sheet → #SPILL! như Excel 365.
        if let rows = spillRows, let cols = spillCols,
           isSpillBlocked(anchor: addr, rows: rows, cols: cols) {
            spillBlocked.insert(addr) // M7 lát 132: ghi neo bị chặn để cầu nối phủ lỗi.
            return (.error(FormulaErrors.spill), nil)
        }
        return (value, spillGrid)
    }

    /// Chỉ mục tràn (M7 lát 127): từ lưới tràn của từng neo đã tính, ghi giá
    /// trị vào từng ô tràn TRỐNG (không phải neo, không có nội dung/công thức
    /// trong lưới ô). Tràn 1x1 không ghi (chính neo giữ giá trị); ô trống
    /// trong lưới (`.empty`) không ghi — đọc ra `.empty` như thường.
    /// Neo bị chặn không có lưới (evaluate đã trả nil) nên không ghi gì.
    /// M7 lát 173: ghi kèm neo của từng ô tràn vào `spillAnchorByCell`.
    private func buildSpillIndex(from grids: [CellAddress: [[CellValue]]]) {
        spillIndex.removeAll()
        spillAnchorByCell.removeAll()
        for (anchor, grid) in grids {
            guard grid.count > 1 || (grid.first?.count ?? 0) > 1 else { continue }
            for (ri, row) in grid.enumerated() {
                for (ci, val) in row.enumerated() {
                    if ri == 0, ci == 0 { continue } // chính neo giữ giá trị đã tính
                    if case .empty = val { continue }
                    let ref = CellReference(column: anchor.ref.column + ci, row: anchor.ref.row + ri)
                    // Phòng thủ: ô đã có nội dung/công thức giữ giá trị của nó.
                    if let cell = inputs[anchor.sheet]?[ref] {
                        if cell.formula != nil { continue }
                        if cell.value != .empty { continue }
                    }
                    spillIndex[CellAddress(sheet: anchor.sheet, ref: ref)] = val
                    spillAnchorByCell[CellAddress(sheet: anchor.sheet, ref: ref)] = anchor
                }
            }
        }
    }

    /// Vùng tràn RxC neo tại `anchor` có bị chặn không (M7 lát 111): tràn khỏi
    /// biên sheet (1048576 hàng / 16384 cột), hoặc bất kỳ ô nào trong vùng tràn
    /// (trừ chính neo) có nội dung — hằng khác rỗng, hoặc công thức (kể cả
    /// công thức trả "" — Excel vẫn coi là chặn). Ô hoàn toàn trống không chặn;
    /// ô hợp nhất chưa có mô hình trong engine nên chưa xét.
    private func isSpillBlocked(anchor: CellAddress, rows: Int, cols: Int) -> Bool {
        let endRow = anchor.ref.row + rows - 1
        let endCol = anchor.ref.column + cols - 1
        guard endRow <= CellReference.maxRow, endCol <= CellReference.maxColumn else { return true }
        guard let sheet = canonicalName(anchor.sheet), let cells = inputs[sheet] else { return false }
        // M7 lat 431: vung tran toan cot cao 1048576 hang — quet
        // theo o da dung nam trong hinh chu nhat tran thay vi quet
        // tung o cua vung (tra cuu tu dien 1M lan moi lan tinh lai);
        // cung ngu nghia: o co cong thuc hoac gia tri khac trong
        // (tru chinh neo) chan tran.
        for (ref, cell) in cells {
            if ref == anchor.ref { continue }
            guard ref.row >= anchor.ref.row, ref.row <= endRow,
                  ref.column >= anchor.ref.column, ref.column <= endCol else { continue }
            if cell.formula != nil { return true }
            if case .empty = cell.value { continue }
            return true
        }
        return false
    }

    /// Kích thước tràn RxC của neo (M7 lát 126): đánh giá `.spill` của neo
    /// bằng evaluator tạm, chỉ dùng để mở rộng cạnh phụ thuộc lúc xây đồ thị.
    /// Lúc này `computed` còn rỗng nên neo mà hình tràn phụ thuộc giá trị
    /// của ô công thức khác có thể đo thiếu (cạnh thiếu; giá trị vẫn đúng
    /// vì lúc tính tràn được tính lại tươi — chỉ phát hiện vòng qua tràn
    /// trong góc đó có thể thiếu). Nil = neo không tràn / bị chặn / lỗi /
    /// tràn 1x1 (không vươn khỏi chính neo).
    private func spillExtent(sheet: String, anchor: CellReference) -> (rows: Int, cols: Int)? {
        var ev = FormulaEvaluator(context: Context(engine: self, current: sheet))
        let (_, rows, cols, _) = ev.evaluateWithSpillShape(.spill(.cell(sheet: sheet, ref: anchor)))
        guard let rows, let cols else { return nil }
        return (rows, cols)
    }

    // MARK: Ngữ cảnh cho evaluator

    private struct Context: FormulaContext {
        let engine: FormulaEngine
        let current: String

        var sheetNames: [String] { engine.sheets }
        var currentSheet: String { current }

        var nowSerial: Double {
            ExcelDate.serial(from: engine.clock(), timeZone: engine.timeZone)
        }
        func resolveSheet(_ name: String?) -> String? {
            name == nil ? current : engine.canonicalName(name!)
        }
        func cellValue(sheet: String, ref: CellReference) -> CellValue {
            engine.currentValue(CellAddress(sheet: sheet, ref: ref))
        }
        func definedNameTarget(_ name: String) -> (sheet: String, range: CellRange)? {
            engine.resolveDefinedName(name, currentSheet: current)
        }
        func definedNameExpr(_ name: String) -> FormulaExpr? {
            engine.resolveDefinedNameExpr(name, currentSheet: current)
        }
        /// M7 lát 103: bảng (ListObject) theo tên.
        func table(named name: String) -> SpreadsheetTable? {
            engine.resolveTable(name)
        }
        // M7 lát 102: tên có định rõ sheet — phân giải theo phạm vi chỉ định.
        func definedNameTarget(scopeSheet: String, name: String) -> (sheet: String, range: CellRange)? {
            engine.resolveDefinedName(name, scopeSheet: scopeSheet)
        }
        func definedNameExpr(scopeSheet: String, name: String) -> FormulaExpr? {
            engine.resolveDefinedNameExpr(name, scopeSheet: scopeSheet)
        }
        func rebased(to sheet: String) -> FormulaContext {
            Context(engine: engine, current: sheet)
        }
        func formulaExpr(sheet: String, ref: CellReference) -> FormulaExpr? {
            // Ô thuộc công thức mảng CSE không tràn (M7 lát 37).
            guard engine.arrayMembership[CellAddress(sheet: sheet, ref: ref)] == nil,
                  let f = engine.inputs[sheet]?[ref]?.formula,
                  let expr = try? FormulaParser.parse(f) else { return nil }
            return expr
        }
        func formulaText(sheet: String, ref: CellReference) -> String? {
            // FORMULATEXT trả cả công thức mảng CSE (M7 lát 75): mọi ô trong vùng
            // đều lưu cùng chuỗi công thức gốc, kèm dấu "=" như Excel hiển thị.
            engine.inputs[sheet]?[ref]?.formula.map { "=" + $0 }
        }
        /// Đang tính theo nhu cầu (OFFSET/INDIRECT đọc ô chưa tới lượt) thì vùng có thể chưa có giá trị cuối: không dùng đệm.
        var aggregateCache: FormulaAggregateCache? { engine.demandEvaluating.isEmpty ? engine.aggregateCache : nil }
        var cycleEvents: Int { engine.cycleEvents }
        func usedExtent(sheet: String) -> (maxRow: Int, maxColumn: Int)? { engine.usedExtent(for: sheet) }
        func nonEmptyValues(sheet: String, range: CellRange) -> [CellValue] {
            nonEmptyCells(sheet: sheet, range: range).map(\.1)
        }
        /// M7 lát 125: ô không rỗng kèm vị trí, để `flatten` gộp giá trị tràn
        /// đúng thứ tự hàng/cột.
        /// p9: tìm bằng chỉ mục theo cột thay vì quét mọi ô của sheet — đường thưa cho cột/hàng nguyên.
        func nonEmptyCells(sheet: String, range: CellRange) -> [(CellReference, CellValue)] {
            var refs: [CellReference] = []
            for (column, rows) in engine.columnIndex(for: sheet) where column >= range.start.column && column <= range.end.column {
                var lo = 0, hi = rows.count
                while lo < hi { let mid = (lo + hi) / 2; if rows[mid] < range.start.row { lo = mid + 1 } else { hi = mid } }
                var k = lo
                while k < rows.count, rows[k] <= range.end.row {
                    refs.append(CellReference(column: column, row: rows[k]))
                    k += 1
                }
            }
            var out: [(CellReference, CellValue)] = []
            for ref in refs.sorted() {
                let v = engine.currentValue(CellAddress(sheet: sheet, ref: ref))
                if case .empty = v { continue }
                out.append((ref, v))
            }
            return out
        }
        /// M7 lát 125: ô có công thức thường trong vùng (kể cả ô công thức trả
        /// rỗng — vẫn có thể là neo tràn khi công thức đổi).
        func formulaCells(sheet: String, range: CellRange) -> [CellReference] {
            engine.spillCandidates(for: sheet).filter { range.contains($0) }
        }
        func isRowHidden(sheet: String, row: Int) -> Bool {
            engine.hiddenRows[sheet]?.contains(row) ?? false
        }
        /// M7 lát 111: vùng tràn bị chặn (ô có nội dung / tràn khỏi biên sheet).
        func isSpillBlocked(sheet: String, anchor: CellReference, rows: Int, cols: Int) -> Bool {
            engine.isSpillBlocked(anchor: CellAddress(sheet: sheet, ref: anchor), rows: rows, cols: cols)
        }
    }
}

extension FormulaExpr {
    /// Có chứa toán tử tràn `#` (M7 lát 37) ở bất kỳ đâu trong biểu thức không.
    /// Dùng để phát hiện vòng qua tràn mà pha tính lười không thấy (xem C6).
    var containsSpill: Bool {
        switch self {
        case .spill: return true
        case .unary(_, let e), .percent(let e), .intersect(let e): return e.containsSpill
        case .binary(_, let a, let b), .rangeOp(let a, let b), .spaceIntersect(let a, let b): return a.containsSpill || b.containsSpill
        case .call(_, let args): return args.contains { $0.containsSpill }
        case .apply(let callee, let args): return callee.containsSpill || args.contains { $0.containsSpill }
        case .union(let parts): return parts.contains { $0.containsSpill }
        default: return false
        }
    }
}
