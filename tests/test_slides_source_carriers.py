"""Self-closing blank Slides pages remain valid when source carriers are overlaid."""

from __future__ import annotations

import io
import zipfile
import xml.etree.ElementTree as ET

import main


P = "http://schemas.openxmlformats.org/presentationml/2006/main"
R = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
PKG = "http://schemas.openxmlformats.org/package/2006/relationships"


def _pptx_with_slide_layout() -> bytes:
    output = io.BytesIO()
    with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as package:
        package.writestr(
            "ppt/presentation.xml",
            f'<p:presentation xmlns:p="{P}" xmlns:r="{R}"><p:sldIdLst>'
            '<p:sldId id="256" r:id="rId1"/></p:sldIdLst></p:presentation>',
        )
        package.writestr(
            "ppt/_rels/presentation.xml.rels",
            f'<Relationships xmlns="{PKG}"><Relationship Id="rId1" '
            f'Type="{R}/slide" Target="slides/slide1.xml"/></Relationships>',
        )
        package.writestr("ppt/slides/slide1.xml", f'<p:sld xmlns:p="{P}"/>')
        package.writestr(
            "ppt/slides/_rels/slide1.xml.rels",
            f'<Relationships xmlns="{PKG}"><Relationship Id="rId1" '
            f'Type="{R}/slideLayout" Target="../slideLayouts/slideLayout1.xml"/></Relationships>',
        )
        package.writestr("ppt/slideLayouts/slideLayout1.xml", f'<p:sldLayout xmlns:p="{P}"/>')
    return output.getvalue()


def _blank_page_fodp() -> str:
    return (
        '<office:document xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
        'xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0">'
        '<office:body><office:presentation><draw:page/></office:presentation></office:body>'
        '</office:document>'
    )


def test_self_closing_page_source_carriers_keep_fodp_well_formed() -> None:
    patcher = main._ooxml_zip_patch()
    pptx = _pptx_with_slide_layout()
    fodp = _blank_page_fodp()

    with_source_slide = patcher.overlay_fodp_source_slides(fodp, pptx)
    with_source_layout = patcher.overlay_fodp_source_layouts(fodp, pptx)

    ET.fromstring(with_source_slide)
    ET.fromstring(with_source_layout)
    assert 'vno:src-slide="ppt/slides/slide1.xml"/>' in with_source_slide
    assert 'vno:src-layout="ppt/slideLayouts/slideLayout1.xml"/>' in with_source_layout


def test_self_closing_page_transition_carrier_keeps_fodp_well_formed() -> None:
    patcher = main._ooxml_zip_patch()
    pptx = _pptx_with_slide_layout()
    pptx = patcher.patch_ooxml_zip(
        pptx,
        {
            "ppt/slides/slide1.xml": (
                f'<p:sld xmlns:p="{P}" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">'
                '<p:cSld/><p:transition spd="slow"><p:fade/></p:transition></p:sld>'
            ).encode("utf-8")
        },
    )

    overlaid = patcher.overlay_fodp_source_transitions(_blank_page_fodp(), pptx)

    ET.fromstring(overlaid)
    assert 'vno:src-transition=' in overlaid
    assert 'vno:src-advance="click:1;after:"' in overlaid
