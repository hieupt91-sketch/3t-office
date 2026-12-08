import Foundation

/// Khớp ký tự đại diện kiểu Excel (`?` = 1 ký tự, `*` = chuỗi bất kỳ, `~` thoát), không phân biệt hoa/thường.
struct WildcardPattern {
    private enum Tok { case lit(Unicode.Scalar), any, star }
    private let toks: [Tok]
    let hasWildcards: Bool

    init(_ pattern: String) {
        var out: [Tok] = []
        var wild = false
        let s = Array(pattern.lowercased().unicodeScalars)
        var i = 0
        while i < s.count {
            let c = s[i]
            if c == "~", i + 1 < s.count, ["?", "*", "~"].contains(s[i + 1]) {
                out.append(.lit(s[i + 1])); i += 2; continue
            }
            if c == "?" { out.append(.any); wild = true }
            else if c == "*" { out.append(.star); wild = true }
            else { out.append(.lit(c)) }
            i += 1
        }
        toks = out; hasWildcards = wild
    }

    /// Khớp toàn bộ `text`.
    func matches(_ text: String) -> Bool {
        let t = Array(text.lowercased().unicodeScalars)
        return match(0, t, 0, anchoredEnd: true) != nil
    }

    /// Chỉ số (0-based, đơn vị scalar) nhỏ nhất ≥ `from` mà mẫu khớp tại đó (không neo cuối).
    func firstIndex(in text: String, from: Int) -> Int? {
        let t = Array(text.lowercased().unicodeScalars)
        guard from >= 0, from <= t.count else { return nil }
        for i in from...t.count where match(0, t, i, anchoredEnd: false) != nil { return i }
        return nil
    }

    private func match(_ pi: Int, _ t: [Unicode.Scalar], _ ti: Int, anchoredEnd: Bool) -> Int? {
        if pi == toks.count { return (!anchoredEnd || ti == t.count) ? ti : nil }
        switch toks[pi] {
        case .lit(let c):
            return ti < t.count && t[ti] == c ? match(pi + 1, t, ti + 1, anchoredEnd: anchoredEnd) : nil
        case .any:
            return ti < t.count ? match(pi + 1, t, ti + 1, anchoredEnd: anchoredEnd) : nil
        case .star:
            var k = ti
            while k <= t.count {
                if let r = match(pi + 1, t, k, anchoredEnd: anchoredEnd) { return r }
                k += 1
            }
            return nil
        }
    }
}

/// Tiêu chí của SUMIF/COUNTIF/...: ví dụ `">5"`, `"<>x"`, `"a*"`, `5`, `TRUE`.
struct FormulaCriterion {
    enum Operand { case number(Double), bool(Bool), text(String) }
    let op: String          // = <> < > <= >=
    let operand: Operand
    private let wildcard: WildcardPattern?

    init(_ v: CellValue) {
        switch v {
        case .number(let d): op = "="; operand = .number(d); wildcard = nil
        case .bool(let b): op = "="; operand = .bool(b); wildcard = nil
        case .empty: op = "="; operand = .number(0); wildcard = nil
        case .error(let e): op = "="; operand = .text(e); wildcard = nil
        case .string(let s):
            var o = "=", rest = s
            for p in ["<=", ">=", "<>", "<", ">", "="] where s.hasPrefix(p) { o = p; rest = String(s.dropFirst(p.count)); break }
            op = o
            let trimmed = rest.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty, FormulaCriterion.isPlainNumber(trimmed), let d = Double(trimmed), d.isFinite {
                operand = .number(d); wildcard = nil
            } else if rest.uppercased() == "TRUE" { operand = .bool(true); wildcard = nil }
            else if rest.uppercased() == "FALSE" { operand = .bool(false); wildcard = nil }
            else { operand = .text(rest); wildcard = WildcardPattern(rest) }
        }
    }

    /// Khoá cho chỉ mục SUMIF: chỉ với tiêu chí "=văn bản" KHÔNG ký tự đại diện, không rỗng (không từ ô lỗi).
    /// Khi đó `matches` đúng khi và chỉ khi ô là `.string(s)` có `cellKey(s) == plainEqualsKey`.
    var plainEqualsKey: [UInt8]? {
        // `~` là ký tự thoát ("x~*" khớp chữ "x*") nên chuỗi gốc KHÔNG phải khoá → để đường thường lo.
        guard op == "=", case .text(let t) = operand, !t.isEmpty, !t.contains("~"),
              let w = wildcard, !w.hasWildcards else { return nil }
        return FormulaCriterion.cellKey(t)
    }

    /// So khớp byte-chính-xác như `WildcardPattern.matches` (so từng scalar sau khi `lowercased()`).
    static func cellKey(_ s: String) -> [UInt8] { Array(s.lowercased().utf8) }

    /// Khoá số cho chỉ mục SUMIF: tiêu chí "=số". Khi đó `matches` đúng khi và chỉ khi ô là `.number(d)`
    /// với d == n, hoặc `.string(s)` mà `numberKey(s) == n` (xem nhánh `(.number, .string)` ở `matches`).
    var plainEqualsNumber: Double? {
        guard op == "=", case .number(let n) = operand else { return nil }
        return n
    }

    /// Giá trị số của ô chữ theo ĐÚNG điều kiện ở `matches` (chuỗi số viết thẳng); nil = không khớp số nào.
    static func numberKey(_ s: String) -> Double? {
        guard isPlainNumber(s) else { return nil }
        return Double(s.trimmingCharacters(in: .whitespaces))
    }

    static func isPlainNumber(_ s: String) -> Bool {
        s.unicodeScalars.allSatisfy { "0123456789.+-eE".unicodeScalars.contains($0) }
    }

