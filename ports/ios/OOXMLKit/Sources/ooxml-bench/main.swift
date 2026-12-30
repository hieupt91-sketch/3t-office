import Foundation
import OOXMLZip
import OOXMLPackage
import OOXMLSpreadsheet
import OOXMLWord
import OOXMLPresentation

// Dùng: ooxml-bench gen <bytes-xấp-xỉ> <đường-dẫn.xlsx>
//       ooxml-bench run <chế-độ> <đường-dẫn.xlsx>
// Chế độ: zip-list | open-eager | open-lazy | workbook-eager | workbook-lazy | workbook-lazymodel | save-eager | save-lazy | save-lazymodel
//          | rows-window | rows-all (đọc theo cửa sổ hàng bằng SheetRowReader, không dựng DOM cả sheet)
//          | save-patch (sửa 1 ô bằng SheetPatcher rồi lưu truyền phát)
// Mỗi lần chạy là một tiến trình riêng để VmHWM (bộ nhớ đỉnh, Linux) không bị lẫn giữa các chế độ.

func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 }

func peakRSSKB() -> Int {
    guard let s = try? String(contentsOfFile: "/proc/self/status", encoding: .utf8) else { return -1 }
    for line in s.split(separator: "\n") where line.hasPrefix("VmHWM:") {
        return Int(line.split(separator: " ").dropFirst().first ?? "") ?? -1
    }
    return -1
}

func generate(targetBytes: Int, to path: String) throws {
    var seed: UInt64 = 0x9E3779B97F4A7C15
    func rnd() -> UInt64 { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return seed >> 33 }
    func word() -> String { String(rnd(), radix: 36) + String(rnd(), radix: 36) }
    var strings: [String] = []
    var rows = ""
    var written = 0
    var r = 1
    // Ước lượng: dữ liệu ngẫu nhiên nén ~ 55–60%; sinh tới khi XML thô đạt ~2,75× mục tiêu (tệp ra ≈ mục tiêu).
    while written < targetBytes * 275 / 100 {
        var row = "<row r=\"\(r)\">"
        for c in 0..<6 {
            let col = String(UnicodeScalar(UInt8(65 + c)))
            if c % 2 == 0 {
                strings.append(word() + " " + word())
                row += "<c r=\"\(col)\(r)\" t=\"s\"><v>\(strings.count - 1)</v></c>"
            } else {
                row += "<c r=\"\(col)\(r)\"><v>\(rnd() % 1_000_000)</v></c>"
            }
        }
        row += "</row>"
        rows += row
        written += row.utf8.count + 40
        r += 1
    }
    let sheet = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><sheetData>\(rows)</sheetData></worksheet>"
    let sst = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><sst xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" count=\"\(strings.count)\" uniqueCount=\"\(strings.count)\">"
        + strings.map { "<si><t>\($0)</t></si>" }.joined() + "</sst>"
    let ns = "http://schemas.openxmlformats.org/package/2006/relationships"
    let z = ZipArchive()
    z.setContents(Data("""
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/></Types>
    """.utf8), for: "[Content_Types].xml")
    z.setContents(Data("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><Relationships xmlns=\"\(ns)\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>".utf8), for: "_rels/.rels")
    z.setContents(Data("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"><sheets><sheet name=\"Sheet1\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>".utf8), for: "xl/workbook.xml")
    z.setContents(Data("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><Relationships xmlns=\"\(ns)\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet1.xml\"/><Relationship Id=\"rId2\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings\" Target=\"sharedStrings.xml\"/></Relationships>".utf8), for: "xl/_rels/workbook.xml.rels")
    z.setContents(Data(sheet.utf8), for: "xl/worksheets/sheet1.xml")
    z.setContents(Data(sst.utf8), for: "xl/sharedStrings.xml")
    var out = z.serialize()
    // Cắt/bù về gần mục tiêu bằng cách lặp lại việc sinh đã đủ lớn; ghi nguyên.
    try out.write(to: URL(fileURLWithPath: path))
    out.removeAll()
}

/// In kết quả engine công thức cho mọi ô CÓ công thức của một sheet, dạng TSV: `ô<TAB>loại<TAB>giá trị`.
/// Loại: n (số), s (chuỗi), b (bool), e (lỗi), empty. Dùng cho bộ đối chiếu `scripts/formula-oracle`.
func evalFormulas(path: String, sheet: String) throws {
    let wb = try Workbook(contentsOf: URL(fileURLWithPath: path))
    let engine = try FormulaEngine(workbook: wb)
    _ = engine.recalculate()
    let ws = try wb.worksheet(named: sheet)
    var out = ""
    for cell in ws.cells where cell.formula != nil {
        let line: String
        switch engine.value(sheet: sheet, at: cell.reference.a1) {
        case .number(let d): line = "n\t" + String(format: "%.17g", d)
        case .string(let t): line = "s\t" + t.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\n", with: "\\n").replacingOccurrences(of: "\t", with: "\\t")
        case .bool(let b): line = "b\t" + (b ? "1" : "0")
        case .error(let e): line = "e\t" + e
        case .empty: line = "empty\t"
        }
        out += cell.reference.a1 + "\t" + line + "\n"
    }
    FileHandle.standardOutput.write(Data(out.utf8))
}

