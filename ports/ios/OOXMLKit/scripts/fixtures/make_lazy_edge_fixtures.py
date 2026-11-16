#!/usr/bin/env python3
"""Fixture XLSX cho các kiểu tệp thật từng làm đường mở LƯỜI thất bại (Windows báo 16/11, lan22/lan23):
  lazy-empty-sst.xlsx   — `xl/sharedStrings.xml` chỉ có `<sst …/>` tự đóng (Excel ghi vậy khi không có chuỗi chia sẻ).
  lazy-prefixed-bom.xlsx — mọi part dùng tiền tố `x:` + BOM (OpenXML SDK .NET), có chuỗi chia sẻ tiếng Việt.
Tổng hợp, tất định (không dùng dữ liệu người dùng). Dùng: python3 -I make_lazy_edge_fixtures.py <thư mục Fixtures>"""
import sys, zipfile
from pathlib import Path

NS = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
OD = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
REL = "http://schemas.openxmlformats.org/package/2006/relationships"
DECL = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
BOM = "﻿"


def build(path, prefixed, empty_sst):
    p = "x:" if prefixed else ""
    nsd = f'xmlns:x="{NS}"' if prefixed else f'xmlns="{NS}"'
    lead = BOM if prefixed else ""

    def el(name, attrs="", inner=None):
        a = f" {attrs}" if attrs else ""
        return f"<{p}{name}{a}/>" if inner is None else f"<{p}{name}{a}>{inner}</{p}{name}>"

    rows = ""
    for r in range(1, 41):
        if empty_sst:
            cells = el("c", f'r="A{r}"', el("v", "", str(r))) + el("c", f'r="B{r}"', el("v", "", str(r * 10)))
        else:
            cells = el("c", f'r="A{r}" t="s"', el("v", "", str(r % 3))) + el("c", f'r="B{r}"', el("v", "", str(r * 10)))
        rows += el("row", f'r="{r}" spans="1:2"', cells)
    wb = lead + DECL + f'<{p}workbook {nsd} xmlns:r="{OD}">' + el("sheets", "", el("sheet", 'name="Số liệu" sheetId="1" r:id="rId1"')) + f"</{p}workbook>"
    sheet = lead + DECL + f"<{p}worksheet {nsd}>" + el("dimension", 'ref="A1:B40"') + el("sheetData", "", rows) + f"</{p}worksheet>"
    if empty_sst:
        sst = DECL + f"<sst {nsd}/>"
    else:
        items = "".join(el("si", "", el("t", "", t)) for t in ("Hà Nội", "Việt Nam", "Đà Nẵng"))
        sst = lead + DECL + f'<{p}sst {nsd} count="40" uniqueCount="3">{items}</{p}sst>'
    ct = (DECL + '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
          '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
          '<Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/></Types>')
    parts = {
        "[Content_Types].xml": ct,
        "_rels/.rels": DECL + f'<Relationships xmlns="{REL}"><Relationship Id="rId1" Type="{OD}/officeDocument" Target="xl/workbook.xml"/></Relationships>',
        "xl/workbook.xml": wb,
        "xl/_rels/workbook.xml.rels": DECL + f'<Relationships xmlns="{REL}"><Relationship Id="rId1" Type="{OD}/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="{OD}/sharedStrings" Target="sharedStrings.xml"/></Relationships>',
        "xl/worksheets/sheet1.xml": sheet,
        "xl/sharedStrings.xml": sst,
    }
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for name, text in parts.items():
            info = zipfile.ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0)); info.compress_type = zipfile.ZIP_DEFLATED
            z.writestr(info, text.encode("utf-8"))


if __name__ == "__main__":
    out = Path(sys.argv[1]) / "xlsx"
    out.mkdir(parents=True, exist_ok=True)
    build(out / "lazy-empty-sst.xlsx", prefixed=False, empty_sst=True)
    build(out / "lazy-prefixed-bom.xlsx", prefixed=True, empty_sst=False)
    print("ok")
