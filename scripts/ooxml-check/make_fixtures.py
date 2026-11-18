#!/usr/bin/env python3
"""Tao fixture cho G2 giai doan 1 (chi dung trong test, khong commit nhi phan).

Moi fixture la mot goi OOXML toi thieu dung tu chuoi XML (khong dung tep
mau nhi phan nao cua repo), hoac mot bien the hong co chu dich cua goi
sach do. Chay::

    python3 scripts/ooxml-check/make_fixtures.py <thu-muc-dich>

Ghi ``clean.docx`` / ``clean.xlsx`` / ``clean.pptx`` (goi sach, checker
phai bao 0 loi) va mot tep hong cho moi ma loi cua
``scripts/ooxml-check/check_package.py``, kem ``expected.json``
(``{ten_tep: [ma_loi, ...]}``).
"""

from __future__ import annotations

import io
import json
import struct
import sys
import warnings
import zipfile
from pathlib import Path

W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
R = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"

CORE_XML = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/"><dc:title>G2 fixture</dc:title></cp:coreProperties>
"""

APP_XML = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties"><Application>VN Office</Application></Properties>
"""


def _zip_bytes(parts: dict[str, str | bytes]) -> bytes:
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as zf:
        for name, data in parts.items():
            zf.writestr(name, data if isinstance(data, bytes)
                        else data.encode("utf-8"))
    return buf.getvalue()


def _replace(parts: dict, name: str, old: str, new: str) -> None:
    assert old in parts[name], f"khong tim thay {old!r} trong {name}"
    parts[name] = parts[name].replace(old, new, 1)


# ---------------------------------------------------------------- DOCX ---

CT_DOCX = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
  <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
  <Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/>
  <Override PartName="/word/footnotes.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footnotes+xml"/>
  <Override PartName="/word/comments.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.comments+xml"/>
  <Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
  <Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>
</Types>
"""

RELS_ROOT_DOCX = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
</Relationships>
"""

DOCX_DOCUMENT = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">
  <w:body>
    <w:p><w:pPr><w:pStyle w:val="TieuDe"/></w:pPr><w:r><w:t>Xin chao</w:t></w:r></w:p>
    <w:p><w:pPr><w:numPr><w:numId w:val="1"/></w:numPr></w:pPr><w:r><w:t>Muc mot</w:t></w:r></w:p>
    <w:p><w:r><w:t>Chu thich</w:t><w:footnoteReference w:id="2"/><w:commentReference w:id="0"/></w:r></w:p>
    <w:p><w:r><w:drawing><wp:inline><wp:extent cx="100" cy="100"/><wp:docPr id="1" name="Hinh 1"/><a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:pic><pic:cNvPr id="2" name=""/><pic:blipFill><a:blip/></pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="100" cy="100"/></a:xfrm></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>
    <w:p><w:hyperlink r:id="rId5"><w:r><w:t>Lien ket</w:t></w:r></w:hyperlink></w:p>
  </w:body>
</w:document>
"""

DOCX_RELS = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering" Target="numbering.xml"/>
  <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/footnotes" Target="footnotes.xml"/>
  <Relationship Id="rId4" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/comments" Target="comments.xml"/>
  <Relationship Id="rId5" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink" Target="https://example.invalid/" TargetMode="External"/>
</Relationships>
"""

DOCX_STYLES = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>
  <w:style w:type="paragraph" w:styleId="TieuDe"><w:name w:val="Tieu de"/><w:basedOn w:val="Normal"/></w:style>
</w:styles>
"""

DOCX_NUMBERING = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:numbering xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:abstractNum w:abstractNumId="0"><w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/></w:lvl></w:abstractNum>
  <w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>
</w:numbering>
"""

DOCX_FOOTNOTES = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:footnotes xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:footnote w:id="0"><w:p><w:r><w:t> </w:t></w:r></w:p></w:footnote>
  <w:footnote w:id="1"><w:p><w:r><w:t> </w:t></w:r></w:p></w:footnote>
  <w:footnote w:id="2"><w:p><w:r><w:t>Ghi chu</w:t></w:r></w:p></w:footnote>
</w:footnotes>
"""

DOCX_COMMENTS = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:comments xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:comment w:id="0" w:author="Muse" w:date="2026-11-16T00:00:00Z"><w:p><w:r><w:t>Nhan xet</w:t></w:r></w:p></w:comment>
</w:comments>
"""


