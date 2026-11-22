#!/usr/bin/env python3
"""Dung so thu 9 ham cho Muse (#11): CHI CO <f>, KHONG CO <v> — tu sinh, khong dung tep khach.

Muse xin (18/11, #11): "Windows gui kem so thu 9 ham (tu sinh, khong phai tep khach)".
9 ham la dung danh sach khach dung that: VLOOKUP, SUM, TEXT, TRIM, SUMIF, NA, TODAY,
LEFT, RIGHT. openpyxl ghi cong thuc KHONG kem gia tri dem — dung hinh dang cua tep do
cong cu khac sinh ra (truong hop lan23), la cai engine hien tra ve RONG.

Co ca "chuoi phu thuoc ma moi o deu thieu <v>" (truong hop te nhat Muse neu).
Kem tep JSON gia tri MONG DOI de lam fixture, tinh bang tay — khong lay tu Excel.
"""
import json
import sys
import zipfile
from pathlib import Path

from openpyxl import Workbook

out = Path(sys.argv[1])
wb = Workbook()
ws = wb.active
ws.title = "DuLieu"

# Bang tra cho VLOOKUP / SUMIF — so lieu tu dat, khong lien quan tep khach.
ws.append(["Ma", "Ten", "SoLuong", "DonGia"])
rows = [("A01", "  Gao   tam  ", 10, 250), ("A02", "Duong", 4, 120),
        ("A03", "Muoi", 7, 30), ("A01", "Gao them", 5, 250)]
for r in rows:
    ws.append(list(r))

kq = wb.create_sheet("KetQua")
mong_doi = {}

def f(cell, formula, expected, note):
    kq[cell] = formula
    mong_doi[cell] = {"formula": formula, "expected": expected, "note": note}

f("A1", "=VLOOKUP(\"A02\",DuLieu!A2:D5,4,FALSE)", 120, "VLOOKUP khop chinh xac")
f("A2", "=SUM(DuLieu!C2:C5)", 26, "SUM")
f("A3", "=TEXT(1234567.891,\"#,##0.00\")", "1,234,567.89", "TEXT dinh dang so")
f("A4", "=TRIM(DuLieu!B2)", "Gao tam", "TRIM gop khoang trang giua va bo hai dau")
f("A5", "=SUMIF(DuLieu!A2:A5,\"A01\",DuLieu!C2:C5)", 15, "SUMIF theo ma")
f("A6", "=NA()", "#N/A", "NA tra loi #N/A")
f("A7", "=TODAY()", "<ngay chay>", "TODAY: chi kiem kieu so ngay, khong kiem gia tri")
f("A8", "=LEFT(\"VNOffice\",2)", "VN", "LEFT")
f("A9", "=RIGHT(\"VNOffice\",6)", "Office", "RIGHT")
# Chuoi phu thuoc: MOI o deu thieu <v>, o sau dua vao o truoc.
f("B1", "=SUMIF(DuLieu!A2:A5,\"A01\",DuLieu!C2:C5)*2", 30, "chuoi buoc 1")
f("B2", "=B1+VLOOKUP(\"A03\",DuLieu!A2:D5,3,FALSE)", 37, "chuoi buoc 2 (phu thuoc B1)")
f("B3", "=LEFT(TEXT(B2*1000,\"#,##0\"),2)", "37", "chuoi buoc 3 (phu thuoc B2)")

wb.save(out)

# Tu kiem: KHONG o cong thuc nao co <v> (dung hinh dang ta muon).
with zipfile.ZipFile(out) as z:
    sheet2 = z.read("xl/worksheets/sheet2.xml").decode("utf-8")
co_v = sheet2.count("<v>")
print(f"da ghi {out} | {len(mong_doi)} o cong thuc | so the <v> trong sheet KetQua: {co_v}")
Path(str(out) + ".expected.json").write_text(json.dumps(mong_doi, ensure_ascii=False, indent=2), encoding="utf-8")
print(f"da ghi {out}.expected.json")
