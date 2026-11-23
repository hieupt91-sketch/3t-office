#!/usr/bin/env bash
# upload.sh — Day .ipa len App Store Connect / TestFlight.
# BUOC NAY CAN MANG. KHONG chua bi mat trong ma nguon: doc khoa API tu bien moi truong.
# iOS KHONG dung notarytool (notarytool chi cho app macOS). Dung mot trong:
#   (a) xcrun altool --upload-app   (mac dinh o day) voi khoa App Store Connect API, hoac
#   (b) ung dung Transporter (GUI) — xem HANDOFF.
#
# Bien moi truong bat buoc (khoa App Store Connect API .p8 — TUYET DOI KHONG commit):
#   ASC_API_KEY_ID      : Key ID (vd ABC123DEF4)
#   ASC_API_ISSUER_ID   : Issuer ID (UUID)
#   ASC_API_KEY_PATH    : duong dan toi tep AuthKey_<KeyID>.p8 (ngoai repo)
# Tham so / bien:
#   IPA_PATH            : .ipa can day (mac dinh: ./build/export/VNOfficeMobile.ipa)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
: "${IPA_PATH:=$SCRIPT_DIR/build/export/VNOfficeMobile.ipa}"
: "${DEVELOPER_DIR:=$(xcode-select -p 2>/dev/null || true)}"

missing=0
for v in ASC_API_KEY_ID ASC_API_ISSUER_ID ASC_API_KEY_PATH; do
  if [ -z "${!v:-}" ]; then
    echo "LOI / ERROR: thieu bien moi truong $v" >&2
    missing=1
  fi
done
if [ "$missing" -ne 0 ]; then
  cat >&2 <<'MSG'
  VI: Can khoa App Store Connect API de day len TestFlight. Hay dat:
      export ASC_API_KEY_ID=<Key ID>
      export ASC_API_ISSUER_ID=<Issuer ID>
      export ASC_API_KEY_PATH=/duong/dan/AuthKey_<KeyID>.p8   (DE NGOAI repo, KHONG commit)
      (Hoac day thu cong bang ung dung Transporter — xem docs/ios/HANDOFF-IOS-RELEASE-2311.md)
  EN: App Store Connect API key required to upload to TestFlight. Set the three env vars
      above (keep the .p8 OUTSIDE the repo; never commit it), or use the Transporter app.
MSG
  exit 2
fi
if [ ! -f "$ASC_API_KEY_PATH" ]; then
  echo "LOI / ERROR: khong thay tep khoa .p8: $ASC_API_KEY_PATH" >&2
  exit 2
fi
if [ ! -f "$IPA_PATH" ]; then
  echo "LOI / ERROR: khong thay .ipa: $IPA_PATH (chay export.sh truoc)" >&2
  exit 2
fi
export DEVELOPER_DIR
# altool doc khoa .p8 tu thu muc ./private_keys hoac qua --apiKey + --apiIssuer.
# Dung API key dir chuan de altool tim AuthKey_<KeyID>.p8:
KEYDIR="$(cd "$(dirname "$ASC_API_KEY_PATH")" && pwd)"

CMD=(xcrun altool --upload-app
  -f "$IPA_PATH"
  -t ios
  --apiKey "$ASC_API_KEY_ID"
  --apiIssuer "$ASC_API_ISSUER_ID")

echo "Lenh / Command (API_PRIVATE_KEYS_DIR an khoa .p8, khong in ra):"
printf '  API_PRIVATE_KEYS_DIR=%q ' "$KEYDIR"; printf '%q ' "${CMD[@]}"; echo
echo
API_PRIVATE_KEYS_DIR="$KEYDIR" "${CMD[@]}"
echo
echo "OK: da gui len App Store Connect. Theo doi tren TestFlight."
