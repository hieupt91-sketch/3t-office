"""Tạo DOCX ngẫu nhiên và so tệp đã lưu với tệp gốc (dùng cho writer-save.mjs). Cần python-docx và Pillow.

  writer_random.py make <hạt giống> <tệp.docx>
  writer_random.py compare <gốc> <đã lưu>
"""
import difflib
import io
import random
import re
import sys
import zipfile

from docx import Document
from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_BREAK, WD_TAB_ALIGNMENT
from docx.oxml import parse_xml
from docx.oxml.ns import qn
from docx.shared import Cm, Pt, RGBColor
from lxml import etree
from PIL import Image

NS = {
    "w": "http://schemas.openxmlformats.org/wordprocessingml/2006/main",
    "wp": "http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing",
    "a": "http://schemas.openxmlformats.org/drawingml/2006/main",
    "pic": "http://schemas.openxmlformats.org/drawingml/2006/picture",
    "wps": "http://schemas.microsoft.com/office/word/2010/wordprocessingShape",
    "mc": "http://schemas.openxmlformats.org/markup-compatibility/2006",
}
XMLNS = " ".join(f'xmlns:{key}="{value}"' for key, value in NS.items())
WORDS = "công ty báo cáo số liệu quý ba tăng trưởng kế hoạch thẩm định hồ sơ đường nước".split()
EDIT = "SỬA"


def picture(rng):
    data = io.BytesIO()
    Image.new("RGB", (120, 60), tuple(rng.randrange(256) for _ in range(3))).save(data, "PNG")
    data.seek(0)
    return data


def anchor(rng, number, graphic, kind, width=1440000, height=540000):
    horizontal, vertical = rng.choice(["column", "margin", "page"]), rng.choice(["paragraph", "paragraph", "page"])
    wrap = rng.choice(["<wp:wrapNone/>", '<wp:wrapSquare wrapText="bothSides"/>'])
    return (f'<wp:anchor {XMLNS} distT="0" distB="0" distL="114300" distR="114300" simplePos="0" relativeHeight="{number}" behindDoc="0" '
            f'locked="0" layoutInCell="1" allowOverlap="1"><wp:simplePos x="0" y="0"/><wp:positionH relativeFrom="{horizontal}">'
            f'<wp:posOffset>{rng.randrange(1, 9) * 360000}</wp:posOffset></wp:positionH><wp:positionV relativeFrom="{vertical}"><wp:posOffset>'
            f'{rng.randrange(1, 5) * 180000}</wp:posOffset></wp:positionV><wp:extent cx="{width}" cy="{height}"/>'
            f'<wp:effectExtent l="0" t="0" r="0" b="0"/>{wrap}<wp:docPr id="{number}" name="{kind} {number}"/><wp:cNvGraphicFramePr/>{graphic}</wp:anchor>')


def text_box(rng, number, text):
    fill = rng.choice(["", '<a:solidFill><a:srgbClr val="FFF2CC"/></a:solidFill><a:ln w="19050"><a:solidFill><a:srgbClr val="C00000"/></a:solidFill></a:ln>'])
    content = f"<w:txbxContent><w:p><w:r><w:t>{text}</w:t></w:r></w:p></w:txbxContent>"
    drawing = "<w:drawing>" + anchor(rng, number, '<a:graphic><a:graphicData uri="http://schemas.microsoft.com/office/word/2010/wordprocessingShape">'
        '<wps:wsp><wps:cNvSpPr txBox="1"/><wps:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="1440000" cy="540000"/></a:xfrm>'
        f'<a:prstGeom prst="rect"><a:avLst/></a:prstGeom>{fill}</wps:spPr><wps:txbx>{content}</wps:txbx><wps:bodyPr/></wps:wsp></a:graphicData></a:graphic>', "Hộp") + "</w:drawing>"
    return parse_xml(f'<w:r {XMLNS} xmlns:v="urn:schemas-microsoft-com:vml"><mc:AlternateContent><mc:Choice Requires="wps">{drawing}</mc:Choice><mc:Fallback>'
                     f'<w:pict><v:rect style="width:113pt;height:42pt"><v:textbox>{content}</v:textbox></v:rect></w:pict></mc:Fallback></mc:AlternateContent></w:r>')


def char(kind):
    return f'<w:r><w:fldChar w:fldCharType="{kind}"/></w:r>'


