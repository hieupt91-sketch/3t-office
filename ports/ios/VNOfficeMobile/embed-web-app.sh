#!/bin/sh
# Đóng gói UI dùng chung HIỆN TẠI của cây làm việc (index.html, apps/, adapters/, platform/, branding/) vào
# VNOfficeMobile.app/WebApp lúc build — không commit bản sao. Bỏ mã Python/tệp tạm (iOS không chạy Python).
# Tài liệu mẫu (tổng hợp, không phải dữ liệu thật) lấy từ fixture OOXMLKit vào VNOfficeMobile.app/Samples.
set -eu

repo_root="$(cd "${SRCROOT}/../../.." && pwd)"
resources="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
web_root="${resources}/WebApp"
mkdir -p "$web_root"
for item in apps adapters platform branding; do
  rsync -a --delete \
    --exclude '*.py' --exclude '*.pyc' --exclude '__pycache__/' --exclude '.DS_Store' \
    --exclude '*.ps1' --exclude 'os_services/' --exclude '*.test.js' \
    "$repo_root/$item/" "$web_root/$item/"
done
cp "$repo_root/index.html" "$web_root/index.html"
cp "${SRCROOT}/MobileWebApp.css" "$web_root/MobileWebApp.css"

fixtures="$repo_root/ports/ios/OOXMLKit/Tests/OOXMLTestSupport/Fixtures"
samples="${resources}/Samples"
mkdir -p "$samples"
cp "$fixtures/docx/rich-word.docx" "$samples/Mẫu - Báo cáo.docx"
cp "$fixtures/xlsx/rich-excel.xlsx" "$samples/Mẫu - Bảng tính.xlsx"
cp "$fixtures/pptx/rich-deck.pptx" "$samples/Mẫu - Trình chiếu.pptx"
echo "[embed-web-app] WebApp $(du -sk "$web_root" | cut -f1) KB from $repo_root"
