import Foundation
import OOXMLPackage

/// Cầu nối thuần-thêm: nạp dữ liệu từ `Workbook` vào `FormulaEngine` (chỉ đọc, không sửa tệp).
extension FormulaEngine {
    /// Nạp mọi worksheet (bỏ chartsheet). Công thức chia sẻ đã được `Worksheet.cells` dịch sẵn.
    /// M7 lát 300: nạp qua `contentCells` — ô trống chỉ mang định dạng được bỏ
    /// TRƯỚC khi giải mã (lan01: ~2,7 triệu ô, #11 mục 3); engine coi ô vắng mặt
    /// là `.empty` y hệt nên kết quả tính lại không đổi.
    /// M7 lát 302: nạp qua `SheetRowReader` — không dựng DOM cả sheet khi nạp workbook
    /// (lát 300 còn để lại 1,59 s parse DOM/100k ô). Mọi phần (ô nội dung, công thức mảng,
    /// hàng ẩn, bảng) đều đọc qua reader; chỉ khi reader lỗi (cấu trúc lạ) mới rơi về
    /// đường DOM cũ — kết quả hai đường bằng nhau (xem FormulaEngineRowReaderTests).
    public convenience init(workbook: Workbook) throws {
        self.init()
        for name in workbook.sheetNames {
            if let reader = try? workbook.rowReader(forSheetNamed: name),
               let cells = try? reader.contentCells(),
               let arrays = try? reader.arrayFormulas(),
               let hidden = try? reader.hiddenRows(),
               let tableIds = try? reader.tablePartIds() {
                addSheet(name)
                for c in cells {
                    if let f = c.formula {
                        setFormula(f, sheet: name, at: c.reference.a1)
                    } else if c.value != .empty {
                        // Ô trống chỉ mang định dạng đã bị `contentCells` bỏ qua.
                        setValue(c.value, sheet: name, at: c.reference.a1)
                    }
                }
                // Công thức mảng: đăng ký theo vùng để evaluator giao ngầm từng ô (ghi đè cách đăng ký ô chủ ở trên).
                for af in arrays {
                    setArrayFormula(af.formula, sheet: name, range: af.range)
                }
                // M7 lát 72: nạp hàng ẩn tay để SUBTOTAL 101–111 / AGGREGATE bỏ hàng ẩn.
                for r in hidden { setRowHidden(sheet: name, row: r, hidden: true) }
                // M7 lát 104: nạp bảng (ListObject) từ `tableParts` của sheet để tham
                // chiếu có cấu trúc chạy trên tệp thật (lát 103 chỉ đăng ký trong bộ nhớ).
                loadTables(workbook: workbook, part: reader.part, tablePartIds: tableIds, sheetName: name)
                continue
            }
            guard let ws = try? workbook.worksheet(named: name) else { continue }
            addSheet(name)
            for c in ws.contentCells {
                if let f = c.formula {
                    setFormula(f, sheet: name, at: c.reference.a1)
                } else if c.value != .empty {
                    // Ô trống chỉ mang định dạng đã bị `contentCells` bỏ qua.
                    setValue(c.value, sheet: name, at: c.reference.a1)
                }
            }
            // Công thức mảng: đăng ký theo vùng để evaluator giao ngầm từng ô (ghi đè cách đăng ký ô chủ ở trên).
            for af in ws.arrayFormulas {
                setArrayFormula(af.formula, sheet: name, range: af.range)
            }
            // M7 lát 72: nạp hàng ẩn tay để SUBTOTAL 101–111 / AGGREGATE bỏ hàng ẩn.
            for r in ws.hiddenRows { setRowHidden(sheet: name, row: r, hidden: true) }
            // M7 lát 104: nạp bảng (ListObject) từ `tableParts` của sheet để tham
            // chiếu có cấu trúc chạy trên tệp thật (lát 103 chỉ đăng ký trong bộ nhớ).
            loadTables(workbook: workbook, from: ws, sheetName: name)
        }
        // M7 lát 1: nạp tên vùng của workbook (chỉ đích là ô/vùng; tên hệ thống _xlnm.* bỏ qua).
        // M7 lát 17: nạp cả tên hằng/công thức (đích là biểu thức) + vùng/ô không ghi sheet
        // (lấy sheet cục bộ của tên làm đích, như Excel). Tên hệ thống _xlnm.* vẫn bỏ qua.
        for dn in workbook.definedNames where !dn.name.hasPrefix("_xlnm") {
            guard let expr = try? FormulaParser.parse(dn.formula) else { continue }
            let local = dn.localSheetIndex.flatMap {
                workbook.sheetNames.indices.contains($0) ? workbook.sheetNames[$0] : nil
            }
            switch expr {
            case .range(let sh, let r):
                if let s = sh { defineName(dn.name, localSheet: local, sheet: s, range: r) }
                else if let l = local { defineName(dn.name, localSheet: l, sheet: l, range: r) }
            case .cell(let sh, let r):
                if let s = sh { defineName(dn.name, localSheet: local, sheet: s, range: CellRange(r, r)) }
                else if let l = local { defineName(dn.name, localSheet: l, sheet: l, range: CellRange(r, r)) }
            default:
                defineNameExpression(dn.name, localSheet: local, expr: expr)
            }
        }
    }

