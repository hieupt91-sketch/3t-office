import Foundation

/// Lỗi cú pháp công thức (tokenizer/parser).
public struct FormulaSyntaxError: Error, Equatable, CustomStringConvertible {
    public let message: String
    public let position: Int
    public var description: String { "Lỗi cú pháp công thức tại \(position): \(message)" }
}

public enum FormulaToken: Equatable {
    case number(Double)
    case string(String)
    case bool(Bool)
    case error(String)        // #DIV/0! ...
    case cell(String)         // A1, $A$1 (nguyên văn)
    case sheet(String)        // tiền tố sheet đã bỏ nháy và "!"
    case name(String)         // tên định nghĩa (chưa hỗ trợ giải)
    case function(String)     // tên hàm (viết hoa), đứng trước "("
    case op(String)           // + - * / ^ & = <> < > <= >=
    case percent
    case at // toán tử giao ngầm "@" (M7 lát 36)
    case spill // toán tử tràn "#" (M7 lát 37): A1# = toàn bộ vùng tràn neo tại A1
    /// Toán tử giao nhau bằng khoảng trắng (M7 lát 312): `A1:B2 B2:C3` —
    /// chỉ phát khi khoảng trắng nằm giữa hai toán hạng (xem `tokenize`).
    case space
    case lparen, rparen, comma, colon, lbrace, rbrace, semicolon
    /// Ngoặc vuông của tham chiếu có cấu trúc (M7 lát 103): `Bang1[Gia]`,
    /// `Bang1[[#Data],[Gia]]`, `Bang1[@Gia]`.
    case lbracket, rbracket
}

/// Cắt chuỗi công thức (không gồm "=" đầu) thành token.
public enum FormulaTokenizer {
    static let errorLiterals = ["#NULL!", "#DIV/0!", "#VALUE!", "#REF!", "#NAME?", "#NUM!", "#N/A"]

    /// Tên hàm chuẩn (viết hoa, bỏ tiền tố lưu trữ). Trong tệp, Excel ghi hàm ra đời sau bản 2007 kèm tiền
    /// tố `_xlfn.` (vd. `_xlfn.STDEV.S`, `_xlfn.IFS`), hàm mảng động kèm `_xlfn._xlws.` (vd. `_xlfn._xlws.FILTER`).
    /// Tiền tố chỉ là quy ước lưu trữ, không thuộc tên hàm.
    static func canonicalFunctionName(_ raw: String) -> String {
        var name = raw.uppercased()
        for prefix in ["_XLFN.", "_XLWS."] {
            while name.hasPrefix(prefix) { name = String(name.dropFirst(prefix.count)) }
        }
        return name
    }

