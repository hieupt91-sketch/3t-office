#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
make-appicon.py — Trình tạo biểu tượng ứng dụng "3T Office" (iOS/iPadOS).

Nguồn DUY NHẤT, tự tạo, chạy bằng Python chuẩn (không phụ thuộc thư viện ngoài:
chỉ dùng zlib + struct). Vẽ một nhãn hiệu NGUYÊN BẢN của 3T Office:
  - nền bo (full-bleed) gradient cam -> đỏ (màu thương hiệu 3T),
  - một vệt accent xanh ở góc dưới-phải,
  - chữ lồng "3T" màu trắng, đậm, dựng từ hình học (bán nguyệt + chữ nhật),
  - một gạch chân trắng mảnh cho cân đối.

Thiết kế hoàn toàn của riêng 3T Office; KHÔNG mô phỏng logo/nhãn hiệu của
Microsoft/Office hay bất kỳ sản phẩm nào khác.

Cách dùng:
    python3 make-appicon.py            # tạo master 1024 + mọi kích thước iOS
    python3 make-appicon.py --master-only

Đầu ra:
    <thư mục script>/appicon-1024.png                      (master, để xem/duyệt)
    ../../VNOfficeMobile/Assets.xcassets/AppIcon.appiconset/Icon-<px>.png
    ... kèm Contents.json hợp lệ (ghi bởi script này).

