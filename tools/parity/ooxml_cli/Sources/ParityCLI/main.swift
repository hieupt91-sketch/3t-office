import Foundation
import OOXMLKit

// CLI doi chieu W2 (parity gate) â€” cac thao tac hop khi OOXMLKit cho XLSX/DOCX/PPTX:
//   ParityCLI pass         <in> <out>                        # mo -> luu khong sua (chuon trinh do chi BYTE-IDENTICAL)
//   ParityCLI xlsx-edit    <in> <out>                        # mo -> sua MOT O moi dat ngoai used range -> luu
//   ParityCLI docx-replace  <in> <out> [marker]               # mo -> thay chu tim duoc dau tien (toi da 6 ky tu, bo qua break/tab) -> luu
//   ParityCLI pptx-title   <in> <out> [slide-idx] [title]    # mo -> doi tieu de slide -> luu
// In mot dong JSON duy nhat: {"status":"PASS"/"FAIL", ...}.

func jsonEscape(_ s: String) -> String {
    var escaped = String()
    escaped.reserveCapacity(s.count + 2)
    for ch in s.unicodeScalars {
        switch ch {
        case "\"": escaped += "\\\""
        case "\\": escaped += "\\\\"
        case "\n": escaped += "\\n"
        case "\r": escaped += "\\r"
        case "\t": escaped += "\\t"
        default: escaped.append(Character(ch))
        }
    }
    return escaped
}

final class ResultJSON {
    private var parts: [String] = []
    init() { parts.append("\"status\":\"PASS\"") }
    func add(_ key: String, _ value: Int) { parts.append("\"\(key)\":\(value)") }
    func addStr(_ key: String, _ value: String) { parts.append("\"\(key)\":\"\(jsonEscape(value))\"") }
    func fail(_ message: String) -> Never {
        print("{\"status\":\"FAIL\",\"error\":\"\(jsonEscape(message))\"}")
        exit(1)
    }
    func emit() -> Never {
        print("{" + parts.joined(separator: ",") + "}")
        exit(0)
    }
}

let argv = CommandLine.arguments
guard argv.count >= 4 else { 
    print("{\"status\":\"FAIL\",\"error\":\"usage: ParityCLI <pass|xlsx-edit|docx-replace|pptx-title> <in> <out> [args...]\"}")
    exit(2)
}

let op = argv[1]