/// Đo tính lại công thức theo cỡ: N dòng, cột B = A*2, C = tổng cộng dồn theo cửa sổ (SUM trên vùng), D1 = SUM(B1:BN).
func formulaScale(rows n: Int, shape: String) {
    var cells: [CellReference: FormulaCellInput] = [:]
    for r in 1...n {
        cells[CellReference(column: 1, row: r)] = FormulaCellInput(value: .number(Double(r)))
        cells[CellReference(column: 2, row: r)] = FormulaCellInput(formula: "A\(r)*2")
        if shape == "window" {
            cells[CellReference(column: 3, row: r)] = FormulaCellInput(formula: "SUM(B\(max(1, r - 9)):B\(r))")
        } else if shape == "chain" && r > 1 {
            cells[CellReference(column: 3, row: r)] = FormulaCellInput(formula: "C\(r - 1)+B\(r)")
        } else if shape == "business" {
            // Bảng kê thường gặp: tra danh mục, điều kiện, cộng theo mã, đếm theo mã.
            let k = (r * 7) % 200 + 1
            let row = ["VLOOKUP(\(k),$A$1:$B$200,2,FALSE)", "IF(C\(r)>100,ROUND(C\(r)*1.1,0),0)",
                       "SUMIF($A$1:$A$500,\(k),$B$1:$B$500)", "INDEX($B$1:$B$200,MATCH(\(k),$A$1:$A$200,0))", "COUNTIF(A:A,A\(r))"]
            for (i, f) in row.enumerated() { cells[CellReference(column: 3 + (i == 0 ? 0 : i + 1), row: r)] = FormulaCellInput(formula: f) }
        } else if shape == "ledger" {
            // Sổ kế toán: mỗi dòng tổng hợp theo mã trên TOÀN CỘT.
            let row = ["SUMIF(A:A,A\(r),B:B)", "SUMIFS(B:B,A:A,A\(r),B:B,\">0\")", "VLOOKUP(A\(r),A:B,2,0)", "IFERROR(INDEX(B:B,MATCH(A\(r),A:A,0)),0)"]
            for (i, f) in row.enumerated() { cells[CellReference(column: 5 + i, row: r)] = FormulaCellInput(formula: f) }
        }
    }
    cells[CellReference(column: 4, row: 1)] = FormulaCellInput(formula: "SUM(B1:B\(n))")
    let t0 = now()
    let engine = FormulaEngine(sheets: [(name: "S", cells: cells)])
    let tBuild = now()
    _ = engine.recalculate()
    let tFull = now()
    engine.setValue(.number(5), sheet: "S", at: "A1")
    _ = engine.recalculate()
    let tEdit = now()
    print(String(format: "formula-scale rows=%d shape=%@ build=%.3fs fullRecalc=%.3fs editThenRecalc=%.3fs peakRSS=%.1fMB D1=%@",
                 n, shape, tBuild - t0, tFull - tBuild, tEdit - tFull, Double(peakRSSKB()) / 1024,
                 "\(engine.value(sheet: "S", at: "D1"))"))
}

/// Thăm dò ngăn xếp: tính `=LOOP(1)` với LOOP = LAMBDA(x, LOOP(x+1)) (đệ quy vô hạn, engine phải dừng ở giới hạn độ sâu và
/// trả `#VALUE!`) trên một `Thread` có ngăn xếp `kb` KB. Sập (tràn ngăn xếp) nghĩa là `kb` không đủ cho giới hạn độ sâu.
func stackProbe(kb: Int) {
    final class Box: @unchecked Sendable { var text = "?" }
    let box = Box()
    let done = DispatchSemaphore(value: 0)
    let t = Thread {
        let engine = FormulaEngine(sheets: [(name: "S", cells: [:])])
        if let expr = try? FormulaParser.parse("LAMBDA(x, LOOP(x+1))") { engine.defineNameExpression("LOOP", expr: expr) }
        engine.setFormula("LOOP(1)", sheet: "S", at: "A1")
        engine.recalculate()
        box.text = "\(engine.value(sheet: "S", at: "A1"))"
        done.signal()
    }
    t.stackSize = kb * 1024
    t.start()
    done.wait()
    print("stack-probe kb=\(kb) result=\(box.text)")
}

