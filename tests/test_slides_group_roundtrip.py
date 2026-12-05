"""Native DrawingML group round-trip for VN Slides shape groups."""
from __future__ import annotations

import io
import sys
import unittest
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import main


patcher = main._ooxml_zip_patch()

FODP_GROUPS = """
<office:document xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0"
 xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0"
 xmlns:svg="urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0">
 <office:body><office:presentation>
  <draw:page draw:name="page1">
   <draw:g draw:name="VNOfficeGroup:outer" svg:x="0cm" svg:y="0cm" svg:width="20cm" svg:height="10cm">
    <draw:g draw:name="VNOfficeGroup:inner" svg:x="0cm" svg:y="0cm" svg:width="10cm" svg:height="5cm">
     <draw:rect draw:name="A" draw:id="A" svg:x="1cm" svg:y="2cm" svg:width="3cm" svg:height="4cm"></draw:rect>
    </draw:g>
    <draw:rect draw:name="B" draw:id="B" svg:x="5cm" svg:y="2cm" svg:width="2cm" svg:height="2cm"></draw:rect>
   </draw:g>
   <draw:rect draw:name="C" draw:id="C" svg:x="12cm" svg:y="2cm" svg:width="2cm" svg:height="2cm"></draw:rect>
  </draw:page>
 </office:presentation></office:body>
</office:document>
"""

PPTX_SLIDE = """
<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
 xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
 <p:cSld><p:spTree>
  <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
  <p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>
  <p:sp><p:nvSpPr><p:cNvPr id="2" name="A"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="100" y="200"/><a:ext cx="300" cy="400"/></a:xfrm></p:spPr></p:sp>
  <p:sp><p:nvSpPr><p:cNvPr id="3" name="B"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="500" y="200"/><a:ext cx="200" cy="200"/></a:xfrm></p:spPr></p:sp>
  <p:pic><p:nvPicPr><p:cNvPr id="4" name="C"/><p:cNvPicPr/><p:nvPr/></p:nvPicPr><p:blipFill/><p:spPr><a:xfrm><a:off x="1200" y="200"/><a:ext cx="200" cy="200"/></a:xfrm></p:spPr></p:pic>
 </p:spTree></p:cSld>
</p:sld>
"""


def make_pptx(slide_xml: str) -> bytes:
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w", compression=zipfile.ZIP_DEFLATED) as package:
        package.writestr("ppt/slides/slide1.xml", slide_xml)
    return buffer.getvalue()


class SlidesGroupRoundTripTests(unittest.TestCase):
    def test_fodp_groups_become_native_nested_grp_sp_without_child_transform_loss(self):
        pptx = make_pptx(PPTX_SLIDE)
        patched = patcher.postprocess_slides_pptx(pptx, source_fodp=FODP_GROUPS)
        xml = patcher.read_zip_entry(patched, "ppt/slides/slide1.xml").decode("utf-8")
        self.assertEqual(xml.count("<p:grpSp>"), 2)
        self.assertIn('name="outer"', xml)
        self.assertIn('name="inner"', xml)
        self.assertIn('<a:off x="100" y="200"/>', xml)
        self.assertIn('<a:off x="500" y="200"/>', xml)
        self.assertLess(xml.index('name="outer"'), xml.index('name="inner"'))
        self.assertEqual(xml.count('name="C"'), 1)

    def test_native_groups_overlay_back_to_named_fodp_groups_for_parser(self):
        native = patcher._apply_slides_native_groups_from_fodp(make_pptx(PPTX_SLIDE), FODP_GROUPS)
        pptx = make_pptx(native["ppt/slides/slide1.xml"])
        flat_fodp = FODP_GROUPS.replace(
            '<draw:g draw:name="VNOfficeGroup:outer" svg:x="0cm" svg:y="0cm" svg:width="20cm" svg:height="10cm">', ""
        ).replace(
            '<draw:g draw:name="VNOfficeGroup:inner" svg:x="0cm" svg:y="0cm" svg:width="10cm" svg:height="5cm">', ""
        ).replace('</draw:g>\n    <draw:rect draw:name="C"', '<draw:rect draw:name="C"', 1).replace('</draw:g>\n   </draw:page>', '</draw:page>', 1)
        overlaid = patcher.overlay_fodp_native_groups(pptx, flat_fodp)
        self.assertEqual(overlaid.count("<draw:g"), 2)
        self.assertIn('draw:name="VNOfficeGroup:outer"', overlaid)
        self.assertIn('draw:name="VNOfficeGroup:inner"', overlaid)
        self.assertIn('draw:name="A"', overlaid)
        self.assertIn('draw:name="B"', overlaid)


if __name__ == "__main__":
    unittest.main()
