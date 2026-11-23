#!/usr/bin/env bash
# apply.sh <A|B|C> — nạp biến thể icon 3T đã chọn vào AppIcon.appiconset.
# Sinh lại TẤT CẢ kích thước iOS từ công cụ Swift và cập nhật Contents.json.
# Chạy MỘT lệnh sau khi chủ đã chốt biến thể. Ví dụ:  ./apply.sh C
set -euo pipefail

VAR="${1:-}"
case "$VAR" in
  A|a) VAR=A; BG=navy ;;
  B|b) VAR=B; BG=neutral ;;
  C|c) VAR=C; BG=navy ;;
  *) echo "Dùng: $0 <A|B|C>"; exit 2 ;;
esac

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ICON="$(cd "$HERE/.." && pwd)"
LOGO="$ICON/brand/logo-3t-source.jpg"
BIN="$HERE/blend_icon"
DEST="$(cd "$ICON/../../VNOfficeMobile/Assets.xcassets" && pwd)/AppIcon.appiconset"

[ -x "$BIN" ] || { echo "build blend_icon..."; swiftc -O -o "$BIN" "$HERE/blend_icon.swift"; }
[ -d "$DEST" ] || { echo "Không thấy AppIcon.appiconset: $DEST"; exit 3; }

echo "Áp biến thể V-$VAR (nền $BG) vào $DEST"
for S in 20 29 40 58 60 76 80 87 120 152 167 180 1024; do
  "$BIN" --variant "$VAR" --bg "$BG" --logo "$LOGO" --size "$S" \
         --out "$DEST/Icon-$S.png"
done

# Contents.json: ánh xạ các slot iOS sang đúng tên file Icon-<n>.png
cat > "$DEST/Contents.json" <<'JSON'
{
  "images" : [
    { "size" : "20x20", "idiom" : "iphone", "filename" : "Icon-40.png", "scale" : "2x" },
    { "size" : "20x20", "idiom" : "iphone", "filename" : "Icon-60.png", "scale" : "3x" },
    { "size" : "29x29", "idiom" : "iphone", "filename" : "Icon-58.png", "scale" : "2x" },
    { "size" : "29x29", "idiom" : "iphone", "filename" : "Icon-87.png", "scale" : "3x" },
    { "size" : "40x40", "idiom" : "iphone", "filename" : "Icon-80.png", "scale" : "2x" },
    { "size" : "40x40", "idiom" : "iphone", "filename" : "Icon-120.png", "scale" : "3x" },
    { "size" : "60x60", "idiom" : "iphone", "filename" : "Icon-120.png", "scale" : "2x" },
    { "size" : "60x60", "idiom" : "iphone", "filename" : "Icon-180.png", "scale" : "3x" },
    { "size" : "20x20", "idiom" : "ipad", "filename" : "Icon-20.png", "scale" : "1x" },
    { "size" : "20x20", "idiom" : "ipad", "filename" : "Icon-40.png", "scale" : "2x" },
    { "size" : "29x29", "idiom" : "ipad", "filename" : "Icon-29.png", "scale" : "1x" },
    { "size" : "29x29", "idiom" : "ipad", "filename" : "Icon-58.png", "scale" : "2x" },
    { "size" : "40x40", "idiom" : "ipad", "filename" : "Icon-40.png", "scale" : "1x" },
    { "size" : "40x40", "idiom" : "ipad", "filename" : "Icon-80.png", "scale" : "2x" },
    { "size" : "76x76", "idiom" : "ipad", "filename" : "Icon-76.png", "scale" : "1x" },
    { "size" : "76x76", "idiom" : "ipad", "filename" : "Icon-152.png", "scale" : "2x" },
    { "size" : "83.5x83.5", "idiom" : "ipad", "filename" : "Icon-167.png", "scale" : "2x" },
    { "size" : "1024x1024", "idiom" : "ios-marketing", "filename" : "Icon-1024.png", "scale" : "1x" }
  ],
  "info" : { "author" : "3t-office", "version" : 1 }
}
JSON

echo "Xong. Đã cập nhật icon + Contents.json cho biến thể V-$VAR."
