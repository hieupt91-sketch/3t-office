import Foundation
import OOXMLKit

/// Cầu nối giữa giao diện web (WKWebView) và OOXMLKit cho ứng dụng iOS/iPadOS (Phase 7).
///
/// Giao thức: mỗi yêu cầu là JSON `{id, op, args}`; trả về `{id, ok, result}` hoặc `{id, ok:false, error:{code,message}}`.
/// Tài liệu mở được giữ phía Swift bằng "handle" (chuỗi); web chỉ xin phần cần (một vùng ô, một đoạn) để tiết kiệm RAM.
///
/// Lớp này THUẦN LOGIC — không phụ thuộc WebKit/UIKit, nên test được đầy đủ không cần UI/thiết bị.
/// Phần nối thật (đăng ký `WKScriptMessageHandlerWithReply`, document picker, lưu tự động) nằm ở tầng app, gọi `handle(_:)`.
public final class OOXMLBridge {
    private enum Doc {
        case workbook(Workbook)
        case word(WordDocument)
        case presentation(Presentation)

        var kind: String {
            switch self {
            case .workbook: return "xlsx"
            case .word: return "docx"
            case .presentation: return "pptx"
            }
        }
    }

    private var docs: [String: Doc] = [:]
    private var counter = 0
    /// Bộ đọc theo cửa sổ hàng đã lập chỉ mục, theo "handle\u{0}part" (chỉ dùng lại khi sheet chưa bị sửa).
    private var rowReaders: [String: SheetRowReader] = [:]
    /// Danh sách đoạn thân theo handle, dùng lại giữa các lệnh không đổi cấu trúc (xem `perform`).
    private var paragraphCache: [String: [Paragraph]] = [:]
    private var tableCache: [String: [Table]] = [:]
    private var slideCache: [String: [Slide]] = [:]
    /// Kết quả tính lại công thức theo handle → tên sheet (chuẩn) → ô. Lập bởi `workbook.recalculate` hoặc cờ
    /// `recalculate: true`; mọi lệnh không nằm trong `recalcStableOps` xóa kết quả của handle (bảo thủ: thà tính lại
    /// còn hơn trả số cũ sau khi đã sửa).
    private var recalcCache: [String: [String: [CellReference: CellValue]]] = [:]

    public init() {}

    // MARK: Điểm vào

    /// Xử lý một yêu cầu JSON, trả về phản hồi JSON. Không bao giờ ném — lỗi được gói vào `{ok:false}`.
    public func handle(_ requestData: Data) -> Data {
        var id: Any = NSNull()
        do {
            let payload: Any
            do {
                payload = try JSONSerialization.jsonObject(with: requestData)
            } catch {
                throw BridgeError("request", "JSON không hợp lệ")
            }
            guard let req = payload as? [String: Any] else {
                throw BridgeError("request", "yêu cầu không phải JSON object")
            }
            id = req["id"] ?? NSNull()
            guard let op = req["op"] as? String else { throw BridgeError("request", "thiếu 'op'") }
            let result = try perform(op: op, args: Args(req["args"]))
            return encode(["id": id, "ok": true, "result": result])
        } catch let e as BridgeError {
            return encode(["id": id, "ok": false, "error": ["code": e.code, "message": e.message]])
        } catch PresentationError.noNotesMaster {
            return encode(["id": id, "ok": false, "error": ["code": "unsupported", "message": "không thể tạo notes master cho ghi chú"]])
        } catch {
            return encode(["id": id, "ok": false, "error": ["code": "internal", "message": "\(error)"]])
        }
    }

    /// Biến thể tiện cho test/Swift: nhận-trả từ điển.
    public func perform(op: String, args raw: [String: Any]) -> [String: Any] {
        do {
            return ["ok": true, "result": try perform(op: op, args: Args(raw))]
        } catch let e as BridgeError {
            return ["ok": false, "error": ["code": e.code, "message": e.message]]
        } catch PresentationError.noNotesMaster {
            return ["ok": false, "error": ["code": "unsupported", "message": "không thể tạo notes master cho ghi chú"]]
        } catch {
            return ["ok": false, "error": ["code": "internal", "message": "\(error)"]]
        }
    }