    private func test(_ c: Int) -> Bool {
        switch op {
        case "=": return c == 0
        case "<>": return c != 0
        case "<": return c < 0
        case ">": return c > 0
        case "<=": return c <= 0
        default: return c >= 0
        }
    }

    func matches(_ cell: CellValue) -> Bool {
        switch (operand, cell) {
        case (.number(let n), .number(let d)):
            return test(d < n ? -1 : (d > n ? 1 : 0))
        case (.number, .string(let s)):
            // "=1" khớp ô văn bản "1"? Excel đếm cả hai; chỉ xét với = và <>.
            if op == "=" || op == "<>", case .number(let n) = operand,
               FormulaCriterion.isPlainNumber(s), let d = Double(s.trimmingCharacters(in: .whitespaces)) {
                return test(d < n ? -1 : (d > n ? 1 : 0))
            }
            return op == "<>"
        case (.number, .empty):
            return op == "<>"
        case (.number, _):
            return op == "<>"
        case (.bool(let b), .bool(let x)):
            return test(x == b ? 0 : (!x ? -1 : 1))
        case (.bool, _):
            return op == "<>"
        case (.text(let t), .string(let s)):
            if op == "=" || op == "<>" {
                // Tiêu chí là giá trị lỗi (ví dụ ô #N/A) thì wildcard = nil: lỗi không bao giờ bằng ô văn bản.
                let eq = wildcard?.matches(s) ?? false
                return op == "=" ? eq : !eq
            }
            let o = s.compare(t, options: [.caseInsensitive])
            return test(o == .orderedAscending ? -1 : (o == .orderedDescending ? 1 : 0))
        case (.text(let t), .empty):
            if t.isEmpty { return op == "=" }
            if wildcard?.hasWildcards == true, op == "=" || op == "<>" { return op == "=" ? wildcard!.matches("") : !wildcard!.matches("") }
            return op == "<>"
        case (.text(let t), .error(let e)):
            let eq = t.uppercased() == e
            return op == "=" ? eq : (op == "<>" ? !eq : false)
        case (.text, _):
            return op == "<>"
        }
    }
}

/// Định dạng cơ bản cho TEXT(): số (0 # , . %), chuỗi trong "..." và \x, ngày giờ (yyyy yy mmmm mmm mm m dddd ddd dd d hh h ss s AM/PM).
enum FormulaTextFormat {
    static let monthNames = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    static let dayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    static let monthNamesVi = (1...12).map { "tháng \($0)" }
    static let monthNamesShortVi = (1...12).map { "thg \($0)" }
    static let dayNamesVi = ["Chủ nhật", "thứ hai", "thứ ba", "thứ tư", "thứ năm", "thứ sáu", "thứ bảy"]
    static let dayNamesShortVi = ["CN", "Th 2", "Th 3", "Th 4", "Th 5", "Th 6", "Th 7"]

    /// Ngôn ngữ định dạng suy từ thẻ locale `[$-...]` ở đầu section; mặc định tiếng Anh như hành vi cũ.
    enum FmtLocale { case en, vi }

    /// Tách thẻ `[$...]` ở đầu section: `[$-vi-VN]`, `[$-042A]` (LCID hex), `[$₫-vi-VN]` (kèm ký hiệu tiền tệ).
    /// Trả (locale, ký hiệu tiền tệ cần in tại vị trí thẻ, phần định dạng còn lại).
    static func splitLocaleTag(_ section: String) -> (FmtLocale, String, String) {
        guard section.hasPrefix("[$"), let close = section.firstIndex(of: "]") else { return (.en, "", section) }
        let inner = String(section[section.index(section.startIndex, offsetBy: 2)..<close])
        let rest = String(section[section.index(after: close)...])
        var symbol = "", spec = inner
        if inner.hasPrefix("-") { spec = String(inner.dropFirst()) }
        else if let dash = inner.firstIndex(of: "-") {
            symbol = String(inner[..<dash])
            spec = String(inner[inner.index(after: dash)...])
        }
        let l = spec.lowercased()
        let isVi = l == "vi" || l.hasPrefix("vi-") || l.hasSuffix("042a")
        return (isVi ? .vi : .en, symbol, rest)
    }

    /// nil nếu định dạng không hỗ trợ (hàm gọi trả #VALUE!).
    static func format(_ x: Double, _ fmt: String) -> String? {
        if fmt.lowercased() == "general" || fmt.isEmpty { return fmt.isEmpty ? "" : FormulaEvaluator.text(.number(x)) }
        let sections = splitSections(fmt)
        // Chọn section: điều kiện [op số] được xét trước (section không điều kiện
        // là dự phòng; không khớp điều kiện nào thì dùng section cuối); nếu không
        // có điều kiện thì chọn theo dấu/0 như trước.
        var value = x
        var autoMinus = false
        let section: String
        if sections.contains(where: { conditionOf($0) != nil }) {
            var picked: String? = nil
            for s in sections {
                if let cond = conditionOf(s) {
                    if conditionMatches(cond, x) { picked = s; break }
                } else { picked = s; break }
            }
            section = picked ?? sections.last!
            if x < 0 { value = -x }
        } else if x < 0 {
            if sections.count >= 2 { section = sections[1]; value = -x } else { section = sections[0]; autoMinus = true; value = -x }
        } else if x == 0, sections.count >= 3 {
            section = sections[2]
        } else {
            section = sections[0]
        }
        // Bóc thẻ locale + mã màu/điều kiện ở đầu section (điều kiện đã dùng để
        // chọn section; màu không in ra). Giữ [h]/[m]/[s] (thời gian dồn).
        let cleaned0 = stripLeadingGroups(section)
        let (locale, symbol, afterLocale) = splitLocaleTag(cleaned0)
        let cleaned = stripLeadingGroups(afterLocale)
        if isDateFormat(cleaned) {
            guard x >= 0 else { return nil }
            return symbol + (formatDate(x, cleaned, locale: locale) ?? "")
        }
        if let sci = scientificSplit(cleaned) {
            guard let body = formatScientific(value, mantissa: sci.mantissa, signAlways: sci.signAlways,
                                              expDigits: sci.expDigits, locale: locale) else { return nil }
            return autoMinus ? "-" + symbol + body : symbol + body
        }
        if let fr = fractionSplit(cleaned) {
            let body = formatFraction(value, fr)
            return autoMinus ? "-" + symbol + body : symbol + body
        }
        guard let body = formatNumber(value, cleaned, locale: locale) else { return nil }
        // Số âm làm tròn về 0: Excel giữ "-" khi không có chữ số thập phân
        // (TEXT(-0.4,"0") = "-0") nhưng bỏ "-" khi có ("TEXT(-0.001,"0.00") = "0.00").
        if autoMinus, bodyHasZeroDigits(body), sectionHasDecimalPoint(cleaned) {
            return symbol + body
        }
        return autoMinus ? "-" + symbol + body : symbol + body
    }

