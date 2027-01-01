import Foundation
import OOXMLPackage

/// Đọc ô của một trang tính THEO CỬA SỔ HÀNG mà không dựng DOM cho cả sheet.
///
/// `Worksheet` dựng cây XML cho toàn bộ `sheetN.xml` — với sheet lớn, lần chạm ô đầu tiên tốn
/// hàng trăm MB và vài giây. Bộ đọc này quét byte thô một lượt để lập chỉ mục vị trí từng `<row>`,
/// rồi chỉ parse đúng các hàng được hỏi (bằng chính bộ parser và bộ giải mã ô của `Worksheet`,
/// nên kết quả giống hệt đường DOM).
///
/// - Chỉ ĐỌC. Là ảnh chụp byte của sheet tại lúc tạo: sửa sheet sau đó thì tạo bộ đọc mới.
/// - Bộ nhớ: byte thô của sheet + ~16 byte/hàng cho chỉ mục + DOM của cửa sổ đang đọc.
///
/// Giả định (đúng với tệp Excel / LibreOffice / OOXMLKit ghi ra): các `<row>` là con trực tiếp của
/// `<sheetData>` và dùng cùng tiền tố namespace với phần tử gốc; chuỗi `<row` không xuất hiện
/// trong CDATA/chú thích bên trong `sheetData`.
public final class SheetRowReader {
    public let workbook: Workbook
    public let part: PartName

    let data: Data
    let rootOpenTag: Data
    let prefix: [UInt8] // tiền tố namespace của phần tử gốc kèm ":" (rỗng nếu không có)
    private(set) var rowStarts: [Int] = []
    private(set) var rowNumbers: [Int] = []
    private(set) var sheetDataEnd = 0 // offset kết thúc vùng hàng (đầu thẻ đóng sheetData)
    private(set) var ascending = true
    /// Offset ngay sau thẻ mở của phần tử gốc, đầu thẻ `<sheetData`, và ngay sau thẻ mở `<sheetData …>`.
    private(set) var rootOpenEnd = 0
    private(set) var sheetDataOpenStart = 0
    private(set) var sheetDataOpenEnd = 0
    /// `<sheetData/>` tự đóng (không có hàng nào và không có thẻ đóng riêng).
    private(set) var sheetDataSelfClosing = false
    /// Có hàng không ghi thuộc tính `r` (số hàng ngầm định theo vị trí).
    private(set) var hasImplicitRowNumbers = false
    private var sharedMasters: [String: (ref: CellReference, formula: String)]?
    private var boundsCache: (lastRow: Int, lastColumn: Int)?
    private var usedBoundsCache: (firstRow: Int, firstColumn: Int, lastRow: Int, lastColumn: Int)?