def code(text):
    return f'<w:r><w:instrText xml:space="preserve"> {text} </w:instrText></w:r>'


def contents(headings):
    rows = []
    for index, (text, _level) in enumerate(headings):
        opening = char("begin") + code('TOC \\o "1-3" \\h \\z \\u') + char("separate") if index == 0 else ""
        rows.append(f'<w:p {XMLNS}><w:pPr><w:tabs><w:tab w:val="right" w:leader="dot" w:pos="8630"/></w:tabs></w:pPr>{opening}'
                    f'<w:hyperlink w:anchor="_Toc{index}" w:history="1"><w:r><w:t>{text}</w:t></w:r><w:r><w:tab/></w:r>{char("begin")}'
                    f'{code(f"PAGEREF _Toc{index} " + chr(92) + "h")}{char("separate")}<w:r><w:t>{index + 1}</w:t></w:r>{char("end")}</w:hyperlink></w:p>')
    rows.append(f'<w:p {XMLNS}>{char("end")}</w:p>')
    return [parse_xml(row) for row in rows]


def make(seed, target):
    rng = random.Random(seed)
    document = Document()
    number = 100

    def words(low=1, high=4):
        return " ".join(rng.choice(WORDS) for _ in range(rng.randint(low, high)))

    if rng.random() < 0.7:
        header = document.sections[0].header.paragraphs[0]
        header.paragraph_format.tab_stops.add_tab_stop(Cm(15), WD_TAB_ALIGNMENT.RIGHT)
        if rng.random() < 0.5:
            header.add_run().add_picture(picture(rng), width=Cm(2))
        header.add_run(f"{words()}\t{words()}")
    headings = []
    count = rng.randint(8, 16)
    for index in range(count):
        kind = rng.random()
        if kind < 0.18:
            text, level = f"{words(2, 3)} mục {index}", rng.randint(1, 3)
            paragraph = document.add_heading("", level)
            paragraph._p.append(parse_xml(f'<w:bookmarkStart {XMLNS} w:id="{500 + index}" w:name="_Toc{len(headings)}"/>'))
            paragraph.add_run(text)
            paragraph._p.append(parse_xml(f'<w:bookmarkEnd {XMLNS} w:id="{500 + index}"/>'))
            headings.append((text, level))
            continue
        if kind < 0.28:
            table = document.add_table(rng.randint(2, 3), rng.randint(2, 3))
            table.style = "Table Grid"
            for cell in table._cells:
                cell.text = words()
            document.add_paragraph(f"sau bảng {index}")
            continue
        if kind < 0.45:
            for item in range(rng.randint(2, 3)):
                document.add_paragraph(f"{words()} ý {index}.{item}", style=rng.choice(["List Bullet", "List Number"]))
            continue
        paragraph = document.add_paragraph()
        if rng.random() < 0.3:
            paragraph.alignment = rng.choice([WD_ALIGN_PARAGRAPH.CENTER, WD_ALIGN_PARAGRAPH.RIGHT, WD_ALIGN_PARAGRAPH.JUSTIFY])
        if rng.random() < 0.3:
            paragraph.paragraph_format.first_line_indent = Cm(1)
        for part in range(rng.randint(1, 4)):
            run = paragraph.add_run(f"{words()} {index}.{part}" + rng.choice([" ", "  ", " ", "\t"]))
            run.bold = rng.random() < 0.3 or None
            run.italic = rng.random() < 0.2 or None
            if rng.random() < 0.2:
                run.font.color.rgb = RGBColor(rng.randrange(256), 0, 128)
            if rng.random() < 0.2:
                run.font.size = Pt(rng.choice([10, 13, 14, 16]))
            chance = rng.random()
            if chance < 0.12:
                number += 1
                paragraph._p.append(text_box(rng, number, f"hộp {number} {words()}"))
            elif chance < 0.2:
                number += 1
                run = paragraph.add_run()
                run.add_picture(picture(rng), width=Cm(4), height=Cm(1.5))
                inline = run._r.find(qn("w:drawing"))[0]
                graphic = inline.find(qn("a:graphic"))
                floating = parse_xml(anchor(rng, number, "", "Ảnh"))
                floating.append(graphic)
                inline.getparent().replace(inline, floating)
            elif chance < 0.26:
                paragraph.add_run().add_picture(picture(rng), width=Cm(3))
        paragraph.add_run("hết.")
        if rng.random() < 0.08:
            document.add_paragraph().add_run().add_break(WD_BREAK.PAGE)
    document.add_paragraph("Đoạn cuối tài liệu.")
    if headings and rng.random() < 0.7:
        for row in reversed(contents(headings)):
            document.element.body.insert(0, row)
    document.save(target)


