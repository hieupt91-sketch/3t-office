#!/usr/bin/env python3
"""Sinh fixture blank/blank.{docx,xlsx,pptx}: gói trống cùng nội dung với `WordDocument.new()`, `Workbook.new()`, `Presentation.new()`.

Chạy: python3 -I scripts/fixtures/make_blank_fixtures.py Tests/OOXMLTestSupport/Fixtures
XML của từng phần lấy thẳng từ các mẫu trong mã Swift (không chép tay lần hai), nên chạy lại script này sau khi đổi mẫu.
Khung gói (rels, [Content_Types].xml) dựng ở đây. Đây là gói tương đương, không phải bản sao từng byte của `save()`.
"""
import os, re, sys
import xml.dom.minidom
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ooxml_common import rels, content_types, write_package

OUT = sys.argv[1] if len(sys.argv) > 1 else "Tests/OOXMLTestSupport/Fixtures"
D = os.path.join(OUT, "blank")
os.makedirs(D, exist_ok=True)
SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "Sources")
CORE = "http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties"
OFFICE = "application/vnd.openxmlformats-officedocument."


def swift(path):
    with open(os.path.join(SRC, path), encoding="utf-8") as f:
        return f.read()


NAMESPACES = dict(re.findall(r'static let (\w+) = XMLNamespace\("([^"]+)"', swift("OOXMLPackage/Namespaces.swift")))


def template(source, func, root, **values):
    """Mẫu XML có phần tử gốc `root` đầu tiên trong thân hàm `func`."""
    start = re.search(rf"static func {re.escape(func)}\(", source)
    assert start, f"không thấy hàm {func}"
    body = source[start.end():]
    end = re.search(r"\n    }\n", body)
    for text in re.findall(r'"""\n(.*?)\n\s*"""', body[:end.start()], re.S):
        text = "\n".join(line.strip() for line in text.split("\n"))
        text = re.sub(r"\\\(NS\.(\w+)\.primaryURI\)", lambda m: NAMESPACES[m.group(1)], text)
        text = re.sub(r"\\\((\w+)\)", lambda m: values.get(m.group(1), m.group(0)), text)
        if xml.dom.minidom.parseString(text.encode("utf-8")).documentElement.tagName == root:
            assert "\\(" not in text, f"{func}: còn biến Swift chưa thay trong <{root}>"
            return text
    raise AssertionError(f"{func}: không có mẫu <{root}>")


def write(name, parts, relationships):
    """parts: (tên zip, content type, xml); relationships: tên phần .rels → danh sách rels."""
    write_package(os.path.join(D, name), [
        ("[Content_Types].xml", content_types(
            [("rels", "application/vnd.openxmlformats-package.relationships+xml"), ("xml", "application/xml")],
            [("/" + n, ct) for n, ct, _ in parts]))]
        + [(n, rels(items)) for n, items in relationships.items()] + [(n, x) for n, _, x in parts])


blank = swift("OOXMLPackage/BlankDocument.swift")


def shared(theme_part, app):
    return [(theme_part, OFFICE + "theme+xml", template(blank, "themeDocument", "a:theme")),
            ("docProps/core.xml", "application/vnd.openxmlformats-package.core-properties+xml",
             template(blank, "corePropertiesDocument", "cp:coreProperties")),
            ("docProps/app.xml", OFFICE + "extended-properties+xml", app)]


def root_rels(main):
    return [("rId1", "officeDocument", main), ("rId2", CORE, "docProps/core.xml"), ("rId3", "extended-properties", "docProps/app.xml")]