    /// Các nhóm [...] ở đầu section, theo thứ tự (không gồm dấu ngoặc).
    private static func leadingGroups(_ s: String) -> [String] {
        var groups: [String] = []
        var rest = s[...]
        while rest.hasPrefix("[") {
            guard let close = rest.firstIndex(of: "]") else { break }
            groups.append(String(rest[rest.index(after: rest.startIndex)..<close]))
            rest = rest[rest.index(after: close)...]
        }
        return groups
    }

    /// Mã màu của Excel: [Red] [Blue] ... [Color n] — TEXT() không in màu ra.
    private static func isColorGroup(_ g: String) -> Bool {
        let l = g.lowercased()
        if ["black", "blue", "cyan", "green", "magenta", "red", "white", "yellow"].contains(l) { return true }
        if l.hasPrefix("color") {
            let n = l.dropFirst("color".count).trimmingCharacters(in: .whitespaces)
            return !n.isEmpty && n.allSatisfy { $0.isNumber }
        }
        return false
    }

    /// Điều kiện section: [>=100] [<10] [=0] [<>5] ... — số sau toán tử.
    private static func parseCondition(_ g: String) -> (op: String, num: Double)? {
        for op in [">=", "<=", "<>", ">", "<", "="] where g.hasPrefix(op) {
            let numStr = String(g.dropFirst(op.count)).trimmingCharacters(in: .whitespaces)
            if let n = Double(numStr), n.isFinite { return (op, n) }
            return nil
        }
        return nil
    }

    /// Điều kiện của section (bỏ qua thẻ locale/mã màu đứng trước nó).
    private static func conditionOf(_ s: String) -> (op: String, num: Double)? {
        for g in leadingGroups(s) {
            if g.hasPrefix("$") { continue }
            if isColorGroup(g) { continue }
            return parseCondition(g)
        }
        return nil
    }

    private static func conditionMatches(_ cond: (op: String, num: Double), _ x: Double) -> Bool {
        switch cond.op {
        case "=": return x == cond.num
        case "<>": return x != cond.num
        case ">": return x > cond.num
        case "<": return x < cond.num
        case ">=": return x >= cond.num
        default: return x <= cond.num
        }
    }

    /// Bỏ các nhóm [màu]/[điều kiện] ở đầu section; dừng ở nhóm khác ([h], [$...]).
    private static func stripLeadingGroups(_ s: String) -> String {
        var rest = s
        while rest.hasPrefix("[") {
            guard let close = rest.firstIndex(of: "]") else { break }
            let g = String(rest[rest.index(after: rest.startIndex)..<close])
            if isColorGroup(g) || parseCondition(g) != nil {
                rest = String(rest[rest.index(after: close)...])
            } else { break }
        }
        return rest
    }

    /// Body chỉ gồm chữ số 0 (vd "0.00"): số đã làm tròn về 0.
    private static func bodyHasZeroDigits(_ body: String) -> Bool {
        let digits = body.filter { $0.isNumber }
        return !digits.isEmpty && digits.allSatisfy { $0 == "0" }
    }

    /// Section số có dấu '.' ngoài dấu nháy không (quyết định giữ/bỏ "-" khi về 0).
    private static func sectionHasDecimalPoint(_ section: String) -> Bool {
        var inQ = false
        for ch in section {
            if ch == "\"" { inQ.toggle(); continue }
            if !inQ, ch == "." { return true }
        }
        return false
    }

    /// Định dạng cho GIÁ TRỊ VĂN BẢN (TEXT với chuỗi/bool): dùng section thứ 4 nếu có,
    /// nếu không dùng section đầu; mỗi '@' ngoài dấu nháy được thay bằng chính văn bản.
    /// Section không có '@' → trả nguyên văn bản (Excel bỏ qua mẫu số với chuỗi).
    static func formatText(_ s: String, _ fmt: String) -> String {
        let sections = splitSections(fmt)
        let raw = sections.count >= 4 ? sections[3] : sections[0]
        let cleaned0 = stripLeadingGroups(raw)
        let (_, _, afterLocale) = splitLocaleTag(cleaned0)
        let rest = stripLeadingGroups(afterLocale)
        var out = "", inQ = false, sawAt = false
        var i = rest.startIndex
        while i < rest.endIndex {
            let ch = rest[i]
            if ch == "\"" { inQ.toggle(); i = rest.index(after: i); continue }
            if ch == "\\", !inQ, rest.index(after: i) < rest.endIndex {
                out.append(rest[rest.index(after: i)]); i = rest.index(i, offsetBy: 2); continue
            }
            if ch == "@", !inQ { out += s; sawAt = true; i = rest.index(after: i); continue }
            out.append(ch); i = rest.index(after: i)
        }
        return sawAt ? out : s
    }

