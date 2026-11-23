// contact_sheet.swift — ICON-3T-BLEND-2311
// Ghép một bảng so sánh (contact sheet) có nhãn cho 3 biến thể V-A/V-B/V-C,
// kèm hàng 60px để chứng minh tính dễ đọc ở cỡ nhỏ. Chỉ dùng CoreGraphics/CoreText.
//
// Dùng: contact_sheet --out <png> --a <A1024> --b <B1024> --c <C1024>
//                     --a60 <A60> --b60 <B60> --c60 <C60>

import Foundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

func arg(_ n: String) -> String {
    let a = CommandLine.arguments
    if let i = a.firstIndex(of: n), i + 1 < a.count { return a[i + 1] }
    return ""
}
let rgb = CGColorSpaceCreateDeviceRGB()
func col(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor { CGColor(colorSpace: rgb, components: [r, g, b, 1])! }

func load(_ p: String) -> CGImage {
    let u = URL(fileURLWithPath: p)
    guard let s = CGImageSourceCreateWithURL(u as CFURL, nil),
          let i = CGImageSourceCreateImageAtIndex(s, 0, nil) else {
        FileHandle.standardError.write("ERR load \(p)\n".data(using: .utf8)!); exit(2)
    }
    return i
}

let W = 1100, H = 760
let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
                    space: rgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
let Hf = CGFloat(H)
// nền trắng
ctx.setFillColor(col(1, 1, 1)); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
ctx.interpolationQuality = .high

// toạ độ trực quan (top-left) -> CG (bottom-left)
func drawImg(_ img: CGImage, vx: CGFloat, vy: CGFloat, w: CGFloat, h: CGFloat, border: Bool) {
    let cgy = Hf - vy - h
    // ngữ cảnh bitmap y-hướng-lên: ctx.draw đã vẽ ảnh ĐÚNG chiều, không cần lật.
    ctx.draw(img, in: CGRect(x: vx, y: cgy, width: w, height: h))
    if border {
        ctx.setStrokeColor(col(0.80, 0.82, 0.86)); ctx.setLineWidth(1)
        ctx.stroke(CGRect(x: vx + 0.5, y: cgy + 0.5, width: w - 1, height: h - 1))
    }
}

func text(_ s: String, vx: CGFloat, vyBaseline: CGFloat, size: CGFloat, color: CGColor,
          bold: Bool = false, center: CGFloat? = nil) {
    let font = CTFontCreateWithName((bold ? "HelveticaNeue-Bold" : "HelveticaNeue") as CFString, size, nil)
    let attrs: [CFString: Any] = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: color]
    let astr = CFAttributedStringCreate(nil, s as CFString, attrs as CFDictionary)!
    let line = CTLineCreateWithAttributedString(astr)
    var x = vx
    if let c = center {
        let b = CTLineGetBoundsWithOptions(line, [])
        x = c - b.width / 2
    }
    ctx.saveGState()
    ctx.textMatrix = .identity
    ctx.setTextDrawingMode(.fill)
    ctx.textPosition = CGPoint(x: x, y: Hf - vyBaseline)
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

let dark = col(0.11, 0.13, 0.18)
let gray = col(0.38, 0.41, 0.47)
let accent = col(0.11, 0.23, 0.42)

// tiêu đề
text("3T Office — App Icon · Trộn logo 3T vào mô-típ \"ba thẻ\" (ICON-3T-BLEND-2311)",
     vx: 40, vyBaseline: 48, size: 26, color: accent, bold: true)
text("Candidate 2 + logo thương hiệu 3T · 3 biến thể để chủ chọn · PNG RGB đục, full-bleed, không bo góc",
     vx: 40, vyBaseline: 78, size: 16, color: gray)

let tile: CGFloat = 300
let gap: CGFloat = 60
let x0: CGFloat = 40
let topY: CGFloat = 150
let cols: [(CGFloat, String, String)] = [
    (x0, "V-A", "Logo chính + nền thẻ xoè mờ (navy)"),
    (x0 + tile + gap, "V-B", "Ba thẻ xoè, 3T trên thẻ trước (sáng)"),
    (x0 + 2 * (tile + gap), "V-C", "3T full-bleed, nền navy (an toàn nhất)"),
]
let imgs = [load(arg("--a")), load(arg("--b")), load(arg("--c"))]
for (i, c) in cols.enumerated() {
    text(c.1, vx: 0, vyBaseline: topY - 18, size: 24, color: dark, bold: true, center: c.0 + tile / 2)
    drawImg(imgs[i], vx: c.0, vy: topY, w: tile, h: tile, border: true)
    text(c.2, vx: 0, vyBaseline: topY + tile + 26, size: 15, color: gray, center: c.0 + tile / 2)
}

// hàng 60px thực tế
let rowY: CGFloat = topY + tile + 70
text("Cỡ nhỏ 60px (hiển thị đúng kích thước thật trên màn hình iPhone):",
     vx: 40, vyBaseline: rowY, size: 16, color: dark, bold: true)
let small: CGFloat = 60
let sY = rowY + 16
let labels = ["V-A", "V-B", "V-C"]
let imgs60 = [load(arg("--a60")), load(arg("--b60")), load(arg("--c60"))]
var sx: CGFloat = 40
for i in 0..<3 {
    drawImg(imgs60[i], vx: sx, vy: sY, w: small, h: small, border: true)
    text(labels[i], vx: sx + small + 12, vyBaseline: sY + 38, size: 15, color: gray)
    sx += small + 150
}

guard let out = ctx.makeImage() else { exit(3) }
let outURL = URL(fileURLWithPath: arg("--out"))
guard let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.png.identifier as CFString, 1, nil) else { exit(4) }
CGImageDestinationAddImage(dest, out, nil)
if !CGImageDestinationFinalize(dest) { exit(5) }
print("wrote \(arg("--out"))")