src = swift("OOXMLSpreadsheet/Workbook.swift")
S = OFFICE + "spreadsheetml."
write("blank.xlsx", [
    ("xl/workbook.xml", S + "sheet.main+xml", template(src, "new", "workbook", sheetRid="rId1")),
    ("xl/worksheets/sheet1.xml", S + "worksheet+xml", template(src, "new", "worksheet")),
    ("xl/styles.xml", S + "styles+xml", template(src, "minimalStyles", "styleSheet")),
] + shared("xl/theme/theme1.xml", template(src, "minimalAppProperties", "Properties")), {
    "_rels/.rels": root_rels("xl/workbook.xml"),
    "xl/_rels/workbook.xml.rels": [("rId1", "worksheet", "worksheets/sheet1.xml"), ("rId2", "styles", "styles.xml"), ("rId3", "theme", "theme/theme1.xml")],
})

src = swift("OOXMLWord/WordDocumentModel.swift")
W = OFFICE + "wordprocessingml."
write("blank.docx", [
    ("word/document.xml", W + "document.main+xml", template(src, "new", "w:document")),
    ("word/styles.xml", W + "styles+xml", template(src, "minimalStyles", "w:styles")),
    ("word/numbering.xml", W + "numbering+xml", template(src, "new", "w:numbering")),
    ("word/fontTable.xml", W + "fontTable+xml", template(src, "minimalFontTable", "w:fonts")),
    ("word/settings.xml", W + "settings+xml", template(src, "minimalSettings", "w:settings")),
] + shared("word/theme/theme1.xml", template(src, "minimalAppProperties", "Properties")), {
    "_rels/.rels": root_rels("word/document.xml"),
    "word/_rels/document.xml.rels": [("rId1", "styles", "styles.xml"), ("rId2", "numbering", "numbering.xml"), ("rId3", "fontTable", "fontTable.xml"),
                                     ("rId4", "settings", "settings.xml"), ("rId5", "theme", "theme/theme1.xml")],
})

src = swift("OOXMLPresentation/Presentation.swift")
P = OFFICE + "presentationml."
write("blank.pptx", [
    ("ppt/presentation.xml", P + "presentation.main+xml", template(src, "new", "p:presentation", masterRid="rId1", slideRid="rId2")),
    ("ppt/slideMasters/slideMaster1.xml", P + "slideMaster+xml", template(src, "minimalSlideMaster", "p:sldMaster", layoutRid="rId1")),
    ("ppt/slideLayouts/slideLayout1.xml", P + "slideLayout+xml", template(src, "minimalSlideLayout", "p:sldLayout")),
    ("ppt/slides/slide1.xml", P + "slide+xml", template(src, "minimalSlide", "p:sld")),
    ("ppt/presProps.xml", P + "presProps+xml", template(src, "minimalPresProps", "p:presentationPr")),
    ("ppt/viewProps.xml", P + "viewProps+xml", template(src, "minimalViewProps", "p:viewPr")),
    ("ppt/tableStyles.xml", P + "tableStyles+xml", template(src, "minimalTableStyles", "a:tblStyleLst")),
] + shared("ppt/theme/theme1.xml", template(src, "minimalAppProperties", "Properties")), {
    "_rels/.rels": root_rels("ppt/presentation.xml"),
    "ppt/_rels/presentation.xml.rels": [("rId1", "slideMaster", "slideMasters/slideMaster1.xml"), ("rId2", "slide", "slides/slide1.xml"),
                                        ("rId3", "presProps", "presProps.xml"), ("rId4", "viewProps", "viewProps.xml"),
                                        ("rId5", "theme", "theme/theme1.xml"), ("rId6", "tableStyles", "tableStyles.xml")],
    "ppt/slideMasters/_rels/slideMaster1.xml.rels": [("rId1", "slideLayout", "../slideLayouts/slideLayout1.xml"), ("rId2", "theme", "../theme/theme1.xml")],
    "ppt/slideLayouts/_rels/slideLayout1.xml.rels": [("rId1", "slideMaster", "../slideMasters/slideMaster1.xml")],
    "ppt/slides/_rels/slide1.xml.rels": [("rId1", "slideLayout", "../slideLayouts/slideLayout1.xml")],
})
print("blank fixtures written to", D)
