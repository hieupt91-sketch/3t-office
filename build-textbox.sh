#!/bin/bash
# Build + smoke ParityCLI cho dot textbox.
# Chay trong PowerShell (khong can vao WSL truoc) bang lenh:
#   wsl bash "/mnt/e/VN OFice/build-textbox.sh"
set -e
echo "== chuan bi build script"
cp "/mnt/e/VN OFice/tools/parity/build_ooxml_cli.sh" /tmp/build_ooxml_cli.sh
tr -d '\r' < /tmp/build_ooxml_cli.sh > /tmp/build_ooxml_cli_clean.sh
file /tmp/build_ooxml_cli_clean.sh
sed -i 's|/mnt/e/VNOffice-agy-parity|/mnt/e/VN OFice|g' /tmp/build_ooxml_cli_clean.sh
echo "== build ParityCLI"
bash /tmp/build_ooxml_cli_clean.sh
echo "== smoke test"
cp "/mnt/e/VN OFice/tools/parity/smoke_cli.sh" /tmp/smoke_cli.sh
tr -d '\r' < /tmp/smoke_cli.sh > /tmp/smoke_cli_clean.sh
bash /tmp/smoke_cli_clean.sh
echo "== XONG: build + smoke ok, gio chay stage ooxml trong PowerShell"
