import Foundation

/// Ghi JSON cho phản hồi của bridge. `JSONSerialization` của Foundation mã nguồn mở (Linux, Windows) chuyển mọi giá trị
/// qua kiểu Objective-C trước khi ghi: đọc 1.000 hàng × 7 cột thì gần 3/4 thời gian nằm ở đó. Bộ ghi này đi thẳng từ kiểu
/// Swift ra byte; kiểu không quen thì vẫn nhờ `JSONSerialization` nên nội dung phản hồi không đổi.
enum FastJSON {
    struct Unsupported: Error {}

    static func data(_ object: [String: Any]) throws -> Data {
        var out: [UInt8] = []
        out.reserveCapacity(4096)
        try write(object, into: &out)
        return Data(out)
    }

    private static func write(_ value: Any, into out: inout [UInt8]) throws {
        let type = type(of: value)
        if type == String.self {
            write(string: value as! String, into: &out)
        } else if type == Int.self {
            out.append(contentsOf: String(value as! Int).utf8)
        } else if type == Double.self {
            try write(double: value as! Double, into: &out)
        } else if type == Bool.self {
            out.append(contentsOf: (value as! Bool) ? "true".utf8 : "false".utf8)
        } else if type == [String: Any].self {
            try write(value as! [String: Any], into: &out)
        } else if type == [[String: Any]].self {
            try write(value as! [[String: Any]], into: &out) { try write($0, into: &$1) }
        } else if type == [Any].self {
            try write(value as! [Any], into: &out) { try write($0, into: &$1) }
        } else if type == [String].self {
            try write(value as! [String], into: &out) { write(string: $0, into: &$1) }
        } else if value is NSNull {
            out.append(contentsOf: "null".utf8)
        } else {
            // Kiểu khác ([Int], NSNumber từ `id` của yêu cầu, từ điển lồng kiểu cụ thể…): bọc mảng rồi bỏ ngoặc ngoài.
            guard JSONSerialization.isValidJSONObject([value]) else { throw Unsupported() }
            out.append(contentsOf: try JSONSerialization.data(withJSONObject: [value]).dropFirst().dropLast())
        }
    }

    private static func write(_ object: [String: Any], into out: inout [UInt8]) throws {
        out.append(0x7B)
        var first = true
        for (key, value) in object {
            if !first { out.append(0x2C) }
            first = false
            write(string: key, into: &out)
            out.append(0x3A)
            try write(value, into: &out)
        }
        out.append(0x7D)
    }

    private static func write<T>(_ array: [T], into out: inout [UInt8], _ element: (T, inout [UInt8]) throws -> Void) throws {
        out.append(0x5B)
        for (index, item) in array.enumerated() {
            if index > 0 { out.append(0x2C) }
            try element(item, &out)
        }
        out.append(0x5D)
    }

    private static func write(double value: Double, into out: inout [UInt8]) throws {
        guard value.isFinite else { throw Unsupported() } // JSON không có NaN/vô cực
        if value == value.rounded(), abs(value) < 1e15 {
            out.append(contentsOf: String(Int64(value)).utf8)
        } else {
            out.append(contentsOf: "\(value)".utf8) // dạng ngắn nhất đọc lại đúng từng bit
        }
    }

    private static let hex = Array("0123456789abcdef".utf8)

    private static func write(string: String, into out: inout [UInt8]) {
        out.append(0x22)
        var string = string
        string.withUTF8 { bytes in
            var start = 0
            for index in 0..<bytes.count {
                let byte = bytes[index]
                guard byte < 0x20 || byte == 0x22 || byte == 0x5C else { continue }
                out.append(contentsOf: bytes[start..<index])
                start = index + 1
                switch byte {
                case 0x22: out.append(contentsOf: [0x5C, 0x22])
                case 0x5C: out.append(contentsOf: [0x5C, 0x5C])
                case 0x0A: out.append(contentsOf: [0x5C, 0x6E])
                case 0x0D: out.append(contentsOf: [0x5C, 0x72])
                case 0x09: out.append(contentsOf: [0x5C, 0x74])
                default: out.append(contentsOf: [0x5C, 0x75, 0x30, 0x30, hex[Int(byte >> 4)], hex[Int(byte & 15)]])
                }
            }
            out.append(contentsOf: bytes[start...])
        }
        out.append(0x22)
    }
}
