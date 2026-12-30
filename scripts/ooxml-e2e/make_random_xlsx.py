"""Sinh tệp XLSX ngẫu nhiên cho open-fuzz.mjs, kèm JSON giá trị đúng của từng ô.

    python3 make_random_xlsx.py <hạt giống> <tệp.xlsx> <giá trị.json>
"""
import base64
import datetime
import io
import json
import random
import sys

from openpyxl import Workbook
from openpyxl.chart import BarChart, LineChart, PieChart, Reference
from openpyxl.comments import Comment
from openpyxl.drawing.image import Image
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter as letter
from openpyxl.worksheet.table import Table

PNG = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")
TEXTS = ["Hà Nội", " đầu có dấu cách", "cuối có dấu cách ", "hai  dấu  cách", "dòng 1\ndòng 2", "00123", "1/2", "TRUE", "a & b < c > d", '"nháy" \'đơn\'',
         "x" * 300, "12,5", "1.000", "-", "'", "=không phải công thức"[1:], "😀 mặt cười", "tab\tgiữa", "e10", "3E5", "2026-01-02", "10%"]
FORMATS = ["General", "0", "0.00", "#,##0", "#,##0.00", "0%", "0.00%", "@", "0.00E+00", '#,##0 "đ"']

rnd = random.Random(int(sys.argv[1]))
book = Workbook()
book.remove(book.active)
expected = {}
names = rnd.sample(["Dữ liệu", "Sheet1", "Tổng & hợp", "A'B", "Quý 1-2026", "Trang (2)", "x.y", "Ngang"], rnd.randint(1, 3))
for index, name in enumerate(names):
    ws = book.create_sheet(name)
    cells = expected[name] = {}
    top, left = rnd.choice([1, 1, 1, 3, 12]), rnd.choice([1, 1, 2, 5])
    rows, cols = rnd.randint(3, 40), rnd.randint(2, 12)
    repeat = None
    for r in range(top, top + rows):
        if rnd.random() < 0.08:
            continue  # hàng trống
        if rnd.random() < 0.15 and repeat:
            values = repeat  # hai hàng giống hệt nhau: LibreOffice gộp thành number-rows-repeated
        else:
            values = []
            while len(values) < cols:
                kind = rnd.random()
                value = (None if kind < 0.15 else rnd.randint(-5000, 5000) if kind < 0.5 else round(rnd.uniform(-1e4, 1e4), rnd.randint(1, 9)) if kind < 0.6
                         else rnd.choice(TEXTS) if kind < 0.85 else rnd.choice([True, False]) if kind < 0.9 else datetime.date(2020 + rnd.randint(0, 9), rnd.randint(1, 12), rnd.randint(1, 28)))
                values += [value] * (rnd.randint(2, 4) if rnd.random() < 0.15 else 1)
            values = values[:cols]
            repeat = values
        for offset, value in enumerate(values):
            cell = ws.cell(r, left + offset)
            if value is not None:
                cell.value = value
                if isinstance(value, str):
                    cell.data_type = "s"
                cells[cell.coordinate] = value
            if isinstance(value, (int, float)) and not isinstance(value, bool) and rnd.random() < 0.4:
                cell.number_format = rnd.choice(FORMATS)
            if rnd.random() < 0.12:
                cell.font = Font(bold=rnd.random() < 0.5, size=rnd.choice([9, 11, 14]), color="FF" + rnd.choice(["C00000", "00B050"]))
            if rnd.random() < 0.08:
                cell.fill = PatternFill("solid", fgColor="FFFFFF99")
            if rnd.random() < 0.06:
                cell.border = Border(top=Side("thin"), bottom=Side("medium"))
            if rnd.random() < 0.05:
                cell.alignment = Alignment(horizontal="center", wrap_text=True)
    spot = lambda: f"{letter(rnd.randint(left, left + cols))}{rnd.randint(top, top + rows)}"
    for _ in range(rnd.choice([0, 0, 1, 2, 3])):
        chart = rnd.choice([BarChart, LineChart, PieChart])()
        first, last = left + rnd.randint(0, cols - 1), top + rnd.randint(1, rows - 1)
        chart.add_data(Reference(ws, min_col=first, max_col=min(first + rnd.randint(0, 4), left + cols - 1), min_row=top, max_row=last), titles_from_data=rnd.random() < 0.5)
        if rnd.random() < 0.5:
            chart.set_categories(Reference(ws, min_col=left, min_row=top, max_row=last))
        chart.width, chart.height = rnd.choice([(4, 3), (12, 7)])
        ws.add_chart(chart, spot())
    for _ in range(rnd.choice([0, 0, 1, 2])):
        image = Image(io.BytesIO(PNG))
        image.width = image.height = 40
        ws.add_image(image, spot())
    for _ in range(rnd.choice([0, 0, 1, 3])):
        ws[spot()].comment = Comment("Ghi chú\nhai dòng", "Tác giả")
    for _ in range(rnd.choice([0, 0, 2])):
        cell = ws[spot()]
        if isinstance(cell.value, str):
            cell.hyperlink = "https://example.com/?a=1&b=2"
    if rnd.random() < 0.3:
        r, c = top + rows + 2, left
        ws.merge_cells(start_row=r, end_row=r + 1, start_column=c, end_column=c + 2)
        ws.cell(r, c).value = cells[ws.cell(r, c).coordinate] = "gộp"
        ws.cell(r, c + 3).value = cells[ws.cell(r, c + 3).coordinate] = 7
    if rnd.random() < 0.3:
        r, c = top + rows + 6, left
        for offset, head in enumerate(["Mã", "Số"]):
            ws.cell(r, c + offset).value = cells[ws.cell(r, c + offset).coordinate] = head
            for step in (1, 2, 3):
                ws.cell(r + step, c + offset).value = cells[ws.cell(r + step, c + offset).coordinate] = step * (offset + 1)
        ws.add_table(Table(displayName=f"Bang_{index}", ref=f"{letter(c)}{r}:{letter(c + 1)}{r + 3}"))
    for _ in range(rnd.choice([0, 0, 1, 2])):
        ws.row_dimensions[rnd.randint(top, top + rows)].hidden = True
    if rnd.random() < 0.3:
        ws.freeze_panes = ws.cell(top + 1, left + 1)
    if rnd.random() < 0.2:
        far = ws.cell(top + rows + 300, left + 60)
        far.value = cells[far.coordinate] = "xa"
book.save(sys.argv[2])
epoch = datetime.date(1899, 12, 30)
json.dump({name: {at: ((value - epoch).days if isinstance(value, datetime.date) else value) for at, value in cells.items()} for name, cells in expected.items()},
          open(sys.argv[3], "w"), ensure_ascii=False)
