import Foundation

/// Mục đặc tả của tham chiếu có cấu trúc (M7 lát 103): `#All`, `#Data`,
/// `#Headers`, `#Totals`, `#This Row` (hàng của ô công thức).
public enum StructuredRefSection: String, Equatable, Sendable {
    case all, data, headers, totals, thisRow
}

/// Cây cú pháp trừu tượng của công thức.
public indirect enum FormulaExpr: Equatable {
    case number(Double)
    case string(String)
    case bool(Bool)
    case error(String)
    case cell(sheet: String?, ref: CellReference)
    case range(sheet: String?, range: CellRange)
    case name(String)
    /// Tên vùng có định rõ sheet, vd. `Data!Tong` (M7 lát 102): tên cục bộ của
    /// sheet đó trước, tên workbook sau (ngữ nghĩa Excel).
    case qualifiedName(sheet: String, name: String)
    /// Tham chiếu có cấu trúc của bảng (M7 lát 103), vd. `Bang1[Gia]`,
    /// `Bang1[[#Data],[Gia]]`, `Bang1[#All]`, `Bang1[@Gia]`.
    /// `sections` rỗng + `columns` có phần tử không xảy ra (parser mặc định
    /// cột trần về `.data`); `columns` rỗng = toàn bộ (các) mục.
    case structuredRef(table: String, sections: [StructuredRefSection], columns: [String])
    /// Tham chiếu 3D (M7 lát 106), vd. `S1:S3!A1`, `SUM(S1:S3!A1:A2)`: cùng
    /// vùng trên các sheet liên tiếp từ `firstSheet` tới `lastSheet`.
    case range3D(firstSheet: String, lastSheet: String, range: CellRange)
    case unary(String, FormulaExpr)          // "-" hoặc "+"
    case intersect(FormulaExpr) // toán tử giao ngầm "@" (M7 lát 36): ép mảng/vùng về một ô theo vị trí ô công thức
    case spill(FormulaExpr) // toán tử tràn "#" (M7 lát 37): vùng tràn neo tại ô, ví dụ A1#
    case percent(FormulaExpr)
    case binary(String, FormulaExpr, FormulaExpr)
    case call(String, [FormulaExpr])
    /// Hợp nhất tham chiếu "(A1:B2,C3:D4)" (M7 lát 84): danh sách các tham chiếu
    /// ngăn bằng dấu phẩy trong ngoặc đơn; mỗi phần phải là ô/vùng/tên vùng.
    case union([FormulaExpr])
    /// Toán tử vùng ":" giữa hai biểu thức trả tham chiếu (M7 lát 119),
    /// vd. `INDEX(A1:A3,2):INDEX(A1:A3,3)`; tầng engine yêu cầu cả hai
    /// đầu là tham chiếu cùng sheet, kết quả là hộp bao cả hai đầu mút.
    case rangeOp(FormulaExpr, FormulaExpr)
    /// Toán tử giao nhau bằng khoảng trắng (M7 lát 312), vd.
    /// `A1:B2 B2:C3`: giao của hai tham chiếu cùng sheet; không giao nhau
    /// hoặc khác sheet → #NULL!, toán hạng không phải tham chiếu →
    /// #VALUE! ở tầng engine. Độ ưu tiên: `:` > khoảng trắng > `,` >
    /// đơn ngôi (xem `parseIntersection`).
    case spaceIntersect(FormulaExpr, FormulaExpr)
    /// Gọi một giá trị hàm: `LAMBDA(...)(...)`, `f(...)` khi f là biến chứa lambda
    /// (M7 lát 28). Khác `.call` ở chỗ callee là biểu thức, không phải tên hàm.
    case apply(FormulaExpr, [FormulaExpr])
    case empty // tham số bị bỏ trống trong lời gọi hàm, ví dụ SUM(1,,2)
    /// Giá trị trống ĐÃ tính (M7 lát 380): phần tử đệm/rỗng khi nâng mảng
    /// theo từng phần tử (liftScalar) — đánh giá thành giá trị trống như
    /// `.empty` nhưng KHÔNG phải đối số bỏ trống cú pháp, nên các mặc định
    /// "đối số bỏ trống" (par ACCRINTM, factor DDB/VDB, month DB) không áp
    /// dụng; ép số cho 0 như ô trống thật. Parser không sinh case này.
    case emptyValue
    case array([[CellValue]]) // hằng mảng {1,2;3,4}

    /// Mọi tham chiếu ô/vùng xuất hiện trong biểu thức (sheet nil = sheet chứa công thức).
    public var references: [(sheet: String?, range: CellRange)] {
        switch self {
        case .cell(let s, let r): return [(s, CellRange(r, r))]
        case .range(let s, let r): return [(s, r)]
        // M7 lát 106: tham chiếu 3D chỉ liệt kê hai đầu mút ở tầng cú pháp
        // (không biết thứ tự sheet); tầng engine mở rộng đủ khoảng.
        case .range3D(let f, let l, let r): return [(f, r), (l, r)]
        case .union(let parts): return parts.flatMap { $0.references }
        case .rangeOp(let a, let b), .spaceIntersect(let a, let b): return a.references + b.references
        case .unary(_, let e), .percent(let e), .intersect(let e), .spill(let e): return e.references
        case .binary(_, let a, let b): return a.references + b.references
        case .empty, .array: return []
        case .call(_, let args): return args.flatMap { $0.references }
        case .apply(let c, let args): return c.references + args.flatMap { $0.references }
        default: return []
        }
    }

    /// true nếu biểu thức là một tham chiếu (ô/vùng/tên vùng/hợp nhất tham chiếu).
    /// Dùng khi phân tích "(...)" — chỉ hợp nhất tham chiếu mới là hợp lệ (M7 lát 84).
    var isReference: Bool {
        switch self {
        case .cell, .range, .name, .qualifiedName, .union, .structuredRef, .range3D, .rangeOp: return true
        // M7 lát 312: giao của hai tham chiếu là một tham chiếu (nên làm
        // được phần tử hợp nhất — `(A1:B2 B2:C3,D4)` như Excel); giao của
        // hai lời gọi trả tham chiếu/cửa sổ cũng vậy (theo `isUnionableCall`).
        case .spaceIntersect(let a, let b):
            return (a.isReference || a.isUnionableCall) && (b.isReference || b.isUnionableCall)
        // M7 lát 274: toán tử tràn `#` trên một tham chiếu vẫn là tham chiếu
        // (`(S1!A1#,S1!E1#)` hợp lệ như Excel — AREAS = 2, SUM cộng cả hai
        // lưới); `#` sau lời gọi không phải tham chiếu vẫn bị chặn vì
        // inner.isReference == false.
        case .spill(let inner): return inner.isReference
        default: return false
        }
    }

    /// true nếu biểu thức là lời gọi có thể trả tham chiếu (M7 lát 275):
    /// hợp nhất `(A,B)` trong Excel nhận cả lời gọi trả tham chiếu/cửa sổ
    /// (OFFSET/INDEX/INDIRECT hay tên LAMBDA trả cửa sổ) — parser không
    /// biết giá trị trả về nên nhận `.call`/`.apply`, để tầng engine từ
    /// chối khi giá trị không phải tham chiếu (xem `unionValue`).
    var isUnionableCall: Bool {
        switch self {
        case .call, .apply: return true
        default: return false
        }
    }
}

