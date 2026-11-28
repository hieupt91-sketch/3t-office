#!/usr/bin/env python3
"""Sinh fixture tổng hợp (synthetic) cho EDIT-ORACLE-2811 — chỉ thư viện chuẩn Python.

Tái dùng tiện ích viết XML OOXML sẵn có của OOXMLKit
(`ports/ios/OOXMLKit/scripts/fixtures/ooxml_common.py`) — không copy-paste, import thẳng.

Tạo 3 tệp với NỘI DUNG BIẾT TRƯỚC để oracle khẳng định round-trip chính xác:
  - oracle-sheet.xlsx : 1 sheet "DuLieu", ô biết trước, styles có 1 xf đậm ở index 1
  - oracle-word.docx  : thân có 4 đoạn + 1 bảng + header mặc định, styles Heading1/2/Normal
  - oracle-deck.pptx  : 2 slide (title/body) + ghi chú slide 1, đủ master/layout/theme

Chạy:  python3 make_oracle_fixtures.py <thư-mục-đích>
"""
import os
import sys

# Tái dùng helper OOXML của OOXMLKit (reuse-before-rewrite theo AGENTS.md).
_HERE = os.path.dirname(os.path.abspath(__file__))
_FIXLIB = os.path.normpath(os.path.join(_HERE, "..", "..", "..", "ports", "ios", "OOXMLKit", "scripts", "fixtures"))
sys.path.insert(0, _FIXLIB)
from ooxml_common import (  # noqa: E402
    DECL, R_NS, content_types, rels, write_package, core_props, png, theme_from,
)

S = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
P = "http://schemas.openxmlformats.org/presentationml/2006/main"
A = "http://schemas.openxmlformats.org/drawingml/2006/main"
SCT = "application/vnd.openxmlformats-officedocument.spreadsheetml."
WCT = "application/vnd.openxmlformats-officedocument.wordprocessingml."
PCT = "application/vnd.openxmlformats-officedocument.presentationml."


# ---------------------------------------------------------------- XLSX
def make_xlsx(path, sample_for_theme):
    strings = ["Mã hàng", "Tên", "SL", "Giấy A4", "Bút bi"]
    sst = (DECL + f'<sst xmlns="{S}" count="{len(strings)}" uniqueCount="{len(strings)}">'
           + "".join(f"<si><t>{s}</t></si>" for s in strings) + "</sst>")
    # cellXfs[0] = mặc định; cellXfs[1] = ĐẬM (fontId=1) -> dùng cho phép thử styleIndex đậm.
    styles = (DECL + f'<styleSheet xmlns="{S}">'
              '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font>'
              '<font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
              '<fills count="1"><fill><patternFill patternType="none"/></fill></fills>'
              '<borders count="1"><border/></borders>'
              '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
              '<cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
              '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/></cellXfs>'
              '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
              '</styleSheet>')

    def c(ref, t=None, v=None, s=None):
        sa = f' s="{s}"' if s is not None else ""
        ta = f' t="{t}"' if t else ""
        inner = f"<v>{v}</v>" if v is not None else ""
        return f'<c r="{ref}"{sa}{ta}>{inner}</c>'

    rows = [
        (1, [c("A1", "s", 0, 1), c("B1", "s", 1, 1), c("C1", "s", 2, 1)]),
        (2, [c("A2", None, 1), c("B2", "s", 3), c("C2", None, 500)]),
        (3, [c("A3", None, 2), c("B3", "s", 4), c("C3", None, 200)]),
    ]
    sheet = (DECL + f'<worksheet xmlns="{S}" xmlns:r="{R_NS}"><dimension ref="A1:C3"/>'
             '<sheetViews><sheetView workbookViewId="0"/></sheetViews>'
             '<sheetFormatPr defaultRowHeight="15"/><sheetData>'
             + "".join(f'<row r="{r}">' + "".join(cs) + "</row>" for r, cs in rows)
             + "</sheetData><pageMargins left=\"0.7\" right=\"0.7\" top=\"0.75\" bottom=\"0.75\" header=\"0.3\" footer=\"0.3\"/></worksheet>")
    workbook = (DECL + f'<workbook xmlns="{S}" xmlns:r="{R_NS}"><sheets>'
                '<sheet name="DuLieu" sheetId="1" r:id="rId1"/></sheets></workbook>')
    wb_rels = rels([("rId1", "worksheet", "worksheets/sheet1.xml"),
                    ("rId2", "styles", "styles.xml"),
                    ("rId3", "sharedStrings", "sharedStrings.xml")])
    parts = [
        ("[Content_Types].xml", content_types(
            [("rels", "application/vnd.openxmlformats-package.relationships+xml"), ("xml", "application/xml")],
            [("/xl/workbook.xml", SCT + "sheet.main+xml"),
             ("/xl/worksheets/sheet1.xml", SCT + "worksheet+xml"),
             ("/xl/styles.xml", SCT + "styles+xml"),
             ("/xl/sharedStrings.xml", SCT + "sharedStrings+xml"),
             ("/docProps/core.xml", "application/vnd.openxmlformats-package.core-properties+xml")])),
        ("_rels/.rels", rels([("rId1", "officeDocument", "xl/workbook.xml"),
                              ("rId2", "http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties", "docProps/core.xml")])),
        ("xl/workbook.xml", workbook), ("xl/_rels/workbook.xml.rels", wb_rels),
        ("xl/worksheets/sheet1.xml", sheet), ("xl/styles.xml", styles), ("xl/sharedStrings.xml", sst),
        ("docProps/core.xml", core_props("Oracle Sheet 2811")),
    ]
    write_package(path, parts)