    private static func splitSections(_ f: String) -> [String] {
        var out: [String] = [], cur = "", inQ = false
        for ch in f {
            if ch == "\"" { inQ.toggle(); cur.append(ch) }
            else if ch == ";" && !inQ { out.append(cur); cur = "" }
            else { cur.append(ch) }
        }
        out.append(cur)
        return out
    }

    private static func isDateFormat(_ f: String) -> Bool {
        var inQ = false, esc = false
        for ch in f {
            if esc { esc = false; continue }
            if ch == "\\" { esc = true; continue }
            if ch == "\"" { inQ.toggle(); continue }
            if inQ { continue }
            if "ymdhsYMDHS".contains(ch) { return true }
        }
        return false
    }

    // MARK: Ký hiệu khoa học

    /// Tách `0.00E+00` thành (mẫu phần định trị, luôn in dấu, số chữ số mũ). nil nếu không phải dạng khoa học.
    private static func scientificSplit(_ f: String) -> (mantissa: String, signAlways: Bool, expDigits: Int)? {
        let c = Array(f)
        var i = 0, inQ = false
        while i < c.count {
            if c[i] == "\\" { i += 2; continue }
            if c[i] == "\"" { inQ.toggle(); i += 1; continue }
            if !inQ, c[i] == "E" || c[i] == "e", i + 1 < c.count, c[i + 1] == "+" || c[i + 1] == "-" {
                let digits = c[(i + 2)...].prefix { "0#?".contains($0) }.count
                let mantissa = String(c[..<i])
                // Phần định trị phải có chỗ chứa chữ số; mẫu như "1E+0" vẫn là #VALUE!.
                if digits == 0 || !mantissa.contains(where: { "0#?".contains($0) }) { return nil }
                return (mantissa, c[i + 1] == "+", digits)
            }
            i += 1
        }
        return nil
    }

    private static func formatScientific(_ v: Double, mantissa: String, signAlways: Bool, expDigits: Int,
                                         locale: FmtLocale) -> String? {
        // Excel chọn mũ là bội của số chỗ chứa chữ số nguyên trong mẫu
        // (mẫu 1 chỗ → ký hiệu khoa học thường, định trị trong [1, 10);
        // "##0" 3 chỗ → ký hiệu kỹ thuật, mũ bội 3, định trị trong
        // [1, 1000)). TEXT(1234567.891, "##0.0E+0") là "1.2E+6" (mũ 6),
        // không phải "123.5E+4" (golden-batch3); TEXT(45000, "##0.0E+0")
        // là "45.0E+3", TEXT(0.000123, "##0.0E+0") là "123.0E-6".
        let step = max(1, mantissa.prefix { $0 != "." }.filter { "0#?".contains($0) }.count)
        var exp = 0
        var m = v
        if v > 0 {
            let floorLog = Int(floor(log10(v)))
            exp = Int(floor(Double(floorLog) / Double(step))) * step
            m = v / pow(10, Double(exp))
        }
        let fracDigits = mantissa.contains(".") ? mantissa.split(separator: ".", omittingEmptySubsequences: false).last!.filter { "0#?".contains($0) }.count : 0
        // Làm tròn theo số chữ số thập phân của mẫu có thể đẩy phần định
        // trị lên 10^step (999.99… → 1000.0 với step 3): nâng mũ thêm
        // một bước rồi chia lại.
        while FormulaEvaluator.round(m, digits: fracDigits) >= pow(10, Double(step)) {
            exp += step
            m = v / pow(10, Double(exp))
        }
        guard let body = formatNumber(m, mantissa, locale: locale) else { return nil }
        let mag = String(abs(exp))
        let padded = String(repeating: "0", count: max(0, expDigits - mag.count)) + mag
        let sign = exp < 0 ? "-" : (signAlways ? "+" : "")
        return body + "E" + sign + padded
    }

    // MARK: Phân số

    private struct FractionSpec { var hasWhole: Bool; var numWidth: Int; var fixedDen: Int?; var denWidth: Int; var prefix: String; var suffix: String }

    /// Nhận `# ?/?`, `# ??/??`, `?/?`, `# ?/4`. nil nếu không có dấu `/` nằm giữa hai nhóm chỗ chứa chữ số.
    private static func fractionSplit(_ f: String) -> FractionSpec? {
        let c = Array(f)
        guard let slash = c.firstIndex(of: "/"), !f.contains("\""), !f.contains("\\") else { return nil }
        var a = slash - 1
        var numWidth = 0
        while a >= 0, "?#0".contains(c[a]) { numWidth += 1; a -= 1 }
        guard numWidth > 0 else { return nil }
        var b = slash + 1
        var denText = ""
        while b < c.count, "?#0123456789".contains(c[b]) { denText.append(c[b]); b += 1 }
        guard !denText.isEmpty else { return nil }
        let fixed = Int(denText)
        let denWidth = fixed == nil ? denText.count : denText.count
        // Phần trước nhóm tử số: có mẫu số nguyên "# " không?
        let head = String(c[..<(a + 1)])
        let hasWhole = head.contains("#") || head.contains("0")
        let prefix = head.filter { !"#0 ".contains($0) }
        return FractionSpec(hasWhole: hasWhole, numWidth: numWidth, fixedDen: fixed, denWidth: denWidth,
                            prefix: prefix, suffix: String(c[b...]))
    }