/// Parser đệ quy xuống. Độ ưu tiên (thấp → cao), theo Excel:
/// so sánh < & < + - < * / < ^ (kết hợp trái) < dấu âm/dương đơn ngôi < % hậu tố.
public enum FormulaParser {
    public static func parse(_ formula: String) throws -> FormulaExpr {
        let text = formula.hasPrefix("=") ? String(formula.dropFirst()) : formula
        var p = Parser(tokens: try FormulaTokenizer.tokenize(text))
        guard !p.tokens.isEmpty else { throw FormulaSyntaxError(message: "công thức rỗng", position: 0) }
        let e = try p.parseComparison()
        if p.pos < p.tokens.count {
            throw FormulaSyntaxError(message: "token thừa \(p.tokens[p.pos])", position: p.pos)
        }
        return e
    }

    private struct Parser {
        let tokens: [FormulaToken]
        var pos = 0

        init(tokens: [FormulaToken]) { self.tokens = tokens }

        var peek: FormulaToken? { pos < tokens.count ? tokens[pos] : nil }

        /// Nhãn cột trần kiểu "A" / "$A" / "XFD" -> số cột; nil nếu không phải nhãn cột.
        func columnLabel(_ word: String) -> Int? {
            let w = word.replacingOccurrences(of: "$", with: "")
            guard !w.isEmpty, w.allSatisfy({ $0.isLetter }) else { return nil }
            return CellReference.columnNumber(w.uppercased())
        }

        /// Tại vị trí hiện tại (đang trỏ vào .name) có mẫu "<cột>:<cột>" hay không; nếu có trả hai số cột.
        func wholeColumnPair() -> (Int, Int)? {
            guard pos + 2 < tokens.count,
                  case .name(let a) = tokens[pos], let c1 = columnLabel(a),
                  case .colon = tokens[pos + 1],
                  case .name(let b) = tokens[pos + 2], let c2 = columnLabel(b) else { return nil }
            return (c1, c2)
        }

