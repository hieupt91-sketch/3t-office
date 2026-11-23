#!/usr/bin/env bash
# archive.sh — Tao .xcarchive cho VNOfficeMobile (iOS, generic device).
# Chay OFFLINE duoc. KHONG chua bi mat. Doc cau hinh qua bien moi truong / tham so.
#
# Bien moi truong (co gia tri mac dinh hop ly):
#   DEVELOPER_DIR   : thu muc Xcode (mac dinh: ket qua xcode-select -p)
#   SCHEME          : scheme (mac dinh: VNOfficeMobile)
#   CONFIG          : cau hinh build (mac dinh: Release)
#   ARCHIVE_PATH    : duong dan .xcarchive dau ra (mac dinh: ./build/VNOfficeMobile.xcarchive)
#   DERIVED_DATA    : thu muc DerivedData (mac dinh: ./build/DerivedData)
#   EXTRA_ARGS      : tham so xcodebuild bo sung, vd: CODE_SIGNING_ALLOWED=NO
#                     hoac: DEVELOPMENT_TEAM=8L78RWCQ55 CODE_SIGN_STYLE=Automatic
#
# Vi du (chung minh build Release archive duoc ma khong can ky phan phoi):
#   EXTRA_ARGS="CODE_SIGNING_ALLOWED=NO" ./archive.sh
# Vi du (ky that de xuat TestFlight/dev — can chung chi + profile):
#   ./archive.sh   # dung signing tu dong cua project
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT="$SCRIPT_DIR/../VNOfficeMobile.xcodeproj"

: "${DEVELOPER_DIR:=$(xcode-select -p 2>/dev/null || true)}"
: "${SCHEME:=VNOfficeMobile}"
: "${CONFIG:=Release}"
: "${ARCHIVE_PATH:=$SCRIPT_DIR/build/VNOfficeMobile.xcarchive}"
: "${DERIVED_DATA:=$SCRIPT_DIR/build/DerivedData}"
: "${EXTRA_ARGS:=}"

if [ -z "${DEVELOPER_DIR}" ] || [ ! -d "${DEVELOPER_DIR}" ]; then
  echo "LOI / ERROR: Khong tim thay Xcode (DEVELOPER_DIR)." >&2
  echo "  VI: Hay dat DEVELOPER_DIR tro toi Xcode, vd: /Applications/Xcode.app/Contents/Developer" >&2
  echo "  EN: Set DEVELOPER_DIR to a full Xcode install (not Command Line Tools)." >&2
  exit 2
fi
export DEVELOPER_DIR

mkdir -p "$(dirname "$ARCHIVE_PATH")" "$DERIVED_DATA"

CMD=(xcodebuild archive
  -project "$PROJECT"
  -scheme "$SCHEME"
  -configuration "$CONFIG"
  -destination "generic/platform=iOS"
  -archivePath "$ARCHIVE_PATH"
  -derivedDataPath "$DERIVED_DATA"
)
# shellcheck disable=SC2206
[ -n "$EXTRA_ARGS" ] && CMD+=($EXTRA_ARGS)

echo "DEVELOPER_DIR=$DEVELOPER_DIR"
echo "Lenh / Command:"
printf '  %q ' "${CMD[@]}"; echo
echo
"${CMD[@]}"
echo
echo "OK: archive tai $ARCHIVE_PATH"
