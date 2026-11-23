#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
build_all.py — Render toàn bộ mẫu icon ứng viên + ảnh so sánh (contact sheet).

Chạy: python3 build_all.py
Đầu ra (docs/ios/evidence/icon-redo-2311/):
  cand1-monogram-{1024,180,60}.png ... (mỗi mẫu 3 cỡ)
  contact-sheet.png   — 4 mẫu @240px có đánh số 1..4, kèm hàng 60px chứng minh
                        vẫn đọc được khi nhỏ.
Chỉ dùng Python chuẩn (iconlib). Không đụng AppIcon đã cài.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import iconlib as L
import cand1_monogram as c1
import cand2_cards as c2
import cand3_fold as c3
import cand4_glyph3 as c4

CANDS = [
    ("1", c1.NAME, c1.build_sample),
    ("2", c2.NAME, c2.build_sample),
    ("3", c3.NAME, c3.build_sample),
    ("4", c4.NAME, c4.build_sample),
]

# bitmap chữ số 3x5
DIGITS = {
    "1": ["010", "110", "010", "010", "111"],
    "2": ["111", "001", "111", "100", "111"],
    "3": ["111", "001", "111", "001", "111"],
    "4": ["101", "101", "111", "001", "001"],
}


def blit(canvas, CW, buf, bw, bh, ox, oy):
    for y in range(bh):
        src = y * bw * 3
        dst = ((oy + y) * CW + ox) * 3
        canvas[dst:dst + bw * 3] = buf[src:src + bw * 3]


def fill_rrect(canvas, CW, CH, cx, cy, w, h, r, color):
    x0 = int(cx - w / 2)
    x1 = int(cx + w / 2)
    y0 = int(cy - h / 2)
    y1 = int(cy + h / 2)
    for y in range(max(0, y0), min(CH, y1 + 1)):
        for x in range(max(0, x0), min(CW, x1 + 1)):
            if L.in_rounded_rect(x + 0.5, y + 0.5, cx, cy, w, h, r):
                d = (y * CW + x) * 3
                canvas[d] = color[0]
                canvas[d + 1] = color[1]
                canvas[d + 2] = color[2]


def draw_digit(canvas, CW, CH, ch, ox, oy, scale, color):
    rows = DIGITS[ch]
    for gy, row in enumerate(rows):
        for gx, c in enumerate(row):
            if c == "1":
                for yy in range(scale):
                    for xx in range(scale):
                        x = ox + gx * scale + xx
                        y = oy + gy * scale + yy
                        if 0 <= x < CW and 0 <= y < CH:
                            d = (y * CW + x) * 3
                            canvas[d] = color[0]
                            canvas[d + 1] = color[1]
                            canvas[d + 2] = color[2]


def build_contact_sheet(tiles240, tiles60):
    margin = 40
    tile = 240
    gap = 36
    chip = 56
    small = 60
    CW = margin * 2 + 4 * tile + 3 * gap
    CH = margin + chip + tile + 30 + small + margin
    bg = L.hexc("#eceef4")
    canvas = bytearray()
    for _ in range(CW * CH):
        canvas.extend(bg)

    chip_col = L.hexc("#1d2540")
    for i, (num, buf240, buf60) in enumerate(zip(
            [c[0] for c in CANDS], tiles240, tiles60)):
        tx = margin + i * (tile + gap)
        # chip số
        ccx = tx + tile / 2
        ccy = margin + chip / 2
        fill_rrect(canvas, CW, CH, ccx, ccy, chip, chip, 16, chip_col)
        sc = 7
        dw = 3 * sc
        dh = 5 * sc
        draw_digit(canvas, CW, CH, num,
                   int(ccx - dw / 2), int(ccy - dh / 2), sc, (255, 255, 255))
        # tile 240
        ty = margin + chip
        blit(canvas, CW, buf240, tile, tile, tx, ty)
        # tile 60 (căn giữa dưới) — kích thước thật, chứng minh đọc được khi nhỏ
        sy = ty + tile + 30
        sx = int(tx + (tile - small) / 2)
        blit(canvas, CW, buf60, small, small, sx, sy)
    return canvas, CW, CH


def main():
    out = L.evidence_dir(HERE)
    tiles240 = []
    tiles60 = []
    for num, name, mk in CANDS:
        print("render", name)
        # các cỡ chính thức
        L.render_set(name, mk, HERE, sizes=(1024, 180, 60))
        # cỡ cho contact sheet
        tiles240.append(L.render(240, 4, mk(240)))
        tiles60.append(L.render(60, 4, mk(60)))
    print("contact sheet...")
    canvas, CW, CH = build_contact_sheet(tiles240, tiles60)
    p = os.path.join(out, "contact-sheet.png")
    L.write_png(p, CW, CH, canvas)
    print("wrote", p)
    print("done.")


if __name__ == "__main__":
    main()
