"""Tệp PPTX ngẫu nhiên và phép so nội dung cho slides-save.mjs.

  python3 slides_random.py make <hạt giống> <tệp>
  python3 slides_random.py compare <tệp gốc> <tệp đã lưu> [--moved] [--first-slide-last]
"""
import base64
import io
import random
import sys

from pptx import Presentation
from pptx.chart.data import CategoryChartData
from pptx.dml.color import RGBColor
from pptx.enum.chart import XL_CHART_TYPE
from pptx.enum.shapes import MSO_SHAPE
from pptx.util import Cm, Pt

PNG = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
)
WORDS = ["Hà Nội", "công văn", "số 12/QĐ", "a & b < c", "“ngoặc kép”", "dấu  cách đôi", "kết thúc.", "😀", "1.234,56", " đầu", "cuối "]
SHAPES = [MSO_SHAPE.RECTANGLE, MSO_SHAPE.OVAL, MSO_SHAPE.RIGHT_ARROW, MSO_SHAPE.ROUNDED_RECTANGLE, MSO_SHAPE.CHEVRON]


def make(seed, path):
    rnd = random.Random(seed)
    deck = Presentation()

    def fill(frame):
        for index in range(rnd.randint(1, 4)):
            para = frame.paragraphs[0] if index == 0 else frame.add_paragraph()
            if rnd.random() < 0.3:
                para.level = rnd.randint(0, 2)
            for _ in range(rnd.randint(0, 3)):
                run = para.add_run()
                run.text = rnd.choice(WORDS)
                if rnd.random() < 0.25:
                    run.font.bold = True
                if rnd.random() < 0.2:
                    run.font.italic = True
                if rnd.random() < 0.2:
                    run.font.size = Pt(rnd.choice([12, 18, 28]))
                if rnd.random() < 0.2:
                    run.font.color.rgb = RGBColor(192, 0, 0)

    def box():
        return Cm(rnd.uniform(0, 15)), Cm(rnd.uniform(0, 12)), Cm(rnd.uniform(3, 9)), Cm(rnd.uniform(2, 6))

    for _ in range(rnd.randint(2, 6)):
        slide = deck.slides.add_slide(deck.slide_layouts[rnd.choice([0, 1, 3, 5, 6])])
        for holder in slide.placeholders:
            if holder.has_text_frame and rnd.random() < 0.85:
                fill(holder.text_frame)
        for _ in range(rnd.randint(0, 3)):
            kind = rnd.random()
            if kind < 0.3:
                fill(slide.shapes.add_textbox(*box()).text_frame)
            elif kind < 0.55:
                shape = slide.shapes.add_shape(rnd.choice(SHAPES), *box())
                fill(shape.text_frame)
                if rnd.random() < 0.3:
                    shape.rotation = 30
            elif kind < 0.7:
                slide.shapes.add_picture(io.BytesIO(PNG), *box())
            elif kind < 0.85:
                table = slide.shapes.add_table(rnd.randint(1, 4), rnd.randint(1, 4), *box()).table
                for row in table.rows:
                    for cell in row.cells:
                        cell.text = rnd.choice(WORDS)
            else:
                data = CategoryChartData()
                data.categories = ["A", "B", "C"]
                data.add_series("S1", [1, 2, 3])
                data.add_series("S2", [3, 2, 1])
                slide.shapes.add_chart(XL_CHART_TYPE.COLUMN_CLUSTERED, *box(), data)
        if rnd.random() < 0.3:
            slide.notes_slide.notes_text_frame.text = "Ghi chú  người nói\n\nđoạn sau dòng trống"
    deck.save(path)


def _run(run):
    color = run.font.color
    return (
        run.text, run.font.bold, run.font.italic, run.font.size and run.font.size.pt,
        str(color.rgb) if color and color.type == 1 else None,
    )


def _content(shape):
    if shape.has_text_frame:
        return [(p.level, [_run(r) for r in p.runs], p.text) for p in shape.text_frame.paragraphs]
    if shape.has_table:
        return [[cell.text for cell in row.cells] for row in shape.table.rows]
    if shape.has_chart:
        return [(s.name, list(s.values)) for s in shape.chart.plots[0].series]
    return None


def read(path):
    slides = []
    for slide in Presentation(path).slides:
        notes = slide.notes_slide.notes_text_frame.text if slide.has_notes_slide else ""
        shapes = [
            (s.name, str(s.shape_type), (s.left, s.top, s.width, s.height), getattr(s, "rotation", 0), _content(s))
            for s in slide.shapes
        ]
        slides.append((slide.slide_layout.name, notes, shapes))
    return slides


def compare(before, after, moved, rotated):
    left, right = read(before), read(after)
    if rotated:
        left = left[-1:] + left[:-1]
    if len(left) != len(right):
        return [f"số slide {len(left)} -> {len(right)}"]
    problems = []
    for number, (a, b) in enumerate(zip(left, right), start=1):
        if a[0] != b[0]:
            problems.append(f"slide {number}: bố cục {a[0]} -> {b[0]}")
        if a[1] != b[1]:
            problems.append(f"slide {number}: ghi chú {a[1]!r} -> {b[1]!r}")
        # bài "thêm hình" có thêm một hình ở cuối
        if len(b[2]) not in (len(a[2]), len(a[2]) + 1):
            problems.append(f"slide {number}: số hình {len(a[2])} -> {len(b[2])}")
            continue
        for x, y in zip(a[2], b[2]):
            for index, label in enumerate(("tên", "loại", "vị trí", "góc xoay", "nội dung")):
                if index == 2 and moved:
                    # kéo ngang 4 px = 38100 EMU; đọc qua LibreOffice được phép lệch dưới 0,01 inch
                    if any(abs(v - u - d) > 9000 for u, v, d in zip(x[2], y[2], (38100, 0, 0, 0))):
                        problems.append(f"slide {number}: {x[0]} vị trí {x[2]} -> {y[2]}")
                elif x[index] != y[index]:
                    problems.append(f"slide {number}: {x[0]} {label} {x[index]!r} -> {y[index]!r}")
    return problems


if __name__ == "__main__":
    if sys.argv[1] == "make":
        make(int(sys.argv[2]), sys.argv[3])
    else:
        found = compare(sys.argv[2], sys.argv[3], "--moved" in sys.argv, "--first-slide-last" in sys.argv)
        sys.stdout.buffer.write(("\n".join(found[:5])).encode("utf-8"))