    init(workbook: Workbook, part: PartName) throws {
        self.workbook = workbook
        self.part = part
        data = try workbook.package.data(of: part)
        var open = Data()
        var pfx: [UInt8] = []
        var starts: [Int] = []
        var numbers: [Int] = []
        var end = 0
        var asc = true
        var rootOpenEndOffset = 0, sdOpenStart = 0, sdOpenEnd = 0
        var selfClosing = false
        var implicitRows = false
        var failure: String?
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let b = raw.bindMemory(to: UInt8.self)
            let n = b.count
            // 1) Thẻ mở của phần tử gốc (bỏ qua khai báo XML, chú thích, DOCTYPE).
            var i = 0
            var rootStart = -1
            while i < n {
                guard let lt = SheetRowReader.indexOf(0x3C, in: b, from: i, to: n) else { break }
                if lt + 1 < n, b[lt + 1] == 0x3F || b[lt + 1] == 0x21 { // <? hoặc <!
                    guard let gt = SheetRowReader.indexOf(0x3E, in: b, from: lt, to: n) else { break }
                    i = gt + 1
                    continue
                }
                rootStart = lt
                break
            }
            guard rootStart >= 0, let rootEnd = SheetRowReader.tagEnd(in: b, from: rootStart, to: n) else {
                failure = "không tìm thấy phần tử gốc"
                return
            }
            open = Data(b[rootStart...rootEnd])
            rootOpenEndOffset = rootEnd + 1
            var nameEnd = rootStart + 1
            while nameEnd < rootEnd, !SheetRowReader.isDelimiter(b[nameEnd]) { nameEnd += 1 }
            let name = Array(b[(rootStart + 1)..<nameEnd])
            if let colon = name.firstIndex(of: 0x3A) { pfx = Array(name[...colon]) }

            // 2) Vùng sheetData.
            let sdOpen = [0x3C] + pfx + Array("sheetData".utf8)
            guard let sd = SheetRowReader.find(sdOpen, in: b, from: rootEnd + 1, to: n, boundaryAfter: true),
                  let sdTagEnd = SheetRowReader.tagEnd(in: b, from: sd, to: n) else {
                failure = "thiếu sheetData"
                return
            }
            sdOpenStart = sd
            sdOpenEnd = sdTagEnd + 1
            if b[sdTagEnd - 1] == 0x2F { // <sheetData/>
                end = sdTagEnd + 1
                selfClosing = true
                return
            }
            let sdClose = [0x3C, 0x2F] + pfx + Array("sheetData".utf8)
            end = SheetRowReader.find(sdClose, in: b, from: sdTagEnd + 1, to: n, boundaryAfter: true) ?? n

            // 3) Chỉ mục hàng.
            let rowOpen = [0x3C] + pfx + Array("row".utf8)
            var pos = sdTagEnd + 1
            var next = 1
            while let r = SheetRowReader.find(rowOpen, in: b, from: pos, to: end, boundaryAfter: true) {
                let te = SheetRowReader.tagEnd(in: b, from: r, to: end) ?? (end - 1)
                let explicit = SheetRowReader.rowNumber(in: b, from: r + rowOpen.count, to: te)
                if explicit == nil { implicitRows = true }
                let number = explicit ?? next
                if let last = numbers.last, number <= last { asc = false }
                starts.append(r)
                numbers.append(number)
                next = number + 1
                pos = te + 1
            }
        }
        if let failure { throw PackageError.invalidPart(part, failure) }
        rootOpenTag = open
        prefix = pfx
        rowStarts = starts
        rowNumbers = numbers
        sheetDataEnd = end
        ascending = asc
        rootOpenEnd = rootOpenEndOffset
        sheetDataOpenStart = sdOpenStart
        sheetDataOpenEnd = sdOpenEnd
        sheetDataSelfClosing = selfClosing
        hasImplicitRowNumbers = implicitRows
    }

    // MARK: Thông tin

    /// Số phần tử `<row>` có trong sheet.
    public var rowCount: Int { rowStarts.count }

    /// Số hàng lớn nhất có dữ liệu (0 nếu sheet trống).
    public var lastRowNumber: Int { ascending ? (rowNumbers.last ?? 0) : (rowNumbers.max() ?? 0) }

    // MARK: Đọc

    /// Mọi ô trong các hàng `rows` (đánh số từ 1), theo thứ tự trong tệp.
    public func cells(inRows rows: ClosedRange<Int>) throws -> [Cell] {
        try cells(inRows: rows, columns: nil)
    }

    /// Mọi ô trong `rows` nhưng CHỈ thuộc `columns` — ô ngoài vùng không được dựng DOM (xem `trimmedRowBytes`).
    /// Kết quả giống hệt việc lọc kết quả `cells(inRows:)` theo cột, chỉ nhanh hơn.
    public func cells(inRows rows: ClosedRange<Int>, inColumns columns: ClosedRange<Int>) throws -> [Cell] {
        try cells(inRows: rows, columns: columns)
    }

    /// Mọi ô thuộc vùng `range`.
    public func cells(in range: CellRange) throws -> [Cell] {
        let lo = min(range.start.row, range.end.row), hi = max(range.start.row, range.end.row)
        let c0 = min(range.start.column, range.end.column), c1 = max(range.start.column, range.end.column)
        return try cells(inRows: lo...hi, columns: c0...c1)
    }

    /// Ô đầu tiên trong `range` còn giá trị hoặc công thức (nil = vùng trống). Đọc từng cửa sổ hàng nên vùng cả trăm nghìn
    /// hàng cũng không dựng DOM một lúc.
    public func firstContentCell(in range: CellRange) throws -> CellReference? {
        guard !rowStarts.isEmpty else { return nil }
        let last = min(range.end.row, lastRowNumber)
        var row = range.start.row
        while row <= last {
            let window = row...min(row + 999, last)
            let cells = try cells(inRows: window, columns: range.start.column...range.end.column)
            if let hit = cells.first(where: { $0.value != .empty || $0.formula != nil }) { return hit.reference }
            row = window.upperBound + 1
        }
        return nil
    }

    public func cell(_ ref: CellReference) throws -> Cell? {
        try cells(inRows: ref.row...ref.row, columns: ref.column...ref.column).first
    }

    /// Mọi ô CÓ NỘI DUNG của sheet (có `<f>`, `<v>` hoặc `<is>`), theo thứ tự trong tệp — tương đương
    /// `Worksheet.contentCells` nhưng không dựng DOM cả sheet (M7 lát 302, #11 mục 3: đường tính lại
    /// `FormulaEngine(workbook:)` khỏi trả giá parse DOM 1,59 s/100k ô chỉ-có-định-dạng ở lát 300).
    /// Ô chỉ-có-định-dạng được bỏ TRƯỚC khi giải mã: byte đã bỏ các `<c …/>` tự đóng (không bao giờ có
    /// con), rồi sau parse vẫn lọc lại bằng đúng `Worksheet.hasContent` nên ngữ nghĩa khớp đường DOM
    /// kể cả ô `<c …></c>` rỗng đôi hay `<c>` lạ. Hàng cấu trúc lạ hoặc ô thiếu `r` thì đọc đủ bằng
    /// đường DOM đúng hàng đó (như `contentBounds()`).
    public func contentCells() throws -> [Cell] {
        guard !rowStarts.isEmpty else { return [] }
        var out: [Cell] = []
        for run in indexRuns(for: 1...lastRowNumber) {
            try decode(run, columns: nil, contentOnly: true, into: &out)
        }
        return out
    }

    /// Các công thức mảng (CSE) đọc được từ tệp: vùng + ô chủ + văn bản công thức của ô chủ — tương
    /// đương `Worksheet.arrayFormulas` nhưng không dựng DOM cả sheet (M7 lát 302). Quét byte tìm
    /// `<f t="array"` / `t="dataTable"` rồi chỉ parse những hàng chứa chúng, nên ô chủ có `<f>` rỗng
    /// (không có văn bản) vẫn bị bỏ như đường DOM.
    public func arrayFormulas() throws -> [(range: CellRange, master: CellReference, formula: String)] {
        var masterRows = Set<Int>()
        let starts = rowStarts
        let end = sheetDataEnd
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let b = raw.bindMemory(to: UInt8.self)
            guard let first = starts.first else { return }
            for needle in [Array("t=\"array\"".utf8), Array("t='array'".utf8),
                           Array("t=\"dataTable\"".utf8), Array("t='dataTable'".utf8)] {
                var pos = first
                while let hit = SheetRowReader.find(needle, in: b, from: pos, to: end, boundaryAfter: false) {
                    pos = hit + needle.count
                    var lo = 0, hi = starts.count
                    while lo < hi {
                        let mid = (lo + hi) / 2
                        if starts[mid] <= hit { lo = mid + 1 } else { hi = mid }
                    }
                    if lo > 0 { masterRows.insert(lo - 1) }
                }
            }
        }
        var out: [(range: CellRange, master: CellReference, formula: String)] = []
        for index in masterRows.sorted() {
            let parsed = try parse(index..<(index + 1))
            defer { withExtendedLifetime(parsed.document) {} }
            guard let row = parsed.rows.first else { continue }
            let r = rowNumbers[index]
            var nextCol = 1
            for c in row.children(NS.s, "c") {
                let ref: CellReference
                if let s = c.attribute("r"), let v = CellReference(s) { ref = v } else { ref = CellReference(column: nextCol, row: r) }
                nextCol = ref.column + 1
                guard let f = c.firstChild(NS.s, "f"),
                      f.attribute("t") == "array" || f.attribute("t") == "dataTable",
                      let rs = f.attribute("ref"), let range = CellRange(rs),
                      !f.textContent.isEmpty else { continue }
                out.append((range, ref, f.textContent))
            }
        }
        return out
    }

    /// Các hàng đang ẩn tay (thuộc tính `hidden="1"`) — tương đương `Worksheet.hiddenRows` nhưng
    /// quét byte thẻ mở từng `<row>` thay vì dựng DOM cả sheet (M7 lát 302).
    public func hiddenRows() throws -> [Int] {
        var out: [Int] = []
        let ok = data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Bool in
            let b = raw.bindMemory(to: UInt8.self)
            for i in 0..<rowStarts.count {
                let rs = rowStarts[i]
                let re = i + 1 < rowStarts.count ? rowStarts[i + 1] : sheetDataEnd
                guard let te = SheetRowReader.tagEnd(in: b, from: rs, to: re) else { return false }
                for needle in [Array("hidden=\"1\"".utf8), Array("hidden='1'".utf8)] {
                    if SheetRowReader.find(needle, in: b, from: rs, to: te + 1, boundaryAfter: false) != nil {
                        out.append(rowNumbers[i])
                        break
                    }
                }
            }
            return true
        }
        guard ok else { throw PackageError.invalidPart(part, "không đọc được thẻ <row>") }
        return out.sorted()
    }

    /// Id quan hệ (`r:id`) của các `<tablePart>` trong `<tableParts>` — để `FormulaEngine(workbook:)`
    /// nạp bảng mà không cần DOM của sheet (M7 lát 302). Parse phần đầu + đuôi của sheet như `layout()`.
    public func tablePartIds() throws -> [String] {
        let doc = try headTailDocument()
        return doc.root.firstChild(NS.s, "tableParts")?.children(NS.s, "tablePart").compactMap {
            $0.attribute("id", in: NS.r)
        } ?? []
    }

    private func cells(inRows rows: ClosedRange<Int>, columns: ClosedRange<Int>?) throws -> [Cell] {
        var out: [Cell] = []
        for run in indexRuns(for: rows) {
            try decode(run, columns: columns, contentOnly: false, into: &out)
        }
        return out
    }

    /// Các dải chỉ số hàng liên tiếp (trong chỉ mục) có số hàng thuộc `rows`.
    private func indexRuns(for rows: ClosedRange<Int>) -> [Range<Int>] {
        guard !rowStarts.isEmpty else { return [] }
        if ascending {
            let lo = lowerBound(rows.lowerBound)
            let hi = lowerBound(rows.upperBound + 1)
            return lo < hi ? [lo..<hi] : []
        }
        var runs: [Range<Int>] = []
        var start: Int?
        for (i, number) in rowNumbers.enumerated() {
            if rows.contains(number) {
                if start == nil { start = i }
            } else if let s = start {
                runs.append(s..<i)
                start = nil
            }
        }
        if let s = start { runs.append(s..<rowNumbers.count) }
        return runs
    }

    /// Chỉ số đầu tiên có số hàng >= `number` (chỉ dùng khi số hàng tăng dần).
    func lowerBound(_ number: Int) -> Int {
        var lo = 0, hi = rowNumbers.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if rowNumbers[mid] < number { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }

    func byteRange(of run: Range<Int>) -> Range<Int> {
        let end = run.upperBound < rowStarts.count ? rowStarts[run.upperBound] : sheetDataEnd
        return rowStarts[run.lowerBound]..<end
    }

    /// Dựng DOM nhỏ chỉ chứa các hàng của `run` (bọc trong thẻ gốc thật để giữ đúng namespace).
    /// Trả cả tài liệu: phần tử con chỉ giữ tham chiếu yếu tới cha, nên người gọi phải giữ tài liệu
    /// sống trong lúc đọc thì việc tra namespace qua tổ tiên mới đúng.
    func parse(_ run: Range<Int>) throws -> (document: XDocument, rows: [XElement]) {
        try parse(bytes: byteRange(of: run))
    }

    /// Như `parse(_:)` nhưng cho một khoảng byte bất kỳ nằm trong `sheetData` (rỗng = sheetData không có hàng).
    func parse(bytes: Range<Int>) throws -> (document: XDocument, rows: [XElement]) {
        try parse(rawRows: data.subdata(in: (data.startIndex + bytes.lowerBound)..<(data.startIndex + bytes.upperBound)))
    }

    /// Như `parse(bytes:)` nhưng từ các byte hàng đã chuẩn bị sẵn (ví dụ đã bỏ các ô ngoài cột cần đọc).
    func parse(rawRows: Data) throws -> (document: XDocument, rows: [XElement]) {
        let p = String(decoding: prefix, as: UTF8.self)
        var doc = Data(capacity: rootOpenTag.count + rawRows.count + 64)
        doc.append(rootOpenTag)
        doc.append(Data("<\(p)sheetData>".utf8))
        doc.append(rawRows)
        doc.append(Data("</\(p)sheetData>".utf8))
        let rootName = String(decoding: rootOpenTag.dropFirst().prefix { !SheetRowReader.isDelimiter($0) }, as: UTF8.self)
        doc.append(Data("</\(rootName)>".utf8))
        let parsed: XDocument
        do {
            parsed = try XDocument(data: doc)
        } catch {
            throw PackageError.invalidPart(part, "\(error)")
        }
        return (parsed, parsed.root.firstChild(NS.s, "sheetData")?.children(NS.s, "row") ?? [])
    }

    /// Byte của các hàng trong `run` sau khi BỎ các ô nằm ngoài `columns` (không dựng DOM cho chúng). Hàng rộng 16.384 ô trống
    /// có định dạng mà chỉ cần 26 cột: parse đủ ~1 s cho 60 hàng, sau khi bỏ chỉ còn vài chục ms. Mỗi ô được xét riêng theo
    /// cột trong thuộc tính `r` (không giả định thứ tự ô trong hàng). Trả nil (người gọi parse đầy đủ) nếu có ô thiếu `r`
    /// hoặc cấu trúc lạ — kết quả luôn giống đường parse đầy đủ.
    private func trimmedRowBytes(_ run: Range<Int>, columns: ClosedRange<Int>) -> Data? {
        let cOpen: [UInt8] = [0x3C] + prefix + [0x63] // "<c"
        let cClose: [UInt8] = [0x3C, 0x2F] + prefix + [0x63, 0x3E] // "</c>"
        return data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Data? in
            let b = raw.bindMemory(to: UInt8.self)
            var out = Data()
            for i in run {
                let rs = rowStarts[i]
                let re = i + 1 < rowStarts.count ? rowStarts[i + 1] : sheetDataEnd
                guard let te = SheetRowReader.tagEnd(in: b, from: rs, to: re) else { return nil }
                if b[te - 1] == 0x2F { out.append(b.baseAddress! + rs, count: re - rs); continue } // <row …/>
                out.append(b.baseAddress! + rs, count: te + 1 - rs)
                var pos = te + 1
                var lastEnd = pos
                while let c = SheetRowReader.find(cOpen, in: b, from: pos, to: re, boundaryAfter: true) {
                    guard let ct = SheetRowReader.tagEnd(in: b, from: c, to: re) else { return nil }
                    let cellEnd: Int
                    if b[ct - 1] == 0x2F {
                        cellEnd = ct + 1
                    } else {
                        guard let close = SheetRowReader.find(cClose, in: b, from: ct, to: re, boundaryAfter: false) else { return nil }
                        cellEnd = close + cClose.count
                    }
                    guard let col = SheetRowReader.cellColumn(in: b, from: c + cOpen.count, to: ct) else { return nil }
                    if columns.contains(col) { out.append(b.baseAddress! + c, count: cellEnd - c) }
                    pos = cellEnd
                    lastEnd = cellEnd
                }
                out.append(b.baseAddress! + lastEnd, count: re - lastEnd)
            }
            return out
        }
    }

    /// Chỉ số cột (A = 1) từ thuộc tính `r="AB12"` trong khoảng thẻ; nil nếu không có `r` hoặc không có chữ cột.
    private static func cellColumn(in b: UnsafeBufferPointer<UInt8>, from: Int, to: Int) -> Int? {
        var i = from
        while i + 3 < to {
            if b[i + 1] == 0x72, b[i + 2] == 0x3D, b[i] == 0x20 || b[i] == 0x09 || b[i] == 0x0A || b[i] == 0x0D,
               b[i + 3] == 0x22 || b[i + 3] == 0x27 {
                var j = i + 4
                var col = 0
                var letters = 0
                while j < to, (b[j] >= 0x41 && b[j] <= 0x5A) || (b[j] >= 0x61 && b[j] <= 0x7A) {
                    col = col * 26 + Int(b[j] & 0x5F) - 0x40
                    letters += 1
                    j += 1
                }
                return letters > 0 ? col : nil
            }
            i += 1
        }
        return nil
    }

    /// Hàng và cột CUỐI thực sự có nội dung (giá trị, công thức hoặc chuỗi) — bỏ qua ô chỉ có định dạng (`<c r="…" s="…"/>`).
    /// `dimension` và hàng cuối của tệp còn tính cả vùng ô trống có định dạng (nhiều công cụ tô cả hàng tới cột XFD: `lan01`
    /// có 2,7 triệu ô như vậy), nên không dùng được để chọn bề rộng cần đọc. Một lượt quét byte (không dựng DOM), nhớ kết quả.
    /// Trả (0, 0) nếu sheet không có ô nội dung. Cần mọi ô có thuộc tính `r`; thiếu `r` thì đọc đủ bằng DOM từng hàng.
    public func contentBounds() throws -> (lastRow: Int, lastColumn: Int) {
        if let boundsCache { return boundsCache }
        let cOpen: [UInt8] = [0x3C] + prefix + [0x63]
        let cClose: [UInt8] = [0x3C, 0x2F] + prefix + [0x63, 0x3E]
        var lastRow = 0, lastColumn = 0
        var fallbackRows: [Int] = []
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let b = raw.bindMemory(to: UInt8.self)
            for i in 0..<rowStarts.count {
                let rs = rowStarts[i]
                let re = i + 1 < rowStarts.count ? rowStarts[i + 1] : sheetDataEnd
                guard let te = SheetRowReader.tagEnd(in: b, from: rs, to: re) else { fallbackRows.append(i); continue }
                if b[te - 1] == 0x2F { continue } // <row …/>
                var pos = te + 1
                var rowHasContent = false
                var rowMaxColumn = 0
                var needsFallback = false
                while let c = SheetRowReader.find(cOpen, in: b, from: pos, to: re, boundaryAfter: true) {
                    guard let ct = SheetRowReader.tagEnd(in: b, from: c, to: re) else { needsFallback = true; break }
                    var cellEnd = ct + 1
                    var hasContent = false
                    if b[ct - 1] != 0x2F {
                        guard let close = SheetRowReader.find(cClose, in: b, from: ct, to: re, boundaryAfter: false) else { needsFallback = true; break }
                        cellEnd = close + cClose.count
                        // Nội dung thật = có phần tử con (`<v>`, `<f>`, `<is>`); `<c …></c>` rỗng thì không.
                        hasContent = SheetRowReader.indexOf(0x3C, in: b, from: ct + 1, to: close) != nil
                    }
                    if hasContent {
                        guard let col = SheetRowReader.cellColumn(in: b, from: c + cOpen.count, to: ct) else { needsFallback = true; break }
                        rowHasContent = true
                        rowMaxColumn = max(rowMaxColumn, col)
                    }
                    pos = cellEnd
                }
                if needsFallback { fallbackRows.append(i); continue }
                if rowHasContent {
                    lastRow = max(lastRow, rowNumbers[i])
                    lastColumn = max(lastColumn, rowMaxColumn)
                }
            }
        }
        // Hàng cấu trúc lạ hoặc ô thiếu `r`: đọc bằng DOM đúng hàng đó.
        for i in fallbackRows {
            for cell in try cells(inRows: rowNumbers[i]...rowNumbers[i]) where cell.value != .empty || cell.formula != nil {
                lastRow = max(lastRow, cell.reference.row)
                lastColumn = max(lastColumn, cell.reference.column)
            }
        }
        boundsCache = (lastRow, lastColumn)
        return (lastRow, lastColumn)
    }

    /// Hàng và cột ĐẦU/CUỐI của MỌI ô trong tệp (kể cả ô chỉ-có-định-dạng) — hộp bao
    /// của `Worksheet.usedRange` theo đường DOM, nhưng tính bằng một lượt quét byte
    /// (không dựng DOM). M7 lát 301: `sheet.read` toàn trang dùng số này cho `used`
    /// mà không trả giá parse DOM cả sheet. Trả nil nếu sheet không có ô nào.
    /// Hàng cấu trúc lạ hoặc ô thiếu `r` thì đọc đủ bằng DOM đúng hàng đó (như
    /// `contentBounds()`); ô không `r` lấy cột ngầm định theo vị trí trong hàng.
    public func usedBounds() throws -> (firstRow: Int, firstColumn: Int, lastRow: Int, lastColumn: Int)? {
        if let cached = usedBoundsCache { return cached }
        let cOpen: [UInt8] = [0x3C] + prefix + [0x63]
        let cClose: [UInt8] = [0x3C, 0x2F] + prefix + [0x63, 0x3E]
        var firstRow = Int.max, firstColumn = Int.max, lastRow = 0, lastColumn = 0
        var any = false
        var fallbackRows: [Int] = []
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let b = raw.bindMemory(to: UInt8.self)
            for i in 0..<rowStarts.count {
                let rs = rowStarts[i]
                let re = i + 1 < rowStarts.count ? rowStarts[i + 1] : sheetDataEnd
                guard let te = SheetRowReader.tagEnd(in: b, from: rs, to: re) else { fallbackRows.append(i); continue }
                if b[te - 1] == 0x2F { continue } // <row …/>: không có ô nào
                var pos = te + 1
                var needsFallback = false
                while let c = SheetRowReader.find(cOpen, in: b, from: pos, to: re, boundaryAfter: true) {
                    guard let ct = SheetRowReader.tagEnd(in: b, from: c, to: re) else { needsFallback = true; break }
                    var cellEnd = ct + 1
                    if b[ct - 1] != 0x2F {
                        guard let close = SheetRowReader.find(cClose, in: b, from: ct, to: re, boundaryAfter: false) else { needsFallback = true; break }
                        cellEnd = close + cClose.count
                    }
                    guard let col = SheetRowReader.cellColumn(in: b, from: c + cOpen.count, to: ct) else { needsFallback = true; break }
                    any = true
                    firstRow = min(firstRow, rowNumbers[i]); lastRow = max(lastRow, rowNumbers[i])
                    firstColumn = min(firstColumn, col); lastColumn = max(lastColumn, col)
                    pos = cellEnd
                }
                if needsFallback { fallbackRows.append(i) }
            }
        }
        // Hàng cấu trúc lạ hoặc ô thiếu `r`: đọc bằng DOM đúng hàng đó.
        for i in fallbackRows {
            for cell in try cells(inRows: rowNumbers[i]...rowNumbers[i]) {
                any = true
                firstRow = min(firstRow, cell.reference.row); lastRow = max(lastRow, cell.reference.row)
                firstColumn = min(firstColumn, cell.reference.column); lastColumn = max(lastColumn, cell.reference.column)
            }
        }
        let result = any ? (firstRow, firstColumn, lastRow, lastColumn) : nil
        usedBoundsCache = result
        return result
    }

    /// Một dải cột LIỀN NHAU trong cùng một hàng gồm các ô RỖNG mang CÙNG một chỉ số định dạng.
    public struct StyleRun: Equatable, Sendable {
        public var row: Int
        public var firstColumn: Int
        public var lastColumn: Int
        public var style: Int
        public init(row: Int, firstColumn: Int, lastColumn: Int, style: Int) {
            self.row = row
            self.firstColumn = firstColumn
            self.lastColumn = lastColumn
            self.style = style
        }
    }

    /// Các ô CHỈ CÓ ĐỊNH DẠNG (rỗng) ở cột trong `(beyondColumn, throughColumn]`, gộp các cột liền nhau cùng xf
    /// thành dải thay vì trả từng ô.
    ///
    /// Vì sao cần: nhiều tệp tô định dạng cả hàng tới cột XFD. Đo trên tệp khách thật:
    /// - `lan01` / `Nguồn lệ phí`: 2.738.367 ô mà chỉ 4.649 ô có nội dung; 2.732.028 ô rỗng ngoài cột nội dung cuối
    ///   **gộp lại chỉ còn 260 dải** (mỗi hàng đúng một xf).
    /// - `lan06` / `VAT Nhập`: 3.522.756 ô, 2.203 ô có nội dung; vùng rỗng là khối **10 cột lặp**
    ///   `[51,52,53,53,54,59,38,38,38,55]` nhân 1.638 lần, nên gộp chỉ được 1,4 lần → 2,46 triệu dải.
    ///
    /// Nên chỉ gộp dải là KHÔNG đủ: phần định dạng của vùng rỗng cũng phải có cửa sổ CỘT, đúng như phần ô đã có cửa
    /// sổ HÀNG. `throughColumn` là biên đó; người gọi nào cần xa hơn thì hỏi lại với biên lớn hơn.
    ///
    /// Định dạng này KHÔNG suy ra được từ `<col>` (đo `lan01`: ô mang `s="12"`, cột tương ứng không có `style`;
    /// `lan06`: ô mang 52/53/54 trong khi cột tương ứng là 49/10/20) nên không được bỏ im lặng.
    ///
    /// Trả `nil` khi gặp hàng cấu trúc lạ hoặc ô thiếu thuộc tính `r` (không suy ra được cột để gộp): người gọi phải
    /// đọc ĐỦ BỀ RỘNG, không được cắt cột, để không mất dữ liệu.
    public func styleOnlyRuns(inRows rows: ClosedRange<Int>, beyondColumn: Int, throughColumn: Int) -> [StyleRun]? {
        guard throughColumn > beyondColumn else { return [] }
        var out: [StyleRun] = []
        var openRow = 0
        var open: (first: Int, last: Int, style: Int)?
        func closeRun() {
            if let o = open {
                out.append(StyleRun(row: openRow, firstColumn: o.first, lastColumn: o.last, style: o.style))
                open = nil
            }
        }
        let ok = walkCells(inRows: rows) { row, column, style, hasContent in
            if row != openRow { closeRun(); openRow = row }
            if hasContent || column <= beyondColumn || column > throughColumn { closeRun(); return }
            if let o = open, o.style == style, o.last + 1 == column {
                open = (o.first, column, o.style)
            } else {
                closeRun()
                open = (column, column, style)
            }
        }
        closeRun()
        return ok ? out : nil
    }

    /// Cột CUỐI có nội dung trong các hàng `rows` (bỏ qua ô chỉ có định dạng); 0 nếu cửa sổ không có ô nội dung nào.
    ///
    /// Khác `contentBounds()`: hàm này chỉ quét CỬA SỔ HÀNG được hỏi, nên chi phí tỉ lệ với cửa sổ chứ không với cả
    /// sheet. `contentBounds()` quét cả sheet, đo trên `lan14` (56.401 hàng) tốn 0,069 s — trả đúng một con số bền
    /// cho cả sheet nên vẫn hữu ích cho `sheet.layout`, nhưng đọc một cửa sổ 200 hàng thì không nên trả giá đó.
    ///
    /// Cắt theo con số của cửa sổ vẫn KHÔNG mất dữ liệu: ô bị cắt luôn là ô rỗng, và định dạng của chúng đi theo
    /// `styleOnlyRuns`. Trả nil nếu không quét được bằng byte (hàng cấu trúc lạ, ô thiếu `r`).
    public func contentLastColumn(inRows rows: ClosedRange<Int>) -> Int? {
        var last = 0
        let ok = walkCells(inRows: rows) { _, column, _, hasContent in
            if hasContent { last = max(last, column) }
        }
        return ok ? last : nil
    }

    /// Đi qua TỪNG Ô của các hàng trong `rows` bằng byte thô (không dựng DOM), theo đúng thứ tự trong tệp, gọi
    /// `visit(hàng, cột, chỉ số định dạng, có nội dung)`. "Có nội dung" = thẻ ô có phần tử con (`<v>`, `<f>`, `<is>`);
    /// `<c …/>` và `<c …></c>` là ô chỉ có định dạng.
    ///
    /// Trả `false` khi gặp hàng cấu trúc lạ hoặc ô thiếu thuộc tính `r` (không suy ra được cột): người gọi phải đọc
    /// ĐỦ BỀ RỘNG bằng đường DOM, không được dựa vào kết quả quét.
    func walkCells(inRows rows: ClosedRange<Int>,
                   _ visit: (_ row: Int, _ column: Int, _ style: Int, _ hasContent: Bool) -> Void) -> Bool {
        let cOpen: [UInt8] = [0x3C] + prefix + [0x63]
        let cClose: [UInt8] = [0x3C, 0x2F] + prefix + [0x63, 0x3E]
        let runs = indexRuns(for: rows)
        var unusable = false
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let b = raw.bindMemory(to: UInt8.self)
            for run in runs {
                for i in run {
                    let rs = rowStarts[i]
                    let re = i + 1 < rowStarts.count ? rowStarts[i + 1] : sheetDataEnd
                    guard let te = SheetRowReader.tagEnd(in: b, from: rs, to: re) else { unusable = true; return }
                    if b[te - 1] == 0x2F { continue } // <row …/>: không có ô nào
                    let number = rowNumbers[i]
                    var pos = te + 1
                    while let c = SheetRowReader.find(cOpen, in: b, from: pos, to: re, boundaryAfter: true) {
                        guard let ct = SheetRowReader.tagEnd(in: b, from: c, to: re) else { unusable = true; return }
                        var cellEnd = ct + 1
                        var hasContent = false
                        if b[ct - 1] != 0x2F {
                            guard let close = SheetRowReader.find(cClose, in: b, from: ct, to: re, boundaryAfter: false) else {
                                unusable = true
                                return
                            }
                            cellEnd = close + cClose.count
                            hasContent = SheetRowReader.indexOf(0x3C, in: b, from: ct + 1, to: close) != nil
                        }
                        pos = cellEnd
                        guard let col = SheetRowReader.cellColumn(in: b, from: c + cOpen.count, to: ct) else {
                            unusable = true
                            return
                        }
                        visit(number, col, SheetRowReader.cellStyle(in: b, from: c + cOpen.count, to: ct) ?? 0, hasContent)
                    }
                }
            }
        }
        return !unusable
    }

    /// Giá trị `s="…"` (chỉ số định dạng ô) trong thẻ mở của ô; nil nếu thẻ không có `s`.
    private static func cellStyle(in b: UnsafeBufferPointer<UInt8>, from: Int, to: Int) -> Int? {
        var i = from
        while i + 3 < to {
            if b[i + 1] == 0x73, b[i + 2] == 0x3D, b[i] == 0x20 || b[i] == 0x09 || b[i] == 0x0A || b[i] == 0x0D,
               b[i + 3] == 0x22 || b[i + 3] == 0x27 {
                var j = i + 4
                var value = 0
                var digits = 0
                while j < to, b[j] >= 0x30, b[j] <= 0x39 {
                    value = value * 10 + Int(b[j] - 0x30)
                    digits += 1
                    j += 1
                }
                return digits > 0 ? value : nil
            }
            i += 1
        }
        return nil
    }

    private func decode(_ run: Range<Int>, columns: ClosedRange<Int>?, contentOnly: Bool, into out: inout [Cell]) throws {
        let parsed: (document: XDocument, rows: [XElement])
        if let columns, let trimmed = trimmedRowBytes(run, columns: columns) {
            parsed = try parse(rawRows: trimmed)
        } else if contentOnly, let trimmed = contentOnlyRowBytes(run) {
            parsed = try parse(rawRows: trimmed)
        } else {
            parsed = try parse(run)
        }
        defer { withExtendedLifetime(parsed.document) {} }
        for (offset, row) in parsed.rows.enumerated() where run.lowerBound + offset < run.upperBound {
            let r = rowNumbers[run.lowerBound + offset]
            var nextCol = 1
            for c in row.children(NS.s, "c") {
                let ref: CellReference
                if let s = c.attribute("r"), let v = CellReference(s) {
                    ref = v
                } else {
                    ref = CellReference(column: nextCol, row: r)
                }
                nextCol = ref.column + 1
                if let columns, !columns.contains(ref.column) { continue }
                if contentOnly, !Worksheet.hasContent(c) { continue }
                var needsMasters = false
                if let f = c.firstChild(NS.s, "f"), f.attribute("t") == "shared", f.textContent.isEmpty {
                    needsMasters = true
                }
                if needsMasters, sharedMasters == nil { try loadSharedMasters() }
                out.append(Worksheet.decodeCell(ref, c, workbook: workbook) { self.sharedMasters?[$0] })
            }
        }
    }

    /// Byte của các hàng trong `run` sau khi BỎ các ô tự đóng `<c …/>` (không bao giờ có con nên
    /// không bao giờ có nội dung). Ô còn lại giữ nguyên byte. Trả nil (người gọi parse đầy đủ) nếu
    /// có ô thiếu `r` (bỏ ô sẽ làm lệch cột ngầm định của ô sau), cấu trúc lạ, hoặc CDATA/chú thích
    /// chứa `</c>` làm cắt nhầm — kết quả luôn giống đường parse đầy đủ.
    private func contentOnlyRowBytes(_ run: Range<Int>) -> Data? {
        let cOpen: [UInt8] = [0x3C] + prefix + [0x63] // "<c"
        let cClose: [UInt8] = [0x3C, 0x2F] + prefix + [0x63, 0x3E] // "</c>"
        return data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Data? in
            let b = raw.bindMemory(to: UInt8.self)
            var out = Data()
            for i in run {
                let rs = rowStarts[i]
                let re = i + 1 < rowStarts.count ? rowStarts[i + 1] : sheetDataEnd
                guard let te = SheetRowReader.tagEnd(in: b, from: rs, to: re) else { return nil }
                if b[te - 1] == 0x2F { out.append(b.baseAddress! + rs, count: re - rs); continue } // <row …/>
                out.append(b.baseAddress! + rs, count: te + 1 - rs)
                var pos = te + 1
                var lastEnd = pos
                while let c = SheetRowReader.find(cOpen, in: b, from: pos, to: re, boundaryAfter: true) {
                    guard let ct = SheetRowReader.tagEnd(in: b, from: c, to: re) else { return nil }
                    guard SheetRowReader.cellColumn(in: b, from: c + cOpen.count, to: ct) != nil else { return nil }
                    let cellEnd: Int
                    if b[ct - 1] == 0x2F {
                        cellEnd = ct + 1 // ô tự đóng: bỏ
                    } else {
                        guard let close = SheetRowReader.find(cClose, in: b, from: ct, to: re, boundaryAfter: false) else { return nil }
                        cellEnd = close + cClose.count
                        out.append(b.baseAddress! + c, count: cellEnd - c)
                    }
                    pos = cellEnd
                    lastEnd = cellEnd
                }
                out.append(b.baseAddress! + lastEnd, count: re - lastEnd)
            }
            return out
        }
    }

    /// Tìm các ô chủ của công thức chia sẻ (`<f t="shared" ref=…>`): quét byte tìm thẻ `<f` có cả
    /// `t="shared"` lẫn `ref=`, rồi chỉ parse những hàng chứa chúng.
    private func loadSharedMasters() throws {
        var masterRows = Set<Int>()
        let starts = rowStarts
        let end = sheetDataEnd
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let b = raw.bindMemory(to: UInt8.self)
            guard let first = starts.first else { return }
            for needle in [Array("t=\"shared\"".utf8), Array("t='shared'".utf8)] {
                var pos = first
                while let hit = SheetRowReader.find(needle, in: b, from: pos, to: end, boundaryAfter: false) {
                    pos = hit + needle.count
                    var tagStart = hit
                    while tagStart > first, b[tagStart] != 0x3C { tagStart -= 1 }
                    let tagStop = SheetRowReader.tagEnd(in: b, from: tagStart, to: end) ?? hit
                    let ref = Array(" ref=".utf8)
                    guard SheetRowReader.find(ref, in: b, from: tagStart, to: tagStop + 1, boundaryAfter: false) != nil else { continue }
                    // Hàng chứa offset này: chỉ số cuối cùng có start <= hit.
                    var lo = 0, hi = starts.count
                    while lo < hi {
                        let mid = (lo + hi) / 2
                        if starts[mid] <= hit { lo = mid + 1 } else { hi = mid }
                    }
                    if lo > 0 { masterRows.insert(lo - 1) }
                }
            }
        }
        var masters: [String: (ref: CellReference, formula: String)] = [:]
        for index in masterRows.sorted() {
            let parsed = try parse(index..<(index + 1))
            defer { withExtendedLifetime(parsed.document) {} }
            guard let row = parsed.rows.first else { continue }
            let r = rowNumbers[index]
            var nextCol = 1
            for c in row.children(NS.s, "c") {
                let ref: CellReference
                if let s = c.attribute("r"), let v = CellReference(s) { ref = v } else { ref = CellReference(column: nextCol, row: r) }
                nextCol = ref.column + 1
                if let f = c.firstChild(NS.s, "f"), f.attribute("t") == "shared",
                   let si = f.attribute("si"), f.attribute("ref") != nil {
                    masters[si] = (ref, f.textContent)
                }
            }
        }
        sharedMasters = masters
    }

    // MARK: Quét byte

    static func isDelimiter(_ c: UInt8) -> Bool {
        c == 0x20 || c == 0x3E || c == 0x2F || c == 0x09 || c == 0x0A || c == 0x0D
    }

    private static func indexOf(_ byte: UInt8, in b: UnsafeBufferPointer<UInt8>, from: Int, to: Int) -> Int? {
        guard from < to, let base = b.baseAddress else { return nil }
        // memchr của thư viện C (SIMD) nhanh hơn nhiều so với vòng lặp từng byte.
        guard let hit = memchr(base + from, Int32(byte), to - from) else { return nil }
        return base.distance(to: hit.assumingMemoryBound(to: UInt8.self))
    }

    /// Vị trí `>` kết thúc thẻ bắt đầu tại `from` (bỏ qua `>` nằm trong giá trị thuộc tính).
    private static func tagEnd(in b: UnsafeBufferPointer<UInt8>, from: Int, to: Int) -> Int? {
        var i = from
        var quote: UInt8 = 0
        while i < to {
            let c = b[i]
            if quote != 0 {
                if c == quote { quote = 0 }
            } else if c == 0x22 || c == 0x27 {
                quote = c
            } else if c == 0x3E {
                return i
            }
            i += 1
        }
        return nil
    }

    static func find(_ needle: [UInt8], in b: UnsafeBufferPointer<UInt8>, from: Int, to: Int,
                             boundaryAfter: Bool) -> Int? {
        let m = needle.count
        guard m > 0, to - from >= m else { return nil }
        #if canImport(Darwin) || canImport(Glibc)
        // memmem (SIMD) nhảy thẳng tới mẫu: XML dày ký tự '<' nên quét theo byte đầu dừng ở mọi thẻ. Nền tảng khác
        // (ví dụ Windows) dùng vòng lặp dự phòng bên dưới.
        if let base = b.baseAddress {
            var i = from
            return needle.withUnsafeBufferPointer { np -> Int? in
                while to - i >= m {
                    guard let hit = memmem(base + i, to - i, np.baseAddress!, m) else { return nil }
                    let pos = base.distance(to: hit.assumingMemoryBound(to: UInt8.self))
                    if !boundaryAfter || pos + m >= to || isDelimiter(b[pos + m]) { return pos }
                    i = pos + 1
                }
                return nil
            }
        }
        #endif
        let first = needle[0]
        var i = from
        let last = to - m
        while i <= last {
            if b[i] == first {
                var k = 1
                while k < m, b[i + k] == needle[k] { k += 1 }
                if k == m, !boundaryAfter || i + m >= to || isDelimiter(b[i + m]) { return i }
            }
            i += 1
        }
        return nil
    }

    /// Giá trị thuộc tính `r` trong thẻ mở `<row …>` (vùng `[from, to)`), nếu có.
    private static func rowNumber(in b: UnsafeBufferPointer<UInt8>, from: Int, to: Int) -> Int? {
        var i = from
        while i + 3 < to {
            if b[i + 1] == 0x72, b[i + 2] == 0x3D, b[i] == 0x20 || b[i] == 0x09 || b[i] == 0x0A || b[i] == 0x0D,
               b[i + 3] == 0x22 || b[i + 3] == 0x27 {
                var j = i + 4
                var value = 0
                var digits = 0
                while j < to, b[j] >= 0x30, b[j] <= 0x39 {
                    value = value * 10 + Int(b[j] - 0x30)
                    digits += 1
                    j += 1
                }
                return digits > 0 ? value : nil
            }
            i += 1
        }
        return nil
    }
}