        /// Số hàng của một token: `.number` nguyên trong giới hạn, hoặc `.name` dạng
        /// "$1" (tokenizer cho `$` đầu hàng thành tên vì `$` mở định danh).
        func rowNumber(_ token: FormulaToken) -> Int? {
            switch token {
            case .number(let d):
                guard d == d.rounded(), (1...Double(CellReference.maxRow)).contains(d) else { return nil }
                return Int(d)
            case .name(let s):
                let digits = s.replacingOccurrences(of: "$", with: "")
                guard !digits.isEmpty, digits.allSatisfy({ $0.isNumber }),
                      let r = Int(digits), (1...CellReference.maxRow).contains(r) else { return nil }
                return r
            default:
                return nil
            }
        }

        /// Tại vị trí hiện tại (đang trỏ vào .number hoặc .name "$<số>") có mẫu
        /// "<hàng>:<hàng>" hay không; nếu có trả hai số hàng.
        func wholeRowPair() -> (Int, Int)? {
            guard pos + 2 < tokens.count,
                  let r1 = rowNumber(tokens[pos]),
                  case .colon = tokens[pos + 1],
                  let r2 = rowNumber(tokens[pos + 2]) else { return nil }
            return (r1, r2)
        }

        static func columnRange(_ c1: Int, _ c2: Int) -> CellRange {
            CellRange(CellReference(column: c1, row: 1), CellReference(column: c2, row: CellReference.maxRow))
        }

        static func rowRange(_ r1: Int, _ r2: Int) -> CellRange {
            CellRange(CellReference(column: 1, row: r1), CellReference(column: CellReference.maxColumn, row: r2))
        }

        mutating func matchOp(_ ops: [String]) -> String? {
            if case .op(let o)? = peek, ops.contains(o) { pos += 1; return o }
            return nil
        }

        mutating func parseComparison() throws -> FormulaExpr {
            var l = try parseConcat()
            while let o = matchOp(["=", "<>", "<=", ">=", "<", ">"]) { l = .binary(o, l, try parseConcat()) }
            return l
        }
        mutating func parseConcat() throws -> FormulaExpr {
            var l = try parseAdditive()
            while let o = matchOp(["&"]) { l = .binary(o, l, try parseAdditive()) }
            return l
        }
        mutating func parseAdditive() throws -> FormulaExpr {
            var l = try parseMultiplicative()
            while let o = matchOp(["+", "-"]) { l = .binary(o, l, try parseMultiplicative()) }
            return l
        }
        mutating func parseMultiplicative() throws -> FormulaExpr {
            var l = try parsePower()
            while let o = matchOp(["*", "/"]) { l = .binary(o, l, try parsePower()) }
            return l
        }
        mutating func parsePower() throws -> FormulaExpr {
            var l = try parseUnary()
            while let o = matchOp(["^"]) { l = .binary(o, l, try parseUnary()) }
            return l
        }
        mutating func parseUnary() throws -> FormulaExpr {
            if let o = matchOp(["-", "+"]) { return .unary(o, try parseUnary()) }
            if case .at? = peek { pos += 1; return .intersect(try parseUnary()) }
            return try parseIntersection()
        }
        /// Toán tử giao nhau bằng khoảng trắng (M7 lát 312): `:` (trong
        /// `parsePostfix`) chặt hơn giao, giao chặt hơn đơn ngôi (chuỗi
        /// gọi: parsePower → parseUnary → parseIntersection →
        /// parsePostfix) — `-A1 B1` = `-(A1 B1)`, `A1 B1^2` = `(A1 B1)^2`
        /// như Excel. Kết hợp trái: `A B C` = `(A B) C`.
        mutating func parseIntersection() throws -> FormulaExpr {
            var e = try parsePostfix()
            while case .space? = peek {
                pos += 1
                e = .spaceIntersect(e, try parsePostfix())
            }
            return e
        }
        mutating func parsePostfix() throws -> FormulaExpr {
            var e = try parsePrimary()
            while true {
                // Tham chiếu có cấu trúc (M7 lát 103): `Bang1[Gia]`,
                // `Bang1[[#Data],[Gia]]` — hậu tố ngay sau tên bảng (tên bảng
                // trông như ô, vd. "Bang1" = cột BANG hàng 1, cũng nhận).
                if case .lbracket? = peek {
                    e = try parseStructuredRef(tableExpr: e)
                    continue
                }
                // Toán tử tràn "#" (M7 lát 37): hậu tố chặt nhất, chỉ sau tham chiếu.
                if case .spill? = peek { pos += 1; e = .spill(e); continue }
                if case .percent? = peek { pos += 1; e = .percent(e); continue }
                // Gọi giá trị hàm: `LAMBDA(...)(...)`, `(expr)(...)` (M7 lát 28).
                if case .lparen? = peek {
                    pos += 1
                    e = .apply(e, try parseArgList())
                    continue
                }
                break
            }
            // Toán tử vùng ":" (M7 lát 119): `INDEX(...):INDEX(...)` — hai
            // đầu là biểu thức trả tham chiếu. `A1:B2`, `A:A`, `1:2`,
            // `S1:S3!A1` đã được `parsePrimary`/`finishRef` tiêu thụ trước
            // nên `:` còn lại ở đây luôn là toán tử vùng giữa hai biểu thức.
            // Lặp để `A:B:C` thành vùng lồng; đầu mút không phải tham chiếu
            // → #VALUE! ở tầng engine.
            while case .colon? = peek {
                pos += 1
                e = .rangeOp(e, try parsePostfix())
            }
            return e
        }

