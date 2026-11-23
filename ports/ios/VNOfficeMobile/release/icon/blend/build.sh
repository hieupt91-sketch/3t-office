#!/usr/bin/env bash
# build.sh — biên dịch công cụ trộn icon (ICON-3T-BLEND-2311).
# Chỉ dùng framework hệ thống (CoreGraphics/ImageIO), không phụ thuộc bên thứ ba.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
echo "swiftc -> $HERE/blend_icon"
swiftc -O -o "$HERE/blend_icon" "$HERE/blend_icon.swift"
echo "OK: $HERE/blend_icon"