    private static func formatFraction(_ v: Double, _ spec: FractionSpec) -> String {
        var whole = spec.hasWhole ? floor(v) : 0
        let rest = spec.hasWhole ? v - whole : v
        var num = 0, den = 1
        if let d = spec.fixedDen, d > 0 {
            den = d
            num = Int((rest * Double(d)).rounded())
        } else {
            let maxDen = Int(pow(10, Double(spec.denWidth))) - 1
            var best = (n: 0, d: 1, err: Double.infinity)
            for d in 1...max(1, maxDen) {
                let n = Int((rest * Double(d)).rounded())
                let err = abs(rest - Double(n) / Double(d))
                if err < best.err - 1e-12 { best = (n, d, err) }
            }
            num = best.n; den = best.d
            // Rút gọn.
            var g = 1; for k in stride(from: min(num, den), through: 1, by: -1) where num % k == 0 && den % k == 0 { g = k; break }
            if num != 0 { num /= g; den /= g }
        }
        if spec.hasWhole, num >= den { whole += 1; num -= den }
        func pad(_ s: String, _ w: Int, left: Bool) -> String {
            let sp = String(repeating: " ", count: max(0, w - s.count))
            return left ? sp + s : s + sp
        }
        let wholeStr: String
        if spec.hasWhole { wholeStr = whole == 0 && num != 0 ? "" : String(Int(whole)) } else { wholeStr = "" }
        var out = spec.prefix + wholeStr
        if spec.hasWhole { out += " " }
        if num == 0 && spec.hasWhole {
            out += String(repeating: " ", count: spec.numWidth + 1 + spec.denWidth)
        } else {
            out += pad(String(num), spec.numWidth, left: true) + "/" + pad(String(den), spec.denWidth, left: false)
        }
        return out + spec.suffix
    }

    // MARK: Số

    /// Bộ định dạng số cho TEXT(): phân số, khoa học, rồi mẫu số chung.
    private static func formatNumber(_ v: Double, _ f: String, locale: FmtLocale = .en) -> String? {
        if let out = formatFraction(v, f) { return out }
        if let sci = splitScientific(f) {
            // Mantissa phải có ít nhất một chỗ giữ chữ số — "1E+0" ("1" chỉ là
            // literal) không phải định dạng khoa học hợp lệ → #VALUE! (LO đồng ý).
            guard sci.mantissa.contains(where: { "0#?".contains($0) }) else { return nil }
            // Mantissa [1,10): làm tròn theo số chữ số thập phân của mẫu rồi mới ráp.
            let dec = fractionDigits(of: sci.mantissa)
            var exp10 = v == 0 ? 0 : Int(floor(log10(abs(v))))
            var m = v == 0 ? 0 : abs(v) / pow(10, Double(exp10))
            m = FormulaEvaluator.round(m, digits: dec)
            if m >= 10 { m /= 10; exp10 += 1 }
            guard let mant = formatNumberGeneric(m, sci.mantissa, locale: locale) else { return nil }
            let sign = exp10 < 0 ? "-" : (sci.expSign == "+" ? "+" : "")
            let expStr = String(abs(exp10)).padLeft(to: sci.expDigits, with: "0")
            return mant + "E" + sign + expStr
        }
        return formatNumberGeneric(v, f, locale: locale)
    }

    /// Số chữ số thập phân của mẫu (sau '.' đầu tiên ngoài dấu nháy).
    private static func fractionDigits(of f: String) -> Int {
        var inQ = false, seenDot = false, n = 0
        for ch in f {
            if ch == "\"" { inQ.toggle(); continue }
            if inQ { continue }
            if seenDot {
                if "0#?".contains(ch) { n += 1 } else if ch == "E" || ch == "e" { break }
            } else if ch == "." { seenDot = true }
        }
        return n
    }

    /// Tách "0.00E+00" → (mantissa "0.00", dấu mũ "+", 2 chữ số mũ); nil nếu không phải khoa học.
    private static func splitScientific(_ f: String) -> (mantissa: String, expSign: Character?, expDigits: Int)? {
        let c = Array(f)
        var inQ = false
        for i in c.indices {
            let ch = c[i]
            if ch == "\"" { inQ.toggle(); continue }
            if inQ { continue }
            if ch == "E" || ch == "e" {
                // Ký tự trước E có thể là literal ("1E+0") — lúc đó mantissa
                // không có chỗ giữ chữ số và formatNumber trả nil ở trên.
                guard i > 0 else { continue }
                var j = i + 1, sign: Character? = nil
                if j < c.count, c[j] == "+" || c[j] == "-" { sign = c[j]; j += 1 }
                var digits = 0
                while j < c.count, c[j] == "0" { digits += 1; j += 1 }
                guard digits > 0, j == c.count else { continue }
                return (String(c[..<i]), sign, digits)
            }
        }
        return nil
    }