    /// Nạp các bảng của một sheet từ `xl/tables/*.xml` qua `<tableParts>` +
    /// quan hệ của sheet (M7 lát 104). Mọi lỗi (thiếu rels/part, XML hỏng,
    /// thiếu tên/ref) chỉ bỏ qua bảng đó — cầu nối vốn nạp best-effort từng phần.
    /// Đường DOM (dự phòng khi `SheetRowReader` lỗi — lát 302).
    private func loadTables(workbook: Workbook, from ws: Worksheet, sheetName: String) {
        let ids = ws.document.root.firstChild(NS.s, "tableParts")?.children(NS.s, "tablePart").compactMap {
            $0.attribute("id", in: NS.r)
        } ?? []
        loadTables(workbook: workbook, part: ws.part, tablePartIds: ids, sheetName: sheetName)
    }

    /// Như trên nhưng nhận id quan hệ từ `SheetRowReader.tablePartIds()` thay vì DOM của sheet
    /// (M7 lát 302: đường chính của `FormulaEngine(workbook:)`).
    private func loadTables(workbook: Workbook, part: PartName, tablePartIds: [String], sheetName: String) {
        guard let rels = try? workbook.package.relationships(of: part) else { return }
        for rid in tablePartIds {
            guard let part = rels.targetPart(id: rid),
                  let doc = try? workbook.package.xml(part),
                  doc.root.is(NS.s, "table") else { continue }
            let root = doc.root
            // Tham chiếu có cấu trúc dùng tên hiển thị; `name` là tên nội bộ
            // (Excel thường ghi hai tên giống nhau).
            guard let name = root.attribute("displayName") ?? root.attribute("name"),
                  !name.isEmpty,
                  let refText = root.attribute("ref"),
                  let ref = CellRange(refText) else { continue }
            let headerRows = root.attribute("headerRowCount").flatMap(Int.init) ?? 1
            let totalsRows = root.attribute("totalsRowCount").flatMap(Int.init) ?? 0
            var columns: [String] = []
            if let cols = root.firstChild(NS.s, "tableColumns") {
                for (i, col) in cols.children(NS.s, "tableColumn").enumerated() {
                    columns.append(col.attribute("name") ?? "Column\(i + 1)")
                }
            }
            defineTable(SpreadsheetTable(name: name, sheet: sheetName, ref: ref,
                                         columns: columns,
                                         headerRowCount: headerRows,
                                         totalsRowCount: totalsRows))
        }
    }
}
