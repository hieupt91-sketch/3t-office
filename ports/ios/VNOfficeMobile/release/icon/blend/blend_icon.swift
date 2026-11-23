// blend_icon.swift — ICON-3T-BLEND-2311
//
// Trộn logo thương hiệu 3T (raster JPG) vào mô-típ "ba thẻ xoè" (candidate 2)
// để tạo app icon iOS. Dùng CoreGraphics / ImageIO (chỉ framework hệ thống,
// KHÔNG phụ thuộc thư viện bên thứ ba).
//
// Chức năng:
//   - Nạp logo JPG (nền trắng).
//   - Khử nền trắng bằng flood-fill từ viền + alpha mềm (giữ cạnh anti-alias,
//     KHÔNG ăn vào chữ T bạc ở trong vì phần trong được viền sẫm bao kín).
//   - Cắt (crop) về bounding-box của logo.
//   - Vẽ nền + thẻ theo từng biến thể (A / B / C) rồi ghép logo lên.
//   - Làm phẳng thành RGB ĐỤC (không alpha) và xuất PNG đúng chuẩn App Store:
//     1 ảnh vuông, full-bleed, KHÔNG bo góc, KHÔNG viền tự thêm, KHÔNG alpha.
//
// Dùng:
//   blend_icon --variant A|B|C --bg navy|neutral --logo <jpg> --size <px> --out <png>
//
// Nguyên bản 3T Office. Không mô phỏng nhãn hiệu sản phẩm khác.

import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// ---------------------------------------------------------------------------
// Tham số dòng lệnh
// ---------------------------------------------------------------------------
func argValue(_ name: String) -> String? {
    let a = CommandLine.arguments
    if let i = a.firstIndex(of: name), i + 1 < a.count { return a[i + 1] }
    return nil
}

let variant = (argValue("--variant") ?? "C").uppercased()
let bgStyle = (argValue("--bg") ?? "navy").lowercased()
let logoPath = argValue("--logo") ?? ""
let size = Int(argValue("--size") ?? "1024") ?? 1024
let outPath = argValue("--out") ?? "out.png"

if logoPath.isEmpty {
    FileHandle.standardError.write("ERR: thiếu --logo\n".data(using: .utf8)!)
    exit(2)
}

// ---------------------------------------------------------------------------
// Màu (candidate 2)
// ---------------------------------------------------------------------------
func hex(_ s: String) -> (CGFloat, CGFloat, CGFloat) {
    var h = s
    if h.hasPrefix("#") { h.removeFirst() }
    let v = UInt32(h, radix: 16) ?? 0
    return (CGFloat((v >> 16) & 0xff) / 255.0,
            CGFloat((v >> 8) & 0xff) / 255.0,
            CGFloat(v & 0xff) / 255.0)
}
let rgb = CGColorSpaceCreateDeviceRGB()
func color(_ s: String, _ a: CGFloat = 1) -> CGColor {
    let c = hex(s); return CGColor(colorSpace: rgb, components: [c.0, c.1, c.2, a])!
}

let C_DOC = "#5b53e6"      // tím
let C_SHEET = "#15b7a6"    // teal
let C_SLIDE = "#ff6a7b"    // hồng san hô

// ---------------------------------------------------------------------------
// Khử nền trắng của logo + crop
// ---------------------------------------------------------------------------
struct Keyed { let image: CGImage; let w: Int; let h: Int }

