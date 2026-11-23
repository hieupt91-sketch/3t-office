#!/usr/bin/env bash
# export.sh — Xuat .ipa tu .xcarchive theo ExportOptions da chon.
# Chay OFFLINE duoc (viec UPLOAD la buoc rieng, xem upload.sh). KHONG chua bi mat.
#
# Bien moi truong / tham so:
#   DEVELOPER_DIR   : thu muc Xcode (mac dinh: xcode-select -p)
#   ARCHIVE_PATH    : .xcarchive nguon (mac dinh: ./build/VNOfficeMobile.xcarchive)
#   EXPORT_OPTIONS  : plist (mac dinh: ./ExportOptions-appstore.plist)
#                     chon mot trong: ExportOptions-appstore.plist (TestFlight),
#                     ExportOptions-development.plist, ExportOptions-adhoc.plist
#   EXPORT_PATH     : thu muc dau ra (mac dinh: ./build/export)
#
# Vi du TestFlight:
#   EXPORT_OPTIONS=./ExportOptions-appstore.plist ./export.sh
# Vi du cai thang len may (development):
#   EXPORT_OPTIONS=./ExportOptions-development.plist ./export.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

: "${DEVELOPER_DIR:=$(xcode-select -p 2>/dev/null || true)}"
: "${ARCHIVE_PATH:=$SCRIPT_DIR/build/VNOfficeMobile.xcarchive}"
: "${EXPORT_OPTIONS:=$SCRIPT_DIR/ExportOptions-appstore.plist}"
: "${EXPORT_PATH:=$SCRIPT_DIR/build/export}"

if [ -z "${DEVELOPER_DIR}" ] || [ ! -d "${DEVELOPER_DIR}" ]; then
  echo "LOI / ERROR: Khong tim thay Xcode (DEVELOPER_DIR)." >&2
  echo "  VI: Dat DEVELOPER_DIR = /Applications/Xcode.app/Contents/Developer" >&2
  echo "  EN: Set DEVELOPER_DIR to a full Xcode install." >&2
  exit 2
fi
if [ ! -d "$ARCHIVE_PATH" ]; then
  echo "LOI / ERROR: Khong thay archive: $ARCHIVE_PATH" >&2
  echo "  VI: Chay archive.sh truoc de tao .xcarchive." >&2
  echo "  EN: Run archive.sh first to produce the .xcarchive." >&2
  exit 2
fi
if [ ! -f "$EXPORT_OPTIONS" ]; then
  echo "LOI / ERROR: Khong thay ExportOptions: $EXPORT_OPTIONS" >&2
  exit 2
fi
export DEVELOPER_DIR
mkdir -p "$EXPORT_PATH"

CMD=(xcodebuild -exportArchive
  -archivePath "$ARCHIVE_PATH"
  -exportOptionsPlist "$EXPORT_OPTIONS"
  -exportPath "$EXPORT_PATH"
)
echo "DEVELOPER_DIR=$DEVELOPER_DIR"
echo "Lenh / Command:"
printf '  %q ' "${CMD[@]}"; echo
echo
"${CMD[@]}"
echo
echo "OK: .ipa trong $EXPORT_PATH"
ls -1 "$EXPORT_PATH"/*.ipa 2>/dev/null || true
