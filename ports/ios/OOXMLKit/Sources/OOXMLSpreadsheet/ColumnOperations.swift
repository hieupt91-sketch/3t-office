import Foundation
import OOXMLPackage

extension Worksheet {
    /// Chèn `count` cột trống trước cột `column` (1 = A).
    public func insertColumns(at column: Int, count: Int = 1) throws {
        guard column >= 1, count >= 1, column <= CellReference.maxColumn else { throw SpreadsheetError.invalidRowOperation("vị trí/số lượng cột không hợp lệ") }
        if let maxCol = usedRange?.end.column, maxCol + count > CellReference.maxColumn {
            throw SpreadsheetError.invalidRowOperation("dữ liệu sẽ vượt cột XFD")
        }
        try workbook.shiftColumns(in: self, at: column, delta: count)
    }

    public func insertColumns(at letters: String, count: Int = 1) throws {
        guard let c = CellReference.columnNumber(letters) else { throw SpreadsheetError.invalidReference(letters) }
        try insertColumns(at: c, count: count)
    }

    /// Xóa `count` cột bắt đầu từ `column`. Tham chiếu tới ô bị xóa thành #REF!.
    public func deleteColumns(at column: Int, count: Int = 1) throws {
        guard column >= 1, count >= 1 else { throw SpreadsheetError.invalidRowOperation("vị trí/số lượng cột không hợp lệ") }
        try workbook.shiftColumns(in: self, at: column, delta: -count)
    }

    public func deleteColumns(at letters: String, count: Int = 1) throws {
        guard let c = CellReference.columnNumber(letters) else { throw SpreadsheetError.invalidReference(letters) }
        try deleteColumns(at: c, count: count)
    }

    func moveColumnElements(at column: Int, delta: Int) {
        for r in sheetData.children(NS.s, "row") {
            var minC = Int.max
            var maxC = 0
            for c in r.children(NS.s, "c") {
                guard let ref = c.attribute("r").flatMap(CellReference.init) else { continue }
                guard let nc = FormulaRewriter.mapIndex(ref.column, at: column, delta: delta, max: CellReference.maxColumn) else {
                    c.removeFromParent()
                    continue
                }
                if nc != ref.column { c.setAttribute("r", CellReference(column: nc, row: ref.row).a1) }
                minC = min(minC, nc)
                maxC = max(maxC, nc)
            }
            if r.attribute("spans") != nil {
                if maxC > 0 { r.setAttribute("spans", "\(minC):\(maxC)") } else { r.removeAttribute("spans") }
            }
        }
        if let cols = document.root.firstChild(NS.s, "cols") {
            for col in cols.children(NS.s, "col") {
                guard let a = Int(col.attribute("min") ?? ""), let b = Int(col.attribute("max") ?? "") else { continue }
                guard let (na, nb) = FormulaRewriter.mapSpan(a, b, at: column, delta: delta, max: CellReference.maxColumn) else {
                    col.removeFromParent()
                    continue
                }
                col.setAttribute("min", String(na))
                col.setAttribute("max", String(nb))
            }
            if cols.elements.isEmpty { cols.removeFromParent() }
        }
    }
}