    public static func tokenize(_ text: String) throws -> [FormulaToken] {
        // M7 lát 82: quét theo unicodeScalars thay vì grapheme cluster
        // (Character). Trước đây '"' + dấu kết hợp (vd. U+FF9E) gộp thành một
        // Character nên LEN("ﾞ") không thấy dấu '"' mở chuỗi → #NAME?.
        // isIdentPart vẫn nhận dấu kết hợp (Mn/Mc/Me) để tên có dấu tách
        // (vd. sheet "Dữ" dạng decomposed) quét như một từ như trước.
        let s = Array(text.unicodeScalars)
        var i = 0
        var out: [FormulaToken] = []
        /// Độ sâu ngoặc vuông (M7 lát 103): trong `[...]` thì `#Data`,
        /// `#This Row` là mục đặc tả của tham chiếu có cấu trúc, không phải
        /// hằng lỗi hay toán tử tràn.
        var bracketDepth = 0

        func textOf(_ scalars: ArraySlice<Unicode.Scalar>) -> String {
            String(scalars.map { Character($0) })
        }
        func isDigit(_ c: Unicode.Scalar) -> Bool { c.isASCII && c.value >= 48 && c.value <= 57 }
        func isIdentStart(_ c: Unicode.Scalar) -> Bool { c == "$" || c == "_" || c.properties.isAlphabetic }
        func isIdentPart(_ c: Unicode.Scalar) -> Bool {
            c == "$" || c == "_" || c == "." || c.properties.isAlphabetic || isDigit(c)
                || c.properties.generalCategory == .nonspacingMark
                || c.properties.generalCategory == .spacingMark
                || c.properties.generalCategory == .enclosingMark
        }

        while i < s.count {
            let c = s[i]
            // M7 lát 312: khoảng trắng là toán tử giao nhau CHỈ khi nằm
            // giữa hai toán hạng — token trước kết thúc được toán hạng và
            // ký tự sau mở được toán hạng, ngoài ngoặc vuông tham chiếu có
            // cấu trúc (trong `[...]` khoảng trắng nối tên cột/mục, lát
            // 103). Mọi khoảng trắng khác (quanh toán tử, sau dấu phẩy/mở
            // ngoặc, đầu/cuối công thức) vẫn bỏ qua như trước.
            // Ngoại lệ: tên + khoảng trắng + `(` vẫn là lời gọi hàm
            // (`.apply` như cũ — `SUM (A1)`), vì parser không phân biệt
            // được tên hàm với tên định nghĩa; và `#` chỉ mở toán hạng khi
            // là hằng lỗi (`#NULL!`...), còn `#` tràn là hậu tố nên khoảng
            // trắng trước nó không thành giao (`A1 #` vẫn là `A1#`).
            if c == " " || c == "\t" || c == "\n" || c == "\r" {
                var j = i
                while j < s.count, s[j] == " " || s[j] == "\t" || s[j] == "\n" || s[j] == "\r" { j += 1 }
                if bracketDepth == 0, j < s.count, let prev = out.last,
                   Self.endsSpaceOperand(prev),
                   Self.startsSpaceOperand(s[j], restUpper: textOf(s[j...]).uppercased()) {
                    if case .name = prev, s[j] == "(" {
                        // tên + `(`: lời gọi hàm, không phải giao.
                    } else {
                        out.append(.space)
                    }
                }
                i = j
                continue
            }

            if isDigit(c) || (c == "." && i + 1 < s.count && isDigit(s[i + 1])) {
                let start = i
                while i < s.count, isDigit(s[i]) { i += 1 }
                if i < s.count, s[i] == "." {
                    i += 1
                    while i < s.count, isDigit(s[i]) { i += 1 }
                }
                if i < s.count, s[i] == "E" || s[i] == "e" {
                    var j = i + 1
                    if j < s.count, s[j] == "+" || s[j] == "-" { j += 1 }
                    if j < s.count, isDigit(s[j]) {
                        while j < s.count, isDigit(s[j]) { j += 1 }
                        i = j
                    }
                }
                guard let d = Double(truncateLiteralTo15SignificantDigits(textOf(s[start..<i]))) else {
                    throw FormulaSyntaxError(message: "số không hợp lệ", position: start)
                }
                out.append(.number(d))
                continue
            }

            if c == "\"" {
                let start = i
                i += 1
                var str = ""
                var closed = false
                while i < s.count {
                    if s[i] == "\"" {
                        if i + 1 < s.count, s[i + 1] == "\"" { str.append("\""); i += 2; continue }
                        closed = true; i += 1; break
                    }
                    str.append(Character(s[i])); i += 1
                }
                guard closed else { throw FormulaSyntaxError(message: "chuỗi chưa đóng", position: start) }
                out.append(.string(str))
                continue
            }

            if c == "'" {
                let start = i
                i += 1
                var name = ""
                var closed = false
                while i < s.count {
                    if s[i] == "'" {
                        if i + 1 < s.count, s[i + 1] == "'" { name.append("'"); i += 2; continue }
                        closed = true; i += 1; break
                    }
                    name.append(Character(s[i])); i += 1
                }
                guard closed else { throw FormulaSyntaxError(message: "tên sheet chưa đóng nháy", position: start) }
                guard i < s.count, s[i] == "!" else { throw FormulaSyntaxError(message: "thiếu '!' sau tên sheet", position: i) }
                i += 1
                out.append(.sheet(name))
                continue
            }

            if c == "#" {
                let rest = textOf(s[i...]).uppercased()
                if let e = errorLiterals.first(where: { rest.hasPrefix($0) }) {
                    out.append(.error(e)); i += e.count; continue
                }
                // M7 lát 103: trong ngoặc vuông, `#` + tên là mục đặc tả
                // (`#Data`, `#Headers`, `#Totals`, `#All`, `#This Row`) —
                // gộp thành một tên để parser nhận dạng, kể cả `#This`
                // (phần `Row` đến sau như một tên riêng, parser nối lại).
                if bracketDepth > 0, i + 1 < s.count, isIdentStart(s[i + 1]) {
                    var j = i + 1
                    while j < s.count, isIdentPart(s[j]) { j += 1 }
                    out.append(.name(textOf(s[i..<j]))); i = j; continue
                }
                // Toán tử tràn "#" (M7 lát 37): hậu tố sau một tham chiếu hoặc
                // biểu thức trả tham chiếu/mảng (A1#, $A$1#, Data!A1#, Tên#, (A1)#,
                // SEQUENCE(3)#, {1,2}# — các dạng sau vẫn parse, evaluator trả
                // #VALUE! khi neo không phải ô duy nhất chứa công thức mảng động).
                // "#FOO!" vẫn lỗi như cũ; hằng lỗi sau ô (A1#VALUE!) vẫn giữ
                // hành vi cũ (lỗi cú pháp ở parser).
                switch out.last {
                case .cell, .rparen, .rbrace, .name:
                    out.append(.spill); i += 1; continue
                default:
                    break
                }
                throw FormulaSyntaxError(message: "hằng lỗi không hợp lệ", position: i)
            }

            if isIdentStart(c) {
                let start = i
                while i < s.count, isIdentPart(s[i]) { i += 1 }
                var word = textOf(s[start..<i])
                if i < s.count, s[i] == "!" { i += 1; out.append(.sheet(word)); continue }
                if i < s.count, s[i] == "(" { out.append(.function(FormulaTokenizer.canonicalFunctionName(word))); continue }
                // Tham số LAMBDA/LET trong tệp mang tiền tố _xlpm. (vd. _xlpm.x): bỏ tiền tố để khớp tên khai báo.
                if word.lowercased().hasPrefix("_xlpm.") { word = String(word.dropFirst(6)) }
                let upper = word.uppercased()
                if upper == "TRUE" { out.append(.bool(true)) }
                else if upper == "FALSE" { out.append(.bool(false)) }
                else if CellReference(word) != nil { out.append(.cell(word)) }
                else { out.append(.name(word)) }
                continue
            }

            switch c {
            case "[": bracketDepth += 1; out.append(.lbracket)
            case "]": bracketDepth = max(0, bracketDepth - 1); out.append(.rbracket)
            case "(": out.append(.lparen)
            case ")": out.append(.rparen)
            case ",": out.append(.comma)
            case ":": out.append(.colon)
            case "{": out.append(.lbrace)
            case "}": out.append(.rbrace)
            case ";": out.append(.semicolon)
            case "%": out.append(.percent)
            case "@": out.append(.at)
            case "+", "-", "*", "/", "^", "&", "=":
                out.append(.op(String(c)))
            case "<":
                if i + 1 < s.count, s[i + 1] == "=" { out.append(.op("<=")); i += 1 }
                else if i + 1 < s.count, s[i + 1] == ">" { out.append(.op("<>")); i += 1 }
                else { out.append(.op("<")) }
            case ">":
                if i + 1 < s.count, s[i + 1] == "=" { out.append(.op(">=")); i += 1 }
                else { out.append(.op(">")) }
            default:
                throw FormulaSyntaxError(message: "ký tự không hợp lệ '\(c)'", position: i)
            }
            i += 1
        }
        return out
    }

