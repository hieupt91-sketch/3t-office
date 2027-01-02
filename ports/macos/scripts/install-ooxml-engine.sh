#!/bin/bash
set -euo pipefail

# Đưa ooxml-engine (artifact CI "ooxml-engine-macos-universal") vào gói ứng dụng tại <app-root>/bin/ooxml-engine, nơi
# platform/ooxml/engine_client.py tìm. Các cờ VNO_OOXML_ENGINE* vẫn tắt: chép engine vào không đổi hành vi của ứng dụng.
# --trial (thử nội bộ): bật thêm việc mở, lưu XLSX qua engine trong <app-root>/vnoffice-config.json, giữ các khóa khác.
#
#   install-ooxml-engine.sh --engine <tệp ooxml-engine> --app-root <thư mục có main.py> [--python <python3>] [--arch "arm64 x86_64"] [--trial]

usage() { sed -n '4,8p' "$0" >&2; exit 2; }
ENGINE="" APP_ROOT="" PYTHON="python3" ARCHES="arm64 x86_64" TRIAL=0
while [[ $# -gt 0 ]]; do
  if [[ "$1" == "--trial" ]]; then TRIAL=1; shift; continue; fi
  [[ $# -ge 2 ]] || usage
  case "$1" in
    --engine) ENGINE="$2" ;;
    --app-root) APP_ROOT="$2" ;;
    --python) PYTHON="$2" ;;
    --arch) ARCHES="$2" ;;
    *) usage ;;
  esac
  shift 2
done
[[ -n "$ENGINE" && -n "$APP_ROOT" ]] || usage
[[ -f "$ENGINE" ]] || { echo "Không thấy engine: $ENGINE" >&2; exit 2; }
[[ -f "$APP_ROOT/main.py" ]] || { echo "Thư mục ứng dụng thiếu main.py: $APP_ROOT" >&2; exit 2; }

SHA_FILE="$ENGINE.sha256"
[[ -f "$SHA_FILE" ]] || { echo "Thiếu tệp mã băm đi kèm artifact: $SHA_FILE" >&2; exit 2; }
if command -v shasum >/dev/null; then ACTUAL="$(shasum -a 256 "$ENGINE")"; else ACTUAL="$(sha256sum "$ENGINE")"; fi
if [[ "${ACTUAL%% *}" != "$(awk '{print $1; exit}' "$SHA_FILE")" ]]; then
  echo "Mã băm SHA-256 không khớp: $ENGINE" >&2
  exit 3
fi

if [[ "$(uname -s)" == "Darwin" ]]; then
  for arch in $ARCHES; do
    lipo "$ENGINE" -verify_arch "$arch" || { echo "Engine thiếu kiến trúc $arch" >&2; exit 3; }
  done
fi

DESTINATION="$APP_ROOT/bin/ooxml-engine"
[[ ! -d "$DESTINATION" ]] || { echo "Đích đang là thư mục: $DESTINATION" >&2; exit 2; }
mkdir -p "$APP_ROOT/bin"
STAGED="$(mktemp "$APP_ROOT/bin/.ooxml-engine.XXXXXX")"
trap 'rm -f "$STAGED"' EXIT
cp "$ENGINE" "$STAGED"
chmod 755 "$STAGED" # upload-artifact làm mất quyền chạy
if [[ "$(uname -s)" == "Darwin" ]]; then
  # Mã băm đã khớp với artifact của chính dự án; còn dấu này thì Gatekeeper chặn tiến trình con khi tải bằng trình duyệt.
  xattr -d com.apple.quarantine "$STAGED" 2>/dev/null || true
fi

# Thử thật trước khi thay bản đang có: engine hỏng không được vào gói.
"$PYTHON" -s "$(cd "$(dirname "$0")/../../.." && pwd -P)/scripts/ooxml_engine_smoke.py" --engine "$STAGED"
mv -f "$STAGED" "$DESTINATION"
echo "Đã đặt engine: $DESTINATION"

if [[ "$TRIAL" == 1 ]]; then
  "$PYTHON" -s - "$APP_ROOT/vnoffice-config.json" <<'PY'
import json, os, sys
path = sys.argv[1]
config = {}
if os.path.exists(path):
    with open(path, encoding="utf-8-sig") as stream:
        config = json.load(stream)
config["ooxmlEngine"] = {"open": True, "save": True}
with open(path + ".tmp", "w", encoding="utf-8") as stream:
    json.dump(config, stream, ensure_ascii=False, indent=2)
os.replace(path + ".tmp", path)
PY
  echo "Đã bật mở, lưu XLSX qua engine: $APP_ROOT/vnoffice-config.json"
fi