func makeKeyedLogo(_ path: String) -> Keyed {
    let dim = 1024
    let url = URL(fileURLWithPath: path)
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
        FileHandle.standardError.write("ERR: không nạp được logo \(path)\n".data(using: .utf8)!)
        exit(3)
    }
    var pix = [UInt8](repeating: 0, count: dim * dim * 4)
    pix.withUnsafeMutableBytes { raw in
        let ctx = CGContext(data: raw.baseAddress, width: dim, height: dim,
                            bitsPerComponent: 8, bytesPerRow: dim * 4, space: rgb,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(colorSpace: rgb, components: [1, 1, 1, 1])!)
        ctx.fill(CGRect(x: 0, y: 0, width: dim, height: dim))
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: dim, height: dim))
    }

    let n = dim * dim
    // "passable" = trắng nhạt, ít bão hoà -> ứng viên nền
    var passable = [Bool](repeating: false, count: n)
    for i in 0..<n {
        let r = Int(pix[i * 4]); let g = Int(pix[i * 4 + 1]); let b = Int(pix[i * 4 + 2])
        let mn = min(r, min(g, b)); let mx = max(r, max(g, b))
        passable[i] = (mn >= 205) && (mx - mn <= 30)
    }
    // flood-fill từ toàn bộ viền qua vùng passable -> nền thật sự
    var bg = [Bool](repeating: false, count: n)
    var stack = [Int]()
    func push(_ x: Int, _ y: Int) {
        let idx = y * dim + x
        if passable[idx] && !bg[idx] { bg[idx] = true; stack.append(idx) }
    }
    for x in 0..<dim { push(x, 0); push(x, dim - 1) }
    for y in 0..<dim { push(0, y); push(dim - 1, y) }
    while let idx = stack.popLast() {
        let x = idx % dim; let y = idx / dim
        if x > 0 { push(x - 1, y) }
        if x < dim - 1 { push(x + 1, y) }
        if y > 0 { push(x, y - 1) }
        if y < dim - 1 { push(x, y + 1) }
    }

    // alpha: nền -> trong suốt mềm theo độ trắng; phần khác -> đục
    var out = [UInt8](repeating: 0, count: n * 4)
    var minX = dim, minY = dim, maxX = 0, maxY = 0
    for i in 0..<n {
        let r = Int(pix[i * 4]); let g = Int(pix[i * 4 + 1]); let b = Int(pix[i * 4 + 2])
        var a: CGFloat = 1.0
        if bg[i] {
            let mn = CGFloat(min(r, min(g, b)))
            // 255(trắng) -> 0 ; 200(cạnh) -> 1
            a = max(0, min(1, (250.0 - mn) / 50.0))
        }
        let af = a
        out[i * 4] = UInt8(CGFloat(r) * af)       // premultiplied
        out[i * 4 + 1] = UInt8(CGFloat(g) * af)
        out[i * 4 + 2] = UInt8(CGFloat(b) * af)
        out[i * 4 + 3] = UInt8(af * 255.0)
        if af > 0.25 {
            let x = i % dim; let y = i / dim
            if x < minX { minX = x }; if x > maxX { maxX = x }
            if y < minY { minY = y }; if y > maxY { maxY = y }
        }
    }
    if maxX < minX { minX = 0; minY = 0; maxX = dim - 1; maxY = dim - 1 }
    let cw = maxX - minX + 1, ch = maxY - minY + 1
    var crop = [UInt8](repeating: 0, count: cw * ch * 4)
    for y in 0..<ch {
        for x in 0..<cw {
            let s = ((y + minY) * dim + (x + minX)) * 4
            let d = (y * cw + x) * 4
            crop[d] = out[s]; crop[d + 1] = out[s + 1]
            crop[d + 2] = out[s + 2]; crop[d + 3] = out[s + 3]
        }
    }
    let provider = CGDataProvider(data: Data(crop) as CFData)!
    let cg = CGImage(width: cw, height: ch, bitsPerComponent: 8, bitsPerPixel: 32,
                     bytesPerRow: cw * 4, space: rgb,
                     bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                     provider: provider, decode: nil, shouldInterpolate: true,
                     intent: .defaultIntent)!
    return Keyed(image: cg, w: cw, h: ch)
}

// ---------------------------------------------------------------------------
// Vẽ
// ---------------------------------------------------------------------------
let S = CGFloat(size)
let k = S / 1024.0

let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                    bytesPerRow: 0, space: rgb,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
// hệ toạ độ gốc trên-trái (y xuống) cho giống generator Python
ctx.translateBy(x: 0, y: S)
ctx.scaleBy(x: 1, y: -1)
ctx.interpolationQuality = .high