# ---------------------------------------------------------------- DOCX
def make_docx(path):
    def p(text, style=None):
        ppr = f'<w:pPr><w:pStyle w:val="{style}"/></w:pPr>' if style else ""
        run = f'<w:r><w:t xml:space="preserve">{text}</w:t></w:r>' if text else ""
        return f"<w:p>{ppr}{run}</w:p>"

    def cell(text):
        return (f'<w:tc><w:tcPr><w:tcW w:w="2500" w:type="dxa"/></w:tcPr>'
                f'<w:p><w:r><w:t xml:space="preserve">{text}</w:t></w:r></w:p></w:tc>')

    def tr(cells):
        return "<w:tr>" + "".join(cell(c) for c in cells) + "</w:tr>"

    table = ('<w:tbl><w:tblPr><w:tblStyle w:val="TableGrid"/><w:tblW w:w="5000" w:type="dxa"/></w:tblPr>'
             '<w:tblGrid><w:gridCol w:w="2500"/><w:gridCol w:w="2500"/></w:tblGrid>'
             + tr(["Chỉ tiêu", "Giá trị"]) + tr(["Doanh thu", "14 tỷ"]) + "</w:tbl>")
    sectpr = ('<w:sectPr><w:headerReference w:type="default" r:id="rId4"/>'
              '<w:pgSz w:w="11906" w:h="16838"/>'
              '<w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="708" w:footer="708" w:gutter="0"/></w:sectPr>')
    body = (p("BÁO CÁO KINH DOANH", "Heading1")
            + p("Kính gửi Ban Giám đốc công ty.")
            + p("Doanh thu quý 4 tăng trưởng tốt.")
            + p("Trân trọng.")
            + table + sectpr)
    document = (DECL + f'<w:document xmlns:w="{W}" xmlns:r="{R_NS}"><w:body>{body}</w:body></w:document>')
    styles = (DECL + f'<w:styles xmlns:w="{W}">'
              '<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/><w:sz w:val="22"/></w:rPr></w:rPrDefault>'
              '<w:pPrDefault/></w:docDefaults>'
              '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>'
              '<w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="heading 1"/><w:basedOn w:val="Normal"/>'
              '<w:pPr><w:outlineLvl w:val="0"/></w:pPr><w:rPr><w:b/><w:sz w:val="32"/></w:rPr></w:style>'
              '<w:style w:type="paragraph" w:styleId="Heading2"><w:name w:val="heading 2"/><w:basedOn w:val="Normal"/>'
              '<w:pPr><w:outlineLvl w:val="1"/></w:pPr><w:rPr><w:b/><w:sz w:val="26"/></w:rPr></w:style>'
              '<w:style w:type="table" w:styleId="TableGrid"><w:name w:val="Table Grid"/><w:tblPr>'
              '<w:tblBorders><w:top w:val="single" w:sz="4" w:space="0" w:color="auto"/>'
              '<w:left w:val="single" w:sz="4" w:space="0" w:color="auto"/>'
              '<w:bottom w:val="single" w:sz="4" w:space="0" w:color="auto"/>'
              '<w:right w:val="single" w:sz="4" w:space="0" w:color="auto"/>'
              '<w:insideH w:val="single" w:sz="4" w:space="0" w:color="auto"/>'
              '<w:insideV w:val="single" w:sz="4" w:space="0" w:color="auto"/></w:tblBorders></w:tblPr></w:style>'
              '</w:styles>')
    header = (DECL + f'<w:hdr xmlns:w="{W}" xmlns:r="{R_NS}">'
              '<w:p><w:r><w:t xml:space="preserve">Tài liệu nội bộ 3T</w:t></w:r></w:p></w:hdr>')
    doc_rels = rels([("rId1", "styles", "styles.xml"), ("rId4", "header", "header1.xml")])
    parts = [
        ("[Content_Types].xml", content_types(
            [("rels", "application/vnd.openxmlformats-package.relationships+xml"), ("xml", "application/xml")],
            [("/word/document.xml", WCT + "document.main+xml"),
             ("/word/styles.xml", WCT + "styles+xml"),
             ("/word/header1.xml", WCT + "header+xml"),
             ("/docProps/core.xml", "application/vnd.openxmlformats-package.core-properties+xml")])),
        ("_rels/.rels", rels([("rId1", "officeDocument", "word/document.xml"),
                              ("rId2", "http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties", "docProps/core.xml")])),
        ("word/document.xml", document), ("word/_rels/document.xml.rels", doc_rels),
        ("word/styles.xml", styles), ("word/header1.xml", header),
        ("docProps/core.xml", core_props("Oracle Word 2811")),
    ]
    write_package(path, parts)


