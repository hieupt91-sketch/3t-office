"""P15 (21/11/2026): khung giữ chỗ và dấu cuối đoạn khi lưu PPTX (đo bằng PowerPoint COM trên slide đã sửa)."""
from __future__ import annotations

import io
import unittest
import zipfile

import main

patcher = main._ooxml_zip_patch()

NS = ('xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"')


def _sp(sid: int, name: str, ph: str, body: str = '<a:bodyPr lIns="0" tIns="0" rIns="0" bIns="0" anchor="ctr"><a:spAutoFit/></a:bodyPr>',
        para: str = '<a:p><a:r><a:rPr lang="en-GB" sz="3600"><a:latin typeface="Trebuchet MS"/></a:rPr><a:t>Chu</a:t></a:r><a:endParaRPr lang="en-GB" sz="1800"><a:latin typeface="Arial"/></a:endParaRPr></a:p>') -> str:
    return (f'<p:sp><p:nvSpPr><p:cNvPr id="{sid}" name="{name}"></p:cNvPr><p:cNvSpPr/><p:nvPr>{ph}</p:nvPr></p:nvSpPr>'
            f'<p:spPr/><p:txBody>{body}{para}</p:txBody></p:sp>')


def _pptx(slide_body: str) -> bytes:
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w", zipfile.ZIP_DEFLATED) as package:
        package.writestr("[Content_Types].xml", '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"/>')
        package.writestr("ppt/presentation.xml", f'<p:presentation {NS}><p:sldIdLst><p:sldId id="256" r:id="rId2"/></p:sldIdLst></p:presentation>')
        package.writestr("ppt/_rels/presentation.xml.rels", '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide1.xml"/></Relationships>')
        package.writestr("ppt/slides/slide1.xml", f'<p:sld {NS}><p:cSld><p:spTree>{slide_body}</p:spTree></p:cSld></p:sld>')
    return buffer.getvalue()


def _slide(data: bytes) -> str:
    with zipfile.ZipFile(io.BytesIO(data)) as package:
        return package.read("ppt/slides/slide1.xml").decode("utf-8")


FODP = '''<office:document xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0" xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0" xmlns:fo="urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0" xmlns:presentation="urn:oasis:names:tc:opendocument:xmlns:presentation:1.0">
<office:automatic-styles>
<style:style style:name="grTitle" style:family="graphic"><style:graphic-properties draw:stroke="none" draw:textarea-vertical-align="bottom" fo:padding-top="0.127cm" fo:padding-bottom="0.127cm" fo:padding-left="0.254cm" fo:padding-right="0.254cm" draw:auto-grow-height="false"/></style:style>
<style:style style:name="grBody" style:family="graphic"><style:graphic-properties draw:stroke="none" draw:textarea-vertical-align="top" fo:padding-top="0.127cm" fo:padding-bottom="0.127cm" fo:padding-left="0.254cm" fo:padding-right="0.254cm" style:shrink-to-fit="true"/></style:style>
</office:automatic-styles>
<office:body><office:presentation><draw:page draw:name="page1">
<draw:frame draw:name="Title 1" draw:style-name="grTitle" presentation:class="title" presentation:style-name="prTitle"><draw:text-box/></draw:frame>
<draw:custom-shape draw:name="Hinh"/>
<draw:frame draw:name="Content Placeholder 2" draw:style-name="grBody" presentation:class="outline" presentation:style-name="prBody"><draw:text-box/></draw:frame>
<presentation:notes><draw:frame presentation:class="notes"><draw:text-box/></draw:frame></presentation:notes>
</draw:page></office:presentation></office:body></office:document>'''