        /// Tham chiếu có cấu trúc sau tên bảng; `pos` đang trỏ vào `[` ngoài.
        /// Mỗi nhóm trong ngoặc là một mục đặc tả (`#Data`, `#Headers`,
        /// `#Totals`, `#All`, `#This Row`), một cột (`Gia`), hoặc `@Gia`
        /// (viết tắt của `#This Row`); nhóm có thể trần (`[Gia]`) hoặc
        /// bọc trong ngoặc riêng (`[[#Data],[Gia]]`).
        mutating func parseStructuredRef(tableExpr: FormulaExpr) throws -> FormulaExpr {
            let table: String
            switch tableExpr {
            case .name(let n): table = n
            // Tên bảng trông như ô ("Bang1" = cột BANG hàng 1) nên tokenizer
            // xếp thành .cell; sheet đi kèm (nếu có) bị bỏ qua vì tên bảng
            // là duy nhất trong workbook — Excel cũng không nhận `Sheet!Bang[Col]`.
            case .cell(_, let ref): table = ref.a1
            default:
                throw FormulaSyntaxError(message: "tham chiếu có cấu trúc phải theo sau tên bảng", position: pos)
            }
            pos += 1 // "[" ngoài
            var groups: [String] = []
            while true {
                let group: String
                if case .lbracket? = peek {
                    pos += 1
                    group = try collectBracketText()
                } else {
                    group = try collectBareGroupText()
                }
                // M7 lát 396: khoảng cột `[[Gia]:[SL]]` (Excel) — hai
                // nhóm cột nối bằng `:` thành một khoảng cột liên tục;
                // lưu dạng "Gia:SL" để `ranges` mở thành dải cột.
                if case .colon? = peek {
                    pos += 1
                    guard case .lbracket? = peek else {
                        throw FormulaSyntaxError(message: "khoảng cột trong tham chiếu có cấu trúc phải dạng [Cột1]:[Cột2]", position: pos)
                    }
                    pos += 1
                    let endGroup = try collectBracketText()
                    guard !group.hasPrefix("#"), !group.hasPrefix("@"),
                          !endGroup.hasPrefix("#"), !endGroup.hasPrefix("@") else {
                        throw FormulaSyntaxError(message: "khoảng cột trong tham chiếu có cấu trúc chỉ nối hai cột", position: pos)
                    }
                    groups.append("\(group):\(endGroup)")
                } else {
                    groups.append(group)
                }
                if case .comma? = peek { pos += 1; continue }
                if case .rbracket? = peek { pos += 1; break }
                throw FormulaSyntaxError(message: "thiếu ']' hoặc ',' trong tham chiếu có cấu trúc", position: pos)
            }
            var sections: [StructuredRefSection] = []
            var columns: [String] = []
            for g in groups {
                let up = g.uppercased()
                switch up {
                case "#ALL": appendSection(.all, &sections)
                case "#DATA": appendSection(.data, &sections)
                case "#HEADERS": appendSection(.headers, &sections)
                case "#TOTALS": appendSection(.totals, &sections)
                case "#THIS ROW": appendSection(.thisRow, &sections)
                default:
                    if g.hasPrefix("@") {
                        let col = String(g.dropFirst())
                        guard !col.isEmpty else {
                            throw FormulaSyntaxError(message: "'@' trong tham chiếu có cấu trúc thiếu tên cột", position: pos)
                        }
                        appendSection(.thisRow, &sections)
                        appendColumn(col, &columns)
                    } else if g.hasPrefix("#") {
                        throw FormulaSyntaxError(message: "mục không hợp lệ trong tham chiếu có cấu trúc: \(g)", position: pos)
                    } else {
                        appendColumn(g, &columns)
                    }
                }
            }
            guard !sections.isEmpty || !columns.isEmpty else {
                throw FormulaSyntaxError(message: "tham chiếu có cấu trúc rỗng", position: pos)
            }
            if sections.contains(.thisRow) {
                guard sections.count == 1, columns.count == 1 else {
                    throw FormulaSyntaxError(message: "'#This Row' chỉ đi cùng một cột", position: pos)
                }
            }
            if sections.isEmpty { sections = [.data] } // cột trần = vùng dữ liệu của cột
            return .structuredRef(table: table, sections: sections, columns: columns)
        }

