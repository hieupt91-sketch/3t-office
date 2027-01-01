/// Phân tích tĩnh: công thức nào CHẮC CHẮN chỉ trả một giá trị (không bao giờ tràn).
///
/// Engine tìm neo tràn mỗi khi đọc một vùng. Nếu coi mọi công thức đều có thể tràn thì mỗi lần đọc phải tính thử mọi
/// công thức nằm trên-trái vùng đó, tức O(F²) (2.000 hàng `SUM(B1:B10)` mất gần 6 giây). Phần lớn công thức thật (cộng,
/// SUM, IF, VLOOKUP theo từng hàng) không tràn được, nên loại chúng ra trước.
///
/// Chỉ được sai về phía "có thể tràn": mọi thứ không có trong danh sách đều trả `false`.
extension FormulaExpr {
    var isAlwaysSingleValue: Bool {
        switch self {
        case .number, .string, .bool, .error, .cell, .empty, .emptyValue: return true
        case .unary(_, let e), .percent(let e): return e.isAlwaysSingleValue
        case .binary(_, let a, let b): return a.isAlwaysSingleValue && b.isAlwaysSingleValue
        case .call(let name, let args): return Self.callIsSingleValue(name.uppercased(), args)
        default: return false
        }
    }

    private static func callIsSingleValue(_ name: String, _ args: [FormulaExpr]) -> Bool {
        func single(_ indices: Int...) -> Bool { indices.allSatisfy { $0 >= args.count || args[$0].isAlwaysSingleValue } }
        switch name {
        // Gộp mọi đối số về một giá trị, dù đối số là vùng hay mảng.
        case "SUM", "SUMSQ", "PRODUCT", "COUNT", "COUNTA", "AVERAGE", "AVERAGEA", "MAX", "MAXA", "MIN", "MINA", "MEDIAN",
             "STDEV", "STDEV.S", "STDEV.P", "STDEVP", "VAR", "VAR.S", "VAR.P", "VARP", "SUMPRODUCT", "AND", "OR", "XOR",
             "CONCAT", "ROWS", "COLUMNS":
            return true
        // Vùng ở vị trí này gộp lại, tiêu chí phải là một giá trị.
        case "SUMIF", "COUNTIF", "AVERAGEIF": return single(1)
        case "COUNTIFS": return args.indices.allSatisfy { $0 % 2 == 0 || args[$0].isAlwaysSingleValue }
        case "SUMIFS", "AVERAGEIFS", "MAXIFS", "MINIFS":
            return args.indices.allSatisfy { $0 == 0 || $0 % 2 == 1 || args[$0].isAlwaysSingleValue }
        case "LARGE", "SMALL", "PERCENTILE", "QUARTILE": return single(1)
        case "SUBTOTAL": return single(0)
        case "TEXTJOIN": return single(0, 1)
        case "RANK", "RANK.EQ", "MATCH": return single(0, 2)
        case "VLOOKUP", "HLOOKUP": return single(0, 2, 3)
        case "INDEX":
            // Chỉ số 0 trả cả hàng/cột, nên chỉ nhận MATCH hoặc số dương viết thẳng, và đủ chỉ số cho vùng hai chiều.
            guard args.count == 2 || args.count == 3, case .range(_, let r) = args[0] else { return false }
            let oneLine = r.start.row == r.end.row || r.start.column == r.end.column
            guard oneLine || args.count == 3 else { return false }
            return args.dropFirst().allSatisfy { index in
                switch index {
                case .number(let n): return n >= 1
                case .call(let inner, _): return inner.uppercased() == "MATCH" && index.isAlwaysSingleValue
                default: return false
                }
            }
        // Hàm vô hướng: chỉ tràn khi có đối số là mảng.
        case "IF", "IFERROR", "IFNA", "IFS", "SWITCH", "NOT", "TRUE", "FALSE", "NA", "ISBLANK", "ISNUMBER", "ISTEXT", "ISERROR", "ISNA",
             "ISERR", "ISLOGICAL", "ISNONTEXT", "ROUND", "ROUNDUP", "ROUNDDOWN", "INT", "TRUNC", "ABS", "SIGN", "MOD",
             "POWER", "SQRT", "EXP", "LN", "LOG", "LOG10", "PI", "SIN", "COS", "TAN", "QUOTIENT", "CEILING", "FLOOR",
             "MROUND", "EVEN", "ODD", "LEFT", "RIGHT", "MID", "LEN", "TRIM", "CLEAN", "UPPER", "LOWER", "PROPER", "EXACT", "FIND",
             "SEARCH", "SUBSTITUTE", "REPLACE", "REPT", "CHAR", "CODE", "UNICHAR", "UNICODE", "TEXT", "VALUE", "CONCATENATE",
             "DATE", "TIME", "YEAR", "MONTH", "DAY", "HOUR", "MINUTE", "SECOND", "TODAY", "NOW", "WEEKDAY", "WEEKNUM",
             "DATEVALUE", "TIMEVALUE", "EDATE", "EOMONTH", "DATEDIF", "DAYS", "PMT", "PV", "FV", "NPER", "RATE", "IPMT", "PPMT":
            return args.allSatisfy(\.isAlwaysSingleValue)
        default: return false
        }
    }
}