    /// Phân số Excel: "# ?/?" "# ??/??" "?/?" "# ?/2" — tử/mẫu xấp xỉ với mẫu số
    /// tối đa 9 (một '?') / 99 (hai '?'), hoặc mẫu số cố định. nil nếu không phải
    /// mẫu phân số (để rơi về mẫu số chung). Giá trị vào đã là |x| (dấu do người gọi giữ).
    private static func formatFraction(_ v: Double, _ f: String) -> String? {
        guard !f.contains("\""), let slash = f.firstIndex(of: "/") else { return nil }
        let left = String(f[..<slash]).trimmingCharacters(in: .whitespaces)
        let right = String(f[f.index(after: slash)...]).trimmingCharacters(in: .whitespaces)
        guard !left.isEmpty, !right.isEmpty else { return nil }
        let denFixed = Int(right), denWidth = right.allSatisfy { $0 == "?" } ? right.count : 0
        guard denFixed != nil || denWidth > 0 else { return nil }
        let toks = left.split(separator: " ").map(String.init)
        guard toks.count == 1 || toks.count == 2 else { return nil }
        let numTok = toks.last!
        let numFixed = Int(numTok), numWidth = numTok.allSatisfy { $0 == "?" } ? numTok.count : 0
        guard numFixed != nil || numWidth > 0 else { return nil }
        guard numFixed == nil || denWidth > 0 else { return nil } // tử cố định + mẫu '?': không hỗ trợ
        let wholeKind: Character? = toks.count == 2 ? Character(toks[0]) : nil
        if let w = wholeKind, !["0", "#", "?"].contains(w) { return nil }
        var whole = Int(v.rounded(.down))
        var frac = v - Double(whole)
        var p: Int, q: Int
        if let q0 = denFixed {
            guard q0 > 0 else { return nil }
            q = q0
            p = Int((frac * Double(q)).rounded())
            if p == q { whole += 1; p = 0 }
        } else {
            let maxDen = Int(pow(10.0, Double(denWidth))) - 1
            var bestP = 0, bestQ = 1, bestErr = Double.greatestFiniteMagnitude
            for qq in 1...maxDen {
                let pp = Int((frac * Double(qq)).rounded())
                let err = abs(frac - Double(pp) / Double(qq))
                if err < bestErr - 1e-12 || (abs(err - bestErr) <= 1e-12 && qq < bestQ) {
                    bestErr = err; bestP = pp; bestQ = qq
                }
            }
            p = bestP; q = bestQ
            if p == q { whole += 1; p = 0 }
        }
        if p == 0 {
            // Không còn phần lẻ: chỉ in phần nguyên (kiểu '#'/'?' với 0 thì rỗng).
            if let w = wholeKind {
                if whole == 0 { return w == "0" ? "0" : (w == "?" ? " " : "") }
                return String(whole)
            }
            return whole == 0 ? "0" : String(whole)
        }
        let numStr = numWidth > 0 ? String(p).padLeft(to: numWidth, with: " ") : String(p)
        let denStr = denWidth > 0 ? String(q).padRight(to: denWidth, with: " ") : String(q)
        if let w = wholeKind {
            let wholeStr: String
            if whole == 0 { wholeStr = w == "0" ? "0" : (w == "?" ? " " : "") }
            else { wholeStr = String(whole) }
            return wholeStr + " " + numStr + "/" + denStr
        }
        return numStr + "/" + denStr
    }

    private static func formatNumberGeneric(_ v: Double, _ f: String, locale: FmtLocale = .en) -> String? {
        let groupSep: Character = locale == .vi ? "." : ","
        let decSep: Character = locale == .vi ? "," : "."
        // Tách phần tử: literal (đã xử lý) và các ký tự mẫu.
        enum P { case lit(String), digit(Character), point, comma, percent, general }
        var parts: [P] = []
        var chars = Array(f), i = 0
        while i < chars.count {
            let c = chars[i]
            switch c {
            case "\"":
                i += 1; var lit = ""
                while i < chars.count, chars[i] != "\"" { lit.append(chars[i]); i += 1 }
                parts.append(.lit(lit))
            case "\\":
                i += 1
                if i < chars.count { parts.append(.lit(String(chars[i]))) }
            case "_":
                i += 1; parts.append(.lit(" "))
            case "*": i += 1
            case "0", "#", "?": parts.append(.digit(c))
            case ".": parts.append(.point)
            case ",": parts.append(.comma)
            case "%": parts.append(.percent)
            case "G", "g":
                // Từ khóa General (không phân biệt hoa/thường): in số theo General.
                let rest = String(chars[i...]).lowercased()
                if rest.hasPrefix("general") { parts.append(.general); i += 7; continue }
                parts.append(.lit(String(c)))
            default: parts.append(.lit(String(c)))
            }
            i += 1
        }
        chars = []
        guard let first = parts.firstIndex(where: { if case .digit = $0 { return true }; return false }),
              let last = parts.lastIndex(where: { if case .digit = $0 { return true }; return false }) else {
            // Không có chỗ chứa chữ số: chỉ in literal (+ General nếu có).
            return parts.map {
                switch $0 {
                case .lit(let s): return s
                case .percent: return "%"
                case .general: return FormulaEvaluator.text(.number(v))
                default: return ""
                }
            }.joined()
        }
        var prefix = "", suffix = ""
        var percents = 0
        for (k, p) in parts.enumerated() {
            switch p {
            case .lit(let s): if k < first { prefix += s } else if k > last { suffix += s }
            case .percent:
                percents += 1
                if k < first { prefix += "%" } else if k > last { suffix += "%" }
            case .general:
                let g = FormulaEvaluator.text(.number(v))
                if k < first { prefix += g } else if k > last { suffix += g }
            case .comma: if k < first { prefix.append(groupSep) } else if k > last { /* dấu phẩy chia nghìn ở cuối: tỉ lệ, xem trailingCommas ở dưới */ }
            case .point: if k < first { prefix.append(decSep) } else if k > last { suffix.append(decSep) }
            default: break
            }
        }
        // Dấu phẩy sau chữ số cuối cùng: mỗi dấu chia 1000 (Excel: "#,##0," "0.0,,").
        // Mẫu phần nguyên: chữ số + literal xen kẽ ("000-0000", "(###) ###-####") + dấu phẩy.
        enum IP { case digit(Character), lit(String), comma }
        var intPat: [IP] = [], fracPat: [Character] = []
        var seenPoint = false, thousands = false, hasIntLit = false
        for p in parts[first...last] {
            switch p {
            case .digit(let c): if seenPoint { fracPat.append(c) } else { intPat.append(.digit(c)) }
            case .point: seenPoint = true
            case .comma: if !seenPoint { thousands = true; intPat.append(.comma) }
            case .lit(let s):
                if seenPoint { return nil }
                if !s.isEmpty { hasIntLit = true; intPat.append(.lit(s)) }
            case .percent: break
            case .general: return nil
            }
        }
        var scaled = v
        var trailingCommas = 0
        for p in parts[(last + 1)...] { if case .comma = p { trailingCommas += 1 } }
        for _ in 0..<trailingCommas { scaled /= 1000 }
        for _ in 0..<percents { scaled *= 100 }
        let r = FormulaEvaluator.round(scaled, digits: fracPat.count)
        var str = String(format: "%.\(fracPat.count)f", abs(r))
        var intStr = str, fracStr = ""
        if let dot = str.firstIndex(of: ".") { intStr = String(str[..<dot]); fracStr = String(str[str.index(after: dot)...]) }
        let minInt = intPat.filter { if case .digit(let c) = $0, c == "0" { return true }; return false }.count
        if intStr == "0" && minInt == 0 { intStr = "" }
        while intStr.count < minInt { intStr = "0" + intStr }
        if hasIntLit {
            // Ráp chữ số vào mẫu từ phải sang trái; literal giữ đúng vị trí;
            // '#' thiếu chữ số thì rỗng, '0' thì '0', '?' thì khoảng trắng; thừa thì dồn trái.
            var digits = Array(intStr)
            var out = ""
            for tok in intPat.reversed() {
                switch tok {
                case .digit(let c):
                    if let d = digits.popLast() { out.append(d) }
                    else if c == "0" { out.append("0") }
                    else if c == "?" { out.append(" ") }
                case .lit(let s): out.append(contentsOf: s)
                case .comma: out.append(groupSep)
                }
            }
            while let d = digits.popLast() { out.append(d) }
            intStr = String(out.reversed())
        } else if thousands, intStr.count > 3 {
            var g = "", n = 0
            for ch in intStr.reversed() {
                if n > 0 && n % 3 == 0 { g.append(groupSep) }
                g.append(ch); n += 1
            }
            intStr = String(g.reversed())
        }
        let minFrac = (fracPat.lastIndex(of: "0") ?? -1) + 1
        while fracStr.count > minFrac, fracStr.hasSuffix("0") { fracStr.removeLast() }
        str = intStr + (seenPoint ? String(decSep) : "") + fracStr
        // Âm làm tròn về 0 vẫn mang dấu - nếu giá trị gốc âm: Excel in "-0"; ở đây người gọi chỉ truyền |x| cho phần âm.
        return prefix + str + suffix
    }