def build_clean_docx() -> dict[str, str]:
    return {
        "[Content_Types].xml": CT_DOCX,
        "_rels/.rels": RELS_ROOT_DOCX,
        "word/document.xml": DOCX_DOCUMENT,
        "word/_rels/document.xml.rels": DOCX_RELS,
        "word/styles.xml": DOCX_STYLES,
        "word/numbering.xml": DOCX_NUMBERING,
        "word/footnotes.xml": DOCX_FOOTNOTES,
        "word/comments.xml": DOCX_COMMENTS,
        "docProps/core.xml": CORE_XML,
        "docProps/app.xml": APP_XML,
    }


# ---------------------------------------------------------------- XLSX ---

CT_XLSX = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
  <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
  <Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
  <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
  <Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/>
  <Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
  <Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>
</Types>
"""

RELS_ROOT_XLSX = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
</Relationships>
"""

XLSX_WORKBOOK = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets>
    <sheet name="Sheet1" sheetId="1" r:id="rId1"/>
    <sheet name="Sheet2" sheetId="2" r:id="rId2"/>
  </sheets>
</workbook>
"""

XLSX_WORKBOOK_RELS = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/>
  <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
  <Relationship Id="rId4" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings" Target="sharedStrings.xml"/>
</Relationships>
"""

XLSX_SHEET1 = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <sheetData>
    <row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1"><v>42</v></c><c r="C1" s="1"><v>3.5</v></c></row>
    <row r="2"><c r="A2" t="s"><v>1</v></c></row>
  </sheetData>
</worksheet>
"""

XLSX_SHEET2 = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <sheetData>
    <row r="1"><c r="A1"><v>7</v></c></row>
  </sheetData>
</worksheet>
"""

XLSX_STYLES = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <numFmts><numFmt numFmtId="164" formatCode="#,##0.00"/></numFmts>
  <fonts><font><sz val="11"/><name val="Calibri"/></font><font><b/></font></fonts>
  <fills><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>
  <borders><border><left/><right/><top/><bottom/><diagonal/></border></borders>
  <cellStyleXfs><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
  <cellXfs><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="164" fontId="1" fillId="0" borderId="0" xfId="0"/></cellXfs>
  <cellStyles><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>
</styleSheet>
"""

XLSX_SHARED_STRINGS = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="2" uniqueCount="2"><si><t>Ten</t></si><si><t>Gia tri</t></si></sst>
"""


def build_clean_xlsx() -> dict[str, str]:
    return {
        "[Content_Types].xml": CT_XLSX,
        "_rels/.rels": RELS_ROOT_XLSX,
        "xl/workbook.xml": XLSX_WORKBOOK,
        "xl/_rels/workbook.xml.rels": XLSX_WORKBOOK_RELS,
        "xl/worksheets/sheet1.xml": XLSX_SHEET1,
        "xl/worksheets/sheet2.xml": XLSX_SHEET2,
        "xl/styles.xml": XLSX_STYLES,
        "xl/sharedStrings.xml": XLSX_SHARED_STRINGS,
        "docProps/core.xml": CORE_XML,
        "docProps/app.xml": APP_XML,
    }


# ---------------------------------------------------------------- PPTX ---

CT_PPTX = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>
  <Override PartName="/ppt/slides/slide1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>
  <Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>
  <Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>
  <Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>
  <Override PartName="/ppt/presProps.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presProps+xml"/>
  <Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
  <Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>
</Types>
"""

RELS_ROOT_PPTX = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
</Relationships>
"""

PPTX_PRESENTATION = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:presentation xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
  <p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>
  <p:sldIdLst><p:sldId id="256" r:id="rId2"/></p:sldIdLst>
  <p:sldSz cx="9144000" cy="6858000"/>
  <p:notesSz cx="6858000" cy="9144000"/>
</p:presentation>
"""

PPTX_PRESENTATION_RELS = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="slideMasters/slideMaster1.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide1.xml"/>
  <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="theme/theme1.xml"/>
  <Relationship Id="rId4" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/presProps" Target="presProps.xml"/>
</Relationships>
"""

