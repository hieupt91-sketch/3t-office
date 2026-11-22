#!/bin/zsh
# Chạy test VNOfficeMobile trên một Simulator (unit + XCUITest Phase 1) và chụp ảnh thật bằng
# `xcrun simctl io <udid> screenshot` ở các điểm kiểm của XCUITest.
# Dùng (qua khóa bước nặng):
#   heavy-lock.sh claude-ios -- tests/ios/run-phase1.sh "iPhone 17" <derivedData> <thư-mục-ảnh> [log]
set -u
DEVICE="$1"; DD="$2"; SHOTS="$3"; LOG="${4:-/dev/stdout}"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
UDID="$(xcrun simctl list devices available | grep -F "    $DEVICE (" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')"
[[ -n "$UDID" ]] || { echo "Không tìm thấy simulator $DEVICE"; exit 2; }
mkdir -p "$SHOTS"
xcrun simctl boot "$UDID" 2>/dev/null; xcrun simctl bootstatus "$UDID" -b >/dev/null

# Phục vụ yêu cầu chụp ảnh của XCUITest (<bước>.req → ảnh simctl → <bước>.done).
( while true; do
    for req in "$SHOTS"/*.req(N); do
      name="${req:t:r}"
      xcrun simctl io "$UDID" screenshot --type=png "$SHOTS/$name.png" >/dev/null 2>&1
      rm -f "$req"; touch "$SHOTS/$name.done"
    done
    sleep 0.3
  done ) &
SERVER=$!
trap 'kill $SERVER 2>/dev/null' EXIT

cd "$ROOT/ports/ios/VNOfficeMobile"
TEST_RUNNER_VNO_SHOT_DIR="$SHOTS" xcodebuild test -project VNOfficeMobile.xcodeproj -scheme VNOfficeMobile \
  -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$DD" CODE_SIGNING_ALLOWED=NO > "$LOG" 2>&1
rc=$?
rm -f "$SHOTS"/*.done(N) "$SHOTS"/*.req(N)
echo "xcodebuild test rc=$rc ($DEVICE $UDID)"
exit $rc