    // MARK: Ngày giờ

    private enum DT {
        case y4, y2, mmmm, mmm, mm, m, dddd, ddd, dd, d, hh, h, nn, n, ss, s, ampm, amp, monthInitial,
             elapsedH(Int), elapsedM(Int), elapsedS(Int), ssFrac(Int), lit(String)
    }

    private static func tokenizeDate(_ f: String) -> [DT] {
        let c = Array(f)
        var out: [DT] = []
        var i = 0
        func run(_ ch: Character) -> Int { var n = 0; while i + n < c.count, c[i + n].lowercased() == ch.lowercased() { n += 1 }; return n }
        while i < c.count {
            let ch = c[i]
            switch ch.lowercased() {
            case "y": let n = run("y"); out.append(n >= 3 ? .y4 : .y2); i += n
            case "m": let n = run("m"); out.append(n == 1 ? .m : n == 2 ? .mm : n == 3 ? .mmm : n == 4 ? .mmmm : .monthInitial); i += n
            case "d": let n = run("d"); out.append(n == 1 ? .d : n == 2 ? .dd : n == 3 ? .ddd : .dddd); i += n
            case "h": let n = run("h"); out.append(n == 1 ? .h : .hh); i += n
            case "s":
                let n = run("s")
                // Giây thập phân: "ss.00" (Excel: phần lẻ giây, làm tròn).
                var j = i + n
                if j < c.count, c[j] == "." {
                    var k = j + 1
                    while k < c.count, c[k] == "0" { k += 1 }
                    if k > j + 1 { out.append(.ssFrac(k - j - 1)); i = k; continue }
                }
                out.append(n == 1 ? .s : .ss); i += n
            case "\"":
                i += 1; var lit = ""
                while i < c.count, c[i] != "\"" { lit.append(c[i]); i += 1 }
                i += 1; out.append(.lit(lit))
            case "\\":
                if i + 1 < c.count { out.append(.lit(String(c[i + 1]))) }
                i += 2
            case "[":
                var j = i + 1
                while j < c.count, c[j] != "]" { j += 1 }
                let inner = j < c.count ? String(c[(i + 1)..<j]).lowercased() : ""
                if let k = inner.first, "hms".contains(k), inner.allSatisfy({ $0 == k }) {
                    out.append(k == "h" ? .elapsedH(inner.count) : k == "m" ? .elapsedM(inner.count) : .elapsedS(inner.count))
                    i = j + 1
                } else { out.append(.lit("[")); i += 1 }
            case "a":
                let rest = String(c[i...]).uppercased()
                if rest.hasPrefix("AM/PM") { out.append(.ampm); i += 5 }
                else if rest.hasPrefix("A/P") { out.append(.amp); i += 3 }
                else { out.append(.lit(String(ch))); i += 1 }
            default: out.append(.lit(String(ch))); i += 1
            }
        }
        // m/mm ngay sau h hoặc ngay trước s là phút (kể cả sau [h]).
        for k in out.indices {
            if case .m = out[k], isMinute(out, k) { out[k] = .n }
            else if case .mm = out[k], isMinute(out, k) { out[k] = .nn }
        }
        return out
    }

