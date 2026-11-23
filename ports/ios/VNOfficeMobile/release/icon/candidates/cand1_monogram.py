#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Mẫu 1 — Chữ lồng "3T" (duotone).

Ý tưởng: nền xanh indigo thẫm (chuyên nghiệp, điềm đạm), chữ lồng "3T" trắng
dựng bằng hình học geometric-sans: số "3" hai bầu mở về bên trái (không còn
giống "B"), chữ "T" cân đối. Một chấm cam nhỏ làm điểm nhấn thương hiệu.

Nguyên bản 3T Office. Chạy: python3 cand1_monogram.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import iconlib as L

HERE = os.path.dirname(os.path.abspath(__file__))
NAME = "cand1-monogram"

BG_TOP = L.hexc("#273573")
BG_BOT = L.hexc("#171f47")
INK = (255, 255, 255)
DOT = L.hexc("#ff7a2f")  # chấm nhấn cam ấm


def build_sample(S):
    k = S / 1024.0
    cx = S * 0.5
    cy = S * 0.52

    # --- số "3" ---
    r3 = 152 * k          # bán kính mỗi bầu
    hw = 43 * k           # nửa bề rộng nét (mảnh, tinh hơn)
    gap_deg = 54          # nửa góc mở phía trái (counter rõ -> đọc ra số 3)
    a0 = -(180 - gap_deg)
    a1 = (180 - gap_deg)
    # tâm hai bầu: chồng lấn vừa phải, giữ counter trên/dưới thoáng
    three_cx = cx - 165 * k
    cyT = cy - (r3 - hw * 0.55)
    cyB = cy + (r3 - hw * 0.55)

    # --- chữ "T" ---
    t_cx = cx + 150 * k
    t_w = 232 * k
    bar_h = 2 * hw
    stem_hw = hw
    t_top = cy - (r3 + hw) + 2 * k
    t_bot = cy + (r3 + hw) - 2 * k
    bar_cx = t_cx
    bar_cy = t_top + hw
    stem_cx = t_cx
    stem_cy = (t_top + t_bot) / 2

    def in_mark(px, py):
        # số 3
        if L.in_ring_arc(px, py, three_cx, cyT, r3, hw, a0, a1):
            return True
        if L.in_ring_arc(px, py, three_cx, cyB, r3, hw, a0, a1):
            return True
        # T: thanh ngang
        if L.in_rounded_rect(px, py, bar_cx, bar_cy, t_w, bar_h, hw * 0.55):
            return True
        # T: thân dọc
        if L.in_rounded_rect(px, py, stem_cx, stem_cy,
                             2 * stem_hw, (t_bot - t_top), stem_hw * 0.55):
            return True
        return False

    def sample(px, py):
        t = py / (S - 1)
        bg = L.lerp3(BG_TOP, BG_BOT, t)
        # điểm nhấn sáng rất nhẹ phía trên-trái cho chiều sâu
        gl = max(0.0, 0.06 * (1.0 - (px + py) / (1.6 * S)))
        if gl:
            bg = L.mix(bg, (255, 255, 255), gl)
        if in_mark(px, py):
            return INK
        return bg

    return sample


def main():
    print("render", NAME)
    L.render_set(NAME, build_sample, HERE)


if __name__ == "__main__":
    main()