class PlaceholderFrameTests(unittest.TestCase):
    def _converted(self) -> bytes:
        return _pptx(_sp(2, "PlaceHolder 1", '<p:ph type="title"/>')
                     + '<p:sp><p:nvSpPr><p:cNvPr id="3" name="Hinh"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr/></p:sp>'
                     + _sp(4, "PlaceHolder 2", "<p:ph/>"))

    def test_names_insets_anchor_autofit_follow_the_fodp_frame(self):
        xml = _slide(patcher._restore_slides_placeholder_frames(self._converted(), FODP))
        self.assertIn('name="Title 1"', xml)
        self.assertIn('name="Content Placeholder 2"', xml)
        self.assertNotIn("PlaceHolder", xml)
        # 0,254 cm = 91440 EMU; 0,127 cm = 45720 EMU (lề mặc định của PowerPoint)
        self.assertEqual(xml.count('lIns="91440" tIns="45720" rIns="91440" bIns="45720"'), 2)
        title, body = xml.split('name="Hinh"')
        self.assertIn('anchor="b"><a:noAutofit/></a:bodyPr>', title)
        self.assertIn('anchor="t"><a:normAutofit/></a:bodyPr>', body)
        self.assertNotIn("spAutoFit", xml)

    def test_mismatched_placeholder_count_leaves_slide_untouched(self):
        converted = _pptx(_sp(2, "PlaceHolder 1", '<p:ph type="title"/>'))
        self.assertEqual(patcher._restore_slides_placeholder_frames(converted, FODP), converted)

    def test_class_mismatch_leaves_slide_untouched(self):
        converted = _pptx(_sp(2, "PlaceHolder 1", '<p:ph type="subTitle"/>') + _sp(4, "PlaceHolder 2", "<p:ph/>"))
        self.assertEqual(patcher._restore_slides_placeholder_frames(converted, FODP), converted)

    def test_full_postprocess_restores_names(self):
        out = patcher.postprocess_slides_pptx(self._converted(), source_fodp=FODP)
        self.assertIn('name="Content Placeholder 2"', _slide(out))


LEVEL_FODP = '''<office:document xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0" xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0" xmlns:fo="urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0" xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" xmlns:smil="urn:oasis:names:tc:opendocument:xmlns:smil-compatible:1.0" xmlns:presentation="urn:oasis:names:tc:opendocument:xmlns:presentation:1.0">
<office:automatic-styles>
<style:style style:name="dp2" style:family="drawing-page"><style:drawing-page-properties smil:type="fade" smil:subtype="crossfade" smil:dur="0.5s"/></style:style>
<style:style style:name="vnoP5" style:family="paragraph"><style:paragraph-properties fo:margin-left="36pt"/></style:style>
</office:automatic-styles>
<office:body><office:presentation><draw:page draw:name="page1" draw:style-name="dp2">
<draw:frame draw:name="Hop"><draw:text-box><text:list><text:list-item><text:p>Muc mot</text:p></text:list-item><text:list-item><text:p text:style-name="vnoP5">Muc con</text:p></text:list-item></text:list></draw:text-box></draw:frame>
</draw:page></office:presentation></office:body></office:document>'''


class ParagraphLevelWithTransitionTests(unittest.TestCase):
    def test_level_survives_on_a_slide_that_also_gets_a_transition(self):
        # P15: bước chuyển trang dựng lại slide từ XML chưa gắn lvl -> danh sách nhiều cấp về cấp 1.
        para = lambda text: f'<a:p><a:pPr marL="457200"/><a:r><a:rPr lang="vi-VN"/><a:t>{text}</a:t></a:r></a:p>'
        converted = _pptx(_sp(2, "Hop", "", para=para("Muc mot") + para("Muc con")))
        xml = _slide(patcher.postprocess_slides_pptx(converted, source_fodp=LEVEL_FODP))
        self.assertIn("<p:transition", xml)
        self.assertRegex(xml, r'<a:pPr[^>]*\blvl="1"[^>]*/><a:r><a:rPr lang="vi-VN"/><a:t>Muc con')


class EndParagraphFontTests(unittest.TestCase):
    def test_end_mark_copies_last_run_format_without_hyperlink(self):
        para = ('<a:p><a:pPr algn="l"/><a:r><a:rPr lang="vi-VN" sz="2400" b="1"><a:solidFill><a:srgbClr val="404040"/></a:solidFill>'
                '<a:latin typeface="Century Gothic"/><a:hlinkClick r:id="rId3"/></a:rPr><a:t>Muc</a:t></a:r>'
                '<a:endParaRPr lang="en-GB" sz="1800"><a:solidFill><a:srgbClr val="000000"/></a:solidFill><a:latin typeface="Arial"/></a:endParaRPr></a:p>')
        xml = _slide(patcher._align_slides_end_paragraph_fonts(_pptx(_sp(2, "Hop", "", para=para))))
        end = xml[xml.index("<a:endParaRPr"):xml.index("</a:endParaRPr>")]
        self.assertIn('sz="2400" b="1"', end)
        self.assertIn('typeface="Century Gothic"', end)
        self.assertIn('val="404040"', end)
        self.assertNotIn("hlinkClick", end)
        self.assertEqual(xml.count("hlinkClick"), 1)

    def test_paragraph_without_runs_is_unchanged(self):
        para = '<a:p><a:endParaRPr lang="en-GB" sz="1800"/></a:p>'
        data = _pptx(_sp(2, "Hop", "", para=para))
        self.assertEqual(patcher._align_slides_end_paragraph_fonts(data), data)


if __name__ == "__main__":
    unittest.main()
