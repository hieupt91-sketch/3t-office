#!/bin/bash
# GĐ E — đo hiệu năng OOXMLKit trên máy thật (Mac arm64; chạy từ gốc repo).
# Dùng: bash scripts/gde-device-measure.sh [--full-suite]
# Kết quả ghi vào ./gde-device-measure/ (bench + suite + LibreOffice).
# Không cần mạng. Chỉ đo — không sửa code, không commit.
set -u
OUT="${PWD}/gde-device-measure"
mkdir -p "$OUT"
SWIFT="${SWIFT:-swift}"
PKG="ports/ios/OOXMLKit"
echo "== máy ==" | tee "$OUT/machine.txt"
uname -a | tee -a "$OUT/machine.txt"
sysctl hw.model hw.memsize hw.ncpu 2>/dev/null | tee -a "$OUT/machine.txt"
"$SWIFT" --version 2>&1 | tee -a "$OUT/machine.txt"
echo "== bench build (release) =="
cd "$PKG" || exit 1
export HOME="${HOME:-/Users/$USER}"
"$SWIFT" build -c release --product ooxml-bench > "$OUT/bench-build.log" 2>&1
echo "bench build exit=$?"
B=".build/release/ooxml-bench"
D="$(mktemp -d)"
{ "$B" gen 1000000 "$D/s1.xlsx"; "$B" gen 10000000 "$D/s10.xlsx"
for f in s1 s10; do
  for m in zip-list open-eager open-lazy workbook-eager workbook-lazy sheet-lazy rows-window rows-all save-eager save-lazy; do
    for i in 1 2 3; do "$B" run $m "$D/$f.xlsx"; done
  done
done; } > "$OUT/bench-60.log" 2>&1
echo "bench 60 dòng: $(wc -l < "$OUT/bench-60.log")"
rm -rf "$D"
if [ "${1:-}" = "--full-suite" ]; then
  echo "== full suite release (mất ~10-20 phút) =="
  "$SWIFT" test -c release -Xswiftc -enable-testing > "$OUT/full-release.log" 2>&1
  echo "suite exit=$?"
  grep -E "Executed .* tests" "$OUT/full-release.log" | tail -1
fi
echo "== LibreOffice mở 11 artifact GĐ E (nếu có soffice + OOXMLKIT_ARTIFACTS) =="
if command -v soffice >/dev/null 2>&1 && [ -n "${OOXMLKIT_ARTIFACTS:-}" ]; then
  mkdir -p "$OUT/lo"
  for f in "$OOXMLKIT_ARTIFACTS"/gđe-*; do
    [ -f "$f" ] || continue
    d="$OUT/lo/$(basename "${f%.*}")"; mkdir -p "$d"
    soffice --headless --convert-to pdf --outdir "$d" "$f" >/dev/null 2>&1
    echo "$(basename "$f") exit=$?"
  done > "$OUT/lo.log" 2>&1
  cat "$OUT/lo.log"
else
  echo "không có soffice — bỏ qua; mở bằng Word/Excel/PowerPoint thật theo checklist trong docs/ooxml/GDE-DEVICE-MEASURE.md"
fi
echo "== xong: xem $OUT =="
