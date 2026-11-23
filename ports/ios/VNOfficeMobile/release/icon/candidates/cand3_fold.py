#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Mẫu 3 — Trang tài liệu gập góc (glyph đơn, mạnh).

Ý tưởng: một trang giấy trắng bo góc với góc trên-phải gập lại (biểu tượng
tài liệu kinh điển, trung tính), đặt trên nền xanh teal thẫm. Trên trang có
ba vạch nội dung ba màu suite (tím/teal/san hô) ám chỉ Doc/Sheet/Slide.

Góc gập là chi tiết nội tại của trang (không phải "nêm tam giác ở góc icon").
Nguyên bản 3T Office. Chạy: python3 cand3_fold.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import iconlib as L

HERE = os.path.dirname(os.path.abspath(__file__))
NAME = "cand3-fold"

BG_TOP = L.hexc("#0f6b66")
BG_BOT = L.hexc("#0a4a46")
PAGE = (255, 255, 255)
FOLD = L.hexc("#d3e6e4")   # mặt dưới của góc gập (hơi tối)

C_DOC = L.hexc("#5b53e6")
C_SHEET = L.hexc("#15b7a6")
C_SLIDE = L.hexc("#ff6a7b")


def build_sample(S):
    k = S / 1024.0
    # khung trang
    pad = 300 * k
    x0 = pad
    x1 = S - pad + 40 * k
    y0 = 250 * k
    y1 = S - 250 * k
    cx = (x0 + x1) / 2
    cy = (y0 + y1) / 2
    w = x1 - x0
    h = y1 - y0
    rad = 40 * k
    fold = 150 * k   # cạnh góc gập

    # tam giác góc gập (mặt dưới) ở góc trên-phải
    fold_tri = [(x1 - fold, y0), (x1, y0 + fold), (x1 - fold, y0 + fold)]
    # phần trang bị khuyết do gập: tam giác trên-phải để lộ nền
    cut_tri = [(x1 - fold, y0), (x1, y0), (x1, y0 + fold)]

    shadow = L.hexc("#063f3b")

    def in_page(px, py):
        if not L.in_rounded_rect(px, py, cx, cy, w, h, rad):
            return False
        if L.in_poly(px, py, cut_tri):
            return False
        return True

    # vạch nội dung
    line_x0 = x0 + 70 * k
    line_len = w - 150 * k
    line_h = 48 * k
    lines = [
        (y0 + 215 * k, C_DOC, line_len),
        (y0 + 215 * k + 132 * k, C_SHEET, line_len * 0.80),
        (y0 + 215 * k + 264 * k, C_SLIDE, line_len * 0.60),
    ]

    def sample(px, py):
        t = py / (S - 1)
        bg = L.lerp3(BG_TOP, BG_BOT, t)
        # bóng đổ mềm quanh trang
        for off, a in ((30 * k, 0.16), (16 * k, 0.16)):
            if L.in_rounded_rect(px, py, cx + off * 0.4, cy + off, w, h, rad):
                bg = L.mix(bg, shadow, a)
        if in_page(px, py):
            col = PAGE
            # vạch nội dung
            for ly, c, ll in lines:
                if abs(py - ly) < line_h / 2 and line_x0 < px < line_x0 + ll:
                    # bo tròn đầu vạch
                    cxl = min(max(px, line_x0 + line_h / 2), line_x0 + ll - line_h / 2)
                    if L.in_circle(px, py, cxl, ly, line_h / 2):
                        col = c
            return col
        # mặt dưới góc gập
        if L.in_poly(px, py, fold_tri):
            return FOLD
        return bg

    return sample


def main():
    print("render", NAME)
    L.render_set(NAME, build_sample, HERE)


if __name__ == "__main__":
    main()