def read(path):
    package = zipfile.ZipFile(path)
    root = etree.fromstring(package.read("word/document.xml"))
    for fallback in list(root.iter(f"{{{NS['mc']}}}Fallback")):
        fallback.getparent().remove(fallback)
    tag = lambda name: f"{{{NS['w']}}}{name}"
    lines = []
    for paragraph in root.iter(tag("p")):
        if any(parent.tag == tag("txbxContent") for parent in paragraph.iterancestors()):
            continue
        text, bold = "", ""
        for run in paragraph.iter(tag("r")):
            if any(parent.tag == tag("txbxContent") for parent in run.iterancestors()):
                continue
            strong = run.find("w:rPr/w:b", NS)
            heavy = strong is not None and strong.get(tag("val"), "1") not in ("0", "false")
            for node in run:
                piece = (node.text or "") if node.tag == tag("t") else "\t" if node.tag == tag("tab") else ""
                text += piece
                bold += ("B" if heavy else ".") * len(piece)
        # Chữ gõ thêm khi thử: bỏ khỏi cả chữ lẫn dấu đậm.
        while EDIT in text:
            at = text.index(EDIT)
            text, bold = text[:at] + text[at + len(EDIT):], bold[:at] + bold[at + len(EDIT):]
        objects = []
        for drawing in paragraph.iter(f"{{{NS['wp']}}}anchor", f"{{{NS['wp']}}}inline"):
            position = [f"{node.get('relativeFrom')}={round(int(node.findtext('wp:posOffset', '0', NS)) / 36000)}"
                        for name in ("positionH", "positionV") for node in drawing.findall(f"wp:{name}", NS)]
            size = drawing.find("wp:extent", NS)
            words = "".join(node.text or "" for node in drawing.iter(tag("t"))).replace(EDIT, "")
            objects.append(" ".join([words or "ảnh", *position, str(round(int(size.get("cx")) / 72000)), str(round(int(size.get("cy")) / 72000))]))
        style = paragraph.find("w:pPr/w:pStyle", NS)
        fields = sorted(re.sub(r"\s+", " ", node.text or "").strip() for node in paragraph.iter(tag("instrText")))
        kinds = [node.get(tag("fldCharType")) for node in paragraph.iter(tag("fldChar"))]
        page_break = sum(1 for node in paragraph.iter(tag("br")) if node.get(tag("type")) == "page")
        marks = "".join(b for t, b in zip(text, bold) if not t.isspace())
        lines.append(f"{'bảng ' if any(parent.tag == tag('tbl') for parent in paragraph.iterancestors()) else ''}"
                     f"{style.get(tag('val')) if style is not None else 'Normal'} | {text!r} | {marks if 'B' in marks else ''} | {sorted(objects)} | {fields} {kinds.count('begin')} | {page_break}")
    # Trường mở mà không đóng (hoặc ngược lại) làm Word báo lỗi mục lục.
    kinds = [node.get(tag("fldCharType")) for node in root.iter(tag("fldChar"))]
    lines.append(f"trường: mở {kinds.count('begin')}, đóng {kinds.count('end')}, mục: {len(list(root.iter(tag('sectPr'))))}")
    for name in sorted(package.namelist()):
        if re.fullmatch(r"word/header\d+\.xml", name):
            part = etree.fromstring(package.read(name))
            text = "".join((node.text or "") if node.tag == tag("t") else "\t" for node in part.iter(tag("t"), tag("tab")) if node.getparent().tag != tag("tabs"))
            if text.strip():
                lines.append(f"đầu trang {text!r} ảnh {len(list(part.iter(tag('drawing'))))}")
    return lines


def compare(source, saved):
    before, after = read(source), read(saved)
    return "\n".join(line for line in difflib.unified_diff(before, after, lineterm="", n=0) if not line.startswith(("@@", "---", "+++")))


if __name__ == "__main__":
    if sys.argv[1] == "make":
        make(int(sys.argv[2]), sys.argv[3])
    else:
        sys.stdout.reconfigure(encoding="utf-8")
        print(compare(sys.argv[2], sys.argv[3]))