extension Workbook {
    /// Bộ đọc theo cửa sổ hàng cho sheet thứ `index` — không dựng DOM cả sheet.
    public func rowReader(forSheetAt index: Int) throws -> SheetRowReader {
        let all = sheets
        guard all.indices.contains(index) else { throw SpreadsheetError.sheetNotFound("#\(index)") }
        return try rowReader(all[index])
    }

    /// Bộ đọc theo cửa sổ hàng cho sheet tên `name`.
    public func rowReader(forSheetNamed name: String) throws -> SheetRowReader {
        guard let info = sheets.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
            throw SpreadsheetError.sheetNotFound(name)
        }
        return try rowReader(info)
    }

    private func rowReader(_ info: SheetInfo) throws -> SheetRowReader {
        guard info.kind == .worksheet, let part = info.part else { throw SpreadsheetError.notAWorksheet(info.name) }
        return try SheetRowReader(workbook: self, part: part)
    }
}

// MARK: Bố cục sheet (không dựng DOM phần dữ liệu)

/// Bố cục hiển thị của một sheet: cột, hàng, ô gộp, freeze panes, vùng lọc, vùng dùng. Lấy từ phần ĐẦU và phần ĐUÔI
/// của `sheetN.xml` (ngoài `<sheetData>`) và từ thuộc tính của các hàng trong cửa sổ được hỏi — không parse dữ liệu ô.
public struct SheetLayout: Equatable, Sendable {
    public struct Column: Equatable, Sendable {
        public var min: Int, max: Int
        public var width: Double?
        public var hidden: Bool
        public var customWidth: Bool
        public var style: Int?
    }
    public struct Row: Equatable, Sendable {
        public var number: Int
        public var height: Double?
        public var hidden: Bool
        public var customHeight: Bool
        public var style: Int?
        public var outlineLevel: Int
    }
    public var dimension: CellRange?
    public var defaultColumnWidth: Double?
    public var defaultRowHeight: Double?
    public var showGridLines: Bool
    public var columns: [Column]
    public var merges: [CellRange]
    public var frozenRows: Int
    public var frozenColumns: Int
    public var autoFilter: CellRange?
    /// Chỉ các hàng TRONG cửa sổ yêu cầu có thuộc tính khác mặc định (chiều cao, ẩn, định dạng hàng).
    public var rows: [Row]
    /// Tính năng của sheet mà màn hình đầu dựng từ `readRows` + `layout` + `workbook.styles` KHÔNG vẽ được, nên giao
    /// diện nên rơi về đường đầy đủ (LibreOffice/FODS) khi khác rỗng. Tên: `conditionalFormatting`, `dataValidations`,
    /// `drawing` (hình/biểu đồ), `legacyDrawing` (ghi chú/điều khiển cũ), `tableParts` (bảng Excel), `sparklines` (cả
    /// định dạng có điều kiện/validation kiểu x14 nằm trong `extLst`).
    public var unsupportedViewFeatures: [String]
}

