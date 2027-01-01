/// Dạng công thức phải nằm trong tệp XLSX, từ dạng người dùng gõ.
extension FormulaRewriter {
    /// Bỏ "=" ở đầu và đổi cách viết tắt "hàng này" của tham chiếu bảng sang dạng tệp:
    /// `Bang[@Gia]` thành `Bang[[#This Row],[Gia]]`, `Bang[@[Gia Ban]]` thành `Bang[[#This Row],[Gia Ban]]`,
    /// `Bang[@[A]:[B]]` thành `Bang[[#This Row],[A]:[B]]`, `Bang[@]` thành `Bang[#This Row]`.
    /// `@` chỉ là cách Excel hiển thị; ghi nguyên văn vào tệp thì Excel báo tệp hỏng.
    /// Chữ trong nháy kép, tên trang tính trong nháy đơn và mọi phần khác giữ nguyên từng ký tự.
    public static func fileText(of formula: String) -> String {
        let text = formula.hasPrefix("=") ? String(formula.dropFirst()) : formula
        guard text.contains("[@") else { return text }
        let source = Array(text.unicodeScalars)
        var out = String.UnicodeScalarView()
        var i = 0
        while i < source.count {
            let c = source[i]
            if c == "\"" || c == "'" {
                // Nháy gấp đôi bên trong được đọc như hai đoạn liền nhau, kết quả vẫn nguyên văn.
                var end = i + 1
                while end < source.count, source[end] != c { end += 1 }
                out.append(contentsOf: source[i..<min(end + 1, source.count)])
                i = end + 1
            } else if c == "[", let end = closingBracket(source, from: i) {
                let inner = source[(i + 1)..<end]
                if inner.first == "@", i > 0, isNameScalar(source[i - 1]) {
                    let column = inner.dropFirst()
                    if column.isEmpty {
                        out.append(contentsOf: "[#This Row]".unicodeScalars)
                    } else {
                        out.append(contentsOf: "[[#This Row],".unicodeScalars)
                        if column.first == "[" {
                            out.append(contentsOf: column)
                        } else {
                            out.append("["); out.append(contentsOf: column); out.append("]")
                        }
                        out.append("]")
                    }
                } else {
                    out.append(contentsOf: source[i...end])
                }
                i = end + 1
            } else {
                out.append(c)
                i += 1
            }
        }
        return String(out)
    }

    /// Ngoặc đóng khớp với `[` ở `start`. Trong tên cột, `'` thoát ký tự ngay sau nó (`'[`, `']`, `'#`, `''`).
    private static func closingBracket(_ source: [Unicode.Scalar], from start: Int) -> Int? {
        var depth = 0
        var i = start
        while i < source.count {
            switch source[i] {
            case "'": i += 1
            case "[": depth += 1
            case "]":
                depth -= 1
                if depth == 0 { return i }
            default: break
            }
            i += 1
        }
        return nil
    }

    private static func isNameScalar(_ c: Unicode.Scalar) -> Bool {
        c == "_" || c == "." || c == "\\" || c == "?" || c.properties.isAlphabetic || c.properties.numericType != nil
            || c.properties.generalCategory == .nonspacingMark
    }
}
