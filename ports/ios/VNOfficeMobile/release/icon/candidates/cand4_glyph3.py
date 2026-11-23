#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Mẫu 4 — Số "3" chủ đạo, nét chuyển màu bộ ba (trên nền than chì).

Ý tưởng: một số "3" đậm, tự tin, chiếm trọn khung, nét được tô bằng dải màu
chuyển mượt tím -> teal -> san hô (ba app của suite gói trong một glyph), đặt
trên nền than chì tối sang trọng. Tối giản, hiện đại, dễ đọc ở cỡ nhỏ.

Nguyên bản 3T Office. Chạy: python3 cand4_glyph3.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import iconlib as L

HERE = os.path.dirname(os.path.abspath(__file__))
NAME = "cand4-glyph3"

BG_TOP = L.hexc("#272b36")
BG_BOT = L.hexc("#14161d")

C_DOC = L.hexc("#6f66ff")    # tím
C_SHEET = L.hexc("#1fcbb4")  # teal
C_SLIDE = L.hexc("#ff6a7b")  # san hô


def tri_color(t):
    """t 0..1 -> tím -> teal -> san hô."""
    if t < 0.5:
        return L.lerp3(C_DOC, C_SHEET, t / 0.5)
    return L.lerp3(C_SHEET, C_SLIDE, (t - 0.5) / 0.5)


def build_sample(S):
    k = S / 1024.0
    cx = S * 0.5
    cy = S * 0.52
    r3 = 200 * k
    hw = 66 * k
    gap_deg = 50
    a0 = -(180 - gap_deg)
    a1 = (180 - gap_deg)
    cyT = cy - (r3 - hw * 0.55)
    cyB = cy + (r3 - hw * 0.55)
    three_cx = cx + 6 * k  # cân thị giác (bầu phải nhô)

    top = cy - (r3 + hw)
    bot = cy + (r3 + hw)
    span = bot - top

    def in_three(px, py):
        if L.in_ring_arc(px, py, three_cx, cyT, r3, hw, a0, a1):
            return True
        if L.in_ring_arc(px, py, three_cx, cyB, r3, hw, a0, a1):
            return True
        return False

    def sample(px, py):
        t = py / (S - 1)
        bg = L.lerp3(BG_TOP, BG_BOT, t)
        if in_three(px, py):
            # màu theo vị trí dọc + chút theo ngang để dải chéo nhẹ
            tt = (py - top) / span
            tt = tt * 0.82 + ((px - (cx - r3)) / (2 * r3)) * 0.18
            if tt < 0:
                tt = 0.0
            elif tt > 1:
                tt = 1.0
            return tri_color(tt)
        return bg

    return sample


def main():
    print("render", NAME)
    L.render_set(NAME, build_sample, HERE)


if __name__ == "__main__":
    main()