extension SheetRowReader {
    /// Tài liệu chỉ gồm phần đầu (trước `<sheetData>`) + phần đuôi (sau thẻ đóng `</sheetData>`), bọc
    /// trong thẻ gốc thật — để đọc `dimension`, `cols`, `mergeCells`, `tableParts`… mà không parse
    /// dữ liệu ô. Dùng chung cho `layout()` và `tablePartIds()` (M7 lát 302).
    func headTailDocument() throws -> XDocument {
        let headRange = rootOpenEnd..<sheetDataOpenStart
        var tailStart = data.count
        if sheetDataSelfClosing {
            tailStart = sheetDataOpenEnd
        } else if let close = data.withUnsafeBytes({ (raw: UnsafeRawBufferPointer) -> Int? in
            let b = raw.bindMemory(to: UInt8.self)
            return SheetRowReader.indexOf(0x3E, in: b, from: sheetDataEnd, to: b.count)
        }) {
            tailStart = close + 1
        }
        func bytes(_ r: Range<Int>) -> Data { data.subdata(in: (data.startIndex + r.lowerBound)..<(data.startIndex + max(r.lowerBound, r.upperBound))) }
        var doc = Data(capacity: rootOpenTag.count + headRange.count + (data.count - tailStart) + 32)
        doc.append(rootOpenTag)
        doc.append(bytes(headRange))
        doc.append(bytes(tailStart..<data.count))
        let rootName = String(decoding: rootOpenTag.dropFirst().prefix { !SheetRowReader.isDelimiter($0) }, as: UTF8.self)
        if !doc.suffix(rootName.utf8.count + 3).elementsEqual(Data("</\(rootName)>".utf8)) {
            // Đuôi gốc đã chứa thẻ đóng gốc (tệp thường); chỉ thêm nếu thiếu.
            doc.append(Data("</\(rootName)>".utf8))
        }
        do { return try XDocument(data: doc) } catch { throw PackageError.invalidPart(part, "\(error)") }
    }