func fillGradient(_ a: CGColor, _ b: CGColor) {
    let grad = CGGradient(colorsSpace: rgb, colors: [a, b] as CFArray, locations: [0, 1])!
    ctx.saveGState()
    ctx.addRect(CGRect(x: 0, y: 0, width: S, height: S)); ctx.clip()
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0),
                           end: CGPoint(x: 0, y: S), options: [])
    ctx.restoreGState()
}

func radialLift(_ c: CGColor, _ frac: CGFloat) {
    let clear = CGColor(colorSpace: rgb, components: [0, 0, 0, 0])!
    let grad = CGGradient(colorsSpace: rgb, colors: [c, clear] as CFArray, locations: [0, 1])!
    ctx.saveGState()
    ctx.drawRadialGradient(grad, startCenter: CGPoint(x: S * 0.5, y: S * 0.44),
                           startRadius: 0, endCenter: CGPoint(x: S * 0.5, y: S * 0.44),
                           endRadius: S * frac, options: [])
    ctx.restoreGState()
}

// thẻ bo góc, xoay quanh tâm, bóng đổ mềm nướng sẵn
func drawCard(cx: CGFloat, cy: CGFloat, w: CGFloat, h: CGFloat, rad: CGFloat,
              angleDeg: CGFloat, fill: CGColor, header: CGColor?, alpha: CGFloat,
              shadow: Bool) {
    ctx.saveGState()
    if alpha < 1 { ctx.setAlpha(alpha) }
    ctx.translateBy(x: cx, y: cy)
    ctx.rotate(by: angleDeg * .pi / 180.0)
    let rect = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
    let path = CGPath(roundedRect: rect, cornerWidth: rad, cornerHeight: rad, transform: nil)
    if shadow {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 5 * k, height: 12 * k), blur: 30 * k,
                      color: CGColor(colorSpace: rgb, components: [0.10, 0.12, 0.20, 0.42])!)
        ctx.addPath(path); ctx.setFillColor(fill); ctx.fillPath()
        ctx.restoreGState()
    } else {
        ctx.addPath(path); ctx.setFillColor(fill); ctx.fillPath()
    }
    if let hc = header {
        let hh = 70 * k
        let hr = CGRect(x: -w / 2 + 30 * k, y: -h / 2 + 34 * k, width: w - 60 * k, height: hh)
        let hp = CGPath(roundedRect: hr, cornerWidth: 16 * k, cornerHeight: 16 * k, transform: nil)
        ctx.addPath(hp); ctx.setFillColor(hc); ctx.fillPath()
    }
    ctx.restoreGState()
}

// Thẻ chỉ có đường viền mảnh + nền cực nhạt — gợi "bản vẽ kỹ thuật", sạch, không bị đục.
func drawCardOutline(cx: CGFloat, cy: CGFloat, w: CGFloat, h: CGFloat, rad: CGFloat,
                     angleDeg: CGFloat, stroke: CGColor, lineW: CGFloat, fill: CGColor?) {
    ctx.saveGState()
    ctx.translateBy(x: cx, y: cy)
    ctx.rotate(by: angleDeg * .pi / 180.0)
    let rect = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
    let path = CGPath(roundedRect: rect, cornerWidth: rad, cornerHeight: rad, transform: nil)
    if let f = fill { ctx.addPath(path); ctx.setFillColor(f); ctx.fillPath() }
    ctx.addPath(path); ctx.setStrokeColor(stroke); ctx.setLineWidth(lineW); ctx.strokePath()
    ctx.restoreGState()
}

