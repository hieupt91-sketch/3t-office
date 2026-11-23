#!/usr/bin/env bash
# render.sh — tạo bộ ảnh bằng chứng + contact sheet cho ICON-3T-BLEND-2311.
# Mỗi biến thể render 1024 + 180 + 60; rồi ghép 1 bảng so sánh có nhãn.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ICON="$(cd "$HERE/.." && pwd)"
ROOT="$(cd "$HERE/../../../../../.." && pwd)"
LOGO="$ICON/brand/logo-3t-source.jpg"
EV="$ROOT/docs/ios/evidence/icon-3t-blend-2311"
BIN="$HERE/blend_icon"
SHEET="$HERE/contact_sheet"

[ -x "$BIN" ] || { echo "build blend_icon..."; swiftc -O -o "$BIN" "$HERE/blend_icon.swift"; }
[ -x "$SHEET" ] || { echo "build contact_sheet..."; swiftc -O -o "$SHEET" "$HERE/contact_sheet.swift"; }
mkdir -p "$EV"

# biến thể -> nền đã chọn sau khi tự rà soát
declare -a VARIANTS=("A:navy" "B:neutral" "C:navy")
for vb in "${VARIANTS[@]}"; do
  V="${vb%%:*}"; BG="${vb##*:}"
  for S in 1024 180 60; do
    "$BIN" --variant "$V" --bg "$BG" --logo "$LOGO" --size "$S" \
           --out "$EV/V-$V-$S.png"
  done
done

"$SHEET" --out "$EV/contact-sheet.png" \
  --a "$EV/V-A-1024.png" --b "$EV/V-B-1024.png" --c "$EV/V-C-1024.png" \
  --a60 "$EV/V-A-60.png" --b60 "$EV/V-B-60.png" --c60 "$EV/V-C-60.png"

echo "=== bằng chứng tại: $EV ==="
ls -la "$EV"