    private static func isMinute(_ t: [DT], _ k: Int) -> Bool {
        var j = k - 1
        while j >= 0 {
            if case .lit = t[j] { j -= 1; continue }
            if case .h = t[j] { return true }
            if case .hh = t[j] { return true }
            if case .elapsedH = t[j] { return true }
            break
        }
        j = k + 1
        while j < t.count {
            if case .lit = t[j] { j += 1; continue }
            if case .s = t[j] { return true }
            if case .ss = t[j] { return true }
            if case .elapsedS = t[j] { return true }
            if case .ssFrac = t[j] { return true }
            break
        }
        return false
    }

    private static func formatDate(_ x: Double, _ f: String, locale: FmtLocale = .en) -> String? {
        let toks = tokenizeDate(f)
        let hasElapsed = toks.contains { if case .elapsedH = $0 { return true }; if case .elapsedM = $0 { return true }; if case .elapsedS = $0 { return true }; return false }
        let fracDigits = toks.compactMap { if case .ssFrac(let d) = $0 { return d }; return nil }.first
        var day = Int(x.rounded(.down))
        var rem: Int
        var fracInt = 0
        if let d = fracDigits {
            // Giây thập phân: làm tròn tổng số giây tới d chữ số rồi tách (có nhớ).
            let total = (hasElapsed ? x * 86400 : (x - Double(day)) * 86400)
            let scale = pow(10.0, Double(d))
            let scaled = (total * scale).rounded()
            var secsInt = Int(scaled / scale)
            fracInt = Int(scaled) % Int(scale)
            if !hasElapsed, secsInt >= 86400 { secsInt -= 86400; day += 1 }
            rem = secsInt
        } else if hasElapsed {
            rem = Int((x * 86400).rounded())
        } else {
            var secs = Int(((x - Double(day)) * 86400).rounded())
            if secs >= 86400 { secs -= 86400; day += 1 }
            rem = secs
        }
        let needDate = toks.contains {
            switch $0 {
            case .y4, .y2, .mmmm, .mmm, .mm, .m, .dddd, .ddd, .dd, .d, .monthInitial: return true
            default: return false
            }
        }
        var c: (year: Int, month: Int, day: Int)? = nil
        if needDate { guard let cc = ExcelDate.civil(fromSerial: day) else { return nil }; c = (cc.year, cc.month, cc.day) }
        let hasAmPm = toks.contains { if case .ampm = $0 { return true }; if case .amp = $0 { return true }; return false }
        func p2(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
        var out = ""
        for t in toks {
            switch t {
            case .y4: out += String(format: "%04d", c!.year)
            case .y2: out += p2(c!.year % 100)
            case .mmmm: out += locale == .vi ? monthNamesVi[c!.month - 1] : monthNames[c!.month - 1]
            case .mmm: out += locale == .vi ? monthNamesShortVi[c!.month - 1] : String(monthNames[c!.month - 1].prefix(3))
            case .monthInitial:
                let name = locale == .vi ? monthNamesVi[c!.month - 1] : monthNames[c!.month - 1]
                out += String(name.prefix(1))
            case .mm: out += p2(c!.month)
            case .m: out += String(c!.month)
            case .dddd: out += locale == .vi ? dayNamesVi[ExcelDate.weekday(day) - 1] : dayNames[ExcelDate.weekday(day) - 1]
            case .ddd: out += locale == .vi ? dayNamesShortVi[ExcelDate.weekday(day) - 1] : String(dayNames[ExcelDate.weekday(day) - 1].prefix(3))
            case .dd: out += p2(c!.day)
            case .d: out += String(c!.day)
            case .hh: out += p2(hasAmPm ? ((rem / 3600 + 11) % 12 + 1) : rem / 3600)
            case .h: out += String(hasAmPm ? ((rem / 3600 + 11) % 12 + 1) : rem / 3600)
            case .nn: out += p2((rem % 3600) / 60)
            case .n: out += String((rem % 3600) / 60)
            case .ss: out += p2(rem % 60)
            case .s: out += String(rem % 60)
            case .ssFrac(let d):
                out += p2(rem % 60) + "." + String(fracInt).padLeft(to: d, with: "0")
            case .elapsedH(let w): let h = rem / 3600; rem %= 3600; out += String(h).padLeft(to: w, with: "0")
            case .elapsedM(let w): let m = rem / 60; rem %= 60; out += String(m).padLeft(to: w, with: "0")
            case .elapsedS(let w): out += String(rem).padLeft(to: w, with: "0"); rem = 0
            case .ampm: out += locale == .vi ? (rem / 3600 < 12 ? "SA" : "CH") : (rem / 3600 < 12 ? "AM" : "PM")
            case .amp: out += locale == .vi ? (rem / 3600 < 12 ? "S" : "C") : (rem / 3600 < 12 ? "A" : "P")
            case .lit(let s): out += s
            }
        }
        return out
    }
}

private extension String {
    /// Đệm trái/phải tới độ dài tối thiểu (dùng cho mũ khoa học, tử/mẫu phân số).
    func padLeft(to length: Int, with ch: Character) -> String {
        count >= length ? self : String(repeating: ch, count: length - count) + self
    }

    func padRight(to length: Int, with ch: Character) -> String {
        count >= length ? self : self + String(repeating: ch, count: length - count)
    }
}