extension Workbook {
    func shiftColumns(in ws: Worksheet, at column: Int, delta: Int) throws {
        // GĐ C: chèn/xóa cột đi qua bảng được hỗ trợ — bảng co/giãn theo, cột của bảng
        // thêm/bớt tương ứng; chỉ chặn khi cắt ngang bộ lọc độc lập có điều kiện.
        let n = abs(delta)
        func cutsThrough(_ range: CellRange) -> Bool {
            if delta > 0 { return range.start.column < column && column <= range.end.column }
            let delEnd = column + n - 1
            let overlaps = !(delEnd < range.start.column || column > range.end.column)
            let covers = column <= range.start.column && delEnd >= range.end.column
            return overlaps && !covers
        }
        if let af = ws.document.root.firstChild(NS.s, "autoFilter"), af.firstChild(NS.s, "filterColumn") != nil,
           let r = af.attribute("ref").flatMap(CellRange.init), cutsThrough(r) {
            throw SpreadsheetError.invalidRowOperation("cột cắt ngang vùng lọc đang có điều kiện lọc — hãy bỏ lọc trước")
        }
        let all = try sheets.filter { $0.kind == .worksheet }.map { try worksheet(named: $0.name) }
        for w in all { w.expandAllSharedFormulas() }
        ws.adjustOwnRanges { FormulaRewriter.adjustColumns($0, formulaSheet: ws.name, target: ws.name, at: column, delta: delta) }
        ws.shiftBreaks("colBreaks", at: column, delta: delta)
        ws.moveColumnElements(at: column, delta: delta)
        let rewrite = { (sheetName: String) in
            { (f: String) in FormulaRewriter.adjustColumns(f, formulaSheet: sheetName, target: ws.name, at: column, delta: delta) }
        }
        for w in all { _ = w.rewriteFormulas(rewrite(w.name)) }
        ws.reindex()
        if let dns = document.root.firstChild(NS.s, "definedNames") {
            var changed = false
            for dn in dns.children(NS.s, "definedName") {
                let t = dn.textContent
                let nt = rewrite("")(t)
                if nt != t { dn.setText(nt); changed = true }
            }
            if changed { package.markModified(workbookPart) }
        }
        try rewriteCharts(rewrite(""))
        // GĐ C: bảng co/giãn theo cột chèn/xóa; cột của bảng thêm/bớt tương ứng;
        // bảng bị xóa hết cột thì gỡ hẳn + vô hiệu tham chiếu cấu trúc tới nó.
        for t in try package.relatedParts(from: ws.part, .table) where package.hasPart(t) {
            let doc = try package.xml(t)
            guard let tableName = doc.root.attribute("name"),
                  let ref = doc.root.attribute("ref").flatMap(CellRange.init) else { continue }
            let newRefStr = FormulaRewriter.adjustColumns(ref.description, formulaSheet: ws.name, target: ws.name, at: column, delta: delta)
            if newRefStr.contains("#REF!") {
                try removeTable(t, from: ws)
                _ = try invalidateStructuredRefs(table: tableName)
                continue
            }
            var changed = false
            if newRefStr != ref.description { doc.root.setAttribute("ref", newRefStr); changed = true }
            if let afEl = doc.root.firstChild(NS.s, "autoFilter"),
               let aref = afEl.attribute("ref").flatMap(CellRange.init) {
                let an = FormulaRewriter.adjustColumns(aref.description, formulaSheet: ws.name, target: ws.name, at: column, delta: delta)
                if an != aref.description && !an.contains("#REF!") {
                    afEl.setAttribute("ref", an)
                    Self.adjustFilterColumnIds(afEl, autoFilterRef: aref, at: column, delta: delta)
                    changed = true
                }
            }
            if let colsEl = doc.root.firstChild(NS.s, "tableColumns") {
                if delta > 0, ref.start.column < column, column <= ref.end.column {
                    // Chèn trong bảng: thêm cột tại vị trí tương đối, ghi ô tiêu đề.
                    let at = column - ref.start.column
                    var maxId = colsEl.children(NS.s, "tableColumn").compactMap { Int($0.attribute("id") ?? "") }.max() ?? 0
                    var used = Set(colsEl.children(NS.s, "tableColumn").compactMap { $0.attribute("name") })
                    let qualify: (String) -> String = { doc.root.qualifiedName($0, in: NS.s).name }
                    let headerCount = Int(doc.root.attribute("headerRowCount") ?? "") ?? 1
                    for i in 0..<delta {
                        maxId += 1
                        var k = maxId
                        var colName = "Column\(k)"
                        while used.contains(colName) { k += 1; colName = "Column\(k)" }
                        used.insert(colName)
                        let el = XElement(name: qualify("tableColumn"), attributes: [
                            XAttribute(name: "id", value: String(maxId)),
                            XAttribute(name: "name", value: colName)])
                        colsEl.insert(el, at: at + i)
                        if headerCount == 1 {
                            try ws.setValue(.string(colName), at: CellReference(column: column + i, row: ref.start.row).a1)
                        }
                    }
                    colsEl.setAttribute("count", String(colsEl.children(NS.s, "tableColumn").count))
                    changed = true
                } else if delta < 0 {
                    // Xóa cột: bỏ các cột của bảng nằm trong vùng bị xóa.
                    let delEnd = column + n - 1
                    var removedNames: [String] = []
                    for (idx, colEl) in colsEl.children(NS.s, "tableColumn").enumerated() {
                        let absCol = ref.start.column + idx
                        if absCol >= column && absCol <= delEnd {
                            removedNames.append(colEl.attribute("name") ?? "")
                            colEl.removeFromParent()
                        }
                    }
                    if !removedNames.isEmpty {
                        colsEl.setAttribute("count", String(colsEl.children(NS.s, "tableColumn").count))
                        changed = true
                        for colName in removedNames {
                            _ = try invalidateStructuredRefs(table: tableName, column: colName)
                        }
                    }
                }
            }
            if changed { package.markModified(t) }
        }
        let xdr = XMLNamespace("http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing",
                               "http://purl.oclc.org/ooxml/drawingml/spreadsheetDrawing", prefix: "xdr")
        for d in try package.relatedParts(from: ws.part, .drawing) where package.hasPart(d) {
            let doc = try package.xml(d)
            var changed = false
            doc.root.forEachDescendant { e in
                guard e.is(xdr, "col"), let p = e.parent, p.localName == "from" || p.localName == "to", let c0 = Int(e.textContent) else { return }
                let c1 = c0 + 1
                let nc = delta > 0 ? (c1 >= column ? c1 + delta : c1) : (c1 >= column + n ? c1 - n : (c1 >= column ? column : c1))
                if nc != c1 { e.setText(String(nc - 1)); changed = true }
            }
            if changed { package.markModified(d) }
        }
        for c in try package.relatedParts(from: ws.part, .comments) where package.hasPart(c) {
            let doc = try package.xml(c)
            var changed = false
            for cm in doc.root.firstChild(NS.s, "commentList")?.children(NS.s, "comment") ?? [] {
                guard let ref = cm.attribute("ref"), let cell = CellReference(ref) else { continue }
                if let nc = FormulaRewriter.mapIndex(cell.column, at: column, delta: delta, max: CellReference.maxColumn) {
                    if nc != cell.column { cm.setAttribute("ref", CellReference(column: nc, row: cell.row).a1); changed = true }
                } else {
                    cm.removeFromParent()
                    changed = true
                }
            }
            if changed { package.markModified(c) }
        }
        for v in try package.relatedParts(from: ws.part, .vmlDrawing) where package.hasPart(v) {
            guard let doc = try? package.xml(v) else { continue }
            var changed = false
            doc.root.forEachDescendant { e in
                guard e.localName == "Column", e.parent?.localName == "ClientData",
                      let c0 = Int(e.textContent.trimmingCharacters(in: .whitespaces)) else { return }
                if let nc = FormulaRewriter.mapIndex(c0 + 1, at: column, delta: delta, max: CellReference.maxColumn), nc != c0 + 1 {
                    e.setText(String(nc - 1))
                    changed = true
                }
            }
            if changed { package.markModified(v) }
        }
        try adjustPivotReferences(sheet: ws, using: { FormulaRewriter.adjustColumns($0, formulaSheet: ws.name, target: ws.name, at: column, delta: delta) })
        invalidateCalcChain()
        requestRecalculation()
    }

    /// Dịch `filterColumn@colId` khi cột chèn/xóa cắt ngang vùng autoFilter:
    /// cột lọc trong vùng bị xóa thì bỏ, cột sau vùng bị xóa thì dịch theo.
    static func adjustFilterColumnIds(_ afEl: XElement, autoFilterRef: CellRange, at column: Int, delta: Int) {
        let n = abs(delta)
        for fc in afEl.children(NS.s, "filterColumn") {
            guard let colId = Int(fc.attribute("colId") ?? "") else { continue }
            let absCol = autoFilterRef.start.column + colId
            if delta > 0 {
                if absCol >= column { fc.setAttribute("colId", String(colId + delta)) }
            } else {
                let delEnd = column + n - 1
                if absCol >= column && absCol <= delEnd { fc.removeFromParent() }
                else if absCol > delEnd { fc.setAttribute("colId", String(colId - n)) }
            }
        }
    }
}