PPTX_SLIDE1 = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
  <p:cSld><p:spTree>
    <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
    <p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>
    <p:sp><p:nvSpPr><p:cNvPr id="2" name="Tieu de"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr><p:spPr/><p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:t>Tieu de</a:t></a:r></a:p></p:txBody></p:sp>
  </p:spTree></p:cSld>
  <p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>
</p:sld>
"""

PPTX_SLIDE1_RELS = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>
</Relationships>
"""

PPTX_MASTER1 = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sldMaster xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
  <p:cSld><p:spTree>
    <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
    <p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>
  </p:spTree></p:cSld>
  <p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>
  <p:txStyles><p:titleStyle><a:lvl1pPr algn="l"><a:defRPr sz="3200"/></a:lvl1pPr></p:titleStyle></p:txStyles>
</p:sldMaster>
"""

PPTX_MASTER1_RELS = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/>
</Relationships>
"""

PPTX_LAYOUT1 = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sldLayout xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" type="blank">
  <p:cSld><p:spTree>
    <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
    <p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>
  </p:spTree></p:cSld>
  <p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>
</p:sldLayout>
"""

PPTX_THEME1 = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="Office Theme">
  <a:themeElements>
    <a:clrScheme name="Office"><a:dk1><a:sysClr val="windowText" lastClr="000000"/></a:dk1><a:lt1><a:sysClr val="window" lastClr="FFFFFF"/></a:lt1><a:dk2><a:srgbClr val="1F497D"/></a:dk2><a:lt2><a:srgbClr val="EEECE1"/></a:lt2><a:accent1><a:srgbClr val="4F81BD"/></a:accent1><a:accent2><a:srgbClr val="C0504D"/></a:accent2><a:accent3><a:srgbClr val="9BBB59"/></a:accent3><a:accent4><a:srgbClr val="8064A2"/></a:accent4><a:accent5><a:srgbClr val="4BACC6"/></a:accent5><a:accent6><a:srgbClr val="F79646"/></a:accent6><a:hlink><a:srgbClr val="0000FF"/></a:hlink><a:folHlink><a:srgbClr val="800080"/></a:folHlink></a:clrScheme>
    <a:fontScheme name="Office"><a:majorFont><a:latin typeface="Calibri"/></a:majorFont><a:minorFont><a:latin typeface="Calibri"/></a:minorFont></a:fontScheme>
    <a:fmtScheme name="Office"><a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:fillStyleLst><a:lnStyleLst><a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst><a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst><a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst></a:fmtScheme>
  </a:themeElements>
</a:theme>
"""