func run(mode: String, path: String) throws {
    let url = URL(fileURLWithPath: path)
    let size = (try FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? 0
    var detail = ""
    let t0 = now()
    switch mode {
    case "zip-list":
        let z = try ZipArchive(contentsOf: url)
        detail = "entries=\(z.entries.count)"
    case "open-eager":
        let p = try OPCPackage(contentsOf: url)
        detail = "parts=\(p.partNames.count) xmlParsed=\(p.loadedXMLPartCount)"
    case "open-lazy":
        let p = try OPCPackage(contentsOf: url, deferValidation: true)
        detail = "parts=\(p.partNames.count) xmlParsed=\(p.loadedXMLPartCount)"
    case "workbook-eager", "workbook-lazy":
        let wb = mode.hasSuffix("lazy") ? try Workbook(contentsOf: url, deferValidation: true) : try Workbook(contentsOf: url)
        detail = "sheets=\(wb.sheetNames.count) xmlParsed=\(wb.package.loadedXMLPartCount)"
    case "workbook-lazymodel":
        // M2b A2: mở bằng đường lười theo mô hình (sharedStrings chỉ quét offset).
        let wb = try Workbook(contentsOf: url, deferValidation: true, lazyModel: true)
        detail = "sheets=\(wb.sheetNames.count) xmlParsed=\(wb.package.loadedXMLPartCount)"
    case "save-lazymodel":
        // M2b A2: như save-lazy nhưng đi đường lazyModel (ghi chuỗi mới vào đuôi <sst>).
        let wb = try Workbook(contentsOf: url, deferValidation: true, lazyModel: true)
        let tOpen = now()
        try wb.worksheet(at: 0).setValue("bench", at: "A1")
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("bench-out-lazymodel-\(getpid()).xlsx")
        try wb.save(to: out)
        try? FileManager.default.removeItem(at: out)
        detail = String(format: "open=%.3fs edit+save=%.3fs", tOpen - t0, now() - tOpen)
    case "save-eager", "save-lazy":
        let wb = mode.hasSuffix("lazy") ? try Workbook(contentsOf: url, deferValidation: true) : try Workbook(contentsOf: url)
        let tOpen = now()
        try wb.worksheet(at: 0).setValue("bench", at: "A1")
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("bench-out-\(getpid()).xlsx")
        try wb.save(to: out)
        try? FileManager.default.removeItem(at: out)
        detail = String(format: "open=%.3fs edit+save=%.3fs", tOpen - t0, now() - tOpen)
    case "save-patch", "save-patch-num":
        // Mở lười + sửa 1 ô bằng SheetPatcher (không dựng DOM sheet) + lưu truyền phát.
        // "-num" ghi số thay cho chuỗi để tách chi phí tra bảng chuỗi dùng chung.
        let wb = try Workbook(contentsOf: url, deferValidation: true, lazyModel: true)
        // OOXML_BENCH_NOFAST=1: tắt nén nhanh cho phần lớn, để so với mức nén mặc định.
        if ProcessInfo.processInfo.environment["OOXML_BENCH_NOFAST"] == "1" { wb.package.fastCompressionThreshold = nil }
        let tOpen = now()
        let patcher = try wb.patcher(forSheetAt: 0)
        let tInit = now()
        try patcher.setValue(mode.hasSuffix("num") ? .number(42) : .string("bench"), at: "A1")
        try patcher.commit()
        let tPatch = now()
        FileHandle.standardError.write(Data(String(format: "  [patch] init=%.3fs commit=%.3fs\n", tInit - tOpen, tPatch - tInit).utf8))
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("bench-out-patch-\(getpid()).xlsx")
        try wb.saveStreaming(to: out)
        try? FileManager.default.removeItem(at: out)
        detail = String(format: "open=%.3fs patch=%.3fs saveStream=%.3fs xmlParsed=%d", tOpen - t0, tPatch - tOpen, now() - tPatch, wb.package.loadedXMLPartCount)
    case "save-stream":
        let wb = try Workbook(contentsOf: url, deferValidation: true)
        let tOpen = now()
        try wb.worksheet(at: 0).setValue("bench", at: "A1")
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("bench-out-stream-\(getpid()).xlsx")
        try wb.saveStreaming(to: out)
        try? FileManager.default.removeItem(at: out)
        detail = String(format: "open=%.3fs edit+saveStream=%.3fs", tOpen - t0, now() - tOpen)
    case "sheet-lazy":
        let wb = try Workbook(contentsOf: url, deferValidation: true)
        let tOpen = now()
        let v = try wb.worksheet(at: 0).value("A1")
        detail = String(format: "open=%.3fs sheetAccess=%.3fs A1=%@", tOpen - t0, now() - tOpen, "\(v)")
    case "rows-window", "rows-all":
        // Mở lười + đọc 100 hàng đầu (màn hình đầu tiên) hoặc toàn bộ hàng theo lô 1.000, qua SheetRowReader.
        let wb = try Workbook(contentsOf: url, deferValidation: true, lazyModel: true)
        let tOpen = now()
        let reader = try wb.rowReader(forSheetAt: 0)
        let tIndex = now()
        var count = 0
        if mode == "rows-window" {
            count = try reader.cells(inRows: 1...100).count
        } else {
            var r = 1
            while r <= reader.lastRowNumber {
                count += try reader.cells(inRows: r...(r + 999)).count
                r += 1000
            }
        }
        detail = String(format: "open=%.3fs index=%.3fs read=%.3fs rows=%d cells=%d xmlParsed=%d",
                        tOpen - t0, tIndex - tOpen, now() - tIndex, reader.rowCount, count, wb.package.loadedXMLPartCount)
    case "deflate-part":
        // Đo riêng bộ nén: giải nén 1 part rồi nén lại ở từng mức (đối số phụ: tên part).
        let part = CommandLine.arguments.count > 4 ? CommandLine.arguments[4] : "xl/worksheets/sheet1.xml"
        let z = try ZipArchive(contentsOf: url)
        let d = try z.contents(of: part)
        var parts: [String] = []
        for (name, level) in [("fast", Deflate.Level.fast), ("default", .default), ("best", .best)] {
            let t = now()
            let c = Deflate.compress(d, level: level)
            parts.append(String(format: "%@=%.3fs/%.2fMB", name, now() - t, Double(c.count) / 1e6))
        }
        let tInflate = now()
        _ = try z.contents(of: part)
        detail = String(format: "part=%@ raw=%.1fMB inflate=%.3fs ", part, Double(d.count) / 1e6, now() - tInflate) + parts.joined(separator: " ")
    case "parse-part":
        // Đối số phụ: tên part cần parse DOM riêng (đo trọng lượng DOM từng part).
        let part = CommandLine.arguments.count > 4 ? CommandLine.arguments[4] : "xl/worksheets/sheet1.xml"
        let z = try ZipArchive(contentsOf: url)
        let d = try z.contents(of: part)
        let tParse = now()
        let doc = try XDocument(data: d)
        detail = String(format: "part=%@ raw=%.1fMB parse=%.3fs root=%@", part, Double(d.count) / 1e6, now() - tParse, doc.root.name)
    case "word-open":
        let doc = try WordDocument(data: try Data(contentsOf: url))
        detail = "paragraphs=\(doc.paragraphs.count)"
    case "word-save":
        let doc = try WordDocument(data: try Data(contentsOf: url))
        let tOpen = now()
        doc.appendParagraph("bench")
        let data = try doc.save()
        detail = String(format: "open=%.3fs edit+save=%.3fs out=%.2fMB", tOpen - t0, now() - tOpen, Double(data.count) / 1e6)
    case "slides-open":
        let pres = try Presentation(data: try Data(contentsOf: url))
        detail = "slides=\(pres.slides.count)"
    case "slides-save":
        let pres = try Presentation(data: try Data(contentsOf: url))
        let tOpen = now()
        let data = try pres.save()
        detail = String(format: "open=%.3fs save=%.3fs out=%.2fMB", tOpen - t0, now() - tOpen, Double(data.count) / 1e6)
    default:
        FileHandle.standardError.write(Data("chế độ không hợp lệ: \(mode)\n".utf8)); exit(2)
    }
    let dt = now() - t0
    print(String(format: "%@ size=%.2fMB total=%.3fs peakRSS=%.1fMB %@", mode, Double(size) / 1e6, dt, Double(peakRSSKB()) / 1024, detail))
}

let a = CommandLine.arguments
do {
    if a.count == 4, a[1] == "gen", let n = Int(a[2]) { try generate(targetBytes: n, to: a[3]) }
    else if a.count >= 4, a[1] == "run" { try run(mode: a[2], path: a[3]) }
    else if a.count == 4, a[1] == "formula-scale", let n = Int(a[2]) { formulaScale(rows: n, shape: a[3]) }
    else if a.count == 3, a[1] == "stack-probe", let kb = Int(a[2]) { stackProbe(kb: kb) }
    else if a.count == 4, a[1] == "eval" { try evalFormulas(path: a[2], sheet: a[3]) }
    else { print("dùng: ooxml-bench gen <bytes> <out.xlsx> | run <mode> <file.xlsx> | eval <file.xlsx> <sheet>"); exit(2) }
} catch { print("LỖI: \(error)"); exit(1) }