    /// Bố cục sheet. `rows` = cửa sổ hàng cần thuộc tính từng hàng (nil = không đọc hàng nào).
    public func layout(rows window: ClosedRange<Int>? = nil) throws -> SheetLayout {
        let doc = try headTailDocument()
        let root = doc.root

        var layout = SheetLayout(dimension: root.firstChild(NS.s, "dimension")?.attribute("ref").flatMap(CellRange.init),
                                 defaultColumnWidth: nil, defaultRowHeight: nil, showGridLines: true,
                                 columns: [], merges: [], frozenRows: 0, frozenColumns: 0, autoFilter: nil, rows: [],
                                 unsupportedViewFeatures: [])
        for name in ["conditionalFormatting", "dataValidations", "drawing", "legacyDrawing", "tableParts"]
        where root.firstChild(NS.s, name) != nil {
            layout.unsupportedViewFeatures.append(name)
        }
        if let ext = root.firstChild(NS.s, "extLst") {
            // extLst chứa cả thứ vô hại (x14ac…); chỉ báo khi có định dạng có điều kiện / validation / sparkline kiểu x14.
            let text = ext.elements.map { $0.localName }.joined(separator: ",") + "|"
                + ext.elements.flatMap { $0.elements.map { $0.localName } }.joined(separator: ",")
            for (needle, flag) in [("conditionalFormatting", "conditionalFormatting"), ("dataValidation", "dataValidations"),
                                   ("sparkline", "sparklines")] where text.contains(needle) && !layout.unsupportedViewFeatures.contains(flag) {
                layout.unsupportedViewFeatures.append(flag)
            }
        }
        if let fmt = root.firstChild(NS.s, "sheetFormatPr") {
            layout.defaultColumnWidth = fmt.attribute("defaultColWidth").flatMap { Double($0) }
            layout.defaultRowHeight = fmt.attribute("defaultRowHeight").flatMap { Double($0) }
        }
        if let view = root.firstChild(NS.s, "sheetViews")?.firstChild(NS.s, "sheetView") {
            if let g = view.attribute("showGridLines") { layout.showGridLines = !(g == "0" || g == "false") }
            if let pane = view.firstChild(NS.s, "pane"), pane.attribute("state") == "frozen" || pane.attribute("state") == "frozenSplit" {
                layout.frozenColumns = Int(Double(pane.attribute("xSplit") ?? "0") ?? 0)
                layout.frozenRows = Int(Double(pane.attribute("ySplit") ?? "0") ?? 0)
            }
        }
        for col in root.firstChild(NS.s, "cols")?.children(NS.s, "col") ?? [] {
            guard let lo = Int(col.attribute("min") ?? ""), let hi = Int(col.attribute("max") ?? "") else { continue }
            layout.columns.append(.init(min: lo, max: hi, width: col.attribute("width").flatMap { Double($0) },
                                        hidden: col.attribute("hidden") == "1" || col.attribute("hidden") == "true",
                                        customWidth: col.attribute("customWidth") == "1" || col.attribute("customWidth") == "true",
                                        style: col.attribute("style").flatMap { Int($0) }))
        }
        layout.merges = root.firstChild(NS.s, "mergeCells")?.children(NS.s, "mergeCell").compactMap { $0.attribute("ref").flatMap(CellRange.init) } ?? []
        layout.autoFilter = root.firstChild(NS.s, "autoFilter")?.attribute("ref").flatMap(CellRange.init)

        if let window {
            for run in indexRuns(for: window) {
                let rowDoc = try parse(run)
                defer { withExtendedLifetime(rowDoc.document) {} }
                for (offset, row) in rowDoc.rows.enumerated() where run.lowerBound + offset < run.upperBound {
                    let number = rowNumbers[run.lowerBound + offset]
                    let ht = row.attribute("ht").flatMap { Double($0) }
                    let hidden = row.attribute("hidden") == "1" || row.attribute("hidden") == "true"
                    let custom = row.attribute("customHeight") == "1" || row.attribute("customHeight") == "true"
                    let style = row.attribute("s").flatMap { Int($0) }
                    let outline = Int(row.attribute("outlineLevel") ?? "0") ?? 0
                    if ht != nil || hidden || custom || style != nil || outline > 0 {
                        layout.rows.append(.init(number: number, height: ht, hidden: hidden, customHeight: custom,
                                                 style: style, outlineLevel: outline))
                    }
                }
            }
        }
        return layout
    }
}