        private func appendSection(_ s: StructuredRefSection, _ list: inout [StructuredRefSection]) {
            if !list.contains(s) { list.append(s) }
        }

        private func appendColumn(_ c: String, _ list: inout [String]) {
            if !list.contains(where: { $0.caseInsensitiveCompare(c) == .orderedSame }) { list.append(c) }
        }

        /// Chữ của một token trong ngoặc vuông, để nối thành tên cột/mục.
        /// Tên cột có thể là ô (`A1`), số (`2024`), logic (`TRUE`).
        private func bracketTokenText(_ tok: FormulaToken) throws -> String {
            switch tok {
            case .name(let s), .cell(let s): return s
            case .bool(let b): return b ? "TRUE" : "FALSE"
            case .number(let d):
                if d == d.rounded(), abs(d) < 1e15 { return String(Int(d)) }
                return String(d)
            case .string(let s): return s
            case .at: return "@"
            case .op(let o): return o
            default:
                throw FormulaSyntaxError(message: "token không hợp lệ trong ngoặc vuông: \(tok)", position: pos)
            }
        }

        /// Nối các token trong một nhóm thành một chuỗi: từ kề nhau nối bằng
        /// khoảng trắng (`#This Row`, `Gia Ban`); toán tử nối sát (`Gia-Ban`).
        private func joinBracketTokens(_ toks: [FormulaToken]) throws -> String {
            var out = ""
            var prevWord = false
            for t in toks {
                let s = try bracketTokenText(t)
                let isWord: Bool
                switch t {
                case .name, .cell, .bool, .number, .string: isWord = true
                default: isWord = false
                }
                if !out.isEmpty, isWord, prevWord { out += " " }
                out += s
                prevWord = isWord
            }
            return out
        }

        /// Nội dung một nhóm bọc ngoặc riêng `[...]`: tiêu thụ tới `]` tương ứng.
        mutating func collectBracketText() throws -> String {
            var toks: [FormulaToken] = []
            while true {
                guard let t = peek else {
                    throw FormulaSyntaxError(message: "nhóm trong tham chiếu có cấu trúc chưa đóng", position: pos)
                }
                if case .rbracket = t { pos += 1; break }
                if case .lbracket = t {
                    throw FormulaSyntaxError(message: "'[' lồng nhau trong tham chiếu có cấu trúc", position: pos)
                }
                toks.append(t); pos += 1
            }
            guard !toks.isEmpty else {
                throw FormulaSyntaxError(message: "nhóm rỗng trong tham chiếu có cấu trúc", position: pos)
            }
            return try joinBracketTokens(toks)
        }

        /// Nội dung một nhóm trần: tiêu thụ tới `,` hoặc `]` ngoài.
        mutating func collectBareGroupText() throws -> String {
            var toks: [FormulaToken] = []
            while true {
                guard let t = peek else {
                    throw FormulaSyntaxError(message: "tham chiếu có cấu trúc chưa đóng", position: pos)
                }
                if case .comma = t { break }
                if case .rbracket = t { break }
                toks.append(t); pos += 1
            }
            guard !toks.isEmpty else {
                throw FormulaSyntaxError(message: "nhóm rỗng trong tham chiếu có cấu trúc", position: pos)
            }
            return try joinBracketTokens(toks)
        }

        /// Danh sách đối số sau "(" đã tiêu thụ; dùng chung cho `.function` và gọi hậu tố.
        mutating func parseArgList() throws -> [FormulaExpr] {
            var args: [FormulaExpr] = []
            if case .rparen? = peek { pos += 1; return args }
            while true {
                if case .comma? = peek { args.append(.empty); pos += 1; continue }
                if case .rparen? = peek { args.append(.empty); pos += 1; break }
                args.append(try parseComparison())
                if case .comma? = peek { pos += 1; continue }
                if case .rparen? = peek { pos += 1; break }
                throw FormulaSyntaxError(message: "thiếu ')' hoặc ','", position: pos)
            }
            return args
        }

