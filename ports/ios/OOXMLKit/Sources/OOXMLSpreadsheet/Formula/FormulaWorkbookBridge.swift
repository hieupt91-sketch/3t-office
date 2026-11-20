import Foundation
import OOXMLPackage

/// Cầu nối thuần-thêm: nạp dữ liệu từ `Workbook` vào `FormulaEngine` (chỉ đọc, không sửa tệp).
extension FormulaEngine {
    /// Nạp mọi worksheet (bỏ chartsheet). Công thức chia sẻ đã được `Worksheet.cells` dịch sẵn.
    public convenience init(workbook: Workbook) throws {
        self.init()
        for name in workbook.sheetNames {
            guard let ws = try? workbook.worksheet(named: name) else { continue }
            addSheet(name)
            for c in ws.cells {
                if let f = c.formula {
                    setFormula(f, sheet: name, at: c.reference.a1)
                } else {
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
    private func loadTables(workbook: Workbook, from ws: Worksheet, sheetName: String) {
        guard let parts = ws.document.root.firstChild(NS.s, "tableParts"),
              let rels = try? workbook.package.relationships(of: ws.part) else { return }
        for tp in parts.children(NS.s, "tablePart") {
            guard let rid = tp.attribute("id", in: NS.r),
                  let part = rels.targetPart(id: rid),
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
