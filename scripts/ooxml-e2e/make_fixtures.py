"""Tạo tệp mẫu (nội dung giả) cho sheet-save.mjs: python make_fixtures.py <thư-mục>. Cần openpyxl và soffice."""
import os, pathlib, subprocess, sys

import openpyxl
from openpyxl.styles import Font,PatternFill
from openpyxl.chart import BarChart,Reference
from openpyxl.worksheet.formula import ArrayFormula
OUT = pathlib.Path(sys.argv[1]).resolve()
(OUT / "raw").mkdir(parents=True, exist_ok=True)
wb=openpyxl.Workbook(); a=wb.active; a.title="Dữ liệu"
for r in range(1,41):
    a.cell(r,1,f"Mã {41-r:02d}"); a.cell(r,2,r*10); a.cell(r,3,f"=B{r}*2"); a.cell(r,4,r/7).number_format="0.00"
    if r%3==0: a.cell(r,1).font=Font(bold=True); a.cell(r,2).fill=PatternFill("solid",fgColor="FFFF00")
a["F1"]="=SUM(B1:B40)"; a["F2"]="=IF(F1>8000,\"nhiều\",\"ít\")"; a["F3"]="=1/(B1-10)"; a["F4"]="=STDEV(B1:B3)"
a["H1"]=True
b=wb.create_sheet("Tổng hợp"); b["A1"]="='Dữ liệu'!F1+1"; b["A2"]="giữ nguyên"
c=BarChart(); c.add_data(Reference(a,min_col=2,min_row=1,max_row=10)); a.add_chart(c,"J5")
a.auto_filter.ref="A1:D40"; a.freeze_panes="B2"; a.column_dimensions["A"].width=20
wb.save(OUT / "raw" / "base.xlsx")
wb=openpyxl.Workbook(); a=wb.active; a["A1"]=1;a["A2"]=2; a["C1"]=ArrayFormula("C1:C2","=A1:A2*2"); a["D1"]="=A1+1"; wb.save(OUT / "raw" / "array.xlsx")
wb=openpyxl.Workbook(); a=wb.active; a.title="Dữ liệu"
for r in range(1,41): a.cell(r,1,f"Mã {r:02d}"); a.cell(r,2,r*10); a.cell(r,3,f"=B{r}*2").font=Font(bold=r%3==0)
a["F1"]="=SUM(B1:B40)"; b=wb.create_sheet("Tổng hợp"); b["A1"]="='Dữ liệu'!F1+1"; wb.save(OUT / "raw" / "plain.xlsx")
soffice = os.environ.get("VNOFFICE_SOFFICE_PATH") or "soffice"
if os.name == "nt" and pathlib.Path(soffice).with_suffix(".com").is_file():
    soffice = str(pathlib.Path(soffice).with_suffix(".com"))  # soffice.exe là chương trình cửa sổ, chạy từ dòng lệnh dễ treo
print("Tạo tệp mẫu bằng", soffice, flush=True)
subprocess.run([soffice, "--headless", "--norestore", "--nofirststartwizard", f"-env:UserInstallation={(OUT / 'profile').as_uri()}", "--convert-to", "xlsx", "--outdir", str(OUT), *map(str, sorted((OUT / "raw").glob("*.xlsx")))], check=True, timeout=300, stdout=subprocess.DEVNULL)
print("Xong tệp mẫu", flush=True)