# ---------------------------------------------------------------- PPTX
def make_pptx(path, sample_for_theme):
    THEME = theme_from(sample_for_theme)
    NS = f'xmlns:a="{A}" xmlns:r="{R_NS}" xmlns:p="{P}"'

    def grp_root():
        return ('<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
                '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/>'
                '<a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>')

    def sp(id_, name, ph, text):
        phx = f'<p:ph type="{ph}"/>' if ph in ("title", "ctrTitle", "subTitle") else (f'<p:ph idx="{ph}"/>' if ph else "")
        locks = '<a:spLocks noGrp="1"/>' if ph else ""
        return (f'<p:sp><p:nvSpPr><p:cNvPr id="{id_}" name="{name}"/><p:cNvSpPr>{locks}</p:cNvSpPr>'
                f'<p:nvPr>{phx}</p:nvPr></p:nvSpPr><p:spPr/><p:txBody><a:bodyPr/><a:lstStyle/>'
                f'<a:p><a:r><a:rPr lang="vi-VN" dirty="0"/><a:t>{text}</a:t></a:r></a:p></p:txBody></p:sp>')

    master = (DECL + f'<p:sldMaster {NS}><p:cSld><p:bg><p:bgRef idx="1001"><a:schemeClr val="bg1"/></p:bgRef></p:bg>'
              f'<p:spTree>{grp_root()}' + sp(2, "Title Placeholder 1", "title", "Tiêu đề mẫu") + '</p:spTree></p:cSld>'
              '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" '
              'accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>'
              '<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/><p:sldLayoutId id="2147483650" r:id="rId2"/></p:sldLayoutIdLst>'
              '<p:txStyles><p:titleStyle><a:lvl1pPr><a:defRPr sz="4400"/></a:lvl1pPr></p:titleStyle>'
              '<p:bodyStyle><a:lvl1pPr><a:defRPr sz="2800"/></a:lvl1pPr></p:bodyStyle><p:otherStyle/></p:txStyles></p:sldMaster>')

    def layout(name, typ, shapes):
        return (DECL + f'<p:sldLayout {NS} type="{typ}" preserve="1"><p:cSld name="{name}"><p:spTree>{grp_root()}{shapes}</p:spTree>'
                '</p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>')

    layout1 = layout("Title Slide", "title", sp(2, "Title 1", "ctrTitle", "Tiêu đề") + sp(3, "Subtitle 2", "subTitle", "Phụ đề"))
    layout2 = layout("Title and Content", "obj", sp(2, "Title 1", "title", "Tiêu đề") + sp(3, "Content Placeholder 2", "1", "Nội dung"))

    slide1 = (DECL + f'<p:sld {NS}><p:cSld><p:spTree>{grp_root()}'
              + sp(2, "Tiêu đề 1", "ctrTitle", "Kế hoạch kinh doanh 2027")
              + sp(3, "Phụ đề 2", "subTitle", "Công ty TNHH 3T")
              + '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>')
    slide1_rels = rels([("rId1", "slideLayout", "../slideLayouts/slideLayout1.xml"),
                        ("rId2", "notesSlide", "../notesSlides/notesSlide1.xml")])
    slide2 = (DECL + f'<p:sld {NS}><p:cSld><p:spTree>{grp_root()}'
              + sp(2, "Tiêu đề 1", "title", "Mục tiêu năm 2027")
              + sp(3, "Nội dung 2", "1", "Tăng trưởng doanh thu 20%")
              + '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>')
    slide2_rels = rels([("rId1", "slideLayout", "../slideLayouts/slideLayout2.xml")])

    notes_master = (DECL + f'<p:notesMaster {NS}><p:cSld><p:bg><p:bgRef idx="1001"><a:schemeClr val="bg1"/></p:bgRef></p:bg>'
                    f'<p:spTree>{grp_root()}'
                    '<p:sp><p:nvSpPr><p:cNvPr id="3" name="Notes Placeholder 2"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr>'
                    '<p:nvPr><p:ph type="body" sz="quarter" idx="3"/></p:nvPr></p:nvSpPr><p:spPr/>'
                    '<p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:rPr lang="vi-VN"/><a:t>Ghi chú mẫu</a:t></a:r></a:p></p:txBody></p:sp>'
                    '</p:spTree></p:cSld>'
                    '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" '
                    'accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>'
                    '<p:notesStyle><a:lvl1pPr marL="0" algn="l"><a:defRPr sz="1200"/></a:lvl1pPr></p:notesStyle></p:notesMaster>')
    notes1 = (DECL + f'<p:notes {NS}><p:cSld><p:spTree>{grp_root()}'
              '<p:sp><p:nvSpPr><p:cNvPr id="3" name="Notes Placeholder 2"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr>'
              '<p:nvPr><p:ph type="body" idx="1"/></p:nvPr></p:nvSpPr><p:spPr/>'
              '<p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:rPr lang="vi-VN" dirty="0"/>'
              '<a:t>Ghi chú mở đầu cho diễn giả.</a:t></a:r></a:p></p:txBody></p:sp>'
              '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:notes>')
    notes1_rels = rels([("rId1", "notesMaster", "../notesMasters/notesMaster1.xml"), ("rId2", "slide", "../slides/slide1.xml")])

    presentation = (DECL + f'<p:presentation {NS} saveSubsetFonts="1">'
                    '<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>'
                    '<p:notesMasterIdLst><p:notesMasterId r:id="rId4"/></p:notesMasterIdLst>'
                    '<p:sldIdLst><p:sldId id="256" r:id="rId2"/><p:sldId id="257" r:id="rId3"/></p:sldIdLst>'
                    '<p:sldSz cx="12192000" cy="6858000"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>')
    pres_rels = rels([("rId1", "slideMaster", "slideMasters/slideMaster1.xml"),
                      ("rId2", "slide", "slides/slide1.xml"), ("rId3", "slide", "slides/slide2.xml"),
                      ("rId4", "notesMaster", "notesMasters/notesMaster1.xml"), ("rId5", "theme", "theme/theme1.xml")])
    app = (DECL + '<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties" '
           'xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes">'
           '<Application>Microsoft Office PowerPoint</Application><Slides>2</Slides><Notes>1</Notes><AppVersion>16.0000</AppVersion></Properties>')
    parts = [
        ("[Content_Types].xml", content_types(
            [("png", "image/png"), ("rels", "application/vnd.openxmlformats-package.relationships+xml"), ("xml", "application/xml")],
            [("/ppt/presentation.xml", PCT + "presentation.main+xml"),
             ("/ppt/slideMasters/slideMaster1.xml", PCT + "slideMaster+xml"),
             ("/ppt/slides/slide1.xml", PCT + "slide+xml"), ("/ppt/slides/slide2.xml", PCT + "slide+xml"),
             ("/ppt/notesMasters/notesMaster1.xml", PCT + "notesMaster+xml"),
             ("/ppt/notesSlides/notesSlide1.xml", PCT + "notesSlide+xml"),
             ("/ppt/theme/theme1.xml", "application/vnd.openxmlformats-officedocument.theme+xml"),
             ("/ppt/theme/theme2.xml", "application/vnd.openxmlformats-officedocument.theme+xml"),
             ("/ppt/slideLayouts/slideLayout1.xml", PCT + "slideLayout+xml"),
             ("/ppt/slideLayouts/slideLayout2.xml", PCT + "slideLayout+xml"),
             ("/docProps/core.xml", "application/vnd.openxmlformats-package.core-properties+xml"),
             ("/docProps/app.xml", "application/vnd.openxmlformats-officedocument.extended-properties+xml")])),
        ("_rels/.rels", rels([("rId3", "extended-properties", "docProps/app.xml"),
                              ("rId2", "http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties", "docProps/core.xml"),
                              ("rId1", "officeDocument", "ppt/presentation.xml")])),
        ("ppt/presentation.xml", presentation), ("ppt/_rels/presentation.xml.rels", pres_rels),
        ("ppt/slideMasters/slideMaster1.xml", master),
        ("ppt/slideMasters/_rels/slideMaster1.xml.rels", rels([("rId1", "slideLayout", "../slideLayouts/slideLayout1.xml"),
            ("rId2", "slideLayout", "../slideLayouts/slideLayout2.xml"), ("rId3", "theme", "../theme/theme1.xml")])),
        ("ppt/slideLayouts/slideLayout1.xml", layout1), ("ppt/slideLayouts/slideLayout2.xml", layout2),
        ("ppt/slideLayouts/_rels/slideLayout1.xml.rels", rels([("rId1", "slideMaster", "../slideMasters/slideMaster1.xml")])),
        ("ppt/slideLayouts/_rels/slideLayout2.xml.rels", rels([("rId1", "slideMaster", "../slideMasters/slideMaster1.xml")])),
        ("ppt/slides/slide1.xml", slide1), ("ppt/slides/_rels/slide1.xml.rels", slide1_rels),
        ("ppt/slides/slide2.xml", slide2), ("ppt/slides/_rels/slide2.xml.rels", slide2_rels),
        ("ppt/notesMasters/notesMaster1.xml", notes_master),
        ("ppt/notesMasters/_rels/notesMaster1.xml.rels", rels([("rId1", "theme", "../theme/theme2.xml")])),
        ("ppt/notesSlides/notesSlide1.xml", notes1), ("ppt/notesSlides/_rels/notesSlide1.xml.rels", notes1_rels),
        ("ppt/theme/theme1.xml", THEME), ("ppt/theme/theme2.xml", THEME),
        ("docProps/core.xml", core_props("Oracle Deck 2811")), ("docProps/app.xml", app),
    ]
    write_package(path, parts)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(_HERE, "fixtures")
    os.makedirs(out, exist_ok=True)
    real = os.path.join(_FIXLIB, "..", "..", "Tests", "OOXMLTestSupport", "Fixtures", "real")
    sample_sheet = os.path.normpath(os.path.join(real, "sample-sheet.xlsx"))
    sample_slides = os.path.normpath(os.path.join(real, "sample-slides.pptx"))
    make_xlsx(os.path.join(out, "oracle-sheet.xlsx"), sample_sheet)
    make_docx(os.path.join(out, "oracle-word.docx"))
    make_pptx(os.path.join(out, "oracle-deck.pptx"), sample_slides)
    print("Fixtures written to", out)


if __name__ == "__main__":
    main()