    private func encode(_ obj: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: obj)) ?? Data("{\"ok\":false,\"error\":{\"code\":\"encode\"}}".utf8)
    }

    // MARK: Điều phối

    /// Các lệnh `doc.*` KHÔNG làm đổi danh sách đoạn của thân (chỉ đọc hoặc sửa nội dung/định dạng tại chỗ). Mọi lệnh
    /// `doc.*` khác — kể cả lệnh mới thêm sau này — xóa bộ nhớ đệm danh sách đoạn của handle (mặc định an toàn).
    private static let paragraphListStableOps: Set<String> = [
        "doc.read", "doc.setText", "doc.setStyle", "doc.setSpacing", "doc.setRunEffect", "doc.setNumbering",
        "doc.removeNumbering", "doc.setRunTextEffects", "doc.watermark", "doc.sections", "doc.comments",
    ]

    /// Các lệnh `slide.*` KHÔNG đổi danh sách slide (sửa nội dung/định dạng trong một slide hoặc chỉ đọc). Lệnh khác
    /// (xóa, nhân đôi, di chuyển, thay thế toàn bản… và mọi lệnh mới) xóa bộ nhớ đệm danh sách slide của handle.
    /// Các lệnh CHỈ ĐỌC — giữ nguyên kết quả tính lại của handle. Lệnh khác (kể cả lệnh mới) xóa nó.
    private static let recalcStableOps: Set<String> = [
        "info", "sheet.read", "sheet.readRows", "sheet.layout", "sheet.drawings", "sheet.drawingImage",
        "workbook.styles", "workbook.recalculate", "exportBytes", "sheet.hyperlinks", "sheet.autoFilter",
        "sheet.conditionalFormattings", "sheet.dataValidations", "sheet.comments",
        "sheet.tables", "sheet.pivotTables", "sheet.charts",
    ]

    private static let slideListStableOps: Set<String> = [
        "slide.read", "slide.setText", "slide.setTitle", "slide.renameShape", "slide.setTableCell", "slide.setNotes",
        "slide.transition", "slide.setTransition", "slide.removeTransition", "slide.animations", "slide.animationSteps",
        "slide.setAnimationTiming", "slide.addFadeEntrance", "slide.removeAnimations", "slide.addEntranceEffect",
        "slide.addAppearEntrance", "slide.theme", "slide.showSettings", "slide.layouts",
    ]

    private func perform(op: String, args: Args) throws -> Any {
        // `Paragraph` list của một handle được dùng lại giữa các lệnh (dựng lại tốn O(số đoạn): tài liệu 120.000 đoạn
        // ~290 ms mỗi lần đọc cửa sổ hoặc sửa một đoạn).
        if op.hasPrefix("doc.") ? !Self.paragraphListStableOps.contains(op) : true,
           op != "info", let handle = args.optString("handle") {
            paragraphCache[handle] = nil
            tableCache[handle] = nil
        }
        if op.hasPrefix("slide.") ? !Self.slideListStableOps.contains(op) : true, op != "info",
           let handle = args.optString("handle") {
            slideCache[handle] = nil
        }
        if !Self.recalcStableOps.contains(op), let handle = args.optString("handle") {
            recalcCache[handle] = nil
        }
        switch op {
        case "open": return try open(args)
        case "workbook.new": return try newDocument(args)
        case "workbook.recalculate": return try workbookRecalculate(handle: try args.string("handle"), force: true)
        case "info": return try info(args)
        case "close":
            let handle = try args.string("handle")
            docs[handle] = nil
            paragraphCache[handle] = nil
            tableCache[handle] = nil
            slideCache[handle] = nil
            rowReaders = rowReaders.filter { !$0.key.hasPrefix(handle + "\u{0}") }
            return [:]
        case "exportBytes": return ["base64": try exportBytes(args).base64EncodedString()]
        case "save": return try save(args)
        case "xlsx.save": return try xlsxSaveDelta(args)
        case "docx.save": return try docxSaveDelta(args)
        case "pptx.save": return try pptxSaveDelta(args)

        case "sheet.read": return try sheetRead(args)
        case "sheet.readRows": return try sheetReadRows(args)
        case "sheet.layout": return try sheetLayout(args)
        case "sheet.drawings": return try sheetDrawings(args)
        case "sheet.drawingImage": return try sheetDrawingImage(args)
        case "workbook.styles": return try workbookStyles(args)
        case "sheet.setValue": return try sheetSetValue(args)
        case "sheet.setValues": return try sheetSetValues(args)
        case "sheet.setFormula": return try sheetSetFormula(args)
        case "sheet.clear": try worksheet(args).clear(try args.string("ref")); return [:]
        case "sheet.rewriteLegacyConcat": return ["changed": try worksheet(args).rewriteLegacyConcat()]
        case "sheet.format": try worksheet(args).applyFormat(BridgeValue.format(from: args.dict("change")), at: try args.string("ref")); return [:]
        case "sheet.merge": try worksheet(args).merge(try args.string("range")); return [:]
        case "sheet.unmerge": try worksheet(args).unmerge(try args.string("range")); return [:]
        case "sheet.insertRows": try worksheet(args).insertRows(at: try args.int("at"), count: args.optInt("count") ?? 1); return [:]
        case "sheet.deleteRows": try worksheet(args).deleteRows(at: try args.int("at"), count: args.optInt("count") ?? 1); return [:]
        case "sheet.insertColumns": try worksheet(args).insertColumns(at: try args.int("at"), count: args.optInt("count") ?? 1); return [:]
        case "sheet.deleteColumns": try worksheet(args).deleteColumns(at: try args.int("at"), count: args.optInt("count") ?? 1); return [:]
        case "sheet.add": try workbook(args).addWorksheet(named: try args.string("name")); return [:]
        case "sheet.rename": try workbook(args).renameSheet(try args.string("old"), to: try args.string("new")); return [:]
        case "sheet.delete": try workbook(args).deleteSheet(named: try args.string("name")); return [:]
        case "sheet.setHyperlink": try worksheet(args).setHyperlink(at: try args.string("ref"), target: try args.string("target"), location: args.optString("location"), isExternal: args.optBool("isExternal") ?? true); return [:]
        case "sheet.removeHyperlink": try worksheet(args).removeHyperlink(at: try args.string("ref")); return [:]
        case "sheet.hyperlinks": return ["hyperlinks": try worksheet(args).hyperlinks.map { ["cell": $0.cell, "target": $0.target] }]
        case "sheet.setAutoFilter": let rangeText = try args.string("range"); guard let range = CellRange(rangeText) else { throw SpreadsheetError.invalidReference(rangeText) }; try worksheet(args).setAutoFilter(range: range); return [:]
        case "sheet.autoFilter": let ws = try worksheet(args); var out: [String: Any] = ["found": ws.autoFilterRange != nil]; if let r = ws.autoFilterRange { out["range"] = r.description }; out["columns"] = ws.autoFilterColumns.map { col -> [String: Any] in switch col.criterion { case .values(let v): return ["col": col.column, "kind": "values", "values": v]; case .custom(let conds, let and): return ["col": col.column, "kind": "custom", "and": and, "conditions": conds.map { ["op": $0.op, "value": $0.value] }]; case .top10(let top, let percent, let value): return ["col": col.column, "kind": "top10", "top": top, "percent": percent, "value": value]; case .unsupported: return ["col": col.column, "kind": "unsupported"] } }; return out
        case "sheet.setAutoFilterCriterion": let ws = try worksheet(args); let col = try args.int("col"); if args.raw["criterion"] == nil || args.raw["criterion"] is NSNull { try ws.setAutoFilterCriterion(column: col, nil) } else { let c = Args(args.dict("criterion")); switch c.optString("kind") ?? "" { case "values": try ws.setAutoFilterCriterion(column: col, .values((c.raw["values"] as? [String]) ?? [])); case "custom": let conds = ((c.raw["conditions"] as? [[String: Any]]) ?? []).map { FilterCondition(op: Args($0).optString("op") ?? "equal", value: Args($0).optString("value") ?? "") }; try ws.setAutoFilterCriterion(column: col, .custom(conds, and: c.optBool("and") ?? false)); case "top10": try ws.setAutoFilterCriterion(column: col, .top10(top: c.optBool("top") ?? true, percent: c.optBool("percent") ?? false, value: c.optDouble("value") ?? 0)); default: throw BridgeError("args", "kind tiêu chí lọc không hợp lệ") } }; return [:]
        case "sheet.removeAutoFilter": try worksheet(args).removeAutoFilter(); return [:]
        case "sheet.setColumnWidth": try worksheet(args).setColumnWidth(col: try args.int("col"), width: try args.double("width"), hidden: args.optBool("hidden") ?? false); return [:]
        case "sheet.setColumnHidden": try worksheet(args).setColumnHidden(col: try args.int("col"), hidden: args.optBool("hidden") ?? true); return [:]
        case "sheet.setRowHeight": try worksheet(args).setRowHeight(row: try args.int("row"), height: try args.double("height"), hidden: args.optBool("hidden") ?? false); return [:]
        case "sheet.setRowHidden": try worksheet(args).setRowHidden(row: try args.int("row"), hidden: args.optBool("hidden") ?? true); return [:]
        case "sheet.setPageSetup": try sheetSetPageSetup(args); return [:]
        case "sheet.setState": let stateText = try args.string("state"); guard let state = SheetState(rawValue: stateText) else { throw BridgeError("args", "trạng thái sheet '\\(stateText)' không hợp lệ") }; try workbook(args).setSheetState(named: try args.string("sheet"), state: state); return [:]
        case "workbook.setCalculationOptions": let modeText = try args.string("calcMode"); guard let mode = CalcMode(rawValue: modeText) else { throw BridgeError("args", "chế độ tính toán '\\(modeText)' không hợp lệ") }; try workbook(args).setCalculationOptions(calcMode: mode, iterate: args.optBool("iterate") ?? false, date1904: args.optBool("date1904") ?? false); return [:]
        case "sheet.setViewOptions": let o = args.dict("options"); try worksheet(args).setViewOptions(WorksheetViewOptions(showGridLines: o["showGridLines"] as? Bool ?? true, showRowColumnHeaders: o["showRowColumnHeaders"] as? Bool ?? true, zoomScale: (o["zoomScale"] as? Int) ?? (o["zoomScale"] as? Double).map(Int.init))); return [:]
        case "sheet.setPrintOptions": let o = args.dict("options"); try worksheet(args).setPrintOptions(WorksheetPrintOptions(gridLines: o["gridLines"] as? Bool ?? false, headings: o["headings"] as? Bool ?? false, horizontalCentered: o["horizontalCentered"] as? Bool ?? false, verticalCentered: o["verticalCentered"] as? Bool ?? false)); return [:]
        case "sheet.setSheetProtection": let o = args.dict("options"); func flag(_ k: String, _ d: Bool) -> Bool { o[k] as? Bool ?? d }; try worksheet(args).setSheetProtection(password: args.optString("password"), options: SheetProtectionOptions(sheet: flag("sheet", true), objects: flag("objects", false), scenarios: flag("scenarios", false), formatCells: flag("formatCells", false), formatColumns: flag("formatColumns", false), formatRows: flag("formatRows", false), insertColumns: flag("insertColumns", false), insertRows: flag("insertRows", false), deleteColumns: flag("deleteColumns", false), deleteRows: flag("deleteRows", false), selectLockedCells: flag("selectLockedCells", false), selectUnlockedCells: flag("selectUnlockedCells", false))); return [:]
        case "workbook.setWorkbookProtection": try workbook(args).setWorkbookProtection(lockStructure: args.optBool("lockStructure") ?? true, password: args.optString("password")); return [:]
        case "sheet.addDataValidation": try sheetAddDataValidation(args); return [:]
        case "sheet.addConditionalFormatting": try sheetAddConditionalFormatting(args); return [:]
        case "sheet.clearConditionalFormatting": let rt = args.optString("range"); var cr: CellRange?; if let rt { guard let parsed = CellRange(rt) else { throw SpreadsheetError.invalidReference(rt) }; cr = parsed }; try worksheet(args).clearConditionalFormatting(range: cr); return [:]
        // GĐ E soạn thảo — đọc/sửa CF/DV/bình luận/bảng/pivot/biểu đồ đã có (GĐ C).
        case "sheet.conditionalFormattings": return try sheetConditionalFormattings(args)
        case "sheet.updateConditionalFormatting": return try sheetUpdateConditionalFormatting(args)
        case "sheet.removeConditionalFormatting": return try sheetRemoveConditionalFormatting(args)
        case "sheet.dataValidations": return try sheetDataValidations(args)
        case "sheet.updateDataValidation": return try sheetUpdateDataValidation(args)
        case "sheet.removeDataValidation": return try sheetRemoveDataValidation(args)
        case "sheet.comments": return try sheetComments(args)
        case "sheet.updateCommentText": try worksheet(args).updateCommentText(at: try args.string("cell"), text: try args.string("text")); return [:]
        case "sheet.removeComment": try worksheet(args).removeComment(at: try args.string("cell")); return [:]
        case "sheet.tables": return try sheetTables(args)
        case "sheet.renameTable": try worksheet(args).renameTable(try args.string("old"), to: try args.string("new")); return ["name": try args.string("new")]
        case "sheet.renameTableColumn": try worksheet(args).renameTableColumn(table: try args.string("table"), column: try args.string("column"), to: try args.string("new")); return [:]
        case "sheet.resizeTable": return try sheetResizeTable(args)
        case "sheet.setTableStyle": return try sheetSetTableStyle(args)
        case "sheet.setTableTotalsRowVisible": return try sheetSetTableTotalsRowVisible(args)
        case "sheet.setTableTotalsRowFunction": try worksheet(args).setTableTotalsRowFunction(table: try args.string("table"), column: try args.string("column"), function: args.raw["function"] as? String); return [:]
        case "sheet.pivotTables": return try sheetPivotTables(args)
        case "sheet.renamePivotTable": try worksheet(args).renamePivotTable(try args.string("old"), to: try args.string("new")); return ["name": try args.string("new")]
        case "sheet.updatePivotDataSource": return try sheetUpdatePivotDataSource(args)
        case "sheet.charts": return try sheetCharts(args)
        case "sheet.setChartTitle": try worksheet(args).setChartTitle(chart: try args.int("chart"), title: try args.string("title")); return [:]
        case "sheet.updateChartSeries": return try sheetUpdateChartSeries(args)
        case "workbook.setTheme": guard try args.string("preset") == "ocean" else { throw BridgeError("args", "preset theme chưa hỗ trợ") }; try workbook(args).setTheme(preset: .ocean); return [:]
        case "setProperties": try setProperties(args); return [:]

        case "doc.read": return try docRead(args)
        case "doc.setText": try paragraph(args).setText(try args.string("text")); return [:]
        case "doc.setStyle": try paragraph(args).setStyle(args.optString("style")); return [:]
        case "doc.setSpacing": try paragraph(args).setSpacing(before: args.optInt("before"), after: args.optInt("after"), line: args.optInt("line"), lineRule: args.optString("lineRule")); return [:]
        case "doc.setRunEffect": try docSetRunEffect(args); return [:]
        case "doc.setNumbering": guard let format = NumberingFormat(rawValue: try args.string("format")) else { throw BridgeError("args", "định dạng numbering không hỗ trợ") }; try paragraph(args).setNumbering(format, level: args.optInt("level") ?? 0); return [:]
        case "doc.removeNumbering": try paragraph(args).removeNumbering(); return [:]
        case "doc.insertField": let p = try paragraph(args); if let before = args.optInt("before") { _ = try p.insertField(instruction: try args.string("instruction"), result: args.optString("result"), beforeRunIndex: before) } else { _ = try p.appendField(instruction: try args.string("instruction"), result: args.optString("result")) }; return [:]
        case "doc.insertFootnote": return ["id": try paragraph(args).appendFootnote(try args.string("text"))]
        case "doc.watermark": return try word(args).watermarkText.map { ["text": $0] } ?? [:]
        case "doc.setRunTextEffects": try docSetRunTextEffects(args); return [:]
        case "doc.setWatermark": try word(args).setWatermark(try args.string("text")); return [:]
        case "doc.removeWatermark": try word(args).removeWatermark(); return [:]
        case "doc.insertEndnote": return ["id": try paragraph(args).appendEndnote(try args.string("text"))]
        case "doc.sections": return ["sections": try word(args).sections.map { sec -> [String: Any] in
            func linked(_ kind: SectionHeaderFooterKind) -> [String: Bool] {
                ["default": sec.isLinkedToPrevious(kind: kind, type: .default),
                 "first": sec.isLinkedToPrevious(kind: kind, type: .first),
                 "even": sec.isLinkedToPrevious(kind: kind, type: .even)]
            }
            var out: [String: Any] = ["index": sec.index, "headerLinked": linked(.header), "footerLinked": linked(.footer),
                                      "breakType": sec.breakType.rawValue, "titlePage": sec.titlePage, "columns": sec.columnCount]
            if let ps = sec.pageSize {
                out["pageWidth"] = ps.width; out["pageHeight"] = ps.height; out["orientation"] = ps.orientation.rawValue
            }
            if let m = sec.margins {
                out["marginTop"] = m.top; out["marginRight"] = m.right; out["marginBottom"] = m.bottom
                out["marginLeft"] = m.left; out["marginHeader"] = m.header; out["marginFooter"] = m.footer; out["marginGutter"] = m.gutter
            }
            return out
        }]
        case "doc.setSectionLinked": try docSetSectionLinked(args); return [:]
        case "doc.setSectionProperties": try docSetSectionProperties(args); return [:]
        case "doc.acceptAllRevisions": return ["count": try word(args).acceptAllRevisions()]
        case "doc.insertImage": return try docInsertImage(args)
        case "doc.rejectAllRevisions": return ["count": try word(args).rejectAllRevisions()]
        case "doc.insertParagraph": return try docInsertParagraph(args)
        case "doc.appendParagraph": _ = try word(args).appendParagraph(try args.string("text"), style: args.optString("style")); return [:]
        case "doc.replace": return ["count": try word(args).replaceText(try args.string("find"), with: try args.string("replace"))]
        // GĐ E soạn thảo — bảng/danh sách/section/bình luận + tracked changes (GĐ B).
        case "doc.addTable": return try docAddTable(args)
        case "doc.insertTable": return try docInsertTable(args)
        case "doc.appendList": return try docAppendList(args)
        case "doc.addSection": return try docAddSection(args)
        case "doc.addComment": return ["id": try paragraph(args).addComment(try args.string("text"), author: try args.string("author"), date: try revisionDate(args))]
        case "doc.comments": return try docComments(args)
        case "doc.replaceTextWithRevision": return try docReplaceTextWithRevision(args)
        case "doc.setRunFormat": try docSetRunFormat(args); return [:]
        case "doc.textboxParagraphs":
            let tps = try word(args).textboxParagraphs
            return ["total": tps.count, "paragraphs": tps.enumerated().map { ["index": $0.offset, "text": $0.element.text] }]

        case "slide.read": return try slideRead(args)
        case "slide.setText": try slideShape(args).setText(try args.string("text")); return [:]
        case "slide.setTitle": try slide(args).setTitle(try args.string("text")); return [:]
        case "slide.renameShape": try slideShape(args).rename(to: try args.string("new")); return [:]
        case "slide.setTableCell": try tableShape(args).setTableCell(row: try args.int("row"), column: try args.int("column"), text: try args.string("text")); return [:]
        case "slide.setNotes": try slide(args).setNotesText(try args.string("text")); return [:]
        case "slide.transition": guard let t = try slide(args).transition else { return ["found": false] }; var td: [String: Any] = ["found": true, "type": t.type]; if let s = t.speed { td["speed"] = s }; if let ms = t.durationMs { td["durationMs"] = ms }; return td
        case "slide.setTransition": try slide(args).setTransition(type: try args.string("type"), speed: args.optString("speed"), durationMs: args.optInt("durationMs")); return [:]
        case "slide.removeTransition": return ["removed": try slide(args).removeTransition()]
        case "slide.animations": return ["animations": try slide(args).animations.map { ["presetID": $0.presetID, "presetClass": $0.presetClass, "shapeId": $0.shapeId] }]
        case "slide.animationSteps": return ["steps": try slide(args).animationSteps.map { s in var d: [String: Any] = ["presetID": s.presetID, "presetClass": s.presetClass, "shapeId": s.shapeId]; if let ms = s.durationMs { d["durationMs"] = ms }; if let ms = s.delayMs { d["delayMs"] = ms }; return d }]
        case "slide.setAnimationTiming": return ["changed": try slide(args).setAnimationTiming(shapeId: try args.int("shapeId"), durationMs: args.optInt("durationMs"), delayMs: args.optInt("delayMs"))]
        case "slide.addFadeEntrance": try slide(args).addFadeEntrance(shapeId: try args.int("shapeId"), delayMs: args.optInt("delayMs") ?? 0, durationMs: args.optInt("durationMs") ?? 600); return [:]
        case "slide.removeAnimations": try slide(args).removeAnimations(); return [:]
        case "slide.addEntranceEffect": try slide(args).addEntranceEffect(shapeId: try args.int("shapeId"), presetID: try args.int("presetID"), presetSubtype: args.optInt("presetSubtype") ?? 0, filter: try args.string("filter"), delayMs: args.optInt("delayMs") ?? 0, durationMs: args.optInt("durationMs") ?? 600); return [:]
        case "slide.addAppearEntrance": try slide(args).addAppearEntrance(shapeId: try args.int("shapeId"), delayMs: args.optInt("delayMs") ?? 0); return [:]
        case "slide.replace": return ["count": try presentation(args).replaceText(try args.string("find"), with: try args.string("replace"))]
        case "slide.delete": try presentation(args).deleteSlide(at: try args.int("index")); return [:]
        case "slide.duplicate": try presentation(args).duplicateSlide(at: try args.int("index")); return ["slides": try presentation(args).slides.count]
        // GĐ E soạn thảo — liệt kê layout + thêm slide từ layout đầy đủ (GĐ D).
        case "slide.layouts": return ["layouts": try presentation(args).layouts.map { ["name": $0.name, "part": $0.part.description] }]
        case "slide.add": return try slideAdd(args)
        case "slide.theme": guard let t = try presentation(args).theme else { return ["found": false] }
            return ["found": true, "name": t.name as Any, "colorSchemeName": t.colorSchemeName as Any,
                    "colors": t.colors, "majorFontLatin": t.majorFontLatin as Any,
                    "minorFontLatin": t.minorFontLatin as Any, "part": t.part]
        case "slide.showSettings": let s = try presentation(args).showSettings
            return ["loop": s.loop, "showAnimation": s.showAnimation, "showNarration": s.showNarration, "useTimings": s.useTimings]
        case "slide.setShowSettings": let deck = try presentation(args); var s = deck.showSettings
            if let v = args.optBool("loop") { s.loop = v }
            if let v = args.optBool("showAnimation") { s.showAnimation = v }
            if let v = args.optBool("showNarration") { s.showNarration = v }
            if let v = args.optBool("useTimings") { s.useTimings = v }
            try deck.setShowSettings(s); return [:]
        case "slide.move": try presentation(args).moveSlide(from: try args.int("from"), to: try args.int("to")); return [:]

        default: throw BridgeError("op", "thao tác '\(op)' không hỗ trợ")
        }
    }

    // MARK: Mở / lưu

    private func open(_ args: Args) throws -> [String: Any] {
        let data: Data
        if let b64 = args.optString("base64") {
            guard let d = Data(base64Encoded: b64) else { throw BridgeError("open", "base64 không hợp lệ") }
            data = d
        } else if let path = args.optString("path") {
            data = try Data(contentsOf: URL(fileURLWithPath: path))
        } else {
            throw BridgeError("open", "cần 'base64' hoặc 'path'")
        }
        counter += 1
        let handle = "h\(counter)"
        // Nhận diện loại theo phần tài liệu chính.
        // `lazy: true` (tùy chọn): mở bảng tính bằng đường lười — hoãn kiểm tra toàn gói tới lúc lưu và không
        // dựng bảng chuỗi trong RAM. Dùng với `sheet.readRows` để hiện màn hình đầu của tệp lớn thật nhanh.
        let lazy = args.optBool("lazy") ?? false
        // Giữ LỖI GỐC của từng loại để báo đúng khi tất cả đều không mở được (trước đây `try?` nuốt hết thành một câu
        // chung, rất khó chẩn đoán). Đường lười là tối ưu: nếu nó lỗi thì thử lại bằng đường đầy đủ trước khi bỏ cuộc.
        var workbookError: Error?, wordError: Error?, presentationError: Error?
        var workbook: Workbook?
        do {
            workbook = lazy ? try Workbook(data: data, deferValidation: true, lazyModel: true) : try Workbook(data: data)
        } catch {
            workbookError = error
            if lazy { workbook = try? Workbook(data: data) }
        }
        if let wb = workbook {
            docs[handle] = .workbook(wb)
        } else {
            do { docs[handle] = .word(try WordDocument(data: data)) }
            catch {
                wordError = error
                do { docs[handle] = .presentation(try Presentation(data: data)) }
                catch {
                    presentationError = error
                    // Báo lỗi của LOẠI khớp phần tài liệu chính (content-type) thay vì câu chung.
                    var reported: (kind: String, error: Error)?
                    if let package = try? OPCPackage(data: data, deferValidation: true),
                       let main = try? package.mainDocumentPart(), let type = package.contentType(of: main) {
                        if type.contains("spreadsheetml"), let e = workbookError { reported = ("bảng tính", e) }
                        else if type.contains("wordprocessingml"), let e = wordError { reported = ("văn bản", e) }
                        else if type.contains("presentationml"), let e = presentationError { reported = ("trình chiếu", e) }
                    }
                    if let reported {
                        throw BridgeError("open", "không mở được \(reported.kind): \(reported.error)")
                    }
                    throw BridgeError("open", "không nhận diện được tệp (không phải DOCX/XLSX/PPTX hợp lệ)")
                }
            }
        }
        var out = try info(handle: handle)
        if args.optBool("recalculate") == true, case .workbook = docs[handle] {
            out["recalc"] = try workbookRecalculate(handle: handle, force: true)
        }
        return out
    }

    /// Tạo tài liệu mới từ trống (GĐ A soạn thảo): `kind` = "xlsx" | "docx" | "pptx".
    /// Đăng ký handle như `open` rồi trả `info(handle:)` — app gọi tiếp `save` để ghi ra file.
    private func newDocument(_ args: Args) throws -> [String: Any] {
        let kind = try args.string("kind")
        counter += 1
        let handle = "h\(counter)"
        switch kind {
        case "xlsx": docs[handle] = .workbook(try Workbook.new())
        case "docx": docs[handle] = .word(try WordDocument.new())
        case "pptx": docs[handle] = .presentation(try Presentation.new())
        default: throw BridgeError("args", "kind '\(kind)' không hỗ trợ (xlsx, docx, pptx)")
        }
        return try info(handle: handle)
    }

    /// Ngày ISO8601 từ tham số `date` (không có → thời điểm hiện tại).
    private func revisionDate(_ args: Args) throws -> Date {
        guard let s = args.optString("date") else { return Date() }
        guard let d = Self.iso8601.date(from: s) else {
            throw BridgeError("args", "date '\(s)' không phải ISO8601")
        }
        return d
    }

    /// Đối tượng `Revision` từ dict `revision` {author, date?}; nil khi không truyền.
    private func revisionArg(_ args: Args) throws -> Revision? {
        let r = args.dict("revision")
        guard !r.isEmpty else { return nil }
        guard let author = r["author"] as? String, !author.isEmpty else {
            throw BridgeError("args", "revision cần 'author'")
        }
        if let s = r["date"] as? String, let d = Self.iso8601.date(from: s) { return Revision(author: author, date: d) }
        return Revision(author: author)
    }

    /// Ngày → chuỗi ISO8601 (UTC) cho kết quả JSON.
    private static let iso8601: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// Tính lại MỌI công thức của workbook bằng `FormulaEngine` và giữ kết quả cho các lần đọc sau của handle.
    ///
    /// Vì sao cần: tệp do phần mềm khác sinh ra thường chỉ có `<f>` mà không có `<v>` (giá trị lưu sẵn) — đọc thẳng thì
    /// ô công thức rỗng. Excel tự tính khi mở; engine trước đây không có lệnh nào làm việc đó qua giao thức.
    /// result: {formulas: số ô công thức đã tính, circular: số ô vòng lặp, ms}.
    @discardableResult
    private func workbookRecalculate(handle: String, force: Bool) throws -> [String: Any] {
        guard case .workbook(let wb)? = docs[handle] else { throw BridgeError("handle", "handle không phải bảng tính") }
        if !force, recalcCache[handle] != nil { return [:] }
        let start = Date()
        let engine = try FormulaEngine(workbook: wb)
        let values = engine.recalculate()
        var bySheet: [String: [CellReference: CellValue]] = [:]
        for (addr, v) in values { bySheet[addr.sheet, default: [:]][addr.ref] = v }
        recalcCache[handle] = bySheet
        return ["formulas": values.count, "circular": engine.circularCells.count,
                "ms": Int(Date().timeIntervalSince(start) * 1000)]
    }

    /// Kết quả tính lại của một sheet khi người gọi xin `recalculate: true` (tính lần đầu nếu handle chưa có); nil nếu
    /// không xin.
    private func recalcValues(_ args: Args, sheetName: String) throws -> [CellReference: CellValue]? {
        guard args.optBool("recalculate") == true else { return nil }
        let handle = try args.string("handle")
        try workbookRecalculate(handle: handle, force: false)
        return recalcCache[handle]?.first(where: { $0.key.caseInsensitiveCompare(sheetName) == .orderedSame })?.value ?? [:]
    }

    private func exportBytes(_ args: Args) throws -> Data {
        switch try doc(args) {
        case .workbook(let wb): return try wb.save()
        case .word(let d): return try d.save()
        case .presentation(let p): return try p.save()
        }
    }

    private func save(_ args: Args) throws -> [String: Any] {
        let url = URL(fileURLWithPath: try args.string("path"))
        switch try doc(args) {
        case .workbook(let wb): try wb.save(to: url)
        case .word(let d): try d.save(to: url)
        case .presentation(let p): try p.save(to: url)
        }
        return [:]
    }

    /// Lưu một batch delta DOCX vào staging; batch không hỗ trợ sẽ bị từ chối trước khi ghi tệp.
    private func docxSaveDelta(_ args: Args) throws -> [String: Any] {
        guard let sourcePath = args.optString("source_document_path") ?? args.optString("sourcePath"),
              let targetPath = args.optString("target_path") ?? args.optString("targetPath") else {
            throw BridgeError("args", "cần source_document_path và target_path")
        }
        let sourceURL = URL(fileURLWithPath: sourcePath).standardizedFileURL
        let targetURL = URL(fileURLWithPath: targetPath).standardizedFileURL
        guard sourceURL != targetURL else { throw BridgeError("path", "đường dẫn staging phải khác đường dẫn nguồn") }
        guard let delta = args.raw["delta"] as? [String: Any] else {
            throw BridgeError("delta", "delta phải là JSON object")
        }

        var unsupported: [String] = []
        let allowedKeys: Set<String> = ["paragraphs", "cells", "stories"]
        for key in delta.keys where !allowedKeys.contains(key) { unsupported.append("delta.\(key)") }
        let paragraphs = delta["paragraphs"] as? [[String: Any]] ?? []
        let cells = delta["cells"] as? [[String: Any]] ?? []
        let stories = delta["stories"] as? [[String: Any]] ?? []
        for key in allowedKeys where delta[key] != nil && !(delta[key] is [[String: Any]]) {
            unsupported.append("\(key) must be an array")
        }
        for (i, item) in paragraphs.enumerated() {
            let op = item["op"] as? String ?? "unknown"
            let keys: Set<String>
            switch op {
            case "setText": keys = ["op", "index", "text"]
            case "replaceText": keys = ["op", "index", "find", "replace"]
            case "alignment": keys = ["op", "index", "value"]
            case "insert": keys = ["op", "index", "text", "style"]
            case "delete": keys = ["op", "index"]
            case "append": keys = ["op", "text", "style"]
            default: unsupported.append("paragraphs[\(i)]: \(op)"); continue
            }
            for key in item.keys where !keys.contains(key) { unsupported.append("paragraphs[\(i)].\(key)") }
            if op != "append" && !(item["index"] is Int) { unsupported.append("paragraphs[\(i)].index") }
            if ["setText", "insert", "append"].contains(op) && !(item["text"] is String) { unsupported.append("paragraphs[\(i)].text") }
            if op == "replaceText" && (!(item["find"] is String) || !(item["replace"] is String)) { unsupported.append("paragraphs[\(i)].find/replace") }
            if op == "alignment", let value = item["value"] {
                guard let alignment = value as? String, ["left", "center", "right", "both"].contains(alignment) else {
                    unsupported.append("paragraphs[\(i)].value")
                    continue
                }
            }
            if let style = item["style"], !(style is String) { unsupported.append("paragraphs[\(i)].style") }
        }
        for (i, item) in cells.enumerated() {
            let keys: Set<String> = ["table", "row", "column", "text"]
            for key in item.keys where !keys.contains(key) { unsupported.append("cells[\(i)].\(key)") }
            for key in ["table", "row", "column"] where !(item[key] is Int) { unsupported.append("cells[\(i)].\(key)") }
            if !(item["text"] is String) { unsupported.append("cells[\(i)].text") }
        }
        for (i, item) in stories.enumerated() {
            let keys: Set<String> = ["kind", "story", "paragraph", "text"]
            for key in item.keys where !keys.contains(key) { unsupported.append("stories[\(i)].\(key)") }
            if !["header", "footer"].contains(item["kind"] as? String ?? "") { unsupported.append("stories[\(i)].kind") }
            for key in ["story", "paragraph"] where !(item[key] is Int) { unsupported.append("stories[\(i)].\(key)") }
            if !(item["text"] is String) { unsupported.append("stories[\(i)].text") }
        }
        guard unsupported.isEmpty else {
            return ["ok": false, "changedParts": [String](), "unsupported": unsupported.sorted()]
        }

        let sourceData = try Data(contentsOf: sourceURL)
        let document = try WordDocument(data: sourceData)
        // Kiểm tra chỉ số trước khi sửa để lỗi delta không tạo tệp đích dở dang.
        // `document.paragraphs` dựng lại cả danh sách mỗi lần gọi (O(số đoạn)): lấy một lần cho cả vòng kiểm tra.
        let sourceParagraphCount = document.paragraphs.count
        for (i, item) in paragraphs.enumerated() where item["op"] as? String != "append" {
            guard let index = item["index"] as? Int, (0..<sourceParagraphCount).contains(index) else {
                throw BridgeError("delta", "paragraphs[\(i)].index ngoài phạm vi")
            }
        }
        for (i, item) in cells.enumerated() {
            guard let ti = item["table"] as? Int, document.tables.indices.contains(ti),
                  let ri = item["row"] as? Int, let ci = item["column"] as? Int,
                  document.tables[ti].cell(row: ri, column: ci) != nil else {
                throw BridgeError("delta", "cells[\(i)] ngoài phạm vi")
            }
        }
        for (i, item) in stories.enumerated() {
            let list = (item["kind"] as? String) == "header" ? document.headers : document.footers
            guard let si = item["story"] as? Int, list.indices.contains(si),
                  let pi = item["paragraph"] as? Int, list[si].paragraphs.indices.contains(pi) else {
                throw BridgeError("delta", "stories[\(i)] ngoài phạm vi")
            }
        }

        // Danh sách đoạn chỉ dựng lại sau thao tác đổi cấu trúc (insert/delete/append): setText/replaceText/alignment
        // không đổi danh sách nên dùng lại, tránh O(số đoạn) cho mỗi thao tác. Chỉ số vẫn theo trạng thái HIỆN TẠI.
        var currentParagraphs = document.paragraphs
        for item in paragraphs {
            let op = item["op"] as! String
            let text = item["text"] as? String ?? ""
            let index = item["index"] as? Int
            switch op {
            case "setText": currentParagraphs[index!].setText(text)
            case "replaceText": _ = currentParagraphs[index!].replaceText(item["find"] as! String, with: item["replace"] as! String)
            case "alignment": currentParagraphs[index!].alignment = item["value"] as? String
            case "insert":
                _ = try document.insertParagraph(text, style: item["style"] as? String, after: currentParagraphs[index!])
                currentParagraphs = document.paragraphs
            case "delete":
                try document.removeParagraph(currentParagraphs[index!])
                currentParagraphs = document.paragraphs
            case "append":
                _ = document.appendParagraph(text, style: item["style"] as? String)
                currentParagraphs = document.paragraphs
            default: break
            }
        }
        for item in cells {
            document.tables[item["table"] as! Int].cell(row: item["row"] as! Int, column: item["column"] as! Int)!.setText(item["text"] as! String)
        }
        for item in stories {
            let list = (item["kind"] as! String) == "header" ? document.headers : document.footers
            list[item["story"] as! Int].paragraphs[item["paragraph"] as! Int].setText(item["text"] as! String)
        }

        // Văn bản thân được so từng đoạn một lần; `allStories` chứa cả thân nên bỏ thân khỏi so sánh story để không tính
        // văn bản cả tài liệu hai lần (tài liệu 120.000 đoạn: ~2,3 s).
        let expectedParagraphTexts = document.paragraphs.map(\.text)
        let expectedStoryTexts = document.allStories.dropFirst().map(\.text)
        do {
            // Lưu truyền phát với kiểm chứng NHẸ: phần lớn không parse lại DOM; phần document.xml đã sửa được parse đầy
            // đủ ngay bên dưới khi mở lại và so văn bản.
            try document.package.saveStreaming(to: targetURL)
            let savedData = try Data(contentsOf: targetURL)
            let reopened = try WordDocument(data: savedData)
            guard reopened.paragraphs.map(\.text) == expectedParagraphTexts,
                  reopened.allStories.dropFirst().map(\.text) == expectedStoryTexts,
                  reopened.tables.count == document.tables.count else {
                throw BridgeError("reopen", "nội dung DOCX sau khi mở lại không khớp")
            }
            for item in cells {
                let cell = reopened.tables[item["table"] as! Int].cell(row: item["row"] as! Int, column: item["column"] as! Int)
                guard cell?.text == item["text"] as? String else { throw BridgeError("reopen", "ô bảng sau khi mở lại không khớp") }
            }
            return ["ok": true, "changedParts": try Self.changedZipParts(before: sourceData, after: savedData), "unsupported": [String]()]
        } catch {
            try? FileManager.default.removeItem(at: targetURL)
            throw error
        }
    }

    /// Lưu delta PPTX vào staging, mở lại kiểm tra và chỉ báo thành công khi nội dung khớp.
    private func pptxSaveDelta(_ args: Args) throws -> [String: Any] {
        guard let sourcePath = args.optString("source_document_path") ?? args.optString("sourcePath"),
              let targetPath = args.optString("target_path") ?? args.optString("targetPath") else {
            throw BridgeError("args", "cần source_document_path và target_path")
        }
        let sourceURL = URL(fileURLWithPath: sourcePath).standardizedFileURL
        let targetURL = URL(fileURLWithPath: targetPath).standardizedFileURL
        guard sourceURL != targetURL else { throw BridgeError("path", "đường dẫn staging phải khác đường dẫn nguồn") }
        guard let delta = args.raw["delta"] as? [String: Any] else {
            throw BridgeError("delta", "delta phải là JSON object")
        }

        var unsupported: [String] = []
        for key in delta.keys where key != "slides" { unsupported.append("delta.\(key)") }
        let operations = delta["slides"] as? [[String: Any]] ?? []
        if delta["slides"] != nil && !(delta["slides"] is [[String: Any]]) {
            unsupported.append("slides must be an array")
        }
        for (i, operation) in operations.enumerated() {
            let name = operation["op"] as? String ?? "unknown"
            let allowed: Set<String>
            switch name {
            case "shape.replaceText": allowed = ["op", "slide", "shape", "find", "replace"]
            case "shape.rename": allowed = ["op", "slide", "shape", "name"]
            case "slide.setNotes", "slide.setTitle": allowed = ["op", "slide", "text"]
            case "slide.add": allowed = ["op", "layoutName", "index"]
            case "slide.delete": allowed = ["op", "slide"]
            default:
                unsupported.append("slides[\(i)]: \(name)")
                continue
            }
            for key in operation.keys where !allowed.contains(key) { unsupported.append("slides[\(i)].\(key)") }
            if name == "slide.add" {
                if !(operation["layoutName"] is String) { unsupported.append("slides[\(i)].layoutName") }
                if let index = operation["index"], !(index is Int) { unsupported.append("slides[\(i)].index") }
            } else if !(operation["slide"] is Int) {
                unsupported.append("slides[\(i)].slide")
            }
            if ["shape.replaceText", "shape.rename"].contains(name), !(operation["shape"] is String) {
                unsupported.append("slides[\(i)].shape")
            }
            if name == "shape.replaceText" {
                for key in ["find", "replace"] where !(operation[key] is String) { unsupported.append("slides[\(i)].\(key)") }
            }
            if name == "shape.rename", !(operation["name"] is String) { unsupported.append("slides[\(i)].name") }
            if ["slide.setNotes", "slide.setTitle"].contains(name), !(operation["text"] is String) {
                unsupported.append("slides[\(i)].text")
            }
        }
        guard unsupported.isEmpty else {
            return ["ok": false, "changedParts": [String](), "unsupported": unsupported.sorted()]
        }

        let sourceData = try Data(contentsOf: sourceURL)
        let presentation = try Presentation(data: sourceData)
        // `presentation.slides` dựng lại mọi Slide mỗi lần gọi (O(số slide)): lấy một lần cho cả các vòng kiểm tra và áp dụng
        // (danh sách này không đổi cho tới khi thêm/xóa slide ở cuối).
        let sourceSlides = presentation.slides
        let sourceSlideCount = sourceSlides.count
        for (i, operation) in operations.enumerated() {
            let name = operation["op"] as! String
            if name == "slide.add" {
                let layoutName = operation["layoutName"] as! String
                guard presentation.layouts.contains(where: { $0.name == layoutName }) else {
                    throw BridgeError("delta", "slides[\(i)].layoutName không tồn tại: \(layoutName)")
                }
                continue
            }
            let index = operation["slide"] as! Int
            guard (0..<sourceSlideCount).contains(index) else {
                throw BridgeError("delta", "slides[\(i)].slide ngoài phạm vi")
            }
            if ["shape.replaceText", "shape.rename"].contains(name),
               sourceSlides[index].shape(named: operation["shape"] as! String) == nil {
                throw BridgeError("delta", "slides[\(i)].shape không tồn tại")
            }
            if name == "slide.setTitle", sourceSlides[index].titleShape == nil {
                throw BridgeError("delta", "slides[\(i)] không có placeholder tiêu đề")
            }
        }

        let deleteIndexes = operations.filter { $0["op"] as? String == "slide.delete" }.compactMap { $0["slide"] as? Int }
        guard Set(deleteIndexes).count == deleteIndexes.count else {
            throw BridgeError("delta", "không thể xóa cùng một slide nhiều lần")
        }
        guard deleteIndexes.count < sourceSlideCount else {
            throw BridgeError("delta", "bản trình chiếu phải còn ít nhất một slide")
        }
        var remainingCount = sourceSlideCount - deleteIndexes.count
        for (i, operation) in operations.enumerated() where operation["op"] as? String == "slide.add" {
            if let index = operation["index"] as? Int, !(0...remainingCount).contains(index) {
                throw BridgeError("delta", "slides[\(i)].index ngoài phạm vi")
            }
            remainingCount += 1
        }

        do {
            for operation in operations where !["slide.add", "slide.delete"].contains(operation["op"] as? String ?? "") {
                let slide = sourceSlides[operation["slide"] as! Int] // đã kiểm phạm vi ở vòng trên
                switch operation["op"] as! String {
                case "shape.replaceText":
                    let shape = slide.shape(named: operation["shape"] as! String)!
                    _ = shape.replaceText(operation["find"] as! String, with: operation["replace"] as! String)
                case "shape.rename":
                    try slide.shape(named: operation["shape"] as! String)!.rename(to: operation["name"] as! String)
                case "slide.setNotes": try slide.setNotesText(operation["text"] as! String)
                case "slide.setTitle": try slide.setTitle(operation["text"] as! String)
                default: break
                }
            }
            let deletes = operations.filter { $0["op"] as? String == "slide.delete" }.map { $0["slide"] as! Int }.sorted(by: >)
            for index in deletes { try presentation.deleteSlide(at: index) }
            for operation in operations where operation["op"] as? String == "slide.add" {
                let layoutName = operation["layoutName"] as! String
                guard let layout = presentation.layouts.first(where: { $0.name == layoutName })?.part else {
                    throw BridgeError("delta", "layout không tồn tại: \(layoutName)")
                }
                _ = try presentation.addSlide(layout: layout, at: operation["index"] as? Int)
            }

            let expectedSlides = presentation.slides.map { ($0.title, $0.notesText, $0.allShapes.map(\.name), $0.text) }
            try presentation.save(to: targetURL)
            let savedData = try Data(contentsOf: targetURL)
            let reopened = try Presentation(data: savedData)
            let reopenedSlides = reopened.slides
            guard reopenedSlides.count == expectedSlides.count else {
                throw BridgeError("reopen", "số slide sau khi mở lại không khớp")
            }
            for (index, expected) in expectedSlides.enumerated() {
                let actual = reopenedSlides[index]
                guard actual.title == expected.0, actual.notesText == expected.1,
                      actual.allShapes.map(\.name) == expected.2, actual.text == expected.3 else {
                    throw BridgeError("reopen", "nội dung slide \(index + 1) sau khi mở lại không khớp")
                }
                let notesRelationshipCount = try reopened.package.relationships(of: actual.part).filter(.notesSlide).count
                guard notesRelationshipCount <= 1 else {
                    throw BridgeError("reopen", "slide \(index + 1) có nhiều hơn một quan hệ notesSlide sau khi mở lại")
                }
            }
            return ["ok": true, "changedParts": try Self.changedZipParts(before: sourceData, after: savedData), "unsupported": [String]()]
        } catch {
            try? FileManager.default.removeItem(at: targetURL)
            throw error
        }
    }

    /// Lưu một batch delta XLSX vào staging; từ chối toàn batch nếu có thao tác chưa hỗ trợ.
    private func xlsxSaveDelta(_ args: Args) throws -> [String: Any] {
        guard let sourcePath = args.optString("source_document_path") ?? args.optString("sourcePath"),
              let targetPath = args.optString("target_path") ?? args.optString("targetPath") else {
            throw BridgeError("args", "cần source_document_path và target_path")
        }
        let sourceURL = URL(fileURLWithPath: sourcePath).standardizedFileURL
        let targetURL = URL(fileURLWithPath: targetPath).standardizedFileURL
        guard sourceURL != targetURL else {
            throw BridgeError("path", "đường dẫn staging phải khác đường dẫn nguồn")
        }
        guard let delta = args.raw["delta"] as? [String: Any] else {
            throw BridgeError("delta", "delta phải là JSON object")
        }

        var unsupported: [String] = []
        let allowedDeltaKeys: Set<String> = ["cells", "cleared_cells", "structural_ops"]
        for key in delta.keys where !allowedDeltaKeys.contains(key) {
            unsupported.append("delta.\(key)")
        }
        let cells = delta["cells"] as? [[String: Any]] ?? []
        let clearedCells = delta["cleared_cells"] as? [[String: Any]] ?? []
        let structuralOps = delta["structural_ops"] as? [[String: Any]] ?? []
        if delta["cells"] != nil && !(delta["cells"] is [[String: Any]]) {
            unsupported.append("cells must be an array")
        }
        if delta["cleared_cells"] != nil && !(delta["cleared_cells"] is [[String: Any]]) {
            unsupported.append("cleared_cells must be an array")
        }
        if delta["structural_ops"] != nil && !(delta["structural_ops"] is [[String: Any]]) {
            unsupported.append("structural_ops must be an array")
        }
        for (index, operation) in structuralOps.enumerated() {
            let name = operation["op"] as? String ?? "unknown"
            let operationArgs = operation["args"] as? [String: Any] ?? [:]
            let allowed: Set<String>
            switch name {
            case "sheet.freezePanes": allowed = ["sheet", "rows", "cols"]
            case "sheet.setTabColor": allowed = ["sheet", "color"]
            case "sheet.setPrintArea": allowed = ["sheet", "range"]
            default:
                unsupported.append("structural_ops[\(index)]: \(name)")
                continue
            }
            for key in operation.keys where key != "op" && key != "args" {
                unsupported.append("structural_ops[\(index)].\(key)")
            }
            for key in operationArgs.keys where !allowed.contains(key) {
                unsupported.append("structural_ops[\(index)].args.\(key)")
            }
            if !(operationArgs["sheet"] is String) {
                unsupported.append("structural_ops[\(index)].args.sheet")
            }
            switch name {
            case "sheet.freezePanes":
                if !(operationArgs["rows"] is Int) || !(operationArgs["cols"] is Int) {
                    unsupported.append("structural_ops[\(index)].args.rows/cols")
                }
            case "sheet.setTabColor":
                if !(operationArgs["color"] is String) { unsupported.append("structural_ops[\(index)].args.color") }
            case "sheet.setPrintArea":
                if !(operationArgs["range"] is String) { unsupported.append("structural_ops[\(index)].args.range") }
            default: break
            }
        }

        for (index, cell) in cells.enumerated() {
            let keys: Set<String> = ["sheet", "ref", "value", "type", "formula", "cached", "cachedType", "styleIndex"]
            for key in cell.keys where !keys.contains(key) {
                unsupported.append("cells[\(index)].\(key)")
            }
            if cell["formula"] == nil {
                guard cell["value"] != nil, let type = cell["type"] as? String,
                      ["number", "string", "bool", "boolean", "error", "empty"].contains(type) else {
                    unsupported.append("cells[\(index)]: value/type")
                    continue
                }
            } else if !(cell["formula"] is String) {
                unsupported.append("cells[\(index)].formula")
            }
            if let style = cell["styleIndex"], !(style is Int) || (style as? Int ?? -1) < 0 {
                unsupported.append("cells[\(index)].styleIndex")
            }
        }
        for (index, cell) in clearedCells.enumerated() {
            let keys: Set<String> = ["sheet", "range"]
            for key in cell.keys where !keys.contains(key) {
                unsupported.append("cleared_cells[\(index)].\(key)")
            }
            if !(cell["sheet"] is String) || !(cell["range"] is String) {
                unsupported.append("cleared_cells[\(index)]: sheet/range")
            }
        }
        guard unsupported.isEmpty else {
            return ["ok": false, "changedParts": [String](), "unsupported": unsupported.sorted()]
        }

        // Đường nhanh: delta chỉ gồm ghi Ô (giá trị, công thức, chỉ số định dạng) — không xóa ô, không thao tác cấu
        // trúc — thì vá thẳng byte của sheet, lưu truyền phát và kiểm lại bằng đọc theo cửa sổ hàng: không dựng DOM
        // cả sheet, không đọc cả tệp vào RAM nhiều lần. Trường hợp đường vá từ chối thì rơi về đường DOM bên dưới
        // (chưa có gì được ghi ra đĩa).
        if structuralOps.isEmpty, !(cells.isEmpty && clearedCells.isEmpty),
           let fast = try xlsxSaveCellsFast(sourceURL: sourceURL, targetURL: targetURL, cells: cells,
                                            clearedCells: clearedCells) {
            return fast
        }

        let sourceData = try Data(contentsOf: sourceURL)
        let workbook = try Workbook(data: sourceData)
        for (index, cell) in cells.enumerated() {
            guard let style = cell["styleIndex"] as? Int else { continue }
            if style > 0 && style >= (workbook.styles?.cellFormatCount ?? 0) {
                unsupported.append("cells[\(index)].styleIndex: không tồn tại style \(style)")
            }
        }
        guard unsupported.isEmpty else {
            return ["ok": false, "changedParts": [String](), "unsupported": unsupported.sorted()]
        }
        for (index, cell) in cells.enumerated() {
            guard let sheetName = cell["sheet"] as? String, let reference = cell["ref"] as? String,
                  CellReference(reference) != nil else {
                throw BridgeError("delta", "cells[\(index)] cần sheet và ref hợp lệ")
            }
            let worksheet = try workbook.worksheet(named: sheetName)
            if let formula = cell["formula"] as? String {
                let cachedValue = cell["cached"]
                let cachedType = cell["cachedType"] as? String ?? (cachedValue is String ? "string" : "number")
                let cached = try deltaCellValue(cachedValue, type: cachedValue == nil ? "empty" : cachedType)
                try worksheet.setFormula(formula, at: reference, cachedValue: cached)
            } else {
                try worksheet.setValue(deltaCellValue(cell["value"], type: cell["type"] as? String ?? "empty"), at: reference)
            }
            if let style = cell["styleIndex"] as? Int { try worksheet.setStyleIndex(style, at: reference) }
        }
        for (index, cell) in clearedCells.enumerated() {
            guard let sheetName = cell["sheet"] as? String, let rangeText = cell["range"] as? String,
                  let range = CellRange(rangeText) else {
                throw BridgeError("delta", "cleared_cells[\(index)] cần sheet và range hợp lệ")
            }
            let worksheet = try workbook.worksheet(named: sheetName)
            for existing in worksheet.cells where range.contains(existing.reference) {
                try worksheet.clear(existing.reference.a1)
            }
        }
        for operation in structuralOps {
            let name = operation["op"] as! String
            let operationArgs = operation["args"] as! [String: Any]
            let worksheet = try workbook.worksheet(named: operationArgs["sheet"] as! String)
            switch name {
            case "sheet.freezePanes":
                try worksheet.setFreezePanes(rows: operationArgs["rows"] as! Int, cols: operationArgs["cols"] as! Int)
            case "sheet.setTabColor":
                try worksheet.setTabColor(rgbHex: operationArgs["color"] as! String)
            case "sheet.setPrintArea":
                let rangeText = operationArgs["range"] as! String
                guard let range = CellRange(rangeText) else {
                    throw BridgeError("delta", "vùng in không hợp lệ: \(rangeText)")
                }
                try worksheet.setPrintArea(range: range)
            default: break
            }
        }

        try workbook.save(to: targetURL)
        do {
            let savedData = try Data(contentsOf: targetURL)
            let reopened = try Workbook(data: savedData)
            guard reopened.sheets.map(\.name) == workbook.sheets.map(\.name) else {
                throw BridgeError("reopen", "danh sách sheet sau khi mở lại không khớp")
            }
            // Mỗi ô chỉ kiểm lần ghi CUỐI trong delta (cùng một ô có thể xuất hiện nhiều lần; lần sau thắng).
            var lastIndex: [String: Int] = [:]
            for (index, cell) in cells.enumerated() {
                lastIndex["\((cell["sheet"] as? String ?? "").lowercased())\u{0}\((cell["ref"] as? String ?? "").uppercased())"] = index
            }
            for (index, cell) in cells.enumerated() {
                let key = "\((cell["sheet"] as? String ?? "").lowercased())\u{0}\((cell["ref"] as? String ?? "").uppercased())"
                guard lastIndex[key] == index else { continue }
                let sheet = try reopened.worksheet(named: cell["sheet"] as! String)
                let reference = cell["ref"] as! String
                // Xóa áp SAU mọi lần ghi: ô nằm trong vùng xóa kết thúc ở trạng thái trống (định dạng vẫn đúng như đã đặt).
                let writtenRef = CellReference(reference)
                let wasCleared = clearedCells.contains { c in
                    guard let sheetName = c["sheet"] as? String, let text = c["range"] as? String,
                          let range = CellRange(text), let writtenRef else { return false }
                    return sheetName.lowercased() == (cell["sheet"] as? String ?? "").lowercased() && range.contains(writtenRef)
                }
                if wasCleared {
                    let actual = try sheet.cell(reference)
                    guard actual?.formula == nil, (actual?.value ?? .empty) == .empty else {
                        throw BridgeError("reopen", "ô \(reference) còn nội dung sau khi xóa")
                    }
                } else if let formula = cell["formula"] as? String {
                    guard try sheet.cell(reference)?.formula == (formula.hasPrefix("=") ? String(formula.dropFirst()) : formula) else {
                        throw BridgeError("reopen", "công thức \(reference) không khớp sau khi mở lại")
                    }
                } else {
                    let expected = try deltaCellValue(cell["value"], type: cell["type"] as? String ?? "empty")
                    guard try sheet.value(reference) == expected else {
                        throw BridgeError("reopen", "giá trị \(reference) không khớp sau khi mở lại")
                    }
                }
                if let style = cell["styleIndex"] as? Int {
                    guard try sheet.cell(reference)?.styleIndex == style else {
                        throw BridgeError("reopen", "định dạng \(reference) không khớp sau khi mở lại")
                    }
                }
            }
            let changedParts = try Self.changedZipParts(before: sourceData, after: savedData)
            return ["ok": true, "changedParts": changedParts, "unsupported": [String](), "path": "dom"]
        } catch {
            try? FileManager.default.removeItem(at: targetURL)
            throw error
        }
    }

    /// Đường nhanh của `xlsx.save` cho delta chỉ gồm ghi ô (giá trị, công thức, chỉ số định dạng). Trả `nil`
    /// (chưa ghi gì ra đĩa) khi đường vá từ chối — người gọi rơi về đường DOM. Kiểm tra sau khi lưu: mở lại tệp
    /// đích bằng đường lười, so danh sách sheet và từng ô đã ghi (nội dung và định dạng cuối cùng của mỗi ô, như
    /// đường DOM); sai thì xóa tệp đích.
    private func xlsxSaveCellsFast(sourceURL: URL, targetURL: URL, cells: [[String: Any]],
                                   clearedCells: [[String: Any]] = []) throws -> [String: Any]? {
        struct Edit {
            let sheet: String
            let ref: CellReference
            let value: CellValue?   // ghi giá trị (khi không có công thức)
            let formula: String?    // công thức đã bỏ "=" đầu
            let cached: CellValue
            let style: Int?
        }
        var edits: [Edit] = []
        for (index, cell) in cells.enumerated() {
            guard let sheetName = cell["sheet"] as? String, let reference = cell["ref"] as? String,
                  let ref = CellReference(reference) else {
                throw BridgeError("delta", "cells[\(index)] cần sheet và ref hợp lệ")
            }
            let style = cell["styleIndex"] as? Int
            if let formula = cell["formula"] as? String {
                let cachedValue = cell["cached"]
                let cachedType = cell["cachedType"] as? String ?? (cachedValue is String ? "string" : "number")
                let cached = try deltaCellValue(cachedValue, type: cachedValue == nil ? "empty" : cachedType)
                edits.append(Edit(sheet: sheetName, ref: ref, value: nil,
                                  formula: formula.hasPrefix("=") ? String(formula.dropFirst()) : formula,
                                  cached: cached, style: style))
            } else {
                edits.append(Edit(sheet: sheetName, ref: ref,
                                  value: try deltaCellValue(cell["value"], type: cell["type"] as? String ?? "empty"),
                                  formula: nil, cached: .empty, style: style))
            }
        }

        var clears: [(sheet: String, range: CellRange)] = []
        for (index, cell) in clearedCells.enumerated() {
            guard let sheetName = cell["sheet"] as? String, let rangeText = cell["range"] as? String,
                  let range = CellRange(rangeText) else {
                throw BridgeError("delta", "cleared_cells[\(index)] cần sheet và range hợp lệ")
            }
            clears.append((sheetName, range))
        }

        let workbook = try Workbook(contentsOf: sourceURL, deferValidation: true, lazyModel: true)
        // Chỉ số định dạng phải tồn tại (như đường DOM): thiếu thì báo không hỗ trợ, không ghi gì.
        var missingStyles: [String] = []
        for (index, e) in edits.enumerated() {
            if let style = e.style, style > 0, style >= (workbook.styles?.cellFormatCount ?? 0) {
                missingStyles.append("cells[\(index)].styleIndex: không tồn tại style \(style)")
            }
        }
        guard missingStyles.isEmpty else {
            return ["ok": false, "changedParts": [String](), "unsupported": missingStyles.sorted()]
        }

        var order: [String] = []
        var bySheet: [String: [Edit]] = [:]
        var sheetNames: [String: String] = [:]
        for e in edits {
            let key = e.sheet.lowercased()
            if bySheet[key] == nil && sheetNames[key] == nil { order.append(key) }
            sheetNames[key] = sheetNames[key] ?? e.sheet
            bySheet[key, default: []].append(e)
        }
        for c in clears {
            let key = c.sheet.lowercased()
            if bySheet[key] == nil && sheetNames[key] == nil { order.append(key) }
            sheetNames[key] = sheetNames[key] ?? c.sheet
        }
        do {
            for key in order {
                let list = bySheet[key] ?? []
                let patcher = try workbook.patcher(forSheetNamed: sheetNames[key] ?? key)
                for c in clears where c.sheet.lowercased() == key { patcher.clear(range: c.range) }
                for e in list {
                    if let formula = e.formula {
                        try patcher.setFormula(formula, cachedValue: e.cached, at: e.ref)
                    } else if let value = e.value {
                        try patcher.setValue(value, at: e.ref)
                    }
                    if let style = e.style { try patcher.setStyleIndex(style, at: e.ref) }
                }
                try patcher.commit()
            }
        } catch SheetPatchError.unsupported {
            return nil
        }

        try workbook.saveStreaming(to: targetURL)
        do {
            let reopened = try Workbook(contentsOf: targetURL, deferValidation: true, lazyModel: true)
            guard reopened.sheets.map(\.name) == workbook.sheets.map(\.name) else {
                throw BridgeError("reopen", "danh sách sheet sau khi mở lại không khớp")
            }
            // Mỗi ô chỉ kiểm trạng thái CUỐI: nội dung của lần ghi nội dung cuối, định dạng của lần đặt định dạng cuối
            // (delta có thể nhắc cùng một ô nhiều lần; ghi nội dung không đổi định dạng đã đặt).
            struct Expected { var value: CellValue?; var formula: String?; var style: Int?; var sheet: String; var ref: CellReference }
            var expected: [String: Expected] = [:]
            var keys: [String] = []
            for e in edits {
                let key = "\(e.sheet.lowercased())\u{0}\(e.ref.a1)"
                var x = expected[key] ?? Expected(value: nil, formula: nil, style: nil, sheet: e.sheet, ref: e.ref)
                if expected[key] == nil { keys.append(key) }
                if e.formula != nil { x.formula = e.formula; x.value = nil } else if let v = e.value { x.value = v; x.formula = nil }
                if let style = e.style { x.style = style }
                // Xóa áp sau mọi lần ghi: ô trong vùng xóa kết thúc ở trạng thái trống (định dạng giữ nguyên).
                if clears.contains(where: { $0.sheet.lowercased() == e.sheet.lowercased() && $0.range.contains(e.ref) }) {
                    x.value = .empty; x.formula = nil
                }
                expected[key] = x
            }
            var readers: [String: SheetRowReader] = [:]
            for key in keys {
                guard let x = expected[key] else { continue }
                let sheetKey = x.sheet.lowercased()
                let reader: SheetRowReader
                if let cached = readers[sheetKey] {
                    reader = cached
                } else {
                    reader = try reopened.rowReader(forSheetNamed: x.sheet)
                    readers[sheetKey] = reader
                }
                let actual = try reader.cell(x.ref)
                if let formula = x.formula {
                    guard actual?.formula == formula else {
                        throw BridgeError("reopen", "công thức \(x.ref.a1) không khớp sau khi mở lại")
                    }
                } else if let value = x.value {
                    guard (actual?.value ?? .empty) == value else {
                        throw BridgeError("reopen", "giá trị \(x.ref.a1) không khớp sau khi mở lại")
                    }
                }
                if let style = x.style {
                    guard (actual?.styleIndex ?? 0) == style else {
                        throw BridgeError("reopen", "định dạng \(x.ref.a1) không khớp sau khi mở lại")
                    }
                }
            }
            // Vùng xóa: sau khi mở lại không ô nào trong vùng còn giá trị hay công thức.
            for c in clears {
                let reader = try reopened.rowReader(forSheetNamed: c.sheet)
                for cell in try reader.cells(in: c.range) where cell.value != .empty || cell.formula != nil {
                    throw BridgeError("reopen", "ô \(cell.reference.a1) còn nội dung sau khi xóa")
                }
            }
            let changedParts = try Self.changedZipParts(beforeURL: sourceURL, afterURL: targetURL)
            return ["ok": true, "changedParts": changedParts, "unsupported": [String](), "path": "patch"]
        } catch {
            try? FileManager.default.removeItem(at: targetURL)
            throw error
        }
    }

    private func deltaCellValue(_ value: Any?, type: String) throws -> CellValue {
        switch type {
        case "number":
            if let number = value as? Double { return .number(number) }
            if let number = value as? Int { return .number(Double(number)) }
            if let text = value as? String, let number = Double(text) { return .number(number) }
            throw BridgeError("delta", "giá trị số không hợp lệ")
        case "string":
            guard let text = value as? String else { throw BridgeError("delta", "giá trị chuỗi không hợp lệ") }
            return .string(text)
        case "bool", "boolean":
            guard let flag = value as? Bool else { throw BridgeError("delta", "giá trị boolean không hợp lệ") }
            return .bool(flag)
        case "error":
            guard let text = value as? String else { throw BridgeError("delta", "giá trị lỗi không hợp lệ") }
            return .error(text)
        case "empty": return .empty
        default: throw BridgeError("delta", "kiểu ô '\(type)' không hỗ trợ")
        }
    }

    /// Như `changedZipParts(before:after:)` nhưng không giải nén phần nào trừ khi cần: khác CRC hoặc cỡ ⇒ đã đổi;
    /// cùng CRC, cỡ, phương thức và byte nén ⇒ không đổi (phần không sửa được chép nguyên byte nén); chỉ khi byte nén
    /// khác mà CRC/cỡ trùng mới giải nén so nội dung. Kết quả đúng như bản so toàn bộ nội dung.
    private static func changedZipParts(beforeURL: URL, afterURL: URL) throws -> [String] {
        let oldArchive = try ZipArchive(contentsOf: beforeURL)
        let newArchive = try ZipArchive(contentsOf: afterURL)
        var changed: [String] = []
        for name in Set(oldArchive.entryNames).union(newArchive.entryNames).sorted() {
            guard let oldEntry = oldArchive.entry(name), let newEntry = newArchive.entry(name) else {
                changed.append(name)
                continue
            }
            if oldEntry.crc32 != newEntry.crc32 || oldEntry.uncompressedSize != newEntry.uncompressedSize {
                changed.append(name)
                continue
            }
            if oldEntry.method == newEntry.method,
               oldArchive.rawCompressedData(of: oldEntry) == newArchive.rawCompressedData(of: newEntry) {
                continue
            }
            if try oldArchive.contents(of: oldEntry) != newArchive.contents(of: newEntry) {
                changed.append(name)
            }
        }
        return changed
    }

    private static func changedZipParts(before: Data, after: Data) throws -> [String] {
        let oldArchive = try ZipArchive(data: before)
        let newArchive = try ZipArchive(data: after)
        var changed: [String] = []
        for name in Set(oldArchive.entryNames).union(newArchive.entryNames).sorted() {
            guard let oldEntry = oldArchive.entry(name), let newEntry = newArchive.entry(name) else {
                changed.append(name)
                continue
            }
            if try oldArchive.contents(of: oldEntry) != newArchive.contents(of: newEntry) {
                changed.append(name)
            }
        }
        return changed
    }

    private func info(_ args: Args) throws -> [String: Any] { try info(handle: try args.string("handle")) }

    private func info(handle: String) throws -> [String: Any] {
        guard let d = docs[handle] else { throw BridgeError("handle", "handle '\(handle)' không tồn tại") }
        var out: [String: Any] = ["handle": handle, "kind": d.kind]
        switch d {
        case .workbook(let wb):
            out["sheets"] = wb.sheets.map { ["name": $0.name, "state": $0.state, "kind": "\($0.kind)"] }
        case .word(let doc):
            out["paragraphs"] = doc.paragraphs.count
            out["tables"] = doc.tables.count
        case .presentation(let deck):
            out["slides"] = deck.slides.count
        }
        return out
    }

    // MARK: Lấy đối tượng từ handle

    private func doc(_ args: Args) throws -> Doc {
        guard let d = docs[try args.string("handle")] else { throw BridgeError("handle", "handle không tồn tại") }
        return d
    }

    private func workbook(_ args: Args) throws -> Workbook {
        guard case .workbook(let wb) = try doc(args) else { throw BridgeError("kind", "tài liệu không phải bảng tính") }
        return wb
    }
    private func worksheet(_ args: Args) throws -> Worksheet {
        let wb = try workbook(args)
        if let name = args.optString("sheet") { return try wb.worksheet(named: name) }
        return try wb.worksheet(at: args.optInt("sheetIndex") ?? 0)
    }
    private func word(_ args: Args) throws -> WordDocument {
        guard case .word(let d) = try doc(args) else { throw BridgeError("kind", "tài liệu không phải văn bản") }
        return d
    }
    /// Danh sách đoạn của thân, dùng lại giữa các lệnh không đổi cấu trúc (xem `paragraphListStableOps`).
    private func cachedParagraphs(_ args: Args) throws -> [Paragraph] {
        let handle = try args.string("handle")
        if let cached = paragraphCache[handle] { return cached }
        let list = try word(args).paragraphs
        paragraphCache[handle] = list
        return list
    }
    private func cachedTables(_ args: Args) throws -> [Table] {
        let handle = try args.string("handle")
        if let cached = tableCache[handle] { return cached }
        let list = try word(args).tables
        tableCache[handle] = list
        return list
    }
    private func paragraph(_ args: Args) throws -> Paragraph {
        let ps = try cachedParagraphs(args)
        let i = try args.int("index")
        guard ps.indices.contains(i) else { throw BridgeError("index", "đoạn \(i) ngoài phạm vi") }
        return ps[i]
    }
    private func presentation(_ args: Args) throws -> Presentation {
        guard case .presentation(let p) = try doc(args) else { throw BridgeError("kind", "tài liệu không phải trình chiếu") }
        return p
    }
    /// Slide theo `index` từ danh sách đã nhớ (dựng danh sách Slide tốn O(số slide) mỗi lần: bộ 400 slide ~85 ms).
    /// Chỉ số ngoài phạm vi đi qua `slide(at:)` để giữ đúng lỗi cũ.
    private func slide(_ args: Args) throws -> Slide {
        let handle = try args.string("handle")
        let index = try args.int("index")
        let list: [Slide]
        if let cached = slideCache[handle] { list = cached } else {
            list = try presentation(args).slides
            slideCache[handle] = list
        }
        return list.indices.contains(index) ? list[index] : try presentation(args).slide(at: index)
    }
    /// Shape bảng của slide: theo tên nếu truyền "shape", nếu không lấy bảng đầu tiên.
    private func tableShape(_ args: Args) throws -> Shape {
        let s = try slide(args)
        if let name = args.optString("shape"), let sh = s.shape(named: name) { return sh }
        guard let sh = s.allShapes.first(where: { $0.table != nil }) else {
            throw BridgeError("shape", "slide không có bảng")
        }
        return sh
    }

    private func slideShape(_ args: Args) throws -> Shape {
        let s = try slide(args)
        if let name = args.optString("shape"), let sh = s.shape(named: name) { return sh }
        if let t = s.titleShape { return t }
        guard let first = s.allShapes.first(where: \.hasTextFrame) else { throw BridgeError("shape", "slide không có khung chữ") }
        return first
    }

    // MARK: Sheet

    /// `sheet.layout` — bố cục hiển thị (cột, ô gộp, freeze panes, vùng lọc, hàng trong cửa sổ). Không parse dữ liệu ô.
    private func sheetLayout(_ args: Args) throws -> [String: Any] {
        let (_, reader, _) = try rowReader(for: args)
        var window: ClosedRange<Int>?
        if args.optInt("from") != nil || args.optInt("count") != nil {
            let from = max(1, args.optInt("from") ?? 1)
            window = from...(from + max(1, args.optInt("count") ?? 200) - 1)
        }
        let l = try reader.layout(rows: window)
        var out: [String: Any] = [
            "showGridLines": l.showGridLines,
            "columns": l.columns.map { c -> [String: Any] in
                var o: [String: Any] = ["min": c.min, "max": c.max, "hidden": c.hidden, "customWidth": c.customWidth]
                if let w = c.width { o["width"] = w }
                if let s = c.style { o["style"] = s }
                return o
            },
            "merges": l.merges.map(\.description),
            "frozenRows": l.frozenRows, "frozenColumns": l.frozenColumns,
            "rows": l.rows.map { r -> [String: Any] in
                var o: [String: Any] = ["r": r.number, "hidden": r.hidden, "customHeight": r.customHeight, "outlineLevel": r.outlineLevel]
                if let h = r.height { o["height"] = h }
                if let s = r.style { o["style"] = s }
                return o
            },
            "rowCount": reader.rowCount, "lastRow": reader.lastRowNumber,
            "unsupportedViewFeatures": l.unsupportedViewFeatures,
        ]
        if let d = l.dimension { out["dimension"] = d.description }
        if let w = l.defaultColumnWidth { out["defaultColumnWidth"] = w }
        if let h = l.defaultRowHeight { out["defaultRowHeight"] = h }
        if let f = l.autoFilter { out["autoFilter"] = f.description }
        // Tùy chọn (quét byte cả sheet, nhớ theo bộ đọc): hàng/cột cuối thật sự có nội dung, bỏ qua ô chỉ có định dạng.
        if args.optBool("contentBounds") == true {
            let bounds = try reader.contentBounds()
            out["contentBounds"] = ["lastRow": bounds.lastRow, "lastColumn": bounds.lastColumn]
        }
        return out
    }

    /// `sheet.drawings` — ảnh/biểu đồ/hình neo trong sheet, kèm neo theo ô (cột/hàng từ 1, lệch tính bằng EMU).
    ///
    /// Vì sao có: `sheet.layout` báo `drawing` trong `unsupportedViewFeatures` nên giao diện phải rơi về đường đầy
    /// đủ. Đo trên 28 tệp khách thật: `drawing` chặn **78/185 sheet**, và tính riêng sheet ĐẦU (sheet hiện ra khi
    /// mở tệp) thì **11 trong 14 tệp bị chặn** là do nó — gỡ được nó thì tỉ lệ sheet đầu vẽ được đi từ 14/28 lên
    /// 24/28. Lấy byte ảnh bằng `sheet.drawingImage` với `index` của đối tượng.
    private func sheetDrawings(_ args: Args) throws -> [String: Any] {
        let wb = try workbook(args)
        let list: [SheetDrawing]
        if let name = args.optString("sheet") {
            list = try wb.sheetDrawings(forSheetNamed: name)
        } else {
            list = try wb.sheetDrawings(forSheetAt: args.optInt("sheetIndex") ?? 0)
        }
        func anchorJSON(_ a: SheetDrawing.Anchor?) -> Any {
            guard let a else { return NSNull() }
            return ["col": a.column, "colOffEMU": a.columnOffsetEMU,
                    "row": a.row, "rowOffEMU": a.rowOffsetEMU] as [String: Any]
        }
        return ["count": list.count, "drawings": list.map { d -> [String: Any] in
            var o: [String: Any] = ["index": d.index, "kind": d.kind.rawValue, "anchor": d.anchorKind.rawValue,
                                    "from": anchorJSON(d.from), "to": anchorJSON(d.to), "hidden": d.hidden]
            // Con của nhóm: toạ độ đã tính sẵn tương đối với KHUNG của nhóm `parentIndex`.
            if let v = d.parentIndex { o["parentIndex"] = v }
            if let v = d.editAs { o["editAs"] = v }
            if let v = d.widthEMU { o["widthEMU"] = v }
            if let v = d.heightEMU { o["heightEMU"] = v }
            if let v = d.offsetXEMU { o["xEMU"] = v }
            if let v = d.offsetYEMU { o["yEMU"] = v }
            if let v = d.name { o["name"] = v }
            if let v = d.descriptionText { o["description"] = v }
            if let v = d.imagePart { o["imagePart"] = v }
            if let v = d.imageContentType { o["imageContentType"] = v }
            if let v = d.chartPart { o["chartPart"] = v }
            return o
        }]
    }

    /// `sheet.drawingImage` — byte của ảnh thuộc đối tượng vẽ thứ `index` (base64), kèm kiểu nội dung.
    /// Chỉ trả phần ảnh mà CHÍNH phần vẽ của sheet đó tham chiếu — không phải lệnh đọc phần gói bất kỳ.
    private func sheetDrawingImage(_ args: Args) throws -> [String: Any] {
        let wb = try workbook(args)
        let name: String
        if let s = args.optString("sheet") {
            name = s
        } else {
            let index = args.optInt("sheetIndex") ?? 0
            guard wb.sheets.indices.contains(index) else { throw SpreadsheetError.sheetNotFound("#\(index)") }
            name = wb.sheets[index].name
        }
        guard let hit = try wb.sheetDrawingImage(forSheetNamed: name, index: try args.int("index")) else {
            return ["found": false]
        }
        return ["found": true, "base64": hit.data.base64EncodedString(),
                "contentType": hit.contentType ?? NSNull(), "bytes": hit.data.count]
    }

    /// `workbook.styles` — chi tiết mọi định dạng ô theo chỉ số `style` (phông, màu đã giải ra RGB, nền, viền, căn lề).
    private func workbookStyles(_ args: Args) throws -> [String: Any] {
        let wb = try workbook(args)
        func color(_ c: CellFormatDetail.Color?) -> Any {
            guard let c else { return NSNull() }
            var o: [String: Any] = ["auto": c.auto]
            if let v = c.rgb { o["rgb"] = v }
            if let v = c.theme { o["theme"] = v }
            if let v = c.tint { o["tint"] = v }
            if let v = c.indexed { o["indexed"] = v }
            return o
        }
        func edge(_ e: CellFormatDetail.Edge?) -> Any {
            guard let e else { return NSNull() }
            return ["style": e.style ?? NSNull(), "color": color(e.color)] as [String: Any]
        }
        let formats = wb.cellFormatDetails().map { f -> [String: Any] in
            [
                "numberFormatId": f.numberFormatId, "numberFormat": f.numberFormatCode,
                "font": ["name": f.font.name ?? NSNull(), "size": f.font.size ?? NSNull(), "bold": f.font.bold,
                         "italic": f.font.italic, "underline": f.font.underline ?? NSNull(), "strike": f.font.strike,
                         "color": color(f.font.color)] as [String: Any],
                "fill": ["pattern": f.fill.pattern ?? NSNull(), "foreground": color(f.fill.foreground),
                         "background": color(f.fill.background)] as [String: Any],
                "border": ["left": edge(f.border.left), "right": edge(f.border.right), "top": edge(f.border.top),
                           "bottom": edge(f.border.bottom), "diagonal": edge(f.border.diagonal)] as [String: Any],
                "alignment": ["horizontal": f.alignment.horizontal ?? NSNull(), "vertical": f.alignment.vertical ?? NSNull(),
                              "wrapText": f.alignment.wrapText, "indent": f.alignment.indent,
                              "rotation": f.alignment.rotation ?? NSNull(), "shrinkToFit": f.alignment.shrinkToFit] as [String: Any],
            ]
        }
        return ["count": formats.count, "formats": formats]
    }

    /// Định dạng số theo chỉ số style, nhớ trong MỘT lần gọi: `StyleSheet.info(styleIndex:)` tra cả bảng định dạng mỗi lần
    /// nên gọi cho từng ô tốn ~40 µs/ô (hàng rộng 16.384 ô trống có định dạng: 82.000 ô mất 3,6 s). Số style thường vài chục.
    private final class StyleInfoCache {
        let styles: StyleSheet?
        private var map: [Int: (code: String, isDate: Bool)] = [:]
        init(_ styles: StyleSheet?) { self.styles = styles }
        func info(_ index: Int) -> (code: String, isDate: Bool)? {
            if let hit = map[index] { return hit }
            guard let styles else { return nil }
            let i = styles.info(styleIndex: index)
            let entry = (code: i.numberFormatCode, isDate: i.isDate)
            map[index] = entry
            return entry
        }
    }

    /// `recalc`: kết quả tính lại của sheet (nil = trả giá trị lưu trong tệp). Ô công thức lấy giá trị tính lại, trừ khi
    /// engine trả `#NAME?` (hàm chưa hỗ trợ/cú pháp lạ) mà tệp CÓ giá trị lưu sẵn: giữ giá trị lưu sẵn để một hàm thiếu
    /// không làm mất số đúng Excel đã tính, và báo thêm `recalcError`.
    /// Công thức có tham chiếu sổ ngoài dạng `[n]` (ngoài chuỗi "...") hay không.
    static func referencesExternalWorkbook(_ formula: String) -> Bool {
        var inString = false
        var chars = Array(formula.unicodeScalars)[...]
        while let ch = chars.popFirst() {
            if ch == "\"" { inString.toggle(); continue }
            guard !inString, ch == "[" else { continue }
            var digits = 0
            while let d = chars.first, ("0"..."9").contains(d) { digits += 1; chars = chars.dropFirst() }
            if digits > 0, chars.first == "]" { return true }
        }
        return false
    }

    private func cellJSON(_ c: Cell, styles: StyleInfoCache, recalc: [CellReference: CellValue]? = nil) -> [String: Any] {
        var value = c.value
        var recalcError: String?
        if let f = c.formula, let recalc, let computed = recalc[c.reference] {
            // Sổ ngoài ([1]Sheet!A1 hoặc '[1]Tên sheet'!A1): engine không mở được sổ khác nên lỗi nào trả về
            // cũng không đáng tin — giữ số Excel đã lưu như #NAME? (issue #11, lỗi 4: dạng có nháy ra #REF!).
            if case .error(let e) = computed, e == "#NAME?" || OOXMLBridge.referencesExternalWorkbook(f), c.value != .empty {
                recalcError = e
            } else {
                value = computed
            }
        }
        var o: [String: Any] = ["ref": c.reference.a1, "value": BridgeValue.json(value), "style": c.styleIndex]
        if let f = c.formula { o["formula"] = f }
        if let recalcError { o["recalcError"] = recalcError }
        if let info = styles.info(c.styleIndex) {
            o["numberFormat"] = info.code
            if info.isDate { o["isDate"] = true }
        }
        return o
    }

    /// Đọc ô theo cửa sổ hàng, KHÔNG dựng DOM cả sheet (xem `SheetRowReader`).
    /// args: handle, sheet | sheetIndex, và `range` ("A1:H50") hoặc `from` (hàng đầu, mặc định 1) + `count` (mặc định 200).
    /// result: cells (cùng định dạng với `sheet.read`), rowCount (số hàng có trong tệp), lastRow (số hàng lớn nhất).
    /// Bộ đọc hàng của sheet theo `sheet`/`sheetIndex`; dùng lại chỉ mục khi sheet chưa bị sửa trong phiên.
    private func rowReader(for args: Args) throws -> (workbook: Workbook, reader: SheetRowReader, sheetName: String) {
        let handle = try args.string("handle")
        let wb = try workbook(args)
        let info: SheetInfo
        if let name = args.optString("sheet") {
            guard let found = wb.sheets.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
                throw SpreadsheetError.sheetNotFound(name)
            }
            info = found
        } else {
            let index = args.optInt("sheetIndex") ?? 0
            guard wb.sheets.indices.contains(index) else { throw SpreadsheetError.sheetNotFound("#\(index)") }
            info = wb.sheets[index]
        }
        guard info.kind == .worksheet, let part = info.part else { throw SpreadsheetError.notAWorksheet(info.name) }
        // Chỉ mục hàng chỉ dùng lại khi sheet chưa bị sửa trong phiên; đã sửa thì lập ảnh chụp mới mỗi lần đọc.
        let key = handle + "\u{0}" + part.description
        let reader: SheetRowReader
        if wb.package.isModified(part) {
            rowReaders[key] = nil
            reader = try wb.rowReader(forSheetNamed: info.name)
        } else if let cached = rowReaders[key] {
            reader = cached
        } else {
            reader = try wb.rowReader(forSheetNamed: info.name)
            rowReaders[key] = reader
        }
        return (wb, reader, info.name)
    }

    /// Khi KHÔNG hỏi `range` cụ thể: cắt theo CỘT NỘI DUNG CUỐI và trả định dạng vùng ngoài theo DẢI.
    ///
    /// Nhiều tệp tô định dạng cả hàng tới cột XFD. Đo trên tệp khách thật (`lan01` 6,9 MB chỉ 3.341 hàng): đọc đủ bề
    /// rộng mất **202 giây** vì phải sinh 2.738.367 ô JSON cho 4.649 ô có nội dung — còn `lan14` 56.401 hàng chỉ mất
    /// 1,37 giây. Cắt cột đưa 20 hàng của sheet đó từ 19,91 s xuống 0,05 s mà không mất định dạng, vì toàn bộ vùng
    /// rỗng gộp lại chỉ còn vài trăm dải.
    ///
    /// `fullWidth: true` quay về đường đọc đủ bề rộng (dùng để chứng minh hai đường cho cùng dữ liệu ô).
    /// `styleToColumn` là biên CỘT của phần định dạng vùng rỗng (mặc định `clippedAtColumn` + 64, đủ hơn một bề
    /// rộng màn hình; `0` = không cần). Vùng rỗng của `lan06` là khối 10 cột lặp tới XFD nên không gộp được, phải
    /// có biên này; ai cần xa hơn thì hỏi lại với `styleToColumn` lớn hơn và đọc `styleRunsThroughColumn`.
    private func sheetReadRows(_ args: Args) throws -> [String: Any] {
        let (wb, reader, sheetName) = try rowReader(for: args)
        let cells: [Cell]
        var clippedAtColumn: Int?
        var styleRuns: [SheetRowReader.StyleRun] = []
        var styleThroughColumn: Int?
        if let r = args.optString("range") {
            guard let range = CellRange(r) else { throw SpreadsheetError.invalidReference(r) }
            cells = try reader.cells(in: range)
        } else {
            let from = max(1, args.optInt("from") ?? 1)
            let count = max(1, args.optInt("count") ?? 200)
            let window = from...(from + count - 1)
            // Cột nội dung cuối TRONG CỬA SỔ (không phải cả sheet): `contentBounds()` quét cả sheet, trên `lan14`
            // 56.401 hàng tốn 0,069 s cho một thứ không dùng tới ở đây. Cắt theo con số của cửa sổ vẫn không mất
            // dữ liệu — ô bị cắt luôn rỗng, định dạng của chúng đi theo `styleRuns`.
            let lastColumn = args.optBool("fullWidth") == true ? nil : reader.contentLastColumn(inRows: window)
            let through = min(16384, max(0, args.optInt("styleToColumn") ?? ((lastColumn ?? 0) + 64)))
            // `styleOnlyRuns` trả nil khi không gộp được an toàn (ô thiếu `r`, hàng cấu trúc lạ) -> đọc đủ bề rộng.
            if let lastColumn,
               let runs = reader.styleOnlyRuns(inRows: window, beyondColumn: lastColumn, throughColumn: through) {
                cells = lastColumn >= 1 ? try reader.cells(inRows: window, inColumns: 1...lastColumn) : []
                clippedAtColumn = lastColumn
                styleRuns = runs
                styleThroughColumn = through
            } else {
                cells = try reader.cells(inRows: window)
            }
        }
        let styles = wb.styles
        let infoCache = StyleInfoCache(styles)
        let recalc = try recalcValues(args, sheetName: sheetName)
        var out: [String: Any] = ["cells": cells.map { cellJSON($0, styles: infoCache, recalc: recalc) },
                                  "rowCount": reader.rowCount, "lastRow": reader.lastRowNumber]
        // Tới `clippedAtColumn` thì trả theo từng ô; từ đó tới `styleRunsThroughColumn` trả theo dải định dạng;
        // xa hơn nữa KHÔNG có thông tin trong lần gọi này — hỏi lại với `styleToColumn` lớn hơn.
        // `clippedAtColumn` tính theo ĐÚNG CỬA SỔ HÀNG của lần gọi này (cửa sổ khác có thể cho số khác); cần con số
        // bền cho cả sheet thì dùng `sheet.layout` với `contentBounds: true`.
        if let clippedAtColumn { out["clippedAtColumn"] = clippedAtColumn }
        if let styleThroughColumn { out["styleRunsThroughColumn"] = styleThroughColumn }
        if !styleRuns.isEmpty {
            out["styleRuns"] = styleRuns.map { r -> [String: Any] in
                var o: [String: Any] = ["r": r.row, "c1": r.firstColumn, "c2": r.lastColumn, "style": r.style]
                if let info = infoCache.info(r.style) {
                    o["numberFormat"] = info.code
                    if info.isDate { o["isDate"] = true }
                }
                return o
            }
        }
        return out
    }

    private func sheetRead(_ args: Args) throws -> [String: Any] {
        let ws = try worksheet(args)
        let styles = ws.workbook.styles
        let cells: [Cell]
        if let r = args.optString("range"), let range = CellRange(r) {
            cells = ws.cells.filter { range.contains($0.reference) }
        } else {
            cells = ws.cells
        }
        let infoCache = StyleInfoCache(styles)
        let recalc = try recalcValues(args, sheetName: ws.name)
        return ["cells": cells.map { cellJSON($0, styles: infoCache, recalc: recalc) }, "used": ws.usedRange?.description ?? ""]
    }

    /// Ghi nhiều giá trị một lượt. Thử đường vá (`SheetPatcher`, không dựng DOM cả sheet) trước; nếu sheet
    /// thuộc trường hợp đường vá từ chối thì ghi bằng đường DOM như `sheet.setValue`.
    /// args: handle, sheet | sheetIndex, cells: [{ref, value}]. result: {path: "patch" | "dom", count}.
    private func sheetSetValues(_ args: Args) throws -> [String: Any] {
        let handle = try args.string("handle")
        let wb = try workbook(args)
        guard let list = args.raw["cells"] as? [[String: Any]], !list.isEmpty else {
            throw BridgeError("args", "thiếu tham số cells")
        }
        var edits: [(ref: String, value: CellValue)] = []
        for item in list {
            guard let ref = item["ref"] as? String, CellReference(ref) != nil else {
                throw SpreadsheetError.invalidReference("\(item["ref"] ?? "")")
            }
            edits.append((ref, try BridgeValue.cellValue(from: item["value"])))
        }
        do {
            let patcher: SheetPatcher
            if let name = args.optString("sheet") {
                patcher = try wb.patcher(forSheetNamed: name)
            } else {
                patcher = try wb.patcher(forSheetAt: args.optInt("sheetIndex") ?? 0)
            }
            for e in edits { try patcher.setValue(e.value, at: e.ref) }
            try patcher.commit()
            // Byte sheet đã đổi: bỏ chỉ mục hàng cũ của sheet này.
            rowReaders[handle + "\u{0}" + patcher.part.description] = nil
            return ["path": "patch", "count": edits.count]
        } catch SheetPatchError.unsupported {
            let ws = try worksheet(args)
            for e in edits { try ws.setValue(e.value, at: e.ref) }
            return ["path": "dom", "count": edits.count]
        }
    }

    private func sheetSetValue(_ args: Args) throws -> [String: Any] {
        try worksheet(args).setValue(try BridgeValue.cellValue(from: args.raw["value"]), at: try args.string("ref"))
        return [:]
    }
    private func sheetAddConditionalFormatting(_ args: Args) throws {
        let rangeText = try args.string("range")
        guard let range = CellRange(rangeText) else { throw SpreadsheetError.invalidReference(rangeText) }
        try worksheet(args).addConditionalFormatting(range: range, rule: try cfRule(from: args.dict("rule")))
    }

    /// JSON rule → CFRule (dùng chung cho thêm + sửa). `extra` giữ thuộc tính ngoài model.
    private func cfRule(from d: [String: Any]) throws -> CFRule {
        guard let type = d["type"] as? String else { throw BridgeError("args", "thiếu tham số rule.type") }
        var formula: [String] = []
        if let list = d["formula"] as? [String] { formula = list }
        else if let single = d["formula"] as? String { formula = [single] }
        let visual = try cfVisualFormat(d["visual"] as? [String: Any])
        return CFRule(
            type: type, operator: d["operator"] as? String, formula: formula,
            priority: (d["priority"] as? Int) ?? (d["priority"] as? Double).map(Int.init) ?? 1,
            differentialStyleID: (d["differentialStyleID"] as? Int) ?? (d["dxfId"] as? Int),
            stopIfTrue: d["stopIfTrue"] as? Bool ?? false, visualFormat: visual,
            extraAttributes: (d["extra"] as? [String: String]) ?? [:])
    }

    /// JSON visual → CFVisualFormat. Threshold dùng đúng rawValue của model
    /// (min/max/num/percent/percentile/formula/autoMin/autoMax); màu 6 hoặc 8 ký tự hex.
    private func cfVisualFormat(_ d: [String: Any]?) throws -> CFVisualFormat? {
        guard let d else { return nil }
        func threshold(_ v: Any?) throws -> CFThreshold {
            guard let t = v as? [String: Any], let raw = t["type"] as? String,
                  let kind = CFThresholdType(rawValue: raw) else {
                throw BridgeError("args", "threshold của visual format không hợp lệ")
            }
            return CFThreshold(type: kind, value: t["value"] as? String)
        }
        func thresholds(_ v: Any?) throws -> [CFThreshold] {
            guard let list = v as? [[String: Any]] else { throw BridgeError("args", "thiếu thresholds của visual format") }
            return try list.map(threshold)
        }
        guard let kind = d["kind"] as? String else { throw BridgeError("args", "thiếu visual.kind") }
        switch kind {
        case "colorScale":
            guard let colors = d["colors"] as? [String] else { throw BridgeError("args", "thiếu visual.colors") }
            return .colorScale(thresholds: try thresholds(d["thresholds"]), colors: colors)
        case "dataBar":
            guard let color = d["color"] as? String else { throw BridgeError("args", "thiếu visual.color") }
            return .dataBar(minimum: try threshold(d["minimum"]), maximum: try threshold(d["maximum"]),
                            color: color, showValue: d["showValue"] as? Bool ?? true)
        case "iconSet":
            guard let name = d["name"] as? String else { throw BridgeError("args", "thiếu visual.name") }
            return .iconSet(name: name, thresholds: try thresholds(d["thresholds"]),
                            reverse: d["reverse"] as? Bool ?? false, showValue: d["showValue"] as? Bool ?? true)
        default: throw BridgeError("args", "visual.kind '\\(kind)' không hỗ trợ")
        }
    }

    private func sheetAddDataValidation(_ args: Args) throws {
        let rangeText = try args.string("range")
        guard let range = CellRange(rangeText) else { throw SpreadsheetError.invalidReference(rangeText) }
        try worksheet(args).addDataValidation(range: range, validation: try dataValidationRule(from: args.dict("rule")))
    }

    /// JSON rule → DataValidationRule (dùng chung cho thêm + sửa).
    private func dataValidationRule(from d: [String: Any]) throws -> DataValidationRule {
        guard let type = d["type"] as? String else { throw BridgeError("args", "thiếu tham số rule.type") }
        return DataValidationRule(
            type: type, formula1: d["formula1"] as? String, formula2: d["formula2"] as? String,
            operator: d["operator"] as? String, allowBlank: d["allowBlank"] as? Bool ?? false,
            extraAttributes: (d["extra"] as? [String: String]) ?? [:])
    }

    // MARK: - Đọc/sửa CF/DV/bình luận/bảng/pivot/biểu đồ (GĐ E, API GĐ C)

    /// Vùng từ `range` (một chuỗi) hoặc `ranges` ([chuỗi]); lỗi khi thiếu cả hai.
    private func authoringRanges(_ args: Args) throws -> [CellRange] {
        if let rt = args.optString("range") {
            guard let r = CellRange(rt) else { throw SpreadsheetError.invalidReference(rt) }
            return [r]
        }
        guard let list = args.raw["ranges"] as? [String], !list.isEmpty else {
            throw BridgeError("args", "cần 'range' hoặc 'ranges'")
        }
        return try list.map { s in
            guard let r = CellRange(s) else { throw SpreadsheetError.invalidReference(s) }
            return r
        }
    }

    private func cfRuleJSON(_ rule: CFRule) -> [String: Any] {
        var o: [String: Any] = ["type": rule.type, "formula": rule.formula,
                                "priority": rule.priority, "stopIfTrue": rule.stopIfTrue]
        if let op = rule.operator { o["operator"] = op }
        if let dxf = rule.differentialStyleID { o["dxfId"] = dxf }
        if let v = rule.visualFormat { o["visual"] = cfVisualJSON(v) }
        if !rule.extraAttributes.isEmpty { o["extra"] = rule.extraAttributes }
        return o
    }

    private func cfVisualJSON(_ v: CFVisualFormat) -> [String: Any] {
        func thresholdJSON(_ t: CFThreshold) -> [String: Any] {
            var o: [String: Any] = ["type": t.type.rawValue]
            if let val = t.value { o["value"] = val }
            return o
        }
        switch v {
        case .colorScale(let thresholds, let colors):
            return ["kind": "colorScale", "thresholds": thresholds.map(thresholdJSON), "colors": colors]
        case .dataBar(let minimum, let maximum, let color, let showValue):
            return ["kind": "dataBar", "minimum": thresholdJSON(minimum), "maximum": thresholdJSON(maximum),
                    "color": color, "showValue": showValue]
        case .iconSet(let name, let thresholds, let reverse, let showValue):
            return ["kind": "iconSet", "name": name, "thresholds": thresholds.map(thresholdJSON),
                    "reverse": reverse, "showValue": showValue]
        }
    }

    private func dataValidationRuleJSON(_ rule: DataValidationRule) -> [String: Any] {
        var o: [String: Any] = ["type": rule.type, "allowBlank": rule.allowBlank]
        if let f1 = rule.formula1 { o["formula1"] = f1 }
        if let f2 = rule.formula2 { o["formula2"] = f2 }
        if let op = rule.operator { o["operator"] = op }
        if !rule.extraAttributes.isEmpty { o["extra"] = rule.extraAttributes }
        return o
    }

    private func sheetConditionalFormattings(_ args: Args) throws -> [String: Any] {
        return ["rules": try worksheet(args).conditionalFormattings.enumerated().map { i, e in
            ["index": i, "ranges": e.ranges.map(\.description), "rule": cfRuleJSON(e.rule)]
        }]
    }

    private func sheetUpdateConditionalFormatting(_ args: Args) throws -> [String: Any] {
        let i = try args.int("index")
        let ranges = try authoringRanges(args)
        try worksheet(args).updateConditionalFormatting(at: i, ranges: ranges, rule: try cfRule(from: args.dict("rule")))
        return ["index": i, "ranges": ranges.map(\.description)]
    }

    private func sheetRemoveConditionalFormatting(_ args: Args) throws -> [String: Any] {
        let ws = try worksheet(args)
        try ws.removeConditionalFormatting(at: try args.int("index"))
        return ["count": ws.conditionalFormattings.count]
    }

    private func sheetDataValidations(_ args: Args) throws -> [String: Any] {
        return ["rules": try worksheet(args).dataValidations.enumerated().map { i, e in
            ["index": i, "ranges": e.ranges.map(\.description), "rule": dataValidationRuleJSON(e.rule)]
        }]
    }

    private func sheetUpdateDataValidation(_ args: Args) throws -> [String: Any] {
        let i = try args.int("index")
        let ranges = try authoringRanges(args)
        try worksheet(args).updateDataValidation(at: i, ranges: ranges, rule: try dataValidationRule(from: args.dict("rule")))
        return ["index": i, "ranges": ranges.map(\.description)]
    }

    private func sheetRemoveDataValidation(_ args: Args) throws -> [String: Any] {
        let ws = try worksheet(args)
        try ws.removeDataValidation(at: try args.int("index"))
        return ["count": ws.dataValidations.count]
    }

    private func sheetComments(_ args: Args) throws -> [String: Any] {
        return ["comments": try worksheet(args).comments.map {
            ["cell": $0.cell.a1, "author": $0.author, "text": $0.text]
        }]
    }

    private func tableJSON(_ t: SpreadsheetTableInfo) -> [String: Any] {
        var o: [String: Any] = [
            "name": t.name, "displayName": t.displayName, "ref": t.ref.description,
            "headerRowCount": t.headerRowCount, "totalsRowCount": t.totalsRowCount,
            "columns": t.columns.map { c -> [String: Any] in
                var co: [String: Any] = ["name": c.name]
                if let fn = c.totalsRowFunction { co["totalsRowFunction"] = fn }
                return co
            },
            "showFirstColumn": t.showFirstColumn, "showLastColumn": t.showLastColumn,
            "showRowStripes": t.showRowStripes, "showColumnStripes": t.showColumnStripes]
        if let s = t.styleName { o["styleName"] = s }
        return o
    }

    private func sheetTables(_ args: Args) throws -> [String: Any] {
        return ["tables": try worksheet(args).tables.map(tableJSON)]
    }

    private func sheetResizeTable(_ args: Args) throws -> [String: Any] {
        let name = try args.string("table")
        let refText = try args.string("ref")
        guard let ref = CellRange(refText) else { throw SpreadsheetError.invalidReference(refText) }
        let ws = try worksheet(args)
        try ws.resizeTable(name, to: ref)
        let after = ws.tables.first(where: { $0.name == name })?.ref.description ?? ref.description
        return ["name": name, "ref": after]
    }

    private func sheetSetTableStyle(_ args: Args) throws -> [String: Any] {
        try worksheet(args).setTableStyle(try args.string("table"), styleName: try args.string("style"),
                                          showFirstColumn: args.optBool("showFirstColumn") ?? false,
                                          showLastColumn: args.optBool("showLastColumn") ?? false,
                                          showRowStripes: args.optBool("showRowStripes") ?? true,
                                          showColumnStripes: args.optBool("showColumnStripes") ?? false)
        return [:]
    }

    private func sheetSetTableTotalsRowVisible(_ args: Args) throws -> [String: Any] {
        guard let v = args.optBool("visible") else {
            throw BridgeError("args", "thiếu/sai tham số boolean 'visible'")
        }
        try worksheet(args).setTableTotalsRowVisible(try args.string("table"), visible: v)
        return [:]
    }

    private func sheetPivotTables(_ args: Args) throws -> [String: Any] {
        return ["pivotTables": try worksheet(args).pivotTables.map { p -> [String: Any] in
            var o: [String: Any] = ["name": p.name, "cacheId": p.cacheId, "location": p.location.description]
            if let s = p.sourceSheet { o["sourceSheet"] = s }
            if let r = p.sourceRef { o["sourceRef"] = r.description }
            if let s = p.styleName { o["styleName"] = s }
            return o
        }]
    }

    private func sheetUpdatePivotDataSource(_ args: Args) throws -> [String: Any] {
        let refText = try args.string("ref")
        guard let ref = CellRange(refText) else { throw SpreadsheetError.invalidReference(refText) }
        try worksheet(args).updatePivotDataSource(try args.string("pivot"), sheet: try args.string("sourceSheet"), ref: ref)
        return [:]
    }

    private func sheetCharts(_ args: Args) throws -> [String: Any] {
        return ["charts": try worksheet(args).charts.map { c -> [String: Any] in
            var o: [String: Any] = ["part": c.part, "seriesCount": c.seriesCount]
            if let t = c.title { o["title"] = t }
            return o
        }]
    }

    private func sheetUpdateChartSeries(_ args: Args) throws -> [String: Any] {
        try worksheet(args).updateChartSeries(chart: try args.int("chart"), series: try args.int("series"),
                                             titleFormula: args.optString("titleFormula"),
                                             categoriesFormula: args.optString("categoriesFormula"),
                                             valuesFormula: args.optString("valuesFormula"))
        return [:]
    }

    private func sheetSetPageSetup(_ args: Args) throws {
        let m = args.dict("margins")
        func margin(_ key: String) -> Double {
            if let d = m[key] as? Double { return d }
            if let i = m[key] as? Int { return Double(i) }
            return 0
        }
        let orientationText = args.optString("orientation") ?? "portrait"
        guard let orientation = PageOrientation(rawValue: orientationText) else {
            throw BridgeError("args", "hướng giấy '\\(orientationText)' không hợp lệ")
        }
        try worksheet(args).setPageSetup(
            margins: PageMargins(left: margin("left"), right: margin("right"), top: margin("top"),
                                 bottom: margin("bottom"), header: margin("header"), footer: margin("footer")),
            orientation: orientation, paperSize: args.optInt("paperSize") ?? 1)
    }

    private func sheetSetFormula(_ args: Args) throws -> [String: Any] {
        let cached = args.raw["cached"] != nil ? try BridgeValue.cellValue(from: args.raw["cached"]) : CellValue.empty
        try worksheet(args).setFormula(try args.string("formula"), at: try args.string("ref"), cachedValue: cached)
        return [:]
    }

    /// Đặt core properties (title/creator/description/contentStatus) cho cả 3
    /// loại tài liệu. Các trường không truyền vào được giữ nguyên (nil).
    private func setProperties(_ args: Args) throws {
        let title = args.optString("title")
        let creator = args.optString("creator")
        let description = args.optString("description")
        let contentStatus = args.optString("contentStatus")
        switch try doc(args) {
        case .workbook(let wb):
            try PackageTools.setProperties(package: wb.package, title: title, creator: creator, description: description, contentStatus: contentStatus)
        case .word(let d):
            try PackageTools.setProperties(package: d.package, title: title, creator: creator, description: description, contentStatus: contentStatus)
        case .presentation(let p):
            try PackageTools.setProperties(package: p.package, title: title, creator: creator, description: description, contentStatus: contentStatus)
        }
    }

    // MARK: Doc

    private func docSetSectionLinked(_ args: Args) throws {
        let doc = try word(args)
        let i = try args.int("index")
        guard doc.sections.indices.contains(i) else { throw BridgeError("index", "section \(i) ngoài phạm vi") }
        guard let kind = SectionHeaderFooterKind(rawValue: try args.string("kind")) else { throw BridgeError("args", "kind section không hỗ trợ") }
        let type = SectionHeaderFooterType(rawValue: args.optString("type") ?? "default") ?? .default
        try doc.sections[i].setLinkedToPrevious(args.optBool("linked") ?? true, kind: kind, type: type)
    }

    private func docSetRunTextEffects(_ args: Args) throws {
        let p = try paragraph(args)
        let ri = try args.int("run")
        guard p.runs.indices.contains(ri) else { throw BridgeError("index", "run \(ri) ngoài phạm vi") }
        let run = p.runs[ri]
        if args.raw.keys.contains("glow") {
            let g = Args(args.dict("glow"))
            if g.raw.isEmpty { try run.setGlow(nil) } else {
                try run.setGlow(GlowEffect(colorHex: try g.string("color"),
                                           alphaPercent: g.optDouble("alpha") ?? 100,
                                           radiusPt: g.optDouble("radiusPt") ?? 0))
            }
        }
        if args.raw.keys.contains("reflection") {
            let r = Args(args.dict("reflection"))
            if r.raw.isEmpty { try run.setReflection(nil) } else if r.optString("preset") == "standard" {
                try run.setReflection(.standard)
            } else {
                try run.setReflection(ReflectionEffect(
                    blurPt: r.optDouble("blurPt") ?? 0.5, startAlphaPercent: r.optDouble("startAlpha") ?? 59,
                    startPositionPercent: r.optDouble("startPos") ?? 0, endAlphaPercent: r.optDouble("endAlpha") ?? 0.3,
                    endPositionPercent: r.optDouble("endPos") ?? 41, distancePt: r.optDouble("distancePt") ?? 1.5,
                    directionDegrees: r.optDouble("direction") ?? 90))
            }
        }
        if args.raw.keys.contains("softEdgePt") { try run.setSoftEdge(radiusPt: args.optDouble("softEdgePt")) }
        if args.raw.keys.contains("textFill") {
            let tf = Args(args.dict("textFill"))
            if tf.raw.isEmpty { try run.setTextFill(nil) } else if let stopsRaw = tf.raw["stops"] as? [[String: Any]] {
                let stops = try stopsRaw.map { s -> GradientStop in
                    let sa = Args(s)
                    return GradientStop(positionPercent: sa.optDouble("pos") ?? 0,
                                        colorHex: try sa.string("color"),
                                        alphaPercent: sa.optDouble("alpha") ?? 100)
                }
                try run.setTextFill(.gradient(stops: stops, angleDegrees: tf.optDouble("angle") ?? 0))
            } else {
                try run.setTextFill(.solid(colorHex: try tf.string("color"), alphaPercent: tf.optDouble("alpha") ?? 100))
            }
        }
    }

    private func docSetSectionProperties(_ args: Args) throws {
        let doc = try word(args)
        let i = try args.int("index")
        guard doc.sections.indices.contains(i) else { throw BridgeError("index", "section \(i) ngoài phạm vi") }
        let sec = doc.sections[i]
        if let w = args.optInt("pageWidth"), let h = args.optInt("pageHeight") {
            let o = SectionOrientation(rawValue: args.optString("orientation") ?? "portrait") ?? .portrait
            try sec.setPageSize(SectionPageSize(width: w, height: h, orientation: o))
        }
        if let top = args.optInt("marginTop"), let right = args.optInt("marginRight"),
           let bottom = args.optInt("marginBottom"), let left = args.optInt("marginLeft") {
            let cur = sec.margins
            try sec.setMargins(SectionMargins(top: top, right: right, bottom: bottom, left: left,
                                              header: args.optInt("marginHeader") ?? cur?.header ?? 0,
                                              footer: args.optInt("marginFooter") ?? cur?.footer ?? 0,
                                              gutter: args.optInt("marginGutter") ?? cur?.gutter ?? 0))
        }
        if let bt = args.optString("breakType") {
            guard let b = SectionBreakType(rawValue: bt) else { throw BridgeError("args", "breakType không hỗ trợ") }
            sec.setBreakType(b)
        }
        if let tp = args.optBool("titlePage") { sec.setTitlePage(tp) }
        if let cols = args.optInt("columns") { try sec.setColumnCount(cols) }
    }

    private func docSetRunEffect(_ args: Args) throws {
        let p = try paragraph(args)
        let ri = try args.int("run")
        guard p.runs.indices.contains(ri) else { throw BridgeError("index", "run \\(ri) ngoài phạm vi") }
        let run = p.runs[ri]
        let on = args.optBool("on") ?? true
        switch try args.string("effect") {
        case "caps": run.setCaps(on)
        case "smallCaps": run.setSmallCaps(on)
        case "strike": run.setStrike(on)
        case "doubleStrike": run.setDoubleStrike(on)
        case "outline": run.setOutline(on)
        case "shadow": run.setShadow(on)
        case "emboss": run.setEmboss(on)
        case "imprint": run.setImprint(on)
        case "vanish": run.setVanish(on)
        case "bold": run.setBold(on)
        case "italic": run.setItalic(on)
        default: throw BridgeError("args", "hiệu ứng run không hỗ trợ")
        }
    }

    private func docInsertImage(_ args: Args) throws -> [String: Any] {
        let b64 = try args.string("base64")
        guard let data = Data(base64Encoded: b64) else { throw BridgeError("args", "base64 ảnh không hợp lệ") }
        let doc = try word(args)
        var after: Paragraph?
        if let i = args.optInt("afterIndex") {
            guard doc.paragraphs.indices.contains(i) else { throw BridgeError("index", "đoạn \\(i) ngoài phạm vi") }
            after = doc.paragraphs[i]
        }
        _ = try doc.insertImage(data, after: after, description: args.optString("description") ?? "",
                                widthEMU: args.optInt("widthEMU"), heightEMU: args.optInt("heightEMU"),
                                revision: try revisionArg(args))
        return ["paragraphs": doc.paragraphs.count]
    }

    // MARK: - Bảng/danh sách/section/bình luận + tracked changes (GĐ E, API GĐ B)

    /// Thêm bảng cuối thân văn bản: `rows`+`columns`, hoặc `data` ([[chuỗi]]).
    private func docAddTable(_ args: Args) throws -> [String: Any] {
        let doc = try word(args)
        let table: Table
        if let data = args.raw["data"] as? [[String]] {
            table = try doc.addTable(data: data)
        } else {
            table = try doc.addTable(rows: try args.int("rows"), columns: try args.int("columns"))
        }
        return ["table": doc.tables.count - 1, "rows": table.rows.count,
                "columns": table.rows.first?.count ?? 0]
    }

    /// Chèn bảng sau đoạn `afterIndex`.
    private func docInsertTable(_ args: Args) throws -> [String: Any] {
        let doc = try word(args)
        let ps = try cachedParagraphs(args)
        let ai = try args.int("afterIndex")
        guard ps.indices.contains(ai) else { throw BridgeError("index", "đoạn \(ai) ngoài phạm vi") }
        let table = try doc.insertTable(rows: try args.int("rows"), columns: try args.int("columns"), after: ps[ai])
        return ["table": doc.tables.count - 1, "rows": table.rows.count,
                "columns": table.rows.first?.count ?? 0]
    }

    /// Thêm danh sách: mọi mục chung một numId (một danh sách duy nhất).
    private func docAppendList(_ args: Args) throws -> [String: Any] {
        let doc = try word(args)
        guard let format = NumberingFormat(rawValue: try args.string("format")) else {
            throw BridgeError("args", "định dạng numbering không hỗ trợ")
        }
        guard let items = args.raw["items"] as? [String], !items.isEmpty else {
            throw BridgeError("args", "cần 'items' (mảng chuỗi không rỗng)")
        }
        let firstIndex = doc.paragraphs.count
        let added = try doc.appendList(items, format: format,
                                       level: args.optInt("level") ?? 0,
                                       style: args.optString("style"))
        return ["firstIndex": firstIndex, "count": added.count]
    }

    /// Thêm section: `pageSize` {width, height, orientation?}, `margins` (lề nào vắng
    /// thì lấy từ section hiện tại), `breakType` (mặc định nextPage).
    private func docAddSection(_ args: Args) throws -> [String: Any] {
        let doc = try word(args)
        let ps = args.dict("pageSize")
        var pageSize: SectionPageSize?
        if !ps.isEmpty {
            guard let w = (ps["width"] as? Int) ?? (ps["width"] as? Double).map(Int.init),
                  let h = (ps["height"] as? Int) ?? (ps["height"] as? Double).map(Int.init) else {
                throw BridgeError("args", "pageSize cần 'width' và 'height'")
            }
            let orient = SectionOrientation(rawValue: (ps["orientation"] as? String) ?? "portrait") ?? .portrait
            pageSize = SectionPageSize(width: w, height: h, orientation: orient)
        }
        var margins: SectionMargins?
        let m = args.dict("margins")
        if !m.isEmpty {
            let base = doc.sections.last?.margins
            func v(_ key: String, _ def: Int) -> Int {
                (m[key] as? Int) ?? (m[key] as? Double).map(Int.init) ?? def
            }
            margins = SectionMargins(
                top: v("top", base?.top ?? 0), right: v("right", base?.right ?? 0),
                bottom: v("bottom", base?.bottom ?? 0), left: v("left", base?.left ?? 0),
                header: v("header", base?.header ?? 0), footer: v("footer", base?.footer ?? 0),
                gutter: v("gutter", base?.gutter ?? 0))
        }
        let breakType = SectionBreakType(rawValue: args.optString("breakType") ?? "nextPage") ?? .nextPage
        let section = try doc.addSection(pageSize: pageSize, margins: margins, breakType: breakType)
        return ["index": section.index, "sections": doc.sections.count]
    }

    private func docComments(_ args: Args) throws -> [String: Any] {
        return ["comments": try word(args).commentEntries.map { c in
            ["id": c.id, "author": c.author, "date": Self.iso8601.string(from: c.date), "text": c.text]
        }]
    }

    private func docReplaceTextWithRevision(_ args: Args) throws -> [String: Any] {
        guard let rev = try revisionArg(args) else {
            throw BridgeError("args", "cần 'revision' {author, date?}")
        }
        let n = try paragraph(args).replaceText(try args.string("find"),
                                                with: try args.string("replace"), revision: rev)
        return ["count": n]
    }

    /// Đặt định dạng run: `bold`/`italic`/`underline`/`color`/`fontSize` (chỉ áp
    /// dụng khóa nào có mặt). Có `revision` {author, date?} thì ghi thành tracked
    /// changes; không có thì đổi thẳng như `doc.setRunEffect`.
    private func docSetRunFormat(_ args: Args) throws {
        let p = try paragraph(args)
        let ri = try args.int("run")
        guard p.runs.indices.contains(ri) else { throw BridgeError("index", "run \(ri) ngoài phạm vi") }
        let run = p.runs[ri]
        if let rev = try revisionArg(args) {
            if let b = args.optBool("bold") { run.setBold(b, revision: rev) }
            if let i = args.optBool("italic") { run.setItalic(i, revision: rev) }
            if let u = args.optBool("underline") { run.setUnderline(u, revision: rev) }
            if args.raw.keys.contains("color") { run.setColor(args.raw["color"] as? String, revision: rev) }
            if let s = args.optDouble("fontSize") { run.setFontSize(s, revision: rev) }
        } else {
            if let b = args.optBool("bold") { run.setBold(b) }
            if let i = args.optBool("italic") { run.setItalic(i) }
            if let u = args.optBool("underline") { run.setUnderline(u) }
            if args.raw.keys.contains("color") { run.setColor(args.raw["color"] as? String) }
            if let s = args.optDouble("fontSize") { run.setFontSize(s) }
        }
    }

    private func docRead(_ args: Args) throws -> [String: Any] {
        let ps = try cachedParagraphs(args)
        let from = args.optInt("from") ?? 0
        let count = args.optInt("count") ?? ps.count
        // Như bộ lọc cũ `offset >= from && offset < from + count`, nhưng chỉ duyệt cửa sổ thay vì cả danh sách.
        let lo = max(0, from), hi = min(ps.count, from &+ count)
        let slice: [(offset: Int, element: Paragraph)] = lo < hi ? (lo..<hi).map { (offset: $0, element: ps[$0]) } : []
        return ["total": ps.count, "paragraphs": slice.map { (i, p) -> [String: Any] in
            var o: [String: Any] = ["index": i, "text": p.text]
            if let s = p.styleId { o["style"] = s }
            if let alignment = p.alignment { o["alignment"] = alignment }
            if let n = p.numbering {
                var numbering: [String: Any] = ["numId": n.numId, "level": n.level]
                if let format = p.story.document.numberingFormat(numId: n.numId, level: n.level) { numbering["format"] = format }
                o["numbering"] = numbering
            }
            if let sp = p.spacing {
                var spacing: [String: Any] = [:]
                if let v = sp.before { spacing["before"] = v }
                if let v = sp.after { spacing["after"] = v }
                if let v = sp.line { spacing["line"] = v }
                if let v = sp.lineRule { spacing["lineRule"] = v }
                o["spacing"] = spacing
            }
            o["runs"] = p.runs.map { run -> [String: Any] in
                var value: [String: Any] = ["text": run.text, "bold": run.isBold, "italic": run.isItalic,
                                            "caps": run.isCaps, "smallCaps": run.isSmallCaps,
                                            "strike": run.isStrike, "doubleStrike": run.isDoubleStrike,
                                            "outline": run.isOutline, "shadow": run.isShadow,
                                            "emboss": run.isEmboss, "imprint": run.isImprint, "vanish": run.isVanish]
                if let color = run.color { value["color"] = color }
                if let size = run.fontSize { value["fontSize"] = size }
                return value
            }
            return o
        }, "tables": try cachedTables(args).map { table in table.rows.map { row in row.map(\.text) } }]
    }

    private func docInsertParagraph(_ args: Args) throws -> [String: Any] {
        let doc = try word(args)
        let text = try args.string("text")
        let style = args.optString("style")
        if let after = args.optInt("afterIndex") {
            let ps = doc.paragraphs
            guard ps.indices.contains(after) else { throw BridgeError("index", "đoạn \(after) ngoài phạm vi") }
            _ = try doc.insertParagraph(text, style: style, after: ps[after])
        } else {
            _ = doc.appendParagraph(text, style: style)
        }
        return [:]
    }

    // MARK: Slide

    /// Thêm slide từ layout đầy đủ (GĐ D): `layoutIndex` (vị trí trong `slide.layouts`,
    /// mặc định 0) hoặc `layout` (đường dẫn part, vd "/ppt/slideLayouts/slideLayout1.xml");
    /// `index` = vị trí chèn (mặc định cuối).
    private func slideAdd(_ args: Args) throws -> [String: Any] {
        let deck = try presentation(args)
        let layout: PartName
        if let part = args.optString("layout") {
            layout = PartName(part)
        } else {
            let layouts = deck.layouts
            let li = args.optInt("layoutIndex") ?? 0
            guard layouts.indices.contains(li) else {
                throw BridgeError("index", "layout \(li) ngoài phạm vi")
            }
            layout = layouts[li].part
        }
        let at = args.optInt("index")
        _ = try deck.addSlide(layout: layout, at: at)
        let count = deck.slides.count
        return ["index": at ?? count - 1, "slides": count]
    }

    private func slideRead(_ args: Args) throws -> [String: Any] {
        let s = try slide(args)
        let shapes = s.allShapes.filter { $0.hasTextFrame || $0.table != nil }.map { sh -> [String: Any] in
            var o: [String: Any] = ["name": sh.name, "kind": "\(sh.kind)"]
            if let ph = sh.placeholderType { o["placeholder"] = ph }
            if let t = sh.table { o["table"] = t } else { o["text"] = sh.text }
            return o
        }
        var out: [String: Any] = ["index": try args.int("index"), "shapes": shapes]
        if let title = s.title { out["title"] = title }
        if let notes = s.notesText { out["notes"] = notes }
        return out
    }
}