        mutating func parsePrimary() throws -> FormulaExpr {
            guard let t = peek else { throw FormulaSyntaxError(message: "thiếu toán hạng", position: pos) }
            switch t {
            case .number:
                if let (r1, r2) = wholeRowPair() { pos += 3; return .range(sheet: nil, range: Parser.rowRange(r1, r2)) }
                if case .number(let d)? = peek { pos += 1; return .number(d) }
                throw FormulaSyntaxError(message: "token số không hợp lệ", position: pos)
            case .lbracket:
                // M7 lát 403: tham số tùy chọn của LAMBDA viết `[y]`
                // (Excel) — nhận dạng tên trong ngoặc vuông đứng riêng
                // thành `.name("[y]")` để lambdaCall đánh dấu tùy
                // chọn; ngoài vị trí tham số, tên này không tra được
                // nên vẫn ra #NAME? như trước.
                pos += 1
                guard case .name(let n)? = peek else {
                    throw FormulaSyntaxError(message: "thiếu tên trong ngoặc vuông", position: pos)
                }
                pos += 1
                guard case .rbracket? = peek else {
                    throw FormulaSyntaxError(message: "thiếu ']' sau tên trong ngoặc vuông", position: pos)
                }
                pos += 1
                return .name("[\(n)]")
            case .string(let s): pos += 1; return .string(s)
            case .bool(let b): pos += 1; return .bool(b)
            case .error(let e): pos += 1; return .error(e)
            case .name(let n):
                if let (c1, c2) = wholeColumnPair() { pos += 3; return .range(sheet: nil, range: Parser.columnRange(c1, c2)) }
                if let (r1, r2) = wholeRowPair() { pos += 3; return .range(sheet: nil, range: Parser.rowRange(r1, r2)) }
                // M7 lát 106: tham chiếu 3D `Data:S3!A1` — tên sheet không
                // giống ô + ":" + sheet thứ hai.
                if pos + 2 < tokens.count,
                   case .colon = tokens[pos + 1],
                   case .sheet(let b) = tokens[pos + 2] {
                    pos += 3
                    return try parse3DRef(firstSheet: n, lastSheet: b)
                }
                pos += 1; return .name(n)
            case .lbrace:
                pos += 1
                var rows: [[CellValue]] = []
                var row: [CellValue] = []
                while true {
                    row.append(try parseConstant())
                    if case .comma? = peek { pos += 1; continue }
                    if case .semicolon? = peek { pos += 1; rows.append(row); row = []; continue }
                    if case .rbrace? = peek {
                        pos += 1; rows.append(row)
                        guard rows.allSatisfy({ $0.count == rows[0].count }) else {
                            throw FormulaSyntaxError(message: "hằng mảng không chữ nhật", position: pos)
                        }
                        return .array(rows)
                    }
                    throw FormulaSyntaxError(message: "thiếu '}' trong hằng mảng", position: pos)
                }
            case .lparen:
                pos += 1
                let first = try parseComparison()
                // Hợp nhất tham chiếu "(A1:B2,C3:D4)" (M7 lát 84): dấu phẩy trong
                // ngoặc đơn ngăn các tham chiếu, khác dấu phẩy ngăn đối số của hàm.
                // Chỉ các phần đều là tham chiếu mới hợp lệ; "(1,2)" hay "(A1>1,B2)"
                // là lỗi cú pháp như Excel. Một phần tử duy nhất vẫn là nhóm thường.
                // M7 lát 275: lời gọi trả tham chiếu/cửa sổ cũng hợp lệ (OFFSET/
                // INDEX/INDIRECT hay tên LAMBDA trả cửa sổ) — parser nhận
                // `.call`/`.apply`, tầng engine kiểm giá trị trả về (xem
                // `unionValue`): lời gọi trả giá trị → #NAME? (khóa lát 84),
                // trả mảng giá trị → #VALUE! như Excel.
                if case .comma? = peek {
                    var parts = [first]
                    while case .comma? = peek {
                        pos += 1
                        parts.append(try parseComparison())
                    }
                    guard case .rparen? = peek else {
                        throw FormulaSyntaxError(message: "thiếu ')' sau hợp nhất", position: pos)
                    }
                    pos += 1
                    guard parts.allSatisfy({ $0.isReference || $0.isUnionableCall }) else {
                        throw FormulaSyntaxError(message: "hợp nhất chỉ nhận tham chiếu", position: pos)
                    }
                    return .union(parts)
                }
                guard case .rparen? = peek else { throw FormulaSyntaxError(message: "thiếu ')'", position: pos) }
                pos += 1
                return first
            case .function(let name):
                pos += 1
                pos += 1 // "(" do tokenizer đảm bảo
                return .call(name, try parseArgList())
            case .sheet(let sh):
                pos += 1
                // M7 lát 106: cả cụm 3D trong một cặp nháy `'S1:S3'!A1` (dạng
                // Excel tự sinh) — tokenizer cho một token .sheet duy nhất.
                // Dấu ":" không hợp lệ trong tên sheet Excel nên không lẫn.
                if sh.contains(":") {
                    let parts = sh.split(separator: ":", maxSplits: 1).map(String.init)
                    guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else {
                        throw FormulaSyntaxError(message: "tham chiếu 3D không hợp lệ", position: pos)
                    }
                    // M7 lát 139: dạng nháy của tên làm neo tràn 3D
                    // `'S1:S3'!Tong#` — `.range3D` không mang được tên nên
                    // dựng đúng dạng như không nháy (`.rangeOp(.cell(S1),
                    // .spill(S3!Tong))`, lát 124/134); `#` gắn vào tên
                    // phải, như `finishRef` làm với ô phải. Không `#` thì
                    // vẫn đi `parse3DRef` như cũ (lỗi "thiếu ô sau tham
                    // chiếu 3D"). Sheet đầu phải đọc được như ô (S1, S2...)
                    // như dạng không nháy — tên sheet dài hơn vẫn là việc sau.
                    // M7 lát 142: sheet đầu tên dài (`'My Sheet:S3'!Tong#`)
                    // không phải CellReference nên không nhét được vào
                    // `.cell` như dạng ngắn; mang tên sheet trong trường
                    // `sheet` của ô trái (ô A1 giả — tầng tính chỉ dùng
                    // tên sheet, bỏ qua ô).
                    if case .name(let n)? = peek,
                       pos + 1 < tokens.count, tokens[pos + 1] == .spill {
                        pos += 2 // tên + `#`
                        if let firstCell = CellReference(parts[0]) {
                            return .rangeOp(.cell(sheet: nil, ref: firstCell),
                                            .spill(.qualifiedName(sheet: parts[1], name: n)))
                        }
                        return .rangeOp(.cell(sheet: parts[0], ref: CellReference(column: 1, row: 1)),
                                        .spill(.qualifiedName(sheet: parts[1], name: n)))
                    }
                    return try parse3DRef(firstSheet: parts[0], lastSheet: parts[1])
                }
                if let (c1, c2) = wholeColumnPair() { pos += 3; return .range(sheet: sh, range: Parser.columnRange(c1, c2)) }
                if let (r1, r2) = wholeRowPair() { pos += 3; return .range(sheet: sh, range: Parser.rowRange(r1, r2)) }
                // M7 lát 102: tên vùng có định rõ sheet — `Data!Tong`, kể cả tên
                // hằng/công thức/lambda (`Data!TyLe`, `Data!Gap2(...)` qua .apply).
                if case .name(let n)? = peek { pos += 1; return .qualifiedName(sheet: sh, name: n) }
                // Tên lambda có định rõ sheet mà được gọi: tokenizer đã xếp
                // `Gap2(` thành .function (như mọi lời gọi hàm), nên nhận dạng
                // ở đây và dịch thành .apply trên tên có định rõ sheet.
                if case .function(let n)? = peek {
                    pos += 1
                    pos += 1 // "(" do tokenizer đảm bảo
                    return .apply(.qualifiedName(sheet: sh, name: n), try parseArgList())
                }
                guard case .cell(let text)? = peek, let a = CellReference(text) else {
                    throw FormulaSyntaxError(message: "thiếu ô sau tên sheet", position: pos)
                }
                pos += 1
                return try finishRef(sheet: sh, first: a)
            case .cell(let text):
                // M7 lát 106: tham chiếu 3D `S1:S3!A1` — token đầu giống ô
                // (tokenizer xếp `S1` thành .cell) + ":" + sheet thứ hai.
                // M7 lát 124: nhưng `#` sau ô cuối thì `:` là toán tử vùng
                // (`D5:Data!D1#` = `D5:(Data!D1#)` như Excel — `#` gắn chặt
                // hơn `:`); đi nhánh 3D sẽ thành `.spill(.range3D(...))` →
                // #VALUE!. Không `#` thì vẫn 3D như cũ.
                let spillAfter3D = pos + 4 < tokens.count && tokens[pos + 4] == .spill
                if pos + 2 < tokens.count,
                   case .colon = tokens[pos + 1],
                   case .sheet(let b) = tokens[pos + 2],
                   !spillAfter3D {
                    pos += 3
                    return try parse3DRef(firstSheet: text, lastSheet: b)
                }
                pos += 1
                guard let a = CellReference(text) else { throw FormulaSyntaxError(message: "ô không hợp lệ", position: pos) }
                return try finishRef(sheet: nil, first: a)
            default:
                throw FormulaSyntaxError(message: "token không mong đợi \(t)", position: pos)
            }
        }