    /// Token có thể kết thúc toán hạng trái của toán tử giao nhau bằng
    /// khoảng trắng (M7 lát 312): mọi giá trị/tham chiếu đã đóng — số,
    /// chuỗi, logic, hằng lỗi, ô, tên, `)`, `]` (tham chiếu có cấu trúc),
    /// `}` (hằng mảng), `#` tràn, `%`.
    static func endsSpaceOperand(_ t: FormulaToken) -> Bool {
        switch t {
        case .number, .string, .bool, .error, .cell, .name, .rparen, .rbracket, .rbrace, .spill, .percent:
            return true
        default:
            return false
        }
    }

    /// Ký tự có thể mở toán hạng phải của toán tử giao nhau bằng khoảng
    /// trắng (M7 lát 312): tên/sheet nháy/số/chuỗi/`(`/`{`/`@`/hằng lỗi
    /// `#...!`. Toán tử (`+ - * / ^ & = < >`), dấu phẩy, `:`, `)`, `]`,
    /// `;`, `%` không mở toán hạng nên khoảng trắng trước chúng không
    /// thành giao.
    static func startsSpaceOperand(_ c: Unicode.Scalar, restUpper: String) -> Bool {
        switch c {
        case "'", "\"", "(", "{", "@", ".":
            return true
        case "#":
            return errorLiterals.contains { restUpper.hasPrefix($0) }
        default:
            return c == "$" || c == "_" || c.properties.isAlphabetic
                || (c.isASCII && c.value >= 48 && c.value <= 57)
        }
    }

    /// Cắt literal số về tối đa 15 chữ số có nghĩa, KHÔNG làm tròn lên (M7 lát 30,
    /// golden-batch13/14): Excel giữ 15 chữ số đầu rồi đệm 0 —
    /// `123456789012345678` → 123456789012345000, `0.9999999999999999` → 0.999999999999999.
    /// Áp dụng cho literal trong công thức; giá trị ô đọc từ tệp không qua đây.
    static func truncateLiteralTo15SignificantDigits(_ text: String) -> String {
        var mantissa = text
        var exp = 0
        if let ePos = text.firstIndex(where: { $0 == "e" || $0 == "E" }) {
            mantissa = String(text[..<ePos])
            exp = Int(text[text.index(after: ePos)...]) ?? 0
        }
        let parts = mantissa.split(separator: ".", omittingEmptySubsequences: false)
        let intPart = parts.first.map(String.init) ?? ""
        let fracPart = parts.count > 1 ? String(parts[1]) : ""
        let digits = intPart + fracPart
        guard let firstNZ = digits.firstIndex(where: { $0 != "0" }) else { return "0" }
        let offset = digits.distance(from: digits.startIndex, to: firstNZ)
        let kept = String(digits[firstNZ...].prefix(15))
        let newExp = exp - fracPart.count + (digits.count - offset - kept.count)
        return "\(kept)e\(newExp)"
    }
}
