#!/bin/zsh
# EDIT-ORACLE-2811 — harness tái lập: build engine, sinh fixture, chạy oracle (round-trip + cấu trúc + LibreOffice).
# Dùng:  tests/ios/edit-oracle/run.sh [<scratch-dir>]
# Biến môi trường:
#   VNOFFICE_SOFFICE_PATH  đường dẫn soffice của LibreOffice pilot (bỏ qua -> không chạy LibreOffice)
set -eu
HERE="${0:A:h}"
PKG="$HERE/../../../ports/ios/OOXMLKit"
SCRATCH="${1:-${TMPDIR:-/tmp}/edit-oracle-2811}"
mkdir -p "$SCRATCH"
ENGINE="$SCRATCH/build/release/ooxml-engine"

echo "== Build engine (release) =="
env DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}" \
    swift build -c release --product ooxml-engine --package-path "$PKG" --scratch-path "$SCRATCH/build"

echo "== Sinh fixture tổng hợp =="
python3 -I "$HERE/make_oracle_fixtures.py" "$HERE/fixtures"

echo "== Chạy oracle =="
LO_FLAG=()
[[ -z "${VNOFFICE_SOFFICE_PATH:-}" ]] && LO_FLAG=(--no-libreoffice)
python3 -I "$HERE/edit_oracle.py" --engine "$ENGINE" --fixtures "$HERE/fixtures" --out "$SCRATCH/out" "${LO_FLAG[@]}"

echo "== Dọn build (đĩa chật) =="
rm -rf "$SCRATCH/build"
echo "Kết quả: $SCRATCH/out/results.json"