        /// Một phần tử của hằng mảng: chỉ hằng số (số có dấu, chuỗi, logic, lỗi).
        mutating func parseConstant() throws -> CellValue {
            if case .op(let o)? = peek, o == "-" || o == "+" {
                pos += 1
                guard case .number(let d)? = peek else {
                    throw FormulaSyntaxError(message: "sau dấu trong hằng mảng phải là số", position: pos)
                }
                pos += 1
                return .number(o == "-" ? -d : d)
            }
            guard let tk = peek else { throw FormulaSyntaxError(message: "hằng mảng cụt", position: pos) }
            switch tk {
            case .number(let d): pos += 1; return .number(d)
            case .string(let s): pos += 1; return .string(s)
            case .bool(let b): pos += 1; return .bool(b)
            case .error(let e): pos += 1; return .error(e)
            default: throw FormulaSyntaxError(message: "hằng mảng chỉ chứa hằng số", position: pos)
            }
        }

        mutating func finishRef(sheet: String?, first: CellReference) throws -> FormulaExpr {
            guard case .colon? = peek else { return .cell(sheet: sheet, ref: first) }
            pos += 1
            if case .cell(let text)? = peek, let b = CellReference(text) {
                // M7 lát 124: ô phải theo sau là `#` → không gộp thành
                // `.range` (`#` gắn chặt hơn `:`: `D5:D1#` = `D5:(D1#)` như
                // Excel; gộp trước rồi gắn `#` lên cả vùng cho
                // `.spill(.range(...))` → #VALUE!). Rơi xuống nhánh `.rangeOp`
                // để `parsePostfix` gắn `#` vào đúng ô phải.
                if pos + 1 < tokens.count, tokens[pos + 1] == .spill {
                    return .rangeOp(.cell(sheet: sheet, ref: first), try parsePostfix())
                }
                pos += 1
                return .range(sheet: sheet, range: CellRange(first, b))
            }
            // M7 lát 119: đầu phải của `:` là biểu thức (vd. `A1:INDEX(...)`)
            // thì dựng toán tử vùng; đầu phải không phải tham chiếu thì
            // #VALUE! ở tầng engine (số nguyên làm đầu mút = cả hàng đó).
            return .rangeOp(.cell(sheet: sheet, ref: first), try parsePostfix())
        }

