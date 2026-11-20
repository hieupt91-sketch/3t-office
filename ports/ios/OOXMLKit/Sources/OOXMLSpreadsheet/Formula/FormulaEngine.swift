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
                guard let idx = columns.firstIndex(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else {
                    return nil
                }
                colSpans.append((ref.start.column + idx, ref.start.column + idx))
            }
        }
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
                    guard headerRowCount > 0 else { continue }
                    add(rowStart: ref.start.row, rowEnd: ref.start.row + headerRowCount - 1,
                        colStart: cs, colEnd: ce)
                case .totals:
                    guard totalsRowCount > 0 else { continue }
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
    private var inputs: [String: [CellReference: FormulaCellInput]] = [:]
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
    /// Nút công thức của lần `recalculate()` đang chạy (M7 lát 172): chỉ
    /// có trong lúc tính, để `currentValue` đánh giá theo yêu cầu một ô công
    /// thức chưa tính khi đo extent tràn (dựng cạnh phụ thuộc) hoặc khi đọc
    /// tràn giữa lượt; ngoài lúc tính thì nil và `currentValue` giữ hành vi
    /// cũ (ô công thức chưa tính → `.empty`).
    private var activeNodes: [CellAddress: Node]?
    /// Chặn vòng khi đánh giá theo yêu cầu (M7 lát 172): ô đang được tính
    /// trong chuỗi demand mà đọc lại chính nó → trả `.empty` như khi chưa
    /// tính; vòng vẫn bị ghi `#REF!` ở cuối `recalculate()` như thường.
    private var demandEvaluating: Set<CellAddress> = []
    private var arrayMembership: [CellAddress: CellRange] = [:] // ô -> vùng công thức mảng của nó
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
            // M7 lát 172: ô công thức chưa tính trong lần recalculate() đang
            // chạy — đánh giá theo yêu cầu rồi ghi nhớ vào computed (lần đọc
            // sau khỏi tính lại). Vòng lặp topo tính lại ô đó ở lượt của nó
            // và ghi đè giá trị này, nên chỉ những ô không bao giờ tới lượt
            // (nằm trong vòng) mới giữ giá trị demand — và chúng bị ghi
            // #REF! ở cuối recalculate() như thường.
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

    // MARK: Tính lại

    private struct Node {
        var expr: FormulaExpr?
        var syntaxError: Bool
        var deps: Set<CellAddress> = []   // các ô công thức mà nó phụ thuộc
    }

    /// Tính lại toàn bộ theo thứ tự topo (thuật toán Kahn).
    @discardableResult
    public func recalculate() -> [CellAddress: CellValue] {
        computed.removeAll()
        spillIndex.removeAll() // M7 lát 127: xây lại ở cuối lượt tính.
        spillAnchorByCell.removeAll() // M7 lát 173: xây lại cùng chỉ mục tràn.
        spillBlocked.removeAll() // M7 lát 132: ghi lại ở evaluate() khi neo bị chặn.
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
        for (addr, node) in nodes {
            guard let e = node.expr else { continue }
            var deps: Set<CellAddress> = []
            for (shName, range) in expandedReferences(e, currentSheet: addr.sheet, bound: [], anchorRow: addr.ref.row) {
                guard let sh = shName == nil ? addr.sheet : canonicalName(shName!) else { continue }
                let candidates = formulaCells[sh] ?? []
                for c in candidates where range.contains(c) { deps.insert(CellAddress(sheet: sh, ref: c)) }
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
        }

        var indegree: [CellAddress: Int] = [:]
        var dependents: [CellAddress: [CellAddress]] = [:]
        for (addr, node) in nodes {
            indegree[addr] = node.deps.count
            for d in node.deps { dependents[d, default: []].append(addr) }
        }
        // Thứ tự khởi đầu tất định.
        func less(_ a: CellAddress, _ b: CellAddress) -> Bool {
            let ia = sheetNames.firstIndex(of: a.sheet) ?? 0, ib = sheetNames.firstIndex(of: b.sheet) ?? 0
            return ia != ib ? ia < ib : a.ref < b.ref
        }
        var queue = nodes.keys.filter { indegree[$0] == 0 }.sorted(by: less)
        var head = 0
        // M7 lát 127: lưới tràn của từng neo (để xây chỉ mục tràn sau vòng tính).
        var spillGrids: [CellAddress: [[CellValue]]] = [:]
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
            queue.append(contentsOf: next.sorted(by: less))
        }

        // Còn lại = nằm trong vòng hoặc phụ thuộc vào vòng.
        // M7 lát 172: tiêu chí là "vòng lặp topo chưa từng tính", không phải
        // "computed còn rỗng" — một ô có thể đã có giá trị demand (đánh giá
        // theo yêu cầu khi đo extent tràn) mà vẫn nằm trong vòng thì vẫn phải
        // bị ghi #REF! ở đây.
        let evaluated = Set(evaluationOrder)
        let remaining = nodes.keys.filter { !evaluated.contains($0) }.sorted(by: less)
        let remainingSet = Set(remaining)
        for a in remaining {
            computed[a] = .error(FormulaErrors.ref)
            if reaches(a, from: a, nodes: nodes, within: remainingSet) { circularCells.append(a) }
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
        case .binary(_, let a, let b):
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
    private func reaches(_ target: CellAddress, from start: CellAddress, nodes: [CellAddress: Node], within set: Set<CellAddress>) -> Bool {
        var stack = Array(nodes[start]!.deps.filter { set.contains($0) })
        var seen = Set<CellAddress>()
        while let n = stack.popLast() {
            if n == target { return true }
            if !seen.insert(n).inserted { continue }
            stack.append(contentsOf: nodes[n]!.deps.filter { set.contains($0) })
        }
        return false
    }

    private func evaluate(_ addr: CellAddress, node: Node) -> (value: CellValue, spillGrid: [[CellValue]]?) {
        guard let expr = node.expr else { return (.error(FormulaErrors.name), nil) }
        var ev = FormulaEvaluator(context: Context(engine: self, current: addr.sheet))
        ev.intersectAnchor = addr.ref // M7 lát 36: toán tử "@" dùng vị trí ô công thức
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
        for r in anchor.ref.row...endRow {
            for c in anchor.ref.column...endCol {
                if r == anchor.ref.row, c == anchor.ref.column { continue }
                guard let cell = cells[CellReference(column: c, row: r)] else { continue }
                if cell.formula != nil { return true }
                if case .empty = cell.value { continue }
                return true
            }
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
        func nonEmptyValues(sheet: String, range: CellRange) -> [CellValue] {
            nonEmptyCells(sheet: sheet, range: range).map { $0.1 }
        }
        /// M7 lát 125: ô không rỗng kèm vị trí, để `flatten` gộp giá trị tràn
        /// đúng thứ tự hàng/cột.
        func nonEmptyCells(sheet: String, range: CellRange) -> [(CellReference, CellValue)] {
            let cells = engine.inputs[sheet] ?? [:]
            var out: [(CellReference, CellValue)] = []
            for ref in cells.keys.filter({ range.contains($0) }).sorted() {
                let v = engine.currentValue(CellAddress(sheet: sheet, ref: ref))
                if case .empty = v { continue }
                out.append((ref, v))
            }
            return out
        }
        /// M7 lát 125: ô có công thức thường trong vùng (kể cả ô công thức trả
        /// rỗng — vẫn có thể là neo tràn khi công thức đổi).
        func formulaCells(sheet: String, range: CellRange) -> [CellReference] {
            let cells = engine.inputs[sheet] ?? [:]
            return cells.keys.filter { range.contains($0) && cells[$0]?.formula != nil }.sorted()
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