Ảnh xuất ra là PNG RGB KHÔNG kênh alpha (nền đục toàn khung) — đúng yêu cầu
biểu tượng App Store (không alpha, không bo góc sẵn; iOS tự bo góc).
"""
import math
import os
import struct
import subprocess
import sys
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
APPICONSET = os.path.normpath(
    os.path.join(HERE, "..", "..", "VNOfficeMobile", "Assets.xcassets", "AppIcon.appiconset")
)

MASTER = 1024          # kích thước master
SS = 4                 # mức siêu lấy mẫu (khử răng cưa cho chữ "3T")

# --- Màu thương hiệu 3T (sRGB) ---
G_TOP = (0xFF, 0x9A, 0x00)   # cam
G_MID = (0xFF, 0x62, 0x00)   # cam-đỏ
G_BOT = (0xE6, 0x35, 0x00)   # đỏ
ACCENT = (0x1A, 0x5F, 0xE8)  # xanh accent
WHITE = (255, 255, 255)


def lerp(a, b, t):
    return a + (b - a) * t


def lerp3(c1, c2, t):
    return (lerp(c1[0], c2[0], t), lerp(c1[1], c2[1], t), lerp(c1[2], c2[2], t))


def gradient_color(y, h):
    """Gradient dọc 3 chặng: top -> mid -> bot."""
    t = y / (h - 1)
    if t < 0.5:
        return lerp3(G_TOP, G_MID, t / 0.5)
    return lerp3(G_MID, G_BOT, (t - 0.5) / 0.5)


def inside_ring_right(dx, dy, r, hw):
    """Bán nguyệt PHẢI của một vành (ring): giữ nửa phải (dx >= 0)."""
    if dx < 0:
        return False
    d = math.hypot(dx, dy)
    return (r - hw) <= d <= (r + hw)


def inside_rect(px, py, x0, y0, x1, y1):
    return x0 <= px <= x1 and y0 <= py <= y1


def glyph_coverage(px, py, geo):
    """Trả về True nếu điểm (px,py) thuộc chữ lồng '3T' (hệ toạ độ master)."""
    # --- "3": hai bán nguyệt phải xếp chồng ---
    cx3 = geo["cx3"]
    r = geo["r"]
    hw = geo["hw"]
    if inside_ring_right(px - cx3, py - geo["cyT"], r, hw):
        return True
    if inside_ring_right(px - cx3, py - geo["cyB"], r, hw):
        return True
    # --- "T": thanh ngang trên + thân dọc ---
    if inside_rect(px, py, geo["t_bar_x0"], geo["t_top"], geo["t_bar_x1"], geo["t_top"] + geo["bar_h"]):
        return True
    if inside_rect(px, py, geo["t_stem_x0"], geo["t_top"], geo["t_stem_x1"], geo["t_bot"]):
        return True
    return False


def build_geometry(S):
    """Dựng tham số hình học cho chữ '3T' ở kích thước S."""
    k = S / 1024.0
    hw = 36 * k                      # nửa bề rộng nét
    r = 132 * k                      # bán kính mỗi thuỳ của "3"
    height = 4 * r - 2 * hw          # chiều cao tổng chữ
    cy = S * 0.515                   # tâm dọc (hơi dưới giữa cho cân thị giác)
    top = cy - height / 2
    bot = cy + height / 2
    cyT = top + r
    cyB = bot - r

    # Bề rộng khối chữ
    w3 = r + 2 * hw                  # bề rộng "3"
    wT = 232 * k                     # bề rộng "T"
    gap = 46 * k
    total_w = w3 + gap + wT
    left = (S - total_w) / 2

    cx3 = left + hw                  # tâm x của "3" (mép trái = cx3 - hw)
    t_left = left + w3 + gap
    t_bar_x0 = t_left
    t_bar_x1 = t_left + wT
    xT = (t_bar_x0 + t_bar_x1) / 2
    stem_hw = 36 * k
    return {
        "cx3": cx3, "r": r, "hw": hw, "cyT": cyT, "cyB": cyB,
        "t_top": top, "t_bot": bot, "bar_h": 2 * hw,
        "t_bar_x0": t_bar_x0, "t_bar_x1": t_bar_x1,
        "t_stem_x0": xT - stem_hw, "t_stem_x1": xT + stem_hw,
        "underline_x0": left, "underline_x1": left + total_w,
        "underline_y": bot + 44 * k, "underline_h": 12 * k,
    }


def accent_alpha(px, py, S):
    """Vệt accent xanh ở góc dưới-phải, mềm theo đường chéo."""
    d = (px + py) - (S * 1.46)
    band = S * 0.22
    a = d / band
    if a <= 0:
        return 0.0
    if a >= 1:
        return 0.55
    return 0.55 * a


def sheen_alpha(py, S):
    """Ánh nhẹ phía trên cho chiều sâu."""
    t = 1.0 - (py / (S * 0.9))
    return max(0.0, 0.10 * t)


def render_master(S):
    geo = build_geometry(S)
    inv = 1.0 / (SS * SS)
    offs = [(i + 0.5) / SS for i in range(SS)]
    raw = bytearray()
    for y in range(S):
        row = bytearray()
        row.append(0)  # filter type 0
        gy = gradient_color(y + 0.5, S)
        for x in range(S):
            # nền = gradient + accent + sheen
            base = list(gy)
            aa = accent_alpha(x + 0.5, y + 0.5, S)
            if aa > 0:
                base = [lerp(base[i], ACCENT[i], aa) for i in range(3)]
            sh = sheen_alpha(y + 0.5, S)
            if sh > 0:
                base = [lerp(base[i], 255, sh) for i in range(3)]
            # phủ chữ "3T" trắng (siêu lấy mẫu)
            hit = 0
            for oy in offs:
                py = y + oy
                for ox in offs:
                    px = x + ox
                    if glyph_coverage(px, py, geo):
                        hit += 1
                    elif inside_rect(px, py, geo["underline_x0"], geo["underline_y"],
                                     geo["underline_x1"], geo["underline_y"] + geo["underline_h"]):
                        hit += 1
            if hit:
                cov = hit * inv * 0.92  # 0.92: trắng hơi dịu, không chói
                base = [lerp(base[i], 255, cov) for i in range(3)]
            row.extend(int(round(max(0, min(255, c)))) for c in base)
        raw.extend(row)
    return _png_rgb(S, S, bytes(raw))


def _png_rgb(w, h, raw):
    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    sig = b"\x89PNG\r\n\x1a\n"
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)  # 8-bit, color type 2 (RGB)
    idat = zlib.compress(raw, 9)
    return sig + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")


# Kích thước pixel duy nhất iOS cần (iPhone + iPad + marketing)
PX_SIZES = [20, 29, 40, 58, 60, 76, 80, 87, 120, 152, 167, 180, 1024]

CONTENTS = {
    "images": [
        {"size": "20x20", "idiom": "iphone", "filename": "Icon-40.png", "scale": "2x"},
        {"size": "20x20", "idiom": "iphone", "filename": "Icon-60.png", "scale": "3x"},
        {"size": "29x29", "idiom": "iphone", "filename": "Icon-58.png", "scale": "2x"},
        {"size": "29x29", "idiom": "iphone", "filename": "Icon-87.png", "scale": "3x"},
        {"size": "40x40", "idiom": "iphone", "filename": "Icon-80.png", "scale": "2x"},
        {"size": "40x40", "idiom": "iphone", "filename": "Icon-120.png", "scale": "3x"},
        {"size": "60x60", "idiom": "iphone", "filename": "Icon-120.png", "scale": "2x"},
        {"size": "60x60", "idiom": "iphone", "filename": "Icon-180.png", "scale": "3x"},
        {"size": "20x20", "idiom": "ipad", "filename": "Icon-20.png", "scale": "1x"},
        {"size": "20x20", "idiom": "ipad", "filename": "Icon-40.png", "scale": "2x"},
        {"size": "29x29", "idiom": "ipad", "filename": "Icon-29.png", "scale": "1x"},
        {"size": "29x29", "idiom": "ipad", "filename": "Icon-58.png", "scale": "2x"},
        {"size": "40x40", "idiom": "ipad", "filename": "Icon-40.png", "scale": "1x"},
        {"size": "40x40", "idiom": "ipad", "filename": "Icon-80.png", "scale": "2x"},
        {"size": "76x76", "idiom": "ipad", "filename": "Icon-76.png", "scale": "1x"},
        {"size": "76x76", "idiom": "ipad", "filename": "Icon-152.png", "scale": "2x"},
        {"size": "83.5x83.5", "idiom": "ipad", "filename": "Icon-167.png", "scale": "2x"},
        {"size": "1024x1024", "idiom": "ios-marketing", "filename": "Icon-1024.png", "scale": "1x"},
    ],
    "info": {"author": "3t-office", "version": 1},
}


def write_contents():
    import json
    path = os.path.join(APPICONSET, "Contents.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(CONTENTS, f, indent=2, ensure_ascii=False)
        f.write("\n")
    print("wrote", path)


def main():
    master_only = "--master-only" in sys.argv
    os.makedirs(APPICONSET, exist_ok=True)
    print("rendering master %dx%d (SS=%d)..." % (MASTER, MASTER, SS))
    png = render_master(MASTER)
    master_path = os.path.join(HERE, "appicon-1024.png")
    with open(master_path, "wb") as f:
        f.write(png)
    print("wrote", master_path, "(%d bytes)" % len(png))
    # 1024 trong appiconset cũng chính là master
    with open(os.path.join(APPICONSET, "Icon-1024.png"), "wb") as f:
        f.write(png)
    if master_only:
        return
    for px in PX_SIZES:
        if px == 1024:
            continue
        out = os.path.join(APPICONSET, "Icon-%d.png" % px)
        subprocess.run(
            ["sips", "-s", "format", "png", "-z", str(px), str(px), master_path, "--out", out],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
        # loại bỏ alpha nếu có (sips giữ RGB vì nguồn RGB), xác nhận kích thước
        print("wrote", out)
    write_contents()
    print("done.")


if __name__ == "__main__":
    main()