switch op {
case "pass":
    let r = ResultJSON()
    do {
        let pkg = try OPCPackage(contentsOf: URL(fileURLWithPath: argv[2]))
        r.add("parts", pkg.partNames.count)
        try pkg.save(to: URL(fileURLWithPath: argv[3]))
        let attrs = try? FileManager.default.attributesOfItem(atPath: argv[3])
        let size = (attrs?[.size] as? Int) ?? 0
        r.add("savedBytes", size)
    } catch {
        r.fail("\(op): \(error)")
    }
    r.emit()

case "xlsx-edit":
    let r = ResultJSON()
    do {
        let pkg = try OPCPackage(contentsOf: URL(fileURLWithPath: argv[2]))
        let wb = try Workbook(package: pkg)
        guard !wb.sheets.isEmpty else { r.fail("xlsx-edit: khong co sheet nao") }
        let info = wb.sheets[0]
        let sheet = try wb.worksheet(at: 0)
        // O sua: hang moi hoi lon ben duoi used range cot A (cuoi bang), tranh vung gop/cong thuc/mang.
        var target = "A1"
        if let used = sheet.usedRange { target = "A\(used.end.row + 2)" }
        try sheet.setValue(.string("AGY-PARITY-EDIT"), at: target)
        r.addStr("editedCell", target)
        r.addStr("sheet", info.name)
        r.add("usedRangeEndRow", sheet.usedRange?.end.row ?? 0)
        r.add("cells", sheet.cells.count)
        try wb.save(to: URL(fileURLWithPath: argv[3]))
    } catch {
        r.fail("\(op): \(error)")
    }
    r.emit()

case "docx-replace":
    let r = ResultJSON()
    let marker = argv.count > 4 ? argv[4] : "AGYPAR"
    do {
        let pkg = try OPCPackage(contentsOf: URL(fileURLWithPath: argv[2]))
        let doc = try WordDocument(package: pkg)
        let paras = doc.paragraphs
        r.add("paragraphs", paras.count)
        r.add("textboxParagraphs", doc.textboxParagraphs.count)
        // Chuoi tim duoc: text hien thi render <w:br/> thanh "\n", <w:tab/>
        // thanh "\t", nhung WordText.replace coi br/tab la rao chan khong khop
        // xuyen qua, nen chuoi tim chua "\n"/"\t" khong bao gio khop (day la
        // ly do d03/d23/d24 FAIL o corpus LAN: doan dau bat dau bang break).
        // Lay toi da 6 ky tu tim duoc: bo qua br/tab/khoang trang o dau, dung
        // truoc br/tab tiep theo. Thu cac doan theo dung thu tu chon cu (doan
        // >= 20 ky tu truoc, roi doan khong rong con lai) cho toi khi thay
        // duoc — de phep do edit chay duoc tren moi file thay vi FAIL vi
        // doan dau chua break.
        func searchablePrefix(_ text: String, _ n: Int) -> String {
            var out = ""
            var started = false
            for ch in text {
                if ch == "\n" || ch == "\r" || ch == "\t" || ch == "\u{2011}" {
                    if started { break }
                    continue
                }
                started = true
                out.append(ch)
                if out.count == n { break }
            }
            return out
        }
        let ordered = paras.filter { $0.text.count >= 20 } + paras.filter { $0.text.count < 20 && !$0.text.isEmpty }
        var replaced = 0
        var tried = 0
        for para in ordered {
            let find = searchablePrefix(para.text, 6)
            guard !find.isEmpty else { continue }
            tried += 1
            replaced = para.replaceText(find, with: find + marker)
            if replaced > 0 { break }
        }
        if replaced == 0 {
            // Fallback hop van ban: body khong co doan tim duoc (vd d24: chu
            // nam trong textbox). Lay prefix tu doan textbox dau tien roi
            // thay qua story (bodyOnly) de ca hai ban VML + DrawingML cung doi.
            for para in doc.textboxParagraphs {
                let find = searchablePrefix(para.text, 6)
                guard !find.isEmpty else { continue }
                tried += 1
                replaced = doc.replaceText(find, with: find + marker, bodyOnly: true)
                if replaced > 0 { break }
            }
        }
        guard replaced > 0 else {
            r.fail("docx-replace: khong thay duoc chu tim duoc (da thu \(tried) doan)")
        }
        r.add("replaced", replaced)
        try doc.save(to: URL(fileURLWithPath: argv[3]))
    } catch {
        r.fail("\(op): \(error)")
    }
    r.emit()

case "pptx-title":
    let r = ResultJSON()
    let slideIndex = argv.count > 4 ? (Int(argv[4]) ?? 0) : 0
    let title = argv.count > 5 ? argv[5] : "AGY PARITY SLIDE"
    do {
        let pkg = try OPCPackage(contentsOf: URL(fileURLWithPath: argv[2]))
        let pres = try Presentation(package: pkg)
        guard pres.slides.count > slideIndex else { r.fail("pptx-title: khong co slide #\(slideIndex)") }
        r.add("slides", pres.slides.count)
        let slide = try pres.slide(at: slideIndex)
        if let titleShape = slide.titleShape {
            try titleShape.setText(title)
            r.addStr("edited", "title")
        } else {
            // Khong co khung tieu de: thay 6 ky tu dau cua noi dung text dau tien trong slide.
            var replaced = 0
            for shape in slide.shapes where shape.hasTextFrame && shape.text.count >= 6 {
                let find = String(shape.text.prefix(6))
                replaced = slide.replaceText(find, with: "AGYPAR", includeNotes: false)
                if replaced > 0 { break }
            }
            guard replaced > 0 else { r.fail("pptx-title: khong co khung tieu de cung khong thay duoc chu") }
            r.add("replaced", replaced)
        }
        r.addStr("newTitle", title)
        try pres.save(to: URL(fileURLWithPath: argv[3]))
    } catch {
        r.fail("\(op): \(error)")
    }
    r.emit()

default:
    print("{\"status\":\"FAIL\",\"error\":\"op khong ho tro: \(jsonEscape(op))\"}")
    exit(2)
}