PPTX_PRESPROPS = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:presentationPr xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"/>
"""


def build_clean_pptx() -> dict[str, str]:
    return {
        "[Content_Types].xml": CT_PPTX,
        "_rels/.rels": RELS_ROOT_PPTX,
        "ppt/presentation.xml": PPTX_PRESENTATION,
        "ppt/_rels/presentation.xml.rels": PPTX_PRESENTATION_RELS,
        "ppt/slides/slide1.xml": PPTX_SLIDE1,
        "ppt/slides/_rels/slide1.xml.rels": PPTX_SLIDE1_RELS,
        "ppt/slideMasters/slideMaster1.xml": PPTX_MASTER1,
        "ppt/slideMasters/_rels/slideMaster1.xml.rels": PPTX_MASTER1_RELS,
        "ppt/slideLayouts/slideLayout1.xml": PPTX_LAYOUT1,
        "ppt/theme/theme1.xml": PPTX_THEME1,
        "ppt/presProps.xml": PPTX_PRESPROPS,
        "docProps/core.xml": CORE_XML,
        "docProps/app.xml": APP_XML,
    }


CLEAN_BUILDERS = {
    "docx": build_clean_docx,
    "xlsx": build_clean_xlsx,
    "pptx": build_clean_pptx,
}

# ------------------------------------------------- bien the hong (parts) ---

DOCX_DRAWING_2 = """<w:p><w:r><w:drawing><wp:inline><wp:extent cx="100" cy="100"/><wp:docPr id="1" name="Hinh 2"/><a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:pic><pic:cNvPr id="3" name=""/><pic:blipFill><a:blip/></pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="100" cy="100"/></a:xfrm></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>"""


def _t_docx(parts: dict, name: str, old: str, new: str) -> None:
    _replace(parts, name, old, new)


def _docx_rel(parts: dict, old: str, new: str) -> None:
    _replace(parts, "word/_rels/document.xml.rels", old, new)


def _docx_ct(parts: dict, old: str, new: str) -> None:
    _replace(parts, "[Content_Types].xml", old, new)


# Moi muc: (ten_tep, kieu_goi_sach, ham_bien_doi, [ma_loi_mong_doi]).
FIXTURES: list[tuple[str, str, object, list[str]]] = [
    ("broken-missing-content-types.docx", "docx",
     lambda p: p.pop("[Content_Types].xml"), ["missing-content-types"]),
    ("broken-content-types-not-xml.docx", "docx",
     lambda p: p.__setitem__("[Content_Types].xml", "<Types><oops"),
     ["content-types-not-xml"]),
    ("broken-content-types-uncovered.docx", "docx",
     lambda p: p.__setitem__("word/extra.xyz", b"du lieu la"),
     ["content-types-uncovered-part"]),
    ("broken-content-types-dangling-override.docx", "docx",
     lambda p: _docx_ct(p, "</Types>",
                        '  <Override PartName="/word/missing.xml" ContentType="application/xml"/>\n</Types>'),
     ["content-types-dangling-override"]),
    ("broken-content-types-duplicate-override.docx", "docx",
     lambda p: _docx_ct(p, "</Types>",
                        '  <Override PartName="/word/document.xml" ContentType="application/xml"/>\n</Types>'),
     ["content-types-duplicate-override"]),
    ("broken-content-types-duplicate-default.docx", "docx",
     lambda p: _docx_ct(p, "</Types>",
                        '  <Default Extension="xml" ContentType="application/xml"/>\n</Types>'),
     ["content-types-duplicate-default"]),
    ("broken-content-types-bad-entry.docx", "docx",
     lambda p: _docx_ct(p, "</Types>",
                        '  <Default Extension="zzz"/>\n</Types>'),
     ["content-types-bad-entry"]),
    ("broken-rels-not-xml.docx", "docx",
     lambda p: p.__setitem__("word/_rels/document.xml.rels", "<Relationships><oops"),
     ["rels-not-xml"]),
    ("broken-rels-duplicate-id.docx", "docx",
     lambda p: _docx_rel(p, '<Relationship Id="rId2"',
                         '<Relationship Id="rId1"'),
     ["rels-duplicate-id"]),
    ("broken-rels-missing-id.docx", "docx",
     lambda p: _docx_rel(p, '<Relationship Id="rId2"',
                         '<Relationship'),
     ["rels-missing-id"]),
    ("broken-rels-missing-type.docx", "docx",
     lambda p: _docx_rel(p,
                         ' Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering"',
                         ''),
     ["rels-missing-type"]),
    ("broken-rels-missing-target.docx", "docx",
     lambda p: _docx_rel(p, ' Target="numbering.xml"', ''),
     ["rels-missing-target"]),
    ("broken-rels-dangling-target.docx", "docx",
     lambda p: _docx_rel(p, 'Target="numbering.xml"',
                         'Target="word/missing.xml"'),
     ["rels-dangling-target"]),
    ("broken-rels-external-no-mode.docx", "docx",
     lambda p: _docx_rel(p, ' Target="https://example.invalid/" TargetMode="External"',
                         ' Target="https://example.invalid/"'),
     ["rels-external-no-mode"]),
    ("broken-missing-package-rels.docx", "docx",
     lambda p: p.pop("_rels/.rels"), ["missing-package-rels"]),
    ("broken-missing-document-rel.docx", "docx",
     lambda p: p.__setitem__("_rels/.rels",
                             RELS_ROOT_DOCX.replace(
                                 ' Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument"',
                                 ' Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/metadata/core-properties"')),
     ["missing-document-rel"]),
    ("broken-rels-for-missing-part.docx", "docx",
     lambda p: p.__setitem__("word/_rels/ghost.xml.rels", DOCX_RELS),
     ["rels-for-missing-part"]),
    ("broken-xml-malformed.docx", "docx",
     lambda p: p.__setitem__("word/document.xml",
                             DOCX_DOCUMENT.replace("</w:body>", "")),
     ["xml-malformed"]),
    ("broken-missing-rels.docx", "docx",
     lambda p: p.pop("word/_rels/document.xml.rels"), ["missing-rels"]),
    ("broken-dangling-rel-id.docx", "docx",
     lambda p: _t_docx(p, "word/document.xml", 'r:id="rId5"', 'r:id="rId99"'),
     ["dangling-rel-id"]),
    ("broken-duplicate-docpr.docx", "docx",
     lambda p: _t_docx(p, "word/document.xml", "</w:body>",
                       DOCX_DRAWING_2 + "\n  </w:body>"),
     ["docpr-duplicate-id"]),
    ("broken-docpr-missing-id.docx", "docx",
     lambda p: _t_docx(p, "word/document.xml",
                       '<wp:docPr id="1" name="Hinh 1"/>',
                       '<wp:docPr name="Hinh 1"/>'),
     ["docpr-missing-id"]),
    ("broken-docpr-bad-id.docx", "docx",
     lambda p: _t_docx(p, "word/document.xml",
                       '<wp:docPr id="1" name="Hinh 1"/>',
                       '<wp:docPr id="0" name="Hinh 1"/>'),
     ["docpr-bad-id"]),
    ("broken-dangling-num-id.docx", "docx",
     lambda p: _t_docx(p, "word/document.xml", '<w:numId w:val="1"/>',
                       '<w:numId w:val="99"/>'),
     ["dangling-num-id"]),
    ("broken-dangling-abstract-num-id.docx", "docx",
     lambda p: _t_docx(p, "word/numbering.xml",
                       '<w:num w:numId="1"><w:abstractNumId w:val="0"/>',
                       '<w:num w:numId="1"><w:abstractNumId w:val="99"/>'),
     ["dangling-abstract-num-id"]),
    ("broken-dangling-style-id.docx", "docx",
     lambda p: _t_docx(p, "word/document.xml", '<w:pStyle w:val="TieuDe"/>',
                       '<w:pStyle w:val="KhongTonTai"/>'),
     ["dangling-style-id"]),
    ("broken-duplicate-style-id.docx", "docx",
     lambda p: _t_docx(p, "word/styles.xml", "</w:styles>",
                       '  <w:style w:type="paragraph" w:styleId="TieuDe"><w:name w:val="Trung"/></w:style>\n</w:styles>'),
     ["duplicate-style-id"]),
    ("broken-dangling-footnote-id.docx", "docx",
     lambda p: _t_docx(p, "word/document.xml",
                       '<w:footnoteReference w:id="2"/>',
                       '<w:footnoteReference w:id="99"/>'),
     ["dangling-footnote-id"]),
    ("broken-dangling-endnote-id.docx", "docx",
     lambda p: _t_docx(p, "word/document.xml", "</w:body>",
                       '    <w:p><w:r><w:endnoteReference w:id="5"/></w:r></w:p>\n  </w:body>'),
     ["dangling-endnote-id"]),
    ("broken-dangling-comment-id.docx", "docx",
     lambda p: _t_docx(p, "word/document.xml",
                       '<w:commentReference w:id="0"/>',
                       '<w:commentReference w:id="7"/>'),
     ["dangling-comment-id"]),
    ("broken-zip-case-collision.docx", "docx",
     lambda p: p.__setitem__("docProps/APP.xml", APP_XML),
     ["zip-part-case-collision"]),
    ("broken-duplicate-sheet-id.xlsx", "xlsx",
     lambda p: _replace(p, "xl/workbook.xml",
                        '<sheet name="Sheet2" sheetId="2"',
                        '<sheet name="Sheet2" sheetId="1"'),
     ["duplicate-sheet-id"]),
    ("broken-duplicate-sheet-name.xlsx", "xlsx",
     lambda p: _replace(p, "xl/workbook.xml",
                        '<sheet name="Sheet2" sheetId="2"',
                        '<sheet name="SHEET1" sheetId="2"'),
     ["duplicate-sheet-name"]),
    ("broken-shared-string-oob.xlsx", "xlsx",
     lambda p: _replace(p, "xl/worksheets/sheet1.xml",
                        '<c r="A1" t="s"><v>0</v></c>',
                        '<c r="A1" t="s"><v>99</v></c>'),
     ["shared-string-index-out-of-range"]),
    ("broken-cell-style-oob.xlsx", "xlsx",
     lambda p: _replace(p, "xl/worksheets/sheet1.xml",
                        '<c r="C1" s="1">', '<c r="C1" s="99">'),
     ["cell-style-index-out-of-range"]),
    ("broken-dangling-numfmt-id.xlsx", "xlsx",
     lambda p: _replace(p, "xl/styles.xml",
                        '<xf numFmtId="164" fontId="1"',
                        '<xf numFmtId="200" fontId="1"'),
     ["dangling-numfmt-id"]),
    ("broken-duplicate-slide-id.pptx", "pptx",
     lambda p: _replace(p, "ppt/presentation.xml",
                        '<p:sldId id="256" r:id="rId2"/>',
                        '<p:sldId id="256" r:id="rId2"/><p:sldId id="256" r:id="rId2"/>'),
     ["duplicate-slide-id"]),
    ("broken-duplicate-cnvpr.pptx", "pptx",
     lambda p: _replace(p, "ppt/slides/slide1.xml",
                        '<p:cNvPr id="2" name="Tieu de"/>',
                        '<p:cNvPr id="2" name="Tieu de"/><p:cNvPr id="2" name="Trung"/>'),
     ["cnvpr-duplicate-id"]),
]


def _corrupt_entry(data: bytes, part: str) -> bytes:
    """Lat mot byte trong du lieu nen cua mot part (lam hong CRC)."""
    src = io.BytesIO(data)
    with zipfile.ZipFile(src) as zf:
        info = zf.getinfo(part)
        header_offset = info.header_offset
    # Local file header: 30 byte co dinh + ten + extra.
    fname_len, extra_len = struct.unpack_from("<HH", data, header_offset + 26)
    data_start = header_offset + 30 + fname_len + extra_len
    assert data[data_start:data_start + 4] != b"", "khong tim thay du lieu nen"
    flipped = bytearray(data)
    flipped[data_start + 5] ^= 0xFF
    return bytes(flipped)


def _zip_with_duplicate(parts: dict[str, str]) -> bytes:
    """Ghi ZIP co cung ten part 2 lan (zipfile cho phep)."""
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as zf:
        for name, data in parts.items():
            zf.writestr(name, data.encode("utf-8"))
        with warnings.catch_warnings():
            # Viet trung ten la co chu dich o day; tat canh bao cua zipfile.
            warnings.simplefilter("ignore")
            zf.writestr("word/document.xml", DOCX_DOCUMENT)
    return buf.getvalue()


# Moi muc: (ten_tep, ham_tra_bytes) — dung khi khong bieu dien duoc bang dict.
BYTE_FIXTURES: list[tuple[str, object, list[str]]] = [
    ("broken-not-a-zip.docx",
     lambda: b"Day khong phai la tep ZIP.\n", ["not-a-zip"]),
    ("broken-zip-truncated.docx",
     lambda: _zip_bytes(build_clean_docx())[:-40], ["zip-truncated"]),
    ("broken-zip-bad-entry.docx",
     lambda: _corrupt_entry(_zip_bytes(build_clean_docx()),
                            "word/document.xml"),
     ["zip-bad-entry"]),
    ("broken-zip-duplicate-part.docx",
     lambda: _zip_with_duplicate(build_clean_docx()),
     ["zip-duplicate-part"]),
]


def make_all(out_dir: Path) -> dict[str, list[str]]:
    """Ghi tat ca fixture vao out_dir; tra ve manifest {ten_tep: [ma_loi]}."""
    out_dir.mkdir(parents=True, exist_ok=True)
    expected: dict[str, list[str]] = {}
    for ext, builder in CLEAN_BUILDERS.items():
        name = f"clean.{ext}"
        (out_dir / name).write_bytes(_zip_bytes(builder()))
        expected[name] = []
    for name, kind, transform, codes in FIXTURES:
        parts = CLEAN_BUILDERS[kind]()
        transform(parts)
        (out_dir / name).write_bytes(_zip_bytes(parts))
        expected[name] = codes
    for name, maker, codes in BYTE_FIXTURES:
        (out_dir / name).write_bytes(maker())
        expected[name] = codes
    (out_dir / "expected.json").write_text(
        json.dumps(expected, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8")
    return expected


def main(argv: list[str] | None = None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)
    if len(args) != 1:
        print("dung: make_fixtures.py <thu-muc-dich>", file=sys.stderr)
        return 2
    expected = make_all(Path(args[0]))
    print(f"make_fixtures: {len(expected)} tep (gom expected.json)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