func drawLogo(_ k0: Keyed, boxW: CGFloat, boxH: CGFloat, cx: CGFloat, cy: CGFloat) {
    let lw = CGFloat(k0.w), lh = CGFloat(k0.h)
    let sc = min(boxW / lw, boxH / lh)
    let w = lw * sc, h = lh * sc
    let r = CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h)
    // Ngữ cảnh đang bị lật dọc (gốc trên-trái) để tiện vẽ thẻ/nền; nếu vẽ thẳng
    // CGImage sẽ bị NGƯỢC DỌC. Lật cục bộ một lần nữa để logo đúng chiều ảnh gốc
    // (3 bên trái, T bên phải, thanh ngang chữ T ở TRÊN). KHÔNG lật ngang (không gương).
    ctx.saveGState()
    ctx.translateBy(x: 0, y: r.origin.y + r.size.height + r.origin.y)
    ctx.scaleBy(x: 1, y: -1)
    ctx.draw(k0.image, in: r)
    ctx.restoreGState()
}

// Lưới mảnh rất mờ — gợi "bản vẽ kỹ thuật", căn theo keyline. Bỏ ở cỡ nhỏ.
func drawGrid(_ line: CGColor, step: CGFloat) {
    if size < 180 { return }
    ctx.saveGState()
    ctx.addRect(CGRect(x: 0, y: 0, width: S, height: S)); ctx.clip()
    ctx.setStrokeColor(line)
    ctx.setLineWidth(max(0.75, 1.1 * k))
    var x = step
    while x < S { ctx.move(to: CGPoint(x: x, y: 0)); ctx.addLine(to: CGPoint(x: x, y: S)); x += step }
    var y = step
    while y < S { ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: S, y: y)); y += step }
    ctx.strokePath()
    ctx.restoreGState()
}

// Vài ô vuông "pixel/dữ liệu" xếp theo lưới, giảm dần — mô-típ công nghệ có chủ đích.
// Bỏ hẳn ở cỡ nhỏ cho sạch.
func drawPixels(_ items: [(CGFloat, CGFloat, CGFloat, CGColor)]) {
    if size < 200 { return }
    for (x, y, s, c) in items {
        ctx.setFillColor(c)
        let r = CGRect(x: x - s / 2, y: y - s / 2, width: s, height: s)
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: s * 0.18, cornerHeight: s * 0.18, transform: nil))
        ctx.fillPath()
    }
}

let PX_ORANGE = color("#ff9a1e")
let PX_BLUE = color("#2f9bff")
let PX_TEAL = color(C_SHEET)

let logo = makeKeyedLogo(logoPath)
let cx = S * 0.5, cy = S * 0.5

