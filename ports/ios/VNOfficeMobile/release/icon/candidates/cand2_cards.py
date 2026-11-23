#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Mẫu 2 — Ba thẻ xoè (suite Doc / Sheet / Slide).

Ý tưởng: ba thẻ bo góc xếp xoè nhẹ như quạt, ba màu thương hiệu riêng biệt
(tím = Doc, xanh teal = Sheet, hồng san hô = Slide) trên nền sáng trung tính.
Có bóng đổ mềm (bake sẵn, không alpha) tạo chiều sâu hiện đại, phẳng.

Bộ ba màu tím / teal / san hô CỐ Ý khác hệ xanh-lục-cam của sản phẩm khác.
Nguyên bản 3T Office. Chạy: python3 cand2_cards.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import iconlib as L

HERE = os.path.dirname(os.path.abspath(__file__))
NAME = "cand2-cards"

BG_TOP = L.hexc("#eef1f8")
BG_BOT = L.hexc("#dbe1ef")
SHADOW = L.hexc("#9aa3bd")

# bộ ba màu suite
C_DOC = L.hexc("#5b53e6")   # tím
C_SHEET = L.hexc("#15b7a6")  # teal
C_SLIDE = L.hexc("#ff6a7b")  # hồng san hô
HEADER = (255, 255, 255)


def build_sample(S):
    k = S / 1024.0
    cx = S * 0.5
    cy = S * 0.5
    cw = 360 * k
    ch = 460 * k
    rad = 46 * k

    # (màu, dx, dy, góc) từ sau ra trước
    cards = [
        (C_SLIDE, 150 * k, 18 * k, math.radians(13)),
        (C_SHEET, 0.0, -14 * k, 0.0),
        (C_DOC, -150 * k, 18 * k, math.radians(-13)),
    ]

    def sample(px, py):
        t = py / (S - 1)
        col = L.lerp3(BG_TOP, BG_BOT, t)
        for color, dx, dy, ang in cards:
            ccx = cx + dx
            ccy = cy + dy
            # bóng đổ mềm: thẻ dịch xuống-phải, vài vòng alpha giảm dần
            for off, a in ((26 * k, 0.10), (16 * k, 0.12), (7 * k, 0.14)):
                if L.in_rounded_rect(px, py, ccx + off * 0.5, ccy + off,
                                     cw, ch, rad, ang):
                    col = L.mix(col, SHADOW, a)
            if L.in_rounded_rect(px, py, ccx, ccy, cw, ch, rad, ang):
                col = color
                # dải tiêu đề trắng mảnh phía trên mỗi thẻ
                lx, ly = L._local(px, py, ccx, ccy, ang)
                if ly < -ch / 2 + 86 * k and abs(lx) < cw / 2 - 40 * k \
                        and ly > -ch / 2 + 44 * k:
                    col = HEADER
                # vài dòng nội dung mờ trên thẻ trước cùng (Doc)
                if color == C_DOC:
                    for i, yy in enumerate((40, 92, 144)):
                        yb = -ch / 2 + (150 + yy) * k
                        if abs(ly - yb) < 12 * k and -cw / 2 + 40 * k < lx < cw / 2 - (40 + i * 40) * k:
                            col = L.mix(color, (255, 255, 255), 0.5)
        return col

    return sample


def main():
    print("render", NAME)
    L.render_set(NAME, build_sample, HERE)


if __name__ == "__main__":
    main()