        /// Tham chiếu 3D sau khi đã tiêu thụ hai tên sheet; `pos` đang trỏ vào
        /// ô/vùng bắt đầu (ô đơn, vùng A1:B2, cột nguyên A:A, hàng nguyên 1:1).
        mutating func parse3DRef(firstSheet: String, lastSheet: String) throws -> FormulaExpr {
            if let (c1, c2) = wholeColumnPair() {
                pos += 3
                return .range3D(firstSheet: firstSheet, lastSheet: lastSheet, range: Parser.columnRange(c1, c2))
            }
            if let (r1, r2) = wholeRowPair() {
                pos += 3
                return .range3D(firstSheet: firstSheet, lastSheet: lastSheet, range: Parser.rowRange(r1, r2))
            }
            guard case .cell(let text)? = peek, let a = CellReference(text) else {
                throw FormulaSyntaxError(message: "thiếu ô sau tham chiếu 3D", position: pos)
            }
            pos += 1
            guard case .colon? = peek else {
                return .range3D(firstSheet: firstSheet, lastSheet: lastSheet, range: CellRange(a, a))
            }
            // M7 lát 229: `S1:S3!B5:INDEX(...)` — `:` sau vùng 3D là
            // toán tử vùng, không phải phần của vùng 3D (ô cuối phải là
            // ô thì mới là vùng 3D `A1:B2`). Trả vùng 3D mà KHÔNG tiêu
            // thụ `:` để vòng `:` ở `parsePostfix` dựng
            // `.rangeOp(range3D, <biểu thức>)`; đầu phải không phải ô
            // mà là `)`/`,`/hết công thức thì vòng `:` báo lỗi cú pháp
            // như trước (vẫn #NAME! ở tầng engine).
            guard pos + 1 < tokens.count,
                  case .cell(let text2) = tokens[pos + 1], let b = CellReference(text2) else {
                return .range3D(firstSheet: firstSheet, lastSheet: lastSheet, range: CellRange(a, a))
            }
            pos += 2
            return .range3D(firstSheet: firstSheet, lastSheet: lastSheet, range: CellRange(a, b))
        }
    }
}