switch variant {
case "A":
    // Logo là mark chính, bộ thẻ xoè làm hậu cảnh mờ phía sau.
    if bgStyle == "neutral" {
        fillGradient(color("#f2f4fb"), color("#d9dfef"))
        drawGrid(color("#5565a0", 0.07), step: S / 8)
    } else {
        fillGradient(color("#0f1d36"), color("#1b3a63"))
        radialLift(color("#2d5590", 0.55), 0.72)
        drawGrid(color("#9fc0ff", 0.06), step: S / 8)
    }
    // Hậu cảnh: ba thẻ xoè chỉ bằng ĐƯỜNG VIỀN mảnh + nền cực nhạt (sạch, kỹ thuật),
    // căn giữa, lớn hơn logo để các cạnh thẻ ló ra quanh mark.
    let cw = 372 * k, ch = 476 * k, rad = 46 * k
    let fillA: CGFloat = bgStyle == "neutral" ? 0.16 : 0.12
    let strokeA: CGFloat = bgStyle == "neutral" ? 0.55 : 0.60
    let lw = 3.2 * k
    let acx = cx, acy = cy - 6 * k
    drawCardOutline(cx: acx + 128 * k, cy: acy, w: cw, h: ch, rad: rad, angleDeg: 14,
                    stroke: color(C_SLIDE, strokeA), lineW: lw, fill: color(C_SLIDE, fillA))
    drawCardOutline(cx: acx - 128 * k, cy: acy, w: cw, h: ch, rad: rad, angleDeg: -14,
                    stroke: color(C_DOC, strokeA), lineW: lw, fill: color(C_DOC, fillA))
    drawCardOutline(cx: acx, cy: acy - 14 * k, w: cw, h: ch, rad: rad, angleDeg: 0,
                    stroke: color(C_SHEET, strokeA), lineW: lw, fill: color(C_SHEET, fillA))
    drawLogo(logo, boxW: S * 0.72, boxH: S * 0.50, cx: cx, cy: cy + 22 * k)
    // ô dữ liệu bay lên góc trên-phải, giảm dần (căn lưới)
    drawPixels([(S * 0.805, S * 0.200, 38 * k, PX_ORANGE),
                (S * 0.880, S * 0.148, 25 * k, PX_BLUE),
                (S * 0.935, S * 0.110, 15 * k, PX_TEAL)])

case "B":
    // Ba thẻ xoè phía trước, mark 3T nằm trên thẻ trước cùng.
    fillGradient(color("#eef1f8"), color("#dbe1ef"))
    drawGrid(color("#5565a0", 0.06), step: S / 8)
    // ô dữ liệu nhỏ ở góc trên, căn lưới
    drawPixels([(S * 0.845, S * 0.150, 30 * k, PX_ORANGE),
                (S * 0.910, S * 0.108, 19 * k, PX_BLUE)])
    let cw = 360 * k, ch = 462 * k, rad = 46 * k
    // hai thẻ màu phía sau
    drawCard(cx: cx - 150 * k, cy: cy + 18 * k, w: cw, h: ch, rad: rad,
             angleDeg: -13, fill: color(C_DOC), header: color("#ffffff", 0.9),
             alpha: 1, shadow: true)
    drawCard(cx: cx + 150 * k, cy: cy + 18 * k, w: cw, h: ch, rad: rad,
             angleDeg: 13, fill: color(C_SLIDE), header: color("#ffffff", 0.9),
             alpha: 1, shadow: true)
    // thẻ trắng phía trước mang logo, dải tiêu đề teal
    drawCard(cx: cx, cy: cy - 14 * k, w: cw, h: ch, rad: rad,
             angleDeg: 0, fill: color("#ffffff"), header: color(C_SHEET),
             alpha: 1, shadow: true)
    // logo đặt trong phần thân thẻ trước (dưới dải tiêu đề)
    drawLogo(logo, boxW: cw * 0.80, boxH: ch * 0.52, cx: cx, cy: cy - 14 * k + 48 * k)

default: // "C"
    // Logo sạch, đậm, full-bleed, không thẻ — an toàn nhất cho cỡ nhỏ.
    if bgStyle == "neutral" {
        fillGradient(color("#f2f4fb"), color("#d9dfef"))
        drawGrid(color("#5565a0", 0.07), step: S / 8)
    } else {
        fillGradient(color("#102039"), color("#1d3e6b"))
        radialLift(color("#315c98", 0.5), 0.75)
        drawGrid(color("#9fc0ff", 0.06), step: S / 8)
    }
    // logo 3T đã mang sẵn các ô pixel riêng -> không thêm, giữ cực sạch cho cỡ nhỏ
    drawLogo(logo, boxW: S * 0.84, boxH: S * 0.64, cx: cx, cy: cy)
}

// ---------------------------------------------------------------------------
// Xuất PNG RGB đục (không alpha)
// ---------------------------------------------------------------------------
guard let outImg = ctx.makeImage() else {
    FileHandle.standardError.write("ERR: makeImage lỗi\n".data(using: .utf8)!); exit(4)
}
let outURL = URL(fileURLWithPath: outPath)
guard let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    FileHandle.standardError.write("ERR: tạo destination lỗi\n".data(using: .utf8)!); exit(5)
}
CGImageDestinationAddImage(dest, outImg, nil)
if !CGImageDestinationFinalize(dest) {
    FileHandle.standardError.write("ERR: finalize lỗi\n".data(using: .utf8)!); exit(6)
}
print("wrote \(outPath) [\(variant)/\(bgStyle)/\(size)]")
