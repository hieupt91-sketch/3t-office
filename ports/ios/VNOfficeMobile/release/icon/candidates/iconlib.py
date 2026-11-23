#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
iconlib.py — Thư viện render icon thuần Python chuẩn (chỉ dùng zlib + struct).

Dùng chung cho các mẫu icon ứng viên của 3T Office (ICON-REDO-2311).
Không phụ thuộc thư viện ngoài (không PIL/cairo). Kỹ thuật:
  - mỗi mẫu định nghĩa hàm sample(px, py) -> (r,g,b) màu ĐỤC tại toạ độ con,
  - render() siêu lấy mẫu SSxSS rồi lấy trung bình -> khử răng cưa mượt,
  - xuất PNG RGB 8-bit, KHÔNG alpha, nền đục toàn khung (full-bleed),
    KHÔNG bo góc sẵn (iOS tự bo), đúng chuẩn App Store.

Toàn bộ nhãn hiệu là nguyên bản của 3T Office. Không mô phỏng sản phẩm khác.
"""
import math
import os
import struct
import zlib


# ----------------------------------------------------------------------------
# Tiện ích màu
# ----------------------------------------------------------------------------
def clamp(v, lo=0, hi=255):
    return lo if v < lo else hi if v > hi else v


def lerp(a, b, t):
    return a + (b - a) * t


def lerp3(c1, c2, t):
    return (lerp(c1[0], c2[0], t), lerp(c1[1], c2[1], t), lerp(c1[2], c2[2], t))


def mix(bg, fg, a):
    """Trộn fg lên bg với alpha a (0..1). Kết quả vẫn đục."""
    return (bg[0] + (fg[0] - bg[0]) * a,
            bg[1] + (fg[1] - bg[1]) * a,
            bg[2] + (fg[2] - bg[2]) * a)


def hexc(s):
    s = s.lstrip("#")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16))


# ----------------------------------------------------------------------------
# Hình học (toạ độ pixel, y hướng xuống)
# ----------------------------------------------------------------------------
def _local(px, py, cx, cy, angle):
    """Đưa (px,py) về hệ toạ độ tâm (cx,cy) đã xoay -angle (rad)."""
    dx = px - cx
    dy = py - cy
    if angle:
        ca = math.cos(-angle)
        sa = math.sin(-angle)
        return dx * ca - dy * sa, dx * sa + dy * ca
    return dx, dy


def in_rounded_rect(px, py, cx, cy, w, h, r, angle=0.0):
    lx, ly = _local(px, py, cx, cy, angle)
    hw = w / 2.0
    hh = h / 2.0
    lx = abs(lx)
    ly = abs(ly)
    if lx > hw or ly > hh:
        return False
    r = min(r, hw, hh)
    if lx > hw - r and ly > hh - r:
        dx = lx - (hw - r)
        dy = ly - (hh - r)
        return dx * dx + dy * dy <= r * r
    return True


def in_circle(px, py, cx, cy, r):
    dx = px - cx
    dy = py - cy
    return dx * dx + dy * dy <= r * r


def in_ring_arc(px, py, cx, cy, r_mid, half_w, a0, a1):
    """Cung tròn (annulus) giữa góc a0..a1 (độ, hệ màn hình: 0=phải,90=xuống).

    a0..a1 hiểu theo chiều tăng, đi qua 0 nếu a0<0<a1. Khoảng mở là phần còn lại.
    """
    dx = px - cx
    dy = py - cy
    d = math.hypot(dx, dy)
    if abs(d - r_mid) > half_w:
        return False
    ang = math.degrees(math.atan2(dy, dx))  # -180..180
    # chuẩn hoá ang vào cùng miền với a0..a1
    while ang < a0:
        ang += 360.0
    while ang > a0 + 360.0:
        ang -= 360.0
    return a0 <= ang <= a1


def in_poly(px, py, pts):
    """Ray casting. pts: list [(x,y), ...]."""
    inside = False
    n = len(pts)
    j = n - 1
    for i in range(n):
        xi, yi = pts[i]
        xj, yj = pts[j]
        if ((yi > py) != (yj > py)) and \
           (px < (xj - xi) * (py - yi) / (yj - yi) + xi):
            inside = not inside
        j = i
    return inside


# ----------------------------------------------------------------------------
# Render + PNG
# ----------------------------------------------------------------------------
def render(size, ss, sample):
    """Render buffer RGB (bytearray, không byte filter) kích thước size x size."""
    buf = bytearray(size * size * 3)
    offs = [(i + 0.5) / ss for i in range(ss)]
    n = float(ss * ss)
    idx = 0
    for y in range(size):
        for x in range(size):
            r = g = b = 0.0
            for oy in offs:
                py = y + oy
                for ox in offs:
                    c = sample(x + ox, py)
                    r += c[0]
                    g += c[1]
                    b += c[2]
            buf[idx] = clamp(int(r / n + 0.5))
            buf[idx + 1] = clamp(int(g / n + 0.5))
            buf[idx + 2] = clamp(int(b / n + 0.5))
            idx += 3
    return buf


def encode_png_rgb(w, h, rgb):
    """rgb: bytes/bytearray độ dài w*h*3 (không byte filter)."""
    raw = bytearray()
    stride = w * 3
    for y in range(h):
        raw.append(0)  # filter type 0
        raw.extend(rgb[y * stride:(y + 1) * stride])

    def chunk(tag, data):
        return (struct.pack(">I", len(data)) + tag + data +
                struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))

    sig = b"\x89PNG\r\n\x1a\n"
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)  # 8-bit, RGB
    idat = zlib.compress(bytes(raw), 9)
    return sig + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")


def write_png(path, w, h, rgb):
    with open(path, "wb") as f:
        f.write(encode_png_rgb(w, h, rgb))


def evidence_dir(here):
    """Thư mục bằng chứng render: docs/ios/evidence/icon-redo-2311 (từ repo root)."""
    root = os.path.normpath(os.path.join(
        here, "..", "..", "..", "..", "..", ".."))
    d = os.path.join(root, "docs", "ios", "evidence", "icon-redo-2311")
    os.makedirs(d, exist_ok=True)
    return d


def render_set(name, make_sample, here, sizes=(1024, 180, 60), ss_map=None):
    """Render một mẫu ra nhiều kích thước, lưu vào evidence_dir.

    make_sample(size) -> hàm sample(px,py).
    Trả về dict {size: path}.
    """
    if ss_map is None:
        ss_map = {1024: 3, 180: 4, 60: 4, 240: 4}
    out = evidence_dir(here)
    paths = {}
    for s in sizes:
        ss = ss_map.get(s, 3)
        buf = render(s, ss, make_sample(s))
        p = os.path.join(out, "%s-%d.png" % (name, s))
        write_png(p, s, s, buf)
        paths[s] = p
        print("  wrote", p)
    return paths
